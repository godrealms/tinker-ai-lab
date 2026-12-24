#!/usr/bin/env bash
# Tinker AI — llama.cpp v1.2.0 (--service-sock & O_DIRECT MoE) + Perplexity Hydra 1 Flash Launcher (Guide #97)
set -euo pipefail

MODE="audit"
SOCK_PATH="/tmp/tinker-llama-v12/llama-service.sock"
GGUF_PATH="./models/Bienenelfe-Mini-11.9B-A0.65B-Q4_K_M.gguf"
HYDRA_DIR="./models/hydra-1-flash"
TP="4"

if [ "$MODE" = "audit" ]; then
  echo "=== [llama.cpp v1.2.0 + Hydra 1 Flash / Bienenelfe-Mini Preflight Audit] ==="
  if command -v llama-server >/dev/null 2>&1; then
    llama-server --version 2>&1 | head -n 3 | sed 's/^/[LLAMA.CPP] /'
  else
    echo "[INFO] llama-server not in PATH (require ggml-org/llama.cpp >= v1.2.0 / ggml v1.3.0)"
  fi
  SOCK_DIR="$(dirname "$SOCK_PATH")"
  echo "[ACL CHECK] Target socket directory: $SOCK_DIR (must enforce chmod 0750/0700; anyone with write access to .sock controls llama service)"
  if command -v nvidia-smi >/dev/null 2>&1; then
    nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader | sed 's/^/[GPU] /'
  fi
  echo "[BUDGET] Bienenelfe-Mini (11.9B-A0.65B, 262K ctx) fits 8GB-16GB GPUs; Perplexity Hydra 1 Flash (321B FP8-GPTQ) requires ~325GB weights + KV (>=384GB VRAM across TP=4/8)."
  exit 0
elif [ "$MODE" = "llamacpp_service_daemon" ]; then
  SOCK_DIR="$(dirname "$SOCK_PATH")"
  mkdir -p "$SOCK_DIR"
  chmod 0700 "$SOCK_DIR"
  umask 0077
  echo "=== [llama.cpp v1.2.0 Service Mode] Starting background control socket at $SOCK_PATH (umask 0077) ==="
  exec llama-server --service-sock "$SOCK_PATH"
elif [ "$MODE" = "llamacpp_bienenelfe_http" ]; then
  echo "=== [llama.cpp v1.2.0] Serving $GGUF_PATH on 127.0.0.1:8080 (Flash-Attn + Q8_0 KV) ==="
  exec llama-server \
    -m "$GGUF_PATH" \
    --host 127.0.0.1 \
    --port 8080 \
    -ngl 999 \
    -fa on \
    -ctk q8_0 \
    -ctv q8_0 \
    -c 65536
elif [ "$MODE" = "vllm_hydra1_flash_fp8" ]; then
  echo "=== [vLLM Offline] Serving Perplexity Hydra 1 Flash (321B FP8-GPTQ) from $HYDRA_DIR (TP=$TP) ==="
  export HF_HUB_OFFLINE=1
  export VLLM_USE_V1=1
  exec vllm serve "$HYDRA_DIR" \
    --host 127.0.0.1 \
    --port 8000 \
    --tensor-parallel-size "$TP" \
    --enable-expert-parallel \
    --max-model-len 131072 \
    --enable-auto-tool-choice \
    --trust-remote-code
else
  echo "Unknown RUN_MODE=$MODE (expected: audit | llamacpp_service_daemon | llamacpp_bienenelfe_http | vllm_hydra1_flash_fp8)" >&2
  exit 1
fi
