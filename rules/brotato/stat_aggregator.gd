extends RefCounted

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const SWORDS = preload("res://rules/brotato/sword_gu.gd")
const REFINE = preload("res://rules/brotato/refinement_system.gd")
const DAO_TALENT = preload("res://rules/brotato/dao_talent_tree.gd")
const PASSIVE_CRIT_PATHS: Array[String] = ["sword", "wind", "dark", "shadow", "blade"]


static func compute_stats(run, trait_temp_stats: Dictionary = {}, added_weapon_path: String = "",
		upgrade: Dictionary = {}, ledger = null, preview_soul: Dictionary = {}) -> Dictionary:
	var out := {}
	for s in run.STAT_ORDER:
		out[s] = 0
	out["stat_max_hp"] = 15
	if ledger:
		ledger.record("根基", out)

	var cstats: Dictionary = (run.char_def as Dictionary).get("stats", {})
	for k in cstats.keys():
		out[str(k)] = int(out.get(str(k), 0)) + int(round(float(cstats[k])))
	if ledger:
		ledger.record("蛊师禀赋", out)

	var items: Dictionary = run.items
	for iid in items.keys():
		if bool(run.is_utility_gu(str(iid))):
			continue
		var cnt: int = int(items[iid])
		var item: Dictionary = run.defs.items_by_id.get(iid, {})
		var istats: Dictionary = item.get("stats", {})
		for k in istats.keys():
			out[str(k)] = int(out.get(str(k), 0)) + int(round(float(istats[k]))) * cnt
		if ledger and istats.has(ledger.key):
			ledger.record(str(item.name) + (" ×%d" % cnt if cnt > 1 else ""), out)

	var s_bonus: Dictionary = run.stats_bonus
	for k in s_bonus.keys():
		out[str(k)] = int(out.get(str(k), 0)) + int(s_bonus[k])
	if not upgrade.is_empty():
		var key := str(upgrade["stat"])
		out[key] = int(out[key]) + int(upgrade["value"])
	if ledger:
		ledger.record("本局成长", out)

	var talents: Dictionary = run.dao_talents
	if not talents.is_empty():
		var t_stats := DAO_TALENT.aggregate_stats(talents, run.defs.paths)
		for tk in t_stats.keys():
			out[str(tk)] = int(out.get(str(tk), 0)) + int(t_stats[tk])
		if ledger:
			ledger.record("流派天赋", out)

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
			if ledger and sb.has(ledger.key):
				ledger.record("%s同道 ×%d" % [run.path_name(p), mult * 2], out)

	var cult: Dictionary = run.cult
	# Permanent body cultivation gains survive Gu sale or fusion.
	# Never double-count legacy cult.boar_strength with body_cultivation.white_boar.
	var body_bonuses := body_cultivation_bonuses(cult)
	for bk in body_bonuses.keys():
		out[str(bk)] = int(out.get(str(bk), 0)) + int(body_bonuses[bk])
	if ledger:
		ledger.record("常驻淬体", out)
	if EXTREME.is_active_extreme(cult):
		var prof := EXTREME.get_profile(EXTREME.get_physique_key(cult))
		var sb: Dictionary = prof.get("stat_bonuses", {})
		for sk in sb.keys():
			out[str(sk)] = int(out.get(str(sk), 0)) + int(sb[sk])
		var pmod := EXTREME.get_pressure_modifiers(cult)
		if ledger:
			ledger.record(run.aptitude_label(), out)
		out["stat_percent_damage"] = int(out["stat_percent_damage"]) + int(pmod.get("damage_bonus", 0))
		var hp_pen: float = float(pmod.get("hp_penalty_ratio", 0.0))
		if hp_pen > 0.0:
			out["stat_max_hp"] = maxi(1, int(round(float(out["stat_max_hp"]) * (1.0 - hp_pen))))
		if ledger:
			ledger.record("窍壁压力", out)

	var stat_soul: Dictionary = run.soul if preview_soul.is_empty() else preview_soul
	var s_tier := SOUL.get_tier(float(stat_soul.get("value", 10.0)))
	out["stat_max_hp"] = int(out["stat_max_hp"]) + int(s_tier.get("max_hp", 0))
	out["stat_percent_damage"] = int(out["stat_percent_damage"]) + int(s_tier.get("pct", 0))
	if ledger:
		ledger.record(str(s_tier.name), out)
	if SOUL.is_injured(stat_soul):
		out["stat_percent_damage"] = int(out["stat_percent_damage"]) - SOUL.INJURY_DAMAGE_PENALTY
		if ledger:
			ledger.record("魂魄重伤", out)

	for tk in trait_temp_stats.keys():
		out[str(tk)] = int(out.get(str(tk), 0)) + int(trait_temp_stats[tk])
	if ledger:
		ledger.record("战中临时", out)

	out["stat_luck"] = int(out["stat_luck"]) - int(run.cicada_uses) * int(run.cicada_luck_cost())
	if ledger:
		ledger.record("春秋蝉回溯", out)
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
	var wdef: Dictionary = (run.defs.weapons_by_id as Dictionary).get(str(w.get("id", "")), {})
	var path: String = str(w.get("path", wdef.get("path", "moon")))
	var is_attack := not bool(wdef.get("utility", false))

	# Factor 1: Gu base damage (explicit rank template + canon physical/body scalings only).
	var base_dmg: float = float(td.get("damage", 8))
	var scalings: Array = td.get("scaling", [])
	for pair in scalings:
		if pair is Array and (pair as Array).size() >= 2:
			var skey: String = str(pair[0])
			if skey in ["stat_elemental_damage", "stat_ranged_damage", "stat_engineering", "stat_harvesting", "stat_luck"]:
				continue
			var coef: float = float(pair[1])
			base_dmg += float(st.get(skey, 0)) * coef
	base_dmg = maxf(1.0, base_dmg)

	var rng_px: float = float(td.get("range", 240)) + float(st.get("range", 0)) * 0.55
	var cd_frames := weapon_cooldown_frames(gu_rank, td)
	if wdef.get("kind", "") == "melee":
		rng_px += 9.0

	# Factor 2: Dao marks amplification x cross-path conflict.
	var pmods := DAO_TALENT.aggregate_path_mods(run.dao_talents, path, run.defs.paths)
	var dao_mult_info: Dictionary = run.dao_multiplier_for(path)
	var dao_mult: float = float(dao_mult_info["multiplier"])
	rng_px += float(pmods.get("path_range_add", 0.0))

	var cult: Dictionary = run.cult
	var prof_info := CULT_V2.get_proficiency_info(cult, path)
	var is_crit_path := PASSIVE_CRIT_PATHS.has(path)
	var crit_ch := 0.0
	var flaw_bonus_mult := 0.0
	if is_crit_path:
		crit_ch = float(td.get("crit_chance", 0.05)) + float(st.get("crit_chance", 0)) / 100.0 + float(pmods.get("path_crit_add", 0.0)) + float(prof_info.get("crit", 0.0))
	else:
		# Ordinary Gu deal critical strikes via active flaw windows; legacy crit converts into flaw bonus (capped at x2.0).
		flaw_bonus_mult = clampf(float(st.get("crit_chance", 0)) / 100.0 + float(pmods.get("path_crit_add", 0.0)), 0.0, 0.50)

	# Factor 3: Single additive cultivation status pool (transparent breakdown, zero hidden multipliers).
	var pct_dmg := float(st.get("percent_damage", 0)) / 100.0
	var path_dmg := float(pmods.get("path_dmg_pct", 0.0))
	var p_rank: int = clampi(int(cult.get("zhuanshu", 1)), 1, 5)
	var rank_suppress := 0.0
	if p_rank > gu_rank:
		var per_rank := 0.09 if (cult.get("perks", []) as Array).has("yazhi") else 0.05
		rank_suppress = float(p_rank - gu_rank) * per_rank
	var essence_delta := CULT_V2.combat_essence_power(cult) - 1.0
	var houji_bonus := 0.12 if (CULT_V2.combat_essence_ratio(cult) >= CULT_V2.ESSENCE_RICH_RATIO and (cult.get("perks", []) as Array).has("houji")) else 0.0
	var primary_bonus := 0.12 if (str(cult.get("essence_policy", "balanced")) == "primary_gu" and slot == int(cult.get("primary_weapon_slot", 0))) else 0.0
	var tkey := "slot_%d" % slot
	var injury_pen := -0.15 if int(((run.refinement as Dictionary).get("injured_weapons", {}) as Dictionary).get(tkey, 0)) > 0 else 0.0
	var hunger_pen := -0.15 if bool(run.is_weapon_hungry(slot)) else 0.0
	var status_mod := pct_dmg + path_dmg + rank_suppress + essence_delta + houji_bonus + primary_bonus + injury_pen + hunger_pen
	var status_mult := maxf(0.35, 1.0 + status_mod)

	# Factor 4: Gu-specific passives & migrated path specialties (no quality tier, no hidden slot-sharing penalties).
	var moon_light_mult := 1.20 if (str(w.id) == "weapon_ri_moon_blade" and int(run.items.get("item_ri_little_light_gu", 0)) > 0) else 1.0
	var fire_claw_bonus := 0.0
	var fuel_oil_bonus := 0.0
	var sword_sharpener_bonus := 0.0
	var sword_damage_bonus := 0.0
	if path == "flame":
		fire_claw_bonus = 0.03 * float(clampi(int(run.items.get("item_ri_fire_claw_gu", 0)), 0, 4))
		if int(run.items.get("item_ri_fuel_oil_gu", 0)) > 0:
			fuel_oil_bonus = 0.08
	elif path == "sword":
		if int(run.items.get("item_ri_sword_sharpener", 0)) > 0:
			sword_sharpener_bonus = 0.08
		if is_attack:
			SWORDS.apply_haste(run, str(w.id), pmods)
			sword_damage_bonus = SWORDS.damage_bonus(run)
	var char_path_map: Dictionary = (run.char_def as Dictionary).get("path_damage_bonus", {})
	var char_path_bonus := float(char_path_map.get(path, 0.0))
	var path_passive_add := fire_claw_bonus + fuel_oil_bonus + sword_sharpener_bonus + sword_damage_bonus + char_path_bonus
	var passive_mult := moon_light_mult * (1.0 + path_passive_add)
	var dmg: float = maxf(1.0, base_dmg * dao_mult * status_mult * passive_mult)
	var eff_cd := effective_weapon_cooldown(cult, cd_frames, st, pmods, 24.0 if not is_attack else 3.2)
	return {
		"damage": dmg,
		"base_damage": base_dmg,
		"dao_mult": dao_mult,
		"status_mult": status_mult,
		"passive_mult": passive_mult,
		"passive_breakdown": {
			"moon_light_mult": moon_light_mult,
			"fire_claw_bonus": fire_claw_bonus,
			"fuel_oil_bonus": fuel_oil_bonus,
			"sword_sharpener_bonus": sword_sharpener_bonus,
			"sword_damage_bonus": sword_damage_bonus,
			"char_path_bonus": char_path_bonus,
		},
		"status_breakdown": {
			"percent_damage": pct_dmg,
			"path_dmg_pct": path_dmg,
			"rank_suppress": rank_suppress,
			"essence_delta": essence_delta,
			"houji_bonus": houji_bonus,
			"primary_bonus": primary_bonus,
			"injury_penalty": injury_pen,
			"hunger_penalty": hunger_pen,
		},
		"cooldown": eff_cd,
		"cooldown_frames": cd_frames,
		"range": clampf(rng_px, 68.0, 760.0),
		"crit_chance": clampf(crit_ch, 0.0, 0.95),
		"crit_damage": float(td.get("crit_damage", 1.5)) + float(pmods.get("path_crit_dmg", 0.0)),
		"flaw_bonus_mult": flaw_bonus_mult,
		"piercing": int(td.get("piercing", 0)) + (1 if int(run.path_mastery_level("space")) >= 25 else 0) + int(pmods.get("path_pierce_add", 0)),
		"bounce": int(td.get("bounce", 0)),
		"nb_projectiles": int(td.get("nb_projectiles", 1)) + int(pmods.get("path_proj_add", 0)),
		"spread": float(td.get("spread", 0.15)),
		"projectile_speed": float(td.get("projectile_speed", 1100.0)),
		"knockback": float(td.get("knockback", 3.0)),
		"lifesteal": float(td.get("lifesteal", 0.0)),
		"essence_save_pct": float(pmods.get("essence_save_pct", 0.0))
	}


