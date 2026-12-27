extends SceneTree

const Main = preload("res://app/main.tscn")
const Save = preload("res://adapters/save.gd")
const IDS := ["character_ri_fang_yuan_proto", "character_ri_bai_ning_bing", "character_ri_hei_lou_lan"]
const POSES := ["face", "idle", "run_0", "run_1", "run_2", "run_3", "hurt"]

var ui
var bt
var failures := 0
var checks := 0
var capture := false

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func _key(code: int) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	ui._input(event)

func _click(x: float, y: float) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = Vector2(x, y)
	event.pressed = true
	ui._input(event)
	event.pressed = false
	ui._input(event)

func _frame(label := "") -> void:
	ui.queue_redraw()
	await process_frame
	await process_frame
	if capture and label != "":
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_check(image.save_png("user://hero-" + label + ".png") == OK, "capture " + label)

func _check_art() -> void:
	var seen := {}
	var sheets := {}
	var pixels := {}
	for id in IDS:
		var c: Dictionary = bt.catalog.characters_by_id[id]
		var profile: Dictionary = bt.heroes.profile(c)
		_check(profile.forms.size() == 2, "form count " + id)
		for form in profile.forms:
			_check(not seen.has(form.key), "unique form " + form.key)
			seen[form.key] = true
			for pose in POSES:
				var key: String = form.key + "_" + pose
				_check(ui.art.has(key), "missing art " + key)
				if not ui.art.has(key):
					continue
				var spec: Dictionary = ui.art.regions[key]
				var src: Rect2 = spec.src
				var tex: Texture2D = ui.art.textures[spec.page]
				var limits := Rect2(Vector2.ZERO, tex.get_size())
				_check(limits.encloses(src) and src.has_area(), "bounds " + key)
				if not sheets.has(spec.page):
					sheets[spec.page] = []
				for other in sheets[spec.page]:
					_check(not src.intersects(other), "overlap " + key)
				sheets[spec.page].append(src)
				if pose != "face":
					_check(spec.page.begins_with("heroes/ink/") and src.size == Vector2(240, 240),
						"inked battle pose uses a common cell " + key)
					if not pixels.has(spec.page):
						var image := Image.new()
						var path := "res://art/pixel/" + str(spec.page) + ".png"
						_check(image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK, "read alpha bounds " + path)
						pixels[spec.page] = image
					var atlas_image: Image = pixels[spec.page]
					if not atlas_image.is_empty():
						var opaque := atlas_image.get_region(Rect2i(src)).get_used_rect()
						_check(opaque.has_area() and opaque.end.y == 228 and opaque.position.x > 0 and opaque.end.x < 240,
							"sole at y=228 and art inside cell " + key)
	_check(seen.size() == 6 and sheets.size() == 9, "six forms and nine sheets")

