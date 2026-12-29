extends Control
## Title screen, garage (bot select), join browser and lobby.

var state := "title"
var bg: Control
var screens := {}
var status_lbl: Label
var name_edit: LineEdit
var join_edit: LineEdit
var host_list: VBoxContainer
var lobby_list: VBoxContainer
var lobby_title: Label
var lobby_code: Label
var start_btn: Button
var add_btn: Button
var map_prev: Control
var map_lbl: Label
var time_lbl: Label
var ff_btn: Button
var host_only: Array = []
var garage_cards: Array = []
var garage_return := "title"
var time := 0.0
var _bg_map: Dictionary
var _bg_polys: Array = []
var _bg_deco: Array = []
var _map_cache := {}


func _ready() -> void:
	theme = ST.ui_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_map = ST.get_map(0)
	_bg_polys = Sim.new(0).polys
	_bg_deco = ArenaArt.build_deco(_bg_map)
	bg = Control.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.draw.connect(_draw_bg)
	add_child(bg)
	_build_title()
	_build_garage()
	_build_join()
	_build_lobby()
	status_lbl = Label.new()
	status_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	status_lbl.offset_top = -44
	status_lbl.offset_bottom = -12
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_lbl.add_theme_font_size_override("font_size", 17)
	add_child(status_lbl)
	Net.players_changed.connect(_refresh_lobby)
	Net.status.connect(_on_status)
	Net.connected_ok.connect(func(): _set_state("lobby"))
	Net.session_ended.connect(func(reason: String):
		_set_state("title")
		_on_status(reason, true))
	Net.hosts_changed.connect(_refresh_hosts)
	if Net.players.size() > 0 and (Net.is_online() or Net.practice):
		_set_state("lobby")
	else:
		_set_state("title")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--menu="):
			_set_state(arg.trim_prefix("--menu="))
	if Net.last_end_reason != "":
		_on_status(Net.last_end_reason, true)
		Net.last_end_reason = ""


func _process(delta: float) -> void:
	time += delta
	bg.queue_redraw()
	if map_prev:
		map_prev.queue_redraw()
	for c in garage_cards:
		c.queue_redraw()
	if lobby_list and state == "lobby":
		for row in lobby_list.get_children():
			if row.get_child_count() > 0:
				row.get_child(0).queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if state == "garage":
			_set_state(garage_return)
		elif state == "lobby" or state == "join":
			Net.leave(false)
			_set_state("title")
		else:
			get_tree().quit()


func _on_status(msg: String, is_error: bool) -> void:
	status_lbl.text = msg
	status_lbl.add_theme_color_override("font_color", Color("ff9a9a") if is_error else Color("c9f7d9"))


func _set_state(s: String) -> void:
	state = s
	for k in screens:
		screens[k].visible = k == s
	Net.scanning = s == "join"
	if s == "lobby":
		_refresh_lobby()
	if s == "join":
		_refresh_hosts()
	if s == "garage":
		for c in garage_cards:
			c.queue_redraw()


# ------------------------------------------------------------------ helpers
func _screen(name: String) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	screens[name] = c
	return c


func _btn(text: String, f: Callable, min_w: float = 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 52)
	b.pressed.connect(func():
		Sfx.play("click", 0.0)
		f.call())
	return b


func _label(text: String, size: int = 20, col: Color = Color("fff4e0")) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


# ------------------------------------------------------------------ title
func _build_title() -> void:
	var s := _screen("title")
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	box.offset_left = 48
	box.offset_right = 520
	box.offset_top = 26
	box.offset_bottom = -50
	box.add_theme_constant_override("separation", 12)
	s.add_child(box)
	var logo := Control.new()
	logo.custom_minimum_size = Vector2(470, 150)
	logo.draw.connect(func(): _draw_logo(logo))
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(logo)
	var nrow := HBoxContainer.new()
	nrow.add_theme_constant_override("separation", 10)
	nrow.add_child(_label("NAME", 18, Color("ffcf6e")))
	name_edit = LineEdit.new()
	name_edit.text = Net.local_name
	name_edit.max_length = 14
	name_edit.custom_minimum_size = Vector2(250, 46)
	name_edit.text_changed.connect(func(t: String): Net.local_name = t.strip_edges() if t.strip_edges() != "" else "Player")
	nrow.add_child(name_edit)
	box.add_child(nrow)
	var quick := _btn("QUICK BATTLE  vs 3 CPU", func():
		Net.start_practice()
		Net.add_ai_bot()
		Net.add_ai_bot()
		_set_state("lobby"), 400)
	quick.add_theme_font_size_override("font_size", 24)
	box.add_child(quick)
	box.add_child(_btn("HOST ONLINE", func():
		if Net.host_game() == OK:
			_set_state("lobby"), 400))
	box.add_child(_btn("JOIN GAME", func(): _set_state("join"), 400))
	box.add_child(_btn("GARAGE  (PICK YOUR BOT)", func():
		garage_return = "title"
		_set_state("garage"), 400))
	if not OS.has_feature("mobile"):
		box.add_child(_btn("QUIT", func(): get_tree().quit(), 400))
	var ver := _label("v%s  ·  host-authoritative LAN / online play" % ST.VERSION, 14, Color("b7acd9"))
	box.add_child(ver)


