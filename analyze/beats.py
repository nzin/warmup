"""Finds beats and bar starts with `beat_this`, or with `librosa` if that fails."""

import sys
from pathlib import Path

from audio import RATE

CHECKPOINT = Path(__file__).resolve().parent.parent / "models" / "beat_this-final0.ckpt"


def _with_beat_this(samples):
    # Checked here, because beat_this would try to download a missing file.
    if not CHECKPOINT.is_file():
        raise FileNotFoundError(f"no model at {CHECKPOINT} (see README)")
    from beat_this.inference import Audio2Beats

    beats, downbeats = Audio2Beats(checkpoint_path=str(CHECKPOINT), device="cpu")(samples, RATE)
    return [float(t) for t in beats], [float(t) for t in downbeats]


def _with_librosa(samples):
    import librosa

    _, times = librosa.beat.beat_track(y=samples, sr=RATE, units="time")
    return [float(t) for t in times], []


def find_beats(samples, method="auto"):
    """Returns beat times, bar start times and the name of the method used."""
    if method != "librosa":
        try:
            beats, downbeats = _with_beat_this(samples)
            used = "beat_this"
        except Exception as error:
            if method == "beat_this":
                raise
            print(f"beat_this failed, trying librosa: {error}", file=sys.stderr)
            method = "librosa"
    if method == "librosa":
        beats, downbeats = _with_librosa(samples)
        used = "librosa"
    if len(beats) < 8:
        raise RuntimeError(f"{used} found only {len(beats)} beats")
    if len(downbeats) < 2:
        print("No bar starts found: assuming 4 beats to a bar.", file=sys.stderr)
        downbeats = beats[::4]
    return beats, downbeats, used
