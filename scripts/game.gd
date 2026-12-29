class_name Battle
extends Node2D
## One battle. The host runs the Sim and streams snapshots and events; every
## peer draws the same arena from them. Turns are simultaneous: everyone plans
## in secret, then all actions play out at once.

enum Phase { INTRO, PLAN, RESOLVE, OVER }

const AIM_PIX := 170.0 # screen pixels of drag for a full-power aim
const VIEW := Rect2(-40, 0, 1680, 885)

var sim: Sim
var map_idx := 0
var map: Dictionary
var deco: Array
var phase := Phase.INTRO
var turn := 0
var plan_left := 0.0
var plan_total := 15.0
var strike_x := -1.0
var water_y := 790.0
var time := 0.0
var winner := -2
var results: Array = []

# view state from snapshots: id -> {pos, tpos, vel, hp, alive, f, cd, aim}
var vb := {}
var vp: Array = []
var vw: Array = []
var vz: Array = [] # fire / goo / tractor zones
var marks: Array = [] # meteor target markers {pos, t}
var vk: Array = []
var info := {} # id -> {slot, kind, name, max_hp}
var vis := {} # id -> {flash, squash, label, label_t, prev_ground}
var ready_ids := {}
var snap_age := 0.0

# host only
var plans := {}
var ai_ids := []
var ai_queue := []
var ai_ready_at := {}
var settle_hold := 0.0
var clients_ready := {}
var wait_clients := 0.0
var ev_queue: Array = []
var snap_tick := 0
var next_turn_at := -1.0
var started := false

# local player
var my_id := 1
var sel_act := ST.Act.ROCKET
var aim := Vector2(0.7, -0.55)
var locked := false
var dragging := false
var drag_start := Vector2.ZERO
var drag_moved := false
var autoplay := false
var team_game := false # some team has 2+ bots

var cam: Camera2D
var fx: Fx
var hud: Hud
var l_back: Node2D
var l_terrain: Node2D
var l_pickups: Node2D
var l_bots: Node2D
var l_proj: Node2D
var l_front: Node2D
var l_over: Node2D


func _ready() -> void:
	randomize()
	map_idx = Net.level
	map = ST.get_map(map_idx)
	sim = Sim.new(map_idx)
	sim.rng.seed = Net.match_seed if Net.match_seed != 0 else randi()
	deco = ArenaArt.build_deco(map)
	water_y = map.water
	my_id = multiplayer.get_unique_id()
	autoplay = Net.autoplay
	_build_nodes()
	# everyone builds the same bots from the synced lobby
	var ids: Array = Net.players.keys()
	# teammates next to each other, so they spawn on the same side
	ids.sort_custom(func(a, b):
		var ta := int(Net.players[a].get("team", Net.players[a].slot))
		var tb := int(Net.players[b].get("team", Net.players[b].slot))
		return ta < tb if ta != tb else Net.players[a].slot < Net.players[b].slot)
	var spawns: Array = map.spawns.duplicate()
	var order := [0, 1, 2, 3]
	if ids.size() == 4 or (ids.size() == 3 and Net.players[ids[0]].get("team", -1) == Net.players[ids[1]].get("team", -2)):
		order = [0, 2, 1, 3]
	sim.friendly_fire = Net.friendly_fire
	team_game = not Net.is_ffa()
	for i in ids.size():
		var id: int = ids[i]
		var p: Dictionary = Net.players[id]
		var team := int(p.get("team", p.slot))
		sim.add_bot(id, int(p.slot), String(p.bot), String(p.name), spawns[order[i]] + Vector2(0, -2), team)
		info[id] = {"slot": int(p.slot), "team": team, "kind": String(p.bot), "name": String(p.name), "max_hp": float(ST.BOTS[p.bot].hp)}
		vis[id] = {"flash": 0.0, "squash": 0.0, "label": "", "label_t": 0.0, "prev_ground": true}
		if p.ai:
			ai_ids.append(id)
	if multiplayer.is_server():
		sim.event.connect(func(e): ev_queue.append(e))
		# settle everyone onto the ground before the first turn
		for i in 30:
			sim.step()
		sim.t = 0.0
		ev_queue.clear()
		for id in Net.players:
			if id != 1 and not Net.players[id].ai:
				clients_ready[id] = false
		wait_clients = 8.0
	_apply_snap(sim.snapshot(), true)
	hud = Hud.new()
	hud.game = self
	add_child(hud)
	hud.banner(map.name, map.blurb, 2.6)
	Sfx.play("turn", 0.0)
	if not multiplayer.is_server():
		_client_ready.rpc_id(1)
	if autoplay:
		sel_act = ST.Act.ROCKET
	if "--inputtest" in OS.get_cmdline_user_args():
		_input_test.call_deferred()


## Testing: drag from the ROCKET button like a thumb would, release to fire.
func _input_test() -> void:
	await get_tree().create_timer(3.6).timeout
	var b: Control = hud.btns[ST.Act.ROCKET]
	var c := b.get_global_rect().get_center()
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = c
	Input.parse_input_event(press)
	for i in 12:
		await get_tree().process_frame
		var m := InputEventMouseMotion.new()
		m.position = c + Vector2(-8, -9) * (i + 1)
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(m)
	await get_tree().create_timer(0.8).timeout
	var rel := InputEventMouseButton.new()
	rel.button_index = MOUSE_BUTTON_LEFT
	rel.pressed = false
	rel.position = c + Vector2(-96, -108)
	Input.parse_input_event(rel)
	print("inputtest: sel=%d aim=%s locked=%s" % [sel_act, aim, locked])


func _build_nodes() -> void:
	cam = Camera2D.new()
	cam.position = VIEW.get_center()
	add_child(cam)
	cam.make_current()
	l_back = _layer(-20, _draw_back)
	l_terrain = _layer(-5, _draw_terrain)
	l_pickups = _layer(0, _draw_pickups)
	l_bots = _layer(2, _draw_bots)
	l_proj = _layer(3, _draw_proj)
	fx = Fx.new()
	fx.z_index = 4
	add_child(fx)
	l_front = _layer(6, _draw_front)
	l_over = _layer(8, _draw_over)


func _layer(z: int, f: Callable) -> Node2D:
	var n := Node2D.new()
	n.z_index = z
	n.draw.connect(f.bind(n))
	add_child(n)
	return n


