import numpy as np

from mynah_engine.asr import SAMPLE_RATE, has_speech


def tone(seconds: float, rms: float) -> np.ndarray:
    t = np.arange(int(seconds * SAMPLE_RATE)) / SAMPLE_RATE
    return (rms * np.sqrt(2) * np.sin(2 * np.pi * 220 * t)).astype(np.float32)


def silence(seconds: float) -> np.ndarray:
    return np.zeros(int(seconds * SAMPLE_RATE), dtype=np.float32)


def test_rejects_silence_and_blips():
    assert not has_speech(silence(5))
    assert not has_speech(tone(5, 0.001))  # room noise
    assert not has_speech(tone(0.1, 0.05))  # shorter than a word


def test_accepts_ordinary_speech():
    assert has_speech(tone(2, 0.02))


def test_short_speech_in_a_long_quiet_recording():
    # One second of speech in a minute: 0.0026 RMS over the whole clip, under the threshold.
    clip = np.concatenate([silence(50), tone(1, 0.02), silence(9)])
    assert float(np.sqrt(np.mean(clip ** 2))) < 0.003
    assert has_speech(clip)


def test_speech_at_the_very_end():
    assert has_speech(np.concatenate([silence(3.1), tone(0.2, 0.05)]))
