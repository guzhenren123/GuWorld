extends RefCounted

## Water is a sheet in world space. Shore paint goes down in a second pass:
## an inner bend must be able to overlap both of the adjoining wet cells.
const Camera = preload("res://app/depth_camera.gd")
const Paint = preload("res://app/paint.gd")
const Batch = preload("res://app/growth/field/brush_batch.gd")
const CURRENT := "res://art/mod/growth/current.png"
const BANKS := "res://art/mod/growth/banks.png"
const STEPS := [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]
const CORNERS := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]

var _current: Texture2D
var _banks: Texture2D
var _panorama: Texture2D
var _bed := Batch.new()
var _reflections := Batch.new()
var _overlay := Batch.new()
var _shoreline := Batch.new()


func _init(art: Paint) -> void:
	_current = art._texture(CURRENT)
	_banks = art._texture(BANKS)
	_panorama = art._texture(Paint.SOUTH)


## Bits 0-3: exposed sides N/E/S/W. Bits 4-7: reentrant corners NW/NE/SE/SW.
## Only the presented, unobscured layer participates. This also works across
## two layouts with different origins but a shared cell size.
static func shore_mask(wet: Dictionary, p: Vector2, size: float) -> int:
	var bits := 0
	for i in 4:
		if not wet.has(p + STEPS[i] * size):
			bits |= 1 << i
	for i in 4:
		var previous := (i + 3) % 4
		if (bits & ((1 << previous) | (1 << i))) == 0 \
				and not wet.has(p + (STEPS[previous] + STEPS[i]) * size):
			bits |= 16 << i
	return bits


func draw(c: CanvasItem, m: Dictionary, wet: Dictionary) -> void:
	if wet.is_empty():
		return
	var cam: Camera = m.camera
	var flow := Vector2.RIGHT if m.gate == "west" else Vector2.UP
	# Gather depth at shared vertices. The banks are shallower; there is no
	# rectangular colour step where two different depths meet.
	var depths := {}
	var frozen := {}
	var live := {}
	var view := Rect2(Vector2.ZERO, cam.viewport_size)
	var visible := []
	for cell: Dictionary in wet.values():
		var pad: float = cell.rect.size.x * cam.scale_at(cell.center)
		if view.grow(pad).has_point(cam.project(cell.center)):
			visible.append(cell)
		if cell.ice:
			frozen[cell.center] = cell
		elif cell.live:
			live[cell.center] = cell
		for corner in CORNERS:
			var vertex: Vector2 = cell.rect.position + corner * cell.rect.size
			depths[vertex] = depths.get(vertex, 0.0) + 0.25 * cell.depth
	for cell: Dictionary in visible:
		_pool(c, cam, cell, m.time, flow, depths)
	_bed.flush(c, _current)
	_reflections.flush(c, _panorama)
	_overlay.flush(c, null)
	for cell: Dictionary in visible:
		var size: float = cell.rect.size.x
		var mask := shore_mask(wet, cell.center, size)
		if mask and _banks != null:
			var quad := cam.project_ground_rect(cell.rect.grow(size * 12 / 128.0)).slice(0, 4)
			var turn: int = cell.variant % 4
			if mask & 15:
				_shore(quad, mask & 15, turn)
			if mask >> 4:
				_shore(quad, 16 + (mask >> 4), turn)
		if not cell.ice and not cell.live and not cell.bridge and _banks != null:
			_ripples(cam, cell, m.time, flow)
	_shoreline.flush(c, _banks)
	for cell: Dictionary in visible:
		if cell.ice or cell.live:
			_fracture(c, cam, cell, m.time, frozen if cell.ice else live)
		elif not cell.bridge and cell.rect.has_point(m.player):
			_wake(c, cam, m.player, m.time)


func _shore(quad: PackedVector2Array, mask: int, turn: int) -> void:
	# Rotate the cut and its texture together to vary pebbles on long banks.
	var bits := mask & 15
	var index := (mask & 16) | (((bits << turn) | (bits >> (4 - turn))) & 15)
	var uv := PackedVector2Array()
	var start := Vector2(index % 4, index >> 2)
	for i in 4:
		uv.append((start + CORNERS[(i + turn) % 4]) / Vector2(4, 8))
	_shoreline.quad(quad, [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE], uv)


