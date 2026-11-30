#!/usr/bin/env bash
# Tinker AI — GGUF Supply-Chain Audit & Tess-4.5 / Namazu Small Launcher (Guide #72)
set -euo pipefail

MODE="gguf_radar_audit"
MODEL="./models/Tess-4.5-26B-A3B-NVFP4.gguf"
TEMPLATE="./templates/tess-4.5-clean.jinja"
CTX="65536"
PORT="8080"

if [ "$MODE" = "gguf_radar_audit" ]; then
  echo "=== [1/2] Static GGUF Poisoning & Trailing-Payload Scan (gguf-radar) ==="
  if [ ! -f "$MODEL" ]; then
    echo "[ERROR] Model file not found: $MODEL" >&2
    exit 1
  fi
  shasum -a 256 "$MODEL" 2>/dev/null || sha256sum "$MODEL"
  if ! command -v gguf-radar >/dev/null 2>&1; then
    echo "[ERROR] gguf-radar CLI not found. Install from https://github.com/Root0ne/gguf-radar" >&2
    exit 1
  fi
  echo "=== [2/2] Inspecting tokenizer.chat_template & Post-Tensor EOF Bounds ==="
  exec gguf-radar scan "$MODEL"
elif [ "$MODE" = "rpc_cve_check" ]; then
  echo "=== [1/2] Checking llama.cpp Version (CVE-2026-137567 fixed in >= b12658 / v1.1.0) ==="
  llama-server --version 2>&1 || true
  echo "=== [2/2] Checking Exposed rpc-server Listeners (Never bind 0.0.0.0) ==="
  ss -tlnp 2>/dev/null | grep -E "rpc-server|50052" || lsof -iTCP -sTCP:LISTEN -nP 2>/dev/null | grep -E "rpc-server|50052" || echo "[OK] No exposed rpc-server listener found."
  exit 0
elif [ "$MODE" = "tess45_llamacpp11" ]; then
  echo "=== [Tess-4.5-26B-A3B · 48-Pass Looped MoE · Q8_0 KV + Pinned Chat Template] ==="
  echo "[INFO] 48 logical KV layers require --cache-type-k q8_0 --cache-type-v q8_0 on 24GB-32GB hosts."
  TEMPLATE_FLAG=()
  if [ -f "$TEMPLATE" ]; then
    TEMPLATE_FLAG=(--chat-template-file "$TEMPLATE")
  else
    echo "[WARN] Clean template file not found at $TEMPLATE; ensure GGUF passed gguf-radar before running." >&2
  fi
  exec llama-server -m "$MODEL" \
    -ngl 99 -fa on \
    --cache-type-k q8_0 --cache-type-v q8_0 \
    -c "$CTX" \
    ${TEMPLATE_FLAG[@]+"${TEMPLATE_FLAG[@]}"} \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "namazu_30b_uma_or_api" ]; then
  echo "=== [Sakana Namazu Small / Nemotron 3 Nano 30B-A3B · AI Halo (96GB UMA) vs M2 PRO-358H (32GB)] ==="
  free -h 2>/dev/null || vm_stat | head -n 8
  echo "[TIP] On iBUYPOWER Pro AMD AI Halo (128GB), verify >=96GB VRAM UMA before serving large contexts."
  echo "[TIP] On Minisforum M2 PRO-358H (32GB LPDDR5X-7467), stay on Q4_K_M + q8_0 KV (32K-64K ctx) to avoid swap."
  exec llama-server -m "$MODEL" \
    -ngl 99 -fa on \
    --cache-type-k q8_0 --cache-type-v q8_0 \
    -c "$CTX" --host 127.0.0.1 --port "$PORT"
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
