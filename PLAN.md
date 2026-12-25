# Shake Your Booty: camera-driven rhythm fitness game

A song plays, a track scrolls toward a hit line (as in Guitar Hero) with symbols for **jump**, **squat**, **left punch**, **right punch**, **run**, and the laptop camera checks that you do them in time.

**Changed 2026-12-24:** the "stand still" move is gone, and on hard a move may also start on a half bar, about 1 s after the last one (1.5 s or more between a jump and a squat). The milestone notes below describe the game as it was then.

## Starting point

| Item | Found on this Mac |
|---|---|
| Hardware | Apple M2, macOS 27.3 |
| Engine | Godot 4.8 stable, with camera entitlement and usage description |
| Tools | `uv`, Python 3.12 (no `ffmpeg`) |
| Music | `assets/warmup_music.mp3`, a 41 min warm-up mix, cut into 13 songs in `assets/songs/` (git-ignored) |

## Architecture

```
song.mp3 ──> analyze (Python, run once per song) ──> chart.json ──┐
                                                                 v
webcam ──> tracker (Python + MediaPipe) ── UDP on 127.0.0.1 ──> game (Godot 4.8)
```

Three parts, each testable alone.

**Why pose tracking runs in Python, not inside Godot.** MediaPipe ships a ready wheel for Apple Silicon, and detection logic is quick to tune and unit-test there. The Godot plugin for MediaPipe (GDMP) was considered: the newest asset library release found targets Godot 4.4, and its macOS pose support is unconfirmed. It can be revisited if a single self-contained app matters later.

## Layout

```
warmup/
  tracker/   camera capture, pose model, move detection, tests
  analyze/   MP3 -> chart.json
  game/      Godot project
  charts/    generated, hand-editable
  models/    pose model file (git-ignored)
```

Audio files are never committed. The game loads it from its path with `AudioStreamMP3.load_from_file`.

## 1. Tracker

