# Ruvo OS

A small Linux system that boots straight into [Ruvo](https://github.com/nri99/ruvo), the local AI agent app.
It's Debian 13 with no desktop, Node.js and Ruvo with a starter model, packaged as a VirtualBox appliance (`.ova`).
Nothing to install on your own PC except VirtualBox, and everything Ruvo does stays inside the VM.

## Use it

1. Install [VirtualBox](https://www.virtualbox.org/).
2. Import `ruvo-os.ova` (File > Import Appliance) and start the VM.
3. The VM's window shows the address and your first password. Open **http://localhost:4777** in the browser on
   your own PC and sign in.
4. Change the password in Ruvo, then delete `data/initial-password.txt` so the window stops showing it.

Already running Ruvo on this PC on port 4777? Then change the VM's port forward (Settings > Network > Port
Forwarding) to host port 4779 and open http://localhost:4779 instead.

The VM gets 6 GB of RAM and 4 CPUs; change them in VirtualBox's settings if your PC has more or less.
The starter model (Qwen3.5 4B) runs on the CPU, because a VirtualBox VM has no access to your graphics card.
For faster answers, run Ruvo directly on your PC instead (see Ruvo's README).

## What's inside

- Debian 13 ("trixie") from Debian's official cloud image
- Node.js 24 from nodejs.org, checksum checked
- Ruvo, installed by its own installer, with Chromium for the agents' browser and the llama.cpp engine
- Services: `ruvo` (the app), `ruvo-forward` (lets VirtualBox's port forward reach it) and `ruvo-issue` (the
  address and first password on the console)
- No SSH, no shared host keys or machine ID between copies, and no account with a password

Ruvo itself listens only inside the VM; VirtualBox forwards `127.0.0.1:4777` on your PC to it, so other machines
on your network can't reach it.

## Build it yourself

On Linux, or in WSL on Windows (with the repo on a Windows drive), with VirtualBox installed:

```bash
sudo apt install curl qemu-utils cloud-image-utils
./build.sh                       # build/ruvo-os.ova
RUVO_MODEL=2b ./build.sh         # a smaller model (4b, 2b, 9b, 35b or none)
```

`build.sh` downloads Debian's cloud image (checking its SHA-512), boots it once in a throwaway VM with
`cloud-init/user-data`, which installs everything and powers off, then exports the VM. Expect 20 to 60 minutes,
mostly downloads.

## License

MIT. Ruvo, Debian, Node.js and the models keep their own licenses.
