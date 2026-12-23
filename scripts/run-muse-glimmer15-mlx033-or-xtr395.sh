#!/usr/bin/env bash
# Tinker AI — Meta Muse-Glimmer-1.5-30B, Apple MLX v0.33.0 & Palit XTR Station 395 Launcher
set -euo pipefail

MODE="llamacpp-xtr395"
MODEL_REF="unsloth/Muse-Glimmer-1.5-30B-GGUF:Q4_K_M"
CTX_SIZE="65536"
PORT="8080"

case "$MODE" in
  vllm-nvfp4)
    echo "=== Launching Meta Muse-Glimmer-1.5-30B via vLLM v0.35.0 (NVFP4) ==="
    exec vllm serve "$MODEL_REF" \
      --quantization modelopt_fp4 \
      --max-model-len "$CTX_SIZE" \
      --gpu-memory-utilization 0.90 \
      --limit-mm-per-prompt '{"image":4,"video":1}' \
      --host 127.0.0.1 --port "$PORT"
    ;;
  mlx033-nax)
    echo "=== Auditing Apple MLX v0.33.0 Prerequisites (macOS 15+ / Python 3.11+ / Int8 NAX) ==="
    if command -v sw_vers >/dev/null 2>&1; then
      echo "macOS: $(sw_vers -productVersion)"
    fi
    MLX_ENABLE_INT8_QMM=1 MLX_COMPILE_RECOMPUTE=1 python3 - <<'PY'
import sys, os
assert sys.version_info >= (3, 11), f"MLX v0.33.0 dropped Python 3.10 wheels (found {sys.version})"
import mlx.core as mx
print("OK: MLX", mx.__version__, "| Device:", mx.default_device())
print("Env: MLX_ENABLE_INT8_QMM=", os.getenv("MLX_ENABLE_INT8_QMM"), "MLX_COMPILE_RECOMPUTE=", os.getenv("MLX_COMPILE_RECOMPUTE"))
PY
    ;;
  llamacpp-xtr395)
    echo "=== Auditing Palit XTR Station 395 (64GB/128GB) UMA/GTT & Launching llama-server ==="
    if [ -r /sys/module/amdgpu/parameters/gttsize ]; then
      echo "amdgpu.gttsize (MiB): $(cat /sys/module/amdgpu/parameters/gttsize)"
    fi
    if [ -f "$MODEL_REF" ]; then
      exec llama-server -m "$MODEL_REF" -c "$CTX_SIZE" -fa on --cache-type-k q8_0 --cache-type-v q8_0 --host 127.0.0.1 --port "$PORT"
    else
      exec llama-server -hf "$MODEL_REF" -c "$CTX_SIZE" -fa on --cache-type-k q8_0 --cache-type-v q8_0 --host 127.0.0.1 --port "$PORT"
    fi
    ;;
  *)
    echo "Unknown MODE=$MODE (use vllm-nvfp4 | mlx033-nax | llamacpp-xtr395)" >&2
    exit 1
    ;;
esac
