extends "res://tests/growth_acceptance/journeys.gd"

var driver


func point(x: int, y: int) -> Dictionary:
	return _center(C.cell(Vector2i(x, y)))


func move_to(pos: Dictionary) -> bool:
	var reply: Dictionary = session.dispatch("A8", "move", {"to": pos, "radius": RADIUS})
	return reply.ok and not reply.value.get("hit", false) and session.state.nav.pos == pos


func walk(points: Array) -> bool:
	for p in points:
		if not move_to(point(p[0], p[1])):
			print("Q_WALK_STOP ", session.state.nav.pos, " toward ", p)
			return false
	return true


func _edges() -> void:
	var a1 = session.ports.modules.A1
	var first := {}
	for seed_value in C.SEEDS:
		var world: Dictionary = a1.resolve("build", {}, {"profile": "slice", "seed": seed_value, "generator_version": 1}).patch.world
		var variation: Dictionary = world.layouts.ferry4.get("variation", {}).duplicate(true)
		var counts := {}
		for removed in world.links:
			if removed.kind == "shortcut":
				continue
			var seen := ["D3"]
			for i in C.SITES.size():
				for edge in world.links:
					if edge.kind != "shortcut" and edge.id != removed.id and edge.bidirectional:
						if edge.a in seen and edge.b not in seen:
							seen.append(edge.b)
						if edge.b in seen and edge.a not in seen:
							seen.append(edge.a)
			counts[removed.id] = seen.size()
		var ev := {"seed": seed_value, "reachable": counts, "variation": variation}
		var changed := true
		var local := variation.duplicate(true)
		local.erase("seed")
		if seed_value == 0:
			first = local
		if seed_value == 17:
			changed = first != local
		driver.record("G1.1-01/edges", "A1", counts.size() == 6 and changed \
			and counts.values().all(func(n): return n == 6), ev)
		if seed_value not in [0, 17]:
			continue
		for invalid in ["duplicate", "landing"]:
			var bad := world.duplicate(true)
			if invalid == "duplicate":
				bad.sites.E4.pos = bad.sites.D4.pos
				bad.sites.E4.cell = bad.sites.D4.cell
			else:
				bad.layouts.ferry4.exits[0].to = C.cell(Vector2i(-1, -1))
			var before := bad.duplicate(true)
			var check: Dictionary = a1.resolve("validate", {}, {"world": bad})
			driver.record("G1.1-02/" + invalid, "A1", not check.ok and check.patch.is_empty() \
				and check.events.is_empty() and bad == before, {"seed": seed_value, "code": check.code, "details": check.value})


func _reject() -> void:
	var s: Dictionary = session.state
	var results := []
	var clean := true
	for cell in C.BAD_CELLS + [C.cell(C.W), C.cell(Vector2i(5, 0))]:
		var before: Dictionary = driver.snapshot()
		var r: Dictionary = session.dispatch("A2", "dig", {"cells": [cell]})
		clean = clean and not r.ok and r.events.is_empty() and r.patch.is_empty() and driver.differences(before).is_empty()
		results.append([cell, r.code, r.value])
	var input := {"from": s.nav.pos, "to": s.world.sites.D3.pos, "radius": RADIUS}
	var other: Dictionary = session.dispatch("A2", "sweep", input)
	var invalid: Dictionary = session.dispatch("A8", "move", {"to": input.to, "radius": RADIUS})
	var too_big: Dictionary = session.dispatch("A2", "path", {"from": s.nav.pos, "to": point(8, 4), "radius": 512.0})
	var partial: Dictionary = s.world.duplicate(true)
	partial.layouts.erase("river5")
	var view := {"meta": s.meta, "world": partial, "terrain": s.terrain, "water": s.water}
	var sink: Dictionary = session.ports.modules.A2.resolve("dig", view, {"tool": "sink", "cells": [C.cell(Vector2i(27, 3))],
		"command_id": "sink", "character_id": s.meta.character_id})
	for r in [other, invalid, too_big, sink]:
		clean = clean and not r.ok and r.events.is_empty() and r.patch.is_empty()
		results.append([r.code, r.value])
	driver.record("G1.1-09/invalid", "A2/A8/X", clean and session.state == s, {"rejects": results})


