# Run "make" to play. "make help" lists the rest.

APP ?= Godot
GODOT ?= /Applications/Godot.app/Contents/MacOS/Godot

MODEL := models/pose_landmarker_full.task
MODEL_URL := https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_full/float16/latest/pose_landmarker_full.task
TRACKER := tracker/.venv/.synced
MIX := assets/warmup_music.mp3
CUTS := 3:14.6 5:55.55 9:53.9 13:23.65 15:54.6 17:55.55 21:14.2 24:58.1 27:32.45 30:23.3 34:33.65 37:57.15

# "open" rather than the binary, so that macOS asks Godot for the camera, not the terminal.
OPEN = open -n -a "$(APP)" --args --path "$(CURDIR)/game"

.PHONY: run keyboard tracker duo record record-jumps record-play setup songs test help

run: setup  ## Play, in full screen, with the camera (default)
	$(OPEN)

keyboard:  ## Play with the arrow keys, without the camera
	$(OPEN) -- --keyboard

tracker: setup  ## Show what the camera tracker detects, without music
	$(OPEN) -- --tracker

duo: setup  ## Try the camera tracker with two players side by side
	$(OPEN) -- --tracker --duo

record: setup  ## Record the body points of a spoken session, to tune the detection
	$(OPEN) -- --record

record-jumps: setup  ## The same for jumps only; PLAYERS=2 records two
	$(OPEN) -- --record --jumps $(if $(filter 2,$(PLAYERS)),--duo)

record-play: setup  ## Play, saving your body points to see why moves are missed
	$(OPEN) -- --record-play

setup: $(TRACKER) $(MODEL)  ## Install the tracker and download its model, if missing

$(TRACKER): tracker/pyproject.toml tracker/uv.lock
	cd tracker && uv sync
	touch $@

$(MODEL):
	mkdir -p $(@D)
	curl -fsS -o $@.part $(MODEL_URL)
	mv $@.part $@

songs: $(MIX)  ## Cut the warm-up mix into its songs
	cd analyze && uv run python split_mix.py ../$(MIX) --at $(CUTS) --out ../assets/songs --name warmup

$(MIX):
	@echo "Put the warm-up mix at $(MIX) first." && false

test: $(TRACKER)  ## Run every test (close the game first)
	cd tracker && uv run python -m unittest discover -s tests
	cd analyze && uv run python -m unittest discover -s tests
	$(GODOT) --headless --path game -s tests/run_tests.gd
	$(GODOT) --headless --path game -s tests/play_test.gd
	$(GODOT) --headless --path game -s tests/camera_test.gd

help:  ## List the targets
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | sed -E 's/:.*## /\t/'
