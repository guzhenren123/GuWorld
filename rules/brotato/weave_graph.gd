extends RefCounted

# A node is one physical Gu. Its index is stable while dragging. Coordinates
# are normalized to the writable area and never enter combat calculations.
const CUSTOM = preload("res://rules/brotato/custom_km_builder.gd")
const VERSION := 2


static func draft(ids := [], edges := [], points := []) -> Dictionary:
	return {"v": VERSION, "ids": ids.duplicate(), "edges": edges.duplicate(true), "points": points.duplicate()}


static func copy_recipe(recipe: Dictionary) -> Dictionary:
	return draft(recipe.ids, recipe.edges, recipe.points)


# Small, stable topological sort. An empty order on a non-empty graph means
# the new connection would feed a Gu back into itself.
static func order(count: int, edges: Array) -> Array:
	var result := []
	var degree := []
	degree.resize(count)
	degree.fill(0)
	for edge in edges:
		degree[edge[1]] += 1
	while result.size() < count:
		var i := degree.find(0)
		if i == -1:
			return []
		result.append(i)
		degree[i] = -1
		for edge in edges:
			if edge[0] == i:
				degree[edge[1]] -= 1
	return result


static func wire_action(graph: Dictionary, a: int, b: int) -> String:
	if mini(a, b) < 0 or maxi(a, b) >= graph.ids.size() or a == b:
		return "invalid"
	if [a, b] in graph.edges:
		return "disconnect"
	if order(graph.ids.size(), graph.edges + [[a, b]]).is_empty():
		return "cycle"
	return "connect"


static func valid(run, recipe: Dictionary) -> bool:
	if not recipe.get("v") is int or recipe.v != VERSION or not run.WEAVE.valid_ids(run, recipe.get("ids")):
		return false
	var n: int = recipe.ids.size()
	if not recipe.get("edges") is Array or recipe.edges.size() > n * (n - 1) / 2:
		return false
	for i in recipe.edges.size():
		var e: Variant = recipe.edges[i]
		if not e is Array or e.size() != 2 or not e[0] is int or not e[1] is int:
			return false
		if e[0] < 0 or e[0] >= n or e[1] < 0 or e[1] >= n or e[0] == e[1] or recipe.edges.find(e) != i:
			return false
	if not recipe.get("points") is Array or recipe.points.size() not in [0, n]:
		return false
	for p in recipe.points:
		if not p is Vector2 or not p.is_finite() or p.clamp(Vector2.ZERO, Vector2.ONE) != p:
			return false
	return true


static func _union(dest: Array, src: Array) -> void:
	for value in src:
		if value not in dest:
			dest.append(value)


static func component(start: int, edges: Array) -> Array:
	var visited := [start]
	var next := 0
	while next < visited.size():
		var index: int = visited[next]
		next += 1
		for e in edges:
			if e.has(index):
				_union(visited, e)
	return visited


# Dynamic gates are separate from structural errors. Losing a Gu or dropping
# a soul tier suspends a recorded design without destroying it on reload.
static func restriction(run, plan: Dictionary) -> String:
	var cap := CUSTOM.max_aux_count(run, plan.path)
	if cap == 0:
		return "%s尚未入门（熟练度需≥1）" % run.path_name(plan.path)
	if plan.aux_count > cap:
		return "魂魄与%s境界最多容纳 %d 只辅蛊，当前 %d 只" % [run.path_name(plan.path), cap, plan.aux_count]
	if plan.minds > CUSTOM.mind_concurrency(run):
		return "同拍需一心%d用，可用并催蛊合为一线或分拍出手" % plan.minds
	for id in plan.foreign:
		var reason := CUSTOM.cross_path_blocker(run, plan.core_gu_id, id)
		if reason != "":
			return reason
	return ""


