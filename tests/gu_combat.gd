extends SceneTree

const Main = preload("res://app/main.tscn")
const Run = preload("res://rules/brotato/run_state.gd")
const Arena = preload("res://rules/brotato/arena_sim.gd")
const Snapshot = preload("res://rules/brotato/arena_snapshot.gd")
const Wild = Arena.WILD_GU
const Combat = Arena.CANON_COMBAT
const Gu = Arena.WEAPON_KM
const Cult = Arena.CULT_V2
const FANG := "character_ri_fang_yuan_proto"
const BAI := "character_ri_bai_ning_bing"
const BOAR := "weapon_ri_white_boar_gu"
const MOON := "weapon_ri_moon_blade"
const SHIELD := "weapon_ri_thunder_shield"
const WING := "item_ri_lightning_wing_gu"

var desk
var game
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	desk = Main.instantiate()
	root.add_child(desk)
	desk.get_window().focus_exited.disconnect(desk._blur)
	desk.set_physics_process(false)
	desk.bgm_player.enabled = false
	desk.combat_audio.enabled = false
	game = desk.brotato
	_test_hosts()
	_test_refining()
	_test_channel()
	_test_recipes()
	_test_starters()
	if "--hunt" in OS.get_cmdline_user_args():
		_test_live_hunts()
	if "--sword-hunt" in OS.get_cmdline_user_args():
		_test_sword_hunts()
	await _test_scene()
	desk.queue_free()
	await process_frame
	print("GU_COMBAT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _arena(hero := FANG, weapon := MOON, arena := "qingmao", wave := 1) -> Arena:
	var run := Run.new(game.defs, hero, weapon, arena, 438)
	run.awakening_pending = false
	run.wave = wave
	var sim := Arena.new(run)
	sim.km_channel_enabled = true
	sim.combat_mode = "guigu"
	sim.spawn_acc = -999.0
	sim.cached_stats.dodge = 0
	return sim


func _restore(sim: Arena) -> Arena:
	var run := Run.new(game.defs, FANG, MOON, "qingmao", 123)
	check(run.restore(sim.run.snapshot(), true), "run snapshot")
	return Snapshot.restore(run, Snapshot.capture(sim))


func _host(sim: Arena) -> Dictionary:
	sim.elapsed = 2.1
	sim.time_left = sim.wave_duration - sim.elapsed
	sim.spawn_acc = 0.95
	sim._tick_spawner(0.01)
	sim.spawn_acc = -999.0
	var enemy: Dictionary = sim.enemies[0]
	enemy.pos = sim.player_pos + Vector2(220, 0)
	enemy.spawn_t = 0.0
	return enemy


func _release(sim: Arena) -> void:
	var enemy := _host(sim)
	sim._damage_enemy(enemy, 99999, false, false)
	sim.player_pos = sim.event_state.wild_gu.fleeing[0].pos


func _test_hosts() -> void:
	for map in game.defs.arenas:
		var sim := _arena(FANG, MOON, map.id)
		var host := _host(sim)
		var hunt: Dictionary = sim.event_state.wild_gu
		check(host.uid == hunt.host and host.has("gu_guard"), map.id + " natural carrier")
		for id in Wild.PAIRS[map.id]:
			check(sim.run.is_utility_gu(id) and game.defs.items_by_id.has(id), "valid reward " + id)
		var before := float(host.hp)
		sim._damage_enemy(host, before * 0.5, false, false)
		check(is_equal_approx(float(host.hp), before * 0.6) and hunt.fleeing.is_empty(), "host protected")
		sim._damage_enemy(host, before * 0.4, false, false)
		check(host.hp > 0 and not host.has("gu_guard") and hunt.fleeing.size() == 2, "low hp releases pair")
		check(sim.banner_timer <= 0 or not sim.banner_text.contains("追蛊按 F"), "no stale carrier hint after escape")
		sim._damage_enemy(host, 9000, false, false)
		check(hunt.fleeing.size() == 2 and not Wild.try_refine(sim), "no duplicate or distant capture")
		for i in 141:
			Wild.tick(sim, 0.05)
		check(hunt.fleeing.is_empty() and not Wild.try_refine(sim), "escaped pair")
		var boss_sim := _arena(FANG, MOON, map.id, 5)
		boss_sim.elapsed = boss_sim.wave_duration * 0.50
		boss_sim._tick_spawner(0.01)
		var boss: Dictionary = boss_sim.enemies[0]
		check(boss.is_boss and boss_sim.event_state.wild_gu.host == boss.uid, "boss hosts pair")
		boss_sim.apply_burn(boss, 1.0, 99999.0)
		boss_sim._tick_enemies(0.05)
		check(boss_sim.event_state.wild_gu.fleeing.size() == 2, "fatal periodic hit releases pair")
	var quiet := _arena(FANG, MOON, "qingmao", 2)
	_host(quiet)
	check(not quiet.event_state.has("wild_gu"), "ordinary wave unchanged")
	var intact := _arena()
	var carrier := _host(intact)
	check(_restore(intact) != null, "an active host can be resumed")
	var orphaned := Snapshot.capture(intact)
	orphaned.enemies.clear()
	check(Snapshot.restore(intact.run, orphaned) == null, "missing host is rejected")
	intact.banner_text = "其他战场事件"
	intact.banner_timer = 2.0
	intact._damage_enemy(carrier, 99999, false, false)
	check(intact.banner_timer == 2.0 and intact.banner_text == "其他战场事件", "release preserves independent announcements")
	var dogs := _arena(FANG, MOON, "sancha")
	var dog := _host(dogs)
	dog.kind = "hound_tank"
	dog.pos = dogs.player_pos + Vector2(80, 0)
	dog.hp = dog.max_hp * 0.4
	for i in 12:
		Arena.EVENTS.tick_events(dogs, 0.05)
	check(dogs.enemies.is_empty() and dogs.allies.size() == 1 and dogs.run.wave_kills == 0
		and dogs.event_state.wild_gu.fleeing.size() == 2, "taming releases both Gu without a phantom kill")


func _test_refining() -> void:
	var sim := _arena()
	_release(sim)
	sim.run.cult.zhenyuan = 10.0
	check(not Wild.try_refine(sim) and sim.run.weapons.size() == 1, "insufficient essence")
	sim.run.cult.zhenyuan = 100.0
	sim.run.cult.purified_essence = 20.0
	check(Wild.try_refine(sim) and not Wild.try_refine(sim) and sim.run.weapons[1].id == SHIELD
		and sim.run.cicada_uses == 0 and is_equal_approx(Cult.get_purified_essence(sim.run.cult), 5.0),
		"cicada instant, once only, purified essence first")
	var loaded := _restore(sim)
	check(loaded != null and loaded.weapon_cds.size() == 2 and loaded.trigger_defense_gu(), "immediately usable on reload")
	sim._resolve_player_death()
	var back: Arena = sim.rewind_with_cicada()
	check(back.run.weapons.size() == 1 and not back.event_state.has("wild_gu") and back.km_channel_enabled
		and back.combat_mode == "guigu", "rewind undoes capture and preserves mode")
	var full := _arena()
	full.run.add_weapon("item_ri_jade_skin_gu")
	full._sync_weapon_arrays()
	_release(full)
	check(Wild.try_refine(full) and full.run.items.get(SHIELD, 0) == 1 and full.run.weapons[1].id == "item_ri_jade_skin_gu",
		"occupied slot stays intact")
	var other := _arena(BAI)
	_release(other)
	var hunt: Dictionary = other.event_state.wild_gu
	other.player_pos = hunt.fleeing[1].pos
	check(Wild.try_refine(other) and Wild.refining(other) and not other.trigger_right_skill(), "non-cicada takes time")
	other._hurt_player(1, other.player_pos - Vector2.RIGHT * 10)
	check(not Wild.refining(other) and other.run.weapons.size() == 1, "unguarded hit interrupts")
	check(Wild.try_refine(other), "can retry")
	other.player_pos += Vector2.RIGHT * 150
	Wild.tick(other, 0.05)
	check(not Wild.refining(other), "range breaks channel")
	other.player_pos = hunt.fleeing[1].pos
	check(other.trigger_defense_gu() and Wild.try_refine(other), "guard before capture")
	other._hurt_player(1, other.player_pos - Vector2.RIGHT * 10)
	Wild.tick(other, 0.3)
	loaded = _restore(other)
	check(Wild.refining(loaded) and loaded.event_state.wild_gu == hunt, "guarded refinement survives save")
	var damaged := Snapshot.capture(other)
	damaged.event_state.wild_gu.target = 5
	check(Snapshot.restore(other.run, damaged) == null, "reject invalid capture target")
	damaged = Snapshot.capture(other)
	damaged.event_state.wild_gu.fleeing[0].id = "invalid"
	check(Snapshot.restore(other.run, damaged) == null, "reject unknown Gu before display")
	for i in 12:
		Wild.tick(loaded, 0.05)
		Wild.tick(other, 0.05)
	check(loaded.run.snapshot() == other.run.snapshot() and loaded.run.weapons[1].id == WING and
		loaded.trigger_dash(Vector2.RIGHT) and loaded.weapon_cds[1] > 0, "resumed wing works on dash")
	var last := _arena(BAI)
	_release(last)
	var duration := Wild.refine_duration(last)
	var clock: Dictionary = last.event_state.wild_gu
	clock.left = duration - 0.01
	check(not Wild.try_refine(last) and last.committed_essence() == 0.0, "too late to finish before escape")
	clock.left = duration
	last.time_left = duration - 0.01
	check(not Wild.try_refine(last), "too late to finish before wave end")
	last.time_left = duration
	check(Wild.try_refine(last), "exact duration still enough")
	Wild.tick(last, duration)
	check(clock.get("caught") == SHIELD, "finishes exactly at the deadline")
	var ended := _arena(BAI)
	_release(ended)
	Wild.try_refine(ended)
	ended._resolve_player_death()
	Wild.tick(ended, 1.0)
	check(ended.run.weapons.size() == 1, "cannot finish after death")


func _ice() -> Arena:
	var sim := _arena(BAI, "weapon_ri_ice_blade")
	sim.run.add_item("item_ri_fierce_wind_gu")
	sim.run.add_item("item_ri_revolving_heel_gu")
	sim.cached_stats = sim.run.compute_stats()
	sim.cached_stats.dodge = 0
	return sim


func _test_channel() -> void:
	var sim := _ice()
	var km: Dictionary = sim.run.killer_moves[0]
	var cost := Gu.killer_move_cost(sim.run.cult, km)
	sim.combat_mode = "auto"
	sim.weapon_cds[0] = 3.0
	sim._spawn_enemy({"hp": 9999.0, "speed": 0}, false)
	sim.enemies[0].pos = sim.player_pos + Vector2(60, 0)
	sim.run.cult.zhenyuan = cost + 1.0
	sim.gu_momentum = 95
	Arena.CAST_SCHED.tick_weapons_and_kms(sim, 0.01, false, Vector2.ZERO)
	check(not sim.is_channeling_km(), "auto waits for a gap in melee")
	sim.enemies[0].pos = sim.player_pos + Vector2(200, 0)
	Arena.CAST_SCHED.tick_weapons_and_kms(sim, 0.01, false, Vector2.ZERO)
	check(sim.is_channeling_km() and sim.active_kms.is_empty() and not sim._spend_essence(2)
		and not sim.trigger_right_skill(), "auto channels and reserves cost without fallback")
	var legacy := Snapshot.capture(sim)
	legacy.km_channel.erase("cost")
	var migrated := Snapshot.restore(sim.run, legacy)
	check(migrated != null and migrated.committed_essence() == cost, "legacy channel gets its reserve on load")
	for stage in 3:
		var trial := _restore(sim)
		trial.km_channel.elapsed = (stage + 0.5) * trial.km_channel.duration / 3.0
		check(Combat.channel_stage(trial) == stage, "correct component")
		var before := Cult.get_equivalent_essence(trial.run.cult)
		trial._trigger_km_backlash()
		check(is_equal_approx(before - Cult.get_equivalent_essence(trial.run.cult), cost * 0.2 * (stage + 1)),
			"stage-dependent backlash")
	sim._tick_km_channel(2.0)
	check(sim.active_kms.size() == 1 and sim.gu_momentum == 0.0 and sim.run.km_cooldowns[km.id] > 0
		and is_equal_approx(Cult.get_equivalent_essence(sim.run.cult), 1.0), "auto cast pays once")
	var initial := float(sim.active_kms[0].radius)
	Gu.tick_active_kms(sim, 0.26)
	check(float(sim.active_kms[0].radius) > initial, "ice storm gathers force")
	var manual := _ice()
	check(not manual.trigger_killer_move(3), "empty hotkey does not trigger a different move")


func _test_recipes() -> void:
	for km in game.defs.killer_moves:
		var parts: Array = km.required_gu
		var run := Run.new(game.defs, FANG, parts[0].gu_id, "qingmao", 440)
		run.cult.zhuanshu = 3
		run.weapons[0].tier = int(parts[0].count) - 1
		for part in parts.slice(1):
			run.add_item(part.gu_id, int(part.count))
		var sim := Arena.new(run)
		sim.km_channel_enabled = true
		sim.weapon_cds[0] = 3.0
		sim._spawn_enemy({"hp": 5000, "speed": 0}, false)
		sim.enemies[0].pos = sim.player_pos + Vector2.RIGHT * 130
		Arena.CAST_SCHED.tick_weapons_and_kms(sim, 0.01, false, Vector2.ZERO)
		check(sim.is_channeling_km() and sim.km_channel.km.id == km.id, "auto starts " + km.name)
		if sim.is_channeling_km():
			sim._tick_km_channel(2.0)
			check(not sim.is_channeling_km() and run.km_cooldowns[km.id] > 0.0, "release " + km.name)


# Optional end-to-end pilot. Use real spawns, resources, cooldowns and movement.
func _test_live_hunts() -> void:
	var attempts := 0
	for map in game.defs.arenas:
		for hero in game.defs.characters:
			for weapon in hero.starting_weapons:
				var run := Run.new(game.defs, hero.id, weapon, map.id, 740 + attempts)
				var sim := Arena.new(run)
				sim.visual_fx_enabled = false
				sim.km_channel_enabled = true
				attempts += 1
				for tick in 1000:
					var hunt: Dictionary = sim.event_state.get("wild_gu", {})
					if sim.player_dead or sim.wave_over or hunt.has("caught"):
						break
					sim.step(0.025, _hunt_move(sim, hunt))
				check(sim.event_state.get("wild_gu", {}).has("caught"), "%s / %s / %s" % [map.id, hero.id, weapon])
	print("First-wave hunt scenarios: ", attempts)


# Give each starter the same three seeds per map and keep playing after capture.
func _test_sword_hunts() -> void:
	const HEI := "character_ri_hei_lou_lan"
	for pair in [[BAI, Gu.SWORDS.SWORD], [BAI, Gu.SWORDS.FLYING], [HEI, Gu.SWORDS.BLADE],
			[BAI, "weapon_ri_ice_blade"], [HEI, BOAR]]:
		var attempts := 0
		var caught := 0
		var survived := 0
		for map in game.defs.arenas:
			var cleared := false
			for i in 3:
				var seed_id := 817 + attempts
				var sim := Arena.new(Run.new(game.defs, pair[0], pair[1], map.id, seed_id))
				sim.visual_fx_enabled = false
				sim.km_channel_enabled = true
				attempts += 1
				for tick in 1200:
					if sim.player_dead or sim.wave_over:
						break
					var hunt: Dictionary = sim.event_state.get("wild_gu", {})
					if not hunt.has("caught"):
						sim.step(0.025, _hunt_move(sim, hunt))
						continue
					var near := sim._nearest_enemy(sim.player_pos, 100.0)
					if not near.is_empty():
						if sim.base_guard_cd <= 0.0:
							sim.trigger_defense_gu()
						if sim.right_skill_cd <= 0.0:
							sim.trigger_right_skill(near.pos)
					sim.step(0.025, Vector2.from_angle(sim.elapsed * 1.45))
				var captured: bool = sim.event_state.get("wild_gu", {}).has("caught")
				var alive := sim.wave_over and not sim.player_dead
				caught += int(captured)
				survived += int(alive)
				cleared = cleared or (captured and alive)
				if not alive or not captured:
					print("%s / %s / seed %d caught=%s survived=%s" % [pair[1], map.id, seed_id, captured, alive])
			check(cleared, "caught and survived at least once: %s / %s" % [pair[1], map.id])
		print("%s n=%d survived=%d caught=%d" % [pair[1], attempts, survived, caught])


func _hunt_move(sim: Arena, hunt: Dictionary) -> Vector2:
	if hunt.is_empty():
		return Vector2.ZERO
	if not hunt.fleeing.is_empty():
		if Wild.nearest(sim) < 0:
			return sim.player_pos.direction_to(hunt.fleeing[1].pos)
		if not Wild.refining(sim):
			sim.trigger_defense_gu()
			Wild.try_refine(sim)
		return Vector2.ZERO
	for e in sim.enemies:
		if e.uid != hunt.host:
			continue
		var distance := sim.player_pos.distance_to(e.pos)
		var approach := sim.player_pos.direction_to(e.pos)
		if distance < 115 and sim.base_guard_cd <= 0 and sim.run.find_role_slot("defense") < 0:
			sim.trigger_defense_gu()
		if distance < 285 and sim.divine_charge >= 100:
			sim.trigger_divine_skill()
		if distance < 130 and sim.right_skill_cd <= 0 and sim.run.find_role_slot("attack") >= 0:
			sim.trigger_right_skill(e.pos)
		return approach if distance > 85 else (-approach if distance < 67 else Vector2.ZERO)
	return Vector2.ZERO


func _test_starters() -> void:
	for mode in ["auto", "guigu"]:
		var fists := _arena(FANG, SHIELD)
		fists.combat_mode = mode
		fists.guigu_fire_held = mode == "guigu"
		fists._spawn_enemy({"hp": 5, "speed": 0}, false)
		fists.enemies[0].pos = fists.player_pos + Vector2(50, 0)
		fists.step(0.05, Vector2.ZERO, mode == "guigu", fists.enemies[0].pos)
		check(fists.brawl_hits == 1 and fists.enemies.is_empty() and fists.stamina == 88, "unarmed " + mode)
	var ice := _arena(BAI, "weapon_ri_ice_blade")
	ice._spawn_enemy({"hp": 999, "speed": 0}, false)
	ice.enemies[0].pos = ice.player_pos - Vector2(175, 0)
	check(ice.trigger_right_skill(ice.player_pos + Vector2(60, 0)) and ice.projectiles.is_empty()
		and ice.enemies[0].slow_ratio >= 0.45 and ice.enemies[0].hp < 999, "ice cuts behind the caster")
	var sim := _arena()
	var run = sim.run
	var base := float(run.effective_weapon_stats(0, sim.cached_stats).damage)
	for count in 2:
		run.add_item("item_ri_little_light_gu")
		check(is_equal_approx(float(run.effective_weapon_stats(0, sim.cached_stats).damage), base * 1.20), "light buff does not stack")
	sim.gu_momentum = 60.0
	check(sim.trigger_right_skill(sim.player_pos + Vector2.RIGHT * 200) and sim.projectiles.size() == 1
		and sim.delayed_effects.size() == 2, "moon cuts launch in sequence")
	var loaded := _restore(sim)
	loaded.facing_dir = Vector2.DOWN
	loaded._tick_delayed_effects(0.14)
	loaded._tick_delayed_effects(0.14)
	check(loaded.projectiles.size() == 3 and loaded.projectiles[2].vel.normalized() == Vector2.RIGHT
		and loaded.delayed_effects.is_empty(), "moon follow-ups keep direction across a save")
	var b := _arena(FANG, BOAR)
	var start := int(b.cached_stats.melee_damage)
	for wave in range(1, 5):
		b.run.wave = wave
		b = Arena.new(b.run)
		var ws: Dictionary = b.run.effective_weapon_stats(0, b.cached_stats)
		var target := {"pos": b.player_pos + Vector2(80, 0)}
		Gu.fire_weapon(b, 0, b.run.weapons[0], ws, target)
		check(b.projectiles.is_empty() and not b.weapon_runtime.has("boar_training"), "no training for empty swings")
		b._spawn_enemy({"hp": 999999, "speed": 0}, false)
		b.enemies[0].pos = target.pos
		for i in 12:
			Gu.fire_weapon(b, 0, b.run.weapons[0], ws, target)
		check(b.projectiles.size() == 6 and b.run.cult.boar_strength == mini(wave, 3), "boar training capped per wave and run")
	b.run.add_item("item_ri_all_out_effort_gu_proto")
	for i in 2:
		Gu.fire_weapon(b, 0, b.run.weapons[0], b.run.effective_weapon_stats(0, b.cached_stats), b.enemies[0])
	check(b.projectiles.size() == 8, "all-out effort always manifests")
	b.run.gold = 120
	b.run.refinement.materials = {"mortal": 6}
	b.run.add_item("item_ri_jade_skin_gu")
	var recipe: Dictionary = b.run.ext.recipes_full.canon_fusion.filter(func(r): return r.id == "white_jade")[0]
	var session: Dictionary = b.run.begin_orbit_refinement(recipe, {"style":"human", "weapon_slot":0})
	check(session.get("ok", false), "can fuse trained white boar with jade skin")
	if session.get("ok", false):
		for ring in session.slots:
			ring.angle = -PI * 0.5
			Run.REFINE.trigger_drop(session)
		var outcome: Dictionary = b.run.finish_orbit_refinement(session, 0.001)
		check(outcome.status == "success" and b.run.weapons.size() == 1 and b.run.weapons[0].id == "item_ri_white_jade_gu",
			"white jade consumes both ingredients")
	b = Arena.new(b.run)
	loaded = _restore(b)
	check(loaded.cached_stats.melee_damage == start + 3, "body keeps strength after fusion and reload")
	var burst := _arena(FANG, BOAR)
	burst.gu_momentum = 60
	check(burst.trigger_right_skill(burst.player_pos + Vector2.RIGHT * 250) and burst.projectiles.size() == 1,
		"empowered boar charge summons the phantom")


func _frame(label: String) -> void:
	desk.queue_redraw()
	await process_frame
	await process_frame
	if "--capture" in OS.get_cmdline_user_args():
		var shot := root.get_texture().get_image()
		check(shot.save_png("user://gu-" + label + ".png") == OK, "capture " + label)


func _capture_live_hunt() -> void:
	var run := Run.new(game.defs, BAI, "weapon_ri_ice_blade", "qingmao", 745)
	var sim := Arena.new(run)
	sim.km_channel_enabled = true
	game.run = run
	game.sim = sim
	game.guigu_mode = false
	game.hud_layout = 0
	for tick in 1000:
		var hunt: Dictionary = sim.event_state.get("wild_gu", {})
		if sim.player_dead or sim.wave_over or hunt.has("caught"):
			break
		game.motion.before_step(sim, true)
		sim.step(0.025, _hunt_move(sim, hunt))
		game.motion.after_step(sim, 0.025)
		if Wild.refining(sim) and hunt.progress > 0.45:
			game.motion.sample(sim, 1.0)
			await _frame("refining")
			check(not game.hits.any(func(h): return h.id == "hud_wild_gu" and h.enabled),
				"no second F button during live refinement")
			game.guigu_mode = true
			return
	check(false, "live refinement frame reached")


func _test_scene() -> void:
	var sim := _arena()
	game.phase = game.Phase.WAVE
	if "--capture" in OS.get_cmdline_user_args():
		await _capture_live_hunt()
	game.run = sim.run
	game.sim = sim
	var enemy := _host(sim)
	enemy.pos = sim.player_pos + Vector2(195, -95)
	game.motion.sync_if_needed(sim)
	await _frame("host")
	sim._damage_enemy(enemy, 99999, false, false)
	for i in 24:
		Wild.tick(sim, 0.05)
		sim._tick_fx(0.05)
		sim.elapsed += 0.05
		sim.time_left -= 0.05
	sim.banner_timer = 0
	sim.player_pos = sim.event_state.wild_gu.fleeing[0].pos - Vector2(75, 0)
	game.sim = sim
	for layout in 3:
		game.hud_layout = layout
		game.depth_25d = layout != 1
		game.show_fx = layout != 1
		await _frame("hunt-%d" % layout)
		check(game.hits.any(func(h): return h.id == "hud_wild_gu" and h.enabled), "capture button in layout %d" % layout)
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = KEY_F
	desk._input(event)
	check(sim.run.find_role_slot("defense") >= 0, "F capture through actual input")
	await _frame("caught")
	check(sim.trigger_defense_gu(), "fresh shield ready in battle")
	await _frame("guard")
	check(game.hits.any(func(h): return h.id == "hud_defense_gu" and h.enabled),
		"basic guard remains clickable while equipped defense is on cooldown")
	check(sim.trigger_defense_gu() and sim.base_guard_cd > 0, "Q falls back to stamina")
	sim = _ice()
	game.run = sim.run
	game.sim = sim
	sim.trigger_defense_gu()
	sim.trigger_killer_move(0)
	sim._tick_km_channel(sim.km_channel.duration * 0.53)
	await _frame("channel")
	check(not game.hits.any(func(h): return h.id == "hud_dash" and h.enabled),
		"one-mind channel disables dash")
	game.tut_ui.tutorial_open = true
	game.tut_ui.chapter_idx = 0
	await _frame("guide")
