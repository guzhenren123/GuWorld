extends SceneTree

const F = preload("res://tests/growth_rooms_fixtures.gd")
const Ports = preload("res://rules/growth/integration/ports.gd")
const RM = preload("res://rules/growth/rooms/port.gd")
const Gates = preload("res://rules/growth/rooms/gates.gd")
const Guidance = preload("res://rules/growth/rooms/guidance.gd")
const Route = preload("res://rules/growth/rooms/route.gd")
const Grid = preload("res://rules/growth/travel/grid.gd")
const Session = preload("res://rules/growth/integration/session.gd")
const Terrain = preload("res://rules/growth/terrain/port.gd")
const Field = preload("res://rules/growth/combat/field.gd")
const RADIUS := 12.0
const SITES := ["D3", "D3", "D4", "D4", "D5", "E5", "E4", "E4", "E3", "D3"]
const CROSSINGS := ["well_up_surface", "drop_d4", "rise_e4_river", "bank_up"]
const PLANS := {0: "abbaabaaaa", 17: "abaaaaaaaa"}

var ports := Ports.new()
var defs := F.Catalog.new()
var samples := {}
var checks := 0
var failures := 0
var context := ""
var coverage := {}
var services_tested := {}
var upgrades_tested := {}


# 只干扰 X 的两段过门扫掠；脚点定位、射线、寻路、普通移动仍用实际规则。
class InterruptedSweep:
	var fail_at: int
	var steps := []

	func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
		if op == "sweep" and state.has("gate_pass"):
			steps.append(args.to)
			if steps.size() == fail_at:
				# A2 的成功回执也可能有碰撞，或未走足全程。
				return Ports.result("ok", {"hit": fail_at == 1, "pos": args.to if fail_at == 1 else args.from})
		return Terrain.resolve(op, state, args)


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL R3: ", context, " ", label)
	return ok


func _inspect(state: Dictionary, focus := "") -> Dictionary:
	var args := {} if focus.is_empty() else {"preview_gate_id": focus + ":gate"}
	var reply := ports.invoke("RM", "inspect", state, args, "")
	check(reply.ok and reply.patch.is_empty() and reply.events.is_empty(), "inspect is a query: " + reply.code)
	return reply.value


func _enter(state: Dictionary, id: String, command: String) -> Dictionary:
	return ports.invoke("RM", "enter", state, {"gate_id": id + ":gate",
		"expected_revision": state.rooms.revision}, command)


func _move(state: Dictionary, cell: Dictionary) -> Dictionary:
	var pos := Grid.center(state.world, cell)
	var move := ports.invoke("A8", "move", state, {"to": pos, "radius": RADIUS}, "walk")
	if not check(move.ok and not move.value.hit and move.value.pos == pos, "move to " + Grid.cell_key(cell)):
		return state
	return state.merged(move.patch, true)


# 在只读副本上按 X 的约定分两次调用 A8，绝不直接赋脚点。只合并成功的候选。
func _through(state: Dictionary, selection: Dictionary) -> Dictionary:
	var room: Dictionary = state.world.rooms[selection.value.room_id]
	var next := state.merged(selection.patch, true)
	check(selection.patch.keys() == ["rooms"] and selection.events.is_empty(), "RM owns only rooms")
	for cell in [room.outside, room.inside]:
		var view := next.merged({"gate_pass": room.gate_id})
		Ports.freeze(view)
		var to := Grid.center(view.world, cell)
		var step := ports.invoke("A8", "move", view, {"to": to, "radius": RADIUS}, "pass")
		if not check(step.ok and not step.value.hit and step.value.pos == to and step.events.is_empty(),
				"%s: swept to %s without link" % [room.id, Grid.cell_key(cell)]):
			return state
		next = next.merged(step.patch, true)
	check(next.nav.pos == F.center(room.inside) and next.nav.site == "D3"
		and next.nav.seen.has(Grid.cell_key(room.gate)) and not next.has("gate_pass"), room.id + " exact landing")
	check(not Gates.surface(next, room.gate_id).walkable and next.terrain == state.terrain,
		"pass expired before A4.start")
	return next


func _frames() -> void:
	for stage in F.STAGES:
		var state: Dictionary = samples[stage]
		var actual := _inspect(state)
		for key in ["revision", "depth", "choices", "interactable_gate_id", "waypoint"]:
			check(actual.get(key) == state.frame[key], "%s %s actual=%s" % [stage, key, actual.get(key)])
	check(RM.initial_state() == samples.well.rooms, "initial room block")
	check(_inspect(samples.well).hint == "第一房 · 妖兽蛊窟　沿山路往东", "well sign")
	check(_inspect(samples.outside).hint == "妖兽蛊窟　10 敌 · 猎兽拾元石　向西走入", "first door sign")
	check(_inspect(samples.opening).hint == "在场 4 · 待出 6" and _inspect(samples.gap).hint == "增援将至",
		"no direction during combat or a quiet interval")
	var fork := _inspect(samples.fork)
	check(fork.lines == ["出门正对面：宝匣 开宝匣取蛊材", "沿廊向南：元矿 寻矿脉采元石"]
		and fork.target == F.cell(14, 12), "both prices; first leave the cleared room")
	print("R3 well=", _inspect(samples.well).waypoint, " fork=", fork.lines)


func _door(state: Dictionary, id: String, mode: String) -> void:
	var room: Dictionary = state.world.rooms[id]
	var label := id + " " + mode
	var open := mode in ["passing", "cleared"]
	var query := ports.invoke("A2", "query", state, {"cell": room.gate}, "")
	check(query.ok and query.value.gate_state == mode and query.value.walkable == open
		and query.value.opaque != open and not query.value.destructible, label + " surface")
	# 已清或临时放行也只改变通行性。确认拒绝原因是门格保护，而非距离或材质。
	for op in ["dig", "bridge"]:
		var change := {"cells": [room.gate], "from": F.center(room.outside)}
		if op == "bridge":
			change.mode = "temporary"
		var edit := ports.invoke("A2", op, state, change, "gate-" + op)
		check(edit.code == "blocked" and edit.value.get("reason") == "protected"
			and edit.patch.is_empty() and edit.events.is_empty(), label + " protected from " + op)
	var field := Field.new(state, ports.services(state))
	for ends in [[room.outside, room.inside], [room.inside, room.outside]]:
		var args := {"from": F.center(ends[0]), "to": F.center(ends[1]), "radius": RADIUS}
		var path := ports.invoke("A2", "path", state, args, "")
		var ray := ports.invoke("A2", "trace", state, args, "")
		var sweep := ports.invoke("A2", "sweep", state, args, "")
		check(path.ok and path.value.get("cells") == [ends[0], room.gate, ends[1]] if open else path.code == "blocked",
			label + " path")
		check(ray.ok and ray.value.clear == open and (open or ray.value.hit_cell == room.gate), label + " trace")
		check(sweep.ok and sweep.value.hit != open and (sweep.value.pos == args.to if open
			else sweep.value.cell == room.gate and sweep.value.pos != args.to), label + " sweep")
		if mode != "passing":
			var shot := field.segment(args.from, args.to)
			check(field.error.is_empty() and (shot.wall.is_empty() and shot.to == args.to if open
				else shot.wall == room.gate and shot.to != args.to), label + " A4 projectile")


func _requests() -> void:
	var requests := F.requests()
	for name in ["first", "mine", "duplicate", "stale", "blocked", "retry"]:
		var req: Dictionary = requests[name]
		var stage: String = {"first": "outside", "mine": "mine_outside", "retry": "retry_outside"}.get(name, "mine")
		var state: Dictionary = samples[stage]
		var before: Dictionary = state.save.duplicate(true)
		var reply := ports.invoke(req.target, req.op, state, req.args, req.command_id)
		check(reply == req.reply, "X0 " + name + ": " + str(reply))
		if req.reply.ok and name != "duplicate":
			var after: String = {"first": "opening", "mine": "mine", "retry": "retry"}[name]
			check(reply.patch == {"rooms": samples[after].rooms}, "X0 " + name + " progress")
		else:
			check(reply.patch.is_empty() and reply.events.is_empty(), name + " no effects")
		check(state.save == before, name + " preserves prior state and command ledger")
	var wrong: Dictionary = requests.duplicate.args.merged({"character_id": "other",
		"command_id": requests.duplicate.command_id}, true)
	check(RM.resolve("enter", samples.mine, wrong).code == "stale", "role before duplicate before revision")
	check(_enter(samples.well, F.FIRST, "x0-first").code == "blocked"
		and _enter(samples.outside, F.FIRST, "x0-first").ok, "rejected command reusable at the door")
	check(_enter(samples.outside, F.MINE, "future").code == "blocked"
		and _enter(samples.mine_outside, F.RELIC, "other").code == "blocked"
		and _enter(samples.mine_outside, "unknown", "absent").code == "blocked", "wrong or future door")
	var service := ports.invoke("RM", "service", samples.fork, {"room_id": F.FIRST, "option_id": "free",
		"expected_revision": 2}, "invalid-service")
	check(service.code == "blocked" and service.patch.is_empty(), "combat room offers no service")
	var args: Dictionary = requests.first.args.merged({"command_id": "shadow",
		"services": ports.services(samples.outside)})
	args.services["A2.trace"] = func(q):
		check(q.from == samples.outside.nav.pos and q.to == F.center(F.cell(14, 12)), "trace ends OUTSIDE")
		return Ports.result("ok", {"clear": false})
	check(RM.resolve("enter", samples.outside, args).code == "blocked"
		and RM.resolve("inspect", samples.outside, args).value.interactable_gate_id == "", "confirmation needs clear ray")