static func weapon_cooldown_frames(_rank: int, tier: Dictionary) -> float:
	return float(tier.get("cooldown", 45))


static func effective_weapon_cooldown(cult: Dictionary, frames: float, stats: Dictionary, path_mods: Dictionary, limit: float = 3.2) -> float:
	var speed := 1.0 + float(stats.get("attack_speed", 0)) / 100.0 + float(path_mods.get("path_aspd_pct", 0.0))
	if float(cult.get("stone_haste_timer", 0.0)) > 0.0:
		speed += 0.25
	if float(cult.get("depleted_timer", 0.0)) > 0.0:
		speed *= 0.45
	return clampf((frames / 60.0) / maxf(0.35, speed), 0.14, limit)


static func weapon_essence_cost(run, slot: int, stats: Dictionary) -> float:
	return calc_weapon_essence_cost(run, run.weapons[slot], float(stats["cooldown_frames"]),
		float(stats["essence_save_pct"]), run.cult, slot)


static func calc_weapon_essence_cost(run, weapon: Dictionary, frames: float, path_discount: float, cultivation: Dictionary, slot: int = -1) -> float:
	var definition: Dictionary = (run.defs.weapons_by_id as Dictionary).get(str(weapon.get("id", "")), {})
	var cost_weight := float(definition.get("essence_weight", 1.0))
	if bool(definition.get("utility", false)):
		frames = 1.0
		cost_weight = float(definition["cost"]) / 30.0
	else:
		# Compensate for baked 0.68x attack cooldown so per-cast essence matches prior balance.
		cost_weight *= (0.78 / 0.68)
	if bool(run.can_use_lotus_bridge(weapon)):
		cost_weight *= 1.5
	elif bool(cultivation.get("overcast_enabled", false)) and int(run.get_weapon_gu_rank(weapon)) == int(cultivation.get("zhuanshu", 1)) + 1:
		cost_weight *= 2.2
	var hungry := bool(run.is_weapon_hungry(slot)) if slot >= 0 else int(cultivation.get("gu_feed_due", 0)) > 0
	if hungry:
		cost_weight *= 1.25
	if slot >= 0 and bool(run.is_weapon_natal(slot)):
		cost_weight *= 0.85
	elif slot >= 0 and not hungry and bool(((run.refinement as Dictionary).get("nurtured_weapons", {}) as Dictionary).get("slot_%d" % slot, false)):
		cost_weight *= 0.92
	var base := CULT_V2.compute_weapon_essence_cost(cultivation, int(run.get_weapon_gu_rank(weapon)),
		frames, str(weapon.get("path", definition.get("path", "moon"))), cost_weight)
	return base * (1.0 - clampf(path_discount, 0.0, 0.50))


