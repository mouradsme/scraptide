class_name Art
extends RefCounted
## Hand-drawn (code-drawn) look for Scraptide: chunky ink outlines, flat
## colour with one highlight and one shade, sticker style.

const W := 3.0 # outline width


static func poly(ci: CanvasItem, pts: PackedVector2Array, fill: Color, line: Color = ST.OUTLINE, w: float = W) -> void:
	if pts.size() < 3:
		return
	ci.draw_colored_polygon(pts, fill)
	if w > 0.0:
		var closed := pts.duplicate()
		closed.append(pts[0])
		ci.draw_polyline(closed, line, w, true)


static func circle(ci: CanvasItem, c: Vector2, r: float, fill: Color, line: Color = ST.OUTLINE, w: float = W) -> void:
	ci.draw_circle(c, r, fill, true, -1.0, true)
	if w > 0.0:
		ci.draw_arc(c, r, 0, TAU, maxi(16, int(r)), line, w, true)


static func rrect_pts(r: Rect2, rad: float, seg: int = 4) -> PackedVector2Array:
	var pts := PackedVector2Array()
	rad = minf(rad, minf(r.size.x, r.size.y) * 0.5)
	var cs := [r.position + Vector2(r.size.x - rad, rad), r.position + Vector2(r.size.x - rad, r.size.y - rad),
		r.position + Vector2(rad, r.size.y - rad), r.position + Vector2(rad, rad)]
	var starts := [-PI / 2, 0.0, PI / 2, PI]
	for k in 4:
		for i in seg + 1:
			var a: float = starts[k] + PI / 2 * float(i) / seg
			pts.append(cs[k] + Vector2(cos(a), sin(a)) * rad)
	return pts


static func rrect(ci: CanvasItem, r: Rect2, rad: float, fill: Color, line: Color = ST.OUTLINE, w: float = W) -> void:
	poly(ci, rrect_pts(r, rad), fill, line, w)


static func capsule(ci: CanvasItem, a: Vector2, b: Vector2, width: float, fill: Color, line: Color = ST.OUTLINE, w: float = W) -> void:
	var d := (b - a)
	if d.length() < 0.01:
		circle(ci, a, width * 0.5, fill, line, w)
		return
	var pts := PackedVector2Array()
	var ang := d.angle()
	for i in 9:
		var t := ang + PI / 2 + PI * i / 8.0
		pts.append(b + Vector2(cos(t), sin(t)) * width * 0.5 * -1.0)
	for i in 9:
		var t := ang - PI / 2 + PI * i / 8.0
		pts.append(a + Vector2(cos(t), sin(t)) * width * 0.5 * -1.0)
	poly(ci, pts, fill, line, w)


static func ellipse_pts(c: Vector2, rx: float, ry: float, n: int = 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


static func star_pts(c: Vector2, r1: float, r2: float, n: int, rot: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n * 2:
		var a := rot + PI * i / n - PI / 2
		pts.append(c + Vector2(cos(a), sin(a)) * (r1 if i % 2 == 0 else r2))
	return pts


static func text(ci: CanvasItem, pos: Vector2, s: String, size: int, col: Color, outline: int = 6, align := HORIZONTAL_ALIGNMENT_CENTER, width: float = -1.0) -> void:
	var f := ST.font()
	var x := pos.x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if outline > 0:
		ci.draw_string_outline(f, Vector2(x, pos.y), s, HORIZONTAL_ALIGNMENT_LEFT, width, size, outline, ST.OUTLINE)
	ci.draw_string(f, Vector2(x, pos.y), s, HORIZONTAL_ALIGNMENT_LEFT, width, size, col)


# ------------------------------------------------------------------ bots
## Draws a bot centred on `pos` (its physics circle centre).
## opts: scale, flash (0-1), squash (Vector2), frozen, dead, blink
static func bot(ci: CanvasItem, kind: String, pos: Vector2, aim: Vector2, t: float, opts: Dictionary = {}) -> void:
	var d: Dictionary = ST.BOTS.get(kind, ST.BOTS.bulwark)
	var sc: float = opts.get("scale", 1.0)
	var flash: float = opts.get("flash", 0.0)
	var squash: Vector2 = opts.get("squash", Vector2.ONE)
	var dead: bool = opts.get("dead", false)
	var frozen: bool = opts.get("frozen", false)
	var face := 1.0 if aim.x >= 0.0 else -1.0
	var la := Vector2(absf(aim.x), aim.y)
	if la.length() < 0.05:
		la = Vector2(1, -0.4)
	la = la.normalized()
	var main: Color = d.color
	var dark: Color = d.dark
	var acc: Color = d.accent
	if dead:
		main = main.darkened(0.55).lerp(Color("3a3340"), 0.5)
		dark = dark.darkened(0.6)
		acc = Color("554c5e")
	if frozen:
		main = main.lerp(Color("bdf4ff"), 0.55)
		dark = dark.lerp(Color("5aa8c8"), 0.55)
	var phase: bool = opts.get("phase", false)
	if phase:
		main = main.lerp(Color("7dffd4"), 0.45)
		dark = dark.lerp(Color("2a6a62"), 0.45)
	if flash > 0.0:
		main = main.lerp(Color.WHITE, flash)
		dark = dark.lerp(Color.WHITE, flash * 0.8)
		acc = acc.lerp(Color.WHITE, flash)
	var hi := main.lightened(0.35)
	var base: Transform2D = opts.get("base", Transform2D.IDENTITY)
	ci.draw_set_transform_matrix(base * Transform2D(0.0, Vector2(face * sc * squash.x, sc * squash.y), 0.0, pos))
	var blink: bool = opts.get("blink", fmod(t * 0.37 + float(kind.length()) * 0.13, 1.0) < 0.05)
	var painter := Callable(Art, "_" + kind)
	if not ST.BOTS.has(kind):
		painter = Callable(Art, "_bulwark")
	painter.call(ci, la, t, main, dark, acc, hi, blink, dead)
	if phase:
		for i in 3:
			var k := fmod(t * 1.5 + i / 3.0, 1.0)
			ci.draw_arc(Vector2(0, -4), 24 + k * 16, 0, TAU, 28, Color(0.5, 1.0, 0.85, 0.6 * (1.0 - k)), 2.0, true)
		var y := -40.0 + fmod(t * 60.0, 70.0)
		ci.draw_line(Vector2(-34, y), Vector2(34, y), Color(0.7, 1.0, 0.9, 0.7), 2.0)
	if frozen:
		for i in 4:
			var a := -2.4 + i * 0.9
			var p := Vector2(cos(a), sin(a)) * 27.0
			poly(ci, PackedVector2Array([p + Vector2(-5, 0), p + Vector2(0, -12), p + Vector2(5, 0), p + Vector2(0, 6)]), Color(0.8, 0.97, 1, 0.9), Color("2d6f8f"), 2.0)
	ci.draw_set_transform_matrix(base)


static func _eye(ci: CanvasItem, c: Vector2, r: float, look: Vector2, blink: bool, dead: bool, iris := Color("1a1330")) -> void:
	if dead:
		ci.draw_line(c + Vector2(-r, -r) * 0.7, c + Vector2(r, r) * 0.7, ST.OUTLINE, 3.0, true)
		ci.draw_line(c + Vector2(-r, r) * 0.7, c + Vector2(r, -r) * 0.7, ST.OUTLINE, 3.0, true)
		return
	if blink:
		ci.draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), ST.OUTLINE, 3.0, true)
		return
	circle(ci, c, r, Color("fffaf0"), ST.OUTLINE, 2.5)
	ci.draw_circle(c + look * r * 0.4, r * 0.5, iris, true, -1.0, true)
	ci.draw_circle(c + look * r * 0.4 + Vector2(-r * 0.2, -r * 0.25), r * 0.17, Color.WHITE, true, -1.0, true)


