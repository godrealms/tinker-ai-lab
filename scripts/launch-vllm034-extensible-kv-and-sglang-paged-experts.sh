#!/usr/bin/env bash
# Tinker AI — vLLM v0.34.0 Extensible KV, SGLang Paged Experts & Axelera Titania AX8 Audit (Guide #71)
set -euo pipefail

MODE="vllm034_extensible_kv"
MODEL="Qwen/Qwen3.8-Flash-Next-NVFP4"
TP="1"
MAX_LEN="131072"
PORT="8000"

echo "=== [1/3] Preflight Hardware & Engine Guard ==="
nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader 2>/dev/null || true
if [ "${VLLM_USE_V2_MODEL_RUNNER:-1}" = "0" ]; then
  echo "[ERROR] vLLM v0.34.0 removed Model Runner V1; unset VLLM_USE_V2_MODEL_RUNNER=0 before launching." >&2
  exit 1
fi

if [ "$MODE" = "vllm034_extensible_kv" ]; then
  echo "=== [2/3] Checking vLLM >= 0.34.0 (Extensible KV Cache + Default Block Size 64) ==="
  python3 -c "import vllm; print('vLLM version:', vllm.__version__)" 2>/dev/null || true
  echo "[INFO] Omitting --gpu-memory-utilization lets Extensible KV dynamically claim all free VRAM post-warmup."
  echo "=== [3/3] Serving $MODEL via vLLM v0.34.0 on 127.0.0.1:$PORT ==="
  exec vllm serve "$MODEL" \
    --tensor-parallel-size "$TP" \
    --block-size 64 \
    --max-model-len "$MAX_LEN" \
    --enable-prefix-caching \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "vllm034_legacy_static" ]; then
  echo "=== [2/3] Reverting to Pre-0.34 Static KV Sizing (Co-located GPU / Block 16 Parity) ==="
  exec vllm serve "$MODEL" \
    --tensor-parallel-size "$TP" \
    --no-enable-extensible-kv-cache \
    --gpu-memory-utilization 0.90 \
    --block-size 16 \
    --max-model-len "$MAX_LEN" \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "sglang_paged_experts" ]; then
  echo "=== [2/3] Checking SGLang & Pinned Host RAM for --enable-paged-experts ==="
  free -h
  echo "=== [3/3] Launching SGLang with Host-Backed DMA Paged Experts on 127.0.0.1:$PORT ==="
  exec python3 -m sglang.launch_server \
    --model-path "$MODEL" \
    --tp "$TP" \
    --enable-paged-experts \
    --mem-fraction-static 0.90 \
    --context-length "$MAX_LEN" \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "titania_ax8_audit" ]; then
  echo "=== [2/3] Axelera Titania & AX8 4U Air-Cooled Sizing Reference (SC26 / Q3 2027) ==="
  cat <<'EOF'
  - Titania Dual-Chiplet SiP : 2.5 PFLOPS FP8 | 128 GB LPDDR6 @ 2,458 GB/s | 400W TDP | PCIe Gen6 x16
  - AX8 4U Air-Cooled Chassis: 8x Titania SiP | 1 TB LPDDR6 | 19.6 TB/s agg. BW | 20 PFLOPS FP8 | 5-6 kW rack draw
  - Host PCIe / NUMA Topology Check:
EOF
  lscpu | grep -E "Model name|NUMA node" || true
  lspci -vv 2>/dev/null | grep -E "LnkSta:|Processing|Co-processor" | head -n 20 || true
  exit 0
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
