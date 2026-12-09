#!/usr/bin/env python3
"""Create local BMP/WAV fixtures and copy a supplied TrueType font for features.bas."""

import argparse
import math
from pathlib import Path
import shutil
import struct
import wave


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New or empty dedicated asset directory")
    parser.add_argument("--font", type=Path, required=True, help="Local TrueType font; no font is downloaded")
    args = parser.parse_args()
    if not args.font.is_file():
        parser.error(f"Font file not found: {args.font}")
    output = args.output.resolve()
    if output.exists() and (not output.is_dir() or any(output.iterdir())):
        parser.error(f"Choose a new or empty asset directory: {output}")
    output.mkdir(parents=True, exist_ok=True)
    shutil.copy2(args.font, output / "font.ttf")
    with wave.open(str(output / "tone.wav"), "wb") as sound:
        sound.setparams((1, 2, 22050, 0, "NONE", "not compressed"))
        sound.writeframes(b"".join(
            struct.pack("<h", int(3000 * math.sin(i * 2 * math.pi * 440 / 22050)))
            for i in range(4410)
        ))
    # 16 x 16 solid orange, 24-bit BGR; each 48-byte row is already BMP-aligned.
    pixels = bytes([30, 70, 250] * 16) * 16
    header = b"BM" + struct.pack("<IHHI", 54 + len(pixels), 0, 0, 54)
    header += struct.pack("<IiiHHIIiiII", 40, 16, 16, 1, 24, 0, len(pixels), 0, 0, 0, 0)
    (output / "tile.bmp").write_bytes(header + pixels)
    print(f"Created feature assets: {output}")


if __name__ == "__main__":
    main()
