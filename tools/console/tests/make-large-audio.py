"""Generate original MP3 tones with local libmp3lame; no downloaded music."""
import array
import ctypes as c
import math
import struct
from pathlib import Path
import sys
import wave

out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
lame = c.CDLL('libmp3lame.so.0')
lame.lame_init.restype = c.c_void_p
for name in ('lame_set_in_samplerate', 'lame_set_num_channels', 'lame_set_brate',
             'lame_set_bWriteVbrTag', 'lame_set_write_id3tag_automatic'):
    getattr(lame, name).argtypes = [c.c_void_p, c.c_int]
lame.lame_init_params.argtypes = [c.c_void_p]
lame.lame_encode_buffer_interleaved.argtypes = [c.c_void_p, c.POINTER(c.c_short), c.c_int, c.c_void_p, c.c_int]
lame.lame_encode_flush.argtypes = [c.c_void_p, c.c_void_p, c.c_int]
lame.lame_close.argtypes = [c.c_void_p]

def segment(rate, bitrate):
    encoder = lame.lame_init()
    assert encoder
    try:
        for name, value in (('in_samplerate', rate), ('num_channels', 2), ('brate', bitrate),
                            ('bWriteVbrTag', 0), ('write_id3tag_automatic', 0)):
            assert getattr(lame, 'lame_set_' + name)(encoder, value) >= 0
        assert lame.lame_init_params(encoder) >= 0
        pcm = array.array('h', (int(6000 * math.sin(2*math.pi*440*(i//2)/rate)) for i in range(rate*2)))
        samples = (c.c_short * len(pcm)).from_buffer(pcm)
        buffer = c.create_string_buffer(rate*4+7200)
        count = lame.lame_encode_buffer_interleaved(encoder, samples, rate, buffer, len(buffer))
        assert count > 0
        data = buffer.raw[:count]
        count = lame.lame_encode_flush(encoder, buffer, len(buffer))
        assert count >= 0
        return data + buffer.raw[:count]
    finally:
        lame.lame_close(encoder)

# No Xing/ID3 length tags; repeated independently flushed MPEG frames form a
# long stream. Small boundary gaps are intentional; this is a memory fixture.
(out/'long.mp3').write_bytes(segment(44100, 128)*3600)
(out/'compressed.mp3').write_bytes(segment(11025, 8)*90)
pcm = array.array('h', (int(5000*math.sin(2*math.pi*660*i/22050)) for i in range(22050)))
with wave.open(str(out/'short.wav'), 'wb') as wav:
    wav.setnchannels(1); wav.setsampwidth(2); wav.setframerate(22050); wav.writeframes(pcm.tobytes())
(out/'broken.mp3').write_bytes(b'not an MP3\n' * 120000)
# Small custom-format fixtures verify the bounded format probes still accept
# MIDI, ProTracker modules and RAD v2.1 (an intentionally silent RAD pattern).
track = bytes.fromhex('00 c0 00 00 90 45 64 83 60 80 45 00 00 ff 2f 00')
(out/'probe.mid').write_bytes(b'MThd' + struct.pack('>IHHH', 6, 0, 1, 96) + b'MTrk' + struct.pack('>I', len(track)) + track)
module = bytearray(1084 + 1024 + 64)
module[:12] = b'Probe module'
module[42:44] = struct.pack('>H', 32)  # sample length in words
module[45] = 48                       # sample volume
module[48:50] = struct.pack('>H', 32) # loop length in words
module[950] = 1
module[1080:1084] = b'M.K.'
module[1084:1088] = bytes((1, 172, 16, 0))  # sample 1, period 428
module[-64:] = bytes(int(60*math.sin(2*math.pi*i/64)) & 255 for i in range(64))
(out/'probe.mod').write_bytes(module)
(out/'probe.rad').write_bytes(b'RAD by REALiTY!!' + bytes((0x21, 6, 0, 0, 1, 0, 255, 255)))
print({p.name:p.stat().st_size for p in out.iterdir() if p.is_file()})
