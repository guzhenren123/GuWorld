extends SceneTree

# Default: exercise frozen inputs and rejection checks with no game dependencies.
# Real-scene probes require the isolated launcher and X's explicit candidate ID.
const C = preload("res://tests/growth_acceptance/g1_cases.gd")
const Q = preload("res://tests/growth_acceptance/g1_checks.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: Q fixture ", label)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 1 and args[0].begins_with("--candidate="):
		var script = load("res://tests/growth_acceptance/candidate.gd")
		if script == null or not script.can_instantiate():
			quit(2)
			return
		var probe = script.new()
		var code: int = await probe.run(self, args[0].trim_prefix("--candidate="))
		quit(code)
		return
	if not args.is_empty():
		printerr("GROWTH_Q unknown arguments; no capture suite registered")
		quit(2)
		return
	_layout()
	_routes()
	_world_and_events()
	_water()
	_recovery()
	_inputs()
	print("GROWTH_Q scope=fixtures_only candidate=none G1=UNTESTED checks=%d failures=%d" % [checks, failures])
	quit(1 if failures or not checks else 0)


func _layout() -> void:
	check(C.ROWS.size() == 15 and C.ROWS.all(func(row): return row.length() == 61), "61 x 15")
	for p in C.MARKERS:
		check(C.ROWS[p.y][p.x] == C.MARKERS[p], "marker " + str(p))
	var walls := []
	for y in C.ROWS.size():
		for x in C.ROWS[y].length():
			if C.ROWS[y][x] == "+":
				walls.append(Vector2i(x, y))
	check(walls.size() == 33 and walls.all(func(p):
		return C.WALLS.any(func(rect): return rect.has_point(p))
	), "exactly 14 + 14 + 5 breakable tiles")
	var west := Q.component(C.W, [])
	var east := Q.component(C.A, [])
	var sealed := Q.component(C.S, [])
	check(west.size() == 229 and C.A not in west and C.LEFT_V in west, "W component")
	check(east.size() == 224 and C.S not in east and C.RIGHT_V in east, "A component")
	check(sealed.size() == 12 and C.G not in sealed, "S component")
	check(Q.component(C.W, walls).size() == 498, "fully excavated")
	check(Q.component(C.W, [Vector2i(8, 3)]).size() == 229, "edits cannot open bedrock")
	print("Q G1.1 diagram components W/A/S=", [west.size(), east.size(), sealed.size()], " walls=", walls.size())


func _routes() -> void:
	# Test each horizontal row and every possible single remaining blocker.
	for y in [3, 4, 9, 10]:
		var open := C.strip(27, 33, y)
		var reached := Q.component(C.W, open)
		check(reached.size() == 460 and C.A in reached and C.S not in reached, "single cut y=%d" % y)
		for i in open.size():
			var partial := open.duplicate()
			partial.remove_at(i)
			check(C.A not in Q.component(C.W, partial), "rock left at " + str(open[i]))
	var high := C.strip(27, 33, 3)
	var low := C.strip(27, 33, 10)
	check(Q.walkable(C.HIGH, high) and not Q.walkable(C.HIGH, low), "high approach via R")
	check(Q.walkable(C.LOW, low) and not Q.walkable(C.LOW, high), "low approach")
	check(Q.walkable(C.DOWN, []) and Q.walkable(C.UP, []), "both deep exits without digging")
	check(not Q.walkable([C.W, C.M], high), "no diagonal jump")
	check(not Q.walkable([Vector2i(15, 4), C.M], []), "forbidden nest square")
	var cabin := C.strip(51, 55, 11)
	check(Q.walkable(C.CABIN, cabin) and not Q.walkable(C.CABIN, high + low), "independent cabin wall")
	check(Q.component(C.A, cabin).size() == 241 and C.W not in Q.component(C.A, cabin), "cabin only")
	for i in cabin.size():
		var partial := cabin.duplicate()
		partial.remove_at(i)
		check(C.S not in Q.component(C.A, partial), "cabin rock left at " + str(cabin[i]))
	print("Q G1.1 high/low turns, both v exits and cabin surveyed on paper only")


