class_name ST
extends RefCounted
## Scraptide shared data: bots, weapons, pickups, arenas and look.

const GAME_NAME := "SCRAPTIDE"
const VERSION := "0.1.0"
const PORT := 7787
const MAX_PLAYERS := 4
const AI_ID_BASE := 1000
const ARENA := Vector2(1600, 900)
const GRAVITY := 900.0
const BOT_R := 30.0
const BOT_SCALE := 1.25
const JUMP_SPEED := 760.0
const ROCKET_SPEED := 1080.0
const PLAN_TIMES := [8, 12, 15, 20, 30]
const SUDDEN_DEATH_TURN := 12

enum Act { IDLE, JUMP, ROCKET, SPEC_A, SPEC_B }

const OUTLINE := Color("1a1330")
const INK := Color("1a1330")
const SLOT_COLORS := [Color("ff6b6b"), Color("4dabff"), Color("7be07b"), Color("ffd23f")]
const SLOT_NAMES := ["CORAL", "SKY", "LIME", "GOLD"]
const TEAM_NAMES := ["A", "B", "C", "D"]

const AI_NAMES := ["Rustbucket", "Sprocket", "Bilge", "Kettle", "Dredge", "Barnacle", "Scuttle", "Bolt", "Cog", "Flotsam", "Gasket", "Pylon"]

const BOT_IDS := ["bulwark", "lodestar", "cinder", "rampart", "drillbit", "salvo", "phantom",
	"wisp", "thistle", "glimmer", "globule", "halo", "cyclone", "nova"]
