#!/usr/bin/env bash
set -euo pipefail

MODE="preflight"
MODEL="muse-glimmer-1.5:30b"
CTX="32768"
GTT_GB="160"
PORT="11434"
MODELS_DIR="/mnt/nvme-ai/ollama-models"

export OLLAMA_HOST="127.0.0.1:$PORT"
export OLLAMA_MODELS="$MODELS_DIR"
export OLLAMA_KV_CACHE_TYPE="q8_0"
export OLLAMA_FLASH_ATTENTION="1"
export OLLAMA_KEEP_ALIVE="15m"

echo "=== Tinker AI Lab: Ollama v0.40.25 & Strix Halo / N5 Max Launcher ==="
echo "Mode=$MODE | Model=$MODEL | CTX=$CTX | GTT=${GTT_GB}GB | Host=$OLLAMA_HOST"

if [ "$MODE" = "preflight" ]; then
  if command -v ollama >/dev/null 2>&1; then
    ollama --version
  else
    echo "WARN: ollama CLI not found on PATH."
  fi
  if [ -r /sys/class/drm/card0/device/mem_info_gtt_total ]; then
    echo "Linux GTT Total (bytes): $(cat /sys/class/drm/card0/device/mem_info_gtt_total)"
  fi
  if [ -r /proc/cmdline ]; then
    grep -Eo 'ttm.pages_limit=[0-9]+|amdgpu.gttsize=[0-9]+' /proc/cmdline || echo "INFO: default kernel ttm.pages_limit active."
  fi
  echo "Headless Linux sign-in check: Ollama v0.40.25 (#20662) skips auto-browser launch on SSH/headless hosts."
  echo "Recommended N5 Max / M1A Pro+ (128GB): GTT_GB=96 (ttm.pages_limit=25165824)"
  echo "Recommended F9A Pro (192GB PRO 495):   GTT_GB=160 (ttm.pages_limit=41943040)"
elif [ "$MODE" = "mlx_draft_ahead" ]; then
  echo "Starting Ollama v0.40.25 Apple Silicon MLX runner (draft-ahead #20590 & b13494 fallback)..."
  mkdir -p "$MODELS_DIR"
  OLLAMA_MAX_LOADED_MODELS=1 ollama serve &
  SERVER_PID=$!
  sleep 2
  trap 'kill "$SERVER_PID" 2>/dev/null || true' EXIT
  curl -sS "http://$OLLAMA_HOST/api/generate" \
    -H "Content-Type: application/json" \
    -d "{\"model\":\"$MODEL\",\"prompt\":\"Summarize MLX draft-ahead verification in two sentences.\",\"stream\":false,\"options\":{\"num_ctx\":$CTX}}"
elif [ "$MODE" = "molmoweb2_agent" ]; then
  echo "Testing Ollama v0.40.24+ MolmoWeb2 prompt renderer (literal markup preserved, thinking disabled)..."
  curl -sS "http://$OLLAMA_HOST/api/chat" \
    -H "Content-Type: application/json" \
    -d "{\"model\":\"$MODEL\",\"stream\":false,\"options\":{\"num_ctx\":$CTX,\"temperature\":0},\"messages\":[{\"role\":\"user\",\"content\":\"Return the exact literal text <div>Search</div> and do not emit thinking tokens.\"}]}"
elif [ "$MODE" = "strix_gtt_serve" ]; then
  echo "Serving $MODEL on Strix Halo / PRO 495 / N5 Max AI NAS (ROCm/Vulkan loopback, target ${GTT_GB}GB pool)..."
  mkdir -p "$MODELS_DIR"
  OLLAMA_NUM_PARALLEL=2 exec ollama serve
else
  echo "Unknown RUN_MODE: $MODE" >&2
  exit 1
fi
