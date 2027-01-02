extends RefCounted

const Art = preload("res://app/dungeon/dungeon_art.gd")
const Controls = preload("res://app/growth/control_skin.gd")
const DARK := Color("10282a")
const WHITE := Color("faf1dd")
const GOLD := Color("edca88")
const PALE := Color("c0d6ca")
const DIM := Color("8a9c96")
const RED := Color("b53524")
const WARNING := Color("ffb58f")
const LAND := Color("80ac88")
const CLAY := Color("d39b55")
const OCHRE := Color("b55328")
const WATER := Color("3e8c92")
const TILES := {"dry":LAND, "rock":Color("405f5d"), "fragile":CLAY, "water":WATER,
	"ice":Color("a4d3d8"), "charged":Color("576899"), "gap":OCHRE}
const COLUMNS := {"dry":0, "rock":1, "fragile":2, "water":3, "ice":4, "charged":5, "gap":6}
const VISTAS := {"D3":0, "E3":2, "D4":1, "E4":2, "D5":1, "E5":1}
const WASH := "res://art/ui_mcs/bg_ink_mountain.png"
var fonts := {}
var _wash: Texture2D
var _survey: Texture2D
var _vistas: Texture2D
var _icons: Texture2D
var _loaded := false


func _init() -> void:
	# Use the same raw fonts as themes.gd without reading/writing UI preferences.
	var fallback := SystemFont.new()
	fallback.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans CJK SC", "SimSun"])
	for face in ["brush", "body"]:
		var path := "res://art/mod/fonts/" + ("ri_brush_title.ttf" if face == "brush" else "ri_serif_bold.otf")
		var font := FontFile.new()
		font.data = FileAccess.get_file_as_bytes(path)
		font.fallbacks = [fallback]
		fonts[face] = font


static func _texture(path: String) -> Texture2D:
	if FileAccess.file_exists(path):
		var img := Image.new()
		if img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func draw(c: CanvasItem, m: Dictionary, pointer := Vector2.INF, pressed := false) -> void:
	var u: float = m.u
	var full := Rect2(Vector2.ZERO, m.viewport)
	if not _loaded:
		_wash = _texture(WASH)
		_survey = _texture("res://art/mod/growth/survey.png")
		_vistas = _texture("res://art/mod/growth/vistas.png")
		_icons = _texture(Controls.ICONS)
		_loaded = true
	c.draw_rect(full, DARK)
	if _wash != null:
		c.draw_texture_rect(_wash, full, false, Color("56847750"))
	if m.preview.is_empty():
		Art.panel(c, m.paper, Color("b49b64"), DARK, 8 * u)
		if _icons:
			c.draw_texture_rect_region(_icons, Rect2(Vector2(17, 11) * u, Vector2.ONE * 47 * u), Rect2(0, 0, 128, 128))
		var separator := Vector2(206, 17) * u
		c.draw_line(separator, separator + Vector2(0, 36 * u), Color("9b915e"), 1.3)
		var rule: Vector2 = m.paper.position + Vector2(0, m.paper.size.y + 61 * u)
		c.draw_line(rule, rule + Vector2(m.paper.size.x, 0), Color(GOLD, 0.4), u)
		Art.diamond(c, rule, 3 * u, GOLD)
		for item in m.legend:
			if item.color == RED:
				_boat(c, item.point, u * 0.68, float(m.get("time", 0.0)), true)
			else:
				var key: String = TILES.find_key(item.color)
				var dst := Rect2(item.point - Vector2.ONE * 6.5 * u, Vector2.ONE * 13 * u)
				c.draw_rect(dst.grow(u), GOLD)
				_sample(c, key, 1, dst, dst)
		_chart(c, m)
	else:
		c.draw_rect(full, Color("07191bac"))
		Art.panel(c, m.dialog.grow(5 * u), GOLD, DARK, 10 * u)
		Art.panel(c, m.dialog, Color("8b8760"), Color("153335"), 7 * u)
		var rule: Vector2 = m.dialog.position + Vector2(30, 81) * u
		c.draw_line(rule, rule + Vector2(500 * u, 0), Color("7e805e"), u)
	for hit in m.hits:
		_button(c, m, hit, pointer, pressed)
	for line in m.texts:
		c.draw_string(fonts[line.face], line.baseline, line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, line.px, line.color)
	if m.preview.is_empty():
		for pin in m.pins:
			if pin.kind == "player":
				_boat(c, pin.point, u, float(m.get("time", 0.0)))


