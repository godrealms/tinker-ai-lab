#!/usr/bin/env bash
# Tinker AI — MSI PRO MAX EDGE AI+ (128GB Strix Halo) & Quark-150M-1M (llama.cpp PR #34041) Runner
set -euo pipefail

MODE="msi-uma-audit"
QUARK_GGUF_REPO="empero-ai/Quark-150M-1M-Base-GGUF"
CTX_SIZE="131072"
PORT="8080"

case "$MODE" in
  msi-uma-audit)
    echo "=== [1/3] Checking AMD Strix Halo 128GB LPDDR5X-8000 & Linux GTT Limit ==="
    free -h || true
    if [ -r /sys/module/amdgpu/parameters/gttsize ]; then
      echo "amdgpu.gttsize (MiB): $(cat /sys/module/amdgpu/parameters/gttsize)"
    else
      echo "INFO: amdgpu.gttsize not exposed (Windows BIOS UMA cap is 96GB; Linux recommends amdgpu.gttsize=110592)."
    fi
    echo "=== [2/3] Checking Radeon 8060S (40-CU) & 2.5GbE RTL8125BG Topology ==="
    lspci -nn 2>/dev/null | grep -iE "8060S|Radeon|RTL8125|Wi-Fi" || true
    echo "=== [3/3] Memory-Wall Roofline Reference ==="
    echo " - MSI PRO MAX EDGE AI+ (128GB LPDDR5X-8000 @ ~256 GB/s): 96GB-110GB UMA fits 70B-120B Q4_K_M / Mistral 5 Nano 95B."
    echo " - AMD / Taalas HC1 (6nm Mask-ROM): ~17,000 tok/s per user for fixed Llama 3.1 8B (~2-mo mask respin for new base models)."
    ;;
  quark-1m-server)
    echo "=== Launching QuarkForCausalLM (165M · 12 SWA-256+Conv + 4 YaRN GQA) on Single-Device llama.cpp ==="
    echo "NOTE: Requires llama.cpp build containing PR #34041. Tensor-splitting is natively disabled due to Layer-0 value residuals."
    if [ -f "$QUARK_GGUF_REPO" ]; then
      exec llama-server -m "$QUARK_GGUF_REPO" -c "$CTX_SIZE" -fa on --cache-type-k q8_0 --cache-type-v q8_0 --host 127.0.0.1 --port "$PORT"
    else
      exec llama-server -hf "$QUARK_GGUF_REPO" -c "$CTX_SIZE" -fa on --cache-type-k q8_0 --cache-type-v q8_0 --host 127.0.0.1 --port "$PORT"
    fi
    ;;
  *)
    echo "Unknown MODE=$MODE (use msi-uma-audit | quark-1m-server)" >&2
    exit 1
    ;;
esac
