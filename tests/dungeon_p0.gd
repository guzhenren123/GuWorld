extends SceneTree

const Main = preload("res://app/main.tscn")
const Dungeon = preload("res://rules/dungeon/dungeon_sim.gd")
const Save = preload("res://adapters/save.gd")

var desk
var defs
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func _run() -> void:
	desk = Main.instantiate()
	root.add_child(desk)
	desk.set_physics_process(false)
	desk.bgm_player.enabled = false
	desk.combat_audio.enabled = false
	defs = desk.brotato.defs
	desk.save_path = "user://p0-survival-%d.tmp" % OS.get_process_id()
	desk.dungeon_save_path = "user://p0-dungeon-%d.tmp" % OS.get_process_id()
	desk.brotato.meta.save_path = "user://p0-meta-%d.tmp" % OS.get_process_id()
	await process_frame

	_test_rewind_and_settlement()
	_test_boss()
	_test_safe_rooms()
	_test_saves_and_input()

	for path in [desk.save_path, desk.dungeon_save_path, desk.brotato.meta.save_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	desk.queue_free()
	await process_frame
	print("DUNGEON_P0 checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _new(seed_value: int):
	var ds = Dungeon.new()
	ds.start_expedition(defs, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", "standard", seed_value)
	return ds


func _step(ds, dt := 1.0 / 60.0) -> void:
	ds.step(dt, Vector2.ZERO, false, Vector2.ZERO)


func _hurt_to_death(ds) -> void:
	ds.sim.cached_stats["dodge"] = 0
	ds.sim.invuln_timer = 0.0
	ds.sim._hurt_player(100000, ds.sim.player_pos + Vector2.RIGHT * 80.0, true)
	_step(ds)


func _enemy_keys(ds) -> Array:
	var keys: Array = []
	for e in ds.sim.enemies:
		keys.append([e.uid, e.name, e.pos, e.hp, e.is_boss])
	return keys


func _clear(ds) -> void:
	# Shorten the combat explicitly, using the real spawner and lethal-hit path.
	# Do not overwrite quota or boss flags.
	for _i in range(250):
		for i in range(ds.sim.enemies.size() - 1, -1, -1):
			var e: Dictionary = ds.sim.enemies[i]
			ds.sim._damage_enemy(e, 1e8, false, false)
		ds.sim.invuln_timer = 10.0
		_step(ds, 0.05)
		if ds.state.room_cleared or ds.player_dead:
			break


func _door(ds, idx := 0) -> bool:
	ds.sim.player_pos = ds.state.next_portals[idx].pos + Vector2.DOWN * 96.0
	_step(ds)
	return ds.interact_near_portal()


func _test_rewind_and_settlement() -> void:
	var ds = _new(1234)
	var opener: Dictionary = ds.snapshot().opener
	var original_keys := _enemy_keys(ds)
	var expected_essence: float = maxf(0.0, float(ds.run.cult.zhenyuan) - float(ds.run.cult.zuida_zhenyuan) * 0.2)
	var gold: int = ds.run.gold
	for _i in 25:
		_step(ds, 0.05)
	ds.run.gold += 42
	ds.run.gain_xp(80.0)
	var mid: Dictionary = ds.snapshot()
	var loaded = Dungeon.from_snapshot(defs, mid)
	check(loaded != null, "combat save restores before death")
	if loaded == null:
		return
	check(_enemy_keys(ds) == _enemy_keys(loaded) and ds.run.rng.state == loaded.run.rng.state and ds.spawn_left == loaded.spawn_left, "mid-frame enemy and spawner state preserved")
	# Advance both with identical input.
	for _i in 30:
		_step(ds)
		_step(loaded)
	check(_enemy_keys(ds) == _enemy_keys(loaded) and ds.run.rng.state == loaded.run.rng.state, "same input after resume gives the same enemy/RNG state")
	_hurt_to_death(ds)
	_hurt_to_death(loaded)
	check(not ds.player_dead and not loaded.player_dead and ds.run.cicada_uses == 1 and loaded.run.cicada_uses == 1, "lethal hit rewinds both direct and restored room")
	check(_enemy_keys(ds) == original_keys and _enemy_keys(ds) == _enemy_keys(loaded), "rewind restores opener enemy IDs, type, position, HP")
	check(ds.run.rng.state == opener.run.rng_state and ds.run.rng.state == loaded.run.rng.state, "restore the RNG after opener spawning")
	check(ds.spawn_left == opener.spawner.spawn_left and ds.elites_left == opener.spawner.elites_left and ds.spawn_acc == opener.spawner.spawn_acc, "restore complete spawner quota")
	check(ds.run.gold == gold and is_equal_approx(float(ds.run.cult.zhenyuan), expected_essence), "rewind rolls back gold and charges essence once")
	check(ds.snapshot().opener.is_empty(), "used opener cannot be replayed")
	var after_rewind = Dungeon.from_snapshot(defs, loaded.snapshot())
	check(after_rewind != null, "save immediately following rewind")
	if after_rewind != null:
		_hurt_to_death(after_rewind)
		check(after_rewind.player_dead and after_rewind.run.cicada_uses == 1, "reload cannot rewind the same room twice")
		check(Dungeon.from_snapshot(defs, after_rewind.snapshot()) != null, "terminal defeat remains resumable")

	# Finish room one using real kills; room two has the same mapped wave.
	_clear(ds)
	check(ds.state.room_cleared and ds.state.rooms_cleared == 1 and ds.state.effective_wave_index() == 1, "actual quota kills clear room 1")
	if not ds.state.room_cleared:
		return
	var settled: Dictionary = ds.snapshot()
	ds._on_combat_room_cleared()
	ds.enter_current_room()
	for _i in 5:
		_step(ds)
	check(ds.run.gold == settled.current.run.gold and ds.run.xp == settled.current.run.xp and ds.state.next_portals == settled.state.next_portals and ds.state.rooms_cleared == 1, "repeated settlement/re-entry/step do not pay or roll doors again")
	var cleared = Dungeon.from_snapshot(defs, ds.snapshot())
	check(cleared != null, "read cleared room snapshot")
	if cleared != null:
		check(cleared.state.next_portals == settled.state.next_portals and cleared.run.gold == settled.current.run.gold, "cleared restore does not reroll doors or rewards")
	ds.sim.hp = 5.0
	check(_door(ds), "advance via real door")
	check(ds.state.room == 2 and ds.state.effective_wave_index() == 1 and ds.state.battle_serial == 2 and ds.sim.hp == 5.0, "second room has separate battle identity and inherits injured HP")
	_hurt_to_death(ds)
	check(not ds.player_dead and ds.run.cicada_uses == 2 and ds.sim.hp == 5.0, "second battle on same mapped wave can use remaining rewind")


func _test_boss() -> void:
	var ds = _new(314159)
	# Explicit fixture for chapter-one boss start, but all actual spawn/kill logic
	# remains intact rather than forcing spawn_left/boss_pending.
	ds.state.room = 10
	ds.state.room_type = "boss_room"
	ds.state.rooms_cleared = 9
	ds.enter_current_room()
	var opener: Dictionary = ds.snapshot().opener
	check(not opener.is_empty() and _enemy_keys(ds).any(func(e): return e[4]), "boss is really spawned in opener")
	_clear(ds)
	check(ds.state.room_cleared, "real boss and regular quota can be defeated")
	# Recreate the fight from its opening state, kill all pending enemies then
	# receive lethal damage before same-step settlement.
	ds = _new(314159)
	ds.state.room = 10
	ds.state.room_type = "boss_room"
	ds.state.rooms_cleared = 9
	ds.enter_current_room()
	for _i in 250:
		var leave_one: bool = ds.spawn_left == 0 and not ds.boss_pending
		for i in range(ds.sim.enemies.size() - 1, 0 if leave_one else -1, -1):
			ds.sim._damage_enemy(ds.sim.enemies[i], 1e8, false, false)
		ds.sim._tick_enemies(0.0)
		if ds.spawn_left == 0 and not ds.boss_pending and ds.sim.enemies.size() == 1:
			break
		ds._tick_spawner(1.8)
	var last_alive: bool = ds.remaining_enemies() == 1 and ds.sim.enemies.size() == 1 and not ds.state.room_cleared
	check(last_alive, "fixture has one real enemy left before settlement")
	if not last_alive:
		return
	var late = Dungeon.from_snapshot(defs, ds.snapshot())
	check(late != null, "late boss combat save restores with last enemy alive")
	if late == null:
		return
	late.sim._damage_enemy(late.sim.enemies[0], 1e8, false, false)
	late.sim._tick_enemies(0.0)
	check(late.remaining_enemies() == 0, "last enemy really dies before lethal player hit")
	check(Dungeon.from_snapshot(defs, late.snapshot()) == null, "reject impossible alive empty unsettled room")
	_hurt_to_death(late)
	check(not late.state.room_cleared and not late.player_dead and late.state.rooms_cleared == 9 and late.state.next_portals.is_empty(), "same-frame death beats clear and no boss skip")
	check(_enemy_keys(late).any(func(e): return e[4]) and late.spawn_left == opener.spawner.spawn_left, "boss and reinforcements are both restored")


func _test_safe_rooms() -> void:
	var ds = _new(5678)
	# Explicit room-3 fixture, followed by a genuine generated safe branch.
	ds.state.room = 3
	ds.state.room_type = "shop_room"
	ds.state.rooms_cleared = 2
	ds.state.battle_serial = 2
	ds.sim.hp = 3.0
	ds.run.cult.zhenyuan = 17.0
	var soul_before: Dictionary = ds.run.soul.duplicate(true)
	var ref_before: Dictionary = ds.run.refinement.duplicate(true)
	var previous_gold: int = ds.run.gold
	ds.enter_current_room()
	var max_hp: float = ds.sim.cached_stats.max_hp
	check(ds.state.room_cleared and ds.sim.hp == minf(3.0 + ceilf(max_hp * 0.25), max_hp), "safe room heals only a quarter of max HP")
	check(ds.state.battle_serial == 2 and ds.run.cult.zhenyuan == 17.0 and ds.run.soul == soul_before and ds.run.refinement == ref_before, "safe room does not prepare battle or reset soul/refinement")
	var settled: Dictionary = ds.snapshot()
	ds.enter_current_room()
	for _i in 20:
		_step(ds, 0.05)
	check(ds.run.gold == previous_gold + ds.state.clear_gold_reward() and ds.sim.hp == settled.current.arena.hp and ds.state.next_portals == settled.state.next_portals, "rest reward remains exactly once after repeated step and re-entry")
	var resumed = Dungeon.from_snapshot(defs, settled)
	check(resumed != null, "safe room save is valid")
	if resumed == null:
		return
	var safe_idx := -1
	for i in resumed.state.next_portals.size():
		if resumed.state.next_portals[i].room_type in resumed.state.SAFE_POOL:
			safe_idx = i
			break
	check(safe_idx >= 0, "next room guaranteed safe option")
	if safe_idx < 0:
		return
	var hp: float = resumed.sim.hp
	var gold: int = resumed.run.gold
	check(_door(resumed, safe_idx), "walk to and enter successive safe room")
	check(resumed.state.battle_serial == 2 and resumed.state.rooms_cleared == 4 and resumed.run.gold == gold + resumed.state.clear_gold_reward(), "successive safe room rewards once without progressing battle count")
	check(resumed.sim.hp == minf(hp + ceilf(float(resumed.sim.cached_stats.max_hp) * 0.25), float(resumed.sim.cached_stats.max_hp)), "successive safe room heals one extra quarter")
	var bad_door: Dictionary = resumed.snapshot()
	bad_door.state.next_portals[0].target_room = 99
	check(Dungeon.from_snapshot(defs, bad_door) == null, "reject bad saved door")
	bad_door = resumed.snapshot()
	bad_door.state.next_portals[0].portal_tex = "res://invalid.png"
	check(Dungeon.from_snapshot(defs, bad_door) == null, "reject corrupt door visual reference")


func _input_key(code: int, ctrl := false) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = code
	ev.ctrl_pressed = ctrl
	desk._input(ev)


func _test_saves_and_input() -> void:
	var marker := {"survival_test": 123}
	check(Save.write_data(marker, desk.save_path), "create independent survival marker")
	desk.dungeon.start(desk.brotato, "qingmao", desk.combat_audio)
	var active = desk.dungeon.dsim
	_input_key(KEY_F5)
	check(FileAccess.file_exists(desk.dungeon_save_path) and Save.read_data(desk.save_path) == marker, "F5 dungeon writes only dungeon file")
	var raw: Variant = Save.read_data(desk.dungeon_save_path)
	if not raw is Dictionary:
		return
	var good: Dictionary = raw
	active.run.gold += 19
	desk.dungeon.pending_dash = true
	desk.dungeon.pending_aim = Vector2(12.0, 34.0)
	_input_key(KEY_F9)
	check(desk.dungeon.active and desk.dungeon.paused and desk.dungeon.dsim != active and desk.dungeon.dsim.run.gold == good.current.run.gold, "F9 restores dungeon candidate and pauses")
	check(not desk.dungeon.pending_dash and not desk.dungeon.pending_aim.is_finite() and desk.dungeon.dsim.sim.weapon_cast.is_connected(desk.combat_audio.play_cast), "restored arena has cleared input and rebound audio")
	active = desk.dungeon.dsim
	for wrong in ["garbage", 99, 1.25]:
		var damaged := good.duplicate(true)
		damaged["v"] = wrong
		check(Save.write_data(damaged, desk.dungeon_save_path), "write deliberately bad version fixture")
		_input_key(KEY_F9)
		check(desk.dungeon.dsim == active and Save.read_data(desk.dungeon_save_path) == damaged, "wrong version preserves active run and original file")
	for key in ["room_index", "battle_serial"]:
		var damaged := good.duplicate(true)
		damaged.current[key] = "invalid"
		check(Dungeon.from_snapshot(defs, damaged) == null, "reject invalid frame identity " + key)
	var wrong_run := good.duplicate(true)
	wrong_run.current.run.wave = "invalid"
	check(Dungeon.from_snapshot(defs, wrong_run) == null, "reject invalid run wave")
	var wrong_arena := good.duplicate(true)
	wrong_arena.current.arena.v = "invalid"
	check(Dungeon.from_snapshot(defs, wrong_arena) == null, "reject invalid arena version")
	var wrong_quota := good.duplicate(true)
	wrong_quota.current.spawner.spawn_left = -1
	check(Dungeon.from_snapshot(defs, wrong_quota) == null, "reject negative remaining quota")
	var missing_essence := good.duplicate(true)
	missing_essence.current.run.cult.erase("zhenyuan")
	check(Dungeon.from_snapshot(defs, missing_essence) == null, "reject missing essence")
	var empty_cult := good.duplicate(true)
	empty_cult.current.run.cult.clear()
	check(Dungeon.from_snapshot(defs, empty_cult) == null, "reject empty cultivation record")
	for bad_hp in [NAN, {}]:
		var invalid_enemy := good.duplicate(true)
		invalid_enemy.current.arena.enemies[0].hp = bad_hp
		check(Dungeon.from_snapshot(defs, invalid_enemy) == null, "reject corrupt enemy HP")
	var bad_elapsed := good.duplicate(true)
	bad_elapsed.current.arena.elapsed = INF
	check(Dungeon.from_snapshot(defs, bad_elapsed) == null, "reject infinite battle time")
	var nurtured := good.duplicate(true)
	nurtured.current.run.refinement.nurtured_weapons["slot_0"] = true
	check(Dungeon.from_snapshot(defs, nurtured) != null, "legitimate nurturing boolean remains valid")
	var good_path: String = desk.dungeon_save_path
	desk.dungeon_save_path = "user://p0-missing-dir-%d/dungeon.v1" % OS.get_process_id()
	desk._act("dg_to_title")
	check(desk.dungeon.active and desk.dungeon.save_blocked and desk.dungeon.dsim == active and desk.dungeon.paused, "failed exit save preserves current room and blocks progression")
	desk._act("dg_resume")
	check(desk.dungeon.paused and desk.dungeon.save_blocked, "cannot proceed while retry save fails")
	desk.dungeon_save_path = good_path
	_input_key(KEY_F5)
	check(not desk.dungeon.save_blocked and desk.dungeon.active and Save.read_data(good_path).mode == "dungeon", "successful F5 retries the same in-memory room")
	desk._act("dg_resume")
	check(not desk.dungeon.paused, "successful save unlocks explicit resume")
	desk.dungeon.paused = false
	desk._handle_app_paused()
	check(desk.dungeon.paused and Save.read_data(desk.dungeon_save_path).mode == "dungeon" and Save.read_data(desk.save_path) == marker, "background saves and pauses only dungeon")
	desk.dungeon.exit()
	_input_key(KEY_F9, true)
	check(desk.dungeon.active and desk.dungeon.paused and desk.brotato.run == null and Save.read_data(desk.save_path) == marker, "Ctrl+F9 opens independent dungeon from title")
