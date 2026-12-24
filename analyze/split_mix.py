"""Cuts an MP3 mix into songs without re-encoding:

    uv run python split_mix.py mix.mp3 --at 3:14.6 5:55.5 --out songs --name warmup

A cut falls on the nearest MP3 frame (26 ms). The first few frames of a song may have to
be silenced, so cut in a silence or a quiet moment.
"""

import argparse
from pathlib import Path

# MPEG-1 Layer III, the usual MP3
BITRATES = (None, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, None)
SAMPLE_RATES = (44100, 48000, 32000, None)
FRAME_SAMPLES = 1152


def _frame(data, pos):
    """(length, sample rate, mono) of the frame starting at pos, or None."""
    header = data[pos : pos + 4]
    if len(header) < 4 or header[0] != 0xFF or header[1] & 0xFE != 0xFA:
        return None
    bitrate = BITRATES[header[2] >> 4]
    rate = SAMPLE_RATES[(header[2] >> 2) & 3]
    if bitrate is None or rate is None:
        return None
    length = 144000 * bitrate // rate + ((header[2] >> 1) & 1)
    return length, rate, header[3] >> 6 == 3


def read_frames(data):
    """The audio frames and the sample rate. Tags and the summary frame are left out."""
    pos = 0
    if data[:3] == b"ID3":
        pos = 10 + sum(byte << (7 * (3 - i)) for i, byte in enumerate(data[6:10]))
    frames, rate = [], None
    while pos < len(data):
        found = _frame(data, pos)
        if found is None:
            pos += 1  # padding or a tag
            continue
        length, rate, mono = found
        frame = data[pos : pos + length]
        side_info = 4 + (17 if mono else 32)
        # The first frame may only describe the whole file, which a cut would make wrong.
        summary = not frames and frame[side_info : side_info + 4] in (b"Xing", b"Info")
        if len(frame) == length and not summary:
            frames.append(frame)
        pos += length
    if not frames:
        raise ValueError("no MP3 frames found")
    return frames, rate


def silence_orphans(frames):
    """Silences the first frames of a song that need data from before the cut.

    An MP3 frame may keep part of its sound in the frames before it. Some decoders drop
    a frame whose data is missing, which would move the whole song earlier. An empty
    description ("side info") makes such a frame play as silence in every decoder. It
    still says to borrow whatever does lie before it, because a decoder only keeps the
    earlier bytes a frame asks for, and later frames need them.
    """
    result, held = [], 0
    for frame in frames:
        _, _, mono = _frame(frame, 0)
        size = 17 if mono else 32
        has_checksum = not frame[1] & 1
        borrowed = (frame[4] << 1) | (frame[5] >> 7)
        if borrowed > held and not has_checksum:
            reach = bytes([held >> 1, (held & 1) << 7])  # how far back to borrow: 9 bits
            frame = frame[:4] + reach + bytes(size - 2) + frame[4 + size :]
        result.append(frame)
        held += len(frame) - 4 - size
        if held >= 511:  # the furthest a frame can reach back
            return result + frames[len(result) :]
    return result


def split(frames, rate, times):
    """The frames of each song, given the times in seconds at which to cut."""
    edges = [0, *(round(t * rate / FRAME_SAMPLES) for t in times), len(frames)]
    if any(a >= b for a, b in zip(edges, edges[1:])):
        raise ValueError("cut times must rise and fall inside the file")
    return [silence_orphans(frames[a:b]) for a, b in zip(edges, edges[1:])]


def seconds(text):
    """'95.5' or '1:35.5'."""
    total = 0.0
    for part in text.split(":"):
        total = total * 60 + float(part)
    return total


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mix", type=Path)
    parser.add_argument("--at", type=seconds, nargs="+", required=True, help="cut times")
    parser.add_argument("--out", type=Path, required=True, help="folder for the songs")
    parser.add_argument("--name", default="song", help="files are NAME-01.mp3 and so on")
    args = parser.parse_args()

    frames, rate = read_frames(args.mix.read_bytes())
    args.out.mkdir(parents=True, exist_ok=True)
    start = 0
    for number, song in enumerate(split(frames, rate, args.at), 1):
        path = args.out / f"{args.name}-{number:02d}.mp3"
        path.write_bytes(b"".join(song))
        length = len(song) * FRAME_SAMPLES / rate
        begin = start * FRAME_SAMPLES / rate
        print(f"{path.name}  from {int(begin // 60):2d}:{begin % 60:04.1f}  lasts {int(length // 60)}:{int(length % 60):02d}")
        start += len(song)


if __name__ == "__main__":
    main()
