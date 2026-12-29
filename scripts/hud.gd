class_name Hud
extends CanvasLayer
## Battle HUD: player cards, turn timer, banners, the action wheel
## (tap to pick, drag a button to aim and fire, MOBA style) and end screens.

var game # game.gd
var top: Control
var btns := {} # Act -> ActionBtn
var lock_btn: ActionBtn
var pause_btn: Button
var pause_panel: PanelContainer
var end_panel: Control
var _banner := {"t": 0.0, "max": 1.0, "title": "", "sub": "", "col": Color.WHITE}
var time := 0.0
var podium_ref: Control


class ActionBtn extends Control:
	signal tapped
	signal dragged(v: Vector2)
	signal released(moved: bool)
	var radius := 40.0
	var icon := "rocket"
	var label := ""
	var col := Color("ff8a3d")
	var selected := false
	var enabled := true
	var cd := 0
	var pill := false
	var pill_text := ""
	var pressing := false
	var moved := false
	var press_pos := Vector2.ZERO
	var drag_v := Vector2.ZERO
	var pulse := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _has_point(p: Vector2) -> bool:
		if pill:
			return Rect2(Vector2.ZERO, size).grow(6).has_point(p)
		return p.distance_to(size * 0.5) <= radius + 8.0

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				pressing = true
				moved = false
				press_pos = e.position
				drag_v = Vector2.ZERO
				tapped.emit()
			elif pressing:
				pressing = false
				released.emit(moved)
				drag_v = Vector2.ZERO
			accept_event()
			queue_redraw()
		elif e is InputEventMouseMotion and pressing and not pill:
			var d: Vector2 = e.position - press_pos
			if d.length() > 16.0 or moved:
				moved = true
				drag_v = d
				dragged.emit(d)
				queue_redraw()
			accept_event()

	func _draw() -> void:
		var c := size * 0.5
		if pill:
			var r := Rect2(Vector2.ZERO, size)
			var base := col if enabled else Color("3a3258")
			Art.rrect(self, Rect2(r.position + Vector2(0, 5), r.size), size.y * 0.5, Color(0, 0, 0, 0.35), Color(0, 0, 0, 0), 0)
			Art.rrect(self, r, size.y * 0.5, base)
			draw_colored_polygon(Art.rrect_pts(Rect2(r.position + Vector2(8, 5), Vector2(r.size.x - 16, r.size.y * 0.32)), size.y * 0.2), base.lightened(0.25))
			Art.rrect(self, r, size.y * 0.5, Color(0, 0, 0, 0))
			Art.text(self, Vector2(c.x, c.y + 9), pill_text, 26, Color.WHITE if enabled else Color("8a80aa"), 6)
			if pulse > 0.0:
				Art.rrect(self, r.grow(4 + pulse * 4), size.y * 0.5 + 4, Color(0, 0, 0, 0), Color(1, 1, 1, 0.5 * pulse), 3.0)
			return
		var base2 := col if enabled else col.lerp(Color("2a2440"), 0.7)
		draw_circle(c + Vector2(0, 5), radius, Color(0, 0, 0, 0.35))
		if selected:
			draw_circle(c, radius + 9, Color(1.0, 0.85, 0.4, 0.35 + 0.15 * sin(Time.get_ticks_msec() * 0.008)))
		Art.circle(self, c, radius, base2)
		draw_arc(c, radius - 6, PI * 1.1, PI * 1.6, 10, base2.lightened(0.35), 4.0, true)
		var knob := drag_v.limit_length(radius * 0.6)
		Art.icon(self, icon, c + knob, radius * 0.42, Color.WHITE if enabled else Color("8a80aa"))
		if selected:
			draw_arc(c, radius + 2, 0, TAU, 40, Color("ffcf6e"), 5.0, true)
			draw_arc(c, radius + 2, 0, TAU, 40, ST.OUTLINE, 1.5, true)
		if cd > 0:
			draw_circle(c, radius - 2, Color(0.05, 0.03, 0.12, 0.6))
			Art.text(self, c + Vector2(0, 12), str(cd), int(radius * 0.8), Color("ffcf6e"), 6)
		Art.text(self, Vector2(c.x, c.y + radius + 22), label, 15, Color.WHITE if enabled else Color("8a80aa"), 5)


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = ST.ui_theme()
	add_child(root)
	top = Control.new()
	top.set_anchors_preset(Control.PRESET_FULL_RECT)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.draw.connect(_draw_top)
	root.add_child(top)
	var kind: String = game.my_kind()
	var sp: Array = ST.BOTS[kind].specials
	var defs := [
		[ST.Act.JUMP, "jump", "HOP", 40.0, Color("4dabff")],
		[ST.Act.ROCKET, "rocket", "ROCKET", 52.0, Color("ff7a3c")],
		[ST.Act.SPEC_A, sp[0], ST.WEAPONS[sp[0]].name, 40.0, ST.BOTS[kind].color.darkened(0.1)],
		[ST.Act.SPEC_B, sp[1], ST.WEAPONS[sp[1]].name, 40.0, ST.BOTS[kind].dark.lightened(0.1)],
	]
	for d in defs:
		var b := ActionBtn.new()
		b.icon = d[1]
		b.label = d[2]
		b.radius = d[3]
		b.col = d[4]
		b.size = Vector2(d[3], d[3]) * 2.0 + Vector2(16, 16)
		var act: int = d[0]
		b.tapped.connect(func(): game.select_action(act))
		b.dragged.connect(func(v: Vector2):
			game.select_action(act)
			game.set_aim(v / Battle.AIM_PIX))
		b.released.connect(func(moved: bool):
			if moved:
				game.lock_in())
		root.add_child(b)
		btns[act] = b
	lock_btn = ActionBtn.new()
	lock_btn.pill = true
	lock_btn.size = Vector2(210, 70)
	lock_btn.tapped.connect(func(): game.toggle_lock())
	root.add_child(lock_btn)
	pause_btn = Button.new()
	pause_btn.text = "II"
	pause_btn.size = Vector2(46, 46)
	pause_btn.position = Vector2(10, 10)
	pause_btn.add_theme_font_size_override("font_size", 18)
	pause_btn.pressed.connect(toggle_pause)
	root.add_child(pause_btn)
	_build_pause(root)


