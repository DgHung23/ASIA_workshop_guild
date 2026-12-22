"""Audio helpers: WAV files, speech-to-text, text-to-speech, speaker samples."""

import array
import pathlib
import wave

HERE = pathlib.Path(__file__).resolve().parent
SAMPLE_RATE = 15944              # microphone and speaker rate of the FPGA design
RECORDING_WAV = HERE / "recording.wav"
SPEECH_WAV = HERE / "speech.wav"
BOOST = 1.0                      # speaker loudness; the MAX98357A needs none, above 1 clips the peaks


def normalize(samples):
    """Remove the DC offset and raise quiet speech to a usable volume (at most 20x)."""
    if not samples:
        return array.array("h")
    mean = sum(samples) / len(samples)
    peak = max(abs(s - mean) for s in samples) or 1
    gain = min(20.0, 28000 / peak)
    return array.array("h", (int((s - mean) * gain) for s in samples))


def save_wav(path, samples, rate: int = SAMPLE_RATE):
    with wave.open(str(path), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(rate)
        wav.writeframes(samples.tobytes())


def transcribe(wav_path, language: str = "vi") -> str:
    """Speech to text with Google Web Speech (free, needs Internet, the audio is sent to Google)."""
    import speech_recognition as sr

    recognizer = sr.Recognizer()
    with sr.AudioFile(str(wav_path)) as source:
        audio = recognizer.record(source)
    try:
        return str(recognizer.recognize_google(audio, language=language))
    except sr.UnknownValueError as err:
        raise ValueError("Could not understand the audio") from err
    except sr.RequestError as err:
        raise RuntimeError(f"Speech service error: {err}") from err


def speaker_samples(wav_path, boost: float = None) -> bytes:
    """Any 16-bit WAV -> unsigned 8-bit mono at SAMPLE_RATE, ready for the FPGA speaker."""
    boost = BOOST if boost is None else boost
    with wave.open(str(wav_path), "rb") as wav:
        channels, width, rate = wav.getnchannels(), wav.getsampwidth(), wav.getframerate()
        frames = wav.readframes(wav.getnframes())
    if width != 2:
        raise ValueError("expected a 16-bit WAV")
    mono = array.array("h", frames)[::channels]
    if not mono:
        return b""
    gain = 120 / (max(abs(s) for s in mono) or 1)
    step = rate / SAMPLE_RATE
    out = bytearray()
    for i in range(int(len(mono) / step)):
        pos = i * step
        j = int(pos)
        k = min(j + 1, len(mono) - 1)
        value = mono[j] + (mono[k] - mono[j]) * (pos - j)
        out.append(128 + max(-120, min(120, int(value * gain * boost))))
    return bytes(out)


def english_voice(engine):
    """Id of an English voice installed in Windows, or None."""
    for voice in engine.getProperty("voices"):
        if "english" in voice.name.lower():
            return voice.id
    return None


def synthesize(text: str, boost: float = None) -> bytes:
    """English text -> speaker samples, using the offline Windows voice."""
    import pyttsx3

    engine = pyttsx3.init()
    engine.setProperty("rate", 150)
    voice = english_voice(engine)
    if voice:
        engine.setProperty("voice", voice)
    engine.save_to_file(text, str(SPEECH_WAV))
    engine.runAndWait()
    del engine
    return speaker_samples(SPEECH_WAV, boost)
