"""Checks the word converter with an export like the web app's, by the iPhone app's import rules."""
import json, sys
from datetime import date
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'tools'))
from prepare_words import convert, story

web = {'progress': {'words': {
    '생존하다': {'ko': '생존하다', 'en': 'survive', 'level': 3, 'hardCount': 0, 'nextReview': '2026-03-24', 'added': '2026-03-01'},
    '인원만큼': {'ko': '인원만큼', 'en': 'by\theadcount', 'level': 0, 'hardCount': 0, 'nextReview': '2026-03-22', 'added': '2026-03-22'},
    '최근': {'ko': '최근', 'en': 'recent', 'level': 2, 'hardCount': 1, 'nextReview': '2026-12-30', 'added': '2026-12-01'},
    '고장': {'ko': '고장'},
}, 'sessions': 14, 'streak': 3, 'lastDate': '2026-03-21'}}
text, rows, skipped = convert(json.dumps(web), date(2026, 12, 27))
lines = {l.split('\t')[0]: l.split('\t') for l in text.splitlines()}
assert skipped == 1 and len(rows) == 3
assert lines['생존하다'][3] == '3' and lines['생존하다'][7] == '-'  # overdue: waits, keeps its level
assert lines['최근'][7] == '2026-12-01'                             # recent: already started
assert lines['인원만큼'][1] == 'by headcount' and lines['인원만큼'][7] == '-'
assert lines['#stall'][4:7] == ['14', '3', '2026-03-21'] and lines['#end'][1] == '3'

phone = {'progress': {'words': {'급식': {'ko': '급식', 'en': 'school lunch', 'level': 1, 'hardCount': 0, 'nextReview': '2026-05-01', 'added': '2026-04-01'}}}, 'weeklyLimit': 7}
text, *_ = convert(json.dumps(phone), date(2026, 12, 27))
assert text.splitlines()[0].split('\t')[2] == '7' and text.splitlines()[1].split('\t')[7] == '-'
phone['dsi'] = {'lines': 4, 'time': 99}
text, *_ = convert(json.dumps(phone), date(2026, 12, 27), 1234.5)
assert text.splitlines()[0].split('\t')[8:] == ['1234', '4', '99']  # so the DSi takes it over
assert story(json.dumps(phone)) is None
phone['guessed'] = ['학교']
phone['scenes'] = [{'id': 'S', 'title': 'A  title', 'done': '2026-12-27', 'lines': [{'speaker': '영호', 'ko': '**급식**이다', 'en': 'It is', 'words': ['급식']}]}, {'id': 'broken'}]
assert story(json.dumps(phone)) == '#story\t1\nguessed\t학교\nscene\tS\t1\tA title\nline\t영호\t**급식**이다\tIt is\t급식\n#end\t3\n'
print('Word converter passed')
