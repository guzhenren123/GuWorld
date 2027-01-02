# Q11, recorded with Godot --write-movie. Both routes begin with fresh slots.
# Title and hub setup use keys. All movement in the touch field route uses
# viewport ScreenTouch/ScreenDrag. Never dispatch movement or a door intent.
extends "res://tests/growth_rooms_acceptance/qd_input.gd"

var finger := false
var mode := ""
var ticks := 0
var trace_file: FileAccess
const STICK := Vector2(460, 612)
var raw_frames := "--native-frames" in OS.get_cmdline_user_args()
var sample := 0


func _render(count := 1) -> void:
	for i in count:
		desk.queue_redraw()
		await RenderingServer.frame_post_draw
		# Movie Maker uses the project's initial 1280x800 video header even
		# after a window resize. Capture the actual drawn viewport separately.
		if raw_frames:
			var frame := root.get_texture().get_image()
			var size := Vector2i(960, 600) if small_window else Vector2i(VP)
			check(frame.get_size() == size and frame.save_png(folder + "frames/%04d.png" % sample) == OK,
				"native frame %d" % sample)
			sample += 1


func _mark(label: String, focus := "field") -> void:
	await _render(2)
	var image := root.get_texture().get_image()
	var size := Vector2i(960, 600) if small_window else Vector2i(1280, 800)
	check(ctrl.focus == focus and image.get_size() == size
		and image.save_png(folder + mode + "-" + label + ".png") == OK, mode + " " + label)
	var active := []
	var hits: Array = ctrl.atlas_model.hits if focus == "atlas" else desk.buttons
	for h in hits:
		if not h.get("enabled", true):
			continue
		var r: Rect2 = h.rect
		check(Rect2(Vector2.ZERO, VP).encloses(r), "onscreen " + h.action)
		active.append([h.action, str(r)])
	check(not active.is_empty(), "clickable " + label)
	print("QD FRAME ", Engine.get_frames_drawn(), " ", mode, " ", label, " t=", ticks, " sample=", sample - 1, " hits=", active)
	await _render(5)


func _press(p: Vector2, down: bool) -> void:
	if finger:
		_touch(p, down)
	else:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		_screen_input(event, p)


func _click_ui(action: String) -> void:
	var point := _hit_point(action)
	print("QD INPUT ", mode, " ", action, " physical=", (root.get_final_transform() * point).round())
	_press(point, true)
	_press(point, false)


func _drive(dir: Vector2, down: bool) -> void:
	if finger:
		if down:
			_touch(STICK, true, 2)
			_drag(STICK + dir * 84, 2)
			check(desk.touch_controls.move_touch_id == 2 and desk.touch_controls.move_vec.is_equal_approx(dir),
				"held touch vector " + str(dir))
		else:
			_touch(STICK + dir * 84, false, 2)
			check(desk.touch_controls.move_vec.is_zero_approx() and not desk.touch_controls.aim_held, "release")
	else:
		_physical(_move_key(dir), down)
		check(Input.is_key_pressed(_move_key(dir)) == down, "physical " + str(dir))


func _step(direction: Vector2) -> bool:
	var prev: int = ctrl.session.state.meta.tick
	desk._physics_process(Session.Tick.DT)
	var s: Dictionary = ctrl.session.state
	ticks = s.meta.tick
	trace_file.store_line("%s,%d,%d,%d,%d,%.5f,%.5f,%s,%s,%d,%d" % [mode, Engine.get_frames_drawn(), ticks,
		direction.x, direction.y, s.nav.pos.x, s.nav.pos.y, ctrl.focus, s.combat.status, s.rooms.revision, ctrl.session.revision])
	return check(ctrl.focus == "field" and ticks == prev + 1, "one physics tick")


func _walk_dir(direction: Vector2, target: Vector2) -> bool:
	_drive(direction, true)
	var arrived := false
	for i in 200:
		if not _step(direction):
			break
		var s: Dictionary = ctrl.session.state
		if not check(s.rooms.revision == 0 and s.combat.status == "idle", "no early encounter"):
			break
		if i % 4 == 3:
			await _render()
		if Vector2(s.nav.pos.x, s.nav.pos.y).distance_to(target) < 3.0:
			arrived = true
			break
	_drive(direction, false)
	return check(arrived, "arrived near " + str(target))


