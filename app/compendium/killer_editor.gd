extends RefCounted

const W = preload("res://rules/brotato/killer_weave.gd")
const Graph = preload("res://rules/brotato/weave_graph.gd")
const Planner = preload("res://rules/brotato/weave_planner.gd")
const Canvas = preload("res://app/compendium/killer_canvas.gd")
const Pages = preload("res://app/compendium/killer_pages.gd")
const Book = preload("res://app/compendium/killer_book.gd")
const Guide = preload("res://app/compendium/killer_guide.gd")
const Forge = preload("res://app/compendium/km_forge_view.gd")
const Style = preload("res://app/expedition_style.gd")
const PER_PAGE := 8
const ORDINAL := Book.ORDINAL

# During battle and in the book, show saved designs even if there is
# an unfinished draft back at the shop.
var drafts := []
# Three canvas slots and one independent single-core workbench.
var history := [[], [], [], []]
var future := [[], [], [], []]
var canvas := Canvas.new()
var book := Book.new()
var guide := Guide.new()
var forge := Forge.new()
var travel_reader := false
var mode := "edit"
var slot := 0
var selected := -1
var source := -1
var replacing := -1
var inserting := []
var step_index := 0
var overview := false
var compare_slot := 0
var filter := 0
var page := 0
var detail_page := 0
var guided_link := ""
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
	replacing = -1
	inserting = []
	confirming = false
	forge.confirm_id = ""


func leave() -> void:
	cancel_gesture()
	# The field reader opens on known recipes and their requirements.
	mode = "codex" if travel_reader else "edit"
	if travel_reader:
		book_page = 0
	overview = false
	notice = ""
	selected = -1
	detail_page = 0
	guided_link = ""
	step_index = 0


func back_action() -> String:
	if drag != "" or source >= 0 or replacing >= 0 or not inserting.is_empty() or confirming or forge.confirm_id != "":
		return "weave:cancel"
	if mode == "guide":
		return "weave:resume"
	if travel_reader and mode == "codex":
		return "study_close"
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
	if _viewing_book():
		return _copy(book.current(run).get("recipe", []))
	return drafts[slot] if editable else _copy(run.custom_recipes[slot])


func _viewing_book() -> bool:
	return mode == "book" or (mode == "guide" and guide.from_book)


func _visible_plan(run, graph: Dictionary) -> Dictionary:
	if _viewing_book():
		var entry := book.current(run)
		if not entry.is_empty():
			return book.plan(run, entry)
	return _plan(run, slot, graph)


func _plan(run, index: int, graph: Dictionary) -> Dictionary:
	var stored: Variant = run.custom_recipes[index]
	# Existing linear saves keep their original combat values until edited.
	if not stored.is_empty() and graph == _copy(stored):
		return book.compiled(run, index, stored, run.weave_mastery[index])
	var plan := book.compiled(run, index, graph)
	if plan.get("graph", false):
		var entry: Dictionary = run.weave_entry_for(graph)
		plan.mastery_casts = entry.get("mastery", 0)
		plan.in_reserve = entry.has("index")
		plan.recorded = not entry.is_empty()
	return plan


func _inventory(run) -> Array:
	var ids := Planner.inventory(run)
	if filter == 0:
		return ids
	return ids.filter(func(id): return (W.role(run, id) in W.ACTIVE) == (filter == 1))


func _focus(run, graph: Dictionary, index: int) -> void:
	selected = clampi(index, -1, graph.ids.size() - 1)
	detail_page = 0
	guided_link = ""
	step_index = 0
	if mode == "single" or selected < 0:
		return
	var plan := _visible_plan(run, graph)
	for i in plan.steps.size():
		if plan.steps[i].index == selected:
			step_index = i
			return
		if graph.ids[selected] in plan.steps[i].get("helpers", plan.steps[i].sources):
			step_index = i
			return


func _wire(graph: Dictionary, a: int, b: int) -> void:
	match Graph.wire_action(graph, a, b):
		"invalid":
			notice = "请选择另一只蛊作为落点"
		"cycle":
			notice = "连线会形成回路，已取消"
		"disconnect":
			graph.edges.erase([a, b])
		"connect":
			graph.edges.append([a, b])
			graph.edges = W.recipe_key(graph)[1]


