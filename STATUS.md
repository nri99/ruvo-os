# Ruvo OS: status (2026-12-17)

A lightweight Debian 13 image that boots straight into Ruvo, packaged as a VirtualBox `.ova`.
Public at github.com/nri99/ruvo-os (the owner approved it 2026-12-17). The `.ova` itself is not published.

## Done
- `cloud-init/user-data` provisions Debian's official generic cloud image in one boot (passes `cloud-init schema`):
  - Node.js 24.24.0 from nodejs.org, checksum checked
  - Ruvo through its own `install.sh` (RUVO_MODEL, no start), then Chromium's libraries through Playwright
  - Ruvo on 127.0.0.1:4778, with socat forwarding 0.0.0.0:4777 to it (`proxyPorts: [4777, 4779]`)
  - checks during the build: no missing libraries, and the engine answers a prompt with the model on the CPU
  - services `ruvo`, `ruvo-forward` and `ruvo-issue` (the console shows a logo, the address and the first
    password, in a 16x32 Terminus font so it can be read in a VM window)
  - optional preset first password (`RUVO_PASSWORD_FILE`) through a root-only systemd drop-in
  - network matched by interface name, not MAC; SSH off; host keys and machine-id removed; cloud-init off and its
    copy of user-data deleted
- `build.sh` (WSL or Linux with VirtualBox) downloads and checks the image, provisions a throwaway VM, exports
  `build/ruvo-os.ova` (about 3.8 GB with the 4B model).
- `test.sh` imports the `.ova` as a separate VM (host port 4790 by default), boots it and checks that the sign-in
  page loads, `/` redirects a browser to `/login`, and the API needs a password.
- `demo/`: `record-boot.sh` (VM screen from power on), `record-ui.mjs` (Playwright: sign in, give an agent a
  task, approve its command, check the answer), `make-gif.py` (frames to GIF, sped-up parts labelled).
- Verified 2026-12-17: an agent on Qwen3.5 4B in the VM wrote and ran a Python script for the first 10 primes and
  answered correctly (record-ui.mjs PASS). Under Hyper-V the VM has no AVX, so the first step took about 22 minutes.

## Next
- Measure speed with Hyper-V off (VM gets AVX2).
- Publishing the `.ova`: 3.8 GB is over GitHub's 2 GB per-file limit, so it needs splitting or another host.
- Ideas: a QEMU/UTM image for Macs and Linux; an ISO installer for real hardware with GPU drivers.
