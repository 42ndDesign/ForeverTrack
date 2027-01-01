-- ForeverTrack: keep the minimap trackings you choose switched on in WoW Forever
-- (Forever allows several at once), and show a clickable reminder when one is off.
-- Works with every entry in the minimap tracking menu: gathering (Find Minerals,
-- Herbs, Treasure), class tracking (Track Beasts, Humanoids, Undead, ...,
-- Sense Undead/Demons) and town trackers (Flight Master, Mailbox, ...).
-- Changes happen out of combat only, except the opt-in in-combat Hunter's Mark switch.

local ADDON = ...

-- Spells turned on by default the first time a character sees them.
local DEFAULT_ON = {
  [2580]  = true, -- Find Minerals
  [2383]  = true, -- Find Herbs
  [2481]  = true, -- Find Treasure (Dwarf)
}
-- English fallback when an entry carries no spell ID
local DEFAULT_ON_NAMES = {
  ["Find Minerals"] = true, ["Find Herbs"] = true, ["Find Treasure"] = true,
}

-- In Forever, Find Herbs and Find Minerals can't be on together: turning one on
-- turns the other off. Like the hunter Track spells, they're a radio group.
local GATHER_GROUP = { [2383] = true, [2580] = true } -- Find Herbs, Find Minerals
local GATHER_GROUP_EN = { ["Find Herbs"] = 2383, ["Find Minerals"] = 2580 }
-- Which one to keep when an older version left both ticked and neither is on
local GATHER_KEEP = 2580 -- Find Minerals

-- Hunter Track spells. In Forever only one of these can be on at a time.
local HUNTER_TRACK = {
  [1494]  = true, -- Track Beasts
  [19879] = true, -- Track Dragonkin
  [19878] = true, -- Track Demons
  [19880] = true, -- Track Elementals
  [19882] = true, -- Track Giants
  [19884] = true, -- Track Undead
  [19883] = true, -- Track Humanoids
  [19885] = true, -- Track Hidden (no creature type maps to it)
}
-- Creature type ID -> Track spell, and the English type names as a fallback
local TYPE_TRACK = { [1] = 1494, [2] = 19879, [3] = 19878, [4] = 19880, [5] = 19882, [6] = 19884, [7] = 19883 }
local TYPE_EN = { [1] = "Beast", [2] = "Dragonkin", [3] = "Demon", [4] = "Elemental",
                  [5] = "Giant", [6] = "Undead", [7] = "Humanoid" }
local HUNTERS_MARK = { [1130] = true, [14323] = true, [14324] = true, [14325] = true }
-- Survival talent: more damage to the tracked creature type. One spell in Forever;
-- its ranks are trait values.
local IMPROVED_TRACKING = 24293
-- Auto-repeating attacks report a cast on every shot but don't trigger the GCD,
-- so they don't delay tracking casts.
local AUTO_REPEAT = { [75] = true, [5019] = true } -- Auto Shot, Shoot (wand)

local DEFAULTS = {
  want = {},         -- [key] = true/false, key = "spell:<id>" or "name:<name>"
  auto = true,       -- re-enable at login, zoning, and after death
  reminder = true,   -- show the "tracking is off" icon
  pausePvP = true,   -- do nothing in battlegrounds and arenas
  -- markMatch (hunters: switch tracking to the Hunter's Mark target's type) has no
  -- default here: nil means on only with Improved Tracking. See MarkMatchOn.
  markCombat = false,-- also switch in combat (costs a GCD mid-fight)
  formEnable = true, -- druids: turn ticked form-only trackings on after a shapeshift
  rezWait = false,   -- wait rezDelay seconds after coming back to life
  rezDelay = 10,     -- seconds, REZ_MIN to REZ_MAX
  debug = false,     -- one chat line per match decision
  point = nil,       -- saved reminder position
}

local REZ_MIN, REZ_MAX = 1, 30

local db

local function Print(msg) print("|cff33ff99ForeverTrack|r: " .. msg) end
local function Debug(msg) if db and db.debug then Print(msg) end end

local playerClass
local function PlayerClass()
  if not playerClass then
    local _, class = UnitClass("player")
    playerClass = class -- nil this early: ask again next time
  end
  return playerClass
end

local function IsHunter() return PlayerClass() == "HUNTER" end
local function IsDruid() return PlayerClass() == "DRUID" end

local function HasImprovedTracking()
  if IsPlayerSpell then return IsPlayerSpell(IMPROVED_TRACKING) and true or false end
  if IsSpellKnown then return IsSpellKnown(IMPROVED_TRACKING) and true or false end
  return false
end

-- Hunter's Mark matching: the player's choice, else on only with Improved Tracking,
-- the one reason to care which type you track.
local function MarkMatchOn()
  if db.markMatch ~= nil then return db.markMatch end
  return HasImprovedTracking()
end

local function Stealthed()
  return IsStealthed and IsStealthed() and true or false
end

local function SpellName(id)
  if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
  if GetSpellInfo then return (GetSpellInfo(id)) end
end

---------------------------------------------------------------------------
-- API shims (C_Minimap on the modern client; old globals as fallback)
---------------------------------------------------------------------------
local function NumTrackingTypes()
  if C_Minimap and C_Minimap.GetNumTrackingTypes then
    return C_Minimap.GetNumTrackingTypes() or 0
  elseif GetNumTrackingTypes then
    return GetNumTrackingTypes() or 0
  end
  return 0
end

-- Returns name, texture, active, type, subType, spellID
local function TrackingInfo(i)
  local a, b, c, d, e, f
  if C_Minimap and C_Minimap.GetTrackingInfo then
    a, b, c, d, e, f = C_Minimap.GetTrackingInfo(i)
  elseif GetTrackingInfo then
    a, b, c, d, e, f = GetTrackingInfo(i)
  end
  if type(a) == "table" then
    return a.name, a.texture, a.active, a.type, a.subType, a.spellID
  end
  return a, b, c, d, e, f
end

local function SetTrackingIndex(i, on)
  if C_Minimap and C_Minimap.SetTracking then
    C_Minimap.SetTracking(i, on)
  elseif SetTracking then
    SetTracking(i, on)
  end
end

local function IsSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

