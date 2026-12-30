extends RefCounted

# 南疆问道 · 闯关清剿与传送门模拟（独立于秘境守擂波次逻辑）

const RUN_STATE = preload("res://rules/brotato/run_state.gd")
const ARENA_SIM = preload("res://rules/brotato/arena_sim.gd")
const ENEMY_AI = preload("res://rules/brotato/enemy_ai.gd")
const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")
const DUNGEON_STATE = preload("res://rules/dungeon/dungeon_state.gd")
const DUNGEON_EVENTS = preload("res://rules/dungeon/dungeon_events.gd")
const WILD_GU = preload("res://rules/brotato/wild_gu.gd")
const LUCK_AMBUSH = preload("res://rules/brotato/luck_ambush.gd")
const ARENA_SNAPSHOT = preload("res://rules/brotato/arena_snapshot.gd")
const SAVE = preload("res://adapters/save.gd")
const TX = preload("res://rules/brotato/meta_transaction.gd")

const PORTAL_INTERACT_RADIUS := 152.0
const SHRINE_RADIUS := 205.0

var run
var state := DUNGEON_STATE.new()
var sim

var spawn_left := 0
var elites_left := 0
var boss_pending := false
var spawn_acc := 0.0
var spawn_interval := 0.55
var max_alive := 10
var near_portal_idx := -1
var room_banner := ""
var room_banner_timer := 0.0
var campaign_won := false
var player_dead := false
var meta_outbox: Dictionary = {}
# The paid session belongs to the expedition, never to the transient menu.
var orbit: Dictionary = {}
# One immutable, post-spawn combat opener. Never contains the enclosing save.
var _room_opener: Dictionary = {}
var _entered_room_index := 0
var _rewound_battle_serial := -1


func start_expedition(defs, char_id: String, weapon_id: String, start_arena_id: String,
		difficulty_id: String, seed_val: int, combat_audio = null, dao_mode: String = "casual") -> void:
	state = DUNGEON_STATE.new()
	var rng_init := RandomNumberGenerator.new()
	rng_init.seed = seed_val
	state.init_expedition(start_arena_id, rng_init)
	run = RUN_STATE.new(defs, char_id, weapon_id, state.arena_id, seed_val, difficulty_id, dao_mode)
	run.game_mode = "dungeon"
	run.awakening_pending = false
	state.start_weapon_id = str(run.weapons[0]["id"])
	campaign_won = false
	player_dead = false
	meta_outbox = {}
	orbit = {}
	sim = null
	_room_opener.clear()
	_entered_room_index = 0
	_rewound_battle_serial = -1
	enter_current_room(combat_audio)


func enter_current_room(combat_audio = null) -> void:
	# Re-entering a UI or repeating a transition must never reroll a room.
	if _entered_room_index == state.room_index() or campaign_won or player_dead or not orbit.is_empty():
		return
	_entered_room_index = state.room_index()
	_room_opener.clear()
	var previous_hp: float = sim.hp if sim != null else -1.0
	run.arena_id = state.arena_id
	run.arena = run.defs.arenas_by_id.get(state.arena_id, run.arena)
	run.wave = state.effective_wave_index()
	run.cult["dungeon_room_index"] = state.room_index()
	run.cult["dark_limit_unsealed"] = false

	if state.is_safe_room():
		if state.room_type == "shop_room":
			run.refinement.caravan_buys_wave = 0
		# No wave prep, soul/feeding/injury clock, or random battle events in a rest room.
		sim = ARENA_SIM.new(run, ARENA_SIM.Start.RESUME)
		sim.cached_stats = run.compute_stats()
		sim.hp = float(sim.cached_stats.get("max_hp", 15))
		if previous_hp >= 0.0:
			sim.hp = minf(sim.hp, previous_hp)
		sim.wave_duration = run.wave_duration()
		sim.time_left = sim.wave_duration
		sim._sync_weapon_arrays()
		sim.event_state["arena_id"] = run.arena_id
	else:
		state.battle_serial += 1
		sim = ARENA_SIM.new(run, ARENA_SIM.Start.NEW_WAVE)
		# Dungeon rewind eligibility is owned by the actual battle serial, not run.wave.
		sim._cicada_checkpoint.clear()
		sim._cicada_rng_state = 0
		sim._cicada_rewind_pending = false
		if previous_hp >= 0.0:
			sim.hp = minf(sim.hp, previous_hp)
	sim.external_spawner = true
	sim.km_channel_enabled = true
	sim.player_pos = Vector2(ARENA_SIM.HALF.x, ARENA_SIM.ARENA_SIZE.y * 0.72)
	sim.facing_dir = Vector2.UP
	sim.event_state["major_active"] = false
	sim.event_state.erase("bounty")

	if combat_audio != null:
		combat_audio.bind_arena(sim)

	var diff: Dictionary = DIFFICULTY.profile(str(run.difficulty_id))
	var quota: Dictionary = state.room_quota(diff)
	spawn_left = int(quota["total"])
	elites_left = int(quota["elites"])
	boss_pending = bool(quota["has_boss"])
	spawn_interval = float(quota["spawn_interval"])
	max_alive = int(quota["max_alive"])
	spawn_acc = 0.0
	near_portal_idx = -1
	state.room_cleared = false
	state.next_portals.clear()

	if spawn_left <= 0 and not boss_pending:
		_settle_room(true, "安全休整 · 气血已恢复，循蝶迹北行")
	else:
		var opener := mini(spawn_left, 4)
		for _i in range(opener):
			_spawn_one_regular()
		if boss_pending:
			_spawn_chapter_boss()
		if state.chapter == 1 and not sim.enemies.is_empty():
			var wg_done: Dictionary = run.cult.get("wild_gu_rooms", {}) if run.cult.get("wild_gu_rooms") is Dictionary else {}
			if state.room == 1 or (state.room == 2 and wg_done.is_empty()):
				WILD_GU.bind_host_dungeon(sim, sim.enemies[0], state.room_index())
		room_banner = "第 %d 章 · 第 %d/%d 房 · %s" % [
			state.chapter, state.room, DUNGEON_STATE.ROOMS_PER_CHAPTER, str(state.room_info()["name"])
		]
		if state.chapter == 4 and state.room == 1:
			room_banner += " · 跨中洲天梯山传承"
		room_banner_timer = 2.6
		LUCK_AMBUSH.try_schedule_dungeon(self)
		if _can_rewind():
			_room_opener = _capture_frame()