func _draw_logo(c: Control) -> void:
	var f := ST.font()
	var word := "SCRAPTIDE"
	var size := 76
	var x := 6.0
	for i in word.length():
		var ch := word[i]
		var w := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var y := 86.0 + sin(time * 2.2 + i * 0.6) * 4.0
		var col := Color("ffcf6e").lerp(Color("ff7a3c"), float(i) / word.length())
		c.draw_string_outline(f, Vector2(x + 3, y + 6), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 14, ST.OUTLINE)
		c.draw_string_outline(f, Vector2(x, y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 12, ST.OUTLINE)
		c.draw_string(f, Vector2(x, y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
		x += w - 2
	# wave underline
	var pts := PackedVector2Array()
	for i in 40:
		pts.append(Vector2(8 + i * 11.0, 108 + sin(i * 0.6 - time * 3.0) * 4))
	c.draw_polyline(pts, ST.OUTLINE, 9.0, true)
	c.draw_polyline(pts, Color("4fd8d0"), 4.5, true)
	Art.text(c, Vector2(10, 140), "SIMULTANEOUS ARTILLERY BRAWL", 18, Color("fff4e0"), 6, HORIZONTAL_ALIGNMENT_LEFT)


# ------------------------------------------------------------------ background
func _draw_bg() -> void:
	var vs := bg.size
	var sc := maxf(vs.x / 1600.0, vs.y / 900.0)
	var off := (vs - Vector2(1600, 900) * sc) * 0.5
	bg.draw_set_transform(off, 0.0, Vector2(sc, sc))
	var r := Rect2(-200, -200, 2000, 1300)
	var th: Dictionary = _bg_map.theme
	ArenaArt.sky(bg, r, th, time, _bg_map.water)
	ArenaArt.far(bg, r, th, time, _bg_map.water)
	ArenaArt.water_back(bg, r, th, time, _bg_map.water)
	ArenaArt.terrain(bg, _bg_map, _bg_polys, _bg_deco, time)
	for poly in _bg_polys:
		if poly.brk:
			ArenaArt.breakable(bg, poly, th)
	# a showcase bot on the right island, practising its aim
	var kind := Net.local_bot
	var bp := Vector2(1315, 576 - absf(sin(time * 1.6)) * 10.0)
	var aim := Vector2(-cos(time * 0.7) * 0.8 - 0.2, -0.6)
	bg.draw_colored_polygon(Art.ellipse_pts(Vector2(1315, 600), 30, 6), Color(0, 0, 0, 0.3))
	var base := Transform2D(0.0, Vector2(sc, sc), 0.0, off)
	Art.bot(bg, kind, bp, aim, time, {"scale": 1.25, "base": base})
	if state == "title":
		Art.text(bg, Vector2(1315, 470), ST.BOTS[kind].name, 34, ST.BOTS[kind].color, 8)
		Art.text(bg, Vector2(1315, 500), ST.BOTS[kind].role, 18, Color("fff4e0"), 6)
	# a CPU rival on the left
	Art.bot(bg, "lodestar" if kind != "lodestar" else "wisp", Vector2(290, 576), Vector2(0.8, -0.5), time + 3.0, {"scale": 1.0, "base": base})
	ArenaArt.water_front(bg, r, th, time, _bg_map.water)
	bg.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if state != "title":
		bg.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.05, 0.03, 0.12, 0.45))


# ------------------------------------------------------------------ garage
func _build_garage() -> void:
	var s := _screen("garage")
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 30
	v.offset_right = -30
	v.offset_top = 20
	v.offset_bottom = -54
	v.add_theme_constant_override("separation", 12)
	s.add_child(v)
	var head := HBoxContainer.new()
	head.add_child(_label("GARAGE", 40, Color("ffcf6e")))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	head.add_child(_btn("DONE", func(): _set_state(garage_return), 160))
	v.add_child(head)
	v.add_child(_label("Tap a bot to drive it. Every bot has HOP, POP ROCKET and two specials with cooldowns.", 17))
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.6
	left.add_theme_constant_override("separation", 6)
	row.add_child(left)
	for group in [["TANKS", "tank"], ["ALIEN CRAFT", "craft"]]:
		left.add_child(_label(group[0], 18, Color("ffcf6e")))
		var grid := GridContainer.new()
		grid.columns = 4
		grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		left.add_child(grid)
		for kind in ST.BOT_IDS:
			if ST.BOTS[kind].frame != group[1]:
				continue
			var tile := Control.new()
			tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tile.size_flags_vertical = Control.SIZE_EXPAND_FILL
			tile.custom_minimum_size = Vector2(120, 108)
			tile.mouse_filter = Control.MOUSE_FILTER_STOP
			tile.draw.connect(func(): _draw_bot_tile(tile, kind))
			tile.gui_input.connect(func(e: InputEvent):
				if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
					Net.set_local_bot(kind)
					Sfx.play("lock", 0.0))
			grid.add_child(tile)
			garage_cards.append(tile)
	var card := Control.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(380, 380)
	card.draw.connect(func(): _draw_bot_card(card, Net.local_bot))
	row.add_child(card)
	garage_cards.append(card)


func _draw_bot_tile(c: Control, kind: String) -> void:
	var d: Dictionary = ST.BOTS[kind]
	var sel := Net.local_bot == kind
	var r := Rect2(Vector2.ZERO, c.size)
	var col: Color = d.color
	Art.rrect(c, Rect2(r.position + Vector2(0, 4), r.size), 14, Color(0, 0, 0, 0.35), Color(0, 0, 0, 0), 0)
	Art.rrect(c, r, 14, col.darkened(0.62) if sel else Color(0.09, 0.06, 0.2, 0.92), Color("ffcf6e") if sel else ST.OUTLINE, 4.0 if sel else 3.0)
	c.draw_colored_polygon(Art.ellipse_pts(Vector2(r.size.x * 0.5, r.size.y - 34), r.size.x * 0.3, 6), Color(0, 0, 0, 0.3))
	var hop := absf(sin(time * 3.0)) * 6.0 if sel else 0.0
	var scl := minf(1.15, minf(r.size.x / 90.0, (r.size.y - 30) / 70.0))
	Art.bot(c, kind, Vector2(r.size.x * 0.5, r.size.y * 0.5 - 8 - hop), Vector2(cos(time * 1.1 + kind.length()), -0.45), time + kind.length(), {"scale": scl})
	Art.text(c, Vector2(r.size.x * 0.5, r.size.y - 10), d.name, 17, col if not sel else Color("ffcf6e"), 5)


func _draw_bot_card(c: Control, kind: String) -> void:
	var d: Dictionary = ST.BOTS[kind]
	var sel := Net.local_bot == kind
	var r := Rect2(Vector2.ZERO, c.size)
	var col: Color = d.color
	Art.rrect(c, Rect2(r.position + Vector2(0, 6), r.size), 20, Color(0, 0, 0, 0.35), Color(0, 0, 0, 0), 0)
	Art.rrect(c, r, 20, Color(0.09, 0.06, 0.2, 0.92), Color("ffcf6e") if sel else ST.OUTLINE, 5.0 if sel else 3.0)
	# portrait stage
	var stage := Rect2(r.position + Vector2(10, 10), Vector2(r.size.x - 20, minf(170, r.size.y * 0.38)))
	c.draw_colored_polygon(Art.rrect_pts(stage, 14), col.darkened(0.6))
	c.draw_colored_polygon(Art.ellipse_pts(stage.get_center() + Vector2(0, stage.size.y * 0.33), stage.size.x * 0.3, 10), col.darkened(0.75))
	var hop := absf(sin(time * 3.0)) * 8.0 if sel else 0.0
	Art.bot(c, kind, stage.get_center() + Vector2(0, 8 - hop), Vector2(cos(time * 1.3), -0.5), time + kind.length(), {"scale": minf(2.0, stage.size.y / 70.0)})
	var y := stage.end.y + 34
	Art.text(c, Vector2(r.size.x * 0.5, y), d.name, 28, col, 7)
	Art.text(c, Vector2(r.size.x * 0.5, y + 22), d.role, 15, Color("d8cff5"), 4)
	y += 40
	var stats := [["HP", d.hp / 150.0, str(d.hp)], ["WEIGHT", d.weight / 1.7, "%.1f" % d.weight], ["ACCURACY", d.accuracy, "%d%%" % int(d.accuracy * 100)], ["JUMP", d.jump / 1.25, "x%.2f" % d.jump]]
	for s in stats:
		c.draw_string(ST.font(), Vector2(16, y + 12), s[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("b7acd9"))
		var bar := Rect2(100, y, r.size.x - 160, 13)
		Art.rrect(c, bar, 6, Color("2a2140"), ST.OUTLINE, 2.0)
		c.draw_colored_polygon(Art.rrect_pts(Rect2(bar.position + Vector2(2, 2), Vector2((bar.size.x - 4) * clampf(s[1], 0.05, 1.0), 9)), 4), col)
		c.draw_string(ST.font(), Vector2(bar.end.x + 6, y + 12), s[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("fff4e0"))
		y += 22
	y += 6
	for w in d.specials:
		var wd: Dictionary = ST.WEAPONS[w]
		Art.circle(c, Vector2(30, y + 12), 14, col.darkened(0.15), ST.OUTLINE, 2.5)
		Art.icon(c, w, Vector2(30, y + 12), 8.0, Color.WHITE)
		c.draw_string(ST.font(), Vector2(52, y + 8), "%s  (%d turn cd)" % [wd.name, wd.cd], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 60, 14, Color("ffcf6e"))
		var lines := _wrap(wd.desc, r.size.x - 64, 12)
		for i in lines.size():
			c.draw_string(ST.font(), Vector2(52, y + 24 + i * 14), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("e8e0ff"))
		y += 30 + lines.size() * 14
	if sel:
		Art.text(c, Vector2(r.size.x * 0.5, r.size.y - 14), "SELECTED", 18, Color("ffcf6e"), 6)


func _wrap(text: String, width: float, size: int) -> Array:
	var out := []
	var line := ""
	for word in text.split(" "):
		var t := word if line == "" else line + " " + word
		if ST.font().get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and line != "":
			out.append(line)
			line = word
		else:
			line = t
	if line != "":
		out.append(line)
	return out


# ------------------------------------------------------------------ join
func _build_join() -> void:
	var s := _screen("join")
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(640, 470)
	panel.position = Vector2(-320, -260)
	s.add_child(panel)
	s.resized.connect(func(): panel.position = (s.size - panel.size) * 0.5 - Vector2(0, 16))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	v.add_child(_label("JOIN A GAME", 34, Color("ffcf6e")))
	v.add_child(_label("Games on your Wi-Fi show up here by themselves:", 16))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 200)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	host_list = VBoxContainer.new()
	host_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_list.add_theme_constant_override("separation", 8)
	scroll.add_child(host_list)
	v.add_child(_label("Or type the host's room code or IP:", 16))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	join_edit = LineEdit.new()
	join_edit.placeholder_text = "ABCD-EFG  or  192.168.1.20"
	join_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_edit.custom_minimum_size = Vector2(0, 50)
	join_edit.text_submitted.connect(func(t: String): Net.join_game(t))
	row.add_child(join_edit)
	row.add_child(_btn("JOIN", func(): Net.join_game(join_edit.text), 120))
	v.add_child(row)
	v.add_child(_btn("BACK", func():
		Net.leave(false)
		_set_state("title")))


func _refresh_hosts() -> void:
	if host_list == null:
		return
	for c in host_list.get_children():
		c.queue_free()
	if Net.found.is_empty():
		var l := _label("Looking for games on this network...", 17, Color("b7acd9"))
		host_list.add_child(l)
		return
	for k in Net.found:
		var h: Dictionary = Net.found[k]
		var mname: String = ST.get_map(int(h.get("map", 0))).name
		var txt := "%s   %d/%d   %s" % [h.name, h.players, h.max, mname]
		if h.in_game:
			txt += "   (in a match)"
		elif not h.same:
			txt += "   (different version)"
		var b := _btn(txt, func(): Net.join_game("%s:%d" % [h.ip, h.port]))
		b.disabled = h.in_game or not h.same or h.players >= h.max
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		host_list.add_child(b)


# ------------------------------------------------------------------ lobby
func _build_lobby() -> void:
	var s := _screen("lobby")
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 24
	h.offset_right = -24
	h.offset_top = 20
	h.offset_bottom = -50
	h.add_theme_constant_override("separation", 18)
	s.add_child(h)
	var left := PanelContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.35
	h.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	left.add_child(lv)
	lobby_title = _label("LOBBY", 34, Color("ffcf6e"))
	lv.add_child(lobby_title)
	lobby_code = _label("", 17, Color("c9f7d9"))
	lobby_code.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lv.add_child(lobby_code)
	lobby_list = VBoxContainer.new()
	lobby_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lobby_list.add_theme_constant_override("separation", 8)
	lv.add_child(lobby_list)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 10)
	add_btn = _btn("+ ADD CPU", func(): Net.add_ai_bot(), 150)
	brow.add_child(add_btn)
	brow.add_child(_btn("MY BOT", func():
		garage_return = "lobby"
		_set_state("garage"), 130))
	brow.add_child(_btn("LEAVE", func():
		Net.leave(false)
		_set_state("title"), 120))
	lv.add_child(brow)

	var right := PanelContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right.add_child(rv)
	rv.add_child(_label("ARENA", 22, Color("ffcf6e")))
	map_prev = Control.new()
	map_prev.custom_minimum_size = Vector2(320, 170)
	map_prev.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_prev.draw.connect(_draw_map_prev)
	rv.add_child(map_prev)
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 8)
	var mp := _btn("<", func(): Net.cycle_level(-1), 52)
	var mn := _btn(">", func(): Net.cycle_level(1), 52)
	map_lbl = _label("", 20)
	map_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mrow.add_child(mp)
	mrow.add_child(map_lbl)
	mrow.add_child(mn)
	rv.add_child(mrow)
	host_only.append_array([mp, mn, add_btn])
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 8)
	var tp := _btn("-", func(): Net.cycle_plan_time(-1), 52)
	var tn := _btn("+", func(): Net.cycle_plan_time(1), 52)
	time_lbl = _label("", 18)
	time_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trow.add_child(tp)
	trow.add_child(time_lbl)
	trow.add_child(tn)
	rv.add_child(trow)
	host_only.append_array([tp, tn])
	var team_row := HBoxContainer.new()
	team_row.add_theme_constant_override("separation", 8)
	team_row.add_child(_label("TEAMS", 16, Color("ffcf6e")))
	for n in [0, 2, 3]:
		var b := _btn("FFA" if n == 0 else "%d TEAMS" % n, func(): Net.preset_teams(n))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 17)
		team_row.add_child(b)
		host_only.append(b)
	rv.add_child(team_row)
	ff_btn = _btn("FRIENDLY FIRE: OFF", func(): Net.set_friendly_fire(not Net.friendly_fire))
	ff_btn.add_theme_font_size_override("font_size", 17)
	rv.add_child(ff_btn)
	host_only.append(ff_btn)
	start_btn = _btn("START BATTLE", func(): Net.start_match())
	start_btn.custom_minimum_size = Vector2(0, 64)
	start_btn.add_theme_font_size_override("font_size", 26)
	rv.add_child(start_btn)