func _line(y: int, left: int, right: int, gap: int, detour := false) -> bool:
	var args := {"from": point(left, y), "to": point(right, y), "radius": RADIUS}
	var sweep: Dictionary = session.dispatch("A2", "sweep", args)
	var ray: Dictionary = session.dispatch("A2", "trace", args)
	var path: Dictionary = session.dispatch("A2", "path", args)
	var open := gap == -1
	var valid: bool = sweep.ok and ray.ok and sweep.value.hit != open and ray.value.clear == open \
		and path.ok == (open or detour) and (sweep.value.pos == args.to if open else ray.value.hit_cell == C.cell(Vector2i(gap, y)))
	driver.record("G1.1-03/line" if not open else "G1.2-05/line", "A2", valid, {"row": y, "remaining": gap,
		"path": path.code, "sweep": sweep.value, "trace": ray.value, "revision": session.state.terrain.revision})
	return valid


func _isolated_wall(y: int) -> void:
	# A2 contact points from both sides; never replace live session state.
	var state: Dictionary = session.state.duplicate()
	var port = session.ports.modules.A2
	var n := 0
	var ok := true
	var samples := []
	for x in [27, 28, 29, 33, 32, 31, 30]:
		var p := Vector2i(x, y)
		var source: int = x - 1 if x <= 30 else x + 1
		var shot: Dictionary = port.resolve("dig", state, {"tool": "basic", "cells": [C.cell(p)],
			"from": point(source, y), "command_id": "q:contact:%d" % x, "character_id": state.meta.character_id})
		n += 1
		if not shot.ok or shot.patch.terrain.revision != n or shot.patch.terrain.edits.size() != n:
			ok = false
			break
		state.terrain = shot.patch.terrain
		if n not in [1, 6, 7]:
			continue
		var args := {"from": point(26, y), "to": point(34, y), "radius": RADIUS}
		var sweep: Dictionary = port.resolve("sweep", state, args)
		var ray: Dictionary = port.resolve("trace", state, args)
		var path: Dictionary = port.resolve("path", state, args)
		var blocked := n != 7
		ok = ok and sweep.ok and ray.ok and sweep.value.hit == blocked and ray.value.clear != blocked \
			and path.ok != blocked and (not blocked or ray.value.hit_cell == C.cell(Vector2i(28 if n == 1 else 30, y)))
		samples.append({"revision": n, "path": path.code, "ray": ray.value, "sweep": sweep.value})
	driver.record("G1.1-03/middle", "A2", ok and session.state.terrain.edits.is_empty(), {"y": y, "samples": samples})


# Use the saved layout's actual water, including every possible side path.
# Only the occupants are synthetic here. Battle damage is checked in battle.gd.
func _river_shock(id: String, wall: int, phase: String) -> void:
	var port = session.ports.modules.A3
	var water: Dictionary = session.state.water.duplicate(true)
	var stock: Dictionary = water.reservoirs.duplicate(true)
	var samples := []
	var wet := []
	for x in range(27, 34):
		var tile: Dictionary = port.resolve("sample", {"water": water}, {"cell": C.cell(Vector2i(x, 10))})
		if tile.ok and tile.value.get("wet", false):
			wet.append(x)
		if not tile.ok:
			driver.record("G1.2-02/low-sample", "A3", false, {"id": id, "phase": phase, "x": x, "code": tile.code})
			return
	var ok := wet.size() == (7 if wall == 10 else 0)
	var phases := ["open", "ice", "melt"] if wall == 10 else ["sealed"]
	for state in phases:
		var cmd := {"command_id": "q:%s:%s:%s" % [id, phase, state], "character_id": id}
		if state in ["ice", "melt"]:
			var args := {"ticks": 2}
			if state == "ice":
				args.cells = [C.cell(C.ICE)]
			var op := "freeze" if state == "ice" else "step"
			var reply: Dictionary = port.resolve(op, {"water": water}, args.merged(cmd))
			if not reply.ok:
				ok = false
				samples.append({"op": op, "code": reply.code})
				break
			water = reply.patch.water
		cmd.command_id += ":shock"
		var hit: Dictionary = port.resolve("shock", {"water": water}, C.shock_input().merged(cmd))
		var expected: Array = C.CONNECTED if state in ["open", "melt"] else C.ISOLATED
		var match_ids := Q.hits_match(hit.events, expected)
		ok = ok and hit.ok and match_ids and hit.patch.get("water", {}).get("reservoirs") == stock
		samples.append({"state": state, "expected": expected, "events": hit.events, "code": hit.code})
	driver.record("G1.2-04/river", "A2/A3/X", ok, {"id": id, "phase": phase, "gate": water.gate,
		"wet_low": wet, "observations": samples})