func _world_and_events() -> void:
	var world := {"sites": {}, "camps": ["E3", "D3", "D4"], "links": [],
		"layouts": {"ferry4": {"id": "ferry4", "band": 4, "rows": C.ROWS.duplicate()}}}
	for id in C.SITES:
		world.sites[id] = {"id": id, "name": C.SITES[id], "band": int(id[1])}
	for e in C.RING + [C.SHORTCUT]:
		world.links.append({"id": e[0] + e[1], "a": e[1], "b": e[0], "kind": e[2], "bidirectional": true})
	check(Q.slice_error(world, 0).is_empty(), "reversed endpoints retain identity")
	for i in C.RING.size():
		var missing := world.duplicate(true)
		missing.links.remove_at(i)
		check(not Q.slice_error(missing, 0).is_empty(), "missing required link %d" % i)
		# Independently check the design's fallback using regular edges only.
		var reachable := {"D3": true}
		for _pass in C.SITES.size():
			for link in missing.links:
				if link.kind != "shortcut" and (link.a in reachable or link.b in reachable):
					reachable[link.a] = true
					reachable[link.b] = true
		check(reachable.size() == 6, "design survives removal %d" % i)
	var extra: Dictionary = world.links.back().duplicate()
	extra.id = "second-breach"
	world.links.append(extra)
	check(not Q.slice_error(world, 0).is_empty(), "two holes must not add two edges")
	world.links.pop_back()
	world.layouts.ferry4.rows[3] = C.ROWS[3].replace("+", ".")
	check(not Q.slice_error(world, 0).is_empty(), "seed 0 starts sealed")
	for route in [C.DIRECT, C.DEEP]:
		var events := C.arrivals(route)
		check(Q.trip_error(events, route).is_empty(), "arrival order " + str(route))
		check(not Q.trip_error(events.slice(0, -1), route).is_empty(), "no missing homecoming")
		events[1].payload.via = "fast"
		check(not Q.trip_error(events, route).is_empty(), "no fast travel")
		events = C.arrivals(route)
		events[1].id = events[0].id
		check(not Q.trip_error(events, route).is_empty(), "arrival id reused")
	var won := C.replay_wins()
	check(won[0] == won[1] and won[2].id != won[0].id and won[2].payload == won[0].payload,
		"one encounter; both event replay and new event id after reload")
	check(not Q.trip_error(C.arrivals(C.DIRECT) + won, C.DIRECT, ["demo-a:monkey:1"]).is_empty(),
		"correct arrival sequence with a forbidden boss fight")


func _water() -> void:
	var ledger := []
	for i in range(201):
		ledger.append({"gate": "west" if i % 2 == 0 else "down",
			"stock": [7, 3, 2] if i % 2 == 0 else [2, 9, 1], "in": 0, "out": 0})
	check(Q.gate_error(ledger.slice(0, 101), 100, true).is_empty(), "100 changes")
	check(Q.gate_error(ledger, 200, true).is_empty(), "100 complete cycles")
	var dry := ledger.slice(0, 2, 1, true)
	dry[0].stock = [0]
	dry[1].stock = [0]
	check(not Q.gate_error(dry, 1, true).is_empty(), "empty reservoir is not evidence of balance")
	ledger[53].stock[0] += 1
	check(not Q.gate_error(ledger, 200, true).is_empty(), "transient surplus despite correct final volume")
	ledger[53]["in"] = 1
	ledger[54]["out"] = 1
	check(Q.gate_error(ledger, 200, false).is_empty(), "metered inlet and outlet")
	check(not Q.gate_error(ledger, 200, true).is_empty(), "external flow in a sealed tank")
	ledger[54]["out"] = 1.5
	check(not Q.gate_error(ledger, 200, false).is_empty(), "no silent rounding")
	var args := C.shock_input()
	check(args.entities.size() == 5 and args.entities[2] == args.entities[4], "two reports of one enemy")
	var wet := C.strip(23, 39, 10)
	check(C.SOURCE in wet and C.ICE in wet and C.TARGETS.dry not in wet, "controlled wet strip")
	for id in C.CONNECTED:
		var pos: Vector2i = C.TARGETS[id]
		check(pos in wet and (pos.x < C.ICE.x) == (id in C.ISOLATED), "ice separates " + id)
	var hits := [{"type": "hazard.hit", "id": "q:shock:0", "source": "A3",
		"payload": {"kind": "electric", "entity_ids": ["monkey-e", "monkey-w", "hero"]}}]
	check(Q.hits_match(hits, C.CONNECTED) and not Q.hits_match(hits, C.ISOLATED), "ice blocks east")
	hits[0].payload.entity_ids.pop_front()
	check(Q.hits_match(hits, C.ISOLATED) and not Q.hits_match(hits, C.CONNECTED), "melt reconnects")
	for wrong in ["monkey-w", "dry"]:
		hits[0].payload.entity_ids.append(wrong)
		check(not Q.hits_match(hits, C.ISOLATED), "duplicate or dry hit: " + wrong)
		hits[0].payload.entity_ids.pop_back()
	print("Q G1.2 synthetic ledger: 100 changes + 100-cycle checkpoint; hit-list negatives")