func _pool(c: CanvasItem, cam: Camera, cell: Dictionary, time: float, flow: Vector2, depths: Dictionary) -> void:
	var r: Rect2 = cell.rect
	var t := 0.0 if cell.ice else time
	var shades := PackedColorArray()
	var quad := PackedVector2Array()
	var uv := PackedVector2Array()
	var reflection := PackedVector2Array()
	var glints := PackedColorArray()
	var surface := PackedColorArray()
	# Repeat a six-cell patch. Displacements use absolute coordinates so the
	# same shared vertex is warped identically regardless of the drawing order.
	var start := r.position / r.size
	var shift := (start + flow * t * 0.29).posmod(6.0)
	for corner in CORNERS:
		var xy: Vector2 = start + corner
		var world: Vector2 = r.position + corner * r.size
		quad.append(cam.project(world))
		var deep := clampf(depths[world] * 0.76, 0.0, 1.0)
		shades.append(Color(1.64, 1.48, 1.15, 0.65).lerp(Color(0.32, 0.63, 0.84, 0.98), deep))
		var crest := sin(xy.x * 1.18 + xy.y * 1.62 - t * 1.15)
		var swell := cos(xy.y * 2.23 - xy.x * 0.57 + t * 1.43)
		uv.append((shift + corner + Vector2(crest, swell) * 0.16 + Vector2.ONE * 2.0) / 12.0)
		var offset := Vector2(0.0, 0.5) if cell.band == 3 else Vector2(0.5, 0.0)
		reflection.append(offset + Vector2(0.25, 0.25) + Vector2(
			0.19 * sin(xy.x * 0.29) + crest * 0.014, 0.16 * cos(xy.y * 0.86) + swell * 0.048))
		glints.append(Color(0.78, 1.15, 1.18, 0.14 + 0.085 * crest * swell))
		if cell.ice:
			surface.append(Color("67b0d1dc").lerp(Color("dcfdf0d0"), 0.5 + crest * swell * 0.43))
		elif cell.live:
			# Conductive water stays in the same muted blue-green family as
			# the river. The crack carries the readable signal.
			surface.append(Color("29465d88").lerp(Color("5c83929a"), 0.5 + crest * 0.32))
	if _current != null:
		_bed.quad(quad, shades, uv)
	else:
		c.draw_colored_polygon(quad, Color("236f7c"))
	if _panorama != null:
		_reflections.quad(quad, glints, reflection)
	if not surface.is_empty():
		_overlay.quad(quad, surface, [])


static func _wake(c: CanvasItem, cam: Camera, foot: Vector2, t: float) -> void:
	for i in 2:
		var u := fposmod(t * 0.65 + 0.5 * i, 1.0)
		var points := cam.project_ground_circle(foot, 11.0 + u * 20.0, 32)
		c.draw_polyline(points, Color(0.72, 1.0, 0.94, 0.62 * (1.0 - u)), 1.35, true)


func _ripples(cam: Camera, cell: Dictionary, t: float, flow: Vector2) -> void:
	var n: int = cell.variant
	var s: float = cam.scale_at(cell.center) * cell.rect.size.x / 64.0
	var p := cam.project(cell.center)
	# Stagger individual glints; no row of identical strokes on a long reach.
	for i in range(1 + n % 2):
		var phase := fposmod(t * 0.46 + n * 0.339 + i * 0.41, 1.0)
		var fade := sin(PI * phase)
		var center := p + (Vector2(sin(2.13 * n + i * 5) * 13, cos(1.89 * n + i * 2) * 11)
			+ flow * (0.5 - phase) * 21) * s
		var w := (10.0 + (n + i) % 13) * (0.3 + fade * 0.7) * s
		var edge := Vector2(w, -s * 1.1)
		var side := Vector2(0.0, 5.7 * s)
		var index := (n + i) & 7
		var a := Vector2(0.0, (index >> 2) * 0.5 + (index & 3) / 32.0)
		var b := a + Vector2(0.25, 1.0 / 32.0)
		var color := Color(1, 1, 1, fade * 0.84)
		_shoreline.quad([center - edge - side, center + edge - side, center + edge + side, center - edge + side],
			[color, color, color, color], [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])


