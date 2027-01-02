extends RefCounted

const CULT = preload("res://rules/brotato/cultivation_v2.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const SOUL_PAGE = preload("res://app/expedition_soul.gd")
const REFINE = preload("res://rules/brotato/refinement_system.gd")
const PRACTICE = preload("res://app/compendium/aperture_soul_tab.gd")
const BOOK = preload("res://app/compendium/character_book.gd")
const RUN = preload("res://rules/brotato/run_state.gd")
const STYLE = preload("res://app/expedition_style.gd")
const KILLER = preload("res://app/compendium/killer_editor.gd")
const PAGE_IDS := ["stats", "inventory", "cultivation", "killer"]

const COLUMNS := 6
const ROWS := 5
const ROLE_NAMES := {"attack": "攻击", "defense": "防御", "movement": "移动", "control": "控制"}
const ATTACK_NAMES := ["攻一", "攻二", "攻三", "攻四"]
const FILTERS := [
	["all", "全部"], ["gu", "蛊虫"], ["equipment", "装备"], ["supply", "补给"],
	["material", "材料"], ["oddity", "奇物"], ["quest", "任务"], ["resource", "资源"],
	["other", "其他"],
]
const MATERIAL_LABELS := {
	"mortal": "凡材", "spirit": "灵材", "rare": "珍材", "moon": "月道精材",
	"strength": "力道精材", "sword": "剑道精材", "dao": "道痕精材",
}

var page := 1
var practice_mode := "soul"
var soul_page := SOUL_PAGE.new()
var killer := KILLER.new()
var inventory_filter := "all"
var inventory_sort := "recent"
var inventory_scroll := 0
var grid_area := Rect2()
var selected_key := ""
var selected_slot := -1
var return_context := {}
# Empty utility slots are drop targets, not focusable buttons. Their geometry
# survives the selection action, which clears the desk's buttons until redraw.
var slot_rects: Dictionary[String, Rect2] = {}
var drag_id := ""
var drag_touch := -1
var drag_origin := Vector2.ZERO
var dragging := false
var equip_feedback := ""


func reset() -> void:
	cancel_drag()
	slot_rects.clear()
	page = 1
	practice_mode = "soul"
	soul_page.reset()
	killer = KILLER.new()
	inventory_filter = "all"
	inventory_sort = "recent"
	inventory_scroll = 0
	grid_area = Rect2()
	selected_key = ""
	selected_slot = -1
	return_context.clear()


func set_page(next: int) -> void:
	cancel_drag()
	killer.leave()
	page = clampi(next, 0, STYLE.PAGES.size() - 1)
	return_context.clear()
	if page == 2:
		practice_mode = "soul"
		soul_page.reset()


func drag_source(game, action: String) -> String:
	if not action.begins_with("exp_select:item:") or game.phase != game.Phase.SHOP \
			or not game._can_study() or game.run.pending_perk_pick:
		return ""
	var id := action.trim_prefix("exp_select:item:")
	if not game.run.is_utility_gu(id) or int(game.run.items.get(id, 0)) < 1 or not slot_rects.has(game.run.weapon_role(id)):
		return ""
	return id


func begin_drag(id: String, point: Vector2, touch: int) -> void:
	if selected_key != "item:" + id:
		return
	drag_id = id
	drag_touch = touch
	drag_origin = point
	dragging = false


func move_drag(point: Vector2) -> void:
	if not dragging and drag_id != "":
		dragging = point.distance_to(drag_origin) >= (12.0 if drag_touch >= 0 else 7.0)


func cancel_drag() -> void:
	drag_id = ""
	drag_touch = -1
	dragging = false
	equip_feedback = ""


func _slot_at(point: Vector2) -> String:
	for role in slot_rects:
		if slot_rects[role].has_point(point):
			return role
	return ""


func release_drag(ui, game, point: Vector2) -> void:
	# A fast flick can arrive without any intermediate motion or draw.
	move_drag(point)
	var id := drag_id
	var moved := dragging
	cancel_drag()
	if not moved or page != 1 or selected_key != "item:" + id or not game._can_study() \
			or game.phase != game.Phase.SHOP or game.run.pending_perk_pick:
		return
	var run = game.run
	var role: String = run.weapon_role(id)
	var target := _slot_at(point)
	if target == "":
		return
	if target != role:
		equip_feedback = "这只蛊只能装入%s槽" % ROLE_NAMES[role]
		return
	if not _can_equip(run, id):
		equip_feedback = "%s槽已占用" % ROLE_NAMES[role] if run.find_role_slot(role) >= 0 else "当前无法装配"
		return
	ui._act("exp_equip:" + id)


func step_selection(run: Object, kc: int) -> void:
	if page == 2 and practice_mode == "soul":
		soul_page.step_selection(run, kc)
		return
	if page != 1:
		return
	cancel_drag()
	var entries := _visible_entries(run)
	if entries.is_empty():
		return
	var current := entries.find_custom(func(entry): return entry.key == selected_key)
	var next := inventory_scroll * COLUMNS
	if current >= 0:
		var delta := -1 if kc == KEY_LEFT else 1
		if kc in [KEY_UP, KEY_DOWN]:
			delta = -COLUMNS if kc == KEY_UP else COLUMNS
		next = posmod(current + delta, entries.size())
	_select_entry(entries[next])
	_reveal(next)


func _reveal(index: int) -> void:
	var line := index / COLUMNS
	inventory_scroll = clampi(inventory_scroll, maxi(0, line - ROWS + 1), line)


func handle_action(act: String, game, comp) -> String:
	var run = game.run
	if page == 2 and act.begins_with("exp_practice:"):
		practice_mode = act.get_slice(":", 1)
		if practice_mode not in ["soul", "aperture"]:
			practice_mode = "soul"
		soul_page.reset()
		return "ui"
	if page == 1 and act == "exp_jump:soul":
		var row := _selected_attack_row()
		if row < 0 or row < run.attack_slot_cap():
			return "ui"
		return_context = {
			"page": page,
			"practice_mode": practice_mode,
			"inventory_filter": inventory_filter,
			"inventory_sort": inventory_sort,
			"inventory_scroll": inventory_scroll,
			"selected_key": selected_key,
			"selected_slot": selected_slot,
		}
		page = 2
		practice_mode = "soul"
		soul_page.reset()
		return "ui"
	if act == "exp_return":
		if return_context.is_empty():
			return "ui"
		page = 1
		practice_mode = str(return_context.get("practice_mode", "soul"))
		inventory_filter = str(return_context.get("inventory_filter", "all"))
		inventory_sort = str(return_context.get("inventory_sort", "recent"))
		inventory_scroll = int(return_context.get("inventory_scroll", 0))
		selected_key = str(return_context.get("selected_key", ""))
		selected_slot = int(return_context.get("selected_slot", -1))
		return_context.clear()
		_clamp_scroll(run)
		return "ui"
	if page != 1:
		return "none"
	if act.begins_with("exp_filter:"):
		inventory_filter = act.get_slice(":", 1)
		inventory_scroll = 0
		selected_key = ""
		selected_slot = -1
		return "ui"
	if act.begins_with("exp_sort:"):
		inventory_sort = act.get_slice(":", 1)
		inventory_scroll = 0
		var entries := _visible_entries(run)
		var i := entries.find_custom(func(entry): return entry.key == selected_key)
		if i >= 0:
			_reveal(i)
		return "ui"
	if act.begins_with("exp_scroll:"):
		inventory_scroll += int(act.get_slice(":", 1))
		_clamp_scroll(run)
		return "ui"
	if act.begins_with("exp_select:"):
		var key := act.trim_prefix("exp_select:")
		var entries := _visible_entries(run)
		var i := entries.find_custom(func(entry): return entry.key == key)
		if i >= 0:
			_select_entry(entries[i])
			_reveal(i)
		elif key.begins_with("weapon:"):
			var equipped := _entry_by_key(_all_entries(run), key)
			if not equipped.is_empty():
				_select_entry(equipped)
		return "ui"
	if act.begins_with("exp_slot:"):
		selected_slot = -1
		selected_key = "attack_slot:%d" % clampi(int(act.get_slice(":", 1)), 0, 3)
		return "ui"
	if act.begins_with("exp_equip:"):
		if game.phase != game.Phase.SHOP or run.pending_perk_pick:
			comp.notice = "战中只可查阅，前往休整点后才能装配"
			return "view"
		var iid := act.get_slice(":", 1)
		if selected_key == "item:" + iid and run.equip_reserve_gu(iid):
			selected_slot = run.find_role_slot(run.weapon_role(iid))
			selected_key = "weapon:%d" % selected_slot
			_clamp_scroll(run)
			var entries := _visible_entries(run)
			var i := entries.find_custom(func(entry): return entry.key == selected_key)
			if i >= 0:
				_reveal(i)
			comp.notice = "已装入蛊槽 · " + str((run.defs.weapons_by_id.get(iid, {}) as Dictionary).get("name", iid))
			equip_feedback = "已装入%s槽" % ROLE_NAMES[run.weapon_role(iid)]
			return "save"
		comp.notice = "当前没有适配的空槽"
		return "view"
	return "none"


func draw(ui: CanvasItem, paint, th, game, hits: Array, vp: Vector2) -> void:
	var sheet: Rect2 = th.draw_expedition_scroll(ui, vp)
	draw_page(ui, paint, th, game, hits, sheet.grow_individual(0, -80, 0, 0))
	# Tab starts at the first content row. Shift+Tab reaches the close button.
	STYLE.header(ui, paint, th, hits, sheet, game.run, page)
	if page == 1 and dragging:
		_draw_drag(ui, paint, th, game.run, vp)


func draw_page(ui: CanvasItem, paint, th, game, hits: Array, body: Rect2, travel := false) -> void:
	match page:
		0: BOOK.draw(ui, paint, game, hits, body, travel)
		1: _draw_inventory(ui, paint, th, game, game.run, hits, body, travel)
		2: _draw_practice(ui, paint, th, game, game.run, hits, body, travel)
		3: killer.draw(ui, paint, th, game, hits, body)


func _draw_inventory(ui: CanvasItem, paint, th, game, run: Object, hits: Array, body: Rect2, travel: bool) -> void:
	var extra := body.size.x - 1116
	var loadout := Rect2(body.position, Vector2(244 + extra * 0.2, body.size.y))
	var detail := Rect2(body.end.x - 312 - extra * 0.2, body.position.y, 312 + extra * 0.2, body.size.y)
	grid_area = Rect2(loadout.end.x + 28, body.position.y, detail.position.x - loadout.end.x - 56, body.size.y)
	var pool := _all_entries(run)
	var entries := _filtered(pool)
	var filters := FILTERS
	if travel:
		# The contents of this read-only snapshot cannot change while the book is open.
		var categories := {"all": true}
		for item in pool:
			categories[item.category] = true
		filters = FILTERS.filter(func(f): return categories.has(f[0]))
	var editable: bool = game.phase == game.Phase.SHOP and not run.pending_perk_pick
	if drag_id != "" and (not editable or not game._can_study() or selected_key != "item:" + drag_id \
			or int(run.items.get(drag_id, 0)) <= 0):
		cancel_drag()
	inventory_scroll = clampi(inventory_scroll, 0, _max_scroll(entries.size()))
	var entry := _entry_by_key(pool, selected_key)
	if entry.is_empty() and _selected_attack_row() < 0 and not entries.is_empty():
		entry = entries[inventory_scroll * COLUMNS]
		_select_entry(entry)
	for x in [loadout.end.x + 14, detail.position.x - 14]:
		STYLE.column_rule(ui, th, x, body.position.y + 9, body.end.y - 80)
	STYLE.footer(ui, th, body)
	_draw_loadout(ui, paint, th, run, hits, loadout)
	_draw_grid(ui, paint, th, hits, entries, grid_area, editable, travel, filters)
	_draw_detail(ui, paint, th, game, run, hits, detail, entry, travel)
	var status := "战斗暂停 · 只读查阅" if game.phase == game.Phase.WAVE else "当前只可查阅"
	if travel:
		status = "行旅暂歇 · 只读查阅"
	if editable:
		status = equip_feedback if equip_feedback != "" else "备用蛊可拖至左侧空槽"
	if dragging:
		var role: String = run.weapon_role(drag_id)
		var target := _slot_at(ui.pointer)
		if run.find_role_slot(role) >= 0:
			status = "%s槽已占用 · 无法装配" % ROLE_NAMES[role]
		elif not _can_equip(run, drag_id):
			status = "当前没有适配的空槽"
		elif target == role:
			status = "松开装入%s槽" % ROLE_NAMES[role]
		elif target != "":
			status = "这只蛊只能装入%s槽" % ROLE_NAMES[role]
		else:
			status = "请拖至左侧%s槽" % ROLE_NAMES[role]
	STYLE.diamond(ui, Vector2(body.position.x + 7, body.end.y - 29), 5, th.c("border_gold"))
	th.txt(ui, "bold", Vector2(body.position.x + 22, body.end.y - 23), status, 16, th.accent_ink())
	var legend := "已装配    ·    点选锁槽查看开启条件"
	var start := body.end - Vector2(STYLE.measure(th, "body", legend, 15), 23)
	_equipped_mark(ui, start - Vector2(15, 5))
	th.txt(ui, "body", start, legend, 15, th.c("ink_muted"))


func _draw_loadout(ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	slot_rects.clear()
	var attack_slots: Array[int] = run.find_role_slots("attack")
	STYLE.section(ui, th, r, "当前装配", "攻槽 %d / %d" % [attack_slots.size(), run.attack_slot_cap()])
	var step := (r.size.y - 143) / 7.0
	var y := r.position.y + 58.0
	for i in 4:
		var slot: int = attack_slots[i] if i < attack_slots.size() else -1
		var row := Rect2(r.position.x, y, r.size.x, step - 5)
		slot_rects["attack:%d" % i] = row
		_draw_slot(ui, paint, th, run, hits, row, slot, ATTACK_NAMES[i], i)
		y += step
	th.divider(ui, r.position.x, r.end.x, y + 3)
	y += 11
	for role in ["defense", "movement", "control"]:
		var row := Rect2(r.position.x, y, r.size.x, step - 5)
		slot_rects[role] = row
		_draw_slot(ui, paint, th, run, hits, row, run.find_role_slot(role), ROLE_NAMES[role], -1, role)
		y += step


func _draw_slot(ui: CanvasItem, paint, th, run: Object, hits: Array, row: Rect2, slot: int, label: String,
		attack_row := -1, role := "attack") -> void:
	var key := "weapon:%d" % slot if slot >= 0 else "attack_slot:%d" % attack_row
	var enabled := slot >= 0 or attack_row >= 0
	var selected := selected_key == key
	var locked: bool = slot < 0 and attack_row >= run.attack_slot_cap()
	var muted: Color = th.c("ink_muted")
	var ink: Color = th.accent_ink() if slot >= 0 or selected else muted
	var center := Vector2(row.position.x + 33, row.get_center().y)
	var text := center + Vector2(33, 0)
	var hover := row.has_point(ui.pointer)
	var match_role: bool = dragging and role == run.weapon_role(drag_id)
	var target := match_role and _can_equip(run, drag_id)
	if target:
		ink = STYLE.SILK if hover else th.accent_ink()
		STYLE.plaque(ui, th, row, STYLE.INK if hover else Color(ink, 0.15), STYLE.GILT if hover else ink)
		th._stroke_closed(ui, th._chamfer_points(row.grow(-4), 6), Color(ink, 0.72), 1.5)
		STYLE.diamond(ui, Vector2(row.position.x + 4, center.y), 5, STYLE.GILT)
	elif dragging and (hover or match_role):
		ink = th.c("cinnabar")
		STYLE.plaque(ui, th, row, Color(ink, 0.12), ink)
	elif selected or (enabled and hover):
		STYLE.row(ui, th, row, selected, enabled)
	else:
		STYLE.plaque(ui, th, row, Color(th.c("bg_card_alt"), 0.5 if locked else 0.76), Color(th.c("border_gold"), 0.34))
	var badge := Rect2(row.end.x - 56, center.y - 14, 47, 28)
	STYLE.plaque(ui, th, badge, Color(ink, 0.08), Color(ink, 0.32), 5)
	th.txt_center(ui, "bold", badge, label, 16, ink)
	ui.draw_circle(center, 23, Color(th.c("bg_card"), 0.82), true, -1, true)
	ui.draw_circle(center, 23, Color(th.c("border_gold"), 0.72), false, 1, true)
	if slot >= 0:
		var w: Dictionary = run.weapons[slot]
		var wd: Dictionary = run.defs.weapons_by_id.get(str(w.get("id", "")), {})
		paint.draw_file(ui, str(wd.get("icon", "")), center, Vector2.ONE * 44)
		var name := STYLE.fit(th, "bold", str(wd.get("name", w.id)), 17, row.size.x - 128)
		th.txt(ui, "bold", text - Vector2(0, 5), name, 17, th.c("ink_title"))
		th.txt(ui, "body", text + Vector2(0, 18), "%d 转 · %s" %
			[run.get_weapon_gu_rank(w), run.path_name(str(w.get("path", "")))], 15, muted)
	elif target:
		var accent: Color = th.accent_ink()
		ui.draw_arc(center, 20, 0, TAU, 48, accent, 1.6, true)
		for axis in [Vector2.RIGHT, Vector2.UP]:
			ui.draw_line(center - axis * 9, center + axis * 9, accent, 2.2, true)
		th.txt(ui, "bold", text + Vector2(0, 6), "松开装配" if hover else "拖至此处", 17, ink)
	elif locked:
		var tier := _slot_tier(attack_row)
		_draw_lock(ui, center, th.ui_text_color("stamina"), 0.9)
		th.txt(ui, "bold", text - Vector2(0, 5), tier.name, 16, muted)
		th.txt(ui, "body", text + Vector2(0, 17), "魂底 %d 开启" % tier.min, 14, muted)
	else:
		STYLE.diamond(ui, center, 6, th.c("border_warm"))
		STYLE.diamond(ui, center, 3, th.c("bg_card"))
		th.txt(ui, "body", text + Vector2(0, 6), "空位", 16, muted)
	if enabled:
		var id := "exp_select:" + key if slot >= 0 else "exp_slot:%d" % attack_row
		hits.append({"id": id, "rect": row, "enabled": true})


func _slot_tier(attack_row: int) -> Dictionary:
	for i in SOUL.TIERS.size():
		if RUN.attack_slots_for_tier(i) > attack_row:
			return SOUL.TIERS[i]
	return {}


func _draw_lock(ui: CanvasItem, p: Vector2, color: Color, scale: float) -> void:
	ui.draw_arc(p - Vector2(0, 5) * scale, 6 * scale, PI, TAU, 20, color, 2 * scale, true)
	var box := Rect2(p - Vector2(10, 5) * scale, Vector2(20, 16) * scale)
	ui.draw_rect(box, Color(color, 0.13))
	ui.draw_rect(box, color, false, 1.5 * scale)
	STYLE.diamond(ui, p + Vector2(0, 3) * scale, 3.5 * scale, color)


func _draw_grid(ui: CanvasItem, paint, th, hits: Array, entries: Array, r: Rect2, editable: bool,
		travel: bool, filters: Array) -> void:
	STYLE.section(ui, th, r, "随身物品")
	th.txt(ui, "body", r.position + Vector2(148, 30), "%d 件" % entries.size(), 16, th.c("ink_muted"))
	STYLE.tab(ui, th, hits, "exp_sort:recent", Rect2(r.end.x - 174, r.position.y, 100, 44),
		"默认顺序" if travel else "最近取得", inventory_sort == "recent", 15)
	STYLE.tab(ui, th, hits, "exp_sort:name", Rect2(r.end.x - 70, r.position.y, 70, 44),
		"名称", inventory_sort == "name", 15)
	var strip := Rect2(r.position + Vector2(0, 55), Vector2(r.size.x, 44))
	STYLE.plaque(ui, th, strip, Color(th.c("bg_card_alt"), 0.9), Color(th.c("border_gold"), 0.36))
	var fw := r.size.x / filters.size()
	for i in filters.size():
		var x := roundf(strip.position.x + i * fw)
		var fr := Rect2(x, strip.position.y, roundf(strip.position.x + (i + 1) * fw) - x, 44)
		STYLE.tab(ui, th, hits, "exp_filter:" + filters[i][0], fr, filters[i][1], inventory_filter == filters[i][0])
	if entries.is_empty():
		var p := r.get_center()
		th.draw_astrolabe(ui, p - Vector2(0, 55), 140, Color(1, 1, 1, 0.45))
		th.txt_center(ui, "brush", Rect2(p - Vector2(30, 85), Vector2.ONE * 60), "空", 38, th.accent_ink())
		th.txt_center(ui, "body", Rect2(p + Vector2(-130, 22), Vector2(260, 44)), "此分类暂无物品", 18, th.c("ink_muted"))
		STYLE.button(ui, th, hits, "exp_filter:all", Rect2(p + Vector2(-72, 82), Vector2(144, 44)), "查看全部")
		return
	var gap := 7.0
	var extent := Vector2((r.size.x - (COLUMNS - 1) * gap) / COLUMNS, (r.size.y - 190 - (ROWS - 1) * gap) / ROWS)
	var first := inventory_scroll * COLUMNS
	# The read-only travel book has no empty drop targets. Leave the unused
	# part of the page for an ink wash, keeping grid and scroll indices intact.
	if travel:
		var rows := ceili(float(entries.size() - first) / COLUMNS)
		if rows <= ROWS - 2:
			var y := r.position.y + 111 + rows * (extent.y + gap)
			var blank := Rect2(r.position.x, y, r.size.x, r.end.y - 79 - y)
			paint.draw_region(ui, "res://art/mod/growth/vistas.png", Rect2(0, 0, 384, 240),
				blank.get_center(), blank.size, Color(1, 1, 1, 0.62))
	for visible in range(COLUMNS * ROWS):
		var index := first + visible
		if travel and index >= entries.size():
			break
		var offset := Vector2(visible % COLUMNS, visible / COLUMNS) * (extent + Vector2.ONE * gap)
		var cell := Rect2(r.position + Vector2(0, 111) + offset, extent)
		if index >= entries.size():
			var edge: Color = th.c("border_warm")
			STYLE.plaque(ui, th, cell, Color(edge, 0.14), Color(edge, 0.74), 7)
			STYLE.diamond(ui, cell.get_center(), 5, Color(edge, 0.78))
			STYLE.diamond(ui, cell.get_center(), 2.5, th.c("bg_card"))
			continue
		var entry: Dictionary = entries[index]
		_draw_cell(ui, paint, th, entry, cell, editable)
		hits.append({"id": "exp_select:" + entry.key, "rect": cell, "enabled": true})
	var max_scroll := _max_scroll(entries.size())
	if max_scroll > 0:
		STYLE.button(ui, th, hits, "exp_scroll:-1", Rect2(r.position.x, r.end.y - 54, 94, 44), "上一行", inventory_scroll > 0, false, 15)
		STYLE.button(ui, th, hits, "exp_scroll:1", Rect2(r.end.x - 94, r.end.y - 54, 94, 44), "下一行", inventory_scroll < max_scroll, false, 15)
		th.txt_center(ui, "body", Rect2(r.position.x + 100, r.end.y - 54, r.size.x - 200, 44),
			"%d – %d  /  %d" % [first + 1, mini(first + ROWS * COLUMNS, entries.size()), entries.size()], 16, th.c("ink_primary"))
	else:
		var help := "方向键选物    ·    Q / E 切页    ·    右键合卷"
		if travel and ui.touch_controls.is_active():
			help = "点选物品查看详情"
		th.txt_center(ui, "body", Rect2(r.position.x, r.end.y - 54, r.size.x, 44),
			"移出槽位松开取消" if dragging else help, 15, th.c("ink_muted"))


func _equipped_mark(ui: CanvasItem, p: Vector2) -> void:
	STYLE.diamond(ui, p, 10, STYLE.GILT)
	STYLE.diamond(ui, p, 8.5, Color("a63c2c"))
	ui.draw_polyline(PackedVector2Array([p - Vector2(4, 0), p + Vector2(-1, 3), p + Vector2(4, -3)]), STYLE.SILK, 1.7, true)


func _draw_cell(ui: CanvasItem, paint, th, entry: Dictionary, cell: Rect2, editable: bool) -> void:
	var chosen: bool = entry.key == selected_key
	var hot := not dragging and cell.has_point(ui.pointer)
	var ink: Color = th.accent_ink()
	var edge: Color = ink if chosen or hot else th.c("border_gold")
	var paper: Color = th.c("bg_card")
	var base: Color = paper.lerp(ink, 0.12 if chosen else (0.07 if hot else 0.0))
	var band := Rect2(cell.position.x + 2, cell.end.y - 25, cell.size.x - 4, 23)
	STYLE.plaque(ui, th, cell, base, edge, 7)
	if chosen or hot:
		th._stroke_closed(ui, th._chamfer_points(cell.grow(1), 8), edge, 2 if chosen else 1)
		if chosen:
			th._stroke_closed(ui, th._chamfer_points(cell.grow(-3), 5), th.c("border_gold"))
	var center := cell.get_center() - Vector2(0, 12)
	_item_icon(ui, paint, th, entry, center, minf(cell.size.y - 29, 63), entry.count != 1)
	if entry.get("equipped", false):
		_equipped_mark(ui, cell.position + Vector2(10, 10))
	elif editable and entry.kind == "reserve_gu":
		if dragging and chosen:
			ui.draw_rect(cell.grow(-5), Color(paper, 0.6))
		for i in 6:
			ui.draw_circle(cell.position + Vector2(7 + (i % 2) * 5, 8 + (i / 2) * 5), 1.55, ink, true, -1, true)
	if entry.count != 1:
		var qty := "×%d" % entry.count if entry.count < 10000 else "×9999+"
		var width := STYLE.measure(th, "bold", qty, 13) + 8
		var badge := Rect2(cell.end.x - width - 2, band.position.y - 20, width, 19)
		STYLE.plaque(ui, th, badge, Color(STYLE.INK, 0.94), STYLE.GILT, 4)
		th.txt_center(ui, "bold", badge, qty, 13, STYLE.SILK)
	var strip: Color = STYLE.primary_fill(th) if chosen else th.c("bg_card_alt")
	ui.draw_colored_polygon(th._chamfer_points(band, 4), strip)
	var title := STYLE.fit(th, "bold", str(entry.name).get_slice("（", 0), 14, band.size.x - 4)
	th.txt_center(ui, "bold", band, title, 14, th.c("btn_on_accent") if chosen else th.c("ink_primary"))


func _draw_drag(ui: CanvasItem, paint, th, run: Object, vp: Vector2) -> void:
	var role: String = run.weapon_role(drag_id)
	var target := _slot_at(ui.pointer)
	var invalid := target != "" and (target != role or not _can_equip(run, drag_id))
	var rim := Color("d4573f") if invalid else STYLE.GILT
	# Offset the seal from the finger and keep the actual drop point visible.
	var pointer: Vector2 = ui.pointer
	var p := (pointer + Vector2(48, -64)).clamp(Vector2.ONE * 37, vp - Vector2.ONE * 37)
	if target == "":
		ui.draw_line(pointer, p, rim, 2, true)
		ui.draw_circle(pointer, 6, STYLE.INK, true, -1, true)
		STYLE.diamond(ui, pointer, 5, rim)
	ui.draw_circle(p + Vector2(1, 4), 35, Color("07171566"), true, -1, true)
	ui.draw_circle(p, 34, STYLE.INK, true, -1, true)
	ui.draw_circle(p, 34, rim, false, 2, true)
	ui.draw_circle(p, 29, STYLE.SILK, true, -1, true)
	var item: Dictionary = run.defs.items_by_id[drag_id]
	var icon := str(item.get("icon", ""))
	if icon != "" and not paint.draw_file(ui, icon, p, Vector2.ONE * 54):
		th.txt_center(ui, "brush", Rect2(p - Vector2.ONE * 25, Vector2.ONE * 50), str(item.name).left(1), 30, STYLE.INK)
	if invalid:
		var mark := p + Vector2(23, 23)
		ui.draw_circle(mark, 11, rim, true, -1, true)
		ui.draw_line(mark - Vector2(6, 0), mark + Vector2(6, 0), STYLE.SILK, 3, true)


func _item_icon(ui: CanvasItem, paint, th, entry: Dictionary, center: Vector2, size: float, stacked := false) -> void:
	if entry.kind == "material":
		if paint.draw_material(ui, entry.id, center, size):
			return
	elif entry.icon.is_empty() or paint.draw_file(ui, entry.icon, center, Vector2.ONE * size):
		return
	# In reduced-art mode the initial must fit above the 20 px quantity tag.
	if stacked:
		center.y -= 10
		size -= 20
	th.txt_center(ui, "brush", Rect2(center - Vector2.ONE * size * 0.5, Vector2.ONE * size),
		str(entry.name).left(1), roundi(size * 0.62), th.accent_ink())


func _travel_notes(entry: Dictionary, run: Object) -> Array:
	match entry.kind:
		"reserve_gu":
			if entry.id in [run.defs.control_gu.ice.id, run.defs.control_gu.lightning.id]:
				return [entry.desc, "战斗外可用「换蛊」切换控蛊"]
			return [entry.desc, "备用蛊虫 · 仅供查阅"]
		"material":
			match entry.id:
				"mortal": return ["可在炼蛊石室温养蛊虫，治愈轻伤或护持蛊虫。", "石室 · 温养"]
				"spirit": return ["可在炼蛊石室锻体，提高气血上限。", "石室 · 锻体"]
				"rare": return ["可在炼蛊石室淬锋，提高杀伐威能。", "石室 · 淬锋"]
		"resource":
			return ["击杀后走近拾取，也可从矿脉和行囊中搜得。可在坊市购买物品，或用于喂养蛊虫。", "坊市交易 · 蛊虫喂养"]
		"stone":
			return ["行旅中拾得的顽石，随行囊一同保存。", "行旅收藏"]
	return []


func _draw_detail(ui: CanvasItem, paint, th, game, run: Object, hits: Array, r: Rect2, entry: Dictionary,
		travel: bool) -> void:
	var hero := Rect2(r.position, Vector2(r.size.x, 170))
	var center := hero.get_center()
	var attack_row := _selected_attack_row()
	if entry.is_empty() and attack_row < 0:
		STYLE.section(ui, th, r, "物品详情")
		th.txt_center(ui, "body", Rect2(r.position + Vector2(0, 240), Vector2(r.size.x, 44)),
			"点选物品或左侧装配槽", 16, th.c("ink_muted"))
		return
	var scene := "stone_forest" if attack_row >= 0 else str(run.arena.get("id", "qingmao"))
	STYLE.showcase(ui, paint, th, hero, scene, STYLE.INK, 72)
	if entry.is_empty():
		_draw_attack_detail(ui, th, run, hits, r, center, attack_row)
		return
	_item_icon(ui, paint, th, entry, center, 108)
	var name := str(entry.name)
	var size := 27 if STYLE.measure(th, "brush", name, 27) <= r.size.x else 21
	var heading := Rect2(r.position + Vector2(0, 184), Vector2(r.size.x, 34))
	if STYLE.measure(th, "brush", name, size) <= r.size.x:
		th.txt_center(ui, "brush", heading, name, size, th.c("ink_title"))
	else:
		var first := STYLE.fit(th, "brush", name, size, r.size.x).trim_suffix("…")
		heading.position.y -= 12
		th.txt_center(ui, "brush", heading, first, size, th.c("ink_title"))
		heading.position.y += 24
		th.txt_center(ui, "brush", heading, STYLE.fit(th, "brush", name.substr(first.length()), size, r.size.x), size, th.c("ink_title"))
	var category := "其他"
	for filter in FILTERS:
		if filter[0] == entry.category:
			category = filter[1]
	var meta := "%s  ·  持有 %d" % [category, entry.count]
	if entry.kind == "weapon":
		var weapon: Dictionary = run.weapons[entry.slot]
		meta = "%d 转  ·  %s  ·  已装%s槽" % [run.get_weapon_gu_rank(weapon), run.path_name(weapon.path), ROLE_NAMES[run.weapon_role(entry.id)]]
	elif entry.kind == "reserve_gu":
		meta = "备用%s蛊  ·  持有 %d" % [ROLE_NAMES[run.weapon_role(entry.id)], entry.count]
	th.txt_center(ui, "bold", Rect2(r.position + Vector2(0, 231), Vector2(r.size.x, 24)), meta, 16, th.accent_ink())
	th.divider(ui, r.position.x, r.end.x, r.position.y + 265)
	var notes := _travel_notes(entry, run) if travel else []
	var desc := str(entry.get("desc", "") if notes.is_empty() else notes[0])
	th.draw_wrapped(ui, "body", r.position + Vector2(0, 298), r.size.x,
		desc if desc != "" else "暂无物品说明。", 16, th.c("ink_primary"), 25, 5)
	if entry.kind == "weapon":
		_draw_equipped(ui, th, game, run, r, entry)
	elif entry.kind == "reserve_gu" and not travel:
		var role: String = run.weapon_role(entry.id)
		var can: bool = game.phase == game.Phase.SHOP and not run.pending_perk_pick and _can_equip(run, entry.id)
		var label := "装入%s槽" % ROLE_NAMES[role]
		if game.phase != game.Phase.SHOP:
			label = "休整时可装配"
		elif run.pending_perk_pick:
			label = "请先选择破境天赋"
		elif not can:
			label = "%s槽已占用" % ROLE_NAMES[role] if run.find_role_slot(role) >= 0 else "没有适配的空槽"
		STYLE.button(ui, th, hits, "exp_equip:" + entry.id, Rect2(r.position.x, r.end.y - 131, r.size.x, 48), label, can, true)
	elif not notes.is_empty() or entry.kind in ["material", "embryo", "stone", "resource"]:
		var usage := Rect2(r.position.x, r.end.y - 135, r.size.x, 48)
		STYLE.plaque(ui, th, usage, Color(th.c("bg_card_alt"), 0.78), Color(th.c("border_gold"), 0.55))
		var hint := "用途  ·  %s" % _use_hint(entry) if notes.is_empty() else str(notes[1])
		th.txt_center(ui, "bold", usage, hint, 16, th.accent_ink())


func _draw_equipped(ui: CanvasItem, th, game, run: Object, r: Rect2, entry: Dictionary) -> void:
	var temp: Dictionary = game.sim.trait_temp_stats if game.phase == game.Phase.WAVE and game.sim != null else {}
	var ws: Dictionary = run.effective_weapon_stats(entry.slot, run.compute_stats(temp))
	var fields := [["间隔", "%.2f 秒" % ws.cooldown], ["耗元", "%.2f" % run.weapon_essence_cost(entry.slot, ws)]]
	if run.weapon_role(entry.id) == "attack":
		fields.push_front(["单击", "%.2f" % ws.damage])
		fields.append(["射程", "%.0f" % ws.range])
	var y := r.end.y - 193
	var box := Rect2(r.position.x, y, r.size.x, 114)
	STYLE.plaque(ui, th, box, Color(th.c("bg_card"), 0.72), Color(th.c("border_gold"), 0.6))
	th.txt_center(ui, "bold", Rect2(box.position, Vector2(r.size.x, 37)), "当前实效", 18, th.c("ink_title"))
	th.divider(ui, r.position.x + 12, r.end.x - 12, y + 38)
	var width := (r.size.x - 48) / 2
	ui.draw_line(Vector2(r.get_center().x, y + 50), Vector2(r.get_center().x, y + 102), th.c("border_warm"))
	for i in fields.size():
		var p := Vector2(r.position.x + 12 + (i % 2) * (width + 24), y + 66 + (i / 2) * 31)
		if fields.size() == 2:
			p.y += 15
		th.txt(ui, "body", p, fields[i][0], 16, th.c("ink_muted"))
		th.txt_right(ui, "bold", p + Vector2(width, 0), fields[i][1], 17, th.accent_ink())


func _draw_attack_detail(ui: CanvasItem, th, run: Object, hits: Array, r: Rect2, center: Vector2, attack_row: int) -> void:
	var locked: bool = attack_row >= run.attack_slot_cap()
	var ink: Color = th.ui_text_color("soul") if locked else th.accent_ink()
	var symbol := Color("624683") if locked else STYLE.INK
	if locked:
		_draw_lock(ui, center, symbol, 3.0)
	else:
		th.txt_center(ui, "brush", Rect2(center - Vector2.ONE * 40, Vector2.ONE * 80), "空", 42, symbol)
	th.txt_center(ui, "brush", Rect2(r.position + Vector2(0, 180), Vector2(r.size.x, 34)),
		"%s  ·  %s" % [ATTACK_NAMES[attack_row], "尚未开启" if locked else "空位"], 26, th.c("ink_title"))
	if not locked:
		th.txt_center(ui, "body", Rect2(r.position + Vector2(0, 234), Vector2(r.size.x, 32)), "可容纳一只攻击蛊", 17, th.accent_ink())
		return
	var tier := _slot_tier(attack_row)
	th.txt_center(ui, "bold", Rect2(r.position + Vector2(0, 227), Vector2(r.size.x, 24)),
		"晋入%s后开启" % tier.name, 17, ink)
	th.divider(ui, r.position.x, r.end.x, r.position.y + 265)
	th.txt(ui, "body", r.position + Vector2(0, 313), "魂底", 18, th.c("ink_primary"))
	th.txt_right(ui, "bold", Vector2(r.end.x, r.position.y + 313), "%.0f / %d" % [run.soul.value, tier.min], 20, ink)
	STYLE.meter(ui, th, Rect2(r.position + Vector2(4, 330), Vector2(r.size.x - 8, 8)), run.soul.value / tier.min, ink)
	th.txt(ui, "body", r.position + Vector2(0, 375), "还差 %d 魂底" % ceili(tier.min - run.soul.value), 17, th.c("ink_primary"))
	STYLE.button(ui, th, hits, "exp_jump:soul", Rect2(r.position.x, r.end.y - 131, r.size.x, 48),
		"查看魂魄 · 预览开槽", true, true, 18)


func _selected_attack_row() -> int:
	if not selected_key.begins_with("attack_slot:"):
		return -1
	return clampi(int(selected_key.get_slice(":", 1)), 0, 3)


func _draw_practice(ui: CanvasItem, paint, th, game, run: Object, hits: Array, body: Rect2, travel: bool) -> void:
	var left_w := minf(280.0, body.size.x * 0.245)
	var right_w := clampf(body.size.x * 0.31, 294.0, 336.0)
	var gap := 24.0
	var left := Rect2(body.position, Vector2(left_w, body.size.y))
	var right := Rect2(body.end.x - right_w, body.position.y, right_w, body.size.y)
	var mid := Rect2(left.end.x + gap, body.position.y, right.position.x - left.end.x - gap * 2, body.size.y)
	var tab_w := (left_w - 8) * 0.5
	STYLE.footer(ui, th, body)
	STYLE.plaque(ui, th, Rect2(left.position, Vector2(left_w, 44)), Color(th.c("bg_card_alt"), 0.9), Color(th.c("border_gold"), 0.4))
	STYLE.tab(ui, th, hits, "exp_practice:soul", Rect2(left.position, Vector2(tab_w, 44)),
		"魂魄", practice_mode == "soul", 19)
	STYLE.tab(ui, th, hits, "exp_practice:aperture", Rect2(left.end.x - tab_w, left.position.y, tab_w, 44),
		"空窍", practice_mode == "aperture", 19)
	if practice_mode == "soul":
		soul_page.draw(ui, paint, th, game, hits, left, mid, right, travel)
	else:
		STYLE.column_rule(ui, th, left.end.x + gap / 2, left.position.y + 9, left.end.y - 80)
		_draw_aperture_focus(ui, paint, th, run, left)
		_draw_aperture_actions(ui, paint, th, game, run, mid.merge(right), hits, travel)


func _draw_aperture_focus(ui: CanvasItem, paint, th, run: Object, left: Rect2) -> void:
	var cult: Dictionary = run.cult
	var ink: Color = th.ui_text_color("essence")
	STYLE.practice_state(ui, paint, th, left, "res://art/mod/ui/ui_aperture_sea.png", false,
		run.essence_stage_label().get_slice("（", 0), "真元 %.0f / %.0f" % [cult.zhenyuan, cult.zuida_zhenyuan],
		CULT.combat_essence_ratio(cult), ink)
	var y := left.end.y - 250
	var x := left.position.x
	var values := [["普元", CULT.get_normal_essence(cult)], ["精元", CULT.get_purified_essence(cult)],
		["折合真元", CULT.get_equivalent_essence(cult)]]
	for i in values.size():
		var line := y + 89 + 36 * i
		th.txt(ui, "body", Vector2(x, line), values[i][0], 17, th.c("ink_primary"))
		th.txt_right(ui, "bold", Vector2(left.end.x, line), "%.1f" % values[i][1], 18, ink)
	th.txt(ui, "bold", Vector2(x, left.end.y - 36), "魂境  ·  " + str(SOUL.get_tier(run.soul.value).name), 17, th.ui_text_color("soul"))
	th.txt(ui, "body", Vector2(x, left.end.y - 10), "元海威能  ×%.2f" % CULT.combat_essence_power(cult), 16, th.c("ink_primary"))


func _draw_aperture_actions(ui: CanvasItem, paint, th, game, run: Object, r: Rect2, hits: Array, travel: bool) -> void:
	var cult: Dictionary = run.cult
	var editable: bool = game.phase == game.Phase.SHOP and not run.pending_perk_pick
	var rank := int(cult.zhuanshu)
	var can_push: bool = run.can_push_cultivation()
	var ready := CULT.can_breakthrough(cult)
	var can_invest := CULT.can_invest_breakthrough(cult)
	STYLE.section(ui, th, r, "空窍修炼", PRACTICE.next_step(run))
	var step := (r.size.y - 126) / 4.0
	var row := Rect2(r.position + Vector2(0, 60), Vector2(r.size.x, step - 10))
	var preview := cult.duplicate(true)
	CULT.add_xiulian(preview, float(cult.xiulian_target) * run.CULTIVATION_GAIN)
	var push_text := "修为  %.1f / %.0f" % [cult.xiulian_current, cult.xiulian_target]
	var hint := "静修后  %s %.1f / %.0f" % [CULT.JIEDUAN_NAMES[preview.jieduan], preview.xiulian_current, preview.xiulian_target]
	if CULT.is_peak_complete(cult):
		hint = "本转修为已圆满"
	elif cult.get("shop_cultivation_push_wave", false):
		hint = "已静修" if travel else "本波已静修，下波可再次施行"
	elif run.gold < run.CULTIVATION_COST:
		hint = "还差 %d 元石" % (run.CULTIVATION_COST - run.gold)
	_practice_action(ui, paint, th, hits, row, "apt_push", "静修", push_text, hint,
		"静修 · %d 元石" % run.CULTIVATION_COST, editable and can_push, float(cult.xiulian_current) / maxf(1, cult.xiulian_target))
	row.position.y += step
	if rank < 5:
		var need := CULT.get_breakthrough_required(rank)
		var invested := float(cult.get("breakthrough_invested", 0.0))
		var investment := "蓄元  %.1f / %.0f" % [invested, need]
		var cost := "巅峰圆满后可灌注"
		if ready:
			cost = "蓄元已满"
		elif can_invest:
			var after := cult.duplicate(true)
			var quote := CULT.invest_breakthrough_essence(after, PRACTICE.INVEST_AMOUNT, int(run.compute_stats().luck))
			investment = "蓄元  %.1f → %.1f / %.0f" % [invested, quote.invested, need]
			cost = "耗普元 %.1f、精元 %.1f  ·  余真元 %.1f" % [quote.normal_used, quote.purified_used, after.zhenyuan]
		elif CULT.is_peak_complete(cult):
			cost = "元海已空，先温养补元"
		_practice_action(ui, paint, th, hits, row, "apt_invest", "灌注真元", investment, cost, "确认灌注", editable and can_invest, invested / need)
		row.position.y += step
		var next := CULT.ZHUAN_NAMES[rank + 1]
		var gate := "破境后真元回满，择一天赋" if ready else "巅峰圆满并蓄满真元后开放"
		_practice_action(ui, paint, th, hits, row, "apt_break", "破境", "晋入%s初阶" % next, gate, "确认破境", editable and ready)
	else:
		var perks_area := Rect2(row.position, Vector2(row.size.x, step * 2 - 10))
		STYLE.plaque(ui, th, perks_area, Color(th.c("bg_card_alt"), 0.7), th.c("border_gold"))
		var at := Vector2(perks_area.position.x + 110, perks_area.get_center().y)
		paint.draw_file(ui, "res://art/mod/ui/ui_tab_aperture.png", at - Vector2(58, 0), Vector2.ONE * 80)
		th.txt(ui, "brush", at - Vector2(0, 36), "破境天赋", 26, th.c("ink_title"))
		var perks: Array[String] = []
		for id in cult.get("perks", []):
			if id in CULT.BREAKTHROUGH_PERKS:
				perks.append(CULT.BREAKTHROUGH_PERKS[id].title)
		th.draw_wrapped(ui, "bold", at + Vector2(0, 4), r.size.x - 130, "  ·  ".join(perks) if not perks.is_empty() else "暂无天赋", 18, th.accent_ink(), 25, 2)
		th.txt(ui, "body", at + Vector2(0, 68), "已至凡人最高转数", 16, th.c("ink_muted"))
	var missing := float(cult.zuida_zhenyuan) - float(cult.zhenyuan)
	var restore := "真元  %.1f → %.1f" % [cult.zhenyuan, minf(cult.zuida_zhenyuan, cult.zhenyuan + run.ESSENCE_RESTORE_GAIN)]
	var reason := "回补 %.1f 真元" % minf(missing, run.ESSENCE_RESTORE_GAIN)
	if missing <= 0.1:
		reason = "元海已满"
	elif run.gold < run.ESSENCE_RESTORE_COST:
		reason = "还差 %d 元石" % (run.ESSENCE_RESTORE_COST - run.gold)
	row.position.y = r.position.y + 60 + step * 3
	_practice_action(ui, paint, th, hits, row, "apt_ess", "温养元海", restore, reason,
		"温养 · %d 元石" % run.ESSENCE_RESTORE_COST, editable and missing > 0.1 and run.gold >= run.ESSENCE_RESTORE_COST,
		CULT.combat_essence_ratio(cult))
	var note := "确认后消耗所示资源  ·  静修每波一次" if editable else "当前只可查阅，休整时可修炼"
	th.txt(ui, "body", Vector2(r.position.x, r.end.y - 23),
		"行旅卷中仅供查阅，不消耗元石或真元" if travel else note, 16, th.c("ink_primary"))
	if not return_context.is_empty():
		STYLE.button(ui, th, hits, "exp_return", Rect2(r.end.x - 156, r.end.y - 54, 156, 44), "回背包锁槽")


func _practice_action(ui: CanvasItem, paint, th, hits: Array, r: Rect2, id: String, title: String,
		change: String, detail: String, label: String, enabled: bool, progress := -1.0) -> void:
	const ICONS := {"apt_push": "scatter_stop", "apt_invest": "suppress_essence", "apt_break": "heaven_borrow", "apt_ess": "ice_heart"}
	var x := r.position.x
	var y := r.get_center().y
	var action := Rect2(r.end.x - 202, y - 25, 186, 50)
	var ink: Color = th.accent_ink() if enabled else th.c("ink_muted")
	var active := enabled and action.has_point(ui.pointer)
	STYLE.plaque(ui, th, r, Color(ink, 0.095 if active else 0.035), Color(ink, 0.59 if enabled else 0.24))
	STYLE.action_icon(ui, paint, th, Vector2(x + 48, y), ICONS[id], enabled)
	th.txt_center(ui, "bold", Rect2(x + 84, y - 20, 106, 40), title, 20, th.c("ink_title"))
	STYLE.column_rule(ui, th, x + 202, y - 27, y + 27)
	var col := x + 222
	var width := action.position.x - col - 15
	var offset := 9 if progress >= 0 else 0
	th.txt(ui, "bold", Vector2(col, y - 8 - offset), change, 18, th.c("ink_primary"))
	var size := 16 if STYLE.measure(th, "body", detail, 16) <= width else 14
	th.txt(ui, "body", Vector2(col, y + 20 - offset), detail, size, ink)
	if progress >= 0:
		var tone: Color = th.accent_ink() if id == "apt_push" else th.ui_text_color("essence")
		STYLE.meter(ui, th, Rect2(col, y + 29, width - 14, 6), progress, tone)
	STYLE.button(ui, th, hits, id, action, label, enabled, id != "apt_ess")


func _all_entries(run: Object) -> Array:
	var out: Array = []
	for slot in run.weapons.size():
		var w: Dictionary = run.weapons[slot]
		var wd: Dictionary = run.defs.weapons_by_id.get(str(w.get("id", "")), {})
		out.append({"key": "weapon:%d" % slot, "id": str(w.get("id", "")), "slot": slot, "kind": "weapon",
			"category": "gu", "name": str(wd.get("name", w.get("id", ""))),
			"desc": str(wd.get("description", "")), "icon": str(wd.get("icon", "")), "count": 1, "equipped": true})
	for iid in run.item_order:
		var id := str(iid)
		var count := int(run.items.get(id, 0))
		if count <= 0:
			continue
		var it: Dictionary = run.defs.items_by_id.get(id, {})
		var utility: bool = run.is_utility_gu(id)
		out.append({"key": "item:%s" % id, "id": id, "kind": "reserve_gu" if utility else "item",
			"category": "gu" if utility else _item_category(id, it), "name": str(it.get("name", id)),
			"desc": str(it.get("description", "")), "icon": str(it.get("icon", "")), "count": count})
	var mats: Dictionary = run.refinement.get("materials", {})
	for id in mats.keys():
		var count := int(mats[id])
		if count > 0:
			out.append({"key": "material:%s" % str(id), "id": str(id), "kind": "material", "category": "material",
				"name": str(MATERIAL_LABELS.get(str(id), id)), "desc": "炼蛊与升炼的辅材。", "icon": "", "count": count})
	var dao_count := REFINE.total_dao_materials(run.refinement)
	if dao_count > 0:
		out.append({"key": "material:dao", "id": "dao", "kind": "material", "category": "material",
			"name": "道痕精材", "desc": "定向刻痕与炼蛊合炼所需。", "icon": "", "count": dao_count})
	var embryos: Array = run.refinement.get("embryos", [])
	for emb in embryos:
		out.append({"key": "embryo:%s" % str(emb.get("id", "")), "id": str(emb.get("id", "")), "kind": "embryo",
			"category": "oddity", "name": str(emb.get("name", "封存蛊胚")), "desc": "完成 %d 个槽位后可续炼。" % int(emb.get("completed_slots", 0)),
			"icon": "res://art/mod/ui/refinement/icon_embryo.png", "count": 1})
	for i in run.rough_stones.size():
		var stone: Dictionary = run.rough_stones[i]
		var grade: Dictionary = run.rough_grade(str(stone.get("grade", "mixed")))
		out.append({"key": "stone:%d" % i, "id": "stone:%d" % i, "kind": "stone", "category": "other",
			"name": str(grade.get("name", "顽石")), "desc": "品相 %s · 可在旧坊解石。" % str(grade.get("id", "mixed")),
			"icon": str(grade.get("icon", "")), "count": 1})
	out.append({"key": "gold", "id": "gold", "kind": "resource", "category": "resource", "name": "元石",
		"desc": "蕴含真元，可用于修炼与温养元海。", "icon": STYLE.STONE, "count": int(run.gold)})
	return out


func _visible_entries(run: Object) -> Array:
	return _filtered(_all_entries(run))


func _filtered(pool: Array) -> Array:
	var out: Array = []
	for entry in pool:
		if inventory_filter == "all" or str(entry.get("category", "")) == inventory_filter:
			out.append(entry)
	if inventory_sort == "name":
		out.sort_custom(func(a, b): return str(a.get("name", "")) < str(b.get("name", "")))
	elif inventory_sort == "type":
		out.sort_custom(func(a, b): return str(a.get("category", "")) < str(b.get("category", "")))
	return out


func _entry_by_key(pool: Array, key: String) -> Dictionary:
	for entry in pool:
		if str(entry.get("key", "")) == key:
			return entry
	return {}


func _select_entry(entry: Dictionary) -> void:
	selected_key = str(entry.get("key", ""))
	selected_slot = int(entry.get("slot", -1))


func _clamp_scroll(run: Object) -> void:
	inventory_scroll = clampi(inventory_scroll, 0, _max_scroll(_visible_entries(run).size()))


func _max_scroll(count: int) -> int:
	return maxi(0, ceili(float(count) / COLUMNS) - ROWS)


func _can_equip(run: Object, id: String) -> bool:
	return run.is_utility_gu(id) and int(run.items.get(id, 0)) > 0 \
		and run.weapons.size() < run.max_weapon_slots() \
		and run.find_role_slots(run.weapon_role(id)).size() < run.role_slot_cap(run.weapon_role(id))


func _item_category(id: String, item: Dictionary) -> String:
	if bool(item.get("quest", false)) or id.contains("basket") or id.contains("key"):
		return "quest"
	if bool(item.get("consumable", false)) or id.contains("medicine") or id.contains("pill"):
		return "supply"
	if id.contains("embryo") or id.contains("relic"):
		return "oddity"
	if id.contains("wine") or id.contains("liquor") or id.contains("material") or id.contains("stone"):
		return "material"
	return "material" if not item.get("stats", {}).is_empty() else "other"


func _use_hint(entry: Dictionary) -> String:
	match str(entry.get("kind", "")):
		"material": return "炼蛊辅材"
		"embryo": return "封存传承 · 续炼"
		"stone": return "顽石坊 · 解石或售出"
		"resource": return "本局通用资源"
		_: return ""
