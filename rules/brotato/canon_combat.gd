extends RefCounted

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const WEAPON_KM = preload("res://rules/brotato/weapon_and_km.gd")
const SWORDS = preload("res://rules/brotato/sword_gu.gd")
const GU_VFX = preload("res://rules/brotato/gu_vfx_atlas.gd")
const WILD_GU = preload("res://rules/brotato/wild_gu.gd")
const CUSTOM_KM = preload("res://rules/brotato/custom_km_builder.gd")
const GUARD_STAMINA := 15.0
const GUARD_COOLDOWN := 5.5


static func mind_concurrency(run) -> int:
	return CUSTOM_KM.mind_concurrency(run)


static func mind_label(run) -> String:
	var labels: Array[String] = ["一心一用", "一心二用", "一心三用", "一心四用"]
	return labels[clampi(mind_concurrency(run) - 1, 0, 3)]


static func killer_move_channel_duration(run, km: Dictionary) -> float:
	var base := clampf(0.55 + float(km.get("cooldown", 12.0)) * 0.04, 0.75, 1.35)
	var soul_tier := clampi(SOUL.get_tier_index(float(run.soul.get("value", 10.0))), 0, 6)
	var soul_cuts: Array[float] = [0.0, 0.15, 0.25, 0.35, 0.45, 0.55, 0.65]
	var prof_info: Dictionary = CULT_V2.get_proficiency_info(run.cult, str(km.get("path", "moon")))
	var prof_stage := int(prof_info.get("stage_index", 0))
	var prof_cut := minf(0.48, float(prof_stage) * 0.07)
	var dur := base * (1.0 - soul_cuts[soul_tier]) * (1.0 - prof_cut)
	if bool(km.get("is_custom", false)):
		dur *= CUSTOM_KM.channel_time_mult(int(km.get("mastery_casts", 0)))
		dur *= (1.0 + 0.10 * float(int(km.get("cross_path_count", 0))))
	return maxf(0.25, dur)


static func trigger_killer_move(sim, slot_idx: int = -1, aim_world: Vector2 = Vector2.ZERO, show_fail_hint: bool = true) -> bool:
	var ch: Dictionary = sim.km_channel
	if bool(sim.wave_over) or bool(sim.player_dead) or not ch.is_empty():
		return false
	if WILD_GU.refining(sim):
		if show_fail_hint:
			sim._spawn_fail_hint("正在炼化野蛊")
		return false
	var ppos: Vector2 = sim.player_pos
	if aim_world != Vector2.ZERO and aim_world.distance_squared_to(ppos) > 16.0:
		sim.aim_world_pos = aim_world
		sim.manual_aim_active = true
		var aim_dir := ppos.direction_to(aim_world)
		if not aim_dir.is_zero_approx():
			sim.facing_dir = aim_dir
	var run = sim.run
	var kms: Array = run.killer_moves
	if kms.is_empty() or slot_idx >= kms.size():
		if show_fail_hint:
			sim._spawn_fail_hint("未成杀招")
		return false
	if slot_idx >= 0 and slot_idx < kms.size():
		sim.selected_km_idx = slot_idx
	var mom_ratio := clampf(float(sim.gu_momentum) / 100.0, 0.0, 1.0)
	var mom_mult := 1.0 + mom_ratio * 0.60
	if slot_idx >= 0:
		var km: Dictionary = kms[slot_idx]
		if float(run.km_cooldowns.get(str(km["id"]), 0.0)) <= 0.0 and bool(run.can_activate_killer_move(km)):
			if begin_or_cast_km(sim, slot_idx, km, mom_mult, mom_ratio >= 0.90, aim_world):
				return true
			if show_fail_hint:
				sim._spawn_fail_hint("真元不足")
		elif show_fail_hint:
			sim._spawn_fail_hint("冷却中" if float(run.km_cooldowns.get(str(km["id"]), 0.0)) > 0.0 else "修为不足")
		return false
	var start_i := clampi(int(sim.selected_km_idx), 0, kms.size() - 1)
	var saw_cd := false
	var saw_ess := false
	for offset in range(kms.size()):
		var idx: int = (start_i + offset) % kms.size()
		var km: Dictionary = kms[idx]
		if float(run.km_cooldowns.get(str(km["id"]), 0.0)) <= 0.0 and bool(run.can_activate_killer_move(km)):
			if begin_or_cast_km(sim, idx, km, mom_mult, mom_ratio >= 0.90, aim_world):
				sim.selected_km_idx = idx
				return true
			saw_ess = true
		elif float(run.km_cooldowns.get(str(km["id"]), 0.0)) > 0.0:
			saw_cd = true
	if show_fail_hint:
		sim._spawn_fail_hint("真元不足" if saw_ess else ("冷却中" if saw_cd else "修为不足"))
	return false


