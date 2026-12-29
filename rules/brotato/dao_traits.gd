extends RefCounted

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const DAO_TALENT = preload("res://rules/brotato/dao_talent_tree.gd")

const BREAKTHROUGHS: Array[int] = [25, 50, 75, 100]
const MAX_INSIGHT := 100
const MAX_MARKS := 5000
const DAO_SCALE_V2 := 1000.0
const CONFLICT_SCALE_V2 := 5000.0
const MAX_CONFLICT_PENALTY_V2 := 0.50
const MAX_CONFLICT_MITIGATION_V2 := 0.80


static func _milestone_level(insight: Dictionary, cult: Dictionary, path: String) -> int:
	var prof_map: Dictionary = cult.get("proficiency", {})
	return maxi(int(insight.get(path, 0)), CULT_V2.proficiency_to_milestone(float(prof_map.get(path, 0.0))))


static func compute_multiplier_from_marks(marks: Dictionary, insight: Dictionary, path: String, cult: Dictionary, diverse_count: int = 0, talent_same_bonus_pct: float = 0.0, talent_conflict_reduce: float = 0.0) -> Dictionary:
	var target: int = int(marks.get(path, 0))
	var raw_other := 0
	var per_path_disc := {}
	for dp in marks.keys():
		var p_id := str(dp)
		if p_id == path or p_id == "heaven":
			continue
		var val: int = int(marks[p_id])
		if val > 0:
			raw_other += val
			per_path_disc[p_id] = 0

	var prof_info: Dictionary = CULT_V2.get_proficiency_info(cult, path)
	var r_mitigation: float = float(prof_info.get("mitigation", 0.0))
	var physique_key: String = EXTREME.get_physique_key(cult) if EXTREME.is_active_extreme(cult) else ""
	if physique_key != "":
		var pair_disc := EXTREME.conflict_discount_for_path(marks, path, physique_key)
		if pair_disc > 0:
			var other_p: String = ""
			match physique_key:
				"yanhuang_leize": other_p = "lightning" if path == "flame" else "flame"
				"tairi_yangmang": other_p = "space" if path == "light" else "light"
				"guyue_yinhuang": other_p = "time" if path == "dark" else "dark"
			if other_p != "" and per_path_disc.has(other_p):
				per_path_disc[other_p] = maxi(int(per_path_disc[other_p]), pair_disc)
		r_mitigation += EXTREME.get_global_conflict_mitigation(physique_key)

	if path != "transformation" and per_path_disc.has("transformation"):
		var t_ins: int = _milestone_level(insight, cult, "transformation")
		var t_lim := 0
		if t_ins >= 100: t_lim = 80
		elif t_ins >= 75: t_lim = 60
		elif t_ins >= 50: t_lim = 40
		elif t_ins >= 25: t_lim = 20
		per_path_disc["transformation"] = int(per_path_disc["transformation"]) + mini(int(marks.get("transformation", 0)), t_lim)

	var heaven_m: int = _milestone_level(insight, cult, "heaven")
	if heaven_m >= 100:
		r_mitigation += 0.22
	elif heaven_m >= 50:
		r_mitigation += 0.10
	var form_m: int = _milestone_level(insight, cult, "formation")
	if form_m >= 100 and diverse_count >= 4:
		r_mitigation += 0.18
	elif form_m >= 75 and diverse_count >= 3:
		r_mitigation += 0.10

	var total_disc := 0
	for dp in per_path_disc.keys():
		total_disc += mini(int(marks.get(dp, 0)), int(per_path_disc[dp]))
	var effective_other := maxi(0, raw_other - total_disc)
	var effective_r := clampf(r_mitigation + maxf(0.0, talent_conflict_reduce), 0.0, MAX_CONFLICT_MITIGATION_V2)
	var same_bonus: float = (float(target) / DAO_SCALE_V2) * (1.0 + maxf(0.0, talent_same_bonus_pct))
	var conflict_raw: float = float(effective_other) / CONFLICT_SCALE_V2
	var conflict_penalty: float = minf(MAX_CONFLICT_PENALTY_V2, conflict_raw * (1.0 - effective_r))
	if heaven_m >= 50 and effective_other > 0:
		conflict_penalty = maxf(conflict_penalty, minf(0.01, conflict_raw))
	var mult: float = (1.0 + same_bonus) * (1.0 - conflict_penalty)
	return {
		"target_marks": target,
		"raw_other": raw_other,
		"effective_other": effective_other,
		"same_bonus": same_bonus,
		"conflict_penalty": conflict_penalty,
		"mitigation_r": effective_r,
		"multiplier": maxf(0.50, mult)
	}


