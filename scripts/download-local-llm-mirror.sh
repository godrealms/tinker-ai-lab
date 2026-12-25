#!/usr/bin/env bash
# Tinker AI Lab — ModelScope / HF-Mirror Weight Stager & Offline Importer
set -euo pipefail

PROVIDER="modelscope"
REPO_ID="Qwen/Qwen2.5-14B-Instruct-GGUF"
FILE_GLOB="*q4_k_m*.gguf"
LOCAL_DIR="./models/qwen2.5-14b"
OLLAMA_MODEL_NAME="qwen2.5-14b-local"

mkdir -p "$LOCAL_DIR"

echo "=== [1/3] Fetching $REPO_ID ($FILE_GLOB) via $PROVIDER ==="
case "$PROVIDER" in
  modelscope)
    if ! command -v modelscope >/dev/null 2>&1; then
      echo "ERROR: 'modelscope' CLI not found. Install with: pip install -U modelscope" >&2
      exit 1
    fi
    modelscope download \
      --model "$REPO_ID" \
      --include "$FILE_GLOB" \
      --local_dir "$LOCAL_DIR"
    ;;
  hf-mirror)
    export HF_ENDPOINT="https://hf-mirror.com"
    export HF_HUB_DISABLE_XET=1
    if command -v hf >/dev/null 2>&1; then
      hf download "$REPO_ID" --include "$FILE_GLOB" --local-dir "$LOCAL_DIR"
    elif command -v huggingface-cli >/dev/null 2>&1; then
      huggingface-cli download "$REPO_ID" --include "$FILE_GLOB" --local-dir "$LOCAL_DIR"
    else
      echo "ERROR: 'hf' / 'huggingface-cli' not found. Install with: pip install -U huggingface_hub" >&2
      exit 1
    fi
    ;;
  *)
    echo "ERROR: Unsupported MIRROR_PROVIDER '$PROVIDER'. Use 'modelscope' or 'hf-mirror'." >&2
    exit 1
    ;;
esac

echo "=== [2/3] Verifying GGUF Header & File Size ==="
GGUF_FILE="$(find "$LOCAL_DIR" -maxdepth 2 -type f -name '*.gguf' | sort | head -n 1 || true)"
if [ -z "$GGUF_FILE" ]; then
  echo "INFO: No .gguf file matched in $LOCAL_DIR (Safetensors repo detected). Ready for offline vLLM:"
  echo "  HF_HUB_OFFLINE=1 TRANSFORMERS_OFFLINE=1 vllm serve '$LOCAL_DIR' --host 127.0.0.1 --port 8000"
  exit 0
fi

ls -lh "$GGUF_FILE"
MAGIC="$(head -c 4 "$GGUF_FILE" | tr -dc 'A-Z')"
if [ "$MAGIC" != "GGUF" ]; then
  echo "ERROR: '$GGUF_FILE' failed GGUF magic header check (got '$MAGIC'). Re-download or check auth." >&2
  exit 1
fi
echo "[OK] Valid GGUF header verified: $GGUF_FILE"

echo "=== [3/3] Generating Offline Ollama Modelfile & Launch Commands ==="
ABS_GGUF="$(cd "$(dirname "$GGUF_FILE")" && pwd)/$(basename "$GGUF_FILE")"
MODELFILE="$LOCAL_DIR/Modelfile"
cat > "$MODELFILE" <<EOF
FROM $ABS_GGUF
PARAMETER num_ctx 16384
EOF

echo "[OK] Wrote $MODELFILE"
echo "Import into Ollama (100% offline):"
echo "  ollama create '$OLLAMA_MODEL_NAME' -f '$MODELFILE'"
echo "  ollama run '$OLLAMA_MODEL_NAME'"
echo ""
echo "Or launch llama-server offline:"
echo "  llama-server -m '$ABS_GGUF' --host 127.0.0.1 --port 8080 -ngl 99 -fa on -ctk q8_0 -ctv q8_0"
