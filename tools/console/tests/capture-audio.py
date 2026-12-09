#!/usr/bin/env python3
"""Capture a bounded console demo through ALSA and reject silent output.

This exercises the real QB64/miniaudio decoder, mixer and ALSA write path.
It does not test a physical sound card, speakers, latency or Android audio.
The paced FIFO bounds capture size; it is not a sound card latency test.
"""

import argparse
import array
import json
import math
import os
import resource
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import threading
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("game", type=Path)
    parser.add_argument("assets", type=Path)
    parser.add_argument("--qemu-arm", action="store_true")
    parser.add_argument("--marker", default="features-ok.txt")
    parser.add_argument("--timeout", type=int, default=60)
    parser.add_argument("--argument", action="append", default=[])
    parser.add_argument("--runtime-log", type=Path)
    parser.add_argument("--max-rss-mib", type=int)
    args = parser.parse_args()
    game = args.game.resolve(strict=True)
    assets = args.assets.resolve(strict=True)
    if not assets.is_dir():
        parser.error("assets must be a directory")
    marker = Path(args.marker)
    if marker.is_absolute() or ".." in marker.parts:
        parser.error("marker must be a relative path within the game's working directory")
    with tempfile.TemporaryDirectory(prefix="qb64-audio-") as temporary:
        work = Path(temporary)
        runtime = work / "runtime"
        shutil.copytree(assets, runtime)
        # Never accept a completion marker accidentally bundled among assets.
        (runtime / marker).unlink(missing_ok=True)
        capture = work / "capture.s16le"
        pipe = work / "pcm.pipe"
        os.mkfifo(pipe)
        config = work / "alsa.conf"
        config.write_text('pcm.!default {\n type plug\n slave {\n'
                          '  format S16_LE\n  rate 48000\n  channels 2\n'
                          '  pcm {\n   type file\n   slave.pcm { type null }\n'
                          f'   file "{pipe}"\n   format "raw"\n  }}\n }}\n}}\n')
        command = ["xvfb-run", "-a", "timeout", "--kill-after=3", str(args.timeout)]
        if args.qemu_arm:
            command += ["qemu-arm", "-L", "/"]
        command += [str(game), *args.argument]
        environment = {**os.environ, "ALSA_CONFIG_PATH": str(config),
                       "SDL_VIDEODRIVER": "x11", "LIBGL_ALWAYS_SOFTWARE": "1"}
        finished = threading.Event()
        errors = []

        def collect():
            # ALSA's null sink accepts samples without waiting. Backpressure
            # from this FIFO keeps that from generating gigabytes of silence.
            descriptor = os.open(pipe, os.O_RDONLY | os.O_NONBLOCK)
            try:
                with capture.open("wb") as destination:
                    while not finished.is_set():
                        try:
                            data = os.read(descriptor, 8192)
                        except BlockingIOError:
                            data = b""
                        if data:
                            destination.write(data)
                            time.sleep(len(data) / (48000 * 2 * 2))
                        else:
                            time.sleep(0.002)
                    # The game has closed its writer. Drain the remaining PCM.
                    while True:
                        try:
                            data = os.read(descriptor, 8192)
                        except BlockingIOError:
                            break
                        if not data:
                            break
                        destination.write(data)
            except Exception as error:
                errors.append(error)
            finally:
                os.close(descriptor)

        collector = threading.Thread(target=collect, daemon=True)
        collector.start()
        try:
            result = subprocess.run(command, cwd=runtime, env=environment,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        finally:
            finished.set()
            collector.join()
        if errors:
            raise RuntimeError(f"Audio capture failed: {errors}")
        peak_rss = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
        if args.runtime_log:
            args.runtime_log.write_text(result.stdout)
        if args.max_rss_mib and peak_rss > args.max_rss_mib * 1024:
            raise RuntimeError(f"Playback exceeded memory ceiling: {peak_rss} KiB")
        if result.returncode:
            sys.stderr.write(result.stdout)
            raise RuntimeError(f"Game failed with exit code {result.returncode}")
        if not (runtime / marker).is_file():
            raise RuntimeError(f"Game did not write completion marker: {marker}\n{result.stdout}")
        if not capture.is_file():
            raise RuntimeError(f"No ALSA capture; silent/null fallback is not a pass.\n{result.stdout}")
        sample_count = nonzero = 0
        squares = 0.0
        peak = 0
        with capture.open("rb") as recording:
            while data := recording.read(65536):
                values = array.array("h", data)
                if sys.byteorder != "little":
                    values.byteswap()
                sample_count += len(values)
                nonzero += sum(value != 0 for value in values)
                peak = max(peak, max((abs(value) for value in values), default=0))
                squares += sum(float(value) ** 2 for value in values)
        if nonzero < 1000 or peak < 100:
            raise RuntimeError(f"Missing substantive audio: samples={sample_count}, nonzero={nonzero}, peak={peak}")
        print(json.dumps({"backend": "ALSA file sink", "execution": "QEMU ARM32" if args.qemu_arm else "native",
                          "sample_rate": 48000, "channels": 2, "samples": sample_count,
                          "nonzero_samples": nonzero, "peak_s16": peak,
                          "rms_s16": round(math.sqrt(squares / sample_count), 3),
                          "peak_child_rss_kib": peak_rss,
                          "completion": (runtime / marker).read_text().strip()}, indent=2))


if __name__ == "__main__":
    main()
