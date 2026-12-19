std = "luajit"
exclude_files = { "build", ".worktrees" }

-- LÖVE runtime files: `love` is provided by the engine.
files["main.lua"].globals = { "love" }
files["conf.lua"].globals = { "love" }
files["src/render"].read_globals = { "love" }
files["src/scenes"].read_globals = { "love" }
files["src/input/mapping.lua"].read_globals = { "love" }
files["src/audio"].read_globals = { "love" }
-- Rescue capture driver: a LÖVE game directory that stubs love.* callbacks.
files["tools/capture"].globals = { "love" }

-- Emulator scripting scaffolds run inside FCEUX/Mesen, not LuaJIT.
files["tools/emulator"] = {
  read_globals = { "emu", "joypad", "memory", "gui" },
}