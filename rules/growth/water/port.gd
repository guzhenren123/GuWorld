extends RefCounted

# A3 owns only the water overlay.  The port is deliberately stateless: X passes
# the current water block in and receives a complete replacement water block.

const DEFAULT_AMOUNT := 100.0
const LIFT_PRESSURE := 1.0
const WEST_DEPTHS := {
	"D4": 1.0,
	"E4": 0.7,
	"E5": 0.25,
	"E6": 0.2,
}
const DOWN_DEPTHS := {
	"E4": 0.5,
	"E5": 0.8,
	"D5": 0.7,
	"D6": 0.9,
	"E6": 1.25,
}
const SITE_LINKS := {
	"D4": ["E4"],
	"E4": ["D4", "E5"],
	"E5": ["E4", "D5"],
	"D5": ["E5", "D6"],
	"D6": ["D5", "E6"],
	"E6": ["D6"],
}
const NAMED_LEVEL_KEYS := ["D4", "E4", "E5", "D5", "D6", "E6"]
const WEST_NAMED_LEVELS := {
	"D4": 1.0,
	"E4": 0.7,
	"E5": 0.25,
	"D5": 0.0,
	"D6": 0.0,
	"E6": 0.2,
}
const DOWN_NAMED_LEVELS := {
	"D4": 0.0,
	"E4": 0.5,
	"E5": 0.8,
	"D5": 0.7,
	"D6": 0.9,
	"E6": 1.25,
}
const WEST_FLOW_ROUTE := ["E4", "D4"]
const DOWN_FLOW_ROUTE := ["E4", "E5", "D5", "D6", "E6"]


static func initial_state() -> Dictionary:
	return _normalise({
		"gate": "west",
		"levels": WEST_DEPTHS.duplicate(true),
		"reservoirs": {"main": DEFAULT_AMOUNT},
		"ice": {},
		"charge": {},
		"lift_ready": false,
	})


static func default_state() -> Dictionary:
	return initial_state()


# Save/rollback compatibility helper.  It only adds the A3 summary fields and
# never scans a layout or changes an existing grid-key depth.
static func compat_water(water: Dictionary) -> Dictionary:
	return _normalise(water)


# X/A6 can use this read-only adapter for old frames.  It returns only the two
# public booleans and does not expose a route or hidden water cells.
static func view_flags(water_or_state: Dictionary) -> Dictionary:
	var flow := flow_view(water_or_state)
	return {"wheel": bool(flow.get("wheel", false)), "tracks": bool(flow.get("tracks", false))}


static func flow_view(water_or_state: Dictionary) -> Dictionary:
	var block := _read_water(water_or_state)
	var gate := str(block.get("gate", "west"))
	if gate not in ["west", "down"]:
		gate = "west"
	var levels: Dictionary = block.get("levels", {})
	var reservoirs: Dictionary = block.get("reservoirs", {"main": DEFAULT_AMOUNT})
	var named := _named_levels_from(levels, gate, _reservoir_total(reservoirs))
	return _flow_for_gate(gate, named, _reservoir_total(reservoirs))


static func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
	# sample is on the movement/query hot path.  It reads the supplied block
	# directly and never duplicates the complete water overlay.
	if op == "sample" or op == "query":
		return _sample(_read_water(state), args)
	var water := _water_state(state)
	match op:
		"set_gate":
			return _set_gate(water, args, state)
		"reflow":
			return _reflow(water, args, state)
		"freeze":
			return _freeze(water, args)
		"shock":
			return _shock(water, args)
		"step":
			return _step(water, args)
		_:
			return _reject("unsupported")


static func _read_water(state: Dictionary) -> Dictionary:
	if state.has("water") and state.water is Dictionary:
		return state.water
	return state


static func _water_state(state: Dictionary) -> Dictionary:
	if state.has("water") and state.water is Dictionary:
		return state.water.duplicate(true)
	if state.has("world") or state.has("terrain") or state.has("meta"):
		var block: Dictionary = {}
		for key in ["gate", "levels", "reservoirs", "ice", "charge", "lift_ready"]:
			if state.has(key):
				block[key] = state[key]
		return block
	return state.duplicate(true)


