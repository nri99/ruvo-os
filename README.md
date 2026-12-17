# Ruvo OS

A small Linux system that boots straight into [Ruvo](https://github.com/nri99/ruvo), the local AI agent app.
It's Debian 13 with no desktop, Node.js and Ruvo with a starter model (Qwen3.5 4B), packaged as a VirtualBox
appliance (`.ova`). Nothing to install on your own PC except VirtualBox, and everything Ruvo does stays inside the VM.

**Status: early.** The image builds and passes its tests (below), and it is not published as a download yet:
build it yourself with one command.

![Ruvo OS booting in VirtualBox: about 25 seconds from power on to Ruvo answering](docs/demo-boot.gif)

![Signing in to Ruvo in the VM, giving an agent a task, approving the code it wants to run, and the answer](docs/demo-agent.gif)

The second recording is sped up where the model is reading (the label says how much; Ruvo's own timer shows the
real time). See [Speed](#speed) for why.

## Use it

1. Install [VirtualBox](https://www.virtualbox.org/) and [build the image](#build-it-yourself).
2. Import `build/ruvo-os.ova` (File > Import Appliance) and start the VM.
3. The VM's window shows the address and your first password. Open **http://localhost:4777** in the browser on
   your own PC and sign in.
4. Change the password in Ruvo, then delete `data/initial-password.txt` so the window stops showing it.

Already running Ruvo on this PC on port 4777? Change the VM's port forward (Settings > Network > Port Forwarding)
to host port 4779 and open http://localhost:4779 instead.

## Speed

The model runs on the VM's CPU: a VirtualBox VM can't use your graphics card. How fast that is depends on whether
VirtualBox can give the VM your CPU's AVX2 instructions, which llama.cpp needs for speed:

- **Hyper-V is on** (WSL2, Docker Desktop, or Windows 11's memory integrity, which is on by default on many PCs):
  VirtualBox runs on top of Hyper-V and the VM gets **no AVX at all**. In the recording above, made that way, the
  model read Ruvo's instructions at 4 tokens a second, so the agent's first step took about 22 minutes. Enough to
  see it work, too slow for real use.
- **Hyper-V is off**: VirtualBox uses the CPU's own virtualization and the VM gets AVX2, which is many times faster.
  (Not measured yet.)

To check, open the VM's log (Machine > Show Log) and search for `AVX2`: `= 1` means the VM has it. For everyday
use with a graphics card, run [Ruvo](https://github.com/nri99/ruvo) directly on your PC instead.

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

On Linux, or in WSL on Windows (with this repo on a Windows drive), with VirtualBox installed:

```bash
sudo apt install curl qemu-utils cloud-image-utils
./build.sh                       # build/ruvo-os.ova
RUVO_MODEL=2b ./build.sh         # another model: 4b (default), 2b, 9b, 35b or none
./test.sh                        # imports a copy, boots it and checks Ruvo answers (then deletes the copy)
```

`build.sh` downloads Debian's cloud image (checking its SHA-512) and boots it once in a throwaway VM with
`cloud-init/user-data`, which installs everything, powers off, and exports the VM. On the PC it was developed on,
the whole build takes about 10 minutes.

The build fails unless:
- every library the engine and Chromium need is present;
- the engine answers a prompt with the bundled model on the CPU.

`test.sh` imports the finished `.ova` as a separate VM and checks:
- the sign-in page loads;
- a browser is sent to sign in;
- the API refuses requests without a password.

For your own builds, `RUVO_PASSWORD_FILE=pw.txt ./build.sh` sets Ruvo's first password instead of a random one.
Nothing else in the image keeps it.

### The recordings

`demo/` holds what made the GIFs above, and it doubles as an end-to-end test:
- `record-boot.sh` films the VM's screen from power on.
- `record-ui.mjs` signs in to Ruvo in the VM with Playwright, gives an agent a task and approves what it asks to
  run. It fails unless the answer is right.
- `make-gif.py` turns the screenshots into GIFs.

Recordings use a build with `RUVO_PASSWORD_FILE` so that no password appears on screen.

## License

MIT. Ruvo, Debian, Node.js and the models keep their own licenses.
