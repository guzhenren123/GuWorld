extends SceneTree

const Travel = preload("res://rules/growth/travel/port.gd")
const FERRY := [
	"#############################################################",
	"###.....####...........###############.......####........####",
	"###.....####.......###.....###########.......####........####",
	"#....W..####..R....###.....+++++++....~~~~~~~####.....A.....#",
	"#..........................+++++++...~~~~~~~~..~~~~~...F....#",
	"#............#####.........#######...~~~#######~~~~~~~~.....#",
	"#......#####.............#########...~~~#####..~~~~~~~~..####",
	"#......###.........##....#########...~~~~~~~~~~~~~~~~~~..####",
	"####...###.....M...#####.###########.~~~~~~~G~~.....~~~..####",
	"####...............#####...+++++++~~~~~~~.~~~~...############",
	"####...........##.....~~~~~+++++++~~~~~~~~~~~~...############",
	"####........#####.....~~~~~#######......~~~~.......+++++....#",
	"########....#####.......############....~~~~######.#####.S..#",
	"########....#####.....v.############.v..~~~~######.#####....#",
	"#############################################################",
]
const WELL := Vector2i(5, 3)
const PLATFORM := Vector2i(14, 3)
const GATE := Vector2i(44, 8)
const ANCHOR := Vector2i(54, 3)
const LEFT := Vector2i(22, 13)
const RIGHT := Vector2i(37, 13)
const CAMPS := ["D3", "D4", "E3", "F3", "B3", "G3", "D1"]

var checks := 0
var failures := 0
var serial := 0
var state := {}
var arrivals := []
var blocked_cell := ""
var last_sweep := {}
var real_world := {}
var real_services := {}
var real_dig: Callable


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


# A1 替身。井与船锚接地表，左右 v 接一块原点和格长不同的深地。
func _layout(id: String, band: int, rows: Array, origin := [0, 0], size := 64) -> void:
	state.world.layouts[id] = {"id": id, "band": band, "origin": origin, "cell_size": size,
		"rows": rows, "exits": []}


func _pos(layout: String, p: Vector2i) -> Dictionary:
	var l: Dictionary = state.world.layouts[layout]
	return {"band": l.band, "x": l.origin[0] + (p.x + 0.5) * l.cell_size,
		"y": l.origin[1] + (p.y + 0.5) * l.cell_size}


func _site(id: String, layout: String, p: Vector2i) -> void:
	var pos := _pos(layout, p)
	state.world.sites[id] = {"id": id, "band": pos.band, "pos": pos}


func _link(id: String, a: String, b: String, kind: String) -> void:
	state.world.links.append({"id": id, "a": a, "b": b, "kind": kind, "bidirectional": kind != "lift"})


func _cell(layout: String, p: Vector2i) -> Dictionary:
	return {"layout": layout, "x": p.x, "y": p.y}


func _pair(id: String, a: String, upper: Dictionary, b: String, lower: Dictionary) -> void:
	_link(id, a, b, "vertical")
	state.world.layouts[upper.layout].exits.append({"id": id + "_down", "from": upper, "to": lower, "dest": b})
	state.world.layouts[lower.layout].exits.append({"id": id + "_up", "from": lower, "to": upper, "dest": a})


