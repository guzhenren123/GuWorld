extends RefCounted

signal weapon_cast(path: String, melee: bool)
signal enemy_hit(hit: Dictionary)
signal wave_cleared(arena)

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const CONTROL_GU = preload("res://rules/brotato/control_gu.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const DAO = preload("res://rules/brotato/dao_traits.gd")
const EVENTS = preload("res://rules/brotato/arena_events.gd")
const LUCK_AMBUSH = preload("res://rules/brotato/luck_ambush.gd")
const WILD_GU = preload("res://rules/brotato/wild_gu.gd")
const CANON_COMBAT = preload("res://rules/brotato/canon_combat.gd")
const PROJECTILES = preload("res://rules/brotato/arena_projectiles.gd")
const PICKUPS = preload("res://rules/brotato/arena_pickups.gd")
const CAST_SCHED = preload("res://rules/brotato/cast_scheduler.gd")
const WEAPON_KM = preload("res://rules/brotato/weapon_and_km.gd")
const GU_VFX = preload("res://rules/brotato/gu_vfx_atlas.gd")
const ENEMY_GRID = preload("res://rules/brotato/enemy_grid.gd")
const FLAW = preload("res://rules/brotato/flaw_system.gd")
const ENEMY_AI = preload("res://rules/brotato/enemy_ai.gd")
const BOSS_HP_BY_WAVE := ENEMY_AI.BOSS_HP_BY_WAVE
const HIT_FEEDBACK = preload("res://rules/brotato/hit_feedback.gd")
const HIT_POSE_MIN_GAP := 0.094
const HIT_BURST_LIMIT := 6.0
const HIT_BURSTS_PER_SECOND := 28.0
const FLOAT_LIMIT := 48
const CHARGE_TIME := ENEMY_AI.CHARGE_TIME
const CHARGE_SPEED := ENEMY_AI.CHARGE_SPEED
const STAMINA_MAX := 100.0
const DASH_STAMINA_COST := 35.0
const DASH_COOLDOWN := 2.4
const STAMINA_RECOVERY_DELAY := 0.80
const STAMINA_RECOVERY_RATE := 12.0
const AUTO_STONE_RESTORE_SECONDS := 1.2
const STONE_ABSORB_COOLDOWN := 6.0
const ESSENCE_RECOVERY_DELAY := 0.85
const ESSENCE_ACTIVE_REGEN_RATIO := 0.50
const HP_REGEN_TICK := 1.8
const ESSENCE_LOW_REGEN_RATIO := 0.75
const ENEMY_DECAY_TIMERS := ENEMY_AI.ENEMY_DECAY_TIMERS
const ENEMY_ATTACKS := ENEMY_AI.ENEMY_ATTACKS
const FLANK_SLOTS := [
	[Vector2(42, 6)], [Vector2(-46, 8), Vector2(46, 8)],
	[Vector2(-48, 12), Vector2(48, 12), Vector2(0, -40)],
	[Vector2(-48, -14), Vector2(48, -14), Vector2(-46, 24), Vector2(46, 24)],
	[Vector2(-50, -14), Vector2(50, -14), Vector2(-46, 24), Vector2(46, 24), Vector2(0, -44)],
	[Vector2(-52, -18), Vector2(52, -18), Vector2(-56, 8), Vector2(56, 8), Vector2(-44, 30), Vector2(44, 30)],
	[Vector2(-54, -20), Vector2(54, -20), Vector2(0, -46), Vector2(-58, 8), Vector2(58, 8), Vector2(-44, 32), Vector2(44, 32)],
]

var run
const ARENA_SIZE := Vector2(2220.0, 1410.0)
const HALF := ARENA_SIZE * 0.5
const MAX_ENEMIES := ENEMY_AI.MAX_ENEMIES
const SPAWN_RING_MIN := ENEMY_AI.SPAWN_RING_MIN
const SPAWN_RING_MAX := ENEMY_AI.SPAWN_RING_MAX
const SPAWN_SAFE_DIST := ENEMY_AI.SPAWN_SAFE_DIST
var arena_rect := Rect2(Vector2.ZERO, ARENA_SIZE)
var elapsed := 0.0
var wave_duration := 25.0
var time_left := 25.0
var wave_over := false
var player_dead := false

var player_pos := HALF
var player_vel := Vector2.ZERO
var facing_dir := Vector2.RIGHT
var stealth_decoy_pos := Vector2(-99999.0, -99999.0)

var hp := 12.0
var invuln_timer := 0.0
# Damage reactions are separate from invulnerability granted by escape or guard.
var last_hurt_at := -1.0
var hurt_direction := Vector2.ZERO
var regen_acc := 0.0
var spawn_acc := 0.0
var boss_spawned := false

var next_uid := 1
var enemies: Array = []
var projectiles: Array = []
var enemy_shots: Array = []
var enemy_shockwaves: Array = []
var pickups: Array = []
var allies: Array = []
var zone_hazards: Array = []
var active_kms: Array = []
var delayed_effects: Array = []
var tether_pins: Array = []
var recent_attacks: Array = []

var weapon_cds: Array[float] = []
var weapon_cd_max: Array[float] = []
var weapon_angles: Array[float] = []
var weapon_aim_angles: Array[float] = []
var weapon_recoil: Array[float] = []
var weapon_lunge: Array[Vector2] = []
var weapon_swing_t: Array[float] = []
var weapon_swing_dir: Array[float] = []
var weapon_runtime: Dictionary = {}
# Identity only: rebinding after load avoids saving a second copy of each weapon.
var sword_owners := {}
var item_runtime: Dictionary = {}
var trait_state: Dictionary = {}
var trait_temp_stats: Dictionary = {}
var extreme_state: Dictionary = {}
var event_state: Dictionary = {}
var cached_stats: Dictionary = {}

# Brotato feel + Guigu movement/attack mechanics
var stamina := STAMINA_MAX
var auto_stone_restore_left := 0.0
var essence_recovery_wait := 0.0
var hold_gu_fire := false
var utility_guard_until := 0.0
var utility_guard_ratio := 0.0
var utility_guard_rear_only := false
var utility_veil_until := 0.0
var dash_utility_speed := 1.0
var _stamina_recovery_wait := 0.0
var dash_cd := 0.0
var dash_cd_max := DASH_COOLDOWN
var dash_timer := 0.0
var dash_dir := Vector2.RIGHT
var dash_ghost_acc := 0.0
var dash_buffer_t := 0.0
var dash_ghosts: Array = []

var shake_amp := 0.0
var shake_offset := Vector2.ZERO
var hitstop_timer := 0.0
var combo_count := 0
var combo_timer := 0.0
var perfect_dash_count := 0
var manual_aim_active := false
var aim_world_pos := Vector2.ZERO
var combat_mode := "auto" # "guigu" manual ARPG mode | "auto" classic auto-aim mode
var guigu_fire_held := false
var gu_momentum := 0.0
var divine_charge := 0.0
var right_skill_cd := 0.0
var right_skill_cd_max := 4.5
var base_guard_cd := 0.0
var selected_km_idx := 0
var km_channel_enabled := false
var km_channel: Dictionary = {}
var brawl_cd := 0.0
var stone_absorb_vuln_t := 0.0
var overcast_backlash_count := 0
var km_backlash_count := 0
var brawl_hits := 0

var visual_fx_enabled := true
var fx_rings: Array = []
const ICE_BLADE_READY_TIME := 0.085
var ice_blade_ready_slots := 0
var fx_impacts: Array = []
var fx_rays: Array = []
var fx_ten_paths: Array = []
var fx_slashes: Array = []
var fx_floats: Array = []

var _grid := ENEMY_GRID.new()
var _nearby: Array = []
var _frame_enemies_buf: Array = []
var _visual_rng := RandomNumberGenerator.new()
var _hit_burst_budget := HIT_BURST_LIMIT
var _next_hit_shake := 0.0
var _hit_seq := 0
var _hit_dedup: Dictionary = {}
var _fail_hint_cd := 0.0
var banner_text := ""
var banner_timer := 0.0
var aperture_ruptured := false
var practice_mode := false
var external_spawner := false
# Bound for one growth tick only; intentionally excluded from ArenaSnapshot.
var growth_frame
var dummy_hits: Array = []
var _cicada_checkpoint: Dictionary = {}
var _cicada_rng_state := 0
var _cicada_rewind_pending := false
var _difficulty: Dictionary


enum Start { NEW_WAVE, PREPARED, RESUME }


func _init(p_run, start: int = Start.NEW_WAVE, replay: Dictionary = {}) -> void:
	run = p_run
	_difficulty = run.DIFFICULTY.profile(run.difficulty_id)
	_visual_rng.seed = run.rng.seed + run.wave
	if start == Start.RESUME:
		return
	if start == Start.NEW_WAVE:
		run.start_wave_prep()
	if (run.char_def.get("mechanisms", []) as Array).has("cicada") and run.cicada_uses < 2 and run.cicada_last_wave != run.wave:
		_cicada_checkpoint = run.snapshot()
		_cicada_checkpoint["levelup_choices"] = run.levelup_choices.duplicate(true)
		_cicada_rng_state = run.rng.state
	cached_stats = run.compute_stats()
	hp = float(cached_stats["max_hp"])
	wave_duration = run.wave_duration()
	time_left = wave_duration
	_sync_weapon_arrays()
	EVENTS.setup_arena(self)
	if replay.has("ambush_plan"):
		if not replay.ambush_plan.is_empty():
			event_state.ambush = replay.ambush_plan.duplicate(true)
		run.rng.state = replay.opening_rng
	else:
		LUCK_AMBUSH.try_schedule_survival(self)
	if not _cicada_checkpoint.is_empty() and run.game_mode != "dungeon":
		_cicada_checkpoint.ambush_plan = event_state.get("ambush", {}).duplicate(true)
		_cicada_checkpoint.opening_rng = run.rng.state


func rewind_with_cicada():
	if not _cicada_rewind_pending or not run.restore(_cicada_checkpoint):
		return null
	_cicada_rewind_pending = false
	run.reset_wave_combat_counters()
	run.levelup_choices.assign(_cicada_checkpoint["levelup_choices"])
	run.rng.state = _cicada_rng_state
	run.cicada_uses += 1
	run.cicada_last_wave = run.wave
	if run.is_hardcore():
		run.cult["heaven_gaze"] = mini(2, int(run.cult.get("heaven_gaze", 0)) + 1)
	run.cult["zhenyuan"] = maxf(0.0, float(run.cult["zhenyuan"]) - float(run.cult["zuida_zhenyuan"]) * 0.20)
	run.cult["purified_essence"] = CULT_V2.get_purified_essence(run.cult)
	var rewound = get_script().new(run, Start.PREPARED, _cicada_checkpoint)
	rewound.visual_fx_enabled = visual_fx_enabled
	rewound.hold_gu_fire = hold_gu_fire
	rewound.km_channel_enabled = km_channel_enabled
	rewound.combat_mode = combat_mode
	rewound._spawn_ring(rewound.player_pos, 150.0, Color("8bf7e6"), 0.8, "res://art/mod/vfx/vfx_cicada_rebirth_dial.png")
	var gaze_note := " · 天意注视 +1" if run.is_hardcore() else ""
	rewound.banner_text = "春秋蝉 · 回到本波开场 · 气运 -%d%s · 剩 %d 次" % [run.cicada_luck_penalty_per_use(), gaze_note, 2 - run.cicada_uses]
	rewound.banner_timer = 2.8
	return rewound


func _sync_weapon_arrays() -> void:
	if weapon_cds.size() > run.weapons.size():
		for slots in [weapon_cds, weapon_cd_max, weapon_angles, weapon_aim_angles, weapon_recoil,
				weapon_lunge, weapon_swing_t, weapon_swing_dir]:
			slots.resize(run.weapons.size())
	while weapon_cds.size() < run.weapons.size():
		var idx := weapon_cds.size()
		var start_delay := 0.0 if run.is_utility_gu(str(run.weapons[idx]["id"])) else 0.08 * float(idx)
		weapon_cds.append(start_delay)
		weapon_cd_max.append(start_delay)
		weapon_angles.append(0.0)
		weapon_aim_angles.append(0.0)
		weapon_recoil.append(0.0)
		weapon_lunge.append(Vector2.ZERO)
		weapon_swing_t.append(0.0)
		weapon_swing_dir.append(1.0)


func add_screen_feel(hitstop_s: float, shake_strength: float) -> void:
	if visual_fx_enabled and shake_strength > shake_amp:
		shake_amp = minf(18.0, shake_strength)
	if hitstop_s > hitstop_timer:
		hitstop_timer = minf(0.045, hitstop_s)


func has_dash_stamina() -> bool:
	return stamina >= DASH_STAMINA_COST


func _recover_stamina(dt: float) -> void:
	var elapsed_wait := minf(dt, _stamina_recovery_wait)
	_stamina_recovery_wait -= elapsed_wait
	stamina = minf(STAMINA_MAX, stamina + (dt - elapsed_wait) * STAMINA_RECOVERY_RATE)


func mind_concurrency() -> int:
	return CANON_COMBAT.mind_concurrency(run)


func mind_label() -> String:
	return CANON_COMBAT.mind_label(run)


func killer_move_channel_duration(km: Dictionary) -> float:
	return CANON_COMBAT.killer_move_channel_duration(run, km)


func is_channeling_km() -> bool:
	return not km_channel.is_empty()


func km_channel_progress() -> float:
	if km_channel.is_empty():
		return 0.0
	return clampf(float(km_channel.get("elapsed", 0.0)) / maxf(0.05, float(km_channel.get("duration", 1.0))), 0.0, 1.0)


func km_channel_remaining() -> float:
	if km_channel.is_empty():
		return 0.0
	return maxf(0.0, float(km_channel.get("duration", 1.0)) - float(km_channel.get("elapsed", 0.0)))


func km_channel_name() -> String:
	if km_channel.is_empty():
		return ""
	var km: Dictionary = km_channel.get("km", {})
	return str(km.get("name", "杀招"))


func km_channel_has_guard_or_poise() -> bool:
	if km_channel.is_empty():
		return false
	return int(km_channel.get("poise", 0)) > 0 or (elapsed < utility_guard_until and not utility_guard_rear_only)


func is_stone_vulnerable() -> bool:
	return stone_absorb_vuln_t > 0.0


func is_essence_dry_for_attack() -> bool:
	var atk_list: Array[int] = run.find_role_slots("attack")
	var usable_atk := 0
	var dry_atk := 0
	for s in atk_list:
		if run.can_activate_weapon(s):
			usable_atk += 1
			var c_s: float = run.weapon_essence_cost(s, run.effective_weapon_stats(s, cached_stats))
			if float(run.cult.get("depleted_timer", 0.0)) > 0.0 or CULT_V2.get_equivalent_essence(run.cult) < c_s:
				dry_atk += 1
	return usable_atk > 0 and dry_atk == usable_atk


func trigger_dash(dir_override: Vector2 = Vector2.ZERO) -> bool:
	if wave_over or player_dead or dash_cd > 0.0 or dash_timer > 0.0 or not has_dash_stamina():
		return false
	if not km_channel.is_empty() and mind_concurrency() <= 1:
		return false
	var d := dir_override.normalized() if dir_override.length_squared() > 0.01 else facing_dir.normalized()
	if d.length_squared() < 0.01:
		d = Vector2.RIGHT
	dash_dir = d
	dash_timer = 0.16
	dash_utility_speed = 1.0
	dash_cd = dash_cd_max
	stamina -= DASH_STAMINA_COST
	_stamina_recovery_wait = STAMINA_RECOVERY_DELAY
	dash_ghost_acc = 0.0
	invuln_timer = maxf(invuln_timer, 0.22)
	facing_dir = d
	WEAPON_KM.WOVEN.on_dash(self)
	_trigger_equipped_utility("movement")
	_spawn_ring(player_pos, 40.0, Color("7ce8dc"), 0.22)
	add_screen_feel(0.0, 3.0)
	if visual_fx_enabled:
		_record_dash_ghost(d, "run_0", 0.58, 0.26)
	return true


func _record_dash_ghost(dir: Vector2, motion: String, alpha: float, life: float) -> void:
	dash_ghosts.append({"pos": player_pos, "left": dir.x < 0.0, "motion": motion,
		"alpha": alpha, "max_alpha": alpha, "life": life, "max_life": life})


func on_weapon_fire(slot: int, aim_dir: Vector2, is_melee: bool, _kb_force: float = 0.0) -> void:
	_sync_weapon_arrays()
	if slot < 0 or slot >= run.weapons.size():
		return
	var weapon: Dictionary = run.weapons[slot]
	var definition: Dictionary = run.defs.weapons_by_id.get(str(weapon.get("id", "")), {})
	weapon_cast.emit(str(weapon.get("path", definition.get("path", ""))), is_melee)
	var target_ang := aim_dir.angle()
	weapon_angles[slot] = target_ang
	weapon_aim_angles[slot] = target_ang
	if is_melee:
		weapon_lunge[slot] = aim_dir.normalized() * 34.0
		weapon_swing_t[slot] = 0.20
		weapon_swing_dir[slot] = -float(weapon_swing_dir[slot])
		weapon_recoil[slot] = 0.0
	else:
		weapon_recoil[slot] = 11.0
		weapon_lunge[slot] = -aim_dir.normalized() * 9.0


func _brawling_flank_offset(slot: int, total: int) -> Vector2:
	var clamped_n := clampi(total, 1, FLANK_SLOTS.size())
	var arr: Array = FLANK_SLOTS[clamped_n - 1]
	var base: Vector2 = arr[slot % arr.size()]
	var bob := sin(elapsed * 3.1 + float(slot) * 1.15) * 3.2
	return base + Vector2(0.0, bob)


func step(dt: float, move_vec: Vector2 = Vector2.ZERO, manual_aim: bool = false, aim_world: Vector2 = Vector2.ZERO, dash_pressed: bool = false) -> void:
	if wave_over or player_dead:
		return
	var sdt := minf(0.05, maxf(0.0, dt))
	manual_aim_active = manual_aim
	aim_world_pos = aim_world

	# Update screen shake & dash input buffer even during micro-hitstop
	if shake_amp > 0.05:
		shake_offset = Vector2(_visual_rng.randf_range(-shake_amp, shake_amp), _visual_rng.randf_range(-shake_amp, shake_amp))
		shake_amp = maxf(0.0, shake_amp - sdt * 42.0)
	else:
		shake_amp = 0.0
		shake_offset = Vector2.ZERO

	if dash_pressed:
		dash_buffer_t = 0.14 if has_dash_stamina() else 0.0
	else:
		dash_buffer_t = maxf(0.0, dash_buffer_t - sdt)

	if hitstop_timer > 0.0:
		hitstop_timer = maxf(0.0, hitstop_timer - sdt)
		_tick_fx(sdt * 0.35)
		return

	elapsed += sdt
	_hit_burst_budget = minf(HIT_BURST_LIMIT, _hit_burst_budget + sdt * HIT_BURSTS_PER_SECOND)
	if not practice_mode and not external_spawner:
		time_left = maxf(0.0, time_left - sdt)
	if banner_timer > 0.0:
		banner_timer = maxf(0.0, banner_timer - sdt)
	if _fail_hint_cd > 0.0:
		_fail_hint_cd = maxf(0.0, _fail_hint_cd - sdt)
	invuln_timer = maxf(0.0, invuln_timer - sdt)
	dash_cd = maxf(0.0, dash_cd - sdt)
	_recover_stamina(sdt)
	if combo_timer > 0.0:
		combo_timer = maxf(0.0, combo_timer - sdt)
		if combo_timer <= 0.0:
			combo_count = 0

	# Decay dash sprite afterimages
	for gi in range(dash_ghosts.size() - 1, -1, -1):
		var gh: Dictionary = dash_ghosts[gi]
		gh["life"] = float(gh["life"]) - sdt
		if float(gh["life"]) <= 0.0:
			dash_ghosts.remove_at(gi)
		else:
			gh["alpha"] = float(gh["max_alpha"]) * (float(gh["life"]) / float(gh["max_life"]))

	# 1. Tick Dao Path Traits, Item Runtimes, Active Killer Moves & Events (rebuilds trait_temp_stats)
	cached_stats = run.compute_stats(trait_temp_stats)
	DAO.tick_all_traits(self, sdt)
	_apply_combo_momentum()
	WEAPON_KM.tick_items_and_allies(self, sdt)
	WEAPON_KM.tick_active_kms(self, sdt)
	_tick_delayed_effects(sdt)
	_tick_tether_pins(sdt)
	_tick_extreme_combat(sdt)
	if player_dead:
		return
	if growth_frame == null:
		EVENTS.tick_events(self, sdt)
	_tick_zone_hazards(sdt)
	if player_dead:
		return
	cached_stats = run.compute_stats(trait_temp_stats)

	# Clamp HP to potentially modified max_hp
	var mhp: float = float(cached_stats["max_hp"])
	hp = clampf(hp, 0.0, mhp)

	# 2. Player Movement (Brotato crisp accel/decel + Guigu Dash + Channel/Stone Penalties)
	var mv := move_vec.limit_length(1.0)
	var base_spd := float(cached_stats["move_speed"])
	if not km_channel.is_empty():
		var spd_mults: Array[float] = [0.65, 0.80, 0.92, 1.00]
		base_spd *= spd_mults[clampi(mind_concurrency() - 1, 0, 3)]
	if stone_absorb_vuln_t > 0.0:
		base_spd *= 0.65
	if dash_buffer_t > 0.0 and dash_cd <= 0.0 and dash_timer <= 0.0:
		var ddir := mv if mv.length_squared() > 0.01 else ((aim_world - player_pos) if (manual_aim and aim_world != Vector2.ZERO) else facing_dir)
		if trigger_dash(ddir):
			dash_buffer_t = 0.0

	if dash_timer > 0.0:
		dash_timer = maxf(0.0, dash_timer - sdt)
		player_vel = dash_dir * (base_spd * 3.15 * dash_utility_speed)
		dash_ghost_acc += sdt
		if visual_fx_enabled and dash_ghost_acc >= 0.045:
			dash_ghost_acc = 0.0
			_record_dash_ghost(dash_dir, "run_0" if dash_timer > 0.075 else "run_2", 0.48, 0.24)
		# Brushing enemies while dashing pushes them aside slightly (escape surround!)
		for e in enemies:
			var edist := (e["pos"] as Vector2).distance_to(player_pos)
			if edist < float(e["radius"]) + 38.0:
				var push_d: Vector2 = player_pos.direction_to(e["pos"])
				e["kb_vel"] = (e.get("kb_vel", Vector2.ZERO) as Vector2) + push_d * 220.0 * sdt * 12.0
	else:
		var target_vel := mv * base_spd
		var rate := 2800.0 if mv.length_squared() > 0.01 else 3400.0
		player_vel = player_vel.move_toward(target_vel, rate * sdt)
		if manual_aim and aim_world != Vector2.ZERO and player_pos.distance_squared_to(aim_world) > 16.0:
			facing_dir = (aim_world - player_pos).normalized()
		elif mv.length_squared() > 0.01:
			facing_dir = mv.normalized()

	if growth_frame != null:
		player_pos = growth_frame.move_player.call(player_pos, player_pos + player_vel * sdt)
	else:
		player_pos += player_vel * sdt
		player_pos.x = clampf(player_pos.x, 28.0, arena_rect.size.x - 28.0)
		player_pos.y = clampf(player_pos.y, 28.0, arena_rect.size.y - 28.0)

	# 3. HP Regeneration & Essence Regen / Depletion / Auto Stone
	var regen_rate := hp_regen_rate(cached_stats)
	if regen_rate > 0.0 and hp < mhp:
		regen_acc += sdt * regen_rate
		if regen_acc >= HP_REGEN_TICK:
			regen_acc -= HP_REGEN_TICK
			_heal_player(1)

	_tick_essence(sdt)
	if practice_mode:
		hp = mhp
		var cap_p: float = float(run.cult.get("zuida_zhenyuan", 440.0))
		run.cult["zhenyuan"] = minf(cap_p, float(run.cult.get("zhenyuan", cap_p)) + cap_p * 0.85 * sdt)
		run.cult["depleted_timer"] = 0.0
		stamina = minf(STAMINA_MAX, stamina + 75.0 * sdt)

	# 4. Enemy Spawning
	if not practice_mode and not external_spawner:
		_tick_spawner(sdt)

	right_skill_cd = maxf(0.0, right_skill_cd - sdt)
	base_guard_cd = maxf(0.0, base_guard_cd - sdt)
	brawl_cd = maxf(0.0, brawl_cd - sdt)
	stone_absorb_vuln_t = maxf(0.0, stone_absorb_vuln_t - sdt)
	if combo_timer <= 0.0 and gu_momentum > 0.0:
		gu_momentum = maxf(0.0, gu_momentum - sdt * 8.0)
	_tick_km_channel(sdt)
	if growth_frame == null:
		WILD_GU.tick(self, sdt)
		LUCK_AMBUSH.tick(self, sdt)
	if player_dead:
		return

	# 5 & 6. Flanking Gu Weapons & Killer Moves Scheduling
	if CAST_SCHED.tick_weapons_and_kms(self, sdt, manual_aim, aim_world):
		return

	# 7. Update Projectiles, Enemy Shots, Enemies, Pickups, FX
	_tick_projectiles(sdt)
	_tick_enemy_shots(sdt)
	_tick_enemy_shockwaves(sdt)
	_tick_enemies(sdt)
	_tick_pickups(sdt)
	_tick_fx(sdt)

	# 8. Wave completion check
	if not practice_mode and not external_spawner and time_left <= 0.0 and not player_dead:
		# Let presentation retain the final poses before the arena is emptied.
		wave_cleared.emit(self)
		PICKUPS.settle_wave_end_pickups(self)
		wave_over = true
		enemies.clear()
		enemy_shots.clear()
		enemy_shockwaves.clear()
		projectiles.clear()


func weapon_world_pos(slot: int) -> Vector2:
	# Manual field aim and terrain sight lines share the committed foot.
	# A flanking origin could clip a clear passage or shoot around a corner.
	if growth_frame != null and manual_aim_active:
		return player_pos
	var n := maxi(1, run.weapons.size())
	var pos := player_pos + _brawling_flank_offset(slot, n)
	if slot < weapon_lunge.size():
		pos += weapon_lunge[slot]
	if slot < weapon_recoil.size() and weapon_recoil[slot] > 0.01:
		var ang := weapon_aim_angles[slot] if slot < weapon_aim_angles.size() else 0.0
		pos -= Vector2.RIGHT.rotated(ang) * weapon_recoil[slot]
	if growth_frame != null:
		return growth_frame.segment(player_pos, pos).to
	return pos


func trigger_killer_move(slot_idx: int = -1, aim_world: Vector2 = Vector2.ZERO, show_fail_hint: bool = true) -> bool:
	return CANON_COMBAT.trigger_killer_move(self, slot_idx, aim_world, show_fail_hint)


func _begin_or_cast_km(slot_idx: int, km: Dictionary, mom_mult: float, mom_high: bool, aim_world: Vector2) -> bool:
	return CANON_COMBAT.begin_or_cast_km(self, slot_idx, km, mom_mult, mom_high, aim_world)


func _tick_km_channel(dt: float) -> void:
	CANON_COMBAT.tick_km_channel(self, dt)


func _trigger_km_backlash() -> void:
	CANON_COMBAT.trigger_km_backlash(self)


func _apply_overcast_backlash(slot: int) -> void:
	CANON_COMBAT.apply_overcast_backlash(self, slot)


func _try_stamina_brawl(aim_dir: Vector2) -> bool:
	return CANON_COMBAT.try_stamina_brawl(self, aim_dir)


func trigger_control_gu() -> bool:
	if is_channeling_km() and mind_concurrency() < 3:
		_spawn_fail_hint("凝招中 · 心神不足")
		return false
	if _trigger_equipped_utility("control"):
		return true
	if not wave_over and not player_dead:
		var slot: int = run.find_role_slot("control")
		if slot < 0:
			_spawn_fail_hint("未装辅蛊")
		elif not run.can_activate_weapon(slot):
			_spawn_fail_hint("修为不足")
		elif slot < weapon_cds.size() and weapon_cds[slot] > 0.05:
			_spawn_fail_hint("冷却中")
		else:
			_spawn_fail_hint("真元不足")
	return false


func _spawn_fail_hint(text: String) -> void:
	if _fail_hint_cd > 0.0 or text.is_empty():
		return
	_fail_hint_cd = 0.55
	_spawn_float(player_pos + Vector2(0, -48), text, Color("f0c45a"))


func trigger_defense_gu() -> bool:
	return CANON_COMBAT.trigger_defense_gu(self)


func trigger_right_skill(aim_world: Vector2 = Vector2.ZERO) -> bool:
	return CANON_COMBAT.trigger_right_skill(self, aim_world)


func trigger_divine_skill(slot_idx: int = -1) -> bool:
	return CANON_COMBAT.trigger_divine_skill(self, slot_idx)


func _trigger_equipped_utility(kind: String, rear_hit := false) -> bool:
	if wave_over or player_dead:
		return false
	_sync_weapon_arrays()
	for slot in range(run.weapons.size()):
		if weapon_cds[slot] > 0.0 or not run.can_activate_weapon(slot):
			continue
		var gu: Dictionary = run.defs.weapons_by_id.get(str(run.weapons[slot]["id"]), {})
		if bool(gu.get("rear_only", false)) and not rear_hit:
			continue
		if gu.get("kind") == kind and _cast_utility(slot, gu, run.effective_weapon_stats(slot, cached_stats), 0.0):
			return true
	return false


func _cast_utility(slot: int, gu: Dictionary, stats: Dictionary, reserve: float) -> bool:
	var cost: float = run.weapon_essence_cost(slot, stats)
	if not can_spend_essence(cost + reserve):
		return false
	var kind := str(gu["kind"])
	var path := str(gu["path"])
	var rank: int = run.get_weapon_gu_rank(run.weapons[slot])
	if kind == "control":
		var aim := aim_world_pos if manual_aim_active and aim_world_pos != Vector2.ZERO else Vector2.INF
		var cast := CONTROL_GU.cast(self, gu, aim, cost, rank) if growth_frame == null else _growth_control(gu, aim, cost, rank)
		if not cast:
			return false
	else:
		if not _spend_essence(cost, path):
			return false
		var duration := float(gu["duration"]) * (1.0 + 0.10 * (rank - 1))
		var power := float(gu["power"]) + (rank - 1) * 0.055
		var color: Color = run.path_color(path)
		var effect := str(gu.get("effect", ""))
		if kind == "defense":
			utility_guard_until = elapsed + duration
			utility_guard_ratio = minf(0.72, power)
			utility_guard_rear_only = bool(gu.get("rear_only", false))
			if effect == "repel":
				_pulse_aoe(player_pos, 110.0, 3.0 + rank * 2.0, color, path, 155.0)
			elif effect == "burn":
				for enemy in enemies:
					if player_pos.distance_squared_to(enemy["pos"]) <= 110.0 * 110.0:
						apply_burn(enemy, 1.5, 3.0 + rank * 2.0, path)
		else:
			dash_timer += duration
			dash_utility_speed += power
			invuln_timer = maxf(invuln_timer, dash_timer)
			if effect == "veil":
				utility_veil_until = elapsed + (1.5 if str(gu["id"]) == "item_ri_hidden_scale_gu" else 0.85)
				stealth_decoy_pos = player_pos
			elif effect == "clear":
				_clear_enemy_bullets(player_pos, 94.0)
		_spawn_ring(player_pos, 56.0, color, 0.30, GU_VFX.resolve_path_ring(path))
		_spawn_float(player_pos + Vector2(0, -38), str(gu["name"]), color)
		weapon_cast.emit(path, false)
	weapon_cds[slot] = float(stats["cooldown"])
	weapon_cd_max[slot] = weapon_cds[slot]
	if run.is_weapon_overcast(slot):
		_apply_overcast_backlash(slot)
	return true


func _growth_control(gu: Dictionary, aim: Vector2, cost: float, rank: int) -> bool:
	# The old selector searches the whole arena. Limit its candidate list to
	# reachable enemies, retaining the originals so their status changes stick.
	var all := enemies
	enemies = all.filter(func(e): return growth_frame.segment(player_pos, e.pos).wall.is_empty())
	var cast := CONTROL_GU.cast(self, gu, aim, cost, rank)
	if cast and gu.path in ["ice", "lightning"]:
		var origin := player_pos if aim == Vector2.INF else aim
		var landing := Vector2.INF
		for e in enemies:
			if e.get("control_until", -1.0) == elapsed + e.get("control_duration", 0.0) \
					and origin.distance_squared_to(e.pos) < origin.distance_squared_to(landing):
				landing = e.pos
		if landing.is_finite():
			growth_frame.contact(landing, {}, gu.path)
	enemies = all
	return cast


func weapon_essence_reserve() -> float:
	if is_channeling_km() or WILD_GU.refining(self):
		return 0.0 # The ongoing action already reserves its cost in can_spend_essence.
	match str(run.cult.get("essence_policy", "balanced")):
		"killer_move":
			var cheapest := INF
			for move in run.killer_moves:
				if float(run.km_cooldowns.get(str(move["id"]), 0.0)) <= 3.0 and run.can_activate_killer_move(move):
					cheapest = minf(cheapest, WEAPON_KM.killer_move_cost(run.cult, move))
			return 0.0 if is_inf(cheapest) else cheapest
		"primary_gu":
			var slot := int(run.cult.get("primary_weapon_slot", 0))
			if run.can_activate_weapon(slot):
				return 2.0 * run.weapon_essence_cost(slot, run.effective_weapon_stats(slot, cached_stats))
	return 0.0


func can_stone_absorb(manual: bool = true) -> bool:
	var cult: Dictionary = run.cult
	return float(cult.get("stone_cooldown", 0.0)) <= 0.0 and run.gold >= CULT_V2.stone_absorb_cost(cult) \
		and (CULT_V2.combat_essence_ratio(cult) < CULT_V2.ESSENCE_LOW_RATIO if not manual else CULT_V2.combat_essence_ratio(cult) < 0.92) \
		and float(cult.get("zhenyuan", 0.0)) < float(cult.get("zuida_zhenyuan", 440.0))


func try_stone_absorb(manual: bool = true) -> bool:
	if not can_stone_absorb(manual):
		return false
	var cult: Dictionary = run.cult
	var cap: float = float(cult.get("zuida_zhenyuan", 440.0))
	run.gold -= CULT_V2.stone_absorb_cost(cult)
	if manual:
		cult["zhenyuan"] = minf(cap, float(cult.get("zhenyuan", 0.0)) + cap * CULT_V2.stone_absorb_ratio(cult))
		auto_stone_restore_left = 0.0
		stone_absorb_vuln_t = 0.5 if (cult.get("perks", []) as Array).has("jieshi") else 1.0
	else:
		auto_stone_restore_left = AUTO_STONE_RESTORE_SECONDS
	cult["depleted_timer"] = 0.0
	cult["stone_cooldown"] = STONE_ABSORB_COOLDOWN
	var has_jieshi: bool = (cult.get("perks", []) as Array).has("jieshi")
	if has_jieshi:
		cult["stone_haste_timer"] = 2.5
	_spawn_ring(player_pos, 56.0, run.essence_color(), 0.45)
	var notice := "碎石纳元" if manual else "自动碎石 · 持续回元"
	_spawn_float(player_pos + Vector2(0, -32), notice + (" · 攻速提升" if has_jieshi else ""), Color("74f0ff"))
	return true


func _tick_essence(dt: float) -> void:
	var cult: Dictionary = run.cult
	cult["stone_cooldown"] = maxf(0.0, float(cult.get("stone_cooldown", 0.0)) - dt)
	cult["stone_haste_timer"] = maxf(0.0, float(cult.get("stone_haste_timer", 0.0)) - dt)
	var dep: float = float(cult.get("depleted_timer", 0.0))
	var cap: float = float(cult.get("zuida_zhenyuan", 440.0))
	if not hold_gu_fire and CULT_V2.get_equivalent_essence(cult) < 1.0 and bool(cult.get("auto_stone", true)) and try_stone_absorb(false):
		dep = 0.0
	cult["depleted_timer"] = maxf(0.0, dep - dt)
	var active_time := clampf(essence_recovery_wait - dep, 0.0, maxf(0.0, dt - dep))
	essence_recovery_wait = maxf(0.0, essence_recovery_wait - dt)
	var active_rate := ESSENCE_LOW_REGEN_RATIO if CULT_V2.combat_essence_ratio(cult) < CULT_V2.ESSENCE_LOW_RATIO else ESSENCE_ACTIVE_REGEN_RATIO
	var regen_time := maxf(0.0, dt - dep) - active_time * (1.0 - active_rate)
	var refill_time := minf(auto_stone_restore_left, dt)
	auto_stone_restore_left -= refill_time
	var refill := cap * CULT_V2.stone_absorb_ratio(cult, false) * refill_time / AUTO_STONE_RESTORE_SECONDS if refill_time > 0.0 else 0.0
	var regen := CULT_V2.compute_natural_regen(cult)
	if int(run.items.get("item_ri_heavenly_essence_lotus", 0)) > 0:
		regen += 12.0
	cult["zhenyuan"] = minf(cap, float(cult.get("zhenyuan", 0.0)) + regen * regen_time + refill)


func committed_essence() -> float:
	if is_channeling_km():
		return float(km_channel.get("cost", 0.0))
	return WILD_GU.COST if WILD_GU.refining(self) else 0.0


func can_spend_essence(amount: float) -> bool:
	return float(run.cult.get("depleted_timer", 0.0)) <= 0.0 and CULT_V2.get_equivalent_essence(run.cult) + 0.0001 >= amount + committed_essence()


func _spend_essence(amount: float, path: String = "", path_weights := {}) -> bool:
	if not can_spend_essence(amount):
		return false
	var cult: Dictionary = run.cult
	var spent := CULT_V2.spend_essence_pools(cult, amount, true)
	var actual: float = float(spent.get("equiv_spent", 0.0))
	if actual <= 0.0:
		return true
	essence_recovery_wait = ESSENCE_RECOVERY_DELAY
	if CULT_V2.get_equivalent_essence(cult) < 1.0:
		cult["depleted_timer"] = 0.6 if (cult.get("perks", []) as Array).has("juejing") else 1.2
		_spawn_float(player_pos + Vector2(0, -38), "真元枯竭", Color("ff8080"))
	if not practice_mode:
		if not path_weights.is_empty():
			var total := 0.0
			for weight in path_weights.values():
				total += weight
			for id in path_weights:
				CULT_V2.add_proficiency(cult, id, actual * 0.04 * path_weights[id] / total, true)
		elif path != "":
			CULT_V2.add_proficiency(cult, path, actual * 0.04, true)
	# Combat cultivation tempering (with yizhan perk bonus)
	var has_yizhan: bool = (cult.get("perks", []) as Array).has("yizhan")
	var ratio := 0.19 if has_yizhan else 0.12
	var cap_ratio := 0.55 if has_yizhan else 0.40
	var max_wave_xiulian: float = float(cult.get("xiulian_target", 340.0)) * cap_ratio
	var used_wave: float = float(cult.get("combat_xiulian_wave", 0.0))
	if used_wave < max_wave_xiulian:
		var gain := minf(actual * ratio, max_wave_xiulian - used_wave)
		cult["combat_xiulian_wave"] = used_wave + gain
		CULT_V2.add_xiulian(cult, gain)
	return true


func has_active_boss() -> bool:
	for e in enemies:
		if e is Dictionary and bool(e.get("is_boss", false)):
			return true
	return false


func can_unseal_dark_limit() -> bool:
	return EXTREME.is_active_extreme(run.cult) \
		and EXTREME.get_physique_key(run.cult) == "dali_zhenwu" \
		and has_active_boss() \
		and not bool(run.cult.get("dark_limit_unsealed", false))


func unseal_dark_limit() -> bool:
	if not can_unseal_dark_limit():
		return false
	run.cult["dark_limit_unsealed"] = true
	extreme_state["human_phantom_cd"] = 0.0
	_spawn_ring(player_pos, 160.0, Color("f5b847"), 0.45, "physique:dali_zhenwu:unseal")
	_spawn_float(player_pos + Vector2(0, -60), "暗渡解封 · 人力虚影!", Color("f5b847"), true)
	banner_text = "暗渡解封 · 大力真武显人力虚影（压力增速×1.5）"
	banner_timer = 2.6
	return true


func _tick_extreme_combat(dt: float) -> void:
	var cult: Dictionary = run.cult
	if not EXTREME.is_active_extreme(cult):
		return
	var key := EXTREME.get_physique_key(cult)
	if float(extreme_state.get("human_phantom_cd", 0.0)) > 0.0:
		extreme_state["human_phantom_cd"] = maxf(0.0, float(extreme_state.get("human_phantom_cd", 0.0)) - dt)
	if float(cult.get("yali", 0.0)) >= EXTREME.PRESSURE_BURST and int(cult.get("extreme_sealed_waves", 0)) <= 0:
		var rupture_time := float(extreme_state.get("rupture_t", 0.0)) + dt
		extreme_state["rupture_t"] = rupture_time
		if rupture_time >= 4.0:
			if int(run.items.get("item_ri_eternal_aperture_gu", 0)) > 0:
				run.remove_item("item_ri_eternal_aperture_gu", 1)
				EXTREME.seal_extreme(cult)
				cult["yali"] = 0.0
				banner_text = "永固蛊稳住空窍 · 暂封两波"
				banner_timer = 2.8
			else:
				aperture_ruptured = true
				_resolve_player_death()
			return
		banner_text = "空窍将崩 · %.1f 秒" % (4.0 - rupture_time)
		banner_timer = 0.2
	else:
		extreme_state.erase("rupture_t")
	_tick_physique_extras(key)
	cult["burst_cooldown"] = maxf(0.0, float(cult.get("burst_cooldown", 0.0)) - dt)
	extreme_state["p_tick"] = float(extreme_state.get("p_tick", 0.0)) + dt

	# Automatic Surge when Pressure >= 50 and off cooldown
	if float(cult.get("yali", 0.0)) >= EXTREME.SURGE_THRESHOLD and float(cult.get("burst_cooldown", 0.0)) <= 0.0:
		cult["burst_cooldown"] = EXTREME.SURGE_COOLDOWN
		_trigger_extreme_surge(key)

	# Passive periodic physique effects (~4s - 4.5s)
	if float(extreme_state["p_tick"]) >= 4.2:
		extreme_state["p_tick"] = 0.0
		var z := float(cult.get("zhuanshu", 1))
		var elem := float(cached_stats.get("elemental_damage", 0))
		var pct_m := maxf(0.5, 1.0 + float(cached_stats.get("percent_damage", 0)) / 100.0)
		match key:
			"beiming_bingpo":
				if float(cult.get("zhenyuan", 0.0)) >= float(cult.get("zuida_zhenyuan", 1.0)) * 0.60:
					_pulse_aoe(player_pos, 210.0, (14.0 + z * 6.0) * pct_m + elem * 0.7, Color("7ce8ff"), "ice", 40.0, 0.45, 2.0, "physique:" + key + ":pulse")
			"yanhuang_leize":
				var tgt := _nearest_enemy(player_pos, 420.0)
				if not tgt.is_empty():
					_pulse_aoe(tgt["pos"], 125.0, (16.0 + z * 5.5) * pct_m + elem * 0.85, Color("ff8040"), "flame", 0.0, 0.0, 0.0, "physique:" + key + ":pulse")
			"tairi_yangmang":
				_clear_tairi_shots(210.0)
				_pulse_aoe(player_pos, 210.0, 12.0 + z * 5.0, Color("ffd459"), "light", 0.0, 0.45, 1.2, "physique:" + key + ":pulse")
			"guyue_yinhuang":
				_pulse_aoe(player_pos, 200.0, 14.0 + z * 5.0, Color("8a52c7"), "dark", 0.0, 0.35, 1.8, "physique:" + key + ":pulse")
			"chunmeng_qiuzhen":
				_clear_enemy_bullets(player_pos, 220.0)
				_pulse_aoe(player_pos, 220.0, 12.0 + z * 5.0, Color("d48ff5"), "dream", 0.0, 0.65, 1.6, "physique:" + key + ":pulse")

	# Surge timed stat buffs
	if float(extreme_state.get("martial_surge_t", 0.0)) > 0.0:
		extreme_state["martial_surge_t"] = float(extreme_state["martial_surge_t"]) - dt
		trait_temp_stats["stat_attack_speed"] = int(trait_temp_stats.get("stat_attack_speed", 0)) + 25
		trait_temp_stats["stat_melee_damage"] = int(trait_temp_stats.get("stat_melee_damage", 0)) + 8
	if float(extreme_state.get("gold_surge_t", 0.0)) > 0.0:
		extreme_state["gold_surge_t"] = float(extreme_state["gold_surge_t"]) - dt
		trait_temp_stats["stat_percent_damage"] = int(trait_temp_stats.get("stat_percent_damage", 0)) + 18


func _trigger_extreme_surge(key: String) -> void:
	var cult: Dictionary = run.cult
	var z := float(cult.get("zhuanshu", 1))
	match key:
		"beiming_bingpo":
			_pulse_aoe(player_pos, 310.0, 28.0 + z * 9.0, Color("7ce8ff"), "ice", 60.0, 0.70, 2.5, "physique:" + key + ":surge")
		"dali_zhenwu":
			extreme_state["martial_surge_t"] = 4.0
			extreme_state["martial_guard_until"] = elapsed + 4.0
			_pulse_aoe(player_pos, 250.0, 28.0 + z * 8.0 + float(cached_stats.get("melee_damage", 0)) * 1.4, Color("f5b847"), "strength", 200.0, 0.0, 0.0, "physique:" + key + ":surge")
		"yanhuang_leize":
			for _i in range(3):
				var tgt := _random_enemy(player_pos, 460.0)
				if not tgt.is_empty():
					_pulse_aoe(tgt["pos"], 130.0, 26.0 + z * 9.0, Color("ff8040"), "lightning", 0.0, 0.0, 0.0, "physique:" + key + ":surge")
		"xiaoyao_zhixin":
			var cnt := 0
			for e in enemies:
				if cnt >= 3:
					break
				e["wisdom_mark_t"] = 4.5
				cnt += 1
				_spawn_ring(e["pos"], 26.0, Color("ae8cff"), 0.40, "physique:" + key + ":mark")
			_spawn_ring(player_pos, 36.0, Color("ae8cff"), 0.45, "physique:" + key + ":mark")
		"wanjin_miaohua":
			extreme_state["gold_surge_t"] = 4.0
			_pulse_aoe(player_pos, 240.0, 35.0 + z * 9.0, Color("ebc95e"), "water", 0.0, 0.0, 0.0, "physique:" + key + ":surge")
		"tairi_yangmang":
			_clear_tairi_shots(320.0)
			_pulse_aoe(player_pos, 320.0, 42.0 + z * 10.0, Color("ffd459"), "light", 80.0, 0.65, 1.8, "physique:" + key + ":surge")
		"guyue_yinhuang":
			for e in enemies.duplicate():
				if player_pos.distance_to(e["pos"]) <= 280.0:
					var dmg := 40.0 + z * 10.0
					if float(e["hp"]) <= float(e["max_hp"]) * 0.35:
						dmg *= 2.0
					_damage_enemy(e, dmg, false, true, "dark")
			_spawn_ring(player_pos, 280.0, Color("8a52c7"), 0.55, "physique:" + key + ":surge")
		"chunmeng_qiuzhen":
			_clear_enemy_bullets(player_pos, 300.0)
			_pulse_aoe(player_pos, 300.0, 40.0 + z * 10.0, Color("d48ff5"), "dream", 0.0, 0.90, 1.5,
				"physique:" + key + ":surge")
			run.add_insight("dream", 3, "纯梦潮涌")
			extreme_state["dream_echo_at"] = elapsed + 0.85
			extreme_state["dream_echo_origin"] = player_pos
	_spawn_float(player_pos + Vector2(0, -44), "十绝潮涌", Color("ffdf7a"))


func _tick_physique_extras(key: String) -> void:
	if key == "guyue_yinhuang" and elapsed < float(extreme_state.get("shadow_step_until", 0.0)):
		trait_temp_stats["stat_speed"] = int(trait_temp_stats.get("stat_speed", 0)) + 12
	elif key == "wanjin_miaohua" and elapsed < float(extreme_state.get("gold_guard_until", 0.0)):
		trait_temp_stats["stat_armor"] = int(trait_temp_stats.get("stat_armor", 0)) + 2
	elif key == "chunmeng_qiuzhen" and elapsed >= float(extreme_state.get("dream_echo_at", INF)):
		extreme_state.erase("dream_echo_at")
		var origin: Vector2 = extreme_state["dream_echo_origin"]
		extreme_state.erase("dream_echo_origin")
		_physique_slow(origin, 220.0, 0.55, 1.4)
		_pulse_aoe(origin, 220.0, 0.0, Color("d48ff5"), "dream", 0.0, 0.0, 0.0, "physique:" + key + ":pulse")
		_physique_notice(origin, key, "梦蝶回响", Color("d48ff5"))


func _physique_notice(where: Vector2, key: String, message: String, color: Color) -> void:
	_spawn_float(where + Vector2(0, -34), message, color)
	_spawn_ring(where, 28.0, color, 0.36, "physique:" + key + ":mark")


func _physique_slow(origin: Vector2, radius: float, slow_ratio: float, duration: float) -> void:
	for enemy in enemies:
		if origin.distance_squared_to(enemy["pos"]) <= radius * radius:
			enemy["physique_slow_until"] = elapsed + duration
			enemy["physique_slow_ratio"] = slow_ratio
			FLAW.on_enemy_control_applied(enemy, elapsed, false, slow_ratio)


func _clear_tairi_shots(radius: float) -> void:
	if _clear_enemy_bullets(player_pos, radius) <= 0 or elapsed < float(extreme_state.get("solar_recover_at", 0.0)):
		return
	var recovered := minf(12.0, STAMINA_MAX - stamina)
	if recovered <= 0.01:
		return
	stamina += recovered
	extreme_state["solar_recover_at"] = elapsed + 4.0
	_physique_notice(player_pos, "tairi_yangmang", "日芒回息", Color("ffd459"))


func _reward_wanjin_gold() -> void:
	extreme_state["wg_gold"] = int(extreme_state.get("wg_gold", 0)) + 2
	run.gold += 2
	extreme_state["gold_guard_until"] = elapsed + 3.0
	_physique_notice(player_pos, "wanjin_miaohua", "金息护体", Color("ebc95e"))


func _reduce_wisdom_cooldown() -> void:
	if elapsed < float(extreme_state.get("insight_refund_at", 0.0)):
		return
	var longest := ""
	var left := 0.0
	for km in run.killer_moves:
		var id := str(km["id"])
		var cooldown := float(run.km_cooldowns.get(id, 0.0))
		if cooldown > left:
			longest = id
			left = cooldown
	if longest.is_empty():
		return
	run.km_cooldowns[longest] = maxf(0.0, left - 1.0)
	extreme_state["insight_refund_at"] = elapsed + 5.0
	_physique_notice(player_pos, "xiaoyao_zhixin", "洞见破局", Color("ae8cff"))


static func max_enemies_for(wave: int, spawn_rate: float) -> int:
	return ENEMY_AI.max_enemies_for(wave, spawn_rate)


static func spawn_interval_for(wave: int, spawn_rate: float) -> float:
	return ENEMY_AI.spawn_interval_for(wave, spawn_rate)


func _tick_spawner(dt: float) -> void:
	ENEMY_AI.tick_spawner(self, dt)


func _pick_spawn_pos() -> Vector2:
	return ENEMY_AI.pick_spawn_pos(self)


func _spawn_enemy(tmpl: Dictionary, is_boss: bool) -> void:
	ENEMY_AI.spawn_enemy(self, tmpl, is_boss)


func scale_enemy_damage(amount: float) -> int:
	return ENEMY_AI.scale_enemy_damage(self, amount)


func _tick_enemies(dt: float) -> void:
	ENEMY_AI.tick_enemies(self, dt)


func _enemy_attack_velocity(e: Dictionary, target_pos: Vector2, slow_factor: float, dt: float) -> Vector2:
	return ENEMY_AI.enemy_attack_velocity(self, e, target_pos, slow_factor, dt)


func _mark_enemy_attack_pose(enemy: Dictionary, direction: Vector2) -> void:
	ENEMY_AI.mark_enemy_attack_pose(self, enemy, direction)


func _begin_enemy_attack(e: Dictionary, attack: String, direction: Vector2, cooldown: float, windup: float = 0.0) -> void:
	ENEMY_AI.begin_enemy_attack(self, e, attack, direction, cooldown, windup)


func _fire_enemy_volley(e: Dictionary, attack: String, direction: Vector2) -> void:
	ENEMY_AI.fire_enemy_volley(self, e, attack, direction)


func _enemy_shockwave(e: Dictionary, reach: float) -> void:
	ENEMY_AI.enemy_shockwave(self, e, reach)


func _tick_enemy_shockwaves(dt: float) -> void:
	PROJECTILES.tick_enemy_shockwaves(self, dt)


func _tick_projectiles(dt: float) -> void:
	PROJECTILES.tick_projectiles(self, dt)


static func _earlier_hit(a: Dictionary, b: Dictionary) -> bool:
	return PROJECTILES.earlier_hit(a, b)


static func _segment_entry(from: Vector2, direction: Vector2, length: float, center: Vector2, radius: float) -> float:
	return PROJECTILES.segment_entry(from, direction, length, center, radius)


func _tick_enemy_shots(dt: float) -> void:
	PROJECTILES.tick_enemy_shots(self, dt)


func _tick_zone_hazards(dt: float) -> void:
	PROJECTILES.tick_zone_hazards(self, dt)


# Shared with the character book and the wave-end upgrade preview.
static func hp_regen_rate(stats: Dictionary) -> float:
	var regen := float(stats.get("hp_regeneration", 0))
	return 1.0 + regen * 0.25 if regen > 0.0 else 0.0


static func pickup_radius(stats: Dictionary) -> float:
	return 135.0 + float(stats.get("harvesting", 0)) * 2.2


static func lifesteal_chance(stats: Dictionary, weapon: Dictionary) -> float:
	var chance := float(int(stats.get("lifesteal", 0))) * 0.015 + float(weapon.get("lifesteal", 0.0))
	return clampf(chance, 0.0, 0.65)


static func armor_damage_multiplier(stats: Dictionary) -> float:
	var armor := float(stats.get("armor", 0))
	return 1.0 - armor / (armor + 18.0) if armor >= 0.0 else 1.0 + absf(armor) * 0.04


func _tick_pickups(dt: float) -> void:
	PICKUPS.tick_pickups(self, dt)


func _show_gold_pickup(value: int) -> void:
	PICKUPS.show_gold_pickup(self, value)


func _collect_gold(value: int) -> void:
	PICKUPS.collect_gold(self, value)


func _tick_fx(dt: float) -> void:
	for arr in [fx_rings, fx_impacts, fx_rays, fx_ten_paths, fx_slashes, fx_floats]:
		for i in range((arr as Array).size() - 1, -1, -1):
			var item: Dictionary = arr[i]
			item["left"] = float(item["left"]) - dt
			if item.has("vel"):
				item["pos"] = (item["pos"] as Vector2) + (item["vel"] as Vector2) * dt
				item["vel"] = (item["vel"] as Vector2) + Vector2(0.0, 140.0 * dt)
			if float(item["left"]) <= 0.0:
				arr.remove_at(i)


func _damage_enemy(e: Dictionary, raw_dmg: float, allow_crit: bool, trigger_traits: bool, path: String = "",
		slow_s: float = 0.0, burn_s: float = 0.0, kb_from: Vector2 = Vector2.ZERO, kb_force: float = 0.0,
		weapon_opts: Dictionary = {}, contact: Dictionary = {}) -> void:
	if float(e["hp"]) <= 0.0:
		return
	if growth_frame != null and not growth_frame.segment(kb_from if kb_from != Vector2.ZERO else player_pos, e.pos).wall.is_empty():
		return
	# A composed attack resolves its on-hit effects against the exact victims
	# of the normal ray / pulse, including kills. Never kept in a queued job.
	if weapon_opts.has("weave_hits"):
		weapon_opts.weave_hits.append(e)
		kb_force = float(weapon_opts.weave_push)
	var before_hp := float(e["hp"])
	var dmg := raw_dmg
	if e.has("gu_guard"):
		dmg *= 1.0 - float(e.gu_guard)

	# Haunted soul vulnerability (+25%) + Guts Gu soul stacks (+2.5%/stack up to 20)
	if path == "soul":
		if float(e.get("haunted_t", 0.0)) > 0.0:
			dmg *= 1.25
		var guts_st := int(item_runtime.get("guts_stacks", 0))
		if guts_st > 0:
			dmg *= (1.0 + float(guts_st) * 0.025)
	# Rule Two Gu (+15% damage vs Law Marked targets)
	if float(e.get("law_mark_t", 0.0)) > 0.0 and int(run.items.get("item_ri_rule_two_gu", 0)) > 0:
		dmg *= 1.15

	var origin := kb_from if kb_from != Vector2.ZERO else player_pos
	var is_crit := false
	var flaw_hit := false
	if allow_crit:
		# Check & consume existing flaw BEFORE applying this hit's slow/control so a hit never consumes its own flaw.
		var flaw_res := FLAW.try_consume_flaw(e, elapsed, origin, weapon_opts, path, str(run.char_id))
		var passive_crit := false
		var is_crit_path := path in ["sword", "wind", "dark", "shadow", "blade"]
		var crit_ch := float(weapon_opts.get("crit_chance", (float(cached_stats.get("crit_chance", 0)) / 100.0) if is_crit_path else 0.0))
		var passive_mult := maxf(1.25, float(weapon_opts.get("crit_damage", 1.5)))
		if crit_ch > 0.0 and run.rng.randf() < clampf(crit_ch, 0.0, 0.95):
			passive_crit = true
		if bool(flaw_res["triggered"]) or passive_crit:
			flaw_hit = bool(flaw_res["triggered"])
			var mult := maxf(float(flaw_res["mult"]) if flaw_hit else 1.0, passive_mult if passive_crit else 1.0)
			dmg *= mult
			is_crit = true

	if int(run.insight.get("soul", 0)) >= 25 or path == "soul":
		e["haunted_t"] = maxf(float(e.get("haunted_t", 0.0)), 4.0)
	if slow_s > 0.0:
		e["slow_t"] = maxf(float(e.get("slow_t", 0.0)), slow_s)
		e["slow_ratio"] = clampf(float(e.get("slow_ratio", 0.0)) + 0.15, 0.25, 0.55)
		FLAW.on_enemy_control_applied(e, elapsed, false, float(e["slow_ratio"]))
	if burn_s > 0.0:
		var custom_bdps := float(weapon_opts.get("burn_dps", 0.0))
		var burn_scale := float(run.dao_multiplier_for("flame" if path != "refinement" else "refinement").get("multiplier", 1.0)) * maxf(0.5, 1.0 + float(cached_stats.get("percent_damage", 0)) / 100.0)
		var bdps := custom_bdps if custom_bdps > 0.0 else (6.0 * burn_scale + float(cached_stats.get("elemental_damage", 0)) * 0.4)
		apply_burn(e, burn_s, bdps, path)

	var boss := bool(e.get("is_boss", false))
	var elite := bool(e.get("is_elite", false))
	var phase_guard := boss and float(e.get("phase_transition_t", 0.0)) > 0.0
	if phase_guard:
		dmg *= 0.30
	var is_dummy := bool(e.get("is_dummy", false))
	var resistance := 0.0 if (phase_guard or is_dummy) else (0.15 if boss else (0.45 if elite else 1.0))
	if is_dummy:
		var d_armor := float(e.get("armor", 0.0))
		if d_armor > 0.0:
			dmg *= 1.0 - d_armor / (d_armor + 18.0)
	var push_dir := origin.direction_to(e["pos"])
	var impulse := Vector2.ZERO
	if kb_force > 0.0 and not is_dummy:
		impulse = push_dir * kb_force * resistance * (1.35 if is_crit else 1.0)
		e["kb_vel"] = (e.get("kb_vel", Vector2.ZERO) as Vector2) + impulse

	if is_dummy:
		e["hp"] = float(e["max_hp"])
		e["kb_vel"] = Vector2.ZERO
		if dmg > 0.0:
			dummy_hits.append({"t": elapsed, "dmg": dmg, "crit": is_crit, "uid": int(e["uid"])})
	else:
		e["hp"] = float(e["hp"]) - dmg
		if e.has("gu_guard"):
			WILD_GU.release_if_hurt(self, e)
	if dmg > 0.0:
		if bool(e.get("control_wake", false)):
			e["control_until"] = 0.0
			e["control_wake"] = false
		e["flash_t"] = 0.11
	if trigger_traits:
		combo_count += 1
		combo_timer = 3.5
	if dmg > 0.0:
		_report_hit(e, path, minf(before_hp, dmg), is_crit, push_dir, impulse, resistance, weapon_opts, contact)
	if path != "":
		run.wave_damage_paths[path] = int(run.wave_damage_paths.get(path, 0)) + int(round(dmg))
	_spawn_damage_label(e, dmg, Color("ff9e58") if flaw_hit else (Color("ffe875") if is_crit else Color.WHITE), is_crit)

	if trigger_traits:
		if path == "sword" and dmg > 0.0 and not is_dummy:
			WEAPON_KM.SWORDS.hone(self)
		DAO.on_player_hit_enemy(self, e, dmg, is_crit, before_hp, path)
		# Extreme Physique Hit Triggers
		if EXTREME.is_active_extreme(run.cult):
			var ek := EXTREME.get_physique_key(run.cult)
			if ek == "dali_zhenwu":
				if EXTREME.is_dark_limit_unsealed(run.cult) and float(extreme_state.get("human_phantom_cd", 0.0)) <= 0.0:
					extreme_state["human_phantom_cd"] = 3.0
					var ph_dmg := 22.0 + float(run.cult.get("zhuanshu", 1)) * 8.0 + float(cached_stats.get("melee_damage", 0)) * 0.9
					_pulse_aoe(e["pos"], 165.0, ph_dmg, Color("ffbe63"), "strength", 140.0, 0.0, 0.0, "physique:" + ek + ":pulse")
					_spawn_float(e["pos"] + Vector2(0, -48), "人力虚影", Color("ffbe63"), true)
				extreme_state["martial_st"] = int(extreme_state.get("martial_st", 0)) + 1
				if int(extreme_state["martial_st"]) >= 10:
					extreme_state["martial_st"] = 0
					_pulse_aoe(player_pos, 210.0, 18.0 + float(run.cult.get("zhuanshu", 1)) * 7.0 + float(cached_stats.get("melee_damage", 0)) * 1.4,
						Color("f5b847"), "strength", 160.0, 0.0, 0.0, "physique:" + ek + ":pulse")
			elif ek == "wanjin_miaohua":
				extreme_state["wg_hits"] = int(extreme_state.get("wg_hits", 0)) + 1
				if int(extreme_state["wg_hits"]) >= 15 and int(extreme_state.get("wg_gold", 0)) < 24:
					extreme_state["wg_hits"] = 0
					_reward_wanjin_gold()
			elif ek == "tairi_yangmang" and player_pos.distance_to(e["pos"]) > 200.0:
				_extreme_bonus(e, dmg * 0.20, "light", push_dir)
			elif ek == "guyue_yinhuang" and float(e["hp"]) < float(e["max_hp"]) * 0.45:
				_extreme_bonus(e, dmg * 0.28, "dark", push_dir)
				run.cult["zhenyuan"] = minf(float(run.cult["zuida_zhenyuan"]), float(run.cult["zhenyuan"]) + 8.0)
			elif ek == "xiaoyao_zhixin" and float(e.get("wisdom_mark_t", 0.0)) > 0.0:
				_extreme_bonus(e, dmg * 0.30, "wisdom", push_dir)
				run.cult["zhenyuan"] = minf(float(run.cult["zuida_zhenyuan"]), float(run.cult["zhenyuan"]) + 12.0)
				_reduce_wisdom_cooldown()

	if trigger_traits and dmg > 0.0:
		gu_momentum = minf(100.0, gu_momentum + 7.0)
		divine_charge = minf(100.0, divine_charge + 3.5)

	# Lifesteal (global stat + weapon independent lifesteal!)
	var ls_prob := lifesteal_chance(cached_stats, weapon_opts)
	if ls_prob > 0.0 and run.rng.randf() < ls_prob:
		_heal_player(1)

	if float(e["hp"]) <= 0.0:
		var idx := enemies.find(e)
		if idx >= 0:
			_kill_enemy(idx)


# Physique bonuses bypass damage modifiers, lifesteal and on-hit procs.
func _extreme_bonus(enemy: Dictionary, amount: float, path: String, direction: Vector2) -> void:
	var hp_before := float(enemy["hp"])
	enemy["hp"] = hp_before - amount
	if amount > 0.0 and hp_before > 0.0:
		_report_hit(enemy, path, minf(amount, hp_before), false, direction, Vector2.ZERO, 0.0, {}, {})


# All damage sources report the result independently of critical/trait eligibility.
# Feedback never applies another hit or rolls the gameplay random generator.
func _report_hit(enemy: Dictionary, path: String, damage: float, critical: bool, push_dir: Vector2,
		impulse: Vector2, resistance: float, source: Dictionary, contact: Dictionary) -> void:
	if not visual_fx_enabled and not enemy_hit.has_connections():
		return
	var direction: Vector2 = contact.get("direction", push_dir)
	if direction.is_zero_approx():
		direction = facing_dir if not facing_dir.is_zero_approx() else Vector2.RIGHT
	var rank := int(source.get("rank", 1))
	var killer_move := bool(source.get("killer_move", false))
	var marks := int(run.marks.get(path, 0))
	var periodic := bool(contact.get("periodic", false))
	var target: Vector2 = enemy["pos"]
	_hit_seq += 1
	var attack_id := int(contact.get("attack_id", 0))
	var hit := {
		"seq": _hit_seq,
		"attack_id": attack_id,
		"position": contact.get("position", target - direction * float(enemy["radius"])),
		"direction": direction, "path": path, "target_uid": int(enemy["uid"]),
		"damage": damage, "critical": critical, "lethal": float(enemy["hp"]) <= 0.0,
		"is_boss": bool(enemy.get("is_boss", false)),
		"is_elite": bool(enemy.get("is_elite", false)),
		"knockback": impulse, "knockback_scale": resistance,
		"marks": marks, "rank": rank, "killer_move": killer_move, "periodic": periodic,
		"strength": HIT_FEEDBACK.hit_strength(critical, killer_move, periodic, rank, marks),
	}
	var dup_key := ""
	var duplicate_hit := false
	if attack_id > 0:
		dup_key = "%d:%d" % [attack_id, int(enemy["uid"])]
		duplicate_hit = _hit_dedup.has(dup_key)
		if not duplicate_hit:
			if _hit_dedup.size() > 512:
				_hit_dedup.clear()
			_hit_dedup[dup_key] = true
	if visual_fx_enabled and not duplicate_hit:
		_apply_hit_feedback(enemy, hit, contact)
	if growth_frame != null and source.has("move_id"):
		hit.move_id = source.move_id
	enemy_hit.emit(hit)


func _apply_hit_feedback(enemy: Dictionary, hit: Dictionary, contact: Dictionary) -> void:
	var path: String = hit["path"]
	var strength: float = hit["strength"]
	var current: Dictionary = enemy.get("hit_pose", {})
	var elapsed_since := elapsed - float(current.get("start", -1.0))
	var stronger := strength > float(current.get("strength", 0.0)) + 0.15
	var periodic: bool = hit["periodic"]
	var can_react := stronger or elapsed_since >= HIT_POSE_MIN_GAP
	if periodic and elapsed_since < 0.18:
		can_react = false
	if can_react and not hit["lethal"]:
		var pose := HIT_FEEDBACK.make_pose(hit, elapsed, run.path_color(path))
		# A stronger hit may change the reaction without restarting a held pose.
		if not current.get("periodic", false) and elapsed_since < HIT_POSE_MIN_GAP:
			pose["start"] = current["start"]
		enemy["hit_pose"] = pose
		if float(pose["shake"]) > 0.0 and elapsed >= _next_hit_shake:
			add_screen_feel(0.0, float(pose["shake"]))
			_next_hit_shake = elapsed + 0.085

	# The ice sweep already draws its own shatter. Keep strong hits visible in
	# crowds by reserving the last two flashes for direct damage.
	if contact.get("ice_sweep", false) or _hit_burst_budget < (3.0 if periodic else 1.0):
		return
	if not can_react and not hit["lethal"] and (periodic or path == current.get("path", "")):
		return
	var follow_up: bool = not can_react and not hit["lethal"]
	if follow_up:
		if current.get("accent", "") == path:
			return
		current["accent"] = path
	_hit_burst_budget -= 1.0
	var texture: String = contact.get("texture", "")
	if texture.is_empty():
		texture = GU_VFX.resolve_path_hit(path)
	var duration := 0.13 if periodic else (0.23 if hit["lethal"] else 0.17)
	var diameter := clampf(float(enemy["radius"]) * 2.15, 40.0, 60.0) * strength
	if follow_up:
		diameter *= 0.78
	if hit["lethal"]:
		diameter *= 1.12
	fx_impacts.append({"pos": hit["position"], "dir": hit["direction"], "tex": texture,
		"target_uid": hit["target_uid"], "path": path,
		"size": diameter, "left": duration, "duration": duration, "periodic": periodic,
		"follow_up": follow_up})


func _drop_kill_gold(enemy: Dictionary) -> void:
	if enemy.get("is_boss", false):
		_spawn_pickup(enemy.pos, "gold", 6 + int(run.wave) / 2)
	elif enemy.get("is_elite", false):
		_spawn_pickup(enemy.pos, "gold", 2)
	else:
		# Soft economy taper under high wave density while keeping kill XP flowing.
		var drop_chance := 1.0 if run.wave_kills <= 28 else (0.70 if run.wave_kills <= 50 else 0.48)
		if drop_chance >= 1.0 or run.rng.randf() < drop_chance:
			_spawn_pickup(enemy.pos, "gold", 1)
		else:
			run.gain_xp(2.2)


func _kill_enemy(idx: int) -> void:
	if idx < 0 or idx >= enemies.size():
		return
	var e: Dictionary = enemies[idx]
	if e.has("gu_guard"):
		WILD_GU.release_if_hurt(self, e)
	enemies.remove_at(idx)
	if growth_frame != null:
		growth_frame.record_kill(e.uid)
	else:
		LUCK_AMBUSH.on_enemy_killed(self, e)
	run.wave_kills += 1
	run.kills_total += 1
	if bool(e.get("is_boss", false)):
		run.meta_bosses_slain += 1
	combo_count += 1
	combo_timer = 3.5
	var boss_or_elite := bool(e.get("is_boss", false)) or bool(e.get("is_elite", false))
	divine_charge = minf(100.0, divine_charge + (25.0 if boss_or_elite else 9.0))
	if bool(e.get("is_boss", false)):
		add_screen_feel(0.042, 12.0)
	elif bool(e.get("is_elite", false)):
		add_screen_feel(0.025, 7.0)
	else:
		add_screen_feel(0.0, 2.0)
	_drop_kill_gold(e)
	if run.rng.randf() < 0.14 or bool(e.get("is_elite", false)):
		_spawn_pickup(e["pos"] + Vector2(8, 6), "fruit", 3)

	# Soul Capture (double in hu_immortal!) & Guts Gu synergy on Haunted kills
	if float(e.get("haunted_t", 0.0)) > 0.0 or int(run.insight.get("soul", 0)) >= 25 or run.arena_id == "hu_immortal":
		SOUL.record_wave_capture(run.soul, run.arena_id == "hu_immortal")
	if float(e.get("haunted_t", 0.0)) > 0.0 and int(run.items.get("item_ri_guts_gu", 0)) > 0:
		item_runtime["guts_stacks"] = mini(20, int(item_runtime.get("guts_stacks", 0)) + 1)
		if float(item_runtime.get("guts_burst_cd", 0.0)) <= 0.0:
			item_runtime["guts_burst_cd"] = 0.40
			_pulse_aoe(e["pos"], 95.0, 12.0 * float(run.dao_multiplier_for("soul").get("multiplier", 1.0)) + float(cached_stats.get("elemental_damage", 0)) * 0.6, Color("c792ea"), "soul", 40.0, 0.0, 0.0, "res://art/mod/vfx/vfx_soul_howl_wave.png")
		if float(item_runtime.get("guts_heal_cd", 0.0)) <= 0.0:
			item_runtime["guts_heal_cd"] = 0.80
			_heal_player(1)

	# Poison spread to nearby enemies on death
	if int(e.get("poison_stacks", 0)) > 0:
		var spread_cnt := 0
		for oe in enemies:
			if (oe["pos"] as Vector2).distance_to(e["pos"]) <= 140.0 and spread_cnt < 2:
				apply_poison(oe, maxf(2.0, float(e.get("poison_dmg", 4.0)) * 0.70), true)
				spread_cnt += 1

	DAO.on_enemy_killed(self, e)
	if growth_frame == null:
		EVENTS.on_enemy_killed(self, e)
	var physique := EXTREME.get_physique_key(run.cult) if EXTREME.is_active_extreme(run.cult) else ""
	if physique == "wanjin_miaohua":
		extreme_state["wg_kills"] = int(extreme_state.get("wg_kills", 0)) + 1
		if int(extreme_state["wg_kills"]) >= 8 and int(extreme_state.get("wg_gold", 0)) < 24:
			extreme_state["wg_kills"] = 0
			_reward_wanjin_gold()
	elif physique == "guyue_yinhuang" and elapsed >= float(extreme_state.get("shadow_step_at", 0.0)):
		extreme_state["shadow_step_at"] = elapsed + 8.0
		extreme_state["shadow_step_until"] = elapsed + 2.5
		_physique_notice(player_pos, physique, "踏影", Color("b991ed"))


func _hurt_player(raw_dmg: int, from_pos: Vector2, is_projectile: bool = false) -> void:
	# Dodge check
	if run.rng.randf() < float(cached_stats.get("dodge", 0)) / 100.0:
		_spawn_float(player_pos + Vector2(0, -24), "闪避", Color("a8e6ff"))
		if int(run.insight.get("wind", 0)) >= 50:
			_pulse_aoe(player_pos, 145.0, 16.0 + float(cached_stats.get("speed", 0)) * 0.9, Color("69f5d4"), "wind", 110.0)
		if int(run.insight.get("dark", 0)) >= 100:
			trait_state["dark_veil_t"] = 2.0
		if int(run.insight.get("cloud", 0)) >= 50:
			_heal_player(1)
		if int(run.insight.get("space", 0)) >= 75:
			trait_state["space_step_t"] = 1.2
			_pulse_aoe(player_pos, 150.0, 12.0, Color("a890ff"), "space", 120.0)
		return

	# Check luck/shadow/bone shields
	if int(trait_state.get("luck_shield", 0)) > 0:
		trait_state["luck_shield"] = 0
		run.gold += 12
		invuln_timer = 0.5
		_spawn_float(player_pos + Vector2(0, -28), "运盾破·得12元石!", Color("ffe270"))
		return
	if int(trait_state.get("shadow_shield", 0)) > 0:
		trait_state["shadow_shield"] = int(trait_state["shadow_shield"]) - 1
		invuln_timer = 0.5
		_pulse_aoe(player_pos, 150.0, 32.0 + float(cached_stats.get("speed", 0)) * 0.9, Color("7256b8"), "shadow", 110.0)
		return
	if int(trait_state.get("bone_shield", 0)) > 0:
		trait_state["bone_shield"] = int(trait_state["bone_shield"]) - 1
		invuln_timer = 0.45
		if int(run.insight.get("bone", 0)) >= 50:
			for bi in range(6):
				_spawn_slash_ray(player_pos, player_pos + Vector2.RIGHT.rotated(TAU * float(bi) / 6.0) * 175.0, Color("f7ebc4"), 18.0 + float(cached_stats.get("armor", 0)) * 2.0, "bone")
		return
	if int(trait_state.get("talent_aegis", 0)) > 0:
		trait_state["talent_aegis"] = int(trait_state["talent_aegis"]) - 1
		invuln_timer = 0.50
		var ap := str(trait_state.get("talent_aegis_path", run.cult.get("main_path", "moon")))
		_pulse_aoe(player_pos, 165.0, 26.0 + float(run.marks.get(ap, 0)) * 0.14, run.path_color(ap), ap, 130.0, 0.35, 1.8)
		_spawn_float(player_pos + Vector2(0, -28), "道果护盾挡伤!", run.path_color(ap))
		return

	var actual_f := float(raw_dmg) * armor_damage_multiplier(cached_stats)

	var rear_hit := (from_pos - player_pos).dot(facing_dir) < 0.0
	if elapsed >= utility_guard_until or (utility_guard_rear_only and not rear_hit):
		_trigger_equipped_utility("defense", rear_hit)
	var guarded_hit := elapsed < utility_guard_until and (not utility_guard_rear_only or rear_hit)
	if guarded_hit:
		actual_f *= 1.0 - utility_guard_ratio
	if stone_absorb_vuln_t > 0.0:
		actual_f *= 1.25
		if not guarded_hit:
			var cap_s: float = float(run.cult.get("zuida_zhenyuan", 440.0))
			var lost_e := minf(float(run.cult.get("zhenyuan", 0.0)), cap_s * 0.08)
			run.cult["zhenyuan"] = maxf(0.0, float(run.cult.get("zhenyuan", 0.0)) - lost_e)
			_spawn_float(player_pos + Vector2(0, -54), "调息遇袭!", Color("ff9e64"))

	var actual := maxi(1, int(round(actual_f)))
	var physique := EXTREME.get_physique_key(run.cult) if EXTREME.is_active_extreme(run.cult) else ""
	if not physique.is_empty():
		if physique == "dali_zhenwu":
			actual = maxi(1, int(round(float(actual) * 0.85)))
			if elapsed < float(extreme_state.get("martial_guard_until", 0.0)):
				extreme_state.erase("martial_guard_until")
				actual = maxi(0, actual - 4)
				_physique_notice(player_pos, physique, "真武守势", Color("f5b847"))
				if actual == 0:
					invuln_timer = maxf(invuln_timer, 0.15)
					return
		elif physique == "yanhuang_leize":
			actual = maxi(1, int(round(float(actual) * (0.75 if is_projectile else 0.90))))

	var before_hp := hp
	hp -= float(actual)
	invuln_timer = 0.55
	add_screen_feel(0.032, 9.5)
	_spawn_float(player_pos + Vector2(-32, -39), "-%d" % actual, Color("ff5c5c"), true)
	var kdir := from_pos.direction_to(player_pos)
	last_hurt_at = elapsed
	hurt_direction = kdir
	if growth_frame != null:
		player_pos = growth_frame.move_player.call(player_pos, player_pos + kdir * 16.0)
	else:
		player_pos += kdir * 16.0
	DAO.on_hurt(self, float(actual), before_hp)
	if hp > 0.0 and physique == "beiming_bingpo" and elapsed >= float(extreme_state.get("frost_guard_at", 0.0)):
		extreme_state["frost_guard_at"] = elapsed + 8.0
		_physique_slow(player_pos, 125.0, 0.35, 1.6)
		_pulse_aoe(player_pos, 125.0, 0.0, Color("7ce8ff"), "ice", 0.0, 0.0, 0.0, "physique:" + physique + ":pulse")
		_physique_notice(player_pos, physique, "寒衣反震", Color("7ce8ff"))

	if not guarded_hit and WILD_GU.refining(self):
		WILD_GU.interrupt(self, "受袭 · 炼化中断")
	if hp > 0.0 and not km_channel.is_empty():
		if guarded_hit:
			_spawn_float(player_pos + Vector2(0, -48), "护体稳招!", Color("8cd8f5"))
		else:
			_trigger_km_backlash()

	if hp <= 0.0:
		_resolve_player_death()


func _resolve_player_death() -> void:
	hp = 0.0
	player_dead = true
	_cicada_rewind_pending = not _cicada_checkpoint.is_empty()


func _heal_player(amount: int) -> void:
	if amount <= 0:
		return
	var mhp := float(cached_stats.get("max_hp", 15))
	var before := hp
	hp = minf(mhp, hp + float(amount))
	if hp > before:
		_spawn_float(player_pos + Vector2(0, -28), "+%d" % int(round(hp - before)), Color("67eb8a"))
		if int(run.insight.get("wood", 0)) >= 75:
			trait_state["wood_heal_bonus"] = mini(24, int(trait_state.get("wood_heal_bonus", 0)) + 2)


func _pulse_aoe(center: Vector2, radius: float, dmg: float, col: Color, path: String, push: float = 0.0, slow_r: float = 0.0, slow_d: float = 0.0, vfx_tex: String = "", weapon_opts: Dictionary = {}, ice_cast: Dictionary = {}) -> int:
	var rtex := vfx_tex if vfx_tex != "" else GU_VFX.resolve_path_ring(path)
	var ice_sweep := rtex == GU_VFX.ICE_BLADE_SWEEP
	if ice_sweep:
		var sweep := _spawn_ring(center, radius, col, 0.23, rtex, float(ice_cast.get("angle", facing_dir.angle())))
		if not sweep.is_empty():
			sweep["source"] = ice_cast.get("source", center)
			sweep["gu_id"] = weapon_opts.get("gu_id", "")
	else:
		var duration := 0.42
		if rtex.begins_with("physique:"):
			var stage := rtex.get_slice(":", 2)
			duration = 0.80 if stage == "seal" else (0.56 if stage == "surge" else 0.46)
		_spawn_ring(center, radius, col, duration, rtex, facing_dir.angle(), path, str(weapon_opts.get("gu_id", "")))
	var ice_impacts := 0
	var hits := 0
	# Rank metadata on secondary explosions must not roll criticals or traits.
	var allow_c := weapon_opts.has("crit_chance")
	for e in enemies.duplicate():
		if center.distance_to(e["pos"]) <= radius:
			if growth_frame != null and not growth_frame.segment(center, e.pos).wall.is_empty():
				continue
			hits += 1
			var impact: Vector2 = e["pos"]
			var outward := center.direction_to(impact)
			if ice_sweep and visual_fx_enabled and dmg > 0.0 and ice_impacts < 5 and float(e["hp"]) > 0.0:
				var body_radius := float(e["radius"])
				var hit := _spawn_ring(impact - outward * body_radius * 0.36, body_radius,
					col, 0.20, GU_VFX.ICE_BLADE_IMPACT, outward.angle())
				hit["height"] = body_radius * 0.55
				ice_impacts += 1
			if slow_r > 0.0:
				e["slow_t"] = maxf(float(e.get("slow_t", 0.0)), slow_d)
				e["slow_ratio"] = maxf(float(e.get("slow_ratio", 0.0)), slow_r)
			if absf(push) > 0.01:
				e["pos"] = impact + outward * clampf(push * 0.25, -36.0, 36.0)
				if growth_frame != null:
					e.pos = growth_frame.sweep(impact, e.pos, e.radius)
			if dmg > 0.0:
				var contact := {"position": impact, "direction": -outward if push < 0.0 else outward,
					"ice_sweep": ice_sweep}
				_damage_enemy(e, dmg, allow_c, allow_c, path, 0.0, 0.0, center, maxf(0.0, push * 0.5), weapon_opts, contact)
				if rtex.begins_with("physique:yanhuang_leize:") and rtex.get_slice(":", 2) != "seal" and float(e["hp"]) > 0.0:
					if float(e.get("burn_t", 0.0)) <= 0.0:
						e["burn_dps"] = 0.0
					if float(e.get("burn_dps", 0.0)) <= 4.0:
						apply_burn(e, 2.0, 4.0)
	for pil in event_state.get("pillars", []):
		if bool(pil["alive"]) and center.distance_to(pil["pos"]) <= radius and dmg > 0.0:
			if ice_sweep and visual_fx_enabled and ice_impacts < 5:
				var impact: Vector2 = pil["pos"]
				var outward := center.direction_to(impact)
				var hit := _spawn_ring(impact - outward * 14.0, 20.0, col, 0.20, GU_VFX.ICE_BLADE_IMPACT, outward.angle())
				hit["height"] = 19.0
				ice_impacts += 1
			pil["hp"] = float(pil["hp"]) - (1.0 if bool(pil.get("is_mine", false)) else dmg)
			if float(pil["hp"]) <= 0.0:
				pil["alive"] = false
				EVENTS.on_pillar_destroyed(self, pil)
	return hits


func damage_arena_prop(prop: Dictionary, amount: float) -> void:
	PICKUPS.damage_arena_prop(self, prop, amount)


func _spawn_slash_arc(center: Vector2, dir: Vector2, radius: float, dmg: float, col: Color, path: String, vfx_tex: String = "", weapon_opts: Dictionary = {}) -> int:
	var stex := vfx_tex if vfx_tex != "" else GU_VFX.resolve_path_ring(path)
	fx_slashes.append({"pos": center, "dir": dir, "radius": radius, "color": col, "path": path, "tex": stex,
		"gu_id": weapon_opts.get("gu_id", ""), "left": 0.28, "max_left": 0.28})
	var sl_s := float(weapon_opts.get("slow_s", 0.0))
	var kb_px := clampf(160.0 + float(weapon_opts.get("knockback", 3.0)) * 18.0, 120.0, 320.0)
	var hits := 0
	for e in enemies.duplicate():
		if float(e.hp) > 0.0 and _in_melee_arc(center, dir, radius, e["pos"]):
			if growth_frame != null and not growth_frame.segment(center, e.pos).wall.is_empty():
				continue
			hits += 1
			_damage_enemy(e, dmg, true, true, path, sl_s, 0.0, center, kb_px, weapon_opts)
			if weapon_opts.has("sword_intent") and float(e.hp) > 0.0:
				_damage_enemy(e, weapon_opts.sword_intent, false, false, path, 0.0, 0.0, center, 0.0,
					{"gu_id": weapon_opts.gu_id, "rank": weapon_opts.rank})
	for pil in event_state.get("pillars", []):
		if bool(pil["alive"]) and _in_melee_arc(center, dir, radius, pil["pos"]):
			damage_arena_prop(pil, dmg)
	return hits


func _spawn_slash_ray(a: Vector2, b: Vector2, col: Color, dmg: float, path: String,
		trigger_traits: bool = true, source: Dictionary = {}) -> void:
	if growth_frame != null:
		var clip: Dictionary = growth_frame.segment(a, b)
		b = clip.to
		if not clip.wall.is_empty():
			growth_frame.contact(b, clip.wall, "basic")
	fx_rays.append({"a": a, "b": b, "color": col, "path": path, "tex": GU_VFX.resolve_path_beam(path), "left": 0.28, "max_left": 0.28})
	for e in enemies.duplicate():
		var closest := Geometry2D.get_closest_point_to_segment(e["pos"], a, b)
		if closest.distance_to(e["pos"]) <= float(e["radius"]) + 16.0:
			var contact := {"position": closest, "direction": a.direction_to(b)}
			_damage_enemy(e, dmg, trigger_traits, trigger_traits, path, 0.0, 0.0, a, 0.0, source, contact)


func _fire_single_proj(origin: Vector2, dir: Vector2, spd: float, dmg: float, max_dist: float, piercing: int, col: Color, path: String, slow_s: float = 0.0, bounce: int = 0, burn_s: float = 0.0, vfx_tex: String = "", boomerang: bool = false, kb: float = 115.0, draw_size: float = 0.0, hit_tex: String = "", extra: Dictionary = {}) -> void:
	PROJECTILES.fire_single_proj(self, origin, dir, spd, dmg, max_dist, piercing, col, path, slow_s, bounce, burn_s, vfx_tex, boomerang, kb, draw_size, hit_tex, extra)


func _apply_combo_momentum() -> void:
	if combo_count >= 50:
		trait_temp_stats["stat_attack_speed"] = int(trait_temp_stats.get("stat_attack_speed", 0)) + 12
		trait_temp_stats["stat_crit_chance"] = int(trait_temp_stats.get("stat_crit_chance", 0)) + 8
	elif combo_count >= 30:
		trait_temp_stats["stat_attack_speed"] = int(trait_temp_stats.get("stat_attack_speed", 0)) + 8
		trait_temp_stats["stat_crit_chance"] = int(trait_temp_stats.get("stat_crit_chance", 0)) + 5
	elif combo_count >= 15:
		trait_temp_stats["stat_attack_speed"] = int(trait_temp_stats.get("stat_attack_speed", 0)) + 5


func has_enemy_in_range(origin: Vector2, radius: float) -> bool:
	var r2 := radius * radius
	for e in enemies:
		if float(e.get("hp", 0.0)) > 0.0 and origin.distance_squared_to(e["pos"]) <= r2:
			return true
	return false


func record_recent_attack(kind: String, pos: Vector2, dir: Vector2, dmg: float, rng_px: float, path: String, col: Color, tex: String) -> void:
	recent_attacks.append({"kind": kind, "pos": pos, "dir": dir, "dmg": dmg, "radius": rng_px, "path": path, "color": col, "tex": tex})
	if recent_attacks.size() > 4:
		recent_attacks.pop_front()


func queue_delayed_effect(entry: Dictionary) -> void:
	if delayed_effects.size() >= 32:
		delayed_effects.pop_front()
	delayed_effects.append(entry)


func _tick_delayed_effects(dt: float) -> void:
	for i in range(delayed_effects.size() - 1, -1, -1):
		var de: Dictionary = delayed_effects[i]
		de["left"] = float(de["left"]) - dt
		if float(de["left"]) > 0.000001:
			continue
		var dk := str(de.get("kind", ""))
		if dk == "moon_followup":
			WEAPON_KM.fire_moon_cut(self, de)
			delayed_effects.remove_at(i)
			continue
		var dpos: Vector2 = de["pos"]
		var drad := float(de.get("radius", 90.0))
		var ddmg := float(de.get("dmg", 16.0))
		var dpath := str(de.get("path", "time"))
		var dcol: Color = de.get("color", Color.WHITE)
		var dtex := str(de.get("tex", ""))
		var dwopts: Dictionary = de.get("wopts", {})
		if dk == "time_echo":
			var ddir: Vector2 = de.get("dir", Vector2.RIGHT)
			_spawn_slash_arc(dpos, ddir, drad, ddmg, dcol, dpath, dtex, dwopts)
		else:
			_pulse_aoe(dpos, drad, ddmg, dcol, dpath, 85.0, 0.0, 0.0, dtex, dwopts)
		delayed_effects.remove_at(i)


func add_tether_pin(pos: Vector2, dmg: float, path: String, rank: int = 1) -> void:
	tether_pins.append({"pos": pos, "left": 4.5, "dmg": dmg, "path": path, "rank": rank, "tick": 0.0})
	if tether_pins.size() > 4:
		tether_pins.pop_front()


func _tick_tether_pins(dt: float) -> void:
	for i in range(tether_pins.size() - 1, -1, -1):
		var tp: Dictionary = tether_pins[i]
		tp["left"] = float(tp["left"]) - dt
		if float(tp["left"]) <= 0.0:
			tether_pins.remove_at(i)
	if tether_pins.size() < 2:
		return
	var head: Dictionary = tether_pins[0]
	head["tick"] = float(head.get("tick", 0.0)) + dt
	if float(head["tick"]) < 0.45:
		return
	head["tick"] = 0.0
	for pi in range(tether_pins.size() - 1):
		var a: Vector2 = tether_pins[pi]["pos"]
		var b: Vector2 = tether_pins[pi + 1]["pos"]
		var pdmg := float(tether_pins[pi]["dmg"])
		for e in enemies.duplicate():
			var c := Geometry2D.get_closest_point_to_segment(e["pos"], a, b)
			if c.distance_to(e["pos"]) <= float(e["radius"]) + 12.0:
				var contact := {"position": c, "direction": a.direction_to(b)}
				_damage_enemy(e, pdmg, false, false, str(tether_pins[pi]["path"]), 0.0, 0.0, a,
					0.0, {"rank": tether_pins[pi].get("rank", 1)}, contact)


func apply_bleed(e: Dictionary, base_dmg: float) -> void:
	var ticks := 5 if int(run.marks.get("blood", 0)) >= 25 else 4
	var b_dmg := maxf(2.0, base_dmg * 0.28)
	var stacks: Array = e.get("bleed_stacks", [])
	if stacks.size() < 3:
		stacks.append({"left_ticks": ticks, "tick_acc": 0.0, "dmg": b_dmg})
	else:
		var min_i := 0
		for si in range(1, stacks.size()):
			if int(stacks[si]["left_ticks"]) < int(stacks[min_i]["left_ticks"]):
				min_i = si
		stacks[min_i]["left_ticks"] = ticks
		stacks[min_i]["dmg"] = maxf(float(stacks[min_i]["dmg"]), b_dmg)
	e["bleed_stacks"] = stacks


func apply_poison(e: Dictionary, base_dmg: float, from_spread: bool = false) -> void:
	var cur := int(e.get("poison_stacks", 0))
	var nxt := mini(3, cur + 1) if not from_spread else maxi(1, cur)
	e["poison_stacks"] = nxt
	e["poison_t"] = 8.0
	var p_scale := float(run.dao_multiplier_for("poison").get("multiplier", 1.0)) * maxf(0.5, 1.0 + float(cached_stats.get("percent_damage", 0)) / 100.0)
	var pdmg := maxf(2.0, base_dmg * 0.30 * p_scale + float(cached_stats.get("elemental_damage", 0)) * 0.22)
	e["poison_dmg"] = maxf(float(e.get("poison_dmg", 0.0)), pdmg)


func apply_law_mark(e: Dictionary, dur: float = 3.0) -> void:
	e["law_mark_t"] = maxf(float(e.get("law_mark_t", 0.0)), dur)


func apply_burn(e: Dictionary, dur: float, dps: float, path: String = "flame") -> void:
	e["burn_t"] = maxf(float(e.get("burn_t", 0.0)), dur)
	if dps >= float(e.get("burn_dps", 0.0)):
		e["burn_dps"] = dps
		e["burn_path"] = "refinement" if path == "refinement" else "flame"


func _report_periodic(enemy: Dictionary, path: String, damage: float) -> void:
	if damage > 0.0:
		_report_hit(enemy, path, damage, false, Vector2.UP, Vector2.ZERO, 0.0, {},
			{"periodic": true, "position": enemy["pos"]})


func _trigger_proj_on_hit(p: Dictionary, e: Dictionary, impact: Vector2) -> void:
	PROJECTILES.trigger_proj_on_hit(self, p, e, impact)


func _trigger_proj_on_end(p: Dictionary) -> void:
	PROJECTILES.trigger_proj_on_end(self, p)


func _spawn_zone_hazard(pos: Vector2, rad: float, dur: float, col: Color, kind: String, dmg: float,
		interval: float, lightning_flag: bool, source: Dictionary = {}) -> void:
	zone_hazards.append({"pos": pos, "radius": rad, "left": dur, "max_dur": dur, "color": col,
		"kind": kind, "dmg": dmg, "interval": interval, "lightning": lightning_flag, "tick": 0.0, "source": source})


func _clear_enemy_bullets(center: Vector2, radius: float) -> int:
	return PROJECTILES.clear_enemy_bullets(self, center, radius)


func _weapon_proj_speed(wid: String, ws: Dictionary) -> float:
	if wid == "weapon_ri_white_boar_gu":
		return 720.0
	if wid == "weapon_ri_bone_spear":
		return 1250.0
	if wid == "weapon_ri_fire_snake" or wid == "weapon_ri_fire_snake_gu" or wid == "weapon_ri_fire_claw_gu":
		return 950.0
	return maxf(250.0, float(ws.get("projectile_speed", 900.0)))


func predict_target_pos(origin: Vector2, target: Dictionary, proj_spd: float) -> Vector2:
	if target.is_empty():
		return origin
	var tpos: Vector2 = target.get("pos", origin)
	var tvel: Vector2 = target.get("vel", Vector2.ZERO)
	if tvel.length_squared() < 4.0 or proj_spd <= 50.0:
		return tpos
	var pred: Vector2 = tpos
	var spd := maxf(250.0, proj_spd)
	for _iter in range(2):
		var dist := origin.distance_to(pred)
		var lead_t := clampf(dist / spd, 0.0, 0.42)
		pred = tpos + tvel * lead_t
		if growth_frame == null:
			pred.x = clampf(pred.x, 24.0, arena_rect.size.x - 24.0)
			pred.y = clampf(pred.y, 24.0, arena_rect.size.y - 24.0)
	return pred


func _has_melee_target(dir: Vector2, radius: float, spread := 0.0) -> bool:
	return PROJECTILES.has_melee_target(self, dir, radius, spread)


static func _in_melee_arc(center: Vector2, dir: Vector2, radius: float, target: Vector2, min_dot := 0.25) -> bool:
	return PROJECTILES.in_melee_arc(center, dir, radius, target, min_dot)


func _best_aim_target(origin: Vector2, max_r: float, exclude_uid: int = -1, use_radius: bool = true) -> Dictionary:
	var best: Dictionary = {}
	var best_score := 1e18
	for e in enemies:
		if int(e["uid"]) == exclude_uid or float(e.get("hp", 0.0)) <= 0.0:
			continue
		var er := float(e.get("radius", 20.0)) if use_radius else 0.0
		var distance_sq := origin.distance_squared_to(e["pos"])
		if distance_sq > (max_r + er) * (max_r + er):
			continue
		if growth_frame != null and not growth_frame.segment(origin, e.pos).wall.is_empty():
			continue
		# Prefer nearby, wounded or marked enemies.
		var score := maxf(0.0, sqrt(distance_sq) - er)
		if float(e["hp"]) <= float(e["max_hp"]) * 0.35:
			score *= 0.88
		if float(e.get("wisdom_mark_t", 0.0)) > 0.0 or float(e.get("star_mark_t", 0.0)) > 0.0:
			score *= 0.85
		if score < best_score:
			best_score = score
			best = e
	return best


func _nearest_enemy(origin: Vector2, max_r: float, exclude_uid: int = -1, exclude: Array = []) -> Dictionary:
	var best: Dictionary = {}
	var best_d2 := max_r * max_r
	for e in enemies:
		if int(e["uid"]) == exclude_uid or exclude.has(e["uid"]) or float(e["hp"]) <= 0.0:
			continue
		var d2 := origin.distance_squared_to(e["pos"])
		if d2 <= best_d2:
			if growth_frame != null and not growth_frame.segment(origin, e.pos).wall.is_empty():
				continue
			best_d2 = d2
			best = e
	return best


func _nearest_pillar_target(origin: Vector2, max_r: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d2 := max_r * max_r
	for pil in event_state.get("pillars", []):
		if not bool(pil.get("alive", false)):
			continue
		var d2 := origin.distance_squared_to(pil["pos"])
		if d2 <= best_d2:
			best_d2 = d2
			best = pil
	return best


func _random_enemy(origin: Vector2, max_r: float) -> Dictionary:
	var pool: Array = []
	for e in enemies:
		if origin.distance_to(e["pos"]) <= max_r:
			pool.append(e)
	if pool.is_empty():
		return {}
	return pool[run.rng.randi_range(0, pool.size() - 1)]


func _spawn_pickup(pos: Vector2, kind: String, val: int) -> void:
	var pop_a: float = run.rng.randf_range(0.0, TAU)
	var pop_spd: float = run.rng.randf_range(65.0, 145.0)
	var pickup := {"pos": pos, "_draw_from": pos, "vel": Vector2.RIGHT.rotated(pop_a) * pop_spd,
		"magnet": false, "kind": kind, "val": val, "born_at": elapsed, "roll": cos(pop_a)}
	if kind == "rough":
		pickup["stone"] = run.make_mine_rough_stone()
	pickups.append(pickup)


func _spawn_ring(pos: Vector2, rad: float, col: Color, dur: float, vfx_tex: String = "", angle: float = 0.0,
		attack_path: String = "", gu_id: String = "") -> Dictionary:
	if not visual_fx_enabled:
		return {}
	if fx_rings.size() >= 72:
		fx_rings.pop_front()
	var ring := {"pos": pos, "radius": rad, "color": col, "tex": vfx_tex, "left": dur, "max_dur": dur, "angle": angle}
	if attack_path != "":
		ring["attack_path"] = attack_path
	if gu_id != "":
		ring["gu_id"] = gu_id
	fx_rings.append(ring)
	return ring


func _spawn_damage_label(enemy: Dictionary, amount: float, color: Color, critical := false, periodic := false) -> void:
	if amount <= 0.0 or not visual_fx_enabled or fx_floats.size() >= FLOAT_LIMIT:
		return
	# Stagger simultaneous procs above the model instead of covering the hit.
	var lane := 0
	if elapsed - float(enemy.get("label_time", -1.0)) < 0.12:
		lane = (int(enemy.get("label_lane", 0)) + 1) % 3
	enemy["label_time"] = elapsed
	enemy["label_lane"] = lane
	var side := 0.0 if lane == 0 else (-19.0 if lane == 1 else 19.0)
	var height := float(enemy["radius"]) * 2.05 + (12.0 if lane > 0 else 0.0)
	var at: Vector2 = enemy["pos"] + Vector2(side + _visual_rng.randf_range(-4.0, 4.0), -height)
	var label := str(maxi(1, roundi(amount))) + ("!" if critical else "")
	_spawn_float(at, "-" + label if periodic else label, color, critical)


func _spawn_float(pos: Vector2, text: String, col: Color, is_crit: bool = false) -> void:
	if visual_fx_enabled and fx_floats.size() < FLOAT_LIMIT:
		fx_floats.append({
			"pos": pos,
			"_draw_from": pos,
			"vel": Vector2(_visual_rng.randf_range(-28.0, 28.0), -95.0 if is_crit else -62.0),
			"text": text,
			"color": col,
			"is_crit": is_crit,
			"left": 0.72 if is_crit else 0.58,
			"max_left": 0.72 if is_crit else 0.58
		})
