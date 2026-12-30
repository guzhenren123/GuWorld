extends RefCounted

const W = preload("res://rules/brotato/killer_weave.gd")
const Graph = preload("res://rules/brotato/weave_graph.gd")
const Canvas = preload("res://app/compendium/killer_canvas.gd")
const Pages = preload("res://app/compendium/killer_pages.gd")
const Book = preload("res://app/compendium/killer_book.gd")
const Forge = preload("res://app/compendium/km_forge_view.gd")
const Style = preload("res://app/expedition_style.gd")
const PER_PAGE := 8
const ORDINAL := Book.ORDINAL

# During battle and in the book, show saved designs even if there is
# an unfinished draft back at the shop.
var drafts := []
var history := [[], [], []]
var canvas := Canvas.new()
var book := Book.new()
var forge := Forge.new()
var mode := "edit"
var slot := 0
var selected := -1
var source := -1
var step_index := 0
var filter := 0
var page := 0
var detail_page := 0
var book_page := 0
var confirming := false
var notice := ""
var drag := ""
var drag_start := Vector2.ZERO
var inventory_area := Rect2()


func can_edit(game) -> bool:
	return game.phase == game.Phase.SHOP and not game.run.pending_perk_pick and game._can_study()


func cancel_gesture() -> void:
	drag = ""
	source = -1
	confirming = false
	forge.confirm_id = ""


func leave() -> void:
	cancel_gesture()
	mode = "edit"
	notice = ""
	selected = -1
	detail_page = 0
	step_index = 0


func back_action() -> String:
	if source >= 0 or confirming or forge.confirm_id != "":
		return "weave:cancel"
	return "weave:edit" if mode != "edit" else "study_close"


func _copy(recipe: Variant) -> Dictionary:
	var g: Dictionary
	if recipe is Dictionary:
		g = recipe.duplicate(true)
	else:
		g = Graph.draft(recipe)
		for i in range(1, recipe.size()):
			g.edges.append([i - 1, i])
	canvas.ensure_positions(g)
	return g


func _init_drafts(run) -> void:
	if drafts.is_empty():
		for recipe in run.custom_recipes:
			drafts.append(_copy(recipe))


func _graph(run, editable: bool) -> Dictionary:
	if mode == "single":
		return forge.graph if editable else forge.recorded(run)
	if mode == "book":
		return _copy(book.current(run).get("recipe", []))
	return drafts[slot] if editable else _copy(run.custom_recipes[slot])


func _plan(run, index: int, graph: Dictionary) -> Dictionary:
	var stored: Variant = run.custom_recipes[index]
	# Existing linear saves keep their original combat values until edited.
	if stored is Array and not stored.is_empty() and graph == _copy(stored):
		return W.build(run, index, stored)
	return W.build(run, index, graph)


func _inventory(run) -> Array:
	var ids := {}
	for weapon in run.weapons:
		ids[weapon.id] = true
	for id in run.items:
		if int(run.items[id]) > 0 and W.eligible(run, id):
			ids[id] = true
	if filter == 0:
		return ids.keys()
	return ids.keys().filter(func(id): return (W.role(run, id) in W.ACTIVE) == (filter == 1))


