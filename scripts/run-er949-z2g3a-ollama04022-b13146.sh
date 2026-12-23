#!/usr/bin/env bash
set -euo pipefail
# Tinker AI — MINIX ER949-AI Ultra & HP Z2 Mini G3a (192GB Ryzen AI Max+ PRO 495)
# Runtimes: llama.cpp b13146 (Graph-Level moe-cache PR #33963) & Ollama v0.40.22-rc (Persisted MLX Cache)
MODE="${1:-audit}"
GGUF_PATH="/models/Qwen4-35B-A3B-Q8_0.gguf"
OLLAMA_MODEL="qwen4:35b-a3b"
CTX_SIZE="65536"
BIND_HOST="127.0.0.1"
API_KEY="local-er949-key-change-me"
PORT="8080"

export HF_HUB_OFFLINE=1
export TRANSFORMERS_OFFLINE=1
export OLLAMA_NO_CLOUD=1

if [ "$MODE" = "audit" ]; then
  echo "=== [1/4] 192GB Unified Memory & 160GB UMA/GTT Pool Audit ==="
  free -h
  dmesg 2>/dev/null | grep -iE "amdgpu.*(VRAM|GTT)" | tail -n 6 || true
  command -v rocm-smi >/dev/null 2>&1 && rocm-smi --showmeminfo vram gtt || true
  echo "=== [2/4] High-Speed Interconnect Audit (Dual 10GbE / USB4 v2 80Gbps / TB4) ==="
  ip -br link show 2>/dev/null || true
  lspci 2>/dev/null | grep -iE "10-Gigabit|X550|AQC113|USB4|Thunderbolt" || true
  echo "=== [3/4] Dual PCIe 4.0 x4 NVMe Storage Check ==="
  lsblk -d -o NAME,MODEL,SIZE,TRAN 2>/dev/null | grep -iE "NAME|nvme" || true
  echo "=== [4/4] Runtime Versions (Target: llama.cpp b13146+ / Ollama v0.40.22+) ==="
  command -v llama-server >/dev/null 2>&1 && llama-server --version || echo "[INFO] llama-server not in PATH"
  command -v ollama >/dev/null 2>&1 && ollama --version || echo "[INFO] ollama not in PATH"
  exit 0
elif [ "$MODE" = "serve_llamacpp_b13146" ]; then
  echo "=== [llama.cpp b13146 · 160GB UMA + OCP FP8 KV + Graph-Level moe-cache] ==="
  exec llama-server \
    -m "$GGUF_PATH" \
    -c "$CTX_SIZE" \
    -ngl 999 \
    -fa on \
    -ctk f8_e4m3 -ctv f8_e4m3 \
    --cache-ram 16384 \
    --host "$BIND_HOST" --port "$PORT" \
    --api-key "$API_KEY"
elif [ "$MODE" = "serve_ollama_04022" ]; then
  echo "=== [Ollama v0.40.22-rc · Persisted Conversation Cache & Offline Mode] ==="
  export OLLAMA_HOST="${BIND_HOST}:${PORT}"
  export OLLAMA_FLASH_ATTENTION=1
  export OLLAMA_KV_CACHE_TYPE=q8_0
  export OLLAMA_KEEP_ALIVE=30m
  echo "[INFO] Starting ollama serve on ${OLLAMA_HOST}; preload model: ${OLLAMA_MODEL}"
  exec ollama serve
else
  echo "Usage: $0 {audit|serve_llamacpp_b13146|serve_ollama_04022}" >&2
  exit 1
fi
