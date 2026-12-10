#!/usr/bin/env bash
# 从 dotfiles/niri/scripts/switch.sh 移植到 umbriel IPC。
#
# 用法不变：switch.sh <app_id> [启动命令]
#   已有匹配 app_id 的窗口 → 聚焦它（umbriel msg window-focus:<id>）
#   没有                    → 跑第二个参数启动
# 换掉的是取窗口列表的方式：niri msg --json windows → umbriel windows --json；
# 字段也变了（niri: focused/is_floating；umbriel: focused/floating），
# id 两边都是 ext-foreign-toplevel 的字符串标识。
# 注意：umbriel 的窗口列表只报 mapped 的窗口，托盘里隐藏的窗口不在此列。

set -euo pipefail

app="$1"
output="${3:-eDP-1}"

state_dir="${XDG_RUNTIME_DIR:-/tmp}/umbriel-focus"
mkdir -p "$state_dir"

state_file="$state_dir/$app-$output"

windows="$(umbriel windows --json)"

# 获取当前聚焦的窗口
focused_id="$(
  jq -r '[.[] | select(.focused == true)][0].id // empty' \
    <<< "$windows"
)"

# 查找目标窗口
window_id="$(
  jq -r --arg app "$app" --arg monitor "$output" '
    [.[] | select(.app_id == $app)
         | select($monitor == "none" or .output == $monitor)
    ][0].id // empty
  ' <<< "$windows"
)"

if [ -z "$window_id" ]; then
  # 窗口不存在，记录当前焦点并启动应用
  if [ -n "${2:-}" ]; then
    printf '%s\n' "$focused_id" > "$state_file"
    sh -c "$2" &
  fi

elif [ "$focused_id" = "$window_id" ]; then
  # 目标窗口已经聚焦，恢复上一个窗口
  if [ -s "$state_file" ]; then
    previous_id="$(cat "$state_file")"

    if [ "$previous_id" != "$window_id" ] &&
      jq -e --arg id "$previous_id" \
        'any(.[]; (.id | tostring) == $id)' \
        <<< "$windows" >/dev/null; then

      umbriel msg window-focus "$previous_id"
      rm -f "$state_file"
    fi
  fi

else
  # 保存当前焦点，再切换到目标窗口
  printf '%s\n' "$focused_id" > "$state_file"
  umbriel msg window-focus "$window_id"
fi
