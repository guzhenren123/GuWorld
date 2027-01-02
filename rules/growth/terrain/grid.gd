extends RefCounted

## One read-only view per resolve(). Only the static world index survives.

const Gates = preload("res://rules/growth/rooms/gates.gd")
const DIRECTIONS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const MARKERS := "WRMAFGSv"
# The slice's shallow water varies with gate pressure (including values above 1).
const DEEP_WATER := 2.0


class Layout:
	var id: String
	var band: int
	var cell_size: float
	var rows: Array
	var size: Vector2i
	var bounds: Rect2

	func cell(x: int, y: int) -> Dictionary:
		return {"layout": id, "x": x, "y": y}

	func index(point: Vector2) -> Vector2i:
		return Vector2i(((point - bounds.position) / cell_size).floor())

	func rect(x: int, y: int) -> Rect2:
		return Rect2(bounds.position + Vector2(x, y) * cell_size, Vector2.ONE * cell_size)


var layouts := {}
var edits: Dictionary
var bridges: Dictionary
var revision: int
var reserved := {}
var water_error := false
var _water: Dictionary
var _sample: Callable
var _surfaces := {}
var _gate_by_cell: Dictionary
var _view: Dictionary
# 只索引冻结世界的静态格子。通行许可、出发侧和水层始终由本次查询决定。
static var _index := {}
var _areas := {}
var _from_area := ""
var _closed := {}


static func number(n: Variant) -> bool:
	return (n is int or n is float) and is_finite(n)


static func integer(n: Variant) -> bool:
	# JSON.parse_string also returns integral values as floats.
	return number(n) and n == int(n)


static func valid_pos(p: Variant) -> bool:
	return p is Dictionary and integer(p.get("band")) and p.band >= 1 and p.band <= 6 \
		and number(p.get("x")) and number(p.get("y"))


static func key(c: Dictionary) -> String:
	return "%s:%d:%d" % [c.layout, c.x, c.y]


func load_state(state: Dictionary, args: Dictionary) -> bool:
	var world = state.get("world")
	var terrain = state.get("terrain", {})
	var water = state.get("water", {})
	var services = args.get("services", {})
	if not (world is Dictionary and world.get("layouts") is Dictionary and terrain is Dictionary \
			and water is Dictionary and services is Dictionary):
		return false
	# An older blank snapshot may have [] for bridges. Never discard nonempty
	# unknown records or rewrite a snapshot during a read.
	var bridge_data = terrain.get("bridges", {})
	if bridge_data is Array and bridge_data.is_empty():
		bridge_data = {}
	if not (terrain.get("edits", {}) is Dictionary and bridge_data is Dictionary \
			and integer(terrain.get("revision", 0)) and terrain.get("revision", 0) >= 0):
		return false
	revision = int(terrain.get("revision", 0))
	edits = terrain.get("edits", {})
	bridges = bridge_data
	if not world.get("gate_by_cell", {}) is Dictionary:
		return false
	for field in ["levels", "ice", "cells"]:
		if not water.get(field, {}) is Dictionary:
			return false
	_water = water
	if services.has("A3.sample"):
		if not (services["A3.sample"] is Callable and services["A3.sample"].is_valid()):
			return false
		_sample = services["A3.sample"]
	for id in world.layouts:
		# GDScript inserts StringName keys for dictionary dot assignments.
		if not (id is String or id is StringName) or not _add_layout(str(id), world.layouts[id]):
			return false
	if world.has("gate_by_cell") or world.has("rooms"):
		_load_rooms(state, args)
	if not (world.get("camps", []) is Array and world.get("sites", {}) is Dictionary):
		return false
	for id in world.get("camps", []):
		var site = world.get("sites", {}).get(id, {})
		if site is Dictionary and valid_pos(site.get("pos")):
			var c := locate(site.pos)
			if not c.is_empty():
				reserved[key(c)] = true
	return not layouts.is_empty()


func _room_index(world: Dictionary, band: int) -> Dictionary:
	var cached := _index
	if is_same(world, cached.get("world")):
		return cached
	var gates: Dictionary = world.get("gate_by_cell", {}).duplicate()
	var areas := {}
	var frozen := world.is_read_only()
	for room in world.get("rooms", {}).values():
		if not Gates.has_lock(room):
			# 兼容地标也许还在旧索引里，不能盖掉此格真实的水、冰或桥面。
			if not room.get("gate", {}).is_empty() and gates.get(key(room.gate)) == Gates.gate_id(room):
				gates.erase(key(room.gate))
			continue
		var id := Gates.gate_id(room)
		# 同一条锁可占多格。入口元数据也能独立保护未列入旧索引的锁点。
		for c in [room.get("gate", {})] + room.get("lock_cells", []):
			if c.has_all(["layout", "x", "y"]):
				gates[key(c)] = id
		# 试排期间地形逐房改变，不能按可变 world 的身份复用旧区域。
		# 单格查询不用边界索引；普通扫掠只可能跨过本带的边界。
		if not frozen and band != -1 and (band == 0 or not layouts.has(room.layout) or layouts[room.layout].band != band):
			continue
		if room.get("cells") is Dictionary:
			for k in room.cells:
				areas[k] = id
		else:
			for c in Gates.area_cells(room):
				areas[key(c)] = id
	var result := {"gates": gates, "areas": areas}
	if frozen:
		result.world = world
		_index = result
	return result


