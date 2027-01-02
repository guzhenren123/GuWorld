extends RefCounted

const WILD_GU = preload("res://rules/brotato/wild_gu.gd")
const FLAW = preload("res://rules/brotato/flaw_system.gd")

const MAX_ENEMIES := 96
const SPAWN_RING_MIN := 480.0
const SPAWN_RING_MAX := 760.0
const SPAWN_SAFE_DIST := 380.0
const BOSS_HP_BY_WAVE := {5: 640, 10: 1240, 15: 2450, 20: 5600}
const CHARGE_TIME := 0.30
const CHARGE_SPEED := 410.0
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


static func max_enemies_for(wave: int, spawn_rate: float) -> int:
	return mini(MAX_ENEMIES, roundi((26.0 + float(wave) * 4.5) * spawn_rate))


static func spawn_interval_for(wave: int, spawn_rate: float) -> float:
	var pressure := 1.0 + 0.85 * clampf(float(wave - 4) / 9.0, 0.0, 1.0)
	return clampf(0.92 - float(wave) * 0.036, 0.20, 0.92) / (pressure * spawn_rate)


static func tick_spawner(sim, dt: float) -> void:
	var run = sim.run
	var roster: Array = run.arena.get("enemies", [])
	if roster.is_empty():
		return
	var diff: Dictionary = sim._difficulty
	var spawn_rate := float(diff["spawn_rate"])
	var max_e := max_enemies_for(int(run.wave), spawn_rate)
	var interval := spawn_interval_for(int(run.wave), spawn_rate)
	var acc: float = minf(float(sim.spawn_acc) + dt, interval * 3.0)
	var enemies: Array = sim.enemies
	while acc >= interval and enemies.size() < max_e:
		acc -= interval
		var tmpl: Dictionary = roster[run.rng.randi_range(0, roster.size() - 1)]
		spawn_enemy(sim, tmpl, false)
		WILD_GU.bind_host(sim, enemies.back())
	sim.spawn_acc = acc

	if not bool(sim.boss_spawned) and float(sim.elapsed) >= float(sim.wave_duration) * 0.48 and BOSS_HP_BY_WAVE.has(int(run.wave)):
		sim.boss_spawned = true
		var b_tmpl := {
			"name": str(run.arena.get("boss", "荒兽首领")),
			"icon": str(run.arena.get("boss_icon", roster[0].get("icon", ""))),
			"kind": "boss",
			"attacks": run.arena.get("boss_attacks", ENEMY_ATTACKS["boss"]),
			"hp": int(BOSS_HP_BY_WAVE[int(run.wave)]),
			"speed": 96.0
		}
		spawn_enemy(sim, b_tmpl, true)
		WILD_GU.bind_host(sim, enemies.back())


static func pick_spawn_pos(sim) -> Vector2:
	const M := 36.0
	var arena_rect: Rect2 = sim.arena_rect
	var player_pos: Vector2 = sim.player_pos
	var run = sim.run
	var min_x := M
	var max_x: float = arena_rect.size.x - M
	var min_y := M
	var max_y: float = arena_rect.size.y - M
	for _attempt in range(8):
		var angle: float = run.rng.randf_range(0.0, TAU)
		var dist: float = run.rng.randf_range(SPAWN_RING_MIN, SPAWN_RING_MAX)
		var cand := player_pos + Vector2.from_angle(angle) * dist
		cand.x = clampf(cand.x, min_x, max_x)
		cand.y = clampf(cand.y, min_y, max_y)
		if cand.distance_to(player_pos) >= SPAWN_SAFE_DIST:
			return cand
	for _attempt in range(8):
		var edge: int = run.rng.randi_range(0, 3)
		var spos := Vector2.ZERO
		match edge:
			0: spos = Vector2(run.rng.randf_range(40.0, arena_rect.size.x - 40.0), M)
			1: spos = Vector2(run.rng.randf_range(40.0, arena_rect.size.x - 40.0), max_y)
			2: spos = Vector2(M, run.rng.randf_range(40.0, arena_rect.size.y - 40.0))
			_: spos = Vector2(max_x, run.rng.randf_range(40.0, arena_rect.size.y - 40.0))
		if spos.distance_to(player_pos) >= SPAWN_SAFE_DIST:
			return spos
	var corners := [
		Vector2(min_x, min_y),
		Vector2(max_x, min_y),
		Vector2(min_x, max_y),
		Vector2(max_x, max_y),
	]
	var best: Vector2 = corners[0]
	var best_d := best.distance_squared_to(player_pos)
	for c in corners:
		var d: float = (c as Vector2).distance_squared_to(player_pos)
		if d > best_d:
			best = c
			best_d = d
	return best


