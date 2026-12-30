extends RefCounted

# Controls drawn directly on the sheet. Neither a tab nor a disabled action
# should look as heavy as the one action that commits a change.
const PAGES := ["属性", "背包", "修炼", "杀招"]
const SHORTCUTS := ["P", "I", "U", "K"]
const STONE := "res://art/mod/ui/primeval_stone.png"


static func header(ui: CanvasItem, paint, th, hits: Array, r: Rect2, run, page: int) -> void:
	var y := r.position.y + 28
	var x := r.position.x
	var seal := Rect2(x, y - 16, 29, 32)
	var red: Color = th.c("cinnabar")
	ui.draw_rect(seal, red, false, 1.5)
	ui.draw_rect(seal.grow(-3), red)
	var stamp := Color("fff4dd")
	ui.draw_circle(seal.position + Vector2(19, 10), 2.7, stamp, true, -1, true)
	ui.draw_polyline(PackedVector2Array([seal.position + Vector2(5, 23), seal.position + Vector2(11, 10),
		seal.position + Vector2(16, 22), seal.position + Vector2(20, 16), seal.position + Vector2(24, 23)]), stamp, 1.7, true)
	ui.draw_line(seal.position + Vector2(6, 25), seal.position + Vector2(23, 25), stamp, 1.4)
	th.txt(ui, "brush", Vector2(x + 39, y + 11), "行旅卷", 34, th.c("ink_title"))
	var place := "%s  ·  第 %d / %d 波" % [run.arena.get("name", "青茅山"), run.wave, run.max_waves]
	var w := 101.0
	var place_width := r.size.x * 0.5 - w * PAGES.size() * 0.5 - 168
	th.txt(ui, "body", Vector2(x + 154, y + 6), fit(th, "body", place, 16, place_width), 16, th.c("ink_primary"))
	for i in PAGES.size():
		var tab_rect := Rect2(r.get_center().x + (i - PAGES.size() * 0.5) * w, y - 24, w, 50)
		tab(ui, th, hits, "exp_tab:%d" % i, tab_rect, PAGES[i], i == page, 21, SHORTCUTS[i])
		if i > 0:
			var p := Vector2(tab_rect.position.x, y)
			ui.draw_line(p - Vector2(0, 9), p + Vector2(0, 9), th.c("border_warm"))

	var gold := "元石  %d" % run.gold
	var gold_end := Vector2(r.end.x - 142, y + 7)
	var length := measure(th, "bold", gold, 19)
	paint.draw_file(ui, STONE, gold_end - Vector2(length + 19, 7), Vector2.ONE * 32)
	th.txt_right(ui, "bold", gold_end, gold, 19, th.ui_text_color("gold"))
	button(ui, th, hits, "study_close" if page == 0 else "exp_close",
		Rect2(r.end.x - 116, y - 22, 116, 44), "合卷  Esc", true, false, 16)
	th.divider(ui, x, r.end.x, r.position.y + 62, false)


static func tab(ui: CanvasItem, th, hits: Array, id: String, r: Rect2, label: String,
		active: bool, size := 16, shortcut := "") -> void:
	var hot := r.has_point(ui.pointer)
	var ink: Color = th.accent_ink() if active or hot else th.c("ink_primary")
	var center := r.get_center()
	if active or hot:
		var fill: Color = Color(th.c("accent"), 0.13 if active else 0.07)
		ui.draw_colored_polygon(th._chamfer_points(r.grow(-2), 6), fill)
	if active:
		var line_y := r.end.y - 2
		var gold: Color = th.c("border_gold")
		var p := Vector2(center.x, line_y)
		ui.draw_line(Vector2(r.position.x + 6, line_y), p - Vector2(7, 0), ink, 2)
		ui.draw_line(p + Vector2(7, 0), Vector2(r.end.x - 6, line_y), ink, 2)
		diamond(ui, p, 4.5, gold)
	var text_rect := r
	if shortcut != "":
		text_rect.size.x -= 26
		var key := Rect2(center.x + 17, center.y - 11, 23, 22)
		th._stroke_closed(ui, th._chamfer_points(key, 3), Color(ink, 0.5))
		th.txt_center(ui, "bold", key, shortcut, 14, ink)
	th.txt_center(ui, "bold" if active else "body", text_rect, label, size, ink)
	hits.append({"id": id, "rect": r, "enabled": true})


