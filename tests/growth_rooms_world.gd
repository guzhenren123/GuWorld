extends SceneTree

const A1 = preload("res://rules/growth/world/port.gd")
const A2 = preload("res://rules/growth/terrain/port.gd")
const A3 = preload("res://rules/growth/water/port.gd")
const Field = preload("res://rules/growth/combat/field.gd")
const Grid = preload("res://rules/growth/travel/grid.gd")
const Gates = preload("res://rules/growth/rooms/gates.gd")
const Session = preload("res://rules/growth/integration/session.gd")
const Route = preload("res://rules/growth/rooms/route.gd")
const Services = preload("res://rules/growth/rooms/services.gd")
const Dungeon = preload("res://rules/dungeon/dungeon_state.gd")
const F = preload("res://tests/growth_rooms_fixtures.gd")

# Original v1 rows, UTF-8 joined with LF (no trailing newline).
const V1_OPEN := "d7b89b12602395baee7aea3b2f83720908d09731e135da417b9319806a059988"
const V1_FERRY := "6456821e76ee52c6ea37512fae4ae1f51cec9fa5b0b3e0aff463e3b6515869e3"
const APPROACH := {F.FIRST: 18, F.RELIC: 20, F.MINE: 31}
const LOCATIONS := ["", "D3", "D3", "D4", "D4", "D5", "E5", "E4", "E4", "E3", "D3"]
const STARTS := ["qingmao", "stone_forest"]

var checks := 0
var failures := 0
var defs := F.Catalog.new()
var ports := F.Ports.new()


# Injection is private to the harness. Neither a caller nor a saved character
# can set a generation policy. All other banks still use the real generator.
class BrokenBank:
	var target: String
	var bad_attempts: int
	var kind: String

	func _init(id: String, count: int, fault: String) -> void:
		target = id
		bad_attempts = count
		kind = fault

	func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
		if op == "build":
			return A1._build_result(args, template)
		return A1.resolve(op, state, args)

	func template(w: Dictionary, r: Dictionary, attempt: int) -> Dictionary:
		if (target != "*" and r.id != target) or attempt >= bad_attempts:
			return A1._footprint(w, r, attempt)
		if target == "*":
			return {"shape_id": "empty", "cells": []}
		var shape := A1._footprint(w, r, attempt)
		match kind:
			"facility":
				# Reproduce the seed-17 cave: the rock spine covered the service.
				shape.cells.erase(r.service_cell)
			"elite":
				shape.cells.erase({"layout": "river5", "x": 5, "y": 12})
			"boss":
				shape.cells.erase({"layout": "surface3", "x": 8, "y": 41})
			"matrix":
				shape.shape_id = "broken_%d" % attempt
				match attempt:
					0:
						return {}
					1:
						shape.cells.append({"layout": r.layout, "x": -1, "y": 0})
					2:
						shape.cells.append({"layout": r.layout, "x": 61, "y": 0})
					3:
						shape.cells.append(r.inside)
					4:
						shape.cells.erase(r.inside)
					5:
						shape.cells.erase(r.service_cell)
					6:
						shape.cells = r.entry_cells + [r.service_cell]
					7:
						shape.cells = shape.cells.filter(func(c): return c.x != r.inside.x - 2)
		return shape


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)
	return ok