func remaining_enemies() -> int:
	if sim == null:
		return 0
	var incoming: bool = sim.event_state.get("ambush", {}).get("state") == "scheduled"
	return sim.enemies.size() + spawn_left + int(boss_pending) + int(incoming)


func step(dt: float, move_vec: Vector2, aim_on: bool, world_aim: Vector2,
		dash_pressed: bool = false, right_world: Vector2 = Vector2.INF) -> void:
	if sim == null or campaign_won or player_dead or not orbit.is_empty():
		return
	var sdt := minf(0.05, maxf(0.0, dt))
	if room_banner_timer > 0.0:
		room_banner_timer = maxf(0.0, room_banner_timer - sdt)

	# Cleared rooms are transit/rest spaces. Combat events and pickups must not
	# run after settlement (or spawn rewards in rest rooms).
	if state.room_cleared:
		sim.elapsed += sdt
		sim.manual_aim_active = false
		sim.aim_world_pos = Vector2.ZERO
		sim.dash_timer = 0.0
		var movement := move_vec.limit_length(1.0)
		sim.player_vel = movement * float(sim.cached_stats.get("move_speed", 200.0))
		if not movement.is_zero_approx():
			sim.facing_dir = movement.normalized()
		sim.player_pos = (sim.player_pos + sim.player_vel * sdt).clamp(
			Vector2(28, 28), sim.arena_rect.size - Vector2(28, 28))
		sim._tick_fx(sdt)
		_update_portal_proximity()
		return
	if right_world.is_finite():
		sim.trigger_right_skill(right_world)
	if awaiting_wild_gu():
		sim.elapsed += sdt
		sim.manual_aim_active = false
		sim.aim_world_pos = Vector2.ZERO
		sim.dash_timer = maxf(0.0, sim.dash_timer - sdt)
		var wmv := move_vec.limit_length(1.0)
		sim.player_vel = wmv * float(sim.cached_stats.get("move_speed", 200.0))
		if not wmv.is_zero_approx():
			sim.facing_dir = wmv.normalized()
		sim.player_pos = (sim.player_pos + sim.player_vel * sdt).clamp(
			Vector2(28.0, 28.0), sim.arena_rect.size - Vector2(28.0, 28.0)
		)
		WILD_GU.tick(sim, sdt)
		sim._tick_fx(sdt)
		if not WILD_GU.has_fleeing(sim):
			_on_combat_room_cleared()
		return
	sim.step(sdt, move_vec, aim_on, world_aim, dash_pressed)

	# Check death before spawning or granting the final room rewards.
	if sim.player_dead:
		if _rewind_room():
			return
		player_dead = true
		_room_opener.clear()
		_prepare_terminal()
		return

	_tick_spawner(sdt)
	if remaining_enemies() == 0:
		if WILD_GU.has_fleeing(sim):
			room_banner = "敌妖已清 · 仍有逃散野蛊：按 [F] 炼化，或点「放弃并结算」"
			room_banner_timer = 0.5
		else:
			_on_combat_room_cleared()


func _tick_spawner(dt: float) -> void:
	if spawn_left <= 0 and not boss_pending:
		return
	spawn_acc += dt
	while spawn_acc >= spawn_interval and spawn_left > 0 and sim.enemies.size() < max_alive:
		spawn_acc -= spawn_interval
		_spawn_one_regular()
	if boss_pending and sim.enemies.size() < max_alive:
		_spawn_chapter_boss()