func _first() -> void:
	var well: Dictionary = samples.well
	_door(well, F.FIRST, "candidate")
	_door(well, F.RELIC, "locked")
	var road := _move(well, F.cell(14, 3))
	check(_inspect(road).waypoint == F.cell(14, 12), "turn south after nine steps")
	var outside := _move(road, F.cell(14, 12))
	var room: Dictionary = well.world.rooms[F.FIRST]
	var force := {"to": F.center(room.inside), "radius": RADIUS, "gate_pass": room.gate_id}
	var dash := ports.invoke("A8", "move", outside, force, "dash")
	if not check(dash.ok and dash.value.hit and dash.value.pos != force.to
			and dash.value.auto_enter_room_id == room.id and dash.events.size() == 1
			and dash.events[0].type == "room.enter_requested" and dash.events[0].payload.room_id == room.id,
			"A8 requests entry at the first contact and leaves crossing to X"):
		return
	var wall := outside.merged(dash.patch, true)
	check(wall.nav.pos != outside.nav.pos and wall.nav.pos.x > 14 * 64 and wall.nav.pos.x < outside.nav.pos.x
		and _inspect(wall).interactable_gate_id == room.gate_id, "off-center contact can confirm")
	check(not wall.nav.seen.has(Grid.cell_key(room.gate)) and wall.rooms == well.rooms, "no progress by contact")
	for delta in [Vector2.ZERO, Vector2.DOWN * 24, Vector2.RIGHT * 10, Vector2(-1, 9)]:
		var pos: Dictionary = wall.nav.pos.duplicate()
		pos.x += delta.x
		pos.y += delta.y
		var brush := ports.invoke("A8", "move", wall, {"to": pos, "radius": RADIUS}, "pass-by")
		check(brush.ok and brush.events.is_empty() and not brush.value.has("auto_enter_room_id"),
			"idle, passing, backing away and grazing the door never pick it: " + str(delta))
	var flush := ports.invoke("A8", "move", wall, force, "flush")
	check(flush.ok and flush.value.pos == wall.nav.pos and flush.value.get("auto_enter_room_id") == room.id,
		"walking inward from a saved contact still works")
	var diagonal := ports.invoke("A8", "move", outside, {"to": {"band": 3, "x": 900, "y": 828},
		"radius": RADIUS}, "diagonal")
	check(diagonal.ok and diagonal.value.get("auto_enter_room_id") == room.id, "diagonal approach")
	var selected := _enter(wall, F.FIRST, "x0-first")
	if not check(selected.ok, "first entry after dash"):
		return
	var view := wall.merged(selected.patch, true).merged({"gate_pass": room.gate_id})
	Ports.freeze(view)
	_door(view, F.FIRST, "passing")
	check(ports.invoke("A8", "move", view, force, "skip").code == "blocked", "must align before crossing")
	var inside := _through(wall, selected)
	check(inside.nav.pos == {"band": 3, "x": 800.0, "y": 800.0}, "first landing (800,800)")
	_door(samples.opening, F.FIRST, "active")
	_door(samples.gap, F.FIRST, "active")
	var attempt := {"expected_revision": 1, "room_id": F.FIRST, "encounter_id": samples.gap.combat.encounter_id}
	check(ports.invoke("RM", "settle", samples.gap, attempt, "empty").code == "blocked", "gap cannot settle")
	var receipt := inside.merged({"combat": samples.fork.combat}, true)
	var won := ports.invoke("RM", "settle", receipt, attempt, "settle-first")
	check(won.ok and won.patch == {"rooms": samples.fork.rooms}, "first A4 receipt clears once")
	var cleared := receipt.merged(won.patch, true)
	_door(cleared, F.FIRST, "cleared")
	var back := _move(cleared, room.outside)
	check(_enter(back, F.FIRST, "again").code == "blocked" and back.rooms.attempts[F.FIRST] == 1, "no respawn")
	print("R3 contact=", wall.nav.pos, " inside=", inside.nav.pos, " cleared=", back.rooms.trail)


func _branch(id: String) -> void:
	var fork := _move(samples.fork, F.cell(14, 12))
	var room: Dictionary = fork.world.rooms[id]
	var other: String = F.MINE if id == F.RELIC else F.RELIC
	var seen: Dictionary = fork.nav.seen.duplicate()
	var route := _inspect(fork, id)
	check(route.target == room.outside and route.waypoint == room.outside
		and route.distance == (2 if id == F.RELIC else 13), "preview " + id)
	check(_inspect(fork, other).choices == route.choices and fork.nav.seen == seen
		and fork.rooms == samples.fork.rooms, "preview never chooses or discovers")
	var outside := _move(fork, room.outside)
	var req: Dictionary = F.requests()["relic" if id == F.RELIC else "mine"]
	var selected := ports.invoke(req.target, req.op, outside, req.args, req.command_id)
	if not check(selected.ok and selected == req.reply, "X0 choose " + id + ": " + str(selected)):
		return
	var pending := outside.merged(selected.patch, true)
	var view := pending.merged({"gate_pass": room.gate_id})
	Ports.freeze(view)
	_door(view, id, "passing")
	_door(view, other, "locked")
	check(Gates.status(view, F.FIRST + ":gate") == "cleared", "passing keeps the cleared exit open")
	var wrong := pending.merged({"gate_pass": other + ":gate"})
	Ports.freeze(wrong)
	var step := ports.invoke("A8", "move", wrong, {"to": F.center(room.inside), "radius": RADIUS}, "wrong-pass")
	check(not Gates.surface(wrong, room.gate_id).walkable and not Gates.surface(wrong, other + ":gate").walkable
		and step.code == "blocked" and step.patch.is_empty(), "mismatched pass opens neither branch: " + id)
	var inside := _through(outside, selected)
	_door(inside, other, "locked")
	check(inside.rooms.trail == [F.FIRST] and inside.rooms.picked == id and Gates.candidates(inside) == [id],
		"only the selected candidate remains")
	# Controlled A4 receipt for this branch; no actor, loot or combat simulation in the gate test.
	var combat: Dictionary = inside.combat.duplicate(true)
	var encounter: String = selected.value.encounter_id
	combat.merge({"room_id": id, "nest_id": id, "encounter_id": encounter, "status": "won"}, true)
	combat.resolved_ids[encounter] = "won"
	combat.cleared_nests[id] = encounter
	var receipt := inside.merged({"combat": combat}, true)
	var won := ports.invoke("RM", "settle", receipt, {"expected_revision": 3, "room_id": id,
		"encounter_id": encounter}, "settle-" + id)
	if not check(won.ok and won.patch.rooms.trail == [F.FIRST, id] and won.patch.rooms.revision == 4, "settle " + id):
		return
	var cleared := receipt.merged(won.patch, true)
	_door(cleared, id, "cleared")
	_door(cleared, other, "locked")
	check(_inspect(cleared).waypoint == room.outside, "exit cleared branch")
	var back := _move(cleared, room.outside)
	var sign := _inspect(back)
	var steps := 20 if id == F.RELIC else 31
	check(sign.exit_id == "well_up_surface" and sign.target == F.cell(5, 3) and sign.distance == steps + 1
		and sign.hint == "第三房 · 石林秘洞　回井边下井", "walk to well, then one interaction: " + str(sign))
	for i in 5:
		if sign.waypoint == F.cell(5, 3):
			break
		back = _move(back, sign.waypoint)
		sign = _inspect(back)
	var at_well := _move(back, F.cell(5, 3))
	check(_inspect(at_well).hint == "第三房 · 石林秘洞　F 下井", "at well after " + id)
	print("R3 ", encounter, " cleared=", cleared.rooms.trail, " well steps=", steps)


func _retry() -> void:
	var active: Dictionary = samples.mine
	var first: String = active.combat.encounter_id
	var actor = F.actor_copy(defs, active.actor)
	var finish := ports.invoke("A4", "finish", active.merged({"actor": actor}, true),
		{"outcome": "retreat", "encounter_id": first}, "leave-mine")
	if not check(finish.ok and finish.patch.combat.resolved_ids[first] == "retreat", "A4 closes attempt one"):
		return
	var left := active.merged(finish.patch, true)
	var old := {"expected_revision": 3, "room_id": F.MINE, "encounter_id": first}
	var retreat := ports.invoke("RM", "retreat", left, old, "withdraw")
	if not check(retreat.ok and retreat.patch == {"rooms": samples.camp.rooms}, "withdrawal keeps progress"):
		return
	var away := left.merged(retreat.patch, true)
	var replay := ports.invoke("RM", "retreat", away, old.merged({"expected_revision": 4}, true), "second-withdraw")
	check(replay.code == "stale" and replay.patch.is_empty(), "one withdrawal per attempt")
	var travel := ports.invoke("A8", "return_camp", away, {}, "return")
	if not check(travel.ok, "return to camp"):
		return
	var camp := away.merged(travel.patch, true)
	var sign := _inspect(camp)
	check(camp.nav.pos == samples.camp.nav.pos and sign.choices == samples.camp.frame.choices
		and sign.waypoint == F.cell(14, 3) and sign.target == F.cell(14, 25), "guide retry from camp")
	var outside := _move(_move(camp, sign.waypoint), sign.target)
	var retry := _enter(outside, F.MINE, "x0-retry")
	if not check(retry.ok and retry.value == F.requests().retry.reply.value, "retry encounter"):
		return
	var inside := _through(outside, retry)
	check(inside.rooms == samples.retry.rooms and inside.rooms.attempts[F.MINE] == 2
		and inside.rooms.trail == [F.FIRST] and inside.rooms.picked == F.MINE, "exact retry progress")
	old.expected_revision = inside.rooms.revision
	var stale := ports.invoke("RM", "settle", inside, old, "late-1")
	check(stale.code == "stale" and stale.patch.is_empty(), "old attempt cannot settle before new start")
	var room: Dictionary = inside.world.rooms[F.MINE]
	var start := ports.invoke("A4", "start", inside.merged({"actor": actor}, true), {
		"room_id": room.id, "nest_id": room.id, "encounter_id": retry.value.encounter_id, "site": room.site,
		"region_id": room.arena_id, "boss": false, "quota": Route.quota(room, "standard")}, "restart")
	if not check(start.ok and start.patch.combat.encounter_id == samples.retry.combat.encounter_id
			and start.patch.combat.resolved_ids[first] == "retreat", "A4 starts attempt two only"):
		return
	stale = ports.invoke("RM", "settle", inside.merged(start.patch, true), old, "late-2")
	check(stale.code == "stale" and stale.patch.is_empty(), "old attempt cannot settle during retry")
	print("R3 ", first, " -> camp -> ", retry.value.encounter_id, " late=", stale.code)