func _start(full := false, site := "D3") -> void:
	state = {
		"meta": {"schema": 1, "character_id": "demo-a", "seed": 0, "generator_version": 1, "tick": 0},
		"world": {"sites": {}, "layouts": {}, "anchors": {}, "links": [], "camps": CAMPS.slice(0, 7 if full else 3)},
		"combat": {"status": "idle"}, "terrain": {"revision": 0, "edits": {}, "bridges": {}},
		"water": {"gate": "west", "levels": {"river": 7}, "lift_ready": false},
		"actor": {"hp": 9, "essence": 0, "feeding": {"moon": 2}, "cooldowns": {"dash": 1.25},
			"stall": {"gu": 3}, "supplies": 2, "rests": 1, "bag": ["ore"]},
	}
	var row := ".".repeat(61)
	_layout("surface3", 3, [row, row, row, row, row])
	_layout("ferry4", 4, FERRY)
	_layout("river5", 5, [row, row, row], [-2100, -72], 48)
	_site("D3", "surface3", WELL)
	_site("E3", "surface3", ANCHOR)
	_site("D4", "ferry4", WELL)
	_site("E4", "ferry4", ANCHOR)
	_site("D5", "river5", Vector2i(22, 1))
	_site("E5", "river5", Vector2i(37, 1))
	_pair("well", "D3", _cell("surface3", WELL), "D4", _cell("ferry4", WELL))
	_pair("anchor", "E3", _cell("surface3", ANCHOR), "E4", _cell("ferry4", ANCHOR))
	_pair("left", "D4", _cell("ferry4", LEFT), "D5", _cell("river5", Vector2i(22, 1)))
	_pair("right", "E4", _cell("ferry4", RIGHT), "E5", _cell("river5", Vector2i(37, 1)))
	_link("surface", "D3", "E3", "road")
	_link("river", "D5", "E5", "road")
	_link("shortcut_d4_e4", "D4", "E4", "shortcut")
	if full:
		_site("B3", "surface3", Vector2i(1, 3))
		_site("F3", "surface3", Vector2i(57, 3))
		_site("G3", "surface3", Vector2i(60, 3))
		_link("west", "B3", "D3", "road")
		_link("east", "E3", "F3", "road")
		_link("mountain", "F3", "G3", "road")
		for band in [1, 2, 6]:
			var id := "extra%d" % band
			_layout(id, band, ["....", "...."], [-120, 70], 40)
			_site("D1" if band == 1 else "E%d" % band, id, Vector2i(1, 1))
		_link("steam", "E6", "E2", "lift")
		state.world.layouts.extra6.exits.append({"id": "jet", "dest": "E2",
			"from": _cell("extra6", Vector2i(1, 1)), "to": _cell("extra2", Vector2i(1, 1))})
	if not real_world.is_empty():
		state.world = real_world
		state.meta.seed = real_world.seed
	state.nav = {"pos": state.world.sites[site].pos.duplicate(), "site": site,
		"last_camp": site if site in state.world.camps else "D3", "seen": {}, "marks": [], "ropes": {}}
	arrivals.clear()
	blocked_cell = ""


func _reply(value: Dictionary) -> Dictionary:
	return {"ok": not value.is_empty(), "code": "blocked" if value.is_empty() else "ok",
		"value": value, "patch": {}, "events": []}


func _locate(request: Dictionary) -> Dictionary:
	var p: Dictionary = request.pos
	for l in state.world.layouts.values():
		if l.band != p.band:
			continue
		var x := floori((p.x - l.origin[0]) / l.cell_size)
		var y := floori((p.y - l.origin[1]) / l.cell_size)
		if x < 0 or y < 0 or y >= l.rows.size() or x >= l.rows[y].length():
			continue
		var site := ("D" if x < 31 else "E") + str(l.band)
		if l.band == 3 and state.world.sites.has("B3"):
			if x < 3:
				site = "B3"
			elif x >= 56:
				site = "F3" if x < 59 else "G3"
		if l.band in [2, 6]:
			site = "E%d" % l.band
		if l.id == "east3":
			site = "F3"
		return _reply({"site": site, "cell": _cell(l.id, Vector2i(x, y))})
	return _reply({})


# A2 替身。只仿真本用例的中心线扫掠，角色半径由请求传递断言单独检查。
func _query(request: Dictionary) -> Dictionary:
	var c: Dictionary = request.cell
	var key := "%s:%d:%d" % [c.layout, c.x, c.y]
	var material: String = state.terrain.edits.get(key, state.world.layouts[c.layout].rows[c.y][c.x])
	return _reply({"walkable": material not in ["#", "+"] and key != blocked_cell, "material": material})


