extends "res://app/growth/integration/travel_ink.gd"

const PAGE_SIZE := 4


static func slots(ui, ctrl) -> void:
	var vp: Vector2 = ui.vp_size()
	var defs = ctrl.session.defs
	var hero: Dictionary = defs.characters_by_id[ctrl.template.char_id]
	var weapon: Dictionary = defs.weapons_by_id.get(ctrl.template.weapon_id, {})
	var arena: Dictionary = defs.arenas_by_id[ctrl.template.start_arena_id]
	var full := Rect2(Vector2.ZERO, vp)
	ui.draw_rect(full, INK)
	ui.art.landscape(ui, ctrl.template.start_arena_id, full)
	ui.art.fade(ui, full, Color("041518fa"), Color("0a1b2140"), true)
	ui.art.fade(ui, full, Color("081c2020"), Color("051517e6"))
	var origin := (vp * 0.5 - Vector2(548, 274)).round()
	var x := origin.x
	var y := origin.y
	var th = ui.brotato.th
	th.txt(ui, "brush", origin + Vector2(-3, 74), "江底有天", 80, GOLD)
	seal(ui, origin + Vector2(341, 20), "行旅")
	text(ui, Rect2(x + 4, y + 95, 406, 26), "独立存档，与守擂、旧旅程分开保存", 16, MUTED)
	rule(ui, Vector2(x + 6, y + 145), 408)
	portrait(ui, hero, origin + Vector2(71, 234), 68)
	text(ui, Rect2(x + 164, y + 181, 243, 46), hero.name, 36, PAPER, "brush")
	ui.art.draw_file(ui, weapon.get("icon", ""), origin + Vector2(179, 249), Vector2.ONE * 36)
	text(ui, Rect2(x + 204, y + 232, 205, 33), weapon.get("name", "徒手"), 19, JADE)
	text(ui, Rect2(x + 166, y + 270, 242, 28), arena.name, 17, PAPER)
	rule(ui, Vector2(x + 6, y + 319), 408)
	text(ui, Rect2(x + 6, y + 335, 170, 28), "天机种子", 16, MUTED)
	right(ui, Rect2(x + 170, y + 335, 234, 28), str(ctrl.seed_value), 20, GOLD)
	button(ui, Rect2(x + 3, y + 388, 406, 68), "growth_create", "新建行旅", "Enter", "primary", 24)
	var map_label := "舆图与快行　" + ("已开启" if ctrl.session.map_enabled else "已关闭")
	button(ui, Rect2(x + 3, y + 474, 406, 49), "growth_map_mode", map_label, "M")
	_save_list(ui, ctrl, Rect2(x + 504, y, 592, 548), hero)


static func _save_list(ui, ctrl, box: Rect2, hero: Dictionary) -> void:
	var x := box.position.x
	var y := box.position.y
	panel(ui, box, EDGE, false)
	ui.brotato.th.corner_ticks(ui, box.grow(-4), Color(GOLD, 0.72), 18)
	text(ui, Rect2(x + 36, y + 20, 236, 51), "继续行旅", 34, GOLD, "brush")
	var count: int = ctrl.characters.size()
	var pages := ceili(float(count) / PAGE_SIZE)
	if count > 0:
		right(ui, Rect2(x + 290, y + 32, 264, 32), "第 %d / %d 页　共 %d 份存档" % [
			ctrl.page + 1, pages, count], 16, MUTED)
	rule(ui, Vector2(x + 36, y + 84), 520)
	if count == 0:
		var at := box.get_center() - Vector2(0, 42)
		ui.art.draw_region(ui, "res://art/mod/growth/vistas.png", Rect2(0, 0, 384, 240),
			at, Vector2(360, 225), Color("c4e5cfba"))
		ui.brotato.heroes.figure(ui, hero, ui.brotato.heroes.current(hero), at + Vector2(0, 36), 110)
		center(ui, Rect2(x + 24, y + 348, 544, 36), "尚无行旅记录", 22, PAPER)
		center(ui, Rect2(x + 24, y + 393, 544, 28), "从青茅山的枯井边启程。", 17, MUTED)
	for row in PAGE_SIZE:
		var index: int = ctrl.page * PAGE_SIZE + row
		if index >= count:
			break
		var entry: Dictionary = ctrl.characters[index]
		var ch: Dictionary = ctrl.session.defs.characters_by_id.get(entry.template_id, {})
		var r := Rect2(x + 30, y + 102 + row * 87, 532, 77)
		var action: String = "growth_resume:" + entry.character_id
		var hot: bool = ui.register(r, action)
		Controls.plate(ui, r, "row", hot, pressed(ui, r, action))
		if not ch.is_empty():
			portrait(ui, ch, r.position + Vector2(48, 38), 32)
		var top := r.position.y
		var left := r.position.x + 96
		text(ui, Rect2(left, top + 8, 148, 30), ch.get("name", "未知"), 20, GOLD)
		right(ui, Rect2(left + 152, top + 8, 218, 30), str(entry.character_id).left(22), 15, MUTED, "ui")
		text(ui, Rect2(left, top + 40, 370, 26), "天机 %d　·　第 %d 次存录" % [entry.seed, entry.revision], 16)
		var tip := r.position + Vector2(499, 38)
		ui.draw_line(tip - Vector2(22, 16), tip + Vector2(-22, 16), Color(EDGE, 0.55))
		if ui.touch_controls.is_active():
			ui.draw_polyline([tip - Vector2(5, 8), tip + Vector2(3, 0), tip + Vector2(-5, 8)], GOLD, 2, true)
		else:
			cap(ui, tip, str(row + 1), GOLD if hot else JADE)
	rule(ui, Vector2(x + 36, y + 459), 520)
	if ctrl.page > 0:
		button(ui, Rect2(x + 30, y + 477, 108, 45), "growth_prev", "上一页")
	if ctrl.page + 1 < pages:
		button(ui, Rect2(x + 150, y + 477, 108, 45), "growth_next", "下一页")
	button(ui, Rect2(x + 369, y + 477, 193, 45), "growth_back", "回大厅", "Esc")


