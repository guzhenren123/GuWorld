extends RefCounted

## The base paintings, shore, talus and cliffs all use the same camera.
## Only the cosmetic brushes overlap the collision cells.
const Camera = preload("res://app/depth_camera.gd")
const Paint = preload("res://app/paint.gd")
const Water = preload("res://app/growth/field/water.gd")
const Batch = preload("res://app/growth/field/brush_batch.gd")
const GROUND := "res://art/mod/arenas/ink/"
const CRAGS := "res://art/mod/growth/crags.png"
const SPRIGS := "res://art/mod/growth/sprigs.png"
const LANDINGS := "res://art/mod/growth/landings.png"
const WASH := "res://art/mod/growth/wash.png"
const SHEET_CELL := Vector2(192, 224)
const CORNERS := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]

var _art: Paint
var _water: Water
var _wash: Texture2D
var _crags: Texture2D
var _sprigs: Texture2D
var _walls := {}
var _ground := {}
var _west := Batch.new()
var _east := Batch.new()
var _faces := Batch.new()
var _view := Rect2()


func _init(art: Paint) -> void:
	_art = art


func _load_sheets(west: String, east: String) -> void:
	# Decode independent PNGs together. The first draw consumes every job
	# through _texture on the main thread, including both ground paintings.
	for path in [Paint.SOUTH, CRAGS, SPRIGS, Water.CURRENT, Water.BANKS, west, east]:
		_art.prepare(path)
	_water = Water.new(_art)
	_wash = _art._texture(WASH)
	_crags = _art._texture(CRAGS)
	_sprigs = _art._texture(SPRIGS)


func _backdrop(c: CanvasItem, cam: Camera, band: int) -> void:
	var vp := Rect2(Vector2.ZERO, cam.viewport_size)
	var panorama := _art._texture(Paint.SOUTH)
	c.draw_rect(vp, Color("091821"))
	if panorama == null:
		return
	var blend := smoothstep(21.0, 40.0, cam.focus.x / 64.0) if band == 3 else 0.0
	var region := panorama.get_size() * 0.5
	var drift := Vector2(cam.focus.x * 0.015, cam.focus.y * 0.032)
	var shift := Vector2(clampf(drift.x, 0, 62), clampf(drift.y, 0, 32)) + Vector2(6, 6)
	var origin := Vector2.ZERO if band == 3 else Vector2(region.x, 0)
	var src := Rect2(origin + shift, region - Vector2(74, 46))
	var tint := Color("97b7a8") if band == 3 else (Color("8898ae") if band == 4 else Color("538e98"))
	c.draw_texture_rect_region(panorama, vp, src, tint)
	if blend > 0:
		src.position = Vector2(0, region.y) + shift
		c.draw_texture_rect_region(panorama, vp, src, Color(Color("e6ac7e"), blend))
	c.draw_polygon([vp.position, Vector2(vp.end.x, 0), vp.end, Vector2(0, vp.end.y)],
		[Color("0a24242a"), Color("0a202046"), Color("071725e9"), Color("041923cd")])


func _light(c: CanvasItem, p: Vector2, radius: Vector2, tint: Color) -> void:
	if _wash != null:
		c.draw_texture_rect(_wash, Rect2(p - radius, radius * 2), false, tint)


func ground(c: CanvasItem, m: Dictionary) -> void:
	var cam: Camera = m.camera
	var west_path := GROUND + ("qingmao.png" if m.band == 3 else "stone_forest.png")
	var east_path := GROUND + ("huanglong.png" if m.band == 3 else "white_bone.png")
	if _water == null:
		_load_sheets(west_path, east_path)
	_view = Rect2(Vector2.ZERO, cam.viewport_size)
	_backdrop(c, cam, m.band)
	_walls.clear()
	_ground.clear()
	var wet := {}
	var landings := []
	for cell: Dictionary in m.cells.values():
		if cell.band != m.band:
			continue
		if cell.symbol in ["#", "+"] and not cell.bridge:
			_walls[cell.center] = cell
		else:
			_ground[cell.center] = cell
			if cell.symbol in ["W", "A", "v", "R"]:
				landings.append(cell)
			if cell.wet or cell.bridge:
				wet[cell.center] = cell
	var west := _art._texture(west_path)
	var east := _art._texture(east_path)
	for cell: Dictionary in _ground.values():
		if _inside(cam, cell, 0.78):
			_bed(c, cam, cell, west, east)
	_west.flush(c, west)
	_east.flush(c, east)
	for cell in landings:
		_landing(c, cam, cell)
	# Lay the dark rock underneath *all* cliff faces. Painting an opaque
	# cell between two faces would crop the talus of its previous neighbour.
	for cell: Dictionary in _walls.values():
		if _inside(cam, cell, 0.81):
			_core(c, cam, cell)
	_water.draw(c, m, wet)
	# A soft footprint outlasts the rim of each rock. A breach instantly
	# removes its own shadow, including after a save switch or rewind.
	for cell: Dictionary in _walls.values():
		if not _inside(cam, cell, 1.24):
			continue
		var p := cam.project(cell.center)
		var s: float = cam.scale_at(cell.center) * cell.rect.size.x / 64.0
		_light(c, p + Vector2(6, 12) * s, Vector2(67, 50) * s, Color("06111ef0"))
		if cell.symbol == "+":
			_light(c, p, Vector2(72, 52) * s, Color("ff9d364d"))
	for cell: Dictionary in _ground.values():
		if cell.breach or cell.symbol not in [".", "~"] or cell.warning != "":
			_detail(c, cam, cell, m.time)
		elif not cell.wet and not cell.bridge and _inside(cam, cell, 1.1):
			_scatter(c, cam, cell)


