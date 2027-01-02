extends RefCounted

const USER_THEME_PATH := "user://ri_ui_theme_v1.json"
const UI_TEXT_COLORS := {
	"health": [Color("9e302c"), Color("ff8d83")],
	"essence": [Color("156577"), Color("7bd8ed")],
	"stamina": [Color("835019"), Color("ffc583")],
	"gold": [Color("765700"), Color("f3d377")],
	"soul": [Color("6f4696"), Color("c5a3ff")],
	"control": [Color("654092"), Color("c5a3ff")],
	"defense": [Color("2e6547"), Color("8fe0ad")],
	"movement": [Color("1b5f90"), Color("9acffd")],
}
const THEMES_JSON := "res://content/mod/themes.json"
const MCS_ART_ROOT := "res://art/ui_mcs/"
const DEFAULT_PRESET := "michangsheng"
const STYLE_REVISION := 4
const DEFAULT_CONFIG := {"preset": DEFAULT_PRESET, "style_revision": STYLE_REVISION,
	"custom_bg": "f3ecdc", "custom_accent": "2d7a64", "custom_border": "9a7b49"}
const MCS_PRESET := {
	"label": "觅长生·水墨宣纸",
	"bg_paper": "#ece4cf",
	"bg_card": "#fcf6e7",
	"bg_card_alt": "#efe6d0",
	"bg_sidebar": "#f5eedc",
	"bg_furnace": "#e7dfc9",
	"border_gold": "#a5844e",
	"border_warm": "#cbb994",
	"accent": "#186555",
	"accent_hover": "#21765f",
	"accent_pressed": "#1f5b4a",
	"cinnabar": "#a43c28",
	"ink_primary": "#272e2a",
	"ink_muted": "#61594b",
	"ink_title": "#173b35",
	"btn_on_accent": "#fbf6ea",
	"pill_bg": "#e7ddc7",
	"progress_track": "#d9cdb4",
}
const JADE_PRESET := {
	"label": "墨玉鎏金",
	"bg_paper": "#0c191c",
	"bg_card": "#102628",
	"bg_card_alt": "#183334",
	"bg_sidebar": "#132e30",
	"bg_furnace": "#102322",
	"border_gold": "#a58b58",
	"border_warm": "#45645f",
	"accent": "#87cdb0",
	"accent_hover": "#b1e4c8",
	"accent_pressed": "#6da98f",
	"cinnabar": "#c44b3c",
	"ink_primary": "#dce8dd",
	"ink_muted": "#b3cabf",
	"ink_title": "#e3c993",
	"btn_on_accent": "#102421",
	"pill_bg": "#183231",
	"progress_track": "#192f2e",
}

var config := DEFAULT_CONFIG.duplicate()
var presets: Dictionary = {}
var order: Array = ["eyecare_paper", "eyecare_bamboo", "obsidian_gold"]
var _pal_cache: Dictionary = {}
var _fonts: Dictionary = {}
var _ui_textures: Dictionary = {}
var _loaded := false


func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var f := FileAccess.open(THEMES_JSON, FileAccess.READ)
	if f != null:
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		if parsed is Dictionary:
			presets = parsed.get("presets", {})
			var ord_arr = parsed.get("order", [])
			if ord_arr is Array and not ord_arr.is_empty():
				order = ord_arr
	presets["ink_jade"] = JADE_PRESET
	presets[DEFAULT_PRESET] = MCS_PRESET
	order.erase("ink_jade")
	order.erase(DEFAULT_PRESET)
	order.push_front("ink_jade")
	order.push_front(DEFAULT_PRESET)
	var uf := FileAccess.open(USER_THEME_PATH, FileAccess.READ)
	if uf != null:
		var uparsed = JSON.parse_string(uf.get_as_text())
		uf.close()
		if uparsed is Dictionary and (presets.has(str(uparsed.get("preset", ""))) or str(uparsed.get("preset", "")) == "custom"):
			config = uparsed
			if int(config.get("style_revision", 0)) < STYLE_REVISION:
				if str(config.get("preset")) != "custom":
					config["preset"] = DEFAULT_PRESET
				config["style_revision"] = STYLE_REVISION
				_save_config()
	_rebuild_palette()
	_load_fonts()