func _button(c: CanvasItem, m: Dictionary, hit: Dictionary, pointer: Vector2, pressed: bool) -> void:
	var rect: Rect2 = hit.rect
	var u: float = m.u
	var hover: bool = hit.enabled and rect.has_point(pointer)
	var hot: bool = hover or m.focus_action == hit.action
	var tone: String = {"normal": "plain", "camp": "nav"}.get(hit.style, hit.style) if hit.enabled else "disabled"
	Controls.plate(c, rect, tone, hot, hover and pressed, u)
	var ink := DARK if tone == "primary" else GOLD if hit.enabled else DIM
	if hit.has("symbol"):
		_symbol(c, hit.action, hit.symbol, u, ink)
	if hit.has("key"):
		var pos := Vector2(rect.end.x - (10 + Controls.key_width(hit.key) / 2) * u, rect.get_center().y)
		Controls.keycap(c, fonts.body, pos, hit.key, WHITE if hit.enabled else DIM, u)
	if tone == "active":
		Art.diamond(c, Vector2(rect.get_center().x, rect.end.y), 4 * u, GOLD)


static func _symbol(c: CanvasItem, action: String, p: Vector2, u: float, ink: Color) -> void:
	c.draw_set_transform(p, 0, Vector2.ONE * u)
	match action:
		"home":
			c.draw_circle(Vector2.ZERO, 7, ink, false, 1.5, true)
			c.draw_circle(Vector2.ZERO, 2.5, ink, true, -1, true)
			for axis in [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN]:
				c.draw_line(axis * 5, axis * 11, ink, 1.6, true)
		"zoom_in", "zoom_out":
			var center := Vector2(-2, -2)
			c.draw_circle(center, 7.3, ink, false, 1.6, true)
			c.draw_line(Vector2(3, 3), Vector2(9, 9), ink, 2.6, true)
			c.draw_line(center - Vector2(4, 0), center + Vector2(4, 0), ink, 1.6, true)
			if action == "zoom_in":
				c.draw_line(center - Vector2(0, 4), center + Vector2(0, 4), ink, 1.6, true)
		"mark":
			c.draw_arc(Vector2(-2, 2), 7, 0, 1.5 * PI, 22, ink, 1.6, true)
			c.draw_line(Vector2(-1, 1), Vector2(9, -10), ink, 3, true)
			c.draw_colored_polygon([Vector2.ZERO, Vector2(-5, 5), Vector2(3, 1)], ink)
		"preview_fast":
			for dx in [-7, 0]:
				c.draw_polyline([Vector2(dx, -7), Vector2(dx + 7, 0), Vector2(dx, 7)], ink, 2.4, true)
		"close":
			c.draw_polyline([Vector2(-2, -7), Vector2(-9, 0), Vector2(-2, 7)], ink, 2.2, true)
			c.draw_line(Vector2(-8, 0), Vector2(8, 0), ink, 2.2, true)
	c.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


func _chart(c: CanvasItem, m: Dictionary) -> void:
	var box: Rect2 = m.chart
	var u: float = m.u
	c.draw_rect(box, Color("e9dbb7"))
	if _wash != null:
		c.draw_texture_rect(_wash, box, false, Color(1, 0.98, 0.88, 0.64))
	_paper(c, m)
	if m.has("compass"):
		_compass(c, m.compass.get_center(), u)
	if m.section:
		var height := box.size.y / 6.0
		for i in 6:
			var start := box.position + Vector2(0, height * i)
			if i + 1 == m.band:
				c.draw_rect(Rect2(start, Vector2(box.size.x, height)), Color("2f705132"))
			c.draw_line(start, start + Vector2(box.size.x, 0), Color("43584642"), u)
	else:
		for pin in m.pins:
			if pin.kind == "site" and pin.site in VISTAS and _vistas != null:
				_vista(c, box, pin.point, VISTAS[pin.site], u, m.zoom)
		# Ink is laid down before the outline. Only known cells are drawn,
		# and only a change in material or an outer edge needs a keyline.
		for cell in m.cells.values():
			if cell.rect.has_area():
				var kind: String = "gap" if cell.gap else cell.kind
				var index := hash(Vector2(cell.pos.x, cell.pos.y)) & 3
				_sample(c, kind, index, cell.full_rect, cell.rect)
		for cell in m.cells.values():
			if cell.rect.has_area():
				_contour(c, cell, u)
	for road in m.roads:
		c.draw_line(road.a, road.b, Color("fff3cdb8"), 5.0 * u, true)
		if road.kind in ["lift", "shortcut", "rift"]:
			c.draw_dashed_line(road.a, road.b, OCHRE, 2.5 * u, 5 * u)
		else:
			c.draw_line(road.a, road.b, DARK, 2 * u, true)
	for pin in m.pins:
		if pin.has("rect"):
			var end: Vector2 = pin.rect.get_center()
			c.draw_line(pin.point, end, Color("fff4ced9"), 3.2 * u, true)
			c.draw_line(pin.point, end, Color("384638df"), 1.2 * u, true)
			if pin.kind != "site":
				Art.panel(c, pin.rect, Color("80653d"), Color("faefd2"), 4 * u)
	for pin in m.pins:
		match pin.kind:
			"site":
				c.draw_circle(pin.point, 8 * u, Color("faedc8"), true, -1.0, true)
				c.draw_arc(pin.point, 8 * u, 0, TAU, 24, DARK, 1.35 * u, true)
				Art.diamond(c, pin.point, 5.7 * u, RED)
			"feature":
				Art.diamond(c, pin.point, 6 * u, DARK)
				Art.diamond(c, pin.point, 4 * u, GOLD)
			"mark":
				var p: Vector2 = pin.point
				c.draw_arc(p, 10 * u, 0, TAU - 0.4, 20, RED, 2 * u, true)
				c.draw_line(p + Vector2(3, -5) * u, p + Vector2(10, -17) * u, RED, 3 * u, true)
			"selection":
				c.draw_arc(pin.point, 13 * u, 0, TAU, 32, WHITE, 4.4 * u, true)
				c.draw_arc(pin.point, 13 * u, 0, TAU, 32, OCHRE, 2.2 * u, true)