static func generate_insight_offers(all_paths: Array, run: Object) -> Array[String]:
	var main_p: String = str(run.cult.get("main_path", ""))
	var primary := main_p
	if primary == "" or int(run.insight.get(primary, 0)) >= MAX_INSIGHT:
		primary = _highest_uncapped(all_paths, run.insight, "")
	var secondary := _highest_uncapped(all_paths, run.insight, primary)
	var chosen: Array[String] = []
	for p in [primary, secondary]:
		if p != "" and not chosen.has(p) and int(run.insight.get(p, 0)) < MAX_INSIGHT:
			chosen.append(p)
	var pool: Array[String] = []
	for raw_p in all_paths:
		var ps := str(raw_p)
		if not chosen.has(ps) and int(run.insight.get(ps, 0)) < MAX_INSIGHT:
			pool.append(ps)
	while chosen.size() < 3 and not pool.is_empty():
		var idx: int = run.rng.randi_range(0, pool.size() - 1)
		chosen.append(pool[idx])
		pool.remove_at(idx)
	return chosen


static func _highest_uncapped(all_paths: Array, bucket: Dictionary, excluded: String) -> String:
	var best_p := ""
	var best_v := 0
	for raw_p in all_paths:
		var ps := str(raw_p)
		if ps == excluded:
			continue
		var v: int = int(bucket.get(ps, 0))
		if v > best_v and v < MAX_INSIGHT:
			best_p = ps
			best_v = v
	return best_p


static func settle_wave_insight(run: Object, wave: int) -> Dictionary:
	var summary := {"main_path": "", "main_gained": 0, "sub_path": "", "sub_gained": 0, "major_gained": 0, "engrave_granted": false}
	var main_p: String = str(run.cult.get("main_path", ""))
	if main_p != "":
		summary["main_path"] = main_p
		summary["main_gained"] = run.add_insight(main_p, 6, "wave_main")
	var best_sub := ""
	var best_dmg := 0
	var dmg_paths: Dictionary = run.wave_damage_paths
	for p in dmg_paths.keys():
		var ps := str(p)
		if ps == main_p:
			continue
		var val: int = int(dmg_paths[ps])
		if val > best_dmg:
			best_dmg = val
			best_sub = ps
	if best_sub != "":
		summary["sub_path"] = best_sub
		summary["sub_gained"] = run.add_insight(best_sub, 3, "wave_sub")
	run.wave_damage_paths = {}
	if [5, 10, 15].has(wave):
		var major_t := main_p if (main_p != "" and int(run.insight.get(main_p, 0)) < MAX_INSIGHT) else best_sub
		if major_t != "":
			summary["major_gained"] = run.add_insight(major_t, 8, "wave_major")
	if [4, 8, 12, 16].has(wave) and (run.engrave_used + run.engrave_available) < 4:
		run.engrave_available += 1
		summary["engrave_granted"] = true
	return summary