func _splice(graph: Dictionary, edge: Array, id: String) -> void:
	# Splitting an existing arrow cannot introduce a cycle. The hover preview
	# and the committed edit share exactly the same node numbering and wires.
	var index: int = graph.ids.size()
	graph.ids.append(id)
	graph.edges.erase(edge)
	graph.edges.append([edge[0], index])
	graph.edges.append([index, edge[1]])
	graph.edges = W.recipe_key(graph)[1]
	var pos := canvas.place(graph.points, canvas.midpoint(edge))
	if pos.is_finite():
		graph.points.append(pos)
	else:
		canvas.arrange(graph)


func _remove(graph: Dictionary, index: int) -> void:
	graph.ids.remove_at(index)
	graph.points.remove_at(index)
	graph.edges = graph.edges.filter(func(e): return index not in e)
	for edge in graph.edges:
		for side in 2:
			if edge[side] > index:
				edge[side] -= 1


func _remember(index: int, graph: Dictionary) -> void:
	future[index].clear()
	history[index].append(graph)
	if history[index].size() > 32:
		history[index].pop_front()


func _history_step(run, workspace: int, old: Dictionary, undo: bool) -> void:
	var from_stack: Array = history[workspace] if undo else future[workspace]
	var to_stack: Array = future[workspace] if undo else history[workspace]
	if from_stack.is_empty():
		return
	to_stack.append(old)
	if mode == "single":
		forge.restore(from_stack.pop_back())
	else:
		drafts[slot] = from_stack.pop_back()
	var graph := _graph(run, true)
	_focus(run, graph, graph.ids.size() - 1)


func _open_book(run, index: int) -> void:
	mode = "book"
	book.index = clampi(index, 0, maxi(0, book.count(run) - 1))
	selected = -1
	detail_page = 0
	guided_link = ""
	step_index = 0


func _guide_action(run, cmd: String, arg: String, graph: Dictionary, editable: bool) -> void:
	if cmd == "resume":
		mode = "book" if guide.from_book else "edit"
		return
	var plan := _visible_plan(run, graph)
	if cmd == "inspect":
		guide.inspect(run, slot, graph, plan, arg, editable)
		return
	if guide.key == "":
		return
	var link: Array = guide.entries[guide.key]
	var step := Guide.Links.strike(plan, link)
	if cmd in ["trial", "variant"]:
		if not editable or step >= 0 or guide.offers.is_empty():
			return
		if cmd == "variant":
			guide.offer_index = (guide.offer_index + 1) % guide.offers.size()
			return
		# Never apply an unseen substitute if the inventory, soul or proficiency
		# changed between preview and acceptance.
		var offer := guide.offer
		guide.inspect(run, slot, graph, plan, guide.key, true, guide.offer_index)
		if guide.offer != offer:
			guide.changed = true
			return
		var trial: Dictionary = offer.graph.duplicate(true)
		if offer.keep:
			trial.points = graph.points.duplicate()
			for i in range(trial.points.size(), trial.ids.size()):
				var pos := canvas.place(trial.points, Canvas.PRESETS[i])
				if not pos.is_finite():
					break
				trial.points.append(pos)
		canvas.ensure_positions(trial)
		plan = _plan(run, slot, trial)
		step = Guide.Links.strike(plan, link)
		if step < 0 or W.save_blocker(run, plan) != "":
			guide.clear_offers("此方案暂不可用，请重新选取联动。")
			return
		if drafts[slot] != trial:
			_remember(slot, drafts[slot])
			drafts[slot] = trial
			notice = "已试配「%s」· 仅修改草稿，可撤销" % link[0]
		else:
			notice = "当前草稿与试配方案相同"
		mode = "edit"
		graph = trial
	elif cmd == "locate" and step >= 0:
		mode = "book" if guide.from_book else "edit"
	else:
		return
	overview = false
	_focus(run, graph, plan.steps[step].index)
	guided_link = link[0]