## Glowing slit visor with two pupils, the "face" of every tank.
static func _visor(ci: CanvasItem, r: Rect2, la: Vector2, glow: Color, blink: bool, dead: bool) -> void:
	rrect(ci, r, r.size.y * 0.45, Color("221a36"), ST.OUTLINE, 2.5)
	var c := r.get_center()
	if dead:
		ci.draw_line(c + Vector2(-r.size.x * 0.32, 0), c + Vector2(r.size.x * 0.32, 0), Color("554c5e"), 3.0)
		return
	if blink:
		ci.draw_line(c + Vector2(-r.size.x * 0.3, 0), c + Vector2(r.size.x * 0.3, 0), glow, 2.0)
		return
	var lx := la.x * r.size.x * 0.08
	var ly := la.y * r.size.y * 0.12
	var pr := r.size.y * 0.3
	ci.draw_circle(c + Vector2(-r.size.x * 0.2 + lx, ly), pr, glow)
	ci.draw_circle(c + Vector2(r.size.x * 0.2 + lx, ly), pr, glow)
	ci.draw_circle(c + Vector2(-r.size.x * 0.2 + lx - pr * 0.3, ly - pr * 0.3), pr * 0.35, Color(1, 1, 1, 0.8))
	ci.draw_circle(c + Vector2(r.size.x * 0.2 + lx - pr * 0.3, ly - pr * 0.3), pr * 0.35, Color(1, 1, 1, 0.8))


## Track with road wheels. y0 = top of the track, wheels roll with t.
static func _treads(ci: CanvasItem, x0: float, x1: float, y0: float, h: float, t: float, dead: bool, wheels: int = 4) -> void:
	var tr := Color("2e2638")
	rrect(ci, Rect2(x0, y0, x1 - x0, h), h * 0.5, tr)
	# tread teeth along the bottom
	var roll := 0.0 if dead else fmod(t * 30.0, 8.0)
	var x := x0 + h * 0.5 - roll
	while x < x1 - h * 0.4:
		if x > x0 + h * 0.3:
			ci.draw_line(Vector2(x, y0 + h - 1), Vector2(x, y0 + h + 2.5), ST.OUTLINE, 3.0)
		x += 8.0
	ci.draw_line(Vector2(x0 + h * 0.5, y0 + 2.5), Vector2(x1 - h * 0.5, y0 + 2.5), Color("4a4058"), 2.0)
	var span := (x1 - x0 - h) / maxf(1.0, wheels - 1)
	var wr := h * 0.36
	for i in wheels:
		var c := Vector2(x0 + h * 0.5 + i * span, y0 + h * 0.52)
		circle(ci, c, wr, Color("9a90ab"), ST.OUTLINE, 2.0)
		ci.draw_arc(c, wr * 0.62, PI * 1.1, PI * 1.6, 6, Color("d6cfe0"), 1.5, true)
		ci.draw_circle(c, wr * 0.34, Color("4a4058"))
		var a := (0.0 if dead else t * 6.0) + i
		for k in 3:
			var aa := a + k * TAU / 3.0
			ci.draw_circle(c + Vector2(cos(aa), sin(aa)) * wr * 0.62, 1.1, Color("4a4058"))


## A shaded hull plate: outline, top highlight band, bottom shade band.
static func _plate(ci: CanvasItem, pts: PackedVector2Array, main: Color, dark: Color, hi: Color) -> void:
	poly(ci, pts, main, ST.OUTLINE, 0.0)
	var top := 1e9
	var bot := -1e9
	for p in pts:
		top = minf(top, p.y)
		bot = maxf(bot, p.y)
	var hl := Geometry2D.intersect_polygons(pts, rect(-200, top - 1, 200, top + (bot - top) * 0.22))
	for h in hl:
		ci.draw_colored_polygon(h, hi)
	var sh := Geometry2D.intersect_polygons(pts, rect(-200, bot - (bot - top) * 0.25, 200, bot + 1))
	for h in sh:
		ci.draw_colored_polygon(h, dark.lerp(main, 0.35))
	poly(ci, pts, Color(0, 0, 0, 0))


static func rect(x0: float, y0: float, x1: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])


static func _dome_pts(c: Vector2, rx: float, ry: float, n: int = 14) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n + 1:
		var a := PI + PI * i / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## Gun barrel from pivot along la, with a muzzle ring.
static func _barrel(ci: CanvasItem, pivot: Vector2, la: Vector2, length: float, width: float, col: Color, tip: Color) -> Vector2:
	var end := pivot + la * length
	capsule(ci, pivot, end, width, col)
	ci.draw_line(pivot + la * 6, end - la * 3, col.lightened(0.3), maxf(1.5, width * 0.18), true)
	var n := la.orthogonal()
	poly(ci, PackedVector2Array([end - la * 4 + n * (width * 0.72), end + la * 3 + n * (width * 0.72), end + la * 3 - n * (width * 0.72), end - la * 4 - n * (width * 0.72)]), tip, ST.OUTLINE, 2.5)
	return end


## Hovering saucer disc. Returns nothing; draws rim lights that chase.
static func _saucer(ci: CanvasItem, c: Vector2, rx: float, ry: float, main: Color, dark: Color, hi: Color, acc: Color, t: float, dead: bool, lights: int = 5) -> void:
	var pts := ellipse_pts(c, rx, ry, 32)
	poly(ci, pts, main)
	ci.draw_colored_polygon(ellipse_pts(c + Vector2(0, ry * 0.35), rx * 0.92, ry * 0.6, 24), dark.lerp(main, 0.25))
	var hl := PackedVector2Array()
	for i in 9:
		var a := PI * 1.08 + PI * 0.36 * i / 8.0
		hl.append(c + Vector2(cos(a) * rx * 0.8, sin(a) * ry * 0.62))
	ci.draw_polyline(hl, hi, 2.5, true)
	poly(ci, pts, Color(0, 0, 0, 0))
	for i in lights:
		var u := (i + 0.5) / lights
		var p := c + Vector2(lerpf(-rx * 0.78, rx * 0.78, u), ry * 0.25 + sin(u * PI) * ry * 0.3)
		var on := not dead and fmod(t * 3.0 + i * 0.37, 1.0) < 0.55
		circle(ci, p, 3.2, acc if on else dark, ST.OUTLINE, 1.5)


static func _hover_glow(ci: CanvasItem, c: Vector2, w: float, acc: Color, t: float, dead: bool) -> void:
	if dead:
		return
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-w * 0.45, 0), c + Vector2(w * 0.45, 0), c + Vector2(w * 0.75, 16), c + Vector2(-w * 0.75, 16)]), Color(acc.r, acc.g, acc.b, 0.22))
	ci.draw_colored_polygon(ellipse_pts(c + Vector2(0, 16), w * 0.7 + sin(t * 6) * 2, 4, 16), Color(acc.r, acc.g, acc.b, 0.4))
	for i in 3:
		var k := fmod(t * 1.6 + i / 3.0, 1.0)
		ci.draw_circle(c + Vector2(sin(i * 2.1 + t) * w * 0.3, k * 16), 2.5 * (1.0 - k) + 0.5, Color(acc.r, acc.g, acc.b, 0.7 * (1.0 - k)))


## Glass bubble canopy with an alien pilot looking along la.
static func _canopy(ci: CanvasItem, c: Vector2, r: float, skin: Color, la: Vector2, blink: bool, dead: bool, eyes: int = 2) -> void:
	var dome := _dome_pts(c, r, r * 0.95, 16)
	ci.draw_colored_polygon(dome, Color(0.75, 0.95, 1.0, 0.35))
	# pilot
	var hc := c + Vector2(la.x * 2.0, -r * 0.35)
	circle(ci, hc, r * 0.55, skin, ST.OUTLINE, 2.0)
	if eyes == 1:
		_eye(ci, hc + Vector2(0, -1), r * 0.3, la, blink, dead)
	else:
		_eye(ci, hc + Vector2(-r * 0.22, -1), r * 0.2, la, blink, dead)
		_eye(ci, hc + Vector2(r * 0.22, -1), r * 0.2, la, blink, dead)
	ci.draw_arc(c, r, PI, TAU, 16, ST.OUTLINE, 2.5, true)
	ci.draw_arc(c + Vector2(-r * 0.1, -r * 0.1), r * 0.75, PI * 1.15, PI * 1.4, 6, Color(1, 1, 1, 0.75), 3.0, true)


