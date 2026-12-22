#!/usr/bin/env bash
set -euo pipefail

compose_file="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/deploy/hindsight/docker-compose.yml"
case "${1:-up}" in
  up)
    : "${HINDSIGHT_API_LLM_API_KEY:?请先在已加载 AI 环境变量的终端启动 Hindsight}"
    mkdir -p -m 700 "$HOME/data/hindsight"
    if (( $# )); then shift; fi
    exec docker compose -f "$compose_file" up -d "$@"
    ;;
  *) exec docker compose -f "$compose_file" "$@" ;;
esac