func _book_action(run, cmd: String, n: int, confirmed: bool) -> String:
	var entry := book.current(run)
	if entry.is_empty():
		return "ui"
	if cmd == "copy":
		var copy := _copy(entry.recipe)
		var changed: bool = copy != drafts[slot]
		if changed:
			_remember(slot, drafts[slot])
			drafts[slot] = copy
		mode = "edit"
		_focus(run, copy, copy.ids.size() - 1)
		notice = "已复制到第%s式草稿 · 上阵不变，可撤销" % ORDINAL[slot]
		if not changed:
			notice = "当前草稿与此式相同"
		elif entry.recipe is Array and entry.get("slot", -1) != slot:
			notice = "旧蛊序已转为画布草稿，按连线规则重新推演"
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
	future[slot].clear()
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
	var replace := replacing
	var edge := inserting
	drag = ""
	if not editable or cmd not in ["filter", "page", "detail"]:
		source = -1
		replacing = -1
		inserting = []
	confirming = false
	notice = ""
	if cmd != "delete":
		forge.confirm_id = ""
	match cmd:
		"cancel":
			return "ui"
		"book":
			overview = false
			_open_book(run, book.equipped(run).size() if not run.weave_reserve.is_empty() else 0)
			return "ui"
		"show", "shelf":
			if mode == "book":
				_open_book(run, n if cmd == "show" else n * Book.PER_PAGE)
			return "ui"
		"guide":
			if mode in ["single", "codex"]:
				# These pages have no weave of their own. Show the current
				# canvas and never carry over a single-core selection index.
				mode = "edit"
				graph = _graph(run, editable)
				_focus(run, graph, graph.ids.size() - 1)
			guide.open(run, n, _viewing_book())
			mode = "guide"
			return "ui"
		"inspect", "trial", "variant", "locate", "resume":
			if mode == "guide":
				_guide_action(run, cmd, arg, graph, editable)
			return "ui"
		"edit", "codex", "single", "slot":
			overview = false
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
			guided_link = ""
			return "ui"
		"overview":
			if mode in ["edit", "book"]:
				overview = not overview
				compare_slot = slot
			return "ui"
		"compare":
			if overview:
				compare_slot = clampi(n, 0, W.SLOTS - 1)
			return "ui"
		"library":
			forge.index = clampi(n, 0, maxi(0, run.custom_killer_moves.size() - 1))
			if mode == "single" and not editable:
				selected = -1
			return "ui"
		"pick", "step":
			if n < 0 or n >= graph.ids.size():
				return "ui"
			if start < 0 or not editable or mode != "edit":
				overview = false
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
	var workspace := W.SLOTS if mode == "single" else slot
	var old := forge.snapshot() if mode == "single" else graph.duplicate(true)
	if cmd in ["undo", "redo"]:
		_history_step(run, workspace, old, cmd == "undo")
		return "ui"
	var index := selected
	var ids: Array = graph.ids
	if mode == "edit":
		if cmd == "edge":
			if arg.is_valid_int() and action.get_slice(":", 3).is_valid_int() and [n, extra] in graph.edges and [n, extra] != edge:
				inserting = [n, extra]
			return "ui"
		if cmd == "splice":
			if action.get_slice_count(":") != 5 or not action.get_slice(":", 3).is_valid_int() or not action.get_slice(":", 4).is_valid_int():
				return "ui"
			edge = [extra, int(action.get_slice(":", 4))]
			if edge not in graph.edges or replace >= 0 or start >= 0:
				return "ui"
			cmd = "add"
		if cmd == "remove" and arg.is_empty() and not edge.is_empty():
			if edge not in graph.edges:
				return "ui"
			cmd = "wire"
			n = edge[0]
			extra = edge[1]
	match cmd:
		"add":
			if not W.eligible(run, arg) or W.availability(run, arg) != "" or arg in ids:
				return "ui"
			if replace >= 0 and replace < ids.size():
				if mode == "single" and replace == 0 and (not run.defs.weapons_by_id.has(arg) or run.is_utility_gu(arg)):
					notice = "核心须换入已装配的攻伐蛊"
					return "ui"
				ids[replace] = arg
				index = replace
			elif ids.size() >= W.capacity(run):
				return "ui"
			elif mode == "single":
				if not forge.add(run, arg):
					notice = "请先选攻伐蛊作核心，单核式最多三只辅蛊"
					return "ui"
				canvas.arrange(graph)
				index = ids.size() - 1
			elif not edge.is_empty():
				if edge not in graph.edges:
					return "ui"
				index = ids.size()
				_splice(graph, edge, arg)
			else:
				var wanted: Vector2 = Canvas.PRESETS[ids.size()]
				if action.get_slice_count(":") == 5:
					wanted = canvas.normalized(Vector2(extra, int(action.get_slice(":", 4))))
				var pos := canvas.place(graph.points, wanted)
				index = ids.size()
				ids.append(arg)
				graph.points.append(pos)
				if start >= 0:
					_wire(graph, start, index)
				if not pos.is_finite():
					canvas.arrange(graph)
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
		"replace":
			if replace < 0 and selected >= 0 and selected < ids.size():
				replacing = selected
		"clear":
			if mode == "single":
				forge.clear()
			else:
				drafts[slot] = Graph.draft()
			index = -1
		_:
			if mode == "single":
				var result := forge.handle(self, run, cmd, arg)
				if result == "save":
					# A history entry must never refer to a deleted or renamed move.
					history[workspace].clear()
					future[workspace].clear()
				elif old != forge.snapshot():
					_remember(workspace, old)
					if cmd == "load":
						_focus(run, forge.graph, forge.graph.ids.size() - 1)
				return result
			match cmd:
				"port", "link":
					if n >= 0 and n < ids.size():
						source = n if start != n else -1
						index = n
				"wire":
					_wire(graph, n, extra)
					index = extra
				"reset":
					drafts[slot] = _copy(run.custom_recipes[slot])
					index = drafts[slot].ids.size() - 1
				"suggest":
					if ids.size() > 1:
						return "ui"
					var pair := Planner.suggest(run, slot, "" if ids.is_empty() else ids.front())
					if pair.is_empty():
						notice = "暂无新的试配方案，可换用其他蛊虫或自行连线。"
					else:
						canvas.arrange(pair)
						drafts[slot] = pair
						index = 1 if ids.is_empty() else pair.ids.find(ids.front())
				"complete":
					var result := Planner.complete(run, slot, graph)
					if result.reason != "":
						notice = result.reason
						return "ui"
					drafts[slot] = result.graph
					notice = "已补全 %d 条连线 · 保留原有连线与位置，可撤销" % (result.graph.edges.size() - graph.edges.size())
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
					future[slot].clear()
					_focus(run, drafts[slot], -1)
					notice = "已忘却第%s式，所用蛊虫仍在" % ORDINAL[slot]
					return "save"
	graph = _graph(run, editable)
	if old != (forge.snapshot() if mode == "single" else graph):
		_remember(workspace, old)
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
		if mode == "edit" and replacing < 0 and source < 0 and inserting.is_empty():
			var edge := canvas.edge_at(p, Canvas.DROP_TOLERANCE)
			if not edge.is_empty():
				return "weave:splice:%s:%d:%d" % [arg, edge[0], edge[1]]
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
	if drag != "" and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		return "weave:cancel"
	if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var direction := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
		if mode == "guide" and guide.list_area.has_point(event.position):
			var next := guide.page + direction
			return "weave:guide:%d" % next if next >= 0 and next * Guide.PER_PAGE < guide.entries.size() else ""
		if inventory_area.has_point(event.position):
			if mode == "book":
				var next := book.index / Book.PER_PAGE + direction
				return "weave:shelf:%d" % next if next >= 0 and next * Book.PER_PAGE < book.count(game.run) else ""
			if mode in ["edit", "single"]:
				return "weave:page:%d" % (page + direction)
		return ""
	if mode not in ["edit", "single"]:
		return ""
	if not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and drag != "":
			return _release(event.position, buttons)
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
		if mode == "edit" and not edge.is_empty():
			if event.button_index == MOUSE_BUTTON_RIGHT:
				return "weave:wire:%d:%d" % edge
			if event.button_index == MOUSE_BUTTON_LEFT:
				return "weave:edge:%d:%d" % edge
		return "weave:cancel"
	return ""


