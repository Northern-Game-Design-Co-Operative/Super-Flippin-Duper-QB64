#!/usr/bin/env python3
"""Generate the original WAV Raiders artwork/music; Python standard library only."""
import argparse
import math
from pathlib import Path
import struct
import wave


def write_wave(path, rate, channels, seconds, sample):
    frames = bytearray()
    for i in range(round(rate * seconds)):
        for channel in range(channels):
            value = max(-1.0, min(1.0, sample(i / rate, channel)))
            frames.extend(struct.pack("<h", round(value * 24000)))
    with wave.open(str(path), "wb") as output:
        output.setparams((channels, 2, rate, 0, "NONE", "not compressed"))
        output.writeframes(frames)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New or empty asset directory")
    parser.add_argument("--qa", action="store_true", help="Automatically run bounded QA on device launch")
    args = parser.parse_args()
    if args.output.exists() and any(args.output.iterdir()):
        parser.error("Choose a new or empty asset directory")
    args.output.mkdir(parents=True, exist_ok=True)

    # Original eight-note arpeggio, four seconds long, independently panned parts.
    notes = (220, 277.18263, 329.62756, 440, 329.62756, 277.18263, 246.94165, 164.81378)
    def music(t, channel):
        note = notes[int(t * 2) % len(notes)]
        envelope = min(1, (t % .5) * 80) * min(1, (.5 - t % .5) * 20)
        # Keep the notes, envelope and gain, but give the melody harmonics.
        # The original pure-sine melody was audible on headphones yet missing
        # through the GSG speaker. Weights sum to one: no amplitude boost.
        phase = 2 * math.pi * note * t
        tone = .50 * math.sin(phase) + .30 * math.sin(3 * phase) + .20 * math.sin(5 * phase)
        melody = tone * .30 * envelope
        bass = math.sin(2 * math.pi * 110 * t) * .13
        return melody * (1 if channel == 0 else .65) + bass
    write_wave(args.output / "music.wav", 44100, 2, 4, music)
    write_wave(args.output / "laser.wav", 22050, 1, .16,
               lambda t, c: math.sin(2 * math.pi * (1500 * t - 3300 * t * t)) * .6 * (1 - t / .16))
    write_wave(args.output / "burst.wav", 32000, 1, .35,
               lambda t, c: (math.sin(2 * math.pi * 67 * t) + math.sin(2 * math.pi * 113 * t)) * .35 * (1 - t / .35))
    write_wave(args.output / "shield.wav", 48000, 2, .45,
               lambda t, c: math.sin(2 * math.pi * (330 + 110 * c) * t) * .25 * math.sin(math.pi * t / .45))

    # A 24-bit BMP sprite sheet with magenta transparency: player then invader.
    pixels = bytearray()
    for y in reversed(range(24)):
        for x in range(48):
            local = x % 24
            if x < 24:
                inside = abs(local - 12) <= (y // 2) and 3 <= y <= 20
                rgb = (60, 220, 255) if inside else (255, 0, 255)
                if inside and y > 16 and abs(local - 12) < 4:
                    rgb = (255, 180, 40)
            else:
                inside = 5 <= y <= 18 and abs(local - 12) <= 9 - abs(y - 12) // 2
                rgb = (255, 85, 120) if inside else (255, 0, 255)
                if inside and y in (10, 11) and local in (8, 9, 15, 16):
                    rgb = (20, 15, 40)
            pixels.extend(reversed(rgb))
    header = b"BM" + struct.pack("<IHHI", 54 + len(pixels), 0, 0, 54)
    header += struct.pack("<IiiHHIIiiII", 40, 48, 24, 1, 24, 0, len(pixels), 0, 0, 0, 0)
    (args.output / "sprites.bmp").write_bytes(header + pixels)
    (args.output / "COPYING.txt").write_text(Path(__file__).with_name("LICENSE").read_text())
    if args.qa:
        (args.output / "qa-mode.txt").write_text("Run scripted QA and exit. Remove this file for interactive play.\n")
    print(f"Created original WAV Raiders assets: {args.output.resolve()}")


if __name__ == "__main__":
    main()
