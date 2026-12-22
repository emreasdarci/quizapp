"""Render original short mono effects and selected non-verbal quiz clues."""
from math import exp, pi, sin, tanh
from pathlib import Path
import wave
from array import array
import sys

RATE = 24000
ROOT = Path(__file__).resolve().parents[1] / 'assets' / 'audio'


def render(path, notes):
    samples = [0.] * int(RATE * (max(t + d for t, _, d, _ in notes) + .01))
    for start, hz, length, gain in notes:
        for i in range(int(RATE * length)):
            t = i / RATE
            phase = 2 * pi * hz * t
            env = min(1., t / .003, (length - t) / .016) * exp(-4 * t / length)
            body = sin(phase) + .28 * sin(2.01 * phase) + .12 * sin(3.8 * phase)
            samples[int(start * RATE) + i] += gain * body * env
    target = ROOT / (path + '.wav')
    target.parent.mkdir(exist_ok=True, parents=True)
    data = array('h', (int(26000 * tanh(v)) for v in samples))
    if sys.byteorder == 'big':
        data.byteswap()
    with wave.open(str(target), 'wb') as out:
        out.setparams((1, 2, RATE, 0, 'NONE', 'NONE'))
        out.writeframes(data.tobytes())


def phrase(name, pitches, step, length, gain=.42):
    render(name, [(i * step, hz, length, gain) for i, hz in enumerate(pitches)])


# D major motif, soft percussive attack and a shorter tail for navigation.
phrase('tap', [587, 370], .009, .042, .21)
phrase('scene', [370, 554, 740], .039, .14, .23)
phrase('tick', [880], 0, .045, .19)
phrase('tock', [659], 0, .052, .21)
phrase('correct', [587, 880], .068, .23, .36)
phrase('combo', [587, 740, 880, 1175], .056, .24, .35)
phrase('wrong', [330, 247], .071, .16, .29)
phrase('win', [440, 587, 740, 880, 1175], .085, .35, .38)
phrase('reward', [740, 880, 1480], .056, .24, .29)
if '--sfx-only' in sys.argv:
    sys.exit(0)

phrase('questions/show_001_q09', [1290] * 3, .31, .58)
phrase('questions/show_001_q21', [138] * 4, .24, .13)
phrase('questions/crt_023_q32', [390, 610, 520, 830, 745, 1080], .12, .15)
phrase('questions/show_012_q10', [98] * 3, .95, .85, .72)
render('questions/tr_005_q21', [(0, f, 2.5, .48) for f in (174, 217, 261)])
render('questions/tr_005_q32', [(t, f, .55, .55) for t in (0, .63) for f in (410, 510)])
