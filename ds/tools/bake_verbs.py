"""Writes nitrofs/verbs.tsv: the verbs of the verb grill, each with six forms, the rule behind each and wrong forms to choose from.
Add a verb to LIST and run this again. The iPhone app's tests compare the forms with its own rules (VerbGrillTests.swift)."""
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# family: ko, subject (I or it, with + for an adjective), present, past, and the infinitive if it isn't the present.
# The first of each irregular family is the example on its tray. No English whose past looks like its present, such as "cut".
LIST = {
    'reg': '''받다 I get it|got it; 닫다 I close it|closed it; 믿다 I believe it|believed it; 얻다 I obtain it|obtained it; 쏟다 I spill it|spilled it
        입다 I wear it|wore it; 잡다 I catch it|caught it; 뽑다 I pull it out|pulled it out; 씹다 I chew it|chewed it; 접다 I fold it|folded it; 좁다 it+ narrow
        웃다 I laugh|laughed; 씻다 I wash it|washed it; 벗다 I take it off|took it off
        좋다 it+ good; 넣다 I insert it|inserted it; 놓다 I place it|placed it; 쌓다 I stack it|stacked it
        먹다 I eat it|ate it; 앉다 I sit|sat; 찾다 I find it|found it; 신다 I wear shoes|wore shoes; 남다 I stay behind|stayed behind; 참다 I endure it|endured it
        넘다 I go over it|went over it; 찍다 I take photos|took photos; 깎다 I peel it|peeled it; 볶다 I stir-fry it|stir-fried it; 묶다 I tie it|tied it
        작다 it+ small; 짧다 it+ short; 높다 it+ high; 낮다 it+ low; 맑다 it+ clear; 얇다 it+ thin''',
    'vow': '''가다 I go|went; 오다 I come|came; 보다 I see it|saw it; 마시다 I drink it|drank it; 배우다 I learn it|learned it; 주다 I give it|gave it
        기다리다 I wait|waited; 가르치다 I teach|taught; 하다 I do it|did it; 공부하다 I study|studied; 일하다 I work|worked; 되다 I become one|became one
        쉬다 I rest|rested; 자다 I sleep|slept; 만나다 I meet them|met them; 서다 I stand|stood; 보내다 I send it|sent it; 싸우다 I fight|fought
        외우다 I memorize it|memorized it; 비싸다 it+ expensive''',
    'd': '''걷다 I walk|walked; 듣다 I listen|listened; 싣다 I load it|loaded it; 깨닫다 I realize it|realized it; 묻다 I ask|asked; 붇다 it gets soggy|got soggy|get soggy''',
    'b': '''굽다 I grill it|grilled it; 돕다 I help|helped; 줍다 I pick it up|picked it up; 눕다 I lie down|lay down; 춥다 it+ cold out; 덥다 it+ hot out; 맵다 it+ spicy
        쉽다 it+ easy; 어렵다 it+ difficult; 무겁다 it+ heavy; 가볍다 it+ light; 가깝다 it+ close; 고맙다 I+ thankful; 무섭다 it+ scary; 귀엽다 it+ cute
        아름답다 it+ beautiful; 뜨겁다 it+ hot to touch''',
    's': '''붓다 I pour it|poured it; 짓다 I build it|built it; 낫다 I get better|got better; 젓다 I stir it|stirred it; 잇다 I connect it|connected it; 긋다 I draw a line|drew a line''',
    'reu': '''부르다 I call them|called them; 모르다 I don’t know|didn’t know|not know; 고르다 I choose it|chose it; 빠르다 it+ fast; 다르다 it+ different; 자르다 I slice it|sliced it
        흐르다 it flows|flowed|flow; 기르다 I raise it|raised it; 오르다 I go up|went up; 마르다 it dries|dried|dry; 서두르다 I hurry|hurried; 바르다 I apply it|applied it''',
    'eu': '''쓰다 I write it|wrote it; 끄다 I turn it off|turned it off; 크다 it+ big; 바쁘다 I+ busy; 예쁘다 it+ pretty; 아프다 I+ sick; 배고프다 I+ hungry; 슬프다 I+ sad
        따르다 I follow it|followed it; 들르다 I stop by|stopped by''',
    'l': '''만들다 I make it|made it; 살다 I live|lived; 알다 I know|knew; 놀다 I hang out|hung out; 팔다 I sell it|sold it; 열다 I open it|opened it; 울다 I cry|cried
        길다 it+ long; 달다 it+ sweet; 멀다 it+ far''',
    'h': '''빨갛다 it+ red; 그렇다 it+ like that; 까맣다 it+ black; 노랗다 it+ yellow''',
}

