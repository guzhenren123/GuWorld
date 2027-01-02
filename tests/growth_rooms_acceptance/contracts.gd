extends RefCounted

const E = preload("res://tests/growth_rooms_acceptance/expected.gd")
const F = preload("res://tests/growth_rooms_fixtures.gd")
const Session = preload("res://rules/growth/integration/session.gd")


# X0 是可复现输入；直接检查数据与在这些输入上调用真实端口分别记账。
static func run(q, defs) -> void:
	var well := F.sample("well", defs)
	var outside := F.sample("outside", defs)
	var gap := F.sample("gap", defs)
	var fork := F.sample("fork", defs)
	q.check(well.meta.seed == 0 and well.meta.start_arena_id == "qingmao" and well.meta.generator_version == 2
		and well.nav.pos == E.foot(E.WELL) and well.frame.waypoint == E.cell(E.TURN)
		and E.geometry(well.world, E.FIRST) and E.choices(well.frame, [E.FIRST]), "Q01 X0 well / east turn")
	q.check(outside.nav.pos == E.foot(E.ROOMS[E.FIRST].outside)
		and outside.frame.interactable_gate_id == E.FIRST + ":gate", "Q01 X0 outside")
	q.check(E.opening(F.sample("opening", defs), E.FIRST), "Q02 X0 opening 4+6")
	q.check(gap.combat.status == "active" and gap.combat.entities.is_empty() and gap.combat.spawn.left == 6
		and gap.rooms.trail == [] and gap.rooms.picked == E.FIRST and gap.frame.settlement.is_empty(),
		"Q02 X0 gap 0+6")
	q.check(fork.rooms.trail == [E.FIRST] and fork.rooms.picked == "" and fork.frame.settlement.net_gold == 0
		and fork.frame.settlement.xp == 50 and fork.journal.ground.size() == 8
		and E.geometry(fork.world, E.RELIC) and E.geometry(fork.world, E.MINE)
		and E.choices(fork.frame, [E.RELIC, E.MINE]), "Q03 X0 fork a/b treasure / ore")
	q.check(E.opening(F.sample("mine", defs), E.MINE), "Q03 X0 mine 4+7")

	for test in [["Q01", "well", well], ["Q01", "outside", outside], ["Q02", "gap", gap], ["Q03", "fork", fork]]:
		var sample: Dictionary = test[2]
		var session := _load(defs, q.folder + "X0-" + test[1] + "/", sample)
		var reply := session.dispatch("RM", "inspect")
		var frame: Dictionary = reply.value
		var label := "%s controlled %s RM.inspect" % [test[0], test[1]]
		if not q.check(reply.ok, label + " -> " + reply.code):
			continue
		q.check(frame.get("revision") == sample.rooms.revision
			and frame.get("depth") == sample.rooms.trail.size() + 1, label + " revision/depth")
		match test[1]:
			"well":
				q.check(E.choices(frame, [E.FIRST]) and frame.get("waypoint") == E.cell(E.TURN), label + " first turn")
			"outside":
				q.check(frame.get("interactable_gate_id") == E.FIRST + ":gate"
					and E.text(frame, ["向西走入"]), label + " first door direction")
			"gap":
				_gap(q, session)
				_occupied(q, _load(defs, q.folder + "X0-occupied/", sample))
			"fork":
				q.check(E.choices(frame, [E.RELIC, E.MINE]), label + " ordered choices + subsidies")


static func _load(defs, folder: String, sample: Dictionary) -> Session:
	var session := Session.new(defs, folder)
	session.state = sample.save.duplicate()
	session.state.world = sample.world
	session.state.actor = F.actor_copy(defs, sample.actor)
	return session


