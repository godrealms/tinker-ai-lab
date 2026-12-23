#!/usr/bin/env bash
set -euo pipefail
# Acer Veriton RA110 (128GB Strix Halo) & e-con Darsi Ultra (Jetson Thor T5000)
# Cohere Transcribe 2 (2B / 450M Nano, Apache 2.0) + OpenEuroLLM Prelude 9B (Apache 2.0)
MODE="audit"
HF_CACHE="$HOME/.cache/huggingface"
PRELUDE_REPO="openeurollm/Prelude-SFT-Excellent-v0.2"
ASR_PORT="8000"
LLM_PORT="8001"

if [ "$MODE" = "audit" ]; then
  echo "=== [1/4] Platform Architecture & Unified Memory ==="
  uname -a && free -h
  echo "=== [2/4] GPU / iGPU / Jetson Thor Check ==="
  if command -v nvidia-smi >/dev/null 2>&1; then
    nvidia-smi --query-gpu=name,memory.total,mig.mode.current --format=csv || true
  elif command -v rocm-smi >/dev/null 2>&1; then
    rocm-smi --showmeminfo gtt vram || true
  else
    echo "[INFO] Neither nvidia-smi nor rocm-smi found; check Vulkan/iGPU driver or Acer Sense Pro."
  fi
  echo "=== [3/4] Video / GMSL Camera Devices (Darsi Ultra 16x GMSL2/3 Check) ==="
  ls -la /dev/video* 2>/dev/null | head -n 20 || echo "[INFO] No /dev/video* capture nodes detected."
  echo "=== [4/4] Offline Boundary Check ==="
  echo "HF_HUB_OFFLINE=${HF_HUB_OFFLINE:-0}  HF_CACHE=$HF_CACHE"
  echo "Tip: Set HF_HUB_OFFLINE=1 after initial weight pull for 100% air-gapped sovereign operation."
  exit 0
elif [ "$MODE" = "vllm_cohere_asr_nano" ]; then
  echo "=== [Cohere Transcribe 2 Nano (450M · Apache 2.0) · vLLM OpenAI /v1/audio/transcriptions] ==="
  exec docker run --rm --name cohere-asr-nano --gpus all --ipc host -p "${ASR_PORT}:8000" \
    -v "${HF_CACHE}:/root/.cache/huggingface" \
    -e VLLM_USE_V2_MODEL_RUNNER=1 \
    -e VLLM_MAX_AUDIO_PREPROCESS_WORKERS=3 \
    vllm/vllm-openai:cohere-asr-v2 \
    CohereLabs/cohere-transcribe-2.0-nano-vllm \
    --served-model-name cohere-transcribe-2-nano \
    --trust-remote-code \
    --max-num-seqs 1024 \
    --max-num-batched-tokens 16384 \
    --gpu-memory-utilization 0.30
elif [ "$MODE" = "vllm_cohere_asr_2b" ]; then
  echo "=== [Cohere Transcribe 2 (2B · 4.39% Open ASR / 7.05% SwitchLingua WER · Apache 2.0)] ==="
  exec docker run --rm --name cohere-asr-2b --gpus all --ipc host -p "${ASR_PORT}:8000" \
    -v "${HF_CACHE}:/root/.cache/huggingface" \
    -e VLLM_USE_V2_MODEL_RUNNER=1 \
    -e VLLM_MAX_AUDIO_PREPROCESS_WORKERS=3 \
    vllm/vllm-openai:cohere-asr-v2 \
    CohereLabs/cohere-transcribe-2.0 \
    --served-model-name cohere-transcribe-2 \
    --trust-remote-code \
    --max-num-seqs 256 \
    --max-num-batched-tokens 16384 \
    --gpu-memory-utilization 0.45
elif [ "$MODE" = "serve_prelude_9b" ]; then
  echo "=== [OpenEuroLLM Prelude 9B (Qwen3ForCausalLM · 36L · 8 KV Heads · 256K Ctx · Apache 2.0)] ==="
  echo "Loading checkpoint: $PRELUDE_REPO"
  exec vllm serve "$PRELUDE_REPO" \
    --dtype bfloat16 \
    --kv-cache-dtype fp8 \
    --max-model-len 131072 \
    --gpu-memory-utilization 0.85 \
    --host 127.0.0.1 --port "$LLM_PORT"
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
