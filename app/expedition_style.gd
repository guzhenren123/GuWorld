extends RefCounted

const PAGES := ["属性", "背包", "修炼", "杀招"]
const SHORTCUTS := ["P", "I", "U", "K"]
const STONE := "res://art/mod/ui/primeval_stone.png"
const GILT := Color("e2bf7a")
const SILK := Color("fff2d6")
const INK := Color("102f30")


static func header(ui: CanvasItem, paint, th, hits: Array, r: Rect2, run, page: int) -> void:
	var y := r.position.y + 29
	var x := r.position.x
	var band := Rect2(x - 16, r.position.y - 9, r.size.x + 32, 76)
	vista(ui, paint, band, str(run.arena.get("id", "qingmao")), INK, 0.42)
	ui.draw_rect(band, Color(GILT, 0.75), false)
	paint.filigree(ui, band.grow(-3), GILT, 20)
	var seal := Rect2(x + 6, y - 18, 32, 36)
	ui.draw_rect(seal, Color("c04a32"))
	ui.draw_rect(seal.grow(-2), Color("ffdab5"), false)
	ui.draw_circle(seal.position + Vector2(21, 11), 2.7, SILK, true, -1, true)
	ui.draw_polyline(PackedVector2Array([seal.position + Vector2(6, 26), seal.position + Vector2(12, 11),
		seal.position + Vector2(18, 25), seal.position + Vector2(22, 18), seal.position + Vector2(26, 26)]), SILK, 1.8, true)
	ui.draw_line(seal.position + Vector2(6, 28), seal.position + Vector2(26, 28), SILK, 1.4)
	th.txt_center(ui, "brush", Rect2(x + 42, y - 27, 120, 54), "行旅卷", 38, SILK)
	var w := minf(134, floorf((r.size.x - 636) / PAGES.size()))
	var place_width := r.size.x * 0.5 - w * PAGES.size() * 0.5 - 191
	ui.draw_line(Vector2(x + 169, y - 17), Vector2(x + 169, y + 17), Color(GILT, 0.55))
	th.txt(ui, "bold", Vector2(x + 184, y - 5), fit(th, "bold", run.arena.get("name", "青茅山"), 17, place_width), 17, SILK)
	th.txt(ui, "body", Vector2(x + 184, y + 19), "第 %d / %d 波" % [run.wave, run.max_waves], 15, GILT)
	for i in PAGES.size():
		var cell := Rect2(r.get_center().x + (i - PAGES.size() * 0.5) * w, y - 26, w, 56)
		_page_tab(ui, paint, th, cell, i, i == page)
		hits.append({"id": "exp_tab:%d" % i, "rect": cell, "enabled": true})

	var money := Rect2(r.end.x - 274, y - 20, 132, 40)
	paint.draw_file(ui, STONE, money.position + Vector2(14, 20), Vector2.ONE * 34)
	th.txt_center(ui, "bold", money.grow_individual(-30, 0, 0, 0), "元石  %d" % run.gold, 19, Color("ffe29e"))
	var close := Rect2(r.end.x - 122, y - 22, 116, 44)
	var hot := close.has_point(ui.pointer)
	plaque(ui, th, close, Color(GILT, 0.26 if hot else 0.08), GILT if hot else Color(GILT, 0.65))
	th.txt_center(ui, "bold", close, "合卷  Esc", 17, SILK)
	hits.append({"id": "study_close" if page == 0 else "exp_close", "rect": close, "enabled": true})


static func _page_tab(ui: CanvasItem, paint, th, r: Rect2, index: int, active: bool) -> void:
	var p := r.get_center()
	var ink := SILK
	if active:
		# The active leaf opens directly onto the paper below the landscape.
		var leaf := r.grow_individual(-3, -3, -3, 9)
		var pts: PackedVector2Array = th._chamfer_points(leaf, 10)
		pts[3] = leaf.end
		pts[4] = leaf.end - Vector2(10, 0)
		pts[6] = Vector2(leaf.position.x, leaf.end.y)
		ui.draw_colored_polygon(pts, th.c("bg_card"))
		ui.draw_polyline(PackedVector2Array([pts[6], pts[7], pts[0], pts[1], pts[2], pts[3]]), GILT, 2, true)
		ink = th.accent_ink()
		var mark := p + Vector2(0, 27)
		for side in [-1, 1]:
			ui.draw_line(mark + Vector2(side * 8, 0), mark + Vector2(side * 40, 0), th.c("border_gold"))
		diamond(ui, mark, 4, th.c("cinnabar"))
	elif r.has_point(ui.pointer):
		plaque(ui, th, r.grow(-3), Color(GILT, 0.15), Color(GILT, 0.62))
	else:
		ui.draw_line(r.position + Vector2(0, 15), r.position + Vector2(0, 41), Color(GILT, 0.4))
	var icon := ["dao", "refine", "soul", "killermove"][index] as String
	paint.draw_file(ui, "res://art/mod/ui/ui_tab_%s.png" % icon, p - Vector2(37, 0), Vector2.ONE * 35)
	th.txt_center(ui, "bold", Rect2(p - Vector2(19, 20), Vector2(50, 40)), PAGES[index], 21, ink)
	var key := Rect2(p + Vector2(34, -11), Vector2(21, 22))
	plaque(ui, th, key, Color(ink, 0.06), Color(ink, 0.45), 3)
	th.txt_center(ui, "bold", key, SHORTCUTS[index], 14, ink)


