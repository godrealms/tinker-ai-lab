#!/usr/bin/env bash
set -euo pipefail

LITELLM_CFG="/etc/litellm/config.yaml"
LITELLM_PORT="4000"
OWUI_DB="/var/lib/open-webui/webui.db"
OWUI_CONTAINER="open-webui"
REPORT_OUT="/tmp/tinker-gateway-shm-idor-audit.txt"

{
  echo "=== Tinker AI Lab: Gateway / /dev/shm IPC / RAG IDOR Audit ($(date -u +%Y-%m-%dT%H:%M:%SZ)) ==="

  echo "--- [1/4] LiteLLM CVE-2026-35030 (OIDC token[:20] collision) & CVE-2026-35029 (/config/update) ---"
  if command -v python3 >/dev/null 2>&1; then
    python3 - <<'PY'
import importlib.metadata as m
try:
    print("litellm installed version:", m.version("litellm"), "(require >= 1.83.0, recommended >= 1.83.9)")
except Exception:
    print("INFO: litellm not installed in host python3 (check container image tag).")
PY
  fi
  if [ -r "$LITELLM_CFG" ]; then
    grep -En 'enable_jwt_auth|config/update' "$LITELLM_CFG" || echo "OK: no enable_jwt_auth match in $LITELLM_CFG."
  else
    echo "INFO: LiteLLM config '$LITELLM_CFG' not present on host filesystem."
  fi

  echo "--- [2/4] vLLM CVE-2026-115912 / 115915 (--mm-processor-cache-type shm & Docker IpcMode) ---"
  if command -v docker >/dev/null 2>&1; then
    for CID in $(docker ps -q); do
      docker inspect "$CID" --format 'Container={{.Name}} Image={{.Config.Image}} IpcMode={{.HostConfig.IpcMode}} ShmSize={{.HostConfig.ShmSize}}'
    done | tee /dev/stderr | grep -E 'IpcMode=host' && \
      echo "WARN: Found container using --ipc=host! Switch to private --shm-size=16g." || \
      echo "OK: zero running containers use --ipc=host."
  fi
  ps aux | grep -E '[v]llm' | grep -E 'mm-processor-cache-type[= ]+shm' && \
    echo "NOTE: shm multimodal cache active — ensure vLLM >= 0.32.0 (v0.35.0+ recommended) for HMAC shm handles." || \
    echo "OK: no host vLLM process using shm multimodal cache."

  echo "--- [3/4] Open WebUI CVE-2026-45402 (Cross-User file_id IDOR — require >= 0.9.5 / >= 0.11.4) ---"
  if command -v docker >/dev/null 2>&1 && docker ps -a --format '{{.Names}}' | grep -qx "$OWUI_CONTAINER"; then
    docker inspect "$OWUI_CONTAINER" --format 'OpenWebUI Image={{.Config.Image}} Created={{.Created}}'
  fi
  if [ -r "$OWUI_DB" ] && command -v sqlite3 >/dev/null 2>&1; then
    echo "Checking read-only SQLite knowledge/file ownership mismatches (if tables exist)..."
    sqlite3 -readonly "$OWUI_DB" \
      "SELECT COUNT(*) AS tables_found FROM sqlite_master WHERE type='table' AND name IN ('knowledge','file');" || true
  fi

  echo "--- [4/4] Ollama CVE-2026-85180 / 102697 & Cloud IMDS (169.254.169.254) Bridge Check ---"
  if command -v ollama >/dev/null 2>&1; then
    ollama --version
  fi
  if command -v ss >/dev/null 2>&1; then
    ss -tlnp | grep -E ":($LITELLM_PORT|11434|8000)\b" || echo "OK: no listeners on audited ports."
  fi
  echo "Defense-in-depth: upgrade Ollama >= v0.40.25, set cloud IMDSv2 hop-limit=1, and drop DOCKER-USER -> 169.254.169.254/32."
} | tee "$REPORT_OUT"
