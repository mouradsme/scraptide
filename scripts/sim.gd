class_name Sim
extends RefCounted
## The battle rules and physics. Only the host steps it; clients keep one
## around for the terrain (aim previews).

signal event(e: Dictionary)

const DT := 1.0 / 60.0
const MAX_RESOLVE := 10.0
const PROJ_KINDS := ["rocket", "pellet", "lance", "seed", "shard", "hook", "orb", "bomb",
	"napalm", "drill", "cluster", "bomblet", "homing", "mini", "disc", "prism", "goo", "meteor", "twister", "beam"]
const BEAM_FX := ["freeze", "leech", "swap", "emp"]
const ZONE_KINDS := ["fire", "goo", "tractor"]
const PIERCE := ["lance", "disc", "twister"]
const OWNER_SAFE := ["lance", "hook", "pellet", "disc", "twister", "beam", "mini"]

var map: Dictionary
var polys: Array = [] # {pts, n (outward normals per edge), box, alive, brk...}
var breakables: Array = [] # the breakable polys, in map order
var map_breakables := 0 # how many came with the map (the rest were built in battle)
var wrap := false
var water_y := 790.0
var bots := {} # id -> Dictionary
var projs: Array = []
var wells: Array = []
var zones: Array = [] # {kind, pos, t, life, owner, r, tick, hit}
var pickups: Array = [] # {id, kind, pos}
var pending: Array = [] # {at, f}
var t := 0.0
var turn := 0
var strike_x := -1.0
var resolving := false
var rng := RandomNumberGenerator.new()
var friendly_fire := false
var _next_id := 1
var _ko_order := 0


func _init(map_index: int) -> void:
	map = ST.get_map(map_index)
	wrap = map.wrap
	water_y = map.water
	for pts in map.polys:
		polys.append(_prep_poly(pts))
	for b in map.get("breakables", []):
		add_breakable(b.kind, b.rect, float(b.hp))
	map_breakables = breakables.size()
	rng.randomize()


static func _prep_poly(pts: PackedVector2Array) -> Dictionary:
	var ns := PackedVector2Array()
	var box := Rect2(pts[0], Vector2.ZERO)
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		box = box.expand(a)
		var e := (b - a).normalized()
		var n := Vector2(e.y, -e.x)
		var mid := (a + b) * 0.5
		if Geometry2D.is_point_in_polygon(mid + n * 2.0, pts):
			n = -n
		ns.append(n)
	return {"pts": pts, "n": ns, "box": box, "alive": true, "brk": false}


# ------------------------------------------------------------------ setup
func add_breakable(kind: String, r: Rect2, hp: float) -> Dictionary:
	var poly := _prep_poly(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]))
	poly.brk = true
	poly.kind = kind
	poly.hp = hp
	poly.max = float(ST.BREAK_HP.get(kind, hp))
	poly.rect = r
	poly.bi = breakables.size()
	polys.append(poly)
	breakables.append(poly)
	return poly


func add_bot(id: int, slot: int, kind: String, pname: String, spawn: Vector2, team: int = -1) -> void:
	var d: Dictionary = ST.BOTS[kind]
	bots[id] = {
		"id": id, "slot": slot, "team": team if team >= 0 else slot, "kind": kind, "name": pname,
		"pos": spawn, "vel": Vector2.ZERO, "r": ST.BOT_R,
		"hp": float(d.hp), "max_hp": float(d.hp), "alive": true, "ground": false,
		"weight": d.weight, "acc": d.accuracy, "jumpm": d.jump,
		"cd": [0, 0], "fx": {"dmg": 0, "armor": 0, "poison": 0, "frozen": 0},
		"ward": false, "phase": false, "slam": 0, "air_t": 0.0, "settle_t": 0.0, "aim": Vector2(1, -0.6) if spawn.x < 800 else Vector2(-1, -0.6),
		"place": 0, "cause": "", "last_hit": -1, "dealt": 0.0, "kos": 0,
	}


func allies(a: int, b: int) -> bool:
	return a != b and bots.has(a) and bots.has(b) and bots[a].team == bots[b].team


## Teams that still have a bot in play.
func alive_teams() -> Array:
	var out := []
	for id in bots:
		if bots[id].alive and not bots[id].team in out:
			out.append(bots[id].team)
	return out


func alive_ids() -> Array:
	var out := []
	for id in bots:
		if bots[id].alive:
			out.append(id)
	return out


# ------------------------------------------------------------------ turns
func begin_turn() -> void:
	turn += 1
	for id in bots:
		var b: Dictionary = bots[id]
		b.cd[0] = maxi(0, b.cd[0] - 1)
		b.cd[1] = maxi(0, b.cd[1] - 1)
	strike_x = -1.0
	if turn >= 3 and turn % 3 == 0:
		var ids := alive_ids()
		if not ids.is_empty():
			var target: Dictionary = bots[ids[rng.randi() % ids.size()]]
			strike_x = clampf(target.pos.x + rng.randf_range(-90, 90), 120, ST.ARENA.x - 120)
	if turn > ST.SUDDEN_DEATH_TURN:
		water_y = maxf(water_y - 34.0, 360.0)
		for pk in pickups.duplicate():
			if pk.pos.y > water_y - 10:
				pickups.erase(pk)


## plans: id -> {a: Act, v: Vector2}
func begin_resolve(plans: Dictionary) -> void:
	t = 0.0
	resolving = true
	pending.clear()
	for id in bots:
		var b: Dictionary = bots[id]
		b.ward = false
		b.phase = false
		b.slam = 0
		b.settle_t = 0.0
		if b.alive and b.fx.poison > 0:
			damage(b, 8.0, -1)
			event.emit({"k": "poison", "id": id, "p": b.pos})
	for id in plans:
		if not bots.has(id):
			continue
		var b: Dictionary = bots[id]
		if not b.alive:
			continue
		if b.fx.frozen > 0:
			event.emit({"k": "frozen", "id": id, "p": b.pos})
			continue
		_apply_action(b, int(plans[id].a), plans[id].v)
	if strike_x >= 0.0:
		for i in 3:
			var x := strike_x + (i - 1) * 75.0 + rng.randf_range(-12, 12)
			_later(0.45 + i * 0.22, func(): _spawn_proj("bomb", Vector2(x, -40), Vector2(rng.randf_range(-20, 20), 420), -1))


