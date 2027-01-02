extends RefCounted

# Editing aids are pure queries. Only the normal compiler and live gates can
# approve a suggestion; no inventory, combat queue or RNG is touched here.
const W = preload("res://rules/brotato/killer_weave.gd")
const Graph = preload("res://rules/brotato/weave_graph.gd")
const Combat = preload("res://rules/brotato/woven_combat.gd")
const Cast = preload("res://rules/brotato/weapon_and_km.gd")
const Canon = preload("res://rules/brotato/canon_combat.gd")
const Cult = preload("res://rules/brotato/cultivation_v2.gd")
const MAX_TRIES := 96


# Direct hits against one target. Echoes, field pulses, status damage and
# allies depend on the target staying in range and are deliberately excluded.
static func forecast(run, plan: Dictionary, stats: Dictionary, momentum := 1.0) -> Dictionary:
	if plan.error != "" or plan.steps.is_empty():
		return {}
	var front := 0.0
	var rear := 0.0
	var hits := 0
	var links := {}
	var trigger := ""
	var essence := Cult.combat_essence_power(run.cult)
	for step in plan.steps:
		var shot := Combat.resolve(run, step, stats, essence, momentum)
		var damage := float(shot.damage)
		hits += 1
		if step.repeat:
			damage *= 1.0 + W.REPEAT_POWER
			hits += 1
		if step.trigger == "":
			front += damage
		else:
			trigger = step.trigger
			rear += damage
		for link in step.links:
			links[link[0]] = true
	var cost := Cast.killer_move_cost(run.cult, plan)
	var direct := front + rear * W.TRIGGER_POWER
	return {"direct": direct, "timeout": front + rear * W.TIMEOUT_POWER,
		"trigger": trigger, "hits": hits, "links": links.size(), "link_names": links.keys(), "per_essence": direct / cost,
		"cost": cost, "channel": Canon.killer_move_channel_duration(run, plan),
		"cooldown": Cast.killer_move_cooldown(run.cult, plan) + plan.tail}


static func inventory(run) -> Array:
	var ids := {}
	for weapon in run.weapons:
		ids[weapon.id] = true
	for id in run.items:
		if int(run.items[id]) > 0 and W.eligible(run, id):
			ids[id] = true
	return ids.keys()


static func suggest(run, slot: int, seed_id := "") -> Dictionary:
	var options := inventory(run).filter(func(id): return W.availability(run, id) == "")
	var attacks := options.filter(func(id): return W.role(run, id) in W.ACTIVE)
	var helpers := options.filter(func(id): return W.role(run, id) in ["增幅", "并催", "伏招"])
	var fallback := {}
	for core in attacks:
		if not run.defs.weapons_by_id.has(core) or run.is_utility_gu(core):
			continue
		var compatible := options.filter(func(id): return id != core and (not W.CUSTOM.foreign_gu(run, core, id) \
			or W.CUSTOM.cross_path_blocker(run, core, id) == ""))
		var other := compatible.filter(func(id): return id in attacks)
		if seed_id in other:
			other.erase(seed_id)
			other.push_front(seed_id)
		for aux in helpers:
			if other.is_empty():
				break
			if aux not in compatible:
				continue
			var candidates := []
			if W.role(run, aux) == "伏招":
				candidates.append(Graph.draft([core, aux, other[0]], [[0, 1], [1, 2]]))
			else:
				if other.size() >= 2:
					candidates.append(Graph.draft([aux, core, other[0], other[1]], [[0, 1], [0, 2], [1, 3], [2, 3]]))
				candidates.append(Graph.draft([aux, core, other[0]], [[0, 1], [0, 2]]))
			for g in candidates:
				if seed_id != "" and seed_id not in g.ids:
					continue
				if W.save_blocker(run, W.build(run, slot, g)) == "" and not run.has_weave_recipe(g):
					return g
		for aux in compatible:
			if W.role(run, aux) in ["并催", "伏招"]:
				continue
			if seed_id != "" and seed_id not in [core, aux]:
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


# Find the first strikes reached by a helper. Operators are consumed by the
# first strike and cannot cross the boundary between an ambush's two parts.
static func _strikes(ctx: Dictionary, edges: Array, start: int, reverse := false) -> Array:
	var queue := [start]
	var hits := []
	var side := 1 if reverse else 0
	var i := 0
	while i < queue.size():
		for edge in edges:
			if edge[side] != queue[i]:
				continue
			var next: int = edge[1 - side]
			if next in ctx.attacks:
				if next not in hits:
					hits.append(next)
			elif next not in queue and ctx.roles[next] != "伏招":
				queue.append(next)
		i += 1
	return hits


