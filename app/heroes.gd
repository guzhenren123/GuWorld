extends RefCounted

# Artwork belongs to the local game. Re-importing the mod never replaces it.
const Desk = preload("res://app/desk.gd")
const PROFILES := "res://art/pixel/heroes/profiles.json"
const INK = Desk.INK
const GOLD = Desk.GOLD
const MUTED = Desk.MUTED
const BG = Desk.BG
const LINE = Desk.LINE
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

func _tile(ui, box: Rect2, tone: Color, active: bool, hovered: bool) -> void:
	var base := Color("112039").lerp(tone, 0.08 if active or hovered else 0.0)
	var edge := tone if active or hovered else Color("42617a")
	ui.draw_rect(box, base)
	ui.art.fade(ui, box, Color(tone, 0.18), Color(BG, 0.48))
	ui.draw_rect(box, edge, false, 2.0)
	ui.art.filigree(ui, box.grow(-5), tone if active or hovered else Color(tone, 0.56), 19)
	if active:
		ui.block(box.position.x + 2, box.position.y + 27, 3, box.size.y - 54, tone)

func title_cards(ui, chars: Array) -> void:
	var vp: Vector2 = ui.vp_size()
	var ox := floorf((vp.x - 1280.0) * 0.5)
	var oy := floorf((vp.y - 800.0) * 0.5)
	var th = ui.brotato.th if "brotato" in ui and ui.brotato != null else null
	if th != null and th.is_mcs() and ui.art.enabled:
		# Airy floating vertical hanging scrolls — NO heavy opaque dark backing panel!
		th.txt(ui, "brush", Vector2(ox + 668, oy + 324), "蛊师名录", 28, th.c("ink_title"))
		th.txt(ui, "body", Vector2(ox + 786, oy + 322), "点选人物直接出战 · 可切换原著形貌", 12, th.c("ink_muted"))
		var ghits: Array = []
		th.tab_btn(ui, ghits, "bt_gallery", Rect2(ox + 1046, oy + 294, 152, 38), "切换形貌 [H]", false, true, 13)
		for h in ghits:
			ui.buttons.append({"rect": h["rect"], "action": str(h["id"]), "enabled": true})
		for i in mini(chars.size(), 3):
			var c: Dictionary = chars[i]
			var spec := profile(c)
			var form := current(c)
			var tone := Color(spec.tone)
			var x := ox + 662 + i * 184
			var rect := Rect2(x, oy + 358, 176, 267)
			var hot: bool = ui.register(rect, "bt_portrait:" + str(i))
			var lift := -6.0 if hot else (0.0 if i != 1 else -8.0)
			var s_rect := Rect2(x - 10, oy + 340 + lift, 196, 294)
			th.draw_scroll_v(ui, s_rect, Color(1.04, 1.03, 0.99, 1.0) if hot else Color.WHITE)
			var f_ctr := Vector2(x + 88, oy + 444 + lift)
			face(ui, c, form, f_ctr, Vector2(64, 64))
			th.draw_portrait_ring(ui, f_ctr, 94.0)
			th.txt_center(ui, "brush", Rect2(x + 14, oy + 532 + lift, 148, 28), c.name, 22, th.c("cinnabar") if hot else th.c("ink_title"))
			th.txt_center(ui, "bold", Rect2(x + 14, oy + 560 + lift, 148, 18), spec.tag, 12, th.readable_accent(tone))
			th.txt_center(ui, "body", Rect2(x + 14, oy + 579 + lift, 148, 18), form.label, 11, th.c("ink_muted"))
		return
	var panel := Rect2(ox + 642, oy + 286, 584, 390)
	ui.draw_rect(panel, Color("081325ed"))
	ui.draw_rect(panel, Desk.BRONZE, false, 2.0)
	ui.art.filigree(ui, panel.grow(-5), GOLD, 21)
	ui.txt(ox + 670, oy + 308, "蛊师列传", 32, INK)
	ui.button(ox + 1053, oy + 305, 146, 36, "H   切换形貌", "bt_gallery", false, GOLD)
	for i in mini(chars.size(), 3):
		var c: Dictionary = chars[i]
		var spec := profile(c)
		var form := current(c)
		var tone := Color(spec.tone)
		var x := ox + 662 + i * 184
		var rect := Rect2(x, oy + 358, 176, 267)
		var hot: bool = ui.register(rect, "bt_portrait:" + str(i))
		_tile(ui, rect, tone, false, hot)
		face(ui, c, form, Vector2(x + 88, oy + 439), Vector2(154, 140))
		ui.rule(x + 12, oy + 510, 152, tone)
		ui.centered(x, oy + 514, 176, c.name, 32, GOLD if hot else INK)
		figure(ui, c, form, Vector2(x + 44, oy + 587), 55)
		ui.centered(x + 68, oy + 562, 99, spec.tag, 16, tone)
		ui.centered(x + 68, oy + 588, 99, form.label, 16, MUTED)
	ui.centered(ox + 642, oy + 640, 584, "点选人物出战     ·     每人可选两种原著形貌", 16, MUTED)

