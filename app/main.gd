extends "res://app/desk.gd"

const Menus = preload("res://app/menus.gd")
const BrotatoUI = preload("res://app/brotato_ui.gd")
const CombatAudio = preload("res://app/combat_audio.gd")
const BgmPlayer = preload("res://app/bgm_player.gd")
const DisplaySettings = preload("res://app/display_settings.gd")
const PhaseTransition = preload("res://app/phase_transition.gd")

const SAVE_PATH := "user://brotato.v1"
const GRAPHICS_PATH := "user://graphics.cfg"

var brotato := BrotatoUI.new()
var combat_audio := CombatAudio.new()
var bgm_player := BgmPlayer.new()
var display := DisplaySettings.new()
var transition := PhaseTransition.new()
var seed_value: int:
	get:
		return brotato.setup_seed
	set(value):
		brotato.setup_seed = value
var paused := false:
	set(value):
		paused = value
		if value:
			brotato.clear_input()
var help_open := false
var fx: bool:
	get:
		return brotato.show_fx
	set(value):
		brotato.show_fx = value
var mouse_blocked := false
var save_path := SAVE_PATH
var transitions_enabled := true
var _last_screen_tag := ""
var _last_transition_epoch := 0
var _ground_layer: Node2D
var _telegraph_layer: Node2D
var _shadow_layer: Node2D
var _actors_layer: Node2D
var _ground_draw_info: Dictionary = {}

func _ready() -> void:
	init_fonts()
	_setup_depth_layers()
	add_child(combat_audio)
	add_child(bgm_player)
	brotato.combat_audio = combat_audio
	brotato.wave_cleared.connect(_begin_wave_outro)
	if not brotato.ensure_loaded():
		push_error("纯 Mod 数据（content/mod）加载失败，无法启动")
		get_tree().quit(1)
		return
	brotato.disp = display
	_load_graphics()
	_last_screen_tag = _screen_tag()
	_last_transition_epoch = brotato.transition_epoch
	_sync_bgm()
	brotato.prepare_menu_art(art)
	display.apply(get_window())
	get_window().focus_exited.connect(_blur)
	get_window().size_changed.connect(_on_window_resized)
	if "--check-build" in OS.get_cmdline_user_args():
		var c = brotato.catalog
		print("GuWorld ", ProjectSettings.get_setting("application/config/version"),
			" ready: ", c.characters.size(), " characters, ", c.weapons.size(), " weapons, ",
			c.items.size(), " items, ", c.killer_moves.size(), " killer moves, ", c.arenas.size(), " arenas")

func _exit_tree() -> void:
	art.finish_loading()


func _make_layer(z: int, shader_path: String, draw_cb: Callable) -> Node2D:
	var node := Node2D.new()
	node.z_index = z
	node.visible = false
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not shader_path.is_empty() and FileAccess.file_exists(shader_path):
		var sh := Shader.new()
		sh.code = FileAccess.get_file_as_string(shader_path)
		var mat := ShaderMaterial.new()
		mat.shader = sh
		node.material = mat
	add_child(node)
	node.draw.connect(draw_cb)
	return node


func _setup_depth_layers() -> void:
	_ground_layer = _make_layer(-4, "res://app/shaders/ground_25d.gdshader", _draw_ground_layer)
	_telegraph_layer = _make_layer(-3, "", _draw_telegraph_layer)
	_shadow_layer = _make_layer(-2, "res://app/shaders/shadows_25d.gdshader", _draw_shadow_layer)
	_actors_layer = _make_layer(-1, "res://app/shaders/actors_25d.gdshader", _draw_actors_layer)


func _draw_ground_layer() -> void:
	if _ground_draw_info.is_empty():
		return
	var tex: Texture2D = _ground_draw_info.get("tex")
	var vp: Vector2 = _ground_draw_info.get("vp", vp_size())
	if tex != null:
		_ground_layer.draw_texture_rect(tex, Rect2(Vector2.ZERO, vp), false)


