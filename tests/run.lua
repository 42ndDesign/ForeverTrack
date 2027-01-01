-- Smoke tests: load ForeverTrack.lua against the fake client in tests/wow.lua
-- and run the main scenarios. Any Lua error in the addon fails the run.
-- Run from the repo root: lua tests/run.lua

local say = print -- the fake client replaces print to capture the addon's chat
local W = dofile("tests/wow.lua")

local passed, failed = 0, 0
local function test(name, fn)
  local ok, err = pcall(fn)
  -- An error the client would report (in a timer, or through the error handler)
  -- fails the test too, unless the test expected it and cleared W.errors.
  if ok and W.errors and #W.errors > 0 then ok, err = false, "Lua error: " .. W.errors[1] end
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
    { name = "Find Minerals", spellID = 2580, group = "gather" },
    { name = "Find Treasure", spellID = 2481 },
    { name = "Flight Master" },
  }
end

local CAT = 3

local function druid()
  local list = GATHERING()
  list[#list + 1] = { name = "Find Herbs", spellID = 2383, group = "gather" }
  list[#list + 1] = { name = "Track Humanoids", spellID = 5225, form = CAT }
  W.reset { class = "DRUID", trackings = list }
  W.load()
  W.login()
  ForeverTrackDB.want["spell:5225"] = true
end

local IMPROVED_TRACKING = 24293

-- talent: false for a hunter without Improved Tracking (default: has it)
local function hunter(talent)
  local list = GATHERING()
  list[#list + 1] = { name = "Track Beasts", spellID = 1494, hunter = true }
  list[#list + 1] = { name = "Track Humanoids", spellID = 19883, hunter = true }
  list[#list + 1] = { name = "Track Undead", spellID = 19884, hunter = true }
  local known = {}
  if talent ~= false then known[IMPROVED_TRACKING] = true end
  W.reset { class = "HUNTER", trackings = list, known = known }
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

---------------------------------------------------------------------------
-- v1.3.1
---------------------------------------------------------------------------
test("slash commands other than 'on' don't turn trackings on", function()
  for _, cmd in ipairs { "auto", "auto", "reminder", "reminder", "toggle flight", "toggle flight",
      "minerals", "minerals", "treasure" } do
    W.reset { trackings = GATHERING() }
    W.load()
    W.login()
    W.tracking("Find Treasure").active = false
    W.fire("MINIMAP_UPDATE_TRACKING")
    local before = W.state.casts
    W.slash(cmd)
    W.advance(5)
    eq(W.state.casts, before, "casts after /ftrack " .. cmd)
  end
end)

test("/ftrack toggle turns on only the tracking it ticks, like the panel", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.login()
  W.tracking("Find Treasure").active = false -- turned off by hand, stays off
  W.fire("MINIMAP_UPDATE_TRACKING")
  W.slash("toggle flight")
  W.advance(5)
  eq(W.tracking("Flight Master").active, true, "Flight Master")
  eq(W.tracking("Find Treasure").active, false, "Find Treasure")
end)

test("/ftrack on turns missing trackings on", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.login()
  W.tracking("Find Treasure").active = false
  W.fire("MINIMAP_UPDATE_TRACKING")
  W.slash("on")
  W.advance(5)
  eq(W.tracking("Find Treasure").active, true, "Find Treasure")
end)

test("a Lua error during a pass is reported and doesn't stop later passes", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.state.setErrors = 1
  W.login()
  assert(#W.errors > 0, "the error was not reported")
  W.errors = {}
  eq(W.reminderShown(), true, "reminder after the error")
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(10)
  eq(W.tracking("Find Minerals").active, true, "Find Minerals after zoning")
  eq(W.tracking("Find Treasure").active, true, "Find Treasure after zoning")
end)

test("a pass whose timers were lost is replaced by the next request", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.fire("PLAYER_ENTERING_WORLD")
  W.advance(3.1) -- first tracking cast, next step pending
  W.dropTimers()
  W.advance(40)
  W.tracking("Find Minerals").active = false
  W.fire("MINIMAP_UPDATE_TRACKING")
  eq(W.reminderShown(), true, "reminder while the lost pass is still set")
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(10)
  eq(W.tracking("Find Treasure").active, true, "Find Treasure after zoning")
end)

test("hunter: an in-combat Mark switch doesn't let gathering trackings cast in combat", function()
  local list = GATHERING()
  list[#list + 1] = { name = "Track Beasts", spellID = 1494, hunter = true }
  W.reset { class = "HUNTER", trackings = list, known = { [IMPROVED_TRACKING] = true } }
  W.load()
  ForeverTrackDB.markCombat = true
  W.fire("PLAYER_ENTERING_WORLD")
  W.advance(3.1) -- Find Minerals cast, Find Treasure still to come
  W.state.target = { type = "Beast" }
  W.cast(1130)
  W.setCombat(true)
  W.advance(10)
  eq(W.tracking("Track Beasts").active, true, "Track Beasts")
  eq(W.tracking("Find Treasure").active, nil, "Find Treasure (in combat)")
  W.setCombat(false)
end)

test("druid: stealth after a shift doesn't block a tracking ticked by hand", function()
  druid()
  W.tracking("Find Treasure").active = false
  W.shift(CAT)
  W.advance(1.05) -- the shift's pass has started and waits out the GCD
  W.tickInPanel("Find Treasure")
  W.state.stealthed = true
  W.advance(5)
  eq(W.tracking("Find Treasure").active, true, "Find Treasure")
  eq(W.tracking("Track Humanoids").active, nil, "Track Humanoids (stealthed)")
end)

test("reminder hides on a flight path and comes back on landing, without casting", function()
  W.reset { trackings = GATHERING() }
  W.load()
  ForeverTrackDB.auto = false
  W.login()
  eq(W.reminderShown(), true, "reminder before the flight")
  W.state.taxi = true
  W.fire("PLAYER_CONTROL_LOST")
  W.advance(1)
  eq(W.reminderShown(), false, "reminder on the flight path")
  W.state.taxi = false
  W.fire("PLAYER_CONTROL_GAINED")
  W.advance(5)
  eq(W.reminderShown(), true, "reminder after landing")
  eq(W.state.casts, 0, "casts")
end)

test("reminder icon falls back to the default when the tracking has no icon", function()
  W.reset { trackings = {
    { name = "Find Minerals", spellID = 2580, texture = 111 },
    { name = "Find Treasure", spellID = 2481, noTexture = true },
  } }
  W.load()
  ForeverTrackDB.auto = false
  W.login()
  eq(W.reminderTexture(), 111, "icon for Find Minerals")
  W.tracking("Find Minerals").active = true
  W.fire("MINIMAP_UPDATE_TRACKING")
  eq(W.reminderTexture(), 134400, "icon for Find Treasure")
end)

test("hunter: debug line names the reason a Mark switch failed", function()
  hunter()
  ForeverTrackDB.debug = true
  W.state.target = { type = "Beast" }
  W.cast(1130)
  W.state.dead = true
  W.advance(5)
  W.state.dead = false
  local found
  for _, line in ipairs(W.printed) do
    if line:find("Track Beasts: FAILED (you died)", 1, true) then found = true end
  end
  assert(found, "no 'FAILED (you died)' line in: " .. table.concat(W.printed, " | "))
end)

---------------------------------------------------------------------------
-- v1.4: resume after combat and flight paths
---------------------------------------------------------------------------
test("zoning in combat: trackings come on when the fight ends", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.setCombat(true)
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(10)
  eq(W.state.casts, 0, "casts in combat")
  W.setCombat(false)
  W.advance(10)
  eq(W.tracking("Find Minerals").active, true, "Find Minerals")
  eq(W.tracking("Find Treasure").active, true, "Find Treasure")
  eq(W.state.failedCasts, 0, "casts refused by the GCD")
end)

test("a login pass cut off by combat finishes when the fight ends", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.fire("PLAYER_ENTERING_WORLD")
  W.advance(3.1) -- Find Minerals cast, Find Treasure still to come
  W.setCombat(true)
  W.advance(10)
  eq(W.tracking("Find Treasure").active, nil, "Find Treasure (in combat)")
  W.setCombat(false)
  W.advance(10)
  eq(W.tracking("Find Treasure").active, true, "Find Treasure after combat")
end)

test("the reminder doesn't flash between the end of combat and the resumed pass", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.setCombat(true)
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(5)
  W.setCombat(false)
  eq(W.reminderShown(), false, "reminder right after combat")
  W.advance(10)
  eq(W.reminderShown(), false, "reminder once everything is on")
end)

test("zoning on a flight path: trackings come on after landing", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.state.taxi = true
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(10)
  eq(W.state.casts, 0, "casts on the flight path")
  W.state.taxi = false
  W.fire("PLAYER_CONTROL_GAINED")
  W.advance(10)
  eq(W.tracking("Find Minerals").active, true, "Find Minerals after landing")
  eq(W.tracking("Find Treasure").active, true, "Find Treasure after landing")
end)

test("a tracking unticked during the fight stays off afterwards", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.setCombat(true)
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(5)
  W.slash("toggle treasure") -- untick
  W.setCombat(false)
  W.advance(10)
  eq(W.tracking("Find Minerals").active, true, "Find Minerals")
  eq(W.tracking("Find Treasure").active, nil, "Find Treasure (unticked)")
end)

test("nothing resumes while dead; resurrection turns trackings on", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.setCombat(true)
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(5)
  W.state.dead = true
  W.setCombat(false)
  W.advance(10)
  eq(W.state.casts, 0, "casts while dead")
  W.state.dead = false
  W.fire("PLAYER_ALIVE")
  W.advance(10)
  eq(W.tracking("Find Treasure").active, true, "Find Treasure after resurrection")
end)

test("a tracking turned off by hand after a resurrection stays off after the next fight", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.setCombat(true)
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(5)
  W.tracking("Find Treasure").active = true -- by hand, mid-fight
  W.fire("MINIMAP_UPDATE_TRACKING")
  W.state.dead = true
  W.setCombat(false)
  W.advance(5)
  W.state.dead = false
  W.fire("PLAYER_ALIVE")
  W.advance(10)
  W.tracking("Find Treasure").active = false -- by hand
  W.fire("MINIMAP_UPDATE_TRACKING")
  W.setCombat(true)
  W.setCombat(false)
  W.advance(10)
  eq(W.tracking("Find Treasure").active, false, "Find Treasure")
end)

test("landing: trackings come on even if the game still reports the flight for a moment", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.state.taxi = true
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(5)
  W.fire("PLAYER_CONTROL_GAINED")
  W.advance(0.6) -- still reads as on a flight path
  W.state.taxi = false
  W.advance(10)
  eq(W.tracking("Find Treasure").active, true, "Find Treasure after landing")
end)

test("auto off: zoning in combat turns nothing on afterwards", function()
  W.reset { trackings = GATHERING() }
  W.load()
  ForeverTrackDB.auto = false
  W.setCombat(true)
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(5)
  W.setCombat(false)
  W.advance(10)
  eq(W.state.casts, 0, "casts")
  eq(W.reminderShown(), true, "reminder")
end)

test("hunter: a Mark switch cut off by combat happens when the fight ends", function()
  hunter()
  W.state.target = { type = "Beast" }
  W.cast(1130)
  W.setCombat(true)
  W.advance(5)
  eq(W.tracking("Track Beasts").active, nil, "Track Beasts (in combat)")
  W.setCombat(false)
  W.advance(5)
  eq(W.tracking("Track Beasts").active, true, "Track Beasts after combat")
end)

test("hunter: a Mark switch cut off by a flight path happens on landing", function()
  hunter()
  W.state.target = { type = "Beast" }
  W.cast(1130)
  W.state.taxi = true
  W.fire("PLAYER_CONTROL_LOST")
  W.advance(5)
  eq(W.tracking("Track Beasts").active, nil, "Track Beasts (flying)")
  W.state.taxi = false
  W.fire("PLAYER_CONTROL_GAINED")
  W.advance(5)
  eq(W.tracking("Track Beasts").active, true, "Track Beasts after landing")
end)

---------------------------------------------------------------------------
-- v1.4: druids who shift in combat
---------------------------------------------------------------------------
test("druid: shifting to Cat Form in combat turns Track Humanoids on when the fight ends", function()
  druid()
  local before = W.state.casts
  W.setCombat(true)
  W.shift(CAT)
  W.advance(5)
  eq(W.state.casts, before, "casts in combat")
  W.setCombat(false)
  W.advance(5)
  eq(W.tracking("Track Humanoids").active, true, "Track Humanoids after combat")
  eq(W.state.failedCasts, 0, "casts refused by the GCD")
end)

test("druid: back in caster form when the fight ends, nothing is cast", function()
  druid()
  local before = W.state.casts
  W.setCombat(true)
  W.shift(CAT)
  W.advance(5)
  W.shift(0)
  W.advance(5)
  W.setCombat(false)
  W.advance(5)
  eq(W.state.casts, before, "casts")
  eq(W.tracking("Track Humanoids").active, nil, "Track Humanoids")
end)

test("druid: shifted in combat, back in Cat Form at the end: Track Humanoids comes on", function()
  druid()
  W.setCombat(true)
  W.shift(CAT)
  W.advance(2)
  W.shift(0)
  W.advance(2)
  W.shift(CAT)
  W.advance(2)
  W.setCombat(false)
  W.advance(5)
  eq(W.tracking("Track Humanoids").active, true, "Track Humanoids")
end)

test("druid: stealthed when the fight ends, the form tracking isn't cast", function()
  druid()
  W.setCombat(true)
  W.shift(CAT)
  W.advance(5)
  W.state.stealthed = true
  W.setCombat(false)
  W.advance(5)
  eq(W.tracking("Track Humanoids").active, nil, "Track Humanoids (stealthed)")
end)

test("druid: with the form option off, a shift in combat turns nothing on later", function()
  druid()
  ForeverTrackDB.formEnable = false
  local before = W.state.casts
  W.setCombat(true)
  W.shift(CAT)
  W.advance(5)
  W.setCombat(false)
  W.advance(5)
  eq(W.state.casts, before, "casts")
end)

---------------------------------------------------------------------------
-- v1.4: tracking menu empty at login
---------------------------------------------------------------------------
test("menu empty at login: trackings come on once it loads", function()
  W.reset { trackings = GATHERING(), menuEmpty = true }
  W.load()
  W.fire("PLAYER_ENTERING_WORLD")
  W.advance(6)
  eq(W.state.casts, 0, "casts with an empty menu")
  W.state.menuEmpty = false -- loads quietly, without an event
  W.advance(10)
  eq(W.tracking("Find Minerals").active, true, "Find Minerals")
  eq(W.tracking("Find Treasure").active, true, "Find Treasure")
end)

test("menu empty at login: its update event turns trackings on right away", function()
  W.reset { trackings = GATHERING(), menuEmpty = true }
  W.load()
  W.fire("PLAYER_ENTERING_WORLD")
  W.advance(3.5)
  W.state.menuEmpty = false
  W.fire("MINIMAP_UPDATE_TRACKING")
  W.advance(0.1)
  eq(W.tracking("Find Minerals").active, true, "Find Minerals")
end)

test("menu empty at login, auto off: the reminder shows once it loads", function()
  W.reset { trackings = GATHERING(), menuEmpty = true }
  W.load()
  ForeverTrackDB.auto = false
  W.fire("PLAYER_ENTERING_WORLD")
  W.advance(6)
  W.state.menuEmpty = false
  W.advance(5)
  eq(W.reminderShown(), true, "reminder")
  eq(W.state.casts, 0, "casts")
end)

test("menu that never loads: the retries stop", function()
  W.reset { trackings = GATHERING(), menuEmpty = true }
  W.load()
  W.fire("PLAYER_ENTERING_WORLD")
  W.advance(120)
  eq(W.pendingTimers(), 0, "timers still pending")
end)

test("the login burst of events starts only one retry chain", function()
  W.reset { trackings = GATHERING(), menuEmpty = true }
  W.load()
  W.fire("PLAYER_ENTERING_WORLD")
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.fire("SKILL_LINES_CHANGED")
  W.fire("PLAYER_ALIVE")
  W.advance(4)
  eq(W.pendingTimers(), 1, "timers pending")
end)

---------------------------------------------------------------------------
-- v1.4: the player's own casts
---------------------------------------------------------------------------
test("/ftrack on right after a spell waits out that spell's GCD", function()
  W.reset { trackings = GATHERING() }
  W.load()
  ForeverTrackDB.auto = false
  W.login()
  W.cast(133, 1) -- the GCD reads 0 for a second after the cast
  W.slash("on")
  W.advance(10)
  eq(W.state.failedCasts, 0, "casts refused by the GCD")
  eq(W.tracking("Find Minerals").active, true, "Find Minerals")
  eq(W.tracking("Find Treasure").active, true, "Find Treasure")
end)

test("a spell cast between two tracking steps delays the next step", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.fire("PLAYER_ENTERING_WORLD")
  W.advance(3)   -- Find Minerals cast, Find Treasure next
  W.advance(1.5) -- just before the next step
  W.cast(133, 1)
  W.advance(10)
  eq(W.state.failedCasts, 0, "casts refused by the GCD")
  eq(W.tracking("Find Treasure").active, true, "Find Treasure")
end)

test("another unit's cast doesn't count", function()
  W.reset { trackings = GATHERING() }
  W.load()
  ForeverTrackDB.auto = false
  W.login()
  W.fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "cast-guid", 133)
  local t0 = W.now()
  W.slash("on")
  eq(W.tracking("Find Minerals").active, true, "Find Minerals cast at once")
  eq(W.now(), t0, "time")
end)

test("hunter: Auto Shot doesn't delay an in-combat Mark switch", function()
  hunter()
  ForeverTrackDB.markCombat = true
  W.setCombat(true)
  W.state.target = { type = "Beast" }
  W.cast(1130)
  W.advance(1)
  W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-guid", 75) -- Auto Shot, off the GCD
  W.advance(1)
  eq(W.tracking("Track Beasts").active, true, "Track Beasts 2 s after the Mark")
  W.setCombat(false)
end)

---------------------------------------------------------------------------
-- v1.4.4: Hunter's Mark matching only by default with Improved Tracking, and
-- a Mark switch doesn't change what's ticked
---------------------------------------------------------------------------
local function die_and_revive()
  W.state.dead = true
  for _, t in ipairs(W.state.trackings) do t.active = false end
  W.fire("MINIMAP_UPDATE_TRACKING")
  W.advance(2)
  W.state.dead = false
  W.fire("PLAYER_ALIVE")
  W.advance(15)
end

local function printedLine(text)
  for _, line in ipairs(W.printed) do
    if line:find(text, 1, true) then return true end
  end
  return false
end

test("hunter without Improved Tracking: Hunter's Mark doesn't switch tracking", function()
  hunter(false)
  W.state.target = { type = "Beast" }
  local before = W.state.casts
  W.cast(1130)
  W.advance(5)
  eq(W.tracking("Track Beasts").active, nil, "Track Beasts")
  eq(W.state.casts, before, "casts")
end)

test("hunter without Improved Tracking: /ftrack mark turns matching on", function()
  hunter(false)
  W.slash("mark")
  assert(printedLine("Hunter's Mark matching: ON"), "no ON line: " .. table.concat(W.printed, " | "))
  W.state.target = { type = "Beast" }
  W.cast(1130)
  W.advance(5)
  eq(W.tracking("Track Beasts").active, true, "Track Beasts")
end)

test("hunter with Improved Tracking: /ftrack mark turns matching off", function()
  hunter()
  W.slash("mark")
  assert(printedLine("Hunter's Mark matching: OFF"), "no OFF line: " .. table.concat(W.printed, " | "))
  W.state.target = { type = "Beast" }
  W.cast(1130)
  W.advance(5)
  eq(W.tracking("Track Beasts").active, nil, "Track Beasts")
end)

test("hunter: /ftrack match from a macro works without Improved Tracking", function()
  hunter(false)
  W.state.target = { type = "Beast" }
  W.cast(1130)
  W.slash("match")
  W.advance(5)
  eq(W.tracking("Track Beasts").active, true, "Track Beasts")
end)

test("hunter: a Mark switch doesn't tick the Track spell, so it isn't turned back on", function()
  hunter()
  W.state.target = { type = "Beast" }
  W.cast(1130)
  W.advance(5)
  eq(W.tracking("Track Beasts").active, true, "Track Beasts after the Mark")
  eq(ForeverTrackDB.want["spell:1494"], false, "Track Beasts ticked")
  die_and_revive()
  eq(W.tracking("Track Beasts").active, false, "Track Beasts after resurrection")
  eq(W.reminderShown(), false, "reminder")
end)

test("hunter: a Mark switch keeps the ticked Track spell, which comes back after death", function()
  hunter()
  W.tickInPanel("Track Humanoids")
  W.advance(5)
  eq(W.tracking("Track Humanoids").active, true, "Track Humanoids ticked")
  W.state.target = { type = "Beast" }
  W.cast(1130)
  W.advance(5)
  eq(W.tracking("Track Beasts").active, true, "Track Beasts after the Mark")
  eq(ForeverTrackDB.want["spell:19883"], true, "Track Humanoids still ticked")
  eq(W.reminderShown(), false, "reminder while the Mark's tracking is on")
  -- Zoning keeps the Mark's tracking.
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(10)
  eq(W.tracking("Track Beasts").active, true, "Track Beasts after zoning")
  -- Death clears tracking; the ticked one comes back.
  die_and_revive()
  eq(W.tracking("Track Humanoids").active, true, "Track Humanoids after resurrection")
  eq(W.tracking("Track Beasts").active, false, "Track Beasts after resurrection")
end)

test("hunter: a Mark's tracking turned off by hand stays off after zoning", function()
  hunter()
  W.state.target = { type = "Beast" }
  W.cast(1130)
  W.advance(5)
  W.tracking("Track Beasts").active = false -- by hand
  W.fire("MINIMAP_UPDATE_TRACKING")
  W.advance(2)
  eq(W.reminderShown(), false, "reminder")
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(10)
  eq(W.tracking("Track Beasts").active, false, "Track Beasts after zoning")
end)

test("hunter: ticking a Track spell after a Mark switch turns it on", function()
  hunter()
  W.state.target = { type = "Beast" }
  W.cast(1130)
  W.advance(5)
  W.tickInPanel("Track Undead")
  W.advance(5)
  eq(W.tracking("Track Undead").active, true, "Track Undead")
end)

test("hunter: the first Mark switch says how to turn matching off, once", function()
  hunter()
  W.state.target = { type = "Beast" }
  W.cast(1130)
  W.advance(5)
  local function count()
    local n = 0
    for _, line in ipairs(W.printed) do
      if line:find("/ftrack mark", 1, true) then n = n + 1 end
    end
    return n
  end
  eq(count(), 1, "notice lines after the first switch")
  W.state.target = { type = "Humanoid" }
  W.cast(1130)
  W.advance(5)
  eq(W.tracking("Track Humanoids").active, true, "Track Humanoids")
  eq(count(), 1, "notice lines after the second switch")
end)

---------------------------------------------------------------------------
-- v1.4.5: Find Herbs and Find Minerals can't be on together

local function gatherer(want, herbsOn, mineralsOn)
  local list = GATHERING()
  list[#list + 1] = { name = "Find Herbs", spellID = 2383, group = "gather" }
  W.reset { trackings = list }
  W.tracking("Find Herbs").active = herbsOn
  W.tracking("Find Minerals").active = mineralsOn
  if want then _G.ForeverTrackDB = { want = want } end
  W.load()
  W.login()
end

test("herbalist-miner: a new character ticks Find Herbs only, and nothing fights", function()
  gatherer()
  local want = ForeverTrackDB.want
  eq(want["spell:2383"], true, "Find Herbs ticked")
  eq(want["spell:2580"], false, "Find Minerals ticked")
  eq(W.tracking("Find Herbs").active, true, "Find Herbs on")
  eq(W.state.casts, 2, "casts at login (Herbs, Treasure)")
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(15)
  eq(W.state.casts, 2, "casts after zoning")
end)

test("herbalist-miner: both ticked by an older version keeps the one that's on", function()
  gatherer({ ["spell:2383"] = true, ["spell:2580"] = true }, true, false)
  eq(ForeverTrackDB.want["spell:2383"], true, "Find Herbs ticked")
  eq(ForeverTrackDB.want["spell:2580"], false, "Find Minerals ticked")
  eq(W.tracking("Find Herbs").active, true, "Find Herbs on")
end)

test("herbalist-miner: both ticked and neither on keeps Find Minerals", function()
  gatherer({ ["spell:2383"] = true, ["spell:2580"] = true }, false, false)
  eq(ForeverTrackDB.want["spell:2383"], false, "Find Herbs ticked")
  eq(ForeverTrackDB.want["spell:2580"], true, "Find Minerals ticked")
  eq(W.tracking("Find Minerals").active, true, "Find Minerals on")
  eq(W.tracking("Find Herbs").active, false, "Find Herbs on")
end)

test("a miner who learns Herbalism keeps Find Minerals ticked", function()
  gatherer({ ["spell:2580"] = true, ["spell:2481"] = true }, false, true)
  eq(ForeverTrackDB.want["spell:2383"], false, "Find Herbs ticked")
  eq(ForeverTrackDB.want["spell:2580"], true, "Find Minerals ticked")
end)

test("ticking Find Minerals unticks Find Herbs and switches to it", function()
  gatherer()
  W.slash("toggle minerals")
  W.advance(5)
  eq(ForeverTrackDB.want["spell:2383"], false, "Find Herbs ticked")
  eq(W.tracking("Find Minerals").active, true, "Find Minerals on")
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(15)
  eq(W.tracking("Find Minerals").active, true, "Find Minerals after zoning")
end)

test("Find Fish isn't ticked by default", function()
  local list = GATHERING()
  list[#list + 1] = { name = "Find Fish", spellID = 43308 }
  W.reset { trackings = list }
  W.load()
  W.login()
  eq(ForeverTrackDB.want["spell:43308"], false, "Find Fish ticked")
end)

---------------------------------------------------------------------------
-- v1.4.6: optional delay after resurrection (FT-5)

local function anyOn()
  for _, t in ipairs(W.state.trackings) do if t.active then return true end end
  return false
end

test("resurrection: with the delay off, trackings come on right away", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.login()
  W.die()
  W.advance(30)
  W.revive()
  W.advance(4)
  eq(W.tracking("Find Minerals").active, true, "Find Minerals")
  eq(W.tracking("Find Treasure").active, true, "Find Treasure")
end)

test("resurrection: with the delay on, nothing is cast and no reminder until it's over", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.login()
  W.slash("rezdelay on")
  eq(ForeverTrackDB.rezDelay, 10, "default delay")
  W.die()
  W.advance(30)
  local before = W.state.casts
  W.revive("PLAYER_UNGHOST")
  W.advance(9)
  eq(W.state.casts, before, "casts during the delay")
  eq(anyOn(), false, "a tracking on during the delay")
  eq(W.reminderShown(), false, "reminder during the delay")
  W.advance(5)
  eq(W.tracking("Find Minerals").active, true, "Find Minerals after the delay")
  eq(W.tracking("Find Treasure").active, true, "Find Treasure after the delay")
end)

test("resurrection: a fight starting inside the delay holds trackings until it ends", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.login()
  W.slash("rezdelay 5")
  W.die()
  W.advance(30)
  local before = W.state.casts
  W.revive()
  W.advance(3)
  W.setCombat(true)
  W.advance(10)
  eq(W.state.casts, before, "casts in the fight")
  W.setCombat(false)
  W.advance(6)
  eq(W.tracking("Find Minerals").active, true, "Find Minerals after the fight")
  eq(W.tracking("Find Treasure").active, true, "Find Treasure after the fight")
end)

test("resurrection: zoning during the delay doesn't cut it short", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.login()
  W.slash("rezdelay 10")
  W.die()
  W.advance(30)
  W.revive()
  W.advance(2)
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(5)
  eq(anyOn(), false, "a tracking on 7 s after the resurrection")
  W.advance(6)
  eq(W.tracking("Find Minerals").active, true, "Find Minerals after the delay")
end)

test("/ftrack rezdelay sets, clamps and turns off the delay", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.login()
  W.slash("rezdelay 5")
  eq(ForeverTrackDB.rezWait, true, "on after a number")
  eq(ForeverTrackDB.rezDelay, 5, "delay")
  W.slash("rezdelay 99")
  eq(ForeverTrackDB.rezDelay, 30, "clamped high")
  W.slash("rezdelay 0")
  eq(ForeverTrackDB.rezDelay, 1, "clamped low")
  W.slash("rezdelay off")
  eq(ForeverTrackDB.rezWait, false, "off")
  eq(ForeverTrackDB.rezDelay, 1, "delay kept while off")
  W.slash("rezdelay")
  eq(ForeverTrackDB.rezWait, true, "toggled on")
  W.printed = {}
  W.slash("rezdelay soon")
  eq(ForeverTrackDB.rezWait, true, "unchanged after a bad argument")
  assert(W.printed[1] and W.printed[1]:find("1-30", 1, true), "usage line")
end)

---------------------------------------------------------------------------
-- v1.4.6: PvP pause and reminder visibility (FT-7)

test("PvP: nothing is cast and the reminder hides in a battleground; leaving turns trackings on", function()
  W.reset { trackings = GATHERING(), instance = "pvp" }
  W.load()
  W.login()
  eq(W.state.casts, 0, "casts in the battleground")
  eq(W.reminderShown(), false, "reminder in the battleground")
  W.zoneTo("none")
  W.advance(10)
  eq(W.tracking("Find Minerals").active, true, "Find Minerals after leaving")
  eq(W.tracking("Find Treasure").active, true, "Find Treasure after leaving")
end)

test("PvP: arenas pause too, and /ftrack pvp turns the pause off", function()
  W.reset { trackings = GATHERING(), instance = "arena" }
  W.load()
  W.login()
  eq(W.state.casts, 0, "casts in the arena")
  W.slash("pvp")
  W.fire("ZONE_CHANGED_NEW_AREA")
  W.advance(10)
  eq(W.tracking("Find Minerals").active, true, "Find Minerals with the pause off")
end)

test("PvP: dungeons don't pause", function()
  W.reset { trackings = GATHERING(), instance = "party" }
  W.load()
  W.login()
  eq(W.tracking("Find Minerals").active, true, "Find Minerals in a dungeon")
end)

test("reminder: hidden in combat and while dead, shown afterwards", function()
  W.reset { trackings = GATHERING() }
  W.load()
  ForeverTrackDB.auto = false
  W.login()
  eq(W.reminderShown(), true, "reminder out of combat")
  W.setCombat(true)
  W.fire("MINIMAP_UPDATE_TRACKING")
  eq(W.reminderShown(), false, "reminder in combat")
  W.setCombat(false)
  W.advance(2)
  eq(W.reminderShown(), true, "reminder after the fight")
  W.die()
  eq(W.reminderShown(), false, "reminder while dead")
  W.revive()
  W.advance(3)
  eq(W.reminderShown(), true, "reminder after coming back")
end)

test("reminder: hidden while a pass turns trackings on, shown only if one is still off", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.fire("PLAYER_ENTERING_WORLD")
  W.advance(3.2) -- the pass has started: the first tracking is on, the second waits for the GCD
  eq(W.tracking("Find Minerals").active, true, "first tracking on")
  eq(W.tracking("Find Treasure").active, nil, "second tracking still off")
  W.fire("MINIMAP_UPDATE_TRACKING")
  eq(W.reminderShown(), false, "reminder during the pass")
  W.advance(10)
  eq(W.reminderShown(), false, "reminder with everything on")
end)

---------------------------------------------------------------------------
-- v1.4.6: less work in the background (FT-8)

test("a burst of events reads the tracking menu no more than one event does", function()
  local function reads(events)
    W.reset { trackings = GATHERING() }
    W.load()
    W.login()
    local before = W.state.menuReads
    for _, e in ipairs(events) do W.fire(e) end
    W.advance(15)
    return W.state.menuReads - before
  end
  local one = reads({ "PLAYER_ENTERING_WORLD" })
  local burst = reads({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "SKILL_LINES_CHANGED",
                        "ZONE_CHANGED_NEW_AREA" })
  eq(burst, one, "menu reads for the burst")
end)

test("other classes don't listen for shapeshifts", function()
  W.reset { trackings = GATHERING() }
  W.load()
  W.login()
  W.shift(1)
  eq(W.pendingTimers(), 0, "timers after a stance change")
end)

say(("\n%d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
