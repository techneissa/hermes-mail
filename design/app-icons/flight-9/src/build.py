"""flight-9: back to 06's minimal look. A flat ink envelope, centred and level, 06's orange wing shape
(now an orange gradient) behind each lower corner, and a flat round seal where the flap closes.
python3 build.py [keys]. Writes NN-name.svg, .png (1024) and -32.png next to src/."""
import sys, os, re, math, subprocess, tempfile
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..')
SRC = open(os.path.join(HERE, '..', '..', '06-envelope-flight.svg')).read()
BODY = re.search(r'<clipPath id="clip"><path d="([^"]+)"', SRC).group(1)

INK, CREAM = '#1c1b33', '#f8f4ec'
# 06's wing: root at (0, 0), leading edge arcs up and out, feather notches step back down
WING = 'M0 -8 C60 -118 170 -165 282 -142 L236 -104 L272 -76 L218 -52 L246 -18 L176 -10 L190 42 L100 22 L0 34 Z'
ORANGE = ('#e8452a', '#ff6a3d', '#ff9b62')     # root, middle, tip
SEALS = {
    'orange': ('#ff8a55', '#e8532c', '#b8391a'),  # light, mid, rim line
    'gold': ('#e2b04a', '#b47e1e', '#7a5410'),
    'wine': ('#a8344f', '#7a2340', '#4a0f22'),
}

V = {  # key: (file name, wing rotation (negative = steeper), wing scale, seal colour)
    'a': ('09a-corner-wings', -24, 0.78, 'orange'),
    'b': ('09b-raised', -38, 0.80, 'orange'),
    'c': ('09c-open', -12, 0.70, 'orange'),
    'd': ('09d-gold-seal', -24, 0.78, 'gold'),
    'e': ('09e-wine-seal', -24, 0.78, 'wine'),
    # 09b with a wine seal and wings that differ a little, for a sense of movement
    'f': ('09f-raised-wine-light', -38, 0.80, 'wine', (-42, 0.78, -33, 0.83)),   # a light difference
    'g': ('09g-raised-wine-lift', -38, 0.80, 'wine', (-47, 0.76, -29, 0.80)),    # left wing lifted, right wing reaching out
    'h': ('09h-raised-wine-beat', -38, 0.80, 'wine', (-29, 0.80, -47, 0.76)),    # the other way round
    # 09h refined: right wing turned a little clockwise (leans out to the right), left wing moved a little right
    'i': ('09i-wine-beat-tuned', -38, 0.80, 'wine', (-29, 0.80, -26, 0.76), 14),
    # right-wing angle steps on 09i (left wing fixed); higher number = leans further out to the right
    'r1': ('09i-right-1', -38, 0.80, 'wine', (-29, 0.80, -34, 0.76), 14, 14),
    'r2': ('09i-right-2', -38, 0.80, 'wine', (-29, 0.80, -30, 0.76), 14, 14),
    'r3': ('09i-right-3', -38, 0.80, 'wine', (-29, 0.80, -26, 0.76), 14, 14),
    'r4': ('09i-right-4', -38, 0.80, 'wine', (-29, 0.80, -22, 0.76), 14, 14),
    'r5': ('09i-right-5', -38, 0.80, 'wine', (-29, 0.80, -18, 0.76), 14, 14),
}

EW, EH, ER = 420, 296, 42      # envelope, a little smaller than 06's so the wings have room
APEX = 0.58                    # flap point, as a fraction of the height


def seal(cx, cy, r, pal):
    light, mid, line = pal
    pts = []
    for k in range(90):        # an uneven poured-wax edge
        t = k / 90 * 2 * math.pi
        rr = r * (1 + 0.035 * math.sin(3 * t + 0.7) + 0.025 * math.sin(5 * t + 2.1) + 0.015 * math.sin(8 * t + 4.0))
        pts.append((cx + rr * math.cos(t), cy + rr * math.sin(t)))
    d = 'M' + ' L'.join(f'{x:.1f} {y:.1f}' for x, y in pts) + ' Z'
    return (f'<radialGradient id="sg" cx="{cx - r * 0.3:.1f}" cy="{cy - r * 0.35:.1f}" r="{r * 1.4:.1f}" gradientUnits="userSpaceOnUse">'
            f'<stop offset="0" stop-color="{light}"/><stop offset="1" stop-color="{mid}"/></radialGradient>',
            f'<path d="{d}" fill="url(#sg)"/>'
            f'<circle cx="{cx}" cy="{cy}" r="{r * 0.66:.1f}" fill="none" stroke="{line}" stroke-width="{r * 0.09:.1f}" opacity="0.55"/>')