---------------------------------------------------------------------------
-- Tracking list
---------------------------------------------------------------------------
-- Localized names of the hunter Track spells, for entries without a spell ID
local hunterTrackNames
local function HunterTrackByName(name)
  if not hunterTrackNames then
    hunterTrackNames = {}
    for id in pairs(HUNTER_TRACK) do
      local n = SpellName(id)
      if n then hunterTrackNames[n] = id end
    end
  end
  return hunterTrackNames[name]
end

local gatherNames
local function GatherByName(name)
  if not gatherNames then
    gatherNames = {}
    for n, id in pairs(GATHER_GROUP_EN) do gatherNames[n] = id end
    for id in pairs(GATHER_GROUP) do
      local n = SpellName(id)
      if n then gatherNames[n] = id end
    end
  end
  return gatherNames[name]
end

-- Every entry in the tracking menu:
-- { index, key, name, texture, active, isSpell, spellID, hunterTrack, gather, group }
-- group: "hunter" or "gather" for the trackings of which only one can be on.
-- Spell trackings come first, then town trackers, each sorted by name.
local function Entries()
  local list = {}
  for i = 1, NumTrackingTypes() do
    local name, texture, active, ttype, _, spellID = TrackingInfo(i)
    if name and not IsSecret(name) and not IsSecret(active) then
      if IsSecret(spellID) then spellID = nil end
      local key = (spellID and spellID > 0) and ("spell:" .. spellID) or ("name:" .. name)
      local hunterTrack = (spellID and HUNTER_TRACK[spellID]) and spellID or HunterTrackByName(name)
      local gather = (spellID and GATHER_GROUP[spellID]) and spellID or GatherByName(name)
      list[#list + 1] = {
        index = i, key = key, name = name, texture = texture,
        active = active and true or false,
        isSpell = (ttype == "spell") or (spellID ~= nil and spellID > 0),
        spellID = spellID,
        hunterTrack = hunterTrack,
        gather = gather,
        group = (hunterTrack and "hunter") or (gather and "gather") or nil,
      }
    end
  end
  table.sort(list, function(a, b)
    if a.isSpell ~= b.isSpell then return a.isSpell end
    return a.name < b.name
  end)
  return list
end

local function GroupTicked(list, e)
  for _, o in ipairs(list) do
    if o.group == e.group and o.key ~= e.key and db.want[o.key] then return true end
  end
  return false
end

-- First time we see an entry, give it a default; afterwards the saved choice wins.
-- In a group only the first ticked by default stays ticked: a herbalist-miner gets
-- Find Herbs (first by name), and whichever profession came first keeps its own.
local function ApplyDefaults(list)
  for _, e in ipairs(list) do
    if db.want[e.key] == nil then
      local on = (e.spellID and DEFAULT_ON[e.spellID]) or DEFAULT_ON_NAMES[e.name] or false
      if on and e.group and GroupTicked(list, e) then on = false end
      db.want[e.key] = on
    end
  end
end

-- The hunter Track spell the last Hunter's Mark switched to, for this life.
-- A Mark switch doesn't tick it: it stands in for the ticked Track spell until you
-- die (dying clears tracking, and the ticked one comes back) or tick another.
local matched

-- What ForeverTrack keeps on: the ticked trackings, with a Mark switch replacing
-- the ticked hunter Track spell.
local function Wanted(e)
  if e.hunterTrack and matched then return e.key == matched end
  return db.want[e.key] and true or false
end

-- Each group is a radio group: ticking one unticks the others.
local function SetWant(e, on, list)
  db.want[e.key] = on and true or false
  if on and e.group then
    if e.hunterTrack then matched = nil end
    for _, o in ipairs(list or Entries()) do
      if o.group == e.group and o.key ~= e.key then db.want[o.key] = false end
    end
  end
end

