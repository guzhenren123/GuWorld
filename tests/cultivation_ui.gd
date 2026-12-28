extends SceneTree

const Main = preload("res://app/main.tscn")
const State = preload("res://rules/brotato/run_state.gd")
const Cult = preload("res://rules/brotato/cultivation_v2.gd")
const Soul = preload("res://rules/brotato/soul_system.gd")
const Sim = preload("res://rules/brotato/arena_sim.gd")
const Book = preload("res://app/compendium/character_book.gd")
const Practice = preload("res://app/compendium/aperture_soul_tab.gd")
const Rewards = preload("res://app/compendium/rewards.gd")


# Observe the same strings, font sizes and baselines as the live folio, including
# individual lines laid out by draw_wrapped. Ignore the page behind an overlay.
class BookTheme extends "res://app/themes.gd":
	var pages := {}
	var lines: Array[Dictionary] = []

	func draw_book_folio(ui: CanvasItem, r: Rect2, tint := Color.WHITE) -> Dictionary:
		pages = super(ui, r, tint)
		lines.clear()
		return pages

	func txt(ui: CanvasItem, kind: String, pos: Vector2, s: String, fsize: int, col: Color) -> void:
		super(ui, kind, pos, s, fsize, col)
		if not pages.is_empty() and not s.is_empty():
			var length := font(kind).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
			var rect := Rect2(pos - Vector2(0, fsize * 0.8), Vector2(length, fsize))
			lines.append({"text": s, "rect": rect, "color": col})

	func shows(fragment: String, ink := Color.TRANSPARENT) -> bool:
		for line in lines:
			if fragment in line.text and (ink == Color.TRANSPARENT or ink == line.color):
				return true
		return false

var ui
var game
var checks := 0
var failures := 0
var capture := false
var paper := BookTheme.new()


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func key(code: int, shift := false) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = code
	ev.shift_pressed = shift
	ui._input(ev)


func button(id: String) -> Dictionary:
	for entry in ui.buttons:
		if entry.action == id:
			return entry
	return {}


func click(id: String) -> void:
	var b := button(id)
	check(b.get("enabled", false), "action available: " + id)
	if not b.get("enabled", false):
		return
	press(b.rect.get_center())


func press(point: Vector2, mouse_button := MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = point
	ev.button_index = mouse_button
	ev.pressed = true
	ui._input(ev)
	ev.pressed = false
	ui._input(ev)


func frame(label := "") -> void:
	paper.pages = {}
	paper.lines.clear()
	ui.queue_redraw()
	await process_frame
	await process_frame
	if capture and label != "":
		ui.art.finish_loading()
		ui.queue_redraw()
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png("user://practice-" + label + ".png") == OK, "capture " + label)
	var bounds: Rect2 = ui.get_viewport_rect()
	var prior: Array[Rect2] = []
	for b in ui.buttons:
		var rect: Rect2 = b.rect
		check(bounds.encloses(rect), label + " in viewport " + b.action)
		for other in prior:
			check(not other.has_point(rect.get_center()), label + " unobscured " + b.action)
		prior.append(rect)
	if game.has_study_overlay() or (game.phase_tag() == "shop" and game.comp_ui.tab in [1, 2]) or (game.phase_tag() == "levelup" and game.run.pending_perk_pick):
		check(not paper.lines.is_empty(), label + " printed folio")
		for i in paper.lines.size():
			var line := paper.lines[i]
			var r: Rect2 = line.rect
			if line.text == ui.info:
				check(not paper.pages.full.intersects(r), "system notice clears the open book")
				continue
			check(paper.pages.left.encloses(r) or paper.pages.right.encloses(r), label + " within a page: " + line.text)
			for j in i:
				var prev := paper.lines[j]
				if r.grow(-0.5).intersects(prev.rect.grow(-0.5)):
					check(false, "%s text overlap: %s / %s" % [label, line.text, prev.text])


