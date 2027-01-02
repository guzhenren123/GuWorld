extends "res://app/desk.gd"

const Menus = preload("res://app/menus.gd")
const BrotatoUI = preload("res://app/brotato_ui.gd")
const CombatAudio = preload("res://app/combat_audio.gd")
const BgmPlayer = preload("res://app/bgm_player.gd")
const DisplaySettings = preload("res://app/display_settings.gd")
const PhaseTransition = preload("res://app/phase_transition.gd")
const TouchControls = preload("res://app/touch_controls.gd")
const HubController = preload("res://app/hub/hub_controller.gd")
const DungeonController = preload("res://app/dungeon/dungeon_controller.gd")
const GrowthController = preload("res://app/growth/integration/controller.gd")

const SAVE_PATH := "user://brotato.v1"
const DUNGEON_SAVE_PATH := "user://dungeon.v1"
const GRAPHICS_PATH := "user://graphics.cfg"

var brotato := BrotatoUI.new()
var hub := HubController.new()
var dungeon := DungeonController.new()
var growth := GrowthController.new()
var combat_audio := CombatAudio.new()
var bgm_player := BgmPlayer.new()
var display := DisplaySettings.new()
var transition := PhaseTransition.new()
var touch_controls := TouchControls.new()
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
			touch_controls.reset()
var help_open := false
var fx: bool:
	get:
		return brotato.show_fx
	set(value):
		brotato.show_fx = value
var mouse_blocked := false
var save_path := SAVE_PATH
var dungeon_save_path := DUNGEON_SAVE_PATH
var transitions_enabled := true
var _last_screen_tag := ""
var _last_transition_epoch := 0
var _last_back_msec := 0
var _ground_layer: Node2D
var _telegraph_layer: Node2D
var _shadow_layer: Node2D
var _actors_layer: Node2D
var _ground_draw_info: Dictionary = {}
var _paused_layer_drawn := false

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
	if DisplaySettings.is_mobile():
		brotato.guigu_mode = false
		brotato.mobile_perf_mode = true
		bgm_player.evict_unused_streams = true
	_load_graphics()
	# Reconcile already-persisted terminal outboxes without replacing the
	# title scene. Never let a later launch silently overwrite a pending slot.
	var survival_ready := brotato.recover_pending_save(save_path)
	var dungeon_ready := dungeon.recover_pending_save(brotato, dungeon_save_path)
	if not survival_ready or not dungeon_ready:
		notice("有旧存档或结算待处理；请读取原档后重试")
	_last_screen_tag = _screen_tag()
	_last_transition_epoch = brotato.transition_epoch
	brotato.touch_ui_active = touch_controls.is_active()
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
	if growth.active:
		growth.shutdown(self)
	art.finish_loading()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_request()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		_handle_app_paused()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST and growth.active:
		if growth.leave(self, false):
			get_tree().quit()


func _handle_back_request() -> void:
	if growth.active:
		growth.back(self)
		return
	if _cancel_equip_drag():
		return
	if help_open:
		_act("help")
		return
	if brotato.tut_ui != null:
		if brotato.tut_ui.settings_open:
			_act("settings_close")
			return
		if brotato.tut_ui.theme_picker_open:
			_act("theme_close")
			return
		if brotato.tut_ui.tutorial_open:
			_act("tut_close")
			return
	if brotato.meta_ui != null and brotato.meta_ui.opened:
		_act("meta_close")
		return
	if brotato.heroes.opened:
		_act("bt_gallery")
		return
	if hub.active:
		if not hub.modal.is_empty():
			hub.modal = ""
			hub.notice_text = ""
			queue_redraw()
		else:
			_act("hub_back_title")
		return
	if dungeon.active:
		if dungeon.phase == "play":
			dungeon.handle_key(self, brotato, KEY_ESCAPE)
			queue_redraw()
		else:
			_act("dg_to_hub")
		return
	if brotato.has_study_overlay():
		_act(brotato.expedition.killer.back_action() if brotato.study_page == "killer" else "study_close")
		return
	if brotato.phase_tag() == "shop" and brotato.ref_ui != null and brotato.ref_ui.is_open():
		_act("orb_back")
		return
	if brotato.phase_tag() == "wave":
		paused = not paused
		queue_redraw()
		return
	if brotato.phase_tag() == "setup":
		_act("back_title")
		return
	if brotato.phase_tag() == "none":
		var now := Time.get_ticks_msec()
		if _last_back_msec > 0 and now - _last_back_msec <= 2000:
			get_tree().quit()
		else:
			_last_back_msec = now
			notice("再按一次返回键退出游戏")


