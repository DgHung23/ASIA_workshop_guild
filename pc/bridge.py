"""VoiceBridge, PC side: microphone audio from the Basys 3 -> text -> English -> LCD and speaker.

  python bridge.py                    run (the serial port is found automatically)
  python bridge.py --check            check that this PC is ready
  python bridge.py --say "Hello"      speaker test
  python bridge.py --wav file.wav     translate a WAV file, no board needed
"""

import argparse
import array
import sys
import textwrap
import time

import audio
import translate

BAUD = 1_000_000            # must match the FPGA design
FTDI_VID, FTDI_PID = 0x0403, 0x6010     # the USB-UART chip on the Basys 3
MAX_SECONDS = 20


class FrameParser:
    """Split the FPGA byte stream into control characters ('R', 'S', 'K') and audio samples.

    A sample is two bytes: {1, bits 13..7} then {0, bits 6..0}. Control characters have bit 7 = 0.
    """

    def __init__(self):
        self.samples = array.array("h")
        self.recording = False
        self._high = None

    def feed(self, data: bytes):
        events = []
        for byte in data:
            if self._high is not None:
                if byte & 0x80:                 # a byte was lost: resynchronise
                    self._high = byte & 0x7F
                    continue
                value = (self._high << 7) | byte
                self._high = None
                if value & 0x2000:
                    value -= 0x4000
                if self.recording and len(self.samples) < MAX_SECONDS * audio.SAMPLE_RATE:
                    self.samples.append(value * 4)
            elif byte & 0x80:
                self._high = byte & 0x7F
            elif byte in b"RSK":
                char = chr(byte)
                if char == "R":
                    self.samples = array.array("h")
                    self.recording = True
                elif char == "S":
                    self.recording = False
                events.append(char)
        return events


def lcd_pages(text: str):
    """Wrap text into pages of 32 characters (2 lines of 16), printable ASCII only."""
    for fancy, plain in (("\u2019", "'"), ("\u2018", "'"), ("\u201c", '"'), ("\u201d", '"'), ("\u2026", "...")):
        text = text.replace(fancy, plain)
    text = "".join(c if " " <= c < "\x7f" else "?" for c in text)
    lines = textwrap.wrap(text, 16) or [""]
    return [lines[i].ljust(16) + (lines[i + 1] if i + 1 < len(lines) else "").ljust(16)
            for i in range(0, len(lines), 2)]


def audio_packet(chunk: bytes) -> bytes:
    """0x02, length (2 bytes), samples: the FPGA puts them in its speaker FIFO."""
    return bytes([0x02, len(chunk) >> 8, len(chunk) & 0xFF]) + chunk


def deliver(ser, parser, text: str, speaker: bytes = b"", page_seconds: float = 3.0):
    """Show text on the LCD while streaming audio to the speaker. True if btnU interrupted it."""
    pages = lcd_pages(text)
    prebuffer, chunk_size = 4096, 256       # the FPGA FIFO holds 32768 samples
    sent, page = 0, 0
    started = time.monotonic()
    next_page = started
    audio_end = started + len(speaker) / audio.SAMPLE_RATE
    while True:
        now = time.monotonic()
        if page < len(pages) and now >= next_page:
            ser.write(pages[page].encode("ascii") + b"\n")
            page += 1
            next_page = now + page_seconds
        allowed = prebuffer + int((now - started) * audio.SAMPLE_RATE)
        while sent < min(len(speaker), allowed):
            chunk = speaker[sent:sent + min(chunk_size, allowed - sent)]
            ser.write(audio_packet(chunk))
            sent += len(chunk)
        if "R" in parser.feed(ser.read(ser.in_waiting)):
            return True
        if page >= len(pages) and sent >= len(speaker) and now >= audio_end:
            return False
        time.sleep(0.01)


def pick_port(ports):
    """Choose the Basys 3 serial port. Returns (device or None, message for the user)."""
    found = [p for p in ports if p.vid == FTDI_VID and p.pid == FTDI_PID]
    if len(found) == 1:
        return found[0].device, f"Basys 3 found on {found[0].device}"
    names = ", ".join(f"{p.device} ({p.description})" for p in ports) or "none"
    if not found:
        return None, ("Basys 3 not found. Check the USB cable (it must carry data) and the power switch. "
                      f"Serial ports seen: {names}. You can also pass --port COMx.")
    return None, f"More than one Basys 3 found, choose with --port COMx: {names}"


def find_port(requested):
    if requested:
        return requested
    from serial.tools import list_ports

    device, message = pick_port(list(list_ports.comports()))
    if device is None:
        sys.exit("[ERROR] " + message)
    print("[UART]", message)
    return device


def speech_to_english(wav_path, backend: str):
    started = time.monotonic()
    vietnamese = audio.transcribe(wav_path, language="vi")
    print(f"VI: {vietnamese}")
    english = translate.BACKENDS[backend](vietnamese, "vi", "en")
    print(f"EN: {english}   ({time.monotonic() - started:.1f} s)")
    return english


