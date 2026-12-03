#!/usr/bin/env bash
# Tinker AI — Khadas Mind Pro 96GB / ASUS NUC 16 Pro / GIGAIPC + Ai2 MolmoWeb 2 & DR-Tulu2-4B (Guide #77)
set -euo pipefail

MODE="pantherlake_preflight"
MOLMO_MODEL="allenai/molmoweb2_9B"
CTX="65536"
PORT="8005"

if [ "$MODE" = "pantherlake_preflight" ]; then
  echo "=== [1/3] CPU, Memory Speed (LPDDR5X-9600 153.6 GB/s vs DDR5-7200 115.2 GB/s) & Xe3 UMA ==="
  lscpu 2>/dev/null | grep -E "Model name|CPU\(s\):" || sysctl -n machdep.cpu.brand_string
  sudo dmidecode -t memory 2>/dev/null | grep -E "Type:|Configured Memory Speed:|Size:" | head -n 12 || true
  ls -l /dev/dri/renderD* /dev/accel/accel* 2>/dev/null || echo "Info: Check Linux 6.18+ xe + intel_vpu drivers."
  echo "=== [2/3] Khadas Mind Link PCIe 5.0 x4 (128 GT/s) Dock / Discrete GPU Check ==="
  lspci -nn 2>/dev/null | grep -Ei "VGA|3D|Display|NVIDIA|Intel" || true
  echo "=== [3/3] Playwright HiDPI Scale Guard (0-1000 Normalized Pixel Space) ==="
  echo "Ensure browser viewport uses device_scale_factor=1 so 0-1000 clicks map 1:1 without HiDPI 2x offset."
  exit 0
elif [ "$MODE" = "molmoweb2_vllm" ]; then
  echo "=== [Ai2 MolmoWeb 2 ($MOLMO_MODEL) · Pure-Screenshot Web Agent @ $CTX Ctx] ==="
  exec vllm serve "$MOLMO_MODEL" \
    --max-model-len "$CTX" \
    --kv-cache-dtype fp8 \
    --enable-auto-tool-choice \
    --tool-call-parser hermes \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "drtulu2_128k_vllm" ]; then
  echo "=== [Ai2 DR-Tulu2-4B (allenai/DR-Tulu2-4B) · 128K RL Deep-Research Agent] ==="
  exec vllm serve "allenai/DR-Tulu2-4B" \
    --max-model-len 131072 \
    --kv-cache-dtype fp8 \
    --enable-auto-tool-choice \
    --tool-call-parser hermes \
    --host 127.0.0.1 --port "$((PORT + 1))"
elif [ "$MODE" = "dual_mindlink_split" ]; then
  echo "=== [Dual-Engine Split: Mind Graphics 2 RTX 5060 Ti 16GB (MolmoWeb2-9B) + 96GB Xe3 (DR-Tulu2-4B)] ==="
  echo "Pin CUDA_VISIBLE_DEVICES=0 for MolmoWeb2-9B on RTX 5060 Ti (448 GB/s GDDR7); keep Xe3 UMA for 128K DR-Tulu2-4B."
  CUDA_VISIBLE_DEVICES=0 exec vllm serve "allenai/molmoweb2_9B" \
    --max-model-len "$CTX" \
    --kv-cache-dtype fp8 \
    --gpu-memory-utilization 0.88 \
    --host 127.0.0.1 --port "$PORT"
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