static func begin_or_cast_km(sim, slot_idx: int, km: Dictionary, mom_mult: float, mom_high: bool, aim_world: Vector2) -> bool:
	var run = sim.run
	var ppos: Vector2 = sim.player_pos
	if not bool(sim.km_channel_enabled):
		if bool(WEAPON_KM.cast_killer_move(sim, km, mom_mult).get("ok", false)):
			if mom_high:
				sim._spawn_float(ppos + Vector2(0, -48), "蛊意成招!", Color("ffd86b"))
			sim.gu_momentum = 0.0
			return true
		return false
	var cost: float = WEAPON_KM.killer_move_cost(run.cult, km)
	if not bool(sim.can_spend_essence(cost)):
		return false
	var dur := killer_move_channel_duration(run, km)
	var kpath := str(km.get("path", "moon"))
	sim.km_channel = {
		"km": km,
		"cost": cost,
		"slot": slot_idx,
		"elapsed": 0.0,
		"duration": dur,
		"aim": aim_world if aim_world != Vector2.ZERO else (sim.aim_world_pos if sim.manual_aim_active else Vector2.ZERO),
		"mom_mult": mom_mult,
		"mom_was_high": mom_high,
		"poise": (1 if mind_concurrency(run) >= 4 else 0) + (1 if bool(km.get("has_guard", false)) else 0)
	}
	sim.selected_km_idx = slot_idx
	sim._spawn_ring(ppos, 46.0, run.path_color(kpath), 0.35)
	return true


static func channel_stage(sim) -> int:
	var parts: Array = sim.km_channel.get("km", {}).get("required_gu", [])
	var count := maxi(1, parts.size())
	return mini(count - 1, int(sim.km_channel_progress() * count))


static func backlash_ratio(sim) -> float:
	var count := maxi(1, sim.km_channel.km.get("required_gu", []).size())
	return 0.20 + 0.40 * float(channel_stage(sim)) / float(maxi(1, count - 1))


static func tick_km_channel(sim, dt: float) -> void:
	var active_ch: Dictionary = sim.km_channel
	if active_ch.is_empty():
		return
	var previous := channel_stage(sim)
	var next_t := float(active_ch["elapsed"]) + dt
	active_ch["elapsed"] = next_t
	if next_t < float(active_ch["duration"]):
		if channel_stage(sim) != previous:
			sim._spawn_ring(sim.player_pos, 44.0 - 9.0 * channel_stage(sim), sim.run.path_color(active_ch.km.path), 0.18)
		return
	var km: Dictionary = active_ch["km"]
	if not sim.run.can_activate_killer_move(km):
		sim.km_channel.clear()
		sim._spawn_fail_hint("蛊虫无法催动 · 散招")
		return
	var ch := active_ch.duplicate()
	sim.km_channel.clear()
	var aim: Vector2 = ch.get("aim", Vector2.ZERO)
	var live_aim: Vector2 = sim.aim_world_pos
	var was_manual: bool = sim.manual_aim_active
	sim.manual_aim_active = aim != Vector2.ZERO
	sim.aim_world_pos = aim
	var result := WEAPON_KM.cast_killer_move(sim, km, float(ch.get("mom_mult", 1.0)), float(ch.get("cost", -1.0)))
	sim.manual_aim_active = was_manual
	sim.aim_world_pos = live_aim
	if bool(result.get("ok", false)):
		if bool(ch.get("mom_was_high", false)):
			sim._spawn_float((sim.player_pos as Vector2) + Vector2(0, -48), "蛊意成招!", Color("ffd86b"))
		sim.gu_momentum = 0.0
	else:
		sim._spawn_fail_hint("真元不足 · 散招")


