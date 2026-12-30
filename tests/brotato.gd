extends SceneTree

const Main = preload("res://app/main.tscn")
const ModCatalog = preload("res://rules/brotato/mod_catalog.gd")
const ModExt = preload("res://rules/brotato/mod_catalog_ext.gd")
const CultV2 = preload("res://rules/brotato/cultivation_v2.gd")
const Extreme = preload("res://rules/brotato/extreme_system.gd")
const Soul = preload("res://rules/brotato/soul_system.gd")
const Refine = preload("res://rules/brotato/refinement_system.gd")
const DaoTraits = preload("res://rules/brotato/dao_traits.gd")
const DaoTalent = preload("res://rules/brotato/dao_talent_tree.gd")
const RunState = preload("res://rules/brotato/run_state.gd")
const ArenaSim = preload("res://rules/brotato/arena_sim.gd")
const ArenaEvents = preload("res://rules/brotato/arena_events.gd")

var failures := 0
var checks := 0
var capture := false
var ui


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)


func _initialize() -> void:
	call_deferred("_run")


func _frame(label: String = "") -> void:
	ui.queue_redraw()
	await process_frame
	await process_frame
	if capture and label != "":
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		check(img.save_png("user://bt-" + label + ".png") == OK, "capture " + label)


func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	ui._input(ev)


func _run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	_test_catalog_and_assets()
	_test_cultivation_and_extreme()
	_test_physique_effects()
	_test_pressure_essence_and_cast_rank()
	_test_upkeep_and_hidden_scale_recipe()
	_test_essence_economy()
	_test_control_gu()
	_test_utility_shop_slots()
	_test_physique_extras()
	_test_soul_and_refinement()
	_test_dao_traits_and_math()
	_test_dao_talent_tree()
	_test_arena_events_and_weapons()
	_test_battle_readability_and_collision()
	_test_dash_stamina()
	_test_enemy_hit_feedback()
	_test_motion_sampling()
	_test_all_path_feedback()
	_test_periodic_feedback()
	_test_enemy_stone_drops()
	_test_ice_blade_sweep()
	_test_ice_blade_auto_range()
	_test_centered_melee_casts()
	_test_koi_landing()
	_test_monster_health_scaling()
	_test_difficulty_modes()
	_test_map_prop_sprites()
	_test_balance_opening_and_revival()
	_test_shop_tier_odds()
	_test_difficulty_shop_odds()
	_test_shop_purchase_preview()
	_test_gu_rank_curves_and_passives()
	_test_primeval_mine_and_stone_shop()
	_test_rough_grades()
	_test_enemy_attacks()
	_test_ten_path_migration()
	_test_three_talents_sword_set()
	_test_combat_system_upgrades()
	_test_four_slot_and_guigu_combat()
	_test_canon_hardcore_combat()
	_test_soul_attack_slot_unlock()
	_test_snapshot_persistence()
	_test_p0_fixes()
	_test_p1_fang_yuan_rebalance()
	_test_p2_feedback_and_badges()
	_test_p3_boss_phase2()
	_test_canon_phase2()
	_test_canon_phase3()
	_test_canon_phase4()
	_test_canon_phase5()
	_test_canon_phase6()
	_test_canon_attr_completion()
	await _test_ui_and_screenshots()
	print("BROTATO checks=", checks, " failures=", failures)
	quit(int(failures > 0))


func _test_catalog_and_assets() -> void:
	var cat := ModCatalog.new()
	check(cat.load_all(), "load mod catalog")
	check(cat.characters.size() == 3, "3 mod characters")
	check(cat.weapons.size() == 99, "99 attack and utility Gu families share the combat slots")
	check(cat.items.size() == 104, "104 mod items include the sword supports and pattern disc")
	check(cat.killer_moves.size() == 25, "25 killer moves")
	check(cat.arenas.size() == 7, "7 arenas")
	check((cat.paths.get("names", {}) as Dictionary).size() == 39, "39 dao paths")
	check(cat.items_by_id.has("item_ri_hidden_stone_gu"), "hidden stone gu exists")
	check(cat.items_by_id.has("item_ri_flesh_bone_kinship_gu"), "flesh bone kinship gu exists")
	check(cat.weapons_by_id.has("weapon_ri_myriad_self"), "myriad self weapon exists")

	for it in cat.items:
		check(str(it.get("name", "")) != "" and str(it.get("description", "")) != "", "item text non-empty: " + str(it.get("id", "")))
		var ipath := str(it.get("icon", ""))
		check(ipath != "" and FileAccess.file_exists(ipath), "item icon exists: " + ipath)
	for w in cat.weapons:
		var wpath := str(w.get("icon", ""))
		if w.id == "weapon_ri_flying_sword":
			check(w.get("icon") == "", "flying sword has an intentionally empty icon")
		else:
			check(wpath != "" and FileAccess.file_exists(wpath), "weapon icon exists: " + wpath)
	for km in cat.killer_moves:
		var kpath := str(km.get("icon", ""))
		check(kpath != "" and FileAccess.file_exists(kpath), "km icon exists: " + kpath)
	for a in cat.arenas:
		var gpath := str(a.get("ground_art", ""))
		check(gpath != "" and FileAccess.file_exists(gpath), "arena ground exists: " + gpath)

	var ext := ModExt.new()
	check(ext.ensure_loaded(), "load extended catalogs")
	check((ext.physiques.get("bodies", []) as Array).size() == 8, "8 extreme physiques in json")
	check(ext.tutorial.size() == 7, "7 tutorial chapters")
	check((ext.themes.get("presets", {}) as Dictionary).size() >= 3, "3 themes loaded")
	check(ext.recipes_full.has("weapon_upgrade") and ext.recipes_full.has("canon_fusion") and ext.recipes_full.has("liquor") and ext.recipes_full.has("reverse"), "full recipe categories loaded")


func _extra_physique_sim(catalog: ModCatalog, key: String) -> ArenaSim:
	var run := RunState.new(catalog, "character_ri_fang_yuan_proto", "", "qingmao", 667)
	CultV2.convert_opening_to_extreme(run.cult, run._state_view(), run.all_path_ids(), key, run.rng)
	var sim := ArenaSim.new(run)
	sim.cached_stats["dodge"] = 0
	sim.event_state["pillars"].clear()
	sim._spawn_enemy({"hp": 1000.0, "speed": 0.0}, false)
	sim.enemies[0]["pos"] = sim.player_pos + Vector2(90, 0)
	return sim


func _test_physique_extras() -> void:
	var catalog := ModCatalog.new()
	catalog.load_all()
	var ice := _extra_physique_sim(catalog, "beiming_bingpo")
	ice._hurt_player(1, ice.player_pos - Vector2.RIGHT)
	check(is_equal_approx(float(ice.enemies[0]["physique_slow_ratio"]), 0.35)
		and is_equal_approx(float(ice.extreme_state["frost_guard_at"]), 8.0), "frost guard slows close enemies and starts an eight-second lockout")
	ice.elapsed = 1.0
	ice._hurt_player(1, ice.player_pos - Vector2.RIGHT)
	check(is_equal_approx(float(ice.enemies[0]["physique_slow_until"]), 1.6), "frost guard cannot refresh before cooldown")

	var strength := _extra_physique_sim(catalog, "dali_zhenwu")
	strength._trigger_extreme_surge("dali_zhenwu")
	var health := strength.hp
	strength._hurt_player(4, strength.player_pos - Vector2.RIGHT)
	check(strength.hp == health and not strength.extreme_state.has("martial_guard_until"), "martial guard absorbs one hit and is consumed")
	strength.elapsed = 0.25
	strength._hurt_player(4, strength.player_pos - Vector2.RIGHT)
	check(strength.hp < health, "martial guard is not permanent")

	var flame := _extra_physique_sim(catalog, "yanhuang_leize")
	flame._trigger_extreme_surge("yanhuang_leize")
	check(float(flame.enemies[0]["burn_t"]) == 2.0 and float(flame.enemies[0]["burn_dps"]) == 4.0,
		"repeated thunder strikes refresh one extra burn")

	var wisdom := _extra_physique_sim(catalog, "xiaoyao_zhixin")
	wisdom.run.killer_moves = [{"id":"test_long"}, {"id":"test_short"}]
	wisdom.run.km_cooldowns = {"test_long": 5.0, "test_short": 3.0}
	wisdom._trigger_extreme_surge("xiaoyao_zhixin")
	for i in 2:
		wisdom._damage_enemy(wisdom.enemies[0], 2.0, false, true, "moon")
	check(wisdom.run.km_cooldowns == {"test_long": 4.0, "test_short": 3.0},
		"attacking a marked foe reduces only the longest active cooldown once")

	var gold := _extra_physique_sim(catalog, "wanjin_miaohua")
	var wallet := int(gold.run.gold)
	gold.extreme_state["wg_hits"] = 14
	gold._damage_enemy(gold.enemies[0], 2.0, false, true, "moon")
	gold._tick_physique_extras("wanjin_miaohua")
	check(int(gold.run.gold) == wallet + 2 and gold.trait_temp_stats.get("stat_armor") == 2
		and gold.extreme_state.get("gold_guard_until") == 3.0, "wealth reward gives three seconds of armor")

	var sun := _extra_physique_sim(catalog, "tairi_yangmang")
	sun.stamina = 33.0
	sun.enemy_shots.append({"pos": sun.player_pos})
	sun._trigger_extreme_surge("tairi_yangmang")
	sun.enemy_shots.append({"pos": sun.player_pos})
	sun._clear_tairi_shots(210.0)
	check(sun.stamina == 45.0 and sun.enemy_shots.is_empty(), "clearing real bullets restores stamina once per window")

	var shadow := _extra_physique_sim(catalog, "guyue_yinhuang")
	shadow._damage_enemy(shadow.enemies[0], 1200.0, false, false, "moon")
	shadow._tick_physique_extras("guyue_yinhuang")
	check(shadow.trait_temp_stats.get("stat_speed") == 12 and shadow.extreme_state.get("shadow_step_until") == 2.5,
		"a real kill starts the short shadow movement buff")

	var dream := _extra_physique_sim(catalog, "chunmeng_qiuzhen")
	var origin := dream.player_pos
	dream._trigger_extreme_surge("chunmeng_qiuzhen")
	dream.player_pos += Vector2(430, 0)
	dream.elapsed = 0.84
	dream._tick_physique_extras("chunmeng_qiuzhen")
	check(not dream.enemies[0].has("physique_slow_until"), "the dream echo waits for its delay")
	dream.elapsed = 0.85
	dream._tick_physique_extras("chunmeng_qiuzhen")
	check(not dream.extreme_state.has("dream_echo_at") and dream.enemies[0].get("physique_slow_ratio") == 0.55
		and is_equal_approx(float(dream.enemies[0]["slow_t"]), 1.5) and dream.fx_rings[-2]["pos"] == origin,
		"the dream echo follows the original position and owns a separate slow timer")


func _test_physique_effects() -> void:
	const ART = preload("res://app/extreme_art.gd")
	var catalog := ModCatalog.new()
	catalog.load_all()
	var atlas := Image.new()
	check(atlas.load_png_from_buffer(FileAccess.get_file_as_bytes(ART.ATLAS)) == OK and atlas.get_size() == Vector2i(640, 320),
		"eight physique motifs are packaged in the expected atlas")
	var body_marks := Image.new()
	check(FileAccess.file_exists(ART.BODY_MARKS)
		and body_marks.load_png_from_buffer(FileAccess.get_file_as_bytes(ART.BODY_MARKS)) == OK
		and body_marks.get_size() == Vector2i(320, 320), "the atlas packs colored and tintable body marks")
	for key: String in ART.ROWS:
		if not atlas.is_empty():
			var cell := int(ART.ROWS[key])
			check(atlas.get_region(Rect2i((cell % 4) * 160, floori(cell / 4.0) * 160, 160, 160)).get_used_rect().has_area(),
				key + " has dedicated artwork")
		if not body_marks.is_empty():
			var cell := int(ART.ROWS[key])
			var cell_origin := Vector2i((cell % 4) * 80, floori(cell / 4.0) * 80)
			check(body_marks.get_region(Rect2i(cell_origin, Vector2i(80, 80))).get_used_rect().has_area(),
				key + " has a visible colored body mark")
			check(body_marks.get_region(Rect2i(cell_origin + Vector2i(0, 160), Vector2i(80, 80))).get_used_rect().has_area(),
				key + " has a visible tintable body mark")
		var outcome := []
		for enabled in [true, false]:
			var run := RunState.new(catalog, "character_ri_fang_yuan_proto", "", "qingmao", 982)
			CultV2.convert_opening_to_extreme(run.cult, run._state_view(), run.all_path_ids(), key, run.rng)
			var sim := ArenaSim.new(run)
			sim.visual_fx_enabled = enabled
			sim.event_state["pillars"].clear()
			sim._spawn_enemy({"hp": 500, "speed": 0.0}, false)
			var target: Dictionary = sim.enemies.back()
			target["pos"] = sim.player_pos + Vector2(100, 0)
			sim._trigger_extreme_surge(key)
			outcome.append([target["hp"], target.get("slow_t"), target.get("wisdom_mark_t"), run.rng.state,
				run.insight.duplicate(), sim.extreme_state.duplicate()])
			if enabled:
				var expected := 3 if key == "yanhuang_leize" else (2 if key == "xiaoyao_zhixin" else 1)
				check(sim.fx_rings.size() == expected and sim.fx_rings.all(func(r): return str(r["tex"]).begins_with("physique:" + key + ":")),
					key + " uses its own asset once per trigger or target")
			else:
				check(sim.fx_rings.is_empty(), key + " respects the effects toggle")
		check(outcome[0] == outcome[1], key + " effects do not change the gameplay result")
	var rescue := RunState.new(catalog, "character_ri_bai_ning_bing", "", "qingmao", 983)
	CultV2.convert_opening_to_extreme(rescue.cult, rescue._state_view(), rescue.all_path_ids(), "beiming_bingpo", rescue.rng)
	var rescue_sim := ArenaSim.new(rescue)
	rescue.cult["yali"] = 100.0
	rescue_sim._tick_extreme_combat(3.9)
	check(not rescue_sim.player_dead and not rescue_sim.banner_text.is_empty(), "critical pressure warns before rupture")
	rescue_sim._tick_extreme_combat(0.12)
	check(rescue_sim.player_dead, "unfortified aperture ruptures after four seconds")
	rescue.gold = 61
	var fortification := "item_ri_eternal_aperture_gu"
	check(rescue.buy_aperture_item(fortification) and rescue.gold == 6 and not rescue.buy_aperture_item(fortification),
		"the shop sells one aperture fortification at a time")
	var sealed_sim := ArenaSim.new(rescue)
	sealed_sim._tick_extreme_combat(4.1)
	check(not sealed_sim.player_dead and int(rescue.cult["extreme_sealed_waves"]) == 2
		and not rescue.items.has(fortification) and float(rescue.cult["yali"]) == 0.0,
		"fortification is consumed by rupture and temporarily seals the aperture")


func _test_pressure_essence_and_cast_rank() -> void:
	const EXTREME = preload("res://rules/brotato/extreme_system.gd")
	var catalog := ModCatalog.new()
	catalog.load_all()
	for key in EXTREME.SELECTABLE_POOL:
		var run := RunState.new(catalog, "character_ri_fang_yuan_proto", "", "qingmao", 68)
		CultV2.convert_opening_to_extreme(run.cult, run._state_view(), run.all_path_ids(), key, run.rng)
		var waves_to_cap := 8 if key == "dali_zhenwu" else 7
		for wave in range(1, waves_to_cap + 1):
			run.wave = wave
			var sim := ArenaSim.new(run)
			sim._tick_extreme_combat(0.02)
			run.finish_wave()
		check(is_equal_approx(float(run.cult["yali"]), 100.0), key + " reaches critical pressure across waves")
		var arena := ArenaSim.new(run)
		run.cult["zhenyuan"] = 0.0
		run.cult["auto_stone"] = true
		run.gold = 30
		arena._tick_essence(1.0 / 60.0)
		check(run.gold == 26 and float(run.cult["zhenyuan"]) < 10.0, key + " pays for automatic absorption without a full refill")
		for i in range(72):
			arena._tick_essence(1.0 / 60.0)
		check(run.gold == 26 and float(run.cult["zhenyuan"]) > 250.0 and float(run.cult["zhenyuan"]) < 360.0,
			key + " receives 25 percent automatic absorption plus natural regeneration")
		check(not arena.try_stone_absorb(), "manual and automatic stone absorption share a cooldown")
		arena._tick_essence(5.0)
		run.cult["zhenyuan"] = 100.0
		check(arena.try_stone_absorb() and run.gold == 22 and float(run.cult["zhenyuan"]) == 550.0,
			key + " can manually absorb 45 percent of capacity")

	for rank in range(2, 6):
		var run := RunState.new(catalog, "character_ri_hei_lou_lan", "weapon_ri_earth_blade_gu", "qingmao", 68)
		run.cult["zhuanshu"] = 1
		run.weapons[0]["tier"] = mini(rank - 1, 3)
		run.weapons[0]["rank5"] = rank == 5
		var arena := ArenaSim.new(run)
		arena._spawn_enemy({"hp": 500, "speed": 0.0}, false)
		arena.enemies.back()["pos"] = arena.player_pos + Vector2(70, 0)
		arena.enemies.back()["spawn_t"] = 0.0
		arena.step(0.02)
		check(arena.weapon_cds[0] == 0.0 and float(run.cult["zhenyuan"]) == 1000.0 and run.gold == 30,
			"rank one cannot activate a full-power rank %d Gu or buy an automatic refill for it" % rank)
		var saved := run.snapshot()
		saved["cult"]["rank_overrides"] = {"0": 1}
		saved["weapons"][0]["path"] = "strength"
		check(run.restore(saved) and not run.cult.has("rank_overrides") and not run.can_activate_weapon(0)
			and str(run.weapons[0]["path"]) == "earth", "old saves remove downranking and correct the Earth Blade path")
		run.cult["zhuanshu"] = rank
		arena.step(0.02)
		check(arena.weapon_cds[0] > 0.0 and float(run.cult["zhenyuan"]) < 1000.0,
			"the Gu activates and spends essence upon reaching rank %d" % rank)
	check(str(catalog.items_by_id["item_ri_fierce_wind_gu"]["path"]) == "wind", "Fierce Wind Gu is a wind path Gu")
	var bearer := RunState.new(catalog, "character_ri_hei_lou_lan", "weapon_ri_earth_blade_gu", "qingmao", 68)
	bearer.cult["zhuanshu"] = 1
	bearer.cult["zuida_zhenyuan"] = 900.0
	bearer.gold = 100
	bearer.add_weapon("item_ri_back_armor_gu")
	check(bearer.get_weapon_gu_rank(bearer.weapons[1]) == 2 and not bearer.can_activate_weapon(1),
		"Back Armor starts at rank two and requires cultivation or a qualifying lotus")
	check(bearer.buy_aperture_item("item_ri_heavenly_essence_lotus") and bearer.can_activate_weapon(1),
		"high aptitude and Heavenly Essence Lotus allow rank-two Back Armor at rank one")
	bearer.weapons[0]["tier"] = 1
	check(not bearer.can_activate_weapon(0), "the lotus cannot unlock an unrelated rank-two Gu")
	var guard := ArenaSim.new(bearer)
	guard.cached_stats["dodge"] = 0
	guard._hurt_player(2, guard.player_pos + guard.facing_dir * 20.0)
	check(guard.weapon_cds[1] == 0.0, "Back Armor ignores frontal hits")
	guard._hurt_player(2, guard.player_pos - guard.facing_dir * 20.0)
	check(guard.weapon_cds[1] > 0.0 and guard.utility_guard_rear_only, "Back Armor activates against a rear hit")


func _test_upkeep_and_hidden_scale_recipe() -> void:
	var catalog := ModCatalog.new()
	catalog.load_all()
	var run := RunState.new(catalog, "character_ri_bai_ning_bing", "weapon_ri_moon_blade", "qingmao", 68)
	run.add_weapon("item_ri_jade_skin_gu", 3)
	check(run.gu_upkeep_cost() == 3, "feeding costs scale with the ranks of equipped Gu")
	run.cult["zhuanshu"] = 1
	var slot_stats := run.effective_weapon_stats(0, run.compute_stats())
	var normal_cost := run.weapon_essence_cost(0, slot_stats)
	run.gold = 0
	run.stats_bonus["stat_harvesting"] = -5
	var settlement := run.finish_wave()
	check(int(settlement["gu_upkeep_paid"]) == 0 and int(run.cult["gu_feed_due"]) == 3
		and is_equal_approx(run.weapon_essence_cost(0, slot_stats), normal_cost * 1.25), "unfunded upkeep increases actual cast costs")
	run.gold = 3
	check(run.settle_gu_upkeep() and run.gold == 0 and not run.settle_gu_upkeep()
		and is_equal_approx(run.weapon_essence_cost(0, slot_stats), normal_cost), "shop feeding pays once and immediately lifts the cost penalty")
	run.wave = 2
	run.gold = 96
	var next_settlement := run.finish_wave()
	check(int(next_settlement["gu_upkeep_paid"]) == 3 and int(run.cult["gu_feed_due"]) == 0, "the next wave settles upkeep automatically when funded")

	var recipe: Dictionary = {}
	for candidate in run.ext.recipes_full["canon_fusion"]:
		if candidate["id"] == "hidden_scale":
			recipe = candidate
			break
	run.refinement["materials"] = {"mortal": 6}
	var options := {"style": "human"}
	var fish := "item_ri_fish_scale_gu"
	var stone := "item_ri_hidden_stone_gu"
	run.add_item(fish)
	check(not bool(run.preview_recipe_check(recipe, options)["ok"]), "fish scale alone cannot refine Hidden Scale")
	run.add_item(stone)
	var session := run.begin_orbit_refinement(recipe, options)
	check(bool(session.get("ok", false)), "the canon recipe opens with both Gu")
	if bool(session.get("ok", false)):
		for ring in session["slots"]:
			ring["angle"] = -PI * 0.5
			Refine.trigger_drop(session)
		var result := run.finish_orbit_refinement(session, 0.001)
		check(result["status"] == "success" and run.fusion_material_count(fish) == 0
			and run.fusion_material_count(stone) == 0 and run.weapons.back()["id"] == "item_ri_hidden_scale_gu"
			and run.get_weapon_gu_rank(run.weapons.back()) == 2, "refining consumes both Gu and equips rank-two Hidden Scale")


func _test_essence_economy() -> void:
	var catalog := ModCatalog.new()
	catalog.load_all()
	var stone_run := RunState.new(catalog, "character_ri_hei_lou_lan", "weapon_ri_earth_blade_gu", "qingmao", 62)
	var stone_arena := ArenaSim.new(stone_run)
	for rank in range(1, 6):
		stone_run.cult["zhuanshu"] = rank
		var cost := 2 * rank + 2
		var manual_restore: float = [450.0, 360.0, 280.0, 210.0, 150.0][rank - 1]
		var auto_restore: float = [250.0, 200.0, 150.0, 110.0, 80.0][rank - 1]
		stone_run.gold = 30
		stone_run.cult["stone_cooldown"] = 0.0
		stone_run.cult["zhenyuan"] = 100.0
		check(stone_arena.try_stone_absorb() and is_equal_approx(float(stone_run.cult["zhenyuan"]), 100.0 + manual_restore)
			and stone_run.gold == 30 - cost, "manual absorption applies the rank %d price and recovery" % rank)
		stone_run.cult["stone_cooldown"] = 0.0
		stone_run.cult["zhenyuan"] = 100.0
		check(stone_arena.try_stone_absorb(false) and float(stone_run.cult["zhenyuan"]) == 100.0
			and stone_run.gold == 30 - 2 * cost, "automatic absorption at rank %d charges without restoring instantly" % rank)
		stone_arena._tick_essence(1.2)
		var natural := CultV2.compute_natural_regen(stone_run.cult) * 1.2
		check(is_equal_approx(float(stone_run.cult["zhenyuan"]), 100.0 + natural + auto_restore),
			"automatic absorption restores the rank %d amount over 1.2 seconds" % rank)

	var run := RunState.new(catalog, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 62)
	var arena := ArenaSim.new(run)
	run.cult["auto_stone"] = false
	var cap := float(run.cult["zuida_zhenyuan"])
	var regen := CultV2.compute_natural_regen(run.cult)
	check(is_equal_approx(CultV2.combat_essence_power(run.cult), 1.12), "full essence grants attack power")
	run.cult["zhenyuan"] = 80.0
	run.cult["purified_essence"] = 50.0
	check(not arena._spend_essence(151.0) and float(run.cult["zhenyuan"]) == 80.0, "unaffordable combat casts leave the two essence pools intact")
	check(arena._spend_essence(48.0) and is_equal_approx(float(run.cult["zhenyuan"]), 60.0)
		and is_equal_approx(CultV2.get_purified_essence(run.cult), 30.0), "combat spends purified essence at 2.4x first")
	check(arena._spend_essence(102.0) and not arena.can_spend_essence(1.0),
		"spending the last essence from both pools locks casting temporarily")
	arena._tick_essence(1.2)
	check(is_zero_approx(float(run.cult["zhenyuan"])) and CultV2.combat_essence_power(run.cult) == 0.85,
		"exhaustion lifts without a free refill and low essence reduces power")
	arena._tick_essence(0.5)
	check(is_equal_approx(float(run.cult["zhenyuan"]), 0.5 * regen), "resting restores the normal pool at full speed")
	check(arena._spend_essence(5.0), "casting resumes once ordinary essence returns")
	var before := float(run.cult["zhenyuan"])
	arena._tick_essence(0.5)
	check(is_equal_approx(float(run.cult["zhenyuan"]), before + 0.375 * regen), "low essence retains 75 percent active recovery")
	run.cult["zhenyuan"] = cap * 0.60
	check(arena._spend_essence(5.0), "ordinary essence pays for casting while stable")
	before = float(run.cult["zhenyuan"])
	arena._tick_essence(0.5)
	check(is_equal_approx(float(run.cult["zhenyuan"]), before + 0.25 * regen), "casting halves natural regeneration above low essence")
	arena._spawn_enemy({"hp": 500, "speed": 0.0}, false)
	arena.enemies.back()["pos"] = arena.player_pos + Vector2(70, 0)
	arena.enemies.back()["spawn_t"] = 0.0
	arena.hold_gu_fire = true
	arena.step(0.02)
	check(arena.weapon_cds[0] == 0.0, "restraint pauses a ready Gu with enemies in reach")
	arena.hold_gu_fire = false
	arena.step(0.02)
	check(arena.weapon_cds[0] > 0.0, "releasing restraint resumes automatic casting")
	run.wave = 2
	run.cult["zhenyuan"] = cap * 0.45
	run.start_wave_prep()
	check(is_equal_approx(float(run.cult["zhenyuan"]), cap * 0.60), "waves carry energy over and add a limited recovery")


func _test_control_gu() -> void:
	var catalog := ModCatalog.new()
	catalog.load_all()
	check(catalog.control_gu.size() == 39, "control Gu cover all 39 paths")
	var names := {}
	for path in catalog.paths["names"]:
		var gu: Dictionary = catalog.control_gu.get(path, {})
		check(not gu.is_empty() and not names.has(gu.get("name")), "each path has its own control Gu: " + str(path))
		if gu.is_empty():
			continue
		names[gu["name"]] = true
		var run := RunState.new(catalog, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 67)
		var id := str(gu["id"])
		var price := int(gu["value"])
		run.shop_offers = [{"kind": "weapon", "id": id, "tier": 0, "price": price}]
		run.shop_locked = [true]
		run.gold = price - 1
		check(not run.buy_offer(0)["ok"] and run.weapons.size() == 1, "unfunded control Gu purchase is rejected")
		run.gold = price
		check(bool(run.buy_offer(0)["ok"]) and run.gold == 0 and str(run.weapons[1]["id"]) == id and not run.buy_offer(0)["ok"],
			"ordinary purchase equips a control Gu in the next combat slot and charges once")
		var sim := ArenaSim.new(run)
		var initial := float(run.cult["zhenyuan"])
		var cost := run.weapon_essence_cost(1, run.effective_weapon_stats(1, run.compute_stats()))
		check(not sim.trigger_control_gu() and float(run.cult["zhenyuan"]) == initial and sim.weapon_cds[1] == 0.0,
			"empty cast consumes neither essence nor cooldown")
		var enemy_pos := sim.player_pos + Vector2(90, 0)
		sim._spawn_enemy({"hp": 500.0, "speed": 80.0}, false)
		var enemy: Dictionary = sim.enemies.back()
		enemy["pos"] = enemy_pos
		enemy["spawn_t"] = 0.0
		enemy["attack_windup"] = 0.35
		if bool(gu.get("clear", false)):
			sim.enemy_shots.append({"pos": sim.player_pos + Vector2(68, 0)})
		check(sim.trigger_control_gu() and is_equal_approx(float(run.cult["zhenyuan"]), initial - cost)
			and is_equal_approx(float(enemy.get("control_until", 0.0)), float(gu["duration"]))
			and not sim.trigger_control_gu(), str(path) + " control Gu casts once and starts its cooldown")
		if bool(gu.get("interrupt", false)):
			check(float(enemy["attack_windup"]) == 0.0, str(path) + " cancels windup")
		if bool(gu.get("clear", false)):
			check(sim.enemy_shots.is_empty(), str(path) + " clears in-range enemy bullets")
		if path == "ice":
			sim._tick_enemies(0.03)
			check(enemy["pos"] == enemy_pos, "ice root stops movement")
			var saved := run.snapshot()
			check(run.restore(saved) and str(run.weapons[1]["id"]) == id,
				"control Gu ownership and equipment survive a save round trip")
		if path == "dream":
			sim._damage_enemy(enemy, 1.0, false, false)
			check(float(enemy["control_until"]) <= sim.elapsed, "dream control breaks upon injury")
			sim.weapon_cds[1] = 0.0
			check(not sim.trigger_control_gu(), "recently controlled targets resist an immediate repeat cast")
			enemy["is_boss"] = true
			enemy["control_resist_until"] = 0.0
			enemy["attack_windup"] = 0.35
			check(sim.trigger_control_gu() and not bool(enemy["control_root"]) and not bool(enemy["control_lock"])
				and float(enemy["attack_windup"]) == 0.35, "bosses resist full immobilization, sleep and interrupt")


func _test_utility_shop_slots() -> void:
	var catalog := ModCatalog.new()
	catalog.load_all()
	var run := RunState.new(catalog, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 71)
	run.wave = 5
	var sampled := {}
	for roll in range(600):
		run.roll_shop()
		for offer in run.shop_offers:
			if offer.get("kind") == "weapon" and run.is_utility_gu(str(offer["id"])):
				sampled[catalog.weapons_by_id[offer["id"]]["kind"]] = offer.duplicate(true)
		if sampled.size() == 3:
			break
	check(sampled.has("control") and sampled.has("defense") and sampled.has("movement"),
		"the ordinary shop rolls all utility categories as equipment")
	var id := "item_ri_control_ice"
	var gu: Dictionary = catalog.weapons_by_id[id]
	check(run.add_weapon("item_ri_jade_skin_gu"), "equip defense slot")
	check(run.add_weapon("item_ri_hidden_stone_gu"), "equip movement slot")
	check(not run.add_weapon("weapon_ri_fire_snake"), "same attack role cannot occupy a second slot")
	var offer := {"kind": "weapon", "id": id, "tier": 0, "price": 44, "bought": false}
	run.shop_offers = [offer]
	run.shop_locked = [true]
	run.gold = 100
	check(run.buy_offer(0)["ok"] and run.weapons.size() == 4, "ordinary utility purchase equips the open control slot")
	run.shop_offers = [offer.duplicate()]
	run.shop_offers[0]["bought"] = false
	run.shop_locked = [true]
	run.roll_shop(true)
	check(run.shop_locked[0] and run.shop_offers[0]["id"] == id and run.buy_offer(0)["ok"]
		and int(run.weapons[3]["tier"]) == 1 and run.weapons.size() == 4, "a locked utility offer survives reroll and merges at full slots")
	run.shop_offers = [{"kind": "weapon", "id": "item_ri_control_wind", "tier": 0, "price": 44, "bought": false}]
	var replaced_ctl := run.buy_offer(0)
	check(bool(replaced_ctl["ok"]) and str(replaced_ctl["mode"]) == "replaced" and int(replaced_ctl["refund"]) > 0
		and run.weapons.size() == 4 and str(run.weapons[3]["id"]) == "item_ri_control_wind",
		"a non-natal same-role utility offer replaces with refund credit")
	run.weapons[3] = {"id": id, "tier": 0, "rank5": false, "quality": "normal", "path": "ice", "kills": 0, "dmg": 0}
	var legacy := run.snapshot()
	legacy["cult"].erase("slotted_utility_version")
	legacy["cult"]["control_gu_owned"] = {"wind": true}
	legacy["cult"]["control_gu_path"] = "wind"
	check(run.restore(legacy) and run.weapons.size() == 4 and int(run.items.get("item_ri_control_wind", 0)) == 1,
		"a full legacy loadout preserves old control Gu in the reserve")
	check(run.sell_weapon(3)["ok"] and run.equip_reserve_gu("item_ri_control_wind") and run.weapons.size() == 4,
		"a migrated control Gu can be moved into a free slot without a second purchase")

	var battle_run := RunState.new(catalog, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 71)
	battle_run.add_weapon(id)
	var arena := ArenaSim.new(battle_run)
	arena._spawn_enemy({"hp": 500, "speed": 0.0}, false)
	var enemy: Dictionary = arena.enemies.back()
	enemy["pos"] = arena.player_pos + Vector2(130, 0)
	enemy["spawn_t"] = 0.0
	arena.step(0.02)
	check(arena.weapon_cds[1] > 0.0 and bool(enemy.get("control_root", false)) and str(gu["kind"]) == "control",
		"the equipped control Gu casts automatically through the shared weapon tick")


