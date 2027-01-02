extends SceneTree

const Field = preload("res://app/growth/field/view.gd")
const EPS := 0.01
const WINDOWS := [Vector2i(1280, 800), Vector2i(960, 600)]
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

var checks := 0
var failures := 0
var field := Field.new()
var model := {}
var canvas: Node2D
var output := "user://growth-a6-%d" % OS.get_process_id()


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var capture := "--capture" in OS.get_cmdline_user_args()
	check(field.screen_to_world(Vector2.ZERO, 4).is_empty(), "no projection before presentation")
	check(field.world_to_screen({}) == Vector2.INF, "no invalid world coordinate accepted")
	if capture:
		check(DisplayServer.get_name() != "headless", "captures require a window renderer")
		check(DirAccess.make_dir_recursive_absolute(output) == OK, "create isolated evidence directory")
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		canvas = Node2D.new()
		root.add_child(canvas)
		canvas.draw.connect(func(): field.draw(canvas, model))
	for size: Vector2i in WINDOWS:
		_projection(size)
		_movement(size)
		_crossings(size)
		_terrain(size)
		_bank(size)
		_bridge(size)
		_input(size)
		if capture and failures == 0:
			await _captures(size)
	if canvas:
		print("A6 PNG: ", ProjectSettings.globalize_path(output))
		canvas.queue_free()
		await process_frame
	print("GROWTH_A6 checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


static func _at(x: int, y: int, band := 4) -> Dictionary:
	return {"x": (x + 0.5) * 64, "y": (y + 0.5) * 64, "band": band}


static func _xy(pos: Dictionary) -> Vector2:
	return Vector2(pos.x, pos.y)


static func _actor(id: String, pos: Dictionary) -> Dictionary:
	return {"id": id, "kind": "enemy", "pos": pos}


static func _frame(size: Vector2i, x: int, y: int, band := 4) -> Dictionary:
	var well := {"id": "well_up", "from": {"layout": "ferry4", "x": 5, "y": 3},
		"to": {"layout": "surface3", "x": 5, "y": 3}, "dest": "D3"}
	var anchor := {"id": "anchor_up", "from": {"layout": "ferry4", "x": 54, "y": 3},
		"to": {"layout": "surface3", "x": 55, "y": 4}, "dest": "E3"}
	var ferry := {"id": "ferry4", "band": 4, "origin": [0, 0], "cell_size": 64,
		"rows": ROWS.duplicate(), "exits": [well, anchor]}
	var surface := {"id": "surface3", "band": 3, "origin": [0, 0], "cell_size": 64,
		"rows": [], "exits": [{"id": "well_down", "from": well.to, "to": well.from, "dest": "D4"},
			{"id": "anchor_down", "from": anchor.to, "to": anchor.from, "dest": "E4"}]}
	for i in 15:
		surface.rows.append(".".repeat(61) if i < 4 else "~".repeat(61))
	var river := {"id": "river5", "band": 5, "origin": [0, 0], "cell_size": 64,
		"rows": surface.rows.duplicate(), "exits": []}
	for pair in [["left", 22, 5, "D"], ["right", 37, 55, "E"]]:
		var high := {"layout": "ferry4", "x": pair[1], "y": 13}
		var low := {"layout": "river5", "x": pair[2], "y": 3}
		ferry.exits.append({"id": pair[0] + "_down", "from": high, "to": low, "dest": pair[3] + "5"})
		river.exits.append({"id": pair[0] + "_up", "from": low, "to": high, "dest": pair[3] + "4"})
	var site := ("D" if x < 31 else "E") + str(band)
	return {"viewport": [size.x, size.y], "focus": "field", "time": 1.2,
		"nav": {"site": site, "pos": _at(x, y, band), "last_camp": "D4", "seen": {}, "marks": [], "ropes": {}},
		"sites": {"D3": {"name": "青茅山"}, "D4": {"name": "石林秘洞"},
			"E3": {"name": "黄龙江"}, "E4": {"name": "江底旧渡"}},
		"camps": ["D3", "D4", "E3"], "links": [{"id": "well", "a": "D3", "b": "D4",
			"kind": "vertical", "bidirectional": true}],
		"terrain_view": {"revision": 0, "layouts": {"ferry4": ferry, "surface3": surface, "river5": river}, "edits": {}},
		"water_view": {"gate": "west", "cells": {}, "warnings": []}, "actors": [], "hints": []}


func _projection(size: Vector2i) -> void:
	var frame := _frame(size, 5, 3)
	var vp := Vector2(size)
	var max_world := 0.0
	var max_screen := 0.0
	var count := 0
	for start in [_at(5, 3), _at(54, 3), {"band": 3, "x": -130.125, "y": 400.625}]:
		frame.nav.pos = start
		var shot := field.present(frame)
		check(shot.camera.focus == _xy(start), "no arena clamp at chunk edges")
		check(field.world_to_screen(start) == vp / 2, "foot at optical center")
		for band in range(1, 7):
			for ix in range(-5, 6):
				for iy in range(-5, 6):
					var pos := {"x": start.x + ix * 89.125, "y": start.y + iy * 62.75, "band": band}
					var screen := field.world_to_screen(pos)
					var back := field.screen_to_world(screen, band)
					max_world = maxf(max_world, _xy(back).distance_to(_xy(pos)))
					var edge := vp * Vector2(ix + 5, iy + 5) / 10.0
					var projected := field.world_to_screen(field.screen_to_world(edge, band))
					max_screen = maxf(max_screen, projected.distance_to(edge))
					count += 1
			var far := {"band": band, "x": start.x - 10, "y": start.y + 1850}
			max_world = maxf(max_world, _xy(field.screen_to_world(field.world_to_screen(far), band)).distance_to(_xy(far)))
	check(max_world < EPS and max_screen < EPS, "round-trip error below tolerance")
	print("A6 %dx%d grid_pairs=%d max_world=%.7f max_screen=%.7f tolerance=%.3f" %
		[size.x, size.y, count, max_world, max_screen, EPS])


func _movement(size: Vector2i) -> void:
	var frame := _frame(size, 0, 0)
	frame.terrain_view.layouts = {
		"west": {"id": "west", "origin": [-96, -24], "band": 4, "cell_size": 48, "rows": [".."]},
		"east": {"id": "east", "origin": [0, -24], "band": 4, "cell_size": 48, "rows": ["W."]}}
	frame.previous_pos = {"x": -8.0, "y": 0, "band": 4}
	frame.nav.pos = {"x": 8.0, "y": 0, "band": 4}
	frame.alpha = 0.25
	frame.actors = [_actor("pursuer", {"x": 13, "y": 0, "band": 4})]
	frame.actors[0].previous_pos = {"x": -3, "y": 0, "band": 4}
	var shot := field.present(frame)
	check(shot.player == Vector2(-4, 0) and shot.actors[1].pos.x == 1, "continuous interpolation across zero")
	check(shot.cells["west:1:0"].rect.end.x == shot.cells["east:0:0"].rect.position.x, "adjacent origins align")
	var old_pixel := field.world_to_screen({"x": 24, "y": 0, "band": 4})
	check(field.intent({"kind": "click", "point": old_pixel}, shot).args.cell.layout == "east", "seam click")
	frame.terrain_view.layouts.erase("west")
	shot = field.present(frame)
	check(shot.player == Vector2(-4, 0) and field.world_to_screen({"x": 24, "y": 0, "band": 4}) == old_pixel,
		"unloading a chunk cannot move the camera")
	frame.nav.pos.band = 3
	frame.actors[0].pos.band = 3
	shot = field.present(frame)
	check(shot.player == Vector2(8, 0) and shot.actors[1].pos.x == 13, "cross-band dash discards both old samples")
	var landing := field.screen_to_world(Vector2(size) / 2, 3)
	check(landing.band == frame.nav.pos.band and _xy(landing) == _xy(frame.nav.pos), "aim follows new foot immediately")
	frame.previous_pos = {"x": -500, "y": 200, "band": 3}
	check(field.present(frame).player == Vector2(8, 0), "same-band teleport does not smear")


func _crossings(size: Vector2i) -> void:
	var frame := _frame(size, 5, 3)
	var vp := Vector2(size)
	var previous := _at(5, 3, 3)
	for pair in [[5, 3, 4, "well_up"], [5, 3, 3, "well_down"], [54, 3, 4, "anchor_up"],
			[55, 4, 3, "anchor_down"], [22, 13, 4, "left_down"], [5, 3, 5, "left_up"],
			[37, 13, 4, "right_down"], [55, 3, 5, "right_up"]]:
		var foot := _at(pair[0], pair[1], pair[2])
		frame.nav.pos = foot
		frame.previous_pos = previous
		frame.alpha = 0.1
		var shot := field.present(frame)
		var door := field.intent({"kind": "mouse", "position": vp * 0.5}, shot)
		check(door.get("args", {}).get("exit_id") == pair[3] and door.args.pos == foot, "crossing " + pair[3])
		check(shot.actors[0].screen == vp / 2 and shot.player == _xy(foot), "snapped foot " + pair[3])
		for point in [vp * 0.5, Vector2.ONE, vp - Vector2.ONE]:
			var aim := field.intent({"kind": "aim", "point": point}, shot)
			check(aim.args.pos.band == pair[2] and field.world_to_screen(aim.args.pos).distance_to(point) < EPS,
				"first aim after crossing " + pair[3])
		previous = foot


func _terrain(size: Vector2i) -> void:
	var frame := _frame(size, 27, 6)
	var before := field.present(frame)
	check(before.cells["ferry4:27:3"].symbol == "+" and not before.cells.has("ferry4:54:3"), "cull distant tiles")
	for y in [3, 9]:
		var key := "ferry4:27:%d" % y
		frame.terrain_view.revision += 1
		frame.terrain_view.edits[key] = "."
		var opened := field.present(frame)
		check(opened.cells[key].breach and not opened.cells[key].wet, "breach opens " + key)
		check(is_same(before.cells["ferry4:28:3"], opened.cells["ferry4:28:3"]), "unaffected cell reused")
		frame.water_view.warnings = [{"kind": "gate_change", "bell": true, "wet_line": [key]}]
		var warning := field.present(frame)
		check(not warning.cells[key].wet and warning.cells[key].warning == "gate_change", "wet line precedes water")
		frame.water_view.warnings = []
		frame.water_view.cells[key] = {"wet": true, "depth": 0.4, "charged": true, "frozen": false}
		var live := field.present(frame)
		check(live.cells[key].live and live.cells[key].warning.is_empty(), "electrified opening " + key)
		frame.water_view.cells[key].frozen = true
		var ice := field.present(frame)
		check(ice.cells[key].ice and not ice.cells[key].live and live.cells[key].live, "old frame immutable")
		check(is_same(ice.cells[key], field.present(frame).cells[key]), "repeat identical frame")
	check(before.cells["ferry4:27:3"].symbol == "+", "old frame retains its wall")
	var fresh := field.present(_frame(size, 27, 6))
	check(fresh.cells["ferry4:27:3"] == before.cells["ferry4:27:3"], "revision rollback restores wall and water")
	var secret := _frame(size, 55, 10)
	var s := "ferry4:57:12"
	secret.hints = [{"kind": "cabin", "site": "E4", "text": "沉船舱"}]
	secret.actors = [_actor("hidden", _at(58, 12))]
	secret.water_view.cells[s] = {"wet": true, "charged": true}
	secret.nav.seen.E4 = true
	var hidden := field.present(secret)
	var click := {"kind": "interact", "point": field.world_to_screen(_at(57, 12))}
	check(hidden.cells[s].symbol == "#" and not hidden.cells[s].wet and hidden.hint == "", "no room or hint through wall")
	check(field.intent(click, hidden).is_empty() and hidden.actors.size() == 1, "no hidden target")
	secret.terrain_view.edits["ferry4:55:11"] = "."
	secret.nav.seen[s] = true
	var found := field.present(secret)
	check(found.cells[s].symbol == "S" and found.actors.size() == 2 and found.hint == "沉船舱", "seen cabin restored")
	check(field.intent(click, found).op == "interact", "known cabin can request interaction")
	check(field.present(_frame(size, 55, 10)).cells[s].symbol == "#", "fresh character cannot inherit discovery")
	var over := _frame(size, 57, 12, 3)
	over.terrain_view.bridges = {"surface3:57:12": "temporary"}
	over.actors = [_actor("hidden", _at(57, 12))]
	check(field.present(over).actors.size() == 1, "planks do not reveal a sealed cabin on the other layer")


func _bank(size: Vector2i) -> void:
	# Same observation cell for a sealed middle wall and both independent cuts.
	var tracks := ["ferry4:18:10", "ferry4:19:10", "ferry4:20:10", "ferry4:21:10"]
	for cut in [0, 3, 10]:
		var frame := _frame(size, 22, 10)
		if cut != 0:
			for x in range(27, 34):
				frame.terrain_view.edits["ferry4:%d:%d" % [x, cut]] = "."
		var west := field.present(frame)
		check(west.wheel and not west.tracks and west.wheel_cell == "ferry4:25:10" and west.track_cells.is_empty(),
			"D4 legacy west works independent of cut %d" % cut)
		frame.water_view.gate = "down"
		var down := field.present(frame)
		check(not down.wheel and down.wheel_cell == "" and down.tracks and down.track_cells == tracks,
			"D4 legacy down reveals the dry bank, cut %d" % cut)
		# Deliberately disagree with gate to catch fallback overriding explicit A3 flags.
		frame.water_view.wheel = true
		frame.water_view.tracks = false
		var snapshot := frame.duplicate(true)
		var turning := field.present(frame)
		check(turning.wheel and not turning.tracks and turning.wheel_angle == west.wheel_angle,
			"explicit wheel, same simulation time")
		check(frame == snapshot and turning.cells == down.cells and turning.markers == down.markers,
			"decoration cannot edit the terrain or register a new interaction")
		var click := {"kind": "click", "point": field.world_to_screen(_at(25, 10))}
		var aim := field.intent(click, turning)
		check(aim.get("op") == "aim" and not aim.args.has("actor_id"), "wheel cannot capture clicks")
		frame.time += 0.3
		check(field.present(frame).wheel_angle != turning.wheel_angle, "wheel rotates on the frame clock")
		frame.water_view.wheel = false
		frame.water_view.tracks = true
		frame.water_view.gate = "west"
		var changed := field.present(frame)
		check(changed.tracks and not changed.wheel and changed.track_cells == tracks and turning.wheel,
			"explicit tracks replace wheel without revision change or retroactive edits")
		check(field.intent(click, changed) == aim, "switching water does not change aim")
		frame.water_view.tracks = false
		var off := field.present(frame)
		check(not off.wheel and not off.tracks, "explicit false overrides legacy gate")
	var blocked := _frame(size, 22, 10)
	blocked.terrain_view.edits = {"ferry4:24:10": "#", "ferry4:21:10": "+"}
	check(not field.present(blocked).wheel, "opaque tile hides D4 wheel")
	blocked.water_view.gate = "down"
	check(not field.present(blocked).tracks, "brittle wall hides the entire trail")
	var hidden := _frame(size, 22, 10)
	hidden.water_view.wheel = true
	hidden.water_view.tracks = true
	hidden.focus = "atlas"
	var atlas := field.present(hidden)
	check(not atlas.wheel and not atlas.tracks, "no bank cues in atlas focus")
	hidden.focus = "field"
	hidden.nav.site = "E4"
	var east := field.present(hidden)
	check(not east.wheel and not east.tracks, "no D4 cues at another site")
	hidden.nav.site = "D4"
	hidden.nav.pos = _at(22, 10, 3)
	var above := field.present(hidden)
	check(not above.wheel and not above.tracks, "no cues on another plane")
	hidden.nav.pos = _at(5, 3)
	var well := field.present(hidden)
	check(not well.wheel and not well.tracks, "no offscreen wheel or trail at W")


func _bridge_frame(size: Vector2i) -> Dictionary:
	var frame := _frame(size, 40, 4, 3)
	frame.terrain_view.bridges = {}
	for x in range(39, 45):
		frame.terrain_view.bridges["surface3:%d:4" % x] = "temporary"
	var top := _at(42, 4, 3)
	top.y += 28.0
	field.present(frame)
	var under := field.screen_to_world(field.world_to_screen(top), 4)
	frame.actors = [_actor("below", under), _actor("deck", top), _actor("outside", _at(43, 3)),
		_actor("channel", _at(43, 4)), _actor("deep", _at(42, 4, 5))]
	return frame


func _bridge(size: Vector2i) -> void:
	var frame := _bridge_frame(size)
	var shot := field.present(frame)
	var point := field.world_to_screen(frame.actors[1].pos)
	check(point.distance_to(field.world_to_screen(frame.actors[0].pos)) < EPS, "two targets at one pixel")
	check(shot.actors.size() == 4 and shot.bridges.size() == 6, "only visible adjacent-band actors under planks")
	check(not shot.actors[1].local and shot.actors[2].local, "bridge visibility and aim eligibility separate")
	var order: Array = shot.objects.map(func(item): return item.id)
	check(order.find("below") < order.find("surface3:42:4") and order.find("surface3:42:4") < order.find("deck"),
		"lower actor then solid planks then upper actor")
	var selected := field.intent({"kind": "click", "point": point}, shot)
	check(selected.args.actor_id == "deck" and selected.args.pos.band == 3, "deck selected from above")
	var ghost := field.world_to_screen(frame.actors[3].pos)
	check(field.intent({"kind": "click", "point": ghost}, shot).is_empty(), "foreign-only hit cannot attack")
	frame.previous_pos = frame.nav.pos
	frame.nav.pos = _at(40, 4)
	frame.alpha = 0.0
	var below := field.present(frame)
	point = field.world_to_screen(frame.actors[0].pos)
	selected = field.intent({"kind": "tap", "point": point}, below)
	check(selected.args.actor_id == "below" and selected.args.pos.band == 4, "channel selected from below")
	check(field.intent({"kind": "click", "point": point}, shot).is_empty(), "old camera cannot handle new input")
	frame.terrain_view.bridges["surface3:42:4"] = "crust"
	check(field.present(frame).actors.size() == below.actors.size() - 1, "solid crust cuts off upper target")


func _input(size: Vector2i) -> void:
	var frame := _frame(size, 5, 3)
	var original := frame.duplicate(true)
	var shot := field.present(frame)
	var vp := Vector2(size)
	var click := {"kind": "click", "point": vp / 2}
	var hit := field.intent(click, shot)
	check(hit == {"target": "X", "op": "interact", "args": {"exit_id": "well_up",
		"pos": {"x": 352.0, "y": 224.0, "band": 4}, "cell": {"layout": "ferry4", "x": 5, "y": 3}}},
		"well uses cell center and actual exit id")
	check(hit == field.intent({"kind": "tap", "point": [size.x * 0.5, size.y * 0.5]}, shot), "tap = click")
	check(hit == field.intent({"kind": "touch", "position": vp / 2, "index": 0}, shot), "normalized primary touch")
	for point in [Vector2.ZERO, vp - Vector2.ONE * 0.01, Vector2(0, vp.y - 1), Vector2(vp.x - 1, 0)]:
		var aim := field.intent({"kind": "aim", "point": point}, shot)
		check(aim.target == "X" and aim.op == "aim" and aim.args.pos.band == 4, "inside edge aims on foot band")
	for point in [Vector2(-0.01, 0), Vector2(0, -1), Vector2(vp.x, 0), Vector2(0, vp.y), Vector2.INF, [1]]:
		check(field.intent({"kind": "click", "point": point}, shot).is_empty(), "reject outside/malformed input")
	for event in [{}, {"kind": "cancel"}, {"kind": "click", "point": vp / 2, "pressed": false},
			{"kind": "click", "point": vp / 2, "handled": true}, {"kind": "tap", "focus": "modal", "point": vp / 2},
			{"kind": "touch", "index": 1, "point": vp / 2}, {"kind": "touch", "canceled": true, "point": vp / 2},
			{"kind": "click", "button_index": MOUSE_BUTTON_RIGHT, "point": vp / 2},
			{"kind": "mouse", "device": InputEvent.DEVICE_ID_EMULATION, "point": vp / 2}]:
		check(field.intent(event, shot).is_empty(), "ignore canceled or consumed input")
	for focus in ["atlas", "modal"]:
		frame.focus = focus
		check(field.intent(click, field.present(frame)).is_empty(), "no passthrough " + focus)
	frame.focus = "field"
	check(hit == field.intent(click, field.present(frame)) and original == frame, "focus restored, frame not mutated")
	var anchor := _frame(size, 54, 3)
	anchor.actors = [{"id": "bolt", "kind": "projectile", "pos": anchor.nav.pos}]
	shot = field.present(anchor)
	check(field.intent(click, shot).args.exit_id == "anchor_up", "projectile cannot steal interaction")
	check(field.intent({"kind": "click", "point": vp / 2 - Vector2(0, 100)}, shot).args.exit_id == "anchor_up",
		"clicking the raised fluke selects the landing")
	check(field.intent(click, field.present(_frame(size, 55, 4, 3))).args.exit_id == "anchor_down", "surface anchor")
	check(field.screen_to_world(Vector2.ZERO, 7).is_empty(), "invalid altitude rejected")
	check(field.present({"nav": frame.nav, "viewport": [0, 0]}).is_empty(), "invalid window rejected")
	frame.nav.pos = {"band": 4, "x": NAN, "y": 0}
	check(field.present(frame).is_empty(), "invalid player rejected")
	check(field.present({}).is_empty() and field.intent(click, shot).is_empty(), "invalid frame clears input")


func _render(frame: Dictionary, tag: String) -> Image:
	var snapshot := frame.duplicate(true)
	model = field.present(frame)
	canvas.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.get_size() == root.size and image.get_size() == Vector2i(frame.viewport[0], frame.viewport[1]),
		"native window dimensions " + tag)
	check(frame == snapshot, "draw cannot write back " + tag)
	if not tag.is_empty():
		var path := "%s/%d-%s.png" % [output, root.size.x, tag]
		check(image.save_png(path) == OK, "capture " + tag)
	return image


