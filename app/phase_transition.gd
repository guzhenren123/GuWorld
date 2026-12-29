extends RefCounted

# Ink reveal for a complete screen change. The destination screen is already
# drawn underneath this object; the object only covers and reveals pixels.

const STYLE_SCROLL := "scroll"
const STYLE_BLOOM := "bloom"
const STYLE_SHUTTER := "shutter"
const STYLE_VEIL := "veil"

const FULL_DURATION := 0.62
const REDUCED_DURATION := 0.34
const FULL_HOLD := 0.09
const REDUCED_HOLD := 0.05
const WAVE_DURATION := 0.90
const WAVE_HOLD := 0.24

var enabled := true
var active := false
var reduced := false
var after_wave := false

var t := 0.0
var duration := FULL_DURATION
var hold := FULL_HOLD

var from_tag := ""
var to_tag := ""
var style := STYLE_VEIL
var title := ""
var subtitle := ""
var badge := ""
var seed_value := 0

var ink := Color("11151a")
var paper := Color("efe6d2")
var gold := Color("b08a4f")
var cinnabar := Color("b33a2c")

var _edge := PackedFloat32Array()
var _drops: Array = []
var _rng := RandomNumberGenerator.new()


static func ink_color(th) -> Color:
	return th.c("bg_paper").darkened(0.82)


static func style_for(_from_in: String, to_in: String) -> String:
	match to_in:
		"setup", "shop", "hub":
			return STYLE_SCROLL
		"awaken", "levelup", "gallery", "meta":
			return STYLE_BLOOM
		"wave", "dungeon":
			return STYLE_SHUTTER
		_:
			return STYLE_VEIL


func begin(from_in: String, to_in: String, info: Variant = null) -> void:
	from_tag = from_in
	to_tag = to_in
	var opts: Dictionary = info if info is Dictionary else {}
	if not enabled or (from_in == to_in and not bool(opts.get("force", false))):
		active = false
		return
	style = str(opts.get("style", style_for(from_in, to_in)))
	title = str(opts.get("title", ""))
	subtitle = str(opts.get("subtitle", ""))
	badge = str(opts.get("badge", ""))
	reduced = bool(opts.get("reduced", false))
	var ink_v: Color = opts.get("ink", ink)
	var paper_v: Color = opts.get("paper", paper)
	var gold_v: Color = opts.get("gold", gold)
	var cinnabar_v: Color = opts.get("cinnabar", cinnabar)
	ink = ink_v
	paper = paper_v
	gold = gold_v
	cinnabar = cinnabar_v
	duration = REDUCED_DURATION if reduced else FULL_DURATION
	hold = REDUCED_HOLD if reduced else FULL_HOLD
	after_wave = bool(opts.get("after_wave", false))
	if after_wave:
		duration = 0.40 if reduced else WAVE_DURATION
		hold = 0.10 if reduced else WAVE_HOLD
	t = 0.0
	seed_value = int(opts.get("seed", hash(from_in + ">" + to_in + ":" + str(opts.get("wave", 0)))))
	_rng.seed = seed_value

	# A fixed edge table makes screenshots and recordings stable for the same
	# source, destination and wave.
	_edge.resize(64)
	for i in _edge.size():
		_edge[i] = _rng.randf_range(-1.0, 1.0)
	_drops.clear()
	if not reduced:
		var count := 7 + _rng.randi_range(0, 4)
		for i in count:
			_drops.append({
				"ang": _rng.randf_range(0.0, TAU),
				"rad": _rng.randf_range(40.0, 280.0),
				"size": _rng.randf_range(1.5, 5.0),
				"lag": _rng.randf_range(0.0, 0.22),
				"drift": Vector2(_rng.randf_range(-26.0, 26.0), _rng.randf_range(-18.0, 34.0)),
			})
	active = true


func advance(delta: float) -> bool:
	if not active:
		return false
	t += maxf(0.0, delta)
	if t >= duration:
		t = duration
		active = false
	return true


func is_active() -> bool:
	return active