func _candidate(run, graph: Dictionary, hover: String, pointer: Vector2) -> Dictionary:
	var edge := inserting
	if drag.begins_with("weave:add:") and canvas.area.has_point(pointer):
		hover = drag.get_slice(":", 2)
		if replacing < 0 and source < 0 and edge.is_empty():
			edge = canvas.edge_at(pointer, Canvas.DROP_TOLERANCE)
	if hover == "" or (replacing < 0 and edge.is_empty()):
		return {}
	var candidate := Graph.copy_recipe(graph)
	if replacing >= 0:
		candidate.ids[replacing] = hover
	elif edge in graph.edges:
		_splice(candidate, edge, hover)
	else:
		return {}
	return {"plan": _plan(run, slot, candidate), "id": hover, "replace": replacing >= 0}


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
		book.draw_empty(ui, th, hits, body, editable, travel_reader)
		return
	if mode == "codex":
		Pages.codex(ui, paint, th, run, hits, r, book_page)
		return
	var graph := _graph(run, editable)
	canvas.ensure_positions(graph)
	var plan := {} if mode == "single" else _visible_plan(run, graph)
	if mode == "guide":
		guide.draw(self, ui, th, run, hits, r, plan, editable)
		return
	Style.footer(ui, th, r, 53)
	Style.plaque(ui, th, info.grow(6), Color(th.c("bg_card"), 0.6), Color(th.c("border_gold"), 0.42))
	for x in [inventory_area.end.x + 13, info.position.x - 13]:
		Style.column_rule(ui, th, x, body.position.y + 7, body.end.y - 6)
	var hover := ""
	if mode == "book":
		book.draw_list(ui, paint, th, run, hits, inventory_area)
		var status := "点选蛊虫，查阅本击的蛊性与联动"
		var width := center.size.x - (160 if editable else 0)
		th.txt_center(ui, "body", Rect2(center.position, Vector2(width, 40)), status, 16, th.c("ink_primary"))
		if editable:
			Style.button(ui, th, hits, "weave:copy", Rect2(center.end.x - 156, center.position.y + 1, 156, 35),
				"复制到%s式草稿" % ORDINAL[slot], true, false, 15)
	else:
		hover = _inventory_list(ui, paint, th, run, hits, graph, editable)
		_toolbar(ui, th, run, hits, graph, center, editable, plan.get("error", "") != "")
	var core_id: String = (str(graph.ids[0]) if not graph.ids.is_empty() else "") if mode == "single" else str(plan.get("core_gu_id", ""))
	canvas.draw(ui, paint, th, run, hits, self, graph, editable and mode != "book", mode == "single", core_id)
	if mode == "single":
		forge.draw(self, ui, th, run, hits, info, r, center, editable)
	else:
		var candidate := _candidate(run, graph, hover, ui.pointer) if mode == "edit" and editable else {}
		if candidate.is_empty():
			Pages.preview(self, ui, th, game, hits, info, center, graph, plan)
		else:
			Pages.change_preview(ui, th, run, info, center, plan, candidate)
		if mode == "book":
			book.draw_footer(self, ui, th, run, hits, r, book.current(run), plan, editable)
		else:
			_footer(ui, th, run, hits, r, plan, editable)


