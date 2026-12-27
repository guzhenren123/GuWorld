extends SceneTree

const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const Arena = preload("res://rules/brotato/arena_sim.gd")
const HERO := "character_ri_fang_yuan_proto"
const WAVES := [1, 5, 10, 15, 20]
const WEAPONS := ["weapon_ri_moon_blade", "weapon_ri_ice_blade", "weapon_ri_white_boar_gu"]
const DT := 1.0 / 60.0
const TIME_LIMIT := 36


func _initialize() -> void:
	var catalog := Catalog.new()
	var args := OS.get_cmdline_user_args()
	var label := args[0] if not args.is_empty() else "latest"
	if not label.is_valid_filename() or not catalog.load_all():
		quit(1)
		return
	var path := "user://balance-monsters-%s.jsonl" % label
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	var failures := 0
	for wave in WAVES:
		for map in catalog.arenas:
			var run := Run.new(catalog, HERO, WEAPONS[0], str(map["id"]), 81)
			run.wave = wave
			var sim := Arena.new(run)
			for monster in map["enemies"]:
				var row := measure_health(sim, monster)
				file.store_line(JSON.stringify(row))
				failures += int(float(row["hp"]) <= 0.0)
		for weapon in WEAPONS:
			var target_types := ["rush", "elite"] if wave == 1 else ["rush", "elite", "boss"]
			for kind in target_types:
				var row := measure_kill(catalog, weapon, wave, kind)
				file.store_line(JSON.stringify(row))
				failures += int(float(row["hp"]) <= 0.0 or float(row["damage"]) <= 0.0)
	file.flush()
	print("MONSTERS ", failures, " failed. ", ProjectSettings.globalize_path(path))
	quit(int(failures > 0))


func measure_health(sim: Arena, template: Dictionary) -> Dictionary:
	var innate_elite: bool = template.get("kind", "") == "elite"
	var health := 0.0
	var promoted_health := 0.0
	for attempt in range(128):
		sim._spawn_enemy(template, false)
		var enemy: Dictionary = sim.enemies.pop_back()
		if not bool(enemy["is_elite"]) or innate_elite:
			health = float(enemy["max_hp"])
		else:
			promoted_health = float(enemy["max_hp"])
		if health > 0.0 and (innate_elite or promoted_health > 0.0):
			break
	return {"type": "health", "arena": sim.run.arena_id, "name": template["name"], "kind": template["kind"],
		"wave": sim.run.wave, "hp": health, "promoted_hp": promoted_health}


func measure_kill(catalog: Catalog, weapon: String, wave: int, kind: String) -> Dictionary:
	var run := Run.new(catalog, HERO, weapon, "qingmao", 81)
	run.wave = wave
	var tier := mini(3, wave / 5 - 1) if wave >= 5 else 0
	run.weapons[0]["tier"] = tier
	run.cult["zhuanshu"] = tier + 1
	run.cult["zuida_zhenyuan"] = 1200.0
	for extra in range(0 if wave == 1 else mini(5, wave / 5 + 1)):
		run.add_weapon(weapon, tier)
	var sim := Arena.new(run)
	sim.visual_fx_enabled = false
	sim.event_state["pillars"].clear()
	sim.event_state["hazards"].clear()
	sim.event_state["major_ready"] = false
	if kind == "boss":
		sim.elapsed = sim.wave_duration * 0.49
		sim._tick_spawner(0.0)
		sim.elapsed = 0.0
	else:
		var roster: Array = run.arena["enemies"]
		var template: Dictionary = roster[0] if kind == "rush" else roster[3]
		while sim.enemies.is_empty():
			sim._spawn_enemy(template, false)
			if kind == "rush" and bool(sim.enemies[0]["is_elite"]):
				sim.enemies.clear()
	sim.spawn_acc = -999.0
	sim.boss_spawned = true
	if sim.enemies.is_empty():
		return {"type": "kill", "wave": wave, "weapon": weapon, "kind": kind, "hp": 0, "damage": 0}
	var target: Dictionary = sim.enemies.back()
	var anchor := sim.player_pos + Vector2(95, 0)
	target["speed"] = 0.0
	target["attacks"] = []
	target["spawn_t"] = 0.0
	var initial_hp: float = target["max_hp"]
	var seconds := -1.0
	for tick in range(TIME_LIMIT * 60):
		target["pos"] = anchor
		target["kb_vel"] = Vector2.ZERO
		target["vel"] = Vector2.ZERO
		run.cult["zhenyuan"] = run.cult["zuida_zhenyuan"]
		sim.time_left = maxf(1.0, sim.time_left)
		sim.step(DT)
		if float(target["hp"]) <= 0.0:
			seconds = float(tick + 1) * DT
			break
	return {"type": "kill", "wave": wave, "weapon": weapon, "kind": kind, "hp": initial_hp, "ttk": seconds,
		"damage": initial_hp - maxf(0.0, float(target["hp"])), "slots": run.weapons.size(), "tier": tier + 1}
