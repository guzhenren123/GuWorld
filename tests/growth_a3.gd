extends SceneTree

const Water := preload("res://rules/growth/water/port.gd")
const NAMED_SITES := ["D4", "E4", "E5", "D5", "D6", "E6"]
const PUBLIC_ROWS := [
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


func _initialize() -> void:
	_gate_and_amount()
	_simulated_breaches()
	_ice_and_conduction()
	_world_layout_initialization()
	_route_pressure_accounting()
	_flow_and_compatibility()
	_input_and_restore()
	print("GROWTH_A3 checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func _gate_and_amount() -> void:
	var state := {"water": Water.initial_state()}
	var initial: Dictionary = state.water.duplicate(true)
	for i in range(100):
		var mode := "down" if i % 2 == 0 else "west"
		var result := Water.resolve("set_gate", state, {
			"mode": mode,
			"command_id": "a3-gate-%d" % i,
		})
		check(result.ok and result.events.size() == 2, "gate toggle %d returns warning and change" % i)
		if not result.ok:
			return
		state = result.patch
		var warning: Dictionary = result.events[0]
		var changed: Dictionary = result.events[1]
		check(warning.type == "water.warning" and warning.payload.bell, "gate warning %d" % i)
		check(changed.type == "water.changed" and changed.payload.gate == mode, "gate snapshot %d" % i)
		check(float(changed.payload.ledger.before) == float(changed.payload.ledger.after), "gate amount conserved %d" % i)
	check(float(state.water.reservoirs.main) == float(initial.reservoirs.main), "100 gate toggles conserve total water")
	check(state.water.gate == "west", "gate returns to west")
	var repeated := Water.resolve("set_gate", state, {"mode": "west", "command_id": "a3-gate-repeat"})
	check(not repeated.ok and repeated.code == "already_claimed"
		and repeated.patch.is_empty() and repeated.events.is_empty(),
		"repeating the current gate setting produces no change or warning")
	var bad := Water.resolve("set_gate", state, {"mode": "sideways"})
	check(not bad.ok and bad.code == "bad_input" and bad.events.is_empty(), "invalid gate is side-effect free")


func _simulated_breaches() -> void:
	var state := {"water": Water.initial_state()}
	var high := Water.resolve("reflow", state, {
		"cells": [{"layout": "ferry4", "x": 27, "y": 3, "depth": 0.4}],
		"command_id": "a3-breach-high",
	})
	check(high.ok and high.events.size() == 2, "high breach emits preview and change")
	if high.ok:
		check(high.events[0].payload.kind == "breach", "high breach warning identifies breach")
		check(high.value.cells.has("ferry4:27:3"), "high breach is in affected cells")
		state = high.patch
	var down := Water.resolve("set_gate", state, {"mode": "down", "command_id": "a3-down"})
	check(down.ok and down.value.lift_ready, "down gate reaches lift pressure")
	if down.ok:
		state = down.patch
		var low := Water.resolve("reflow", state, {
			"cells": [{"layout": "ferry4", "x": 37, "y": 13, "depth": 0.6}],
			"command_id": "a3-breach-low",
		})
		check(low.ok and low.value.ledger.before == low.value.ledger.after, "low breach preserves water amount")
		if low.ok:
			state = low.patch
			var sample := Water.resolve("sample", state, {
				"cell": {"layout": "ferry4", "x": 37, "y": 13},
			})
			check(sample.ok and sample.value.wet and sample.value.depth == 0.6, "low breach is sampleable as wet")
	check(state.water.reservoirs.main == 100.0, "simulated breach has no phantom source")
	var exchange := Water.resolve("reflow", state, {
		"cells": [{"layout": "ferry4", "x": 37, "y": 13}],
		"in": 8.0, "out": 3.0, "command_id": "a3-exchange",
	})
	check(exchange.ok and exchange.value.ledger == {
		"before": 100.0, "in": 8.0, "out": 3.0, "delta": 5.0, "after": 105.0,
	} and exchange.patch.water.reservoirs.main == 105.0 and exchange.events.size() == 2
		and exchange.events.back().payload.ledger == exchange.value.ledger,
		"explicit inflow and outflow agree in the ledger, event and reservoir")
	if not exchange.ok:
		return
	var drained := Water.resolve("reflow", exchange.patch, {
		"cells": [{"layout": "ferry4", "x": 37, "y": 13}],
		"out": 200.0, "command_id": "a3-drain",
	})
	check(drained.ok and drained.value.ledger.out == 105.0 and drained.value.ledger.after == 0.0
		and drained.patch.water.reservoirs.main == 0.0
		and drained.value.flow.pressure == 0.0 and not drained.value.lift_ready,
		"draining is capped at the available stock and disables lift pressure")


func _ice_and_conduction() -> void:
	var state := {"water": Water.initial_state()}
	var opened := Water.resolve("set_gate", state, {"mode": "down", "command_id": "a3-conduct"})
	check(opened.ok, "open downstream route")
	if not opened.ok:
		return
	state = opened.patch
	var entities := [
		{"id": "enemy-a", "cell": "E4"},
		{"id": "enemy-a", "cell": "E4"},
		{"id": "enemy-a", "cell": "E5"},
		{"id": "friend-a", "cell": "E4"},
		{"id": "enemy-b", "cell": "D5"},
		{"id": "dry-bank", "cell": "D4"},
	]
	var before_ice := Water.resolve("shock", state, {
		"cell": "E4", "entities": entities, "command_id": "a3-shock-before",
	})
	check(before_ice.ok and before_ice.value.entity_ids == ["enemy-a", "friend-a", "enemy-b"]
		and not before_ice.value.cells.has("D4"),
		"connected water hits both enemies and one ally once, sparing the dry bank")
	var freeze := Water.resolve("freeze", state, {
		"cells": ["E5"],
		"ticks": 3,
		"command_id": "a3-freeze",
	})
	check(freeze.ok and int(freeze.value.ice.E5) == 3, "freeze creates timed isolation belt")
	if freeze.ok:
		state = freeze.patch
		var paused := Water.resolve("step", state, {"ticks": 0, "command_id": "a3-pause"})
		check(paused.ok and paused.value.ice.E5 == 3 and paused.events.is_empty(),
			"zero simulated ticks leave the ice intact")
	var shock := Water.resolve("shock", state, {
		"cell": "E4",
		"entities": entities,
		"command_id": "a3-shock",
	})
	check(shock.ok and shock.events.size() == 1 and shock.events[0].type == "hazard.hit"
		and shock.events[0].payload.kind == "shock", "shock emits one hit event")
	if shock.ok and shock.events.size() == 1:
		check(shock.events[0].payload.entity_ids == ["enemy-a", "friend-a"], "ice blocks downstream hits and deduplicates IDs")
		state = shock.patch
		var ice_sample := Water.resolve("sample", state, {"cell": "E5"})
		check(ice_sample.ok and ice_sample.value.frozen and not ice_sample.value.charged,
			"the ice belt cannot conduct a shock")
	var tick1 := Water.resolve("step", state, {"ticks": 2, "command_id": "a3-step-1"})
	check(tick1.ok and int(tick1.value.ice.E5) == 1 and tick1.events.size() == 1, "step supplies ice melt warning")
	if tick1.ok:
		state = tick1.patch
	var tick2 := Water.resolve("step", state, {"ticks": 1, "command_id": "a3-step-2"})
	check(tick2.ok and not tick2.value.ice.has("E5") and tick2.events.size() == 2, "expired ice melts after simulated ticks")
	if tick2.ok:
		var frozen_sample := Water.resolve("sample", tick2.patch, {"cell": "E5"})
		check(frozen_sample.ok and not frozen_sample.value.frozen, "melted cell is no longer frozen")
		var after_ice := Water.resolve("shock", tick2.patch, {
			"cell": "E4", "entities": entities, "command_id": "a3-shock-after",
		})
		check(after_ice.ok and before_ice.ok and after_ice.value.entity_ids == before_ice.value.entity_ids
			and after_ice.value.charged.has("D5") and not after_ice.value.charged.has("D4"),
			"melting restores the original hit list and leaves the bank uncharged")


func _input_and_restore() -> void:
	var original := {"water": Water.initial_state()}
	var before := original.duplicate(true)
	var no_cells := Water.resolve("freeze", original, {"cells": [], "ticks": 1})
	check(not no_cells.ok and no_cells.code == "bad_input", "empty freeze is rejected")
	check(original == before, "rejected operation does not mutate input")
	var query := Water.resolve("sample", original, {"cell": "D4"})
	check(query.ok and query.value.wet and not query.value.frozen, "sample returns water overlay shape")
	var broken := {"water": Water.initial_state()}
	broken.water.gate = "broken"
	var repaired := Water.resolve("set_gate", broken, {"mode": "west", "command_id": "a3-handwheel"})
	check(repaired.ok and repaired.patch.water.gate == "west", "broken gate can be restored by a handwheel mode")
	var restored := original.duplicate(true)
	var changed := Water.resolve("set_gate", restored, {"mode": "down", "command_id": "a3-restore"})
	check(changed.ok and restored.water.gate == "west", "resolve is pure and keeps pre-state intact")
	if changed.ok:
		var again := Water.resolve("sample", changed.patch, {"cell": "E6"})
		check(again.ok and again.value.wet, "water state can be passed through a new resolve call")


func _world_layout_initialization() -> void:
	var world := _layout_state([
		"########",
		"#~.....#",
		"#~.....#",
		"#~.G...#",
		"#......#",
		"#v.....#",
		"########",
	], Water.initial_state())
	var built := Water.resolve("reflow", world, {"cells": [], "command_id": "a3-world-init"})
	# Initial reflow reports both named route levels and physical map cells.
	var grid_cells: Array = []
	if built.ok:
		for key in built.value.cells:
			if key not in NAMED_SITES:
				grid_cells.append(key)
		grid_cells.sort()
	check(built.ok and grid_cells == ["ferry4:1:1", "ferry4:1:2", "ferry4:1:3"],
		"world initialization scans actual tilde cells")
	if not built.ok:
		return
	world.water = built.patch.water
	var source := Water.resolve("sample", world, {"cell": {"layout": "ferry4", "x": 1, "y": 2}})
	check(source.ok and source.value.wet and source.value.depth > 0.0, "real tilde cell becomes wet")
	var west_depth: float = source.value.depth
	var down := Water.resolve("set_gate", world, {"mode": "down", "command_id": "a3-world-down"})
	check(down.ok and down.value.levels.has("ferry4:1:2"), "world gate change keeps actual wet cell keys")
	if not down.ok:
		return
	world.water = down.patch.water
	var shifted := Water.resolve("sample", world, {"cell": {"layout": "ferry4", "x": 1, "y": 2}})
	check(shifted.ok and shifted.value.depth != west_depth, "world gate changes actual cell depth")
	var high_state := world.duplicate(true)
	high_state.terrain.edits["ferry4:2:2"] = "."
	var high := Water.resolve("reflow", high_state, {
		"cells": [{"layout": "ferry4", "x": 2, "y": 2, "depth": 0.9}],
		"command_id": "a3-world-high",
	})
	check(high.ok and not high.value.levels.has("ferry4:2:2"), "dry high breach does not create water")
	var low_state := world.duplicate(true)
	low_state.terrain.edits["ferry4:1:4"] = "."
	var low := Water.resolve("reflow", low_state, {
		"cells": [{"layout": "ferry4", "x": 1, "y": 4, "depth": 0.6}],
		"command_id": "a3-world-low",
	})
	check(low.ok and low.value.levels.get("ferry4:1:4", 0.0) == 0.6, "low breach receives connected water")
	var cabin_state := world.duplicate(true)
	cabin_state.terrain.edits["ferry4:5:4"] = "."
	var cabin := Water.resolve("reflow", cabin_state, {
		"cells": [{"layout": "ferry4", "x": 5, "y": 4, "depth": 0.6}],
		"command_id": "a3-world-cabin",
	})
	check(cabin.ok and not cabin.value.levels.has("ferry4:5:4"), "dry cabin breach does not create water")
	var public_state := _public_layout_state(Water.initial_state())
	for x in range(27, 34):
		public_state.terrain.edits["ferry4:%d:10" % x] = "."
	var public_init := Water.resolve("reflow", public_state, {
		"cells": [],
		"command_id": "a3-public-init",
	})
	check(public_init.ok and public_init.value.cells.size() > 0, "public 61x15 layout builds water from tilde cells")
	if public_init.ok:
		check(public_init.value.flow.route == ["E4", "D4"]
			and public_init.value.flow.wheel and not public_init.value.flow.tracks,
			"west flow drives the wheel with the low breach open")
		var named_levels_ok := true
		for site in NAMED_SITES:
			named_levels_ok = named_levels_ok and public_init.value.levels.has(site) \
				and public_init.value.levels[site] is float
		check(named_levels_ok, "public initialization retains named water levels")
		public_state.water = public_init.patch.water
		var west_shock := Water.resolve("shock", public_state, {
			"cell": {"layout": "ferry4", "x": 30, "y": 10},
			"entities": [
				{"id": "west-left", "cell": {"layout": "ferry4", "x": 27, "y": 10}},
				{"id": "west-right", "cell": {"layout": "ferry4", "x": 33, "y": 10}},
			],
			"command_id": "a3-public-west-shock",
		})
		check(west_shock.ok and west_shock.value.entity_ids == ["west-left", "west-right"],
			"west initial wall opening is one conductive shallow strip")
		var reversed_state := _public_layout_state(Water.initial_state())
		for x in range(33, 26, -1):
			reversed_state.terrain.edits["ferry4:%d:10" % x] = "."
		var reversed_init := Water.resolve("reflow", reversed_state, {
			"cells": [],
			"command_id": "a3-public-reversed-edits",
		})
		var same_row10: bool = public_init.ok and reversed_init.ok
		if same_row10:
			for x in range(27, 34):
				var key := "ferry4:%d:10" % x
				same_row10 = same_row10 and reversed_init.value.levels.get(key, 0.0) == public_init.value.levels.get(key, 0.0)
		check(same_row10, "terrain edit insertion order does not change the wet strip")
		var public_down := Water.resolve("set_gate", public_state, {
			"mode": "down",
			"command_id": "a3-public-down",
		})
		check(public_down.ok and public_down.value.lift_ready
			and public_down.value.flow.route == ["E4", "E5", "D5", "D6", "E6"]
			and not public_down.value.flow.wheel and public_down.value.flow.tracks
			and public_down.value.flow.pressure == public_down.value.levels.E6,
			"down flow exposes tracks and uses E6 pressure")
		if public_down.ok:
			public_state.water = public_down.patch.water
			var down_shock := Water.resolve("shock", public_state, {
				"cell": {"layout": "ferry4", "x": 30, "y": 10},
				"entities": [
					{"id": "down-left", "cell": {"layout": "ferry4", "x": 27, "y": 10}},
					{"id": "down-right", "cell": {"layout": "ferry4", "x": 33, "y": 10}},
				],
				"command_id": "a3-public-down-shock",
			})
			check(down_shock.ok and down_shock.value.entity_ids == ["down-left", "down-right"],
				"down gate keeps the opened strip conductive")
		public_state.terrain.edits["ferry4:37:13"] = "v"
		var public_low := Water.resolve("reflow", public_state, {
			"cells": [{"layout": "ferry4", "x": 37, "y": 13, "depth": 0.6}],
			"command_id": "a3-public-low",
		})
		check(public_low.ok and public_low.value.levels.get("ferry4:37:13", 0.0) == 0.6, "public low outlet receives simulated breach water")
		if public_low.ok:
			public_state.water = public_low.patch.water
		var opened_wall: Array = []
		for x in range(27, 34):
			public_state.terrain.edits["ferry4:%d:10" % x] = "."
			opened_wall.append({"layout": "ferry4", "x": x, "y": 10, "depth": 0.4})
		var wall_flow := Water.resolve("reflow", public_state, {
			"cells": opened_wall,
			"command_id": "a3-public-row10",
		})
		var wet_wall: Array = []
		if wall_flow.ok:
			for x in range(27, 34):
				if wall_flow.value.levels.get("ferry4:%d:10" % x, 0.0) > 0.0:
					wet_wall.append(x)
		check(wall_flow.ok and wet_wall == [27, 28, 29, 30, 31, 32, 33]
			and wall_flow.value.ledger.before == wall_flow.value.ledger.after
			and wall_flow.value.reservoirs == wall_flow.patch.water.reservoirs
			and wall_flow.value.flow.route == ["E4", "E5", "D5", "D6", "E6"]
			and wall_flow.value.flow.pressure == wall_flow.value.levels.E6,
			"public row10 x27:33 follows the down outlet without minting water")
		if wall_flow.ok:
			public_state.water = wall_flow.patch.water
		var west_again := Water.resolve("set_gate", public_state, {
			"mode": "west",
			"command_id": "a3-public-west-again",
		})
		var west_again_wet: bool = west_again.ok
		var west_again_shock_ok := false
		if west_again.ok:
			for x in range(27, 34):
				west_again_wet = west_again_wet and west_again.patch.water.levels.get("ferry4:%d:10" % x, 0.0) > 0.0
			public_state.water = west_again.patch.water
			var west_again_shock := Water.resolve("shock", public_state, {
				"cell": {"layout": "ferry4", "x": 30, "y": 10},
				"entities": [
					{"id": "return-left", "cell": {"layout": "ferry4", "x": 27, "y": 10}},
					{"id": "return-right", "cell": {"layout": "ferry4", "x": 33, "y": 10}},
				],
				"command_id": "a3-public-west-return-shock",
			})
			west_again_shock_ok = west_again_shock.ok \
				and west_again_shock.value.entity_ids == ["return-left", "return-right"]
		check(west_again.ok and west_again_wet and west_again.patch.water.flow.wheel
			and west_again_shock_ok,
			"west after gate round-trip keeps the strip conductive")


func _flow_and_compatibility() -> void:
	var old := {
		"gate": "down",
		"levels": {"ferry4:22:10": 1.13},
		"reservoirs": {"main": 17.0},
		"ice": {},
		"charge": {},
		"lift_ready": false,
	}
	var before := old.duplicate(true)
	var migrated := Water.compat_water(old)
	check(not old.has("flow") and old == before and migrated.levels["ferry4:22:10"] == 1.13,
		"legacy compatibility leaves old grid depths and input unchanged")
	check(migrated.flow.route == ["E4", "E5", "D5", "D6", "E6"]
		and migrated.flow.tracks and migrated.levels.has("E6")
		and migrated.flow.pressure == migrated.levels.E6
		and migrated.lift_ready == (migrated.flow.pressure >= 1.0),
		"legacy compatibility derives pressure and lift from named E6")
	var opener_water := Water.compat_water(old)
	check(opener_water.flow == migrated.flow
		and opener_water.lift_ready == (opener_water.flow.pressure >= 1.0),
		"compatibility can migrate current water and opener.water separately")
	var dry_state := _public_layout_state({
		"gate": "west",
		"levels": {"ferry4:43:13": 1.4},
		"reservoirs": {"main": 0.0},
		"ice": {},
		"charge": {},
		"lift_ready": true,
	})
	var dry_compat := Water.compat_water(dry_state.water)
	check(dry_compat.flow.pressure == 0.0
		and dry_compat.flow.pressure == dry_compat.levels.E6
		and not dry_compat.lift_ready,
		"dry legacy compatibility rejects stale lift despite a deep grid cell")
	var dry := Water.resolve("set_gate", dry_state, {"mode": "down", "command_id": "a3-dry"})
	check(dry.ok and dry.patch.water.flow.pressure == 0.0
		and dry.patch.water.levels.get("ferry4:43:13", 0.0) >= 1.0
		and dry.patch.water.reservoirs.main == 0.0
		and not dry.patch.water.lift_ready
		and not dry.patch.water.flow.wheel and not dry.patch.water.flow.tracks,
		"dry public layout keeps low deep cells but cannot enable lift or flow")


func _route_pressure_accounting() -> void:
	var base := {
		"world": {
			"layouts": {
				"pool5": {"id": "pool5", "band": 5, "loaded": false, "rows": ["~"]},
				"ferry4": {
					"id": "ferry4",
					"band": 4,
					"rows": [
						"########",
						"#~+....#",
						"#~.....#",
						"#~.....#",
						"#~.G...#",
						"#......#",
						"#v.....#",
						"########",
					],
				},
			},
		},
		"terrain": {"revision": 1, "edits": {}},
		"water": Water.initial_state(),
	}
	var unopened := Water.resolve("reflow", base, {"cells": [], "command_id": "a3-split-open"})
	check(unopened.ok and unopened.value.flow.wheel and not unopened.value.flow.tracks
		and unopened.value.flow.pressure == unopened.value.levels.E6
		and not unopened.value.lift_ready,
		"unopened west outlet keeps wheel flow and E6 pressure")
	if not unopened.ok:
		return

	var high_state := base.duplicate(true)
	high_state.water = unopened.patch.water
	high_state.terrain.edits["ferry4:2:1"] = "."
	var high_gate := Water.resolve("set_gate", high_state, {
		"mode": "down", "command_id": "a3-split-high-gate",
	})
	var high_context := high_state.duplicate(true)
	if high_gate.ok:
		high_context.water = high_gate.patch.water
	var high := Water.resolve("reflow", high_context, {
		"cells": [{"layout": "ferry4", "x": 2, "y": 1, "depth": 0.9}],
		"command_id": "a3-split-high",
	})
	check(high_gate.ok and high.ok and not high.value.levels.has("ferry4:2:1")
		and high.value.ledger.before == high.value.ledger.after
		and high.value.flow.pressure == high.value.levels.E6
		and high.value.lift_ready == (high.value.flow.pressure >= 1.0),
		"high-only outlet stays dry while down pressure remains named")

	var low_state := base.duplicate(true)
	low_state.water = unopened.patch.water
	low_state.terrain.edits["ferry4:1:5"] = "."
	var low_gate := Water.resolve("set_gate", low_state, {
		"mode": "down", "command_id": "a3-split-low-gate",
	})
	var low_context := low_state.duplicate(true)
	if low_gate.ok:
		low_context.water = low_gate.patch.water
	var low := Water.resolve("reflow", low_context, {
		"cells": [{"layout": "ferry4", "x": 1, "y": 5, "depth": 0.6}],
		"command_id": "a3-split-low",
	})
	check(low_gate.ok and low.ok and low.value.levels.get("ferry4:1:5", 0.0) == 0.6
		and low.value.ledger.before == low.value.ledger.after
		and low.value.flow.route == ["E4", "E5", "D5", "D6", "E6"]
		and low.value.flow.pressure == low.value.levels.E6
		and low.value.lift_ready,
		"low-only outlet splits into down route without changing water stock")
	check(low.ok and not low.value.levels.has("pool5:0:0")
		and low.value.reservoirs == unopened.value.reservoirs,
		"unloaded downstream water contributes no extra grid source or reservoir")
	check(low.ok and Water.compat_water(unopened.patch.water) == unopened.patch.water
		and Water.compat_water(low.patch.water) == low.patch.water,
		"restoring west and down snapshots preserves levels, flow and lift readiness")


func _layout_state(rows: Array, water: Dictionary) -> Dictionary:
	return {
		"world": {
			"layouts": {
				"ferry4": {
					"id": "ferry4",
					"band": 4,
					"rows": rows,
				},
			},
		},
		"terrain": {"revision": 1, "edits": {}},
		"water": water.duplicate(true),
	}


func _public_layout_state(water: Dictionary) -> Dictionary:
	return _layout_state(PUBLIC_ROWS, water)