# ------------------------------------------------------------------ frame
func _process(delta: float) -> void:
	time += delta
	snap_age += delta
	var vs := get_viewport_rect().size
	var z := minf(vs.x / VIEW.size.x, vs.y / VIEW.size.y)
	cam.zoom = Vector2(z, z)
	cam.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * fx.shake
	if phase == Phase.PLAN:
		plan_left = maxf(0.0, plan_left - delta)
		if plan_left > 0.0 and plan_left < 3.5 and int(plan_left + delta) != int(plan_left):
			Sfx.play("tick", 0.0)
	# smooth bots toward their latest network position
	for id in vb:
		var b: Dictionary = vb[id]
		var target: Vector2 = b.tpos + b.vel * minf(snap_age, 0.1)
		if b.pos.distance_to(target) > 300.0:
			b.pos = target
		else:
			b.pos = b.pos.lerp(target, 1.0 - exp(-delta * 22.0))
		var v: Dictionary = vis[id]
		v.flash = maxf(0.0, v.flash - delta * 4.0)
		v.squash = maxf(0.0, v.squash - delta * 4.0)
		v.label_t = maxf(0.0, v.label_t - delta)
	# projectile trails
	for p in vp:
		var pos: Vector2 = p.pos + p.vel * minf(snap_age, 0.1)
		match p.kind:
			"rocket":
				fx.trail(pos - p.vel.normalized() * 12, Color(0.95, 0.9, 1.0, 0.55), 5.0)
			"bomb":
				fx.trail(pos - p.vel.normalized() * 14, Color(0.3, 0.25, 0.35, 0.5), 6.0)
			"lance":
				fx.trail(pos, Color(0.5, 1.0, 1.0, 0.8), 4.0)
			"orb":
				fx.trail(pos, Color(0.85, 0.5, 1.0, 0.6), 5.0)
			"seed":
				if not p.stuck:
					fx.trail(pos, Color(1.0, 0.6, 0.85, 0.5), 3.0)
			"napalm":
				fx.trail(pos - p.vel.normalized() * 8, Color(1.0, 0.55, 0.15, 0.7), 6.0)
			"homing", "mini":
				fx.trail(pos - p.vel.normalized() * 10, Color(0.95, 0.95, 0.85, 0.5), 4.0)
			"drill", "cluster":
				fx.trail(pos - p.vel.normalized() * 10, Color(0.8, 0.7, 0.6, 0.45), 4.0)
			"prism":
				fx.trail(pos, Color(0.7, 0.9, 1.0, 0.6), 4.0)
			"goo":
				fx.trail(pos, Color(0.55, 0.95, 0.3, 0.6), 5.0)
			"meteor":
				fx.trail(pos - p.vel.normalized() * 14, Color(1.0, 0.5, 0.2, 0.8), 10.0)
			"disc":
				fx.trail(pos, Color(0.5, 1.0, 0.85, 0.5), 3.0)
			"beam":
				fx.trail(pos, _beam_col(p.fx), 5.0)
	for zn in vz:
		match zn.kind:
			"fire":
				if randf() < 0.7:
					fx._part(zn.pos + Vector2(randf_range(-zn.r, zn.r) * 0.8, 0), Vector2(randf_range(-20, 20), randf_range(-160, -60)), 0.5, randf_range(3, 7), Color(1.0, randf_range(0.35, 0.75), 0.15, 0.9), "dot", 0.0, 1.0)
			"goo":
				if randf() < 0.3:
					fx._part(zn.pos + Vector2(randf_range(-zn.r, zn.r) * 0.7, 0), Vector2(0, randf_range(-60, -20)), 0.6, randf_range(3, 5), Color(0.6, 0.95, 0.3, 0.8), "dot", 0.0, 0.0)
			"tractor":
				if randf() < 0.8:
					fx._part(Vector2(zn.pos.x + randf_range(-zn.r, zn.r) * 0.8, randf_range(80, water_y)), Vector2(0, -320), 0.5, 3.0, Color(0.7, 1.0, 0.8, 0.8), "dot", 0.0, 0.0)
	for m in marks.duplicate():
		m.t += delta
		if m.t > 1.6:
			marks.erase(m)
	for w in vw:
		if randf() < 0.6:
			var a := randf() * TAU
			fx._part(w.pos + Vector2(cos(a), sin(a)) * 120.0, -Vector2(cos(a), sin(a)) * 260.0, 0.45, 3.0, Color(0.8, 0.6, 1.0, 0.8), "dot", 0.0, 1.0)
	_local_autoplay()
	for n in [l_back, l_pickups, l_bots, l_proj, l_front, l_over]:
		n.queue_redraw()
	if time < 0.1:
		l_terrain.queue_redraw()
	elif int(time * 10.0) != int((time - delta) * 10.0):
		l_terrain.queue_redraw() # swaying decorations, 10 fps is plenty


func _physics_process(_delta: float) -> void:
	if not multiplayer.is_server():
		return
	match phase:
		Phase.INTRO:
			wait_clients -= _delta
			var all_in := true
			for id in clients_ready:
				if not clients_ready[id] and Net.players.has(id):
					all_in = false
			if not started and ((all_in and time > 2.4) or wait_clients <= 0.0):
				started = true
				_host_begin_turn()
		Phase.PLAN:
			_host_plan_tick(_delta)
		Phase.RESOLVE:
			sim.step()
			if sim.is_settled():
				settle_hold += _delta
			else:
				settle_hold = 0.0
			if settle_hold > 0.15:
				_host_end_resolve()
			_host_flush(true)
		Phase.OVER:
			pass
	if next_turn_at >= 0.0 and time >= next_turn_at:
		next_turn_at = -1.0
		_host_begin_turn()


func _host_flush(stream: bool) -> void:
	if not ev_queue.is_empty():
		_events.rpc(ev_queue)
		ev_queue = []
	if stream:
		var s := sim.snapshot()
		_apply_snap(s, false)
		snap_tick += 1
		if snap_tick % 2 == 0:
			_snap.rpc(s)


# ------------------------------------------------------------------ host turn flow
func _host_begin_turn() -> void:
	sim.begin_turn()
	plans.clear()
	ready_ids.clear()
	ai_queue.clear()
	ai_ready_at.clear()
	for id in sim.alive_ids():
		plans[id] = {"a": ST.Act.IDLE, "v": Vector2.ZERO}
		if id in ai_ids:
			ai_queue.append(id)
		if sim.bots[id].fx.frozen > 0:
			ready_ids[id] = true
	_turn_begin.rpc(sim.turn, float(Net.plan_time), sim.strike_x, sim.snapshot())
	_ready_list.rpc(ready_ids.keys())


func _host_plan_tick(delta: float) -> void:
	# one computer player thinks per frame, so phones don't hitch
	if not ai_queue.is_empty():
		var id: int = ai_queue.pop_front()
		if sim.bots.has(id) and sim.bots[id].alive:
			var p := AI.plan(sim, id)
			plans[id] = p
			ai_ready_at[id] = time + randf_range(0.8, minf(4.0, plan_total * 0.4))
	for id in ai_ready_at.keys():
		if time >= ai_ready_at[id]:
			ai_ready_at.erase(id)
			if not ready_ids.has(id):
				ready_ids[id] = true
				_ready_list.rpc(ready_ids.keys())
	var everyone := true
	for id in sim.alive_ids():
		if not ready_ids.has(id) and not (id in ai_ids and ai_queue.is_empty() and not ai_ready_at.has(id)):
			everyone = false
	var humans_done := true
	for id in sim.alive_ids():
		if not (id in ai_ids) and not ready_ids.has(id):
			humans_done = false
	if humans_done and ai_queue.is_empty():
		# all humans locked in: don't make them wait for the bots' "thinking"
		everyone = true
	if plan_left <= 0.0 or (everyone and plan_total - plan_left > 0.6):
		_host_begin_resolve()


func _host_begin_resolve() -> void:
	# anyone still undecided acts on whatever they last aimed
	while not ai_queue.is_empty():
		var id: int = ai_queue.pop_front()
		plans[id] = AI.plan(sim, id)
	_resolve_begin.rpc()
	sim.begin_resolve(plans)
	settle_hold = 0.0
	_host_flush(true)


func _host_end_resolve() -> void:
	sim.end_resolve()
	var teams := sim.alive_teams()
	_host_flush(true)
	if teams.size() <= 1:
		var w: int = teams[0] if teams.size() == 1 else -1
		_match_over.rpc(w, sim.bot_info())
		return
	phase = Phase.INTRO # host holds here between turns
	next_turn_at = time + 0.7


# ------------------------------------------------------------------ players coming and going
func on_player_left(id: int) -> void:
	if not multiplayer.is_server() or not sim.bots.has(id):
		return
	# the computer takes over a dropped player's bot
	if not id in ai_ids:
		ai_ids.append(id)
		ev_queue.append({"k": "left", "id": id, "p": sim.bots[id].pos})
		if phase == Phase.PLAN and sim.bots[id].alive:
			ai_queue.append(id)
	clients_ready.erase(id)


func on_opponent_left() -> void:
	if hud:
		hud.show_disconnected(Net.last_end_reason)


# ------------------------------------------------------------------ rpcs
@rpc("any_peer", "reliable")
func _client_ready() -> void:
	if multiplayer.is_server():
		clients_ready[multiplayer.get_remote_sender_id()] = true


@rpc("any_peer", "reliable")
func _submit_plan(a: int, v: Vector2, is_locked: bool) -> void:
	if multiplayer.is_server():
		_plan_in(multiplayer.get_remote_sender_id(), a, v, is_locked)


