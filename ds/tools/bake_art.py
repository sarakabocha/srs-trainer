"""Turns the PNGs in art/ into files the DS can draw. Run after editing any of them: python3 tools/bake_art.py"""
import struct, sys, zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read_png(path):
    data = path.read_bytes()
    assert data[:8] == b'\x89PNG\r\n\x1a\n', f'{path.name} is not a PNG'
    at, packed, palette, clear = 8, b'', b'', b''
    while at < len(data):
        size, kind = struct.unpack('>I4s', data[at:at + 8])
        body = data[at + 8:at + 8 + size]
        if kind == b'IHDR': w, h, depth, color, _, _, laced = struct.unpack('>IIBBBBB', body)
        elif kind == b'PLTE': palette = body
        elif kind == b'tRNS': clear = body
        elif kind == b'IDAT': packed += body
        at += 12 + size
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[color]
    if laced or (depth != 8 and not (color == 3 and depth < 8)): sys.exit(f'{path.name}: save it as a normal 8-bit PNG')
    stride, step = (w * channels * depth + 7) // 8, max(channels * depth // 8, 1)
    raw, last, rows = zlib.decompress(packed), bytearray(stride), []
    for y in range(h):
        kind, row = raw[y * (stride + 1)], bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a, b, c = row[i - step] if i >= step else 0, last[i], last[i - step] if i >= step else 0
            if kind == 1: row[i] = (row[i] + a) & 255
            elif kind == 2: row[i] = (row[i] + b) & 255
            elif kind == 3: row[i] = (row[i] + (a + b) // 2) & 255
            elif kind == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                row[i] = (row[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(row)
        last = row
    pixels = []
    for row in rows:
        for x in range(w):
            if color == 3:
                i = row[x * depth // 8] >> (8 - depth - x * depth % 8) & (1 << depth) - 1
                pixels.append((*palette[i * 3:i * 3 + 3], clear[i] if i < len(clear) else 255))
            else:
                p = row[x * channels:(x + 1) * channels]
                pixels.append({1: lambda: (p[0], p[0], p[0], 255), 2: lambda: (p[0], p[0], p[0], p[1]),
                               3: lambda: (*p, 255), 4: lambda: tuple(p)}[channels]())
    return w, h, pixels


SIZES = {'street': (256, 192), 'worktop': (256, 192), 'counter': (256, 33), 'pot': (112, 80), 'plate': (48, 44), 'big': (128, 96)}

for old in (ROOT / 'nitrofs/art').glob('*.bin'): old.unlink()
total = 0
for path in sorted((ROOT / 'art').glob('*.png')):
    w, h, pixels = read_png(path)
    want = SIZES.get(path.stem.split('-')[0].rstrip('012'), (96, 112))
    if (w, h) != want: sys.exit(f'{path.name} is {w} x {h}, but it has to be {want[0]} x {want[1]}')
    # 5 bits per color; opacity from 0 to 16
    colors = b''.join(struct.pack('<H', 0x8000 | round(b * 31 / 255) << 10 | round(g * 31 / 255) << 5 | round(r * 31 / 255)) for r, g, b, _ in pixels)
    opacity = bytes(round(a * 16 / 255) for *_, a in pixels)
    solid = all(a == 16 for a in opacity)
    out = struct.pack('<HHI', w, h, not solid) + colors + (b'' if solid else opacity)
    (ROOT / f'nitrofs/art/{path.stem}.bin').write_bytes(out)
    total += len(out)
print(f'{len(list((ROOT / "nitrofs/art").glob("*.bin")))} pictures, {total // 1024} KB')
