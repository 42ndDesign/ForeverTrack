-- Smoke tests: load ForeverTrack.lua against the fake client in tests/wow.lua
-- and run the main scenarios. Any Lua error in the addon fails the run.
-- Run from the repo root: lua tests/run.lua

local say = print -- the fake client replaces print to capture the addon's chat
local W = dofile("tests/wow.lua")

local passed, failed = 0, 0
local function test(name, fn)
  local ok, err = pcall(fn)
  if ok then
    passed = passed + 1
    say("ok   " .. name)
  else
    failed = failed + 1
    say("FAIL " .. name .. "\n     " .. tostring(err))
  end
end

local function eq(actual, expected, what)
  if actual ~= expected then
    error(("%s: expected %s, got %s"):format(what, tostring(expected), tostring(actual)), 2)
  end
end

local GATHERING = function()
  return {
    { name = "Find Minerals", spellID = 2580 },
    { name = "Find Treasure", spellID = 2481 },
    { name = "Flight Master" },
  }
end

local CAT = 3

local function druid()
  local list = GATHERING()
  list[#list + 1] = { name = "Find Herbs", spellID = 2383 }
  list[#list + 1] = { name = "Track Humanoids", spellID = 5225, form = CAT }
  W.reset { class = "DRUID", trackings = list }
  W.load()
  W.login()
  ForeverTrackDB.want["spell:5225"] = true
end

local function hunter()
  local list = GATHERING()
  list[#list + 1] = { name = "Track Beasts", spellID = 1494, hunter = true }
  list[#list + 1] = { name = "Track Humanoids", spellID = 19883, hunter = true }
  list[#list + 1] = { name = "Track Undead", spellID = 19884, hunter = true }
  W.reset { class = "HUNTER", trackings = list }
  W.load()
  W.login()
end

---------------------------------------------------------------------------
test("login turns default gathering trackings on, one GCD apart", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.login()
  eq(W.tracking("Find Minerals").active, true, "Find Minerals")
  eq(W.tracking("Find Treasure").active, true, "Find Treasure")
  eq(W.tracking("Flight Master").active, nil, "Flight Master (not ticked)")
  eq(W.state.failedCasts, 0, "casts refused by the GCD")
end)

test("a tracking turned off by hand stays off until zoning", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.login()
  W.tracking("Find Treasure").active = false
  W.fire("MINIMAP_UPDATE_TRACKING")
  W.advance(10)
  eq(W.tracking("Find Treasure").active, false, "Find Treasure after manual off")
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(10)
  eq(W.tracking("Find Treasure").active, true, "Find Treasure after zoning")
end)

test("nothing is cast in combat", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.setCombat(true)
  W.fire("PLAYER_ENTERING_WORLD")
  W.advance(15)
  eq(W.state.casts, 0, "casts in combat")
  W.setCombat(false)
end)

test("druid: shifting to Cat Form turns Track Humanoids on after the shift's GCD", function()
  druid()
  local before = W.state.casts
  W.shift(CAT)
  W.advance(5)
  eq(W.tracking("Track Humanoids").active, true, "Track Humanoids")
  eq(W.state.casts, before + 1, "casts")
  eq(W.state.failedCasts, 0, "casts refused by the GCD")
end)

test("druid: no cast when Track Humanoids is already on", function()
  druid()
  W.tracking("Track Humanoids").active = true
  local before = W.state.casts
  W.shift(CAT)
  W.advance(5)
  eq(W.state.casts, before, "casts")
end)

test("druid: no cast when stealthed right after the shift", function()
  druid()
  W.shift(CAT)
  W.state.stealthed = true
  W.advance(5)
  eq(W.tracking("Track Humanoids").active, nil, "Track Humanoids")
end)

test("druid: no cast when shifting in combat", function()
  druid()
  W.setCombat(true)
  W.shift(CAT)
  W.advance(5)
  eq(W.tracking("Track Humanoids").active, nil, "Track Humanoids")
  W.setCombat(false)
end)

test("druid: /ftrack form turns the option off", function()
  druid()
  W.slash("form")
  eq(ForeverTrackDB.formEnable, false, "formEnable")
  W.shift(CAT)
  W.advance(5)
  eq(W.tracking("Track Humanoids").active, nil, "Track Humanoids")
end)

test("druid: shifting back to caster form is harmless", function()
  druid()
  W.shift(CAT)
  W.advance(5)
  W.shift(0)
  W.advance(5)
  eq(W.state.failedCasts, 0, "casts refused by the GCD")
end)

test("other classes: a stance change casts nothing", function()
  local list = GATHERING()
  list[#list + 1] = { name = "Stance Thing", spellID = 99999, form = 2 }
  W.reset { class = "WARRIOR", trackings = list }
  W.load()
  W.login()
  ForeverTrackDB.want["spell:99999"] = true
  local before = W.state.casts
  W.shift(2)
  W.advance(5)
  eq(W.state.casts, before, "casts")
end)

test("hunter: Hunter's Mark on a beast switches to Track Beasts after the Mark's GCD", function()
  hunter()
  W.state.target = { type = "Beast" }
  W.cast(1130)
  W.advance(5)
  eq(W.tracking("Track Beasts").active, true, "Track Beasts")
  eq(W.state.failedCasts, 0, "casts refused by the GCD")
end)

test("hunter: marking a humanoid switches away from Track Beasts", function()
  hunter()
  W.state.target = { type = "Beast" }
  W.cast(1130)
  W.advance(5)
  W.state.target = { type = "Humanoid" }
  W.cast(1130)
  W.advance(5)
  eq(W.tracking("Track Humanoids").active, true, "Track Humanoids")
  eq(W.tracking("Track Beasts").active, false, "Track Beasts")
end)

test("every slash command and the options panel run without errors", function()
  for _, class in ipairs { "HUNTER", "DRUID", "WARRIOR" } do
    W.reset { class = class, trackings = GATHERING() }
    W.load()
    W.login()
    for _, cmd in ipairs { "", "list", "toggle 1", "toggle minerals", "toggle nosuch", "on",
        "auto", "auto", "reminder", "reminder", "pvp", "pvp", "mark", "markcombat",
        "match", "form", "debug", "debug", "help" } do
      W.slash(cmd)
      W.advance(3)
    end
    assert(W.panel, "options panel was not registered")
    W.panel:GetScript("OnShow")(W.panel)
  end
end)

say(("\n%d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