func _plan_in(id: int, a: int, v: Vector2, is_locked: bool) -> void:
	if phase != Phase.PLAN or not sim.bots.has(id) or not sim.bots[id].alive or id in ai_ids:
		return
	if a < ST.Act.IDLE or a > ST.Act.SPEC_B:
		return
	plans[id] = {"a": a, "v": v.limit_length(1.0)}
	var was: bool = ready_ids.has(id)
	if is_locked:
		ready_ids[id] = true
	else:
		ready_ids.erase(id)
	if was != is_locked:
		_ready_list.rpc(ready_ids.keys())


@rpc("authority", "call_local", "reliable")
func _turn_begin(n: int, secs: float, sx: float, state: Dictionary) -> void:
	turn = n
	phase = Phase.PLAN
	plan_total = secs
	plan_left = secs
	strike_x = sx
	ready_ids.clear()
	locked = false
	_apply_snap(state, true)
	if vb.has(my_id) and vb[my_id].alive:
		var b: Dictionary = vb[my_id]
		aim = b.aim if b.aim.length() > 0.1 else aim
		if not _act_ready(sel_act):
			sel_act = ST.Act.ROCKET
		if b.f & 2:
			locked = true
	Sfx.play("turn", 0.0)
	if strike_x >= 0.0:
		Sfx.play("siren", 0.0)
		hud.banner("AIRSTRIKE INCOMING", "Get out of the red zone!", 1.8, Color("ff5d5d"))
	elif turn > ST.SUDDEN_DEATH_TURN:
		hud.banner("TURN %d" % turn, "The tide is rising!", 1.2, Color("52c8ff"))
	else:
		hud.banner("TURN %d" % turn, "Plan your move", 1.0)


@rpc("authority", "call_local", "reliable")
func _ready_list(ids: Array) -> void:
	ready_ids.clear()
	for id in ids:
		ready_ids[id] = true


@rpc("authority", "call_local", "reliable")
func _resolve_begin() -> void:
	phase = Phase.RESOLVE
	dragging = false
	hud.banner("ACTION!", "", 0.7, Color("ffcf6e"))
	Sfx.play("go", 0.0)


@rpc("authority", "call_remote", "unreliable_ordered")
func _snap(s: Dictionary) -> void:
	_apply_snap(s, false)


@rpc("authority", "call_local", "reliable")
func _events(list: Array) -> void:
	for e in list:
		_on_event(e)


@rpc("authority", "call_local", "reliable")
func _match_over(w: int, stats: Array) -> void:
	# w is the winning team (-1: nobody left)
	phase = Phase.OVER
	winner = w
	results = stats
	Net.in_game = false
	Sfx.play("win" if info.has(my_id) and info[my_id].team == w else "ko", 0.0)
	hud.show_results(w, stats)


func _apply_snap(s: Dictionary, hard: bool) -> void:
	snap_age = 0.0
	for e in s.b:
		var id: int = int(e[0])
		if not vb.has(id):
			vb[id] = {"pos": Vector2(e[1], e[2]), "tpos": Vector2(e[1], e[2]), "vel": Vector2.ZERO, "hp": 0.0, "alive": true, "f": 0, "cd": [0, 0], "aim": Vector2.RIGHT}
		var b: Dictionary = vb[id]
		b.tpos = Vector2(e[1], e[2])
		b.vel = Vector2(e[3], e[4])
		if hard:
			b.pos = b.tpos
		b.hp = float(e[5])
		b.alive = int(e[6]) == 1
		var g_now := (int(e[7]) & 64) != 0
		if vis.has(id) and g_now and not vis[id].prev_ground and phase == Phase.RESOLVE:
			vis[id].squash = 1.0
		if vis.has(id):
			vis[id].prev_ground = g_now
		b.f = int(e[7])
		b.cd = [int(e[8]), int(e[9])]
		if id != my_id or phase != Phase.PLAN:
			b.aim = Vector2(e[10], e[11])
	vp.clear()
	for e in s.p:
		vp.append({"kind": Sim.PROJ_KINDS[int(e[0])], "pos": Vector2(e[1], e[2]), "vel": Vector2(e[3], e[4]), "stuck": int(e[5]) == 1, "id": int(e[6]), "owner": int(e[7]), "fx": Sim.BEAM_FX[int(e[8])] if e.size() > 8 and int(e[8]) >= 0 else ""})
	vw.clear()
	for e in s.w:
		vw.append({"pos": Vector2(e[0], e[1]), "t": float(e[2])})
	vz.clear()
	for e in s.get("z", []):
		vz.append({"kind": Sim.ZONE_KINDS[int(e[0])], "pos": Vector2(e[1], e[2]), "t": float(e[3]), "life": float(e[4]), "r": float(e[5])})
	vk.clear()
	for e in s.k:
		vk.append({"id": int(e[0]), "kind": ST.PICKUP_IDS[int(e[1])], "pos": Vector2(e[2], e[3])})
	water_y = float(s.wy)
	if not multiplayer.is_server() and s.has("x"):
		sim.apply_breakables(s.x, s.get("xb", []))
	if not multiplayer.is_server():
		sim.water_y = water_y


