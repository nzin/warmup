# Warmup

A camera-driven rhythm fitness game. See [PLAN.md](PLAN.md). Current state: milestone 1, move detection, tuned on one recorded session.

## Setup

Needs Godot 4.8 and `uv`, on macOS.

```bash
cd tracker && uv sync
```

```bash
mkdir -p models && curl -fsS -o models/pose_landmarker_full.task https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_full/float16/latest/pose_landmarker_full.task
```

Run the second command from the repository root.

## Run

From the repository root:

```bash
open -n -a Godot --args --path "$PWD/game"
```

The game starts the tracker itself. Allow camera access when macOS asks. Stand so that your shoulders and hips show, with room below your hips to squat, and hold still for 3 s. The figure turns green, and each jump, squat or still stance shows as a large symbol. Feet are not needed. The tracker's log is in `~/Library/Application Support/Godot/app_userdata/Warmup/tracker.log`.

Options go after `--`, for example `--args --path "$PWD/game" -- --synthetic` shows a fake figure without using the camera.

To run the tracker on its own, start the game with `-- --no-launch` and then run `tracker/run.sh`. That needs camera access for your terminal.

## Record a session

This takes about 4 minutes. Turn the volume up, then from the repository root:

```bash
open -n -a Godot --args --path "$PWD/game" -- --record
```

Step back and follow the spoken calls, one move for each call. The body points (no video) are saved in `tracker/recordings/`, which git ignores. Score a session against the milestone targets with:

```bash
cd tracker && uv run python evaluate.py recordings/*.jsonl
```

## Tests

```bash
cd tracker && uv run python -m unittest discover -s tests
```

## Privacy

Camera frames are processed on this laptop and never saved or sent. Recording saves only the positions of body points. MediaPipe also [reports performance and usage metrics to Google](https://pypi.org/project/mediapipe/) and documents no way to turn that off, so the tracker runs in a macOS sandbox (`tracker/local-only.sb`) that blocks all outgoing traffic except to this machine. `sandbox-exec` is marked deprecated by Apple; if a macOS update removes it, the tracker will not start and this needs another solution.

Starting `tracker/main.py` directly, without `run.sh` or the game, skips the sandbox.