func _suggest(run) -> Dictionary:
	var old := filter
	filter = 0
	var options := _inventory(run).filter(func(id): return W.availability(run, id) == "")
	filter = old
	# Teach splitting and convergence when the current loadout supports it.
	# No generated Gu, simulation RNG, shop rolls or inventory mutations.
	var attacks := options.filter(func(id): return W.role(run, id) in W.ACTIVE)
	var helpers := options.filter(func(id): return W.role(run, id) in ["增幅", "并催"])
	for core in attacks:
		if not run.defs.weapons_by_id.has(core) or run.is_utility_gu(core):
			continue
		var other := attacks.filter(func(id): return id != core and (not W.CUSTOM.foreign_gu(run, core, id) \
			or W.CUSTOM.cross_path_blocker(run, core, id) == ""))
		if other.is_empty():
			continue
		for aux in helpers:
			var fork := Graph.draft([aux, core, other[0]], [[0, 1], [0, 2]])
			if other.size() >= 2:
				fork.ids.append(other[1])
				fork.edges.append_array([[1, 3], [2, 3]])
			if W.save_blocker(run, W.build(run, slot, fork)) == "" and not run.has_weave_recipe(fork):
				return fork
	var fallback := {}
	for core in options:
		if not run.defs.weapons_by_id.has(core) or run.is_utility_gu(core):
			continue
		for aux in options:
			if aux == core or W.role(run, aux) in ["并催", "伏招"]:
				continue
			var pair := Graph.draft([aux, core], [[0, 1]])
			var plan := W.build(run, slot, pair)
			if W.save_blocker(run, plan) != "" or run.has_weave_recipe(pair):
				continue
			if not plan.steps.back().links.is_empty():
				return pair
			if fallback.is_empty():
				fallback = pair
	return fallback


func _focus(run, graph: Dictionary, index: int) -> void:
	selected = clampi(index, -1, graph.ids.size() - 1)
	detail_page = 0
	step_index = 0
	if mode == "single" or selected < 0:
		return
	var plan := book.plan(run, book.current(run)) if mode == "book" else _plan(run, slot, graph)
	for i in plan.steps.size():
		if plan.steps[i].index == selected:
			step_index = i
			return
		if selected >= 0 and graph.ids[selected] in plan.steps[i].sources:
			step_index = i


func _wire(graph: Dictionary, a: int, b: int) -> void:
	if mini(a, b) < 0 or maxi(a, b) >= graph.ids.size() or a == b:
		notice = "请选择另一只蛊作为落点"
		return
	var edge := [a, b]
	if edge in graph.edges:
		graph.edges.erase(edge)
		return
	if Graph.order(graph.ids.size(), graph.edges + [edge]).is_empty():
		notice = "连线会形成回路，已取消"
		return
	graph.edges.append(edge)
	graph.edges.sort_custom(func(x, y): return x[1] < y[1] if x[0] == y[0] else x[0] < y[0])


func _remove(graph: Dictionary, index: int) -> void:
	graph.ids.remove_at(index)
	graph.points.remove_at(index)
	graph.edges = graph.edges.filter(func(e): return index not in e)
	for edge in graph.edges:
		for side in 2:
			if edge[side] > index:
				edge[side] -= 1


func _remember(index: int, graph: Dictionary) -> void:
	history[index].append(graph)
	if history[index].size() > 32:
		history[index].pop_front()


func _open_book(run, index: int) -> void:
	mode = "book"
	book.index = clampi(index, 0, maxi(0, book.count(run) - 1))
	selected = -1
	detail_page = 0
	step_index = 0


func _book_action(run, cmd: String, n: int, confirmed: bool) -> String:
	var entry := book.current(run)
	if entry.is_empty():
		return "ui"
	var reserve_index := book.index - book.equipped(run).size()
	if cmd == "discard" and not entry.has("slot"):
		if not confirmed:
			confirming = true
			return "ui"
		if run.forget_reserved_killer_move(reserve_index):
			_open_book(run, book.index)
			notice = "已忘却备用杀招，所用蛊虫仍在"
			return "save"
		return "ui"
	var target := int(entry.get("slot", n))
	if target < 0 or target >= W.SLOTS:
		return "ui"
	var dirty: bool = drafts[target] != _copy(run.custom_recipes[target])
	if cmd == "unequip" and entry.has("slot"):
		if not run.unequip_killer_move(target):
			return "ui"
		_open_book(run, book.equipped(run).size())
		notice = "已卸下第%s式，保留在招库中" % ORDINAL[target]
	elif cmd == "equip" and not entry.has("slot"):
		notice = run.equip_reserved_killer_move(target, reserve_index)
		if notice != "":
			return "ui"
		_open_book(run, book.equipped(run).find(target))
		notice = "已编入第%s式" % ORDINAL[target]
	else:
		return "ui"
	slot = target
	if dirty:
		_remember(slot, drafts[slot])
		notice += " · 回画布点撤销可找回原草稿"
	drafts[slot] = _copy(run.custom_recipes[slot])
	return "save"


