extends RefCounted

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const REFINE = preload("res://rules/brotato/refinement_system.gd")
const DAO_TALENT = preload("res://rules/brotato/dao_talent_tree.gd")


static func compute_stats(run, trait_temp_stats: Dictionary = {}, added_weapon_path: String = "") -> Dictionary:
	var out := {}
	for s in run.STAT_ORDER:
		out[s] = 0
	out["stat_max_hp"] = 15

	var cstats: Dictionary = (run.char_def as Dictionary).get("stats", {})
	for k in cstats.keys():
		out[str(k)] = int(out.get(str(k), 0)) + int(round(float(cstats[k])))

	var items: Dictionary = run.items
	for iid in items.keys():
		if bool(run.is_utility_gu(str(iid))):
			continue
		var cnt: int = int(items[iid])
		var istats: Dictionary = ((run.defs.items_by_id as Dictionary).get(iid, {}) as Dictionary).get("stats", {})
		for k in istats.keys():
			out[str(k)] = int(out.get(str(k), 0)) + int(round(float(istats[k]))) * cnt

	var s_bonus: Dictionary = run.stats_bonus
	for k in s_bonus.keys():
		out[str(k)] = int(out.get(str(k), 0)) + int(s_bonus[k])

	var talents: Dictionary = run.dao_talents
	if not talents.is_empty():
		var t_stats := DAO_TALENT.aggregate_stats(talents, run.defs.paths)
		for tk in t_stats.keys():
			out[str(tk)] = int(out.get(str(tk), 0)) + int(t_stats[tk])

	var path_counts := {}
	for w in run.weapons:
		var wp: String = str(w.get("path", ""))
		path_counts[wp] = int(path_counts.get(wp, 0)) + 1
	if not added_weapon_path.is_empty():
		path_counts[added_weapon_path] = int(path_counts.get(added_weapon_path, 0)) + 1
	var syn: Dictionary = (run.defs.paths as Dictionary).get("synergy", {})
	for p in path_counts.keys():
		var c: int = int(path_counts[p])
		if c >= 2 and syn.has(p):
			var mult: int = c / 2
			var sb: Dictionary = syn[p]
			for sk in sb.keys():
				if sk != "color":
					out[str(sk)] = int(out.get(str(sk), 0)) + int(sb[sk]) * mult

	var cult: Dictionary = run.cult
	# White Boar Gu changes the body. This survives sale or fusion of the Gu.
	out["stat_melee_damage"] += clampi(int(cult.get("boar_strength", 0)), 0, 3)
	if EXTREME.is_active_extreme(cult):
		var prof := EXTREME.get_profile(EXTREME.get_physique_key(cult))
		var sb: Dictionary = prof.get("stat_bonuses", {})
		for sk in sb.keys():
			out[str(sk)] = int(out.get(str(sk), 0)) + int(sb[sk])
		var pmod := EXTREME.get_pressure_modifiers(cult)
		out["stat_percent_damage"] = int(out["stat_percent_damage"]) + int(pmod.get("damage_bonus", 0))
		var hp_pen: float = float(pmod.get("hp_penalty_ratio", 0.0))
		if hp_pen > 0.0:
			out["stat_max_hp"] = maxi(1, int(round(float(out["stat_max_hp"]) * (1.0 - hp_pen))))

	var s_tier := SOUL.get_tier(float((run.soul as Dictionary).get("value", 10.0)))
	out["stat_max_hp"] = int(out["stat_max_hp"]) + int(s_tier.get("max_hp", 0))
	out["stat_percent_damage"] = int(out["stat_percent_damage"]) + int(s_tier.get("pct", 0))
	if SOUL.is_injured(run.soul):
		out["stat_percent_damage"] = int(out["stat_percent_damage"]) - 15

	for tk in trait_temp_stats.keys():
		out[str(tk)] = int(out.get(str(tk), 0)) + int(trait_temp_stats[tk])

	out["stat_luck"] = int(out["stat_luck"]) - int(run.cicada_uses) * int(run.CICADA_LUCK_COST)
	var max_hp := maxi(5, int(out["stat_max_hp"]))
	var move_spd := clampf(215.0 * (1.0 + float(out["stat_speed"]) / 100.0), 110.0, 440.0)
	out["max_hp"] = max_hp
	out["move_speed"] = move_spd
	out["hp_regeneration"] = int(out["stat_hp_regeneration"])
	out["lifesteal"] = int(out["stat_lifesteal"])
	out["percent_damage"] = int(out["stat_percent_damage"])
	out["melee_damage"] = int(out["stat_melee_damage"])
	out["ranged_damage"] = int(out["stat_ranged_damage"])
	out["elemental_damage"] = int(out["stat_elemental_damage"])
	out["attack_speed"] = clampi(int(out["stat_attack_speed"]), -60, 260)
	out["crit_chance"] = clampi(int(out["stat_crit_chance"]), 0, 95)
	out["engineering"] = int(out["stat_engineering"])
	out["range"] = clampi(int(out["stat_range"]), -120, 450)
	out["armor"] = int(out["stat_armor"])
	out["dodge"] = clampi(int(out["stat_dodge"]), 0, 65)
	out["speed"] = int(out["stat_speed"])
	out["luck"] = int(out["stat_luck"])
	out["harvesting"] = int(out["stat_harvesting"])
	return out


