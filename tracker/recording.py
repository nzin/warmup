"""Recordings are JSON lines of body points and spoken calls. No video is ever saved."""

import json


class Writer:
    def __init__(self, path):
        path.parent.mkdir(parents=True, exist_ok=True)
        self.path = path
        # Line by line: closing the game kills the tracker without warning.
        self._file = open(path, "w", buffering=1)

    def frame(self, t, points, aspect, world=()):
        rounded = [[round(x, 4), round(y, 4), round(v, 2)] for x, y, v in points]
        line = {"t": round(t, 4), "aspect": round(aspect, 4), "points": rounded}
        if world:
            line["world"] = [[round(value, 4) for value in point] for point in world]
        self._write(line)

    def call(self, t, label):
        self._write({"t": round(t, 4), "call": label})

    def _write(self, line):
        self._file.write(json.dumps(line, separators=(",", ":")) + "\n")

    def close(self):
        self._file.close()


def read(path):
    with open(path) as file:
        return [json.loads(line) for line in file if line.strip()]
