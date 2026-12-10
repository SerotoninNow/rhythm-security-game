# run: python3 tools/make_placeholder_audio.py
# makes stand-in audio until real music exists:
#   audio/music/placeholder_beat_120.wav  4 bars of drums + bass at 120 BPM (8 seconds, loops cleanly)
#   audio/sfx/new_mail.wav                a two-note "new mail" chime
#   audio/sfx/count_tick.wav              the click for the 1-2-3 count-in
import math, random, struct, wave

RATE = 22050
random.seed(1)

def save(path, samples):
    with wave.open(path, "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
        f.writeframes(b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s)) * 32000)) for s in samples))

def add(buf, start, sound):
    for i, s in enumerate(sound):
        if start + i < len(buf):
            buf[start + i] += s

def kick():
    n = int(0.18 * RATE); out = []; phase = 0.0
    for i in range(n):
        t = i / RATE
        freq = 45 + 90 * math.exp(-t * 30)
        phase += 2 * math.pi * freq / RATE
        out.append(math.sin(phase) * math.exp(-t * 18) * 0.9)
    return out

def snare():
    n = int(0.14 * RATE)
    return [(random.uniform(-1, 1) * 0.5 + math.sin(2 * math.pi * 190 * i / RATE) * 0.2) * math.exp(-i / RATE * 28) for i in range(n)]

def hat():
    n = int(0.04 * RATE); out = []; prev = 0.0
    for i in range(n):
        x = random.uniform(-1, 1)
        out.append((x - prev) * 0.12 * math.exp(-i / RATE * 90)); prev = x
    return out

def bass(freq, length):
    n = int(length * RATE)
    return [(0.18 if math.sin(2 * math.pi * freq * i / RATE) > 0 else -0.18) * min(1.0, (n - i) / 400) for i in range(n)]

BPM = 120
beat = 60 / BPM
bars = 4
buf = [0.0] * int(bars * 4 * beat * RATE)
roots = [110.0, 87.31, 130.81, 98.0]  # A2 F2 C3 G2
K, S, H = kick(), snare(), hat()
for b in range(bars * 4):
    at = int(b * beat * RATE)
    add(buf, at, K)
    if b % 4 in (1, 3):
        add(buf, at, S)
    for half in (0, 1):
        add(buf, at + int(half * beat / 2 * RATE), H)
        if half == 1 or b % 2 == 0:
            add(buf, at + int(half * beat / 2 * RATE), bass(roots[b // 4], beat / 2 * 0.9))
save("audio/music/placeholder_beat_120.wav", buf)

def chime(freq, length, start, buf):
    for i in range(int(length * RATE)):
        t = i / RATE
        buf[start + i] += (math.sin(2 * math.pi * freq * t) + 0.3 * math.sin(4 * math.pi * freq * t)) * 0.35 * math.exp(-t * 7)
ding = [0.0] * int(0.6 * RATE)
chime(1318.5, 0.3, 0, ding)                  # E6
chime(1046.5, 0.45, int(0.12 * RATE), ding)  # C6
save("audio/sfx/new_mail.wav", ding)

# count-in tick: a short woodblock-like click
tick = [0.0] * int(0.12 * RATE)
for i in range(len(tick)):
    t = i / RATE
    tick[i] = (math.sin(2 * math.pi * 1250 * t) * 0.6 + math.sin(2 * math.pi * 2500 * t) * 0.2) * math.exp(-t * 45)
save("audio/sfx/count_tick.wav", tick)