FINALS = ' ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ'
VOWELS = 'ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ'
INITIALS = 'ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ'
BRIGHT = 'ㅏㅑㅗ'


def apart(c): n = ord(c) - 0xAC00; return INITIALS[n // 588], VOWELS[n % 588 // 28], FINALS[n % 28]
def block(i, v, f=' '): return chr(0xAC00 + INITIALS.index(i) * 588 + VOWELS.index(v) * 28 + FINALS.index(f))
def final(text, f): i, v, _ = apart(text[-1]); return text[:-1] + block(i, v, f)
def vowel(text, v): i, _, f = apart(text[-1]); return text[:-1] + block(i, v, f)


def is_bright(stem, kind):
    v = apart(stem[-1])[1]
    if v == 'ㅡ' and kind in ('reu', 'eu'): return len(stem) > 1 and apart(stem[-2])[1] in BRIGHT
    return v in BRIGHT


def joined(stem, kind, bright=None):
    """The stem with 아 or 어. Another kind or brightness than its own gives a mistake."""
    if bright is None: bright = is_bright(stem, kind)
    a, v, open_ = '아' if bright else '어', 'ㅏ' if bright else 'ㅓ', apart(stem[-1])[2] == ' '
    if kind == 'd': return final(stem, 'ㄹ') + a
    if kind == 'b': return final(stem, ' ') + ('와' if stem == '돕' else '워')
    if kind == 'bo': return final(stem, ' ') + ('워' if stem == '돕' else '와')
    if kind == 's': return final(stem, ' ') + a
    if kind == 'h': return vowel(final(stem, ' '), 'ㅐ')
    if kind == 'reu': return final(stem[:-1], 'ㄹ') + block('ㄹ', v)
    if kind == 'eu': return vowel(stem, v)
    if kind == 'vow':
        if stem.endswith('하'): return stem[:-1] + '해'
        own = apart(stem[-1])[1]
        if own in 'ㅏㅓㅐ' and bright == (own == 'ㅏ'): return stem
        if own in 'ㅗㅜㅣㅚ' and bright == (own == 'ㅗ'): return vowel(stem, {'ㅗ': 'ㅘ', 'ㅜ': 'ㅝ', 'ㅣ': 'ㅕ', 'ㅚ': 'ㅙ'}[own])
    return stem + a


def soft(stem, kind):
    """The stem before 으."""
    return {'d': lambda: final(stem, 'ㄹ'), 'b': lambda: final(stem, ' ') + '우', 'bo': lambda: final(stem, ' ') + '오', 's': lambda: final(stem, ' '), 'h': lambda: final(stem, ' ')}.get(kind, lambda: stem)()


def make(stem, kind, ending, adjective, bright=None, eu=None):
    closed = apart(stem[-1])[2] != ' '
    if ending == 0: return joined(stem, kind, bright) + '요'
    if ending == 1: return final(joined(stem, kind, bright), 'ㅆ') + '어요'
    if ending == 4: return stem + '고'
    if eu is None: eu = closed and kind in ('reg', 'd', 's')
    s = soft(stem, kind)
    if ending == 2: return s + ('으' if eu else '') + '면'
    if ending == 3: return (s + '을' if eu else final(s, 'ㄹ')) + ' 거예요'
    if adjective: return s + '은데' if eu else final(s, 'ㄴ') + '데'
    return (final(stem, ' ') if kind == 'l' else stem) + '는데'


GROUP = {'ㄷ': 'd', 'ㅂ': 'b', 'ㅅ': 's', 'ㅎ': 'h', 'ㄹ': 'l'}


def group_of(stem):
    """Which changes are offered. Look-alikes share them, whether they change or not."""
    _, v, f = apart(stem[-1])
    return GROUP.get(f, '-') if f != ' ' else 'reu' if stem[-1] == '르' else 'eu' if v == 'ㅡ' else '-'


def change(stem, kind, ending, adjective):
    """The place among the changes in grill.c: 0 is no change, -1 that it isn't asked."""
    group, before_vowel = group_of(stem), ending < 4 or adjective and ending == 5
    if group == '-': return -1
    if group == 'l': return -1 if ending == 3 else 1 if ending == 5 else 0  # 만들 거예요 can be seen either way
    if kind == 'reg': return 0
    if group == 'b': return 0 if not before_vowel else 2 if stem == '돕' and ending < 2 else 1
    if group == 'h': return 0 if not before_vowel else 2 if ending < 2 else 1
    if group in ('reu', 'eu'): return 0 if ending > 1 else 1 if kind == 'reu' or group == 'eu' else 2
    return 1 if before_vowel else 0


def changed(stem, kind, ending, c):
    if c <= 0: return stem
    if kind == 'b': return final(stem, ' ') + ('오' if c == 2 else '우')
    if kind == 'h': return joined(stem, 'h') if c == 2 else final(stem, ' ')
    if kind == 'reu': return final(stem[:-1], 'ㄹ') + 'ㄹ'
    if kind == 'eu': return stem[:-1] + apart(stem[-1])[0]
    return final(stem, 'ㄹ' if kind == 'd' else ' ')


def rule(stem, kind, ending, adjective):
    past_vowel = 'After ㅏ or ㅗ, it’s 아' if is_bright(stem, kind) else 'After any vowel but ㅏ or ㅗ, it’s 어'
    if ending == 4: return {'d': 'ㄷ stays before a consonant', 'b': 'ㅂ stays before a consonant', 's': 'ㅅ stays before a consonant', 'h': 'ㅎ stays before 고'}.get(kind, '고 goes straight onto the stem')
    if ending == 5 and not adjective:
        return 'ㄹ drops out before ㄴ' if kind == 'l' else {'d': 'ㄷ stays before a consonant', 'b': 'ㅂ stays before a consonant', 's': 'ㅅ stays before a consonant'}.get(kind, 'An action takes 는데')
    if kind == 'd': return 'ㄷ turns into ㄹ before a vowel'
    if kind == 'b': return ('ㅂ turns into 오 before 아, only in 돕다 and 곱다' if stem == '돕' and ending < 2 else 'ㅂ turns into 우 before a vowel')
    if kind == 's': return 'ㅅ drops out before a vowel, and nothing merges'
    if kind == 'h': return 'ㅎ drops out, and the vowel becomes ㅐ' if ending < 2 else 'ㅎ drops out, and there’s no 으'
    if ending < 2:
        if kind == 'reu': return 'ㅡ drops out and ㄹ doubles'
        if kind == 'eu': return 'ㅡ drops out. ' + ('A single syllable takes 어' if len(stem) == 1 else 'The vowel before it decides on ' + ('아' if is_bright(stem, kind) else '어'))
        if stem.endswith('하'): return '하 becomes 해'
        own = apart(stem[-1])[1]
        if kind == 'vow': return {'ㅏ': 'ㅏ and 아 merge into ㅏ', 'ㅓ': 'ㅓ and 어 merge into ㅓ', 'ㅐ': 'ㅐ and 어 merge into ㅐ', 'ㅗ': 'ㅗ and 아 make ㅘ', 'ㅜ': 'ㅜ and 어 make ㅝ', 'ㅣ': 'ㅣ and 어 make ㅕ', 'ㅚ': 'ㅚ and 어 make ㅙ', 'ㅟ': 'ㅟ and 어 stay apart'}[own]
        return past_vowel
    if kind == 'l': return 'ㄹ drops out before ㄴ' if ending == 5 else 'After ㄹ, there’s no 으'
    if ending == 5: return 'A description takes 은데 after a consonant' if kind == 'reg' else 'A description takes ㄴ데 after a vowel'
    return 'After a consonant, add 으' if kind == 'reg' else 'After a vowel, there’s no 으'


def mistakes(stem, kind, ending, adjective):
    """Likely ones first. Never a form that's also right, such as 마시어요 or 되어요, the long way of 마셔요 and 돼요."""
    f, last = apart(stem[-1])[2], stem[-1]
    right, out = make(stem, kind, ending, adjective), []
    others = {'d': ['reg'], 'b': ['reg', 'bo'], 's': ['reg'], 'h': ['reg'], 'l': [], 'reu': ['eu'], 'eu': ['reu'] if last == '르' else [], 'vow': []}.get(kind)
    if others is None: others = [GROUP[f]] if f in 'ㄷㅂㅅㅎ' else []  # as if it changed
    if ending < 2:
        tail = (lambda t: t + '요') if ending == 0 else (lambda t: final(t, 'ㅆ') + '어요')
        flip = not is_bright(stem, kind)
        out += [make(stem, k, ending, adjective) for k in others]
        if kind not in ('b', 'h'): out.append(make(stem, kind, ending, adjective, bright=flip) if not stem.endswith('하') else tail(stem + '아'))
        if kind in ('b', 'h', 'd', 's'): out.append(tail(stem + ('어' if is_bright(stem, 'reg') else '아')))
        if kind == 'b': out.append(tail(final(stem, ' ') + '어'))
        if kind == 'h': out += [tail(final(stem, ' ')), tail(final(stem, ' ') + '어')]
        if kind == 's': out.append(tail(joined(final(stem, ' '), 'vow')))
        if kind in ('reu', 'eu'): out += [tail(stem + '어'), tail(stem + '아'), tail(stem)]
        if kind == 'vow':
            own = apart(last)[1]
            out += [tail(vowel(stem, v)) for v in {'ㅣ': 'ㅑㅓ', 'ㅗ': 'ㅝㅏ', 'ㅜ': 'ㅘㅓ', 'ㅏ': 'ㅓ', 'ㅓ': 'ㅏ', 'ㅐ': 'ㅏㅑ', 'ㅚ': 'ㅘ', 'ㅟ': 'ㅕㅝ'}[own]]
            if stem.endswith('하'): out += [tail(stem), tail(stem + '어')]
            elif own in 'ㅏㅓ': out.append(tail(stem + ('아' if own == 'ㅏ' else '어')))
            else: out.append(tail(stem))
        if kind in ('reg', 'l', 'd'): out += [tail(stem + '으'), stem + ('요' if ending == 0 else '었요' if flip else '았요')]
        if ending == 1: out += [final(joined(stem, kind), 'ㅆ') + '서요', stem + '으었어요']
    elif ending == 4:
        out += [soft(stem, k) + '고' for k in [kind] + others] + [stem + '으고', stem + ('아고' if is_bright(stem, 'reg') else '어고')]
        if kind == 'l': out.append(final(stem, ' ') + '고')
        if last == '르': out.append(final(stem[:-1], 'ㄹ') + '르고')
        out.append(stem + '는고')
    else:
        # As if it were regular, or changed, then 으 where there is none and the other way round
        out += [make(stem, k, ending, adjective) for k in others if k not in ('reu', 'eu')]
        rest = {2: '면', 3: ' 거예요', 5: '데'}[ending]
        if ending == 5:
            out += [stem + '는데'] if adjective else [make(stem, kind, 5, True)]
            if kind == 'l': out += [stem + '는데', stem + '은데']
            out.append(stem + '으는데')
        elif ending == 2: out += [stem + '으면' if right != stem + '으면' else stem + '면', soft(stem, kind) + '면']
        else: out += [stem + '을 거예요', soft(stem, kind) + ' 거예요', stem + ' 거예요']
        if last == '르': out.append(final(stem[:-1], 'ㄹ') + {2: '르면', 3: '를 거예요', 5: '른데' if adjective else '르는데'}[ending])
        a = joined(stem, kind)
        out += [a + rest if ending != 5 else a + '는데', stem + {2: '는면', 3: '은 거예요', 5: '은데'}[ending], stem + '어' + (rest if ending != 5 else '는데')]
    also_right = {right}
    if kind == 'vow' and apart(last)[1] in 'ㅣㅗㅜㅐㅚ' and not stem.endswith('하'): also_right.add(tail(stem + ('아' if is_bright(stem, kind) else '어')) if ending < 2 else right)
    also_right |= {make(stem, kind, e, adjective) for e in range(6)}
    return [w for i, w in enumerate(out) if w not in also_right and w not in out[:i]]


def characters():
    data = (ROOT / 'nitrofs/font/19.bin').read_bytes()
    _, count = struct.unpack_from('<HH', data)
    return {chr(struct.unpack_from('<H', data, 4 + i * 12)[0]) for i in range(count)}


def build():
    known, lines, count = characters(), [], 0
    for family, text in LIST.items():
        for entry in text.replace('\n', ';').split(';'):
            if not entry.strip(): continue
            ko, subject, english = entry.strip().split(' ', 2)
            adjective, english = subject.endswith('+'), english.split('|')
            present, past, base = english[0], english[1] if len(english) > 1 else english[0], english[2] if len(english) > 2 else english[0]
            stem = ko[:-1]
            kind = family
            count += 1
            lines.append(['verb', ko, family, group_of(stem), 'a' if adjective else 'v', subject.rstrip('+'), present, past, base])
            for ending in range(6):
                c = change(stem, kind, ending, adjective)
                # A wrong form the font can't write is left out
                wrong = [w for w in mistakes(stem, kind, ending, adjective) if set(w) <= known][:4]
                assert len(wrong) >= 3, (ko, ending, wrong)
                lines.append(['form', make(stem, kind, ending, adjective), str(c), changed(stem, kind, ending, c), rule(stem, kind, ending, adjective)] + wrong)
    for line in lines:
        assert all(set(t) <= known | {' '} for t in line), line
    return '\n'.join('\t'.join(l) for l in [['#grill', '1', str(count)]] + lines + [['#end', str(len(lines))]]) + '\n', count


if __name__ == '__main__':
    text, count = build()
    (ROOT / 'nitrofs/verbs.tsv').write_text(text)
    print(count, 'verbs')