func _draw_telegraph_layer() -> void:
	if brotato.depth_25d and brotato.sim != null:
		brotato.draw_25d_telegraphs(_telegraph_layer, art, vp_size())


func _draw_shadow_layer() -> void:
	if brotato.depth_25d and brotato.sim != null:
		brotato.draw_25d_shadows(_shadow_layer, art, vp_size())


func _draw_actors_layer() -> void:
	if brotato.depth_25d and brotato.sim != null:
		brotato.draw_25d_actors(_actors_layer, art, vp_size())


func _load_graphics() -> void:
	var config := ConfigFile.new()
	if config.load(GRAPHICS_PATH) == OK:
		brotato.detail = clampi(int(config.get_value("graphics", "detail", 1)), 0, 2)
		brotato.hud_layout = clampi(int(config.get_value("graphics", "hud_layout", BrotatoUI.BATTLE_HUD.DEFAULT_LAYOUT)), 0, BrotatoUI.BATTLE_HUD.LABELS.size() - 1)
		brotato.show_fx = bool(config.get_value("graphics", "effects", true))
		brotato.depth_25d = bool(config.get_value("graphics", "depth_25d", true))
		combat_audio.enabled = bool(config.get_value("audio", "combat", true))
		bgm_player.load_from(config)
		transitions_enabled = bool(config.get_value("ui", "transitions", true))
	display.load_from(config, get_window())
	transition.enabled = transitions_enabled and not OS.get_cmdline_user_args().has("--no-transitions")


func _save_graphics() -> void:
	var config := ConfigFile.new()
	config.set_value("graphics", "detail", brotato.detail)
	config.set_value("graphics", "hud_layout", brotato.hud_layout)
	config.set_value("graphics", "effects", brotato.show_fx)
	config.set_value("graphics", "depth_25d", brotato.depth_25d)
	config.set_value("ui", "transitions", transitions_enabled)
	config.set_value("audio", "combat", combat_audio.enabled)
	bgm_player.save_to(config)
	display.save_to(config)
	if config.save(GRAPHICS_PATH) != OK:
		notice("当前画质与显示设置无法保存")


func _sync_bgm() -> void:
	if bgm_player == null:
		return
	var tag := "wave" if brotato.wave_outro != null else brotato.phase_tag()
	bgm_player.sync_state(tag, brotato.current_arena_id(), paused)


func _on_window_resized() -> void:
	queue_redraw()


func _blur() -> void:
	mouse_blocked = false
	if brotato.run and brotato.phase_tag() == "wave":
		paused = true
		queue_redraw()

func _save() -> void:
	if brotato.run and brotato.phase_tag() not in ["victory", "defeat"]:
		notice("已保存本局进度" if brotato.save_run(save_path) else "保存失败，原存档未变")
	else:
		notice("当前页面无需保存")

func _load() -> void:
	if brotato.load_run(save_path):
		buttons.clear()
		focus = -1
		mouse_blocked = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		paused = brotato.phase_tag() == "wave"
		help_open = false
		notice("已读取第 %d 波进度" % brotato.run.wave)
	else:
		notice("未找到有效存档")