func _map() -> void:
	var s: Dictionary = ctrl.session.state
	var m := Frame.build(s, VP, "atlas")
	var visible := 0
	var leaks := []
	for layout in m.terrain_view.layouts.values():
		for y in layout.rows.size():
			for x in layout.rows[y].length():
				if layout.rows[y][x] == " ":
					continue
				visible += 1
				var key := "%s:%d:%d" % [layout.id, x, y]
				if s.nav.seen.get(key) != true:
					leaks.append(key)
	for overlay in [m.terrain_view.edits, m.terrain_view.bridges, m.terrain_view.get("notes", {}), m.water_view.cells]:
		for key in overlay:
			if s.nav.seen.get(key) != true:
				leaks.append(key)
	check(visible > 0 and leaks.is_empty() and not m.has("room") and not m.has("battle")
		and not m.terrain_view.has("gates") and m.actors.is_empty(), "no unseen land, overlays, encounters or doors")
	for model in [m, ctrl.atlas_model]:
		var text := str(model)
		check(not "spawn_cells" in text and not "c1.r" in text and not "首领" in text, "no room identifiers or future boss")
	print("QD ATLAS ", mode, " visible=", visible, " leaks=", leaks, " camps=", m.camps)


func _menus() -> bool:
	var game: Session = ctrl.session
	var before := game._character(game.state).duplicate(true)
	var door: Vector2 = ctrl.field.world_to_screen(F.center(F.cell(13, 12)))
	if not check(ctrl.model.room.interactable_gate_id == F.FIRST + ":gate" and ctrl.model.hint == FIRST_OFFER, "first door outside"):
		return false
	_press(door, true)
	_press(door, false)
	await _mark("door-preview")
	_click_ui("growth_book")
	await _mark("inventory", "book")
	_click_ui("exp_close")
	await _render(2)
	_click_ui("growth_atlas")
	await _mark("atlas", "atlas")
	_map()
	_click_ui("close")
	await _render(2)
	# Keep one pointer on the gate across both transitions. Release it on
	# the original marker only after leaving pause. The original press is stale.
	if finger:
		_touch(door, true, 3)
		check(ctrl._marker_taps.has(3), "finger on marker")
		_click_ui("growth_back")
	else:
		_press(door, true)
		_key(KEY_ESCAPE)
	await _mark("paused", "pause")
	_click_ui("growth_back")
	if finger:
		_touch(door, false, 3)
	else:
		_press(door, false)
	if not check(ctrl.focus == "field" and game._character(game.state) == before and ctrl._field_taps.is_empty()
			and ctrl._marker_taps.is_empty() and ctrl._aim.is_empty() and not ctrl._held, "no stale click, purchase or door command"):
		return false
	for i in 12:
		if not _step(Vector2.ZERO):
			return false
		if i % 4 == 3:
			await _render()
	await _mark("closed")
	print("QD MENUS ", mode, " disk=", game.revision, " rooms=", game.state.rooms, " idle_contact=", game.state.nav.pos)
	return check(game.revision == 0 and game.state.rooms == before.rooms and game.state.nav.pos == before.nav.pos
		and game.state.combat.status == "idle" and game.state.journal.commands == before.journal.commands, "closed +12 no entry")


