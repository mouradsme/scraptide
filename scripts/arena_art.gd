class_name ArenaArt
extends RefCounted
## Arena scenery: sky, distant silhouettes, terrain islands and the sea.


static func sky(ci: CanvasItem, r: Rect2, th: Dictionary, t: float, horizon: float) -> void:
	var c: Array = th.sky
	var mid_y := lerpf(r.position.y, horizon, 0.55)
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x, mid_y), Vector2(r.position.x, mid_y)]),
		PackedColorArray([c[0], c[0], c[1], c[1]]))
	ci.draw_polygon(PackedVector2Array([Vector2(r.position.x, mid_y), Vector2(r.end.x, mid_y), Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y)]),
		PackedColorArray([c[1], c[1], c[2], c[2]]))
	if th.stars:
		for i in 90:
			var h := hash(i * 7919)
			var p := Vector2(r.position.x + float(h % 1000) / 1000.0 * r.size.x, r.position.y + float((h / 1000) % 1000) / 1000.0 * (horizon - r.position.y) * 0.85)
			var tw := 0.5 + 0.5 * sin(t * (1.0 + (h % 7) * 0.3) + i)
			ci.draw_circle(p, 1.0 + (h % 3) * 0.6, Color(1, 1, 1, 0.25 + 0.55 * tw))
	var sp: Vector2 = th.sun_pos
	var sr: float = th.sun_r
	var sc: Color = th.sun
	for i in 5:
		ci.draw_circle(sp, sr * (1.0 + 0.35 * (5 - i)), Color(sc.r, sc.g, sc.b, 0.05 + 0.025 * i))
	if th.deco == "docks":
		# striped setting sun
		ci.draw_circle(sp, sr, sc)
		ci.draw_circle(sp + Vector2(0, sr * 0.2), sr * 0.85, sc.lerp(Color("ff7a59"), 0.35))
		for k in 5:
			var y := sp.y + sr * (0.15 + k * 0.18)
			var hh := 3.0 + k * 2.2
			ci.draw_rect(Rect2(sp.x - sr - 2, y, sr * 2 + 4, hh), c[2].lerp(c[1], 0.15))
	elif th.stars:
		ci.draw_circle(sp, sr, sc)
		ci.draw_circle(sp + Vector2(-18, -10), 12, sc.darkened(0.1))
		ci.draw_circle(sp + Vector2(16, 14), 8, sc.darkened(0.08))
		ci.draw_circle(sp + Vector2(20, -22), 5, sc.darkened(0.08))
	else:
		ci.draw_circle(sp, sr, sc)
	# clouds
	var ccol: Color = (c[2] as Color).lerp(Color.WHITE, 0.55)
	ccol.a = 0.55 if not th.stars else 0.18
	for i in 6:
		var h := hash(i * 104729 + 3)
		var speed := 6.0 + (h % 10)
		var w := r.size.x + 400.0
		var x := r.position.x - 200.0 + fposmod(float(h % 2000) + t * speed, w)
		var y := r.position.y + 60.0 + float((h / 7) % 300)
		var s := 0.7 + float(h % 5) * 0.15
		cloud(ci, Vector2(x, y), s, ccol)


static func cloud(ci: CanvasItem, p: Vector2, s: float, col: Color) -> void:
	var under := col.darkened(0.12)
	ci.draw_circle(p + Vector2(-38, 6) * s, 22 * s, under)
	ci.draw_circle(p + Vector2(34, 8) * s, 20 * s, under)
	ci.draw_circle(p + Vector2(-38, 0) * s, 22 * s, col)
	ci.draw_circle(p + Vector2(-8, -14) * s, 30 * s, col)
	ci.draw_circle(p + Vector2(26, -2) * s, 24 * s, col)
	ci.draw_rect(Rect2(p + Vector2(-38, 0) * s, Vector2(70, 22) * s), col)