static func trigger_km_backlash(sim) -> void:
	var active_ch: Dictionary = sim.km_channel
	if active_ch.is_empty():
		return
	var ppos: Vector2 = sim.player_pos
	if int(active_ch.get("poise", 0)) > 0:
		active_ch["poise"] = int(active_ch["poise"]) - 1
		sim._spawn_float(ppos + Vector2(0, -48), "心神稳招!", Color("f3d7a1"))
		return
	var loss_ratio := backlash_ratio(sim)
	var ch := active_ch.duplicate()
	sim.km_channel.clear()
	sim.km_backlash_count = int(sim.km_backlash_count) + 1
	var run = sim.run
	var km: Dictionary = ch["km"]
	var kid := str(km["id"])
	var km_cost: float = float(ch.cost) if ch.has("cost") else WEAPON_KM.killer_move_cost(run.cult, km)
	CULT_V2.spend_essence_pools(run.cult, km_cost * loss_ratio, true)
	run.km_cooldowns[kid] = maxf(2.0, float(km.get("cooldown", 12.0)) * 0.50)
	var back_dmg := maxi(2, ceili(float(sim.cached_stats["max_hp"]) * 0.14))
	sim.hp = float(sim.hp) - float(back_dmg)
	SOUL.add_injury(run.soul, 12.0)
	sim.add_screen_feel(0.04, 11.0)
	sim._spawn_ring(ppos, 68.0, Color("ff5c5c"), 0.36)
	sim._spawn_float(ppos + Vector2(0, -52), "杀招反噬 -%d!" % back_dmg, Color("ff5c5c"), true)
	sim.banner_text = "杀招反噬 · 散去本招 %d%% 真元 · 魂伤 +12" % roundi(loss_ratio * 100.0)
	sim.banner_timer = 1.8
	if float(sim.hp) <= 0.0:
		sim._resolve_player_death()


static func apply_overcast_backlash(sim, slot: int) -> void:
	var run = sim.run
	var cult: Dictionary = run.cult
	var base_p := 0.42 if CULT_V2.combat_essence_ratio(cult) < 0.40 else 0.24
	var resist := float(SOUL.get_tier(float(run.soul.get("value", 10.0))).get("resist", 0.0))
	var prob := base_p * (1.0 - resist * 0.35)
	if run.rng.randf() >= prob:
		return
	sim.overcast_backlash_count = int(sim.overcast_backlash_count) + 1
	var gu_rank: int = int(run.get_weapon_gu_rank(run.weapons[slot]))
	var back_dmg: int = 2 + gu_rank
	sim.hp = float(sim.hp) - float(back_dmg)
	SOUL.add_injury(run.soul, 6.0)
	if EXTREME.is_active_extreme(cult):
		cult["yali"] = minf(100.0, float(cult.get("yali", 0.0)) + 4.0 * EXTREME.get_pressure_rate_mult(cult))
	var ppos: Vector2 = sim.player_pos
	sim.add_screen_feel(0.032, 8.5)
	sim._spawn_ring(ppos, 56.0, Color("e86b52"), 0.32)
	sim._spawn_float(ppos + Vector2(0, -48), "越阶反噬 -%d!" % back_dmg, Color("ff785c"), true)
	sim.banner_text = "越阶强催 · 空窍反震！"
	sim.banner_timer = 1.5
	if float(sim.hp) <= 0.0:
		sim._resolve_player_death()


