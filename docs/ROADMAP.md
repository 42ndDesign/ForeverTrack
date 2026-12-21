# ForeverTrack roadmap

Planned releases, in order. Rewritten 2026-12-15 after a code audit of v1.3.0, a survey of about 25 tracking
addons for Classic, retail and Forever, and research into the Forever client (1.60.1, Interface 16001).

Bugs listed here were found by reading the code. They have not been reproduced in game or in the tests.

## What we know about the client

Verified in game (hunter tester, 2026-11-11):

- `C_Minimap.SetTracking` works from addon code in combat, including from timers.
- Hunter Track spells are mutually exclusive. Find Minerals and Find Treasure run together.
- Right after a cast, the GCD can still read 0 in `UNIT_SPELLCAST_SUCCEEDED`.

Confirmed by the maintainer (2026-12-15):

- `UnitCreatureType("target")` is readable in open-world combat. It is hidden only in dungeons.

From Blizzard's UI source and the wiki:

- `C_Minimap.SetTracking` is not protected. Its only restriction is that it won't accept a secret argument.
- The player's own casts, `GetShapeshiftForm` and `IsStealthed` are not secret. `UnitCreatureType` and the
  start and duration of cooldowns can be.
- Forever has the Addon Compartment, the Settings API and Edit Mode. LibDBIcon ships a Forever build.
- Patch 1.60.2 is on PTR. 1.60.1 reskinned the minimap header.

Reported by other addon authors, not verified by us:

- Find Herbs, Find Minerals and Find Fish may be mutually exclusive (LiteTracker; Vigie and Better Tracking
  alternate them). The maintainer has heard the same but can't test it. Treat it as likely.