## frame: "tank" (treads and a turret) or "craft" (alien hover ship)
const BOTS := {
	# ---------------------------------------------------------------- tanks
	"bulwark": {
		"name": "BULWARK", "role": "Siege tank", "frame": "tank",
		"desc": "A dockyard siege tank with a boiler for a heart. Shrugs off hits, hates jumping.",
		"hp": 150, "weight": 1.7, "accuracy": 0.55, "jump": 0.78,
		"color": Color("ee7a3c"), "dark": Color("8d3b1c"), "accent": Color("ffd36b"),
		"specials": ["quake", "scatter"],
	},
	"lodestar": {
		"name": "LODESTAR", "role": "Magnet tank", "frame": "tank",
		"desc": "A scrapyard crane tank that pulls friends, foes and itself where it wants.",
		"hp": 120, "weight": 1.2, "accuracy": 0.8, "jump": 0.95,
		"color": Color("f2c447"), "dark": Color("9b6c16"), "accent": Color("ff5d5d"),
		"specials": ["tether", "well"],
	},
	"cinder": {
		"name": "CINDER", "role": "Flame tank", "frame": "tank",
		"desc": "Runs hot, drives fast, leaves the ground burning behind it.",
		"hp": 125, "weight": 1.2, "accuracy": 0.66, "jump": 0.92,
		"color": Color("e8473b"), "dark": Color("7d1f26"), "accent": Color("ffb03b"),
		"specials": ["napalm", "afterburn"],
	},
	"rampart": {
		"name": "RAMPART", "role": "Engineer tank", "frame": "tank",
		"desc": "A field engineer that builds steel walls and patches itself up.",
		"hp": 140, "weight": 1.5, "accuracy": 0.62, "jump": 0.82,
		"color": Color("5e8fd6"), "dark": Color("2c4a85"), "accent": Color("ffe066"),
		"specials": ["bunker", "mend"],
	},
	"drillbit": {
		"name": "DRILLBIT", "role": "Sapper tank", "frame": "tank",
		"desc": "A mining tank. Its shells dig through rock and split in the air.",
		"hp": 125, "weight": 1.35, "accuracy": 0.7, "jump": 0.88,
		"color": Color("c98a4b"), "dark": Color("6b4024"), "accent": Color("9fe0ff"),
		"specials": ["drill", "cluster"],
	},
	"salvo": {
		"name": "SALVO", "role": "Missile tank", "frame": "tank",
		"desc": "A rocket pod on treads. Seeking missiles and a three-shot volley.",
		"hp": 115, "weight": 1.2, "accuracy": 0.72, "jump": 0.92,
		"color": Color("8bbf4a"), "dark": Color("3f6424"), "accent": Color("fff1c9"),
		"specials": ["homing", "barrage"],
	},
	"phantom": {
		"name": "PHANTOM", "role": "Stealth tank", "frame": "tank",
		"desc": "A low, quiet tank that slips out of phase and throws a returning disc.",
		"hp": 100, "weight": 0.95, "accuracy": 0.86, "jump": 1.1,
		"color": Color("6d6a8f"), "dark": Color("302d4a"), "accent": Color("7dffd4"),
		"specials": ["phase", "disc"],
	},
	# ---------------------------------------------------------------- alien craft
	"wisp": {
		"name": "WISP", "role": "Scout saucer", "frame": "craft",
		"desc": "A tiny saucer that never misses and never stays put.",
		"hp": 90, "weight": 0.7, "accuracy": 0.95, "jump": 1.25,
		"color": Color("4fd8d0"), "dark": Color("1d7c84"), "accent": Color("f0fffd"),
		"specials": ["blink", "lance"],
	},
	"thistle": {
		"name": "THISTLE", "role": "Spore pod", "frame": "craft",
		"desc": "A spiny seed-ship from a jungle moon. Sturdy and sneaky.",
		"hp": 120, "weight": 1.05, "accuracy": 0.72, "jump": 1.0,
		"color": Color("a86be8"), "dark": Color("552c8f"), "accent": Color("ff8fc8"),
		"specials": ["thorn", "ward"],
	},
	"glimmer": {
		"name": "GLIMMER", "role": "Crystal saucer", "frame": "craft",
		"desc": "A ship grown from ice crystal. Bouncing shots and a freezing beam.",
		"hp": 95, "weight": 0.8, "accuracy": 0.9, "jump": 1.15,
		"color": Color("8fd3ff"), "dark": Color("3466a8"), "accent": Color("ff9be4"),
		"specials": ["ricochet", "freeze"],
	},
	"globule": {
		"name": "GLOBULE", "role": "Slime craft", "frame": "craft",
		"desc": "A wobbling jelly ship. Spits toxic goo and drinks your health.",
		"hp": 130, "weight": 1.0, "accuracy": 0.7, "jump": 1.05,
		"color": Color("7fe04f"), "dark": Color("2f7a2a"), "accent": Color("e8ff7a"),
		"specials": ["goo", "leech"],
	},
	"halo": {
		"name": "HALO", "role": "Mothership", "frame": "craft",
		"desc": "A wide mothership that calls down meteors and beams bots up.",
		"hp": 125, "weight": 1.3, "accuracy": 0.74, "jump": 0.88,
		"color": Color("d9dbe8"), "dark": Color("6d6f8c"), "accent": Color("ffd84d"),
		"specials": ["meteor", "abduct"],
	},
	"cyclone": {
		"name": "CYCLONE", "role": "Storm craft", "frame": "craft",
		"desc": "A spinning weather ship. Sends twisters and swaps places on a whim.",
		"hp": 100, "weight": 0.85, "accuracy": 0.8, "jump": 1.2,
		"color": Color("63b7c9"), "dark": Color("2b5c78"), "accent": Color("e8fbff"),
		"specials": ["twister", "swap"],
	},
	"nova": {
		"name": "NOVA", "role": "Star-core craft", "frame": "craft",
		"desc": "A ship built around a tiny star. Bursts with heat and jams weapons.",
		"hp": 105, "weight": 0.9, "accuracy": 0.8, "jump": 1.1,
		"color": Color("ff6fae"), "dark": Color("8a2357"), "accent": Color("ffd166"),
		"specials": ["nova", "emp"],
	},
}

