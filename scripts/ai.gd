class_name AI
extends RefCounted
## Computer players. Runs on the host, using the real terrain to test shots.

static var rng := RandomNumberGenerator.new()


static func plan(sim: Sim, id: int) -> Dictionary:
	var me: Dictionary = sim.bots[id]
	var enemies := []
	var bot_pos := {}
	for oid in sim.bots:
		var o: Dictionary = sim.bots[oid]
		if o.alive and oid != id:
			bot_pos[oid] = o.pos
			if o.team != me.team:
				enemies.append(o)
	if enemies.is_empty():
		return {"a": ST.Act.IDLE, "v": Vector2.ZERO}
	# pick a target: mostly the closest, sometimes the weakest
	enemies.sort_custom(func(a, b): return me.pos.distance_to(a.pos) < me.pos.distance_to(b.pos))
	var target: Dictionary = enemies[0]
	if rng.randf() < 0.35:
		var weakest: Dictionary = enemies[0]
		for e in enemies:
			if e.hp < weakest.hp:
				weakest = e
		target = weakest
	var kind: String = me.kind
	var specials: Array = ST.BOTS[kind].specials
	var ready_a: bool = me.cd[0] == 0
	var ready_b: bool = me.cd[1] == 0
	var dist: float = me.pos.distance_to(target.pos)

	# 1) get out of an airstrike or off a bad spot
	var in_strike := sim.strike_x >= 0.0 and absf(me.pos.x - sim.strike_x) < 170.0
	if in_strike or rng.randf() < 0.04:
		if kind == "wisp" and ready_a:
			var spot := _safe_spot(sim, me, 430.0)
			if spot != Vector2.INF:
				return {"a": ST.Act.SPEC_A, "v": ((spot - me.pos) / 430.0).limit_length(1.0)}
		if kind == "thistle" and ready_b and in_strike and rng.randf() < 0.5:
			return {"a": ST.Act.SPEC_B, "v": Vector2.ZERO}
		if kind == "phantom" and ready_a and in_strike:
			return {"a": ST.Act.SPEC_A, "v": Vector2.ZERO}
		if kind == "cyclone" and ready_b and in_strike:
			for e in enemies:
				if absf(e.pos.x - sim.strike_x) > 200.0 and me.pos.distance_to(e.pos) < 1000 and sim.ray_terrain(me.pos, e.pos).is_empty() and not _ally_in_line(sim, me, e.pos):
					return {"a": ST.Act.SPEC_B, "v": (e.pos - me.pos).normalized()}
		var j := _best_jump(sim, me, Vector2.INF)
		if not j.is_empty():
			return {"a": ST.Act.JUMP, "v": j.v}

	# 2) grab a good pickup close by
	if rng.randf() < 0.3:
		for pk in sim.pickups:
			if ST.PICKUPS[pk.kind].good and me.pos.distance_to(pk.pos) < 380:
				var j2 := _best_jump(sim, me, pk.pos)
				if not j2.is_empty() and j2.end.distance_to(pk.pos) < 45:
					return {"a": ST.Act.JUMP, "v": j2.v}

	# 3) specials
	if rng.randf() < 0.55:
		for slot in [0, 1]:
			if not (ready_a if slot == 0 else ready_b):
				continue
			var w: String = specials[slot]
			var act := ST.Act.SPEC_A if slot == 0 else ST.Act.SPEC_B
			match w:
				"quake":
					if dist < 200:
						var dirq: Vector2 = (target.pos - me.pos).normalized()
						return {"a": act, "v": Vector2(dirq.x * 0.35, -0.6)}
				"scatter":
					if dist < 360 and not _ally_in_line(sim, me, target.pos):
						return {"a": act, "v": ((target.pos - me.pos).normalized() + Vector2(0, -0.12)).normalized() * 0.9}
				"lance":
					if sim.ray_terrain(me.pos, target.pos).is_empty() and dist < 1300 and not _ally_in_line(sim, me, target.pos):
						return {"a": act, "v": _jitter((target.pos - me.pos).normalized(), 0.02)}
				"tether":
					if sim.ray_terrain(me.pos, target.pos).is_empty() and dist < 650 and rng.randf() < 0.6 and not _ally_in_line(sim, me, target.pos):
						return {"a": act, "v": _jitter((target.pos - me.pos).normalized(), 0.02)}
				"ward":
					if (me.hp < me.max_hp * 0.45 or enemies.size() >= 2) and rng.randf() < 0.35:
						return {"a": act, "v": Vector2.ZERO}
				"thorn":
					var s := _solve_arc(sim, me, target.pos, 980.0, bot_pos, target.id)
					if s.score > -60:
						return {"a": act, "v": _jitter(s.v, 0.05)}
				"well":
					if enemies.size() >= 2 or dist < 500:
						var s2 := _solve_arc(sim, me, target.pos + Vector2(0, -30), 920.0, bot_pos, target.id)
						if s2.score > -90:
							return {"a": act, "v": _jitter(s2.v, 0.04)}
				"blink":
					pass
				"napalm", "goo", "drill", "cluster", "ricochet", "barrage", "homing":
					var spd: float = ST.WEAPONS[w].speed
					var s3 := _solve_arc(sim, me, target.pos, spd, bot_pos, target.id)
					var need := -70.0 if w != "homing" else -220.0
					if s3.score > need:
						return {"a": act, "v": _jitter(s3.v, 0.04)}
				"afterburn":
					if dist < 220 and rng.randf() < 0.5:
						var j3 := _best_jump(sim, me, Vector2.INF)
						if not j3.is_empty() and j3.end.distance_to(target.pos) > 250:
							return {"a": act, "v": j3.v * 0.72}
				"bunker":
					if me.hp < me.max_hp * 0.6 and dist > 260 and rng.randf() < 0.4:
						var toward: Vector2 = (target.pos - me.pos).normalized()
						return {"a": act, "v": Vector2(signf(toward.x) * 0.3, -0.05)}
				"mend":
					if me.hp < me.max_hp * 0.6 or me.fx.poison > 0:
						return {"a": act, "v": Vector2.ZERO}
				"phase":
					if me.hp < me.max_hp * 0.5 and rng.randf() < 0.45:
						return {"a": act, "v": Vector2.ZERO}
				"disc", "twister":
					if dist < float(ST.WEAPONS[w].len) * 0.9 and not _ally_in_line(sim, me, target.pos) and absf(target.pos.y - me.pos.y) < 220:
						return {"a": act, "v": _jitter((target.pos - me.pos).normalized(), 0.03)}
				"freeze", "leech", "emp":
					if sim.ray_terrain(me.pos, target.pos).is_empty() and dist < float(ST.WEAPONS[w].len) * 0.9 and not _ally_in_line(sim, me, target.pos):
						if w != "leech" or me.hp < me.max_hp * 0.85:
							return {"a": act, "v": _jitter((target.pos - me.pos).normalized(), 0.02)}
				"swap":
					pass
				"meteor", "abduct":
					var rg: float = ST.WEAPONS[w].range
					if dist < rg and absf(target.pos.x - me.pos.x) > 120.0:
						return {"a": act, "v": ((target.pos - me.pos) / rg).limit_length(1.0)}
				"nova":
					if dist < 150:
						return {"a": act, "v": Vector2.ZERO}

	# 4) the trusty rocket
	var best := _solve_arc(sim, me, target.pos, ST.ROCKET_SPEED, bot_pos, target.id)
	if best.score < -250 and enemies.size() > 1:
		best = _solve_arc(sim, me, enemies[1].pos, ST.ROCKET_SPEED, bot_pos, enemies[1].id)
	return {"a": ST.Act.ROCKET, "v": _jitter(best.v, 0.06)}