func _directions() -> void:
	var well: Dictionary = samples.well
	var world: Dictionary = well.world
	var down := ports.invoke("A8", "cross", well, {"exit_id": "well_up_surface"}, "down")
	if not check(down.ok, "well still usable before first entry"):
		return
	var below := well.merged(down.patch, true)
	var up := _inspect(below)
	check(up.exit_id == "well_up" and up.waypoint == world.sites.D4.cell and up.hint == "蛊窟在地表　F 沿井返回",
		"early descent points to surface")
	var ferry := _move(below, {"layout": "ferry4", "x": 7, "y": 3})
	check(_inspect(ferry).waypoint == world.sites.D4.cell and ferry.rooms == well.rooms, "first exit on current band")
	var start := {"layout": "ferry4", "x": 22, "y": 13}
	var goal := {"layout": "ferry4", "x": 37, "y": 13}
	var args := {"services": ports.services(below)}
	var crossing := Guidance.route(world, args, start, goal)
	check(crossing.exit_id == "drop_d4" and crossing.distance == 52 and crossing.cells == [start],
		"unbroken D4/E4 wall: two directed exits and 50 steps")
	# Equal costs on a private graph: the input order must not decide which exit wins.
	var graph := world.duplicate(true)
	var original: Dictionary = graph.layouts.surface3.exits[0]
	graph.layouts.surface3.exits = [original, original.merged({"id": "a_well"}, true)]
	graph.layouts.ferry4.exits = []
	var tied := Guidance.route(graph, args, world.sites.D3.cell, world.sites.D4.cell)
	check(tied.exit_id == "a_well" and tied.distance == 1, "stable exit ID tie")
	check(Guidance.route(graph, args, world.sites.D4.cell, world.sites.D3.cell).is_empty(), "no implicit reverse exit")
	var water: Dictionary = well.water.duplicate(true)
	water.levels["surface3:14:12"] = 3.0
	Ports.freeze(water)
	var blocked := _inspect(well.merged({"water": water}, true))
	check(blocked.waypoint.is_empty() and blocked.diagnostic == {"seed": 0, "target": F.cell(14, 12)}
		and "青茅山" in blocked.hint and "可返回" in blocked.hint, "no path keeps site, seed, goal and nearest return")
	var frozen := water.duplicate(true)
	frozen.ice["surface3:14:12"] = 5
	Ports.freeze(frozen)
	check(_inspect(well.merged({"water": frozen}, true)).waypoint == F.cell(14, 3), "ice restores approach")


func _transaction() -> void:
	var folder := "user://growth-r3-%d-%d/" % [OS.get_process_id(), Time.get_ticks_usec()]
	var session := Session.new(defs, folder)
	session.map_enabled = false
	var template := F.TEMPLATE.merged({"start_arena_id": "stone_forest"}, true)
	var created := session.create(F.ROLE, 17, template)
	if not check(created.ok, "seed 17 / stone forest: " + created.code):
		return
	var w: Dictionary = session.state.world
	var first: Dictionary = w.rooms[F.FIRST]
	var info := session.dispatch("RM", "inspect")
	check(info.ok and info.value.waypoint == F.cell(14, 3) and info.value.choices[0].site == "D3"
		and first.arena_id == "stone_forest", "roster differs from physical starting site")
	var branch: Dictionary = samples.fork.merged({"world": w, "meta": session.state.meta}, true)
	check(_inspect(branch).lines == ["出门正对面：元矿 寻矿脉采元石", "沿廊向南：宝匣 开宝匣取蛊材"],
		"seed 17 flips both names and prices")
	var hard := _inspect(branch.merged({"difficulty_id": "hard"}))
	check(hard.choices[0].quota == Route.quota(w.rooms[F.RELIC], "hard").total, "quota reads the view's difficulty")
	for target in [F.cell(14, 3), first.outside]:
		var move := session.dispatch("A8", "move", {"to": F.center(target), "radius": RADIUS, "gate_pass": first.gate_id})
		if not check(move.ok and not move.value.hit, "approach via A8"):
			return
	if not check(session.step(Vector2.LEFT, {}, true).ok and session.state.journal.motion.get("dash_timer", 0) > 0
			and session.state.nav.pos.x > 908 and session.state.rooms == RM.initial_state(),
			"dash starts, no entry before physical contact"):
		return
	var before := session._character(session.state).duplicate(true)
	var req: Dictionary = F.requests().first
	var command := "%s:x:%d" % [F.ROLE, session.state.journal.serial + 1]
	var targets := [F.center(first.outside), F.center(first.inside)]
	for n in [1, 2]:
		var interrupted := InterruptedSweep.new()
		interrupted.fail_at = n
		session.ports.modules.A2 = interrupted
		var failed := session.step(Vector2.LEFT)
		check(interrupted.steps == targets.slice(0, n) and failed.code == "blocked" and failed.patch.is_empty()
			and failed.events.is_empty(), "failed pass segment %d" % n)
		check(session._character(session.state) == before and not session.state.journal.commands.has(command),
			"transaction %d discarded including selection, nav, resources and command" % n)
	session.ports.modules.A2 = Terrain
	var opened := session.step(Vector2.LEFT)
	if not check(opened.ok and session.state.nav.pos == targets[1] and session.state.rooms == samples.opening.rooms
			and opened.value.get("auto_enter_room_id") == first.id and opened.value.pos == targets[1] and not opened.value.hit
			and session.state.journal.commands.has(command) and session.state.combat.elapsed == 0
			and session.state.combat.status == "active" and session.state.combat.region_id == "stone_forest",
			"same dash crosses after both rollbacks, without an interaction"):
		return
	var committed := session._character(session.state).duplicate(true)
	var wrong: Dictionary = req.args.merged({"character_id": "another"}, true)
	check(session.dispatch("RM", "enter", wrong, command).code == "stale"
		and session.dispatch("RM", "enter", req.args, command).value.get("duplicate") == true
		and session.dispatch("RM", "enter", req.args, "old-revision").code == "stale"
		and session._character(session.state) == committed, "role -> command -> revision; no double effect")
	print("R3 seed=17 stone_forest/standard rollbacks=2 encounter=", opened.value.encounter_id,
		" save=", ProjectSettings.globalize_path(folder))


# B/C：使用真实建档起点。深层采用 X0 的内存提交方式，不把规则用例当作 A5 续档或窗口试玩。
class ChapterSession extends Session:
	func _storage(op: String, id: String, args := {}) -> Dictionary:
		if op != "save" or id != state.meta.character_id or args.get("expected_revision") != revision:
			return Ports.result("bad_input")
		return Ports.result("ok", {"revision": revision + 1})


func _copy_game(state: Dictionary) -> ChapterSession:
	var game := ChapterSession.new(defs, "")
	game.map_enabled = false
	game.state = state.merged({"actor": F.actor_copy(defs, state.actor.snapshot()),
		"journal": state.journal.duplicate(true)}, true)
	return game


func _cell(state: Dictionary) -> Dictionary:
	return Grid.locate(state.world, {"services": ports.services(state)}, state.nav.pos).cell


func _view_label(state: Dictionary, room: Dictionary) -> String:
	return "%d/%s/%s %s:%d pos=%s rev=%d" % [state.meta.seed, state.meta.start_arena_id, state.water.gate,
		room.id, state.rooms.attempts.get(room.id, 0), Grid.cell_key(_cell(state)), state.rooms.revision]


func _choices(state: Dictionary, room: Dictionary) -> void:
	var frame := _inspect(state, room.id)
	var group: Array = state.world.groups[room.depth] if state.rooms.picked.is_empty() else [state.rooms.picked]
	check(frame.completed == room.depth - 1 and frame.depth == room.depth and not frame.chapter_complete
		and frame.choices.map(func(c): return c.gate_id) == group.map(func(id): return id + ":gate"),
		"current group only, in route order")
	for choice in frame.choices:
		var r: Dictionary = state.world.rooms[choice.gate_id.trim_suffix(":gate")]
		var quota := Route.quota(r, "standard")
		check(not choice.locked and choice.site == r.site and choice.quota == quota.total
			and not choice.has("clear_gold") and not choice.source.is_empty() and not choice.has("cells") and not choice.has("spawn_cells"),
			"candidate projection " + r.id)
		if room.depth > 2:
			check(choice.has_lock == r.has_lock and choice.room_id == r.id and choice.entry == r.entry
				and choice.safe == (quota.total == 0) and choice.has_boss == quota.has_boss
				and choice.elites == quota.elites, "lock, entrance, safety and roster " + r.id)
	for r in state.world.rooms.values():
		var mode := "candidate" if r.id in group else "cleared" if r.id in state.rooms.trail else "locked"
		check(Gates.status(state, r.gate_id) == mode, "group state " + r.id + " = " + mode)
	if room.depth == 10:
		check(group == ["c1.r10.a"] and frame.choices[0].has_boss and frame.choices[0].quota == 5,
			"only the boss and five escorts")


# 不查地图、不用快行。只据脚下格、箭头和出口 ID 逐格行走，校验每一格的剩余步数。
func _follow(game: ChapterSession, room: Dictionary, logbook: Dictionary) -> bool:
	var progress: Dictionary = game.state.rooms
	var prev := {}
	var requested := ""
	for i in 300:
		var s := game.state
		var here := _cell(s)
		var sign := _inspect(s, room.id)
		if not check(sign.has("distance") and not sign.hint.is_empty() and not sign.has("diagnostic"),
				"from %s: %s" % [Grid.cell_key(here), sign]):
			return false
		if not prev.is_empty() and prev.goal == sign.goal:
			check(sign.distance == prev.distance - 1, "one step closer from " + Grid.cell_key(here))
		check(sign.distance == sign.walk_steps + sign.crossings and s.rooms == progress,
			"walking leaves progress unchanged")
		if sign.interactable_gate_id == room.gate_id or sign.auto_enter_room_id == room.id:
			if room.has_lock:
				return check(requested.is_empty() and here == room.outside and sign.auto_enter_room_id == ""
					and Guidance.gate_action(room) in sign.hint, "inward direction only outside a lock")
			return check(requested == room.id and sign.interactable_gate_id == "" and here in room.entry_cells
				and sign.distance == 0 and sign.goal == here, "walked into the selected open region")
		if not check(requested.is_empty() and not sign.waypoint.is_empty(), "wrong crossing or missing turn: " + str(sign)):
			return false
		var step: Dictionary
		if here == sign.waypoint:
			if not check(sign.exit_id in Guidance.EXITS and sign.target == here and sign.direction == ""
					and "F " in sign.hint, "on the directed exit: " + str(sign)):
				return false
			step = ports.invoke("A8", "cross", s, {"exit_id": sign.exit_id}, "cross:%d" % i)
			logbook.exits.append(sign.exit_id)
		else:
			var dx := signi(sign.waypoint.x - here.x)
			var dy := signi(sign.waypoint.y - here.y)
			var direction := "东" if dx == 1 else "西" if dx == -1 else "南" if dy == 1 else "北"
			if not check(absi(dx) + absi(dy) == 1 and sign.direction == direction, "axis to turn " + str(sign)):
				return false
			var dest := Grid.center(s.world, {"layout": here.layout, "x": here.x + dx, "y": here.y + dy})
			step = ports.invoke("A8", "move", s, {"to": dest, "radius": RADIUS}, "step:%d" % i)
			if not check(step.ok and not step.value.hit and step.value.pos == dest,
					"A8 footstep %s to %s: %s" % [here, dest, step.code]):
				return false
			logbook.steps += 1
		if not check(step.ok and step.patch.keys() == ["nav"], "A8 only writes nav: " + step.code):
			return false
		requested = step.value.get("auto_enter_room_id", "")
		var signals: Array = step.events.filter(func(e): return e.type == "room.enter_requested")
		check(signals.size() == int(not requested.is_empty()) and (signals.is_empty() or
			(signals[0].source == "A8" and signals[0].payload == {"room_id": room.id,
			"expected_revision": progress.revision})), "exactly one matching boundary event")
		if step.patch.nav.site != s.nav.site:
			logbook.sites.append(step.patch.nav.site)
		Ports.freeze(step.patch.nav)
		game.state = s.merged(step.patch, true)
		prev = sign
	return check(false, "guidance cycle")


