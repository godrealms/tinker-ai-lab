#!/usr/bin/env bash
# Tinker AI — 2026 Local AI Stack Offline CVE Hardening Auditor
# Checks: vLLM CVE-2026-149677 | Open WebUI CVE-2026-70482 | llama.cpp CVE-2026-43632 | Ollama CVE-2026-7482
set -euo pipefail

OPEN_WEBUI_CONTAINER="open-webui"
OLLAMA_PORT="11434"
VLLM_PORT="8000"
LLAMA_SERVER_PORT="8080"

echo "=== [1/4] vLLM CVE-2026-149677 (GPU IPC Video Lease OOM — Requires >= 0.35.0) ==="
python3 - <<'PY'
import importlib.metadata as md, re
try:
    ver = md.version("vllm")
    nums = tuple(int(x) for x in re.findall(r"d+", ver)[:3])
    status = "SAFE" if nums >= (0, 35, 0) else "VULNERABLE (upgrade to >= 0.35.0)"
    print(f"vllm {ver} -> {status}")
except md.PackageNotFoundError:
    print("vllm not installed in host Python (check inside container if Dockerized)")
PY

echo "=== [2/4] Open WebUI CVE-2026-70482 (OAuth Token Exchange — Requires >= 0.11.0 + Trusted Client IDs) ==="
if command -v docker >/dev/null 2>&1 && docker inspect "$OPEN_WEBUI_CONTAINER" >/dev/null 2>&1; then
  docker inspect "$OPEN_WEBUI_CONTAINER" --format 'Image: {{.Config.Image}}'
  ENV_OUT="$(docker inspect "$OPEN_WEBUI_CONTAINER" --format '{{range .Config.Env}}{{println .}}{{end}}')"
  if printf '%s
' "$ENV_OUT" | grep -q '^ENABLE_OAUTH_TOKEN_EXCHANGE=True'; then
    if printf '%s
' "$ENV_OUT" | grep -q '^OAUTH_TOKEN_EXCHANGE_TRUSTED_CLIENT_IDS=.+'; then
      echo "OK: ENABLE_OAUTH_TOKEN_EXCHANGE=True with explicit OAUTH_TOKEN_EXCHANGE_TRUSTED_CLIENT_IDS."
    else
      echo "WARNING: ENABLE_OAUTH_TOKEN_EXCHANGE=True WITHOUT OAUTH_TOKEN_EXCHANGE_TRUSTED_CLIENT_IDS!"
    fi
  else
    echo "OK: ENABLE_OAUTH_TOKEN_EXCHANGE is not enabled."
  fi
else
  echo "INFO: Docker container '$OPEN_WEBUI_CONTAINER' not found on this host."
fi

echo "=== [3/4] llama.cpp CVE-2026-43632 (--sleep-idle-seconds UAF — Requires > b9060) ==="
if command -v llama-server >/dev/null 2>&1; then
  VER_LINE="$(llama-server --version 2>&1 | head -n 2 || true)"
  echo "$VER_LINE"
  BUILD_NUM="$(printf '%s' "$VER_LINE" | grep -Eo 'b[0-9]+' | head -n 1 | tr -d 'b' || true)"
  if [ -n "$BUILD_NUM" ] && [ "$BUILD_NUM" -ge 7492 ] && [ "$BUILD_NUM" -le 9060 ]; then
    echo "VULNERABLE: llama-server build b$BUILD_NUM is inside b7492-b9060! Upgrade to > b9060."
  fi
fi
ps aux | grep -E '[l]lama-server.*sleep-idle-seconds' || echo "OK: no active llama-server --sleep-idle-seconds process."

echo "=== [4/4] Ollama CVE-2026-7482 (Bleeding Llama >= 0.17.1) & 0.0.0.0 Exposure Check ==="
if command -v ollama >/dev/null 2>&1; then
  ollama --version
fi
if command -v ss >/dev/null 2>&1; then
  ss -tlnp | grep -E ":($OLLAMA_PORT|$VLLM_PORT|$LLAMA_SERVER_PORT)" || echo "No listeners on target ports."
elif command -v lsof >/dev/null 2>&1; then
  lsof -nP -iTCP -sTCP:LISTEN | grep -E ":($OLLAMA_PORT|$VLLM_PORT|$LLAMA_SERVER_PORT)" || echo "No listeners on target ports."
fi
echo "Reminder: Keep OLLAMA_HOST=127.0.0.1:$OLLAMA_PORT and deny /api/create & /api/push at any LAN reverse proxy."
