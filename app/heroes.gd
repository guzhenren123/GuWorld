extends RefCounted

# Artwork belongs to the local game. Re-importing the mod never replaces it.
const Desk = preload("res://app/desk.gd")
const PROFILES := "res://art/pixel/heroes/profiles.json"
const INK = Desk.INK
const BG = Desk.BG
const BATTLE_SPRITE_HEIGHT := 67.0
const BATTLE_FOOT_RATIO := 0.95
const DEFAULT_PROFILE := {
	"tag": "蛊师", "tone": "85d6df", "play": ["", ""],
	"forms": [{"key": "", "label": "初始", "chapter": "", "notes": ["", ""]}]
}

var profiles := {}
var choices := {}
var opened := false
var preview := 0
var preview_frame := 0
var preview_elapsed := 0.0
const PREVIEW_NAMES := ["站立", "奔跑", "受击"]

func toggle_book() -> void:
	opened = not opened
	preview = 0
	preview_frame = 0
	preview_elapsed = 0.0

func next_motion() -> void:
	preview = (preview + 1) % PREVIEW_NAMES.size()
	preview_frame = 0
	preview_elapsed = 0.0

func advance(delta: float) -> bool:
	if not opened or preview != 1:
		return false
	preview_elapsed += delta
	var next := floori(preview_elapsed * 12.0) % 4
	if next == preview_frame:
		return false
	preview_frame = next
	return true

func _init() -> void:
	if FileAccess.file_exists(PROFILES):
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(PROFILES))
		if raw is Dictionary:
			profiles = raw

func profile(c: Dictionary) -> Dictionary:
	return profiles.get(c.id, DEFAULT_PROFILE)

func setup_bio(c: Dictionary, game) -> String:
	var bio := str(c.get("bio", c.get("description", "")))
	if game.setup_dao_mode == game.RUN_STATE.DAO_MODE_HARDCORE:
		bio = bio.replace("本局 %d 点气运" % game.RUN_STATE.CICADA_LUCK_COST, "本局 %d 点气运" % game.RUN_STATE.CICADA_HARDCORE_LUCK_COST)
	return bio


func select(c: Dictionary, index: int) -> void:
	if index >= 0 and index < profile(c).forms.size():
		choices[c.id] = index

func cycle(c: Dictionary) -> void:
	select(c, posmod(int(choices.get(c.id, 0)) + 1, profile(c).forms.size()))

func current(c: Dictionary) -> Dictionary:
	return profile(c).forms[choices.get(c.id, 0)]

func restore(c: Dictionary, saved_key: Variant) -> void:
	# Old v1 saves have no appearance. Only accept a key from this hero's roster.
	var forms: Array = profile(c).forms
	select(c, 0)
	for i in forms.size():
		if saved_key is String and saved_key == forms[i].key:
			select(c, i)
			return

func face(ui, c: Dictionary, form: Dictionary, center: Vector2, size: Vector2) -> void:
	if ui.art.icon(ui, form.key + "_face", center, size):
		return
	if not ui.art.draw_file(ui, c.icon, center, size):
		ui.centered(center.x - 28, center.y - 19, 56, c.name[0], 32, Color(profile(c).tone))

# Sample the existing portrait atlas through a circular aperture. Avoid cropping into other cells.
func medallion(ui, c: Dictionary, form: Dictionary, center: Vector2, radius: float) -> void:
	var key := str(form.key) + "_face"
	var tone := Color(profile(c).tone)
	var gold := Color("d7b775")
	ui.draw_circle(center, radius + 4, Color("102f31"))
	ui.draw_circle(center, radius, Color("f4e7ca").lerp(tone, 0.20))
	if ui.art.has(key):
		var cell: Dictionary = ui.art.regions[key]
		var atlas: Texture2D = ui.art._texture(cell.page)
		var source: Rect2 = cell.src
		var size := minf(source.size.x, source.size.y) * 0.49
		var points := PackedVector2Array()
		var uv := PackedVector2Array()
		for i in 48:
			var dir := Vector2.RIGHT.rotated(TAU * i / 48.0)
			points.append(center + dir * radius)
			uv.append((source.get_center() + dir * size) / atlas.get_size())
		ui.draw_colored_polygon(points, Color.WHITE, uv, atlas)
	else:
		ui.brotato.th.txt_center(ui, "brush", Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2), str(c.name)[0], roundi(radius), Color("183631"))
	ui.draw_arc(center, radius + 3.0, 0, TAU, 56, gold, 1.3, true)
	ui.draw_arc(center, radius, 0, TAU, 56, gold, 1.4, true)


