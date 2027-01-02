extends RefCounted

const Grid = preload("res://rules/growth/terrain/grid.gd")
const Motion = preload("res://rules/growth/terrain/motion.gd")
const STRIP_LENGTH := 7
const STRIP_WIDTH := 2


## from/to are world positions; cell/cells are layout-local indices. Blocked
## sweeps and rays are successful observations. An impossible route is blocked.
## At a gap / unloaded edge the hit cell is empty; there is no material to dig.
## X supplies command_id and character_id. A confirmed impact (from) takes
## precedence over nav.pos; a view without either validates just the hit area.
## bridge modes: temporary, break (temporary only), crust (stable).
## sink returns landing, leaving all movement / layer changes to A8 via X.
static func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
	if op not in ["query", "sweep", "trace", "path", "dig", "bridge"]:
		return _reject("unsupported", "operation")
	var grid := Grid.new()
	if not grid.load_state(state, args):
		return _reject("bad_input", "state")
	var result: Dictionary
	match op:
		"query":
			var c := grid.cell(args.get("cell"))
			if c.is_empty():
				return _reject("bad_input", "cell")
			result = _ok(grid.surface(c))
		"dig", "bridge":
			result = _change(grid, op, state, args)
		_:
			result = _motion(grid, op, args)
	if grid.water_error:
		return _reject("unmet", "water_unavailable")
	return result


static func _ok(value: Dictionary) -> Dictionary:
	return {"ok": true, "code": "ok", "value": value, "patch": {}, "events": []}


static func _reject(code: String, reason: String) -> Dictionary:
	return {"ok": false, "code": code, "value": {"reason": reason}, "patch": {}, "events": []}


static func _motion(grid: Grid, op: String, args: Dictionary) -> Dictionary:
	if not Grid.valid_pos(args.get("from")) or not Grid.valid_pos(args.get("to")):
		return _reject("bad_input", "position")
	var radius = args.get("radius", 0.0)
	if not Grid.number(radius) or radius < 0:
		return _reject("bad_input", "radius")
	var band := int(args.from.band)
	if band != args.to.band:
		return _reject("blocked", "different_band")
	var a := Vector2(args.from.x, args.from.y)
	var b := Vector2(args.to.x, args.to.y)
	var area := Rect2(a, Vector2.ZERO).expand(b).grow(radius)
	if not area.is_finite() or not area.end.is_finite() or grid.at(band, a).is_empty():
		return _reject("bad_input", "position")
	if op == "trace":
		var contact := Motion.cast(grid, band, a, b, 0.0, true)
		return _ok({"clear": contact.is_empty(), "hit_cell": contact.get("cell", {})})
	if op == "sweep":
		return _ok(Motion.sweep(grid, band, a, b, radius))
	if grid.at(band, b).is_empty():
		return _reject("bad_input", "position")
	var cells := Motion.path(grid, band, a, b, radius)
	if cells.is_empty():
		var blocked := _reject("blocked", "no_path")
		blocked.value["cells"] = []
		return blocked
	return _ok({"cells": cells})


static func _change(grid: Grid, op: String, state: Dictionary, args: Dictionary) -> Dictionary:
	for field in ["character_id", "command_id"]:
		if not (args.get(field) is String and not args[field].strip_edges().is_empty()):
			return _reject("bad_input", field)
	var meta = state.get("meta", {})
	if not meta is Dictionary or not meta.get("character_id", args.character_id) is String \
			or meta.get("character_id", args.character_id) != args.character_id:
		return _reject("stale", "character_id")
	var mode = args.get("tool" if op == "dig" else "mode")
	var modes := ["basic", "crush", "sink"] if op == "dig" else ["temporary", "break", "crust"]
	if not mode is String or mode not in modes or not args.get("cells") is Array or args.cells.is_empty():
		return _reject("bad_input", "request")
	var targets := {}
	var band := 0
	for input in args.cells:
		var c := grid.cell(input)
		if c.is_empty():
			return _reject("bad_input", "cell")
		var l: Grid.Layout = grid.layouts[c.layout]
		if band != 0 and band != l.band:
			return _reject("blocked", "different_band")
		band = l.band
		var k := Grid.key(c)
		if grid.reserved.has(k) or Grid.MARKERS.contains(grid.raw(c)) or (op == "bridge" and grid.edits.get(k) == "v"):
			return _reject("blocked", "protected")
		targets[k] = c
	var nav = state.get("nav", {})
	if not nav is Dictionary:
		return _reject("bad_input", "nav")
	# A4/C2 may supply the actual impact point, e.g. for a projectile away from nav.
	var source = args.get("from", nav.get("pos"))
	if args.has("from") or nav.has("pos"):
		if not Grid.valid_pos(source) or grid.locate(source).is_empty():
			return _reject("bad_input", "position")
		if source.band != band:
			return _reject("blocked", "different_band")
	if not _in_range(grid, targets, mode, source):
		return _reject("blocked", "out_of_range")
	return _apply(grid, targets, op, mode, args.command_id)