static func tick_all_traits(sim: Object, dt: float) -> void:
	# Step all 38 path milestone traits (25/50/75/100 insight thresholds) cleanly without duplicate boilerplate
	var run: Object = sim.run
	var ins: Dictionary = run.insight
	var rt: Dictionary = sim.trait_state
	var ppos: Vector2 = sim.player_pos
	var hp_ratio: float = clampf(sim.hp / maxf(1.0, float(sim.cached_stats.get("max_hp", 15))), 0.0, 1.0)
	var elem_stat: float = float(sim.cached_stats.get("elemental_damage", 0))
	var melee_stat: float = float(sim.cached_stats.get("melee_damage", 0))
	var eng_stat: float = float(sim.cached_stats.get("engineering", 0))
	var armor_stat: float = float(sim.cached_stats.get("armor", 0))
	var speed_stat: float = float(sim.cached_stats.get("speed", 0))
	var moving: bool = sim.player_vel.length_squared() > 4.0

	# Cooldown-scaling rate from time>=50 (+12%) & wisdom>=75 (+15%) & xiaoyao_zhixin (+15%) & Dao Talents
	var cd_rate: float = 1.0
	if int(ins.get("time", 0)) >= 50: cd_rate += 0.12
	if int(ins.get("wisdom", 0)) >= 75: cd_rate += 0.15
	if EXTREME.is_active_extreme(run.cult) and EXTREME.get_physique_key(run.cult) == "xiaoyao_zhixin": cd_rate += 0.15
	if not run.dao_talents.is_empty():
		cd_rate += float(DAO_TALENT.aggregate_global_mods(run.dao_talents, run.defs.paths).get("km_cd_rate", 0.0))
	var step: float = dt * cd_rate

	# Dynamic temporary stats cleared and rebuilt cleanly each tick
	var tmp: Dictionary = sim.trait_temp_stats
	tmp.clear()

	# 1. Formation (阵道): 25 aura, 50 diverse*3% (cap 18%) + 2.5s push, 75 array field 4s, 100 lightning in array
	var m_form := int(ins.get("formation", 0))
	if m_form >= 50:
		var div: int = run.diverse_path_count()
		_add_tmp(tmp, "stat_percent_damage", mini(18, div * 3))
		if _timer_due(rt, "form_push", 2.5, step):
			sim._pulse_aoe(ppos, 130.0, 8.0 + eng_stat * 0.4, Color("72e6b8"), "formation", 90.0)
	if m_form >= 75 and _timer_due(rt, "form_field", 4.0, step):
		var tgt: Dictionary = sim._nearest_enemy(ppos, 420.0)
		if not tgt.is_empty():
			var ctr: Vector2 = tgt["pos"]
			sim._spawn_zone_hazard(ctr, 155.0, 2.0, Color("ffd166"), "formation_array", 15.0 + eng_stat * 0.8, 0.5, m_form >= 100)

	# 2. Time (宙道): 25 haste 15 aspd/spd every 8s (5.5s at 100), 75 time ring 2.5% HP every 5s
	var m_time := int(ins.get("time", 0))
	if m_time >= 25:
		if _timer_due(rt, "time_haste_cd", 5.5 if m_time >= 100 else 8.0, step):
			rt["time_haste_t"] = 2.0
			sim._spawn_ring(ppos, 52.0, Color("ffd86b"), 0.45)
			if m_time >= 100:
				for km_k in run.km_cooldowns.keys():
					run.km_cooldowns[km_k] = maxf(0.0, float(run.km_cooldowns[km_k]) - 1.0)
		if float(rt.get("time_haste_t", 0.0)) > 0.0:
			rt["time_haste_t"] = float(rt["time_haste_t"]) - dt
			_add_tmp(tmp, "stat_attack_speed", 15)
			_add_tmp(tmp, "stat_speed", 15)
	if m_time >= 75 and _timer_due(rt, "time_ring", 5.0, step):
		sim._spawn_ring(ppos, 210.0, Color("ffd86b"), 0.45)
		for e in sim.enemies:
			if ppos.distance_to(e["pos"]) <= 210.0:
				e["slow_t"] = maxf(float(e.get("slow_t", 0.0)), 3.0)
				e["slow_ratio"] = maxf(float(e.get("slow_ratio", 0.0)), 0.25)
				sim._damage_enemy(e, clampf(float(e["max_hp"]) * 0.04, 12.0, 140.0), false, false, "time")

	# 3. Space (宇道): 75 periodic step wave every 10s
	var m_space := int(ins.get("space", 0))
	if m_space >= 75:
		if _timer_due(rt, "space_step", 10.0, step):
			rt["space_step_t"] = 1.2
			sim._pulse_aoe(ppos, 150.0, 12.0 + elem_stat * 0.5, Color("a890ff"), "space", 120.0)
		if float(rt.get("space_step_t", 0.0)) > 0.0:
			rt["space_step_t"] = float(rt["space_step_t"]) - dt
			_add_tmp(tmp, "stat_speed", 15)
			_add_tmp(tmp, "stat_dodge", 10)

	# 4. 运道技法保留固定收益。气运数值只影响机缘。
	var m_luck := int(ins.get("luck", 0))
	if m_luck >= 25:
		_add_tmp(tmp, "stat_crit_chance", 2)
	if m_luck >= 100 and _timer_due(rt, "luck_guard", 5.0, step):
		if int(rt.get("luck_shield", 0)) == 0 and run.rng.randf() < 0.30:
			rt["luck_shield"] = 1
			sim._spawn_ring(ppos, 46.0, Color("ffe270"), 0.5)

	# 5. Human (人道): 25 <60%HP -> +15% dmg/+12 aspd, 75 hurt +8% lifesteal, 100 <35%HP -> heal +18 crit/+12 dodge
	var m_human := int(ins.get("human", 0))
	if m_human >= 25 and hp_ratio < 0.60:
		_add_tmp(tmp, "stat_percent_damage", 15)
		_add_tmp(tmp, "stat_attack_speed", 12)
	if m_human >= 75 and float(rt.get("human_hurt_t", 0.0)) > 0.0:
		rt["human_hurt_t"] = float(rt["human_hurt_t"]) - dt
		_add_tmp(tmp, "stat_lifesteal", 8)
	if m_human >= 100 and hp_ratio < 0.35:
		_add_tmp(tmp, "stat_crit_chance", 18)
		_add_tmp(tmp, "stat_dodge", 12)
		if _timer_due(rt, "human_heal", 0.5, dt):
			sim._heal_player(1)

	# 6. Metal (金道): 75 stand 0.8s forged (+6 armor/+6 crit), 100 +4 armor
	var m_metal := int(ins.get("metal", 0))
	if m_metal >= 75:
		rt["metal_still"] = 0.0 if moving else (float(rt.get("metal_still", 0.0)) + dt)
		var forged := float(rt["metal_still"]) >= 0.8
		_add_tmp(tmp, "stat_armor", (6 if forged else 0) + (4 if m_metal >= 100 else 0))
		if forged: _add_tmp(tmp, "stat_crit_chance", 6)

	# 7. Wood (木道): 50 wave/5s, 75 heal dmg buff, 100 1HP/s
	var m_wood := int(ins.get("wood", 0))
	if m_wood >= 50 and _timer_due(rt, "wood_wave", 5.0, step):
		sim._pulse_aoe(ppos, 150.0, 10.0 + float(sim.cached_stats.get("hp_regeneration", 0)) * 3.0, Color("66e870"), "wood", 0.0, 0.20, 1.5)
	if m_wood >= 75:
		_add_tmp(tmp, "stat_percent_damage", int(rt.get("wood_heal_bonus", 0)))
	if m_wood >= 100 and _timer_due(rt, "wood_regen", 1.0, step):
		sim._heal_player(1)

	# 8. Wind (风道): 25 moving -> +10 aspd, 75 speed->dmg (up to 28), 100 moving wind blade every 1.1s
	var m_wind := int(ins.get("wind", 0))
	if m_wind >= 25:
		rt["wind_move"] = (float(rt.get("wind_move", 0.0)) + dt) if moving else 0.0
		if float(rt["wind_move"]) >= 0.4:
			_add_tmp(tmp, "stat_attack_speed", 10)
	if m_wind >= 75:
		_add_tmp(tmp, "stat_percent_damage", mini(28, int(speed_stat / 10.0) * 4))
	if m_wind >= 100 and moving and _timer_due(rt, "wind_blade", 1.1, step):
		var tgt: Dictionary = sim._nearest_enemy(ppos, 320.0)
		if not tgt.is_empty():
			sim._spawn_slash_ray(ppos, tgt["pos"], Color("69f5d4"), 24.0 + speed_stat * 1.15, "wind")

	# 9. Light (光道): 25 blind wave 5s (3.5s at 100), 100 heal 1HP up to 10 times/wave
	var m_light := int(ins.get("light", 0))
	if m_light >= 25 and _timer_due(rt, "light_wave", 3.5 if m_light >= 100 else 5.0, step):
		var adv := m_light >= 75
		sim._pulse_aoe(ppos, 240.0 if adv else 170.0, 18.0 + elem_stat * 0.75 if adv else 6.0, Color("fff8bc"), "light", 0.0, 0.75 if adv else 0.25, 0.7 if adv else 1.5)
		if m_light >= 100 and int(rt.get("light_heals", 0)) < 10:
			rt["light_heals"] = int(rt.get("light_heals", 0)) + 1
			sim._heal_player(1)

	# 10. Dark (暗道): 100 opening 6s & dodge veil (+40 crit/+15 dodge)
	var m_dark := int(ins.get("dark", 0))
	rt["dark_age"] = float(rt.get("dark_age", 0.0)) + dt
	if float(rt.get("dark_veil_t", 0.0)) > 0.0:
		rt["dark_veil_t"] = float(rt["dark_veil_t"]) - dt
	if m_dark >= 100 and (float(rt["dark_age"]) < 6.0 or float(rt.get("dark_veil_t", 0.0)) > 0.0):
		_add_tmp(tmp, "stat_crit_chance", 40)
		_add_tmp(tmp, "stat_dodge", 15)

	# 11. Qi (气道): 25 push wave 4s, 50 +12 armor, 75 haste stacks, 100 clear bullets
	var m_qi := int(ins.get("qi", 0))
	if m_qi >= 50: _add_tmp(tmp, "stat_armor", 12)
	if float(rt.get("qi_haste_t", 0.0)) > 0.0:
		rt["qi_haste_t"] = float(rt["qi_haste_t"]) - dt
		_add_tmp(tmp, "stat_attack_speed", int(rt.get("qi_stacks", 0)) * 2)
	if m_qi >= 25 and _timer_due(rt, "qi_wave", 4.0, step):
		var rad := 215.0 if m_qi >= 100 else 140.0
		var hits: int = sim._pulse_aoe(ppos, rad, 12.0 + armor_stat * 1.2, Color("d8f3ff"), "qi", 110.0)
		if m_qi >= 75 and hits > 0:
			rt["qi_stacks"] = mini(10, hits)
			rt["qi_haste_t"] = 3.0
		if m_qi >= 100:
			sim._clear_enemy_bullets(ppos, rad)

	# 12. Cloud (云道): 25 leave slow cloud every 3s, 50 +4 armor, 75 3s unhurt -> +15 spd/+12% dmg
	var m_cloud := int(ins.get("cloud", 0))
	rt["cloud_unhurt"] = float(rt.get("cloud_unhurt", 0.0)) + dt
	if m_cloud >= 50: _add_tmp(tmp, "stat_armor", 4)
	if m_cloud >= 75 and float(rt["cloud_unhurt"]) >= 3.0:
		_add_tmp(tmp, "stat_speed", 15)
		_add_tmp(tmp, "stat_percent_damage", 12)
	if m_cloud >= 25 and moving and _timer_due(rt, "cloud_spawn", 3.0, step):
		sim._spawn_zone_hazard(ppos, 115.0, 3.5, Color("bfeae4"), "cloud_slow", 4.0, 0.5, false)

	# 13. Star (星道): 25 star beam 3.5s, 75 x3, 100 meteor 9s
	var m_star := int(ins.get("star", 0))
	if m_star >= 25 and _timer_due(rt, "star_beam", 3.5, step):
		var cnt := 3 if m_star >= 75 else 1
		for _i in range(cnt):
			var tgt: Dictionary = sim._random_enemy(ppos, 380.0)
			if not tgt.is_empty():
				sim._spawn_slash_ray(tgt["pos"] + Vector2(-24, -140), tgt["pos"], Color("9bc8ff"), 16.0 + elem_stat * 0.65, "star")
				if m_star >= 50: tgt["star_mark_t"] = 4.0
	if m_star >= 100 and _timer_due(rt, "star_fall", 9.0, step):
		var tgt: Dictionary = sim._nearest_enemy(ppos, 460.0)
		if not tgt.is_empty():
			sim._pulse_aoe(tgt["pos"], 165.0, 48.0 + elem_stat * 1.35, Color("9bc8ff"), "star", 40.0)

	# 14. Dream (梦道): 25 slow 2 foes 4s, 100 dream domain 9s
	var m_dream := int(ins.get("dream", 0))
	if m_dream >= 25 and _timer_due(rt, "dream_shallow", 4.0, step):
		for _i in range(2):
			var tgt: Dictionary = sim._random_enemy(ppos, 260.0)
			if not tgt.is_empty():
				tgt["slow_t"] = 1.5
				tgt["slow_ratio"] = 0.50
				tgt["dream_mark_t"] = 1.8
				sim._spawn_ring(tgt["pos"], 28.0, Color("b873f2"), 0.4)
	if m_dream >= 100 and _timer_due(rt, "dream_domain", 9.0, step):
		sim._clear_enemy_bullets(ppos, 260.0)
		sim._pulse_aoe(ppos, 260.0, 42.0 + elem_stat, Color("b873f2"), "dream", 0.0, 0.80, 1.3)

	# 15. Bone (骨道): 75 front/back bone spears 5s, 100 bone shield +10 crit/+3 lifesteal
	var m_bone := int(ins.get("bone", 0))
	if m_bone >= 75 and _timer_due(rt, "bone_spears", 5.0, step):
		var dir: Vector2 = sim.facing_dir
		for d_vec in [dir, -dir]:
			sim._spawn_slash_ray(ppos, ppos + d_vec * 235.0, Color("f7ebc4"), 26.0 + melee_stat * 1.1, "bone")
	if m_bone >= 100 and int(rt.get("bone_shield", 0)) > 0:
		_add_tmp(tmp, "stat_crit_chance", 10)
		_add_tmp(tmp, "stat_lifesteal", 3)

	# 16. Moon (月道): 25 3-phase cycle, 50 full-moon wave
	var m_moon := int(ins.get("moon", 0))
	if m_moon >= 25:
		rt["moon_age"] = fposmod(float(rt.get("moon_age", 0.0)) + dt, 12.0)
		var ph := int(floor(float(rt["moon_age"]) / 4.0))
		if ph == 0: _add_tmp(tmp, "stat_speed", 10)
		elif ph == 1: _add_tmp(tmp, "stat_crit_chance", 8)
		else: _add_tmp(tmp, "stat_percent_damage", 15)
		if ph != int(rt.get("moon_ph", -1)):
			rt["moon_ph"] = ph
			if m_moon >= 50 and ph == 2:
				sim._pulse_aoe(ppos, 220.0, 22.0 + elem_stat * 0.8, Color("61c9ff"), "moon", 65.0)
				if m_moon >= 100:
					for k in range(4):
						sim._spawn_slash_ray(ppos, ppos + Vector2.RIGHT.rotated(k * PI * 0.5) * 245.0, Color("7af9e0"), 24.0 + elem_stat * 0.9, "moon")

	# 17. Blade (刀道): decay timer
	if float(rt.get("blade_decay", 0.0)) > 0.0:
		rt["blade_decay"] = float(rt["blade_decay"]) - dt
	else:
		rt["blade_stacks"] = 0
	if int(ins.get("blade", 0)) >= 25 and int(rt.get("blade_stacks", 0)) > 0:
		var bst: int = int(rt["blade_stacks"])
		_add_tmp(tmp, "stat_melee_damage", bst)
		_add_tmp(tmp, "stat_attack_speed", bst * 2)

	# 18. Shadow (影道): 25 decoy 4.5s, 100 guard 18s
	var m_shadow := int(ins.get("shadow", 0))
	if m_shadow >= 25 and _timer_due(rt, "shadow_decoy", 4.5, step):
		var dec_pos: Vector2 = ppos - sim.facing_dir * 42.0
		sim._pulse_aoe(dec_pos, 68.0, 14.0 + speed_stat * 0.5, Color("7256b8"), "shadow", 0.0, 0.25, 1.2)
	if m_shadow >= 100 and _timer_due(rt, "shadow_guard", 18.0, step):
		rt["shadow_shield"] = mini(2, int(rt.get("shadow_shield", 0)) + 1)

	# 19. Phantom (虚道): 25 phase window 2s/8s (+15 dodge/+12 spd), 75 shock on touch
	var m_phantom := int(ins.get("phantom", 0))
	if m_phantom >= 25:
		if float(rt.get("phantom_t", 0.0)) > 0.0:
			rt["phantom_t"] = float(rt["phantom_t"]) - dt
		if _timer_due(rt, "phantom_cd", 8.0, step):
			rt["phantom_t"] = 2.0
			sim._spawn_ring(ppos, 38.0, Color("94bdfd"), 0.5)
		if float(rt.get("phantom_t", 0.0)) > 0.0:
			_add_tmp(tmp, "stat_dodge", 15)
			_add_tmp(tmp, "stat_speed", 12)
			if m_phantom >= 75 and _timer_due(rt, "phantom_touch", 0.4, dt):
				for e in sim.enemies:
					if ppos.distance_to(e["pos"]) <= 48.0:
						sim._pulse_aoe(e["pos"], 85.0, 18.0 + float(sim.cached_stats["max_hp"]) * 0.4, Color("94bdfd"), "phantom")
						break

	# 20. Sound (音道) war song buff
	if float(rt.get("sound_song_t", 0.0)) > 0.0:
		rt["sound_song_t"] = float(rt["sound_song_t"]) - dt
		_add_tmp(tmp, "stat_percent_damage", 12)
		_add_tmp(tmp, "stat_speed", 8)

	# 21. Transformation (变化道): 75 rotate bear/leopard/falcon, 100 all 3 active
	var m_trans := int(ins.get("transformation", 0))
	if m_trans >= 75:
		rt["trans_age"] = fposmod(float(rt.get("trans_age", 0.0)) + dt, 18.0)
		var ph := 3 if m_trans >= 100 else int(floor(float(rt["trans_age"]) / 6.0))
		if ph == 0 or ph == 3: _add_tmp(tmp, "stat_armor", 8)
		if ph == 1 or ph == 3: _add_tmp(tmp, "stat_attack_speed", 15)
		if ph == 2 or ph == 3: _add_tmp(tmp, "stat_dodge", 10)

	# 22. Enslavement (奴道): 25 1 thrall -> 75 3 thralls attacking enemies + 50 +5 armor, 100 +allies*3% dmg
	var m_ensl := int(ins.get("enslavement", 0))
	if m_ensl >= 25:
		var thrall_cnt := 3 if m_ensl >= 75 else 1
		if m_ensl >= 50:
			_add_tmp(tmp, "stat_armor", 5)
		if m_ensl >= 100:
			_add_tmp(tmp, "stat_percent_damage", mini(30, (thrall_cnt + sim.allies.size()) * 3))
		if _timer_due(rt, "ensl_strike", 0.85, step):
			for ti in range(thrall_cnt):
				var tgt: Dictionary = sim._random_enemy(ppos, 320.0)
				if not tgt.is_empty():
					sim._spawn_slash_ray(ppos + Vector2.RIGHT.rotated(TAU * float(ti) / float(thrall_cnt)) * 45.0, tgt["pos"], Color("d18752"), 15.0 + eng_stat * 0.85, "enslavement")
					if m_ensl >= 75 and run.rng.randf() < 0.10:
						sim._heal_player(1)

	# 23. Wisdom (智道): 100 mark highest HP enemy every 4s (+25% damage taken)
	if int(ins.get("wisdom", 0)) >= 100 and _timer_due(rt, "wisdom_mark", 4.0, step):
		var best_e: Dictionary = {}
		var best_hp := 0.0
		for e in sim.enemies:
			if float(e["hp"]) > best_hp:
				best_hp = float(e["hp"])
				best_e = e
		if not best_e.is_empty():
			best_e["wisdom_mark_t"] = 4.0

	# 24. Theft (偷道): 75 steal speed + stackable +4% dmg every 4s
	if int(ins.get("theft", 0)) >= 75:
		if _timer_due(rt, "theft_tick", 4.0, step):
			var tgt: Dictionary = sim._nearest_enemy(ppos, 280.0)
			if not tgt.is_empty():
				tgt["slow_t"] = 2.0
				tgt["slow_ratio"] = 0.20
				rt["theft_dmg"] = mini(24, int(rt.get("theft_dmg", 0)) + 4)
		_add_tmp(tmp, "stat_percent_damage", int(rt.get("theft_dmg", 0)))

	# 25. Flame / Ice / Earth / Water / Lightning / Sword / Strength / Poison / Soul / Blood milestones
	if int(ins.get("flame", 0)) >= 100 and _timer_due(rt, "flame_aura", 1.2, step):
		sim._pulse_aoe(ppos, 115.0, 10.0 + elem_stat * 0.65, Color("ff6a45"), "flame")
	if int(ins.get("ice", 0)) >= 100 and _timer_due(rt, "ice_nova", 4.5, step):
		sim._pulse_aoe(ppos, 165.0, 16.0 + elem_stat * 0.75, Color("79d8ff"), "ice", 0.0, 0.45, 2.0)
	if int(ins.get("water", 0)) >= 25 and float(run.cult.get("zhenyuan", 0.0)) >= float(run.cult.get("zuida_zhenyuan", 1.0)) * 0.6:
		_add_tmp(tmp, "stat_hp_regeneration", 2)
	if int(ins.get("water", 0)) >= 100 and _timer_due(rt, "water_tide", 5.5, step):
		sim._pulse_aoe(ppos, 180.0, 14.0 + elem_stat * 0.6, Color("5cc8ff"), "water", 130.0)
	if int(ins.get("earth", 0)) >= 75 and _timer_due(rt, "earth_quake", 5.0, step):
		sim._pulse_aoe(ppos, 155.0, 16.0 + armor_stat * 1.1, Color("d8a86b"), "earth", 80.0, 0.35, 1.5)

	DAO_TALENT.tick_talent_procs(sim, dt, step)


