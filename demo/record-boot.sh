#!/bin/bash
# Boots an imported Ruvo OS VM and records its screen (one screenshot a second) until Ruvo answers, for
# demo/make-gif.py. Runs in Git Bash on Windows, WSL or Linux.
#   demo/record-boot.sh <vm name> <out dir> <url>     e.g. demo/record-boot.sh ruvo-os-demo build/demo/boot http://localhost:4779
set -euo pipefail
VM="$1"; OUT="$2"; URL="$3"
VBOX="${VBOXMANAGE:-}"
for c in VBoxManage "/c/Program Files/Oracle/VirtualBox/VBoxManage.exe" "/mnt/c/Program Files/Oracle/VirtualBox/VBoxManage.exe"; do
  [ -n "$VBOX" ] && break
  if command -v "$c" >/dev/null 2>&1 || [ -x "$c" ]; then VBOX="$c"; fi
done
[ -n "$VBOX" ] || { echo "VBoxManage not found" >&2; exit 1; }
winpath() { if command -v cygpath >/dev/null 2>&1; then cygpath -w "$1"; elif [[ "$VBOX" == *.exe ]]; then wslpath -w "$1"; else echo "$1"; fi; }

rm -rf "$OUT"; mkdir -p "$OUT"
OUT_HOST="$(winpath "$(cd "$OUT" && pwd)")"
"$VBOX" startvm "$VM" --type headless >/dev/null
start=$(date +%s%3N); i=0; answered=""; json="["
while :; do
  f=$(printf '%05d.png' "$i")
  sep=/; [[ "$OUT_HOST" == *\\* ]] && sep=\\
  if "$VBOX" controlvm "$VM" screenshotpng "$OUT_HOST$sep$f" >/dev/null 2>&1; then
    json="$json$( [ $i -gt 0 ] && echo ,){\"file\":\"$f\",\"t\":$(( $(date +%s%3N) - start )),\"phase\":\"boot\"}"
    i=$((i + 1))
  fi
  if [ -z "$answered" ] && curl -fs --max-time 2 -o /dev/null "$URL/login"; then answered=$(date +%s); fi
  # Keep recording after Ruvo answers (AFTER seconds, default 8) so the console's welcome text is in the GIF.
  if [ -n "$answered" ] && [ $(( $(date +%s) - answered )) -ge "${AFTER:-8}" ]; then break; fi
  [ $(( ($(date +%s%3N) - start) / 1000 )) -lt 300 ] || { echo "Ruvo didn't answer within 5 minutes" >&2; break; }
  sleep 1
done
echo "$json]" > "$OUT/frames.json"
[ -n "$answered" ] || exit 1
echo "$i frames in $OUT; Ruvo answered after $(( answered - start / 1000 )) s"
