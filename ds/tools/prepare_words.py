"""Turns an export from the web or iPhone app into words.tsv for the DS, and story.tsv beside it if there's a story.

    python3 tools/prepare_words.py ~/Downloads/export.json [where to put words.tsv]
"""
import json, re, sys, unicodedata
from datetime import date, timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def clean(text): return ' '.join(unicodedata.normalize('NFC', str(text or '')).split())
def whole(value, top): return min(max(int(value or 0), 0), top)


def convert(source, today, made=0):
    data = json.loads(re.sub(r',(\s*[}\]])', r'\1', source))  # forgives a trailing comma
    if not isinstance(data, dict): raise ValueError('This is an export of stories, not of words')
    progress = data.get('progress', data)
    if not isinstance(progress.get('words'), dict): raise ValueError('There are no words in this file')
    native, recent = 'weeklyLimit' in data, str(today - timedelta(14))
    rows, skipped = [], 0
    for w in progress['words'].values():
        try:
            ko, en = clean(w['ko']), clean(w['en'])
            if not ko or not en: raise ValueError
            next_, added = w.get('nextReview'), w.get('added') or w.get('nextReview') or '2000-01-01'
            level, hard, introduced = whole(w.get('level'), 7), whole(w.get('hardCount'), 1 << 20), w.get('introduced')
            for day in (next_, added, introduced):
                if day: date.fromisoformat(day)
        except (KeyError, TypeError, ValueError, AttributeError):
            skipped += 1
            continue
        # As in the iPhone app: long overdue words from the web app wait their turn and keep their level
        studied = level > 0 or hard > 0 or (next_ or '') > added
        if not native and not introduced and studied and next_ and next_ >= recent: introduced = added
        rows.append((float(w.get('order') or 0), added, ko, en, clean(w.get('hook')), level, hard, next_, introduced))
    rows.sort(key=lambda r: (r[0], r[1], r[2]))
    # From the iPhone app: the DS takes over its progress, and adds the answers the app hadn't read yet
    read = data.get('dsi') or {}
    stamp = f"\t{int(made)}\t{read.get('lines', 0)}\t{read.get('time', 0)}" if native else ''
    limit = min(max(int(data.get('weeklyLimit', 10)), 1), 12)
    lines = [f"#stall\t1\t{limit}\t0\t{whole(progress.get('sessions'), 1 << 30)}\t{whole(progress.get('streak'), 1 << 30)}\t{progress.get('lastDate') or '-'}\t0{stamp}"]
    for i, (_, added, ko, en, hook, level, hard, next_, introduced) in enumerate(rows, 1):
        lines.append('\t'.join(map(str, (ko, en, hook, level, hard, next_ or '-', added, introduced or '-', i))))
    lines.append(f'#end\t{len(rows)}')
    return '\n'.join(lines) + '\n', rows, skipped


def story(source):
    """The week's scenes and the words already cooked, for story.tsv. None if the export has neither."""
    data = json.loads(re.sub(r',(\s*[}\]])', r'\1', source))
    lines = [f'guessed\t{clean(ko)}' for ko in data.get('guessed') or []]
    for scene in data.get('scenes') or []:
        try:
            part = ['\t'.join(('scene', clean(scene['id']), str(int(bool(scene.get('done')))), clean(scene['title'])))]
            for line in scene['lines']:
                part.append('\t'.join(('line', clean(line['speaker']), clean(line['ko']), clean(line['en']), *map(clean, line['words']))))
        except (KeyError, TypeError, AttributeError): continue
        lines += part
    return '\n'.join(['#story\t1', *lines, f'#end\t{len(lines)}']) + '\n' if lines else None


def drawable():
    table = (ROOT / 'nitrofs/font/36.bin').read_bytes()
    count = int.from_bytes(table[2:4], 'little')
    return {chr(int.from_bytes(table[4 + i * 12:6 + i * 12], 'little')) for i in range(count)}


if __name__ == '__main__':
    if len(sys.argv) not in (2, 3): sys.exit(__doc__)
    export = Path(sys.argv[1]).expanduser()
    source = export.read_text()
    try: text, rows, skipped = convert(source, date.today(), export.stat().st_mtime)
    except ValueError as problem: sys.exit(f'Could not read it: {problem}')
    target = Path(sys.argv[2]).expanduser() if len(sys.argv) == 3 else Path('.')
    if target.is_dir(): target /= 'words.tsv'
    target.write_text(text)
    print(f'{len(rows)} words in {target}' + (f', {skipped} left out because something is missing' if skipped else ''))
    extra = story(source)
    if extra:
        (target.parent / 'story.tsv').write_text(extra)
        print(f"{extra.count(chr(10) + 'scene' + chr(9))} parts of the story in {target.parent / 'story.tsv'}")
    odd = ({c for r in rows for c in r[2] + r[3] + r[4]} | set(extra or '')) - set('\t\n') - drawable()
    if odd: print('The game has no drawing for these, and shows a box:', ' '.join(sorted(odd)))
