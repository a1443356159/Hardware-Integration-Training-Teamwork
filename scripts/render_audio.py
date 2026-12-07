"""Render the original Starbreak score to the shared game PCM and a WAV preview."""

import base64
from pathlib import Path
import textwrap
import wave

import numpy as np


ROOT = Path(__file__).resolve().parents[1]
RATE = 12_000
BEAT = 0.5
TAU = 2 * np.pi

# Each bar pairs its bass and keyboard voicing with the tune it supports.
# Melody events use eighth notes: slot, MIDI pitch, gate length in slots.
DM = (38, (57, 62, 65))
BB = (34, (58, 62, 65))
GM = (43, (58, 62, 65))
A7 = (45, (55, 61, 64))
F = (41, (57, 60, 65))
C = (36, (55, 60, 64))

HOOK = ((0, 69, 1.7), (2, 77, .80), (3, 76, .82), (4, 74, 2.2))
ANSWER = ((1, 70, .80), (2, 74, 1.6), (5, 72, .78), (6, 70, 1.5))
BARS = [
    (DM, HOOK),
    (BB, ANSWER),
    (GM, ((0, 70, 1.7), (2, 77, .80), (3, 76, .80), (4, 74, 2.2))),
    (A7, ((0, 73, 2.7), (4, 76, 1.7), (7, 73, .78))),
    (DM, HOOK),
    (BB, ANSWER),
    (F,  ((0, 72, 1.6), (2, 77, .8), (3, 79, .8), (4, 81, 2.2))),
    (C,  ((1, 79, .8), (2, 76, 1.7), (5, 74, .8), (6, 72, 1.5))),
    (BB, ((0, 74, 2.4), (3, 77, .8), (4, 82, 2.4))),
    (A7, ((0, 81, 1.6), (2, 79, .8), (3, 76, .8), (4, 73, 2.7))),
    (GM, ((2, 79, .82), (3, 81, .82), (4, 82, 2.5))),
    (BB, ((1, 77, .80), (2, 74, 1.7), (5, 77, .8), (6, 82, 1.5))),
    (DM, ((0, 81, 1.7), (2, 77, .82), (3, 76, .82), (4, 74, 2.2))),
    (A7, ((0, 76, 1.7), (2, 79, .82), (3, 76, .82), (4, 73, 2.9))),
    (DM, ((0, 74, 5.5),)),
]