func _spawn_one_regular() -> void:
	var roster: Array = run.arena.get("enemies", [])
	if roster.is_empty() or spawn_left <= 0:
		spawn_left = 0
		return
	spawn_left -= 1
	var tmpl: Dictionary = {}
	if elites_left > 0:
		elites_left -= 1
		for item in roster:
			if str(item.get("kind", "")) == "elite":
				tmpl = (item as Dictionary).duplicate(true)
				break
		if tmpl.is_empty():
			tmpl = (roster[roster.size() - 1] as Dictionary).duplicate(true)
			tmpl["kind"] = "elite"
	else:
		tmpl = (roster[run.rng.randi_range(0, roster.size() - 1)] as Dictionary).duplicate(true)
	ENEMY_AI.spawn_enemy(sim, tmpl, false)


func _spawn_chapter_boss() -> void:
	var roster: Array = run.arena.get("enemies", [])
	if roster.is_empty():
		boss_pending = false
		return
	boss_pending = false
	var b_tmpl := {
		"name": str(run.arena.get("boss", "荒兽首领")),
		"icon": str(run.arena.get("boss_icon", roster[0].get("icon", ""))),
		"kind": "boss",
		"attacks": run.arena.get("boss_attacks", ENEMY_AI.ENEMY_ATTACKS["boss"]),
		"hp": state.boss_hp_for_chapter(),
		"speed": 98.0,
	}
	ENEMY_AI.spawn_enemy(sim, b_tmpl, true)


func awaiting_wild_gu() -> bool:
	return sim != null and not state.room_cleared and not state.is_safe_room() and not player_dead \
		and remaining_enemies() == 0 and WILD_GU.has_fleeing(sim)


func abandon_wild_gu_and_settle() -> bool:
	if not awaiting_wild_gu():
		return false
	WILD_GU.abandon_fleeing(sim)
	_on_combat_room_cleared()
	return true


func active_event() -> Dictionary:
	if not state.room_cleared or state.room_type != "event_room":
		return {}
	return DUNGEON_EVENTS.event_for_room(run, state.chapter, state.arena_id, state.room_index())


func choose_event_option(choice_idx: int) -> Dictionary:
	var ev := active_event()
	if ev.is_empty():
		return {"ok": false, "reason": "当前无奇遇"}
	var res := DUNGEON_EVENTS.resolve_event_choice(run, sim, state.room_index(), ev, choice_idx)
	if bool(res.get("ok", false)):
		sync_rest_inventory()
		room_banner = str(res.get("message", ""))
		room_banner_timer = 3.2
	return res


func sync_rest_inventory() -> void:
	if not state.is_safe_room() or sim == null:
		return
	sim.cached_stats = run.compute_stats()
	sim.hp = minf(sim.hp, float(sim.cached_stats.get("max_hp", 15)))
	sim._sync_weapon_arrays()


func can_refine() -> bool:
	return state.room_type == "forge_room" and state.room_cleared and not player_dead and not campaign_won


func open_furnace(recipe: Dictionary, options: Dictionary) -> Dictionary:
	if not can_refine() or not orbit.is_empty():
		return {"ok": false, "reason": "当前不能开炉"}
	var started: Dictionary = run.begin_orbit_refinement(recipe, options)
	if started.get("ok", false):
		orbit = started
	return started


func buy_material(key: String) -> Dictionary:
	if not state.room_cleared or state.room_type != "shop_room" or not orbit.is_empty():
		return {"ok": false, "reason": "仅限坊市购材"}
	var result: Dictionary = run.buy_caravan_material(key)
	if result.ok:
		room_banner = "购入%s一份" % str(run.ext.recipes_full.caravan[key].name)
		room_banner_timer = 2.0
	return result


func chapter1_supply() -> Dictionary:
	if not state.room_cleared or not state.is_safe_room() or not orbit.is_empty():
		return {}
	return DUNGEON_EVENTS.chapter1_supply_offer(run, state.chapter, state.room_type)


func buy_chapter1_supply() -> Dictionary:
	if not state.room_cleared or not state.is_safe_room() or not orbit.is_empty():
		return {"ok": false, "reason": "仅限安全房补货"}
	var res := DUNGEON_EVENTS.buy_chapter1_supply(run, state.chapter, state.room_type)
	if bool(res.get("ok", false)):
		sync_rest_inventory()
		room_banner = str(res.get("message", ""))
		room_banner_timer = 2.8
	return res


func _on_combat_room_cleared() -> void:
	if sim == null or sim.player_dead or player_dead or state.is_safe_room() or remaining_enemies() != 0 or WILD_GU.has_fleeing(sim):
		return
	_settle_room(false, "本房已清 · 沿蝶迹北行，靠近后择路")


