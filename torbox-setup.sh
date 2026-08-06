#!/usr/bin/env bash
# Creates the 'torbox' rclone remote. Prompts for the API key so it never
# lands in shell history or a transcript.
set -euo pipefail

RCLONE=/home/deanx33/.local/bin/rclone

read -rsp "TorBox API key (input hidden): " TB_KEY
echo

if [ -z "$TB_KEY" ]; then
  echo "No key entered, aborting." >&2
  exit 1
fi

"$RCLONE" config create torbox webdav \
  url=https://webdav.torbox.app \
  vendor=other \
  user=torbox \
  pass="$("$RCLONE" obscure "$TB_KEY")" \
  >/dev/null

unset TB_KEY

echo "Remote created. Testing connection..."
if "$RCLONE" lsd torbox: --timeout 30s; then
  echo
  echo "OK - TorBox WebDAV is reachable."
else
  echo
  echo "FAILED - check the API key, or try email+password auth instead." >&2
  exit 1
fi