func _load_fonts() -> void:
	var fallback := SystemFont.new()
	fallback.font_names = PackedStringArray(["Microsoft YaHei UI", "Noto Sans CJK SC", "Noto Sans SC", "Droid Sans Fallback", "SimSun", "sans-serif"])
	var ui_bold := SystemFont.new()
	ui_bold.font_names = fallback.font_names
	ui_bold.font_weight = 700
	_fonts["ui"] = fallback
	_fonts["ui_bold"] = ui_bold
	var map := {
		"brush": "res://art/mod/fonts/ri_brush_title.ttf",
		"bold": "res://art/mod/fonts/ri_serif_bold.otf",
		"body": "res://art/mod/fonts/ri_serif_body.otf"
	}
	for k in map.keys():
		var path: String = str(map[k])
		var bytes := FileAccess.get_file_as_bytes(path)
		if not bytes.is_empty():
			var ff := FontFile.new()
			ff.data = bytes
			ff.fallbacks = [fallback]
			_fonts[k] = ff
		elif ResourceLoader.exists(path):
			var rf := ResourceLoader.load(path) as Font
			_fonts[k] = rf if rf != null else fallback
		else:
			_fonts[k] = fallback
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		if _fonts.get("body") != null:
			_fonts["ui"] = _fonts["body"]
		if _fonts.get("bold") != null:
			_fonts["ui_bold"] = _fonts["bold"]


func font(kind: String = "body") -> Font:
	ensure_loaded()
	return _fonts.get(kind, ThemeDB.fallback_font)


func set_preset(pid: String) -> void:
	ensure_loaded()
	if not presets.has(pid):
		return
	config["preset"] = pid
	config["style_revision"] = STYLE_REVISION
	_save_config()
	_rebuild_palette()


func set_custom_hsv(hue: float, sat: float, val: float, target: String = "bg") -> void:
	ensure_loaded()
	var col := Color.from_hsv(clampf(hue, 0.0, 1.0), clampf(sat, 0.0, 1.0), clampf(val, 0.0, 1.0))
	config["preset"] = "custom"
	config["custom_%s" % target] = col.to_html(false)
	_save_config()
	_rebuild_palette()


func reset_default() -> void:
	config = DEFAULT_CONFIG.duplicate()
	_save_config()
	_rebuild_palette()


func _save_config() -> void:
	var f := FileAccess.open(USER_THEME_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(config))
		f.close()


func _lum(col: Color) -> float:
	return 0.299 * col.r + 0.587 * col.g + 0.114 * col.b


func is_light() -> bool:
	return _lum(c("bg_paper")) >= 0.52


func preset_label(pid: String) -> String:
	var p: Dictionary = presets.get(pid, {})
	return str(p.get("label", pid))


func _rebuild_palette() -> void:
	_pal_cache.clear()
	var pid: String = str(config.get("preset", DEFAULT_PRESET))
	if pid != "custom" and presets.has(pid):
		var src: Dictionary = presets[pid]
		for k in src.keys():
			if k != "label":
				_pal_cache[k] = Color.html(str(src[k]))
		return
	var bg := Color.html(str(config.get("custom_bg", "f3ecdc")))
	var acc := Color.html(str(config.get("custom_accent", "2f8f6e")))
	var brd := Color.html(str(config.get("custom_border", "b59049")))
	var light := _lum(bg) >= 0.52
	var ink := Color("1f1912") if light else Color("f3efe4")
	var other := Color.WHITE if light else Color.BLACK
	_pal_cache = {
		"bg_paper": bg,
		"bg_card": bg.lerp(other, 0.24),
		"bg_card_alt": bg.lerp(other, 0.08),
		"bg_sidebar": bg.lerp(other, 0.11),
		"bg_furnace": bg.lerp(other, 0.08),
		"border_gold": brd,
		"border_warm": bg.lerp(ink, 0.24),
		"accent": acc,
		"accent_hover": acc.lightened(0.12),
		"accent_pressed": acc.darkened(0.16),
		"ink_primary": ink,
		"ink_muted": ink.lerp(bg, 0.30),
		"ink_title": ink if light else Color("f2cf78"),
		"btn_on_accent": Color("1a150f") if _lum(acc) >= 0.52 else Color("faf6ec"),
		"pill_bg": bg.lerp(other, 0.10),
		"progress_track": bg.lerp(ink, 0.16),
		"cinnabar": Color("b33a2c")
	}


func c(key: String) -> Color:
	ensure_loaded()
	if not _pal_cache.has(key) and key == "cinnabar":
		return Color("b33a2c")
	return _pal_cache.get(key, Color.MAGENTA)


func is_mcs() -> bool:
	return str(config.get("preset", DEFAULT_PRESET)) == "michangsheng"


func is_jade() -> bool:
	return str(config.get("preset", DEFAULT_PRESET)) == "ink_jade"


func ui_tex(name: String) -> Texture2D:
	if not _ui_textures.has(name):
		var path := MCS_ART_ROOT + name + ".png"
		_ui_textures[name] = null
		if FileAccess.file_exists(path):
			var img := Image.new()
			if img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
				_ui_textures[name] = ImageTexture.create_from_image(img)
		elif ResourceLoader.exists(path):
			_ui_textures[name] = ResourceLoader.load(path) as Texture2D
	return _ui_textures[name]