static func _normalise(water: Dictionary) -> Dictionary:
	var result := water.duplicate(true)
	if not result.has("gate") or not (result.gate is String) or not ["west", "down"].has(result.gate):
		result.gate = "west"
	if not result.has("levels") or not (result.levels is Dictionary):
		result.levels = {}
	if not result.has("reservoirs") or not (result.reservoirs is Dictionary):
		result.reservoirs = {"main": DEFAULT_AMOUNT}
	if not result.has("ice") or not (result.ice is Dictionary):
		result.ice = {}
	if not result.has("charge") or not (result.charge is Dictionary):
		result.charge = {}
	if not result.has("lift_ready"):
		result.lift_ready = false
	var total := _reservoir_total(result.reservoirs)
	var named := _named_levels_from(result.levels, result.gate, total)
	for key in NAMED_LEVEL_KEYS:
		result.levels[key] = named[key]
	result.lift_ready = _lift_ready(result.levels, result.gate)
	result.flow = _flow_for_gate(result.gate, named, total)
	return result


static func _set_gate(water: Dictionary, args: Dictionary, context: Dictionary = {}) -> Dictionary:
	if not args.has("mode") or not (args.mode is String):
		return _reject("bad_input")
	var mode: String = args.mode
	if not ["west", "down"].has(mode):
		return _reject("bad_input")
	var was_broken := water.has("gate") and str(water.gate) == "broken"
	var old := _normalise(water)
	if was_broken:
		old.gate = "broken"
	if old.gate == mode and not was_broken:
		return _reject("already_claimed")

	var next := old.duplicate(true)
	var before := _reservoir_total(old.reservoirs)
	next.gate = mode
	if _has_layouts(context):
		next.levels = _layout_levels(context, mode, old.levels)
	else:
		next.levels = _route_levels(mode, old.levels)
	_set_named_levels(next.levels, mode, before)
	next.lift_ready = _lift_ready_for_context(next.levels, mode, context)
	next.flow = _flow_for_gate(mode, _named_levels_from(next.levels, mode, before), before)
	next.ice = _keep_wet_overlay(old.ice, next.levels)
	next.charge = _keep_wet_overlay(old.charge, next.levels)
	var affected := _changed_cells(old.levels, next.levels)
	var command := _command_id(args, "gate-" + mode)
	var events := [
		_event(command + ":warning", "water.warning", {
			"kind": "gate_change",
			"bell": true,
			"wet_line": affected,
			"from": old.gate,
			"to": mode,
		}),
		_event(command + ":changed", "water.changed", _changed_payload(
			next, affected, before, before, 0.0, 0.0
		)),
	]
	return _success({
		"gate": mode,
		"levels": next.levels.duplicate(true),
		"reservoirs": next.reservoirs.duplicate(true),
		"lift_ready": next.lift_ready,
		"flow": next.flow.duplicate(true),
		"ledger": _ledger(before, before, 0.0, 0.0),
	}, next, events)