func end_resolve() -> void:
	resolving = false
	zones.clear()
	for id in bots:
		var b: Dictionary = bots[id]
		b.ward = false
		b.phase = false
		for k in b.fx:
			b.fx[k] = maxi(0, b.fx[k] - 1)
	strike_x = -1.0
	if turn % 2 == 0 and pickups.size() < 3:
		_spawn_pickup()


func is_settled() -> bool:
	if t >= MAX_RESOLVE:
		return true
	if t < 1.0 or not projs.is_empty() or not wells.is_empty() or not zones.is_empty() or not pending.is_empty():
		return false
	for id in bots:
		var b: Dictionary = bots[id]
		if b.alive and b.settle_t < 0.25:
			return false
	return true


func _later(delay: float, f: Callable) -> void:
	pending.append({"at": t + delay, "f": f})


# ------------------------------------------------------------------ actions
func _apply_action(b: Dictionary, act: int, v: Vector2) -> void:
	var w := ST.weapon_for(b.kind, act)
	if w == "":
		return
	var slot := -1
	if act == ST.Act.SPEC_A:
		slot = 0
	elif act == ST.Act.SPEC_B:
		slot = 1
	if slot >= 0:
		if b.cd[slot] > 0:
			return
		b.cd[slot] = int(ST.WEAPONS[w].cd)
	if v.length() < 0.05:
		v = b.aim
	b.aim = v.limit_length(1.0)
	var W: Dictionary = ST.WEAPONS
	var power := clampf(v.length(), 0.15, 1.0)
	var dir := v.normalized()
	# shaky hands: lower accuracy adds spread
	var miss := 1.0 - float(b.acc)
	if not ST.WEAPONS[w].aim in ["jump", "point", "none"]:
		dir = dir.rotated(rng.randf_range(-0.13, 0.13) * miss)
		power *= 1.0 + rng.randf_range(-0.08, 0.08) * miss
	var muzzle: Vector2 = b.pos + dir * (b.r + 8)
	event.emit({"k": "act", "id": b.id, "w": w, "p": b.pos})
	match w:
		"jump":
			b.vel = dir * power * ST.JUMP_SPEED * b.jumpm
			b.ground = false
		"rocket":
			_spawn_proj("rocket", muzzle, dir * power * ST.ROCKET_SPEED, b.id)
		"quake":
			var vel: Vector2 = dir * power * 640.0 * b.jumpm
			vel.y = minf(vel.y, -380.0)
			b.vel = vel
			b.ground = false
			b.slam = 1
			b.air_t = 0.0
		"scatter":
			for i in 5:
				var d := dir.rotated((i - 2) * 0.13)
				_spawn_proj("pellet", muzzle, d * maxf(power, 0.55) * 1150.0, b.id)
		"blink":
			var target: Vector2 = b.pos + v.limit_length(1.0) * float(ST.WEAPONS.blink.range)
			_later(0.3, func(): _do_blink(b, target))
		"lance":
			_spawn_proj("lance", muzzle, dir * 1750.0, b.id)
		"thorn":
			_spawn_proj("seed", muzzle, dir * power * 980.0, b.id)
		"ward":
			b.ward = true
		"tether":
			_spawn_proj("hook", muzzle, dir * 1450.0, b.id)
		"well":
			_spawn_proj("orb", muzzle, dir * power * 920.0, b.id)
		"napalm":
			_spawn_proj("napalm", muzzle, dir * power * W.napalm.speed, b.id)
		"afterburn":
			var from: Vector2 = b.pos
			b.vel = dir * power * ST.JUMP_SPEED * 1.4 * b.jumpm
			b.ground = false
			_later(0.06, func(): explode(from - dir * 26.0, W.afterburn.blast, W.afterburn.dmg, W.afterburn.kb, b.id, b.id, "fire"))
		"bunker":
			var at: Vector2 = b.pos + v.limit_length(1.0) * float(W.bunker.range)
			_later(0.25, func(): _build_bunker(b, at))
		"mend":
			b.hp = minf(b.max_hp, b.hp + float(W.mend.heal))
			b.fx.poison = 0
			event.emit({"k": "heal", "id": b.id, "n": int(W.mend.heal), "p": b.pos})
		"drill":
			_spawn_proj("drill", muzzle, dir * power * W.drill.speed, b.id)
		"cluster":
			_spawn_proj("cluster", muzzle, dir * power * W.cluster.speed, b.id)
		"homing":
			_spawn_proj("homing", muzzle, dir * power * W.homing.speed, b.id)
		"barrage":
			for i in 3:
				var d2 := dir.rotated((i - 1) * 0.06 + rng.randf_range(-0.03, 0.03))
				var pw := power * (1.0 + (i - 1) * 0.05)
				_later(i * 0.16, func():
					if b.alive:
						_spawn_proj("mini", b.pos + d2 * (b.r + 8), d2 * pw * W.barrage.speed, b.id))
		"phase":
			b.phase = true
		"disc":
			var dp := _spawn_proj("disc", muzzle, dir * 1100.0, b.id)
			dp["home"] = false
		"ricochet":
			var rp := _spawn_proj("prism", muzzle, dir * power * W.ricochet.speed, b.id)
			rp["bounces"] = 0
		"freeze", "leech", "swap", "emp":
			var bp := _spawn_proj("beam", muzzle, dir * 1900.0, b.id)
			bp["fx"] = w
			bp.life = float(W[w].len) / 1900.0
		"goo":
			_spawn_proj("goo", muzzle, dir * power * W.goo.speed, b.id)
		"meteor":
			var mx: Vector2 = b.pos + v.limit_length(1.0) * float(W.meteor.range)
			event.emit({"k": "mark", "p": mx, "id": b.id})
			_later(0.5, func(): _spawn_proj("meteor", Vector2(mx.x, -80.0), Vector2(0, 1100.0), b.id))
		"abduct":
			var ax: Vector2 = b.pos + v.limit_length(1.0) * float(W.abduct.range)
			_later(0.2, func(): _add_zone("tractor", Vector2(ax.x, ax.y), 1.1, b.id, 70.0))
		"twister":
			var tdir := dir
			_spawn_proj("twister", muzzle + tdir * 10.0, tdir * 430.0, b.id)
		"nova":
			_later(0.25, func():
				if b.alive:
					explode(b.pos, W.nova.blast, W.nova.dmg, W.nova.kb, b.id, b.id, "nova"))