func _draw_cover(ui: CanvasItem, tex: Texture2D, target: Rect2, tint := Color.WHITE) -> void:
	var tsz := tex.get_size()
	if tsz.x <= 0 or tsz.y <= 0 or target.size.x <= 0 or target.size.y <= 0:
		return
	var sample := target.size * minf(tsz.x / target.size.x, tsz.y / target.size.y)
	var src := Rect2((tsz - sample) * 0.5, sample)
	ui.draw_texture_rect_region(tex, target, src, tint)


# Keep captions on dark ink even when the landscape texture is disabled or missing.
func landscape_band(ui: CanvasItem, paint, r: Rect2, scene: String, title: String, subtitle := "") -> void:
	var ink := Color("0c2c30")
	ui.draw_rect(r, ink)
	paint.landscape(ui, scene, r)
	paint.fade(ui, r, Color(ink, 0.99), Color(ink, 0.12), true)
	paint.fade(ui, r, Color(ink, 0.10), Color(ink, 0.40))
	ui.draw_line(Vector2(r.position.x, r.end.y), r.end, Color("cda968"), 2)
	var x := r.position.x + 24.0
	var y := r.get_center().y
	txt(ui, "brush", Vector2(x, y + (10 if subtitle.is_empty() else 0)), title, 32, Color("fff0ce"))
	if not subtitle.is_empty():
		txt(ui, "ui", Vector2(x + 2, y + 24), subtitle, 13, Color("f9dfab"))


# Reserve the right side for the butterfly and keep the report in a quiet, readable area.
func result_scene(ui: CanvasItem, paint, vp: Vector2, won: bool, heading: String, title: String) -> Rect2:
	var screen := Rect2(Vector2.ZERO, vp)
	var ink := Color("0b2b2c") if won else Color("0a1c28")
	var gold := Color("ffdc96") if won else Color("f7c7ad")
	ui.draw_rect(screen, ink)
	paint.landscape(ui, "victory" if won else "defeat", screen)
	ui.draw_rect(Rect2(0, 0, vp.x * 0.31, vp.y), Color(ink, 0.96))
	paint.fade(ui, Rect2(vp.x * 0.31, 0, vp.x * 0.40, vp.y), Color(ink, 0.96), Color(ink, 0), true)
	paint.fade(ui, Rect2(0, vp.y * 0.67, vp.x, vp.y * 0.33), Color(ink, 0), Color(ink, 0.70))
	var offset := ((vp - Vector2(1280, 800)) * 0.5).floor()
	var p := offset + Vector2(64, 56)
	txt(ui, "ui_bold", p + Vector2(3, 20), heading, 18, gold)
	txt(ui, "brush", p + Vector2(0, 101), title, 56, Color("fff2d2"))
	var start := p + Vector2(0, 134)
	ui.draw_line(start, start + Vector2(630, 0), Color(gold, 0.65), 1.2)
	paint.diamond(ui, start + Vector2(637, 0), 5, gold, true)
	return Rect2(start + Vector2(0, 25), Vector2(644, 525))


func pause_panel(ui: CanvasItem, vp: Vector2, height: float, scene: String, title: String, subtitle: String) -> Rect2:
	ui.draw_rect(Rect2(Vector2.ZERO, vp), Color("03181b9c"))
	var size := Vector2(484, height)
	var box := Rect2(((vp - size) * 0.5).floor(), size)
	panel(ui, box, "bg_card", "border_gold", 1.5)
	landscape_band(ui, ui.art, Rect2(box.position, Vector2(size.x, 125)), scene, title, subtitle)
	return Rect2(box.position + Vector2(24, 148), box.size - Vector2(48, 172))


func backdrop(ui: CanvasItem, vp: Vector2) -> void:
	var paper := c("bg_paper")
	if is_mcs():
		var bg_t := ui_tex("bg_ink_mountain")
		if bg_t != null and (not ("art" in ui) or bool(ui.art.enabled)):
			_draw_cover(ui, bg_t, Rect2(Vector2.ZERO, vp), Color(1.0, 0.99, 0.97, 1.0))
			return
		var top_l := paper.lightened(0.05)
		var bot_r := paper.darkened(0.06)
		ui.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vp.x, 0), vp, Vector2(0, vp.y)]),
			PackedColorArray([top_l, paper, bot_r, paper.darkened(0.02)]))
		return
	if not is_jade():
		var top_l := paper.lightened(0.035) if is_light() else paper.lightened(0.06)
		var bot_r := paper.darkened(0.055) if is_light() else paper.darkened(0.08)
		ui.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vp.x, 0), vp, Vector2(0, vp.y)]),
			PackedColorArray([top_l, paper, bot_r, paper.darkened(0.025)]))
		return
	ui.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vp.x, 0), vp, Vector2(0, vp.y)]),
		PackedColorArray([Color("1a3335"), Color("113033"), paper, Color("0c1b1f")]))


