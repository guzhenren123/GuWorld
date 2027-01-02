extends RefCounted

# 青茅备战大厅独立控制器（连接规则模块 HubSim 与渲染/界面层）

const HUB_SIM = preload("res://rules/hub/hub_sim.gd")
const HUB_RENDERER = preload("res://app/hub/hub_renderer.gd")
const HUB_VIEW = preload("res://app/hub/hub_view.gd")
const DEPTH_CAMERA = preload("res://app/depth_camera.gd")
const BATTLE_MOTION = preload("res://app/battle_motion.gd")
const BATTLE_ART = preload("res://app/battle_art.gd")
const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")
const DISPLAY_SETTINGS = preload("res://app/display_settings.gd")

var active := false
var modal := ""
var hub_sim := HUB_SIM.new()
var depth_cam := DEPTH_CAMERA.new()
var motion := BATTLE_MOTION.new()
var battle_art := BATTLE_ART.new()
var hits: Array = []
var last_vp := Vector2(1280, 800)
var notice_text := ""

var pending_dash := false
var pending_aim := Vector2.INF
var pending_right_skill := Vector2.INF

var show_fx := true
var detail := 1
var mobile_perf_mode := false
var heroes_ref
var setup_dungeon_arena := "qingmao"


func enter(brotato, combat_audio, preserve_pos: bool = false) -> void:
	brotato.ensure_loaded()
	brotato._ensure_valid_setup_selection()
	heroes_ref = brotato.heroes
	show_fx = bool(brotato.show_fx)
	detail = int(brotato.detail)
	mobile_perf_mode = bool(brotato.mobile_perf_mode)
	var ch: Dictionary = brotato.defs.characters[clampi(int(brotato.setup_char), 0, brotato.defs.characters.size() - 1)]
	var sws: Array = brotato._starting_weapons_for(ch)
	var wid := str(sws[clampi(int(brotato.setup_weapon), 0, maxi(0, sws.size() - 1))]) if not sws.is_empty() else "weapon_ri_moon_blade"
	hub_sim.setup(brotato.defs, str(ch["id"]), wid, str(brotato.setup_difficulty), int(brotato.setup_seed), combat_audio, preserve_pos)
	motion = BATTLE_MOTION.new()
	battle_art.motion = motion
	motion.sync_if_needed(hub_sim.sim)
	active = true
	if not preserve_pos:
		modal = ""
	notice_text = ""
	clear_input()


func exit() -> void:
	active = false
	modal = ""
	notice_text = ""
	clear_input()
	hits.clear()


func clear_input() -> void:
	pending_dash = false
	pending_aim = Vector2.INF
	pending_right_skill = Vector2.INF


func is_live_movement(brotato) -> bool:
	if not active or not modal.is_empty():
		return false
	if brotato.heroes.opened:
		return false
	if brotato.meta_ui != null and brotato.meta_ui.opened:
		return false
	if brotato.tut_ui != null and (brotato.tut_ui.tutorial_open or brotato.tut_ui.theme_picker_open or brotato.tut_ui.settings_open):
		return false
	return true


func step(desk, brotato) -> void:
	if not is_live_movement(brotato):
		clear_input()
		return
	show_fx = bool(brotato.show_fx)
	detail = int(brotato.detail)
	var dt := float(desk.get_physics_process_delta_time())
	var mx := 0.0
	var my := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): mx -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): mx += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): my -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): my += 1.0
	var mv := Vector2(mx, my)

	var touch_on := false
	var touch_aim_held := false
	var touch_aim_pos := Vector2.INF
	if "touch_controls" in desk and desk.touch_controls != null:
		touch_on = desk.touch_controls.is_active()
		var tmv: Vector2 = desk.touch_controls.move_vec
		if tmv.length_squared() > 0.001:
			mv = tmv
		touch_aim_held = touch_on and bool(desk.touch_controls.aim_held)
		touch_aim_pos = desk.touch_controls.aim_pos

	var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if touch_on and not touch_aim_held and (desk.touch_controls.move_touch_id != -1 or DISPLAY_SETTINGS.is_mobile()):
		held = false
	var tapped := pending_aim.is_finite()
	var attack_held := (held or tapped or touch_aim_held) and not bool(desk.mouse_blocked)
	var screen_pos: Vector2
	if touch_aim_held and touch_aim_pos.is_finite():
		screen_pos = touch_aim_pos
	elif tapped and not held:
		screen_pos = pending_aim
	else:
		screen_pos = desk.get_local_mouse_position()

	var aim_world := Vector2.INF
	if attack_held and depth_cam.valid:
		aim_world = depth_cam.unproject(screen_pos)
	var right_world := Vector2.INF
	if pending_right_skill.is_finite() and depth_cam.valid:
		right_world = depth_cam.unproject(pending_right_skill)
	var dash_held := pending_dash or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_SHIFT)
	clear_input()

	motion.before_step(hub_sim.sim, detail > 0)
	hub_sim.step(dt, mv, attack_held, aim_world, dash_held, right_world)
	motion.after_step(hub_sim.sim, dt)