func _settle_room(safe: bool, banner_msg: String) -> void:
	# All room rewards, settlement marker and already-rolled exits live in
	# the same run snapshot. No separate reward counter can be replayed.
	if state.room_cleared or state.rooms_cleared >= state.room_index() or safe != state.is_safe_room():
		return
	if safe:
		var mhp: float = float(sim.cached_stats.get("max_hp", 15))
		sim.hp = minf(mhp, sim.hp + ceilf(mhp * 0.25))
	else:
		ARENA_SIM.PICKUPS.settle_wave_end_pickups(sim)
		run.gain_xp(18.0 + float(state.chapter) * 10.0)
		run.REFINE.recover_injuries_after_battle(run.refinement)
	run.cult["dark_limit_unsealed"] = false
	run.gold += state.clear_gold_reward()
	sim.enemy_shots.clear()
	sim.enemy_shockwaves.clear()
	sim.projectiles.clear()
	sim.manual_aim_active = false
	sim.aim_world_pos = Vector2.ZERO
	sim.guigu_fire_held = false
	sim.dash_timer = 0.0
	sim.dash_ghosts.clear()
	sim.hitstop_timer = 0.0
	sim.shake_amp = 0.0
	sim.shake_offset = Vector2.ZERO
	sim.km_channel.clear()
	sim.active_kms.clear()
	# No wild-host/event reward can still be collected after settlement.
	sim.event_state = {"arena_id": run.arena_id}
	state.room_cleared = true
	state.rooms_cleared += 1
	_room_opener.clear()
	if state.chapter >= DUNGEON_STATE.MAX_CHAPTERS and state.room >= DUNGEON_STATE.ROOMS_PER_CHAPTER:
		state.victory = true
		campaign_won = true
		_prepare_terminal()
		room_banner = "四章尽破 · 问道大成！"
		room_banner_timer = 5.0
		return
	state.roll_next_portals(run.defs, run.rng)
	room_banner = banner_msg
	room_banner_timer = 4.0
	_update_portal_proximity()


func shrine_position() -> Vector2:
	# 与地绘上炉腹、织锦蝶纹的位置对应。
	return ARENA_SIM.HALF + Vector2.UP * (136.0 if state.room_type == "shop_room" else 0.0)


func shrine_action() -> String:
	if not state.room_cleared or player_dead or campaign_won or sim == null:
		return ""
	if can_refine():
		return "引火开炉"
	if state.room_type == "shop_room":
		return "查看货品"
	if not active_event().is_empty():
		return "探查奇遇"
	return "查看补给" if not chapter1_supply().is_empty() else ""


func near_shrine() -> bool:
	return not shrine_action().is_empty() and sim.player_pos.distance_squared_to(shrine_position()) <= SHRINE_RADIUS * SHRINE_RADIUS


func _update_portal_proximity() -> void:
	near_portal_idx = -1
	if state.next_portals.is_empty() or sim == null:
		return
	# 严格规则 A：仅记录最近门索引，绝不自动传送！
	var best_d := 1e18
	for i in range(state.next_portals.size()):
		var pt_i: Dictionary = state.next_portals[i]
		var d: float = sim.player_pos.distance_to(pt_i["pos"])
		if d <= PORTAL_INTERACT_RADIUS and d < best_d:
			best_d = d
			near_portal_idx = i


func near_portal() -> Dictionary:
	if near_portal_idx >= 0 and near_portal_idx < state.next_portals.size():
		return state.next_portals[near_portal_idx]
	return {}


func interact_near_portal(combat_audio = null) -> bool:
	if campaign_won or player_dead or not orbit.is_empty() or not state.room_cleared or near_portal_idx < 0 or near_portal_idx >= state.next_portals.size():
		return false
	var chosen: Dictionary = state.next_portals[near_portal_idx]
	state.advance_by_portal(chosen)
	enter_current_room(combat_audio)
	return true


func _can_rewind() -> bool:
	return not player_dead and not state.room_cleared and not state.is_safe_room() and not campaign_won \
		and (run.char_def.get("mechanisms", []) as Array).has("cicada") \
		and run.cicada_uses < 2 and _rewound_battle_serial != state.battle_serial


func _capture_frame() -> Dictionary:
	return {
		"expedition_id": state.expedition_id, "room_index": state.room_index(), "battle_serial": state.battle_serial,
		"run": run.snapshot(), "arena": ARENA_SNAPSHOT.capture(sim),
		"spawner": {
			"spawn_left": spawn_left, "elites_left": elites_left, "boss_pending": boss_pending,
			"spawn_acc": spawn_acc, "spawn_interval": spawn_interval, "max_alive": max_alive,
		},
	}


