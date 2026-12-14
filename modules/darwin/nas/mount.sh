/usr/bin/nc -z -G 3 "$NAS_HOST" 445 >/dev/null 2>&1 || exit 0
/usr/bin/security find-internet-password -s "$NAS_HOST" -a "$NAS_ACCOUNT" -r "smb " >/dev/null 2>&1 || exit 0

mounts=$(/sbin/mount)
for location in "$@"; do
  /usr/bin/grep -qF "$location on " <<<"$mounts" ||
    /usr/bin/osascript -e 'on run arguments' -e 'mount volume (item 1 of arguments)' -e 'end run' "smb:$location"
done
