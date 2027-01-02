extends RefCounted

const Ports = preload("res://rules/growth/integration/ports.gd")
const Grid = preload("res://rules/growth/travel/grid.gd")
const Field = preload("res://rules/growth/combat/field.gd")
const Gates = preload("res://rules/growth/rooms/gates.gd")
const Dungeon = preload("res://rules/dungeon/dungeon_state.gd")


# Probe the generated floor before accepting it. Use isolated water snapshots
# and hypothetical cleared trails; no door pass, edits or visits enter play.
static func verify(ports: Ports, meta: Dictionary, world: Dictionary, route: Array, radius: float) -> Dictionary:
	if world.get("generator_version") != 2 or world.get("start_arena_id") != meta.start_arena_id \
			or world.get("seed") != meta.seed or not world.get("rooms") is Dictionary \
			or not world.get("groups") is Dictionary or not world.get("gate_by_cell") is Dictionary \
			or not world.get("sites") is Dictionary or not world.get("layouts") is Dictionary:
		return Ports.result("bad_input")
	# The three-candidate X0 route still describes the original D3 slice.
	# A full R1 route has variable group sizes; only physical locks are indexed.
	var groups := {}
	var locks := {}
	var legacy := route.size() == 3
	for entry in route:
		var room = world.rooms.get(entry.id)
		if not room is Dictionary or not entry.keys().all(func(k): return room.get(k) == entry[k]) \
				or not _valid_region(world, room, legacy):
			return Ports.result("blocked", {"seed": meta.seed, "room_id": entry.id})
		if not groups.has(entry.depth):
			groups[entry.depth] = []
		groups[entry.depth].append(entry.id)
		var key := Grid.cell_key(room.gate)
		if Gates.has_lock(room):
			if locks.has(key):
				return Ports.result("blocked", {"seed": meta.seed, "room_id": entry.id, "cell": room.gate})
			locks[key] = room.gate_id
		elif world.gate_by_cell.has(key):
			return Ports.result("blocked", {"seed": meta.seed, "room_id": entry.id, "cell": room.gate})
	if groups.size() != (2 if legacy else Dungeon.ROOMS_PER_CHAPTER) \
			or groups != world.groups or locks != world.gate_by_cell or world.rooms.size() != route.size():
		return Ports.result("blocked", {"seed": meta.seed, "reason": "room_index"})
	# The layout is final. Let A2 reuse its static index for both water views.
	var floor_view := world.duplicate()
	floor_view.make_read_only()
	var probe := {"meta": meta, "world": floor_view, "terrain": {"revision": 0, "edits": {}, "bridges": {}},
		"water": {}, "combat": {"status": "idle"}, "rooms": {"trail": [], "picked": ""}}
	for mode in ["west", "down"]:
		probe.rooms.trail = []
		var water := ports.invoke("A3", "reflow" if mode == "west" else "set_gate", probe,
			{"cells": [], "mode": mode}, "verify:" + mode)
		if not water.ok or water.patch.get("water", {}).get("gate") != mode:
			return Ports.result("blocked", {"seed": meta.seed, "gate": mode})
		probe.water = water.patch.water
		for entry in route:
			var room: Dictionary = world.rooms[entry.id]
			if not _reachable(ports.modules.A2, probe, room, radius):
				return Ports.result("blocked", {"seed": meta.seed, "room_id": entry.id, "gate": mode,
					"shape_id": room.get("shape_id", ""), "cell": Gates.entry(room), "retry": room.get("retry", 0)})
	return Ports.result()


static func _valid_region(world: Dictionary, room: Dictionary, legacy: bool) -> bool:
	if not world.sites.get(room.get("site")) is Dictionary or world.sites[room.site].get("layout") != room.get("layout") \
			or not world.sites[room.site].get("pos") is Dictionary \
			or room.get("gate_id") != room.id + ":gate" or not room.get("spawn_cells") is Array:
		return false
	for key in ["outside", "inside", "gate"]:
		if Grid.center(world, room.get(key)).is_empty() or room[key].layout != room.layout:
			return false
	if not legacy:
		if not room.get("has_lock") is bool or not (room.get("cells") is Array or room.get("cells") is Dictionary) \
				or not room.get("entry_cells") is Array \
				or room.inside not in room.entry_cells or room.get("entry") != (room.outside if room.has_lock else room.inside) \
				or not room.get("retry") is int or room.retry < 0:
			return false
		for cell in room.entry_cells:
			if Grid.center(world, cell).is_empty() or not Gates.contains(room, cell):
				return false
	if not Gates.contains(room, room.inside) or Gates.contains(room, room.outside):
		return false
	if room.room_type in Dungeon.SAFE_POOL:
		return room.spawn_cells.is_empty() and not Grid.center(world, room.get("service_cell")).is_empty() \
			and Gates.contains(room, room.service_cell)
	return room.spawn_cells.size() >= 4 + int(room.room_type == "boss_room")


static func _reachable(terrain, probe: Dictionary, room: Dictionary, radius: float) -> bool:
	var world: Dictionary = probe.world
	var outside := Grid.center(world, room.outside)
	var inside := Grid.center(world, room.inside)
	var locked := Gates.has_lock(room)
	# A2 consumes the exact A3 level/ice snapshot. No A3 callback per BFS cell.
	probe.rooms.trail = []
	for depth in range(1, room.depth):
		probe.rooms.trail.append(world.groups[depth][0])
	var approach: Dictionary = terrain.resolve("path", probe,
		{"from": world.sites[room.site].pos, "to": Grid.center(world, Gates.entry(room)), "radius": radius})
	var segment := {"from": outside, "to": inside, "radius": radius}
	var shut: Dictionary = terrain.resolve("sweep", probe, segment)
	var ray: Dictionary = terrain.resolve("trace", probe, segment)
	if not approach.ok or not shut.ok or shut.value.hit != locked or not ray.ok or ray.value.clear == locked \
			or terrain.resolve("path", probe, segment).code != ("blocked" if locked else "ok"):
		return false
	# R2 reserves the first five spaced points for the opening formation.
	var safe: bool = room.room_type in Dungeon.SAFE_POOL
	for cell in [room.service_cell] if safe else room.spawn_cells.slice(0, 5):
		var target := Grid.center(world, cell)
		if target.is_empty() or not Gates.contains(room, cell) or not terrain.resolve("path", probe,
				{"from": inside, "to": target, "radius": radius if safe else Field.MAX_FOOT_RADIUS}).ok:
			return false
	probe.rooms.trail.append(room.id)
	for endpoints in [[outside, inside], [inside, outside]]:
		segment.from = endpoints[0]
		segment.to = endpoints[1]
		var through: Dictionary = terrain.resolve("sweep", probe, segment)
		ray = terrain.resolve("trace", probe, segment)
		if not through.ok or through.value.hit or through.value.pos != segment.to or not ray.ok or not ray.value.clear:
			return false
	return true
