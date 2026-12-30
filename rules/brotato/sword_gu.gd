extends RefCounted

# A returning projectile (剑蛊) can hit on the way out and back. A commanded
# sword (飞剑蛊 or the sword right skill) deals damage only at its locked point.
const SOUL = preload("res://rules/brotato/soul_system.gd")
const SWORD := "weapon_ri_sword_gu"
const BLADE := "weapon_ri_blade_gu"
const FLYING := "weapon_ri_flying_sword"
const FORMS := ["青锋剑", "寒铁剑", "流霜剑", "青冥剑", "太虚剑"]
const TINT := [Color("83efd7"), Color("aecde9"), Color("97f2ff"), Color("79adff"), Color("ffdc96")]
const WINDUP := 0.16
const REST := 2.0
const MAX_BAIT := 3
enum Phase { APPROACH, LOCKED, RETURN, HOME }


static func has_gu(run, id: String) -> bool:
	return int(run.items.get(id, 0)) > 0


static func apply_haste(run, id: String, mods: Dictionary) -> void:
	var haste := 0.18 if has_gu(run, "item_ri_sword_haste_gu") else 0.0
	if id == FLYING:
		haste += 0.04 * SOUL.get_tier_index(float(run.soul.get("value", 10.0)))
	mods["path_aspd_pct"] = float(mods.get("path_aspd_pct", 0.0)) + haste


static func damage_bonus(run) -> float:
	if not has_gu(run, "item_ri_sword_damage_gu"):
		return 0.0
	return 0.06 + 0.02 * mini(8, floori(float(run.marks.get("sword", 0)) / 30.0))


static func melee_mult(run) -> float:
	if not has_gu(run, "item_ri_sword_might_gu"):
		return 1.0
	return 1.05 + 0.01 * mini(20, floori(float(run.marks.get("strength", 0)) / 10.0))


static func hone(sim) -> void:
	if not has_gu(sim.run, "item_ri_sword_hone_gu"):
		return
	var rt: Dictionary = sim.item_runtime
	var n := int(rt.get("hone_hits", 0))
	if n >= 18 or sim.elapsed < float(rt.get("hone_next", 0.0)):
		return
	rt.hone_next = sim.elapsed + 0.5
	rt.hone_hits = n + 1
	if (n + 1) % 6 == 0:
		var gain: int = sim.run.add_marks("sword", 2, "磨剑蛊")
		if gain > 0:
			sim._spawn_float(sim.player_pos + Vector2(0, -64), "磨剑 · 道痕 +%d" % gain, TINT[0])


static func close_reach(run, rank: int) -> float:
	return 115.0 + rank * 7.0 + (52.0 if has_gu(run, "item_ri_sword_reach_gu") else 0.0)


static func intent_charge(sim, slot: int) -> int:
	return int(sim.weapon_runtime.get("sword_intent_%d" % slot, 0))


static func close_cut(sim, slot: int, dir: Vector2, ws: Dictionary, opts: Dictionary) -> void:
	var rank := int(opts.rank)
	var rt: Dictionary = sim.weapon_runtime
	var intent := has_gu(sim.run, "item_ri_sword_intent_gu")
	var charge := intent_charge(sim, slot) if intent else 0
	if charge == 2:
		# The same cast can also launch 万剑归宗. Keep the echo on this cut alone.
		opts = opts.duplicate()
		# Take the pre-passive value: neither 剑伤 nor 大力挥剑 buffs this hit.
		opts.sword_intent = float(ws.base_damage) * float(ws.dao_mult) * float(ws.status_mult) * 0.75
	var power := float(ws.damage) * (1.32 + 0.18 * rank) * melee_mult(sim.run)
	var hits: int = sim._spawn_slash_arc(sim.player_pos, dir, close_reach(sim.run, rank), power,
		TINT[rank - 1], "sword", "res://art/mod/vfx/jade_sword_cut.png", opts)
	if hits > 0 and intent:
		rt["sword_intent_%d" % slot] = (charge + 1) % 3
	if hits > 0 and (not rt.has("sword_form") or charge == 2):
		rt.sword_form = rank
		var label: String = FORMS[rank - 1] + (" · 剑意" if charge == 2 else "")
		sim._spawn_float(sim.player_pos + Vector2(0, -42), label, TINT[rank - 1])


static func sweep(sim, radius: float, damage: float, opts: Dictionary, clear := false) -> void:
	if clear:
		sim.PROJECTILES.clear_enemy_bullets(sim, sim.player_pos, radius)
	sim._pulse_aoe(sim.player_pos, radius, damage * melee_mult(sim.run), TINT[0],
		"sword", 72.0, 0.0, 0.0, "sheet:sword_turn", opts)


static func orbit(center: Vector2, time: float, slot: int, blade: int, resting := false) -> Vector2:
	var angle := time * 2.35 + slot * 1.27 + blade * PI
	return center + Vector2.from_angle(angle) * (42.0 if resting else 79.0)