func _draw_map_prev() -> void:
	var c := map_prev
	var m := ST.get_map(Net.level)
	if not _map_cache.has(Net.level):
		_map_cache[Net.level] = {"polys": Sim.new(Net.level).polys, "deco": ArenaArt.build_deco(m)}
	var cache: Dictionary = _map_cache[Net.level]
	var vs := c.size
	var sc := minf(vs.x / 1600.0, vs.y / 900.0)
	var off := (vs - Vector2(1600, 900) * sc) * 0.5
	c.draw_set_transform(off, 0.0, Vector2(sc, sc))
	var r := Rect2(0, 0, 1600, 900)
	var hz: float = m.get("horizon", m.water)
	ArenaArt.sky(c, r, m.theme, time, hz)
	ArenaArt.far(c, r, m.theme, time, hz)
	ArenaArt.water_back(c, r, m.theme, time, m.water)
	ArenaArt.terrain(c, m, cache.polys, cache.deco, time)
	for poly in cache.polys:
		if poly.brk:
			ArenaArt.breakable(c, poly, m.theme)
	if m.wrap:
		ArenaArt.rifts(c, time, minf(m.water, m.get("floor", m.water)))
	ArenaArt.water_front(c, r, m.theme, time, m.water)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	c.draw_rect(Rect2(off, Vector2(1600, 900) * sc), ST.OUTLINE, false, 4.0)


