extends RefCounted

const Camera = preload("res://app/depth_camera.gd")
const Paint = preload("res://app/paint.gd")
const Art = preload("res://app/dungeon/dungeon_art.gd")
const Landmarks = preload("res://app/growth/field/landmarks.gd")
const Landscape = preload("res://app/growth/field/landscape.gd")
const INK := Color("101d26")
const PALE := Color("ffe5af")
const JADE := Color("97efdc")

var _art: Paint
var _landscape: Landscape
var _font: Font


func draw(c: CanvasItem, m: Dictionary, hero := {}) -> void:
	if _art == null:
		_art = Paint.new()
		_art.smooth_motion = true
		_landscape = Landscape.new(_art)
	var cam: Camera = m.camera
	var viewport := Rect2(Vector2.ZERO, cam.viewport_size)
	_landscape.ground(c, m)
	for area in m.areas:
		_area(c, m, area)
	if m.wheel or m.tracks:
		Landmarks.bank(c, m)
	for actor in m.actors:
		if actor.kind == "projectile" and actor.target.is_finite():
			_warning(c, actor)
	for obj in m.objects:
		if obj.type == "tile" and not obj.cell.door.is_empty():
			_landscape.finish_cliffs(c)
			_door(c, cam, obj.cell, m.time)
			continue
		if obj.type == "tile" and not obj.cell.bridge and obj.cell.symbol in ["#", "+"]:
			_landscape.cliff(c, cam, obj.cell, m.time)
			continue
		_landscape.finish_cliffs(c)
		if obj.type == "loot":
			_loot(c, obj, m.time)
			continue
		if obj.type == "actor":
			_actor(c, obj, hero)
			continue
		var cell: Dictionary = obj.cell
		if cell.bridge:
			_bridge(c, cam, cell, (m.band - cell.band) * m.rise)
		else:
			Landmarks.draw(c, cam.project(cell.center), cam.scale_at(cell.center), cell, m)
	_landscape.finish_cliffs(c)
	_vignette(c, viewport)
	for area in m.areas:
		if area.anchor.is_finite() and area.mode != "active":
			var width: float = area.label.length() * 16 + 30
			var tag := Rect2(area.anchor - Vector2(width * 0.5, 111), Vector2(width, 30))
			var color := PALE if area.focused else Color("bfd0d9") if area.mode == "locked" else JADE
			_tag(c, tag, area.label, color)
	if not m.arrow.is_empty():
		_arrow(c, m.arrow)
	# Integrated play has its own location and guidance banner. The standalone
	# terrain viewer still owns its caption and sample character.
	if hero.is_empty():
		_caption(c, m)


static func _area(c: CanvasItem, m: Dictionary, area: Dictionary) -> void:
	var color := PALE if area.focused else JADE
	if area.mode == "active":
		color = Color("ff9676")
	elif area.mode == "locked":
		color = Color("b0c6d7")
	var strong: bool = area.focused or area.mode == "active"
	for key in area.cells:
		var quad := _quad(m.camera, m.cells[key].rect)
		c.draw_colored_polygon(quad, Color(color, 0.12 if strong else 0.05))
		for i in 4:
			if area.cells[key] & (1 << i):
				c.draw_line(quad[i], quad[(i + 1) % 4], Color(color, 0.9 if strong else 0.5),
					3.0 if strong else 1.5, true)


static func _warning(c: CanvasItem, shot: Dictionary) -> void:
	var from: Vector2 = shot.screen
	var to: Vector2 = shot.target
	if from.distance_to(to) < 2:
		return
	var direction := from.direction_to(to)
	var side := direction.orthogonal() * 5.0
	var back := to - direction * minf(10, from.distance_to(to))
	c.draw_line(from, to, Color("f34b2542"), 36 * shot.scale, true)
	c.draw_line(from, to, Color("ff6949"), 2.0, true)
	c.draw_polyline([back + side, to, back - side], Color("ffdf9c"), 2.5, true)