static func resting(sim, slot: int) -> bool:
	return float(sim.weapon_runtime.get("sword_rest_%d" % slot, 0.0)) > sim.elapsed


static func busy(sim, slot: int) -> bool:
	return resting(sim, slot) or sim.weapon_runtime.get("sword_flights", {}).has(slot)


static func feed(sim) -> void:
	if not has_gu(sim.run, "item_ri_sword_nurture_gu"):
		return
	var rt: Dictionary = sim.item_runtime
	for slot in sim.run.weapons.size():
		if sim.run.weapons[slot].id == FLYING and resting(sim, slot):
			sim.weapon_runtime.erase("sword_rest_%d" % slot)
			sim.weapon_cds[slot] = maxf(0.0, float(sim.weapon_cds[slot]) - REST)
			sim.weapon_cd_max[slot] = maxf(0.0, float(sim.weapon_cd_max[slot]) - REST)
			sim._spawn_float(sim.player_pos + Vector2(0, -52), "养剑 · 出鞘", TINT[0])
			return
	var bait := int(rt.get("sword_bait", 2))
	if bait < MAX_BAIT:
		rt.sword_bait = bait + 1
		sim._spawn_float(sim.player_pos + Vector2(0, -52), "剑饵 %d/%d" % [bait + 1, MAX_BAIT], TINT[0])


static func _wear(sim, slot: int) -> void:
	var key := "sword_wear_%d" % slot
	var rt: Dictionary = sim.weapon_runtime
	rt[key] = (int(rt.get(key, 0)) + 1) % 6
	if rt[key] != 0:
		return
	var bait := int(sim.item_runtime.get("sword_bait", 2))
	if has_gu(sim.run, "item_ri_sword_nurture_gu") and bait > 0:
		sim.item_runtime.sword_bait = bait - 1
		sim._spawn_float(sim.player_pos + Vector2(0, -52), "养剑 · 余饵 %d" % (bait - 1), TINT[0])
		return
	sim.weapon_cds[slot] += REST
	sim.weapon_cd_max[slot] = sim.weapon_cds[slot]
	rt["sword_rest_%d" % slot] = sim.elapsed + REST
	sim._spawn_float(sim.player_pos + Vector2(0, -52), "歇剑", TINT[1])


# Select before spending essence. Manual aim expresses a preference among
# reachable enemies; no free shot at empty ground and no out-of-range lock.
static func target_for(sim, reach: float, aim: Vector2) -> Dictionary:
	var center: Vector2 = sim.player_pos
	var best: Dictionary = {}
	var score := INF
	if aim == Vector2.ZERO:
		best = sim._nearest_enemy(center, reach)
	else:
		for foe in sim.enemies:
			if float(foe.hp) <= 0.0 or center.distance_squared_to(foe.pos) > reach * reach:
				continue
			var d := aim.distance_squared_to(foe.pos)
			if d < score:
				score = d
				best = foe
	if best.is_empty():
		best = sim._nearest_pillar_target(center, reach)
	return best


static func launch(sim, slot: int, target: Dictionary, ws: Dictionary, damage: float, opts: Dictionary) -> void:
	if target.is_empty() or busy(sim, slot):
		return
	var run = sim.run
	sim.sword_owners[slot] = run.weapons[slot]
	var slash := has_gu(run, "item_ri_sword_slash_gu")
	var blades := []
	var reach := float(ws.range)
	var count := 2 if has_gu(run, "item_ri_sword_heart_gu") else 1
	for i in count:
		var victim := target
		if i > 0:
			var other: Dictionary = sim._nearest_enemy(sim.player_pos, reach, int(target.get("uid", -1)))
			if not other.is_empty():
				victim = other
		var pos := orbit(sim.player_pos, sim.elapsed, slot, i)
		blades.append({"uid": int(victim.get("uid", -1)), "point": victim.pos,
			"pos": pos, "dir": pos.direction_to(victim.pos), "phase": Phase.APPROACH,
			"until": sim.elapsed + 0.75})
	if not sim.weapon_runtime.has("sword_flights"):
		sim.weapon_runtime.sword_flights = {}
	sim.weapon_runtime.sword_flights[slot] = {
		"blades": blades, "opts": opts, "worn": false, "speed": float(ws.projectile_speed),
		"damage": damage * (1.15 if slash else 1.0), "radius": 62.0 + 4.0 * int(opts.rank) + (25.0 if slash else 0.0),
	}


static func _victim(sim, blade: Dictionary) -> Dictionary:
	if blade.uid == -1:
		for pillar in sim.event_state.get("pillars", []):
			if pillar.alive and pillar.pos == blade.point:
				return pillar
	else:
		for foe in sim.enemies:
			if foe.uid == blade.uid and float(foe.hp) > 0.0:
				return foe
	return {}


