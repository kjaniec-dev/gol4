# GOL4 — G1 foundation
# Headless tests need only LuaJIT. `make run` needs LÖVE 11.5.

LUA  ?= luajit
LOVE ?= love

.PHONY: test check lint syntax run smoke shots shots-g5 gif-g5 evidence-g5 gif-tackle evidence-tackle \
	probe-rescue moments-rescue probe-profiles clean

## Run the headless deterministic test suite
test:
	$(LUA) tests/run.lua

## Syntax-check every Lua file (cross-platform, no execution)
syntax:
	$(LUA) tools/syntax_check.lua

## Lint (luacheck if installed) + syntax check
lint: syntax
	@if command -v luacheck >/dev/null 2>&1; then \
		luacheck .; \
	else \
		echo "luacheck not installed; skipping lint (syntax check ran)"; \
	fi

## Full local gate: lint + tests
check: lint test

## Launch the game (requires LÖVE 11.5)
run:
	$(LOVE) .

## Headless capture of the canonical smoke scenarios (CI hash sources):
## G1 foundation + G4 ball + G5 match runtime smokes.
smoke:
	@mkdir -p build
	$(LUA) tools/replay.lua --scenario src/smoke.lua \
		--out build/gol4_smoke.jsonl --hash build/hash_headless.txt
	$(LUA) tools/replay.lua --scenario src/smoke_g4.lua \
		--out build/gol4_smoke_g4.jsonl --hash build/hash_headless_g4.txt
	$(LUA) tools/replay.lua --scenario src/smoke_g5.lua \
		--out build/gol4_smoke_g5.jsonl --hash build/hash_headless_g5.txt

## Render screenshot evidence (requires LÖVE 11.5 + an X server / xvfb):
## G2 framing + G3 movement + G4 ball scenarios (tools/shots.lua).
shots:
	@mkdir -p build/shots
	GOL4_SHOTS_OUT=$(CURDIR)/build/shots $(LOVE) . --shots

## G5 match evidence: screenshots + gameplay GIF, assembled into docs/evidence/g5.
shots-g5:
	@mkdir -p build/shots
	GOL4_SHOTS_OUT=$(CURDIR)/build/shots $(LOVE) . --g5shots

gif-g5:
	@mkdir -p build/gif_g5
	GOL4_GIF_OUT=$(CURDIR)/build/gif_g5 $(LOVE) . --g5gif

evidence-g5: shots-g5 gif-g5
	python3 tools/make_evidence_g5.py

## G5 F-07 tackling evidence: miss + steal GIF against moving AI carriers.
gif-tackle:
	@mkdir -p build/gif_tackle
	GOL4_GIF_OUT=$(CURDIR)/build/gif_tackle $(LOVE) . --tacklegif

evidence-tackle: gif-tackle
	python3 tools/make_evidence_tackle.py

## G5 gameplay rescue: playability probe (8 full matches, scripted intentional
## player) and the headless moment finder for the native evidence capture.
## Baseline comparison: GOL4_ROOT=<baseline checkout> luajit tools/rescue_probe.lua
probe-rescue:
	$(LUA) tools/rescue_probe.lua

moments-rescue:
	$(LUA) tools/rescue_moments.lua 20261214 4700

## G5 slow-arcade spike: profile comparison (12 full matches per line, identical
## seeds and input policies). Other policies: team:<delay>, solo:<delay>, sharp.
probe-profiles:
	@for p in classic balanced fast; do for c in auto captain; do \
		$(LUA) tools/profile_probe.lua $$p $$c casual 12 || exit 1; \
		$(LUA) tools/profile_probe.lua $$p $$c good 12 || exit 1; done; done

clean:
	rm -rf build