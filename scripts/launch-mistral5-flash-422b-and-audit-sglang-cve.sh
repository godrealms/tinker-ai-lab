#!/usr/bin/env bash
# Tinker AI — Mistral 5 Flash (422B-A24B MXFP4) & SGLang CVE-2026-15976 Hardening Launcher
set -euo pipefail

MODE="audit-cve"
MODEL_PATH="mistralai/NemoChonk-Flash-422B-A24B-Preview"
TP_SIZE="4"
MTP_TOKENS="3"
PORT="8000"

audit_safetensors_only() {
  if [ -d "$MODEL_PATH" ]; then
    local bad
    bad="$(find "$MODEL_PATH" -maxdepth 2 \( -name "*.bin" -o -name "*.pt" -o -name "*.pth" \) || true)"
    if [ -n "$bad" ]; then
      echo "BLOCKED: Legacy PyTorch pickle weights found under $MODEL_PATH:" >&2
      echo "$bad" >&2
      exit 1
    fi
    echo "OK: Local checkpoint directory contains zero .bin/.pt/.pth pickle files."
  else
    echo "INFO: Remote Hugging Face repo ($MODEL_PATH) — stage safetensors locally for air-gapped runs."
  fi
}

audit_sglang_cve() {
  python3 - <<'PY'
import importlib.metadata as md, sys
try:
    ver = md.version("sglang")
except md.PackageNotFoundError:
    print("INFO: sglang is not installed in this Python environment.")
    sys.exit(0)

parts = [int(x) for x in ver.split(".")[:3] if x.isdigit()]
while len(parts) < 3:
    parts.append(0)
if tuple(parts) < (0, 5, 23):
    print(f"VULNERABLE: sglang {ver} is exposed to CVE-2026-15976 (CVSS 9.8). Upgrade to >= 0.5.23!", file=sys.stderr)
    sys.exit(2)
print(f"OK: sglang {ver} is patched against CVE-2026-15976 (GHSA-f4vj-wx52-xw47).")
PY
}

case "$MODE" in
  audit-cve)
    echo "=== [1/3] Checking SGLang Version Against CVE-2026-15976 (CVSS 9.8) ==="
    audit_sglang_cve
    echo "=== [2/3] Checking Safetensors-Only Hygiene ==="
    audit_safetensors_only
    echo "=== [3/3] Checking Available GPU HBM for ~258GB MXFP4 Mistral 5 Flash ==="
    nvidia-smi --query-gpu=index,name,memory.total,memory.free --format=csv 2>/dev/null || echo "WARN: nvidia-smi not found."
    ;;
  vllm-mtp3)
    audit_safetensors_only
    echo "=== Launching Mistral 5 Flash (422B-A24B MXFP4) on vLLM with MTP-$MTP_TOKENS ==="
    exec vllm serve "$MODEL_PATH" \
      --tokenizer-mode mistral \
      --config-format mistral \
      --tensor-parallel-size "$TP_SIZE" \
      --enable-auto-tool-choice \
      --tool-call-parser mistral \
      --reasoning-parser mistral \
      --speculative-config "{\"method\":\"mtp\",\"num_speculative_tokens\":$MTP_TOKENS}" \
      --host 127.0.0.1 \
      --port "$PORT"
    ;;
  sglang-hardened)
    audit_sglang_cve
    audit_safetensors_only
    echo "=== Launching Hardened SGLang (>= 0.5.23) for Mistral 5 Flash (127.0.0.1:$PORT) ==="
    exec python3 -m sglang.launch_server \
      --model-path "$MODEL_PATH" \
      --tp-size "$TP_SIZE" \
      --chat-template-name mistral \
      --host 127.0.0.1 \
      --port "$PORT"
    ;;
  *)
    echo "Unknown MODE=$MODE (use audit-cve | vllm-mtp3 | sglang-hardened)" >&2
    exit 1
    ;;
esac