static func _ally_in_line(sim: Sim, me: Dictionary, to: Vector2) -> bool:
	for oid in sim.bots:
		var o: Dictionary = sim.bots[oid]
		if o.alive and sim.allies(me.id, oid):
			var cp := Geometry2D.get_closest_point_to_segment(o.pos, me.pos, to)
			if cp.distance_to(o.pos) < 50.0:
				return true
	return false


static func _jitter(v: Vector2, amt: float) -> Vector2:
	return v.rotated(rng.randf_range(-amt, amt)) * (1.0 + rng.randf_range(-amt, amt))


## Search angle x power for a lobbed shot that lands on (or near) `goal`.
static func _solve_arc(sim: Sim, me: Dictionary, goal: Vector2, speed: float, bot_pos: Dictionary, goal_id: int) -> Dictionary:
	var best := {"score": -INF, "v": Vector2(1, -1).normalized() * 0.7}
	var side := signf(goal.x - me.pos.x)
	if side == 0.0:
		side = 1.0
	var angles := []
	for i in 14:
		angles.append(deg_to_rad(-8.0 - i * 6.0))
	for i in 4:
		angles.append(deg_to_rad(4.0 + i * 8.0))
	var powers := [0.4, 0.55, 0.7, 0.85, 1.0]
	for a in angles:
		var dir := Vector2(cos(a) * side, sin(a))
		for pw in powers:
			var sc := _score_shot(sim, me, dir * pw, speed, goal, bot_pos, goal_id)
			if sc > best.score:
				best = {"score": sc, "v": dir * pw}
	# refine around the best
	var base: Vector2 = best.v
	for da in [-0.05, -0.025, 0.025, 0.05]:
		for dp in [-0.06, 0.0, 0.06]:
			var v := base.rotated(da)
			v = v.normalized() * clampf(v.length() + dp, 0.15, 1.0)
			var sc2 := _score_shot(sim, me, v, speed, goal, bot_pos, goal_id)
			if sc2 > best.score:
				best = {"score": sc2, "v": v}
	return best


