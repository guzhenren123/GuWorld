extends RefCounted

signal weapon_cast(path: String, melee: bool)
signal enemy_hit(hit: Dictionary)

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const CONTROL_GU = preload("res://rules/brotato/control_gu.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const DAO = preload("res://rules/brotato/dao_traits.gd")
const EVENTS = preload("res://rules/brotato/arena_events.gd")
const WEAPON_KM = preload("res://rules/brotato/weapon_and_km.gd")
const GU_VFX = preload("res://rules/brotato/gu_vfx_atlas.gd")
const ENEMY_GRID = preload("res://rules/brotato/enemy_grid.gd")
const BOSS_HP_BY_WAVE := {5: 640, 10: 1240, 15: 2450, 20: 5600}
const HIT_FEEDBACK = preload("res://rules/brotato/hit_feedback.gd")
const HIT_POSE_MIN_GAP := 0.094
const HIT_BURST_LIMIT := 6.0
const HIT_BURSTS_PER_SECOND := 28.0
const FLOAT_LIMIT := 48
const CHARGE_TIME := 0.30
const CHARGE_SPEED := 410.0
const STAMINA_MAX := 100.0
const DASH_STAMINA_COST := 35.0
const STAMINA_RECOVERY_DELAY := 0.80
const STAMINA_RECOVERY_RATE := 12.0
const AUTO_STONE_RESTORE_SECONDS := 1.2
const STONE_ABSORB_COOLDOWN := 6.0
const ESSENCE_RECOVERY_DELAY := 0.85
const ESSENCE_ACTIVE_REGEN_RATIO := 0.50
const ESSENCE_LOW_REGEN_RATIO := 0.75
const ENEMY_DECAY_TIMERS := [
	"spawn_t", "flash_t", "slow_t", "law_mark_t", "haunted_t", "star_mark_t", "dream_mark_t", "wisdom_mark_t",
]
const ENEMY_ATTACKS := {
	"shooter": ["aimed"],
	"hound_shooter": ["fan"],
	"charger": ["lunge"],
	"tank": ["stomp"],
	"hound_tank": ["stomp"],
	"elite": ["lunge"],
	"boss": ["fan", "slam", "ring"],
}
const FLANK_SLOTS := [
	[Vector2(42, 6)], [Vector2(-46, 8), Vector2(46, 8)],
	[Vector2(-48, 12), Vector2(48, 12), Vector2(0, -40)],
	[Vector2(-48, -14), Vector2(48, -14), Vector2(-46, 24), Vector2(46, 24)],
	[Vector2(-50, -14), Vector2(50, -14), Vector2(-46, 24), Vector2(46, 24), Vector2(0, -44)],
	[Vector2(-52, -18), Vector2(52, -18), Vector2(-56, 8), Vector2(56, 8), Vector2(-44, 30), Vector2(44, 30)],
]

var run
const HALF := Vector2(740.0, 470.0)
var arena_rect := Rect2(0.0, 0.0, 1480.0, 940.0)
var elapsed := 0.0
var wave_duration := 25.0
var time_left := 25.0
var wave_over := false
var player_dead := false

var player_pos := Vector2(740.0, 470.0)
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
var dash_cd_max := 2.4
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
var _visual_rng := RandomNumberGenerator.new()
var _hit_burst_budget := HIT_BURST_LIMIT
var _next_hit_shake := 0.0
var _hit_seq := 0
var _hit_dedup: Dictionary = {}
var banner_text := ""
var banner_timer := 0.0
var aperture_ruptured := false
var _cicada_checkpoint: Dictionary = {}
var _cicada_rng_state := 0
var _cicada_rewind_pending := false
var _difficulty: Dictionary


func _init(p_run, wave_already_prepared := false) -> void:
	run = p_run
	_difficulty = run.DIFFICULTY.profile(run.difficulty_id)
	_visual_rng.seed = run.rng.seed + run.wave
	if not wave_already_prepared:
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


func rewind_with_cicada():
	if not _cicada_rewind_pending or not run.restore(_cicada_checkpoint):
		return null
	_cicada_rewind_pending = false
	run.reset_wave_combat_counters()
	run.levelup_choices.assign(_cicada_checkpoint["levelup_choices"])
	run.rng.state = _cicada_rng_state
	run.cicada_uses += 1
	run.cicada_last_wave = run.wave
	run.cult["zhenyuan"] = maxf(0.0, float(run.cult["zhenyuan"]) - float(run.cult["zuida_zhenyuan"]) * 0.20)
	run.cult["purified_essence"] = CULT_V2.get_purified_essence(run.cult)
	var rewound = get_script().new(run, true)
	rewound.visual_fx_enabled = visual_fx_enabled
	rewound.hold_gu_fire = hold_gu_fire
	rewound._spawn_ring(rewound.player_pos, 150.0, Color("8bf7e6"), 0.8, "res://art/mod/vfx/vfx_cicada_rebirth_dial.png")
	rewound.banner_text = "春秋蝉 · 回到本波开场 · 气运 -%d · 剩 %d 次" % [run.CICADA_LUCK_COST, 2 - run.cicada_uses]
	rewound.banner_timer = 2.8
	return rewound


func _sync_weapon_arrays() -> void:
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


func trigger_dash(dir_override: Vector2 = Vector2.ZERO) -> bool:
	if wave_over or player_dead or dash_cd > 0.0 or dash_timer > 0.0 or not has_dash_stamina():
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
	var clamped_n := clampi(total, 1, 6)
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
	time_left = maxf(0.0, time_left - sdt)
	if banner_timer > 0.0:
		banner_timer = maxf(0.0, banner_timer - sdt)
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
	EVENTS.tick_events(self, sdt)
	_tick_zone_hazards(sdt)
	cached_stats = run.compute_stats(trait_temp_stats)

	# Clamp HP to potentially modified max_hp
	var mhp: float = float(cached_stats["max_hp"])
	hp = clampf(hp, 0.0, mhp)

	# 2. Player Movement (Brotato crisp accel/decel + Guigu Dash)
	var mv := move_vec.limit_length(1.0)
	var base_spd := float(cached_stats["move_speed"])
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

	player_pos += player_vel * sdt
	player_pos.x = clampf(player_pos.x, 28.0, arena_rect.size.x - 28.0)
	player_pos.y = clampf(player_pos.y, 28.0, arena_rect.size.y - 28.0)

	# 3. HP Regeneration & Essence Regen / Depletion / Auto Stone
	var hreg := float(cached_stats.get("hp_regeneration", 0))
	if hreg > 0.0 and hp < mhp:
		regen_acc += sdt * (1.0 + hreg * 0.25)
		if regen_acc >= 1.8:
			regen_acc -= 1.8
			_heal_player(1)

	_tick_essence(sdt)

	# 4. Enemy Spawning
	_tick_spawner(sdt)

	# 5. Flanking Gu Weapons: smooth aiming, recoil/lunge recovery & firing
	_sync_weapon_arrays()
	ice_blade_ready_slots = 0
	var reserve := weapon_essence_reserve()
	var policy := str(run.cult.get("essence_policy", "balanced"))
	for i in range(run.weapons.size()):
		weapon_cds[i] = maxf(0.0, weapon_cds[i] - sdt)
		weapon_recoil[i] = maxf(0.0, weapon_recoil[i] - sdt * 52.0)
		weapon_lunge[i] = (weapon_lunge[i] as Vector2).move_toward(Vector2.ZERO, sdt * 195.0)
		weapon_swing_t[i] = maxf(0.0, weapon_swing_t[i] - sdt)
		if hold_gu_fire or not run.can_activate_weapon(i):
			continue

		var w: Dictionary = run.weapons[i]
		var weapon_id := str(w["id"])
		var ws: Dictionary = run.effective_weapon_stats(i, cached_stats)
		var fam_def: Dictionary = run.defs.weapons_by_id.get(weapon_id, {})
		var reserve_for_slot := 0.0 if policy == "primary_gu" and i == int(run.cult.get("primary_weapon_slot", 0)) else reserve
		if bool(fam_def.get("utility", false)):
			if str(fam_def["kind"]) == "control" and weapon_cds[i] <= 0.0:
				_cast_utility(i, fam_def, ws, reserve_for_slot)
			continue
		var w_origin: Vector2 = weapon_world_pos(i)
		var melee := str(fam_def.get("kind", "ranged")) == "melee" or weapon_id in WEAPON_KM.CENTERED_SLASH_WEAPONS
		var centered := melee or weapon_id in ["weapon_ri_ice_blade", "weapon_ri_sword_split_light"]
		var reach := float(ws["range"])
		var target_reach := WEAPON_KM.melee_reach(self, weapon_id, i, reach) if melee else reach
		var ref_origin := player_pos if centered else w_origin
		var tgt: Dictionary = {}
		var aim_pt: Vector2 = Vector2.ZERO
		if manual_aim and aim_world != Vector2.ZERO:
			tgt = {"pos": aim_world, "aim_pos": aim_world, "uid": -1}
			aim_pt = aim_world
		else:
			tgt = _best_aim_target(ref_origin, target_reach, -1, not centered)
			if tgt.is_empty():
				tgt = _nearest_pillar_target(ref_origin, target_reach)
			if not tgt.is_empty():
				aim_pt = tgt["pos"] if centered else predict_target_pos(w_origin, tgt, _weapon_proj_speed(weapon_id, ws))

		var manual_melee_miss := false
		if manual_aim and melee and weapon_cds[i] <= 0.0:
			# The three overlapping sweeps reach past the central sweep on both sides.
			var spread := WEAPON_KM.WATER_DRAGON_SWEEP_OFFSET if weapon_id == "weapon_ri_three_claw_water_dragon" else 0.0
			manual_melee_miss = not _has_melee_target(player_pos.direction_to(aim_pt), target_reach, spread)
		var desired_ang: float = facing_dir.angle()
		if not tgt.is_empty():
			desired_ang = (aim_pt - ref_origin).angle()
		weapon_aim_angles[i] = lerp_angle(weapon_aim_angles[i], desired_ang, clampf(sdt * 28.0, 0.0, 1.0))
		weapon_angles[i] = weapon_aim_angles[i]

		var ready := weapon_cds[i] <= 0.0
		var ice_windup := visual_fx_enabled and weapon_id == "weapon_ri_ice_blade" and weapon_cds[i] <= ICE_BLADE_READY_TIME
		if (ready or ice_windup) and not tgt.is_empty() and not manual_melee_miss:
			var w_path: String = str(w.get("path", fam_def.get("path", "moon")))
			var ess_cost: float = run.weapon_essence_cost(i, ws)
			if not ready:
				if can_spend_essence(ess_cost + reserve_for_slot):
					ice_blade_ready_slots |= 1 << i
				continue
			if can_spend_essence(ess_cost + reserve_for_slot) and _spend_essence(ess_cost, w_path):
				weapon_cds[i] = float(ws["cooldown"])
				weapon_cd_max[i] = weapon_cds[i]
				var fire_ang: float = (aim_pt - ref_origin).angle()
				weapon_aim_angles[i] = fire_ang
				weapon_angles[i] = fire_ang
				# Tighten spread on manual focus-fire and auto-aim single-target lock.
				ws["spread"] = float(ws.get("spread", 0.15)) * (0.60 if manual_aim else 0.72)
				WEAPON_KM.fire_weapon(self, i, w, ws, {"pos": tgt["pos"], "aim_pos": aim_pt})
			elif bool(run.cult.get("auto_stone", true)) and CULT_V2.get_equivalent_essence(run.cult) < ess_cost \
					and ess_cost + reserve_for_slot <= float(run.cult.get("zuida_zhenyuan", 440.0)) - CULT_V2.get_purified_essence(run.cult):
				try_stone_absorb(false)

	# 6. Killer Moves Cooldowns & Smart Auto-Cast (only cast when enemies are within effective range)
	var km_cd_mult := 1.0
	if not run.dao_talents.is_empty():
		km_cd_mult += float(DAO.DAO_TALENT.aggregate_global_mods(run.dao_talents, run.defs.paths).get("km_cd_rate", 0.0))
	for kid in run.km_cooldowns.keys():
		run.km_cooldowns[kid] = maxf(0.0, float(run.km_cooldowns[kid]) - sdt * km_cd_mult)
	if run.auto_cast_km and not hold_gu_fire and not enemies.is_empty():
		for km in run.killer_moves:
			var kid: String = str(km["id"])
			if float(run.km_cooldowns.get(kid, 0.0)) <= 0.0 and WEAPON_KM.should_auto_cast_km(self, km) and run.can_activate_killer_move(km):
				if bool(WEAPON_KM.cast_killer_move(self, km).get("ok", false)):
					break

	# 7. Update Projectiles, Enemy Shots, Enemies, Pickups, FX
	_tick_projectiles(sdt)
	_tick_enemy_shots(sdt)
	_tick_enemy_shockwaves(sdt)
	_tick_enemies(sdt)
	_tick_pickups(sdt)
	_tick_fx(sdt)

	# 8. Wave completion check
	if time_left <= 0.0 and not player_dead:
		# Settle gold still on the ground before the next phase discards this arena.
		for pickup in pickups:
			if str(pickup["kind"]) == "gold":
				_collect_gold(int(pickup["val"]))
			elif str(pickup["kind"]) == "rough":
				run.rough_stones.append(pickup["stone"])
		pickups.clear()
		wave_over = true
		enemies.clear()
		enemy_shots.clear()
		enemy_shockwaves.clear()
		projectiles.clear()


func weapon_world_pos(slot: int) -> Vector2:
	var n := maxi(1, run.weapons.size())
	var pos := player_pos + _brawling_flank_offset(slot, n)
	if slot < weapon_lunge.size():
		pos += weapon_lunge[slot]
	if slot < weapon_recoil.size() and weapon_recoil[slot] > 0.01:
		var ang := weapon_aim_angles[slot] if slot < weapon_aim_angles.size() else 0.0
		pos -= Vector2.RIGHT.rotated(ang) * weapon_recoil[slot]
	return pos


func trigger_killer_move(slot_idx: int = -1) -> bool:
	if run.killer_moves.is_empty():
		return false
	if slot_idx >= 0 and slot_idx < run.killer_moves.size():
		var km: Dictionary = run.killer_moves[slot_idx]
		if float(run.km_cooldowns.get(str(km["id"]), 0.0)) <= 0.0 and run.can_activate_killer_move(km):
			return bool(WEAPON_KM.cast_killer_move(self, km).get("ok", false))
		return false
	for km in run.killer_moves:
		if float(run.km_cooldowns.get(str(km["id"]), 0.0)) <= 0.0 and run.can_activate_killer_move(km):
			if bool(WEAPON_KM.cast_killer_move(self, km).get("ok", false)):
				return true
	return false


func trigger_control_gu() -> bool:
	return _trigger_equipped_utility("control")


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
		if not CONTROL_GU.cast(self, gu, aim, cost, rank):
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
	return true


func weapon_essence_reserve() -> float:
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


func can_spend_essence(amount: float) -> bool:
	return float(run.cult.get("depleted_timer", 0.0)) <= 0.0 and CULT_V2.get_equivalent_essence(run.cult) + 0.0001 >= amount


func _spend_essence(amount: float, path: String = "") -> bool:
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
	if path != "":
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


func _tick_extreme_combat(dt: float) -> void:
	var cult: Dictionary = run.cult
	if not EXTREME.is_active_extreme(cult):
		return
	var key := EXTREME.get_physique_key(cult)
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
		match key:
			"beiming_bingpo":
				if float(cult.get("zhenyuan", 0.0)) >= float(cult.get("zuida_zhenyuan", 1.0)) * 0.60:
					_pulse_aoe(player_pos, 210.0, 14.0 + z * 6.0 + elem * 0.7, Color("7ce8ff"), "ice", 40.0, 0.45, 2.0, "physique:" + key + ":pulse")
			"yanhuang_leize":
				var tgt := _nearest_enemy(player_pos, 420.0)
				if not tgt.is_empty():
					_pulse_aoe(tgt["pos"], 125.0, 16.0 + z * 5.5 + elem * 0.85, Color("ff8040"), "flame", 0.0, 0.0, 0.0, "physique:" + key + ":pulse")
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


func _tick_spawner(dt: float) -> void:
	var roster: Array = run.arena.get("enemies", [])
	if roster.is_empty():
		return
	var spawn_rate := float(_difficulty["spawn_rate"])
	var max_e := mini(58, roundi((16.0 + run.wave * 3.0) * spawn_rate))
	var pressure := 1.0 + 0.80 * clampf(float(run.wave - 5) / 9.0, 0.0, 1.0)
	var interval := clampf(1.25 - float(run.wave) * 0.045, 0.32, 1.25) / (pressure * spawn_rate)
	spawn_acc = minf(spawn_acc + dt, interval * 2.0)
	if spawn_acc >= interval and enemies.size() < max_e:
		spawn_acc -= interval
		var tmpl: Dictionary = roster[run.rng.randi_range(0, roster.size() - 1)]
		_spawn_enemy(tmpl, false)

	# Bosses arrive mid-wave every five waves.
	if not boss_spawned and elapsed >= wave_duration * 0.48 and BOSS_HP_BY_WAVE.has(run.wave):
		boss_spawned = true
		var b_tmpl := {
			"name": str(run.arena.get("boss", "荒兽首领")),
			"icon": str(run.arena.get("boss_icon", roster[0].get("icon", ""))),
			"kind": "boss",
			"attacks": run.arena.get("boss_attacks", ENEMY_ATTACKS["boss"]),
			"hp": int(BOSS_HP_BY_WAVE[run.wave]),
			"speed": 96.0
		}
		_spawn_enemy(b_tmpl, true)


func _spawn_enemy(tmpl: Dictionary, is_boss: bool) -> void:
	var edge: int = run.rng.randi_range(0, 3)
	var spos := Vector2.ZERO
	match edge:
		0: spos = Vector2(run.rng.randf_range(40.0, arena_rect.size.x - 40.0), 36.0)
		1: spos = Vector2(run.rng.randf_range(40.0, arena_rect.size.x - 40.0), arena_rect.size.y - 36.0)
		2: spos = Vector2(36.0, run.rng.randf_range(40.0, arena_rect.size.y - 40.0))
		_: spos = Vector2(arena_rect.size.x - 36.0, run.rng.randf_range(40.0, arena_rect.size.y - 40.0))
	var kind := str(tmpl.get("kind", "rush"))
	var innate_elite := kind == "elite"
	var elite_chance := (0.04 + float(run.wave) * 0.008) * float(_difficulty["elite_rate"])
	var promoted: bool = not is_boss and not innate_elite and run.rng.randf() < elite_chance
	var is_elite := is_boss or innate_elite or promoted
	var mhp := float(tmpl.get("hp", 22))
	if not is_boss:
		var wave_scale := 1.0 + float(run.wave - 1) * 0.18 + float(maxi(0, run.wave - 10)) * 0.05
		mhp *= wave_scale
		# Named elites have their extra health in their arena template.
		if promoted:
			mhp *= 1.6
	mhp *= float(_difficulty["boss_hp"] if is_boss else _difficulty["enemy_hp"])
	var contact_damage := 2.5 + float(run.wave) * 0.66 + float(maxi(0, run.wave - 10)) * 0.32
	var uid := next_uid
	next_uid += 1
	enemies.append({
		"uid": uid,
		"name": str(tmpl.get("name", "荒兽")),
		"icon": str(tmpl.get("icon", "")),
		"kind": kind,
		"pos": spos,
		"vel": Vector2.ZERO,
		"hp": mhp,
		"max_hp": mhp,
		"speed": float(tmpl.get("speed", 105.0)) * float(_difficulty["move_speed"]),
		"dmg": scale_enemy_damage(contact_damage * (1.60 if is_boss else (1.24 if is_elite else 1.0))),
		"radius": 36.0 if is_boss else (26.0 if is_elite else 20.0),
		"is_boss": is_boss,
		"is_elite": is_elite,
		"spawn_t": 0.45,
		"attack_cd": run.rng.randf_range(1.2, 2.6) / float(_difficulty["attack_rate"]),
		"attacks": tmpl.get("attacks", ENEMY_ATTACKS.get("boss" if is_boss else kind, [])),
		"attack_index": 0,
		"boss_enraged": false,
		"burn_t": 0.0,
		"burn_dps": 0.0,
		"bleed_stacks": [],
		"poison_stacks": 0,
		"poison_t": 0.0,
		"poison_tick": 0.0,
		"poison_dmg": 0.0,
		"law_mark_t": 0.0,
		"slow_t": 0.0,
		"slow_ratio": 0.0,
		"haunted_t": 0.0,
		"star_mark_t": 0.0,
		"dream_mark_t": 0.0,
		"wisdom_mark_t": 0.0,
		"flash_t": 0.0
	})


func scale_enemy_damage(amount: float) -> int:
	return maxi(1, roundi(amount * float(_difficulty["damage"])))


func _tick_enemies(dt: float) -> void:
	if enemies.is_empty():
		return
	_grid.rebuild(enemies)
	var target_pos: Vector2 = stealth_decoy_pos if elapsed < utility_veil_until else player_pos
	# Death effects can remove other enemies while resolving this frame.
	var frame_enemies := enemies.duplicate()
	for i in range(frame_enemies.size() - 1, -1, -1):
		var e: Dictionary = frame_enemies[i]
		if float(e["hp"]) <= 0.0:
			continue
		for timer in ENEMY_DECAY_TIMERS:
			var remaining := float(e.get(timer, 0.0))
			if remaining > 0.0:
				e[timer] = maxf(0.0, remaining - dt)
		var before_periodic := float(e["hp"])

		# Burn DoT
		if float(e.get("burn_t", 0.0)) > 0.0:
			e["burn_t"] = float(e["burn_t"]) - dt
			var burn := float(e.get("burn_dps", 4.0)) * dt
			var lost := minf(float(e["hp"]), burn)
			e["hp"] = float(e["hp"]) - burn
			# Keep continuous damage exact, but group the sensory pulses into quarter seconds.
			e["burn_pending"] = float(e.get("burn_pending", 0.0)) + lost
			e["burn_tick"] = float(e.get("burn_tick", 0.0)) + dt
			if float(e["burn_tick"]) >= 0.25 or float(e["burn_t"]) <= 0.0 or float(e["hp"]) <= 0.0:
				_report_periodic(e, str(e.get("burn_path", "flame")), float(e["burn_pending"]))
				e["burn_pending"] = 0.0
				e["burn_tick"] = 0.0

		# Bleed Stacks (Blood Moon: 0.25s interval × 4 or 5 ticks, max 3 stacks)
		var b_stacks: Array = e.get("bleed_stacks", [])
		if not b_stacks.is_empty():
			var bleed_total := 0.0
			for bi in range(b_stacks.size() - 1, -1, -1):
				var bs: Dictionary = b_stacks[bi]
				bs["tick_acc"] = float(bs["tick_acc"]) + dt
				if float(bs["tick_acc"]) >= 0.25:
					bs["tick_acc"] = float(bs["tick_acc"]) - 0.25
					bs["left_ticks"] = int(bs["left_ticks"]) - 1
					bleed_total += float(bs["dmg"])
					if int(bs["left_ticks"]) <= 0:
						b_stacks.remove_at(bi)
			if bleed_total > 0.0 and float(e["hp"]) > 0.0:
				var lost := minf(float(e["hp"]), bleed_total)
				e["hp"] = float(e["hp"]) - bleed_total
				_report_periodic(e, "blood", lost)
				_spawn_damage_label(e, bleed_total, Color("ff6b8b"), false, true)

		# Poison Stacks (Poison Gu: 0.5s interval, up to 3 stacks, 3-stack bonus + nearby spread)
		if float(e.get("poison_t", 0.0)) > 0.0 and int(e.get("poison_stacks", 0)) > 0:
			e["poison_t"] = float(e["poison_t"]) - dt
			e["poison_tick"] = float(e.get("poison_tick", 0.0)) + dt
			if float(e["poison_tick"]) >= 0.50:
				e["poison_tick"] = float(e["poison_tick"]) - 0.50
				var pst := int(e["poison_stacks"])
				var pdmg := float(e.get("poison_dmg", 4.0)) * float(pst) * (1.45 if pst >= 3 else 1.0)
				var lost := minf(float(e["hp"]), pdmg)
				e["hp"] = float(e["hp"]) - pdmg
				_report_periodic(e, "poison", lost)
				_spawn_damage_label(e, pdmg, Color("78f084"), false, true)
				if pst >= 2:
					var sp_e := _nearest_enemy(e["pos"], 120.0, int(e["uid"]))
					if not sp_e.is_empty() and int(sp_e.get("poison_stacks", 0)) == 0:
						apply_poison(sp_e, maxf(2.0, float(e.get("poison_dmg", 4.0)) * 0.65), true)
			if float(e["poison_t"]) <= 0.0:
				e["poison_stacks"] = 0

		if float(e["hp"]) <= 0.0:
			_kill_enemy(enemies.find(e))
			continue
		if float(e["hp"]) < before_periodic and bool(e.get("control_wake", false)):
			e["control_until"] = 0.0
			e["control_wake"] = false

		if bool(e["is_boss"]) and float(e["hp"]) <= float(e["max_hp"]) * 0.50:
			e["boss_enraged"] = true

		var slow_ratio := float(e.get("slow_ratio", 0.3)) if float(e["slow_t"]) > 0.0 else 0.0
		if elapsed < float(e.get("physique_slow_until", 0.0)):
			slow_ratio = maxf(slow_ratio, float(e["physique_slow_ratio"]))
		if float(e.get("law_mark_t", 0.0)) > 0.0:
			slow_ratio = minf(0.75, slow_ratio + 0.12)
		var slow_factor := clampf(1.0 - slow_ratio, 0.15, 1.0)
		var controlled := elapsed < float(e.get("control_until", 0.0))
		var locked := controlled and bool(e.get("control_lock", false))
		if controlled:
			slow_factor = 0.0 if bool(e.get("control_root", false)) else minf(slow_factor, 1.0 - float(e["control_slow"]))
		var was_charging := float(e.get("charge_t", 0.0)) > 0.0
		var velocity := (e["pos"] as Vector2).direction_to(target_pos) * float(e["speed"]) * slow_factor if locked else _enemy_attack_velocity(e, target_pos, slow_factor, dt)
		var kb_v: Vector2 = e.get("kb_vel", Vector2.ZERO)
		if kb_v.length_squared() > 1.0:
			kb_v = kb_v.move_toward(Vector2.ZERO, 960.0 * dt)
			e["kb_vel"] = kb_v
		var prev_pos: Vector2 = e["pos"]
		e["pos"] = prev_pos + (velocity + kb_v) * dt
		var sep := Vector2.ZERO
		var my_r := float(e["radius"])
		var ep: Vector2 = e["pos"]
		_grid.nearby(Rect2(ep - Vector2(76, 76), Vector2(152, 152)), _nearby)
		var sep_checks := 0
		for o in _nearby:
			if o["uid"] == e["uid"] or float(o["hp"]) <= 0.0:
				continue
			var diff: Vector2 = ep - (o["pos"] as Vector2)
			var min_d: float = my_r + float(o["radius"]) * 0.85
			var d2 := diff.length_squared()
			if d2 > 0.01 and d2 < min_d * min_d:
				var d := sqrt(d2)
				sep += diff * ((min_d - d) / d) * 4.0
				sep_checks += 1
				if sep_checks == 4:
					break
		if sep.length_squared() > 0.1:
			e["pos"] = ep + sep * dt * 22.0
		var margin := maxf(26.0, my_r)
		var clamped_pos := Vector2(clampf((e["pos"] as Vector2).x, margin, arena_rect.size.x - margin), clampf((e["pos"] as Vector2).y, margin, arena_rect.size.y - margin))
		e["pos"] = clamped_pos
		e["vel"] = (clamped_pos - prev_pos) / maxf(0.001, dt)

		if was_charging and float(e["charge_t"]) <= 0.0 and str(e["active_attack"]) == "slam":
			_enemy_shockwave(e, 98.0)
			_mark_enemy_attack_pose(e, e["attack_dir"])
			add_screen_feel(0.0, 5.0)

		if not locked and float(e["spawn_t"]) <= 0.0 and invuln_timer <= 0.0:
			var contact_pos := Geometry2D.get_closest_point_to_segment(player_pos, prev_pos, clamped_pos) if was_charging else clamped_pos
			var reach := my_r + 14.0
			if contact_pos.distance_squared_to(player_pos) <= reach * reach:
				_mark_enemy_attack_pose(e, prev_pos.direction_to(player_pos))
				_hurt_player(int(e["dmg"]), contact_pos)


func _enemy_attack_velocity(e: Dictionary, target_pos: Vector2, slow_factor: float, dt: float) -> Vector2:
	var pos: Vector2 = e["pos"]
	var delta := target_pos - pos
	var dist := delta.length()
	var direction := delta.normalized()
	var boss: bool = e["is_boss"]
	var enraged: bool = e["boss_enraged"]
	var speed := float(e["speed"]) * slow_factor * (1.16 if enraged else 1.0)
	var attacks: Array = e["attacks"]
	if attacks.is_empty() or float(e["spawn_t"]) > 0.0:
		return direction * speed

	var cd := maxf(0.0, float(e["attack_cd"]) - dt)
	e["attack_cd"] = cd
	var charge := float(e.get("charge_t", 0.0))
	if charge > 0.0:
		e["charge_t"] = maxf(0.0, charge - dt)
		var charge_speed := CHARGE_SPEED * float(_difficulty["move_speed"]) * slow_factor * (1.15 if boss else 1.0)
		return (e["attack_dir"] as Vector2) * charge_speed * minf(1.0, charge / maxf(dt, 0.001))

	var prep := float(e.get("attack_windup", 0.0))
	if prep > 0.0:
		e["attack_windup"] = maxf(0.0, prep - dt)
		if prep <= dt:
			if e["active_attack"] == "stomp":
				_enemy_shockwave(e, 106.0 if boss else 74.0)
			else:
				e["charge_t"] = CHARGE_TIME * (1.20 if boss else 1.0)
			_mark_enemy_attack_pose(e, e["attack_dir"])
		return Vector2.ZERO

	var attack: String = attacks[int(e["attack_index"])]
	# A close target can slip past a boss lunge. Stomp in place if already toe to toe.
	if boss and attack in ["lunge", "slam"] and dist < 82.0:
		attack = "stomp"
	match attack:
		"aimed", "fan", "ring":
			var max_range := 380.0 if attack == "ring" else (520.0 if boss else 430.0)
			if cd <= 0.0 and dist >= 116.0 and dist <= max_range:
				_fire_enemy_volley(e, attack, direction)
				_mark_enemy_attack_pose(e, direction)
				var interval := 3.05 if attack == "fan" else 2.6
				_begin_enemy_attack(e, attack, direction, (1.35 if enraged else 1.75) if boss else interval)
			if dist < 230.0:
				var turn := 1.0 if int(e["uid"]) % 2 == 0 else -1.0
				var orbit := lerpf(PI * 0.78, PI * 0.39, clampf((dist - 115.0) / 115.0, 0.0, 1.0))
				direction = direction.rotated(turn * orbit)
		"lunge", "slam":
			var max_range := 220.0 if attack == "slam" else (215.0 if boss else 196.0)
			if cd <= 0.0 and dist >= 82.0 and dist <= max_range:
				_begin_enemy_attack(e, attack, direction, (1.85 if enraged else 2.3) if boss else 2.8,
					0.40 if attack == "slam" else 0.32)
				return Vector2.ZERO
		"stomp":
			if cd <= 0.0 and dist <= (87.0 if boss else 61.0):
				_begin_enemy_attack(e, attack, direction, (1.85 if enraged else 2.3) if boss else 3.3, 0.42)
				return Vector2.ZERO

	return direction * speed


func _mark_enemy_attack_pose(enemy: Dictionary, direction: Vector2) -> void:
	# The artist's strike frame follows the actual action on the simulation clock.
	enemy["attack_pose_at"] = elapsed
	enemy["attack_pose_dir"] = direction


func _begin_enemy_attack(e: Dictionary, attack: String, direction: Vector2, cooldown: float, windup: float = 0.0) -> void:
	var attacks: Array = e["attacks"]
	e["attack_index"] = (int(e["attack_index"]) + 1) % attacks.size()
	e["attack_cd"] = cooldown / float(_difficulty["attack_rate"])
	e["active_attack"] = attack
	e["attack_dir"] = direction
	e["attack_windup"] = windup
	e["attack_windup_max"] = windup


func _fire_enemy_volley(e: Dictionary, attack: String, direction: Vector2) -> void:
	var pos: Vector2 = e["pos"]
	var enraged: bool = e["boss_enraged"]
	var speed := 345.0 if enraged else 320.0
	var count := 1
	var spacing := 0.22
	var start_angle := 0.0
	var lifetime := 2.6
	if attack == "fan":
		count = 5 if enraged else 3
		start_angle = -spacing * float(count - 1) * 0.5
	elif attack == "ring":
		count = 12 if enraged else 8
		spacing = TAU / float(count)
		start_angle = spacing * 0.5
		speed = 255.0 if enraged else 230.0
		lifetime = 1.65
	for i in range(count):
		var heading := direction.rotated(start_angle + float(i) * spacing)
		enemy_shots.append({
			"pos": pos + heading * (float(e["radius"]) + 4.0),
			"_draw_from": pos + heading * (float(e["radius"]) + 4.0),
			"vel": heading * speed,
			"dmg": float(e["dmg"]),
			"left": lifetime,
		})


func _enemy_shockwave(e: Dictionary, reach: float) -> void:
	enemy_shockwaves.append({
		"pos": e["pos"], "radius": 0.0, "reach": reach,
		"dmg": int(e["dmg"]), "spent": false,
	})


func _tick_enemy_shockwaves(dt: float) -> void:
	for i in range(enemy_shockwaves.size() - 1, -1, -1):
		var wave: Dictionary = enemy_shockwaves[i]
		var inner := float(wave["radius"])
		var reach := float(wave["reach"])
		if inner >= reach:
			enemy_shockwaves.remove_at(i)
			continue
		var outer := minf(reach, inner + 360.0 * dt)
		wave["radius"] = outer
		if bool(wave["spent"]):
			continue
		var center: Vector2 = wave["pos"]
		var dist := center.distance_to(player_pos)
		if dist >= inner - 12.0 and dist <= minf(outer + 12.0, reach):
			wave["spent"] = true
			if invuln_timer <= 0.0:
				_hurt_player(int(wave["dmg"]), center)


func _tick_projectiles(dt: float) -> void:
	if projectiles.is_empty():
		return
	_grid.rebuild(enemies)
	var bounds := arena_rect.grow(30.0)
	var pillars: Array = event_state.get("pillars", [])
	var hits: Array = []
	for i in range(projectiles.size() - 1, -1, -1):
		var p: Dictionary = projectiles[i]
		if bool(p["boomerang"]) and float(p["dist_left"]) < float(p["max_dist"]) * 0.45 and not bool(p["returning"]):
			var ling := float(p.get("linger_t", 0.0))
			if ling > 0.0:
				p["linger_t"] = ling - dt
				p["linger_tick"] = float(p.get("linger_tick", 0.0)) + dt
				if float(p["linger_tick"]) >= 0.20:
					p["linger_tick"] = 0.0
					_pulse_aoe(p["pos"], 52.0, float(p["dmg"]) * 0.55, p["color"], p["path"], 35.0, 0.0, 0.0, str(p["hit_tex"]), p.get("wopts", {}))
				continue
			p["returning"] = true
			p["hit_uids"].clear()
		var from: Vector2 = p["pos"]
		var velocity: Vector2 = p["vel"]
		var speed := velocity.length()
		if speed <= 0.0:
			projectiles.remove_at(i)
			continue
		if bool(p["returning"]):
			if from.distance_squared_to(player_pos) <= 18.0 * 18.0:
				projectiles.remove_at(i)
				continue
			var r_spd := speed * float(p.get("return_speed_mult", 1.0))
			velocity = from.direction_to(player_pos) * r_spd
			speed = r_spd
			p["vel"] = velocity
		var travel := minf(speed * dt, float(p["dist_left"]))
		var direction := velocity / speed
		var dest := from + direction * travel
		p["pos"] = dest
		p["dist_left"] = float(p["dist_left"]) - travel

		var hit_uids: Array = p["hit_uids"]
		var sweep := Rect2(from, Vector2.ZERO).expand(dest)
		_grid.nearby(sweep.grow(46.0), _nearby)
		var sweep_min := sweep.position
		var sweep_max := sweep.end
		hits.clear()
		for e in _nearby:
			if float(e["hp"]) <= 0.0:
				continue
			# Grid cells overlap the shot's bounds generously. Reject circles
			# outside the sweep before solving their segment entry.
			var center: Vector2 = e["pos"]
			var radius := float(e["radius"]) + 10.0
			if center.x < sweep_min.x - radius or center.x > sweep_max.x + radius:
				continue
			if center.y < sweep_min.y - radius or center.y > sweep_max.y + radius:
				continue
			if hit_uids.has(e["uid"]):
				continue
			var entry := _segment_entry(from, direction, travel, center, radius)
			if entry < INF:
				hits.append({"entry": entry, "enemy": e})
		for pillar in pillars:
			if not bool(pillar["alive"]):
				continue
			var entry := _segment_entry(from, direction, travel, pillar["pos"], 28.0)
			if entry < INF:
				hits.append({"entry": entry, "pillar": pillar})
		if hits.size() > 1:
			hits.sort_custom(_earlier_hit)

		var consumed := false
		for hit in hits:
			var impact := from + direction * float(hit["entry"])
			if hit.has("pillar"):
				var pillar: Dictionary = hit["pillar"]
				pillar["hp"] = float(pillar["hp"]) - (1.0 if bool(pillar.get("is_mine", false)) else float(p["dmg"]))
				_spawn_float(pillar["pos"] + Vector2(0, -18), "-%d" % (1 if bool(pillar.get("is_mine", false)) else int(p["dmg"])), Color("e9bb70"))
				if float(pillar["hp"]) <= 0.0:
					pillar["alive"] = false
					EVENTS.on_pillar_destroyed(self, pillar)
				consumed = true
				break
			var e: Dictionary = hit["enemy"]
			if float(e["hp"]) <= 0.0:
				continue
			hit_uids.append(e["uid"])
			var contact := {"position": impact, "direction": direction, "texture": p["hit_tex"]}
			var wopts: Dictionary = p.get("wopts", {})
			_damage_enemy(e, float(p["dmg"]), true, true, p["path"], float(p["slow"]), float(p["burn"]),
				impact - direction * 12.0, float(p["kb"]), wopts, contact)
			_trigger_proj_on_hit(p, e, impact)
			if int(p["piercing"]) > 0:
				p["piercing"] = int(p["piercing"]) - 1
			elif int(p["bounce"]) > 0:
				var nxt := _nearest_enemy(impact, 260.0, int(e["uid"]), hit_uids)
				if nxt.is_empty():
					consumed = true
				else:
					p["bounce"] = int(p["bounce"]) - 1
					p["pos"] = impact
					p["dist_left"] = float(p["dist_left"]) + travel - float(hit["entry"])
					var aim := predict_target_pos(impact, nxt, speed)
					p["vel"] = impact.direction_to(aim) * speed
				break
			else:
				consumed = true
				break
		if consumed or not bounds.has_point(p["pos"]) or float(p["dist_left"]) <= 0.0:
			_trigger_proj_on_end(p)
			projectiles.remove_at(i)


static func _earlier_hit(a: Dictionary, b: Dictionary) -> bool:
	return float(a["entry"]) < float(b["entry"])


static func _segment_entry(from: Vector2, direction: Vector2, length: float, center: Vector2, radius: float) -> float:
	var delta := center - from
	var radius_sq := radius * radius
	var along := delta.dot(direction)
	var delta_sq := delta.length_squared()
	if delta_sq <= radius_sq:
		return 0.0
	if along <= 0.0 or along > length + radius:
		return INF
	var chord_sq := radius_sq - (delta_sq - along * along)
	if chord_sq < 0.0:
		return INF
	var entry := along - sqrt(chord_sq)
	return entry if entry <= length else INF


func _tick_enemy_shots(dt: float) -> void:
	for i in range(enemy_shots.size() - 1, -1, -1):
		var s: Dictionary = enemy_shots[i]
		var from: Vector2 = s["pos"]
		var vel: Vector2 = s["vel"]
		var spd := vel.length()
		var dest := from + vel * dt
		s["pos"] = dest
		s["left"] = float(s["left"]) - dt
		if float(s["left"]) <= 0.0 or not arena_rect.has_point(dest):
			enemy_shots.remove_at(i)
			continue
		var dir := vel / maxf(1.0, spd)
		var travel := spd * dt
		# Perfect Dash (身法绝闪): dashing cleanly through an enemy projectile rewards essence + CD refund!
		if dash_timer > 0.0 and _segment_entry(from, dir, travel, player_pos, 34.0) < INF:
			perfect_dash_count += 1
			combo_count += 2
			combo_timer = 3.5
			dash_cd = maxf(0.25, dash_cd - 0.60)
			run.cult["zhenyuan"] = minf(float(run.cult.get("zuida_zhenyuan", 440.0)), float(run.cult.get("zhenyuan", 0.0)) + 15.0)
			_spawn_ring(dest, 54.0, Color("7ce8dc"), 0.30)
			_spawn_float(player_pos + Vector2(0, -32), "绝闪 +15真元!", Color("7ce8dc"), true)
			add_screen_feel(0.014, 3.2)
			enemy_shots.remove_at(i)
			continue
		if _segment_entry(from, dir, travel, player_pos, 18.0) < INF:
			enemy_shots.remove_at(i)
			if invuln_timer <= 0.0:
				var remaining := enemy_shots.size()
				_hurt_player(maxi(1, int(s["dmg"])), player_pos - dir * 18.0, true)
				# A last-chance defensive effect can clear shots during damage resolution.
				if player_dead or enemy_shots.size() != remaining:
					return


func _tick_zone_hazards(dt: float) -> void:
	for i in range(zone_hazards.size() - 1, -1, -1):
		var z: Dictionary = zone_hazards[i]
		z["left"] = float(z["left"]) - dt
		if float(z["left"]) <= 0.0:
			zone_hazards.remove_at(i)
			continue
		z["tick"] = float(z.get("tick", 0.0)) + dt
		var per: float = float(z.get("interval", 0.5))
		if float(z["tick"]) >= per:
			z["tick"] = 0.0
			var zpos: Vector2 = z["pos"]
			var zrad: float = float(z["radius"])
			for e in enemies.duplicate():
				if zpos.distance_to(e["pos"]) <= zrad:
					if str(z["kind"]) == "cloud_slow":
						e["slow_t"] = 1.0
						e["slow_ratio"] = 0.25
					else:
						var path := "refinement" if z["kind"] == "burn" else "formation"
						_damage_enemy(e, float(z["dmg"]), false, false, path, 0.0, 0.0, zpos,
							0.0, z.get("source", {}), {"position": e["pos"], "periodic": true})


func _tick_pickups(dt: float) -> void:
	var pull_r := 135.0 + float(cached_stats.get("harvesting", 0)) * 2.2
	for i in range(pickups.size() - 1, -1, -1):
		var pk: Dictionary = pickups[i]
		var pvel: Vector2 = pk.get("vel", Vector2.ZERO)
		var previous_pos: Vector2 = pk["pos"]
		var d := previous_pos.distance_to(player_pos)
		if d <= pull_r or bool(pk.get("magnet", false)):
			pk["magnet"] = true
			var spd := 380.0 + maxf(0.0, pull_r - d) * 3.8
			pvel = pvel.move_toward((pk["pos"] as Vector2).direction_to(player_pos) * spd, 2200.0 * dt)
		else:
			pvel = pvel.move_toward(Vector2.ZERO, 320.0 * dt)
		pk["vel"] = pvel
		pk["pos"] = (pk["pos"] as Vector2) + pvel * dt
		var closest := Geometry2D.get_closest_point_to_segment(player_pos, previous_pos, pk["pos"])
		if closest.distance_squared_to(player_pos) <= 24.0 * 24.0:
			var kind := str(pk["kind"])
			var val := int(pk["val"])
			if kind == "gold":
				_collect_gold(val)
				_show_gold_pickup(val)
			elif kind == "rough":
				run.rough_stones.append(pk["stone"])
				_spawn_float(player_pos + Vector2(-22, -62), "顽石 +1", Color("d9b3ed"))
			elif kind == "fruit":
				var mhp := float(cached_stats["max_hp"])
				var was_full := hp >= mhp - 0.1
				_heal_player(maxi(2, val))
				if int(run.insight.get("food", 0)) >= 25 and run.rng.randf() < 0.25:
					run.gold += 2
				if int(run.insight.get("food", 0)) >= 100 and was_full and int(trait_state.get("food_hp_gained", 0)) < 2:
					trait_state["food_hp_gained"] = int(trait_state.get("food_hp_gained", 0)) + 1
					run.stats_bonus["stat_max_hp"] = int(run.stats_bonus.get("stat_max_hp", 0)) + 1
			pickups.remove_at(i)


func _show_gold_pickup(value: int) -> void:
	# Merge only the short-lived notification. Every stone still pays out at contact.
	if not visual_fx_enabled:
		return
	for i in range(fx_floats.size() - 1, -1, -1):
		var label: Dictionary = fx_floats[i]
		if not label.has("pickup_sum"):
			continue
		if float(label["max_left"]) - float(label["left"]) > 0.15:
			break
		label["pickup_sum"] += value
		label["text"] = "+%d 元石" % label["pickup_sum"]
		return
	if fx_floats.size() < FLOAT_LIMIT:
		_spawn_float(player_pos + Vector2(-18, -46), "+%d 元石" % value, Color("f6dc8d"))
		fx_floats.back()["pickup_sum"] = value


func _collect_gold(value: int) -> void:
	run.gold += value
	run.gain_xp(float(value) * 2.4)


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
	var before_hp := float(e["hp"])
	var dmg := raw_dmg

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

	var is_crit := false
	if allow_crit:
		var crit_ch := float(weapon_opts.get("crit_chance", float(cached_stats.get("crit_chance", 0)) / 100.0))
		var crit_mult := float(weapon_opts.get("crit_damage", 1.5))
		if run.rng.randf() < clampf(crit_ch, 0.0, 0.95):
			dmg *= maxf(1.25, crit_mult)
			is_crit = true

	if int(run.insight.get("soul", 0)) >= 25 or path == "soul":
		e["haunted_t"] = maxf(float(e.get("haunted_t", 0.0)), 4.0)
	if slow_s > 0.0:
		e["slow_t"] = maxf(float(e.get("slow_t", 0.0)), slow_s)
		e["slow_ratio"] = clampf(float(e.get("slow_ratio", 0.0)) + 0.15, 0.25, 0.55)
	if burn_s > 0.0:
		var custom_bdps := float(weapon_opts.get("burn_dps", 0.0))
		var bdps := custom_bdps if custom_bdps > 0.0 else (6.0 + float(cached_stats.get("elemental_damage", 0)) * 0.4)
		apply_burn(e, burn_s, bdps, path)

	var boss := bool(e.get("is_boss", false))
	var elite := bool(e.get("is_elite", false))
	var resistance := 0.15 if boss else (0.45 if elite else 1.0)
	var origin := kb_from if kb_from != Vector2.ZERO else player_pos
	var push_dir := origin.direction_to(e["pos"])
	var impulse := Vector2.ZERO
	if kb_force > 0.0:
		impulse = push_dir * kb_force * resistance * (1.35 if is_crit else 1.0)
		e["kb_vel"] = (e.get("kb_vel", Vector2.ZERO) as Vector2) + impulse

	e["hp"] = float(e["hp"]) - dmg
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
	_spawn_damage_label(e, dmg, Color("ffe875") if is_crit else Color.WHITE, is_crit)

	if trigger_traits:
		DAO.on_player_hit_enemy(self, e, dmg, is_crit, before_hp, path)
		# Extreme Physique Hit Triggers
		if EXTREME.is_active_extreme(run.cult):
			var ek := EXTREME.get_physique_key(run.cult)
			if ek == "dali_zhenwu":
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

	# Lifesteal (global stat + weapon independent lifesteal!)
	var ls_prob := float(int(cached_stats.get("lifesteal", 0))) * 0.015 + float(weapon_opts.get("lifesteal", 0.0))
	if ls_prob > 0.0 and run.rng.randf() < clampf(ls_prob, 0.0, 0.65):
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


func _kill_enemy(idx: int) -> void:
	if idx < 0 or idx >= enemies.size():
		return
	var e: Dictionary = enemies[idx]
	enemies.remove_at(idx)
	run.wave_kills += 1
	run.kills_total += 1
	combo_count += 1
	combo_timer = 3.5
	if bool(e.get("is_boss", false)):
		add_screen_feel(0.042, 12.0)
	elif bool(e.get("is_elite", false)):
		add_screen_feel(0.025, 7.0)
	else:
		add_screen_feel(0.0, 2.0)
	var coin_reward: int = (6 + int(run.wave) / 2) if bool(e.get("is_boss", false)) else (2 if bool(e.get("is_elite", false)) else 1)
	_spawn_pickup(e["pos"], "gold", coin_reward)
	if run.rng.randf() < 0.14 or bool(e.get("is_elite", false)):
		_spawn_pickup(e["pos"] + Vector2(8, 6), "fruit", 3)

	# Soul Capture (double in hu_immortal!) & Guts Gu synergy on Haunted kills
	if float(e.get("haunted_t", 0.0)) > 0.0 or int(run.insight.get("soul", 0)) >= 25 or run.arena_id == "hu_immortal":
		SOUL.record_wave_capture(run.soul, run.arena_id == "hu_immortal")
	if float(e.get("haunted_t", 0.0)) > 0.0 and int(run.items.get("item_ri_guts_gu", 0)) > 0:
		item_runtime["guts_stacks"] = mini(20, int(item_runtime.get("guts_stacks", 0)) + 1)
		if float(item_runtime.get("guts_burst_cd", 0.0)) <= 0.0:
			item_runtime["guts_burst_cd"] = 0.40
			_pulse_aoe(e["pos"], 95.0, 12.0 + float(cached_stats.get("elemental_damage", 0)) * 0.6, Color("c792ea"), "soul", 40.0, 0.0, 0.0, "res://art/mod/vfx/vfx_soul_howl_wave.png")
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

	var armor := float(cached_stats.get("armor", 0))
	var red := 1.0 - armor / (armor + 18.0) if armor >= 0.0 else 1.0 + absf(armor) * 0.04
	var actual_f := float(raw_dmg) * red

	var rear_hit := (from_pos - player_pos).dot(facing_dir) < 0.0
	if elapsed >= utility_guard_until or (utility_guard_rear_only and not rear_hit):
		_trigger_equipped_utility("defense", rear_hit)
	if elapsed < utility_guard_until and (not utility_guard_rear_only or rear_hit):
		actual_f *= 1.0 - utility_guard_ratio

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
	player_pos += kdir * 16.0
	DAO.on_hurt(self, float(actual), before_hp)
	if hp > 0.0 and physique == "beiming_bingpo" and elapsed >= float(extreme_state.get("frost_guard_at", 0.0)):
		extreme_state["frost_guard_at"] = elapsed + 8.0
		_physique_slow(player_pos, 125.0, 0.35, 1.6)
		_pulse_aoe(player_pos, 125.0, 0.0, Color("7ce8ff"), "ice", 0.0, 0.0, 0.0, "physique:" + physique + ":pulse")
		_physique_notice(player_pos, physique, "寒衣反震", Color("7ce8ff"))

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
	if not bool(prop["alive"]) or amount <= 0.0:
		return
	prop["hp"] = float(prop["hp"]) - (1.0 if bool(prop.get("is_mine", false)) else amount)
	if float(prop["hp"]) <= 0.0:
		prop["alive"] = false
		EVENTS.on_pillar_destroyed(self, prop)


func _spawn_slash_arc(center: Vector2, dir: Vector2, radius: float, dmg: float, col: Color, path: String, vfx_tex: String = "", weapon_opts: Dictionary = {}) -> void:
	var stex := vfx_tex if vfx_tex != "" else GU_VFX.resolve_path_ring(path)
	fx_slashes.append({"pos": center, "dir": dir, "radius": radius, "color": col, "path": path, "tex": stex,
		"gu_id": weapon_opts.get("gu_id", ""), "left": 0.28, "max_left": 0.28})
	var sl_s := float(weapon_opts.get("slow_s", 0.0))
	var kb_px := clampf(160.0 + float(weapon_opts.get("knockback", 3.0)) * 18.0, 120.0, 320.0)
	for e in enemies.duplicate():
		if _in_melee_arc(center, dir, radius, e["pos"]):
			_damage_enemy(e, dmg, true, true, path, sl_s, 0.0, center, kb_px, weapon_opts)
	for pil in event_state.get("pillars", []):
		if bool(pil["alive"]) and _in_melee_arc(center, dir, radius, pil["pos"]):
			damage_arena_prop(pil, dmg)


func _spawn_slash_ray(a: Vector2, b: Vector2, col: Color, dmg: float, path: String,
		trigger_traits: bool = true, source: Dictionary = {}) -> void:
	fx_rays.append({"a": a, "b": b, "color": col, "path": path, "tex": GU_VFX.resolve_path_beam(path), "left": 0.28, "max_left": 0.28})
	for e in enemies.duplicate():
		var closest := Geometry2D.get_closest_point_to_segment(e["pos"], a, b)
		if closest.distance_to(e["pos"]) <= float(e["radius"]) + 16.0:
			var contact := {"position": closest, "direction": a.direction_to(b)}
			_damage_enemy(e, dmg, trigger_traits, trigger_traits, path, 0.0, 0.0, a, 0.0, source, contact)


func _fire_single_proj(origin: Vector2, dir: Vector2, spd: float, dmg: float, max_dist: float, piercing: int, col: Color, path: String, slow_s: float = 0.0, bounce: int = 0, burn_s: float = 0.0, vfx_tex: String = "", boomerang: bool = false, kb: float = 115.0, draw_size: float = 0.0, hit_tex: String = "", extra: Dictionary = {}) -> void:
	var ptex := vfx_tex if vfx_tex != "" else GU_VFX.resolve_path_proj(path)
	var htex := hit_tex if hit_tex != "" else GU_VFX.resolve_path_hit(path)
	var dsz := draw_size if draw_size > 0.0 else 72.0
	projectiles.append({
		"pos": origin,
		"_draw_from": origin,
		"vel": dir.normalized() * spd,
		"dmg": dmg,
		"dist_left": max_dist * (1.8 if boomerang else 1.0),
		"max_dist": max_dist * (1.8 if boomerang else 1.0),
		"piercing": piercing,
		"bounce": bounce,
		"color": col,
		"path": path,
		"slow": slow_s,
		"burn": burn_s,
		"tex": ptex,
		"hit_tex": htex,
		"size": dsz,
		"boomerang": boomerang,
		"returning": false,
		"linger_t": float(extra.get("linger_t", 0.0)),
		"linger_tick": 0.0,
		"return_speed_mult": float(extra.get("return_speed_mult", 1.0)),
		"on_hit": str(extra.get("on_hit", "")),
		"on_end": str(extra.get("on_end", "")),
		"aoe_radius": float(extra.get("aoe_radius", 100.0)),
		"wopts": extra,
		"kb": kb,
		"hit_uids": []
	})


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
	var pdmg := maxf(2.0, base_dmg * 0.30 + float(cached_stats.get("elemental_damage", 0)) * 0.22)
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
	var hook := str(p.get("on_hit", ""))
	if hook == "":
		return
	var pdmg := float(p["dmg"])
	match hook:
		"blood_moon":
			apply_bleed(e, pdmg)
		"poison":
			apply_poison(e, pdmg, false)
		"thunder_burst":
			_pulse_aoe(impact, float(p.get("aoe_radius", 104.0)), pdmg * 0.72, Color("ffe169"), "lightning", 110.0, 0.0, 0.0, "res://art/mod/vfx/vfx_thunder_burst_nova.png",
				{"rank": p["wopts"].get("rank", 1)})
		"rule_edict":
			apply_law_mark(e, 3.0)
			if int(run.items.get("item_ri_rule_two_gu", 0)) > 0:
				var r2_cnt := (int(item_runtime.get("rule_two_hits", 0)) + 1) % 2
				item_runtime["rule_two_hits"] = r2_cnt
				if r2_cnt == 0:
					var other := _nearest_enemy(impact, 180.0, int(e["uid"]))
					if not other.is_empty():
						apply_law_mark(other, 3.0)
						_spawn_slash_ray(impact, other["pos"], Color("f2cf78"), pdmg * 0.65, "rule", true,
							{"rank": p["wopts"].get("rank", 1)})
		"soul_howl":
			e["haunted_t"] = maxf(float(e.get("haunted_t", 0.0)), 3.0)
		"water_surge":
			var sp_hits := 0
			for oe in enemies.duplicate():
				if int(oe["uid"]) != int(e["uid"]) and impact.distance_to(oe["pos"]) <= 130.0 and sp_hits < 3:
					_damage_enemy(oe, pdmg * 0.50, false, false, "water", 1.2, 0.0, impact, 0.0,
						{"rank": p["wopts"].get("rank", 1)})
					sp_hits += 1
		"wisdom_thought":
			e["wisdom_mark_t"] = maxf(float(e.get("wisdom_mark_t", 0.0)), 3.5)
			var w_nodes := int(weapon_runtime.get("wisdom_nodes", 0)) + 1
			weapon_runtime["wisdom_nodes"] = w_nodes
			if w_nodes >= 3:
				weapon_runtime["wisdom_nodes"] = 0
				_pulse_aoe(impact, 130.0, pdmg * 1.45, Color("9a82f5"), "wisdom", 70.0, 0.0, 0.0, "sheet:wisdom",
					{"rank": p["wopts"].get("rank", 1)})


func _trigger_proj_on_end(p: Dictionary) -> void:
	if str(p.get("on_end", "")) == "earth_dragon":
		_pulse_aoe(p["pos"], float(p.get("aoe_radius", 115.0)), float(p["dmg"]) * 0.50, Color("d9a35f"), "earth", 130.0, 0.25, 1.5, "res://art/mod/vfx/vfx_earth_mud_pool.png",
			{"rank": p["wopts"].get("rank", 1)})


func _spawn_zone_hazard(pos: Vector2, rad: float, dur: float, col: Color, kind: String, dmg: float,
		interval: float, lightning_flag: bool, source: Dictionary = {}) -> void:
	zone_hazards.append({"pos": pos, "radius": rad, "left": dur, "max_dur": dur, "color": col,
		"kind": kind, "dmg": dmg, "interval": interval, "lightning": lightning_flag, "tick": 0.0, "source": source})


func _clear_enemy_bullets(center: Vector2, radius: float) -> int:
	var removed := 0
	for i in range(enemy_shots.size() - 1, -1, -1):
		if center.distance_to(enemy_shots[i]["pos"]) <= radius:
			enemy_shots.remove_at(i)
			removed += 1
	return removed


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
		pred.x = clampf(pred.x, 24.0, arena_rect.size.x - 24.0)
		pred.y = clampf(pred.y, 24.0, arena_rect.size.y - 24.0)
	return pred


func _has_melee_target(dir: Vector2, radius: float, spread := 0.0) -> bool:
	var aim := dir if dir != Vector2.ZERO else facing_dir
	var min_dot := cos(acos(0.25) + spread) if spread > 0.0 else 0.25
	for e in enemies:
		if float(e["hp"]) > 0.0 and _in_melee_arc(player_pos, aim, radius, e["pos"], min_dot):
			return true
	for pillar in event_state.get("pillars", []):
		if bool(pillar["alive"]) and _in_melee_arc(player_pos, aim, radius, pillar["pos"], min_dot):
			return true
	return false


static func _in_melee_arc(center: Vector2, dir: Vector2, radius: float, target: Vector2, min_dot := 0.25) -> bool:
	var delta := target - center
	var distance_sq := delta.length_squared()
	return distance_sq <= radius * radius and (distance_sq < 26.0 * 26.0 or dir.dot(delta) >= min_dot * sqrt(distance_sq))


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