static func try_stamina_brawl(sim, aim_dir: Vector2) -> bool:
	if bool(sim.wave_over) or bool(sim.player_dead) or float(sim.brawl_cd) > 0.0 or float(sim.stamina) < 12.0:
		return false
	var dir := aim_dir.normalized() if aim_dir.length_squared() > 0.01 else (sim.facing_dir as Vector2).normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2.RIGHT
	sim.stamina = maxf(0.0, float(sim.stamina) - 12.0)
	sim.brawl_cd = 0.42
	sim._stamina_recovery_wait = 0.80
	sim.facing_dir = dir
	var run = sim.run
	var ppos: Vector2 = sim.player_pos
	var soul_idx: int = SOUL.get_tier_index(float(run.soul.get("value", 10.0)))
	var dmg := 8.0 + float(sim.cached_stats["max_hp"]) * 0.35 + maxf(0.0, float(sim.cached_stats.get("melee_damage", 0))) * 1.2 + float(soul_idx) * 3.0
	var hits: int = sim._spawn_slash_arc(ppos, dir, 96.0, dmg, Color("e6c88a"), "strength", "", {"knockback": 220.0})
	for e in sim.enemies:
		var delta: Vector2 = (e["pos"] as Vector2) - ppos
		if delta.length() <= 96.0 + float(e["radius"]) and delta.normalized().dot(dir) >= 0.25:
			e["kb_vel"] = (e.get("kb_vel", Vector2.ZERO) as Vector2) + dir * 240.0
	if hits > 0:
		sim.brawl_hits = int(sim.brawl_hits) + 1
		var cap: float = float(run.cult.get("zuida_zhenyuan", 440.0))
		var gain := minf(5.0, cap - float(run.cult.get("zhenyuan", 0.0)))
		run.cult["zhenyuan"] += gain
		sim._spawn_float(ppos + Vector2(0, -36), "气力搏杀 +%d元" % floori(gain) if gain >= 1.0 else "气力搏杀", Color("e6c88a"))
	else:
		sim._spawn_float(ppos + Vector2(0, -36), "气力搏杀", Color("e6c88a"))
	sim.weapon_cast.emit("strength", true)
	return true


static func base_guard_ready(sim) -> bool:
	return float(sim.base_guard_cd) <= 0.0 and float(sim.stamina) >= GUARD_STAMINA


static func trigger_defense_gu(sim) -> bool:
	if bool(sim.wave_over) or bool(sim.player_dead):
		return false
	if bool(sim._trigger_equipped_utility("defense")):
		return true
	if not base_guard_ready(sim):
		sim._spawn_fail_hint("冷却中" if float(sim.base_guard_cd) > 0.0 else "气力不足")
		return false
	sim.stamina = maxf(0.0, float(sim.stamina) - GUARD_STAMINA)
	sim._stamina_recovery_wait = 0.80
	sim.base_guard_cd = GUARD_COOLDOWN
	sim.utility_guard_until = float(sim.elapsed) + 1.25
	sim.utility_guard_ratio = 0.35
	sim.utility_guard_rear_only = false
	var ppos: Vector2 = sim.player_pos
	sim._clear_enemy_bullets(ppos, 110.0)
	sim._spawn_ring(ppos, 72.0, Color("8cd8f5"), 0.32)
	sim._spawn_float(ppos + Vector2(24, -72), "气力护体", Color("a8e2ff"))
	sim.weapon_cast.emit(str(sim.run.cult.get("main_path", "moon")), false)
	return true


