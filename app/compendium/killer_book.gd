extends RefCounted

# Show equipped formulas first, then the reserve, without keeping another
# copy of either. Only the visible rows need to be compiled for display.
const W = preload("res://rules/brotato/killer_weave.gd")
const Style = preload("res://app/expedition_style.gd")
const Pages = preload("res://app/compendium/killer_pages.gd")
const ORDINAL := ["一", "二", "三"]
const PER_PAGE := 6

var index := 0
var _plans := {}


func equipped(run) -> Array:
	return range(W.SLOTS).filter(func(i): return not run.custom_recipes[i].is_empty())


func count(run) -> int:
	return equipped(run).size() + run.weave_reserve.size()


func _entry(run, slots: Array, i: int) -> Dictionary:
	if i < slots.size():
		var slot: int = slots[i]
		return {"slot": slot, "recipe": run.custom_recipes[slot], "mastery": run.weave_mastery[slot]}
	return run.weave_reserve[i - slots.size()]


func current(run) -> Dictionary:
	var slots := equipped(run)
	var total: int = slots.size() + run.weave_reserve.size()
	index = clampi(index, 0, maxi(0, total - 1))
	return _entry(run, slots, index) if total else {}


func compiled(run, slot: int, recipe: Variant, mastery := 0) -> Dictionary:
	# Pointer motion redraws the whole scroll. Cache only structural compilation;
	# mastery, availability, costs and hit values still come from the live run.
	var key := [run.get_instance_id(), slot, recipe]
	if not _plans.has(key):
		if _plans.size() >= 16:
			_plans.clear()
		_plans[key.duplicate(true)] = W.build(run, slot, recipe, false)
	var km: Dictionary = _plans[key].duplicate()
	if km.get("graph", false):
		km.mastery_casts = mastery
	return km


func plan(run, entry: Dictionary) -> Dictionary:
	return compiled(run, entry.get("slot", 0), entry.recipe, entry.mastery)


func draw_list(ui, paint, th, run, hits: Array, r: Rect2) -> void:
	var slots := equipped(run)
	var total: int = slots.size() + run.weave_reserve.size()
	var page := index / PER_PAGE
	var pages := ceili(total / float(PER_PAGE))
	th.txt(ui, "brush", r.position + Vector2(3, 29), "杀招库", 24, th.c("ink_title"))
	th.txt_right(ui, "bold", Vector2(r.end.x - 4, r.position.y + 26), "共 %d 式" % total, 16, th.accent_ink())
	var h := (r.size.y - 86) / PER_PAGE
	for row in mini(PER_PAGE, total - page * PER_PAGE):
		var i := page * PER_PAGE + row
		var entry := _entry(run, slots, i)
		var km := plan(run, entry)
		var cell := Rect2(r.position.x, r.position.y + 42 + h * row, r.size.x, h - 2)
		Style.row(ui, th, cell, index == i)
		var p := Vector2(cell.position.x + 53, cell.get_center().y)
		paint.draw_file(ui, km.icon, p - Vector2(26, 0), Vector2.ONE * 41)
		var label := Style.fit(th, "bold", km.name, 18, r.size.x - 58)
		th.txt(ui, "bold", p - Vector2(0, 3), label, 18, th.c("ink_title"))
		var status := "备用"
		if entry.has("slot"):
			status = "上阵 · %s式" % ORDINAL[entry.slot]
		var available: bool = km.error == "" and run.can_activate_killer_move(km)
		status += "  %d 蛊" % km.ids.size() if available else "  暂不可用"
		th.txt(ui, "body", p + Vector2(0, 20), status, 14, th.accent_ink() if available else th.ui_text_color("health"))
		hits.append({"id": "weave:show:%d" % i, "rect": cell, "enabled": true})
	Pages.pager(ui, th, hits, "shelf", r.end - Vector2(37, 36), page, pages)


func draw_empty(ui, th, hits: Array, r: Rect2, editable: bool, travel := false) -> void:
	var c := r.get_center()
	Style.medallion(ui, th, c - Vector2(0, 95), 45, th.accent_ink())
	th.txt_center(ui, "brush", Rect2(c - Vector2(35, 130), Vector2(70, 70)), "招", 38, th.c("ink_title"))
	th.txt_center(ui, "brush", Rect2(c - Vector2(200, 34), Vector2(400, 42)), "杀招库尚未收录招式", 26, th.c("ink_title"))
	var hint := "波间休整时，在画布上推演杀招，存入招库或直接上阵。"
	if travel:
		hint = "查看传承图鉴，了解每式杀招所需的蛊虫。"
	th.txt_center(ui, "body", Rect2(c + Vector2(-320, 18), Vector2(640, 36)), hint, 17, th.c("ink_primary"))
	Style.button(ui, th, hits, "weave:slot:0", Rect2(c + Vector2(-80, 78), Vector2(160, 44)),
		"推演一式" if editable else "查看画布", true, true, 18)


func draw_footer(editor, ui, th, run, hits: Array, r: Rect2, entry: Dictionary, km: Dictionary, editable: bool) -> void:
	var y := r.end.y - 45
	var active := entry.has("slot")
	var reason := W.requirements_blocker(run, km)
	var same := W.equivalent_slot(run, km) if not active and reason == "" else -1
	var text := "选择出战位，换下的杀招会自动留在招库。"
	var warning := false
	if not editable:
		text = "行旅中仅可查阅已收录的招式" if editor.travel_reader else "只读查阅 · 波间休整且完成天赋选择后可换招"
	elif editor.confirming:
		text = "再次点击将永久忘却「%s」及其熟练度，蛊虫保留。" % km.name
		warning = true
	elif reason != "":
		text = reason
		warning = true
	elif same >= 0:
		text = "与第%s式的出手和增幅相同，只能替换该式。" % ORDINAL[same]
	elif editor.notice != "":
		text = editor.notice
	elif active:
		text = "第%s式已上阵 · 卸下后仍保留招式和熟练度。" % ORDINAL[entry.slot]
	var width := r.size.x - (295 if active else 503)
	th.txt(ui, "body", Vector2(r.position.x + 3, y + 27), Style.fit(th, "body", text, 16, width), 16,
		th.ui_text_color("health") if warning else th.c("ink_primary"))
	if active:
		Style.button(ui, th, hits, "weave:unequip", Rect2(r.end.x - 270, y + 2, 124, 40), "卸下备用", editable, false, 16)
		Style.button(ui, th, hits, "weave:slot:%d" % entry.slot, Rect2(r.end.x - 134, y, 134, 44),
			"编辑此式" if editable else "查看此式", true, true, 17)
		return
	Style.button(ui, th, hits, "weave:discard", Rect2(r.end.x - 480, y + 2, 112, 40),
		"确认忘却" if editor.confirming else "忘却此式", editable, editor.confirming, 16)
	for i in W.SLOTS:
		var verb := "编入" if run.custom_recipes[i].is_empty() else "替换"
		Style.button(ui, th, hits, "weave:equip:%d" % i, Rect2(r.end.x - 346 + i * 118, y + 2, 110, 40),
			verb + ORDINAL[i] + "式", editable and reason == "" and (same < 0 or same == i), false, 16)