static func _fracture(c: CanvasItem, cam: Camera, cell: Dictionary, t: float, group: Dictionary) -> void:
	var r: Rect2 = cell.rect
	var s := cam.scale_at(cell.center) * r.size.x / 64.0
	var n: int = cell.variant
	var pulse := sin(t * 13.0 + n) if cell.live else 0.0
	var center := cam.project(cell.center) + Vector2(12 * sin(n), 9 * cos(n)) * s
	if cell.ice:
		_ice_face(c, cam, r, center, s, n)
	elif cell.live:
		_charge_face(c, cam, r, center, s, n, t, pulse, cell.band >= 4)
	# Both sheets reach the very same fault at an adjoining edge. Inside a
	# sheet there is no tile outline. Exposed ice has a dark bevel and snow lip.
	for i in 4:
		var direction: Vector2 = STEPS[i]
		var edge: Vector2 = cell.center + direction * r.size * 0.5
		var crossed := group.has(cell.center + direction * r.size)
		var tangent := direction.orthogonal().abs() * r.size
		var offset := (hash(edge) % 101 - 50) * 0.005
		var end := cam.project(edge + tangent * offset)
		if not crossed:
			var a := cam.project(edge - tangent * 0.5)
			var b := cam.project(edge + tangent * 0.5)
			var rim := PackedVector2Array([a, a.lerp(end, 0.74) - direction * 2 * s, end,
				end.lerp(b, 0.32) + direction * s, b])
			if cell.ice:
				c.draw_polyline(rim, Color("367499da"), 5.6 * s, true)
				c.draw_polyline(rim, Color("edfffff2"), 2.5 * s, true)
			elif i == n % 4:
				continue
			else:
				end = end.lerp(center, 0.18)
		var kink := (end - center).orthogonal() * (0.08 + 0.1 * sin(i + n) + pulse * 0.11)
		var branch := center.lerp(end, 0.64) + kink * 0.61
		var line := PackedVector2Array([center, center.lerp(end, 0.4) - kink, branch, end])
		if cell.live:
			var submerged: bool = cell.band >= 4
			c.draw_polyline(line, Color("3f6978b8" if submerged else "547b8ca5"),
				(2.35 + pulse * 0.25) * s, true)
		else:
			var shard := branch + (end - center).orthogonal() * 0.36
			c.draw_colored_polygon([center, shard, end], Color("e8fffe52"))
			c.draw_polyline(line, Color("347795a3"), 2.8 * s, true)
		c.draw_polyline(line, Color("b9dfd0" if cell.live else "efffff"), 0.86 * s, true)
		c.draw_line(branch, branch + kink * 1.86,
			Color("a9d4c4b0" if cell.live else "c5eadbc0"), 0.68 * s, true)