func draw_scroll_h(ui: CanvasItem, r: Rect2, tint := Color.WHITE) -> Rect2:
	var tex := ui_tex("scroll_horizontal")
	if is_mcs() and tex != null:
		# Soft shadow below unfolded scroll
		ui.draw_rect(Rect2(r.position + Vector2(r.size.x * 0.06, r.size.y * 0.14), Vector2(r.size.x * 0.88, r.size.y * 0.78)), Color(0.14, 0.11, 0.07, 0.18), true)
		ui.draw_texture_rect(tex, r, false, tint)
		return Rect2(r.position.x + r.size.x * 0.095, r.position.y + r.size.y * 0.13, r.size.x * 0.81, r.size.y * 0.74)
	panel(ui, r, "bg_card", "border_gold", 1.2)
	frame(ui, r)
	return r.grow(-20.0)


# The expedition scroll has the same writing area in every palette. Keep the
# wooden rollers separate so a taller sheet doesn't stretch the decorations.
func draw_expedition_scroll(ui: CanvasItem, vp: Vector2) -> Rect2:
	var extent := vp.min(Vector2(1440, 900))
	var origin := (vp - extent) * 0.5
	return draw_scroll_sheet(ui, Rect2(origin, extent))


func draw_scroll_sheet(ui: CanvasItem, bounds: Rect2) -> Rect2:
	var extent := bounds.size
	var origin := bounds.position
	var paper := Rect2(origin + Vector2(48, 30), extent - Vector2(96, 60))
	var texture := ui_tex("scroll_horizontal")
	var base := c("bg_card")
	for i in 4:
		ui.draw_rect(paper.grow(3 + 3 * i), Color("030e1060" if i == 0 else "030e1026"))
	ui.draw_rect(paper, base)
	if texture != null:
		var size := texture.get_size()
		var src := Rect2(size * Vector2(0.1, 0.22), size * Vector2(0.8, 0.56))
		ui.draw_texture_rect_region(texture, paper, src, Color(1, 1, 1, 0.6 if is_mcs() else 0.04))
		var roller := Rect2(4, origin.y, 54, extent.y)
		for side in 2:
			roller.position.x = origin.x + (4 if side == 0 else extent.x - 58)
			var strip := Rect2(size.x * 0.9525 * side, 0, size.x * 0.0475, size.y)
			ui.draw_texture_rect_region(texture, roller, strip)
	var mountains := ui_tex("bg_ink_mountain")
	if mountains != null:
		var wash := paper.grow_individual(-10, -paper.size.y * 0.5, -10, 0)
		var tint := Color(1, 1, 1, 0.26 if is_mcs() else 0.15) if is_light() else Color(c("accent"), 0.065)
		var clear := Color(tint, 0)
		ui.draw_polygon(PackedVector2Array([wash.position, Vector2(wash.end.x, wash.position.y),
				wash.end, Vector2(wash.position.x, wash.end.y)]),
			PackedColorArray([clear, clear, tint, tint]),
			PackedVector2Array([Vector2(0, 0.4), Vector2(1, 0.4), Vector2.ONE, Vector2(0, 1)]), mountains)
	var edge := paper.grow_individual(-16, -12, -16, -12)
	# Narrow silk binding between the paper and the wooden rollers.
	var trim := edge.grow(5)
	ui.draw_rect(trim.grow(2), Color("112f30"), false, 5)
	ui.draw_rect(trim.grow(4), Color("dfbd7a"), false)
	ui.draw_rect(trim, Color("bb9756"), false)
	ui.draw_rect(edge, c("border_gold"), false, 1.5)
	corner_ticks(ui, edge, c("border_gold"), 20)
	return edge.grow_individual(-18, -11, -18, -14)


func draw_scroll_v(ui: CanvasItem, r: Rect2, tint := Color.WHITE) -> Rect2:
	var tex := ui_tex("scroll_vertical")
	if is_mcs() and tex != null:
		ui.draw_rect(Rect2(r.position + Vector2(r.size.x * 0.12, r.size.y * 0.18), Vector2(r.size.x * 0.76, r.size.y * 0.74)), Color(0.12, 0.10, 0.06, 0.16), true)
		ui.draw_texture_rect(tex, r, false, tint)
		return Rect2(r.position.x + r.size.x * 0.16, r.position.y + r.size.y * 0.21, r.size.x * 0.68, r.size.y * 0.67)
	panel(ui, r, "bg_card", "border_gold", 1.2)
	frame(ui, r)
	return r.grow(-16.0)