static func on_player_hit_enemy(sim: Object, enemy: Dictionary, real_dmg: float, crit: bool, before_hp: float, weapon_path: String) -> void:
	var run: Object = sim.run
	var ins: Dictionary = run.insight
	var rt: Dictionary = sim.trait_state
	var ppos: Vector2 = sim.player_pos
	var epos: Vector2 = enemy["pos"]

	# Rule (律道): 25 every 5th direct hit +35% true, 50 first >75%HP +20%, 100 every 10th +80%
	var m_rule := int(ins.get("rule", 0))
	if m_rule >= 25 and weapon_path != "":
		rt["rule_hits"] = (int(rt.get("rule_hits", 0)) + 1) % 5
		if int(rt["rule_hits"]) == 0:
			sim._damage_enemy(enemy, real_dmg * 0.35, false, false, "rule")
		if m_rule >= 50 and before_hp > float(enemy["max_hp"]) * 0.75:
			sim._damage_enemy(enemy, real_dmg * 0.20, false, false, "rule")
		if m_rule >= 100:
			rt["rule_rep"] = (int(rt.get("rule_rep", 0)) + 1) % 10
			if int(rt["rule_rep"]) == 0:
				sim._damage_enemy(enemy, real_dmg * 0.80, false, false, "rule")

	# Space (宇道): 50 >220 distance +18%, 100 25% chain jump
	var m_space := int(ins.get("space", 0))
	if m_space >= 50 and ppos.distance_to(epos) > 220.0:
		sim._damage_enemy(enemy, real_dmg * 0.18, false, false, "space")
	if m_space >= 100 and run.rng.randf() < 0.25:
		var other: Dictionary = sim._nearest_enemy(epos, 140.0, int(enemy["uid"]))
		if not other.is_empty():
			sim._spawn_slash_ray(epos, other["pos"], Color("a890ff"), real_dmg * 0.50, "space", false)

	# Luck crit bonus (75)
	if crit and int(ins.get("luck", 0)) >= 75 and run.rng.randf() < 0.25:
		sim._damage_enemy(enemy, 15.0, false, false, "luck")

	# Element/Combat ratio hits
	if int(ins.get("metal", 0)) >= 50 and bool(enemy.get("is_elite", false)):
		sim._damage_enemy(enemy, real_dmg * 0.18, false, false, "metal")
	if int(ins.get("metal", 0)) >= 100:
		sim._damage_enemy(enemy, real_dmg * 0.25, false, false, "metal")
	if int(ins.get("light", 0)) >= 50 and (float(enemy.get("slow_t", 0.0)) > 0.0 or float(enemy.get("burn_t", 0.0)) > 0.0):
		sim._damage_enemy(enemy, real_dmg * 0.15, false, false, "light")
	if int(ins.get("dark", 0)) >= 25 and before_hp < float(enemy["max_hp"]) * 0.40:
		sim._damage_enemy(enemy, real_dmg * 0.22, false, false, "dark")
	if int(ins.get("star", 0)) >= 50 and float(enemy.get("star_mark_t", 0.0)) > 0.0:
		sim._damage_enemy(enemy, 12.0, false, false, "star")
	if int(ins.get("dream", 0)) >= 75 and float(enemy.get("dream_mark_t", 0.0)) > 0.0:
		sim._damage_enemy(enemy, real_dmg * 0.18, false, false, "dream")
	if int(ins.get("wisdom", 0)) >= 100 and float(enemy.get("wisdom_mark_t", 0.0)) > 0.0:
		sim._damage_enemy(enemy, real_dmg * 0.25, false, false, "wisdom")
	if int(ins.get("sound", 0)) >= 25:
		rt["sound_hits"] = (int(rt.get("sound_hits", 0)) + 1) % 8
		if int(rt["sound_hits"]) == 0:
			var s_rad := 260.0 if int(ins.get("sound", 0)) >= 100 else 155.0
			sim._pulse_aoe(ppos, s_rad, 20.0 + float(sim.cached_stats.get("elemental_damage", 0)) * 0.7, Color("89e391"), "sound")
			if int(ins.get("sound", 0)) >= 75:
				rt["sound_song_t"] = 3.0
	if int(ins.get("blade", 0)) >= 25:
		var cap_b := 18 if int(ins.get("blade", 0)) >= 100 else 10
		rt["blade_stacks"] = mini(cap_b, int(rt.get("blade_stacks", 0)) + 1)
		rt["blade_decay"] = 3.5
		if crit and int(ins.get("blade", 0)) >= 50:
			sim._damage_enemy(enemy, real_dmg * 0.25, false, false, "blade")
	if int(ins.get("strength", 0)) >= 25 and weapon_path == "strength":
		rt["str_hits"] = (int(rt.get("str_hits", 0)) + 1) % 5
		if int(rt["str_hits"]) == 0:
			sim._pulse_aoe(epos, 90.0, 14.0 + float(sim.cached_stats.get("melee_damage", 0)) * 0.8, Color("ff9e68"), "strength", 85.0)
	if int(ins.get("lightning", 0)) >= 25 and run.rng.randf() < 0.22:
		var arc: Dictionary = sim._nearest_enemy(epos, 145.0, int(enemy["uid"]))
		if not arc.is_empty():
			sim._spawn_slash_ray(epos, arc["pos"], Color("ffe169"), 10.0 + float(sim.cached_stats.get("elemental_damage", 0)) * 0.5, "lightning", false)

	DAO_TALENT.on_hit_talent_procs(sim, enemy, real_dmg, crit, weapon_path)