func _handle_app_paused() -> void:
	_cancel_equip_drag()
	if growth.active:
		growth.suspend(self, true)
		return
	if dungeon.active:
		if dungeon.phase == "play":
			dungeon.paused = true
			touch_controls.reset()
			queue_redraw()
		if not dungeon.save_run(dungeon_save_path):
			notice("地牢后台保存/结算未完成，当前局保留")
		return
	if brotato.run != null:
		if brotato.phase_tag() == "wave":
			paused = true
			queue_redraw()
		if not brotato.save_run(save_path):
			notice("守擂后台保存/结算未完成，当前局保留")


func _make_layer(z: int, shader_path: String, draw_cb: Callable) -> Node2D:
	var node := Node2D.new()
	node.z_index = z
	node.visible = false
	node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not shader_path.is_empty():
		var sh: Shader = null
		if FileAccess.file_exists(shader_path):
			sh = Shader.new()
			sh.code = FileAccess.get_file_as_string(shader_path)
		elif ResourceLoader.exists(shader_path):
			sh = ResourceLoader.load(shader_path) as Shader
		if sh != null:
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
	else:
		_ground_layer.draw_rect(Rect2(Vector2.ZERO, vp), Color.WHITE)


func _draw_telegraph_layer() -> void:
	if hub.active and brotato.depth_25d and hub.hub_sim.sim != null:
		hub.draw_telegraphs(_telegraph_layer, art, vp_size())
	elif dungeon.active and brotato.depth_25d and dungeon.dsim.sim != null:
		dungeon.draw_telegraphs(brotato, _telegraph_layer, art, vp_size())
	elif brotato.depth_25d and brotato.sim != null:
		brotato.draw_25d_telegraphs(_telegraph_layer, art, vp_size())


func _draw_shadow_layer() -> void:
	if hub.active and brotato.depth_25d and hub.hub_sim.sim != null:
		hub.draw_shadows(_shadow_layer, art, vp_size())
	elif dungeon.active and brotato.depth_25d and dungeon.dsim.sim != null:
		dungeon.draw_shadows(brotato, _shadow_layer, art, vp_size())
	elif brotato.depth_25d and brotato.sim != null:
		brotato.draw_25d_shadows(_shadow_layer, art, vp_size())


func _draw_actors_layer() -> void:
	if hub.active and brotato.depth_25d and hub.hub_sim.sim != null:
		hub.draw_actors(_actors_layer, art, vp_size(), brotato.heroes, brotato.th)
	elif dungeon.active and brotato.depth_25d and dungeon.dsim.sim != null:
		dungeon.draw_actors(brotato, _actors_layer, art, vp_size())
	elif brotato.depth_25d and brotato.sim != null:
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
		touch_controls.load_from(config)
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
	touch_controls.save_to(config)
	display.save_to(config)
	if config.save(GRAPHICS_PATH) != OK:
		notice("当前画质与显示设置无法保存")


func _sync_bgm() -> void:
	if bgm_player == null:
		return
	if growth.active:
		bgm_player.sync_state("hub", "qingmao", growth.focus != "field")
	elif brotato.wave_outro != null:
		bgm_player.sync_state("wave", brotato.current_arena_id(), paused)
	elif hub.active:
		bgm_player.sync_state("hub", "qingmao", paused)
	elif dungeon.active:
		bgm_player.sync_state("wave", dungeon.current_arena_id(), dungeon.paused)
	else:
		bgm_player.sync_state(brotato.phase_tag(), brotato.current_arena_id(), paused)


func _on_window_resized() -> void:
	_cancel_equip_drag()
	queue_redraw()


func _blur() -> void:
	mouse_blocked = false
	_cancel_equip_drag()
	brotato.expedition.killer.cancel_gesture()
	touch_controls.reset()
	if growth.active:
		growth.suspend(self, false)
	elif dungeon.active and dungeon.phase == "play":
		dungeon.paused = true
		queue_redraw()
	elif brotato.run and brotato.phase_tag() == "wave":
		paused = true
		queue_redraw()