static func _compass(c: CanvasItem, p: Vector2, u: float) -> void:
	var ink := Color("554631bf")
	c.draw_circle(p, 33 * u, Color("fff1c852"), true, -1, true)
	c.draw_circle(p, 33 * u, ink, false, u, true)
	c.draw_circle(p, 27 * u, Color("835e3399"), false, u, true)
	for i in 32:
		var dir := Vector2.UP.rotated(i * TAU / 32)
		c.draw_line(p + dir * (26 if i % 4 == 0 else 30) * u, p + dir * 33 * u, ink, u, true)
	for i in 4:
		var dir := Vector2.UP.rotated(i * PI / 2)
		var tip := p + dir * (31 if i == 0 else 24) * u
		var wing := dir.orthogonal() * 6 * u
		c.draw_colored_polygon([p, tip, p + wing], RED if i == 0 else DARK)
		c.draw_colored_polygon([p, tip, p - wing], OCHRE if i == 0 else Color("8a7547"))
	c.draw_circle(p, 5 * u, DARK, true, -1, true)
	Art.diamond(c, p, 4 * u, GOLD)


func _paper(c: CanvasItem, m: Dictionary) -> void:
	var box: Rect2 = m.chart
	var u: float = m.u
	var a := box.position
	var b := box.end
	c.draw_rect(box.grow(-3 * u), Color("8468369c"), false, u)
	for point in [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]:
		var dir: Vector2 = (box.get_center() - point).sign()
		var base: Vector2 = point + dir * 6 * u
		c.draw_polyline([base + Vector2(dir.x * 13, 0) * u, base,
			base + Vector2(0, dir.y * 13) * u], Color("8b6335"), 1.6 * u, true)
	if m.section:
		return
	# A light marginal scale leaves the centre of the scroll clear.
	for i in range(1, 60):
		var dx := box.size.x * i / 60.0
		var mark := Vector2.DOWN * (7 if i % 5 == 0 else 3) * u
		var p := a + Vector2(dx, 3 * u)
		c.draw_line(p, p + mark, Color("76573183"), u)
		p.y = b.y - 3 * u
		c.draw_line(p, p - mark, Color("76573183"), u)


func _vista(c: CanvasItem, bounds: Rect2, point: Vector2, index: int, u: float, zoom: int) -> void:
	# A vignette for a known site sits *under* the surveyed path and the
	# pins. Clip its source and destination together when zoomed at the edge.
	var size := Vector2(276, 172) * u * minf(1.0 + (zoom - 1) * 0.12, 1.28)
	var rect := Rect2(point - size * 0.5, size)
	var dst := rect.intersection(bounds)
	var src := Rect2(Vector2(384 * index, 0), Vector2(384, 240))
	src.position += (dst.position - rect.position) / size * src.size
	src.size *= dst.size / size
	c.draw_texture_rect_region(_vistas, dst, src, Color("ffffffb3"))


func _sample(c: CanvasItem, kind: String, index: int, full: Rect2, dst: Rect2) -> void:
	if _survey == null or minf(full.size.x, full.size.y) < 5:
		c.draw_rect(dst, TILES[kind])
		return
	var src := Rect2(Vector2(COLUMNS[kind], index) * 96 + Vector2.ONE * 2, Vector2.ONE * 92)
	src.position += (dst.position - full.position) / full.size * src.size
	src.size *= dst.size / full.size
	c.draw_texture_rect_region(_survey, dst, src)


