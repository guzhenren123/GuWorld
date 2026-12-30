extends SceneTree

const DisplaySettings = preload("res://app/display_settings.gd")
const WILD = preload("res://rules/brotato/wild_gu.gd")

var failures := 0
var checks := 0
var save_path := "user://android_mobile_test.v1"


func check(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _touch(index: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed
	return ev


func _drag(index: int, pos: Vector2) -> InputEventScreenDrag:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	return ev


func _find_buttons(desk, action: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b in desk.buttons:
		if str(b.get("action", "")) == action:
			out.append(b)
	return out


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene := load("res://app/main.tscn") as PackedScene
	var desk = scene.instantiate()
	desk.save_path = save_path
	root.add_child(desk)
	await process_frame

	var bt = desk.brotato
	var tc = desk.touch_controls

	# 1. Resource & font fallback checks
	check(bt.th.font("body") != null and bt.th.font("bold") != null, "Themes fonts load cleanly")
	check(bt.th.ui_tex("cinnabar_seal") != null, "App icon / cinnabar_seal texture loads")
	for path in [desk.art.COVER, desk.art.CULTIVATION, desk.art.SOUTH, desk.art.NORTH, desk.art.JOURNEY, "res://art/mod/hub/courtyard.png"]:
		var tex: Texture2D = desk.art._texture(path)
		check(tex != null and tex.get_width() > 0 and tex.get_height() > 0, "Scenery loads: " + path)
	for arena in bt.catalog.arenas:
		check(desk.art.VISTAS.has(arena.id) and desk.art.VISTAS[arena.id] < desk.art.LANDSCAPES.size() * 4,
			"Arena has a selectable vista: " + str(arena.id))
	check(desk.bgm_player.has_dedicated_track("qingmao"), "BGM track qingmao is detectable")
	check(desk.bgm_player._load_stream("qingmao") != null, "BGM stream qingmao loads")
	check(desk.display.is_mobile() == (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")),
		"DisplaySettings.is_mobile matches platform features")

	# 2. Back request closes settings & navigates setup -> title
	desk._act("bt_open")
	await process_frame
	check(bt.phase_tag() == "setup", "entered setup screen")
	desk._act("open_settings")
	await process_frame
	check(bt.tut_ui.settings_open, "settings opened")
	desk._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not bt.tut_ui.settings_open and bt.phase_tag() == "setup", "back closes settings first")
	desk._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(bt.phase_tag() == "none", "back leaves setup to title")

	# 3. Start wave with touch controls enabled
	desk._act("set_touch_mode:on")
	check(tc.is_active() and bt.touch_ui_active, "set_touch_mode:on activates touch UI")
	bt.start_new_run(0, 0, 0, 42)
	desk.paused = false
	if bt.phase_tag() == "awaken":
		bt.on_action("awk_confirm")
	await process_frame
	desk.queue_redraw()
	await process_frame

	# Verify touch HUD layout (pause button top-right, vitals/stone top-left, no overlap)
	var pause_btns := _find_buttons(desk, "pause")
	var stone_btns := _find_buttons(desk, "hud_stone")
	var dash_btns := _find_buttons(desk, "hud_dash")
	var def_btns := _find_buttons(desk, "hud_defense_gu")
	var div_btns := _find_buttons(desk, "hud_divine")
	check(not pause_btns.is_empty(), "touch HUD exposes pause button")
	check(not stone_btns.is_empty() and (stone_btns[0]["rect"] as Rect2).get_center().y < 140.0,
		"touch HUD moves hud_stone to top-left")
	check(not dash_btns.is_empty() and not def_btns.is_empty() and not div_btns.is_empty(),
		"touch HUD exposes dash, defense, and divine buttons")
	if not dash_btns.is_empty() and not div_btns.is_empty():
		var r_dash: Rect2 = dash_btns[0]["rect"]
		var r_div: Rect2 = div_btns[0]["rect"]
		check(not r_dash.intersects(r_div), "touch skill buttons do not overlap (dash vs divine)")
	if not pause_btns.is_empty():
		var r_pause: Rect2 = pause_btns[0]["rect"]
		check(r_pause.position.x > desk.vp_size().x * 0.75 and r_pause.position.y < 80.0,
			"pause button sits in top-right corner")

	# 4. Virtual joystick deadzone, normalized drag, and release
	var origin := Vector2(180.0, 620.0)
	desk._input(_touch(0, origin, true))
	check(tc.move_touch_id == 0 and tc.move_vec == Vector2.ZERO, "joystick engages on left press with zero vec")
	desk._input(_drag(0, origin + Vector2(5.0, 0.0)))
	check(tc.move_vec == Vector2.ZERO, "joystick respects deadzone")
	desk._input(_drag(0, origin + Vector2(120.0, 0.0)))
	check(tc.move_vec.length() <= 1.001 and tc.move_vec.x > 0.99, "joystick clamps and normalizes direction")

	# 5. Emulated mouse events must be swallowed during active battle touch mode
	var emu := InputEventMouseButton.new()
	emu.device = InputEvent.DEVICE_ID_EMULATION
	emu.button_index = MOUSE_BUTTON_LEFT
	emu.pressed = true
	emu.position = Vector2(640.0, 400.0)
	check(tc.handle_event(emu, desk, bt), "emulated mouse press is blocked in touch battle mode")

	# 6. Multi-touch concurrency: right-hand skill tap & aim drag while left joystick stays held
	var aim_pos := Vector2(920.0, 360.0)
	desk._input(_touch(1, aim_pos, true))
	check(tc.move_touch_id == 0 and tc.aim_touch_id == 1 and tc.aim_held,
		"right screen touch starts independent aim while joystick held")
	desk._input(_drag(1, aim_pos + Vector2(40.0, -20.0)))
	check(tc.aim_pos == aim_pos + Vector2(40.0, -20.0), "aim drag updates aim position")
	desk._input(_touch(1, aim_pos + Vector2(40.0, -20.0), false))
	check(not tc.aim_held and tc.aim_touch_id == -1 and tc.move_touch_id == 0,
		"releasing aim does not disturb joystick")

	if not dash_btns.is_empty():
		var dash_center: Vector2 = (dash_btns[0]["rect"] as Rect2).get_center()
		desk._input(_touch(2, dash_center, true))
		check(bt.pending_dash and tc.move_touch_id == 0, "right-hand dash tap triggers while joystick held")
		desk._input(_touch(2, dash_center, false))
		desk.queue_redraw()
		await process_frame
	if not def_btns.is_empty():
		var def_center: Vector2 = (def_btns[0]["rect"] as Rect2).get_center()
		desk._input(_touch(3, def_center, true))
		check(tc.move_touch_id == 0, "defense button tap leaves joystick held")
		desk._input(_touch(3, def_center, false))
		desk.queue_redraw()
		await process_frame

	# Release joystick
	desk._input(_touch(0, origin + Vector2(120.0, 0.0), false))
	check(tc.move_touch_id == -1 and tc.move_vec == Vector2.ZERO, "releasing joystick resets move_vec")

	# 7. Wild Gu thumb button appears on the right when fleeing Gu is in range
	var wild_ids: Array = ["weapon_ri_thunder_shield", "item_ri_lightning_wing_gu"]
	var hunt: Dictionary = bt.sim.event_state.get("wild_gu", {})
	if hunt.has("ids") and not (hunt["ids"] as Array).is_empty():
		wild_ids = hunt["ids"]
	hunt["host"] = -1
	hunt["ids"] = wild_ids
	hunt["left"] = 6.0
	hunt["target"] = -1
	hunt["progress"] = 0.0
	hunt["fleeing"] = [
		{"id": str(wild_ids[0]), "pos": bt.sim.player_pos + Vector2(32.0, 0.0), "dir": Vector2.RIGHT},
		{"id": str(wild_ids[1]), "pos": bt.sim.player_pos + Vector2(-220.0, 0.0), "dir": Vector2.LEFT},
	]
	bt.sim.event_state["wild_gu"] = hunt
	desk.queue_redraw()
	await process_frame
	var wild_btns := _find_buttons(desk, "hud_wild_gu")
	var has_right_thumb := false
	for wb in wild_btns:
		var wr: Rect2 = wb["rect"]
		if wr.get_center().x > desk.vp_size().x * 0.75:
			has_right_thumb = true
			break
	check(has_right_thumb, "touch HUD shows right-side thumb wild Gu refine button when in range")

	# 8. Pause via touch button & back request toggle
	desk.queue_redraw()
	await process_frame
	pause_btns = _find_buttons(desk, "pause")
	check(not pause_btns.is_empty(), "pause button present before tap")
	if not pause_btns.is_empty():
		var p_center: Vector2 = (pause_btns[0]["rect"] as Rect2).get_center()
		desk._input(_touch(4, p_center, true))
		check(desk.paused, "touch pause button pauses battle")
		desk._input(_touch(4, p_center, false))
	desk._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not desk.paused, "back request resumes paused battle")
	desk._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(desk.paused, "back request pauses active battle")

	# 9. Application paused autosaves & pauses
	desk.paused = false
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
	desk._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(desk.paused and FileAccess.file_exists(save_path),
		"NOTIFICATION_APPLICATION_PAUSED pauses and saves active run")
	var reload_ok: bool = bt.load_run(save_path)
	check(reload_ok and bt.phase_tag() == "wave", "autosaved wave reloads cleanly")

	# Clean up test artifacts
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
	desk._act("set_touch_mode:auto")

	# 10. Performance optimizations verification
	var cam = load("res://app/depth_camera.gd").new()
	cam.begin_frame(Vector2(1280, 800), Rect2(0, 0, 2220, 1410), Vector2(1110, 705), Vector2.ZERO, true)
	var circle_pts: PackedVector2Array = cam.project_ground_circle(Vector2(1110, 705), 100.0, 36)
	var max_circle_err := 0.0
	for ci in range(36):
		var a := TAU * float(ci) / 36.0
		var ref_pt: Vector2 = cam.project(Vector2(1110, 705) + Vector2(cos(a), sin(a)) * 100.0, 0.0)
		max_circle_err = maxf(max_circle_err, circle_pts[ci].distance_to(ref_pt))
	check(max_circle_err < 0.0001, "DepthCamera unit circle LUT matches exact trig (err=%.6f)" % max_circle_err)

	# Mobile render mode config persistence
	var prev_rm: String = desk.display.mobile_render_mode
	desk._act("disp_mobile_render:native")
	check(desk.display.mobile_render_mode == "native", "disp_mobile_render switches to native")
	var rm_cfg := ConfigFile.new()
	desk.display.save_to(rm_cfg)
	var rm_reload = load("res://app/display_settings.gd").new()
	rm_reload.load_from(rm_cfg)
	check(rm_reload.mobile_render_mode == "native", "mobile_render_mode persists in ConfigFile")
	desk._act("disp_mobile_render:" + prev_rm)

	# Arena texture trimming & BGM stream eviction
	desk.art.textures["res://art/mod/arenas/ink/qingmao.png"] = null
	desk.art.textures["res://art/mod/arenas/ink/white_bone.png"] = null
	var keep_arenas: Array[String] = ["res://art/mod/arenas/ink/qingmao.png"]
	var trimmed: int = desk.art.trim_arena_textures(keep_arenas)
	check(trimmed >= 1 and desk.art.textures.has("res://art/mod/arenas/ink/qingmao.png")
		and not desk.art.textures.has("res://art/mod/arenas/ink/white_bone.png"),
		"Paint.trim_arena_textures removes unused arenas and keeps active")

	desk.bgm_player.evict_unused_streams = true
	desk.bgm_player._stream_cache["qingmao"] = AudioStreamMP3.new()
	desk.bgm_player._stream_cache["huanglong"] = AudioStreamMP3.new()
	desk.bgm_player.current_track = "qingmao"
	desk.bgm_player._evict_inactive_streams()
	check(desk.bgm_player._stream_cache.has("qingmao") and not desk.bgm_player._stream_cache.has("huanglong"),
		"BgmPlayer evicts inactive cached MP3 streams")
	desk.bgm_player._stream_cache.erase("qingmao")

	# 2.5D shaders accept mobile_fast uniform
	for sp in [
		"res://app/shaders/ground_25d.gdshader",
		"res://app/shaders/actors_25d.gdshader",
		"res://app/shaders/shadows_25d.gdshader",
	]:
		var sh := Shader.new()
		sh.code = FileAccess.get_file_as_string(sp)
		check(sh.code.contains("uniform bool mobile_fast"), "shader defines mobile_fast: " + sp.get_file())

	# Mobile perf CPU benchmark (96 & 144 enemies)
	bt.mobile_perf_mode = true
	for cnt in [96, 144]:
		bt.start_new_run(0, 0, 0, 4242)
		bt.on_action("awk_confirm")
		bt.detail = 1
		bt.sim.enemies.clear()
		var tmpl: Dictionary = bt.run.arena["enemies"][0]
		for i in range(cnt):
			bt.sim._spawn_enemy(tmpl, false)
			bt.sim.enemies[i]["pos"] = Vector2(
				120.0 + fmod(float(i) * 97.0, bt.sim.arena_rect.size.x - 240.0),
				120.0 + fmod(float(i) * 73.0, bt.sim.arena_rect.size.y - 240.0)
			)
		var times: Array[float] = []
		for f in range(45):
			var t0 := Time.get_ticks_usec()
			bt.sim.step(1.0 / 60.0, Vector2(cos(float(f) * 0.1), sin(float(f) * 0.1)), false, Vector2.ZERO)
			bt.motion.sync_if_needed(bt.sim)
			bt.depth_cam.begin_frame(Vector2(1280, 800), bt.sim.arena_rect, bt.motion.player, Vector2.ZERO, true)
			bt.battle_art.collect_visible_enemies(bt.sim, Rect2(0, 0, 1280, 800), bt.depth_cam)
			times.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		times.sort()
		print("MOBILE_PERF enemies=%d cpu_p50=%.2fms cpu_p95=%.2fms cpu_p99=%.2fms" % [
			cnt, times[int(times.size() * 0.50)], times[mini(times.size() - 1, int(times.size() * 0.95))], times.back()
		])
		check(times[mini(times.size() - 1, int(times.size() * 0.95))] <= 33.3,
			"mobile perf cpu p95 under 33.3ms for %d enemies" % cnt)

	desk.queue_free()
	await process_frame

	print("android_mobile checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