static func trigger_right_skill(sim, aim_world: Vector2 = Vector2.ZERO) -> bool:
	if bool(sim.wave_over) or bool(sim.player_dead):
		return false
	if sim.is_channeling_km() or WILD_GU.refining(sim):
		sim._spawn_fail_hint("心神已占用")
		return false
	var run = sim.run
	# 优先联动正式杀招系统
	if not (run.killer_moves as Array).is_empty() and trigger_killer_move(sim, -1, aim_world, false):
		return true
	if float(sim.right_skill_cd) > 0.0:
		sim._spawn_fail_hint("冷却中")
		return false
	var atk_slot: int = int(run.find_role_slot("attack"))
	if atk_slot < 0 or not bool(run.can_activate_weapon(atk_slot)):
		sim._spawn_fail_hint("修为不足" if atk_slot >= 0 else "未装攻蛊")
		return false
	var w: Dictionary = run.weapons[atk_slot]
	var wid := str(w["id"])
	var wdef: Dictionary = run.defs.weapons_by_id.get(wid, {})
	var ws: Dictionary = run.effective_weapon_stats(atk_slot, sim.cached_stats)
	var path := str(w.get("path", wdef.get("path", "moon")))
	var sword_target := {}
	if wid in [SWORDS.SWORD, SWORDS.FLYING]:
		SWORDS.sync_slots(sim)
		if SWORDS.busy(sim, atk_slot):
			sim._spawn_fail_hint("歇剑中" if SWORDS.resting(sim, atk_slot) else "飞剑未归")
			return false
		sword_target = SWORDS.target_for(sim, ws.range, aim_world if aim_world != Vector2.ZERO else sim.aim_world_pos)
		if sword_target.is_empty():
			sim._spawn_fail_hint("剑程内无目标")
			return false
	var ess_cost: float = float(run.weapon_essence_cost(atk_slot, ws)) * 1.4
	if not bool(sim._spend_essence(ess_cost, path)):
		sim._spawn_fail_hint("真元不足")
		return false
	var ppos: Vector2 = sim.player_pos
	var facing: Vector2 = sim.facing_dir
	var aim_pos: Vector2 = sim.aim_world_pos
	var target_pt := aim_world if (aim_world != Vector2.ZERO and aim_world.distance_squared_to(ppos) > 16.0) else (aim_pos if aim_pos != Vector2.ZERO else (ppos + facing * 220.0))
	if not sword_target.is_empty():
		target_pt = sword_target.pos
	var dir := ppos.direction_to(target_pt)
	if dir.is_zero_approx():
		dir = facing if not facing.is_zero_approx() else Vector2.RIGHT
	sim.facing_dir = dir
	var mom_ratio := clampf(float(sim.gu_momentum) / 100.0, 0.0, 1.0)
	var dmg_mult := 1.0 + mom_ratio * 0.80
	var active_atk := 0
	for s in run.find_role_slots("attack"):
		if bool(run.can_activate_weapon(int(s))):
			active_atk += 1
	var dmg := float(ws["damage"]) * dmg_mult * (1.0 + 0.15 * float(maxi(0, active_atk - 1)))
	var col: Color = run.path_color(path)
	var melee := str(wdef.get("kind", "ranged")) == "melee" or wid in WEAPON_KM.CENTERED_SLASH_WEAPONS
	var vfx_spec: Dictionary = GU_VFX.resolve_weapon(wid, path, str(wdef.get("kind", "ranged")))
	if wid in [SWORDS.SWORD, SWORDS.FLYING, SWORDS.BLADE]:
		var opts := WEAPON_KM._wopts(ws)
		opts.gu_id = wid
		opts.rank = run.get_weapon_gu_rank(w)
		if wid == SWORDS.BLADE:
			SWORDS.sweep(sim, float(ws.range) * 1.45, dmg * 1.55, opts, mom_ratio >= 0.60)
		else:
			SWORDS.launch(sim, atk_slot, sword_target, ws, dmg * 1.85, opts)
	elif wid in ["weapon_ri_moon_blade", "weapon_ri_moon_radiance"]:
		WEAPON_KM.moon_volley(sim, w, ws, dir, dmg, mom_ratio >= 0.60)
	elif wid == "weapon_ri_ice_blade":
		melee = true
		var radius := float(ws.range) * (1.65 if mom_ratio >= 0.60 else 1.35)
		sim._pulse_aoe(ppos, radius, dmg * 1.65, Color("7ce8ff"), path, 120.0, 0.45, 1.6,
			GU_VFX.ICE_BLADE_SWEEP, {"gu_id": wid, "rank": run.get_weapon_gu_rank(w)},
			{"source": sim.weapon_world_pos(atk_slot), "angle": dir.angle()})
	elif wid == "weapon_ri_white_boar_gu":
		var opts := WEAPON_KM._wopts(ws)
		opts.gu_id = wid
		opts.rank = run.get_weapon_gu_rank(w)
		WEAPON_KM.boar_strike(sim, dir, float(ws.range) * 1.35, dmg * 1.10, opts, mom_ratio >= 0.60)
	elif melee:
		var reach := maxf(165.0, float(ws["range"]) * 1.45)
		sim._pulse_aoe(ppos + dir * (reach * 0.48), reach * 0.72, dmg * 1.35, col, path, 220.0, 0.0, 0.0, str(vfx_spec["tex"]))
		sim._spawn_ring(ppos + dir * 32.0, reach * 0.85, col, 0.30, GU_VFX.resolve_path_ring(path))
	else:
		var count := 5 if mom_ratio >= 0.6 else 3
		var spd := float(ws["projectile_speed"]) * 1.25
		var rng_px := maxf(360.0, float(ws["range"]) * 1.2)
		var pierce := maxi(1, int(ws["piercing"]) + 1)
		for k in range(count):
			var off := (float(k) - float(count - 1) * 0.5) * 0.11
			sim._fire_single_proj(ppos + dir * 24.0, dir.rotated(off), spd, dmg * 0.78, rng_px,
				pierce, col, path, 0.0, int(ws["bounce"]), 0.0, str(vfx_spec["tex"]), false, 150.0, float(vfx_spec["size"]) * 0.92, "",
				{"crit_chance": float(ws["crit_chance"]), "crit_damage": float(ws["crit_damage"])})
	var cd_max := clampf(4.5 / maxf(0.6, 1.0 + float(sim.cached_stats.get("attack_speed", 0)) * 0.008), 2.2, 5.2)
	sim.right_skill_cd_max = cd_max
	sim.right_skill_cd = cd_max
	if float(sim.gu_momentum) >= 90.0:
		sim.add_screen_feel(0.036, 7.5)
		sim._spawn_float(ppos + Vector2(0, -48), "蛊意成招!", Color("ffd86b"))
	else:
		sim.add_screen_feel(0.015, 3.8)
	sim.gu_momentum = 0.0
	sim.weapon_cast.emit(path, melee)
	if bool(run.is_weapon_overcast(atk_slot)):
		apply_overcast_backlash(sim, atk_slot)
	return true