func _act(action: String) -> void:
	var key := action.get_slice(":", 0)
	var arg := action.get_slice(":", 1)
	focus = -1
	buttons.clear()
	queue_redraw()
	if action == "open_settings":
		help_open = false
	var disp_msg := display.handle_action(action, get_window())
	if not disp_msg.is_empty():
		notice(disp_msg)
		_save_graphics()
		return
	if brotato.dispatch(self, action):
		return
	match key:
		"help":
			help_open = not help_open
		"seed":
			seed_value = clampi(seed_value + int(arg), 0, 99999999)
		"random":
			seed_value = randi_range(0, 99999999)
		"save":
			_save()
		"load":
			_load()
		"graphics":
			brotato.detail = (brotato.detail + 1) % BrotatoUI.BATTLE_ART.DETAIL_NAMES.size()
			notice("战斗画质 · " + BrotatoUI.BATTLE_ART.DETAIL_NAMES[brotato.detail])
			_save_graphics()
		"set_detail":
			brotato.detail = clampi(int(arg), 0, BrotatoUI.BATTLE_ART.DETAIL_NAMES.size() - 1)
			notice("战斗画质 · " + BrotatoUI.BATTLE_ART.DETAIL_NAMES[brotato.detail])
			_save_graphics()
		"set_hud_layout":
			brotato.hud_layout = clampi(int(arg), 0, BrotatoUI.BATTLE_HUD.LABELS.size() - 1)
			notice("战斗 HUD · " + BrotatoUI.BATTLE_HUD.LABELS[brotato.hud_layout])
			_save_graphics()
		"toggle_audio":
			combat_audio.enabled = not combat_audio.enabled
			notice("蛊虫音效 · " + ("开" if combat_audio.enabled else "关"))
			_save_graphics()
		"toggle_bgm":
			bgm_player.enabled = not bgm_player.enabled
			notice("背景音乐 · " + ("开" if bgm_player.enabled else "关"))
			_save_graphics()
		"bgm_vol":
			bgm_player.volume_percent = clampi(int(arg), 0, 100)
			if bgm_player.volume_percent > 0 and not bgm_player.enabled:
				bgm_player.enabled = true
			notice("背景音乐音量 · %d%%" % bgm_player.volume_percent)
			_save_graphics()
		"toggle_fx":
			brotato.show_fx = not brotato.show_fx
			notice("战斗特效 · " + ("开" if brotato.show_fx else "关"))
			_save_graphics()
		"toggle_25d":
			brotato.depth_25d = not brotato.depth_25d
			notice("2.5D 空间视角 · " + ("开" if brotato.depth_25d else "关（传统 2D）"))
			_save_graphics()
		"pause":
			paused = true
		"resume":
			paused = false
		"bt_abort":
			paused = false
			brotato.on_action("back_title")

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		pointer = event.position
		focus = -1
		if paused or brotato.phase_tag() != "wave" or _has_wave_overlay():
			queue_redraw()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed and brotato.has_study_overlay() and not _has_system_overlay():
			_act("study_close")
			return
		if event.pressed and _battle_active():
			if brotato.depth_cam.valid and not brotato.depth_cam.is_screen_in_viewport(event.position):
				return
			brotato.pending_right_skill = event.position
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if brotato.study_page == "inventory" and not _has_system_overlay() and brotato.expedition.grid_area.has_point(event.position):
			_act("exp_scroll:1" if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else "exp_scroll:-1")
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			mouse_blocked = false
			return
		if not _destination_hidden():
			for entry in buttons:
				if BrotatoUI.ui_hit_contains(entry, event.position):
					mouse_blocked = true
					if bool(entry.get("enabled", true)):
						_act(entry.action)
					return
		if _battle_active():
			if brotato.depth_cam.valid and not brotato.depth_cam.is_screen_in_viewport(event.position):
				return
			brotato.pending_aim = event.position
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var k: int = event.keycode
	if (k == KEY_SHIFT or k == KEY_SPACE) and _battle_active():
		brotato.pending_dash = true
		return
	if k == KEY_F11 or ((k == KEY_ENTER or k == KEY_KP_ENTER) and event.alt_pressed):
		_act("disp_toggle_fs")
		return
	if k == KEY_F10:
		if brotato.tut_ui != null and brotato.tut_ui.settings_open:
			_act("settings_close")
		else:
			_act("open_settings")
		return
	if k == KEY_F3:
		art.enabled = not art.enabled
		focus = -1
		buttons.clear()
		notice("像素美术视图" if art.enabled else "精简几何视图")
		return
	if k == KEY_F4:
		_act("graphics")
		return
	if k == KEY_F6:
		_act("set_hud_layout:%d" % ((brotato.hud_layout + 1) % BrotatoUI.BATTLE_HUD.LABELS.size()))
		return
	if k == KEY_F7:
		_act("toggle_25d")
		return
	if k == KEY_F8:
		_act("toggle_bgm")
		return
	if k == KEY_B:
		_act("toggle_audio")
		return
	if k == KEY_V:
		_act("toggle_fx")
		return
	if k == KEY_F1:
		if brotato.is_active():
			brotato.handle_key(self, k)
			buttons.clear()
			focus = -1
			queue_redraw()
		else:
			_act("help")
		return
	if help_open:
		if k in [KEY_ESCAPE, KEY_ENTER]:
			_act("help")
		return
	if k == KEY_F5:
		_save()
		return
	if k == KEY_F9:
		_load()
		return
	# A combat hotkey (1–4 or R) must not choose a hidden upgrade or retry.
	if _destination_hidden() and k in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_R, KEY_N, KEY_Q, KEY_E, KEY_P, KEY_I, KEY_U, KEY_LEFT, KEY_RIGHT]:
		return
	if k == KEY_TAB and not buttons.is_empty():
		pointer = Vector2(-1, -1)
		var direction := -1 if event.shift_pressed else 1
		# Camp hit tests are front to back. Read the pages in draw order.
		if brotato.phase in [BrotatoUI.Phase.LEVELUP, BrotatoUI.Phase.SHOP] or brotato.has_study_overlay():
			direction *= -1
		if focus < 0 and direction < 0:
			focus = 0
		for i in buttons.size():
			focus = posmod(focus + direction, buttons.size())
			if bool(buttons[focus].get("enabled", true)):
				queue_redraw()
				return
		focus = -1
		queue_redraw()
		return
	if k in [KEY_ENTER, KEY_KP_ENTER] and focus >= 0 and focus < buttons.size():
		if bool(buttons[focus].get("enabled", true)):
			_act(buttons[focus].action)
		return
	if brotato.is_active():
		if paused and brotato.phase_tag() == "wave" and k not in [KEY_ESCAPE, KEY_P, KEY_I, KEY_U] and not brotato.has_study_overlay():
			return
		if brotato.handle_key(self, k):
			buttons.clear()
			focus = -1
			queue_redraw()
		elif k == KEY_ESCAPE and brotato.phase_tag() == "wave":
			paused = not paused
			queue_redraw()
		return
	if _has_wave_overlay():
		if k == KEY_ESCAPE:
			brotato.tut_ui.settings_open = false
			brotato.tut_ui.theme_picker_open = false
			brotato.tut_ui.tutorial_open = false
			queue_redraw()
		return
	# Title menu shortcuts (pure Brotato mode only)
	match k:
		KEY_ENTER, KEY_SPACE, KEY_1:
			_act("bt_open")
		KEY_2:
			_load()
		KEY_H:
			_act("bt_gallery")
		KEY_LEFT:
			_act("seed:-1")
		KEY_RIGHT:
			_act("seed:1")
		KEY_N:
			_act("random")