func _recovery() -> void:
	var current := {"consumable": 0, "ore": 1, "breach": true, "gate": "down",
		"boss": "fighting", "bonus": "pending", "rewinds": 1, "charges": 0}
	check(Q.branch_error("resume", current).is_empty(), "resume retains a live encounter")
	current.merge({"boss": "home", "bonus": "lost"}, true)
	check(Q.branch_error("retreat", current).is_empty(), "retreat retains world changes")
	current.rewinds = 0
	check(Q.branch_error("defeat", current).is_empty(), "no rewind available")
	current.consumable = 1
	check(Q.branch_error("defeat", current) == "defeat: consumable", "ordinary defeat cannot refund")
	current.merge({"ore": 0, "breach": false, "gate": "west", "boss": "checkpoint", "bonus": "pending"}, true)
	check(Q.branch_error("rewind", current) == "rewind: charges", "no free rewind")
	current.charges = 1
	check(Q.branch_error("rewind", current).is_empty(), "restore then charge once")
	current.gate = "down"
	check(Q.branch_error("rewind", current) == "rewind: gate", "neighboring water must rewind")
	var before := {"character": {"gate": "west"}, "account": {"q": 0}, "index": {"demo-a": 4}, "revision": 4}
	var after := {"character": {"gate": "down"}, "account": {"q": 1}, "index": {"demo-a": 5}, "revision": 5}
	var tx := C.commit_input(4, after.character, after.account)
	tx.changes.character.gate = "west"
	check(after.character.gate == "down", "mutation cannot alter the reference snapshot")
	var keys := ["character", "account", "index", "revision"]
	for mask in range(16):
		var recovered := {}
		for bit in keys.size():
			var key: String = keys[bit]
			recovered[key] = after[key] if mask & (1 << bit) else before[key]
		check(Q.atomic(before, after, recovered, recovered.duplicate(true)) == (mask in [0, 15]),
			"atomic readback mask %d" % mask)
	check(not Q.atomic(before, after, before, after), "second recovery changed result")
	var points := C.fault_points(["journal", "character", "account", "index", "journal"])
	check(points.size() == 10 and points[0] == {"ordinal": 1, "step": "journal", "phase": "fail_before"}
		and points[9] == {"ordinal": 5, "step": "journal", "phase": "stop_after"}, "faults by write ordinal")
	print("Q G1.3 synthetic readbacks: 2 complete, 14 mixed; no disk fault injected")


func _inputs() -> void:
	for code in [KEY_E, KEY_F, KEY_TAB, KEY_ESCAPE]:
		var keys := C.key_pair(code)
		check(keys[0].keycode == code and keys[1].keycode == code and keys[0].pressed
			and not keys[1].pressed and not keys[0].echo, "key pair " + str(code))
	for size in C.SIZES:
		for point in [Vector2.ONE, Vector2(size) / 2.0, Vector2(size) - Vector2.ONE]:
			for button in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
				var mouse := C.mouse_pair(point, button)
				check(mouse[0].pressed and not mouse[1].pressed and mouse[0].button_index == button
					and mouse[0].position == point and mouse[1].position == point, "mouse pair " + str(point))
			var pair := C.touch_pair(point, 1)
			check(pair[0].pressed and not pair[1].pressed and pair[0].index == 1 and pair[1].index == 1
				and pair[0].position == point and pair[1].position == point, "touch pair " + str(point))
	print("Q G1.4 input vectors only; no window, device or playtest")