static func _reflow(water: Dictionary, args: Dictionary, context: Dictionary = {}) -> Dictionary:
	if not args.has("cells") or not (args.cells is Array):
		return _reject("bad_input")
	var cells: Array = args.cells
	if cells.is_empty() and not _has_layouts(context):
		return _reject("bad_input")
	var old := _normalise(water)
	var next := old.duplicate(true)
	var before := _reservoir_total(old.reservoirs)
	var affected: Array = []
	var closed: Array = []
	var explicit_out := _non_negative_number(args.get("out", 0.0))
	var explicit_in := _non_negative_number(args.get("in", 0.0))

	# With a real world available, an empty reflow is the save's initial water
	# build.  Only '~' cells are sources; terrain edits are considered below.
	# A no-world test keeps the small event-fixture behavior used by A3 alone.
	var route := _route_depths(old.gate)
	if _has_layouts(context):
		next.levels = _layout_levels(context, old.gate, old.levels)
		_set_named_levels(next.levels, old.gate, before)
		route = next.levels.duplicate(true)
		if cells.is_empty():
			for key in next.levels.keys():
				affected.append(str(key))
			affected.sort()
	for entry in cells:
		var key := _cell_key(entry)
		if key.is_empty():
			return _reject("bad_input")
		if not affected.has(key):
			affected.append(key)
		if _has_layouts(context) and not _can_receive_water(context, entry, next.levels, old.gate):
			# The terrain event is still acknowledged, but a dry high breach or
			# the closed ship cabin cannot create a water source.
			continue
		var depth := _depth_for_entry(entry, route, old.gate)
		if _entry_is_closed(entry):
			closed.append(key)
			next.levels.erase(key)
			next.ice.erase(key)
			next.charge.erase(key)
		else:
			next.levels[key] = depth

	# Keep every named wet cell from the current route.  A breach can add a
	# cell, while it cannot mint water.  Explicit in/out values are the only
	# source of an amount change and are clamped to the existing reservoir.
	for key in route.keys():
		if not next.levels.has(key) and old.levels.has(key) and not closed.has(key):
			next.levels[key] = old.levels[key]
	var after := maxf(0.0, before + explicit_in - minf(explicit_out, before + explicit_in))
	_set_reservoir_total(next.reservoirs, after)
	_ensure_named_levels(next.levels, old.gate, after)
	next.ice = _keep_wet_overlay(next.ice, next.levels)
	next.charge = _keep_wet_overlay(next.charge, next.levels)
	next.lift_ready = _lift_ready_for_context(next.levels, old.gate, context)
	next.flow = _flow_for_gate(old.gate, _named_levels_from(next.levels, old.gate, after), after)
	var command := _command_id(args, "reflow")
	var events := [
		_event(command + ":warning", "water.warning", {
			"kind": "breach",
			"bell": true,
			"wet_line": affected,
		}),
		_event(command + ":changed", "water.changed", _changed_payload(
			next, affected, before, after, explicit_in, minf(explicit_out, before + explicit_in)
		)),
	]
	return _success({
		"cells": affected,
		"levels": next.levels.duplicate(true),
		"reservoirs": next.reservoirs.duplicate(true),
		"lift_ready": next.lift_ready,
		"flow": next.flow.duplicate(true),
		"ledger": _ledger(before, after, explicit_in, minf(explicit_out, before + explicit_in)),
	}, next, events)


static func _freeze(water: Dictionary, args: Dictionary) -> Dictionary:
	if not args.has("cells") or not (args.cells is Array) or args.cells.is_empty():
		return _reject("bad_input")
	if not args.has("ticks") or not (args.ticks is int) or args.ticks <= 0:
		return _reject("bad_input")
	var old := _normalise(water)
	var next := old.duplicate(true)
	var affected: Array = []
	for entry in args.cells:
		var key := _cell_key(entry)
		if key.is_empty():
			return _reject("bad_input")
		var depth := _depth_value(old.levels.get(key, 0.0))
		if depth <= 0.0:
			return _reject("unmet")
		if not affected.has(key):
			affected.append(key)
		next.ice[key] = maxi(int(next.ice.get(key, 0)), args.ticks)
		next.charge.erase(key)
	var command := _command_id(args, "freeze")
	var events := [
		_event(command + ":changed", "water.changed", _changed_payload(
			next, affected, _reservoir_total(next.reservoirs),
			_reservoir_total(next.reservoirs), 0.0, 0.0
		)),
	]
	return _success({
		"cells": affected,
		"ice": next.ice.duplicate(true),
		"flow": next.flow.duplicate(true),
	}, next, events)