func _save() -> void:
	if growth.active:
		growth.save(self)
		return
	if dungeon.active:
		notice("已保存地牢进度" if dungeon.save_run(dungeon_save_path) else "地牢保存/结算未完成，当前局保留；请按 F5 重试")
		return
	if brotato.run:
		notice("已保存本局进度" if brotato.save_run(save_path) else "守擂保存/结算未完成，当前局保留；请按 F5 重试")
	else:
		notice("当前页面无需保存")

func _protect_active_checkpoint() -> bool:
	if dungeon.active and (dungeon.save_blocked or dungeon.has_pending_settlement()):
		if not dungeon.save_run(dungeon_save_path):
			notice("地牢待结算未完成，不能丢弃当前局；请按 F5 重试")
			return false
	elif brotato.run != null and (brotato.save_blocked or brotato.has_pending_settlement()):
		if not brotato.save_run(save_path):
			notice("守擂待结算未完成，不能丢弃当前局；请按 F5 重试")
			return false
	return true


func _load() -> void:
	if not _protect_active_checkpoint():
		return
	if dungeon.active:
		_load_dungeon()
		return
	if brotato.load_run(save_path):
		hub.exit()
		buttons.clear()
		focus = -1
		mouse_blocked = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		paused = brotato.phase_tag() == "wave"
		help_open = false
		notice("已读取第 %d 波进度" % brotato.run.wave)
	else:
		notice(brotato.load_error)

func _load_dungeon() -> void:
	if not _protect_active_checkpoint():
		return
	if not dungeon.load_run(brotato, dungeon_save_path, combat_audio):
		notice(dungeon.load_error)
		return
	hub.exit()
	brotato.phase = BrotatoUI.Phase.NONE
	brotato.run = null
	brotato.sim = null
	brotato.heroes.opened = false
	brotato.meta_ui.close()
	brotato.tut_ui.settings_open = false
	brotato.tut_ui.tutorial_open = false
	brotato.tut_ui.theme_picker_open = false
	brotato.clear_input()
	dungeon.clear_input()
	touch_controls.reset()
	buttons.clear()
	focus = -1
	paused = false
	help_open = false
	mouse_blocked = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_paused_layer_drawn = false
	notice("已读取地牢第 %d 章第 %d 房" % [dungeon.dsim.state.chapter, dungeon.dsim.state.room])
	queue_redraw()

func _act(action: String) -> void:
	var key := action.get_slice(":", 0)
	var arg := action.get_slice(":", 1)
	focus = -1
	buttons.clear()
	queue_redraw()
	if growth.active:
		growth.action(self, action)
		return
	if action == "growth_open":
		if hub.active and hub.modal == "portal_dungeon" and _protect_active_checkpoint():
			growth.open(self)
		return
	if action == "open_settings":
		help_open = false
	var disp_msg := display.handle_action(action, get_window())
	if not disp_msg.is_empty():
		notice(disp_msg)
		_save_graphics()
		return
	if action == "save":
		_save()
		return
	if action == "load":
		_load()
		return
	if action == "load_dungeon":
		_load_dungeon()
		return
	if action in ["bt_hub", "bt_open", "back_title", "restart", "retry"] or action.begins_with("bt_portrait:"):
		if not _protect_active_checkpoint():
			return
	if action == "meta_reset_confirm":
		# Pending, unapplied events must commit before the user intentionally
		# clears visible statistics; reset retains consumed receipt identities.
		if not _protect_active_checkpoint() or not brotato.recover_pending_save(save_path) or not dungeon.recover_pending_save(brotato, dungeon_save_path):
			notice("仍有未完成结算，暂不能重置蛊界志")
			return
	if action == "bt_hub":
		paused = false
		help_open = false
		dungeon.exit()
		brotato.phase = BrotatoUI.Phase.NONE
		brotato.run = null
		brotato.sim = null
		brotato.heroes.opened = false
		brotato.meta_ui.close()
		hub.enter(brotato, combat_audio)
		_paused_layer_drawn = false
		return
	if action.begins_with("hub_") and hub.handle_action(self, brotato, action):
		_paused_layer_drawn = false
		return
	if action.begins_with("dg_") and dungeon.handle_action(self, brotato, action):
		_paused_layer_drawn = false
		return
	if action == "bt_open" or action.begins_with("bt_portrait:"):
		if hub.active:
			hub.exit()
		if dungeon.active:
			dungeon.exit()
	if brotato.dispatch(self, action):
		_paused_layer_drawn = false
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
			_paused_layer_drawn = false
			brotato.detail = (brotato.detail + 1) % BrotatoUI.BATTLE_ART.DETAIL_NAMES.size()
			notice("战斗画质 · " + BrotatoUI.BATTLE_ART.DETAIL_NAMES[brotato.detail])
			_save_graphics()
		"set_detail":
			_paused_layer_drawn = false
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
			_paused_layer_drawn = false
			brotato.show_fx = not brotato.show_fx
			notice("战斗特效 · " + ("开" if brotato.show_fx else "关"))
			_save_graphics()
		"toggle_25d":
			_paused_layer_drawn = false
			brotato.depth_25d = not brotato.depth_25d
			notice("2.5D 空间视角 · " + ("开" if brotato.depth_25d else "关（传统 2D）"))
			_save_graphics()
		"set_touch_mode":
			var label := touch_controls.set_mode(arg)
			brotato.touch_ui_active = touch_controls.is_active()
			notice("触控摇杆 · " + label)
			_save_graphics()
		"pause":
			paused = true
		"resume":
			paused = false
		"bt_abort":
			paused = false
			brotato.on_action("back_title")