func _initialize() -> void:
	if not check(defs.load_all() and ports.load_rules(), "R1 catalog and growth ports"):
		quit(1)
		return
	var legacy := A1.build({"generator_version": 1, "seed": 0})
	var spec := {"generator_version": 2, "seed": 0, "start_arena_id": "qingmao", "route": F.route()}
	var reply := A1.resolve("build", {}, spec)
	if check(reply.ok and reply.patch.get("world") == reply.value, "A1 v2 build + patch"):
		var world: Dictionary = reply.value
		check(A1.build(spec) == world and A1.validate(world).valid, "same seed rebuilds world and spawn order")
		check(spec.route == F.route(), "X0 input remains untouched")
		_check_routes(spec, world)
		F.Ports.freeze(world)
		_check_layout(world, legacy)
		_check_terrain(world)
	_chapters(legacy)
	_check_repairs()
	_check_v1(legacy)
	print("GROWTH_ROOMS_WORLD checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check_v1(legacy: Dictionary) -> void:
	check(legacy == A1.build({}) and legacy.generator_version == 1 and not legacy.has("rooms"),
		"omitted version still builds v1 after v2")
	check(legacy == A1.build({"generator_version": 1, "route": F.route(), "start_arena_id": "qingmao"}),
		"only an explicit version selects the new generator")
	for world in [legacy, A1.build({"generator_version": 1, "seed": 17})]:
		for id in ["surface3", "ferry4", "river5"]:
			var digest := "\n".join(world.layouts[id].rows).sha256_text()
			check(digest == (V1_FERRY if id == "ferry4" else V1_OPEN), "v1 %s seed=%d" % [id, world.seed])


func _check_routes(spec: Dictionary, world: Dictionary) -> void:
	var location := A1.resolve("locate", {}, spec.merged({"pos": F.center(F.cell(12, 25))}))
	check(location.ok and location.value.cell == F.cell(12, 25) and location.value.standable,
		"locate without a cached world honors v2 inputs")
	var reversed := [spec.route[0], spec.route[2], spec.route[1]]
	for invalid in [{"route": []}, {"route": spec.route.slice(0, 2)}, {"route": reversed},
			{"start_arena_id": "stone_forest"}, {"chapter": 2}, {"chapter": 1.0}, {"generator_version": 3}]:
		var rejected := A1.resolve("build", {}, spec.merged(invalid, true))
		check(not rejected.ok and rejected.code == "bad_input" and rejected.patch.is_empty(),
			"reject incompatible build: " + str(invalid))
	var route := Route.build(defs, 0, "qingmao")
	var start := Time.get_ticks_msec()
	var full := A1.resolve("build", {}, spec.merged({"route": route}, true))
	print("R2_BUILD first_chapter_ms=", Time.get_ticks_msec() - start)
	if not check(full.ok, "R1 chapter: " + str(full.get("errors", []))):
		return
	for id in APPROACH:
		var old: Dictionary = world.rooms[id]
		var placed: Dictionary = full.value.rooms[id]
		check(old.keys().all(func(key): return placed.get(key) == old[key])
			and full.value.groups[old.depth] == world.groups[old.depth]
			and full.value.gate_by_cell[Grid.cell_key(old.gate)] == old.gate_id,
			id + " full route retains the complete X0 prefix including reserves")
	var result := A1.resolve("build", {}, spec.merged({"seed": 17, "route": Route.build(defs, 17, "qingmao")}, true))
	var next: Dictionary = result.value
	if not check(result.ok, "seed 17 chapter: " + str(result.get("errors", []))):
		return
	check(next.rooms[F.FIRST].spawn_cells != world.rooms[F.FIRST].spawn_cells,
		"the reserve order depends on the seed within the same arena")
	var other := {"generator_version": 2, "seed": 17, "start_arena_id": "stone_forest",
		"route": Route.build(defs, 17, "stone_forest")}
	var rebuilt := A1.build(other)
	if check(not rebuilt.is_empty() and rebuilt == A1.build(other), "stone_forest 17 reproducible"):
		check(rebuilt.rooms[F.FIRST].site == "D3" and rebuilt.rooms[F.FIRST].arena_id == "stone_forest"
			and rebuilt.rooms[F.RELIC].room_type == "mine_room" and rebuilt.rooms[F.MINE].room_type == "relic_room",
			"R1 determines the arena and branch types, D3 determines the slots")
		check(rebuilt.rooms[F.FIRST].spawn_cells != next.rooms[F.FIRST].spawn_cells,
			"the reserve order depends on the arena within the same seed")


func _check_layout(world: Dictionary, legacy: Dictionary) -> void:
	var sample := F.world()
	var surface: Dictionary = world.layouts.surface3
	check(world.generator_version == 2 and world.start_arena_id == "qingmao", "version and arena")
	check(surface.rows.size() == 50 and surface.rows.all(func(row): return row.length() == 61)
		and surface.rows == sample.layouts.surface3.rows, "61x50: road, corridor, open rooms and sealed unused area")
	check(world.layouts.ferry4 == legacy.layouts.ferry4 and world.layouts.river5 == legacy.layouts.river5
		and world.sites == legacy.sites and world.links == legacy.links and surface.exits == legacy.layouts.surface3.exits,
		"other layouts, landmarks, links and exits retained")
	check(world.sites.D3.pos == F.center(F.cell(5, 3)) and F.center(world.rooms[F.FIRST].inside)
		== {"band": 3, "x": 800.0, "y": 800.0}, "well and first landing in world coordinates")
	check(world.rooms.size() == 3 and world.groups == {1: [F.FIRST], 2: [F.RELIC, F.MINE]}
		and world.gate_by_cell == sample.gate_by_cell, "ordered groups and gate IDs by cell")
	var boxes := []
	for id in APPROACH:
		var room: Dictionary = world.rooms[id]
		var expected: Dictionary = sample.rooms[id]
		var prefix := room.duplicate()
		prefix.spawn_cells = room.spawn_cells.slice(0, expected.spawn_cells.size())
		check(prefix == expected, id + " X0 fields, gate, outside, inside and opening positions")
		var b: Dictionary = room.bounds
		var box := Rect2i(b.x, b.y, b.w, b.h)
		for previous in boxes:
			check(not box.intersects(previous), id + " distinct footprint")
		boxes.append(box)
		var here := A1.locate({"world": world, "pos": F.center(room.inside)})
		check(here.found and here.standable and here.cell == room.inside and here.site == "D3", id + " landing")
		print("D3 ", id, " ", room.room_type, " outside=", room.outside, " gate=", room.gate,
			" inside=", room.inside, " candidates=", room.spawn_cells.size(), " opening=", prefix.spawn_cells)


func _check_terrain(world: Dictionary) -> void:
	var state := {"world": world, "terrain": {"revision": 0, "edits": {}, "bridges": {}}, "water": {},
		"meta": {"generator_version": 2, "character_id": "r2", "seed": world.seed}}
	for mode in ["west", "down"]:
		var flow := A3.resolve("reflow" if mode == "west" else "set_gate", state,
			{"mode": mode, "cells": [], "command_id": mode, "character_id": "r2"})
		if not check(flow.ok and flow.patch.water.gate == mode, "A3 " + mode):
			return
		state.water = flow.patch.water
		for id in APPROACH:
			var room: Dictionary = world.rooms[id]
			var label: String = mode + " " + id
			# Controlled progress views; the generated world stays frozen throughout.
			state.rooms = {"trail": [] if room.depth == 1 else [F.FIRST], "picked": ""}
			state.combat = {"status": "idle"}
			var walk := A2.resolve("path", state, {"from": world.sites.D3.pos,
				"to": F.center(room.outside), "radius": 12})
			check(walk.ok and walk.value.cells.size() - 1 == APPROACH[id], label + " approach from well")
			if room.depth == 2:
				var fork := A2.resolve("path", state, {"from": F.center(world.rooms[F.FIRST].outside),
					"to": F.center(room.outside), "radius": 12})
				check(fork.ok and fork.value.cells.size() - 1 == (2 if room.slot == 0 else 13), label + " from fork")
			_check_gate(state, room, false, label + " candidate")
			state.rooms.picked = id
			_check_gate(state.merged({"gate_pass": room.gate_id}), room, true, label + " passing")
			state.combat = {"status": "active", "room_id": id}
			_check_gate(state, room, false, label + " in combat")
			_check_spawns(state, room, label)
			_check_formation(state, room, label)
			state.combat = {"status": "idle"}
			state.rooms = {"trail": state.rooms.trail + [id], "picked": ""}
			_check_gate(state, room, true, label + " cleared")


func _check_gate(state: Dictionary, room: Dictionary, open: bool, label: String) -> void:
	var tile := A2.resolve("query", state, {"cell": room.gate})
	check(tile.ok and tile.value.walkable == open and tile.value.opaque != open
		and not tile.value.destructible, label + " gate surface")
	for pair in [[room.outside, room.inside], [room.inside, room.outside]]:
		var segment := {"from": Grid.center(state.world, pair[0]), "to": Grid.center(state.world, pair[1]), "radius": 12}
		var path := A2.resolve("path", state, segment)
		var sweep := A2.resolve("sweep", state, segment)
		var ray := A2.resolve("trace", state, segment)
		if open:
			check(path.ok and path.value.cells == [pair[0], room.gate, pair[1]], label + " path through gate")
			check(sweep.ok and not sweep.value.hit and sweep.value.pos == segment.to, label + " sweep reaches target")
			check(ray.ok and ray.value.clear, label + " clear ray")
		else:
			check(not path.ok and path.code == "blocked" and path.value.reason == "no_path", label + " no bypass")
			check(sweep.ok and sweep.value.hit and sweep.value.cell == room.gate, label + " sweep hits gate")
			check(ray.ok and not ray.value.clear and ray.value.hit_cell == room.gate, label + " ray hits gate")


func _check_spawns(state: Dictionary, room: Dictionary, label: String) -> void:
	var b: Dictionary = room.bounds
	var box := Rect2i(b.x, b.y, b.w, b.h)
	var seen := {}
	var entry := Vector2i(room.inside.x, room.inside.y)
	var gate := Vector2i(room.gate.x, room.gate.y)
	check(room.spawn_cells.size() >= 4, label + " first wave fits")
	for cell in room.spawn_cells:
		var p := Vector2i(cell.x, cell.y)
		var hint := label + " " + str(p)
		check(cell == F.cell(p.x, p.y) and box.has_point(p) and not seen.has(p)
			and p.distance_to(entry) >= 4 and p.distance_to(gate) >= 2, hint + " unique safe cell")
		seen[p] = true
		var tile := A2.resolve("query", state, {"cell": cell})
		check(tile.ok and tile.value.material == "." and tile.value.walkable and not tile.value.wet,
			hint + " dry ground")
		var segment := {"from": F.center(cell), "to": F.center(room.inside), "radius": 28}
		var path := A2.resolve("path", state, segment)
		var sweep := A2.resolve("sweep", state, segment)
		check(path.ok and path.value.cells.front() == cell and path.value.cells.back() == room.inside
			and sweep.ok and not sweep.value.hit and sweep.value.pos == segment.to, hint + " enemy can reach player")


func _check_formation(state: Dictionary, room: Dictionary, label: String) -> void:
	var field := Field.new(state, ports.services(state))
	var occupied := []
	# Keep the opening four, the independent boss and all subsequent units.
	var limit := 5 if not room.has("cells") else int(Route.quota(room, "standard").max_alive)
	for i in limit:
		var radius := 36.0 if i == 4 and room.room_type == "boss_room" else Field.MAX_FOOT_RADIUS
		var foot := field.spawn_point(room, field.center(room.inside), occupied, i, radius)
		if not check(not foot.is_empty() and (i >= 5 or foot == field.center(room.spawn_cells[i])),
				label + " simultaneous spawn %d" % i):
			return
		occupied.append({"pos": foot, "radius": radius})
	var extra := field.spawn_point(room, field.center(room.inside), occupied, 0, Field.MAX_FOOT_RADIUS)
	check(field.error.is_empty() and not extra.is_empty() and field.cell_at(extra) in room.spawn_cells.slice(5),
		label + " R4 skips all occupied positions and uses a reserve")


func _spec(seed_value: int, arena: String) -> Dictionary:
	return {"generator_version": 2, "seed": seed_value, "start_arena_id": arena,
		"chapter": 1, "route": Route.build(defs, seed_value, arena)}


func _chapters(legacy: Dictionary) -> void:
	var stats := {"worlds": 0, "rooms": 0, "retries": 0, "fallbacks": 0, "locks": {}, "open": {},
		"min_floor": 1000, "min_spawn": 1000, "boss_floor": 1000, "safe_floor": 1000}
	var smoke := "--r2-smoke" in OS.get_cmdline_user_args()
	var seeds := [0, 17] if smoke else range(100)
	for arena in STARTS:
		var examples := {}
		var timings := []
		var open_elite := false
		for n in seeds:
			var label := "%s:%d " % [arena, n]
			var spec := _spec(n, arena)
			var start := Time.get_ticks_msec()
			var reply := A1.resolve("build", {}, spec)
			timings.append(Time.get_ticks_msec() - start)
			if not check(reply.ok, label + "build " + str(reply.get("errors", []))):
				continue
			var w: Dictionary = reply.value
			var again := A1.build(_spec(n, arena))
			check(w == again and w == reply.patch.world and A1.validate(w).valid, label + "entire world rebuild")
			F.Ports.freeze(w)
			_check_chapter(w, legacy, spec.route, stats, label)
			if n in [0, 17]:
				examples[n] = w
				_inventory(w)
			if not open_elite:
				for room in w.rooms.values():
					if room.room_type == "elite_room" and not room.has_lock:
						_check_navigation(w, room)
						open_elite = true
						break
		if examples.size() == 2:
			_check_variation(examples[0], examples[17])
			for w in examples.values():
				_check_navigation(w)
		check(smoke or open_elite, arena + " optional elite on open ground")
		timings.sort()
		print("R2_MATRIX start=", arena, " seeds=", seeds.size(), " builds_each=2 build_ms_median=",
			timings[floori(timings.size() * 0.5)], " build_ms_max=", timings.back())
	check(stats.worlds == seeds.size() * STARTS.size(), "all chapters built")
	if not smoke:
		for kind in Dungeon.ROOM_TYPES:
			check(stats.locks.has(kind) and (kind == "boss_room" or stats.open.has(kind)),
				kind + " lock/open coverage (boss is always locked)")
	print("R2_NATURAL ", JSON.stringify(stats))


func _check_chapter(w: Dictionary, legacy: Dictionary, route: Array, stats: Dictionary, label: String) -> void:
	stats.worlds += 1
	stats.rooms += w.rooms.size()
	stats.retries += w.generation_errors.size()
	stats.fallbacks += w.fallback_count
	check(w.groups.size() == 10 and w.rooms.keys() == route.map(func(r): return r.id)
		and w.unrepaired_generation_errors.is_empty(), label + "full R1 order")
	check(w.sites == legacy.sites and w.camps == legacy.camps and w.anchors == legacy.anchors
		and w.links == legacy.links and w.layouts.ferry4.rows[8][15] == "M", label + "six sites and former nest")
	for id in w.layouts:
		var layout: Dictionary = w.layouts[id]
		var original: Dictionary = legacy.layouts[id]
		var preserved := 14 if id == "ferry4" else 6
		check(layout.exits == original.exits and layout.rows.slice(0, preserved) == original.rows.slice(0, preserved)
			and layout.rows.all(func(row): return row.length() == 61), label + id + " roads, ladders, water and walls")
	var occupied := {}
	var gates := {}
	var repaired := 0
	var retries := 0
	for item in route:
		var room: Dictionary = w.rooms[item.id]
		var hint: String = label + item.id
		check(w.groups[item.depth][item.slot] == item.id and room.site == LOCATIONS[item.depth]
			and room.layout == w.sites[room.site].layout and item.keys().all(func(k): return item[k] == room[k]),
			hint + " identity, slot, type and physical site")
		check(room.retry in range(9) and not room.shape_id.is_empty(), hint + " bounded template")
		retries += room.retry
		repaired += int(room.retry == 8)
		var bucket: Dictionary = stats.locks if room.has_lock else stats.open
		bucket[room.room_type] = bucket.get(room.room_type, 0) + 1
		if room.has_lock:
			gates[Grid.cell_key(room.gate)] = room.gate_id
		check(room.has_lock == Gates.has_lock(room) and room.gate_id == item.id + ":gate"
			and room.entry == Gates.entry(room) and room.entry == (room.outside if room.has_lock else room.inside)
			and room.entry_cells.front() == room.inside and not Gates.contains(room, room.gate)
			and not Gates.contains(room, room.outside), hint + " compatible mouth and real entry")
		check(_check_area(w, room, occupied), hint + " exclusive dry footprint, tight bounds, entries and reserves")
		if item.room_type in Dungeon.SAFE_POOL:
			stats.safe_floor = mini(stats.safe_floor, room.cells.size())
			check(room.cells.size() >= 30 and Gates.contains(room, room.service_cell)
				and room.spawn_cells.is_empty(), hint + " safe service only")
		else:
			stats.min_floor = mini(stats.min_floor, room.cells.size())
			stats.min_spawn = mini(stats.min_spawn, room.spawn_cells.size())
			check(room.cells.size() >= 56 and room.spawn_cells.size() >= 16
				and room.service_cell.is_empty(), hint + " combat capacity")
			if item.room_type == "boss_room":
				stats.boss_floor = mini(stats.boss_floor, room.cells.size())
				check(room.has_lock and w.groups[10] == [room.id] and room.cells.size() >= 200, hint + " final circuit")
	check(gates == w.gate_by_cell and gates.size() < w.rooms.size() and gates.size() >= 6, label + "physical locks only")
	check(repaired == w.fallback_count and retries == w.generation_errors.size(), label + "local repair ledger")
	_check_landscapes(w, legacy, label)
	if retries:
		print("R2_REPAIR ", label, "fallbacks=", repaired, " ", JSON.stringify(w.generation_errors))


func _check_landscapes(w: Dictionary, legacy: Dictionary, label: String) -> void:
	var market: Dictionary = w.rooms["c1.r04.a"]
	var spans := {}
	for c in market.cells:
		spans[c.x] = spans.get(c.x, 0) + 1
	var neck = spans.find_key(3)
	check(neck != null and spans.keys().any(func(x): return x < neck and spans[x] >= 7)
		and spans.keys().any(func(x): return x > neck and spans[x] >= 7),
		label + " market: two clearings and a three-cell neck")
	var inlet: Dictionary = w.rooms["c1.r06.a"]
	check(not inlet.has_lock and inlet.entry_cells.size() == 7
		and inlet.entry_cells.all(func(c): return legacy.layouts.river5.rows[c.y][c.x] == ".")
		and Gates.contains(inlet, {"layout": "river5", "x": 44, "y": 10})
		and Gates.contains(inlet, {"layout": "river5", "x": 44, "y": 11}), label + " original river shelf")
	var grove: Dictionary = w.rooms["c1.r09.a"]
	check(grove.bounds.h >= 2 * grove.bounds.w and grove.cells.size() < grove.bounds.h * grove.bounds.w,
		label + " long, irregular grove")


func _point(c: Dictionary) -> Vector2i:
	return Vector2i(c.x, c.y)


func _check_area(w: Dictionary, room: Dictionary, occupied: Dictionary) -> bool:
	var b: Dictionary = room.bounds
	var box := Rect2i(b.x, b.y, b.w, b.h)
	if room.depth > 2 and room.cells.size() >= box.get_area():
		return false
	var members := {}
	var extents := Rect2i(_point(room.inside), Vector2i.ONE)
	var rows: Array = w.layouts[room.layout].rows
	for c in room.cells:
		var p := _point(c)
		var key := Grid.cell_key(c)
		if occupied.has(key) or c.layout != room.layout or rows[p.y][p.x] != "." \
				or (p.x <= 30) != room.site.begins_with("D"):
			return false
		occupied[key] = room.id
		members[p] = true
		extents = extents.expand(p + Vector2i.ONE).expand(p)
	if box != extents or not room.entry_cells.all(func(c): return Gates.contains(room, c)):
		return false
	var seen := {}
	for c in room.spawn_cells:
		var p := _point(c)
		if c.layout != room.layout or seen.has(p) or not members.has(p) or p.distance_squared_to(_point(room.gate)) < 4 \
				or room.entry_cells.any(func(e): return p.distance_squared_to(_point(e)) < 16):
			return false
		if seen.size() < 5 and seen.keys().any(func(o): return p.distance_squared_to(o) < 4):
			return false
		seen[p] = true
	# Independently enumerate all physical approaches; a hole in a bounding
	# box is not room ground, and a lock has no second, unlisted way in.
	var boundary := {}
	for p: Vector2i in members:
		for d: Vector2i in A2.Grid.DIRECTIONS:
			var n := p + d
			if not members.has(n) and rows[n.y][n.x] != "#":
				boundary[p] = true
	if room.has_lock:
		return boundary.is_empty() and rows[room.gate.y][room.gate.x] == "#"
	return boundary.size() == room.entry_cells.size() and room.entry_cells.all(func(c): return boundary.has(_point(c)))


func _inventory(w: Dictionary) -> void:
	for layout in w.layouts.values():
		print("R2_MAP ", w.start_arena_id, ":", w.seed, " ", layout.id, "\n", "\n".join(layout.rows))
	for room in w.rooms.values():
		print("R2_ROOM ", JSON.stringify({"arena": w.start_arena_id, "seed": w.seed, "id": room.id,
			"type": room.room_type, "site": room.site, "shape": room.shape_id, "bounds": room.bounds,
			"lock": room.has_lock, "mouth": room.gate, "entries": room.entry_cells.size(), "floor": room.cells.size(),
			"spawns": room.spawn_cells.size(), "service": room.service_cell, "retry": room.retry}))


func _check_variation(a: Dictionary, b: Dictionary) -> void:
	# Compare the same segment in both worlds, with every progress barrier
	# raised. A change of lock state or a different spawn order cannot pass.
	for id in a.layouts:
		var changed := 0
		var witness := {}
		var left: Array = a.layouts[id].rows
		var right: Array = b.layouts[id].rows
		for y in left.size():
			for x in left[y].length():
				if left[y][x] == right[y][x]:
					continue
				changed += 1
				if not witness.is_empty():
					continue
				var c := {"layout": id, "x": x, "y": y}
				var owner := _changed_area(a, b, c)
				if owner.is_empty():
					continue
				for d: Vector2i in A2.Grid.DIRECTIONS:
					var origin := {"layout": id, "x": x + d.x, "y": y + d.y}
					if not Gates.contains(a.rooms[owner], origin) or not Gates.contains(b.rooms[owner], origin):
						continue
					var segment := {"from": Grid.center(a, origin), "to": Grid.center(a, c), "radius": 28}
					var results := []
					for w in [a, b]:
						var view := {"world": w, "rooms": _progress(w, w.rooms[owner], true)}
						var tile := A2.resolve("query", view, {"cell": c})
						var ray := A2.resolve("trace", view, segment)
						var sweep := A2.resolve("sweep", view, segment)
						if tile.ok and ray.ok and sweep.ok and ray.value.clear == tile.value.walkable \
								and sweep.value.hit != ray.value.clear:
							results.append(ray.value.clear)
					if results.size() == 2 and results[0] != results[1]:
						witness = {"id": owner, "from": origin, "to": c, "clear_0_17": results}
						break
		check(changed > 20 and not witness.is_empty(), a.start_arena_id + " " + id + " physical terrain changes")
		print("R2_DELTA ", a.start_arena_id, " ", id, " cells=", changed, " ", JSON.stringify(witness))


func _changed_area(a: Dictionary, b: Dictionary, c: Dictionary) -> String:
	for room in a.rooms.values():
		if room.layout != c.layout or not b.rooms.has(room.id):
			continue
		var other: Dictionary = b.rooms[room.id]
		if room.room_type == other.room_type and Gates.contains(room, c) != Gates.contains(other, c):
			return room.id
	return ""


# Controlled progress views for every alternative, including those which
# cannot coexist in a playthrough. No mutation of the world or a live save.
func _progress(w: Dictionary, room: Dictionary, cleared := false) -> Dictionary:
	var p := F.RM.initial_state()
	for depth in range(1, room.depth):
		p.trail.append(w.groups[depth][0])
	if cleared:
		p.trail.append(room.id)
	for id in p.trail:
		p.attempts[id] = 1
	p.revision = p.trail.size() * 2
	return p


func _check_navigation(w: Dictionary, focus := {}) -> void:
	var state := {"world": w, "rooms": F.RM.initial_state(), "combat": {"status": "idle"},
		"meta": {"generator_version": 2, "character_id": "r2", "seed": w.seed, "start_arena_id": w.start_arena_id},
		"terrain": {"revision": 0, "edits": {}, "bridges": {}}, "water": {}}
	var prefix := "%s:%d " % [w.start_arena_id, w.seed]
	for mode in ["west", "down"]:
		var label: String = prefix + mode
		var flow := ports.invoke("A3", "reflow" if mode == "west" else "set_gate", state,
			{"mode": mode, "cells": []}, label)
		if not check(flow.ok and flow.patch.water.gate == mode, label + " real A3 on finished world"):
			return
		state.water = flow.patch.water
		if not focus.is_empty():
			_check_access(state, focus, label + " " + focus.id)
			print("R2_OPEN_ELITE ", label, " ", focus.id, " floor=", focus.cells.size(), " feet=", focus.spawn_cells.size())
			continue
		_check_roads(state, label)
		var feet := 0
		var openings := 0
		for room in w.rooms.values():
			_check_access(state, room, label + " " + room.id)
			feet += room.spawn_cells.size()
			openings += room.entry_cells.size()
		print("R2_WATER ", label, " areas=", w.rooms.size(), " entries=", openings, " feet=", feet,
			" locks=", w.gate_by_cell.size(), " open=", w.rooms.size() - w.gate_by_cell.size())


func _check_roads(state: Dictionary, label: String) -> void:
	var w: Dictionary = state.world
	for anchor in w.anchors.values():
		var path := A2.resolve("path", state, {"from": w.sites[anchor.site].pos, "to": anchor.pos, "radius": 12})
		check(path.ok and path.value.cells.back() == anchor.cell, label + " anchor " + anchor.id)
	for layout in w.layouts.values():
		for door in layout.exits:
			var pos := Grid.center(w, door.from)
			var way := A2.resolve("path", state, {"from": w.sites[door.from_site].pos, "to": pos, "radius": 12})
			var view := state.merged({"nav": {"site": door.from_site, "pos": pos}})
			var crossed := ports.invoke("A8", "cross", view, {"exit_id": door.id}, door.id)
			check(way.ok and crossed.ok and crossed.patch.nav.site == door.dest
				and crossed.patch.nav.pos == Grid.center(w, door.to), label + " approach and cross " + door.id)
		var sides: Dictionary = layout.side_sites
		for ends in [[sides.west, sides.east], [sides.east, sides.west]]:
			var route := {"from": w.sites[ends[0]].pos, "to": w.sites[ends[1]].pos, "radius": 12}
			var path := A2.resolve("path", state, route)
			check(path.ok if layout.band != 4 else path.code == "blocked", label + " original walk " + str(ends))
	# Independently cut each seam, without editing the actual world or the other seam.
	for y in [3, 9]:
		var strip := []
		for x in range(27, 34):
			strip.append({"layout": "ferry4", "x": x, "y": y})
		var cut := ports.invoke("A2", "dig", state, {"tool": "crush", "cells": strip}, "breach")
		if not check(cut.ok, label + " cut shortcut y=%d" % y):
			continue
		var edited := state.merged(cut.patch, true)
		var wet := ports.invoke("A3", "reflow", edited, {"cells": []}, "reflow")
		if not check(wet.ok, label + " reflow after breach"):
			continue
		edited.water = wet.patch.water
		var path := A2.resolve("path", edited, {"from": w.sites.D4.pos, "to": w.sites.E4.pos, "radius": 12})
		check(path.ok and strip[3] in path.value.cells, label + " traversable shortcut y=%d" % y)


func _check_access(state: Dictionary, room: Dictionary, label: String) -> void:
	var w: Dictionary = state.world
	var outside := Grid.center(w, room.outside)
	var inside := Grid.center(w, room.inside)
	var view := state.merged({"rooms": _progress(w, room), "nav": {"site": room.site, "pos": outside}}, true)
	var route := A2.resolve("path", view, {"from": w.sites[room.site].pos, "to": outside, "radius": 12})
	check(route.ok and route.value.cells.back() == room.outside, label + " reachable from landmark")
	check(Gates.status(view, room.gate_id) == "candidate", label + " selectable")
	_check_gate(view, room, not room.has_lock, label + " candidate")
	var step := {"to": inside, "radius": 12}
	var walk := ports.invoke("A8", "move", view, step, "walk")
	var choice := {"expected_revision": view.rooms.revision}
	if room.has_lock:
		check(walk.ok and walk.value.hit and walk.value.pos != inside, label + " A8 cannot pass before RM")
		for ends in [[inside, outside], [outside, inside]]:
			var stop := A2.resolve("sweep", view, {"from": ends[0], "to": ends[1], "radius": 28})
			check(stop.ok and stop.value.hit and stop.value.cell == room.gate, label + " enemy blocked by lock")
		for operation in ["dig", "bridge"]:
			var edit := ports.invoke("A2", operation, view, {"cells": [room.gate], "mode": "temporary"}, "tamper")
			check(edit.code == "blocked" and edit.value.get("reason") == "protected"
				and edit.patch.is_empty(), label + " protected from " + operation)
		choice.gate_id = room.gate_id
	else:
		_check_open_edges(view, room, label)
		if not check(walk.ok and not walk.value.hit and walk.value.get("auto_enter_room_id") == room.id
				and walk.patch.nav.pos == inside, label + " A8 boundary trigger"):
			return
		view.nav = walk.patch.nav
		choice.room_id = room.id
	var entered := ports.invoke("RM", "enter", view, choice, "enter")
	if not check(entered.ok and entered.patch.rooms.picked == room.id, label + " RM.enter"):
		return
	view.rooms = entered.patch.rooms
	if room.has_lock:
		var passing := view.merged({"gate_pass": room.gate_id})
		_check_gate(passing, room, true, label + " authorized")
		var move := ports.invoke("A8", "move", passing, step, "pass")
		if not check(move.ok and not move.value.hit and move.patch.nav.pos == inside, label + " authorized A8"):
			return
		view.nav = move.patch.nav
	if room.room_type in Dungeon.SAFE_POOL:
		var settled := ports.invoke("RM", "settle", view, {"room_id": room.id,
			"encounter_id": entered.value.encounter_id, "expected_revision": view.rooms.revision}, "safe")
		if not check(settled.ok, label + " settle without combat"):
			return
		view.rooms = settled.patch.rooms
		var service := Grid.center(w, room.service_cell)
		var path := A2.resolve("path", view, {"from": inside, "to": service, "radius": 12})
		view.nav = {"site": room.site, "pos": service}
		check(path.ok and path.value.cells.all(func(c): return Gates.contains(room, c))
			and Services.can_use(view, room.id), label + " reachable service on true footprint")
	else:
		view.combat = {"status": "active", "room_id": room.id}
		_check_gate(view, room, not room.has_lock, label + " active")
		_check_feet(view, room, label)
		_check_formation(view, room, label)
		if room.room_type in ["elite_room", "boss_room"]:
			_check_circuit(view, room, label)
		view.combat = {"status": "idle"}
		view.rooms = _progress(w, room, true)
	_check_gate(view, room, true, label + " cleared")


func _check_open_edges(view: Dictionary, room: Dictionary, label: String) -> void:
	var w: Dictionary = view.world
	for c in room.entry_cells:
		var pos := Grid.center(w, c)
		var walked := false
		for d: Vector2i in A2.Grid.DIRECTIONS:
			var previous := {"layout": room.layout, "x": c.x + d.x, "y": c.y + d.y}
			if Gates.contains(room, previous) or w.layouts[room.layout].rows[previous.y][previous.x] != ".":
				continue
			var edge := view.merged({"nav": {"site": room.site, "pos": Grid.center(w, previous)}}, true)
			var move := ports.invoke("A8", "move", edge, {"to": pos, "radius": 12}, "edge")
			walked = move.ok and not move.value.hit and move.value.get("auto_enter_room_id") == room.id
			edge.rooms = F.RM.initial_state()
			var early := ports.invoke("A8", "move", edge, {"to": pos, "radius": 12}, "early")
			check(early.ok and not early.value.hit and early.patch.nav.pos == pos
				and not early.value.has("auto_enter_room_id"), label + " freely accessible before selection")
			break
		check(walked, label + " walk into " + Grid.cell_key(c))


func _check_feet(view: Dictionary, room: Dictionary, label: String) -> void:
	var inside := Grid.center(view.world, room.inside)
	for c in room.spawn_cells:
		var p := Grid.center(view.world, c)
		var tile := A2.resolve("query", view, {"cell": c})
		var stood := A2.resolve("sweep", view, {"from": p, "to": p, "radius": 28})
		var path := A2.resolve("path", view, {"from": p, "to": inside, "radius": 28})
		if not check(tile.ok and tile.value.walkable and tile.value.material == "." and not tile.value.wet
				and stood.ok and not stood.value.hit and path.ok and path.value.cells.front() == c
				and path.value.cells.back() == room.inside, label + " r=28 " + Grid.cell_key(c)):
			return


func _check_circuit(view: Dictionary, room: Dictionary, label: String) -> void:
	var axis := _point(room.inside) - _point(room.gate)
	var side := Vector2i(-axis.y, axis.x)
	var boss: bool = room.room_type == "boss_room"
	var reach := 7 if boss else 1
	var near := _point(room.inside) + axis * (4 if boss else 2)
	var length: int = room.bounds.w if axis.x else room.bounds.h
	var far := _point(room.inside) + axis * (11 if boss else length - 3)
	var corners := [near + side * reach, far + side * reach, far - side * reach, near - side * reach]
	for i in corners.size():
		var start: Vector2i = corners[i]
		var end: Vector2i = corners[(i + 1) % 4]
		var sweep := A2.resolve("sweep", view, {"from": _center(view.world, room, start),
			"to": _center(view.world, room, end), "radius": 28})
		check(sweep.ok and not sweep.value.hit, label + " flank/crossing %d" % i)
	var ray := A2.resolve("trace", view, {"from": _center(view.world, room, near), "to": _center(view.world, room, far)})
	check(ray.ok and not ray.value.clear and not Gates.contains(room, ray.value.hit_cell),
		label + " real obstacle inside the bounding box")


func _center(w: Dictionary, room: Dictionary, p: Vector2i) -> Dictionary:
	return Grid.center(w, {"layout": room.layout, "x": p.x, "y": p.y})


func _check_repairs() -> void:
	var spec := _spec(17, "qingmao")
	var clean := A1.build(spec)
	if not check(not clean.is_empty(), "repair baseline"):
		return
	# Rejected public inputs never become templates or silently truncate a chapter.
	for bad in [spec.route.slice(0, 4), spec.route.slice(0, -1), spec.route + [spec.route.back()]]:
		var rejected := A1.resolve("build", {}, spec.merged({"route": bad}, true))
		check(rejected.code == "bad_input" and rejected.patch.is_empty(), "reject partial/extra route")
	var swapped := spec.duplicate(true)
	var pos: int = swapped.route.find_custom(func(r): return r.id == "c1.r04.a")
	swapped.route[pos].room_type = "gu_room"
	swapped.route[pos + 1].room_type = "shop_room"
	check(A1.resolve("build", {}, swapped).code == "bad_input", "reject misplaced guaranteed shop")
	check(A1.build(spec.merged({"template": "broken", "command_id": "other", "character_id": "different"}))
		== clean, "request metadata does not select templates or alter streams")
	_check_repair(spec, clean, BrokenBank.new("c1.r03.a", 1, "facility"), ["facility"])
	_check_repair(spec, clean, BrokenBank.new("c1.r04.a", 8, "matrix"),
		["template", "cell", "bank", "floor", "landing", "facility", "capacity", "disconnected"])
	var zero := _spec(0, "qingmao")
	_check_repair(zero, A1.build(zero), BrokenBank.new("c1.r05.a", 8, "elite"), ["circuit"])
	# Exercise the deterministic fallback of every B/C room, including the
	# double-entry shelf, safe cave, all encounter types and the final circuit.
	var broken := BrokenBank.new("*", 8, "all")
	for input in [zero, spec, _spec(0, "stone_forest"), _spec(17, "stone_forest")]:
		var result := A1._build_result(input, broken.template)
		if not check(result.ok, "fallback sweep: " + str(result.get("errors", []).slice(-1))):
			continue
		var w: Dictionary = result.value
		var count: int = input.route.size() - 3
		check(w.fallback_count == count and w.generation_errors.size() == 8 * count
			and w.unrepaired_generation_errors.is_empty(), "all banks recovered")
		for r in w.rooms.values():
			check(r.retry == (0 if r.depth <= 2 else 8) and (r.depth <= 2 or r.shape_id.ends_with("_fallback"))
				and _check_area(w, r, {}), r.id + " deterministic fallback geometry")
		print("R2_FALLBACK ", w.start_arena_id, " seed=", w.seed, " failures_seen=", w.generation_errors.size(),
			" fallbacks=", w.fallback_count)
	_check_refusal()
	for request in [["c1.r04.a", 0, "qingmao"], ["c1.r07.c", 17, "stone_forest"]]:
		var sample := F.service_room(request[0], defs, request[1], request[2])
		check(not sample.is_empty() and sample.is_read_only() and Services.can_use(sample, request[0]),
			"X0 1.6 service fixture " + request[0])


func _check_repair(spec: Dictionary, clean: Dictionary, bad: BrokenBank, reasons: Array) -> void:
	var result := A1._build_result(spec, bad.template)
	var id := bad.target
	if not check(result.ok, id + " local repair " + str(result.get("errors", []).slice(-1))):
		return
	var w: Dictionary = result.value
	var r: Dictionary = w.rooms[id]
	var old: Dictionary = clean.rooms[id]
	check(w == A1._build_result(spec, bad.template).value, id + " rebuild reproduces ledger, floor and spawns")
	check(r.retry == bad.bad_attempts and w.fallback_count == int(r.retry == 8)
		and w.generation_errors.size() == r.retry and w.unrepaired_generation_errors.is_empty(), id + " finite repairs")
	for i in w.generation_errors.size():
		var e: Dictionary = w.generation_errors[i]
		check(e.seed == spec.seed and e.arena_id == spec.start_arena_id and e.room_id == id and e.retry == i
			and not e.shape_id.is_empty() and not e.cell.is_empty() and e.reason == reasons[i % reasons.size()],
			id + " fault " + str(e))
	check(w.groups == clean.groups and w.gate_by_cell == clean.gate_by_cell
		and Route.quota(r, "standard") == Route.quota(old, "standard")
		and ["id", "room_type", "site", "layout", "has_lock", "gate_id", "gate", "outside", "inside", "entry_cells",
			"service_cell"].all(func(k): return old[k] == r[k]), id + " no reroll of identity, quota or entry")
	for key in w.rooms:
		check(key == id or w.rooms[key] == clean.rooms[key], id + " preserves " + key)
	# Replacing the original footprint with the repaired footprint accounts
	# for every changed glyph. No residue from any rejected attempt survives.
	for layout_id in w.layouts:
		var rows: Array = clean.layouts[layout_id].rows.duplicate()
		if layout_id == r.layout:
			for c in old.cells:
				rows[c.y][c.x] = "#"
			for c in r.cells:
				rows[c.y][c.x] = "."
		check(rows == w.layouts[layout_id].rows, id + " isolated row rollback " + layout_id)
	print("R2_FAULTS ", bad.kind, " fallback_count=", w.fallback_count, " ", JSON.stringify(w.generation_errors))
	var attempt := bad.bad_attempts - 1
	_diagram(clean, old, bad.template(clean, old, attempt).cells, "before", attempt)
	if bad.kind == "facility":
		_diagram(clean, old, old.cells, "fixed_original_seed", 0)
	_diagram(w, r, r.cells, "after", r.retry)


func _check_refusal() -> void:
	var folder := "user://r2-%d-%d/" % [OS.get_process_id(), Time.get_ticks_usec()]
	var game := Session.new(defs, folder)
	if not check(game.create(F.ROLE, 0, F.TEMPLATE).ok, "existing character for rejection"):
		return
	var saved := game._storage("load", F.ROLE)
	var before := game._character(game.state).duplicate(true)
	var index := game.list_characters()
	var old_revision := game.revision
	var bad := BrokenBank.new("c1.r10.a", 9, "boss")
	game.ports.modules.A1 = bad
	var input := F.TEMPLATE.merged({"start_arena_id": "stone_forest"}, true)
	var failure := game.create("r2-new", 17, input)
	var errors: Array = failure.get("errors", [])
	check(failure.code == "blocked" and failure.patch.is_empty() and failure.events.is_empty() and errors.size() == 9,
		"bad fallback refuses creation")
	for i in errors.size():
		var e: Dictionary = errors[i]
		check(e.retry == i and e.room_id == bad.target and e.seed == 17 and e.arena_id == "stone_forest"
			and e.reason == "circuit" and e.cell == F.cell(8, 41) and e.shape_id == ("ring_fallback" if i == 8 else "ring_island"),
			"boss fault " + str(e))
	var again := game.create(F.ROLE, 17, input)
	check(again == failure and game.revision == old_revision and game._character(game.state) == before,
		"same blocked generation even on existing ID; live character unchanged")
	game.ports.modules.A1 = A1
	check(saved.ok and index.ok and game._storage("load", F.ROLE) == saved and game.list_characters() == index
		and not game._storage("load", "r2-new").ok, "A5 index and disk snapshot preserved")
	var restored := Session.new(defs, folder)
	check(restored.resume(F.ROLE).ok and restored._character(restored.state) == before, "original character still resumes")
	print("R2_REFUSED ", JSON.stringify(errors), " save=", ProjectSettings.globalize_path(folder))
	var spec := _spec(17, "stone_forest")
	var healthy := A1.build(spec)
	if not healthy.is_empty():
		var r: Dictionary = healthy.rooms[bad.target]
		_diagram(healthy, r, bad.template(healthy, r, 8).cells, "rejected_fallback", 8)
		_diagram(healthy, r, A1._footprint(healthy, r, 8).cells, "intact_fallback", 8)


func _diagram(w: Dictionary, r: Dictionary, cells: Array, phase: String, attempt: int) -> void:
	# Fixed coordinates for both frames; '.' floor, '#' absent/rock,
	# I landing, S reachable service, L actual lock, o open approach.
	var points := {}
	var b := Rect2i(_point(r.gate), Vector2i.ONE)
	var limits: Array = A1.BANKS[r.depth][r.slot]
	var axis: Vector2i = limits[1]
	var side := Vector2i(-axis.y, axis.x)
	for signum in [-1, 1]:
		var p: Vector2i = _point(r.gate) + axis * limits[2] + side * signum * limits[3]
		b = b.expand(p).expand(p + Vector2i.ONE)
	for c in cells:
		points[_point(c)] = "."
	if r.service_cell in cells:
		points[_point(r.service_cell)] = "S"
	if r.inside in cells:
		points[_point(r.inside)] = "I"
	points[_point(r.gate)] = "L" if r.has_lock else "o"
	print("R2_GRID ", w.start_arena_id, ":", w.seed, " ", r.id, " ", r.layout, " ", phase,
		" retry=", attempt, " x=", b.position.x, "..", b.end.x - 1)
	for y in range(b.position.y, b.end.y):
		var line := ""
		for x in range(b.position.x, b.end.x):
			line += points.get(Vector2i(x, y), "#")
		print("%02d %s" % [y, line])