# ------------------------------------------------------------------ events -> fx
func _on_event(e: Dictionary) -> void:
	var p: Vector2 = e.get("p", Vector2.ZERO)
	match e.k:
		"boom":
			fx.boom(p, float(e.r), String(e.get("s", "")))
			var r := float(e.r)
			Sfx.play("boom_big" if r > 100 else ("boom_small" if r < 50 else "boom"))
		"splash":
			fx.splash(p, bool(e.get("big", false)), map.theme.foam)
			Sfx.play("splash", 0.1, 0.0 if e.get("big", false) else -8.0)
		"dmg":
			fx.float_text(p + Vector2(randf_range(-10, 10), -40), "-%d" % int(e.n), Color("ff5d5d"), 30)
			if vis.has(e.id):
				vis[e.id].flash = 1.0
			Sfx.play("dmg")
		"heal":
			fx.float_text(p + Vector2(0, -50), "+%d" % int(e.n), Color("5be38a"), 30)
			Sfx.play("heal")
		"ko":
			var nm: String = info[e.id].name if info.has(e.id) else "?"
			var cause: String = e.c
			if vis.has(e.id):
				vis[e.id]["cause"] = cause
			var line: String = {"wrecked": "%s WAS WRECKED!", "sank": "%s SANK!", "ringout": "%s FLEW OUT!", "left": "%s LEFT"}.get(cause, "%s IS OUT!") % nm
			hud.banner(line, "", 1.6, ST.slot_color(info[e.id].team) if info.has(e.id) else Color.WHITE)
			Sfx.play("ko", 0.0)
			if cause == "wrecked":
				fx.sparkle(p, Color("ffcf6e"), 20, 380)
		"act":
			var w: String = e.w
			if vis.has(e.id) and w != "jump" and w != "rocket":
				vis[e.id].label = ST.WEAPONS[w].name
				vis[e.id].label_t = 1.4
			match w:
				"jump":
					Sfx.play("hop")
					fx.smoke_puff(p + Vector2(0, 20), 4)
				"quake":
					Sfx.play("hop", 0.0, 0.0)
					fx.smoke_puff(p + Vector2(0, 20), 6)
				"rocket", "seed", "thorn", "well", "scatter", "napalm", "drill", "cluster", "homing", "barrage", "ricochet", "goo":
					Sfx.play("launch")
				"afterburn":
					Sfx.play("boom_small")
					fx.smoke_puff(p + Vector2(0, 20), 8, Color(1.0, 0.6, 0.3, 0.6))
				"freeze", "leech", "swap", "emp", "disc":
					Sfx.play("zap")
				"twister":
					Sfx.play("well", 0.1)
				"phase":
					Sfx.play("blink", 0.1)
					fx.ring(p, 20, 70, 0.5, Color(0.5, 1.0, 0.85, 0.9), 4.0)
				"mend":
					Sfx.play("heal")
					fx.sparkle(p, Color("5be38a"), 14, 160)
				"nova":
					Sfx.play("zap", 0.0)
					fx.ring(p, 10, 150, 0.4, Color(1.0, 0.8, 0.4, 0.9), 6.0)
				"meteor", "abduct", "bunker":
					Sfx.play("click")
				"lance":
					Sfx.play("zap")
				"tether":
					Sfx.play("hook")
				"ward":
					Sfx.play("ward")
					fx.ring(p, 20, 60, 0.5, Color(1.0, 0.6, 0.9, 0.9), 4.0)
		"blink":
			fx.sparkle(e.a, Color("9ff0ff"), 16, 220)
			fx.sparkle(p, Color("9ff0ff"), 16, 220)
			fx.line(e.a, p, 0.3, Color(0.6, 1.0, 1.0, 0.8), 3.0)
			fx.ring(p, 10, 70, 0.4, Color("9ff0ff"))
			Sfx.play("blink")
			if vb.has(e.id):
				vb[e.id].pos = p
				vb[e.id].tpos = p
		"warp":
			fx.ring(e.a, 10, 80, 0.5, Color("7ff6ee"))
			fx.ring(p, 10, 80, 0.5, Color("7ff6ee"))
			Sfx.play("blink", 0.1, -6.0)
		"tether":
			fx.line(e.a, p, 0.35, Color("ff5d5d"), 4.0)
			fx.sparkle(p, Color("ffd0d0"), 8, 160)
		"well":
			fx.ring(p, 120, 10, 0.6, Color(0.8, 0.5, 1.0, 0.8), 5.0)
			Sfx.play("well", 0.0)
		"zap":
			fx.sparkle(p, Color("9ff0ff"), 10, 300)
			fx.flash(p, 30, Color(0.7, 1, 1, 0.8))
		"stick":
			fx.smoke_puff(p, 3, Color(1.0, 0.7, 0.9, 0.6))
			Sfx.play("thud")
		"fizzle":
			fx.smoke_puff(p, 3)
		"pickup":
			var d: Dictionary = ST.PICKUPS[e.w]
			fx.sparkle(p, d.color, 18, 280)
			fx.float_text(p + Vector2(0, -36), d.name, d.color, 24, 1.4)
			if d.good:
				Sfx.play("pickup", 0.0)
			elif e.w == "cryo":
				Sfx.play("freeze", 0.0)
			else:
				Sfx.play("bad", 0.0)
		"crack":
			var bp: Dictionary = sim.breakables[int(e.i)] if int(e.i) < sim.breakables.size() else {}
			if not bp.is_empty():
				fx.chips(p, ArenaArt.material_color(bp.kind, map.theme), 4)
		"break":
			var mat := ArenaArt.material_color(String(e.w), map.theme)
			fx.shatter(p, e.r, mat, String(e.w) == "glass")
			Sfx.play("shatter" if String(e.w) == "glass" else "crash", 0.12)
			if int(e.i) < sim.breakables.size():
				sim.breakables[int(e.i)].alive = false
		"spawn_pk":
			fx.sparkle(p, Color.WHITE, 10, 160)
			fx.ring(p, 4, 40, 0.4, Color(1, 1, 1, 0.8), 3.0)
		"poison":
			fx.sparkle(p, Color("a6e22e"), 8, 120)
		"frozen":
			fx.float_text(p + Vector2(0, -50), "FROZEN!", Color("9ef0ff"), 26)
			Sfx.play("freeze", 0.1, -4.0)
		"land":
			fx.smoke_puff(p + Vector2(0, 22), 4, Color(1, 1, 1, 0.45))
			Sfx.play("land")
			if vis.has(e.id):
				vis[e.id].squash = 1.0
		"bump":
			Sfx.play("bump")
			fx.sparkle(p, Color.WHITE, 5, 160)
		"ward_hit":
			fx.ring(p, 10, 40, 0.3, Color(1.0, 0.7, 0.95, 0.9), 4.0)
		"mark":
			marks.append({"pos": p, "t": 0.0})
			Sfx.play("siren", 0.1, -8.0)
		"zone":
			match String(e.w):
				"fire":
					Sfx.play("boom_small", 0.1, -6.0)
				"goo":
					Sfx.play("splash", 0.1, -4.0)
				"tractor":
					Sfx.play("well", 0.1)
		"build":
			if not multiplayer.is_server() and int(e.i) >= sim.breakables.size():
				var rr: Array = e.rect
				sim.add_breakable("steel", Rect2(rr[0], rr[1], rr[2], rr[3]), 70.0)
			fx.smoke_puff(p + Vector2(0, e.r.y * 0.5), 6)
			fx.chips(p, Color("8a94a8"), 6)
			Sfx.play("crash", 0.1, -3.0)
		"dig":
			fx.chips(p, Color("8a6a50"), 6)
			Sfx.play("thud", 0.1)
		"bounce":
			fx.sparkle(p, Color("bfe8ff"), 6, 160)
			Sfx.play("bump", 0.15)
		"split":
			fx.sparkle(p, Color("ffd36b"), 8, 200)
			Sfx.play("click", 0.1)
		"catch":
			fx.sparkle(p, Color("7dffd4"), 6, 140)
		"gust":
			fx.ring(p, 10, 60, 0.35, Color(0.85, 1.0, 1.0, 0.8), 3.0)
			Sfx.play("bump", 0.1)
		"beam":
			var bc := _beam_col(String(e.w))
			fx.line(e.a, p, 0.25, bc, 5.0)
			fx.sparkle(p, bc, 10, 220)
			fx.flash(p, 26, Color(bc.r, bc.g, bc.b, 0.7))
		"chill":
			fx.float_text(p + Vector2(0, -50), "FROZEN!", Color("9ef0ff"), 26)
			fx.sparkle(p, Color("dff8ff"), 14, 200)
			Sfx.play("freeze", 0.1)
		"jam":
			fx.float_text(p + Vector2(0, -50), "JAMMED +2", Color("ffd166"), 24)
			fx.sparkle(p, Color("ffd166"), 10, 200)
			Sfx.play("zap", 0.1)
		"swap":
			fx.sparkle(e.a, Color("c8f7ff"), 14, 220)
			fx.sparkle(p, Color("c8f7ff"), 14, 220)
			fx.line(e.a, p, 0.3, Color(0.8, 0.97, 1.0, 0.8), 3.0)
			Sfx.play("blink")
			var ids: Array = e.ids
			if vb.has(ids[0]) and vb.has(ids[1]):
				var pa: Vector2 = vb[ids[0]].pos
				vb[ids[0]].pos = vb[ids[1]].pos
				vb[ids[1]].pos = pa
		"left":
			if info.has(e.id):
				fx.float_text(p + Vector2(0, -70), "CPU TAKES OVER", Color.WHITE, 20, 2.0)


# ------------------------------------------------------------------ local planning
func can_plan() -> bool:
	return phase == Phase.PLAN and vb.has(my_id) and vb[my_id].alive and not (vb[my_id].f & 2) and not autoplay


func _act_ready(a: int) -> bool:
	if not vb.has(my_id):
		return false
	if a == ST.Act.SPEC_A:
		return vb[my_id].cd[0] == 0
	if a == ST.Act.SPEC_B:
		return vb[my_id].cd[1] == 0
	return true


func my_kind() -> String:
	return info[my_id].kind if info.has(my_id) else "bulwark"


func select_action(a: int) -> void:
	if not can_plan() or not _act_ready(a):
		return
	if sel_act != a:
		Sfx.play("click", 0.0)
	sel_act = a
	if locked:
		locked = false
	_send_plan()


func set_aim(v: Vector2) -> void:
	if not can_plan():
		return
	aim = v.limit_length(1.0)
	if locked:
		locked = false
		_send_plan()


func toggle_lock() -> void:
	if not can_plan():
		return
	locked = not locked
	Sfx.play("lock" if locked else "click", 0.0)
	_send_plan()


func lock_in() -> void:
	if can_plan() and not locked:
		toggle_lock()


func _send_plan() -> void:
	if phase != Phase.PLAN or not vb.has(my_id):
		return
	if multiplayer.is_server():
		_plan_in(my_id, sel_act, aim, locked)
	else:
		_submit_plan.rpc_id(1, sel_act, aim, locked)