func figure(ui, c: Dictionary, form: Dictionary, center: Vector2, size: float) -> void:
	if opened and preview > 0 and ui.art.has(form.key + "_idle"):
		var motion: String = "_run_" + str(preview_frame) if preview == 1 else "_hurt"
		var idle: Rect2 = ui.art.regions[form.key + "_idle"].src
		if ui.art.sprite(ui, form.key + motion, center + Vector2(0, size * (BATTLE_FOOT_RATIO - 0.5)),
				Vector2.ONE * size, false, Color.WHITE, 0.0, Vector2.ONE, Vector2.ZERO, idle.size.y, BATTLE_FOOT_RATIO):
			return
	if not ui.art.icon(ui, form.key + "_idle", center, Vector2.ONE * size):
		ui.art.draw_file(ui, c.icon, center, Vector2.ONE * size)

func battle(ui, c: Dictionary, pos: Vector2, left: bool, motion: String, tint: Color, tilt := 0.0, scale := 1.0) -> void:
	var p_art = ui.art if ("art" in ui) else ui.get_parent().art
	var hero := current(c)
	var sprite_key: String = hero.key + "_" + motion
	if not p_art.has(sprite_key):
		sprite_key = hero.key + "_idle"
	if p_art.has(sprite_key) and p_art.has(hero.key + "_idle"):
		# Anchor the feet to the same point for every pose. Collision stays in the simulation.
		var idle: Rect2 = p_art.regions[hero.key + "_idle"].src
		p_art.sprite(ui, sprite_key, pos + Vector2(0, 4.0 * scale), Vector2.ONE * BATTLE_SPRITE_HEIGHT * scale,
			left, tint, tilt, Vector2.ONE, Vector2.ZERO, idle.size.y, BATTLE_FOOT_RATIO)
	elif not p_art.draw_file(ui, c.icon, pos + Vector2(0, -14.0 * scale), Vector2(52.0, 52.0) * scale, tint, tilt, left):
		var tone := Color(profile(c).tone)
		ui.draw_circle(pos, 15.0 * scale, BG)
		ui.draw_circle(pos, 13.0 * scale, tone, false, 2.0)
		var host = ui if ("body" in ui) else ui.get_parent()
		if "body" in host and host.body != null:
			ui.draw_string(host.body, Vector2(pos.x - 12.0, pos.y + 6.0), c.name[0], HORIZONTAL_ALIGNMENT_CENTER, 24.0, 16, INK)


func cast_shadow(ui, c: Dictionary, foot_screen: Vector2, left: bool, motion: String,
		scale: float, cast_dir: Vector2, slope: float, opacity: float) -> void:
	var p_art = ui.art if ("art" in ui) else ui.get_parent().art
	var hero := current(c)
	var sprite_key: String = hero.key + "_" + motion
	if not p_art.has(sprite_key):
		sprite_key = hero.key + "_idle"
	if not p_art.has(sprite_key) or not p_art.has(hero.key + "_idle"):
		return
	var spec: Dictionary = p_art.regions[sprite_key]
	var tex: Texture2D = p_art._texture(spec.page)
	if tex == null:
		return
	var idle: Rect2 = p_art.regions[hero.key + "_idle"].src
	var src: Rect2 = spec.src
	var ratio := BATTLE_SPRITE_HEIGHT / maxf(1.0, idle.size.y)
	var size := src.size * ratio
	var x_axis := Vector2(-scale if left else scale, 0.0)
	var y_axis := -Vector2(cast_dir.x, cast_dir.y * slope) * scale
	ui.draw_set_transform_matrix(Transform2D(x_axis, y_axis, foot_screen))
	var box := Rect2(Vector2(-size.x * 0.5, -size.y * BATTLE_FOOT_RATIO), size)
	ui.draw_texture_rect_region(tex, box, src, Color(0.01, 0.04, 0.065, opacity))
	ui.draw_set_transform_matrix(Transform2D.IDENTITY)


func title_cards(ui, chars: Array) -> void:
	var vp: Vector2 = ui.vp_size()
	var offset := ((vp - Vector2(1280, 800)) * 0.5).floor()
	var th = ui.brotato.th
	var gold := Color("edcf95")
	var paper := Color("fff0ce")
	for i in mini(chars.size(), 3):
		var c: Dictionary = chars[i]
		var spec := profile(c)
		var form := current(c)
		var tone := Color(spec.tone)
		var center := offset + Vector2(750 + i * 184, 514)
		var rect := Rect2(center - Vector2(78, 82), Vector2(156, 248))
		var hot: bool = ui.register(rect, "bt_portrait:" + str(i))
		center.y -= 9.0 if hot else 0.0
		var fill := Color("0b262bf2").lerp(Color(tone, 0.97), 0.21 if hot else 0.065)
		var banner := PackedVector2Array()
		for point in [Vector2(-73,-35), Vector2(-73,124), Vector2(0,157), Vector2(73,124), Vector2(73,-35), Vector2(0,-62)]:
			banner.append(center + point)
		ui.draw_colored_polygon(banner, fill)
		th._stroke_closed(ui, banner, gold if hot else Color("c29b60"), 1.5)
		medallion(ui, c, form, center, 56.0)
		th.txt_center(ui, "brush", Rect2(center + Vector2(-72, 65), Vector2(144, 34)), str(c.name), 26, gold if hot else paper)
		th.txt_center(ui, "bold", Rect2(center + Vector2(-70, 101), Vector2(140, 22)), str(form.label) if hot else str(spec.tag), 14, tone.lightened(0.46))
		ui.art.diamond(ui, center + Vector2(0, 137), 4, gold, true)
	var gallery := Rect2(offset.x + 672, vp.y - 68, 524, 56)
	var hovered: bool = ui.register(gallery, "bt_gallery")
	th.txt_center(ui, "bold", gallery, "蛊师列传   ·   切换形貌   H", 17, gold if hovered else paper)


