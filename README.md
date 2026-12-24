# Warmup

A camera-driven rhythm fitness game. See [PLAN.md](PLAN.md). Current state: all five milestones are built. Playing with your body, hands-free, has so far been tested with a fake figure and a scripted player only.

## Setup

Needs Godot 4.8 and `uv`, on macOS. From the repository root, `make setup` runs the two commands below, and `make` runs it for you the first time.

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
make
```

`make keyboard` plays without the camera, `make tracker` shows the tracker screen, and `make help` lists the other targets.

The game opens in full screen. Allow camera access when macOS asks. Step back until your shoulders and hips show, with room below your hips to squat. A small figure at the top right shows what the camera sees.

| In the song list | Raise | Key |
|---|---|---|
| Play the selected song, or quit | both hands | Enter |
| Select the next song, then "Quit" | your right hand | Up, Down |
| Change the difficulty | your left hand | Left, Right |

Hold a hand up for a second, and lower it before the next choice. A yellow bar at the bottom fills as you hold. After you choose a song, lower your arms and hold still for 3 s: the music starts by itself. The difficulty you pick is remembered.

Jump or squat as each shape reaches the line, and stand still while a "still" bar crosses it. Perfect is within 150 ms, good within 350 ms; the verdict shows about a second later, because a jump is only sure once you land. A "still" bar is scored by how much of it you spent still. If you leave the picture, the music waits for you. The songs of the mix follow one another.

**To stop,** hold both hands up for 3 s during a song. The results show each song played, how many moves were perfect, good and missed, and the share of jumps, squats and "still" bars you hit. They also come up after the last song of the mix. Raise both hands to get back to the song list.

On the keyboard, Space pauses, N skips to the next song, and Escape goes back to the list without results. K switches to playing with keys: Up for a jump, Down for a squat, nothing for "still". `-- --keyboard` leaves the camera off altogether. Cmd+Q quits from any screen, and `--windowed` before `--` opens a window instead of the full screen.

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

The charts `charts/warmup-01` to `warmup-13` belong to these songs. The names shown in the game are in `charts/titles.json`: change them there.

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

`make test` runs all of these. Close the game first.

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
