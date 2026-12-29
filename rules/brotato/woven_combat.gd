extends RefCounted

const WEAVE = preload("res://rules/brotato/killer_weave.gd")
const CUSTOM = preload("res://rules/brotato/custom_km_builder.gd")
const DAO = preload("res://rules/brotato/dao_traits.gd")
const VFX = preload("res://rules/brotato/gu_vfx_atlas.gd")
const CONTROL = preload("res://rules/brotato/control_gu.gd")
const HIT := {"killer_move": true}


# The editor calls the same calculation as the arena. Mana power and momentum
# are sampled before the one payment for the entire sequence.
static func resolve(run, step: Dictionary, stats: Dictionary, essence: float, momentum := 1.0) -> Dictionary:
	if step.get("graph", false):
		# Use the strongest *usable* instance, with the same Dao, injury,
		# hunger, rank, talents and pre-payment essence as the main builder.
		# Item summons use their core's power; inherited mark stages do not apply.
		var actor: String = step.gu if run.defs.weapons_by_id.has(step.gu) else step.core
		var slot := CUSTOM.best_slot_for(run, actor, true)
		var base := float(run.effective_weapon_stats(slot, stats).damage) if slot >= 0 else 0.0
		var hit := base * CUSTOM.power_multiplier(step.aux) * float(step.power) * maxf(1.0, momentum)
		return {"path": step.path, "gu": step.gu, "rank": WEAVE.usable_rank(run, step.gu),
			"shape": step.shape, "effects": step.effects, "damage": hit,
			"radius": minf(440, step.radius), "range": step.range, "finisher": false}
	var marks := int(run.marks.get(step.path, 0))
	var mult := DAO.compute_multiplier_from_marks(run.marks, run.insight, step.path, run.cult, run.diverse_path_count())
	var rank := WEAVE.usable_rank(run, step.gu)
	var damage := float(step.damage) + (rank - 1) * 10.0
	for key in step.scaling:
		damage += float(stats.get(key.trim_prefix("stat_"), stats.get(key, 0))) * float(step.scaling[key])
	damage *= float(step.power) * (1.0 + float(stats.get("percent_damage", 0)) / 100.0)
	damage *= essence * maxf(momentum, 1.0) * float(mult.multiplier)
	if marks >= 25:
		damage *= 1.25
	var size := 1.25 if marks >= 50 else 1.0
	return {"path": step.path, "gu": step.gu, "rank": rank, "shape": step.shape, "effects": step.effects,
		"damage": maxf(1.0, damage), "radius": minf(440, float(step.radius) * size),
		"range": float(step.range) * size, "finisher": marks >= 75}


static func in_range(sim, km: Dictionary) -> bool:
	var reach := 0.0
	for first in km.steps:
		if first.at > 0.0 or first.trigger != "":
			break
		var distance := float(first.radius if first.shape == "环" else first.range)
		if not km.get("graph", false) and int(sim.run.marks.get(first.path, 0)) >= 50:
			distance *= 1.25
		reach = maxf(reach, minf(440, distance) if first.shape == "环" else distance)
	return sim.has_enemy_in_range(sim.player_pos, reach)


static func fire(sim, km: Dictionary, essence: float, momentum: float) -> void:
	release(sim, km, prepare(sim, km, essence, momentum))


static func prepare(sim, km: Dictionary, essence: float, momentum: float) -> Array:
	var shots := []
	for step in km.steps:
		shots.append(resolve(sim.run, step, sim.cached_stats, essence, momentum))
	return shots