func handle(action: String, game) -> String:
	var run = game.run
	var editable := can_edit(game)
	var cmd := action.get_slice(":", 1)
	var arg := action.get_slice(":", 2)
	var n := int(arg)
	var extra := int(action.get_slice(":", 3))
	_init_drafts(run)
	var graph := _graph(run, editable)
	var confirmed := confirming
	var start := source
	drag = ""
	source = -1
	confirming = false
	notice = ""
	if cmd != "delete":
		forge.confirm_id = ""
	match cmd:
		"cancel":
			return "ui"
		"book":
			_open_book(run, book.equipped(run).size() if not run.weave_reserve.is_empty() else 0)
			return "ui"
		"show", "shelf":
			if mode == "book":
				_open_book(run, n if cmd == "show" else n * Book.PER_PAGE)
			return "ui"
		"edit", "guide", "codex", "single", "slot":
			if cmd == "slot":
				slot = clampi(n, 0, W.SLOTS - 1)
			mode = "edit" if cmd == "slot" else cmd
			book_page = clampi(n, 0, 2)
			graph = _graph(run, editable)
			_focus(run, graph, graph.ids.size() - 1)
			return "ui"
		"filter":
			filter = clampi(n, 0, 2)
			page = 0
			return "ui"
		"page":
			page = maxi(n, 0)
			return "ui"
		"detail":
			detail_page = maxi(n, 0)
			return "ui"
		"library":
			forge.index = clampi(n, 0, maxi(0, run.custom_killer_moves.size() - 1))
			return "ui"
		"pick", "step":
			if n < 0 or n >= graph.ids.size():
				return "ui"
			if start < 0 or not editable or mode != "edit":
				_focus(run, graph, n)
				return "ui"
			cmd = "wire"
			extra = n
			n = start
	if not editable:
		return "ui"
	if cmd == "auto":
		run.auto_cast_km = not run.auto_cast_km
		return "save"
	if mode == "book":
		return _book_action(run, cmd, n, confirmed)
	if mode not in ["edit", "single"]:
		return "ui"
	var old := graph.duplicate(true)
	var index := selected
	var ids: Array = graph.ids
	match cmd:
		"add":
			if not W.eligible(run, arg) or W.availability(run, arg) != "" or arg in ids or ids.size() >= W.capacity(run):
				return "ui"
			if mode == "single":
				if not forge.add(run, arg):
					notice = "请先选攻伐蛊作核心，单核式最多三只辅蛊"
					return "ui"
				canvas.arrange(graph)
				index = ids.size() - 1
			else:
				var wanted: Vector2 = Canvas.PRESETS[ids.size()]
				if action.get_slice_count(":") == 5:
					wanted = canvas.normalized(Vector2(extra, int(action.get_slice(":", 4))))
				var pos := canvas.place(graph.points, wanted)
				index = ids.size()
				ids.append(arg)
				graph.points.append(pos)
				if not pos.is_finite():
					canvas.arrange(graph)
				if start >= 0:
					_wire(graph, start, index)
		"move":
			if n < 0 or n >= ids.size():
				return "ui"
			var target := Vector2(extra, int(action.get_slice(":", 4)))
			var pos := canvas.place(graph.points, canvas.normalized(target), n)
			if pos.is_finite():
				graph.points[n] = pos
			index = n
		"remove":
			var remove := selected if arg.is_empty() else n
			if remove < 0 or remove >= ids.size():
				return "ui"
			if mode == "single" and remove == 0:
				forge.clear()
			else:
				_remove(graph, remove)
				if mode == "single":
					graph.roles.remove_at(remove - 1)
			index = -1
		"arrange":
			canvas.arrange(graph)
		"clear":
			if mode == "single":
				forge.clear()
			else:
				drafts[slot] = Graph.draft()
			index = -1
		_:
			if mode == "single":
				return forge.handle(self, run, cmd, arg)
			match cmd:
				"port", "link":
					if n >= 0 and n < ids.size():
						source = n if start != n else -1
						index = n
				"wire":
					_wire(graph, n, extra)
					index = extra
				"undo":
					if not history[slot].is_empty():
						drafts[slot] = history[slot].pop_back()
						index = drafts[slot].ids.size() - 1
				"reset":
					drafts[slot] = _copy(run.custom_recipes[slot])
					index = drafts[slot].ids.size() - 1
				"suggest":
					if not ids.is_empty():
						return "ui"
					var pair := _suggest(run)
					if pair.is_empty():
						notice = "暂无新的试配方案，可换用其他蛊虫或自行连线。"
					else:
						canvas.arrange(pair)
						drafts[slot] = pair
						index = 1
				"save", "store":
					if graph == _copy(run.custom_recipes[slot]):
						return "ui"
					if cmd == "store":
						notice = run.store_killer_move(graph)
						if notice != "":
							return "ui"
						_remember(slot, graph)
						drafts[slot] = _copy(run.custom_recipes[slot])
						_open_book(run, book.equipped(run).size())
						notice = "已存入招库 · 出战位不变，可随时选位上阵"
						return "save"
					notice = run.record_killer_move(slot, graph)
					if notice == "":
						return "save"
					return "ui"
				"forget":
					if run.custom_recipes[slot].is_empty() or graph != _copy(run.custom_recipes[slot]):
						return "ui"
					if not confirmed:
						confirming = true
						return "ui"
					run.forget_killer_move(slot)
					drafts[slot] = Graph.draft()
					history[slot].clear()
					_focus(run, drafts[slot], -1)
					notice = "已忘却第%s式，所用蛊虫仍在" % ORDINAL[slot]
					return "save"
	graph = _graph(run, editable)
	if mode == "edit" and cmd != "undo" and graph != old:
		_remember(slot, old)
	_focus(run, graph, index)
	return "ui"


