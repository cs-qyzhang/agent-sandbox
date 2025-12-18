#!/usr/bin/env bash
set -euo pipefail

mkdir -p "${CODEX_HOME}"

if [ ! -f "${CODEX_HOME}/auth.json" ] && [ -f "/host_codex/auth.json" ]; then
  cp "/host_codex/auth.json" "${CODEX_HOME}/auth.json"
  chmod 600 "${CODEX_HOME}/auth.json" || true
fi

# 方案B：若未传入命令，默认常驻
if [ "$#" -eq 0 ]; then
  exec sleep infinity
fi

# 保持原有行为：对传入命令使用 exec，确保信号传递正确
exec "$@"