static func tab(ui: CanvasItem, th, hits: Array, id: String, r: Rect2, label: String,
		active: bool, size := 16) -> void:
	var hot := r.has_point(ui.pointer)
	var ink: Color = th.c("ink_primary")
	var face := r.grow_individual(-2, -3, -2, -3)
	if active:
		ink = th.c("btn_on_accent")
		plaque(ui, th, face, primary_fill(th), th.c("border_gold"), 6)
		diamond(ui, Vector2(face.get_center().x, face.end.y), 3, th.c("border_gold"))
	elif hot:
		ink = th.accent_ink()
		plaque(ui, th, face, Color(ink, 0.09), Color(ink, 0.5), 6)
	th.txt_center(ui, "bold" if active else "body", face, label, size, ink)
	hits.append({"id": id, "rect": r, "enabled": true})


static func button(ui: CanvasItem, th, hits: Array, id: String, r: Rect2, label: String,
		enabled := true, primary := false, size := 17) -> void:
	var hot := enabled and r.has_point(ui.pointer)
	var ink: Color = th.accent_ink() if enabled else th.c("ink_muted")
	var fill := Color(ink, 0.16 if hot else (0.08 if enabled else 0.045))
	var stroke := Color(ink, 0.95 if hot else (0.62 if enabled else 0.29))
	if enabled and primary:
		ink = th.c("btn_on_accent")
		fill = primary_fill(th)
		if hot:
			fill = fill.darkened(0.12) if ink.get_luminance() > 0.5 else fill.lightened(0.14)
		stroke = th.c("border_gold")
		var shadow := r
		shadow.position.y += 2
		ui.draw_colored_polygon(th._chamfer_points(shadow, 8), Color("07171540"))
	plaque(ui, th, r, fill, stroke)
	if enabled and primary:
		th._stroke_closed(ui, th._chamfer_points(r.grow(-4), 6), Color(ink, 0.55))
		if measure(th, "bold", label, size) < r.size.x - 50:
			for x in [r.position.x + 17, r.end.x - 17]:
				diamond(ui, Vector2(x, r.get_center().y), 3, Color(ink, 0.8))
	th.txt_center(ui, "bold", r.grow_individual(-5, 0, -5, 0), label, size, ink)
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


static func plaque(ui: CanvasItem, th, r: Rect2, fill: Color, rim: Color, cut := 8.0) -> void:
	var shape: PackedVector2Array = th._chamfer_points(r, cut)
	ui.draw_colored_polygon(shape, fill)
	th._stroke_closed(ui, shape, rim, 1.1)


static func vista(ui: CanvasItem, paint, r: Rect2, scene: String, tint: Color, opacity := 0.6) -> void:
	ui.draw_rect(r, tint)
	paint.landscape(ui, scene, r, Color(Color.WHITE, opacity))
	paint.fade(ui, r, Color(tint, 0.04), Color(tint, 0.72))
	ui.draw_rect(r, Color(GILT, 0.72), false)


# Keep a quiet backing behind the icon, with the landscape visible at the sides.
static func showcase(ui: CanvasItem, paint, th, r: Rect2, scene: String, tint: Color, radius: float,
		dark := false) -> void:
	vista(ui, paint, r, scene, tint, 0.78)
	paint.filigree(ui, r.grow(-4), Color(GILT, 0.9), 24)
	var p := r.get_center()
	var halo := Color("0a1b21")
	ui.draw_circle(p + Vector2(0, 3), radius + 4, Color(halo, 0.36), true, -1, true)
	ui.draw_circle(p, radius, SILK, true, -1, true)
	th.draw_astrolabe(ui, p, radius * 2.04)
	if dark:
		ui.draw_circle(p, radius * 0.86, tint, true, -1, true)
		for i in 5:
			ui.draw_circle(p, radius * (0.81 - i * 0.11), Color(SILK, 0.05), true, -1, true)
	ui.draw_arc(p, radius, 0, TAU, 96, GILT, 1.8, true)
	ui.draw_arc(p, radius + 5, 0, TAU, 96, Color(SILK, 0.65), 1, true)
	for side in [-1, 1]:
		var end := p + Vector2((r.size.x / 2 - 15) * side, 0)
		var start := p + Vector2((radius + 6) * side, 0)
		ui.draw_line(start, end, Color(GILT, 0.78))
		diamond(ui, start, 5, GILT)
		diamond(ui, end, 3, GILT)
		diamond(ui, p + Vector2(0, (radius + 4) * side), 4, SILK)