static func _in_range(grid: Grid, targets: Dictionary, mode: String, source: Variant) -> bool:
	# Single-cell tools and connected strips have different hit limits.
	var limit := 1 if mode in ["basic", "sink"] else STRIP_LENGTH * STRIP_WIDTH
	if targets.size() > limit:
		return false
	var first: Dictionary = targets.values()[0]
	var extent := grid.rect(first)
	var unit := extent.size.x
	var queue := [first]
	var seen := {Grid.key(first): true}
	var head := 0
	var reached := source == null
	while head < queue.size():
		var c: Dictionary = queue[head]
		head += 1
		var box := grid.rect(c)
		extent = extent.merge(box)
		unit = minf(unit, box.size.x)
		if not reached:
			var p := Vector2(source.x, source.y)
			if p.distance_to(p.clamp(box.position, box.end)) <= box.size.x:
				var hit := Motion.cast(grid, source.band, p, box.get_center(), 0.0, true)
				reached = hit.is_empty() or hit.cell == c
		for n: Dictionary in grid.neighbors(c):
			var k := Grid.key(n)
			if targets.has(k) and not seen.has(k):
				seen[k] = true
				queue.append(n)
	return reached and seen.size() == targets.size() \
		and maxf(extent.size.x, extent.size.y) <= STRIP_LENGTH * unit \
		and minf(extent.size.x, extent.size.y) <= STRIP_WIDTH * unit


static func _apply(grid: Grid, targets: Dictionary, op: String, mode: String, command_id: String) -> Dictionary:
	var edits := grid.edits.duplicate()
	var bridges := grid.bridges.duplicate()
	var changed := []
	var landing := {}
	for k in targets:
		var c: Dictionary = targets[k]
		if op == "dig":
			if grid.raw(c) != "+":
				return _reject("blocked", "material")
			if edits.get(k) in [".", "v"]:
				continue
			if mode == "sink":
				# Only brittle rock over a real, standable lower cell can become a shaft.
				var below: int = grid.layouts[c.layout].band + 1
				landing = grid.at(below, grid.rect(c).get_center())
				if landing.is_empty() or not grid.surface(landing).walkable:
					return _reject("blocked", "no_landing")
			edits[k] = "v" if mode == "sink" else "."
		elif mode == "break":
			if bridges.get(k) != "temporary":
				return _reject("blocked", "not_temporary")
			bridges.erase(k)
		else:
			if bridges.get(k) == mode:
				continue
			if not grid.surface(c).wet:
				return _reject("blocked", "material")
			bridges[k] = mode
		changed.append(c)
	if changed.is_empty():
		return _reject("already_claimed", "unchanged")
	var revision := grid.revision + 1
	var payload := {"revision": revision, "cells": changed}
	var result := _ok(payload.duplicate(true))
	if not landing.is_empty():
		result.value["landing"] = landing
	result.patch["terrain"] = {"revision": revision, "edits": edits, "bridges": bridges}
	result.events.append({"id": command_id + ":0", "type": "terrain.changed", "source": "A2",
		"payload": payload})
	return result
