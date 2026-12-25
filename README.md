# Shake Your Booty

A camera-driven rhythm fitness game. See [PLAN.md](PLAN.md). Current state: all five milestones are built. Playing with your body, hands-free, has so far been tested with a fake figure and a scripted player only.

## Screenshots

Taken with the fake figure in place of the camera; the moves and scores are made up.

![Playing: the 3D track, the card of the next move, the verdict, the combo count and the neon figure that copies you](docs/screenshots/play.png)

| | |
|---|---|
| ![The menu](docs/screenshots/menu.png) | ![The moves, shown while you get into place](docs/screenshots/get-ready.png) |
| The menu | Every move, shown while you get into place |
| ![The results](docs/screenshots/results.png) | |
| The results | |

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

The game opens in full screen. Allow camera access when macOS asks. Step back until your shoulders and hips show, with room below your hips to squat. A neon silhouette in the corner copies you, with a short trail of light behind what moves: pink for the first player, blue for the second, and amber while the camera is not ready.

The menu has six lines:

| Line | What it does |
|---|---|
| Start | Plays, from the chosen song on |
| Players | 1 or [2](#two-players) |
| Level | easy, medium or hard |
| Music | The first song to play |
| Language | English, French or Spanish |
| Exit | Quits |

| In the menu | Raise | Key |
|---|---|---|
| Go to the next line | your right hand | Up, Down |
| Change the players, level, music or language | your left hand | Left, Right |
| Choose: quit on "Exit", else play | both hands | Enter |

Hold a hand up for a second, and lower it before the next choice. A yellow bar at the bottom fills as you hold. When the music is about to start, lower your arms and hold still for 3 s. Players, level, music and language are remembered. Song names stay as written in `charts/titles.json`, and the tracker screen is in English only.

Make each move as its shape reaches the white line:

| On the track | What to do |
|---|---|
| Blue arrow up | Jump |
| Pink arrow down | Squat |
| Orange glove, on the left | Punch with your left arm, towards the camera |
| Purple glove, on the right | Punch with your right arm, towards the camera |
| Teal strip with arrowheads | Run on the spot while it crosses the line |

For a punch, start with your fists low in front of you or by your shoulders, then send one quickly towards the camera at shoulder height, and bring it back. Run with a bounce: the camera reads it from your shoulders and hips. Jumps, squats and punches are perfect within 150 ms, good within 350 ms, and a jump may be another 250 ms late, because the camera sees it only once you leave the ground, after your knees have bent; the verdict shows about a second later, because a jump is only sure once you land. A run is scored by how much of it you spent running. On hard, moves come about twice as close together as on medium. If you leave the picture, the music waits for you. The songs of the mix follow one another.

A combo of 5, 10, 20 and 40 moves in a row earns a message, louder each time: from 20 the background flashes to the beat, and 40 brings confetti and a mirror ball. Past 40 there is one every 20 moves, and losing a combo of 10 or more gets a "Keep going!". From 20, a crowd cheers too.

Each song of the mix has its own colours behind the track, and the longer the combo, the livelier the background: brighter and more spotlights, more lit windows. The crowd is a public domain (CC0) recording; see [its source](game/sounds/CREDITS.md).

**To stop,** hold both hands up for 3 s during a song. The results show each song played, how many moves were perfect, good and missed, and the share you hit of each kind. They also come up after the last song of the mix. Raise both hands to get back to the menu.

On the keyboard, Space pauses, N skips to the next song, and Escape goes back to the menu without results. K switches to playing with keys: Up for a jump, Down for a squat, Left and Right for punches, R held down to run. `-- --keyboard` leaves the camera off altogether, and `-- --flat` brings back the flat track. Cmd+Q quits from any screen.

### Two players

Choose 2 on the "Players" line, then stand side by side, far enough back for both. Player 1 is the one on the left. Each player has a lane, a next-move card, a score and a combo count, and the two get the same moves. Each of you is calibrated separately, and the music waits if either of you leaves the picture. Either player's raised hands work the menu and stop a song. The results show both, side by side.

With the keyboard, player 1 uses W, A, S, D (where they are on a QWERTY keyboard) and E to run, and player 2 the arrows and Enter to run. The timing test is for one player.

The camera has not yet been tried with two real people.

### Timing test

Press T in the menu and jump on each of the eight clicks. The game measures how late it sees your jumps, camera and speakers included, and corrects for it from then on. Do it once, and again if you change speakers or headphones.

Godot's log (`logs/godot.log`, beside `tracker.log`) lists each move the camera saw in a song with how far it was from when it was asked for, and each move asked for with its verdict.

If moves are missed, play with `make record-play`: the tracker then also saves your body points, with what each song asked for, in `tracker/recordings/plays/` (kept out of git, about 2 MB a minute for each player, never any video). Replaying them shows what the camera saw.

## Camera tracker screen

```bash
open -n -a Godot --args --path "$PWD/game" -- --tracker
```

This screen shows what the tracker detects, without music. Stand so that your shoulders and hips show, with room below your hips to squat, and hold still for 3 s. The figure turns green, and each jump, squat, punch or run shows as a large symbol. Feet are not needed. The tracker's log is in `~/Library/Application Support/Godot/app_userdata/Warmup/tracker.log`.

`make duo` tries the tracker with two players, standing side by side. Each gets a numbered figure, their own move symbols and a count of their moves, and the bottom of the screen shows how many pictures a second the tracker handles. Player 1 is the one on the left.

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

A chart can be edited by hand. Each event is a move, `t` is its time in seconds, and `dur` how long to run. The moves are `jump`, `squat`, `punch_left`, `punch_right` and `run`. `offset_s` is added to every `t`: raise it if all moves come early. `bars`, when each bar starts, only draws the lines across the track and may be left out. `~` in `song` is your home folder.

If `beat_this` fails, `librosa` is used instead, after `uv sync --group fallback`. It finds beats but not bar starts, so bars are assumed to be 4 beats from the first one.

## Record a session

This takes about 5 minutes: jumps, squats, left and right punches ("Left!", "Right!"), five short runs, standing still and a few look-alikes. Turn the volume up, then from the repository root:

```bash
make record
```

Step back and follow the spoken calls, one move for each call. The body points (no video) are saved in `tracker/recordings/`, which git ignores. Score a session against the milestone targets with:

`make record-jumps` records a two-minute session of jumps only, alone, in quick succession and after other moves, to find why some are missed. `make record-jumps PLAYERS=2` records two players at once, a file each.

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