static func on_enemy_killed(sim: Object, enemy: Dictionary) -> void:
	var run: Object = sim.run
	var ins: Dictionary = run.insight
	var rt: Dictionary = sim.trait_state
	if int(ins.get("bone", 0)) >= 25:
		rt["bone_kills"] = (int(rt.get("bone_kills", 0)) + 1) % 15
		if int(rt["bone_kills"]) == 0:
			rt["bone_shield"] = 4 if int(ins.get("bone", 0)) >= 100 else 2
	if int(ins.get("luck", 0)) >= 50 and int(rt.get("luck_gold", 0)) < 20 + run.wave and run.rng.randf() < 0.12:
		rt["luck_gold"] = int(rt.get("luck_gold", 0)) + 1
		run.gold += 1
	if int(ins.get("theft", 0)) >= 25 and int(rt.get("theft_gold", 0)) < 20 + run.wave and run.rng.randf() < 0.12:
		rt["theft_gold"] = int(rt.get("theft_gold", 0)) + 1
		run.gold += 1
	if int(ins.get("flame", 0)) >= 50 and float(enemy.get("burn_t", 0.0)) > 0.0:
		sim._pulse_aoe(enemy["pos"], 110.0, 14.0 + float(sim.cached_stats.get("elemental_damage", 0)) * 0.6, Color("ff6a45"), "flame")
	if int(ins.get("blood", 0)) >= 100 and run.rng.randf() < 0.20:
		sim._heal_player(1)
	if int(ins.get("food", 0)) >= 75:
		rt["food_kills"] = int(rt.get("food_kills", 0)) + 1
		if int(rt["food_kills"]) >= 40 and int(rt.get("food_wave_marks", 0)) < 4:
			rt["food_kills"] = 0
			rt["food_wave_marks"] = int(rt.get("food_wave_marks", 0)) + 2
			run.add_insight("food", 2, "food_kill")

	DAO_TALENT.on_kill_talent_procs(sim, enemy)


