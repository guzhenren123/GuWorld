extends SceneTree

const Terrain = preload("res://rules/growth/terrain/port.gd")
const ROWS := [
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

var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func _initialize() -> void:
	_openings()
	_advance()
	_last_rock()
	_bypass()
	_cabin_and_restore()
	_invalid()
	_sink()
	_seams()
	_collision()
	_water_and_bridges()
	print("GROWTH_A2 checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _cell(x: int, y: int, id := "ferry4") -> Dictionary:
	return {"layout": id, "x": x, "y": y}


func _pos(x: float, y: float, band := 4) -> Dictionary:
	return {"band": band, "x": x, "y": y}


func _center(x: int, y: int) -> Dictionary:
	return _pos(x * 64 + 32, y * 64 + 32)


func _layout(id: String, rows: Array, origin := [0, 0], size := 64, band := 4) -> Dictionary:
	return {"id": id, "band": band, "origin": origin, "cell_size": size, "rows": rows, "exits": []}


func _state() -> Dictionary:
	var ferry := _layout("ferry4", ROWS.duplicate())
	ferry.exits = [{"id": "well_up", "from": _cell(5, 3), "to": _cell(5, 3, "surface3"), "dest": "D3"}]
	return {
		"meta": {"schema": 1, "character_id": "demo-a", "seed": 0, "generator_version": 1, "tick": 0},
		"world": {"layouts": {"ferry4": ferry}, "camps": ["D4"], "sites": {"D4": {"pos": _center(5, 3)}}},
		"terrain": {"revision": 0, "edits": {}, "bridges": {}},
		"water": {"gate": "west", "levels": {}, "ice": {}, "charge": {}, "reservoirs": {}, "lift_ready": false},
	}


func _strip(y: int, x := 27, width := 7) -> Array:
	var cells := []
	for i in range(x, x + width):
		cells.append(_cell(i, y))
	return cells


func _query(s: Dictionary, c: Dictionary, services := {}) -> Dictionary:
	var r := Terrain.resolve("query", s, {"cell": c, "services": services})
	check(r.ok and r.code == "ok" and r.patch.is_empty() and r.events.is_empty(), "read cell %s" % c)
	return r.value


func _move(s: Dictionary, op: String, a: Dictionary, b: Dictionary, radius := 0.0, services := {}) -> Dictionary:
	var args := {"from": a, "to": b, "services": services}
	if op != "trace":
		args.radius = radius
	var r := Terrain.resolve(op, s, args)
	check(r.patch.is_empty() and r.events.is_empty(), "read-only " + op)
	return r


func _command(cells: Array, mode: String, id: String) -> Dictionary:
	var field := "tool" if mode in ["basic", "crush", "sink"] else "mode"
	return {"cells": cells, field: mode, "character_id": "demo-a", "command_id": "demo-a:" + id}


func _commit(s: Dictionary, args: Dictionary, expected: Array) -> Dictionary:
	var before := s.duplicate(true)
	var op := "dig" if args.has("tool") else "bridge"
	var r := Terrain.resolve(op, s, args)
	check(s == before, op + " keeps input state immutable")
	check(r.ok and r.code == "ok" and r.patch.keys() == ["terrain"], "%s patch %s" % [op, r.code])
	if not r.ok:
		return r
	var revision: int = s.get("terrain", {}).get("revision", 0) + 1
	check(r.patch.terrain.size() == 3 and r.patch.terrain.revision == revision
		and r.patch.terrain.edits is Dictionary and r.patch.terrain.bridges is Dictionary,
		"complete terrain replacement")
	var event := {"id": args.command_id + ":0", "type": "terrain.changed", "source": "A2",
		"payload": {"revision": revision, "cells": expected}}
	check(r.events == [event] and r.value.cells == expected, "one stable event per real change")
	s.terrain = r.patch.terrain
	return r


func _reject(s: Dictionary, op: String, args: Dictionary, code := "bad_input", reason := "") -> void:
	var before := s.duplicate(true)
	var r := Terrain.resolve(op, s, args)
	check(not r.ok and r.code == code and (reason.is_empty() or r.value.get("reason") == reason),
		"%s expected %s %s, got %s" % [op, code, reason, r])
	check(r.patch.is_empty() and r.events.is_empty() and s == before, "atomic refusal " + op)


func _route(s: Dictionary, a: Dictionary, b: Dictionary, steps: int, avoid := false) -> void:
	var path := _move(s, "path", a, b, 16)
	if steps < 0:
		check(not path.ok and path.code == "blocked" and path.value.cells.is_empty(), "disconnected")
		return
	check(path.ok and path.value.cells.size() == steps + 1, "shortest path %s to %s: %d steps" % [a, b, steps])
	if not path.ok:
		return
	var prev := a
	for i in path.value.cells.size():
		var c: Dictionary = path.value.cells[i]
		var point := _center(c.x, c.y)
		if avoid:
			check(abs(c.x - 15) > 2 or abs(c.y - 8) > 2, "never step inside monkey exclusion")
		var distance: float = absf(point.x - prev.x) + absf(point.y - prev.y)
		check(c.layout == "ferry4" and distance == (0 if i == 0 else 64), "four-neighbor path")
		var segment := _move(s, "sweep", prev, point, 16)
		check(segment.ok and not segment.value.hit and segment.value.pos == point, "path step is physically traversable")
		prev = point
	check(_center(path.value.cells[0].x, path.value.cells[0].y) == a and prev == b, "both endpoints included")


func _passage(s: Dictionary, y: int, wall_x: int, end_x: int, first_hit: int) -> void:
	var a := _center(wall_x - 1, y)
	var b := _center(end_x, y)
	var sweep := _move(s, "sweep", a, b, 12)
	var ray := _move(s, "trace", a, b)
	var point := _move(s, "sweep", a, b)
	check(sweep.ok and ray.ok and point.ok, "legal queries at row %d" % y)
	if first_hit < 0:
		check(not sweep.value.hit and sweep.value.pos == b and not point.value.hit, "dash and projectile use new gap")
		check(ray.value.clear and ray.value.hit_cell.is_empty(), "new line of sight")
	else:
		var obstacle := _cell(first_hit, y)
		check(sweep.value.hit and sweep.value.cell == obstacle and sweep.value.reason == "wall", "first obstacle")
		check(abs(sweep.value.pos.x - (first_hit * 64 - 12)) < 0.01, "radius stops at wall")
		check(point.value.hit and point.value.cell == obstacle and point.value.pos.x < first_hit * 64, "no tunneling")
		check(not ray.value.clear and ray.value.hit_cell == obstacle, "wall stops sight")


func _openings() -> void:
	for y in [3, 9]:
		var s := _state()
		var initial := s.duplicate(true)
		var c := _cell(27, y)
		var before := _query(s, c)
		check(before == {"material": "+", "walkable": false, "opaque": true, "wet": false,
			"destructible": true}, "brittle wall")
		_route(s, _center(5, 3), _center(54, 3), -1)
		_passage(s, y, 27, 34, 27)
		check(s == initial, "no writes during queries")
		var first := _command([c, c], "basic", "dig:1")
		var result := _commit(s, first, [c])
		var after := _query(s, c)
		check(after == {"material": ".", "walkable": true, "opaque": false, "wet": false, "destructible": false}, "new floor")
		check(s.terrain.edits == {"ferry4:27:%d" % y: "."}, "sparse glyph diff")
		_reject(s, "dig", first, "already_claimed")
		_reject(s, "dig", _command([c], "basic", "new-hit"), "already_claimed")
		_passage(s, y, 27, 34, 28)
		_route(s, _center(5, 3), _center(54, 3), -1)
		if y == 3:
			print("A2 first cut: ", before, " -> ", after, " patch=", result.patch, " event=", result.events[0])
			for x in range(28, 34):
				_commit(s, _command([_cell(x, y)], "basic", "dig:%d" % (x - 26)), [_cell(x, y)])
		else:
			_commit(s, _command(_strip(y), "crush", "dig:2"), _strip(y, 28, 6))
		_passage(s, y, 27, 34, -1)
		_passage(s, 9 if y == 3 else 3, 27, 34, 27)
		var steps := 53 if y == 3 else 61
		_route(s, _center(5, 3), _center(54, 3), steps)
		_route(s, _center(54, 3), _center(5, 3), steps)
		_route(s, _center(54, 3), _center(57, 12), -1)
		check(_move(s, "sweep", _center(26, y), _center(34, y), 33).value.hit, "oversized actor stops")
		check(not _move(s, "path", _center(26, y), _center(34, y), 33).ok, "no oversized route")
		print("A2 row=", y, " W-A steps=", steps, " open edits=", s.terrain.edits.size())


func _advance() -> void:
	# A8 stand-in: only advance after the next sweep succeeds. Start each
	# passage on a fresh map and check the next unbroken cell after every hit.
	var steps := {3: 53, 4: 51, 9: 61, 10: 63}
	for y in steps:
		var s := _state()
		s.nav = {"pos": _center(26, y)}
		for x in range(27, 34):
			var c := _cell(x, y)
			var target := _center(34, y)
			var blocked := _move(s, "sweep", s.nav.pos, target, 28)
			check(blocked.value.hit and blocked.value.cell == c, "next face blocks the body")
			check(_move(s, "trace", s.nav.pos, target).value.hit_cell == c, "attack reaches only the next face")
			if x == 27 and y == 3:
				print("A2 before dash: ", blocked.value)
			var cmd := _command([c], "basic", "walk:%d:%d" % [y, x])
			_commit(s, cmd, [c])
			if x < 33:
				_route(s, _center(5, 3), _center(54, 3), -1)
			var step := _move(s, "sweep", s.nav.pos, _center(x, y), 28)
			check(not step.value.hit and step.value.pos == _center(x, y), "advance through one basic cut")
			s.nav.pos = step.value.pos
		_passage(s, y, 27, 34, -1)
		_route(s, _center(5, 3), _center(54, 3), steps[y])
		check(s.terrain.revision == 7 and s.terrain.edits.size() == 7, "seven hits make one passage")


func _last_rock() -> void:
	for y in [3, 10]:
		var s := _state()
		# Stub the deeper end of A3's variable shallow-water range on the west bank.
		for x in range(22, 27):
			s.water.levels["ferry4:%d:10" % x] = 1.15
		for x in [27, 31]:
			var cells := _strip(y, x, 3)
			_commit(s, _command(cells, "crush", "side:%d" % x), cells)
		var loaded := _state()
		loaded.terrain = JSON.parse_string(JSON.stringify(s.terrain))
		loaded.water = s.water.duplicate(true)
		_passage(loaded, y, 27, 34, 30)
		_route(loaded, _center(5, 3), _center(54, 3), -1)
		var c := _cell(30, y)
		var nav := {"pos": _center(29, y)}
		loaded.nav = nav
		_commit(loaded, _command([c], "basic", "finish"), [c])
		if y == 10:
			loaded.water.levels["ferry4:30:10"] = 0.55
			check(_query(loaded, c).wet and loaded.terrain.edits["ferry4:30:10"] == ".", "reflow over a dry edit")
		_passage(loaded, y, 27, 34, -1)
		_route(loaded, _center(5, 3), _center(54, 3), 53 if y == 3 else 63)
		check(nav.pos == _center(29, y), "dig does not advance the authoritative foot position")


func _bypass() -> void:
	var s := _state()
	# Test-only exclusion square around M, without touching the real layout or terrain.
	var rows: Array = s.world.layouts.ferry4.rows
	for y in range(6, 11):
		rows[y] = rows[y].left(13) + "#####" + rows[y].substr(18)
	_route(s, _center(5, 3), _center(22, 13), 27, true)
	_route(s, _center(37, 13), _center(54, 3), 27, true)
	check(s.terrain.revision == 0 and ROWS[8][15] == "M", "unmodified no-dig bypass")


func _cabin_and_restore() -> void:
	var s := _state()
	s.erase("terrain")
	var anchor := _center(54, 3)
	var ship := _center(57, 12)
	_route(s, anchor, ship, -1)
	_passage(s, 11, 51, 56, 51)
	var cabin := _strip(11, 51, 5)
	var cmd := _command(cabin, "crush", "cabin")
	_commit(s, cmd, cabin)
	_passage(s, 11, 51, 56, -1)
	_route(s, anchor, ship, 24)
	_route(s, _center(5, 3), anchor, -1)
	for y in [3, 9]:
		var wall := _strip(y) + _strip(y + 1)
		_commit(s, _command(wall, "crush", "open:%d" % y), wall)
	var loaded := _state()
	loaded.terrain = JSON.parse_string(JSON.stringify(s.terrain))
	_reject(loaded, "dig", cmd, "already_claimed")
	check(loaded.terrain.revision == 3 and loaded.terrain.edits.size() == 33, "three changes, 33 glyphs")
	_route(loaded, _center(5, 3), anchor, 51)
	_route(loaded, anchor, ship, 24)
	for y in [3, 4, 9, 10]:
		_passage(loaded, y, 27, 34, -1)
	_passage(loaded, 11, 51, 56, -1)
	var count := 0
	for y in 15:
		check(ROWS[y].length() == 61, "sample width")
		for x in 61:
			var q := _query(loaded, _cell(x, y))
			check(q.walkable == (ROWS[y][x] != "#"), "only hard rock remains")
			if q.walkable and _move(loaded, "path", _center(5, 3), _center(x, y), 12).ok:
				count += 1
	check(count == 498, "each open cell reachable from W after save/load")
	print("A2 loaded: connected=", count, " revision=", loaded.terrain.revision)
	var other := _state()
	other.meta.character_id = "demo-b"
	other.meta.seed = 17
	_route(other, _center(5, 3), anchor, -1)
	_reject(other, "dig", cmd, "stale")
	var blank := _state()
	blank.terrain.bridges = []
	check(not _query(blank, cabin[0]).walkable and blank.terrain.bridges is Array, "read blank legacy bridge list")
	_commit(blank, cmd, cabin)
	check(blank.terrain.bridges == {}, "write canonical bridge map at next change")
	blank.terrain.bridges = ["unknown"]
	_reject(blank, "query", {"cell": cabin[0]}, "bad_input", "state")


func _invalid() -> void:
	var s := _state()
	var c := _cell(27, 3)
	for invalid in [null, 1, {}, _cell(-1, 0), _cell(61, 1), _cell(5, 15), _cell(2, 1, "lost"),
			{"layout": "ferry4", "x": 27.25, "y": 3}, {"layout": "ferry4", "x": "27", "y": 3}]:
		_reject(s, "query", {"cell": invalid})
		_reject(s, "dig", _command([c, invalid], "crush", "invalid"))
	var w := _center(5, 3)
	for op in ["sweep", "path", "trace"]:
		for invalid in [null, {}, c, _pos(INF, 0), _pos(NAN, 0), _pos(0, 0, 7)]:
			_reject(s, op, {"from": w, "to": invalid})
		_reject(s, op, {"from": _pos(-0.5, 224), "to": w})
		_reject(s, op, {"from": w, "to": _pos(w.x, w.y, 3)}, "blocked", "different_band")
	for radius in [-1, "1", NAN, INF]:
		_reject(s, "sweep", {"from": w, "to": w, "radius": radius})
		_reject(s, "path", {"from": w, "to": w, "radius": radius})
	_reject(s, "move", {}, "unsupported")
	_reject(s, "dig", {"cells": [c], "tool": "basic"})
	_reject(s, "dig", _command([], "basic", "empty"))
	_reject(s, "dig", _command([c], "bad_tool", "bad"))
	_reject(s, "dig", _command([_cell(5, 3)], "crush", "well"), "blocked", "protected")
	_reject(s, "dig", _command([c, _cell(27, 2)], "crush", "solid"), "blocked", "material")
	_reject(s, "dig", _command([c, _cell(28, 3)], "basic", "single"), "blocked", "out_of_range")
	_reject(s, "dig", _command([c, _cell(29, 3)], "crush", "skip"), "blocked", "out_of_range")
	_reject(s, "dig", _command(_strip(3) + _strip(9), "crush", "both"), "blocked", "out_of_range")
	s.nav = {"pos": w}
	_reject(s, "dig", _command([c], "basic", "far"), "blocked", "out_of_range")
	var bad_origin := _command([c], "basic", "bad:origin")
	bad_origin.from = null
	_reject(s, "dig", bad_origin, "bad_input", "position")
	s.nav.pos = _center(26, 3)
	_reject(s, "dig", _command([_cell(28, 3)], "basic", "behind"), "blocked", "out_of_range")
	s.world.sites.D4.pos = _center(27, 3)
	check(not _query(s, c).destructible, "camp overrides base rock")
	_reject(s, "dig", _command([c], "basic", "camp"), "blocked", "protected")
	s.world.sites.D4.pos = w
	_commit(s, _command([c], "basic", "near"), [c])
	s.nav.pos = w
	var impact := _command([_cell(28, 3)], "basic", "projectile")
	impact.from = _center(28, 3)
	s.terrain.edits.make_read_only()
	s.terrain.bridges.make_read_only()
	s.terrain.make_read_only()
	_commit(s, impact, impact.cells)
	for bad in [{"layouts": {}}, {"layouts": {"a": _layout("a", [".", ".."])}},
			{"layouts": {"a": _layout("a", ["."], [0, 0], 0)}},
			{"layouts": {"a": _layout("a", ["."]), "b": _layout("b", ["."])}}]:
		_reject({"world": bad}, "query", {"cell": _cell(0, 0, "a")}, "bad_input", "state")


func _sink() -> void:
	var s := _state()
	var c := _cell(27, 3)
	var cmd := _command([c], "sink", "sink:1")
	_reject(s, "dig", cmd, "blocked", "no_landing")
	var lower := _layout("river5", ["#+"], [1728, 192], 64, 5)
	s.world.layouts.river5 = lower
	_reject(s, "dig", cmd, "blocked", "no_landing")
	lower.rows = [".+"]
	s.water.levels["river5:0:0"] = 2
	_reject(s, "dig", cmd, "blocked", "no_landing")
	s.water.levels.clear()
	s.nav = {"pos": _center(26, 3)}
	var wrong := _cell(1, 0, "river5")
	_reject(s, "dig", _command([wrong], "basic", "below"), "blocked", "different_band")
	_reject(s, "dig", _command([c, wrong], "crush", "mixed"), "blocked", "different_band")
	var r := _commit(s, cmd, [c])
	check(r.value.landing == _cell(0, 0, "river5") and s.terrain.edits == {"ferry4:27:3": "v"},
		"only the upper cell changes; return the real lower landing")
	check(_query(s, c).walkable and _query(s, wrong).destructible, "lower terrain preserved")
	_reject(s, "trace", {"from": _center(27, 3), "to": _pos(1760, 224, 5)}, "blocked", "different_band")
	_reject(s, "dig", cmd, "already_claimed")


func _seams() -> void:
	var left := _layout("left", ["..."], [-24, 0], 8)
	var right := _layout("right", ["+.."], [0, 0], 8)
	var s := {"world": {"layouts": {"left": left, "right": right}}}
	var a := _pos(-20, 4)
	var b := _pos(20, 4)
	var seam := _cell(0, 0, "right")
	_reject(s, "path", {"from": a, "to": b}, "blocked", "no_path")
	var before := _move(s, "sweep", a, b, 3)
	check(before.value.cell == seam and abs(before.value.pos.x + 3) < 0.01, "seam respects radius before crossing")
	check(_move(s, "trace", a, b).value.hit_cell == seam, "seam uses neighbor wall")
	_commit(s, _command([seam], "basic", "edge"), [seam])
	for radius in [0, 3, 4]:
		check(not _move(s, "sweep", a, b, radius).value.hit, "seam clears at radius %d" % radius)
		check(_move(s, "path", b, a, radius).value.cells.size() == 6, "cross seam in reverse")
	check(_move(s, "trace", a, b).value.clear, "sight across layouts")
	var step := _move(s, "path", _pos(-0.01, 4), _pos(0, 4))
	check(step.value.cells == [_cell(2, 0, "left"), seam], "floor at negative world x, half-open cells")
	var out := _move(s, "sweep", b, _pos(90, 4), 2)
	check(out.value.hit and out.value.reason == "boundary" and abs(out.value.pos.x - 22) < 0.01, "stop at unloaded edge")
	var third := _layout("east", ["..."], [24, 0], 8)
	var distant := _pos(44, 4)
	var three := {"world": {"layouts": {"left": left, "right": right, "east": third}}}
	check(_move(three, "sweep", a, distant, 2).value.cell == seam, "middle layout blocks fast dash")
	check(_move(three, "trace", distant, a).value.hit_cell == seam, "middle layout blocks long shot")
	_commit(three, _command([seam], "basic", "three"), [seam])
	check(_move(three, "sweep", a, distant, 2).value.pos == distant, "cross three layouts in one step")
	check(_move(three, "trace", distant, a).value.clear, "three layout sight restored")
	check(_move(three, "path", a, distant, 2).value.cells.size() == 9, "chase across two seams")
	right.origin = [4, 0]
	var gap := _move(s, "sweep", a, b, 1)
	check(gap.value.hit and gap.value.reason == "boundary" and abs(gap.value.pos.x + 1) < 0.01, "no jumping a gap")
	check(not _move(s, "trace", a, b).value.clear and not _move(s, "path", a, b).ok, "gap splits regions")
	right.origin = [0, 0]
	right.cell_size = 4
	right.rows = ["..", ".."]
	for y in [2, 6]:
		var path := _move(s, "path", _pos(-4, 4), _pos(2, y), 1)
		check(path.ok and path.value.cells.size() == 2, "coarse edge meets both finer cells")
	right.origin = [0, 8]
	check(not _move(s, "path", _pos(-4, 4), _pos(2, 10)).ok, "corner contact is not a seam")
	var top := _layout("top", ["..", ".+"], [0, -16], 8)
	var bottom := _layout("bottom", [".+", ".."], [0, 0], 8)
	var vertical := {"world": {"layouts": {"top": top, "bottom": bottom}}}
	var cells := [_cell(1, 1, "top"), _cell(1, 0, "bottom")]
	var south := _pos(12, 12)
	var north := _pos(12, -12)
	check(_move(vertical, "sweep", south, north, 3).value.cell == cells[1], "first vertical obstacle")
	_commit(vertical, _command(cells, "crush", "seam"), cells)
	check(_move(vertical, "path", south, north, 3).value.cells.size() == 4, "vertical neighbors after a shared cut")
	check(not _move(vertical, "sweep", north, south, 3).value.hit, "vertical seam swept in reverse")


func _collision() -> void:
	var box := _layout("box", [".....", ".....", "..#..", ".....", "....."], [0, 0], 10)
	var s := {"world": {"layouts": {"box": box}}}
	var a := _pos(10, 10)
	var b := _pos(40, 40)
	var corner := _move(s, "sweep", a, b, 2)
	check(corner.value.hit and abs(corner.value.pos.x - (20 - sqrt(2.0))) < 0.01, "disk hits rounded corner")
	check(not _move(s, "sweep", a, _pos(18.5, 18.5), 2).value.hit, "expanded box corner alone is not a collision")
	check(not _move(s, "sweep", corner.value.pos, a, 2).value.hit, "can retreat from safe stop")
	check(not _move(s, "sweep", _pos(5, 18), _pos(45, 18), 2).value.hit, "tangent may slide")
	check(_move(s, "sweep", _pos(5, 18.01), _pos(45, 18.01), 2).value.hit, "near-tangent disk hits")
	check(_move(s, "trace", _pos(15, 25), _pos(25, 15)).value.hit_cell == _cell(2, 2, "box"), "diagonal crack")
	check(_move(s, "trace", _pos(15, 24.9), _pos(25, 14.9)).value.clear, "clear near diagonal")
	check(_move(s, "path", _pos(12, 12), _pos(13, 14), 1).value.cells == [_cell(1, 1, "box")], "same cell")
	check(_move(s, "sweep", _pos(25, 25), _pos(25, 25)).value.hit, "stationary in rock")
	check(not _move(s, "sweep", a, a, 2).value.hit, "stationary on floor")
	check(not _move(s, "path", a, b, 100).ok, "body cannot fit the map")
	var reverse := _move(s, "sweep", _pos(45, 25), _pos(5, 25), 1)
	check(reverse.value.hit and abs(reverse.value.pos.x - 31) < 0.01, "first contact moving west")
	check(not _move(s, "path", _pos(19, 25), _pos(15, 25), 2).ok, "off-center start overlaps wall")
	check(not _move(s, "path", _pos(15, 25), _pos(19, 25), 2).ok, "off-center goal overlaps wall")
	_disk_cases(s)
	var flat := _layout("flat", [".".repeat(61), "#".repeat(61)])
	var bank := {"world": {"layouts": {"flat": flat}}}
	var skim := _move(bank, "sweep", _pos(32, 63.9), _pos(3872, 64.1))
	check(skim.value.hit and skim.value.pos.y < 64, "glancing projectile stays on floor after float rounding")
	check(not _move(bank, "sweep", skim.value.pos, _pos(32, 63.9)).value.hit, "no sticking to the bank")
	flat.origin = [65536, -65536]
	var shifted := _move(bank, "sweep", _pos(65568, -65504), _pos(65568, -65440))
	check(shifted.value.hit and shifted.value.cell == _cell(0, 1, "flat"), "point sweep far from world origin")


func _disk_cases(s: Dictionary) -> void:
	# Independent oracle: minimum separation of the complete segment from each
	# edge of the 10-unit obstacle. Both endpoints stay inside the outer bounds.
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var corners := [Vector2(20, 20), Vector2(30, 20), Vector2(30, 30), Vector2(20, 30)]
	for i in 120:
		var p := Vector2(rng.randf_range(6, 14), rng.randf_range(6, 44))
		var q := Vector2(rng.randf_range(36, 44), rng.randf_range(6, 44))
		var radius := rng.randf_range(0.1, 5.9)
		var distance := INF
		for j in 4:
			var pair := Geometry2D.get_closest_points_between_segments(p, q, corners[j], corners[(j + 1) % 4])
			distance = minf(distance, pair[0].distance_to(pair[1]))
		var a := _pos(p.x, p.y)
		var b := _pos(q.x, q.y)
		var result := _move(s, "sweep", a, b, radius)
		check(result.value.hit == (distance < radius), "swept disk reference %d" % i)
		check(_move(s, "sweep", b, a, radius).value.hit == result.value.hit, "reverse disk reference %d" % i)
		if result.value.hit:
			var stop := Vector2(result.value.pos.x, result.value.pos.y)
			var clearance := stop.distance_to(stop.clamp(corners[0], corners[2]))
			check(clearance >= radius and clearance < radius + 0.01, "safe first contact %d" % i)


func _water_and_bridges() -> void:
	var s := _state()
	var shallow := _cell(38, 3)
	var k := "ferry4:38:3"
	var water := _query(s, shallow)
	check(water.material == "~" and water.walkable and water.wet and not water.opaque, "shallow ford")
	s.water.ice[k] = 5
	var ice := _query(s, shallow)
	check(ice.material == "ice" and ice.walkable and not ice.wet, "frozen surface is dry underfoot")
	s.water.ice[k] = 0
	s.water.levels[k] = 0
	var dry := _query(s, shallow)
	check(dry.material == "." and not dry.wet and dry.walkable, "drained surface")
	s.water.levels[k] = {"depth": 1.6}
	check(_query(s, shallow).walkable and _query(s, shallow).wet, "upper shallow range")
	s.water.ice[k] = true
	check(_query(s, shallow).material == "ice", "boolean ice overlay")
	var cell := _cell(1, 0, "stream")
	var key := "stream:1:0"
	s.world = {"layouts": {"stream": _layout("stream", [".~."])}}
	s.water.levels[key] = 2
	var a := _center(0, 0)
	var b := _center(2, 0)
	var stop := _move(s, "sweep", a, b, 10)
	check(stop.value.hit and stop.value.cell == cell and stop.value.reason == "deep_water", "deep water stops feet")
	check(_move(s, "trace", a, b).value.clear and not _move(s, "path", a, b).ok, "water is transparent")
	var sample := func(args: Dictionary) -> Dictionary:
		var river: bool = args.cell == cell
		return {"ok": true, "code": "ok", "value": {"wet": river, "frozen": river,
			"charged": false, "depth": 2 if river else 0}, "patch": {}, "events": []}
	var services := {"A3.sample": sample}
	check(_query(s, cell, services).material == "ice", "authoritative A3 sample")
	check(not _move(s, "sweep", a, b, 10, services).value.hit and _move(s, "path", a, b, 10, services).ok,
		"ice immediately opens the same route")
	var unavailable := func(_args: Dictionary) -> Dictionary: return {"ok": false}
	_reject(s, "query", {"cell": cell, "services": {"A3.sample": unavailable}}, "unmet", "water_unavailable")
	var saved_water: Dictionary = s.water.duplicate(true)
	var temp := _command([cell], "temporary", "root")
	_reject(s, "bridge", _command([_cell(0, 0, "stream")], "temporary", "dry"), "blocked", "material")
	_reject(s, "bridge", _command([cell, _cell(2, 0, "stream")], "temporary", "mixed"), "blocked", "material")
	var cold := temp.duplicate(true)
	cold.services = services
	_reject(s, "bridge", cold, "blocked", "material")
	var failed := temp.duplicate(true)
	failed.services = {"A3.sample": unavailable}
	_reject(s, "bridge", failed, "unmet", "water_unavailable")
	_commit(s, temp, [cell])
	_reject(s, "bridge", temp, "already_claimed")
	check(_move(s, "path", a, b, 10).ok and not _query(s, cell).wet, "walk on bridge above water")
	s.terrain = JSON.parse_string(JSON.stringify(s.terrain))
	_commit(s, _command([cell], "break", "burn"), [cell])
	check(s.terrain.bridges.is_empty() and not _move(s, "path", a, b).ok, "burn removes bridge diff")
	_commit(s, _command([cell], "crust", "cool"), [cell])
	check(_query(s, cell).material == "crust" and _move(s, "path", a, b).ok, "stable cooled surface")
	_reject(s, "bridge", _command([cell], "break", "burn2"), "blocked", "not_temporary")
	check(s.water == saved_water and s.terrain.edits.is_empty(), "A2 never modifies A3 water or copies it into edits")
