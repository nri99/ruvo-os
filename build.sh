#!/bin/bash
# Builds Ruvo OS: a VirtualBox appliance (build/ruvo-os.ova) of Debian 13 that boots straight into Ruvo.
#
# Run it on Linux or in WSL on Windows, with VirtualBox installed:  ./build.sh
#   RUVO_MODEL=4b|2b|9b|35b|none   the model inside the image (default 4b: runs on the CPU in 16 GB of RAM)
#   NODE_VERSION=24.24.0           Node.js from nodejs.org (checksum checked)
#   VBOXMANAGE=/path/VBoxManage    if it isn't on PATH (WSL finds the Windows one by itself)
#   RUVO_PASSWORD_FILE=path        for your own builds: Ruvo's first password, read from this file (10+ characters:
#                                  letters, digits, - and _). Without it each copy makes a random one and shows it
#                                  on the VM's screen.
#   RUVO_OVA=ruvo-os.ova           the file name in build/
# Needs: curl, qemu-img and cloud-localds (Debian/Ubuntu: sudo apt install qemu-utils cloud-image-utils).
#
# How: a Debian cloud image boots once in a throwaway VM with a cloud-init seed disk (cloud-init/user-data). That boot
# installs Node and Ruvo, sets Ruvo up to start at boot, cleans the image and powers off. The VM is then exported.
set -euo pipefail
cd "$(dirname "$0")"

MODEL="${RUVO_MODEL:-4b}"
NODE_VERSION="${NODE_VERSION:-24.24.0}"
DISK_MB=16384
RAM_MB=6144
CPUS=4
VM=ruvo-os-build
VM_DESC="Ruvo OS build VM, made and deleted by build.sh"
IMAGE=debian-13-generic-amd64.qcow2
IMAGE_URL="https://cloud.debian.org/images/cloud/trixie/latest"
OUT=build
TIMEOUT_MIN=120

say() { printf '\n== %s\n' "$*"; }
die() { printf 'build.sh: %s\n' "$*" >&2; exit 1; }

