#!/usr/bin/env bash
# Tinker AI — Huawei Ascend 950DT/950PR (vllm-ascend v0.34.0rc) & DeepSeek-V4.1-Flash-1214 Launcher (Guide #95)
set -euo pipefail

MODE="audit"
MODEL_DIR="./models/DeepSeek-V4.1-Flash-1214"
MAX_LEN="131072"
HOST="127.0.0.1"
PORT="8000"

if [ "$MODE" = "audit" ]; then
  echo "=== [Ascend 950 & vllm-ascend Preflight Audit] ==="
  if command -v npu-smi >/dev/null 2>&1; then
    npu-smi info | sed 's/^/[NPU] /'
  else
    echo "[WARN] npu-smi not found (run inside Huawei Cloud Lingqu Ascend 950 host or CANN container)"
  fi
  python3 - <<'PYEOF'
for pkg in ("vllm", "vllm_ascend", "torch_npu"):
    try:
        mod = __import__(pkg)
        print(f"[PKG] {pkg}: {getattr(mod, '__version__', 'installed')}")
    except Exception as exc:
        print(f"[MISS] {pkg}: {exc}")
PYEOF
  if [ -d "$MODEL_DIR" ]; then
    echo "[OK] Local checkpoint directory present: $MODEL_DIR"
  else
    echo "[INFO] Checkpoint directory missing: $MODEL_DIR (download deepseek-ai/DeepSeek-V4.1-Flash-1214 before offline serve)"
  fi
  echo "[TIP] Ascend 950DT (144GB HiZQ 2.0, 4.0 TB/s) excels at decode; Ascend 950PR (128GB HiBL 1.0, 1.6 TB/s, 2 PFLOPS MXFP4) targets prefill."
  exit 0
elif [ "$MODE" = "serve_mxfp4_tp4" ] || [ "$MODE" = "serve_mxfp4_tp8" ]; then
  TP=4
  if [ "$MODE" = "serve_mxfp4_tp8" ]; then
    TP=8
  fi
  echo "=== [vllm-ascend] Serving $MODEL_DIR on $HOST:$PORT (TP=$TP, MAX_LEN=$MAX_LEN) ==="
  export HF_HUB_OFFLINE=1
  export VLLM_USE_V1=1
  exec vllm serve "$MODEL_DIR" \
    --host "$HOST" \
    --port "$PORT" \
    --tensor-parallel-size "$TP" \
    --max-model-len "$MAX_LEN" \
    --enable-auto-tool-choice \
    --tool-call-parser deepseek_v3 \
    --trust-remote-code
else
  echo "Unknown RUN_MODE=$MODE (expected: audit | serve_mxfp4_tp4 | serve_mxfp4_tp8)" >&2
  exit 1
fi