func setup_card(ui, c: Dictionary, i: int, active: bool) -> void:
	var spec := profile(c)
	var form := current(c)
	var tone := Color(spec.tone)
	var y := 210 + i * 148
	# Register the small control first so its click never selects the containing card.
	var switch_hot: bool = ui.register(Rect2(310, y + 13, 91, 31), "bt_change:" + str(i))
	var box := Rect2(56, y, 360, 134)
	var hot: bool = ui.register(box, "bt_char:" + str(i))
	_tile(ui, box, tone, active, hot)
	face(ui, c, form, Vector2(119, y + 66), Vector2(104, 110))
	ui.txt(186, y + 15, c.name, 20, GOLD if active else INK)
	ui.txt(186, y + 45, form.label + " · " + spec.tag, 16, tone)
	ui.txt(186, y + 73, spec.play[0], 16, INK)
	ui.txt(186, y + 99, spec.play[1], 16, MUTED)
	ui.centered(310, y + 17, 91, "换形貌", 16, INK if switch_hot else GOLD)
	ui.rule(324, y + 38, 63, GOLD if switch_hot else Desk.BRONZE)

func render(ui, chars: Array) -> void:
	var vp: Vector2 = ui.vp_size()
	var ox := floorf((vp.x - 1280.0) * 0.5)
	var oy := floorf((vp.y - 800.0) * 0.5)
	var th = ui.brotato.th if "brotato" in ui and ui.brotato != null else null
	if th != null and th.is_mcs() and ui.art.enabled:
		th.backdrop(ui, vp)
		th.txt(ui, "bold", Vector2(ox + 56, oy + 36), "蛊 界  ·  人 物 名 录", 14, th.c("accent"))
		th.txt(ui, "brush", Vector2(ox + 52, oy + 82), "蛊师列传", 42, th.c("ink_title"))
		th.txt(ui, "body", Vector2(ox + 240, oy + 80), "点选形貌带入战斗，按空格预览站立 / 奔跑 / 受击动作", 13, th.c("ink_muted"))
		var ghits: Array = []
		th.tab_btn(ui, ghits, "bt_motion", Rect2(ox + 830, oy + 51, 210, 44), "动作 · " + PREVIEW_NAMES[preview] + " [Space]", preview != 0, true, 14)
		th.seal_btn(ui, ghits, "bt_gallery", Rect2(ox + 1061, oy + 51, 164, 44), "返回 [Esc]", true, 15)
		for h in ghits:
			ui.buttons.append({"rect": h["rect"], "action": str(h["id"]), "enabled": true})
		for i in mini(3, chars.size()):
			var c: Dictionary = chars[i]
			var spec := profile(c)
			var tone := Color(spec.tone)
			var x := ox + 56 + 394 * i
			th.txt(ui, "brush", Vector2(x + 18, oy + 156), c.name, 28, th.c("ink_title"))
			th.txt(ui, "bold", Vector2(x + 216, oy + 154), spec.tag, 14, th.readable_accent(tone))
			for j in spec.forms.size():
				var form: Dictionary = spec.forms[j]
				var active: bool = form.key == current(c).key
				var y: float = oy + 187 + j * 260
				var tile := Rect2(x, y, 378, 244)
				var hot: bool = ui.register(tile, "bt_look:%d:%d" % [i, j])
				var scroll_r := Rect2(x - 16, y - 16, 410, 276)
				th.draw_scroll_h(ui, scroll_r, Color(1.04, 1.02, 0.98, 1.0) if (active or hot) else Color.WHITE)
				var fctr := Vector2(x + 96, y + 84)
				face(ui, c, form, fctr, Vector2(72, 72))
				th.draw_portrait_ring(ui, fctr, 102.0)
				th.txt(ui, "brush", Vector2(x + 178, y + 48), form.label, 24, th.c("cinnabar") if active else th.c("ink_title"))
				th.txt(ui, "body", Vector2(x + 178, y + 70), form.chapter, 12, th.c("ink_muted"))
				figure(ui, c, form, Vector2(x + 296, y + 110), 76)
				th.divider(ui, x + 44, x + 334, y + 168, false)
				th.txt(ui, "body", Vector2(x + 48, y + 190), form.notes[0], 12, th.c("ink_primary"))
				th.txt(ui, "body", Vector2(x + 48, y + 210), form.notes[1], 11, th.c("ink_muted"))
				if active:
					var st_r := Rect2(x + 282, y + 176, 54, 34)
					var st_tex: Texture2D = th.ui_tex("cinnabar_seal")
					if st_tex != null:
						ui.draw_texture_rect(st_tex, st_r, false, Color.WHITE)
					th.txt_center(ui, "bold", st_r, "已选", 12, Color("fbf6ea"))
		th.divider(ui, ox + 56, ox + 1224, oy + 722, true)
		th.txt(ui, "bold", Vector2(ox + 56, oy + 754), "1 / 2 / 3  分别切换三位蛊师形貌   ·   H / Esc  返回", 13, th.c("accent"))
		th.txt(ui, "body", Vector2(ox + 920, oy + 754), "形貌只改变外观，战斗沿用本局数值。", 13, th.c("ink_muted"))
		return
	ui.backdrop("moon_pass", 0.65)
	ui.txt(ox + 55, oy + 28, "蛊 界    /    人 物", 16, GOLD)
	ui.txt(ox + 52, oy + 54, "蛊师列传", 48, INK)
	ui.txt(ox + 279, oy + 79, "点选形貌带入战斗，按空格切换动作。", 16, MUTED)
	ui.button(ox + 830, oy + 51, 210, 44, "Space   动作 · " + PREVIEW_NAMES[preview], "bt_motion", preview != 0)
	ui.button(ox + 1061, oy + 51, 164, 44, "Esc   返回", "bt_gallery", false, GOLD)
	for i in mini(3, chars.size()):
		var c: Dictionary = chars[i]
		var spec := profile(c)
		var tone := Color(spec.tone)
		var x := ox + 56 + 394 * i
		ui.art.diamond(ui, Vector2(x + 11, oy + 153), 9, tone, true)
		ui.txt(x + 30, oy + 133, c.name, 32, INK)
		ui.right(x + 204, oy + 143, 172, spec.tag, 16, tone)
		for j in spec.forms.size():
			var form: Dictionary = spec.forms[j]
			var active: bool = form.key == current(c).key
			var y: float = oy + 187 + j * 260
			var tile := Rect2(x, y, 378, 244)
			var hot: bool = ui.register(tile, "bt_look:%d:%d" % [i, j])
			_tile(ui, tile, tone, active, hot)
			face(ui, c, form, Vector2(x + 104, y + 99), Vector2(168, 160))
			ui.centered(x + 192, y + 16, 172, form.label, 32, tone if active else INK)
			figure(ui, c, form, Vector2(x + 278, y + 105), 89)
			ui.centered(x + 192, y + 157, 172, form.chapter, 16, MUTED)
			ui.rule(x + 18, y + 182, 340, Color(tone, 0.38))
			ui.txt(x + 30, y + 190, form.notes[0], 16, INK)
			ui.txt(x + 30, y + 212, form.notes[1], 16, MUTED)
			if active:
				ui.block(x + 286, y + 194, 72, 33, tone)
				ui.centered(x + 286, y + 200, 72, "已选", 16, BG)
	ui.rule(ox + 56, oy + 718, 1168)
	ui.txt(ox + 56, oy + 741, "1 / 2 / 3    分别切换三位蛊师的形貌      ·      H / Esc    返回", 16, GOLD)
	ui.right(ox + 730, oy + 741, 494, "形貌只改变外观，战斗沿用本局数值。", 16, MUTED)