# Construct a candidate run + arena, validate before replacing any active scene.
func _restore_frame(defs, frame: Variant, opener := false) -> Dictionary:
	if not frame is Dictionary or not frame.get("expedition_id") is String or not frame.get("room_index") is int or not frame.get("battle_serial") is int:
		return {}
	if frame.expedition_id != state.expedition_id or frame.room_index != state.room_index() or frame.battle_serial != state.battle_serial:
		return {}
	var raw: Variant = frame.get("run")
	var battle: Variant = frame.get("arena")
	var spawner: Variant = frame.get("spawner")
	if not raw is Dictionary or not battle is Dictionary or not spawner is Dictionary:
		return {}
	if not raw.get("v") is int or not raw.get("arena_id") is String or not raw.get("wave") is int:
		return {}
	if raw.v != 2 or raw.arena_id != state.arena_id or raw.wave != state.effective_wave_index():
		return {}
	if not _valid_run_payload(raw) or not _finite_numbers(battle):
		return {}
	if not raw.get("rng_seed") is int or not raw.get("rng_state") is int or not raw.get("cicada_uses") is int or raw.cicada_uses < 0 or raw.cicada_uses > 2:
		return {}
	if not raw.get("char_id") is String or not defs.characters_by_id.has(raw.char_id):
		return {}
	if not raw.get("difficulty_id") is String or DIFFICULTY.normalize(raw.difficulty_id) != raw.difficulty_id:
		return {}
	for key in ["spawn_left", "elites_left", "max_alive"]:
		if not spawner.get(key) is int:
			return {}
	for key in ["spawn_acc", "spawn_interval"]:
		if not spawner.get(key) is float or not is_finite(spawner[key]) or spawner[key] < 0.0:
			return {}
	if not spawner.get("boss_pending") is bool:
		return {}
	var quota: Dictionary = state.room_quota(DIFFICULTY.profile(raw.difficulty_id))
	if spawner.spawn_left < 0 or spawner.spawn_left > int(quota.total) or spawner.elites_left < 0 \
			or spawner.elites_left > mini(spawner.spawn_left, int(quota.elites)) or spawner.max_alive != quota.max_alive \
			or not is_equal_approx(spawner.spawn_interval, float(quota.spawn_interval)) or (spawner.boss_pending and not quota.has_boss):
		return {}
	if not battle.get("v") is int or not battle.get("wave") is int or not battle.get("visual_rng_state") is int or not battle.get("elapsed") is float:
		return {}
	if not battle.get("_cicada_checkpoint") is Dictionary or not battle._cicada_checkpoint.is_empty() or not battle.get("_cicada_rewind_pending") is bool or battle._cicada_rewind_pending:
		return {}
	if not battle.get("enemies") is Array or not battle.get("player_dead") is bool or not battle.get("hp") is float or not _numeric_fields(battle, ["elapsed", "wave_duration", "time_left", "hp"]):
		return {}
	if battle.elapsed < 0.0 or battle.wave_duration <= 0.0 or battle.time_left < 0.0 or battle.hp < 0.0 or battle.player_dead != (battle.hp == 0.0):
		return {}
	if not battle.get("event_state") is Dictionary:
		return {}
	if not state.room_cleared:
		var event: Dictionary = battle.event_state
		if not _numeric_fields(event, ["mine_timer"]) or not event.get("shang_bounty") is Dictionary:
			return {}
		for key in ["hazards", "pillars", "sub_sites", "gutstones"]:
			if not event.get(key) is Array:
				return {}
	# The real step publishes clear or defeat in the same tick as the last
	# kill: an alive, unsettled empty encounter is not a persistable state
	# unless a fleeing wild Gu or an announced attacker is still pending.
	var amb: Variant = battle.event_state.get("ambush", {})
	if not amb is Dictionary or (not amb.is_empty() and not LUCK_AMBUSH.valid_plan(amb, state, battle.enemies, opener)):
		return {}
	var pending: bool = amb.get("state") == "scheduled"
	var fleeing_wild: Array = (battle.event_state.get("wild_gu", {}) as Dictionary).get("fleeing", []) if battle.event_state.get("wild_gu") is Dictionary else []
	if not state.room_cleared and not battle.player_dead and battle.enemies.is_empty() and spawner.spawn_left == 0 and not spawner.boss_pending and fleeing_wild.is_empty() and not pending:
		return {}
	var boss_count := 0
	var uids := {}
	for enemy in battle.enemies:
		if not enemy is Dictionary or not enemy.get("uid") is int or not enemy.get("pos") is Vector2 or not enemy.pos.is_finite() or uids.has(enemy.uid):
			return {}
		if not _numeric_fields(enemy, ["hp", "max_hp", "radius", "speed", "dmg"]) or not enemy.get("is_boss") is bool or not enemy.get("kind") is String:
			return {}
		if enemy.max_hp <= 0 or enemy.radius <= 0 or enemy.speed <= 0 or enemy.dmg < 0:
			return {}
		uids[enemy.uid] = true
		if enemy.is_boss:
			boss_count += 1
	if boss_count > 1 or (boss_count > 0 and (spawner.boss_pending or not quota.has_boss)):
		return {}
	if state.room_cleared and (spawner.spawn_left != 0 or spawner.elites_left != 0 or spawner.boss_pending or not battle.enemies.is_empty() or battle.player_dead):
		return {}
	if opener and (state.room_cleared or battle.player_dead or battle.hp <= 0.0 or battle.get("elapsed") != 0.0 or spawner.spawn_acc != 0.0):
		return {}
	if opener:
		var initial_count := mini(int(quota.total), 4)
		if spawner.spawn_left != quota.total - initial_count or spawner.elites_left != maxi(0, quota.elites - initial_count) or spawner.boss_pending or boss_count != (1 if quota.has_boss else 0) or battle.enemies.size() != initial_count + boss_count:
			return {}
	var candidate_run = RUN_STATE.new(defs, raw.char_id, "", state.arena_id, raw.rng_seed, raw.difficulty_id)
	# Only the pre-Dao marker is optional. Leave it absent for the serializer's
	# one-time insight migration, including when this is the rewind checkpoint.
	var schema: Dictionary = candidate_run.snapshot()
	if not raw.has("dao_mode"):
		schema.erase("dao_mode")
	elif raw.dao_mode not in ["casual", "hardcore"]:
		return {}
	for opt_key in ["custom_recipes", "weave_mastery", "weave_reserve"]:
		if not raw.has(opt_key):
			schema.erase(opt_key)
	if not _compatible_record(schema, raw, true) or not candidate_run.restore(raw, true):
		return {}
	candidate_run.game_mode = "dungeon"
	# No extra random choices are rolled on restore.
	candidate_run.rng.state = raw.rng_state
	var candidate_sim = ARENA_SNAPSHOT.restore(candidate_run, battle)
	if candidate_sim == null:
		return {}
	candidate_sim.external_spawner = true
	return {"run": candidate_run, "sim": candidate_sim, "spawner": spawner}