func _header(ui, th, run, hits: Array, r: Rect2, editable: bool) -> void:
	var y := r.position.y
	Style.section(ui, th, r, "杀招推演", "", 24)
	var w := (r.size.x - 648) / W.SLOTS
	for i in W.SLOTS:
		var saved := _copy(run.custom_recipes[i])
		var graph: Dictionary = drafts[i] if editable and not _viewing_book() else saved
		var km := _plan(run, i, graph)
		var label := "%s式  %s" % [ORDINAL[i], km.get("name", "待推演" if graph.ids.is_empty() else "未成招")]
		if graph != saved:
			label += " *"
		elif not graph.ids.is_empty() and not run.can_activate_killer_move(km):
			label += " · 暂停"
		var cell := Rect2(r.position.x + 129 + i * w, y, w - 5, 42)
		Style.tab(ui, th, hits, "weave:slot:%d" % i, cell, Style.fit(th, "bold", label, 16, w - 12), i == slot and mode == "edit", 16)
	var end := r.end.x
	var label := "回画布" if _viewing_book() else "招库 · %d" % book.count(run)
	Style.button(ui, th, hits, "weave:edit" if _viewing_book() else "weave:book", Rect2(end - 514, y + 2, 96, 36),
		Style.fit(th, "bold", label, 15, 90), true, false, 15)
	Style.button(ui, th, hits, "weave:auto", Rect2(end - 410, y + 2, 116, 36), "自动催动 · " + ("开" if run.auto_cast_km else "关"), editable, false, 14)
	for i in 3:
		var key: String = ["single", "guide", "codex"][i]
		var text: String = ["单核式", "联动谱", "传承图鉴"][i]
		var back := "回招库" if mode == "guide" and guide.from_book else "回画布"
		var action := "weave:resume" if mode == "guide" else "weave:edit"
		Style.button(ui, th, hits, action if mode == key else "weave:" + key + ":0",
			Rect2(end - 286 + 98 * i, y + 2, 90, 36), back if mode == key else text, true, false, 15)