func _landing(c: CanvasItem, cam: Camera, cell: Dictionary) -> void:
	var sheet := _art._texture(LANDINGS)
	if sheet == null:
		return
	var index := 1 if cell.symbol == "A" else (0 if cell.band == 3 else 2)
	var r: Rect2 = cell.rect
	var quad := cam.project_ground_rect(r.grow(r.size.x)).slice(0, 4)
	var uv := PackedVector2Array()
	for corner in CORNERS:
		uv.append((Vector2(index, 0) + corner) / Vector2(3, 1))
	c.draw_colored_polygon(quad, Color("ffffffbb"), uv, sheet)
	_light(c, cam.project(cell.center), r.size * Vector2(0.93, 0.65) * cam.scale_at(cell.center),
		Color("041725c8"))


func _inside(cam: Camera, cell: Dictionary, margin: float) -> bool:
	return _view.grow(cell.rect.size.x * margin * cam.scale_at(cell.center)).has_point(cam.project(cell.center))


func _core(c: CanvasItem, cam: Camera, cell: Dictionary) -> void:
	var p: Vector2 = cell.center
	var unit: float = cell.rect.size.x
	var shape := PackedVector2Array()
	for i in 4:
		var corner: Vector2 = CORNERS[i] - Vector2.ONE * 0.5
		var normal: Vector2 = Water.STEPS[i]
		var edge := p + normal * unit
		var a := corner
		var b := normal * 0.5
		if not _walls.has(edge):
			a -= normal * 0.06
			b += normal * (0.023 * (cell.variant % 4) - 0.04)
		var previous: Vector2 = Water.STEPS[(i + 3) % 4]
		if not _walls.has(p + previous * unit):
			a -= previous * 0.06
		shape.append(cam.project(p + a * unit))
		shape.append(cam.project(p + b * unit))
	c.draw_colored_polygon(shape, Color("422824") if cell.symbol == "+" else Color("101f2a"))


func _bed(c: CanvasItem, cam: Camera, cell: Dictionary, west: Texture2D, east: Texture2D) -> void:
	# Sampling the same painting at a shared corner hides the grid. The two
	# banks cross-fade over the middle of the valley, never on a site change.
	var r: Rect2 = cell.rect
	var start := r.position / r.size
	var quad := PackedVector2Array()
	var uv := PackedVector2Array()
	var uv_east := PackedVector2Array()
	var base := PackedColorArray()
	var blend := PackedColorArray()
	var tint := Color(1.30, 1.39, 1.17)
	var river := Color(1.15, 1.15, 1.02)
	if cell.band == 4:
		tint = Color(1.15, 1.27, 1.22)
		river = Color(0.89, 0.99, 1.03)
	elif cell.band != 3:
		tint = Color(0.56, 1.20, 1.19)
		river = Color(0.52, 0.84, 1.11)
	for corner in CORNERS:
		var tile: Vector2 = start + corner
		quad.append(cam.project(r.position + r.size * corner))
		var y := pingpong(tile.y / 15.0, 1.0)
		uv.append(Vector2(pingpong(tile.x / 36.0, 1.0), y))
		uv_east.append(Vector2(pingpong((tile.x - 25.0) / 36.0, 1.0), y))
		var light := 0.98 + 0.075 * sin(tile.x * 0.76 + tile.y * 0.64) + 0.065 * cos(tile.y * 1.46)
		base.append(Color(tint * light, 1.0))
		blend.append(Color(river * light, smoothstep(25.0, 36.0, tile.x + sin(tile.y * 0.65))))
	if west == null or east == null:
		c.draw_colored_polygon(quad, Color("667573"))
		return
	if start.x < 37.0:
		_west.quad(quad, base, uv)
	if start.x >= 23.0:
		_east.quad(quad, blend, uv_east)


