"""Packs the iPhone app's Hanja lists for "Cook up a word". Needed again when those lists change."""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT.parent / 'ios/LookupCore/Sources/LookupCore/Resources'
SKIP = {'the', 'and', 'for', 'one', 'someone', 'something'}


def rows(name): return [l.split('\t') for l in (SOURCE / f'{name}.tsv').read_text().split('\n') if l]
# As in Hanja.swift: the first five letters of each word that says something
def stems(text): return sorted({w[:5] for w in re.findall(r'[a-z]+', text.lower()) if len(w) > 2 and w not in SKIP})


if __name__ == '__main__':
    labels = dict(rows('blocks'))
    guesses = rows('guesses')
    words = [(ko, hanja, level, ' '.join(stems(english))) for ko, hanja, level, english in rows('hanja')]
    words.sort(key=lambda r: r[0].encode())
    out = ROOT / 'nitrofs/recipes'
    out.mkdir(parents=True, exist_ok=True)
    for name, table in ('words', words), ('blocks', sorted(labels.items(), key=lambda r: r[0].encode())), ('guesses', guesses):
        text = ''.join('\t'.join(r) + '\n' for r in table)
        (out / f'{name}.tsv').write_text(text)
        print(f'{name}: {len(table)} rows, {len(text.encode()) // 1024} KB')