static func _closed(session: Session, start: Dictionary) -> bool:
	var s := session.state
	var door := session.dispatch("A2", "sweep", {"from": E.foot(Vector2i(12, 12)),
		"to": E.foot(Vector2i(14, 12)), "radius": 12})
	return s.combat.status == "active" and s.combat.entities.is_empty() and s.combat.spawn.left == 6 \
		and s.combat.spawn.cursor == 4 and s.combat.spawn.rng_state == start.combat.spawn.rng_state \
		and s.rooms == start.rooms and s.rooms.trail.is_empty() and s.rooms.picked == E.FIRST \
		and s.journal.get("settlement", {}).is_empty() and E.ledger(s) == E.ledger(start) \
		and not s.journal.events.has(s.combat.encounter_id + ":won") and door.ok and door.value.get("hit") == true


static func _gap(q, session: Session) -> void:
	# 由 X0 提供首批已死的状态；一次合法原地移动只经过事务提交，不推进战斗时钟。
	var start := session.state
	var before: Dictionary = session.state.actor.snapshot()
	var result := session.dispatch("A8", "move", {"to": session.state.nav.pos, "radius": 12})
	var s := session.state
	q.check(result.ok and _closed(session, start) and s.combat.spawn.acc == 0.0
		and s.actor.snapshot() == before and s.combat.cleared_nests.is_empty()
		and not result.events.any(func(e): return e.type == "encounter.finished"), "Q02 gap: no early win/payment " + result.code)
	for i in 31:
		result = session.step()
		if not q.check(result.ok and _closed(session, start), "Q02 gap closed tick %d: %s" % [i + 1, result.code]):
			return
	result = session.step()
	s = session.state
	q.check(result.ok and s.combat.status == "active" and s.combat.entities.size() == 1
		and s.combat.spawn.left == 5 and s.combat.spawn.cursor == 5 and s.rooms == start.rooms,
		"Q02 gap step 32: first reinforcement " + result.code)
	print("CONTROL gap seed=0 gate=c1.r01.a:gate attempt=1 ticks=0..31 closed; tick=32 ",
		s.combat.entities.size(), "+", s.combat.spawn.left)


static func _occupied(q, session: Session) -> void:
	# 故障注入仅作用于 X0 gap 的测试副本：保留原刷怪位 (3,12)，玩家用真实 A8 占住它。
	# 空场、待出数、人物与进度全部沿用 X0。释放后必须真的刷出，防止“永不补怪”误过。
	var point := Vector2i(3, 12)
	var world: Dictionary = session.state.world.duplicate(true)
	if not q.check(E.cell(point) in world.rooms[E.FIRST].spawn_cells, "Q02 occupied: X0 spawn point"):
		return
	world.rooms[E.FIRST].spawn_cells = [E.cell(point)]
	F.Ports.freeze(world)
	session.state.world = world
	var start := session.state
	var occupied := session.dispatch("A8", "move", {"to": E.foot(point), "radius": 12})
	if not q.check(occupied.ok and session.state.nav.pos == E.foot(point), "Q02 occupy using A8: " + occupied.code):
		return
	for i in 45:
		var tick := session.step()
		if not q.check(tick.ok and _closed(session, start) and session.state.nav.pos == E.foot(point),
				"Q02 occupied tick %d: %s" % [i + 1, tick.code]):
			return
	q.check(session.state.combat.spawn.acc >= 0.52, "Q02 occupied: due time has passed")
	var released := session.dispatch("A8", "move", {"to": start.nav.pos, "radius": 12})
	if not q.check(released.ok and session.state.nav.pos == start.nav.pos and _closed(session, start),
			"Q02 vacate without ticking combat"):
		return
	var retry := session.step()
	var c: Dictionary = session.state.combat
	q.check(retry.ok and c.entities.size() == 1 and c.entities[0].pos == E.foot(point)
		and c.spawn.left == 5 and c.spawn.cursor == 5 and c.status == "active" and session.state.rooms == start.rooms,
		"Q02 occupied -> vacated: one reinforcement, no lost quota")
	print("CONTROL occupied seed=0 gate=c1.r01.a:gate attempt=1 (3,12) ticks=45; released ",
		c.entities.size(), "+", c.spawn.left)