static func _shock(water: Dictionary, args: Dictionary) -> Dictionary:
	if not args.has("cell") or not args.has("entities") or not (args.entities is Array):
		return _reject("bad_input")
	var old := _normalise(water)
	var source := _cell_key(args.cell)
	if source.is_empty() or _depth_value(old.levels.get(source, 0.0)) <= 0.0:
		return _reject("unmet")
	var component := _conductive_component(old.levels, old.ice, source)
	if component.is_empty():
		return _reject("unmet")
	var next := old.duplicate(true)
	for key in component:
		next.charge[key] = true
	var ids: Array = []
	for entity in args.entities:
		if not (entity is Dictionary) or not entity.has("id") or not entity.has("cell"):
			return _reject("bad_input")
		var id := str(entity.id)
		var entity_cell := _cell_key(entity.cell)
		if component.has(entity_cell) and not ids.has(id):
			ids.append(id)
	var command := _command_id(args, "shock")
	var events: Array = []
	if not ids.is_empty():
		events.append(_event(command + ":hit", "hazard.hit", {
			"entity_ids": ids,
			"kind": "shock",
		}))
	return _success({
		"cell": source,
		"cells": component,
		"entity_ids": ids,
		"charged": next.charge.duplicate(true),
		"flow": next.flow.duplicate(true),
	}, next, events)


static func _step(water: Dictionary, args: Dictionary) -> Dictionary:
	if not args.has("ticks") or not (args.ticks is int) or args.ticks < 0:
		return _reject("bad_input")
	var old := _normalise(water)
	var next := old.duplicate(true)
	var ticks: int = args.ticks
	var warning_cells: Array = []
	var melted: Array = []
	for key in old.ice.keys():
		var remaining := int(old.ice[key])
		if remaining <= 0:
			melted.append(key)
			continue
		if ticks >= remaining:
			melted.append(key)
		else:
			next.ice[key] = remaining - ticks
			if remaining - ticks == 1:
				warning_cells.append(key)
	for key in melted:
		next.ice.erase(key)
	next.charge = _keep_wet_overlay(next.charge, next.levels)
	var command := _command_id(args, "step")
	var events: Array = []
	if not warning_cells.is_empty() or not melted.is_empty():
		var notice := warning_cells.duplicate()
		for key in melted:
			if not notice.has(key):
				notice.append(key)
		events.append(_event(command + ":ice-warning", "water.warning", {
			"kind": "ice_melt",
			"cells": notice,
			"ticks": ticks,
		}))
	if not melted.is_empty():
		events.append(_event(command + ":changed", "water.changed", _changed_payload(
			next, melted, _reservoir_total(next.reservoirs),
			_reservoir_total(next.reservoirs), 0.0, 0.0
		)))
	return _success({
		"ticks": ticks,
		"ice": next.ice.duplicate(true),
		"melted": melted,
		"warning": warning_cells,
		"flow": next.flow.duplicate(true),
	}, next, events)


static func _sample(water: Dictionary, args: Dictionary) -> Dictionary:
	if not args.has("cell"):
		return _reject("bad_input")
	var current := water
	var key := _cell_key(args.cell)
	if key.is_empty():
		return _reject("bad_input")
	var levels: Dictionary = current.get("levels", {})
	var ice: Dictionary = current.get("ice", {})
	var charge: Dictionary = current.get("charge", {})
	var depth := _depth_value(levels.get(key, 0.0))
	var frozen := _is_frozen(ice.get(key, 0))
	var charged := bool(charge.get(key, false)) and depth > 0.0 and not frozen
	return _success({
		"wet": depth > 0.0,
		"frozen": frozen,
		"charged": charged,
		"depth": depth,
	}, {}, [])


static func _route_levels(mode: String, previous: Dictionary) -> Dictionary:
	var route := _route_depths(mode)
	# Preserve cells opened by a real breach.  The gate changes the named
	# route; it does not erase terrain edits owned by A2.
	for key in previous.keys():
		if not route.has(key) and _depth_value(previous[key]) > 0.0 and _is_explicit_cell_key(key):
			route[key] = _depth_value(previous[key])
	return route


static func _route_depths(mode: String) -> Dictionary:
	return (DOWN_DEPTHS if mode == "down" else WEST_DEPTHS).duplicate(true)


