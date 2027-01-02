extends "res://app/growth/integration/travel_ink.gd"

## Independent journeys share the read-only pages with the expedition.
## The cover follows the live location and cleared rooms, including on reload.
const Style = preload("res://app/expedition_style.gd")
const TAB_ICONS := ["dao", "refine", "soul", "killermove"]


static func draw(ui, ctrl) -> void:
	var book = ctrl.book
	var vp: Vector2 = ui.vp_size()
	ui.draw_rect(Rect2(Vector2.ZERO, vp), Color("081319ce"))
	var sheet: Rect2 = book.th.draw_expedition_scroll(ui, vp)
	var hits := []
	book.expedition.draw_page(ui, ui.art, book.th, book, hits, sheet.grow_individual(0, -80, 0, 0), true)
	for entry in hits:
		entry.action = entry.id
		ui.buttons.append(entry)
	_header(ui, sheet, ctrl.model, book)
	if ui.focus >= 0 and ui.focus < ui.buttons.size():
		book.th.corner_ticks(ui, ui.buttons[ui.focus].rect.grow(3), GOLD, 9)


static func _header(ui, r: Rect2, model: Dictionary, book) -> void:
	var x := r.position.x
	var y := r.position.y + 29
	var band := Rect2(x - 16, y - 38, r.size.x + 32, 76)
	Style.vista(ui, ui.art, band, book.run.arena_id, INK, 0.5)
	ui.art.filigree(ui, band.grow(-4), EDGE, 16)
	Controls.emblem(ui, "book", Vector2(x + 25, y), 48)
	center(ui, Rect2(x + 53, y - 27, 106, 54), "行旅卷", 34, PAPER, "brush")
	ui.draw_line(Vector2(x + 168, y - 17), Vector2(x + 168, y + 17), EDGE)
	var location := Rect2(x + 182, y - 23, 96, 24)
	if model.room.is_empty():
		location.position.y += 12
	else:
		text(ui, Rect2(x + 182, y + 1, 96, 24), "已过 %d / 10" % model.room.completed, 15, GOLD)
	text(ui, location, model.title, 18)
	var step := (r.size.x - 550) / Style.PAGES.size()
	var page: int = book.expedition.page
	for i in Style.PAGES.size():
		var rect := Rect2(x + 284 + i * step, y - 26, step - 7, 52)
		_tab(ui, rect, i, i == page)
	ui.art.draw_file(ui, STONE, Vector2(r.end.x - 238, y), Vector2.ONE * 35)
	text(ui, Rect2(r.end.x - 215, y - 18, 90, 36), "元石 %d" % book.run.gold, 18, GOLD)
	button(ui, Rect2(r.end.x - 120, y - 26, 118, 52), "study_close" if page == 0 else "exp_close", "合卷", "Esc")


static func _tab(ui, r: Rect2, index: int, active: bool) -> void:
	var action := "exp_tab:%d" % index
	var hot: bool = ui.register(r, action)
	var down := pressed(ui, r, action)
	Controls.plate(ui, r, "primary" if active else "row", hot, down)
	var touch: bool = ui.touch_controls.is_active()
	var p := r.get_center() + Vector2(-40 if not touch else -28, int(down))
	ui.art.draw_file(ui, "res://art/mod/ui/ui_tab_%s.png" % TAB_ICONS[index], p, Vector2.ONE * 35)
	var ink := Controls.INK if active else PAPER
	center(ui, Rect2(p + Vector2(17, -19), Vector2(52, 38)), Style.PAGES[index], 23, ink, "brush")
	if not touch:
		cap(ui, Vector2(r.end.x - 22, p.y), Style.SHORTCUTS[index], PAPER if active else JADE)
	if active:
		Art.diamond(ui, Vector2(r.get_center().x, r.end.y + 1), 5, GOLD)
