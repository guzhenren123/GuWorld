extends RefCounted

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const DAO = preload("res://rules/brotato/dao_traits.gd")
const GU_VFX = preload("res://rules/brotato/gu_vfx_atlas.gd")
const TEN_PATHS = preload("res://rules/brotato/ten_path_combat.gd")
const CUSTOM_KM = preload("res://rules/brotato/custom_km_builder.gd")
const WOVEN = preload("res://rules/brotato/woven_combat.gd")
const SWORDS = preload("res://rules/brotato/sword_gu.gd")
const KILLER_HIT := {"killer_move": true}
const WATER_DRAGON_SWEEP_OFFSET := 0.28
const CENTERED_SLASH_WEAPONS := [
	"weapon_ri_three_claw_water_dragon", "weapon_ri_time_instant", "weapon_ri_transformation_tiger",
]


static func melee_reach(sim, id: String, slot: int, reach: float) -> float:
	if id == "weapon_ri_transformation_tiger" and int(sim.weapon_runtime.get("tiger_%d" % slot, 0)) == 2:
		return reach * 1.15
	return reach


static func _burn_bonus_from_items(items: Dictionary) -> float:
	return float(int(items.get("item_ri_fuel_oil_gu", 0))) * 2.0 + float(int(items.get("item_ri_fire_claw_gu", 0))) * 1.0


static func _wopts(ws: Dictionary) -> Dictionary:
	return {
		"crit_chance": float(ws.get("crit_chance", 0.0)),
		"crit_damage": float(ws.get("crit_damage", 1.5)),
		"flaw_bonus_mult": float(ws.get("flaw_bonus_mult", 0.0)),
		"lifesteal": float(ws.get("lifesteal", 0.0)),
		"knockback": float(ws.get("knockback", 3.0))
	}


static func _kb_px(ws: Dictionary, base_min: float = 95.0) -> float:
	return clampf(base_min + float(ws.get("knockback", 3.0)) * 22.0, 70.0, 320.0)


static func tick_items_and_allies(sim: Object, dt: float) -> void:
	SWORDS.tick(sim, dt)
	var run: Object = sim.run
	var ppos: Vector2 = sim.player_pos
	var rt: Dictionary = sim.item_runtime
	var items: Dictionary = run.items
	var st: Dictionary = sim.cached_stats

	# 3. 暗影球 (Shadow Orb: 2 orbiting orbs firing beams every 0.85s)
	if not sim.hold_gu_fire and int(items.get("item_ri_shadow_orb_gu", 0)) > 0:
		rt["so_t"] = float(rt.get("so_t", 0.0)) + dt
		if float(rt["so_t"]) >= 0.85:
			rt["so_t"] = 0.0
			for orb_i in range(2):
				var orb_p: Vector2 = ppos + Vector2.RIGHT.rotated(sim.elapsed * 2.5 + PI * float(orb_i)) * 74.0
				var tgt: Dictionary = sim._nearest_enemy(orb_p, 280.0)
				if not tgt.is_empty():
					var d_mult := float(run.dao_multiplier_for("dark").get("multiplier", 1.0)) * maxf(0.5, 1.0 + float(st.get("percent_damage", 0)) / 100.0)
					sim._spawn_slash_ray(orb_p, tgt["pos"], Color("9970e0"), 12.0 * d_mult + float(st.get("elemental_damage", 0)) * 0.75, "dark")

	# 4. 寒髓蛊 (Cold Marrow darts with predictive lead)
	if not sim.hold_gu_fire and int(items.get("item_ri_cold_marrow_gu", 0)) > 0:
		rt["cm_t"] = float(rt.get("cm_t", 0.0)) + dt
		if float(rt["cm_t"]) >= 2.2:
			rt["cm_t"] = 0.0
			var tgt: Dictionary = sim._nearest_enemy(ppos, 320.0)
			if not tgt.is_empty():
				var cpt: Vector2 = sim.predict_target_pos(ppos, tgt, 900.0)
				var i_mult := float(run.dao_multiplier_for("ice").get("multiplier", 1.0)) * maxf(0.5, 1.0 + float(st.get("percent_damage", 0)) / 100.0)
				sim._fire_single_proj(ppos, ppos.direction_to(cpt), 900.0, 14.0 * i_mult + float(st.get("elemental_damage", 0)) * 0.8, 360.0, 0, Color("7ee0ff"), "ice", 2.0, 0, 0.0, "res://art/mod/vfx/vfx_cold_marrow_dart.png")

	# 5. 自力更生蛊 (emergency heal below 55% HP) & 苦力蛊 (wound melee boost)
	if int(items.get("item_ri_self_reliance_gu", 0)) > 0:
		rt["sr_cd"] = maxf(0.0, float(rt.get("sr_cd", 0.0)) - dt)
		var max_hp: float = float(st.get("max_hp", 15))
		if float(rt["sr_cd"]) <= 0.0 and sim.hp < max_hp * 0.55 and sim.can_spend_essence(70.0) and sim._spend_essence(60.0, "strength"):
			sim._heal_player(clampi(roundi(max_hp * 0.18), 3, 8))
			rt["sr_cd"] = 9.0
			sim._spawn_ring(ppos, 48.0, Color("f0a060"), 0.45)

	if int(items.get("item_ri_bitter_strength_gu", 0)) > 0:
		var max_hp: float = float(st.get("max_hp", 15))
		var miss_pct: float = clampf((max_hp - sim.hp) / maxf(1.0, max_hp), 0.0, 1.0)
		var bonus_m := mini(12, int(round(miss_pct * 16.0)))
		if bonus_m > 0:
			sim.trait_temp_stats["stat_melee_damage"] = int(sim.trait_temp_stats.get("stat_melee_damage", 0)) + bonus_m

	# 6. 魂兽令 (Soul Beast Command: summon up to soul.summon_cap spirits!) & 魂灯蛊 (heal allies + soul spark)
	if int(items.get("item_ri_soul_beast_command_gu_proto", 0)) > 0:
		var sc: Dictionary = SOUL.get_tier(float(run.soul.get("value", 10.0)))
		var cap: int = int(sc.get("summon_cap", 1))
		var sb_count := 0
		for a in sim.allies:
			if str(a.get("kind", "")) == "soul_beast":
				sb_count += 1
		rt["sb_spawn"] = float(rt.get("sb_spawn", 0.0)) + dt
		if sb_count < cap and float(rt["sb_spawn"]) >= 3.2:
			rt["sb_spawn"] = 0.0
			sim.allies.append({
				"kind": "soul_beast",
				"name": "魂兽灵影",
				"icon": "res://art/mod/vfx/soul_beast_effect.png",
				"pos": ppos + Vector2.RIGHT.rotated(run.rng.randf() * TAU) * 60.0,
				"left": 14.0,
				"atk_cd": 0.4,
				"dmg": (14.0 + float(sc.get("index", 0)) * 5.0) * float(run.dao_multiplier_for("soul").get("multiplier", 1.0)) * maxf(0.5, 1.0 + float(st.get("percent_damage", 0)) / 100.0) + float(st.get("elemental_damage", 0)) * 0.7
			})

	if int(items.get("item_ri_soul_lamp_gu", 0)) > 0:
		rt["sl_t"] = float(rt.get("sl_t", 0.0)) + dt
		if float(rt["sl_t"]) >= 1.0:
			rt["sl_t"] = 0.0
			for a in sim.allies:
				a["left"] = float(a.get("left", 5.0)) + 0.5
			var tgt: Dictionary = sim._nearest_enemy(ppos, 220.0)
			if not tgt.is_empty():
				var s_mult := float(run.dao_multiplier_for("soul").get("multiplier", 1.0)) * maxf(0.5, 1.0 + float(st.get("percent_damage", 0)) / 100.0)
				sim._damage_enemy(tgt, 10.0 * s_mult + float(st.get("elemental_damage", 0)) * 0.5, false, true, "soul")

	# 7. Tick all active allies & strength phantoms & twin fire dragons & enslaved wolves
	for i in range(sim.allies.size() - 1, -1, -1):
		var ally: Dictionary = sim.allies[i]
		ally["left"] = float(ally["left"]) - dt
		if float(ally["left"]) <= 0.0:
			sim.allies.remove_at(i)
			continue
		ally["atk_cd"] = maxf(0.0, float(ally.get("atk_cd", 0.0)) - dt)
		var akind: String = str(ally.get("kind", "phantom"))
		var search_r := 440.0 if akind == "wolf" or akind == "fire_dragon" else 380.0
		var tgt: Dictionary = sim._nearest_enemy(ally["pos"], search_r)
		var move_spd := 340.0 if akind == "wolf" else (270.0 if akind == "fire_dragon" else 225.0)
		if not tgt.is_empty():
			var dir: Vector2 = (ally["pos"] as Vector2).direction_to(tgt["pos"])
			ally["pos"] = (ally["pos"] as Vector2) + dir * move_spd * dt
			var hit_r := float(tgt.get("radius", 20.0)) + 20.0
			if (ally["pos"] as Vector2).distance_to(tgt["pos"]) <= hit_r and float(ally["atk_cd"]) <= 0.0:
				var source: Dictionary = ally.get("source", {})
				if akind == "fire_dragon":
					ally["atk_cd"] = 0.34
					var burn_dps := maxf(3.0, float(ally.get("dmg", 16.0)) * 0.25 + _burn_bonus_from_items(items))
					sim.apply_burn(tgt, 2.4, burn_dps)
					sim._damage_enemy(tgt, float(ally.get("dmg", 16.0)), false, true, "flame",
						0.0, 0.0, ally["pos"], 0.0, source)
				else:
					ally["atk_cd"] = 0.55 if akind == "wolf" else 0.72
					var apath := "soul" if akind == "soul_beast" else ("strength" if akind == "phantom" else "enslavement")
					sim._damage_enemy(tgt, float(ally.get("dmg", 15.0)), false, true, apath,
						0.0, 0.0, ally["pos"], 0.0, source)
					if int(run.items.get("item_ri_strength_qi_gu", 0)) > 0 and akind == "phantom" and float(rt.get("sq_cd", 0.0)) <= 0.0:
						var cost := float(run.cult.get("zuida_zhenyuan", 400.0)) * 0.05
						if not sim.hold_gu_fire and sim.can_spend_essence(cost + 12.0) and sim._spend_essence(cost, "qi"):
							rt["sq_cd"] = 4.0
							sim._pulse_aoe(ally["pos"], 125.0, float(ally.get("dmg", 15.0)) * 1.6, Color("ffad66"), "strength", 130.0)
		else:
			var anchor: Vector2 = ally.get("anchor", ppos)
			var home: Vector2 = anchor + Vector2.RIGHT.rotated(sim.elapsed * 2.1 + float(i) * 1.4) * (92.0 if akind == "fire_dragon" else 65.0)
			ally["pos"] = (ally["pos"] as Vector2).move_toward(home, move_spd * 0.85 * dt)
	rt["sq_cd"] = maxf(0.0, float(rt.get("sq_cd", 0.0)) - dt)


