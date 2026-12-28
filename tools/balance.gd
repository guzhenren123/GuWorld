extends SceneTree

const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const Arena = preload("res://rules/brotato/arena_sim.gd")
const Cult = preload("res://rules/brotato/cultivation_v2.gd")
const DT := 1.0 / 60.0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var label := args[0] if args.size() > 0 else "latest"
	var seed := int(args[1]) if args.size() > 1 else 31
	var policy := args[2] if args.size() > 2 else "balanced"
	var minimum := int(args[3]) if args.size() > 3 else 0
	var stride := maxi(1, int(args[4])) if args.size() > 4 else 1
	var difficulty_id := args[5] if args.size() > 5 else Run.DIFFICULTY.STANDARD
	if not label.is_valid_filename() or policy not in ["balanced", "offense", "craft"] or not Run.DIFFICULTY.ORDER.has(difficulty_id):
		push_error("Usage: -- <report-name> <seed> <balanced|offense|craft> [start-index] [stride] [easy|standard|hard|inferno]")
		quit(1)
		return
	var catalog := Catalog.new()
	if not catalog.load_all():
		quit(1)
		return
	var file := FileAccess.open("user://balance-" + label + ".jsonl", FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	for index in range(minimum, catalog.characters.size() * catalog.arenas.size(), stride):
		var character: Dictionary = catalog.characters[index % catalog.characters.size()]
		var arena: Dictionary = catalog.arenas[index / catalog.characters.size()]
		var row := play_run(catalog, character, arena, seed + index * 97, policy, difficulty_id)
		file.store_line(JSON.stringify(row))
		file.flush()
		print("%s %s %s W%d boss=%d weapons=%d rank=%d" % [
			policy, character["id"], arena["id"], row["reached"], row["bosses"], row["slots"], row["rank"]])
	print("REPORT ", ProjectSettings.globalize_path("user://balance-" + label + ".jsonl"))
	quit(0)


func play_run(catalog: Catalog, character: Dictionary, arena: Dictionary, seed: int, policy: String,
		difficulty_id: String = Run.DIFFICULTY.STANDARD) -> Dictionary:
	var choices: Array = character["starting_weapons"]
	var starter := str(choices[seed % choices.size()])
	var run := Run.new(catalog, character["id"], starter, arena["id"], seed, difficulty_id)
	run.awakening_pending = false
	if character["awakening_mode"] == "fixed_extreme":
		run.cult["main_path"] = str(character.get("tizhi_path", run.cult["main_path"]))
	run.cult["main_path_locked"] = policy != "offense"
	run.auto_cast_km = true
	var waves: Array = []
	var boss_kills := 0
	var final_boss := false
	var wins := 0
	for wave in range(1, run.max_waves + 1):
		run.wave = wave
		var sim := Arena.new(run)
		sim.km_channel_enabled = true
		sim.visual_fx_enabled = false
		var boss_seen := false
		var boss_killed := false
		var dry_time := 0.0
		var movement := Vector2.ZERO
		var dash := false
		var tick := 0
		var before_gold := run.gold
		var slots := run.weapons.size()
		var budget := ceili(sim.wave_duration * 60) + 1800
		while not sim.wave_over and not sim.player_dead and tick < budget:
			if tick % 6 == 0:
				var controls := choose_movement(sim, policy, seed)
				movement = controls[0]
				dash = controls[1]
				if Arena.WILD_GU.nearest(sim) >= 0 and not Arena.WILD_GU.refining(sim):
					Arena.WILD_GU.try_refine(sim)
				if sim.gu_momentum >= 60.0 and sim.right_skill_cd <= 0.0 and not sim.enemies.is_empty():
					var nearest: Dictionary = sim.enemies[0]
					var best_d := (nearest["pos"] as Vector2).distance_squared_to(sim.player_pos)
					for en in sim.enemies:
						var dd := (en["pos"] as Vector2).distance_squared_to(sim.player_pos)
						if dd < best_d:
							best_d = dd
							nearest = en
					sim.trigger_right_skill(nearest["pos"])
				if dash:
					sim.trigger_defense_gu()
				if sim.divine_charge >= 100.0:
					sim.trigger_divine_skill(-1)
			sim.step(DT, movement, false, Vector2.ZERO, dash)
			if sim.player_dead:
				var rewound = sim.rewind_with_cicada()
				if rewound != null:
					sim = rewound
					budget += ceili(sim.wave_duration * 60)
					dry_time = 0.0
					boss_seen = false
					boss_killed = false
			if float(run.cult["zhenyuan"]) < 15.0:
				dry_time += DT
			if sim.boss_spawned and not sim.wave_over and not boss_killed:
				var active_boss := false
				for enemy in sim.enemies:
					if bool(enemy.get("is_boss", false)):
						active_boss = true
						break
				boss_killed = boss_seen and not active_boss
				boss_seen = boss_seen or active_boss
			tick += 1
		if boss_killed:
			boss_kills += 1
			final_boss = wave == run.max_waves
		if not sim.player_dead and sim.wave_over:
			wins += 1
			run.finish_wave({"kills": run.wave_kills})
		var spent := 0
		if not sim.player_dead and sim.wave_over and wave < run.max_waves:
			var pre_shop := run.gold
			prepare(run, policy)
			spent = pre_shop - run.gold
		waves.append({"wave": wave, "hp_fraction": sim.hp / float(sim.cached_stats["max_hp"]),
			"kills": run.wave_kills, "boss": boss_killed, "dry_seconds": dry_time, "slots": slots,
			"gold_net": run.gold - before_gold + spent, "shop_net": spent, "level": run.level,
			"rank": int(run.cult["zhuanshu"]), "stones": run.rough_stones.size()})
		if sim.player_dead or not sim.wave_over:
			break
	return {"character": character["id"], "arena": arena["id"], "seed": seed, "starter": starter,
		"policy": policy, "difficulty": run.difficulty_id, "win": wins == run.max_waves, "reached": run.wave, "cleared": wins,
		"bosses": boss_kills, "final_boss": final_boss, "slots": run.weapons.size(),
		"rank": run.cult["zhuanshu"], "gold": run.gold, "waves": waves}


func choose_movement(sim: Arena, policy: String, seed: int) -> Array:
	var center := sim.arena_rect.size * 0.5
	var offset := sim.player_pos - center
	var radial := offset.normalized() if offset.length() > 20.0 else Vector2.RIGHT
	var clockwise := 1.0 if seed % 2 == 0 else -1.0
	var move := radial.orthogonal() * clockwise * 0.72
	move -= radial * clampf((offset.length() - 220.0) / 105.0, -0.75, 1.6)
	var danger := false
	var target: Dictionary = {}
	var target_dist := INF
	var preferred := 126.0 if policy == "offense" else 174.0
	var melee_slots := 0
	for weapon in sim.run.weapons:
		if sim.run.defs.weapons_by_id[weapon["id"]].get("kind", "") == "melee":
			melee_slots += 1
	if melee_slots * 2 >= sim.run.weapons.size():
		preferred = 98.0
	for enemy in sim.enemies:
		var away := sim.player_pos - (enemy["pos"] as Vector2)
		var distance := away.length()
		if distance < target_dist:
			target = enemy
			target_dist = distance
		if distance < 100.0 and distance > 0.1:
			move += away.normalized() * (1.0 - distance / 100.0) * 1.25
			danger = danger or distance < 33.0 + float(enemy["radius"])
	for shot in sim.enemy_shots:
		var relative := sim.player_pos - (shot["pos"] as Vector2)
		if relative.length_squared() > 120.0 * 120.0:
			continue
		var dir := (shot["vel"] as Vector2).normalized()
		if relative.dot(dir) > -4.0 and absf(relative.cross(dir)) < 40.0:
			var side := dir.orthogonal()
			move += side * (1.2 if relative.dot(side) >= 0.0 else -1.2)
			danger = danger or relative.length_squared() < 65.0 * 65.0
	if not target.is_empty() and target_dist > preferred:
		move += sim.player_pos.direction_to(target["pos"]) * minf((target_dist - preferred) / 160.0, 1.1)
	return [move.limit_length(), danger]


func prepare(run: Run, policy: String) -> void:
	while run.pending_levelups > 0:
		var chosen := 0
		var best := -INF
		var priority := {"stat_max_hp": 1.0, "stat_armor": 2.1, "stat_hp_regeneration": 1.1,
			"stat_attack_speed": 0.8, "stat_percent_damage": 0.95, "stat_speed": 0.8, "stat_life_steal": 1.1}
		for i in range(run.levelup_choices.size()):
			var option: Dictionary = run.levelup_choices[i]
			var score := float(priority.get(option.get("stat", ""), 0.5)) * float(option.get("value", 1))
			if score > best:
				best = score
				chosen = i
		if not run.pick_levelup_stat(chosen):
			break
	while run.insight_pending_levels > 0:
		var offers: Array = run.insight_offers
		if offers.is_empty():
			break
		if not bool(run.pick_level_insight(str(offers[0])).get("ok", false)):
			break
	if policy == "craft" or (policy == "balanced" and run.weapons.size() >= 3):
		run.shop_push_cultivation()
		var luck := int(run.compute_stats().get("luck", 0))
		while Cult.can_invest_breakthrough(run.cult):
			if not bool(Cult.invest_breakthrough_essence(run.cult, 120.0, luck).get("ok", false)):
				break
			if Cult.can_breakthrough(run.cult):
				break
		var result := Cult.attempt_rank_breakthrough(run.cult)
		if bool(result.get("ok", false)):
			run.pending_perk_pick = true
	if run.pending_perk_pick:
		for perk in ["ningyuan", "yongquan", "houji", "yizhan"]:
			if not (run.cult.get("perks", []) as Array).has(perk):
				run.apply_breakthrough_perk(perk)
				break
	if float(run.cult.get("yali", 0.0)) >= 90.0 and int(run.items.get("item_ri_eternal_aperture_gu", 0)) == 0:
		var quote := run.extreme_suppression_quote()
		if bool(quote["available"]) and run.gold >= int(quote["cost"]):
			run.shop_suppress_extreme_pressure()
		elif run.can_buy_aperture_item("item_ri_eternal_aperture_gu"):
			run.buy_aperture_item("item_ri_eternal_aperture_gu")
	for pass_index in range(2):
		if pass_index > 0 and (run.gold < 35 or (run.weapons.size() >= 6 and policy != "offense")):
			break
		if pass_index > 0 and not run.reroll_shop():
			break
		for slot in range(run.shop_offers.size()):
			var offer: Dictionary = run.shop_offers[slot]
			if offer.get("kind", "") == "weapon":
				run.buy_offer(slot)
		for slot in range(run.shop_offers.size()):
			var offer: Dictionary = run.shop_offers[slot]
			if offer.get("kind", "") == "item" and run.gold - int(offer["price"]) >= (15 if run.weapons.size() < 4 else 5):
				run.buy_offer(slot)
	while not run.rough_stones.is_empty():
		if run.weapons.size() >= 5:
			run.open_rough_stone()
		else:
			run.sell_rough_stone()
	if policy == "craft" and run.weapons.size() >= 4 and run.gold > 80:
		for grade in ["lower", "middle", "higher"]:
			var offer := run.buy_rough_stone(grade)
			if bool(offer["ok"]):
				run.open_rough_stone()
				break