## Silhouettes on the horizon.
static func far(ci: CanvasItem, r: Rect2, th: Dictionary, t: float, horizon: float) -> void:
	var c1: Color = th.far
	var c2: Color = th.far2
	# back hills
	var pts := PackedVector2Array([Vector2(r.position.x, horizon + 4)])
	var x := r.position.x
	while x <= r.end.x + 40:
		var y := horizon - 60 - sin(x * 0.004 + 1.3) * 45 - sin(x * 0.011) * 18
		pts.append(Vector2(x, y))
		x += 40
	pts.append(Vector2(r.end.x + 40, horizon + 4))
	ci.draw_colored_polygon(pts, c1)
	match th.deco:
		"docks":
			# cranes and a hulk of a ship
			for cx in [220.0, 1420.0]:
				var b := Vector2(cx, horizon)
				ci.draw_rect(Rect2(b + Vector2(-6, -230), Vector2(12, 230)), c2)
				ci.draw_rect(Rect2(b + Vector2(-90, -232), Vector2(180, 10)), c2)
				ci.draw_line(b + Vector2(-80, -222), b + Vector2(-80, -170 + sin(t * 0.7 + cx) * 6), c2, 2.0)
				ci.draw_rect(Rect2(b + Vector2(-88, -172 + sin(t * 0.7 + cx) * 6), Vector2(16, 12)), c2)
				for k in 6:
					ci.draw_line(b + Vector2(-6, -k * 38), b + Vector2(6, -k * 38 - 38), c1, 2.0)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(520, horizon), Vector2(560, horizon - 70), Vector2(1000, horizon - 82), Vector2(1060, horizon)]), c2)
			ci.draw_rect(Rect2(700, horizon - 130, 90, 52), c2)
			ci.draw_rect(Rect2(820, horizon - 160, 26, 80), c2)
			ci.draw_rect(Rect2(858, horizon - 140, 22, 60), c2)
			for k in 4:
				ci.draw_circle(Vector2(712 + k * 20, horizon - 110), 4, Color(1.0, 0.8, 0.4, 0.5 + 0.3 * sin(t * 2 + k)))
		"lanterns":
			for i in 7:
				var cx := 90.0 + i * 240.0
				var hgt := 120.0 + float(hash(i) % 120)
				var w := 46.0
				ci.draw_colored_polygon(PackedVector2Array([Vector2(cx - w, horizon), Vector2(cx - w * 0.4, horizon - hgt), Vector2(cx - w * 0.1, horizon - hgt - 30), Vector2(cx + w * 0.3, horizon - hgt + 10), Vector2(cx + w, horizon)]), c2)
				var glow := 0.5 + 0.5 * sin(t * 1.7 + i * 1.3)
				ci.draw_circle(Vector2(cx, horizon - hgt * 0.6), 9, Color(1.0, 0.75, 0.4, 0.15 + 0.2 * glow))
				ci.draw_circle(Vector2(cx, horizon - hgt * 0.6), 3.5, Color(1.0, 0.85, 0.55, 0.7))
		"scrap":
			# junk heaps and a magnet crane
			for i in 5:
				var cx := 120.0 + i * 340.0
				var w2 := 150.0 + float(hash(i * 13) % 90)
				var hh := 90.0 + float(hash(i * 7) % 80)
				var pts2 := PackedVector2Array([Vector2(cx - w2, horizon)])
				for k in 7:
					var u := float(k + 1) / 8.0
					pts2.append(Vector2(cx - w2 + u * w2 * 2.0, horizon - sin(u * PI) * hh + float(hash(i * 31 + k) % 18)))
				pts2.append(Vector2(cx + w2, horizon))
				ci.draw_colored_polygon(pts2, c2)
			var cb := Vector2(1250, horizon - 120)
			ci.draw_rect(Rect2(cb + Vector2(-8, -200), Vector2(16, 200)), c2)
			ci.draw_line(cb + Vector2(0, -196), cb + Vector2(-220, -150), c2, 10.0)
			var sway := sin(t * 0.6) * 10.0
			ci.draw_line(cb + Vector2(-210, -152), cb + Vector2(-210 + sway, -80), c2, 2.0)
			ci.draw_colored_polygon(Art.ellipse_pts(cb + Vector2(-210 + sway, -72), 26, 10), c2)
		"boiler":
			# chimneys with drifting smoke
			for i in 5:
				var cx := 140.0 + i * 330.0
				var hh := 260.0 + float(hash(i * 17) % 160)
				ci.draw_rect(Rect2(cx - 22, horizon - hh, 44, hh), c2)
				ci.draw_rect(Rect2(cx - 28, horizon - hh, 56, 12), c1)
				ci.draw_circle(Vector2(cx, horizon - hh * 0.5), 5, Color(1.0, 0.6, 0.3, 0.35 + 0.25 * sin(t * 2.0 + i)))
				for k in 4:
					var u := fmod(t * 0.12 + k * 0.25 + i * 0.13, 1.0)
					ci.draw_circle(Vector2(cx + u * 120.0, horizon - hh - 20 - u * 160.0), 16 + u * 40, Color(c1.r + 0.1, c1.g + 0.1, c1.b + 0.12, 0.45 * (1.0 - u)))
			ci.draw_rect(Rect2(r.position.x, horizon - 150, r.size.x, 150), c1)
			for i in 30:
				var wx := 40.0 + i * 55.0
				if hash(i) % 3 != 0:
					ci.draw_rect(Rect2(wx, horizon - 120 + (i % 2) * 40, 18, 14), Color(1.0, 0.75, 0.4, 0.25 + 0.2 * sin(t + i)))
		"spire":
			# floating rocks and a windmill
			for i in 4:
				var p := Vector2(180 + i * 400, horizon - 220 - (i % 2) * 90 + sin(t * 0.5 + i) * 6)
				ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-50, 0), p + Vector2(50, 0), p + Vector2(20, 40), p + Vector2(0, 70), p + Vector2(-25, 38)]), c2.lightened(0.1))
				ci.draw_rect(Rect2(p + Vector2(-50, -6), Vector2(100, 8)), c1.lightened(0.15))
			var wm := Vector2(1180, horizon - 90)
			ci.draw_colored_polygon(PackedVector2Array([wm + Vector2(-14, 90), wm + Vector2(-6, 0), wm + Vector2(6, 0), wm + Vector2(14, 90)]), c2)
			for k in 4:
				var a := t * 1.2 + k * PI / 2
				ci.draw_line(wm, wm + Vector2(cos(a), sin(a)) * 46, c2, 7.0)