func _scatter(c: CanvasItem, cam: Camera, cell: Dictionary) -> void:
	var n: int = cell.variant
	var foot: Vector2 = cell.center
	var unit: float = cell.rect.size.x
	var s := cam.scale_at(foot) * unit / 64.0
	var p := cam.project(foot)
	if n % 5 == 0 and cell.band == 3:
		# Leaves on the old mountain road and seed heads on the ochre bank.
		for i in range(2 + n % 4):
			var angle := n * 0.73 + i * 3.55
			var tip := p + Vector2(sin(angle) * 24, cos(angle * 1.79) * 15) * s
			var axis := Vector2.from_angle(angle) * s * 5
			var side := axis.orthogonal() * 0.37
			var color := Color("edbd6bbd") if i % 2 else Color("dcd791ca")
			c.draw_colored_polygon([tip - axis, tip + side, tip + axis, tip - side * 0.36], color)
	if n % 4 != 0:
		return
	for direction in Water.STEPS:
		var near: Vector2 = foot + direction * unit
		if _walls.has(near) and _walls[near].symbol == "#":
			var row := _flora(cell)
			var scale := (0.32 + (n % 11) * 0.016) * s
			_brush(c, _sprigs, row, n >> 2, cam.project(foot.lerp(near, 0.4)), scale)
			break


static func _flora(cell: Dictionary) -> int:
	var east: bool = cell.center.x / cell.rect.size.x > 30 + cell.variant % 9 - 4
	if cell.band == 3:
		return 1 if east else 0
	return 3 if east or cell.band >= 5 else 2


func _detail(c: CanvasItem, cam: Camera, cell: Dictionary, t: float) -> void:
	var p := cam.project(cell.center)
	var s: float = cam.scale_at(cell.center) * cell.rect.size.x / 64.0
	if cell.breach:
		# Talus stays on the shoulders of the opening. Keep the centre
		# readable even when the channel fills with water.
		for side in [-1, 1]:
			_brush(c, _sprigs, 4, cell.variant + side, p + Vector2(0, 16 * side) * s,
				s * 0.83, Color.WHITE if not cell.wet else Color("99c0bbba"))
	elif cell.symbol in ["W", "R", "A", "G", "v", "S", "F"]:
		var tint := Color("ffcd7375") if cell.symbol in ["A", "G", "R", "S"] else Color("a2ffe56a")
		_light(c, p, Vector2(105, 64) * s, tint)
	if cell.warning != "":
		_wet_line(c, cam, cell, t, s)


func _wet_line(c: CanvasItem, cam: Camera, cell: Dictionary, time: float, scale: float) -> void:
	var pulse := 0.5 + 0.5 * sin(time * 9.0)
	var r: Rect2 = cell.rect
	var p := cam.project(cell.center)
	_light(c, p, Vector2(49, 38) * scale, Color(0.42, 1.0, 0.82, 0.21 + pulse * 0.28))
	# Mark every affected foot, tracing one luminous rim around adjacent warnings.
	for i in 4:
		var next: Dictionary = _ground.get(cell.center + Water.STEPS[i] * r.size, {})
		if next.get("warning", "") == cell.warning:
			continue
		var a := cam.project(r.position + CORNERS[i] * r.size)
		var b := cam.project(r.position + CORNERS[(i + 1) % 4] * r.size)
		var mid: Vector2 = a.lerp(b, 0.5) - Water.STEPS[i] * scale * 2.0
		var line := PackedVector2Array([a, mid, b])
		c.draw_polyline(line, Color("033748be"), 7 * scale, true)
		c.draw_polyline(line, Color("63f5e1cc"), (3.5 + 2 * pulse) * scale, true)
		c.draw_polyline(line, Color("ffedb4"), 1.5 * scale, true)
	for i in 2:
		var a := p + Vector2(-8, -4 + i * 4 - pulse * 3) * scale
		var wave := PackedVector2Array([a, a + Vector2(5, -1.8) * scale, a + Vector2(11, 0) * scale,
			a + Vector2(16, -1.8) * scale])
		c.draw_polyline(wave, Color("073443ce"), 3.4 * scale, true)
		c.draw_polyline(wave, Color("ffe7a6"), 1.65 * scale, true)


static func _brush(c: CanvasItem, sheet: Texture2D, row: int, n: int, foot: Vector2,
		s: float, color := Color.WHITE) -> void:
	if sheet == null:
		return
	var src := Rect2(Vector2(n & 7, row) * SHEET_CELL, SHEET_CELL)
	var dst := Rect2(foot - Vector2(48, 87) * s, SHEET_CELL * (0.5 * s))
	c.draw_texture_rect_region(sheet, dst, src, color)


