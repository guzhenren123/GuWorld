extends RefCounted

# Q05 只读规则探针：复制角色，在独立 Arena 中放一个靶。真实行旅不中断、不添敌。
const G = preload("res://tests/growth_rooms_acceptance/qb_grid.gd")
const Arena = preload("res://rules/brotato/arena_sim.gd")
const Adapter = preload("res://rules/growth/combat/arena_adapter.gd")
const Field = preload("res://rules/growth/combat/field.gd")


static func _ray(q, a: Vector2i, b: Vector2i, passable: bool, label: String) -> bool:
	var session = q.ctrl.session
	var s: Dictionary = q.state()
	var view: Dictionary = session._view(s)
	var adapter := Adapter.new()
	adapter.field = Field.new(view, session.ports.services(view))
	adapter.band = 4
	var from := Vector2(a) * 64 + Vector2.ONE * 32
	var to := Vector2(b) * 64 + Vector2.ONE * 32
	var sim := Arena.new(session._restore_actor(s.actor.snapshot()), Arena.Start.RESUME)
	sim.growth_frame = adapter
	sim.enemies.append({"uid": 931, "hp": 10, "max_hp": 10, "radius": 15.0, "pos": to})
	var best := sim._best_aim_target(from, 600.0)
	var nearest := sim._nearest_enemy(from, 600.0)
	var wall: Dictionary = adapter.segment(from, to).wall
	var args := {"from": G.pos(a, 4), "to": G.pos(b, 4), "radius": 12}
	var motion: Dictionary = session.dispatch("A2", "sweep", args)
	var ray: Dictionary = session.dispatch("A2", "trace", args)
	var wanted := 931 if passable else -1
	print("PROBE ", label, " ", a, " -> ", b, " clear=", ray.value.get("clear"),
		" wall=", wall, " best=", best.get("uid"), " nearest=", nearest.get("uid"))
	return q.check(is_same(s, q.state()) and adapter.field.error.is_empty() and ray.ok and motion.ok
		and ray.value.clear == passable and motion.value.hit != passable and wall.is_empty() == passable
		and best.get("uid", -1) == wanted and nearest.get("uid", -1) == wanted
		and (motion.value.pos == args.to if passable else (wall == ray.value.hit_cell and wall == motion.value.cell)),
		"separate A2/A4/Arena targeting " + label)


static func check_map(q, label: String, high: bool, low: bool) -> bool:
	var s: Dictionary = q.state()
	var floor_set := G.tiles(s, "ferry4")
	var west := Vector2i(5, 3)
	var east := Vector2i(54, 3)
	var reached := G.flood(floor_set, west)
	var expected := high or low
	var route: Dictionary = q.ctrl.session.dispatch("A2", "path", {
		"from": G.pos(west, 4), "to": G.pos(east, 4), "radius": 12})
	if not q.check(reached.has(east) == expected and (route.ok if expected else route.code == "blocked"),
			"shore connectivity " + label):
		return false
	for site in ["D4", "E4"]:
		var from := west if site == "D4" else east
		var local := G.flood(floor_set, from)
		var points := [Vector2i(22,13)] if site == "D4" else [Vector2i(37,13), Vector2i(44,8), Vector2i(55,4)]
		for r in s.world.rooms.values():
			if r.site == site:
				points.append(G.pt(r.outside))
		for target in points:
			var result: Dictionary = q.ctrl.session.dispatch("A2", "path", {
				"from": G.pos(from, 4), "to": G.pos(target, 4), "radius": 12})
			if not q.check(local.has(target) and result.ok and not result.value.cells.is_empty(),
					"detour isolated %s %s %s" % [label, site, target]):
				return false
	# 每条捷径只挖一排。未挖的相邻排和船舱侧仍要挡弹、挡人和挡自动索敌。
	for test in [[3, high], [4, false], [9, low], [10, false]]:
		var a := Vector2i(26, test[0])
		var b := Vector2i(34, test[0])
		if not _ray(q, a, b, test[1], label) or not _ray(q, b, a, test[1], label):
			return false
	return _ray(q, Vector2i(50,11), Vector2i(56,11), false, label) \
		and _ray(q, Vector2i(42,8), Vector2i(45,8), true, label)
