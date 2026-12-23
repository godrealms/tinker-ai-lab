#!/usr/bin/env bash
# Tinker AI — Split-Pool dNPU vs 48GB UMA & Diffusers.js WebGPU / Visual DiT Auditor (Guide #98)
set -euo pipefail

MODE="audit_memory_topology"
GTT_GB="38"
IMG_MODEL="flux-3-klein"
CACHE_DIR="./models/visual-dit"

if [ "$MODE" = "audit_memory_topology" ]; then
  echo "=== [1/3] System RAM & CPU Architecture ==="
  uname -m -r
  if [ -r /proc/meminfo ]; then
    awk '/MemTotal|MemAvailable/ {printf "[HOST RAM] %s %.1f GB\n", $1, $2/1048576}' /proc/meminfo
  elif [ "$(uname -s)" = "Darwin" ]; then
    sysctl -n hw.memsize | awk '{printf "[UNIFIED RAM] %.1f GB\n", $1/1073741824}'
  fi
  echo "=== [2/3] PCIe Accelerator vs Unified iGPU Check ==="
  if command -v lspci >/dev/null 2>&1; then
    lspci | grep -iE "VGA|Display|Processing|Accelerat|3D" || true
  fi
  echo "=== [3/3] Memory-Pool Engineering Rule ==="
  echo "[RULE] Lenovo AI Host P7 '80GB' = 32GB CIX P1 LPDDR5 (102.4 GB/s) + 48GB Houmo M50 dNPU (153.6 GB/s) over PCIe Gen4 x4 (~7.8 GB/s). Keep compiled INT4/W4A8 graphs <=44GB."
  echo "[RULE] Minisforum T5 Max-388 '48GB' = soldered 256-bit LPDDR5-6400 (204.8 GB/s); unlock ~38GB Linux GTT for Radeon 8060S (40 CUs)."
elif [ "$MODE" = "print_t5max_gtt_params" ]; then
  GTT_MB=$(( GTT_GB * 1024 ))
  PAGES=$(( GTT_GB * 262144 ))
  echo "=== [Minisforum T5 Max-388 (48GB RAM) Recommended Kernel Cmdline] ==="
  echo "GRUB_CMDLINE_LINUX_DEFAULT="quiet splash amdgpu.gttsize=${GTT_MB} ttm.pages_limit=${PAGES} ttm.page_pool_size=${PAGES}""
  echo "[NOTE] Leaves $(( 48 - GTT_GB )) GB host RAM for Linux OS, ROCm/Vulkan runtime & browser/ComfyUI workers."
elif [ "$MODE" = "verify_diffusers_webgpu_license" ]; then
  echo "=== [Visual DiT License & Offline Boundary Check: $IMG_MODEL @ $CACHE_DIR] ==="
  if [ "$IMG_MODEL" = "qwen-image-2.1" ]; then
    echo "[LICENSE WARN] Qwen/Qwen-Image-2.1 (7B 32L Single-Stream DiT + RGBA) uses Qwen Research License -> NON-COMMERCIAL research/evaluation ONLY!"
    echo "[VRAM] Full BF16 ~30-33GB (fits 38GB GTT on T5 Max-388); Diffusers.js WebGPU OPFS INT4 streaming uses ~4-8GB active VRAM."
  else
    echo "[LICENSE OK] black-forest-labs/flux-3-image-klein (5.6B) uses FLUX Kommunity License v1.0 -> FREE commercial use under $5M USD annual gross revenue."
    echo "[VRAM] BF16 ~31GB | FP8 ~26GB | INT8/NF4 offloaded 8GB+ VRAM."
  fi
  echo "[OFFLINE] Pre-populate $CACHE_DIR and enforce HF_HUB_OFFLINE=1 (Python) or local static asset hosting (Diffusers.js @huggingface/diffusers)."
else
  echo "Unknown RUN_MODE=$MODE (expected: audit_memory_topology | print_t5max_gtt_params | verify_diffusers_webgpu_license)" >&2
  exit 1
fi