static func door_plaque(p: Vector2, scale: float, label: String) -> Rect2:
	var width := maxf(76, label.length() * 16 + 30)
	return Rect2(p - Vector2(width * 0.5, 48 * scale + 28), Vector2(width, 30))


func _tag(c: CanvasItem, box: Rect2, label: String, color: Color) -> void:
	Art.panel(c, box, Color(color, 0.82), Color("0a1f24f7"), 6)
	for side in [-1, 1]:
		Art.diamond(c, box.get_center() + Vector2(side * (box.size.x * 0.5 - 9), 0), 2.8, color)
	c.draw_string(_caption_font(), box.position + Vector2(0, 21), label,
		HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 16, color)


func _door(c: CanvasItem, cam: Camera, cell: Dictionary, time: float) -> void:
	var door: Dictionary = cell.door
	var p := cam.project(cell.center)
	var s: float = cam.scale_at(cell.center) * cell.rect.size.x / 64.0
	var inward: Vector2 = door.get("inward", Vector2.RIGHT)
	var axis := (cam.project(cell.center + inward * cell.rect.size.x) - p).normalized()
	var across := axis.orthogonal()
	if door.open:
		# The two stone sills leave an uninterrupted strip of walkable ground.
		for side in [-1, 1]:
			var sill: Vector2 = p + across * 20 * side * s
			c.draw_line(sill - axis * 26 * s, sill + axis * 26 * s, INK, 5 * s)
			c.draw_line(sill - axis * 23 * s, sill + axis * 23 * s, JADE, 1.5 * s)
		return
	var locked: bool = not door.reason.is_empty()
	var color := Color("da9275") if locked else (PALE if door.near else JADE)
	if locked:
		Art.diamond(c, p + Vector2.UP * 13 * s, 24 * s, Color("101d26da"))
		c.draw_arc(p + Vector2.UP * 17 * s, 8 * s, PI, TAU, 12, color, 3 * s, true)
		Art.panel(c, Rect2(p - Vector2(12, 18) * s, Vector2(24, 17) * s), color, Color("65332a"), 3 * s)
		c.draw_circle(p + Vector2.UP * 11 * s, 3 * s, PALE)
		c.draw_line(p - Vector2(0, 11) * s, p - Vector2(0, 6) * s, PALE, 2 * s, true)
		return
	if door.near:
		c.draw_circle(p + Vector2.UP * 19 * s, 38 * s, Color(PALE, 0.18), true, -1, true)
	_art.draw_file(c, door.portal, p - Vector2(0, 18) * s, Vector2(65, 68) * s)
	if door.near:
		# Lead the eye through the threshold in the actual direction of travel.
		var lead := p + Vector2.DOWN * 12 * s + axis * (sin(time * 4) * 3 - 2) * s
		for i in 2:
			var tip := lead - axis * i * 12 * s
			var tail := tip - axis * 8 * s
			var chevron := PackedVector2Array([tail + across * 9 * s, tip, tail - across * 9 * s])
			c.draw_polyline(chevron, INK, 7 * s, true)
			c.draw_polyline(chevron, PALE if i == 0 else JADE, 3.5 * s, true)
	_tag(c, door_plaque(p, s, door.label), door.label, color)


static func _arrow(c: CanvasItem, arrow: Dictionary) -> void:
	var tip: Vector2 = arrow.tip
	var forward: Vector2 = arrow.direction
	var side := forward.orthogonal()
	var back := tip - forward * 24
	var notch := tip - forward * 15
	var left := back + side * 13
	var right := back - side * 13
	c.draw_polyline([left, tip, right, notch, left], INK, 5.5, true)
	c.draw_colored_polygon([left, tip, notch], Color("fff4bd"))
	c.draw_colored_polygon([right, tip, notch], Color("efad51"))
	c.draw_line(notch, tip, PALE, 1.7, true)
	var tail := tip - forward * 26
	Art.diamond(c, tail, 6, INK)
	Art.diamond(c, tail, 4, JADE)