func _build_pause(root: Control) -> void:
	pause_panel = PanelContainer.new()
	pause_panel.visible = false
	root.add_child(pause_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pause_panel.add_child(v)
	var t := Label.new()
	t.text = "PAUSED"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 34)
	v.add_child(t)
	var note := Label.new()
	note.text = "The match keeps going for everyone else."
	note.add_theme_font_size_override("font_size", 16)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)
	var resume := Button.new()
	resume.text = "RESUME"
	resume.pressed.connect(toggle_pause)
	v.add_child(resume)
	var mus := Button.new()
	mus.text = "MUSIC: ON" if Sfx.music_on else "MUSIC: OFF"
	mus.pressed.connect(func():
		Sfx.set_music(not Sfx.music_on)
		mus.text = "MUSIC: ON" if Sfx.music_on else "MUSIC: OFF")
	v.add_child(mus)
	var leave := Button.new()
	leave.text = "LEAVE MATCH"
	leave.pressed.connect(func(): Net.leave())
	v.add_child(leave)


func toggle_pause() -> void:
	pause_panel.visible = not pause_panel.visible
	Sfx.play("click", 0.0)


func banner(title: String, sub: String, secs: float, col: Color = Color("fff4e0")) -> void:
	_banner = {"t": secs, "max": secs, "title": title, "sub": sub, "col": col}


