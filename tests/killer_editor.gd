extends SceneTree

const Main = preload("res://app/main.tscn")
const Paper = preload("res://tests/folio_theme.gd")
const FIRE := "weapon_ri_fire_snake"
const ICE := "weapon_ri_ice_blade"
const WIND := "item_ri_fierce_wind_gu"
const TIME := "item_ri_time_support_gu"
const SPACE := "item_ri_space_support_gu"
const THUNDER := "item_ri_light_focus_gu"
const LOTUS := "item_ri_heavenly_essence_lotus"
const WATER := "item_ri_control_water"
const DASH := "item_ri_space_focus_gu"
const PRESETS := ["michangsheng", "ink_jade", "eyecare_bamboo", "obsidian_gold", "eyecare_paper"]

var ui
var game
var paper := Paper.new()
var capture := false
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(pass_test: bool, label: String) -> void:
	checks += 1
	if not pass_test:
		failures += 1
		print("FAIL: ", label)


func frame(label := "") -> void:
	paper.pages.clear()
	paper.lines.clear()
	ui.queue_redraw()
	await process_frame
	# In headless runs the previous frame normally contains the requested
	# redraw. Entering the sheet or returning from a capture may need one more.
	if game.study_page == "killer" and paper.pages.is_empty():
		await process_frame
	if capture and label != "":
		ui.art.finish_loading()
		ui.queue_redraw()
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		check(image.save_png("user://weave-" + label + ".png") == OK, "capture " + label)
	if game.study_page != "killer":
		return
	check(paper.shows("行旅卷") and paper.shows("杀招推演") and game.expedition.page == 3, label + " visible scroll")
	if paper.pages.is_empty():
		return
	var buttons: Array = ui.buttons
	for i in buttons.size():
		var b: Dictionary = buttons[i]
		check(paper.pages.full.encloses(b.rect), label + " out-of-page control: " + b.action)
		for j in i:
			if buttons[j].rect.intersects(b.rect.grow(-0.5)):
				check(false, "%s control overlap: %s / %s" % [label, buttons[j].action, b.action])
	for i in paper.lines.size():
		var line: Dictionary = paper.lines[i]
		if line.text == ui.info:
			continue
		check(paper.within_page(line.rect), label + " out-of-page text: " + line.text)
		var conflict := paper.overlaps(i)
		if not conflict.is_empty():
			check(false, label + " " + conflict)
		for b in buttons:
			if b.rect.intersects(line.rect.grow(-0.5)) and not b.rect.grow(1).encloses(line.rect):
				check(false, "%s crosses control: %s / %s" % [label, line.text, b.action])


func key(code: int, ctrl := false, shift := false) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = code
	ev.ctrl_pressed = ctrl
	ev.shift_pressed = shift
	ui._input(ev)


func button(id: String) -> Dictionary:
	for b in ui.buttons:
		if b.action == id:
			return b
	return {}


func click(id: String, index := MOUSE_BUTTON_LEFT, to: Variant = "") -> void:
	var b := button(id)
	check(not b.is_empty() and b.get("enabled", false), "click enabled: " + id)
	if b.is_empty():
		return
	var ev := InputEventMouseButton.new()
	ev.position = b.rect.get_center()
	ev.button_index = index
	ev.pressed = true
	ui._input(ev)
	if to is Vector2 or to != "":
		if to is String:
			var target := button(to)
			check(not target.is_empty(), "drop target: " + to)
			to = target.rect.get_center() if not target.is_empty() else Vector2.ZERO
		var motion := InputEventMouseMotion.new()
		motion.position = to
		ui._input(motion)
		ev.position = motion.position
	ev.pressed = false
	ui._input(ev)
	ui.pointer = Vector2(-1, -1)


func add_gu(id: String, pos: Variant = "") -> void:
	if button("weave:add:" + id).is_empty():
		click("weave:page:1" if game.expedition.killer.page == 0 else "weave:page:0")
		await frame()
	click("weave:add:" + id, MOUSE_BUTTON_LEFT, pos)
	await frame()


func wire(a: int, b: int) -> void:
	click("weave:port:%d" % a, MOUSE_BUTTON_LEFT, "weave:pick:%d" % b)
	await frame()