func _local_autoplay() -> void:
	# --autoplay: the computer plays the local bot too (for testing)
	if not autoplay or phase != Phase.PLAN or not multiplayer.is_server() or not sim.bots.has(my_id) or ready_ids.has(my_id):
		return
	if not sim.bots[my_id].alive or plan_total - plan_left < 1.0:
		return
	var p := AI.plan(sim, my_id)
	plans[my_id] = p
	ready_ids[my_id] = true
	_ready_list.rpc(ready_ids.keys())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and hud:
		hud.toggle_pause()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				select_action(ST.Act.JUMP)
			KEY_2:
				select_action(ST.Act.ROCKET)
			KEY_3:
				select_action(ST.Act.SPEC_A)
			KEY_4:
				select_action(ST.Act.SPEC_B)
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				toggle_lock()
			KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
				var a := aim if aim.length() > 0.05 else Vector2(0.6, -0.6)
				if event.keycode == KEY_LEFT:
					a = a.rotated(-0.05)
				elif event.keycode == KEY_RIGHT:
					a = a.rotated(0.05)
				elif event.keycode == KEY_UP:
					a = a.normalized() * minf(1.0, a.length() + 0.05)
				else:
					a = a.normalized() * maxf(0.15, a.length() - 0.05)
				set_aim(a)
			KEY_ESCAPE:
				hud.toggle_pause()
	if not can_plan():
		dragging = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			dragging = true
			drag_moved = false
			drag_start = event.position
		elif dragging:
			dragging = false
			if drag_moved:
				_send_plan()
	elif event is InputEventMouseMotion and dragging:
		var d: Vector2 = event.position - drag_start
		if d.length() > 12.0 or drag_moved:
			drag_moved = true
			set_aim(d / AIM_PIX)


# ------------------------------------------------------------------ drawing
func _draw_back(ci: Node2D) -> void:
	var r := Rect2(-400, -400, 2400, 1700)
	var hz: float = map.get("horizon", map.water)
	ArenaArt.sky(ci, r, map.theme, time, hz)
	ArenaArt.far(ci, r, map.theme, time, hz)
	ArenaArt.water_back(ci, r, map.theme, time, water_y)


func _draw_terrain(ci: Node2D) -> void:
	ArenaArt.terrain(ci, map, sim.polys, deco, time)
	if map.wrap:
		ArenaArt.rifts(ci, time, minf(water_y, map.get("floor", water_y)))


func _draw_front(ci: Node2D) -> void:
	ArenaArt.water_front(ci, Rect2(-400, -400, 2400, 1700), map.theme, time, water_y)


func _draw_pickups(ci: Node2D) -> void:
	for poly in sim.breakables:
		if poly.alive:
			ArenaArt.breakable(ci, poly, map.theme)
	for k in vk:
		Art.pickup(ci, k.kind, k.pos, time)


func _draw_bots(ci: Node2D) -> void:
	var ids := vb.keys()
	ids.sort_custom(func(a, b): return int(vb[a].alive) < int(vb[b].alive))
	for id in ids:
		var b: Dictionary = vb[id]
		if not info.has(id):
			continue
		if not b.alive and b.pos.y > water_y - 10:
			continue
		if not b.alive and (b.pos.x < -100 or b.pos.x > ST.ARENA.x + 100):
			continue
		var v: Dictionary = vis[id]
		var a: Vector2 = b.aim
		if id == my_id and phase == Phase.PLAN and sel_act != ST.Act.IDLE:
			a = aim if aim.length() > 0.05 else a
		var sq: float = v.squash
		var squash := Vector2(1.0 + sq * 0.18, 1.0 - sq * 0.16)
		var air: bool = (b.f & 64) == 0 and b.alive
		if air:
			squash = Vector2(0.94, 1.07)
		var pos: Vector2 = b.pos
		if not air and b.alive:
			# shadow
			ci.draw_colored_polygon(Art.ellipse_pts(pos + Vector2(0, 30), 33, 6, 16), Color(0, 0, 0, 0.25))
		# slot ring
		if b.alive:
			var sc := ST.slot_color(info[id].team)
			ci.draw_arc(pos + Vector2(0, 32), 28, 0, PI, 16, Color(sc.r, sc.g, sc.b, 0.85), 4.0, true)
		if b.alive and (b.f & 8):
			ci.draw_circle(pos, 43 + sin(time * 10) * 2, Color(1.0, 0.45, 0.2, 0.18))
		if b.alive and (b.f & 16):
			ci.draw_arc(pos, 40, 0, TAU, 32, Color(0.7, 0.8, 1.0, 0.6), 3.0, true)
		Art.bot(ci, info[id].kind, pos + Vector2(0, sq * 3.0), a, time + id * 0.37, {"scale": ST.BOT_SCALE, "flash": v.flash, "squash": squash, "dead": not b.alive, "frozen": (b.f & 2) != 0 and b.alive, "phase": (b.f & 128) != 0 and b.alive})
		if b.alive and (b.f & 1):
			var wr := 56.0 + sin(time * 6.0) * 2.0
			ci.draw_circle(pos, wr, Color(1.0, 0.6, 0.9, 0.18))
			ci.draw_arc(pos, wr, 0, TAU, 40, Color(1.0, 0.75, 0.95, 0.9), 3.0, true)
			ci.draw_arc(pos, wr - 8, PI * 1.15, PI * 1.45, 8, Color(1, 1, 1, 0.8), 3.0, true)
		if b.alive and (b.f & 4):
			for i in 3:
				var k := fmod(time * 0.8 + i / 3.0, 1.0)
				ci.draw_circle(pos + Vector2(sin(i * 2.0 + time * 2) * 17, -38 - k * 30), 4.0 * (1.0 - k) + 1.0, Color(0.65, 0.9, 0.2, 0.8 * (1.0 - k)))


func _beam_col(w: String) -> Color:
	match w:
		"freeze":
			return Color(0.65, 0.95, 1.0, 0.9)
		"leech":
			return Color(0.75, 1.0, 0.35, 0.9)
		"swap":
			return Color(0.85, 0.7, 1.0, 0.9)
		"emp":
			return Color(1.0, 0.85, 0.35, 0.9)
	return Color(1, 1, 1, 0.9)


