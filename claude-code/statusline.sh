#!/bin/bash
# Claude Code 状态栏(仿 agy 风格)
# 模型 effort · 上下文 % (已用/总量) · 5h % (重置倒计时) · 周 % (重置倒计时) · 费用 · 版本
# 输入:Claude Code 通过 stdin 传入的 JSON。缺失的字段对应片段会自动跳过,不会报错。
# 兼容 macOS 自带的 bash 3.2。

input=$(cat)
now=$(date +%s)

# ───────────── 配色(想改颜色只改这里)─────────────
if [ "$COLORTERM" = "truecolor" ] || [ "$COLORTERM" = "24bit" ]; then
  C_MODEL=$'\033[38;2;255;159;67m'    # 橙:模型 + effort
  C_CTX=$'\033[38;2;95;220;110m'      # 绿:上下文
  C_QUOTA=$'\033[38;2;80;140;255m'    # 蓝:5h / 周
  C_COST=$'\033[38;2;165;90;240m'     # 紫:费用
  C_VER=$'\033[38;2;230;230;230m'     # 白:版本
  C_SEP=$'\033[38;2;110;115;130m'     # 灰:分隔符
else  # 终端不支持真彩色时退回 256 色
  C_MODEL=$'\033[38;5;208m'
  C_CTX=$'\033[38;5;78m'
  C_QUOTA=$'\033[38;5;75m'
  C_COST=$'\033[38;5;135m'
  C_VER=$'\033[38;5;253m'
  C_SEP=$'\033[38;5;244m'
fi
RESET=$'\033[0m'
BOLD=$'\033[1m'
SEP="  ${C_SEP}·${RESET}  "

# ───────────── 解析 JSON(一次 jq,缺失值用 "-" 占位)─────────────
parsed=$(printf '%s' "$input" | jq -r '
  def s:   if . == null or . == "" then "-" else tostring end;
  def pct: if . == null then "-" else (round | tostring) end;
  def int: if . == null then "-" else (floor | tostring) end;
  [ (.model.display_name | s),
    (.effort.level | s),
    (.context_window.used_percentage | pct),
    ( .context_window.current_usage
      | if . == null then null
        else ((.input_tokens // 0) + (.cache_creation_input_tokens // 0) + (.cache_read_input_tokens // 0))
        end | int ),
    (.context_window.context_window_size | int),
    (.rate_limits.five_hour.used_percentage | pct),
    (.rate_limits.five_hour.resets_at | int),
    (.rate_limits.seven_day.used_percentage | pct),
    (.rate_limits.seven_day.resets_at | int),
    (.cost.total_cost_usd | if . == null then "-" else (. * 100 | round | tostring) end),
    (.version | s)
  ] | join("\t")' 2>/dev/null)

IFS=$'\t' read -r model effort ctx_pct ctx_used ctx_size \
  five_pct five_reset week_pct week_reset cost_cents version <<< "$parsed"

# ───────────── 工具函数 ─────────────
has() { [ -n "$1" ] && [ "$1" != "-" ]; }

is_int() {
  case $1 in
    ''|*[!0-9]*) return 1 ;;
    *) return 0 ;;
  esac
}

# 已用百分比 -> 剩余百分比(最低 0)
remain() {
  local r=$(( 100 - $1 ))
  [ "$r" -lt 0 ] && r=0
  printf '%d' "$r"
}

# 142000 -> 142k;1000000 -> 1M;1500000 -> 1.5M
fmt_tokens() {
  local n=$1
  if [ "$n" -ge 1000000 ]; then
    if [ $(( n % 1000000 )) -eq 0 ]; then
      printf '%dM' $(( n / 1000000 ))
    else
      printf '%d.%dM' $(( n / 1000000 )) $(( (n % 1000000) / 100000 ))
    fi
  elif [ "$n" -ge 1000 ]; then
    printf '%dk' $(( (n + 500) / 1000 ))
  else
    printf '%d' "$n"
  fi
}

# 重置时间戳 -> 倒计时:4d4h / 3h31m / 12m;缺失或已过期则无输出
countdown() {
  is_int "$1" || return 0
  local left=$(( $1 - now )) d h m
  [ "$left" -le 0 ] && return 0
  d=$(( left / 86400 ))
  h=$(( (left % 86400) / 3600 ))
  m=$(( (left % 3600) / 60 ))
  if [ "$d" -gt 0 ]; then
    printf '%dd%dh' "$d" "$h"
  elif [ "$h" -gt 0 ]; then
    printf '%dh%02dm' "$h" "$m"
  else
    printf '%dm' "$m"
  fi
}

# 一个片段:加粗标签 + 百分比 [(括号内容)]。$1=颜色 $2=标签 $3=百分比 $4=括号内容(可空)
seg() {
  local out="${BOLD}$1$2${RESET} $1$3%"
  [ -n "$4" ] && out="${out}($4)"
  printf '%s%s' "$out" "$RESET"
}

# ───────────── 组装 ─────────────
parts=()

# 模型 + effort(橙)
if has "$model"; then
  m=$model
  has "$effort" && m="$m $effort"
  parts+=("${C_MODEL}${m}${RESET}")
fi

# 上下文(绿):12%(142k/1M)
if is_int "$ctx_pct"; then
  detail=""
  if is_int "$ctx_size"; then
    is_int "$ctx_used" || ctx_used=$(( ctx_size * ctx_pct / 100 ))
    detail="$(fmt_tokens "$ctx_used")/$(fmt_tokens "$ctx_size")"
  fi
  parts+=("$(seg "$C_CTX" "上下文" "$ctx_pct" "$detail")")
fi

# 5h 额度(蓝):88%(3h31m)
if is_int "$five_pct"; then
  parts+=("$(seg "$C_QUOTA" "5h" "$(remain "$five_pct")" "$(countdown "$five_reset")")")
fi

# 周额度(蓝):53%(4d4h)
if is_int "$week_pct"; then
  parts+=("$(seg "$C_QUOTA" "周" "$(remain "$week_pct")" "$(countdown "$week_reset")")")
fi

# 本会话费用(紫):$0.49(按 API 价格折算的参考值)
if is_int "$cost_cents"; then
  parts+=("$(printf '%s%s费用%s %s$%d.%02d%s' "$BOLD" "$C_COST" "$RESET" "$C_COST" $(( cost_cents / 100 )) $(( cost_cents % 100 )) "$RESET")")
fi

# 版本(白)
if has "$version"; then
  parts+=("${C_VER}v${version}${RESET}")
fi

out=""
for p in "${parts[@]}"; do
  [ -n "$out" ] && out="${out}${SEP}"
  out="${out}${p}"
done

# 行首先 RESET 一次,清掉 Claude Code 可能附加的变暗样式,让颜色更接近图里
[ -n "$out" ] && printf '%s%s\n' "$RESET" "$out"
exit 0
