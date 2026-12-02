#!/usr/bin/env bash
# Tinker AI — Surface RTX Spark / ASRock AI BOX-A395 Sovereign Audit (Guide #74)
set -euo pipefail

MODE="telemetry_audit"
MODEL="/opt/models/Tess-4.5-26B-A3B-Q4_K_M.gguf"
CTX="65536"
PORT="8000"

if [ "$MODE" = "telemetry_audit" ]; then
  echo "=== [1/3] Checking Outbound Telemetry / Fleet Daemons ==="
  ps aux | grep -iE "nvidia-fleet|telemetry|dcgm|nvsm" | grep -v grep || echo "[OK] No active Fleet Intelligence or DCGM telemetry daemon."
  echo "=== [2/3] Checking Offline Env Flags (HF_HUB_OFFLINE / DO_NOT_TRACK) ==="
  echo "HF_HUB_OFFLINE=${HF_HUB_OFFLINE:-0} | DO_NOT_TRACK=${DO_NOT_TRACK:-0} | OLLAMA_NO_TELEMETRY=${OLLAMA_NO_TELEMETRY:-0}"
  echo "=== [3/3] Checking Unified Memory & GPU Visibility ==="
  free -h 2>/dev/null || vm_stat | head -n 8
  nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader 2>/dev/null || rocm-smi --showmeminfo vram 2>/dev/null || true
  exit 0
elif [ "$MODE" = "spark_gb10_vllm" ]; then
  echo "=== [Surface RTX Spark Dev Box · GB10 128GB LPDDR5X-9400 · 300 GB/s] ==="
  export HF_HUB_OFFLINE=1
  export DO_NOT_TRACK=1
  export VLLM_NO_USAGE_STATS=1
  exec vllm serve "$MODEL" \
    --gpu-memory-utilization 0.88 \
    --max-model-len "$CTX" \
    --kv-cache-dtype fp8 \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "a395_strix_llamacpp" ]; then
  echo "=== [ASRock AI BOX-A395 · Ryzen AI Max+ 395 128GB LPDDR5X-8000 · 256 GB/s] ==="
  export HF_HUB_OFFLINE=1
  export DO_NOT_TRACK=1
  exec llama-server -m "$MODEL" \
    -ngl 99 -fa on \
    --cache-type-k q8_0 --cache-type-v q8_0 \
    -c "$CTX" --host 127.0.0.1 --port "$PORT"
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