func _check_run(i: int, which: int) -> void:
	var c: Dictionary = bt.catalog.characters[i]
	var form: Dictionary = bt.heroes.profile(c).forms[which]
	var slug: String = form.key.get_file()
	# Start from the actual card on the title screen.
	await _frame()
	_click(749 + 184 * i, 442)
	_check(bt.phase == bt.Phase.SETUP and bt.setup_char == i, "title card " + slug)
	await _frame()
	_key(KEY_H)
	await _frame()
	_check(bt.heroes.opened and bt.phase == bt.Phase.SETUP, "gallery over setup " + slug)
	_click(231 + 394 * i, 310 + which * 260)
	_key(KEY_ESCAPE)
	_check(not bt.heroes.opened and bt.phase == bt.Phase.SETUP, "return to setup")
	_check(bt.heroes.current(c).key == form.key, "mouse chooses " + slug)
	_key(KEY_X)
	_check(bt.heroes.current(c).key != form.key, "X cycles " + slug)
	await _frame()
	_click(377 + 412 * i, 108)
	_check(bt.heroes.current(c).key == form.key, "change button " + slug)
	await _frame("setup-" + slug)
	_key(KEY_ENTER)
	await _frame("awake-" + slug)
	var exp_phase: int = bt.Phase.AWAKEN if bt.run.awakening_pending else bt.Phase.WAVE
	_check(bt.run.char_id == c.id and bt.phase == exp_phase, "correct hero " + slug)
	var snap: Dictionary = bt.run.snapshot()
	var stats: Dictionary = bt.run.compute_stats()
	bt.heroes.cycle(c)
	_check(bt.run.snapshot() == snap and bt.run.compute_stats() == stats, "cosmetic only " + slug)
	bt.heroes.select(c, which)
	if bt.phase == bt.Phase.AWAKEN:
		_key(KEY_ENTER)
	_check(bt.phase == bt.Phase.WAVE, "play " + slug)
	bt.sim._spawn_enemy({"id": "wolf", "name": "苍狼", "hp": 35, "speed": 95, "dmg": 6, "radius": 15}, false)
	bt.sim._spawn_enemy({"id": "leaper", "name": "疾风狼", "hp": 45, "speed": 145, "dmg": 8, "radius": 16}, false)
	bt.sim._spawn_enemy({"id": "crown", "name": "百兽狼王", "hp": 220, "speed": 115, "dmg": 14, "radius": 24}, true)
	for n in 26:
		bt.tick(0.016, Vector2.RIGHT, false, Vector2.ZERO)
	await _frame("wave-" + slug)
	_key(KEY_V)
	for n in 4:
		bt.tick(0.016, Vector2.LEFT, false, Vector2.ZERO)
	_check(not ui.fx and bt.sim.facing_dir.x < 0.0, "movement without FX " + slug)
	_key(KEY_V)
	bt.sim.cached_stats["dodge"] = 0
	bt.sim._hurt_player(1, bt.sim.player_pos - Vector2(20, 0))
	_check(bt.motion.hero_pose(bt.sim) == "hurt", "damage pose " + slug)
	await _frame("hurt-" + slug)
	_key(KEY_ESCAPE)
	await _frame("pause-" + slug)
	_check(ui.paused, "pause " + slug)
	_key(KEY_ESCAPE)
	_key(KEY_F3)
	await _frame()
	_check(not ui.art.enabled, "geometry mode " + slug)
	_key(KEY_F3)
	ui.info = ""
	# A real damaging hit includes a short hitstop. Finish it before ending the wave.
	for n in 3:
		bt.tick(1.0 / 60.0, Vector2.ZERO, false, Vector2.ZERO)
	bt.sim.time_left = 0.001
	bt.step_wave(ui)
	_check(bt.phase_tag() in ["levelup", "shop"], "wave complete " + slug)
	var raw: Dictionary = Save.read_data(ui.save_path)
	_check(raw.get("appearance", "") == form.key, "autosave appearance " + slug)
	bt.on_action("back_title")
	bt.heroes.cycle(c)
	_key(KEY_F9)
	_check(bt.run.char_id == c.id and bt.heroes.current(c).key == form.key, "load appearance " + slug)
	_check(bt.setup_char == i, "retry keeps loaded hero " + slug)
	ui.info = ""
	await _frame("supply-" + slug)
	_key(KEY_F5)
	_check(Save.read_data(ui.save_path).get("appearance", "") == form.key, "manual save " + slug)
	ui.info = ""
	bt.phase = bt.Phase.DEFEAT if which == 0 else bt.Phase.VICTORY
	await _frame("end-" + slug)
	_key(KEY_R)
	_check(bt.run.char_id == c.id and bt.heroes.current(c).key == form.key, "retry " + slug)
	raw.erase("appearance")
	_check(Save.write_data(raw, ui.save_path) and bt.load_run(ui.save_path), "legacy save " + slug)
	_check(bt.heroes.current(c).key == bt.heroes.profile(c).forms[0].key, "legacy default " + slug)
	raw["appearance"] = bt.heroes.profile(bt.catalog.characters[(i + 1) % 3]).forms[1].key
	_check(Save.write_data(raw, ui.save_path) and bt.load_run(ui.save_path), "foreign key safe " + slug)
	_check(bt.heroes.current(c).key == bt.heroes.profile(c).forms[0].key, "blocked foreign appearance")
	bt.on_action("back_title")
	ui.info = ""
	ui.paused = false

func _run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	ui = Main.instantiate()
	root.add_child(ui)
	ui.set_physics_process(false)
	ui.save_path = "user://heroes-test-%d.tmp" % OS.get_process_id()
	bt = ui.brotato
	_check_art()
	await _frame("title")
	_key(KEY_H)
	await _frame("gallery")
	_check(bt.heroes.opened and bt.phase == bt.Phase.NONE, "open gallery on title")
	_key(KEY_SPACE)
	_check(bt.heroes.preview == 1 and bt.heroes.advance(0.12), "gallery running animation")
	await _frame("running")
	_click(900, 69)
	_check(bt.heroes.preview == 2, "gallery hurt preview")
	await _frame("recoil")
	_key(KEY_SPACE)
	_check(bt.heroes.preview == 0 and not bt.heroes.advance(0.15), "gallery idle")
	for i in 3:
		_key(KEY_1 + i)
		var c: Dictionary = bt.catalog.characters[i]
		_check(bt.heroes.current(c).key == bt.heroes.profile(c).forms[1].key, "toggle " + c.name)
	_key(KEY_H)
	await _frame("alternate")
	for j in 2:
		for i in 3:
			await _check_run(i, j)
	if FileAccess.file_exists(ui.save_path):
		DirAccess.remove_absolute(ui.save_path)
	print("HEROES checks=", checks, " failures=", failures)
	quit(int(failures > 0))