func progress() -> float:
	if duration <= 0.0:
		return 1.0
	return clampf(t / duration, 0.0, 1.0)


func reveal() -> float:
	if not active:
		return 1.0
	var p := clampf((t - hold) / maxf(0.001, duration - hold), 0.0, 1.0)
	return p * p * (3.0 - 2.0 * p)


func caption_opacity() -> float:
	if after_wave:
		var p := progress()
		return smoothstep(0.0, 0.09, p) * (1.0 - smoothstep(0.32, 0.50, p))
	return clampf(1.0 - maxf(0.0, progress() - 0.24) / 0.16, 0.0, 1.0)


func badge_opacity() -> float:
	if badge.is_empty():
		return 0.0
	if after_wave:
		var p := progress()
		return smoothstep(0.04, 0.14, p) * (1.0 - smoothstep(0.62, 0.94, p))
	return clampf(1.0 - maxf(0.0, progress() - 0.56) / 0.38, 0.0, 1.0)


func draw(ui: CanvasItem, th, vp: Vector2) -> void:
	if not active or vp.x < 8.0 or vp.y < 8.0:
		return
	var r := reveal()
	match style:
		STYLE_SCROLL:
			_draw_scroll(ui, vp, r)
		STYLE_BLOOM:
			_draw_bloom(ui, vp, r)
		STYLE_SHUTTER:
			_draw_shutter(ui, vp, r)
		_:
			_draw_veil(ui, vp, r)
	_draw_caption(ui, th, vp)
	if not reduced:
		_draw_drops(ui, vp)


func _edge_jitter(index: int, amount: float) -> float:
	var scale := 0.24 if reduced else 1.0
	return _edge[index % _edge.size()] * amount * scale if not _edge.is_empty() else 0.0


func _draw_scroll(ui: CanvasItem, vp: Vector2, r: float) -> void:
	var half := vp.x * 0.5
	var w := maxf(0.0, (half + 44.0) * (1.0 - r))
	if w < 0.5:
		return
	var bleed := minf(w * 0.8, 9.0 + 24.0 * (1.0 - r))
	var edge_alpha := 0.5 * (1.0 - r)
	if after_wave:
		edge_alpha *= smoothstep(0.0, 0.1, r)
	var steps := 28
	var left_pts := PackedVector2Array()
	var left_edge := PackedVector2Array()
	left_pts.append(Vector2(0.0, 0.0))
	left_pts.append(Vector2(w, 0.0))
	left_edge.append(Vector2(w, 0.0))
	for i in range(1, steps + 1):
		var y := vp.y * float(i) / float(steps)
		var x := maxf(0.0, w + _edge_jitter(i, bleed))
		left_pts.append(Vector2(x, y))
		left_edge.append(Vector2(x, y))
	left_pts.append(Vector2(0.0, vp.y))
	ui.draw_colored_polygon(left_pts, ink)
	ui.draw_polyline(left_edge, Color(gold, edge_alpha), 1.8)

	var right_pts := PackedVector2Array()
	var right_edge := PackedVector2Array()
	right_pts.append(Vector2(vp.x, 0.0))
	right_pts.append(Vector2(vp.x - w, 0.0))
	right_edge.append(Vector2(vp.x - w, 0.0))
	for i in range(1, steps + 1):
		var y := vp.y * float(i) / float(steps)
		var x := minf(vp.x, vp.x - w + _edge_jitter(i + 19, bleed))
		right_pts.append(Vector2(x, y))
		right_edge.append(Vector2(x, y))
	right_pts.append(Vector2(vp.x, vp.y))
	ui.draw_colored_polygon(right_pts, ink)
	ui.draw_polyline(right_edge, Color(gold, edge_alpha), 1.8)


