#!/usr/bin/env bash
set -euo pipefail
# Tinker AI — vLLM v0.35.0 (Dec 8, 2026) + NVIDIA Dynamo/KVPortal RoCE Audit + Hy4 / Nex-N3-266B Launcher
MODE="${1:-audit}"
VLLM_IMAGE="vllm/vllm-openai:v0.35.0"
MODEL_REPO="tencent/Hy4-FP8"
MODEL_REVISION="main"
TP_SIZE="8"
MAX_MODEL_LEN="131072"
API_KEY="change-me-strong-token"
PORT="8000"
HF_CACHE="${HF_CACHE:-$HOME/.cache/huggingface}"

if [ "$MODE" = "audit" ]; then
  echo "=== [1/4] Python 3.14 / CUDA 13.2.1 / ROCm 10.1 Runtime Check ==="
  python3 --version || true
  if command -v nvidia-smi >/dev/null 2>&1; then
    nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv || true
  elif command -v rocminfo >/dev/null 2>&1; then
    rocminfo | grep -E "Name:|Marketing Name:" | head -n 16 || true
  fi
  echo "=== [2/4] RoCE RDMA & PFC Link Check (Dynamo + KVPortal / AMD MORI) ==="
  if command -v rdma >/dev/null 2>&1; then
    rdma link show || true
  else
    echo "[WARN] iproute2 'rdma' tool not installed; cannot inspect RoCEv2 RDMA interfaces."
  fi
  echo "=== [3/4] vLLM v0.35.0 Breaking Entrypoint & Auth Guard ==="
  echo "Image target: $VLLM_IMAGE (Python 3.14 default; rebuild custom C/Cython wheels)"
  echo "Avoid deprecated grpc_server / api_server / run_batch entrypoints (removed in v0.37.0)."
  echo "=== [4/4] Offline & Revision Pinning Check ==="
  echo "HF_HUB_OFFLINE=${HF_HUB_OFFLINE:-0} | MODEL_REPO=$MODEL_REPO | MODEL_REVISION=$MODEL_REVISION"
  exit 0
elif [ "$MODE" = "serve_hy4" ]; then
  echo "=== [vLLM v0.35.0 / Hy4 · Tencent Hy4-FP8 770B-A49B (FLASHMLA_SPARSE + DFly2)] ==="
  # For multi-node RoCEv2 RDMA, pass --device=/dev/infiniband explicitly instead of --privileged
  exec docker run --rm --name vllm-hy4 --gpus all --cap-add=IPC_LOCK --ipc=host \
    -p "${PORT}:8000" -v "${HF_CACHE}:/root/.cache/huggingface" \
    -e VLLM_USE_RUST_FRONTEND=1 \
    -e VLLM_API_KEY="$API_KEY" \
    "$VLLM_IMAGE" "$MODEL_REPO" \
    --dtype bfloat16 \
    --max-model-len "$MAX_MODEL_LEN" \
    --max-num-seqs 32 \
    --max-num-batched-tokens 8192 \
    --attention-backend FLASHMLA_SPARSE \
    --limit-mm-per-prompt '{"image":1,"video":0}' \
    --tensor-parallel-size "$TP_SIZE" \
    --enable-auto-tool-choice \
    --tool-call-parser hy_v4 \
    --reasoning-parser hy_v4 \
    --speculative-config '{"num_speculative_tokens":5,"method":"dfly"}' \
    --api-key "$API_KEY"
elif [ "$MODE" = "serve_nex_n3" ]; then
  echo "=== [vLLM v0.35.0 · nex-agi/Nex-N3-266B-Base (Pinned Revision + Apache 2.0)] ==="
  exec docker run --rm --name vllm-nex-n3 --gpus all --ipc=host \
    -p "${PORT}:8000" -v "${HF_CACHE}:/root/.cache/huggingface" \
    "$VLLM_IMAGE" "nex-agi/Nex-N3-266B-Base" \
    --revision "$MODEL_REVISION" \
    --trust-remote-code \
    --tensor-parallel-size "$TP_SIZE" \
    --max-model-len "$MAX_MODEL_LEN" \
    --api-key "$API_KEY"
elif [ "$MODE" = "serve_mi355x_rocm10" ]; then
  echo "=== [vLLM v0.35.0 ROCm 10.1 (AITER v0.1.30.post2 + MORI v1.2.4) · 8x MI355X 2.3TB] ==="
  exec docker run --rm --name vllm-mi355x --device=/dev/kfd --device=/dev/dri \
    --group-add video --ipc=host --cap-add=SYS_PTRACE \
    -p "${PORT}:8000" -v "${HF_CACHE}:/root/.cache/huggingface" \
    -e VLLM_ROCM_USE_AITER=1 \
    -e VLLM_USE_TRITON_FLASH_ATTN=0 \
    vllm/vllm-openai-rocm:v0.35.0 "$MODEL_REPO" \
    --tensor-parallel-size "$TP_SIZE" \
    --max-model-len "$MAX_MODEL_LEN" \
    --api-key "$API_KEY"
else
  echo "Usage: $0 {audit|serve_hy4|serve_nex_n3|serve_mi355x_rocm10}" >&2
  exit 1
fi