- MediaPipe **Pose Landmarker** (Tasks API), 33 body points, about 30 fps. Start with the `full` model and drop to `lite` if it lags.
- **Calibration:** stand still for 3 s. Record shoulder height, hip height and torso length. All thresholds are in torso lengths, so they do not depend on your height or distance.
- **Feet are not used.** They do not fit in the frame here, so moves are read from the shoulders and hips. Details are under [Milestone 1](#milestone-1-move-detection).

| Move | Rule (starting values, to tune) |
|---|---|
| Jump | Shoulders **and** hips rise more than 0.2 quickly, then come back within 0.8 s |
| Squat | Hips drop more than 0.2 and shoulders more than 0.25 |
| Punch | A wrist comes quickly up to shoulder height and well in front of the shoulder, elbow not folded and hand away from the face, read from MediaPipe's 3D points. Both arms at once do not count |
| Run | The body bobs up and down at least 4 times in a row, each 0.04 to 0.25 torso lengths and under 0.45 s |

On a second recording of 2026-12-24, after tuning punches on it: 10 of 10 squats, 10 of 10 jumps, 24 of 24 punches, 5 of 5 runs, no running or move while standing, and 1 false punch during the look-alikes. The thresholds were tuned on that session, so a new one is the real test.

- Smooth the points, and require a return to standing before the same move can fire again.
- Report "not visible" when shoulders or hips are out of frame, instead of guessing.
- Messages to the game, as JSON:

```json
{"type": "pose", "age_ms": 45, "visible": true, "motion": 0.02, "points": []}
{"type": "move", "move": "jump", "age_ms": 52}
```

`age_ms` is the time since the frame was captured, so the game can back-date a move without synchronising clocks.

## 2. Chart generator

- Find beats and bar starts with `beat_this` (PyTorch). Fallback: `librosa`, which finds beats but not bar starts.
- Estimate song sections from loudness, then assign moves by rule:
  - first 30 s and quiet parts: squats and punches;
  - loud parts: jumps, squats, punches and now and then a run of 2 or 4 bars;
  - moves come in groups of one or two of a kind, the next kind picked at random, so nothing comes three times in a row;
  - at least 2 beats between moves.
- Difficulty (easy, medium, hard) changes the spacing. A fixed random seed gives the same chart every time.

```json
{"song": "...", "offset_s": 0.0, "events": [
  {"t": 32.10, "move": "squat"},
  {"t": 36.10, "move": "run", "dur": 4.0}
]}
```

## 3. Game (Godot 4.8)

- **Track:** one lane, since moves come one at a time. Large icons (up arrow, down arrow, gloves, arrowheads), readable from 3 m.
- **Sync:** note positions come from the audio clock, never from frame deltas or tweens: `get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()`.
- **Scoring:** Perfect within ±150 ms, Good within ±350 ms, otherwise Miss. A run is scored by the share of it spent running (70 % perfect, 40 % good, after 1.2 s to get going). A jump is timed when the rise passes its threshold, a squat when it passes the depth threshold. Both moves are confirmed late (a jump on landing, a squat after 0.6 s), so the game waits 1 s past the window before calling a miss.
- **Screens:** song choice, framing and calibration, play, results.
- **Feedback:** a stick figure drawn from the tracked points, so no video is streamed.
- **Latency setting:** a short "jump on the click" test sets an offset for camera and speaker delay.
- The game starts the tracker (`OS.create_process`) and stops it on exit.

## Milestones

| # | Deliverable | Done when |
|---|---|---|
| 0 | Camera and pose spike, also launched from Godot | Stick figure at 25 fps or more, camera permission works |
| 1 | Move detection from shoulders and hips, with recorded sessions replayed in tests | See [Milestone 1](#milestone-1-move-detection) |
| 2 | Chart generator | Clicks added at the detected beats sound on the beat for the whole test song |
| 3 | Scrolling track with audio, played with the keyboard | Notes cross the line on the beat, start to end |
| 4 | Tracker connected, calibration, scoring | A full song is playable with the body only |
| 5 | Polish: difficulty, raise both hands to start, results, README | Playable without touching the keyboard after launch |

**Milestone 0, 2026-12-24:** done. Started from Godot, the real camera gave 30 poses per second at about 16 ms processing time each. Feet do not fit in the frame, so detection uses shoulders and hips.

**Milestone 2, 2026-12-24:** done. On the test song `beat_this` found 569 beats at 120 per minute, and clicks added at them sounded on the beat from start to end. It marked half bars as bars in the intro and two breaks, so `analyze/` joins those in pairs. Bar starts were not checked by ear.

**Milestone 3, 2026-12-24:** built. All 13 songs of the mix decode in Godot exactly 12 ms later than in the chart generator, which the game subtracts. Muted autoplay of one minute kept the song clock within 7 ms of the computer's. Whether notes cross the line on the beat still has to be judged by eye and ear.

**Milestone 4, 2026-12-24:** built. Choosing a song recalibrates, moves are back-dated by their age and by the offset from a jump-on-the-click test, and "still" is scored by the share of the hold spent still (80 % perfect, 60 % good, after half a second to settle). The music pauses while the player is out of view. Tested with a scripted player and with the tracker's fake figure. Still to do: play a full song with the body.

**Milestone 5, 2026-12-24:** built. The game opens in full screen. Raised hands work the menus: both to choose, right for the next song, left for the difficulty, both held 3 s to stop a session, and "Quit" is the last entry of the song list. A results screen lists the songs played with totals. A hand is up when the wrist is above the nose or the elbow above the shoulder; replaying the milestone 1 recording, only the "raise both arms" calls triggered it, and move scores did not change. Still to do: a hands-free run by a person.

Milestones 0 and 1 carry the most risk, so they come first. Milestones 2 and 3 do not depend on them.

## Milestone 1: move detection

Without feet, a jump looks much like any other quick upward movement, so jumps will be less reliable than squats.

### Signals

Two points: the middle of the shoulders and the middle of the hips. Each is measured against its calibrated standing height, in torso lengths.

### Guards against false jumps

| Look-alike | Guard |
|---|---|
| Standing up fast from a squat | The rise must go clearly above standing height |
| Raising the arms or straightening the back | Shoulders and hips must both rise |
| Rising on your toes | The rise must be fast |
| Stepping toward or away from the camera | Ignore the movement if torso length changes by more than 15 % |

A jump usually starts with a knee bend as deep as a squat, so it need not start from standing. A squat is therefore reported only if no jump follows within 0.6 s, and the knee bend on landing is ignored.

Waiting for the landing before reporting a jump removes many false ones. `age_ms` still dates the jump to when the rise passed the threshold, so scoring does not suffer from the wait.

The baseline readjusts slowly while you stand still, to follow you if you drift.

### Steps

1. **Framing.** "Ready" means shoulders and hips are visible, with at least 0.7 torso lengths of frame below the hips to squat into. Confirm this at your playing distance before going further.
2. **Calibration** in the tracker, with its progress shown in the game.
3. **Recorder.** The tracker calls each move aloud (macOS `say`) and saves the body points with the time of each call, so recordings label themselves. No video is saved. It is started from the game, which already has camera access.
4. **One recording session:** 20 jumps, 20 squats, 30 s of standing, then look-alikes: rise on your toes, bend over, raise both arms, step forward and back.
5. **`detector.py`**, independent of the camera, tested on the fake figure and by replaying the recordings. Recordings show your body movements, so they stay out of git.
6. **Live check:** the game shows each detected move in large symbols.

**State on 2026-12-24:** done. On one recorded session, after tuning: 19 of 20 squat calls, 20 of 20 jump calls, no false move while standing, no false jump during the look-alikes. The one miss was a squat call answered with jumps. The thresholds were tuned on that same session, so a new one is the real test.

### Done when

| Check | Target |
|---|---|
| Squats detected | 19 of 20 or more |
| Jumps detected | 17 of 20 or more |
| False moves in 30 s of standing | none |
| False jumps during the look-alikes | 2 at most |

If jumps stay below target after tuning, the game scores them leniently (wider window or no miss penalty) and charts use fewer of them.

## Risks

| Risk | Answer |
|---|---|
| Jumps read from shoulders and hips only are less reliable | Guards and confirmation on landing (milestone 1); lenient jump scoring if needed |
| Hips leave the frame during a squat | Require room below the hips before starting |
| Delay between movement and detection | Back-date with `age_ms`, add the latency setting, keep timing windows generous |
| Jumping shakes the laptop | Use a sturdy table; let the baseline readjust slowly while standing |
| MediaPipe sends usage metrics to Google, with no documented off switch | The tracker runs in a sandbox with outgoing network limited to this machine |
| Bluetooth headphones add delay | Covered by the latency setting; test with speakers first |
| Beat detection drifts or picks half tempo | Verify with the click test; `offset_s` and the JSON can be edited by hand |

## Setup needed at milestone 0

- A Python 3.12 environment managed by `uv`, with `mediapipe`, `opencv-contrib-python` and `numpy`; `torch` and `beat-this` arrive at milestone 2.
- Two model downloads: the MediaPipe pose model and the `beat_this` checkpoint.
- Camera permission for Terminal and Godot.

## 3D track

A highway running into the distance, as in Guitar Hero, in place of the flat lane. Built; not yet played by a person. `-- --flat` still shows the flat lane.

### Choices

- **Real 3D**, drawn in the window itself behind the 2D score, verdicts and stick figure, so it is sharp at full resolution. It takes the `events` the flat track was given, so judging, timing and hands-free controls did not change.
- **One lane**, to keep the eyes on one spot.
- **Notes stand upright**, facing the camera: shapes lying flat on the highway would be squashed by perspective and hard to read from 3 m.
- Position comes from the song clock: distance to the hit line is `(t - now) * speed`.
- Bright unshaded materials, with no reliance on screen effects such as glow.
- A chart's `bars`, when each bar starts, draws the lines across the highway: wide on the bar, thin on the beats between.

### Still to check

| What | How |
|---|---|
| Jump and squat told apart at 3 m; the far notes are small | Play a song |
| Frame rates with the camera running | Play a song, then read `tracker.log`. Without the camera the game held more than 60 fps, using about a tenth of one core more than the flat lane |
| Camera angle and look-ahead (5 s) | Play a song |

## Not in the first version

More moves (lunges, side steps, arm raises), more than two players, an in-game chart editor, mobile or web builds.

## Next version: a more appealing game

Planned 2026-12-25. Milestone 12 is built, the rest is not. The order puts fairness first, then reasons to come back, then variety and looks.

| # | Deliverable | Effort | Done when |
|---|---|---|---|
| 6 | Fair punches | Small to medium | A recorded game has at most one real punch marked missed |
| 7 | Stars, best scores and a winner | Small | A song ends with stars, and "New record!" when you beat your best |
| 8 | Workout log | Small to medium | The results screen shows today's totals and the days in a row |
| 9 | Sessions with a warm-up and a cool-down | Medium | A short, a medium and a full session can be chosen, each ending gently |
| 10 | New moves: dodge and hands up | Large | 9 of 10 of each detected in a recorded game, with no false dodge |
| 11 | Team mode | Small | Two players share one combo |
| 12 | Spectacle | Medium | A neon silhouette copies you, each song has its own colours, the crowd cheers |

Milestones 7, 8, 11 and 12 do not depend on the camera work and can be taken in any order.

### 6. Fair punches

The game of 2026-12-25 at 10:59 marked 8 punches as missed. It is saved in `tracker/recordings/plays/`.

1. Replay it and sort the misses: not thrown, thrown but not seen, or seen but outside the time window.
2. Change only what the replay shows to be wrong, in `detector.py` or `judge.gd`.
3. Check every recording for new false punches, then play one game.

### 7. Stars, best scores and a winner

- **Stars** from the share of points, a perfect counting 1 and a good 0.5: 5 stars from 95 %, 4 from 85 %, 3 from 70 %, 2 from 50 %, else 1.
- **Best score** for each song and level, in `user://scores.cfg`. Camera and keyboard are kept apart.
- **Two players:** bests are kept by place (left or right), since the game does not know who stands there. The song ends by naming the winner, or a draw.
- Shown in the break between two songs and in `results_view.gd`. A skipped song sets no record.

### 8. Workout log

- One line for each session in `user://log.jsonl`: date, minutes of music played with the camera, and jumps, squats, punches and seconds of running that counted.
- The results screen adds today's totals and the number of days in a row.
- It stays on this Mac. Keyboard play is not logged.
- The counts are of moves the camera saw, so they are only as good as milestone 6.

### 9. Sessions with a warm-up and a cool-down

The mix already builds up and winds down, from "01 Arrival" through "08 Peak" to "13 Slow Finish". Songs are kept whole.

| Session | Songs | About |
|---|---|---|
| Short | 01, 06, 13 | 8 min |
| Medium | 01, 03, 05, 08, 13 | 16 min |
| Full | all 13 | 40 min |

- A new menu line, "Session". Choosing a single song stays possible.
- Cool-down songs get gentle charts: `make_chart.py` gains an option for squats and punches only, at the calm pace (`chart.py`).

### 10. New moves: dodge and hands up

| Move | How the camera sees it | On the track |
|---|---|---|
| Dodge left or right | Shoulders and hips shift sideways from where you were calibrated, then come back | A wall over half the lane |
| Hands up | Both hands raised, as the menus already read them | A bar with two hands, in loud parts |

1. Show each move's look on the track, with keys for keyboard play.
2. Record a game for each, then set the thresholds on the recordings, as for jumps.
3. Add the moves to the charts only once they are detected reliably.

Risks:
- In two-player mode a dodge may bring the players close enough to swap places (`seats.py`).
- You stand near the top of the picture, so raised hands may leave it.
- Holding both hands up for 3 s stops a song, so the move must be short.
- The chart generator knows loud and quiet, not where a chorus is. A chart can be edited by hand for that.

### 11. Team mode

A menu choice with two players: **versus** or **team**. In team mode the combo is shared, a miss by either breaks it, and the messages at 5, 10, 20 and 40 address both.

### 12. Spectacle

- **Neon silhouette** in place of the stick figure, drawn from the same points, one colour for each player, with a light trail. Chosen over a disco dancer, neon tubes and a little robot.
- **Colours for each song** in the backdrop, livelier as the combo grows. The track and the words must stay the brightest things.
- **Crowd cheer** at 20 and 40, under 3 s and quieter than the music. The sound must be one we made or are free to publish, as the repository is public.

Status 2026-12-25: built, and tried with the fake figure and with saved games, not yet in a live game. The cheer is a CC0 recording cut to 2.6 s (`game/sounds/CREDITS.md`), in place of a synthesized one. The tracker screen (`make tracker`) keeps the stick figure, which shows the tracked points as they are.

### Later

Calorie estimates. From a camera and no body weight they would be a rough guess.

### To decide

| Question | Suggestion |
|---|---|
| Should players have names? | Not at first: keep bests by place |
| Are whole songs fine for session lengths? | Yes: 8, 16 and 40 minutes instead of exact times |