func _draw_shutter(ui: CanvasItem, vp: Vector2, r: float) -> void:
	var half := vp.y * 0.5
	var h := maxf(0.0, (half + 44.0) * (1.0 - r))
	if h < 0.5:
		return
	var bleed := minf(h * 0.8, 8.0 + 18.0 * (1.0 - r))
	var steps := 26
	var top_pts := PackedVector2Array([Vector2(0.0, 0.0), Vector2(vp.x, 0.0)])
	var top_edge := PackedVector2Array()
	for i in range(steps, -1, -1):
		var x := vp.x * float(i) / float(steps)
		var y := maxf(0.0, h + _edge_jitter(i, bleed))
		top_pts.append(Vector2(x, y))
		top_edge.append(Vector2(x, y))
	ui.draw_colored_polygon(top_pts, ink)
	ui.draw_polyline(top_edge, Color(gold, 0.45 * (1.0 - r)), 1.6)

	var bottom_pts := PackedVector2Array([Vector2(vp.x, vp.y), Vector2(0.0, vp.y)])
	var bottom_edge := PackedVector2Array()
	for i in range(steps + 1):
		var x := vp.x * float(i) / float(steps)
		var y := minf(vp.y, vp.y - h + _edge_jitter(i + 23, bleed))
		bottom_pts.append(Vector2(x, y))
		bottom_edge.append(Vector2(x, y))
	ui.draw_colored_polygon(bottom_pts, ink)
	ui.draw_polyline(bottom_edge, Color(gold, 0.45 * (1.0 - r)), 1.6)

	if r < 0.98:
		for k in 4:
			var sx := vp.x * (0.18 + 0.21 * float(k)) + _edge_jitter(k + 5, 22.0)
			var width := 4.0 + absf(_edge_jitter(k + 3, 4.0))
			var drop := 22.0 * (1.0 - r) * (0.6 + 0.4 * absf(_edge_jitter(k + 9, 1.0)))
			ui.draw_colored_polygon(PackedVector2Array([
				Vector2(sx - width, h),
				Vector2(sx + width, h),
				Vector2(sx + _edge_jitter(k + 17, width * 0.5), h + drop),
			]), ink)
			ui.draw_colored_polygon(PackedVector2Array([
				Vector2(sx - width, vp.y - h),
				Vector2(sx + width, vp.y - h),
				Vector2(sx + _edge_jitter(k + 19, width * 0.5), vp.y - h - drop),
			]), ink)


func _draw_bloom(ui: CanvasItem, vp: Vector2, r: float) -> void:
	var center := vp * 0.5
	# Leave room for jitter outside the opening, even on the last frame.
	# Otherwise an inner vertex can cross the outer edge and invert a quad.
	var reach := vp.length() * (0.5 if after_wave else 0.8) + 64.0
	var radius := reach * r
	if radius < 1.0:
		ui.draw_rect(Rect2(Vector2.ZERO, vp), ink)
		return
	var outer := reach + 64.0
	var sectors := 56
	var bleed := minf(radius * 0.8, 14.0 + 46.0 * (1.0 - r))
	var feather := bleed * 0.7 + 8.0
	if radius - bleed - feather > center.length() + 2.0:
		return
	var feather_col := Color(ink, 0.3)
	for i in sectors:
		var j := (i + 1) % sectors
		var d0 := Vector2.from_angle(TAU * float(i) / float(sectors))
		var d1 := Vector2.from_angle(TAU * float(j) / float(sectors))
		var r0 := radius + _edge_jitter(i, bleed)
		var r1 := radius + _edge_jitter(j, bleed)
		var edge0 := center + d0 * r0
		var edge1 := center + d1 * r1
		ui.draw_colored_polygon(PackedVector2Array([
			edge0, edge1, center + d1 * outer, center + d0 * outer,
		]), ink)
		var inner0 := center + d0 * maxf(0.0, r0 - feather)
		var inner1 := center + d1 * maxf(0.0, r1 - feather)
		# When inner0 reaches the center all three points lie on ray d1.
		if r0 > feather + 1.0:
			ui.draw_colored_polygon(PackedVector2Array([inner0, inner1, edge1]), feather_col)
		if r0 > 1.0 and r1 > 1.0:
			ui.draw_colored_polygon(PackedVector2Array([inner0, edge1, edge0]), feather_col)