static func train_boar_strength(sim) -> void:
	var cult: Dictionary = sim.run.cult
	var bc: Dictionary = cult.get("body_cultivation", {}) if cult.get("body_cultivation") is Dictionary else {}
	var strength := maxi(int(cult.get("boar_strength", 0)), int(bc.get("white_boar", 0)))
	var hits := int(sim.weapon_runtime.get("boar_training", 0))
	var need_hits := 3 if EXTREME.get_physique_key(cult) == "dali_zhenwu" else 6
	if strength >= 3 or hits >= need_hits:
		return
	sim.weapon_runtime["boar_training"] = hits + 1
	if hits + 1 == need_hits:
		var next_val := strength + 1
		cult["boar_strength"] = next_val
		bc["white_boar"] = next_val
		cult["body_cultivation"] = bc
		var label := "一猪之力已成" if strength == 2 else "白豕淬体 %d/3" % next_val
		sim.run.add_log(label + " · 本局肉身力量 +1")
		sim._spawn_float(sim.player_pos + Vector2(0, -54), label + " · 力量 +1", Color("ffce8e"), true)


static func boar_strike(sim, dir: Vector2, reach: float, damage: float, opts: Dictionary, empowered := false) -> void:
	var color := Color("ffae6e")
	var all_out: bool = int(sim.run.items.get("item_ri_all_out_effort_gu_proto", 0)) > 0
	var hits: int = sim._spawn_slash_arc(sim.player_pos, dir, reach, damage * 1.22, color, "strength", "", opts)
	if hits > 0:
		train_boar_strength(sim)
	var strike := int(sim.weapon_runtime.get("boar_strikes", 0)) + 1
	sim.weapon_runtime.boar_strikes = strike
	if all_out or empowered or strike % 2 == 0:
		var mult := 0.95 if all_out else 0.84
		sim._fire_single_proj(sim.player_pos, dir, 720.0, damage * mult, reach * 1.45, 3 if all_out else 2,
			color, "strength", 0.0, 0, 0.0, "res://art/mod/vfx/boar_phantom.png", false, _kb_px(opts, 165.0), 112.0, "", opts)


static func fire_moon_cut(sim, cut: Dictionary) -> void:
	var origin: Vector2 = sim.player_pos + cut.dir * 16.0
	sim._fire_single_proj(origin, cut.dir, cut.speed, cut.dmg, cut.reach, cut.pierce, cut.color,
		"moon", 0.0, cut.bounce, 0.0, cut.tex, false, 115.0, cut.size, "", cut.wopts)


static func moon_volley(sim, weapon: Dictionary, ws: Dictionary, dir: Vector2, damage: float, empowered: bool) -> void:
	var opts := _wopts(ws)
	opts["gu_id"] = weapon.id
	opts["rank"] = sim.run.get_weapon_gu_rank(weapon)
	var bright: bool = weapon.id == "weapon_ri_moon_radiance"
	var cut := {"kind": "moon_followup", "dir": dir, "speed": ws.projectile_speed,
		"dmg": damage * 1.18, "reach": ws.range, "pierce": ws.piercing, "bounce": ws.bounce,
		"color": sim.run.path_color("moon"), "wopts": opts, "size": 84.0 if bright else 74.0,
		"tex": "res://art/mod/vfx/moon_radiance_projectile.png" if bright else "res://art/mod/vfx/moon_blade_projectile.png"}
	fire_moon_cut(sim, cut)
	for i in (2 if empowered else 1):
		var follow := cut.duplicate()
		follow.left = 0.11 * (i + 1)
		sim.queue_delayed_effect(follow)


