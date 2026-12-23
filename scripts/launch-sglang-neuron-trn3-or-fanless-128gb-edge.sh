#!/usr/bin/env bash
# Tinker AI — SGLang-Neuron v0.1.0 (Trainium3/Trn2) & Fanless 128GB Panther Lake / 192GB Gorgon Halo Launcher
set -euo pipefail

MODE="sglang-neuron"
MODEL_PATH="openai/gpt-oss-120b"
TP_SIZE="8"
MAX_RUNNING_REQ="32"
PORT="30000"

case "$MODE" in
  sglang-neuron)
    echo "=== [1/3] Checking AWS Neuron Devices & EFA Fabric (for NIXL Disaggregation) ==="
    neuron-ls 2>/dev/null || echo "WARN: neuron-ls not found (run inside AWS SGLang-Neuron DLC)."
    fi_info -p efa 2>/dev/null | head -n 12 || echo "INFO: EFA provider not detected (single-node aggregated mode)."

    echo "=== [2/3] Verifying SGLANG_PLATFORM=neuron Plugin Entry Point ==="
    export SGLANG_PLATFORM=neuron
    python3 -c "import sglang, torch_neuronx; print('sglang:', sglang.__version__, 'torch_neuronx:', torch_neuronx.__version__)" || true

    echo "=== [3/3] Starting SGLang-Neuron Server (Startup Graph Pre-Compilation Active) ==="
    exec python3 -m sglang.launch_server \
      --model-path "$MODEL_PATH" \
      --tp-size "$TP_SIZE" \
      --max-running-requests "$MAX_RUNNING_REQ" \
      --host 127.0.0.1 \
      --port "$PORT"
    ;;
  edge-bandwidth-audit)
    echo "=== [1/3] Checking Memory Speed & Channel Geometry (DDR5-5600 vs DDR5-7200 vs LPDDR5X-8533) ==="
    if command -v dmidecode >/dev/null 2>&1; then
      sudo dmidecode -t memory | grep -E "Size:|Configured Memory Speed:|Type:|Part Number:" | head -n 24 || true
    else
      free -h || true
    fi
    echo "=== [2/3] Checking Fanless TDP / Thermal Envelope & GPU/NPU Nodes ==="
    ls -la /dev/dri /dev/accel 2>/dev/null || true
    for z in /sys/class/thermal/thermal_zone*; do
      [ -f "$z/type" ] && printf "%s: %s mC\n" "$(cat "$z/type")" "$(cat "$z/temp" 2>/dev/null || echo N/A)"
    done | head -n 10
    echo "=== [3/3] Bandwidth Sizing Guardrail ==="
    echo " - Supermicro SYS-E103-14P-H (DDR5-5600 2-ch): ~89.6 GB/s -> target 4B-9B dense or ultra-sparse MoE."
    echo " - Advantech ARK-2252 (DDR5-7200 CSODIMM 2-ch): ~115.2 GB/s (+28%) -> better 12B-15B MoE decode."
    echo " - Colorfire Mini Pro / EVO-X3 Plus (PRO 495 LPDDR5X-8533): ~273 GB/s -> 160GB VRAM pool for 95B-321B MoE."
    ;;
  *)
    echo "Unknown MODE=$MODE (use sglang-neuron | edge-bandwidth-audit)" >&2
    exit 1
    ;;
esac
