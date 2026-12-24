#!/usr/bin/env bash
# Tinker AI — AWS EC2 P7-Rubin / P7-VeraRubin HBM4 & SGLang / vLLM Launcher (Guide #79)
set -euo pipefail

MODE="p7_preflight"
MODEL="Amazon-FMR/Ergo"
CTX="1048576"
PORT="30000"
HOST="${HOST:-127.0.0.1}"

if [ "$MODE" = "p7_preflight" ]; then
  echo "=== [1/3] NVIDIA Rubin HBM4 Capacity Check (288 GB/GPU -> 2 TB P7-Rubin / 20.7 TB NVL72) ==="
  nvidia-smi --query-gpu=index,name,memory.total,pcie.link.gen.current --format=csv 2>/dev/null || echo "Info: Run on an NVIDIA Rubin EC2 P7 host."
  echo "=== [2/3] NVLink 6 Single-Domain Topology ==="
  nvidia-smi topo -m 2>/dev/null | head -n 20 || true
  echo "=== [3/3] AWS EFAv5 (1,600 Gbps/GPU) & Nitro V7 RDMA Check ==="
  fi_info -p efa 2>/dev/null | grep -E "provider:|domain:|fabric:" | head -n 12 || echo "Info: Install aws-ofi-nccl & EFA driver for multi-node scale-out."
  exit 0
elif [ "$MODE" = "sglang_p7_tp8_ep8" ]; then
  echo "=== [SGLang TP8 + EP8 · EC2 P7-Rubin 2 TB HBM4 · $MODEL @ $CTX Ctx] ==="
  exec python3 -m sglang.launch_server \
    --model-path "$MODEL" \
    --tp-size 8 --ep-size 8 \
    --quantization fp8 \
    --kv-cache-dtype fp8_e4m3 \
    --context-length "$CTX" \
    --mem-fraction-static 0.88 \
    --host "$HOST" --port "$PORT"
elif [ "$MODE" = "vllm_p7_tp8_ep8" ]; then
  echo "=== [vLLM v0.34.x TP8 + Expert Parallel · EC2 P7-Rubin 2 TB HBM4 · $MODEL @ $CTX Ctx] ==="
  exec vllm serve "$MODEL" \
    --tensor-parallel-size 8 \
    --enable-expert-parallel \
    --kv-cache-dtype fp8 \
    --max-model-len "$CTX" \
    --enable-prefix-caching \
    --gpu-memory-utilization 0.90 \
    --host "$HOST" --port "$PORT"
elif [ "$MODE" = "sglang_nvl72_ep72" ]; then
  echo "=== [SGLang NVL72 EP72 Disaggregated Template · P7-VeraRubin 20.7 TB HBM4] ==="
  echo "Export NCCL_NET_GDR_LEVEL=SYS and FI_PROVIDER=efa across NVL72 ranks; split Prefill (TP8) and Decode (DP9 x TP8 / EP72)."
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
