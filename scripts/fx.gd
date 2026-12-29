class_name Fx
extends Node2D
## Particles, flashes, rings and floating numbers, all drawn by hand.

var parts: Array = [] # {p, v, life, max, size, col, kind, g, drag, rot}
var rings: Array = [] # {p, r0, r1, life, max, col, w}
var lines: Array = [] # {a, b, life, max, col, w}
var texts: Array = [] # {p, s, col, life, max, size}
var flashes: Array = [] # {p, r, life, max, col}
var shake := 0.0
var time := 0.0


func _process(delta: float) -> void:
	time += delta
	shake = maxf(0.0, shake - delta * 30.0)
	for e in parts:
		e.life -= delta
		e.v.y += e.g * delta
		e.v *= pow(e.drag, delta)
		e.p += e.v * delta
		e.rot += e.get("spin", 0.0) * delta
	parts = parts.filter(func(e): return e.life > 0.0)
	for e in rings:
		e.life -= delta
	rings = rings.filter(func(e): return e.life > 0.0)
	for e in lines:
		e.life -= delta
	lines = lines.filter(func(e): return e.life > 0.0)
	for e in texts:
		e.life -= delta
		e.p.y -= delta * 50.0 * (e.life / e.max)
	texts = texts.filter(func(e): return e.life > 0.0)
	for e in flashes:
		e.life -= delta
	flashes = flashes.filter(func(e): return e.life > 0.0)
	queue_redraw()


func _part(p: Vector2, v: Vector2, life: float, size: float, col: Color, kind: String = "dot", g: float = 0.0, drag: float = 1.0) -> void:
	if parts.size() > 600:
		return
	parts.append({"p": p, "v": v, "life": life, "max": life, "size": size, "col": col, "kind": kind, "g": g, "drag": drag, "rot": randf() * TAU, "spin": randf_range(-8, 8)})


func ring(p: Vector2, r0: float, r1: float, life: float, col: Color, w: float = 6.0) -> void:
	rings.append({"p": p, "r0": r0, "r1": r1, "life": life, "max": life, "col": col, "w": w})


func line(a: Vector2, b: Vector2, life: float, col: Color, w: float = 5.0) -> void:
	lines.append({"a": a, "b": b, "life": life, "max": life, "col": col, "w": w})


func float_text(p: Vector2, s: String, col: Color, size: int = 30, life: float = 1.1) -> void:
	texts.append({"p": p, "s": s, "col": col, "life": life, "max": life, "size": size})


func flash(p: Vector2, r: float, col: Color, life: float = 0.18) -> void:
	flashes.append({"p": p, "r": r, "life": life, "max": life, "col": col})


# ------------------------------------------------------------------ recipes
func boom(p: Vector2, r: float, style: String = "") -> void:
	var big := style == "big" or r > 100
	var small := style == "small"
	var fire := [Color("fff1b0"), Color("ffc24a"), Color("ff7a2e"), Color("e0433a")]
	if style == "thorn":
		fire = [Color("ffe3f4"), Color("ff8fc8"), Color("c45ad8"), Color("7a3cc0")]
	elif style == "prism":
		fire = [Color("ffffff"), Color("bfe8ff"), Color("8fd3ff"), Color("ff9be4")]
	elif style == "goo":
		fire = [Color("efffb0"), Color("b8f060"), Color("7fe04f"), Color("3a8a2a")]
	elif style == "nova":
		fire = [Color("fffbe0"), Color("ffd166"), Color("ff6fae"), Color("b8336a")]
	elif style == "quake":
		fire = [Color("fff1d0"), Color("e8c08a"), Color("b0805a"), Color("6a4a3a")]
	flash(p, r * 1.1, Color(1, 0.95, 0.8, 0.9), 0.14)
	ring(p, r * 0.3, r * 1.15, 0.35, Color(1, 0.95, 0.85, 0.9), 7.0 if not small else 3.0)
	if big:
		ring(p, r * 0.5, r * 1.6, 0.6, Color(1, 0.8, 0.5, 0.5), 4.0)
	var n := 6 if small else (22 if big else 14)
	for i in n:
		var a := randf() * TAU
		var sp := randf_range(0.3, 1.0) * r * 2.2
		_part(p + Vector2(cos(a), sin(a)) * r * 0.2, Vector2(cos(a), sin(a)) * sp, randf_range(0.35, 0.7), randf_range(0.25, 0.45) * r * (0.6 if small else 1.0), fire[randi() % fire.size()], "fire", -60.0, 0.05)
	for i in (3 if small else 9):
		var a := randf() * TAU
		_part(p, Vector2(cos(a), sin(a)) * randf_range(20, 90) + Vector2(0, -40), randf_range(0.8, 1.5), randf_range(0.2, 0.35) * r, Color(0.25, 0.2, 0.3, 0.55), "smoke", -40.0, 0.3)
	for i in (4 if small else 12):
		var a := randf_range(-PI, 0.0)
		_part(p, Vector2(cos(a), sin(a)) * randf_range(250, 650), randf_range(0.4, 0.8), randf_range(2.0, 4.0), Color("ffe9a8"), "spark", 900.0, 0.4)
	if not small:
		for i in 6:
			var a := randf_range(-PI, 0.0)
			_part(p, Vector2(cos(a), sin(a)) * randf_range(200, 450), randf_range(0.7, 1.2), randf_range(4.0, 7.0), Color("4a4058"), "debris", 1100.0, 0.7)
	shake = maxf(shake, (16.0 if big else (3.0 if small else 9.0)))