func _do_blink(b: Dictionary, target: Vector2) -> void:
	if not b.alive:
		return
	target.x = clampf(target.x, 30, ST.ARENA.x - 30) if not wrap else fposmod(target.x, ST.ARENA.x)
	target.y = clampf(target.y, 30, water_y - 40)
	var spot := target
	for i in 40:
		if _free_spot(spot, b.r + 2):
			break
		spot.y -= 10
	if not _free_spot(spot, b.r + 2):
		spot = b.pos
	event.emit({"k": "blink", "id": b.id, "a": b.pos, "p": spot})
	b.pos = spot
	b.vel = Vector2(0, -60)
	b.ground = false
	b.settle_t = 0.0


func _build_bunker(b: Dictionary, at: Vector2) -> void:
	if not b.alive:
		return
	if wrap:
		at.x = fposmod(at.x, ST.ARENA.x)
	at.x = clampf(at.x, 30, ST.ARENA.x - 30)
	# drop it down onto whatever is below the aimed spot
	var hit := ray_terrain(at + Vector2(0, -10), Vector2(at.x, water_y + 40))
	var ground_y: float = hit.p.y if not hit.is_empty() else water_y
	var r := Rect2(at.x - 20, ground_y - 96, 40, 96)
	var ok := not hit.is_empty() and ground_y - at.y < 260.0
	for id in bots:
		var o: Dictionary = bots[id]
		if o.alive and r.grow(o.r).has_point(o.pos):
			ok = false
	if ok and r.position.y < 0.0:
		ok = false
	if not ok:
		event.emit({"k": "fizzle", "p": at})
		return
	var poly := add_breakable("steel", r, 70.0)
	event.emit({"k": "build", "i": poly.bi, "p": r.get_center(), "r": r.size, "rect": [r.position.x, r.position.y, r.size.x, r.size.y]})


func _add_zone(kind: String, pos: Vector2, life: float, owner: int, r: float) -> void:
	zones.append({"kind": kind, "pos": pos, "t": 0.0, "life": life, "owner": owner, "r": r, "tick": 0.0, "hit": {}})
	event.emit({"k": "zone", "w": kind, "p": pos})


func _step_zone(z: Dictionary) -> void:
	z.t += DT
	z.tick -= DT
	var tick: bool = z.tick <= 0.0
	if tick:
		z.tick = 0.25
	for id in bots:
		var b: Dictionary = bots[id]
		if not b.alive or b.phase:
			continue
		match z.kind:
			"fire":
				if b.pos.distance_to(z.pos) < z.r + b.r * 0.5 and tick:
					damage(b, 4.0 * _mult(z.owner), z.owner)
			"goo":
				if b.pos.distance_to(z.pos) < z.r + b.r * 0.5:
					b.vel.x *= 0.9
					if not z.hit.has(id) and not (not friendly_fire and allies(z.owner, id)):
						z.hit[id] = true
						b.fx.poison = maxi(b.fx.poison, 3)
						event.emit({"k": "poison", "id": id, "p": b.pos})
			"tractor":
				if absf(b.pos.x - z.pos.x) < z.r and z.t < z.life - 0.15:
					if not z.hit.has(id):
						z.hit[id] = true
						damage(b, float(ST.WEAPONS.abduct.dmg) * _mult(z.owner), z.owner)
					b.vel.y = maxf(b.vel.y - 2900.0 / b.weight * DT, -520.0)
					b.vel.x = move_toward(b.vel.x, (z.pos.x - b.pos.x) * 2.0, 600.0 * DT)
					b.ground = false
					b.settle_t = 0.0


func _free_spot(p: Vector2, r: float) -> bool:
	for poly in polys:
		if not poly.alive:
			continue
		if not poly.box.grow(r).has_point(p):
			continue
		if Geometry2D.is_point_in_polygon(p, poly.pts):
			return false
		var pts: PackedVector2Array = poly.pts
		for i in pts.size():
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i], pts[(i + 1) % pts.size()])) < r:
				return false
	return true


func _spawn_proj(kind: String, pos: Vector2, vel: Vector2, owner: int) -> Dictionary:
	var p := {"id": _next_id, "kind": kind, "pos": pos, "vel": vel, "owner": owner, "age": 0.0,
		"g": 1.0, "r": 6.0, "life": 7.0, "hits": [], "stuck": false, "sbot": -1, "soff": Vector2.ZERO, "fuse": 0.0}
	_next_id += 1
	match kind:
		"pellet":
			p.g = 0.55
			p.life = 0.75
			p.r = 4.0
		"lance":
			p.g = 0.0
			p.life = 0.85
			p.r = 7.0
		"hook":
			p.g = 0.35
			p.life = 0.5
		"shard":
			p.r = 5.0
		"orb":
			p.r = 9.0
		"bomb", "meteor":
			p.r = 9.0
			if kind == "meteor":
				p.r = 14.0
				p.g = 0.4
		"bomblet":
			p.r = 5.0
		"mini":
			p.r = 5.0
		"homing":
			p.life = 5.0
		"disc":
			p.g = 0.0
			p.r = 10.0
			p.life = 2.4
		"twister":
			p.g = 0.0
			p.r = 30.0
			p.life = float(ST.WEAPONS.twister.len) / 430.0
		"beam":
			p.g = 0.0
			p.r = 6.0
		"prism":
			p.r = 8.0
	projs.append(p)
	return p


# ------------------------------------------------------------------ step
func step() -> void:
	t += DT
	for e in pending.duplicate():
		if t >= e.at:
			pending.erase(e)
			e.f.call()
	for w in wells.duplicate():
		w.t += DT
		if w.t >= w.life:
			wells.erase(w)
			explode(w.pos, ST.WEAPONS.well.blast, ST.WEAPONS.well.dmg, ST.WEAPONS.well.kb, w.owner)
	for z in zones.duplicate():
		_step_zone(z)
		if z.t >= z.life:
			zones.erase(z)
	for id in bots:
		_step_bot(bots[id])
	_bot_contacts()
	for p in projs.duplicate():
		if projs.has(p):
			_step_proj(p)


