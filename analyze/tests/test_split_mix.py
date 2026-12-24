import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from split_mix import read_frames, seconds, silence_orphans, split  # noqa: E402


def frame(mark=0, tag=b""):
    """A 128 kb/s, 44.1 kHz stereo frame of 417 bytes, numbered to tell them apart."""
    body = bytes(32) + tag if tag else bytes(2) + bytes([mark % 250]) * 40
    return (b"\xff\xfb\x90\x00" + body).ljust(417, b"\0")


class SplitTest(unittest.TestCase):
    def test_tags_and_summary_frame_are_left_out(self):
        tag = b"ID3\x03\x00\x00" + bytes([0, 0, 0, 20]) + bytes(20)
        data = tag + frame(tag=b"Info") + frame(1) + frame(2) + b"TAG" + bytes(125)
        frames, rate = read_frames(data)
        self.assertEqual((frames, rate), ([frame(1), frame(2)], 44100))

    def test_every_frame_lands_in_one_song(self):
        frames = [frame(i) for i in range(200)]
        songs = split(frames, 44100, [1.0, 2.5])
        self.assertEqual([len(song) for song in songs], [38, 58, 104])
        self.assertEqual(sum(songs, []), frames)

    def test_frames_borrowing_from_before_the_cut_are_silenced(self):
        def borrowing(back):
            """A frame whose sound starts `back` bytes before it."""
            side = bytes([back >> 1, (back & 1) << 7]) + bytes([7]) * 30
            return (b"\xff\xfb\x90\x00" + side).ljust(417, b"\x05")

        first, second, third = silence_orphans([borrowing(100), borrowing(500), borrowing(500)])
        self.assertEqual(first[4:36], bytes(32))  # nothing before it to borrow from
        self.assertEqual(first[36:], borrowing(100)[36:])  # its bytes are still there to lend
        self.assertEqual((second[4] << 1 | second[5] >> 7), 381)  # carries all there is
        self.assertEqual(second[6:36], bytes(30))  # and plays nothing
        self.assertEqual(third, borrowing(500))  # 762 bytes lie before it

    def test_cuts_outside_the_file_are_refused(self):
        frames = [frame(i) for i in range(100)]
        for times in ([10.0], [2.0, 1.0]):
            with self.assertRaises(ValueError):
                split(frames, 44100, times)

    def test_times(self):
        self.assertEqual(seconds("1:35.5"), 95.5)
        self.assertEqual(seconds("95.5"), 95.5)


if __name__ == "__main__":
    unittest.main()