func splash(p: Vector2, big: bool, col: Color = Color("bff3f0")) -> void:
	for i in (26 if big else 10):
		var a := randf_range(-PI * 0.85, -PI * 0.15)
		_part(p, Vector2(cos(a), sin(a)) * randf_range(150, 520 if big else 300), randf_range(0.5, 1.0), randf_range(3.0, 7.0), col, "drop", 1100.0, 0.8)
	ring(p, 6, 70 if big else 30, 0.6, Color(col.r, col.g, col.b, 0.8), 4.0)
	if big:
		shake = maxf(shake, 6.0)


func sparkle(p: Vector2, col: Color, n: int = 14, speed: float = 260.0) -> void:
	for i in n:
		var a := randf() * TAU
		_part(p, Vector2(cos(a), sin(a)) * randf_range(0.3, 1.0) * speed, randf_range(0.4, 0.8), randf_range(3.0, 6.0), col, "star", 120.0, 0.2)


func chips(p: Vector2, col: Color, n: int = 4) -> void:
	for i in n:
		var a := randf_range(-PI, 0.0)
		_part(p + Vector2(randf_range(-12, 12), randf_range(-8, 8)), Vector2(cos(a), sin(a)) * randf_range(80, 220), randf_range(0.4, 0.7), randf_range(2.5, 4.5), col, "debris", 900.0, 0.8)


func shatter(p: Vector2, size: Vector2, col: Color, glass: bool) -> void:
	var n := clampi(int(size.x * size.y / 120.0), 8, 22)
	for i in n:
		var a := randf_range(-PI, 0.2)
		var at := p + Vector2(randf_range(-size.x, size.x), randf_range(-size.y, size.y)) * 0.45
		_part(at, Vector2(cos(a), sin(a)) * randf_range(120, 420), randf_range(0.6, 1.1), randf_range(3.0, 7.0) if not glass else randf_range(2.5, 5.0), col, "debris", 1100.0, 0.7)
	if glass:
		sparkle(p, Color(0.85, 1.0, 1.0), 10, 260)
	else:
		smoke_puff(p, 5, Color(0.8, 0.75, 0.7, 0.5))
	shake = maxf(shake, 5.0)


func smoke_puff(p: Vector2, n: int = 5, col: Color = Color(0.9, 0.9, 1.0, 0.5)) -> void:
	for i in n:
		var a := randf_range(-PI, 0)
		_part(p, Vector2(cos(a), sin(a) * 0.3) * randf_range(40, 140), randf_range(0.4, 0.7), randf_range(6, 11), col, "smoke", -20.0, 0.1)


func trail(p: Vector2, col: Color, size: float = 5.0) -> void:
	_part(p + Vector2(randf_range(-2, 2), randf_range(-2, 2)), Vector2(randf_range(-15, 15), randf_range(-15, 15)), 0.45, size, col, "smoke", -30.0, 0.3)


# ------------------------------------------------------------------ draw
func _draw() -> void:
	for e in flashes:
		var k: float = e.life / e.max
		draw_circle(e.p, e.r * (1.2 - k * 0.2), Color(e.col.r, e.col.g, e.col.b, e.col.a * k))
	for e in parts:
		var k: float = e.life / e.max
		var c: Color = e.col
		match e.kind:
			"fire":
				var s: float = e.size * (0.4 + 0.6 * k)
				var cc := c.lerp(Color(0.25, 0.18, 0.3), 1.0 - k)
				cc.a = clampf(k * 1.6, 0.0, 1.0)
				draw_circle(e.p, s, cc)
			"smoke":
				var s2: float = e.size * (1.6 - k * 0.6)
				draw_circle(e.p, s2, Color(c.r, c.g, c.b, c.a * k))
			"spark":
				draw_line(e.p, e.p - e.v * 0.025, Color(c.r, c.g, c.b, k), e.size, true)
			"debris":
				var r: float = e.size
				var ro: float = e.rot
				var pts := PackedVector2Array([e.p + Vector2(r, 0).rotated(ro), e.p + Vector2(-r * 0.6, r * 0.8).rotated(ro), e.p + Vector2(-r * 0.7, -r * 0.7).rotated(ro)])
				var dc := Color(c.r, c.g, c.b, minf(1.0, k * 2.0))
				draw_primitive(pts, PackedColorArray([dc, dc, dc]), PackedVector2Array())
			"drop":
				draw_circle(e.p, e.size * (0.5 + 0.5 * k), Color(c.r, c.g, c.b, minf(1.0, k * 2.0)))
			"star":
				var r3: float = e.size * k
				if r3 < 0.6:
					continue
				draw_colored_polygon(Art.star_pts(e.p, r3 * 1.6, r3 * 0.5, 4, e.rot), Color(c.r, c.g, c.b, k))
			_:
				draw_circle(e.p, e.size * k, Color(c.r, c.g, c.b, k))
	for e in rings:
		var k: float = 1.0 - e.life / e.max
		var r: float = lerpf(e.r0, e.r1, 1.0 - pow(1.0 - k, 3.0))
		draw_arc(e.p, r, 0, TAU, 48, Color(e.col.r, e.col.g, e.col.b, e.col.a * (1.0 - k)), e.w * (1.0 - k * 0.6), true)
	for e in lines:
		var k: float = e.life / e.max
		draw_line(e.a, e.b, Color(ST.OUTLINE.r, ST.OUTLINE.g, ST.OUTLINE.b, k), e.w + 4.0, true)
		draw_line(e.a, e.b, Color(e.col.r, e.col.g, e.col.b, k), e.w, true)
	for e in texts:
		var k: float = e.life / e.max
		var pop := 1.0 + maxf(0.0, (k - 0.85)) * 3.0
		var col: Color = e.col
		col.a = minf(1.0, k * 3.0)
		Art.text(self, e.p, e.s, int(e.size * pop), col, 7)