func _cancel_equip_drag() -> bool:
	if brotato.expedition.drag_id == "":
		return false
	if brotato.expedition.drag_touch >= 0:
		pointer = Vector2(-1, -1)
	brotato.expedition.cancel_drag()
	mouse_blocked = false
	queue_redraw()
	return true


func _inventory_input(event: InputEvent) -> bool:
	var book := brotato.expedition
	if event is InputEventKey:
		if event.pressed and not event.echo and _cancel_equip_drag():
			return event.keycode == KEY_ESCAPE
		return false
	if not (event is InputEventMouseButton or event is InputEventMouseMotion \
			or event is InputEventScreenTouch or event is InputEventScreenDrag):
		return false
	if _destination_hidden() or _has_system_overlay() or help_open:
		_cancel_equip_drag()
		return false
	var touch: int = event.index if event is InputEventScreenTouch or event is InputEventScreenDrag else -1
	var left: bool = event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)
	if book.drag_id == "":
		if not left or not event.pressed or event.canceled:
			return false
		for entry in buttons:
			if not BrotatoUI.ui_hit_contains(entry, event.position):
				continue
			var id := book.drag_source(brotato, entry.action)
			if id == "" or not entry.get("enabled", true):
				return false
			# Godot can deliver the synthetic mouse press before ScreenTouch.
			# Only the native touch carries the finger index and cancellation.
			if touch < 0 and event.device == InputEvent.DEVICE_ID_EMULATION:
				return true
			pointer = event.position
			mouse_blocked = true
			_act(entry.action)
			book.begin_drag(id, event.position, touch)
			return true
		return false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		return _cancel_equip_drag()
	# Only the pointer that picked up the Gu can drop it. Ignore secondary
	# fingers, the mouse emulated by a touch, and the scroll wheel mid-drag.
	if touch != book.drag_touch:
		return true
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		pointer = event.position
		book.move_drag(pointer)
		queue_redraw()
	elif left and event.canceled:
		_cancel_equip_drag()
	elif left and not event.pressed:
		mouse_blocked = false
		pointer = event.position if touch < 0 else Vector2(-1, -1)
		book.release_drag(self, brotato, event.position)
		queue_redraw()
	return true


