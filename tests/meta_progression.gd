extends SceneTree

const MAIN_SCENE = preload("res://app/main.tscn")
const META_PROGRESS = preload("res://rules/brotato/meta_progress.gd")
const RUN_STATE = preload("res://rules/brotato/run_state.gd")

var checks := 0
var failures := 0
var test_meta_path := "user://meta_prog_test.v1"


func check(cond: bool, label: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("FAIL: " + label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if FileAccess.file_exists(test_meta_path):
		DirAccess.remove_absolute(test_meta_path)

	var desk = MAIN_SCENE.instantiate()
	root.add_child(desk)
	await process_frame
	var bt = desk.brotato
	desk.save_path = "user://meta-survival-fixture-%d.tmp" % OS.get_process_id()
	desk.dungeon_save_path = "user://meta-dungeon-fixture-%d.tmp" % OS.get_process_id()

	# Swap in isolated meta save so we never pollute player progress
	var meta := META_PROGRESS.new(test_meta_path)
	meta.load_data(true)
	bt.meta = meta

	# 1. Verify initial lore-paced locks
	check(meta.is_arena_unlocked("qingmao") and meta.is_arena_unlocked("stone_forest"),
		"initial arenas qingmao and stone_forest are unlocked")
	check(not meta.is_arena_unlocked("huanglong") and not meta.is_arena_unlocked("white_bone")
		and not meta.is_arena_unlocked("shang_arena") and not meta.is_arena_unlocked("sancha")
		and not meta.is_arena_unlocked("hu_immortal"),
		"later 5 arenas start locked")
	check(meta.is_difficulty_unlocked("easy") and meta.is_difficulty_unlocked("standard"),
		"easy and standard difficulties start unlocked")
	check(not meta.is_difficulty_unlocked("hard") and not meta.is_difficulty_unlocked("inferno"),
		"hard and inferno difficulties start locked")

	var fy := "character_ri_fang_yuan_proto"
	check(meta.is_starting_weapon_unlocked(fy, "weapon_ri_moon_blade")
		and meta.is_starting_weapon_unlocked(fy, "weapon_ri_white_boar_gu"),
		"Fang Yuan starts with moon blade and white boar unlocked")
	check(not meta.is_starting_weapon_unlocked(fy, "weapon_ri_ice_blade")
		and not meta.is_starting_weapon_unlocked(fy, "weapon_ri_blood_moon")
		and not meta.is_starting_weapon_unlocked(fy, "weapon_ri_thunder_shield")
		and not meta.is_starting_weapon_unlocked(fy, "weapon_ri_fire_snake")
		and not meta.is_starting_weapon_unlocked(fy, "weapon_ri_sword_split_light"),
		"Fang Yuan extra and hidden starting Gu start locked")

	# 2. Verify zero-numerical-bonus guarantee
	var baseline_run := RUN_STATE.new(bt.defs, fy, "weapon_ri_moon_blade", "qingmao", 77, "standard")
	var base_stats: Dictionary = baseline_run.compute_stats()
	var base_essence: float = float(baseline_run.cult.get("zuida_zhenyuan", 0.0))

	# 3. Verify setup UI blocks locked arena, weapon, and difficulty with notice
	bt.start_setup()
	await process_frame
	desk.queue_redraw()
	await process_frame
	var orig_ar: int = bt.setup_arena
	var res_ar: String = bt.on_action("set_ar:2") # huanglong
	check(res_ar == "locked" and bt.setup_arena == orig_ar, "locked arena click is blocked in setup")
	var res_wp: String = bt.on_action("set_wp:2") # ice_blade
	check(res_wp == "locked" and bt.setup_weapon == 0, "locked starting weapon click is blocked in setup")
	var res_df: String = bt.on_action("set_difficulty:hard")
	check(res_df == "locked" and bt.setup_difficulty == "standard", "locked difficulty click is blocked in setup")
	var sws: Array = bt._starting_weapons_for(bt.defs.characters[0])
	check(sws.has("weapon_ri_fire_snake") and sws.has("weapon_ri_sword_split_light"),
		"Fang Yuan setup roster includes 2 hidden unlockable starting Gu")

	# 4. Simulate a victorious run on qingmao (standard) with rich milestones
	var run := RUN_STATE.new(bt.defs, fy, "weapon_ri_moon_blade", "qingmao", 88, "standard")
	run.wave = 20
	run.kills_total = 240
	run.cult["zhuanshu"] = 4
	run.cicada_uses = 1
	run.meta_wild_gu_refined = 1
	run.meta_orbit_refined = 1
	run.meta_orbit_extreme = 1
	run.meta_rough_opened = 10
	run.meta_bosses_slain = 4
	run.killer_moves.append({"id": "km_ri_blood_moon", "name": "血月"})
	var rep := meta.record_run_end(run, true)

	check(int(meta.stats["runs_played"]) == 1 and int(meta.stats["runs_won"]) == 1, "career run/win counts updated")
	check(int(meta.stats["total_kills"]) == 240 and int(meta.stats["bosses_slain"]) == 4, "kills and boss counts updated")
	check(meta.is_arena_unlocked("huanglong") and meta.is_arena_unlocked("white_bone"),
		"clearing qingmao unlocks huanglong and white_bone")
	check(meta.is_difficulty_unlocked("hard") and not meta.is_difficulty_unlocked("inferno"),
		"clearing standard unlocks hard but not inferno yet")
	check(meta.is_starting_weapon_unlocked(fy, "weapon_ri_ice_blade")
		and meta.is_starting_weapon_unlocked(fy, "weapon_ri_blood_moon")
		and meta.is_starting_weapon_unlocked(fy, "weapon_ri_thunder_shield"),
		"milestones unlock Fang Yuan ice_blade, blood_moon, and thunder_shield")
	check(not (rep["new_achievements"] as Array).is_empty() and not (rep["new_unlocks"] as Array).is_empty(),
		"end report lists newly earned achievements and unlocks")
	check(meta.achievements.has("clear_qingmao") and meta.achievements.has("rank_four")
		and meta.achievements.has("refine_master") and meta.achievements.has("stone_gambler")
		and meta.achievements.has("cicada_fate"),
		"all triggered milestone achievements granted")

	# 5. Title equip & persistence round-trip
	var titles := meta.available_titles()
	check(titles.has("逆流之人") and titles.has("四转豪雄"), "earned titles appear in available_titles")
	check(meta.equip_title("逆流之人") and meta.equipped_title == "逆流之人", "title equips cleanly")
	check(not meta.equip_title("不存在的称号"), "unearned title cannot be equipped")

	var reloaded := META_PROGRESS.new(test_meta_path)
	check(reloaded.load_data(true), "meta progress reloads from disk")
	check(reloaded.equipped_title == "逆流之人" and reloaded.is_difficulty_unlocked("hard")
		and int(reloaded.stats["total_kills"]) == 240 and reloaded.gu_codex_count() >= 1,
		"reloaded meta preserves title, unlocks, stats, and codex")

	# 6. Zero numerical difference AFTER unlocking milestones & equipping title
	var after_run := RUN_STATE.new(bt.defs, fy, "weapon_ri_moon_blade", "qingmao", 77, "standard")
	check(after_run.compute_stats() == base_stats
		and float(after_run.cult.get("zuida_zhenyuan", 0.0)) == base_essence,
		"meta progression and equipped title grant zero combat or essence stat bonuses")

	# 7. Codex discovery deduplication
	var before_codex := reloaded.gu_codex_count()
	reloaded.record_discoveries(after_run)
	check(reloaded.gu_codex_count() == before_codex, "discovering an already-seen Gu does not duplicate codex entry")

	# 8. Exercise Meta UI tabs, filters, pagers, unlock-all toggle, and end screen render
	desk._act("open_meta")
	check(bt.meta_ui.opened, "open_meta opens meta codex UI")
	for t in range(4):
		desk._act("meta_tab:%d" % t)
		desk.queue_redraw()
		await process_frame
		check(bt.meta_ui.tab == t and not desk.buttons.is_empty(), "meta tab %d renders cleanly" % t)
	desk._act("meta_tab:1")
	desk._act("meta_ach_page:1")
	check(bt.meta_ui.ach_page == 1, "achievement pager advances")
	desk._act("meta_tab:2")
	desk._act("meta_gu_filter:defense")
	check(bt.meta_ui.gu_filter == "defense" and bt.meta_ui.gu_page == 0, "gu codex role filter resets page")
	desk._act("meta_tab:0")
	desk._act("meta_toggle_unlock_all")
	check(meta.unlock_all and meta.is_arena_unlocked("hu_immortal") and meta.is_difficulty_unlocked("inferno"),
		"unlock-all toggle opens all arenas and difficulties")
	desk._act("meta_toggle_unlock_all")
	check(not meta.unlock_all and not meta.is_difficulty_unlocked("inferno"),
		"turning off unlock-all restores progression locks")

	# Back request closes meta UI
	desk._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not bt.meta_ui.opened, "back request closes meta UI")

	# Victory screen renders meta report cleanly
	bt.run = run
	run.awakening_pending = false
	bt.last_run_meta_report = rep
	bt.phase = bt.Phase.VICTORY
	# Existing fixture already issued the synthetic victory directly through
	# the meta API. Mark its UI envelope applied instead of queuing it anew.
	bt.meta_outbox = {"status": "applied", "event": bt.META_TX.make_event(run, run.meta_run_id, "survival", true, 20), "report": rep}
	bt.run_meta_settled = true
	desk.queue_redraw()
	await process_frame
	var has_meta_btn := false
	for b in desk.buttons:
		if str(b.get("action", "")) == "open_meta":
			has_meta_btn = true
			break
	check(has_meta_btn, "victory screen exposes open_meta button")

	# Safe reset requires confirm
	desk._act("open_meta")
	desk._act("meta_reset_arm")
	check(bt.meta_ui.reset_armed and int(meta.stats["runs_won"]) == 1, "reset arm does not wipe immediately")
	desk._act("meta_reset_confirm")
	check(not bt.meta_ui.reset_armed and int(meta.stats["runs_won"]) == 0 and not meta.is_difficulty_unlocked("hard"),
		"reset confirm wipes progress and restores initial locks")

	# Clean up test file
	for path in [test_meta_path, desk.save_path, desk.dungeon_save_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	desk.queue_free()
	await process_frame
	print("META_PROGRESSION checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
