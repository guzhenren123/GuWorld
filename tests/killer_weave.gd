extends SceneTree

const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const Arena = preload("res://rules/brotato/arena_sim.gd")
const Snapshot = preload("res://rules/brotato/arena_snapshot.gd")
const Weave = preload("res://rules/brotato/killer_weave.gd")
const Combat = preload("res://rules/brotato/woven_combat.gd")
const Cast = preload("res://rules/brotato/weapon_and_km.gd")
const Cult = preload("res://rules/brotato/cultivation_v2.gd")
const FIRE := "weapon_ri_fire_snake"
const ICE := "weapon_ri_ice_blade"
const WIND := "item_ri_fierce_wind_gu"
const WATER := "item_ri_control_water"
const TIME := "item_ri_time_support_gu"
const SPACE := "item_ri_space_support_gu"
const LOTUS := "item_ri_heavenly_essence_lotus"
const SPIRIT := "item_ri_soul_beast_command_gu_proto"
const SHARP := "item_ri_sword_sharpener"
const DASH := "item_ri_space_focus_gu"
const KILL := "item_ri_enslavement_focus_gu"
const THUNDER := "item_ri_light_focus_gu"
const Graph = preload("res://rules/brotato/weave_graph.gd")
const Planner = preload("res://rules/brotato/weave_planner.gd")
const Links = preload("res://rules/brotato/weave_links.gd")
const Canon = preload("res://rules/brotato/canon_combat.gd")

