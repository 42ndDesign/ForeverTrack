# ForeverTrack roadmap

Candidate features, roughly in priority order. Recorded 2026-12-13 after a review of v1.2.0.

## Shipped in v1.3.0 (untested in game)

- **Druid forms: auto-enable on shift.** Implemented as `formEnable` / `/ftrack form` (default on).
  Released without an in-game test (no druid tester). Watch for bug reports from druids: a swallowed
  shift, casts while stealthed, or Lua errors on shapeshift.

## Next

1. **Hunters: return to a "home" track.** Hunter's Mark matching makes the target's type the new kept track
   (`SetWant`), and it stays that way. Add an optional default track (often Beasts or Hidden) to restore when
   combat ends or the marked target dies.
2. **Settings for new characters.** Settings are per character only (`SavedVariablesPerCharacter`), so every
   alt re-ticks from defaults. Options: an account-wide default profile, or `/ftrack copy <character>`.

## Later

3. **Pause in dungeons and raids**, like the PvP pause (`InPvPInstance`). Avoids spending a GCD between pulls
   and hides the reminder during encounters.
4. **Hide the reminder on a flight path.** `CanActCombat` refuses on a taxi, but `UpdateReminder` doesn't check
   it, so the icon shows and clicking it does nothing.
5. **Snooze the reminder.** For example, right-click hides it until the next zone change. Today the only
   choices are to fix it or turn the reminder off entirely.
6. **Minimap / LibDataBroker launcher** to open the options panel.

## Needs an in-game check first

- Does casting a tracking spell interrupt eating or drinking, or break stealth, in Forever? If so, wait while
  the player is eating, drinking or stealthed. Ask the tester before designing anything.
