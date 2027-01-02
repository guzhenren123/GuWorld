extends RefCounted

const Gates = preload("res://rules/growth/rooms/gates.gd")

# Stone Forest's 36-unit boss hurtbox is wider than a one-cell breach.
# Sweep its feet, retaining the full radius for combat and enemy separation.
const MAX_FOOT_RADIUS := 28.0

# A query view lives for one command. Only the next steering cell may carry
# over, and it still needs a fresh sweep before it can guide movement.
var layouts: Dictionary
var services: Dictionary
var error := ""
var steering := {}
var _previous := {}
var _surface: int


func _init(state: Dictionary, queries: Dictionary) -> void:
	var world = state.get("world", {})
	if world is Dictionary and world.get("layouts") is Dictionary:
		layouts = world.layouts
	services = queries
	var combat: Dictionary = state.get("combat", {})
	if combat.get("steering") is Dictionary:
		_previous = combat.steering
	# A2 edits (including bridges) bump revision. Thawing changes ice keys;
	# a mere countdown has no effect on pathfinding.
	var water: Dictionary = state.get("water", {})
	_surface = hash([layouts.keys(), state.get("terrain", {}).get("revision"), water.get("levels"),
		water.get("ice", {}).keys()])


static func number(n: Variant) -> bool:
	return (n is float or n is int) and is_finite(n)


static func valid(p: Variant) -> bool:
	return p is Dictionary and p.get("band") is int and p.band >= 1 and p.band <= 6 \
		and number(p.get("x")) and number(p.get("y"))


static func xy(p: Dictionary) -> Vector2:
	return Vector2(p.x, p.y)


static func pos(band: int, v: Vector2) -> Dictionary:
	return {"band": band, "x": v.x, "y": v.y}


static func foot_radius(combat_radius: float) -> float:
	return minf(combat_radius, MAX_FOOT_RADIUS)


static func move_intent(origin: Dictionary, velocity: Vector2, dt: float, radius := 28.0) -> Dictionary:
	return {"target": "A8", "op": "move", "args": {
		"to": pos(origin.band, xy(origin) + velocity * dt), "radius": radius,
	}}


func cell_at(p: Dictionary) -> Dictionary:
	for id in layouts:
		var layout: Dictionary = layouts[id]
		if layout.band != p.band:
			continue
		var x := floori((float(p.x) - layout.origin[0]) / layout.cell_size)
		var y := floori((float(p.y) - layout.origin[1]) / layout.cell_size)
		if y >= 0 and y < layout.rows.size() and x >= 0 and x < layout.rows[y].length():
			return {"layout": str(id), "x": x, "y": y}
	return {}


func center(cell: Variant) -> Dictionary:
	if not cell is Dictionary or not layouts.has(cell.get("layout")) \
			or not cell.get("x") is int or not cell.get("y") is int:
		return {}
	var layout: Dictionary = layouts[cell.layout]
	if cell.y < 0 or cell.y >= layout.rows.size() or cell.x < 0 or cell.x >= layout.rows[cell.y].length():
		return {}
	return {"band": layout.band, "x": layout.origin[0] + (cell.x + 0.5) * layout.cell_size,
		"y": layout.origin[1] + (cell.y + 0.5) * layout.cell_size}


func marker(symbol: String, band: int) -> Dictionary:
	for id in layouts:
		var layout: Dictionary = layouts[id]
		if layout.band == band:
			for y in layout.rows.size():
				var x: int = layout.rows[y].find(symbol)
				if x >= 0:
					return center({"layout": id, "x": x, "y": y})
	return {}


static func in_room(room: Dictionary, cell: Dictionary) -> bool:
	# Use the same membership as RM, including holes and disconnected pockets.
	# The legacy D3 fixtures have no area cells and still need RM's fallback.
	return Gates.contains(room, cell)


func entry_point(room: Dictionary) -> Dictionary:
	var cell: Dictionary = room.get("inside", {}) if Gates.has_lock(room) else Gates.entry(room)
	return center(cell) if in_room(room, cell) else {}