func _rejected(reply: Dictionary, code: String) -> bool:
	return reply.code == code and not reply.ok and reply.patch.is_empty() and reply.events.is_empty()


# B：在同带按 A2 实际路径走，换层必须站到对应出口。只给分支试验用，主路线仍只看路标。
func _walk_to(s: Dictionary, cell: Dictionary) -> Dictionary:
	var path := ports.invoke("A2", "path", s, {"from": s.nav.pos, "to": Grid.center(s.world, cell), "radius": RADIUS}, "")
	if not check(path.ok, "no approach to " + Grid.cell_key(cell)):
		return s
	for c in path.value.cells.slice(1):
		s = _move(s, c)
	return s


func _cross(s: Dictionary, id: String) -> Dictionary:
	var move := ports.invoke("A8", "cross", s, {"exit_id": id}, "cross:" + id)
	if not check(move.ok and move.events.size() == 1 and move.events[0].type == "nav.arrived"
			and move.patch.nav.pos.band != s.nav.pos.band, "directed crossing " + id + ": " + move.code):
		return s
	return s.merged(move.patch, true)


func _to(s: Dictionary, cell: Dictionary) -> Dictionary:
	return ports.invoke("A8", "move", s, {"to": Grid.center(s.world, cell), "radius": RADIUS}, "long-step")


func _changed(s: Dictionary, target: String, op: String, args: Dictionary) -> Dictionary:
	var change := ports.invoke(target, op, s, args, "test:" + op)
	if not check(change.ok, "%s.%s: %s %s" % [target, op, change.code, change.value.get("reason", "")]):
		return s
	Ports.freeze(change.patch)
	return s.merged(change.patch, true)


func _wet(s: Dictionary, cells: Array) -> Dictionary:
	var water: Dictionary = s.water.duplicate(true)
	for cell in cells:
		water.levels[Grid.cell_key(cell)] = 3.0
	Ports.freeze(water)
	return s.merged({"water": water}, true)


func _passage(s: Dictionary, a: Dictionary, b: Dictionary, open: bool) -> void:
	var from := Grid.center(s.world, a)
	var to := Grid.center(s.world, b)
	var segment := {"from": from, "to": to, "radius": Field.MAX_FOOT_RADIUS}
	var ray := ports.invoke("A2", "trace", s, segment, "")
	var path := ports.invoke("A2", "path", s, segment, "")
	var sweep := ports.invoke("A2", "sweep", s, segment, "")
	var field := Field.new(s, ports.services(s))
	var shot := field.segment(from, to)
	var label := "%s -> %s open=%s" % [Grid.cell_key(a), Grid.cell_key(b), open]
	check(sweep.ok and sweep.value.hit != open and (sweep.value.pos == to) == open, "enemy sweep " + label)
	check(ray.ok and ray.value.clear == open and field.error.is_empty() and shot.wall.is_empty() == open,
		"ray and projectile " + label)
	check(path.ok if open else _rejected(path, "blocked"), "enemy path " + label)


# 将同一段原有路面标作两块空地。保留过宽的旧 bounds，核验集合、缺口和多入口优先级。
func _abstract_regions(base: Dictionary) -> void:
	context = "0/qingmao surface3 two pockets"
	var near := F.cell(8, 3)
	var far := F.cell(13, 3)
	var gap := F.cell(11, 3)
	var cells := [near, F.cell(9, 3), F.cell(10, 3), F.cell(10, 4), far]
	var keys := {}
	for c in cells:
		keys[Grid.cell_key(c)] = true
	for region in [cells, keys]:
		var world: Dictionary = base.world.duplicate(true)
		var room: Dictionary = world.rooms[F.FIRST]
		room.merge({"cells": region, "has_lock": false, "entry": far, "entry_cells": [far, near],
			"bounds": {"x": 7, "y": 2, "w": 8, "h": 4}}, true)
		world.gate_by_cell.erase(Grid.cell_key(room.gate))
		for key in ["gate", "inside", "outside", "gate_id"]:
			room.erase(key)
		Ports.freeze(world)
		var s := base.merged({"world": world}, true)
		var inspect := _inspect(s)
		check(Gates.area_cells(room) == cells and Gates.entries(room) == [far, near] and not Gates.contains(room, gap)
			and not Gates.contains(room.merged({"cells": []}, true), near) and Gates.contains(room, far),
			"explicit cells override box even when empty")
		check(inspect.goal == near and inspect.distance == 3 and not inspect.choices[0].has_lock
			and inspect.choices[0].room_id == F.FIRST and inspect.interactable_gate_id.is_empty(),
			"shortest entry overrides distant primary, no gate required")
		_passage(s, F.cell(5, 3), far, true)
		var step := _to(s, F.cell(14, 3))
		if not check(step.ok and step.value.get("auto_enter_room_id") == F.FIRST and step.events.size() == 1
				and step.patch.nav.pos == F.center(near) and not step.patch.nav.seen.has(Grid.cell_key(gap)),
				"long move stops only at first boundary, no future discovery"):
			return
		s = s.merged(step.patch, true)
		check(_inspect(s).auto_enter_room_id == F.FIRST, "foot is inside pocket one")
		for to in [near, F.cell(10, 3), gap]:
			var move := _to(s, to)
			check(move.ok and move.value.pos == F.center(to) and move.events.is_empty()
				and not move.value.has("auto_enter_room_id"), "same cell, inside or leaving must not trigger")
		var second := _to(s, F.cell(14, 3))
		check(second.ok and second.value.pos == F.center(far) and second.value.get("auto_enter_room_id") == F.FIRST
			and second.events.size() == 1, "exit and re-enter across gap in one step")
		var middle := _move(s, gap)
		var other := s.merged(second.patch, true)
		var args := {"room_id": room.id, "expected_revision": 0}
		check(_rejected(ports.invoke("RM", "enter", middle, args, "pocket"), "blocked")
			and ports.invoke("RM", "enter", other, args, "pocket").ok and _inspect(other).goal == far,
			"gap does not select; second pocket does")
		var blocked := _wet(other, [far])
		check(_rejected(ports.invoke("RM", "enter", blocked, args, "submerged"), "blocked")
			and _inspect(blocked).auto_enter_room_id.is_empty(), "unwalkable foot never qualifies")
		var edge := F.center(far).duplicate()
		edge.x += 28.0
		var moved := _changed(other, "A8", "move", {"to": edge, "radius": RADIUS})
		var overlap := _wet(moved, [F.cell(14, 3)])
		check(_cell(overlap) == far and ports.invoke("A2", "query", overlap, {"cell": far}, "").value.walkable
			and _rejected(ports.invoke("RM", "enter", overlap, args, "overlap"), "blocked"),
			"actual radius overlaps a flooded neighbour despite walkable centre")
		var alternate := _inspect(_wet(base.merged({"world": world}, true), [near]))
		check(alternate.goal == far and alternate.distance > 3, "water closes nearest approach")
		var none := _inspect(_wet(base.merged({"world": world}, true), [near, far]))
		check(none.waypoint == {} and none.reason == "入口水太深" and none.candidates == [F.FIRST + ":gate"]
			and none.diagnostic == {"seed": 0, "target": far} and none.return_site == "青茅山", "multi-entry diagnostic")
		_locked_side(base, region, near, gap)
	print("R3 abstract: array/keyed set, missing gate, two pockets, gap, nearest, flood, re-entry")


# 故障注入：去掉侧墙，保留锁。即便旧桥或破壁已经写入地形，也不能从另一个方向跨进来。
func _locked_side(base: Dictionary, region: Variant, near: Dictionary, gap: Dictionary) -> void:
	var world: Dictionary = base.world.duplicate(true)
	var room: Dictionary = world.rooms[F.RELIC]
	room.cells = region
	room.lock_cells = [F.cell(12, 3)]
	var s := base.merged({"world": world}, true)
	var before := F.cell(7, 3)
	for i in 2:
		if i == 1:
			Ports.freeze(world)
		_passage(s, before, near, false)
		_passage(s, near, before, false)
		_passage(s, near, F.cell(10, 3), true)
		_passage(s, F.cell(10, 3), gap, false)
		check(not Gates.can_land(s, near) and Gates.can_land(s, gap) and not Gates.can_land(s, room.lock_cells[0]),
			"discrete movement obeys region and extra lock cell")
		var hit := _to(s, gap)
		check(hit.ok and hit.value.hit and not hit.patch.nav.seen.has(Grid.cell_key(near)),
			"walk/dash stops before exposed side")
	# 长条工具的第一格在锁外，不能据此修改整条。旧门、附加锁、侧面目标一律受保护。
	for cells in [[room.gate], room.lock_cells, [before, near]]:
		for op in ["dig", "bridge"]:
			var args := {"cells": cells, "tool": "crush", "mode": "temporary", "from": F.center(before)}
			var edit := ports.invoke("A2", op, s, args, "strip")
			check(_rejected(edit, "blocked") and edit.value.reason == "protected", "protected strip " + op)
	var terrain: Dictionary = s.terrain.duplicate(true)
	for c in [near, room.gate, room.lock_cells[0]]:
		terrain.edits[Grid.cell_key(c)] = "."
		terrain.bridges[Grid.cell_key(c)] = "temporary"
	var old := _wet(s.merged({"terrain": terrain}, true), [near])
	_passage(old, before, near, false)
	_passage(old, room.outside, room.inside, false)
	check(_rejected(_enter(old, room.id, "from-side"), "blocked"), "future room remains ineligible")
	var brittle := world.duplicate(true)
	var rows: Array = brittle.layouts.surface3.rows
	rows[before.y] = rows[before.y].left(before.x) + "+" + rows[before.y].substr(before.x + 1)
	Ports.freeze(brittle)
	var dig := ports.invoke("A2", "dig", s.merged({"world": brittle}, true),
		{"cells": [before], "from": F.center(F.cell(6, 3))}, "side")
	check(_rejected(dig, "blocked") and dig.value.reason == "protected", "cannot excavate brittle flank of closed area")


