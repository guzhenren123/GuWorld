extends SceneTree

const Main = preload("res://app/main.tscn")
const BookTheme = preload("res://tests/folio_theme.gd")
const Cult = preload("res://rules/brotato/cultivation_v2.gd")
const Soul = preload("res://rules/brotato/soul_system.gd")
const Refine = preload("res://rules/brotato/refinement_system.gd")
const Style = preload("res://app/expedition_style.gd")
const Save = preload("res://adapters/save.gd")
const DEFENSE := "item_ri_fish_scale_gu"
const SPARE := "item_ri_white_jade_gu"
const PRESETS := ["michangsheng", "ink_jade", "eyecare_bamboo", "obsidian_gold", "eyecare_paper"]

var ui
var game
var paper := BookTheme.new()
var checks := 0
var failures := 0
var capture := false


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = code
	ui._input(ev)


func button(id: String) -> Dictionary:
	for entry in ui.buttons:
		if entry.action == id:
			return entry
	return {}


func click(id: String) -> void:
	var b := button(id)
	check(not b.is_empty(), "button exists: " + id)
	if b.is_empty():
		return
	check(bool(b.get("enabled", false)), "button enabled: " + id)
	if not b.get("enabled", false):
		return
	press(b.rect.get_center())


func press(point: Vector2, index := MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = point
	ev.button_index = index
	ev.pressed = true
	ui._input(ev)
	ev.pressed = false
	ui._input(ev)


func mouse(point: Vector2, down: bool, emulated := false) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = point
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	if emulated:
		ev.device = InputEvent.DEVICE_ID_EMULATION
	ui._input(ev)


func move(point: Vector2, finger := -1) -> void:
	if finger < 0:
		var ev := InputEventMouseMotion.new()
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT
		ev.position = point
		ui._input(ev)
	else:
		var ev := InputEventScreenDrag.new()
		ev.index = finger
		ev.position = point
		ui._input(ev)


func touch(point: Vector2, finger: int, down: bool, canceled := false) -> void:
	var ev := InputEventScreenTouch.new()
	ev.position = point
	ev.index = finger
	ev.pressed = down
	ev.canceled = canceled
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
		var image := root.get_texture().get_image()
		check(image.get_size() == root.size, label + " rendered at window size")
		check(image.save_png("user://expedition-" + label + ".png") == OK, "capture " + label)
	var canvas: Vector2 = ui.get_viewport_rect().size
	check(canvas.x >= 1279.9 and canvas.y >= 799.9, label + " minimum logical canvas")
	if root.size in [Vector2i(1280, 800), Vector2i(960, 600)]:
		check(canvas.is_equal_approx(Vector2(1280, 800)), label + " 16:10 logical canvas")
	check(game.has_study_overlay() and paper.shows("行旅卷"), label + " foreground scroll")
	if paper.pages.is_empty():
		return
	var bounds: Rect2 = paper.pages.full
	for i in ui.buttons.size():
		var entry: Dictionary = ui.buttons[i]
		var rect: Rect2 = entry.rect
		check(bounds.encloses(rect), label + " button on paper: " + str(entry.action))
		for j in i:
			var other: Dictionary = ui.buttons[j]
			if other.rect.intersects(rect.grow(-0.5)):
				check(false, "%s button overlap: %s / %s" % [label, other.action, entry.action])
	for i in paper.lines.size():
		var line := paper.lines[i]
		if line.text == ui.info:
			continue
		check(paper.within_page(line.rect), label + " text on paper: " + line.text)
		var conflict := paper.overlaps(i)
		if not conflict.is_empty():
			check(false, label + " " + conflict)
		for b in ui.buttons:
			if b.rect.intersects(line.rect.grow(-0.5)) and not b.rect.grow(1).encloses(line.rect):
				check(false, "%s text crosses button: %s / %s" % [label, line.text, b.action])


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
	root.size = Vector2i(1280, 800)
	ui.save_path = "user://expedition-%d.tmp" % OS.get_process_id()
	game = ui.brotato
	paper.ensure_loaded()
	paper.config.preset = paper.DEFAULT_PRESET
	paper._rebuild_palette()
	game.th = paper
	game.start_new_run(1, 0, 0, 1407)
	if game.phase_tag() == "awaken":
		ui._act("awk_confirm")
	game.phase = game.Phase.SHOP
	game.expedition.reset()
	var run = game.run
	run.gold = 126
	run.soul.value = 80.0
	run.soul.impurity = 20.0
	run.cult.zhenyuan = 320.0
	Refine.add_materials(run.refinement, {"mortal": 12, "spirit": 3, "rare": 1})
	Refine.add_dao_material(run.refinement, "ice", 2)
	for id in ["item_ri_liquor_bitter_wine", "item_ri_liquor_seven_spices", "item_ri_liquor_worm_1", "item_ri_arm_bone_wings_gu", "item_ri_control_water"]:
		check(run.add_item(id), "inventory sample " + id)
	key(KEY_I)
	await frame("inventory")
	check(game.study_page == "inventory", "I opens inventory")
	check(not button("exp_close").is_empty(), "inventory has close")
	check(not button("exp_tab:0").is_empty() and not button("exp_tab:2").is_empty() and not button("exp_tab:3").is_empty(), "inventory has all four pages")
	check(not button("exp_select:weapon:0").is_empty(), "equipped Gu is in bag")
	click("exp_select:weapon:0")
	await frame()
	check(game.expedition.selected_key == "weapon:0", "inventory selection updates detail")
	check(run.add_weapon(DEFENSE), "defense Gu can be equipped for slot identity test")
	await frame()
	click("exp_slot:1")
	await frame("locked-slot")
	check(game.expedition.selected_key == "attack_slot:1", "locked attack slot keeps its own row identity")
	check(not button("exp_jump:soul").is_empty(), "locked attack slot offers soul preview")
	click("exp_jump:soul")
	await frame("soul-from-slot")
	check(game.study_page == "cultivation" and game.expedition.page == 2 and game.expedition.practice_mode == "soul", "locked slot jumps to soul page")
	check(not button("exp_return").is_empty(), "soul page offers return to source slot")
	click("exp_return")
	await frame()
	check(game.study_page == "inventory" and game.expedition.page == 1 and game.expedition.selected_key == "attack_slot:1",
		"return restores inventory page and locked slot")
	await _unlock_and_equip(run)
	await _drag_and_equip(run)
	key(KEY_U)
	await frame()
	check(game.study_page == "cultivation" and game.expedition.page == 2, "U switches to cultivation")
	check(not button("exp_practice:aperture").is_empty(), "cultivation has aperture mode")
	click("exp_practice:aperture")
	var gold := int(run.gold)
	var before: Dictionary = run.cult.duplicate(true)
	await frame("aperture")
	check(not button("apt_push").is_empty() and not button("apt_ess").is_empty(), "aperture actions are exposed")
	check(before == run.cult and run.gold == gold, "aperture previews preserve resources")
	check(paper.shows("静修 · %d 元石" % run.CULTIVATION_COST) and paper.shows("温养 · %d 元石" % run.ESSENCE_RESTORE_COST), "prices visible before confirmation")
	click("apt_push")
	await frame()
	check(run.gold == gold - run.CULTIVATION_COST and run.cult.shop_cultivation_push_wave and not button("apt_push").enabled, "one confirmed push per wave")
	click("apt_ess")
	await frame()
	check(run.gold == gold - run.CULTIVATION_COST - run.ESSENCE_RESTORE_COST and run.cult.zhenyuan == before.zhenyuan + run.ESSENCE_RESTORE_GAIN, "recovery uses exactly the displayed price")
	key(KEY_Q)
	await frame()
	check(game.study_page == "inventory", "Q cycles to previous page")
	key(KEY_E)
	await frame()
	check(game.study_page == "cultivation", "E cycles to next page")
	key(KEY_ESCAPE)
	check(not game.has_study_overlay(), "Esc closes expedition book")
	await _combat_and_navigation(run)
	await _themes_and_inventory(run)
	await _breakthrough(run)
	if FileAccess.file_exists(ui.save_path):
		DirAccess.remove_absolute(ui.save_path)
	ui.queue_free()
	await process_frame
	print("EXPEDITION_UI checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _unlock_and_equip(run) -> void:
	var gold := int(run.gold)
	var before: Dictionary = run.soul.duplicate(true)
	click("exp_jump:soul")
	await frame()
	key(KEY_RIGHT)
	await frame("tier")
	check(button("soul_nourish").is_empty() and not button("exp_soul:back").is_empty(), "tier inspection hides confirmation")
	click("exp_soul:back")
	await frame()
	check(run.gold == gold and run.soul == before and paper.shows("开启第 2 攻槽"), "preview shows unlock without committing")
	click("soul_nourish")
	await frame("soul-receipt")
	check(run.soul.value == 102 and run.gold == gold - Soul.NOURISH_PRICE_V2 and run.soul.shop_ops_wave == 1, "soul confirmation from slot commits once")
	check(not button("soul_nourish").enabled and paper.shows("已施行"), "receipt prevents accidental double charge")
	click("exp_return")
	await frame("open-slot")
	check(game.expedition.selected_key == "attack_slot:1" and button("exp_jump:soul").is_empty(), "opened attack slot stays selected")
	check(run.add_item(DEFENSE), "occupied defense sends spare to bag")
	check(run.sell_weapon(run.find_role_slot("defense")).ok, "open a utility slot")
	gold = run.gold
	await frame()
	click("exp_select:item:" + DEFENSE)
	await frame("reserve")
	check(run.items.get(DEFENSE, 0) == 1 and run.find_role_slot("defense") == -1, "selection only previews")
	click("exp_equip:" + DEFENSE)
	await frame("equipped")
	check(not run.items.has(DEFENSE) and run.find_role_slot("defense") >= 0 and run.gold == gold, "reserve moves once without any charge")
	check(game.expedition.selected_key == "weapon:%d" % run.find_role_slot("defense") and paper.shows("已装防御槽"), "detail follows new equipment")


func _drag_and_equip(run) -> void:
	var book = game.expedition
	check(run.add_item(SPARE, 2), "two spare defense Gu")
	ui.art.enabled = false
	await frame("geometry-stacks")
	check(paper.shows("×2"), "reduced-art initials leave space for stack counts")
	ui.art.enabled = true
	await frame()
	var source: Vector2 = button("exp_select:item:" + SPARE).rect.get_center()
	var defense: Vector2 = book.slot_rects.defense.get_center()
	var before: Dictionary = run.snapshot()
	for action in ["exp_select:weapon:0", "exp_select:item:item_ri_liquor_bitter_wine", "exp_select:material:mortal"]:
		mouse(button(action).rect.get_center(), true)
		move(defense)
		mouse(defense, false)
		check(book.drag_id == "" and run.snapshot() == before, action + " is not a spare Gu")
		await frame()
	mouse(source, true)
	move(source + Vector2(3, 2))
	check(not book.dragging and book.selected_key == "item:" + SPARE, "small pointer jitter only selects")
	mouse(source, false)
	await frame()
	check(not button("exp_equip:" + SPARE).enabled and paper.shows("防御槽已占用"), "occupied status before dragging")
	mouse(source, true)
	move(defense)
	await frame("drag-occupied")
	check(book.dragging and paper.shows("无法装配"), "occupied slot is marked while dragging")
	mouse(defense, false)
	check(run.snapshot() == before and not book.dragging, "occupied drop keeps both Gu and their state")
	check(run.sell_weapon(run.find_role_slot("defense")).ok, "free defense for drag")
	await frame()
	source = button("exp_select:item:" + SPARE).rect.get_center()
	before = run.snapshot()
	var wrong: Vector2 = book.slot_rects.movement.get_center()
	var locked: Vector2 = button("exp_slot:2").rect.get_center()
	var close: Vector2 = button("exp_close").rect.get_center()
	for point in [wrong, locked, close, Vector2.ZERO]:
		mouse(source, true)
		move(point)
		mouse(point, false)
		check(game.study_page == "inventory" and book.selected_key == "item:" + SPARE and run.snapshot() == before,
			"wrong slot, close button or outside drop does not click through or equip")
		await frame()
		check(paper.shows("只能装入防御槽") == (point in [wrong, locked]), "drop feedback follows the current attempt")
	for cancel in ["esc", "right", "back", "blur", "settings", "page", "close", "pause", "perk", "phase"]:
		mouse(source, true)
		move(defense)
		check(book.dragging, cancel + " begins on reserve")
		match cancel:
			"esc": key(KEY_ESCAPE)
			"right": press(defense, MOUSE_BUTTON_RIGHT)
			"back": ui._handle_back_request()
			"blur": ui._blur()
			"settings": key(KEY_F10)
			"page": key(KEY_P)
			"close": key(KEY_I)
			"pause": ui._handle_app_paused()
			"perk": run.pending_perk_pick = true
			"phase": game.phase = game.Phase.LEVELUP
		mouse(defense, false)
		if cancel == "settings":
			check(game.tut_ui.settings_open, "settings open during drag")
			key(KEY_F10)
		elif cancel in ["page", "close"]:
			key(KEY_I)
		game.phase = game.Phase.SHOP
		run.pending_perk_pick = false
		check(game.study_page == "inventory" and book.drag_id == "" and not ui.mouse_blocked and run.snapshot() == before,
			cancel + " cancels the pending drop without changing inventory")
		await frame()
	root.size = Vector2i(960, 600)
	for preset in PRESETS:
		paper.config.preset = preset
		paper._rebuild_palette()
		await frame()
		touch(button("exp_select:item:" + SPARE).rect.get_center(), 0, true)
		move(book.slot_rects.defense.get_center(), 0)
		await frame("drag-960-" + preset)
		check(paper.shows("松开装配") and run.snapshot() == before, "narrow touch preview " + preset)
		touch(Vector2.ZERO, 0, false)
	paper.config.preset = paper.DEFAULT_PRESET
	paper._rebuild_palette()
	root.size = Vector2i(1280, 800)
	await frame()
	mouse(source, true)
	move(defense)
	check(run.add_weapon(DEFENSE), "another operation fills defense during drag")
	before = run.snapshot()
	mouse(defense, false)
	check(run.snapshot() == before, "release checks the live slot, not the last preview")
	check(run.sell_weapon(run.find_role_slot("defense")).ok, "free the slot again")
	before = run.snapshot()
	await frame()
	mouse(source, true)
	move(source + Vector2(20, 0))
	await frame("drag-start")
	check(book.dragging and paper.shows("拖至此处") and run.snapshot() == before, "drag previews an empty matching slot")
	move(defense)
	await frame("drag")
	check(paper.shows("松开装配") and run.snapshot() == before, "hover is a preview only")
	mouse(defense, false)
	mouse(defense, false)
	await frame("drag-equipped")
	var slot: int = run.find_role_slot("defense")
	check(slot >= 0 and run.weapons[slot].id == SPARE and run.items[SPARE] == 1 and run.gold == before.gold,
		"exactly one Gu moves without a charge even on repeated release")
	check(book.selected_key == "weapon:%d" % slot and book.drag_id == "" and not ui.mouse_blocked and paper.shows("已装入防御槽"),
		"focus and confirmation follow the dropped Gu")
	var saved: Dictionary = Save.read_data(ui.save_path)
	check(saved.run.weapons == run.weapons and saved.run.items == run.items, "successful drop autosaves the resulting loadout")

	var wings := "item_ri_lightning_wing_gu"
	check(run.add_item(wings) and run.sell_weapon(run.find_role_slot("movement")).ok, "spare movement Gu")
	await frame()
	source = button("exp_select:item:" + wings).rect.get_center()
	var target: Vector2 = book.slot_rects.movement.get_center()
	before = run.snapshot()
	mouse(source, true, true)
	touch(source, 2, true)
	check(book.drag_touch == 2, "synthetic mouse press before the touch cannot steal the gesture")
	move(target, 2)
	mouse(target, false, true)
	touch(target, 2, false, true)
	check(book.drag_id == "" and ui.pointer == Vector2(-1, -1) and run.snapshot() == before, "OS touch cancellation is not a drop")
	await frame()
	touch(source, 2, true)
	mouse(source, true, true)
	move(target, 2)
	touch(close, 3, true)
	touch(target, 3, false)
	mouse(target, false, true)
	check(book.dragging and ui.pointer == target and game.study_page == "inventory" and run.snapshot() == before,
		"another finger or emulated mouse cannot release or move the preview")
	touch(target, 2, false)
	mouse(target, false, true)
	check(run.find_role_slot("movement") >= 0 and not run.items.has(wings) and run.gold == before.gold,
		"original finger equips the movement Gu")
	var control := "item_ri_control_water"
	check(run.add_item(control) and run.sell_weapon(run.find_role_slot("control")).ok, "spare control Gu")
	await frame()
	source = button("exp_select:item:" + control).rect.get_center()
	target = book.slot_rects.control.get_center()
	mouse(source, true)
	move(target)
	check(run.remove_item(control), "reserve consumed while dragging")
	before = run.snapshot()
	mouse(target, false)
	check(run.snapshot() == before, "release rechecks available stock")
	check(run.add_item(control, 2) and run.sell_weapon(run.find_role_slot("control")).ok, "restore spare control Gu")
	await frame()
	source = button("exp_select:item:" + control).rect.get_center()
	mouse(source, true)
	mouse(target, false)
	check(run.find_role_slot("control") >= 0 and not run.items.has(control), "fast drop before redrawing uses actual slot geometry")
	await frame()


func _combat_and_navigation(run) -> void:
	game._begin_wave()
	var before_time: float = game.sim.time_left
	var gold := int(run.gold)
	key(KEY_I)
	await frame("battle-inventory")
	game.tick(0.5, Vector2.ONE, true, Vector2.ZERO)
	check(not ui._battle_active() and game.sim.time_left == before_time, "inventory freezes battle")
	var source: Vector2 = button("exp_select:item:" + SPARE).rect.get_center()
	var target: Vector2 = game.expedition.slot_rects.defense.get_center()
	mouse(source, true)
	move(target)
	check(game.expedition.drag_id == "", "read-only inventory does not start a gesture")
	mouse(target, false)
	await frame()
	check(not button("exp_equip:" + SPARE).enabled and run.items[SPARE] == 1, "battle allows reserve selection only")
	click("exp_slot:2")
	await frame()
	check(paper.shows("千人魂") and paper.shows("700"), "later slots show their own threshold")
	click("exp_jump:soul")
	await frame()
	press(button("soul_nourish").rect.get_center())
	check(run.gold == gold and run.soul.shop_ops_wave == 0, "read-only soul confirmation is blocked")
	click("exp_practice:aperture")
	await frame("battle-aperture")
	check(not button("apt_push").enabled and not button("apt_ess").enabled, "combat aperture is read only")
	key(KEY_SPACE)
	press(Vector2(400, 440), MOUSE_BUTTON_RIGHT)
	check(not game.has_study_overlay() and game.expedition.return_context.is_empty(), "right click clears jump source")
	check(not game.pending_dash and not game.pending_right_skill.is_finite() and ui._battle_active(), "closing input does not trigger combat")
	game.phase = game.Phase.SHOP
	key(KEY_I)
	await frame()
	key(KEY_P)
	await frame("stats")
	check(game.study_page == "stats", "P changes inventory to attributes")
	click("exp_tab:1")
	await frame()
	check(game.study_page == "inventory", "attributes has the same inventory tab")
	key(KEY_Q)
	key(KEY_Q)
	check(game.study_page == "killer", "Q wraps from attributes")
	key(KEY_Q)
	check(game.study_page == "cultivation", "Q reaches cultivation from the canvas")
	key(KEY_E)
	check(game.study_page == "killer", "E reaches the canvas from cultivation")
	key(KEY_E)
	check(game.study_page == "stats", "E wraps from the canvas")
	key(KEY_I)
	check(game.study_page == "inventory", "I changes attributes to inventory")


func _themes_and_inventory(run) -> void:
	var original_order: Array = run.weapons.duplicate(true)
	var long_name := "青茅山古月一族月道传承（封存蛊胚）"
	run.refinement.embryos.append({"id": "test", "name": long_name, "completed_slots": 2, "progress": 34, "recipe_id": ""})
	await frame()
	click("exp_select:embryo:test")
	await frame("long-name")
	check(paper.shows("青茅山古月一族") and paper.shows("蛊胚）"), "full item name survives grid abbreviation")
	click("exp_filter:quest")
	await frame("empty")
	check(paper.shows("此分类暂无物品"), "empty selection does not keep stale details")
	click("exp_filter:all")
	await frame()
	for i in 38:
		run.rough_stones.append(run.make_rough_stone("middle"))
	await frame()
	click("exp_filter:other")
	await frame()
	click("exp_sort:name")
	await frame()
	press(game.expedition.grid_area.get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	await frame("scroll")
	check(game.expedition.inventory_scroll == 1, "wheel scrolls one inventory row")
	click("exp_slot:2")
	await frame()
	click("exp_jump:soul")
	await frame()
	click("exp_return")
	await frame()
	check(game.expedition.selected_key == "attack_slot:2" and game.expedition.inventory_scroll == 1 and game.expedition.inventory_sort == "name" and game.expedition.inventory_filter == "other", "cross-page return preserves grid and source")
	click("exp_sort:recent")
	await frame()
	click("exp_select:stone:0")
	for i in 5:
		key(KEY_DOWN)
	await frame()
	check(game.expedition.inventory_scroll == 1 and game.expedition.selected_key == "stone:30" and not button("exp_select:stone:30").is_empty(), "keyboard selection scrolls into view")
	check(original_order == run.weapons, "sorting and scrolling preserve real slots")
	run.rough_stones.clear()
	run.refinement.embryos.clear()
	click("exp_filter:all")
	for window_size in [Vector2i(1600, 900), Vector2i(1280, 800), Vector2i(960, 600)]:
		root.size = window_size
		for preset in PRESETS:
			if window_size.x == 1600 and preset != paper.DEFAULT_PRESET:
				continue
			paper.config.preset = preset
			paper._rebuild_palette()
			var suffix := "-%d-%s" % [window_size.x, preset]
			var ink := paper.c("btn_on_accent").srgb_to_linear().get_luminance() + 0.05
			var fill := Style.primary_fill(paper).srgb_to_linear().get_luminance() + 0.05
			check(maxf(ink, fill) / minf(ink, fill) >= 4.5, "confirmation label contrast" + suffix)
			await frame("inventory" + suffix)
			if capture:
				check(root.size == window_size, "window matches " + suffix)
			click("exp_tab:2")
			await frame("soul" + suffix)
			click("exp_practice:aperture")
			await frame("aperture" + suffix)
			click("exp_tab:0")
			await frame("stats" + suffix)
			click("exp_tab:1")
	paper.config.preset = paper.DEFAULT_PRESET
	paper._rebuild_palette()
	var fonts := paper._fonts.duplicate()
	for kind in ["body", "bold", "brush"]:
		var larger := FontVariation.new()
		larger.base_font = fonts[kind]
		larger.variation_transform = Transform2D.IDENTITY.scaled(Vector2(1.1, 1.1))
		larger.spacing_glyph = 1
		paper._fonts[kind] = larger
	await frame("large-font-inventory")
	click("exp_slot:2")
	await frame()
	click("exp_jump:soul")
	await frame("large-font-soul")
	click("exp_practice:aperture")
	await frame("large-font-aperture")
	click("exp_tab:0")
	await frame("large-font-stats")
	paper._fonts = fonts


func _breakthrough(run) -> void:
	run.cult.jieduan = 4
	run.cult.xiulian_target = Cult.compute_xiulian_target(1, 4)
	run.cult.xiulian_current = run.cult.xiulian_target
	run.cult.breakthrough_invested = Cult.get_breakthrough_required(1) - 50
	run.cult.purified_essence = 50
	var before: Dictionary = run.cult.duplicate(true)
	key(KEY_U)
	await frame()
	click("exp_practice:aperture")
	await frame("invest")
	check(run.cult == before and paper.shows("余真元") and not button("apt_break").enabled, "investment preview preserves resources")
	click("apt_invest")
	await frame("ready")
	check(button("apt_break").enabled and not button("apt_invest").enabled and run.cult.purified_essence < 50, "confirm investment unlocks promotion")
	click("apt_break")
	check(not game.has_study_overlay() and game.phase_tag() == "levelup" and run.pending_perk_pick, "promotion opens mandatory perk selection")
