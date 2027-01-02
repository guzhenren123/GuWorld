extends SceneTree

# Q04：A1 的输入不含难度。每个 (起程, 种子) 独立构建三次，再验成品图。
const Rules = preload("res://tests/growth_rooms_acceptance/qb_rules.gd")
const G = preload("res://tests/growth_rooms_acceptance/qb_grid.gd")
const A1 = preload("res://rules/growth/world/port.gd")
const A2 = preload("res://rules/growth/terrain/port.gd")
const A3 = preload("res://rules/growth/water/port.gd")
const SITES := ["", "D3", "D3", "D4", "D4", "D5", "E5", "E4", "E4", "E3", "D3"]
const LAND := {"D3": [Vector2i(5,3)], "D4": [Vector2i(5,3), Vector2i(22,13)],
	"D5": [Vector2i(5,3)], "E5": [Vector2i(55,3)],
	"E4": [Vector2i(54,3), Vector2i(37,13), Vector2i(44,8), Vector2i(55,4)], "E3": [Vector2i(55,4)]}
const CROSSINGS := [
	[3, Vector2i(5,3), 4, Vector2i(5,3)], [4, Vector2i(22,13), 5, Vector2i(5,3)],
	[5, Vector2i(55,3), 4, Vector2i(37,13)], [4, Vector2i(54,3), 3, Vector2i(55,4)]]
var checks := 0
var failures := 0
var label := ""
var built := 0
var inspected := 0
var locked := 0
var opened := 0
var spawns := 0
var paths := 0
var samples := {}
var coverage := {}


func check(ok: bool, msg: String, detail = null) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label, " ", msg, " ", detail)
	return ok


func _path(view: Dictionary, a: Vector2i, b: Vector2i, band: int, radius: int, floor_set: Dictionary) -> bool:
	var result := A2.resolve("path", view, {"from": G.pos(a, band), "to": G.pos(b, band), "radius": radius})
	if not check(result.ok and not result.value.cells.is_empty(), "A2.path", [a, b, radius, result.code]):
		return false
	var cells: Array = result.value.cells
	if not check(G.pt(cells.front()) == a and G.pt(cells.back()) == b, "wrong endpoints", [a,b]):
		return false
	var previous := a
	for i in cells.size():
		var p := G.pt(cells[i])
		if cells[i].layout != G.LAYOUT[band] or not floor_set.has(p) or (i > 0 and p.distance_squared_to(previous) != 1):
			return check(false, "A2 path bypass", [a, b, previous, p])
		previous = p
	paths += 1
	return true


func _travel(view: Dictionary, floors: Dictionary, owner: Dictionary) -> Dictionary:
	var roads := {}
	for band in G.LAYOUT:
		var layout: String = G.LAYOUT[band]
		var grid: Dictionary = floors[layout].duplicate()
		for p in owner[layout]:
			grid.erase(p)
		var west: String = "D%d" % band
		var east: String = "E%d" % band
		for side in [west, east]:
			var start: Vector2i = LAND[side][0]
			if not check(view.world.sites[side].pos == G.pos(start, band), "landmark " + side,
					[view.world.sites[side].pos, G.pos(start, band)]):
				return {}
			roads[side] = G.flood(grid, start)
			for p in LAND[side]:
				if not check(roads[side].has(p), "landmark isolated " + side, p):
					return {}
		var a: Vector2i = LAND[west][0]
		var b: Vector2i = LAND[east][0]
		if not check(roads[west].has(b) == (band != 4), "wrong lateral connection", band):
			return {}
		if band != 4 and not _path(view, a, b, band, 12, floors[layout]):
			return {}
	for crossing in CROSSINGS:
		for i in [0, 2]:
			var other := 2 - int(i)
			var layout: String = G.LAYOUT[crossing[i]]
			var matches := 0
			for e in view.world.layouts[layout].exits:
				if G.pt(e.from) == crossing[i + 1] and e.from.layout == layout \
						and G.pt(e.to) == crossing[other + 1] and e.to.layout == G.LAYOUT[crossing[other]]:
					matches += 1
			if not check(matches == 1, "vertical link count", crossing):
				return {}
	return roads


