#!/usr/bin/env bash
# Tinker AI — HP ZBook Ultra G3a (192GB) / GUNNIR Arc Pro B70 MXM (32GB ECC) & Recursive Flint 1.1 Launcher (Guide #91)
set -euo pipefail

MODE="vllm_nvfp4_gguf"
GGUF="./models/flint-v1.1-nvfp4.gguf"
CTX="65536"
SGL_SCRIPT="serve_h200.sh"
PORT="8000"

echo "=== [Host & Accelerator Audit] ==="
free -h 2>/dev/null || vm_stat 2>/dev/null | head -n 6 || true
command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi --query-gpu=name,memory.total,memory.free --format=csv || true
command -v rocm-smi >/dev/null 2>&1 && rocm-smi --showmeminfo vram 2>/dev/null || true
command -v xpu-smi >/dev/null 2>&1 && xpu-smi discovery 2>/dev/null | head -n 12 || true

if [ "$MODE" = "audit" ]; then
  echo "[INFO] Flint 1.1 (39.8B total / 2.5B active, 14 full-attn NoPE + 35 SWA-513 layers, 256K ctx):"
  echo "  - BF16 weights: ~80 GB -> fits HP ZBook Ultra G3a 192GB (160GB UMA pool) or 80GB+ datacenter GPU."
  echo "  - NVFP4 / Q4_K_M weights: ~23-24 GB -> fits 32GB GPUs (GUNNIR Arc Pro B70 MXM / RTX 5090)."
  echo "  - Keep default BF16 KV cache on vLLM to avoid attention-sink incompatibilities with experimental FP4 KV."
  exit 0
elif [ "$MODE" = "vllm_nvfp4_gguf" ]; then
  echo "=== [vLLM NVFP4 GGUF] Serving RecursiveSI/flint-nvfp4-gguf (ctx=$CTX, port=$PORT) ==="
  exec vllm serve RecursiveSI/flint-nvfp4-gguf \
    --hf-config-path RecursiveSI/flint \
    --tokenizer RecursiveSI/flint \
    --max-model-len "$CTX" \
    --enable-auto-tool-choice \
    --tool-call-parser glm47 \
    --reasoning-parser glm47 \
    --exclude-tools-when-tool-choice-none \
    --port "$PORT"
elif [ "$MODE" = "vllm_bf16" ]; then
  echo "=== [vLLM BF16] Serving RecursiveSI/flint-v1.1 (ctx=$CTX, port=$PORT) ==="
  exec vllm serve RecursiveSI/flint-v1.1 \
    --max-model-len "$CTX" \
    --enable-auto-tool-choice \
    --tool-call-parser glm47 \
    --reasoning-parser glm47 \
    --exclude-tools-when-tool-choice-none \
    --port "$PORT"
elif [ "$MODE" = "llamacpp_local" ]; then
  echo "=== [llama.cpp] Serving $GGUF (ctx=$CTX, all 49 layers on GPU/UMA) ==="
  exec llama-server -m "$GGUF" \
    --gpu-layers 50 -c "$CTX" \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "sglang_kit" ]; then
  echo "=== [SGLang Repo Kit] Building & Launching RecursiveSI/flint-v1.1 ($SGL_SCRIPT) ==="
  huggingface-cli download RecursiveSI/flint-v1.1 --local-dir ./flint-v1.1
  docker build -t flint-sglang ./flint-v1.1/sglang
  exec docker run --rm --name flint-sglang --gpus '"device=0"' --ipc=host \
    -p "127.0.0.1:$PORT:30000" \
    -v "$PWD/flint-v1.1:/model" -e MODEL=/model \
    flint-sglang bash "/model/sglang/$SGL_SCRIPT"
else
  echo "Unknown SERVE_MODE=$MODE" >&2
  exit 1
fi
