#!/usr/bin/env bash
# Tinker AI — Mistral 5 Nano (NemoChonk-95B-A7B) vLLM MTP-3 & Ollama v0.40.23 MLX Paging Launcher
set -euo pipefail

MODE="vllm-mtp3"
MODEL_REPO="mistralai/NemoChonk-Nano-95B-A7B-Preview"
GGUF_PATH="./models/NemoChonk-Nano-95B-A7B-Preview-Q4_K_M.gguf"
MAX_MODEL_LEN="131072"
MTP_TOKENS="3"
PORT="8000"

case "$MODE" in
  vllm-mtp3)
    echo "=== [1/2] Checking GPU VRAM for Native MXFP4 (~58.9-63.4 GiB weights) ==="
    nvidia-smi --query-gpu=name,memory.total,memory.free --format=csv,noheader || true
    echo "=== [2/2] Starting vLLM with Mistral native config + MTP depth=$MTP_TOKENS ==="
    exec vllm serve "$MODEL_REPO" \
      --host 127.0.0.1 \
      --port "$PORT" \
      --tokenizer-mode mistral \
      --config-format mistral \
      --load-format mistral \
      --speculative-config "{\"method\": \"mtp\", \"num_speculative_tokens\": $MTP_TOKENS}" \
      --reasoning-parser mistral \
      --tool-call-parser mistral \
      --enable-auto-tool-choice \
      --max-model-len "$MAX_MODEL_LEN"
    ;;
  llamacpp-gguf)
    echo "=== [1/2] Verifying Local GGUF Artifact ==="
    ls -lh "$GGUF_PATH"
    echo "=== [2/2] Launching llama-server on Unified Memory / Multi-GPU ==="
    exec llama-server \
      -m "$GGUF_PATH" \
      --host 127.0.0.1 \
      --port "$PORT" \
      -c "$MAX_MODEL_LEN" \
      -ngl 99 \
      -fa on \
      -ctk q8_0 -ctv q8_0
    ;;
  ollama-mlx-paging)
    echo "=== [1/3] Checking Ollama >= v0.40.23 & Apple Silicon MLX Environment ==="
    ollama --version || true
    sysctl -n machdep.cpu.brand_string hw.memsize 2>/dev/null || uname -a
    echo "=== [2/3] Inspecting Active Models & MLX Conversation Cache Footprint ==="
    ollama ps || true
    du -sh "${HOME}/.ollama" 2>/dev/null || true
    echo "=== [3/3] Reminder: Ollama v0.40.23 MLX Conversation Paging Bounds ==="
    echo " - Inactive MLX chat checkpoints page automatically to disk (no prompt re-prefill on return)."
    echo " - Built-in bounds: 24-hour expiration and 10GB storage cap."
    echo " - For Swift apps using mlx-swift >= 0.33.1 without TB5 RDMA, pass traits: [] to strip ~1MB JACCL."
    ;;
  *)
    echo "Unknown MODE=$MODE (use vllm-mtp3 | llamacpp-gguf | ollama-mlx-paging)" >&2
    exit 1
    ;;
esac
