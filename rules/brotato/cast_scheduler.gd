extends RefCounted

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const WEAPON_KM = preload("res://rules/brotato/weapon_and_km.gd")
const DAO = preload("res://rules/brotato/dao_traits.gd")
const WILD_GU = preload("res://rules/brotato/wild_gu.gd")
const SWORDS = preload("res://rules/brotato/sword_gu.gd")


static func tick_weapons_and_kms(sim, sdt: float, manual_aim: bool, aim_world: Vector2) -> bool:
	var run = sim.run
	sim._sync_weapon_arrays()
	sim.ice_blade_ready_slots = 0
	var reserve: float = float(sim.weapon_essence_reserve())
	var policy := str((run.cult as Dictionary).get("essence_policy", "balanced"))
	var is_guigu := str(sim.combat_mode) == "guigu"
	var ch_mind: int = int(sim.mind_concurrency()) if not (sim.km_channel as Dictionary).is_empty() else 99
	var ppos: Vector2 = sim.player_pos
	var facing: Vector2 = sim.facing_dir
	var w_cds: Array = sim.weapon_cds
	var w_cd_max: Array = sim.weapon_cd_max
	var w_recoil: Array = sim.weapon_recoil
	var w_lunge: Array = sim.weapon_lunge
	var w_swing_t: Array = sim.weapon_swing_t
	var w_aim_ang: Array = sim.weapon_aim_angles
	var w_ang: Array = sim.weapon_angles
	var weapons: Array = run.weapons
	var hold_fire: bool = bool(sim.hold_gu_fire) or WILD_GU.refining(sim)
	var ice_ready_time: float = float(sim.ICE_BLADE_READY_TIME)
	var show_fx: bool = bool(sim.visual_fx_enabled)
	var guigu_held: bool = bool(sim.guigu_fire_held)
	var has_attack := false

	for i in range(weapons.size()):
		w_cds[i] = maxf(0.0, float(w_cds[i]) - sdt)
		w_recoil[i] = maxf(0.0, float(w_recoil[i]) - sdt * 52.0)
		w_lunge[i] = (w_lunge[i] as Vector2).move_toward(Vector2.ZERO, sdt * 195.0)
		w_swing_t[i] = maxf(0.0, float(w_swing_t[i]) - sdt)
		if hold_fire or not bool(run.can_activate_weapon(i)):
			continue

		var w: Dictionary = weapons[i]
		var weapon_id := str(w["id"])
		var ws: Dictionary = run.effective_weapon_stats(i, sim.cached_stats)
		var fam_def: Dictionary = (run.defs.weapons_by_id as Dictionary).get(weapon_id, {})
		var reserve_for_slot := 0.0 if policy == "primary_gu" and i == int((run.cult as Dictionary).get("primary_weapon_slot", 0)) else reserve
		if bool(fam_def.get("utility", false)):
			var uk := str(fam_def["kind"])
			if ch_mind <= 1:
				continue
			if ch_mind == 2 and uk == "control":
				continue
			if not is_guigu and uk == "control" and float(w_cds[i]) <= 0.0:
				sim._cast_utility(i, fam_def, ws, reserve_for_slot)
			continue
		if ch_mind <= 2:
			continue
		has_attack = true
		var w_origin: Vector2 = sim.weapon_world_pos(i)
		var melee := str(fam_def.get("kind", "ranged")) == "melee" or weapon_id in WEAPON_KM.CENTERED_SLASH_WEAPONS
		var centered := melee or weapon_id in ["weapon_ri_ice_blade", "weapon_ri_sword_split_light", SWORDS.FLYING]
		var reach := float(ws["range"])
		var target_reach: float = float(WEAPON_KM.melee_reach(sim, weapon_id, i, reach)) if melee else reach
		var ref_origin := ppos if centered else w_origin
		var tgt: Dictionary = {}
		var aim_pt := Vector2.ZERO
		if weapon_id == SWORDS.FLYING:
			if float(w_cds[i]) > 0.0 or (is_guigu and not guigu_held) or SWORDS.busy(sim, i):
				continue
			tgt = SWORDS.target_for(sim, reach, aim_world if is_guigu or manual_aim else Vector2.ZERO)
			if tgt.is_empty():
				continue
			aim_pt = tgt.pos
		elif is_guigu:
			var gdir := (aim_world - ref_origin).normalized() if (aim_world != Vector2.ZERO and ref_origin.distance_squared_to(aim_world) > 16.0) else facing
			if gdir.is_zero_approx():
				gdir = Vector2.RIGHT
			aim_pt = aim_world if (aim_world != Vector2.ZERO and ref_origin.distance_squared_to(aim_world) > 16.0) else (ref_origin + gdir * maxf(180.0, target_reach * 0.6))
			tgt = {"pos": aim_pt, "aim_pos": aim_pt, "uid": -1}
		elif manual_aim and aim_world != Vector2.ZERO:
			tgt = {"pos": aim_world, "aim_pos": aim_world, "uid": -1}
			aim_pt = aim_world
		else:
			tgt = sim._best_aim_target(ref_origin, target_reach, -1, not centered)
			if tgt.is_empty():
				tgt = sim._nearest_pillar_target(ref_origin, target_reach)
			if not tgt.is_empty():
				aim_pt = tgt["pos"] if centered else sim.predict_target_pos(w_origin, tgt, float(sim._weapon_proj_speed(weapon_id, ws)))

		var manual_melee_miss := false
		if not is_guigu and manual_aim and melee and float(w_cds[i]) <= 0.0:
			var spread: float = float(WEAPON_KM.WATER_DRAGON_SWEEP_OFFSET) if weapon_id == "weapon_ri_three_claw_water_dragon" else 0.0
			if weapon_id == SWORDS.BLADE:
				manual_melee_miss = sim._nearest_enemy(ppos, target_reach).is_empty() and sim._nearest_pillar_target(ppos, target_reach).is_empty()
			else:
				manual_melee_miss = not bool(sim._has_melee_target(ppos.direction_to(aim_pt), target_reach, spread))
		var desired_ang: float = facing.angle()
		if not tgt.is_empty():
			desired_ang = (aim_pt - ref_origin).angle()
		w_aim_ang[i] = lerp_angle(float(w_aim_ang[i]), desired_ang, clampf(sdt * 28.0, 0.0, 1.0))
		w_ang[i] = float(w_aim_ang[i])

		var want_fire := (not is_guigu) or guigu_held
		var ready := float(w_cds[i]) <= 0.0
		var ice_windup := show_fx and weapon_id == "weapon_ri_ice_blade" and float(w_cds[i]) <= ice_ready_time
		if want_fire and (ready or ice_windup) and not tgt.is_empty() and not manual_melee_miss:
			var w_path: String = str(w.get("path", fam_def.get("path", "moon")))
			var ess_cost: float = float(run.weapon_essence_cost(i, ws))
			if not ready:
				if bool(sim.can_spend_essence(ess_cost + reserve_for_slot)):
					sim.ice_blade_ready_slots = int(sim.ice_blade_ready_slots) | (1 << i)
				continue
			if bool(sim.can_spend_essence(ess_cost + reserve_for_slot)) and bool(sim._spend_essence(ess_cost, w_path)):
				w_cds[i] = float(ws["cooldown"])
				w_cd_max[i] = float(w_cds[i])
				var fire_ang: float = (aim_pt - ref_origin).angle()
				w_aim_ang[i] = fire_ang
				w_ang[i] = fire_ang
				ws["spread"] = float(ws.get("spread", 0.15)) * (0.42 if is_guigu else (0.60 if manual_aim else 0.72))
				WEAPON_KM.fire_weapon(sim, i, w, ws, {"pos": tgt["pos"], "aim_pos": aim_pt, "uid": tgt.get("uid", -1)})
				if bool(run.is_weapon_overcast(i)):
					sim._apply_overcast_backlash(i)
					if bool(sim.player_dead):
						return true
			else:
				var tried_auto := false
				if bool((run.cult as Dictionary).get("auto_stone", true)) and CULT_V2.get_equivalent_essence(run.cult) < ess_cost \
						and ess_cost + reserve_for_slot <= float((run.cult as Dictionary).get("zuida_zhenyuan", 440.0)) - CULT_V2.get_purified_essence(run.cult):
					tried_auto = bool(sim.try_stone_absorb(false))
				if not tried_auto and float(sim.brawl_cd) <= 0.0 and not bool(fam_def.get("utility", false)):
					var brawl_dir := ref_origin.direction_to(aim_pt)
					if brawl_dir.is_zero_approx():
						brawl_dir = facing
					if is_guigu or not (sim._nearest_enemy(ppos, 110.0) as Dictionary).is_empty():
						sim._try_stamina_brawl(brawl_dir)

	# A defensive opener (or a consumed attack Gu after fusion) still has fists.
	if not has_attack and not hold_fire and ch_mind > 2 and float(sim.brawl_cd) <= 0.0:
		if is_guigu and guigu_held:
			sim._try_stamina_brawl(ppos.direction_to(aim_world) if aim_world != Vector2.ZERO else facing)
		elif not is_guigu:
			var close: Dictionary = sim._nearest_enemy(ppos, 96.0)
			if not close.is_empty():
				sim._try_stamina_brawl(ppos.direction_to(close.pos))

	# 6. Killer Moves Cooldowns & Smart Auto-Cast
	var km_cd_mult := 1.0
	if not (run.dao_talents as Dictionary).is_empty():
		km_cd_mult += float(DAO.DAO_TALENT.aggregate_global_mods(run.dao_talents, run.defs.paths).get("km_cd_rate", 0.0))
	var km_cds: Dictionary = run.km_cooldowns
	for kid in km_cds.keys():
		km_cds[kid] = maxf(0.0, float(km_cds[kid]) - sdt * km_cd_mult)
	if not is_guigu and bool(run.auto_cast_km) and not hold_fire and not sim.is_channeling_km() and not (sim.enemies as Array).is_empty():
		# With no guard or poise, avoid starting a vulnerable channel in melee.
		if sim.km_channel_enabled and not run.killer_moves.is_empty() and (sim.elapsed >= sim.utility_guard_until or sim.utility_guard_rear_only) \
				and sim.mind_concurrency() < 4 and sim.has_enemy_in_range(ppos, 105.0):
			return false
		for idx in run.killer_moves.size():
			var km: Dictionary = run.killer_moves[idx]
			var kid: String = str(km["id"])
			if float(km_cds.get(kid, 0.0)) <= 0.0 and WEAPON_KM.should_auto_cast_km(sim, km):
				if sim.trigger_killer_move(idx, Vector2.ZERO, false):
					break
	return false
