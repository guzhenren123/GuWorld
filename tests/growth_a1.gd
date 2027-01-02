extends SceneTree

const WORLD_PORT = preload("res://rules/growth/world/port.gd")

var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: " + label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var built_a := WORLD_PORT.resolve("build", {}, {
		"seed": 0,
		"generator_version": 1,
		"profile": "slice",
		"extension": {},
	})
	var built_b := WORLD_PORT.resolve("build", {}, {
		"seed": 0,
		"generator_version": 1,
		"profile": "slice",
		"extension": {},
	})
	check(bool(built_a.get("ok", false)) and bool(built_b.get("ok", false)), "seed zero builds twice")
	var world_a: Dictionary = built_a.get("value", {})
	var world_b: Dictionary = built_b.get("value", {})
	check(world_a == world_b, "seed zero is deterministic")
	check(world_a.get("sites", {}).size() == 6, "slice has six landmarks")
	check(world_a.get("camps", []) == ["D3", "D4", "E3"], "slice has three camps")
	check(world_a.get("counts", {}).get("normal") == 6
			and world_a.get("counts", {}).get("shortcut") == 1
			and world_a.get("counts", {}).get("lift") == 0
			and world_a.get("counts", {}).get("camp_travel") == 6,
		"edge kinds and camp travel are counted separately")

	var world_seventeen: Dictionary = WORLD_PORT.resolve("build", {}, {
		"seed": 17,
		"generator_version": 1,
		"profile": "slice",
		"extension": {},
	}).get("value", {})
	check(world_seventeen != world_a, "seed seventeen changes local data")
	check(world_seventeen.get("layouts", {}).get("ferry4", {}).get("variation", {}).get("seed") == 17,
		"seed variation is local to ferry4")
	check(world_seventeen.get("sites", {}).get("D4", {}).get("pos")
			== world_a.get("sites", {}).get("D4", {}).get("pos")
			and world_seventeen.get("sites", {}).get("E4", {}).get("pos")
			== world_a.get("sites", {}).get("E4", {}).get("pos"),
		"seed variation keeps landmark positions")
	check(world_seventeen.get("links", []) == world_a.get("links", []), "seed variation keeps main links")
	check(world_seventeen.get("anchors", {}).get("well", {}).get("kind") == "well"
			and world_seventeen.get("anchors", {}).get("anchor", {}).get("kind") == "anchor",
		"well and broken anchor purposes stay fixed")

	var valid_report := WORLD_PORT.validate({"world": world_a})
	check(bool(valid_report.get("valid", false)) and valid_report.get("errors", []).is_empty(),
		"built world validates")
	_check_bad_generator(world_a)
	_check_duplicate_landmark(world_a)
	_check_missing_landing(world_a)
	_check_vertical_round_trips(world_a)
	_check_edge_failover(world_a)
	_check_four_neighbour_sample(world_a)
	_check_locate(world_a)
	_check_state_world_priority(world_a)
	_check_resolve_envelope(world_a)

	print("A1_WORLD checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _check_bad_generator(world: Dictionary) -> void:
	var bad := world.duplicate(true)
	bad["generator_version"] = 99
	var report := WORLD_PORT.validate({"world": bad})
	check(not bool(report.get("valid", true)) and report.get("errors", []).has("bad_generator_version"),
		"bad generator version is rejected")
	var resolved := WORLD_PORT.resolve("validate", {}, {"world": bad})
	check(not bool(resolved.get("ok", true)) and resolved.get("code") == "bad_input",
		"resolve rejects bad generator version")


func _check_duplicate_landmark(world: Dictionary) -> void:
	var duplicate := world.duplicate(true)
	duplicate["sites"]["D3_copy"] = duplicate["sites"]["D3"].duplicate(true)
	var report := WORLD_PORT.validate({"world": duplicate})
	check(not bool(report.get("valid", true)) and report.get("errors", []).any(
		func(error): return str(error).begins_with("duplicate_landmark")),
		"duplicate landmark is rejected")


func _check_missing_landing(world: Dictionary) -> void:
	var broken := world.duplicate(true)
	broken["layouts"]["ferry4"]["exits"][0]["from"]["x"] = 0
	var report := WORLD_PORT.validate({"world": broken})
	check(not bool(report.get("valid", true)) and report.get("errors", []).has("exit_without_landing:well_up"),
		"exit without a standable landing is rejected")


func _check_vertical_round_trips(world: Dictionary) -> void:
	var layouts: Dictionary = world.get("layouts", {})
	var sites: Dictionary = world.get("sites", {})
	var checked := 0
	for layout_id in layouts.keys():
		for exit_data in layouts[layout_id].get("exits", []):
			var link_id := str(exit_data.get("link_id", ""))
			var link = _link_by_id(world.get("links", []), link_id)
			if str(link.get("kind", "")) != "vertical":
				continue
			checked += 1
			var from_site: Dictionary = sites.get(str(exit_data.get("from_site", "")), {})
			var to_site: Dictionary = sites.get(str(exit_data.get("to_site", "")), {})
			var from_layout: Dictionary = layouts.get(str(exit_data.get("from", {}).get("layout", "")), {})
			var to_layout: Dictionary = layouts.get(str(exit_data.get("to", {}).get("layout", "")), {})
			check(int(from_site.get("band", -1)) == int(from_layout.get("band", -2))
					and int(to_site.get("band", -1)) == int(to_layout.get("band", -2))
					and int(from_layout.get("band", -1)) != int(to_layout.get("band", -1)),
				"vertical exit %s lands on the correct layer" % str(exit_data.get("id", "")))
			check(str(exit_data.get("dest", "")) == str(exit_data.get("to_site", "")),
				"vertical exit %s has a matching destination" % str(exit_data.get("id", "")))
	check(checked == 8, "all vertical exit endpoints are checked in both directions")


func _check_edge_failover(world: Dictionary) -> void:
	var sites: Dictionary = world.get("sites", {})
	var normal_links: Array = []
	for link in world.get("links", []):
		if str(link.get("kind", "")) in ["road", "vertical", "rift", "trail"]:
			normal_links.append(link)
	for removed in normal_links:
		var seen := {}
		var pending: Array = [str(sites.keys()[0])]
		while not pending.is_empty():
			var current := str(pending.pop_back())
			if seen.has(current):
				continue
			seen[current] = true
			for link in normal_links:
				if link == removed:
					continue
				if str(link.get("a", "")) == current and not seen.has(str(link.get("b", ""))):
					pending.append(str(link.get("b", "")))
				elif str(link.get("b", "")) == current and not seen.has(str(link.get("a", ""))):
					pending.append(str(link.get("a", "")))
		check(seen.size() == sites.size(), "removing %s keeps all six landmarks connected" % str(removed.get("id", "")))


func _check_four_neighbour_sample(world: Dictionary) -> void:
	var ferry: Dictionary = world.get("layouts", {}).get("ferry4", {})
	var rows: Array = ferry.get("rows", [])
	check(_four_neighbour_reachable(rows, Vector2i(5, 3), Vector2i(22, 13)),
		"four-neighbour route reaches the left lower exit")
	check(_four_neighbour_reachable(rows, Vector2i(37, 13), Vector2i(54, 3)),
		"four-neighbour route reaches the right anchor")
	check(not _four_neighbour_reachable(rows, Vector2i(5, 3), Vector2i(54, 3)),
		"public sample keeps the two ferry sides initially separated")
	for layout_id in ["surface3", "river5"]:
		var layout: Dictionary = world.get("layouts", {}).get(layout_id, {})
		check(_four_neighbour_reachable(layout.get("rows", []),
			Vector2i(5, 3), Vector2i(55, 4) if layout_id == "surface3" else Vector2i(55, 3)),
			"%s has a four-neighbour walkable ground" % layout_id)


func _check_locate(world: Dictionary) -> void:
	var d4_pos: Dictionary = world.get("sites", {}).get("D4", {}).get("pos", {})
	var located := WORLD_PORT.locate({"world": world, "pos": d4_pos})
	check(bool(located.get("found", false)) and located.get("layout") == "ferry4"
			and located.get("cell") == {"layout": "ferry4", "x": 5, "y": 3} and located.get("site") == "D4",
		"locate converts world coordinates to the D4 cell")
	check(located.get("center", {}) == d4_pos, "locate returns the cell center")


func _check_state_world_priority(world: Dictionary) -> void:
	var shifted := world.duplicate(true)
	shifted["layouts"]["ferry4"]["origin"][0] = 32.0
	var located := WORLD_PORT.resolve("locate", {"world": shifted}, {
		"pos": {"band": 4, "x": 384.0, "y": 224.0},
	})
	check(bool(located.get("ok", false))
			and located.get("value", {}).get("cell", {}).get("layout") == "ferry4"
			and located.get("value", {}).get("center", {}).get("x") == 384.0,
		"locate prioritizes state.world over the default args world")


func _check_resolve_envelope(world: Dictionary) -> void:
	var result := WORLD_PORT.resolve("locate", {"world": world}, {"pos": world["sites"]["E3"]["pos"]})
	check(bool(result.get("ok", false)) and result.get("code") == "ok"
			and result.get("patch", {}).is_empty() and result.get("events", []).is_empty(),
		"resolve uses the common read-only envelope")
	var unknown := WORLD_PORT.resolve("unknown", {}, {})
	check(not bool(unknown.get("ok", true)) and unknown.get("code") == "unsupported",
		"unknown operation is rejected")


func _link_by_id(links: Array, wanted: String) -> Dictionary:
	for link in links:
		if str(link.get("id", "")) == wanted:
			return link
	return {}


func _four_neighbour_reachable(rows: Array, start: Vector2i, goal: Vector2i) -> bool:
	if rows.is_empty():
		return false
	var pending: Array = [start]
	var seen := {}
	while not pending.is_empty():
		var current: Vector2i = pending.pop_back()
		var key := "%d:%d" % [current.x, current.y]
		if seen.has(key):
			continue
		if current.y < 0 or current.y >= rows.size() or current.x < 0 \
				or current.x >= str(rows[current.y]).length():
			continue
		var terrain := str(rows[current.y]).substr(current.x, 1)
		if terrain == "#" or terrain == "+":
			continue
		seen[key] = true
		if current == goal:
			return true
		for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			pending.append(current + offset)
	return false