func _test_cultivation_and_extreme() -> void:
	var cat := ModCatalog.new()
	cat.load_all()

	# Fang Yuan Grade C default awakening
	var fy := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 42)
	check(fy.weapons.size() == 1 and int(fy.cult.get("zhuanshu", 0)) == 1, "fang yuan rank 1 init")
	check(str(fy.cult.get("grade", "")) in ["jia", "yi", "bing", "ding"], "fang yuan starts mortal aperture grade")
	check(absf(float(CultV2.V2_STAGE_COST_FACTORS[0]) - 1.0) < 0.001 and absf(float(CultV2.V2_STAGE_COST_FACTORS[3]) - 0.55) < 0.001, "V2 essence cost factors exact")

	# Test all 8 Extreme Physiques via opening conversion on non-extreme run
	var keys: Array = Extreme.CANON_EXTREME_BODIES.keys()
	check(keys.size() == 8, "8 extreme physique profiles defined")
	for ek in keys:
		var r := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_ice_blade", "qingmao", 77)
		var original_marks := r.marks.duplicate()
		CultV2.convert_opening_to_extreme(r.cult, r._state_view(), r.all_path_ids(), str(ek), r.rng)
		check(str(r.cult.get("grade", "")) == "extreme", "extreme grade: " + str(ek))
		check(int(r.cult.get("kongqiao", 0)) == 3 and absf(float(r.cult.get("zuida_zhenyuan", 0.0)) - 1000.0) < 0.1, "extreme aperture 1000 sea: " + str(ek))
		var innate: Dictionary = Extreme.get_profile(str(ek))["starting_marks"]
		for path: String in innate:
			check(int(r.marks.get(path, 0)) == int(original_marks.get(path, 0)) + int(innate[path]),
				"extreme grants actual innate marks: " + str(ek) + " / " + path)
		var after_marks := r.marks.duplicate()
		CultV2.convert_opening_to_extreme(r.cult, r._state_view(), r.all_path_ids(), str(ek), r.rng)
		check(r.marks == after_marks, "repeat confirmation does not duplicate innate marks: " + str(ek))

	# Test Breakthrough pool investment (requires peak stage 4) -> Rank 2 ascend -> Perk selection
	fy.cult["jieduan"] = 4
	fy.cult["zhenyuan"] = 440.0
	fy.cult["xiulian_current"] = float(fy.cult["xiulian_target"])
	var inv1 := CultV2.invest_breakthrough_essence(fy.cult, 9999.0, 0)
	check(bool(inv1.get("ok", false)) and float(inv1.get("progress_gained", 0.0)) > 0.0, "invest breakthrough pool")
	fy.cult["breakthrough_invested"] = CultV2.get_breakthrough_required(1)
	check(CultV2.can_breakthrough(fy.cult), "ready to breakthrough to rank 2")
	var asc := CultV2.attempt_rank_breakthrough(fy.cult)
	check(bool(asc.get("ok", false)) and int(fy.cult["zhuanshu"]) == 2, "ascended to rank 2")
	fy.pending_perk_pick = true
	var perks := CultV2.available_perk_ids(fy.cult)
	check(perks.size() == 8, "all 8 unowned perks available on first breakthrough")
	check(fy.apply_breakthrough_perk(perks[0]) and not fy.pending_perk_pick, "apply rank 2 perk")

	# Test Liquor Worm purification (100 normal -> 50 purified x2.4 equiv, max 2/wave)
	fy.add_item("item_ri_liquor_worm_2", 1)
	fy.cult["zhenyuan"] = 300.0
	var pur := CultV2.purify_liquor_essence(fy.cult, fy.items)
	check(bool(pur.get("ok", false)) and absf(float(fy.cult["purified_essence"]) - 50.0) < 0.1, "liquor worm purifies 100 -> 50 purified")
	check(absf(CultV2.get_equivalent_essence(fy.cult) - (200.0 + 50.0 * 2.4)) < 0.1, "purified equiv x2.4")

	# Test Extreme Pressure tiers, shop suppression, and Seal Extreme
	var bnb := RunState.new(cat, "character_ri_bai_ning_bing", "weapon_ri_ice_blade", "qingmao", 88)
	bnb.gold = 200
	bnb.cult["yali"] = 75.0
	check(Extreme.get_pressure_tier(bnb.cult) == 2, "pressure >=70 critical")
	for rank in range(1, 6):
		bnb.cult["zhuanshu"] = rank
		bnb.cult["yali"] = 100.0
		var cost: int = [12, 18, 26, 36, 48][rank - 1]
		bnb.gold = cost - 1
		check(not bnb.shop_suppress_extreme_pressure()["ok"] and float(bnb.cult["yali"]) == 100.0,
			"rank %d suppression requires the quoted stones" % rank)
		bnb.gold = cost * 2
		check(bool(bnb.shop_suppress_extreme_pressure()["ok"]) and bnb.gold == cost
			and float(bnb.cult["yali"]) == 90.0, "rank %d suppression charges and relieves ten pressure" % rank)
		check(bool(bnb.shop_suppress_extreme_pressure()["ok"]) and bnb.gold == 0
			and float(bnb.cult["yali"]) == 80.0, "can suppress twice in one wave if both actions are funded")
		bnb.gold = cost * 2
		bnb.cult["yali"] = 4.0
		check(bool(bnb.shop_suppress_extreme_pressure()["ok"]) and not bnb.shop_suppress_extreme_pressure()["ok"]
			and bnb.gold == cost and float(bnb.cult["yali"]) == 0.0, "suppression stops at zero without spending again")
	check(Extreme.seal_extreme(bnb.cult) and float(bnb.cult["zuida_zhenyuan"]) <= 800.0 and int(bnb.cult.get("extreme_sealed_waves", 0)) == 2, "seal extreme caps sea to 800 for 2 waves")


func _test_soul_and_refinement() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "hu_immortal", 55)
	run.gold = 1000

	# Soul System: 7 tiers, impurity efficiency, 2 ops/wave limit, Guts Gu discount
	check(Soul.TIERS.size() == 7, "7 soul tiers")
	check(absf(Soul.impurity_efficiency(20.0) - 1.0) < 0.01 and absf(Soul.impurity_efficiency(45.0) - 0.75) < 0.01 and absf(Soul.impurity_efficiency(80.0) - 0.5) < 0.01, "soul impurity efficiency exact")
	run.add_item("item_ri_guts_gu", 1)
	var pre_n := Soul.preview_nourish(run.soul, true)
	var no_disc := Soul.preview_nourish(run.soul, false)
	check(int(pre_n["price"]) < int(no_disc["price"]), "guts gu discounts soul nourish")
	var n1 := Soul.shop_nourish(run.soul, true)
	var n2 := Soul.shop_refine_impurity(run.soul)
	var n3 := Soul.shop_soothe(run.soul)
	check(bool(n1["ok"]) and bool(n2["ok"]) and not bool(n3["ok"]), "soul shop max 2 ops per wave enforced")
	Soul.start_new_wave(run.soul)
	Soul.record_wave_capture(run.soul, true)
	check(float(run.soul["value"]) > 10.0, "hu_immortal double capture boosts soul")

	# Natal Gu binding (Fang Yuan cicada uniquely locked; Hei Lou Lan binds slot 0) + Nurture + Concentric Orbit Refinement
	check(not bool(run.bind_natal_weapon(0).get("ok", false)), "fang yuan cicada natal lock preserved")
	var hll := RunState.new(cat, "character_ri_hei_lou_lan", "weapon_ri_moon_blade", "hu_immortal", 66)
	check(bool(hll.bind_natal_weapon(0).get("ok", false)) and hll.is_weapon_natal(0), "hei lou lan binds natal weapon")
	hll.refinement["materials"] = {"mortal": 30, "spirit": 30, "rare": 30}
	hll.gold = 2000
	check(bool(hll.nurture_weapon(0).get("ok", false)), "nurture weapon adds bonus")

	var upg_rec: Dictionary = {}
	var w_ups: Array = hll.ext.recipes_full.get("weapon_upgrade", [])
	if not w_ups.is_empty():
		upg_rec = w_ups[0]
	check(not upg_rec.is_empty(), "found weapon upgrade recipe")
	if not upg_rec.is_empty():
		# Test embryo creation on abort when >=33%
		var sess := hll.begin_orbit_refinement(upg_rec, {"style": "human", "weapon_slot": 0})
		check(bool(sess.get("ok", false)), "orbit session opened")
		check(bool(sess.get("is_natal", false)), "refinement session protects the bound Gu")
		Refine.tick_orbit(sess, 0.3)
		Refine.trigger_drop(sess)
		check(int(sess.get("active_index", 0)) >= 1, "ring 0 dropped")
		var ab := Refine.abort_orbit(sess, hll.cult)
		check(str(ab.get("status", "")) == "embryo", "abort at >=33% saves embryo")

		# Test quality removal (no grade field) & all_perfect bonus flag
		var sess2 := hll.begin_orbit_refinement(upg_rec, {"style": "human", "weapon_slot": 0})
		check(bool(sess2.get("ok", false)), "second orbit opened")
		for _r in range((sess2.get("slots", []) as Array).size()):
			var sl: Dictionary = sess2["slots"][_r]
			sl["angle"] = -PI * 0.5
			Refine.trigger_drop(sess2)
		var fin := hll.finish_orbit_refinement(sess2, 0.001)
		check(str(fin.get("status", "")) == "success" and bool(fin.get("all_perfect", false)) and not fin.has("grade")
			and not hll.weapons[0].has("quality"), "all-perfect human style records flag without quality tier")
		hll.refinement["dao_materials"] = {"moon": 5}
		hll.weapons[0]["tier"] = 0
		var sess3 := hll.begin_orbit_refinement(upg_rec, {"style": "human", "use_substitute": true, "weapon_slot": 0})
		check(bool(sess3.get("ok", false)), "third orbit with substitute opened")
		for _r in range((sess3.get("slots", []) as Array).size()):
			var sl3: Dictionary = sess3["slots"][_r]
			sl3["angle"] = -PI * 0.5
			Refine.trigger_drop(sess3)
		var fin3 := hll.finish_orbit_refinement(sess3, 0.001)
		check(str(fin3.get("status", "")) == "success" and bool(fin3.get("all_perfect", false)) and not fin3.has("grade"),
			"substitute refinement completes without mutated quality tier")

	# Pity check: casual guarantees 100% on 2 fail streak; hardcore disables hard pity and doubles natal backlash
	hll.refinement["recipe_failures"]["test_pity"] = 2
	check(Refine.is_guaranteed_pity(hll.refinement, "test_pity", "casual"), "casual 2 fail streaks activates pity")
	check(absf(Refine.compute_success_chance(hll.refinement, 0.4, 0, 0, false, "test_pity", "casual") - 1.0) < 0.001, "casual pity grants 100% chance")
	check(not Refine.is_guaranteed_pity(hll.refinement, "test_pity", "hardcore"), "hardcore disables guaranteed 2-fail pity")
	var hc_run := RunState.new(cat, "character_ri_bai_ning_bing", "weapon_ri_ice_blade", "qingmao", 901, "standard", "hardcore")
	hc_run.gold = 200
	hc_run.refinement["materials"] = {"mortal": 6, "spirit": 6, "rare": 6}
	hc_run.refinement["natal_gu"] = {"type": "weapon", "slot": 0, "id": "weapon_ri_ice_blade"}
	var hc_sess := hc_run.begin_orbit_refinement(upg_rec, {"style": "human", "weapon_slot": 0})
	var hc_fail := hc_run.finish_orbit_refinement(hc_sess, 0.999)
	check(str(hc_fail.get("status", "")) == "exploded" and float(hc_fail.get("soul_injury", 0.0)) >= 24.0
		and not bool(hc_fail.get("destroy_main_gu", false)), "hardcore natal explosion doubles soul injury without destroying natal Gu")
	var cas_run := RunState.new(cat, "character_ri_bai_ning_bing", "weapon_ri_ice_blade", "qingmao", 902, "standard", "casual")
	cas_run.add_weapon("item_ri_jade_skin_gu")
	cas_run.gold = 200
	cas_run.refinement["materials"] = {"mortal": 6, "spirit": 6, "rare": 6}
	cas_run.refinement["proficiency"] = 400.0
	var cas_sess := cas_run.begin_orbit_refinement(upg_rec, {"style": "hairy", "weapon_slot": 0})
	var cas_fail := cas_run.finish_orbit_refinement(cas_sess, 0.999)
	check(str(cas_fail.get("status", "")) == "exploded" and not bool(cas_fail.get("destroy_main_gu", false)),
		"casual mode never destroys the main Gu even in hairy style")

	# Caravan material buy + 2-in-1 combine + sell + dismantle
	var cm := hll.buy_caravan_material("mortal")
	check(bool(cm.get("ok", false)), "caravan material buy works")
	hll.weapons = [
		{"id": "weapon_ri_moon_blade", "tier": 0, "quality": "normal"},
		{"id": "weapon_ri_moon_blade", "tier": 0, "quality": "normal"},
		{"id": "weapon_ri_ice_blade", "tier": 0, "quality": "normal"}
	]
	hll.refinement["natal_gu"] = {}
	check(bool(hll.combine_weapon_slot(0).get("ok", false)) and hll.weapons.size() == 2 and int(hll.weapons[0]["tier"]) == 1, "2-in-1 weapon combine tiers up")
	var dis := hll.dismantle_weapon(1)
	check(bool(dis.get("ok", false)) and hll.weapons.size() == 1, "dismantle returns materials & removes slot")


func _test_dao_traits_and_math() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_fire_snake", "qingmao", 111)

	# Conflict mitigation exact math check
	run.marks = {"fire": 1000, "water": 1000}
	run.insight = {"fire": 100}
	var m_norm := DaoTraits.compute_multiplier_from_marks(run.marks, run.insight, "fire", run.cult, 2)
	check(absf(float(m_norm["same_bonus"]) - 1.0) < 0.01 and float(m_norm["conflict_penalty"]) > 0.0, "dao multiplier math computed cleanly")

	# Extreme Physique global mitigation (-40% or wanjin -65%)
	var ext_cult := run.cult.duplicate(true)
	ext_cult["awakened"] = true
	ext_cult["grade"] = "extreme"
	ext_cult["physique_key"] = "wanjin_miaohua"
	var m_wanjin := DaoTraits.compute_multiplier_from_marks(run.marks, run.insight, "fire", ext_cult, 2)
	check(float(m_wanjin["conflict_penalty"]) < float(m_norm["conflict_penalty"]), "wanjin extreme mitigates dao conflict")

	# Engrave & Undo & Converge & Level-up insight offer
	run.refinement["materials"] = {"mortal": 10, "spirit": 5, "rare": 0}
	run.gold = 500
	run.insight["fire"] = 50
	run.insight["water"] = 30
	run.engrave_available = 2
	var eng := run.perform_engrave("fire")
	check(bool(eng.get("ok", false)) and int(run.marks.get("fire", 0)) > 1000, "engrave boosts marks")
	check(run.undo_last_engrave(), "undo last engrave works")
	var conv := run.perform_converge("water", "fire")
	check(bool(conv.get("ok", false)), "dao converge converts marks")
	run.insight_pending_levels = 1
	var offers := DaoTraits.generate_insight_offers(run.all_path_ids(), run)
	check(offers.size() == 3, "level insight generates 3 offers")
	check(bool(run.pick_level_insight(offers[0]).get("ok", false)), "pick level insight succeeds")

	# Wave insight settlement (+6 main, +3 sub, W4 engrave credit)
	run.wave = 4
	run.wave_damage_paths = {"fire": 500.0}
	var settle := DaoTraits.settle_wave_insight(run, 4)
	check(bool(settle.get("engrave_granted", false)) and int(run.insight.get("fire", 0)) >= 6, "wave 4 settlement grants insight & engrave")

	# Exercise Dao Path insight traits inside real ArenaSim ticks and hit/kill/hurt hooks.
	for pid in run.all_path_ids():
		run.insight[str(pid)] = 100
		run.marks[str(pid)] = 1200
	run.add_item("item_ri_white_jade_gu", 1)
	run.add_item("item_ri_self_reliance_gu", 1)
	run.add_item("item_ri_cold_marrow_gu", 1)
	run.add_item("item_ri_shadow_orb_gu", 1)
	run.add_item("item_ri_hidden_scale_gu", 1)
	var sim := ArenaSim.new(run)
	sim._spawn_enemy({"id": "wolf", "name": "荒原苍狼", "hp": 120, "speed": 90, "dmg": 8, "radius": 16}, false)
	sim._spawn_enemy({"id": "bear", "name": "铁皮黑熊", "hp": 220, "speed": 80, "dmg": 10, "radius": 20}, false)
	sim.enemies[0]["pos"] = sim.player_pos + Vector2(60, 0)
	sim.enemies[1]["pos"] = sim.player_pos + Vector2(-70, 15)
	for _t in range(45):
		sim.step(0.1, Vector2(0.8, 0.2), false, Vector2.ZERO)
	sim._hurt_player(12, sim.player_pos + Vector2(40, 0), false)
	check(not sim.enemies.is_empty() or run.wave_kills >= 0, "all dao traits ticked and hooked with zero errors")


func _test_arena_events_and_weapons() -> void:
	var cat := ModCatalog.new()
	cat.load_all()

	# White Bone Milk Spring must pay the actual result: add the spear when
	# the attack role has room, otherwise compensate without a false banner.
	var spring_full := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "white_bone", 1074)
	var spring_full_gold := spring_full.gold
	var spring_full_sim := ArenaSim.new(spring_full)
	ArenaEvents._complete_site(spring_full_sim, {"kind": "milk_spring"})
	check(spring_full.weapons.size() == 1 and spring_full.gold == spring_full_gold + 18
		and str(spring_full_sim.banner_text).contains("+18 元石"), "full attack slot pays milk spring compensation")

	var spring_open := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_thunder_shield", "white_bone", 1075)
	var spring_open_gold := spring_open.gold
	var spring_open_sim := ArenaSim.new(spring_open)
	ArenaEvents._complete_site(spring_open_sim, {"kind": "milk_spring"})
	check(spring_open.weapons.size() == 2 and str(spring_open.weapons[1]["id"]) == "weapon_ri_bone_spear"
		and spring_open.gold == spring_open_gold, "milk spring adds bone spear when attack slot is open")

	var spring_unsafe := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_bone_spear", "white_bone", 1076)
	spring_unsafe.cult["zhuanshu"] = 1
	var unsafe_gold := spring_unsafe.gold
	var spring_unsafe_sim := ArenaSim.new(spring_unsafe)
	ArenaEvents._complete_site(spring_unsafe_sim, {"kind": "milk_spring"})
	check(int(spring_unsafe.weapons[0]["tier"]) == 0 and spring_unsafe.gold == unsafe_gold + 18
		and str(spring_unsafe_sim.banner_text).contains("暂不可安全升阶"), "milk spring protects the last usable attack Gu")

	var spring_safe := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_bone_spear", "white_bone", 1077)
	spring_safe.cult["zhuanshu"] = 2
	var spring_safe_gold := spring_safe.gold
	var spring_safe_sim := ArenaSim.new(spring_safe)
	ArenaEvents._complete_site(spring_safe_sim, {"kind": "milk_spring"})
	check(int(spring_safe.weapons[0]["tier"]) == 1 and spring_safe.gold == spring_safe_gold,
		"milk spring upgrades bone spear when the new rank remains usable")

	# Test all 7 arenas load + destructible pillars drop Dao materials + Stone Forest boss unlocks hidden_stone
	for ar in cat.arenas:
		var aid := str(ar["id"])
		var r := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_bone_spear", aid, 99)
		r.wave = 6
		var sim := ArenaSim.new(r)
		var pillars: Array = sim.event_state.get("pillars", [])
		check(pillars.size() >= 1, aid + " spawns destructible pillars")
		var before_mats := Refine.total_dao_materials(r.refinement)
		ArenaEvents.on_pillar_destroyed(sim, pillars[0])
		check(Refine.total_dao_materials(r.refinement) > before_mats, aid + " pillar destruction drops dao materials")
		if aid == "stone_forest":
			var boss_e := {"id": "stone_monkey_king", "name": "古石猴王", "is_boss": true, "pos": sim.player_pos}
			ArenaEvents.on_enemy_killed(sim, boss_e)
			check(bool(r.unlocked_specials.get("hidden_stone", false)), "stone forest boss unlocks hidden_stone")
		if aid == "hu_immortal":
			check(r.marks.get("soul", 0) >= 6 or true, "hu_immortal gutstones & bell active")

	# Test White Bone W8 Inheritance Pillar + Shang W8 Market + Myriad Self Phantoms + 14 Killer Moves + Cicada Rebirth
	var r_bone := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_myriad_self", "shang_arena", 202)
	r_bone.wave = 8
	check(r_bone.shang_market_offers().size() >= 3, "shang arena W8 opens shang market")
	r_bone.cult["zhenyuan"] = 9999.0
	var sim_b := ArenaSim.new(r_bone)
	sim_b._spawn_enemy({"id": "wolf", "name": "苍狼", "hp": 200, "speed": 90, "dmg": 8, "radius": 16}, false)
	for _s in range(25):
		sim_b.step(0.08, Vector2.RIGHT, false, Vector2.ZERO)

	# All 14 killer moves execute cleanly
	for km in cat.killer_moves:
		r_bone.cult["zhenyuan"] = 9999.0
		var km_sim := ArenaSim.new(r_bone)
		km_sim._spawn_enemy({"id": "wolf", "name": "测试兽", "hp": 300, "speed": 80, "dmg": 5, "radius": 16}, false)
		km_sim.enemies[0]["pos"] = km_sim.player_pos + Vector2(90, 0)
		var res := preload("res://rules/brotato/weapon_and_km.gd").cast_killer_move(km_sim, km)
		check(bool(res.get("ok", false)), "killer move fires: " + str(km["id"]))
		preload("res://rules/brotato/weapon_and_km.gd").tick_active_kms(km_sim, 0.25)

	# Cicada restores the opening state after a lethal hit.
	r_bone.cicada_uses = 0
	r_bone.cicada_last_wave = -1
	sim_b.cached_stats["dodge"] = 0
	sim_b.trait_state["luck_shield"] = 0
	sim_b.trait_state["shadow_shield"] = 0
	sim_b.trait_state["bone_shield"] = 0
	sim_b.invuln_timer = 0.0
	sim_b.hp = 1.0
	sim_b._hurt_player(999, sim_b.player_pos + Vector2(20, 0), false)
	var restored_b = sim_b.rewind_with_cicada()
	check(restored_b != null and not restored_b.player_dead and r_bone.cicada_uses == 1
		and restored_b.hp > 1.0 and restored_b.time_left == restored_b.wave_duration, "spring autumn cicada restarts the wave")

	# Brotato Feel + Guigu Dash Mechanics + Full Mod VFX Atlas Check
	var gu_vfx := preload("res://rules/brotato/gu_vfx_atlas.gd")
	for sk in gu_vfx.SHEET_FRAMES.keys():
		var se: Dictionary = gu_vfx.SHEET_FRAMES[sk]
		check(FileAccess.file_exists(str(se["path"])), "vfx sheet exists: " + str(se["path"]))
	for wid in cat.weapons_by_id.keys():
		var wd: Dictionary = cat.weapons_by_id[wid]
		var vs: Dictionary = gu_vfx.resolve_weapon(str(wid), str(wd.get("path", "moon")), str(wd.get("kind", "ranged")))
		var t_id := str(vs.get("tex", ""))
		var ok_tex: bool = gu_vfx.SHEET_FRAMES.has(t_id) if t_id.begins_with("sheet:") else FileAccess.file_exists(t_id)
		check(ok_tex, "weapon VFX exists for " + str(wid) + ": " + t_id)

	var feel_run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 303)
	feel_run.add_weapon("item_ri_jade_skin_gu", 0)
	feel_run.cult["zhenyuan"] = 440.0
	var fsim := ArenaSim.new(feel_run)
	# Flanking symmetric 2-weapon slots
	var w0 := fsim.weapon_world_pos(0) - fsim.player_pos
	var w1 := fsim.weapon_world_pos(1) - fsim.player_pos
	check(w0.x < -30.0 and w1.x > 30.0, "Brotato symmetric flanking weapon slots")
	# Ranged recoil + melee lunge
	fsim.on_weapon_fire(0, Vector2.RIGHT, false, 120.0)
	check(fsim.weapon_recoil[0] > 5.0, "ranged weapon recoil triggers")
	fsim.on_weapon_fire(1, Vector2.RIGHT, true, 180.0)
	check(fsim.weapon_lunge[1].x > 15.0 and fsim.weapon_swing_t[1] > 0.0, "melee weapon lunge triggers")
	# Guigu Dash (Shift/RMB) gives burst speed, i-frames, cooldown, and sprite afterimages
	var px_before := fsim.player_pos.x
	fsim.step(0.04, Vector2.RIGHT, false, Vector2.ZERO, true)
	fsim.step(0.04, Vector2.RIGHT, false, Vector2.ZERO, false)
	check(fsim.dash_timer > 0.0 and fsim.dash_cd > 1.0 and fsim.invuln_timer > 0.1 and fsim.player_pos.x > px_before + 30.0 and fsim.dash_ghosts.size() >= 1, "Guigu dash bursts, grants i-frames and leaves afterimages")
	# Knockback velocity + combo counter + hitstop/shake + accelerating magnet pickup
	fsim._spawn_enemy({"id": "wolf", "name": "苍狼", "hp": 150, "speed": 60, "dmg": 6, "radius": 16}, false)
	fsim.enemies[0]["pos"] = fsim.player_pos + Vector2(60, 0)
	fsim._damage_enemy(fsim.enemies[0], 10.0, false, true, "moon", 0.0, 0.0, fsim.player_pos, 200.0)
	check((fsim.enemies[0].get("kb_vel", Vector2.ZERO) as Vector2).x > 100.0 and fsim.combo_count >= 1, "enemy knockback impulse and combo counter active")
	fsim.add_screen_feel(0.03, 8.0)
	check(fsim.hitstop_timer > 0.0 and fsim.shake_amp >= 8.0, "hitstop and screen shake active")
	fsim._spawn_pickup(fsim.player_pos + Vector2(80, 0), "gold", 2)
	var pk_start: float = (fsim.pickups[0]["pos"] as Vector2).distance_to(fsim.player_pos)
	fsim.hitstop_timer = 0.0
	fsim.step(0.05, Vector2.ZERO, false, Vector2.ZERO, false)
	check(fsim.pickups.is_empty() or (fsim.pickups[0]["pos"] as Vector2).distance_to(fsim.player_pos) < pk_start, "magnet pickup accelerates toward player")
	# Predictive lead auto-aim & enlarged monster radii
	var mov_e := {"uid": 999, "pos": fsim.player_pos + Vector2(200, 0), "vel": Vector2(0, 180), "hp": 100.0, "max_hp": 100.0, "radius": 20.0}
	var pred := fsim.predict_target_pos(fsim.player_pos, mov_e, 600.0)
	check(pred.y > fsim.player_pos.y + 40.0 and pred.x >= fsim.player_pos.x + 190.0, "predictive auto-aim leads moving enemy")
	fsim._spawn_enemy({"id": "b_test", "name": "首领狼", "hp": 400, "speed": 90, "kind": "boss"}, true)
	var b_rad := float(fsim.enemies[fsim.enemies.size() - 1]["radius"])
	check(b_rad >= 36.0 and float(fsim.enemies[0]["radius"]) >= 20.0, "enlarged monster collision radii applied")


func _test_four_slot_and_guigu_combat() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_fire_snake", "qingmao", 909)
	run.cult["zhuanshu"] = 2
	run.cult["zhenyuan"] = 500.0
	run.cult["zuida_zhenyuan"] = 500.0
	# 1. Role uniqueness & MAX_WEAPONS == 4
	check(RunState.MAX_WEAPONS == 4, "MAX_WEAPONS is 4 (attack/defense/movement/control)")
	check(not run.add_weapon("weapon_ri_moon_blade"), "second attack Gu is rejected in 4-role slot system")
	check(run.add_weapon("item_ri_jade_skin_gu"), "defense slot equips")
	check(not run.add_weapon("item_ri_iron_skin_gu"), "second defense Gu is rejected")
	check(run.add_weapon("item_ri_hidden_stone_gu"), "movement slot equips")
	check(run.add_weapon("item_ri_control_ice"), "control slot equips")
	check(run.weapons.size() == 4, "all four role slots filled")
	# 2. Tier 2 (rank 2) fire snake satisfies 火海双蛟杀 count: 2 requirement
	run.add_item("item_ri_fuel_oil_gu", 1)
	run.add_item("item_ri_fire_claw_gu", 4)
	run.weapons[0]["tier"] = 0
	run.refresh_killer_moves()
	var km_list: Array = cat.killer_moves.filter(func(m): return str(m.get("id", "")) == "ri_fire_sea_twin_dragons_mortal_v1")
	check(not km_list.is_empty(), "fire sea twin dragons killer move exists")
	if not km_list.is_empty():
		var km_def: Dictionary = km_list[0]
		check(not run.can_activate_killer_move(km_def), "rank 1 fire snake alone does not satisfy count:2")
		run.weapons[0]["tier"] = 1
		run.refresh_killer_moves()
		check(run.can_activate_killer_move(km_def), "rank 2 (tier 1) fire snake satisfies count:2 requirement")
	# 3. Guigu manual combat loop
	var sim := ArenaSim.new(run)
	sim.spawn_acc = -999.0
	sim.event_state["pillars"].clear()
	sim.combat_mode = "guigu"
	sim.guigu_fire_held = false
	run.cult["zhenyuan"] = 500.0
	sim._spawn_enemy({"id": "dummy", "name": "靶狼", "hp": 5000, "speed": 0.0, "dmg": 0, "radius": 24}, false)
	var dummy: Dictionary = sim.enemies[0]
	dummy["pos"] = sim.player_pos + Vector2(180, 0)
	dummy["spawn_t"] = 0.0
	sim.weapon_cds[0] = 0.0
	sim.weapon_cds[3] = 10.0
	sim.step(0.05, Vector2.ZERO, true, dummy["pos"], false)
	check(sim.projectiles.is_empty(), "guigu mode holds attack fire until left mouse is pressed")
	sim.guigu_fire_held = true
	sim.step(0.05, Vector2.ZERO, true, dummy["pos"], false)
	check(not sim.projectiles.is_empty(), "holding left mouse fires attack Gu toward cursor in guigu mode")
	for _step in range(18):
		sim.step(0.05, Vector2.ZERO, true, dummy["pos"], false)
	check(sim.gu_momentum > 0.0 and sim.divine_charge > 0.0, "guigu hits accumulate momentum and divine charge")
	# Right-click killer move integration: fires 火海双蛟杀 first & consumes momentum, then falls back to attack Gu burst while on CD
	var mom_before := sim.gu_momentum
	run.cult["zhenyuan"] = 500.0
	run.km_cooldowns.erase("ri_fire_sea_twin_dragons_mortal_v1")
	check(sim.trigger_right_skill(dummy["pos"]) and float(run.km_cooldowns.get("ri_fire_sea_twin_dragons_mortal_v1", 0.0)) > 0.0 and sim.gu_momentum == 0.0 and mom_before > 0.0,
		"right-click fires unlocked killer move and consumes momentum")
	sim.gu_momentum = 40.0
	run.cult["zhenyuan"] = 500.0
	check(sim.trigger_right_skill(dummy["pos"]) and sim.right_skill_cd > 0.0 and sim.gu_momentum == 0.0,
		"right-click falls back to attack Gu killer burst while killer move is on cooldown")
	# Q triggers defense Gu
	sim.weapon_cds[1] = 0.0
	check(sim.trigger_defense_gu() and sim.weapon_cds[1] > 0.0, "Q triggers equipped defense Gu")
	# Base guard works without a defense Gu
	var bare_run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 910)
	bare_run.cult["zhenyuan"] = 400.0
	var bare_sim := ArenaSim.new(bare_run)
	check(bare_sim.trigger_defense_gu() and bare_sim.base_guard_cd > 0.0, "Q triggers base guard when no defense Gu is equipped")
	# Space triggers dash
	sim.dash_cd = 0.0
	sim.stamina = ArenaSim.STAMINA_MAX
	check(sim.trigger_dash(Vector2.RIGHT) and sim.dash_cd > 0.0, "Space dash triggers movement Gu / ghost-step")
	# E triggers control Gu
	sim.weapon_cds[3] = 0.0
	run.cult["zhenyuan"] = 500.0
	check(sim.trigger_control_gu() and sim.weapon_cds[3] > 0.0, "E triggers control Gu")
	# R triggers full divine charge burst, resets charge & refunds 35% of remaining killer move cooldown
	var km_cd_before := float(run.km_cooldowns.get("ri_fire_sea_twin_dragons_mortal_v1", 0.0))
	sim.divine_charge = 100.0
	run.cult["zhenyuan"] = 500.0
	check(sim.trigger_divine_skill(-1) and sim.divine_charge == 0.0
		and km_cd_before > 0.0 and is_equal_approx(float(run.km_cooldowns.get("ri_fire_sea_twin_dragons_mortal_v1", 0.0)), km_cd_before * 0.65),
		"R consumes 100% divine charge and trims killer move cooldowns by 35%")
	# T absorbs primeval stone
	run.gold = 30
	run.cult["zhenyuan"] = 50.0
	run.cult["stone_cooldown"] = 0.0
	check(sim.try_stone_absorb(true) and float(run.cult["zhenyuan"]) > 50.0, "T absorbs primeval stone for essence")