static func water_back(ci: CanvasItem, r: Rect2, th: Dictionary, t: float, wy: float) -> void:
	var top: Color = th.water_top
	var deep: Color = th.water_deep
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var x := r.position.x
	var step := 32.0
	while x <= r.end.x + step:
		pts.append(Vector2(x, wy - 10 + sin(x * 0.012 + t * 1.1) * 5))
		cols.append(top.darkened(0.15))
		x += step
	var n := pts.size()
	for i in n:
		var p := pts[n - 1 - i]
		pts.append(Vector2(p.x, r.end.y))
		cols.append(deep)
	# draw as a strip of quads so the gradient works on every GPU
	for i in n - 1:
		ci.draw_polygon(PackedVector2Array([pts[i], pts[i + 1], pts[2 * n - 2 - i], pts[2 * n - 1 - i]]),
			PackedColorArray([cols[i], cols[i + 1], deep, deep]))
	# sun glints
	var g: Color = th.glint
	var sx: float = th.sun_pos.x
	for k in 9:
		var yy := wy + 14 + k * 11
		if yy > r.end.y:
			break
		var w := 90.0 - k * 7 + sin(t * 2.0 + k) * 14
		ci.draw_line(Vector2(sx - w * 0.5 + sin(t + k * 1.7) * 10, yy), Vector2(sx + w * 0.5 + sin(t + k * 1.7) * 10, yy), Color(g.r, g.g, g.b, 0.35 - k * 0.03), 3.0)


