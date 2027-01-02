extends RefCounted

# A1 owns the static definition. Probe candidate terrain with the same A2/A3
# rules as the session; no progress, water or terrain patch survives a build.
const Terrain = preload("res://rules/growth/terrain/port.gd")
const Water = preload("res://rules/growth/water/port.gd")
const Dungeon = preload("res://rules/dungeon/dungeon_state.gd")
const Finds = preload("res://rules/growth/world/finds.gd")

const SCHEMA := 1
const GENERATOR_VERSION := 1
const ROOM_GENERATOR_VERSION := 2
const D3_DEPTHS := [1, 2, 2] # L0, R0, L1 in R1's route order.
const ROOM_SIZE := 12
const ROOM_STRIDE := ROOM_SIZE + 1
const CELL_SIZE := 64.0
const ATTEMPTS := 8 # 0..7 procedural, 8 is the deterministic local fallback.
const FOOT := 28.0
const SITES := ["", "D3", "D3", "D4", "D4", "D5", "E5", "E4", "E4", "E3", "D3"]
const LANDSCAPES := {"D4": "cave", "D5": "sandbar", "E5": "inlet", "E4": "wharf", "E3": "grove", "D3": "ring"}
# Mouth, inward direction, run length, maximum lateral reach. These are
# growth limits on each bank. Only the generated floor belongs to the area.
const BANKS := {
	3: [[Vector2i(14, 22), Vector2i.LEFT, 13, 5], [Vector2i(17, 21), Vector2i.RIGHT, 12, 4],
		[Vector2i(14, 32), Vector2i.RIGHT, 15, 4]],
	4: [[Vector2i(11, 35), Vector2i.LEFT, 10, 6], [Vector2i(20, 46), Vector2i.RIGHT, 9, 7],
		[Vector2i(17, 48), Vector2i.LEFT, 16, 5]],
	5: [[Vector2i(6, 6), Vector2i.DOWN, 14, 5], [Vector2i(21, 6), Vector2i.DOWN, 12, 5],
		[Vector2i(14, 22), Vector2i.DOWN, 9, 12]],
	6: [[Vector2i(39, 6), Vector2i.DOWN, 12, 5], [Vector2i(47, 18), Vector2i.RIGHT, 12, 5],
		[Vector2i(45, 25), Vector2i.DOWN, 9, 12]],
	7: [[Vector2i(37, 16), Vector2i.DOWN, 15, 5], [Vector2i(54, 16), Vector2i.DOWN, 11, 5],
		[Vector2i(47, 34), Vector2i.RIGHT, 12, 5]],
	8: [[Vector2i(44, 39), Vector2i.LEFT, 13, 6], [Vector2i(47, 47), Vector2i.RIGHT, 12, 6],
		[Vector2i(44, 51), Vector2i.LEFT, 13, 4]],
	9: [[Vector2i(53, 6), Vector2i.DOWN, 15, 3], [Vector2i(38, 6), Vector2i.DOWN, 10, 5],
		[Vector2i(44, 23), Vector2i.DOWN, 15, 12]],
	10: [[Vector2i(15, 32), Vector2i.DOWN, 16, 14]],
}
const NORMAL_KINDS := ["road", "vertical", "rift", "trail"]
const LINK_KINDS := ["road", "vertical", "rift", "trail", "shortcut", "lift"]
const DIRECTIONS := ["north", "south", "east", "west", "up", "down"]
const BASE_SITE_IDS := ["D3", "D4", "D5", "E5", "E4", "E3"]
const BASE_CAMP_IDS := ["D3", "D4", "E3"]
const BASE_LINK_IDS := [
	"well",
	"drop_d4",
	"river_d5_e5",
	"rise_e4",
	"bank_up",
	"surface_return",
	"shortcut_d4_e4",
]


static func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
	match op:
		"build":
			return _build_result(args)
		"validate":
			var world_to_check: Dictionary = {}
			if args.get("world") is Dictionary:
				world_to_check = args.get("world", {})
			elif state.get("world", {}) is Dictionary:
				world_to_check = state.get("world", {})
			var report := validate({"world": world_to_check})
			if not bool(report.get("valid", false)):
				return _reject("bad_input", report.get("errors", []))
			return _success(report)
		"locate":
			var world_for_location: Dictionary = {}
			var state_world = state.get("world", null)
			if state_world is Dictionary and not state_world.is_empty():
				world_for_location = state_world
			elif args.has("world") and args.get("world") is Dictionary:
				world_for_location = args.get("world", {})
			if world_for_location.is_empty():
				var location_errors := _build_input_errors(args)
				if not location_errors.is_empty():
					return _reject("bad_input", location_errors)
				world_for_location = build(args)
			var position = args.get("pos", args.get("position", {}))
			var found := locate({"world": world_for_location, "pos": position})
			if not bool(found.get("found", false)):
				return _reject("bad_input", found.get("errors", ["position_not_in_layout"]))
			return _success(found)
		_:
			return _reject("unsupported", ["unknown_operation:" + op])


static func build(spec: Dictionary) -> Dictionary:
	return _build_result(spec).value


# A template provider can be substituted in isolation to exercise repair.
# It is never taken from the build request, the character or a save.
static func _build_result(spec: Dictionary, template: Callable = _footprint) -> Dictionary:
	var input_errors := _build_input_errors(spec)
	if not input_errors.is_empty():
		return _reject("bad_input", input_errors)
	var seed_value := int(spec.get("seed", 0))
	var profile := str(spec.get("profile", "slice"))
	var world := _base_world(seed_value, profile)
	if spec.get("generator_version", GENERATOR_VERSION) == ROOM_GENERATOR_VERSION:
		_place_d3_rooms(world, spec.route, spec.start_arena_id)
		# The three-item X0 route still builds the original two-depth slice.
		if spec.route.size() > D3_DEPTHS.size() and not _place_regions(world, spec.route, template):
			return _reject("blocked", world.generation_errors)
		world.finds = Finds.build(world)
	var extension = spec.get("extension", {})
	if profile == "full" and extension is Dictionary and not extension.is_empty():
		if not _merge_extension(world, extension):
			return _reject("blocked", ["invalid_extension"])
		world["extension_pending"] = false
	elif profile == "full":
		# C1 will inject the remaining 26 sites. Keeping this explicit lets
		# callers distinguish a valid six-site slice from a complete world.
		world["extension_pending"] = true
	var report := validate({"world": world})
	if not report.valid and world.generator_version == GENERATOR_VERSION:
		# The fixed base is generated from a known-good template. Keep the
		# repair hook here so a future generator change can repair a blocked
		# local variation before the world is exposed.
		_repair_blocking_generation(world, report.get("errors", []))
		report = validate({"world": world})
	if not report.valid:
		return _reject("blocked", report.errors)
	return _success(world, {"world": world})