## cd = turns of cooldown after use. aim: how the aim drag is read
## (arc: lobbed, line: straight, point: a spot within `range`, jump, none).
## speed/g: launch speed and gravity scale of arc shots; len: line reach.
const WEAPONS := {
	"jump": {"name": "HOP", "cd": 0, "aim": "jump", "desc": "Leap in the aimed direction."},
	"rocket": {"name": "POP ROCKET", "cd": 0, "aim": "arc", "speed": 1080.0, "dmg": 24, "blast": 74, "kb": 480, "desc": "Lobbed rocket with a medium blast."},
	"quake": {"name": "QUAKE SLAM", "cd": 3, "aim": "jump", "dmg": 24, "blast": 150, "kb": 680, "desc": "Leap and crash down in a shockwave that flings nearby bots."},
	"scatter": {"name": "SCRAP SCATTER", "cd": 2, "aim": "arc", "speed": 1150.0, "g": 0.55, "dmg": 9, "blast": 36, "kb": 200, "desc": "Five short-range rivets in a wide cone."},
	"blink": {"name": "BLINK", "cd": 3, "aim": "point", "range": 430.0, "desc": "Teleport to the aimed spot."},
	"lance": {"name": "ARC LANCE", "cd": 3, "aim": "line", "len": 1490.0, "dmg": 26, "kb": 440, "desc": "A straight bolt that pierces through every bot in its path."},
	"thorn": {"name": "THORNBLOOM", "cd": 3, "aim": "arc", "speed": 980.0, "dmg": 16, "blast": 62, "kb": 320, "desc": "A seed that sticks where it lands, then bursts into thorns."},
	"ward": {"name": "BUBBLE WARD", "cd": 3, "aim": "none", "desc": "A bubble that soaks 70% of damage and most knockback this turn."},
	"tether": {"name": "TETHER HOOK", "cd": 3, "aim": "line", "len": 725.0, "dmg": 10, "desc": "Hook a bot to yank it to you, or hook a wall to zip there."},
	"well": {"name": "GRAVITY WELL", "cd": 3, "aim": "arc", "speed": 920.0, "dmg": 18, "blast": 92, "kb": 460, "desc": "An orb that drags bots and shots into it, then pops."},
	"napalm": {"name": "NAPALM LOB", "cd": 3, "aim": "arc", "speed": 900.0, "dmg": 8, "blast": 44, "kb": 160, "desc": "A firebomb that leaves a burning patch for a couple of seconds."},
	"afterburn": {"name": "AFTERBURNER", "cd": 2, "aim": "jump", "dmg": 16, "blast": 78, "kb": 460, "desc": "A rocket-boosted leap. The take-off blast hurts whoever is behind you."},
	"bunker": {"name": "STEEL BUNKER", "cd": 3, "aim": "point", "range": 340.0, "desc": "Drop a steel wall at the aimed spot. It blocks shots until it is blown apart."},
	"mend": {"name": "FIELD REPAIR", "cd": 3, "aim": "none", "heal": 30, "desc": "Repair 30 HP and flush out poison."},
	"drill": {"name": "DRILL SHELL", "cd": 3, "aim": "arc", "speed": 1000.0, "dmg": 28, "blast": 72, "kb": 520, "desc": "Bores through terrain before it blows. Double damage to structures."},
	"cluster": {"name": "CLUSTER SHELL", "cd": 2, "aim": "arc", "speed": 1000.0, "dmg": 12, "blast": 46, "kb": 260, "desc": "Splits into four bomblets at the top of its arc."},
	"homing": {"name": "SEEKER", "cd": 2, "aim": "arc", "speed": 900.0, "dmg": 22, "blast": 68, "kb": 440, "desc": "A missile that locks on to the nearest enemy after launch."},
	"barrage": {"name": "BARRAGE", "cd": 3, "aim": "arc", "speed": 1080.0, "dmg": 14, "blast": 58, "kb": 320, "desc": "Three rockets in a quick, loose volley."},
	"phase": {"name": "PHASE SHIFT", "cd": 3, "aim": "none", "desc": "Slip out of phase: nothing can touch you this turn."},
	"disc": {"name": "RAZOR DISC", "cd": 2, "aim": "line", "len": 600.0, "dmg": 14, "kb": 300, "desc": "A disc that cuts through walls, then flies back to you. Hits on both legs."},
	"ricochet": {"name": "PRISM BALL", "cd": 2, "aim": "arc", "speed": 950.0, "dmg": 22, "blast": 64, "kb": 420, "desc": "A crystal ball that bounces three times before it bursts."},
	"freeze": {"name": "FREEZE RAY", "cd": 4, "aim": "line", "len": 1300.0, "dmg": 12, "desc": "A beam that freezes the first bot it hits for its next turn."},
	"goo": {"name": "GOO BOMB", "cd": 3, "aim": "arc", "speed": 920.0, "dmg": 10, "blast": 50, "kb": 200, "desc": "Splats a toxic puddle that poisons bots for 3 turns."},
	"leech": {"name": "LEECH BEAM", "cd": 2, "aim": "line", "len": 900.0, "dmg": 18, "desc": "A beam that drains health from the first bot it hits."},
	"meteor": {"name": "METEOR CALL", "cd": 3, "aim": "point", "range": 620.0, "dmg": 34, "blast": 110, "kb": 680, "desc": "Mark a spot. A meteor drops straight down on it a moment later."},
	"abduct": {"name": "TRACTOR BEAM", "cd": 3, "aim": "point", "range": 520.0, "dmg": 8, "desc": "A beam column that lifts every bot under it high into the air."},
	"twister": {"name": "TWISTER", "cd": 3, "aim": "line", "len": 760.0, "dmg": 12, "kb": 560, "desc": "A slow tornado that throws every bot it touches upward."},
	"swap": {"name": "SWAP RAY", "cd": 3, "aim": "line", "len": 1100.0, "dmg": 6, "desc": "Trade places with the first bot the beam hits."},
	"nova": {"name": "NOVA BURST", "cd": 3, "aim": "none", "dmg": 24, "blast": 150, "kb": 640, "desc": "A burst of starfire all around you."},
	"emp": {"name": "EMP PULSE", "cd": 3, "aim": "line", "len": 1100.0, "dmg": 10, "desc": "A beam that adds 2 turns to the cooldowns of the first bot it hits."},
}