func _run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	ui = Main.instantiate()
	root.add_child(ui)
	ui.set_physics_process(false)
	ui.set_process_input(false)
	ui.get_window().focus_exited.disconnect(ui._blur)
	ui.transition.enabled = false
	ui.bgm_player.enabled = false
	ui.combat_audio.enabled = false
	ui.save_path = "user://study-%d.tmp" % OS.get_process_id()
	game = ui.brotato
	paper.ensure_loaded()
	paper.config.preset = paper.DEFAULT_PRESET
	paper._rebuild_palette()
	game.th = paper
	game.start_new_run(1, 0, 0, 8117)
	if game.phase_tag() == "awaken":
		ui._act("awk_confirm")
	var run = game.run
	key(KEY_P)
	var time: float = game.sim.time_left
	game.tick(0.2, Vector2.ONE, true, Vector2.ZERO)
	check(not ui._battle_active() and game.sim.time_left == time, "the book freezes combat")
	await frame("battle-stats")
	for stat in run.STAT_ORDER:
		check(not button("study_stat:" + stat).is_empty(), "stat row " + stat)
	click("study_stat:stat_percent_damage")
	key(KEY_DOWN)
	check(game.study_stat == "stat_attack_speed", "arrows follow the printed columns")
	ui.notice("战斗提示")
	await frame()
	ui.info = ""
	key(KEY_TAB)
	check(ui.focus >= 0 and ui.buttons[ui.focus].action == "study_stat:stat_max_hp", "Tab starts at the first row")
	key(KEY_TAB, true)
	check(ui.focus >= 0 and ui.buttons[ui.focus].action == "study_close", "Shift+Tab wraps to close")
	key(KEY_F1)
	key(KEY_ESCAPE)
	check(game.has_study_overlay() and not game.tut_ui.tutorial_open, "help returns to the same page")
	key(KEY_ESCAPE)
	check(ui._battle_active(), "closing resumes play")
	key(KEY_ESCAPE)
	await frame()
	click("shop_stats")
	key(KEY_P)
	check(ui.paused, "closing leaves a manually paused wave paused")
	key(KEY_ESCAPE)
	run.gain_xp(run.xp_next)
	game.sim.time_left = 0
	game.step_wave(ui)
	if game.phase_tag() != "levelup":
		check(false, "wave completion opens rewards")
		quit(1)
		return
	var choice: Dictionary = run.levelup_choices[0]
	var expected: Dictionary = run.compute_stats({}, "", choice)
	await frame("upgrade")
	click("study_stat:" + str(choice.stat))
	await frame("reward-stats")
	key(KEY_1)
	check(run.pending_levelups == 1 and button("lvl_pick:0").is_empty(), "inspecting does not claim an upgrade")
	key(KEY_ESCAPE)
	key(KEY_1)
	check(run.pending_levelups == 0 and expected == run.compute_stats(), "preview matches the applied reward")
	await frame("insight")
	var path := str(run.insight_offers[0])
	key(KEY_1)
	check(game.phase_tag() == "shop" and game.comp_ui.sel_path == path, "insight choice focuses its talent tree")
	run.gold = 300
	run.soul.injury = 61
	run.soul.impurity = 48
	run.soul.value = 92
	run.cult.yali = 72
	run.cult.zhenyuan = 320
	run.stats_bonus.stat_dodge = 90
	await frame("shop")
	click("study_stat:stat_percent_damage")
	await frame("stats")
	var stats: Dictionary = run.compute_stats()
	for stat in run.STAT_ORDER:
		var ledger := State.StatLedger.new(stat)
		check(run.compute_stats({}, "", {}, ledger) == stats and ledger.total == stats[stat], "ledger reconciles " + stat)
	check(Book.effective(stats, "stat_dodge") == 65, "book shows the dodge cap")
	click("study_stat:stat_dodge")
	await frame("dodge-cap")
	check(paper.shows("按上限生效 65%"), "dodge cap explains the difference from the ledger")
	key(KEY_N)
	check(game.has_study_overlay() and game.phase_tag() == "shop", "no wave advance behind book")
	await frame()
	click("study_tab:1")
	await frame("aperture")
	var pos: Rect2 = button("apt_ess").rect
	click("apt_ess")
	await frame()
	check(button("apt_ess").rect == pos and run.gold == 290 and run.cult.zhenyuan == 420, "feedback never moves controls")
	click("apt_push")
	await frame()
	check(not button("apt_push").enabled and run.gold == 278, "one practice per wave")
	click("study_perks")
	await frame("codex")
	check(button("perk_pick:ningyuan").is_empty(), "preview does not grant a perk")
	key(KEY_ESCAPE)
	key(KEY_3)
	await frame("soul")
	check(not button("soul_refine").enabled, "injury blocks refinement")
	check(paper.shows("重伤，攻伐 -15%", paper.ui_text_color("health")), "injury is marked in health ink")
	check(paper.shows("开启第 2 攻击槽"), "preview highlights a newly opened slot")
	click("soul_tier:5")
	await frame()
	check(game.comp_ui.soul_preview == 5 and run.soul.value == 92, "viewing a tier is read-only")
	click("soul_soothe")
	await frame()
	check(run.soul.injury == 26 and button("soul_refine").enabled, "soothing unlocks refinement")
	click("soul_nourish")
	await frame("soul-advanced")
	check(run.attack_slot_cap() == 2 and not button("soul_refine").enabled, "second soul action unlocks slot and reaches limit")
	key(KEY_2)
	run.cult.jieduan = 4
	run.cult.xiulian_target = Cult.compute_xiulian_target(1, 4)
	run.cult.xiulian_current = run.cult.xiulian_target
	run.cult.breakthrough_invested = Cult.get_breakthrough_required(1) - 50
	run.cult.purified_essence = 50
	await frame("invest")
	check(not button("apt_break").enabled, "incomplete investment blocks promotion")
	click("apt_invest")
	await frame("ready")
	check(button("apt_break").enabled and run.cult.purified_essence < 50, "uses purified essence")
	var ready_gold: int = run.gold
	var ready_essence: float = run.cult.zhenyuan
	check(not button("apt_stab").enabled and not button("apt_invest").enabled, "a full pool needs no more investment")
	game.on_action("apt_invest")
	game.on_action("apt_stab")
	check(run.gold == ready_gold and run.cult.zhenyuan == ready_essence, "repeated commands preserve resources")
	click("apt_break")
	await frame("perks")
	check(game.phase_tag() == "levelup" and run.pending_perk_pick, "rank change immediately opens perk selection")
	key(KEY_F9)
	check(game.phase_tag() == "levelup" and game.run.pending_perk_pick, "autosave resumes perk choice")
	ui.info = ""
	key(KEY_1)
	check(game.phase_tag() == "shop" and game.comp_ui.tab == 1 and game.run.cult.perks.has("ningyuan"), "perk returns to aperture")
	await frame("advanced")
	for preset in ["ink_jade", "eyecare_bamboo", "obsidian_gold", "eyecare_paper"]:
		game.th.config.preset = preset
		game.th._rebuild_palette()
		var bg := paper.c("bg_card").srgb_to_linear().get_luminance() + 0.05
		var ink := paper.accent_ink().srgb_to_linear().get_luminance() + 0.05
		check(maxf(bg, ink) / minf(bg, ink) >= 4.5, "printed gains contrast with " + preset)
		key(KEY_2)
		await frame("aperture-" + preset)
		key(KEY_3)
		await frame("soul-" + preset)
		key(KEY_P)
		await frame("stats-" + preset)
		key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	check(game.comp_ui.tab == 0, "escape returns to the shop")
	key(KEY_N)
	check(game.phase_tag() == "wave" and game.run.wave == 2, "the next wave is playable")
	await _ordinary_run()
	if FileAccess.file_exists(ui.save_path):
		DirAccess.remove_absolute(ui.save_path)
	ui.queue_free()
	await process_frame
	print("CULTIVATION_UI checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _ordinary_run() -> void:
	paper.config.preset = paper.DEFAULT_PRESET
	paper._rebuild_palette()
	game.start_new_run(0, 0, 0, 1923)
	key(KEY_ENTER)
	game.sim.time_left = 0
	game.step_wave(ui)
	for i in 4:
		if game.phase_tag() != "levelup":
			break
		key(KEY_1)
	check(game.phase_tag() == "shop", "ordinary aptitude reaches camp")
	var run = game.run
	run.cult.zuida_zhenyuan = 440.0
	Cult.refresh_aptitude_grade(run.cult)
	run.cult.zhenyuan = 50.0
	run.gold = 0
	key(KEY_2)
	await frame("ordinary")
	check(paper.shows("丙等资质") and paper.shows("春秋蝉") and button("apt_suppress").is_empty(), "ordinary page shows natal Gu")
	for id in ["apt_push", "apt_ess", "apt_stab", "apt_invest", "apt_break"]:
		check(not button(id).enabled, "unavailable without funds or progress: " + id)
		press(button(id).rect.get_center())
	check(run.gold == 0 and run.cult.zhenyuan == 50, "disabled clicks never spend")
	check(paper.shows("还缺 10 元石") and paper.shows("还缺 12 元石"), "individual shortfalls")

	run.gold = 120
	run.cult.xiulian_current = run.cult.xiulian_target * 0.9
	check(run.add_item(Cult.LIQUOR_ITEM_IDS[0]), "equip matching liquor worm")
	run.cult.zhenyuan = 150
	await frame("ordinary-advance")
	check(paper.shows("静修后  中阶") and button("apt_purify").enabled, "preview overflow to next stage")
	click("apt_purify")
	await frame()
	check(Cult.get_purified_essence(run.cult) == 50 and not button("apt_purify").enabled, "purification needs another 100 normal essence")
	click("apt_push")
	await frame()
	check(run.cult.jieduan == 2 and is_equal_approx(run.cult.xiulian_current / run.cult.xiulian_target, 0.25), "overflow actually applied")
	click("apt_stab")
	await frame()
	check(run.gold == 94 and is_equal_approx(run.cult.stabilize_bonus, 0.1), "wall cost and bonus applied once")

	run.cult.jieduan = 4
	run.cult.xiulian_target = Cult.compute_xiulian_target(1, 4)
	run.cult.xiulian_current = run.cult.xiulian_target - 0.005
	run.cult.shop_cultivation_push_wave = false
	run.cult.zhenyuan = 50.0
	run.cult.purified_essence = 20.0
	var before: Dictionary = run.cult.duplicate(true)
	await frame("mixed-invest")
	check(button("apt_invest").enabled and not button("apt_push").enabled, "rounding at the threshold cannot charge for redundant practice")
	check(run.cult == before and paper.shows("耗20.0 精元、30.0 普元"), "mixed pools preview is exact and read-only")
	var quote := Cult.invest_breakthrough_essence(before, Practice.INVEST_AMOUNT, run.compute_stats().luck)
	click("apt_invest")
	await frame("empty-sea")
	check(run.cult == before and is_equal_approx(quote.equiv_spent, 78.0), "mixed preview matches real spending")
	check(not button("apt_invest").enabled and button("apt_ess").enabled and paper.shows("先温养补元"), "empty pool directs to recovery")
	click("apt_ess")
	await frame()
	check(button("apt_invest").enabled and run.cult.zhenyuan == 100, "recovery enables investment")
	await _soul_edges(run)
	await _late_run(run)


func _soul_edges(run: Object) -> void:
	run.soul.impurity = 65.0
	run.soul.injury = 45.98
	key(KEY_3)
	await frame()
	check(paper.shows("<60%") and not paper.shows("澄魂将致重伤"), "a fraction below heavy injury stays safe")
	run.soul.injury = Soul.INJURY_THRESHOLD - Soul.REFINE_RAW_INJURY_V2
	run.gold = 5
	await frame("soul-shortfall")
	var red := paper.ui_text_color("health")
	check(paper.shows("澄魂将致重伤", red) and paper.shows("还缺 13 元石"), "unaffordable refinement still shows its risk")
	check(not button("soul_refine").enabled, "cost blocks refinement")
	run.gold = 40
	var before: Dictionary = run.soul.duplicate(true)
	var damage := int(run.compute_stats().percent_damage)
	await frame("soul-risk")
	check(run.soul == before and paper.shows("澄魂将致重伤，攻伐 -15%", red), "exact threshold warns before spending")
	click("soul_refine")
	await frame()
	check(Soul.is_injured(run.soul) and run.gold == 22 and run.compute_stats().percent_damage == damage - 15, "risk applied once")
	check(paper.shows("解除重伤") and "重伤" in game.comp_ui.notice, "consequence and remedy visible")
	click("soul_soothe")
	await frame()
	check(not Soul.is_injured(run.soul) and run.gold == 6 and run.compute_stats().percent_damage == damage, "soothing restores attack")
	Soul.start_new_wave(run.soul)
	run.gold = 80
	run.soul.injury = 100
	run.soul.value = Soul.MAX_SOUL_V2 - 1
	await frame("soul-near-cap")
	check(paper.shows("5999 → 6000") and paper.shows("安魄后仍为重伤"), "caps and partial healing preview")
	click("soul_nourish")
	await frame("soul-max")
	check(not button("soul_nourish").enabled and run.soul.value == Soul.MAX_SOUL_V2, "soul cap is respected")


func _late_run(run: Object) -> void:
	run.cult.zhuanshu = 4
	run.cult.xiulian_target = Cult.compute_xiulian_target(4, 4)
	run.cult.xiulian_current = run.cult.xiulian_target
	run.cult.breakthrough_invested = Cult.get_breakthrough_required(4)
	run.cult.perks = ["ningyuan", "houji", "yizhan"]
	key(KEY_2)
	await frame()
	click("apt_break")
	await frame("last-perk")
	check(button("perk_pick:houji").is_empty() and Rewards.pick_action(run, 0) == "perk_pick:yongquan", "only unlearned perks are numbered")
	key(KEY_1)
	await frame("fifth-rank")
	check(run.cult.zhuanshu == 5 and run.cult.perks.has("yongquan") and paper.shows("涌泉窍"), "last perk is listed at rank five")
	check(button("apt_invest").is_empty() and button("apt_break").is_empty() and button("apt_stab").is_empty(), "rank five retires breakthrough controls")
	check(button("apt_push").enabled and paper.shows("熟练度"), "rank five can still advance stages")
	click("go_path")
	check(game.comp_ui.tab == 3 and game.comp_ui.sel_path == run.cult.main_path, "rank five can reach main path")
	key(KEY_2)
	run.cult.jieduan = 4
	run.cult.xiulian_target = Cult.compute_xiulian_target(5, 4)
	run.cult.xiulian_current = run.cult.xiulian_target
	await frame("fifth-peak")
	check(not button("apt_push").enabled and paper.shows("五转巅峰圆满") and paper.shows("/ 5000"), "peak shows the final proficiency cap")
	for id in ["weapon_ri_three_claw_water_dragon", "weapon_ri_spiral_water_arrow", "weapon_ri_sword_split_light",
			"item_ri_back_armor_gu", "item_ri_arm_bone_wings_gu", "item_ri_control_water"]:
		check(run.add_weapon(id, 3), "fill late-game slot: " + id)
	for id in ["item_ri_giant_spirit_will_gu", "item_ri_revolving_heel_gu", "item_ri_sword_edge_guide_gu"]:
		check(run.add_item(id), "late-game attack speed bonus: " + id)
	run.stats_bonus.stat_attack_speed = 32
	run.stats_bonus.stat_armor = 18
	run.stats_bonus.stat_hp_regeneration = 4
	run.stats_bonus.stat_percent_damage = 28
	var ledger := State.StatLedger.new("stat_attack_speed")
	var stats: Dictionary = run.compute_stats({}, "", {}, ledger)
	check(ledger.sources.get("巨灵意蛊") == 12 and ledger.sources.get("旋踵蛊") == 13 and ledger.total == stats.stat_attack_speed, "individual Gu contributions reconcile")
	# The equipped water Gu also give +2 regeneration through synergy.
	check(Sim.armor_damage_multiplier(stats) == 0.5 and Sim.hp_regen_rate(stats) == 2.5, "book uses combat calculations")
	check(is_equal_approx(Sim.lifesteal_chance({"lifesteal": 45}, {}), 0.65), "lifesteal probability cap")
	check(Rewards._impact(run, stats, run.compute_stats({}, "", {"stat": "stat_armor", "value": 3}), "stat_armor", 3) == "承伤 50.0% → 46.2%", "armor upgrade compares actual damage taken")
	key(KEY_1)
	root.size = Vector2i(960, 600)
	await frame("narrow-shop")
	if capture:
		check(root.size == Vector2i(960, 600) and ui.get_viewport_rect().size == Vector2(1280, 800), "narrow window preserves the logic canvas")
	check(not button("sel_w:6").is_empty(), "all seven equipment slots fit")
	click("study_stat:stat_attack_speed")
	await frame("narrow-stats")
	check(paper.shows("巨灵意蛊") and paper.shows("旋踵蛊") and paper.shows("引锋蛊"), "each contributing Gu is named")
	for slot in run.find_role_slots("attack"):
		check(paper.shows(run.defs.weapons_by_id[run.weapons[slot].id].name), "attack name printed in full")
		check(paper.shows("间隔 %.2f 秒" % run.effective_weapon_stats(slot, stats).cooldown), "individual cooldown printed")
	for stat in run.STAT_ORDER:
		click("study_stat:" + stat)
		await frame("narrow-" + stat if stat in ["stat_percent_damage", "stat_speed"] else "")
		check(paper.shows(run.STAT_NAMES[stat]) and paper.shows("属性来源"), "narrow details: " + stat)
	press(Vector2(100, 100), MOUSE_BUTTON_RIGHT)
	check(not game.has_study_overlay(), "right click closes the book")
	key(KEY_2)
	await frame("narrow-aperture")
	key(KEY_E)
	await frame("narrow-soul")
	check(game.comp_ui.tab == 2 and paper.shows("四个攻击槽已全开"), "next page reaches all slots")
	key(KEY_Q)
	check(game.comp_ui.tab == 1, "previous page returns to aperture")
	key(KEY_N)
	check(game.phase_tag() == "wave", "late game can return to battle")