static func validate(input: Dictionary) -> Dictionary:
	var world = input.get("world", input)
	var errors: Array = []
	if not world is Dictionary or world.is_empty():
		return _report(false, ["missing_world"])

	if int(world.get("schema", -1)) != SCHEMA:
		errors.append("bad_schema")
	var version := int(world.get("generator_version", -1))
	if version not in [GENERATOR_VERSION, ROOM_GENERATOR_VERSION]:
		errors.append("bad_generator_version")
	elif version == ROOM_GENERATOR_VERSION and not world.has_all(["start_arena_id", "rooms", "groups", "gate_by_cell"]):
		errors.append("missing_room_data")
	var profile := str(world.get("profile", ""))
	if profile not in ["slice", "full"]:
		errors.append("bad_profile")

	var sites = world.get("sites", {})
	var links = world.get("links", [])
	var camps = world.get("camps", [])
	var anchors = world.get("anchors", {})
	var layouts = world.get("layouts", {})
	if not sites is Dictionary:
		errors.append("sites_not_indexed")
		sites = {}
	if not links is Array:
		errors.append("links_not_array")
		links = []
	if not camps is Array:
		errors.append("camps_not_array")
		camps = []
	if not anchors is Dictionary:
		errors.append("anchors_not_indexed")
		anchors = {}
	if not layouts is Dictionary:
		errors.append("layouts_not_indexed")
		layouts = {}

	for site_id in BASE_SITE_IDS:
		if not sites.has(site_id):
			errors.append("missing_site:" + site_id)
	if profile == "slice" and sites.size() != BASE_SITE_IDS.size():
		errors.append("slice_has_unowned_sites")
	if profile == "slice" and camps != BASE_CAMP_IDS:
		errors.append("slice_camps_mismatch")
	for site_key in sites.keys():
		var site = sites[site_key]
		if not site is Dictionary:
			errors.append("invalid_site:" + str(site_key))
			continue
		var site_id := str(site.get("id", ""))
		if site_id.is_empty() or site_id != str(site_key):
			errors.append("site_id_mismatch:" + str(site_key))
		var pos = site.get("pos", {})
		if not _valid_position(pos):
			errors.append("invalid_site_position:" + str(site_key))
		if not site.has("layout") or not site.has("cell"):
			errors.append("site_without_layout_cell:" + str(site_key))
		elif not _valid_cell(site.get("cell", {})):
			errors.append("invalid_site_cell:" + str(site_key))

	var duplicate_locations := {}
	for site_key in sites.keys():
		var site = sites[site_key]
		if not site is Dictionary:
			continue
		var cell = site.get("cell", {})
		var location_key := "%s:%s:%s:%s" % [
			str(site.get("layout", "")),
			str(cell.get("x", "")),
			str(cell.get("y", "")),
			str(site.get("pos", {}).get("band", "")),
		]
		if duplicate_locations.has(location_key):
			errors.append("duplicate_landmark:" + location_key)
		duplicate_locations[location_key] = str(site_key)

	var layout_bands := {}
	for layout_key in layouts.keys():
		var layout = layouts[layout_key]
		if not layout is Dictionary:
			errors.append("invalid_layout:" + str(layout_key))
			continue
		if str(layout.get("id", "")) != str(layout_key):
			errors.append("layout_id_mismatch:" + str(layout_key))
		var band := int(layout.get("band", -1))
		layout_bands[str(layout_key)] = band
		if band < 1 or band > 6:
			errors.append("invalid_layout_band:" + str(layout_key))
		var rows = layout.get("rows", [])
		if not rows is Array or rows.is_empty():
			errors.append("layout_without_rows:" + str(layout_key))
			continue
		var width := -1
		for row in rows:
			if not row is String or str(row).is_empty():
				errors.append("invalid_layout_row:" + str(layout_key))
				continue
			if width < 0:
				width = str(row).length()
			elif str(row).length() != width:
				errors.append("ragged_layout:" + str(layout_key))
		var origin = layout.get("origin", [])
		if not origin is Array or origin.size() != 2:
			errors.append("invalid_layout_origin:" + str(layout_key))
		if float(layout.get("cell_size", 0.0)) <= 0.0:
			errors.append("invalid_cell_size:" + str(layout_key))
		var exits = layout.get("exits", [])
		if not exits is Array:
			errors.append("layout_exits_not_array:" + str(layout_key))

	var exit_by_id := {}
	var exits_by_link := {}
	for layout_key in layouts.keys():
		var layout = layouts[layout_key]
		if not layout is Dictionary:
			continue
		for exit_data in layout.get("exits", []):
			if not exit_data is Dictionary:
				errors.append("invalid_exit:" + str(layout_key))
				continue
			var exit_id := str(exit_data.get("id", ""))
			if exit_id.is_empty() or exit_by_id.has(exit_id):
				errors.append("duplicate_exit:" + exit_id)
			exit_by_id[exit_id] = exit_data
			var link_id := str(exit_data.get("link_id", ""))
			exits_by_link[link_id] = int(exits_by_link.get(link_id, 0)) + 1
			var from_cell = exit_data.get("from", {})
			var to_cell = exit_data.get("to", {})
			if not _valid_cell(from_cell) or not _valid_cell(to_cell):
				errors.append("exit_without_two_cells:" + exit_id)
				continue
			var from_layout := str(from_cell.get("layout", ""))
			var to_layout := str(to_cell.get("layout", ""))
			if not layouts.has(from_layout) or not layouts.has(to_layout):
				errors.append("exit_unknown_layout:" + exit_id)
				continue
			if not _cell_is_standable(layouts[from_layout], from_cell) \
					or not _cell_is_standable(layouts[to_layout], to_cell):
				errors.append("exit_without_landing:" + exit_id)
			if str(exit_data.get("from_direction", "")) not in DIRECTIONS \
					or str(exit_data.get("to_direction", "")) not in DIRECTIONS:
				errors.append("exit_without_entry_direction:" + exit_id)
			var from_site := str(exit_data.get("from_site", ""))
			var to_site := str(exit_data.get("to_site", ""))
			if not sites.has(from_site) or not sites.has(to_site):
				errors.append("exit_unknown_site:" + exit_id)
			else:
				if int(sites[from_site].get("pos", {}).get("band", -1)) != int(layout_bands.get(from_layout, -1)):
					errors.append("exit_from_wrong_band:" + exit_id)
				if int(sites[to_site].get("pos", {}).get("band", -1)) != int(layout_bands.get(to_layout, -1)):
					errors.append("exit_to_wrong_band:" + exit_id)
			if not exit_data.has("dest") or not sites.has(str(exit_data.get("dest", ""))):
				errors.append("exit_without_destination:" + exit_id)

	var link_by_id := {}
	var duplicate_link_ids := {}
	for link in links:
		if not link is Dictionary:
			errors.append("invalid_link")
			continue
		var link_id := str(link.get("id", ""))
		if link_id.is_empty() or link_by_id.has(link_id):
			duplicate_link_ids[link_id] = true
			errors.append("duplicate_link:" + link_id)
		link_by_id[link_id] = link
		var kind := str(link.get("kind", ""))
		if kind not in LINK_KINDS:
			errors.append("invalid_link_kind:" + link_id)
		if not sites.has(str(link.get("a", ""))) or not sites.has(str(link.get("b", ""))):
			errors.append("link_unknown_site:" + link_id)
		if str(link.get("a", "")) == str(link.get("b", "")):
			errors.append("link_self_loop:" + link_id)
		if not bool(link.get("bidirectional", false)):
			errors.append("link_not_bidirectional:" + link_id)
		if kind == "vertical" and int(exits_by_link.get(link_id, 0)) < 1:
			errors.append("vertical_without_exit:" + link_id)
		if kind == "shortcut":
			var cut_points = link.get("cut_points", [])
			if not cut_points is Array or cut_points.size() != 2:
				errors.append("shortcut_requires_two_cut_points:" + link_id)
			else:
				for cut_point in cut_points:
					if not cut_point is Dictionary or not _valid_cell(cut_point):
						errors.append("invalid_shortcut_cut_point:" + link_id)
					elif not layouts.has(str(cut_point.get("layout", ""))) \
							or not _cell_in_layout(layouts[str(cut_point.get("layout", ""))], cut_point):
						errors.append("shortcut_cut_point_out_of_bounds:" + link_id)

	for exit_id in exit_by_id.keys():
		var link_id := str(exit_by_id[exit_id].get("link_id", ""))
		if not link_by_id.has(link_id):
			errors.append("exit_unknown_link:" + str(exit_id))
			continue
		var link = link_by_id[link_id]
		var endpoint_sites := [
			str(exit_by_id[exit_id].get("from_site", "")),
			str(exit_by_id[exit_id].get("to_site", "")),
		]
		if not endpoint_sites.has(str(link.get("a", ""))) \
				or not endpoint_sites.has(str(link.get("b", ""))):
			errors.append("exit_link_site_mismatch:" + str(exit_id))
		if str(link.get("kind", "")) == "vertical":
			var from_layout := str(exit_by_id[exit_id].get("from", {}).get("layout", ""))
			var to_layout := str(exit_by_id[exit_id].get("to", {}).get("layout", ""))
			if int(layout_bands.get(from_layout, -1)) == int(layout_bands.get(to_layout, -1)):
				errors.append("vertical_exit_same_band:" + str(exit_id))

	for camp_id in camps:
		if not sites.has(str(camp_id)):
			errors.append("camp_unknown_site:" + str(camp_id))
	for required_camp in BASE_CAMP_IDS:
		if not camps.has(required_camp):
			errors.append("missing_camp:" + required_camp)

	var required_anchors := {
		"well": "well",
		"anchor": "anchor",
		"gate": "gate",
		"burial": "burial",
	}
	for anchor_key in required_anchors.keys():
		if not anchors.has(anchor_key):
			errors.append("missing_anchor:" + anchor_key)
			continue
		var anchor = anchors[anchor_key]
		if not anchor is Dictionary:
			errors.append("invalid_anchor:" + anchor_key)
			continue
		if str(anchor.get("kind", "")) != str(required_anchors[anchor_key]):
			errors.append("anchor_purpose_mismatch:" + anchor_key)
		var anchor_layout := str(anchor.get("layout", ""))
		if not layouts.has(anchor_layout) or not _cell_is_standable(layouts.get(anchor_layout, {}), anchor.get("cell", {})):
			errors.append("anchor_without_landing:" + anchor_key)
		if not sites.has(str(anchor.get("site", ""))):
			errors.append("anchor_without_site:" + anchor_key)

	var normal_ids: Array = []
	var normal_count := 0
	var shortcut_count := 0
	var lift_count := 0
	for link in links:
		if not link is Dictionary:
			continue
		var kind := str(link.get("kind", ""))
		if kind in NORMAL_KINDS:
			normal_count += 1
			normal_ids.append(str(link.get("id", "")))
		elif kind == "shortcut":
			shortcut_count += 1
		elif kind == "lift":
			lift_count += 1
	if profile == "slice":
		for required_link in BASE_LINK_IDS:
			if not link_by_id.has(required_link):
				errors.append("missing_link:" + required_link)
		if normal_count != 6:
			errors.append("slice_normal_edge_count:" + str(normal_count))
		if shortcut_count != 1:
			errors.append("slice_shortcut_count:" + str(shortcut_count))
		if lift_count != 0:
			errors.append("slice_has_unowned_lift")
	if not _normal_graph_is_two_edge_connected(sites, links, normal_ids):
		errors.append("normal_edges_do_not_preserve_connectivity")

	var expected_counts := {
		"normal": normal_count,
		"shortcut": shortcut_count,
		"lift": lift_count,
		"camp_travel": camps.size() * max(0, camps.size() - 1),
	}
	var declared_counts = world.get("counts", {})
	if declared_counts is Dictionary:
		for count_key in expected_counts.keys():
			if declared_counts.has(count_key) and int(declared_counts[count_key]) != int(expected_counts[count_key]):
				errors.append("count_mismatch:" + count_key)

	var unique_errors: Array = []
	for error in errors:
		if not unique_errors.has(error):
			unique_errors.append(error)
	return _report(unique_errors.is_empty(), unique_errors, {
		"sites": sites.size(),
		"layouts": layouts.size(),
		"links": links.size(),
		"normal": normal_count,
		"shortcut": shortcut_count,
		"lift": lift_count,
		"camp_travel": camps.size() * max(0, camps.size() - 1),
	})