static func water_front(ci: CanvasItem, r: Rect2, th: Dictionary, t: float, wy: float) -> void:
	var top: Color = th.water_top
	var foam: Color = th.foam
	var line := PackedVector2Array()
	var x := r.position.x
	var step := 24.0
	while x <= r.end.x + step:
		line.append(Vector2(x, wy + sin(x * 0.018 - t * 1.6) * 6 + sin(x * 0.007 + t * 0.8) * 4))
		x += step
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		ci.draw_polygon(PackedVector2Array([a, b, Vector2(b.x, b.y + 46), Vector2(a.x, a.y + 46)]),
			PackedColorArray([Color(top.r, top.g, top.b, 0.75), Color(top.r, top.g, top.b, 0.75), Color(top.r, top.g, top.b, 0.0), Color(top.r, top.g, top.b, 0.0)]))
	ci.draw_polyline(line, ST.OUTLINE, 6.0, true)
	ci.draw_polyline(line, foam, 3.0, true)
	# foam caps
	for i in 18:
		var fx := fposmod(i * 97.0 + t * 30.0 * (1 + i % 3), r.size.x + 100) + r.position.x - 50
		var fy := wy + sin(fx * 0.018 - t * 1.6) * 6 + sin(fx * 0.007 + t * 0.8) * 4
		ci.draw_line(Vector2(fx - 10, fy + 9), Vector2(fx + 10, fy + 9), Color(foam.r, foam.g, foam.b, 0.45), 2.0)


# ------------------------------------------------------------------ terrain
## Pre-computed decoration for each island, built once per arena.
static func build_deco(map: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map.name)
	var out := []
	var deco: String = map.theme.deco
	for pi in map.polys.size():
		var pts: PackedVector2Array = map.polys[pi]
		# top surface span
		var top_y := INF
		var x0 := INF
		var x1 := -INF
		for p in pts:
			top_y = minf(top_y, p.y)
		for p in pts:
			if absf(p.y - top_y) < 1.0:
				x0 = minf(x0, p.x)
				x1 = maxf(x1, p.x)
		var w := x1 - x0
		# speckles inside
		for k in int(w / 22):
			var p := Vector2(rng.randf_range(x0, x1), rng.randf_range(top_y + 26, top_y + 200))
			if Geometry2D.is_point_in_polygon(p, pts):
				out.append({"k": "speck", "p": p, "s": rng.randf_range(2.0, 5.0), "v": rng.randf()})
		var items: Array = []
		match deco:
			"docks":
				items = ["bollard", "crate", "lamp", "bollard", "rope"]
			"lanterns":
				items = ["coral", "lantern", "shell", "coral", "kelp"]
			"spire":
				items = ["tuft", "flower", "tuft", "rock", "flag"]
			"scrap":
				items = ["tire", "barrel", "pipe", "tire", "rock"]
			"boiler":
				items = ["barrel", "valve", "lamp", "pipe", "valve"]
		var n := clampi(int(w / 110), 1, 4)
		for k in n:
			var x := lerpf(x0 + 26, x1 - 26, (k + 0.5) / n) + rng.randf_range(-20, 20)
			out.append({"k": items[rng.randi() % items.size()], "p": Vector2(x, top_y), "v": rng.randf(), "flip": rng.randf() < 0.5})
	return out


