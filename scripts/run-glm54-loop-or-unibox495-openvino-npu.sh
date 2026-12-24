#!/usr/bin/env bash
set -euo pipefail

MODE="unibox495_preflight"
GLM_MODEL="RadixArk/GLM-5.4-NVFP4"
TP_SIZE="8"
GGUF_NPU_MODEL="/mnt/nvme/models/Llama-3.2-1B-Instruct-Q4_K_M.gguf"
OV_CACHE_DIR="/var/cache/tinker-openvino-ggml"
BIND_HOST="127.0.0.1"
BIND_PORT="8000"

echo "=== Tinker AI Lab: GLM-5.4 Loop Transformer / 192GB UniBox-M5Max / OpenVINO NPU Launcher ==="
echo "Mode=$MODE | Bind=$BIND_HOST:$BIND_PORT"

case "$MODE" in
  unibox495_preflight)
    echo "--- Auditing 128GB-192GB Unified Memory (Chuwi UniBox AI495 Pro / BOSGAME M5 Max / Orange Pi 6 Plus) ---"
    free -h || true
    if [ -r /sys/class/drm/card0/device/mem_info_gtt_total ]; then
      GTT_BYTES="$(cat /sys/class/drm/card0/device/mem_info_gtt_total)"
      echo "Active amdgpu GTT pool (GiB): $((GTT_BYTES / 1024 / 1024 / 1024))"
    fi
    if [ -r /proc/cmdline ]; then
      grep -Eo 'ttm.pages_limit=[0-9]+|amdgpu.gttsize=[0-9]+' /proc/cmdline || \
        echo "TIP: Add ttm.pages_limit=41943040 (160GB on 192GB PRO 495) or 25165824 (96GB on 128GB AI395)."
    fi
    echo "Sizing check: 754B GLM-5.4 NVFP4 (~395GB) exceeds single 192GB UMA (~160GB safe); use 95B-266B sparse MoEs on single 192GB nodes."
    ;;
  vllm_glm54_mxfp8)
    echo "--- Serving GLM-5.4 (78 physical -> 106 looped passes, MLA+DSA + MTP-3) via vLLM ---"
    exec vllm serve "$GLM_MODEL" \
      --host "$BIND_HOST" --port "$BIND_PORT" \
      --tensor-parallel-size "$TP_SIZE" \
      --attention-backend FLASHINFER_MLA_SPARSE \
      --kv-cache-dtype nvfp4_ds_mla \
      --kernel-config '{"sparse_indexer_topk_backend":"flashinfer_gvr2"}' \
      --speculative-config '{"method":"mtp","num_speculative_tokens":3}' \
      --tool-call-parser glm47 \
      --reasoning-parser glm47 \
      --enable-auto-tool-choice
    ;;
  sglang_glm54_nvfp4)
    echo "--- Serving GLM-5.4 NVFP4 (~395GB W4A4 group-16) via SGLang v1.0+ HiCache ---"
    exec sglang serve \
      --model-path "$GLM_MODEL" \
      --trust-remote-code \
      --tp-size "$TP_SIZE" \
      --moe-runner-backend flashinfer_trtllm \
      --enable-hierarchical-cache \
      --hicache-size 128 \
      --speculative-algorithm EAGLE \
      --speculative-num-steps 5 \
      --host "$BIND_HOST" --port "$BIND_PORT"
    ;;
  llamacpp_openvino_npu)
    echo "--- Offloading Raw GGUF to Intel NPU (/dev/accel/accel0) via llama.cpp ggml-openvino ---"
    if [ ! -e /dev/accel/accel0 ]; then
      echo "ERROR: /dev/accel/accel0 not found. Check intel_vpu kernel driver or Docker --device /dev/accel." >&2
      exit 1
    fi
    mkdir -p "$OV_CACHE_DIR"
    export GGML_OPENVINO_DEVICE="NPU"
    export GGML_OPENVINO_PREFILL_CHUNK_SIZE="128"
    export GGML_OPENVINO_COMPILED_MODEL_CACHE_DIR="$OV_CACHE_DIR"
    exec llama-server -m "$GGUF_NPU_MODEL" -c 4096 --host "$BIND_HOST" --port "$BIND_PORT"
    ;;
  *)
    echo "Unknown DEPLOY_MODE: $MODE" >&2
    exit 1
    ;;
esac
