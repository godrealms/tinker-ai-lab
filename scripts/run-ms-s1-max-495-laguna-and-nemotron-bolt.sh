#!/usr/bin/env bash
set -euo pipefail
# Tinker AI — Minisforum MS-S1 Max-495 (192GB) & congatec conga-PC300 (Wildcat Lake)
# Models: Poolside Laguna S 2.1 (118B-A8B) & NVIDIA Nemotron-3.5-Bolt-E2B (5.1B / 2B Eff.)
MODE="${1:-audit}"
GGUF_PATH="/models/NVIDIA-Nemotron-3.5-Bolt-E2B-2GB-Q4_K_M.gguf"
LAGUNA_REPO="poolside/Laguna-S-2.1"
CTX_SIZE="65536"
BIND_HOST="127.0.0.1"
LLAMA_API_KEY="local-dev-key-change-me"
PORT="8080"

if [ "$MODE" = "audit" ]; then
  echo "=== [1/4] System Memory & Strix/Gorgon Halo GTT UMA Check ==="
  free -h
  dmesg 2>/dev/null | grep -iE "amdgpu.*(VRAM|GTT)" | tail -n 6 || true
  command -v rocm-smi >/dev/null 2>&1 && rocm-smi --showmeminfo vram gtt || true
  echo "=== [2/4] PCIe Slot Width Check (MS-S1 Max-495 x16 Physical -> 4.0 x4 Electrical) ==="
  lspci -vv 2>/dev/null | grep -E "Non-Essential|LnkSta:|VGA|3D" | head -n 20 || true
  echo "=== [3/4] Intel Wildcat Lake NPU Check (conga-PC300 Core 3 305 lacks NPU) ==="
  lspci 2>/dev/null | grep -iE "npu|vpu|neural" || echo "[WARN] No discrete Intel NPU PCI device detected (expected on Core 3 305)."
  echo "=== [4/4] Local Runtime Versions ==="
  command -v llama-server >/dev/null 2>&1 && llama-server --version || true
  command -v ollama >/dev/null 2>&1 && ollama --version || true
  exit 0
elif [ "$MODE" = "serve_bolt_e2b" ]; then
  echo "=== [llama-server · NVIDIA Nemotron-3.5-Bolt-E2B (Gemma 4 PLE · 64K Ctx · OCP FP8 KV)] ==="
  exec llama-server \
    -m "$GGUF_PATH" \
    -c "$CTX_SIZE" \
    -ngl 999 \
    -fa on \
    -ctk f8_e4m3 -ctv f8_e4m3 \
    --temp 1.0 --top-p 0.95 \
    --host "$BIND_HOST" --port "$PORT" \
    --api-key "$LLAMA_API_KEY"
elif [ "$MODE" = "probe_bolt_modes" ]; then
  echo "=== [Testing Nemotron-3.5-Bolt-E2B Thinking vs Conversational Voice Mode] ==="
  curl -sS "http://${BIND_HOST}:${PORT}/v1/chat/completions" \
    -H "Authorization: Bearer ${LLAMA_API_KEY}" \
    -H "Content-Type: application/json" \
    -d '{
      "model": "nemotron-3.5-bolt-e2b",
      "temperature": 1.0,
      "top_p": 0.95,
      "chat_template_kwargs": { "enable_thinking": false, "conversational_mode": true },
      "messages": [{"role": "user", "content": "Give me a two-sentence edge status summary."}]
    }'
elif [ "$MODE" = "serve_laguna_s21" ]; then
  echo "=== [Poolside Laguna S 2.1 (118B-A8B · 1M Ctx) on MS-S1 Max-495 160GB UMA] ==="
  exec vllm serve "$LAGUNA_REPO" \
    --dtype auto \
    --max-model-len "$CTX_SIZE" \
    --gpu-memory-utilization 0.88 \
    --host "$BIND_HOST" --port "$PORT" \
    --api-key "$LLAMA_API_KEY"
else
  echo "Usage: $0 {audit|serve_bolt_e2b|probe_bolt_modes|serve_laguna_s21}" >&2
  exit 1
fi