func _release(p: Vector2, buttons: Array) -> String:
	var act := drag
	drag = ""
	if p.distance_to(drag_start) < 6.0:
		return act
	if not canvas.area.has_point(p):
		return ""
	var arg := act.get_slice(":", 2)
	if act.begins_with("weave:add:"):
		return act + ":%d:%d" % [p.x, p.y]
	if mode == "edit":
		for button in buttons:
			if button.action.begins_with("weave:pick:") and button.rect.has_point(p):
				var to: String = button.action.get_slice(":", 2)
				if to != arg:
					return "weave:wire:" + arg + ":" + to
	if act.begins_with("weave:pick:"):
		return "weave:move:%s:%d:%d" % [arg, p.x, p.y]
	return ""


func pointer_action(event: InputEventMouseButton, buttons: Array, game) -> String:
	if mode == "book" and event.pressed and inventory_area.has_point(event.position) \
			and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var next := book.index / Book.PER_PAGE + (1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
		return "weave:shelf:%d" % next if next >= 0 and next * Book.PER_PAGE < book.count(game.run) else ""
	if mode not in ["edit", "single"]:
		return ""
	if not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and drag != "":
			return _release(event.position, buttons)
		return ""
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if inventory_area.has_point(event.position):
			return "weave:page:%d" % (page + (1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1))
		return ""
	if not can_edit(game):
		return ""
	for b in buttons:
		if not b.rect.has_point(event.position) or not b.get("enabled", true):
			continue
		var action := str(b.action)
		if event.button_index == MOUSE_BUTTON_RIGHT and action.begins_with("weave:pick:"):
			return "weave:remove:" + action.get_slice(":", 2)
		if event.button_index == MOUSE_BUTTON_LEFT and action.get_slice(":", 1) in ["add", "pick", "port"]:
			drag_start = event.position
			drag = action
		return ""
	if canvas.area.has_point(event.position):
		var edge := canvas.edge_at(event.position)
		if event.button_index == MOUSE_BUTTON_RIGHT and mode == "edit" and not edge.is_empty():
			return "weave:wire:%d:%d" % edge
		return "weave:cancel"
	return ""


func draw(ui, paint, th, game, hits: Array, r: Rect2) -> void:
	var run = game.run
	var editable := can_edit(game)
	var body := r.grow_individual(0, -57, 0, -63)
	inventory_area = Rect2(body.position, Vector2(206, body.size.y))
	var info := Rect2(body.end.x - 270, body.position.y, 270, body.size.y)
	var center := Rect2(inventory_area.end.x + 27, body.position.y, info.position.x - inventory_area.end.x - 54, body.size.y)
	canvas.resize(center.grow_individual(0, -46, 0, -65))
	_init_drafts(run)
	_header(ui, th, run, hits, r, editable)
	if mode == "book" and book.count(run) == 0:
		book.draw_empty(ui, th, hits, body, editable)
		return
	if mode == "codex":
		Pages.codex(ui, paint, th, run, hits, r, book_page)
		return
	var graph := _graph(run, editable)
	canvas.ensure_positions(graph)
	var plan := book.plan(run, book.current(run)) if mode == "book" else _plan(run, slot, drafts[slot] if editable else _copy(run.custom_recipes[slot]))
	if mode == "guide":
		Pages.guide(ui, th, hits, r, plan, book_page)
		return
	for x in [inventory_area.end.x + 13, info.position.x - 13]:
		Style.column_rule(ui, th, x, body.position.y + 7, body.end.y - 6)
	if mode == "book":
		book.draw_list(ui, paint, th, run, hits, inventory_area)
		var status := "点选左侧招式，查阅蛊序与联动"
		th.txt_center(ui, "body", Rect2(center.position, Vector2(center.size.x, 40)), status, 16, th.c("ink_primary"))
	else:
		_inventory_list(ui, paint, th, run, hits, graph, editable)
		_toolbar(ui, th, run, hits, graph, center, editable)
	var core_id: String = (str(graph.ids[0]) if not graph.ids.is_empty() else "") if mode == "single" else str(plan.get("core_gu_id", ""))
	canvas.draw(ui, paint, th, run, hits, self, graph, editable and mode != "book", mode == "single", core_id)
	th.divider(ui, r.position.x, r.end.x, r.end.y - 53, false)
	if mode == "single":
		forge.draw(self, ui, th, run, hits, info, r, center, editable)
	else:
		Pages.preview(self, ui, th, game, hits, info, center, graph, plan)
		if mode == "book":
			book.draw_footer(self, ui, th, run, hits, r, book.current(run), plan, editable)
		else:
			_footer(ui, th, run, hits, r, plan, editable)


func _header(ui, th, run, hits: Array, r: Rect2, editable: bool) -> void:
	var y := r.position.y
	th.txt(ui, "brush", r.position + Vector2(1, 32), "杀招推演", 27, th.c("ink_title"))
	var w := (r.size.x - 648) / W.SLOTS
	for i in W.SLOTS:
		var saved := _copy(run.custom_recipes[i])
		var graph: Dictionary = drafts[i] if editable and mode != "book" else saved
		var km := _plan(run, i, graph)
		var label := "%s式  %s" % [ORDINAL[i], km.get("name", "待推演" if graph.ids.is_empty() else "未成招")]
		if graph != saved:
			label += " *"
		elif not graph.ids.is_empty() and not run.can_activate_killer_move(km):
			label += " · 缺件"
		var cell := Rect2(r.position.x + 129 + i * w, y, w - 5, 42)
		Style.tab(ui, th, hits, "weave:slot:%d" % i, cell, Style.fit(th, "bold", label, 16, w - 12), i == slot and mode == "edit", 16)
	var end := r.end.x
	var label := "回画布" if mode == "book" else "招库 · %d" % book.count(run)
	Style.button(ui, th, hits, "weave:edit" if mode == "book" else "weave:book", Rect2(end - 514, y + 2, 96, 36),
		Style.fit(th, "bold", label, 15, 90), true, false, 15)
	Style.button(ui, th, hits, "weave:auto", Rect2(end - 410, y + 2, 116, 36), "自动催动 · " + ("开" if run.auto_cast_km else "关"), editable, false, 14)
	for i in 3:
		var key: String = ["single", "guide", "codex"][i]
		var text: String = ["单核式", "联动谱", "传承图鉴"][i]
		Style.button(ui, th, hits, "weave:edit" if mode == key else "weave:" + key + ":0",
			Rect2(end - 286 + 98 * i, y + 2, 90, 36), "回画布" if mode == key else text, true, false, 15)
	th.divider(ui, r.position.x, r.end.x, y + 48, false)


func _inventory_list(ui, paint, th, run, hits: Array, graph: Dictionary, editable: bool) -> void:
	var r := inventory_area
	var pool := _inventory(run)
	var pages := maxi(1, ceili(pool.size() / float(PER_PAGE)))
	page = clampi(page, 0, pages - 1)
	for i in 3:
		Style.tab(ui, th, hits, "weave:filter:%d" % i, Rect2(r.position.x + i * 68, r.position.y, 66, 36),
			["全部", "出手", "辅助"][i], filter == i, 15)
	var h := (r.size.y - 84) / PER_PAGE
	for i in mini(PER_PAGE, pool.size() - page * PER_PAGE):
		var id: String = pool[page * PER_PAGE + i]
		var row := Rect2(r.position.x, r.position.y + 42 + i * h, r.size.x, h - 2)
		var used: int = graph.ids.find(id)
		var status := W.availability(run, id)
		var enabled: bool = editable and used < 0 and status == "" and graph.ids.size() < W.capacity(run)
		if mode == "single":
			enabled = enabled and graph.ids.size() < 4 and (not graph.ids.is_empty() or run.weapon_role(id) == "attack" and run.defs.weapons_by_id.has(id))
		Style.row(ui, th, row, used >= 0 and used == selected, enabled)
		var p := Vector2(row.position.x + 52, row.get_center().y)
		paint.draw_file(ui, W.definition(run, id).icon, p - Vector2(27, 0), Vector2.ONE * 39, Color(1, 1, 1, 0.50 if used >= 0 or status != "" else 1.0))
		var label := Style.fit(th, "bold", W.gu_name(run, id), 16, r.size.x - 56)
		th.txt(ui, "bold", p - Vector2(0, 2), label, 16, th.c("ink_muted") if used >= 0 or status != "" else th.c("ink_title"))
		var badge := W.badge(run, id)
		if status != "":
			badge = status
		th.txt(ui, "body", p + Vector2(0, 18), badge, 14, th.accent_ink() if status == "" else th.ui_text_color("health"))
		if used >= 0:
			th.txt_right(ui, "bold", Vector2(row.end.x - 5, p.y + 18), "入图 %d" % (used + 1), 13, th.c("ink_muted"))
		hits.append({"id": "weave:add:" + id, "rect": row, "enabled": enabled})
	if pool.is_empty():
		th.txt_center(ui, "body", Rect2(r.position + Vector2(0, 58), Vector2(r.size.x, 45)), "暂无此类蛊虫", 16, th.c("ink_muted"))
	Pages.pager(ui, th, hits, "page", r.end - Vector2(34, 36), page, pages)


func _toolbar(ui, th, run, hits: Array, graph: Dictionary, r: Rect2, editable: bool) -> void:
	var n: int = graph.ids.size()
	var single := mode == "single"
	var clear_label := "另推一式" if mode == "edit" and n > 0 and graph == _copy(run.custom_recipes[slot]) else "清空"
	var buttons := [
		["suggest", "试配一式", n == 0], ["arrange", "整理", n > 0], ["undo", "撤销", not history[slot].is_empty()],
		["link:%d" % selected, "取消连线" if source >= 0 else "连线", selected >= 0],
		["remove", "移除", selected >= 0], ["clear", clear_label, n > 0]]
	if single:
		buttons = [buttons[1], ["role", "切换用途", selected > 0], buttons[4], buttons[5]]
	var w := (r.size.x + 7) / buttons.size()
	for i in buttons.size():
		var b: Array = buttons[i]
		Style.button(ui, th, hits, "weave:" + b[0], Rect2(r.position.x + i * w, r.position.y + 1, w - 7, 35), b[1], editable and b[2], false, 15)


func _footer(ui, th, run, hits: Array, r: Rect2, plan: Dictionary, editable: bool) -> void:
	var y := r.end.y - 45
	var dirty: bool = editable and drafts[slot] != _copy(run.custom_recipes[slot])
	var blocker := W.save_blocker(run, plan)
	var can_store := dirty and W.requirements_blocker(run, plan) == ""
	if can_store:
		var key := W.recipe_key(drafts[slot])
		can_store = not run.custom_recipes.any(func(active): return W.recipe_key(active) == key)
	var text := blocker
	var warning: bool = blocker != "" and not plan.ids.is_empty()
	if not editable:
		text = "只读查阅 · 波间休整且完成天赋选择后可编辑"
		warning = false
	elif confirming:
		text = "再次点击确认忘却，蛊虫会保留。"
		warning = true
	elif source >= 0:
		text = "从%s连出 · 选择目标蛊，重复连接可断线，Esc 取消" % W.gu_name(run, plan.ids[source])
		warning = false
	elif notice != "":
		text = notice
	elif plan.ids.is_empty():
		text = "选蛊连线后可存入招库，最多同时上阵三式。"
	elif can_store and blocker != "":
		text += "，可存入招库备用。"
	elif blocker == "":
		if dirty:
			text = "存入招库不占出战位 · 上阵时原招自动转为备用。" if can_store else "保存布局会保留此式的熟练度。"
		else:
			var key: int = run.killer_moves.find_custom(func(m): return m.id == plan.id) + 1
			text = "已收录 · 战斗按 %d 或右键催动" % key
			if not plan.get("graph", false):
				text += " · 旧蛊序，修改后按画布规则重算"
	var info := "%d / %d  蛊位" % [plan.ids.size(), W.capacity(run)]
	th.txt(ui, "bold", Vector2(r.position.x + 3, y + 27), info, 16, th.accent_ink())
	th.txt(ui, "body", Vector2(r.position.x + 110, y + 27), Style.fit(th, "body", text, 16, r.size.x - 601), 16, th.ui_text_color("health") if warning else th.c("ink_primary"))
	Style.button(ui, th, hits, "weave:reset", Rect2(r.end.x - 472, y + 2, 72, 40), "还原", dirty, false, 16)
	Style.button(ui, th, hits, "weave:forget", Rect2(r.end.x - 390, y + 2, 104, 40),
		"确认忘却" if confirming else "忘却此式", editable and not dirty and not run.custom_recipes[slot].is_empty(), confirming, 16)
	Style.button(ui, th, hits, "weave:store", Rect2(r.end.x - 276, y + 2, 112, 40), "存入招库", can_store, false, 17)
	Style.button(ui, th, hits, "weave:save", Rect2(r.end.x - 154, y, 154, 44),
		"保存并上阵" if dirty or plan.ids.is_empty() else "已上阵", dirty and blocker == "", true, 19)
