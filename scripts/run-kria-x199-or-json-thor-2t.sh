#!/usr/bin/env bash
# Tinker AI — AMD Kria AI Robotics (X199 128GB) & Polywell JSON-THOR-2T (Jetson Thor T5000 128GB) Edge Launcher (Guide #93)
set -euo pipefail

MODE="audit"
MODEL_REF="Qwen/Qwen3.5-35B-A3B"
MAX_CTX="32768"
GPU_MEM_UTIL="0.75"
API_KEY="tinker-edge-local-key"
PORT="${PORT:-8000}"

if [ "$MODE" = "audit" ]; then
  echo "=== [128GB Robotics Edge Platform Audit] ==="
  echo "[ARCH] $(uname -m) | Kernel: $(uname -r)"
  free -h | sed 's/^/[MEM] /'
  if command -v rocm-smi >/dev/null 2>&1; then
    echo "[AMD ROCm] Detected:"
    rocm-smi --showmeminfo vram || true
  fi
  if command -v nvidia-smi >/dev/null 2>&1; then
    echo "[NVIDIA CUDA / Jetson Thor] Detected:"
    nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader || true
  fi
  if command -v nvpmodel >/dev/null 2>&1; then
    nvpmodel -q 2>/dev/null | head -n 3 | sed 's/^/[NVPMODEL] /' || true
  fi
  ip -details link show type can 2>/dev/null | head -n 6 | sed 's/^/[CAN-FD] /' || echo "[INFO] No active CAN-FD interface detected"
  echo "[TIP] Both Kria X199 (128GB) & JSON-THOR-2T T5000 (128GB) share 256-bit LPDDR5X (~273 GB/s). Keep GPU_MEM_UTIL<=0.78 for ROS 2 headroom."
  exit 0
elif [ "$MODE" = "kria_rocm_vllm" ]; then
  echo "=== [AMD Kria X199 128GB] Launching Air-Gapped vLLM ROCm on 127.0.0.1:$PORT ==="
  export HF_HUB_OFFLINE=1
  exec vllm serve "$MODEL_REF" \
    --host 127.0.0.1 --port "$PORT" \
    --api-key "$API_KEY" \
    --max-model-len "$MAX_CTX" \
    --gpu-memory-utilization "$GPU_MEM_UTIL"
elif [ "$MODE" = "thor_fp4_vllm" ]; then
  echo "=== [Polywell JSON-THOR-2T T5000 128GB] Launching Air-Gapped vLLM Blackwell on 127.0.0.1:$PORT ==="
  export HF_HUB_OFFLINE=1
  exec vllm serve "$MODEL_REF" \
    --host 127.0.0.1 --port "$PORT" \
    --api-key "$API_KEY" \
    --max-model-len "$MAX_CTX" \
    --gpu-memory-utilization "$GPU_MEM_UTIL"
elif [ "$MODE" = "llamacpp_unified" ]; then
  echo "=== [128GB Unified Memory] Launching Air-Gapped llama-server (b13298+) on 127.0.0.1:$PORT ==="
  export HF_HUB_OFFLINE=1
  exec llama-server -m "$MODEL_REF" \
    -c "$MAX_CTX" -ngl 99 --flash-attn on \
    --cache-type-k q8_0 --cache-type-v q8_0 \
    --host 127.0.0.1 --port "$PORT" --api-key "$API_KEY"
else
  echo "Unknown PLATFORM_MODE=$MODE (expected: audit | kria_rocm_vllm | thor_fp4_vllm | llamacpp_unified)" >&2
  exit 1
fi