func _captures(size: Vector2i) -> void:
	root.size = size
	await process_frame
	await process_frame
	check(root.size == size, "real window " + str(size))
	var well := _frame(size, 9, 4)
	well.hints = [{"kind": "petal", "site": "D4", "text": "月兰花瓣从井口飘落。"}]
	well.actors = [_actor("monkey", _at(12, 4))]
	var first := await _render(well, "well")
	check(first.get_data() == (await _render(well, "")).get_data(), "redraw at the same time is stable")
	well.time += 0.55
	check(first.get_data() != (await _render(well, "")).get_data(), "petals move with time")
	var wall := _frame(size, 29, 3)
	wall.nav.pos = _at(26, 3)
	var closed := await _render(wall, "wall")
	for x in range(27, 34):
		wall.terrain_view.edits["ferry4:%d:3" % x] = "."
	wall.terrain_view.revision = 1
	var opened := await _render(wall, "breach")
	var hole := Rect2i(Vector2i(field.world_to_screen(_at(28, 3))) - Vector2i(14, 14), Vector2i(28, 28))
	check(closed.get_region(hole).get_data() != opened.get_region(hole).get_data(), "projected breach changes pixels")
	var ferry := _frame(size, 52, 4)
	ferry.hints = [{"kind": "anchor", "site": "E4", "text": "水面下，半截断锚轻轻摆动。"}]
	var anchor := await _render(ferry, "ferry")
	ferry.time += 1.15
	check(anchor.get_data() != (await _render(ferry, "")).get_data(), "broken anchor swings")
	await _render(_frame(size, 52, 4, 3), "sail")
	var gate := _frame(size, 44, 9)
	gate.water_view.warnings = [{"kind": "gate_change", "bell": true, "wet_line": ["ferry4:42:8", "ferry4:43:8"]}]
	for x in range(40, 44):
		gate.water_view.cells["ferry4:%d:8" % x] = {"wet": false}
	var warning := await _render(gate, "rise-before")
	gate.water_view.gate = "down"
	gate.water_view.warnings = []
	for x in range(40, 44):
		gate.water_view.cells["ferry4:%d:8" % x] = {"wet": true, "depth": 2, "frozen": x == 42, "charged": x < 42}
	var risen := await _render(gate, "rise-after")
	var water := Rect2i(Vector2i(field.world_to_screen(_at(42, 8))) - Vector2i(12, 12), Vector2i(24, 24))
	check(warning.get_region(water).get_data() != risen.get_region(water).get_data(), "wet line becomes ice")
	await _capture_bank(size)
	var bridge := _bridge_frame(size)
	var deck := await _render(bridge, "bridge")
	bridge.actors.remove_at(3)
	check(deck.get_data() != (await _render(bridge, "")).get_data(), "channel actor actually visible")
	bridge.nav.pos = _at(40, 4)
	await _render(bridge, "channel")
	var secret := _frame(size, 54, 10)
	secret.actors = [_actor("cargo", _at(58, 12))]
	var concealed := await _render(secret, "cabin-closed")
	secret.actors.clear()
	check(concealed.get_data() == (await _render(secret, "")).get_data(), "no hidden actor pixels behind the wall")
	secret.nav.seen["ferry4:57:12"] = true
	for x in range(51, 56):
		secret.terrain_view.edits["ferry4:%d:11" % x] = "."
	var cabin := await _render(secret, "cabin-open")
	var room := Rect2i(Vector2i(field.world_to_screen(_at(57, 12))) - Vector2i(10, 10), Vector2i(20, 20))
	check(concealed.get_region(room).get_data() != cabin.get_region(room).get_data(), "discovered cabin displays at S")
	await _stretch(size)