static func compile_graph(run, plan: Dictionary, recipe: Dictionary) -> Dictionary:
	var w = run.WEAVE
	if plan.slot < 0 or plan.slot >= w.SLOTS or not valid(run, recipe):
		plan.error = "画布数据无效，不能重复用蛊或连线"
		return plan
	var ids: Array = recipe.ids
	var edges: Array = recipe.edges
	plan.ids = ids.duplicate()
	if ids.size() < 2:
		plan.error = "至少选两种蛊，在蛊虫之间连线"
		return plan
	var sequence := order(ids.size(), edges)
	if sequence.is_empty():
		plan.error = "回路会无限催动，请断开一条连线"
		return plan
	var connected := component(0, edges)
	if connected.size() < ids.size():
		var missing := PackedStringArray()
		for i in ids.size():
			if i not in connected:
				missing.append(str(i + 1))
		plan.error = "第 %s 位未接入首蛊，可点「补全连线」" % "、".join(missing)
		return plan
	var globals := []
	var trigger := ""
	var trap_id := ""
	var roles := []
	for id in ids:
		var kind: String = w.role(run, id)
		roles.append(kind)
		if kind == "常驻":
			globals.append(id)
		if kind == "伏招":
			if trigger != "":
				plan.error = "一式只能设一道伏招"
				return plan
			trigger = w.TRIGGERS[id]
			trap_id = id
	var states := {}
	var operators := {}
	var buff_segments := {}
	for i in sequence:
		var id: String = ids[i]
		var kind: String = roles[i]
		plan.required_gu.append({"gu_id": id, "count": 1})
		# Effects flow along arrows. At a join, union by Gu identity before
		# evaluating natures; e.g. a shared wind Gu is never charged twice.
		var state := {"buffs": [], "parents": [], "ops": [], "beat": 0, "delayed": false}
		var terminal := true
		var front := false
		for e in edges:
			if e[0] == i:
				terminal = false
			if e[1] != i:
				continue
			var src: Dictionary = states[e[0]]
			for key in ["buffs", "parents", "ops"]:
				_union(state[key], src[key])
			state.beat = maxi(state.beat, src.beat)
			state.delayed = state.delayed or src.delayed
			front = front or (not src.delayed and not src.parents.is_empty())
		states[i] = state
		if state.delayed and front:
			plan.error = "伏招两段不能跨接，请断开绕过伏招的连线"
			return plan
		if terminal and kind not in w.ACTIVE and kind != "常驻":
			plan.error = "%s后还需连接出手蛊" % w.gu_name(run, id)
			return plan
		match kind:
			"常驻":
				continue
			"增幅":
				state.buffs.append(id)
				continue
			"伏招":
				if state.parents.is_empty() or not state.ops.is_empty():
					plan.error = "伏招须接在出手之后，催法不能跨段"
					return plan
				plan.arm_delay = (state.beat - 1) * w.BEAT
				state.parents = []
				state.buffs = []
				state.beat = 0
				state.delayed = true
				continue
			"连催", "并催":
				operators[id] = []
				state.ops.append(id)
				continue
		var sources: Array = globals + state.buffs
		for buff in state.buffs:
			if buff_segments.get(buff, state.delayed) != state.delayed:
				plan.error = "增幅不能跨越伏招两段，常驻蛊可加持整式"
				return plan
			buff_segments[buff] = state.delayed
		sources.sort()
		state.parents.sort()
		var step: Dictionary = w.make_step(run, id, sources, state.parents)
		step.index = i
		step.at = state.beat * w.BEAT
		step.trigger = trigger if state.delayed else ""
		step.repeat = false
		step.parallel = false
		step.group = id
		for op in state.ops:
			operators[op].append(step)
			if w.OPERATORS[op] == "连催":
				if step.repeat:
					plan.error = "一次出手只能接一只连催蛊"
					return plan
				step.repeat = true
			else:
				if step.parallel:
					plan.error = "一次出手不能属于两组并催"
					return plan
				step.parallel = true
				step.group = op
		step.helpers = sources + state.ops
		if state.delayed:
			step.helpers.append(trap_id)
		step.aux = step.helpers.size()
		step.graph = true
		plan.steps.append(step)
		# A strike passes its own nature one hop. Buffs continue downstream;
		# repeats and parallel instructions are consumed exactly here.
		state.parents = [id]
		state.ops = []
		state.beat += 1
	for i in roles.size():
		if roles[i] == "增幅" and not buff_segments.has(ids[i]):
			plan.error = "%s没有加持出手蛊" % w.gu_name(run, ids[i])
			return plan
	for op in operators:
		var group: Array = operators[op]
		if w.OPERATORS[op] == "连催":
			if group.size() != 1:
				plan.error = "连催蛊只可连接一次出手"
				return plan
		elif group.size() != 2 or group[0].at != group[1].at or group[0].trigger != group[1].trigger:
			plan.error = "并催蛊需分两线，接到同一拍的两只出手蛊"
			return plan
	if trigger != "" and not plan.steps.any(func(s): return s.trigger != ""):
		plan.error = "伏招后还需一次出手"
		return plan
	plan.steps.sort_custom(func(a, b):
		if a.trigger != b.trigger:
			return a.trigger == ""
		return a.index < b.index if a.at == b.at else a.at < b.at)
	var core: String = ""
	for step in plan.steps:
		if run.defs.weapons_by_id.has(step.gu) and not run.is_utility_gu(step.gu):
			core = step.gu
			break
	if core == "":
		plan.error = "需要一只已装配的攻伐蛊作核心"
		return plan
	w.name_plan(run, plan, trigger)
	plan.graph = true
	plan.is_custom = true
	plan.core_gu_id = core
	plan.path = w.definition(run, core).path
	plan.icon = w.definition(run, core).icon
	plan.aux_count = ids.size() - plan.steps.size()
	plan.foreign = ids.filter(func(id): return CUSTOM.foreign_gu(run, core, id))
	plan.cross_path_count = plan.foreign.size()
	plan.minds = 1
	plan.path_weights = {}
	var groups := {}
	var haste := 0.0
	for step in plan.steps:
		var beat := "%s:%.2f" % [step.trigger, step.at]
		if not groups.has(beat):
			groups[beat] = []
		_union(groups[beat], [step.group])
		plan.minds = maxi(plan.minds, groups[beat].size())
		step.core = core
		var cost := CUSTOM.base_cost(step.aux, plan.cross_path_count)
		if step.parallel:
			cost += 4.0
		step.cost = cost * (1.45 if step.repeat else 1.0) * (1.0 - float(step.effects.get("save", 0.0)))
		plan.essence_cost += step.cost
		# The same discounted payment funds all paths; a fork never creates
		# an extra pool of proficiency, and a joined buff is counted once.
		var unit: float = step.cost / CUSTOM.base_cost(step.aux, 0)
		for gu in [step.gu] + step.helpers:
			var path: String = w.definition(run, gu).path
			var share := CUSTOM.CORE_COST if gu == step.gu else CUSTOM.AUX_COST
			plan.path_weights[path] = plan.path_weights.get(path, 0.0) + unit * share
		if step.trigger == "":
			plan.tail = maxf(plan.tail, step.at + (w.REPEAT_DELAY if step.repeat else 0.0))
		haste = maxf(haste, float(step.effects.get("haste", 0.0)))
		plan.signature.append([step.gu, step.sources, step.parents, step.at, step.repeat, step.parallel, step.trigger, plan.get("arm_delay", 0.0)])
	plan.cooldown = CUSTOM.base_cooldown(ids.size() - 1) * (1.0 - minf(haste, 0.45))
	plan.mastery_casts = 0
	# Use the same identity as the book. Reconnecting an arrow in a different
	# order must not change the projected channel time.
	var saved: Variant = run.custom_recipes[plan.slot]
	if saved is Dictionary and w.recipe_key(saved) == w.recipe_key(recipe):
		plan.mastery_casts = run.weave_mastery[plan.slot]
	return plan