static func _quad(cam: Camera, r: Rect2, h := 0.0) -> PackedVector2Array:
	return PackedVector2Array([cam.project(r.position, h), cam.project(Vector2(r.end.x, r.position.y), h),
		cam.project(r.end, h), cam.project(Vector2(r.position.x, r.end.y), h)])


static func _bridge(c: CanvasItem, cam: Camera, cell: Dictionary, elevation: float) -> void:
	var rect: Rect2 = cell.rect
	var alpha := 0.96 if elevation == 0 else 0.26
	var w := rect.size.x / 4
	for i in 4:
		var plank := Rect2(rect.position + Vector2(w * i, 0), Vector2(w * 0.73, rect.size.y))
		var board := _quad(cam, plank, elevation)
		var wood := Color(Color("b47c4d") if i % 2 else Color("935e3d"), alpha)
		c.draw_polygon(board, [wood.lightened(0.17), wood, wood.darkened(0.35), wood.darkened(0.1)])
		c.draw_line(board[0], board[3], Color(PALE, alpha * 0.85), 1.3, true)
		c.draw_line(board[1], board[2], Color(INK, alpha), 1.6, true)
		for j in 3:
			var k := (j + 1) * 0.23
			var a := board[0].lerp(board[1], k)
			var b := board[3].lerp(board[2], k)
			c.draw_polyline([a, a.lerp(b, 0.4) + Vector2(sin(i + j), 0), b], Color(INK, 0.29 * alpha), 0.9, true)
		for k in [0.12, 0.88]:
			var stud := board[0].lerp(board[3], k).lerp(board[1].lerp(board[2], k), 0.5)
			c.draw_circle(stud, 1.9, Color(INK, alpha))
			c.draw_circle(stud - Vector2.ONE * 0.6, 0.94, Color(PALE, alpha))
	var corners := _quad(cam, rect, elevation)
	for i in [0, 2]:
		c.draw_line(corners[i], corners[i + 1], Color(INK, alpha), 5, true)
		c.draw_line(corners[i], corners[i + 1], Color(PALE, alpha), 1.3, true)


func _loot(c: CanvasItem, item: Dictionary, time: float) -> void:
	var s: float = item.scale
	var p: Vector2 = item.screen
	var color := JADE if item.kind in ["spring", "fruit"] else PALE
	var large: bool = not item.label.is_empty()
	var size := (43.0 if large else 24.0) * s
	var at := p - Vector2(0, size * 0.45 + sin(time * 3.5 + p.x * 0.015) * 2.0)
	c.draw_circle(at, size * 0.58, Color(color, 0.16))
	if large:
		c.draw_arc(at, size * 0.58, 0, TAU, 36, Color(color, 0.84), 1.4, true)
		var width: float = item.label.length() * 16 + 30
		_tag(c, Rect2(at.x - width * 0.5, at.y - size * 0.6 - 34, width, 30), item.label, JADE if item.near else color)
	match item.kind:
		"spring", "fruit":
			c.draw_circle(at, size * 0.36, Color("1b6850"))
			for dir in [Vector2.RIGHT, Vector2.DOWN]:
				c.draw_line(at - dir * size * 0.23, at + dir * size * 0.23, JADE, size * 0.13, true)
		"chest", "pack":
			var box := Rect2(at - Vector2(0.48, 0.32) * size, Vector2(0.96, 0.64) * size)
			Art.panel(c, box, PALE, Color("783d26" if item.kind == "chest" else "27544d"), 4)
			c.draw_line(at - Vector2.RIGHT * size * 0.46, at + Vector2.RIGHT * size * 0.46, PALE, 2.0)
			Art.diamond(c, at, size * 0.15, PALE)
		_:
			var icon: String = {"mine": "primeval_mine", "rough": "rough_middle"}.get(item.kind, "primeval_stone")
			_art.draw_file(c, "res://art/mod/ui/%s.png" % icon, at, Vector2.ONE * size)


