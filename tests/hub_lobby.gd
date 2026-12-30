extends SceneTree

const Main = preload("res://app/main.tscn")
const HUB_SIM = preload("res://rules/hub/hub_sim.gd")

var desk
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = code
	desk._input(ev)


func _frame() -> void:
	desk.queue_redraw()
	await process_frame


func _hub_rect(action: String) -> Rect2:
	for hit in desk.hub.hits:
		if str(hit.id) == action:
			return hit.rect
	return Rect2()


func _run() -> void:
	# 1. Verify all 8 customized hub assets exist and sprites have transparent corners
	var expected_files: Array[String] = [
		"res://art/mod/hub/courtyard.png",
		"res://art/mod/hub/hub_portal_survival.png",
		"res://art/mod/hub/hub_portal_dungeon.png",
		"res://art/mod/hub/hub_training_dummy.png",
		"res://art/mod/hub/hub_station_hero.png",
		"res://art/mod/hub/hub_station_gu.png",
		"res://art/mod/hub/hub_station_meta.png",
		"res://art/mod/hub/hub_station_settings.png",
	]
	for p in expected_files:
		check(FileAccess.file_exists(p), "asset exists: " + p)
		var img := Image.load_from_file(ProjectSettings.globalize_path(p))
		check(img != null and img.get_width() > 0, "asset loads: " + p)
		if p != "res://art/mod/hub/courtyard.png" and img != null:
			check(img.get_pixel(0, 0).a < 0.05, "sprite corner transparent: " + p)

	desk = Main.instantiate()
	root.add_child(desk)
	desk.set_physics_process(false)
	desk.bgm_player.enabled = false
	desk.combat_audio.enabled = false
	desk.save_path = "user://hub-test-%d.tmp" % OS.get_process_id()
	if FileAccess.file_exists(desk.save_path):
		DirAccess.remove_absolute(desk.save_path)
	desk.brotato.meta.save_path = "user://hub-meta-test-%d.tmp" % OS.get_process_id()
	desk.brotato.meta.set_unlock_all(false)

	# 2. Title screen keeps ENTER -> SETUP and adds E -> HUB
	await _frame()
	_key(KEY_ENTER)
	await _frame()
	check(desk.brotato.phase == desk.brotato.Phase.SETUP and not desk.hub.active, "ENTER still opens classic SETUP")
	desk._act("back_title")
	await _frame()

	desk.brotato.depth_25d = false
	_key(KEY_E)
	await _frame()
	await _frame()
	var cam = desk.hub.depth_cam
	check(cam.valid and not cam.enabled, "hub initializes the flat camera on first entry")
	for station in desk.hub.hub_sim.stations:
		var point: Vector2 = cam.project(station.pos)
		check(root.get_visible_rect().grow(-48).has_point(point) and cam.unproject(point).distance_to(station.pos) < 0.01,
			"flat camera shows and maps station " + str(station.id))
	desk.brotato.depth_25d = true
	await _frame()
	check(desk.hub.active and desk.hub.modal.is_empty(), "KEY_E enters standalone hub")
	check(desk.hub.hub_sim.stations.size() == 6, "hub has 6 interactive stations")
	check(desk.hub.hub_sim.sim.practice_mode, "hub sim runs in practice mode")
	check(desk.hub.hub_sim.sim.combat_mode == "guigu", "hub defaults to manual attack (2.A)")

	# 3. Rule 2.A: standing next to dummy WITHOUT pressing attack must NOT fire or deal damage
	var hs = desk.hub.hub_sim
	hs.sim.player_pos = HUB_SIM.DUMMY_CENTER + Vector2(-95.0, 0.0)
	for _i in 30:
		hs.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.INF, false)
	check(hs.dummy_total_damage == 0.0 and hs.sim.projectiles.is_empty(), "2.A idle near dummy deals zero damage")

	# 4. Attacking dummy deals damage, tracks 5s DPS, never kills dummy, and resets cleanly
	var dummy_pos: Vector2 = hs.sim.enemies[0]["pos"]
	var fired_ok := false
	for _i in 60:
		hs.step(1.0 / 60.0, Vector2.ZERO, true, dummy_pos, false)
		if hs.dummy_total_damage > 0.0:
			fired_ok = true
	check(fired_ok and hs.dummy_total_damage > 0.0, "manual attack damages training dummy")
	check(hs.get_dummy_dps() > 0.0, "dummy DPS > 0 after hits")
	check(float(hs.sim.enemies[0]["hp"]) == float(hs.sim.enemies[0]["max_hp"]), "dummy never dies")
	var single_max: float = hs.dummy_max_hit

	desk._act("hub_dummy:armored")
	check(hs.dummy_mode == "armored" and hs.dummy_total_damage == 0.0, "switching to armored resets stats")
	check(float(hs.sim.enemies[0].get("armor", 0.0)) > 0.0, "armored dummy has armor")
	for _i in 60:
		hs.step(1.0 / 60.0, Vector2.ZERO, true, hs.sim.enemies[0]["pos"], false)
	check(hs.dummy_total_damage > 0.0 and hs.dummy_max_hit <= single_max + 0.5, "armored dummy reduces hit damage")

	desk._act("hub_dummy:triple")
	check(hs.dummy_mode == "triple" and hs.sim.enemies.size() == 3, "triple dummy spawns 3 targets")
	desk._act("hub_dummy_reset")
	check(hs.dummy_total_damage == 0.0 and hs.get_dummy_dps() == 0.0, "dummy reset clears DPS and total")

	# 5. Station collisions prevent walking directly inside buildings
	var survival_st: Dictionary = hs.station_by_id("portal_survival")
	hs.sim.player_pos = (survival_st["pos"] as Vector2)
	hs.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.INF, false)
	check(hs.sim.player_pos.distance_to(survival_st["pos"]) >= float(survival_st["collision_radius"]),
		"station collision pushes player out")

	# 6. Rule 1.A: approaching survival portal does NOT auto-launch; pressing F opens modal
	hs.sim.player_pos = (survival_st["pos"] as Vector2) + Vector2(0.0, 96.0)
	hs.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.INF, false)
	check(str(hs.near_station.get("id", "")) == "portal_survival", "near_station detects survival portal")
	check(desk.hub.active and desk.brotato.phase == desk.brotato.Phase.NONE, "1.A approaching portal does NOT auto-launch")
	_key(KEY_F)
	await _frame()
	check(desk.hub.modal == "portal_survival", "1.A KEY_F opens survival portal modal")
	await _frame()
	check(_hub_rect("load").has_area() and not _hub_rect("load_dungeon").has_area(), "survival portal resumes survival saves")
	check(_hub_rect("hub_dao_mode:hardcore").has_area(), "survival portal offers the same dao selector as quick setup")
	desk._act("hub_dao_mode:hardcore")
	check(desk.brotato.setup_dao_mode == "hardcore", "hub selects hardcore mode")
	desk._act("hub_dao_mode:casual")
	_key(KEY_ESCAPE)
	await _frame()
	check(desk.hub.modal.is_empty(), "ESC closes modal before exiting hub")

	# 7. Dungeon portal opens preview notice cleanly (no Step 2 dungeon code leaked)
	var dungeon_st: Dictionary = hs.station_by_id("portal_dungeon")
	hs.sim.player_pos = (dungeon_st["pos"] as Vector2) + Vector2(0.0, 96.0)
	hs.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.INF, false)
	_key(KEY_F)
	await _frame()
	check(desk.hub.modal == "portal_dungeon", "dungeon portal opens Step 1 preview modal")
	await _frame()
	check(_hub_rect("load_dungeon").has_area() and not _hub_rect("load").has_area(), "dungeon portal resumes dungeon saves")
	desk._act("hub_close")
	await _frame()

	# 8. Hero mirror swaps hero & keeps player position without teleporting
	var mirror_pos: Vector2 = (hs.station_by_id("station_hero")["pos"] as Vector2) + Vector2(0.0, 76.0)
	hs.sim.player_pos = mirror_pos
	hs.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.INF, false)
	_key(KEY_F)
	await _frame()
	check(desk.hub.modal == "station_hero", "hero mirror modal opens")
	desk._act("hub_hero:1")
	check(desk.brotato.setup_char == 1 and desk.hub.hub_sim.hub_run.char_id == desk.brotato.defs.characters[1]["id"],
		"hero mirror swaps active hub character")
	check(desk.hub.hub_sim.sim.player_pos.distance_to(mirror_pos) < 40.0,
		"swapping hero keeps player position near mirror")
	desk._act("hub_close")

	# 9. Gu shrine swaps starting Gu live
	var gu_pos: Vector2 = (hs.station_by_id("station_gu")["pos"] as Vector2) + Vector2(0.0, 76.0)
	hs.sim.player_pos = gu_pos
	hs.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.INF, false)
	_key(KEY_F)
	await _frame()
	check(desk.hub.modal == "station_gu", "gu shrine modal opens")
	var old_wp := str(desk.hub.hub_sim.hub_run.weapons[0]["id"])
	desk._act("hub_gu:1")
	check(desk.brotato.setup_weapon == 1 and str(desk.hub.hub_sim.hub_run.weapons[0]["id"]) != old_wp,
		"gu shrine swaps active hub weapon live")
	desk._act("hub_close")

	# 10. Meta stele opens meta_ui and closes back to hub
	var meta_pos: Vector2 = (hs.station_by_id("station_meta")["pos"] as Vector2) + Vector2(0.0, 76.0)
	hs.sim.player_pos = meta_pos
	hs.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.INF, false)
	_key(KEY_F)
	await _frame()
	check(desk.brotato.meta_ui.opened, "meta stele opens meta codex UI")
	_key(KEY_ESCAPE)
	await _frame()
	check(not desk.brotato.meta_ui.opened and desk.hub.active, "closing meta codex returns cleanly to hub")

	# 11. Settings desk updates seed & difficulty
	var old_seed: int = desk.seed_value
	desk._act("seed:1")
	check(desk.seed_value == old_seed + 1, "seed adjusts cleanly while in hub")
	desk._act("hub_diff:easy")
	check(desk.brotato.setup_difficulty == "easy", "hub difficulty switches cleanly")

	# 12. Launch survival from portal modal exits hub and enters run
	hs.sim.player_pos = (survival_st["pos"] as Vector2) + Vector2(0.0, 96.0)
	hs.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.INF, false)
	_key(KEY_F)
	await _frame()
	desk._act("hub_launch_survival")
	check(not desk.hub.active and desk.brotato.run != null and desk.brotato.run.difficulty_id == "easy",
		"hub_launch_survival transitions cleanly to survival mode")

	# 13. Touch joystick + back request in hub
	desk._act("bt_hub")
	await _frame()
	desk.touch_controls.set_mode("on")
	desk.brotato.touch_ui_active = true
	await _frame()
	var touch_down := InputEventScreenTouch.new()
	touch_down.index = 0
	touch_down.pressed = true
	touch_down.position = Vector2(140.0, 620.0)
	desk._input(touch_down)
	var touch_drag := InputEventScreenDrag.new()
	touch_drag.index = 0
	touch_drag.position = Vector2(200.0, 620.0)
	desk._input(touch_drag)
	check(desk.touch_controls.move_vec.x > 0.5, "touch joystick works inside hub")
	var touch_up := InputEventScreenTouch.new()
	touch_up.index = 0
	touch_up.pressed = false
	touch_up.position = Vector2(200.0, 620.0)
	desk._input(touch_up)

	desk.hub.modal = "station_settings"
	await _frame()
	await _frame()
	var modal := _hub_rect("hub_noop")
	for id in ["hub_dao_mode:casual", "hub_dao_mode:hardcore"]:
		var option := _hub_rect(id)
		check(option.has_area() and modal.encloses(option), "settings contains " + id)
	desk._handle_back_request()
	check(desk.hub.modal.is_empty() and desk.hub.active, "Android back closes hub modal first")
	desk._handle_back_request()
	check(not desk.hub.active and desk.brotato.phase == desk.brotato.Phase.NONE, "Android back exits hub to title")

	# Cleanup
	if FileAccess.file_exists(desk.save_path):
		DirAccess.remove_absolute(desk.save_path)
	if FileAccess.file_exists(desk.brotato.meta.save_path):
		DirAccess.remove_absolute(desk.brotato.meta.save_path)
	desk.queue_free()
	await process_frame
	print("HUB_LOBBY checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
