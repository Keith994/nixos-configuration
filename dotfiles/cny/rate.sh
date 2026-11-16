#!/usr/bin/env bash
# 打印 USD→CNY 汇率（两位小数，如 6.72），给 claude 状态栏和 pi 扩展共用。
#
# 来源是 DeepSeek 的双币价目表：同一张表在英文页是 $、中文页是元，两边并不严格按某个
# 汇率换算（他们自己按 6.67 / 6.82 两档取整）。所以把两页的数字交叉相除取中位数，得到
# 「DeepSeek 计费口径」下的隐含汇率 —— 比外部 FX 接口更贴近实际账单，也少一个第三方依赖。
#
# 刷新：每天 09:00 之后第一次被调用时在后台重抓一次，结果写 ~/.cache/cny/usd-cny。
# 抓取失败保留旧值；连旧值都没有就用 6.75 兜底。脚本**永远**只打印一个数字并 exit 0：
# 它跑在状态栏热路径上，不能因为网络或解析问题让整行消失。
set -uo pipefail

CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/cny"
FILE="$CACHE/usd-cny"
FALLBACK=${CNY_RATE_FALLBACK:-6.75}
EN_URL="https://api-docs.deepseek.com/quick_start/pricing"
ZH_URL="https://api-docs.deepseek.com/zh-cn/quick_start/pricing"

# 手动覆盖：想临时按某个汇率看的时候 CNY_RATE=7.1 claude
if [ -n "${CNY_RATE:-}" ]; then
  printf '%s\n' "$CNY_RATE"
  exit 0
fi

refresh() {
  mkdir -p "$CACHE" || return 1
  # 状态栏和 pi 扩展可能同时触发，同一时刻只让一个进程去抓
  exec 9>"$CACHE/refresh.lock" || return 1
  flock -n 9 || return 1

  local en zh tmp rate
  tmp=$(mktemp -d) || return 1
  en=$(curl -fsSL -m 10 --retry 1 "$EN_URL") || {
    rm -rf "$tmp"
    return 1
  }
  zh=$(curl -fsSL -m 10 --retry 1 "$ZH_URL") || {
    rm -rf "$tmp"
    return 1
  }
  printf '%s' "$en" | grep -o '\$[0-9][0-9.]*' | tr -d '$' | sort -u >"$tmp/usd"
  printf '%s' "$zh" | grep -o '[0-9][0-9.]*元' | tr -d '元' | sort -u >"$tmp/cny"

  # 两页条目大多能一一对应，但也混着「每千次搜索 / 每万字符」这类单页独有的价格。
  # 只保留 4~10 这个明显合理的比值区间，再取中位数，噪声就淹不掉真实汇率了。
  rate=$(
    awk 'NR==FNR { u[++n] = $1; next }
         { for (i = 1; i <= n; i++) { r = $1 / u[i]; if (r >= 4 && r <= 10) print r } }' \
      "$tmp/usd" "$tmp/cny" |
      sort -n | awk '{ a[NR] = $1 } END { if (NR >= 3) printf "%.2f", a[int((NR + 1) / 2)] }'
  )
  rm -rf "$tmp"
  [ -n "$rate" ] && printf '%s\n' "$rate" >"$FILE"
}

now=$(date +%s)
# 「今天 09:00」的基准点：还没到 9 点就退回昨天，保证每天只刷一次
today9=$(date -d 'today 09:00' +%s 2>/dev/null) || today9=$now
[ "$now" -lt "$today9" ] && today9=$((today9 - 86400))

rate=""
if [ -s "$FILE" ] && [ "$(stat -c %Y "$FILE")" -ge "$today9" ]; then
  rate=$(head -1 "$FILE")
else
  # 过期或缺失：后台刷新，先把手上现有的值给出去（调用方等不起网络）
  (refresh) >/dev/null 2>&1 9>&- &
  rate=$(head -1 "$FILE" 2>/dev/null)
fi

case "$rate" in
  '' | *[!0-9.]*) rate=$FALLBACK ;;
esac
printf '%s\n' "$rate"