func draw_book_folio(ui: CanvasItem, r: Rect2, tint := Color.WHITE) -> Dictionary:
	var tex := ui_tex("book_folio")
	if is_mcs() and tex != null:
		ui.draw_rect(Rect2(r.position + Vector2(8, 10), r.size - Vector2(10, 6)), Color(0.14, 0.11, 0.07, 0.20), true)
		ui.draw_texture_rect(tex, r, false, tint)
		var lx := r.position.x + r.size.x * 0.074
		var lw := r.size.x * 0.396
		var rx := r.position.x + r.size.x * 0.530
		var rw := r.size.x * 0.396
		var py := r.position.y + r.size.y * 0.088
		var ph := r.size.y * 0.812
		return {
			"left": Rect2(lx, py, lw, ph),
			"right": Rect2(rx, py, rw, ph),
			"full": Rect2(lx, py, r.size.x * 0.852, ph),
		}
	panel(ui, r, "bg_card", "border_gold", 1.2)
	frame(ui, r)
	var inn := r.grow(-18.0)
	var hw := (inn.size.x - 16.0) * 0.5
	return {
		"left": Rect2(inn.position.x, inn.position.y, hw, inn.size.y),
		"right": Rect2(inn.position.x + hw + 16.0, inn.position.y, hw, inn.size.y),
		"full": inn,
	}


func draw_astrolabe(ui: CanvasItem, center: Vector2, diameter: float, tint := Color.WHITE) -> void:
	var tex := ui_tex("astrolabe_disc")
	if tex != null:
		ui.draw_texture_rect(tex, Rect2(center - Vector2.ONE * diameter * 0.5, Vector2.ONE * diameter), false, tint)
	else:
		ui.draw_arc(center, diameter * 0.46, 0.0, TAU, 48, Color(c("border_gold"), 0.5), 1.6, true)


func draw_portrait_ring(ui: CanvasItem, center: Vector2, ring_diameter: float, tint := Color.WHITE) -> void:
	var tex := ui_tex("portrait_ring")
	if tex != null:
		var dw := ring_diameter
		var dh := ring_diameter * (384.0 / 293.0)
		ui.draw_texture_rect(tex, Rect2(center.x - dw * 0.5, center.y - dh * 0.382, dw, dh), false, tint)
	else:
		ui.draw_arc(center, ring_diameter * 0.48, 0.0, TAU, 40, c("border_gold"), 2.0, true)


func draw_jade_slot(ui: CanvasItem, r: Rect2, tint := Color.WHITE) -> void:
	var tex := ui_tex("jade_slot")
	if tex != null:
		var s := minf(r.size.x, r.size.y)
		ui.draw_texture_rect(tex, Rect2(r.get_center() - Vector2.ONE * s * 0.5, Vector2.ONE * s), false, tint)
	else:
		panel(ui, r, "bg_card", "border_gold", 1.2)


func seal_btn(ui: CanvasItem, hits: Array, id: String, r: Rect2, label: String, enabled: bool = true, fsize: int = 14) -> void:
	btn(ui, hits, id, r, label, false, enabled, true, fsize)


func tab_btn(ui: CanvasItem, hits: Array, id: String, r: Rect2, label: String, active: bool = false, enabled: bool = true, fsize: int = 13) -> void:
	btn(ui, hits, id, r, label, active, enabled, false, fsize)


func _highlighted(ui: CanvasItem, id: String, r: Rect2) -> bool:
	if "pointer" in ui and r.has_point(ui.pointer):
		return true
	if "focus" in ui and ui.focus >= 0:
		var list: Array = ui.buttons if ("buttons" in ui and not ui.buttons.is_empty()) else (ui.focus_buttons if "focus_buttons" in ui else [])
		if ui.focus < list.size():
			var entry: Dictionary = list[ui.focus]
			return entry["action"] == id and entry["rect"] == r
	return false


func quiet_btn(ui: CanvasItem, hits: Array, id: String, r: Rect2, label: String,
		active := false, enabled := true, primary := false, fsize := 13) -> void:
	if primary:
		btn(ui, hits, id, r, label, active, enabled, true, fsize)
		return
	var hot := enabled and _highlighted(ui, id, r)
	var ink := c("ink_primary") if enabled else c("ink_muted")
	if active or hot:
		ui.draw_rect(r, c("bg_card").lerp(c("accent"), 0.13 if hot else 0.09))
		ink = c("accent")
		var y := r.end.y - 2
		ui.draw_line(Vector2(r.position.x + 7, y), Vector2(r.end.x - 7, y), ink, 2.0)
	txt_center(ui, "ui_bold", r, label, fsize, ink)
	hits.append({"id": id, "rect": r, "enabled": enabled})


