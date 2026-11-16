"""Generates the application icon (assets/icon.svg, icon.png, icon.ico) from code.

Original artwork: a planet with dipole field lines (r = L sin^2(theta)), a small
satellite and a few solar-wind tracers. Pure Python standard library.
  python tools/make-icon.py
"""
import math, pathlib, struct, zlib

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets'

BG = (11, 22, 38)
PLANET_A = (101, 210, 223)   # lit side
PLANET_B = (36, 96, 130)     # shade side
LINE = (233, 185, 120)
SAT = (230, 238, 248)
WIND = (143, 171, 239)

PLANET_R = 0.20          # in icon units (0..1 square centred at 0.5)
CENTER = (0.50, 0.52)
LINES = [(2.0, 0.040), (3.0, 0.036), (4.2, 0.032)]  # (L shell in planet radii, width)
SAT_POS = (0.80, 0.52)
SAT_R = 0.035
TRACERS = [(0.10, 0.34), (0.15, 0.46), (0.11, 0.60), (0.20, 0.72)]


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def sample(u, v):
    """Colour (r,g,b,a) at icon coordinates u,v in 0..1 (axis vertical, wind from the left)."""
    # rounded square mask
    rad = 0.18
    dx = abs(u - 0.5) - (0.5 - rad)
    dy = abs(v - 0.5) - (0.5 - rad)
    if max(dx, 0.0) ** 2 + max(dy, 0.0) ** 2 > rad * rad:
        return (0, 0, 0, 0.0)
    col = mix(BG, (20, 40, 66), max(0.0, 1.0 - math.hypot(u - 0.5, v - 0.45) * 1.6))
    x, y = u - CENTER[0], v - CENTER[1]
    r = math.hypot(x, y)
    # field lines: polar angle measured from the vertical axis
    if r > PLANET_R * 1.02:
        s = math.hypot(x, y)
        sin_t = abs(x) / s
        if sin_t > 1e-3:
            ln_l = math.log(s / PLANET_R) - 2.0 * math.log(sin_t)
            cot = abs(y) / abs(x)
            scale = s / math.sqrt(1.0 + 4.0 * cot * cot)
            for shell, width in LINES:
                delta = abs(ln_l - math.log(shell))
                d = delta * scale
                if delta < 0.35 and d < width * 0.5:
                    a = min(1.0, (width * 0.5 - d) / 0.004) * 0.9
                    col = mix(col, LINE, a)
    # tracers
    for tx, ty in TRACERS:
        d = math.hypot(u - tx, v - ty)
        if d < 0.017:
            col = mix(col, WIND, min(1.0, (0.017 - d) / 0.004))
    # planet
    if r <= PLANET_R:
        t = min(1.0, max(0.0, (x * -0.7 + y * -0.7) / PLANET_R * 0.5 + 0.5))
        planet = mix(PLANET_B, PLANET_A, t)
        col = mix(col, planet, min(1.0, (PLANET_R - r) / 0.004))
    # satellite
    d = math.hypot(u - SAT_POS[0], v - SAT_POS[1])
    if d <= SAT_R:
        col = mix(col, SAT, min(1.0, (SAT_R - d) / 0.004))
    elif d <= SAT_R * 2.2 and d >= SAT_R * 1.9:
        col = mix(col, SAT, 0.55)
    return (col[0], col[1], col[2], 1.0)


def render(size, ss=3):
    px = bytearray()
    for j in range(size):
        px.append(0)  # PNG filter byte
        for i in range(size):
            r = g = b = a = 0.0
            for sj in range(ss):
                for si in range(ss):
                    cr, cg, cb, ca = sample((i + (si + 0.5) / ss) / size, (j + (sj + 0.5) / ss) / size)
                    r += cr * ca; g += cg * ca; b += cb * ca; a += ca
            n = ss * ss
            if a > 0:
                px += bytes((int(r / a + 0.5), int(g / a + 0.5), int(b / a + 0.5), int(255 * a / n + 0.5)))
            else:
                px += b'\x00\x00\x00\x00'
    return bytes(px)


def png(size, raw):
    def chunk(tag, data):
        c = struct.pack('>I', len(data)) + tag + data
        return c + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', size, size, 8, 6, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b'')


def svg():
    def pt(x, y):
        return '%.2f,%.2f' % (x * 512, y * 512)
    parts = ['<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">',
             '<title>Solar Wind Lab</title>',
             '<rect width="512" height="512" rx="92" fill="#%02x%02x%02x"/>' % BG]
    for shell, width in LINES:
        for side in (1, -1):
            pts = []
            n = 90
            for k in range(1, n):
                theta = math.pi * k / n
                rr = shell * PLANET_R * math.sin(theta) ** 2
                if rr < PLANET_R * 1.02:
                    continue
                pts.append(pt(CENTER[0] + side * rr * math.sin(theta), CENTER[1] - rr * math.cos(theta)))
            # a loop is traced for theta in (0, pi); draw only once on each side
            parts.append('<polyline fill="none" stroke="#%02x%02x%02x" stroke-opacity="0.9" stroke-width="%.1f" stroke-linecap="round" points="%s"/>' % (LINE + (width * 512 * 0.8, ' '.join(pts))))
    for tx, ty in TRACERS:
        parts.append('<circle cx="%.1f" cy="%.1f" r="8" fill="#%02x%02x%02x"/>' % ((tx * 512, ty * 512) + WIND))
    parts.append('<defs><linearGradient id="p" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#%02x%02x%02x"/><stop offset="1" stop-color="#%02x%02x%02x"/></linearGradient></defs>' % (PLANET_A + PLANET_B))
    parts.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="url(#p)"/>' % (CENTER[0] * 512, CENTER[1] * 512, PLANET_R * 512))
    parts.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="#%02x%02x%02x"/>' % ((SAT_POS[0] * 512, SAT_POS[1] * 512, SAT_R * 512) + SAT))
    parts.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="none" stroke="#%02x%02x%02x" stroke-opacity="0.55" stroke-width="3"/>' % ((SAT_POS[0] * 512, SAT_POS[1] * 512, SAT_R * 512 * 2.05) + SAT))
    parts.append('</svg>')
    return '\n'.join(parts) + '\n'


def ico(sizes, images):
    head = struct.pack('<HHH', 0, 1, len(sizes))
    entries = b''
    data = b''
    offset = 6 + 16 * len(sizes)
    for s, img in zip(sizes, images):
        entries += struct.pack('<BBBBHHII', 0 if s >= 256 else s, 0 if s >= 256 else s, 0, 0, 1, 32, len(img), offset)
        data += img
        offset += len(img)
    return head + entries + data


def main():
    OUT.mkdir(exist_ok=True)
    (OUT / 'icon.svg').write_text(svg(), encoding='utf-8')
    sizes = [16, 24, 32, 48, 64, 128, 256]
    images = []
    for s in sizes:
        images.append(png(s, render(s, 4 if s <= 64 else 3)))
    (OUT / 'icon.png').write_bytes(images[-1])
    (OUT / 'icon.ico').write_bytes(ico(sizes, images))
    print('wrote', OUT / 'icon.svg', OUT / 'icon.png', OUT / 'icon.ico')


if __name__ == '__main__':
    main()
