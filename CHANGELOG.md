# ForeverTrack

## v1.4.6

- New option: wait after you come back to life before turning tracking on, so you can eat, drink or buff first. It's off by default. Turn it on in the options panel (the delay is 10 s, and the slider sets 1 to 30 s), or with `/ftrack rezdelay`, `/ftrack rezdelay 15` or `/ftrack rezdelay off`. The reminder stays hidden while it waits. If a fight starts in the meantime, trackings come on when it ends.
- The reminder no longer shows for a moment after zoning or logging in, before ForeverTrack turns your trackings on.
- Less work in the background: the burst of events at login or zoning reads the tracking menu once instead of several times, only druids listen for shapeshifts, and hunters' Auto Shot no longer looks up a spell name on every shot.

## v1.4.5

- Fixed: on a character with both Herbalism and Mining, Find Herbs and Find Minerals fought each other. Both were ticked by default, but only one can be on in Forever, so at every login, zone change and resurrection ForeverTrack switched between them several times, which could cost you the spells you pressed meanwhile. Then the reminder asked for whichever one lost. Now only one of them can be ticked, the way hunter Track spells work. If you had both ticked, ForeverTrack keeps the one that's on, or Find Minerals if neither is. A new character with both professions starts with Find Herbs.
- Find Fish is no longer ticked by default. It doesn't seem to exist in Forever.

## v1.4.4

- Hunters: switching tracking when you cast Hunter's Mark is now on by default only if you have the Improved Tracking talent. Without it, the type you track doesn't change your damage, so ForeverTrack leaves your tracking alone. You can still turn it on in the options panel or with `/ftrack mark`. Your saved setting is kept if you changed it before.
- Hunters: a Hunter's Mark switch no longer replaces the Track spell you ticked. Before, it ticked the matched Track spell, so it came back after every death and zone change, and the reminder asked for it. Now the switch lasts until you die. Then your ticked Track spell comes back, or none if you didn't tick one.
- Hunters: the first Hunter's Mark switch prints a chat line saying how to turn it off.

## v1.4.3

- Fixed: a tracking could be turned on right after you cast a spell, and the game then refused it, or the spell you had just pressed was lost. ForeverTrack now waits out the global cooldown of any spell you cast, not just Hunter's Mark and shapeshifts. Auto Shot and wand shots don't count, as they don't trigger the global cooldown.

## v1.4.2

- Fixed: if the minimap tracking menu hadn't loaded yet when you logged in, ForeverTrack turned nothing on and showed no reminder until your next zone change. It now waits for the menu, for up to about 30 seconds.

## v1.4.1

- Druids: shifting into a form in combat now turns on that form's ticked trackings when the fight ends, such as Track Humanoids in Cat Form. Before, they stayed off until your next shift out of combat. It only happens if you're still in that form when the fight ends, and not while you're stealthed.

## v1.4.0

- Trackings no longer stay off when you zone, log in or come back to life in the middle of a fight or on a flight path. ForeverTrack now waits, then turns them on when the fight ends or you land. Before, it gave up, and they stayed off until the next zone change.
- The same goes for a fight or flight path that starts while trackings are being turned on, one GCD at a time: the rest come on afterwards.
- `/ftrack on`, the options panel and `/ftrack toggle` used in combat now turn the tracking on when the fight ends, instead of doing nothing.
- Hunters: a Hunter's Mark switch cut off by a flight path now happens when you land, as it already did after combat.
- A tracking you untick, or turn off yourself, in the meantime stays off.

## v1.3.1

- Fixed: `/ftrack auto`, `reminder`, `toggle`, `minerals` and `treasure` also turned on every ticked tracking that was off. Now only `/ftrack on` and the reminder icon do that. Ticking a tracking with `toggle`, `minerals` or `treasure` turns on just that one, as the options panel does.
- Fixed: after a Lua error while turning trackings on, ForeverTrack stopped working, and the reminder stayed hidden until you reloaded. It now reports the error and carries on.
- Fixed: with **Also switch in combat** on, a Hunter's Mark switch could let other trackings, such as Find Minerals, be turned on in the same fight. Only the Mark's Track spell is switched in combat now.
- Fixed: after a druid shift, stealth also blocked trackings you had ticked by hand in the meantime. Now it only blocks the form trackings.
- The reminder icon hides on a flight path, where clicking it does nothing, and comes back when you land.
- Fixed: the reminder could show the wrong icon when the missing tracking has no icon of its own.
- `/ftrack debug` now says why a Hunter's Mark switch failed: you died, flight path, PvP pause or stealthed.

## v1.3.0

- Druids: shifting into a form now turns on ticked trackings that only exist in that form, such as Track Humanoids in Cat Form. Out of combat only, skipped while stealthed, and it waits for the shift's GCD. If the tracking is already on there's no extra GCD. On by default; turn it off in the options panel or with `/ftrack form`.

## v1.2.0

- Hunters: casting Hunter's Mark switches your hunter tracking to the target's type (Beast, Humanoid, Undead...). If you already track that type, nothing happens and there's no extra GCD. Turn it off in the options panel or with `/ftrack mark`.
- `/ftrack match [unit]` does the same from a macro, after any spell. For example `/cast Hunter's Mark` then `/ftrack match`, or `/ftrack match mouseover`.
- Only one hunter Track spell can be ticked in the keep-on list, since only one can be on at a time. Ticking one unticks the others, and characters with several ticked are cleaned up.
- Optional: **Also switch in combat** (off by default, `/ftrack markcombat`). With it off, a mark cast in combat changes nothing. If you mark and then pull before the GCD ends, the switch happens when the fight is over.
- The switch always waits for the Mark's GCD, so the Mark goes out on the first click.
- `/ftrack debug` prints one line per tracking match.

## v1.1.2

- Pauses in battlegrounds and arenas: no tracking changes and no reminder. Your trackings come back when you leave. On by default; turn it off in the options panel or with `/ftrack pvp`.
- The tracking list in the options panel now scrolls when it doesn't fit.

## v1.1.1

- Fixed: only the first tracking came back on (e.g. Find Minerals but not Find Treasure). Tracking abilities share the global cooldown, so ForeverTrack now turns them on one at a time, about 1.5 seconds apart.
- The reminder icon waits until all trackings have been tried before showing.
- Fixed the "Attempt to register unknown event LEARNED_SPELL_IN_TAB" error on load.

## v1.1.0

- Works with every tracking in the minimap menu: Find Herbs, Find Fish, hunter Track Beasts/Humanoids/Undead/Hidden/Elementals/Demons/Giants/Dragonkin, Sense Undead/Demons, and town trackers such as Flight Master or Mailbox.
- New options panel (Esc → Options → AddOns → ForeverTrack, or `/ftrack`) with a checkbox per tracking.
- Gathering trackings (Minerals, Herbs, Treasure, Fish) are on by default. Class and town trackers are off until you tick them.
- `/ftrack list` and `/ftrack toggle <number or name>` for chat control.
- Reminder tooltip lists every tracking that's off.
- Settings from v1.0.0 carry over.

## v1.0.0

- First release for WoW Forever (1.60.1).
- Keeps Find Minerals and Find Treasure on together. Turns them back on at login, after zoning and after death.
- Leaves a tracking off if you turn it off yourself.
- Out-of-combat reminder icon when a tracking you want is off. Click it to fix, Shift-drag to move.
- `/ftrack` commands to choose what's managed, turn auto-enable off, and check status.