func _sweep(request: Dictionary) -> Dictionary:
	last_sweep = request.duplicate(true)
	var a: Dictionary = request.from
	var b: Dictionary = request.to
	var steps := maxi(1, ceili(maxf(absf(b.x - a.x), absf(b.y - a.y)) / 8.0))
	var safe := a
	var cell: Dictionary = _locate({"pos": a}).value.cell
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var point := {"band": a.band, "x": lerpf(a.x, b.x, t), "y": lerpf(a.y, b.y, t)}
		var location := _locate({"pos": point})
		if not location.ok or not _query(location.value).value.walkable:
			return _reply({"pos": safe, "hit": true, "cell": cell})
		safe = point
		cell = location.value.cell
	return _reply({"pos": safe, "hit": false, "cell": cell})


func _args(input: Dictionary) -> Dictionary:
	serial += 1
	var args := input.duplicate(true)
	var services := {"A1.locate": _locate, "A2.query": _query, "A2.sweep": _sweep}
	args.merge({"character_id": state.meta.character_id, "command_id": "demo-a:travel:%d" % serial,
		"services": services if real_services.is_empty() else real_services})
	return args


func _request(op: String, input := {}) -> Dictionary:
	var before: Dictionary = state.nav.duplicate(true)
	var args := _args(input)
	var result := Travel.resolve(op, state, args)
	check(state.nav == before, op + " leaves caller's nav unchanged")
	check(result.patch.is_empty() or result.patch.keys() == ["nav"], op + " owns nav only")
	if not result.ok or op == "preview_fast":
		check(result.patch.is_empty() and result.events.is_empty(), op + " failure/preview is pure")
	for i in result.events.size():
		var event: Dictionary = result.events[i]
		check(event.type == "nav.arrived" and event.source == "A8" and event.id == "%s:%d" % [args.command_id, i],
			"stable arrival ID and source")
	return result


func _apply(op: String, input := {}) -> Dictionary:
	var result := _request(op, input)
	check(result.ok, "%s %s: %s" % [op, input, result.code])
	if result.patch.has("nav"):
		state.nav = result.patch.nav
	for event in result.events:
		var p: Dictionary = event.payload
		arrivals.append("%s-%s:%s" % [p.from, p.to, p.via])
	return result


func _reject(op: String, input: Dictionary, code: String) -> void:
	var result := _request(op, input)
	check(not result.ok and result.code == code, "reject %s as %s, got %s" % [op, code, result.code])


func _move(to: Dictionary) -> void:
	_apply("move", {"to": to, "radius": 12.5})
	check(state.nav.pos == to, "arrive at %s" % to)


func _cross(id: String) -> void:
	var result := _apply("cross", {"exit_id": id})
	check(result.events.size() == 1, id + " exactly one arrival")


func _cross_to(site: String) -> void:
	for l in state.world.layouts.values():
		if l.band == state.nav.pos.band:
			for door in l.exits:
				if door.dest == site:
					_cross(door.id)
					return
	check(false, "missing exit to " + site)


# 独立四邻接，禁穿猴王巢周围两格。测试逐格发送移动意向，不把寻路结果塞入 nav。
func _path(a: Vector2i, b: Vector2i) -> Array:
	var queue := [a]
	var parent := {a: a}
	while not queue.is_empty():
		var p: Vector2i = queue.pop_front()
		if p == b:
			var route := []
			while p != a:
				route.push_front(p)
				p = parent[p]
			return route
		for d in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var q: Vector2i = p + d
			if q in parent or (absi(q.x - 15) <= 2 and absi(q.y - 8) <= 2):
				continue
			if _query({"cell": _cell("ferry4", q)}).value.walkable:
				parent[q] = p
				queue.append(q)
	return []


func _walk(a: Vector2i, b: Vector2i) -> void:
	var route := _path(a, b)
	check(state.nav.pos == _pos("ferry4", a) and not route.is_empty(), "walk from %s to %s" % [a, b])
	for p in route:
		_move(_pos("ferry4", p))


func _open(y: int, through := 33) -> void:
	if real_dig.is_valid():
		var cells := []
		for x in range(27, through + 1):
			cells.append(_cell("ferry4", Vector2i(x, y)))
		var dig: Dictionary = real_dig.call(_args({"cells": cells, "tool": "crush"}))
		check(dig.ok, "A2 opens requested strip from the adjacent shore")
		if dig.ok:
			state.terrain = dig.patch.terrain
		return
	for x in range(27, through + 1):
		state.terrain.edits["ferry4:%d:%d" % [x, y]] = "."
	state.terrain.revision += 1


