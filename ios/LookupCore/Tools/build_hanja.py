"""Make hanja.tsv, blocks.tsv and guesses.tsv from the official Krdict XML download.

Usage: python3 -I build_hanja.py path/to/krdict.zip
Characters and example sentences come from Krdict (National Institute of Korean Language, CC BY-SA 2.0 KR).
The English labels in labels.txt, the English of the sentences in translations.tsv and the choice of words in guesses.txt were written for this app;
a word whose Hanja isn't exactly Krdict's is left out, and so is a sentence that isn't in translations.tsv.
"""
import html, os, re, sys, unicodedata, zipfile
import xml.etree.ElementTree as ET
from multiprocessing import Pool

ZIP = sys.argv[1]
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '../Sources/LookupCore/Resources')
LEVELS = {'초급': 0, '중급': 1}


def is_hanja(c): return '\u4e00' <= c <= '\u9fff'


def feat(e, key):
    for x in e.findall('feat'):
        if x.get('att') == key:
            return unicodedata.normalize('NFC', html.unescape(html.unescape(x.get('val') or ''))).strip()
    return ''


def read(name):
    out = []
    with zipfile.ZipFile(ZIP).open(name) as fh:
        for _, e in ET.iterparse(fh):
            if e.tag != 'LexicalEntry':
                continue
            lemma, english, examples = e.find('Lemma'), [], []
            for s in e.findall('Sense'):
                meaning = next((feat(q, 'lemma') for q in s.findall('Equivalent') if feat(q, 'language') == '영어'), '')
                english += [meaning] if meaning else []
                examples += [(meaning, feat(x, 'example')) for x in s.findall('SenseExample') if feat(x, 'type') == '문장']
            word = feat(lemma, 'writtenForm') if lemma is not None else ''
            if word and '-' not in word and feat(e, 'lexicalUnit') == '단어':
                out.append((word, feat(e, 'origin').replace('▽', ''), LEVELS.get(feat(e, 'vocabularyLevel'), 2), english, examples))
            e.clear()
    return out


def aligned(word, origin):
    """One character for each syllable, or it can't be split into blocks."""
    return len(word) == len(origin) and any(map(is_hanja, origin)) and all(is_hanja(o) or o == w for w, o in zip(word, origin))


def alike(a, b):
    """Whether two meanings share a word, give or take its ending."""
    stems = lambda s: {w[:5] for w in re.findall('[a-z]{3,}', s.lower())} - {'the', 'and', 'for', 'one', 'out'}
    return bool(stems(a) & stems(b))


if __name__ == '__main__':
    with Pool(4) as pool:
        rows = [r for part in pool.map(read, zipfile.ZipFile(ZIP).namelist(), 1) for r in part]
    words, examples = {}, {}
    for word, origin, level, english, sentences in rows:
        for o in origin.split('/') or ['']:
            examples.setdefault((word, o), []).extend(sentences)
        first = next((o for o in origin.split('/') if aligned(word, o)), '')
        entry = words.setdefault(word, {}).setdefault(first, [level, []])
        entry[0] = min(entry[0], level)
        entry[1] += english

    lines = []
    for word, origins in sorted(words.items()):
        if not any(origins):
            continue
        for origin, (level, english) in origins.items():
            # The English only tells words apart that are spelled the same
            lines.append(f"{word}\t{origin}\t{level}\t{'; '.join(dict.fromkeys(english)) if len(origins) > 1 else ''}")
    open(f'{OUT}/hanja.tsv', 'w').write('\n'.join(lines) + '\n')

    labels = dict(l.rstrip('\n').split(' ', 1) for l in open(f'{HERE}/labels.txt'))
    open(f'{OUT}/blocks.tsv', 'w').write(''.join(f'{c}\t{g}\n' for c, g in labels.items()))

    translations = dict(l.rstrip('\n').split('\t') for l in open(f'{HERE}/translations.tsv'))
    kept, dropped = [], []
    for l in open(f'{HERE}/guesses.txt'):
        word, origin, meaning = l.rstrip('\n').split(' ', 2)
        if origin not in words.get(word, {}) or any(c not in labels for c in origin):
            dropped.append(word)
            continue
        # Only from the sense the question asks about, and not as part of a longer word
        fits = sorted((s for m, s in examples[(word, origin)] if alike(m, meaning) and f' {word}' in ' ' + s and 12 <= len(s) <= 34), key=len)
        best = fits[0] if fits and fits[0] in translations else ''
        kept.append(f"{word}\t{origin}\t{meaning}\t{best}\t{translations.get(best, '')}")
    open(f'{OUT}/guesses.tsv', 'w').write('\n'.join(kept) + '\n')
    print(len(lines), 'words;', len(labels), 'blocks;', len(kept), 'guesses,', sum(k.endswith('\t\t') for k in kept), 'without a sentence; left out:', dropped)