func tap_line(at: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = at
	ev.pressed = true
	ui._input(ev)
	ev.pressed = false
	ui._input(ev)
	ui.pointer = Vector2(-1, -1)


func _splice(linked: Dictionary, at: Vector2) -> void:
	var editor = game.expedition.killer
	var before: Dictionary = game.run.snapshot()
	var depth: int = editor.history[0].size()
	tap_line(at)
	await frame("insert")
	check(editor.inserting == [1, 0] and paper.shows("选蛊插入") and paper.shows("断线"), "tap an arrow to insert or cut")
	click("weave:filter:2")
	await frame()
	check(editor.inserting == [1, 0] and paper.shows("插入"), "filter keeps the insertion target")
	ui.pointer = button("weave:add:" + TIME).rect.get_center()
	await frame("insert-preview")
	check(paper.shows("插蛊预览") and paper.shows("整招直伤") and paper.shows("新增联动") \
		and editor.history[0].size() == depth and editor.drafts[0] == linked, "hover shows a direct comparison without splicing")
	ui.pointer = button("weave:add:" + SPACE).rect.get_center()
	await frame("insert-conflict")
	check(paper.shows("并催蛊需分两线") and paper.shows("暂不能上阵") and editor.drafts[0] == linked, "incompatible insertion explained before click")
	ui.pointer = Vector2(-1, -1)
	key(KEY_ESCAPE)
	await frame()
	check(editor.inserting.is_empty() and editor.drafts[0] == linked, "cancel insertion without leaving")
	tap_line(at)
	await frame()
	await add_gu(TIME)
	var inserted: Dictionary = editor.drafts[0].duplicate(true)
	check(inserted.ids == [FIRE, WIND, TIME] and inserted.edges == [[1, 2], [2, 0]] and inserted.points.slice(0, 2) == linked.points \
		and editor.selected == 2 and editor.inserting.is_empty() and paper.shows("0.16 秒"), "insert a repeat on the selected arrow")
	check(editor.history[0].size() == depth + 1 and button("weave:save").enabled, "split recorded as one valid edit")
	key(KEY_Z, true)
	await frame()
	check(editor.drafts[0] == linked, "undo restores line and all positions")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = button("weave:add:" + TIME).rect.get_center()
	press.pressed = true
	ui._input(press)
	var motion := InputEventMouseMotion.new()
	motion.position = at
	ui._input(motion)
	await frame("insert-drag")
	check(paper.shows("松开插蛊") and paper.shows("插蛊预览") and editor.drafts[0] == linked, "drag over the arrow previews before release")
	press.pressed = false
	press.position = Vector2.ZERO
	ui._input(press)
	await frame()
	check(editor.drag == "" and editor.drafts[0] == linked and editor.history[0].size() == depth, "release outside cancels the pending split")
	for escape in [true, false]:
		press.position = button("weave:add:" + TIME).rect.get_center()
		press.pressed = true
		ui._input(press)
		ui._input(motion)
		if escape:
			key(KEY_ESCAPE)
		else:
			var cancel := InputEventMouseButton.new()
			cancel.position = at
			cancel.button_index = MOUSE_BUTTON_RIGHT
			cancel.pressed = true
			ui._input(cancel)
		press.position = at
		press.pressed = false
		ui._input(press)
		await frame()
		check(game.study_page == "killer" and editor.drag == "" and editor.drafts[0] == linked and editor.history[0].size() == depth, \
			"Esc and right-click cancel a drag without closing the scroll or cutting the wire")
	await add_gu(TIME, at)
	check(editor.drafts[0] == inserted and editor.history[0].size() == depth + 1, "drop and tap split the same visible arrow")
	key(KEY_Z, true)
	await frame()
	tap_line(at)
	await frame()
	key(KEY_DELETE)
	await frame()
	check(editor.drafts[0].ids == linked.ids and editor.drafts[0].edges.is_empty(), "Delete cuts only the selected arrow")
	key(KEY_Z, true)
	await frame()
	for cmd in ["weave:splice:%s:0:1" % TIME, "weave:splice:%s:1:0" % WIND, "weave:splice:missing:1:0", "weave:splice:%s:1:bad" % TIME]:
		game.on_action(cmd)
	check(editor.drafts[0] == linked and editor.history[0].size() == depth and game.run.snapshot() == before, "stale, duplicate and unknown insertions rejected")
	click("weave:filter:0")
	await frame()


func _link_trial(linked: Dictionary) -> void:
	var editor = game.expedition.killer
	var before: Dictionary = game.run.snapshot()
	var depth: int = editor.history[0].size()
	click("weave:guide:0")
	await frame()
	click("weave:inspect:锋风音")
	await frame("guide-missing")
	check(not button("weave:trial").enabled and paper.shows("不传性") and paper.shows("配蛊示例") \
		and paper.shows("未持有"), "operators cannot fill missing natures, show example Gu")
	game.on_action("weave:trial")
	game.on_action("weave:inspect:潮元")
	check(editor.mode == "guide" and editor.guide.key == "锋风音" and editor.drafts[0] == linked, "reject hidden entries and impossible trial")
	var wheel := InputEventMouseButton.new()
	wheel.position = editor.guide.list_area.get_center()
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	ui._input(wheel)
	check(editor.guide.page == 0 and editor.guide.key == "锋风音", "wheel at first page keeps current selection")
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	ui._input(wheel)
	await frame()
	check(editor.guide.page == 1 and editor.guide.key == "" and button("weave:trial").is_empty(), "wheel pages the guide and clears previous offer")
	click("weave:guide:0")
	await frame()
	check(paper.shows("凝招反噬") or paper.shows("整式付费"), "return from link details to rules")
	click("weave:inspect:炎霜雷")
	await frame("guide-offer")
	check(button("weave:trial").enabled and paper.shows("保留原蛊和连线") and paper.shows("整招直伤") \
		and editor.drafts[0] == linked and editor.history[0].size() == depth, "preview without editing")
	check(paper.shows("方案 1 /") and paper.shows("冷却"), "show current suggestion and cooldown")
	click("weave:variant")
	await frame("guide-alternative")
	var alternative: Dictionary = editor.guide.offer.graph.duplicate(true)
	check(paper.shows("方案 2 /") and editor.drafts[0] == linked and editor.history[0].size() == depth, "cycle without changing the draft")
	click("weave:trial")
	await frame()
	check(editor.mode == "edit" and editor.drafts[0].ids == alternative.ids and editor.drafts[0].edges == alternative.edges \
		and game.run.snapshot() == before, "apply exactly the displayed alternative")
	key(KEY_Z, true)
	await frame()
	check(editor.drafts[0] == linked, "one undo restores draft after alternative trial")
	click("weave:guide:0")
	await frame()
	click("weave:inspect:炎霜雷")
	await frame()
	game.run.cult.proficiency.wind = 0
	click("weave:trial")
	await frame()
	check(editor.mode == "guide" and paper.shows("条件已变化") and paper.shows("另配一式") \
		and editor.drafts[0] == linked and editor.history[0].size() == depth, "a changed suggestion requires a new confirmation")
	game.run.cult.proficiency.wind = 1600.0
	click("weave:inspect:炎霜雷")
	await frame()
	game.run.pending_perk_pick = true
	await frame()
	game.on_action("weave:trial")
	check(not button("weave:trial").enabled and button("weave:variant").is_empty() and editor.drafts[0] == linked, "pending perk blocks even an open offer")
	game.run.pending_perk_pick = false
	game.run.cult.proficiency.light = 0
	game.on_action("weave:trial")
	await frame()
	check(editor.mode == "guide" and not button("weave:trial").enabled and editor.drafts[0] == linked, "stale suggestion rechecks path threshold")
	game.run.cult.proficiency.light = 1600.0
	click("weave:inspect:炎霜雷")
	await frame()
	click("weave:trial")
	await frame("guide-applied")
	var trial: Dictionary = editor.drafts[0].duplicate(true)
	check(editor.mode == "edit" and trial.points.slice(0, 2) == linked.points and [1, 0] in trial.edges \
		and trial.ids[editor.selected] == ICE and editor.step_index == 1 and button("weave:save").enabled \
		and paper.shows("三劫齐临") and editor.guided_link == "三劫齐临", "trial keeps manual work and selects triggering strike")
	check(editor.history[0].size() == depth + 1 and game.run.snapshot() == before, "one undoable draft, no inventory or save changes")
	click("weave:guide:0")
	await frame()
	click("weave:inspect:炎风")
	await frame("guide-locate")
	check(button("weave:locate").enabled and paper.shows("定位第 1 击"), "already active link gives a jump")
	click("weave:locate")
	await frame()
	check(editor.selected == 0 and editor.step_index == 0 and editor.guided_link == "风助火势" and editor.drafts[0] == trial, "jump to the first matching strike")
	key(KEY_Z, true)
	await frame()
	check(editor.drafts[0] == linked and editor.guided_link == "" and game.run.snapshot() == before, "undo recovers previous draft and selection is no longer pinned")
	key(KEY_Y, true)
	await frame()
	check(editor.drafts[0] == trial, "redo trial")
	key(KEY_Z, true)
	await frame()


func _assists() -> void:
	var editor = game.expedition.killer
	var before: Dictionary = game.run.snapshot()
	var loose: Dictionary = editor.drafts[0].duplicate(true)
	click("weave:complete")
	await frame("complete")
	var linked: Dictionary = editor.drafts[0].duplicate(true)
	check(linked.edges == [[1, 0]] and linked.points == loose.points and button("weave:save").enabled \
		and not button("weave:complete").enabled, "fill arrows, leave placement alone")
	var line: PackedVector2Array = editor.canvas.wires[0].line
	await _splice(linked, line[line.size() / 2])
	await _link_trial(linked)
	ui.pointer = line[line.size() / 2]
	await frame()
	check(paper.shows("右键断开连线"), "hover tests the visible curve")
	var cut := InputEventMouseButton.new()
	cut.pressed = true
	cut.position = ui.pointer
	cut.button_index = MOUSE_BUTTON_RIGHT
	ui._input(cut)
	await frame()
	check(editor.drafts[0] == loose and editor.canvas.wires.is_empty(), "cut clears the cached arrow")
	key(KEY_Z, true)
	await frame()
	click("weave:port:0")
	await frame()
	ui.pointer = button("weave:pick:1").rect.get_center()
	await frame("wire-cycle")
	check(paper.shows("无法连接") and editor.canvas.invalid_wire and editor.drafts[0] == linked, "cycle warning before dropping")
	key(KEY_ESCAPE)
	await frame()
	click("weave:pick:1")
	await frame()
	click("weave:replace")
	await frame()
	click("weave:filter:2")
	await frame("replace")
	check(editor.replacing == 1 and paper.shows("保留位置与连线") and paper.shows("换入"), "filter leaves replacement active")
	ui.pointer = button("weave:add:" + THUNDER).rect.get_center()
	await frame("replace-preview")
	check(paper.shows("换蛊预览") and paper.shows("失去联动  风助火势") and paper.shows("每元直伤") \
		and editor.drafts[0] == linked and game.run.snapshot() == before, "compare lost links and cost while keeping the draft unchanged")
	await add_gu(THUNDER)
	check(editor.drafts[0].ids == [FIRE, THUNDER] and editor.drafts[0].edges == linked.edges \
		and editor.drafts[0].points == linked.points and not button("weave:redo").enabled, "replace keeps topology and starts new history")
	key(KEY_Z, true)
	await frame()
	check(editor.drafts[0] == linked, "keyboard undo")
	key(KEY_Y, true)
	await frame()
	check(editor.drafts[0].ids == [FIRE, THUNDER], "keyboard redo")
	click("weave:undo")
	await frame()
	click("weave:undo")
	await frame()
	check(editor.drafts[0] == loose, "completion is one undoable edit")
	key(KEY_Z, true, true)
	await frame()
	check(editor.drafts[0] == linked, "alternate keyboard redo")
	click("weave:undo")
	await frame()
	click("weave:filter:0")
	await frame()
	check(editor.drafts[0] == loose and game.run.snapshot() == before, "all canvas edits are local")


func _book() -> void:
	var run = game.run
	var editor = game.expedition.killer
	click("weave:slot:2")
	await frame()
	await add_gu(WIND)
	await add_gu(ICE)
	await wire(0, 1)
	click("weave:save")
	await frame()
	var active: Array = run.custom_recipes.duplicate(true)
	check(active.all(func(recipe): return not recipe.is_empty()) and paper.shows("另推一式"), "three equipped formulas")
	click("weave:clear")
	await frame()
	await add_gu(TIME)
	await add_gu(FIRE)
	await wire(0, 1)
	var fourth: Dictionary = editor.drafts[2].duplicate(true)
	check(run.custom_recipes == active and not button("weave:forget").enabled, "new draft leaves the lineup intact")
	click("weave:store")
	await frame("book-four")
	check(editor.mode == "book" and paper.shows("共 4 式") and paper.shows("替换二式"), "fourth move has three destinations")
	check(run.custom_recipes == active and run.weave_reserve[0].recipe == fourth and editor.drafts[2] == active[2], "store without swapping")
	run.weave_reserve[0].mastery = 5
	var stored: Dictionary = run.snapshot()
	click("weave:show:1")
	await frame()
	click("weave:guide:0")
	await frame()
	click("weave:inspect:炎霜")
	await frame("book-guide")
	check(editor.guide.from_book and paper.shows("回招库") and paper.shows("定位第 3 击"), "guide shows the selected book entry, not the draft")
	click("weave:locate")
	await frame("book-located")
	check(editor.mode == "book" and editor.book.index == 1 and editor.step_index == 2 and editor.selected == 3 \
		and editor.detail_page > 0 and paper.shows("冰火相激"), "jump to a link on the second detail page")
	click("weave:detail:0")
	await frame()
	check(editor.detail_page == 0 and editor.guided_link == "", "manual paging releases link focus")
	click("weave:guide:0")
	await frame()
	click("weave:guide:1")
	await frame()
	key(KEY_ESCAPE)
	await frame()
	check(editor.mode == "book" and editor.book.index == 1 and editor.slot == 2 and run.snapshot() == stored, "Esc restores the selected book entry")
	click("weave:show:3")
	await frame()
	click("weave:guide:0")
	await frame()
	click("weave:inspect:炎风")
	await frame()
	click("weave:trial")
	await frame()
	check(editor.mode == "edit" and editor.slot == 2 and editor.drafts[2].ids.has(TIME) and editor.drafts[2].ids.has(WIND) \
		and editor.guided_link == "风助火势" and run.snapshot() == stored, "extend the reserve in a draft without touching the book")
	click("weave:undo")
	await frame()
	check(editor.drafts[2] == active[2], "undo reserve trial restores destination draft")
	click("weave:book")
	await frame()
	click("weave:copy")
	await frame("copied")
	check(editor.drafts[2] == fourth and editor.mode == "edit" and paper.shows("熟稔 · 5") \
		and not button("weave:store").enabled and button("weave:save").enabled, "copy previews reserve mastery, no duplicate store")
	click("weave:overview")
	await frame("comparison")
	check(paper.shows("每元直伤") and paper.shows("对照三式") and paper.shows("再成招 10 次"), "compare to current slot")
	click("weave:compare:0")
	await frame()
	check(paper.shows("触发直伤") and paper.shows("超时直伤") and editor.slot == 2, "compare to ambush without changing target")
	click("weave:step:1")
	await frame()
	check(not editor.overview and paper.shows("预计首伤"), "strike returns from comparison")
	click("weave:undo")
	await frame()
	check(editor.drafts[2] == active[2] and run.snapshot() == stored, "undo copy never touches the book")
	click("weave:book")
	await frame()
	click("weave:pick:1")
	await frame()
	check(editor.selected == 1 and paper.shows("连催") and button("weave:port:1").is_empty(), "inspect library graph without editing")
	click("weave:equip:1")
	await frame("book-swapped")
	check(run.custom_recipes == [active[0], fourth, active[2]] and run.weave_reserve[0].recipe == active[1], "swap only chosen slot")
	check(editor.drafts[1] == fourth and run.killer_moves[1].steps[0].repeat and run.weave_mastery[1] == 5, "editor and combat see the replacement")
	click("weave:unequip")
	await frame()
	check(run.custom_recipes[1].is_empty() and run.weave_reserve.size() == 2 and paper.shows("编入二式"), "free a slot without forgetting")
	click("weave:show:3")
	await frame()
	check(editor.canvas.wires.size() == 7, "inspect stored fork and join")
	click("weave:equip:1")
	await frame()
	check(active == run.custom_recipes and editor.drafts[1] == active[1] and run.weave_reserve[0].recipe == fourth, "put original back")
	key(KEY_ESCAPE)
	await frame()
	check(editor.mode == "edit" and editor.slot == 1, "return to destination slot")
	click("weave:remove")
	await frame()
	var unsaved: Dictionary = editor.drafts[1].duplicate(true)
	click("weave:book")
	await frame()
	click("weave:equip:1")
	await frame()
	check(paper.shows("原草稿"), "tell player how to recover displaced draft")
	key(KEY_ESCAPE)
	await frame()
	click("weave:undo")
	await frame()
	check(editor.drafts[1] == unsaved and run.custom_recipes[1] == fourth, "undo restores only the unsaved draft")
	click("weave:book")
	await frame()
	click("weave:equip:1")
	await frame()
	check(run.custom_recipes == active, "swap again after undo")
	for pair in [[TIME, ICE], [THUNDER, ICE], [THUNDER, FIRE]]:
		check(run.store_killer_move(run.WEAVE.GRAPH.draft(pair, [[0, 1]])) == "", "fill a second page")
	await frame()
	click("weave:shelf:1")
	await frame("book-last")
	check(editor.book.index == 6 and editor.book.current(run).recipe == fourth, "last formula reachable across pages")
	click("weave:discard")
	await frame()
	key(KEY_ESCAPE)
	await frame()
	check(editor.mode == "book" and not editor.confirming and run.weave_reserve.size() == 4, "cancel forgetting a reserve")
	click("weave:shelf:0")
	await frame()
	click("weave:show:3")
	await frame()
	check(run.remove_item(THUNDER), "suspend reserve")
	await frame("book-missing")
	var blocked: Dictionary = run.snapshot()
	game.on_action("weave:equip:0")
	check(not button("weave:equip:0").enabled and paper.shows("未持有") and run.snapshot() == blocked, "blocked equip does not displace a move")
	check(run.add_item(THUNDER), "restore reserve")
	await frame()
	click("weave:discard")
	await frame()
	check(editor.confirming and run.weave_reserve.size() == 4, "confirmation before permanent removal")
	click("weave:discard")
	await frame()
	check(run.weave_reserve.size() == 3 and run.custom_recipes == active and run.items.has(THUNDER), "delete reserve only")
	run.pending_perk_pick = true
	await frame()
	blocked = run.snapshot()
	game.on_action("weave:equip:2")
	game.on_action("weave:copy")
	game.on_action("weave:discard")
	game.on_action("weave:discard")
	check(not button("weave:equip:2").enabled and button("weave:copy").is_empty() \
		and editor.mode == "book" and run.snapshot() == blocked, "pending perk prevents lineup changes")
	run.pending_perk_pick = false
	key(KEY_ESCAPE)
	await frame()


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
	ui.save_path = "user://weave-%d.tmp" % OS.get_process_id()
	game = ui.brotato
	paper.ensure_loaded()
	paper.config.preset = paper.DEFAULT_PRESET
	paper._rebuild_palette()
	game.th = paper
	game.start_new_run(0, 0, 0, 928)
	if game.phase_tag() == "awaken":
		ui._act("awk_confirm")
	game.phase = game.Phase.SHOP
	var run = game.run
	check(run.replace_weapon_in_slot(0, FIRE, 0), "first attack Gu")
	run.soul.value = 180.0
	run.cult.zhuanshu = 1
	run.cult.zhenyuan = 280.0
	check(run.add_weapon(ICE), "second attack Gu")
	for id in [WIND, TIME, SPACE, THUNDER, LOTUS, WATER, DASH, "item_ri_soul_beast_command_gu_proto", "item_ri_fuel_oil_gu",
			"item_ri_rule_two_gu", "item_ri_iron_skin_gu", "item_ri_fish_scale_gu", "item_ri_liquor_bitter_wine"]:
		check(run.add_item(id), "obtain " + id)
	key(KEY_K)
	await frame("empty")
	var editor = game.expedition.killer
	check(game.comp_ui.tab == 0 and paper.shows("二转开启") and paper.shows("四转开启"), "open scroll at rank 1")
	check(not button("weave:save").enabled and paper.shows("推演心诀"), "empty form")
	click("weave:book")
	await frame("book-empty")
	check(paper.shows("杀招库尚未收录") and button("weave:discard").is_empty(), "empty book")
	key(KEY_ESCAPE)
	await frame()
	run.cult.zhuanshu = 5
	run.soul.value = 1500.0
	for id in [WIND, TIME, SPACE, THUNDER, LOTUS, WATER, DASH, FIRE, ICE]:
		run.cult.proficiency[run.WEAVE.definition(run, id).path] = 1600.0
	var before: Dictionary = run.snapshot()
	click("weave:suggest")
	await frame()
	check(button("weave:save").enabled and run.snapshot() == before, "suggestions are free previews")
	click("weave:clear")
	await frame()
	var first_pos: Vector2 = editor.canvas.point(Vector2(0.31, 0.13))
	await add_gu(FIRE, first_pos)
	check(editor.canvas.point(editor.drafts[0].points[0]).distance_to(first_pos) < 2, "drop Gu at paper position")
	click("weave:suggest")
	await frame()
	check(FIRE in editor.drafts[0].ids and button("weave:save").enabled, "suggest around a chosen Gu")
	click("weave:undo")
	await frame()
	await add_gu(WIND)
	check(paper.shows("未接入") and not button("weave:save").enabled, "disconnected Gu")
	await _assists()
	await wire(0, 1)
	check(paper.shows("后还需连接出手蛊") and not button("weave:save").enabled, "trailing buff warning")
	await wire(0, 1)
	click("weave:port:1")
	await frame()
	click("weave:filter:1")
	await frame()
	check(editor.source == 1, "tap output to connect")
	click("weave:pick:0")
	await frame()
	click("weave:filter:0")
	await frame()
	check(paper.shows("风助火势") and button("weave:save").enabled, "tap input activates link")
	await wire(0, 1)
	check(paper.shows("回路") and editor.drafts[0].edges == [[1, 0]], "cycle rejected without damaging draft")
	await add_gu(TIME)
	await wire(2, 0)
	check(editor.drafts[0].ids == [FIRE, WIND, TIME] and paper.shows("0.16 秒"), "repeat attached to first hit")
	await add_gu(ICE)
	await wire(0, 3)
	check(paper.shows("冰火相激"), "second hit carries first")
	click("weave:step:0")
	await frame()
	check(editor.selected == 0 and editor.step_index == 0 and not paper.shows("冰火相激"), "inspect first hit")
	var prev: Dictionary = editor.drafts[0].duplicate(true)
	click("weave:pick:0", MOUSE_BUTTON_LEFT, editor.canvas.point(Vector2(0.99, 0.99)))
	await frame()
	check(editor.drafts[0].points != prev.points and editor.drafts[0].edges == prev.edges, "free movement preserves topology")
	click("weave:pick:2", MOUSE_BUTTON_RIGHT)
	await frame()
	check(editor.drafts[0].ids == [FIRE, WIND, ICE] and editor.drafts[0].edges.has([0, 2]), "right-click removal remaps links")
	click("weave:undo")
	await frame()
	check(editor.drafts[0].ids == prev.ids and editor.drafts[0].edges == prev.edges, "undo removal")
	await wire(0, 3)
	await add_gu(DASH)
	await wire(0, 4)
	await wire(4, 3)
	click("weave:arrange")
	await frame("sequence")
	check(paper.shows("冲刺") and button("weave:save").enabled, "delayed branch")
	click("weave:overview")
	await frame("overview")
	check(paper.shows("超时直伤") and paper.shows("未上阵") and paper.shows("3 击"), "ambush overview before first save")
	click("weave:slot:1")
	await frame()
	check(editor.drafts[1].ids.is_empty() and run.snapshot() == before, "separate drafts")
	key(KEY_I)
	await frame()
	click("exp_tab:3")
	await frame()
	check(editor.slot == 1 and editor.drafts[0].ids.size() == 5, "scroll retains drafts across pages")
	click("weave:slot:0")
	await frame()
	click("weave:save")
	await frame("recorded")
	check(run.custom_recipes[0] == editor.drafts[0] and run.killer_moves[0].id == "woven_0", "save and equip")
	check(not button("weave:save").enabled and paper.shows("战斗按 1"), "saved status")
	click("weave:guide:0")
	await frame("guide")
	for i in [1, 2]:
		click("weave:guide:%d" % i)
		await frame()
	check(paper.shows("固本培元"), "last link")
	key(KEY_ESCAPE)
	await frame()
	check(editor.mode == "edit" and game.study_page == "killer", "return from guide")
	click("weave:codex:0")
	await frame("legacy")
	click("weave:codex:1")
	await frame()
	check(editor.mode == "codex" and editor.book_page == 1, "classic codex")
	click("weave:codex:2")
	await frame()
	check(paper.shows(run.defs.killer_moves[24].name), "last inherited move visible")
	click("weave:edit")
	await frame()
	click("weave:filter:2")
	await frame()
	check(button("weave:add:" + FIRE).is_empty(), "filter helpers")
	click("weave:page:1")
	await frame()
	check(editor.page == 1 and button("weave:add:item_ri_liquor_bitter_wine").is_empty(), "pagination excludes ingredients")
	click("weave:filter:0")
	await frame()
	click("weave:slot:1")
	await frame()
	for id in [WIND, FIRE, ICE, WATER, THUNDER, LOTUS]:
		await add_gu(id)
	for edge in [[0, 1], [0, 2], [4, 1], [4, 2], [1, 3], [2, 3], [3, 5]]:
		await wire(edge[0], edge[1])
	click("weave:arrange")
	await frame()
	click("weave:step:3")
	await frame()
	check(paper.shows("三劫齐临") and paper.shows("0.00 秒 · 并") and editor.canvas.wires.size() == 7, "cross-line parallel and triad")
	click("weave:detail:1")
	await frame()
	check(editor.detail_page == 1, "read overflow details")
	click("weave:detail:0")
	await frame("triad")
	click("weave:save")
	await frame()
	check(run.killer_moves[1].steps.size() == 3 and run.custom_recipes[1].edges.size() == 7, "saved topology")
	game.on_action("weave:edge:0:1")
	await frame()
	var rows: Array = ui.buttons.filter(func(b): return b.action.begins_with("weave:add:"))
	check(paper.shows("蛊位已满") and not rows.is_empty() and rows.all(func(b): return not b.enabled) \
		and button("weave:remove").enabled, "at capacity an arrow can still be cut")
	game.on_action("weave:splice:%s:0:1" % TIME)
	await frame()
	check(editor.drafts[1] == run.custom_recipes[1], "cannot insert a seventh Gu")
	click("weave:pick:4")
	await frame()
	click("weave:replace")
	await frame()
	check(editor.replacing == 4 and editor.drafts[1].ids.size() == run.WEAVE.capacity(run), "can replace at capacity")
	await add_gu(TIME)
	check(editor.drafts[1].ids[4] == TIME and not button("weave:save").enabled and run.custom_recipes[1].ids[4] == THUNDER, "bad replacement leaves slot unchanged")
	click("weave:undo")
	await frame()
	await _book()
	click("weave:guide:0")
	await frame("active-guide")
	check(paper.shows("三劫齐临"), "triad guide")
	key(KEY_ESCAPE)
	await frame()
	for preset in PRESETS:
		root.size = Vector2i(960, 600)
		paper.config.preset = preset
		paper._rebuild_palette()
		await frame("960-" + preset)
		click("weave:book")
		await frame("book-960-" + preset)
		click("weave:guide:0")
		await frame()
		click("weave:inspect:炎霜雷")
		await frame("guide-960-" + preset)
		key(KEY_ESCAPE)
		await frame()
		key(KEY_ESCAPE)
		await frame()
	root.size = Vector2i(1366, 768)
	await frame("wide")
	click("weave:single:0")
	await frame()
	await add_gu(FIRE)
	await add_gu(WIND)
	click("weave:role")
	await frame()
	click("weave:morph:ring")
	await frame()
	click("weave:forge")
	await frame("single")
	check(run.custom_killer_moves.size() == 1 and run.custom_killer_moves[0].has_control and run.custom_killer_moves[0].morphology == "ring", "main single-core builder")
	var kid: String = run.custom_killer_moves[0].id
	run.km_cooldowns[kid] = 3.5
	run.record_custom_km_cast(kid, false)
	check(not button("weave:forge").enabled, "unchanged recipe cannot create extra copies")
	click("weave:clear")
	await frame()
	click("weave:load")
	await frame()
	check(editor.forge.editing_id == kid and editor.forge.graph.roles == ["control"] and editor.forge.morph == "ring", "load existing single-core recipe")
	click("weave:role")
	await frame()
	key(KEY_Z, true)
	await frame()
	check(not button("weave:forge").enabled and editor.forge.graph.roles == ["control"], "single-core undo")
	click("weave:redo")
	await frame("single-modified")
	check(paper.shows("更新单核式") and run.custom_killer_moves[0].has_control, "stage changes without altering original")
	click("weave:forge")
	await frame()
	check(run.custom_killer_moves.size() == 1 and run.custom_killer_moves[0].id == kid and run.custom_killer_moves[0].has_morph \
		and run.custom_killer_moves[0].mastery_casts == 1 and run.km_cooldowns[kid] == 3.5, "update in place without resetting cooldown")
	click("weave:rename")
	await frame()
	click("weave:delete")
	await frame()
	check(run.custom_killer_moves.size() == 1, "delete requires confirmation")
	click("weave:delete")
	await frame()
	check(run.custom_killer_moves.is_empty(), "single-core removal")
	click("weave:forge")
	await frame()
	click("weave:clear")
	await frame()
	await add_gu(ICE)
	run.pending_perk_pick = true
	await frame("single-locked")
	check(paper.shows("变阵扩展") and editor.forge.graph.ids == [ICE] and not button("weave:load").enabled, "show saved single-core, keep unfinished draft private")
	run.pending_perk_pick = false
	click("weave:slot:1")
	await frame()
	click("weave:forget")
	await frame()
	check(not run.custom_recipes[1].is_empty() and editor.confirming, "confirm before forgetting")
	click("weave:forget")
	await frame()
	check(run.custom_recipes[1].is_empty() and run.items.has(WIND), "forget preserves inventory")
	click("weave:slot:0")
	await frame()
	click("weave:remove")
	await frame()
	click("weave:reset")
	await frame()
	check(editor.drafts[0] == run.custom_recipes[0], "reset draft")
	run.pending_perk_pick = true
	await frame()
	game.on_action("weave:clear")
	check(not button("weave:clear").enabled and editor.drafts[0] == run.custom_recipes[0], "pending perk blocks editing")
	run.pending_perk_pick = false
	key(KEY_ESCAPE)
	await frame()
	key(KEY_6)
	await frame()
	check(game.comp_ui.tab == 0 and game.study_page == "killer", "old shortcut now opens scroll")
	key(KEY_K)
	await frame()
	key(KEY_F9)
	await frame()
	check(game.run != run and game.run.custom_recipes == run.custom_recipes and game.run.weave_reserve == run.weave_reserve, "lineup and reserve survive F9")
	click("next_wave")
	await frame()
	check(game.phase_tag() == "wave", "start next wave")
	check(game.on_action("weave:forget") == "" and game.run.custom_recipes == run.custom_recipes, "no editing in combat")
	key(KEY_K)
	await frame("read-only")
	var combat_before: Dictionary = game.run.snapshot()
	game.on_action("weave:forget")
	game.on_action("weave:forget")
	game.on_action("weave:auto")
	game.on_action("weave:clear")
	check(game.study_page == "killer" and paper.shows("只读查阅") and not button("weave:clear").enabled, "combat scroll is read only")
	var battle_editor = game.expedition.killer
	var battle_drafts: Array = battle_editor.drafts.duplicate(true)
	game.on_action("weave:splice:%s:1:0" % THUNDER)
	click("weave:guide:0")
	await frame()
	click("weave:inspect:炎霜")
	await frame("guide-read-only")
	check(paper.shows("只读查阅") and not button("weave:trial").enabled, "battle guide skips suggestions")
	game.on_action("weave:trial")
	click("weave:inspect:炎风")
	await frame()
	click("weave:locate")
	await frame()
	check(battle_editor.mode == "edit" and battle_editor.drafts == battle_drafts and paper.shows("风助火势"), "battle can locate without touching drafts")
	click("weave:book")
	await frame("book-read-only")
	check(not button("weave:equip:0").enabled and not button("weave:discard").enabled, "battle reserve is read only")
	game.on_action("weave:equip:0")
	game.on_action("weave:discard")
	game.on_action("weave:discard")
	click("weave:show:0")
	await frame()
	check(not button("weave:unequip").enabled, "cannot unload during battle")
	game.on_action("weave:unequip")
	click("weave:single:0")
	await frame("single-read-only")
	check(paper.shows("只读查阅") and paper.shows("变阵扩展") and not button("weave:forge").enabled, "inspect saved single-core in battle")
	for cmd in ["weave:load", "weave:delete", "weave:delete", "weave:role", "weave:forge", "weave:replace", "weave:undo"]:
		game.on_action(cmd)
	key(KEY_ESCAPE)
	await frame()
	check(game.run.snapshot() == combat_before and not ui._battle_active(), "hidden and synthetic combat changes blocked")
	key(KEY_ESCAPE)
	await frame()
	root.size = Vector2i(1280, 800)
	key(KEY_1)
	check(not game.sim.km_channel.is_empty() and game.sim.km_channel.km.id == "woven_0", "battle key reaches custom move")
	game.sim._tick_km_channel(2.0)
	check(game.sim.weapon_runtime.has("woven_jobs") and game.run.km_cooldowns.woven_0 > 0, "battle queue")
	await frame("ambush-hud")
	key(KEY_F5)
	key(KEY_F9)
	check(ui.paused and game.sim.weapon_runtime.has("woven_jobs"), "F5/F9 retains pending hits")
	if FileAccess.file_exists(ui.save_path):
		DirAccess.remove_absolute(ui.save_path)
	ui.queue_free()
	await process_frame
	print("KILLER_EDITOR checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