static func on_hurt(sim: Object, dmg: float, before_hp: float) -> void:
	var run: Object = sim.run
	var ins: Dictionary = run.insight
	var rt: Dictionary = sim.trait_state
	var ppos: Vector2 = sim.player_pos
	rt["cloud_unhurt"] = 0.0
	if int(ins.get("human", 0)) >= 75:
		rt["human_hurt_t"] = 2.0
		sim._pulse_aoe(ppos, 120.0, 14.0 + float(sim.cached_stats.get("max_hp", 15)) * 0.5, Color("ff6b35"), "human")
	if int(ins.get("metal", 0)) >= 25:
		var tgt: Dictionary = sim._nearest_enemy(ppos, 180.0)
		if not tgt.is_empty():
			sim._spawn_slash_ray(ppos, tgt["pos"], Color("fae06b"), 12.0 + float(sim.cached_stats.get("armor", 0)) * 2.0, "metal")
	if int(ins.get("ice", 0)) >= 50:
		var ice_m := float(run.dao_multiplier_for("ice").get("multiplier", 1.0)) * maxf(0.5, 1.0 + float(sim.cached_stats.get("percent_damage", 0)) / 100.0)
		sim._pulse_aoe(ppos, 130.0, 10.0 * ice_m + float(sim.cached_stats.get("elemental_damage", 0)) * 0.4, Color("79d8ff"), "ice", 0.0, 0.35, 1.5)
	if int(ins.get("rule", 0)) >= 75 and dmg > float(sim.cached_stats.get("max_hp", 15)) * 0.45:
		sim._heal_player(maxi(1, int(dmg - float(sim.cached_stats.get("max_hp", 15)) * 0.45)))
	if int(ins.get("time", 0)) >= 100 and before_hp >= float(sim.cached_stats.get("max_hp", 15)) * 0.30 and sim.hp < float(sim.cached_stats.get("max_hp", 15)) * 0.30:
		if not bool(rt.get("time_crit_used", false)):
			rt["time_crit_used"] = true
			for e in sim.enemies:
				e["slow_t"] = 2.5
				e["slow_ratio"] = 0.65

	DAO_TALENT.on_hurt_talent_procs(sim)


static func _timer_due(rt: Dictionary, key: String, period: float, step: float) -> bool:
	var val: float = float(rt.get(key, 0.0)) + step
	if val >= period:
		rt[key] = fmod(val, period)
		return true
	rt[key] = val
	return false


static func _add_tmp(tmp: Dictionary, stat_key: String, delta_v: int) -> void:
	if delta_v != 0:
		tmp[stat_key] = int(tmp.get(stat_key, 0)) + delta_v