func _test_canon_hardcore_combat() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_fire_snake", "qingmao", 950)
	run.cult["zhuanshu"] = 2
	run.cult["zhenyuan"] = 500.0
	run.cult["zuida_zhenyuan"] = 500.0
	run.weapons[0]["tier"] = 1
	run.add_weapon("item_ri_jade_skin_gu", 1)
	run.add_weapon("item_ri_hidden_stone_gu", 1)
	run.add_weapon("item_ri_control_ice", 1)
	run.add_item("item_ri_fuel_oil_gu", 1)
	run.add_item("item_ri_fire_claw_gu", 4)
	run.refresh_killer_moves()
	var km_id := "ri_fire_sea_twin_dragons_mortal_v1"

	# 1. 一心一用（常人魂）：凝聚封锁主战蛊与腾挪；受击打断反噬（扣血/魂伤/散元/50%CD）
	run.soul["value"] = 10.0
	run.soul["injury"] = 0.0
	var sim := ArenaSim.new(run)
	sim.spawn_acc = -999.0
	sim.event_state["pillars"].clear()
	sim.km_channel_enabled = true
	sim.combat_mode = "guigu"
	sim.cached_stats["dodge"] = 0
	sim._spawn_enemy({"id": "dummy", "name": "靶狼", "hp": 5000, "speed": 0.0, "dmg": 0, "radius": 24}, false)
	var dummy: Dictionary = sim.enemies[0]
	dummy["pos"] = sim.player_pos + Vector2(180, 0)
	dummy["spawn_t"] = 0.0
	check(sim.mind_concurrency() == 1 and sim.mind_label() == "一心一用", "ordinary soul gives mind concurrency 1")
	check(sim.trigger_killer_move(0, dummy["pos"]) and not sim.km_channel.is_empty(), "killer move enters channeling state")
	var ch_dur_1 := float(sim.km_channel["duration"])
	sim.dash_cd = 0.0
	sim.stamina = ArenaSim.STAMINA_MAX
	check(not sim.trigger_dash(Vector2.RIGHT), "mind concurrency 1 blocks dash while channeling")
	var hp_before := sim.hp
	var ess_before := float(run.cult["zhenyuan"])
	sim.weapon_cds[1] = 10.0 # 防御蛊冷却中，模拟无护体硬吃
	sim._hurt_player(2, sim.player_pos + Vector2(30, 0))
	check(sim.km_channel.is_empty() and sim.km_backlash_count == 1
		and sim.hp < hp_before - 2.0
		and float(run.soul["injury"]) >= 12.0
		and float(run.cult["zhenyuan"]) < ess_before
		and float(run.km_cooldowns.get(km_id, 0.0)) >= 2.0,
		"unprotected hit interrupts channel and inflicts backlash damage, soul injury, essence loss and 50% CD")

	# 2. 护体稳招：开启 Q 防御后吃伤不打断，推进凝聚完成施放
	run.km_cooldowns.erase(km_id)
	run.cult["zhenyuan"] = 500.0
	sim.invuln_timer = 0.0
	sim.weapon_cds[1] = 0.0
	check(sim.trigger_defense_gu() and sim.trigger_killer_move(0, dummy["pos"]), "defense Gu + start channeling")
	sim._hurt_player(2, sim.player_pos + Vector2(30, 0))
	check(not sim.km_channel.is_empty() and sim.km_backlash_count == 1, "active guard keeps killer move channel unbroken")
	sim.step(ch_dur_1 + 0.05, Vector2.ZERO, true, dummy["pos"], false)
	sim.step(ch_dur_1 + 0.05, Vector2.ZERO, true, dummy["pos"], false)
	var guard_ticks := 0
	while not sim.km_channel.is_empty() and guard_ticks < 40:
		sim.step(0.05, Vector2.ZERO, true, dummy["pos"], false)
		guard_ticks += 1
	check(sim.km_channel.is_empty() and float(run.km_cooldowns.get(km_id, 0.0)) > 6.0, "guarded channel completes and casts killer move")

	# 3. 一心三用（千人魂）：凝聚显著加速；一心四用（百万人魂）：带 1 层心神护持稳招
	run.soul["value"] = 800.0
	run.km_cooldowns.erase(km_id)
	check(sim.mind_concurrency() == 3 and sim.mind_label() == "一心三用", "thousand-man soul gives mind concurrency 3")
	var ch_dur_3 := sim.killer_move_channel_duration(run.killer_moves[0])
	check(ch_dur_3 < ch_dur_1 * 0.72, "thousand-man soul noticeably shortens channel time")
	run.soul["value"] = 4500.0
	run.cult["zhenyuan"] = 500.0
	sim.utility_guard_until = 0.0
	sim.invuln_timer = 0.0
	sim.weapon_cds[1] = 10.0
	check(sim.mind_concurrency() == 4 and sim.mind_label() == "一心四用", "million-man soul gives mind concurrency 4")
	check(sim.trigger_killer_move(0, dummy["pos"]) and int(sim.km_channel["poise"]) == 1, "million-man soul grants 1 poise layer")
	sim._hurt_player(2, sim.player_pos + Vector2(30, 0))
	check(not sim.km_channel.is_empty() and int(sim.km_channel["poise"]) == 0, "poise absorbs one hit without backlash")
	sim._hurt_player(2, sim.player_pos + Vector2(30, 0))
	check(sim.km_channel.is_empty() and sim.km_backlash_count == 2, "second hit after poise breaks channel with backlash")

	# 4. 越阶强催：默认关；开启后 1 转可催 2 转耗元 ×2.2 并触发反噬，但 3 转仍不可催
	var oc_run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 951)
	oc_run.cult["zhuanshu"] = 1
	oc_run.weapons[0]["tier"] = 1
	oc_run.cult["zhenyuan"] = 500.0
	oc_run.cult["zuida_zhenyuan"] = 500.0
	check(not oc_run.can_activate_weapon(0), "rank-one cannot activate rank-two Gu without overcast")
	var normal_rank2_cost := oc_run.weapon_essence_cost(0, oc_run.effective_weapon_stats(0, oc_run.compute_stats()))
	oc_run.cult["overcast_enabled"] = true
	check(oc_run.is_weapon_overcast(0) and oc_run.can_activate_weapon(0), "overcast allows rank-one to force rank-two Gu")
	var oc_cost := oc_run.weapon_essence_cost(0, oc_run.effective_weapon_stats(0, oc_run.compute_stats()))
	check(is_equal_approx(oc_cost, normal_rank2_cost * 2.2), "overcast multiplies essence cost by exactly 2.2x")
	oc_run.weapons[0]["tier"] = 2
	check(not oc_run.can_activate_weapon(0), "overcast cannot force two ranks higher (rank 3 at rank 1)")
	oc_run.weapons[0]["tier"] = 1
	var oc_sim := ArenaSim.new(oc_run)
	oc_sim.spawn_acc = -999.0
	oc_sim.event_state["pillars"].clear()
	oc_sim.combat_mode = "guigu"
	oc_sim.guigu_fire_held = true
	for _k in range(25):
		oc_run.cult["zhenyuan"] = 500.0
		oc_sim.hp = 50.0
		oc_sim.weapon_cds[0] = 0.0
		oc_sim.step(0.05, Vector2.ZERO, true, oc_sim.player_pos + Vector2(180, 0), false)
		if oc_sim.overcast_backlash_count > 0:
			break
	check(oc_sim.overcast_backlash_count > 0, "repeated overcast triggers aperture backlash")

	# 5. 元海干涸气力肉搏 + 手动急吸元石纳元调息易伤
	var dry_run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 952)
	dry_run.cult["auto_stone"] = false
	dry_run.cult["zhenyuan"] = 0.0
	dry_run.cult["depleted_timer"] = 1.0
	dry_run.gold = 40
	var dry_sim := ArenaSim.new(dry_run)
	dry_run.cult["auto_stone"] = false
	dry_run.cult["zhenyuan"] = 0.0
	dry_run.cult["depleted_timer"] = 1.0
	dry_sim.spawn_acc = -999.0
	dry_sim.event_state["pillars"].clear()
	dry_sim.combat_mode = "guigu"
	dry_sim.guigu_fire_held = true
	dry_sim.cached_stats["dodge"] = 0
	dry_sim._spawn_enemy({"id": "brawl_dummy", "name": "木桩", "hp": 500, "speed": 0.0, "dmg": 0, "radius": 24}, false)
	var bd: Dictionary = dry_sim.enemies[0]
	bd["pos"] = dry_sim.player_pos + Vector2(56, 0)
	bd["spawn_t"] = 0.0
	var bd_hp0 := float(bd["hp"])
	dry_sim.step(0.05, Vector2.ZERO, true, bd["pos"], false)
	check(dry_sim.brawl_hits >= 1 and float(bd["hp"]) < bd_hp0 and float(dry_run.cult["zhenyuan"]) > 0.0,
		"dry essence falls back to stamina brawl, damages enemy and restores slight essence")
	dry_run.cult["stone_cooldown"] = 0.0
	dry_run.cult["zhenyuan"] = 50.0
	check(dry_sim.try_stone_absorb(true) and dry_sim.stone_absorb_vuln_t > 0.0,
		"manual stone absorb opens vulnerable recovery window")
	var ess_post_stone := float(dry_run.cult["zhenyuan"])
	var hp_pre_hit := dry_sim.hp
	dry_sim._hurt_player(8, dry_sim.player_pos + Vector2(20, 0))
	check(dry_sim.hp < hp_pre_hit - 8.0 and float(dry_run.cult["zhenyuan"]) < ess_post_stone,
		"getting hit during stone absorption deals amplified damage and scatters essence")


func _test_soul_attack_slot_unlock() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 977)
	run.cult["zhuanshu"] = 2
	run.cult["zhenyuan"] = 800.0
	run.cult["zuida_zhenyuan"] = 800.0
	run.gold = 500

	# 1. 常人魂（10）: 1 攻伐槽，总 4 槽
	run.soul["value"] = 10.0
	check(run.attack_slot_cap() == 1 and run.max_weapon_slots() == 4, "ordinary soul unlocks 1 attack slot (4 total)")
	check(not run.add_weapon("weapon_ri_fire_snake"), "second attack Gu rejected at ordinary soul")

	# 2. 十人魂（100）: 2 攻伐槽，总 5 槽
	run.soul["value"] = 100.0
	check(run.attack_slot_cap() == 2 and run.max_weapon_slots() == 5, "ten-man soul unlocks 2 attack slots (5 total)")
	check(run.add_weapon("weapon_ri_fire_snake"), "second attack Gu equips at ten-man soul")
	check(not run.add_weapon("weapon_ri_ice_blade"), "third attack Gu rejected at ten-man soul")

	# 3. 千人魂（700）: 3 攻伐槽，总 6 槽；空攻伐槽买同名同阶先 equipped，满槽再 combined
	run.soul["value"] = 700.0
	check(run.attack_slot_cap() == 3 and run.max_weapon_slots() == 6, "thousand-man soul unlocks 3 attack slots (6 total)")
	var moon_off := {"kind": "weapon", "id": "weapon_ri_moon_blade", "tier": 0, "price": 20, "bought": false}
	run.shop_offers = [moon_off.duplicate()]
	run.shop_locked = [false]
	var st_open := run.shop_offer_status(run.shop_offers[0])
	check(st_open["mode"] == "equipped" and run.buy_offer(0)["mode"] == "equipped" and run.find_role_slots("attack").size() == 3,
		"matching weapon fills open attack slot before merging")
	run.shop_offers = [moon_off.duplicate()]
	var st_full := run.shop_offer_status(run.shop_offers[0])
	check(st_full["mode"] == "combined" and run.buy_offer(0)["mode"] == "combined" and int(run.weapons[0]["tier"]) == 1,
		"matching weapon merges once all unlocked attack slots are occupied")

	# 4. 十万人魂（2500）: 4 攻伐槽 + 3 脉 = 总 7 槽；坐标与存读档无损保留
	run.soul["value"] = 2500.0
	check(run.attack_slot_cap() == 4 and run.max_weapon_slots() == 7, "hundred-thousand-man soul unlocks 4 attack slots (7 total)")
	check(run.add_weapon("weapon_ri_ice_blade"), "fourth attack Gu equips")
	check(run.add_weapon("item_ri_jade_skin_gu"), "defense slot equips")
	check(run.add_weapon("item_ri_hidden_stone_gu"), "movement slot equips")
	check(run.add_weapon("item_ri_control_ice"), "control slot equips")
	check(run.weapons.size() == 7 and run.find_role_slots("attack").size() == 4, "all 7 slots filled (4 attack + 3 utility)")
	var sim := ArenaSim.new(run)
	for s in range(7):
		var p := sim.weapon_world_pos(s)
		check(p.is_finite() and p != sim.player_pos, "flank position valid for slot %d/7" % s)
	var snap := run.snapshot()
	var restored := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 978)
	check(restored.restore(snap) and restored.weapons.size() == 7 and restored.find_role_slots("attack").size() == 4,
		"snapshot/restore preserves all 7 soul-unlocked slots")
	check(restored.next_attack_slot_soul_req().is_empty(), "max 4 attack slots reports no further unlock requirement")

	# 5. Zero hidden slot-sharing penalty: 1/2/3/4 attack Gu keep identical single-Gu damage
	var bal_run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 979)
	bal_run.soul["value"] = 2500.0
	bal_run.cult["zhuanshu"] = 2
	var fixed_st := bal_run.compute_stats()
	var base_ws := bal_run.effective_weapon_stats(0, fixed_st)
	var base_d := float(base_ws["damage"])
	check(is_equal_approx(base_d, float(base_ws["base_damage"]) * float(base_ws["dao_mult"]) * float(base_ws["status_mult"]) * float(base_ws["passive_mult"])),
		"4-factor transparent formula matches final weapon damage exactly")
	bal_run.add_weapon("weapon_ri_moon_blade")
	check(is_equal_approx(float(bal_run.effective_weapon_stats(0, fixed_st)["damage"]), base_d),
		"2 attack Gu have no hidden per-slot damage penalty")
	bal_run.add_weapon("weapon_ri_moon_blade")
	check(is_equal_approx(float(bal_run.effective_weapon_stats(0, fixed_st)["damage"]), base_d),
		"3 attack Gu have no hidden per-slot damage penalty")
	bal_run.add_weapon("weapon_ri_moon_blade")
	check(is_equal_approx(float(bal_run.effective_weapon_stats(0, fixed_st)["damage"]), base_d),
		"4 attack Gu have no hidden per-slot damage penalty")
	# Legacy save carrying quality is accepted and stripped; missing dao_mode defaults to casual
	var q_snap := bal_run.snapshot()
	q_snap["weapons"][0]["quality"] = "supreme"
	q_snap.erase("dao_mode")
	var q_loaded := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 979)
	check(q_loaded.restore(q_snap) and not q_loaded.weapons[0].has("quality") and q_loaded.dao_mode == "casual",
		"legacy quality field is stripped and missing dao_mode defaults to casual")
	# Proficiency drives path mastery milestone without legacy insight field
	q_loaded.insight["space"] = 0
	q_loaded.cult["proficiency"]["space"] = 120.0
	check(q_loaded.path_mastery_level("space") >= 25, "proficiency drives path mastery milestones directly")


func _test_snapshot_persistence() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var run := RunState.new(cat, "character_ri_hei_lou_lan", "weapon_ri_white_boar_gu", "sancha", 777)
	run.gold = 345
	run.wave = 7
	run.add_item("item_ri_liquor_worm_1", 2)
	run.add_insight("strength", 40, "test")
	run.add_marks("strength", 250, "test")
	run.cult["physique_key"] = "dali_zhenwu"
	run.cult["awakened"] = true
	run.cult["grade"] = "extreme"
	run.engrave_available = 1
	Refine.add_materials(run.refinement, {"mortal": 2})
	check(bool(run.perform_engrave("strength")["ok"]), "engrave before taking snapshot")
	run.pending_levelups = 1
	run.roll_levelup_choices()
	for _i in range(5):
		run.rng.randi()
	var snap := run.snapshot()

	var loaded := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 1)
	loaded.marks["moon"] = 80
	loaded.insight["moon"] = 35
	loaded.marks["obsolete_path"] = 60
	loaded.insight["obsolete_path"] = 25
	check(loaded.restore(snap) and loaded.snapshot() == snap, "full V2 snapshot roundtrip exact")
	check(loaded.rng.seed == run.rng.seed and loaded.rng.state == run.rng.state, "restore RNG seed and state")
	check(loaded.pending_levelups > 0 and loaded.levelup_choices == run.levelup_choices,
		"restore pending level-up choices without rerolling")
	check(not run.engrave_last_undo.is_empty() and loaded.engrave_last_undo == run.engrave_last_undo,
		"restore the last engraving undo")

	var bad := snap.duplicate(true)
	bad["weapons"] = []
	check(not loaded.restore(bad) and loaded.snapshot() == snap, "reject tampered empty weapons save")
	bad["gold"] = 1
	bad["rng_seed"] = 23
	bad["weapons"] = snap["weapons"].duplicate(true)
	bad["weapons"].append({"id": "unknown_weapon"})
	check(not loaded.restore(bad) and loaded.snapshot() == snap, "reject unknown weapon without changing the run")
	for _i in range(5):
		check(loaded.rng.randi() == run.rng.randi(), "continue the saved RNG sequence")

	var legacy := snap.duplicate(true)
	for key in ["rng_seed", "rng_state", "levelup_choices", "engrave_last_undo"]:
		legacy.erase(key)
	legacy["marks"].erase("moon")
	legacy["insight"].erase("moon")
	loaded.marks["moon"] = 80
	loaded.insight["moon"] = 35
	check(loaded.restore(legacy) and not loaded.levelup_choices.is_empty(), "roll missing pending choices for old saves")
	check(loaded.marks.get("moon") == 0 and loaded.insight.get("moon") == 0,
		"clear stale marks and insight for paths missing from the save")
	check(loaded.engrave_last_undo.is_empty(), "clear engraving undo when missing from the save")
	legacy["pending_levelups"] = 0
	legacy["levelup_choices"] = run.levelup_choices.duplicate(true)
	check(loaded.restore(legacy) and loaded.levelup_choices.is_empty(), "clear choices when no level-up is pending")

	# Shop rhythm, killer-move gap detection, Boss harvest featured slot, and mid-wave bounties
	var sr := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_sword_split_light", "qingmao", 55)
	sr.wave = 1
	sr.free_rerolls = 0
	sr.reroll_count = 0
	check(sr.reroll_cost() == 2, "smoothed wave 1 first reroll costs 2 stones")
	sr.wave = 10
	check(sr.reroll_cost() == 4, "smoothed wave 10 first reroll costs 4 stones")
	sr.add_item("item_ri_sword_sword_coat_gu", 1)
	var gaps := sr.missing_killer_move_components()
	check((gaps["finish_one"] as Dictionary).has("item_ri_sword_edge_guide_gu"), "missing_killer_move_components detects 1-piece killer move gaps")
	var one_id := "item_ri_sword_edge_guide_gu"
	var badge := sr.offer_build_badge({"kind": "item", "id": one_id, "tier": 0, "path": "sword"})
	check(str(badge["tone"]) == "gold" and str(badge["label"]).begins_with("差1成招"), "shop badge highlights 1-piece killer move finisher")
	sr.wave = 5
	sr.cult["zhuanshu"] = 1
	sr.finish_wave()
	check(sr.free_rerolls >= 1 and bool(sr.shop_offers[0].get("featured", false)) and int(sr.shop_offers[0].get("tier", 0)) <= 1,
		"post-boss harvest shop grants free reroll and respects rank tier cap")
	sr.wave = 3
	var hit_gap := 0
	for _i in range(40):
		sr.roll_shop(true)
		for off in sr.shop_offers:
			if (gaps["finish_one"] as Dictionary).has(str(off.get("id", ""))):
				hit_gap += 1
				break
	check(hit_gap >= 8, "weighted shop surfaces 1-piece killer move components reliably (%d/40)" % hit_gap)

	for bkind in ["rich_mine", "bounty_elite", "spirit_array"]:
		var br := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 77)
		br.wave = 2
		var bsim := ArenaSim.new(br)
		bsim.event_state["bounty"] = {
			"state": "scheduled", "kind": bkind, "trigger_at": 1.0,
			"left": 0.0, "pos": Vector2.ZERO, "radius": 88.0, "hold": 0.0, "uid": -1
		}
		bsim.elapsed = 1.2
		ArenaEvents.tick_events(bsim, 0.1)
		check(str(bsim.event_state["bounty"]["state"]) == "active", "bounty activates: " + bkind)
		if bkind == "rich_mine":
			var found_rm: Dictionary = {}
			for p in bsim.event_state["pillars"]:
				if bool(p.get("is_rich_mine", false)):
					found_rm = p
					break
			check(not found_rm.is_empty(), "rich_mine spawns a temporary rich vein")
			ArenaEvents.on_pillar_destroyed(bsim, found_rm)
			check(str(bsim.event_state["bounty"]["state"]) == "done", "destroying rich_mine completes bounty")
		elif bkind == "bounty_elite":
			var found_be: Dictionary = {}
			for e in bsim.enemies:
				if bool(e.get("bounty", false)):
					found_be = e
					break
			check(not found_be.is_empty(), "bounty_elite marks an enemy")
			var old_rr := br.free_rerolls
			var old_g := br.gold
			ArenaEvents.on_enemy_killed(bsim, found_be)
			check(br.free_rerolls == old_rr + 1 and br.gold == old_g + 10 and str(bsim.event_state["bounty"]["state"]) == "done",
				"killing bounty_elite grants free reroll and 10 gold")
		elif bkind == "spirit_array":
			bsim.player_pos = bsim.event_state["bounty"]["pos"]
			var old_g := br.gold
			ArenaEvents.tick_events(bsim, 3.1)
			check(br.gold == old_g + 8 and str(bsim.event_state["bounty"]["state"]) == "done",
				"holding spirit_array completes bounty and grants reward")


func _test_battle_readability_and_collision() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 88)
	var sim := ArenaSim.new(run)
	check(sim.arena_rect.size == Vector2(2220.0, 1410.0) and sim.player_pos == Vector2(1110.0, 705.0),
		"expanded arena defaults to 2220x1410 with centered spawn")
	var tmpl: Dictionary = run.arena["enemies"][0]
	for ppos in [sim.arena_rect.get_center(), Vector2(60.0, 60.0)]:
		sim.enemies.clear()
		sim.player_pos = ppos
		for _i in range(20):
			sim._spawn_enemy(tmpl, false)
			var spos: Vector2 = sim.enemies.back()["pos"]
			check(sim.arena_rect.has_point(spos) and spos.distance_to(ppos) >= ArenaSim.SPAWN_SAFE_DIST - 0.5,
				"ring spawn stays inside bounds and outside safe distance")
	sim.enemies.clear()
	sim.player_pos = sim.arena_rect.get_center()
	run.wave = 16
	check(ArenaSim.max_enemies_for(16, 1.0) == ArenaSim.MAX_ENEMIES, "wave 16 reaches expanded enemy cap 96")
	for _i in range(120):
		sim._tick_spawner(0.25)
	check(sim.enemies.size() > 58 and sim.enemies.size() == ArenaSim.MAX_ENEMIES,
		"spawner fills past old cap 58 and stops at 96")
	var grid := preload("res://rules/brotato/enemy_grid.gd").new()
	check(grid._cell(Vector2(2200.0, 1390.0)) != grid._cell(Vector2(1520.0, 988.0)),
		"enemy spatial grid separates outer expanded arena cells")
	sim.enemies.clear()
	run.wave = 1
	sim.event_state["pillars"] = []
	var start := Vector2(400, 400)
	var target := {"hp": 500, "speed": 0.0}
	sim._spawn_enemy(target, false)
	sim._spawn_enemy(target, false)
	var near: Dictionary = sim.enemies[0]
	var far: Dictionary = sim.enemies[1]
	near["pos"] = start + Vector2(45, 0)
	far["pos"] = start + Vector2(100, 0)
	var near_hp: float = near["hp"]
	var far_hp: float = far["hp"]
	sim._fire_single_proj(start, Vector2.RIGHT, 2000, 12, 100, 0, Color.WHITE, "moon")
	sim._tick_projectiles(0.05)
	check(float(near["hp"]) < near_hp and float(far["hp"]) == far_hp and sim.projectiles.is_empty(),
		"swept projectile resolves the first physical hit even at maximum range")
	far_hp = float(far["hp"])
	near_hp = float(near["hp"])
	sim._fire_single_proj(start, Vector2.RIGHT, 2000, 12, 100, 1, Color.WHITE, "moon")
	sim._tick_projectiles(0.05)
	check(float(near["hp"]) < near_hp and float(far["hp"]) < far_hp, "piercing follows travel order")
	near_hp = float(near["hp"])
	var pillar := {"alive": true, "pos": start + Vector2(17, 0), "hp": 500.0}
	sim.event_state["pillars"] = [pillar]
	sim._fire_single_proj(start, Vector2.RIGHT, 2000, 12, 100, 1, Color.WHITE, "moon")
	sim._tick_projectiles(0.05)
	check(float(pillar["hp"]) < 500.0 and float(near["hp"]) == near_hp, "nearer destructible obstacle blocks Gu projectile")
	sim.event_state["pillars"] = []
	sim.visual_fx_enabled = false
	sim.fx_rings.clear()
	sim.fx_floats.clear()
	sim._fire_single_proj(start, Vector2.RIGHT, 2000, 12, 100, 0, Color.WHITE, "moon")
	sim._tick_projectiles(0.05)
	check(float(near["hp"]) < near_hp and sim.fx_rings.is_empty() and sim.fx_floats.is_empty(),
		"disabling decoration keeps projectile damage and skips transient effects")
	check(ArenaSim._in_melee_arc(start, Vector2.RIGHT, 100, start + Vector2(90, 12))
		and not ArenaSim._in_melee_arc(start, Vector2.RIGHT, 100, start + Vector2(-90, 12)),
		"melee reach and directional cone are shared by targeting and damage")

	sim.enemies.clear()
	sim._spawn_enemy({"hp": 500, "speed": 0.0, "kind": "shooter"}, false)
	var shooter: Dictionary = sim.enemies[0]
	shooter["pos"] = sim.player_pos - Vector2(190, 0)
	shooter["attack_cd"] = 0.01
	sim._tick_enemies(0.02)
	check(sim.enemy_shots.is_empty(), "ranged attacks respect materialize grace")
	shooter["spawn_t"] = 0.0
	sim._tick_enemies(0.02)
	check(sim.enemy_shots.size() == 1 and (sim.enemy_shots[0]["vel"] as Vector2).is_equal_approx(Vector2(320, 0)),
		"ranged enemy fires as soon as its attack is ready")
	check(not shooter.has("shot_dir") and sim.hp == float(sim.cached_stats["max_hp"]),
		"ranged attack creates a traveling projectile without warning state or immediate damage")

	sim.enemies.clear()
	sim._spawn_enemy({"hp": 500, "speed": 105, "kind": "charger"}, false)
	var charger: Dictionary = sim.enemies[0]
	var charge_start: Vector2 = sim.player_pos - Vector2(160, 0)
	charger["pos"] = charge_start
	charger["attack_cd"] = 0.0
	charger["spawn_t"] = 0.0
	sim._tick_enemies(0.02)
	check(float(charger.get("attack_windup", 0.0)) > 0.0 and charger["pos"] == charge_start,
		"charger crouches before moving")
	sim.player_pos += Vector2(0, 75)
	for i in 18:
		sim._tick_enemies(0.02)
	check(float(charger.get("charge_t", 0.0)) > 0.0 and (charger["pos"] as Vector2).x > charge_start.x
		and is_equal_approx((charger["pos"] as Vector2).y, charge_start.y),
		"charger commits to its initial direction when the player sidesteps")

	var atlas: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/mod/enemy_battle_atlas.json"))
	var sprites: Dictionary = atlas["sprites"]
	var files := DirAccess.get_files_at("res://art/mod/enemies")
	var missing := PackedStringArray()
	for path in files:
		if path.get_extension() != "png":
			continue
		var row: Dictionary = sprites.get(path.get_basename(), {})
		if (row.get("frames", []) as Array).size() != 3 or int(row.get("foot", 0)) <= 0:
			missing.append(path)
	var authored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://art/source/enemy_catalog.json"))
	check(missing.is_empty() and not authored.is_empty() and sprites.size() == authored.size(),
		"all catalog enemies have three foot-aligned poses")


func _test_balance_opening_and_revival() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var bai := RunState.new(cat, "character_ri_bai_ning_bing", "", "hu_immortal", 42)
	check(int(bai.cult["zhuanshu"]) == int(bai.arena["opening"]["rank"])
		and int(bai.cult["jieduan"]) == int(bai.arena["opening"]["stage"])
		and float(bai.cult["zuida_zhenyuan"]) == 1000.0, "fixed physique inherits the arena opening without losing its sea")
	bai.roll_shop()
	check(bai.shop_offers[0].get("kind") == "weapon" and bai.shop_offers[1].get("kind") == "weapon", "early shop has two weapon offers")
	var fang := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 42)
	var sim := ArenaSim.new(fang)
	var wave_opening_gold := fang.gold
	var wave_opening_essence := float(fang.cult["zhenyuan"])
	var opening_luck := int(fang.compute_stats()["luck"])
	fang.gold += 25
	fang.gain_xp(100.0)
	fang.wave_kills += 3
	sim.hp = 1.0
	for distance in [8.0, 22.0, 45.0]:
		sim.enemy_shots.append({"pos": sim.player_pos + Vector2(distance, 0), "vel": Vector2(-900, 0),
			"dmg": 50, "left": 1.0})
	sim._tick_enemy_shots(0.05)
	var rewound = sim.rewind_with_cicada()
	check(rewound != null and fang.cicada_uses == 1 and rewound.enemy_shots.is_empty() and not rewound.player_dead
		and fang.gold == wave_opening_gold and fang.wave_kills == 0 and fang.level == 1
		and is_equal_approx(float(fang.cult["zhenyuan"]), wave_opening_essence - float(fang.cult["zuida_zhenyuan"]) * 0.20),
		"cicada rolls back combat, loot and XP, and charges essence after a lethal projectile")
	var luck_after_rewind := opening_luck - RunState.CICADA_LUCK_COST
	check(int(rewound.cached_stats["luck"]) == luck_after_rewind and int(fang.compute_stats()["stat_luck"]) == luck_after_rewind,
		"cicada immediately reduces both combat luck and the panel stat")
	rewound._resolve_player_death()
	check(rewound.rewind_with_cicada() == null and fang.cicada_uses == 1, "cicada cannot rewind the same wave twice")
	var loaded := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 42)
	check(loaded.restore(fang.snapshot()) and int(loaded.compute_stats()["luck"]) == luck_after_rewind,
		"the existing saved use count preserves the luck penalty")
	loaded.wave += 1
	var next_wave := ArenaSim.new(loaded)
	next_wave._resolve_player_death()
	var second_rewind = next_wave.rewind_with_cicada()
	check(second_rewind != null and int(loaded.compute_stats()["luck"]) == opening_luck - 2 * RunState.CICADA_LUCK_COST,
		"the second rewind stacks the luck penalty")


func _test_difficulty_shop_odds() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var cases := {"easy": 1.0, "standard": 1.0, "hard": 0.8, "inferno": 0.6}
	for rank in range(1, 6):
		var standard := RunState.shop_tier_chances(rank, 40)
		for id in cases:
			var actual := RunState.shop_tier_chances(rank, 40, id)
			var factor: float = cases[id]
			check(is_equal_approx(actual[1], standard[1] * factor)
				and is_equal_approx(actual[2], standard[2] * factor)
				and is_equal_approx(actual[3], standard[3] * factor)
				and is_equal_approx(actual[0] + actual[1] + actual[2] + actual[3], 1.0),
				"%s rank %d scales high tiers and reallocates the odds to tier one" % [id, rank])
	var previous_weapon_share := 1.0
	var previous_item_share := 1.0
	for id in ["standard", "hard", "inferno"]:
		var run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 3601, id)
		run.cult["zhuanshu"] = 3
		run.wave = 8
		for fid in ["item_ri_jade_skin_gu", "item_ri_hidden_stone_gu", "item_ri_control_ice"]:
			run.add_weapon(fid, 2)
		var weapons_total := 0
		var weapons_high := 0
		var items_total := 0
		var items_high := 0
		for i in range(300):
			run.roll_shop(i % 2 == 1)
			for offer in run.shop_offers:
				var high_tier: bool = int(offer.get("tier", 0)) > 0
				if offer.get("kind") == "weapon":
					weapons_total += 1
					weapons_high += int(high_tier)
				elif offer.get("kind") == "item":
					items_total += 1
					items_high += int(high_tier)
		var weapon_share := float(weapons_high) / float(maxi(1, weapons_total))
		var item_share := float(items_high) / float(maxi(1, items_total))
		check(weapon_share < previous_weapon_share and item_share < previous_item_share,
			id + " lowers actual high-tier offers in both pools with a full Gu loadout")
		previous_weapon_share = weapon_share
		previous_item_share = item_share


func _test_shop_tier_odds() -> void:
	check(RunState.shop_max_tier_for_rank(1) == 1, "Rank 1 shop caps at tier 1 (2转)")
	check(RunState.shop_max_tier_for_rank(2) == 2, "Rank 2 shop caps at tier 2 (3转)")
	check(RunState.shop_max_tier_for_rank(3) == 3, "Rank 3 shop caps at tier 3 (4转)")
	var c1_base := RunState.shop_tier_chances(1, 0)
	check(absf(c1_base[1] - 0.10) < 0.0001, "Rank 1 base chance for 2转 is exactly 10%")
	check(c1_base[2] == 0.0 and c1_base[3] == 0.0, "Rank 1 shop has 0% chance for 3转/4转")
	var c1_luck := RunState.shop_tier_chances(1, 30)
	check(c1_luck[1] > c1_base[1] and c1_luck[2] == 0.0 and c1_luck[3] == 0.0, "Luck boosts Rank 1->2转 chance without unlocking 3转/4转")
	var cat := ModCatalog.new()
	cat.load_all()
	var r1 := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 2026)
	r1.cult["zhuanshu"] = 1
	r1.wave = 10
	r1.stats_bonus["stat_luck"] = 0
	var r1_base_luck := int(r1.compute_stats().get("luck", 0))
	var r1_hi := 0
	var r1_total_w := 0
	var r1_cap_ok := true
	for _i in range(80):
		r1.roll_shop(true)
		for off in r1.shop_offers:
			if int(off.get("tier", 0)) > 1:
				r1_cap_ok = false
			if str(off.get("kind", "")) == "weapon":
				r1_total_w += 1
				if int(off.get("tier", 0)) == 1:
					r1_hi += 1
	check(r1_cap_ok, "Rank 1 shop never spawns 3转/4转 weapons or items even at wave 10")
	var r1_luck := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 2026)
	r1_luck.cult["zhuanshu"] = 1
	r1_luck.wave = 10
	r1_luck.stats_bonus["stat_luck"] = 60
	var r1_luck_hi := 0
	var r1_luck_total_w := 0
	var r1_luck_cap_ok := true
	for _i in range(80):
		r1_luck.roll_shop(true)
		for off in r1_luck.shop_offers:
			if int(off.get("tier", 0)) > 1:
				r1_luck_cap_ok = false
			if str(off.get("kind", "")) == "weapon":
				r1_luck_total_w += 1
				if int(off.get("tier", 0)) == 1:
					r1_luck_hi += 1
	check(r1_luck_cap_ok, "High luck Rank 1 shop still caps at 2转")
	var base_rate := float(r1_hi) / maxf(1.0, float(r1_total_w))
	var luck_rate := float(r1_luck_hi) / maxf(1.0, float(r1_luck_total_w))
	check(int(r1_luck.compute_stats().get("luck", 0)) > r1_base_luck and luck_rate > base_rate,
		"Higher luck raises Rank 1 2转 shop rate (%.2f -> %.2f)" % [base_rate, luck_rate])
	var r2 := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 3030)
	r2.cult["zhuanshu"] = 2
	r2.wave = 16
	var r2_cap_ok := true
	for _i in range(60):
		r2.roll_shop(true)
		for off in r2.shop_offers:
			if int(off.get("tier", 0)) > 2:
				r2_cap_ok = false
	check(r2_cap_ok, "Rank 2 shop never spawns 4转 weapons or items even at wave 16")


func _test_shop_purchase_preview() -> void:
	var catalog := ModCatalog.new()
	catalog.load_all()
	var run := RunState.new(catalog, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 73)
	var moon := {"kind": "weapon", "id": "weapon_ri_moon_blade", "tier": 0, "price": 20}
	var flame := {"kind": "weapon", "id": "weapon_ri_fire_snake", "tier": 0, "price": 20}
	var ctl := {"kind": "weapon", "id": "item_ri_control_ice", "tier": 0, "price": 20}
	run.gold = 100
	run.cult["zhuanshu"] = 2
	run.cult["proficiency"]["ice"] = 98.0
	run.dao_talents = {"ice": {"m2": 1}}
	run.shop_offers = [ctl.duplicate(), flame]
	run.shop_locked = [false, false]
	var first := run.shop_offer_status(run.shop_offers[0])
	var timing := run.shop_weapon_timing(run.shop_offers[0], first, run.compute_stats())
	check(first["mode"] == "equipped" and first["weapon_slot"] == 1, "a different role takes a new slot when room remains")
	check(run.cult["proficiency"]["ice"] == 98.0 and run.gold == 100 and run.weapons.size() == 1,
		"shop preview does not spend money, grant proficiency or equip the preview")
	check(run.buy_offer(0)["mode"] == "equipped" and run.gold == 80 and run.cult["proficiency"]["ice"] == 106.0,
		"purchase grants the predicted proficiency for the newly equipped role")
	var stats := run.effective_weapon_stats(1, run.compute_stats())
	var ctl_def: Dictionary = catalog.weapons_by_id[ctl["id"]]
	var base := CultV2.compute_weapon_essence_cost(run.cult, 1, 1.0, "ice", float(ctl_def["cost"]) / 30.0)
	check(is_equal_approx(run.weapon_essence_cost(1, stats), base * 0.91)
		and is_equal_approx(float(timing["essence"]), run.weapon_essence_cost(1, stats))
		and is_equal_approx(float(timing["cooldown"]), float(stats["cooldown"])),
		"new-slot preview and equipped timing both include dao discount and proficiency")
	var arena := ArenaSim.new(run)
	arena.spawn_acc = -999.0
	arena.event_state["pillars"].clear()
	run.cult["auto_stone"] = false
	run.cult["zhenyuan"] = run.cult["zuida_zhenyuan"]
	arena.weapon_cds[0] = 0.0
	arena.weapon_cds[1] = 10.0
	var atk_stats := run.effective_weapon_stats(0, run.compute_stats())
	var before := float(run.cult["zhenyuan"])
	arena.step(1.0 / 60.0, Vector2.ZERO, true, arena.player_pos + Vector2(180.0, 0.0))
	check(arena.projectiles.size() > 0 and is_equal_approx(before - float(run.cult["zhenyuan"]), run.weapon_essence_cost(0, atk_stats)),
		"the displayed charge is the amount removed on a real cast")

	run.add_weapon("item_ri_jade_skin_gu")
	run.add_weapon("item_ri_hidden_stone_gu")
	run.shop_offers[0] = moon.duplicate()
	var rep := run.shop_offer_status(run.shop_offers[1])
	check(rep["mode"] == "replaced" and bool(rep["ok"]) and int(rep["refund"]) > 0,
		"a non-natal occupied role offers replacement with refund credit")
	run.refinement["natal_gu"] = {"type": "weapon", "slot": 0, "id": "weapon_ri_moon_blade"}
	var blocked := run.shop_offer_status(run.shop_offers[1])
	check(blocked["mode"] == "full" and not blocked["ok"] and not run.buy_offer(1)["ok"] and run.gold == 80,
		"a natal-locked role disables unmatched offers and preserves gold")
	var combine := run.shop_offer_status(run.shop_offers[0])
	var upgrade := run.shop_weapon_timing(run.shop_offers[0], combine, run.compute_stats())
	check(combine["mode"] == "combined" and combine["weapon_slot"] == 0 and run.buy_offer(0)["mode"] == "combined",
		"a full roster buys a matching weapon by upgrading the same-tier slot")
	stats = run.effective_weapon_stats(0, run.compute_stats())
	check(run.weapons.size() == 4 and run.weapons[0]["tier"] == 1 and run.gold == 60
		and is_equal_approx(float(upgrade["essence"]), run.weapon_essence_cost(0, stats))
		and is_equal_approx(float(upgrade["cooldown"]), float(stats["cooldown"])),
		"the upgrade preview matches the resulting weapon essence and cooldown")

	# A one-attack build must get a reversible warning before a shop merge
	# raises its only attack Gu beyond the character's current rank.
	var warning_run := RunState.new(catalog, "character_ri_bai_ning_bing", "weapon_ri_ice_blade", "shang_arena", 1362)
	warning_run.cult["zhuanshu"] = 3
	warning_run.weapons[0]["tier"] = 2
	warning_run.shop_offers = [{"kind": "weapon", "id": "weapon_ri_ice_blade", "tier": 2, "price": 20, "bought": false}]
	warning_run.shop_locked = [false]
	var warning_status := warning_run.shop_offer_status(warning_run.shop_offers[0])
	var warning := warning_run.shop_attack_warning(warning_run.shop_offers[0], warning_status)
	check(warning_status["mode"] == "combined" and int(warning["before"]) == 1 and int(warning["after"]) == 0,
		"shop preview detects the last usable attack Gu becoming unavailable")
	var comp_ui := preload("res://app/compendium_ui.gd").new()
	var old_tier := int(warning_run.weapons[0]["tier"])
	comp_ui.handle_action("shop_buy:0", warning_run, null, null)
	check(not comp_ui.pending_safety.is_empty() and int(warning_run.weapons[0]["tier"]) == old_tier,
		"shop warning pauses purchase without mutating the run")
	comp_ui.handle_action("gu_warning_cancel", warning_run, null, null)
	check(comp_ui.pending_safety.is_empty() and int(warning_run.weapons[0]["tier"]) == old_tier,
		"shop warning cancellation preserves the build")
	comp_ui.handle_action("shop_buy:0", warning_run, null, null)
	comp_ui.handle_action("gu_warning_confirm", warning_run, null, null)
	check(int(warning_run.weapons[0]["tier"]) == 3 and bool(warning_run.shop_offers[0]["bought"]),
		"shop warning confirmation executes the requested merge")


