state_file="$HOME/Library/Application Support/nix-nas/credential-revision"
keychain_item=(-s "$NAS_HOST" -a "$NAS_ACCOUNT" -r "smb ")

if [ "$(/bin/cat "$state_file" 2>/dev/null || true)" = "$CREDENTIAL_REVISION" ] &&
  /usr/bin/security find-internet-password "${keychain_item[@]}" >/dev/null 2>&1; then
  exit 0
fi

while /usr/bin/security delete-internet-password "${keychain_item[@]}" >/dev/null 2>&1; do :; done

age --decrypt -i "$HOME/.config/age/identity.key" "$AGE_PASSWORD_FILE" |
  /usr/bin/expect -N -n "$PASSWORD_PROMPT" /usr/bin/security add-internet-password "${keychain_item[@]}" \
    -T "" \
    -T /System/Library/CoreServices/NetAuthAgent.app \
    -T /System/Library/CoreServices/NetAuthAgent.app/Contents/MacOS/NetAuthSysAgent \
    -T group://NetAuth \
    -T /System/Library/CoreServices/Finder.app \
    -w

/bin/mkdir -p "$(/usr/bin/dirname "$state_file")"
printf '%s\n' "$CREDENTIAL_REVISION" >"$state_file"