const PICKUPS := {
	"repair": {"name": "REPAIR KIT", "good": true, "color": Color("5be38a"), "w": 25},
	"recharge": {"name": "RECHARGE", "good": true, "color": Color("52c8ff"), "w": 18},
	"overcharge": {"name": "OVERCHARGE", "good": true, "color": Color("ff6d3a"), "w": 18},
	"plating": {"name": "PLATING", "good": true, "color": Color("b9c6ff"), "w": 18},
	"toxic": {"name": "TOXIC CANISTER", "good": false, "color": Color("a6e22e"), "w": 11},
	"cryo": {"name": "CRYO CANISTER", "good": false, "color": Color("9ef0ff"), "w": 10},
}
const PICKUP_IDS := ["repair", "recharge", "overcharge", "plating", "toxic", "cryo"]


# ------------------------------------------------------------------ arenas
static func island(x0: float, x1: float, top: float, depth: float, seed_v: int = 0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var bevel := 12.0
	pts.append(Vector2(x0, top + bevel))
	pts.append(Vector2(x0 + bevel, top))
	pts.append(Vector2(x1 - bevel, top))
	pts.append(Vector2(x1, top + bevel))
	# underside: a rocky taper down to a tip, slightly jagged
	var n := 9
	var cx := (x0 + x1) * 0.5 + sin(seed_v * 1.7) * (x1 - x0) * 0.08
	for i in range(1, n):
		var u := float(i) / n # 0 = right edge, 1 = left edge
		var x := lerpf(x1, x0, u)
		var shape := sin(u * PI)
		var y := top + bevel + 14 + shape * (depth - bevel - 14)
		var jag := sin(i * 2.3 + seed_v) * 9.0 + cos(i * 5.1 + seed_v * 0.7) * 5.0
		x = lerpf(x, cx, shape * 0.35)
		pts.append(Vector2(x + jag * 0.4, y + jag * shape))
	return pts


static func slab(x0: float, x1: float, top: float, thick: float) -> PackedVector2Array:
	var b := 10.0
	return PackedVector2Array([
		Vector2(x0, top + b), Vector2(x0 + b, top), Vector2(x1 - b, top), Vector2(x1, top + b),
		Vector2(x1 - 6, top + thick), Vector2(x0 + 6, top + thick)])


static func rect(x0: float, y0: float, x1: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])


## Breakable piece: kind = crate | plank | glass | steel
static func brk(kind: String, x0: float, y0: float, x1: float, y1: float) -> Dictionary:
	return {"kind": kind, "rect": Rect2(x0, y0, x1 - x0, y1 - y0), "hp": BREAK_HP[kind]}