# ------------------------------------------------------------------ tanks
static func _bulwark(ci: CanvasItem, la: Vector2, t: float, main: Color, dark: Color, acc: Color, hi: Color, blink: bool, dead: bool) -> void:
	_treads(ci, -33, 33, 7, 19, t, dead, 5)
	# skirt over the tracks
	_plate(ci, PackedVector2Array([Vector2(-34, 4), Vector2(34, 4), Vector2(31, 11), Vector2(-31, 11)]), dark, dark.darkened(0.3), dark.lightened(0.2))
	# heavy gun with a muzzle brake
	var pivot := Vector2(4, -16)
	_barrel(ci, pivot, la, 38, 13, dark.lightened(0.1), acc)
	# hull
	_plate(ci, PackedVector2Array([Vector2(-31, 6), Vector2(31, 6), Vector2(28, -8), Vector2(18, -12), Vector2(-26, -12), Vector2(-31, -6)]), main, dark, hi)
	for x in [-22, -10, 2, 14, 24]:
		ci.draw_circle(Vector2(x, -1), 2.0, dark)
	# turret
	_plate(ci, PackedVector2Array([Vector2(-20, -11), Vector2(20, -11), Vector2(17, -26), Vector2(6, -31), Vector2(-14, -31), Vector2(-20, -24)]), main, dark, hi)
	_visor(ci, Rect2(-10, -25, 22, 9), la, acc, blink, dead)
	# gear emblem
	poly(ci, star_pts(Vector2(-22, -1), 5.5, 3.8, 8), acc, ST.OUTLINE, 1.5)
	# smokestack
	rrect(ci, Rect2(-19, -40, 8, 12), 3, dark)
	if not dead:
		var puff := fmod(t * 0.8, 1.0)
		ci.draw_circle(Vector2(-15 - puff * 8, -44 - puff * 16), 3 + puff * 5, Color(1, 1, 1, 0.35 * (1.0 - puff)))


static func _lodestar(ci: CanvasItem, la: Vector2, t: float, main: Color, dark: Color, acc: Color, hi: Color, blink: bool, dead: bool) -> void:
	_treads(ci, -28, 28, 8, 17, t, dead, 4)
	# crane boom with a magnet claw
	var pivot := Vector2(2, -18)
	capsule(ci, pivot, pivot + la * 34, 10, dark)
	var tip := pivot + la * 34
	var n := la.orthogonal()
	var mc := tip + la * 6
	ci.draw_arc(mc, 9, la.angle() + PI * 0.5, la.angle() + PI * 1.5, 12, ST.OUTLINE, 11.0, true)
	ci.draw_arc(mc, 9, la.angle() + PI * 0.5 + 0.05, la.angle() + PI * 1.5 - 0.05, 12, acc, 6.0, true)
	circle(ci, mc + n * 9, 3.5, Color("dfe5f0"), ST.OUTLINE, 2.0)
	circle(ci, mc - n * 9, 3.5, Color("dfe5f0"), ST.OUTLINE, 2.0)
	if not dead:
		var k := fmod(t * 1.3, 1.0)
		ci.draw_arc(mc + la * 4, 8 + k * 12, la.angle() - 0.7, la.angle() + 0.7, 8, Color(acc.r, acc.g, acc.b, 0.7 * (1.0 - k)), 2.0, true)
	# hull: yellow construction body with hazard stripes
	_plate(ci, PackedVector2Array([Vector2(-28, 9), Vector2(28, 9), Vector2(26, -6), Vector2(-24, -6), Vector2(-28, 0)]), main, dark, hi)
	for i in 5:
		var x := -20 + i * 9
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x, 2), Vector2(x + 5, 2), Vector2(x + 1, 7), Vector2(x - 4, 7)]), ST.OUTLINE)
	# cab
	_plate(ci, PackedVector2Array([Vector2(-18, -5), Vector2(14, -5), Vector2(14, -24), Vector2(-12, -24), Vector2(-18, -16)]), main, dark, hi)
	_visor(ci, Rect2(-10, -20, 20, 9), la, Color("9ff0ff"), blink, dead)
	# beacon
	circle(ci, Vector2(-4, -27), 4, acc if not dead and fmod(t * 2.0, 1.0) < 0.5 else dark, ST.OUTLINE, 2.0)


static func _cinder(ci: CanvasItem, la: Vector2, t: float, main: Color, dark: Color, acc: Color, hi: Color, blink: bool, dead: bool) -> void:
	_treads(ci, -30, 30, 8, 17, t, dead, 4)
	# fuel tanks on the back
	capsule(ci, Vector2(-28, -18), Vector2(-28, -2), 11, Color("ffcf6e"))
	capsule(ci, Vector2(-19, -20), Vector2(-19, -4), 11, Color("ffcf6e"))
	ci.draw_line(Vector2(-28, -12), Vector2(-19, -14), ST.OUTLINE, 2.0)
	# flamer nozzle: wide, with a pilot flame
	var pivot := Vector2(6, -14)
	var end := pivot + la * 30
	capsule(ci, pivot, end, 12, dark.lightened(0.1))
	var n := la.orthogonal()
	poly(ci, PackedVector2Array([end - la * 2 + n * 6, end + la * 8 + n * 10, end + la * 8 - n * 10, end - la * 2 - n * 6]), Color("4a4058"), ST.OUTLINE, 2.5)
	if not dead:
		var fl := 6.0 + sin(t * 20.0) * 2.5
		poly(ci, PackedVector2Array([end + la * 9 + n * 5, end + la * (9 + fl * 1.6), end + la * 9 - n * 5]), acc, Color(0, 0, 0, 0), 0.0)
		ci.draw_circle(end + la * 10, 3.0, Color("fff1b0"))
	# sleek wedge hull
	_plate(ci, PackedVector2Array([Vector2(-30, 9), Vector2(30, 9), Vector2(32, 0), Vector2(18, -10), Vector2(-24, -10), Vector2(-30, -2)]), main, dark, hi)
	# flame decal
	poly(ci, PackedVector2Array([Vector2(-16, 4), Vector2(-6, -4), Vector2(-3, 1), Vector2(4, -6), Vector2(6, 4)]), acc, ST.OUTLINE, 1.5)
	# low turret
	_plate(ci, _dome_pts(Vector2(2, -9), 17, 15), main, dark, hi)
	_visor(ci, Rect2(-7, -19, 20, 8), la, Color("ffe08a"), blink, dead)
	# exhaust fins
	poly(ci, PackedVector2Array([Vector2(16, -9), Vector2(24, -16), Vector2(22, -8)]), dark, ST.OUTLINE, 2.0)


static func _rampart(ci: CanvasItem, la: Vector2, t: float, main: Color, dark: Color, acc: Color, hi: Color, blink: bool, dead: bool) -> void:
	_treads(ci, -31, 29, 8, 18, t, dead, 5)
	# dozer shield at the front
	_plate(ci, PackedVector2Array([Vector2(28, -12), Vector2(36, -10), Vector2(38, 18), Vector2(29, 22), Vector2(26, 6)]), Color("b9c2d6"), Color("6d7690"), Color("eef2fa"))
	for i in 3:
		ci.draw_line(Vector2(30, -4 + i * 8), Vector2(36, -3 + i * 8), Color("6d7690"), 2.0)
	# short gun
	var pivot := Vector2(-2, -16)
	_barrel(ci, pivot, la, 26, 11, dark, acc)
	# boxy hull
	_plate(ci, PackedVector2Array([Vector2(-31, 9), Vector2(27, 9), Vector2(27, -8), Vector2(-27, -8), Vector2(-31, -2)]), main, dark, hi)
	# yellow-black warning band
	for i in 6:
		var x := -26 + i * 9
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x, 2), Vector2(x + 4.5, 2), Vector2(x + 7, 6), Vector2(x + 2.5, 6)]), acc if i % 2 == 0 else ST.OUTLINE)
	# box turret
	_plate(ci, PackedVector2Array([Vector2(-20, -7), Vector2(14, -7), Vector2(14, -26), Vector2(-16, -26), Vector2(-20, -20)]), main, dark, hi)
	_visor(ci, Rect2(-12, -22, 20, 9), la, Color("bff0ff"), blink, dead)
	# wrench crest + beacon
	ci.draw_line(Vector2(-18, -27), Vector2(-24, -36), ST.OUTLINE, 5.0, true)
	ci.draw_line(Vector2(-18, -27), Vector2(-24, -36), Color("cfd6e6"), 2.5, true)
	ci.draw_arc(Vector2(-25, -38), 4, PI * 0.3, PI * 1.7, 8, ST.OUTLINE, 5.0, true)
	ci.draw_arc(Vector2(-25, -38), 4, PI * 0.3, PI * 1.7, 8, Color("cfd6e6"), 2.5, true)
	circle(ci, Vector2(6, -29), 4, acc if not dead and fmod(t * 1.5, 1.0) < 0.5 else dark, ST.OUTLINE, 2.0)