def art(key, cy):
    name, rot, ws, sk = V[key][:4]
    # optional asymmetry: (left rotation, left scale, right rotation, right scale)
    rl, sl, rr_, sr = V[key][4] if len(V[key]) > 4 else (rot, ws, rot, ws)
    ldx = V[key][5] if len(V[key]) > 5 else 0   # optional nudge of the left wing to the right, in px
    rdx = V[key][6] if len(V[key]) > 6 else 0   # optional nudge of the right wing to the left, in px
    x0, y0 = 512 - EW / 2, cy - EH / 2
    # wing roots sit behind the lower corners, a little inside the envelope
    lx, rx, ry = x0 + 24, x0 + EW - 24, y0 + EH - 38
    grad = (f'<linearGradient id="wg" gradientUnits="userSpaceOnUse" x1="0" y1="20" x2="270" y2="-140">'
            f'<stop offset="0" stop-color="{ORANGE[0]}"/><stop offset="0.5" stop-color="{ORANGE[1]}"/><stop offset="1" stop-color="{ORANGE[2]}"/></linearGradient>')
    wing = f'<path d="{WING}" fill="url(#wg)" stroke="url(#wg)" stroke-width="11" stroke-linejoin="round"/>'
    wings = (f'<g transform="translate({lx + ldx} {ry}) scale(-1 1) rotate({rl}) scale({sl})">{wing}</g>'
             f'<g transform="translate({rx - rdx} {ry}) rotate({rr_}) scale({sr})">{wing}</g>')
    ay = y0 + EH * APEX
    env = (f'<rect x="{x0}" y="{y0}" width="{EW}" height="{EH}" rx="{ER}" fill="{INK}"/>'
           f'<path d="M{x0 + 28} {y0 + 48} L512 {ay:.1f} L{x0 + EW - 28} {y0 + 48}" fill="none" stroke="{CREAM}" '
           f'stroke-width="20" stroke-linecap="round" stroke-linejoin="round"/>')
    sdef, sbody = seal(512, ay, 50, SEALS[sk])
    return grad + sdef, wings + env + sbody


def svg_for(key, cy, body=True):
    defs, a = art(key, cy)
    b = (f'<path d="{BODY}" transform="translate(0 14)" fill="#000" opacity="0.28" filter="url(#sh)"/>'
         f'<path d="{BODY}" fill="url(#bg)"/>') if body else ''
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
<defs>
<linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#f8f4ec"/><stop offset="1" stop-color="#e4dccd"/></linearGradient>
<filter id="sh" x="-20%" y="-20%" width="140%" height="150%"><feGaussianBlur stdDeviation="14"/></filter>
<clipPath id="clip"><path d="{BODY}"/></clipPath>
{defs}
</defs>
{b}
<g clip-path="url(#clip)"><g transform="translate(512 512) scale({GROUP}) translate(-512 -512)">{a}</g></g>
</svg>
'''


def bbox(svg):
    with tempfile.TemporaryDirectory() as t:
        p, q = os.path.join(t, 'a.svg'), os.path.join(t, 'a.png')
        open(p, 'w').write(svg)
        subprocess.run(['inkscape', p, '-o', q, '-w', '512', '-h', '512'], stderr=subprocess.DEVNULL, check=True)
        r = subprocess.run(['magick', q, '-trim', '-format', '%w %h %X %Y', 'info:'], capture_output=True, text=True).stdout.split()
    w, h, x, y = [float(v.lstrip('+')) for v in r]
    return [2 * v for v in (x, y, x + w, y + h)]


TARGET_Y = 512
GROUP = 1.06  # whole-group scale, about 06's presence in the body


def main(keys):
    for key in keys:
        name = V[key][0]
        x0, y0, x1, y1 = bbox(svg_for(key, 512, body=False))
        cy = 512 + TARGET_Y - (y0 + y1) / 2
        base = os.path.join(OUT, name)
        open(base + '.svg', 'w').write(svg_for(key, cy))
        subprocess.run(['inkscape', base + '.svg', '-o', base + '.png', '-w', '1024', '-h', '1024'], stderr=subprocess.DEVNULL, check=True)
        subprocess.run(['magick', base + '.png', '-resize', '32x32', base + '-32.png'], check=True)
        print(name, 'bbox x', round(x0), round(x1), 'y', round(y0), round(y1))





def app_icon(key='r2', out=None):
    """The chosen icon as an Icon Composer layer: full-bleed, opaque, 1024 px. The system draws the
    rounded shape and shadow, so the body's cream gradient fills the square and the art is scaled
    by 1024/824 to keep its place in the body."""
    name = V[key][0]
    x0, y0, x1, y1 = bbox(svg_for(key, 512, body=False))
    cy = 512 + TARGET_Y - (y0 + y1) / 2
    svg = svg_for(key, cy)
    k = 1024 / 824
    svg = re.sub(r'<path d="[^"]+" transform="translate\(0 14\)"[^>]*/>', '', svg)        # body shadow
    svg = re.sub(r'<path d="[^"]+" fill="url\(#bg\)"/>', '<rect width="1024" height="1024" fill="url(#bg)"/>', svg)
    svg = svg.replace('<g clip-path="url(#clip)">', f'<g transform="translate(512 512) scale({k:.5f}) translate(-512 -512)">', 1)
    out = out or os.path.join(OUT, name + '-appicon')
    open(out + '.svg', 'w').write(svg)
    subprocess.run(['inkscape', out + '.svg', '-o', out + '.png', '-w', '1024', '-h', '1024', '--export-background-opacity=1'],
                   stderr=subprocess.DEVNULL, check=True)
    print('app icon layer', out + '.png')


if __name__ == '__main__':
    if sys.argv[1:2] == ['appicon']: app_icon(*sys.argv[2:3])
    else: main(sys.argv[1:] or list(V))
