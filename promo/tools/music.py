# Synthesizes the promo's music bed (31 s, 120 BPM, A minor). Standard library only.
# Usage: python3 music.py out.wav
import math, random, struct, sys, wave
SR, DUR, BPM = 44100, 31.0, 120
BEAT = 60 / BPM
N = int(SR * DUR)
L = [0.0] * N; R = [0.0] * N
random.seed(7)
def note(m): return 440 * 2 ** ((m - 69) / 12)
def add(t0, samples, pan=0.0, gain=1.0):
    i0 = int(t0 * SR); gl = gain * (1 - pan) ** .5 if pan > 0 else gain; gr = gain * (1 + pan) ** .5 if pan < 0 else gain
    for k, v in enumerate(samples):
        i = i0 + k
        if i >= N: break
        L[i] += v * gl; R[i] += v * gr
def env(n, a, d):   # attack/decay in seconds
    na = max(1, int(a * SR))
    return [min(1, k / na) * math.exp(-k / SR / d) for k in range(n)]
def kick():
    n = int(.35 * SR); out = []; ph = 0
    for k in range(n):
        t = k / SR; f = 45 + 110 * math.exp(-t * 28); ph += 2 * math.pi * f / SR
        out.append(math.sin(ph) * math.exp(-t * 9))
    return out
def hat():
    n = int(.06 * SR); prev = 0; out = []
    for k in range(n):
        x = random.uniform(-1, 1); y = x - prev; prev = x
        out.append(y * math.exp(-k / SR * 70) * .5)
    return out
def clap():
    n = int(.18 * SR); out = []
    for k in range(n):
        t = k / SR; e = sum(math.exp(-max(0, t - o) * 60) * (t >= o) for o in (0, .012, .024))
        out.append(random.uniform(-1, 1) * e * .35 * math.exp(-t * 14))
    return out
def tone(f, dur, shape="saw", a=.005, d=.3, cutoff=1.0):
    n = int(dur * SR); e = env(n, a, d); out = []; y = 0; ph = 0
    for k in range(n):
        ph = (ph + f / SR) % 1
        if shape == "saw": x = sum(math.sin(2 * math.pi * ph * h) / h for h in range(1, 7))
        elif shape == "tri": x = 1 - 4 * abs(ph - .5)
        else: x = math.sin(2 * math.pi * ph)
        y += cutoff * (x - y)
        out.append(y * e[k])
    return out
CHORDS = [(57, [57, 60, 64]), (53, [53, 57, 60]), (48, [55, 60, 64]), (55, [55, 59, 62])]   # Am F C G
KICK, HAT, CLAP = kick(), hat(), clap()
DROP, OUTRO = 3.5, 28.0
t = 0.0; bar = 0
while t < DUR:
    root, tri = CHORDS[(bar // 1) % 4] if t >= DROP else CHORDS[0]
    # Pad: whole bar, soft detuned triangles
    for m in tri:
        for det, pan in ((-.06, -.5), (.06, .5)):
            add(t, tone(note(m + 12) * (1 + det / 100 * 4), BEAT * 4.2, "tri", a=.25, d=2.5), pan, .045 if t < OUTRO else .06)
    for b in range(4):
        tb = t + b * BEAT
        if tb >= DUR: break
        if DROP <= tb < OUTRO:
            add(tb, KICK, 0, .8)
            add(tb + BEAT / 2, HAT, .3, .5)
            if b in (1, 3): add(tb, CLAP, -.1, .6)
            for e8 in range(2):   # bass eighths
                add(tb + e8 * BEAT / 2, tone(note(root - 12), BEAT / 2 * .9, "saw", a=.003, d=.18, cutoff=.08), 0, .22)
        if 8.0 <= tb < OUTRO:     # arp sixteenths
            seq = [tri[0], tri[1], tri[2], tri[1] + 12]
            for s16 in range(4):
                m = seq[(b * 4 + s16) % 4] + 12
                add(tb + s16 * BEAT / 4, tone(note(m), .18, "saw", a=.002, d=.07, cutoff=.25), (-.4, .4)[s16 % 2], .05)
    t += BEAT * 4; bar += 1
# Intro riser (noise swell into the drop) and a final hit at the outro
n = int(DROP * SR); prev = 0
for k in range(n):
    x = random.uniform(-1, 1); prev += .05 * (x - prev); g = (k / n) ** 3 * .25
    L[k] += prev * g; R[k] += prev * g
add(OUTRO, KICK, 0, .9)
for m in (45, 57, 60, 64, 69):
    add(OUTRO, tone(note(m), 3.0, "tri", a=.01, d=1.6), 0, .09)
# Master: soft clip, fade in/out, normalize
peak = 0
for i in range(N):
    g = min(1, i / (SR * .05)) * min(1, (N - i) / (SR * 1.2))
    L[i] = math.tanh(L[i] * 1.2) * g; R[i] = math.tanh(R[i] * 1.2) * g
    peak = max(peak, abs(L[i]), abs(R[i]))
sc = .89 / peak
with wave.open(sys.argv[1], "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes(b"".join(struct.pack("<hh", int(L[i] * sc * 32767), int(R[i] * sc * 32767)) for i in range(N)))