static func fire_weapon(sim: Object, slot: int, w_entry: Dictionary, ws: Dictionary, target: Dictionary) -> void:
	var wid: String = str(w_entry["id"])
	var wd: Dictionary = sim.run.defs.weapons_by_id.get(wid, {})
	if bool(wd.get("utility", false)):
		return
	if wid in [SWORDS.SWORD, SWORDS.FLYING]:
		if not is_same(sim.sword_owners.get(slot), w_entry):
			SWORDS.sync_slots(sim)
		if wid == SWORDS.FLYING and (target.is_empty() or SWORDS.busy(sim, slot)):
			return
		sim.sword_owners[slot] = w_entry
	var path: String = str(w_entry.get("path", wd.get("path", "moon")))
	var ppos: Vector2 = sim.player_pos
	var w_orb: Vector2 = sim.weapon_world_pos(slot)
	var raw_tpos: Vector2 = target["pos"]
	var tpos: Vector2 = target.get("aim_pos", raw_tpos)
	var melee_dir: Vector2 = (raw_tpos - ppos).normalized() if raw_tpos != ppos else sim.facing_dir
	var aim_dir: Vector2 = (tpos - w_orb).normalized() if tpos != w_orb else melee_dir
	var base_dmg: float = float(ws["damage"])
	var rng_px: float = float(ws["range"])
	var rt: Dictionary = sim.weapon_runtime
	var col: Color = sim.run.path_color(path)
	var wopts := _wopts(ws)
	wopts["rank"] = sim.run.get_weapon_gu_rank(w_entry)
	wopts["gu_id"] = wid
	var kb_px := _kb_px(ws)
	var wtier: int = int(w_entry.get("tier", 0))

	# Record recent attack for Time Path Killer Move 「昨日重临」
	var rec_tex := str(GU_VFX.resolve_weapon(wid, path, str(wd.get("kind", "ranged")))["tex"])
	sim.record_recent_attack(str(wd.get("kind", "ranged")), raw_tpos, aim_dir, base_dmg, rng_px, path, col, rec_tex)

	if TEN_PATHS.WEAPONS.has(wid):
		sim.on_weapon_fire(slot, melee_dir, path == "blade", 165.0)
		TEN_PATHS.fire(sim, TEN_PATHS.WEAPONS[wid], raw_tpos, base_dmg, rng_px, false, wopts, slot)
		return
	if wid == "weapon_ri_sword_split_light":
		sim.on_weapon_fire(slot, melee_dir, false)
		TEN_PATHS.fire(sim, "sword", raw_tpos, base_dmg, rng_px, false, wopts, slot)
		return
	if wid == SWORDS.BLADE:
		sim.on_weapon_fire(slot, melee_dir, true)
		SWORDS.sweep(sim, rng_px, base_dmg, wopts)
		return
	if wid == SWORDS.FLYING:
		sim.on_weapon_fire(slot, melee_dir, false)
		SWORDS.launch(sim, slot, target, ws, base_dmg, wopts)
		return

	# 1. 万我 (Myriad Self: spawns strength phantoms up to 12)
	if wid == "weapon_ri_myriad_self":
		var p_cnt := 0
		for a in sim.allies:
			if str(a.get("kind", "")) == "phantom":
				p_cnt += 1
		if p_cnt < 8:
			sim.on_weapon_fire(slot, aim_dir, false)
			sim.allies.append({
				"kind": "phantom",
				"name": "万我虚影",
				"icon": "res://art/mod/vfx/myriad_phantom_effect.png",
				"pos": w_orb,
				"left": 2.4,
				"atk_cd": 0.05,
				"dmg": base_dmg * 0.38, "source": {"rank": wopts["rank"], "gu_id": wid}
			})
		return

	# 2. 土刃蛊 (Earth Blade: 3rd sweep empowered 1.5x + wider arc)
	if wid == "weapon_ri_earth_blade" or wid == "weapon_ri_earth_blade_gu":
		var cnt: int = (int(rt.get("eb_%d" % slot, 0)) + 1) % 3
		rt["eb_%d" % slot] = cnt
		if cnt == 0:
			sim.on_weapon_fire(slot, melee_dir, true, 240.0)
			sim._spawn_slash_arc(ppos, melee_dir, rng_px * 1.25, base_dmg * 1.55, col, path, "res://art/mod/vfx/vfx_earth_blade_sweep.png", wopts)
		else:
			sim.on_weapon_fire(slot, melee_dir, true, 180.0)
			sim._spawn_slash_arc(ppos, melee_dir, rng_px, base_dmg, col, path, "res://art/mod/vfx/vfx_earth_blade_sweep.png", wopts)
		return

	# 3. 白豕蛊 (White Boar: heavy melee + beast phantom charge; All-Out Effort guarantees stronger phantom)
	if wid == "weapon_ri_white_boar_gu":
		sim.on_weapon_fire(slot, melee_dir, true, 220.0)
		boar_strike(sim, melee_dir, rng_px, base_dmg, wopts)
		return

	# 5. 冰刃蛊 (Ice Blade: spinning peri-player ice pulse hitting enemies & destructible pillars)
	if wid == "weapon_ri_ice_blade":
		sim.on_weapon_fire(slot, melee_dir, true, 90.0)
		sim._pulse_aoe(ppos, rng_px, base_dmg, Color("7ce8ff"), "ice", 55.0, 0.22, 1.2,
			GU_VFX.ICE_BLADE_SWEEP, wopts, {"source": w_orb, "angle": melee_dir.angle()})
		return

	# 6. 炸雷蛊 (Thunder Burst: orb that explodes in lightning AoE on impact!)
	if wid == "weapon_ri_thunder_burst":
		sim.on_weapon_fire(slot, aim_dir, false, 125.0)
		var extra := wopts.duplicate()
		extra["on_hit"] = "thunder_burst"
		extra["aoe_radius"] = clampf(96.0 + float(sim.cached_stats.get("range", 0)) * 0.22, 84.0, 175.0)
		sim._fire_single_proj(w_orb, aim_dir, float(ws["projectile_speed"]), base_dmg, rng_px, int(ws["piercing"]), Color("ffe169"), path, 0.0, int(ws["bounce"]), 0.0, "res://art/mod/vfx/vfx_thunder_orb_proj.png", false, kb_px, 84.0, "", extra)
		return

	# 7. 毒蛊 (Poison Gu: applies stacking 8s poison DoT, 3 stacks bonus burst + spread to nearby enemies!)
	if wid == "weapon_ri_poison":
		sim.on_weapon_fire(slot, aim_dir, false, 80.0)
		var extra := wopts.duplicate()
		extra["on_hit"] = "poison"
		var nb_p: int = maxi(1, int(ws["nb_projectiles"]))
		var sp_p: float = float(ws["spread"])
		for pi in range(nb_p):
			var off_p := (float(pi) - float(nb_p - 1) * 0.5) * sp_p
			sim._fire_single_proj(w_orb, aim_dir.rotated(off_p), float(ws["projectile_speed"]), base_dmg, rng_px, int(ws["piercing"]), Color("6be675"), path, 0.0, int(ws["bounce"]), 0.0, rec_tex, false, kb_px * 0.75, 36.0, "", extra)
		return

	# 8. 飞叶蛊 (Flying Leaf: fan of 3 piercing boomerang leaves that spin briefly at apex!)
	if wid == "weapon_ri_flying_leaf" or wid == "weapon_ri_flying_leaf_gu":
		sim.on_weapon_fire(slot, aim_dir, false, 95.0)
		var extra := wopts.duplicate()
		extra["linger_t"] = 0.55
		var leaf_angles := [-0.20, 0.0, 0.20]
		for la in leaf_angles:
			sim._fire_single_proj(w_orb, aim_dir.rotated(float(la)), float(ws["projectile_speed"]), base_dmg, rng_px, int(ws["piercing"]) + 2, Color("7fd47c"), path, 0.0, 0, 0.0, "res://art/mod/vfx/vfx_flying_leaf_proj.png", true, kb_px * 0.85, 74.0, "", extra)
		return

	# 9. 剑蛊: both stances count toward the existing three-cast sword array.
	if wid == SWORDS.SWORD or wid == "weapon_ri_jade_sword":
		var close := wid == SWORDS.SWORD and bool(sim._has_melee_target(melee_dir, SWORDS.close_reach(sim.run, wopts.rank)))
		sim.on_weapon_fire(slot, melee_dir if close else aim_dir, close, 120.0)
		var sw_cnt := clampi(1 + wtier, 1, 4) if wid == SWORDS.SWORD else maxi(1, int(ws["nb_projectiles"]))
		var has_scab := int(sim.run.items.get("item_ri_sword_scabbard", 0)) > 0
		var sw_spd := float(ws["projectile_speed"]) * (1.20 if has_scab else 1.0)
		if close:
			SWORDS.close_cut(sim, slot, melee_dir, ws, wopts)
		else:
			var extra := wopts.duplicate()
			extra["return_speed_mult"] = 1.25 if has_scab else 1.0
			for si in range(sw_cnt):
				var sw_off := (float(si) - float(sw_cnt - 1) * 0.5) * 0.14
				sim._fire_single_proj(w_orb, aim_dir.rotated(sw_off), sw_spd, base_dmg, rng_px, int(ws["piercing"]) + 1, Color("d6ecff"), path, 0.0, int(ws["bounce"]), 0.0, rec_tex, true, kb_px, 94.0, "", extra)
		if has_scab and int(sim.run.items.get("item_ri_sword_sharpener", 0)) > 0:
			var sc_n := (int(rt.get("sw_arr_%d" % slot, 0)) + 1) % 3
			rt["sw_arr_%d" % slot] = sc_n
			if sc_n == 0:
				for ai in range(6):
					var adir := aim_dir.rotated((float(ai) - 2.5) * 0.24)
					sim._fire_single_proj(ppos, adir, sw_spd * 1.1, base_dmg * 0.72, rng_px * 1.1, 2, Color("d6ecff"), "sword", 0.0, 0, 0.0, rec_tex, false, 110.0, 88.0, "", wopts)
				sim._spawn_float(ppos + Vector2(0, -34), "万剑归宗!", Color("d6ecff"))
		return

	# 10. 土龙蛊 (Earth Dragon: piercing slow + end-of-travel 50% quake explosion!)
	if wid == "weapon_ri_earth_dragon":
		sim.on_weapon_fire(slot, aim_dir, false, 145.0)
		var extra := wopts.duplicate()
		extra["on_end"] = "earth_dragon"
		extra["aoe_radius"] = 115.0
		sim._fire_single_proj(w_orb, aim_dir, float(ws["projectile_speed"]), base_dmg, rng_px, maxi(2, int(ws["piercing"]) + 2), Color("d9a35f"), path, 1.5, 0, 0.0, "res://art/mod/vfx/vfx_earth_blade_sweep.png", false, kb_px * 1.15, 92.0, "", extra)
		return

	# 11. 水涌蛊 & 螺旋水箭蛊 (Water Surge splashes 50% to 3 nearby enemies; both apply stacking slow)
	if wid == "weapon_ri_water_surge" or wid == "weapon_ri_spiral_water_arrow":
		var is_surge := wid == "weapon_ri_water_surge"
		var vtex := "res://art/mod/vfx/water_projectile_v2.png" if is_surge else "res://art/mod/vfx/spiral_water_arrow_proj.png"
		sim.on_weapon_fire(slot, aim_dir, false, 115.0)
		var extra := wopts.duplicate()
		if is_surge:
			extra["on_hit"] = "water_surge"
		sim._fire_single_proj(w_orb, aim_dir, float(ws["projectile_speed"]), base_dmg, rng_px, int(ws["piercing"]) + (0 if is_surge else 2), Color("5cc8ff"), path, 1.4, int(ws["bounce"]), 0.0, vtex, false, kb_px, 88.0, "", extra)
		return

	# 12. 三爪水龙蛊 (Three-Claw Water Dragon: 3-arc sweep + knockback + slow)
	if wid == "weapon_ri_three_claw_water_dragon":
		sim.on_weapon_fire(slot, melee_dir, true, 210.0)
		var extra := wopts.duplicate()
		extra["slow_s"] = 1.6
		for k in [-1, 0, 1]:
			var d := melee_dir.rotated(float(k) * WATER_DRAGON_SWEEP_OFFSET)
			sim._spawn_slash_arc(ppos, d, rng_px, base_dmg * 0.72, Color("5cc8ff"), path, "res://art/mod/vfx/water_dragon_sweep.png", extra)
		return

	# 13. 骨枪蛊 (Bone Spear: high-velocity piercing drill)
	if wid == "weapon_ri_bone_spear":
		var drill := wtier >= 1
		var vtex := "res://art/mod/vfx/vfx_bone_spear_2.png" if drill else "res://art/mod/vfx/vfx_bone_spear_1.png"
		sim.on_weapon_fire(slot, aim_dir, false, 150.0)
		sim._fire_single_proj(w_orb, aim_dir, 1250.0, base_dmg, rng_px * 1.15, 3 if drill else 1, Color("f0e8d0"), path, 0.0, 0, 0.0, vtex, false, kb_px * 1.2, 96.0, "", wopts)
		return

	# 14. 火蛇蛊 (Fire Snake: 25% hit-damage burn for 4 ticks + Fuel Oil / Fire Claw bonus)
	if wid == "weapon_ri_fire_snake" or wid == "weapon_ri_fire_snake_gu" or wid == "weapon_ri_fire_claw_gu":
		sim.on_weapon_fire(slot, aim_dir, false, 105.0)
		var burn_dps := maxf(2.0, base_dmg * 0.25) * 1.6 + _burn_bonus_from_items(sim.run.items) * 1.6
		var extra := wopts.duplicate()
		extra["burn_dps"] = burn_dps
		sim._fire_single_proj(w_orb, aim_dir, 950.0, base_dmg, rng_px, 1, Color("ff7048"), path, 0.0, 0, 2.5, "res://art/mod/vfx/fire_snake_attack_v2.png", false, kb_px, 108.0, "", extra)
		return

	# 15. 律令蛊 (Rule Edict: piercing golden edict applying 3s Law Mark + every 2nd shot fires sub-edicts + Rule Two refraction!)
	if wid == "weapon_ri_rule_edict":
		sim.on_weapon_fire(slot, aim_dir, false, 110.0)
		var rcnt := (int(rt.get("rule_cnt_%d" % slot, 0)) + 1) % 2
		rt["rule_cnt_%d" % slot] = rcnt
		var total_shots := 1 + ((2 if wtier >= 3 else 1) if rcnt == 0 else 0)
		var extra := wopts.duplicate()
		extra["on_hit"] = "rule_edict"
		for ri in range(total_shots):
			var roff := (float(ri) - float(total_shots - 1) * 0.5) * 0.14
			sim._fire_single_proj(w_orb, aim_dir.rotated(roff), float(ws["projectile_speed"]), base_dmg * (1.0 if ri == 0 else 0.72), rng_px, maxi(2, int(ws["piercing"]) + 1), Color("f2cf78"), path, 0.0, int(ws["bounce"]), 0.0, "sheet:edict", false, kb_px, 84.0, "", extra)
		return

	# 16. 魂啸蛊 (Soul Howl: piercing soul wave applying 3s Haunted!)
	if wid == "weapon_ri_soul_howl":
		sim.on_weapon_fire(slot, aim_dir, false, 105.0)
		var extra := wopts.duplicate()
		extra["on_hit"] = "soul_howl"
		sim._fire_single_proj(w_orb, aim_dir, float(ws["projectile_speed"]), base_dmg, rng_px, maxi(2, int(ws["piercing"]) + 2), Color("c792ea"), path, 0.0, int(ws["bounce"]), 0.0, "res://art/mod/vfx/vfx_soul_howl_wave.png", false, kb_px, 92.0, "", extra)
		return

	# 17. 月光蛊 / 月芒蛊 / 血月蛊 (Blood Moon applies stacking Bleed; Moon Blade + 100 moon insight fires 4-way volley!)
	if wid == "weapon_ri_moon_blade" or wid == "weapon_ri_moon_radiance" or wid == "weapon_ri_blood_moon":
		var is_bm := wid == "weapon_ri_blood_moon"
		var vtex := "res://art/mod/vfx/moon_radiance_projectile.png" if wid == "weapon_ri_moon_radiance" else ("res://art/mod/vfx/blood_crescent_effect.png" if is_bm else "res://art/mod/vfx/moon_blade_projectile.png")
		var dsz := 92.0 if is_bm else (72.0 if wid == "weapon_ri_moon_radiance" else 62.0)
		var nb: int = int(ws["nb_projectiles"])
		if wid == "weapon_ri_moon_blade" and int(sim.run.insight.get("moon", 0)) >= 100:
			nb = maxi(nb, 4)
		var sp: float = maxf(float(ws["spread"]), 0.14 if nb >= 3 else 0.0)
		var extra := wopts.duplicate()
		if is_bm:
			extra["on_hit"] = "blood_moon"
		sim.on_weapon_fire(slot, aim_dir, false, 120.0)
		for i in range(nb):
			var off := (float(i) - float(nb - 1) * 0.5) * sp
			sim._fire_single_proj(w_orb, aim_dir.rotated(off), float(ws["projectile_speed"]), base_dmg, rng_px, int(ws["piercing"]), col, path, 0.0, int(ws["bounce"]), 0.0, vtex, false, kb_px, dsz, "", extra)
		return

	# 18. 刹那蛊 (Time Instant: quick slash that echoes 0.65s later at the exact same position!)
	if wid == "weapon_ri_time_instant":
		sim.on_weapon_fire(slot, melee_dir, true, 140.0)
		var slash_pos := ppos + melee_dir * minf(rng_px * 0.48, 95.0)
		sim._spawn_slash_arc(ppos, melee_dir, rng_px, base_dmg, col, path, "sheet:time", wopts)
		sim.queue_delayed_effect({
			"kind": "time_echo", "left": 0.65, "max_left": 0.65,
			"pos": slash_pos, "dir": melee_dir, "radius": rng_px * 0.85,
			"dmg": base_dmg * 0.85, "path": path, "color": col, "tex": "sheet:time", "wopts": wopts
		})
		return

	# 19. 锦运蛊 (Luck Koi: delayed 0.45s koi drop + 3-hit streak boost + golden scale stacks!)
	if wid == "weapon_ri_luck_koi":
		sim.on_weapon_fire(slot, aim_dir, false, 95.0)
		var streak := int(rt.get("koi_streak", 0)) + 1
		var empowered := (streak % 3 == 0)
		rt["koi_streak"] = streak
		rt["koi_scales"] = mini(8, int(rt.get("koi_scales", 0)) + 1)
		sim.queue_delayed_effect({
			"kind": "koi_drop", "left": 0.45, "max_left": 0.45,
			"pos": raw_tpos, "radius": 88.0 if empowered else 68.0,
			"dmg": base_dmg * (1.45 if empowered else 1.0), "path": path, "color": col,
			"tex": "sheet:luck", "wopts": wopts
		})
		return

	# 20. 星念蛊 (Wisdom Thought: drops thought orb + marks enemy; 3 thoughts converge & detonate!)
	if wid == "weapon_ri_wisdom_thought":
		sim.on_weapon_fire(slot, aim_dir, false, 85.0)
		var extra := wopts.duplicate()
		extra["on_hit"] = "wisdom_thought"
		sim._fire_single_proj(w_orb, aim_dir, float(ws["projectile_speed"]), base_dmg * 0.85, rng_px, 0, col, path, 0.0, 0, 0.0, "sheet:wisdom", false, kb_px * 0.7, 62.0, "", extra)
		return

	# 21. 折空蛊 (Space Rift: near portal enters, far portal strikes vertically down on target!)
	if wid == "weapon_ri_space_rift":
		sim.on_weapon_fire(slot, aim_dir, false, 110.0)
		sim._spawn_ring(w_orb, 34.0, col, 0.25, "sheet:space", 0.0, path, wid)
		sim.queue_delayed_effect({
			"kind": "space_rift", "left": 0.22, "max_left": 0.22,
			"pos": raw_tpos, "radius": 78.0, "dmg": base_dmg * 1.15,
			"path": path, "color": col, "tex": "sheet:hit_space", "wopts": wopts
		})
		return

	# 22. 阵钉蛊 (Formation Pin: drops pin at target & forms damaging tether lines between active pins!)
	if wid == "weapon_ri_formation_pin":
		sim.on_weapon_fire(slot, aim_dir, false, 95.0)
		sim._fire_single_proj(w_orb, aim_dir, float(ws["projectile_speed"]), base_dmg * 0.8, rng_px, 0, col, path, 0.0, 0, 0.0, "sheet:formation", false, kb_px * 0.7, 60.0, "", wopts)
		sim.add_tether_pin(raw_tpos, base_dmg * 0.65, path, int(wopts["rank"]))
		return

	# 23. 炉火蛊 (Refinement Furnace: leaves burning fire zone trail along movement & breathes flame!)
	if wid == "weapon_ri_refinement_furnace":
		sim.on_weapon_fire(slot, aim_dir, false, 100.0)
		sim._spawn_zone_hazard(ppos, 68.0, 2.2, Color("ff8040"), "burn", base_dmg * 0.45, 0.40, false, {"rank": wopts["rank"], "gu_id": wid})
		sim._fire_single_proj(w_orb, aim_dir, float(ws["projectile_speed"]), base_dmg, rng_px, 1, Color("ff8040"), path, 0.0, 0, 2.2, "sheet:refinement", false, kb_px, 76.0, "", wopts)
		return

	# 24. 驭狼蛊 (Enslavement Wolf: sends leaping wolf spirits to tear into enemies!)
	if wid == "weapon_ri_enslavement_wolf":
		sim.on_weapon_fire(slot, aim_dir, false, 115.0)
		var w_cnt := 0
		for a in sim.allies:
			if str(a.get("kind", "")) == "wolf":
				w_cnt += 1
		if w_cnt < 4:
			sim.allies.append({
				"kind": "wolf", "name": "苍狼灵", "icon": "sheet:enslavement",
				"pos": w_orb, "left": 3.5, "atk_cd": 0.05, "dmg": base_dmg * 0.85, "source": {"rank": wopts["rank"], "gu_id": wid}
			})
		sim._fire_single_proj(w_orb, aim_dir, float(ws["projectile_speed"]), base_dmg * 0.75, rng_px, 1, col, path, 0.0, 0, 0.0, "sheet:enslavement", false, kb_px, 78.0, "", wopts)
		return

	# 25. 虎爪蛊 (Transformation Tiger: alternating left/right claw sweeps, 3rd strike lunging bite!)
	if wid == "weapon_ri_transformation_tiger":
		var reach := melee_reach(sim, wid, slot, rng_px)
		var tc := (int(rt.get("tiger_%d" % slot, 0)) + 1) % 3
		rt["tiger_%d" % slot] = tc
		sim.on_weapon_fire(slot, melee_dir, true, 190.0)
		var is_bite := (tc == 0)
		var close_bonus := 1.35 if (is_bite and ppos.distance_to(raw_tpos) < 130.0) else (1.18 if is_bite else 1.0)
		sim._spawn_slash_arc(ppos, melee_dir, reach, base_dmg * close_bonus, col, path, "sheet:hit_enslavement" if is_bite else "sheet:transformation", wopts)
		return

	# 26. 战意蛊 (Human Valor: heavy shield shove wave with extra knockback!)
	if wid == "weapon_ri_human_valor":
		sim.on_weapon_fire(slot, aim_dir, true, 240.0)
		sim._fire_single_proj(w_orb, aim_dir, float(ws["projectile_speed"]), base_dmg, rng_px, maxi(3, int(ws["piercing"]) + 2), col, path, 0.0, 0, 0.0, "sheet:human", false, _kb_px(ws, 210.0), 92.0, "", wopts)
		return

	# All remaining weapons mapped directly to their Mod VFX PNG / Sheet Frame with full weapon stats!
	var kind: String = str(wd.get("kind", "ranged"))
	var vspec: Dictionary = GU_VFX.resolve_weapon(wid, path, kind)
	if kind == "melee":
		sim.on_weapon_fire(slot, melee_dir, true, 185.0)
		sim._spawn_slash_arc(ppos, melee_dir, rng_px, base_dmg, col, path, str(vspec["tex"]), wopts)
	else:
		sim.on_weapon_fire(slot, aim_dir, false, 110.0)
		var nb: int = int(ws["nb_projectiles"])
		var sp: float = float(ws["spread"])
		for i in range(nb):
			var off := (float(i) - float(nb - 1) * 0.5) * sp
			sim._fire_single_proj(w_orb, aim_dir.rotated(off), float(ws["projectile_speed"]), base_dmg, rng_px, int(ws["piercing"]), col, path, 0.0, int(ws["bounce"]), 0.0, str(vspec["tex"]), false, kb_px, float(vspec["size"]), str(vspec["hit"]), wopts)