func cliff(c: CanvasItem, cam: Camera, cell: Dictionary, time: float) -> void:
	var r: Rect2 = cell.rect
	var foot: Vector2 = cell.center
	var n: int = cell.variant
	var unit := r.size.x
	var weak: bool = cell.symbol == "+"
	var row := 3 if weak else clampi(cell.band - 3, 0, 2)
	var exposed := _ground.has(foot + Vector2.DOWN * unit)
	var foreground := _ground.has(foot + Vector2.UP * unit)
	var p := cam.project(foot)
	var s := cam.scale_at(foot) * unit / 64.0
	if p.x < -80.0 * s or p.x > _view.end.x + 80.0 * s or p.y < -42.0 * s or p.y > _view.end.y + 170.0 * s:
		return
	# The cliff face is a tapered plane: the foot sits on the near edge,
	# the crown recedes to the far edge and rises above the floor. Lower
	# foreground shelves leave the navigable row behind them visible.
	var lift: float = cell.height * (0.54 if foreground else 1.45)
	if not foreground and exposed and not weak:
		lift += unit * 0.24
	var left := r.position.x - unit * (0.21 + (n % 4) * 0.025)
	var right := r.end.x + unit * (0.22 + (n % 5) * 0.02)
	var back := r.position.y + unit * (0.12 if foreground else -0.08)
	var front := r.end.y + unit * 0.14
	# The lip projects towards the viewer. The crown slopes away from it
	# while the face drops almost vertically to the foot. Their common edge
	# has identical UVs, so panning changes perspective without a seam.
	if _crags != null:
		var lip := foot.y + unit * 0.27
		var tilt := unit * (0.03 * (n % 7) - 0.09)
		var a := cam.project(Vector2(left + tilt, back), lift)
		var b := cam.project(Vector2(right + tilt, back), lift)
		var d := cam.project(Vector2(left - unit * 0.045, lip), lift * 0.81)
		var e := cam.project(Vector2(right + unit * 0.045, lip), lift * 0.81)
		var origin := Vector2(n & 7, row) / Vector2(8, 4)
		var span := Vector2(0.125, 0)
		var cut := origin + Vector2(0, 0.138)
		var end := origin + Vector2(0, 0.25)
		var shade := 1.0 if weak or exposed else 0.71
		shade += 0.1 * sin(foot.x * 0.011 + foot.y * 0.014)
		var sun := Color(Color(1.19, 1.18, 1.08) * shade, 1.0)
		var edge := Color(Color(1.00, 1.04, 1.08) * shade, 1.0)
		var base := Color(Color(0.72, 0.82, 0.93) * shade, 1.0)
		_faces.quad([a, b, e, d], [sun, sun, edge, edge], [origin, origin + span, cut + span, cut])
		_faces.quad([d, e, cam.project(Vector2(right, front)), cam.project(Vector2(left, front))],
			[edge, edge, base, base], [cut, cut + span, end + span, end])
	if weak:
		finish_cliffs(c)
		_seam(c, p, s, cell, time)
	elif not foreground and n % (2 if row == 0 else 5) == 0:
		finish_cliffs(c)
		var top := cam.project(foot, lift * 0.78)
		var factor := (0.70 + (n % 17) * 0.025) * s
		_brush(c, _sprigs, _flora(cell), n >> 3, top + Vector2(n % 23 - 11, 4) * s, factor)


func finish_cliffs(c: CanvasItem) -> void:
	_faces.flush(c, _crags)


func _seam(c: CanvasItem, p: Vector2, s: float, cell: Dictionary, time: float) -> void:
	var n: int = cell.variant
	var seam := p + Vector2(n % 17 - 10, -12) * s
	_light(c, seam, Vector2(36, 30) * s, Color(1.0, 0.61, 0.18, 0.2 + 0.1 * sin(time * 2 + n)))
	for i in 3:
		var u := fposmod(time * 0.52 + n * 0.71 + i / 3.0, 1.0)
		var pos := seam + Vector2(i * 7 - 8 + sin(u * 4.0), u * 32) * s
		c.draw_circle(pos, (1.9 - u) * s, Color(1.0, 0.87, 0.54, 1.0 - u))
	if cell.warning != "":
		var drip := p + Vector2(3, 21) * s
		c.draw_line(seam, drip, Color("97efdc"), 2 * s, true)
		c.draw_circle(seam.lerp(drip, fposmod(time * 1.4, 1.0)), 3 * s, Color("97efdc"))
