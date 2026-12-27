extends SceneTree

# Isolated contact viewer. No inventory, progression, save files or settings are changed.
const Arena = preload("res://rules/brotato/arena_sim.gd")
const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const Battle = preload("res://app/battle_art.gd")
const Sound = preload("res://app/combat_audio.gd")
const Paint = preload("res://app/paint.gd")


func _initialize() -> void:
	call_deferred("_start")


func _start() -> void:
	root.title = "蛊道 · 试招场"
	root.content_scale_size = Vector2i(1280, 800)
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	var viewer := Viewer.new()
	root.add_child(viewer)
	if "--capture" in OS.get_cmdline_user_args():
		viewer.set_process(false)
		var count := 0
		for path in viewer.paths:
			viewer.select(count)
			viewer.advance(0.034)
			await process_frame
			await RenderingServer.frame_post_draw
			if viewer.sim.fx_impacts.size() != 1 or viewer.foe["hit_pose"]["path"] != path:
				push_error("Missing hit for " + path)
				quit(1)
				return
			if path in ["strength", "soul", "ice", "dream"]:
				root.get_texture().get_image().save_png("user://preview-%s.png" % path)
			count += 1
		for mode in [1, 2]:
			viewer._act("mode" + str(mode))
			for i in viewer.paths.size():
				viewer.select(i)
				if float(viewer.foe["hit_pose"]["hold"]) < (0.064 if mode == 1 else 0.076):
					push_error("Missing impact emphasis")
					quit(1)
					return
		viewer._act("rank")
		viewer._act("marks")
		viewer._act("slow")
		if viewer.marks != 25 or viewer.rank != 2 or not viewer.slow:
			quit(1)
			return
		print("PREVIEW checked ", count, " paths, 3 impact modes, rank, marks and slow motion")
		viewer.audio.enabled = false
		await create_timer(0.12).timeout
		viewer.queue_free()
		await process_frame
		quit()