static func _named_defaults(mode: String) -> Dictionary:
	return (DOWN_NAMED_LEVELS if mode == "down" else WEST_NAMED_LEVELS).duplicate(true)


static func _named_levels_from(levels: Dictionary, mode: String, total: float) -> Dictionary:
	var named := _named_defaults(mode)
	var has_numeric := false
	var has_positive := false
	for key in NAMED_LEVEL_KEYS:
		if levels.has(key) and (levels[key] is int or levels[key] is float):
			has_numeric = true
			named[key] = maxf(0.0, float(levels[key]))
			has_positive = has_positive or named[key] > 0.0
	if total > 0.0 and has_numeric and not has_positive:
		named = _named_defaults(mode)
	if total <= 0.0:
		for key in NAMED_LEVEL_KEYS:
			named[key] = 0.0
	return named


static func _set_named_levels(levels: Dictionary, mode: String, total: float) -> void:
	var named := _named_defaults(mode)
	if total <= 0.0:
		for key in NAMED_LEVEL_KEYS:
			named[key] = 0.0
	for key in NAMED_LEVEL_KEYS:
		levels[key] = named[key]


static func _ensure_named_levels(levels: Dictionary, mode: String, total: float) -> void:
	var named := _named_levels_from(levels, mode, total)
	for key in NAMED_LEVEL_KEYS:
		levels[key] = named[key]


static func _flow_for_gate(mode: String, named: Dictionary, total: float) -> Dictionary:
	var route: Array = DOWN_FLOW_ROUTE.duplicate() if mode == "down" else WEST_FLOW_ROUTE.duplicate()
	var pressure := 0.0 if total <= 0.0 else maxf(0.0, float(named.get("E6", 0.0)))
	var wheel := false
	var tracks := false
	if total > 0.0 and mode == "west":
		wheel = float(named.get("E4", 0.0)) > 0.0 and float(named.get("D4", 0.0)) > 0.0
	elif total > 0.0 and mode == "down":
		tracks = route.all(func(site): return float(named.get(site, 0.0)) > 0.0)
	return {
		"route": route,
		"pressure": pressure,
		"wheel": wheel,
		"tracks": tracks,
	}


static func _has_layouts(context: Dictionary) -> bool:
	if not context.has("world") or not (context.world is Dictionary):
		return false
	var records := _layout_records(context.world)
	return not records.is_empty()


static func _layout_records(world: Dictionary) -> Array:
	var records: Array = []
	var layouts = world.get("layouts", {})
	if layouts is Array:
		for item in layouts:
			if item is Dictionary:
				records.append(item)
	elif layouts is Dictionary:
		for layout_id in layouts.keys():
			var item = layouts[layout_id]
			if item is Dictionary:
				var copy: Dictionary = item.duplicate(true)
				if not copy.has("id"):
					copy.id = str(layout_id)
				records.append(copy)
	return records


static func _layout_is_available(context: Dictionary, layout: Dictionary) -> bool:
	var layout_id := str(layout.get("id", ""))
	if layout.has("loaded") and not bool(layout.loaded):
		return false
	if not context.has("world") or not (context.world is Dictionary):
		return false
	var world: Dictionary = context.world
	var loaded = world.get("loaded_layouts", null)
	if loaded is Array and not loaded.has(layout_id):
		return false
	var unloaded = world.get("unloaded_layouts", null)
	if unloaded is Array and unloaded.has(layout_id):
		return false
	var band = layout.get("band", null)
	# A3 owns the fourth-band ferry layer.  Other definitions may be present
	# in world.layouts while their downstream grids are not loaded.
	if band != null and int(band) != 4:
		return false
	return true


static func _layout_rows(layout: Dictionary) -> Array:
	var raw = layout.get("rows", layout.get("grid", layout.get("tiles", [])))
	var rows: Array = []
	if raw is String:
		for row in raw.replace("\r", "").split("\n"):
			if not str(row).is_empty():
				rows.append(str(row))
	elif raw is Array or raw is PackedStringArray:
		for row in raw:
			if row is Array:
				var chars := PackedStringArray()
				for cell in row:
					chars.append(str(cell))
				rows.append("".join(chars))
			else:
				rows.append(str(row))
	return rows


