"""Write the pit-bay roller door sound: a low rumble, slat clicks and a stop clunk.

The WAV is 44.1 kHz mono 16-bit, 1.1 s. It starts on the Begin click, the same
tick bayDoor.lift() runs, so the 0.75 s lift and the clunk at the end match the
door animation. Regenerate with `python tools/make_bay_door_sound.py`.
"""
import math
import random
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'ui/modules/apps/GT3RaceEvents/audio/bay_door.wav'
RATE = 44100
SECONDS = 1.1
SAMPLES = int(RATE * SECONDS)
LIFT = 0.75


def main():
    rng = random.Random(7)
    samples = [0.0] * SAMPLES

    # Brown noise through a one-pole low-pass: the shutter's rolling rumble.
    brown = 0.0
    low = 0.0
    for i in range(SAMPLES):
        t = i / RATE
        if t <= LIFT + 0.05:
            brown = max(-1.0, min(1.0, brown + rng.uniform(-1.0, 1.0) * 0.06))
            low += (brown - low) * 0.015
            env = min(1.0, t / 0.08) * (1.0 if t < LIFT - 0.08 else max(0.0, (LIFT + 0.05 - t) / 0.13))
            samples[i] += low * env * 1.4
            # A slight motor hum under the rattle.
            samples[i] += math.sin(2 * math.pi * 52 * t) * env * 0.08

    # Slat clicks: the 13 slats start moving one after another.
    for index in range(13):
        start = 0.045 + index * 0.047
        for j in range(int(0.045 * RATE)):
            k = int(start * RATE) + j
            if 0 <= k < SAMPLES:
                t = j / RATE
                click = math.sin(2 * math.pi * (1500 + index * 35) * t) * math.exp(-t * 140)
                click += rng.uniform(-1.0, 1.0) * math.exp(-t * 220) * 0.35
                samples[k] += click * 0.16

    # Stop clunk: the bottom bar reaches the header.
    for j in range(int(0.3 * RATE)):
        k = int((LIFT - 0.02) * RATE) + j
        if 0 <= k < SAMPLES:
            t = j / RATE
            thump = math.sin(2 * math.pi * (78 - 20 * t) * t) * math.exp(-t * 26)
            rattle = rng.uniform(-1.0, 1.0) * math.exp(-t * 45) * 0.3
            samples[k] += (thump + rattle) * 0.55

    # Soft tail so the file ends in silence, then normalise.
    fade = int(0.08 * RATE)
    for i in range(max(0, SAMPLES - fade), SAMPLES):
        samples[i] *= (SAMPLES - i) / fade
    peak = max(1e-9, max(abs(v) for v in samples))
    gain = 0.82 / peak
    OUT.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT), 'wb') as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(RATE)
        handle.writeframes(b''.join(struct.pack('<h', int(max(-1.0, min(1.0, v * gain)) * 32767))
                                    for v in samples))
    print(f'wrote {OUT} ({OUT.stat().st_size} bytes)')


if __name__ == '__main__':
    main()