def clock(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def frequency(note):
    return 440 * 2 ** ((note - 69) / 12)


def envelope(t, attack, release, hold):
    return np.clip(t / attack, 0, 1) * np.clip((hold - t) / release, 0, 1)


def add(track, seconds, values):
    first = round(seconds * RATE)
    count = min(len(values), len(track) - first)
    if count > 0:
        track[first:first + count] += values[:count]


def keys(notes, seconds):
    t = clock(seconds)
    sound = np.zeros(len(t))
    for note in notes:
        phase = TAU * frequency(note) * t
        # A short tine transient makes the strike audible on a small mono speaker.
        sound += np.sin(phase + .72 * np.exp(-t * 19) * np.sin(2 * phase))
        sound += .13 * np.exp(-t * 5) * np.sin(2 * phase)
    return sound / len(notes) * np.exp(-t * 3.3) * envelope(t, .006, .055, seconds)


def melody(note, seconds):
    t = clock(seconds)
    vibrato = .19 * np.clip((t - .12) * 4, 0, 1) * np.sin(TAU * 5 * t)
    phase = TAU * frequency(note) * t + vibrato
    reed = np.sin(phase) + .29 * np.sin(2 * phase) + .13 * np.sin(3 * phase)
    breath = .75 + .25 * np.exp(-t * 8)
    return reed * breath * envelope(t, .012, .060, seconds)


def lead(note, seconds, pluck=False):
    tail = 0.17 if pluck else 0.22
    t = clock(seconds + tail)
    phase = TAU * frequency(note) * t + 0.15 * (1 - np.exp(-t * 5)) * np.sin(TAU * 4.8 * t)
    color = (0.36 if pluck else 0.20) * np.exp(-t * 5)
    core = 0.85 * np.sin(phase + color * np.sin(phase * 2))
    core += 0.12 * np.sin(2 * phase) + 0.05 * np.sin(3 * phase)
    return core * np.exp(-t * (4.8 if pluck else 0.85)) * envelope(t, 0.018, tail, seconds + tail)


def bass(note, seconds):
    t = clock(seconds)
    phase = TAU * frequency(note) * t
    harmonics = np.sin(phase) + 0.24 * np.sin(2 * phase) + 0.14 * np.sin(3 * phase)
    return harmonics * np.exp(-t * 2.4) * envelope(t, 0.011, 0.08, seconds)


def kick():
    t = clock(0.28)
    phase = TAU * (51 * t + 75 * (1 - np.exp(-38 * t)) / 38)
    return np.sin(phase) * np.exp(-t * 18) * envelope(t, 0.004, 0.06, 0.28)


def snare(rng):
    t = clock(0.23)
    noise = np.convolve(rng.normal(size=len(t)), [0.2, 0.6, 0.2], mode="same")
    body = np.sin(TAU * 172 * t) * np.exp(-t * 34)
    clap = np.exp(-t * 20) + 0.27 * np.exp(-np.abs(t - 0.017) * 80)
    return (0.64 * noise * clap + 0.3 * body) * envelope(t, 0.002, 0.04, 0.23)


def hat(rng, duration):
    t = clock(duration)
    noise = rng.normal(size=len(t) + 1)
    bright = np.diff(noise) * 0.55
    return bright * np.exp(-t * 34) * envelope(t, 0.003, 0.035, duration)


def render_score():
    rng = np.random.default_rng(101)
    eighth = BEAT / 2
    size = round(len(BARS) * 8 * eighth * RATE)
    harmony, tune, low, drums = (np.zeros(size) for _ in range(4))

    for bar, ((root, voicing), phrase) in enumerate(BARS):
        start = bar * 8 * eighth
        final = bar == len(BARS) - 1

        def hit(track, slot, signal):
            add(track, start + slot * eighth, signal)

        # Chord and kick share the downbeat. The quieter answer follows the tune.
        hits = [(0, 1.45, .153)]
        if final:
            hits = [(0, 5.5, .16)]
        elif bar in (1, 5, 7, 11):
            hits.append((4, .80, .118))
        elif bar in (3, 9, 13):
            hits.append((6, .72, .108))
        else:
            hits.append((7, .65, .107))
        for slot, length, gain in hits:
            hit(harmony, slot, gain * keys(voicing, length * eighth))

        for slot, note, length in phrase:
            gain = .205 if length >= 1.5 else .17
            hit(tune, slot, gain * melody(note, length * eighth))

        bassline = [(0, root, 1.65), (4, root, 1.25)]
        if 4 <= bar < 14:
            bassline.extend([(3, root + 7, .67), (6, root + 12, .78)])
        if final:
            bassline = [(0, root, 4.8)]
        for slot, pitch, length in bassline:
            tone = bass(pitch, length * eighth)
            # Let the kick transient through while retaining the bass onset.
            if slot in (0, 4):
                tone *= 1 - .43 * np.exp(-clock(length * eighth) * 23)
            hit(low, slot, .19 * tone)

        kicks = (0,) if final else (0, 4, 7) if bar in (6, 8, 11, 12) else (0, 4)
        for slot in kicks:
            hit(drums, slot, (.22 if slot != 7 else .135) * kick())
        if not final:
            for slot in (2, 6):
                hit(drums, slot, (.128 if bar >= 4 else .101) * snare(rng))
            if bar in (7, 13):
                hit(drums, 7.5, .055 * snare(rng))
        hat_slots = (0, 2, 4) if final else range(8) if bar >= 4 else (0, 2, 4, 6)
        for slot in hat_slots:
            hit(drums, slot, (.034 if slot % 2 == 0 else .021) * hat(rng, .09))

    # A quiet early reflection adds space without introducing another rhythmic note.
    room = round(.037 * RATE)
    score = harmony + low + drums + tune
    score[room:] += .066 * tune[:-room]
    score *= envelope(clock(size / RATE), .003, .08, size / RATE)
    score = np.tanh(1.12 * score)
    return score * (.75 / np.max(np.abs(score)))


def render_effects():
    tracks = []
    for samples, notes, gain in (
        (2048, ((45, 0), (52, 0.044), (57, 0.084)), 0.10),
        (3072, ((65, 0), (69, 0.06), (74, 0.116)), 0.10),
        (4096, ((45, 0), (41, 0.062)), 0.16),
        (7168, ((50, 0), (57, 0.10), (53, 0.28), (57, 0.37)), 0.13),
    ):
        effect = np.zeros(samples)
        for note, offset in notes:
            add(effect, offset, gain * lead(note, 0.15, pluck=True))
        effect *= envelope(clock(samples / RATE), 0.015, 0.04, samples / RATE)
        tracks.append(effect)
    return tracks


def quantize(track):
    return np.clip(np.round(128 + track * 127), 0, 255).astype(np.uint8).tobytes()


def export_rom(name, data):
    lines = (data[i:i + 32].hex(" ") for i in range(0, len(data), 32))
    (ROOT / "assets" / name).write_text("\n".join(lines) + "\n", encoding="ascii", newline="\n")


def export_html(music, effects):
    page = ROOT / "星轨突围.html"
    original = page.read_text(encoding="utf-8")
    prefix, rest = original.split("// BEGIN SHARED PCM", 1)
    _, suffix = rest.split("// END SHARED PCM", 1)
    chunks = []
    for name, pcm in (("music", music), ("effects", effects)):
        lines = textwrap.wrap(base64.b64encode(pcm).decode(), 120)
        chunks.append(f'{name}: `\n' + "\n".join(lines) + "\n`")
    generated = ("// BEGIN SHARED PCM\n"
                 "const sharedPcm = {\n" + ",\n".join(chunks) + "\n};\n"
                 "// END SHARED PCM")
    page.write_text(prefix + generated + suffix, encoding="utf-8", newline="\n")


def export_preview(music, elite):
    preview = np.frombuffer(music, dtype=np.uint8).astype(np.int16) - 128
    add(preview, 20, np.frombuffer(elite, dtype=np.uint8).astype(np.int16) - 128)
    output = ROOT / "build" / "星轨突围-新配乐.wav"
    output.parent.mkdir(exist_ok=True)
    with wave.open(str(output), "wb") as wav:
        wav.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        wav.writeframes((preview.clip(-128, 127) * 256).astype("<i2").tobytes())


if __name__ == "__main__":
    music = quantize(render_score())
    effects = [quantize(track) for track in render_effects()]
    export_rom("flight_music.mem", music)
    export_rom("flight_effects.mem", b"".join(effects))
    export_html(music, b"".join(effects))
    export_preview(music, effects[-1])