static func _ice_face(c: CanvasItem, cam: Camera, r: Rect2, center: Vector2, s: float, n: int) -> void:
	# Four translucent facets give frozen water a glass volume while the
	# existing fracture pass keeps the shared-cell edges continuous.
	var corners := PackedVector2Array([
		cam.project(r.position),
		cam.project(r.position + Vector2(r.size.x, 0)),
		cam.project(r.end),
		cam.project(r.position + Vector2(0, r.size.y)),
	])
	for i in 4:
		var a := corners[i].lerp(center, 0.14)
		var b := corners[(i + 1) % 4].lerp(center, 0.14)
		var shade := Color("d9fbff", 0.10 + 0.035 * float((n + i) % 3))
		if i % 2 == 1:
			shade = Color("4da8d0", 0.13)
		c.draw_colored_polygon(PackedVector2Array([center, a, b]), shade)
	var inner := PackedVector2Array()
	for corner in corners:
		inner.append(corner.lerp(center, 0.14))
	c.draw_polyline(inner, Color("b9eff7", 0.58), 1.25 * s, true)

	# A quiet snowflake and trapped bubbles make the state legible at a glance.
	for i in 6:
		var axis := Vector2.from_angle(float(i) * PI / 3.0)
		var tip := center + axis * 12.0 * s
		c.draw_line(center - axis * 2.0 * s, tip, Color("f0ffff", 0.7), 1.1 * s, true)
		c.draw_line(tip, tip - axis.rotated(0.58) * 4.0 * s, Color("efffff", 0.58), 0.9 * s, true)
		c.draw_line(tip, tip - axis.rotated(-0.58) * 4.0 * s, Color("efffff", 0.58), 0.9 * s, true)
	for i in 3:
		var bubble := center + Vector2(-10.0 + i * 8.0, 8.0 - fposmod(float(n + i), 3.0) * 4.0) * s
		c.draw_circle(bubble, (2.0 + float(i & 1)) * s, Color("f1ffff", 0.42))
		c.draw_arc(bubble, (2.8 + float(i & 1)) * s, 0, TAU, 12, Color("6fc7e0", 0.7), 0.8 * s, true)


static func _charge_face(c: CanvasItem, cam: Camera, r: Rect2, center: Vector2,
		s: float, n: int, t: float, pulse: float, submerged: bool) -> void:
	var corners := PackedVector2Array([
		cam.project(r.position),
		cam.project(r.position + Vector2(r.size.x, 0)),
		cam.project(r.end),
		cam.project(r.position + Vector2(0, r.size.y)),
	])
	var flare := 0.022 + 0.018 * (0.5 + 0.5 * pulse)
	c.draw_circle(center, (16.0 if submerged else 18.0) * s, Color("315f70", flare))
	c.draw_circle(center, 7.0 * s, Color("72a8a0", 0.035 + flare * 0.3))
	c.draw_arc(center, 11.0 * s, 0.0, TAU, 24,
		Color("78afa5", 0.28 if submerged else 0.38), 0.85 * s, true)

	# Short secondary forks pulse around the main fault without adding
	# interaction geometry or turning the water into a neon effect.
	for i in 2:
		var start := center.lerp(corners[(n + i) & 3], 0.20 + i * 0.06)
		var end := center.lerp(corners[(n + i + 1) & 3], 0.46)
		var bend := start.lerp(end, 0.52) + (end - start).orthogonal() * sin(t * 16.0 + n + i) * 4.0 * s
		var fork := PackedVector2Array([start, bend, end])
		c.draw_polyline(fork, Color("3e6d7b", 0.28 + 0.06 * i),
			(1.65 - i * 0.25) * s, true)
		c.draw_polyline(fork, Color("c7e9d8", 0.44 if submerged else 0.56),
			(0.62 + 0.12 * i) * s, true)

	# Moving sparks reveal the charge even when the main crack is mostly
	# hidden by a neighbouring wet cell.
	for i in (2 if submerged else 1):
		var phase := fposmod(t * 1.8 + n * 0.19 + i * 0.23, 1.0)
		var ray := Vector2.from_angle(float(n + i) * 1.71)
		var spark := center + ray * (8.0 + phase * 17.0) * s
		var alpha := (1.0 - phase) * (0.35 if submerged else 0.48)
		if submerged:
			# Bubbles make the current feel suspended below the waterline.
			c.draw_circle(spark, (1.1 + alpha * 0.7) * s, Color("d5f1df", alpha))
			c.draw_arc(spark, (2.2 + alpha) * s, 0, TAU, 10,
				Color("82b9ad", alpha * 0.7), 0.65 * s, true)
		else:
			c.draw_circle(spark, (1.2 + alpha * 0.8) * s, Color("e2f7e8", alpha))
		c.draw_line(spark - ray * 3.0 * s, spark + ray * 1.5 * s,
			Color("8fbfad", alpha * 0.62), 0.72 * s, true)