func _battle_active() -> bool:
	return brotato.phase == BrotatoUI.Phase.WAVE and brotato.sim != null and not paused \
		and not help_open and not brotato.heroes.opened and not _has_wave_overlay()


func _physics_process(_delta: float) -> void:
	if _battle_active():
		brotato.step_wave(self)
		# The last tick may have opened a shop, level-up or game-over panel.
		if brotato.phase != BrotatoUI.Phase.WAVE:
			queue_redraw()
	else:
		brotato.clear_input()
		brotato.motion.hold()


func _destination_hidden() -> bool:
	return brotato.wave_outro != null \
		or (transition.active and transition.after_wave and transition.reveal() <= 0.001)


func _begin_wave_outro(arena) -> void:
	if not transition.enabled or arena != brotato.sim or not _battle_active():
		return
	var control_ready: bool = brotato.battle_hud._control_ready(brotato) if brotato.battle_hud != null else false
	brotato.wave_outro = BrotatoUI.WAVE_OUTRO.new(arena, not brotato.show_fx, get_local_mouse_position(), control_ready)
	transition.active = false
	_last_screen_tag = "wave"
	buttons.clear()
	focus = -1
	queue_redraw()


func _advance_wave_outro(delta: float) -> bool:
	var outro := brotato.wave_outro
	if outro == null:
		return false
	queue_redraw()
	if not transition.enabled or brotato.heroes.opened or _has_wave_overlay() \
			or brotato.phase_tag() not in ["levelup", "shop", "victory"]:
		brotato.wave_outro = null
		return false
	if outro.advance(delta):
		return false
	brotato.wave_outro = null
	return true


