"""The game tells a running tracker how many are playing. Uses the fake figure."""

import json
import socket
import subprocess
import sys
import time
import unittest
from pathlib import Path

MAIN = Path(__file__).resolve().parent.parent / "main.py"


class SwitchingTest(unittest.TestCase):
    def setUp(self):
        self.link = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.link.bind(("127.0.0.1", 0))  # stands in for the game, on a free port
        self.link.settimeout(5)
        self.tracker = subprocess.Popen(
            [sys.executable, str(MAIN), "--synthetic", "--port", str(self.link.getsockname()[1])],
            stdout=subprocess.DEVNULL,
        )

    def tearDown(self):
        self.tracker.kill()
        self.tracker.wait()
        self.link.close()

    def pose_until(self, wanted):
        """The next pose message that `wanted` accepts, and where it came from."""
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            data, sender = self.link.recvfrom(65536)
            message = json.loads(data)
            if message["type"] == "pose" and wanted(message):
                return message, sender
        self.fail("no such pose")

    def ask(self, players, tracker):
        self.link.sendto(json.dumps({"type": "players", "count": players}).encode(), tracker)

    def test_one_then_two_then_one(self):
        first, tracker = self.pose_until(lambda pose: True)
        self.assertNotIn("player", first)
        self.ask(2, tracker)
        self.pose_until(lambda pose: pose.get("player") == 1)
        self.pose_until(lambda pose: pose.get("player") == 0)
        self.ask(1, tracker)
        self.pose_until(lambda pose: "player" not in pose)
        self.ask(7, tracker)  # not a number of players: ignored
        for _ in range(10):
            self.assertNotIn("player", self.pose_until(lambda pose: True)[0])


if __name__ == "__main__":
    unittest.main()