func handle_key(desk, brotato, keycode: int) -> bool:
	if not active:
		return false
	if keycode == KEY_ESCAPE:
		if not modal.is_empty():
			modal = ""
			notice_text = ""
			return true
		exit()
		brotato.phase = brotato.Phase.NONE
		return true
	if not modal.is_empty():
		if modal == "portal_dungeon" and keycode == KEY_E:
			desk._act("growth_open")
		return true
	match keycode:
		KEY_F, KEY_E:
			return handle_action(desk, brotato, "hub_interact") if not hub_sim.near_station.is_empty() else false
		KEY_R:
			hub_sim.reset_dummy_stats()
			return true
		KEY_G:
			brotato.meta_ui.open()
			return true
		KEY_H:
			brotato.heroes.toggle_book()
			return true
		KEY_SPACE, KEY_SHIFT:
			pending_dash = true
			return true
	return false


func interact_near() -> bool:
	if hub_sim.near_station.is_empty():
		return false
	var sid := str(hub_sim.near_station.get("id", ""))
	if sid == "station_meta":
		return false # 由 handle_action 打开 meta_ui
	modal = sid
	notice_text = ""
	clear_input()
	return true


func handle_action(desk, brotato, action: String) -> bool:
	if action == "hub_noop":
		return true
	if action == "hub_close":
		modal = ""
		notice_text = ""
		return true
	if action == "hub_back_title":
		exit()
		brotato.phase = brotato.Phase.NONE
		return true
	if action == "hub_open_setup":
		exit()
		brotato.start_setup()
		return true
	if action == "hub_open_meta":
		brotato.meta_ui.open()
		return true
	if action == "hub_open_gallery":
		brotato.heroes.toggle_book()
		return true
	if action == "hub_interact":
		if hub_sim.near_station.is_empty():
			return true
		var sid := str(hub_sim.near_station.get("id", ""))
		if sid == "station_meta":
			brotato.meta_ui.open()
		else:
			modal = sid
			notice_text = ""
			clear_input()
		return true
	if action == "hub_dash":
		pending_dash = true
		return true
	if action == "hub_right_skill":
		var target: Vector2 = hub_sim.sim.player_pos + hub_sim.sim.facing_dir * 260.0
		hub_sim.sim.trigger_right_skill(target)
		return true
	if action == "hub_dummy_reset":
		hub_sim.reset_dummy_stats()
		return true
	if action == "hub_dummy_cycle":
		hub_sim.cycle_dummy_mode()
		return true
	if action.begins_with("hub_dummy:"):
		hub_sim.set_dummy_mode(action.substr(10))
		return true
	if action.begins_with("hub_hero:"):
		brotato.setup_char = clampi(int(action.substr(9)), 0, maxi(0, brotato.defs.characters.size() - 1))
		brotato.setup_weapon = 0
		brotato._ensure_valid_setup_selection()
		enter(brotato, desk.combat_audio if desk != null else null, true)
		return true
	if action.begins_with("hub_look:"):
		var ci := clampi(int(action.substr(9)), 0, maxi(0, brotato.defs.characters.size() - 1))
		brotato.heroes.cycle(brotato.defs.characters[ci])
		return true
	if action.begins_with("hub_gu:"):
		var idx_w := int(action.substr(7))
		var ch_sel: Dictionary = brotato.defs.characters[clampi(int(brotato.setup_char), 0, brotato.defs.characters.size() - 1)]
		var sws: Array = brotato._starting_weapons_for(ch_sel)
		if idx_w >= 0 and idx_w < sws.size():
			var wid := str(sws[idx_w])
			if not brotato.meta.is_starting_weapon_unlocked(str(ch_sel["id"]), wid):
				notice_text = "未解锁：" + brotato.meta.starting_weapon_lock_hint(str(ch_sel["id"]), wid)
			else:
				brotato.setup_weapon = idx_w
				notice_text = ""
				enter(brotato, desk.combat_audio if desk != null else null, true)
		return true
	if action.begins_with("hub_arena:"):
		var idx_a := clampi(int(action.substr(10)), 0, maxi(0, brotato.defs.arenas.size() - 1))
		var aid := str(brotato.defs.arenas[idx_a].get("id", ""))
		if not brotato.meta.is_arena_unlocked(aid):
			notice_text = "未解锁：" + brotato.meta.arena_lock_hint(aid)
		else:
			brotato.setup_arena = idx_a
			notice_text = ""
		return true
	if action.begins_with("hub_diff:"):
		var did := DIFFICULTY.normalize(action.substr(9))
		if not brotato.meta.is_difficulty_unlocked(did):
			notice_text = "未解锁：" + brotato.meta.difficulty_lock_hint(did)
		else:
			brotato.setup_difficulty = did
			notice_text = ""
		return true
	if action.begins_with("hub_dao_mode:"):
		brotato.setup_dao_mode = brotato.RUN_STATE.normalize_dao_mode(action.substr(13))
		notice_text = "已切换为" + ("硬核道途（无硬保底 · 炸炉可毁主蛊）" if brotato.setup_dao_mode == "hardcore" else "休闲道途（双败保底 · 不毁主蛊）")
		return true
	if action.begins_with("hub_dg_arena:"):
		var dg_aid := action.substr(13)
		if dg_aid in ["qingmao", "stone_forest"]:
			setup_dungeon_arena = dg_aid
			notice_text = ""
		return true
	if action == "hub_launch_survival":
		if desk != null and "save_path" in desk and not brotato.recover_pending_save(str(desk.save_path)):
			notice_text = "旧守擂结算尚未完成，不能覆盖；请恢复存档后重试"
			return true
		# 1.A：由玩家在出征浮层确认后正式离开大厅进入秘境守擂
		exit()
		brotato._ensure_valid_setup_selection()
		brotato.start_new_run()
		if desk != null and "save_path" in desk:
			if not brotato.save_run(str(desk.save_path)):
				desk.notice("守擂保存/结算未完成，请按 F5 重试")
		return true
	if action == "hub_launch_dungeon":
		if desk != null and "dungeon" in desk and desk.dungeon != null:
			if not desk.dungeon.recover_pending_save(brotato, str(desk.dungeon_save_path)):
				notice_text = "旧地牢结算尚未完成，不能覆盖；请恢复存档后重试"
				return true
			exit()
			desk.dungeon.start(brotato, setup_dungeon_arena, desk.combat_audio)
			desk.dungeon._autosave(desk)
		return true
	return false