func _well_pull(pos: Vector2, strength: float) -> Vector2:
	var acc := Vector2.ZERO
	for w in wells:
		var d: Vector2 = w.pos - pos
		var dist := d.length()
		if dist < 270.0 and dist > 4.0:
			acc += d / dist * strength * (1.0 - dist / 270.0 * 0.6)
	return acc


func _step_bot(b: Dictionary) -> void:
	if not b.alive:
		return
	var was_ground: bool = b.ground
	b.vel.y += ST.GRAVITY * DT
	if b.slam == 1 and b.vel.y > 0:
		b.vel.y += 900.0 * DT
	b.vel += _well_pull(b.pos, 1500.0 / b.weight) * DT
	b.vel = b.vel.limit_length(1500.0)
	var hit_speed := 0.0
	b.ground = false
	for s in 2:
		b.pos += b.vel * DT * 0.5
		var res := _collide(b.pos, b.vel, b.r, 0.22)
		b.pos = res.pos
		if res.hit:
			hit_speed = maxf(hit_speed, res.impact)
		b.vel = res.vel
		if res.ground:
			b.ground = true
	var supported: bool = b.ground or b.get("on_bot", false)
	b.on_bot = false
	if supported:
		var fr := 150.0 if b.fx.frozen > 0 else 1100.0
		b.vel.x = move_toward(b.vel.x, 0.0, fr * DT)
		b.air_t = 0.0
	else:
		b.air_t += DT
	if b.ground and not was_ground and hit_speed > 260.0:
		event.emit({"k": "land", "id": b.id, "p": b.pos, "s": hit_speed})
	if b.slam == 1 and b.ground and t > 0.15:
		b.slam = 0
		explode(b.pos + Vector2(0, 12), ST.WEAPONS.quake.blast, ST.WEAPONS.quake.dmg, ST.WEAPONS.quake.kb, b.id, b.id, "quake")
	if supported and b.vel.length() < 28.0:
		b.settle_t += DT
	else:
		b.settle_t = 0.0
	# pickups
	for pk in pickups.duplicate():
		if b.pos.distance_to(pk.pos) < b.r + 18.0:
			pickups.erase(pk)
			_collect(b, pk)
	# edges, rifts, water
	if wrap:
		if b.pos.x < 0.0 or b.pos.x > ST.ARENA.x:
			var from: Vector2 = b.pos
			b.pos.x = fposmod(b.pos.x, ST.ARENA.x)
			event.emit({"k": "warp", "a": from, "p": b.pos})
	elif b.pos.x < -110.0 or b.pos.x > ST.ARENA.x + 110.0:
		kill(b, "ringout")
		return
	if b.pos.y > water_y + b.r * 0.5:
		event.emit({"k": "splash", "p": Vector2(b.pos.x, water_y), "big": true})
		kill(b, "sank")


func _bot_contacts() -> void:
	var ids := alive_ids()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a: Dictionary = bots[ids[i]]
			var b: Dictionary = bots[ids[j]]
			var d: Vector2 = b.pos - a.pos
			var dist := d.length()
			var minD: float = a.r + b.r
			if dist >= minD or dist < 0.01:
				continue
			var n := d / dist
			if n.y < -0.5:
				b.on_bot = true # b rests on a
			elif n.y > 0.5:
				a.on_bot = true
			var push := minD - dist
			var wa: float = a.weight
			var wb: float = b.weight
			a.pos -= n * push * wb / (wa + wb)
			b.pos += n * push * wa / (wa + wb)
			var rel: float = (b.vel - a.vel).dot(n)
			if rel < 0:
				var jimp := -(1.3) * rel / (1.0 / wa + 1.0 / wb)
				a.vel -= n * jimp / wa
				b.vel += n * jimp / wb
				if absf(rel) > 300:
					event.emit({"k": "bump", "p": (a.pos + b.pos) * 0.5})


## Circle vs terrain. Returns {pos, vel, ground, hit, impact}.
func _collide(pos: Vector2, vel: Vector2, r: float, bounce: float) -> Dictionary:
	var ground := false
	var hit := false
	var impact := 0.0
	for poly in polys:
		if not poly.alive or not poly.box.grow(r + 2).has_point(pos):
			continue
		var pts: PackedVector2Array = poly.pts
		var ns: PackedVector2Array = poly.n
		if Geometry2D.is_point_in_polygon(pos, pts):
			# deep inside: pop out through the nearest edge
			var best := INF
			var bi := 0
			for i in pts.size():
				var cp := Geometry2D.get_closest_point_to_segment(pos, pts[i], pts[(i + 1) % pts.size()])
				var dd := pos.distance_to(cp)
				if dd < best:
					best = dd
					bi = i
			var cp2 := Geometry2D.get_closest_point_to_segment(pos, pts[bi], pts[(bi + 1) % pts.size()])
			pos = cp2 + ns[bi] * r
			var vn := vel.dot(ns[bi])
			if vn < 0:
				vel -= ns[bi] * vn * (1.0 + bounce)
			hit = true
			if ns[bi].y < -0.55:
				ground = true
			continue
		for i in pts.size():
			var cp := Geometry2D.get_closest_point_to_segment(pos, pts[i], pts[(i + 1) % pts.size()])
			var d := pos - cp
			var dist := d.length()
			if dist >= r:
				continue
			var n: Vector2 = d / dist if dist > 0.001 else ns[i]
			pos = cp + n * r
			var vn := vel.dot(n)
			if vn < 0:
				impact = maxf(impact, -vn)
				vel -= n * vn * (1.0 + (bounce if -vn > 120.0 else 0.0))
			hit = true
			if n.y < -0.55:
				ground = true
	return {"pos": pos, "vel": vel, "ground": ground, "hit": hit, "impact": impact}