static func trigger_divine_skill(sim, slot_idx: int = -1) -> bool:
	if bool(sim.wave_over) or bool(sim.player_dead):
		return false
	if slot_idx >= 0:
		return trigger_killer_move(sim, slot_idx)
	if float(sim.divine_charge) < 100.0:
		sim._spawn_fail_hint("元潮未满")
		return false
	sim.divine_charge = 0.0
	var run = sim.run
	var ppos: Vector2 = sim.player_pos
	var main_p := str(run.cult.get("main_path", "moon"))
	var col: Color = run.path_color(main_p)
	var base := (38.0 + float(run.wave) * 6.0) * float(run.dao_multiplier_for(main_p).get("multiplier", 1.0)) + float(sim.cached_stats.get("elemental_damage", 0)) * 1.4
	base *= maxf(0.5, 1.0 + float(sim.cached_stats.get("percent_damage", 0)) / 100.0)
	sim._pulse_aoe(ppos, 320.0, base, col, main_p, 240.0, 0.0, 0.0, GU_VFX.resolve_path_ring(main_p))
	sim._clear_enemy_bullets(ppos, 300.0)
	var refunded := false
	for kid_key in run.km_cooldowns.keys():
		var left := float(run.km_cooldowns[kid_key])
		if left > 0.0:
			run.km_cooldowns[kid_key] = left * 0.65
			refunded = true
	sim.add_screen_feel(0.055, 9.5)
	sim.banner_text = "元海潮涌 · 杀招回转！" if refunded else "元海潮涌！"
	sim.banner_timer = 1.6
	sim.weapon_cast.emit(main_p, false)
	return true