# A flat centre keeps the grain and gilded edge at a constant thickness on long labels.
func plaque(ui: CanvasItem, r: Rect2, fill: Color, rim: Color, gilt := false) -> void:
	var cut := minf(8.0, minf(r.size.y, r.size.x) * 0.16)
	var pts := _chamfer_points(r, cut)
	var top := fill.lightened(0.055)
	var bottom := fill.darkened(0.055)
	ui.draw_polygon(pts, PackedColorArray([top, top, top, bottom, bottom, bottom, bottom, top]))
	_stroke_closed(ui, pts, rim)
	if gilt and r.size.y >= 27 and r.size.x >= 32:
		_stroke_closed(ui, _chamfer_points(r.grow(-3), cut - 1.5), Color(rim, 0.49))


func btn(ui: CanvasItem, hits: Array, id: String, r: Rect2, label: String, active: bool = false, enabled: bool = true, primary: bool = false, fsize: int = 14) -> void:
	var hot := enabled and _highlighted(ui, id, r)
	var fill := c("bg_card_alt")
	var rim := c("border_warm")
	var ink := c("ink_primary")
	if not enabled:
		fill = c("bg_paper").lerp(c("progress_track"), 0.55)
		ink = c("ink_muted")
		rim = rim.lerp(fill, 0.4)
	elif primary or active:
		fill = c("cinnabar") if primary and is_mcs() else c("accent")
		ink = Color("fff9e9") if primary and is_mcs() else c("btn_on_accent")
		rim = fill.lerp(c("border_gold"), 0.58)
		if hot:
			fill = fill.lightened(0.07) if is_light() else fill.lightened(0.14)
		if is_light() and primary:
			rim = Color("d6ad69")
	elif hot:
		rim = c("accent")
		fill = fill.lerp(rim, 0.13)
		ink = c("ink_title")
	plaque(ui, r, fill, rim, primary and enabled)
	if hot:
		corner_ticks(ui, r, Color(ink, 0.67), 5.0)
	var pad := 6.0 if r.size.x >= 48 else 2.0
	var face := "bold" if fsize >= 15 else "ui_bold"
	txt_center(ui, face, r.grow_individual(-pad, 0, -pad, 0), label, fsize, ink)
	hits.append({"id": id, "rect": r, "enabled": enabled})


func frame(ui: CanvasItem, r: Rect2) -> void:
	var gold := c("border_gold")
	ui.draw_rect(r, gold, false, 1.35)
	var inner := r.grow(-5.0)
	ui.draw_rect(inner, Color(gold, 0.38 if not is_light() else 0.45), false, 1.0)
	var highlight := c("ink_title") if not is_light() else gold.darkened(0.18)
	for side in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var corner: Vector2 = inner.get_center() - inner.size * side * 0.5
		var h := corner + Vector2(side.x * 24.0, 0)
		var v := corner + Vector2(0, side.y * 12.0)
		ui.draw_polyline(PackedVector2Array([h, corner, v]), highlight, 1.15)
		ui.draw_rect(Rect2(corner + side * 5.0 - Vector2.ONE, Vector2(3, 3)), highlight)


func corner_ticks(ui: CanvasItem, r: Rect2, col: Color, tick_len: float = 9.0) -> void:
	var inn := r.grow(-3.0)
	for side in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var corner: Vector2 = inn.get_center() - inn.size * side * 0.5
		ui.draw_polyline(PackedVector2Array([
			corner + Vector2(side.x * tick_len, 0),
			corner,
			corner + Vector2(0, side.y * tick_len)
		]), col, 1.3)


func divider(ui: CanvasItem, x1: float, x2: float, y: float, with_diamond: bool = true) -> void:
	var mid := (x1 + x2) * 0.5
	var gold := c("border_gold")
	var soft := Color(gold, 0.45)
	if with_diamond and (x2 - x1) > 48.0:
		ui.draw_line(Vector2(x1, y), Vector2(mid - 10.0, y), soft, 1.0)
		ui.draw_line(Vector2(mid + 10.0, y), Vector2(x2, y), soft, 1.0)
		var d := 3.8
		ui.draw_colored_polygon(PackedVector2Array([
			Vector2(mid, y - d), Vector2(mid + d, y),
			Vector2(mid, y + d), Vector2(mid - d, y)
		]), gold)
	else:
		ui.draw_line(Vector2(x1, y), Vector2(x2, y), soft, 1.0)


func ui_text_color(role: String) -> Color:
	var pair: Array = UI_TEXT_COLORS.get(role, [])
	return c("ink_primary") if pair.is_empty() else pair[0 if is_light() else 1]


func accent_ink() -> Color:
	# The button fill can be dark even on a dark theme (e.g. obsidian gold).
	var ink := c("accent_pressed" if is_light() else "accent")
	var paper := c("bg_card").srgb_to_linear().get_luminance() + 0.05
	for i in 4:
		var lum := ink.srgb_to_linear().get_luminance() + 0.05
		if maxf(lum, paper) >= 4.5 * minf(lum, paper):
			return ink
		ink = ink.lerp(c("ink_primary"), 0.3)
	return c("ink_primary")