func _apply_frame(frame: Dictionary) -> void:
	run = frame.run
	sim = frame.sim
	spawn_left = frame.spawner.spawn_left
	elites_left = frame.spawner.elites_left
	boss_pending = frame.spawner.boss_pending
	spawn_acc = frame.spawner.spawn_acc
	spawn_interval = frame.spawner.spawn_interval
	max_alive = frame.spawner.max_alive
	near_portal_idx = -1


func _rewind_room() -> bool:
	if not _can_rewind() or _room_opener.is_empty():
		return false
	var frame := _restore_frame(run.defs, _room_opener, true)
	if frame.is_empty():
		return false
	var previous_uses: int = run.cicada_uses
	var previous_fx: bool = sim.visual_fx_enabled
	var previous_mode: String = sim.combat_mode
	_apply_frame(frame)
	run.cicada_uses = previous_uses + 1
	if run.is_hardcore():
		run.cult["heaven_gaze"] = mini(2, int(run.cult.get("heaven_gaze", 0)) + 1)
	_rewound_battle_serial = state.battle_serial
	# Existing survival balance: 20% capacity and luck through cicada_uses.
	run.cult["zhenyuan"] = maxf(0.0, float(run.cult["zhenyuan"]) - float(run.cult["zuida_zhenyuan"]) * 0.20)
	run.cult["purified_essence"] = ARENA_SIM.CULT_V2.get_purified_essence(run.cult)
	sim.cached_stats = run.compute_stats(sim.trait_temp_stats)
	sim.visual_fx_enabled = previous_fx
	sim.combat_mode = previous_mode
	sim._spawn_ring(sim.player_pos, 150.0, Color("8bf7e6"), 0.8, "res://art/mod/vfx/vfx_cicada_rebirth_dial.png")
	_room_opener.clear()
	room_banner = "春秋蝉逆流 · 重返本房开场"
	if sim.event_state.has("ambush"):
		room_banner += " · 留意%s截杀" % sim.event_state.ambush.dir_label
	room_banner_timer = 2.4
	return true


func _terminal_event() -> Dictionary:
	return TX.make_event(run, state.expedition_id, "dungeon", campaign_won, state.rooms_cleared) if campaign_won or player_dead else {}


func _prepare_terminal() -> void:
	if meta_outbox.is_empty() and (campaign_won or player_dead):
		meta_outbox = TX.make_outbox(_terminal_event())


func has_pending_settlement() -> bool:
	_prepare_terminal()
	return meta_outbox.get("status") == "pending"


func snapshot() -> Dictionary:
	if sim == null:
		return {}
	_prepare_terminal()
	return {
		"mode": "dungeon", "v": 2, "state": state.snapshot(), "current": _capture_frame(),
		"opener": _room_opener.duplicate(true), "rewound_battle_serial": _rewound_battle_serial,
		"orbit": orbit.duplicate(true),
		"player_dead": player_dead, "room_banner": room_banner, "room_banner_timer": room_banner_timer,
		"meta_outbox": meta_outbox.duplicate(true),
	}