def run(port: str, backend: str, speak: bool):
    import serial

    parser = FrameParser()
    try:
        ser = serial.Serial(port, BAUD, timeout=0.05)
    except serial.SerialException as err:
        sys.exit(f"[ERROR] Cannot open {port}: {err}\n"
                 "        Close any other program using this port (another terminal running this script).")
    with ser:
        ser.set_buffer_size(rx_size=1 << 18)
        ser.reset_input_buffer()
        print(f"[UART] {port} open. Hold BTNU, speak Vietnamese, release. Ctrl+C to quit.")
        while True:
            events = parser.feed(ser.read(ser.in_waiting or 1))
            if "R" in events:
                print("\n[REC] recording...")
            if "S" not in events:
                continue
            seconds = len(parser.samples) / audio.SAMPLE_RATE
            peak = max((abs(s) for s in parser.samples), default=0)
            print(f"[REC] {seconds:.1f} s, peak level {peak}")
            if peak < 100:
                print("[WARN] Almost silent. Check the microphone wiring (SCK, WS, SD, L/R).")
            speaker = b""
            if seconds < 0.4:
                text = "Hold BTNU longer"
            else:
                audio.save_wav(audio.RECORDING_WAV, audio.normalize(parser.samples))
                try:
                    text = speech_to_english(audio.RECORDING_WAV, backend)
                    if speak:
                        try:
                            speaker = audio.synthesize(text)
                        except Exception as err:    # still show the text
                            print(f"[TTS] {type(err).__name__}: {err}")
                except ValueError as err:
                    print(f"[STT] {err}")
                    text = "Not understood, try again"
                except Exception as err:            # network or service failure: keep running
                    print(f"[ERROR] {type(err).__name__}: {err}")
                    text = "PC error, see terminal"
            if deliver(ser, parser, text, speaker):
                print("\n[REC] recording...")


def check() -> int:
    """Print a checklist of everything the program needs. Returns 0 when all is well."""
    problems = 0

    def report(ok, what, hint=""):
        nonlocal problems
        print(f"  [{'OK' if ok else 'FAIL'}] {what}")
        if not ok:
            problems += 1
            if hint:
                print(f"         -> {hint}")

    print("VoiceBridge check")
    report(sys.version_info[:2] == (3, 12), f"Python {sys.version.split()[0]} (tested with 3.12)",
           "install Python 3.12, see README")
    modules = {}
    for name in ("serial", "speech_recognition", "pyttsx3", "requests"):
        try:
            modules[name] = __import__(name)
            report(True, f"library {name}")
        except ImportError:
            report(False, f"library {name}", "run install.bat")
    if "serial" in modules:
        from serial.tools import list_ports

        device, message = pick_port(list(list_ports.comports()))
        report(device is not None, message, "see README, section 'Common problems'")
    if "pyttsx3" in modules:
        try:
            has_voice = audio.english_voice(modules["pyttsx3"].init()) is not None
        except Exception as err:
            has_voice = False
            print(f"         ({type(err).__name__}: {err})")
        report(has_voice, "an English Windows voice for the speaker",
               "Settings > Time & language > Speech > add an English voice")
    if "requests" in modules:
        for label, url in (("translation service (MyMemory)", "https://api.mymemory.translated.net/get?q=hi&langpair=en|vi"),
                           ("speech recognition service (Google)", "https://www.google.com")):
            try:
                modules["requests"].get(url, timeout=8)
                report(True, f"Internet: {label}")
            except Exception:
                report(False, f"Internet: {label}", "check your connection or proxy")
    print("All good." if problems == 0 else f"{problems} problem(s) found.")
    return 0 if problems == 0 else 1


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--port", help="serial port such as COM12 (default: find the Basys 3 automatically)")
    ap.add_argument("--check", action="store_true", help="check this PC and exit")
    ap.add_argument("--wav", help="translate a WAV file instead of using the board")
    ap.add_argument("--say", help="speak this English text on the board speaker (speaker test)")
    ap.add_argument("--mute", action="store_true", help="LCD only, no speaker")
    ap.add_argument("--boost", type=float, default=audio.BOOST, help="speaker loudness 1-5 (default %(default)s)")
    ap.add_argument("--backend", default="mymemory", choices=sorted(translate.BACKENDS))
    args = ap.parse_args()
    audio.BOOST = args.boost
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if args.check:
        sys.exit(check())
    if args.wav:
        speech_to_english(args.wav, args.backend)
        return
    port = find_port(args.port)
    if args.say:
        import serial

        with serial.Serial(port, BAUD, timeout=0.05) as ser:
            deliver(ser, FrameParser(), args.say, audio.synthesize(args.say))
        return
    try:
        run(port, args.backend, not args.mute)
    except KeyboardInterrupt:
        print("\nStopped.")


if __name__ == "__main__":
    main()
