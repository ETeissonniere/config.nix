if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  c_reset=$'\033[0m'
  c_bold=$'\033[1m'
  c_dim=$'\033[2m'
  c_red=$'\033[31m'
  c_green=$'\033[32m'
  c_yellow=$'\033[33m'
  c_cyan=$'\033[36m'
else
  c_reset=""
  c_bold=""
  c_dim=""
  c_red=""
  c_green=""
  c_yellow=""
  c_cyan=""
fi

repeat_char() {
  local char="$1" count="$2" out="" i
  for ((i = 0; i < count; i++)); do
    out+="$char"
  done
  printf '%s' "$out"
}

term_width() {
  local cols="${COLUMNS:-}"
  if [ -z "$cols" ] && [ -t 1 ]; then
    local size
    if size=$(stty size 2>/dev/null); then
      cols=${size##* }
    fi
  fi
  if ! [[ "$cols" =~ ^[0-9]+$ ]]; then
    cols=72
  fi
  local width=$((cols - 4))
  if ((width < 56)); then
    width=56
  elif ((width > 74)); then
    width=74
  fi
  printf '%d' "$width"
}

format_uptime() {
  local raw secs days hours mins out=""
  read -r raw _ < /proc/uptime
  secs=${raw%%.*}
  days=$((secs / 86400))
  hours=$(((secs % 86400) / 3600))
  mins=$(((secs % 3600) / 60))
  if ((days > 0)); then
    out+="${days}d "
  fi
  if ((hours > 0)); then
    out+="${hours}h "
  fi
  out+="${mins}m"
  printf '%s' "$out"
}

format_age() {
  local ts="$1"
  local now ts_epoch diff
  if [ -z "$ts" ]; then
    printf 'unknown'
    return
  fi
  now=$(printf '%(%s)T' -1)
  if ! ts_epoch=$(date -d "$ts" +%s 2>/dev/null); then
    printf '%s' "$ts"
    return
  fi
  diff=$((now - ts_epoch))
  if ((diff < 0)); then
    diff=0
  fi
  if ((diff < 60)); then
    printf '<1m ago'
  elif ((diff < 3600)); then
    printf '%dm ago' "$((diff / 60))"
  elif ((diff < 86400)); then
    printf '%dh ago' "$((diff / 3600))"
  else
    printf '%dd ago' "$((diff / 86400))"
  fi
}

render_bar() {
  local pct="$1" color="$2" bar_width=14 filled empty
  if ! [[ "$pct" =~ ^[0-9]+$ ]]; then
    pct=0
  fi
  if ((pct > 100)); then
    pct=100
  fi
  filled=$(((pct * bar_width + 50) / 100))
  if ((pct > 0 && filled == 0)); then
    filled=1
  fi
  empty=$((bar_width - filled))
  printf '%s%s%s%s%s%s' \
    "$color" "$(repeat_char '━' "$filled")" "$c_reset" \
    "$c_dim" "$(repeat_char '─' "$empty")" "$c_reset"
}

print_row() {
  local label="$1" content="$2"
  if [ -n "$label" ]; then
    printf '  %s%-12s%s%s\n' "$c_dim" "$label" "$c_reset" "$content"
  else
    printf '  %-12s%s\n' "" "$content"
  fi
}

width=$(term_width)
read -r hostname < /proc/sys/kernel/hostname
read -r load1 _ < /proc/loadavg
meta="up $(format_uptime) · load ${load1}"
pad=$((width - ${#hostname} - ${#meta}))
if ((pad < 2)); then
  pad=2
fi

printf '\n  %s%s%s%s%s%s%s%s\n' \
  "$c_bold" "$c_red" "$hostname" "$c_reset" \
  "$(repeat_char ' ' "$pad")" \
  "$c_dim" "$meta" "$c_reset"
printf '  %s%s%s\n' "$c_dim" "$(repeat_char '─' "$width")" "$c_reset"

failed_units=()
while read -r unit _; do
  if [ -n "$unit" ]; then
    failed_units+=("$unit")
  fi
done < <(systemctl --failed --no-legend --plain --no-pager 2>/dev/null || true)

if ((${#failed_units[@]} > 0)); then
  count=${#failed_units[@]}
  noun="unit"
  if ((count != 1)); then
    noun="units"
  fi
  print_row "Units" "${c_red}✕ ${count} failed ${noun}${c_reset}"
  last_idx=$((count - 1))
  for i in "${!failed_units[@]}"; do
    branch="├─"
    if ((i == last_idx)); then
      branch="└─"
    fi
    print_row "" "${c_dim}${branch}${c_reset} ${c_red}${failed_units[$i]}${c_reset}"
  done
else
  print_row "Units" "${c_green}✓${c_reset} ${c_dim}all healthy${c_reset}"
fi

container_names=()
container_states=()
while read -r unit _ active sub _; do
  if [ -z "$unit" ]; then
    continue
  fi
  name=${unit#container@}
  name=${name%.service}
  container_names+=("$name")
  container_states+=("${active}:${sub}")
done < <(systemctl list-units --all --type=service --no-legend --plain --no-pager 'container@*.service' 2>/dev/null || true)

if ((${#container_names[@]} > 0)); then
  for i in "${!container_names[@]}"; do
    name=${container_names[$i]}
    state=${container_states[$i]}
    active=${state%%:*}
    sub=${state#*:}
    case "$state" in
      active:running)
        glyph="${c_green}●${c_reset}"
        label_state="${c_green}running${c_reset}"
        ;;
      failed:*)
        glyph="${c_red}✕${c_reset}"
        label_state="${c_red}failed${c_reset}"
        ;;
      activating:* | reloading:* | deactivating:*)
        glyph="${c_yellow}◐${c_reset}"
        label_state="${c_yellow}${active}${c_reset}"
        ;;
      *)
        glyph="${c_dim}○${c_reset}"
        label_state="${c_dim}${sub:-$active}${c_reset}"
        ;;
    esac
    row_label=""
    if ((i == 0)); then
      row_label="Containers"
    fi
    formatted=$(printf '%s %-18s %s' "$glyph" "$name" "$label_state")
    print_row "$row_label" "$formatted"
  done
fi

mounted_disks=()
for mp in /persist /data; do
  if findmnt --mountpoint "$mp" --noheadings >/dev/null 2>&1; then
    mounted_disks+=("$mp")
  fi
done

if ((${#mounted_disks[@]} > 0)); then
  disk_idx=0
  while read -r target used size pcent; do
    if [ -z "$target" ]; then
      continue
    fi
    pct=${pcent%\%}
    if [[ "$pct" =~ ^[0-9]+$ ]] && ((pct >= 90)); then
      pcolor=$c_red
    elif [[ "$pct" =~ ^[0-9]+$ ]] && ((pct >= 80)); then
      pcolor=$c_yellow
    else
      pcolor=$c_green
    fi
    bar=$(render_bar "$pct" "$pcolor")
    row_label=""
    if ((disk_idx == 0)); then
      row_label="Disks"
    fi
    formatted=$(printf '%-10s %s  %s%4s%s  %s%s / %s%s' \
      "$target" "$bar" "$pcolor" "$pcent" "$c_reset" "$c_dim" "$used" "$size" "$c_reset")
    print_row "$row_label" "$formatted"
    disk_idx=$((disk_idx + 1))
  done < <(df -h --output=target,used,size,pcent -- "${mounted_disks[@]}" 2>/dev/null | tail -n +2 || true)
fi

backup_services=()
while read -r unit _; do
  if [ -n "$unit" ]; then
    backup_services+=("$unit")
  fi
done < <(systemctl list-unit-files --type=service --no-legend --no-pager 'restic-backups-*.service' 2>/dev/null || true)

if ((${#backup_services[@]} > 0)); then
  backup_idx=0
  id=""
  active_state=""
  result=""
  start_ts=""
  exit_ts=""
  state_ts=""

  flush_backup() {
    if [ -z "$id" ]; then
      return 0
    fi
    local name glyph detail age last_trigger row_label formatted
    name=${id#restic-backups-}
    name=${name%.service}

    if [[ "$active_state" == "activating" || "$active_state" == "active" ]]; then
      age=$(format_age "${start_ts:-$state_ts}")
      glyph="${c_cyan}◐${c_reset}"
      detail="${c_cyan}running${c_reset} ${c_dim}· ${age}${c_reset}"
    elif [[ "$active_state" == "failed" || (-n "$result" && "$result" != "success") ]]; then
      age=$(format_age "${exit_ts:-$state_ts}")
      glyph="${c_red}✕${c_reset}"
      detail="${c_red}failed${c_reset} ${c_dim}(${result:-failed}) · ${age}${c_reset}"
    elif [[ -n "$exit_ts" ]]; then
      age=$(format_age "$exit_ts")
      glyph="${c_green}✓${c_reset}"
      detail="${c_green}ok${c_reset} ${c_dim}· ${age}${c_reset}"
    else
      last_trigger=$(systemctl show --no-pager --property=LastTriggerUSec --value -- "${id%.service}.timer" 2>/dev/null || true)
      glyph="${c_dim}○${c_reset}"
      if [[ -n "$last_trigger" && "$last_trigger" != "n/a" ]]; then
        age=$(format_age "$last_trigger")
        detail="${c_dim}idle · last trigger ${age}${c_reset}"
      else
        detail="${c_dim}never run${c_reset}"
      fi
    fi

    row_label=""
    if ((backup_idx == 0)); then
      row_label="Backups"
    fi
    formatted=$(printf '%s %-18s %s' "$glyph" "$name" "$detail")
    print_row "$row_label" "$formatted"
    backup_idx=$((backup_idx + 1))

    id=""
    active_state=""
    result=""
    start_ts=""
    exit_ts=""
    state_ts=""
  }

  while IFS='=' read -r key val; do
    if [ -z "$key" ]; then
      flush_backup
      continue
    fi
    case "$key" in
      Id) id="$val" ;;
      ActiveState) active_state="$val" ;;
      Result) result="$val" ;;
      ExecMainStartTimestamp) start_ts="$val" ;;
      ExecMainExitTimestamp) exit_ts="$val" ;;
      StateChangeTimestamp) state_ts="$val" ;;
    esac
  done < <(
    systemctl show --no-pager \
      --property=Id,ActiveState,Result,ExecMainStartTimestamp,ExecMainExitTimestamp,StateChangeTimestamp \
      -- "${backup_services[@]}" 2>/dev/null || true
    printf '\n'
  )
fi

printf '\n'