static func terrain(ci: CanvasItem, map: Dictionary, polys: Array, deco: Array, t: float) -> void:
	var th: Dictionary = map.theme
	var top_c: Color = th.rock_top
	var bot_c: Color = th.rock_bot
	for poly in polys:
		if poly.get("brk", false):
			continue
		var pts: PackedVector2Array = poly.pts
		var box: Rect2 = poly.box
		# drop shadow
		var sh := PackedVector2Array()
		for p in pts:
			sh.append(p + Vector2(8, 10))
		ci.draw_colored_polygon(sh, Color(0, 0, 0, 0.22))
		var cols := PackedColorArray()
		for p in pts:
			var u := clampf((p.y - box.position.y) / maxf(1.0, box.size.y), 0.0, 1.0)
			cols.append(top_c.lerp(bot_c, pow(u, 0.7)))
		ci.draw_polygon(pts, cols)
	for d in deco:
		if d.k == "speck":
			var col: Color = top_c.darkened(0.25) if d.v < 0.6 else top_c.lightened(0.15)
			col.a = 0.7
			ci.draw_circle(d.p, d.s, col)
	for poly in polys:
		if poly.get("brk", false):
			continue
		var pts: PackedVector2Array = poly.pts
		var ns: PackedVector2Array = poly.n
		var closed := pts.duplicate()
		closed.append(pts[0])
		ci.draw_polyline(closed, ST.OUTLINE, 4.0, true)
		# top caps (grass / plating / coral crust)
		for i in pts.size():
			if ns[i].y < -0.5:
				var a := pts[i]
				var b := pts[(i + 1) % pts.size()]
				ci.draw_line(a + Vector2(0, 5), b + Vector2(0, 5), ST.OUTLINE, 14.0, true)
				ci.draw_line(a + Vector2(0, 5), b + Vector2(0, 5), th.cap, 9.0, true)
				ci.draw_line(a + Vector2(2, 2), b + Vector2(-2, 2), th.cap_hi, 3.0, true)
		if th.deco == "docks":
			# rivets along the plating
			for i in pts.size():
				if ns[i].y < -0.5:
					var a := pts[i]
					var b := pts[(i + 1) % pts.size()]
					var L := a.distance_to(b)
					var k := 16.0
					while k < L - 8:
						ci.draw_circle(a.lerp(b, k / L) + Vector2(0, 5), 1.8, th.cap.darkened(0.45))
						k += 26.0
	for d in deco:
		if d.k != "speck":
			_deco(ci, d, th, t)