static func release(sim, km: Dictionary, shots: Array) -> void:
	var jobs: Array = sim.weapon_runtime.get("woven_jobs", [])
	sim.weapon_runtime["woven_jobs"] = jobs
	var pending := {}
	for i in km.steps.size():
		var step: Dictionary = km.steps[i]
		var job: Dictionary = shots[i]
		var delayed: bool = step.trigger != ""
		if delayed and pending.is_empty():
			pending = {"trigger": step.trigger, "name": km.name, "due": sim.elapsed + WEAVE.TRIGGER_WINDOW,
				"kills": sim.run.wave_kills, "shots": []}
			if km.get("arm_delay", 0.0) > 0.0:
				pending.arm_at = sim.elapsed + km.arm_delay
				pending.due += km.arm_delay
			jobs.append(pending)
		var queue: Array = pending.shots if delayed else jobs
		# An ambush re-targets when its condition is met. Its times are offsets
		# within that branch until it is released into the normal job queue.
		job.aim = sim.aim_world_pos if not delayed and sim.manual_aim_active else Vector2.ZERO
		job.due = float(step.at) if delayed else sim.elapsed + float(step.at)
		queue.append(job)
		if step.repeat:
			var repeated := job.duplicate()
			repeated.due += WEAVE.REPEAT_DELAY
			repeated.damage *= WEAVE.REPEAT_POWER
			queue.append(repeated)
	# Multiple attacks at the same instant retain their slot order.
	tick(sim)


static func on_dash(sim) -> void:
	for job in sim.weapon_runtime.get("woven_jobs", []):
		if job.get("trigger") == "冲刺" and float(job.get("arm_at", 0.0)) <= sim.elapsed:
			job.dashed = true


static func tick(sim) -> void:
	if not sim.weapon_runtime.has("woven_jobs"):
		return
	var jobs: Array = sim.weapon_runtime.woven_jobs
	# Arm before striking: kills from the last incoming beat count, kills
	# from a preceding beat do not release a still-disconnected branch.
	for pending in jobs:
		if pending.has("arm_at") and pending.arm_at <= sim.elapsed + 0.000001:
			pending.kills = sim.run.wave_kills
			pending.erase("arm_at")
	var i := 0
	while i < jobs.size():
		var job: Dictionary = jobs[i]
		var triggered := false
		if job.has("trigger") and not job.has("arm_at"):
			triggered = sim.run.wave_kills > int(job.kills) if job.trigger == "击杀" else bool(job.get("dashed", false))
		if not triggered and float(job.due) > float(sim.elapsed) + 0.000001:
			i += 1
			continue
		jobs.remove_at(i)
		if job.has("trigger"):
			for shot in job.shots:
				shot.due += sim.elapsed
				shot.damage *= WEAVE.TRIGGER_POWER if triggered else WEAVE.TIMEOUT_POWER
				jobs.append(shot)
			sim._spawn_float(sim.player_pos + Vector2(0, -54), ("伏招 · " if triggered else "伏招散势 · ") + job.name, Color("ffe092"))
		elif job.has("pulse"):
			sim._pulse_aoe(job.pulse, job.radius, job.damage, sim.run.path_color(job.path), job.path,
				0.0, 0.0, 0.0, "", HIT)
		else:
			_strike(sim, job)
	if jobs.is_empty():
		sim.weapon_runtime.erase("woven_jobs")


static func _pulse_later(sim, job: Dictionary, center: Vector2, delay: float, factor: float) -> void:
	sim.weapon_runtime.woven_jobs.append({"due": sim.elapsed + delay, "pulse": center,
		"path": job.path, "radius": job.radius, "damage": job.damage * factor})


