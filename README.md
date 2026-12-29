# Scraptide

A 2-4 player artillery brawler, free-for-all or in teams. Everyone plans their move in secret at the same time, then all actions play out together with physics. The last bot afloat wins.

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

| Arena | Ground | Edges |
|---|---|---|
| Rustbay Docks | islands over the sea | open (ring-out) |
| Lantern Reef | islands + glass walkway | wrap |
| Gale Spire | islands over the sea | wrap |
| Scrapyard Bowl | solid floor, no pits | walls |
| Boiler Works | solid floor, no pits | wrap |

## Bots

Seven cartoon tanks and seven alien craft. Every bot has HOP and POP ROCKET plus two specials.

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

## Controls

- Touch / mouse: tap an action, then drag anywhere to aim (drag length is power) and tap **LOCK IN**. Or drag straight off an action button and let go to aim and lock in at once.
- Keyboard: 1-4 pick an action, arrow keys nudge the aim, Space/Enter locks in, Esc pauses.

## Multiplayer

The host runs the battle (ENet, UDP port 7787); others join from **JOIN GAME** (LAN games show up by themselves on ports 7788/7789) or by room code or IP. Builds check versions on join. CPU bots fill empty seats, and the CPU takes over a player who drops out.

## Test flags (after `--`)

`--practice --bots=N --map=0..4 --bot=wisp --plantime=S --autoplay --host --join=IP --autostart=N --teams=N --ff --name=X --port=N --shot=a.png:S --quit=S --nomusic --menu=garage --inputtest`

## Build

`Godot_v4.7.2-stable_win64.exe --headless --path . --export-debug Android build/android/scraptide.apk`

Everything is drawn in code (`scripts/art.gd`, `scripts/arena_art.gd`) and all audio is synthesised at start-up (`scripts/sfx.gd`), so there are no asset files.