case "$MODEL" in 4b|2b|9b|35b|none) ;; *) die "RUVO_MODEL must be 4b, 2b, 9b, 35b or none (got $MODEL)" ;; esac
[[ "$NODE_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "NODE_VERSION must look like 24.24.0"
OVA="${RUVO_OVA:-ruvo-os.ova}"
[[ "$OVA" =~ ^[A-Za-z0-9._-]+\.ova$ ]] || die "RUVO_OVA must be a plain file name ending in .ova"
PASSWORD=""
if [ -n "${RUVO_PASSWORD_FILE:-}" ]; then
  PASSWORD="$(head -n 1 "$RUVO_PASSWORD_FILE" | tr -d '\r\n')" || die "can't read RUVO_PASSWORD_FILE"
  [[ "$PASSWORD" =~ ^[A-Za-z0-9_-]{10,128}$ ]] || die "the password in RUVO_PASSWORD_FILE must be 10+ letters, digits, - or _"
fi

VBOX="${VBOXMANAGE:-}"
if [ -z "$VBOX" ]; then
  if command -v VBoxManage >/dev/null 2>&1; then VBOX=VBoxManage
  elif [ -x "/mnt/c/Program Files/Oracle/VirtualBox/VBoxManage.exe" ]; then VBOX="/mnt/c/Program Files/Oracle/VirtualBox/VBoxManage.exe"
  else die "VirtualBox's VBoxManage wasn't found; install VirtualBox or set VBOXMANAGE"; fi
fi
# The Windows VBoxManage needs Windows paths; under WSL the build folder must be on a Windows drive for that.
# hostfile <name>: the path of build/<name> as VirtualBox sees it (the file needn't exist yet).
hostfile() { if [[ "$VBOX" == *.exe ]]; then printf '%s\\%s' "$(wslpath -w "$OUT")" "$1"; else printf '%s/%s' "$(realpath "$OUT")" "$1"; fi; }
vbox() { "$VBOX" "$@"; }

missing=""
for tool in curl qemu-img cloud-localds sha512sum; do command -v "$tool" >/dev/null 2>&1 || missing="$missing $tool"; done
[ -z "$missing" ] || die "missing:$missing (Debian/Ubuntu: sudo apt install curl qemu-utils cloud-image-utils)"

mkdir -p "$OUT"
OUT_ABS="$(realpath "$OUT")"
if [[ "$VBOX" == *.exe ]] && [[ "$OUT_ABS" != /mnt/* ]]; then die "under WSL, keep ruvo-os on a Windows drive (/mnt/c/...) so VirtualBox can reach build/"; fi

say "Debian 13 cloud image"
curl -fsSL "$IMAGE_URL/SHA512SUMS" -o "$OUT/SHA512SUMS"
grep -q "  $IMAGE\$" "$OUT/SHA512SUMS" || die "$IMAGE isn't listed in SHA512SUMS"
if ! (cd "$OUT" && grep "  $IMAGE\$" SHA512SUMS | sha512sum -c --quiet - >/dev/null 2>&1); then
  if [ -t 2 ]; then progress=--progress-bar; else progress=-sS; fi
  curl -fL $progress "$IMAGE_URL/$IMAGE" -o "$OUT/$IMAGE"
  (cd "$OUT" && grep "  $IMAGE\$" SHA512SUMS | sha512sum -c -) || die "checksum mismatch for $IMAGE"
fi

say "Removing an earlier build VM"
if vbox showvminfo "$VM" --machinereadable >/dev/null 2>&1; then
  vbox showvminfo "$VM" --machinereadable | grep -qF "description=\"$VM_DESC\"" \
    || die "a VirtualBox VM named $VM exists that build.sh didn't make; rename or remove it first"
  vbox controlvm "$VM" poweroff >/dev/null 2>&1 || true
  sleep 2
  vbox unregistervm "$VM" --delete
fi
vbox closemedium disk "$(hostfile ruvo-os.vdi)" >/dev/null 2>&1 || true
vbox closemedium dvd "$(hostfile seed.iso)" >/dev/null 2>&1 || true
rm -rf "$OUT/vm" "$OUT/ruvo-os.vdi" "$OUT/disk.qcow2" "$OUT/seed.iso" "$OUT/serial.log" "$OUT/$OVA"

say "Disk (${DISK_MB} MB) and seed"
cp "$OUT/$IMAGE" "$OUT/disk.qcow2"
qemu-img resize -q "$OUT/disk.qcow2" "${DISK_MB}M"
qemu-img convert -O vdi "$OUT/disk.qcow2" "$OUT/ruvo-os.vdi"
rm "$OUT/disk.qcow2"
sed -e "s/@RUVO_MODEL@/$MODEL/g" -e "s/@NODE_VERSION@/$NODE_VERSION/g" -e "s/@RUVO_PASSWORD@/$PASSWORD/g" cloud-init/user-data > "$OUT/user-data"
# The seed can hold the password: never left behind, whatever happens.
trap 'rm -f "$OUT/user-data" "$OUT/seed.iso"' EXIT
! grep -q '@[A-Z_]*@' "$OUT/user-data" || die "a placeholder is left in user-data"
cloud-localds "$OUT/seed.iso" "$OUT/user-data" cloud-init/meta-data

say "Build VM"
vbox createvm --name "$VM" --ostype Debian_64 --basefolder "$(hostfile vm)" --register >/dev/null
vbox modifyvm "$VM" --description "$VM_DESC" --memory "$RAM_MB" --cpus "$CPUS" --ioapic on --rtcuseutc on \
  --graphicscontroller vmsvga --vram 16 --boot1 disk --boot2 none --boot3 none --boot4 none \
  --nic1 nat --nictype1 virtio --uart1 0x3F8 4 --uartmode1 file "$(hostfile serial.log)"
vbox storagectl "$VM" --name SATA --add sata --controller IntelAhci --portcount 2 --hostiocache on
vbox storageattach "$VM" --storagectl SATA --port 0 --device 0 --type hdd --medium "$(hostfile ruvo-os.vdi)"
vbox storageattach "$VM" --storagectl SATA --port 1 --device 0 --type dvddrive --medium "$(hostfile seed.iso)"

say "Provisioning boot (installs Node and Ruvo, then powers off; up to $TIMEOUT_MIN minutes)"
vbox startvm "$VM" --type headless
start=$(date +%s)
while :; do
  state=$(vbox showvminfo "$VM" --machinereadable | tr -d '\r' | sed -n 's/^VMState="\(.*\)"$/\1/p')
  [ "$state" = poweroff ] && break
  if [ $(( $(date +%s) - start )) -gt $((TIMEOUT_MIN * 60)) ]; then
    vbox controlvm "$VM" poweroff || true
    die "the provisioning boot took over $TIMEOUT_MIN minutes; see $OUT/serial.log"
  fi
  sleep 20
done
# On failure the VM wrote the end of its provisioning log right after the marker.
grep -q RUVO_PROVISION_OK "$OUT/serial.log" || {
  tr -d '\r' < "$OUT/serial.log" | sed -n '/RUVO_PROVISION_FAILED/,/ci-info/p' | head -45 >&2
  die "provisioning failed; see $OUT/serial.log"; }
echo "Provisioned in $(( ($(date +%s) - start) / 60 )) minutes."
tr -d '\r' < "$OUT/serial.log" | grep -E "^v[0-9]|^Installed llama|^Libraries|^Engine answered|^Model|ready" || true

say "Appliance"
# The image has no seed disk, no serial port and forwards the host's localhost:4777 to Ruvo.
vbox storageattach "$VM" --storagectl SATA --port 1 --device 0 --medium none
vbox closemedium dvd "$(hostfile seed.iso)" >/dev/null 2>&1 || true
vbox modifyvm "$VM" --uart1 off --description "Ruvo OS: open http://localhost:4777 in your browser. The first password is shown in this VM's window." \
  --natpf1 "ruvo,tcp,127.0.0.1,4777,,4777"
vbox export "$VM" -o "$(hostfile "$OVA")" --options manifest \
  --vsys 0 --vmname "Ruvo OS" --product "Ruvo OS" --producturl "https://github.com/nri99/ruvo" \
  --description "Debian 13 with Ruvo, a local AI agent app. Open http://localhost:4777 after it starts."
vbox unregistervm "$VM" --delete
rm -f "$OUT/seed.iso" "$OUT/user-data"
ls -lh "$OUT/$OVA"
say "Done: $OUT/$OVA (import it in VirtualBox: File > Import Appliance)"