func _process(delta: float) -> void:
	time += delta
	_banner.t = maxf(0.0, _banner.t - delta)
	var vs: Vector2 = top.size
	var show: bool = game.can_plan()
	# action cluster, bottom right
	var anchors := {
		ST.Act.ROCKET: Vector2(vs.x - 100, vs.y - 112),
		ST.Act.JUMP: Vector2(vs.x - 232, vs.y - 78),
		ST.Act.SPEC_A: Vector2(vs.x - 222, vs.y - 196),
		ST.Act.SPEC_B: Vector2(vs.x - 110, vs.y - 252),
	}
	for act in btns:
		var b: ActionBtn = btns[act]
		b.visible = show
		b.modulate.a = 1.0 if (b.pressing or b.selected) else 0.86
		b.position = anchors[act] - b.size * 0.5
		b.selected = game.sel_act == act
		var cdv := 0
		if game.vb.has(game.my_id):
			if act == ST.Act.SPEC_A:
				cdv = game.vb[game.my_id].cd[0]
			elif act == ST.Act.SPEC_B:
				cdv = game.vb[game.my_id].cd[1]
		b.cd = cdv
		b.enabled = cdv == 0
		b.queue_redraw()
	var frozen := false
	if game.vb.has(game.my_id):
		frozen = game.phase == Battle.Phase.PLAN and game.vb[game.my_id].alive and (game.vb[game.my_id].f & 2) != 0
	lock_btn.visible = show or frozen
	lock_btn.position = Vector2(22, vs.y - 96)
	lock_btn.enabled = show
	if frozen:
		lock_btn.pill_text = "FROZEN"
		lock_btn.col = Color("5aa8c8")
	elif game.locked:
		lock_btn.pill_text = "LOCKED IN"
		lock_btn.col = Color("2fae62")
	else:
		lock_btn.pill_text = "LOCK IN"
		lock_btn.col = Color("ff8a3d")
	lock_btn.pulse = (0.5 + 0.5 * sin(time * 6.0)) if (show and not game.locked and game.plan_left < 5.0) else 0.0
	lock_btn.queue_redraw()
	if pause_panel.visible:
		pause_panel.position = (vs - pause_panel.size) * 0.5
	if end_panel and end_panel.visible:
		end_panel.position = Vector2((vs.x - end_panel.size.x) * 0.5, maxf(70.0, (vs.y - end_panel.size.y) * 0.5 + 20))
	top.queue_redraw()
	if is_instance_valid(podium_ref):
		podium_ref.queue_redraw()


# ------------------------------------------------------------------ top layer drawing
func _draw_top() -> void:
	var vs := top.size
	var ids: Array = game.info.keys()
	ids.sort_custom(func(a, b): return game.info[a].slot < game.info[b].slot)
	var cw := 212.0
	var gap := 8.0
	var slots := [Vector2(64, 10), Vector2(64 + cw + gap, 10), Vector2(vs.x - 12 - cw * 2 - gap, 10), Vector2(vs.x - 12 - cw, 10)]
	if vs.x < 1150:
		cw = (vs.x - 64 - 12 - 160 - gap * 2) / 4.0
		slots = [Vector2(64, 10), Vector2(64 + cw + gap, 10), Vector2(vs.x - 12 - cw * 2 - gap, 10), Vector2(vs.x - 12 - cw, 10)]
	for i in ids.size():
		_card(ids[i], Rect2(slots[mini(i, 3)], Vector2(cw, 66)))
	_timer(Vector2(vs.x * 0.5, 50))
	# hint text
	if game.can_plan():
		var w := ST.weapon_for(game.my_kind(), game.sel_act)
		if w != "":
			var d: Dictionary = ST.WEAPONS[w]
			var how := "Drag anywhere to aim" if d.aim != "none" else "No aiming needed"
			Art.text(top, Vector2(vs.x * 0.5, vs.y - 52), d.name, 24, Color("ffcf6e"), 6)
			Art.text(top, Vector2(vs.x * 0.5, vs.y - 26), d.desc + "   " + how + ", then LOCK IN.", 15, Color("fff4e0"), 5)
	elif game.phase == Battle.Phase.PLAN and game.vb.has(game.my_id) and game.vb[game.my_id].alive and (game.vb[game.my_id].f & 2) != 0:
		Art.text(top, Vector2(vs.x * 0.5, vs.y - 30), "FROZEN SOLID: you skip this turn", 22, Color("9ef0ff"), 6)
	elif game.vb.has(game.my_id) and not game.vb[game.my_id].alive and game.phase != Battle.Phase.OVER:
		Art.text(top, Vector2(vs.x * 0.5, vs.y - 30), "YOU'RE OUT: SPECTATING", 22, Color("ff8a8a"), 6)
	# banner
	if _banner.t > 0.0:
		var age: float = _banner.max - _banner.t
		var pop := 1.0 + maxf(0.0, 0.25 - age) * 1.6
		var al := clampf(_banner.t * 3.0, 0.0, 1.0)
		var y := vs.y * 0.33
		var col: Color = _banner.col
		col.a = al
		var band := Color(0.06, 0.04, 0.15, 0.55 * al)
		top.draw_rect(Rect2(0, y - 58, vs.x, 92 if _banner.sub != "" else 74), band)
		Art.text(top, Vector2(vs.x * 0.5, y), _banner.title, int(52 * pop), col, 9)
		if _banner.sub != "":
			Art.text(top, Vector2(vs.x * 0.5, y + 28), _banner.sub, 20, Color(1, 1, 1, al), 5)