static func _deco(ci: CanvasItem, d: Dictionary, th: Dictionary, t: float) -> void:
	var p: Vector2 = d.p
	var o := ST.OUTLINE
	var f := -1.0 if d.get("flip", false) else 1.0
	match d.k:
		"bollard":
			Art.rrect(ci, Rect2(p + Vector2(-7, -16), Vector2(14, 16)), 4, Color("3d3a4f"), o, 2.5)
			Art.rrect(ci, Rect2(p + Vector2(-10, -20), Vector2(20, 6)), 3, Color("55506b"), o, 2.5)
		"crate":
			Art.rrect(ci, Rect2(p + Vector2(-14, -26), Vector2(28, 26)), 3, Color("b5794a"), o, 2.5)
			ci.draw_line(p + Vector2(-12, -24), p + Vector2(12, -2), Color("7d4f2c"), 3.0)
			ci.draw_line(p + Vector2(12, -24), p + Vector2(-12, -2), Color("7d4f2c"), 3.0)
		"lamp":
			ci.draw_line(p, p + Vector2(0, -52), o, 6.0)
			ci.draw_line(p, p + Vector2(0, -52), Color("4c4660"), 3.0)
			ci.draw_line(p + Vector2(0, -52), p + Vector2(10 * f, -52), o, 4.0)
			var glow := 0.75 + 0.25 * sin(t * 3.0 + p.x)
			ci.draw_circle(p + Vector2(12 * f, -48), 18, Color(1, 0.8, 0.45, 0.15 * glow))
			Art.circle(ci, p + Vector2(12 * f, -48), 5, Color(1, 0.86, 0.5), o, 2.0)
		"rope":
			ci.draw_arc(p + Vector2(0, -6), 9, 0, TAU, 14, o, 6.0)
			ci.draw_arc(p + Vector2(0, -6), 9, 0, TAU, 14, Color("d9b37a"), 3.0)
		"coral":
			var c: Color = th.cap
			ci.draw_line(p, p + Vector2(0, -28), o, 9.0, true)
			ci.draw_line(p + Vector2(0, -14), p + Vector2(10 * f, -28), o, 8.0, true)
			ci.draw_line(p + Vector2(0, -8), p + Vector2(-9 * f, -20), o, 8.0, true)
			ci.draw_line(p, p + Vector2(0, -28), c, 5.0, true)
			ci.draw_line(p + Vector2(0, -14), p + Vector2(10 * f, -28), c, 4.0, true)
			ci.draw_line(p + Vector2(0, -8), p + Vector2(-9 * f, -20), c, 4.0, true)
		"lantern":
			var sway := sin(t * 1.5 + p.x) * 4.0
			ci.draw_line(p, p + Vector2(0, -36), o, 4.0)
			ci.draw_line(p + Vector2(0, -36), p + Vector2(14 + sway, -36), o, 3.0)
			var lp := p + Vector2(14 + sway, -26)
			ci.draw_circle(lp, 22, Color(1, 0.7, 0.35, 0.18 + 0.08 * sin(t * 2 + p.x)))
			Art.rrect(ci, Rect2(lp + Vector2(-7, -9), Vector2(14, 18)), 5, Color("ffb85c"), o, 2.5)
			ci.draw_line(lp + Vector2(-7, 0), lp + Vector2(7, 0), Color("e0803a"), 2.0)
		"shell":
			Art.poly(ci, PackedVector2Array([p + Vector2(-10, 0), p + Vector2(-8, -10), p + Vector2(0, -14), p + Vector2(8, -10), p + Vector2(10, 0)]), Color("ffe3c9"), o, 2.5)
			ci.draw_line(p + Vector2(0, -13), p + Vector2(0, -1), Color("e0a888"), 2.0)
		"kelp":
			var pts := PackedVector2Array()
			for k in 7:
				pts.append(p + Vector2(sin(t * 1.4 + k * 0.8 + p.x) * 4.0 * k / 6.0, -k * 7.0))
			ci.draw_polyline(pts, o, 7.0, true)
			ci.draw_polyline(pts, Color("5fbf8f"), 4.0, true)
		"tuft":
			for k in 5:
				var a := -PI / 2 + (k - 2) * 0.32 + sin(t * 2.2 + p.x + k) * 0.08
				ci.draw_line(p + Vector2((k - 2) * 3, 2), p + Vector2((k - 2) * 3, 2) + Vector2(cos(a), sin(a)) * (12 + k % 2 * 5), th.cap.darkened(0.25), 3.0, true)
		"flower":
			var sway := sin(t * 2.0 + p.x) * 2.0
			ci.draw_line(p, p + Vector2(sway, -18), Color("4d8a3a"), 3.0, true)
			for k in 5:
				var a := TAU * k / 5 + t * 0.3
				ci.draw_circle(p + Vector2(sway, -20) + Vector2(cos(a), sin(a)) * 5, 3.5, Color("ffffff"))
			ci.draw_circle(p + Vector2(sway, -20), 3, Color("ffcf3e"))
		"rock":
			Art.poly(ci, PackedVector2Array([p + Vector2(-14, 0), p + Vector2(-9, -11), p + Vector2(3, -15), p + Vector2(13, -6), p + Vector2(15, 0)]), th.rock_top.darkened(0.1), o, 2.5)
		"tire":
			Art.poly(ci, Art.ellipse_pts(p + Vector2(0, -9), 16, 9, 18), Color("2e2a33"), o, 2.5)
			ci.draw_colored_polygon(Art.ellipse_pts(p + Vector2(0, -10), 7, 3.5, 12), Color("15121a"))
		"barrel":
			var bc := Color("c24a3a") if fmod(p.x, 3.0) < 1.5 else Color("3a7fc2")
			Art.rrect(ci, Rect2(p + Vector2(-11, -30), Vector2(22, 30)), 4, bc, o, 2.5)
			ci.draw_line(p + Vector2(-10, -20), p + Vector2(10, -20), bc.darkened(0.35), 3.0)
			ci.draw_line(p + Vector2(-10, -10), p + Vector2(10, -10), bc.darkened(0.35), 3.0)
		"pipe":
			ci.draw_line(p + Vector2(-20 * f, -2), p + Vector2(-20 * f, -26), o, 12.0)
			ci.draw_line(p + Vector2(-20 * f, -26), p + Vector2(14 * f, -26), o, 12.0)
			ci.draw_line(p + Vector2(-20 * f, -2), p + Vector2(-20 * f, -26), Color("8a8fa0"), 7.0)
			ci.draw_line(p + Vector2(-20 * f, -26), p + Vector2(14 * f, -26), Color("8a8fa0"), 7.0)
			if th.deco == "boiler":
				var k := fmod(t * 0.7 + p.x * 0.01, 1.0)
				ci.draw_circle(p + Vector2(16 * f + k * 10 * f, -30 - k * 30), 4 + k * 8, Color(1, 1, 1, 0.3 * (1.0 - k)))
		"valve":
			ci.draw_line(p, p + Vector2(0, -18), o, 8.0)
			ci.draw_line(p, p + Vector2(0, -18), Color("8a8fa0"), 4.0)
			var spin := t * 0.8 + p.x
			Art.circle(ci, p + Vector2(0, -22), 9, Color("d94a3a"), o, 2.5)
			for k2 in 3:
				var a2 := spin + k2 * TAU / 3.0
				ci.draw_line(p + Vector2(0, -22), p + Vector2(0, -22) + Vector2(cos(a2), sin(a2)) * 8, o, 2.0)
		"flag":
			ci.draw_line(p, p + Vector2(0, -44), o, 5.0)
			ci.draw_line(p, p + Vector2(0, -44), Color("e8e1d6"), 2.5)
			var wv := sin(t * 5.0 + p.x) * 3.0
			Art.poly(ci, PackedVector2Array([p + Vector2(1, -44), p + Vector2(24, -40 + wv), p + Vector2(1, -32)]), Color("ff5d5d"), o, 2.0)