func _process(delta: float) -> void:
	var after_wave := _advance_wave_outro(delta)
	_watch_phase(after_wave)
	# The frame ending the cover must not also advance the new reveal.
	if not after_wave and transition.advance(delta):
		queue_redraw()
	art.advance_loading()
	_sync_bgm()
	if not is_physics_processing():
		return
	if _battle_active():
		brotato.motion.sample(brotato.sim, Engine.get_physics_interpolation_fraction())
		queue_redraw()
	elif brotato.wave_outro == null and not help_open and not paused:
		var hero_changed: bool = brotato.heroes.advance(delta)
		var idle_changed: bool = brotato.step_idle(delta)
		if hero_changed or idle_changed:
			queue_redraw()
	if not info.is_empty() and Time.get_ticks_msec() > info_until:
		info = ""
		queue_redraw()


func _screen_tag() -> String:
	if brotato.wave_outro != null:
		return "wave"
	var phase_tag := brotato.phase_tag()
	if brotato.heroes.opened:
		return phase_tag + "|gallery"
	return phase_tag


func _visual_screen_tag(screen_tag: String) -> String:
	return "gallery" if screen_tag.ends_with("|gallery") else screen_tag


func _watch_phase(after_wave := false) -> void:
	var current := _screen_tag()
	var epoch: int = brotato.transition_epoch
	if _last_screen_tag.is_empty():
		_last_screen_tag = current
		_last_transition_epoch = epoch
		return
	var epoch_changed := epoch != _last_transition_epoch
	if current == _last_screen_tag and not epoch_changed:
		return
	var previous := _last_screen_tag
	_last_screen_tag = current
	_last_transition_epoch = epoch
	var previous_visual := _visual_screen_tag(previous)
	var current_visual := _visual_screen_tag(current)
	if previous_visual == current_visual and not epoch_changed:
		return
	var opts := _transition_info(previous_visual, current_visual)
	opts["after_wave"] = after_wave
	if epoch_changed:
		opts["force"] = true
	transition.begin(previous_visual, current_visual, opts)
	queue_redraw()


func _transition_info(from_tag: String, to_tag: String) -> Dictionary:
	var th = brotato.th
	var info_data := {
		"ink": PhaseTransition.ink_color(th),
		"paper": th.c("bg_paper"),
		"gold": th.c("border_gold"),
		"cinnabar": th.c("cinnabar"),
		"reduced": not brotato.show_fx,
	}
	var wave_no := int(brotato.run.wave) if brotato.run != null else 0
	var arena_name := ""
	var char_name := ""
	if brotato.run != null:
		arena_name = str(brotato.run.arena.get("name", brotato.current_arena_id()))
		char_name = str(brotato.run.char_def.get("name", "蛊师"))
	info_data["wave"] = wave_no
	match to_tag:
		"setup":
			info_data["title"] = "出征台"
			info_data["subtitle"] = "择蛊师 · 定起始蛊 · 选战场"
		"awaken":
			info_data["title"] = "开窍"
			var physique := "先天体质"
			if brotato.run != null:
				physique = str(brotato.run.char_def.get("physique_name", physique)).split("（")[0]
			info_data["subtitle"] = "%s · %s" % [char_name, physique]
		"wave":
			info_data["title"] = "第 %d 波" % maxi(1, wave_no)
			info_data["subtitle"] = "%s · 入局" % (arena_name if not arena_name.is_empty() else "秘境战场")
		"levelup":
			info_data["title"] = "机缘"
			info_data["subtitle"] = "第 %d 波 · 领取升级" % maxi(1, wave_no)
		"shop":
			info_data["title"] = "宝鉴"
			info_data["subtitle"] = "波间整备" if from_tag == "levelup" else "第 %d 波后 · 波间整备" % maxi(1, wave_no)
		"victory":
			info_data["title"] = "通关"
			info_data["subtitle"] = "二十波 · 蛊道大成"
			info_data["badge"] = "胜"
		"defeat":
			info_data["title"] = "身殒"
			info_data["subtitle"] = "春秋蝉尽 · 重头再来"
			info_data["badge"] = "败"
		"gallery":
			info_data["title"] = "蛊师列传"
			info_data["subtitle"] = "三师六貌 · 点选定形"
		"none":
			info_data["title"] = "蛊界"
			info_data["subtitle"] = "蛊真人 · 土豆兄弟 纯 MOD 独立版"
	return info_data


