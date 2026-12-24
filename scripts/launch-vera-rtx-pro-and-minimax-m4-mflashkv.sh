#!/usr/bin/env bash
set -euo pipefail
# NVIDIA Vera RTX PRO Server (2U 192GB / 4U 768GB GDDR7 + ConnectX-9 800Gb/s + BlueField-4) & MiniMax M4 MFlashKV
MODE="audit"
MODEL_DIR="/mnt/nvme-raid0/MiniMax-M4-NVFP4"
KV_DIR="/mnt/nvme-kv-tier"
DIST_ADDR="10.90.0.1:29500"
PORT="8000"
HOST="${HOST:-127.0.0.1}"

if [ "$MODE" = "audit" ]; then
  echo "=== [1/4] Arm Vera CPU + RTX PRO 6000 Blackwell 96GB GDDR7 Topology ==="
  uname -m && lscpu | grep -E "Model name|CPU(s)|NUMA" | head -n 8 || true
  nvidia-smi --query-gpu=index,name,memory.total,pcie.link.gen.current,pcie.link.width.current --format=csv || true
  nvidia-smi topo -m 2>/dev/null | head -n 16 || true
  echo "=== [2/4] ConnectX-9 800Gb/s SuperNIC & BlueField-4 DPU Check ==="
  ibstat 2>/dev/null | grep -E "CA '|State:|Rate:" | head -n 16 || echo "[INFO] ibstat not installed"
  echo "=== [3/4] MFlashKV 4 KiB NVMe Sector Alignment Audit ($KV_DIR) ==="
  mkdir -p "$KV_DIR" 2>/dev/null || true
  df -T "$KV_DIR" 2>/dev/null || true
  lsblk -o NAME,SIZE,PHY-SEC,LOG-SEC,MOUNTPOINT 2>/dev/null | grep -E "nvme|MOUNTPOINT" | head -n 12 || true
  echo "Tip: MiniMax M4 MFlashKV aligns 16-token KV blocks to 4 KiB NVMe pages; format NVMe with 4096B LBA (nvme format -lbaf) and mount XFS/ext4 with noatime."
  echo "=== [4/4] NCCL & Docker Runtime ==="
  docker info --format '{{.Runtimes}}' 2>/dev/null || true
  exit 0
elif [ "$MODE" = "vllm_single_768gb" ]; then
  echo "=== [vLLM · Single 4U Vera RTX PRO (8x RTX PRO 6000 96GB = 768GB GDDR7) · 200B-500B Enterprise MoE] ==="
  export NCCL_IB_DISABLE=0
  exec vllm serve "$MODEL_DIR" \
    --tensor-parallel-size 8 \
    --enable-expert-parallel \
    --kv-cache-dtype fp8 \
    --gpu-memory-utilization 0.90 \
    --max-model-len 262144 \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "sglang_mflashkv_2node" ]; then
  echo "=== [SGLang + MFlashKV SSD Offload · 2-Node Vera RTX PRO (16x 96GB = 1.53TB GDDR7) · MiniMax M4 2.74T-A66B 1M Ctx] ==="
  export NCCL_NET_GDR_LEVEL=SYS
  export MFLASHKV_SSD_PATH="$KV_DIR"
  export MFLASHKV_BLOCK_BYTES=4096
  exec python3 -m sglang.launch_server \
    --model-path "$MODEL_DIR" \
    --tp-size 16 --ep-size 16 \
    --nnodes 2 --node-rank 0 --dist-init-addr "$DIST_ADDR" \
    --context-length 1048576 \
    --mem-fraction-static 0.88 \
    --enable-hierarchical-cache \
    --hicache-storage-backend file \
    --host "$HOST" --port "$PORT"
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