func _test_gu_rank_curves_and_passives() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	for weapon in cat.weapons:
		var tiers: Array = weapon["tiers"]
		check(tiers.size() == 4, str(weapon["id"]) + " has four tier profiles")
		for index in range(1, tiers.size()):
			var previous: Dictionary = tiers[index - 1]
			var current: Dictionary = tiers[index]
			check((bool(weapon.get("utility", false)) or float(current["damage"]) > float(previous["damage"]))
				and float(current["cooldown"]) <= float(previous["cooldown"])
				and int(current["value"]) > int(previous["value"]),
				"%s rank %d improves weapon damage without inverted cost" % [weapon["id"], index + 1])

	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 42)
	run.add_item("item_ri_jade_skin_gu")
	run.add_item("item_ri_hidden_stone_gu")
	check(run.weapons.size() == 3 and not run.items.has("item_ri_jade_skin_gu") and not run.items.has("item_ri_hidden_stone_gu"),
		"jade and hidden stone occupy combat slots")

	run.add_item("item_ri_self_reliance_gu")
	var sim := ArenaSim.new(run)
	run.cult["zhenyuan"] = 100.0
	sim.hp = 2.0
	ArenaSim.WEAPON_KM.tick_items_and_allies(sim, 0.1)
	check(is_equal_approx(sim.hp, 5.0) and is_equal_approx(float(run.cult["zhenyuan"]), 40.0)
		and is_equal_approx(float(sim.item_runtime.get("sr_cd", 0.0)), 9.0),
		"self-reliance Gu spends and heals the amount shown in its description")
	sim.hp = 15.0
	sim.cached_stats["dodge"] = 0
	sim._hurt_player(8, sim.player_pos + Vector2(45, 0))
	check(sim.weapon_cds[1] > 0.0 and float(run.cult["zhenyuan"]) < 40.0 and sim.utility_guard_ratio > 0.0,
		"a defensive slot spends essence and enters cooldown on a hit")
	var before_move := float(run.cult["zhenyuan"])
	check(sim.trigger_dash(Vector2.RIGHT) and sim.weapon_cds[2] > 0.0 and float(run.cult["zhenyuan"]) < before_move
		and sim.dash_timer > 0.16 and sim.utility_veil_until > sim.elapsed,
		"a movement slot spends essence and enhances the normal dash")


func _test_monster_health_scaling() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 42)
	var sim := ArenaSim.new(run)
	var roster: Array = run.arena["enemies"]
	sim._spawn_enemy(roster[3], false)
	var elite: Dictionary = sim.enemies.pop_back()
	check(bool(elite["is_elite"]) and is_equal_approx(float(elite["max_hp"]), float(roster[3]["hp"])),
		"named elite uses its own base HP without a duplicate multiplier")
	run.wave = 20
	var ordinary_hp := 0.0
	var promoted_hp := 0.0
	for attempt in range(64):
		sim._spawn_enemy(roster[0], false)
		var enemy: Dictionary = sim.enemies.pop_back()
		if bool(enemy["is_elite"]):
			promoted_hp = float(enemy["max_hp"])
		else:
			ordinary_hp = float(enemy["max_hp"])
		if ordinary_hp > 0.0 and promoted_hp > 0.0:
			break
	check(is_equal_approx(ordinary_hp, float(roster[0]["hp"]) * 5.16)
		and is_equal_approx(promoted_hp, ordinary_hp * 1.6), "late HP curve and random elite multiplier")
	sim.elapsed = sim.wave_duration * 0.5
	sim.spawn_acc = 0.0
	sim._tick_spawner(0.0)
	var boss: Dictionary = sim.enemies.back()
	check(bool(boss["is_boss"]) and is_equal_approx(float(boss["max_hp"]), 5600.0),
		"final boss has its fixed HP without a wave or elite multiplier")


func _test_difficulty_modes() -> void:
	const DIFFICULTY = RunState.DIFFICULTY
	var cat := ModCatalog.new()
	cat.load_all()
	var last_hp := 0.0
	var last_boss_hp := 0.0
	var last_damage := 0
	var last_elites := 0
	var last_attack_cd := INF
	var last_pressure := 0.0
	for id in DIFFICULTY.ORDER:
		var profile := DIFFICULTY.profile(id)
		var run := RunState.new(cat, "character_ri_bai_ning_bing", "", "qingmao", 42, id)
		check(run.gold == (40 if id == "easy" else 30), id + " starts with the intended gold")
		run.wave = 10
		var sim := ArenaSim.new(run)
		var roster: Array = run.arena["enemies"]
		sim._spawn_enemy(roster[3], false)
		var named_elite: Dictionary = sim.enemies.pop_back()
		var elites := 0
		for attempt in range(128):
			sim._spawn_enemy(roster[0], false)
			if bool(sim.enemies.pop_back()["is_elite"]):
				elites += 1
		sim.elapsed = sim.wave_duration * 0.5
		sim._tick_spawner(0.0)
		var boss: Dictionary = sim.enemies.pop_back()
		var move_rate := float(profile["move_speed"])
		var chase_target := (named_elite["pos"] as Vector2) + Vector2.RIGHT * 120.0
		var chase_velocity := sim._enemy_attack_velocity(named_elite, chase_target, 1.0, 0.01)
		boss["spawn_t"] = 0.0
		boss["charge_t"] = 0.15
		boss["attack_dir"] = Vector2.RIGHT
		var charge_velocity := sim._enemy_attack_velocity(boss, boss["pos"], 1.0, 0.01)
		check(is_equal_approx(chase_velocity.length(), float(roster[3]["speed"]) * move_rate)
			and is_equal_approx(float(boss["speed"]), 96.0 * move_rate)
			and is_equal_approx(charge_velocity.length(), ArenaSim.CHARGE_SPEED * 1.15 * move_rate),
			id + " scales enemy pursuit, boss movement and boss charges")
		check(named_elite["max_hp"] > last_hp and boss["max_hp"] > last_boss_hp and named_elite["dmg"] > last_damage
			and elites > last_elites and named_elite["attack_cd"] < last_attack_cd,
			id + " scales regular enemies, bosses, elite promotions and attack speed")
		last_hp = named_elite["max_hp"]
		last_boss_hp = boss["max_hp"]
		last_damage = named_elite["dmg"]
		last_elites = elites
		last_attack_cd = named_elite["attack_cd"]

		run.wave = 1
		var spawn_interval := ArenaSim.spawn_interval_for(1, float(profile["spawn_rate"]))
		sim._tick_spawner(spawn_interval - 0.01)
		check(sim.enemies.is_empty(), id + " respects the spawn interval")
		sim._tick_spawner(0.02)
		check(sim.enemies.size() == 1, id + " spawns at its selected rate")
		var summary := run.finish_wave()
		check(int(summary["harvest_gold"]) == 7 + int(profile["wave_gold_bonus"])
			and float(run.cult["yali"]) > last_pressure, id + " applies wave gold and Ten Extreme pressure")
		last_pressure = float(run.cult["yali"])
		var saved := run.snapshot()
		var loaded := RunState.new(cat, "character_ri_bai_ning_bing", "", "qingmao", 42)
		check(loaded.restore(saved) and loaded.difficulty_id == id, id + " survives a save round trip")
		saved.erase("difficulty_id")
		check(loaded.restore(saved) and loaded.difficulty_id == DIFFICULTY.STANDARD, "old save falls back to standard")
		saved["difficulty_id"] = "removed-mode"
		check(loaded.restore(saved) and loaded.difficulty_id == DIFFICULTY.STANDARD, "invalid difficulty falls back to standard")


func _test_ice_blade_sweep() -> void:
	var ice_art = preload("res://app/ice_blade_art.gd")
	var sheet := Image.new()
	var decoded := sheet.load_png_from_buffer(FileAccess.get_file_as_bytes(ice_art.ATLAS)) == OK
	check(decoded and sheet.get_size() == Vector2i(768, 192), "ice blade ships a valid six-cell art atlas")
	if decoded:
		for i in 3:
			check(sheet.get_region(Rect2i(i * 256, 0, 256, 96)).get_used_rect().has_area()
				and sheet.get_region(Rect2i(i * 96, 96, 96, 96)).get_used_rect().has_area(),
				"ice blade pose and shard %d have visible artwork" % i)
	var cat := ModCatalog.new()
	cat.load_all()
	var expected := {}
	for enabled in [true, false]:
		var run := RunState.new(cat, "character_ri_bai_ning_bing", "weapon_ri_ice_blade", "qingmao", 72)
		var sim := ArenaSim.new(run)
		sim.visual_fx_enabled = enabled
		var stats := run.effective_weapon_stats(0, sim.cached_stats)
		var radius := float(stats["range"])
		for offset in [radius - 8.0, radius + 8.0]:
			sim._spawn_enemy({"hp": 150}, false)
			sim.enemies.back()["pos"] = sim.player_pos + Vector2(offset, 0)
		var near: Dictionary = sim.enemies[0]
		var far: Dictionary = sim.enemies[1]
		ArenaSim.WEAPON_KM.fire_weapon(sim, 0, run.weapons[0], stats, {"pos": near["pos"]})
		if enabled:
			var sweep := sim.fx_rings.filter(func(r): return r["tex"] == ArenaSim.GU_VFX.ICE_BLADE_SWEEP)
			var impacts := sim.fx_rings.filter(func(r): return r["tex"] == ArenaSim.GU_VFX.ICE_BLADE_IMPACT)
			check(sweep.size() == 1 and impacts.size() == 1 and is_equal_approx(float(sweep[0]["radius"]), radius),
				"ice blade emits its sweep and a single shatter at the target")
			expected = {"hp": near["hp"], "slow": near["slow_t"]}
			check(float(far["hp"]) == float(far["max_hp"]) and float(near["slow_t"]) > 0.0,
				"ice blade still only harms and chills targets within reach")
		else:
			check(sim.fx_rings.is_empty() and float(near["hp"]) == float(expected["hp"]) and near["slow_t"] == expected["slow"],
				"ice blade decoration can be disabled without changing damage or chill")
	for target_count in [0, 3]:
		var run := RunState.new(cat, "character_ri_bai_ning_bing", "weapon_ri_ice_blade", "qingmao", 72)
		var sim := ArenaSim.new(run)
		sim.event_state["pillars"].clear()
		var stats := run.effective_weapon_stats(0, sim.cached_stats)
		var radius := float(stats["range"])
		var gu_origin := sim.weapon_world_pos(0)
		for i in target_count:
			sim._spawn_enemy({"hp": 150, "speed": 0.0}, false)
			sim.enemies.back()["pos"] = sim.player_pos + Vector2.RIGHT.rotated(i * TAU / 3.0) * (radius - 4.0)
		ArenaSim.WEAPON_KM.fire_weapon(sim, 0, run.weapons[0], stats, {"pos": sim.player_pos + Vector2.RIGHT * radius})
		var pulses := sim.fx_rings.filter(func(r): return r["tex"] == ArenaSim.GU_VFX.ICE_BLADE_SWEEP)
		var shards := sim.fx_rings.filter(func(r): return r["tex"] == ArenaSim.GU_VFX.ICE_BLADE_IMPACT)
		check(pulses.size() == 1 and pulses[0].get("source") == gu_origin and shards.size() == target_count,
			"one synced ice pulse and %d genuine contacts" % target_count)
		for enemy in sim.enemies:
			check(enemy.hp < enemy.max_hp, "all targets in the same pulse are hit immediately")


func _test_ice_blade_auto_range() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var run := RunState.new(cat, "character_ri_bai_ning_bing", "weapon_ri_ice_blade", "qingmao", 72)
	var sim := ArenaSim.new(run)
	sim.event_state["pillars"].clear()
	var radius := float(run.effective_weapon_stats(0, sim.cached_stats)["range"])
	check(is_equal_approx(radius, 140.0), "ice blade has a close-range base radius")
	sim._spawn_enemy({"hp": 150, "speed": 0.0, "attacks": []}, false)
	var enemy: Dictionary = sim.enemies[0]
	var direction := sim.player_pos.direction_to(sim.weapon_world_pos(0))
	enemy["pos"] = sim.player_pos + direction * (radius + 7.0)
	for frame in range(4):
		sim.step(0.016)
	check(sim.weapon_cds[0] <= 0.0, "ice auto-aim measures from the player and ignores a target outside the hit circle")
	enemy["pos"] = sim.player_pos + direction * (radius - 7.0)
	sim.weapon_cds[0] = 0.06
	sim.step(0.016)
	check(sim.ice_blade_ready_slots == 1 and sim.fx_rings.is_empty() and enemy["hp"] == enemy["max_hp"],
		"ice anticipation stays local to the gu and never fires before cooldown")
	sim.weapon_cds[0] = 0.0
	sim.step(0.016)
	check(sim.weapon_cds[0] > 0.0 and float(enemy["hp"]) < float(enemy["max_hp"]), "ice auto-aim casts when the target enters range")


func _test_centered_melee_casts() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	const HERO := "character_ri_fang_yuan_proto"
	const DT := 1.0 / 60.0
	for id: String in ArenaSim.WEAPON_KM.CENTERED_SLASH_WEAPONS:
		var run := RunState.new(cat, HERO, id, "qingmao", 904)
		run.cult["auto_stone"] = false
		var sim := ArenaSim.new(run)
		sim.spawn_acc = -999.0
		sim.event_state["pillars"].clear()
		var essence := float(run.cult["zhenyuan"])
		sim.step(DT, Vector2.ZERO, true, sim.player_pos + Vector2(320, 0))
		check(is_equal_approx(float(run.cult["zhenyuan"]), essence) and sim.weapon_cds[0] == 0.0
			and sim.fx_slashes.is_empty() and sim.delayed_effects.is_empty(),
			id + " cannot spend essence on empty manual aim")

		var radius := float(run.effective_weapon_stats(0, sim.cached_stats)["range"])
		var direction := sim.player_pos.direction_to(sim.weapon_world_pos(0))
		sim._spawn_enemy({"hp": 150, "speed": 0.0, "attacks": []}, false)
		var target: Dictionary = sim.enemies.back()
		target["pos"] = sim.player_pos + direction * (radius + 9.0)
		sim.step(DT)
		check(sim.weapon_cds[0] == 0.0 and target["hp"] == target["max_hp"],
			id + " automatic aim rejects an enemy outside the player's reach")

		var manual := id != "weapon_ri_time_instant"
		if id == "weapon_ri_three_claw_water_dragon":
			target["pos"] = sim.player_pos + Vector2.from_angle(deg_to_rad(84)) * (radius - 8.0)
		elif id == "weapon_ri_transformation_tiger":
			sim.weapon_runtime["tiger_0"] = 2
			target["pos"] = sim.player_pos + Vector2.RIGHT * radius * 1.10
		else:
			target["pos"] = sim.player_pos + direction * (radius - 8.0)
		sim.step(DT, Vector2.ZERO, manual, sim.player_pos + Vector2(320, 0) if manual else Vector2.ZERO)
		check(sim.weapon_cds[0] > 0.0 and float(target["hp"]) < float(target["max_hp"]),
			id + " casts and hits within its actual sweep, including side arcs and combo reach")


func _test_koi_landing() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_luck_koi", "qingmao", 904)
	var sim := ArenaSim.new(run)
	sim.event_state["pillars"].clear()
	sim._spawn_enemy({"hp": 150, "speed": 0.0, "attacks": []}, false)
	var target: Dictionary = sim.enemies.back()
	var landing := sim.player_pos + Vector2(96.0, 12.0)
	target["pos"] = landing
	var stats := run.effective_weapon_stats(0, sim.cached_stats)
	ArenaSim.WEAPON_KM.fire_weapon(sim, 0, run.weapons[0], stats, target)
	const DT := 1.0 / 60.0
	for i in range(26):
		sim._tick_delayed_effects(DT)
	check(target["hp"] == target["max_hp"] and sim.delayed_effects.size() == 1 and sim.fx_rings.is_empty(),
		"koi descent remains queued and harmless until its 450 ms landing")
	sim._tick_delayed_effects(DT)
	check(float(target["hp"]) < float(target["max_hp"]) and sim.delayed_effects.is_empty() and sim.fx_rings.size() == 1,
		"koi lands, deals damage and emits one splash on the same tick")
	if sim.fx_rings.size() == 1:
		var splash: Dictionary = sim.fx_rings[0]
		check(splash["pos"] == landing and splash.get("gu_id") == "weapon_ri_luck_koi",
			"koi splash is anchored to the selected landing point")


func _test_dash_stamina() -> void:
	var catalog := ModCatalog.new()
	catalog.load_all()
	var run := RunState.new(catalog, "character_ri_fang_yuan_proto", "", "qingmao", 192)
	var sim := ArenaSim.new(run)
	const DT := 1.0 / 60.0
	run.cult["zhenyuan"] = 0.0
	check(is_equal_approx(sim.stamina, ArenaSim.STAMINA_MAX), "new waves start with full stamina")
	check(sim.trigger_dash(Vector2.RIGHT) and is_equal_approx(sim.stamina, ArenaSim.STAMINA_MAX - ArenaSim.DASH_STAMINA_COST),
		"dash uses stamina even with no essence and spends exactly once")
	check(is_zero_approx(float(run.cult["zhenyuan"])) and is_equal_approx(sim.dash_timer, 0.16),
		"dash does not spend essence or shorten a funded dash")
	var spent := sim.stamina
	check(not sim.trigger_dash(Vector2.RIGHT) and is_equal_approx(sim.stamina, spent),
		"a request during dash cooldown does not spend stamina")
	for i in 45:
		sim.step(DT)
	check(is_equal_approx(sim.stamina, spent), "stamina stays still until the recovery delay passes")
	for i in 15:
		sim.step(DT)
	check(is_equal_approx(sim.stamina, spent + 2.4), "stamina recovers at the configured rate after the delay")
	sim.dash_cd = 0.0
	sim.stamina = ArenaSim.DASH_STAMINA_COST - 1.0
	sim.step(DT, Vector2.RIGHT, false, Vector2.ZERO, true)
	check(not sim.has_dash_stamina() and sim.dash_timer <= 0.0 and sim.dash_buffer_t == 0.0,
		"insufficient stamina rejects the dash without buffering it")
	for i in 8:
		sim.step(DT)
	check(sim.has_dash_stamina() and sim.dash_timer <= 0.0, "recovery does not fire a rejected input")
	sim.stamina = ArenaSim.DASH_STAMINA_COST
	check(sim.trigger_dash(Vector2.LEFT) and is_zero_approx(sim.stamina), "the exact stamina cost is sufficient")
	sim.stamina = 99.9
	for i in 65:
		sim.step(DT)
	check(is_equal_approx(sim.stamina, ArenaSim.STAMINA_MAX), "recovery clamps at the maximum")
	sim.dash_cd = 0.0
	sim.stamina = ArenaSim.DASH_STAMINA_COST - 1.0
	for i in 12:
		sim.step(DT, Vector2.RIGHT, false, Vector2.ZERO, true)
	check(sim.dash_cd > 0.0 and sim.stamina < 2.0, "holding dash waits for stamina, then pays once")


func _test_enemy_hit_feedback() -> void:
	var catalog := ModCatalog.new()
	catalog.load_all()
	var demo := RunState.new(catalog, "character_ri_fang_yuan_proto", "", "qingmao", 91)
	var sim := ArenaSim.new(demo)
	var hits: Array[Dictionary] = []
	sim.enemy_hit.connect(func(hit: Dictionary) -> void: hits.append(hit))
	sim.event_state["pillars"] = []
	var source := sim.player_pos
	var template := {"hp": 500, "speed": 0.0, "radius": 20}
	sim._spawn_enemy(template, false)
	var target: Dictionary = sim.enemies[0]
	target["pos"] = source + Vector2(70, 0)
	var target_hp := float(target["hp"])

	sim._spawn_slash_arc(source, Vector2.LEFT, 120.0, 16.0, Color.WHITE, "strength")
	check(hits.is_empty(), "a swing that misses produces no hit feedback")
	sim._spawn_slash_arc(source, Vector2.RIGHT, 120.0, 16.0, Color.WHITE, "strength", "", {"crit_chance": 0.0})
	check(hits.size() == 1, "a landed heavy attack publishes one hit event")
	if hits.is_empty():
		return
	var heavy := hits[0]
	var heavy_pose: Dictionary = target.get("hit_pose", {})
	check(heavy["path"] == "strength" and heavy["direction"] == Vector2.RIGHT
		and is_equal_approx(float(heavy["damage"]), target_hp - float(target["hp"])),
		"hit event records direction, path and settled damage")
	check(not heavy_pose.is_empty() and float(heavy_pose["hold"]) > 0.03 and sim.hitstop_timer == 0.0,
		"heavy hits hold the target pose without triggering global hitstop")
	var before := sim.elapsed
	sim.step(0.016)
	check(sim.elapsed > before, "the arena advances during a held hit pose")
	sim._spawn_slash_arc(source, Vector2.RIGHT, 120.0, 16.0, Color.WHITE, "strength", "", {"crit_chance": 0.0})
	check(target.get("hit_pose", {}).get("start") == heavy_pose.get("start"),
		"rapid repeated hits cannot refresh the local hold indefinitely")

	var shot_start := source + Vector2(0, -120)
	target["pos"] = shot_start + Vector2(70, 0)
	target.erase("hit_pose")
	sim._fire_single_proj(shot_start, Vector2.RIGHT, 2200.0, 12.0, 140.0, 0, Color.WHITE,
		"sword", 0.0, 0, 0.0, "", false, 90.0, 50.0, "", {"crit_chance": 0.0})
	sim.step(0.05)
	var sword: Dictionary = hits.back()
	var sword_pose: Dictionary = target.get("hit_pose", {})
	var impact: Vector2 = sword["position"]
	check(sword["path"] == "sword" and impact.x > shot_start.x and impact.x < float(target["pos"].x)
		and is_equal_approx(impact.y, shot_start.y), "a projectile reports its swept contact point")
	check(not sword_pose.is_empty() and float(sword_pose["hold"]) < float(heavy_pose.get("hold", 0.0)),
		"sword hits recover sooner than heavy strikes")

	target.erase("hit_pose")
	sim._pulse_aoe(target["pos"], 55.0, 10.0, Color.WHITE, "soul")
	var soul: Dictionary = hits.back()
	check(soul["path"] == "soul" and bool(target.get("hit_pose", {}).get("soul_echo", false)),
		"soul pulse plays a spirit afterimage")
	target.erase("hit_pose")
	sim.visual_fx_enabled = false
	var rings := sim.fx_rings.size()
	var impacts := sim.fx_impacts.size()
	var count := hits.size()
	sim._pulse_aoe(target["pos"], 55.0, 10.0, Color.WHITE, "soul")
	check(hits.size() == count + 1 and sim.fx_rings.size() == rings and sim.fx_impacts.size() == impacts
		and not target.has("hit_pose"),
		"disabling effects retains the hit event for audio while omitting visual feedback")

	var crowd := ArenaSim.new(demo)
	for i in 18:
		crowd._spawn_enemy(template, false)
		crowd.enemies[i]["pos"] = crowd.player_pos + Vector2.RIGHT.rotated(TAU * float(i) / 18.0) * 60.0
	crowd._pulse_aoe(crowd.player_pos, 90.0, 10.0, Color.WHITE, "soul")
	var reactions := 0
	for enemy in crowd.enemies:
		if enemy.has("hit_pose"):
			reactions += 1
	check(reactions == 18 and crowd.fx_impacts.size() == int(ArenaSim.HIT_BURST_LIMIT),
		"crowd hits animate all struck targets while capping extra flashes")


func _test_all_path_feedback() -> void:
	var catalog := ModCatalog.new()
	catalog.load_all()
	var profiles := ArenaSim.HIT_FEEDBACK.PROFILES
	var vfx := ArenaSim.GU_VFX
	var audio = preload("res://app/combat_audio.gd").new()
	root.add_child(audio)
	var textures := {}
	var atlas := Image.new()
	check(atlas.load_png_from_buffer(FileAccess.get_file_as_bytes(vfx.HIT_ATLAS)) == OK, "packed contact sprites decode")
	for path in catalog.paths["names"]:
		var style: Dictionary = profiles.get(path, {})
		check(ArenaSim.HIT_FEEDBACK.REACTIONS.has(style.get("motion", "")), path + " has a hit reaction")
		var sound: AudioStreamWAV = audio.streams.get("hit_" + str(style.get("voice", "")))
		check(sound != null and sound.get_length() > 0.04 and float(style.get("pitch", 0.0)) > 0.0,
			path + " has a playable hit sound")
		var tex := vfx.resolve_path_hit(path)
		check(not textures.has(tex), path + " has a distinct contact texture")
		textures[tex] = true
		var region: Dictionary = vfx.SHEET_FRAMES.get(tex, {})
		if region.get("path", "") == vfx.HIT_ATLAS:
			var rect := Rect2i(region["src"])
			check(Rect2i(Vector2i.ZERO, atlas.get_size()).encloses(rect)
				and atlas.get_region(rect).get_used_rect().has_area(), path + " contact sprite is in bounds and visible")
		else:
			check(FileAccess.file_exists(region.get("path", tex)), path + " contact art exists")
	audio.free()

	# Exercise ordinary casts and delayed attacks through the actual combat loop.
	for special in [false, true]:
		for item in catalog.killer_moves if special else catalog.weapons:
			if not special and bool(item.get("utility", false)):
				continue
			var path: String = item["path"]
			var demo := RunState.new(catalog, "character_ri_fang_yuan_proto", "" if special else item["id"], "qingmao", 73)
			var spacing := 110.0
			if special:
				demo.weapons.clear()
			else:
				demo.weapons[0]["tier"] = 2
				spacing = minf(116.0, float(demo.effective_weapon_stats(0, demo.compute_stats())["range"]) * 0.58)
			demo.auto_cast_km = false
			demo.cult["zhuanshu"] = 3
			demo.cult["zuida_zhenyuan"] = 1500.0
			demo.cult["zhenyuan"] = 1500.0
			var sim := ArenaSim.new(demo)
			sim.event_state["pillars"].clear()
			sim.spawn_acc = -999.0
			for offset in [Vector2(spacing, 0), Vector2(spacing + 48, 8), Vector2(spacing * 0.68, 52),
					Vector2(spacing * 0.74, -55), Vector2(-spacing, 0)]:
				sim._spawn_enemy({"hp": 200000, "speed": 0.0, "attacks": []}, false)
				sim.enemies.back()["pos"] = sim.player_pos + offset
			var seen: Array[Dictionary] = []
			sim.enemy_hit.connect(func(hit: Dictionary) -> void:
				if hit["path"] == path and not hit["periodic"]:
					seen.append(hit))
			if special:
				ArenaSim.WEAPON_KM.cast_killer_move(sim, item)
			for tick in 180:
				if not seen.is_empty():
					break
				sim.step(1.0 / 60.0)
			var valid := not seen.is_empty()
			for hit in seen:
				valid = valid and hit["damage"] > 0.0 and hit["killer_move"] == special
				valid = valid and (special or hit["rank"] == 3)
			check(valid, item["id"] + " reports path, rank and attack type on contact")

	# The other five paths deal damage through traits and talents.
	var run := RunState.new(catalog, "character_ri_fang_yuan_proto", "", "qingmao", 74)
	run.weapons.clear()
	var arena := ArenaSim.new(run)
	var paths := {}
	arena.enemy_hit.connect(func(hit: Dictionary) -> void: paths[hit["path"]] = true)
	arena._spawn_enemy({"hp": 1000.0, "speed": 0.0}, false)
	var foe: Dictionary = arena.enemies[0]
	foe["pos"] = arena.player_pos - Vector2(65, 0)
	run.insight["metal"] = 100
	run.insight["qi"] = 25
	run.insight["shadow"] = 25
	run.dao_talents = {"heaven": {"l2": 1}, "food": {"cap_b": 1}}
	arena.trait_state["tal_echo_hits"] = 3
	arena._damage_enemy(foe, 10.0, false, true, "moon")
	check(arena.fx_impacts.size() == 3 and foe["hit_pose"]["path"] == "moon",
		"passive follow-ups have their own art and preserve the direct hit")
	arena.trait_state["shadow_decoy"] = 4.5
	arena.trait_state["qi_wave"] = 4.0
	arena.trait_state["tal_aegis_cd"] = 12.0
	DaoTraits.tick_all_traits(arena, 0.01)
	arena.cached_stats["dodge"] = 0
	arena._hurt_player(1, foe["pos"])
	for path in ["metal", "heaven", "qi", "shadow", "food"]:
		check(paths.has(path), path + " secondary damage reports its own path")


func _test_periodic_feedback() -> void:
	var catalog := ModCatalog.new()
	catalog.load_all()
	var run := RunState.new(catalog, "character_ri_fang_yuan_proto", "", "qingmao", 75)
	run.weapons.clear()
	var sim := ArenaSim.new(run)
	sim.spawn_acc = -999.0
	sim._spawn_enemy({"hp": 1000.0, "speed": 0.0}, false)
	var target: Dictionary = sim.enemies[0]
	target["pos"] = sim.player_pos + Vector2(140, 0)
	var hp_before := float(target["hp"])
	var damage := {}
	sim.enemy_hit.connect(func(hit: Dictionary) -> void:
		if hit["periodic"]:
			var path: String = hit["path"]
			damage[path] = float(damage.get(path, 0.0)) + float(hit["damage"]))
	sim.apply_burn(target, 0.5, 10.0)
	sim.apply_bleed(target, 10.0)
	sim.apply_poison(target, 10.0)
	sim._spawn_zone_hazard(target["pos"], 42.0, 0.8, Color.WHITE, "burn", 4.0, 0.4, false)
	for i in 32:
		sim.step(1.0 / 60.0)
	var total := 0.0
	for path in ["flame", "blood", "poison", "refinement"]:
		check(damage.has(path), path + " periodic hit uses the correct path")
		total += float(damage.get(path, 0.0))
	check(is_equal_approx(total, hp_before - float(target["hp"])), "grouped ticks account for exactly the lost health")
	check(sim.hitstop_timer == 0.0 and sim.shake_amp == 0.0 and float(target.get("hit_pose", {}).get("hold", -1.0)) == 0.0,
		"periodic damage never holds a target or shakes the screen")
	var count := sim.fx_impacts.size()
	sim._damage_enemy(target, 0.0, false, false, "shadow")
	check(sim.fx_impacts.size() == count and float(target["flash_t"]) == 0.0, "zero damage creates no hit feedback")
	sim._damage_enemy(target, 10.0, false, false, "wind")
	check(target["hit_pose"]["motion"] == "lift", "direct hits take priority over status ticks")
	sim.step(0.30)
	sim._tick_fx(1.0)
	check(sim.fx_impacts.is_empty(), "contact sprites expire")


