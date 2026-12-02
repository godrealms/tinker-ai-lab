#!/usr/bin/env bash
# Tinker AI — Edge Panther Lake / Ryzen AI P100 & Dec-2026 Runtime Launcher (Guide #73)
set -euo pipefail

MODE="edge_hw_audit"
MODEL="qwen3.5:35b-a3b-q4_k_m"
CTX="32768"
PORT="11434"

if [ "$MODE" = "edge_hw_audit" ]; then
  echo "=== [1/3] CPU, NPU & Memory Channel Check (RBK-100 / MT-U325 / MIO-5380) ==="
  lscpu 2>/dev/null | grep -E "Model name|CPU\(s\)|Thread" || sysctl -n machdep.cpu.brand_string
  echo "=== [2/3] Checking DDR5 DIMM Speed & Sideband ECC (Linux dmidecode / edac) ==="
  if command -v dmidecode >/dev/null 2>&1; then
    sudo dmidecode -t memory 2>/dev/null | grep -E "Size:|Speed:|Type Detail:|Error Correction" | head -n 20 || true
  fi
  echo "=== [3/3] Checking Edge NPU / iGPU Device Nodes ==="
  ls -la /dev/accel* /dev/dri/render* 2>/dev/null || echo "[INFO] No /dev/accel or /dev/dri nodes detected (macOS or headless)."
  exit 0
elif [ "$MODE" = "ollama_v04020" ]; then
  echo "=== [Ollama v0.40.20 · llama-server bump & mlxrunner Engram compaction] ==="
  export OLLAMA_HOST="127.0.0.1:$PORT"
  export OLLAMA_FLASH_ATTENTION=1
  export OLLAMA_KV_CACHE_TYPE=q8_0
  export OLLAMA_NUM_CTX="$CTX"
  ollama --version
  exec ollama serve
elif [ "$MODE" = "mlx_v0325_sdpa" ]; then
  echo "=== [MLX v0.32.5 · Vector SDPA D256/D512 & Pre-M5 Metal Memory Check] ==="
  python3 -c "import mlx.core as mx; print('MLX version:', mx.__version__, '| Default device:', mx.default_device())"
  exec python3 -m mlx_lm.server --model "$MODEL" --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "llamacpp_b12870" ]; then
  echo "=== [llama.cpp b12870 · Hexagon HMX F8_E4M3 / ALiBi non-FA fix / Q8_0 KV] ==="
  llama-server --version 2>&1 || true
  exec llama-server -m "$MODEL" \
    -ngl 99 -fa on \
    --cache-type-k q8_0 --cache-type-v q8_0 \
    -c "$CTX" --host 127.0.0.1 --port "$PORT"
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
