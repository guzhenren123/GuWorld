extends SceneTree

const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const Arena = preload("res://rules/brotato/arena_sim.gd")
const Weapons = preload("res://rules/brotato/weapon_and_km.gd")
const HERO := "character_ri_fang_yuan_proto"
const SECONDS := 8
const TARGET_HP := 200000.0


func _initialize() -> void:
	var catalog := Catalog.new()
	if not catalog.load_all():
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var suffix := args[0] if not args.is_empty() else ""
	if not suffix.is_empty() and not suffix.is_valid_filename():
		quit(1)
		return
	var report := "user://balance-arsenal%s.jsonl" % (("-" + suffix) if not suffix.is_empty() else "")
	var file := FileAccess.open(report, FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	var failures := 0
	var attack_probes := 0
	for weapon in catalog.weapons:
		if bool(weapon.get("utility", false)):
			continue
		for rank in range(1, 5):
			attack_probes += 1
			var row := probe_weapon(catalog, weapon, rank)
			failures += int(not bool(row["ok"]))
			file.store_line(JSON.stringify(row))
	for move in catalog.killer_moves:
		var row := probe_move(catalog, move)
		failures += int(not bool(row["ok"]))
		file.store_line(JSON.stringify(row))
	print("ARSENAL ", attack_probes, " weapon/rank probes, ",
		catalog.killer_moves.size(), " killer moves, ", failures, " failed. ",
		ProjectSettings.globalize_path(report))
	quit(int(failures > 0))


func probe_weapon(catalog: Catalog, weapon: Dictionary, rank: int) -> Dictionary:
	var run := Run.new(catalog, HERO, weapon["id"], "qingmao", 73)
	run.weapons[0]["tier"] = rank - 1
	run.cult["zhuanshu"] = rank
	var stats := run.effective_weapon_stats(0, run.compute_stats())
	var spacing := minf(116.0, float(stats["range"]) * 0.58)
	var group_dps := measure_weapon(run, spacing, false) / SECONDS
	var single_run := Run.new(catalog, HERO, weapon["id"], "qingmao", 73)
	single_run.weapons[0]["tier"] = rank - 1
	single_run.cult["zhuanshu"] = rank
	var single_dps := measure_weapon(single_run, spacing, true) / SECONDS
	var cost := run.weapon_essence_cost(0, stats)
	return {"kind": "weapon", "id": weapon["id"], "rank": rank, "single_dps": single_dps,
		"group_dps": group_dps, "essence_per_cast": cost, "ok": is_finite(group_dps) and group_dps > 0.0
			and is_finite(single_dps) and single_dps > 0.0}


func measure_weapon(run: Run, spacing: float, single: bool) -> float:
	var sim := make_arena(run)
	var targets := make_targets(sim, spacing)
	if single:
		sim.enemies.resize(1)
		targets.resize(1)
	var anchor: Vector2 = targets[0]["pos"]
	for tick in range(SECONDS * 60):
		run.cult["zhenyuan"] = run.cult["zuida_zhenyuan"]
		if single:
			targets[0]["pos"] = anchor
			targets[0]["kb_vel"] = Vector2.ZERO
			targets[0]["vel"] = Vector2.ZERO
		sim.step(1.0 / 60.0)
	return damage_to(targets)


func probe_move(catalog: Catalog, move: Dictionary) -> Dictionary:
	var run := Run.new(catalog, HERO, "", "qingmao", 73)
	run.weapons.clear()
	run.cult["zhuanshu"] = 3
	var sim := make_arena(run)
	var targets := make_targets(sim, 110.0)
	var cost := Weapons.killer_move_cost(run.cult, move)
	var cast: Dictionary = Weapons.cast_killer_move(sim, move)
	for tick in range(SECONDS * 60):
		sim.step(1.0 / 60.0)
	return {"kind": "killer_move", "id": move["id"], "damage": damage_to(targets),
		"essence": cost, "cooldown": run.km_cooldowns.get(move["id"], 0.0),
		"ok": bool(cast.get("ok", false)) and is_finite(damage_to(targets))}


func make_arena(run: Run) -> Arena:
	run.auto_cast_km = false
	run.cult["zuida_zhenyuan"] = 1500.0
	var sim := Arena.new(run)
	sim.visual_fx_enabled = false
	sim.spawn_acc = -999.0
	sim.event_state["pillars"].clear()
	return sim


func make_targets(sim: Arena, spacing: float) -> Array[Dictionary]:
	var targets: Array[Dictionary] = []
	for offset in [Vector2(spacing, 0), Vector2(spacing + 48, 8), Vector2(spacing * 0.68, 52),
			Vector2(spacing * 0.74, -55), Vector2(-spacing, 0)]:
		sim._spawn_enemy({"kind": "rush", "hp": TARGET_HP, "speed": 0.0, "attacks": []}, false)
		var enemy: Dictionary = sim.enemies.back()
		enemy["hp"] = TARGET_HP
		enemy["max_hp"] = TARGET_HP
		enemy["pos"] = sim.player_pos + offset
		enemy["spawn_t"] = 0.0
		targets.append(enemy)
	return targets


func damage_to(targets: Array[Dictionary]) -> float:
	var damage := 0.0
	for enemy in targets:
		damage += TARGET_HP - float(enemy["hp"])
	return damage