func _loop(y: int) -> void:
	_start()
	var actor: Dictionary = state.actor.duplicate(true)
	_cross_to("D4")
	check(state.nav.pos == {"band": 4, "x": 352.0, "y": 224.0}, "W is a world-space cell center")
	var mark := {"pos": state.nav.pos, "label": "回井"}
	_apply("mark", mark)
	check(_apply("mark", mark).patch.is_empty(), "duplicate mark is a no-op")
	check(_path(WELL, ANCHOR).is_empty() and _path(ANCHOR, Vector2i(57, 12)).is_empty(), "initial walls intact")
	var expected := ["D3-D4:walk"]
	if y < 0:
		_walk(WELL, LEFT)
		_cross_to("D5")
		_move(state.world.sites.E5.pos)
		_cross_to("E4")
		_walk(RIGHT, GATE)
		expected.append_array(["D4-D5:walk", "D5-E5:walk", "E5-E4:walk"])
	else:
		var shore := Vector2i(26, y)
		if y <= 4:
			_walk(WELL, PLATFORM)
			_walk(PLATFORM, shore)
		else:
			_walk(WELL, shore)
		var stop := _request("move", {"to": _pos("ferry4", Vector2i(34, y)), "radius": 12.5})
		check(stop.ok and stop.value.hit and stop.value.pos.x < 27 * 64 and stop.events.is_empty(),
			"the unopened route cannot be crossed")
		_open(y)
		_walk(shore, GATE)
		expected.append("D4-E4:dig")
		for x in range(27, 34):
			check(state.nav.seen.has("ferry4:%d:%d" % [x, y]), "each opened wall cell visited")
	_walk(GATE, ANCHOR)
	check(state.nav.seen.has("ferry4:44:8"), "gate reached before anchor")
	check(state.nav.seen.has("shortcut_d4_e4") == (y >= 0), "only walked links are discovered")
	check(not state.nav.seen.has("ferry4:57:12") and not state.nav.seen.has("ferry4:15:8"), "no ship or nest")
	_cross_to("E3")
	_move(state.world.sites.D3.pos)
	expected.append_array(["E4-E3:walk", "E3-D3:walk"])
	check(arrivals == expected and state.nav.site == "D3", "first loop " + str(arrivals))
	check(state.nav.last_camp == "D3" and state.nav.seen.has("surface3:25:3"), "ground route explored")
	var seen: Dictionary = state.nav.seen.duplicate()
	state.nav = JSON.parse_string(JSON.stringify(state.nav))
	_reject("fast", {"site": "D3"}, "blocked")
	check(_apply("mark", mark).patch.is_empty(), "mark is idempotent after JSON reload")
	_move(state.world.sites.E3.pos)
	_cross_to("E4")
	if y < 0:
		_walk(ANCHOR, RIGHT)
		_cross_to("E5")
		_move(state.world.sites.D5.pos)
		_cross_to("D4")
		_walk(LEFT, WELL)
		check(state.terrain.edits.is_empty(), "both deep routes need no digging")
	else:
		_walk(ANCHOR, WELL)
		check(arrivals.back() == "E4-D4:dig", "reverse through same opening")
	_cross_to("D3")
	check(state.nav.site == "D3" and state.nav.seen.has_all(seen.keys()), "shore return keeps seen cells")
	check(state.nav.marks.size() == 1 and state.nav.marks[0].label == "回井" and state.nav.marks[0].pos.band == 4
		and state.nav.marks[0].pos.x == 352 and state.nav.marks[0].pos.y == 224, "mark survives reload and return")
	check(state.actor == actor and state.combat.status == "idle", "no boss, combat reset or resource change")
	print("A8 route y=", y, " ", arrivals)


