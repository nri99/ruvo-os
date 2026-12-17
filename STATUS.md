# Ruvo OS: status (2026-12-17)

A lightweight Debian 13 image that boots straight into Ruvo, packaged as a VirtualBox `.ova`.
Local git repo only. Not on GitHub yet: ask the owner before creating the repo.

## Done
- `cloud-init/user-data` provisions Debian's official generic cloud image in one boot (passes `cloud-init schema`):
  - Node.js 24.24.0 from nodejs.org, checksum checked
  - Ruvo through its own `install.sh` (RUVO_MODEL, no start), then Chromium's libraries through Playwright
  - Ruvo on 127.0.0.1:4778, with socat forwarding 0.0.0.0:4777 to it (`proxyPorts: [4777, 4779]`)
  - checks during the build: no missing libraries, and the engine answers a prompt with the model on the CPU
  - services `ruvo`, `ruvo-forward` and `ruvo-issue` (the console shows the address and first password)
  - network matched by interface name, not MAC; SSH off; host keys and machine-id removed; cloud-init off
- `build.sh` (WSL or Linux with VirtualBox) downloads and checks the image, provisions a throwaway VM, exports
  `build/ruvo-os.ova` (3.8 GB with the 4B model). Provisioning takes about 4 minutes on the owner's PC.
- `test.sh` imports the `.ova` as a separate VM on host port 4790, boots it and checks that the sign-in page loads,
  `/` redirects a browser to `/login`, and the API needs a password.
- Verified 2026-12-17: the build's engine check answered "Paris" with Qwen3.5 4B on the CPU; test.sh passed (Ruvo
  answered 25 seconds after the imported copy booted).
- README, MIT license.

## Next
- Owner: try it in VirtualBox's window (the first password shows there) and sign in.
- Ask the owner before creating the GitHub repo and publishing the `.ova` (as a release file: 3.8 GB is over
  GitHub's 2 GB per-file limit, so it would need splitting or another host).
- Ideas: a QEMU/UTM image for Macs and Linux; an ISO installer for real hardware with GPU drivers.
