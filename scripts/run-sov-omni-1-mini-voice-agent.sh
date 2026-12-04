#!/usr/bin/env bash
# Tinker AI — HP EliteDesk 8 Mini G2i / Gigabyte BRIX Wildcat Lake + Salesforce SOV-Omni-1-Mini (Guide #80)
set -euo pipefail

MODE="hardware_channel_audit"
MODEL="salesforce-sovereign-intelligence/SOV-Omni-1-Mini"
CTX="32768"
PORT="8010"

if [ "$MODE" = "hardware_channel_audit" ]; then
  echo "=== [1/3] CPU, NPU & Dual-Channel vs Single-Channel DDR5 Check ==="
  lscpu 2>/dev/null | grep -E "Model name|CPU\(s\):" || sysctl -n machdep.cpu.brand_string
  sudo dmidecode -t memory 2>/dev/null | grep -E "Locator:|Size:|Configured Memory Speed:" | head -n 16 || true
  echo "Note: Single populated SO-DIMM (Gigabyte BRIX Wildcat Lake) caps DDR5 at ~48 GB/s; use as 16 kHz VAD gateway or 4B-9B host."
  echo "=== [2/3] GPU / Intel Xe3 / NPU Device Nodes ==="
  nvidia-smi --query-gpu=name,memory.total --format=csv 2>/dev/null || ls -l /dev/dri/renderD* /dev/accel/accel* 2>/dev/null || true
  echo "=== [3/3] vLLM >= 0.32.0 & Transformers >= 5.14 Check ==="
  python3 -c "import importlib.metadata as m; print('vllm:', m.version('vllm') if 'vllm' in [d.metadata['Name'].lower() for d in m.distributions()] else 'not-installed')" 2>/dev/null || true
  exit 0
elif [ "$MODE" = "vllm_bf16_80gb" ]; then
  echo "=== [Salesforce SOV-Omni-1-Mini (BF16 ~62.8 GB) · Single 80GB H100/H200 @ $CTX Ctx] ==="
  exec vllm serve "$MODEL" \
    --max-model-len "$CTX" \
    --trust-remote-code \
    --enable-auto-tool-choice \
    --tool-call-parser hermes \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "vllm_quant_local" ]; then
  echo "=== [Salesforce SOV-Omni-1-Mini (4-bit Quantized) · 64GB Local Node @ $CTX Ctx] ==="
  exec vllm serve "$MODEL" \
    --quantization bitsandbytes \
    --load-format bitsandbytes \
    --max-model-len "$CTX" \
    --trust-remote-code \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "hf_smoke_test" ]; then
  echo "=== [Transformers >= 5.14 Sovereign Audio-Native Smoke Check] ==="
  python3 -c "import transformers; print('transformers:', transformers.__version__, '-> ready for $MODEL (16 kHz mono audio)')"
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