func _capture_bank(size: Vector2i) -> void:
	var frame := _frame(size, 22, 10)
	frame.water_view.wheel = true
	frame.water_view.tracks = false
	var west := await _render(frame, "d4-west")
	# The upper spokes project onto dry ground. Comparing there excludes
	# both the animated water surface and the spray below the axle.
	var spoke := Vector2i(model.camera.project(_xy(_at(25, 10)), 42.0))
	var wheel_roi := Rect2i(spoke - Vector2i(20, 9), Vector2i(40, 18))
	var bank := Vector2i(field.world_to_screen(_at(20, 10)))
	var track_roi := Rect2i(bank - Vector2i(30, 18), Vector2i(60, 36))
	frame.time += 0.3
	var turned := await _render(frame, "d4-west-turn")
	check(west.get_region(wheel_roi).get_data() != turned.get_region(wheel_roi).get_data(),
		"upper spokes actually rotate at D4")
	frame.water_view.gate = "down"
	frame.water_view.wheel = false
	frame.water_view.tracks = true
	var down := await _render(frame, "d4-down")
	frame.water_view.tracks = false
	var bare := await _render(frame, "")
	check(turned.get_region(wheel_roi).get_data() != bare.get_region(wheel_roi).get_data()
		and down.get_region(wheel_roi).get_data() == bare.get_region(wheel_roi).get_data(),
		"down removes the waterwheel")
	check(down.get_region(track_roi).get_data() != bare.get_region(track_roi).get_data()
		and turned.get_region(track_roi).get_data() == bare.get_region(track_roi).get_data(),
		"only down adds visible prints to the dry bank")


func _stretch(size: Vector2i) -> void:
	# Also reproduce project.godot's canvas_items / keep, where the smaller
	# physical window still presents a 1280x800 logical field.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size = WINDOWS[0]
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	await process_frame
	var frame := _frame(WINDOWS[0], 52, 4)
	model = field.present(frame)
	canvas.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var transform := root.get_final_transform()
	var screen := field.world_to_screen(_at(54, 3))
	var pixel := (transform * screen).round()
	var event := {"kind": "touch", "position": transform.affine_inverse() * pixel}
	var hit := field.intent(event, model)
	check(root.size == size and canvas.get_viewport_rect().size == Vector2(WINDOWS[0]), "physical vs logical viewport")
	check(is_equal_approx(transform.get_scale().x, float(size.x) / WINDOWS[0].x), "window stretch ratio")
	check(hit.get("args", {}).get("exit_id") == "anchor_up" and hit.args.pos == _at(54, 3), "scaled input hits anchor")
	var image := root.get_texture().get_image()
	check(image.get_size() == size and image.save_png("%s/%d-stretched.png" % [output, size.x]) == OK,
		"project stretch capture")
	print("A6 stretch physical=", size, " logical=", canvas.get_viewport_rect().size, " scale=", transform.get_scale())
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