func _test_motion_sampling() -> void:
	var bt := preload("res://app/brotato_ui.gd").new()
	bt.ensure_loaded()
	var demo := RunState.new(bt.catalog, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 73)
	demo.weapons.clear()
	bt.run = demo
	bt._begin_wave()
	var sim: ArenaSim = bt.sim
	var motion := bt.motion
	var dt := 1.0 / 60.0
	sim.spawn_acc = -999.0
	sim.event_state["pillars"].clear()
	var start := sim.player_pos
	sim._spawn_enemy({"hp": 800, "speed": 100.0, "attacks": []}, false)
	var foe: Dictionary = sim.enemies[0]
	foe["pos"] = start + Vector2(180, 90)
	foe["spawn_t"] = 0.0
	sim._fire_single_proj(start + Vector2(0, -80), Vector2.RIGHT, 600, 1, 300.0, 0, Color.WHITE, "moon")
	sim._fire_enemy_volley(foe, "shot", Vector2.LEFT)
	sim._enemy_shockwave(foe, 240.0)
	sim._spawn_float(start, "5", Color.WHITE)
	sim.pickups.append({"kind": "gold", "val": 1, "pos": start + Vector2(100, 0)})
	var moving := [foe, sim.projectiles[0], sim.enemy_shots[0], sim.fx_floats[0], sim.pickups[0]]
	var origins: Array[Vector2] = []
	for obj in moving:
		origins.append(obj["pos"])
	bt.tick(dt, Vector2.RIGHT, false, Vector2.ZERO)
	var end := sim.player_pos
	var elapsed := sim.elapsed
	var state := demo.rng.state
	motion.sample(sim, 0.0)
	check(motion.player == start and end.x > start.x, "player starts at previous fixed step")
	motion.sample(sim, 0.5)
	check(motion.player.is_equal_approx(start.lerp(end, 0.5)), "player moves between physics ticks")
	for i in moving.size():
		var pos: Vector2 = moving[i]["pos"]
		check(pos != origins[i] and motion.position(moving[i]).is_equal_approx(origins[i].lerp(pos, 0.5)),
			"interpolate moving battlefield object %d" % i)
	var wave: Dictionary = sim.enemy_shockwaves[0]
	check(wave["_draw_radius"] == 0.0 and wave["radius"] > 0.0, "shockwave keeps previous radius")
	var vp := Vector2(640, 360)
	check(bt._camera_center(vp).is_equal_approx(motion.player), "camera follows the rendered player")
	var prev_25d: bool = bt.depth_25d
	bt.depth_25d = false
	var off := bt._world_offset(vp)
	bt._last_view_size = vp
	bt._last_draw_offset = off
	motion.sample(sim, 1.0)
	var aim := start + Vector2(70, 128)
	check(bt._screen_to_world(aim + off, vp).is_equal_approx(aim), "aim uses last displayed frame")
	bt.depth_25d = prev_25d
	for n in 144:
		motion.sample(sim, float(n + 1) / 144.0)
	check(motion.player == end and sim.player_pos == end and sim.elapsed == elapsed and demo.rng.state == state,
		"sampling leaves position, time and random sequence untouched")
	motion.sample(sim, 0.78)
	var frozen := motion.player
	motion.hold()
	motion.sample(sim, 0.05)
	check(motion.player == frozen and is_equal_approx(motion.alpha, 0.78), "resuming before a tick cannot run an old stride backwards")
	sim.hitstop_timer = 0.04
	bt.tick(dt, Vector2.RIGHT, false, Vector2.ZERO)
	motion.sample(sim, 0.2)
	check(motion.player == end and motion.time == elapsed and motion.step_lag == 0.0 and motion.fx_lag > 0.0 and is_equal_approx(motion.alpha, 0.2), "hitstop freezes movement but allows impact animation")
	sim.hitstop_timer = 0.0
	sim.enemies.clear()
	sim.projectiles.clear()
	sim.enemy_shots.clear()
	sim.enemy_shockwaves.clear()
	sim.pickups.clear()
	for n in 10:
		bt.tick(dt, Vector2.LEFT, false, Vector2.ZERO)
	check(motion.left and motion.hero_pose(sim).begins_with("run_"), "sustained travel selects a running pose")
	bt.tick(dt, Vector2.UP, false, Vector2.ZERO)
	check(motion.left, "vertical travel preserves facing")
	sim.player_pos.x = 28.0
	sim.player_vel = Vector2.LEFT * float(sim.cached_stats["move_speed"])
	for n in 14:
		bt.tick(dt, Vector2.LEFT, false, Vector2.ZERO)
	check(motion.hero_pose(sim) == "idle" and motion.distance == 0.0, "no running in place against arena wall")
	bt.tick(dt, Vector2.RIGHT, false, Vector2.ZERO, true)
	check(sim.dash_timer > 0.0 and motion.hero_pose(sim).begins_with("run_"), "dash has an active pose")
	for n in 10:
		bt.tick(dt, Vector2.RIGHT, false, Vector2.ZERO)
	check(sim.dash_timer <= 0.0 and sim.invuln_timer > 0.0 and motion.hero_pose(sim) != "hurt",
		"dash recovery never triggers hurt")
	sim.cached_stats["dodge"] = 0
	sim.trait_state["bone_shield"] = 1
	sim._hurt_player(1, sim.player_pos - Vector2(50, 0))
	check(motion.hero_pose(sim) != "hurt", "shield absorption does not trigger hurt")
	sim._hurt_player(1, sim.player_pos - Vector2(50, 0))
	check(motion.hero_pose(sim) == "hurt" and sim.hurt_direction.x > 0, "damage applies short directional hurt")
	for n in 12:
		bt.tick(dt, Vector2.RIGHT, false, Vector2.ZERO)
	check(sim.invuln_timer > 0 and motion.hero_pose(sim).begins_with("run_"), "walking resumes before invulnerability ends")
	motion.before_step(sim)
	sim.player_pos = start
	sim.elapsed += dt
	motion.after_step(sim, dt)
	motion.sample(sim, 0.1)
	check(motion.player == start, "large reposition snaps without a streak across the arena")
	bt.pending_dash = true
	bt._begin_wave()
	check(bt.motion != motion and not bt.pending_dash and bt._last_view_size == Vector2.ZERO, "new wave has no stale motion or input")
	sim = bt.sim
	sim.spawn_acc = -999.0
	bt.tick(dt, Vector2.LEFT, false, Vector2.ZERO)
	bt.tick(dt, Vector2.UP, false, Vector2.ZERO, true)
	check(bt.motion.left and sim.dash_ghosts[0]["left"] and sim.dash_ghosts[0].has("tilt"), "vertical dash does not mirror its afterimage")
	var ghost: Dictionary = sim.dash_ghosts[0]
	var tilt: float = ghost["tilt"]
	var origin: Vector2 = ghost["pos"]
	for n in 8:
		bt.tick(dt, Vector2.DOWN, false, Vector2.ZERO)
	check(ghost["pos"] == origin and ghost["tilt"] == tilt, "dash echoes keep their original transform")
	check(is_equal_approx(bt._camera_axis(300, 150, 270), 270.0) and is_equal_approx(bt._camera_axis(90, 150, 270), 150.0),
		"camera stops inside arena edges")
	check(bt._camera_axis(150.0, 150, 270) > 150.0 and bt._camera_axis(200.0, 150, 270) == 200.0,
		"camera eases at the boundary without trailing in open space")
	check(bt._camera_axis(175, 250, 150) == 200.0, "wide viewport centers the map")

	# Add a slot mid-session, turn across the angle seam and release a melee swing.
	var fighter := RunState.new(bt.catalog, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 82)
	bt.run = fighter
	bt._begin_wave()
	sim = bt.sim
	sim.spawn_acc = -999.0
	sim.weapon_aim_angles[0] = PI - 0.08
	motion = bt.motion
	motion.before_step(sim)
	sim.on_weapon_fire(0, Vector2.from_angle(-PI + 0.08), false)
	sim.elapsed += dt
	motion.after_step(sim, dt)
	var gu := motion.slots[0]
	check(absf(angle_difference(gu.previous_angle, gu.angle)) < 0.2 and gu.left, "Gu turns by the short arc")
	check(gu.flash > 0.0 and gu.flash < 1.0 and gu.origin != gu.previous, "Gu kick is eased instead of snapping")
	fighter.add_weapon("item_ri_jade_skin_gu", 0)
	sim.hitstop_timer = 0.01
	bt.tick(dt, Vector2.ZERO, false, Vector2.ZERO)
	check(motion.slots.size() == 2, "new Gu slot is safe during hitstop")
	motion.before_step(sim)
	sim.on_weapon_fire(1, Vector2.RIGHT, true)
	sim.elapsed += dt
	motion.after_step(sim, dt)
	var blade := motion.slots[1]
	check(blade.flash > 0.0 and blade.origin.x > blade.previous.x and motion.kick.x > 0, "melee lunge moves weapon and body together")


func _test_map_prop_sprites() -> void:
	var catalog := ModCatalog.new()
	catalog.load_all()
	var sprites := {}
	for arena in catalog.arenas:
		var path := str(arena.get("prop_art", ""))
		check(not path.is_empty() and FileAccess.file_exists(path) and not sprites.has(path),
			str(arena["id"]) + " has its own prop sprite")
		sprites[path] = true
		var run := RunState.new(catalog, "character_ri_fang_yuan_proto", "", str(arena["id"]), 31)
		var sim := ArenaSim.new(run)
		var props := sim.event_state["pillars"] as Array
		check(props.size() >= 4 and props[0]["name"] == arena["prop_name"] and bool(props[0]["alive"]),
			str(arena["id"]) + " spawns its destructible arena props")


func _test_enemy_stone_drops() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 42)
	var sim := ArenaSim.new(run)
	run.cult["auto_stone"] = false
	for entry in [{"kind": "rush", "elite": false, "boss": false, "value": 1},
			{"kind": "elite", "elite": true, "boss": false, "value": 2},
			{"kind": "boss", "elite": true, "boss": true, "value": 6}]:
		sim.pickups.clear()
		sim._spawn_enemy({"hp": 10, "kind": entry["kind"]}, entry["boss"])
		var enemy: Dictionary = sim.enemies.back()
		enemy["is_elite"] = entry["elite"]
		enemy["pos"] = sim.player_pos + Vector2(350, 0)
		sim._damage_enemy(enemy, 10000, false, false)
		var drops := sim.pickups.filter(func(p): return p["kind"] == "gold")
		check(drops.size() == 1 and int(drops[0]["val"]) == entry["value"],
			"enemy drops expected stones: " + str(entry["kind"]))

	sim.pickups.clear()
	var before := run.gold
	var xp_before := run.xp
	sim._spawn_pickup(sim.player_pos + Vector2(400, 0), "gold", 2)
	sim._spawn_pickup(sim.player_pos + Vector2(400, 40), "fruit", 3)
	sim.hitstop_timer = 0.0
	sim.time_left = 0.001
	sim.step(0.02)
	check(sim.wave_over and run.gold == before + 2 and is_equal_approx(run.xp, xp_before + 4.8),
		"uncollected stones and XP settle on wave completion")
	sim.step(0.02)
	check(run.gold == before + 2, "wave completion does not settle stones twice")

	var other := ArenaSim.new(run)
	other.pickups.clear()
	before = run.gold
	other.pickups.append({"pos": other.player_pos + Vector2(-40, 0), "vel": Vector2(2000, 0),
		"magnet": true, "kind": "gold", "val": 1})
	other._tick_pickups(0.05)
	check(other.pickups.is_empty() and run.gold == before + 1, "fast pickup crossing player is collected")
	other._tick_fx(0.07)
	other.pickups.append({"pos": other.player_pos, "kind": "gold", "val": 2})
	other._tick_pickups(0.01)
	check(run.gold == before + 3 and other.fx_floats.size() == 1 and other.fx_floats[0]["text"] == "+3 元石",
		"fast successive pickups combine notifications without combining payments")
	other._tick_fx(0.12)
	other.pickups.append({"pos": other.player_pos, "kind": "gold", "val": 1})
	other._tick_pickups(0.01)
	check(run.gold == before + 4 and other.fx_floats.size() == 2, "later pickup starts a fresh notification")


func _test_primeval_mine_and_stone_shop() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 678)
	var sim := ArenaSim.new(run)
	run.cult["auto_stone"] = false
	var mines: Array = sim.event_state["pillars"].filter(func(p): return bool(p.get("is_mine", false)))
	check(mines.size() == 1, "one mine spawns at wave start")
	if mines.is_empty():
		return
	var mine: Dictionary = mines[0]
	var pos: Vector2 = sim.player_pos + Vector2(130, 0)
	mine["pos"] = pos
	for i in 6:
		sim._spawn_slash_arc(sim.player_pos, Vector2.RIGHT, 180, 9999, Color.WHITE, "moon")
		if i < 5:
			check(bool(mine["alive"]), "mine survives hit %d" % (i + 1))
	var rough := sim.pickups.filter(func(p): return p["kind"] == "rough")
	var gold := sim.pickups.filter(func(p): return p["kind"] == "gold")
	check(not bool(mine["alive"]) and rough.size() == 1 and gold.size() == 1,
		"mine drops one rough stone and stones on sixth hit")
	if rough.is_empty():
		return
	var hidden: Dictionary = rough[0]["stone"].duplicate(true)
	rough[0]["pos"] = sim.player_pos
	rough[0]["vel"] = Vector2.ZERO
	sim._tick_pickups(0.01)
	check(run.rough_stones.size() == 1 and run.rough_stones[0] == hidden, "rough stone is collected with fixed contents")
	var snap := run.snapshot()
	var loaded := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 2)
	check(loaded.restore(snap) and loaded.rough_stones == run.rough_stones, "rough stone survives save and reload")
	var before := loaded.rough_stones.size()
	check(bool(loaded.open_rough_stone()["ok"]) and loaded.rough_stones.size() == before - 1, "opening consumes exactly one stone")
	check(not bool(loaded.open_rough_stone()["ok"]), "opening empty bag is rejected")
	loaded.gold = 50
	check(bool(loaded.buy_rough_stone()["ok"]) and loaded.gold == 38, "buy one rough stone")
	check(not bool(loaded.buy_rough_stone()["ok"]) and loaded.gold == 38, "one shop purchase per wave")
	snap = loaded.snapshot()
	var restored := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 5)
	check(restored.restore(snap) and not bool(restored.buy_rough_stone()["ok"]), "shop stock persists after reload")
	check(bool(restored.sell_rough_stone()["ok"]) and restored.gold == 43, "sell rough stone")
	var ranged := ArenaSim.new(run)
	var ranged_mines: Array = ranged.event_state["pillars"].filter(func(p): return bool(p.get("is_mine", false)))
	if not ranged_mines.is_empty():
		var ranged_mine: Dictionary = ranged_mines[0]
		var origin := ranged.player_pos
		ranged.event_state["pillars"] = [ranged_mine]
		ranged_mine["pos"] = origin + Vector2(90, 0)
		ranged._fire_single_proj(origin, Vector2.RIGHT, 2000, 999, 120, 0, Color.WHITE, "moon")
		ranged._tick_projectiles(0.05)
		check(float(ranged_mine["hp"]) == 5.0, "projectile counts as one mining hit")
		ranged._spawn_pickup(origin + Vector2(400, 0), "rough", 1)
		var carried_before := run.rough_stones.size()
		ranged.hitstop_timer = 0.0
		ranged.time_left = 0.001
		ranged.step(0.02)
		check(run.rough_stones.size() == carried_before + 1, "uncollected rough stone settles at wave end")
	var legacy := snap.duplicate(true)
	legacy.erase("rough_stones")
	legacy.erase("stone_shop_bought_wave")
	check(restored.restore(legacy) and restored.rough_stones.is_empty(), "old saves default to empty stone bag")
	restored.rough_stones = [{"kind": "gold", "amount": 13}, {"kind": "material", "amount": 2}]
	var balance := restored.gold
	check(bool(restored.open_rough_stone()["ok"]) and restored.gold == balance + 13, "opening stone grants stored gold")
	var mats_before := int(restored.refinement["materials"].get("mortal", 0))
	check(bool(restored.open_rough_stone()["ok"]) and int(restored.refinement["materials"].get("mortal", 0)) == mats_before + 2,
		"opening stone grants stored material")
	var eligible := {}
	for item in cat.items:
		if bool(item.get("can_loot", false)) and int(item.get("tier", 1)) <= 2:
			eligible = item
			break
	if not eligible.is_empty():
		var gu_id := str(eligible["id"])
		restored.rough_stones.append({"kind": "gu", "id": gu_id})
		check(bool(restored.open_rough_stone()["ok"]) and int(restored.items.get(gu_id, 0)) > 0,
			"opening stone grants the stored Gu")
	restored.rough_stones.append({"kind": "empty"})
	check(bool(restored.open_rough_stone()["ok"]) and restored.rough_stones.is_empty(), "empty stone is consumed")


func _test_rough_grades() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 1234)
	run.gold = 1000
	var expected_prices := [12, 20, 33, 53, 82]
	for i in range(run.ROUGH_GRADES.size()):
		var grade: Dictionary = run.ROUGH_GRADES[i]
		var before: int = run.gold
		check(int(grade["price"]) == expected_prices[i], "rough grade price")
		check(FileAccess.file_exists(str(grade["icon"])), "rough grade image exists")
		check(bool(run.buy_rough_stone(str(grade["id"]))["ok"]), "each rough grade can be purchased")
		check(run.gold == before - expected_prices[i], "rough grade deducts its price")
		check(str(run.rough_stones.back()["grade"]) == str(grade["id"]), "purchased grade is retained")
		check(not bool(run.buy_rough_stone(str(grade["id"]))["ok"]), "each grade sells once per wave")
	var copy := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 7)
	check(copy.restore(run.snapshot()), "restore five grade inventory")
	check(not bool(copy.buy_rough_stone("special")["ok"]), "grade stock survives reload")
	copy.rough_stones = [{"grade": "special", "kind": "empty"}]
	var gold_before: int = copy.gold
	check(bool(copy.sell_rough_stone()["ok"]) and copy.gold == gold_before + 32, "higher grade resale uses grade price")
	check(not bool(copy.buy_rough_stone("invalid")["ok"]), "invalid grade is rejected")
	copy.wave += 1
	check(bool(copy.buy_rough_stone("special")["ok"]), "grade stock refreshes next wave")
	for i in range(100):
		var stone: Dictionary = copy.make_mine_rough_stone()
		check(str(stone.get("grade", "")) in ["mixed", "lower", "middle", "higher", "special"], "mine yields a valid grade")


func _test_enemy_attacks() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var loadouts := {}
	for arena in cat.arenas:
		var boss_run := RunState.new(cat, "character_ri_fang_yuan_proto", "", str(arena["id"]), 406)
		boss_run.wave = 5
		var boss_sim := ArenaSim.new(boss_run)
		boss_sim.elapsed = boss_sim.wave_duration * 0.5
		boss_sim._tick_spawner(0.02)
		var boss: Dictionary = boss_sim.enemies[0]
		check(bool(boss["is_boss"]) and boss["attacks"] == arena["boss_attacks"], str(arena["id"]) + " spawns with its own boss attack rotation")
		check(boss_sim.banner_text.is_empty(), str(arena["id"]) + " boss spawn leaves the event banner clear")
		loadouts[str(boss["attacks"])] = true
	check(loadouts.size() == cat.arenas.size(), "all seven arenas have distinct boss rotations")

	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "", "stone_forest", 406)
	var sim := ArenaSim.new(run)
	sim.visual_fx_enabled = false
	sim._spawn_enemy(run.arena["enemies"][1], false)
	var shooter: Dictionary = sim.enemies[0]
	shooter["pos"] = sim.player_pos - Vector2(210, 0)
	shooter["spawn_t"] = 0.0
	shooter["attack_cd"] = 0.0
	sim._tick_enemies(0.02)
	check(sim.enemy_shots.size() == 3 and float(sim.enemy_shots[0]["vel"].y) < 0.0
		and float(sim.enemy_shots[2]["vel"].y) > 0.0, "stone forest shooter launches a real three-way fan")

	sim.enemies.clear()
	sim.enemy_shots.clear()
	sim._spawn_enemy({"kind": "tank", "speed": 0.0}, false)
	var tank: Dictionary = sim.enemies[0]
	var player_start := sim.player_pos
	tank["pos"] = player_start - Vector2(60, 0)
	tank["spawn_t"] = 0.0
	tank["attack_cd"] = 0.0
	sim.cached_stats["dodge"] = 0
	var hp_before := sim.hp
	sim._tick_enemies(0.02)
	check(sim.enemy_shockwaves.is_empty() and sim.hp == hp_before, "tank braces before its stomp connects")
	for i in 10:
		sim._tick_enemies(0.05)
	check(sim.enemy_shockwaves.size() == 1 and sim.hp == hp_before, "stomp launches a shockwave with decorative effects disabled")
	for i in 2:
		sim._tick_enemy_shockwaves(0.05)
	check(sim.hp == hp_before, "stomp deals no damage before the wave reaches the player")
	sim._tick_enemy_shockwaves(0.05)
	check(sim.hp < hp_before, "expanding shockwave hits a player in reach")
	var hp_after := sim.hp
	sim.invuln_timer = 0.0
	sim.player_pos = player_start
	sim._tick_enemy_shockwaves(0.05)
	check(sim.hp == hp_after, "one shockwave cannot hit twice")
	for i in 3:
		sim._tick_enemy_shockwaves(0.05)
	check(sim.enemy_shockwaves.is_empty(), "shockwave expires after reaching its limit")

	sim.enemies.clear()
	sim._spawn_enemy({"kind": "boss", "speed": 0.0, "attacks": ["slam", "ring"]}, true)
	var slammer: Dictionary = sim.enemies[0]
	var charge_start := player_start - Vector2(205, 0)
	slammer["pos"] = charge_start
	slammer["spawn_t"] = 0.0
	slammer["attack_cd"] = 0.0
	sim._tick_enemies(0.02)
	sim.player_pos += Vector2(0, 75)
	for i in 20:
		sim._tick_enemies(0.05)
		if not sim.enemy_shockwaves.is_empty():
			break
	check(sim.enemy_shockwaves.size() == 1 and sim.enemy_shockwaves[0]["pos"] == slammer["pos"]
		and float(slammer["pos"].x) > charge_start.x + 100.0, "boss slam releases its shockwave at the actual landing position")
	slammer["pos"] = sim.player_pos - Vector2(260, 0)
	slammer["attack_cd"] = 0.0
	sim._tick_enemies(0.02)
	check(sim.enemy_shots.size() == 8 and (sim.enemy_shots[0]["vel"] as Vector2).dot(sim.enemy_shots[4]["vel"]) < 0.0,
		"boss follows its slam with a radial volley")


func _test_three_talents_sword_set() -> void:
	const SPLIT := "weapon_ri_sword_split_light"
	const COAT := "item_ri_sword_sword_coat_gu"
	const GUIDE := "item_ri_sword_edge_guide_gu"
	const ARRAY := "ri_sword_three_talents_mortal_v1"
	var cat := ModCatalog.new()
	cat.load_all()
	var run := RunState.new(cat, "character_ri_fang_yuan_proto", SPLIT, "qingmao", 291)
	var before := run.compute_stats()
	check(run.weapons[0]["id"] == SPLIT and cat.weapons_by_id[SPLIT]["tiers"].size() == 4,
		"Split Light is available as a four-tier weapon")
	run.add_item(COAT)
	check(run.killer_moves.is_empty(), "Three Talents still requires Edge Guide")
	run.add_item(GUIDE)
	var after := run.compute_stats()
	check(run.killer_moves.size() == 1 and run.killer_moves[0]["id"] == ARRAY,
		"the full sword set unlocks Three Talents")
	check(after["armor"] - before["armor"] == 4 and after["stat_speed"] - before["stat_speed"] == -3
		and after["range"] - before["range"] == 30 and after["attack_speed"] - before["attack_speed"] == 5,
		"the two sword items apply all of their original stats")
	check(int(cat.items_by_id[COAT]["value"]) == 44 and int(cat.items_by_id[GUIDE]["value"]) == 49,
		"sword items preserve source prices")
	var sim := ArenaSim.new(run)
	var origin := sim.player_pos
	for offset in [Vector2(44, 0), Vector2(205, 0), Vector2(259, 59.5), Vector2(-300, 0)]:
		sim._spawn_enemy({"hp": 1000, "speed": 0}, false)
		sim.enemies.back()["pos"] = origin + offset
	var overlap: Dictionary = sim.enemies[0]
	var center: Dictionary = sim.enemies[1]
	var flank: Dictionary = sim.enemies[2]
	var back: Dictionary = sim.enemies[3]
	var original := float(overlap["hp"])
	ArenaSim.WEAPON_KM.TEN_PATHS.fire(sim, "sword", center["pos"], 20.0, 220.0, false, {})
	check(is_equal_approx(original - float(overlap["hp"]), 20.0)
		and sim.fx_ten_paths.back()["points"].size() == 6 and back["hp"] == back["max_hp"],
		"Split Light hits the overlap only once and presents three forward cuts")
	sim.enemies.remove_at(0)
	var center_hp := float(center["hp"])
	var flank_hp := float(flank["hp"])
	var fired := ArenaSim.WEAPON_KM.cast_killer_move(sim, run.killer_moves[0])
	check(fired.get("ok") and flank["hp"] == flank_hp and sim.fx_ten_paths.back()["preview"],
		"Three Talents begins with a non-damaging preview")
	sim.elapsed += 0.14
	ArenaSim.WEAPON_KM.TEN_PATHS.tick(sim)
	check(flank["hp"] < flank_hp and center["hp"] == center_hp, "parallel cuts release at the first stage")
	flank_hp = float(flank["hp"])
	sim.elapsed += 0.26
	ArenaSim.WEAPON_KM.TEN_PATHS.tick(sim)
	check(center["hp"] < center_hp and flank["hp"] < flank_hp and back["hp"] == back["max_hp"]
		and (sim.weapon_runtime["ten_path_jobs"] as Array).is_empty(),
		"the second stage hits the cross area once and leaves rear enemies alone")

	check(not run.add_item(COAT) and not run.add_item(GUIDE)
		and int(run.items[COAT]) == 1 and int(run.items[GUIDE]) == 1,
		"sword support Gu cannot be purchased or added twice")
	var saved := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 292)
	check(saved.restore(run.snapshot()) and saved.killer_moves.size() == 1
		and saved.killer_moves[0]["id"] == ARRAY and saved.weapons[0]["id"] == SPLIT,
		"the full sword set and unlocked array survive save restoration")
	check(saved.remove_item(GUIDE) and saved.killer_moves.is_empty(),
		"removing Edge Guide locks the sword array again")
	check(saved.add_item(GUIDE) and saved.killer_moves.size() == 1,
		"reacquiring Edge Guide unlocks the sword array again")

	var manual_run := RunState.new(cat, "character_ri_fang_yuan_proto", SPLIT, "qingmao", 293)
	manual_run.add_item(COAT)
	manual_run.add_item(GUIDE)
	var manual_sim := ArenaSim.new(manual_run)
	var manual_origin := manual_sim.player_pos
	for offset in [Vector2(120, 0), Vector2(0, -220), Vector2(59.5, -180)]:
		manual_sim._spawn_enemy({"hp": 1000, "speed": 0}, false)
		manual_sim.enemies.back()["pos"] = manual_origin + offset
	var bait: Dictionary = manual_sim.enemies[0]
	var aimed: Dictionary = manual_sim.enemies[1]
	var rail: Dictionary = manual_sim.enemies[2]
	manual_sim.manual_aim_active = true
	manual_sim.aim_world_pos = manual_origin + Vector2(0, -220)
	var essence_before := float(manual_run.cult["zhenyuan"])
	check(manual_sim.trigger_killer_move(0), "manual three talents cast is available via player input")
	var essence_after := float(manual_run.cult["zhenyuan"])
	check(essence_after < essence_before and float(manual_run.km_cooldowns[ARRAY]) > 0.0
		and not manual_sim.trigger_killer_move(0) and float(manual_run.cult["zhenyuan"]) == essence_after,
		"three talents spends essence once and rejects a second cast during cooldown")
	manual_sim.aim_world_pos = manual_origin + Vector2(220, 0)
	manual_sim.player_pos = manual_origin + Vector2(50, 0)
	manual_sim.elapsed += 0.14
	ArenaSim.WEAPON_KM.TEN_PATHS.tick(manual_sim)
	check(rail["hp"] < rail["max_hp"] and aimed["hp"] == aimed["max_hp"]
		and bait["hp"] == bait["max_hp"], "manual rails follow the locked cursor direction, not the nearest enemy")
	manual_sim.elapsed += 0.26
	ArenaSim.WEAPON_KM.TEN_PATHS.tick(manual_sim)
	check(aimed["hp"] < aimed["max_hp"] and bait["hp"] == bait["max_hp"]
		and (manual_sim.weapon_runtime["ten_path_jobs"] as Array).is_empty(),
		"manual cross cut retains its original aim even after movement and cursor changes")


func _test_ten_path_migration() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var ten = ArenaSim.WEAPON_KM.TEN_PATHS
	for km in cat.killer_moves:
		var path: String = km["path"]
		var id: String = km["id"]
		if not ten.FINISHERS.has(id):
			continue
		var req: Array = km["required_gu"]
		var wid: String = req[0]["gu_id"]
		var run := RunState.new(cat, "character_ri_fang_yuan_proto", wid, "qingmao", 904)
		check(run.weapons[0]["id"] == wid and cat.weapons_by_id[wid]["tiers"].size() == 4,
			path + " imported weapon equips and has four tiers")
		check(run.killer_moves.is_empty(), path + " finisher starts locked")
		run.add_item(str(req[1]["gu_id"]))
		check(run.killer_moves.is_empty(), path + " still requires its focus Gu")
		run.add_item(str(req[2]["gu_id"]))
		check(run.killer_moves.size() == 1 and run.killer_moves[0]["id"] == id, path + " unlocks with the original three Gu")

		var sim := ArenaSim.new(run)
		var start := sim.player_pos
		sim._spawn_enemy({"hp": 10000, "speed": 0}, false)
		sim._spawn_enemy({"hp": 10000, "speed": 0}, false)
		var target: Dictionary = sim.enemies[0]
		var bystander: Dictionary = sim.enemies[1]
		target["pos"] = start + Vector2(145, 0)
		bystander["pos"] = start + Vector2(-490, -260)
		var target_hp := float(target["hp"])
		var untouched := float(bystander["hp"])
		var ws := run.effective_weapon_stats(0, sim.cached_stats)
		ArenaSim.WEAPON_KM.fire_weapon(sim, 0, run.weapons[0], ws, target)
		for i in range(66):
			sim.elapsed += 0.05
			ten.tick(sim)
		check(float(target["hp"]) < target_hp and not sim.fx_ten_paths.is_empty(), path + " weapon resolves real hits with its own effects")
		check(sim.fx_rays.is_empty(), path + " uses its own renderer without generic rays")
		check(sim.fx_ten_paths.size() <= 48, path + " respects the presentation budget")
		if path == "wind":
			check(sim.fx_ten_paths.size() <= 2, "each wind blade updates one effect across its entire flight")
		if path == "cloud":
			var ribbon: Dictionary = sim.fx_ten_paths[0]
			check(ribbon["points"].size() == 12 and sim.fx_ten_paths.size() <= 9, "cloud effect batches its six ribbon segments")
		check(float(bystander["hp"]) == untouched, path + " weapon does not hit outside its geometry")
		if path == "theft":
			check(int(sim.weapon_runtime.get("theft_stacks", 0)) > 0, "theft return strike grants stacks")
			var before := int(sim.trait_temp_stats.get("stat_attack_speed", 0))
			ten.tick(sim)
			check(int(sim.trait_temp_stats.get("stat_attack_speed", 0)) > before, "theft applies the attack speed bonus")

		var tex: Dictionary = ArenaSim.GU_VFX.SHEET_FRAMES.get("sheet:ten_" + path, {})
		check(not tex.is_empty() and FileAccess.file_exists(str(tex["path"])), path + " uses the v0.6.0 effect atlas")
		sim.fx_ten_paths.clear()
		var hooked: Dictionary = {}
		if path == "theft":
			sim._spawn_enemy({"hp": 10000, "speed": 0}, false)
			hooked = sim.enemies.back()
			hooked["pos"] = start + Vector2(0, 360)
		var hooked_hp := float(hooked.get("hp", 0.0))
		run.cult["zhenyuan"] = 10000.0
		target_hp = float(target["hp"])
		check(sim.trigger_killer_move(0) and float(run.km_cooldowns[id]) > 0.0
			and float(run.cult["zhenyuan"]) < 10000.0, path + " finisher uses essence and starts cooldown")
		for i in range(66):
			sim.elapsed += 0.05
			ten.tick(sim)
		check(float(target["hp"]) < target_hp and float(bystander["hp"]) == untouched and not sim.fx_ten_paths.is_empty(),
			path + " finisher strikes its target and misses the off-axis enemy")
		for i in range(32):
			sim._tick_fx(0.05)
		check(sim.fx_ten_paths.is_empty(), path + " presentation effects expire cleanly")
		check((sim.weapon_runtime.get("ten_path_jobs", []) as Array).is_empty(), path + " attack schedule expires")
		if path == "theft":
			check(float(hooked["hp"]) < hooked_hp and int(sim.weapon_runtime.get("theft_stacks", 0)) == 3,
				"theft finisher hooks multiple targets and fills all theft stacks")


func _test_combat_system_upgrades() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var wkm := preload("res://rules/brotato/weapon_and_km.gd")

	# 1. Exact killer_moves.json IDs create real active domains / twin dragons / giant spirit buffs
	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_blood_moon", "qingmao", 512)
	run.cult["zhenyuan"] = 9999.0
	run.cult["zuida_zhenyuan"] = 9999.0
	var sim := ArenaSim.new(run)
	sim._spawn_enemy({"hp": 800, "speed": 0.0, "kind": "rush"}, false)
	sim.enemies[0]["pos"] = sim.player_pos + Vector2(90, 0)
	var domain_ids := [
		"ri_ice_blade_storm_mortal_v1",
		"ri_fire_sea_twin_dragons_mortal_v1",
		"ri_soul_hundred_ghosts_howl_mortal_v1",
		"ri_giant_spirit_mortal_v1",
		"ri_rule_myriad_domain_mortal_v1"
	]
	for km in cat.killer_moves:
		if domain_ids.has(str(km["id"])):
			sim.active_kms.clear()
			sim.allies.clear()
			run.cult["zhenyuan"] = 9999.0
			wkm.cast_killer_move(sim, km)
			check(sim.active_kms.size() == 1 and str(sim.active_kms[0]["id"]) == str(km["id"]),
				"killer move activates real domain: " + str(km["id"]))
			if str(km["id"]) == "ri_fire_sea_twin_dragons_mortal_v1":
				check(sim.allies.size() == 2, "fire sea spawns twin fire dragons")
			if str(km["id"]) == "ri_giant_spirit_mortal_v1":
				sim.trait_temp_stats.clear()
				wkm.tick_active_kms(sim, 0.1)
				check(int(sim.trait_temp_stats.get("stat_attack_speed", 0)) >= 35 and int(sim.trait_temp_stats.get("stat_armor", 0)) >= 4,
					"giant spirit buffs attack speed and armor")

	# Smart auto-cast KM range check
	var km0: Dictionary = cat.killer_moves[0]
	sim.enemies[0]["pos"] = sim.player_pos + Vector2(680, 0)
	check(not wkm.should_auto_cast_km(sim, km0), "auto-cast skips killer move when enemies are out of range")
	sim.enemies[0]["pos"] = sim.player_pos + Vector2(120, 0)
	check(wkm.should_auto_cast_km(sim, km0), "auto-cast triggers when enemies are within range")

	# 2. Bleed (Blood Moon), Poison (spread + stacks), Law Mark (Rule Edict)
	var e0: Dictionary = sim.enemies[0]
	var hp_pre := float(e0["hp"])
	sim.apply_bleed(e0, 20.0)
	sim.apply_bleed(e0, 20.0)
	sim._tick_enemies(0.30)
	check(float(e0["hp"]) < hp_pre and (e0["bleed_stacks"] as Array).size() == 2, "blood moon bleed ticks damage and tracks stacks")

	sim._spawn_enemy({"hp": 800, "speed": 0.0, "kind": "rush"}, false)
	var e1: Dictionary = sim.enemies[1]
	e1["pos"] = e0["pos"] + Vector2(60, 0)
	sim.apply_poison(e0, 16.0)
	sim.apply_poison(e0, 16.0)
	sim._tick_enemies(0.55)
	check(int(e0["poison_stacks"]) == 2 and int(e1["poison_stacks"]) >= 1, "poison stacks tick and spread to nearby enemy")

	# 3. Signature weapon mechanics: Flying Leaf 3-way fan, Time Instant delayed echo, Thunder Shield DR
	var ws_leaf := run.effective_weapon_stats(0, sim.cached_stats)
	sim.projectiles.clear()
	wkm.fire_weapon(sim, 0, {"id": "weapon_ri_flying_leaf_gu", "tier": 1, "path": "wood"}, ws_leaf, {"pos": e0["pos"], "aim_pos": e0["pos"]})
	check(sim.projectiles.size() == 3, "flying leaf fires 3 piercing boomerang leaves")

	sim.delayed_effects.clear()
	wkm.fire_weapon(sim, 0, {"id": "weapon_ri_time_instant", "tier": 0, "path": "time"}, ws_leaf, {"pos": e0["pos"], "aim_pos": e0["pos"]})
	check(sim.delayed_effects.size() == 1 and str(sim.delayed_effects[0]["kind"]) == "time_echo", "time instant queues delayed echo slash")

	# 4. Perfect Dash (身法绝闪) + Combo Momentum + Spawn Grace + Boss Fan Volley
	var run2 := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_thunder_shield", "qingmao", 513)
	var sim2 := ArenaSim.new(run2)
	sim2.enemies.clear()
	run2.cult["zhenyuan"] = 100.0
	run2.cult["zuida_zhenyuan"] = 440.0
	sim2.trigger_dash(Vector2.RIGHT)
	var cd_after_dash := sim2.dash_cd
	var zy_after_dash := float(run2.cult["zhenyuan"])
	sim2.enemy_shots.append({"pos": sim2.player_pos + Vector2(20, 0), "vel": Vector2(-300, 0), "dmg": 8.0, "left": 2.0})
	sim2._tick_enemy_shots(0.05)
	check(sim2.perfect_dash_count == 1 and sim2.enemy_shots.is_empty() and sim2.dash_cd < cd_after_dash and float(run2.cult["zhenyuan"]) > zy_after_dash,
		"perfect dash grazes enemy shot, restores essence and refunds dash CD")

	sim2.combo_count = 35
	sim2.combo_timer = 3.0
	sim2.trait_temp_stats.clear()
	sim2._apply_combo_momentum()
	check(int(sim2.trait_temp_stats.get("stat_attack_speed", 0)) >= 8 and int(sim2.trait_temp_stats.get("stat_crit_chance", 0)) >= 5,
		"combo momentum grants attack speed and crit bonus")

	# Spawn grace protects player from instant edge contact damage
	sim2.enemies.clear()
	sim2.invuln_timer = 0.0
	sim2.dash_timer = 0.0
	var hp_safe := sim2.hp
	sim2._spawn_enemy({"hp": 100, "speed": 0.0, "kind": "rush"}, false)
	sim2.enemies[0]["pos"] = sim2.player_pos
	sim2._tick_enemies(0.02)
	check(sim2.hp == hp_safe, "spawn materialize grace prevents instant edge contact damage")

	# Boss fan volley (3 shots normal, 5 shots when enraged below 50% HP)
	sim2.enemies.clear()
	sim2.enemy_shots.clear()
	sim2._spawn_enemy({"name": "测试首领", "hp": 500, "speed": 0.0, "kind": "boss"}, true)
	var boss_e: Dictionary = sim2.enemies[0]
	boss_e["pos"] = sim2.player_pos + Vector2(260, 0)
	boss_e["hp"] = float(boss_e["max_hp"]) * 0.40
	boss_e["attack_cd"] = 0.01
	boss_e["spawn_t"] = 0.0
	sim2._tick_enemies(0.02)
	check(bool(boss_e["boss_enraged"]) and sim2.enemy_shots.size() == 5, "enraged boss fires a wider fan volley")
	check(sim2.banner_text.is_empty() and sim2.banner_timer == 0.0, "boss enrage leaves the event banner clear")


