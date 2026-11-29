"""Generates the hold timer's bell sound: python3 make_bell.py <out.wav>
A single bell strike on A5 built from decaying partials; deterministic, so it can be regenerated."""
import math
import struct
import sys
import wave

RATE = 22050
DURATION = 2.4
BASE = 880.0
# (frequency ratio, amplitude, decay time in seconds)
PARTIALS = [(0.5, 0.35, 1.6), (1.0, 1.0, 1.4), (1.2, 0.45, 0.9), (1.5, 0.3, 0.7),
            (2.0, 0.5, 0.6), (2.5, 0.2, 0.4), (3.0, 0.15, 0.3), (4.2, 0.08, 0.2)]


def main(path):
    samples = []
    for i in range(int(RATE * DURATION)):
        t = i / RATE
        attack = min(1.0, t / 0.004)
        samples.append(attack * sum(a * math.exp(-t / d) * math.sin(2 * math.pi * BASE * r * t)
                                    for r, a, d in PARTIALS))
    peak = max(abs(s) for s in samples)
    with wave.open(path, "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(b"".join(struct.pack("<h", int(32767 * 0.85 * s / peak)) for s in samples))


if __name__ == "__main__":
    main(sys.argv[1])
