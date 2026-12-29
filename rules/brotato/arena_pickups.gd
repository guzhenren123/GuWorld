extends RefCounted

const SWORDS = preload("res://rules/brotato/sword_gu.gd")


static func tick_pickups(sim, dt: float) -> void:
	var stats: Dictionary = sim.cached_stats
	var pull_r: float = sim.pickup_radius(stats)
	var pickups: Array = sim.pickups
	var ppos: Vector2 = sim.player_pos
	var run = sim.run
	for i in range(pickups.size() - 1, -1, -1):
		var pk: Dictionary = pickups[i]
		var pvel: Vector2 = pk.get("vel", Vector2.ZERO)
		var previous_pos: Vector2 = pk["pos"]
		var d := previous_pos.distance_to(ppos)
		if d <= pull_r or bool(pk.get("magnet", false)):
			pk["magnet"] = true
			var spd := 380.0 + maxf(0.0, pull_r - d) * 3.8
			pvel = pvel.move_toward(previous_pos.direction_to(ppos) * spd, 2200.0 * dt)
		else:
			pvel = pvel.move_toward(Vector2.ZERO, 320.0 * dt)
		pk["vel"] = pvel
		var next_pos := previous_pos + pvel * dt
		pk["pos"] = next_pos
		var closest := Geometry2D.get_closest_point_to_segment(ppos, previous_pos, next_pos)
		if closest.distance_squared_to(ppos) <= 24.0 * 24.0:
			var kind := str(pk["kind"])
			var val := int(pk["val"])
			if kind == "gold":
				collect_gold(sim, val)
				show_gold_pickup(sim, val)
			elif kind == "rough":
				(run.rough_stones as Array).append(pk["stone"])
				sim._spawn_float(ppos + Vector2(-22, -62), "顽石 +1", Color("d9b3ed"))
			elif kind == "fruit":
				SWORDS.feed(sim)
				var mhp := float(stats["max_hp"])
				var was_full := float(sim.hp) >= mhp - 0.1
				sim._heal_player(maxi(2, val))
				if int((run.insight as Dictionary).get("food", 0)) >= 25 and (run.rng as RandomNumberGenerator).randf() < 0.25:
					run.gold = int(run.gold) + 2
				var ts: Dictionary = sim.trait_state
				if int((run.insight as Dictionary).get("food", 0)) >= 100 and was_full and int(ts.get("food_hp_gained", 0)) < 2:
					ts["food_hp_gained"] = int(ts.get("food_hp_gained", 0)) + 1
					run.stats_bonus["stat_max_hp"] = int((run.stats_bonus as Dictionary).get("stat_max_hp", 0)) + 1
			pickups.remove_at(i)


static func show_gold_pickup(sim, value: int) -> void:
	# Merge only the short-lived notification. Every stone still pays out at contact.
	if not bool(sim.visual_fx_enabled):
		return
	var floats: Array = sim.fx_floats
	for i in range(floats.size() - 1, -1, -1):
		var label: Dictionary = floats[i]
		if not label.has("pickup_sum"):
			continue
		if float(label["max_left"]) - float(label["left"]) > 0.15:
			break
		label["pickup_sum"] = int(label["pickup_sum"]) + value
		label["text"] = "+%d 元石" % int(label["pickup_sum"])
		return
	if floats.size() < int(sim.FLOAT_LIMIT):
		sim._spawn_float((sim.player_pos as Vector2) + Vector2(-18, -46), "+%d 元石" % value, Color("f6dc8d"))
		(floats.back() as Dictionary)["pickup_sum"] = value


static func collect_gold(sim, value: int) -> void:
	var run = sim.run
	run.gold = int(run.gold) + value
	run.gain_xp(float(value) * 2.4)


static func damage_arena_prop(sim, prop: Dictionary, amount: float) -> void:
	if not bool(prop["alive"]) or amount <= 0.0:
		return
	prop["hp"] = float(prop["hp"]) - (1.0 if bool(prop.get("is_mine", false)) else amount)
	if float(prop["hp"]) <= 0.0:
		prop["alive"] = false
		sim.EVENTS.on_pillar_destroyed(sim, prop)


static func settle_wave_end_pickups(sim) -> void:
	var pickups: Array = sim.pickups
	for pickup in pickups:
		if str(pickup["kind"]) == "gold":
			collect_gold(sim, int(pickup["val"]))
		elif str(pickup["kind"]) == "rough":
			(sim.run.rough_stones as Array).append(pickup["stone"])
	pickups.clear()