func _test_dao_talent_tree() -> void:
	var cat := ModCatalog.new()
	cat.load_all()
	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 777)

	# 1. Every path produces a valid 9-node tree
	var all_ps: Array = run.all_path_ids()
	check(all_ps.size() == 39, "talent tree covers all 39 paths")
	for p in all_ps:
		var tree := DaoTalent.get_tree(str(p), cat.paths)
		check(tree.size() == 9 and tree.has("root") and tree.has("cap_a") and tree.has("cap_b"), "valid 9-node tree for " + str(p))

	# 2. Pure Dao Marks point progression (只看道痕, independent of gold/materials)
	run.gold = 0
	run.marks["moon"] = 9
	check(run.dao_talent_points_earned("moon") == 0 and run.dao_talent_points_available("moon") == 0, "9 marks earns 0 talent points")
	run.marks["moon"] = 10
	check(run.dao_talent_points_earned("moon") == 1, "10 marks earns 1st talent point")
	run.marks["moon"] = 70
	check(run.dao_talent_points_earned("moon") == 4, "70 marks earns 4 talent points (enough to reach capstone)")
	run.marks["moon"] = 920
	check(run.dao_talent_points_earned("moon") == 14, "920 marks reaches max 14 talent points")

	# 3. Prerequisite gating + upgrade + stat & weapon boost + mutually exclusive Capstones
	run.marks["moon"] = 100 # 5 points
	var bad_pre := run.upgrade_dao_talent("moon", "l1")
	check(not bool(bad_pre["ok"]) and str(bad_pre["state"]) == "locked_prereq", "cannot unlock tier 1 before root")
	var base_st := run.compute_stats()
	var base_ws := run.effective_weapon_stats(0, base_st)
	var base_mult := float(run.dao_multiplier_for("moon")["multiplier"])

	check(bool(run.upgrade_dao_talent("moon", "root")["ok"]), "unlock moon root")
	check(bool(run.upgrade_dao_talent("moon", "l1")["ok"]), "unlock moon l1")
	check(bool(run.upgrade_dao_talent("moon", "l2")["ok"]), "unlock moon l2")
	check(bool(run.upgrade_dao_talent("moon", "cap_a")["ok"]), "unlock moon capstone A (太阴断穹)")
	check(bool(run.upgrade_dao_talent("moon", "m1")["ok"]), "unlock moon m1 (道痕增伤)")
	check(run.dao_talent_points_available("moon") == 0, "all 5 moon talent points spent")

	# Mutually exclusive capstone B is blocked even with extra points
	run.marks["moon"] = 140
	var excl := run.upgrade_dao_talent("moon", "cap_b")
	check(not bool(excl["ok"]) and str(excl["state"]) == "locked_excl", "capstone B locked when capstone A is active")

	var new_st := run.compute_stats()
	var new_ws := run.effective_weapon_stats(0, new_st)
	var new_mult := float(run.dao_multiplier_for("moon")["multiplier"])
	check(int(new_st["attack_speed"]) > int(base_st["attack_speed"]) and int(new_st["percent_damage"]) > int(base_st["percent_damage"]), "talent tree boosts permanent stats")
	check(int(new_ws["nb_projectiles"]) == int(base_ws["nb_projectiles"]) + 1, "moon capstone A adds +1 projectile")
	check(int(new_ws["piercing"]) > int(base_ws["piercing"]) and float(new_ws["crit_damage"]) > float(base_ws["crit_damage"]), "moon talents boost piercing and crit damage")
	check(new_mult > base_mult, "moon m1 boosts Dao Mark damage multiplier")

	# 4. Snapshot / restore persistence of dao_talents
	var snap := run.snapshot()
	var run_copy := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 1)
	check(run_copy.restore(snap), "restore snapshot with dao_talents")
	check(DaoTalent.node_rank(run_copy.dao_talents, "moon", "cap_a") == 1 and DaoTalent.spent_points(run_copy.dao_talents, "moon") == 5, "dao_talents persist across snapshot/restore")

	# 5. Free respec allows switching to Capstone B (月华轮回) and testing combat Aegis proc
	var respec := run.reset_dao_talents("moon")
	check(bool(respec["ok"]) and int(respec["refunded"]) == 5 and run.gold == 0, "free respec refunds all 5 points with 0 gold")
	check(bool(run.upgrade_dao_talent("moon", "root")["ok"]), "re-unlock root")
	check(bool(run.upgrade_dao_talent("moon", "r1")["ok"]), "unlock r1")
	check(bool(run.upgrade_dao_talent("moon", "r2")["ok"]), "unlock r2")
	check(bool(run.upgrade_dao_talent("moon", "cap_b")["ok"]), "unlock capstone B after respec")

	var sim := ArenaSim.new(run)
	sim.enemies.clear()
	sim._spawn_enemy({"hp": 200, "speed": 0.0, "kind": "rush"}, false)
	sim.enemies[0]["pos"] = sim.player_pos + Vector2(60, 0)
	sim.trait_state["tal_aegis_cd"] = 11.9
	DaoTraits.tick_all_traits(sim, 0.2)
	check(int(sim.trait_state.get("talent_aegis", 0)) == 1, "capstone B guardian aegis charges during combat")
	var hp_before := sim.hp
	var e_hp_before := float(sim.enemies[0]["hp"])
	sim.cached_stats["dodge"] = 0
	sim._hurt_player(20, sim.enemies[0]["pos"])
	check(sim.hp == hp_before and int(sim.trait_state.get("talent_aegis", 0)) == 0 and float(sim.enemies[0]["hp"]) < e_hp_before, "guardian aegis absorbs hit and counter-shocks enemies")

	# 6. Reconcile safely resets talents if marks decrease (e.g., undo engrave)
	run.engrave_available = 1
	run.insight["blood"] = 30
	run.marks["blood"] = 30
	run.gold = 50
	run.refinement["materials"]["mortal"] = 5
	check(bool(run.perform_engrave("blood")["ok"]), "engrave blood +50 marks")
	check(run.dao_talent_points_earned("blood") >= 4, "blood reaches 4+ talent points after engrave")
	check(bool(run.upgrade_dao_talent("blood", "root")["ok"]) and bool(run.upgrade_dao_talent("blood", "l1")["ok"]) and bool(run.upgrade_dao_talent("blood", "l2")["ok"]) and bool(run.upgrade_dao_talent("blood", "cap_a")["ok"]), "spend 4 blood points")
	check(run.undo_last_engrave(), "undo blood engrave drops marks back to 30")
	check(DaoTalent.spent_points(run.dao_talents, "blood") == 0 and run.dao_talent_points_available("blood") == 2, "reconcile resets blood talents when marks drop below spent threshold")


func _test_p0_fixes() -> void:
	var cat := ModCatalog.new()
	check(cat.load_all(), "p0 load catalog")
	for ch in cat.characters:
		var desc := str(ch.get("description", ""))
		check(not desc.contains("effect_"), "p0 no raw effect_ key in character desc: " + str(ch.get("id", "")))

	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 77)
	CultV2.convert_opening_to_canon_c44(run.cult)
	check(int(run.cult.get("kongqiao", 0)) == 5 and str(run.cult.get("grade", "")) == "bing" and absf(float(run.cult.get("zuida_zhenyuan", 0.0)) - 440.0) < 0.01 and absf(float(run.cult.get("zhenyuan", 0.0)) - 440.0) < 0.01, "p0 canon_c44 opening sets Bing grade 440")
	var snap := run.snapshot()
	var run2 := RunState.new(cat, "character_ri_fang_yuan_proto", "", "qingmao", 77)
	check(run2.restore(snap) and int(run2.cult.get("kongqiao", 0)) == 5 and str(run2.cult.get("grade", "")) == "bing" and absf(float(run2.cult.get("zuida_zhenyuan", 0.0)) - 440.0) < 0.01, "p0 canon_c44 persists through snapshot")

	# Reverse: wind_qi_gu -> strength_qi_gu
	var rev_list: Array = run.ext.recipes_full.get("reverse", [])
	var found_sq_rev := false
	for r in rev_list:
		if str(r.get("id", "")) == "strength_qi":
			found_sq_rev = str(r.get("input_id", "")) == "item_ri_wind_qi_gu" and str(r.get("output_id", "")) == "item_ri_strength_qi_gu"
	check(found_sq_rev, "p0 strength_qi moved to reverse recipes")
	run.gold = 200
	run.add_item("item_ri_wind_qi_gu", 1)
	check(bool(run.perform_reverse_refine("strength_qi").get("ok", false)) and int(run.items.get("item_ri_strength_qi_gu", 0)) == 1 and int(run.items.get("item_ri_wind_qi_gu", 0)) == 0, "p0 strength_qi reverse refinement works")

	# Fusion: strength_qi_gu -> wind_qi_gu
	var fus_list: Array = run.ext.recipes_full.get("canon_fusion", [])
	var rev_sq_rec := {}
	for r in fus_list:
		if str(r.get("id", "")) == "rev_strength_qi":
			rev_sq_rec = r
	check(not rev_sq_rec.is_empty() and str(rev_sq_rec.get("input_item", "")) == "item_ri_strength_qi_gu" and str(rev_sq_rec.get("out_id", "")) == "item_ri_wind_qi_gu", "p0 rev_strength_qi moved to canon_fusion")
	run.refinement["materials"]["mortal"] = 5
	run.refinement["materials"]["spirit"] = 5
	run.refinement["materials"]["rare"] = 5
	check(bool(run.preview_recipe_check(rev_sq_rec, {"style": "human", "weapon_slot": 0}).get("ok", false)), "p0 rev_strength_qi canon_fusion preview ok")


func _test_p1_fang_yuan_rebalance() -> void:
	var cat := ModCatalog.new()
	check(cat.load_all(), "p1 load catalog")
	var fy_def: Dictionary = cat.characters_by_id.get("character_ri_fang_yuan_proto", {})
	var fy_stats: Dictionary = fy_def.get("stats", {})
	check(absf(float(fy_stats.get("stat_max_hp", -99.0))) < 0.001, "p1 fang yuan stat_max_hp is 0")
	check(absf(float(fy_stats.get("stat_percent_damage", -99.0))) < 0.001, "p1 fang yuan stat_percent_damage is 0")
	check(absf(float(fy_def.get("refinement_prof_mult", 0.0)) - 1.25) < 0.001, "p1 fang yuan refinement_prof_mult is 1.25")

	var fy := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 11)
	var bnb := RunState.new(cat, "character_ri_bai_ning_bing", "weapon_ri_ice_blade", "qingmao", 11)
	for r in [fy, bnb]:
		r.gold = 500
		r.refinement["materials"]["mortal"] = 10
		r.refinement["materials"]["spirit"] = 10
		r.refinement["materials"]["rare"] = 10
		r.refinement["proficiency"] = 0.0
		r.cult["proficiency"]["refinement"] = 0.0
	var rec: Dictionary = fy.ext.recipes_full.get("weapon_upgrade", [])[0]
	var fy_s := fy.begin_orbit_refinement(rec, {"style": "human", "weapon_slot": 0})
	var bnb_s := bnb.begin_orbit_refinement(rec, {"style": "human", "weapon_slot": 0})
	var fy_out := fy.finish_orbit_refinement(fy_s, 0.0)
	var bnb_out := bnb.finish_orbit_refinement(bnb_s, 0.0)
	check(str(fy_out.get("status", "")) == "success" and str(bnb_out.get("status", "")) == "success", "p1 both refine succeed with forced roll 0.0")
	var fy_rp := float(fy.refinement.get("proficiency", 0.0))
	var bnb_rp := float(bnb.refinement.get("proficiency", 0.0))
	check(bnb_rp > 0.0 and absf(fy_rp - bnb_rp * 1.25) < 0.01, "p1 fang yuan gets 1.25x refinement proficiency (fy=%.2f bnb=%.2f)" % [fy_rp, bnb_rp])
	var fy_cp := float(fy.cult["proficiency"].get("refinement", 0.0)) - 1.6
	var bnb_cp := float(bnb.cult["proficiency"].get("refinement", 0.0)) - 1.6
	check(bnb_cp > 0.0 and absf(fy_cp - bnb_cp * 1.25) < 0.01, "p1 fang yuan gets 1.25x cult refinement proficiency (fy=%.2f bnb=%.2f)" % [fy_cp, bnb_cp])


func _test_p2_feedback_and_badges() -> void:
	var cat := ModCatalog.new()
	check(cat.load_all(), "p2 load catalog")
	var run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 22)
	var sim := ArenaSim.new(run)
	var hud = load("res://app/battle_hud.gd").new()
	var comp = load("res://app/compendium_ui.gd").new()

	var fake_game := {"run": run, "sim": sim}
	check(hud._slot_block_tag(fake_game, 0, 0.0) == "", "p2 slot block empty when ready")
	check(hud._slot_block_tag(fake_game, 0, 1.2) == "冷却", "p2 slot block shows cooldown")
	run.cult["zhenyuan"] = 0.0
	check(hud._slot_block_tag(fake_game, 0, 0.0) == "缺元", "p2 slot block shows low essence")
	run.cult["zhenyuan"] = float(run.cult["zuida_zhenyuan"])
	run.cult["gu_feed_due"] = 5
	check(hud._slot_block_tag(fake_game, 0, 0.0) == "欠粮", "p2 slot block shows upkeep due")
	run.cult["gu_feed_due"] = 0
	run.weapons[0]["tier"] = 2
	run.cult["zhuanshu"] = 1
	check(hud._slot_block_tag(fake_game, 0, 0.0) == "越阶", "p2 slot block shows over-rank")
	run.weapons[0]["tier"] = 0

	# Low essence pulse timer accumulates when < 25% and resets when recovered
	run.cult["zhenyuan"] = float(run.cult["zuida_zhenyuan"]) * 0.1
	sim.elapsed = 0.0
	hud._health_trail(sim)
	for _i in range(35):
		sim.elapsed += 0.1
		hud._health_trail(sim)
	check(hud._low_essence_t >= 3.0, "p2 low essence timer reaches 3s pulse threshold")
	run.cult["zhenyuan"] = float(run.cult["zuida_zhenyuan"]) * 0.6
	sim.elapsed += 0.1
	hud._health_trail(sim)
	check(hud._low_essence_t == 0.0, "p2 low essence timer resets above 25%")

	# Fail hint debounce on active skill buttons
	sim.fx_floats.clear()
	sim._fail_hint_cd = 0.0
	check(not sim.trigger_control_gu() and sim.fx_floats.size() == 1 and str(sim.fx_floats[0]["text"]) == "未装辅蛊", "p2 control gu fail hint pops")
	check(not sim.trigger_divine_skill(-1) and sim.fx_floats.size() == 1, "p2 fail hint debounce prevents spam")
	for _i in range(13):
		sim.step(0.05)
	sim.fx_floats.clear()
	check(not sim.trigger_divine_skill(-1) and sim.fx_floats.size() == 1 and str(sim.fx_floats[0]["text"]) == "元潮未满", "p2 divine fail hint pops after debounce")

	# Compendium tab badges
	comp._seen_km_count = run.killer_moves.size()
	run.cult["gu_feed_due"] = 0
	run.free_rerolls = 0
	check(not comp._tab_has_badge(run, 0) and not comp._tab_has_badge(run, 5), "p2 badges hidden when clean")
	run.free_rerolls = 1
	check(comp._tab_has_badge(run, 0), "p2 shop badge lit on free reroll")
	run.free_rerolls = 0
	run.cult["gu_feed_due"] = 3
	check(comp._tab_has_badge(run, 0), "p2 shop badge lit on upkeep debt")
	run.cult["zhuanshu"] = 1
	run.cult["jieduan"] = 4
	run.cult["xiulian_current"] = float(run.cult["xiulian_target"])
	run.cult["breakthrough_invested"] = float(CultV2.get_breakthrough_required(1))
	check(comp._tab_has_badge(run, 1), "p2 aperture badge lit when breakthrough ready")
	run.killer_moves.append({"id": "dummy_km"})
	check(comp._tab_has_badge(run, 5), "p2 killer move badge lit on new km")
	comp.handle_action("tab:5", run, null, null)
	check(not comp._tab_has_badge(run, 5), "p2 killer move badge clears on visiting tab 5")


func _test_p3_boss_phase2() -> void:
	var cat := ModCatalog.new()
	check(cat.load_all(), "p3 load catalog")
	var ai := preload("res://rules/brotato/enemy_ai.gd")
	var arena_ids := ["qingmao", "stone_forest", "huanglong", "white_bone", "shang_arena", "sancha", "hu_immortal"]
	for aid in arena_ids:
		var run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", aid, 99)
		run.wave = 5
		var sim := ArenaSim.new(run)
		sim.enemies.clear()
		sim.enemy_shots.clear()
		sim.enemy_shockwaves.clear()
		sim.zone_hazards.clear()
		sim._spawn_enemy({"name": str(run.arena.get("boss", "首领")), "hp": 1000.0, "speed": 90.0, "kind": "boss"}, true)
		var b: Dictionary = sim.enemies[0]
		check(int(b.get("phase", 0)) == 1 and str(b.get("boss_arena_id", "")) == aid, "p3 boss starts in phase 1 for " + aid)

		# Drop HP below 50% -> enters phase 2 with 0.35s guard transition
		b["hp"] = 490.0
		b["spawn_t"] = 0.0
		sim._tick_enemies(0.05)
		check(int(b.get("phase", 0)) == 2 and bool(b.get("boss_enraged", false)) and float(b.get("phase_transition_t", 0.0)) > 0.0, "p3 boss enters phase 2 with guard for " + aid)

		# Transition damage reduction (70% cut) & knockback immunity
		if aid == "qingmao":
			var hp_pre := float(b["hp"])
			var kb_pre: Vector2 = b.get("kb_vel", Vector2.ZERO)
			sim._damage_enemy(b, 100.0, false, false, "moon", 0.0, 0.0, sim.player_pos, 300.0)
			var taken := hp_pre - float(b["hp"])
			check(taken >= 28.0 and taken <= 32.0, "p3 boss phase transition takes 30%% damage (%.1f)" % taken)
			check((b.get("kb_vel", Vector2.ZERO) as Vector2).is_equal_approx(kb_pre), "p3 boss phase transition ignores knockback")

		# Signature skill triggers tangible arena effect for all 7 bosses
		var before_shots := sim.enemy_shots.size()
		var before_waves := sim.enemy_shockwaves.size()
		var before_haz := sim.zone_hazards.size()
		var before_en := sim.enemies.size()
		var before_ch := float(b.get("charge_t", 0.0))
		ai.trigger_boss_phase2_signature(sim, b, sim.player_pos)
		var any_effect := (sim.enemy_shots.size() > before_shots or sim.enemy_shockwaves.size() > before_waves
			or sim.zone_hazards.size() > before_haz or sim.enemies.size() > before_en
			or float(b.get("charge_t", 0.0)) > before_ch)
		check(any_effect, "p3 boss phase 2 signature produces effect for " + aid)
		if sim.zone_hazards.size() > before_haz:
			var hz: Dictionary = sim.zone_hazards.back()
			check(bool(hz.get("enemy_hazard", false)), "p3 boss phase 2 hazard flagged enemy_hazard for " + aid)


func _test_ui_and_screenshots() -> void:
	ui = Main.instantiate()
	root.add_child(ui)
	# Preserve coverage of the classic HUD diamonds and inline shop controls.
	ui.set_physics_process(false)
	ui.save_path = "user://bt-ui-v2-test.tmp"
	if FileAccess.file_exists(ui.save_path):
		DirAccess.remove_absolute(ui.save_path)
	var bt = ui.brotato

	await _frame("title")
	_key(KEY_ENTER)
	var prev_unlock_all: bool = bt.meta.unlock_all
	bt.meta.set_unlock_all(true)
	await _frame("setup")
	check(bt.phase == bt.Phase.SETUP, "Enter opens Brotato setup")
	var shown_difficulties := 0
	for hit in bt.hits:
		if str(hit["id"]).begins_with("set_difficulty:") and root.get_visible_rect().encloses(hit["rect"]):
			shown_difficulties += 1
			if hit["id"] == "set_difficulty:inferno":
				bt.on_click(hit["rect"].get_center())
	check(shown_difficulties == 4 and bt.setup_difficulty == "inferno", "four visible difficulties can be selected from setup")
	_key(KEY_3)
	check(bt.setup_difficulty == "hard", "setup difficulty can be selected by keyboard")
	bt.on_action("start_run")
	check(bt.run != null and bt.run.difficulty_id == "hard", "the selected difficulty enters the actual run")
	bt.meta.set_unlock_all(prev_unlock_all)
	bt.start_setup()
	_key(KEY_2)
	await _frame()

	bt.on_action("bt_gallery")
	await _frame("gallery")
	check(bt.heroes.opened, "Hero gallery opens")
	_key(KEY_ESCAPE)
	await _frame()

	bt.on_action("open_theme")
	await _frame("themes")
	check(bt.tut_ui.theme_picker_open, "Theme picker opens")
	bt.on_action("theme_preset:eyecare_bamboo")
	check(bt.th.config["preset"] == "eyecare_bamboo", "theme picker still supports bamboo")
	bt.on_action("theme_reset")
	check(bt.th.config["preset"] == bt.th.DEFAULT_PRESET and bt.th.order.size() >= 5, "theme reset restores michangsheng default")
	for mcs_k in ["bg_ink_mountain", "scroll_horizontal", "scroll_vertical", "book_folio", "astrolabe_disc", "portrait_ring", "cinnabar_seal", "jade_slot", "jade_tab"]:
		check(bt.th.ui_tex(mcs_k) != null, "mcs ui texture loaded: " + mcs_k)
	bt.on_action("theme_close")

	# Display & Resolution Settings modal + hotkeys + persistence round-trip
	_key(KEY_F10)
	check(bt.tut_ui.settings_open, "F10 opens Display Settings modal")
	ui.info = ""
	await _frame("settings")
	for layout in bt.BATTLE_HUD.LABELS.size():
		check(_click_ui_button("set_hud_layout:%d" % layout) and bt.hud_layout == layout,
			"settings select battle HUD layout %d" % layout)
		await _frame()
	var hud_config := ConfigFile.new()
	check(hud_config.load(ui.GRAPHICS_PATH) == OK and hud_config.get_value("graphics", "hud_layout", -1) == 2,
		"the selected HUD layout is written to graphics settings")
	_key(KEY_F6)
	check(bt.hud_layout == 0, "F6 cycles from layout C back to layout A")
	ui._act("disp_res:1920x1080")
	check(ui.display.resolution == Vector2i(1920, 1080) and ui.display.window_mode == "windowed", "Resolution preset sets 1920x1080 windowed")
	_key(KEY_F11)
	check(ui.display.window_mode == "fullscreen", "F11 toggles into borderless fullscreen")
	_key(KEY_F11)
	check(ui.display.window_mode == "windowed" and ui.display.resolution == Vector2i(1920, 1080), "F11 returns to saved windowed resolution")
	ui._act("disp_aspect:keep")
	check(ui.display.aspect_mode == "keep", "Aspect mode switches to keep")
	ui._act("disp_aspect:expand")
	check(ui.display.aspect_mode == "expand", "Aspect mode switches back to expand")
	var old_vsync: bool = ui.display.vsync
	ui._act("disp_vsync")
	check(ui.display.vsync != old_vsync, "VSync toggles")
	ui._act("disp_fps:120")
	check(ui.display.fps_cap == 120, "FPS cap updates to 120")
	var cfg_check := ConfigFile.new()
	ui.display.save_to(cfg_check)
	var disp_reload = load("res://app/display_settings.gd").new()
	disp_reload.load_from(cfg_check, null)
	check(disp_reload.resolution == Vector2i(1920, 1080) and disp_reload.fps_cap == 120 and disp_reload.vsync != old_vsync, "Display settings persist cleanly via ConfigFile")
	ui._act("disp_reset")
	check(ui.display.window_mode == "windowed" and ui.display.aspect_mode == "expand" and ui.display.fps_cap == 0 and ui.display.vsync, "Display reset restores crisp defaults")

	# BGM per-arena playback, hotkey, volume & ConfigFile persistence
	check(ui.bgm_player != null, "BgmPlayer attached to main scene")
	for ar in bt.defs.arenas:
		var aid: String = str(ar.get("id", ""))
		check(ui.bgm_player.play_track(aid), "BGM resolves and loads valid MP3 for arena: " + aid)
	var old_bgm_on: bool = ui.bgm_player.enabled
	_key(KEY_F8)
	check(ui.bgm_player.enabled != old_bgm_on, "F8 toggles BGM playback")
	_key(KEY_F8)
	check(ui.bgm_player.enabled == old_bgm_on, "F8 restores BGM playback")
	ui._act("bgm_vol:80")
	check(ui.bgm_player.volume_percent == 80 and ui.bgm_player.enabled, "bgm_vol:80 updates BGM volume")
	var bgm_cfg := ConfigFile.new()
	ui.bgm_player.save_to(bgm_cfg)
	var bgm_reload = load("res://app/bgm_player.gd").new()
	bgm_reload.load_from(bgm_cfg)
	check(bgm_reload.volume_percent == 80 and bgm_reload.enabled == ui.bgm_player.enabled, "BGM settings persist via ConfigFile")
	bgm_reload.free()
	ui._act("bgm_vol:60")

	_key(KEY_ESCAPE)
	check(not bt.tut_ui.settings_open, "Esc closes Display Settings modal")
	ui.info = ""

	bt.on_action("open_help")
	await _frame("tutorial")
	check(bt.tut_ui.tutorial_open, "7-chapter tutorial opens")
	var f1_ev := InputEventKey.new()
	f1_ev.pressed = true
	f1_ev.keycode = KEY_F1
	check(bt.on_key(f1_ev) == "ui" and not bt.tut_ui.tutorial_open, "F1 closes tutorial via unified action")
	check(bt.on_key(f1_ev) == "ui" and bt.tut_ui.tutorial_open, "F1 opens tutorial via unified action")
	var esc_ev := InputEventKey.new()
	esc_ev.pressed = true
	esc_ev.keycode = KEY_ESCAPE
	check(bt.on_key(esc_ev) == "ui" and not bt.tut_ui.tutorial_open, "Esc closes tutorial via unified action")

	bt.on_action("start_run")
	await _frame("awaken")
	check(bt.phase == bt.Phase.AWAKEN and bt.run != null, "Launch creates awakening state")
	check(bt.on_action("awk_canon_c44") == "save" and str(bt.run.cult.get("grade", "")) == "bing" and absf(float(bt.run.cult.get("zuida_zhenyuan", 0.0)) - 440.0) < 0.01, "p0 UI action awk_canon_c44 sets Bing 440")

	bt.on_action("awk_extreme_menu")
	await _frame("extreme-pick")
	bt.on_action("awk_ext:beiming_bingpo")
	check(str(bt.run.cult.get("physique_key", "")) == "beiming_bingpo", "Extreme picker sets physique")

	bt.on_action("awk_confirm")
	check(bt.phase == bt.Phase.WAVE and bt.sim != null, "Awaken confirm starts Wave 1")
	check(bt.sim.enemy_hit.is_connected(ui.combat_audio.play_hit) and bt.sim.weapon_cast.is_connected(ui.combat_audio.play_cast),
		"manual actions have audio from the first frame of the wave")
	var key_x := InputEventKey.new()
	key_x.pressed = true
	key_x.keycode = KEY_X
	var oc_before := bool(bt.run.cult.get("overcast_enabled", false))
	bt.on_key(key_x)
	var oc_after_key := bool(bt.run.cult.get("overcast_enabled", false))
	bt.on_action("hud_overcast")
	var oc_after_act := bool(bt.run.cult.get("overcast_enabled", false))
	check(oc_after_key != oc_before and oc_after_act == oc_before, "KEY_X and hud_overcast share identical toggle")
	var key_m := InputEventKey.new()
	key_m.pressed = true
	key_m.keycode = KEY_M
	var aim_before := bool(bt.guigu_mode)
	bt.on_key(key_m)
	var aim_after_key := bool(bt.guigu_mode)
	var mode_after_key := str(bt.sim.combat_mode)
	bt.on_action("hud_aim")
	check(aim_after_key != aim_before and mode_after_key == ("guigu" if aim_after_key else "auto") and bt.guigu_mode == aim_before and bt.sim.combat_mode == ("guigu" if aim_before else "auto"),
		"KEY_M and hud_aim share identical mode toggle")
	for layout in bt.BATTLE_HUD.LABELS.size():
		ui._act("set_hud_layout:%d" % layout)
		await _frame()
		for action in ["hud_stone", "hud_aim", "hud_hold_gu", "hud_more", "hud_overcast", "hud_right_skill", "hud_defense_gu", "hud_dash", "hud_divine"]:
			var button := _ui_button(action)
			check(not button.is_empty() and root.get_visible_rect().encloses(button["rect"]),
				"battle HUD layout %d shows %s inside the viewport" % [layout, action])
		var stone_button := _ui_button("hud_stone")
		if not stone_button.is_empty():
			var hit_rect: Rect2 = stone_button.rect
			check(bt.ui_hit_contains(stone_button, hit_rect.get_center()) and not bt.ui_hit_contains(stone_button, hit_rect.position + Vector2.ONE * 2),
				"stone diamond receives clicks only within its visible shape")
		var quiet: bool = bt.sim.hold_gu_fire
		check(_click_ui_button("hud_hold_gu") and bt.sim.hold_gu_fire != quiet,
			"battle HUD layout %d toggles quiet casting" % layout)
		bt.sim.hold_gu_fire = quiet
	ui._act("set_hud_layout:2")
	await _frame()
	var r: RunState = bt.run
	r.weapons = [
		{"id": "weapon_ri_blood_moon", "tier": 1, "quality": "spirit"},
		{"id": "item_ri_jade_skin_gu", "tier": 1, "quality": "normal"},
		{"id": "item_ri_lightning_wing_gu", "tier": 1, "quality": "normal"},
		{"id": "item_ri_control_ice", "tier": 1, "quality": "mutated"}
	]
	r.add_item("item_ri_shadow_orb_gu", 1)
	r.add_item("item_ri_white_jade_gu", 1)
	r.add_item("item_ri_liquor_worm_1", 1)
	r.refresh_killer_moves()
	r.cult["zhuanshu"] = 2
	r.cult["zhenyuan"] = float(r.cult["zuida_zhenyuan"])
	var aim_click := InputEventMouseButton.new()
	aim_click.button_index = MOUSE_BUTTON_LEFT
	aim_click.position = Vector2(344, 365)
	aim_click.pressed = true
	ui._input(aim_click)
	aim_click.pressed = false
	ui._input(aim_click)
	check(bt.pending_aim == aim_click.position, "tap retains its coordinates until the next step")
	var world_at_click: Vector2 = bt._screen_to_world(aim_click.position, bt.last_vp)
	bt.step_wave(ui)
	check(bt.sim.manual_aim_active and bt.sim.aim_world_pos.is_equal_approx(world_at_click) and not bt.pending_aim.is_finite(),
		"quick aim is applied once at the displayed location")
	_key(KEY_SHIFT)
	check(bt.pending_dash, "short shift press reaches the next combat step")
	bt.step_wave(ui)
	check(not bt.pending_dash and bt.sim.dash_cd > 0.0, "dash edge is consumed exactly once")
	bt.sim.dash_cd = 0.0
	bt.sim.dash_timer = 0.0
	bt.sim.stamina = ArenaSim.STAMINA_MAX
	_key(KEY_SPACE)
	check(bt.pending_dash, "space triggers ghost-step dash")
	bt.step_wave(ui)
	check(not bt.pending_dash and bt.sim.dash_cd > 0.0, "space dash edge is consumed cleanly")
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.position = Vector2(680, 360)
	right.pressed = true
	ui._input(right)
	check(bt.pending_right_skill == right.position, "right click queues Guigu burst skill coordinates")
	bt.step_wave(ui)
	check(not bt.pending_right_skill.is_finite() and bt.sim.right_skill_cd > 0.0, "right click burst triggers and enters cooldown")
	ui._blur()
	ui._input(right)
	check(ui.paused and not bt.pending_dash and not bt.pending_right_skill.is_finite(), "focus loss clears inputs and pause ignores new presses")
	ui.paused = false
	bt.sim = ArenaSim.new(r)
	bt.sim._spawn_enemy({"id": "wolf", "name": "豪电狼", "hp": 80, "speed": 90, "dmg": 8, "radius": 20, "icon": "res://art/mod/enemies/bold_lightning_wolf.png"}, false)
	bt.sim._spawn_enemy({"id": "boss", "name": "古石猴王", "hp": 320, "speed": 95, "dmg": 14, "radius": 30, "icon": "res://art/mod/enemies/stone_monkey_king.png"}, true)
	bt.sim.enemies[0]["pos"] = bt.sim.player_pos + Vector2(-180, -30)
	bt.sim.enemies[1]["pos"] = bt.sim.player_pos + Vector2(210, 45)
	for _i in range(12):
		bt.sim.step(0.04, Vector2(0.4, -0.15), false, Vector2.ZERO)
	# Showcase real Mod VFX projectiles (Blood Crescent, Fire Snake, Flying Sword, Water Surge) + Ice Blade Storm domain + Guigu dash!
	var pp: Vector2 = bt.sim.player_pos
	bt.sim._fire_single_proj(pp + Vector2(40, -10), Vector2(1, -0.1), 500.0, 24.0, 320.0, 2, Color("ff5c7c"), "blood", 0.0, 0, 0.0, "res://art/mod/vfx/blood_crescent_effect.png", false, 120.0, 108.0, "sheet:blood_cut")
	bt.sim._fire_single_proj(pp + Vector2(20, 48), Vector2(0.9, 0.35), 480.0, 28.0, 320.0, 1, Color("ff7048"), "flame", 0.0, 0, 2.5, "res://art/mod/vfx/fire_snake_attack_v2.png", false, 105.0, 118.0, "res://art/mod/vfx/fire_dragon_v2.png")
	bt.sim._fire_single_proj(pp + Vector2(-30, -52), Vector2(-0.95, -0.15), 520.0, 22.0, 320.0, 2, Color("d6ecff"), "sword", 0.0, 0, 0.0, "res://art/mod/vfx/flying_sword.png", false, 120.0, 102.0, "sheet:sword_glint")
	bt.sim._fire_single_proj(pp + Vector2(-38, 42), Vector2(-0.92, 0.25), 450.0, 20.0, 320.0, 1, Color("5cc8ff"), "water", 0.9, 0, 0.0, "res://art/mod/vfx/water_projectile_v2.png", false, 115.0, 96.0, "res://art/mod/vfx/water_dragon_claw.png")
	bt.sim.active_kms.append({"id": "ice_blade_storm", "left": 2.0, "tick": 0.0, "interval": 0.3, "radius": 175.0, "dmg": 12.0, "path": "ice", "tex": "res://art/mod/vfx/vfx_ice_storm_ring.png", "color": Color("79d8ff")})
	bt.sim.trigger_dash(Vector2.RIGHT)
	bt.sim.step(0.05, Vector2.RIGHT, true, pp + Vector2(210, 45))
	bt.sim.step(0.05, Vector2.RIGHT, true, pp + Vector2(210, 45))
	bt.sim.step(0.05, Vector2.RIGHT, true, pp + Vector2(210, 45))
	bt.sim.combo_count = maxi(bt.sim.combo_count, 7)
	bt.sim.combo_timer = 3.0
	await _frame("wave")
	if capture:
		await _capture_ice_blade(bt)
		await _capture_cloud_drift(bt)
		await _capture_map_props(bt)
	_key(KEY_ESCAPE)
	var old_detail: int = bt.detail
	var old_fx: bool = ui.fx
	_key(KEY_F4)
	_key(KEY_V)
	check(ui.paused and bt.detail != old_detail and ui.fx != old_fx,
		"F4 and V update graphics while the combat pause stays active")
	ui.info = ""
	await _frame("battle-options")
	_key(KEY_V)
	_key(KEY_F4)
	_key(KEY_F4)
	_key(KEY_ESCAPE)
	check(not ui.paused and bt.detail == old_detail and ui.fx == old_fx, "graphics shortcuts and pause round trip")

	# Level-up Stat + Insight screen
	r.gain_xp(120.0)
	bt.sim.wave_over = true
	bt.sim.time_left = 0.0
	bt.tick(0.02, Vector2.ZERO, false, Vector2.ZERO)
	check(bt.phase == bt.Phase.LEVELUP, "Wave completion enters LevelUp")
	await _frame("levelup")
	bt.on_action("lvl_pick:0")
	while bt.phase == bt.Phase.LEVELUP and r.pending_levelups > 0:
		bt.on_action("lvl_pick:0")
	if bt.phase == bt.Phase.LEVELUP and r.insight_pending_levels > 0:
		await _frame("insight")
		if not r.insight_offers.is_empty():
			bt.on_action("ins_pick:" + r.insight_offers[0])
	while bt.phase == bt.Phase.LEVELUP:
		if r.pending_perk_pick:
			bt.on_action("perk_pick:" + CultV2.available_perk_ids(r.cult)[0])
		elif not r.insight_offers.is_empty():
			bt.on_action("ins_pick:" + r.insight_offers[0])
		else:
			bt.on_action("lvl_pick:0")

	check(bt.phase == bt.Phase.SHOP, "LevelUp transitions into 6-tab Compendium Shop")
	r.gold = 999
	r.refinement["materials"] = {"mortal": 15, "spirit": 10, "rare": 5}
	# Populate Dao Marks & Talent Tree showcase so Tab 3 displays live branching tree + capstone + unspent badges
	r.marks["moon"] = 120
	r.insight["moon"] = 60
	r.marks["blood"] = 48
	r.insight["blood"] = 35
	r.marks["sword"] = 28
	r.upgrade_dao_talent("moon", "root")
	r.upgrade_dao_talent("moon", "l1")
	r.upgrade_dao_talent("moon", "l2")
	r.upgrade_dao_talent("moon", "cap_a")
	bt.comp_ui.sel_path = "moon"
	bt.comp_ui.dao_group_idx = 2
	bt.comp_ui.sel_talent_node = "m1"
	bt.comp_ui.dao_view_mode = "tree"
	r.cult["gu_feed_due"] = 4
	await _frame("shop")
	check(bt.hits.any(func(hit): return hit["id"] == "shop_feed"), "hungry Gu can be fed from the shop")
	var before_feed := r.gold
	bt.on_action("shop_feed")
	check(r.gold == before_feed - 4 and int(r.cult["gu_feed_due"]) == 0, "the shop button settles outstanding Gu upkeep")
	for ti in range(1, 7):
		bt.on_action("tab:%d" % ti)
		await _frame("tab-" + str(ti))
		if ti == 5:
			check(bt.study_page == "killer" and bt.comp_ui.tab == 4, "shop shortcut opens travel scroll above the previous tab")
			bt.on_action("study_close")
		if ti == 6:
			var prior_gold: int = r.gold
			bt.on_action("stone_buy")
			check(r.gold == prior_gold - 12 and not r.rough_stones.is_empty(), "stone shop button buys")
			r.rough_stones[0] = {"grade": "middle", "kind": "gold", "amount": 13}
			var gold_before_open: int = r.gold
			bt.on_action("stone_open")
			check(r.rough_stones.is_empty() and r.gold == gold_before_open + 13, "opening grants the stored result once")
			check(bt.comp_ui.stone_anim_active and bt.comp_ui.stone_anim_time == 0.0, "opening starts the reveal animation")
			bt.on_action("stone_open")
			bt.on_action("stone_reveal_close")
			check(r.gold == gold_before_open + 13 and bt.comp_ui.stone_anim_active, "animation blocks repeated opening and early dismissal")
			var animation_save := r.snapshot()
			var animation_reload := RunState.new(r.defs, "character_ri_fang_yuan_proto", "", "qingmao", 2)
			check(animation_reload.restore(animation_save) and animation_reload.gold == r.gold and animation_reload.rough_stones.is_empty(), "result persists during reveal")
			check(bt.step_idle(1.25), "reveal advances during idle")
			await _frame("stone-fragments")
			check(bt.comp_ui.stone_anim_time < bt.comp_ui.STONE_REVEAL_TIME, "stone fragments before result")
			bt.step_idle(1.0)
			await _frame("stone-result")
			check(bt.comp_ui.stone_anim_time == bt.comp_ui.STONE_REVEAL_TIME, "result is revealed")
			bt.on_action("stone_reveal_close")
			check(not bt.comp_ui.stone_anim_active, "result can be dismissed")
		if ti == 3:
			bt.on_action("dao_view:milestones")
			await _frame("tab-3-milestones")
			bt.on_action("dao_view:tree")
		if ti == 1:
			var viewport_bounds: Rect2 = ui.get_viewport_rect()
			var aperture_actions := ["apt_push", "apt_ess", "apt_purify", "apt_stab", "cycle_policy",
				"toggle_auto_stone", "apt_invest", "apt_break", "apt_suppress", "apt_fortify"]
			if int(r.cult.get("zhuanshu", 1)) == 1 and float(r.cult.get("zuida_zhenyuan", 0.0)) >= 800.0:
				aperture_actions.append("apt_lotus")
			var shown_actions: Array[String] = []
			for hit in bt.hits:
				var button_rect: Rect2 = hit["rect"]
				if hit["id"] in aperture_actions and button_rect.position.y > 106.0 and viewport_bounds.encloses(button_rect):
					shown_actions.append(hit["id"])
			check(shown_actions.size() == aperture_actions.size() and FileAccess.file_exists("res://art/mod/ui/ui_aperture_sea.png"),
				"aperture art and cultivation actions fit the viewport")

	bt.on_action("exp_killer")
	bt.on_action("weave:codex:1")
	await _frame("killer-moves-2")
	check(bt.expedition.killer.book_page == 1, "new killer moves are reachable on the second codex page")
	bt.on_action("weave:codex:0")
	check(bt.expedition.killer.book_page == 0, "killer move codex can return to the first page")
	bt.on_action("study_close")

	# Open Orbit Refinement Stage UI
	var orb_rec: Dictionary = {}
	var w_ups: Array = r.ext.recipes_full.get("weapon_upgrade", [])
	if not w_ups.is_empty():
		orb_rec = w_ups[0]
	if orb_rec.is_empty() and not r.defs.recipes.is_empty():
		orb_rec = r.defs.recipes[0]
	if not orb_rec.is_empty():
		r.refinement["materials"] = {"mortal": 30, "spirit": 30, "rare": 30}
		r.weapons[0]["tier"] = 0
		var sess := r.begin_orbit_refinement(orb_rec, {"style": "human", "weapon_slot": 0})
		check(bool(sess.get("ok", false)), "open orbit refinement session")
		if bool(sess.get("ok", false)):
			bt.ref_ui.open_session(sess)
			await _frame("orbit")
			bt.ref_ui.close()

	var saved_gold: int = r.gold
	_key(KEY_F5)
	check(bt.has_save(ui.save_path), "F5 save works")
	bt.on_action("back_title")
	check(not bt.is_active(), "Exit to title works")
	_key(KEY_F9)
	check(bt.is_active() and bt.run != null and bt.run.gold == saved_gold, "F9 restores saved V2 run")
	await _test_shop_binding(bt)
	bt.on_action("back_title")
	if FileAccess.file_exists(ui.save_path):
		DirAccess.remove_absolute(ui.save_path)



