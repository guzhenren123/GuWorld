extends RefCounted

# Hand-transcribed from 江底有天 v0.2 §§02–06 and contract v1 §3.
# No dependency on a generated world, production ports, or the planning folder.
const SEEDS := [0, 17, 1, 2, 31, 42, 255, 256, 1024, 8117, 65535, 2147483647]
const SITES := {
	"D3": "青茅山", "D4": "石林秘洞", "D5": "落江眼",
	"E5": "盲鱼深潭", "E4": "江底旧渡", "E3": "黄龙江",
}
const CAMPS := ["D3", "D4", "E3"]
const RING := [
	["D3", "D4", "vertical"], ["D4", "D5", "vertical"], ["D5", "E5", "road"],
	["E5", "E4", "vertical"], ["E4", "E3", "vertical"], ["E3", "D3", "road"],
]
const SHORTCUT := ["D4", "E4", "shortcut"]
const DIRECT := ["D3", "D4", "E4", "E3", "D3"]
const DEEP := ["D3", "D4", "D5", "E5", "E4", "E3", "D3"]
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
const W := Vector2i(5, 3)
const R := Vector2i(14, 3)
const M := Vector2i(15, 8)
const A := Vector2i(54, 3)
const G := Vector2i(44, 8)
const S := Vector2i(57, 12)
const LEFT_V := Vector2i(22, 13)
const RIGHT_V := Vector2i(37, 13)
const MARKERS := {
	W: "W", R: "R", M: "M", A: "A", Vector2i(55, 4): "F", G: "G", S: "S",
	LEFT_V: "v", RIGHT_V: "v",
}
# These are *turns*, never teleport destinations. Walk every cell in between.
# Only the fourth band of seed 0 is fixed. Use real exits to travel between bands.
const HIGH := [
	W, Vector2i(5, 4), Vector2i(14, 4), R, Vector2i(14, 4), Vector2i(26, 4),
	Vector2i(26, 3), Vector2i(34, 3), Vector2i(39, 3), Vector2i(39, 7),
	Vector2i(44, 7), G, Vector2i(54, 8), A,
]
const LOW := [
	W, Vector2i(5, 4), Vector2i(24, 4), Vector2i(24, 9), Vector2i(26, 9),
	Vector2i(26, 10), Vector2i(34, 10), Vector2i(44, 10), G, Vector2i(54, 8), A,
]
const DOWN := [W, Vector2i(5, 4), Vector2i(18, 4), Vector2i(18, 10), Vector2i(22, 10), LEFT_V]
const UP := [
	RIGHT_V, Vector2i(43, 13), Vector2i(43, 11), Vector2i(44, 11), G, Vector2i(54, 8), A,
]
const CABIN := [G, Vector2i(48, 8), Vector2i(48, 11), Vector2i(50, 11), Vector2i(57, 11), S]
const WALLS := [Rect2i(27, 3, 7, 2), Rect2i(27, 9, 7, 2), Rect2i(51, 11, 5, 1)]
const BAD_CELLS := [
	{"layout": "ferry4", "x": -1, "y": 3}, {"layout": "ferry4", "x": 61, "y": 3},
	{"layout": "ferry4", "x": 27, "y": 15}, {"layout": "missing", "x": 27, "y": 3},
]

# A controlled, single-cell-wide wet strip after the lower breach. y=9 is
# still solid at x=30. Do not assume the live river always has this shape.
const SOURCE := Vector2i(24, 10)
const ICE := Vector2i(30, 10)
const TARGETS := {
	"hero": Vector2i(25, 10), "monkey-w": Vector2i(26, 10),
	"monkey-e": Vector2i(36, 10), "dry": Vector2i(25, 9),
}
const CONNECTED := ["hero", "monkey-w", "monkey-e"]
const ISOLATED := ["hero", "monkey-w"]
const SIZES := [Vector2i(1280, 800), Vector2i(960, 600)]

# Q's observations, not fields to write to RunState. T0 has a unique consumable
# and one rewind (zero for the defeat control). At T1 the consumable is spent
# and one ore has been looted. Use the actual quoted price for the cost check.
const BRANCH_FIELDS := ["consumable", "ore", "breach", "gate", "boss", "bonus", "rewinds", "charges"]
const BRANCHES := {
	"resume":  [0, 1, true, "down", "fighting", "pending", 1, 0],
	"retreat": [0, 1, true, "down", "home", "lost", 1, 0],
	"defeat":  [0, 1, true, "down", "home", "lost", 0, 0],
	"rewind":  [1, 0, false, "west", "checkpoint", "pending", 0, 1],
}


static func cell(p: Vector2i) -> Dictionary:
	return {"layout": "ferry4", "x": p.x, "y": p.y}


static func strip(first: int, last: int, y: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x in range(first, last + 1):
		cells.append(Vector2i(x, y))
	return cells


static func shock_input() -> Dictionary:
	var entities := []
	for id in TARGETS:
		entities.append({"id": id, "cell": cell(TARGETS[id])})
	# Same enemy in two adjacent chunk lists during handover.
	entities.append({"id": "monkey-e", "cell": cell(TARGETS["monkey-e"])})
	return {"cell": cell(SOURCE), "entities": entities}


static func arrivals(sites: Array) -> Array:
	var events := []
	for i in range(1, sites.size()):
		var cut: bool = sites[i - 1] == "D4" and sites[i] == "E4"
		events.append({
			"id": "demo-a:cross:%d:0" % i, "type": "nav.arrived", "source": "A8",
			"payload": {"from": sites[i - 1], "to": sites[i], "via": "dig" if cut else "walk"},
		})
	return events


static func replay_wins() -> Array:
	var won := {
		"id": "demo-a:monkey:1:won", "type": "encounter.finished", "source": "A4",
		"payload": {
			"encounter_id": "demo-a:monkey:1", "outcome": "won", "site": "D4",
			"region_id": "stone_forest", "used_paths": ["moon"], "hit_move_ids": [],
		},
	}
	var after_reload := won.duplicate(true)
	after_reload.id = "demo-a:monkey:1:retry"
	return [won, won.duplicate(true), after_reload]


# Only pass fully formed character and account snapshots from the test root.
# The index is observed through list; it is not part of changes.
static func commit_input(revision: int, character: Dictionary, account: Dictionary) -> Dictionary:
	return {
		"character_id": "demo-a", "tx_id": "q-g1-a-1", "expected_revision": revision,
		"changes": {"character": character.duplicate(true), "account": account.duplicate(true)},
	}


static func fault_points(write_sequence: Array) -> Array:
	var points := []
	for i in write_sequence.size():
		# The same file can be written twice, e.g. intent and acknowledgement.
		for phase in ["fail_before", "stop_after"]:
			points.append({"ordinal": i + 1, "step": write_sequence[i], "phase": phase})
	return points


static func key_pair(code: Key) -> Array[InputEventKey]:
	var events: Array[InputEventKey] = []
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		events.append(event)
	return events


static func mouse_pair(point: Vector2, button: MouseButton) -> Array[InputEventMouseButton]:
	var events: Array[InputEventMouseButton] = []
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = down
		event.position = point
		events.append(event)
	return events


# Actual coordinates of controls must come from the rendered candidate.
# Feed press and release as one gesture, including the project's mouse emulation.
static func touch_pair(point: Vector2, finger := 0) -> Array[InputEventScreenTouch]:
	var events: Array[InputEventScreenTouch] = []
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = finger
		event.pressed = down
		event.position = point
		events.append(event)
	return events
