#!/usr/bin/env bash
# Tinker AI — oMLX 0.8.6rc2 (oQh Trellis Metal) & NVIDIA Nemotron-3.5-Decision-8B Runner (Guide #96)
set -euo pipefail

MODE="audit"
OMLX_DIR="./models/omlx-oqh"
NEMOTRON_DIR="./models/NVIDIA-Nemotron-3.5-Decision-8B-NVFP4"
PORT="8000"

if [ "$MODE" = "audit" ]; then
  echo "=== [oMLX oQh & Nemotron-3.5-Decision-8B Preflight Audit] ==="
  OS="$(uname -s)"
  if [ "$OS" = "Darwin" ]; then
    sysctl -n machdep.cpu.brand_string hw.memsize | awk 'NR==1{print "[MAC CPU] "$0} NR==2{printf "[UNIFIED RAM] %.1f GB\n", $1/1073741824}'
    if command -v omlx >/dev/null 2>&1; then
      omlx --version | sed 's/^/[OMLX] /'
    else
      echo "[INFO] omlx CLI not in PATH (install jundot/omlx >= 0.8.6rc2 for oQh trellis Metal kernels)"
    fi
  elif command -v nvidia-smi >/dev/null 2>&1; then
    nvidia-smi --query-gpu=name,compute_cap,memory.total --format=csv,noheader | sed 's/^/[GPU] /'
  else
    echo "[WARN] Neither macOS Apple Silicon nor nvidia-smi detected."
  fi
  echo "[TIP] oQh checkpoints only run inside oMLX (incompatible with vanilla MLX). Nemotron-3.5-Decision-8B-NVFP4 needs ~7.09GB weights + runtime buffer on Blackwell."
  exit 0
elif [ "$MODE" = "omlx_serve" ]; then
  echo "=== [oMLX 0.8.6rc2] Serving oQh/oQe models from $OMLX_DIR on 127.0.0.1:$PORT ==="
  export HF_HUB_OFFLINE=1
  exec omlx serve --model-dir "$OMLX_DIR" --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "nemotron_decision_bf16" ] || [ "$MODE" = "nemotron_decision_nvfp4" ]; then
  echo "=== [Nemotron-3.5-Decision-8B Offline] Loading $NEMOTRON_DIR ($MODE) ==="
  export HF_HUB_OFFLINE=1
  python3 - <<PYEOF
import torch
from transformers import AutoTokenizer, AutoModel

model_dir = "$NEMOTRON_DIR"
tok = AutoTokenizer.from_pretrained(model_dir, trust_remote_code=True, local_files_only=True)
model = AutoModel.from_pretrained(
    model_dir,
    trust_remote_code=True,
    local_files_only=True,
    device_map="auto",
    torch_dtype=torch.bfloat16,
)
print("[OK] Loaded NemotronForDecision offline:", model.config.architectures, "is_causal:", getattr(model.config, "is_causal", False))
PYEOF
else
  echo "Unknown RUN_MODE=$MODE (expected: audit | omlx_serve | nemotron_decision_bf16 | nemotron_decision_nvfp4)" >&2
  exit 1
fi
