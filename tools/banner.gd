extends Node
## Renders the README pictures with the game's own drawing code:
##   Godot --path . res://tools/banner.tscn
## Writes docs/images/banner.png and docs/images/roster.png.

const SS := 2.0 # drawn this many times larger, then scaled down
const T := 1.3 # the moment in time that is drawn


func _ready() -> void:
	await _render("banner", Vector2i(1280, 480), _banner)
	await _render("roster", Vector2i(1280, 430), _roster)
	get_tree().quit()


func _render(file: String, size: Vector2i, painter: Callable) -> void:
	var vp := SubViewport.new()
	vp.size = size * int(SS)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var n := Node2D.new()
	n.draw.connect(painter.bind(n))
	vp.add_child(n)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	print("saved ", file, " ", error_string(img.save_png("res://docs/images/%s.png" % file)))
	vp.queue_free()


func _banner(n: Node2D) -> void:
	var map: Dictionary = ST.get_map(0).duplicate(true)
	map.polys = [ST.island(50, 1550, 716, 260, 2)]
	map.water = 826.0
	map.theme.sun_pos = Vector2(1180, 610)
	var pts: PackedVector2Array = map.polys[0]
	var box := Rect2(pts[0], Vector2.ZERO)
	var normals := PackedVector2Array()
	for i in pts.size():
		box = box.expand(pts[i])
		normals.append((pts[(i + 1) % pts.size()] - pts[i]).orthogonal().normalized())
	if normals[1].y > 0.0:
		for i in normals.size():
			normals[i] = -normals[i]
	var polys := [{"pts": pts, "box": box, "n": normals}]
	var sc := 0.8 * SS
	var base := Transform2D(0.0, Vector2(sc, sc), 0.0, Vector2(0, -300 * sc))
	var r := Rect2(-50, 250, 1700, 700)
	n.draw_set_transform_matrix(base)
	ArenaArt.sky(n, r, map.theme, T, map.water)
	ArenaArt.far(n, r, map.theme, T, map.water)
	ArenaArt.water_back(n, r, map.theme, T, map.water)
	ArenaArt.terrain(n, map, polys, [], T)
	ArenaArt.water_front(n, r, map.theme, T, map.water)
	var i := 0
	for kind in ST.BOTS:
		var p := Vector2(122 + i * 104.3, 716 - 21 * 1.6)
		n.draw_colored_polygon(Art.ellipse_pts(Vector2(p.x, 717), 36, 6), Color(0, 0, 0, 0.3))
		Art.bot(n, kind, p, Vector2(1 if i < 7 else -1, -0.5), T, {"scale": 1.6, "base": base, "blink": false})
		i += 1
	# the title, lettered like the menu's logo
	var f := ST.font()
	var word := ST.GAME_NAME
	var size := 170
	var x := 800.0 - (f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x - 2 * word.length()) * 0.5
	for k in word.length():
		var y := 492.0 + sin(T * 2.2 + k * 0.6) * 9.0
		n.draw_string_outline(f, Vector2(x + 5, y + 11), word[k], HORIZONTAL_ALIGNMENT_LEFT, -1, size, 30, ST.OUTLINE)
		n.draw_string_outline(f, Vector2(x, y), word[k], HORIZONTAL_ALIGNMENT_LEFT, -1, size, 26, ST.OUTLINE)
		n.draw_string(f, Vector2(x, y), word[k], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("ffcf6e").lerp(Color("ff7a3c"), float(k) / word.length()))
		x += f.get_string_size(word[k], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x - 2
	Art.text(n, Vector2(800, 572), "SIMULTANEOUS ARTILLERY BRAWL", 36, Color("fff4e0"), 12)


func _roster(n: Node2D) -> void:
	var base := Transform2D(0.0, Vector2(SS, SS), 0.0, Vector2.ZERO)
	n.draw_set_transform_matrix(base)
	n.draw_rect(Rect2(0, 0, 1280, 430), Color("1d1638"))
	var i := 0
	for kind in ST.BOTS:
		var d: Dictionary = ST.BOTS[kind]
		var r := Rect2(12 + (i % 7) * 180, 12 + (i / 7) * 207, 172, 199)
		Art.rrect(n, r, 16, (d.dark as Color).darkened(0.35), d.color, 3.0)
		n.draw_colored_polygon(Art.ellipse_pts(Vector2(r.get_center().x, r.position.y + 141), 50, 9), Color(0, 0, 0, 0.35))
		Art.bot(n, kind, Vector2(r.get_center().x, r.position.y + 92), Vector2(1, -0.5), T, {"scale": 1.85, "base": base, "blink": false})
		Art.text(n, Vector2(r.get_center().x, r.end.y - 16), str(d.name).to_upper(), 19, (d.color as Color).lightened(0.25), 6)
		i += 1