func save(path: String) -> bool:
	var data := snapshot()
	return not data.is_empty() and SAVE.write_data(data, path)


# Production save entry point: run state/outbox, durable meta receipt, ack.
# A callable writer allows deterministic tests to inject a real write failure
# at either run write without altering the player's real files.
func save_with_meta(path: String, meta, writer := Callable()) -> bool:
	_prepare_terminal()
	if not TX.valid_outbox(meta_outbox, _terminal_event()):
		return false
	if not meta_outbox.is_empty() and from_snapshot(run.defs, snapshot()) == null:
		return false
	if not recover_pending(run.defs, path, meta, meta_outbox.get("event", {}), false, state.expedition_id):
		return false
	return _commit_outbox(path, meta, writer)


func _commit_outbox(path: String, meta, writer := Callable()) -> bool:
	var save_snapshot := func() -> bool:
		var data := snapshot()
		return bool(writer.call(data, path)) if writer.is_valid() else SAVE.write_data(data, path)
	return TX.flush(meta, meta_outbox, save_snapshot)


static func load_saved(defs, path: String):
	return from_snapshot(defs, SAVE.read_data(path))


# Called before a new run can overwrite an older slot. During an ordinary
# explicit save, a damaged non-outbox file may be replaced by the active run;
# a recognized pending transaction can never be silently replaced.
static func recover_pending(defs, path: String, meta, current_event := {}, strict := true, current_id := "") -> bool:
	if not FileAccess.file_exists(path):
		return true
	var raw: Variant = SAVE.read_data(path)
	if not raw is Dictionary:
		# Cannot tell whether an unreadable file contained a pending receipt.
		return false
	var suspect := TX.has_outbox_data(raw)
	if not raw.get("mode") is String or raw.mode != "dungeon" or not raw.get("v") is int or raw.v not in [1, 2]:
		return not strict and not suspect
	if raw.v == 1:
		return not suspect
	if not raw.get("meta_outbox") is Dictionary:
		return false
	var box: Dictionary = raw.meta_outbox
	if box.is_empty():
		return true
	var previous = from_snapshot(defs, raw)
	if previous == null:
		return false
	if box.status == "legacy":
		return true
	if not current_id.is_empty() and previous.state.expedition_id == current_id:
		# The same run cannot replace an existing terminal event with a
		# different payload or a live frame. Identical retry remains allowed.
		return not current_event.is_empty() and previous.meta_outbox.get("event") == current_event
	if box.status == "pending":
		return previous._commit_outbox(path, meta)
	return bool(meta.lookup_receipt(box.event).get("ok", false)) if meta != null else false


static func from_snapshot(defs, raw: Variant):
	if not raw is Dictionary or not raw.get("mode") is String or not raw.get("v") is int:
		return null
	if raw.mode != "dungeon" or raw.v not in [1, 2]:
		return null
	if not raw.get("opener") is Dictionary or not raw.get("rewound_battle_serial") is int or not raw.get("player_dead") is bool:
		return null
	if not raw.get("room_banner") is String or not raw.get("room_banner_timer") is float or not is_finite(raw.room_banner_timer) or raw.room_banner_timer < 0.0:
		return null
	var candidate = load("res://rules/dungeon/dungeon_sim.gd").new()
	if not candidate.state.restore(raw.get("state"), defs):
		return null
	if raw.rewound_battle_serial < -1 or raw.rewound_battle_serial > candidate.state.battle_serial:
		return null
	var frame: Dictionary = candidate._restore_frame(defs, raw.get("current"))
	if frame.is_empty():
		return null
	candidate._apply_frame(frame)
	if candidate.sim.player_dead != raw.player_dead or (raw.player_dead and candidate.state.victory):
		return null
	if (candidate.run.cicada_uses == 0) != (raw.rewound_battle_serial == -1):
		return null
	if raw.rewound_battle_serial == 0:
		return null
	candidate._entered_room_index = candidate.state.room_index()
	candidate._rewound_battle_serial = raw.rewound_battle_serial
	candidate.campaign_won = candidate.state.victory
	candidate.player_dead = raw.player_dead
	var expected: Dictionary = candidate._terminal_event()
	if raw.v == 1:
		if TX.has_outbox_data(raw):
			return null
		# The P0-a format had no cross-file receipt. Old completed saves are
		# retained as history, never retroactively issued permanent rewards.
		candidate.meta_outbox = {"status": "legacy"} if not expected.is_empty() else {}
	else:
		if not TX.valid_outbox(raw.get("meta_outbox"), expected):
			return null
		candidate.meta_outbox = raw.meta_outbox.duplicate(true)
	if candidate._can_rewind() and not candidate.player_dead:
		var opener: Dictionary = candidate._restore_frame(defs, raw.opener, true)
		if opener.is_empty() or opener.run.cicada_uses != candidate.run.cicada_uses or opener.run.char_id != candidate.run.char_id or opener.run.rng.seed != candidate.run.rng.seed:
			return null
		if opener.run.dao_mode != candidate.run.dao_mode:
			return null
		candidate._room_opener = raw.opener.duplicate(true)
		if not raw.opener.run.has("dao_mode"):
			candidate._room_opener.run = opener.run.snapshot()
	elif not raw.opener.is_empty():
		return null
	var saved_orbit: Variant = raw.get("orbit", {})
	if not saved_orbit is Dictionary:
		return null
	if not saved_orbit.is_empty():
		if not candidate.can_refine() or not RUN_STATE.REFINE.valid_saved_orbit(saved_orbit, candidate.run):
			return null
		if saved_orbit.get("dao_mode") != candidate.run.dao_mode or not _finite_numbers(saved_orbit):
			return null
		if saved_orbit.phase == "orbiting" and saved_orbit.recipe.category == "canon_fusion":
			var plan: Dictionary = candidate.run.fusion_plan(saved_orbit.recipe, int(saved_orbit.get("weapon_slot", -1)))
			if not plan.ok or plan.slot != saved_orbit.get("weapon_slot"):
				return null
		candidate.orbit = saved_orbit.duplicate(true)
	candidate.room_banner = raw.room_banner
	candidate.room_banner_timer = raw.room_banner_timer
	if candidate.state.room_cleared:
		candidate._update_portal_proximity()
	return candidate