static func button(ui: CanvasItem, th, hits: Array, id: String, r: Rect2, label: String,
		enabled := true, primary := false, size := 17) -> void:
	var hot := enabled and r.has_point(ui.pointer)
	var ink: Color = th.accent_ink() if enabled else th.c("ink_muted")
	var fill := Color(ink, 0.13 if hot else 0.045)
	var stroke := Color(ink, 0.95 if hot else (0.58 if enabled else 0.25))
	if enabled and primary:
		ink = th.c("btn_on_accent")
		fill = primary_fill(th)
		if hot:
			fill = fill.darkened(0.12) if ink.get_luminance() > 0.5 else fill.lightened(0.14)
		stroke = fill.lerp(th.c("ink_title"), 0.32)
	var shape: PackedVector2Array = th._chamfer_points(r, 8)
	ui.draw_colored_polygon(shape, fill)
	th._stroke_closed(ui, shape, stroke, 1.25)
	if enabled and primary:
		th._stroke_closed(ui, th._chamfer_points(r.grow(-4), 6), Color(ink, 0.48))
		for x in [r.position.x + 17, r.end.x - 17]:
			diamond(ui, Vector2(x, r.get_center().y), 3, Color(ink, 0.8))
	th.txt_center(ui, "bold", r, label, size, ink)
	hits.append({"id": id, "rect": r, "enabled": enabled})


static func primary_fill(th) -> Color:
	var fill: Color = th.c("accent")
	var text: Color = th.c("btn_on_accent")
	var ink := text.srgb_to_linear().get_luminance() + 0.05
	for i in 6:
		var bg := fill.srgb_to_linear().get_luminance() + 0.05
		if maxf(bg, ink) >= 4.5 * minf(bg, ink):
			break
		fill = fill.darkened(0.08) if ink > bg else fill.lightened(0.08)
	return fill


static func diamond(ui: CanvasItem, center: Vector2, size: float, color: Color) -> void:
	var x := Vector2(size, 0)
	var y := Vector2(0, size)
	ui.draw_colored_polygon(PackedVector2Array([center - y, center + x, center + y, center - x]), color)


static func row(ui: CanvasItem, th, r: Rect2, selected: bool, enabled := true) -> void:
	if not selected and not (enabled and r.has_point(ui.pointer)):
		return
	var ink: Color = th.c("accent")
	var wash := Color(ink, 0.16 if selected else 0.085)
	var clear := Color(ink, 0.015)
	ui.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end,
			Vector2(r.position.x, r.end.y)]), PackedColorArray([wash, clear, clear, wash]))
	if selected:
		var center := Vector2(r.position.x + 2, r.get_center().y)
		diamond(ui, center, 4.5, th.accent_ink())
		for sign_y in [-1, 1]:
			ui.draw_line(center + Vector2(0, 8 * sign_y), center + Vector2(0, (r.size.y * 0.5 - 5) * sign_y), ink, 2)


static func column_rule(ui: CanvasItem, th, x: float, top: float, bottom: float) -> void:
	var ink := Color(th.c("border_gold"), 0.45)
	ui.draw_line(Vector2(x, top + 7), Vector2(x, bottom - 7), ink)
	diamond(ui, Vector2(x, top), 3.5, ink)
	diamond(ui, Vector2(x, bottom), 3.5, ink)


static func medallion(ui: CanvasItem, th, center: Vector2, radius: float, ink: Color) -> void:
	for i in 4:
		ui.draw_circle(center, radius * (1.0 - i * 0.15), Color(ink, 0.032), true, -1, true)
	ui.draw_arc(center, radius, -1.28, 4.4, 80, Color(ink, 0.52), 1.7, true)
	ui.draw_arc(center, radius - 4, 1.85, 4.28, 44, Color(ink, 0.25), 4.0, true)
	ui.draw_arc(center, radius - 5, -0.6, 1.16, 40, Color(ink, 0.24), 1, true)
	diamond(ui, center - Vector2(0, radius), 5, th.c("border_gold"))


static func measure(th, kind: String, text: String, size: int) -> float:
	return th.font(kind).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


static func fit(th, kind: String, text: String, size: int, width: float) -> String:
	if measure(th, kind, text, size) <= width:
		return text
	var end := mini(text.length(), ceili(width / size) * 3)
	while end > 0 and measure(th, kind, text.left(end) + "…", size) > width:
		end -= 1
	return text.left(end) + "…"
