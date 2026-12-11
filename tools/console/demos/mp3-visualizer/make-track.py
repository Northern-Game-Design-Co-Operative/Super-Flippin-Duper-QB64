#!/usr/bin/env python3
"""Synthesize the original CC0 techno loop with Python 3 and libmp3lame."""

from array import array
import ctypes as c
from ctypes.util import find_library
from math import exp, sin, tau
from pathlib import Path
from random import Random


RATE = 44100
BPM = 138
BARS = 8


def synthesize():
    noise = Random(138)
    beats = BARS * 4
    frames = round(beats * 60 * RATE / BPM)
    bass_notes = (36, 36, 43, 36, 39, 36, 34, 34)
    lead_notes = (60, 67, 72, 67, 63, 70, 72, 58)
    pcm = array('h')
    previous_noise = 0
    for frame in range(frames):
        position = frame * BPM / (60 * RATE)
        beat = int(position)
        bar = beat // 4
        step = int(position * 4)
        beat_time = (position - beat) * 60 / BPM
        step_time = (position * 4 - step) * 15 / BPM
        hat_time = (position - int(position * 2) / 2) * 60 / BPM

        white = noise.uniform(-1, 1)
        bright_noise = (white - previous_noise) / 2
        previous_noise = white
        kick_phase = tau * (47 * beat_time + 1.7 * (1 - exp(-beat_time * 54)))
        kick = .63 * sin(kick_phase) * exp(-beat_time * 18)
        hat = (.07 if int(position * 2) % 2 else .03) * bright_noise * exp(-hat_time * 45)
        clap = 0
        if beat % 2:
            clap = .15 * bright_noise * exp(-beat_time * 26) * (.7 + .3 * sin(tau * 83 * beat_time))

        bass = 0
        if step % 4:
            note = bass_notes[bar] + (12 if step % 8 == 7 else 0)
            phase = tau * 440 * 2 ** ((note - 69) / 12) * step_time
            bass = .26 * (sin(phase) + .37 * sin(2 * phase) + .14 * sin(3 * phase))
            bass *= min(step_time * 240, 1) * exp(-step_time * 24)

        lead = 0
        if bar >= 2 and step % 8 in (2, 5, 7):
            note = lead_notes[bar] + (7 if step % 8 == 7 else 0)
            phase = tau * 440 * 2 ** ((note - 69) / 12) * step_time
            lead = .15 * (sin(phase) + .46 * sin(3 * phase) + .17 * sin(5 * phase))
            lead *= min(step_time * 200, 1) * exp(-step_time * 33)

        fade = min(1, frame / 120, (frames - frame - 1) / 350)
        sample = max(-1, min(1, (kick + hat + clap + bass + lead) * fade))
        pcm.append(round(32767 * sample))
    return pcm


def encode(pcm):
    library = find_library('mp3lame')
    if not library:
        raise SystemExit('Install libmp3lame to regenerate the loop.')
    lame = c.CDLL(library)
    lame.lame_init.restype = c.c_void_p
    settings = dict(in_samplerate=RATE, num_channels=1, brate=96, bWriteVbrTag=0,
                    write_id3tag_automatic=0)
    for name in settings:
        getattr(lame, 'lame_set_' + name).argtypes = [c.c_void_p, c.c_int]
    lame.lame_init_params.argtypes = [c.c_void_p]
    lame.lame_encode_buffer.argtypes = [c.c_void_p, c.POINTER(c.c_short), c.POINTER(c.c_short),
                                        c.c_int, c.c_void_p, c.c_int]
    lame.lame_encode_flush.argtypes = [c.c_void_p, c.c_void_p, c.c_int]
    lame.lame_close.argtypes = [c.c_void_p]
    encoder = lame.lame_init()
    if not encoder:
        raise RuntimeError('Could not initialize LAME.')
    try:
        for name, value in settings.items():
            if getattr(lame, 'lame_set_' + name)(encoder, value) < 0:
                raise RuntimeError(f'LAME rejected {name}={value}.')
        if lame.lame_init_params(encoder) < 0:
            raise RuntimeError('Could not set LAME parameters.')
        samples = (c.c_short * len(pcm)).from_buffer(pcm)
        buffer = c.create_string_buffer(len(pcm) * 5 // 4 + 7200)
        count = lame.lame_encode_buffer(encoder, samples, samples, len(pcm), buffer, len(buffer))
        if count < 0:
            raise RuntimeError(f'MP3 encoding failed ({count}).')
        audio = buffer.raw[:count]
        count = lame.lame_encode_flush(encoder, buffer, len(buffer))
        if count < 0:
            raise RuntimeError(f'MP3 flush failed ({count}).')
        return audio + buffer.raw[:count]
    finally:
        lame.lame_close(encoder)


if __name__ == '__main__':
    output = Path(__file__).with_name('assets') / 'techno-loop.mp3'
    output.write_bytes(encode(synthesize()))
