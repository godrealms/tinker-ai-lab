#!/usr/bin/env bash
# Tinker AI — Tether QVAC TranscribePsy2 (0.6B / 250M) Offline GGUF & fast-gpu-asr Runner (Guide #92)
set -euo pipefail

MODE="gguf_qvac_cpp"
VARIANT="0.6b-q4_0"
AUDIO="./samples/meeting_clip.wav"
QVAC_BIN="./qvac-fabric-speech.cpp/build/bin/speech-cli"
THREADS="8"

case "$VARIANT" in
  0.6b-q4_0)
    HF_REPO="qvac/TranscribePsy2-0.6B-ggufs"
    GGUF_FILE="./models/TranscribePsy2-0.6B-Q4_0.gguf"
    NEMO_MODEL="qvac/TranscribePsy2-0.6B"
    ;;
  0.6b-q8_0)
    HF_REPO="qvac/TranscribePsy2-0.6B-ggufs"
    GGUF_FILE="./models/TranscribePsy2-0.6B-Q8_0.gguf"
    NEMO_MODEL="qvac/TranscribePsy2-0.6B"
    ;;
  250m-q4_0)
    HF_REPO="qvac/TranscribePsy2-250M-EU-sub"
    GGUF_FILE="./models/TranscribePsy2-250M-EU-sub-Q4_0.gguf"
    NEMO_MODEL="qvac/TranscribePsy2-250M-EU-sub"
    ;;
  *)
    echo "Unknown MODEL_VARIANT=$VARIANT (expected: 0.6b-q4_0 | 0.6b-q8_0 | 250m-q4_0)" >&2
    exit 1
    ;;
esac

if [ "$MODE" = "audit" ]; then
  echo "=== [TranscribePsy2 Deployment Audit] ==="
  echo "[MODEL] Variant=$VARIANT | HF Repo=$HF_REPO | License=Apache 2.0"
  echo "[SCOPE] Batch utterance ASR only (NOT live streaming). For voice agents, chunk audio with Silero VAD first."
  command -v ffmpeg >/dev/null 2>&1 && echo "[OK] ffmpeg found" || echo "[WARN] ffmpeg missing (needed to normalize 16kHz mono PCM WAV)"
  command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi --query-gpu=name,memory.total --format=csv,noheader || echo "[INFO] CPU / Metal / Vulkan edge mode"
  exit 0
elif [ "$MODE" = "prepare_16k_wav" ]; then
  OUT_WAV="${AUDIO%.*}_16k_mono.wav"
  echo "=== [Normalizing Audio to 16kHz Mono PCM WAV] ==="
  ffmpeg -y -i "$AUDIO" -ar 16000 -ac 1 -c:a pcm_s16le "$OUT_WAV"
  echo "[OK] Wrote $OUT_WAV"
elif [ "$MODE" = "gguf_qvac_cpp" ]; then
  echo "=== [100% Offline qvac-fabric-speech.cpp] Running $GGUF_FILE on $AUDIO (threads=$THREADS) ==="
  export HF_HUB_OFFLINE=1
  if [ ! -f "$GGUF_FILE" ]; then
    echo "[ERROR] Missing $GGUF_FILE. Download from https://huggingface.co/$HF_REPO before going offline." >&2
    exit 1
  fi
  exec "$QVAC_BIN" -m "$GGUF_FILE" -f "$AUDIO" -t "$THREADS"
elif [ "$MODE" = "nemo_batch_gpu" ]; then
  echo "=== [NVIDIA NeMo / fast-gpu-asr Offline Batch] Transcribing $AUDIO with $NEMO_MODEL ==="
  HF_HUB_OFFLINE=1 python3 - <<PYEOF
import nemo.collections.asr as nemo_asr

model = nemo_asr.models.ASRModel.from_pretrained(model_name="$NEMO_MODEL")
results = model.transcribe(["$AUDIO"], batch_size=8)
for idx, item in enumerate(results):
    text = item.text if hasattr(item, "text") else str(item)
    print(f"[{idx}] {text}")
PYEOF
else
  echo "Unknown ENGINE_MODE=$MODE (expected: gguf_qvac_cpp | nemo_batch_gpu | prepare_16k_wav | audit)" >&2
  exit 1
fi