func _footprint() -> void:
	_start()
	var spawn := {"to": state.nav.pos, "radius": 12.0}
	var first := _apply("move", spawn)
	check(first.events.is_empty() and state.nav.seen == {"D3": true, "surface3:5:3": true}, "only spawn cell known")
	check(_apply("move", spawn).patch.is_empty(), "repeated spawn is a no-op")
	var saved: Dictionary = state.nav.duplicate(true)
	_apply("mark", {"pos": state.world.sites.E3.pos, "label": "江边"})
	_apply("mark", {"pos": state.world.sites.E3.pos, "label": "渡船"})
	check(state.nav.marks.size() == 1 and state.nav.marks[0].label == "渡船", "edit a mark by position")
	check(state.nav.seen == saved.seen and state.nav.pos == saved.pos and arrivals.is_empty(), "mark reveals no route")
	_cross("well_down")
	_walk(WELL, Vector2i(26, 4))
	_open(4, 27)
	var input := {"to": _pos("ferry4", Vector2i(34, 4)), "radius": 12.5}
	var start: Dictionary = state.nav.pos
	var partial := _apply("move", input)
	check(last_sweep == {"from": start, "to": input.to, "radius": 12.5}, "A2 receives A4's radius and nav origin")
	check(partial.value.hit and partial.value.pos == state.nav.pos and state.nav.pos.x < 28 * 64,
		"only A2's safe point is applied")
	check(partial.events.is_empty() and state.nav.site == "D4" and not state.nav.seen.has("E4")
		and state.nav.seen.has("ferry4:27:4") and not state.nav.seen.has("ferry4:28:4"), "no sight past partial opening")
	_open(4)
	state.terrain.edits.erase("ferry4:30:4")
	var gap := _apply("move", input)
	check(gap.value.hit and gap.events.is_empty() and state.nav.pos.x < 30 * 64 and not state.nav.seen.has("E4"),
		"one remaining rock in the middle stops a dash")
	_open(4)
	var complete := _apply("move", input)
	check(not complete.value.hit and arrivals.back() == "D4-E4:dig" and state.nav.pos == input.to, "new breach effective")
	for x in range(28, 35):
		check(state.nav.seen.has("ferry4:%d:4" % x), "swept cell recorded")
	check(state.nav.last_camp == "D4", "walking into wilderness leaves camp intact")
	_start(true, "B3")
	_move(state.world.sites.G3.pos)
	check(arrivals == ["B3-D3:walk", "D3-E3:walk", "E3-F3:walk", "F3-G3:walk"], "dash orders every crossing")
	check(state.nav.last_camp == "G3" and state.nav.seen.has("surface3:30:3"), "dash records intermediate cells")
	_start()
	_move(_pos("surface3", Vector2i(7, 1)))
	check(state.nav.seen.has("surface3:6:2") and not state.nav.seen.has("surface3:6:3"), "diagonal misses corner cells")


func _seam() -> void:
	_start(false, "E3")
	_layout("east3", 3, ["....", "...."], [3904, 176], 32)
	_site("F3", "east3", Vector2i(3, 1))
	_link("east", "E3", "F3", "road")
	state.combat = {"status": "active", "encounter_id": "chase", "projectiles": [{"id": "p1"}]}
	var battle: Dictionary = state.combat.duplicate(true)
	_move(state.world.sites.F3.pos)
	check(state.nav.seen.has_all(["surface3:60:3", "east3:0:1", "east3:1:1", "east3:2:1", "east3:3:1"]),
		"seam between 64-unit and 32-unit layouts has no gaps")
	_move(state.world.sites.E3.pos)
	check(arrivals == ["E3-F3:walk", "F3-E3:walk"] and state.combat == battle, "chase survives both crossings")
	state.world.links.pop_back()
	_reject("move", {"to": state.world.sites.F3.pos, "radius": 8}, "blocked")