static func _terrain_edits(context: Dictionary) -> Dictionary:
	if not context.has("terrain") or not (context.terrain is Dictionary):
		return {}
	var edits = context.terrain.get("edits", {})
	return edits if edits is Dictionary else {}


static func _terrain_material(context: Dictionary, key: String, base: String) -> String:
	var edits := _terrain_edits(context)
	if not edits.has(key):
		return base
	var edit = edits[key]
	if edit is String:
		return edit
	if edit is Dictionary:
		for field in ["material", "symbol", "tile", "value", "to", "kind"]:
			if edit.has(field):
				return str(edit[field])
	return base


static func _has_terrain_edit(context: Dictionary, key: String) -> bool:
	return _terrain_edits(context).has(key)


static func _layout_cell(context: Dictionary, key: String) -> Dictionary:
	var parsed := _parse_grid_key(key)
	if parsed.is_empty():
		return {}
	for layout in _layout_records(context.world):
		if str(layout.get("id", "")) != str(parsed.layout):
			continue
		if not _layout_is_available(context, layout):
			return {}
		var rows := _layout_rows(layout)
		var y: int = int(parsed.y)
		var x: int = int(parsed.x)
		if y < 0 or y >= rows.size():
			return {}
		var row: String = rows[y]
		if x < 0 or x >= row.length():
			return {}
		var base := row.substr(x, 1)
		var anchor := _layout_anchor(layout, rows)
		return {
			"layout": str(parsed.layout),
			"x": x,
			"y": y,
			"base": base,
			"material": _terrain_material(context, key, base),
			"anchor": anchor,
		}
	return {}


static func _layout_anchor(layout: Dictionary, rows: Array) -> Dictionary:
	for y in range(rows.size()):
		var row: String = rows[y]
		var x := row.find("G")
		if x >= 0:
			return {"x": x, "y": y}
	var configured = layout.get("gate_cell", layout.get("gate", {}))
	if configured is Dictionary and configured.has("x") and configured.has("y"):
		return {"x": int(configured.x), "y": int(configured.y)}
	return {"x": 0, "y": 0}


static func _layout_depth(cell: Dictionary, mode: String) -> float:
	var x: float = float(cell.x)
	var y: float = float(cell.y)
	var anchor: Dictionary = cell.anchor
	var dx: float = x - float(anchor.x)
	var dy: float = y - float(anchor.y)
	if mode == "west":
		return clampf(0.7 - dx * 0.02 - dy * 0.005, 0.2, 1.6)
	return clampf(0.7 + maxf(0.0, dy) * 0.08 + maxf(0.0, dx) * 0.01, 0.2, 1.6)


static func _layout_levels(context: Dictionary, mode: String, previous: Dictionary = {}) -> Dictionary:
	var levels: Dictionary = {}
	for layout in _layout_records(context.world):
		var layout_id := str(layout.get("id", ""))
		var rows := _layout_rows(layout)
		for y in range(rows.size()):
			var row: String = rows[y]
			for x in range(row.length()):
				var key := "%s:%d:%d" % [layout_id, x, y]
				var cell := _layout_cell(context, key)
				if cell.is_empty():
					continue
				if cell.material == "~":
					levels[key] = _layout_depth(cell, mode)
	# A previously recorded terrain edit can open a lower outlet.  It receives
	# a shallow continuation of the adjacent water; a dry edit stays dry.
	var candidates: Array = []
	for raw_key in _terrain_edits(context).keys():
		candidates.append(str(raw_key))
	candidates.sort()
	# Fill the whole connected breach component.  A single pass would make the
	# result depend on the insertion order of terrain.edits for a wall opened
	# from both sides.
	var changed := true
	while changed:
		changed = false
		for key in candidates:
			if levels.has(key):
				continue
			var cell := _layout_cell(context, key)
			if cell.is_empty() or cell.material == "~":
				continue
			if _can_receive_water(context, {"layout": cell.layout, "x": cell.x, "y": cell.y}, levels, mode):
				levels[key] = _layout_depth(cell, mode) * 0.5
				changed = true
	return levels