func can_enter(room: Dictionary, player: Dictionary) -> bool:
	if not in_room(room, cell_at(player)):
		return false
	var anchor := entry_point(room)
	if anchor.is_empty() or (Gates.has_lock(room) and player != anchor):
		return false
	# In an unlocked area, crossing the edge need not land on a cell center.
	return _motion(player, player, 12.0).get("hit") == false


func _reserved(room: Dictionary, cell: Dictionary) -> bool:
	var p := Vector2i(cell.x, cell.y)
	# A wide bank may have several entrances. Recheck even backup candidates
	# against the whole mouth, independent of where the player is now.
	for entry in room.get("entry_cells", []):
		if entry.get("layout") == cell.layout and p.distance_squared_to(Vector2i(entry.x, entry.y)) < 16:
			return true
	for c in [room.get("gate", {}), room.get("service_cell", {})] + room.get("lock_cells", []):
		if c is Dictionary and c.get("layout") == cell.layout and p.distance_squared_to(Vector2i(c.x, c.y)) < 4:
			return true
	for link in layouts[room.layout].get("exits", []):
		if link.get("from") == cell:
			return true
	return false


# R2 supplies ordered candidates. Recheck them against this frame's player,
# occupants (including warnings), walls and water before A4 spends a spawn.
func spawn_point(room: Dictionary, player: Dictionary, enemies: Array, cursor: int, radius: float) -> Dictionary:
	var cells: Array = room.spawn_cells
	var size: float = layouts[room.layout].cell_size
	var entry := entry_point(room)
	var target := center(cell_at(player))
	if entry.is_empty() or target.is_empty():
		return {}
	for i in cells.size():
		var cell = cells[(cursor + i) % cells.size()]
		var point := center(cell)
		if point.is_empty() or not in_room(room, cell) or _reserved(room, cell):
			continue
		var at := xy(point)
		if at.distance_to(xy(entry)) < 4.0 * size or at.distance_to(xy(player)) < 4.0 * size:
			continue
		if enemies.any(func(e): return at.distance_to(xy(e.pos)) < radius + e.radius or cell_at(e.pos) == cell):
			continue
		var surface := _ask("query", {"cell": cell})
		if error != "":
			return {}
		if not surface.get("walkable", false) or surface.get("wet", false) or surface.get("material") != ".":
			continue
		# The player's center can be closer to a wall than an enemy can stand.
		# Validate reachability to the center of that cell, as in waypoint().
		var feet := foot_radius(radius)
		if _motion(point, point, feet).get("hit", true):
			continue
		var direct := _motion(point, target, feet)
		if error != "":
			return {}
		if not direct.hit and xy(direct.pos).is_equal_approx(xy(target)):
			return point
		var path := _ask("path", {"from": point, "to": target, "radius": feet})
		if not path.get("cells", []).is_empty():
			return point
	return {}


func _ask(op: String, args: Dictionary) -> Dictionary:
	if error != "":
		return {}
	var query: Variant = services.get("A2." + op)
	if not query is Callable or not query.is_valid():
		error = "unsupported"
		return {}
	var result: Variant = query.call(args.duplicate(true))
	if not result is Dictionary or not result.get("value") is Dictionary or not result.get("ok") is bool:
		error = "bad_input"
		return {}
	if result.get("ok") != true:
		if op == "path" and result.get("code") in ["blocked", "unmet"]:
			return {"cells": []}
		error = str(result.get("code", "blocked"))
		if error.is_empty() or error == "ok":
			error = "bad_input"
		return {}
	return result.value


func _motion(a: Dictionary, b: Dictionary, radius: float) -> Dictionary:
	if a.band != b.band:
		error = "blocked"
		return {}
	var reply := _ask("sweep", {"from": a, "to": b, "radius": radius})
	if not valid(reply.get("pos")) or reply.pos.band != a.band or not reply.get("hit") is bool \
			or not reply.get("cell", {}) is Dictionary:
		if error == "":
			error = "bad_input"
		return {}
	return reply


func sweep(a: Dictionary, b: Dictionary, radius: float) -> Dictionary:
	return _motion(a, b, radius).get("pos", a).duplicate()


