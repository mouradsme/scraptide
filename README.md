<p align="center">
  <img src="docs/images/banner.png" alt="Scraptide: fourteen bots lined up at sunset" width="100%">
</p>

<p align="center"><b>Plan in secret. Fire together. Stay afloat.</b></p>

<p align="center">
  <img alt="Godot: 4.7" src="https://img.shields.io/badge/Godot-4.7-478cbf?style=for-the-badge&logo=godotengine&logoColor=white">
  <img alt="Runs on: Windows and Android" src="https://img.shields.io/badge/Runs on-Windows%20and%20Android-2ea44f?style=for-the-badge">
  <img alt="Players: 2 to 4" src="https://img.shields.io/badge/Players-2%20to%204-ff7a3c?style=for-the-badge">
</p>

Scraptide is an artillery brawler for 2 to 4 players, free-for-all or in teams. Everyone plans their move in secret at the same time, then all actions play out together with physics. The last bot afloat wins.

<p align="center"><img src="docs/images/battle.webp" alt="A battle at Rustbay Docks" width="800"></p>

## Highlights
- 🎯 **Simultaneous turns**: no waiting, just bluffing
- 🤖 **14 bots**, seven tanks and seven alien craft, each with two specials of its own
- 💥 **Breakable arenas**: blow up what your rival is standing on
- 🚨 **Airstrikes, crates and a rising tide** keep matches short
- 📱 **Phone and PC together**, over LAN or online, with CPU bots for empty seats

## Meet the bots
![All fourteen bots](docs/images/roster.png)

Every bot has HOP and POP ROCKET plus two specials.

| Bot | Type | HP | Accuracy | Specials |
|---|---|---|---|---|
| Bulwark | siege tank | 150 | 55% | Quake Slam, Scrap Scatter |
| Lodestar | magnet tank | 120 | 80% | Tether Hook, Gravity Well |
| Cinder | flame tank | 125 | 66% | Napalm Lob (burning patch), Afterburner (boosted leap, blast behind) |
| Rampart | engineer tank | 140 | 62% | Steel Bunker (build a wall), Field Repair (+30 HP, cures poison) |
| Drillbit | sapper tank | 125 | 70% | Drill Shell (bores through rock), Cluster Shell (splits in four) |
| Salvo | missile tank | 115 | 72% | Seeker (homing missile), Barrage (three rockets) |
| Phantom | stealth tank | 100 | 86% | Phase Shift (untouchable for a turn), Razor Disc (returns to you) |
| Wisp | scout saucer | 90 | 95% | Blink, Arc Lance |
| Thistle | spore pod | 120 | 72% | Thornbloom, Bubble Ward |
| Glimmer | crystal saucer | 95 | 90% | Prism Ball (bounces 3 times), Freeze Ray |
| Globule | slime craft | 130 | 70% | Goo Bomb (poison puddle), Leech Beam (steals HP) |
| Halo | mothership | 125 | 74% | Meteor Call, Tractor Beam (lifts bots up) |
| Cyclone | storm craft | 100 | 80% | Twister, Swap Ray (trade places) |
| Nova | star-core craft | 105 | 80% | Nova Burst (all around), EMP Pulse (+2 to enemy cooldowns) |

## Rules
- Each turn, pick one action: **HOP** (jump), **POP ROCKET**, or one of your bot's two **specials** (multi-turn cooldowns).
- Bots differ in **HP**, **weight** (how far hits knock you) and **accuracy** (how much of your aim path you can see, and how steady the shot is).
- You're out at 0 HP (you self-destruct in a blast), if you fall in the sea, or if you fly off an open edge. On Gale Spire the edges are rifts that wrap you to the other side.
- Every third turn an **airstrike** is telegraphed in red during planning, then bombs fall.
- Crates: Repair Kit (+35 HP), Recharge (specials ready), Overcharge (+50% damage), Plating (-50% damage taken). Avoid the canisters: Toxic (poison, 8 dmg a turn) and Cryo (frozen, skip a turn).
- From turn 13 the tide rises every turn.
- **Teams:** in the lobby every player has a team button (A-D), so any split works (2v2, 2v1v1, 3v1, FFA). The host has FFA / 2 TEAMS / 3 TEAMS presets and a **Friendly fire** on/off switch (off: teammates can't hurt each other and only get half knockback). Last team standing wins.
- Crates, planks, glass walkways and steel blocks are breakable: blasts wear them down (cracks show damage) until they shatter, and whatever stood on them falls.

## Arenas
<table>
  <tr>
    <td width="50%"><img src="docs/images/docks.jpg" alt="Rustbay Docks"><br><sub>Rustbay Docks</sub></td>
    <td width="50%"><img src="docs/images/spire.jpg" alt="Gale Spire"><br><sub>Gale Spire</sub></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/boiler.jpg" alt="Boiler Works"><br><sub>Boiler Works</sub></td>
    <td width="50%"><img src="docs/images/garage.jpg" alt="The garage, where you pick your bot"><br><sub>The garage, where you pick your bot</sub></td>
  </tr>
</table>

| Arena | Ground | Edges |
|---|---|---|
| Rustbay Docks | islands over the sea | open (ring-out) |
| Lantern Reef | islands + glass walkway | wrap |
| Gale Spire | islands over the sea | wrap |
| Scrapyard Bowl | solid floor, no pits | walls |
| Boiler Works | solid floor, no pits | wrap |

## Controls
- Touch / mouse: tap an action, then drag anywhere to aim (drag length is power) and tap **LOCK IN**. Or drag straight off an action button and let go to aim and lock in at once.
- Keyboard: 1-4 pick an action, arrow keys nudge the aim, Space/Enter locks in, Esc pauses.

## Multiplayer
The host runs the battle (ENet, UDP port 7787); others join from **JOIN GAME** (LAN games show up by themselves on ports 7788/7789) or by room code or IP. Builds check versions on join. CPU bots fill empty seats, and the CPU takes over a player who drops out.

# For developers

## Test flags
Pass these after `--`:

`--practice --bots=N --map=0..4 --bot=wisp --plantime=S --autoplay --host --join=IP --autostart=N --teams=N --ff --name=X --port=N --shot=a.png:S --quit=S --nomusic --menu=garage --inputtest`

## Build
`Godot_v4.7.2-stable_win64.exe --headless --path . --export-debug Android build/android/scraptide.apk`

Everything is drawn in code (`scripts/art.gd`, `scripts/arena_art.gd`) and all audio is synthesised at start-up (`scripts/sfx.gd`), so there are no asset files.

`Godot --path . res://tools/banner.tscn` renders the banner and the bot line-up on this page.