static func body_cultivation_bonuses(cult: Dictionary) -> Dictionary:
	var bc: Dictionary = cult.get("body_cultivation", {}) if cult.get("body_cultivation") is Dictionary else {}
	var white_boar := clampi(maxi(int(cult.get("boar_strength", 0)), int(bc.get("white_boar", 0))), 0, 3)
	var black_boar := clampi(int(bc.get("black_boar", 0)), 0, 3)
	var iron_bone := clampi(int(bc.get("iron_bone", 0)), 0, 1)
	var steel_tendon := clampi(int(bc.get("steel_tendon", 0)), 0, 3)
	var blood_vitality := clampi(int(bc.get("blood_vitality", 0)), 0, 3)
	return {
		"stat_melee_damage": white_boar + black_boar,
		"stat_armor": iron_bone * 2 + steel_tendon,
		"stat_max_hp": blood_vitality * 5,
	}


static func body_cultivation_summary(cult: Dictionary) -> Array:
	var bc: Dictionary = cult.get("body_cultivation", {}) if cult.get("body_cultivation") is Dictionary else {}
	var entries: Array = []
	var white_boar := clampi(maxi(int(cult.get("boar_strength", 0)), int(bc.get("white_boar", 0))), 0, 3)
	if white_boar > 0:
		entries.append({"key": "white_boar", "label": "白豕之力", "level": white_boar, "max": 3, "bonus": "力量+%d" % white_boar})
	var black_boar := clampi(int(bc.get("black_boar", 0)), 0, 3)
	if black_boar > 0:
		entries.append({"key": "black_boar", "label": "黑豕之力", "level": black_boar, "max": 3, "bonus": "力量+%d" % black_boar})
	var iron_bone := clampi(int(bc.get("iron_bone", 0)), 0, 1)
	if iron_bone > 0:
		entries.append({"key": "iron_bone", "label": "铁骨", "level": iron_bone, "max": 1, "bonus": "体魄+%d" % (iron_bone * 2)})
	var steel_tendon := clampi(int(bc.get("steel_tendon", 0)), 0, 3)
	if steel_tendon > 0:
		entries.append({"key": "steel_tendon", "label": "钢筋", "level": steel_tendon, "max": 3, "bonus": "体魄+%d" % steel_tendon})
	var blood_vitality := clampi(int(bc.get("blood_vitality", 0)), 0, 3)
	if blood_vitality > 0:
		entries.append({"key": "blood_vitality", "label": "血肉滋养", "level": blood_vitality, "max": 3, "bonus": "气血+%d" % (blood_vitality * 5)})
	return entries