static func locate(input: Dictionary) -> Dictionary:
	var world = input.get("world", {})
	var pos = input.get("pos", input.get("position", {}))
	if not world is Dictionary or not pos is Dictionary:
		return {"found": false, "errors": ["missing_world_or_position"]}
	if not _valid_position(pos):
		return {"found": false, "errors": ["invalid_position"]}
	var wanted_band := int(pos.get("band"))
	for layout_key in world.get("layouts", {}).keys():
		var layout = world.get("layouts", {}).get(layout_key, {})
		if not layout is Dictionary or int(layout.get("band", -1)) != wanted_band:
			continue
		var origin: Array = layout.get("origin", [0.0, 0.0])
		var size := float(layout.get("cell_size", 0.0))
		var local_x := int(floor((float(pos.get("x")) - float(origin[0])) / size))
		var local_y := int(floor((float(pos.get("y")) - float(origin[1])) / size))
		var rows: Array = layout.get("rows", [])
		if local_y < 0 or local_y >= rows.size() or local_x < 0 or local_x >= str(rows[local_y]).length():
			continue
		var cell := {"layout": str(layout_key), "x": local_x, "y": local_y}
		var center := _cell_center(layout, cell, wanted_band)
		var site_id := _site_owner(world, str(layout_key), local_x)
		return {
			"found": true,
			"layout": str(layout_key),
			"cell": cell,
			"center": center,
			"standable": _cell_is_standable(layout, cell),
			"site": site_id,
		}
	return {"found": false, "errors": ["position_not_in_layout"]}


