#!/usr/bin/env python3
"""Generate the ascending task-completion chime using the standard library."""
import math
from pathlib import Path
import struct
import wave

RATE = 48000
# D5 rises to A5, with more space between notes than the descending exit cue.
NOTES = [(0.0, 587.33, 0.220, .30), (0.170, 880.00, 0.320, .31)]
TARGET = Path(__file__).resolve().parents[1] / "assets" / "complete.wav"


def chime(t):
    v = 0.0
    for start, hz, length, amp in NOTES:
        x = t - start
        if 0 < x < length:
            attack = math.sin(math.pi / 2 * min(x / .010, 1)) ** 2
            release = math.sin(math.pi / 2 * min((length - x) / .100, 1)) ** 2
            phi = math.tau * hz * x
            tone = math.sin(phi) + .090 * math.sin(2 * phi) + .020 * math.sin(3 * phi)
            v += amp * attack * release * math.exp(-x * 7.8) * tone
    return round(v * 32767)


if __name__ == "__main__":
    samples = [chime(i / RATE) for i in range(RATE // 2)]
    assert samples[0] == samples[-1] == 0 and 7000 < max(map(abs, samples)) < 15500
    TARGET.parent.mkdir(exist_ok=True)
    with wave.open(str(TARGET), "wb") as out:
        out.setparams((1, 2, RATE, len(samples), "NONE", "not compressed"))
        out.writeframes(struct.pack(f"<{len(samples)}h", *samples))
    print("complete.wav  500 ms  D5 → A5")