func _refresh_lobby() -> void:
	if lobby_list == null:
		return
	var is_host := multiplayer.is_server()
	for c in lobby_list.get_children():
		c.queue_free()
	if Net.practice:
		lobby_title.text = "QUICK BATTLE"
		lobby_code.text = "Offline practice against the computer. Add or remove CPU bots, pick an arena, then start."
	elif is_host:
		lobby_title.text = "YOUR LOBBY"
		var ip := Net.lan_ip()
		lobby_code.text = "Room code  %s     (IP %s)\nPlayers on the same Wi-Fi see this game in JOIN. Fill empty seats with CPU bots." % [Net.make_code(ip), ip]
	else:
		lobby_title.text = "LOBBY"
		lobby_code.text = "Connected. The host picks the arena and starts the battle."
	var ids: Array = Net.players.keys()
	ids.sort_custom(func(a, b): return Net.players[a].slot < Net.players[b].slot)
	for id in ids:
		var p: Dictionary = Net.players[id]
		lobby_list.add_child(_player_row(id, p, is_host))
	for i in ST.MAX_PLAYERS - ids.size():
		var empty := _label("  empty seat", 17, Color("6e6690"))
		empty.custom_minimum_size = Vector2(0, 56)
		lobby_list.add_child(empty)
	var m := ST.get_map(Net.level)
	map_lbl.text = m.name
	map_prev.tooltip_text = m.blurb
	time_lbl.text = "PLAN TIME  %ds" % Net.plan_time
	ff_btn.text = "FRIENDLY FIRE: " + ("ON" if Net.friendly_fire else "OFF")
	ff_btn.tooltip_text = "Whether teammates can hurt each other"
	for b in host_only:
		b.disabled = not is_host
	add_btn.disabled = not is_host or Net.is_full()
	start_btn.visible = is_host
	start_btn.disabled = not Net.can_start()
	start_btn.text = "START BATTLE" if Net.can_start() else Net.start_reason()


