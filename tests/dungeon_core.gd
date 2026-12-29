extends SceneTree

const Main = preload("res://app/main.tscn")
const DUNGEON_STATE = preload("res://rules/dungeon/dungeon_state.gd")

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


func _clear_current_room(ds) -> void:
	ds.spawn_left = 0
	ds.elites_left = 0
	ds.boss_pending = false
	ds.sim.enemies.clear()
	ds.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.ZERO, false)


func _run() -> void:
	desk = Main.instantiate()
	root.add_child(desk)
	desk.set_physics_process(false)
	desk.bgm_player.enabled = false
	desk.combat_audio.enabled = false
	desk.save_path = "user://dg-test-%d.tmp" % OS.get_process_id()
	desk.dungeon_save_path = "user://dg-dungeon-test-%d.tmp" % OS.get_process_id()
	desk.brotato.meta.save_path = "user://dg-meta-test-%d.tmp" % OS.get_process_id()
	desk.brotato.meta.set_unlock_all(false)
	await _frame()

	# 1. Verify constants: 4 chapters × 10 rooms per chapter
	check(DUNGEON_STATE.ROOMS_PER_CHAPTER == 10, "rooms per chapter is 10")
	check(DUNGEON_STATE.MAX_CHAPTERS == 4, "max chapters is 4")

	# 2. Enter hub -> open north-right dungeon portal -> choose stone_forest -> launch dungeon
	_key(KEY_E)
	await _frame()
	var d_st: Dictionary = desk.hub.hub_sim.station_by_id("portal_dungeon")
	desk.hub.hub_sim.sim.player_pos = (d_st["pos"] as Vector2) + Vector2(0.0, 96.0)
	desk.hub.hub_sim.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.INF, false)
	_key(KEY_F)
	await _frame()
	check(desk.hub.modal == "portal_dungeon", "hub north-right portal opens dungeon launch modal")
	desk._act("hub_dg_arena:stone_forest")
	check(desk.hub.setup_dungeon_arena == "stone_forest", "can pick stone_forest starting arena")
	desk._act("hub_launch_dungeon")
	await _frame()
	check(not desk.hub.active and desk.dungeon.active and desk.brotato.run == null, "dungeon launches in isolated module")

	var ds = desk.dungeon.dsim
	check(ds.state.chapter == 1 and ds.state.room == 1 and ds.state.arena_id == "stone_forest", "starts ch1 room1 in stone_forest")
	check(ds.sim.external_spawner, "dungeon arena uses external_spawner")
	check(ds.remaining_enemies() > 0 and not ds.state.room_cleared, "room1 spawns fixed enemy quota")

	# 3. Clearing all quota enemies clears room and spawns 2-3 north portals
	var start_gold: int = int(ds.run.gold)
	_clear_current_room(ds)
	await _frame()
	check(ds.state.room_cleared and ds.state.rooms_cleared == 1, "room1 clears after quota emptied")
	check(int(ds.run.gold) > start_gold, "clearing room rewards gold")
	check(ds.state.next_portals.size() >= 2 and ds.state.next_portals.size() <= 3, "room1 spawns 2-3 branch portals")

	# 4. Strict rule A: standing near portal NEVER auto-transitions; pressing F enters!
	var pt0: Dictionary = ds.state.next_portals[0]
	ds.sim.player_pos = (pt0["pos"] as Vector2) + Vector2(0.0, 96.0)
	for _i in 30:
		ds.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.ZERO, false)
	check(ds.near_portal_idx == 0, "near_portal_idx highlights closest north portal")
	check(ds.state.room == 1, "rule A: standing near portal NEVER auto-enters")
	_key(KEY_F)
	await _frame()
	check(ds.state.room == 2 and not ds.state.room_cleared, "rule A: pressing F enters room 2")

	# 5. Fast-forward through rooms 2..9 to verify room 9 spawns single boss gate for room 10
	while ds.state.room < 9:
		if not ds.state.room_cleared:
			_clear_current_room(ds)
		ds.sim.player_pos = (ds.state.next_portals[0]["pos"] as Vector2) + Vector2(0.0, 96.0)
		ds.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.ZERO, false)
		_key(KEY_F)
	check(ds.state.room == 9, "reached room 9 of chapter 1")
	_clear_current_room(ds)
	await _frame()
	check(ds.state.next_portals.size() == 1 and str(ds.state.next_portals[0]["room_type"]) == "boss_room",
		"room 9 opens single boss gate to room 10")
	ds.sim.player_pos = (ds.state.next_portals[0]["pos"] as Vector2) + Vector2(0.0, 96.0)
	ds.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.ZERO, false)
	_key(KEY_F)
	await _frame()
	check(ds.state.room == 10 and str(ds.state.room_type) == "boss_room", "entered chapter 1 room 10 boss room")
	var has_boss := false
	for e in ds.sim.enemies:
		if bool(e.get("is_boss", false)):
			has_boss = true
			break
	check(has_boss, "room 10 spawns chapter boss immediately")

	# 6. Clear ch1 boss -> verify 2 branch portals to ch2 (huanglong / white_bone)
	_clear_current_room(ds)
	await _frame()
	check(ds.state.next_portals.size() == 2, "clearing ch1 boss spawns 2 chapter 2 branch portals")
	var wb_idx := -1
	for i in range(ds.state.next_portals.size()):
		if str(ds.state.next_portals[i]["target_arena_id"]) == "white_bone":
			wb_idx = i
			break
	check(wb_idx >= 0, "chapter 2 branch includes white_bone")
	ds.sim.player_pos = (ds.state.next_portals[wb_idx]["pos"] as Vector2) + Vector2(0.0, 96.0)
	ds.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.ZERO, false)
	_key(KEY_F)
	await _frame()
	check(ds.state.chapter == 2 and ds.state.room == 1 and ds.state.arena_id == "white_bone",
		"entered chapter 2 room 1 in white_bone")

	# 7. Fast-forward to chapter 4 room 10 final boss -> clear -> victory
	ds.state.chapter = 4
	ds.state.room = 10
	ds.state.rooms_cleared = 39
	ds.state.arena_id = "hu_immortal"
	ds.state.room_type = "boss_room"
	ds.enter_current_room(null)
	await _frame()
	check(ds.state.arena_id == "hu_immortal", "chapter 4 uses hu_immortal")
	_clear_current_room(ds)
	desk.dungeon.phase = "victory" if ds.campaign_won else "play"
	await _frame()
	check(ds.campaign_won and desk.dungeon.phase == "victory", "clearing ch4 room 10 triggers campaign victory")

	# 8. Return to hub from victory
	desk._act("dg_to_hub")
	await _frame()
	check(not desk.dungeon.active and desk.hub.active, "dg_to_hub returns cleanly to 青茅大厅")

	# 9. Pause, defeat & Android back handling
	desk.hub.exit()
	desk.dungeon.start(desk.brotato, "qingmao", null)
	await _frame()
	desk._handle_back_request()
	check(desk.dungeon.paused, "Android back pauses active dungeon")
	desk._handle_back_request()
	check(not desk.dungeon.paused, "Android back resumes paused dungeon")
	desk.dungeon.dsim.sim._resolve_player_death()
	desk.dungeon.dsim.player_dead = true
	# Explicit defeat fixture: the real death path clears the spent opener.
	desk.dungeon.dsim._room_opener.clear()
	desk.dungeon.step(desk, desk.brotato)
	await _frame()
	check(desk.dungeon.phase == "defeat", "player death transitions to defeat screen")
	desk._act("dg_to_title")
	await _frame()
	check(not desk.dungeon.active and desk.brotato.phase == desk.brotato.Phase.NONE, "dg_to_title returns to title")

	# 10. Fixed-seed 40-room walkthrough with mid-run save/restore parity
	var dsim_cls = load("res://rules/dungeon/dungeon_sim.gd")
	var walk = dsim_cls.new()
	walk.start_expedition(desk.brotato.defs, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", "standard", 20260601, null, "casual")
	var visited := 0
	var saw_event := false
	while not walk.campaign_won and visited < 42:
		visited += 1
		if not walk.state.room_cleared:
			walk.spawn_left = 0
			walk.elites_left = 0
			walk.boss_pending = false
			walk.sim.enemies.clear()
			if walk.sim.event_state.has("wild_gu"):
				walk.WILD_GU.abandon_fleeing(walk.sim)
			walk.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.ZERO, false)
		check(walk.state.room_cleared, "40-room walk room %d cleared" % visited)
		if walk.state.room_type == "event_room":
			var ev: Dictionary = walk.active_event()
			if not ev.is_empty():
				saw_event = true
				check(bool(walk.choose_event_option(0).get("ok", false)) or bool(walk.choose_event_option(1).get("ok", false)) or bool(walk.choose_event_option(2).get("ok", false)),
					"40-room walk event resolved in room %d" % visited)
		if visited in [1, 10, 20, 30, 39]:
			var snap_w: Dictionary = walk.snapshot()
			var reloaded_w = dsim_cls.from_snapshot(desk.brotato.defs, snap_w)
			check(reloaded_w != null and reloaded_w.state.room_index() == walk.state.room_index()
				and reloaded_w.run.gold == walk.run.gold and reloaded_w.run.rng.state == walk.run.rng.state,
				"40-room walk snapshot parity at room %d" % visited)
		if walk.campaign_won:
			break
		check(not walk.state.next_portals.is_empty(), "40-room walk has exit portal at room %d" % visited)
		walk.near_portal_idx = 0
		check(walk.interact_near_portal(null), "40-room walk advances portal from room %d" % visited)
	check(walk.campaign_won and visited == 40 and walk.state.rooms_cleared == 40,
		"40-room fixed-seed walkthrough reaches victory cleanly (%d rooms, event=%s)" % [visited, str(saw_event)])

	if FileAccess.file_exists(desk.dungeon_save_path):
		DirAccess.remove_absolute(desk.dungeon_save_path)
	if FileAccess.file_exists(desk.save_path):
		DirAccess.remove_absolute(desk.save_path)
	if FileAccess.file_exists(desk.brotato.meta.save_path):
		DirAccess.remove_absolute(desk.brotato.meta.save_path)
	desk.queue_free()
	await process_frame
	print("DUNGEON_CORE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