## First terrain hit along a segment: {p, n} or empty.
func ray_terrain(a: Vector2, b: Vector2) -> Dictionary:
	var best := INF
	var out := {}
	for poly in polys:
		if not poly.alive:
			continue
		var box: Rect2 = poly.box
		if not box.grow(4).intersects(Rect2(a, Vector2.ZERO).expand(b)):
			continue
		var pts: PackedVector2Array = poly.pts
		for i in pts.size():
			var hitp = Geometry2D.segment_intersects_segment(a, b, pts[i], pts[(i + 1) % pts.size()])
			if hitp != null:
				var d := a.distance_squared_to(hitp)
				if d < best:
					best = d
					out = {"p": hitp, "n": poly.n[i], "poly": poly}
	return out


func _step_proj(p: Dictionary) -> void:
	p.age += DT
	if p.stuck:
		if p.sbot >= 0 and bots.has(p.sbot) and bots[p.sbot].alive:
			p.pos = bots[p.sbot].pos + p.soff
		p.fuse -= DT
		if p.fuse <= 0.0:
			projs.erase(p)
			_thorn_burst(p)
		return
	if p.age > p.life:
		projs.erase(p)
		match p.kind:
			"pellet", "lance", "hook", "disc", "twister", "beam":
				event.emit({"k": "fizzle", "p": p.pos})
			_:
				_impact(p, p.pos, Vector2.UP, -1)
		return
	# special flight rules
	match p.kind:
		"homing":
			if p.age > 0.3:
				var tgt := _seek_target(p)
				if tgt != Vector2.INF:
					var want: Vector2 = (tgt - p.pos).normalized()
					var cur: Vector2 = p.vel.normalized()
					var ang := cur.angle_to(want)
					var spd := maxf(p.vel.length(), 640.0)
					p.vel = cur.rotated(clampf(ang, -3.4 * DT, 3.4 * DT)) * spd
					p.g = 0.0
		"cluster":
			if p.age > 0.2 and p.vel.y > 0.0:
				projs.erase(p)
				event.emit({"k": "split", "p": p.pos})
				for i in 4:
					var d := Vector2(p.vel.x * 0.5 + (i - 1.5) * 150.0, -120.0 + absf(i - 1.5) * 40.0)
					_spawn_proj("bomblet", p.pos, d, p.owner)
				return
		"disc":
			if not p.home and p.age > 0.55:
				p.home = true
				p.hits = []
			if p.home:
				if not bots.has(p.owner) or not bots[p.owner].alive:
					p.vel = p.vel.limit_length(900.0)
				else:
					var back: Vector2 = bots[p.owner].pos - p.pos
					if back.length() < 34.0:
						projs.erase(p)
						event.emit({"k": "catch", "id": p.owner, "p": p.pos})
						return
					p.vel = p.vel.lerp(back.normalized() * 1150.0, 6.0 * DT)
		"drill":
			if p.get("drilling", false):
				p.drill_t -= DT
				if p.drill_t <= 0.0:
					projs.erase(p)
					_impact(p, p.pos, Vector2.UP, -1)
					return
	p.vel.y += ST.GRAVITY * p.g * DT
	if p.kind != "orb" and p.kind != "disc" and p.kind != "twister":
		p.vel += _well_pull(p.pos, 1300.0) * DT
	var a: Vector2 = p.pos
	var b: Vector2 = a + p.vel * DT
	# bots along the segment
	var hit_bot := -1
	var hit_d := INF
	var hit_at := b
	for id in bots:
		var bot: Dictionary = bots[id]
		if not bot.alive or id in p.hits or bot.phase:
			continue
		if id == p.owner and (p.age < 0.12 or p.kind in OWNER_SAFE):
			continue
		var rad: float = bot.r + p.r + (22.0 if bot.ward else 0.0)
		var cp := Geometry2D.get_closest_point_to_segment(bot.pos, a, b)
		if cp.distance_to(bot.pos) < rad:
			var d := a.distance_to(cp)
			if d < hit_d:
				hit_d = d
				hit_bot = id
				hit_at = cp
	var through: bool = p.kind == "disc" or p.kind == "twister" or p.get("drilling", false)
	var th := {} if through else ray_terrain(a, b)
	if not th.is_empty() and a.distance_to(th.p) < hit_d:
		if th.poly.brk and p.kind == "lance":
			hit_breakable(th.poly, ST.WEAPONS.lance.dmg * _mult(p.owner))
		match p.kind:
			"drill":
				p.drilling = true
				p.drill_t = 0.3
				p.vel *= 0.55
				p.g = 0.0
				p.pos = th.p
				event.emit({"k": "dig", "p": th.p})
				return
			"prism":
				if p.bounces < 3:
					p.bounces += 1
					var nrm: Vector2 = th.n
					p.vel = p.vel.bounce(nrm) * 0.82
					p.pos = th.p + nrm * (p.r + 1.0)
					event.emit({"k": "bounce", "p": th.p})
					return
		_impact(p, th.p + th.n * 2.0, th.n, -1)
		return
	if hit_bot >= 0:
		var bot: Dictionary = bots[hit_bot]
		if bot.ward and p.kind != "lance":
			event.emit({"k": "ward_hit", "id": hit_bot, "p": hit_at})
		_impact(p, hit_at, (hit_at - bot.pos).normalized(), hit_bot)
		return
	p.pos = b
	if wrap:
		if p.pos.x < 0.0 or p.pos.x > ST.ARENA.x:
			p.pos.x = fposmod(p.pos.x, ST.ARENA.x)
	elif p.pos.x < -400 or p.pos.x > ST.ARENA.x + 400:
		projs.erase(p)
		return
	if p.pos.y > water_y and p.kind != "disc":
		projs.erase(p)
		event.emit({"k": "splash", "p": Vector2(p.pos.x, water_y), "big": false})


## Nearest enemy of the projectile's owner, for seekers.
func _seek_target(p: Dictionary) -> Vector2:
	var best := INF
	var out := Vector2.INF
	for id in bots:
		var o: Dictionary = bots[id]
		if not o.alive or id == p.owner or o.phase or allies(p.owner, id):
			continue
		var d: float = p.pos.distance_to(o.pos)
		if d < best and d < 900.0:
			best = d
			out = o.pos
	return out