func _draw_veil(ui: CanvasItem, vp: Vector2, r: float) -> void:
	var alpha := 1.0 - r
	ui.draw_rect(Rect2(Vector2.ZERO, vp), Color(ink, alpha))


func _draw_caption(ui: CanvasItem, th, vp: Vector2) -> void:
	if th == null or title.is_empty():
		return
	var p := progress()
	var alpha := caption_opacity()
	var badge_alpha := badge_opacity()
	if alpha <= 0.01 and badge_alpha <= 0.01:
		return
	var vis := pow(alpha, 1.5)
	var cx := vp.x * 0.5
	var size := 64 if vp.x >= 1000.0 else 46
	if reduced:
		size = maxi(30, size - 12)
	var face: Font = th.font("brush")
	var tw: float = face.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var ty := vp.y * 0.5 - float(size) - 34.0 - 10.0 * p
	var col := _text_color()
	var slip_w := maxf(tw + 120.0, 360.0)
	var slip_h := float(size) + (132.0 if not badge.is_empty() else 58.0)
	if subtitle.is_empty():
		slip_h -= 26.0
	if alpha > 0.01:
		var slip := Rect2(cx - slip_w * 0.5, ty - 16.0, slip_w, slip_h)
		ui.draw_rect(slip, Color(ink, 0.6 * vis))
		th.txt_center(ui, "brush", Rect2(cx - 480.0, ty, 960.0, float(size)), title, size, Color(col, alpha))
		var rule_y := ty + float(size) * 0.52
		var gap := tw * 0.5 + 26.0
		var run := 92.0
		ui.draw_line(Vector2(cx - gap, rule_y), Vector2(cx - gap - run, rule_y), Color(gold, 0.55 * vis), 1.4)
		ui.draw_line(Vector2(cx + gap, rule_y), Vector2(cx + gap + run, rule_y), Color(gold, 0.55 * vis), 1.4)
		_diamond(ui, Vector2(cx - gap - run - 8.0, rule_y), 3.0, Color(gold, 0.7 * vis))
		_diamond(ui, Vector2(cx + gap + run + 8.0, rule_y), 3.0, Color(gold, 0.7 * vis))
		if not subtitle.is_empty():
			th.txt_center(ui, "body", Rect2(cx - 480.0, ty + float(size) + 4.0, 960.0, 24.0), subtitle, 16, Color(col, 0.8 * alpha))
	if not badge.is_empty():
		var seal_size := 72.0
		var seal := Rect2(cx - seal_size * 0.5, ty + float(size) + 38.0, seal_size, seal_size)
		ui.draw_rect(seal, Color(cinnabar, 0.92 * badge_alpha))
		ui.draw_rect(seal.grow(-3.0), Color(Color("f3ecdc"), 0.7 * badge_alpha), false, 2.0)
		th.txt_center(ui, "brush", seal, badge, 38, Color(Color("f6efdf"), badge_alpha))


func _draw_drops(ui: CanvasItem, vp: Vector2) -> void:
	var center := vp * 0.5
	var p := progress()
	for drop in _drops:
		var k := clampf((p - float(drop["lag"])) / 0.5, 0.0, 1.0)
		if k <= 0.0 or k >= 1.0:
			continue
		var dir := Vector2(cos(float(drop["ang"])), sin(float(drop["ang"])))
		var pos: Vector2 = center + dir * float(drop["rad"]) * (1.0 + 0.45 * k) + drop["drift"] * k
		var radius := float(drop["size"]) * (1.0 - 0.35 * k)
		ui.draw_circle(pos, radius, Color(gold, 0.35 * (1.0 - k)))


func _diamond(ui: CanvasItem, center: Vector2, radius: float, col: Color) -> void:
	ui.draw_colored_polygon(PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(radius, 0.0),
		center + Vector2(0.0, radius),
		center + Vector2(-radius, 0.0),
	]), col)


func _text_color() -> Color:
	return paper if _lum(paper) >= 0.6 else Color("efe6d2")


static func _lum(col: Color) -> float:
	return 0.299 * col.r + 0.587 * col.g + 0.114 * col.b