func _inventory_list(ui, paint, th, run, hits: Array, graph: Dictionary, editable: bool) -> String:
	var r := inventory_area
	var hover := ""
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
		var enabled: bool = editable and used < 0 and status == "" and (replacing >= 0 or graph.ids.size() < W.capacity(run))
		if mode == "single":
			var core: bool = graph.ids.is_empty() or replacing == 0
			enabled = enabled and (replacing >= 0 or graph.ids.size() < 4) and (not core or run.weapon_role(id) == "attack" and run.defs.weapons_by_id.has(id))
		if enabled and row.has_point(ui.pointer) and (drag == "" or drag == "weave:add:" + id):
			hover = id
		if (used >= 0 and used == selected) or (enabled and row.has_point(ui.pointer)):
			Style.row(ui, th, row, used >= 0 and used == selected, enabled)
		else:
			th.divider(ui, row.position.x + 4, row.end.x - 4, row.end.y, false)
		var p := Vector2(row.position.x + 52, row.get_center().y)
		ui.draw_circle(p - Vector2(27, 0), 21, Color(th.c("border_gold"), 0.13), true, -1, true)
		ui.draw_circle(p - Vector2(27, 0), 21, Color(th.c("border_gold"), 0.55), false, 1, true)
		paint.draw_file(ui, W.definition(run, id).icon, p - Vector2(27, 0), Vector2.ONE * 39, Color(1, 1, 1, 0.50 if used >= 0 or status != "" else 1.0))
		var label := Style.fit(th, "bold", W.gu_name(run, id), 16, r.size.x - 56)
		th.txt(ui, "bold", p - Vector2(0, 2), label, 16, th.c("ink_muted") if used >= 0 or status != "" else th.c("ink_title"))
		var badge := W.badge(run, id)
		if status != "":
			badge = status
		th.txt(ui, "body", p + Vector2(0, 18), badge, 14, th.accent_ink() if status == "" else th.ui_text_color("health"))
		if used >= 0:
			th.txt_right(ui, "bold", Vector2(row.end.x - 5, p.y + 18), "入图 %d" % (used + 1), 13, th.c("ink_muted"))
		elif replacing >= 0 and enabled:
			th.txt_right(ui, "bold", Vector2(row.end.x - 5, p.y + 18), "换入", 13, th.accent_ink())
		elif not inserting.is_empty() and enabled:
			th.txt_right(ui, "bold", Vector2(row.end.x - 5, p.y + 18), "插入", 13, th.accent_ink())
		hits.append({"id": "weave:add:" + id, "rect": row, "enabled": enabled})
	if pool.is_empty():
		th.txt_center(ui, "body", Rect2(r.position + Vector2(0, 58), Vector2(r.size.x, 45)), "暂无此类蛊虫", 16, th.c("ink_muted"))
	Pages.pager(ui, th, hits, "page", r.end - Vector2(34, 36), page, pages)
	return hover


func _toolbar(ui, th, run, hits: Array, graph: Dictionary, r: Rect2, editable: bool, incomplete: bool) -> void:
	var n: int = graph.ids.size()
	var single := mode == "single"
	var workspace := W.SLOTS if single else slot
	var saved: bool = forge.editing_id != "" if single else graph == _copy(run.custom_recipes[slot])
	var clear_label := "另推一式" if saved and n > 0 else "清空"
	var buttons := [
		["suggest", "试配一式", true] if n < 2 else ["complete", "补全连线", incomplete],
		["arrange", "整理", n > 0], ["undo", "撤销", not history[workspace].is_empty()],
		["redo", "重做", not future[workspace].is_empty()],
		["link:%d" % selected, "取消" if source >= 0 else "连线", selected >= 0],
		["replace", "取消" if replacing >= 0 else "换蛊", selected >= 0],
		["remove", "移除", selected >= 0], ["clear", clear_label, n > 0]]
	if single:
		buttons[4] = ["role", "切换用途", selected > 0]
		buttons.pop_front()
	elif not inserting.is_empty():
		buttons[4] = ["cancel", "取消", true]
		buttons[6] = ["remove", "断线", true]
	var w := (r.size.x + 7) / buttons.size()
	for i in buttons.size():
		var b: Array = buttons[i]
		Style.button(ui, th, hits, "weave:" + b[0], Rect2(r.position.x + i * w, r.position.y + 1, w - 7, 35), b[1], editable and b[2], b[1] == "取消", 15)


