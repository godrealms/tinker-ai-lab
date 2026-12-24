#!/usr/bin/env bash
set -euo pipefail
# Intel Arc Pro B65 Super / B70 (32GB GDDR6 · 608 GB/s) + OpenBMB MiniCPM5-15B-A2.5B & Ai2 Olmicro 2.7B
MODE="minicpm5_sycl"
ONEAPI="/opt/intel/oneapi"
MINICPM5_PATH="/models/MiniCPM5-15B-A2.5B-Q4_K_M.gguf"
OLMICRO_PATH="/models/Olmicro-2.7B-Q8_0.gguf"
PORT="8080"

if [ -f "$ONEAPI/setvars.sh" ]; then
  # shellcheck disable=SC1091
  source "$ONEAPI/setvars.sh" --force >/dev/null 2>&1 || true
fi

if [ "$MODE" = "audit" ]; then
  echo "=== [1/3] Intel Xe2 Battlemage (Arc Pro B65 Super / B70) Level Zero Devices ==="
  sycl-ls 2>/dev/null | grep -i "level_zero:gpu" || echo "[WARN] sycl-ls not found or no Level Zero GPU visible"
  lspci -nn | grep -iE "VGA|Display" | grep -i Intel || true
  echo "=== [2/3] Resizable BAR (ReBAR) & PCIe Link Width Check ==="
  lspci -vv 2>/dev/null | grep -E "Intel.*Arc|Memory at|LnkSta:|Resizable BAR" | head -n 24 || true
  echo "Note: Arc Pro B65 Super draws 260-280W (B70 230W); for 4x 128GB blower builds verify >=1300W PSU & 2-slot intake clearance."
  echo "=== [3/3] Runtime Readiness (llama-server SYCL / Ollama) ==="
  llama-server --version 2>/dev/null || true
  exit 0
elif [ "$MODE" = "minicpm5_sycl" ]; then
  echo "=== [llama.cpp SYCL · MiniCPM5-15B-A2.5B on Arc Pro B65 Super 32GB (608 GB/s) · 131K Ctx] ==="
  export ZES_ENABLE_SYSMAN=1
  export SYCL_PI_LEVEL_ZERO_USE_IMMEDIATE_COMMANDLISTS=1
  exec llama-server \
    -m "$MINICPM5_PATH" \
    -ngl 999 \
    -c 131072 \
    -fa on \
    --cache-type-k q8_0 --cache-type-v q8_0 \
    --jinja \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "minicpm5_3gb_edge" ]; then
  echo "=== [On-Device 3GB RAM Bounded Mode · MiniCPM5-15B-A2.5B LES 1.0 Prefetch-Routing (~30 tok/s)] ==="
  exec llama-server \
    -m "$MINICPM5_PATH" \
    --mmap \
    -ngl 0 \
    -c 32768 \
    -fa on \
    --cache-type-k q4_0 --cache-type-v q4_0 \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "olmicro_64k" ]; then
  echo "=== [Ai2 Olmicro 2.7B Hybrid 4:1 Gated DeltaNet NoPE · 64K Ctx (~1.55 GiB KV, -79% vs Full Attn)] ==="
  exec llama-server \
    -m "$OLMICRO_PATH" \
    -ngl 999 \
    -c 65536 \
    -fa on \
    --host 127.0.0.1 --port "$PORT"
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
