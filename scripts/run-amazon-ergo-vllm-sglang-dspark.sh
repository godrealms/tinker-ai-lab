#!/usr/bin/env bash
# Tinker AI — Amazon Ergo (1.1T-A55B MXFP4) vLLM DSpark / SGLang Launcher (Guide #75)
set -euo pipefail

MODE="vllm_ergo_dspark"
MODEL="Amazon-FMR/Ergo"
DRAFT="Amazon-FMR/Ergo-dspark"
TP="8"
CTX="262144"
PORT="8000"

if [ "$MODE" = "vllm_ergo_dspark" ]; then
  echo "=== [vLLM Day-0 Amazon Ergo MXFP4 (~626GB) + 5-Layer DSpark Speculator] ==="
  echo "Tip: Official container image: vllm/vllm-openai:amazon-fmr-ergo"
  exec vllm serve "$MODEL" \
    --tensor-parallel-size "$TP" \
    --enable-expert-parallel \
    --max-model-len "$CTX" \
    --kv-cache-dtype fp8 \
    --speculative-config "{\"model\":\"$DRAFT\",\"num_speculative_tokens\":5}" \
    --gpu-memory-utilization 0.90 \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "sglang_ergo_tp8" ]; then
  echo "=== [SGLang Day-0 Amazon Ergo 1.1T-A55B · 1M Context SWA-512 + NoPE] ==="
  exec python3 -m sglang.launch_server \
    --model-path "$MODEL" \
    --tp "$TP" \
    --context-length "$CTX" \
    --kv-cache-dtype fp8_e4m3 \
    --mem-fraction-static 0.88 \
    --host 127.0.0.1 --port "$PORT"
elif [ "$MODE" = "bedrock_ergo_bench" ]; then
  echo "=== [AWS Bedrock Trainium3 (>400 tok/s) / Trainium3SR Turbo (up to 2,200 tok/s) Probe] ==="
  echo "Pricing reference (Standard Trainium3): \$1.00 / 1M input (\$0.03 cached) | \$3.00 / 1M output"
  aws bedrock-runtime converse \
    --model-id amazon.ergo-v1:0 \
    --messages '[{"role":"user","content":[{"text":"Write a concise Rust ring buffer with zero unsafe blocks."}]}]' \
    --inference-config '{"maxTokens":512,"temperature":0.2}' \
    --query '{outputTokens:usage.outputTokens,latencyMs:metrics.latencyMs}'
else
  echo "Unknown RUN_MODE=$MODE" >&2
  exit 1
fi