func _shore(seed_value: int, wall: int) -> void:
	var id := "q-river-%d-%d" % [seed_value, wall]
	if not session.create(id, seed_value, driver.TEMPLATE).ok or not _cross("D3", "D4"):
		driver.unavailable("G1.2-02", "Q", id)
		return
	if wall == 0 and seed_value == 0:
		_reject()
		for y in [3, 10]:
			_line(y, 26, 34, 27)
			_isolated_wall(y)
	if wall != 0:
		var path := [[5, 4], [26, 4], [26, 3]] if wall == 3 else [[5, 4], [24, 4], [24, 10], [26, 10]]
		if not walk(path):
			driver.unavailable("G1.2-02", "Q", id)
			return
		var blocked: Dictionary = session.dispatch("A8", "move", {"to": point(34, wall), "radius": RADIUS})
		var dash: bool = session.step(Vector2.RIGHT, {}, true).ok
		for i in 14:
			dash = dash and session.step(Vector2.RIGHT).ok and session.state.nav.pos.x < 27 * 64
		driver.record("G1.1-03/dash", "A2/A8/X", blocked.ok and blocked.value.hit and dash,
			{"id": id, "sweep": blocked.value, "dash": session.state.nav.pos})
		var ok := true
		for x in range(27, 34):
			var p := Vector2i(x, wall)
			var args := {"cells": [C.cell(p)]}
			var cmd := "q:%s:%d" % [id, x]
			var hit: Dictionary = session.dispatch("A2", "dig", args, cmd)
			var before: Dictionary = driver.snapshot()
			var again: Dictionary = session.dispatch("A2", "dig", args, cmd)
			ok = ok and hit.ok and hit.events.map(func(e): return e.type) == ["terrain.changed", "water.warning", "water.changed"] \
				and again.events.is_empty() and again.patch.is_empty() and driver.differences(before).is_empty() \
				and move_to(point(x, wall))
		driver.record("G1.1-09/replay", "A2/A3/X", ok, {"id": id, "revision": session.state.terrain.revision,
			"edits": session.state.terrain.edits, "journal": session.state.journal.events})
		_line(wall, 26, 34, -1)
		if not walk([[26, wall]]):
			return
		for i in 90:
			ok = ok and session.step().ok
		for i in 12:
			ok = ok and session.step(Vector2.RIGHT, {}, i == 0).ok
		driver.record("G1.2-05/dash", "A2/X", ok and session.state.nav.pos.x > 27 * 64,
			{"id": id, "end": session.state.nav.pos})
	var modes := []
	for mode in ["west", "down"]:
		var turn: bool = mode == "west" or session.dispatch("A3", "set_gate", {"mode": mode}).ok
		var water: Dictionary = session.state.water
		var shore := _connected(C.W, C.LEFT_V, true) and _connected(C.A, C.RIGHT_V, true)
		var depths := {}
		for key in ["D4", "E4", "E5", "D5", "D6", "E6", "ferry4:22:10", "ferry4:39:10", "ferry4:44:13"]:
			depths[key] = water.levels.get(key)
		var wet := []
		for x in range(27, 34):
			if water.levels.get("ferry4:%d:%d" % [x, wall], 0) > 0:
				wet.append(x)
		var a: Dictionary = session.dispatch("A3", "reflow", {"cells": [], "in": 3, "out": 1})
		var b: Dictionary = session.dispatch("A3", "reflow", {"cells": [], "in": 0, "out": 2})
		var before: Dictionary = driver.snapshot()
		var saved: bool = session.save().ok and session.resume(id).ok and driver.differences(before).is_empty()
		var ok: bool = turn and shore and saved and wet.size() == (7 if wall == 10 else 0) and a.ok and b.ok \
			and a.value.ledger.after == 102 and b.value.ledger.after == 100 and water.reservoirs == session.state.water.reservoirs
		modes.append({"gate": mode, "flow": water.get("flow", {}), "depths": depths, "wet_breach": wet, "shore": shore, "lift_ready": water.lift_ready,
			"ledger": [a.value.get("ledger"), b.value.get("ledger")], "identical": saved,
			"layouts": session.state.world.layouts.keys(), "keys": water.keys()})
		driver.record("G1.2-02/shore", "A2/A3/A5/A8/X", ok, {"id": id, "observation": modes.back()})
		_river_shock(id, wall, mode)
	print("Q_DOWNSTREAM ", id, " ", JSON.stringify(modes))
	var w: Dictionary = modes[0].flow
	var d: Dictionary = modes[1].flow
	var valid: bool = w.get("route") == ["E4", "D4"] and d.get("route") == ["E4", "E5", "D5", "D6", "E6"] \
		and w.get("wheel") == true and w.get("tracks") == false and d.get("wheel") == false and d.get("tracks") == true \
		and w.pressure < d.pressure and modes[0].depths.E5 < modes[1].depths.E5 and d.pressure == modes[1].depths.E6 \
		and d.route.all(func(site): return modes[1].depths.get(site, 0) > 0)
	# Remove and restore downstream definitions in a separate A3 input. A
	# repeated unload must not generate a second supply of water.
	var s: Dictionary = session.state
	var isolated: Dictionary = {"world": s.world.duplicate(true), "terrain": s.terrain, "water": s.water}
	isolated.world.layouts.erase("river5")
	var samples := []
	for i in 4:
		if i == 2:
			isolated.world = s.world
		var reply: Dictionary = session.ports.modules.A3.resolve("reflow", isolated, {"cells": [],
			"in": 0, "out": 0, "character_id": id, "command_id": id + ":reload:" + str(i)})
		if not reply.ok:
			valid = false
			break
		isolated.water = reply.patch.water
		samples.append([isolated.world.layouts.keys(), isolated.water.reservoirs, isolated.water.get("flow")])
		valid = valid and isolated.water.reservoirs == s.water.reservoirs and isolated.water.get("flow") == d \
			and reply.value.ledger.before == 100 and reply.value.ledger.after == 100
	driver.record("G1.2-02/downstream", "A3/X", valid and samples.size() == 4,
		{"id": id, "west": w, "down": d, "unload_reload": samples})
	if wall == 0:
		_empty_reservoir(id)
	var returned: Dictionary = session.dispatch("A3", "set_gate", {"mode": "west"})
	var original: Dictionary = driver.snapshot()
	var reloaded: bool = session.save().ok and session.resume(id).ok and driver.differences(original).is_empty()
	var back: Dictionary = session.state.water
	driver.record("G1.2-02/west-again", "A3/A5/X", returned.ok and reloaded and back.gate == "west" \
		and back.get("flow") == w and returned.value.get("ledger", {}).get("after") == 100,
		{"id": id, "flow": back.get("flow"), "ledger": returned.value.get("ledger"), "reloaded": reloaded})
	_river_shock(id, wall, "west-again")