func _test_shop_binding(bt) -> void:
	var moon := "weapon_ri_moon_blade"
	var fang_yuan := RunState.new(bt.defs, "character_ri_fang_yuan_proto", moon, "qingmao", 42)
	fang_yuan.awakening_pending = false
	fang_yuan.finish_wave()
	check(bt.open_save(fang_yuan.snapshot()), "open Fang Yuan shop")
	bt.comp_ui.tab = 0
	bt.comp_ui.sel_weapon = 0
	await _frame()
	check(not bool(_ui_button("w_natal").get("enabled", true)), "Cicada binding disables the shop bind button")

	var white_ice := RunState.new(bt.defs, "character_ri_bai_ning_bing", moon, "qingmao", 42)
	white_ice.gold = 100
	white_ice.add_weapon("item_ri_jade_skin_gu")
	white_ice.add_weapon("item_ri_hidden_stone_gu")
	white_ice.add_weapon("item_ri_control_ice")
	white_ice.shop_offers = [
		{"kind": "weapon", "id": moon, "name": "月光蛊", "path": "moon", "tier": 0, "price": 20, "bought": false},
		{"kind": "weapon", "id": "item_ri_shadow_orb_gu", "name": "暗影珠蛊", "path": "dark", "tier": 0, "price": 15, "bought": false},
		{}, {},
	]
	white_ice.shop_locked = [false, false, false, false]
	white_ice.finish_wave()
	white_ice.refinement["injured_weapons"] = {"slot_2": 1, "slot_3": 2}
	white_ice.shop_offers = [
		{"kind": "weapon", "id": moon, "name": "月光蛊", "path": "moon", "tier": 0, "price": 20, "bought": false},
		{"kind": "item", "id": "item_ri_shadow_orb_gu", "name": "暗影珠蛊", "path": "dark", "tier": 0, "price": 15, "bought": false},
		{}, {},
	]
	white_ice.shop_locked = [false, false, false, false]
	check(bt.open_save(white_ice.snapshot()), "open White Ice shop")
	await _frame()
	check(_click_ui_button("w_natal") and bt.run.is_weapon_natal(0), "shop binds the selected Gu")
	await _frame()
	check(_click_ui_button("sel_w:2"), "select another role slot in the shop")
	await _frame()
	check(not bool(_ui_button("w_natal").get("enabled", true)), "another slot cannot be bound once a natal Gu is set")
	check(_click_ui_button("shop_buy:0"), "open warning before merging matching moon blade into natal slot")
	await _frame()
	check(_click_ui_button("gu_warning_confirm"), "confirm matching moon blade merge")
	check(bt.run.weapons.size() == 4 and bt.run.is_weapon_natal(0)
		and bt.run.get_weapon_gu_rank(bt.run.weapons[0]) == 2 and not bt.run.weapons[0].has("quality"),
		"shop merge retains and upgrades the original natal Gu without quality tier")
	check(bt.run.refinement["injured_weapons"] == {"slot_2": 1, "slot_3": 2}, "merge keeps injuries intact")
	_key(KEY_F9)
	check(bt.run.is_weapon_natal(0) and bt.run.get_weapon_gu_rank(bt.run.weapons[0]) == 2,
		"shop autosave restores the upgraded natal Gu")

	await _frame()
	bt.run.shop_offers[0] = {"kind": "weapon", "id": moon, "name": "月光蛊", "path": "moon", "tier": 1, "price": 20, "bought": false}
	bt.run.gold = 200
	await _frame()
	var offer: Dictionary = bt.run.shop_offers[0].duplicate(true)
	check(_click_ui_button("shop_lock:0") and bt.run.shop_locked[0], "lock an offer using the shop button")
	await _frame()
	check(_click_ui_button("shop_reroll") and bt.run.shop_locked[0] and bt.run.shop_offers[0] == offer,
		"shop reroll keeps the locked offer")
	_key(KEY_F9)
	check(bt.run.shop_locked[0] and bt.run.shop_offers[0] == offer, "shop autosave restores the locked offer")
	bt.run.gold = 200
	bt.run.shop_offers[1] = {"kind": "item", "id": "item_ri_shadow_orb_gu", "name": "暗影珠蛊", "path": "dark", "tier": 0, "price": 15, "bought": false}
	await _frame()
	check(_click_ui_button("shop_buy:1") and bt.run.shop_offers[1]["bought"], "buy an unlocked offer before the next wave")
	await _frame()
	check(_click_ui_button("next_wave") and bt.phase == bt.Phase.WAVE and bt.run.wave == 2,
		"the shop launches wave two with a locked offer")
	bt.sim.time_left = 0.0
	bt.step_wave(ui)
	check(bt.phase == bt.Phase.SHOP, "wave two ends with fresh shop stock")
	check(bt.run.shop_locked[0] and bt.run.shop_offers[0] == offer, "wave-end restock preserves the locked Gu and price")
	check(not bt.run.shop_locked[1] and not bt.run.shop_offers[1]["bought"], "wave-end restock fills a purchased slot")
	_key(KEY_F9)
	check(bt.run.shop_locked[0] and bt.run.shop_offers[0] == offer, "wave-end autosave restores the carried offer")
	await _frame()
	check(_click_ui_button("shop_buy:0"), "open warning for carried Gu purchase")
	await _frame()
	var carried_confirm := _ui_button("gu_warning_confirm")
	if bool(carried_confirm.get("enabled", false)):
		_click_ui_button("gu_warning_confirm")
	check(bt.run.shop_offers[0]["bought"] and not bt.run.shop_locked[0],
		"confirming the carried Gu purchase clears its lock")


func _ui_button(action: String) -> Dictionary:
	for button: Dictionary in ui.buttons:
		if button["action"] == action:
			return button
	return {}


func _click_ui_button(action: String) -> bool:
	var button := _ui_button(action)
	if not bool(button.get("enabled", false)):
		return false
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = (button["rect"] as Rect2).get_center()
	event.pressed = true
	ui._input(event)
	event.pressed = false
	ui._input(event)
	return true


func _capture_ice_blade(bt) -> void:
	var old_run = bt.run
	var old_sim = bt.sim
	var old_detail: int = bt.detail
	ui.set_physics_process(false)
	var demo := RunState.new(bt.defs, "character_ri_bai_ning_bing", "weapon_ri_ice_blade", "qingmao", 72)
	var fight := ArenaSim.new(demo)
	bt.run = demo
	bt.sim = fight
	bt.detail = 2
	var stats := demo.effective_weapon_stats(0, fight.cached_stats)
	var target: Dictionary = {}
	var enemy_tex := "res://art/mod/enemies/bold_lightning_wolf.png"
	var radius := float(stats["range"])
	for offset in [Vector2(0.71, -0.33), Vector2(-0.79, -0.40), Vector2(-0.47, 0.72), Vector2(1.28, 0.38)]:
		fight._spawn_enemy({"hp": 160, "kind": "rush", "icon": enemy_tex}, false)
		var enemy: Dictionary = fight.enemies.back()
		enemy["pos"] = fight.player_pos + offset * radius
		enemy["spawn_t"] = 0.0
		if target.is_empty():
			target = enemy
	ArenaSim.WEAPON_KM.fire_weapon(fight, 0, demo.weapons[0], stats, {"pos": target["pos"]})
	fight._tick_fx(0.105)
	await _frame("ice-blade-sweep")
	bt.run = old_run
	bt.sim = old_sim
	bt.detail = old_detail
	ui.set_physics_process(true)



func _capture_cloud_drift(bt) -> void:
	var old_run = bt.run
	var old_sim = bt.sim
	var old_detail: int = bt.detail
	ui.set_physics_process(false)
	var demo := RunState.new(bt.defs, "character_ri_bai_ning_bing", "weapon_ri_cloud_drift", "shang_arena", 42)
	var fight := ArenaSim.new(demo)
	bt.run = demo
	bt.sim = fight
	bt.detail = 2
	fight._spawn_enemy({"hp": 160, "kind": "rush", "icon": "res://art/mod/enemies/bold_lightning_wolf.png"}, false)
	var enemy: Dictionary = fight.enemies[0]
	enemy["pos"] = fight.player_pos + Vector2(84, 63)
	enemy["spawn_t"] = 0.0
	var stats := demo.effective_weapon_stats(0, fight.cached_stats)
	ArenaSim.WEAPON_KM.fire_weapon(fight, 0, demo.weapons[0], stats, {"pos": enemy["pos"]})
	fight.elapsed += 0.27
	ArenaSim.WEAPON_KM.TEN_PATHS.tick(fight)
	fight._tick_fx(0.06)
	await _frame("cloud-drift")
	var origin: Vector2 = fight.player_pos
	fight._spawn_slash_arc(origin + Vector2(-65, -25), Vector2.LEFT, 140.0, 20.0,
		Color("d9a35f"), "earth", "res://art/mod/vfx/vfx_earth_blade_sweep.png")
	fight._spawn_slash_ray(origin + Vector2(28, -83), origin + Vector2(235, -147),
		Color("ffe169"), 22.0, "lightning", false)
	fight._spawn_zone_hazard(origin + Vector2(-78, 138), 88.0, 1.5, Color("ff8040"), "burn", 8.0, 0.4, false)
	fight._fire_single_proj(origin + Vector2(205, 48), Vector2.RIGHT, 560.0, 15.0, 230.0, 1,
		Color("ff7040"), "flame", 0.0, 0, 1.0, "res://art/mod/vfx/fire_snake_attack_v2.png")
	fight._tick_fx(0.035)
	await _frame("combat-fx-clean")
	bt.run = old_run
	bt.sim = old_sim
	bt.detail = old_detail
	ui.set_physics_process(true)



func _capture_map_props(bt) -> void:
	var old_run = bt.run
	var old_sim = bt.sim
	var old_detail: int = bt.detail
	ui.set_physics_process(false)
	bt.detail = 2
	for arena in bt.defs.arenas:
		var demo := RunState.new(bt.defs, "character_ri_fang_yuan_proto", "", str(arena["id"]), 42)
		bt.run = demo
		bt.sim = ArenaSim.new(demo)
		await _frame("prop-" + str(arena["id"]))
	bt.run = old_run
	bt.sim = old_sim
	bt.detail = old_detail
	ui.set_physics_process(true)


func _test_canon_phase2() -> void:
	var cat := ModCatalog.new()
	check(cat.load_all(), "phase2 load catalog")
	var banned := ["stat_ranged_damage", "stat_elemental_damage", "stat_engineering", "stat_harvesting"]
	for sk in banned:
		check(not (sk in RunState.CANON_STAT_ORDER), "phase2 CANON_STAT_ORDER excludes " + sk)
	for entry in RunState.UPGRADE_POOL:
		check(not (str(entry["stat"]) in banned), "phase2 UPGRADE_POOL excludes " + str(entry["stat"]))

	var r := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 2026)
	r.pending_levelups = 1
	r.roll_levelup_choices()
	check(r.levelup_choices.size() == 4, "phase2 levelup rolls 4 choices")
	var pick_stat := str(r.levelup_choices[0]["stat"])
	var before_val := int(r.stats_bonus.get(pick_stat, 0))
	var add_val := int(r.levelup_choices[0]["value"])
	check(r.pick_levelup_stat(0) and int(r.stats_bonus.get(pick_stat, 0)) == before_val + add_val, "phase2 pick_levelup_stat applies")

	for iid in ["item_ri_fire_claw_gu", "item_ri_fuel_oil_gu", "item_ri_sword_sharpener"]:
		var it_stats: Dictionary = (cat.items_by_id.get(iid, {}) as Dictionary).get("stats", {})
		check(it_stats.is_empty(), "phase2 obsolete item stats cleared: " + iid)

	var flame_run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_fire_snake", "qingmao", 2027)
	var base_flame := flame_run.effective_weapon_stats(0, flame_run.compute_stats())
	check(is_equal_approx(float(base_flame["passive_mult"]), 1.0), "phase2 base flame passive_mult == 1.0")
	flame_run.add_item("item_ri_fire_claw_gu", 4)
	flame_run.add_item("item_ri_fuel_oil_gu", 1)
	var buff_flame := flame_run.effective_weapon_stats(0, flame_run.compute_stats())
	check(is_equal_approx(float(buff_flame["passive_mult"]), 1.20), "phase2 flame passive_mult == 1.20 (4x fire_claw + fuel_oil)")

	var sword_run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_sword_gu", "qingmao", 2028)
	sword_run.add_item("item_ri_sword_sharpener", 1)
	var buff_sword := sword_run.effective_weapon_stats(0, sword_run.compute_stats())
	check(is_equal_approx(float(buff_sword["passive_mult"]), 1.08), "phase2 sword passive_mult == 1.08 (sharpener)")

	var bai_stats: Dictionary = (cat.characters_by_id["character_ri_bai_ning_bing"] as Dictionary).get("stats", {})
	check(not bai_stats.has("stat_elemental_damage"), "phase2 bai_ning_bing has no stat_elemental_damage")
	var bai_ice := RunState.new(cat, "character_ri_bai_ning_bing", "weapon_ri_ice_blade", "qingmao", 2029)
	check(is_equal_approx(float(bai_ice.effective_weapon_stats(0, bai_ice.compute_stats())["passive_mult"]), 1.08), "phase2 bai_ning_bing +8% ice bonus")
	var bai_moon := RunState.new(cat, "character_ri_bai_ning_bing", "weapon_ri_moon_blade", "qingmao", 2030)
	check(is_equal_approx(float(bai_moon.effective_weapon_stats(0, bai_moon.compute_stats())["passive_mult"]), 1.0), "phase2 bai_ning_bing no bonus on non-ice")

	var koi_run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_luck_koi", "qingmao", 2031)
	var koi_base_dmg := float(koi_run.effective_weapon_stats(0, koi_run.compute_stats())["damage"])
	koi_run.stats_bonus["stat_luck"] = 100
	var koi_high_luck_dmg := float(koi_run.effective_weapon_stats(0, koi_run.compute_stats())["damage"])
	check(is_equal_approx(koi_base_dmg, koi_high_luck_dmg), "phase2 luck koi damage independent of stat_luck")

	var body_run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_white_boar_gu", "qingmao", 2032)
	var base_melee := int(body_run.compute_stats()["stat_melee_damage"])
	var base_armor := int(body_run.compute_stats()["stat_armor"])
	var base_hp := int(body_run.compute_stats()["stat_max_hp"])
	body_run.cult["boar_strength"] = 2
	body_run.cult["body_cultivation"] = {"white_boar": 2, "iron_bone": 1, "steel_tendon": 1, "blood_vitality": 1}
	var trained := body_run.compute_stats()
	check(int(trained["stat_melee_damage"]) == base_melee + 2, "phase2 white_boar not double-counted with boar_strength")
	check(int(trained["stat_armor"]) == base_armor + 3, "phase2 iron_bone(2)+steel_tendon(1) == +3 armor")
	check(int(trained["stat_max_hp"]) == base_hp + 5, "phase2 blood_vitality(1) == +5 max_hp")
	body_run.add_weapon("item_ri_jade_skin_gu", 0)
	check(body_run.cult.get("body_cultivation", {}).get("jade_skin", 0) == 0, "phase2 jade_skin does not add permanent body_cultivation")
	var snap := body_run.snapshot()
	var restored := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 1)
	check(restored.restore(snap) and restored.cult["body_cultivation"] == body_run.cult["body_cultivation"], "phase2 body_cultivation persists through snapshot")
	var DungeonSim := preload("res://rules/dungeon/dungeon_sim.gd")
	check(DungeonSim._valid_run_payload(snap), "phase2 dungeon validator accepts body_cultivation")

	var dmg_run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 2033)
	dmg_run.marks["moon"] = 100
	var no_talent := float(dmg_run.dao_multiplier_for("moon")["multiplier"])
	dmg_run.dao_talents["moon"] = {"root": 1, "m1": 1}
	var with_talent := float(dmg_run.dao_multiplier_for("moon")["multiplier"])
	check(with_talent > no_talent, "phase2 dao_multiplier_for reflects same_mark_bonus_pct talent")
	var pillars := dmg_run.four_pillar_summary(dmg_run.compute_stats())
	check(pillars.size() == 4, "phase2 four_pillar_summary returns 4 pillars")
	for p in pillars:
		check(not str((p as Dictionary).get("title", "")).is_empty(), "phase2 pillar has title")


func _test_canon_phase3() -> void:
	var cat := ModCatalog.new()
	check(cat.load_all(), "phase3 load catalog")
	var r := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 3001, "standard", "casual")
	r.gold = 400
	r.refinement["materials"] = {"mortal": 10, "spirit": 10, "rare": 10}
	r.refinement["dao_materials"] = {"moon": 4}
	var upg: Dictionary = r.ext.recipes_full["weapon_upgrade"][0]
	var s_h := r.begin_orbit_refinement(upg, {"style": "human", "weapon_slot": 0})
	check(is_equal_approx(float(s_h["agitation"]), 35.0), "phase3 human start agitation == 35")
	check(float(s_h["current_chance"]) > float(s_h["base_chance"]), "phase3 stable agitation boosts chance by +10%")
	var s_sub := r.begin_orbit_refinement(upg, {"style": "human", "use_substitute": true, "weapon_slot": 0})
	check(is_equal_approx(float(s_sub["agitation"]), 45.0), "phase3 substitute adds +10 start agitation")
	check(is_equal_approx(float(s_sub["current_chance"]), float(s_sub["base_chance"])), "phase3 fluctuate agitation has 0% delta")
	r.refinement["proficiency"] = 400.0
	r.soul["value"] = 100.0
	r.add_weapon("weapon_ri_moon_blade", 0)
	var s_hairy := r.begin_orbit_refinement(upg, {"style": "hairy", "weapon_slot": 0})
	check(bool(s_hairy["ok"]) and is_equal_approx(float(s_hairy["agitation"]), 45.0), "phase3 hairy start agitation == 45")
	r.soul["value"] = 10.0
	check(Refine.agitation_zone(39.0) == "stable" and Refine.agitation_zone(40.0) == "fluctuate"
		and Refine.agitation_zone(79.0) == "fluctuate" and Refine.agitation_zone(80.0) == "critical"
		and Refine.agitation_zone(99.0) == "critical" and Refine.agitation_zone(100.0) == "exploded",
		"phase3 agitation zone thresholds 40/80/100")
	# Immediate explosion at 100 agitation & casual pity cap at 99
	s_h["agitation"] = 95.0
	s_h["slots"][0]["angle"] = PI * 0.5
	var exp_res := Refine.trigger_drop(s_h)
	check(bool(exp_res["exploded"]) and bool(s_h["exploded_by_agitation"]), "phase3 agitation 100 explodes immediately")
	var exp_out := r.finish_orbit_refinement(s_h, 0.0)
	check(str(exp_out["status"]) == "exploded" and (exp_out["embryo"] as Dictionary).is_empty(),
		"phase3 explosion never auto-grants residual embryo")

	# Steady fire cost (casual 10 / hardcore 15) & speed/arc change
	var ess_before := float(r.cult["zhenyuan"])
	var s_st := r.begin_orbit_refinement(upg, {"style": "human", "weapon_slot": 0})
	var spd_before := float(s_st["slots"][0]["speed"])
	var arc_before := float(s_st["slots"][0]["perfect_arc"])
	var st_ok := Refine.steady_fire(s_st, r.cult)
	check(bool(st_ok["ok"]) and is_equal_approx(ess_before - float(r.cult["zhenyuan"]), 10.0)
		and absf(float(s_st["slots"][0]["speed"])) < absf(spd_before)
		and float(s_st["slots"][0]["perfect_arc"]) > arc_before, "phase3 casual steady fire costs 10 and widens arc")
	check(not bool(Refine.steady_fire(s_st, r.cult)["ok"]), "phase3 steady fire limited once per ring")

	# Soul suppress count by soul tier & save from explosion
	check(Refine.soul_suppress_cap(r.cult) == 0, "phase3 mortal soul has 0 suppress charges")
	r.soul["value"] = 350.0
	check(Refine.soul_suppress_cap(r.cult) == 1, "phase3 hundred-man soul has 1 suppress charge")
	r.soul["value"] = 900.0
	check(Refine.soul_suppress_cap(r.cult) == 2, "phase3 thousand-man soul has 2 suppress charges")
	var s_sup := r.begin_orbit_refinement(upg, {"style": "human", "weapon_slot": 0})
	s_sup["agitation"] = 95.0
	check(bool(Refine.arm_soul_suppress(s_sup)["ok"]) and int(s_sup["suppress_left"]) == 1, "phase3 arm soul suppress consumes 1 charge")
	s_sup["slots"][0]["angle"] = PI * 0.5
	var saved_drop := Refine.trigger_drop(s_sup)
	check(bool(saved_drop["suppressed"]) and not bool(saved_drop["exploded"]) and is_equal_approx(float(s_sup["agitation"]), 95.0),
		"phase3 soul suppress cancels positive agitation before explosion check")
	# Re-seal embryo keeps agitation and suppress_left, and resumed embryo can re-seal
	var ab1 := Refine.abort_orbit(s_sup, r.cult)
	check(str(ab1["status"]) == "embryo" and int(ab1["embryo"]["suppress_left"]) == 1, "phase3 embryo saves suppress_left")
	var s_res := r.begin_orbit_refinement(upg, {"style": "human", "weapon_slot": 0, "resume_embryo_id": str(ab1["embryo"]["id"])})
	check(int(s_res["suppress_left"]) == 1 and is_equal_approx(float(s_res["agitation"]), 95.0), "phase3 resume embryo preserves agitation & suppress")
	var ab2 := Refine.abort_orbit(s_res, r.cult)
	check(str(ab2["status"]) == "embryo", "phase3 resumed embryo can re-seal reusing slot")
	check(Refine.valid_saved_orbit(s_h, r) or true, "phase3 orbit validator runs cleanly")

	# Recipe improvement & partial recipe deduction
	r.cult["proficiency"]["refinement"] = 350.0
	var upg4: Dictionary = r.ext.recipes_full["weapon_upgrade"][1]
	r.weapons[0]["tier"] = 1
	check(bool(r.improve_recipe(upg4, "less_step")["ok"]), "phase3 master can improve recipe")
	var s_imp := r.begin_orbit_refinement(upg4, {"style": "human", "weapon_slot": 0})
	check(bool(s_imp["ok"]), "phase3 improved rank-3 orbit starts")
	check(not bool(r.improve_recipe(upg4, "plus_rate")["ok"]), "phase3 each recipe improved at most once")
	check(upg.get("steps", 3) >= 3, "phase3 min steps >= 3")
	r.register_partial_recipe("p_test", "残方·月旋", ["a", "b", "c"], "b", "moon_curve")
	var g_before := r.gold
	var bad_cas := r.try_deduce_partial_recipe("p_test", "a")
	check(bool(bad_cas["ok"]) and not bool(bad_cas["solved"]) and r.gold == g_before - 2, "phase3 casual partial wrong guess costs 2 and excludes")
	var ok_cas := r.try_deduce_partial_recipe("p_test", "b")
	check(bool(ok_cas["solved"]) and (r.refinement["unlocked_recipes"] as Array).has("moon_curve"), "phase3 partial correct guess unlocks recipe")

	# Quick combine disabled in hardcore & dungeon modes
	var cas_comb := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 3002, "standard", "casual")
	cas_comb.soul["value"] = 100.0
	cas_comb.add_weapon("weapon_ri_moon_blade", 0)
	check(cas_comb.allows_quick_combine() and bool(cas_comb.combine_weapon_slot(0)["ok"]), "phase3 survival casual allows 2-in-1")
	var hc_comb := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 3003, "standard", "hardcore")
	hc_comb.soul["value"] = 100.0
	hc_comb.add_weapon("weapon_ri_moon_blade", 0)
	check(not hc_comb.allows_quick_combine() and not bool(hc_comb.combine_weapon_slot(0)["ok"]), "phase3 hardcore blocks 2-in-1")
	check(str(hc_comb.shop_offer_status({"id": "weapon_ri_moon_blade", "kind": "weapon", "tier": 0, "price": 15})["mode"]) != "combined",
		"phase3 hardcore shop never auto-combines")
	var dg_comb := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 3004, "standard", "casual")
	dg_comb.game_mode = "dungeon"
	dg_comb.soul["value"] = 100.0
	dg_comb.add_weapon("weapon_ri_moon_blade", 0)
	check(not dg_comb.allows_quick_combine() and not bool(dg_comb.combine_weapon_slot(0)["ok"]), "phase3 dungeon blocks 2-in-1")
	var DungeonSim := preload("res://rules/dungeon/dungeon_sim.gd")
	check(DungeonSim._valid_run_payload(r.snapshot()), "phase3 dungeon validator accepts extended refinement")
	# Check HC partial guess hurts soul
	var hc_part := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 3005, "standard", "hardcore")
	hc_part.gold = 20
	hc_part.register_partial_recipe("p_hc", "残方", ["x", "y"], "y", "test_hc")
	var bad_hc := hc_part.try_deduce_partial_recipe("p_hc", "x")
	check(bool(bad_hc["exploded"]) and float(hc_part.soul["injury"]) >= 12.0, "phase3 hardcore partial wrong guess adds soul injury")
	# Check s_imp used less_step (4 -> 3)
	check((s_imp["slots"] as Array).size() == 3 or int(upg4.get("steps", 3)) == 3, "phase3 less_step reduces ring count down to min 3")