func _input(event: InputEvent) -> void:
	if growth.active:
		growth.input(self, event)
		get_viewport().set_input_as_handled()
		return
	if brotato.expedition.drag_id == "" and touch_controls.handle_event(event, self, brotato):
		brotato.touch_ui_active = touch_controls.is_active()
		return
	brotato.touch_ui_active = touch_controls.is_active()
	if brotato.study_page == "inventory" and _inventory_input(event):
		return
	if event is InputEventMouseMotion:
		pointer = event.position
		focus = -1
		if paused or brotato.phase_tag() != "wave" or _has_wave_overlay():
			queue_redraw()
		return
	if event is InputEventMouseButton and brotato.study_page == "killer" and not _has_system_overlay() and not _destination_hidden():
		var editor := brotato.expedition.killer
		var dragging := editor.drag != ""
		var drop := editor.pointer_action(event, buttons, brotato)
		if drop != "" or dragging or editor.drag != "":
			pointer = event.position
			if drop != "":
				_act(drop)
			queue_redraw()
			return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed and brotato.has_study_overlay() and not _has_system_overlay():
			_act(brotato.expedition.killer.back_action() if brotato.study_page == "killer" else "study_close")
			return
		if event.pressed and _battle_active():
			if hub.active:
				if hub.depth_cam.valid and not hub.depth_cam.is_screen_in_viewport(event.position):
					return
				hub.pending_right_skill = event.position
			elif dungeon.active:
				if dungeon.depth_cam.valid and not dungeon.depth_cam.is_screen_in_viewport(event.position):
					return
				dungeon.pending_right_skill = event.position
			else:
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
			if hub.active:
				if hub.depth_cam.valid and not hub.depth_cam.is_screen_in_viewport(event.position):
					return
				hub.pending_aim = event.position
			elif dungeon.active:
				if dungeon.depth_cam.valid and not dungeon.depth_cam.is_screen_in_viewport(event.position):
					return
				dungeon.pending_aim = event.position
			else:
				if brotato.depth_cam.valid and not brotato.depth_cam.is_screen_in_viewport(event.position):
					return
				brotato.pending_aim = event.position
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var k: int = event.keycode
	# Let the editor's Back action consume Esc while a drag is in flight.
	if k != KEY_ESCAPE or _has_system_overlay():
		brotato.expedition.killer.drag = ""
	if (k == KEY_SHIFT or k == KEY_SPACE) and _battle_active():
		if hub.active:
			hub.pending_dash = true
		elif dungeon.active:
			dungeon.pending_dash = true
		else:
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
		notice("场景美术视图" if art.enabled else "精简几何视图")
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
		if event.ctrl_pressed:
			_load_dungeon()
		else:
			_load()
		return
	# A combat hotkey (1–4 or R) must not choose a hidden upgrade or retry.
	if _destination_hidden() and k in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_R, KEY_N, KEY_Q, KEY_E, KEY_P, KEY_I, KEY_U, KEY_K, KEY_LEFT, KEY_RIGHT]:
		return
	if k in [KEY_Z, KEY_Y] and event.ctrl_pressed and brotato.study_page == "killer" \
			and brotato.expedition.killer.mode in ["edit", "single"] and not _has_system_overlay() and not _destination_hidden():
		_act("weave:redo" if k == KEY_Y or event.shift_pressed else "weave:undo")
		return
	if k == KEY_TAB and dungeon.active and not _has_wave_overlay() and (dungeon.map_open or dungeon.is_live(brotato)):
		_act("dg_map_close" if dungeon.map_open else "dg_map")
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
		if brotato.meta_ui != null and brotato.meta_ui.opened:
			if k == KEY_ESCAPE or k == KEY_G:
				_act("meta_close")
			return
		if paused and brotato.phase_tag() == "wave" and k not in [KEY_ESCAPE, KEY_P, KEY_I, KEY_U, KEY_K] and not brotato.has_study_overlay():
			return
		if brotato.handle_key(self, k):
			buttons.clear()
			focus = -1
			queue_redraw()
		elif k == KEY_ESCAPE and brotato.phase_tag() == "wave":
			paused = not paused
			queue_redraw()
		return
	if hub.active:
		if _has_wave_overlay():
			if k == KEY_ESCAPE:
				brotato.tut_ui.settings_open = false
				brotato.tut_ui.theme_picker_open = false
				brotato.tut_ui.tutorial_open = false
				queue_redraw()
			return
		if hub.handle_key(self, brotato, k):
			buttons.clear()
			focus = -1
			queue_redraw()
		return
	if dungeon.active:
		if _has_wave_overlay():
			if k == KEY_ESCAPE:
				brotato.tut_ui.settings_open = false
				brotato.tut_ui.theme_picker_open = false
				brotato.tut_ui.tutorial_open = false
				queue_redraw()
			return
		if dungeon.handle_key(self, brotato, k):
			buttons.clear()
			focus = -1
			queue_redraw()
		return
	if _has_wave_overlay():
		if k == KEY_ESCAPE:
			brotato.tut_ui.settings_open = false
			brotato.tut_ui.theme_picker_open = false
			brotato.tut_ui.tutorial_open = false
			queue_redraw()
		return
	# Title menu shortcuts (pure Brotato mode + 青茅大厅)
	match k:
		KEY_E:
			_act("bt_hub")
		KEY_ENTER, KEY_SPACE, KEY_1:
			_act("bt_open")
		KEY_2:
			_load()
		KEY_H:
			_act("bt_gallery")
		KEY_G:
			_act("open_meta")
		KEY_LEFT:
			_act("seed:-1")
		KEY_RIGHT:
			_act("seed:1")
		KEY_N:
			_act("random")