func _card(id: int, r: Rect2) -> void:
	var inf: Dictionary = game.info[id]
	var b: Dictionary = game.vb.get(id, {})
	var alive: bool = b.get("alive", false)
	var sc := ST.slot_color(inf.team)
	var bg := Color(0.08, 0.05, 0.18, 0.82)
	Art.rrect(top, Rect2(r.position + Vector2(0, 4), r.size), 14, Color(0, 0, 0, 0.3), Color(0, 0, 0, 0), 0)
	Art.rrect(top, r, 14, bg, ST.OUTLINE, 3.0)
	top.draw_colored_polygon(Art.rrect_pts(Rect2(r.position + Vector2(3, 3), Vector2(8, r.size.y - 6)), 4), sc)
	# portrait
	var pc := r.position + Vector2(40, r.size.y * 0.5)
	Art.circle(top, pc, 25, sc.darkened(0.55), ST.OUTLINE, 3.0)
	Art.bot(top, inf.kind, pc + Vector2(0, 2), Vector2(1, -0.3), time + inf.slot, {"scale": 0.62, "dead": not alive})
	var x := r.position.x + 72
	var name_w := r.size.x - 80
	var nm: String = inf.name
	if id == game.my_id:
		nm += " (YOU)"
	if game.team_game:
		nm = "[%s] %s" % [ST.TEAM_NAMES[inf.team], nm]
	var fs := 16 if r.size.x > 190 else 13
	top.draw_string_outline(ST.font(), Vector2(x, r.position.y + 22), nm, HORIZONTAL_ALIGNMENT_LEFT, name_w, fs, 5, ST.OUTLINE)
	top.draw_string(ST.font(), Vector2(x, r.position.y + 22), nm, HORIZONTAL_ALIGNMENT_LEFT, name_w, fs, sc)
	# hp bar
	var hp: float = b.get("hp", 0.0)
	var frac := clampf(hp / maxf(1.0, inf.max_hp), 0.0, 1.0)
	var bar := Rect2(x, r.position.y + 29, r.size.x - 82, 13)
	Art.rrect(top, bar, 6, Color("2a2140"), ST.OUTLINE, 2.0)
	var hc := Color("5be38a") if frac > 0.5 else (Color("ffcf3e") if frac > 0.25 else Color("ff5d5d"))
	if frac > 0.0:
		top.draw_colored_polygon(Art.rrect_pts(Rect2(bar.position + Vector2(2, 2), Vector2((bar.size.x - 4) * frac, bar.size.y - 4)), 4), hc)
	top.draw_string(ST.font(), Vector2(bar.position.x + 4, bar.position.y + 11), str(int(hp)), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ST.OUTLINE)
	# status chips + special readiness
	var cx := x + 8
	var cy := r.position.y + 54
	var f: int = b.get("f", 0)
	var chips := []
	if f & 8: chips.append(["dmg", Color("ff6d3a")])
	if f & 16: chips.append(["armor", Color("b9c6ff")])
	if f & 4: chips.append(["poison", Color("a6e22e")])
	if f & 2: chips.append(["frozen", Color("9ef0ff")])
	if f & 1: chips.append(["ward", Color("ff8fc8")])
	var cd: Array = b.get("cd", [0, 0])
	var sp: Array = ST.BOTS[inf.kind].specials
	for i in 2:
		var ready: bool = cd[i] == 0
		var ic: Color = ST.BOTS[inf.kind].color if ready else Color("4a4266")
		Art.circle(top, Vector2(cx, cy), 8, ic.darkened(0.2), ST.OUTLINE, 2.0)
		Art.icon(top, sp[i], Vector2(cx, cy), 5.0, Color.WHITE if ready else Color("8a80aa"))
		if not ready:
			top.draw_string(ST.font(), Vector2(cx + 8, cy + 5), str(cd[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffcf6e"))
		cx += 26
	cx += 4
	for c in chips:
		Art.circle(top, Vector2(cx, cy), 8, Color("2a2140"), ST.OUTLINE, 2.0)
		Art.icon(top, c[0], Vector2(cx, cy), 5.5, c[1])
		cx += 20
	# ready / ko badges
	if not alive and not b.is_empty():
		top.draw_colored_polygon(Art.rrect_pts(r.grow(-2), 12), Color(0.05, 0.03, 0.1, 0.6))
		var res_cause: String = game.vis[id].get("cause", "")
		var word: String = {"sank": "SANK", "ringout": "FLEW OUT", "wrecked": "WRECKED"}.get(res_cause, "K.O.")
		Art.text(top, Vector2(r.position.x + r.size.x * 0.58, r.position.y + 44), word, 22, Color("ff8a8a"), 6)
	elif game.phase == Battle.Phase.PLAN and alive:
		var bx := r.end.x - 16
		var by := r.position.y + 54
		if game.ready_ids.has(id):
			Art.circle(top, Vector2(bx, by), 10, Color("5be38a"), ST.OUTLINE, 2.0)
			Art.icon(top, "ready", Vector2(bx, by), 5.5, Color.WHITE)
		else:
			for k in 3:
				var a := 0.4 + 0.6 * maxf(0.0, sin(time * 6.0 - k * 0.9))
				top.draw_circle(Vector2(bx - 16 + k * 9, by), 3.0, Color(1, 1, 1, a))


func _timer(c: Vector2) -> void:
	var r := 36.0
	Art.circle(top, c + Vector2(0, 4), r, Color(0, 0, 0, 0.3), Color(0, 0, 0, 0), 0)
	Art.circle(top, c, r, Color(0.08, 0.05, 0.18, 0.9), ST.OUTLINE, 3.0)
	if game.phase == Battle.Phase.PLAN:
		var k := clampf(game.plan_left / maxf(1.0, game.plan_total), 0.0, 1.0)
		var col := Color("5be38a").lerp(Color("ff5d5d"), 1.0 - k) if k < 0.6 else Color("5be38a")
		top.draw_arc(c, r - 7, -PI / 2, -PI / 2 + TAU * k, 48, col, 8.0, true)
		Art.text(top, c + Vector2(0, 12), str(int(ceil(game.plan_left))), 32, Color.WHITE, 6)
		Art.text(top, c + Vector2(0, r + 22), "TURN %d" % game.turn, 17, Color("ffcf6e"), 5)
	elif game.phase == Battle.Phase.OVER:
		Art.icon(top, "ready", c, 14, Color("ffcf6e"))
	else:
		var spin := time * 5.0
		top.draw_arc(c, r - 7, spin, spin + PI * 1.2, 24, Color("ffcf6e"), 6.0, true)
		Art.text(top, c + Vector2(0, 8), "GO", 22, Color.WHITE, 6)
		if game.turn > 0:
			Art.text(top, c + Vector2(0, r + 22), "TURN %d" % game.turn, 17, Color("ffcf6e"), 5)
	if game.turn >= ST.SUDDEN_DEATH_TURN:
		Art.text(top, c + Vector2(0, r + 42), "TIDE RISING", 14, Color("52c8ff"), 5)


# ------------------------------------------------------------------ end screens
func show_results(w: int, stats: Array) -> void:
	for b in btns.values():
		b.visible = false
	lock_btn.visible = false
	if end_panel:
		end_panel.queue_free()
	var root: Control = top.get_parent()
	var panel := PanelContainer.new()
	end_panel = panel
	root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	var winners := []
	for id in game.info:
		if game.info[id].team == w:
			winners.append(id)
	if game.info.has(game.my_id) and game.info[game.my_id].team == w:
		title.text = "VICTORY!"
		title.add_theme_color_override("font_color", Color("ffcf6e"))
	elif winners.size() == 1:
		title.text = "%s WINS!" % String(game.info[winners[0]].name).to_upper()
		title.add_theme_color_override("font_color", ST.slot_color(w))
	elif winners.size() > 1:
		title.text = "TEAM %s WINS!" % ST.TEAM_NAMES[w]
		title.add_theme_color_override("font_color", ST.slot_color(w))
	else:
		title.text = "NOBODY SURVIVED!"
	v.add_child(title)
	var podium := Control.new()
	podium.custom_minimum_size = Vector2(520, 110)
	podium.draw.connect(func():
		var c := podium.size * 0.5 + Vector2(0, 10)
		var n := winners.size()
		for k in n:
			var id: int = winners[k]
			var bc := c + Vector2((k - (n - 1) * 0.5) * 120.0, 0)
			var hop := absf(sin(time * 4.0 + k * 1.3)) * 14.0
			podium.draw_colored_polygon(Art.ellipse_pts(bc + Vector2(0, 40), 50, 9), Color(0, 0, 0, 0.3))
			Art.bot(podium, game.info[id].kind, bc + Vector2(0, -hop), Vector2(cos(time * 2.0 + k), -0.5), time + k, {"scale": 1.5 if n == 1 else 1.25, "dead": not game.vb.has(id) or not game.vb[id].alive})
		if n > 0:
			for i in 6:
				var a := time * 1.5 + i * TAU / 6
				Art.poly(podium, Art.star_pts(c + Vector2(cos(a) * 200, sin(a) * 30 - 10), 8, 3, 5, time), Color("ffcf6e"), ST.OUTLINE, 2.0))
	podium_ref = podium
	v.add_child(podium)
	var rows := stats.duplicate()
	rows.sort_custom(func(a, b):
		if (a.team == w) != (b.team == w):
			return a.team == w
		return a.place > b.place if a.place != 0 and b.place != 0 else a.place == 0)
	var place := 1
	for s in rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		var pl := Label.new()
		pl.text = "#%d" % place
		pl.custom_minimum_size = Vector2(48, 0)
		pl.add_theme_color_override("font_color", Color("ffcf6e") if place == 1 else Color("c9c0e8"))
		row.add_child(pl)
		var nm := Label.new()
		nm.text = String(s.name) + ("  (YOU)" if s.id == game.my_id else "")
		nm.custom_minimum_size = Vector2(220, 0)
		nm.add_theme_color_override("font_color", ST.slot_color(s.team))
		row.add_child(nm)
		var bk := Label.new()
		bk.text = ST.BOTS[s.kind].name
		bk.custom_minimum_size = Vector2(120, 0)
		bk.add_theme_font_size_override("font_size", 16)
		row.add_child(bk)
		var st := Label.new()
		st.text = "DMG %d   KO %d" % [int(s.dealt), int(s.kos)]
		st.add_theme_font_size_override("font_size", 16)
		row.add_child(st)
		v.add_child(row)
		place += 1
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 12)
	v.add_child(hb)
	if multiplayer.is_server():
		var again := Button.new()
		again.text = "REMATCH"
		again.pressed.connect(func(): Net.start_match())
		hb.add_child(again)
		var lobby := Button.new()
		lobby.text = "LOBBY"
		lobby.pressed.connect(func(): Net.back_to_lobby())
		hb.add_child(lobby)
	else:
		var waitl := Label.new()
		waitl.text = "Waiting for the host..."
		waitl.add_theme_font_size_override("font_size", 16)
		hb.add_child(waitl)
	var leave := Button.new()
	leave.text = "LEAVE"
	leave.pressed.connect(func(): Net.leave())
	hb.add_child(leave)
	panel.reset_size()


func show_disconnected(reason: String) -> void:
	if end_panel:
		end_panel.queue_free()
	var root: Control = top.get_parent()
	var panel := PanelContainer.new()
	end_panel = panel
	root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var t := Label.new()
	t.text = "CONNECTION LOST"
	t.add_theme_font_size_override("font_size", 34)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var l := Label.new()
	l.text = reason
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(440, 0)
	l.add_theme_font_size_override("font_size", 18)
	v.add_child(l)
	var b := Button.new()
	b.text = "BACK TO MENU"
	b.pressed.connect(func(): Net.leave())
	v.add_child(b)
	game.phase = Battle.Phase.OVER