func _draw_proj(ci: Node2D) -> void:
	for z in vz:
		var c0: Vector2 = z.pos
		var k0: float = clampf(z.t / maxf(z.life, 0.01), 0.0, 1.0)
		var fade := clampf((z.life - z.t) * 3.0, 0.0, 1.0) * clampf(z.t * 6.0, 0.0, 1.0)
		match z.kind:
			"fire":
				ci.draw_colored_polygon(Art.ellipse_pts(c0, z.r, 12, 20), Color(1.0, 0.45, 0.1, 0.35 * fade))
				for i in 7:
					var fxp := c0 + Vector2((i - 3) * z.r * 0.27, 0)
					var hgt := 22.0 + 12.0 * sin(time * 12.0 + i * 1.7)
					Art.poly(ci, PackedVector2Array([fxp + Vector2(-9, 4), fxp + Vector2(0, -hgt * fade), fxp + Vector2(9, 4)]), Color(1.0, 0.55 + 0.2 * sin(i + time * 9.0), 0.15, 0.9 * fade), Color(0.5, 0.1, 0.05, 0.7 * fade), 2.0)
			"goo":
				ci.draw_colored_polygon(Art.ellipse_pts(c0, z.r, 10, 20), Color(0.35, 0.8, 0.2, 0.55 * fade))
				ci.draw_colored_polygon(Art.ellipse_pts(c0 + Vector2(-10, -2), z.r * 0.6, 5, 16), Color(0.75, 1.0, 0.45, 0.5 * fade))
				for i in 4:
					var bk := fmod(time * 1.3 + i * 0.27, 1.0)
					ci.draw_arc(c0 + Vector2((i - 1.5) * z.r * 0.45, -4 - bk * 8), 4 + bk * 3, 0, TAU, 10, Color(0.85, 1.0, 0.5, 0.8 * (1.0 - bk) * fade), 2.0, true)
			"tractor":
				var top := -20.0
				var bottom := water_y
				var hit := sim.ray_terrain(Vector2(c0.x, c0.y), Vector2(c0.x, water_y))
				if not hit.is_empty():
					bottom = hit.p.y
				ci.draw_rect(Rect2(c0.x - z.r, top, z.r * 2, bottom - top), Color(0.55, 1.0, 0.75, 0.16 * fade))
				ci.draw_rect(Rect2(c0.x - z.r * 0.45, top, z.r * 0.9, bottom - top), Color(0.75, 1.0, 0.85, 0.14 * fade))
				var yy := bottom - fposmod(time * 260.0, 60.0)
				while yy > top:
					ci.draw_line(Vector2(c0.x - z.r * 0.9, yy), Vector2(c0.x + z.r * 0.9, yy), Color(0.75, 1.0, 0.85, 0.45 * fade), 2.0)
					yy -= 60.0
				ci.draw_line(Vector2(c0.x - z.r, top), Vector2(c0.x - z.r, bottom), Color(0.7, 1.0, 0.8, 0.7 * fade), 3.0)
				ci.draw_line(Vector2(c0.x + z.r, top), Vector2(c0.x + z.r, bottom), Color(0.7, 1.0, 0.8, 0.7 * fade), 3.0)
		if k0 < 0.0:
			pass
	for m in marks:
		var mx: float = m.pos.x
		var ground := water_y
		var mh := sim.ray_terrain(Vector2(mx, -40), Vector2(mx, water_y))
		if not mh.is_empty():
			ground = mh.p.y
		var mc := Vector2(mx, ground - 4)
		var ma := clampf(1.6 - m.t, 0.0, 1.0)
		var rr: float = 40.0 - m.t * 12.0
		ci.draw_line(Vector2(mx, -20), mc, Color(1, 0.6, 0.3, 0.35 * ma), 3.0)
		ci.draw_arc(mc, rr, 0, TAU, 32, ST.OUTLINE, 7.0, true)
		ci.draw_arc(mc, rr, 0, TAU, 32, Color(1.0, 0.6, 0.25, ma), 4.0, true)
		for i in 4:
			var d := Vector2.from_angle(i * PI / 2 + time)
			ci.draw_line(mc + d * (rr - 8), mc + d * (rr + 10), Color(1.0, 0.6, 0.25, ma), 4.0)
	for w in vw:
		var c: Vector2 = w.pos
		var k: float = clampf(w.t / 1.6, 0.0, 1.0)
		ci.draw_circle(c, 270, Color(0.5, 0.2, 0.8, 0.07))
		for i in 4:
			var r := 30.0 + i * 22.0
			var rot := -time * (5.0 - i) + i
			ci.draw_arc(c, r, rot, rot + PI * 1.2, 20, Color(0.75, 0.5, 1.0, 0.8 - i * 0.15), 4.0, true)
		Art.circle(ci, c, 16 + k * 6, Color("2a1046"), Color("c79cff"), 3.0)
		ci.draw_circle(c, 6 + k * 3, Color("e6d4ff"))
	for p in vp:
		var pos: Vector2 = p.pos + p.vel * minf(snap_age, 0.1)
		var dir: Vector2 = p.vel.normalized() if p.vel.length() > 1.0 else Vector2.RIGHT
		var owner_kind: String = info[p.owner].kind if info.has(p.owner) else "bulwark"
		var oc: Color = ST.BOTS[owner_kind].color
		match p.kind:
			"rocket":
				var tail := pos - dir * 16
				ci.draw_circle(tail - dir * 6, 6 + randf() * 3, Color(1, 0.7, 0.2, 0.9))
				Art.capsule(ci, tail, pos + dir * 4, 11, Color("f4ead8"))
				Art.poly(ci, PackedVector2Array([pos + dir * 4 + dir.orthogonal() * 5.5, pos + dir * 13, pos + dir * 4 - dir.orthogonal() * 5.5]), oc, ST.OUTLINE, 2.0)
				Art.poly(ci, PackedVector2Array([tail + dir.orthogonal() * 4, tail + dir.orthogonal() * 10 - dir * 6, tail - dir * 2]), oc.darkened(0.2), ST.OUTLINE, 2.0)
				Art.poly(ci, PackedVector2Array([tail - dir.orthogonal() * 4, tail - dir.orthogonal() * 10 - dir * 6, tail - dir * 2]), oc.darkened(0.2), ST.OUTLINE, 2.0)
			"pellet":
				Art.circle(ci, pos, 5, Color("d0c8dc"), ST.OUTLINE, 2.0)
			"lance":
				ci.draw_line(pos - dir * 40, pos, Color(0.5, 1, 1, 0.35), 12.0, true)
				Art.poly(ci, PackedVector2Array([pos + dir * 16, pos + dir.orthogonal() * 5, pos - dir * 22, pos - dir.orthogonal() * 5]), Color("dffffd"), Color("1d7c84"), 2.5)
			"seed":
				var pulse := 0.0
				if p.stuck:
					pulse = 0.5 + 0.5 * sin(time * 30.0)
					ci.draw_circle(pos, 16 + pulse * 6, Color(1, 0.3, 0.5, 0.25))
				Art.poly(ci, Art.star_pts(pos, 11, 6, 6, time * 4.0), Color("ff8fc8").lerp(Color("ff3b5c"), pulse), ST.OUTLINE, 2.0)
				ci.draw_circle(pos, 3.5, Color("6b2f8a"))
			"shard":
				Art.poly(ci, PackedVector2Array([pos + dir * 9, pos + dir.orthogonal() * 4 - dir * 4, pos - dir.orthogonal() * 4 - dir * 4]), Color("ff8fc8"), ST.OUTLINE, 2.0)
			"hook":
				if vb.has(p.owner):
					ci.draw_line(vb[p.owner].pos, pos, ST.OUTLINE, 5.0, true)
					ci.draw_line(vb[p.owner].pos, pos, Color("d8d2e8"), 2.5, true)
				var n := dir.orthogonal()
				Art.poly(ci, PackedVector2Array([pos + n * 8 - dir * 4, pos + dir * 8, pos - n * 8 - dir * 4, pos - dir * 2]), Color("ff5d5d"), ST.OUTLINE, 2.0)
			"orb":
				ci.draw_circle(pos, 16, Color(0.7, 0.4, 1.0, 0.3))
				Art.circle(ci, pos, 10, Color("6a2fb0"), ST.OUTLINE, 2.5)
				ci.draw_arc(pos, 6, time * 8.0, time * 8.0 + PI, 8, Color("e6d4ff"), 2.5, true)
			"napalm":
				ci.draw_circle(pos, 13 + randf() * 3, Color(1.0, 0.5, 0.1, 0.35))
				Art.circle(ci, pos, 9, Color("ff7a2e"), ST.OUTLINE, 2.5)
				ci.draw_circle(pos + Vector2(-2, -2), 4, Color("ffe08a"))
			"drill":
				var nd := dir.orthogonal()
				Art.poly(ci, PackedVector2Array([pos + dir * 16, pos + nd * 7, pos - dir * 10 + nd * 7, pos - dir * 10 - nd * 7, pos - nd * 7]), Color("9fe0ff"), ST.OUTLINE, 2.5)
				for i in 3:
					var sx := fposmod(time * 40.0 + i * 6.0, 18.0) - 6.0
					ci.draw_line(pos + dir * sx + nd * 6, pos + dir * (sx + 4) - nd * 6, Color("3466a8"), 2.0)
			"cluster":
				Art.circle(ci, pos, 10, Color("c98a4b"), ST.OUTLINE, 2.5)
				for i in 4:
					ci.draw_circle(pos + Vector2.from_angle(i * PI / 2 + time * 6.0) * 5.0, 2.5, Color("ffd36b"))
			"bomblet":
				Art.circle(ci, pos, 5.5, Color("ffd36b"), ST.OUTLINE, 2.0)
			"homing", "mini":
				var sz := 1.0 if p.kind == "homing" else 0.75
				var tl := pos - dir * 14 * sz
				ci.draw_circle(tl - dir * 5, (5 + randf() * 3) * sz, Color(1, 0.7, 0.2, 0.9))
				Art.capsule(ci, tl, pos + dir * 3, 10 * sz, Color("fff1c9"))
				Art.poly(ci, PackedVector2Array([pos + dir * 3 + dir.orthogonal() * 5 * sz, pos + dir * 12 * sz, pos + dir * 3 - dir.orthogonal() * 5 * sz]), Color("ff5d5d") if p.kind == "homing" else oc, ST.OUTLINE, 2.0)
				if p.kind == "homing":
					ci.draw_circle(pos, 2.5, Color(1, 0.2, 0.2) if fmod(time * 8, 1.0) < 0.5 else Color.WHITE)
			"disc":
				var spin := time * 22.0
				Art.poly(ci, Art.star_pts(pos, 13, 8, 6, spin), Color("7dffd4"), ST.OUTLINE, 2.5)
				ci.draw_circle(pos, 4, Color("302d4a"))
			"prism":
				ci.draw_circle(pos, 14, Color(0.7, 0.9, 1.0, 0.25))
				Art.poly(ci, PackedVector2Array([pos + Vector2(0, -11), pos + Vector2(9, 0), pos + Vector2(0, 11), pos + Vector2(-9, 0)]), Color("bfe8ff"), ST.OUTLINE, 2.5)
				ci.draw_line(pos + Vector2(-3, -5), pos + Vector2(2, -7), Color.WHITE, 2.0)
			"goo":
				var wob := sin(time * 18.0) * 1.5
				Art.poly(ci, Art.ellipse_pts(pos, 10 + wob, 9 - wob, 14), Color("7fe04f"), ST.OUTLINE, 2.5)
				ci.draw_circle(pos + Vector2(-3, -3), 3, Color("e8ff7a"))
			"meteor":
				ci.draw_circle(pos, 26, Color(1.0, 0.45, 0.15, 0.3))
				Art.poly(ci, Art.star_pts(pos, 17, 13, 7, time), Color("7a5a48"), ST.OUTLINE, 3.0)
				ci.draw_circle(pos + Vector2(-4, -4), 5, Color("ffb03b"))
			"twister":
				for i in 6:
					var yy := pos.y + 26 - i * 10.0
					var ww := 8.0 + i * 5.0
					var ph := time * 14.0 + i
					ci.draw_arc(Vector2(pos.x + sin(ph) * 4.0, yy), ww, ph, ph + PI * 1.4, 12, Color(0.85, 0.97, 1.0, 0.85), 3.0, true)
			"beam":
				var bc := _beam_col(p.fx)
				ci.draw_line(pos - dir * 46, pos, Color(bc.r, bc.g, bc.b, 0.35), 12.0, true)
				Art.circle(ci, pos, 7, bc, ST.OUTLINE, 2.0)
			"bomb":
				Art.capsule(ci, pos - dir * 12, pos + dir * 6, 16, Color("3b3550"))
				Art.poly(ci, PackedVector2Array([pos - dir * 12 + dir.orthogonal() * 4, pos - dir * 22 + dir.orthogonal() * 10, pos - dir * 22 - dir.orthogonal() * 10, pos - dir * 12 - dir.orthogonal() * 4]), Color("5a5270"), ST.OUTLINE, 2.0)
				ci.draw_circle(pos + dir * 2, 3.0, Color(1, 0.2, 0.2) if fmod(time * 6, 1.0) < 0.5 else Color(0.4, 0.1, 0.1))