func render(ui, chars: Array) -> void:
	var vp: Vector2 = ui.vp_size()
	var origin := ((vp - Vector2(1280, 800)) * 0.5).floor()
	var th = ui.brotato.th
	th.backdrop(ui, vp)
	th.landscape_band(ui, ui.art, Rect2(origin + Vector2(48, 22), Vector2(1184, 88)),
		"qingmao", "蛊师列传", "点选形貌带入战斗，按空格预览站立、奔跑与受击动作。")
	var ghits: Array = []
	th.tab_btn(ui, ghits, "bt_motion", Rect2(origin + Vector2(830, 44), Vector2(210, 44)),
		"动作 · " + PREVIEW_NAMES[preview] + " [Space]", preview != 0, true, 14)
	th.seal_btn(ui, ghits, "bt_gallery", Rect2(origin + Vector2(1061, 44), Vector2(150, 44)), "返回 [Esc]", true, 15)
	for h in ghits:
		ui.buttons.append({"rect": h["rect"], "action": str(h["id"]), "enabled": true})
	var scenes := [["qingmao", "huanglong"], ["white_bone", "hu_immortal"], ["sancha", "shang_arena"]]
	for i in mini(3, chars.size()):
		var c: Dictionary = chars[i]
		var spec := profile(c)
		var x := origin.x + 48 + 400 * i
		var head := Rect2(x, origin.y + 124, 384, 48)
		th.panel(ui, head, "bg_card", "border_warm", 1.0)
		th.txt(ui, "brush", head.position + Vector2(16, 33), c.name, 27, th.c("ink_title"))
		th.txt_center(ui, "bold", Rect2(head.position + Vector2(222, 0), Vector2(156, 48)),
			spec.tag, 15, th.readable_accent(Color(spec.tone)))
		for j in spec.forms.size():
			var form: Dictionary = spec.forms[j]
			var tile := Rect2(x, origin.y + 183 + j * 258, 384, 244)
			var hot: bool = ui.register(tile, "bt_look:%d:%d" % [i, j])
			_gallery_tile(ui, th, c, form, tile, scenes[i][j], form.key == current(c).key, hot)
	var foot := Rect2(origin + Vector2(48, 712), Vector2(1184, 58))
	th.panel(ui, foot, "bg_sidebar", "border_warm", 1)
	th.txt(ui, "ui_bold", foot.position + Vector2(20, 35), "1 / 2 / 3   切换对应蛊师形貌       H / Esc   返回", 15, th.c("accent"))
	th.txt(ui, "ui", foot.position + Vector2(870, 35), "形貌只改变外观，战斗沿用本局数值。", 15, th.c("ink_muted"))


func _gallery_tile(ui, th, c: Dictionary, form: Dictionary, tile: Rect2, scene: String, active: bool, hot: bool) -> void:
	var rim := "accent" if active or hot else "border_warm"
	th.panel(ui, tile, "bg_card", rim, 2.5 if active or hot else 1.0)
	var image := Rect2(tile.position + Vector2(5, 5), Vector2(tile.size.x - 10, 158))
	ui.draw_rect(image, Color("23444a"))
	ui.art.landscape(ui, scene, image)
	ui.art.fade(ui, image, Color("062324f5"), Color("07292b17"), true)
	var at := tile.position
	medallion(ui, c, form, at + Vector2(70, 84), 48)
	th.txt(ui, "brush", at + Vector2(135, 79), form.label, 25, Color("fff2cf"))
	th.txt(ui, "ui_bold", at + Vector2(137, 106), form.chapter, 13, Color("ffe1a5"))
	ui.draw_set_transform(at + Vector2(313, 142), 0.0, Vector2(39, 7))
	ui.draw_circle(Vector2.ZERO, 1.0, Color("06202574"))
	ui.draw_set_transform(Vector2.ZERO)
	figure(ui, c, form, at + Vector2(313, 84), 124)
	th.txt(ui, "ui_bold", at + Vector2(19, 194), form.notes[0], 15, th.c("ink_primary"))
	th.txt(ui, "ui", at + Vector2(19, 219), form.notes[1], 14, th.c("ink_muted"))
	if active or hot:
		var stamp := Rect2(at + Vector2(284, 185), Vector2(80, 36))
		th.plaque(ui, stamp, Color("9f3824" if active else "115448"), Color("d8b970"), true)
		th.txt_center(ui, "ui_bold", stamp, "已选" if active else "选用", 14, Color("fff3d1"))