static func _modal(ui, size: Vector2, title: String, scene: String, warning := false) -> Vector2:
	var vp: Vector2 = ui.vp_size()
	var r := Rect2(((vp - size) * 0.5).round(), size)
	ui.draw_rect(Rect2(Vector2.ZERO, vp), Color("031215bd"))
	var rim := Color("dd8962") if warning else GOLD
	panel(ui, r, rim, false)
	var band := Rect2(r.position + Vector2(8, 8), Vector2(size.x - 16, 120))
	ui.art.landscape(ui, scene, band, Color("d5e0d170"))
	ui.art.fade(ui, band, Color("07191c43"), PANEL)
	ui.brotato.th.corner_ticks(ui, r.grow(-4), rim, 16)
	ui.brotato.th.txt_center(ui, "brush", Rect2(r.position + Vector2(20, 22), Vector2(size.x - 40, 64)),
		title, 43, RED if warning else GOLD, INK)
	return r.position


static func pause(ui, ctrl) -> void:
	var s: Dictionary = ctrl.session.state
	var can_retreat: bool = ctrl.model.room.get("can_retreat", false)
	var pos := _modal(ui, Vector2(480, 470 if can_retreat else 404), "行旅暂歇", s.actor.arena_id)
	var x := pos.x + 44
	var y := pos.y
	var title: String = "%s　·　%s　·　%s" % [s.actor.char_def.name, ctrl.model.title, s.meta.character_id.left(24)]
	center(ui, Rect2(x, y + 84, 392, 30), title, 17)
	if not ctrl.model.room.is_empty():
		chapter(ui, pos + Vector2(240, 135), ctrl.model.room.completed)
	button(ui, Rect2(x, y + 168, 392, 52), "growth_back", "继续行旅", "Esc", "primary", 19)
	button(ui, Rect2(x, y + 234, 392, 52), "growth_save", "保存进度", "F5")
	button(ui, Rect2(x, y + 300, 392, 52), "growth_hub", "保存并返回大厅", "H")
	if can_retreat:
		button(ui, Rect2(x, y + 366, 392, 52), "growth_retreat", "撤回营地…", "T", "danger")


static func retreat(ui, ctrl) -> void:
	var state: Dictionary = ctrl.session.state
	var camp: String = state.world.sites[state.nav.last_camp].name
	var pos := _modal(ui, Vector2(600, 332), "撤回" + camp + "？", "defeat", true)
	var x := pos.x + 38
	var y := pos.y
	center(ui, Rect2(x, y + 102, 524, 30), "放弃本次交战中尚未拾取的掉落，返回营地。", 18, PAPER)
	center(ui, Rect2(x, y + 141, 524, 30), "保留分支、经验、已得物品和消耗。重试不会重复获奖。", 17, MUTED)
	center(ui, Rect2(x, y + 180, 524, 30), "可沿路标回到原处重试。", 17, JADE)
	rule(ui, Vector2(x, y + 222), 524)
	button(ui, Rect2(x, y + 242, 248, 52), "growth_back", "取消", "Esc", "primary")
	button(ui, Rect2(x + 266, y + 242, 258, 52), "growth_confirm_retreat", "确认撤出", "Enter", "danger")