func _door(view: Dictionary, r: Dictionary, band: int, allow: bool) -> bool:
	var probe := view
	if allow:
		# 仅构造 A2 查询参数（没有 Session）。各房次 a 门是静态虚拟前缀。
		var prior := []
		for d in range(1, r.depth):
			prior.append("c1.r%02d.a" % d)
		probe = view.merged({"rooms": {"picked": r.id, "trail": prior}, "gate_pass": r.id + ":gate"}, true)
	var passable: bool = allow or not r.has_lock
	var tile := A2.resolve("query", probe, {"cell": r.gate})
	if not check(tile.ok and tile.value.walkable == passable and tile.value.opaque != passable
			and not tile.value.destructible, "gate query", tile.value):
		return false
	var ends := [G.pos(G.pt(r.outside), band), G.pos(G.pt(r.inside), band)]
	for i in 2:
		var args := {"from": ends[i], "to": ends[1 - i], "radius": 12}
		var ray := A2.resolve("trace", probe, args)
		var path := A2.resolve("path", probe, args)
		if not check(ray.ok and ray.value.clear == passable and (passable or ray.value.hit_cell == r.gate)
				and (path.ok and path.value.cells.size() == 3 if passable else path.code == "blocked"),
				"ray/path allow=%s" % allow, [i, ray.value, path.code]):
			return false
		for radius in [0, 12, 28]:
			args.radius = radius
			var sweep := A2.resolve("sweep", probe, args)
			if not check(sweep.ok and sweep.value.hit != passable
					and (sweep.value.pos == args.to if passable else sweep.value.cell == r.gate),
					"gate sweep r%d" % radius, [i, sweep.value]):
				return false
	return true


func _room(view: Dictionary, r: Dictionary, floor_set: Dictionary, road: Dictionary, band: int) -> bool:
	var start := G.pt(r.inside)
	var outside := G.pt(r.outside)
	var gate := G.pt(r.gate)
	var rows: Array = view.world.layouts[r.layout].rows
	if not check(road.has(outside) and gate.distance_squared_to(outside) == 1 and gate * 2 == start + outside
			and r.gate_id == r.id + ":gate" and r.has_lock == (rows[gate.y][gate.x] == "#")
			and view.world.gate_by_cell.get(G.key(r.layout, gate)) == (r.gate_id if r.has_lock else null),
			"door metadata/road", [outside, gate, start]):
		return false
	for anchor in LAND[r.site]:
		if not _path(view, anchor, outside, band, 12, floor_set):
			return false
	var area := {}
	for c in r.cells:
		var p := G.pt(c)
		if not floor_set.has(p) or c.layout != r.layout or rows[p.y][p.x] != "." or area.has(p):
			return check(false, "area cell", c)
		area[p] = true
	if not check(G.flood(area, start).size() == area.size() and area.size() > 0, "disconnected area"):
		return false
	var mouth := {}
	for p: Vector2i in area:
		for d: Vector2i in G.DIRS:
			var n := p + d
			if area.has(n) or rows[n.y][n.x] == "#":
				continue
			if r.has_lock or not road.has(n):
				return check(false, "bypass across wall/undeclared region", [p, n])
			mouth[p] = true
	for entry in r.entry_cells:
		if not check(area.has(G.pt(entry)) and (r.has_lock or mouth.has(G.pt(entry))), "landing", entry):
			return false
	if not check((mouth.is_empty() and r.entry_cells == [r.inside]) if r.has_lock
			else mouth.size() == r.entry_cells.size(), "all entrances accounted for", mouth):
		return false
	if not _door(view, r, band, false) or (r.has_lock and not _door(view, r, band, true)):
		return false
	if r.has_lock:
		locked += 1
	else:
		opened += 1
	if r.room_type in ["shop_room", "event_room", "forge_room"]:
		return check(r.spawn_cells.is_empty() and not r.service_cell.is_empty()
			and area.has(G.pt(r.service_cell)), "safe room") \
			and _path(view, start, G.pt(r.service_cell), band, 12, floor_set)
	if not check(r.spawn_cells.size() >= 16 and r.service_cell.is_empty(), "insufficient spawn choices"):
		return false
	# 每个候选都须在独立连通分量内，且 A2 实测无墙无水；28 半径直径小于格宽。
	# 首批五个再逐一用 A2 寻路到玩家，不用 A1 的验证结果作期望。
	var seen := {}
	for i in r.spawn_cells.size():
		var c: Dictionary = r.spawn_cells[i]
		var p := G.pt(c)
		if not area.has(p) or seen.has(p) or p.distance_squared_to(gate) < 4 or c.layout != r.layout:
			return check(false, "spawn outside room or duplicated", c)
		for entry in r.entry_cells:
			if p.distance_squared_to(G.pt(entry)) < 16:
				return check(false, "spawn too close", [entry, c])
		var query := A2.resolve("query", view, {"cell": c})
		if not query.ok or not query.value.walkable or query.value.wet:
			return check(false, "spawn tile", c)
		if i < 5:
			for prior: Vector2i in seen:
				if prior.distance_squared_to(p) < 4:
					return check(false, "opening overlap", [p, prior])
			if not _path(view, p, start, band, 28, floor_set):
				return false
		seen[p] = true
		spawns += 1
	return true


