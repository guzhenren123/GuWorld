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


func reset() -> void:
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
	killer.leave()
	page = clampi(next, 0, STYLE.PAGES.size() - 1)
	return_context.clear()
	if page == 2:
		practice_mode = "soul"
		soul_page.reset()


func step_selection(run: Object, kc: int) -> void:
	if page == 2 and practice_mode == "soul":
		soul_page.step_selection(run, kc)
		return
	if page != 1:
		return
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
			var equipped := _entry_by_key(run, key)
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
			return "save"
		comp.notice = "当前没有适配的空槽"
		return "view"
	return "none"


func draw(ui: CanvasItem, paint, th, game, hits: Array, vp: Vector2) -> void:
	var sheet: Rect2 = th.draw_expedition_scroll(ui, vp)
	var body := sheet.grow_individual(0, -80, 0, 0)
	match page:
		0: BOOK.draw(ui, paint, game, body)
		1: _draw_inventory(ui, paint, th, game, game.run, hits, body)
		2: _draw_practice(ui, paint, th, game, game.run, hits, body)
		3: killer.draw(ui, paint, th, game, hits, body)
	# Tab starts at the first content row. Shift+Tab reaches the close button.
	STYLE.header(ui, paint, th, hits, sheet, game.run, page)


func _draw_inventory(ui: CanvasItem, paint, th, game, run: Object, hits: Array, body: Rect2) -> void:
	var loadout := Rect2(body.position, Vector2(242, body.size.y))
	var detail := Rect2(body.end.x - 312, body.position.y, 312, body.size.y)
	grid_area = Rect2(loadout.end.x + 40, body.position.y, detail.position.x - loadout.end.x - 80, body.size.y)
	var entries := _visible_entries(run)
	inventory_scroll = clampi(inventory_scroll, 0, _max_scroll(entries.size()))
	var entry := _entry_by_key(run, selected_key)
	if entry.is_empty() and _selected_attack_row() < 0 and not entries.is_empty():
		entry = entries[inventory_scroll * COLUMNS]
		_select_entry(entry)
	for x in [loadout.end.x + 20, detail.position.x - 20]:
		STYLE.column_rule(ui, th, x, body.position.y + 9, body.end.y - 80)
	th.divider(ui, body.position.x, body.end.x, body.end.y - 64)
	_draw_loadout(ui, paint, th, run, hits, loadout)
	_draw_grid(ui, paint, th, hits, entries, grid_area)
	_draw_detail(ui, paint, th, game, run, hits, detail, entry)
	var status := "战斗暂停 · 只读查阅" if game.phase == game.Phase.WAVE else "当前只可查阅"
	if game.phase == game.Phase.SHOP:
		status = "波间休整 · 可装配备用蛊"
	th.txt(ui, "bold", Vector2(body.position.x, body.end.y - 23), status, 16, th.accent_ink())
	th.txt_right(ui, "body", body.end - Vector2(0, 23), "任务属性  ·  本房无额外任务", 15, th.c("ink_muted"))