func _read_only() -> void:
	_start()
	for key in ["pos", "seen", "marks", "ropes"]:
		state.nav[key].make_read_only()
	state.nav.make_read_only()
	var input := _args({"exit_id": "well_down", "command_id": "demo-a:well:1"})
	var one := Travel.resolve("cross", state, input)
	var two := Travel.resolve("cross", state, input)
	check(one.ok and one == two and one.events == [{"id": "demo-a:well:1:0", "type": "nav.arrived", "source": "A8",
		"payload": {"from": "D3", "to": "D4", "via": "walk"}}], "same input yields same arrival for X deduplication")
	_apply("mark", {"pos": state.nav.pos, "label": "枯井"})
	check(state.nav.marks.size() == 1 and state.nav.seen.is_empty(), "read-only marks are copied before editing")
	_apply("preview_fast", {"site": "E3"})
	state.world.camps.erase("E3")
	_reject("fast", {"site": "E3", "confirmed": true}, "blocked")


func _invalid() -> void:
	_start()
	var before := state.duplicate(true)
	_reject("teleport", {}, "unsupported")
	_reject("move", {"to": state.world.sites.D4.pos, "radius": 1}, "bad_input")
	_reject("move", {"to": state.nav.pos, "radius": -1}, "bad_input")
	_reject("move", {"to": {"band": 3, "x": NAN, "y": 224}, "radius": 1}, "bad_input")
	_reject("move", {"to": state.nav.pos, "radius": INF}, "bad_input")
	_reject("mark", {"pos": state.nav.pos, "label": "  "}, "bad_input")
	_reject("mark", {"pos": {"band": 3, "x": -0.01, "y": 0}, "label": "界外"}, "bad_input")
	_reject("fast", {"site": "E3", "character_id": "demo-b"}, "stale")
	_reject("fast", {"site": "E3", "command_id": ""}, "bad_input")
	_reject("fast", {"site": "E3", "confirmed": "true"}, "bad_input")
	_reject("cross", {"exit_id": "anchor_down"}, "blocked")
	_reject("cross", {"exit_id": ""}, "bad_input")
	_reject("cross", {"exit_id": "well_up"}, "blocked")
	_reject("lower_rope", {}, "unmet")
	blocked_cell = "surface3:5:3"
	_reject("move", {"to": state.nav.pos, "radius": 12}, "blocked")
	blocked_cell = ""
	state.nav.marks = [{}]
	_reject("mark", {"pos": state.nav.pos, "label": "损坏的标记"}, "bad_input")
	state.nav.marks = []
	for site in ["D3", "E4", "D5", "E5", "B3", "M", "F", "S", "mines", "ferry4:55:4"]:
		_reject("preview_fast", {"site": site}, "blocked")
		_reject("fast", {"site": site, "confirmed": true}, "blocked")
	check(state == before, "invalid commands have no side effects")
	blocked_cell = "ferry4:5:3"
	_reject("cross", {"exit_id": "well_down"}, "blocked")
	_reject("fast", {"site": "D4"}, "blocked")
	blocked_cell = ""
	var exit_to: Dictionary = state.world.layouts.surface3.exits[0].to
	exit_to.y = 0
	_reject("cross", {"exit_id": "well_down"}, "blocked")
	exit_to.y = 100
	_reject("cross", {"exit_id": "well_down"}, "blocked")
	exit_to.y = 3
	_reject("cross", {"exit_id": "well_down", "services": {"A1.locate": _locate}}, "blocked")
	_reject("move", {"to": state.nav.pos, "radius": 2, "services": {"A1.locate": _locate}}, "blocked")
	state.nav.site = "E3"
	_reject("fast", {"site": "D4", "confirmed": true}, "stale")
	state.nav.site = "D3"
	check(state == before, "blocked landings preserve world and location")
	_cross("well_down")
	_reject("cross", {"exit_id": "well_down"}, "blocked")
	_reject("cross", {"exit_id": "left_down"}, "blocked")