func _draw_over(ci: Node2D) -> void:
	# airstrike telegraph
	if strike_x >= 0.0 and (phase == Phase.PLAN or (phase == Phase.RESOLVE and sim.t < 1.4) or (phase == Phase.RESOLVE and not multiplayer.is_server())):
		var w := 230.0
		var ground := water_y
		var hit := sim.ray_terrain(Vector2(strike_x, -50), Vector2(strike_x, water_y))
		if not hit.is_empty():
			ground = hit.p.y
		var a := 0.16 + 0.06 * sin(time * 8.0)
		ci.draw_rect(Rect2(strike_x - w * 0.5, -20, w, ground + 20), Color(1, 0.2, 0.2, a))
		var k := -2
		while k < 30:
			var y := k * 40.0 + fposmod(time * 60.0, 40.0)
			if y < ground:
				ci.draw_line(Vector2(strike_x - w * 0.5, y), Vector2(strike_x - w * 0.5 + 18, y + 18), Color(1, 0.3, 0.3, 0.5), 4.0)
				ci.draw_line(Vector2(strike_x + w * 0.5, y), Vector2(strike_x + w * 0.5 - 18, y + 18), Color(1, 0.3, 0.3, 0.5), 4.0)
			k += 1
		ci.draw_line(Vector2(strike_x - w * 0.5, -20), Vector2(strike_x - w * 0.5, ground), Color(1, 0.35, 0.35, 0.9), 3.0)
		ci.draw_line(Vector2(strike_x + w * 0.5, -20), Vector2(strike_x + w * 0.5, ground), Color(1, 0.35, 0.35, 0.9), 3.0)
		var rc := Vector2(strike_x, ground - 4)
		var rr := 34.0 + sin(time * 6.0) * 4.0
		ci.draw_arc(rc, rr, 0, TAU, 32, ST.OUTLINE, 7.0, true)
		ci.draw_arc(rc, rr, 0, TAU, 32, Color("ff5d5d"), 4.0, true)
		for i in 4:
			var d := Vector2.from_angle(i * PI / 2)
			ci.draw_line(rc + d * (rr - 10), rc + d * (rr + 12), Color("ff5d5d"), 4.0)
		Art.text(ci, Vector2(strike_x, 190), "! AIRSTRIKE !", 26, Color("ffdddd"))
	# aim preview
	if phase == Phase.PLAN and vb.has(my_id) and vb[my_id].alive and not autoplay:
		_draw_aim(ci)
	# name plates
	for id in vb:
		var b: Dictionary = vb[id]
		if not info.has(id) or not b.alive:
			continue
		var pos: Vector2 = b.pos
		var top := pos + Vector2(0, -76)
		var sc := ST.slot_color(info[id].team)
		var nm: String = info[id].name
		if id == my_id:
			nm = "YOU"
			var bob := sin(time * 5.0) * 3.0
			Art.poly(ci, PackedVector2Array([top + Vector2(-8, -34 + bob), top + Vector2(8, -34 + bob), top + Vector2(0, -24 + bob)]), sc, ST.OUTLINE, 2.5)
		Art.text(ci, top + Vector2(0, -6), nm, 17, sc, 5)
		var bw := 56.0
		var frac := clampf(b.hp / maxf(1.0, info[id].max_hp), 0.0, 1.0)
		Art.rrect(ci, Rect2(top + Vector2(-bw * 0.5, 0), Vector2(bw, 9)), 4, Color("2a2140"), ST.OUTLINE, 2.0)
		var hc := Color("5be38a") if frac > 0.5 else (Color("ffcf3e") if frac > 0.25 else Color("ff5d5d"))
		if frac > 0.0:
			ci.draw_rect(Rect2(top + Vector2(-bw * 0.5 + 2, 2), Vector2((bw - 4) * frac, 5)), hc)
		if phase == Phase.PLAN and ready_ids.has(id):
			Art.circle(ci, top + Vector2(bw * 0.5 + 12, 4), 9, Color("5be38a"), ST.OUTLINE, 2.0)
			Art.icon(ci, "ready", top + Vector2(bw * 0.5 + 12, 4), 5.0, Color.WHITE)
		var v: Dictionary = vis[id]
		if v.label_t > 0.0:
			var al := clampf(v.label_t * 2.0, 0.0, 1.0)
			Art.text(ci, top + Vector2(0, -30 - (1.4 - v.label_t) * 14.0), v.label, 20, Color(1, 0.95, 0.75, al), 6)
		if pos.y < 10:
			# off the top of the screen: arrow
			var ax := clampf(pos.x, 20, ST.ARENA.x - 20)
			Art.poly(ci, PackedVector2Array([Vector2(ax, 14), Vector2(ax - 12, 34), Vector2(ax + 12, 34)]), sc, ST.OUTLINE, 2.5)