static func soul_atk_slots(tier_idx: int) -> int:
	if tier_idx >= 5:
		return 4
	if tier_idx >= 3:
		return 3
	if tier_idx >= 1:
		return 2
	return 1


static func four_pillar_summary(run, st: Dictionary) -> Array:
	var cult: Dictionary = run.cult
	var soul: Dictionary = run.soul
	var essence := float(cult.get("zhenyuan", 0.0))
	var cap := maxf(1.0, float(cult.get("zuida_zhenyuan", 440.0)))
	var bc_entries := body_cultivation_summary(cult)
	var bc_text := "无常驻淬体"
	if not bc_entries.is_empty():
		var parts := PackedStringArray()
		for e in bc_entries:
			parts.append("%s %s" % [str(e["label"]), str(e["bonus"])])
		bc_text = " · ".join(parts)

	var s_val := float(soul.get("value", 10.0))
	var s_tier: Dictionary = SOUL.get_tier(s_val)
	var s_idx := int(s_tier.get("index", 0))
	var atk_slots := soul_atk_slots(s_idx)
	var s_inj := float(soul.get("injury", 0.0))
	var s_imp := float(soul.get("impurity", 0.0))

	var main_p := str(cult.get("main_path", ""))
	var luck_val := int(st.get("luck", 0))
	var luck_tier: String = run.luck_tier_label(luck_val)
	var dao_mode_label := "硬核" if str(run.dao_mode) == "hardcore" else "休闲"
	var main_name := "未立道"
	var main_detail := "尚未定主修流派"
	var dao_detail := "气运影响：顽石/商铺/毛民/截杀"
	if not main_p.is_empty():
		var p_info: Dictionary = CULT_V2.get_proficiency_info(cult, main_p)
		var dm: Dictionary = run.dao_multiplier_for(main_p)
		var conf_pct := int(round(float(dm.get("conflict_penalty", 0.0)) * 100.0))
		var conf_str := ("冲突-%d%%" % conf_pct) if conf_pct > 0 else "无冲突"
		main_name = run.path_name(main_p)
		main_detail = "道痕 %d · %s" % [int(run.marks.get(main_p, 0)), str(p_info.get("name", "无"))]
		dao_detail = "本道×%.2f · %s · 气运：顽石/商铺/毛民/截杀" % [float(dm.get("multiplier", 1.0)), conf_str]

	var body_rows := [
		["气血", "%d" % int(st.get("max_hp", 15)), "回复 %+d · 汲血 %d" % [int(st.get("hp_regeneration", 0)), int(st.get("lifesteal", 0))]],
		["体魄 / 力量", "%d / %d" % [int(st.get("armor", 0)), int(st.get("melee_damage", 0))], "身法 %+d%% · 闪避 %d%%" % [int(st.get("speed", 0)), int(st.get("dodge", 0))]],
	]
	var apt_rows := [
		["元海", "%.0f / %.0f" % [essence, cap], run.aptitude_label()],
		["杀伐 / 流速", "%+d%% / %+d%%" % [int(st.get("percent_damage", 0)), int(st.get("attack_speed", 0))], "控距 %+d · 要害/破绽 +%d%%" % [int(st.get("range", 0)), int(st.get("crit_chance", 0))]],
	]
	if EXTREME.is_active_extreme(cult):
		var pr := float(cult.get("yali", 0.0))
		var pt := EXTREME.get_pressure_tier(cult)
		apt_rows.append(["十绝压力", "%.0f / 100" % pr, EXTREME.get_pressure_tier_label(pt)])

	var soul_rows := [
		["底蕴", "%.0f" % s_val, "一心%d用 · 攻%d槽 · 兽%d" % [atk_slots, atk_slots, int(s_tier.get("summon_cap", 1))]],
		["魂伤 / 杂浊", "%.0f%% / %.0f%%" % [s_inj, s_imp], "重伤-15%%" if SOUL.is_injured(soul) else "稳固"],
	]
	var dao_rows := [
		["主修", main_name, main_detail],
		["气运", "%+d · %s" % [luck_val, luck_tier], "%s道途 · 回溯 %d/2" % [dao_mode_label, int(run.cicada_uses)]],
	]

	return [
		{"id": "body", "title": "肉身", "headline": "血 %d · 魄 %d · 力 %d" % [int(st.get("max_hp", 15)), int(st.get("armor", 0)), int(st.get("melee_damage", 0))], "rows": body_rows, "details": bc_text},
		{"id": "aperture", "title": "空窍", "headline": run.essence_stage_label(), "rows": apt_rows, "details": "元海 %.0f / %.0f" % [essence, cap]},
		{"id": "soul", "title": "魂魄", "headline": "%s · 一心%d用" % [str(s_tier.get("name", "常人魂")), atk_slots], "rows": soul_rows, "details": "魂伤 %.0f%% · 杂浊 %.0f%%" % [s_inj, s_imp]},
		{"id": "dao_luck", "title": "道途与气运", "headline": "%s · %s(%+d)" % [main_name, luck_tier, luck_val], "rows": dao_rows, "details": dao_detail},
	]