static func _contour(c: CanvasItem, cell: Dictionary, u: float) -> void:
	var box: Rect2 = cell.rect
	var a := box.position
	var b := box.end
	var corners := [Vector2(a.x, b.y), a, Vector2(b.x, a.y), b]
	var wet: bool = cell.kind in ["ice", "water", "charged"]
	var width := minf(u, cell.full_rect.size.x * 0.13)
	for i in 4:
		var start: Vector2 = corners[i]
		var end: Vector2 = corners[(i + 1) % 4]
		var flag := 1 << i
		var outer: bool = (cell.edges & flag) != 0
		if outer:
			c.draw_line(start, end, Color("fff3d3be"), width * 3.2, true)
			c.draw_line(start, end, DARK, width * 1.36, true)
		elif cell.banks & flag:
			c.draw_line(start, end, Color("193337af"), width * 1.4, true)
			if wet or cell.gap:
				var offset := (end - start).normalized().rotated(PI * 0.5) * width * 1.25
				c.draw_line(start + offset, end + offset, GOLD if cell.gap else Color("cbf6e7"), width, true)
		elif cell.full_rect.size.x > 24 * u and i < 2:
			c.draw_line(start, end, Color("16372c35"), u)


func _boat(c: CanvasItem, point: Vector2, u: float, time: float, compact := false) -> void:
	# The current position is a small ink boat so the map reads as a journey
	# marker instead of a generic red dot. Keep the red pennant for recognition.
	var bob := sin(time * 2.15) * (1.1 if not compact else 0.45)
	var sway := sin(time * 1.55) * 1.8
	var p := point + Vector2(0, bob)
	c.draw_set_transform(p, 0.0, Vector2.ONE * u)

	# Wake and cast shadow.
	c.draw_arc(Vector2(-1, 7), 18, 0.14, PI - 0.14, 18, Color("29545b", 0.45), 2.2, true)
	c.draw_arc(Vector2(-1, 7), 12, 0.20, PI - 0.20, 16, Color("e6f1d0", 0.72), 1.15, true)
	c.draw_line(Vector2(-13, 9), Vector2(-25, 12), Color("d8ead1", 0.60), 1.3, true)
	c.draw_line(Vector2(9, 9), Vector2(20, 12), Color("d8ead1", 0.42), 1.1, true)
	_oval(c, Vector2(0, 8), 15, 4, Color("081d29", 0.62))

	# Hull: dark ink outline, warm timber body and a vermilion prow.
	var hull := PackedVector2Array([
		Vector2(-19, -1), Vector2(17, -1), Vector2(11, 7),
		Vector2(3, 10), Vector2(-11, 7), Vector2(-19, 1),
	])
	c.draw_colored_polygon(hull, DARK)
	c.draw_polyline(PackedVector2Array([hull[0], hull[1], hull[2], hull[3], hull[4], hull[5]]),
		Color("f1cf8d"), 1.45, true)
	c.draw_colored_polygon(PackedVector2Array([
		Vector2(-15, 0), Vector2(14, 0), Vector2(9, 5),
		Vector2(2, 7), Vector2(-9, 5), Vector2(-15, 1),
	]), Color("8b4f35"))
	c.draw_line(Vector2(-11, 1), Vector2(10, 1), Color("f2c978"), 1.4, true)
	c.draw_line(Vector2(-7, 4), Vector2(7, 4), Color("3a2d2b"), 1.0, true)
	c.draw_colored_polygon(PackedVector2Array([
		Vector2(14, -1), Vector2(21, 1), Vector2(12, 4),
	]), RED)

	# Mast, jade sail and the small red pennant.
	c.draw_line(Vector2(-3, 1), Vector2(-3, -28), DARK, 3.2, true)
	c.draw_line(Vector2(-3, 0), Vector2(-3, -28), Color("e7c27a"), 1.2, true)
	c.draw_colored_polygon(PackedVector2Array([
		Vector2(-2, -25), Vector2(13 + sway * 0.25, -18),
		Vector2(0, -8),
	]), Color("d6ead4"))
	c.draw_polyline(PackedVector2Array([
		Vector2(-2, -25), Vector2(13 + sway * 0.25, -18), Vector2(0, -8), Vector2(-2, -25),
	]), Color("31545a"), 1.15, true)
	c.draw_colored_polygon(PackedVector2Array([
		Vector2(-2, -28), Vector2(7 + sway * 0.35, -25), Vector2(-2, -22),
	]), Color("d95b48"))
	c.draw_line(Vector2(-5, -28), Vector2(-1, -28), Color("f8e5ab"), 1.0, true)
	c.draw_circle(Vector2(-3, -3), 2.4, Color("fff2b8"))
	c.draw_circle(Vector2(-3, -3), 1.1, Color.WHITE)

	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _oval(c: CanvasItem, center: Vector2, rx: float, ry: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 24:
		points.append(center + Vector2.from_angle(float(i) * TAU / 24.0) * Vector2(rx, ry))
	c.draw_colored_polygon(points, color)
