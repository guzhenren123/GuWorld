extends RefCounted

# Queries for the link guide. A nature only counts if it reaches the same
# strike as the others. Operators and ambushes never donate their own nature.
const W = preload("res://rules/brotato/killer_weave.gd")
const Graph = preload("res://rules/brotato/weave_graph.gd")
const Planner = preload("res://rules/brotato/weave_planner.gd")
const MAX_OFFERS := 3


static func catalog() -> Dictionary:
	var entries := {"同道": W.SAME_PATH, "同蛊性": W.SAME_NATURE}
	entries.merge(W.TRIADS)
	entries.merge(W.LINKS)
	return entries


static func strike(plan: Dictionary, link: Array) -> int:
	if plan.error == "":
		return plan.steps.find_custom(func(step): return link in step.links)
	return -1


static func _contributes(run, id: String) -> bool:
	if not W.eligible(run, id):
		return false
	var role := W.role(run, id)
	return role in W.ACTIVE or role in ["常驻", "增幅"]


static func pool(run, preferred: Array) -> Dictionary:
	var options := {"cores": [], "paths": {}, "natures": {}}
	var ids := Planner.inventory(run)
	# Stable order within both groups, including across repeated previews.
	for id in preferred + ids.filter(func(gu): return gu not in preferred):
		if not _contributes(run, id) or W.availability(run, id) != "":
			continue
		if W.role(run, id) in W.ACTIVE and run.defs.weapons_by_id.has(id) and not run.is_utility_gu(id):
			options.cores.append(id)
		var path: String = W.definition(run, id).path
		options.paths.get_or_add(path, []).append(id)
		options.natures.get_or_add(W.nature(run, id), []).append(id)
	return options


static func missing(options: Dictionary, key: String) -> String:
	if key in ["同道", "同蛊性"]:
		var groups: Dictionary = options.paths if key == "同道" else options.natures
		return "" if groups.values().any(func(ids): return ids.size() > 1) else "缺" + key
	var absent := ""
	for tag in key:
		if not options.natures.has(tag):
			absent += tag
	return "" if absent.is_empty() else "缺" + absent


# Show one concrete example per required nature. Keep these separate from
# the planner's usable pool: a dormant or missing Gu is only a shopping hint.
static func examples(run, options: Dictionary, key: String) -> Array:
	if key in ["同道", "同蛊性"] or (not W.LINKS.has(key) and not W.TRIADS.has(key)):
		return []
	var choices: Array = Planner.inventory(run) + run.defs.items_by_id.keys() + run.defs.weapons_by_id.keys()
	var ids := []
	for tag in key:
		if options.natures.has(tag):
			ids.append(options.natures[tag].front())
			continue
		for id in choices:
			if W.nature(run, id) == tag and _contributes(run, id):
				ids.append(id)
				break
	return ids


# Feed all contributors to one strike. Sequence the active Gu as well as
# joining their arrows so even a three-attack example needs only one mind.
static func _example(run, core: String, contributors: Array) -> Dictionary:
	var hits := [core]
	var helpers := []
	for id in contributors:
		if id == core:
			continue
		if W.role(run, id) in W.ACTIVE:
			hits.append(id)
		else:
			helpers.append(id)
	var result := Graph.draft(helpers + hits)
	var last: int = result.ids.size() - 1
	for i in last:
		if i >= helpers.size() and i + 1 < last:
			result.edges.append([i, i + 1])
		result.edges.append([i, last])
	return result


# Try adding only the missing nodes and wires. Layout is filled in by the
# editor after the player accepts; the input draft is never mutated.
static func _extend(base: Dictionary, example: Dictionary, cap: int) -> Dictionary:
	if base.ids.is_empty():
		return {}
	var graph := Graph.draft(base.ids, base.edges)
	var indices := []
	for id in example.ids:
		if id not in graph.ids:
			if graph.ids.size() >= cap:
				return {}
			graph.ids.append(id)
		indices.append(graph.ids.find(id))
	for edge in example.edges:
		var wire := [indices[edge[0]], indices[edge[1]]]
		if wire not in graph.edges:
			graph.edges.append(wire)
	# A player may have picked extra Gu before wiring them. Feed the end
	# of each loose branch into the target strike, leaving existing wires alone.
	var target: int = indices.back()
	var connected := Graph.component(target, graph.edges)
	for i in base.ids.size():
		if i in connected or graph.edges.any(func(e): return e[0] == i):
			continue
		graph.edges.append([i, target])
		connected.append_array(Graph.component(i, base.edges))
	if graph.edges.size() == base.edges.size():
		return {}
	graph.edges = W.recipe_key(graph)[1]
	return graph


