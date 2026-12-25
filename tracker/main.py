"""Pose tracker: sends body points to the game over UDP on 127.0.0.1.

Start it through run.sh or from the game, both of which block the internet for it.
"""

import argparse
import json
import os
import socket
import subprocess
import sys
import time
from pathlib import Path

import recording
from detector import Detector
from messages import move_message, pose_message, status_message
from seats import Seats
from session import Session

DEFAULT_PORT = 9870
MODEL = Path(__file__).resolve().parent.parent / "models" / "pose_landmarker_full.task"
RECORDINGS = Path(__file__).resolve().parent / "recordings"


def parent_alive(pid):
    if not pid:
        return True
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        pass
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=DEFAULT_PORT)
    parser.add_argument("--camera", type=int, default=0)
    parser.add_argument("--players", type=int, choices=(1, 2), default=1)
    parser.add_argument("--synthetic", action="store_true", help="no camera, fake figure")
    parser.add_argument("--parent-pid", type=int, default=0, help="exit when this process does")
    parser.add_argument("--log-file")
    parser.add_argument(
        "--record", nargs="?", const="", help="run the spoken session and save the body points"
    )
    parser.add_argument("--quiet", action="store_true", help="do not speak the calls")
    args = parser.parse_args()
    if args.players > 1 and args.record is not None:
        parser.error("a recording session is for one player")

    if args.log_file:
        log = open(args.log_file, "w")
        os.dup2(log.fileno(), 1)  # also catches messages printed by native libraries
        os.dup2(log.fileno(), 2)
    sys.stdout.reconfigure(line_buffering=True)

    link = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    link.bind(("127.0.0.1", 0))  # the game answers here: this machine only

    def send(message):
        data = json.dumps(message, separators=(",", ":")).encode()
        try:
            link.sendto(data, ("127.0.0.1", args.port))
        except OSError as error:
            print("send failed:", error)

    def commands():
        """What the game has asked for since the last frame: (type, message) pairs."""
        while True:
            try:
                data = link.recv(1024, socket.MSG_DONTWAIT)
            except OSError:
                return
            try:
                message = json.loads(data)
                yield message.get("type"), message
            except (ValueError, AttributeError):
                print("ignored a message:", data[:80])

    def keep_running():
        return parent_alive(args.parent_pid)

    detectors, seats = [], None

    def seat(players):
        """A detector for each player, all starting again."""
        nonlocal seats
        detectors[:] = [Detector() for _ in range(players)]
        seats = Seats() if players == 2 else None

    seat(args.players)

    send(status_message("starting"))
    if args.synthetic:
        import synthetic

        source = synthetic.frames(players=lambda: len(detectors))
    else:
        import camera

        source = camera.frames(
            args.camera,
            MODEL,
            lambda: send(status_message("waiting_camera", "Allow camera access if macOS asks")),
            keep_running,
            lambda: len(detectors),
        )

    session = writer = None
    if args.record is not None:
        name = time.strftime("session-%Y%m%d-%H%M%S.jsonl")
        writer = recording.Writer(Path(args.record) if args.record else RECORDINGS / name)
        session = Session()
        print("recording to", writer.path)

    count, since, start = 0, time.monotonic(), time.monotonic()
    try:
        for seq, (people, aspect, captured_at) in enumerate(source):
            if not keep_running():
                break
            for kind, message in commands():
                if kind == "calibrate":
                    for detector in detectors:
                        detector.recalibrate()
                elif kind == "players" and not writer:  # the game's menu choice
                    count = message.get("count")
                    if count in (1, 2) and count != len(detectors):
                        seat(count)
                        print("players:", count)
            seated = seats.assign(captured_at, people) if seats else people[:1] or [None]
            for player, (detector, person) in enumerate(zip(detectors, seated)):
                points, world = person or ([], [])
                number = player if seats else None
                moves = detector.update(captured_at, points, aspect, world)
                now = time.monotonic()
                send(pose_message(seq, points, aspect, captured_at, now, detector, number))
                for move in moves:
                    send(move_message(move, now, number))
                    who = f"player {player + 1} " if seats else ""
                    print(f"{who}{move.name} at {move.t - start:.2f} s")
            if session:  # one player only: the loop above ran once
                t = captured_at - start
                writer.frame(t, points, aspect, world)
                call = session.step(t, detector.phase, detector.framing)
                if call:
                    label, sentence = call
                    writer.call(t, label)
                    send(status_message("recording", sentence))
                    if not args.quiet:
                        subprocess.Popen(["/usr/bin/say", sentence])
                if session.done(t):
                    send(status_message("recording_done", f"Saved {writer.path.name}"))
                    break
            count += 1
            if now - since >= 5:
                print(f"{count / (now - since):.1f} fps, last {(now - captured_at) * 1000:.0f} ms")
                count, since = 0, now
    except KeyboardInterrupt:
        pass
    except Exception as error:
        send(status_message(getattr(error, "state", "error"), str(error)))
        raise
    finally:
        if writer:
            writer.close()


if __name__ == "__main__":
    main()