- Creature types are also hidden in raids (Hunter's Reminder, Arc Track).
- Dying removes tracking because tracking spells are buffs (Vigie).

## Needs an in-game check

1. Can Find Herbs and Find Minerals be on together? What about Find Fish? Until someone checks, v1.4 item 6
   handles both answers at run time.
2. Does casting a tracking spell stand you up from eating or drinking, or break stealth? If stealth is safe,
   the druid stealth guard can go.

## Shipped in v1.3.0 (untested in game)

- **Druid forms: auto-enable on shift.** `formEnable` / `/ftrack form`, default on. No druid tester. Watch
  for reports of a swallowed shift, casts while stealthed, or Lua errors on shapeshift.

## Shipped in v1.3.1 (2026-12-15, not yet tested in game)

Bug fixes from the audit, each covered by a scenario test.

- Only `/ftrack on` turns every missing tracking on. `toggle`, `minerals` and `treasure` turn on just the
  tracking they tick, as the options panel does. `auto` and `reminder` turn nothing on.
- A Lua error in a step drops the pass and goes to the error handler. A pass more than 5 s past its
  deadline has lost its timers and is dropped too.
- `combatOK` and `noStealth` are per tracking, so an in-combat Mark switch no longer lets the rest of the
  pass cast in combat.
- The reminder hides on a flight path (`PLAYER_CONTROL_LOST` / `GAINED`). Landing doesn't re-enable; v1.4.0
  added that.
- The reminder icon falls back to the default, and debug lines give the real reason a Mark switch failed.

## v1.4: reliability

Each item ships on its own, as it's finished.

1. ~~**Resume after combat.**~~ Done in v1.4.0. Trackings a pass couldn't turn on because of combat or a
   flight path, or that a pass never started for, are kept in `pendingEnable` (Mark matches in
   `pendingMatch`) and turned on at `PLAYER_REGEN_ENABLED` and on landing (`PLAYER_CONTROL_GAINED`), if still
   ticked and off. Death and the PvP pause aren't kept: resurrection and zoning run a full pass.
2. ~~**Druids who shift in combat**~~ Done in v1.4.1. A shift in combat goes through `EnableWanted`, which keeps
   the trackings pending (with the stealth guard) for the end of the fight. Only trackings in the menu then,
   so in the form you're in, are turned on.
3. ~~**Retry when the tracking menu is empty at login.**~~ Done in v1.4.2. When `Refresh` finds the menu
   empty, it retries every 2 s for about 30 s, or at once on `MINIMAP_UPDATE_TRACKING` once the menu has
   entries. One retry chain at a time.
4. ~~**Count the player's own casts.**~~ Done in v1.4.3. Every player `UNIT_SPELLCAST_SUCCEEDED` sets
   `lastCast`, and a tracking cast waits `GCD_FALLBACK` after it. Auto Shot and wand Shoot are skipped: they
   report a cast on every shot but don't trigger the GCD.
Not planned: **v1.4.4** came from a hunter's one-star review. Hunter's Mark matching is on by default only with
the Improved Tracking talent (spell 24293, found with `IsPlayerSpell`, not yet checked in game; if that fails
it reads as no talent and matching stays off unless turned on). A Mark switch sets the session-only `matched`
instead of ticking the Track spell; `Wanted()` lets it stand in for the ticked one until resurrection or a
new tick. Saved `markMatch = true` from earlier versions is kept, by choice.

5. **Delay after resurrection**, as an option: an on/off toggle plus a delay in seconds, in the options panel
   and as `/ftrack rezdelay [off | seconds]`. Off keeps today's behaviour (about 1 s after you revive).
   Proposed defaults: off, 10 s when turned on (Always Tracking's value), range 1 to 30 s. Separately, if
   check 2 says a tracking cast interrupts eating or drinking, wait while the player is doing either.
6. **Exclusive trackings, found at run time.** If turning one tracking on switches another ticked one off,
   record the pair as exclusive, keep the one ticked most recently, and stop retrying the other. This stops
   the addon fighting itself on a herbalist-miner whether or not check 1 is ever run, and replaces the
   hard-coded hunter radio group with the same mechanism.
7. **Scenario tests** for the above: combat interruption, flight path, PvP pause, death, reminder visibility
   and exclusive pairs.

## v1.5: polish

1. **`/ftrack why`** and a reminder tooltip line saying why nothing is happening: combat, flight path, PvP
   pause, stealth, or the game refused. Tracking Eye, Better Tracking and Hunter's Reminder have this.
2. **Snooze the reminder.** Right-click hides it until the next zone change. Print a line when a click can't
   act.
3. **Addon Compartment entry**, and an optional LibDataBroker launcher.
4. **Keybind** for "turn tracking on now".
5. **List trackings that aren't in the menu right now**, greyed out, from a saved cache of names and icons. A
   druid in caster form can't tick Track Humanoids today.
6. **Pause in dungeons and raids**, like the PvP pause. Hunter's Mark matching can't work in dungeons,
   because creature types are hidden there, so skip it quietly instead of logging "type hidden" on every
   Mark. In-combat matching in the open world is unaffected.

## v1.6: hunters and alts

1. **Home track.** Since v1.4.4 a Mark switch no longer ticks the Track spell: the ticked one is the home
   track and comes back after death. Still to do: optionally restore it sooner, when combat ends or the
   marked target dies. Track-o-Matique and Arc Track do this.
2. **Match the unit the Mark went to**, not always `target`, so mouseover and focus macros work.
3. **Settings for new characters.** Settings are per character only. Add an account-wide default profile or
   `/ftrack copy <character>`. This needs a schema version in the saved variables.

## v2.0: alternation (only if trackings are exclusive)

Timed herb and mineral alternation is the most common feature in the survey, in about 12 addons. Build it
only if check 1, or v1.4 item 6 in the field, shows the two can't be on together.

- Each swap costs a GCD, so the interval can't go much below 2 s.
- Other authors report swaps interrupting fishing, cooking and crafting, cancelling ground-target aiming and
  closing the loot window.
- Pause conditions they converged on: combat, casting or channelling, looting, standing still, towns and
  resting, instances, an item on the cursor.

## Later

- **Localization.** Forever runs in US, EU, KR and TW regions, and all UI text is English.
- **Mute the tracking click sound** during automatic changes.
- **Find Fish when a fishing pole is equipped.**
- **Re-test against 1.60.2** when it leaves PTR, including the reminder's position near the minimap header.

## Performance

The addon has no `OnUpdate` and is idle most of the time, so these are small. Fold them into v1.4.

- Register `UPDATE_SHAPESHIFT_FORM` only for druids. Today every stance change on any class allocates a
  timer. (`UNIT_SPELLCAST_SUCCEEDED` stays registered for every class: v1.4.3 counts every player cast.)
- Debounce `Refresh`. The login burst of events schedules it many times, and each run rebuilds and sorts the
  tracking list three times.
- Cache the player's class, and cache the Hunter's Mark spell-name lookup, which runs on every Auto Shot.

## Other Forever addons in this space

For reference when choosing what to build. Download counts are from CurseForge on 2026-12-15.

| Addon | What it does | Downloads |
|---|---|---|
| Sporvakta | Reminder window and one-click buttons for gathering, hunter tracks, Aspect of the Hawk | 895 |
| Better Tracking | Swaps herbs and minerals while riding, node alerts | 257 |
| Kaydee's Retrack | Restores tracking after death, with a fallback button | 163 |
| LiteTracker | Restores one tracker on login, reload and resurrection | 161 |
| Vigie | Restores after death, login and loading screens; optional alternation | 100 |
| Tracking Eye | Farm Mode cycling, restore, Cat Form, tracking by target type | not checked |
| Always Tracking | Periodic re-check, per-form tracking, alternation while mounted | not checked |
| Hunter's Reminder | Switches by target type out of combat, one tracking per dungeon | not checked |
| Arc Track | Warns when hunter tracking doesn't match the target | not checked |

What ForeverTrack does that these don't, as far as their pages say: a keep-on list covering every entry in
the tracking menu, and a Hunter's Mark switch that waits out the Mark's GCD and can run in combat.