static func killer_move_cost(cult: Dictionary, km: Dictionary) -> float:
	var prof := CULT_V2.get_proficiency_info(cult, str(km.get("path", "moon")))
	var raw_cost := float(km.get("essence_cost", 0.0)) if bool(km.get("is_custom", false)) and float(km.get("essence_cost", 0.0)) > 0.0 else clampf(40.0 + float(km.get("cooldown", 12.0)) * 2.5, 40.0, 120.0)
	if km.get("woven", false):
		raw_cost = float(km.essence_cost)
	if (cult.get("perks", []) as Array).has("ningyuan"):
		raw_cost *= 0.80
	return maxf(10.0, raw_cost * (1.0 - float(prof.get("km_cost_save", 0.0))))


static func killer_move_cooldown(cult: Dictionary, km: Dictionary) -> float:
	var prof := CULT_V2.get_proficiency_info(cult, str(km.get("path", "moon")))
	return maxf(2.5, float(km.get("cooldown", 12.0)) * (1.0 - float(prof.get("km_cd_save", 0.0))))


static func _km_mark_stage(marks_val: int) -> int:
	if marks_val >= 75:
		return 4
	if marks_val >= 50:
		return 3
	if marks_val >= 25:
		return 2
	return 1


static func should_auto_cast_km(sim: Object, km: Dictionary) -> bool:
	if km.get("woven", false):
		return WOVEN.in_range(sim, km)
	var rad := clampf(float(km.get("radius", 200.0)), 150.0, 420.0)
	var rng := clampf(float(km.get("range", rad)), rad, 460.0)
	return sim.has_enemy_in_range(sim.player_pos, maxf(rad * 1.15, rng))