static func rifts(ci: CanvasItem, t: float, wy: float) -> void:
	for side in [0.0, ST.ARENA.x]:
		var dir := 1.0 if side == 0.0 else -1.0
		for k in 6:
			var w := 4.0 + k * 7.0
			var a := 0.16 - k * 0.022
			ci.draw_rect(Rect2(side - (w if dir < 0 else 0.0), 0, w, wy), Color(0.3, 1.0, 0.95, a))
		for k in 7:
			var y := fposmod(k * 130.0 - t * 90.0, wy)
			var x: float = side + dir * 10
			ci.draw_polyline(PackedVector2Array([Vector2(x, y), Vector2(x + dir * 10, y + 12), Vector2(x, y + 24)]), Color(0.7, 1.0, 1.0, 0.6), 3.0, true)
		ci.draw_line(Vector2(side, 0), Vector2(side, wy), Color(0.75, 1.0, 1.0, 0.85), 3.0)


# ------------------------------------------------------------------ breakables
static func material_color(kind: String, th: Dictionary) -> Color:
	match kind:
		"crate":
			return Color("b5794a")
		"plank":
			return Color("a8743f")
		"glass":
			return Color("bff3ff")
		"steel":
			return Color("8a90a6")
	return th.rock_top


static func breakable(ci: CanvasItem, poly: Dictionary, th: Dictionary) -> void:
	var r: Rect2 = poly.rect
	var k := clampf(poly.hp / maxf(1.0, poly.max), 0.0, 1.0)
	var o := ST.OUTLINE
	var h := hash(int(r.position.x * 7.0 + r.position.y * 13.0))
	match poly.kind:
		"crate":
			var c := Color("b5794a").darkened((1.0 - k) * 0.25)
			Art.rrect(ci, r, 4, c, o, 3.0)
			ci.draw_rect(Rect2(r.position + Vector2(4, 4), Vector2(r.size.x - 8, 5)), c.lightened(0.18))
			ci.draw_line(r.position + Vector2(6, 6), r.end - Vector2(6, 6), c.darkened(0.3), 4.0)
			ci.draw_line(Vector2(r.end.x - 6, r.position.y + 6), Vector2(r.position.x + 6, r.end.y - 6), c.darkened(0.3), 4.0)
			Art.rrect(ci, r.grow(-5), 2, Color(0, 0, 0, 0), c.darkened(0.35), 2.0)
			for cn in [r.position + Vector2(5, 5), Vector2(r.end.x - 5, r.position.y + 5), r.end - Vector2(5, 5), Vector2(r.position.x + 5, r.end.y - 5)]:
				ci.draw_circle(cn, 1.8, Color("3a2a24"))
		"plank":
			var c2 := Color("a8743f").darkened((1.0 - k) * 0.25)
			Art.rrect(ci, r, 3, c2, o, 2.5)
			ci.draw_line(r.position + Vector2(5, r.size.y * 0.45), Vector2(r.end.x - 5, r.position.y + r.size.y * 0.45), c2.darkened(0.25), 2.0)
			ci.draw_circle(r.position + Vector2(6, r.size.y * 0.5), 2.0, Color("3a2a24"))
			ci.draw_circle(Vector2(r.end.x - 6, r.position.y + r.size.y * 0.5), 2.0, Color("3a2a24"))
		"glass":
			ci.draw_rect(r, Color(0.7, 0.95, 1.0, 0.35 + 0.15 * k))
			ci.draw_line(r.position + Vector2(6, r.size.y - 4), r.position + Vector2(18, 4), Color(1, 1, 1, 0.7), 2.0)
			ci.draw_line(r.position + Vector2(16, r.size.y - 4), r.position + Vector2(26, 4), Color(1, 1, 1, 0.45), 2.0)
			Art.rrect(ci, r, 2, Color(0, 0, 0, 0), Color("2d6f8f"), 3.0)
		"steel":
			var c3 := Color("8a90a6").darkened((1.0 - k) * 0.2)
			Art.rrect(ci, r, 5, c3, o, 3.0)
			Art.rrect(ci, r.grow(-7), 3, c3.darkened(0.12), Color(0, 0, 0, 0), 0)
			ci.draw_rect(Rect2(r.position + Vector2(5, 4), Vector2(r.size.x - 10, 4)), c3.lightened(0.25))
			for cn in [r.position + Vector2(6, 6), Vector2(r.end.x - 6, r.position.y + 6), r.end - Vector2(6, 6), Vector2(r.position.x + 6, r.end.y - 6)]:
				Art.circle(ci, cn, 2.6, c3.lightened(0.3), o, 1.5)
	# cracks as it gets hurt
	if k < 0.75:
		var n := 1 if k > 0.4 else 3
		for i in n:
			var hh := hash(h + i * 97)
			var a := r.position + Vector2(float(hh % 100) / 100.0 * r.size.x, 2)
			var pts := PackedVector2Array([a])
			var cur := a
			for s in 3:
				cur += Vector2(float((hh >> (s * 3)) % 13) - 6.0, r.size.y / 3.0)
				cur.x = clampf(cur.x, r.position.x + 2, r.end.x - 2)
				pts.append(cur)
			ci.draw_polyline(pts, Color(0.1, 0.08, 0.15, 0.85), 2.0, true)