func readable_accent(col: Color) -> Color:
	if is_light():
		var l := _lum(col)
		if l > 0.68:
			return col.darkened(0.52)
		return col.darkened(0.34) if l > 0.42 else col
	return col.lightened(0.34) if _lum(col) < 0.48 else col


func _chamfer_points(r: Rect2, cut: float) -> PackedVector2Array:
	var c_sz := clampf(cut, 1.5, minf(r.size.x, r.size.y) * 0.45)
	return PackedVector2Array([
		Vector2(r.position.x + c_sz, r.position.y),
		Vector2(r.end.x - c_sz, r.position.y),
		Vector2(r.end.x, r.position.y + c_sz),
		Vector2(r.end.x, r.end.y - c_sz),
		Vector2(r.end.x - c_sz, r.end.y),
		Vector2(r.position.x + c_sz, r.end.y),
		Vector2(r.position.x, r.end.y - c_sz),
		Vector2(r.position.x, r.position.y + c_sz),
	])


func _stroke_closed(ui: CanvasItem, pts: PackedVector2Array, col: Color, lw: float = 1.0) -> void:
	if pts.size() < 2:
		return
	var loop := PackedVector2Array(pts)
	loop.append(pts[0])
	ui.draw_polyline(loop, col, lw, true)


func pill(ui: CanvasItem, r: Rect2, label: String, col: Color, fsize: int = 10) -> void:
	var ink_c := readable_accent(col)
	var gold := c("border_gold")
	var cut := minf(4.2, r.size.y * 0.26)
	var pts := _chamfer_points(r, cut)
	if is_light():
		# Exquisite antique carved jade/parchment plaque (zero harsh neon boxes!)
		var sh := _chamfer_points(Rect2(r.position + Vector2(0.0, 1.2), r.size), cut)
		ui.draw_colored_polygon(sh, Color(0.22, 0.17, 0.10, 0.11))
		var base_fill := Color(0.97, 0.94, 0.88, 0.94).lerp(ink_c, 0.11)
		ui.draw_colored_polygon(pts, base_fill)
		# Subtle upper jade sheen
		if r.size.y >= 14.0:
			var hi_r := Rect2(r.position.x + cut, r.position.y + 1.0, maxf(1.0, r.size.x - cut * 2.0), r.size.y * 0.42)
			ui.draw_rect(hi_r, Color(1.0, 0.99, 0.95, 0.34), true)
		var rim_col := ink_c.lerp(gold, 0.32)
		_stroke_closed(ui, pts, Color(rim_col.r, rim_col.g, rim_col.b, 0.82), 1.25)
		if r.size.x >= 38.0 and r.size.y >= 16.0:
			var inn := _chamfer_points(r.grow(-2.2), maxf(1.5, cut - 1.2))
			_stroke_closed(ui, inn, Color(gold.r, gold.g, gold.b, 0.42), 0.85)
		if r.size.x >= 56.0 and r.size.y >= 16.0:
			var my := r.position.y + r.size.y * 0.5
			var ds := 2.1
			for dx in [r.position.x + 6.5, r.end.x - 6.5]:
				ui.draw_colored_polygon(PackedVector2Array([
					Vector2(dx, my - ds), Vector2(dx + ds, my),
					Vector2(dx, my + ds), Vector2(dx - ds, my)
				]), Color(rim_col.r, rim_col.g, rim_col.b, 0.78))
		txt_center(ui, "bold", r, label, fsize, ink_c)
		return
	# Dark theme refined chamfered jade-gold tag
	ui.draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.20))
	_stroke_closed(ui, pts, Color(ink_c.r, ink_c.g, ink_c.b, 0.72), 1.15)
	if r.size.x >= 56.0 and r.size.y >= 16.0:
		var my := r.position.y + r.size.y * 0.5
		var ds := 2.0
		for dx in [r.position.x + 6.5, r.end.x - 6.5]:
			ui.draw_colored_polygon(PackedVector2Array([
				Vector2(dx, my - ds), Vector2(dx + ds, my),
				Vector2(dx, my + ds), Vector2(dx - ds, my)
			]), Color(gold.r, gold.g, gold.b, 0.78))
	txt_center(ui, "bold", r, label, fsize, ink_c)


func panel(ui: CanvasItem, r: Rect2, bg_key: String = "bg_card", border_key: String = "border_gold", lw: float = 2.0) -> void:
	var bg := c(bg_key)
	var rim := c(border_key)
	var large := r.size.x >= 320 and r.size.y >= 140
	if r.size.x >= 68 and r.size.y >= 44:
		var shadow := Color("422e1818") if is_light() else Color("030f164d")
		ui.draw_rect(Rect2(r.position + Vector2(0, 3 if large else 2), r.size), shadow)
	var top := bg.lightened(0.055)
	var bottom := bg.lerp(c("bg_paper"), 0.30)
	ui.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bottom, bottom]))
	ui.draw_rect(r, rim, false, lw)
	if large and border_key == "border_gold":
		corner_ticks(ui, r.grow(-1.5), Color(rim, 0.75), 15.0)