# 实际 R2 河湾的五个正面口、两个侧口。每次从上一房的同一真实回执出发。
func _seven_entries(s: Dictionary, room: Dictionary) -> void:
	var left := _walk_to(s, {"layout": "river5", "x": 5, "y": 3})
	var shore := _move(left, {"layout": "river5", "x": 46, "y": 3})
	check(room.entry_cells.size() == 7 and not room.has_lock, "river shelf exposes seven approaches")
	for entry in room.entry_cells:
		var outer: Dictionary = entry.duplicate()
		if entry.x == 44:
			outer.x += 1
		else:
			outer.y -= 1
		var start := shore if entry.x == 44 else left
		var approach := _walk_to(start, outer)
		var sign := _inspect(approach, room.id)
		var args := {"room_id": room.id, "expected_revision": s.rooms.revision}
		check(sign.goal == entry and sign.distance == 1 and sign.interactable_gate_id == ""
			and sign.auto_enter_room_id == "" and _rejected(ports.invoke("RM", "enter", approach, args, "near"), "blocked"),
			"no remote confirmation at " + Grid.cell_key(outer))
		_passage(approach, outer, entry, true)
		var pos := Grid.center(s.world, entry)
		pos.y += 3.5
		var step := ports.invoke("A8", "move", approach, {"to": pos, "radius": RADIUS}, "edge")
		if not check(step.ok and step.events.size() == 1 and step.events[0].type == "room.enter_requested"
				and step.value.pos == pos and step.value.get("auto_enter_room_id") == room.id, "off-centre edge trigger"):
			return
		var entered := approach.merged(step.patch, true)
		var claim := ports.invoke("RM", "enter", entered, args, "near")
		check(claim.ok and not claim.value.has_lock and _inspect(entered).auto_enter_room_id == room.id
			and Field.new(entered, ports.services(entered)).can_enter(room, pos), "A4 and RM accept same actual foot")
		var repeat := _to(entered, entry)
		check(repeat.ok and repeat.events.is_empty() and not repeat.value.has("auto_enter_room_id"), "no per-frame event")
	print("R3 E5 ", room.id, " walk-in approaches=", room.entry_cells.size(), " off-center=true")


# 未清、已选另一支、已清三类实图门；无锁地标即使尚未轮到也留在原生地表上。
func _matrix(s: Dictionary) -> void:
	var locked := 0
	var open := 0
	for room in s.world.rooms.values():
		context = _view_label(s, room)
		var tile := ports.invoke("A2", "query", s, {"cell": room.gate}, "")
		var mode := Gates.status(s, room.gate_id)
		var allowed: bool = not room.has_lock or mode == "cleared"
		check(tile.ok and tile.value.walkable == allowed and tile.value.opaque != allowed
			and Gates.can_land(s, room.entry_cells[0]) == allowed, "real lock and discrete landing agree")
		_passage(s, room.outside, room.inside, allowed)
		_passage(s, room.inside, room.outside, allowed)
		if room.has_lock:
			locked += 1
			for op in ["dig", "bridge"]:
				var edit := ports.invoke("A2", op, s, {"cells": [room.gate], "from": Grid.center(s.world, room.outside),
					"mode": "crust"}, "change")
				check(_rejected(edit, "blocked") and edit.value.reason == "protected", "permanent lock protection " + op)
		else:
			open += 1
			check(not tile.value.has("gate_state") and not s.world.gate_by_cell.has(Grid.cell_key(room.gate))
				and Gates.surface(s, room.gate_id).walkable, "open compatibility marker is not a wall")
		check(_rejected(_enter(s, room.id, "remote"), "blocked"), "no remote entry or stale branch")
	print("R3 matrix complete=", s.rooms.trail.size(), " locks=", locked, " open=", open, " seed=", s.meta.seed)


func _fast(s: Dictionary, site: String, allowed: bool) -> void:
	var preview := ports.invoke("A8", "preview_fast", s, {"site": site}, "")
	var confirmed := ports.invoke("A8", "fast", s, {"site": site, "confirmed": true}, "fast")
	if allowed:
		check(preview.ok and not preview.value.requires_confirmation and preview.patch.is_empty()
			and confirmed.ok and confirmed.patch.keys() == ["nav"] and confirmed.patch.nav.pos == s.world.sites[site].pos
			and confirmed.events.size() == 1 and confirmed.events[0].payload.via == "fast", "eligible camp " + site)
	else:
		check(_rejected(preview, "blocked") and _rejected(confirmed, "blocked"), "no preview or confirmed jump " + site)


func _ferry(x: int, y: int) -> Dictionary:
	return {"layout": "ferry4", "x": x, "y": y}


func _route(s: Dictionary, from: Dictionary, to: Dictionary) -> Dictionary:
	return Guidance.route(s.world, {"services": ports.services(s)}, from, to, s)


# 两处脆墙各走一次。用同一张图与同一进度反复改变地形和水，检验旧箭头不会沿用。
func _shortcut(below: Dictionary, y: int) -> void:
	var west := _ferry(26, y)
	var east := _ferry(34, y)
	var shore := _walk_to(below, west)
	var long_way := _route(shore, west, east)
	check(long_way.crossings == 2 and long_way.distance > 8 and _to(shore, east).value.hit,
		"uncut bank needs two interactions")
	var strip := []
	for x in range(27, 34):
		strip.append(_ferry(x, y))
	if y == 3:
		# 下凿本身有效；下层若被锁占用则不得生成可落脚的竖井。
		var args := {"tool": "sink", "cells": [strip[0]]}
		var sink := ports.invoke("A2", "dig", shore, args, "sink")
		if not check(sink.ok and sink.value.landing.layout == "river5", "real sink landing"):
			return
		var w: Dictionary = shore.world.duplicate(true)
		w.rooms["c1.r05.a"].cells.append(sink.value.landing)
		Ports.freeze(w)
		var occupied := shore.merged({"world": w}, true)
		var denied := ports.invoke("A2", "dig", occupied, args, "sink")
		check(_rejected(denied, "blocked") and denied.value.reason == "no_landing", "shaft cannot skip into a lock")
	var broken := _changed(shore, "A2", "dig", {"tool": "crush", "cells": strip})
	var cut := _changed(broken, "A3", "reflow", {"cells": strip})
	var middle: Dictionary = strip[3]
	var route := _route(cut, west, east)
	check(route.distance == 8 and route.crossings == 0 and route.cells.slice(1, 8) == strip
		and cut.water.levels.has(Grid.cell_key(middle)) == (y == 9), "dry high/wet low breach")
	var step := _to(cut, east)
	if not check(step.ok and not step.value.hit and step.patch.nav.site == "E4" and step.events.size() == 1
			and step.events[0].payload.via == "dig" and step.patch.nav.seen.has("shortcut_d4_e4"),
			"cross original shortcut on foot"):
		return
	Ports.freeze(step.patch)
	var other := cut.merged(step.patch, true)
	var sign := _inspect(other)
	check(sign.exit_id == "well_up" and sign.direction == "西" and sign.crossings == 1
		and other.rooms == below.rooms and _to(other, west).events[0].payload.via == "dig",
		"early shortcut points to first room, not E4 encounter")
	# 实际水闸的浅水不封路；另对单格受控深水测铺桥、撤桥、结冰、融化。
	var changed := _changed(other, "A3", "set_gate", {"mode": "down" if other.water.gate == "west" else "west"})
	check(changed.water.levels != other.water.levels and _inspect(changed).distance == sign.distance, "water gate reflow")
	var flooded := _wet(changed, [middle])
	var detour := _inspect(flooded)
	if not check(detour.distance > sign.distance and _route(flooded, west, east).crossings == 2, "broken shortcut detour"):
		return
	var ice := _changed(flooded, "A3", "freeze", {"cells": [middle], "ticks": 2})
	var fading := _changed(ice, "A3", "step", {"ticks": 1})
	var melted := _changed(fading, "A3", "step", {"ticks": 1})
	var on_ice := _inspect(ice)
	var queries := ports.services(fading)
	var path: Callable = queries["A2.path"]
	var calls := [0]
	queries["A2.path"] = func(query):
		calls[0] += 1
		return path.call(query)
	var warning := RM.resolve("inspect", fading, {"services": queries})
	check(warning.ok and warning.value == on_ice and calls[0] == 0, "ice countdown reuses first segment")
	check(on_ice.distance == sign.distance and not _to(ice, west).value.hit
		and _inspect(melted).distance == detour.distance and _to(melted, west).value.hit, "ice and thaw reroute")
	var adjacent := _move(melted, _ferry(31, y))
	var bridge := _changed(adjacent, "A2", "bridge", {"cells": [middle], "mode": "temporary"})
	var broken_bridge := _changed(bridge, "A2", "bridge", {"cells": [middle], "mode": "break"})
	check(_inspect(bridge).distance < _inspect(broken_bridge).distance and not _to(bridge, west).value.hit
		and _to(broken_bridge, west).value.hit and broken_bridge.rooms == below.rooms, "bridge and removal reroute")
	print("R3 breach y=", y, " gate=", below.water.gate, " route=", long_way.distance, "->", route.distance,
		" first-room sign=", sign.distance, " flood=", detour.distance, " ice/bridge restored")


