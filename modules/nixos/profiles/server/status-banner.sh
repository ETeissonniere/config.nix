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

join_by() {
  local sep="$1"
  shift
  local first=1 item
  for item in "$@"; do
    if ((first)); then
      printf '%s' "$item"
      first=0
    else
      printf '%s%s' "$sep" "$item"
    fi
  done
}

read -r hostname < /proc/sys/kernel/hostname
read -r load1 _ < /proc/loadavg

printf '\n%s%s%s %s·%s up %s %s·%s load %s\n' \
  "$c_bold" "$hostname" "$c_reset" \
  "$c_dim" "$c_reset" "$(format_uptime)" \
  "$c_dim" "$c_reset" "$load1"

failed_units=()
while read -r unit _; do
  if [ -n "$unit" ]; then
    failed_units+=("$unit")
  fi
done < <(systemctl --failed --no-legend --plain --no-pager 2>/dev/null || true)

if ((${#failed_units[@]} > 0)); then
  printf '  %sfailed:%s     %s%s%s\n' \
    "$c_red" "$c_reset" "$c_red" "$(join_by ', ' "${failed_units[@]}")" "$c_reset"
else
  printf '  %sunits:%s      %sok%s\n' "$c_dim" "$c_reset" "$c_green" "$c_reset"
fi

containers=()
while read -r unit _ active sub _; do
  if [ -z "$unit" ]; then
    continue
  fi
  name=${unit#container@}
  name=${name%.service}
  case "$active:$sub" in
    active:running)
      containers+=("${name} (${c_green}running${c_reset})")
      ;;
    failed:*)
      containers+=("${name} (${c_red}failed${c_reset})")
      ;;
    activating:* | reloading:* | deactivating:*)
      containers+=("${name} (${c_yellow}${active}${c_reset})")
      ;;
    *)
      containers+=("${name} (${c_dim}${sub:-$active}${c_reset})")
      ;;
  esac
done < <(systemctl list-units --all --type=service --no-legend --plain --no-pager 'container@*.service' 2>/dev/null || true)

if ((${#containers[@]} > 0)); then
  printf '  %scontainers:%s %s\n' "$c_dim" "$c_reset" "$(join_by ', ' "${containers[@]}")"
fi

mounted_disks=()
for mp in /persist /data; do
  if findmnt --mountpoint "$mp" --noheadings >/dev/null 2>&1; then
    mounted_disks+=("$mp")
  fi
done

if ((${#mounted_disks[@]} > 0)); then
  disks=()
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
    disks+=("${target} ${used}/${size} (${pcolor}${pcent}${c_reset})")
  done < <(df -h --output=target,used,size,pcent -- "${mounted_disks[@]}" 2>/dev/null | tail -n +2 || true)

  if ((${#disks[@]} > 0)); then
    printf '  %sdisks:%s      %s\n' "$c_dim" "$c_reset" "$(join_by ', ' "${disks[@]}")"
  fi
fi

backup_services=()
while read -r unit _; do
  if [ -n "$unit" ]; then
    backup_services+=("$unit")
  fi
done < <(systemctl list-unit-files --type=service --no-legend --no-pager 'restic-backups-*.service' 2>/dev/null || true)

if ((${#backup_services[@]} > 0)); then
  backups=()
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
    local name status age last_trigger
    name=${id#restic-backups-}
    name=${name%.service}

    if [[ "$active_state" == "activating" || "$active_state" == "active" ]]; then
      age=$(format_age "${start_ts:-$state_ts}")
      status="${c_cyan}running${c_reset} (${age})"
    elif [[ "$active_state" == "failed" || (-n "$result" && "$result" != "success") ]]; then
      age=$(format_age "${exit_ts:-$state_ts}")
      status="${c_red}failed${c_reset} (${result:-failed}, ${age})"
    elif [[ -n "$exit_ts" ]]; then
      age=$(format_age "$exit_ts")
      status="${c_green}ok${c_reset} (${age})"
    else
      last_trigger=$(systemctl show --no-pager --property=LastTriggerUSec --value -- "${id%.service}.timer" 2>/dev/null || true)
      if [[ -n "$last_trigger" && "$last_trigger" != "n/a" ]]; then
        age=$(format_age "$last_trigger")
        status="${c_dim}idle${c_reset} (last trigger ${age})"
      else
        status="${c_dim}never run${c_reset}"
      fi
    fi

    backups+=("${name} ${status}")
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

  if ((${#backups[@]} > 0)); then
    printf '  %sbackups:%s    %s\n' "$c_dim" "$c_reset" "$(join_by ', ' "${backups[@]}")"
  fi
fi

printf '\n'