func _draw_loadout(ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	th.txt(ui, "brush", r.position + Vector2(0, 32), "当前装配", 26, th.c("ink_title"))
	var attack_slots: Array[int] = run.find_role_slots("attack")
	th.txt_right(ui, "body", Vector2(r.end.x, r.position.y + 30),
		"攻槽 %d / %d" % [attack_slots.size(), run.attack_slot_cap()], 16, th.c("ink_muted"))
	th.divider(ui, r.position.x, r.end.x, r.position.y + 49, false)
	var y := r.position.y + 58.0
	for i in 4:
		var slot: int = attack_slots[i] if i < attack_slots.size() else -1
		_draw_slot(ui, paint, th, run, hits, Rect2(r.position.x, y, r.size.x, 60), slot, ATTACK_NAMES[i], i)
		y += 66
	th.divider(ui, r.position.x, r.end.x, y + 1)
	y += 14
	for role in ["defense", "movement", "control"]:
		_draw_slot(ui, paint, th, run, hits, Rect2(r.position.x, y, r.size.x, 60), run.find_role_slot(role), ROLE_NAMES[role])
		y += 66


func _draw_slot(ui: CanvasItem, paint, th, run: Object, hits: Array, row: Rect2, slot: int, label: String, attack_row := -1) -> void:
	var key := "weapon:%d" % slot if slot >= 0 else "attack_slot:%d" % attack_row
	var enabled := slot >= 0 or attack_row >= 0
	var selected := selected_key == key
	STYLE.row(ui, th, row, selected, enabled)
	var center := row.position + Vector2(78, 30)
	th.txt(ui, "bold", row.position + Vector2(14, 36), label, 17, th.accent_ink() if selected else th.c("ink_primary"))
	if slot >= 0:
		var w: Dictionary = run.weapons[slot]
		var wd: Dictionary = run.defs.weapons_by_id.get(str(w.get("id", "")), {})
		paint.draw_file(ui, str(wd.get("icon", "")), center, Vector2.ONE * 42)
		var name := STYLE.fit(th, "bold", str(wd.get("name", w.id)), 17, row.size.x - 108)
		th.txt(ui, "bold", row.position + Vector2(106, 26), name, 17, th.c("ink_title"))
		th.txt(ui, "body", row.position + Vector2(106, 48), "%d 转 · %s" %
			[run.get_weapon_gu_rank(w), run.path_name(str(w.get("path", "")))], 14, th.c("ink_muted"))
	elif attack_row >= run.attack_slot_cap():
		var tier := _slot_tier(attack_row)
		_draw_lock(ui, center, th.c("border_gold"), 1.0)
		th.txt(ui, "body", row.position + Vector2(106, 36), "%s · %d" % [tier.name, tier.min], 15, th.c("ink_muted"))
	else:
		ui.draw_circle(center, 15, th.c("border_warm"), false, 1, true)
		STYLE.diamond(ui, center, 3, th.c("border_warm"))
		th.txt(ui, "body", row.position + Vector2(106, 36), "空位", 16, th.c("ink_muted"))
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


func _draw_grid(ui: CanvasItem, paint, th, hits: Array, entries: Array, r: Rect2) -> void:
	th.txt(ui, "brush", r.position + Vector2(0, 32), "随身物品", 26, th.c("ink_title"))
	th.txt(ui, "body", r.position + Vector2(116, 30), "%d 件" % entries.size(), 16, th.c("ink_muted"))
	STYLE.tab(ui, th, hits, "exp_sort:recent", Rect2(r.end.x - 174, r.position.y, 100, 44),
		"最近取得", inventory_sort == "recent", 15)
	STYLE.tab(ui, th, hits, "exp_sort:name", Rect2(r.end.x - 70, r.position.y, 70, 44),
		"名称", inventory_sort == "name", 15)
	th.divider(ui, r.position.x, r.end.x, r.position.y + 49, false)
	var fw := r.size.x / FILTERS.size()
	for i in FILTERS.size():
		var fr := Rect2(r.position + Vector2(i * fw, 55), Vector2(fw, 44))
		STYLE.tab(ui, th, hits, "exp_filter:" + FILTERS[i][0], fr, FILTERS[i][1], inventory_filter == FILTERS[i][0])
	if entries.is_empty():
		th.txt_center(ui, "body", Rect2(r.position + Vector2(0, 240), Vector2(r.size.x, 44)), "此分类暂无物品", 18, th.c("ink_muted"))
		STYLE.button(ui, th, hits, "exp_filter:all", Rect2(r.get_center().x - 72, r.position.y + 300, 144, 44), "查看全部")
		return
	var gap := 8.0
	var extent := Vector2((r.size.x - (COLUMNS - 1) * gap) / COLUMNS, 76)
	var first := inventory_scroll * COLUMNS
	for visible in range(COLUMNS * ROWS):
		var index := first + visible
		var offset := Vector2(visible % COLUMNS, visible / COLUMNS) * (extent + Vector2.ONE * gap)
		var cell := Rect2(r.position + Vector2(0, 114) + offset, extent)
		if index >= entries.size():
			th._stroke_closed(ui, th._chamfer_points(cell, 7), Color(th.c("border_warm"), 0.42))
			STYLE.diamond(ui, cell.get_center(), 2.5, Color(th.c("border_warm"), 0.5))
			continue
		var entry: Dictionary = entries[index]
		var chosen: bool = entry.key == selected_key
		var hot := cell.has_point(ui.pointer)
		var shape: PackedVector2Array = th._chamfer_points(cell, 7)
		var fill: Color = th.c("bg_card").lerp(th.c("accent"), 0.16 if chosen else (0.09 if hot else 0.02))
		ui.draw_colored_polygon(shape, fill)
		th._stroke_closed(ui, shape, th.accent_ink() if chosen or hot else th.c("border_gold"), 2 if chosen else 1)
		if entry.get("equipped", false):
			STYLE.diamond(ui, cell.position + Vector2(10, 10), 4, th.accent_ink())
		_item_icon(ui, paint, th, entry, cell.get_center() - Vector2(0, 11), 42)
		if entry.count != 1:
			var qty := "×%d" % entry.count if entry.count < 10000 else "×9999+"
			var badge := Rect2(cell.end - Vector2(STYLE.measure(th, "bold", qty, 13) + 7, 47),
				Vector2(STYLE.measure(th, "bold", qty, 13) + 5, 18))
			ui.draw_rect(badge, fill)
			th.txt_center(ui, "bold", badge, qty, 13, th.accent_ink())
		var title := STYLE.fit(th, "body", str(entry.name).get_slice("（", 0), 14, extent.x - 6)
		th.txt_center(ui, "body", cell.grow_individual(-2, -48, -2, -2), title, 14, th.c("ink_primary"))
		hits.append({"id": "exp_select:" + entry.key, "rect": cell, "enabled": true})
	var max_scroll := _max_scroll(entries.size())
	if max_scroll > 0:
		STYLE.button(ui, th, hits, "exp_scroll:-1", Rect2(r.position.x, r.end.y - 54, 94, 44), "上一行", inventory_scroll > 0, false, 15)
		STYLE.button(ui, th, hits, "exp_scroll:1", Rect2(r.end.x - 94, r.end.y - 54, 94, 44), "下一行", inventory_scroll < max_scroll, false, 15)
		th.txt_center(ui, "body", Rect2(r.position.x + 100, r.end.y - 54, r.size.x - 200, 44),
			"%d – %d  /  %d" % [first + 1, mini(first + ROWS * COLUMNS, entries.size()), entries.size()], 16, th.c("ink_primary"))
	else:
		th.txt_center(ui, "body", Rect2(r.position.x, r.end.y - 54, r.size.x, 44),
			"方向键选物    ·    Q / E 切页    ·    右键合卷", 15, th.c("ink_muted"))


func _item_icon(ui: CanvasItem, paint, th, entry: Dictionary, center: Vector2, size: float) -> void:
	if entry.kind == "material":
		if paint.draw_material(ui, entry.id, center, size):
			return
	elif entry.icon.is_empty() or paint.draw_file(ui, entry.icon, center, Vector2.ONE * size):
		return
	th.txt_center(ui, "brush", Rect2(center - Vector2.ONE * size * 0.5, Vector2.ONE * size),
		str(entry.name).left(1), roundi(size * 0.62), th.accent_ink())


func _draw_detail(ui: CanvasItem, paint, th, game, run: Object, hits: Array, r: Rect2, entry: Dictionary) -> void:
	var center := Vector2(r.get_center().x, r.position.y + 91)
	if entry.is_empty():
		var attack_row := _selected_attack_row()
		if attack_row >= 0:
			_draw_attack_detail(ui, th, run, hits, r, center, attack_row)
		else:
			th.txt_center(ui, "body", Rect2(r.position + Vector2(0, 240), Vector2(r.size.x, 44)),
				"点选物品或左侧装配槽", 16, th.c("ink_muted"))
		return
	STYLE.medallion(ui, th, center, 77, th.accent_ink())
	_item_icon(ui, paint, th, entry, center, 112)
	var name := str(entry.name)
	var size := 27 if STYLE.measure(th, "brush", name, 27) <= r.size.x else 21
	var heading := Rect2(r.position + Vector2(0, 180), Vector2(r.size.x, 34))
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
	th.txt_center(ui, "bold", Rect2(r.position + Vector2(0, 227), Vector2(r.size.x, 24)), meta, 16, th.accent_ink())
	th.divider(ui, r.position.x, r.end.x, r.position.y + 265)
	var desc := str(entry.get("desc", ""))
	th.draw_wrapped(ui, "body", r.position + Vector2(0, 298), r.size.x,
		desc if desc != "" else "暂无物品说明。", 16, th.c("ink_primary"), 25, 5)
	if entry.kind == "weapon":
		_draw_equipped(ui, th, game, run, r, entry)
	elif entry.kind == "reserve_gu":
		var can: bool = game.phase == game.Phase.SHOP and not run.pending_perk_pick and _can_equip(run, entry.id)
		var label := "装入%s槽" % ROLE_NAMES[run.weapon_role(entry.id)]
		if not can:
			label = "休整时可装配" if game.phase != game.Phase.SHOP else "没有适配的空槽"
		STYLE.button(ui, th, hits, "exp_equip:" + entry.id, Rect2(r.position.x, r.end.y - 131, r.size.x, 48), label, can, true)
	elif entry.kind in ["material", "embryo", "stone", "resource"]:
		th.txt(ui, "bold", Vector2(r.position.x, r.end.y - 111), "用途  ·  %s" % _use_hint(entry), 16, th.accent_ink())


func _draw_equipped(ui: CanvasItem, th, game, run: Object, r: Rect2, entry: Dictionary) -> void:
	var temp: Dictionary = game.sim.trait_temp_stats if game.phase == game.Phase.WAVE and game.sim != null else {}
	var ws: Dictionary = run.effective_weapon_stats(entry.slot, run.compute_stats(temp))
	var fields := [["间隔", "%.2f 秒" % ws.cooldown], ["耗元", "%.2f" % run.weapon_essence_cost(entry.slot, ws)]]
	if run.weapon_role(entry.id) == "attack":
		fields.push_front(["单击", "%.2f" % ws.damage])
		fields.append(["射程", "%.0f" % ws.range])
	var y := r.end.y - 180
	th.txt(ui, "bold", Vector2(r.position.x, y + 13), "当前实效", 18, th.c("ink_title"))
	th.divider(ui, r.position.x, r.end.x, y + 26, false)
	var width := (r.size.x - 24) / 2
	for i in fields.size():
		var p := Vector2(r.position.x + (i % 2) * (width + 24), y + 55 + (i / 2) * 34)
		th.txt(ui, "body", p, fields[i][0], 16, th.c("ink_muted"))
		th.txt_right(ui, "bold", p + Vector2(width, 0), fields[i][1], 17, th.accent_ink())


func _draw_attack_detail(ui: CanvasItem, th, run: Object, hits: Array, r: Rect2, center: Vector2, attack_row: int) -> void:
	var locked: bool = attack_row >= run.attack_slot_cap()
	var ink: Color = th.ui_text_color("soul") if locked else th.accent_ink()
	STYLE.medallion(ui, th, center, 77, ink)
	if locked:
		_draw_lock(ui, center, ink, 3.0)
	else:
		th.txt_center(ui, "brush", Rect2(center - Vector2.ONE * 40, Vector2.ONE * 80), "空", 42, ink)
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
	th.bar(ui, Rect2(r.position + Vector2(0, 330), Vector2(r.size.x, 8)), run.soul.value / tier.min, ink)
	th.txt(ui, "body", r.position + Vector2(0, 375), "还差 %d 魂底" % ceili(tier.min - run.soul.value), 17, th.c("ink_primary"))
	STYLE.button(ui, th, hits, "exp_jump:soul", Rect2(r.position.x, r.end.y - 131, r.size.x, 48),
		"查看魂魄 · 预览开槽", true, true, 18)


func _selected_attack_row() -> int:
	if not selected_key.begins_with("attack_slot:"):
		return -1
	return clampi(int(selected_key.get_slice(":", 1)), 0, 3)


func _draw_practice(ui: CanvasItem, paint, th, game, run: Object, hits: Array, body: Rect2) -> void:
	var left_w := minf(280.0, body.size.x * 0.245)
	var right_w := clampf(body.size.x * 0.31, 294.0, 336.0)
	var gap := 24.0
	var left := Rect2(body.position, Vector2(left_w, body.size.y))
	var right := Rect2(body.end.x - right_w, body.position.y, right_w, body.size.y)
	var mid := Rect2(left.end.x + gap, body.position.y, right.position.x - left.end.x - gap * 2, body.size.y)
	var tab_w := (left_w - 8) * 0.5
	STYLE.tab(ui, th, hits, "exp_practice:soul", Rect2(left.position, Vector2(tab_w, 44)),
		"魂魄", practice_mode == "soul", 19)
	STYLE.tab(ui, th, hits, "exp_practice:aperture", Rect2(left.end.x - tab_w, left.position.y, tab_w, 44),
		"空窍", practice_mode == "aperture", 19)
	if practice_mode == "soul":
		soul_page.draw(ui, paint, th, game, hits, left, mid, right)
	else:
		STYLE.column_rule(ui, th, left.end.x + gap / 2, left.position.y + 9, left.end.y - 80)
		th.divider(ui, left.position.x, right.end.x, left.end.y - 64)
		_draw_aperture_focus(ui, paint, th, run, left)
		_draw_aperture_actions(ui, th, game, run, mid.merge(right), hits)


func _draw_aperture_focus(ui: CanvasItem, paint, th, run: Object, left: Rect2) -> void:
	var cult: Dictionary = run.cult
	var center := Vector2(left.get_center().x, left.position.y + 188)
	var ink: Color = th.ui_text_color("essence")
	STYLE.medallion(ui, th, center, 103, ink)
	if not paint.draw_file(ui, "res://art/mod/ui/ui_aperture_sea.png", center, Vector2.ONE * 168):
		th.txt_center(ui, "brush", Rect2(center - Vector2.ONE * 40, Vector2.ONE * 80), "窍", 46, ink)
	var y := left.end.y - 250
	var x := left.position.x
	th.txt_center(ui, "brush", Rect2(x, y - 22, left.size.x, 34), run.essence_stage_label().get_slice("（", 0), 26, ink)
	th.txt_center(ui, "bold", Rect2(x, y + 16, left.size.x, 26),
		"真元 %.0f / %.0f" % [cult.zhenyuan, cult.zuida_zhenyuan], 19, th.c("ink_primary"))
	th.bar(ui, Rect2(x, y + 51, left.size.x, 7), CULT.combat_essence_ratio(cult), ink)
	var values := [["普元", CULT.get_normal_essence(cult)], ["精元", CULT.get_purified_essence(cult)],
		["折合真元", CULT.get_equivalent_essence(cult)]]
	for i in values.size():
		var line := y + 89 + 36 * i
		th.txt(ui, "body", Vector2(x, line), values[i][0], 17, th.c("ink_primary"))
		th.txt_right(ui, "bold", Vector2(left.end.x, line), "%.1f" % values[i][1], 18, ink)
	th.txt(ui, "bold", Vector2(x, left.end.y - 36), "魂境  ·  " + str(SOUL.get_tier(run.soul.value).name), 17, th.ui_text_color("soul"))
	th.txt(ui, "body", Vector2(x, left.end.y - 10), "元海威能  ×%.2f" % CULT.combat_essence_power(cult), 16, th.c("ink_primary"))


func _draw_aperture_actions(ui: CanvasItem, th, game, run: Object, r: Rect2, hits: Array) -> void:
	var cult: Dictionary = run.cult
	var editable: bool = game.phase == game.Phase.SHOP and not run.pending_perk_pick
	var rank := int(cult.zhuanshu)
	var can_push: bool = run.can_push_cultivation()
	var ready := CULT.can_breakthrough(cult)
	var can_invest := CULT.can_invest_breakthrough(cult)
	var y := r.position.y
	th.txt(ui, "brush", r.position + Vector2(0, 32), "空窍修炼", 26, th.c("ink_title"))
	th.txt_right(ui, "bold", Vector2(r.end.x, y + 30), PRACTICE.next_step(run), 17, th.accent_ink())
	th.divider(ui, r.position.x, r.end.x, y + 48, false)
	var preview := cult.duplicate(true)
	CULT.add_xiulian(preview, float(cult.xiulian_target) * run.CULTIVATION_GAIN)
	var push_text := "修为  %.1f / %.0f" % [cult.xiulian_current, cult.xiulian_target]
	var hint := "静修后  %s %.1f / %.0f" % [CULT.JIEDUAN_NAMES[preview.jieduan], preview.xiulian_current, preview.xiulian_target]
	if CULT.is_peak_complete(cult):
		hint = "本转修为已圆满"
	elif cult.get("shop_cultivation_push_wave", false):
		hint = "本波已静修，下波可再次施行"
	elif run.gold < run.CULTIVATION_COST:
		hint = "还差 %d 元石" % (run.CULTIVATION_COST - run.gold)
	_practice_action(ui, th, hits, r, y + 69, "apt_push", "静修", push_text, hint,
		"静修 · %d 元石" % run.CULTIVATION_COST, editable and can_push, true)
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
		_practice_action(ui, th, hits, r, y + 184, "apt_invest", "灌注真元", investment, cost, "确认灌注", editable and can_invest, true)
		var next := CULT.ZHUAN_NAMES[rank + 1]
		var gate := "破境后真元回满，择一天赋" if ready else "巅峰圆满并蓄满真元后开放"
		_practice_action(ui, th, hits, r, y + 299, "apt_break", "破境", "晋入%s初阶" % next, gate, "确认破境", editable and ready, true)
	else:
		th.txt(ui, "brush", r.position + Vector2(0, 221), "破境天赋", 24, th.c("ink_title"))
		var perks: Array[String] = []
		for id in cult.get("perks", []):
			if id in CULT.BREAKTHROUGH_PERKS:
				perks.append(CULT.BREAKTHROUGH_PERKS[id].title)
		th.txt(ui, "body", r.position + Vector2(0, 267), "  ·  ".join(perks) if not perks.is_empty() else "暂无天赋", 18, th.accent_ink())
		th.txt(ui, "body", r.position + Vector2(0, 316), "已至凡人最高转数", 16, th.c("ink_muted"))
	var missing := float(cult.zuida_zhenyuan) - float(cult.zhenyuan)
	var restore := "真元  %.1f → %.1f" % [cult.zhenyuan, minf(cult.zuida_zhenyuan, cult.zhenyuan + run.ESSENCE_RESTORE_GAIN)]
	var reason := "回补 %.1f 真元" % minf(missing, run.ESSENCE_RESTORE_GAIN)
	if missing <= 0.1:
		reason = "元海已满"
	elif run.gold < run.ESSENCE_RESTORE_COST:
		reason = "还差 %d 元石" % (run.ESSENCE_RESTORE_COST - run.gold)
	_practice_action(ui, th, hits, r, y + 414, "apt_ess", "温养元海", restore, reason,
		"温养 · %d 元石" % run.ESSENCE_RESTORE_COST, editable and missing > 0.1 and run.gold >= run.ESSENCE_RESTORE_COST)
	th.txt(ui, "body", Vector2(r.position.x, r.end.y - 23),
		"确认后消耗所示资源  ·  静修每波一次" if editable else "当前只可查阅，休整时可修炼", 16, th.c("ink_primary"))
	if not return_context.is_empty():
		STYLE.button(ui, th, hits, "exp_return", Rect2(r.end.x - 156, r.end.y - 54, 156, 44), "回背包锁槽")


func _practice_action(ui: CanvasItem, th, hits: Array, r: Rect2, y: float, id: String, title: String,
		change: String, detail: String, label: String, enabled: bool, primary := false) -> void:
	var x := r.position.x
	var ink: Color = th.accent_ink() if enabled else th.c("ink_muted")
	STYLE.diamond(ui, Vector2(x + 8, y + 36), 5, ink)
	th.txt(ui, "bold", Vector2(x + 26, y + 44), title, 20, th.c("ink_title"))
	th.txt(ui, "bold", Vector2(x + 137, y + 28), change, 18, th.c("ink_primary"))
	th.txt(ui, "body", Vector2(x + 137, y + 57), detail, 16, ink)
	STYLE.button(ui, th, hits, id, Rect2(r.end.x - 186, y + 12, 186, 48), label, enabled, primary)
	if id != "apt_ess":
		th.divider(ui, x, r.end.x, y + 93, false)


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
	var out: Array = []
	for entry in _all_entries(run):
		if inventory_filter == "all" or str(entry.get("category", "")) == inventory_filter:
			out.append(entry)
	if inventory_sort == "name":
		out.sort_custom(func(a, b): return str(a.get("name", "")) < str(b.get("name", "")))
	elif inventory_sort == "type":
		out.sort_custom(func(a, b): return str(a.get("category", "")) < str(b.get("category", "")))
	return out


func _entry_by_key(run: Object, key: String) -> Dictionary:
	for entry in _all_entries(run):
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