static func practice_state(ui: CanvasItem, paint, th, r: Rect2, icon: String, soul: bool,
		stage: String, value: String, ratio: float, ink: Color) -> void:
	var scene := "stone_forest" if soul else "hu_immortal"
	var tint := Color("292241") if soul else INK
	var picture := Rect2(r.position + Vector2(0, 55), Vector2(r.size.x, r.size.y - 340))
	var radius := minf(r.size.x * 0.40, picture.size.y * 0.45)
	showcase(ui, paint, th, picture, scene, tint, radius, true)
	if not paint.draw_file(ui, icon, picture.get_center(), Vector2.ONE * radius * (1.81 if soul else 1.62)):
		th.txt_center(ui, "brush", picture, "魂" if soul else "窍", 46, SILK)
	var y := r.end.y - 250
	th.txt_center(ui, "brush", Rect2(r.position.x, y - 22, r.size.x, 34), stage, 28, ink)
	th.txt_center(ui, "bold", Rect2(r.position.x, y + 16, r.size.x, 26), value, 19, th.c("ink_primary"))
	meter(ui, th, Rect2(r.position.x + 5, y + 50, r.size.x - 10, 9), ratio, ink)
	for pos in [y + 101, y + 136]:
		th.divider(ui, r.position.x, r.end.x, pos, false)


static func action_icon(ui: CanvasItem, paint, th, center: Vector2, icon: String, active: bool) -> void:
	var edge: Color = th.c("border_gold")
	ui.draw_circle(center, 30, Color(edge, 0.15), true, -1, true)
	ui.draw_circle(center, 30, Color(edge, 0.82), false, 1.2, true)
	if active:
		ui.draw_circle(center, 33, edge, false, 1, true)
		diamond(ui, center - Vector2(0, 33), 4, edge)
	paint.draw_file(ui, "res://art/mod/ui/refinement/action_%s.png" % icon, center,
		Vector2.ONE * 58, Color(Color.WHITE, 1.0 if active else 0.8))


static func section(ui: CanvasItem, th, r: Rect2, title: String, note := "", size := 25) -> void:
	var p := r.position + Vector2(8, 23)
	diamond(ui, p, 7, th.c("border_gold"))
	diamond(ui, p, 4, th.c("cinnabar"))
	th.txt(ui, "brush", r.position + Vector2(22, 32), title, size, th.c("ink_title"))
	if not note.is_empty():
		th.txt_right(ui, "bold", Vector2(r.end.x, r.position.y + 30), note, 16, th.accent_ink())
	th.divider(ui, r.position.x, r.end.x, r.position.y + 48, false)
	ui.draw_line(r.position + Vector2(0, 48), r.position + Vector2(63, 48), th.c("border_gold"), 2)


static func footer(ui: CanvasItem, th, r: Rect2, height := 64.0) -> void:
	var band := Rect2(r.position.x - 13, r.end.y - height, r.size.x + 26, height + 9)
	ui.draw_rect(band, Color(th.c("bg_card_alt"), 0.78))
	ui.draw_line(band.position, band.position + Vector2(band.size.x, 0), Color(th.c("border_gold"), 0.7))
	for x in [band.position.x, band.end.x]:
		diamond(ui, Vector2(x, band.position.y), 3.5, th.c("border_gold"))


static func meter(ui: CanvasItem, th, r: Rect2, ratio: float, color: Color) -> void:
	ui.draw_rect(r.grow(1), Color(th.c("border_gold"), 0.78))
	ui.draw_rect(r, th.c("progress_track"))
	var bar := Rect2(r.position, Vector2(r.size.x * clampf(ratio, 0, 1), r.size.y))
	if bar.size.x > 0:
		ui.draw_rect(bar, color)
		ui.draw_rect(Rect2(bar.position, Vector2(bar.size.x, bar.size.y * 0.4)), Color(SILK, 0.23))
		diamond(ui, Vector2(bar.end.x, bar.get_center().y), r.size.y * 0.7, th.c("border_gold"))
		diamond(ui, Vector2(bar.end.x, bar.get_center().y), r.size.y * 0.38, SILK)


static func row(ui: CanvasItem, th, r: Rect2, selected: bool, enabled := true) -> void:
	var hot := enabled and r.has_point(ui.pointer)
	if not selected and not hot:
		return
	var ink: Color = th.accent_ink()
	plaque(ui, th, r, Color(ink, 0.14 if hot and selected else (0.11 if selected else 0.055)),
		Color(ink, 0.79 if selected else 0.38), 6)
	if selected:
		var center := Vector2(r.position.x + 2, r.get_center().y)
		diamond(ui, center, 5.5, ink)
		diamond(ui, center, 2.6, GILT)
		for sign_y in [-1, 1]:
			ui.draw_line(center + Vector2(0, 8 * sign_y), center + Vector2(0, (r.size.y * 0.5 - 5) * sign_y), ink, 2)


static func column_rule(ui: CanvasItem, th, x: float, top: float, bottom: float) -> void:
	var ink := Color(th.c("border_gold"), 0.6)
	ui.draw_line(Vector2(x, top + 7), Vector2(x, bottom - 7), ink)
	for y in [top, bottom]:
		diamond(ui, Vector2(x, y), 4, th.c("border_gold"))
		diamond(ui, Vector2(x, y), 2, th.c("bg_card"))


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
