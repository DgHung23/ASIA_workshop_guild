"""Offline self-test (no board, no Internet):  python test_bridge.py"""

import array
import pathlib
import tempfile
import types
import wave

import audio
import bridge


def encode(value):
    v = value & 0x3FFF
    return bytes([0x80 | (v >> 7), v & 0x7F])


# --- byte stream from the FPGA: control characters and 14-bit samples -----------------
values = [0, 1, -1, 8191, -8192, ord("S"), ord("R"), -1234]
stream = b"R" + b"".join(encode(v) for v in values) + b"SK"
parser = bridge.FrameParser()
events = []
for i in range(len(stream)):                         # one byte at a time
    events += parser.feed(stream[i:i + 1])
assert events == ["R", "S", "K"], events
assert list(parser.samples) == [v * 4 for v in values], list(parser.samples)

# --- audio helpers -----------------------------------------------------------------------
assert max(abs(s) for s in audio.normalize(array.array("h", [1000, -1000] * 10))) == 20000
assert list(audio.normalize(array.array("h"))) == []
with tempfile.TemporaryDirectory() as tmp:
    path = pathlib.Path(tmp) / "tone.wav"
    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(2)
        wav.setsampwidth(2)
        wav.setframerate(22050)
        wav.writeframes(array.array("h", [1000, 1000, -1000, -1000] * 11025).tobytes())
    out = audio.speaker_samples(path)
    assert abs(len(out) - audio.SAMPLE_RATE) <= 1, len(out)
    assert max(out) <= 248 and min(out) >= 8

# --- LCD pages and speaker packets -------------------------------------------------------
assert bridge.lcd_pages("Hello") == ["Hello".ljust(32)]
pages = bridge.lcd_pages("Hello, our team is testing the Basys 3 board today and it\u2019s fine")
assert all(len(p) == 32 for p in pages) and len(pages) > 1 and "it's" in "".join(pages)
assert bridge.audio_packet(bytes(300))[:3] == bytes([2, 1, 44])

# --- serial port selection ---------------------------------------------------------------
def port(device, vid, pid):
    return types.SimpleNamespace(device=device, vid=vid, pid=pid, description="x")


assert bridge.pick_port([port("COM3", 0x1234, 1), port("COM12", 0x0403, 0x6010)])[0] == "COM12"
assert bridge.pick_port([port("COM3", 0x1234, 1)])[0] is None
assert bridge.pick_port([])[0] is None
assert bridge.pick_port([port("COM5", 0x0403, 0x6010), port("COM6", 0x0403, 0x6010)])[0] is None

print("ALL CHECKS PASSED")
