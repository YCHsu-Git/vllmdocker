#!/usr/bin/env bash
# Helper for the vLLM compose stack. Usage: ./vllm.sh <command> [profile]
#   check          show GPUs (host + inside Docker) and running containers
#   up <profile>   stop everything else first, then start main | small | dual | pp
#   down           stop and remove all vLLM containers
#   logs [profile] follow logs (default: whichever is running)
#   test [port]    send a chat request to the API (default port 8000)
set -euo pipefail
cd "$(dirname "$0")"

PROFILES=(main small dual pp)
profile_args() { for p in "${PROFILES[@]}"; do printf -- '--profile %s ' "$p"; done; }

cmd=${1:-help}
profile=${2:-}

case "$cmd" in
  check)
    echo "== Host GPUs =="
    nvidia-smi --query-gpu=index,name,memory.used,memory.total --format=csv 2>/dev/null \
      || echo "nvidia-smi not found on host (normal inside some WSL setups)"
    echo "== GPUs inside Docker =="
    docker run --rm --gpus all ubuntu nvidia-smi --query-gpu=index,name,memory.used,memory.total --format=csv
    echo "== Containers =="
    docker ps -a --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}'
    ;;
  up)
    [[ " ${PROFILES[*]} " == *" $profile "* ]] || { echo "profile must be one of: ${PROFILES[*]}"; exit 1; }
    # shellcheck disable=SC2046
    docker compose $(profile_args) down --remove-orphans
    docker compose --profile "$profile" up -d
    echo "Started '$profile'. Following logs (Ctrl+C to stop following)."
    docker compose --profile "$profile" logs -f
    ;;
  down)
    # shellcheck disable=SC2046
    docker compose $(profile_args) down --remove-orphans
    ;;
  logs)
    if [[ -n "$profile" ]]; then
      docker compose --profile "$profile" logs -f
    else
      # shellcheck disable=SC2046
      docker compose $(profile_args) logs -f
    fi
    ;;
  test)
    port=${2:-8000}
    model=$(curl -fsS "http://localhost:${port}/v1/models" | sed -n 's/.*"id":"\([^"]*\)".*/\1/p' | head -n1)
    echo "model: ${model:?API not reachable on port $port}"
    curl -fsS "http://localhost:${port}/v1/chat/completions" \
      -H 'Content-Type: application/json' \
      -d "{\"model\":\"${model}\",\"messages\":[{\"role\":\"user\",\"content\":\"Say hi in one short sentence.\"}],\"max_tokens\":64}"
    echo
    ;;
  *)
    sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'
    ;;
esac
