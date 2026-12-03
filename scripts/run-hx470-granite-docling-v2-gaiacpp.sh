#!/usr/bin/env bash
# Tinker AI — Ryzen AI 9 HX 470 (PN55 / ER947-AI) + Granite Vision 5.0 / Docling V2 + GAIA 0.27 gaiacpp (Guide #76)
set -euo pipefail

MODE="hx470_preflight"
DOCLING_REPO="ibm-granite/granite-docling-v2-2b"
INPUT_FILE="./sample-invoice.pdf"
PORT="8000"

if [ "$MODE" = "hx470_preflight" ]; then
  echo "=== [1/3] CPU & DDR5-5600 Memory Check (PN55 up to 96GB / ER947-AI up to 128GB) ==="
  lscpu 2>/dev/null | grep -E "Model name|CPU\(s\):" || sysctl -n machdep.cpu.brand_string
  free -h 2>/dev/null || vm_stat | head -n 6
  echo "=== [2/3] XDNA 2 NPU (55 TOPS) & Radeon 890M (RDNA 3.5) Visibility ==="
  ls -l /dev/accel/accel* /dev/kfd 2>/dev/null || echo "Note: Ensure Linux amdxdna + ROCm drivers are loaded."
  echo "=== [3/3] AMD GAIA 0.27 gaiacpp Binary Size Check (~11-18.6 MB vs 412 MB gaiapy) ==="
  command -v gaiacpp >/dev/null && ls -lh "$(command -v gaiacpp)" || echo "gaiacpp not in PATH (install AMD GAIA v0.27+)"
  exit 0
elif [ "$MODE" = "docling_v2_ocr" ]; then
  echo "=== [IBM Granite Docling V2 ($DOCLING_REPO) End-to-End DocLang Conversion] ==="
  docling --pipeline vlm --vlm-model "$DOCLING_REPO" --to md "$INPUT_FILE"
elif [ "$MODE" = "granite_vision5_vllm" ]; then
  echo "=== [IBM Granite Vision 5.0-4B (Apache 2.0) Multi-Panel Chart & Table VLM] ==="
  exec vllm serve ibm-granite/granite-vision-5.0-4b \
    --max-model-len 16384 \
    --limit-mm-per-prompt '{"image":4}' \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "gaiacpp_agent" ]; then
  echo "=== [AMD GAIA 0.27 gaiacpp Native C++ MCP Agent (with #6008 GPU/CPU fallback guard)] ==="
  # Known GAIA v0.27.0 issue #6008: certain NPU profiles return empty chat replies; use gpu/cpu profile until patched.
  export GAIA_EXECUTION_PROFILE="${GAIA_EXECUTION_PROFILE:-gpu}"
  exec gaiacpp chat --profile "$GAIA_EXECUTION_PROFILE" --skills office-docs,report-from-sources,log-triage
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