static func cast_killer_move(sim: Object, km: Dictionary, momentum_mult: float = 1.0, reserved_cost: float = -1.0) -> Dictionary:
	var run: Object = sim.run
	if km.get("woven", false):
		# A restored channel must use the current formula, not cached save values.
		var idx: int = run.killer_moves.find_custom(func(m): return m.id == km.id)
		if idx < 0 or not run.can_activate_killer_move(run.killer_moves[idx]) or float(run.km_cooldowns.get(km.id, 0)) > 0:
			return {"ok": false}
		km = run.killer_moves[idx]
	var custom := bool(km.get("is_custom", false))
	if custom and not km.get("woven", false):
		# Release uses current pre-payment essence, buffs and usable Gu. The
		# resulting core damage already includes percent, Dao and essence factors.
		var live := CUSTOM_KM.validate_and_preview(run, km, sim.cached_stats, true)
		if not live.ok:
			return live
		km = live.km
	var kid: String = str(km["id"])
	var kpath: String = str(km.get("path", "moon"))
	var cooldown := killer_move_cooldown(run.cult, km)
	var actual_cost := reserved_cost if reserved_cost > 0.0 else killer_move_cost(run.cult, km)
	var essence_power := CULT_V2.combat_essence_power(run.cult)
	var shots := []
	if km.get("woven", false):
		shots = WOVEN.prepare(sim, km, essence_power, momentum_mult)
	if not sim._spend_essence(actual_cost, kpath, km.get("path_weights", {})):
		return {"ok": false}
	if (run.cult.get("perks", []) as Array).has("shazhao_yinyuan"):
		run.cult["zhenyuan"] = minf(float(run.cult["zuida_zhenyuan"]), float(run.cult["zhenyuan"]) + actual_cost * 0.35)

	run.km_cooldowns[kid] = cooldown + float(km.get("tail", 0.0))
	if km.get("woven", false):
		WOVEN.release(sim, km, shots)
		if km.get("graph", false) and not sim.practice_mode:
			run.weave_mastery[km.slot] += 1
			km.mastery_casts = run.weave_mastery[km.slot]
	else:
		_cast_inherited(sim, km, essence_power, momentum_mult)

	if momentum_mult >= 1.45:
		sim.add_screen_feel(0.045, 10.5)
		sim.banner_text = "蛊意成招 · %s！" % str(km["name"])
	else:
		sim.add_screen_feel(0.032, 9.0)
		sim.banner_text = "施展杀招 · %s！" % str(km["name"])
	sim.banner_timer = 1.6
	return {"ok": true}


