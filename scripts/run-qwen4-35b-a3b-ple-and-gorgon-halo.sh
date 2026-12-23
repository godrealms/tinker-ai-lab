#!/usr/bin/env bash
# Tinker AI — ThinkCentre X Ultra / TOPC TXA2 / Dell RTX Spark + Qwen4-35B-A3B (Guide #81)
set -euo pipefail

MODE="llamacpp_mtp"
QUANT="Q4_K_M"
CTX="131072"
PORT="8080"

if [ "$MODE" = "hardware_ple_audit" ]; then
  echo "=== [1/3] Unified Memory / UMA & GPU Topology ==="
  free -h 2>/dev/null || sysctl -n hw.memsize
  nvidia-smi --query-gpu=name,memory.total --format=csv 2>/dev/null || rocm-smi --showmeminfo vram gtt 2>/dev/null || true
  echo "=== [2/3] NVMe PCIe Link Width Check (Verify PCIe 4.0 x4 Slot for Qwen4 20.5B PLE Offload) ==="
  lspci -vv 2>/dev/null | grep -E "Non-Volatile memory|LnkSta:" | head -n 20 || true
  echo "=== [3/3] Runtime Version Gate (llama.cpp >= b12969 / Ollama >= v0.40.21) ==="
  llama-server --version 2>/dev/null | head -n 3 || true
  ollama --version 2>/dev/null || true
  exit 0
elif [ "$MODE" = "llamacpp_mtp" ]; then
  echo "=== [llama.cpp >= b12969 · Qwen4-35B-A3B ($QUANT) + 2B MTP Speculative Decoding @ $CTX Ctx] ==="
  exec llama-server -hf "ggml-org/Qwen4-35B-A3B-GGUF:$QUANT" \
    --spec-type draft-mtp \
    --spec-draft-n-max 3 \
    -fa on \
    -c "$CTX" \
    -ngl 999 \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "ollama_ple" ]; then
  echo "=== [Ollama >= v0.40.21 · Qwen4-35B-A3B Disk-Streamed PLE + 4GB MoE Host Cache] ==="
  export OLLAMA_FLASH_ATTENTION=1
  export OLLAMA_KV_CACHE_TYPE=q4_0
  export LLAMA_ARG_MOE_CACHE_MIB=4096
  exec ollama run "qwen4:35b-a3b-$QUANT"
elif [ "$MODE" = "vllm_fp8" ]; then
  echo "=== [vLLM Day-0 Qwen4-35B-A3B-FP8 · 192GB TOPC TXA2 / Blackwell Server @ $CTX Ctx] ==="
  exec vllm serve Qwen/Qwen4-35B-A3B-FP8 \
    --max-model-len "$CTX" \
    --kv-cache-dtype fp8 \
    --enable-prefix-caching \
    --host 127.0.0.1 --port "$PORT"
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