static func _compatible_record(template: Variant, value: Variant, require_keys := false) -> bool:
	if template is int or template is float:
		return (value is int or value is float) and is_finite(float(value))
	if typeof(template) != typeof(value):
		return false
	if template is Dictionary:
		for key in template:
			if not value.has(key):
				if require_keys:
					return false
				continue
			if not _compatible_record(template[key], value[key]):
				return false
	return true


static func _numeric_fields(record: Dictionary, keys: Array) -> bool:
	for key in keys:
		var value: Variant = record.get(key)
		if not (value is int or value is float) or not is_finite(float(value)):
			return false
	return true


static func _finite_numbers(value: Variant, depth := 0) -> bool:
	# Vector sentinels used by input/visual effects may be infinite; scalar
	# gameplay numbers may not. Bound recursion even for a malformed save.
	if depth > 48:
		return false
	if value is float:
		return is_finite(value)
	elif value is Array:
		for entry in value:
			if not _finite_numbers(entry, depth + 1):
				return false
	elif value is Dictionary:
		for key in value:
			if not _finite_numbers(value[key], depth + 1):
				return false
	return true


static func _valid_run_payload(raw: Dictionary) -> bool:
	if not _finite_numbers(raw):
		return false
	for key in ["cult", "soul", "refinement", "marks", "insight", "items"]:
		if not raw.get(key) is Dictionary:
			return false
	var cult: Dictionary = raw.cult
	if not _numeric_fields(cult, ["zhenyuan", "zuida_zhenyuan", "purified_essence", "zhuanshu", "jieduan", "xiulian_current", "xiulian_target"]) or not cult.get("proficiency") is Dictionary:
		return false
	if cult.has("body_cultivation") and not (cult.body_cultivation is Dictionary):
		return false
	if cult.zuida_zhenyuan <= 0 or cult.zhenyuan < 0 or cult.purified_essence < 0 or cult.zhuanshu < 1 or cult.zhuanshu > 5 or cult.jieduan < 1 or cult.jieduan > 4:
		return false
	if not _numeric_fields(raw.soul, ["value", "injury", "impurity", "wave_captures"]):
		return false
	var ref: Dictionary = raw.refinement
	for key in ["materials", "dao_materials", "natal_gu", "injured_weapons", "nurtured_weapons"]:
		if not ref.get(key) is Dictionary:
			return false
	if not ref.get("embryos") is Array or not _numeric_fields(ref, ["proficiency", "next_wave_essence_ratio"]) or not _numeric_fields(ref.materials, ["mortal", "spirit", "rare"]):
		return false
	for values in [raw.marks, raw.insight, raw.items, cult.proficiency, ref.materials, ref.dao_materials, ref.injured_weapons]:
		for key in values:
			if not _numeric_fields(values, [key]):
				return false
	for key in ref.nurtured_weapons:
		if not ref.nurtured_weapons[key] is bool:
			return false
	if not raw.get("weapons") is Array or raw.weapons.is_empty():
		return false
	for weapon in raw.weapons:
		if not weapon is Dictionary or not weapon.get("id") is String or not weapon.get("tier") is int or not weapon.get("rank5") is bool or (weapon.has("quality") and not weapon.get("quality") is String) or not weapon.get("path") is String or not _numeric_fields(weapon, ["kills", "dmg"]):
			return false
	return true
