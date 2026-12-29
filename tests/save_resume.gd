extends SceneTree

const Main = preload("res://app/main.tscn")
const Save = preload("res://adapters/save.gd")
const ArenaSnapshot = preload("res://rules/brotato/arena_snapshot.gd")
const TenPaths = preload("res://rules/brotato/ten_path_combat.gd")

var desk
var game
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
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = code
	desk._input(event)


func _run() -> void:
	desk = Main.instantiate()
	root.add_child(desk)
	desk.set_physics_process(false)
	desk.bgm_player.enabled = false
	desk.combat_audio.enabled = false
	desk.save_path = "user://resume-%d.tmp" % OS.get_process_id()
	game = desk.brotato
	_test_seed()
	_test_slots()
	_test_phases()
	_test_refinement()
	_test_early_explosion()
	_test_embryo_target()
	_test_furnace_roll()
	_test_wave()
	_test_wild_refinement()
	_test_boss_cast()
	_test_boss_phase2_resume()
	_test_arenas()
	_test_compatibility()
	await _test_restored_scene()
	if FileAccess.file_exists(desk.save_path):
		DirAccess.remove_absolute(desk.save_path)
	desk.queue_free()
	await process_frame
	print("SAVE_RESUME checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _start(hero := 1) -> void:
	desk.paused = false
	game.start_new_run(hero, 0, 0, 8117)
	if game.phase_tag() == "awaken":
		desk._act("awk_confirm")


func _finish_wave() -> void:
	game.sim.time_left = 0.0
	game.step_wave(desk)


func _test_seed() -> void:
	_key(KEY_RIGHT)
	var chosen: int = desk.seed_value
	_key(KEY_ENTER)
	_key(KEY_ENTER)
	check(game.run.rng.seed == chosen, "keyboard starts with the displayed seed")
	desk._act("back_title")
	desk._act("seed:-99999999")
	desk._act("bt_open")
	desk._act("set_wp:1")
	desk._act("start_run")
	var first: Dictionary = game.run.snapshot()
	_key(KEY_F9)
	check(game.phase_tag() == "awaken" and game.run.rng.seed == 0 and game.run.snapshot() == first,
		"zero is a real seed and the awakening autosave keeps its roll")
	desk._act("awk_confirm")
	game.run.wave = game.run.max_waves
	_finish_wave()
	game.setup_weapon = 0
	_key(KEY_F9)
	desk._act("retry")
	check(game.run.snapshot() == first and game.setup_weapon == 1, "retry restores the original weapon and seed")


func _test_slots() -> void:
	_start()
	_finish_wave()
	var run = game.run
	run.soul.value = 100.0
	check(run.add_weapon("item_ri_control_ice") and run.add_weapon("item_ri_jade_skin_gu")
		and run.add_weapon("weapon_ri_fire_snake", 1), "equip mixed roles in acquisition order")
	run.refinement.injured_weapons = {"slot_2": 1}
	run.nurture_weapon(1)
	desk._act("sel_w:1")
	desk._act("w_natal")
	var weapons: Array = run.weapons.duplicate(true)
	_key(KEY_F9)
	check(game.run.weapons == weapons, "loading keeps the slot order including a higher-tier attack")
	check(game.run.wave_summary == run.wave_summary and game.run.wave_summary.get("gu_upkeep_paid", 0) > 0,
		"wave-end upkeep is still visible after loading")
	check(game.run.is_weapon_natal(1) and game.run.weapons[1].id == "item_ri_control_ice"
		and game.run.refinement.natal_gu.id == game.run.weapons[1].id, "natal protection stays on the bound Gu")
	check(game.run.refinement.nurtured_weapons.get("slot_1", false) and
		game.run.refinement.injured_weapons.get("slot_2", 0) == 1 and game.run.weapons[2].id == "item_ri_jade_skin_gu",
		"nurture and injuries still refer to their original Gu")
	var stock: Dictionary = game.run.shop_offers[0].duplicate(true)
	desk._act("shop_lock:0")
	_key(KEY_F9)
	desk._act("next_wave")
	_key(KEY_F9)
	desk.paused = false
	_finish_wave()
	check(game.run.shop_locked[0] and game.run.shop_offers[0] == stock and game.run.is_weapon_natal(1),
		"locked stock and natal Gu survive two reloads and a wave transition")
	var legacy: Dictionary = game.run.snapshot()
	legacy.weapons.push_front(game.run._new_weapon_entry("item_ri_control_wind", 2))
	legacy.refinement.natal_gu.slot = 2
	legacy.refinement.injured_weapons = {"slot_3": 1}
	legacy.refinement.embryos = [{"id": "earlier", "recipe_id": "weapon_upgrade_1", "name": "test",
		"weapon_slot": 3, "completed_slots": 1, "progress": 35.0}]
	legacy.cult.primary_weapon_slot = 3
	check(game.open_save(legacy) and game.run.is_weapon_natal(1) and game.run.weapons == weapons and
		game.run.items.get("item_ri_control_wind", 0) == 1, "old excess utility goes into reserve without replacing the natal Gu")
	check(game.run.refinement.embryos[0].weapon_slot == 2 and game.run.cult.primary_weapon_slot == 2 and
		game.run.refinement.injured_weapons.get("slot_2") == 1, "legacy removal shifts all associated slots together")


func _test_phases() -> void:
	_start()
	game.run.gain_xp(game.run.xp_next)
	_finish_wave()
	var choices: Array = game.run.levelup_choices.duplicate(true)
	_key(KEY_F9)
	check(game.phase_tag() == "levelup" and game.run.levelup_choices == choices, "resume wave-end upgrade offers")
	if game.phase_tag() == "levelup":
		_key(KEY_1)
		var insight: Array = game.run.insight_offers.duplicate()
		_key(KEY_F9)
		check(game.phase_tag() == "levelup" and game.run.pending_levelups == 0 and game.run.insight_offers == insight,
			"autosave each upgrade before the remaining insight pick")
		desk._act("ins_pick:" + str(insight[0]))
		_key(KEY_F9)
		check(game.phase_tag() == "shop" and game.run.insight_pending_levels == 0, "last reward returns to shop")
		game.run.pending_perk_pick = true
		desk._act("next_wave")
		_key(KEY_F9)
		check(game.phase_tag() == "levelup" and game.run.pending_perk_pick, "resume a breakthrough perk choice")
	_start()
	game.run.wave = game.run.max_waves
	_finish_wave()
	_key(KEY_F9)
	check(game.phase_tag() == "victory", "the final autosave opens the victory screen")


func _test_refinement() -> void:
	_start()
	_finish_wave()
	game.run.gold = 900
	game.run.refinement.materials.mortal = 30
	game.run.weapons[0].tier = 0
	var recipe: Dictionary = game.run.ext.recipes_full.weapon_upgrade[0]
	game.run.refinement.recipe_failures[recipe.id] = 2
	desk._act("sel_w:0")
	desk._act("craft_orbit:" + recipe.id)
	check(game.ref_ui.is_open(), "launch a paid refinement")
	var paid_gold: int = game.run.gold
	var paid_materials: Dictionary = game.run.refinement.materials.duplicate()
	_key(KEY_F9)
	check(game.ref_ui.is_open() and game.run.gold == paid_gold and game.run.refinement.materials == paid_materials,
		"restore the paid furnace without charging again")
	if not game.ref_ui.is_open():
		return
	game.ref_ui.session.slots[0].angle = -PI * 0.5
	_key(KEY_SPACE)
	var progress: Dictionary = game.ref_ui.session.duplicate(true)
	_key(KEY_F9)
	check(game.ref_ui.session == progress and int(progress.active_index) == 1, "keyboard drops autosave the entire orbit")
	_key(KEY_ESCAPE)
	_key(KEY_F9)
	check(not game.ref_ui.is_open() and game.run.refinement.embryos.size() == 1, "escape autosaves one sealed embryo")
	if game.run.refinement.embryos.is_empty():
		return
	desk._act("resume_emb:" + game.run.refinement.embryos[0].id)
	_key(KEY_F9)
	check(game.ref_ui.is_open() and game.run.refinement.embryos.is_empty(), "resume a single consumed embryo")
	if not game.ref_ui.is_open():
		return
	for i in range(game.ref_ui.session.active_index, game.ref_ui.session.slots.size()):
		game.ref_ui.session.slots[i].angle = -PI * 0.5
		_key(KEY_ENTER)
	_key(KEY_F9)
	game.step_idle(0.1)
	check(game.run.weapons[0].tier == 1 and game.run.refinement.success_count == 1
		and game.run.gold == paid_gold and game.run.refinement.materials == paid_materials,
		"reloading the finished furnace keeps exactly one result")
	var completed: Dictionary = game.run.snapshot()
	game.run.finish_orbit_refinement(game.ref_ui.session)
	check(game.run.snapshot() == completed, "the completed session cannot apply a second result")


func _test_early_explosion() -> void:
	_start(1)
	_finish_wave()
	game.run.gold = 900
	game.run.refinement.materials = {"mortal": 30, "spirit": 30, "rare": 30}
	game.run.weapons[0].tier = 1
	desk._act("sel_w:0")
	desk._act("craft_orbit:weapon_upgrade_2")
	for i in 3:
		var slot: Dictionary = game.ref_ui.session.slots[i]
		slot.angle = slot.impurity_angle if i != 1 else PI * 0.5
		_key(KEY_SPACE)
		var save: Dictionary = Save.read_data(desk.save_path)
		check(not game._parse_save(save).is_empty(), "reload drop %d including early explosion" % (i + 1))
	_key(KEY_F5)
	var result: Dictionary = Save.read_data(desk.save_path)
	var paid: Dictionary = game.run.snapshot()
	check(result.orbit.active_index == 3 and result.orbit.agitation == 100.0 and result.orbit.outcome.status == "exploded", "real explosion before fourth ring")
	check(game.load_run(desk.save_path) and game.ref_ui.is_open() and game.run.snapshot() == paid, "F5 on early failure keeps one fee and one backlash")
	for invalid in ["success", "guaranteed", "missing_ring", "counts"]:
		var bad := result.duplicate(true)
		match invalid:
			"success": bad.orbit.outcome.status = "success"
			"guaranteed": bad.orbit.pity_guaranteed = true
			"missing_ring": bad.orbit.slots[0].status = "pending"
			"counts": bad.orbit.miss_count = 0
		check(game._parse_save(bad).is_empty(), "reject invalid explosion " + invalid)
	desk._act("orb_done")
	_key(KEY_F9)
	check(not game.ref_ui.is_open() and game.run.gold == 850 and game.run.refinement.fail_count == 1, "closing the result does not repeat the transaction")


func _test_furnace_roll() -> void:
	_start()
	_finish_wave()
	game.run.gold = 500
	game.run.refinement.materials.mortal = 30
	var recipe: Dictionary = game.run.ext.recipes_full.weapon_upgrade[0]
	desk._act("sel_w:0")
	desk._act("craft_orbit:" + recipe.id)
	var paid: Dictionary = Save.read_data(desk.save_path)
	var state: int = game.run.rng.state
	var first: Dictionary = game.run.finish_orbit_refinement(game.ref_ui.session)
	var after: Dictionary = game.run.snapshot()
	check(state != game.run.rng.state, "refinement uses the saved run's random stream")
	_key(KEY_F9)
	var again: Dictionary = game.run.finish_orbit_refinement(game.ref_ui.session)
	check(first == again and after == game.run.snapshot(), "the same paid session and drops yield the same result")
	paid.orbit.slots[0].erase("name")
	check(not game.open_save(paid), "a damaged ring cannot reach the draw loop")
	paid = Save.read_data(desk.save_path)
	paid.orbit.recipe.category = "caravan"
	check(not game.open_save(paid), "caravan prices cannot be loaded as a furnace recipe")


func _test_embryo_target() -> void:
	_start()
	_finish_wave()
	game.run.refinement.materials.mortal = 30
	game.run.gold = 500
	game.run.soul.value = 100
	game.run.add_weapon("item_ri_control_ice")
	game.run.add_weapon("weapon_ri_moon_blade")
	desk._act("sel_w:1")
	desk._act("craft_orbit:weapon_upgrade_1")
	_key(KEY_SPACE)
	_key(KEY_ESCAPE)
	var egg_id: String = game.run.refinement.embryos[0].id
	desk._act("w_sell")
	desk._act("sel_w:0")
	_key(KEY_F5)
	_key(KEY_F9)
	desk._act("resume_emb:" + egg_id)
	check(game.ref_ui.is_open() and game.ref_ui.session.weapon_slot == 0 and game.run.refinement.embryos.is_empty(),
		"after selling the original Gu, a saved embryo can resume with the selected eligible target")


func _test_wave() -> void:
	_start(0)
	var original = game.sim
	var opening_gold: int = game.run.gold
	for i in 90:
		game.tick(1.0 / 60.0, Vector2.RIGHT, false, Vector2(910, 450))
	original.hp = 3.0
	game.run.cult.zhenyuan = 0.0
	game.run.wave_kills = 2
	game.run.wave_damage_paths = {"moon": 23.0}
	game.run.gold += 50
	original.hold_gu_fire = true
	original.weapon_cds[0] = 0.8
	desk._act("hud_aim")
	_key(KEY_F5)
	desk._act("hud_aim")
	_key(KEY_F9)
	var resumed = game.sim
	check(resumed != original and desk.paused and game.phase_tag() == "wave", "F9 pauses the restored arena")
	check(resumed.elapsed == original.elapsed and resumed.time_left == original.time_left
		and resumed.player_pos == original.player_pos and resumed.hp == original.hp, "restore the exact battle instant")
	check(game.run.cult.zhenyuan == 0.0 and game.run.gold == opening_gold + 50 and game.run.wave_kills == 2
		and game.run.wave_damage_paths == {"moon": 23.0}, "loading never prepares the wave or discards its counters")
	check(resumed.enemies.size() == original.enemies.size() and not resumed.enemies.is_empty()
		and resumed.event_state == original.event_state and resumed.weapon_cds == original.weapon_cds,
		"preserve enemies, arena events and weapon timers")
	check(not game.guigu_mode and resumed.hold_gu_fire, "preserve aim mode and hold fire")
	for i in 90:
		original.step(1.0 / 60.0, Vector2.DOWN)
		resumed.step(1.0 / 60.0, Vector2.DOWN)
	check(resumed.run.rng.state == original.run.rng.state and resumed.player_pos == original.player_pos
		and resumed.enemies.size() == original.enemies.size() and resumed.time_left == original.time_left,
		"the same input continues the same wave")
	resumed._resolve_player_death()
	var rewound = resumed.rewind_with_cicada()
	check(rewound != null and game.run.gold == opening_gold and game.run.wave_kills == 0,
		"spring autumn cicada still rolls back to the original wave opening")


func _test_wild_refinement() -> void:
	_start(1)
	var sim = game.sim
	sim.elapsed = 2.1
	sim.time_left = sim.wave_duration - sim.elapsed
	sim.spawn_acc = 0.95
	sim._tick_spawner(0.01)
	var enemy: Dictionary = sim.enemies[0]
	enemy.pos = sim.player_pos + Vector2(160, 0)
	sim._damage_enemy(enemy, 9999, false, false)
	var hunt: Dictionary = sim.event_state.wild_gu
	sim.player_pos = hunt.fleeing[1].pos
	_key(KEY_F)
	for frame in 12:
		sim.step(1.0 / 60.0)
	check(hunt.target == 1 and hunt.progress > 0.0 and hunt.progress < 1.0, "F starts refining the nearer fleeing Gu")
	_key(KEY_F5)
	_key(KEY_F9)
	var loaded = game.sim
	check(loaded != sim and loaded.event_state.wild_gu == hunt and loaded.committed_essence() == 36.0,
		"F5/F9 restores both fleeing Gu, exact progress and essence commitment")
	for frame in 50:
		sim.step(1.0 / 60.0)
		loaded.step(1.0 / 60.0)
	check(loaded.event_state.wild_gu.get("caught") == "item_ri_lightning_wing_gu" and loaded.run.weapons.size() == 2
		and loaded.run.snapshot() == sim.run.snapshot() and ArenaSnapshot.capture(loaded) == ArenaSnapshot.capture(sim),
		"resuming mid-refinement awards one equipped Gu and matches uninterrupted play")
	_key(KEY_F5)
	_key(KEY_F9)
	check(game.sim.event_state.wild_gu == loaded.event_state.wild_gu and game.sim.run.weapons == loaded.run.weapons
		and game.sim.committed_essence() == 0.0, "loading an already refined Gu cannot duplicate it")


func _test_boss_cast() -> void:
	desk.paused = false
	game.guigu_mode = true
	game.start_new_run(0, 0, 0, 909)
	var run = game.run
	run.wave = 5
	run.cult.zhuanshu = 2
	run.cult.zhenyuan = 500.0
	run.cult.zuida_zhenyuan = 500.0
	run.replace_weapon_in_slot(0, "weapon_ri_fire_snake", 1)
	run.add_item("item_ri_fuel_oil_gu")
	run.add_item("item_ri_fire_claw_gu", 4)
	desk._act("awk_confirm")
	var sim = game.sim
	sim.elapsed = sim.wave_duration * 0.48
	sim.time_left = sim.wave_duration - sim.elapsed
	sim.invuln_timer = 10.0
	var aim: Vector2 = sim.player_pos + Vector2(180, 0)
	sim.guigu_fire_held = true
	sim.step(0.05, Vector2.ZERO, true, aim)
	sim.guigu_fire_held = false
	check(sim.boss_spawned and not sim.projectiles.is_empty() and sim.trigger_right_skill(aim)
		and sim.is_channeling_km(), "save during a boss wave with a projectile and a channelled killer move")
	sim.step(0.05, Vector2.ZERO, true, aim)
	_key(KEY_F5)
	_key(KEY_F9)
	var loaded = game.sim
	check(loaded != sim and loaded.km_channel == sim.km_channel and loaded.boss_spawned
		and loaded.projectiles == sim.projectiles, "the boss and in-flight cast resume at the same instant")
	for frame in 60:
		sim.step(1.0 / 60.0)
		loaded.step(1.0 / 60.0)
	var id := "ri_fire_sea_twin_dragons_mortal_v1"
	check(loaded.run.km_cooldowns.get(id, 0.0) > 0.0 and loaded.run.snapshot() == sim.run.snapshot()
		and ArenaSnapshot.capture(loaded) == ArenaSnapshot.capture(sim), "the resumed cast applies cost, damage and cooldown once")
	_key(KEY_F5)
	_key(KEY_F9)
	check(game.run.km_cooldowns == loaded.run.km_cooldowns and game.run.log == loaded.run.log,
		"loading after a cast keeps the cooldown without announcing another unlock")


func _test_boss_phase2_resume() -> void:
	_start()
	game.run.wave = 5
	game.sim.enemies.clear()
	game.sim._spawn_enemy({"name": "雷冠头狼", "hp": 1000.0, "speed": 90.0, "kind": "boss"}, true)
	var b: Dictionary = game.sim.enemies[0]
	b["phase"] = 2
	b["boss_enraged"] = true
	b["phase_transition_t"] = 0.20
	b["phase2_cd"] = 1.5
	b["boss_arena_id"] = "qingmao"
	var snap := ArenaSnapshot.capture(game.sim)
	var restored = ArenaSnapshot.restore(game.run, snap)
	check(restored != null and int(restored.enemies[0].get("phase", 0)) == 2
		and absf(float(restored.enemies[0].get("phase_transition_t", 0.0)) - 0.20) < 0.001
		and str(restored.enemies[0].get("boss_arena_id", "")) == "qingmao",
		"boss phase 2 state persists across snapshot restore")
	# Legacy save missing phase fields backfills from boss_enraged
	var legacy := snap.duplicate(true)
	legacy["enemies"][0].erase("phase")
	legacy["enemies"][0].erase("phase_transition_t")
	legacy["enemies"][0].erase("phase2_cd")
	legacy["enemies"][0].erase("boss_arena_id")
	var legacy_restored = ArenaSnapshot.restore(game.run, legacy)
	check(legacy_restored != null and int(legacy_restored.enemies[0].get("phase", 0)) == 2
		and str(legacy_restored.enemies[0].get("boss_arena_id", "")) == "qingmao",
		"legacy boss snapshot backfills phase 2 from boss_enraged")


func _test_arenas() -> void:
	for idx in game.defs.arenas.size():
		desk.paused = false
		game.start_new_run(0, 0, idx, 9200 + idx)
		desk._act("awk_confirm")
		var sim = game.sim
		for i in 60:
			game.tick(1.0 / 60.0, Vector2.UP, false, Vector2.ZERO)
		game.run.gain_xp(game.run.xp_next)
		sim._spawn_enemy({"hp": 5000, "speed": 0.0}, false)
		var target: Dictionary = sim.enemies.back()
		target.pos = sim.player_pos + Vector2(95, 0)
		target.spawn_t = 0.0
		TenPaths.fire(sim, "wind", target.pos, 4.0, 250.0, false, {})
		TenPaths.fire(sim, "theft", target.pos, 5.0, 240.0, false, {})
		for i in 4:
			game.tick(1.0 / 60.0, Vector2.RIGHT, false, Vector2.ZERO)
		_key(KEY_F5)
		_key(KEY_F9)
		var restored = game.sim
		var arena: String = sim.run.arena_id
		check(restored != sim and restored.run.snapshot() == sim.run.snapshot() and
			ArenaSnapshot.capture(restored) == ArenaSnapshot.capture(sim), arena + " saves the live arena with pending XP")
		var jobs: Array = restored.weapon_runtime.ten_path_jobs
		check(is_same(jobs[0].effect.wind, jobs[1].effect.wind) and is_same(jobs[0].effect.hits, jobs[2].effect.hits)
			and is_same(jobs.back().effect.hooks[0].target, restored.enemies.back()), arena + " restores shared hits and live targets")
		for frame in 55:
			sim.step(1.0 / 60.0, Vector2.DOWN)
			restored.step(1.0 / 60.0, Vector2.DOWN)
			if frame == 2 and idx == 0:
				check(sim.fx_ten_paths == restored.fx_ten_paths, "a resumed wind strike updates its existing trail")
		check(sim.run.snapshot() == restored.run.snapshot() and ArenaSnapshot.capture(sim) == ArenaSnapshot.capture(restored),
			arena + " resolves pending attacks identically after loading")


func _test_compatibility() -> void:
	_start()
	game.run.cult.zhenyuan = 0.0
	var legacy := {"phase": "wave", "run": game.run.snapshot()}
	check(game.open_save(legacy) and game.phase_tag() == "wave" and game.run.cult.zhenyuan == 0.0,
		"an old wave starts with the saved resources and no second preparation")
	_key(KEY_F5)
	var prior = game.sim
	var bad: Dictionary = Save.read_data(desk.save_path)
	bad.battle.erase("time_left")
	check(not game.open_save(bad) and game.sim == prior and game.run == prior.run,
		"incomplete current saves do not replace a live game")
	bad = Save.read_data(desk.save_path)
	bad.resume_version = 99
	check(not game.open_save(bad) and game.sim == prior, "refuse an unsupported save version")
	bad = Save.read_data(desk.save_path)
	bad.battle.weapon_runtime.ten_path_jobs = [{"effect": {"hits": "bad"}}]
	check(not game.open_save(bad) and game.sim == prior, "reject malformed pending attacks before resuming")
	_key(KEY_F9)
	prior = game.sim
	bad = Save.read_data(desk.save_path)
	bad.run.shop_offers = ["invalid"]
	check(not game.open_save(bad) and game.sim == prior, "reject malformed stock before resuming")
	_key(KEY_F9)
	desk.paused = false
	prior = game.sim
	_finish_wave()
	var raw: Dictionary = game.run.snapshot()
	raw.refinement.natal_gu = {"type": "weapon", "slot": 5, "id": raw.weapons[0].id}
	var file := FileAccess.open(desk.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()
	_key(KEY_F9)
	check(game.phase_tag() == "shop" and game.run.is_weapon_natal(0) and game.run != prior.run,
		"old JSON saves recover a stale natal slot from its Gu id")
	check(not game.open_save({"phase": "shop", "run": raw, "orbit": {"slots": []}})
		and game.run.is_weapon_natal(0), "a broken furnace cannot overwrite the current run")


func _test_restored_scene() -> void:
	_start(0)
	game.guigu_mode = true
	for i in 95:
		game.tick(1.0 / 60.0, Vector2.LEFT, true, Vector2(430, 400))
	_key(KEY_F5)
	var before = game.sim
	var cursor := Vector2(430, 400)
	var before_aim: Vector2 = game._screen_to_world(cursor, game.last_vp)
	game.pending_dash = true
	game.pending_right_skill = Vector2(660, 400)
	_key(KEY_F9)
	check(game.sim != before and not game.pending_dash and not game.pending_right_skill.is_finite(),
		"reloading discards input queued just before F9")
	check(game._screen_to_world(cursor, game.last_vp).is_equal_approx(before_aim),
		"aim maps to the saved player position before the first redraw")
	for layout in game.BATTLE_HUD.LABELS.size():
		game.hud_layout = layout
		desk.queue_redraw()
		await process_frame
		await process_frame
		check(desk.paused and game.sim.elapsed == before.elapsed and game.motion.player == before.player_pos,
			"layout %d shows the saved player while paused" % layout)
		if "--capture" in OS.get_cmdline_user_args():
			var image := root.get_texture().get_image()
			check(not image.is_empty() and image.save_png("user://resume-battle-%d.png" % layout) == OK,
				"capture restored HUD %d" % layout)
	_key(KEY_ESCAPE)
	game.step_wave(desk)
	check(not desk.paused and game.sim.elapsed > before.elapsed, "the loaded arena advances again after escape")