func _empty_reservoir(id: String) -> void:
	# Exercise the actual stock ledger with the layout present. A local deep
	# cell alone cannot power the wheel or supply pressure at E6.
	var observations := []
	var ok := true
	for i in 4:
		var mode := "west" if i in [1, 2] else "down"
		var row: Dictionary
		if i in [0, 2]:
			row = session.dispatch("A3", "reflow", {"cells": [], "in": 100 if i == 2 else 0, "out": 100 if i == 0 else 0})
		else:
			row = session.dispatch("A3", "set_gate", {"mode": mode})
		var water: Dictionary = session.state.water
		var flow: Dictionary = water.get("flow", {})
		var ledger: Dictionary = row.value.get("ledger", {})
		var ready := i == 3
		ok = ok and row.ok and water.gate == mode and ledger.get("before") == (100 if i in [0, 3] else 0) \
			and ledger.get("after") == (100 if i >= 2 else 0) and ledger.get("in") == (100 if i == 2 else 0) \
			and ledger.get("out") == (100 if i == 0 else 0) and water.lift_ready == ready and flow.get("wheel") == (i == 2) \
			and flow.get("pressure") == water.levels.get("E6") and (i >= 2 or flow.get("pressure") == 0)
		observations.append([mode, row.code, ledger, water.levels.get("E6"), water.lift_ready, flow])
	driver.record("G1.2-02/empty", "A3/X", ok, {"id": id, "steps": observations})