static func _cast_inherited(sim: Object, km: Dictionary, essence_power: float, momentum_mult: float) -> void:
	var run: Object = sim.run
	var kid := str(km["id"])
	var kpath := str(km.get("path", "moon"))
	var st: Dictionary = sim.cached_stats
	var ppos: Vector2 = sim.player_pos

	# Scaling damage + Dao Mark Multiplier + 25/50/75 Mark Stage Escalation (II/III/IV)
	var path_marks := int(run.marks.get(kpath, 0))
	var custom := bool(km.get("is_custom", false))
	var stage := 0 if custom else _km_mark_stage(path_marks)
	var dmg: float = float(km.get("damage", 32))
	var damage_scale := 1.0
	if not custom:
		var scalings: Dictionary = km.get("scaling", {})
		for sk in scalings.keys():
			var sk_str := str(sk)
			if sk_str in ["stat_elemental_damage", "stat_ranged_damage", "stat_engineering", "stat_harvesting", "stat_luck"]:
				continue
			var short_k := sk_str.replace("stat_", "")
			dmg += float(st.get(short_k, st.get(sk_str, 0))) * float(scalings[sk])
		dmg *= 1.0 + float(st.get("percent_damage", 0)) / 100.0
		var d_mult: Dictionary = run.dao_multiplier_for(kpath)
		damage_scale = float(d_mult["multiplier"]) * essence_power
		dmg *= damage_scale
		if stage >= 2:
			dmg *= 1.25
	dmg *= maxf(1.0, momentum_mult)

	var rad: float = clampf(float(km.get("radius", 180.0)) * (1.25 if stage >= 3 else 1.0), 140.0, 440.0)
	var dur: float = clampf(float(km.get("duration", 2.4)) * (1.25 if stage >= 4 else 1.0), 1.2, 6.5)
	var col: Color = run.path_color(kpath)

	if bool(km.get("is_custom", false)):
		_cast_custom_killer_move(sim, km, kpath, ppos, dmg, rad, col)
		run.record_custom_km_cast(kid, bool(sim.practice_mode))
	elif kid == "ri_sword_three_talents_mortal_v1":
		var reach := float(km["range"]) * (1.25 if stage >= 3 else 1.0)
		var enemy: Dictionary = sim._nearest_enemy(ppos, reach)
		var target: Vector2 = enemy.get("pos", ppos + (sim.facing_dir as Vector2) * reach * 0.55)
		if sim.manual_aim_active and sim.aim_world_pos != Vector2.ZERO:
			target = ppos + (sim.aim_world_pos - ppos).limit_length(reach)
		TEN_PATHS.fire(sim, "sword", target, dmg * (1.40 if stage >= 4 else 1.0), reach, true, KILLER_HIT)
	elif TEN_PATHS.FINISHERS.has(kid):
		var reach := float(km["range"]) * (1.25 if stage >= 3 else 1.0)
		var enemy: Dictionary = sim._nearest_enemy(ppos, reach + 35.0)
		var target: Vector2 = enemy.get("pos", ppos + (sim.facing_dir as Vector2) * reach * 0.55)
		if sim.manual_aim_active:
			target = ppos + (sim.aim_world_pos - ppos).limit_length(reach)
		TEN_PATHS.fire(sim, TEN_PATHS.FINISHERS[kid], target, dmg * (1.40 if stage >= 4 else 1.0), reach, true, KILLER_HIT)
	else:
		_cast_existing_killer_move(sim, kid, kpath, ppos, st, damage_scale, stage, dmg, rad, dur, col)


static func _cast_custom_killer_move(sim: Object, km: Dictionary, kpath: String, ppos: Vector2,
		dmg: float, rad: float, col: Color) -> void:
	var morph := str(km.get("morphology", "cone"))
	var has_ctrl := bool(km.get("has_control", false))
	var has_morph := bool(km.get("has_morph", false))
	var has_fin := bool(km.get("has_finisher", false))
	var aim_dir: Vector2 = (sim.facing_dir as Vector2)
	if bool(sim.manual_aim_active) and sim.aim_world_pos != Vector2.ZERO:
		var d: Vector2 = ((sim.aim_world_pos as Vector2) - ppos).normalized()
		if not d.is_zero_approx():
			aim_dir = d
	if aim_dir.is_zero_approx():
		aim_dir = Vector2.RIGHT

	if has_ctrl:
		sim._pulse_aoe(ppos, rad * 0.90, dmg * 0.25, col.lightened(0.2), kpath, 30.0, 0.45, 0.85, "", KILLER_HIT)

	if morph == "cone":
		var cnt := 5 if has_morph else 3
		var reach := rad
		var spread := 0.22
		for i in range(cnt):
			var off := (float(i) - float(cnt - 1) * 0.5) * spread
			sim._spawn_slash_arc(ppos, aim_dir.rotated(off), reach, dmg * (0.65 if i == cnt / 2 else 0.45), col, kpath, "", KILLER_HIT)
		if has_fin:
			sim._spawn_slash_arc(ppos, aim_dir, reach * 1.12, dmg * 0.52 * 1.20, col.lightened(0.22), kpath, "", KILLER_HIT)
	else:
		var eff_r := rad
		sim._pulse_aoe(ppos, eff_r, dmg * 1.05, col, kpath, 120.0, 0.0, 0.0, "", KILLER_HIT)
		if has_fin:
			sim._pulse_aoe(ppos, eff_r * 1.15, dmg * 0.60 * 1.20, col.lightened(0.25), kpath, 150.0, 0.0, 0.0, "", KILLER_HIT)


