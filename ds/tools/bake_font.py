"""Draws the Jua font (SIL Open Font License) into the sizes the game uses. Only needed again to change a size or font.
Needs Google Chrome, which loads the font from Google Fonts."""
import base64, json, re, struct, subprocess, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
SIZES = [36, 26, 19, 15, 13]
HANJA = 19 # the size for the characters in recipes, which Jua doesn't have

# The 2,350 everyday syllables, plus any others among the dictionary's words
syllables = {bytes([a, b]).decode('euc_kr') for a in range(0xb0, 0xc9) for b in range(0xa1, 0xff)}
dictionary = ROOT.parent / 'ios/LookupCore/Sources/LookupCore/Resources/dictionary.tsv'
if dictionary.exists(): syllables |= {c for line in dictionary.read_text().split('\n') for c in line.split('\t')[0] if '가' <= c <= '힣'}
hanja = ''.join(sorted(l.split('\t')[0] for l in (ROOT / 'nitrofs/recipes/blocks.tsv').read_text().split('\n') if l))
text = ''.join(sorted({chr(c) for c in range(33, 127)} | set('“”‘’…–—·é×→~') | {chr(c) for c in range(0x3131, 0x3164)} | syllables))

page = '''<!doctype html><meta charset=utf-8><link rel=stylesheet href="https://fonts.googleapis.com/css2?family=Jua&family=Noto+Sans+KR:wght@700&display=block"><body><script>
(async () => {
const jua = Array.from(TEXT), hanja = Array.from(HANJA), out = {};
await document.fonts.load('36px Jua', jua.join(''));
await document.fonts.load('700 19px "Noto Sans KR"', hanja.join(''));
const c = document.createElement('canvas'), g = c.getContext('2d', { willReadFrequently: true });
for (const px of SIZES) {
  const n = px * 2; c.width = c.height = n; g.fillStyle = '#000';
  const text = px === ONLY ? jua.concat(hanja) : jua;
  out[px] = text.map((ch) => {
    g.font = ch >= '\u3400' && ch < '\ua000' || ch >= '\uf900' && ch < '\ufb00' ? `700 ${px}px "Noto Sans KR"` : `${px}px Jua`;
    g.clearRect(0, 0, n, n); g.fillText(ch, 8, px + 4);
    const d = g.getImageData(0, 0, n, n).data; let l = n, r = -1, t = n, b = -1;
    for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) if (d[(y * n + x) * 4 + 3] > 8) { l = Math.min(l, x); r = Math.max(r, x); t = Math.min(t, y); b = Math.max(b, y); }
    if (r < 0) return [ch.codePointAt(0), g.measureText(ch).width, 0, 0, 0, 0, ''];
    let s = ''; for (let y = t; y <= b; y++) for (let x = l; x <= r; x++) s += Math.round(d[(y * n + x) * 4 + 3] / 17).toString(16);
    return [ch.codePointAt(0), g.measureText(ch).width, l - 8, t - px - 4, r - l + 1, b - t + 1, s];
  });
}
document.body.textContent = '@@' + JSON.stringify({ loaded: document.fonts.check('36px Jua', '과제') && document.fonts.check('700 19px "Noto Sans KR"', '給'), space: SIZES.map((p) => { g.font = `${p}px Jua`; return g.measureText(' ').width; }), out }) + '@@';
})();
</script>'''.replace('TEXT', json.dumps(text)).replace('HANJA', json.dumps(hanja)).replace('ONLY', str(HANJA)).replace('SIZES', json.dumps(SIZES))

with tempfile.TemporaryDirectory() as folder:
    (Path(folder) / 'font.html').write_text(page)
    dom = subprocess.run([CHROME, '--headless', '--disable-gpu', f'--user-data-dir={folder}/profile', '--virtual-time-budget=60000', '--dump-dom', f'file://{folder}/font.html'],
                         capture_output=True, text=True, timeout=110).stdout
found = json.loads(re.search('@@(.*)@@', dom, re.S)[1])
assert found['loaded'], 'The font did not load'
(ROOT / 'nitrofs/font').mkdir(parents=True, exist_ok=True)
for px, space in zip(SIZES, found['space']):
    glyphs, table, bits = found['out'][str(px)], b'', b''
    glyphs.sort(key=lambda g: g[0])
    for code, advance, x, y, w, h, alpha in [[32, space, 0, 0, 0, 0, '']] + glyphs:
        table += struct.pack('<HbbBBBxI', code, x, y, w, h, round(advance), len(bits))
        alpha += '0' * (len(alpha) % 2)
        bits += bytes(int(alpha[i + 1] + alpha[i], 16) for i in range(0, len(alpha), 2))
    (ROOT / f'nitrofs/font/{px}.bin').write_bytes(struct.pack('<HH', px, len(glyphs) + 1) + table + bits)
    print(f'{px} px: {len(glyphs) + 1} characters, {(len(table) + len(bits)) // 1024} KB')
