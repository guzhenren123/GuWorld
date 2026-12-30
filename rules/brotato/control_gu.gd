extends RefCounted

const VFX = preload("res://rules/brotato/gu_vfx_atlas.gd")
const FLAW = preload("res://rules/brotato/flaw_system.gd")
const CAST_RANGE := 310.0
const RESISTANCE_SECONDS := 1.5


static func cast(sim, gu: Dictionary, target_hint: Vector2, cost: float, rank: int) -> bool:
	if sim.wave_over or sim.player_dead:
		return false
	var radius := float(gu["radius"])
	var path := str(gu["path"])
	var signal_insight := int(sim.run.insight.get(path, 0)) if path == "information" else 0
	var cast_range := CAST_RANGE + (25.0 if signal_insight >= 25 else 0.0)
	var origin: Vector2 = sim.player_pos
	var center := origin
	if not bool(gu.get("self", false)):
		var aim := origin if target_hint == Vector2.INF else target_hint
		var best := INF
		for enemy in sim.enemies:
			if not _eligible(enemy, sim.elapsed):
				continue
			var position: Vector2 = enemy["pos"]
			var distance := aim.distance_squared_to(position)
			if distance < best and origin.distance_squared_to(position) <= cast_range * cast_range:
				center = position
				best = distance
		if is_inf(best):
			if not bool(gu.get("clear", false)):
				return false
			center = origin + (aim - origin).limit_length(cast_range)

	var candidates: Array[Dictionary] = []
	for enemy in sim.enemies:
		if _eligible(enemy, sim.elapsed) and center.distance_squared_to(enemy["pos"]) <= radius * radius:
			candidates.append(enemy)
	var clears_shots := bool(gu.get("clear", false))
	if candidates.is_empty() and (not clears_shots or not sim.enemy_shots.any(func(shot):
		return center.distance_squared_to(shot["pos"]) <= radius * radius)):
		return false
	if not sim._spend_essence(cost, path):
		return false
	var color: Color = sim.run.path_color(path)
	_apply_targets(sim, gu, candidates, center, color, rank, signal_insight)
	if clears_shots:
		sim._clear_enemy_bullets(center, radius)
	sim._spawn_ring(center, radius, color, 0.42, VFX.resolve_path_ring(path))
	sim._spawn_float(sim.player_pos + Vector2(0, -44), str(gu["name"]), color)
	sim.weapon_cast.emit(path, false)
	return true


static func apply_woven(sim, gu: Dictionary, hits: Array, center: Vector2, radius: float, rank: int) -> void:
	# The whole sequence has already paid once. Only eligible survivors of
	# this strike receive control, with the same resistances as a normal cast.
	var candidates := hits.filter(func(e): return _eligible(e, sim.elapsed))
	var insight := int(sim.run.insight.get("information", 0)) if gu.path == "information" else 0
	_apply_targets(sim, gu, candidates, center, sim.run.path_color(gu.path), rank, insight)
	if gu.get("clear", false):
		sim._clear_enemy_bullets(center, radius)


static func _apply_targets(sim, gu: Dictionary, candidates: Array, center: Vector2, color: Color,
		rank: int, signal_insight: int) -> void:
	candidates.sort_custom(func(a, b): return center.distance_squared_to(a["pos"]) < center.distance_squared_to(b["pos"]))
	var max_targets := int(gu["targets"]) + (1 if signal_insight >= 75 else 0)
	var duration_bonus := (0.2 if signal_insight >= 50 else 0.0) + (0.2 if signal_insight >= 100 else 0.0)
	for i in range(mini(candidates.size(), max_targets)):
		_apply(candidates[i], gu, center, sim.player_pos, sim.elapsed, color, rank, duration_bonus)


static func _eligible(enemy: Dictionary, elapsed: float) -> bool:
	return float(enemy["hp"]) > 0.0 and float(enemy.get("spawn_t", 0.0)) <= 0.0 \
		and elapsed >= float(enemy.get("control_resist_until", 0.0))


static func _apply(enemy: Dictionary, gu: Dictionary, center: Vector2, origin: Vector2, elapsed: float, color: Color, rank: int, duration_bonus: float) -> void:
	var boss := bool(enemy["is_boss"])
	var elite := bool(enemy.get("is_elite", false))
	var duration := (float(gu["duration"]) + duration_bonus) * (1.0 + 0.13 * (rank - 1)) * (0.48 if boss else (0.70 if elite else 1.0))
	var root := bool(gu.get("root", false))
	var lock := bool(gu.get("lock", false))
	var slow := float(gu.get("slow", 0.0))
	var push := float(gu.get("push", 0.0))
	enemy["control_until"] = elapsed + duration
	enemy["control_duration"] = duration
	enemy["control_resist_until"] = elapsed + duration + RESISTANCE_SECONDS
	enemy["control_color"] = color
	enemy["control_root"] = root and not boss
	enemy["control_lock"] = lock and not boss
	enemy["control_wake"] = bool(gu.get("wake", false)) and not boss
	enemy["control_slow"] = minf(0.30, maxf(slow, 0.30 if root else 0.0)) if boss else slow
	if not boss and bool(gu.get("interrupt", false)):
		FLAW.on_enemy_windup_end(enemy)
		enemy["attack_windup"] = 0.0
		enemy["charge_t"] = 0.0
		enemy["active_attack"] = ""
		enemy["attack_cd"] = maxf(float(enemy["attack_cd"]), duration)
	elif boss and (lock or bool(gu.get("interrupt", false))):
		enemy["attack_cd"] = maxf(float(enemy["attack_cd"]), duration + 0.22)
	FLAW.on_enemy_control_applied(enemy, elapsed, root or lock, float(enemy["control_slow"]))
	if push != 0.0 and not boss:
		var position: Vector2 = enemy["pos"]
		var direction := center.direction_to(position)
		if direction.is_zero_approx() and push > 0.0:
			direction = origin.direction_to(position)
		var impulse := push * (0.45 if elite else 1.0)
		if push < 0.0:
			impulse = maxf(impulse, -sqrt(2.0 * 960.0 * center.distance_to(position)))
		enemy["kb_vel"] = (enemy.get("kb_vel", Vector2.ZERO) as Vector2) + direction * impulse