func _load_rooms(state: Dictionary, args: Dictionary) -> void:
	_view = state
	var editing := args.has("cells")
	var source = args.get("from")
	if editing and not args.has("from") and state.get("nav") is Dictionary:
		source = state.nav.get("pos")
	var band := int(source.band) if valid_pos(source) else 0
	# 下凿还要检查下一带落脚；无来源的旧地形请求按从锁外发起处理。
	if editing and (band == 0 or args.get("tool") == "sink"):
		band = -1
	var index := _room_index(state.world, band)
	_gate_by_cell = index.gates
	# dig 和 bridge 先检查 reserved。开门、已有地形修改均不能解除保护。
	reserved.merge(_gate_by_cell)
	if index.areas.is_empty() or band == 0:
		return
	_areas = index.areas
	var start := locate(source) if valid_pos(source) else {}
	if not start.is_empty():
		_from_area = _barrier(key(start))
	# A2 的长条工具只需首个格在射程内，其余目标也必须在锁的同一侧。
	if editing and args.cells is Array:
		for input in args.cells:
			var target := cell(input)
			if target.is_empty():
				continue
			var k := key(target)
			if _barrier(k) != _from_area:
				reserved[k] = true
			elif raw(target) == "+":
				# 旧图若把锁区侧壁误标为脆岩，不允许在锁外先凿掉最后一层岩壁。
				for adjacent in neighbors(target):
					if _barrier(key(adjacent)) != _from_area:
						reserved[k] = true
						break


# 从锁内出发的敌人与弹道仍可在本区行动。即使其他方向出现新破口，
# 跨过未开放的区域边界也必须受同一把锁约束。开放区域不在这个索引里。
func _barrier(k: String) -> String:
	var id: String = _areas.get(k, "")
	if not id.is_empty() and not _closed.has(id):
		_closed[id] = Gates.status(_view, id) not in ["cleared", "passing"]
	return id if _closed.get(id, false) else ""


func _add_layout(id: String, data: Variant) -> bool:
	if id.is_empty() or not data is Dictionary or not data.get("id") is String or data.id != id:
		return false
	var origin = data.get("origin")
	var rows = data.get("rows")
	if rows is PackedStringArray:
		rows = Array(rows)
	if not (integer(data.get("band")) and data.band >= 1 and data.band <= 6 \
			and origin is Array and origin.size() == 2 and number(origin[0]) and number(origin[1]) \
			and number(data.get("cell_size")) and data.cell_size > 0 and rows is Array \
			and not rows.is_empty() and rows[0] is String and not rows[0].is_empty()):
		return false
	var l := Layout.new()
	l.id = id
	l.band = int(data.band)
	l.rows = rows
	l.cell_size = data.cell_size
	l.size = Vector2i(rows[0].length(), rows.size())
	for row in rows:
		if not (row is String and row.length() == l.size.x):
			return false
	l.bounds = Rect2(Vector2(origin[0], origin[1]), Vector2(l.size) * l.cell_size)
	if not l.bounds.is_finite() or not l.bounds.end.is_finite() or not l.bounds.has_area():
		return false
	for other: Layout in layouts.values():
		if other.band == l.band and other.bounds.intersects(l.bounds):
			return false
	if not data.get("exits", []) is Array:
		return false
	for exit in data.get("exits", []):
		if not exit is Dictionary:
			return false
		for side in ["from", "to"]:
			var c = exit.get(side)
			if c is Dictionary and c.get("layout") is String and integer(c.get("x")) and integer(c.get("y")):
				reserved[key(c)] = true
	layouts[id] = l
	return true


func cell(input: Variant) -> Dictionary:
	if not (input is Dictionary and input.get("layout") is String and layouts.has(input.layout) \
			and integer(input.get("x")) and integer(input.get("y"))):
		return {}
	var l: Layout = layouts[input.layout]
	if input.x < 0 or input.x >= l.size.x or input.y < 0 or input.y >= l.size.y:
		return {}
	return l.cell(int(input.x), int(input.y))


func locate(pos: Dictionary) -> Dictionary:
	return at(int(pos.band), Vector2(pos.x, pos.y))


func at(band: int, point: Vector2) -> Dictionary:
	for l: Layout in layouts.values():
		if l.band == band and l.bounds.has_point(point):
			var i := l.index(point).clamp(Vector2i.ZERO, l.size - Vector2i.ONE)
			return l.cell(i.x, i.y)
	return {}


func rect(c: Dictionary) -> Rect2:
	return layouts[c.layout].rect(c.x, c.y)