func _route(use_touch: bool) -> bool:
	finger = use_touch
	mode = "touch" if finger else "keyboard"
	ticks = 0
	desk.touch_controls.set_mode("on" if finger else "off")
	ctrl.save_root = folder + mode + "/"
	desk.seed_value = 0
	if not desk.hub.active:
		_key(KEY_E)
	var hub = desk.hub.hub_sim
	var up := false
	_physical(KEY_D, true)
	for i in 240:
		if hub.near_station.get("id") == "portal_dungeon":
			break
		if up != (hub.sim.player_pos.y > 315):
			up = not up
			_physical(KEY_W, up)
		desk._physics_process(Session.Tick.DT)
		if i % 4 == 3:
			await _render()
	_physical(KEY_W, false)
	_physical(KEY_D, false)
	_key(KEY_F)
	if not check(desk.hub.modal == "portal_dungeon", "walk to portal"):
		return false
	desk._act("hub_dg_arena:qingmao")
	desk._act("hub_diff:standard")
	_key(KEY_E)
	if not check(ctrl.focus == "slots" and ctrl.characters.is_empty(), mode + " fresh"):
		return false
	await _mark("slots", "slots")
	if finger:
		_click_ui("growth_create")
	else:
		_key(KEY_ENTER)
	var game: Session = ctrl.session
	if not check(ctrl.focus == "field" and game.state.meta.seed == 0 and game.state.meta.generator_version == 2
			and game.state.meta.start_arena_id == "qingmao" and game.state.actor.difficulty_id == "standard"
			and ctrl.model.hint == FIRST_HINT and game.state.nav.pos == F.center(F.cell(5, 3)), "D3 default"):
		return false
	await _mark("well")
	if not await _walk_dir(Vector2.RIGHT, Vector2(928, 224)):
		return false
	await _mark("turn")
	if not await _walk_dir(Vector2.DOWN, Vector2(928, 800)):
		return false
	await _mark("before")
	if not await _menus():
		return false
	var n: int = game.state.journal.commands.size()
	_drive(Vector2.LEFT, true)
	for i in 12:
		if not _step(Vector2.LEFT) or game.state.rooms.revision != 0:
			break
		if i % 4 == 3:
			await _render()
	_drive(Vector2.LEFT, false)
	await _mark("entered")
	var s := game.state
	if not check(game.revision == 1 and s.rooms.attempts == {F.FIRST: 1} and s.journal.commands.size() == n + 1
			and s.nav.pos == F.center(F.cell(12, 12)) and s.combat.status == "active" and s.combat.entities.size() == 4
			and s.combat.spawn.left == 6 and s.combat.elapsed == 0 and s.rooms.picked == F.FIRST, "one genuine threshold"):
		return false
	for i in 48:
		if not _step(Vector2.ZERO):
			return false
		if i % 4 == 3:
			await _render()
	await _mark("battle")
	print("QD ENTRY ", mode, " seed=0 room=", game.state.combat.encounter_id,
		" entry=", s.nav.pos, " disk=", game.revision, " t=", ticks, " 48 battle frames")
	check(game.state.rooms == s.rooms and game.revision == 1, "no extra entry")
	_click_ui("growth_back")
	await _render(3)
	_click_ui("growth_hub")
	return check(desk.hub.active and not ctrl.active, "save and leave " + mode)


func _run() -> void:
	folder = "user://qd-movie/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	if raw_frames:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder + "frames/"))
	trace_file = FileAccess.open(folder + "input.csv", FileAccess.WRITE)
	trace_file.store_line("device,draw,tick,dx,dy,x,y,focus,battle,rooms,disk")
	desk = Main.instantiate()
	ctrl = desk.growth
	root.add_child(desk)
	desk.set_physics_process(false)
	desk.bgm_player.enabled = false
	desk.combat_audio.enabled = false
	desk.transitions_enabled = false
	desk.transition.enabled = false
	defs = desk.brotato.defs
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(960, 600) if small_window else Vector2i(VP)
	root.focus_exited.connect(_resume_after_blur)
	await _render(3)
	print("QD MOVIE window=", root.size, " logical=", desk.vp_size(), " scale=", root.get_final_transform().get_scale())
	check(capture and desk.vp_size() == VP and (root.get_final_transform() * VP).is_equal_approx(Vector2(root.size)), "window scale")
	if check(await _route(false), "keyboard route"):
		check(await _route(true), "touch route")
	trace_file.close()
	if raw_frames:
		check(sample >= 350, "complete native frame sequence")
		print("QD NATIVE FRAMES ", sample)
	root.focus_exited.disconnect(_resume_after_blur)
	desk.free()
	await process_frame
	print("QD_MOVIE checks=%d failures=%d" % [checks, failures])
	quit(int(failures != 0))
