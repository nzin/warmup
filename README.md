# Warmup

A camera-driven rhythm fitness game. See [PLAN.md](PLAN.md). Current state: you play the charts in front of the camera (milestone 4), so far tested with a fake figure and a scripted player only.

## Setup

Needs Godot 4.8 and `uv`, on macOS.

```bash
cd tracker && uv sync
```

```bash
mkdir -p models && curl -fsS -o models/pose_landmarker_full.task https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_full/float16/latest/pose_landmarker_full.task
```

Run the second command from the repository root.

## Play

After cutting [the music](#the-music), from the repository root:

```bash
open -n -a Godot --args --path "$PWD/game"
```

Allow camera access when macOS asks. Pick a song with Up and Down, a difficulty with Left and Right, and press Enter. Then step back until your shoulders and hips show, with room below your hips to squat, and hold still for 3 s. The music starts by itself.

Jump or squat as each shape reaches the line, and stand still while a "still" bar crosses it. Perfect is within 150 ms, good within 350 ms; the verdict shows about a second later, because a jump is only sure once you land. A "still" bar is scored by how much of it you spent still. If you leave the picture, the music waits for you. The songs of the mix follow one another.

Space pauses, N skips to the next song, Escape goes back. K switches to the keyboard: Up for a jump, Down for a squat, nothing for "still". `-- --keyboard` leaves the camera off altogether.

### Timing test

Press T in the song list and jump on each of the eight clicks. The game measures how late it sees your jumps, camera and speakers included, and corrects for it from then on. Do it once, and again if you change speakers or headphones.

## Camera tracker screen

```bash
open -n -a Godot --args --path "$PWD/game" -- --tracker
```

This screen shows what the tracker detects, without music. Stand so that your shoulders and hips show, with room below your hips to squat, and hold still for 3 s. The figure turns green, and each jump, squat or still stance shows as a large symbol. Feet are not needed. The tracker's log is in `~/Library/Application Support/Godot/app_userdata/Warmup/tracker.log`.

Add `--synthetic` after `--tracker`, or on its own for the game, to use a fake figure instead of the camera.

To run the tracker on its own, start the game with `-- --tracker --no-launch` and then run `tracker/run.sh`. That needs camera access for your terminal.

## The music

The game's music is `assets/warmup_music.mp3`, cut into 13 songs. Audio is not committed, so put the mix there and cut it, from the repository root:

```bash
(cd analyze && uv run python split_mix.py ../assets/warmup_music.mp3 --at 3:14.6 5:55.55 9:53.9 13:23.65 15:54.6 17:55.55 21:14.2 24:58.1 27:32.45 30:23.3 34:33.65 37:57.15 --out ../assets/songs --name warmup)
```

The charts `charts/warmup-01` to `warmup-13` belong to these songs.

## Make a chart

From the repository root, once:

```bash
(cd analyze && uv sync) && mkdir -p models && curl -fS -o models/beat_this-final0.ckpt https://cloud.cp.jku.at/public.php/dav/files/7ik4RrBKTS273gp/final0.ckpt
```

Then for each song:

```bash
(cd analyze && uv run python make_chart.py ~/Music/song.mp3 --clicks ~/Desktop/clicks.m4a)
```

This writes an easy, a medium and a hard chart in `charts/`, and a copy of the song with a click on every beat (higher on the first beat of a bar) to check by ear. The clicks file contains the song, so it cannot be written inside the repository. Existing charts are kept unless you add `--force`.

A chart can be edited by hand. Each event is a move, `t` is its time in seconds, and `dur` how long to stand still. `offset_s` is added to every `t`: raise it if all moves come early. `~` in `song` is your home folder.

If `beat_this` fails, `librosa` is used instead, after `uv sync --group fallback`. It finds beats but not bar starts, so bars are assumed to be 4 beats from the first one.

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
(cd tracker && uv run python -m unittest discover -s tests)
(cd analyze && uv run python -m unittest discover -s tests)
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game -s tests/run_tests.gd
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game -s tests/play_test.gd
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game -s tests/camera_test.gd
```

## Privacy

Camera frames are processed on this laptop and never saved or sent. Recording saves only the positions of body points. MediaPipe also [reports performance and usage metrics to Google](https://pypi.org/project/mediapipe/) and documents no way to turn that off, so the tracker runs in a macOS sandbox (`tracker/local-only.sb`) that blocks all outgoing traffic except to this machine. `sandbox-exec` is marked deprecated by Apple; if a macOS update removes it, the tracker will not start and this needs another solution.

Starting `tracker/main.py` directly, without `run.sh` or the game, skips the sandbox.