# Project separation and knockback onto the tangent of the A2 contact.
# At a rounded corner both axis-aligned steps can be blocked even when the
# tangent is clear. A2 still validates every actual displacement.
func slide(a: Dictionary, b: Dictionary, radius: float) -> Dictionary:
	var contact := _motion(a, b, radius)
	var stop: Dictionary = contact.get("pos", a).duplicate()
	if not contact.get("hit", false) or radius <= 0:
		return stop
	var cell: Dictionary = contact.get("cell", {})
	var middle := center(cell)
	if middle.is_empty():
		return stop
	var half: Vector2 = Vector2.ONE * layouts[cell.layout].cell_size * 0.5
	var closest := xy(stop).clamp(xy(middle) - half, xy(middle) + half)
	var normal := closest.direction_to(xy(stop))
	var rest := xy(b) - xy(stop)
	if normal.is_zero_approx() or rest.dot(normal) >= 0:
		return stop
	var tangent := rest.slide(normal)
	return stop if tangent.is_zero_approx() else sweep(stop, pos(a.band, xy(stop) + tangent), radius)


func waypoint(a: Dictionary, target: Dictionary, radius: float) -> Dictionary:
	if a.band != target.band:
		return a
	var direct := sweep(a, target, radius)
	if xy(direct).is_equal_approx(xy(target)):
		return target
	if error != "":
		return a
	var here := cell_at(a)
	var there := cell_at(target)
	if here.is_empty() or there.is_empty():
		return a
	# A player may be closer to the wall than a pursuer can stand. Keep
	# contact and attacks available at the end of an unobstructed approach.
	if xy(direct).distance_to(xy(target)) <= radius and segment(a, target).get("wall", {}).is_empty():
		return target
	var origin := center(here)
	var key := hash([_surface, here, there, radius])
	var via: Variant = _previous.get(key)
	if via == null:
		# Starting a path exactly on a cell edge can send a body back through
		# the cell it just left when it needs to turn. Route center to center.
		var route := _ask("path", {"from": origin, "to": center(there), "radius": radius})
		if not route.get("cells") is Array:
			if error == "":
				error = "bad_input"
			return a
		for cell in route.cells:
			if cell != here:
				via = cell
				break
		if via == null:
			return a
	var point := center(via)
	if point.is_empty() or point.band != a.band:
		error = "bad_input"
		return a
	steering[key] = via
	# Straighten out inside the current cell before rounding a tight corner.
	return point if xy(sweep(a, point, radius)).is_equal_approx(xy(point)) else origin


# Clip the *whole* segment before testing actors. A2.trace identifies the
# blocking surface; a point sweep supplies the contact position, not its center.
func segment(a: Dictionary, b: Dictionary) -> Dictionary:
	if a.band != b.band:
		error = "blocked"
		return {}
	var trace := _ask("trace", {"from": a, "to": b})
	if not trace.get("clear") is bool:
		if error == "":
			error = "bad_input"
		return {}
	if trace.clear:
		return {"to": b, "wall": {}}
	var wall: Variant = trace.get("hit_cell")
	# A2 represents the outer edge of loaded ground as a hit with no cell.
	# It ends the shot but cannot receive a dig. It must not reject the tick.
	if wall is Dictionary and wall.is_empty():
		return {"to": sweep(a, b, 0.0), "wall": {"boundary": true}}
	var point := center(wall)
	if point.is_empty() or point.band != a.band:
		error = "blocked"
		return {}
	return {"to": sweep(a, b, 0.0), "wall": wall.duplicate()}


func impact(cell: Dictionary, tool: String, occupants: Array) -> Dictionary:
	if cell.is_empty() or cell.get("boundary", false):
		return {}
	var material := _ask("query", {"cell": cell})
	if material.get("destructible", false) and tool in ["basic", "crush", "sink"]:
		# A2 validates reach from the confirmed impact, even for long shots.
		return {"type": "terrain.request", "payload": {"op": "dig", "args": {
			"cells": [cell], "tool": tool, "from": center(cell),
		}}}
	if material.get("wet", false):
		if tool == "lightning":
			return {"type": "water.request", "payload": {"op": "shock", "args": {"cell": cell, "entities": occupants}}}
		if tool == "ice":
			# 凝足蛊, rank 1: 1.35 seconds at the simulation's 60 Hz.
			return {"type": "water.request", "payload": {"op": "freeze", "args": {"cells": [cell], "ticks": 81}}}
	return {}