static func sync_slots(sim) -> void:
	# Two copies can have identical IDs and ranks. A replacement must not
	# inherit the previous blade's lock, rest timer or sword intent.
	# If an earlier slot is removed, migrate surviving weapon references atomically
	# to their new indices instead of dropping their wear/rest/flight state.
	if sim.sword_owners.is_empty():
		return
	var rt: Dictionary = sim.weapon_runtime
	var weapons: Array = sim.run.weapons
	var old_owners: Dictionary = sim.sword_owners.duplicate()
	var old_flights: Dictionary = rt.get("sword_flights", {}).duplicate()
	var old_prefixes := {}
	var prefixes: Array[String] = ["sword_rest_", "sword_wear_", "sword_intent_", "sw_arr_"]
	for prefix: String in prefixes:
		var bucket := {}
		for slot in old_owners:
			var k: String = prefix + str(slot)
			if rt.has(k):
				bucket[slot] = rt[k]
				rt.erase(k)
		old_prefixes[prefix] = bucket
	var new_owners := {}
	var new_flights := {}
	var relocated := {}
	var occupied := {}
	for slot in old_owners:
		var owner: Variant = old_owners[slot]
		var target := -1
		if slot < weapons.size() and is_same(owner, weapons[slot]):
			target = slot
		else:
			for i in weapons.size():
				if is_same(owner, weapons[i]):
					target = i
					break
		if target >= 0:
			new_owners[target] = owner
			occupied[target] = true
			if target != slot:
				relocated[slot] = target
			if old_flights.has(slot):
				new_flights[target] = old_flights[slot]
			for prefix in prefixes:
				if (old_prefixes[prefix] as Dictionary).has(slot):
					rt[prefix + str(target)] = old_prefixes[prefix][slot]
	# Shift cooldown arrays only for genuinely in-place replaced indices;
	# never wipe an unrelated weapon's cooldown when an earlier slot was removed.
	var old_cds: Array = sim.weapon_cds.duplicate()
	var old_cd_max: Array = sim.weapon_cd_max.duplicate()
	var same_size: bool = sim.weapon_cds.size() == weapons.size()
	for slot in old_owners:
		if same_size and not new_owners.has(slot) and not occupied.has(slot) and slot < sim.weapon_cds.size():
			sim.weapon_cds[slot] = 0.0
			sim.weapon_cd_max[slot] = 0.0
	for old_slot in relocated:
		var new_slot: int = relocated[old_slot]
		if old_slot < old_cds.size() and new_slot < sim.weapon_cds.size():
			sim.weapon_cds[new_slot] = old_cds[old_slot]
			sim.weapon_cd_max[new_slot] = old_cd_max[old_slot]
	sim.sword_owners = new_owners
	if new_flights.is_empty():
		rt.erase("sword_flights")
	else:
		rt["sword_flights"] = new_flights


static func tick(sim, dt: float) -> void:
	sync_slots(sim)
	if not sim.weapon_runtime.has("sword_flights"):
		return
	var flights: Dictionary = sim.weapon_runtime.sword_flights
	for slot in flights.keys():
		var flight: Dictionary = flights[slot]
		if slot >= sim.run.weapons.size() or sim.run.weapons[slot].id != flight.opts.gu_id:
			flights.erase(slot)
			continue
		var home := true
		for i in flight.blades.size():
			var blade: Dictionary = flight.blades[i]
			if blade.phase == Phase.HOME:
				continue
			_step_blade(sim, slot, flight, blade, i, dt)
			if blade.phase != Phase.HOME:
				home = false
		if home:
			flights.erase(slot)
	if flights.is_empty():
		sim.weapon_runtime.erase("sword_flights")


static func _step_blade(sim, slot: int, flight: Dictionary, blade: Dictionary, i: int, dt: float) -> void:
	var pos: Vector2 = blade.pos
	var travel := float(flight.speed) * dt
	if blade.phase == Phase.RETURN:
		var dest := orbit(sim.player_pos, sim.elapsed, slot, i, resting(sim, slot))
		blade.dir = pos.direction_to(dest)
		blade.pos = pos.move_toward(dest, travel * (1.44 if has_gu(sim.run, "item_ri_sword_scabbard") else 1.2))
		if blade.pos == dest:
			blade.phase = Phase.HOME
		return
	var target := _victim(sim, blade)
	if target.is_empty():
		blade.phase = Phase.RETURN
		return
	if blade.phase == Phase.APPROACH:
		if sim.elapsed >= blade.until:
			blade.phase = Phase.RETURN
			return
		blade.point = target.pos
		blade.dir = pos.direction_to(blade.point)
		blade.pos = pos.move_toward(blade.point, travel)
		if blade.pos == blade.point:
			blade.phase = Phase.LOCKED
			blade.until = sim.elapsed + WINDUP
		return
	# Track the target's life but never move the committed circle after lock.
	if sim.elapsed >= blade.until:
		blade.phase = Phase.RETURN
		sim._pulse_aoe(blade.point, flight.radius, flight.damage * (1.0 if i == 0 else 0.55),
			TINT[0], "sword", 0.0, 0.0, 0.0, "sheet:sword_turn", flight.opts)
		if not flight.worn and flight.opts.gu_id == FLYING:
			flight.worn = true
			_wear(sim, slot)