func _explore(base: Dictionary) -> void:
	context = "0/qingmao first objective, old roads"
	var w: Dictionary = base.world
	var boss: Dictionary = w.rooms["c1.r10.a"]
	var early := _walk_to(base, boss.outside)
	check(_to(early, boss.inside).value.hit and _rejected(_enter(early, boss.id, "early-boss"), "blocked")
		and _inspect(early).choices.size() == 1 and _inspect(early).goal == w.rooms[F.FIRST].outside,
		"walk to the final gate first: first objective stays active")
	for id in ["well_up", "drop_d4", "rise_e4", "bank_up", "lift", "E6-E2"]:
		check(_rejected(ports.invoke("A8", "cross", base, {"exit_id": id}, "old"), "blocked"), "wrong exit " + id)
	for radius in [0.0, 1.0, 28.0]:
		check(_rejected(ports.invoke("A8", "move", base, {"to": F.center(F.cell(8, 3)), "radius": radius},
			"shrink"), "bad_input"), "no old radius override")
	check(_rejected(ports.invoke("A8", "lower_rope", base, {}, "lift"), "unsupported"), "v1 rope not in v2")
	var game := _copy_game(base)
	for op in ["start", "step", "finish", "hit", "reinforce", "rewind"]:
		check(_rejected(game.dispatch("A4", op, {"nest_id": "D4:M"}, "legacy"), "unsupported"), "legacy A4." + op)
	check(_rejected(game.dispatch("A8", "return_camp", {}, "camp"), "unsupported")
		and _rejected(game.dispatch("A8", "fast", {"site": "D4", "confirmed": true}), "blocked"),
		"return is internal, no fast with map off")
	_fast(base, "D4", false)
	var below := _cross(base, "well_up_surface")
	var surface := _cross(below, "well_up")
	check(surface.nav.seen.has(Grid.cell_key(w.sites.D4.cell)) and _inspect(surface).distance == 18, "back at well")
	_fast(surface, "D4", false)
	_fast(below, "D3", true)
	var east := _walk_to(base, w.sites.E3.cell)
	var dock := _cross(east, "bank_up_surface")
	_fast(dock, "E3", false)
	check(_inspect(dock).exit_id == "bank_up" and _inspect(dock).hint.contains("F 沿断锚上岸"),
		"wrong bank points back to surface")
	var landing := _walk_to(dock, _ferry(37, 13))
	var deep := _cross(landing, "rise_e4")
	var across := _to(deep, w.sites.D5.cell)
	if not check(across.ok and across.events.size() == 1 and across.events[0].payload.via == "walk"
			and across.patch.nav.seen.has("river_d5_e5"), "cross river back west"):
		return
	var west := deep.merged(across.patch, true)
	var sign := _inspect(west)
	check(sign.exit_id == "drop_d4_river" and sign.crossings == 2 and "F 沿左潜梯上行" in sign.hint,
		"west bank corrects via left ladder and well")
	var climb := _cross(west, "drop_d4_river")
	check(climb.rooms == base.rooms and _inspect(climb).exit_id == "well_up", "reverse loop unchanged")
	var future: Dictionary = w.rooms["c1.r07.a"]
	var approach := _walk_to(dock, future.outside)
	var visit := _to(approach, future.inside)
	var ahead := approach.merged(visit.patch, true)
	check(visit.ok and not visit.value.hit and visit.events == [] and _inspect(ahead).auto_enter_room_id == ""
		and _rejected(_enter(ahead, future.id, "skip"), "blocked") and ahead.rooms == base.rooms,
		"future open ground can be explored without selecting")
	var forged := w.duplicate(true)
	var locked: Dictionary = forged.rooms["c1.r04.b"]
	check(locked.has_lock, "selected locked landing for old-exit test")
	forged.layouts.surface3.exits[0].to = locked.inside
	Ports.freeze(forged)
	check(_rejected(ports.invoke("A8", "cross", base.merged({"world": forged}, true), {"exit_id": "well_up_surface"},
		"wrong-landing"), "blocked"), "old exit into locked floor")
	var wet := _wet(base, [w.sites.D4.cell])
	check(_rejected(ports.invoke("A8", "cross", wet, {"exit_id": "well_up_surface"}, "wet"), "blocked"),
		"cross cannot land in deep water")
	# 落点恰在开放区内：先到达地点，再由 X 处理区域意图，不把两件事合并为开门。
	var open_world := w.duplicate(true)
	var first: Dictionary = open_world.rooms[F.FIRST]
	first.merge({"site": "D4", "layout": "ferry4", "has_lock": false, "entry": w.sites.D4.cell,
		"entry_cells": [w.sites.D4.cell], "cells": [w.sites.D4.cell]}, true)
	Ports.freeze(open_world)
	var cross := ports.invoke("A8", "cross", base.merged({"world": open_world}, true),
		{"exit_id": "well_up_surface"}, "land")
	check(cross.ok and cross.value.get("auto_enter_room_id") == first.id
		and cross.events.map(func(e): return e.type) == ["nav.arrived", "room.enter_requested"]
		and cross.patch.keys() == ["nav"], "crossing event order")
	for y in [3, 9]:
		_shortcut(below, y)
	var back := _cross(_walk_to(climb, w.sites.D4.cell), "well_up")
	check(back.rooms == base.rooms and _inspect(back).waypoint == F.cell(14, 3), "complete return to D3")
	print("R3 reverse tour D3 E3 E4 E5 D5 D4 D3 progress=", back.rooms.revision, " old requests blocked")


func _entry_guards(state: Dictionary, room: Dictionary) -> void:
	var args := {"character_id": F.ROLE, "command_id": "entry-guard", "expected_revision": state.rooms.revision,
		"room_id": room.id}
	if room.has_lock:
		check(_rejected(RM.resolve("enter", state, args), "blocked"), "locked room requires a gate")
		args.gate_id = room.gate_id
	else:
		check(_rejected(RM.resolve("enter", state, args.merged({"gate_id": "other:gate"})), "blocked"),
			"open entry rejects mismatched identifiers")
	for change in [{"character_id": "other"}, {"expected_revision": state.rooms.revision - 1}]:
		check(_rejected(RM.resolve("enter", state, args.merged(change, true)), "stale"), "role and revision")
	check(_rejected(RM.resolve("enter", state, args.merged({"command_id": " "}, true)), "bad_input"), "blank command")
	var direct := RM.resolve("enter", state, args)
	check(direct.ok and direct.patch.keys() == ["rooms"] and direct.events.is_empty()
		and direct.value.room_id == room.id and direct.patch.rooms.picked == room.id,
		"standalone RM retains its query provider")
	if room.depth > 2:
		check(direct.value.get("has_lock") == room.has_lock and direct.value.get("safe") == (room.room_type in RM.Dungeon.SAFE_POOL),
			"deep selection receipt")
	if room.has_lock and room.room_type in RM.Dungeon.SAFE_POOL and direct.ok:
		var pending := state.merged(direct.patch, true)
		var settle := {"expected_revision": pending.rooms.revision, "room_id": room.id,
			"encounter_id": direct.value.encounter_id}
		check(_rejected(ports.invoke("RM", "settle", pending, settle, "premature"), "blocked"),
			"locked safe area cannot settle from outside")


# X 当前只对有锁战斗房开放完整 dispatch。其余两类按接口顺序在同一个测试事务里合并。
func _select(game: ChapterSession, room: Dictionary) -> bool:
	var s := game.state
	var args := {"character_id": F.ROLE, "expected_revision": s.rooms.revision}
	var command := "choose:%s:%d" % [room.id, s.rooms.revision]
	var quota := Route.quota(room, "standard")
	if room.has_lock:
		args.gate_id = room.gate_id
		if quota.total > 0:
			var confirmed := game.dispatch("RM", "enter", args, command)
			return check(confirmed.ok and game.state.nav.pos == Grid.center(s.world, room.inside)
				and not game.state.has("gate_pass"), "X confirms locked encounter: " + confirmed.code)
	else:
		args.room_id = room.id
	var tx := game._begin(s, command)
	var chosen := game._apply(tx, "RM", "enter", args)
	if not check(chosen.ok and Gates.pending_entry(tx.next.rooms), "select " + room.id + ": " + chosen.code):
		return false
	var next: Dictionary = tx.next
	if room.has_lock:
		for c in [room.outside, room.inside]:
			var to := Grid.center(s.world, c)
			var moved := game._apply(tx, "A8", "move", {"to": to, "radius": RADIUS}, room.gate_id)
			if not check(moved.ok and not moved.value.hit and next.nav.pos == to, "two-stage safe entry"):
				return false
	else:
		check(next.nav == s.nav and not next.has("gate_pass") and Gates.contains(room, _cell(next)),
			"open region keeps actual foot without a pass")
	check(_rejected(_enter(next, room.id, "pending"), "blocked"), "one pending entry")
	var run: F.Run = F.actor_copy(defs, s.actor.snapshot())
	run.arena_id = room.arena_id
	run.arena = defs.arenas_by_id[room.arena_id]
	run.wave = quota.wave
	next.actor = run
	next.journal.room_gold = run.gold
	next.journal.picked_gold = 0
	var encounter: String = chosen.value.encounter_id
	if quota.total == 0:
		var finish := {"room_id": room.id, "encounter_id": encounter, "expected_revision": next.rooms.revision}
		check(_rejected(ports.invoke("RM", "retreat", next, finish, "safe-exit"), "blocked"),
			"no withdrawal from a safe room")
		var payout := {"room": room, "encounter_id": "", "trail": s.rooms.trail, "hp": s.journal.hp,
			"gold_before": run.gold, "picked_gold": 0, "collected_gold": 0, "upkeep": 0}
		var paid := F.Rewards.settle(run, payout)
		var ended := game._apply(tx, "RM", "settle", finish)
		if not check(paid.ok and ended.ok and ended.value.safe and not ended.value.chapter_complete,
				"safe instant settlement: " + paid.code + "/" + ended.code):
			return false
		next.journal.hp = paid.value.hp
		next.journal.settlement = paid.value.settlement
		check(is_same(next.combat, s.combat) and next.meta.tick == s.meta.tick and run.cult == s.actor.cult
			and next.journal.hp == s.journal.hp
			and run.gold == s.actor.gold and not next.combat.cleared_nests.has(room.id)
			and not next.combat.resolved_ids.has(encounter), "visit only; no heal, income, fight, clock or feeding")
		check(_rejected(F.Rewards.settle(run, payout.merged({"trail": next.rooms.trail}, true)), "already_claimed"),
			"no repeat payment")
	else:
		run.wave_kills = 0
		run.ref_marks_wave = 0
		run.wave_damage_paths = {}
		var start := game._apply(tx, "A4", "start", {"room_id": room.id, "nest_id": room.id, "encounter_id": encounter,
			"site": room.site, "region_id": room.arena_id, "boss": quota.has_boss, "quota": quota})
		if not check(start.ok and next.combat.status == "active", "A4 starts on open ground: " + start.code):
			return false
	return check(game._commit(tx, chosen.value, command).ok, "publish open or safe entry")


# 受控环境命中，只给 A4 已存在的目标 ID；增援按真实 step 计时。X 自动判胜和结算。
func _fight(game: ChapterSession, room: Dictionary, boss_first: bool) -> bool:
	var s := game.state
	var encounter: String = s.combat.encounter_id
	var pending: Dictionary = s.rooms
	var frame := _inspect(s)
	if not check(s.combat.status == "active" and s.rooms.picked == room.id and frame.can_retreat
			and frame.waypoint.is_empty() and Gates.status(s, room.gate_id) == "active"
			and Gates.surface(s, room.gate_id).walkable != room.has_lock, "active lock semantics"):
		return false
	var saw_boss_only := false
	var saw_escorts := false
	for i in 1200:
		s = game.state
		if s.combat.status != "active":
			check(not s.combat.boss or (s.combat.spawn.boss_defeated and (saw_escorts if boss_first else saw_boss_only)),
				"boss and escorts must both fall")
			if s.combat.boss:
				_terminal_guards(s, room, pending)
			return check(s.combat.status == "won" and s.combat.cleared_nests.get(room.id) == encounter
				and s.combat.resolved_ids.get(encounter) == "won" and s.rooms.revision == pending.revision + 1
				and s.journal.settlement.encounter_id == encounter, "X automatic A4.finish and RM.settle")
		var ids := []
		var boss_id := ""
		for enemy in s.combat.entities:
			if enemy.is_boss:
				boss_id = enemy.id
			else:
				ids.append(enemy.id)
		if s.combat.boss:
			if boss_id.is_empty():
				saw_escorts = true
			elif ids.is_empty() and s.combat.spawn.left == 0:
				saw_boss_only = true
			if not boss_id.is_empty() and (boss_first or saw_boss_only):
				ids = [boss_id]
		var result: Dictionary
		if ids.is_empty():
			result = game.step()
		else:
			var tx := game._begin(s, "%s:hazard:%d" % [encounter, i])
			result = game._apply(tx, "A4", "hit", {"entity_ids": ids, "kind": "lightning"})
			if result.ok:
				result = game._commit(tx, result.value)
		if not result.ok:
			return check(false, "battle step %d (%d targets, left %d): %s" % [i, ids.size(), s.combat.spawn.left, result.code])
	return check(false, "combat exceeded frame limit")