func txt(ui: CanvasItem, kind: String, pos: Vector2, s: String, fsize: int, col: Color) -> void:
	ui.draw_string(font(kind), pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)


func txt_right(ui: CanvasItem, kind: String, end: Vector2, s: String, fsize: int, col: Color) -> void:
	var width := font(kind).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	txt(ui, kind, end - Vector2(width, 0), s, fsize, col)


func txt_center(ui: CanvasItem, kind: String, r: Rect2, s: String, fsize: int, col: Color, outline: Color = Color.TRANSPARENT) -> void:
	if s.is_empty() or not r.has_area():
		return
	var fnt := font(kind)
	var size := fsize
	var width := fnt.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if width > r.size.x:
		size = maxi(mini(10, fsize), floori(size * r.size.x / width))
		width = fnt.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		if width > r.size.x:
			s = fit_line(fnt, s, size, r.size.x)
			width = fnt.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var pos := (r.get_center() + Vector2(-width * 0.5, size * 0.35)).round()
	if outline.a > 0.0:
		ui.draw_string_outline(fnt, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, outline)
	txt(ui, kind, pos, s, size, col)


func fit_line(fnt: Font, s: String, size: int, limit: float) -> String:
	if fnt.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= limit:
		return s
	var lo := 0
	var hi := s.length()
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if fnt.get_string_size(s.left(mid) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= limit:
			lo = mid
		else:
			hi = mid - 1
	return s.left(lo) + "…"


func _tokenize_wrap(para: String) -> Array[String]:
	var tokens: Array[String] = []
	var ascii_buf := ""
	var close_punc := "。，、；：！？）》」】％%.,;:!?)]}"
	for i in range(para.length()):
		var ch := para.substr(i, 1)
		var code := ch.unicode_at(0)
		var is_ascii_word := (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or ch in ["%", ".", "+", "-", "/"]
		if is_ascii_word:
			ascii_buf += ch
		else:
			if ascii_buf != "":
				tokens.append(ascii_buf)
				ascii_buf = ""
			if ch in close_punc and not tokens.is_empty():
				tokens[tokens.size() - 1] += ch
			else:
				tokens.append(ch)
	if ascii_buf != "":
		tokens.append(ascii_buf)
	return tokens


func draw_wrapped(ui: CanvasItem, kind: String, pos: Vector2, max_w: float, text_str: String, fsize: int, col: Color, line_h: float = 19.0, max_lines: int = 16) -> float:
	var fnt := font(kind)
	var y := pos.y
	var drawn := 0
	var paragraphs := text_str.split("\n")
	for pi in paragraphs.size():
		var para := paragraphs[pi]
		if para == "":
			y += line_h * 0.65
			continue
		var toks := _tokenize_wrap(para)
		var line := ""
		for ti in range(toks.size()):
			var tok: String = toks[ti]
			var test := line + tok
			if line != "" and fnt.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x > max_w:
				if drawn + 1 >= max_lines:
					txt(ui, kind, Vector2(pos.x, y), fit_line(fnt, line + "…", fsize, max_w), fsize, col)
					return y + line_h
				txt(ui, kind, Vector2(pos.x, y), line, fsize, col)
				y += line_h
				drawn += 1
				line = tok
			else:
				line = test
		if line != "":
			if drawn + 1 >= max_lines and pi + 1 < paragraphs.size():
				txt(ui, kind, Vector2(pos.x, y), fit_line(fnt, line + "…", fsize, max_w), fsize, col)
				return y + line_h
			txt(ui, kind, Vector2(pos.x, y), line, fsize, col)
			y += line_h
			drawn += 1
			if drawn >= max_lines:
				return y
	return y


func bar(ui: CanvasItem, r: Rect2, ratio: float, fill_col: Color, label: String = "", fsize: int = 12) -> void:
	ui.draw_rect(r, c("progress_track"), true)
	var w := clampf(ratio, 0.0, 1.0) * r.size.x
	if w > 1.0:
		ui.draw_rect(Rect2(r.position, Vector2(w, r.size.y)), fill_col, true)
		if r.size.y >= 10.0:
			ui.draw_rect(Rect2(r.position, Vector2(w, r.size.y * 0.42)), Color(1.0, 1.0, 1.0, 0.13), true)
	ui.draw_rect(r, c("border_warm"), false, 1.15)
	if label != "":
		# 文字可能横跨进度与底槽，使用相同的墨色描边，避免进度变化时突然翻色。
		txt_center(ui, "bold", r, label, fsize, Color("fff9ed"), Color("15231fe0"))