func _impact(p: Dictionary, at: Vector2, n: Vector2, bot_id: int) -> void:
	var W: Dictionary = ST.WEAPONS
	match p.kind:
		"rocket":
			projs.erase(p)
			explode(at, W.rocket.blast, W.rocket.dmg, W.rocket.kb, p.owner)
		"pellet":
			projs.erase(p)
			explode(at, W.scatter.blast, W.scatter.dmg, W.scatter.kb, p.owner, -1, "small")
		"shard":
			projs.erase(p)
			explode(at, 42, 9, 220, p.owner, -1, "small")
		"bomb":
			projs.erase(p)
			explode(at, 84, 22, 560, -1, -1, "big")
		"lance":
			if bot_id >= 0:
				var bot: Dictionary = bots[bot_id]
				p.hits.append(bot_id)
				damage(bot, W.lance.dmg * _mult(p.owner), p.owner)
				var dir: Vector2 = p.vel.normalized()
				bot.vel += (dir + Vector2(0, -0.3)).normalized() * W.lance.kb / bot.weight * (0.25 if bot.ward else 1.0)
				bot.ground = false
				event.emit({"k": "zap", "p": at})
				# keeps flying
				p.pos = at + p.vel * DT
			else:
				projs.erase(p)
				event.emit({"k": "zap", "p": at})
		"seed":
			p.stuck = true
			p.vel = Vector2.ZERO
			p.pos = at
			p.fuse = 0.9
			if bot_id >= 0:
				p.sbot = bot_id
				p.soff = at - bots[bot_id].pos
			p["n"] = n
			event.emit({"k": "stick", "p": at})
		"hook":
			projs.erase(p)
			if not bots.has(p.owner):
				return
			var owner: Dictionary = bots[p.owner]
			event.emit({"k": "tether", "a": owner.pos, "p": at})
			if bot_id >= 0:
				var bot: Dictionary = bots[bot_id]
				damage(bot, W.tether.dmg * _mult(p.owner), p.owner)
				var to: Vector2 = owner.pos - bot.pos
				var pull := clampf(to.length() * 1.6, 380.0, 900.0)
				bot.vel = to.normalized() * pull / sqrt(bot.weight) + Vector2(0, -280)
				bot.ground = false
			elif owner.alive:
				var to2: Vector2 = at - owner.pos
				var pull2 := clampf(to2.length() * 1.7, 380.0, 950.0)
				owner.vel = to2.normalized() * pull2 + Vector2(0, -240)
				owner.ground = false
		"orb":
			projs.erase(p)
			wells.append({"pos": at + n * 10.0, "t": 0.0, "life": 1.6, "owner": p.owner})
			event.emit({"k": "well", "p": at + n * 10.0})
		"napalm":
			projs.erase(p)
			explode(at, W.napalm.blast, W.napalm.dmg, W.napalm.kb, p.owner, -1, "fire")
			_add_zone("fire", at + n * 6.0, 2.2, p.owner, 82.0)
		"drill":
			projs.erase(p)
			for poly in breakables:
				if poly.alive and poly.rect.grow(W.drill.blast * 0.6).has_point(at):
					hit_breakable(poly, W.drill.dmg * _mult(p.owner))
			explode(at, W.drill.blast, W.drill.dmg, W.drill.kb, p.owner)
		"cluster":
			projs.erase(p)
			explode(at, W.cluster.blast, W.cluster.dmg, W.cluster.kb, p.owner, -1, "small")
		"bomblet":
			projs.erase(p)
			explode(at, W.cluster.blast, W.cluster.dmg, W.cluster.kb, p.owner, -1, "small")
		"homing":
			projs.erase(p)
			explode(at, W.homing.blast, W.homing.dmg, W.homing.kb, p.owner)
		"mini":
			projs.erase(p)
			explode(at, W.barrage.blast, W.barrage.dmg, W.barrage.kb, p.owner, -1, "small")
		"prism":
			projs.erase(p)
			explode(at, W.ricochet.blast, W.ricochet.dmg, W.ricochet.kb, p.owner, -1, "prism")
		"goo":
			projs.erase(p)
			explode(at, W.goo.blast, W.goo.dmg, W.goo.kb, p.owner, -1, "goo")
			_add_zone("goo", at + n * 6.0, 1.4, p.owner, 92.0)
		"meteor":
			projs.erase(p)
			explode(at, W.meteor.blast, W.meteor.dmg, W.meteor.kb, p.owner, -1, "big")
		"disc", "twister":
			if bot_id >= 0:
				var bot2: Dictionary = bots[bot_id]
				p.hits.append(bot_id)
				var wd: Dictionary = W[p.kind]
				damage(bot2, float(wd.dmg) * _mult(p.owner), p.owner)
				var push: Vector2
				if p.kind == "twister":
					push = Vector2(signf(p.vel.x) * 0.45, -1.0).normalized()
				else:
					push = (p.vel.normalized() + Vector2(0, -0.4)).normalized()
				bot2.vel += push * float(wd.kb) / bot2.weight * (0.25 if bot2.ward else 1.0)
				bot2.ground = false
				bot2.settle_t = 0.0
				event.emit({"k": "zap" if p.kind == "disc" else "gust", "p": at})
				p.pos = at + p.vel * DT
			else:
				projs.erase(p)
		"beam":
			projs.erase(p)
			event.emit({"k": "beam", "w": p.fx, "a": bots[p.owner].pos if bots.has(p.owner) else at, "p": at})
			if bot_id < 0 or not bots.has(p.owner):
				return
			var tb: Dictionary = bots[bot_id]
			var me: Dictionary = bots[p.owner]
			var foe := friendly_fire or not allies(p.owner, bot_id)
			match p.fx:
				"freeze":
					damage(tb, W.freeze.dmg * _mult(p.owner), p.owner)
					if foe and tb.alive:
						tb.fx.frozen = maxi(tb.fx.frozen, 2)
						event.emit({"k": "chill", "id": bot_id, "p": tb.pos})
				"leech":
					var before: float = tb.hp
					damage(tb, W.leech.dmg * _mult(p.owner), p.owner)
					var got: float = before - tb.hp
					if got > 0.0 and me.alive:
						me.hp = minf(me.max_hp, me.hp + got)
						event.emit({"k": "heal", "id": me.id, "n": int(got), "p": me.pos})
				"swap":
					damage(tb, W.swap.dmg * _mult(p.owner), p.owner)
					if me.alive and tb.alive:
						var pa: Vector2 = me.pos
						me.pos = tb.pos
						tb.pos = pa
						me.vel = Vector2(0, -60)
						tb.vel = Vector2(0, -60)
						me.ground = false
						tb.ground = false
						event.emit({"k": "swap", "a": pa, "p": me.pos, "ids": [me.id, tb.id]})
				"emp":
					damage(tb, W.emp.dmg * _mult(p.owner), p.owner)
					if foe and tb.alive:
						tb.cd[0] += 2
						tb.cd[1] += 2
						event.emit({"k": "jam", "id": bot_id, "p": tb.pos})