static func _base_world(seed_value: int, profile: String) -> Dictionary:
	var ferry_rows := [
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
	var surface_rows := _open_layout_rows(61, 15)
	var river_rows := _open_layout_rows(61, 15)
	var surface := _layout("surface3", 3, surface_rows)
	var ferry := _layout("ferry4", 4, ferry_rows)
	var river := _layout("river5", 5, river_rows)
	surface["side_sites"] = {"split_x": 30, "west": "D3", "east": "E3"}
	ferry["side_sites"] = {"split_x": 30, "west": "D4", "east": "E4"}
	river["side_sites"] = {"split_x": 30, "west": "D5", "east": "E5"}

	var well_from := _endpoint("ferry4", 5, 3)
	var well_to := _endpoint("surface3", 5, 3)
	var drop_from := _endpoint("ferry4", 22, 13)
	var drop_to := _endpoint("river5", 5, 3)
	var rise_from := _endpoint("river5", 55, 3)
	var rise_to := _endpoint("ferry4", 37, 13)
	var bank_from := _endpoint("ferry4", 54, 3)
	var bank_to := _endpoint("surface3", 55, 4)

	ferry["exits"] = [
		_exit("well_up", "well", well_from, well_to, "D4", "D3", "up", "down"),
		_exit("drop_d4", "drop_d4", drop_from, drop_to, "D4", "D5", "down", "up"),
		_exit("rise_e4", "rise_e4", rise_to, rise_from, "E4", "E5", "down", "up"),
		_exit("bank_up", "bank_up", bank_from, bank_to, "E4", "E3", "up", "down"),
	]
	surface["exits"] = [
		_exit("well_up_surface", "well", well_to, well_from, "D3", "D4", "down", "up"),
		_exit("bank_up_surface", "bank_up", bank_to, bank_from, "E3", "E4", "down", "up"),
	]
	river["exits"] = [
		_exit("drop_d4_river", "drop_d4", drop_to, drop_from, "D5", "D4", "up", "down"),
		_exit("rise_e4_river", "rise_e4", rise_from, rise_to, "E5", "E4", "up", "down"),
	]

	var sites := {
		"D3": _site("D3", "青茅山", 3, "qingmao", surface, 5, 3, true),
		"D4": _site("D4", "石林秘洞", 4, "stone_forest", ferry, 5, 3, true),
		"D5": _site("D5", "落江眼", 5, "qingmao", river, 5, 3, false),
		"E5": _site("E5", "盲鱼深潭", 5, "huanglong", river, 55, 3, false),
		"E4": _site("E4", "江底旧渡", 4, "huanglong", ferry, 54, 3, false),
		"E3": _site("E3", "黄龙江", 3, "huanglong", surface, 55, 4, true),
	}
	var links := [
		_link("well", "D3", "D4", "vertical"),
		_link("drop_d4", "D4", "D5", "vertical"),
		_link("river_d5_e5", "D5", "E5", "road"),
		_link("rise_e4", "E5", "E4", "vertical"),
		_link("bank_up", "E4", "E3", "vertical"),
		_link("surface_return", "E3", "D3", "road"),
		_link_with_cut_points("shortcut_d4_e4", "D4", "E4", [
			{"id": "shortcut_high", "layout": "ferry4", "x": 30, "y": 3, "material": "brittle"},
			{"id": "shortcut_low", "layout": "ferry4", "x": 30, "y": 9, "material": "brittle"},
		]),
	]
	var anchors := {
		"well": _anchor("well_platform", "well", "D4", ferry, 5, 3),
		"anchor": _anchor("broken_anchor", "anchor", "E4", ferry, 54, 3),
		"gate": _anchor("ferry_gate", "gate", "E4", ferry, 44, 8),
		"burial": _anchor("burial_point", "burial", "E4", ferry, 55, 4),
	}
	var world := {
		"schema": SCHEMA,
		"generator_version": GENERATOR_VERSION,
		"seed": seed_value,
		"profile": profile,
		"sites": sites,
		"links": links,
		"camps": BASE_CAMP_IDS.duplicate(),
		"anchors": anchors,
		"layouts": {
			"surface3": surface,
			"ferry4": ferry,
			"river5": river,
		},
		"counts": {
			"normal": 6,
			"shortcut": 1,
			"lift": 0,
			"camp_travel": 6,
		},
		"generation_errors": [],
		"unrepaired_generation_errors": [],
	}
	_apply_local_variation(world, seed_value)
	return world


static func _place_d3_rooms(world: Dictionary, route: Array, arena_id: String) -> void:
	world["generator_version"] = ROOM_GENERATOR_VERSION
	world["start_arena_id"] = arena_id
	world["rooms"] = {}
	world["groups"] = {1: [], 2: []}
	world["gate_by_cell"] = {}
	var layout: Dictionary = world.layouts.surface3
	var rows: Array = layout.rows
	# Retain the surface road, camps, well and anchor. Preserve X0 verbatim.
	var y0 := 7
	rows.resize(y0 - 1)
	while rows.size() < 50:
		rows.append("#".repeat(61))
	_carve(rows, 14, y0 - 1, 3, 2 * ROOM_STRIDE)
	for i in D3_DEPTHS.size():
		var entry: Dictionary = route[i]
		var left := i % 2 == 0
		var dx := -1 if left else 1
		var x := 1 if left else 18
		var y := y0 + ROOM_STRIDE * floori(i / 2.0)
		var gate_x := 13 if left else 17
		var gate_y := y + 5
		_carve(rows, x, y, ROOM_SIZE, ROOM_SIZE)
		# The static gate stays '#'. A2 applies RM's per-move pass / cleared trail.
		var room := {
			"id": entry.id, "chapter": entry.chapter, "depth": entry.depth, "slot": entry.slot,
			"room_type": entry.room_type, "arena_id": entry.arena_id,
			"site": "D3", "layout": layout.id, "shape_id": "open",
			"bounds": {"x": x, "y": y, "w": ROOM_SIZE, "h": ROOM_SIZE},
			"gate_id": entry.id + ":gate", "gate": _endpoint(layout.id, gate_x, gate_y),
			"outside": _endpoint(layout.id, gate_x - dx, gate_y),
			"inside": _endpoint(layout.id, gate_x + dx, gate_y),
			"service_cell": {},
		}
		room["spawn_cells"] = _spawn_cells(world, room, rows)
		world.rooms[room.id] = room
		world.groups[room.depth].append(room.id)
		world.gate_by_cell["%s:%d:%d" % [layout.id, gate_x, gate_y]] = room.gate_id


static func _carve(rows: Array, x: int, y: int, width: int, height: int) -> void:
	for row in range(y, y + height):
		rows[row] = rows[row].left(x) + ".".repeat(width) + rows[row].substr(x + width)


static func _spawn_cells(world: Dictionary, room: Dictionary, rows: Array) -> Array:
	var inside := Vector2i(room.inside.x, room.inside.y)
	var gate := Vector2i(room.gate.x, room.gate.y)
	var bounds: Dictionary = room.bounds
	var opening := []
	var reserve := []
	# These open combat rooms have no service point, exits or preplaced units.
	# Scan each floor cell once; live occupancy is checked at spawn time by A4.
	for y in range(bounds.y, bounds.y + bounds.h):
		for x in range(bounds.x, bounds.x + bounds.w):
			var p := Vector2i(x, y)
			if rows[y][x] != "." or p.distance_squared_to(inside) < 16 or p.distance_squared_to(gate) < 4:
				continue
			var cell := _endpoint(room.layout, x, y)
			# X0: five spaced positions at u=10, v=1,3,5,7,9, in that order.
			if absi(x - gate.x) == 10 and y - bounds.y in [1, 3, 5, 7, 9]:
				opening.append(cell)
			else:
				reserve.append(cell)
	_shuffle(reserve, _stream(world, room, "spawn_cells", 0))
	opening.append_array(reserve)
	return opening


static func _stream(world: Dictionary, room: Dictionary, purpose: String, attempt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:%d:%s:%s:%s:%d" % [
		world.generator_version, world.seed, room.arena_id, room.id, purpose, attempt]).hash()
	return rng