func prepare_25d_layers(paint, vp: Vector2, ground_node: Node2D, telegraph_node: Node2D,
		shadow_node: Node2D, actors_node: Node2D, depth_25d: bool) -> Dictionary:
	return HUB_RENDERER.prepare_layers(self, paint, vp, ground_node, telegraph_node, shadow_node, actors_node, depth_25d)


func draw_telegraphs(ui: CanvasItem, paint, vp: Vector2) -> void:
	HUB_RENDERER.draw_telegraphs(self, ui, paint, vp)


func draw_shadows(ui: CanvasItem, paint, vp: Vector2) -> void:
	HUB_RENDERER.draw_shadows(self, ui, paint, vp)


func draw_actors(ui: CanvasItem, paint, vp: Vector2, heroes, th) -> void:
	HUB_RENDERER.draw_actors(self, ui, paint, vp, heroes, th)


func render_ui(desk, brotato) -> void:
	var vp: Vector2 = desk.get_viewport_rect().size
	# Flat mode draws the entire courtyard here, without prepare_25d_layers.
	if not brotato.depth_25d and hub_sim.sim != null:
		HUB_RENDERER.begin_frame(self, vp, false)
	hits.clear()
	HUB_RENDERER.draw_overlay_fx(self, desk, desk.art, vp, brotato.th)
	HUB_VIEW.draw_hud(self, desk, brotato, vp, bool(brotato.touch_ui_active))
	if bool(brotato.touch_ui_active) and "touch_controls" in desk and desk.touch_controls != null and modal.is_empty():
		var rim: Color = brotato.th.c("accent").lerp(Color("f3d7a1"), 0.46)
		desk.touch_controls.draw(desk, brotato.th, vp, Color(rim, 0.80), true)
	if not modal.is_empty():
		HUB_VIEW.draw_modal(self, desk, brotato, vp)
	desk.buttons.clear()
	for i in range(hits.size() - 1, -1, -1):
		var h: Dictionary = hits[i]
		desk.buttons.append({"rect": h["rect"], "action": str(h["id"]), "enabled": bool(h.get("enabled", true))})
