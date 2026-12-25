"""Makes charts for a song: uv run python make_chart.py ~/Music/song.mp3"""

import argparse
import re
from collections import Counter
from pathlib import Path
from statistics import median

import audio
from beats import find_beats
from chart import DIFFICULTIES, dumps, loud_bars, make_events, whole_bars

REPO = Path(__file__).resolve().parent.parent


def chart_name(song):
    stem = re.sub(r"^\d+[ ._-]+", "", song.stem)  # track number
    return re.sub(r"[^a-z0-9]+", "-", stem.lower()).strip("-") or "song"


def home_relative(path):
    """Keeps the user name out of the chart."""
    if path.is_relative_to(Path.home()):
        return f"~/{path.relative_to(Path.home())}"
    return str(path)


def describe(beats, downbeats, loud):
    gaps = [b - a for a, b in zip(beats, beats[1:])]
    usual = median(gaps)
    uneven = [beats[i] for i, gap in enumerate(gaps) if abs(gap - usual) > 0.1 * usual]
    print(f"{len(beats)} beats, {60 / usual:.1f} per minute, {beats[0]:.2f} to {beats[-1]:.2f} s")
    print(f"{len(uneven)} uneven gaps" + (f", first at {uneven[0]:.1f} s" if uneven else ""))
    sizes = Counter(
        sum(start - 0.03 <= beat < stop - 0.03 for beat in beats)
        for start, stop in zip(downbeats, downbeats[1:])
    )
    print(f"{len(downbeats)} bar starts; beats to a bar: {dict(sorted(sizes.items()))}")
    print(f"{sum(loud)} loud bars, {len(loud) - sum(loud)} quiet bars")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("song", type=Path)
    parser.add_argument("--difficulty", choices=[*DIFFICULTIES, "all"], default="all")
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--beats", choices=["auto", "beat_this", "librosa"], default="auto")
    parser.add_argument("--clicks", type=Path, help="also write the song with clicks (.m4a or .wav)")
    parser.add_argument("--out", type=Path, default=REPO / "charts", help="folder for the charts")
    parser.add_argument("--force", action="store_true", help="replace charts that already exist")
    args = parser.parse_args()

    song = args.song.expanduser().resolve()
    if not song.is_file():
        parser.error(f"no such file: {song}")
    if args.clicks and args.clicks.expanduser().resolve().is_relative_to(REPO):
        parser.error("write the click track outside the repository: it contains the song")

    samples = audio.decode(song)
    beats, downbeats, method = find_beats(samples, args.beats)
    downbeats = whole_bars(beats, downbeats)
    loud = loud_bars(audio.bar_levels(samples, downbeats))
    print(f"Beats from {method}")
    describe(beats, downbeats, loud)

    if args.clicks:
        clicks = args.clicks.expanduser()
        audio.save(clicks, audio.add_clicks(samples, beats, downbeats))
        print(f"Click track: {clicks}")

    args.out.mkdir(parents=True, exist_ok=True)
    for difficulty in DIFFICULTIES if args.difficulty == "all" else [args.difficulty]:
        path = args.out / f"{chart_name(song)}.{difficulty}.json"
        if path.exists() and not args.force:
            print(f"Kept {path}: it may be edited by hand. --force replaces it.")
            continue
        events = make_events(beats, downbeats, loud, difficulty, args.seed)
        path.write_text(dumps(home_relative(song), events, bars=downbeats), encoding="utf-8")
        counts = Counter(event["move"] for event in events)
        print(f"{path}: {dict(sorted(counts.items()))}")


if __name__ == "__main__":
    main()
