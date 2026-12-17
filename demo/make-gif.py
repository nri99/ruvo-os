"""Turns a folder of screenshots into a small GIF for the README (needs Pillow).

    python demo/make-gif.py build/demo/ui docs/demo-ui.gif --speed wait=8
    python demo/make-gif.py build/demo/boot docs/demo-boot.gif --interval 1000 --speed boot=2

Frames come from frames.json ({file, t, phase}, written by record-ui.mjs and record-boot.sh) or, without it, the
PNGs in name order taken --interval ms apart. A phase played faster is labelled ("8x speed") so the GIF never
pretends the model is quicker than it is. Repeated frames are merged and long still stretches are shortened.
"""
import argparse
import json
import os

from PIL import Image, ImageChops, ImageDraw, ImageFont

ap = argparse.ArgumentParser()
ap.add_argument('frames')
ap.add_argument('out')
ap.add_argument('--width', type=int, default=960)
ap.add_argument('--height', type=int, default=0, help='canvas height (default: the first frame\'s)')
ap.add_argument('--interval', type=int, default=1000, help='ms between frames when there is no frames.json')
ap.add_argument('--speed', action='append', default=[], help='phase=factor, e.g. wait=8')
ap.add_argument('--sample', action='append', default=[], help='phase=N keeps every Nth frame of a phase')
ap.add_argument('--append', action='append', default=[], help='another frames folder to play after the first')
ap.add_argument('--max-hold', type=int, default=2500, help='longest a still frame is shown, in ms')
ap.add_argument('--last-hold', type=int, default=4000)
ap.add_argument('--crop', default='', help='left,top,right,bottom in source pixels')
a = ap.parse_args()

speed = {k: float(v) for k, v in (s.split('=') for s in a.speed)}
sample = {k: int(v) for k, v in (s.split('=') for s in a.sample)}
def load(folder, offset):
    manifest = os.path.join(folder, 'frames.json')
    if os.path.exists(manifest):
        fr = json.load(open(manifest))
    else:
        files = sorted(f for f in os.listdir(folder) if f.endswith('.png'))
        fr = [{'file': f, 't': i * a.interval, 'phase': ''} for i, f in enumerate(files)]
    return [{**f, 'file': os.path.join(folder, f['file']), 't': f['t'] + offset} for f in fr]


frames = []
for folder in [a.frames] + a.append:
    part = load(folder, (frames[-1]['t'] + 1000) if frames else 0)
    if frames:
        # A continued recording signs in again first: only its new part is played.
        part = [f for f in part if f.get('phase') not in ('login', 'ready')]
    if frames and part:
        shift = frames[-1]['t'] + 1000 - part[0]['t']
        part = [{**f, 't': f['t'] + shift} for f in part]
    frames += part
if not frames:
    raise SystemExit('no frames')
# Thin long phases: every Nth frame, the skipped time added to the frame kept before it.
kept, count = [], {}
for i, f in enumerate(frames):
    p = f.get('phase', '')
    count[p] = count.get(p, 0) + 1
    if p in sample and (count[p] - 1) % sample[p] and i != len(frames) - 1:
        continue
    kept.append(f)
frames = kept

try:
    font = ImageFont.truetype('DejaVuSans-Bold.ttf', 18)
except OSError:
    try:
        font = ImageFont.truetype('arialbd.ttf', 18)
    except OSError:
        font = ImageFont.load_default()

crop = tuple(int(v) for v in a.crop.split(',')) if a.crop else None
out_frames, durations, prev = [], [], None
canvas = (a.width, a.height) if a.height else None
for i, f in enumerate(frames):
    shown = (frames[i + 1]['t'] - f['t']) if i + 1 < len(frames) else a.last_hold
    factor = speed.get(f.get('phase', ''), 1.0)
    shown = shown / factor
    img = Image.open(f['file']).convert('RGB')
    if crop:
        img = img.crop(crop)
    if img.width != a.width:
        img = img.resize((a.width, round(img.height * a.width / img.width)), Image.LANCZOS)
    # One canvas for every frame (a VM's screen changes size between the BIOS and the console).
    if canvas is None:
        canvas = (a.width, img.height)
    if img.size != canvas:
        framed = Image.new('RGB', canvas, (0, 0, 0))
        framed.paste(img, (0, (canvas[1] - img.height) // 2) if img.height <= canvas[1] else (0, 0))
        img = framed
    if factor > 1:
        label = f'{factor:g}x speed'
        d = ImageDraw.Draw(img)
        w = d.textlength(label, font=font)
        d.rounded_rectangle((img.width - w - 26, 10, img.width - 10, 40), 6, fill=(20, 20, 20))
        d.text((img.width - w - 18, 14), label, fill=(240, 240, 240), font=font)
    if prev is not None and ImageChops.difference(prev, img).getbbox() is None:
        durations[-1] += shown
        continue
    out_frames.append(img)
    durations.append(shown)
    prev = img

durations = [max(40, min(d, a.max_hold)) for d in durations[:-1]] + [a.last_hold]
palette_frames = [f.quantize(colors=128, method=Image.MEDIANCUT, dither=Image.NONE) for f in out_frames]
os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
palette_frames[0].save(a.out, save_all=True, append_images=palette_frames[1:], duration=[round(d) for d in durations],
                       loop=0, optimize=True, disposal=1)
total = sum(durations) / 1000
print(f'{a.out}: {len(out_frames)} frames, {total:.1f} s, {os.path.getsize(a.out) / 1e6:.1f} MB')