func _thorn_burst(p: Dictionary) -> void:
	var W: Dictionary = ST.WEAPONS
	explode(p.pos, W.thorn.blast, W.thorn.dmg, W.thorn.kb, p.owner, -1, "thorn")
	var up: Vector2 = p.get("n", Vector2.UP)
	if up.y > -0.2:
		up = (up + Vector2.UP).normalized()
	for i in 3:
		var d := up.rotated((i - 1) * 0.55)
		_spawn_proj("shard", p.pos + d * 14.0, d * 640.0, p.owner)


func _mult(owner: int) -> float:
	if bots.has(owner) and bots[owner].fx.dmg > 0:
		return 1.5
	return 1.0


func explode(pos: Vector2, radius: float, dmg: float, kb: float, owner: int, exclude: int = -1, style: String = "") -> void:
	event.emit({"k": "boom", "p": pos, "r": radius, "s": style})
	for poly in breakables:
		if not poly.alive:
			continue
		var r: Rect2 = poly.rect
		var cp := Vector2(clampf(pos.x, r.position.x, r.end.x), clampf(pos.y, r.position.y, r.end.y))
		var dd := cp.distance_to(pos)
		if dd < radius:
			hit_breakable(poly, maxf(dmg, 10.0) * (0.4 + 0.6 * (1.0 - dd / radius)) * _mult(owner))
	for id in bots:
		var b: Dictionary = bots[id]
		if not b.alive or id == exclude or b.phase:
			continue
		var d: float = maxf(0.0, b.pos.distance_to(pos) - b.r * 0.6)
		if d > radius:
			continue
		var f := 0.35 + 0.65 * (1.0 - d / radius)
		var amount := dmg * f * _mult(owner)
		if id == owner:
			amount *= 0.5
		var dir: Vector2 = b.pos - pos
		dir = dir.normalized() if dir.length() > 1.0 else Vector2.UP
		dir = (dir + Vector2(0, -0.45)).normalized()
		var imp: float = kb * f / b.weight * (0.25 if b.ward else 1.0)
		if not friendly_fire and allies(owner, id):
			imp *= 0.5
		b.vel += dir * imp
		b.ground = false
		b.settle_t = 0.0
		damage(b, amount, owner)


func hit_breakable(poly: Dictionary, amount: float) -> void:
	if not poly.alive:
		return
	poly.hp -= amount
	if poly.hp > 0.0:
		event.emit({"k": "crack", "i": poly.bi, "p": poly.rect.get_center()})
		return
	poly.hp = 0.0
	poly.alive = false
	event.emit({"k": "break", "i": poly.bi, "w": poly.kind, "p": poly.rect.get_center(), "r": poly.rect.size})
	# whatever rested on it starts falling
	for id in bots:
		bots[id].settle_t = 0.0
		bots[id].ground = false
	var area: Rect2 = poly.rect.grow(6)
	area.position.y -= 30
	area.size.y += 30
	for pk in pickups.duplicate():
		if area.has_point(pk.pos) and _free_spot(pk.pos + Vector2(0, 26), 8.0):
			pickups.erase(pk)
			event.emit({"k": "fizzle", "p": pk.pos})


func damage(b: Dictionary, amount: float, src: int) -> void:
	if not b.alive or amount <= 0.0 or b.phase:
		return
	if not friendly_fire and allies(src, b.id):
		return
	if b.fx.armor > 0:
		amount *= 0.5
	if b.ward:
		amount *= 0.3
	amount = maxf(1.0, roundf(amount))
	b.hp -= amount
	if src >= 0 and src != b.id:
		b.last_hit = src
		if bots.has(src):
			bots[src].dealt += amount
	event.emit({"k": "dmg", "id": b.id, "n": int(amount), "p": b.pos})
	if b.hp <= 0.0:
		b.hp = 0.0
		kill(b, "wrecked")


func kill(b: Dictionary, cause: String) -> void:
	if not b.alive:
		return
	b.alive = false
	b.cause = cause
	_ko_order += 1
	b.place = _ko_order
	if b.last_hit >= 0 and bots.has(b.last_hit):
		bots[b.last_hit].kos += 1
	event.emit({"k": "ko", "id": b.id, "c": cause, "p": b.pos})
	if cause == "wrecked":
		var at: Vector2 = b.pos
		var who: int = b.id
		_later(0.4, func(): explode(at, 115, 20, 600, who, who, "big"))


func _collect(b: Dictionary, pk: Dictionary) -> void:
	event.emit({"k": "pickup", "id": b.id, "w": pk.kind, "p": pk.pos})
	match pk.kind:
		"repair":
			b.hp = minf(b.max_hp, b.hp + 35.0)
			event.emit({"k": "heal", "id": b.id, "n": 35, "p": b.pos})
		"recharge":
			b.cd = [0, 0]
		"overcharge":
			b.fx.dmg = 2
		"plating":
			b.fx.armor = 2
		"toxic":
			b.fx.poison = 3
		"cryo":
			b.fx.frozen = 2