static func _strike(sim, job: Dictionary) -> void:
	var origin: Vector2 = sim.player_pos
	var center := origin
	var color: Color = sim.run.path_color(job.path)
	var effects: Dictionary = job.effects
	var hits := []
	var source := {"killer_move": true, "gu_id": job.gu, "rank": job.rank,
		"weave_hits": hits, "weave_push": effects.get("push", 0)}
	if job.shape != "环":
		var aim: Vector2 = job.aim
		if aim == Vector2.ZERO:
			var enemy: Dictionary = sim._nearest_enemy(origin, job.range)
			aim = enemy.get("pos", origin + sim.facing_dir * job.range * 0.65)
		center = origin + (aim - origin).limit_length(job.range)
	if job.shape == "斩":
		var dir := origin.direction_to(center)
		if dir.is_zero_approx():
			dir = sim.facing_dir
		sim._spawn_slash_ray(origin, origin + dir * job.range, color, job.damage, job.path, false, source)
		# Center a possible echo on an actual contact, not the far end of a ray.
		if not hits.is_empty():
			center = hits[0].pos
	else:
		sim._pulse_aoe(center, job.radius, job.damage, color, job.path, 0.0, 0.0, 0.0, "", source)
		if job.shape == "阵":
			_pulse_later(sim, job, center, 0.35, 0.65)
			_pulse_later(sim, job, center, 0.70, 0.65)
	if WEAVE.role(sim.run, job.gu) == "控场":
		CONTROL.apply_woven(sim, WEAVE.definition(sim.run, job.gu), hits, center, job.radius, job.rank)
	var clear_radius := float(effects.get("clear", 0))
	if int(job.rank) >= 3:
		match job.shape:
			"斩":
				if hits.size() >= 2:
					_pulse_later(sim, job, center, 0.25, 0.50)
			"爆":
				if hits.any(func(e): return float(e.hp) <= 0.0):
					_pulse_later(sim, job, center, 0.25, 0.60)
			"环":
				clear_radius = maxf(clear_radius, job.radius)
			"阵":
				_pulse_later(sim, job, center, 1.05, 0.65)
	if effects.has("echo") or job.finisher:
		_pulse_later(sim, job, center, 0.50, float(effects.get("echo", 0)) + (0.35 if job.finisher else 0.0))
	if clear_radius > 0.0:
		sim._clear_enemy_bullets(origin, clear_radius)
		sim._spawn_ring(origin, clear_radius, color, 0.32)
	if job.gu in WEAVE.SUMMONERS:
		var wolf: bool = job.gu == "weapon_ri_enslavement_wolf"
		sim.allies.append({"kind": "wolf" if wolf else "soul_beast", "pos": center,
			"name": "苍狼灵" if wolf else "魂兽灵影", "left": 3.2, "atk_cd": 0.05,
			"icon": "sheet:enslavement" if wolf else "res://art/mod/vfx/soul_beast_effect.png",
			"dmg": job.damage * 0.28, "source": {"killer_move": true, "gu_id": job.gu, "rank": job.rank}})
	if hits.is_empty():
		return
	# Recovery and chain lightning apply once per strike, even in a crowd.
	if effects.has("heal"):
		sim._heal_player(effects.heal)
	if effects.has("stamina"):
		sim.stamina = minf(sim.STAMINA_MAX, sim.stamina + effects.stamina)
	for enemy in hits:
		if float(enemy.hp) <= 0.0:
			continue
		if effects.has("burn"):
			sim.apply_burn(enemy, 2.0, job.damage * effects.burn)
		if effects.has("slow"):
			enemy.slow_t = maxf(float(enemy.get("slow_t", 0)), 2.0)
			enemy.slow_ratio = maxf(float(enemy.get("slow_ratio", 0)), effects.slow)
		for _layer in int(effects.get("poison", 0)):
			sim.apply_poison(enemy, job.damage * 0.10)
	if effects.has("chain"):
		_chain(sim, hits[0], effects.chain, job.damage * 0.45)


static func _chain(sim, first: Dictionary, jumps: int, damage: float) -> void:
	var previous: Vector2 = first.pos
	var visited := [first.uid]
	for _i in jumps:
		var next: Dictionary = sim._nearest_enemy(previous, 230.0, -1, visited)
		if next.is_empty():
			break
		visited.append(next.uid)
		var target: Vector2 = next.pos
		if sim.visual_fx_enabled:
			sim.fx_rays.append({"a": previous, "b": target, "color": sim.run.path_color("lightning"),
				"path": "lightning", "tex": VFX.resolve_path_beam("lightning"), "left": 0.22, "max_left": 0.22})
		sim._damage_enemy(next, damage, false, false, "lightning", 0.0, 0.0, previous, 0.0, HIT)
		previous = target