func _has_system_overlay() -> bool:
	return brotato.tut_ui != null and (brotato.tut_ui.tutorial_open or brotato.tut_ui.theme_picker_open or brotato.tut_ui.settings_open)


func _has_wave_overlay() -> bool:
	return brotato.has_study_overlay() or _has_system_overlay()


func _draw() -> void:
	var wave_visible := _screen_tag() == "wave" and brotato.sim != null
	var in_wave := wave_visible and not paused and not _has_wave_overlay()
	if _ground_layer != null:
		if wave_visible and brotato.depth_25d:
			var next_ground := brotato.prepare_25d_layers(art, vp_size(),
				_ground_layer, _telegraph_layer, _shadow_layer, _actors_layer)
			var ground_changed: bool = (next_ground.get("tex") != _ground_draw_info.get("tex")
				or next_ground.get("vp") != _ground_draw_info.get("vp"))
			_ground_draw_info = next_ground
			# Camera movement changes uniforms on the same full-screen quad.
			if ground_changed:
				_ground_layer.queue_redraw()
			_telegraph_layer.queue_redraw()
			_shadow_layer.queue_redraw()
			_actors_layer.queue_redraw()
		else:
			_ground_draw_info = {}
			_ground_layer.visible = false
			_telegraph_layer.visible = false
			_shadow_layer.visible = false
			_actors_layer.visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if in_wave else CanvasItem.TEXTURE_FILTER_LINEAR
	if not wave_visible:
		background()
	if brotato.is_active():
		brotato.render(self)
		if _destination_hidden():
			buttons.clear()
			focus = -1
	else:
		Menus.title(self)
		if _has_wave_overlay():
			brotato.render_overlay(self)
	if help_open:
		Menus.help(self)
	if (brotato.phase in [BrotatoUI.Phase.LEVELUP, BrotatoUI.Phase.SHOP] or brotato.has_study_overlay()) and focus >= 0 and focus < buttons.size():
		var area: Rect2 = buttons[focus].rect
		brotato.th.corner_ticks(self, area.grow(5), brotato.th.c("accent"), 10)
	if wave_visible and not brotato.has_study_overlay() and not info.is_empty() and Time.get_ticks_msec() <= info_until:
		var vp := vp_size()
		var banner := Rect2((vp.x - 380.0) * 0.5, vp.y - 128.0, 380.0, 38.0)
		if brotato.th != null and brotato.th.is_mcs() and brotato.th.ui_tex("jade_tab") != null:
			draw_texture_rect(brotato.th.ui_tex("jade_tab"), banner, false, Color.WHITE)
			brotato.th.txt_center(self, "bold", banner, info, 13, brotato.th.c("ink_title"))
		else:
			draw_rect(banner, Color("101c21ee"))
			draw_rect(banner, Color("be9a62"), false, 1)
			centered(banner.position.x, banner.position.y + 8, banner.size.x, info, 16, GOLD)
	else:
		toast()
	if brotato.wave_outro != null:
		var alpha := brotato.wave_outro.cover_opacity()
		if alpha > 0.0:
			draw_rect(Rect2(Vector2.ZERO, vp_size()), Color(PhaseTransition.ink_color(brotato.th), alpha))
	transition.draw(self, brotato.th, vp_size())