static func _can_receive_water(
	context: Dictionary,
	entry,
	current_levels: Dictionary,
	mode: String = "down"
) -> bool:
	var key := _cell_key(entry)
	var cell := _layout_cell(context, key)
	if cell.is_empty():
		return false
	if cell.base == "~":
		return true
	# A breach must be passable in the current terrain and below the gate.
	if cell.material in ["#", "+"]:
		return false
	if int(cell.y) <= int(cell.anchor.y):
		return false
	# The public ferry4 map marks the two lower layer exits with 'v'.  They
	# are explicit water outlets even when the wall/river cells are separated
	# by the map's vertical-exit marker.
	if cell.material == "v":
		return mode == "down"
	for wet_key in current_levels.keys():
		if _grid_adjacent(key, str(wet_key)) and _depth_value(current_levels[wet_key]) > 0.0:
			return true
	return false


static func _lift_ready_for_context(levels: Dictionary, mode: String, context: Dictionary) -> bool:
	# E6 is the A-batch pressure authority.  Local deep cells can be scenery,
	# an unloaded continuation, or a duplicated water overlay, so they never
	# independently enable the later lift.
	return _lift_ready(levels, mode)


static func _is_explicit_cell_key(key: String) -> bool:
	return key.find(":") >= 0


static func _lift_ready(levels: Dictionary, mode: String) -> bool:
	if mode != "down":
		return false
	return _depth_value(levels.get("E6", 0.0)) >= LIFT_PRESSURE


static func _changed_cells(before: Dictionary, after: Dictionary) -> Array:
	var keys: Array = []
	for key in before.keys():
		if not keys.has(key):
			keys.append(key)
	for key in after.keys():
		if not keys.has(key):
			keys.append(key)
	keys.sort()
	var result: Array = []
	for key in keys:
		if _depth_value(before.get(key, 0.0)) != _depth_value(after.get(key, 0.0)):
			result.append(key)
	return result


static func _conductive_component(levels: Dictionary, ice: Dictionary, source: String) -> Array:
	var seen: Array = []
	var pending: Array = [source]
	while not pending.is_empty():
		var key: String = pending.pop_front()
		if seen.has(key) or _depth_value(levels.get(key, 0.0)) <= 0.0 or _is_frozen(ice.get(key, 0)):
			continue
		seen.append(key)
		for neighbour in _neighbours(key, levels):
			if not seen.has(neighbour):
				pending.append(neighbour)
	return seen


static func _neighbours(key: String, levels: Dictionary) -> Array:
	var result: Array = []
	if SITE_LINKS.has(key):
		result.append_array(SITE_LINKS[key])
	for candidate in levels.keys():
		if candidate == key or result.has(candidate):
			continue
		if _grid_adjacent(key, candidate):
			result.append(candidate)
	return result


static func _grid_adjacent(left: String, right: String) -> bool:
	var a := _parse_grid_key(left)
	var b := _parse_grid_key(right)
	if a.is_empty() or b.is_empty() or a.layout != b.layout:
		return false
	return absi(int(a.x) - int(b.x)) + absi(int(a.y) - int(b.y)) == 1


static func _parse_grid_key(key: String) -> Dictionary:
	var parts := key.split(":")
	if parts.size() != 3 or not parts[1].is_valid_int() or not parts[2].is_valid_int():
		return {}
	return {"layout": parts[0], "x": int(parts[1]), "y": int(parts[2])}


static func _cell_key(cell) -> String:
	if cell is String:
		return cell
	if cell is Dictionary:
		if cell.has("key") and cell.key is String:
			return cell.key
		if cell.has("layout") and cell.has("x") and cell.has("y"):
			return "%s:%d:%d" % [str(cell.layout), int(cell.x), int(cell.y)]
		if cell.has("cell"):
			return _cell_key(cell.cell)
	return ""


