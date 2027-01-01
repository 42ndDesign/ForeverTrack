<p align="center"><img src="assets/avatar.png" width="160" alt="ForeverTrack icon"></p>

# ForeverTrack

A small addon for **World of Warcraft: Forever** that keeps the minimap trackings you choose
switched on, and reminds you when one of them is off.

Forever lets you run several trackings at once, but dying clears them and they're easy to forget after
a loading screen. ForeverTrack turns them back on for you.

## Features

- Works with **every tracking in the minimap menu**:
  - Gathering: Find Minerals, Find Herbs, Find Treasure
  - Class: Track Beasts, Humanoids, Undead, Hidden, Elementals, Demons, Giants, Dragonkin, Sense Undead, Sense Demons
  - Town: Flight Master, Mailbox, and the rest
- Turns ticked trackings on at login, after zoning and after you die. If you're in combat or on a flight path
  at the time, it waits until the fight ends or you land.
- Optional delay after you come back to life (off by default, 10 s when on), so you can eat, drink or buff
  first: tick it in the options panel or use `/ftrack rezdelay`.
- Gathering trackings are on by default. Class and town trackers are off until you tick them.
- Find Herbs and Find Minerals can't be on together in Forever, so only one of them can be ticked. A
  character with both professions starts with Find Herbs. Tick Find Minerals to switch.
- Respects your choice: if you turn a tracking off yourself, it stays off.
- Pulsing reminder icon (out of combat only) when a ticked tracking is off. Hover to see which, click to fix, Shift-drag to move.
- **Hunters:** with the Improved Tracking talent, casting Hunter's Mark switches your tracking to the target's type (Beast, Humanoid, ...). No extra GCD if it's already on. The switch lasts until you die, then your ticked Track spell comes back. Off by default without the talent; turn it on or off with `/ftrack mark`. Also works from a macro with `/ftrack match`, and in combat if you turn that on.
- **Druids:** shifting into a form turns on ticked trackings that only exist there (Track Humanoids in Cat Form), not while stealthed. Shift in combat and it happens when the fight ends. Costs a GCD only when one is off; turn it off with `/ftrack form`.
- Never acts in combat, unless you turn on in-combat Hunter's Mark switching. Works within Forever's addon restrictions.
- Only shows trackings your character actually has. Settings are saved per character.

## Install

- **CurseForge app:** choose World of Warcraft → **Forever** and install ForeverTrack.
- **By hand:** download the zip from [Releases](../../releases) and unzip it into your WoW Forever
  `Interface\AddOns` folder, then `/reload`.

## Options

`/ftrack` opens the options panel (also under Esc → Options → AddOns → ForeverTrack).

| Command | Effect |
|---|---|
| `/ftrack` | Open the options panel |
| `/ftrack list` | List every tracking with its number and state |
| `/ftrack toggle <number or name>` | Keep that tracking on, or stop managing it (e.g. `/ftrack toggle beasts`) |
| `/ftrack on` | Turn all ticked trackings on now |
| `/ftrack auto` | Toggle auto-enable (off = reminder only) |
| `/ftrack reminder` | Toggle the reminder icon |
| `/ftrack pvp` | Toggle pausing in battlegrounds and arenas |
| `/ftrack rezdelay [on \| off \| seconds]` | Wait before turning tracking on after you come back to life (1-30 s, default 10 s, off by default) |
| `/ftrack mark` | Hunters: toggle matching tracking to the Hunter's Mark target (default: on with Improved Tracking) |
| `/ftrack markcombat` | Hunters: also switch tracking in combat (off by default) |
| `/ftrack match [unit]` | Hunters: switch tracking to the target's type now (for macros) |
| `/ftrack form` | Druids: toggle turning form trackings on after a shapeshift |
| `/ftrack debug` | Print a line for every tracking match |

Some class trackings only exist in a form (Druid Track Humanoids needs Cat Form). They appear in the list
when available, and the reminder only shows them when you're in that form. Druids get them turned on
automatically when they shift (not while stealthed; after the fight if you shift in combat).

## Prefer an aura?

[docs/FOREVER_AURAS_REMINDER.md](docs/FOREVER_AURAS_REMINDER.md) has a Forever Auras / Musca Auras
custom trigger that shows the same reminder without this addon.

## Development

The repo root is the addon folder. Releases are built by
[BigWigsMods/packager](https://github.com/BigWigsMods/packager): push a tag like `v1.1.0` and the
GitHub Action builds the zip, creates a GitHub release and, once configured, uploads to CurseForge.
See [docs/PUBLISHING.md](docs/PUBLISHING.md).

Every push runs the shared checks from [42ndDesign/addon-ci](https://github.com/42ndDesign/addon-ci) (luacheck and
a smoke test against a fake client, once per class) and `tests/run.lua`, scenario tests that play through login,
druid shifts and Hunter's Mark against `tests/wow.lua`. A release tag only packages and uploads if these pass.
New WoW API calls need adding to `.luacheckrc`.

## License

MIT © 42nd Design LLC. Not affiliated with or endorsed by Blizzard Entertainment.
World of Warcraft is a trademark of Blizzard Entertainment, Inc.