-- Older versions let several trackings of a group be ticked, and they fought each
-- other. Keep one: the one that's on, else Find Minerals for the gathering pair,
-- else the first by name. Runs once a session, after the tracking menu has loaded.
local groupsMigrated
local function MigrateGroups(list)
  if groupsMigrated or #list == 0 then return end
  groupsMigrated = true
  for _, group in ipairs({ "hunter", "gather" }) do
    local ticked = {}
    for _, e in ipairs(list) do
      if e.group == group and db.want[e.key] then ticked[#ticked + 1] = e end
    end
    if #ticked >= 2 then
      local keep = ticked[1]
      for _, e in ipairs(ticked) do if e.gather == GATHER_KEEP then keep = e end end
      for _, e in ipairs(ticked) do if e.active then keep = e; break end end
      for _, e in ipairs(ticked) do if e ~= keep then db.want[e.key] = false end end
    end
  end
end

-- Battlegrounds and arenas: ForeverTrack stays out of the way (unless the option is off).
local function InPvPInstance()
  if not (db and db.pausePvP) or not IsInInstance then return false end
  local inInstance, kind = IsInInstance()
  if IsSecret(inInstance) or IsSecret(kind) then return false end
  return inInstance and (kind == "pvp" or kind == "arena") or false
end

-- Why no tracking can be turned on right now, or nil if it can.
-- combatOK: an in-combat match, which may go ahead in combat.
local function NotNow(combatOK)
  if InPvPInstance() then return "pvp" end
  if UnitIsDeadOrGhost("player") then return "dead" end
  if UnitOnTaxi and UnitOnTaxi("player") then return "taxi" end
  if InCombatLockdown() and not combatOK then return "combat" end
end

local function CanAct() return not NotNow() end

-- Combat and flight paths end with an event, so work they block is kept and
-- resumed then. Death and the PvP pause end with resurrection or zoning, which
-- run a full pass anyway.
local RESUMABLE = { combat = true, taxi = true }

local function Missing()
  local out = {}
  for _, e in ipairs(Entries()) do
    if Wanted(e) and not e.active then out[#out + 1] = e end
  end
  return out
end

-- Tracking abilities are spells and trigger the global cooldown, so turning on
-- two in the same frame fails for the second one. Turn them on one at a time,
-- waiting out the GCD and re-reading the menu between steps.
local GCD_SPELL = 61304   -- the client's global-cooldown spell
local GCD_FALLBACK = 1.6  -- wait this long after a spell when the GCD can't be read
local STEP = 0.25         -- delay before checking whether the last step worked
local MAX_TRIES = 3       -- per tracking per pass, so a refusal can't loop forever
local PASS_TIMEOUT = 30   -- give up on a pass after this many seconds

-- { targets = {[key]=true}, tries = {[key]=n}, lastSpell = time, deadline = time,
--   report = {[key]=name} (matches to report on when the pass ends),
--   combatOK = {[key]=true} (an in-combat match: may be turned on in combat),
--   noStealth = {[key]=true} (asked for by a shapeshift: skipped while stealthed) }
local pass
local lastCast -- GetTime() of the player's last successful spell, any spell
local UpdateReminder
-- Work cut off by combat or a flight path, resumed when it ends:
local pendingMatch = {}  -- [key] = name: Hunter's Mark matches
local pendingEnable = {} -- [key] = { noStealth = bool }: everything else

local function NewPass()
  return { targets = {}, tries = {}, report = {}, combatOK = {}, noStealth = {},
           deadline = GetTime() + PASS_TIMEOUT }
end

-- A pass well past its deadline has lost its timers (its own steps would have
-- ended it). Drop it, or no new pass could start and the reminder stays hidden.
local function DropDeadPass()
  if pass and GetTime() > pass.deadline + 5 then pass = nil end
end

-- Start a pass, or join the running one. Returns true if the caller must start stepping.
local function OpenPass()
  DropDeadPass()
  local fresh = not pass
  pass = pass or NewPass()
  pass.deadline = GetTime() + PASS_TIMEOUT
  return fresh
end

-- Why pass p can't turn this tracking on right now, or nil if it can.
local function Blocked(p, key)
  local why = NotNow(p.combatOK[key])
  if why then return why end
  if p.noStealth[key] and Stealthed() then return "stealth" end
end

local FAIL_TEXT = {
  pvp = "PvP pause", dead = "you died", taxi = "flight path", stealth = "stealthed",
  timeout = "timed out",
}

-- End the pass and, for matches, say how it went (debug only).
-- why: nil = finished normally, "stopped" = a target became blocked, "timeout"
local function FinishPass(why)
  local p = pass
  pass = nil
  -- Keep what combat or a flight path cut off, to resume when it ends.
  if p and why == "stopped" then
    for key in pairs(p.targets) do
      if not p.report[key] and db.want[key] and (p.tries[key] or 0) < MAX_TRIES
          and RESUMABLE[Blocked(p, key)] then
        pendingEnable[key] = { noStealth = p.noStealth[key] and true or false }
      end
    end
  end
  if p and next(p.report) then
    local byKey = {}
    for _, e in ipairs(Entries()) do byKey[e.key] = e end
    for key, name in pairs(p.report) do
      local e = byKey[key]
      local reason = why
      if why == "stopped" then reason = Blocked(p, key) end
      if e and e.active then
        Debug(name .. ": ON")
      elseif RESUMABLE[reason] and key == matched then
        pendingMatch[key] = name
        Debug(name .. (reason == "combat" and ": waiting for combat to end" or ": waiting to land"))
      else
        if key == matched then matched = nil end -- back to the ticked one
        Debug(name .. ": FAILED (" .. (FAIL_TEXT[reason] or "game refused the change") .. ")")
      end
    end
  end
  UpdateReminder()
end

local function GCDRemaining()
  local start, duration
  if C_Spell and C_Spell.GetSpellCooldown then
    local info = C_Spell.GetSpellCooldown(GCD_SPELL)
    if type(info) == "table" then start, duration = info.startTime, info.duration end
  elseif GetSpellCooldown then
    start, duration = GetSpellCooldown(GCD_SPELL)
  end
  if IsSecret(start) or IsSecret(duration) then return nil end
  if type(start) ~= "number" or type(duration) ~= "number" then return nil end
  if duration == 0 then return 0 end
  return math.max(0, start + duration - GetTime())
end

local function Casting()
  local c = UnitCastingInfo and UnitCastingInfo("player")
  local ch = UnitChannelInfo and UnitChannelInfo("player")
  return (c ~= nil) or (ch ~= nil)
end

local Step

local function StepBody()
  if GetTime() > pass.deadline then FinishPass("timeout"); return end
  -- The first target that is still off and allowed right now. A blocked target
  -- (combat, stealth) is skipped; if only blocked ones are left, the pass stops.
  local todo, blocked
  for _, e in ipairs(Entries()) do
    if pass.targets[e.key] and Wanted(e) and not e.active
        and (pass.tries[e.key] or 0) < MAX_TRIES then
      if Blocked(pass, e.key) then
        blocked = true
      elseif not todo then
        todo = e
      end
    end
  end
  if not todo then FinishPass(blocked and "stopped" or nil); return end
  -- Wait for whichever is later: the GCD as the game reports it, or GCD_FALLBACK
  -- after the last spell we know of (ours, the trigger's, or any the player cast).
  -- Right after a cast the game can still report the GCD as 0, and casting then
  -- would eat the player's spell or be refused.
  local last = math.max(pass.lastSpell or -100, lastCast or -100)
  local wait = math.max(GCDRemaining() or 0, last + GCD_FALLBACK - GetTime())
  if wait > 0 or Casting() then
    C_Timer.After(math.max(wait, STEP) + 0.05, Step); return
  end
  pass.tries[todo.key] = (pass.tries[todo.key] or 0) + 1
  if todo.isSpell then pass.lastSpell = GetTime() end
  SetTrackingIndex(todo.index, true)
  C_Timer.After(STEP, Step)
end

-- A Lua error must not leave the pass set: no new pass could start and the
-- reminder would stay hidden until a reload. Drop the pass and report the error.
function Step()
  if not pass then return end
  local ok, err = pcall(StepBody)
  if ok then return end
  pass = nil
  pcall(UpdateReminder)
  local handler = geterrorhandler and geterrorhandler()
  if handler then handler(err) else Print(tostring(err)) end
end

-- Turn on every ticked tracking that is off (or only `onlyKey`). Only what is
-- off when asked is targeted, so a tracking you switch off mid-pass stays off.
-- shiftTime: set after a shapeshift; the shift counts as the last spell cast.
local function EnableWanted(onlyKey, shiftTime)
  local why = NotNow()
  if why and not RESUMABLE[why] then return end
  local list = Entries()
  ApplyDefaults(list)
  local targets = {}
  for _, e in ipairs(list) do
    if Wanted(e) and not e.active and (not onlyKey or e.key == onlyKey) then
      targets[#targets + 1] = e.key
    end
  end
  if why then
    -- In combat or on a flight path: do it when that ends.
    for _, key in ipairs(targets) do
      local was = pendingEnable[key]
      pendingEnable[key] = { noStealth = (shiftTime ~= nil) and (not was or was.noStealth) }
    end
    if #targets > 0 then Debug(("%d tracking(s) waiting for %s to end"):format(
      #targets, why == "combat" and "combat" or "the flight path")) end
    return
  end
  -- Nothing to do after a shift: don't start a pass (it would hide the reminder)
  if shiftTime and #targets == 0 then return end
  local fresh = OpenPass()
  for _, key in ipairs(targets) do
    -- A shift's targets are skipped while stealthed; any other request lifts that.
    if not shiftTime then
      pass.noStealth[key] = nil
    elseif not pass.targets[key] then
      pass.noStealth[key] = true
    end
    pass.targets[key] = true
    pendingEnable[key] = nil
  end
  if shiftTime then pass.lastSpell = math.max(pass.lastSpell or 0, shiftTime) end
  if fresh then Step() end
end

local function EnableAllWanted() EnableWanted() end

-- Druids: some trackings only exist in a form (Track Humanoids in Cat Form).
-- After a shift, turn the ticked ones on, like login and zoning do.
local lastForm
local function ShapeshiftChanged()
  local form = GetShapeshiftForm and GetShapeshiftForm()
  -- The event also fires without a real change; skip those when we can tell.
  if GetShapeshiftForm and form == lastForm then return false end
  lastForm = form
  return true
end

local function EnableAfterShift(shiftTime)
  if not (db.auto and db.formEnable) or not IsDruid() then return end
  if Stealthed() then return end
  -- In combat, EnableWanted keeps the form trackings pending, still skipped while
  -- stealthed, and they come on when the fight ends if you're in that form then.
  EnableWanted(nil, shiftTime)
end

---------------------------------------------------------------------------
-- Hunter's Mark: match hunter tracking to the target's creature type
---------------------------------------------------------------------------
local typeMap -- creature type name (localized and English) -> Track spell ID
local function TrackSpellForType(ctype)
  if not typeMap then
    typeMap = {}
    for id, spell in pairs(TYPE_TRACK) do
      typeMap[TYPE_EN[id]] = spell
      if C_CreatureInfo and C_CreatureInfo.GetCreatureTypeInfo then
        local info = C_CreatureInfo.GetCreatureTypeInfo(id)
        if type(info) == "table" and type(info.name) == "string" then typeMap[info.name] = spell end
      end
    end
  end
  return typeMap[ctype]
end

local function FindHunterTrack(list, spell)
  for _, e in ipairs(list) do
    if e.hunterTrack == spell then return e end
  end
end

-- Queue one matched Track spell. A newer match replaces an older one still waiting.
local function QueueMatch(e, list, combatOK)
  local fresh = OpenPass()
  -- Treat the triggering spell (Hunter's Mark, or the macro's /cast) as just
  -- cast, so the switch never lands on top of it, whatever order the macro uses.
  pass.lastSpell = GetTime()
  for _, o in ipairs(list) do
    if o.hunterTrack and o.key ~= e.key then
      pass.targets[o.key] = nil; pass.report[o.key] = nil; pendingMatch[o.key] = nil
      pass.combatOK[o.key] = nil
    end
  end
  -- Only the matched Track spell may be turned on in combat, not the rest of the pass.
  pass.combatOK[e.key] = combatOK or nil
  pass.targets[e.key] = true
  pass.tries[e.key] = 0
  pass.report[e.key] = e.name
  pendingMatch[e.key] = nil
  if fresh then Step() end
end

-- source: "mark" (automatic, after Hunter's Mark) or "macro" (/ftrack match)
local function Match(unit, source)
  if not db or not IsHunter() then return end
  local label = (source == "mark") and "Mark" or "Macro"
  if UnitIsDeadOrGhost("player") then Debug(label .. ": dead -> skipped"); return end
  if UnitOnTaxi and UnitOnTaxi("player") then Debug(label .. ": on a flight path -> skipped"); return end
  if InPvPInstance() then Debug(label .. ": battleground or arena -> skipped (PvP pause is on)"); return end
  local combat = InCombatLockdown()
  if combat and not db.markCombat then
    Debug(label .. ": in combat -> skipped (in-combat switching is off)"); return
  end

  local okExists, exists = pcall(UnitExists, unit)
  if not okExists or IsSecret(exists) or not exists then
    Debug(("%s: no %s -> no change"):format(label, unit)); return
  end
  local ctype = UnitCreatureType(unit)
  if IsSecret(ctype) then Debug(label .. ": type hidden by the game -> no change"); return end
  if not ctype then Debug(label .. ": target has no creature type -> no change"); return end

  local spell = TrackSpellForType(ctype)
  if not spell then
    Debug(("%s: %s -> no tracking for this type, no change"):format(label, ctype)); return
  end
  local list = Entries()
  ApplyDefaults(list)
  local e = FindHunterTrack(list, spell)
  if not e then
    Debug(("%s: %s -> %s not known by this character, no change"):format(
      label, ctype, SpellName(spell) or ("spell " .. spell)))
    return
  end
  -- Not ticked: the switch lasts until you die or tick a Track spell yourself.
  matched = e.key
  if e.active then
    Debug(("%s: %s -> %s already on, no change"):format(label, ctype, e.name)); return
  end
  DropDeadPass()
  if pass and pass.targets[e.key] then
    -- e.g. a macro with /cast Hunter's Mark + /ftrack match while auto-matching is on
    Debug(("%s: %s -> already switching to %s"):format(label, ctype, e.name)); return
  end
  Debug(("%s: %s -> switching to %s"):format(label, ctype, e.name))
  if source == "mark" and not db.markNoticed then
    db.markNoticed = true
    Print(("Hunter's Mark: switching to %s. /ftrack mark turns this off."):format(e.name))
  end
  -- With in-combat switching on, a switch queued just before the pull may finish in the fight.
  QueueMatch(e, list, combat or db.markCombat)
end

-- After combat or a flight path: finish what it cut off or kept from starting
-- (a login, zoning or resurrection pass, or a Mark match). Anything unticked
-- meanwhile stays off. While something else still blocks (dead, PvP pause,
-- another fight), the work stays pending.
local LANDING_TRIES = 5 -- UnitOnTaxi can still read true for a moment after landing

local function Resume(tries)
  tries = tries or 0
  if NotNow() == "taxi" and tries < LANDING_TRIES then
    C_Timer.After(1, function() Resume(tries + 1) end)
  elseif (next(pendingMatch) or next(pendingEnable)) and CanAct() then
    local list = Entries()
    for _, e in ipairs(list) do
      if pendingMatch[e.key] and e.key == matched then
        if e.active then Debug(e.name .. ": ON") else QueueMatch(e, list, false) end
      end
    end
    wipe(pendingMatch)
    local resume = pendingEnable
    pendingEnable = {}
    local fresh
    for _, e in ipairs(list) do
      local r = resume[e.key]
      if r and Wanted(e) and not e.active and not (pass and pass.targets[e.key]) then
        if fresh == nil then fresh = OpenPass() end
        pass.targets[e.key] = true
        pass.noStealth[e.key] = r.noStealth or nil
      end
    end
    if fresh then Debug("Resuming tracking"); Step() end
  end
  UpdateReminder()
end

local function HasPending() return next(pendingMatch) ~= nil or next(pendingEnable) ~= nil end

-- The Mark's Track spell went off and isn't being (or waiting to be) turned on:
-- you switched it off or picked another. Forget the switch, so it isn't turned back on.
local function DropMatchIfOff()
  if not matched or pendingMatch[matched] or (pass and pass.targets[matched]) then return end
  for _, e in ipairs(Entries()) do
    if e.key == matched then
      if not e.active then matched = nil end
      return
    end
  end
end

-- A pending tracking that is on now is done: drop it, so switching it off by
-- hand later isn't undone at the end of the next fight.
local function PrunePending()
  if not next(pendingEnable) then return end
  for _, e in ipairs(Entries()) do
    if e.active then pendingEnable[e.key] = nil end
  end
end

local markName
local notMark = {} -- spell IDs already known not to be Hunter's Mark (Auto Shot, ...)
local function IsHuntersMark(spellID)
  if type(spellID) ~= "number" or IsSecret(spellID) then return false end
  if HUNTERS_MARK[spellID] then return true end
  if notMark[spellID] then return false end
  markName = markName or SpellName(1130)
  if not markName then return false end
  local name = SpellName(spellID)
  if name == markName then return true end
  if name then notMark[spellID] = true end
  return false
end

---------------------------------------------------------------------------
-- Reminder icon
---------------------------------------------------------------------------
local reminder = CreateFrame("Button", "ForeverTrackReminder", UIParent)
reminder:SetSize(44, 44)
reminder:SetPoint("CENTER", UIParent, "CENTER", 0, 180)
reminder:SetMovable(true)
reminder:EnableMouse(true)
reminder:RegisterForDrag("LeftButton")
reminder:RegisterForClicks("AnyUp")
reminder:SetClampedToScreen(true)
reminder:Hide()

reminder.icon = reminder:CreateTexture(nil, "ARTWORK")
reminder.icon:SetAllPoints()
reminder.icon:SetTexture(134400) -- placeholder; replaced by the tracking's own icon

reminder.text = reminder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
reminder.text:SetPoint("TOP", reminder, "BOTTOM", 0, -4)
reminder.text:SetTextColor(1, 0.3, 0.3)

local pulse = reminder:CreateAnimationGroup()
pulse:SetLooping("BOUNCE")
local fade = pulse:CreateAnimation("Alpha")
fade:SetFromAlpha(1)
fade:SetToAlpha(0.35)
fade:SetDuration(0.8)

local function HideReminder() reminder:Hide(); pulse:Stop() end

local refreshDue -- set while a Refresh is scheduled (after zoning, login or death)

function UpdateReminder()
  -- pass: still turning trackings on one by one; Step() calls us when done.
  -- refreshDue: a Refresh is coming, and it shows the reminder if it's still needed.
  DropDeadPass()
  if not db or not db.reminder or pass or refreshDue or InCombatLockdown() or UnitIsDeadOrGhost("player")
      or (UnitOnTaxi and UnitOnTaxi("player")) or InPvPInstance() then
    HideReminder(); return
  end
  local missing = Missing()
  if #missing == 0 then HideReminder(); return end

  reminder.icon:SetTexture(missing[1].texture or 134400)
  if #missing == 1 then
    reminder.text:SetText(missing[1].name .. " off")
  else
    reminder.text:SetText(("%s + %d more off"):format(missing[1].name, #missing - 1))
  end
  reminder.missing = missing
  reminder:Show()
  if not pulse:IsPlaying() then pulse:Play() end
end

reminder:SetScript("OnDragStart", function(self)
  if IsShiftKeyDown() then self:StartMoving() end
end)
reminder:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  local p, _, rp, x, y = self:GetPoint()
  db.point = { p, rp, x, y }
end)
reminder:SetScript("OnClick", function()
  if InCombatLockdown() then return end
  EnableAllWanted()
end)
reminder:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine("ForeverTrack")
  for _, e in ipairs(self.missing or {}) do
    GameTooltip:AddLine("|T" .. (e.texture or 134400) .. ":14|t " .. e.name .. " is off", 1, 0.5, 0.5)
  end
  GameTooltip:AddLine("Click to turn them back on.", 1, 1, 1)
  GameTooltip:AddLine("Shift-drag to move. /ftrack for options.", 0.7, 0.7, 0.7)
  GameTooltip:Show()
end)
reminder:SetScript("OnLeave", function() GameTooltip:Hide() end)

---------------------------------------------------------------------------
-- Options panel (Esc > Options > AddOns > ForeverTrack)
---------------------------------------------------------------------------
local panel = CreateFrame("Frame")
panel.name = "ForeverTrack"
panel.rows = {}
local settingsCategory

local function MakeCheck(parent, label, tooltip, onClick)
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(26, 26)
  cb.label = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
  cb.label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
  cb.label:SetText(label)
  cb:SetScript("OnClick", function(self) onClick(self:GetChecked() and true or false) end)
  if tooltip then
    cb:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(tooltip, 1, 1, 1, true); GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  return cb
end

local RefreshPanel
local function BuildPanel()
  if panel.built then return end
  panel.built = true

  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 16, -16)
  title:SetText("ForeverTrack")

  local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
  sub:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
  sub:SetJustifyH("LEFT")
  sub:SetText("Ticked trackings are turned back on at login, after zoning and after death. "
    .. "Settings are saved per character. Only trackings this character has are listed.")

  panel.auto = MakeCheck(panel, "Turn tracking on automatically",
    "Off = reminder only. ForeverTrack never changes tracking in combat.",
    function(v) db.auto = v end)
  panel.auto:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", -2, -10)

  panel.rem = MakeCheck(panel, "Show reminder icon when a ticked tracking is off",
    nil, function(v) db.reminder = v; UpdateReminder() end)
  panel.rem:SetPoint("TOPLEFT", panel.auto, "BOTTOMLEFT", 0, -2)

  panel.pvp = MakeCheck(panel, "Pause in battlegrounds and arenas",
    "No tracking changes and no reminder while you're in a battleground or arena.",
    function(v) db.pausePvP = v; UpdateReminder() end)
  panel.pvp:SetPoint("TOPLEFT", panel.rem, "BOTTOMLEFT", 0, -2)

  panel.rez = MakeCheck(panel, "Wait after you come back to life",
    "After a resurrection or a spirit healer, wait before turning tracking on, "
    .. "so you can eat, drink or buff first. Off: about 1 s.",
    function(v) db.rezWait = v; RefreshPanel() end)
  panel.rez:SetPoint("TOPLEFT", panel.pvp, "BOTTOMLEFT", 0, -2)
  local slider = CreateFrame("Slider", nil, panel, "OptionsSliderTemplate")
  slider:SetPoint("LEFT", panel.rez.label, "RIGHT", 16, 0)
  slider:SetWidth(140)
  slider:SetMinMaxValues(REZ_MIN, REZ_MAX)
  slider:SetValueStep(1)
  if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
  for _, k in ipairs({ "Low", "High", "Text" }) do
    if type(slider[k]) == "table" and slider[k].SetText then slider[k]:SetText("") end
  end
  slider.value = slider:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  slider.value:SetPoint("LEFT", slider, "RIGHT", 8, 0)
  slider:SetScript("OnValueChanged", function(self, v)
    v = math.floor((tonumber(v) or 10) + 0.5)
    db.rezDelay = math.min(REZ_MAX, math.max(REZ_MIN, v))
    self.value:SetText(db.rezDelay .. " s")
  end)
  panel.rezSlider = slider

  -- Hunters only (shown in RefreshPanel)
  panel.mark = MakeCheck(panel, "Match tracking to Hunter's Mark target",
    "When you cast Hunter's Mark, switch your hunter tracking to the target's type "
    .. "(Beast, Humanoid, ...). Nothing happens, and no extra GCD, if it's already on. "
    .. "Your ticked Track spell comes back after you die. "
    .. "On by default if you have the Improved Tracking talent. "
    .. "For a macro, put /ftrack match after any spell.",
    function(v) db.markMatch = v end)
  panel.mark:SetPoint("TOPLEFT", panel.rez, "BOTTOMLEFT", 0, -2)
  panel.markCombat = MakeCheck(panel, "Also switch in combat",
    "Lets Hunter's Mark and /ftrack match switch tracking during a fight. "
    .. "The switch costs a GCD about 1.5 s after the Mark.",
    function(v) db.markCombat = v end)
  panel.markCombat:SetPoint("TOPLEFT", panel.mark, "BOTTOMLEFT", 0, -2)

  -- Druids only (shown in RefreshPanel)
  panel.form = MakeCheck(panel, "Turn form trackings on when you shift",
    "After you change form, turn on ticked trackings that only exist in that form "
    .. "(Track Humanoids in Cat Form). Costs a GCD about 1.5 s after the shift, only when "
    .. "one is off. In combat, it waits for the fight to end. Skipped while stealthed. "
    .. "Needs automatic tracking on.",
    function(v) db.formEnable = v end)
  panel.form:SetPoint("TOPLEFT", panel.rez, "BOTTOMLEFT", 0, -2)

  local header = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  header:SetPoint("TOPLEFT", panel.rez, "BOTTOMLEFT", 2, -14)
  header:SetText("Keep these on:")
  panel.header = header

  -- The tracking list can be longer than the panel, so it lives in a scroll frame.
  local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", header, "BOTTOMLEFT", -4, -6)
  scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -30, 12)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(1, 1)
  scroll:SetScrollChild(content)
  scroll:HookScript("OnSizeChanged", function(_, w) content:SetWidth(w or 1) end)
  panel.scroll, panel.list = scroll, content
end

function RefreshPanel()
  if not db then return end
  BuildPanel()
  panel.auto:SetChecked(db.auto)
  panel.rem:SetChecked(db.reminder)
  panel.pvp:SetChecked(db.pausePvP)
  panel.rez:SetChecked(db.rezWait)
  panel.rezSlider:SetValue(db.rezDelay)
  panel.rezSlider.value:SetText(db.rezDelay .. " s")
  panel.rezSlider:SetShown(db.rezWait)
  panel.rezSlider.value:SetShown(db.rezWait)

  local hunter = IsHunter()
  local last = panel.rez
  panel.mark:SetShown(hunter)
  panel.mark:SetChecked(MarkMatchOn())
  panel.markCombat:SetShown(hunter)
  panel.markCombat:SetChecked(db.markCombat)
  if hunter then last = panel.markCombat end
  local druid = IsDruid()
  panel.form:SetShown(druid)
  panel.form:SetChecked(db.formEnable)
  if druid then last = panel.form end
  panel.header:ClearAllPoints()
  panel.header:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 2, -14)

  local list = Entries()
  ApplyDefaults(list)
  for _, row in ipairs(panel.rows) do row:Hide() end

  local ROW_H = 26
  local anchor, lastWasSpell, height = nil, true, 0
  for i, e in ipairs(list) do
    local row = panel.rows[i]
    if not row then
      row = MakeCheck(panel.list, "", nil, function() end)
      row.icon = row:CreateTexture(nil, "ARTWORK")
      row.icon:SetSize(18, 18)
      row.icon:SetPoint("LEFT", row, "RIGHT", 4, 0)
      row.label:ClearAllPoints()
      row.label:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
      panel.rows[i] = row
    end
    local gap = (lastWasSpell and not e.isSpell) and 12 or 2
    lastWasSpell = e.isSpell
    row:ClearAllPoints()
    if anchor then
      row:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -gap)
      height = height + gap + ROW_H
    else
      row:SetPoint("TOPLEFT", panel.list, "TOPLEFT", 0, 0)
      height = ROW_H
    end
    row.icon:SetTexture(e.texture or 134400)
    row.label:SetText(e.name .. (e.active and "  |cff33ff33(on)|r" or "  |cff999999(off)|r"))
    row:SetChecked(db.want[e.key] and true or false)
    row:SetScript("OnClick", function(self)
      SetWant(e, self:GetChecked(), list)
      if db.want[e.key] then EnableWanted(e.key) end
      C_Timer.After(0.3, function() if panel:IsVisible() then RefreshPanel() end UpdateReminder() end)
    end)
    row:Show()
    anchor = row
  end
  panel.list:SetWidth(math.max(1, panel.scroll:GetWidth() or 1))
  panel.list:SetHeight(math.max(1, height))
end

panel:SetScript("OnShow", RefreshPanel)

local function RegisterPanel()
  if Settings and Settings.RegisterCanvasLayoutCategory then
    settingsCategory = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(settingsCategory)
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
  end
end

local function OpenPanel()
  if settingsCategory and Settings and Settings.OpenToCategory then
    Settings.OpenToCategory(settingsCategory:GetID())
  elseif InterfaceOptionsFrame_OpenToCategory then
    InterfaceOptionsFrame_OpenToCategory(panel)
  end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
-- Auto re-enable only on "tracking got reset" moments (login, zoning, death).
-- If you switch one off by hand mid-session, it stays off and the reminder shows.
-- At login the tracking menu can still be empty when Refresh runs. Then try again
-- every MENU_RETRY_DELAY seconds, or as soon as the menu reports a change, until
-- it has entries. One chain at a time, so the login burst of events can't stack them.
local MENU_RETRY_DELAY = 2
local MENU_RETRIES = 15   -- about 30 s; a character with no trackings at all stops here
local menuTries           -- set while waiting for the menu to fill

local Refresh
local function RetryRefresh()
  if menuTries then Refresh(true) end -- nil: the menu filled in the meantime
end

function Refresh(retry)
  local list = Entries()
  if #list == 0 then
    if menuTries and not retry then return end -- already waiting
    if not menuTries then Debug("Tracking menu is empty, waiting for it to load") end
    menuTries = (menuTries or 0) + 1
    if menuTries > MENU_RETRIES then
      menuTries = nil
      Debug("Tracking menu still empty, giving up until the next zone change")
      return
    end
    C_Timer.After(MENU_RETRY_DELAY, RetryRefresh)
    return
  end
  menuTries = nil
  ApplyDefaults(list)
  MigrateGroups(list)
  if db.auto then EnableAllWanted() end
  UpdateReminder()
end

-- One Refresh for a burst of events: each request pushes the run back to at least
-- its own delay, so login (3 s) isn't cut short by the zone event (1 s), and a
-- resurrection delay isn't cut short by zoning.
local function RefreshWhenDue()
  if not refreshDue or GetTime() < refreshDue - 0.01 then return end -- a later timer runs it
  refreshDue = nil
  Refresh()
end

local function ScheduleRefresh(delay)
  local due = GetTime() + delay
  if refreshDue and refreshDue >= due then return end
  refreshDue = due
  C_Timer.After(delay, RefreshWhenDue)
end

local function RezDelay()
  if not db.rezWait then return 1 end
  local d = tonumber(db.rezDelay) or 10
  return math.min(REZ_MAX, math.max(REZ_MIN, d))
end

-- v1.0 saved { want = { minerals = bool, treasure = bool } }
local function Migrate(saved)
  local w = saved.want
  if type(w) ~= "table" then saved.want = {}; return end
  if w.minerals ~= nil then w["spell:2580"] = w.minerals; w.minerals = nil end
  if w.treasure ~= nil then w["spell:2481"] = w.treasure; w.treasure = nil end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("PLAYER_ALIVE")
ev:RegisterEvent("PLAYER_UNGHOST")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("MINIMAP_UPDATE_TRACKING")
ev:RegisterEvent("SKILL_LINES_CHANGED")
-- UPDATE_SHAPESHIFT_FORM: druids only, registered once the class is known (RegisterClassEvents).

-- Event names differ between clients, and registering an unknown one raises an
-- error that would stop the rest of this file loading. Register these carefully.
local function TryRegister(name)
  if C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid(name) then return end
  pcall(ev.RegisterEvent, ev, name)
end
TryRegister("LEARNED_SPELL_IN_SKILL_LINE") -- modern client
TryRegister("LEARNED_SPELL_IN_TAB")        -- older clients
TryRegister("PLAYER_CONTROL_LOST")         -- flight path starts
TryRegister("PLAYER_CONTROL_GAINED")       -- flight path ends
if ev.RegisterUnitEvent then
  pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
else
  TryRegister("UNIT_SPELLCAST_SUCCEEDED")
end

local function RegisterClassEvents()
  if IsDruid() then ev:RegisterEvent("UPDATE_SHAPESHIFT_FORM") end
end

ev:SetScript("OnEvent", function(_, event, arg1, _, arg3)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON then return end
    ForeverTrackDB = ForeverTrackDB or {}
    Migrate(ForeverTrackDB)
    for k, v in pairs(DEFAULTS) do
      if ForeverTrackDB[k] == nil then
        ForeverTrackDB[k] = (type(v) == "table") and {} or v
      end
    end
    db = ForeverTrackDB
    if db.point then
      reminder:ClearAllPoints()
      reminder:SetPoint(db.point[1], UIParent, db.point[2], db.point[3], db.point[4])
    end
    RegisterPanel()
    RegisterClassEvents()
    return
  end
  if not db then return end
  if event == "PLAYER_ENTERING_WORLD" then RegisterClassEvents() end

  if event == "UNIT_SPELLCAST_SUCCEEDED" then
    -- arg1 = unit, arg3 = spell ID
    if arg1 ~= "player" then return end
    if not (type(arg3) == "number" and not IsSecret(arg3) and AUTO_REPEAT[arg3]) then
      lastCast = GetTime()
    end
    if IsHunter() and IsHuntersMark(arg3) and MarkMatchOn() then
      Match("target", "mark")
    end
  elseif event == "PLAYER_REGEN_DISABLED" then
    HideReminder()
  elseif event == "PLAYER_CONTROL_LOST" then
    -- Hide the reminder on a flight path. UnitOnTaxi may lag the event, so check a moment later.
    C_Timer.After(0.5, UpdateReminder)
  elseif event == "PLAYER_CONTROL_GAINED" then
    -- Landed (or a stun ended): finish what the flight path cut off, then show the reminder.
    C_Timer.After(0.5, function() Resume() end)
  elseif event == "MINIMAP_UPDATE_TRACKING" or event == "PLAYER_REGEN_ENABLED" then
    if event == "MINIMAP_UPDATE_TRACKING" then
      PrunePending()
      DropMatchIfOff()
      -- The menu loaded while Refresh was waiting for it: run it now.
      if menuTries and NumTrackingTypes() > 0 then Refresh() end
    end
    -- After combat, with work pending, Resume shows the reminder if it's still needed;
    -- showing it now would flash it for half a second.
    if not (event == "PLAYER_REGEN_ENABLED" and HasPending()) then UpdateReminder() end
    if panel:IsVisible() then RefreshPanel() end
    if event == "PLAYER_REGEN_ENABLED" then C_Timer.After(0.5, function() Resume() end) end
  elseif event == "UPDATE_SHAPESHIFT_FORM" then
    -- e.g. druid Track Humanoids only exists in Cat Form
    C_Timer.After(0.5, UpdateReminder)
    if IsDruid() and ShapeshiftChanged() then
      -- Give the tracking menu a moment to update; Step() still waits out the
      -- shift's GCD, counted from the shift itself.
      local shiftTime = GetTime()
      C_Timer.After(1, function() EnableAfterShift(shiftTime) end)
    end
  else
    -- Dying cleared tracking: the ticked hunter Track spell comes back, not the Mark's.
    local rez = event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST"
    if rez then matched = nil end
    ScheduleRefresh(event == "PLAYER_ENTERING_WORLD" and 3 or rez and RezDelay() or 1)
    if rez and db.rezWait then UpdateReminder() end
  end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function List()
  local list = Entries()
  ApplyDefaults(list)
  if #list == 0 then Print("No trackings available on this character.") return end
  for i, e in ipairs(list) do
    Print(("%d. |T%s:14|t %s - %s%s"):format(i, tostring(e.texture or 134400), e.name,
      e.active and "|cff33ff33ON|r" or "|cff999999off|r",
      db.want[e.key] and " |cffffd200(kept on)|r" or ""))
  end
  Print(("auto=%s, reminder=%s. /ftrack toggle <number or name>"):format(
    tostring(db.auto), tostring(db.reminder)))
end

local function Toggle(arg)
  local list = Entries()
  ApplyDefaults(list)
  local n = tonumber(arg)
  local hit = n and list[n]
  if not hit and arg ~= "" then
    for _, e in ipairs(list) do
      if e.name:lower():find(arg, 1, true) then hit = e; break end
    end
  end
  if not hit then Print("No tracking matches '" .. arg .. "'. Try /ftrack list.") return end
  SetWant(hit, not db.want[hit.key], list)
  Print(hit.name .. (db.want[hit.key] and " will be kept on." or " is no longer managed."))
  -- Like ticking it in the panel: turn on this one tracking, nothing else.
  if db.want[hit.key] then EnableWanted(hit.key) end
end

SLASH_FOREVERTRACK1 = "/ftrack"
SLASH_FOREVERTRACK2 = "/forevertrack"
SlashCmdList.FOREVERTRACK = function(msg)
  local cmd, arg = (msg or ""):match("^(%S*)%s*(.-)%s*$")
  cmd, arg = cmd:lower(), arg:lower()
  if cmd == "" or cmd == "config" or cmd == "options" then
    OpenPanel(); return
  elseif cmd == "list" or cmd == "status" then
    List(); return
  elseif cmd == "toggle" or cmd == "t" then
    Toggle(arg)
  elseif cmd == "minerals" then
    Toggle("find minerals")
  elseif cmd == "treasure" then
    Toggle("find treasure")
  elseif cmd == "auto" then
    db.auto = not db.auto
    Print("auto-enable " .. (db.auto and "on" or "off"))
  elseif cmd == "reminder" then
    db.reminder = not db.reminder
    Print("reminder " .. (db.reminder and "on" or "off"))
  elseif cmd == "pvp" then
    db.pausePvP = not db.pausePvP
    Print("pause in battlegrounds and arenas " .. (db.pausePvP and "on" or "off"))
    UpdateReminder()
    return
  elseif cmd == "match" then
    Match(arg ~= "" and arg or "target", "macro")
    return
  elseif cmd == "mark" then
    db.markMatch = not MarkMatchOn()
    Print("Hunter's Mark matching: " .. (db.markMatch and "ON" or "OFF"))
    return
  elseif cmd == "rezdelay" then
    local n = tonumber(arg)
    if arg == "off" then
      db.rezWait = false
    elseif arg == "on" then
      db.rezWait = true
    elseif n then
      db.rezWait = true
      db.rezDelay = math.min(REZ_MAX, math.max(REZ_MIN, math.floor(n + 0.5)))
    elseif arg == "" then
      db.rezWait = not db.rezWait
    else
      Print(("/ftrack rezdelay [on | off | %d-%d seconds]"):format(REZ_MIN, REZ_MAX)); return
    end
    Print(db.rezWait and ("After you come back to life, wait %d s before turning tracking on."):format(RezDelay())
      or "After you come back to life, tracking comes on right away.")
    if panel:IsVisible() then RefreshPanel() end
    return
  elseif cmd == "markcombat" then
    db.markCombat = not db.markCombat
    Print("In-combat switching: " .. (db.markCombat and "ON" or "OFF"))
    return
  elseif cmd == "form" then
    db.formEnable = not db.formEnable
    Print("Form trackings on shapeshift: " .. (db.formEnable and "ON" or "OFF")
      .. (db.auto and "" or " (auto-enable is off, so nothing happens)"))
    return
  elseif cmd == "debug" then
    db.debug = not db.debug
    Print("Debug messages: " .. (db.debug and "ON" or "OFF"))
    return
  elseif cmd == "on" then
    -- The only command that turns trackings on
    EnableAllWanted()
  else
    Print("/ftrack (options) | list | toggle <n|name> | on | auto | reminder | pvp"
      .. " | rezdelay [on|off|seconds] | match [unit] | mark | markcombat | form | debug")
    return
  end
  UpdateReminder()
end