func _fast_pairs(count: int) -> void:
	var pairs := {}
	for a in CAMPS.slice(0, count):
		for b in CAMPS.slice(0, count):
			if a == b:
				continue
			_start(count == 7, a)
			var before := state.duplicate(true)
			var preview := _apply("preview_fast", {"site": b})
			check(preview.value == {"site": b, "requires_confirmation": false, "losses": []}
				and state == before, "free read-only preview " + a + " -> " + b)
			var result := _apply("fast", {"site": b, "confirmed": false})
			var direction: String = a + "-" + b
			check(state.nav.pos == state.world.sites[b].pos and state.nav.site == b and state.nav.last_camp == b,
				"safe camp " + direction)
			check(state.nav.seen.size() == 4 and state.nav.seen.has_all([a, b]), "fast reveals only endpoints")
			if result.ok and arrivals == [direction + ":fast"]:
				pairs[direction] = true
	check(pairs.size() == (42 if count == 7 else 6), "all directed non-self travel options")
	print("A8 camps=", count, " directed=", pairs.size())


func _repeat(full: bool) -> void:
	_start(full)
	var dest := "D1" if full else "E3"
	var before := state.duplicate(true)
	for i in range(100):
		_apply("fast", {"site": dest})
		_apply("fast", {"site": "D3"})
		check(state.actor == before.actor and state.water == before.water and state.combat == before.combat
			and state.terrain == before.terrain and state.meta == before.meta and state.world == before.world,
			"round trip %d: hp, essence, feeding, cooldowns, stall, supplies, rests and water" % (i + 1))
	check(arrivals.size() == 200 and state.nav.pos == before.nav.pos, "100 round trips return to original point")
	print("A8 D3 <-> ", dest, " round_trips=", arrivals.size() / 2)


# 简化的 X 事务和 A4.finish 替身。先暂存撤出，落地失败时不发布任何变化或事件。
func _try_retreat(confirmed: bool, can_retreat: bool, can_land: bool) -> Array:
	var preview := _request("preview_fast", {"site": "E3"})
	if not preview.ok or not preview.value.requires_confirmation or not confirmed or not can_retreat:
		return []
	var candidate := state.duplicate()
	candidate.combat = {"status": "retreat", "encounter_id": state.combat.encounter_id}
	blocked_cell = "" if can_land else "surface3:54:3"
	var reply := Travel.resolve("fast", candidate, _args({"site": "E3", "confirmed": true}))
	blocked_cell = ""
	if not reply.ok:
		check(reply.patch.is_empty() and reply.events.is_empty() and reply.code == "blocked", "A8 refuses stale landing")
		return []
	candidate.nav = reply.patch.nav
	state = candidate
	return ["encounter.finished:retreat", reply.events[0].type + ":" + reply.events[0].payload.via]


func _combat() -> void:
	_start(false, "D4")
	state.combat = {"status": "active", "encounter_id": "demo-a:monkey:1",
		"entities": [{"id": "monkey:01", "hp": 2}]}
	check(_apply("preview_fast", {"site": "E3"}).value.losses == ["未完成挑战的额外奖励"], "default retreat warning")
	state.combat.losses = ["猴王限时额外奖励", "无伤额外奖励"]
	var before := state.duplicate(true)
	var preview := _apply("preview_fast", {"site": "E3"})
	check(preview.value == {"site": "E3", "requires_confirmation": true, "losses": state.combat.losses},
		"active encounter lists bonus losses")
	_reject("fast", {"site": "E3", "confirmed": false}, "unmet")
	_reject("fast", {"site": "E3", "confirmed": true}, "unmet")
	_reject("return_camp", {}, "unmet")
	check(_try_retreat(false, true, true).is_empty() and state == before, "cancel preserves encounter")
	check(_try_retreat(true, false, true).is_empty() and state == before, "A4 failure preserves encounter")
	check(_try_retreat(true, true, false).is_empty() and state == before, "A8 failure preserves encounter")
	check(_try_retreat(true, true, true) == ["encounter.finished:retreat", "nav.arrived:fast"]
		and state.combat.status == "retreat" and state.nav.site == "E3", "commit both, retreat then arrival")
	check(state.actor == before.actor, "retreat and travel never pay out or heal")
	_cross("anchor_down")
	check(state.nav.last_camp == "E3", "last used camp survives exit to wilderness")
	state.combat = {"status": "defeat"}
	blocked_cell = "surface3:54:3"
	_reject("return_camp", {}, "blocked")
	blocked_cell = ""
	_apply("return_camp", {"site": "D3"})
	check(state.nav.site == "E3" and arrivals.back() == "E4-E3:defeat" and state.actor == before.actor,
		"defeat uses last camp, no user-selected destination, no refill")
	check(_apply("return_camp").events.is_empty(), "repeat return at camp emits nothing")
	check(not _apply("preview_fast", {"site": "D3"}).value.requires_confirmation, "defeat is no longer active")
	_apply("fast", {"site": "D3"})
	check(state.nav.site == "D3" and state.combat.status == "defeat", "no combat status reset needed")
	state.combat = {"status": "idle"}
	_move(_pos("surface3", Vector2i(40, 3)))
	check(state.nav.site == "E3" and state.nav.last_camp == "D3", "passing region boundary is not using camp")
	_apply("return_camp")
	check(state.nav.site == "D3" and arrivals.back() == "E3-D3:defeat", "wild death while idle")


