-- GOL4 audio (G5 gameplay rescue). Strictly one-way: audio never feeds the sim.
-- Every sound is ORIGINAL and generated procedurally at startup (no sample
-- files, nothing extracted from any game): short synthesized thumps, noise
-- bursts and a whistle. The final sound pass remains G19.
--
-- Robust by design: with no audio device (CI xvfb, SDL_AUDIODRIVER=dummy) or no
-- love.audio module, init() leaves the bank empty and play() is a no-op.

local audio = {}

local bank = {}
local RATE = 22050

-- Small deterministic noise source (audio only; never touches the sim RNG).
local seed = 12345
local function noise()
  seed = (seed * 1103515245 + 12345) % 2147483648
  return (seed / 1073741824) - 1
end

local function make(dur, gen, vol)
  local n = math.floor(dur * RATE)
  local sd = love.sound.newSoundData(n, RATE, 16, 1)
  local lp = 0
  for i = 0, n - 1 do
    local t = i / RATE
    local v, l = gen(t, lp)
    lp = l or lp
    if v > 1 then v = 1 elseif v < -1 then v = -1 end
    sd:setSample(i, v * (vol or 1))
  end
  return love.audio.newSource(sd, "static")
end

local function thump(f0, f1, dur, decay, nmix, ndecay)
  return function(t, lp)
    local f = f0 + (f1 - f0) * (t / dur)
    local body = math.sin(2 * math.pi * f * t) * math.exp(-t * decay)
    lp = lp + 0.35 * (noise() - lp)
    return body + nmix * lp * math.exp(-t * ndecay), lp
  end
end

local GENERATORS = {
  kick = function() return make(0.08, thump(170, 70, 0.08, 38, 0.5, 70), 0.55) end,
  trap = function() return make(0.05, thump(220, 120, 0.05, 60, 0.3, 90), 0.30) end,
  shot = function() return make(0.16, thump(140, 45, 0.16, 22, 0.9, 30), 0.80) end,
  catch = function() return make(0.10, thump(110, 70, 0.10, 35, 0.6, 40), 0.55) end,
  steal = function() return make(0.07, thump(300, 140, 0.07, 45, 0.4, 60), 0.45) end,
  tackle = function()
    return make(0.18, function(t, lp)
      lp = lp + 0.25 * (noise() - lp)
      return 1.4 * lp * math.exp(-t * 18) + 0.6 * math.sin(2 * math.pi * 80 * t) * math.exp(-t * 25), lp
    end, 0.6)
  end,
  dive = function()
    return make(0.20, function(t, lp)
      lp = lp + 0.12 * (noise() - lp)
      return 1.6 * lp * math.sin(math.pi * t / 0.2), lp
    end, 0.45)
  end,
  switch = function()
    return make(0.035, function(t) return 0.5 * math.sin(2 * math.pi * 1320 * t) * math.exp(-t * 60) end, 0.35)
  end,
  whistle = function()
    return make(0.30, function(t)
      local env = math.min(1, t * 40) * math.min(1, (0.30 - t) * 30)
      return env * math.sin(2 * math.pi * (2750 * t + 4 * math.sin(2 * math.pi * 32 * t)))
    end, 0.22)
  end,
  whistle_long = function()
    return make(0.90, function(t)
      local seg = (t < 0.25) or (t > 0.35 and t < 0.6) or (t > 0.7)
      local env = seg and 1 or 0
      return env * math.sin(2 * math.pi * (2750 * t + 4 * math.sin(2 * math.pi * 32 * t)))
    end, 0.22)
  end,
  goal = function()
    return make(1.8, function(t, lp)
      lp = lp + 0.08 * (noise() - lp)
      local swell = math.min(1, t * 5) * math.exp(-math.max(0, t - 0.5) * 1.6)
      return 3.2 * lp * swell, lp
    end, 0.55)
  end,
}

audio.NAMES = { "kick", "trap", "shot", "catch", "steal", "tackle", "dive", "switch",
  "whistle", "whistle_long", "goal" }

function audio.init()
  bank = {}
  if not (love and love.audio and love.sound) then return end
  local ok = pcall(function()
    for _, name in ipairs(audio.NAMES) do bank[name] = GENERATORS[name]() end
  end)
  if not ok then bank = {} end
end

function audio.play(name)
  local src = bank[name]
  if not src then return end
  pcall(function()
    local s = src:clone()
    s:play()
  end)
end

return audio
