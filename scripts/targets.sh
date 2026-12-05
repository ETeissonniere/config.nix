#!/usr/bin/env bash
# Show every deploy target, grouped by host, and whether it runs this checkout.
set -uo pipefail

flake=${1:?Usage: targets.sh flake}
nix=(nix --extra-experimental-features 'nix-command flakes')
local_host=$(if [ "$(uname -s)" = Darwin ]; then scutil --get LocalHostName; else hostname; fi | tr '[:upper:]' '[:lower:]')
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    rgb() { printf '\033[38;2;%sm' "$1"; }
    cyan=$(rgb '0;240;255') pink=$(rgb '255;43;214') green=$(rgb '57;255;20')
    yellow=$(rgb '255;230;0') red=$(rgb '255;49;49') dim=$(rgb '110;110;140')
    bold=$'\033[1m' reset=$'\033[0m'
else
    cyan='' pink='' green='' yellow='' red='' dim='' bold='' reset=''
fi

spin() {
    local frames='⣾⣽⣻⢿⡿⣟⣯⣷' i=0
    [ -t 2 ] || { wait "$1"; return; }
    while kill -0 "$1" 2>/dev/null; do
        printf '\r  %s%s%s %s' "$pink" "${frames:i++%8:1}" "$reset" "$2" >&2
        sleep 0.1
    done
    printf '\r\033[K' >&2
    wait "$1"
}

# One line per target: name, kind, host, address, profile, expected store path.
"${nix[@]}" eval --raw "$flake#targets" --apply '
  targets: builtins.concatStringsSep "" (builtins.attrValues (builtins.mapAttrs (name: t:
    builtins.concatStringsSep "\t" [ name t.kind t.host t.address t.profile t.system.outPath ] + "\n"
  ) targets))' >"$work/targets" 2>"$work/eval-error" &
spin $! "evaluating every target from this checkout…" || {
    cat "$work/eval-error" >&2
    exit 1
}

while IFS=$'\t' read -r name kind host address profile expected; do
    if [ "$kind" = darwin ] && [ "$name" = "$local_host" ]; then
        readlink -f "$profile" >"$work/$name.deployed" 2>/dev/null
        echo $? >"$work/$name.status" &
    else
        { ssh -n -o ConnectTimeout=4 -o BatchMode=yes "$address" readlink -e "$profile" \
            >"$work/$name.deployed" 2>/dev/null; echo $? >"$work/$name.status"; } &
    fi
done <"$work/targets"
while [ -n "$(jobs -rp)" ]; do
    sleep 0.1 &
    spin $! "asking each machine what it runs…"
done
wait

current=0 outdated=0 missing=0 unreachable=0
# Sets $state for a target and counts it.
classify() {
    local code deployed
    code=$(cat "$work/$1.status")
    deployed=$(cat "$work/$1.deployed")
    if [ "$code" = 255 ]; then
        unreachable=$((unreachable + 1)) state="${red}✕ unreachable${reset}"
    elif [ -z "$deployed" ]; then
        missing=$((missing + 1)) state="${dim}○ never deployed${reset}"
    elif [ "$deployed" = "$2" ]; then
        current=$((current + 1)) state="${green}● up to date${reset}"
    else
        outdated=$((outdated + 1)) state="${yellow}▲ outdated${reset}"
    fi
}

row() { # tree branch, name, kind, color, expected store path
    local note=''
    classify "$2" "$5"
    [ "$2" = "$local_host" ] && note=" ${dim}(this machine)${reset}"
    # Pad by characters: the tree branch is three characters but more bytes.
    local width=$((22 - ${#2} - (${#1} > 0 ? 3 : 0)))
    printf '  %s%s%s%*s %s%-8s%s %s%s\n' "$4" "$1$2" "$reset" "$width" '' "$dim" "$3" "$reset" "$state" "$note"
}

revision=$(git -C "$flake" rev-parse --short HEAD 2>/dev/null)
branch=$(git -C "$flake" branch --show-current 2>/dev/null)
[ -n "$(git -C "$flake" status --porcelain 2>/dev/null)" ] && revision="$revision ${yellow}+dirty${reset}"
printf '\n  %s%s▌TARGETS▐%s  %scompared with%s %s%s%s @ %s\n\n' "$bold" "$pink" "$reset" "$dim" "$reset" "$cyan" "$branch" "$reset" "$revision"

sort -t $'\t' -k3,3 -k2,2r -k1,1 "$work/targets" >"$work/sorted"
while IFS=$'\t' read -r name kind host _ _ expected; do
    [ "$kind" = guest ] && continue
    row '' "$name" "$kind" "$bold$cyan" "$expected"
    guests=$(awk -F '\t' -v host="$name" '$2 == "guest" && $3 == host' "$work/sorted")
    count=$(grep -c . <<<"$guests")
    i=0
    while IFS=$'\t' read -r guest _ _ _ _ guest_expected; do
        [ -n "$guest" ] || continue
        i=$((i + 1))
        branch_glyph='├─ '
        [ "$i" = "$count" ] && branch_glyph='└─ '
        row "$branch_glyph" "$guest" guest "$pink" "$guest_expected"
    done <<<"$guests"
done <"$work/sorted"

printf '\n  %s● %d up to date%s   %s▲ %d outdated%s   %s○ %d never deployed%s   %s✕ %d unreachable%s\n\n' \
    "$green" "$current" "$reset" "$yellow" "$outdated" "$reset" "$dim" "$missing" "$reset" "$red" "$unreachable" "$reset"