static func _depth_for_entry(entry, route: Dictionary, gate: String) -> float:
	if entry is Dictionary and entry.has("depth"):
		var given := float(entry.depth)
		return maxf(0.0, given)
	var key := _cell_key(entry)
	if route.has(key):
		return _depth_value(route[key])
	# A newly opened cell is a shallow wet line.  It can connect to the
	# current route without changing the conserved reservoir amount.
	return 0.25 if gate == "west" else 0.5


static func _entry_is_closed(entry) -> bool:
	return entry is Dictionary and entry.has("open") and not bool(entry.open)


static func _depth_value(value) -> float:
	if value is Dictionary:
		if value.has("depth"):
			return float(value.depth)
		return 0.0
	if value is bool:
		return 1.0 if value else 0.0
	if value is float or value is int:
		return float(value)
	return 0.0


static func _is_frozen(value) -> bool:
	if value is bool:
		return value
	return int(value) > 0


static func _keep_wet_overlay(overlay: Dictionary, levels: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key in overlay.keys():
		if levels.has(key) and _depth_value(levels[key]) > 0.0:
			result[key] = overlay[key]
	return result


static func _reservoir_total(reservoirs: Dictionary) -> float:
	var total := 0.0
	for key in reservoirs.keys():
		if key in ["in", "out", "total", "ledger"]:
			continue
		var value = reservoirs[key]
		if value is int or value is float:
			total += float(value)
	if total <= 0.0 and reservoirs.has("total"):
		total = maxf(0.0, float(reservoirs.total))
	if total <= 0.0 and reservoirs.is_empty():
		total = DEFAULT_AMOUNT
	return total


static func _set_reservoir_total(reservoirs: Dictionary, amount: float) -> void:
	var numeric_keys: Array = []
	for key in reservoirs.keys():
		if key not in ["in", "out", "total", "ledger"] and (reservoirs[key] is int or reservoirs[key] is float):
			numeric_keys.append(key)
	if numeric_keys.is_empty():
		reservoirs["main"] = amount
		return
	var old_total := 0.0
	for key in numeric_keys:
		old_total += float(reservoirs[key])
	if old_total <= 0.0:
		reservoirs[numeric_keys[0]] = amount
		for i in range(1, numeric_keys.size()):
			reservoirs[numeric_keys[i]] = 0.0
		return
	for key in numeric_keys:
		reservoirs[key] = float(reservoirs[key]) / old_total * amount


static func _non_negative_number(value) -> float:
	if value is int or value is float:
		return maxf(0.0, float(value))
	return 0.0


static func _ledger(before: float, after: float, inflow: float, outflow: float) -> Dictionary:
	return {
		"before": before,
		"after": after,
		"in": inflow,
		"out": outflow,
		"delta": after - before,
	}


static func _changed_payload(
	water: Dictionary,
	cells: Array,
	before: float,
	after: float,
	inflow: float,
	outflow: float
) -> Dictionary:
	return {
		"gate": water.gate,
		"cells": cells,
		"lift_ready": water.lift_ready,
		"flow": water.flow.duplicate(true),
		"levels": water.levels.duplicate(true),
		"reservoirs": water.reservoirs.duplicate(true),
		"ledger": _ledger(before, after, inflow, outflow),
	}


static func _command_id(args: Dictionary, fallback: String) -> String:
	if args.has("command_id") and not str(args.command_id).is_empty():
		return str(args.command_id)
	return "a3:" + fallback


static func _event(event_id: String, event_type: String, payload: Dictionary) -> Dictionary:
	return {
		"id": event_id,
		"type": event_type,
		"source": "A3",
		"payload": payload,
	}


static func _success(value: Dictionary, water: Dictionary, events: Array) -> Dictionary:
	return {
		"ok": true,
		"code": "ok",
		"value": value,
		"patch": {} if water.is_empty() else {"water": water},
		"events": events,
	}


static func _reject(code: String) -> Dictionary:
	return {
		"ok": false,
		"code": code,
		"value": {},
		"patch": {},
		"events": [],
	}