static func _drillbit(ci: CanvasItem, la: Vector2, t: float, main: Color, dark: Color, acc: Color, hi: Color, blink: bool, dead: bool) -> void:
	_treads(ci, -30, 26, 8, 18, t, dead, 4)
	# nose drill, always spinning (unless wrecked)
	var tip := Vector2(44, 4)
	var cone := PackedVector2Array([Vector2(22, -9), tip, Vector2(22, 17)])
	poly(ci, cone, Color("cfd6e6"))
	var spin := 0.0 if dead else fmod(t * 6.0, 1.0)
	for i in 4:
		var u := (i + spin) / 4.0
		var x := lerpf(24, 40, u)
		var hh := lerpf(12, 2, u)
		ci.draw_line(Vector2(x, 4 - hh), Vector2(x + 4, 4 + hh), Color("7d8496"), 2.5, true)
	poly(ci, cone, Color(0, 0, 0, 0))
	# short fat mortar
	var pivot := Vector2(-4, -16)
	_barrel(ci, pivot, la, 24, 15, dark, acc)
	# hull
	_plate(ci, PackedVector2Array([Vector2(-30, 9), Vector2(24, 9), Vector2(24, -9), Vector2(-24, -9), Vector2(-30, -3)]), main, dark, hi)
	ci.draw_line(Vector2(-26, 1), Vector2(20, 1), dark, 2.0)
	# mining helmet turret with lamp
	_plate(ci, _dome_pts(Vector2(-4, -8), 18, 18), main, dark, hi)
	_visor(ci, Rect2(-13, -19, 20, 8), la, Color("ffe7a0"), blink, dead)
	circle(ci, Vector2(-4, -27), 5, acc, ST.OUTLINE, 2.0)
	if not dead:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-1, -29), Vector2(16, -38), Vector2(18, -26)]), Color(acc.r, acc.g, acc.b, 0.3))


static func _salvo(ci: CanvasItem, la: Vector2, t: float, main: Color, dark: Color, acc: Color, hi: Color, blink: bool, dead: bool) -> void:
	_treads(ci, -30, 30, 8, 17, t, dead, 4)
	# hull
	_plate(ci, PackedVector2Array([Vector2(-30, 9), Vector2(30, 9), Vector2(28, -6), Vector2(-26, -6), Vector2(-30, 0)]), main, dark, hi)
	for x in [-20, -8, 4, 16]:
		ci.draw_circle(Vector2(x, 2), 2.0, dark)
	# cab with visor (behind the pod)
	_plate(ci, PackedVector2Array([Vector2(-24, -5), Vector2(-4, -5), Vector2(-4, -22), Vector2(-20, -22), Vector2(-24, -16)]), main, dark, hi)
	_visor(ci, Rect2(-21, -18, 15, 8), la, Color("dfffa8"), blink, dead)
	# missile pod that tilts with the aim
	var pc := Vector2(8, -16)
	var ang := clampf(la.angle(), -1.2, 0.3)
	var d := Vector2.from_angle(ang)
	var n := d.orthogonal()
	var box := PackedVector2Array([pc - d * 12 - n * 11, pc + d * 12 - n * 11, pc + d * 12 + n * 11, pc - d * 12 + n * 11])
	poly(ci, box, dark.lightened(0.15))
	for i in 3:
		var mp := pc + d * 12 + n * (-7 + i * 7)
		ci.draw_circle(mp, 3.4, Color("1a1330"))
		if not dead:
			poly(ci, PackedVector2Array([mp + n * 2.6, mp + d * 5, mp - n * 2.6]), Color("ff5d5d"), ST.OUTLINE, 1.5)
	ci.draw_line(pc - d * 8 - n * 11, pc - d * 8 + n * 11, dark, 2.0)
	# antenna
	ci.draw_line(Vector2(-12, -22), Vector2(-16, -38), ST.OUTLINE, 2.5, true)
	circle(ci, Vector2(-16, -39), 2.5, acc, ST.OUTLINE, 1.5)


static func _phantom(ci: CanvasItem, la: Vector2, t: float, main: Color, dark: Color, acc: Color, hi: Color, blink: bool, dead: bool) -> void:
	_treads(ci, -30, 30, 10, 15, t, dead, 4)
	# long thin rail gun
	var pivot := Vector2(4, -8)
	var end := pivot + la * 40
	capsule(ci, pivot, end, 8, dark)
	if not dead:
		ci.draw_line(pivot + la * 8, end - la * 2, acc, 2.0, true)
	circle(ci, end, 4.5, acc if not dead else dark, ST.OUTLINE, 2.0)
	# faceted stealth hull
	var hull := PackedVector2Array([Vector2(-32, 11), Vector2(32, 11), Vector2(36, 4), Vector2(20, -6), Vector2(-20, -8), Vector2(-34, 2)])
	_plate(ci, hull, main, dark, hi)
	ci.draw_line(Vector2(-20, -8), Vector2(-8, 6), dark, 2.0)
	ci.draw_line(Vector2(20, -6), Vector2(10, 6), dark, 2.0)
	if not dead:
		ci.draw_line(Vector2(-28, 5), Vector2(30, 5), Color(acc.r, acc.g, acc.b, 0.85), 2.0)
	# low wedge turret
	_plate(ci, PackedVector2Array([Vector2(-14, -7), Vector2(16, -7), Vector2(10, -17), Vector2(-10, -17)]), main, dark, hi)
	_visor(ci, Rect2(-8, -15, 18, 6), la, acc, blink, dead)


# ------------------------------------------------------------------ alien craft
static func _wisp(ci: CanvasItem, la: Vector2, t: float, main: Color, dark: Color, acc: Color, hi: Color, blink: bool, dead: bool) -> void:
	var bob := 0.0 if dead else sin(t * 3.0) * 2.5
	var c := Vector2(0, 2 + bob)
	_hover_glow(ci, c + Vector2(0, 6), 30, acc, t, dead)
	# emitter under the rim, turning to the aim
	var em := c + Vector2(0, 2) + la * 26.0
	capsule(ci, c + Vector2(0, 2) + la * 10.0, em, 9, dark)
	circle(ci, em, 5, acc, ST.OUTLINE, 2.0)
	_saucer(ci, c, 30, 10, main, dark, hi, acc, t, dead, 5)
	_canopy(ci, c + Vector2(0, -6), 14, Color("b8f5e8"), la, blink, dead, 1)
	# antenna
	ci.draw_line(c + Vector2(0, -20), c + Vector2(6, -32), ST.OUTLINE, 2.5, true)
	circle(ci, c + Vector2(6, -33), 3.5, acc if not dead else dark, ST.OUTLINE, 1.5)


