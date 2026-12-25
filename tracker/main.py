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
    parser.add_argument("--synthetic", action="store_true", help="no camera, fake figure")
    parser.add_argument("--parent-pid", type=int, default=0, help="exit when this process does")
    parser.add_argument("--log-file")
    parser.add_argument(
        "--record", nargs="?", const="", help="run the spoken session and save the body points"
    )
    parser.add_argument("--quiet", action="store_true", help="do not speak the calls")
    args = parser.parse_args()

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
        """What the game has asked for since the last frame."""
        while True:
            try:
                data = link.recv(1024, socket.MSG_DONTWAIT)
            except OSError:
                return
            try:
                yield json.loads(data).get("type")
            except (ValueError, AttributeError):
                print("ignored a message:", data[:80])

    def keep_running():
        return parent_alive(args.parent_pid)

    send(status_message("starting"))
    if args.synthetic:
        import synthetic

        source = synthetic.frames()
    else:
        import camera

        source = camera.frames(
            args.camera,
            MODEL,
            lambda: send(status_message("waiting_camera", "Allow camera access if macOS asks")),
            keep_running,
        )

    detector = Detector()
    session = writer = None
    if args.record is not None:
        name = time.strftime("session-%Y%m%d-%H%M%S.jsonl")
        writer = recording.Writer(Path(args.record) if args.record else RECORDINGS / name)
        session = Session()
        print("recording to", writer.path)

    count, since, start = 0, time.monotonic(), time.monotonic()
    try:
        for seq, (points, aspect, captured_at, world) in enumerate(source):
            if not keep_running():
                break
            if "calibrate" in list(commands()):
                detector.recalibrate()
            moves = detector.update(captured_at, points, aspect, world)
            now = time.monotonic()
            send(pose_message(seq, points, aspect, captured_at, now, detector))
            for move in moves:
                send(move_message(move, now))
                print(f"{move.name} at {move.t - start:.2f} s")
            if session:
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
