# Mariner: the README feature table's pictures - from a run_e2e.ps1 -Shots run (shots/<tag>/<scene>_<NN>.png).
#   python3 compose.py <run>/shots <out dir>
import sys, os, json
from PIL import Image, ImageDraw
MAP = json.load(open(os.path.join(os.path.dirname(__file__), 'shots_map.json'), encoding='utf-8'))
src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
H = 180
missing = []
for patch, frames in MAP.items():
    ims = []
    for tag, idx in frames:
        scene = tag.split('_', 1)[1]
        for cand in (tag, tag + '_mobile'):
            p = os.path.join(src, cand, '%s_%02d.png' % (scene, idx))
            if os.path.exists(p):
                break
        if not os.path.exists(p):
            missing.append('%s: %s #%d' % (patch, tag, idx))
            continue
        im = Image.open(p).convert('RGB')
        ims.append(im.resize((max(1, round(im.width * H / im.height)), H), Image.LANCZOS))
    if not ims:
        continue
    W = sum(i.width for i in ims) + 4 * (len(ims) - 1)
    S = Image.new('RGB', (W, H), (24, 24, 24))
    x = 0
    for i in ims:
        S.paste(i, (x, 0))
        x += i.width + 4
    S.save(os.path.join(out, patch + '.png'), optimize=True)
print('pictures:', len(os.listdir(out)), 'missing:', len(missing))
for m in missing:
    print('  missing', m)