func _actor(c: CanvasItem, item: Dictionary, hero: Dictionary) -> void:
	var p: Vector2 = item.screen
	var s: float = item.scale
	var tint := Color.WHITE if item.local else Color("88c5d58a")
	if item.kind == "projectile":
		if item.hostile:
			c.draw_circle(p, 9.0 * s, Color("942e27"))
			c.draw_circle(p, 7.0 * s, Color("ff633d"))
			c.draw_circle(p, 3.5 * s, PALE)
		else:
			c.draw_circle(p, 5.0 * s, tint * JADE)
		return
	c.draw_line(p - Vector2(11, 0) * s, p + Vector2(11, 0) * s, Color(INK, tint.a * 0.72), 7 * s, true)
	if item.kind == "player":
		c.draw_arc(p, 17 * s, 0.16, PI - 0.16, 20, JADE, 1.5 * s, true)
		if _art.sprite(c, hero.get("sprite", "fang_yuan/academy_idle"), p, Vector2.ONE * 63 * s, hero.get("left", false), tint,
				0.0, Vector2.ONE, Vector2.ZERO, 0.0, 0.95):
			return
		if _art.draw_file(c, hero.get("icon", ""), p - Vector2(0, 26) * s, Vector2.ONE * 55 * s, tint):
			return
	elif item.kind == "enemy":
		if item.boss or item.elite:
			var accent := Color("ff7050") if item.boss else PALE
			var size := 36 if item.boss else 25
			c.draw_arc(p, size * s, 0, TAU, 36, INK, 5 * s, true)
			c.draw_arc(p, size * s, 0, TAU, 36, accent, 2.5 * s, true)
			s *= 1.55 if item.boss else 1.15
		if item.spawning:
			c.draw_arc(p, 21 * s, 0, TAU, 24, PALE, 2 * s, true)
			tint.a *= 0.69
		elif item.local and not item.boss and (item.elite or item.health < 1.0):
			var rail := Rect2(p - Vector2(19, 56) * s, Vector2(38, 4) * s)
			c.draw_rect(rail.grow(1), INK)
			rail.size.x *= item.health
			c.draw_rect(rail, PALE if item.elite else Color("ff846e"))
		if _art.draw_file(c, item.icon, p - Vector2(0, 22) * s, Vector2(72, 52) * s, tint):
			return
	c.draw_colored_polygon([p - Vector2(14, 0) * s, p - Vector2(0, 38) * s,
		p + Vector2(14, 0) * s], tint * JADE)
	c.draw_circle(p + Vector2.UP * 36 * s, 8 * s, tint * PALE)


static func _vignette(c: CanvasItem, viewport: Rect2) -> void:
	var corners := [viewport.position, Vector2(viewport.end.x, 0), viewport.end, Vector2(0, viewport.end.y)]
	var edge := Color("04141ca6")
	var clear := Color(edge, 0.0)
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		c.draw_polygon([a, b, b.lerp(viewport.get_center(), 0.48), a.lerp(viewport.get_center(), 0.48)],
			[edge, edge, clear, clear])


func _caption_font() -> Font:
	if _font == null:
		var font := FontFile.new()
		font.data = FileAccess.get_file_as_bytes("res://art/mod/fonts/ri_serif_bold.otf")
		var fallback := SystemFont.new()
		fallback.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans CJK SC"])
		font.fallbacks = [fallback]
		_font = font
	return _font


func _caption(c: CanvasItem, m: Dictionary) -> void:
	if m.title.is_empty() and m.hint.is_empty():
		return
	_caption_font()
	var width: float = m.camera.viewport_size.x - 68
	c.draw_line(Vector2(24, 24), Vector2(24, 52), PALE, 2.0)
	for line in [[m.title, Vector2(36, 48), 25, PALE], [m.hint, Vector2(36, 78), 17, Color("e0f3e5")]]:
		if not line[0].is_empty():
			c.draw_string_outline(_font, line[1], line[0], HORIZONTAL_ALIGNMENT_LEFT, width, line[2], 5, INK)
			c.draw_string(_font, line[1], line[0], HORIZONTAL_ALIGNMENT_LEFT, width, line[2], line[3])
