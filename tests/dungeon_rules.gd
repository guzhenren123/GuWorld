extends SceneTree

const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const Arena = preload("res://rules/brotato/arena_sim.gd")
const Ambush = preload("res://rules/brotato/luck_ambush.gd")
const Dungeon = preload("res://rules/dungeon/dungeon_sim.gd")
const State = preload("res://rules/dungeon/dungeon_state.gd")
const Events = preload("res://rules/dungeon/dungeon_events.gd")
const Cult = preload("res://rules/brotato/cultivation_v2.gd")
const HERO := "character_ri_fang_yuan_proto"
const MOON := "weapon_ri_moon_blade"
const BOAR := "weapon_ri_white_boar_gu"
const JADE := "item_ri_jade_skin_gu"
const LIGHT := "item_ri_little_light_gu"
const LIQUOR := "item_ri_liquor_worm_1"
var cat := Catalog.new()
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func _initialize() -> void:
	if not cat.load_all():
		quit(1)
		return
	_old_save()
	_routes()
	_events()
	_ambush()
	_room_clear_motion_and_review_fixes()
	print("DUNGEON_RULES checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _old_save() -> void:
	var d := Dungeon.new()
	d.start_expedition(cat, HERO, MOON, "qingmao", "standard", 8117)
	var old := d.snapshot()
	old.state.erase("trail")
	for frame in [old.current, old.opener]:
		frame.run.erase("dao_mode")
		frame.run.insight.moon = 75
		frame.run.cult.proficiency.moon = 0.0
		frame.run.weapons[0].quality = "rare"
	var backup := old.duplicate(true)
	var resumed = Dungeon.from_snapshot(cat, old)
	check(resumed != null and old == backup, "restore both legacy frames without writing the input")
	if resumed != null:
		check(resumed.run.dao_mode == "casual" and not resumed.run.weapons[0].has("quality"), "migrate old equipment")
		var updated: Dictionary = resumed.snapshot()
		check(updated.current.run.has("dao_mode") and updated.opener.run.has("dao_mode"), "save both migrated frames")
		var again = Dungeon.from_snapshot(cat, updated)
		check(again != null and again._rewind_room(), "rewind after a second load")
		if again != null:
			check(again.run.cult.proficiency.moon == 701.0, "legacy insight is not double-counted")
	var corrupt := old.duplicate(true)
	corrupt.current.run.erase("gold")
	check(Dungeon.from_snapshot(cat, corrupt) == null, "other missing required fields stay invalid")
	corrupt = old.duplicate(true)
	corrupt.state.room = 2
	check(Dungeon.from_snapshot(cat, corrupt) == null, "invalid progression rejected")
	corrupt = old.duplicate(true)
	corrupt.current.run.dao_mode = "unknown"
	check(Dungeon.from_snapshot(cat, corrupt) == null, "unknown explicit mode rejected")


func _routes() -> void:
	var state := State.new()
	var rng := RandomNumberGenerator.new()
	state.init_expedition("qingmao", rng)
	for next in [4, 7]:
		state.room = next - 1
		var wanted := "shop_room" if next == 4 else "forge_room"
		var valid := 0
		for seed_value in range(1, 1001):
			rng.seed = seed_value
			var doors := state.roll_next_portals(cat, rng)
			if doors.size() >= 2 and doors.any(func(p): return p.room_type == wanted) and doors.any(func(p): return p.room_type != wanted):
				valid += 1
		check(valid == 1000, "%s and an alternative on all 1000 seeds (%d)" % [wanted, valid])
	var d := Dungeon.new()
	d.start_expedition(cat, HERO, MOON, "qingmao", "standard", 8117)
	d.sim.enemies.clear()
	d.spawn_left = 0
	d.step(0.016, Vector2.ZERO, false, Vector2.ZERO)
	var pt: Dictionary = d.state.next_portals[0]
	d.sim.player_pos = pt.pos + Vector2(0, 90)
	d.step(0.016, Vector2.ZERO, false, Vector2.ZERO)
	check(d.interact_near_portal(), "enter selected door")
	var loaded = Dungeon.from_snapshot(cat, d.snapshot())
	check(loaded != null and loaded.state.trail == {"1": "gu_room"}, "atlas trail survives a save")
	var bad := d.snapshot()
	bad.state.trail["40"] = "boss_room"
	check(Dungeon.from_snapshot(cat, bad) == null, "reject a forged future visit")


func _events() -> void:
	var b := Run.new(cat, HERO, BOAR, "qingmao", 3001)
	check(Events.chapter1_supply_offer(b, 1, "forge_room").get("id") == JADE, "white boar gets jade offer")
	b.weapons.append({"id": JADE, "tier": 0})
	check(Events.chapter1_supply_offer(b, 1, "forge_room").is_empty(), "equipped jade already counts")
	var r := Run.new(cat, HERO, MOON, "qingmao", 3001)
	var event := Events.event_for_room(r, 1, "qingmao", 4)
	check(Events.resolve_event_choice(r, null, 4, event, 1).ok, "get the liquor clue")
	var clue: Dictionary = r.refinement.partial_recipes.qingmao_liquor_clue
	check(clue.answer_id == LIQUOR and clue.candidates.all(func(k): return cat.items_by_id.has(k)), "clue points at real items")
	check(r.try_deduce_partial_recipe(clue.id, LIQUOR).get("unlock_recipe_id") == "liquor_2", "unlock real recipe")
	var old := r.snapshot()
	var previous: Dictionary = old.refinement.partial_recipes.qingmao_liquor_clue
	previous.candidates[0] = "item_ri_liquor_worm"
	previous.answer_id = "item_ri_liquor_worm"
	previous.excluded = ["item_ri_liquor_worm", LIGHT]
	previous.unlock_recipe_id = "liquor_four_flavor"
	old.refinement.unlocked_recipes = ["liquor_four_flavor"]
	check(r.restore(old), "restore an older clue")
	clue = r.refinement.partial_recipes.qingmao_liquor_clue
	check(clue.candidates[0] == LIQUOR and clue.answer_id == LIQUOR and clue.excluded == [LIGHT], "repair answer and exclusions")
	check(clue.unlock_recipe_id == "liquor_2" and r.refinement.unlocked_recipes == ["liquor_2"], "migrate old unlock")
	r.gold = 400
	r.rough_stones.append({"grade": "special", "kind": "gold", "amount": 71})
	var previous_stones: Array = r.rough_stones.duplicate(true)
	var shang := Events.event_for_room(r, 3, "shang_arena", 22)
	check(Events.resolve_event_choice(r, null, 22, shang, 0).ok and r.rough_stones == previous_stones, "new event stone does not displace inventory")
	check(not Events.resolve_event_choice(r, null, 22, shang, 0).ok, "no second stone reward")
	var trial := Events.event_for_room(r, 3, "sancha", 25)
	r.cult.zhenyuan = 0.0
	r.cult.proficiency.enslavement = 100.0
	var gold := r.gold
	check(not Events.resolve_event_choice(r, null, 25, trial, 0).ok and r.gold == gold, "no free trial at zero essence")
	r.cult.zhenyuan = float(r.cult.zuida_zhenyuan) * 0.10
	r.cult.purified_essence = r.cult.zhenyuan
	check(Events.resolve_event_choice(r, null, 25, trial, 0).ok and r.gold == gold + 20, "can retry after rejected choice")
	check(r.cult.zhenyuan == 0.0 and r.cult.purified_essence == 0.0, "purified essence cannot exceed remaining essence")
	check(r.cult.proficiency.enslavement == Cult.get_proficiency_cap(r.cult), "trial respects cap")


func _ambush() -> void:
	var d := Dungeon.new()
	d.start_expedition(cat, HERO, MOON, "qingmao", "standard", 1, null, "hardcore")
	d.state.room = 3
	d.state.rooms_cleared = 2
	d.state.battle_serial = 2
	d.run.stats_bonus.stat_luck = -30
	d.enter_current_room()
	var plan: Dictionary = d.sim.event_state.get("ambush", {}).duplicate(true)
	check(not plan.is_empty(), "seed one schedules an ambush")
	if plan.is_empty():
		return
	check(d.snapshot().opener.arena.event_state.get("ambush") == plan, "opener includes the planned attack")
	check(not Ambush.try_schedule_dungeon(d, 0.0), "no duplicate pending ambush")
	_check_rewind(d, plan)
	d.sim.enemies.clear()
	d.spawn_left = 0
	d.elites_left = 0
	d.step(0.016, Vector2.ZERO, false, Vector2.ZERO)
	check(d.remaining_enemies() == 1 and not d.state.room_cleared, "last pending attacker prevents early settlement")
	check(Dungeon.from_snapshot(cat, d.snapshot()) != null, "save while only attacker is pending")
	d.sim.elapsed = 1.7
	Ambush.tick(d.sim, 0.05)
	if d.sim.enemies.is_empty():
		check(false, "ambush must spawn after warning")
		return
	var a: Dictionary = d.sim.event_state.ambush
	var offset: Vector2 = d.sim.enemies.back().pos - d.sim.player_pos
	check(a.dir_label == plan.dir_label and Ambush._direction_from_offset(offset) == plan.dir_label, "warning matches landing direction")
	_check_rewind(d, plan)
	var gone = Dungeon.from_snapshot(cat, d.snapshot())
	if gone != null:
		gone.sim.enemies.clear()
		Ambush.tick(gone.sim, 0.05)
		check(not gone.sim.event_state.ambush.rewarded, "disappearing without a kill gives nothing")
	d.sim._kill_enemy(d.sim.enemies.size() - 1)
	Ambush.tick(d.sim, 0.01)
	check(a.rewarded, "true kill earns the ambush bonus")
	var after: Dictionary = d.run.snapshot()
	Ambush.tick(d.sim, 0.01)
	check(after == d.run.snapshot(), "only one reward")


func _check_rewind(d, plan: Dictionary) -> void:
	var loaded = Dungeon.from_snapshot(cat, d.snapshot())
	check(loaded != null and loaded._rewind_room() and loaded.sim.event_state.get("ambush") == plan, "restore exact plan from checkpoint")


func _room_clear_motion_and_review_fixes() -> void:
	const Motion := preload("res://app/battle_motion.gd")
	const Refine := preload("res://rules/brotato/refinement_system.gd")

	# 1. Room clear clears aim/dash residual & advances motion clock/gait
	var d := Dungeon.new()
	d.start_expedition(cat, HERO, MOON, "qingmao", "standard", 8117)
	d.sim.manual_aim_active = true
	d.sim.aim_world_pos = Vector2(900, 600)
	d.sim.dash_timer = 0.2
	d.sim.enemies.clear()
	d.spawn_left = 0
	d.elites_left = 0
	d.boss_pending = false
	d.step(0.016, Vector2.ZERO, false, Vector2.ZERO)
	check(d.state.room_cleared and not d.sim.manual_aim_active and d.sim.aim_world_pos == Vector2.ZERO
		and d.sim.dash_timer == 0.0, "room clear resets aim reticle and dash state")
	var motion := Motion.new()
	var t0: float = d.sim.elapsed
	for _i in range(10):
		motion.before_step(d.sim, false)
		d.step(0.04, Vector2.RIGHT, true, Vector2(1200, 700))
		motion.after_step(d.sim, 0.04)
	check(d.sim.elapsed > t0 and not d.sim.manual_aim_active and d.sim.aim_world_pos == Vector2.ZERO
		and motion.hero_pose(d.sim).begins_with("run_"), "cleared room animates walking without restoring reticle")
	for _i in range(12):
		motion.before_step(d.sim, false)
		d.step(0.04, Vector2.ZERO, false, Vector2.ZERO)
		motion.after_step(d.sim, 0.04)
	check(motion.hero_pose(d.sim) == "idle", "cleared room returns hero to idle when stopped")

	# 2. awaiting_wild_gu also advances elapsed and clears combat reticle
	var wd := Dungeon.new()
	wd.start_expedition(cat, HERO, MOON, "qingmao", "standard", 910, null, "casual")
	wd.sim.manual_aim_active = true
	wd.sim.aim_world_pos = Vector2(900, 600)
	wd.sim.dash_timer = 0.05
	var host: Dictionary = wd.sim.enemies[0]
	host["hp"] = 1.0
	wd.WILD_GU.release_if_hurt(wd.sim, host)
	wd.spawn_left = 0
	wd.boss_pending = false
	wd.sim.enemies.clear()
	wd.step(0.016, Vector2.ZERO, false, Vector2.ZERO)
	var wt0: float = wd.sim.elapsed
	wd.step(0.04, Vector2.RIGHT, true, Vector2(1100, 650))
	check(wd.awaiting_wild_gu() and wd.sim.elapsed > wt0 and not wd.sim.manual_aim_active
		and wd.sim.dash_timer < 0.05, "awaiting wild gu advances motion clock and clears reticle/dash")

	# 3. valid_saved_orbit checks dao_mode and canon_fusion plan
	var r := Run.new(cat, HERO, MOON, "qingmao", 4201, "standard", "casual")
	r.gold = 400
	r.refinement.materials = {"mortal": 10, "spirit": 10, "rare": 10}
	r.add_item(LIGHT, 2)
	var moon_rec: Dictionary = r.ext.recipes_full.canon_fusion[1]
	var sess: Dictionary = r.begin_orbit_refinement(moon_rec, {"style": "human", "weapon_slot": 0})
	check(Refine.valid_saved_orbit(sess, r), "valid canon_fusion orbit passes")
	var wrong_mode := sess.duplicate(true)
	wrong_mode["dao_mode"] = "hardcore"
	check(not Refine.valid_saved_orbit(wrong_mode, r), "valid_saved_orbit rejects mismatched dao_mode")
	r.remove_item(LIGHT, 2)
	check(not Refine.valid_saved_orbit(sess, r), "valid_saved_orbit rejects canon_fusion missing aux")

	# 4. canon_fusion sealed embryo rejects missing/rebound main gu & counts nurtured bonus
	r.add_item(LIGHT, 2)
	r.add_weapon(MOON, 0)
	r.refinement.nurtured_weapons["slot_0"] = true
	var nut_q: Dictionary = r.preview_recipe_check(moon_rec, {"style": "human", "weapon_slot": 0})
	check(nut_q.ok and bool(nut_q.nurtured), "canon_fusion quote includes nurtured main gu bonus")
	var cf_sess: Dictionary = r.begin_orbit_refinement(moon_rec, {"style": "human", "weapon_slot": 0})
	cf_sess.slots[0].angle = -PI * 0.5
	Refine.trigger_drop(cf_sess)
	var cf_egg: Dictionary = Refine.abort_orbit(cf_sess, r.cult).embryo
	check(not r.preview_recipe_check(moon_rec, {"style": "human", "weapon_slot": 1, "resume_embryo_id": cf_egg.id}).ok,
		"canon_fusion resume rejects switching main gu slot")
	check(r.preview_recipe_check(moon_rec, {"style": "human", "weapon_slot": 0, "resume_embryo_id": cf_egg.id}).ok,
		"canon_fusion resume accepts bound main gu slot")

	# 5. LuckAmbush.valid_plan rejects elite_room
	var est := State.new()
	est.init_expedition("qingmao", RandomNumberGenerator.new())
	est.room = 5
	est.room_type = "elite_room"
	var dummy_amb := {
		"state": "scheduled", "trigger_at": 1.6, "uid": -1,
		"scope": "1", "is_dungeon": true, "rewarded": false, "dir_label": "北方",
	}
	check(not Ambush.valid_plan(dummy_amb, est, [], false), "ambush valid_plan rejects elite_room")

	# 6. Pre-PR#6 dungeon saves missing weave keys still load cleanly
	var legacy_snap: Dictionary = d.snapshot()
	for opt_key in ["custom_recipes", "weave_mastery", "weave_reserve"]:
		legacy_snap.current.run.erase(opt_key)
		if legacy_snap.opener is Dictionary and legacy_snap.opener.has("run"):
			legacy_snap.opener.run.erase(opt_key)
	var legacy_loaded = Dungeon.from_snapshot(cat, legacy_snap)
	check(legacy_loaded != null and legacy_loaded.run.custom_recipes.size() == legacy_loaded.run.WEAVE.SLOTS,
		"pre-weave dungeon save loads with default weave fields")