static func _thistle(ci: CanvasItem, la: Vector2, t: float, main: Color, dark: Color, acc: Color, hi: Color, blink: bool, dead: bool) -> void:
	var bob := 0.0 if dead else sin(t * 2.4) * 2.0
	var c := Vector2(0, -6 + bob)
	_hover_glow(ci, Vector2(0, 14 + bob), 22, Color("ff8fc8"), t, dead)
	# seed launcher stalk
	capsule(ci, c + Vector2(0, 6), c + Vector2(0, 6) + la * 30, 11, Color("4d7a3a"))
	circle(ci, c + Vector2(0, 6) + la * 30, 5.5, Color("7bd36a"), ST.OUTLINE, 2.0)
	# spines
	for i in 7:
		var a := -PI * 0.95 + i * PI * 0.15
		var sway := sin(t * 2.0 + i) * 0.06 if not dead else 0.0
		var dv := Vector2(cos(a + sway), sin(a + sway))
		var tip := c + dv * 34
		poly(ci, PackedVector2Array([c + dv.rotated(-0.25) * 18, tip, c + dv.rotated(0.25) * 18]), acc, ST.OUTLINE, 2.0)
	# pod body
	circle(ci, c, 21, main)
	ci.draw_colored_polygon(ellipse_pts(c + Vector2(0, 9), 16, 7, 18), dark.lerp(main, 0.3))
	ci.draw_arc(c + Vector2(-4, -5), 14, PI * 1.1, PI * 1.5, 6, hi, 4.0, true)
	# saucer ring belt
	var ring := ellipse_pts(c + Vector2(0, 6), 27, 6, 24)
	poly(ci, ring, Color("7bd36a"), ST.OUTLINE, 2.5)
	for i in 4:
		var on := not dead and fmod(t * 2.0 + i * 0.25, 1.0) < 0.5
		ci.draw_circle(c + Vector2(-18 + i * 12, 7), 2.4, Color("fffbe0") if on else Color("3e6a2e"))
	_eye(ci, c + Vector2(-6, -6), 5.5, la, blink, dead)
	_eye(ci, c + Vector2(7, -6), 5.5, la, blink, dead)


static func _glimmer(ci: CanvasItem, la: Vector2, t: float, main: Color, dark: Color, acc: Color, hi: Color, blink: bool, dead: bool) -> void:
	var bob := 0.0 if dead else sin(t * 2.8) * 2.5
	var c := Vector2(0, 0 + bob)
	_hover_glow(ci, c + Vector2(0, 8), 26, main, t, dead)
	# prism cannon
	var em := c + la * 28
	var n := la.orthogonal()
	poly(ci, PackedVector2Array([c + la * 8 + n * 5, em + n * 3, em + la * 6, em - n * 3, c + la * 8 - n * 5]), acc, ST.OUTLINE, 2.0)
	# crystal body: a faceted diamond disc
	var pts := PackedVector2Array([c + Vector2(-32, 2), c + Vector2(-18, -8), c + Vector2(0, -11), c + Vector2(18, -8), c + Vector2(32, 2), c + Vector2(16, 12), c + Vector2(-16, 12)])
	poly(ci, pts, main)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-32, 2), c + Vector2(32, 2), c + Vector2(16, 12), c + Vector2(-16, 12)]), dark.lerp(main, 0.3))
	ci.draw_line(c + Vector2(-18, -8), c + Vector2(-8, 2), hi, 2.0)
	ci.draw_line(c + Vector2(18, -8), c + Vector2(8, 2), hi, 2.0)
	ci.draw_line(c + Vector2(-8, 2), c + Vector2(0, 12), dark, 2.0)
	ci.draw_line(c + Vector2(8, 2), c + Vector2(0, 12), dark, 2.0)
	poly(ci, pts, Color(0, 0, 0, 0))
	# crystal spires on top
	for i in 3:
		var x := -12 + i * 12
		var h := 22.0 if i == 1 else 15.0
		poly(ci, PackedVector2Array([c + Vector2(x - 5, -8), c + Vector2(x, -8 - h), c + Vector2(x + 5, -8)]), hi if i == 1 else main.lightened(0.15), ST.OUTLINE, 2.0)
	# pink core with the pilot eye
	circle(ci, c + Vector2(0, -1), 9, acc, ST.OUTLINE, 2.5)
	_eye(ci, c + Vector2(0, -1), 6, la, blink, dead, Color("5a1c4a"))
	if not dead:
		var k := fmod(t * 0.7, 1.0)
		ci.draw_circle(c + Vector2(-26 + k * 52, -6), 2.0, Color(1, 1, 1, 0.8 * sin(k * PI)))


static func _globule(ci: CanvasItem, la: Vector2, t: float, main: Color, dark: Color, acc: Color, hi: Color, blink: bool, dead: bool) -> void:
	var bob := 0.0 if dead else sin(t * 2.2) * 2.0
	var c := Vector2(0, 4 + bob)
	_hover_glow(ci, c + Vector2(0, 6), 26, acc, t, dead)
	# goo spout
	capsule(ci, c + Vector2(0, -4), c + Vector2(0, -4) + la * 30, 12, dark)
	circle(ci, c + Vector2(0, -4) + la * 30, 6, acc, ST.OUTLINE, 2.0)
	# metal base ring
	_saucer(ci, c + Vector2(0, 4), 28, 8, Color("8a8fa8"), Color("4a4f68"), Color("c8cce0"), acc, t, dead, 4)
	# wobbling jelly dome
	var wob := 0.0 if dead else sin(t * 5.0) * 1.8
	var dome := PackedVector2Array()
	for i in 21:
		var a := PI + PI * i / 20.0
		var r := 24.0 + sin(a * 3.0 + t * 4.0) * (0.0 if dead else 1.2)
		dome.append(c + Vector2(cos(a) * (r + wob), sin(a) * (r - wob) * 1.05))
	ci.draw_colored_polygon(dome, Color(main.r, main.g, main.b, 0.85))
	# bubbles and the floating eye inside
	if not dead:
		for i in 3:
			var k := fmod(t * 0.6 + i * 0.33, 1.0)
			ci.draw_arc(c + Vector2(-12 + i * 11, -4 - k * 16), 2.5, 0, TAU, 8, Color(1, 1, 1, 0.7 * (1.0 - k)), 1.5, true)
	_eye(ci, c + Vector2(2, -12), 8, la, blink, dead, Color("2f5a12"))
	var cl := dome.duplicate()
	cl.append(dome[0])
	ci.draw_polyline(cl, ST.OUTLINE, 3.0, true)
	ci.draw_arc(c + Vector2(-6, -10), 15, PI * 1.12, PI * 1.45, 6, Color(1, 1, 1, 0.7), 3.0, true)


static func _halo(ci: CanvasItem, la: Vector2, t: float, main: Color, dark: Color, acc: Color, hi: Color, blink: bool, dead: bool) -> void:
	var bob := 0.0 if dead else sin(t * 1.8) * 1.6
	var c := Vector2(0, 2 + bob)
	_hover_glow(ci, c + Vector2(0, 8), 40, Color("9effc8"), t, dead)
	# tractor emitter underneath
	poly(ci, PackedVector2Array([c + Vector2(-10, 6), c + Vector2(10, 6), c + Vector2(6, 15), c + Vector2(-6, 15)]), dark, ST.OUTLINE, 2.5)
	ci.draw_circle(c + Vector2(0, 14), 3, Color("9effc8") if not dead else dark)
	# side cannon toward the aim
	var pv := c + Vector2(0, 0)
	capsule(ci, pv + la * 14, pv + la * 34, 9, dark)
	circle(ci, pv + la * 34, 4.5, acc, ST.OUTLINE, 2.0)
	# wide mothership disc, two tiers
	_saucer(ci, c, 38, 10, main, dark, hi, acc, t, dead, 7)
	poly(ci, ellipse_pts(c + Vector2(0, -8), 24, 7, 24), main.lightened(0.1))
	_canopy(ci, c + Vector2(0, -12), 11, Color("c9b8ff"), la, blink, dead, 2)
	# the golden halo ring
	var hc := c + Vector2(0, -30 + (0.0 if dead else sin(t * 3.0) * 1.5))
	if not dead:
		var pts := ellipse_pts(hc, 14, 4, 24)
		pts.append(pts[0])
		ci.draw_polyline(pts, ST.OUTLINE, 6.0, true)
		ci.draw_polyline(pts, acc, 3.0, true)


