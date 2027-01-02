extends RefCounted

## Shared drawing primitives for the field and the journey menus. Geometry is
## in the same logical coordinates as Desk.register, including on touch.
const Art = preload("res://app/dungeon/dungeon_art.gd")
const Controls = preload("res://app/growth/control_skin.gd")
const INK := Color("0a191d")
const PANEL := Color("0b2225ef")
const GOLD := Color("f3d399")
const JADE := Color("90e3c9")
const PAPER := Color("fff3da")
const MUTED := Color("b3c9c3")
const RED := Color("ffa289")
const EDGE := Color("957f57")
const STONE := "res://art/mod/ui/primeval_stone.png"


static func text(ui, r: Rect2, s: String, px := 16, color := PAPER, face := "bold",
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	if s.is_empty():
		return
	var th = ui.brotato.th
	var font: Font = th.font(face)
	var size := px
	var width := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if width > r.size.x:
		size = maxi(mini(px, 13), floori(px * r.size.x / width))
		s = th.fit_line(font, s, size, r.size.x)
	var pos := Vector2(r.position.x, r.get_center().y + size * 0.35).round()
	ui.draw_string(font, pos, s, align, r.size.x, size, color)


static func right(ui, r: Rect2, s: String, px := 16, color := PAPER, face := "bold") -> void:
	text(ui, r, s, px, color, face, HORIZONTAL_ALIGNMENT_RIGHT)


static func center(ui, r: Rect2, s: String, px := 16, color := PAPER, face := "bold") -> void:
	ui.brotato.th.txt_center(ui, face, r, s, px, color)


static func rule(ui, p: Vector2, width: float, ink := GOLD) -> void:
	ui.art.fade(ui, Rect2(p, Vector2(width, 1)), Color(ink, 0.62), Color(ink, 0.06), true)
	Art.diamond(ui, p, 3, ink)


static func panel(ui, r: Rect2, rim := EDGE, field := true, scene := "") -> void:
	# Behind all active rows, so gaps and disabled offers swallow field taps.
	if field:
		ui.buttons.append({"rect": r, "action": "", "enabled": false})
	var shadow := r.grow(2)
	shadow.position.y += 3
	ui.brotato.th.plaque(ui, shadow, Color("020d1166"), Color.TRANSPARENT)
	ui.brotato.th.plaque(ui, r, PANEL, rim)
	if not scene.is_empty():
		var band := Rect2(r.position + Vector2(6, 5), Vector2(r.size.x - 12, minf(78, r.size.y - 10)))
		ui.art.landscape(ui, scene, band, Color("b7d6c967"))
		ui.art.fade(ui, band, Color(PANEL, 0.25), PANEL)
	ui.art.fade(ui, Rect2(r.position + Vector2(8, 1), Vector2(r.size.x - 16, 39)),
		Color(rim, 0.12), Color(rim, 0))
	var edge := r.position + Vector2(10, 1)
	ui.draw_line(edge, edge + Vector2(29, 0), GOLD, 1.5, true)
	Art.diamond(ui, edge + Vector2(34, 0), 3, GOLD)


static func cap(ui, p: Vector2, key: String, color := GOLD) -> void:
	Controls.keycap(ui, ui.brotato.th.font("ui_bold"), p, key, color)


static func pressed(ui, r: Rect2, action: String) -> bool:
	if action.is_empty():
		return false
	if ui.touch_controls.is_active():
		if ui.growth.focus != "field":
			return r.has_point(ui.growth._tap_start)
		return action in ui.touch_controls.button_touches.values()
	return r.has_point(ui.pointer) and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


static func button(ui, r: Rect2, action: String, label: String, key := "", tone := "plain",
		px := 17) -> void:
	var hot: bool = ui.register(r, action)
	var down := pressed(ui, r, action)
	Controls.plate(ui, r, tone, hot, down)
	var caption := r.grow_individual(-8, 0, -8, 0)
	caption.position.y += int(down)
	if not key.is_empty() and not ui.touch_controls.is_active():
		var pad := Controls.key_width(key)
		var inset := 16 if r.size.x > 210 else 9
		cap(ui, Vector2(r.end.x - pad * 0.5 - inset, caption.get_center().y), key, PAPER)
		caption.size.x -= pad + inset
		if caption.size.x - pad - inset > px * label.length():
			caption = caption.grow_individual(-pad - inset, 0, 0, 0)
	var large := r.size.y >= 50 and label.length() <= 8
	var ink := Controls.INK if tone == "primary" else PAPER
	center(ui, caption, label, px + 5 if large else px, ink, "brush" if large else "bold")


static func choice(ui, r: Rect2, action: String, focused: bool, accent := JADE) -> void:
	var enabled := not action.is_empty()
	var hot: bool = enabled and ui.register(r, action)
	var tone := "active" if focused else "row" if enabled else "disabled"
	Controls.plate(ui, r, tone, hot, pressed(ui, r, action))
	if focused or hot:
		var at := Vector2(r.position.x + 3, r.get_center().y)
		var tint := GOLD if focused else accent
		Art.diamond(ui, at, 6, INK)
		Art.diamond(ui, at, 4.5, tint)
		Art.diamond(ui, at, 1.8, INK)


static func portrait(ui, hero: Dictionary, p: Vector2, radius: float, rim := GOLD) -> void:
	var game = ui.brotato
	game.battle_hud._jewel(ui, p, Vector2.ONE * radius, INK, rim)
	game.heroes.medallion(ui, hero, game.heroes.current(hero), p, radius * 0.56)
	for dir in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		Art.diamond(ui, p + dir * radius, 3.0, rim)


static func chapter(ui, p: Vector2, completed: int) -> void:
	# Count cleared rooms only. Unvisited branches have no map or type here.
	var start := p - Vector2(90, 0)
	ui.draw_line(start, start + Vector2(180, 0), Color(GOLD, 0.46), 1.25, true)
	for i in 10:
		var at := start + Vector2(i * 20, 0)
		var active := i == completed
		var size := 7 if active or i == 9 else 5
		Art.diamond(ui, at, size + 1, INK)
		Art.diamond(ui, at, size, GOLD if active or i == 9 else Color("8c967f"))
		Art.diamond(ui, at, size - 1.5, JADE if i < completed else INK)
		if active:
			Art.diamond(ui, at, 3.5, GOLD)


static func seal(ui, p: Vector2, word: String) -> void:
	var box := Rect2(p, Vector2(26, 46))
	ui.brotato.th.plaque(ui, box, Color("992f23"), Color("dc855b"), true)
	for i in 2:
		center(ui, Rect2(p + Vector2(3, 4 + 19 * i), Vector2(20, 19)), word[i], 17, PAPER, "brush")