static func effective_weapon_stats(run, slot: int, st: Dictionary) -> Dictionary:
	var w: Dictionary = run.weapons[slot]
	var gu_rank: int = int(run.get_weapon_gu_rank(w))
	var td: Dictionary = run.weapon_tier_data(w)
	var base_dmg: float = float(td.get("damage", 8))
	var scalings: Array = td.get("scaling", [])
	for pair in scalings:
		if pair is Array and (pair as Array).size() >= 2:
			var skey: String = str(pair[0])
			var coef: float = float(pair[1])
			base_dmg += float(st.get(skey, 0)) * coef

	var dmg_pct: float = 1.0 + float(st.get("percent_damage", 0)) / 100.0
	var dmg: float = maxf(1.0, base_dmg * maxf(0.25, dmg_pct))
	var rng_px: float = float(td.get("range", 240)) + float(st.get("range", 0)) * 0.55
	var crit_ch: float = float(td.get("crit_chance", 0.05)) + float(st.get("crit_chance", 0)) / 100.0

	if gu_rank == 5:
		dmg *= 1.30
		crit_ch += 0.06
		rng_px *= 1.12

	var qbonus := REFINE.quality_bonus_stats(str(w.get("quality", "normal")))
	dmg *= float(qbonus["dmg_mult"])
	var cd_frames := weapon_cooldown_frames(gu_rank, td, qbonus)
	crit_ch += float(qbonus["crit_add"])
	rng_px *= float(qbonus["range_mult"])

	var wdef: Dictionary = (run.defs.weapons_by_id as Dictionary).get(str(w.get("id", "")), {})
	var path: String = str(w.get("path", wdef.get("path", "moon")))
	if str(w.id) == "weapon_ri_moon_blade" and int(run.items.get("item_ri_little_light_gu", 0)) > 0:
		dmg *= 1.20
	if wdef.get("kind", "") == "melee":
		rng_px += 9.0
	var pmods := DAO_TALENT.aggregate_path_mods(run.dao_talents, path, run.defs.paths)
	var dao_mult: Dictionary = run.dao_multiplier_for(path)
	dmg *= float(dao_mult["multiplier"])
	dmg *= (1.0 + float(pmods.get("path_dmg_pct", 0.0)))
	crit_ch += float(pmods.get("path_crit_add", 0.0))
	rng_px += float(pmods.get("path_range_add", 0.0))

	var cult: Dictionary = run.cult
	var prof_info := CULT_V2.get_proficiency_info(cult, path)
	crit_ch += float(prof_info.get("crit", 0.0))

	var p_rank: int = clampi(int(cult.get("zhuanshu", 1)), 1, 5)
	if p_rank > gu_rank:
		var per_rank := 0.09 if (cult.get("perks", []) as Array).has("yazhi") else 0.05
		dmg *= (1.0 + float(p_rank - gu_rank) * per_rank)

	dmg *= CULT_V2.combat_essence_power(cult)
	if CULT_V2.combat_essence_ratio(cult) >= CULT_V2.ESSENCE_RICH_RATIO and (cult.get("perks", []) as Array).has("houji"):
		dmg *= 1.12

	if str(cult.get("essence_policy", "balanced")) == "primary_gu" and slot == int(cult.get("primary_weapon_slot", 0)):
		dmg *= 1.12

	var tkey := "slot_%d" % slot
	if int(((run.refinement as Dictionary).get("injured_weapons", {}) as Dictionary).get(tkey, 0)) > 0:
		dmg *= 0.85

	var is_attack := not bool(wdef.get("utility", false))
	if is_attack:
		var role_dmg_mults: Array = [2.10, 2.35, 2.65, 3.00]
		dmg *= float(role_dmg_mults[clampi(gu_rank - 1, 0, 3)])
		var atk_share_mults: Array = [1.00, 0.72, 0.58, 0.48]
		var atk_cnt := clampi((run.find_role_slots("attack") as Array).size(), 1, 4)
		dmg *= float(atk_share_mults[atk_cnt - 1])
	var eff_cd := effective_weapon_cooldown(cult, cd_frames, st, pmods, 24.0 if not is_attack else 3.2)
	if is_attack:
		eff_cd = maxf(0.11, eff_cd * 0.68)
	return {
		"damage": maxf(1.0, dmg),
		"cooldown": eff_cd,
		"cooldown_frames": cd_frames,
		"range": clampf(rng_px, 68.0, 760.0),
		"crit_chance": clampf(crit_ch, 0.0, 0.95),
		"crit_damage": float(td.get("crit_damage", 1.5)) + float(pmods.get("path_crit_dmg", 0.0)),
		"piercing": int(td.get("piercing", 0)) + (1 if int((run.insight as Dictionary).get("space", 0)) >= 25 else 0) + int(pmods.get("path_pierce_add", 0)),
		"bounce": int(td.get("bounce", 0)),
		"nb_projectiles": int(td.get("nb_projectiles", 1)) + int(pmods.get("path_proj_add", 0)),
		"spread": float(td.get("spread", 0.15)),
		"projectile_speed": float(td.get("projectile_speed", 1100.0)),
		"knockback": float(td.get("knockback", 3.0)),
		"lifesteal": float(td.get("lifesteal", 0.0)),
		"essence_save_pct": float(pmods.get("essence_save_pct", 0.0))
	}


