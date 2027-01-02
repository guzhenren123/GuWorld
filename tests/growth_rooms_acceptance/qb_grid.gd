extends RefCounted

# Q04/Q05 的四邻域基准。只用原始行、已观察到的地形变化、水位和门表。
const DIRS := [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN]
const LAYOUT := {3: "surface3", 4: "ferry4", 5: "river5"}


static func pt(c: Dictionary) -> Vector2i:
	return Vector2i(c.x, c.y)


static func pos(p: Vector2i, band: int) -> Dictionary:
	return {"band": band, "x": p.x * 64.0 + 32, "y": p.y * 64.0 + 32}


static func key(layout: String, p: Vector2i) -> String:
	return "%s:%d:%d" % [layout, p.x, p.y]


static func tiles(s: Dictionary, layout: String) -> Dictionary:
	var result := {}
	var rows: Array = s.world.layouts[layout].rows
	var edits: Dictionary = s.terrain.edits
	for y in rows.size():
		for x in rows[y].length():
			var token: String = rows[y][x]
			if token == "#":
				continue
			var p := Vector2i(x, y)
			var k := key(layout, p)
			if token == "+":
				token = edits.get(k, "+")
			if ".~WRMAFGSv".contains(token) and (s.water.levels.get(k, 0) < 2 or s.water.ice.get(k, 0) > 0):
				result[p] = true
	for id in s.get("rooms", {}).get("trail", []):
		var r: Dictionary = s.world.rooms[id]
		if r.layout == layout and r.has_lock:
			result[pt(r.gate)] = true
	return result


static func flood(floor_set: Dictionary, start: Vector2i, end := Vector2i(-1, -1)) -> Dictionary:
	if not floor_set.has(start):
		return {}
	var pending := [start]
	var previous := {start: start}
	var i := 0
	while i < pending.size():
		var p: Vector2i = pending[i]
		if p == end:
			break
		i += 1
		for d: Vector2i in DIRS:
			var next := p + d
			if floor_set.has(next) and not previous.has(next):
				previous[next] = p
				pending.append(next)
	return previous


static func route(floor_set: Dictionary, start: Vector2i, end: Vector2i) -> Array:
	var from := flood(floor_set, start, end)
	var steps := []
	if from.has(end):
		var p := end
		steps.append(p)
		while p != start:
			p = from[p]
			steps.append(p)
		steps.reverse()
	return steps
