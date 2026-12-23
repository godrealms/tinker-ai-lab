#!/usr/bin/env bash
set -euo pipefail
# SGLang v1.0.0 (Dec 4, 2026) & vLLM 3 MiB Deep-Sleep Mode (Dec 7, 2026) Launcher
MODE="audit"
MODEL_PATH="/models/DeepSeek-V4.1-Flash-FP4"
ADMIN_KEY="change-me-sglang-admin-secret"
TP_SIZE="1"
PORT="8000"

if [ "$MODE" = "audit" ]; then
  echo "=== [1/4] GPU VRAM & Driver Check ==="
  nvidia-smi --query-gpu=index,name,memory.total,memory.used,driver_version --format=csv || true
  echo "=== [2/4] NVIDIA UVM SAM Migration Parameter (Required for vLLM 3 MiB Sleep) ==="
  if [ -r /sys/module/nvidia_uvm/parameters/uvm_disable_sam_migration ]; then
    echo "uvm_disable_sam_migration=$(cat /sys/module/nvidia_uvm/parameters/uvm_disable_sam_migration)"
  else
    echo "[INFO] /sys/module/nvidia_uvm/parameters/uvm_disable_sam_migration not readable; set modprobe option uvm_disable_sam_migration=1 on Linux RL hosts."
  fi
  echo "=== [3/4] Pinned Host RAM Headroom (for SGLang Paged Experts / vLLM Level-1 Backup) ==="
  free -h && ulimit -l || true
  echo "=== [4/4] Runtime Versions ==="
  python3 -c "import sglang; print('sglang:', getattr(sglang, '__version__', 'unknown'))" 2>/dev/null || echo "sglang not installed"
  python3 -c "import vllm; print('vllm:', getattr(vllm, '__version__', 'unknown'))" 2>/dev/null || echo "vllm not installed"
  command -v sgl-router >/dev/null && echo "sgl-router: $(sgl-router --version 2>/dev/null || echo present)" || echo "[NOTE] sgl-router replaces removed sgl-model-gateway in SGLang v1.0.0"
  exit 0
elif [ "$MODE" = "sglang_v1_paged_experts" ]; then
  echo "=== [SGLang v1.0.0 · Paged Experts MoE Serving + Mandatory --admin-api-key] ==="
  if [ "$ADMIN_KEY" = "change-me-sglang-admin-secret" ]; then
    echo "[WARN] Replace ADMIN_KEY before exposing port $PORT beyond 127.0.0.1!" >&2
  fi
  export SGLANG_ADMIN_API_KEY="$ADMIN_KEY"
  exec python3 -m sglang.launch_server \
    --model-path "$MODEL_PATH" \
    --tp "$TP_SIZE" \
    --enable-paged-experts \
    --mem-fraction-static 0.85 \
    --admin-api-key "$ADMIN_KEY" \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "vllm_3mib_sleep" ]; then
  echo "=== [vLLM 3 MiB Deep-Sleep Mode · CUDACheckpointExecutor + Suspended NCCL for Co-Located RL] ==="
  export VLLM_SERVER_DEV_MODE=1
  exec vllm serve "$MODEL_PATH" \
    --tensor-parallel-size "$TP_SIZE" \
    --enable-sleep-mode \
    --enable-nccl-comm-suspend \
    --gpu-memory-utilization 0.88 \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "test_sleep_cycle" ]; then
  echo "=== [Trigger vLLM Level-1 Sleep -> Check nvidia-smi -> Wake Up (4-7s)] ==="
  curl -fsS -X POST "http://127.0.0.1:${PORT}/sleep?level=1"
  echo ""
  echo "--- VRAM while asleep (target: ~3 MiB with CUDACheckpointExecutor) ---"
  nvidia-smi --query-gpu=index,memory.used --format=csv || true
  sleep 2
  curl -fsS -X POST "http://127.0.0.1:${PORT}/wake_up"
  echo ""
  echo "--- VRAM after wake_up ---"
  nvidia-smi --query-gpu=index,memory.used --format=csv || true
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