var defs := Catalog.new()
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func _initialize() -> void:
	check(defs.load_all(), "catalog")
	_catalog()
	_formulas()
	_persistence()
	_sequence()
	_effects()
	_ambush()
	_gu_effects()
	_auto_and_manual()
	_canvas_rules()
	_canvas_combat()
	_reserve()
	_planner()
	_link_guide()
	_forecast()
	_suspended()
	_corrupt_jobs()
	print("killer_weave checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _run() -> Run:
	var run := Run.new(defs, defs.characters[0].id, FIRE, defs.arenas[0].id, 1234)
	run.soul.value = 500.0
	run.cult.zhuanshu = 4
	run.cult.zhenyuan = 350.0
	run.cult.zuida_zhenyuan = 400.0
	run.awakening_pending = false
	check(run.add_weapon(ICE), "equip ice")
	for id in [WIND, WATER, TIME, SPACE, LOTUS, SPIRIT, SHARP]:
		check(run.add_item(id), "obtain " + id)
	return run


func _arena(run: Run) -> Arena:
	var sim := Arena.new(run)
	sim.km_channel_enabled = false
	run.cult.zhenyuan = 350.0
	run.cult.purified_essence = 0.0
	sim._spawn_enemy({"hp": 3000.0, "speed": 0.0}, false)
	sim.enemies[0].pos = sim.player_pos + Vector2.RIGHT * 90
	return sim


func _catalog() -> void:
	var run := _run()
	var active := {}
	var passive := {}
	var ids := defs.weapons_by_id.duplicate()
	ids.merge(defs.items_by_id)
	for id in ids:
		if not Weave.eligible(run, id):
			continue
		var tag := Weave.nature(run, id)
		check(Weave.NATURES.has(tag), "mapped nature " + id)
		var role := Weave.role(run, id)
		var sample := [id, FIRE]
		if role in Weave.ACTIVE:
			active[tag] = id
			sample = [WIND, id]
		elif role == "并催":
			sample.append(ICE)
		elif role == "伏招":
			sample = [FIRE, id, ICE]
		elif role in ["常驻", "增幅"]:
			passive[tag] = id
		var km := Weave.build(run, 0, sample)
		check(km.error == "" and km.icon == Weave.definition(run, km.steps[0].gu).icon and km.name != "", "valid example " + id)
		check(Combat.resolve(run, km.steps[0], run.compute_stats(), 1.0).damage > 0, "scaling " + id)
	for id in Weave.OPERATORS.keys() + Weave.SUMMONERS + Weave.GU_NATURE.keys() + Weave.GU_FORMS.keys() + Weave.TRIGGERS.keys():
		check(ids.has(id), "existing Gu " + id)
	for key in Weave.LINKS:
		var pair := [active[key[1]], active[key[0]]]
		var plan := Weave.build(run, 0, pair)
		check(plan.steps[1].links.has(Weave.LINKS[key]), "reachable pair " + key)
	for key in Weave.TRIADS:
		var sample := [passive[key[0]], active[key[1]], active[key[2]]]
		var plan := Weave.build(run, 0, sample)
		check(plan.steps[1].links.has(Weave.TRIADS[key]), "reachable triple " + key)


func _formulas() -> void:
	var run := _run()
	for bad in [[], [FIRE], [WIND, TIME], [FIRE, WIND], [FIRE, TIME], [SPACE, FIRE],
			[FIRE, FIRE], [FIRE, "missing"], [FIRE, "item_ri_liquor_sweet_wine"], [ICE, 0],
			[TIME, "item_ri_rule_two_gu", FIRE], [WIND, TIME, SPACE, FIRE, ICE, SPIRIT, LOTUS]]:
		check(run.record_killer_move(0, bad) != "", "reject " + str(bad))
	check(run.record_killer_move(3, [FIRE, ICE]) != "", "invalid slot")
	check(run.record_killer_move(0, ["item_ri_light_focus_gu", FIRE]) != "", "no free Gu")
	var a := Weave.build(run, 0, [WIND, FIRE, ICE])
	var b := Weave.build(run, 0, [FIRE, WIND, ICE])
	check(a.steps[0].effects.has("size") and not b.steps[0].effects.has("size"), "enhancement applies only right")
	check(a.steps[1].effects == b.steps[1].effects and a.essence_cost > b.essence_cost, "shared right modifier costs per hit")
	check(a.steps[1].links.has(Weave.LINKS["炎霜"]) and a.steps[1].effects.burn == 0.32, "previous nature reacts")
	var c := Weave.build(run, 0, [FIRE, ICE, WATER, LOTUS])
	check(c.steps[0].effects.has("save") and not c.steps[2].effects.has("burn"), "passive global and carry only one")
	check(run.record_killer_move(0, [FIRE, LOTUS]) == "", "record passive")
	check(run.record_killer_move(1, [LOTUS, FIRE]) != "", "equivalent formula rejected")
	check(run.record_killer_move(1, [ICE, FIRE]) == "" and run.record_killer_move(2, [FIRE, ICE]) == "", "opposite order distinct")
	check(run.killer_moves[2].id == "woven_2", "hotkeys")
	run.cult.zhuanshu = 1
	check(Weave.capacity(run) == 4 and Weave.build(run, 0, [FIRE, WIND, ICE, WATER, LOTUS]).error != "", "rank one")
	run.cult.zhuanshu = 2
	check(Weave.capacity(run) == 5, "rank two")
	run.weapons[0].tier = 2
	check(not run.can_activate_killer_move(a) and Weave.availability(run, FIRE) != "", "rank check")
	run.cult.overcast_enabled = true
	check(run.can_activate_killer_move(a) and Weave.availability(run, FIRE) == "", "overcast")


func _persistence() -> void:
	var run := _run()
	var ids := [WIND, TIME, FIRE, ICE]
	check(run.record_killer_move(0, ids) == "", "record")
	ids.pop_back()
	check(run.custom_recipes[0].size() == 4, "immutable input")
	check(run.remove_item(WIND), "remove")
	check(run.killer_moves.all(func(m): return not m.get("woven", false)), "missing component suspends move")
	check(run.missing_killer_move_components().finish_one.has(WIND), "market tracks missing custom components")
	var raw := run.snapshot()
	var loaded := _run()
	check(loaded.restore(raw) and loaded.custom_recipes == run.custom_recipes, "keep suspended formula")
	loaded.add_item(WIND)
	check(loaded.killer_moves[0].id == "woven_0", "resume on reacquire")
	loaded.forget_killer_move(0)
	check(loaded.custom_recipes[0].is_empty() and raw.custom_recipes[0].size() == 4, "forget only one")
	raw.custom_recipes = [[FIRE, ICE], [null, FIRE], [FIRE, ICE]]
	check(loaded.restore(raw) and loaded.custom_recipes == [[FIRE, ICE], [], []], "reject bad and duplicate slots")
	raw.erase("custom_recipes")
	check(loaded.restore(raw) and loaded.custom_recipes == [[], [], []], "old saves")


func _sequence() -> void:
	var run := _run()
	check(run.record_killer_move(0, [WIND, TIME, FIRE, ICE]) == "", "repeat sequence")
	var km: Dictionary = run.killer_moves[0]
	var sim := _arena(run)
	var target: Dictionary = sim.enemies[0]
	var before := float(target.hp)
	var cost := Cast.killer_move_cost(run.cult, km)
	run.cult.zhenyuan = cost - 1.0
	check(not sim.trigger_killer_move(0) and target.hp == before and not sim.weapon_runtime.has("woven_jobs"), "unaffordable: no partial cast")
	run.cult.zhenyuan = 350.0
	var predicted := Combat.resolve(run, km.steps[0], sim.cached_stats, Cult.combat_essence_power(run.cult))
	check(sim.trigger_killer_move(0), "fire")
	check(is_equal_approx(before - float(target.hp), predicted.damage) and target.burn_t > 0, "preview matches initial hit")
	check(not sim.trigger_killer_move(0) and is_equal_approx(float(run.cult.zhenyuan), 350.0 - cost), "pay once and block while cooling")
	check(is_equal_approx(run.km_cooldowns[km.id], Cast.killer_move_cooldown(run.cult, km) + Weave.BEAT), "cooldown includes last cast")
	sim.elapsed = Weave.REPEAT_DELAY
	Combat.tick(sim)
	check(is_equal_approx(before - float(target.hp), predicted.damage * (1 + Weave.REPEAT_POWER)), "delayed repeat")
	var copy := _run()
	check(copy.restore(run.snapshot(), true), "load run mid-sequence")
	var resume := Snapshot.restore(copy, bytes_to_var(var_to_bytes(Snapshot.capture(sim))))
	check(resume != null, "restore in flight")
	for arena in [sim, resume]:
		arena.elapsed = Weave.BEAT
		Combat.tick(arena)
		check(arena.enemies[0].slow_t > 0 and arena.weapon_runtime.woven_jobs.size() == 3, "field, chill and echo")
		arena.elapsed += 1.0
		Combat.tick(arena)
		check(not arena.weapon_runtime.has("woven_jobs"), "no recursive effects")
	check(target.hp == resume.enemies[0].hp and run.cult.zhenyuan == copy.cult.zhenyuan, "same results after save")
	check(run.record_killer_move(0, [SPACE, FIRE, ICE]) == "", "parallel")
	sim = _arena(run)
	check(sim.trigger_killer_move(0) and sim.enemies[0].burn_t > 0 and sim.enemies[0].slow_t > 0, "two immediate hits")


func _effects() -> void:
	var run := _run()
	var sim := _arena(run)
	for i in 5:
		sim._spawn_enemy({"hp": 1000, "speed": 0.0}, false)
		sim.enemies.back().pos = sim.player_pos + Vector2(90, (i + 1) * 115)
	var km := Weave.build(run, 0, ["item_ri_light_focus_gu", "weapon_ri_three_claw_water_dragon"])
	sim.stamina = 35.0
	Combat.fire(sim, km, 1.0, 1.0)
	check(sim.stamina == 47 and sim.enemies[4].hp < sim.enemies[4].max_hp and sim.enemies[5].hp == sim.enemies[5].max_hp, "chain and stamina once")
	sim.hp = 2
	km = Weave.build(run, 0, ["item_ri_dark_support_gu", "item_ri_fuel_oil_gu", SPIRIT])
	Combat.fire(sim, km, 1.0, 1.0)
	check(sim.enemies[0].poison_stacks == 3 and sim.hp >= 7 and sim.allies.size() == 1, "venom triad, healing and summon")
	sim.enemy_shots = [{"pos": sim.player_pos}, {"pos": sim.player_pos + Vector2(700, 0)}]
	km = Weave.build(run, 0, ["item_ri_iron_skin_gu", "weapon_ri_white_boar_gu"])
	Combat.fire(sim, km, 1.0, 1.0)
	check(sim.enemy_shots.size() == 1 and sim.enemies[0].kb_vel.length() > 0, "clear and push")
	km = Weave.build(run, 0, [WIND, "weapon_ri_moon_blade"])
	Combat.fire(sim, km, 1.0, 1.0)
	check(not sim.fx_rays.is_empty(), "ray")


func _ambush() -> void:
	var run := _run()
	run.add_item(DASH)
	run.add_item(KILL)
	for bad in [[DASH, FIRE], [FIRE, KILL], [WIND, DASH, FIRE], [FIRE, TIME, DASH, ICE],
			[FIRE, KILL, ICE, DASH, WATER], [FIRE, SPACE, ICE, DASH, WATER], [FIRE, WIND, KILL, ICE]]:
		check(run.record_killer_move(0, bad) != "", "reject invalid split " + str(bad))
	var formula := [WIND, FIRE, DASH, TIME, ICE, LOTUS]
	check(run.record_killer_move(0, formula) == "", "record dash ambush")
	var second: Dictionary = run.killer_moves[0].steps[1]
	check(second.sources == [LOTUS] and second.previous == "" and second.at == 0, "independent modifiers, carry and timing, shared global")
	var sim := _arena(run)
	check(sim.trigger_killer_move(0), "pay for full formula")
	var paid := float(run.cult.zhenyuan)
	var target: Dictionary = sim.enemies[0]
	var before := float(target.hp)
	check(target.slow_t <= 0 and sim.weapon_runtime.woven_jobs.size() == 1, "back line is held")
	sim.elapsed = 0.7
	var copy := _run()
	check(copy.restore(run.snapshot(), true), "save awaiting event")
	var resumed := Snapshot.restore(copy, bytes_to_var(var_to_bytes(Snapshot.capture(sim))))
	check(resumed != null and resumed.weapon_runtime.woven_jobs[0].shots.size() == 2, "restore event and repeat")
	sim.stamina = 0
	check(not sim.trigger_dash(), "failed dash")
	Combat.tick(sim)
	check(target.hp == before, "invalid dash cannot trigger")
	sim.stamina = sim.STAMINA_MAX
	check(sim.trigger_dash(), "dash")
	Combat.tick(sim)
	var triggered := before - float(target.hp)
	check(triggered > 0 and target.slow_t > 0 and run.cult.zhenyuan == paid, "single pre-paid proc")
	Combat.tick(sim)
	check(is_equal_approx(triggered, before - float(target.hp)), "no duplicate on consecutive frames")
	sim.elapsed += Weave.REPEAT_DELAY
	Combat.tick(sim)
	check(is_equal_approx(before - float(target.hp), triggered * (1.0 + Weave.REPEAT_POWER)), "repeat times relative to dash")
	resumed.elapsed = Weave.TRIGGER_WINDOW
	Combat.tick(resumed)
	check(is_equal_approx(before - float(resumed.enemies[0].hp), triggered * 0.5), "timeout at half triggered power")
	check(run.record_killer_move(0, [FIRE, KILL, ICE]) == "", "kill branch")
	sim = _arena(run)
	sim.enemies[0].hp = 1
	sim._spawn_enemy({"hp": 2000.0}, false)
	sim.enemies.back().pos = sim.player_pos + Vector2.RIGHT * 270
	check(sim.trigger_killer_move(0), "kill volley")
	check(sim.enemies.size() == 1 and sim.enemies[0].slow_t > 0, "kill from front branch triggers rear and retargets")


func _gu_effects() -> void:
	var run := _run()
	check(run.record_killer_move(0, [WIND, WATER]) == "", "control attack")
	var sim := _arena(run)
	sim._spawn_enemy({"hp": 2000.0}, false)
	var other: Dictionary = sim.enemies.back()
	other.pos = sim.enemies[0].pos + Vector2(30, 0)
	other.spawn_t = 0
	var cost := Cast.killer_move_cost(run.cult, run.killer_moves[0])
	check(sim.trigger_killer_move(0) and other.control_until > 0 and other.kb_vel.x < 0, "retain native pull and slow")
	check(is_equal_approx(run.cult.zhenyuan, 350.0 - cost), "control applies without double payment")
	run.weapons[0].tier = 2
	run.weapons[1].tier = 2
	check(run.record_killer_move(0, [FIRE, ICE]) == "", "ranked sequence")
	sim = _arena(run)
	sim.enemies[0].hp = 1.0
	check(sim.trigger_killer_move(0) and sim.weapon_runtime.woven_jobs.size() == 2, "third rank blast follows kill")
	sim.elapsed = Weave.BEAT
	Combat.tick(sim)
	check(sim.weapon_runtime.woven_jobs.size() == 4, "third rank formation includes extra pulse and ice-fire echo")


func _auto_and_manual() -> void:
	var run := _run()
	run.record_killer_move(0, [WIND, FIRE])
	var sim := _arena(run)
	sim.km_channel_enabled = true
	check(not sim.trigger_killer_move(3) and sim.km_channel.is_empty(), "unused key")
	check(sim.trigger_killer_move(0) and not sim.km_channel.is_empty(), "wind up")
	sim._tick_km_channel(2.0)
	check(sim.km_channel.is_empty() and sim.enemies[0].burn_t > 0, "manual resolve")
	sim = _arena(run)
	sim.km_channel_enabled = true
	check(sim.trigger_killer_move(0), "start interruptible cast")
	sim.km_channel.poise = 0
	sim._trigger_km_backlash()
	check(sim.km_channel.is_empty() and sim.km_backlash_count == 1 and not sim.weapon_runtime.has("woven_jobs"), "interrupted")
	sim = _arena(run)
	sim.combat_mode = "auto"
	sim.enemies[0].pos = sim.player_pos + Vector2(700, 0)
	sim.step(0.016)
	check(run.km_cooldowns.woven_0 == 0, "out of range")
	sim.enemies[0].pos = sim.player_pos + Vector2(100, 0)
	sim.step(0.016)
	check(run.km_cooldowns.woven_0 > 0, "auto cast in range")


func _trained() -> Run:
	var run := _run()
	for id in [DASH, THUNDER, KILL]:
		check(run.add_item(id), "graph obtain " + id)
	for id in [FIRE, ICE, WATER, WIND, TIME, SPACE, LOTUS, SPIRIT, DASH, THUNDER, KILL]:
		run.cult.proficiency[Weave.definition(run, id).path] = 180.0
	return run


func _planner() -> void:
	var run := _trained()
	var before := run.snapshot()
	for seed_id in ["", FIRE, ICE, WIND, DASH, SPACE, TIME, SPIRIT, LOTUS]:
		var suggested := Planner.suggest(run, 1, seed_id)
		check(not suggested.is_empty() and (seed_id == "" or seed_id in suggested.ids), "keep seed " + seed_id)
		check(Weave.save_blocker(run, Weave.build(run, 1, suggested)) == "", "suggest a usable move " + seed_id)
		check(Planner.suggest(run, 1, seed_id) == suggested, "suggest without RNG " + seed_id)
	check(Planner.suggest(run, 0, "missing").is_empty(), "unavailable seed has no suggestion")
	var samples := [
		Graph.draft([WIND, FIRE], [], [Vector2.ZERO, Vector2.ONE]),
		Graph.draft([FIRE, WIND, ICE], [[1, 0]]),
		Graph.draft([FIRE, ICE, WATER, LOTUS]),
		Graph.draft([WIND, TIME, FIRE, ICE], [[0, 1]]),
		Graph.draft([FIRE, DASH, ICE, TIME], [[0, 1], [1, 3]]),
		Graph.draft([SPACE, FIRE, WATER, ICE], [[0, 1]]),
		Graph.draft([WIND, FIRE, ICE, WATER, THUNDER], [[0, 1], [0, 2], [1, 3], [2, 3]]),
		Graph.draft([FIRE, KILL, ICE, LOTUS], [[1, 2]]),
		Graph.draft([SPIRIT, FIRE, TIME, ICE, LOTUS]),
	]
	for g in samples:
		var original: Dictionary = g.duplicate(true)
		var result := Planner.complete(run, 0, g)
		check(result.reason == "", "complete %s: %s" % [g.ids, result.reason])
		if result.reason != "":
			continue
		var linked: Dictionary = result.graph
		check(g == original and g.ids == linked.ids and g.points == linked.points, "same Gu, positions and immutable input")
		check(g.edges.all(func(e): return e in linked.edges), "keep manual arrows")
		check(Weave.save_blocker(run, Weave.build(run, 0, linked)) == "", "completion passes real compiler")
		check(Planner.complete(run, 0, g) == result and not Planner.complete(run, 0, linked).has("graph"), "deterministic and idempotent")
		linked.edges.clear()
		check(g == original, "independent completion")
	for bad in [Graph.draft(), Graph.draft([FIRE]), Graph.draft([FIRE, FIRE]), Graph.draft([WIND, TIME]),
			Graph.draft([WIND, FIRE], [[1, 0]]), Graph.draft([FIRE, SPACE]), Graph.draft([KILL, FIRE]),
			Graph.draft([FIRE, ICE, DASH, KILL]), Graph.draft([FIRE, ICE], [[0, 1], [1, 0]]),
			Graph.draft([FIRE, ICE], [[1, 100]]), Graph.draft([FIRE, ICE], [], [Vector2.INF, Vector2.ONE]),
			{"v": [], "ids": [FIRE, ICE]}, {"v": 2, "ids": [], "edges": 2}]:
		var original: Dictionary = bad.duplicate(true)
		var failure := Planner.complete(run, 0, bad)
		check(failure.reason != "" and not failure.has("graph") and bad == original, "failed completion is atomic")
	var wire := Graph.draft([WIND, FIRE, ICE], [[0, 1], [1, 2]])
	check(Graph.wire_action(wire, 0, 1) == "disconnect" and Graph.wire_action(wire, 2, 0) == "cycle" \
		and Graph.wire_action(wire, 0, 2) == "connect" and Graph.wire_action(wire, -1, 1) == "invalid", "wire preview matches action")
	check(run.snapshot() == before, "editing aids do not change save or simulation")
	run.cult.proficiency.flame = 1.0
	check("101" in Planner.complete(run, 0, samples[0]).reason, "completion respects actual proficiency")
	run.cult.proficiency.flame = 180.0
	run.soul.value = 10.0
	var one := Planner.complete(run, 0, Graph.draft([FIRE, SPACE, ICE]))
	check(one.reason == "" and Weave.build(run, 0, one.graph).minds == 1, "automatic parallel with one mind")
	check(run.remove_item(WIND) and "未持有" in Planner.complete(run, 1, samples[0]).reason, "suspended Gu cannot be auto-wired")


func _link_guide() -> void:
	var run := _trained()
	var base := Graph.draft([WIND, FIRE], [[0, 1]], [Vector2.ZERO, Vector2.ONE])
	var original := base.duplicate(true)
	var before := run.snapshot()
	var result := Links.suggest(run, 1, base, "炎霜雷")
	var first: Dictionary = result.offers.front()
	check(result.reason == "" and first.keep and first.graph.ids.slice(0, 2) == base.ids \
		and [0, 1] in first.graph.edges and first.step == 1, "extend an existing formula to reach a triad")
	check(result.offers.size() >= 2, "more than one way to trigger the triad")
	check(Links.suggest(run, 1, base, "炎霜雷") == result, "repeat selection is deterministic")
	var plan := Weave.build(run, 1, first.graph)
	check(Weave.save_blocker(run, plan) == "" and Links.strike(plan, Weave.TRIADS["炎霜雷"]) == first.step, "real strike carries selected link")
	first.graph.ids.clear()
	first.graph.edges.clear()
	check(base == original and run.snapshot() == before and not result.offers[1].graph.ids.is_empty(), "guide does not share draft storage or change the run")
	var loose := Graph.draft([WIND, TIME], [[0, 1]])
	var bridged: Dictionary = Links.suggest(run, 1, loose, "炎霜").offers.front()
	plan = Weave.build(run, 1, bridged.graph)
	check(bridged.keep and [0, 1] in bridged.graph.edges and plan.steps[bridged.step].repeat \
		and WIND in plan.steps[bridged.step].sources and Weave.LINKS["炎霜"] in plan.steps[bridged.step].links, \
		"an unfinished support branch connects to the target strike without losing its arrow")
	var extra: Dictionary = Links.suggest(run, 1, Graph.draft([WIND, FIRE]), "炎霜").offers.front()
	check(extra.keep and extra.graph.ids.slice(0, 2) == [WIND, FIRE] and extra.graph.edges.size() == 2, "use loose Gu picked before wiring")
	check("缺音" in Links.suggest(run, 0, base, "雷音").reason, "repeat operator cannot supply a nature")
	var examples := Links.examples(run, Links.pool(run, []), "雷音")
	check(examples.size() == 2 and examples[0] == THUNDER and Weave.nature(run, examples[1]) == "音" \
		and examples[1] not in Weave.OPERATORS and Weave.availability(run, examples[1]) != "", "show an obtainable example without borrowing it")
	check(not Links.suggest(run, 0, base, "bad").has("offers") and not Links.suggest(run, -1, base, "炎霜").has("offers") \
		and not Links.suggest(run, 1, Graph.draft([FIRE, FIRE]), "炎霜").has("offers"), "invalid guide requests")
	var ambush := Graph.draft([FIRE, DASH, ICE], [[0, 1], [1, 2]])
	check(Links.strike(Weave.build(run, 0, ambush), Weave.LINKS["炎霜"]) < 0, "presence across an ambush is not a link")
	result = Links.suggest(run, 0, ambush, "炎霜")
	check(result.reason == "" and not result.offers[0].keep and result.offers[0].graph.ids.size() == 2, "offer a fresh recipe if existing wires conflict")
	run.cult.proficiency.flame = 1.0
	run.cult.proficiency.ice = 1.0
	check("101" in Links.suggest(run, 0, base, "炎霜").reason, "catalog does not bypass cross-path gates")
	run.cult.proficiency.ice = 180.0
	check(Links.suggest(run, 0, Graph.draft(), "炎霜").offers[0].graph.ids.front() == ICE, "reverse attacks when only second core is trained")
	run.cult.feeding = {"dormant": {"slot_1": true}}
	check("缺霜" in Links.suggest(run, 0, base, "炎霜").reason, "dormant Gu excluded")
	run.cult.feeding = {"dormant": {"slot_0": true, "slot_1": true}}
	check("攻伐" in Links.suggest(run, 0, base, "雷风").reason, "helpers still require a usable core")

	run = _trained()
	run.soul.value = 1500
	check(run.add_weapon("weapon_ri_thunder_burst") and run.remove_item(THUNDER), "three attack fixture")
	run.cult.proficiency.lightning = 180.0
	run.soul.value = 10
	result = Links.suggest(run, 0, Graph.draft(), "炎霜雷")
	check(result.reason == "" and Weave.build(run, 0, result.offers[0].graph).minds == 1 and result.offers[0].step == 2, "three attack natures join without concurrent casts")

	run = _trained()
	run.soul.value = 2500
	for item in defs.items:
		if Weave.eligible(run, item.id) and not defs.weapons_by_id.has(item.id) and not run.items.has(item.id):
			run.add_item(item.id)
	for id in Planner.inventory(run):
		run.cult.proficiency[Weave.definition(run, id).path] = 1600.0
	before = run.snapshot()
	var entries := Links.catalog()
	check(entries.size() == 30, "all link families in the guide")
	for tag in entries:
		result = Links.suggest(run, 2, Graph.draft(), tag)
		check(result.reason == "", "catalog example for %s: %s" % [tag, result.reason])
		if not result.has("offers"):
			continue
		check(result.offers.size() in range(1, Links.MAX_OFFERS + 1), "bounded number of options")
		var signatures := []
		for offer in result.offers:
			plan = Weave.build(run, 2, offer.graph)
			check(Weave.save_blocker(run, plan) == "" and entries[tag] in plan.steps[offer.step].links, "compiler confirms link " + tag)
			check(plan.signature not in signatures, "variants differ in combat: " + tag)
			signatures.append(plan.signature)
	check(before == run.snapshot(), "full catalog leaves inventory, mastery and RNG intact")


func _forecast() -> void:
	# A single target stays put until both attacks and the repeat land.
	# The ice field's later pulses and other effects do not belong to direct damage.
	for trigger in [true, false]:
		var run := _trained()
		var graph := Graph.draft([FIRE, DASH, TIME, ICE], [[0, 1], [1, 2], [2, 3]])
		check(run.record_killer_move(1, graph) == "", "forecast fixture")
		run.weave_mastery[1] = 15
		run.refresh_killer_moves(false)
		var km: Dictionary = run.killer_moves.front()
		var same := graph.duplicate(true)
		same.edges.reverse()
		var plan := Weave.build(run, 1, same)
		check(plan.mastery_casts == 15, "rewiring order retains mastery in preview")
		var sim := _arena(run)
		var snapshot := run.snapshot()
		sim.gu_momentum = 50.0
		var estimate := Planner.forecast(run, plan, sim.cached_stats, 1.3)
		check(estimate.hits == 3 and estimate.trigger == "冲刺" and estimate.direct > estimate.timeout, "ambush projection")
		check(snapshot == run.snapshot() and not sim.weapon_runtime.has("woven_jobs"), "projection has no side effects")
		var hp: float = sim.enemies[0].hp
		var funds := Cult.get_equivalent_essence(run.cult)
		check(sim.trigger_killer_move(0), "cast forecast")
		check(is_equal_approx(run.km_cooldowns[km.id], estimate.cooldown) \
			and is_equal_approx(funds - Cult.get_equivalent_essence(run.cult), estimate.cost) \
			and is_equal_approx(estimate.channel, Canon.killer_move_channel_duration(run, km)), "live costs and casting time")
		if trigger:
			Combat.on_dash(sim)
		else:
			sim.elapsed = Weave.TRIGGER_WINDOW
		Combat.tick(sim)
		sim.elapsed += Weave.REPEAT_DELAY
		Combat.tick(sim)
		check(is_equal_approx(hp - float(sim.enemies[0].hp), estimate.direct if trigger else estimate.timeout), "forecast agrees with arena")
		check(run.unequip_killer_move(1) and run.weave_entry_for(same) == {"index": 0, "mastery": 16}, "draft finds reserve mastery")
		check(run.record_killer_move(2, same) == "" and run.weave_entry_for(graph) == {"slot": 2, "mastery": 16} \
			and run.weave_reserve.is_empty(), "redrawing reserve preserves progression without duplicate")


func _suspended() -> void:
	var run := _trained()
	var linear := [WIND, TIME, FIRE, ICE, LOTUS]
	var second := [WIND, FIRE, DASH, ICE, LOTUS]
	var graph := Graph.draft([WIND, FIRE, ICE, WATER, THUNDER], [[0, 1], [0, 2], [1, 3], [2, 3], [4, 3]])
	check(run.record_killer_move(0, linear) == "" and run.store_killer_move(second) == "" \
		and run.record_killer_move(2, graph) == "", "ranked book")
	var plans := run.killer_moves.duplicate()
	run.cult.zhuanshu = 1
	check(not run.can_activate_killer_move(plans[0]) and not run.can_activate_killer_move(plans[1]), "capacity checked even on a cached plan")
	var loaded := _run()
	check(loaded.restore(run.snapshot()) and loaded.custom_recipes == [linear, [], graph] \
		and loaded.weave_reserve[0].recipe == second, "over-capacity legacy and graph entries survive load")
	var raw := loaded.snapshot()
	check(not loaded.killer_moves.any(func(k): return k.get("woven", false)) \
		and loaded.equip_reserved_killer_move(0, 0) != "" and loaded.snapshot() == raw, "all suspended without loss")
	loaded.cult.zhuanshu = 4
	loaded.refresh_killer_moves(false)
	check(loaded.killer_moves[0].id == "woven_0" and loaded.killer_moves[1].id == "woven_2" \
		and loaded.equip_reserved_killer_move(1, 0) == "", "raised capacity reactivates the book")


func _reserve() -> void:
	var run := _trained()
	var first := Graph.draft([WIND, FIRE], [[0, 1]], [Vector2(0.2, 0.2), Vector2(0.75, 0.7)])
	var fourth := Graph.draft([THUNDER, ICE], [[0, 1]], [Vector2.ZERO, Vector2.ONE])
	check(run.record_killer_move(0, first) == "" and run.record_killer_move(1, [FIRE, ICE]) == "" \
		and run.record_killer_move(2, [ICE, FIRE]) == "", "fill three slots, including linear recipes")
	var sim := _arena(run)
	check(sim.trigger_killer_move(0) and run.weave_mastery[0] == 1, "practice the equipped design")
	var original := run.snapshot()
	original.erase("weave_reserve")
	var equipped := run.killer_moves.duplicate(true)
	check(run.store_killer_move(fourth) == "", "save a fourth formula with no empty slot")
	fourth.edges.clear()
	check(run.weave_reserve[0].recipe.edges == [[0, 1]], "stored design owns its layout and links")
	for pair in [[TIME, ICE], [TIME, FIRE], [LOTUS, ICE], [THUNDER, FIRE], [WIND, ICE]]:
		check(run.store_killer_move(Graph.draft(pair, [[0, 1]])) == "", "more than one page of formulas")
	check(run.weave_reserve.size() == 6 and run.killer_moves == equipped and run.custom_recipes == original.custom_recipes, "reserve has no combat presence")
	check(run.km_cooldowns == original.km_cooldowns and run.items == original.items, "storage costs no Gu or cooldown")
	var saved := run.snapshot()
	check(run.store_killer_move(first) != "" and run.store_killer_move(run.weave_reserve[0].recipe) != "", "reject duplicates across book")
	check(run.store_killer_move(fourth) != "" and not run.forget_reserved_killer_move(-1), "invalid graph and reserve index")
	check(run.equip_reserved_killer_move(-1, 0) != "" and run.equip_reserved_killer_move(0, 6) != "" \
		and run.equip_reserved_killer_move(3, 0) != "" and run.snapshot() == saved, "rejected operations are atomic")
	check(run.remove_item(THUNDER), "lose a reserve component")
	var blocked := run.snapshot()
	check(run.equip_reserved_killer_move(0, 5) != "" and run.snapshot() == blocked, "missing Gu leaves both sides intact")
	var loaded := _trained()
	check(loaded.restore(bytes_to_var(var_to_bytes(blocked))) and loaded.weave_reserve == saved.weave_reserve, "inactive formulas survive save/load")
	check(loaded.add_item(THUNDER), "reacquire a reserve component")
	loaded.cult.proficiency.ice = 1.0
	check(loaded.equip_reserved_killer_move(0, 5) != "" and loaded.custom_recipes[0] == first, "recheck current proficiency on equip")
	loaded.cult.proficiency.ice = 180.0
	check(loaded.equip_reserved_killer_move(0, 5) == "" and loaded.weave_reserve.size() == 6, "swap with an occupied slot")
	check(loaded.weave_mastery[0] == 0 and loaded.weave_reserve[0] == {"recipe": first, "mastery": 1}, "outgoing mastery follows its formula")
	check(loaded.killer_moves[0].ids == [THUNDER, ICE] and loaded.killer_moves[0].id == "woven_0" \
		and loaded.km_cooldowns.woven_0 == saved.km_cooldowns.woven_0, "slot hotkey and cooldown survive swap")
	check(loaded.unequip_killer_move(1) and not loaded.unequip_killer_move(1) and loaded.weave_reserve[0].recipe == [FIRE, ICE], "unload old formula once")
	check(loaded.equip_reserved_killer_move(1, 1) == "" and loaded.weave_mastery[1] == 1 \
		and loaded.killer_moves[1].mastery_casts == 1 and loaded.custom_recipes[1] == first, "mastery and positions follow to a different slot")
	check(loaded.record_killer_move(1, [FIRE, ICE]) == "" and loaded.weave_reserve[0].recipe == first \
		and loaded.weave_reserve.size() == 6 and not loaded.killer_moves[1].get("graph", false), "redrawing a stored formula swaps without duplicating it")
	check(loaded.record_killer_move(2, [LOTUS, FIRE]) == "" and loaded.weave_reserve.size() == 7 \
		and loaded.weave_reserve[0].recipe == [ICE, FIRE], "direct save archives the previous formula")
	check(loaded.forget_reserved_killer_move(0) and loaded.weave_reserve.size() == 6 and loaded.custom_recipes[2] == [LOTUS, FIRE], "forget only selected reserve")
	var archive := loaded.snapshot()
	archive.weave_reserve[0].recipe.damage = 999999
	archive.weave_reserve.append_array([null, {}, {"recipe": fourth}, {"recipe": [FIRE, ICE]}, {"recipe": first, "mastery": 99},
		{"recipe": [FIRE, WATER], "mastery": -5}])
	check(run.restore(archive) and run.weave_reserve.size() == 7 and run.weave_reserve[0].recipe == first \
		and run.weave_reserve[0].mastery == 1 and run.weave_reserve.back().mastery == 0, "strip derived values, broken entries and duplicate recipes")
	check(run.restore(original) and run.weave_reserve.is_empty() and run.custom_recipes == original.custom_recipes \
		and run.weave_mastery[0] == 1, "old three-slot saves keep equipment and mastery")
	var chain := Graph.draft([WIND, TIME, FIRE], [[0, 1], [1, 2]])
	var fork := Graph.draft([WIND, TIME, FIRE], [[0, 2], [1, 2]])
	check(Weave.build(run, 0, chain).signature == Weave.build(run, 1, fork).signature, "two wirings give equivalent strikes")
	check(run.record_killer_move(2, chain) == "" and run.store_killer_move(fork) == "", "distinct wiring can be stored even with the same effect")
	var rearranged := fork.duplicate(true)
	rearranged.edges.reverse()
	rearranged.points = [Vector2.ZERO, Vector2.DOWN, Vector2.ONE]
	check(run.store_killer_move(rearranged) != "", "positions and wire drawing order do not duplicate a formula")
	check(loaded.restore(run.snapshot()) and loaded.weave_reserve[0].recipe == fork and loaded.custom_recipes[2] == chain, "equivalent variants both survive load")
	check(loaded.equip_reserved_killer_move(0, 0) != "" and loaded.equip_reserved_killer_move(2, 0) == "" \
		and loaded.weave_reserve[0].recipe == chain and loaded.custom_recipes[2] == fork, "equivalent designs can replace, but cannot stack")


func _canvas_rules() -> void:
	var run := _trained()
	var graph := Graph.draft([WIND, FIRE, ICE, WATER, THUNDER], [[0, 1], [0, 2], [1, 3], [2, 3], [4, 3]])
	var plan := Weave.build(run, 0, graph)
	check(Weave.save_blocker(run, plan) == "", "fork and join: %s" % Weave.save_blocker(run, plan))
	check(plan.steps.size() == 3 and plan.steps[0].at == 0 and plan.steps[1].at == 0 and plan.steps[2].at == Weave.BEAT, "simultaneous forks, single join")
	var last: Dictionary = plan.steps[2]
	check(last.parents.size() == 2 and last.parents.has(FIRE) and last.parents.has(ICE), "two incoming natures")
	check(last.sources.size() == 2 and last.sources.count(WIND) == 1 and last.effects.burn == 0.32, "shared buff counted once")
	check(last.links.has(Weave.TRIADS["炎霜雷"]) and not plan.steps[0].effects.has("chain"), "cross-line triad local to join")
	var rerouted := graph.duplicate(true)
	rerouted.edges.erase([1, 3])
	var changed := Weave.build(run, 0, rerouted)
	check(not changed.steps[2].effects.has("burn") and changed.signature != plan.signature, "cutting one wire changes the strike")
	rerouted.edges.append([1, 2])
	changed = Weave.build(run, 0, rerouted)
	check(changed.steps[2].at == 2 * Weave.BEAT and not changed.steps[2].effects.has("burn"), "one-hop carry and longest chain")
	var same := graph.duplicate(true)
	same.edges.reverse()
	check(run.record_killer_move(0, graph) == "" and run.record_killer_move(1, same) != "", "wire drawing order cannot duplicate a move")
	graph.edges.clear()
	check(run.custom_recipes[0].edges.size() == 5, "save owns deep copy of topology")
	var ck := run.snapshot()
	ck.custom_recipes[0].damage = 999999
	var loaded := _trained()
	check(loaded.restore(ck) and loaded.killer_moves[0].steps[2].effects == last.effects, "derived values rebuilt")
	for bad in [[], [[0, 0]], [[1, 0], [0, 1]], [[0, 1], [0, 1]], [[0, -1]], [[1, 3]], [[0, null]], ["a"], [5]]:
		var invalid := Graph.draft([FIRE, ICE], bad)
		check(Weave.build(run, 0, invalid).error != "", "malformed edges %s" % str(bad))
		check(Weave.restore_recipes(run, [invalid])[0].is_empty(), "discard corrupt graph")
	for invalid in [Graph.draft([FIRE, FIRE], [[0, 1]]), Graph.draft([WIND, ICE], [[1, 0]]),
			Graph.draft([FIRE, ICE], [[0, 1]], [Vector2.ZERO, Vector2.INF]),
			Graph.draft([TIME, ICE, FIRE], [[0, 1], [0, 2]]), Graph.draft([SPACE, ICE], [[0, 1]]),
			Graph.draft([DASH, FIRE, ICE], [[0, 1], [1, 2]]),
			Graph.draft([FIRE, DASH, ICE], [[0, 1], [1, 2], [0, 2]]),
			Graph.draft([FIRE, KILL, ICE, DASH, WATER], [[0, 1], [1, 2], [2, 3], [3, 4]])]:
		check(Weave.build(run, 0, invalid).error != "", "invalid structure %s" % str(invalid))
	run.cult.proficiency.flame = 100.0
	check("101" in run.record_killer_move(1, Graph.draft([WIND, FIRE], [[0, 1]])), "cross path gated")
	run.cult.proficiency.flame = 101.0
	run.cult.proficiency.wind = 0
	check("入门" in run.record_killer_move(1, Graph.draft([WIND, FIRE], [[0, 1]])), "secondary proficiency gated")
	run.cult.proficiency.wind = 10
	run.soul.value = 10
	check("辅蛊" in Weave.save_blocker(run, plan), "soul aux limit")
	check("同拍" in run.record_killer_move(1, Graph.draft([WIND, FIRE, ICE], [[0, 1], [0, 2]])), "mind limit")
	check(run.record_killer_move(1, Graph.draft([SPACE, FIRE, ICE], [[0, 1], [0, 2]])) == "", "paired operator shares one mind")
	run.soul.value = 500
	run.refresh_killer_moves(false)
	check(run.remove_item(WIND) and run.missing_killer_move_components().finish_one.has(WIND), "graph shop missing")
	check(run.add_item(WIND) and run.killer_moves[0].id == "woven_0", "reactivate canvas slot")


func _canvas_combat() -> void:
	var run := _trained()
	var graph := Graph.draft([WIND, FIRE, ICE, WATER], [[0, 1], [0, 2], [1, 3], [2, 3]])
	check(run.record_killer_move(0, graph) == "", "save diamond")
	var sim := _arena(run)
	var km: Dictionary = run.killer_moves[0]
	var first: Dictionary = km.steps[0]
	var cost := Cast.killer_move_cost(run.cult, km)
	run.cult.zhenyuan = cost + 2
	var hp: float = sim.enemies[0].hp
	var a := Combat.resolve(run, first, sim.cached_stats, 1.0)
	var b := Combat.resolve(run, km.steps[1], sim.cached_stats, 1.0)
	check(is_equal_approx(a.damage, run.effective_weapon_stats(0, sim.cached_stats).damage * 1.43 * first.power), "main weapon stats once")
	check(sim.trigger_killer_move(0), "cast diamond")
	check(is_equal_approx(hp - float(sim.enemies[0].hp), a.damage + b.damage), "prepayment preview matches two simultaneous strikes")
	check(is_equal_approx(run.cult.zhenyuan, 2.0) and run.weave_mastery[0] == 1, "one payment and one mastery")
	var other := _trained()
	check(other.restore(run.snapshot(), true), "graph reload")
	var copy := Snapshot.restore(other, bytes_to_var(var_to_bytes(Snapshot.capture(sim))))
	check(copy != null and other.killer_moves[0].mastery_casts == 1, "graph queue and mastery survive")
	for arena in [sim, copy]:
		arena.elapsed = Weave.BEAT
		Combat.tick(arena)
		check(arena.enemies[0].slow_t > 0 and arena.enemies[0].burn_t > 0, "converged actual debuffs")
		check(arena.weapon_runtime.woven_jobs.filter(func(j): return j.has("pulse") and j.path == "water").size() == 1, "one fire-ice echo from join")
	check(sim.enemies[0].hp == copy.enemies[0].hp, "checkpoint deterministic")
	var cd: float = run.km_cooldowns.woven_0
	graph.points = [Vector2.ZERO, Vector2.ONE, Vector2.RIGHT, Vector2.DOWN]
	check(run.record_killer_move(0, graph) == "" and run.weave_mastery[0] == 1 and run.km_cooldowns.woven_0 == cd, "position edit retains cooldown and mastery")
	check(run.record_killer_move(0, Graph.draft([FIRE, KILL, ICE, TIME], [[0, 1], [1, 3], [3, 2]])) == "" and run.weave_mastery[0] == 0, "changed graph resets mastery")
	sim = _arena(run)
	sim.practice_mode = true
	sim.km_channel_enabled = true
	check(sim.trigger_killer_move(0), "channel ambush")
	km = run.killer_moves[0]
	check(is_equal_approx(sim.km_channel.duration, Canon.killer_move_channel_duration(run, km)) and km.cross_path_count == 3, "main channel modifiers")
	sim._tick_km_channel(3.0)
	check(sim.weapon_runtime.woven_jobs[0].shots.size() == 2 and run.weave_mastery[0] == 0, "graph ambush held; practice grants no mastery")


func _corrupt_jobs() -> void:
	var run := _trained()
	check(run.record_killer_move(0, [FIRE, DASH, ICE]) == "", "queued fixture")
	var sim := _arena(run)
	sim.trigger_killer_move(0)
	var raw := Snapshot.capture(sim)
	var held: Dictionary = raw.weapon_runtime.woven_jobs[0]
	var shot: Dictionary = held.shots[0]
	var pulse := {"path": "ice", "pulse": Vector2.ZERO, "damage": 9.0, "radius": 12.0, "due": 0.6}
	raw.weapon_runtime.woven_jobs = [shot, pulse, held]
	check(Snapshot.restore(run, raw) != null, "all three legal job forms")
	for jobs in [null, 2, [true], [{}], [shot.merged({"damage": NAN}, true)],
			[shot.merged({"effects": {"poison": 2000}}, true)], [shot.merged({"aim": Vector2.INF}, true)],
			[shot.merged({"gu": "missing"}, true)], [pulse.merged({"pulse": []}, true)],
			[pulse.merged({"due": INF}, true)], [pulse.merged({"damage": "9"}, true)],
			[held.merged({"trigger": "invalid"}, true)], [held.merged({"shots": {}}, true)],
			[held.merged({"shots": [held]}, true)], [held.merged({"shots": [pulse]}, true)],
			[held.merged({"shots": [null]}, true)], [held.merged({"kills": false}, true)]]:
		raw.weapon_runtime.woven_jobs = jobs
		check(Snapshot.restore(run, raw) == null, "reject invalid job")
	for valid in [shot, held, pulse]:
		for field in valid:
			var bad: Dictionary = valid.duplicate(true)
			bad.erase(field)
			raw.weapon_runtime.woven_jobs = [bad]
			check(Snapshot.restore(run, raw) == null, "missing job " + field)