func _rope() -> void:
	_start(true, "E6")
	_reject("lower_rope", {}, "unmet")
	_reject("cross", {"exit_id": "jet", "via": "lift"}, "unmet")
	state.water.lift_ready = true
	_cross("jet")
	_reject("cross", {"exit_id": "jet"}, "unmet")
	var top: Dictionary = state.nav.pos
	_move(_pos("extra2", Vector2i(2, 1)))
	_reject("lower_rope", {}, "unmet")
	_move(top)
	check(_apply("lower_rope").events.is_empty(), "lowering alone is not travel")
	_reject("lower_rope", {}, "already_claimed")
	var saved := JSON.stringify(state.nav)
	state.nav = JSON.parse_string(saved)
	state.water.lift_ready = false
	_cross("jet")
	_cross("jet")
	check(arrivals == ["E6-E2:lift", "E2-E6:rope", "E6-E2:rope"], "saved rope never counts as steam lift")
	check(state.nav.ropes == {"E6-E2": true} and state.nav.last_camp == "D3", "saved rope and camp")
	state.water.lift_ready = true
	_cross("jet")
	_cross("jet")
	check(arrivals.slice(-2) == ["E2-E6:rope", "E6-E2:lift"], "down uses rope, a new powered ascent uses steam")
	_start(true, "E6")
	state.meta.character_id = "demo-b"
	state.meta.seed = 17
	_reject("cross", {"exit_id": "jet"}, "unmet")
	check(state.nav.seen.is_empty() and state.nav.ropes.is_empty(), "no character bleed")


func _loops() -> void:
	_loop(3)
	_loop(4)
	_loop(9)
	_loop(10)
	_loop(-1)


# 可选复测：A1/A2 在工作区可用时以 -- --with-a1-a2 追加。默认仍可完全独立运行。
func _with_real_ports() -> void:
	var world_port = load("res://rules/growth/world/port.gd")
	var terrain_port = load("res://rules/growth/terrain/port.gd")
	real_services = {
		"A1.locate": func(request): return world_port.resolve("locate", state, request),
		"A2.sweep": func(request): return terrain_port.resolve("sweep", state, request),
		"A2.query": func(request): return terrain_port.resolve("query", state, request),
	}
	real_dig = func(request): return terrain_port.resolve("dig", state, request)
	for seed_value in [0, 17]:
		var spec := {"profile": "slice", "seed": seed_value, "generator_version": 1}
		var built: Dictionary = world_port.resolve("build", {}, spec)
		check(built.ok, "A1 builds the seed-%d slice" % seed_value)
		if not built.ok:
			continue
		real_world = built.patch.world
		print("A8 additional A1/A2 routes (build, locate, dig, sweep, query) seed=", seed_value)
		_loops()
		_fast_pairs(3)
		_repeat(false)


func _run() -> void:
	_loops()
	_footprint()
	_seam()
	_read_only()
	_invalid()
	_fast_pairs(3)
	_fast_pairs(7)
	_repeat(false)
	_repeat(true)
	_combat()
	_rope()
	if "--with-a1-a2" in OS.get_cmdline_user_args():
		_with_real_ports()
	print("growth_a8 checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
