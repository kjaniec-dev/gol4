# GOL4 — G1 foundation
# Headless tests need only LuaJIT. `make run` needs LÖVE 11.5.

LUA  ?= luajit
LOVE ?= love

.PHONY: test check lint syntax run smoke shots clean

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
## G1 foundation smoke + G4 runtime smoke (ball actions + possession).
smoke:
	@mkdir -p build
	$(LUA) tools/replay.lua --scenario src/smoke.lua \
		--out build/gol4_smoke.jsonl --hash build/hash_headless.txt
	$(LUA) tools/replay.lua --scenario src/smoke_g4.lua \
		--out build/gol4_smoke_g4.jsonl --hash build/hash_headless_g4.txt

## Render screenshot evidence (requires LÖVE 11.5 + an X server / xvfb):
## G2 framing + G3 movement + G4 ball scenarios (tools/shots.lua).
shots:
	@mkdir -p build/shots
	GOL4_SHOTS_OUT=$(CURDIR)/build/shots $(LOVE) . --shots

clean:
	rm -rf build