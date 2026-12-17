#!/bin/bash
# Tests build/ruvo-os.ova the way a user gets it: imports a copy, boots it headless and checks that Ruvo's sign-in
# page answers through VirtualBox's port forward. The copy is deleted afterwards (TEST_KEEP=1 keeps it).
#   TEST_PORT=4790   the port on this PC for the test copy (4777 may be taken by a Ruvo running on this PC)
set -euo pipefail
cd "$(dirname "$0")"

VM=ruvo-os-test
VM_DESC="Ruvo OS test copy, made and deleted by test.sh"
PORT="${TEST_PORT:-4790}"
OUT=build
TIMEOUT_MIN=15

die() { printf 'test.sh: %s\n' "$*" >&2; exit 1; }
VBOX="${VBOXMANAGE:-}"
if [ -z "$VBOX" ]; then
  if command -v VBoxManage >/dev/null 2>&1; then VBOX=VBoxManage
  elif [ -x "/mnt/c/Program Files/Oracle/VirtualBox/VBoxManage.exe" ]; then VBOX="/mnt/c/Program Files/Oracle/VirtualBox/VBoxManage.exe"
  else die "VirtualBox's VBoxManage wasn't found; set VBOXMANAGE"; fi
fi
hostfile() { if [[ "$VBOX" == *.exe ]]; then printf '%s\\%s' "$(wslpath -w "$OUT")" "$1"; else printf '%s/%s' "$(realpath "$OUT")" "$1"; fi; }
vbox() { "$VBOX" "$@"; }
# Under WSL, localhost reaches Windows only with mirrored networking; curl.exe always runs on Windows itself.
CURL=curl; DEVNULL=/dev/null
if [[ "$VBOX" == *.exe ]] && command -v curl.exe >/dev/null 2>&1; then CURL=curl.exe; DEVNULL=NUL; fi

OVA="${RUVO_OVA:-ruvo-os.ova}"
[ -f "$OUT/$OVA" ] || die "no $OUT/$OVA; run ./build.sh first"

remove_vm() {
  if vbox showvminfo "$VM" --machinereadable >/dev/null 2>&1; then
    vbox showvminfo "$VM" --machinereadable | grep -qF "description=\"$VM_DESC\"" || die "a VM named $VM exists that test.sh didn't make"
    vbox controlvm "$VM" poweroff >/dev/null 2>&1 || true
    sleep 3
    vbox unregistervm "$VM" --delete
  fi
}
remove_vm
rm -rf "$OUT/test-vm"

echo "== Importing"
vbox import "$(hostfile "$OVA")" --vsys 0 --vmname "$VM" --basefolder "$(hostfile test-vm)" >/dev/null
vbox modifyvm "$VM" --description "$VM_DESC" --natpf1 delete ruvo --natpf1 "ruvo,tcp,127.0.0.1,$PORT,,4777"
[ -n "${TEST_KEEP:-}" ] || trap 'remove_vm' EXIT

echo "== Booting; waiting for Ruvo on localhost:$PORT (up to $TIMEOUT_MIN minutes)"
vbox startvm "$VM" --type headless >/dev/null
start=$(date +%s)
# Ruvo accepts requests addressed to localhost:4777 (the appliance's own forward), so say that is the host.
until page=$("$CURL" -fsS --max-time 5 -H "Host: localhost:4777" "http://127.0.0.1:$PORT/login" 2>/dev/null) && [ -n "$page" ]; do
  [ $(( $(date +%s) - start )) -lt $((TIMEOUT_MIN * 60)) ] || die "Ruvo didn't answer within $TIMEOUT_MIN minutes"
  sleep 10
done
echo "Ruvo answered after $(( $(date +%s) - start )) seconds."
grep -qi "sign in" <<<"$page" || die "the page doesn't look like Ruvo's sign-in page"
# A browser opening the address is sent to the sign-in page.
home=$("$CURL" -sS --max-time 5 -o "$DEVNULL" -w '%{http_code} %{redirect_url}' -H "Host: localhost:4777" -H "Accept: text/html" "http://127.0.0.1:$PORT/" || true)
[[ "$home" == "302 "*"/login" ]] || die "opening / gave '$home'; expected a redirect to /login"
api=$("$CURL" -sS --max-time 5 -o "$DEVNULL" -w '%{http_code}' -H "Host: localhost:4777" "http://127.0.0.1:$PORT/api/agents" || true)
[ "$api" = 401 ] || die "the API answered $api without signing in; expected 401"
echo "PASS: the sign-in page loads and the API needs a password."