static func _cyclone(ci: CanvasItem, la: Vector2, t: float, main: Color, dark: Color, acc: Color, hi: Color, blink: bool, dead: bool) -> void:
	var bob := 0.0 if dead else sin(t * 3.2) * 2.0
	var c := Vector2(0, 0 + bob)
	# a little whirlwind instead of a hover glow
	if not dead:
		for i in 3:
			var yy := 12.0 + i * 6.0
			var ph := t * 12.0 + i * 1.3
			ci.draw_arc(c + Vector2(sin(ph) * 2, yy), 16.0 - i * 4.0, ph, ph + PI * 1.3, 10, Color(acc.r, acc.g, acc.b, 0.7), 2.5, true)
	# vane cannon
	capsule(ci, c + la * 10, c + la * 30, 9, dark)
	circle(ci, c + la * 30, 4.5, acc, ST.OUTLINE, 2.0)
	# spinning-top hull
	var top := PackedVector2Array([c + Vector2(-30, -2), c + Vector2(30, -2), c + Vector2(10, 14), c + Vector2(-10, 14)])
	poly(ci, top, main)
	# rotating swirl stripes on the hull
	var spin := 0.0 if dead else fmod(t * 2.5, 1.0)
	for i in 4:
		var u := fmod(i / 4.0 + spin, 1.0)
		var x := lerpf(-26, 26, u)
		var w := sin(u * PI)
		ci.draw_line(c + Vector2(x, -1), c + Vector2(x * 0.4, 12), Color(dark.r, dark.g, dark.b, 0.4 + w * 0.5), 3.0, true)
	poly(ci, top, Color(0, 0, 0, 0))
	poly(ci, ellipse_pts(c + Vector2(0, -2), 30, 6, 24), main.lightened(0.15))
	# cloud puffs round the rim
	for i in 3:
		circle(ci, c + Vector2(-24 + i * 24, -2), 6.0, acc, ST.OUTLINE, 2.0)
	_canopy(ci, c + Vector2(0, -6), 14, Color("ffe8a8"), la, blink, dead, 2)
	# wind vane on top
	ci.draw_line(c + Vector2(0, -20), c + Vector2(0, -32), ST.OUTLINE, 2.5)
	var va := 0.0 if dead else sin(t * 3.0) * 0.6
	poly(ci, PackedVector2Array([c + Vector2(0, -32), c + Vector2(cos(va) * 10, -30 + sin(va) * 3), c + Vector2(0, -28)]), acc, ST.OUTLINE, 1.5)


static func _nova(ci: CanvasItem, la: Vector2, t: float, main: Color, dark: Color, acc: Color, hi: Color, blink: bool, dead: bool) -> void:
	var bob := 0.0 if dead else sin(t * 2.6) * 2.2
	var c := Vector2(0, -2 + bob)
	_hover_glow(ci, c + Vector2(0, 14), 24, acc, t, dead)
	if not dead:
		var pulse := 0.5 + 0.5 * sin(t * 4.0)
		ci.draw_circle(c, 27 + pulse * 3, Color(1.0, 0.85, 0.5, 0.14))
	# petal fins
	for i in 5:
		var a := -PI * 0.5 + i * TAU / 5.0 + (0.0 if dead else t * 0.6)
		var d := Vector2.from_angle(a)
		poly(ci, PackedVector2Array([c + d.rotated(-0.35) * 16, c + d * 31, c + d.rotated(0.35) * 16]), dark.lightened(0.1), ST.OUTLINE, 2.0)
	# emitter
	capsule(ci, c + la * 12, c + la * 30, 9, dark)
	circle(ci, c + la * 30, 4.5, acc, ST.OUTLINE, 2.0)
	# armoured ring and the star core
	circle(ci, c, 20, main)
	ci.draw_arc(c + Vector2(-3, -3), 15, PI * 1.1, PI * 1.45, 6, hi, 3.5, true)
	circle(ci, c, 12, Color("2a1030"), ST.OUTLINE, 2.5)
	var core := acc if not dead else dark
	poly(ci, star_pts(c, 9, 4.5, 4, 0.0 if dead else t * 1.5), core, Color(0, 0, 0, 0), 0.0)
	ci.draw_circle(c, 3.5, Color("fffbe0") if not dead else dark)
	# visor eyes over the core
	_eye(ci, c + Vector2(-7, -15), 4.5, la, blink, dead)
	_eye(ci, c + Vector2(7, -15), 4.5, la, blink, dead)


# ------------------------------------------------------------------ pickups and icons
static func pickup(ci: CanvasItem, kind: String, pos: Vector2, t: float) -> void:
	var d: Dictionary = ST.PICKUPS[kind]
	var col: Color = d.color
	var bob := sin(t * 3.0 + pos.x) * 3.0
	var c := pos + Vector2(0, -4 + bob)
	ci.draw_colored_polygon(ellipse_pts(pos + Vector2(0, 14), 15 - bob * 0.6, 4), Color(0, 0, 0, 0.25))
	if d.good:
		# glowing crate
		ci.draw_circle(c, 24 + sin(t * 4) * 2, Color(col.r, col.g, col.b, 0.18))
		rrect(ci, Rect2(c - Vector2(15, 15), Vector2(30, 30)), 6, col.darkened(0.15))
		ci.draw_colored_polygon(rrect_pts(Rect2(c - Vector2(12, 12), Vector2(24, 8)), 3), col.lightened(0.3))
		rrect(ci, Rect2(c - Vector2(15, 15), Vector2(30, 30)), 6, Color(0, 0, 0, 0))
		icon(ci, kind, c + Vector2(0, 2), 9.0, Color.WHITE)
	else:
		# hazard canister
		var w := 13.0
		rrect(ci, Rect2(c - Vector2(w, 17), Vector2(w * 2, 34)), 6, Color("3b3550"))
		ci.draw_colored_polygon(rrect_pts(Rect2(c - Vector2(w - 3, 10), Vector2(w * 2 - 6, 20)), 3), col)
		rrect(ci, Rect2(c - Vector2(w, 17), Vector2(w * 2, 34)), 6, Color(0, 0, 0, 0))
		rrect(ci, Rect2(c - Vector2(6, 21), Vector2(12, 5)), 2, Color("8a8198"), ST.OUTLINE, 2.0)
		icon(ci, kind, c, 7.0, ST.OUTLINE)
		for i in 2:
			var k := fmod(t * 0.9 + i * 0.5, 1.0)
			ci.draw_circle(c + Vector2(sin(i * 3.0 + t) * 6, -22 - k * 16), 3.0 * (1.0 - k) + 1, Color(col.r, col.g, col.b, 0.7 * (1.0 - k)))