func _footer(ui, th, run, hits: Array, r: Rect2, plan: Dictionary, editable: bool) -> void:
	var y := r.end.y - 45
	var dirty: bool = editable and drafts[slot] != _copy(run.custom_recipes[slot])
	var blocker := W.save_blocker(run, plan) if dirty else W.requirements_blocker(run, plan)
	var reserved := bool(plan.get("in_reserve", false))
	var can_store: bool = dirty and not plan.get("recorded", false) and W.requirements_blocker(run, plan) == ""
	var text := blocker
	var warning: bool = blocker != "" and not plan.ids.is_empty()
	if not editable:
		text = "行旅中仅可查阅 · 传承图鉴列出所需蛊虫" if travel_reader else "只读查阅 · 波间休整且完成天赋选择后可编辑"
		warning = false
	elif confirming:
		text = "再次点击确认忘却，蛊虫会保留。"
		warning = true
	elif replacing >= 0 and replacing < plan.ids.size():
		text = "从左侧选蛊替换「%s」· 保留位置与连线，Esc 取消" % W.gu_name(run, plan.ids[replacing])
		warning = false
	elif not inserting.is_empty():
		var names := [W.gu_name(run, plan.ids[inserting[0]]), W.gu_name(run, plan.ids[inserting[1]])]
		text = "%s → %s · 从左侧选蛊插入，或点「断线」" % names
		if plan.ids.size() >= W.capacity(run):
			text = "%s → %s · 蛊位已满，可断线或取消" % names
		warning = false
	elif canvas.hint != "":
		text = canvas.hint
		warning = canvas.invalid_wire
	elif source >= 0 and source < plan.ids.size():
		text = "从%s连出 · 选择目标蛊，重复连接可断线，Esc 取消" % W.gu_name(run, plan.ids[source])
		warning = false
	elif notice != "":
		text = notice
	elif plan.ids.is_empty():
		text = "选蛊连线后可存入招库，最多同时上阵三式。"
	elif reserved and blocker == "":
		text = "招库已有此式 · 上阵时沿用备用招的熟练度。"
	elif can_store and blocker != "":
		text += "，可存入招库备用。"
	elif blocker == "":
		if dirty:
			text = "存入招库不占出战位 · 上阵时原招自动转为备用。" if can_store else "保存布局会保留此式的熟练度。"
		else:
			var key: int = run.killer_moves.find_custom(func(m): return m.id == plan.id) + 1
			text = "已收录 · 战斗按 %d 或右键催动" % key if key > 0 else "已收录 · 暂未编入战斗栏"
			if not plan.get("graph", false):
				text += " · 旧蛊序，修改后按画布规则重算"
	var info := "%d / %d  蛊位" % [plan.ids.size(), W.capacity(run)]
	th.txt(ui, "bold", Vector2(r.position.x + 3, y + 27), info, 16, th.accent_ink())
	th.txt(ui, "body", Vector2(r.position.x + 110, y + 27), Style.fit(th, "body", text, 16, r.size.x - 601), 16, th.ui_text_color("health") if warning else th.c("ink_primary"))
	Style.button(ui, th, hits, "weave:reset", Rect2(r.end.x - 472, y + 2, 72, 40), "还原", dirty, false, 16)
	Style.button(ui, th, hits, "weave:forget", Rect2(r.end.x - 390, y + 2, 104, 40),
		"确认忘却" if confirming else "忘却此式", editable and not dirty and not run.custom_recipes[slot].is_empty(), confirming, 16)
	Style.button(ui, th, hits, "weave:store", Rect2(r.end.x - 276, y + 2, 112, 40), "已在招库" if reserved else "存入招库", can_store, false, 17)
	Style.button(ui, th, hits, "weave:save", Rect2(r.end.x - 154, y, 154, 44),
		"保存并上阵" if dirty or plan.ids.is_empty() else "已上阵", dirty and blocker == "", true, 19)