func _no_map(route: String) -> void:
	if not await driver.mount("off-" + route, false, 0):
		return
	driver.key(KEY_M)
	driver.key(KEY_ENTER)
	game = driver.game
	session = driver.session
	var trip = driver.Trips.new()
	trip.session = session
	trip.game = game
	if session.state.is_empty() or session.map_enabled or session.state.meta.seed != 0:
		driver.unavailable(NUMBERS[route] + "/no-map", "Q/X", "required seed 0 with map disabled; roster seed %s" % game.growth.seed_value)
		return
	driver.key(KEY_TAB)
	var blocked: Dictionary = session.dispatch("A8", "fast", {"site": "E3", "confirmed": true})
	var ok: bool = game.growth.focus == "field" and blocked.code == "blocked" and trip._journey(route)
	var s: Dictionary = session.state
	driver.record(NUMBERS[route] + "/no-map", "A1/A2/A3/A8/X", ok and not session.map_enabled and s.meta.seed == 0,
		{"route": route, "seed": s.meta.seed, "id": s.meta.character_id, "map_enabled": session.map_enabled, "fast": blocked.code,
		"tick": s.meta.tick, "encounters": s.journal.nest_attempts, "arrivals": trip.arrivals, "opened": trip.drilled,
		"footfalls": trip.footfalls, "issue": trip.issue})


func _full() -> void:
	if not session.create("all", 0, driver.TEMPLATE).ok:
		return
	var s: Dictionary = session.state.duplicate()
	var port = session.ports.modules.A2
	var good := true
	for rect in C.WALLS:
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var input := {"cells": [C.cell(Vector2i(x, y))], "tool": "basic", "from": point(x - 1, y),
					"command_id": "all:%d:%d" % [x, y], "character_id": "all"}
				var hit: Dictionary = port.resolve("dig", s, input)
				if not hit.ok:
					good = false
					break
				s.terrain = hit.patch.terrain
	var standable := {}
	for y in C.ROWS.size():
		for x in C.ROWS[y].length():
			var p := Vector2i(x, y)
			var query: Dictionary = port.resolve("query", s, {"cell": C.cell(p)})
			if query.ok and query.value.walkable:
				standable[p] = true
			good = good and query.ok and query.value.walkable == (C.ROWS[y][x] != "#")
	var pending := [C.W]
	var seen := {}
	while not pending.is_empty():
		var p: Vector2i = pending.pop_back()
		if seen.has(p) or not standable.has(p):
			continue
		seen[p] = true
		for direction in Q.NEIGHBORS:
			pending.append(p + direction)
	driver.record("G1.1-08/all", "A1/A2", good and seen.size() == 498 and s.terrain.edits.size() == 33,
		{"dug": s.terrain.edits.size(), "connected": seen.size(), "revision": s.terrain.revision})


func _return_visit(route: String) -> void:
	var trip = driver.Trips.new()
	var id := "q-" + route
	await trip.run(driver, route)
	game = driver.game
	session = driver.session
	if session.state.is_empty() or session.state.meta.character_id != id:
		driver.unavailable("G1.1-07", "Q", route)
		return
	var gate: String = session.state.water.gate
	var original: Dictionary = session.state.terrain.duplicate(true)
	var path := [[5, 4], [26, 4], [26, 3]] if route != "low" else [[5, 4], [24, 4], [24, 10], [26, 10]]
	var ok := _cross("D3", "D4") and walk(path)
	var y := 10 if route == "low" else 3
	var crosses := []
	if route != "deep":
		for x in range(27, 35):
			ok = ok and move_to(point(x, y))
			crosses.append(session.state.nav.pos)
	for row in [3, 10]:
		_line(row, 26, 34, -1 if row == y and route != "deep" else 27, route != "deep")
	var wet := []
	for x in range(27, 34):
		if session.state.water.levels.get("ferry4:%d:10" % x, 0) > 0:
			wet.append(x)
	ok = ok and original == session.state.terrain and gate == "down" and _connected(C.A, C.S, false) \
		and wet.size() == (7 if route == "low" else 0)
	driver.record("G1.1-07/revisit", "A2/A3/A5/A8/X", ok, {"route": route, "gate": gate,
		"footfalls": crosses, "wet_low": wet, "edits": original.edits, "marks": session.state.nav.marks})


func measure(q, _stage: String) -> void:
	driver = q
	if not await q.mount("rivers", true):
		return
	session = q.session
	game = q.game
	_edges()
	_full()
	for seed_value in [0, 17]:
		for row in [0, 3, 10]:
			issue = ""
			_shore(seed_value, row)
	for route in ["high", "low", "deep"]:
		if await q.mount(route, true):
			await _return_visit(route)
		await _no_map(route)
