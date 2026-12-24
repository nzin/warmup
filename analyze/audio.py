"""Reads a song, measures its loudness and mixes in clicks. Uses macOS `afconvert`."""

import subprocess
import tempfile
import wave
from pathlib import Path

import numpy as np

RATE = 44100


def _convert(source, target, *options):
    subprocess.run(["afconvert", *options, str(source), str(target)], check=True)


def decode(path):
    """The song as mono samples from -1 to 1, at RATE."""
    with tempfile.TemporaryDirectory() as folder:
        wav = Path(folder) / "song.wav"
        _convert(path, wav, "-f", "WAVE", "-d", f"LEI16@{RATE}")
        with wave.open(str(wav), "rb") as file:
            channels = file.getnchannels()
            data = file.readframes(file.getnframes())
    samples = np.frombuffer(data, "<i2").reshape(-1, channels)
    return samples.mean(axis=1, dtype=np.float32) / 32768


def bar_levels(samples, downbeats, rate=RATE):
    """Loudness in dB of the bar starting at each downbeat."""
    edges = list(downbeats)
    if len(edges) > 1:
        edges.append(2 * edges[-1] - edges[-2])  # the last bar is as long as the one before
    else:
        edges.append(len(samples) / rate)
    levels = []
    for start, stop in zip(edges, edges[1:]):
        bar = samples[int(start * rate) : int(stop * rate)]
        power = float(np.mean(np.square(bar))) if len(bar) else 0.0
        levels.append(float(10 * np.log10(power + 1e-10)))
    return levels


def add_clicks(samples, beats, downbeats, rate=RATE):
    """The song, quieter, with a click on each beat and a higher one on each bar start."""
    mix = samples * 0.6
    t = np.arange(int(0.03 * rate)) / rate
    envelope = np.exp(-t / 0.006)  # sharp start, so that the ear can place it
    bar_starts = np.asarray(downbeats, dtype=float)
    for beat in beats:
        high = bar_starts.size and np.min(np.abs(bar_starts - beat)) < 0.03
        frequency, volume = (2400, 0.7) if high else (1500, 0.45)
        click = volume * envelope * np.sin(2 * np.pi * frequency * t)
        start = round(beat * rate)
        length = min(len(click), len(mix) - start)
        if start >= 0 and length > 0:
            mix[start : start + length] += click[:length]
    return np.clip(mix, -1, 1)


def save(path, samples, rate=RATE):
    """Write a .wav file, or AAC in .m4a, which is much smaller."""
    path = Path(path)
    with tempfile.TemporaryDirectory() as folder:
        wav = path if path.suffix.lower() == ".wav" else Path(folder) / "clicks.wav"
        with wave.open(str(wav), "wb") as file:
            file.setnchannels(1)
            file.setsampwidth(2)
            file.setframerate(rate)
            file.writeframes((samples * 32767).astype("<i2").tobytes())
        if wav != path:
            _convert(wav, path, "-f", "m4af", "-d", "aac")