static func spawn_enemy(sim, tmpl: Dictionary, is_boss: bool) -> void:
	var run = sim.run
	var diff: Dictionary = sim._difficulty
	var spos := pick_spawn_pos(sim)
	var kind := str(tmpl.get("kind", "rush"))
	var innate_elite := kind == "elite"
	var elite_chance := (0.04 + float(run.wave) * 0.008) * float(diff["elite_rate"])
	var promoted: bool = not is_boss and not innate_elite and run.rng.randf() < elite_chance
	var is_elite := is_boss or innate_elite or promoted
	var mhp := float(tmpl.get("hp", 22))
	if not is_boss:
		var w := int(run.wave)
		var wave_scale := 1.0
		if w <= 5:
			wave_scale = 1.0 + float(w - 1) * 0.14
		elif w <= 10:
			wave_scale = 1.56 + float(w - 5) * 0.18
		elif w <= 15:
			wave_scale = 2.46 + float(w - 10) * 0.24
		else:
			wave_scale = 3.66 + float(w - 15) * 0.30
		mhp *= wave_scale
		if promoted:
			mhp *= 1.6
	mhp *= float(diff["boss_hp"] if is_boss else diff["enemy_hp"])
	var contact_damage := 2.2 + float(run.wave) * 0.62 + float(maxi(0, int(run.wave) - 10)) * 0.34
	var uid: int = int(sim.next_uid)
	sim.next_uid = uid + 1
	(sim.enemies as Array).append({
		"uid": uid,
		"name": str(tmpl.get("name", "荒兽")),
		"icon": str(tmpl.get("icon", "")),
		"kind": kind,
		"pos": spos,
		"vel": Vector2.ZERO,
		"hp": mhp,
		"max_hp": mhp,
		"speed": float(tmpl.get("speed", 105.0)) * float(diff["move_speed"]),
		"dmg": scale_enemy_damage(sim, contact_damage * (1.60 if is_boss else (1.24 if is_elite else 1.0))),
		"radius": 36.0 if is_boss else (26.0 if is_elite else 20.0),
		"is_boss": is_boss,
		"is_elite": is_elite,
		"spawn_t": 0.45,
		"attack_cd": run.rng.randf_range(1.2, 2.6) / float(diff["attack_rate"]),
		"attacks": tmpl.get("attacks", ENEMY_ATTACKS.get("boss" if is_boss else kind, [])),
		"attack_index": 0,
		"boss_enraged": false,
		"phase": 1,
		"phase_transition_t": 0.0,
		"phase2_cd": 0.0,
		"boss_arena_id": str(run.arena_id) if is_boss else "",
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


static func scale_enemy_damage(sim, amount: float) -> int:
	return maxi(1, roundi(amount * float((sim._difficulty as Dictionary)["damage"])))


static func tick_enemies(sim, dt: float) -> void:
	var enemies: Array = sim.enemies
	if enemies.is_empty():
		return
	var grid = sim._grid
	var nearby: Array = sim._nearby
	var arena_rect: Rect2 = sim.arena_rect
	var player_pos: Vector2 = sim.player_pos
	var elapsed: float = float(sim.elapsed)
	grid.rebuild(enemies)
	var target_pos: Vector2 = sim.stealth_decoy_pos if elapsed < float(sim.utility_veil_until) else player_pos
	var field = sim.get("growth_frame")
	var frame_enemies: Array = sim._frame_enemies_buf
	frame_enemies.clear()
	frame_enemies.append_array(enemies)
	for i in range(frame_enemies.size() - 1, -1, -1):
		var e: Dictionary = frame_enemies[i]
		if float(e["hp"]) <= 0.0:
			continue
		for timer in ENEMY_DECAY_TIMERS:
			var remaining := float(e.get(timer, 0.0))
			if remaining > 0.0:
				e[timer] = maxf(0.0, remaining - dt)
		if bool(e.get("is_dummy", false)):
			e["vel"] = Vector2.ZERO
			e["kb_vel"] = Vector2.ZERO
			e["hp"] = float(e["max_hp"])
			continue
		var before_periodic := float(e["hp"])

		# Burn DoT
		if float(e.get("burn_t", 0.0)) > 0.0:
			e["burn_t"] = float(e["burn_t"]) - dt
			var burn := float(e.get("burn_dps", 4.0)) * dt
			var lost := minf(float(e["hp"]), burn)
			e["hp"] = float(e["hp"]) - burn
			e["burn_pending"] = float(e.get("burn_pending", 0.0)) + lost
			e["burn_tick"] = float(e.get("burn_tick", 0.0)) + dt
			if float(e["burn_tick"]) >= 0.25 or float(e["burn_t"]) <= 0.0 or float(e["hp"]) <= 0.0:
				sim._report_periodic(e, str(e.get("burn_path", "flame")), float(e["burn_pending"]))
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
				sim._report_periodic(e, "blood", lost)
				sim._spawn_damage_label(e, bleed_total, Color("ff6b8b"), false, true)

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
				sim._report_periodic(e, "poison", lost)
				sim._spawn_damage_label(e, pdmg, Color("78f084"), false, true)
				if pst >= 2:
					var sp_e: Dictionary = sim._nearest_enemy(e["pos"], 120.0, int(e["uid"]))
					if not sp_e.is_empty() and int(sp_e.get("poison_stacks", 0)) == 0:
						sim.apply_poison(sp_e, maxf(2.0, float(e.get("poison_dmg", 4.0)) * 0.65), true)
			if float(e["poison_t"]) <= 0.0:
				e["poison_stacks"] = 0

		if e.has("gu_guard"):
			WILD_GU.release_if_hurt(sim, e)
		if float(e["hp"]) <= 0.0:
			sim._kill_enemy(enemies.find(e))
			continue
		if float(e["hp"]) < before_periodic and bool(e.get("control_wake", false)):
			e["control_until"] = 0.0
			e["control_wake"] = false

		if bool(e["is_boss"]):
			if float(e.get("phase_transition_t", 0.0)) > 0.0:
				e["phase_transition_t"] = maxf(0.0, float(e["phase_transition_t"]) - dt)
			if int(e.get("phase", 1)) == 1 and float(e["hp"]) <= float(e["max_hp"]) * 0.50:
				e["phase"] = 2
				e["boss_enraged"] = true
				e["phase_transition_t"] = 0.35
				e["phase2_cd"] = 1.6
				FLAW.clear_flaw(e)
				if str(e.get("boss_arena_id", "")) == "":
					e["boss_arena_id"] = str(sim.run.arena_id)
				sim.add_screen_feel(0.04, 10.0)
				sim._spawn_ring(e["pos"], 120.0, Color("ff6e54"), 0.55)
				sim._spawn_float((e["pos"] as Vector2) + Vector2(0, -58), "%s · 二阶段!" % str(e.get("name", "首领")), Color("ff785c"), true)
			elif int(e.get("phase", 1)) >= 2:
				var p2_cd := maxf(0.0, float(e.get("phase2_cd", 0.0)) - dt)
				if p2_cd <= 0.0 and float(e.get("phase_transition_t", 0.0)) <= 0.0:
					trigger_boss_phase2_signature(sim, e, target_pos)
					e["phase2_cd"] = 4.2 / float((sim._difficulty as Dictionary)["attack_rate"])
				else:
					e["phase2_cd"] = p2_cd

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
		var goal := target_pos
		if field != null and not was_charging and float(e.get("attack_windup", 0.0)) <= 0.0:
			goal = field.waypoint(e.pos, target_pos, e.radius)
		# A corner on the route is a steering point, never an attack target.
		var steer := locked or not goal.is_equal_approx(target_pos)
		var velocity := (e["pos"] as Vector2).direction_to(goal) * float(e["speed"]) * slow_factor if steer else enemy_attack_velocity(sim, e, target_pos, slow_factor, dt)
		var kb_v: Vector2 = e.get("kb_vel", Vector2.ZERO)
		if kb_v.length_squared() > 1.0:
			kb_v = kb_v.move_toward(Vector2.ZERO, 960.0 * dt)
			e["kb_vel"] = kb_v
		var prev_pos: Vector2 = e["pos"]
		e["pos"] = prev_pos + (velocity + kb_v) * dt
		var sep := Vector2.ZERO
		var my_r := float(e["radius"])
		var ep: Vector2 = e["pos"]
		grid.nearby(Rect2(ep - Vector2(76, 76), Vector2(152, 152)), nearby)
		var sep_checks := 0
		for o in nearby:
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
		if field != null:
			clamped_pos = field.sweep(prev_pos, e.pos, my_r)
		e["pos"] = clamped_pos
		e["vel"] = (clamped_pos - prev_pos) / maxf(0.001, dt)

		if was_charging and float(e["charge_t"]) <= 0.0 and str(e["active_attack"]) == "slam":
			enemy_shockwave(sim, e, 98.0)
			mark_enemy_attack_pose(sim, e, e["attack_dir"])
			sim.add_screen_feel(0.0, 5.0)

		if not locked and float(e["spawn_t"]) <= 0.0 and float(sim.invuln_timer) <= 0.0:
			var contact_pos := Geometry2D.get_closest_point_to_segment(player_pos, prev_pos, clamped_pos) if was_charging else clamped_pos
			var reach := my_r + 14.0
			if contact_pos.distance_squared_to(player_pos) <= reach * reach:
				if field != null and not field.segment(contact_pos, player_pos).wall.is_empty():
					continue
				mark_enemy_attack_pose(sim, e, prev_pos.direction_to(player_pos))
				sim._hurt_player(int(e["dmg"]), contact_pos)


static func enemy_attack_velocity(sim, e: Dictionary, target_pos: Vector2, slow_factor: float, dt: float) -> Vector2:
	var pos: Vector2 = e["pos"]
	var delta := target_pos - pos
	var dist := delta.length()
	var direction := delta.normalized()
	var boss: bool = bool(e["is_boss"])
	var enraged: bool = bool(e["boss_enraged"])
	var speed := float(e["speed"]) * slow_factor * (1.16 if enraged else 1.0)
	if bool(e.get("gu_wing", false)):
		speed *= 1.15
	var attacks: Array = e["attacks"]
	if attacks.is_empty() or float(e["spawn_t"]) > 0.0:
		return direction * speed

	var cd := maxf(0.0, float(e["attack_cd"]) - dt)
	e["attack_cd"] = cd
	var charge := float(e.get("charge_t", 0.0))
	if charge > 0.0:
		e["charge_t"] = maxf(0.0, charge - dt)
		var charge_speed := CHARGE_SPEED * float((sim._difficulty as Dictionary)["move_speed"]) * slow_factor * (1.15 if boss else 1.0)
		return (e["attack_dir"] as Vector2) * charge_speed * minf(1.0, charge / maxf(dt, 0.001))

	var prep := float(e.get("attack_windup", 0.0))
	if prep > 0.0:
		e["attack_windup"] = maxf(0.0, prep - dt)
		if prep <= dt:
			FLAW.on_enemy_windup_end(e)
			if e["active_attack"] == "stomp":
				enemy_shockwave(sim, e, 106.0 if boss else 74.0)
			else:
				e["charge_t"] = CHARGE_TIME * (1.20 if boss else 1.0)
			mark_enemy_attack_pose(sim, e, e["attack_dir"])
		return Vector2.ZERO

	var attack: String = str(attacks[int(e["attack_index"])])
	if boss and attack in ["lunge", "slam"] and dist < 82.0:
		attack = "stomp"
	match attack:
		"aimed", "fan", "ring":
			var max_range := 380.0 if attack == "ring" else (520.0 if boss else 430.0)
			if cd <= 0.0 and dist >= 116.0 and dist <= max_range:
				fire_enemy_volley(sim, e, attack, direction)
				mark_enemy_attack_pose(sim, e, direction)
				var interval := 3.05 if attack == "fan" else 2.6
				begin_enemy_attack(sim, e, attack, direction, (1.35 if enraged else 1.75) if boss else interval)
			if dist < 230.0:
				var turn := 1.0 if int(e["uid"]) % 2 == 0 else -1.0
				var orbit := lerpf(PI * 0.78, PI * 0.39, clampf((dist - 115.0) / 115.0, 0.0, 1.0))
				direction = direction.rotated(turn * orbit)
		"lunge", "slam":
			var max_range := 220.0 if attack == "slam" else (215.0 if boss else 196.0)
			if cd <= 0.0 and dist >= 82.0 and dist <= max_range:
				begin_enemy_attack(sim, e, attack, direction, (1.85 if enraged else 2.3) if boss else 2.8,
					0.40 if attack == "slam" else 0.32)
				return Vector2.ZERO
		"stomp":
			if cd <= 0.0 and dist <= (87.0 if boss else 61.0):
				begin_enemy_attack(sim, e, attack, direction, (1.85 if enraged else 2.3) if boss else 3.3, 0.42)
				return Vector2.ZERO

	return direction * speed


static func mark_enemy_attack_pose(sim, enemy: Dictionary, direction: Vector2) -> void:
	enemy["attack_pose_at"] = float(sim.elapsed)
	enemy["attack_pose_dir"] = direction


static func begin_enemy_attack(sim, e: Dictionary, attack: String, direction: Vector2, cooldown: float, windup: float = 0.0) -> void:
	var attacks: Array = e["attacks"]
	e["attack_index"] = (int(e["attack_index"]) + 1) % attacks.size()
	e["attack_cd"] = cooldown / float((sim._difficulty as Dictionary)["attack_rate"])
	e["active_attack"] = attack
	e["attack_dir"] = direction
	e["attack_windup"] = windup
	e["attack_windup_max"] = windup
	if windup > 0.0:
		FLAW.on_enemy_windup_start(e, float(sim.elapsed))


static func fire_enemy_volley(sim, e: Dictionary, attack: String, direction: Vector2) -> void:
	var pos: Vector2 = e["pos"]
	var enraged: bool = bool(e["boss_enraged"])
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
	var shots: Array = sim.enemy_shots
	for i in range(count):
		var heading := direction.rotated(start_angle + float(i) * spacing)
		var muzzle: Vector2 = pos + heading * (float(e["radius"]) + 4.0)
		if sim.get("growth_frame") != null and not sim.growth_frame.segment(pos, muzzle).wall.is_empty():
			continue
		shots.append({
			"pos": muzzle,
			"_draw_from": muzzle,
			"vel": heading * speed,
			"dmg": float(e["dmg"]),
			"left": lifetime,
		})


static func enemy_shockwave(sim, e: Dictionary, reach: float) -> void:
	(sim.enemy_shockwaves as Array).append({
		"pos": e["pos"], "radius": 0.0, "reach": reach,
		"dmg": int(e["dmg"]), "spent": false,
	})


static func trigger_boss_phase2_signature(sim, e: Dictionary, target_pos: Vector2) -> void:
	var arena_id := str(e.get("boss_arena_id", str(sim.run.arena_id)))
	var pos: Vector2 = e["pos"]
	var dir := pos.direction_to(target_pos)
	if dir.is_zero_approx():
		dir = Vector2.RIGHT
	var dmg := maxi(2, int(e["dmg"]))
	var rect: Rect2 = sim.arena_rect
	match arena_id:
		"qingmao":
			# 雷冠头狼：天雷点名（双落雷区 + 扇形雷弹）
			for off in [Vector2.ZERO, dir.orthogonal() * 92.0]:
				var zpos: Vector2 = Vector2(clampf(target_pos.x + off.x, 48.0, rect.size.x - 48.0), clampf(target_pos.y + off.y, 48.0, rect.size.y - 48.0))
				sim._spawn_zone_hazard(zpos, 74.0, 1.8, Color("ffe169"), "lightning", float(dmg), 0.65, true, {"enemy_hazard": true})
			fire_enemy_volley(sim, e, "fan", dir)
			sim._spawn_ring(pos, 96.0, Color("ffe169"), 0.40)
		"stone_forest":
			# 玉眼石猴王：崩石连震（双环震荡 + 环形碎石弹）
			enemy_shockwave(sim, e, 145.0)
			enemy_shockwave(sim, e, 210.0)
			fire_enemy_volley(sim, e, "ring", dir)
			sim._spawn_ring(pos, 145.0, Color("d9b88a"), 0.45)
		"huanglong":
			# 熔岩鳄王：熔流焦土（2 处灼烧熔岩区 + 直线炎流弹）
			for side in [-1.0, 1.0]:
				var mpos: Vector2 = target_pos + dir.orthogonal() * (80.0 * side)
				mpos = Vector2(clampf(mpos.x, 48.0, rect.size.x - 48.0), clampf(mpos.y, 48.0, rect.size.y - 48.0))
				sim._spawn_zone_hazard(mpos, 82.0, 3.2, Color("ff7040"), "burn", float(dmg), 0.60, false, {"enemy_hazard": true})
			for k in range(-1, 2):
				var heading := dir.rotated(float(k) * 0.14)
				(sim.enemy_shots as Array).append({"pos": pos + heading * 36.0, "_draw_from": pos + heading * 36.0, "vel": heading * 355.0, "dmg": float(dmg), "left": 2.4})
		"white_bone":
			# 百战温：骨火焚途（火人突进加速 + 沿途留灼烧火区）
			e["charge_t"] = CHARGE_TIME * 1.35
			e["active_attack"] = "lunge"
			e["attack_dir"] = dir
			for step_i in range(1, 3):
				var fpos: Vector2 = pos + dir * float(step_i) * 86.0
				fpos = Vector2(clampf(fpos.x, 48.0, rect.size.x - 48.0), clampf(fpos.y, 48.0, rect.size.y - 48.0))
				sim._spawn_zone_hazard(fpos, 68.0, 2.8, Color("ff8a5c"), "burn", float(dmg), 0.55, false, {"enemy_hazard": true})
			sim._spawn_ring(pos, 84.0, Color("ff8a5c"), 0.36)
		"shang_arena":
			# 巨开碑：裂碑震岳（大范围震地预警 + 8 向气劲冲击弹）
			enemy_shockwave(sim, e, 220.0)
			for i in range(8):
				var heading := dir.rotated(float(i) * (TAU / 8.0))
				(sim.enemy_shots as Array).append({"pos": pos + heading * 38.0, "_draw_from": pos + heading * 38.0, "vel": heading * 290.0, "dmg": float(dmg), "left": 2.0})
			sim._spawn_ring(pos, 160.0, Color("d9a35f"), 0.45)
		"sancha":
			# 大电文狗王：狂雷唤犬（受敌数上限约束召唤 2 只残血雷犬 + 环雷弹）
			var enemies: Array = sim.enemies
			var cap := max_enemies_for(int(sim.run.wave), float((sim._difficulty as Dictionary)["spawn_rate"]))
			var roster: Array = sim.run.arena.get("enemies", [])
			if not roster.is_empty():
				for _s in range(2):
					if enemies.size() >= cap:
						break
					var pup: Dictionary = (roster[0] as Dictionary).duplicate()
					pup["hp"] = maxi(16, int(float(pup.get("hp", 22)) * 0.65))
					spawn_enemy(sim, pup, false)
					(enemies.back() as Dictionary)["pos"] = Vector2(clampf(pos.x + float(_s * 2 - 1) * 64.0, 40.0, rect.size.x - 40.0), clampf(pos.y + 42.0, 40.0, rect.size.y - 40.0))
			fire_enemy_volley(sim, e, "ring", dir)
			sim._spawn_ring(pos, 108.0, Color("99d6ff"), 0.40)
		_:
			# 狐仙福地（荒兽泥沼蟹）：太古泥沼（2 处泥沼区 + 宽扇泥浪弹）
			for side in [-1.0, 1.0]:
				var mud_p: Vector2 = pos + dir * 110.0 + dir.orthogonal() * (76.0 * side)
				mud_p = Vector2(clampf(mud_p.x, 48.0, rect.size.x - 48.0), clampf(mud_p.y, 48.0, rect.size.y - 48.0))
				sim._spawn_zone_hazard(mud_p, 86.0, 3.4, Color("7f8d72"), "mud", float(dmg), 0.70, false, {"enemy_hazard": true})
			fire_enemy_volley(sim, e, "fan", dir)
			sim._spawn_ring(pos, 112.0, Color("9ab082"), 0.42)
	for hz_i in range(maxi(0, (sim.zone_hazards as Array).size() - 2), (sim.zone_hazards as Array).size()):
		var hz: Dictionary = sim.zone_hazards[hz_i]
		if bool((hz.get("source", {}) as Dictionary).get("enemy_hazard", false)):
			hz["enemy_hazard"] = true