static func _next_edges(ctx: Dictionary, graph: Dictionary) -> Array:
	var choices := []
	# Work backwards along existing wires, so e.g. wind -> repeat only
	# needs the repeat's outgoing wire, not a second wire from wind.
	var order := Graph.order(graph.ids.size(), graph.edges)
	order.reverse()
	for i in order:
		var role: String = ctx.roles[i]
		if role in W.ACTIVE or role == "常驻":
			continue
		if role == "伏招" and _strikes(ctx, graph.edges, i, true).is_empty():
			for a in ctx.attacks:
				choices.append([a, i])
			return choices
		var targets := _strikes(ctx, graph.edges, i)
		if targets.size() < (2 if role == "并催" else 1):
			for a in ctx.attacks:
				if a not in targets:
					choices.append([i, a])
			return choices
	# Attach the next loose component to the first one. Prefer a sequence
	# over a fork so a player with only one mind can still cast the result.
	var linked := Graph.component(ctx.attacks.front(), graph.edges)
	if linked.size() == graph.ids.size():
		return choices
	var outside: Array = ctx.attacks.filter(func(a): return a not in linked)
	if outside.is_empty():
		for i in graph.ids.size():
			if i not in linked:
				outside.append(i)
				break
	var inside: Array = ctx.attacks.filter(func(a): return a in linked)
	inside.reverse()
	for b in outside:
		for a in inside:
			choices.append([a, b])
			choices.append([b, a])
	return choices


static func _search(run, slot: int, graph: Dictionary, ctx: Dictionary) -> Dictionary:
	var key := W.recipe_key(graph)
	if ctx.seen.has(key) or ctx.seen.size() >= MAX_TRIES:
		return {}
	ctx.seen[key] = true
	var choices := _next_edges(ctx, graph)
	if choices.is_empty():
		var plan := W.build(run, slot, graph)
		var reason := W.requirements_blocker(run, plan)
		if reason == "":
			return graph
		if plan.error == "" or ctx.reason == "":
			ctx.reason = reason
		return {}
	for edge in choices:
		if Graph.wire_action(graph, edge[0], edge[1]) != "connect":
			continue
		var next := Graph.draft(graph.ids, graph.edges + [edge], graph.points)
		var result := _search(run, slot, next, ctx)
		if not result.is_empty():
			return result
	return {}


static func complete(run, slot: int, graph: Dictionary) -> Dictionary:
	if slot < 0 or slot >= W.SLOTS or not Graph.valid(run, graph) or graph.ids.size() < 2 \
			or Graph.order(graph.ids.size(), graph.edges).is_empty():
		return {"reason": "请先选两只不同的蛊，连线不能形成回路"}
	var ctx := {"roles": [], "attacks": [], "seen": {}, "reason": ""}
	var core := false
	for i in graph.ids.size():
		var id: String = graph.ids[i]
		var status := W.availability(run, id)
		if status != "":
			return {"reason": W.gu_name(run, id) + " · " + status}
		var role := W.role(run, id)
		ctx.roles.append(role)
		if role in W.ACTIVE:
			ctx.attacks.append(i)
			if run.defs.weapons_by_id.has(id) and not run.is_utility_gu(id):
				core = true
	if not core:
		return {"reason": "请先加入一只已装配的攻伐蛊作核心"}
	if ctx.roles.count("伏招") > 1:
		return {"reason": "一式只能设一道伏招"}
	if "伏招" in ctx.roles and ctx.attacks.size() < 2:
		return {"reason": "伏招前后各需一只出手蛊"}
	if ctx.roles.count("并催") * 2 > ctx.attacks.size():
		return {"reason": "每只并催蛊需要两只同拍出手蛊"}
	var result := _search(run, slot, graph, ctx)
	if result.is_empty():
		return {"reason": ctx.reason if ctx.reason != "" else "现有连线无法自动补全，请断开冲突连线或换蛊"}
	if result.edges.size() == graph.edges.size():
		return {"reason": "连线已完整"}
	result.edges = W.recipe_key(result)[1]
	return {"reason": "", "graph": result}