# 使用真实本次战果，回查提交前的入场记录；破坏一个字段都不能提前得到 10/10。
func _terminal_guards(s: Dictionary, room: Dictionary, pending: Dictionary) -> void:
	var args := {"expected_revision": pending.revision, "room_id": room.id, "encounter_id": s.combat.encounter_id}
	var before := s.merged({"rooms": pending}, true)
	var receipt := ports.invoke("RM", "settle", before, args, "check-terminal")
	check(receipt.ok and receipt.value.chapter_complete and not receipt.value.safe and receipt.patch.rooms == s.rooms,
		"last combat receipt commits 10/10")
	for flag in [{"boss_spawned": false}, {"boss_defeated": false}, {"boss_pending": true}, {"left": 1}]:
		var combat: Dictionary = s.combat.merged({"spawn": s.combat.spawn.merged(flag, true)}, true)
		var corrupt := before.merged({"combat": combat}, true)
		check(_rejected(ports.invoke("RM", "settle", corrupt, args, "bad-boss"), "blocked"),
			"reject incomplete boss receipt " + str(flag))
	check(_rejected(ports.invoke("RM", "settle", s, args, "old-boss"), "stale"), "terminal result cannot settle twice")


# R5 通过 X 的人物副本付款，RM 只记录领取。两种入口都测升级和跨命令重放。
func _service_case(game: ChapterSession, room: Dictionary) -> void:
	var s := game.state
	var req := {"room_id": room.id}
	var shown := game.dispatch("RM", "service_options", req)
	if not check(shown.ok and shown.value.usable and not shown.value.in_battle and shown.patch.is_empty()
			and not shown.value.options.is_empty(), "real service offer: " + shown.code):
		return
	var kind := "locked" if room.has_lock else "open"
	var usable: Array = shown.value.options.filter(func(o): return o.reason == "")
	if not check(not usable.is_empty(), "affordable offer: " + str(shown.value.options)):
		return
	var cmd: String = "service:" + room.id
	var option: String = usable[0].option_id
	var args := {"character_id": F.ROLE, "room_id": room.id, "option_id": option, "expected_revision": s.rooms.revision}
	var direct := RM.resolve("service", s, args.merged({"command_id": cmd}))
	check(direct.ok and direct.patch.rooms.services[room.id] == option and not s.rooms.services.has(room.id),
		"RM.service without injected services holds its provider alive")
	check(_rejected(game.dispatch("RM", "service", args.merged({"expected_revision": -1}, true), cmd), "stale"),
		"stale service not paid")
	var paid := game.dispatch("RM", "service", args, cmd)
	var after := game.state
	if not check(paid.ok and after.rooms.services.get(room.id) == option and after.rooms.revision == s.rooms.revision + 1
			and after.rooms.trail == s.rooms.trail and paid.value.net_gold == after.actor.gold - s.actor.gold
			and paid.value.net_mortal == after.actor.refinement.materials.mortal - s.actor.refinement.materials.mortal,
			"payment and claim agree " + option + ": " + paid.code):
		return
	services_tested[kind] = true
	check(game.dispatch("RM", "service", args, cmd).value.get("duplicate") == true
		and _rejected(game.dispatch("RM", "service", args.merged({"character_id": "another"}, true), cmd), "stale")
		and _rejected(game.dispatch("RM", "service", args.merged({"expected_revision": after.rooms.revision}, true),
			cmd + ":new"), "already_claimed") and is_same(after, game.state), "same command, wrong role, new command")
	var used := game.dispatch("RM", "service_options", req)
	check(used.value.usable == (room.room_type == "shop_room")
		and used.value.options.all(func(o): return o.option_id != option) and used.value.pending_upgrades == shown.value.pending_upgrades,
		"service spent independently of upgrades")
	if used.value.pending_upgrades.is_empty():
		return
	var button: String = used.value.pending_upgrades[0].option_ids[0]
	var pick := {"character_id": F.ROLE, "option_id": button}
	var upgraded := game.dispatch("RM", "choose_upgrade", pick, button)
	if check(upgraded.ok and upgraded.value.option_id == button and game.state.rooms == after.rooms
			and game.state.journal.settlement.pending_upgrades == upgraded.value.pending_upgrades
			and game.state.actor.snapshot() != after.actor.snapshot(), "upgrade only changes actor and journal"):
		upgrades_tested[kind] = true
		check(game.dispatch("RM", "choose_upgrade", pick, button).value.get("duplicate") == true
			and _rejected(game.dispatch("RM", "choose_upgrade", pick, button + ":old"), "stale"), "old upgrade button")


func _legacy_service() -> void:
	context = "X0 1.6 bounds-only service"
	var id := "c1.r04.a"
	var old := F.service_room(id, defs)
	var args := {"character_id": F.ROLE, "command_id": "service-alone", "expected_revision": old.rooms.revision,
		"room_id": id, "option_id": "material:mortal"}
	var room: Dictionary = old.world.rooms[id]
	var result := RM.resolve("service", old, args)
	check(not room.has("cells") and Gates.contains(room, room.inside) and result.ok
		and result.patch.rooms.services[id] == args.option_id and old.rooms.services == {}, "standalone service, X0 1.6")
	check(not old.journal.settlement.has("healed") and old.journal.hp == 1, "visiting does not trigger a spring")
	var left := _move(old, room.outside)
	check(_rejected(RM.resolve("service", left, args), "blocked"), "cannot shop outside")
	check(_rejected(RM.resolve("service", _wet(old, [room.inside]), args), "blocked"), "cannot shop submerged")


func _revisit(s: Dictionary, room: Dictionary) -> void:
	var outside := _walk_to(s, room.outside)
	var back := _to(outside, room.inside)
	if not check(back.ok and not back.value.hit and back.events.is_empty() and not back.value.has("auto_enter_room_id"),
			"can leave and revisit cleared ground"):
		return
	var inside := outside.merged(back.patch, true)
	check(_rejected(_enter(inside, room.id, "repeat"), "blocked") and _inspect(inside).auto_enter_room_id == ""
		and is_same(inside.rooms, s.rooms) and is_same(inside.combat, s.combat) and is_same(inside.journal, s.journal),
		"no extra progress, fight or settlement on returning")
	if room.room_type in RM.Dungeon.SAFE_POOL:
		var args := {"room_id": room.id, "option_id": "material:mortal", "expected_revision": s.rooms.revision}
		check(_rejected(ports.invoke("RM", "service", outside, args, "after-leaving"), "blocked"),
			"safe room service requires a foot inside")


func _battle_guards(s: Dictionary, room: Dictionary) -> void:
	var site: String = s.nav.last_camp
	var preview := ports.invoke("A8", "preview_fast", s, {"site": site}, "")
	check(preview.ok and preview.value.requires_confirmation and not preview.value.losses.is_empty()
		and preview.patch.is_empty(), "read-only retreat warning")
	for req in [["fast", {"site": site}], ["fast", {"site": site, "confirmed": true}],
			["cross", {"exit_id": "well_up"}], ["cross", {"exit_id": "bank_up"}]]:
		check(_rejected(ports.invoke("A8", req[0], s, req[1], "old"), "blocked"), "active blocks " + req[0])
	check(_rejected(ports.invoke("A8", "return_camp", s, {}, "camp"), "unmet")
		and _rejected(ports.invoke("A8", "lower_rope", s, {}, "rope"), "unsupported"),
		"no active return or obsolete lift")
	var args := {"room_id": room.id, "encounter_id": s.combat.encounter_id, "expected_revision": s.rooms.revision}
	for op in ["retreat", "settle"]:
		check(_rejected(ports.invoke("RM", op, s, args, op), "blocked"), "no outcome without A4.finish")
	check(Gates.surface(s.merged({"gate_pass": room.gate_id}), room.gate_id).walkable != room.has_lock,
		"active cannot restore an old pass")
	if not room.has_lock:
		var back := _walk_to(s, room.outside)
		var across := _to(back, room.inside)
		check(across.ok and not across.value.hit and across.events.is_empty() and not across.value.has("auto_enter_room_id")
			and _rejected(_enter(back.merged(across.patch, true), room.id, "active-again"), "blocked"),
			"active open ground stays passable without a second encounter")


# 在事务中试撤出，故障副本淹没营地，原状态应仍停在战中。随后用同一命令重试。
func _withdraw(game: ChapterSession, room: Dictionary) -> bool:
	var s := game.state
	var encounter: String = s.combat.encounter_id
	var command := "retreat:" + encounter
	var args := {"room_id": room.id, "encounter_id": encounter, "expected_revision": s.rooms.revision}
	for fail in [true, false]:
		var tx := game._begin(s, command)
		var finished := game._apply(tx, "A4", "finish", {"outcome": "retreat", "encounter_id": encounter})
		if not check(finished.ok and tx.next.combat.resolved_ids[encounter] == "retreat",
				"real withdrawal receipt: " + finished.code):
			return false
		check(Gates.status(tx.next.merged({"gate_pass": room.gate_id}), room.gate_id) != "passing"
			and _rejected(game._apply(tx, "RM", "retreat", args.merged({"confirmed": false})), "blocked"),
			"no pass after finish and no cancelled withdrawal")
		var left := game._apply(tx, "RM", "retreat", args.merged({"confirmed": true}))
		if not check(left.ok and tx.next.rooms.picked == room.id and tx.next.rooms.trail == s.rooms.trail,
				"keep picked on withdrawal"):
			return false
		if fail:
			var water: Dictionary = s.water.duplicate(true)
			water.levels[Grid.cell_key(s.world.sites[s.nav.last_camp].cell)] = 3.0
			tx.next.water = water
		else:
			# 同一个已结束战果也可以走确认快行分支。只提交下方的回营分支。
			_fast(tx.next, s.nav.last_camp, true)
		var back := game._apply(tx, "A8", "return_camp", {})
		if fail:
			check(_rejected(back, "blocked") and is_same(game.state, s) and s.combat.status == "active"
				and not s.combat.resolved_ids.has(encounter) and not s.journal.commands.has(command),
				"failed camp landing discards finish, progress and command")
			continue
		if not check(back.ok and game._commit(tx, left.value, command).ok and game.state.actor.gold == s.actor.gold
				and game.state.journal.settlement == s.journal.settlement and game.state.actor.cult == s.actor.cult,
				"successful withdrawal gives no reward or feeding"):
			return false
	return true


