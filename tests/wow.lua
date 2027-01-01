-- A small fake of the WoW Forever client, enough to load ForeverTrack.lua and
-- drive its events. Not a full API: unknown frame methods are no-ops.
-- Usage: local W = dofile("tests/wow.lua"); W.reset{...}; W.load(); W.fire(...)

local W = {}

---------------------------------------------------------------------------
-- Clock and timers
---------------------------------------------------------------------------
local now, timers, seq

local function After(delay, fn)
  seq = seq + 1
  timers[#timers + 1] = { at = now + delay, seq = seq, fn = fn }
end

-- Run every timer due within `sec` seconds, in time order.
function W.advance(sec)
  local stop = now + sec
  while true do
    local best
    for i, t in ipairs(timers) do
      if t.at <= stop and (not best or t.at < timers[best].at
          or (t.at == timers[best].at and t.seq < timers[best].seq)) then
        best = i
      end
    end
    if not best then break end
    local t = table.remove(timers, best)
    if t.at > now then now = t.at end
    -- Like the client: an error in a timer is reported and play goes on.
    local ok, err = pcall(t.fn)
    if not ok then W.errors[#W.errors + 1] = tostring(err) end
  end
  now = stop
end

-- Lose every pending timer, as if a callback chain had died.
function W.dropTimers() timers = {} end
function W.pendingTimers() return #timers end
function W.now() return now end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local frames
local Frame = {}
-- Methods are capitalized; lowercase keys are the addon's own fields (nil until set).
Frame.__index = function(_, k)
  if Frame[k] then return Frame[k] end
  if type(k) ~= "string" or not k:match("^%u") then return nil end
  if k:sub(1, 6) == "Create" then
    return function() return W.newFrame() end
  end
  return function() end
end

function W.newFrame(name)
  local f = setmetatable({ _scripts = {}, _events = {}, _shown = true }, Frame)
  frames[#frames + 1] = f
  if name then W.named[name] = f end
  return f
end
function Frame:SetScript(k, fn) self._scripts[k] = fn end
function Frame:HookScript(k, fn) self._scripts[k] = fn end
function Frame:GetScript(k) return self._scripts[k] end
function Frame:RegisterEvent(e) self._events[e] = true end
function Frame:RegisterUnitEvent(e) self._events[e] = true end
function Frame:SetChecked(v) self._checked = v and true or false end
function Frame:GetChecked() return self._checked end
function Frame:Show() self._shown = true end
function Frame:Hide() self._shown = false end
function Frame:SetShown(v) self._shown = v and true or false end
function Frame:IsShown() return self._shown end
function Frame:IsVisible() return false end
function Frame:IsPlaying() return false end
function Frame:GetWidth() return 300 end
function Frame:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
function Frame:GetID() return 1 end
function Frame:SetTexture(t) self._texture = t end
function Frame:GetTexture() return self._texture end
function Frame:SetText(t) self._text = t end
function Frame:GetText() return self._text end

---------------------------------------------------------------------------
-- Game state
---------------------------------------------------------------------------
-- A tracking entry: { name, spellID, active, form = n (only exists in that form),
--                     hunter = true (one hunter track on at a time),
--                     texture = id (default 134400), noTexture = true (no icon) }
local S

local GCD = 1.5

function W.reset(opts)
  now, timers, seq, frames = 100, {}, 0, {}
  W.named, W.errors = {}, {}
  S = {
    class = opts.class or "WARRIOR",
    trackings = opts.trackings or {},
    form = 0, combat = false, dead = false, stealthed = false, taxi = false,
    setErrors = 0,    -- the next n SetTracking calls raise a Lua error
    gcdStart = 0, gcdDur = 0,
    casts = 0,        -- SetTracking calls that started a spell
    failedCasts = 0,  -- SetTracking calls made during the GCD (the game refuses them)
    target = nil,     -- { type = "Beast" }
    menuEmpty = opts.menuEmpty or false, -- the tracking menu hasn't loaded yet
    known = opts.known or {}, -- [spellID] = true: passives and talents the player has
    instance = opts.instance or "none", -- IsInInstance kind: "none", "pvp", "arena", "party", ...
    menuReads = 0,    -- GetNumTrackingTypes calls: one per read of the tracking menu
  }
  W.state = S
  W.printed = {}
  W.installGlobals()
end

local function visible()
  local out = {}
  if S.menuEmpty then return out end
  for _, t in ipairs(S.trackings) do
    if not t.form or t.form == S.form then out[#out + 1] = t end
  end
  return out
end

local function startGCD() S.gcdStart, S.gcdDur = now, GCD end
local function onGCD() return now < S.gcdStart + S.gcdDur end

function W.tracking(name)
  for _, t in ipairs(S.trackings) do if t.name == name then return t end end
  error("no tracking named " .. name)
end

---------------------------------------------------------------------------
-- Events and actions
---------------------------------------------------------------------------
function W.fire(event, ...)
  for _, f in ipairs(frames) do
    if f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
  end
end

-- Player casts a spell: starts the GCD. `reportedGCD0` mimics Forever's quirk
-- where the GCD still reads 0 inside UNIT_SPELLCAST_SUCCEEDED.
-- hideGCD: seconds after the cast during which the GCD still reads 0.
function W.cast(spellID, hideGCD)
  if hideGCD then S.gcdHiddenUntil = now + hideGCD end
  startGCD()
  local s, d = S.gcdStart, S.gcdDur
  S.gcdStart, S.gcdDur = 0, 0
  W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-guid", spellID)
  S.gcdStart, S.gcdDur = s, d
end

function W.shift(form)
  S.form = form
  startGCD()
  W.fire("UPDATE_SHAPESHIFT_FORM")
  W.fire("MINIMAP_UPDATE_TRACKING")
end

function W.setCombat(on)
  S.combat = on
  W.fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end

-- Dying clears every tracking; coming back fires PLAYER_ALIVE (or PLAYER_UNGHOST).
function W.die()
  S.dead = true
  for _, t in ipairs(S.trackings) do t.active = false end
  W.fire("PLAYER_DEAD")
  W.fire("MINIMAP_UPDATE_TRACKING")
end
function W.revive(event)
  S.dead = false
  W.fire(event or "PLAYER_ALIVE")
end

-- Zone into an instance of this kind ("pvp", "arena", "none", ...).
function W.zoneTo(kind)
  S.instance = kind
  W.fire("ZONE_CHANGED_NEW_AREA")
end

function W.slash(msg) SlashCmdList.FOREVERTRACK(msg) end

-- Tick (or re-tick) a tracking in the options panel, as a click would.
function W.tickInPanel(name)
  W.panel:GetScript("OnShow")(W.panel)
  for _, row in ipairs(W.panel.rows) do
    if row._shown and (row.label:GetText() or ""):sub(1, #name) == name then
      row:SetChecked(true)
      row:GetScript("OnClick")(row)
      return
    end
  end
  error("no panel row for " .. name)
end

function W.reminderShown() return W.named.ForeverTrackReminder:IsShown() end
function W.reminderTexture() return W.named.ForeverTrackReminder.icon:GetTexture() end

function W.load(addonFile)
  local chunk = assert(loadfile(addonFile or "ForeverTrack.lua"))
  chunk("ForeverTrack", {})
  W.fire("ADDON_LOADED", "ForeverTrack")
end

function W.login()
  W.fire("PLAYER_ENTERING_WORLD")
  W.advance(15)
end

---------------------------------------------------------------------------
-- Globals
---------------------------------------------------------------------------
function W.installGlobals()
  local G = _G
  G.ForeverTrackDB = nil
  G.SlashCmdList = {}
  G.UIParent = W.newFrame()
  G.GameTooltip = W.newFrame()
  G.CreateFrame = function(_, name) return W.newFrame(name) end
  G.geterrorhandler = function()
    return function(err) W.errors[#W.errors + 1] = tostring(err) end
  end
  G.print = function(msg) W.printed[#W.printed + 1] = tostring(msg) end
  G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
  G.GetTime = function() return now end
  G.C_Timer = { After = After }
  G.InCombatLockdown = function() return S.combat end
  G.UnitIsDeadOrGhost = function() return S.dead end
  G.UnitOnTaxi = function() return S.taxi end
  G.UnitClass = function() return S.class, S.class end
  G.UnitExists = function(unit) return unit == "target" and S.target ~= nil end
  G.UnitCreatureType = function() return S.target and S.target.type end
  G.UnitCastingInfo = function() return nil end
  G.UnitChannelInfo = function() return nil end
  G.IsInInstance = function() return S.instance ~= "none", S.instance end
  G.IsShiftKeyDown = function() return false end
  G.IsStealthed = function() return S.stealthed end
  G.GetShapeshiftForm = function() return S.form end
  G.GetSpellCooldown = function(id)
    if id == 61304 then
      if now < (S.gcdHiddenUntil or 0) then return 0, 0 end
      return S.gcdStart, S.gcdDur
    end
    return 0, 0
  end
  G.GetSpellInfo = function(id) return "Spell " .. id end
  G.IsPlayerSpell = function(id) return S.known[id] or false end
  G.C_Spell = nil
  G.C_CreatureInfo = nil
  G.C_EventUtils = nil
  G.Settings = {
    RegisterCanvasLayoutCategory = function(frame)
      W.panel = frame
      return W.newFrame()
    end,
    RegisterAddOnCategory = function() end,
    OpenToCategory = function() end,
  }
  G.C_Minimap = {
    GetNumTrackingTypes = function() S.menuReads = S.menuReads + 1; return #visible() end,
    GetTrackingInfo = function(i)
      local t = visible()[i]
      if not t then return nil end
      local texture = (not t.noTexture) and (t.texture or 134400) or nil
      return { name = t.name, texture = texture, active = t.active,
               type = t.spellID and "spell" or "other", spellID = t.spellID }
    end,
    SetTracking = function(i, on)
      if S.setErrors > 0 then
        S.setErrors = S.setErrors - 1
        error("fake SetTracking error")
      end
      local t = visible()[i]
      assert(t, "SetTracking on an index that isn't in the menu: " .. tostring(i))
      if not on then t.active = false; return end
      if t.spellID then
        if onGCD() then S.failedCasts = S.failedCasts + 1; return end
        S.casts = S.casts + 1
        startGCD()
        -- Trackings in one group can't be on together: hunter Track spells, and
        -- Find Herbs with Find Minerals.
        local g = t.group or (t.hunter and "hunter")
        if g then
          for _, o in ipairs(S.trackings) do
            if (o.group or (o.hunter and "hunter")) == g then o.active = false end
          end
        end
      end
      t.active = true
      W.fire("MINIMAP_UPDATE_TRACKING")
    end,
  }
end

return W
