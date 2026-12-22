"""Original mono Foley and musical cues. No samples or soundtrack extracts."""
from array import array
from math import exp, sin, pi, tanh
from pathlib import Path
from random import Random
import sys
import wave

RATE = 24000
OUT = Path(__file__).resolve().parents[1] / 'assets/audio/questions'
CUES = {
    "movie_047": "Mechanical projector flutter with an uneven take-up reel",
    "movie_054": "Small wheels rattling on wood, muffled on carpet, then loud again",
    "art_020": "Cassette button, hiss, short vocal tones with a rehearsal gap",
    "trm_023": "Original brass welcome call and a passing train whistle",
    "trs_050": "Overlapping synthetic vowel formants suggesting crowd chatter",
    "kor_014": "Handheld radio squelch, tuning static and a reply beep",
    "kor_020": "Train wheels crossing joints and a fading station chime",
    "ind_005": "Cricket ball on wood followed by a swelling crowd",
    "ani_009": "Microwave motor hum, timer beep and mobile notification",
    "crt_002": "Accelerating scuffing footsteps over a rolling stone rumble",
    "show_060": "Urgent countdown beeps followed by keyboard taps",
    "show_100": "Original syncopated reed solo, no theme melody",
}


def synth(key):
    rnd = Random(key)
    data = [0.] * (RATE * 3)

    def sound(at, duration, freq, volume, *, noise=0., decay=1., reed=0., sweep=0.):
        start = round(at * RATE)
        last = 0.
        for i in range(min(round(duration * RATE), len(data) - start)):
            t = i / RATE
            env = min(1, t / .004, (duration - t) / .018) * exp(-decay * t / duration)
            phase = 2*pi*(freq*t + sweep*t*t/2) + reed*.42*sin(35*t)
            last = .68 * last + .32 * rnd.uniform(-1, 1)
            tone = sin(phase) + reed * (.56*sin(2*phase) + .32*sin(3*phase) + .21*sin(5*phase))
            data[start+i] += env * volume * ((1-noise)*tone + noise*last*2)

    def click(at, f=280, v=.55):
        sound(at, .07, f, v, noise=.45, decay=5)

    if key == 'movie_047':
        sound(.04, 2.8, 95, .12, noise=.4, decay=.15)
        for i in range(64):
            click(.08+i*.043, 570 if i%4 else 220, rnd.uniform(.28,.5))
    elif key == 'movie_054':
        for i in range(85):
            v = .045 if 18 < i < 38 or 56 < i < 71 else .47
            click(.04+i*.033, rnd.randrange(110,215), v)
    elif key == 'art_020':
        click(.05)
        sound(.12, 2.7, 200, .07, noise=1)
        for t,f in [(.25,230),(.49,202),(.64,195),(2.1,255),(2.34,211)]:
            sound(t,.21,f,.28,reed=.8,sweep=-100)
        click(2.74)
    elif key == 'trm_023':
        for i,f in enumerate([330,440,554,660]):
            sound(.05+i*.19,.24,f,.32,reed=.95)
        for f in (380,480):
            sound(.9,1.9,f,.23,reed=.4,sweep=-58)
        for i in range(17):
            click(.85+i*.12,140,.27)
    elif key == 'trs_050':
        for i in range(5):
            for j in range(8):
                sound(.05+rnd.random()*.22+j*.31,.24,rnd.uniform(120,270),.16,
                      reed=.86,noise=.16,sweep=rnd.uniform(-160,160))
    elif key == 'kor_014':
        for t in (.1,1.5):
            sound(t,.82,780,.47,noise=.95)
            sound(t+.76,.14,1020,.23)
            click(t+.92)
    elif key == 'kor_020':
        for i in range(8):
            click(.05+i*.35,113)
            click(.14+i*.35,165,.34)
        for i,f in enumerate([660,494,330]):
            sound(.15+i*.29,.89,f,.22,decay=3)
    elif key == 'ind_005':
        click(.13,103)
        click(.52,540,.95)
        sound(.52,.18,330,.54,decay=5)
        sound(.69,2.18,400,.26,noise=1)
        for i in range(45):
            sound(.74+rnd.random()*.55,1.45,rnd.uniform(300,750),.034,sweep=rnd.randrange(-120,90))
    elif key == 'ani_009':
        sound(.05,1.5,120,.34,noise=.16,reed=.3,decay=0)
        for t in [1.6,1.86,2.12]:
            sound(t,.14,1220,.25,decay=0)
        sound(2.37,.25,784,.3)
        sound(2.52,.42,1046,.31)
    elif key == 'crt_002':
        sound(.05,2.82,91,.17,noise=.52,decay=.2)
        for i in range(15):
            t=.05+.261*i-.0055*i*i
            click(t,147 if i%2 else 116)
            sound(t+.018,.12,160,.23,noise=.92,decay=3)
    elif key == 'show_060':
        for i in range(4):
            sound(.04+i*.45,.21,880,.32,decay=.15,reed=.2)
        for i in range(9):
            click(1.86+i*.115,480+rnd.randrange(250))
    elif key == 'show_100':
        for t,f,d in [(0,294,.33),(.34,349,.16),(.54,440,.42),(1.1,392,.18),
                      (1.32,415,.15),(1.5,523,.24),(1.84,440,.22),(2.1,587,.72)]:
            sound(t,d,f,.4,reed=1,sweep=-21,noise=.04,decay=.4)
    else:
        raise ValueError(key)
    gain = 27000 / max(map(abs,data))
    samples = array('h',(int(30000*tanh(x*gain/30000)) for x in data))
    if sys.byteorder == 'big':
        samples.byteswap()
    with wave.open(str(OUT / f'scene01_{key}.wav'), 'wb') as handle:
        handle.setparams((1,2,RATE,0,'NONE','NONE'))
        handle.writeframes(samples.tobytes())


if __name__ == '__main__':
    OUT.mkdir(exist_ok=True, parents=True)
    for cue in CUES:
        synth(cue)