static func _cast_existing_killer_move(sim: Object, kid: String, kpath: String, ppos: Vector2,
		st: Dictionary, damage_scale: float, stage: int, dmg: float, rad: float, dur: float, col: Color) -> void:
	var run: Object = sim.run
	match kid:
		"ri_ice_blade_storm_mortal_v1", "ice_blade_storm":
			sim.active_kms.append({
				"id": "ri_ice_blade_storm_mortal_v1", "left": dur, "tick": 0.0, "interval": 0.25,
				"radius": rad * 0.65, "peak_radius": rad * 1.15, "duration": dur, "dmg": dmg, "path": "ice", "stage": stage,
				"tex": "res://art/mod/vfx/vfx_ice_storm_ring.png", "color": Color("79d8ff")
			})
			sim._spawn_ring(ppos, rad * 0.65, Color("79d8ff"), 0.5, "res://art/mod/vfx/vfx_ice_storm_ring.png")

		"ri_fire_sea_twin_dragons_mortal_v1", "fire_sea_twin_dragons":
			var ctr: Vector2 = ppos
			if bool(sim.manual_aim_active) and (sim.aim_world_pos as Vector2) != Vector2.ZERO:
				ctr = ppos + ((sim.aim_world_pos as Vector2) - ppos).limit_length(380.0)
			else:
				var tgt: Dictionary = sim._nearest_enemy(ppos, 380.0)
				ctr = tgt["pos"] if not tgt.is_empty() else ppos
			sim.active_kms.append({
				"id": "ri_fire_sea_twin_dragons_mortal_v1", "left": dur, "tick": 0.0, "interval": 0.34,
				"pos": ctr, "radius": rad, "dmg": dmg, "path": "flame", "stage": stage,
				"tex": "res://art/mod/vfx/fire_sea_v2.png", "color": Color("ff6a45")
			})
			for di in range(2):
				sim.allies.append({
					"kind": "fire_dragon", "name": "火蛟", "icon": "res://art/mod/vfx/fire_dragon_v2.png",
					"pos": ctr + Vector2.RIGHT.rotated(PI * float(di)) * 70.0, "anchor": ctr,
					"left": dur, "atk_cd": 0.12, "dmg": dmg * 1.5, "source": KILLER_HIT
				})
			sim._spawn_ring(ctr, rad, Color("ff6a45"), 0.6, "res://art/mod/vfx/fire_dragon_v2.png", 0.0, "flame")

		"ri_soul_hundred_ghosts_howl_mortal_v1", "soul_hundred_ghosts_howl":
			SOUL.add_injury(run.soul, 12.0)
			sim.active_kms.append({
				"id": "ri_soul_hundred_ghosts_howl_mortal_v1", "left": dur, "tick": 0.0, "interval": 0.32,
				"radius": rad, "dmg": dmg, "path": "soul", "stage": stage,
				"tex": "res://art/mod/vfx/vfx_soul_domain_ring.png", "color": Color("c792ea")
			})
			sim._spawn_ring(ppos, rad, Color("c792ea"), 0.6, "res://art/mod/vfx/vfx_soul_howl_wave.png", 0.0, "soul")

		"ri_giant_spirit_mortal_v1", "giant_spirit":
			var slam_dmg := (18.0 + float(st.get("melee_damage", 0)) * 1.2) * (1.0 + float(st.get("percent_damage", 0)) / 100.0) * damage_scale
			sim.active_kms.append({
				"id": "ri_giant_spirit_mortal_v1", "left": dur, "tick": 0.0, "interval": 0.55,
				"radius": 220.0, "dmg": dmg * 0.45, "path": "strength", "stage": stage,
				"tex": "res://art/mod/vfx/vfx_giant_spirit_aura.png", "color": Color("ff9e68")
			})
			sim._pulse_aoe(ppos, 220.0, maxf(dmg, slam_dmg), Color("ff9e68"), "strength", 210.0, 0.0, 0.0, "", KILLER_HIT)

		"ri_rule_myriad_domain_mortal_v1", "rule_domain_killer_move":
			sim._clear_enemy_bullets(ppos, rad)
			sim.active_kms.append({
				"id": "ri_rule_myriad_domain_mortal_v1", "left": dur, "tick": 0.0, "interval": 0.36,
				"pulse_idx": 0, "radius": rad, "dmg": dmg, "path": "rule", "stage": stage,
				"tex": "res://art/mod/vfx/vfx_rule_domain_array.png", "color": Color("f2cf78")
			})
			sim._spawn_ring(ppos, rad, Color("f2cf78"), 0.6, "res://art/mod/vfx/vfx_rule_domain_lattice.png", 0.0, "rule")

		"ri_formation_pin_mortal_v1":
			# 玉衡交织阵: 4 corners close inward with formation laser beams + center crush
			var corners := [Vector2(-rad, -rad * 0.7), Vector2(rad, -rad * 0.7), Vector2(rad, rad * 0.7), Vector2(-rad, rad * 0.7)]
			for ci in range(4):
				var a: Vector2 = ppos + corners[ci]
				var b: Vector2 = ppos + corners[(ci + 1) % 4]
				sim._spawn_slash_ray(a, b, col, dmg * 0.9, "formation", false, KILLER_HIT)
			sim._pulse_aoe(ppos, rad, dmg * 1.15, col, "formation", -110.0, 0.25, 1.5, "sheet:formation", KILLER_HIT)

		"ri_time_instant_mortal_v1":
			# 昨日重临: replay last 3 recorded attacks in reverse order!
			var hist: Array = sim.recent_attacks
			if hist.is_empty():
				sim._pulse_aoe(ppos, rad, dmg * 1.35, col, "time", 80.0, 0.35, 1.5, "sheet:time", KILLER_HIT)
			else:
				var steps := mini(3, hist.size())
				for hi in range(steps):
					var rec: Dictionary = hist[hist.size() - 1 - hi]
					sim.queue_delayed_effect({
						"kind": "time_echo", "left": 0.06 + float(hi) * 0.18, "max_left": 0.25 + float(hi) * 0.18,
						"pos": rec["pos"], "dir": rec["dir"], "radius": maxf(115.0, float(rec.get("radius", 120.0))),
						"dmg": maxf(dmg * 0.75, float(rec["dmg"]) * 1.4), "path": "time", "color": col,
						"tex": "sheet:time", "wopts": KILLER_HIT
					})

		"ri_space_rift_mortal_v1":
			# 咫尺天涯: twin portal corridor reverse cross-slash
			var tgt_s: Dictionary = sim._nearest_enemy(ppos, 380.0)
			var sdir: Vector2 = ppos.direction_to(tgt_s["pos"]) if not tgt_s.is_empty() else (sim.facing_dir as Vector2)
			var far_p: Vector2 = ppos + sdir * rad
			sim._spawn_ring(ppos, 52.0, col, 0.45, "sheet:space")
			sim._spawn_ring(far_p, 52.0, col, 0.45, "sheet:space")
			sim._spawn_slash_ray(ppos, far_p, col, dmg * 1.15, "space", false, KILLER_HIT)
			sim.queue_delayed_effect({
				"kind": "space_rift", "left": 0.22, "max_left": 0.22,
				"pos": ppos.lerp(far_p, 0.5), "radius": rad * 0.65, "dmg": dmg * 1.25,
				"path": "space", "color": col, "tex": "sheet:hit_space", "wopts": KILLER_HIT
			})

		"ri_luck_koi_mortal_v1":
			# 锦鲤逐运: spend accumulated golden scales for rapid multi-drop koi splashes!
			var scales := clampi(int(sim.weapon_runtime.get("koi_scales", 0)), 2, 6)
			sim.weapon_runtime["koi_scales"] = 0
			var options := KILLER_HIT.merged({"gu_id": "weapon_ri_luck_koi"})
			for ki in range(scales):
				var ktgt: Dictionary = sim._random_enemy(ppos, 360.0)
				var kpos: Vector2 = ktgt["pos"] if not ktgt.is_empty() else (ppos + Vector2.RIGHT.rotated(TAU * float(ki) / float(scales)) * 110.0)
				var delay := 0.08 + float(ki) * 0.14
				sim.queue_delayed_effect({
					"kind": "koi_drop", "left": delay, "max_left": delay,
					"pos": kpos, "radius": 96.0, "dmg": dmg * 0.72, "path": "luck", "color": col,
					"tex": "sheet:luck", "wopts": options
				})

		"ri_human_valor_mortal_v1":
			# 众志成城: 3-lane wedge shield phalanx advancing forward, center lane deals 1.4x!
			var h_tgt: Dictionary = sim._nearest_enemy(ppos, 360.0)
			var h_dir: Vector2 = ppos.direction_to(h_tgt["pos"]) if not h_tgt.is_empty() else (sim.facing_dir as Vector2)
			for lane in [-1, 0, 1]:
				var ldir: Vector2 = h_dir.rotated(float(lane) * 0.22)
				var lm := 1.4 if lane == 0 else 0.95
				sim._fire_single_proj(ppos, ldir, 640.0, dmg * lm, rad * 1.4, 8, col, "human", 0.0, 0, 0.0, "sheet:human", false, 260.0, 118.0, "", KILLER_HIT)

		"ri_enslavement_wolf_mortal_v1":
			# 四野围猎: 4 wolf spirits encircle and pounce from 4 directions!
			var wtgt: Dictionary = sim._nearest_enemy(ppos, 380.0)
			var wctr: Vector2 = wtgt["pos"] if not wtgt.is_empty() else ppos
			for wi in range(4):
				var wang := TAU * float(wi) / 4.0 + 0.4
				var wstart := wctr + Vector2.RIGHT.rotated(wang) * 140.0
				sim._spawn_slash_ray(wstart, wctr, col, dmg * 0.75, "enslavement", false, KILLER_HIT)
				sim.allies.append({
					"kind": "wolf", "name": "围猎苍狼", "icon": "sheet:enslavement",
					"pos": wstart, "left": 4.2, "atk_cd": 0.05, "dmg": dmg * 0.55, "source": KILLER_HIT
				})

		"ri_refinement_furnace_mortal_v1":
			# 双炉并炼: cross fire lines + burning furnace ribbon
			var fdir: Vector2 = sim.facing_dir
			for ang_off in [-0.45, 0.45]:
				var fd: Vector2 = fdir.rotated(float(ang_off))
				sim._spawn_slash_ray(ppos - fd * (rad * 0.7), ppos + fd * rad, Color("ff8040"), dmg * 1.05, "refinement", false, KILLER_HIT)
			sim._spawn_zone_hazard(ppos + fdir * 95.0, 125.0, 3.0, Color("ff8040"), "burn", dmg * 0.45, 0.40, false, KILLER_HIT)

		"ri_wisdom_thought_mortal_v1":
			# 千思万绪: 4-way star convergence onto marked/highest-HP enemies!
			var targets: Array = []
			for e in sim.enemies:
				if float(e.get("wisdom_mark_t", 0.0)) > 0.0 or ppos.distance_to(e["pos"]) <= 420.0:
					targets.append(e)
					if targets.size() >= 4:
						break
			if targets.is_empty():
				sim._pulse_aoe(ppos, rad, dmg * 1.25, col, "wisdom", 90.0, 0.25, 1.5, "sheet:wisdom", KILLER_HIT)
			else:
				for te in targets:
					te["wisdom_mark_t"] = maxf(float(te.get("wisdom_mark_t", 0.0)), 4.0)
					for si in range(4):
						var s_from: Vector2 = (te["pos"] as Vector2) + Vector2.RIGHT.rotated(TAU * float(si) / 4.0) * 110.0
						sim._spawn_slash_ray(s_from, te["pos"], col, dmg * 0.42, "wisdom", false, KILLER_HIT)

		"ri_transformation_tiger_mortal_v1":
			# 虎形交裂: rapid twin claw slash + heavy forward pounce shockwave!
			var ttgt: Dictionary = sim._nearest_enemy(ppos, 320.0)
			var tdir: Vector2 = ppos.direction_to(ttgt["pos"]) if not ttgt.is_empty() else (sim.facing_dir as Vector2)
			sim._spawn_slash_arc(ppos, tdir.rotated(-0.35), rad * 0.9, dmg * 0.75, col, "transformation", "sheet:transformation", KILLER_HIT)
			sim._spawn_slash_arc(ppos, tdir.rotated(0.35), rad * 0.9, dmg * 0.75, col, "transformation", "sheet:transformation", KILLER_HIT)
			sim._pulse_aoe(ppos + tdir * 85.0, rad * 0.85, dmg * 1.15, col, "transformation", 185.0, 0.0, 0.0, "sheet:hit_enslavement", KILLER_HIT)

		_:
			var vfx_t := "res://art/mod/vfx/vfx_dao_resonance_burst.png"
			if kpath == "sword": vfx_t = "res://art/mod/vfx/vfx_sword_blood_lightning_sheet.png"
			elif kpath == "water": vfx_t = "res://art/mod/vfx/water_dragon_sweep.png"
			sim._pulse_aoe(ppos, rad, dmg * 1.35, col, kpath, 150.0, 0.35, 1.5, vfx_t, KILLER_HIT)


