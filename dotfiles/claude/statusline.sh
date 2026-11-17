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

# ---- 费用（自己按 DeepSeek 价目实算）/ 耗时 ----
# 不能用 .cost.total_cost_usd：claude-code 内置价目表只有 Anthropic 的 6 个 pricing tier，
# 未知模型（deepseek-*）统一落到 tier_5_25（$5/M in、$25/M out、$0.5/M cache read），
# 实测比 DeepSeek 实价虚高 17~33 倍，缓存读那一项约 100 倍。它自己的 /cost 也会追一句
# "(costs may be inaccurate due to usage of unknown models)"；bundle 里没有任何自定义价目的
# 设置项（customPricing / modelPricing / pricingOverrides 全无），所以只能在状态栏里自己算：
# 读 stdin 的 .transcript_path，按 message.id 去重累加 usage，逐条用它自己的 UTC 时间戳判峰谷。
#
# 价目表（USD / 1M tokens，2026-11 官方 Models & Pricing）：
#            cache miss      cache hit       output
#   flash    0.15 / 0.30     0.003 / 0.006   0.6 / 1.2     （谷 / 峰）
#   pro      0.66 / 1.32     0.022 / 0.044   1.98 / 3.96
# 峰时 = 周一至周五 01:00-04:00、06:00-10:00 UTC；中国法定节假日按谷时算，清单在
# ~/.claude/cn-holidays.txt（modules/home/claude.nix 软链）。表里没有的模型才回落到
# claude 自己给的 total_cost_usd（也就是那个虚高的数字）。
# 汇率由 ~/.local/bin/cny-rate 提供（DeepSeek 双币价目表隐含的 USD→CNY，和 pi 的 cny-cost
# 扩展共用同一份缓存），取不到时兜底 6.75。
usd=""
transcript=$(get '.transcript_path')
if [ -n "$transcript" ] && [ -r "$transcript" ] && [ "$(stat -c %s "$transcript" 2>/dev/null || echo 0)" -lt 20971520 ]; then
  usd=$(
    jq -r 'select(.message.usage)
        | [ (.message.id // .uuid // ""),
            (.timestamp // ""),
            (.message.model // ""),
            (.message.usage.input_tokens // 0),
            (.message.usage.cache_creation_input_tokens // 0),
            (.message.usage.cache_read_input_tokens // 0),
            (.message.usage.output_tokens // 0) ]
        | @tsv' "$transcript" 2>/dev/null |
      awk -F'\t' -v now="$(date -u +%Y-%m-%dT%H:%M:%S)" -v hf="$HOME/.claude/cn-holidays.txt" '
        function dow(y, m, d,   t, wd) {   # 0=周日，Sakamoto
          if (m < 2) { m += 12; y -= 1 }
          split("0 3 2 5 0 3 5 1 4 6 2 4", t, " ")
          return (y + int(y/4) - int(y/100) + int(y/400) + t[m] + d) % 7
        }
        BEGIN {
          if (hf != "") {
            while ((getline line < hf) > 0)
              if (line ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) hol[line] = 1
            close(hf)
          }
        }
        {
          id = $1
          if (id != "" && seen[id]++) next
          cls = ""
          if ($3 ~ /deepseek/) cls = ($3 ~ /pro/) ? "pro" : "flash"
          if (cls == "") {
            # <synthetic> 这类没有真实消耗的行不算“未知模型”
            if ($4 + $5 + $6 + $7 > 0) unknown = 1
            next
          }
          ts = ($2 != "") ? $2 : now
          d  = substr(ts, 1, 10); h = substr(ts, 12, 2) + 0
          y  = substr(ts, 1, 4) + 0; mo = substr(ts, 6, 2) + 0; dd = substr(ts, 9, 2) + 0
          wd = dow(y, mo, dd)
          peak = (wd >= 1 && wd <= 5 && !(d in hol) && ((h >= 1 && h <= 3) || (h >= 6 && h <= 9)))
          if (cls == "pro") { miss = peak ? 1.32 : 0.66; hit = peak ? 0.044 : 0.022; outp = peak ? 3.96 : 1.98 }
          else              { miss = peak ? 0.30 : 0.15; hit = peak ? 0.006 : 0.003; outp = peak ? 1.2  : 0.6  }
          usd += ($4 + $5) * miss / 1e6 + $6 * hit / 1e6 + $7 * outp / 1e6
          n++
        }
        END { printf "%s\t%d\t%d\n", (n ? sprintf("%.6f", usd) : ""), n, unknown + 0 }'
  )
  # 有未知模型 / 没解析到任何 usage 时，退回 claude 自己算的数
  n=$(printf '%s' "$usd" | cut -f2)
  unknown=$(printf '%s' "$usd" | cut -f3)
  if [ "${unknown:-1}" != "0" ] || [ "${n:-0}" -eq 0 ]; then
    usd=""
  else
    usd=$(printf '%s' "$usd" | cut -f1)
  fi
fi
[ -n "$usd" ] || usd=$cost

money=""
if [ -n "$usd" ]; then
  rate=$("$HOME/.local/bin/cny-rate" 2>/dev/null)
  case "$rate" in '' | *[!0-9.]*) rate=6.75 ;; esac
  money=$(awk -v c="$usd" -v r="$rate" 'BEGIN{ c=c*r; if (c>=0.01) printf "¥%.2f", c; else if (c>0) printf "¥%.3f", c }')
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
