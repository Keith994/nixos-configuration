#!/usr/bin/env bash
# 居中「当前工作区」的焦点（umbriel 的 Mod+C）。
#
# 两个动作管的是不同东西：
#   column-center —— 把焦点列滚到视口中央，只对 scrolling 布局有意义；
#   window-center —— 把焦点浮动窗口挪到输出中央，平铺布局下才用得上。
# 所以按当前工作区的 layout 二选一，而不是绑死某一个动作。
#
# 判据和 toggle-layout.sh 一致：workspaces --json 里 focused=true 的那条。
# 读不到（没有输出 / 没有活动工作区）时退回 window-center —— 那是原来绑的动作，
# 保证任何情况下按 Mod+C 都有响应。

set -euo pipefail

layout="$(
  umbriel workspaces --json 2>/dev/null |
    jq -r '.[] | select(.focused) | .layout' 2>/dev/null |
    head -1
)" || layout=""

case "${layout:-}" in
  scrolling) umbriel msg column-center ;;
  *) umbriel msg window-center ;;
esac