func _player_row(id: int, p: Dictionary, is_host: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(300, 56)
	pic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var me := id == multiplayer.get_unique_id()
	pic.draw.connect(func():
		var sc := ST.slot_color(int(p.get("team", p.slot)))
		var r := Rect2(Vector2.ZERO, pic.size)
		Art.rrect(pic, r, 12, Color(0.13, 0.09, 0.27, 0.95), ST.OUTLINE, 3.0)
		pic.draw_colored_polygon(Art.rrect_pts(Rect2(3, 3, 8, r.size.y - 6), 4), sc)
		Art.circle(pic, Vector2(42, r.size.y * 0.5), 23, sc.darkened(0.55), ST.OUTLINE, 2.5)
		Art.bot(pic, p.bot, Vector2(42, r.size.y * 0.5 + 2), Vector2(1, -0.3), time, {"scale": 0.58})
		var label: String = String(p.name) + ("  (YOU)" if me else "") + ("  CPU" if p.ai else "")
		if not Net.is_ffa():
			label = "TEAM %s  ·  %s" % [ST.TEAM_NAMES[int(p.get("team", 0))], label]
		pic.draw_string_outline(ST.font(), Vector2(76, 25), label, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 84, 19, 5, ST.OUTLINE)
		pic.draw_string(ST.font(), Vector2(76, 25), label, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 84, 19, sc)
		pic.draw_string(ST.font(), Vector2(76, 46), ST.BOTS[p.bot].name + "  ·  " + ST.BOTS[p.bot].role, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 84, 14, Color("d8cff5")))
	row.add_child(pic)
	if is_host or me:
		var tb := _btn(ST.TEAM_NAMES[int(p.get("team", p.slot))], func(): Net.cycle_team(id), 52)
		tb.tooltip_text = "Change team"
		var tcol := ST.slot_color(int(p.get("team", p.slot)))
		tb.add_theme_color_override("font_color", tcol)
		tb.add_theme_color_override("font_hover_color", tcol.lightened(0.3))
		row.add_child(tb)
	if is_host and p.ai:
		row.add_child(_btn("BOT", func(): Net.cycle_ai_bot(id), 70))
		row.add_child(_btn("X", func(): Net.remove_player(id), 52))
	elif is_host and id != 1:
		row.add_child(_btn("KICK", func(): Net.remove_player(id), 80))
	return row
