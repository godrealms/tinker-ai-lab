#!/usr/bin/env bash
# Tinker AI — AWS Graviton5 (DDR5-8800 KleidiAI) + Zellige BasinKV Bounded Sparse KV Offload (Guide #78)
set -euo pipefail

MODE="sys_audit"
MODEL="Qwen/Qwen3.6-35B-A3B-Instruct-AWQ"
CODEC="wht_int4"
GPU_WIN="2048"

if [ "$MODE" = "sys_audit" ]; then
  echo "=== [1/3] Armv9 Neoverse-V3 (SVE2 / BF16 / i8mm) & 4-Chiplet NUMA Topology Check ==="
  uname -m && (lscpu 2>/dev/null | grep -E "Model name|CPU\(s\)|NUMA|Flags" | head -n 10 || true)
  numactl --hardware 2>/dev/null || echo "Info: Install numactl to verify 4-chiplet memory interleaving on Graviton5."
  echo "=== [2/3] Pinned Host Memory Limit (ulimit -l) for BasinKV Zero-Copy Prefetch ==="
  echo "Locked memory limit (KB): $(ulimit -l)"
  echo "=== [3/3] PCIe Link Width/Speed Check for Host-to-GPU KV Lookahead Prefetch ==="
  nvidia-smi --query-gpu=name,pcie.link.gen.current,pcie.link.width.current,memory.total --format=csv 2>/dev/null || true
  exit 0
elif [ "$MODE" = "graviton5_kleidiai_moe" ]; then
  echo "=== [AWS Graviton5 192-Core DDR5-8800 (>800 GB/s) KleidiAI Sparse MoE Server] ==="
  # Interleave across all 4 Neoverse-V3 chiplets (12 DDR5-8800 channels) & cap threads to avoid barrier contention
  THREADS="${OMP_NUM_THREADS:-160}"
  exec numactl --interleave=all llama-server \
    -m "$MODEL" \
    -t "$THREADS" \
    -c 65536 -fa on -ctk q8_0 -ctv q8_0 \
    --mlock --host 127.0.0.1 --port 8080
elif [ "$MODE" = "basinkv_vllm_256k" ]; then
  echo "=== [Zellige BasinKV + vLLM V1 · Bounded $GPU_WIN-Token GPU Set + $CODEC Host RAM Offload @ 256K] ==="
  export BASINKV_ENABLE=1
  export BASINKV_GPU_BUDGET_TOKENS="$GPU_WIN"
  export BASINKV_HOST_CODEC="$CODEC"
  export BASINKV_PREFETCH_STREAM=1
  exec vllm serve "$MODEL" \
    --max-model-len 262144 \
    --gpu-memory-utilization 0.90 \
    --host 127.0.0.1 --port 8000
elif [ "$MODE" = "basinkv_llamacpp_256k" ]; then
  echo "=== [Zellige BasinKV + llama.cpp b12931 · Bounded Sparse KV Offload @ 256K] ==="
  export BASINKV_ENABLE=1
  export BASINKV_GPU_BUDGET_TOKENS="$GPU_WIN"
  export BASINKV_HOST_CODEC="$CODEC"
  exec llama-server \
    -m "$MODEL" \
    -ngl 99 -c 262144 -fa on \
    --host 127.0.0.1 --port 8080
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
