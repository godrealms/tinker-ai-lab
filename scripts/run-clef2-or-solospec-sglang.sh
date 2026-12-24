#!/usr/bin/env bash
# Tinker AI — Cloudflare Clef 2 (57B) & NVIDIA SoloSpec (DiffusionGemma-26B-A4B SGLang) Runner (Guide #94)
set -euo pipefail

MODE="audit"
CLEF2_DIR="./models/clef-2"
SOLOSPEC_DIR="./models/solospec"
BASE_MODEL="google/diffusiongemma-26B-A4B-it"
PORT="30000"

if [ "$MODE" = "audit" ]; then
  echo "=== [Clef 2 & SoloSpec Preflight Audit] ==="
  free -h | sed 's/^/[HOST RAM] /'
  if command -v nvidia-smi >/dev/null 2>&1; then
    nvidia-smi --query-gpu=name,compute_cap,memory.total --format=csv,noheader | sed 's/^/[GPU] /'
  else
    echo "[WARN] nvidia-smi not found (CUDA GPU required for Clef 2 / SoloSpec)"
  fi
  if [ -f "$SOLOSPEC_DIR/SHA256SUMS" ]; then
    echo "[CHECK] Verifying SoloSpec SHA256SUMS in $SOLOSPEC_DIR..."
    (cd "$SOLOSPEC_DIR" && sha256sum -c SHA256SUMS)
  else
    echo "[INFO] SoloSpec SHA256SUMS not found at $SOLOSPEC_DIR/SHA256SUMS (download nvidia/diffusiongemma-26B-A4B-it-NVFP4-SoloSpec first)"
  fi
  echo "[TIP] Clef 2 needs >=64GB host RAM for offload_ngram_to_cpu=True (~73-80GB BF16 / ~40GB FP8 VRAM). SoloSpec NVFP4 targets Blackwell GPUs."
  exit 0
elif [ "$MODE" = "clef2_cpu_ngram" ]; then
  echo "=== [Cloudflare Clef 2 Offline] Loading $CLEF2_DIR with offload_ngram_to_cpu=True ==="
  export HF_HUB_OFFLINE=1
  if [ ! -f "$CLEF2_DIR/joint_schema_model.py" ]; then
    echo "[ERROR] Missing $CLEF2_DIR/joint_schema_model.py. Download Cloudflare/clef-2 before going offline." >&2
    exit 1
  fi
  python3 - <<PYEOF
import sys
sys.path.insert(0, "$CLEF2_DIR")
from joint_schema_model import load_release_model

model, processor = load_release_model("$CLEF2_DIR", offload_ngram_to_cpu=True)
print("[OK] Cloudflare Clef 2 loaded offline (N-gram table on CPU). Primary device:", next(model.parameters()).device)
PYEOF
elif [ "$MODE" = "solospec_sglang_linear" ] || [ "$MODE" = "solospec_sglang_tree" ]; then
  echo "=== [SGLang + SoloSpec] Launching $BASE_MODEL on 127.0.0.1:$PORT (mode=$MODE) ==="
  export HF_HUB_OFFLINE=1
  EXTRA_FLAGS=""
  if [ "$MODE" = "solospec_sglang_tree" ]; then
    EXTRA_FLAGS="--tree"
  fi
  echo "[NOTE] Verify exact adapter flags against $SOLOSPEC_DIR/manifest.json for your installed SGLang v1.0.0+ build."
  exec python3 -m sglang.launch_server \
    --model-path "$BASE_MODEL" \
    --trust-remote-code \
    --host 127.0.0.1 --port "$PORT" $EXTRA_FLAGS
else
  echo "Unknown RUN_MODE=$MODE (expected: audit | clef2_cpu_ngram | solospec_sglang_linear | solospec_sglang_tree)" >&2
  exit 1
fi