## A row of planks spanning x0..x1 (a bridge that can be blown apart piece by piece).
static func bridge(x0: float, x1: float, y: float, kind: String = "plank", seg: float = 70.0) -> Array:
	var out := []
	var n := maxi(1, int(round((x1 - x0) / seg)))
	var w := (x1 - x0) / n
	for i in n:
		out.append(brk(kind, x0 + i * w, y, x0 + (i + 1) * w, y + 18))
	return out


## A stack of crates sitting on the ground at `ground_y`.
static func stack(x: float, ground_y: float, high: int, kind: String = "crate", w: float = 42.0) -> Array:
	var out := []
	for i in high:
		out.append(brk(kind, x - w * 0.5, ground_y - w * (i + 1), x + w * 0.5, ground_y - w * i))
	return out


const BREAK_HP := {"crate": 40.0, "plank": 26.0, "glass": 14.0, "steel": 80.0}


static func maps() -> Array:
	return [
		{
			"name": "RUSTBAY DOCKS", "blurb": "Sunset over a sinking shipyard. Open edges: watch the drop.",
			"wrap": false, "water": 792.0,
			"polys": [
				island(560, 1040, 520, 230, 1), island(130, 440, 600, 170, 2), island(1160, 1470, 600, 170, 3),
				slab(320, 520, 385, 34), slab(1080, 1280, 385, 34), slab(715, 885, 280, 30),
			],
			"breakables": stack(800, 520, 2) + stack(398, 600, 1) + stack(1202, 600, 1) + bridge(885, 1080, 330, "glass", 65) + bridge(520, 715, 330, "glass", 65),
			"spawns": [Vector2(260, 575), Vector2(1340, 575), Vector2(420, 360), Vector2(1180, 360)],
			"pickups": [Vector2(800, 258), Vector2(650, 498), Vector2(950, 498), Vector2(200, 578), Vector2(1400, 578)],
			"theme": {
				"sky": [Color("241a4a"), Color("7a3b6e"), Color("f59a5b")], "sun": Color("ffcf6e"), "sun_pos": Vector2(1180, 560), "sun_r": 150.0,
				"far": Color("5a2f5f"), "far2": Color("3c2350"), "water_top": Color("2c8c9c"), "water_deep": Color("0e2440"),
				"foam": Color("bff3f0"), "rock_top": Color("8a6a5c"), "rock_bot": Color("3b2633"), "cap": Color("c0704a"),
				"cap_hi": Color("f0a06a"), "deco": "docks", "stars": false, "glint": Color("ffd59a"),
			},
		},
		{
			"name": "LANTERN REEF", "blurb": "Night tide around two coral towers, joined by a glass walkway. Edges wrap.",
			"wrap": true, "water": 800.0,
			"polys": [
				island(110, 520, 470, 330, 4), island(1080, 1490, 470, 330, 5), island(650, 950, 650, 140, 6),
				slab(560, 700, 330, 30), slab(900, 1040, 330, 30),
			],
			"breakables": bridge(520, 1080, 470, "glass", 70) + stack(800, 650, 1, "steel", 44),
			"spawns": [Vector2(230, 445), Vector2(1370, 445), Vector2(430, 445), Vector2(1170, 445)],
			"pickups": [Vector2(630, 308), Vector2(970, 308), Vector2(700, 628), Vector2(315, 448), Vector2(1285, 448)],
			"theme": {
				"sky": [Color("070d26"), Color("17255a"), Color("3d4f9c")], "sun": Color("eef3ff"), "sun_pos": Vector2(360, 190), "sun_r": 62.0,
				"far": Color("1c2a60"), "far2": Color("131d48"), "water_top": Color("1f5d8e"), "water_deep": Color("050b22"),
				"foam": Color("9fd8ff"), "rock_top": Color("d9688a"), "rock_bot": Color("4a1d4c"), "cap": Color("ff9fb8"),
				"cap_hi": Color("ffd0dc"), "deco": "lanterns", "stars": true, "glint": Color("9fd8ff"),
			},
		},
		{
			"name": "GALE SPIRE", "blurb": "Windy noon. Rifts on both edges wrap you to the other side.",
			"wrap": true, "water": 800.0,
			"polys": [
				island(-40, 380, 620, 170, 7), island(1220, 1640, 620, 170, 8), island(705, 895, 420, 360, 9),
				slab(390, 600, 470, 32), slab(1000, 1210, 470, 32), slab(745, 855, 235, 26),
			],
			"breakables": stack(800, 420, 2, "steel", 40) + bridge(600, 705, 470, "plank", 52) + bridge(895, 1000, 470, "plank", 52),
			"spawns": [Vector2(170, 595), Vector2(1430, 595), Vector2(495, 445), Vector2(1105, 445)],
			"pickups": [Vector2(740, 398), Vector2(800, 213), Vector2(70, 598), Vector2(1530, 598), Vector2(440, 448), Vector2(1160, 448)],
			"theme": {
				"sky": [Color("3f9ad8"), Color("7cc9ef"), Color("d8f3ff")], "sun": Color("fffbe6"), "sun_pos": Vector2(1300, 150), "sun_r": 70.0,
				"far": Color("8fc3e0"), "far2": Color("6aa7cc"), "water_top": Color("2bb3c9"), "water_deep": Color("0b4a78"),
				"foam": Color("ffffff"), "rock_top": Color("e7c08a"), "rock_bot": Color("8a5a3a"), "cap": Color("78c850"),
				"cap_hi": Color("b6ec7a"), "deco": "spire", "stars": false, "glint": Color("ffffff"),
			},
		},
		{
			"name": "SCRAPYARD BOWL", "blurb": "Solid ground and walls all round: no pits, no drops. Knock them out the hard way.",
			"wrap": false, "water": 990.0, "horizon": 740.0, "floor": 740.0,
			"polys": [
				slab(-60, 1660, 740, 420), rect(-120, -600, 36, 760), rect(1564, -600, 1720, 760),
				PackedVector2Array([Vector2(560, 742), Vector2(670, 640), Vector2(930, 640), Vector2(1040, 742)]),
				slab(300, 540, 500, 30), slab(1060, 1300, 500, 30), slab(700, 900, 320, 26),
			],
			"breakables": stack(240, 740, 2) + stack(1360, 740, 2) + stack(800, 640, 2, "steel", 40) + bridge(540, 1060, 500, "plank", 65),
			"spawns": [Vector2(130, 715), Vector2(1470, 715), Vector2(420, 475), Vector2(1180, 475)],
			"pickups": [Vector2(800, 298), Vector2(420, 478), Vector2(1180, 478), Vector2(720, 618), Vector2(880, 618), Vector2(470, 718), Vector2(1130, 718)],
			"theme": {
				"sky": [Color("3a6ea5"), Color("8fb8d8"), Color("f3d9a6")], "sun": Color("fff1c1"), "sun_pos": Vector2(320, 170), "sun_r": 80.0,
				"far": Color("a08a76"), "far2": Color("7d6a5c"), "water_top": Color("3a7f8a"), "water_deep": Color("1a3340"),
				"foam": Color("d8f0e8"), "rock_top": Color("a39488"), "rock_bot": Color("4a3f3e"), "cap": Color("e0a040"),
				"cap_hi": Color("ffd27a"), "deco": "scrap", "stars": false, "glint": Color("fff1c1"),
			},
		},
		{
			"name": "BOILER WORKS", "blurb": "A night shift on a solid factory floor. No pits, and the edges wrap.",
			"wrap": true, "water": 990.0, "horizon": 760.0, "floor": 760.0,
			"polys": [
				slab(-80, 1680, 760, 420), island(600, 1000, 560, 120, 11),
				slab(120, 300, 600, 28), slab(1300, 1480, 600, 28),
			],
			"breakables": stack(400, 760, 3) + stack(1200, 760, 3) + bridge(300, 520, 450, "glass", 55) + bridge(1080, 1300, 450, "glass", 55) + stack(800, 560, 1, "steel", 44),
			"spawns": [Vector2(140, 735), Vector2(1460, 735), Vector2(690, 535), Vector2(910, 535)],
			"pickups": [Vector2(410, 428), Vector2(1190, 428), Vector2(210, 578), Vector2(1390, 578), Vector2(560, 738), Vector2(1040, 738), Vector2(800, 738)],
			"theme": {
				"sky": [Color("120c24"), Color("2b1d4a"), Color("7a3a5a")], "sun": Color("ffb0a0"), "sun_pos": Vector2(1260, 170), "sun_r": 54.0,
				"far": Color("2e2244"), "far2": Color("21183a"), "water_top": Color("2a4a6a"), "water_deep": Color("0a1020"),
				"foam": Color("c0d8ff"), "rock_top": Color("6c6a80"), "rock_bot": Color("2a2638"), "cap": Color("ffb347"),
				"cap_hi": Color("ffe0a0"), "deco": "boiler", "stars": true, "glint": Color("ffb0a0"),
			},
		},
	]


