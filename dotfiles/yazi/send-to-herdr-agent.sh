#!/usr/bin/env bash
set -euo pipefail

herdr_bin=${HERDR_BIN_PATH:-herdr}

# Alt+E 的临时浮窗没有自己的 pane ID；用打开浮窗时的标签页找 agent。
# 占位 ID 只供上游脚本排除自身，不会被当成发送目标。
if [[ -z ${HERDR_PANE_ID:-} && -n ${HERDR_ACTIVE_TAB_ID:-} ]]; then
  export HERDR_PANE_ID=yazi-popup HERDR_TAB_ID="$HERDR_ACTIVE_TAB_ID"
fi
[[ -n ${HERDR_PANE_ID:-} && -n ${HERDR_TAB_ID:-} ]] || exit 0

# Herdr 更新插件后 checkout 路径会变，不能把安装路径写死在 keymap 里。
if ! plugin_root=$(
  "$herdr_bin" plugin list --plugin ray.yazi-agent --json |
    jq -er '.result.plugins[] | select(.enabled) | .plugin_root'
) || [[ ! -r $plugin_root/bin/send-to-agent.sh ]]; then
  "$herdr_bin" notification show 'Yazi → agent' --body '请先安装并启用 ray.yazi-agent' --sound none
  exit 1
fi

exec bash "$plugin_root/bin/send-to-agent.sh" "$@"