static func _shuffle(cells: Array, rng: RandomNumberGenerator) -> void:
	for i in range(cells.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: Dictionary = cells[i]
		cells[i] = cells[j]
		cells[j] = swap


# The west cave path bends twice. The east dock branches from the anchor
# side. Only the two landings beside the ladders pierce the old south rim.
static func _banks(world: Dictionary) -> void:
	var ferry: Array = world.layouts.ferry4.rows
	while ferry.size() < 57:
		ferry.append("#".repeat(61))
	_carve(ferry, 20, 14, 2, 2)
	_carve(ferry, 38, 14, 2, 2)
	_carve(ferry, 15, 15, 7, 1)
	_carve(ferry, 15, 16, 2, 11)
	_carve(ferry, 15, 27, 1, 2)
	_carve(ferry, 12, 28, 4, 1)
	_carve(ferry, 12, 29, 2, 10)
	_carve(ferry, 14, 38, 6, 1)
	_carve(ferry, 18, 39, 2, 12)
	_carve(ferry, 35, 15, 22, 1)
	_carve(ferry, 45, 16, 2, 38)
	# Retain the full width of the horizontal roads and their landing pads.
	# The banks start on the old open ground below them; retain a channel
	# beneath both breaches, clear of every locked area.
	var river: Array = world.layouts.river5.rows
	# The northern lip of E5 and the shelf leading east to the dive ladder
	# belong to the original river floor. Keep them, including the side way in.
	for y in range(6, 14):
		var row: String = river[y]
		var lip := row.substr(37, 5) if y < 10 else "#####"
		var shelf := row.substr(42, 15) if y in [10, 11] else "#".repeat(15)
		river[y] = "#".repeat(28) + row.substr(28, 5) + "####" + lip + shelf + "####"
	while river.size() < 36:
		river.append("#".repeat(61))
	_carve(river, 13, 6, 2, 16)
	_carve(river, 12, 21, 5, 1)
	_carve(river, 46, 6, 1, 19)
	_carve(river, 47, 6, 10, 4)
	_carve(river, 43, 24, 5, 1)
	var shore: Array = world.layouts.surface3.rows
	_carve(shore, 45, 6, 1, 17)
	_carve(shore, 43, 18, 2, 5)
	_carve(shore, 42, 22, 5, 1)


static func _xy(cell: Dictionary) -> Vector2i:
	return Vector2i(cell.x, cell.y)


static func _key(cell: Dictionary) -> String:
	return "%s:%d:%d" % [cell.layout, cell.x, cell.y]


static func _area(world: Dictionary, item: Dictionary) -> Dictionary:
	var bank: Array = BANKS[item.depth][item.slot]
	var mouth: Vector2i = bank[0]
	var direction: Vector2i = bank[1]
	var site: String = SITES[item.depth]
	var layout: String = world.sites[site].layout
	var inside := _endpoint(layout, mouth.x + direction.x, mouth.y + direction.y)
	var outside := _endpoint(layout, mouth.x - direction.x, mouth.y - direction.y)
	# The two guaranteed rest stops and the river shelf open onto the path.
	# Keep the guaranteed elite and final encounters gated. Other options
	# (including combat) can be open. A retry never moves or rerolls a lock.
	var safe: bool = item.room_type in Dungeon.SAFE_POOL
	var locked: bool = item.depth == 10 or (item.depth in [5, 8] and item.slot == 0)
	if not locked and not (item.depth in [4, 6, 7] and item.slot == 0):
		locked = _stream(world, item, "lock", 0).randf() < (0.5 if safe else 0.65)
	# cells (filled by _stage) is authoritative. bounds is its envelope.
	# gate_id identifies the choice even on an open bank. entry is the
	# guidance target; entry_cells always lists the inside landing(s).
	var room := {
		"id": item.id, "chapter": item.chapter, "depth": item.depth, "slot": item.slot,
		"room_type": item.room_type, "arena_id": item.arena_id, "site": site, "layout": layout,
		"gate_id": item.id + ":gate", "gate": _endpoint(layout, mouth.x, mouth.y),
		"outside": outside, "inside": inside, "entry": outside if locked else inside,
		"has_lock": locked, "entry_cells": [inside], "service_cell": {}, "spawn_cells": [],
	}
	if locked:
		world.gate_by_cell[_key(room.gate)] = room.gate_id
	else:
		# gate is only a compatibility landmark on this open bank. Every
		# channel at the mouth is ordinary floor, including before selection.
		var side := Vector2i(-direction.y, direction.x)
		var rows: Array = world.layouts[layout].rows
		for v in [0, -1, 1, -2, 2]:
			var p: Vector2i = mouth + side * v
			rows[p.y][p.x] = "."
			if v != 0:
				room.entry_cells.append(_endpoint(layout, p.x + direction.x, p.y + direction.y))
		if item.depth == 6 and item.slot == 0:
			for y in [10, 11]:
				room.entry_cells.append(_endpoint(layout, 44, y))
	if safe:
		var facility := mouth + direction * ceili(bank[2] * 0.5)
		room.service_cell = _endpoint(layout, facility.x, facility.y)
	return room


# Sweep successive cross sections along the local bank. Unequal banks bend
# the channel, a waist separates the two lobes, and islands split the path.
# Keep the near landing, both flanks of an elite and the boss circuit free.
static func _footprint(world: Dictionary, room: Dictionary, attempt: int) -> Dictionary:
	var bank: Array = BANKS[room.depth][room.slot]
	var direction: Vector2i = bank[1]
	var length: int = bank[2]
	var width: int = bank[3]
	var fallback := attempt == ATTEMPTS
	var rng := _stream(world, room, "terrain", attempt)
	var mirror := 1 if fallback or rng.randf() < 0.5 else -1
	var side := Vector2i(-direction.y, direction.x) * mirror
	var split: bool = room.room_type == "elite_room" or room.depth == 3 and room.slot == 0
	var boss: bool = room.room_type == "boss_room"
	var waist := floori(length * 0.5) if fallback else rng.randi_range(4, length - 4)
	var style := "island" if split or boss else ("bend" if fallback or rng.randf() < 0.5 else "fork")
	if room.depth == 4 and room.slot == 0:
		style = "fork"
	var name: String = LANDSCAPES[room.site] + "_" + ("fallback" if fallback else style)
	var cells := []
	var start := _xy(room.inside)
	for u in length:
		var rim := mini(u, length - 1 - u)
		var spread := mini(width, 2 + rim * maxi(1, ceili(width / 4.0)))
		var left := spread
		var right := spread
		if not fallback:
			left -= rng.randi_range(0, 1)
			right -= rng.randi_range(0, 1)
		if style == "bend":
			if u < waist:
				left -= 2
			else:
				right -= 2
		elif style == "fork" and absi(u - waist) <= 1:
			right = 2
			left -= 2
		if boss and u >= 3 and u <= 12:
			left = maxi(left, 9)
			right = maxi(right, 9)
		var shelf: bool = room.depth == 6 and room.slot == 0 and u in [3, 4]
		for v in range(-width, width + 1):
			var p := start + u * direction + v * side
			if shelf and p.x > start.x:
				# Join the old east shelf even when the bend is mirrored.
				cells.append(_endpoint(room.layout, p.x, p.y))
				continue
			if v < -maxi(2, left) or v > maxi(2, right):
				continue
			if boss:
				if (u >= 7 and u <= 9 and absi(v) <= 2) or (u == waist and absi(v) == 10):
					continue
			elif split:
				# A service can occupy the central crossing of the two galleries.
				if u >= 3 and u <= length - 4 and v == 0 \
						and (room.service_cell.is_empty() or _xy(room.service_cell) != start + u * direction):
					continue
			elif style == "fork" and u == waist and absi(v) > 1:
				# Two clearings linked by a short neck, not two separate spawns.
				continue
			elif not fallback and u == waist and v == 2:
				continue
			cells.append(_endpoint(room.layout, p.x, p.y))
	return {"shape_id": name, "cells": cells}


static func _bounds(cells: Array) -> Dictionary:
	if cells.is_empty():
		return {}
	var box := Rect2i(_xy(cells.front()), Vector2i.ZERO)
	for cell in cells:
		box = box.expand(_xy(cell))
	return {"x": box.position.x, "y": box.position.y, "w": box.size.x + 1, "h": box.size.y + 1}


static func _formation(world: Dictionary, room: Dictionary, attempt: int) -> Array:
	var gate := _xy(room.gate)
	var available := []
	for cell in room.cells:
		var p := _xy(cell)
		if p.distance_squared_to(gate) >= 4 and room.entry_cells.all(
				func(entry): return p.distance_squared_to(_xy(entry)) >= 16):
			available.append(cell)
	_shuffle(available, _stream(world, room, "spawn_cells", attempt))
	# Reserve a separated vanguard (including the independent fifth boss
	# position). A4 can then try every other legal cell against live occupancy.
	var opening := []
	var rest := []
	for cell in available:
		var p := _xy(cell)
		if opening.size() < 5 and opening.all(func(c): return _xy(c).distance_squared_to(p) >= 4):
			opening.append(cell)
		else:
			rest.append(cell)
	if opening.size() < 5:
		return []
	opening.append_array(rest)
	return opening


static func _place_regions(world: Dictionary, route: Array, template: Callable) -> bool:
	world["fallback_count"] = 0
	_banks(world)
	for item in route:
		if item.depth <= 2:
			var legacy: Dictionary = world.rooms[item.id]
			var b: Dictionary = legacy.bounds
			legacy.merge({"has_lock": true, "entry": legacy.outside, "entry_cells": [legacy.inside],
				"cells": [], "retry": 0})
			for y in range(b.y, b.y + b.h):
				for x in range(b.x, b.x + b.w):
					legacy.cells.append(_endpoint(legacy.layout, x, y))
		else:
			world.rooms[item.id] = _area(world, item)
			if not world.groups.has(item.depth):
				world.groups[item.depth] = []
			world.groups[item.depth].append(item.id)
	var views := _views(world)
	if views.size() != 2:
		if world.generation_errors.is_empty():
			world.generation_errors.append({"seed": world.seed, "reason": "water_or_approach"})
		return false
	for item in route:
		var room: Dictionary = world.rooms[item.id]
		if item.depth <= 2:
			var error := _verify(views, room)
			if not error.is_empty():
				_record(world, room, error)
				return false
		elif not _place_one(world, views, room, template):
			return false
	return true


static func _place_one(world: Dictionary, views: Array, room: Dictionary, template: Callable) -> bool:
	var layout: Dictionary = world.layouts[room.layout]
	var base: Array = layout.rows
	for attempt in ATTEMPTS + 1:
		# Strings are copy-on-write. Discarding this row array restores exactly
		# the previous bank, including every earlier candidate and its entrance.
		layout.rows = base.duplicate()
		room["retry"] = attempt
		var error := _stage(layout, room, template.call(world, room, attempt))
		if error.is_empty():
			if room.service_cell.is_empty():
				room.spawn_cells = _formation(world, room, attempt)
			error = _verify(views, room)
		if error.is_empty():
			if attempt == ATTEMPTS:
				world.fallback_count += 1
			return true
		_record(world, room, error)
	layout.rows = base
	return false


# Validate before indexing rows. A bad point must not wrap around a negative
# subscript, join a neighbouring bank or overwrite an old landmark.
static func _stage(layout: Dictionary, room: Dictionary, shape: Variant) -> Dictionary:
	room["shape_id"] = "invalid"
	if not shape is Dictionary or not shape.get("shape_id") is String or shape.shape_id.is_empty():
		return _fault("template", room.inside)
	room.shape_id = shape.shape_id
	if not shape.get("cells") is Array or shape.cells.is_empty():
		return _fault("template", room.inside)
	var bank: Array = BANKS[room.depth][room.slot]
	var axis: Vector2i = bank[1]
	var start := _xy(room.inside)
	for cell in shape.cells:
		if not cell is Dictionary or not _valid_cell(cell) or cell.get("layout") != room.layout:
			return _fault("cell", cell if cell is Dictionary and cell.has_all(["layout", "x", "y"]) else room.inside)
		if not _cell_in_layout(layout, cell) or cell.x < 1 or cell.y < 1 \
				or cell.x + 1 >= layout.rows[0].length() or cell.y + 1 >= layout.rows.size():
			return _fault("bank", cell)
		var d := _xy(cell) - start
		var u := d.x * axis.x + d.y * axis.y
		var v := d.y * axis.x - d.x * axis.y
		if u < 0 or u >= bank[2] or absi(v) > bank[3] or layout.rows[cell.y][cell.x] not in [".", "#"]:
			return _fault("bank", cell)
	room["cells"] = shape.cells
	room["bounds"] = _bounds(room.cells)
	for cell in room.cells:
		layout.rows[cell.y][cell.x] = "."
	return {}


static func _record(world: Dictionary, room: Dictionary, error: Dictionary) -> void:
	world.generation_errors.append(error.merged({"seed": world.seed, "arena_id": room.arena_id,
		"room_id": room.id, "shape_id": room.get("shape_id", "bank"), "retry": room.get("retry", 0)}))


static func _fault(reason: String, cell: Dictionary) -> Dictionary:
	return {"reason": reason, "cell": cell}


# A3 samples only the fixed fourth-band sources. All varying tiles are dry
# rock or dry ground. Keep the two *unedited* overlays across repeated A5
# reconstructions of these same banks, never a world or a progress view.
static var _flows := {}


static func _views(world: Dictionary) -> Array:
	var view := {"world": world, "terrain": {"revision": 0, "edits": {}, "bridges": {}},
		"combat": {"status": "idle"}, "rooms": {"trail": [], "picked": ""}, "water": {}}
	var sources: Array = world.layouts.ferry4.rows.slice(0, 14)
	if _flows.get("sources") != sources:
		var flows := {"sources": sources}
		for mode in ["west", "down"]:
			var water := Water.resolve("reflow" if mode == "west" else "set_gate", view,
				{"mode": mode, "cells": [], "command_id": "generate:" + mode})
			if not water.ok or water.patch.water.gate != mode:
				return []
			view.water = water.patch.water
			flows[mode] = view.water
		_flows = flows
	var views := []
	for mode in ["west", "down"]:
		var probe := view.merged({"water": _flows[mode]}, true)
		# At this point all later interiors are still rock. Each entrance has
		# to be reachable without cutting through any alternative, even an open one.
		var grid := Terrain.Grid.new()
		if not grid.load_state(probe, {}):
			return []
		var regions := {}
		for site in BASE_SITE_IDS:
			var start: Dictionary = world.sites[site]
			var reached: Dictionary = regions.get(site, {})
			if reached.is_empty():
				reached = _reachable(grid, start.cell)
			for anchor in world.anchors.values():
				if anchor.site == site and not reached.has(_xy(anchor.cell)):
					world.generation_errors.append({"seed": world.seed, "water": mode,
						"reason": "landmark", "site": site, "cell": anchor.cell})
					return []
			for exit_data in world.layouts[start.layout].exits:
				if exit_data.from_site == site and not reached.has(_xy(exit_data.from)):
					world.generation_errors.append({"seed": world.seed, "water": mode,
						"reason": "exit", "site": site, "cell": exit_data.from})
					return []
			var sides: Dictionary = world.layouts[start.layout].side_sites
			var other: Dictionary = world.sites[sides.east if site == sides.west else sides.west]
			if reached.has(_xy(other.cell)) != (start.band != 4):
				world.generation_errors.append({"seed": world.seed, "water": mode,
					"reason": "road", "site": site, "cell": other.cell})
				return []
			if start.band != 4:
				regions[other.id] = reached
			for room in world.rooms.values():
				if room.site != site:
					continue
				if not reached.has(_xy(room.outside)):
					_record(world, room, _fault("approach", room.outside).merged({"water": mode}))
					return []
				if not room.has_lock:
					for entry in room.entry_cells:
						var p := _xy(entry)
						if not Terrain.Grid.DIRECTIONS.any(func(d): return reached.has(p + d)):
							_record(world, room, _fault("boundary", entry).merged({"water": mode}))
							return []
		views.append(probe)
	return views


# Share the actual A2 grid for a whole connected component. As in Motion.path,
# aligned centres one cell apart clear both feet (56 < 64). A restricted
# flood never counts a route through the road as a route inside the room.
static func _reachable(grid: Terrain.Grid, start: Dictionary, members := {}) -> Dictionary:
	var pending := [start]
	var seen := {}
	if not grid.surface(start).walkable:
		return seen
	seen[_xy(start)] = true
	var index := 0
	while index < pending.size():
		var cell: Dictionary = pending[index]
		index += 1
		for next: Dictionary in grid.neighbors(cell):
			var p := _xy(next)
			if seen.has(p) or (not members.is_empty() and not members.has(p)):
				continue
			if grid.surface(next).walkable:
				seen[p] = true
				pending.append(next)
	return seen


static func _verify(views: Array, room: Dictionary) -> Dictionary:
	var layout: Dictionary = views[0].world.layouts[room.layout]
	var members := {}
	for cell in room.cells:
		var p := _xy(cell)
		if members.has(p) or cell.layout != room.layout or layout.rows[p.y][p.x] != ".":
			return _fault("floor", cell)
		members[p] = true
	for cell in room.entry_cells:
		if not members.has(_xy(cell)):
			return _fault("landing", cell)
	var safe: bool = room.room_type in Dungeon.SAFE_POOL
	if safe and not members.has(_xy(room.service_cell)):
		return _fault("facility", room.service_cell)
	if members.size() < (30 if safe else 56) or (not safe and room.spawn_cells.size() < 16):
		return _fault("capacity", room.inside)
	if room.room_type in ["elite_room", "boss_room"]:
		var circuit := _verify_circuit(room, members)
		if not circuit.is_empty():
			return circuit
	# Locked perimeters use permanent rock, never mineable '+'. Open banks
	# must expose all and only the declared entries, including side paths.
	var exposed := {}
	for p: Vector2i in members:
		for d: Vector2i in Terrain.Grid.DIRECTIONS:
			var n := p + d
			if members.has(n) or layout.rows[n.y][n.x] == "#":
				continue
			if room.has_lock or _endpoint(layout.id, p.x, p.y) not in room.entry_cells:
				return _fault("bypass", _endpoint(layout.id, n.x, n.y))
			exposed[p] = true
	if not room.has_lock:
		for entry in room.entry_cells:
			if not exposed.has(_xy(entry)):
				return _fault("boundary", entry)
	# A2 indexes a read-only world once. This view is only used for this
	# candidate; the next attempt changes the rows and gets its own index.
	var snapshot: Dictionary = views[0].world.duplicate()
	snapshot.make_read_only()
	for view in views:
		var error := _verify_surface(view.merged({"world": snapshot}, true), room, members)
		if not error.is_empty():
			error["water"] = view.water.gate
			return error
	return {}


# Check the two flanks and both connections around the central obstacle.
# Bosses have a wider circuit and space for the party to pass on either side.
static func _verify_circuit(room: Dictionary, members: Dictionary) -> Dictionary:
	var bank: Array = BANKS[room.depth][room.slot]
	var axis: Vector2i = bank[1]
	var side := Vector2i(-axis.y, axis.x)
	var boss: bool = room.room_type == "boss_room"
	var front := 4 if boss else 2
	var back: int = 11 if boss else bank[2] - 3
	var reach := 7 if boss else 1
	var start := _xy(room.inside)
	for u in range(front, back + 1):
		for v in range(-reach, reach + 1):
			if u != front and u != back and absi(v) != reach:
				continue
			var p := start + u * axis + v * side
			if not members.has(p):
				return _fault("circuit", _endpoint(room.layout, p.x, p.y))
	return {}


static func _verify_surface(view: Dictionary, room: Dictionary, members: Dictionary) -> Dictionary:
	var layout: Dictionary = view.world.layouts[room.layout]
	var grid := Terrain.Grid.new()
	if not grid.load_state(view, {}):
		return _fault("grid", room.inside)
	var reached := _reachable(grid, room.inside, members)
	for cell in room.cells:
		var tile := grid.surface(cell)
		if not reached.has(_xy(cell)) or tile.material != "." or tile.wet:
			return _fault("disconnected", cell)
	var inside := _cell_center(layout, room.inside, layout.band)
	var outside := _cell_center(layout, room.outside, layout.band)
	var target: Dictionary = room.service_cell if room.spawn_cells.is_empty() else room.spawn_cells[0]
	if not Terrain.resolve("path", view, {"from": inside, "to": _cell_center(layout, target, layout.band),
			"radius": FOOT}).ok or grid.water_error:
		return _fault("foot", target)
	var segment := {"from": inside, "to": outside, "radius": 12.0}
	var tile := Terrain.resolve("query", view, {"cell": room.gate})
	var ray := Terrain.resolve("trace", view, segment)
	var sweep := Terrain.resolve("sweep", view, segment)
	var path := Terrain.resolve("path", view, segment)
	if not tile.ok or tile.value.walkable == room.has_lock or tile.value.destructible \
			or not ray.ok or ray.value.clear == room.has_lock or not sweep.ok or sweep.value.hit != room.has_lock:
		return _fault("mouth", room.gate)
	if room.has_lock:
		if path.code != "blocked" or sweep.value.cell != room.gate or ray.value.hit_cell != room.gate:
			return _fault("lock", room.gate)
	elif not path.ok or sweep.value.pos != outside:
		return _fault("open", room.entry)
	var cleared := view.merged({"rooms": {"trail": [room.id], "picked": ""}}, true)
	for ends in [[outside, inside], [inside, outside]]:
		segment.from = ends[0]
		segment.to = ends[1]
		sweep = Terrain.resolve("sweep", cleared, segment)
		ray = Terrain.resolve("trace", cleared, segment)
		if not sweep.ok or sweep.value.hit or sweep.value.pos != segment.to or not ray.ok or not ray.value.clear:
			return _fault("crossing", room.gate)
	return {}


static func _apply_local_variation(world: Dictionary, seed_value: int) -> void:
	var ferry: Dictionary = world["layouts"]["ferry4"]
	if seed_value == 0:
		ferry["variation"] = {
			"seed": 0,
			"cave_walls": [],
			"ore_bands": [],
			"nest_edges": [],
		}
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var cave_candidates := [
		[4, 1], [5, 1], [6, 1], [15, 1], [16, 1], [17, 1],
		[4, 2], [5, 2], [15, 2], [16, 2], [17, 2],
	]
	var ore_candidates := [
		[11, 1], [12, 1], [13, 1], [18, 1], [19, 1],
		[11, 2], [12, 2], [13, 2], [18, 2], [19, 2],
	]
	var nest_candidates := [
		[14, 8], [16, 8], [15, 7], [15, 9], [13, 8], [17, 8],
	]
	var cave_walls: Array = []
	var ore_bands: Array = []
	var nest_edges: Array = []
	for i in range(2):
		var cave_cell: Array = cave_candidates.pop_at(rng.randi_range(0, cave_candidates.size() - 1))
		cave_walls.append({"layout": "ferry4", "x": cave_cell[0], "y": cave_cell[1], "material": "cave_wall"})
	for i in range(2):
		var ore_cell: Array = ore_candidates.pop_at(rng.randi_range(0, ore_candidates.size() - 1))
		ore_bands.append({"layout": "ferry4", "x": ore_cell[0], "y": ore_cell[1], "material": "ore"})
	for i in range(2):
		var nest_cell: Array = nest_candidates.pop_at(rng.randi_range(0, nest_candidates.size() - 1))
		nest_edges.append({"layout": "ferry4", "x": nest_cell[0], "y": nest_cell[1], "material": "nest_edge"})
	ferry["variation"] = {
		"seed": seed_value,
		"cave_walls": cave_walls,
		"ore_bands": ore_bands,
		"nest_edges": nest_edges,
	}


static func _merge_extension(world: Dictionary, extension: Dictionary) -> bool:
	var extra: Dictionary = extension.get("world", extension)
	if not extra is Dictionary:
		return false
	var extra_sites: Dictionary = extra.get("sites", {})
	var extra_links: Array = extra.get("links", [])
	var extra_layouts: Dictionary = extra.get("layouts", {})
	var extra_anchors: Dictionary = extra.get("anchors", {})
	if not extra_sites is Dictionary or not extra_links is Array or not extra_layouts is Dictionary \
			or not extra_anchors is Dictionary:
		return false
	for site_key in extra_sites.keys():
		if world["sites"].has(site_key):
			return false
		world["sites"][site_key] = extra_sites[site_key].duplicate(true)
	for link in extra_links:
		if not link is Dictionary or _link_exists(world["links"], str(link.get("id", ""))):
			return false
		world["links"].append(link.duplicate(true))
	for layout_key in extra_layouts.keys():
		if world["layouts"].has(layout_key):
			return false
		world["layouts"][layout_key] = extra_layouts[layout_key].duplicate(true)
	for anchor_key in extra_anchors.keys():
		if world["anchors"].has(anchor_key):
			return false
		world["anchors"][anchor_key] = extra_anchors[anchor_key].duplicate(true)
	for camp_id in extra.get("camps", []):
		if not world["camps"].has(camp_id):
			world["camps"].append(camp_id)
	world["counts"]["normal"] = _count_links(world["links"], NORMAL_KINDS)
	world["counts"]["shortcut"] = _count_links(world["links"], ["shortcut"])
	world["counts"]["lift"] = _count_links(world["links"], ["lift"])
	world["counts"]["camp_travel"] = world["camps"].size() * max(0, world["camps"].size() - 1)
	return true


static func _repair_blocking_generation(world: Dictionary, _errors: Array) -> void:
	# The fixed route is deliberately immutable. Local variations are
	# decorations, so repairing generation means restoring only those fields.
	var ferry = world.get("layouts", {}).get("ferry4", {})
	if ferry is Dictionary:
		ferry["variation"] = {
			"seed": int(world.get("seed", 0)),
			"cave_walls": [],
			"ore_bands": [],
			"nest_edges": [],
		}


static func _build_input_errors(spec: Dictionary) -> Array:
	var errors: Array = []
	if typeof(spec.get("seed", 0)) != TYPE_INT:
		errors.append("seed_must_be_int")
	var version = spec.get("generator_version", GENERATOR_VERSION)
	if not version is int or version not in [GENERATOR_VERSION, ROOM_GENERATOR_VERSION]:
		errors.append("unsupported_generator_version")
	elif version == ROOM_GENERATOR_VERSION and not _valid_route(spec):
		errors.append("invalid_room_route")
	var profile := str(spec.get("profile", "slice"))
	if profile not in ["slice", "full"]:
		errors.append("unsupported_profile")
	var extension = spec.get("extension", {})
	if not extension is Dictionary:
		errors.append("extension_must_be_dictionary")
	return errors


static func _valid_route(spec: Dictionary) -> bool:
	var route = spec.get("route")
	var arena = spec.get("start_arena_id")
	if not spec.get("chapter", 1) is int or spec.get("chapter", 1) != 1 or arena not in ["qingmao", "stone_forest"] \
			or not route is Array or route.size() < D3_DEPTHS.size():
		return false
	# Accept exactly the X0 slice or a complete ordered R1 chapter. Do not
	# re-roll, truncate, renumber or sort malformed input.
	var depths := 2 if route.size() == D3_DEPTHS.size() else 10
	var cursor := 0
	for depth in range(1, depths + 1):
		var types := []
		while cursor < route.size():
			var room = route[cursor]
			if not room is Dictionary or not room.get("depth") is int:
				return false
			if room.depth != depth:
				break
			var slot := types.size()
			if slot >= 3 or not room.get("chapter") is int or room.chapter != 1 \
					or not room.get("slot") is int or room.slot != slot or room.get("arena_id") != arena \
					or room.get("id") != "c1.r%02d.%s" % [depth, "abc"[slot]] \
					or not Dungeon.ROOM_TYPES.has(room.get("room_type")) or room.room_type in types \
					or (room.room_type == "boss_room") != (depth == 10) \
					or (depth <= 2 and room.room_type not in Dungeon.COMBAT_POOL):
				return false
			types.append(room.room_type)
			cursor += 1
		if depth in [1, 10]:
			if types != (["gu_room"] if depth == 1 else ["boss_room"]):
				return false
		elif types.size() < 2 or (depth == 2 and types.size() != 2):
			return false
		# R1 reserves slot a before drawing the other, distinct alternatives.
		elif (depth == 4 and types[0] != "shop_room") or (depth == 7 and types[0] != "forge_room") \
				or (depth in [5, 8] and types[0] != "elite_room"):
			return false
	return cursor == route.size()


static func _normal_graph_is_two_edge_connected(sites: Dictionary, links: Array, normal_ids: Array) -> bool:
	if sites.is_empty():
		return false
	if normal_ids.is_empty():
		return false
	for removed_id in normal_ids:
		var visited := {}
		var start := str(sites.keys()[0])
		var pending: Array = [start]
		while not pending.is_empty():
			var current := str(pending.pop_back())
			if visited.has(current):
				continue
			visited[current] = true
			for link in links:
				if not link is Dictionary or str(link.get("id", "")) == str(removed_id):
					continue
				if str(link.get("kind", "")) not in NORMAL_KINDS:
					continue
				var a := str(link.get("a", ""))
				var b := str(link.get("b", ""))
				if a == current and not visited.has(b):
					pending.append(b)
				elif b == current and not visited.has(a):
					pending.append(a)
		if visited.size() != sites.size():
			return false
	return true


static func _cell_is_standable(layout: Dictionary, cell: Dictionary) -> bool:
	if not layout is Dictionary or not _valid_cell(cell):
		return false
	var rows: Array = layout.get("rows", [])
	var y := int(cell.get("y"))
	var x := int(cell.get("x"))
	if y < 0 or y >= rows.size() or x < 0 or x >= str(rows[y]).length():
		return false
	return str(rows[y]).substr(x, 1) != "#"


static func _cell_in_layout(layout: Dictionary, cell: Dictionary) -> bool:
	if not layout is Dictionary or not _valid_cell(cell):
		return false
	var rows: Array = layout.get("rows", [])
	var y := int(cell.get("y"))
	var x := int(cell.get("x"))
	return y >= 0 and y < rows.size() and x >= 0 and x < str(rows[y]).length()


static func _site_owner(world: Dictionary, layout_id: String, local_x: int) -> String:
	var layout = world.get("layouts", {}).get(layout_id, {})
	if layout is Dictionary:
		var side_sites = layout.get("side_sites", {})
		if side_sites is Dictionary:
			var split_x := int(side_sites.get("split_x", 30))
			var side_id := str(side_sites.get("west" if local_x <= split_x else "east", ""))
			if not side_id.is_empty() and world.get("sites", {}).has(side_id):
				return side_id
	for candidate_id in world.get("sites", {}).keys():
		var site = world.get("sites", {}).get(candidate_id, {})
		if site is Dictionary and str(site.get("layout", "")) == layout_id:
			return str(candidate_id)
	return ""


static func _valid_cell(cell: Dictionary) -> bool:
	return cell is Dictionary and typeof(cell.get("x", null)) == TYPE_INT \
		and typeof(cell.get("y", null)) == TYPE_INT and int(cell.get("x")) >= 0 and int(cell.get("y")) >= 0


static func _valid_position(pos: Dictionary) -> bool:
	return pos is Dictionary and typeof(pos.get("band", null)) == TYPE_INT \
		and float(pos.get("x", INF)) != INF and float(pos.get("y", INF)) != INF \
		and int(pos.get("band")) >= 1 and int(pos.get("band")) <= 6


static func _cell_center(layout: Dictionary, cell: Dictionary, band: int) -> Dictionary:
	var origin: Array = layout.get("origin", [0.0, 0.0])
	var size := float(layout.get("cell_size", CELL_SIZE))
	return {
		"band": band,
		"x": float(origin[0]) + (float(cell.get("x")) + 0.5) * size,
		"y": float(origin[1]) + (float(cell.get("y")) + 0.5) * size,
	}


static func _open_layout_rows(width: int, height: int) -> Array:
	var rows: Array = []
	for y in range(height):
		if y == 0 or y == height - 1:
			rows.append("#".repeat(width))
		else:
			rows.append("#" + ".".repeat(width - 2) + "#")
	return rows


static func _layout(layout_id: String, band: int, rows: Array) -> Dictionary:
	return {
		"id": layout_id,
		"band": band,
		"origin": [0.0, 0.0],
		"cell_size": CELL_SIZE,
		"rows": rows,
		"exits": [],
	}


static func _endpoint(layout_id: String, x: int, y: int) -> Dictionary:
	return {"layout": layout_id, "x": x, "y": y}


static func _exit(exit_id: String, link_id: String, from_cell: Dictionary, to_cell: Dictionary,
		from_site: String, to_site: String, from_direction: String, to_direction: String) -> Dictionary:
	return {
		"id": exit_id,
		"link_id": link_id,
		"from": from_cell,
		"to": to_cell,
		"from_site": from_site,
		"to_site": to_site,
		"dest": to_site,
		"from_direction": from_direction,
		"to_direction": to_direction,
		"entry_direction": to_direction,
		"bidirectional": true,
	}


static func _site(site_id: String, site_name: String, band: int, region_id: String,
		layout: Dictionary, x: int, y: int, camp: bool) -> Dictionary:
	var cell := {"layout": str(layout.get("id", "")), "x": x, "y": y}
	return {
		"id": site_id,
		"name": site_name,
		"band": band,
		"region_id": region_id,
		"pos": _cell_center(layout, cell, band),
		"layout": str(layout.get("id", "")),
		"cell": cell,
		"camp": camp,
	}


static func _link(link_id: String, a: String, b: String, kind: String) -> Dictionary:
	return {
		"id": link_id,
		"a": a,
		"b": b,
		"kind": kind,
		"bidirectional": true,
	}


static func _link_with_cut_points(link_id: String, a: String, b: String, cut_points: Array) -> Dictionary:
	var link := _link(link_id, a, b, "shortcut")
	link["cut_points"] = cut_points
	return link


static func _anchor(anchor_id: String, kind: String, site_id: String,
		layout: Dictionary, x: int, y: int) -> Dictionary:
	var cell := {"layout": str(layout.get("id", "")), "x": x, "y": y}
	return {
		"id": anchor_id,
		"kind": kind,
		"site": site_id,
		"layout": str(layout.get("id", "")),
		"cell": cell,
		"pos": _cell_center(layout, cell, int(layout.get("band", 0))),
	}


static func _link_exists(links: Array, link_id: String) -> bool:
	for link in links:
		if link is Dictionary and str(link.get("id", "")) == link_id:
			return true
	return false


static func _count_links(links: Array, kinds: Array) -> int:
	var count := 0
	for link in links:
		if link is Dictionary and str(link.get("kind", "")) in kinds:
			count += 1
	return count


static func _report(valid: bool, errors: Array, counts: Dictionary = {}) -> Dictionary:
	return {
		"valid": valid,
		"errors": errors,
		"counts": counts,
	}


static func _success(value: Dictionary, patch: Dictionary = {}) -> Dictionary:
	return {
		"ok": true,
		"code": "ok",
		"value": value,
		"patch": patch,
		"events": [],
	}


static func _reject(code: String, errors: Array) -> Dictionary:
	return {
		"ok": false,
		"code": code,
		"value": {},
		"patch": {},
		"events": [],
		"errors": errors,
	}
