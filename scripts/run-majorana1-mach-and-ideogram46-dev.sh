#!/usr/bin/env bash
set -euo pipefail
# Tinker AI — Syzygy Majorana-1 (1.716 bpw · llama.cpp-mach) & Ideogram 4.6 Dev (FP8 / NF4)
MODE="${1:-audit}"
MACH_BACKEND="CUDA"
MAJORANA_GGUF="/models/SyzygyResearch-Majorana-1-1.716bpw.gguf"
IDEOGRAM_REPO="ideogram-ai/Ideogram-4.6-dev-fp8"
BIND_HOST="127.0.0.1"
PORT="8081"

if [ "$MODE" = "audit" ]; then
  echo "=== [1/3] GPU VRAM Preflight (Majorana-1 >= 8GB; Ideogram 4.6 NF4 >= 16GB / FP8 >= 24GB) ==="
  command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi --query-gpu=name,memory.total,memory.free --format=csv || true
  command -v vulkaninfo >/dev/null 2>&1 && vulkaninfo --summary 2>/dev/null | grep -iE "deviceName|apiVersion" | head -n 6 || true
  echo "=== [2/3] Check Fork Requirement ==="
  echo "[NOTE] Mainline llama.cpp CANNOT load SyzygyResearch/Majorana-1 1.716 bpw tensors."
  echo "[NOTE] Build SyzygyResearch/llama.cpp-mach with -DGGML_CUDA=ON or -DGGML_VULKAN=ON."
  echo "=== [3/3] License Boundary Reminder ==="
  echo "[LICENSE] Majorana-1: Apache 2.0 (permissive)."
  echo "[LICENSE] Ideogram 4.6 Dev: Apache 2.0 code; weights free for non-commercial or <$1M annual revenue; NO commercial hosted API."
  exit 0
elif [ "$MODE" = "build_mach" ]; then
  echo "=== [Building SyzygyResearch/llama.cpp-mach with GGML_${MACH_BACKEND}=ON] ==="
  if [ ! -d "./llama.cpp-mach" ]; then
    git clone https://github.com/SyzygyResearch/llama.cpp-mach
  fi
  cd llama.cpp-mach
  cmake -B build "-DGGML_${MACH_BACKEND}=ON"
  cmake --build build --config Release -j
  echo "[OK] Built ./llama.cpp-mach/build/bin/llama-server"
elif [ "$MODE" = "serve_majorana1" ]; then
  echo "=== [Serving Syzygy Majorana-1 (1.716 bpw · 5.59GB Text) via llama.cpp-mach] ==="
  # Note: GPU offload is automatic in llama.cpp-mach GPU builds (no manual -ngl needed)
  exec ./llama.cpp-mach/build/bin/llama-server \
    -m "$MAJORANA_GGUF" \
    -c 32768 \
    --temp 1.0 \
    --host "$BIND_HOST" --port "$PORT"
elif [ "$MODE" = "run_ideogram46" ]; then
  echo "=== [Running Ideogram 4.6 Dev (${IDEOGRAM_REPO}) · 12-Step CFG-Free Local Diffusers] ==="
  HF_HUB_OFFLINE=1 python3 - <<PYEOF
import torch
from diffusers import DiffusionPipeline

pipe = DiffusionPipeline.from_pretrained(
    "$IDEOGRAM_REPO",
    dtype=torch.bfloat16,
    device_map="cuda",
)
image = pipe(
    prompt="Clean technical isometric diagram of a compact AI workstation on a matte desk, crisp typography reading TINKER AI LAB",
    num_inference_steps=12,
).images[0]
image.save("ideogram46_output.png")
print("[OK] Saved ideogram46_output.png")
PYEOF
else
  echo "Usage: $0 {audit|build_mach|serve_majorana1|run_ideogram46}" >&2
  exit 1
fi