static func weapon_cooldown_frames(rank: int, tier: Dictionary, quality: Dictionary) -> float:
	var rank_factor := 0.92 if rank == 5 else 1.0
	return float(tier.get("cooldown", 45)) * rank_factor * float(quality["cd_mult"])


static func effective_weapon_cooldown(cult: Dictionary, frames: float, stats: Dictionary, path_mods: Dictionary, limit: float = 3.2) -> float:
	var speed := 1.0 + float(stats.get("attack_speed", 0)) / 100.0 + float(path_mods.get("path_aspd_pct", 0.0))
	if float(cult.get("stone_haste_timer", 0.0)) > 0.0:
		speed += 0.25
	if float(cult.get("depleted_timer", 0.0)) > 0.0:
		speed *= 0.45
	return clampf((frames / 60.0) / maxf(0.35, speed), 0.14, limit)


static func weapon_essence_cost(run, slot: int, stats: Dictionary) -> float:
	return calc_weapon_essence_cost(run, run.weapons[slot], float(stats["cooldown_frames"]),
		float(stats["essence_save_pct"]), run.cult)


static func calc_weapon_essence_cost(run, weapon: Dictionary, frames: float, path_discount: float, cultivation: Dictionary) -> float:
	var definition: Dictionary = (run.defs.weapons_by_id as Dictionary).get(str(weapon.get("id", "")), {})
	var cost_weight := float(definition.get("essence_weight", 1.0))
	if bool(definition.get("utility", false)):
		frames = 1.0
		cost_weight = float(definition["cost"]) / 30.0
	else:
		cost_weight *= 0.78
	if bool(run.can_use_lotus_bridge(weapon)):
		cost_weight *= 1.5
	elif bool(cultivation.get("overcast_enabled", false)) and int(run.get_weapon_gu_rank(weapon)) == int(cultivation.get("zhuanshu", 1)) + 1:
		cost_weight *= 2.2
	if int(cultivation.get("gu_feed_due", 0)) > 0:
		cost_weight *= 1.25
	var base := CULT_V2.compute_weapon_essence_cost(cultivation, int(run.get_weapon_gu_rank(weapon)),
		frames, str(weapon.get("path", definition.get("path", "moon"))), cost_weight)
	return base * (1.0 - clampf(path_discount, 0.0, 0.50))