static func _score_shot(sim: Sim, me: Dictionary, v: Vector2, speed: float, goal: Vector2, bot_pos: Dictionary, goal_id: int) -> float:
	var dir := v.normalized()
	var start: Vector2 = me.pos + dir * (me.r + 8)
	var res := sim.predict(start, dir * v.length() * speed, 1.0, 3.0, bot_pos, me.id)
	var end: Vector2 = res.end
	var sc := -end.distance_to(goal)
	if res.bot == goal_id:
		sc = 0.0
	elif res.bot >= 0 and sim.allies(me.id, res.bot):
		sc = -600.0 # never shoot a teammate
	elif res.bot >= 0:
		sc = -30.0 # some other enemy: still good
	if res.kind == "water" or res.kind == "out":
		sc -= 150.0
	if end.distance_to(me.pos) < 90.0:
		sc -= 400.0
	for oid in bot_pos:
		if sim.allies(me.id, oid) and end.distance_to(bot_pos[oid]) < 90.0:
			sc -= 350.0
	return sc


static func _best_jump(sim: Sim, me: Dictionary, goal: Vector2) -> Dictionary:
	var best := {}
	var best_sc := -INF
	for i in 9:
		var a := deg_to_rad(-160.0 + i * 17.5)
		for pw in [0.35, 0.55, 0.75, 0.95]:
			var vel: Vector2 = Vector2(cos(a), sin(a)) * pw * ST.JUMP_SPEED * me.jumpm
			var res := sim.predict_jump(me.pos, vel, 2.5)
			if res.kind != "ground":
				continue
			var end: Vector2 = res.end
			var sc := rng.randf() * 30.0
			if sim.strike_x >= 0.0:
				sc += minf(absf(end.x - sim.strike_x), 300.0)
			if goal != Vector2.INF:
				sc -= end.distance_to(goal) * 2.0
			if not sim.wrap:
				sc -= maxf(0.0, 200.0 - minf(end.x, ST.ARENA.x - end.x)) * 1.5
			sc -= maxf(0.0, end.y - (sim.water_y - 150.0)) * 2.0
			for pk in sim.pickups:
				if not ST.PICKUPS[pk.kind].good and end.distance_to(pk.pos) < 50:
					sc -= 300.0
			if sc > best_sc:
				best_sc = sc
				best = {"v": Vector2(cos(a), sin(a)) * pw, "end": end}
	return best


static func _safe_spot(sim: Sim, me: Dictionary, reach: float) -> Vector2:
	var spots: Array = sim.map.spawns + sim.map.pickups
	spots.shuffle()
	for s in spots:
		var p: Vector2 = s + Vector2(0, -26)
		if me.pos.distance_to(p) > reach or me.pos.distance_to(p) < 80:
			continue
		if sim.strike_x >= 0.0 and absf(p.x - sim.strike_x) < 170:
			continue
		if p.y > sim.water_y - 40:
			continue
		return p
	return Vector2.INF
