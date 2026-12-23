#!/usr/bin/env bash
# Tinker AI — Supermicro ARS-511GD-NB-LCC (GB300 LCC) + InfiX-V1 / MedGemma 2 / Molmo 3 (Guide #82)
set -euo pipefail

MODE="gb300_lcc_audit"
TP="4"
INFIX_DIR="/models/InfiX-V1-base"
PORT="30000"

if [ "$MODE" = "gb300_lcc_audit" ]; then
  echo "=== [1/3] GB300 HBM3e + Grace SOCAMM Coherent Memory & Thermal Check ==="
  nvidia-smi --query-gpu=name,memory.total,temperature.gpu,power.draw --format=csv 2>/dev/null || true
  free -h 2>/dev/null || true
  echo "=== [2/3] ConnectX-8 Dual 400GbE RDMA & IPMI/BMC Reminder ==="
  ibstat 2>/dev/null | grep -E "CA '|State:|Rate:" | head -n 16 || true
  echo "Note: Rackmounting ARS-511GD-NB-LCC requires 5U chassis + 1U empty bottom clearance (6U total) for 1600W Titanium PSU airflow."
  echo "=== [3/3] Local Ollama & Docker GPU Readiness ==="
  ollama --version 2>/dev/null || true
  docker info --format '{{.Runtimes}}' 2>/dev/null || true
  exit 0
elif [ "$MODE" = "sglang_infix_v1" ]; then
  echo "=== [SGLang Triton MoE · InfiX-V1-base (209B-A14B MIT) · TP=$TP EP=$TP @ 256K Ctx] ==="
  exec docker run --rm --gpus all --ipc=host -p "$PORT:$PORT" \
    -v "$INFIX_DIR:/models/InfiX-V1-base:ro" \
    infixmodels/sglang:infix-v1 \
    sglang server \
      --trust-remote-code \
      --model-path /models/InfiX-V1-base \
      --served-model-name infix-v1-base \
      --tp-size "$TP" \
      --ep-size "$TP" \
      --moe-runner-backend triton \
      --mem-fraction-static 0.85 \
      --context-length 262144 \
      --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "ollama_medgemma2" ]; then
  echo "=== [Ollama >= v0.40.20 · Google MedGemma 2 (26B-A4B Clinical MoE · HAI-DEF)] ==="
  echo "Ensure clinical weights are pre-staged before disconnecting from WAN for air-gapped EHR operation."
  exec ollama run medgemma2
elif [ "$MODE" = "ollama_molmo3" ]; then
  echo "=== [Ollama · Ai2 Molmo 3 8B (Apache 2.0 3D Spatial & Embodied VLM)] ==="
  exec ollama run hf.co/allenai/Molmo3-8B
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
