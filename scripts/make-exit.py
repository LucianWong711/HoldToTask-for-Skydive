#!/usr/bin/env python3
"""Generate the short descending exit chime, using only the standard library."""
import math
from pathlib import Path
import struct
import wave

RATE = 48000
NOTES = [(0.0, 783.99, 0.19, .32), (0.125, 523.25, 0.285, .28)]
TARGET = Path(__file__).resolve().parents[1] / "assets" / "exit.wav"


def chime(t):
    v = 0.0
    for start, hz, length, amp in NOTES:
        x = t - start
        if 0 < x < length:
            attack = math.sin(math.pi / 2 * min(x / .009, 1)) ** 2
            release = math.sin(math.pi / 2 * min((length - x) / .090, 1)) ** 2
            phi = math.tau * hz * x
            tone = math.sin(phi) + .115 * math.sin(2 * phi) + .035 * math.sin(3 * phi)
            v += amp * attack * release * math.exp(-x * 9) * tone
    return round(v * 32767)


if __name__ == "__main__":
    samples = [chime(i / RATE) for i in range(round(.42 * RATE))]
    assert samples[0] == samples[-1] == 0 and 7000 < max(map(abs, samples)) < 15500
    TARGET.parent.mkdir(exist_ok=True)
    with wave.open(str(TARGET), "wb") as out:
        out.setparams((1, 2, RATE, len(samples), "NONE", "not compressed"))
        out.writeframes(struct.pack(f"<{len(samples)}h", *samples))
    print("exit.wav  420 ms  G5 → C5")
