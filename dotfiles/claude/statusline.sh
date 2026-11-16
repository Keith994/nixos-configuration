#!/usr/bin/env bash
# Claude Code 状态栏：目录 · git 分支 · 模型 · 上下文进度条 · 费用/耗时 · 额度
# 数据来自 Claude Code 通过 stdin 传入的 JSON（https://code.claude.com/docs/en/statusline）
set -uo pipefail

input=$(cat)
command -v jq >/dev/null 2>&1 || { printf '%s' "$input" | head -c 0; exit 0; }

get() { printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null; }

model=$(get '.model.display_name | if type=="string" then . else empty end')
[ -n "$model" ] || model=$(get '.model.id')
cwd=$(get '.workspace.current_dir')
[ -n "$cwd" ] || cwd=$(get '.cwd')

used=$(get '.context_window.used_percentage')
size=$(get '.context_window.context_window_size')
tin=$(get '.context_window.total_input_tokens')
cost=$(get '.cost.total_cost_usd')
dur=$(get '.cost.total_duration_ms')
r5=$(get '.rate_limits.five_hour.used_percentage')
r7=$(get '.rate_limits.seven_day.used_percentage')
hit=$(get '.prompt_cache.hit_ratio')
effort=$(get '.effort.level')
agent=$(get '.agent.name')

# ---- 颜色（256 色，ghostty/foot 都支持）----
R=$'\033[0m'; DIM=$'\033[2m'; B=$'\033[1m'
C_DIR=$'\033[38;5;110m'; C_GIT=$'\033[38;5;150m'; C_MODEL=$'\033[38;5;180m'
C_OK=$'\033[38;5;114m'; C_WARN=$'\033[38;5;179m'; C_HOT=$'\033[38;5;203m'
C_COST=$'\033[38;5;146m'; C_SEP=$'\033[38;5;240m'
SEP="${C_SEP}│${R}"

# ---- 目录：只留最后两段 ----
short_dir=$cwd
if [ -n "$cwd" ]; then
  home=${HOME:-/home/keith}
  case "$cwd" in "$home"*) short_dir="~${cwd#"$home"}" ;; esac
  # 压缩到末尾两段（~ 开头保留）
  n=$(awk -F/ '{print NF}' <<<"$short_dir")
  if [ "$n" -gt 3 ]; then
    short_dir="…/$(awk -F/ '{print $(NF-1)"/"$NF}' <<<"$short_dir")"
  fi
fi
out="${C_DIR}${short_dir}${R}"

# ---- git 分支 + 脏标记 ----
if [ -n "$cwd" ] && branch=$(git -C "$cwd" rev-parse --abbrev-ref HEAD 2>/dev/null); then
  dirty=""
  [ -n "$(git -C "$cwd" status --porcelain -uno 2>/dev/null | head -1)" ] && dirty="*"
  out+=" ${C_GIT}⎇ ${branch}${dirty}${R}"
fi

# ---- 模型 ----
if [ -n "$model" ]; then
  out+=" ${SEP} ${C_MODEL}${model}${R}"
  [ -n "$effort" ] && out+=" ${DIM}${effort}${R}"
  [ -n "$agent" ] && out+=" ${DIM}@${agent}${R}"
fi

# ---- 上下文进度条 ----
if [ -z "$used" ] && [ -n "$size" ] && [ -n "$tin" ] && [ "$size" -gt 0 ] 2>/dev/null; then
  used=$(awk -v a="$tin" -v b="$size" 'BEGIN{printf "%.0f", a/b*100}')
fi
if [ -n "$used" ]; then
  pct=$(awk -v v="$used" 'BEGIN{printf "%d", (v<0?0:(v>100?100:v))}')
  filled=$(( pct / 10 )); [ "$filled" -gt 10 ] && filled=10
  bar=""
  for ((i=0;i<10;i++)); do
    if [ "$i" -lt "$filled" ]; then bar+="█"; else bar+="░"; fi
  done
  if   [ "$pct" -ge 85 ]; then ctxc=$B$C_HOT
  elif [ "$pct" -ge 60 ]; then ctxc=$C_WARN
  else ctxc=$C_OK; fi
  tokens=""
  if [ -n "$tin" ] && [ -n "$size" ]; then
    tokens=" $(awk -v a="$tin" -v b="$size" 'BEGIN{if(a>=1000)printf "%.0fk",a/1000; else printf "%d",a; printf "/"; if(b>=1000)printf "%.0fk",b/1000; else printf "%d",b}')"
  fi
  out+=" ${SEP} ${ctxc}${bar}${R} ${ctxc}${pct}%${R}${DIM}${tokens}${R}"
fi

# ---- 缓存命中率（bili/原生 prompt cache）----
if [ -n "$hit" ]; then
  hitp=$(awk -v v="$hit" 'BEGIN{ if (v<=1) printf "%.0f", v*100; else printf "%.0f", v }')
  out+=" ${DIM}cache ${hitp}%${R}"
fi

# ---- 费用 / 耗时 ----
# Claude 的 cost.total_cost_usd 只有美元，也没有货币选项，所以显示前自己折成人民币。
# 汇率由 ~/.local/bin/cny-rate 提供（DeepSeek 双币价目表隐含的 USD→CNY，每天 09:00
# 之后刷新一次，取不到时脚本自己兜底 6.75），和 pi 的 cny-cost 扩展共用同一份缓存。
money=""
if [ -n "$cost" ]; then
  rate=$("$HOME/.local/bin/cny-rate" 2>/dev/null)
  case "$rate" in '' | *[!0-9.]*) rate=6.75 ;; esac
  money=$(awk -v c="$cost" -v r="$rate" 'BEGIN{ c=c*r; if (c>=0.01) printf "¥%.2f", c; else if (c>0) printf "¥%.3f", c }')
fi
t=""
if [ -n "$dur" ]; then
  t=$(awk -v ms="$dur" 'BEGIN{ s=int(ms/1000); if (s>=3600) printf "%dh%02dm", int(s/3600), int(s%3600/60); else if (s>=60) printf "%dm", int(s/60); else printf "%ds", s }')
fi
if [ -n "$money" ] || [ -n "$t" ]; then
  out+=" ${SEP} ${C_COST}${money}${R}"
  [ -n "$t" ] && out+=" ${DIM}${t}${R}"
fi

# ---- 订阅额度 ----
rl=""
[ -n "$r5" ] && rl+="5h $(awk -v v="$r5" 'BEGIN{printf "%d%%", v}')"
[ -n "$r7" ] && rl+="${rl:+ }7d $(awk -v v="$r7" 'BEGIN{printf "%d%%", v}')"
[ -n "$rl" ] && out+=" ${SEP} ${DIM}${rl}${R}"

printf '%s\n' "$out"