func _draw_aim(ci: Node2D) -> void:
	var b: Dictionary = vb[my_id]
	var kind := my_kind()
	var w := ST.weapon_for(kind, sel_act)
	if w == "":
		return
	var mode: String = ST.WEAPONS[w].aim
	var pos: Vector2 = b.pos
	var a := aim if aim.length() > 0.05 else Vector2(0.6, -0.6)
	var power := clampf(a.length(), 0.15, 1.0)
	var dir := a.normalized()
	var acc: float = ST.BOTS[kind].accuracy
	var col := Color(1, 1, 1, 0.95) if not locked else Color(0.6, 1.0, 0.7, 0.9)
	var bot_pos := {}
	for id in vb:
		if id != my_id and vb[id].alive:
			bot_pos[id] = vb[id].pos
	match mode:
		"jump":
			var spd := 640.0 if w == "quake" else (ST.JUMP_SPEED * 1.4 if w == "afterburn" else ST.JUMP_SPEED)
			var vel: Vector2 = dir * power * spd * ST.BOTS[kind].jump
			if w == "quake":
				vel.y = minf(vel.y, -380.0)
			var res := sim.predict_jump(pos, vel, 3.0)
			_dotted(ci, res.pts, col, 1.0)
			var end: Vector2 = res.end
			if res.kind == "ground":
				ci.draw_arc(end, 26, 0, TAU, 24, ST.OUTLINE, 6.0, true)
				ci.draw_arc(end, 26, 0, TAU, 24, col, 3.0, true)
				if w == "quake":
					ci.draw_arc(end, ST.WEAPONS.quake.blast, 0, TAU, 48, Color(1, 0.8, 0.5, 0.5), 3.0, true)
			elif res.kind == "water" or res.kind == "out":
				Art.icon(ci, "ko", end, 12.0, Color("ff5d5d"))
		"arc":
			var speed: float = ST.WEAPONS[w].get("speed", ST.ROCKET_SPEED)
			if w == "scatter":
				speed = 1150.0 * maxf(power, 0.55) / power
			var start: Vector2 = pos + dir * (ST.BOT_R + 8)
			var g: float = ST.WEAPONS[w].get("g", 1.0)
			var max_t := 0.75 if w == "scatter" else 3.0
			var res2 := sim.predict(start, dir * power * speed, g, max_t, bot_pos, my_id)
			var frac := lerpf(0.22, 1.0, acc)
			if w == "scatter":
				for i in [-2, 2]:
					var r3 := sim.predict(start, dir.rotated(i * 0.13) * power * speed, g, max_t, bot_pos, my_id)
					_dotted(ci, r3.pts, Color(col.r, col.g, col.b, 0.45), 1.0)
				frac = 1.0
			_dotted(ci, res2.pts, col, frac)
			if frac >= 0.999 or acc > 0.9:
				var e2: Vector2 = res2.end
				ci.draw_arc(e2, 12, 0, TAU, 16, col, 3.0, true)
		"line":
			var length: float = ST.WEAPONS[w].get("len", 700.0)
			var end2 := pos + dir * length
			var th := sim.ray_terrain(pos + dir * 30, end2)
			if not th.is_empty() and w != "disc" and w != "twister":
				end2 = th.p
			ci.draw_line(pos + dir * 30, end2, ST.OUTLINE, 6.0, true)
			ci.draw_line(pos + dir * 30, end2, Color(col.r, col.g, col.b, 0.8), 3.0, true)
			Art.circle(ci, end2, 6, col, ST.OUTLINE, 2.0)
		"point":
			var rng_w: float = ST.WEAPONS[w].range
			var tgt := pos + a.limit_length(1.0) * rng_w
			ci.draw_arc(pos, rng_w, 0, TAU, 64, Color(0.6, 1.0, 1.0, 0.25), 2.0, true)
			ci.draw_dashed_line(pos, tgt, Color(0.6, 1.0, 1.0, 0.8), 3.0, 10.0)
			match w:
				"blink":
					Art.bot(ci, kind, tgt, a, time, {"scale": ST.BOT_SCALE * 0.9, "flash": 0.6})
					ci.draw_arc(tgt, 30, 0, TAU, 24, Color(0.6, 1.0, 1.0, 0.9), 3.0, true)
				"bunker":
					var gh := sim.ray_terrain(tgt + Vector2(0, -10), Vector2(tgt.x, water_y + 40))
					var gy: float = gh.p.y if not gh.is_empty() else water_y
					var ok: bool = not gh.is_empty() and gy - tgt.y < 260.0
					var wc := Color(0.7, 0.85, 1.0, 0.55) if ok else Color(1.0, 0.4, 0.4, 0.55)
					Art.rrect(ci, Rect2(tgt.x - 20, gy - 96, 40, 96), 4, wc, ST.OUTLINE, 2.5)
				"meteor", "abduct":
					var gh2 := sim.ray_terrain(Vector2(tgt.x, -40), Vector2(tgt.x, water_y))
					var gy2: float = gh2.p.y if not gh2.is_empty() else water_y
					if w == "abduct":
						ci.draw_rect(Rect2(tgt.x - 70, 0, 140, gy2), Color(0.55, 1.0, 0.75, 0.15))
						ci.draw_line(Vector2(tgt.x - 70, 0), Vector2(tgt.x - 70, gy2), Color(0.7, 1.0, 0.8, 0.7), 2.0)
						ci.draw_line(Vector2(tgt.x + 70, 0), Vector2(tgt.x + 70, gy2), Color(0.7, 1.0, 0.8, 0.7), 2.0)
					else:
						ci.draw_dashed_line(Vector2(tgt.x, 0), Vector2(tgt.x, gy2), Color(1.0, 0.6, 0.3, 0.8), 3.0, 12.0)
						ci.draw_arc(Vector2(tgt.x, gy2 - 4), ST.WEAPONS.meteor.blast, PI, TAU, 32, Color(1.0, 0.6, 0.3, 0.6), 3.0, true)
						ci.draw_arc(Vector2(tgt.x, gy2 - 4), 26, 0, TAU, 24, Color(1.0, 0.6, 0.3, 0.95), 4.0, true)
		"none":
			var nr := 46.0
			if w == "nova":
				nr = ST.WEAPONS.nova.blast
			ci.draw_arc(pos, nr, 0, TAU, 48, Color(1.0, 0.75, 0.95, 0.7 + 0.2 * sin(time * 6)), 3.0, true)
	if mode != "none" and mode != "point":
		# power arrow
		var tip := pos + dir * (34 + 40 * power)
		ci.draw_line(pos + dir * 30, tip, ST.OUTLINE, 9.0, true)
		ci.draw_line(pos + dir * 30, tip, col, 5.0, true)
		Art.poly(ci, PackedVector2Array([tip + dir * 12, tip + dir.orthogonal() * 8, tip - dir.orthogonal() * 8]), col, ST.OUTLINE, 2.5)


func _dotted(ci: Node2D, pts: PackedVector2Array, col: Color, frac: float) -> void:
	var total := 0.0
	for i in range(1, pts.size()):
		if pts[i].x == INF or pts[i - 1].x == INF:
			continue
		total += pts[i - 1].distance_to(pts[i])
	var limit := total * frac
	var acc_d := 0.0
	var next_dot := 10.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		if a.x == INF or b.x == INF:
			continue
		var seg := a.distance_to(b)
		while next_dot <= acc_d + seg and next_dot <= limit:
			var p := a.lerp(b, (next_dot - acc_d) / maxf(seg, 0.001))
			var fade := 1.0 - next_dot / maxf(limit, 1.0) * 0.6
			ci.draw_circle(p, 5.0, Color(ST.OUTLINE.r, ST.OUTLINE.g, ST.OUTLINE.b, col.a * fade))
			ci.draw_circle(p, 3.2, Color(col.r, col.g, col.b, col.a * fade))
			next_dot += 18.0
		acc_d += seg
		if acc_d > limit:
			break