func _battle_active() -> bool:
	if growth.active:
		return growth.focus == "field"
	if hub.active:
		return not paused and not help_open and hub.is_live_movement(brotato)
	if dungeon.active:
		return not paused and not help_open and dungeon.is_live(brotato)
	return brotato.phase == BrotatoUI.Phase.WAVE and brotato.sim != null and not brotato.save_blocked and not paused \
		and not help_open and not brotato.heroes.opened and not (brotato.meta_ui != null and brotato.meta_ui.opened) and not _has_wave_overlay()


func _physics_process(_delta: float) -> void:
	brotato.touch_ui_active = touch_controls.is_active()
	if growth.active:
		if _battle_active():
			growth.step(self)
		return
	if _battle_active():
		if hub.active:
			hub.step(self, brotato)
		elif dungeon.active:
			dungeon.step(self, brotato)
		else:
			brotato.step_wave(self)
			# The last tick may have opened a shop, level-up or game-over panel.
			if brotato.phase != BrotatoUI.Phase.WAVE:
				touch_controls.reset()
				queue_redraw()
	else:
		brotato.clear_input()
		hub.clear_input()
		dungeon.clear_input()
		touch_controls.reset()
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
	if not transition.enabled or hub.active or dungeon.active or brotato.heroes.opened \
			or (brotato.meta_ui != null and brotato.meta_ui.opened) or _has_wave_overlay() \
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
	if growth.active:
		if growth.focus == "field" or not info.is_empty():
			if Time.get_ticks_msec() > info_until:
				info = ""
			queue_redraw()
		return
	if not is_physics_processing():
		return
	if _battle_active():
		if hub.active:
			hub.motion.sample(hub.hub_sim.sim, Engine.get_physics_interpolation_fraction())
		elif dungeon.active:
			dungeon.motion.sample(dungeon.dsim.sim, Engine.get_physics_interpolation_fraction())
		else:
			brotato.motion.sample(brotato.sim, Engine.get_physics_interpolation_fraction())
		queue_redraw()
	elif dungeon.active and dungeon.forge.ui.is_open() and not dungeon.paused and not _has_wave_overlay() and not help_open:
		dungeon.forge.tick(delta, dungeon.dsim)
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
	if growth.active:
		return "growth"
	if brotato.wave_outro != null:
		return "wave"
	var base := ""
	if hub.active and not brotato.is_active():
		base = "hub"
	elif dungeon.active and not brotato.is_active():
		base = "dungeon_" + dungeon.phase if dungeon.phase in ["victory", "defeat"] else "dungeon"
	else:
		base = brotato.phase_tag()
	if brotato.heroes.opened:
		return base + "|gallery"
	if brotato.meta_ui != null and brotato.meta_ui.opened:
		return base + "|meta"
	return base


func _visual_screen_tag(screen_tag: String) -> String:
	if screen_tag.ends_with("|gallery"):
		return "gallery"
	if screen_tag.ends_with("|meta"):
		return "meta"
	return screen_tag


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
		"meta":
			info_data["title"] = "宿命传承"
			info_data["subtitle"] = "蛊界志 · 成就与收录"
		"hub":
			info_data["title"] = "青茅大厅"
			info_data["subtitle"] = "演武试炼 · 备战秘境"
		"dungeon":
			info_data["title"] = "秘境地牢"
			info_data["subtitle"] = "步步为营 · 破阵求生"
		"dungeon_victory":
			info_data["title"] = "秘境通关"
			info_data["subtitle"] = "凯旋归来 · 满载而归"
			info_data["badge"] = "胜"
		"dungeon_defeat":
			info_data["title"] = "折戟秘境"
			info_data["subtitle"] = "整顿行囊 · 再入秘境"
			info_data["badge"] = "败"
		"none":
			info_data["title"] = "蛊界"
			info_data["subtitle"] = "蛊真人 · 土豆兄弟 纯 MOD 独立版"
	return info_data