func _spawn_pickup() -> void:
	var spots: Array = map.pickups.duplicate()
	spots.shuffle()
	for s in spots:
		if s.y > water_y - 20:
			continue
		var ok := true
		for pk in pickups:
			if pk.pos.distance_to(s) < 40:
				ok = false
		for id in bots:
			if bots[id].alive and bots[id].pos.distance_to(s) < 70:
				ok = false
		if not ok:
			continue
		var total := 0
		for k in ST.PICKUP_IDS:
			total += int(ST.PICKUPS[k].w)
		var roll := rng.randi() % total
		var kind := "repair"
		for k in ST.PICKUP_IDS:
			roll -= int(ST.PICKUPS[k].w)
			if roll < 0:
				kind = k
				break
		pickups.append({"id": _next_id, "kind": kind, "pos": s})
		_next_id += 1
		event.emit({"k": "spawn_pk", "p": s})
		return


# ------------------------------------------------------------------ prediction
## Flight path of a point thrown from `start`. Stops at terrain, water or a bot.
## bot_pos: id -> Vector2 of bots to test against (skip_id ignored).
func predict(start: Vector2, vel: Vector2, g: float, max_t: float, bot_pos: Dictionary = {}, skip_id: int = -1, radius: float = 6.0) -> Dictionary:
	var pts := PackedVector2Array([start])
	var p := start
	var v := vel
	var dt := 1.0 / 30.0
	var tt := 0.0
	var hit_bot := -1
	var end := "air"
	while tt < max_t:
		v.y += ST.GRAVITY * g * dt
		var np := p + v * dt
		var th := ray_terrain(p, np)
		if not th.is_empty():
			pts.append(th.p)
			p = th.p
			end = "ground"
			break
		var found := false
		for id in bot_pos:
			if id == skip_id:
				continue
			var cp := Geometry2D.get_closest_point_to_segment(bot_pos[id], p, np)
			if cp.distance_to(bot_pos[id]) < ST.BOT_R + radius:
				pts.append(cp)
				p = cp
				hit_bot = id
				found = true
				break
		if found:
			end = "bot"
			break
		p = np
		if wrap and (p.x < 0 or p.x > ST.ARENA.x):
			p.x = fposmod(p.x, ST.ARENA.x)
			pts.append(Vector2(INF, INF)) # break marker for drawing
		pts.append(p)
		if p.y > water_y:
			end = "water"
			break
		if not wrap and (p.x < -300 or p.x > ST.ARENA.x + 300):
			end = "out"
			break
		tt += dt
	return {"pts": pts, "end": p, "bot": hit_bot, "kind": end, "t": tt}


## Where a bot comes to rest after jumping with this velocity (it can slide).
func predict_jump(start: Vector2, vel: Vector2, max_t: float = 3.0) -> Dictionary:
	var pts := PackedVector2Array([start])
	var p := start
	var v := vel
	var dt := 1.0 / 30.0
	var tt := 0.0
	var end := "air"
	var rest := 0.0
	while tt < max_t:
		v.y += ST.GRAVITY * dt
		var ground := false
		for s in 2:
			p += v * dt * 0.5
			var res := _collide(p, v, ST.BOT_R, 0.22)
			p = res.pos
			v = res.vel
			if res.ground and tt > 0.05:
				ground = true
		if ground:
			v.x = move_toward(v.x, 0.0, 1100.0 * dt)
			if v.length() < 28.0:
				rest += dt
		else:
			rest = 0.0
		if wrap and (p.x < 0 or p.x > ST.ARENA.x):
			p.x = fposmod(p.x, ST.ARENA.x)
			pts.append(Vector2(INF, INF))
		pts.append(p)
		if rest > 0.1:
			end = "ground"
			break
		if p.y > water_y:
			end = "water"
			break
		if not wrap and (p.x < -110 or p.x > ST.ARENA.x + 110):
			end = "out"
			break
		tt += dt
	return {"pts": pts, "end": p, "kind": end}


# ------------------------------------------------------------------ sync
func snapshot() -> Dictionary:
	var bs := []
	for id in bots:
		var b: Dictionary = bots[id]
		var f := 0
		if b.ward: f |= 1
		if b.fx.frozen > 0: f |= 2
		if b.fx.poison > 0: f |= 4
		if b.fx.dmg > 0: f |= 8
		if b.fx.armor > 0: f |= 16
		if b.slam == 1: f |= 32
		if b.ground: f |= 64
		if b.phase: f |= 128
		bs.append([id, b.pos.x, b.pos.y, b.vel.x, b.vel.y, b.hp, 1 if b.alive else 0, f, b.cd[0], b.cd[1], b.aim.x, b.aim.y])
	var ps := []
	for p in projs:
		ps.append([PROJ_KINDS.find(p.kind), p.pos.x, p.pos.y, p.vel.x, p.vel.y, 1 if p.stuck else 0, p.id, p.owner, BEAM_FX.find(p.get("fx", ""))])
	var ws := []
	for w in wells:
		ws.append([w.pos.x, w.pos.y, w.t])
	var zs := []
	for z in zones:
		zs.append([ZONE_KINDS.find(z.kind), z.pos.x, z.pos.y, z.t, z.life, z.r])
	var ks := []
	for k in pickups:
		ks.append([k.id, ST.PICKUP_IDS.find(k.kind), k.pos.x, k.pos.y])
	var xs := []
	var built := []
	for i in range(map_breakables, breakables.size()):
		var r: Rect2 = breakables[i].rect
		built.append([breakables[i].kind, r.position.x, r.position.y, r.size.x, r.size.y])
	for poly in breakables:
		xs.append(int(ceil(poly.hp)) if poly.alive else 0)
	return {"b": bs, "p": ps, "w": ws, "z": zs, "k": ks, "wy": water_y, "t": turn, "x": xs, "xb": built}


## Clients: mirror the host's breakable state.
func apply_breakables(xs: Array, built: Array = []) -> void:
	for i in built.size():
		if map_breakables + i >= breakables.size():
			var e: Array = built[i]
			add_breakable(String(e[0]), Rect2(e[1], e[2], e[3], e[4]), 1.0)
	for i in mini(xs.size(), breakables.size()):
		breakables[i].hp = float(xs[i])
		breakables[i].alive = int(xs[i]) > 0


func bot_info() -> Array:
	var out := []
	for id in bots:
		var b: Dictionary = bots[id]
		out.append({"id": id, "slot": b.slot, "team": b.team, "kind": b.kind, "name": b.name, "max_hp": b.max_hp, "place": b.place, "cause": b.cause, "dealt": b.dealt, "kos": b.kos})
	return out