class Viewer extends Node2D:
	const GOLD := Color("e5cc95")
	const PALE := Color("e9efe3")
	const MUTED := Color("91aca5")
	const MINT := Color("83dfbc")
	const BORDER := Color("857856")
	const FIELD := Rect2(472, 102, 778, 414)
	const MODES := ["普通命中", "暴击", "杀招"]
	const MOTIONS := {
		"slam": "重击下压", "shove": "迎面震退", "cut": "快斩侧倾", "cleave": "重斩偏转",
		"burst": "爆发腾起", "freeze": "短暂凝滞", "shock": "震颤", "seep": "侵蚀",
		"soul": "离魂残影", "wave": "冲退回弹", "bind": "束缚下沉", "phase": "错位残影",
		"lift": "浮空", "pinch": "回勾", "pierce": "贯穿",
	}
	var catalog := Catalog.new()
	var paint := Paint.new()
	var battle := Battle.new()
	var audio := Sound.new()
	var stage := Node2D.new()
	var title_font := FontFile.new()
	var face := FontFile.new()
	var paths: Array
	var buttons := {}
	var current := 0
	var mode := 0
	var rank := 1
	var marks := 0
	var auto := false
	var slow := false
	var sim: Arena
	var foe: Dictionary
	var origin: Vector2
	var since := 0.0

	func _ready() -> void:
		if not catalog.load_all():
			get_tree().quit(1)
			return
		title_font.data = FileAccess.get_file_as_bytes("res://art/mod/fonts/ri_brush_title.ttf")
		face.data = FileAccess.get_file_as_bytes("res://art/mod/fonts/ri_serif_bold.otf")
		paths = Arena.HIT_FEEDBACK.PROFILES.keys()
		add_child(audio)
		add_child(stage)
		stage.position = FIELD.get_center() + Vector2(0, 49)
		stage.scale = Vector2.ONE * 3.1
		stage.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		stage.draw.connect(_draw_stage)
		var demo := Run.new(catalog, "character_ri_fang_yuan_proto", "", "qingmao", 73)
		demo.weapons.clear()
		sim = Arena.new(demo)
		sim._spawn_enemy({"hp": 10000, "speed": 0.0, "attacks": [],
			"icon": "res://art/mod/enemies/bold_lightning_wolf.png"}, false)
		foe = sim.enemies[0]
		foe["spawn_t"] = 0.0
		origin = sim.player_pos + Vector2(460, 0)
		audio.bind_arena(sim)
		select(0)

	func select(index: int) -> void:
		current = posmod(index, paths.size())
		var path: String = paths[current]
		since = 0.0
		sim.fx_impacts.clear()
		sim.fx_floats.clear()
		sim.shake_amp = 0.0
		sim._next_hit_shake = 0.0
		sim._hit_burst_budget = Arena.HIT_BURST_LIMIT
		sim.run.marks[path] = marks
		foe["hp"] = foe["max_hp"]
		foe["pos"] = origin
		foe.erase("hit_pose")
		# Specify the result so critical and killer reactions can be compared
		# without a random roll, weapon scaling, or a player present.
		sim._report_hit(foe, path, 1.0, mode == 1, Vector2.RIGHT, Vector2.ZERO, 1.0,
			{"rank": rank, "killer_move": mode == 2}, {})
		queue_redraw()
		stage.queue_redraw()

	func advance(dt: float) -> void:
		since += dt
		sim.elapsed += dt
		sim._tick_fx(dt)
		if since < 0.32:
			stage.queue_redraw()
		if auto and since >= 1.4:
			select(current + 1)

	func _process(delta: float) -> void:
		advance(minf(delta, 0.05) * (0.32 if slow else 1.0))

	func _draw_stage() -> void:
		var view := Rect2(-120, -78, 240, 128)
		var offset := -origin + Vector2.RIGHT * sim.shake_amp * sin(since * 110.0) * maxf(0.0, 1.0 - since * 9.0)
		battle.draw_shadows(stage, paint, sim, view, offset, 2)
		battle.draw_enemies(stage, paint, sim, offset)
		battle.draw_impacts(stage, paint, sim.fx_impacts, view, offset, 2)

	func _label(rect: Rect2, text: String, color: Color, size := 17, title := false, left := false) -> void:
		var font := title_font if title else face
		var baseline := rect.get_center().y + (font.get_ascent(size) - font.get_descent(size)) * 0.5
		draw_string(font, Vector2(rect.position.x, baseline).round(), text,
			HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size, color)

	func _button(id: String, box: Rect2, label: String, active := false, path := "") -> void:
		buttons[id] = box
		var hover := box.has_point(get_local_mouse_position())
		draw_rect(box, Color("215544") if active else (Color("203f39") if hover else Color("102a28")))
		draw_rect(box, GOLD if active else (MINT if hover else Color("33514b")), false, 1.5)
		if not path.is_empty():
			paint.draw_vfx(self, Arena.GU_VFX.resolve_path_hit(path), Arena.GU_VFX.SHEET_FRAMES,
				Vector2(box.position.x + 27, box.get_center().y), Vector2(34, 34))
			box.position.x += 51
			box.size.x -= 51
		_label(box, label, GOLD if active else PALE, 17, false, not path.is_empty())

	func _draw() -> void:
		draw_rect(Rect2(0, 0, 1280, 800), Color("091b1c"))
		draw_rect(Rect2(13, 13, 1254, 774), BORDER, false, 1.5)
		_label(Rect2(35, 22, 280, 60), "蛊道 · 试招场", GOLD, 38, true, true)
		_label(Rect2(337, 27, 410, 52), "选择流派试听命中　·　左右键切换", MUTED, 17, false, true)
		_button("auto", Rect2(811, 33, 147, 39), "停止轮演" if auto else "逐道轮演", auto)
		_button("audio", Rect2(971, 33, 143, 39), "音效　开  [B]" if audio.enabled else "音效　关  [B]", audio.enabled)
		_button("exit", Rect2(1127, 33, 123, 39), "退出  [Esc]")
		for i in paths.size():
			var path: String = paths[i]
			var box := Rect2(31 + (i % 3) * 143, 102 + (i / 3) * 51, 135, 45)
			_button(str(i), box, catalog.paths["names"][path], current == i, path)
		_label(Rect2(317, 714, 135, 45), "%02d / %02d" % [current + 1, paths.size()], MUTED)
		paint.scene(self, sim.run.arena["ground_art"], FIELD, Color("b5cac5"))
		paint.fade(self, Rect2(FIELD.position, Vector2(FIELD.size.x, 155)), Color("051417f0"), Color.TRANSPARENT)
		draw_rect(FIELD, BORDER, false, 1.5)
		var selected: String = paths[current]
		var pose: Dictionary = foe["hit_pose"]
		_label(Rect2(500, 116, 330, 55), catalog.paths["names"][selected], GOLD, 42, true, true)
		_label(Rect2(503, 175, 360, 28), MODES[mode] + "　·　" + MOTIONS[pose["motion"]], PALE, 19, false, true)
		_label(Rect2(1020, 126, 210, 35), "受击定格　%d 毫秒" % roundi(pose["hold"] * 1000.0), MINT)
		_label(Rect2(472, 466, 778, 35), "豪电狼　·　仅演示受击动作与音画反馈", MUTED, 16)
		for i in MODES.size():
			_button("mode" + str(i), Rect2(472 + 262 * i, 535, 254, 51), MODES[i], mode == i)
		_button("rank", Rect2(472, 601, 244, 56), "蛊虫转数　%d 转" % rank)
		_button("marks", Rect2(728, 601, 262, 56), "流派道痕　%d" % marks)
		_button("replay", Rect2(1002, 601, 248, 56), "再试一次  [空格]", true)
		_label(Rect2(476, 682, 520, 35), "点击转数和道痕可循环调整，点击靶场可重复命中。", PALE, 17, false, true)
		_label(Rect2(476, 722, 520, 32), "试招不会消耗真元，也不会影响本局进度。", MUTED, 16, false, true)
		_button("slow", Rect2(1002, 692, 248, 55), "慢放中　·　恢复原速" if slow else "慢放受击动作", slow)

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			queue_redraw()
		if event is InputEventKey and event.pressed and not event.echo:
			match event.keycode:
				KEY_ESCAPE: get_tree().quit()
				KEY_LEFT: select(current - 1)
				KEY_RIGHT: select(current + 1)
				KEY_B: _act("audio")
				KEY_SPACE: select(current)
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var point := get_local_mouse_position()
			if FIELD.has_point(point):
				select(current)
			for id in buttons:
				if buttons[id].has_point(point):
					_act(id)
					return

	func _act(id: String) -> void:
		match id:
			"exit": get_tree().quit()
			"audio":
				audio.enabled = not audio.enabled
				queue_redraw()
			"slow":
				slow = not slow
				select(current)
			"auto":
				auto = not auto
				select(current)
			"rank":
				rank = 1 + rank % 5
				select(current)
			"marks":
				marks = (marks + 25) % 125
				select(current)
			_:
				if id.begins_with("mode"):
					mode = int(id.right(1))
				select(int(id) if id.is_valid_int() else current)
