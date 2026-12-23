#!/usr/bin/env bash
set -euo pipefail

OLLAMA_PORT="11434"
SGLANG_PORT="30000"
VLLM_PORT="8000"
OWUI_NAME="open-webui"
AUDIT_LOG="/tmp/tinker-ai-rce-ssrf-audit.txt"

{
  echo "=== Tinker AI Lab: RCE / SSRF / Access-Control Audit ($(date -u +%Y-%m-%dT%H:%M:%SZ)) ==="

  echo "--- [1/5] SGLang CVE-2026-3059 & CVE-2026-3060 (ZeroMQ pickle RCE — require >= 0.5.10 / v1.0.0) ---"
  if command -v python3 >/dev/null 2>&1; then
    python3 - <<'PY'
try:
    import sglang
    print("sglang version:", getattr(sglang, "__version__", "unknown"))
except Exception:
    print("INFO: sglang not importable in default python3.")
PY
  fi
  ps aux | grep -E '[s]glang' | grep -E 'tcp://*|0.0.0.0' || echo "OK: no SGLang process showing wildcard tcp://* or 0.0.0.0 in cmdline."

  echo "--- [2/5] Ollama CVE-2026-108836 (Pull API SSRF — require >= 0.34.2 / v0.40.25) ---"
  if command -v ollama >/dev/null 2>&1; then
    ollama --version
  else
    echo "INFO: ollama CLI not found."
  fi

  echo "--- [3/5] Open WebUI CVE-2026-34222 (Tool Valves Broken Access Control — require >= 0.8.11) ---"
  if command -v docker >/dev/null 2>&1 && docker ps -a --format '{{.Names}}' | grep -qx "$OWUI_NAME"; then
    docker inspect "$OWUI_NAME" --format 'Image={{.Config.Image}} Created={{.Created}}'
  else
    echo "INFO: Docker container '$OWUI_NAME' not present on this host."
  fi

  echo "--- [4/5] vLLM CVE-2026-22778 (Video/ASLR RCE Chain — require >= 0.14.1 / v0.35.0) ---"
  if command -v python3 >/dev/null 2>&1; then
    python3 - <<'PY'
try:
    import vllm
    print("vllm version:", getattr(vllm, "__version__", "unknown"))
except Exception:
    print("INFO: vllm not importable in default python3.")
PY
  fi

  echo "--- [5/5] Active TCP Listener Exposure Check (expect 127.0.0.1, NOT 0.0.0.0 / :::) ---"
  if command -v ss >/dev/null 2>&1; then
    ss -tlnp | grep -E ":($OLLAMA_PORT|$SGLANG_PORT|$VLLM_PORT)" || echo "OK: no listeners on audited ports."
  elif command -v lsof >/dev/null 2>&1; then
    lsof -nP -iTCP -sTCP:LISTEN | grep -E ":($OLLAMA_PORT|$SGLANG_PORT|$VLLM_PORT)" || echo "OK: no listeners on audited ports."
  else
    echo "WARN: neither ss nor lsof available; inspect listeners manually."
  fi
  echo "Hardening reminder: block /api/pull, /api/push, /api/create and any ZeroMQ IPC ports from untrusted LAN/WAN."
} | tee "$AUDIT_LOG"
