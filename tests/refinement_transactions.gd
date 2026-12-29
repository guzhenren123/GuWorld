extends SceneTree

const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const Forge = preload("res://rules/brotato/refinement_system.gd")
const HERO := "character_ri_fang_yuan_proto"
const MOON := "weapon_ri_moon_blade"
const LIGHT := "item_ri_little_light_gu"
const JADE := "item_ri_jade_skin_gu"
const BOAR := "weapon_ri_white_boar_gu"
const OUTPUT := "item_ri_white_jade_gu"
const BASIC := {"style": "human", "weapon_slot": 0}
var cat := Catalog.new()
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func fresh(wid := MOON):
	var run := Run.new(cat, HERO, wid, "qingmao", 3001)
	run.gold = 400
	run.refinement.materials = {"mortal": 10, "spirit": 10, "rare": 10}
	return run


func _initialize() -> void:
	if not cat.load_all():
		quit(1)
		return
	_quotes()
	_seal()
	_allocation()
	print("REFINEMENT_TRANSACTIONS checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _blocked(run, recipe: Dictionary, opts: Dictionary, why: String) -> void:
	var before: Dictionary = run.snapshot()
	var quote: Dictionary = run.preview_recipe_check(recipe, opts)
	var attempt: Dictionary = run.begin_orbit_refinement(recipe, opts)
	check(not quote.ok and not attempt.ok and run.snapshot() == before, why)


func _quotes() -> void:
	var r = fresh()
	var up: Dictionary = r.ext.recipes_full.weapon_upgrade[0]
	var moon: Dictionary = r.ext.recipes_full.canon_fusion[1]
	_blocked(r, up, {"weapon_slot": 0, "resume_embryo_id": "invented"}, "missing embryo never waives costs")
	r.add_item(LIGHT, 2)
	_blocked(r, moon, {"weapon_slot": 0, "style": "hairy"}, "cannot downgrade style to evade cost")
	_blocked(r, moon, {"weapon_slot": 0, "style": "unknown"}, "reject unknown style")
	_blocked(r, up, {"weapon_slot": 0, "improved_mode": "less_mat"}, "no unearned discount")
	var dual := {"weapon_slot": 0, "use_dao_material": true, "use_substitute": true}
	r.refinement.dao_materials = {"moon": 1, "earth": 2}
	_blocked(r, up, dual, "one matching material cannot cover two uses")
	_blocked(r, up, {"weapon_slot": 0, "use_substitute": true, "path": "earth"}, "no off-path substitution")
	r.refinement.dao_materials.moon = 2
	r.refinement.materials.mortal = 0
	_blocked(r, up, dual, "one substitute still needs one mortal")
	r.refinement.materials.mortal = 1
	var session: Dictionary = r.begin_orbit_refinement(up, dual)
	check(session.ok and not r.refinement.dao_materials.has("moon") and r.refinement.materials.mortal == 0, "one substitute plus one boost paid")
	r = fresh()
	r.weapons[0].tier = 1
	r.refinement.dao_materials = {"moon": 2}
	r.refinement.materials.spirit = 0
	_blocked(r, r.ext.recipes_full.weapon_upgrade[1], {"weapon_slot": 0, "use_substitute": true}, "spirit material still required")
	r = fresh()
	r.add_item(LIGHT, 2)
	var human: Dictionary = r.begin_orbit_refinement(moon, BASIC)
	check(human.ok and r.gold == 368 and r.refinement.materials.mortal == 8, "human moon fusion charges 32 and two mortal")
	r = fresh()
	r.add_item(LIGHT, 2)
	r.cult.proficiency.refinement = 350.0
	var opts := {"style": "hairy", "weapon_slot": 0}
	var q: Dictionary = r.preview_recipe_check(moon, opts)
	var f: Dictionary = r.begin_orbit_refinement(moon, opts)
	check(q.ok and f.ok and q.gold == 24 and q.materials == {"mortal": 1} and r.refinement.materials.mortal == 9, "same eligibility and material reduction")
	check(f.ok and f.agitation == q.start_agitation and f.base_chance == q.base_chance, "quoted style and rate hold")
	r = fresh()
	r.refinement.improved_recipes[up.id] = "less_mat"
	check(r.begin_orbit_refinement(up, BASIC).ok and r.refinement.materials.mortal == 9, "earned improvement applies only once")


func _seal() -> void:
	for style in ["human", "hairy"]:
		var r = fresh()
		r.soul.value = 900.0
		r.add_weapon(MOON, 0)
		r.refinement.proficiency = 350.0
		var recipe: Dictionary = r.ext.recipes_full.weapon_upgrade[0]
		var f: Dictionary = r.begin_orbit_refinement(recipe, {"style": style, "weapon_slot": 0})
		f.slots[0].angle = -PI * 0.5
		Forge.trigger_drop(f)
		Forge.arm_soul_suppress(f)
		Forge.steady_fire(f, r.cult)
		var state: Dictionary = f.duplicate(true)
		var expected_run = fresh()
		expected_run.restore(r.snapshot())
		var egg: Dictionary = Forge.abort_orbit(f, r.cult).embryo
		var opt := {"style": style, "weapon_slot": 0, "resume_embryo_id": egg.id}
		_blocked(r, r.ext.recipes_full.weapon_upgrade[1], opt, "a seal cannot resume another recipe")
		_blocked(r, recipe, {"weapon_slot": 1, "style": style, "resume_embryo_id": egg.id}, "cannot redirect a bound embryo")
		var rng_before: int = r.rng.state
		var paid := [r.gold, r.refinement.materials.duplicate(), r.cult.zhenyuan]
		var back: Dictionary = r.begin_orbit_refinement(recipe, opt)
		check(back.ok and back.slots == state.slots and back.session_id == state.session_id and r.rng.state == rng_before, style + " exact events and stream")
		check(back.ok and back.suppress_armed and back.suppress_left == state.suppress_left and r.refinement.embryos.is_empty(), "preserve control and consume exactly one embryo")
		check(paid == [r.gold, r.refinement.materials, r.cult.zhenyuan], "resume pays nothing again")
		if not back.ok:
			continue
		for work in [back, state]:
			for i in range(work.active_index, work.slots.size()):
				work.slots[i].angle = -PI * 0.5
				Forge.trigger_drop(work)
		var result: Dictionary = r.finish_orbit_refinement(back, 0.0)
		var expected: Dictionary = expected_run.finish_orbit_refinement(state, 0.0)
		check(result == expected and result.all_perfect and r.refinement.proficiency == expected_run.refinement.proficiency, "sealed and uninterrupted runs match")
	var r = fresh()
	var recipe: Dictionary = r.ext.recipes_full.weapon_upgrade[0]
	r.refinement.recipe_failures[recipe.id] = 2
	var first: Dictionary = r.begin_orbit_refinement(recipe, BASIC)
	first.slots[0].angle = -PI * 0.5
	Forge.trigger_drop(first)
	var egg: Dictionary = Forge.abort_orbit(first, r.cult).embryo
	var second: Dictionary = r.begin_orbit_refinement(recipe, BASIC)
	check(first.pity_guaranteed and second.ok and not second.pity_guaranteed, "pity cannot belong to two sessions")
	var resumed: Dictionary = r.begin_orbit_refinement(recipe, {"weapon_slot": 0, "resume_embryo_id": egg.id})
	check(resumed.ok and resumed.pity_guaranteed and r.finish_orbit_refinement(resumed, 0.999).chance == 1.0, "pity shows 100 percent at result")


func _allocation() -> void:
	var r = fresh(BOAR)
	var rec: Dictionary = r.ext.recipes_full.canon_fusion[0]
	r.add_weapon("item_ri_iron_skin_gu", 0)
	r.add_item(JADE)
	_blocked(r, rec, BASIC, "do not charge for an illegal second defense slot")
	r = fresh(BOAR)
	r.add_item(JADE)
	r.refinement.natal_gu = {"type": "weapon", "id": JADE, "slot": 1}
	_blocked(r, rec, BASIC, "natal auxiliary cannot be sacrificed")
	r.refinement.natal_gu = {"type": "weapon", "id": BOAR, "slot": 0}
	var good: Dictionary = r.begin_orbit_refinement(rec, BASIC)
	check(good.ok and r.finish_orbit_refinement(good, 0.0).status == "success", "jade as the only equipped defense frees the role")
	check(r.weapons.size() == 1 and r.weapons[0].id == OUTPUT and r.refinement.natal_gu.id == OUTPUT and r.is_weapon_natal(0), "main natal passes to output")
	r = fresh()
	r.soul.value = 100.0
	r.add_weapon(MOON)
	r.add_item(LIGHT, 2)
	var moon: Dictionary = r.ext.recipes_full.canon_fusion[1]
	var chosen: Dictionary = r.begin_orbit_refinement(moon, {"style": "human", "weapon_slot": 1})
	check(chosen.ok and r.finish_orbit_refinement(chosen, 0.0).status == "success" and r.weapons[0].id == MOON and r.weapons[1].id == moon.out_id, "upgrade selected instance of two identical weapons")