func raw(c: Dictionary) -> String:
	return layouts[c.layout].rows[c.y][c.x]


func _material(c: Dictionary, k: String) -> String:
	var glyph := raw(c)
	if glyph == "+" and not reserved.has(k) and edits.get(k) in [".", "v"]:
		return edits[k]
	return glyph


static func _solid(glyph: String) -> bool:
	# Unknown solid materials fail closed. Water never erodes rock by itself.
	return glyph not in [".", "~"] and not MARKERS.contains(glyph)


func opaque(c: Dictionary) -> bool:
	# Sight and impact validation do not need an A3.sample call per floor cell.
	var k := key(c)
	if _gate_by_cell.has(k) or (not _areas.is_empty() and _barrier(k) != _from_area):
		return surface(c, k).opaque
	return _solid(_material(c, k))


func surface(c: Dictionary, k := "") -> Dictionary:
	if k.is_empty():
		k = key(c)
	if not _surfaces.has(k):
		_surfaces[k] = _surface(c, k)
	return _surfaces[k]


func _surface(c: Dictionary, k: String) -> Dictionary:
	if not _areas.is_empty() and _barrier(k) != _from_area:
		return {"material": "#", "walkable": false, "opaque": true, "wet": false, "destructible": false}
	if _gate_by_cell.has(k):
		return Gates.surface(_view, _gate_by_cell[k])
	var glyph := _material(c, k)
	if _solid(glyph):
		return {"material": glyph, "walkable": false, "opaque": true, "wet": false,
			"destructible": glyph == "+" and not reserved.has(k)}
	if not reserved.has(k) and glyph in [".", "~"] and bridges.get(k) in ["temporary", "crust"]:
		return {"material": bridges[k], "walkable": true, "opaque": false, "wet": false,
			"destructible": false}
	var overlay := _overlay(c, k, glyph == "~")
	var frozen := bool(overlay.get("frozen", false))
	var wet := not frozen and bool(overlay.get("wet", false))
	var material := "." if glyph == "~" else glyph
	if frozen:
		material = "ice"
	elif wet:
		material = "~"
	return {"material": material, "walkable": not wet or overlay.get("depth", 1) < DEEP_WATER,
		"opaque": false, "wet": wet, "destructible": false}


func _overlay(c: Dictionary, k: String, shallow: bool) -> Dictionary:
	# A3.sample is authoritative when bound. A lightweight snapshot can also supply
	# per-cell samples or numeric levels / remaining ice ticks using the same key.
	var sample = _water.get("cells", {}).get(k)
	if _sample.is_valid():
		var result = _sample.call({"cell": c.duplicate()})
		if not (result is Dictionary and result.get("ok") is bool and result.ok and result.get("value") is Dictionary):
			water_error = true
			return {}
		sample = result.value
	if sample == null:
		var depth = _water.get("levels", {}).get(k, 1 if shallow else 0)
		var ice = _water.get("ice", {}).get(k, 0)
		if depth is Dictionary:
			depth = depth.get("depth")
		if depth is bool:
			depth = int(depth)
		if number(depth) and depth >= 0 and (ice is bool or number(ice)):
			return {"wet": depth > 0, "frozen": float(ice) > 0, "depth": depth}
	elif sample is Dictionary and sample.get("wet") is bool and sample.get("frozen") is bool \
			and number(sample.get("depth", 1)) and sample.get("depth", 1) >= 0:
		return sample
	water_error = true
	return {}


func neighbors(c: Dictionary) -> Array:
	var l: Layout = layouts[c.layout]
	var out := []
	for d: Vector2i in DIRECTIONS:
		var i := Vector2i(c.x, c.y) + d
		if i.x >= 0 and i.x < l.size.x and i.y >= 0 and i.y < l.size.y:
			out.append(l.cell(i.x, i.y))
		elif layouts.size() > 1:
			_seam(l, l.rect(c.x, c.y), d, out)
	return out


func _seam(l: Layout, r: Rect2, d: Vector2i, out: Array) -> void:
	# Across a seam all cells sharing a positive length of edge are neighbors.
	# A diagonal corner or a gap, however small, never creates a link.
	var axis := 0 if d.x else 1
	var side := 1 - axis
	for other: Layout in layouts.values():
		if other == l or other.band != l.band:
			continue
		if d[axis] > 0 and r.end[axis] != other.bounds.position[axis]:
			continue
		if d[axis] < 0 and r.position[axis] != other.bounds.end[axis]:
			continue
		var first := maxf(r.position[side], other.bounds.position[side])
		var last := minf(r.end[side], other.bounds.end[side])
		if first >= last:
			continue
		var base := other.bounds.position[side]
		var i := Vector2i.ZERO
		i[axis] = 0 if d[axis] > 0 else other.size[axis] - 1
		var begin := maxi(0, floori((first - base) / other.cell_size))
		var end := mini(other.size[side], ceili((last - base) / other.cell_size))
		for n in range(begin, end):
			i[side] = n
			out.append(other.cell(i.x, i.y))