static func map_count() -> int:
	return maps().size()


static func get_map(i: int) -> Dictionary:
	var m: Array = maps()
	return m[clampi(i, 0, m.size() - 1)]


static func weapon_for(bot_kind: String, act: int) -> String:
	match act:
		Act.JUMP:
			return "jump"
		Act.ROCKET:
			return "rocket"
		Act.SPEC_A:
			return BOTS[bot_kind].specials[0]
		Act.SPEC_B:
			return BOTS[bot_kind].specials[1]
	return ""


static func slot_color(slot: int) -> Color:
	return SLOT_COLORS[posmod(slot, SLOT_COLORS.size())]


static var _font: Font
static func font() -> Font:
	if _font == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Segoe UI Black", "Arial Black", "Roboto Black", "Roboto", "sans-serif"])
		f.font_weight = 900
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		_font = f
	return _font


static var _theme: Theme
static func ui_theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 20
	var mk := func(bg: Color, border: Color, bw: int = 3, r: int = 14) -> StyleBoxFlat:
		var s := StyleBoxFlat.new()
		s.bg_color = bg
		s.border_color = border
		s.set_border_width_all(bw)
		s.set_corner_radius_all(r)
		s.content_margin_left = 16
		s.content_margin_right = 16
		s.content_margin_top = 8
		s.content_margin_bottom = 8
		s.shadow_color = Color(0, 0, 0, 0.35)
		s.shadow_size = 0
		s.shadow_offset = Vector2(0, 4)
		return s
	var normal: StyleBoxFlat = mk.call(Color("2d2452"), OUTLINE)
	normal.shadow_size = 1
	var hover: StyleBoxFlat = mk.call(Color("3d3170"), Color("ffcf6e"))
	var pressed: StyleBoxFlat = mk.call(Color("ff8a3d"), OUTLINE)
	var disabled: StyleBoxFlat = mk.call(Color("2a2440"), Color("3a3258"))
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("disabled", "Button", disabled)
	t.set_color("font_color", "Button", Color("fff4e0"))
	t.set_color("font_hover_color", "Button", Color("ffffff"))
	t.set_color("font_pressed_color", "Button", OUTLINE)
	t.set_color("font_disabled_color", "Button", Color("6e6690"))
	t.set_color("font_outline_color", "Button", OUTLINE)
	t.set_constant("outline_size", "Button", 0)
	t.set_font_size("font_size", "Button", 22)
	var le: StyleBoxFlat = mk.call(Color("150f2c"), Color("4b3f80"), 3, 12)
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", mk.call(Color("150f2c"), Color("ffcf6e"), 3, 12))
	t.set_color("font_color", "LineEdit", Color("fff4e0"))
	t.set_color("caret_color", "LineEdit", Color("ffcf6e"))
	t.set_font_size("font_size", "LineEdit", 22)
	t.set_color("font_color", "Label", Color("fff4e0"))
	t.set_color("font_outline_color", "Label", OUTLINE)
	t.set_constant("outline_size", "Label", 6)
	var panel: StyleBoxFlat = mk.call(Color(0.09, 0.06, 0.2, 0.88), OUTLINE, 4, 22)
	panel.content_margin_left = 22
	panel.content_margin_right = 22
	panel.content_margin_top = 18
	panel.content_margin_bottom = 18
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.25)
	sb.set_corner_radius_all(4)
	t.set_stylebox("grabber", "VScrollBar", sb)
	_theme = t
	return t