static func _consider(run, ctx: Dictionary, graph: Dictionary, keep: bool) -> void:
	var plan := W.build(run, ctx.slot, graph)
	var reason := W.save_blocker(run, plan)
	if reason != "":
		if not keep and ctx.reason == "":
			ctx.reason = reason
		return
	# Different wiring or contributor order can still compile to the same
	# strikes. Keep a single copy, preferring the player's existing arrows.
	if ctx.kept.has(plan.signature) or (not keep and ctx.fresh.has(plan.signature)):
		return
	var step := strike(plan, ctx.link)
	if step < 0:
		return
	var offer := {"graph": graph, "step": step, "keep": keep}
	if keep:
		ctx.fresh.erase(plan.signature)
		ctx.kept[plan.signature] = offer
	else:
		ctx.fresh[plan.signature] = offer


static func _finished(ctx: Dictionary) -> bool:
	return ctx.tries >= Planner.MAX_TRIES or ctx.kept.size() >= MAX_OFFERS \
		or (ctx.base.ids.is_empty() and ctx.fresh.size() >= MAX_OFFERS)


static func _search(run, ctx: Dictionary, groups: Array, picked: Array) -> void:
	if picked.size() < groups.size():
		for id in groups[picked.size()]:
			if _finished(ctx):
				break
			if id not in picked:
				_search(run, ctx, groups, picked + [id])
		return
	# A contributing core saves a Gu slot. If it cannot lead this recipe,
	# another trained attack Gu can still carry the required natures.
	var cores: Array = ctx.cores.filter(func(id): return id in picked)
	cores.append_array(ctx.cores.filter(func(id): return id not in picked))
	for core in cores:
		if _finished(ctx):
			break
		ctx.tries += 1
		var example := _example(run, core, picked)
		var extended := _extend(ctx.base, example, W.capacity(run))
		if not extended.is_empty():
			_consider(run, ctx, extended, true)
		if ctx.kept.size() + ctx.fresh.size() < MAX_OFFERS:
			_consider(run, ctx, example, false)


static func suggest(run, slot: int, graph: Dictionary, key: String) -> Dictionary:
	var entries := catalog()
	if not entries.has(key) or slot < 0 or slot >= W.SLOTS or not Graph.valid(run, graph) \
			or (not graph.ids.is_empty() and Graph.order(graph.ids.size(), graph.edges).is_empty()):
		return {"reason": "请先检查画布或联动条目"}
	var options := pool(run, graph.ids)
	var gap := missing(options, key)
	if gap != "":
		if key in ["同道", "同蛊性"]:
			var shared := "流派相同" if key == "同道" else "蛊性相同"
			return {"reason": "需两只%s的不同蛊虫参与同一击，催法和伏招不传性" % shared}
		return {"reason": gap + " · 需能在同一击传性或加持的蛊虫，催法和伏招不传性"}
	if options.cores.is_empty():
		return {"reason": "请先装配一只可用的攻伐蛊作核心"}
	var ctx := {"base": graph, "slot": slot, "link": entries[key], "cores": options.cores,
		"tries": 0, "reason": "", "kept": {}, "fresh": {}}
	if key in ["同道", "同蛊性"]:
		var groups: Dictionary = options.paths if key == "同道" else options.natures
		for ids in groups.values():
			if ids.size() > 1:
				_search(run, ctx, [ids, ids], [])
				if _finished(ctx):
					break
	else:
		var groups := []
		for tag in key:
			groups.append(options.natures[tag])
		_search(run, ctx, groups, [])
	var offers: Array = ctx.kept.values() + ctx.fresh.values()
	if not offers.is_empty():
		return {"reason": "", "offers": offers.slice(0, MAX_OFFERS)}
	return {"reason": ctx.reason if ctx.reason != "" else "暂无可用试配，请调整蛊虫或手动连线"}
