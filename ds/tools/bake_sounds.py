"""Makes the sound effects and writes them to nitrofs/sound: 16-bit samples, 22,050 a second, one channel.
Run it again after changing one. With a folder as argument, it also writes them there as .wav files to listen to."""
import array, math, random, sys, wave
from pathlib import Path

ROOT, RATE = Path(__file__).resolve().parent.parent, 22050
TAU = 2 * math.pi


def silence(seconds): return [0.0] * int(seconds * RATE)


def note(out, at, pitch, seconds, loud=1.0, to=None, tones=((1, 1.0), (2, 0.25), (4, 0.2)), attack=0.003):
    """A struck note that rings out. `tones` are the overtones and how loud each is; high ones fade sooner."""
    start, n, phase = int(at * RATE), int(seconds * RATE), 0.0
    for i in range(min(n, len(out) - start)):
        t = i / n
        phase += (pitch + ((to or pitch) - pitch) * t) / RATE
        rise = min(1, i / (attack * RATE))
        out[start + i] += loud * rise * sum(a * math.exp(-5 * t * (1 + k * 0.35)) * math.sin(TAU * phase * k) for k, a in tones)


def noise(out, at, seconds, loud, low, high, shape):
    """Noise between two pitches, roughly."""
    dice, start, slow, slower = random.Random(7), int(at * RATE), 0.0, 0.0
    a, b, n = 1 - math.exp(-TAU * high / RATE), 1 - math.exp(-TAU * low / RATE), int(seconds * RATE)
    for i in range(min(n, len(out) - start)):
        slow += a * (dice.uniform(-1, 1) - slow)
        slower += b * (slow - slower)
        out[start + i] += loud * shape(i / n) * (slow - slower)


def crackle(t, dice=random.Random(3), state=[1.0]):
    if dice.random() < 0.002: state[0] = dice.uniform(1.2, 2.4)
    state[0] += (0.7 - state[0]) * 0.01
    return state[0] * min(1, t * 12) * (1 - t) ** 1.5


BELL = ((1, 1.0), (2.76, 0.45), (5.4, 0.2))
SOFT = ((1, 1.0), (2, 0.5), (3, 0.3))


def tap(): s = silence(0.06); note(s, 0, 950, 0.06, 1, 700); return s, 0.35
def pick(): s = silence(0.08); note(s, 0, 520, 0.08, 1, 880); return s, 0.4
def right(): s = silence(0.42); note(s, 0, 784, 0.25); note(s, 0.09, 1175, 0.33); return s, 0.6
def soso(): s = silence(0.3); note(s, 0, 659, 0.18); note(s, 0.1, 659, 0.2); return s, 0.5
def wrong(): s = silence(0.4); note(s, 0, 392, 0.2, 1, None, SOFT); note(s, 0.13, 294, 0.27, 1, 277, SOFT); return s, 0.5


def stamp():
    s = silence(0.22)
    note(s, 0, 190, 0.2, 1, 80, SOFT, 0.001)
    noise(s, 0, 0.09, 1.6, 200, 2500, lambda t: (1 - t) ** 3)
    return s, 0.85


def sizzle(): s = silence(0.55); noise(s, 0, 0.55, 1, 2500, 8000, crackle); return s, 0.45
def bell(): s = silence(0.8); note(s, 0, 1568, 0.6, 1, None, BELL); note(s, 0.14, 1319, 0.66, 0.9, None, BELL); return s, 0.45
def tick(): s = silence(0.04); note(s, 0, 1500, 0.04, 1, 1300); return s, 0.35


def streak():
    s = silence(0.55)
    for i, p in enumerate((784, 988, 1175, 1568)): note(s, i * 0.06, p, 0.35)
    return s, 0.6


def finish():
    s = silence(1.3)
    for i, p in enumerate((523, 659, 784)): note(s, i * 0.12, p, 0.4)
    for p in (523, 784, 1047, 1319): note(s, 0.4, p, 0.9, 0.7)
    return s, 0.65


# In the order of Sound in game.h
SOUNDS = [tap, pick, right, soso, wrong, stamp, sizzle, bell, tick, streak, finish]

if __name__ == '__main__':
    folder = ROOT / 'nitrofs/sound'
    folder.mkdir(parents=True, exist_ok=True)
    for make in SOUNDS:
        samples, loud = make()
        end = int(0.008 * RATE)
        for i in range(end): samples[-1 - i] *= i / end # no click where it stops
        peak = max(map(abs, samples))
        data = array.array('h', (round(v / peak * loud * 32767) for v in samples))
        data.extend([0] * (-len(data) % 2)) # the DS counts in steps of four bytes
        if sys.byteorder == 'big': data.byteswap()
        (folder / f'{make.__name__}.bin').write_bytes(data.tobytes())
        if len(sys.argv) > 1:
            Path(sys.argv[1]).mkdir(parents=True, exist_ok=True)
            with wave.open(str(Path(sys.argv[1]) / f'{make.__name__}.wav'), 'wb') as w:
                w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE); w.writeframes(data.tobytes())
        print(f'{make.__name__}: {len(data) / RATE:.2f} s, {len(data) * 2 // 1024} KB')