# 只通过 A4 环境接触与正常时钟承伤，首死由春秋蝉回溯，再死走 X 的实际战败回营。
func _lose(game: ChapterSession, room: Dictionary) -> bool:
	var old := game.state
	var encounter: String = old.combat.encounter_id
	for i in 1800:
		var s := game.state
		if s.combat.status != "active":
			if not check(s.combat.status == "defeat" and s.combat.resolved_ids.get(encounter) == "defeat"
					and not s.combat.cleared_nests.has(room.id) and s.journal.hp > 0 and s.journal.opener.is_empty()
					and s.actor.cicada_uses == old.actor.cicada_uses + 1, "rewind then real defeat"):
				return false
			# X 当前会回营，RM 的失败记账由本受控用例补接。
			if Gates.pending_entry(s.rooms):
				var tx := game._begin(s, "lost:" + encounter)
				var lost := game._apply(tx, "RM", "retreat", {"room_id": room.id, "encounter_id": encounter,
					"expected_revision": s.rooms.revision})
				if not check(lost.ok and game._commit(tx, lost.value, tx.id).ok, "record defeat once"):
					return false
			return true
		var step: Dictionary
		if s.journal.motion.get("invuln_timer", 0.0) > 0.0:
			step = game.step()
		else:
			var tx := game._begin(s, "contact:%d" % i)
			step = game._apply(tx, "A4", "hit", {"kind": "shock", "entity_ids": [F.ROLE]})
			if step.ok:
				step = game._commit(tx, step.value)
		if not check(step.ok, "player shock %d: %s" % [i, step.code]):
			return false
	return check(false, "defeat exceeded frame limit")


func _second_attempt(game: ChapterSession, room: Dictionary, defeat: bool) -> bool:
	var old := game.state
	var first: String = old.combat.encounter_id
	_battle_guards(old, room)
	if not (_lose(game, room) if defeat else _withdraw(game, room)):
		return false
	var camp := game.state
	var sign := _inspect(camp)
	if not check(camp.nav.pos == camp.world.sites[camp.nav.last_camp].pos and sign.retry and "重试" in sign.hint
			and not sign.can_retreat and sign.choices.size() == 1 and sign.choices[0].gate_id == room.gate_id
			and camp.rooms.trail == old.rooms.trail and camp.rooms.attempts == old.rooms.attempts
			and camp.rooms.revision == old.rooms.revision + 1 and Gates.candidates(camp) == [room.id]
			and Gates.status(camp.merged({"gate_pass": room.gate_id}), room.gate_id) == "candidate",
			"camp retry focuses original selection: " + str(sign)):
		return false
	for id in camp.world.groups[room.depth]:
		if id != room.id:
			check(Gates.status(camp, id + ":gate") == "locked" and _rejected(_enter(camp, id, "switch"), "blocked"),
				"no branch switching on retry")
	var walk := {"steps": 0, "sites": [camp.nav.site], "exits": []}
	if not _follow(game, room, walk):
		return false
	var stale := game.state.merged({"combat": camp.combat.merged({"encounter_id": first + ":old"}, true)}, true)
	var wrong := _inspect(stale)
	check(not wrong.retry and wrong.auto_enter_room_id == "" and wrong.interactable_gate_id == ""
		and wrong.choices[0].locked and _rejected(_enter(stale, room.id, "bad-outcome"), "blocked"),
		"stale result never offers a second entry")
	if not _select(game, room):
		return false
	var retry := game.state
	if not check(retry.rooms.attempts[room.id] == 2 and retry.combat.encounter_id == "%s:%s:2" % [F.ROLE, room.id]
			and retry.combat.resolved_ids.get(first) == ("defeat" if defeat else "retreat")
			and not retry.has("gate_pass") and retry.combat.status == "active", "attempt 2 only"):
		return false
	var late := {"room_id": room.id, "encounter_id": first, "expected_revision": retry.rooms.revision}
	for op in ["settle", "retreat"]:
		check(_rejected(ports.invoke("RM", op, retry, late, "late"), "stale"), "stale first attempt " + op)
	check(_rejected(ports.invoke("A4", "finish", retry, {"encounter_id": first, "outcome": "won"}, "late"), "stale"),
		"late A4 finish cannot win new attempt")
	print("R3 retry ", context, " ", first, " ", camp.combat.status, " camp=", camp.nav.site,
		" -> ", retry.combat.encounter_id, " old=stale ", walk)
	return true


func _chapter(game: ChapterSession, plan: String) -> void:
	var logbook := {"steps": 0, "sites": ["D3"], "exits": []}
	var trail := []
	var summary := []
	var attempts := 0
	for depth in range(1, 11):
		var s := game.state
		var room: Dictionary = s.world.rooms["c1.r%02d.%s" % [depth, plan[depth - 1]]]
		context = _view_label(s, room)
		_choices(s, room)
		if s.meta.seed == 17 and s.meta.start_arena_id == "qingmao" and s.water.gate == "west" and depth == 6:
			_seven_entries(s, room)
		if not check(room.site == SITES[depth - 1] and not game.map_enabled, "physical site and map disabled") \
				or not _follow(game, room, logbook):
			return
		context = _view_label(game.state, room)
		_entry_guards(game.state, room)
		if not _select(game, room):
			return
		context = _view_label(game.state, room)
		var retry: bool = s.water.gate == "west" and ((s.meta.start_arena_id == "qingmao" and (
			(s.meta.seed == 0 and depth in [5, 10]) or (s.meta.seed == 17 and depth == 6))) or
			(s.meta.start_arena_id == "stone_forest" and s.meta.seed == 17 and depth == 10))
		if retry:
			if not _second_attempt(game, room, depth == 10 and s.meta.seed == 0):
				return
			context = _view_label(game.state, room)
		if room.room_type not in RM.Dungeon.SAFE_POOL and not _fight(game, room, s.water.gate == "west"):
			return
		if room.room_type in RM.Dungeon.SAFE_POOL and s.water.gate == "west":
			_service_case(game, room)
		s = game.state
		trail.append(room.id)
		attempts += 2 if retry else 1
		var p: Dictionary = s.rooms
		if not check(p.trail == trail and p.picked == "" and p.attempts.size() == depth and p.attempts[room.id] == (2 if retry else 1)
				and p.revision == 2 * attempts + p.services.size() and Gates.status(s, room.gate_id) == "cleared"
				and s.journal.settlement.room_id == room.id, "settled once: " + str(p)):
			return
		var again := {"room_id": room.id, "encounter_id": "%s:%s:1" % [F.ROLE, room.id], "expected_revision": p.revision}
		check(_rejected(ports.invoke("RM", "settle", s, again, "again"), "stale")
			and _rejected(_enter(s, room.id, "revisit"), "blocked"), "cleared cannot restart or settle")
		if s.water.gate == "west":
			_revisit(s, room)
			if depth == 3:
				_fast(s, "D4", true)
				_fast(s, "E3", false)
			elif depth == 9:
				_fast(s, "E3", true)
		summary.append("%d%s:%d/%s/%s" % [depth, plan[depth - 1], p.attempts[room.id],
			room.room_type.trim_suffix("_room"), "L" if room.has_lock else "O"])
		coverage[room.room_type] = true
	var sign := _inspect(game.state)
	check(sign.chapter_complete and sign.completed == 10 and "10/10" in sign.hint and sign.choices == []
		and sign.waypoint.is_empty() and Gates.candidates(game.state).is_empty(), "finished, no eleventh room")
	check(logbook.sites == ["D3", "D4", "D5", "E5", "E4", "E3", "D3"] and logbook.exits == CROSSINGS,
		"six sites on foot: " + str(logbook))
	var boss: Dictionary = game.state.world.rooms[trail.back()]
	var walk := ports.invoke("A2", "path", game.state, {"from": game.state.nav.pos,
		"to": Grid.center(game.state.world, boss.outside), "radius": RADIUS}, "")
	check(walk.ok and walk.value.cells.has(boss.gate), "terminal room can be left")
	if game.state.water.gate == "west" and game.state.meta.start_arena_id == "qingmao":
		_matrix(game.state)
	print("R3 controlled chapter ", _view_label(game.state, boss), " ", " ".join(summary), " ", logbook,
		" services=", game.state.rooms.services, " complete=", sign.chapter_complete)


func _chapters() -> void:
	for seed_value in [0, 17]:
		for arena in ["qingmao", "stone_forest"]:
			var base := Session.new(defs, "user://r3-bc-%d-%s-%d/" % [seed_value, arena, Time.get_ticks_usec()])
			base.map_enabled = false
			var created := base.create(F.ROLE, seed_value, F.TEMPLATE.merged({"start_arena_id": arena}, true))
			if not check(created.ok, "chapter build %d/%s: %s" % [seed_value, arena, created.code]):
				continue
			if arena == "qingmao":
				_matrix(base.state)
				if seed_value == 0:
					_abstract_regions(base.state)
					_explore(base.state)
			for gate in ["west", "down"]:
				var game := _copy_game(base.state)
				if gate == "down":
					check(game.dispatch("A3", "set_gate", {"mode": gate}).ok, "change water direction")
				check(game.state.water.gate == gate, "correct gate")
				_chapter(game, PLANS[seed_value])
	context = ""
	check(coverage.size() == 8, "all room types: " + str(coverage.keys()))
	check(services_tested.size() == 2 and upgrades_tested.size() == 2, "X/R5 claims and upgrades at both entrance types")


func _initialize() -> void:
	if check(defs.load_all(), "catalog") and check(ports.load_rules() and ports.modules.get("RM") == RM, "RM registered"):
		for stage in F.STAGES:
			samples[stage] = F.sample(stage, defs)
		_frames()
		_requests()
		_first()
		_branch(F.RELIC)
		_branch(F.MINE)
		_retry()
		_directions()
		_transaction()
		print("R3 original checks=%d failures=%d" % [checks, failures])
		_legacy_service()
		_chapters()
	print("GROWTH_ROOMS_GATES checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