func _inspect(w: Dictionary, route: Array, mode: String) -> bool:
	var prefix := "%s/%d/%s" % [w.start_arena_id, w.seed, mode]
	label = prefix
	var view := {"world": w, "terrain": {"edits": {}, "bridges": {}, "revision": 0},
		"combat": {"status": "idle"}, "water": {}}
	var water := A3.resolve("reflow" if mode == "west" else "set_gate", view,
		{"mode": mode, "cells": [], "command_id": "qb:" + prefix})
	if not check(water.ok and water.patch.water.gate == mode, "water"):
		return false
	view.water = water.patch.water
	var floors := {}
	var owners := {}
	for layout in G.LAYOUT.values():
		floors[layout] = G.tiles(view, layout)
		owners[layout] = {}
	var grouped := {}
	for item in route:
		if not grouped.has(item.depth):
			grouped[item.depth] = []
		grouped[item.depth].append(item.id)
		if not check(w.rooms.has(item.id), "missing room " + item.id):
			return false
		var r: Dictionary = w.rooms[item.id]
		for k in item:
			if r.get(k) != item[k]:
				return check(false, "route mismatch " + item.id, k)
		if not check(r.site == SITES[item.depth] and r.layout == G.LAYOUT[int(r.site.substr(1))]
				and (item.slot != 0 or item.depth not in [4,6,7] or not r.has_lock)
				and (item.depth > 2 or r.has_lock)
				and (item.slot != 0 or item.depth not in [5,8,10] or r.has_lock), "region " + item.id):
			return false
		for c in r.cells:
			var p := G.pt(c)
			if owners[r.layout].has(p):
				return check(false, "overlap " + r.id, c)
			owners[r.layout][p] = r.id
	if not check(w.groups == grouped and w.rooms.size() == route.size(), "group order"):
		return false
	var roads := _travel(view, floors, owners)
	if roads.is_empty():
		return false
	for r in w.rooms.values():
		label = prefix + "/" + r.id
		if not _room(view, r, floors[r.layout], roads[r.site], int(r.site.substr(1))):
			return false
		inspected += 1
	if w.seed in [0, 17]:
		for layout in floors:
			var k: String = w.start_arena_id + "/" + mode + "/" + layout
			if w.seed == 0:
				samples[k] = floors[layout]
			else:
				var diff := 0
				for p in floors[layout]:
					diff += int(not samples[k].has(p))
				for p in samples[k]:
					diff += int(not floors[layout].has(p))
				print("WALKABLE ", k, " seeds=0,17 xor=", diff)
				if not check(diff > 0, "walkable masks identical " + k):
					return false
				coverage[k] = diff
	return true


func _test(arena: String, n: int) -> bool:
	label = "%s/%d" % [arena, n]
	var t := Time.get_ticks_msec()
	var wanted := Rules.expected(n, arena)
	var spec := {"generator_version": 2, "start_arena_id": arena, "route": wanted, "seed": n, "profile": "slice"}
	var w := {}
	for i in 3:
		var result := A1.resolve("build", {}, spec.duplicate(true))
		if not check(result.ok and result.value.seed == n and result.value.start_arena_id == arena
				and result.value.generator_version == 2, "build #%d" % i, result.get("errors")):
			return false
		if i == 0:
			w = result.value
			w.make_read_only()
		elif not check(w == result.value and not is_same(w, result.value), "different reconstruction #%d" % i):
			return false
		built += 1
	var generated := Time.get_ticks_msec() - t
	for mode in ["west", "down"]:
		if not _inspect(w, wanted, mode):
			return false
	print("TERRAIN ", arena, " seed=", n, " builds=3 rooms=", wanted.size(), " modes=west,down",
		" retries=", w.generation_errors.size(), " fallback=", w.fallback_count, " build_ms=", generated,
		" total_ms=", Time.get_ticks_msec() - t)
	return true


func _initialize() -> void:
	var trial := OS.get_cmdline_user_args().has("trial")
	var seeds := [0, 17] if trial else range(100)
	var expected := 0
	for arena in Rules.STARTS:
		for n in seeds:
			expected += Rules.expected(n, arena).size() * 2
			if not _test(arena, n):
				break
	print("MATRIX trial=", trial, " builds=", built, " inspections=", inspected, " closed=", locked,
		" open=", opened, " spawn_points=", spawns, " paths=", paths, " xor_masks=", coverage.size())
	check(built == seeds.size() * 6 and inspected == expected and opened + locked == expected
		and opened > 0 and locked > 0 and spawns > 0 and paths > 0 and coverage.size() == 12, "completeness")
	print("QB_TERRAIN checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