func _has_system_overlay() -> bool:
	return brotato.tut_ui != null and (brotato.tut_ui.tutorial_open or brotato.tut_ui.theme_picker_open or brotato.tut_ui.settings_open)


func _has_wave_overlay() -> bool:
	return brotato.has_study_overlay() or _has_system_overlay()


var _loaded_dungeon_floor := ""


func _draw() -> void:
	focus_buttons = buttons.duplicate()
	if _loaded_dungeon_floor != dungeon.floor_art:
		_loaded_dungeon_floor = dungeon.floor_art
		art.trim_dungeon_textures(_loaded_dungeon_floor)
	brotato.touch_ui_active = touch_controls.is_active()
	var hub_visible := hub.active and not brotato.heroes.opened and not (brotato.meta_ui != null and brotato.meta_ui.opened) and hub.hub_sim.sim != null
	var dungeon_visible := dungeon.active and dungeon.phase == "play" and not brotato.heroes.opened and not (brotato.meta_ui != null and brotato.meta_ui.opened) and dungeon.dsim.sim != null
	var wave_visible := (not hub.active) and (not dungeon.active) and _screen_tag() == "wave" and brotato.sim != null
	if _ground_layer != null:
		if hub_visible and brotato.depth_25d:
			var next_h_ground := hub.prepare_25d_layers(art, vp_size(),
				_ground_layer, _telegraph_layer, _shadow_layer, _actors_layer, true)
			var h_changed: bool = (next_h_ground.get("tex") != _ground_draw_info.get("tex")
				or next_h_ground.get("vp") != _ground_draw_info.get("vp"))
			_ground_draw_info = next_h_ground
			if h_changed:
				_ground_layer.queue_redraw()
			_telegraph_layer.queue_redraw()
			_shadow_layer.queue_redraw()
			_actors_layer.queue_redraw()
			_paused_layer_drawn = false
		elif dungeon_visible and brotato.depth_25d:
			var next_d_ground := dungeon.prepare_25d_layers(brotato, art, vp_size(),
				_ground_layer, _telegraph_layer, _shadow_layer, _actors_layer)
			var d_changed: bool = (next_d_ground.get("tex") != _ground_draw_info.get("tex")
				or next_d_ground.get("vp") != _ground_draw_info.get("vp"))
			_ground_draw_info = next_d_ground
			if d_changed:
				_ground_layer.queue_redraw()
			_telegraph_layer.queue_redraw()
			_shadow_layer.queue_redraw()
			_actors_layer.queue_redraw()
			_paused_layer_drawn = false
		elif wave_visible and brotato.depth_25d:
			var next_ground := brotato.prepare_25d_layers(art, vp_size(),
				_ground_layer, _telegraph_layer, _shadow_layer, _actors_layer)
			var ground_changed: bool = (next_ground.get("tex") != _ground_draw_info.get("tex")
				or next_ground.get("vp") != _ground_draw_info.get("vp"))
			_ground_draw_info = next_ground
			# Camera movement changes uniforms on the same full-screen quad.
			var skip_static := paused and _paused_layer_drawn and not ground_changed and _ground_layer.visible
			if ground_changed:
				_ground_layer.queue_redraw()
			if not skip_static:
				_telegraph_layer.queue_redraw()
				_shadow_layer.queue_redraw()
				_actors_layer.queue_redraw()
			_paused_layer_drawn = paused
		else:
			_paused_layer_drawn = false
			_ground_draw_info = {}
			_ground_layer.visible = false
			_telegraph_layer.visible = false
			_shadow_layer.visible = false
			_actors_layer.visible = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not hub_visible and not dungeon_visible and not wave_visible:
		background()
	if growth.active:
		growth.draw(self)
	elif hub.active and not brotato.is_active():
		hub.render_ui(self, brotato)
		if _has_wave_overlay():
			brotato.render_overlay(self)
	elif dungeon.active and not brotato.is_active():
		dungeon.render_ui(self, brotato)
		if _has_wave_overlay():
			brotato.render_overlay(self)
	elif brotato.is_active():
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