## Small symbol glyphs, used on pickups, buttons and status chips.
static func icon(ci: CanvasItem, name: String, c: Vector2, s: float, col: Color) -> void:
	var o := ST.OUTLINE
	match name:
		"repair":
			poly(ci, PackedVector2Array([c + Vector2(-s * 0.35, -s), c + Vector2(s * 0.35, -s), c + Vector2(s * 0.35, -s * 0.35), c + Vector2(s, -s * 0.35), c + Vector2(s, s * 0.35), c + Vector2(s * 0.35, s * 0.35), c + Vector2(s * 0.35, s), c + Vector2(-s * 0.35, s), c + Vector2(-s * 0.35, s * 0.35), c + Vector2(-s, s * 0.35), c + Vector2(-s, -s * 0.35), c + Vector2(-s * 0.35, -s * 0.35)]), col, o, 2.0)
		"recharge":
			ci.draw_arc(c, s * 0.8, -PI * 0.3, PI * 1.3, 16, o, s * 0.55, true)
			ci.draw_arc(c, s * 0.8, -PI * 0.3, PI * 1.3, 16, col, s * 0.3, true)
			poly(ci, PackedVector2Array([c + Vector2(s * 0.45, -s * 0.95), c + Vector2(s * 1.05, -s * 0.15), c + Vector2(s * 0.1, -s * 0.2)]), col, o, 2.0)
		"overcharge", "dmg":
			poly(ci, PackedVector2Array([c + Vector2(s * 0.2, -s * 1.1), c + Vector2(-s * 0.7, s * 0.15), c + Vector2(-s * 0.05, s * 0.15), c + Vector2(-s * 0.3, s * 1.1), c + Vector2(s * 0.7, -s * 0.2), c + Vector2(s * 0.05, -s * 0.2)]), col, o, 2.0)
		"plating", "armor":
			poly(ci, PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.9, -s * 0.6), c + Vector2(s * 0.75, s * 0.3), c + Vector2(0, s), c + Vector2(-s * 0.75, s * 0.3), c + Vector2(-s * 0.9, -s * 0.6)]), col, o, 2.0)
		"toxic", "poison":
			circle(ci, c + Vector2(0, -s * 0.2), s * 0.65, col, o, 2.0)
			ci.draw_circle(c + Vector2(-s * 0.25, -s * 0.25), s * 0.15, o)
			ci.draw_circle(c + Vector2(s * 0.25, -s * 0.25), s * 0.15, o)
			ci.draw_line(c + Vector2(-s * 0.5, s * 0.75), c + Vector2(s * 0.5, s * 0.45), o, 2.5, true)
			ci.draw_line(c + Vector2(-s * 0.5, s * 0.45), c + Vector2(s * 0.5, s * 0.75), o, 2.5, true)
		"cryo", "frozen":
			for i in 3:
				var a := PI * i / 3.0
				var d := Vector2(cos(a), sin(a)) * s
				ci.draw_line(c - d, c + d, o, 4.5, true)
				ci.draw_line(c - d, c + d, col, 2.0, true)
		"jump":
			poly(ci, PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.85, 0), c + Vector2(s * 0.35, 0), c + Vector2(s * 0.35, s * 0.9), c + Vector2(-s * 0.35, s * 0.9), c + Vector2(-s * 0.35, 0), c + Vector2(-s * 0.85, 0)]), col, o, 2.5)
		"rocket":
			poly(ci, PackedVector2Array([c + Vector2(s * 1.0, -s * 1.0), c + Vector2(s * 0.55, s * 0.1), c + Vector2(-s * 0.55, s * 0.75), c + Vector2(-s * 0.75, s * 0.55), c + Vector2(-s * 0.1, -s * 0.55)]), col, o, 2.5)
			poly(ci, PackedVector2Array([c + Vector2(-s * 0.55, s * 0.2), c + Vector2(-s * 1.0, s * 0.35), c + Vector2(-s * 0.35, s * 1.0), c + Vector2(-s * 0.2, s * 0.55)]), col.darkened(0.3), o, 2.0)
		"quake":
			poly(ci, PackedVector2Array([c + Vector2(-s, s * 0.6), c + Vector2(-s * 0.4, -s * 0.2), c + Vector2(-s * 0.1, s * 0.25), c + Vector2(s * 0.3, -s * 0.8), c + Vector2(s, s * 0.6)]), col, o, 2.5)
			ci.draw_line(c + Vector2(-s * 1.1, s * 0.85), c + Vector2(s * 1.1, s * 0.85), o, 3.0, true)
		"scatter":
			for i in 3:
				var a := -0.45 + i * 0.45
				var d := Vector2(cos(a), sin(a))
				ci.draw_line(c - Vector2(s, 0), c - Vector2(s, 0) + d * s * 1.7, o, 5.0, true)
				circle(ci, c - Vector2(s, 0) + d * s * 1.7, s * 0.28, col, o, 2.0)
		"blink":
			poly(ci, star_pts(c, s, s * 0.4, 4, 0.0), col, o, 2.5)
			ci.draw_arc(c, s * 1.1, 0.4, 1.4, 6, col, 2.0, true)
			ci.draw_arc(c, s * 1.1, PI + 0.4, PI + 1.4, 6, col, 2.0, true)
		"lance":
			poly(ci, PackedVector2Array([c + Vector2(-s, s * 0.2), c + Vector2(-s * 0.1, -s * 0.15), c + Vector2(-s * 0.25, -s * 0.5), c + Vector2(s * 1.1, -s * 0.05), c + Vector2(s * 0.1, s * 0.2), c + Vector2(s * 0.25, s * 0.55)]), col, o, 2.5)
		"thorn":
			poly(ci, star_pts(c, s, s * 0.45, 6, 0.2), col, o, 2.5)
			ci.draw_circle(c, s * 0.3, o)
		"ward":
			circle(ci, c, s * 0.95, Color(col.r, col.g, col.b, 0.35), o, 2.5)
			ci.draw_arc(c, s * 0.95, PI * 1.1, PI * 1.5, 8, col, 3.0, true)
			ci.draw_circle(c + Vector2(-s * 0.35, -s * 0.35), s * 0.15, col)
		"tether":
			ci.draw_arc(c + Vector2(0, s * 0.15), s * 0.65, 0.0, PI, 10, o, 6.0, true)
			ci.draw_arc(c + Vector2(0, s * 0.15), s * 0.65, 0.0, PI, 10, col, 3.0, true)
			ci.draw_line(c + Vector2(s * 0.65, s * 0.15), c + Vector2(s * 0.65, -s), o, 6.0, true)
			ci.draw_line(c + Vector2(s * 0.65, s * 0.15), c + Vector2(s * 0.65, -s), col, 3.0, true)
			poly(ci, PackedVector2Array([c + Vector2(-s * 0.65, s * 0.15), c + Vector2(-s * 1.05, -s * 0.3), c + Vector2(-s * 0.35, -s * 0.2)]), col, o, 2.0)
		"well":
			for i in 3:
				ci.draw_arc(c, s * (0.35 + i * 0.3), i * 1.2, i * 1.2 + PI * 1.3, 12, o, 5.0, true)
				ci.draw_arc(c, s * (0.35 + i * 0.3), i * 1.2, i * 1.2 + PI * 1.3, 12, col, 2.5, true)
		"napalm":
			poly(ci, PackedVector2Array([c + Vector2(0, -s * 1.1), c + Vector2(s * 0.75, s * 0.1), c + Vector2(s * 0.45, s * 0.9), c + Vector2(-s * 0.45, s * 0.9), c + Vector2(-s * 0.75, s * 0.1), c + Vector2(-s * 0.2, -s * 0.3)]), col, o, 2.5)
			poly(ci, PackedVector2Array([c + Vector2(0, -s * 0.1), c + Vector2(s * 0.3, s * 0.5), c + Vector2(-s * 0.3, s * 0.5)]), col.darkened(0.35), o, 1.5)
		"afterburn":
			poly(ci, PackedVector2Array([c + Vector2(-s * 0.2, -s), c + Vector2(s * 0.5, -s * 0.2), c + Vector2(s * 0.15, -s * 0.2), c + Vector2(s * 0.15, s * 0.3), c + Vector2(-s * 0.55, s * 0.3), c + Vector2(-s * 0.55, -s * 0.2), c + Vector2(-s * 0.9, -s * 0.2)]), col, o, 2.0)
			poly(ci, PackedVector2Array([c + Vector2(-s * 0.5, s * 0.45), c + Vector2(-s * 0.2, s * 1.1), c + Vector2(s * 0.1, s * 0.45)]), Color("ffb03b"), o, 1.5)
		"bunker":
			rrect(ci, Rect2(c - Vector2(s * 0.45, s), Vector2(s * 0.9, s * 2.0)), 2.0, col, o, 2.5)
			ci.draw_line(c + Vector2(-s * 0.45, -s * 0.2), c + Vector2(s * 0.45, -s * 0.2), o, 2.0)
			ci.draw_line(c + Vector2(-s * 0.45, s * 0.5), c + Vector2(s * 0.45, s * 0.5), o, 2.0)
		"mend":
			ci.draw_line(c + Vector2(-s * 0.8, s * 0.8), c + Vector2(s * 0.4, -s * 0.4), o, 7.0, true)
			ci.draw_line(c + Vector2(-s * 0.8, s * 0.8), c + Vector2(s * 0.4, -s * 0.4), col, 3.5, true)
			ci.draw_arc(c + Vector2(s * 0.55, -s * 0.55), s * 0.45, PI * 0.9, PI * 2.4, 10, o, 6.0, true)
			ci.draw_arc(c + Vector2(s * 0.55, -s * 0.55), s * 0.45, PI * 0.9, PI * 2.4, 10, col, 3.0, true)
		"drill":
			poly(ci, PackedVector2Array([c + Vector2(-s, -s * 0.6), c + Vector2(s * 1.1, 0), c + Vector2(-s, s * 0.6)]), col, o, 2.5)
			ci.draw_line(c + Vector2(-s * 0.4, -s * 0.4), c + Vector2(-s * 0.1, s * 0.35), o, 2.0)
			ci.draw_line(c + Vector2(s * 0.15, -s * 0.25), c + Vector2(s * 0.4, s * 0.2), o, 2.0)
		"cluster":
			for i in 4:
				var d := Vector2.from_angle(i * PI / 2 + PI / 4) * s * 0.55
				circle(ci, c + d, s * 0.38, col, o, 2.0)
		"homing":
			ci.draw_arc(c, s * 0.9, 0, TAU, 16, o, 5.0, true)
			ci.draw_arc(c, s * 0.9, 0, TAU, 16, col, 2.5, true)
			circle(ci, c, s * 0.35, col, o, 2.0)
			for i in 4:
				var d := Vector2.from_angle(i * PI / 2)
				ci.draw_line(c + d * s * 0.6, c + d * s * 1.15, o, 3.0)
		"barrage":
			for i in 3:
				var off := Vector2((i - 1) * s * 0.65, (1 - absf(i - 1)) * -s * 0.3)
				poly(ci, PackedVector2Array([c + off + Vector2(0, -s), c + off + Vector2(s * 0.3, -s * 0.4), c + off + Vector2(s * 0.3, s * 0.8), c + off + Vector2(-s * 0.3, s * 0.8), c + off + Vector2(-s * 0.3, -s * 0.4)]), col, o, 1.5)
		"phase":
			circle(ci, c, s * 0.85, Color(col.r, col.g, col.b, 0.25), o, 2.0)
			for i in 3:
				var y := -s * 0.5 + i * s * 0.5
				ci.draw_line(c + Vector2(-s * 0.7, y), c + Vector2(s * 0.7, y), col, 2.5)
		"disc":
			poly(ci, star_pts(c, s, s * 0.6, 6, 0.3), col, o, 2.5)
			ci.draw_circle(c, s * 0.25, o)
		"ricochet":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s, -s * 0.7), c + Vector2(-s * 0.35, s * 0.7), c + Vector2(s * 0.3, -s * 0.5), c + Vector2(s, s * 0.6)]), o, 5.0, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s, -s * 0.7), c + Vector2(-s * 0.35, s * 0.7), c + Vector2(s * 0.3, -s * 0.5), c + Vector2(s, s * 0.6)]), col, 2.5, true)
			poly(ci, PackedVector2Array([c + Vector2(s, s * 0.6) + Vector2(0, -s * 0.4), c + Vector2(s, s * 0.6) + Vector2(s * 0.35, 0), c + Vector2(s, s * 0.6) + Vector2(0, s * 0.4), c + Vector2(s, s * 0.6) + Vector2(-s * 0.35, 0)]), col, o, 1.5)
		"freeze":
			for i in 3:
				var a := PI * i / 3.0
				var d := Vector2(cos(a), sin(a)) * s
				ci.draw_line(c - d, c + d, o, 4.5, true)
				ci.draw_line(c - d, c + d, col, 2.0, true)
			circle(ci, c, s * 0.25, col, o, 1.5)
		"goo":
			poly(ci, PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.7, s * 0.2), c + Vector2(s * 0.5, s * 0.8), c + Vector2(-s * 0.5, s * 0.8), c + Vector2(-s * 0.7, s * 0.2)]), col, o, 2.5)
			ci.draw_circle(c + Vector2(-s * 0.2, s * 0.2), s * 0.18, o)
			ci.draw_circle(c + Vector2(s * 0.25, s * 0.35), s * 0.12, o)
		"leech":
			poly(ci, PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.75, s * 0.2), c + Vector2(0, s), c + Vector2(-s * 0.75, s * 0.2)]), col, o, 2.5)
			ci.draw_line(c + Vector2(0, -s * 0.3), c + Vector2(0, s * 0.4), o, 3.0)
			ci.draw_line(c + Vector2(-s * 0.35, s * 0.05), c + Vector2(s * 0.35, s * 0.05), o, 3.0)
		"meteor":
			ci.draw_line(c + Vector2(s * 1.0, -s * 1.0), c + Vector2(-s * 0.1, s * 0.1), o, 6.0, true)
			ci.draw_line(c + Vector2(s * 1.0, -s * 1.0), c + Vector2(-s * 0.1, s * 0.1), Color("ffb03b"), 3.0, true)
			circle(ci, c + Vector2(-s * 0.3, s * 0.3), s * 0.55, col, o, 2.5)
		"abduct":
			poly(ci, PackedVector2Array([c + Vector2(-s * 0.3, -s * 0.55), c + Vector2(s * 0.3, -s * 0.55), c + Vector2(s * 0.9, s), c + Vector2(-s * 0.9, s)]), Color(col.r, col.g, col.b, 0.45), o, 2.0)
			poly(ci, ellipse_pts(c + Vector2(0, -s * 0.65), s, s * 0.32, 14), col, o, 2.0)
		"twister":
			for i in 4:
				var y := -s * 0.85 + i * s * 0.55
				var w := s * (1.0 - i * 0.2)
				ci.draw_line(c + Vector2(-w, y), c + Vector2(w, y), o, 5.0, true)
				ci.draw_line(c + Vector2(-w, y), c + Vector2(w, y), col, 2.5, true)
		"swap":
			for k in [-1, 1]:
				var y: float = k * s * 0.4
				ci.draw_line(c + Vector2(-s * 0.8, y), c + Vector2(s * 0.8, y), o, 5.0, true)
				ci.draw_line(c + Vector2(-s * 0.8, y), c + Vector2(s * 0.8, y), col, 2.5, true)
				var tip := c + Vector2(s * 0.9 * k, y)
				poly(ci, PackedVector2Array([tip + Vector2(0.4 * s * k, 0), tip + Vector2(-0.1 * s * k, -s * 0.35), tip + Vector2(-0.1 * s * k, s * 0.35)]), col, o, 1.5)
		"nova":
			poly(ci, star_pts(c, s * 1.1, s * 0.5, 8, 0.0), col, o, 2.5)
			ci.draw_circle(c, s * 0.3, Color("fffbe0"))
		"emp":
			poly(ci, PackedVector2Array([c + Vector2(s * 0.2, -s * 1.1), c + Vector2(-s * 0.7, s * 0.15), c + Vector2(-s * 0.05, s * 0.15), c + Vector2(-s * 0.3, s * 1.1), c + Vector2(s * 0.7, -s * 0.2), c + Vector2(s * 0.05, -s * 0.2)]), col, o, 2.0)
			ci.draw_arc(c, s * 1.05, -0.6, 0.6, 6, col, 2.0, true)
			ci.draw_arc(c, s * 1.05, PI - 0.6, PI + 0.6, 6, col, 2.0, true)
		"ready":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.8, 0), c + Vector2(-s * 0.2, s * 0.6), c + Vector2(s * 0.9, -s * 0.7)]), o, 7.0, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.8, 0), c + Vector2(-s * 0.2, s * 0.6), c + Vector2(s * 0.9, -s * 0.7)]), col, 3.5, true)
		"ko":
			ci.draw_line(c + Vector2(-s, -s), c + Vector2(s, s), o, 7.0, true)
			ci.draw_line(c + Vector2(-s, s), c + Vector2(s, -s), o, 7.0, true)
			ci.draw_line(c + Vector2(-s, -s), c + Vector2(s, s), col, 3.5, true)
			ci.draw_line(c + Vector2(-s, s), c + Vector2(s, -s), col, 3.5, true)
		"idle":
			circle(ci, c, s * 0.7, col, o, 2.5)
			ci.draw_line(c + Vector2(-s * 0.35, 0), c + Vector2(s * 0.35, 0), o, 3.0, true)
		_:
			circle(ci, c, s * 0.6, col, o, 2.0)