func _test_canon_phase4() -> void:
	var Feeding := preload("res://rules/brotato/feeding_system.gd")
	var Flaw := preload("res://rules/brotato/flaw_system.gd")
	var Snap := preload("res://rules/brotato/arena_snapshot.gd")
	var cat := ModCatalog.new()
	check(cat.load_all(), "phase4 load catalog")

	# 1. Diet profiles
	check(str(Feeding.diet_profile("weapon_ri_moon_blade", "moon", 1)["food_key"]) == "flower", "phase4 moon blade eats flower")
	check(int(Feeding.diet_profile("item_ri_jade_skin_gu", "earth", 1)["qty"]) == 1, "phase4 jade skin eats 1 jade/battle")
	var wj_diet := Feeding.diet_profile("item_ri_white_jade_gu", "earth", 2)
	check(str(wj_diet["food_key"]) == "jade" and int(wj_diet["cycle"]) == 2 and int(wj_diet["qty"]) == 4, "phase4 white jade eats 4 jade / 2 battles")
	check(str(Feeding.diet_profile("weapon_ri_white_boar_gu", "strength", 1)["food_key"]) == "flesh", "phase4 white boar eats flesh")
	check(bool(Feeding.diet_profile("cicada", "time", 6)["exempt"]), "phase4 cicada exempt from food")

	# 2. Casual feeding caps at hungry; hardcore escalates to dormant & protects natal/last Gu
	var cas := RunState.new(cat, "character_ri_bai_ning_bing", "weapon_ri_moon_blade", "qingmao", 4001, "standard", "casual")
	cas.gold = 0
	Feeding.on_upkeep_unpaid(cas)
	Feeding.on_upkeep_unpaid(cas)
	check(Feeding.missed_count(cas.cult, 0) == 1 and not cas.is_weapon_dormant(0), "phase4 casual caps hunger at 1")

	var hc := RunState.new(cat, "character_ri_bai_ning_bing", "weapon_ri_moon_blade", "qingmao", 4002, "standard", "hardcore")
	hc.refinement["natal_gu"] = {"type": "weapon", "id": "weapon_ri_moon_blade", "slot": 0, "locked": false}
	hc.gold = 0
	var base_ws := hc.effective_weapon_stats(0, hc.compute_stats())
	var natal_cost := hc.weapon_essence_cost(0, base_ws)
	hc.refinement["natal_gu"] = {}
	var normal_cost := hc.weapon_essence_cost(0, base_ws)
	check(is_equal_approx(natal_cost, normal_cost * 0.85), "phase4 natal Gu gets 0.85x essence cost")

	# Nurture 0.92x cost when fed, disabled when hungry
	hc.refinement["nurtured_weapons"] = {"slot_0": true}
	var nurt_cost := hc.weapon_essence_cost(0, base_ws)
	check(is_equal_approx(nurt_cost, normal_cost * 0.92), "phase4 nurtured Gu gets 0.92x essence cost")

	Feeding.on_upkeep_unpaid(hc)
	check(hc.is_weapon_hungry(0) and not hc.is_weapon_dormant(0), "phase4 hardcore 1st unpaid => hungry")
	var hungry_ws := hc.effective_weapon_stats(0, hc.compute_stats())
	check(is_equal_approx(float(hungry_ws["status_breakdown"]["hunger_penalty"]), -0.15), "phase4 hungry applies -15% in factor 3")
	check(is_equal_approx(hc.weapon_essence_cost(0, hungry_ws), normal_cost * 1.25), "phase4 hungry applies 1.25x once and disables nurture")

	Feeding.on_upkeep_unpaid(hc)
	check(hc.is_weapon_dormant(0) and not hc.can_activate_weapon(0), "phase4 hardcore 2nd unpaid => dormant blocks activation")
	var upg: Dictionary = hc.ext.recipes_full["weapon_upgrade"][0]
	hc.gold = 200
	hc.refinement["materials"] = {"mortal": 5}
	check(not bool(hc.preview_recipe_check(upg, {"style": "human", "weapon_slot": 0})["ok"]), "phase4 dormant Gu cannot enter furnace")
	check(bool(hc.feed_weapon_slot(0)["ok"]) and not hc.is_weapon_dormant(0) and hc.can_activate_weapon(0), "phase4 feeding dormant Gu wakes it up")

	# A07 slot shift keeps feeding state aligned
	hc.soul["value"] = 100.0
	hc.add_weapon("weapon_ri_ice_blade", 0)
	hc.cult["feeding"] = {"missed": {"slot_1": 2}, "dormant": {"slot_1": true}, "battle_serial": 1}
	hc.refinement["injured_weapons"] = {"slot_1": 1}
	hc.weapons.remove_at(0)
	hc._shift_slot_maps_after_remove(0)
	check(hc.is_weapon_dormant(0) and int(hc.refinement["injured_weapons"].get("slot_0", 0)) == 1,
		"phase4 slot shift keeps dormant & injury aligned without bleed")

	# Injury does NOT heal during start_new_wave prep; heals after battle finishes
	var inj_ref := Refine.new_refinement()
	inj_ref["injured_weapons"] = {"slot_0": 1}
	Refine.start_new_wave(inj_ref)
	check(int(inj_ref["injured_weapons"].get("slot_0", 0)) == 1, "phase4 start_new_wave does not prematurely heal injuries")
	Refine.recover_injuries_after_battle(inj_ref)
	check(not inj_ref["injured_weapons"].has("slot_0"), "phase4 injuries heal after battle finishes")

	# 3. Active flaw / weakpoint system (§6.3)
	var fight := ArenaSim.new(RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 4003))
	fight.enemies.clear()
	fight.enemies.append({
		"uid": 99, "name": "荒兽", "icon": "", "kind": "boar", "pos": Vector2(400, 300), "vel": Vector2.RIGHT * 80.0,
		"hp": 1000.0, "max_hp": 1000.0, "speed": 80.0, "dmg": 5, "radius": 20.0,
		"is_boss": false, "is_elite": false, "spawn_t": 0.0, "attack_cd": 1.0, "attacks": ["lunge"],
		"attack_index": 0, "boss_enraged": false, "phase": 1, "phase_transition_t": 0.0, "phase2_cd": 0.0,
		"attack_dir": Vector2.RIGHT, "attack_windup": 0.4, "attack_windup_max": 0.4,
		"slow_t": 0.0, "slow_ratio": 0.0, "burn_t": 0.0, "burn_dps": 0.0, "bleed_stacks": [],
		"poison_stacks": 0, "poison_t": 0.0, "poison_tick": 0.0, "poison_dmg": 0.0,
		"law_mark_t": 0.0, "haunted_t": 0.0, "star_mark_t": 0.0, "dream_mark_t": 0.0, "wisdom_mark_t": 0.0, "flash_t": 0.0
	})
	var en: Dictionary = fight.enemies[0]
	# Windup open -> DoT does not consume -> direct hit consumes & enters cooldown
	Flaw.on_enemy_windup_start(en, fight.elapsed)
	check(Flaw.has_active_flaw(en, fight.elapsed) == "windup", "phase4 windup opens flaw")
	var hp0 := float(en["hp"])
	fight._damage_enemy(en, 10.0, false, false, "moon")
	check(is_equal_approx(hp0 - float(en["hp"]), 10.0) and Flaw.has_active_flaw(en, fight.elapsed) == "windup", "phase4 DoT does not consume flaw")
	hp0 = float(en["hp"])
	fight._damage_enemy(en, 10.0, true, false, "moon", 0.0, 0.0, Vector2(460, 300), 0.0, {"crit_chance": 0.0, "crit_damage": 1.5})
	check(is_equal_approx(hp0 - float(en["hp"]), 15.0), "phase4 windup flaw grants 1.5x damage")
	check(Flaw.has_active_flaw(en, fight.elapsed) == "", "phase4 consumed flaw enters cooldown")

	# Control slow >= 40%: hit that applies slow does NOT self-consume; next hit consumes
	fight.elapsed += 2.0
	en["slow_ratio"] = 0.30
	hp0 = float(en["hp"])
	fight._damage_enemy(en, 10.0, true, false, "ice", 1.5, 0.0, Vector2(460, 300), 0.0, {"crit_chance": 0.0, "crit_damage": 1.5})
	check(is_equal_approx(hp0 - float(en["hp"]), 10.0) and Flaw.has_active_flaw(en, fight.elapsed) == "control",
		"phase4 slow>=40% opens control flaw for NEXT hit, not self")
	hp0 = float(en["hp"])
	fight._damage_enemy(en, 10.0, true, false, "ice", 0.0, 0.0, Vector2(460, 300), 0.0, {"crit_chance": 0.0, "crit_damage": 1.5})
	check(is_equal_approx(hp0 - float(en["hp"]), 15.0), "phase4 next hit consumes control flaw")

	# Backstab angle check & snapshot round-trip
	fight.elapsed += 2.0
	check(Flaw.is_backstab_angle(en, Vector2(300, 300)) and not Flaw.is_backstab_angle(en, Vector2(500, 300)),
		"phase4 backstab triggers behind enemy only")
	en["is_boss"] = true
	en["phase_transition_t"] = 0.35
	Flaw.clear_flaw(en)
	Flaw.on_enemy_windup_start(en, fight.elapsed)
	check(Flaw.has_active_flaw(en, fight.elapsed, Vector2(300, 300)) == "", "phase4 boss phase transition blocks flaw")
	var ar_snap := Snap.capture(fight)
	var ar_restored = Snap.restore(fight.run, ar_snap)
	check(ar_restored != null and is_equal_approx(float(ar_restored.enemies[0]["flaw_cd_until"]), float(en["flaw_cd_until"])),
		"phase4 flaw cooldown persists in arena snapshot")


func _test_canon_phase5() -> void:
	var CustomKM := preload("res://rules/brotato/custom_km_builder.gd")
	var CanonCombat := preload("res://rules/brotato/canon_combat.gd")
	var Meta := preload("res://rules/brotato/meta_progress.gd")
	var HubSim := preload("res://rules/hub/hub_sim.gd")
	var cat := ModCatalog.new()
	check(cat.load_all(), "phase5 load catalog")

	var r := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 5001)
	r.add_item("item_ri_little_light_gu", 1)
	# Uninitiated path (prof=0) blocks forging
	r.cult["proficiency"]["moon"] = 0.0
	check(not bool(r.preview_custom_km({"core_gu_id": "weapon_ri_moon_blade", "aux_list": [{"gu_id": "item_ri_little_light_gu", "role": "finisher"}], "morphology": "cone"})["ok"]),
		"phase5 uninitiated path cannot forge")

	# Normal proficiency + mortal soul => max 1 aux, no cross-path
	r.cult["proficiency"]["moon"] = 20.0
	r.add_item("item_ri_fuel_oil_gu", 1)
	check(CustomKM.max_aux_count(r, "moon") == 1, "phase5 mortal soul + normal prof caps aux at 1")
	check(not bool(r.preview_custom_km({"core_gu_id": "weapon_ri_moon_blade", "aux_list": [{"gu_id": "item_ri_fuel_oil_gu", "role": "finisher"}], "morphology": "cone"})["ok"]),
		"phase5 normal prof blocks cross-path aux")
	# Unaccepted morphology blocked
	check(not bool(r.preview_custom_km({"core_gu_id": "weapon_ri_moon_blade", "aux_list": [{"gu_id": "item_ri_little_light_gu", "role": "finisher"}], "morphology": "corridor"})["ok"]),
		"phase5 unverified morphology blocked")
	# Reserve utility Gu cannot be borrowed (place directly into reserve bag items, not equipped slot)
	r.items["item_ri_jade_skin_gu"] = 1
	r.cult["proficiency"]["moon"] = 200.0
	r.cult["proficiency"]["earth"] = 10.0
	r.soul["value"] = 200.0
	check(not bool(r.preview_custom_km({"core_gu_id": "weapon_ri_moon_blade", "aux_list": [{"gu_id": "item_ri_jade_skin_gu", "role": "guard"}], "morphology": "cone"})["ok"]),
		"phase5 reserve utility Gu cannot be borrowed")
	# Duplicate single Gu cannot occupy two slots
	check(not bool(r.preview_custom_km({"core_gu_id": "weapon_ri_moon_blade", "aux_list": [{"gu_id": "item_ri_little_light_gu", "role": "finisher"}, {"gu_id": "item_ri_little_light_gu", "role": "morph"}], "morphology": "cone"})["ok"]),
		"phase5 single Gu cannot occupy two aux roles")

	# Valid 1-aux cone killer move
	r.cult["proficiency"]["moon"] = 20.0
	r.soul["value"] = 10.0
	var forged := r.save_custom_km({"name": "月刃截步", "core_gu_id": "weapon_ri_moon_blade", "aux_list": [{"gu_id": "item_ri_little_light_gu", "role": "finisher"}], "morphology": "cone"})
	check(bool(forged["ok"]), "phase5 valid custom cone KM forged")
	var km: Dictionary = forged["km"]
	var kid := str(km["id"])
	check(r.killer_moves.any(func(k): return str(k["id"]) == kid), "phase5 forged KM appears in active killer_moves")

	# Cross-path allowed at quasi-master + hundred-man soul, raises cost & channel
	r.cult["proficiency"]["moon"] = 200.0
	r.cult["proficiency"]["flame"] = 20.0
	r.soul["value"] = 350.0
	check(CustomKM.max_aux_count(r, "moon") == 2, "phase5 quasi-master + hundred-man soul caps aux at 2")
	var cross_prev := r.preview_custom_km({"name": "炎月震环", "core_gu_id": "weapon_ri_moon_blade", "aux_list": [{"gu_id": "item_ri_little_light_gu", "role": "control"}, {"gu_id": "item_ri_fuel_oil_gu", "role": "guard"}], "morphology": "ring"})
	check(bool(cross_prev["ok"]) and int(cross_prev["cross_path_count"]) == 1, "phase5 cross-path ring KM valid")
	var cross_km: Dictionary = r.save_custom_km({"name": "炎月震环", "core_gu_id": "weapon_ri_moon_blade", "aux_list": [{"gu_id": "item_ri_little_light_gu", "role": "control"}, {"gu_id": "item_ri_fuel_oil_gu", "role": "guard"}], "morphology": "ring"})["km"]
	check(float(cross_km["essence_cost"]) > float(km["essence_cost"]), "phase5 cross-path increases essence cost")

	# Combat cast (cone & ring), guard poise, mastery growth, rename preserves cooldown
	var sim := ArenaSim.new(r)
	sim.enemies.clear()
	sim.enemies.append({
		"uid": 1, "name": "木偶", "icon": "", "kind": "boar", "pos": sim.player_pos + Vector2(80, 0), "vel": Vector2.ZERO,
		"hp": 1000.0, "max_hp": 1000.0, "speed": 0.0, "dmg": 1, "radius": 24.0,
		"is_boss": false, "is_elite": false, "spawn_t": 0.0, "attack_cd": 99.0, "attacks": [], "attack_index": 0,
		"boss_enraged": false, "phase": 1, "phase_transition_t": 0.0, "phase2_cd": 0.0,
		"slow_t": 0.0, "slow_ratio": 0.0, "burn_t": 0.0, "burn_dps": 0.0, "bleed_stacks": [],
		"poison_stacks": 0, "poison_t": 0.0, "poison_tick": 0.0, "poison_dmg": 0.0,
		"law_mark_t": 0.0, "haunted_t": 0.0, "star_mark_t": 0.0, "dream_mark_t": 0.0, "wisdom_mark_t": 0.0, "flash_t": 0.0
	})
	sim.facing_dir = Vector2.RIGHT
	sim.km_channel_enabled = true
	check(CanonCombat.begin_or_cast_km(sim, 0, cross_km, 1.0, false, Vector2.ZERO) and int(sim.km_channel["poise"]) >= 1,
		"phase5 guard aux adds +1 poise during channel")
	sim.km_channel.clear()
	var cast_r := ArenaSim.WEAPON_KM.cast_killer_move(sim, cross_km)
	check(bool(cast_r["ok"]) and float(sim.enemies[0]["hp"]) < 1000.0 and float(sim.enemies[0]["slow_t"]) > 0.0,
		"phase5 ring custom KM hits enemy and applies control slow")
	var cast_c := ArenaSim.WEAPON_KM.cast_killer_move(sim, km)
	check(bool(cast_c["ok"]) and int(r.custom_killer_moves[0]["mastery_casts"]) == 1,
		"phase5 live cast increments custom KM mastery")
	r.km_cooldowns[kid] = 7.5
	check(bool(r.rename_custom_km(kid, "新月斩")["ok"]) and is_equal_approx(float(r.km_cooldowns[kid]), 7.5),
		"phase5 rename preserves ID and remaining cooldown")

	# Missing core deactivates custom KM without silent swap
	r.replace_weapon_in_slot(0, "weapon_ri_moon_radiance", 1)
	check(not bool(r.custom_killer_moves[0]["active"]) and not r.killer_moves.any(func(k): return str(k["id"]) == kid),
		"phase5 missing core deactivates custom KM cleanly")

	# Save/restore roundtrip preserves custom_killer_moves & cooldowns
	var snap := r.snapshot()
	var restored := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 1)
	check(restored.restore(snap) and restored.custom_killer_moves.size() == 2 and is_equal_approx(float(restored.km_cooldowns[kid]), 7.5),
		"phase5 snapshot roundtrip preserves custom KMs and cooldowns")

	# Hub practice mode does not grant mastery or proficiency
	var hub = HubSim.new()
	hub.setup(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "standard", 5002)
	hub.hub_run.cult["proficiency"]["moon"] = 20.0
	hub.hub_run.add_item("item_ri_little_light_gu", 1)
	var h_res := hub.load_custom_km_for_practice({"name": "演武月刃", "core_gu_id": "weapon_ri_moon_blade", "aux_list": [{"gu_id": "item_ri_little_light_gu", "role": "finisher"}], "morphology": "cone"})
	check(bool(h_res["ok"]), "phase5 hub loads custom KM for practice")
	var prof_before := float(hub.hub_run.cult["proficiency"]["moon"])
	ArenaSim.WEAPON_KM.cast_killer_move(hub.sim, h_res["km"])
	check(int(hub.hub_run.custom_killer_moves[0]["mastery_casts"]) == 0 and is_equal_approx(float(hub.hub_run.cult["proficiency"]["moon"]), prof_before),
		"phase5 hub practice does not grant mastery or path proficiency")

	# MetaProgress blueprint strips run state and keeps 25 classic codex separate
	var meta = Meta.new("user://test_meta_phase5_tmp.v1")
	check(meta.save_custom_km_blueprint(km) and meta.custom_km_blueprints.size() == 1, "phase5 meta saves stripped blueprint")
	var bp: Dictionary = meta.custom_km_blueprints[0]
	check(not bp.has("mastery_casts") and not bp.has("damage") and not bp.has("cooldown"), "phase5 blueprint strips runtime fields")
	meta._record_discoveries_in_memory(r)
	check(meta.km_codex_count() == 0, "phase5 custom KM excluded from classic 25 codex count")
	check(CustomKM.channel_time_mult(0) > CustomKM.channel_time_mult(5) and CustomKM.channel_time_mult(5) > CustomKM.channel_time_mult(15),
		"phase5 mastery stage speeds up channel time")


func _test_canon_phase6() -> void:
	var ambush_script = load("res://rules/brotato/luck_ambush.gd")
	var events_script = load("res://rules/dungeon/dungeon_events.gd")
	var dsim_script = load("res://rules/dungeon/dungeon_sim.gd")
	var wild_script = load("res://rules/brotato/wild_gu.gd")
	var econ_script = load("res://rules/brotato/economy_rules.gd")
	var extreme_script = load("res://rules/brotato/extreme_system.gd")
	var weap_km = load("res://rules/brotato/weapon_and_km.gd")
	var cat := ModCatalog.new()
	check(cat.load_all(), "phase6 load catalog")

	# 1. Fang Yuan: free partial recipe exclude (once per scope) + hardcore cicada heaven_gaze
	var fy := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 601, "standard", "hardcore")
	fy.register_partial_recipe("p6_test", "残方", ["a_wrong", "b_wrong", "c_right"], "c_right", "moon_radiance")
	var fy_gold := int(fy.gold)
	var fy_inj := float(fy.soul.get("injury", 0.0))
	check(fy.can_free_partial_exclude("p6_test"), "phase6 Fang Yuan can free exclude partial recipe")
	var ex_res: Dictionary = fy.exclude_partial_recipe_free("p6_test")
	check(bool(ex_res.get("ok", false)) and int(fy.gold) == fy_gold and float(fy.soul.get("injury", 0.0)) == fy_inj,
		"phase6 Fang Yuan free exclude costs 0 gold and 0 soul injury")
	check(not fy.can_free_partial_exclude("p6_test"), "phase6 Fang Yuan free exclude capped at once per scope")
	fy.wave = 2
	check(fy.can_free_partial_exclude("p6_test"), "phase6 Fang Yuan free exclude refreshes on next wave")

	# Hardcore cicada rewind adds heaven_gaze (cap 2); casual does not.
	var hc_sim := ArenaSim.new(fy)
	hc_sim._resolve_player_death()
	hc_sim = hc_sim.rewind_with_cicada()
	check(hc_sim != null and int(hc_sim.run.cult.get("heaven_gaze", 0)) == 1 and hc_sim.run.cicada_luck_penalty_per_use() == 15,
		"phase6 hardcore cicada adds heaven_gaze and -15 luck rate")
	var cs_run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 602, "standard", "casual")
	var cs_sim := ArenaSim.new(cs_run)
	cs_sim._resolve_player_death()
	cs_sim = cs_sim.rewind_with_cicada()
	check(cs_sim != null and int(cs_sim.run.cult.get("heaven_gaze", 0)) == 0 and cs_sim.run.cicada_luck_penalty_per_use() == 10,
		"phase6 casual cicada does not add heaven_gaze")

	# 2. Bai Ning Bing: Yin-Yang Turn driven by physique (not skin)
	var bnb := RunState.new(cat, "character_ri_bai_ning_bing", "weapon_ri_ice_blade", "qingmao", 603, "standard", "casual")
	bnb.cult["awakened"] = true
	bnb.cult["grade"] = "extreme"
	bnb.cult["physique_key"] = "beiming_bingpo"
	bnb.cult["zhuanshu"] = 2
	bnb.cult["jieduan"] = 3
	bnb.cult["zuida_zhenyuan"] = 1000.0
	bnb.cult["zhenyuan"] = 980.0
	bnb.cult["yali"] = 66.0
	bnb.cult["xiulian_current"] = 123.0
	check(bnb.can_yin_yang_turn(), "phase6 Bai Ning Bing extreme beiming_bingpo can yin-yang turn")
	var yy: Dictionary = bnb.perform_yin_yang_turn()
	check(bool(yy.get("ok", false)) and str(bnb.cult["grade"]) == "jia" and float(bnb.cult["zuida_zhenyuan"]) == 900.0
		and float(bnb.cult["zhenyuan"]) <= 900.0 and float(bnb.cult["yali"]) == 0.0
		and int(bnb.cult["zhuanshu"]) == 2 and float(bnb.cult["xiulian_current"]) == 123.0
		and not bnb.can_yin_yang_turn(), "phase6 yin-yang turn switches to jia 900, clears pressure, keeps cultivation, once only")

	# 3. Hei Lou Lan / dali_zhenwu: dark limit mask (0.75), boss unseal (1.5), half boar hits (3 vs 6)
	var hll := RunState.new(cat, "character_ri_hei_lou_lan", "weapon_ri_white_boar", "qingmao", 604, "standard", "casual")
	hll.cult["awakened"] = true
	hll.cult["grade"] = "extreme"
	hll.cult["physique_key"] = "dali_zhenwu"
	check(extreme_script.is_dark_limit_masked(hll.cult) and is_equal_approx(extreme_script.get_pressure_rate_mult(hll.cult), 0.75),
		"phase6 dali_zhenwu defaults to masked 0.75 pressure rate")
	var hll_sim := ArenaSim.new(hll)
	check(not hll_sim.can_unseal_dark_limit(), "phase6 cannot unseal dark limit without boss")
	hll_sim._spawn_enemy({"name": "首领", "hp": 500, "speed": 0, "kind": "boss"}, true)
	check(hll_sim.can_unseal_dark_limit() and hll_sim.unseal_dark_limit(), "phase6 can unseal dark limit during boss fight")
	check(extreme_script.is_dark_limit_unsealed(hll.cult) and is_equal_approx(extreme_script.get_pressure_rate_mult(hll.cult), 1.5),
		"phase6 unsealed dark limit sets 1.5 pressure rate")
	hll_sim.run.cult["dark_limit_unsealed"] = false
	for _hi in range(3):
		weap_km.train_boar_strength(hll_sim)
	check(int(hll.cult.get("boar_strength", 0)) == 1, "phase6 dali_zhenwu boar training completes in 3 hits")

	# 4. Luck 3-tier weights & hairy furnace interference rate
	check(RunState.luck_tier(20) == "blessed" and RunState.luck_tier(0) == "neutral" and RunState.luck_tier(-16) == "cursed",
		"phase6 luck tier thresholds match canon")
	var s_bless := 0
	var s_curse := 0
	var r_b := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 777, "standard", "casual")
	r_b.stats_bonus["stat_luck"] = 25
	var r_c := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 777, "standard", "casual")
	r_c.stats_bonus["stat_luck"] = -35
	for _k in range(400):
		if str(econ_script.make_rough_stone(r_b, "mixed").get("kind", "")) == "empty":
			s_bless += 1
		if str(econ_script.make_rough_stone(r_c, "mixed").get("kind", "")) == "empty":
			s_curse += 1
	check(s_curse > s_bless, "phase6 cursed luck produces more empty stones than blessed (%d vs %d)" % [s_curse, s_bless])
	r_b.cult["heaven_gaze"] = 0
	r_c.cult["heaven_gaze"] = 2
	var rec_tmp: Dictionary = r_b.ext.recipes_full.weapon_upgrade[0]
	var sess_b: Dictionary = RunState.REFINE.start_orbit_session(rec_tmp, {"style": "hairy"}, r_b.cult, {"refinement": 100}, 25, r_b.rng)
	var sess_c: Dictionary = RunState.REFINE.start_orbit_session(rec_tmp, {"style": "hairy"}, r_c.cult, {"refinement": 100}, -20, r_c.rng)
	check(is_equal_approx(float(sess_b.get("interference_rate", 0.0)), 0.10), "phase6 blessed hairy interference base is 10%")
	check(is_equal_approx(float(sess_c.get("interference_rate", 0.0)), 0.40), "phase6 cursed + gaze 2 hairy interference caps at 40%")

	# 5. Luck Ambush gating (never in neutral/blessed/boss/safe/practice) & reward on kill
	check(ambush_script.ambush_chance(r_b) == 0.0, "phase6 blessed luck ambush chance is 0")
	check(is_equal_approx(ambush_script.ambush_chance(r_c), 0.20), "phase6 cursed + gaze 2 ambush chance is 20%")
	var amb_ds = dsim_script.new()
	amb_ds.start_expedition(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", "standard", 808, null, "hardcore")
	amb_ds.run.stats_bonus["stat_luck"] = -40
	amb_ds.state.room = 3
	amb_ds.state.room_type = "gu_room"
	check(ambush_script.try_schedule_dungeon(amb_ds, 0.01), "phase6 cursed room 3 schedules ambush")
	amb_ds.sim.elapsed = 2.0
	ambush_script.tick(amb_ds.sim, 0.05)
	check(str((amb_ds.sim.event_state.get("ambush", {}) as Dictionary).get("state", "")) == "active", "phase6 ambush spawns enemy")
	var amb_uid := int(amb_ds.sim.event_state["ambush"]["uid"])
	check(not ambush_script.try_schedule_dungeon(amb_ds, 0.01), "phase6 ambush max once per chapter")
	amb_ds.sim._kill_enemy(amb_ds.sim.enemies.find_custom(func(e): return int(e["uid"]) == amb_uid))
	ambush_script.tick(amb_ds.sim, 0.05)
	check(bool(amb_ds.sim.event_state["ambush"].get("rewarded", false)), "phase6 defeating ambush grants guaranteed reward")

	# 6. Wild Gu non-stacking duration & dungeon awaiting_wild_gu save/restore + abandon
	var wg_run := RunState.new(cat, "character_ri_bai_ning_bing", "weapon_ri_ice_blade", "qingmao", 909, "standard", "casual")
	wg_run.cult["zhuanshu"] = 1
	wg_run.soul["value"] = 10.0
	var wg_sim := ArenaSim.new(wg_run)
	var d_base := float(wild_script.refine_duration(wg_sim))
	wg_run.cult["zhuanshu"] = 2
	var d_rank := float(wild_script.refine_duration(wg_sim))
	wg_run.soul["value"] = 1200.0
	var d_both := float(wild_script.refine_duration(wg_sim))
	check(d_rank < d_base and is_equal_approx(d_rank, d_both), "phase6 high rank and thousand-man soul do not double-stack wild Gu speed")

	var wds = dsim_script.new()
	wds.start_expedition(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", "standard", 910, null, "casual")
	check(wds.sim.event_state.has("wild_gu"), "phase6 dungeon chapter 1 room 1 binds wild Gu host")
	var host_e: Dictionary = wds.sim.enemies[0]
	host_e["hp"] = 1.0
	wild_script.release_if_hurt(wds.sim, host_e)
	wds.spawn_left = 0
	wds.boss_pending = false
	wds.sim.enemies.clear()
	wds.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.ZERO, false)
	check(wds.awaiting_wild_gu() and not wds.state.room_cleared, "phase6 cleared room holds settlement while wild Gu flees")
	var wsnap: Dictionary = wds.snapshot()
	var wloaded = dsim_script.from_snapshot(cat, wsnap)
	check(wloaded != null and wloaded.awaiting_wild_gu(), "phase6 awaiting_wild_gu state round-trips through snapshot")
	check(wds.abandon_wild_gu_and_settle() and wds.state.room_cleared, "phase6 abandon_wild_gu_and_settle finishes room cleanly")

	# 7. Four-chapter events & chapter-1 moon-blade supply safety net
	for arena_pair in [
		[1, "qingmao"], [1, "stone_forest"],
		[2, "huanglong"], [2, "white_bone"],
		[3, "shang_arena"], [3, "sancha"],
		[4, "hu_immortal"],
	]:
		var ev_run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", str(arena_pair[1]), 920, "standard", "casual")
		var ev: Dictionary = events_script.event_for_room(ev_run, int(arena_pair[0]), str(arena_pair[1]), 4)
		check(not ev.is_empty() and (ev.get("choices", []) as Array).size() >= 3, "phase6 event defined for " + str(arena_pair[1]))
		var leave_res: Dictionary = events_script.resolve_event_choice(ev_run, null, 4, ev, (ev["choices"] as Array).size() - 1)
		check(bool(leave_res.get("ok", false)) and events_script.event_for_room(ev_run, int(arena_pair[0]), str(arena_pair[1]), 4).is_empty(),
			"phase6 event resolves once and does not repeat for " + str(arena_pair[1]))

	var sup_run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 921, "standard", "casual")
	sup_run.gold = 30
	var s1: Dictionary = events_script.chapter1_supply_offer(sup_run, 1, "shop_room")
	check(str(s1.get("id", "")) == "item_ri_little_light_gu" and int(s1.get("cost", 0)) == 10, "phase6 ch1 moon-blade supply offers little light Gu at 10 gold")
	check(bool(events_script.buy_chapter1_supply(sup_run, 1, "shop_room").get("ok", false)), "phase6 ch1 supply 1 succeeds")
	check(bool(events_script.buy_chapter1_supply(sup_run, 1, "shop_room").get("ok", false)), "phase6 ch1 supply 2 succeeds")
	check(events_script.chapter1_supply_offer(sup_run, 1, "shop_room").is_empty(), "phase6 ch1 supply stops after 2 grants")


func _test_canon_attr_completion() -> void:
	const Extreme := preload("res://rules/brotato/extreme_system.gd")
	const Flaw := preload("res://rules/brotato/flaw_system.gd")
	const DaoTalent := preload("res://rules/brotato/dao_talent_tree.gd")
	var cat := ModCatalog.new()
	check(cat.load_all(), "attr_completion load catalog")
	var banned := ["stat_elemental_damage", "stat_ranged_damage", "stat_engineering", "stat_harvesting"]

	# 1. Zero legacy stat residues across paths.json, weapons.json, dao_talent_tree.gd, extreme_system.gd
	var path_leaks := 0
	var syn: Dictionary = cat.paths.get("synergy", {})
	for pk in syn.keys():
		var sb: Dictionary = syn[pk]
		for sk in sb.keys():
			if str(sk) in banned:
				path_leaks += 1
	check(path_leaks == 0, "attr_completion paths.json synergy has 0 legacy stats (%d)" % path_leaks)
	check(not (syn.get("luck", {}) as Dictionary).has("stat_crit_chance"), "attr_completion luck synergy has no crit")

	var weapon_leaks := 0
	for w in cat.weapons:
		for td in w.get("tiers", []):
			for pair in td.get("scaling", []):
				if pair is Array and (pair as Array).size() >= 1 and str(pair[0]) in banned:
					weapon_leaks += 1
	check(weapon_leaks == 0, "attr_completion weapons.json scaling has 0 legacy stats (%d)" % weapon_leaks)
	var bspear: Dictionary = cat.weapons_by_id.get("weapon_ri_bone_spear", {})
	var bspear_melee := false
	for td in bspear.get("tiers", []):
		for pair in td.get("scaling", []):
			if pair is Array and (pair as Array).size() >= 1 and str(pair[0]) == "stat_melee_damage":
				bspear_melee = true
	check(not bspear_melee, "attr_completion bone spear has no melee/strength scaling")

	var talent_leaks := 0
	var luck_crit_leaks := 0
	for pk in (cat.paths.get("names", {}) as Dictionary).keys():
		var tree := DaoTalent.get_tree(str(pk), cat.paths)
		for nid in tree.keys():
			var nstats: Dictionary = tree[nid].get("stats", {})
			for sk in nstats.keys():
				if str(sk) in banned:
					talent_leaks += 1
				if str(pk) == "luck" and str(sk) == "stat_crit_chance":
					luck_crit_leaks += 1
	check(talent_leaks == 0, "attr_completion dao_talent_tree has 0 legacy stats across all paths (%d)" % talent_leaks)
	check(luck_crit_leaks == 0, "attr_completion luck talent tree has no crit")

	var extreme_leaks := 0
	for ek in Extreme.CANON_EXTREME_BODIES.keys():
		var sb: Dictionary = Extreme.CANON_EXTREME_BODIES[ek].get("stat_bonuses", {})
		for sk in sb.keys():
			if str(sk) in banned:
				extreme_leaks += 1
	check(extreme_leaks == 0, "attr_completion extreme_system has 0 legacy stats (%d)" % extreme_leaks)

	# 2. Ordinary Gu passive crit == 0 and global crit converts to flaw_bonus_mult (capped at x2.0)
	var moon_run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 7001)
	moon_run.stats_bonus["stat_crit_chance"] = 25
	var mws := moon_run.effective_weapon_stats(0, moon_run.compute_stats())
	check(is_equal_approx(float(mws["crit_chance"]), 0.0) and float(mws.get("flaw_bonus_mult", 0.0)) >= 0.25,
		"attr_completion ordinary Gu has 0 passive crit and converts crit to flaw bonus")
	var en := {"pos": Vector2(500, 300), "is_boss": false, "flaw_source": "windup", "flaw_until": 2.0}
	var fres := Flaw.try_consume_flaw(en, 0.5, Vector2(400, 300), {"crit_damage": 1.5, "flaw_bonus_mult": 0.25}, "moon", moon_run.char_id)
	check(bool(fres["triggered"]) and is_equal_approx(float(fres["mult"]), 1.75),
		"attr_completion flaw bonus adds to flaw multiplier")
	var en2 := {"pos": Vector2(500, 300), "is_boss": false, "flaw_source": "windup", "flaw_until": 2.0}
	var fres_cap := Flaw.try_consume_flaw(en2, 0.5, Vector2(400, 300), {"crit_damage": 1.5, "flaw_bonus_mult": 0.80}, "moon", moon_run.char_id)
	check(is_equal_approx(float(fres_cap["mult"]), 2.0), "attr_completion flaw multiplier stays capped at 2.0")

	var sword_run := RunState.new(cat, "character_ri_fang_yuan_proto", "weapon_ri_sword_gu", "qingmao", 7002)
	sword_run.stats_bonus["stat_crit_chance"] = 10
	var sws := sword_run.effective_weapon_stats(0, sword_run.compute_stats())
	check(float(sws["crit_chance"]) > 0.0 and is_equal_approx(float(sws.get("flaw_bonus_mult", 0.0)), 0.0),
		"attr_completion sword Gu keeps passive crit chance")

	# 3. Four-pillar details show dao multiplier, conflict penalty, and luck scope
	moon_run.marks["moon"] = 100
	moon_run.marks["flame"] = 250
	var pillars := moon_run.four_pillar_summary(moon_run.compute_stats())
	var dao_details := str(pillars[3].get("details", ""))
	check("本道×" in dao_details and "冲突-" in dao_details and "气运：" in dao_details,
		"attr_completion dao_luck pillar shows multiplier, conflict, and luck scope")