static func tick_active_kms(sim: Object, dt: float) -> void:
	WOVEN.tick(sim)
	TEN_PATHS.tick(sim)
	for i in range(sim.active_kms.size() - 1, -1, -1):
		var ak: Dictionary = sim.active_kms[i]
		var ak_id := str(ak.get("id", ""))
		var stage := int(ak.get("stage", 1))
		ak["left"] = float(ak["left"]) - dt
		ak["tick"] = float(ak.get("tick", 0.0)) + dt
		var ctr: Vector2 = ak.get("pos", sim.player_pos)
		var rad := float(ak["radius"])
		var kpath := str(ak.get("path", "moon"))
		var storm_mult := 1.0
		if ak.has("peak_radius"):
			var growth := clampf(1.0 - float(ak.left) / float(ak.duration), 0.0, 1.0)
			rad = float(ak.peak_radius) * lerpf(0.65 / 1.15, 1.0, growth)
			ak.radius = rad
			storm_mult = lerpf(0.80, 1.30, growth)

		# Giant Spirit transformation buffs (+75% melee dmg equiv, +35% attack speed, +4 armor)
		if ak_id == "ri_giant_spirit_mortal_v1" or ak_id == "giant_spirit":
			sim.trait_temp_stats["stat_melee_damage"] = int(sim.trait_temp_stats.get("stat_melee_damage", 0)) + 18
			sim.trait_temp_stats["stat_attack_speed"] = int(sim.trait_temp_stats.get("stat_attack_speed", 0)) + 35
			sim.trait_temp_stats["stat_armor"] = int(sim.trait_temp_stats.get("stat_armor", 0)) + 4

		if float(ak["tick"]) >= float(ak.get("interval", 0.25)):
			ak["tick"] = 0.0
			if ak_id == "ri_ice_blade_storm_mortal_v1" or ak_id == "ice_blade_storm":
				var slow_r := 0.30 if stage >= 4 else 0.20
				sim._pulse_aoe(ctr, rad, float(ak["dmg"]) * storm_mult, Color("79d8ff"), "ice", 30.0, slow_r, 0.8, "res://art/mod/vfx/vfx_ice_storm_ring.png", KILLER_HIT)
			elif ak_id == "ri_fire_sea_twin_dragons_mortal_v1" or ak_id == "fire_sea_twin_dragons":
				var bdps := maxf(3.0, float(ak["dmg"]) * 0.25 + _burn_bonus_from_items(sim.run.items))
				for e in sim.enemies.duplicate():
					if ctr.distance_to(e["pos"]) <= rad:
						sim.apply_burn(e, 2.2, bdps)
				sim._pulse_aoe(ctr, rad, float(ak["dmg"]), Color("ff6a45"), "flame", 0.0, 0.0, 0.0, "res://art/mod/vfx/fire_sea_v2.png", KILLER_HIT)
			elif ak_id == "ri_soul_hundred_ghosts_howl_mortal_v1" or ak_id == "soul_hundred_ghosts_howl":
				for e in sim.enemies.duplicate():
					if ctr.distance_to(e["pos"]) <= rad:
						e["haunted_t"] = maxf(float(e.get("haunted_t", 0.0)), 3.5)
				sim._pulse_aoe(ctr, rad, float(ak["dmg"]), Color("c792ea"), "soul", 0.0, 0.15, 0.7, "res://art/mod/vfx/vfx_soul_domain_ring.png", KILLER_HIT)
			elif ak_id == "ri_rule_myriad_domain_mortal_v1" or ak_id == "rule_domain_killer_move":
				var pidx := int(ak.get("pulse_idx", 0)) + 1
				ak["pulse_idx"] = pidx
				sim._clear_enemy_bullets(ctr, rad)
				for e in sim.enemies.duplicate():
					if ctr.distance_to(e["pos"]) <= rad:
						sim.apply_law_mark(e, 3.0)
						if pidx % 2 == 0:
							sim._damage_enemy(e, float(ak["dmg"]) * 0.50, false, false, "rule",
								0.0, 0.0, ctr, 0.0, KILLER_HIT)
				sim._pulse_aoe(ctr, rad, float(ak["dmg"]), Color("f2cf78"), "rule", 0.0, 0.18, 0.8, "res://art/mod/vfx/vfx_rule_domain_array.png", KILLER_HIT)
			else:
				sim._pulse_aoe(ctr, rad, float(ak["dmg"]), ak.get("color", Color.WHITE), kpath, 45.0 if kpath == "water" else 0.0, 0.25 if kpath == "ice" else 0.0, 0.6, "", KILLER_HIT)

		if float(ak["left"]) <= 0.0:
			# Stage IV Finisher Detonations!
			if stage >= 4 and (ak_id == "ri_soul_hundred_ghosts_howl_mortal_v1" or ak_id == "soul_hundred_ghosts_howl"):
				for e in sim.enemies.duplicate():
					if ctr.distance_to(e["pos"]) <= rad * 1.15 and float(e.get("haunted_t", 0.0)) > 0.0:
						sim._damage_enemy(e, float(ak["dmg"]) * 1.85, false, false, "soul",
							0.0, 0.0, ctr, 0.0, KILLER_HIT)
				sim._spawn_ring(ctr, rad, Color("c792ea"), 0.55, "res://art/mod/vfx/vfx_soul_howl_wave.png", 0.0, "soul")
			elif stage >= 4 and (ak_id == "ri_rule_myriad_domain_mortal_v1" or ak_id == "rule_domain_killer_move"):
				for e in sim.enemies.duplicate():
					if ctr.distance_to(e["pos"]) <= rad * 1.15 and float(e.get("law_mark_t", 0.0)) > 0.0:
						sim._damage_enemy(e, float(ak["dmg"]) * 1.80, false, false, "rule",
							0.0, 0.0, ctr, 0.0, KILLER_HIT)
						e["law_mark_t"] = 0.0
				sim._spawn_ring(ctr, rad, Color("f2cf78"), 0.55, "res://art/mod/vfx/vfx_rule_domain_lattice.png", 0.0, "rule")
			sim.active_kms.remove_at(i)
