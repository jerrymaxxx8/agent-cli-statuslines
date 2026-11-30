#!/bin/sh
# Ultra-lightweight Antigravity CLI (agy) statusLine script
# Single native /usr/bin/jq pass, zero external subshells or network calls.
/usr/bin/jq -r '
  def esc($c): "\u001b[" + $c + "m";
  def rst: "\u001b[0m";

  # ===== 配色配置区 (RGB: 38;2;R;G;B，1:1 取自参考图) =====
  def dim:     esc("38;2;160;168;180"); # 分隔符 ·：柔灰 #A0A8B4
  def c_model: esc("38;2;255;156;74");  # 模型与推理深度：纯正暖橙 #FF9C4A
  def c_ctx:   esc("38;2;153;203;140"); # 上下文：绿色 #99CB8C
  def c_quota: esc("38;2;133;179;248"); # 额度栏(5h/周/A/O)：蓝色 #85B3F8
  def c_ready: esc("38;2;188;155;249"); # Ready 状态：紫色 #BC9BF9
  def c_auto:  esc("38;2;236;213;123"); # Auto 模式：黄色 #ECD57B
  def c_ver:   esc("38;2;255;255;255"); # 版本号：白色 #FFFFFF
  def c_warn:  esc("38;2;224;122;130"); # 异常/错误：柔红 #E07A82
  def c_cyan:  esc("38;2;136;192;208"); # 辅助状态(Thinking/Edit)：雾青 #88C0D0

  def fmt_tok:
    if . == null or . < 0 then "0"
    elif . >= 1000000 then
      if (. >= 1000000 and . <= 1050000) then "1M"
      elif (. >= 2000000 and . <= 2100000) then "2M"
      else (((. / 100000 | round) / 10) | tostring | sub("\\.0$"; "")) + "M"
      end
    elif . >= 1000 then
      ((. / 1000 | round) | tostring) + "k"
    else
      (. | round | tostring)
    end;

  def fmt_dur:
    if . == null or . <= 0 then ""
    else
      (. | floor) as $s |
      ($s / 86400 | floor) as $d |
      (($s % 86400) / 3600 | floor) as $h |
      (($s % 3600) / 60 | floor) as $m |
      if $d > 0 then (if $h > 0 then "\($d)d\($h)h" else "\($d)d" end)
      elif $h > 0 then (if $m > 0 then "\($h)h\($m)m" else "\($h)h" end)
      elif $m > 0 then "\($m)m"
      else "<1m"
      end
    end;

  def fmt_usd:
    if . == null or (type != "number") or . < 0 then ""
    elif . >= 0.0005 and . < 0.01 then
      (. * 1000 | round) as $m |
      "$\(($m / 1000 | floor)).\((($m % 1000) | tostring) | if length == 1 then "00" + . elif length == 2 then "0" + . else . end)"
    else
      (. * 100 | round) as $c |
      "$\(($c / 100 | floor)).\((($c % 100) | tostring) | if length == 1 then "0" + . else . end)"
    end;

  def secs_left:
    if (.reset_in_seconds // null) != null then .reset_in_seconds
    elif (.resets_at // null) != null then
      if (.resets_at | type) == "number" then (.resets_at - now)
      else ((try (.resets_at | fromdateiso8601) catch 0) - now)
      end
    elif (.reset_time // null) != null then
      if (.reset_time | type) == "number" then (.reset_time - now)
      else ((try (.reset_time | fromdateiso8601) catch 0) - now)
      end
    else null
    end;

  def rem_pct:
    if (.remaining_fraction // null) != null then
      (.remaining_fraction * 100 | round)
    elif (.remaining_percentage // null) != null then
      (.remaining_percentage | round)
    elif (.used_percentage // null) != null then
      ((100 - .used_percentage) | round)
    elif (.utilization // null) != null then
      ((100 - .utilization) | round)
    else null
    end;

  def quota_color($p): c_quota;

  def ctx_color($p): c_ctx;

  def family_match($k; $want_3p):
    if $want_3p then ($k | test("claude|gpt|sonnet|opus|haiku|third|3p"))
    else ($k | test("gemini|neon|google"))
    end;

  def pick_bucket($buckets; $is_3p; $pattern):
    ($buckets | if type == "object" then to_entries else [] end
      | map(select((.value | type) == "object" and (.value.disabled // false) != true))
      | map(select(.key | ascii_downcase | test($pattern)))
    ) as $matched |
    if ($matched | length) == 0 then null
    else
      ($matched | map(select(family_match(.key | ascii_downcase; $is_3p)))) as $preferred |
      (if ($preferred | length) > 0 then $preferred[0].value else $matched[0].value end)
    end;

  def pick_other_bucket($buckets; $is_3p; $pattern):
    ($buckets | if type == "object" then to_entries else [] end
      | map(select((.value | type) == "object" and (.value.disabled // false) != true))
      | map(select(.key | ascii_downcase | test($pattern)))
      | map(select(family_match(.key | ascii_downcase; ($is_3p | not))))
    ) as $matched |
    if ($matched | length) > 0 then $matched[0].value else null end;

  def fmt_quota($label; $b):
    if $b == null then ""
    else
      ($b | rem_pct) as $p |
      if $p == null then ""
      else
        ($b | secs_left | fmt_dur) as $t |
        quota_color($p) + $label + " \($p)%" + (if $t != "" then "(\($t))" else "" end) + rst
      end
    end;

  def fmt_other_pool($label; $b5; $bw):
    (if $b5 != null then ($b5 | rem_pct) else null end) as $p5 |
    (if $bw != null then ($bw | rem_pct) else null end) as $pw |
    if $p5 != null and $pw != null then
      c_quota + $label + " \($p5)%/\($pw)%" + rst
    elif $p5 != null then
      c_quota + $label + " \($p5)%" + rst
    elif $pw != null then
      c_quota + $label + " \($pw)%" + rst
    else ""
    end;

  # 1. Model & reasoning effort
  ((.model.display_name // .model.id // "") | tostring) as $raw_model |
  ((.model.effort // "") | tostring | ascii_downcase) as $raw_effort |
  ([$raw_model | capture("\\s*\\((?<e>minimal|low|medium|high|xhigh|max)\\)\\s*$"; "i").e] | .[0] // "" | ascii_downcase) as $embedded_effort |
  (if $raw_effort != "" then $raw_effort else $embedded_effort end) as $effort |
  ($raw_model | sub("\\s*\\((minimal|low|medium|high|xhigh|max)\\)\\s*$"; ""; "i")) as $model_name |
  ((($raw_model + " " + (.model.id // "")) | ascii_downcase) | test("claude|gpt|sonnet|opus|haiku|o3|o4")) as $is_3p |

  (if $model_name != "" then
    c_model + $model_name + (if $effort != "" then " " + $effort else "" end) + rst
  else "" end) as $seg_model |

  # 2. Context window
  (.context_window // {}) as $cw |
  ($cw.context_window_size // 0) as $cw_size |
  ($cw.current_usage // {}) as $cu |
  (($cu.input_tokens // 0) + ($cu.cache_read_input_tokens // 0) + ($cu.cache_creation_input_tokens // 0)) as $cu_sum |
  ($cw.used_percentage // null) as $raw_pct |
  (if $cu_sum > 0 then $cu_sum
   elif ($cw.estimated_tokens // 0) > 0 then $cw.estimated_tokens
   elif $raw_pct != null and $cw_size > 0 then ($cw_size * $raw_pct / 100 | round)
   else 0 end) as $used_tok |
  (if $raw_pct != null then ($raw_pct | round)
   elif $cw_size > 0 and $used_tok > 0 then ($used_tok * 100 / $cw_size | round)
   else null end) as $ctx_pct |

  (if $ctx_pct != null then
    ctx_color($ctx_pct) + "上下文 \($ctx_pct)%" +
    (if $cw_size > 0 then "(\($used_tok | fmt_tok)/\($cw_size | fmt_tok))" else "" end) + rst
  else "" end) as $seg_ctx |

  # 3. Active & secondary model pool quotas
  (.quota // .rate_limits // {}) as $q |
  (pick_bucket($q; $is_3p; "5h|five[_-]?hour|session")) as $b5h |
  (pick_bucket($q; $is_3p; "week|7d|seven[_-]?day")) as $bwk |
  (if $b5h == null and $bwk == null and (($q.remaining_fraction // null) != null) then
    fmt_quota("额度"; $q)
   else "" end) as $seg_qflat |
  (pick_other_bucket($q; $is_3p; "5h|five[_-]?hour|session")) as $o5h |
  (pick_other_bucket($q; $is_3p; "week|7d|seven[_-]?day")) as $owk |
  (if $is_3p then "Gem" else "A/O" end) as $other_label |
  (fmt_other_pool($other_label; $o5h; $owk)) as $seg_other_q |

  # 4. Billing: estimated session cost & AI Credits
  (.cost // null) as $cost_obj |
  (if ($cost_obj | type) == "object" then
     ($cost_obj.total_cost_usd // $cost_obj.total_usd // (if ($cost_obj.estimated | type) == "number" then $cost_obj.estimated else null end))
   elif ($cost_obj | type) == "number" then $cost_obj
   else null end) as $cost_val |
  (if $cost_val != null then esc("35") + ($cost_val | fmt_usd) + rst else "" end) as $seg_cost |

  (.ai_credits // .credits // null) as $cr_obj |
  (if ($cr_obj | type) == "object" then
     ($cr_obj.remaining // $cr_obj.available // $cr_obj.available_credits // $cr_obj.balance // $cr_obj.amount // null)
   elif ($cr_obj | type) == "number" then $cr_obj
   else null end) as $cr_val |
  (if $cr_val != null then esc("35") + "积分 \($cr_val | round)" + rst else "" end) as $seg_credits |

  # 5. Agent state
  ((.agent_state // "") | tostring | ascii_downcase) as $st |
  (if $st == "idle" then c_ready + "Ready" + rst
   elif $st == "working" then c_auto + "Working" + rst
   elif $st == "thinking" then c_cyan + "Thinking" + rst
   elif $st == "tool_use" then c_cyan + "Running" + rst
   elif $st == "reviewing" or $st == "waiting" then c_auto + "Waiting" + rst
   elif $st == "error" then c_warn + "Error" + rst
   elif $st != "" then c_ready + ($st[0:1] | ascii_upcase) + $st[1:] + rst
   else "" end) as $seg_state |

  # 6. Cycle / execution mode
  (if has("cycle_mode") then ((.cycle_mode // "") | tostring | ascii_downcase) else null end) as $cm |
  (if $cm == null then ""
   elif $cm == "" or $cm == "default" then c_ver + "Default" + rst
   elif $cm == "auto" then c_auto + "Auto" + rst
   elif $cm == "accept-edits" or $cm == "accept_edits" or $cm == "edit" then c_cyan + "Accept-Edits" + rst
   elif $cm == "plan" then c_quota + "Plan" + rst
   else c_warn + ($cm[0:1] | ascii_upcase) + $cm[1:] + rst end) as $seg_mode |

  # 7. CLI version
  ((.version // "") | tostring) as $ver |
  (if $ver != "" then c_ver + "v" + ($ver | sub("^v"; "")) + rst else "" end) as $seg_ver |

  [
    $seg_model,
    $seg_ctx,
    fmt_quota("5h"; $b5h),
    fmt_quota("周"; $bwk),
    $seg_qflat,
    $seg_other_q,
    $seg_cost,
    $seg_credits,
    $seg_state,
    $seg_mode,
    $seg_ver
  ]
  | map(select(. != ""))
  | join(dim + " · " + rst)
' 2>/dev/null || true
