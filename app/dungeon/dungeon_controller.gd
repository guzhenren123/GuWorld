extends RefCounted

# 南疆问道 · 闯关模式独立控制器（与秘境守擂、青茅大厅完全解耦）

const ART = preload("res://app/dungeon/dungeon_art.gd")
const DUNGEON_FORGE = preload("res://app/dungeon/dungeon_forge.gd")
const DUNGEON_SIM = preload("res://rules/dungeon/dungeon_sim.gd")
const DUNGEON_RENDERER = preload("res://app/dungeon/dungeon_renderer.gd")
const DUNGEON_VIEW = preload("res://app/dungeon/dungeon_view.gd")
const DEPTH_CAMERA = preload("res://app/depth_camera.gd")
const BATTLE_MOTION = preload("res://app/battle_motion.gd")
const BATTLE_ART = preload("res://app/battle_art.gd")
const DISPLAY_SETTINGS = preload("res://app/display_settings.gd")

var active := false
var map_open := false
var floor_art := ""
var save_blocked := false
var paused := false:
	set(value):
		paused = value or save_blocked
		if paused:
			map_open = false
			browsing = false
			clear_input()
var phase := "play" # "play" | "victory" | "defeat"
var dsim := DUNGEON_SIM.new()
var browsing := false
var forge := DUNGEON_FORGE.new()
var depth_cam := DEPTH_CAMERA.new()
var motion := BATTLE_MOTION.new()
var battle_art := BATTLE_ART.new()
var hits: Array = []
var last_vp := Vector2(1280, 800)

var pending_dash := false
var pending_aim := Vector2.INF
var pending_right_skill := Vector2.INF
var show_fx := true
var detail := 1
var last_start_arena := "qingmao"
var meta
var load_error := ""

# 每帧渲染缓存（供 2.5D 四层复用）
var _frame_light_wp := Vector2(1110.0, 705.0)
var _frame_light_h := 38.0
var _frame_light_e := 0.0
var _frame_draw_list: Array = []
var _frame_scene_objects: Array[Dictionary] = []
var _frame_vis_enemies: Array = []
var _frame_player_occluded := false
var _frame_occluded_windups: Array = []
var _frame_cache_ready := false
var _scene_item_pool: Array[Dictionary] = []


func _sync_from_adapter(adapter) -> void:
	_frame_light_wp = adapter._frame_light_wp
	_frame_light_h = adapter._frame_light_h
	_frame_light_e = adapter._frame_light_e
	_frame_draw_list = adapter._frame_draw_list
	_frame_scene_objects = adapter._frame_scene_objects
	_frame_vis_enemies = adapter._frame_vis_enemies
	_frame_player_occluded = adapter._frame_player_occluded
	_frame_occluded_windups = adapter._frame_occluded_windups
	_frame_cache_ready = adapter._frame_cache_ready
	_scene_item_pool = adapter._scene_item_pool


func start(brotato, start_arena_id: String, combat_audio) -> void:
	brotato.ensure_loaded()
	meta = brotato.meta
	brotato._ensure_valid_setup_selection()
	last_start_arena = start_arena_id
	show_fx = bool(brotato.show_fx)
	detail = int(brotato.detail)
	var ch: Dictionary = brotato.defs.characters[clampi(int(brotato.setup_char), 0, brotato.defs.characters.size() - 1)]
	var sws: Array = brotato._starting_weapons_for(ch)
	var wid := str(sws[clampi(int(brotato.setup_weapon), 0, maxi(0, sws.size() - 1))]) if not sws.is_empty() else "weapon_ri_moon_blade"
	dsim.start_expedition(brotato.defs, str(ch["id"]), wid, start_arena_id, str(brotato.setup_difficulty), int(brotato.setup_seed), combat_audio, str(brotato.setup_dao_mode))
	dsim.sim.combat_mode = "guigu" if bool(brotato.guigu_mode) else "auto"
	_reset_motion()
	active = true
	save_blocked = false
	paused = false
	phase = "play"
	clear_input()


func _reset_motion() -> void:
	map_open = false
	floor_art = ART.floor_path(dsim.state)
	browsing = false
	forge.reset(dsim)
	motion = BATTLE_MOTION.new()
	battle_art.motion = motion
	motion.sync_if_needed(dsim.sim)
	_frame_cache_ready = false


func save_run(path: String) -> bool:
	if not active:
		return false
	var ok: bool = dsim.save_with_meta(path, meta)
	save_blocked = not ok
	if save_blocked:
		paused = true
	return ok


func has_pending_settlement() -> bool:
	return active and dsim.has_pending_settlement()


func recover_pending_save(brotato, path: String) -> bool:
	return DUNGEON_SIM.recover_pending(brotato.defs, path, brotato.meta)


func load_run(brotato, path: String, combat_audio) -> bool:
	load_error = "未找到有效地牢存档，当前局未变"
	if not brotato.ensure_loaded():
		return false
	# A failed load must not change the running expedition or presentation.
	var candidate = DUNGEON_SIM.load_saved(brotato.defs, path)
	if candidate == null:
		return false
	# Valid candidate first, then recover any pending cross-file settlement.
	# Failed meta/ack never discards the current active expedition.
	if candidate.has_pending_settlement() and not candidate.save_with_meta(path, brotato.meta):
		load_error = "地牢结算未完成，请修复存档后重试 F9"
		return false
	if candidate.meta_outbox.get("status") == "applied" and not bool(brotato.meta.lookup_receipt(candidate.meta_outbox.event).get("ok", false)):
		load_error = "地牢结算凭证无法核对，当前局未变"
		return false
	dsim = candidate
	meta = brotato.meta
	load_error = ""
	save_blocked = false
	last_start_arena = dsim.state.start_arena_id
	brotato.setup_char = maxi(0, brotato.defs.characters.find(dsim.run.char_def))
	var starters: Array = brotato._starting_weapons_for(dsim.run.char_def)
	brotato.setup_weapon = maxi(0, starters.find(dsim.state.start_weapon_id))
	brotato.setup_seed = dsim.run.rng.seed
	brotato.setup_difficulty = dsim.run.difficulty_id
	brotato.setup_dao_mode = dsim.run.dao_mode
	active = true
	phase = "victory" if dsim.campaign_won else ("defeat" if dsim.player_dead else "play")
	paused = phase == "play"
	brotato.guigu_mode = dsim.sim.combat_mode == "guigu"
	show_fx = bool(brotato.show_fx)
	detail = int(brotato.detail)
	dsim.sim.visual_fx_enabled = show_fx
	clear_input()
	hits.clear()
	_reset_motion()
	if combat_audio != null:
		combat_audio.bind_arena(dsim.sim)
	return true


func _autosave(desk) -> bool:
	if desk == null or not "dungeon_save_path" in desk:
		return true
	if save_run(str(desk.dungeon_save_path)):
		return true
	# Hold the settled in-memory result and forbid progression while the old
	# disk checkpoint remains unchanged. F5 or resume can retry this save.
	if "touch_controls" in desk:
		desk.touch_controls.reset()
	desk.notice("地牢保存/结算未完成，当前局保留；请按 F5 重试")
	return false


func exit() -> void:
	active = false
	map_open = false
	browsing = false
	floor_art = ""
	forge.reset(null)
	save_blocked = false
	paused = false
	phase = "play"
	clear_input()
	hits.clear()
	_frame_cache_ready = false


func clear_input() -> void:
	pending_dash = false
	pending_aim = Vector2.INF
	pending_right_skill = Vector2.INF


func is_live(brotato) -> bool:
	if not active or paused or map_open or forge.opened or save_blocked or phase != "play":
		return false
	if brotato.heroes.opened:
		return false
	if brotato.meta_ui != null and brotato.meta_ui.opened:
		return false
	if brotato.tut_ui != null and (brotato.tut_ui.tutorial_open or brotato.tut_ui.theme_picker_open or brotato.tut_ui.settings_open):
		return false
	return dsim.sim != null


func step(desk, brotato) -> void:
	if not is_live(brotato):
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
	var lmb := (held or tapped or touch_aim_held) and not bool(desk.mouse_blocked)
	var screen_pos: Vector2
	if touch_aim_held and touch_aim_pos.is_finite():
		screen_pos = touch_aim_pos
	elif tapped and not held:
		screen_pos = pending_aim
	else:
		screen_pos = desk.get_local_mouse_position()

	var aim_on := (bool(brotato.guigu_mode) or lmb) and Rect2(Vector2.ZERO, last_vp).has_point(screen_pos)
	var world_aim := depth_cam.unproject(screen_pos) if (aim_on and depth_cam.valid) else Vector2.ZERO
	var right_world := depth_cam.unproject(pending_right_skill) if (pending_right_skill.is_finite() and depth_cam.valid) else Vector2.INF
	var dash_held := pending_dash or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_SHIFT)
	clear_input()

	dsim.sim.combat_mode = "guigu" if bool(brotato.guigu_mode) else "auto"
	dsim.sim.guigu_fire_held = lmb
	var previous_sim = dsim.sim
	var was_cleared: bool = dsim.state.room_cleared
	motion.before_step(dsim.sim, detail > 0)
	dsim.step(dt, mv, aim_on, world_aim, dash_held, right_world)
	if browsing and not dsim.near_shrine():
		browsing = false
		hits.clear()
	if previous_sim != dsim.sim:
		# Rewind restored a different instance: never keep motion/audio bound
		# to the dead arena.
		_reset_motion()
		desk.combat_audio.bind_arena(dsim.sim)
		clear_input()
	else:
		motion.after_step(dsim.sim, dt)

	if dsim.campaign_won:
		phase = "victory"
	elif dsim.player_dead:
		phase = "defeat"
	if previous_sim != dsim.sim or (not was_cleared and dsim.state.room_cleared) or phase != "play":
		_autosave(desk)


func handle_key(desk, brotato, keycode: int) -> bool:
	if not active:
		return false
	if forge.opened and not paused:
		var action := forge.key_action(keycode, dsim)
		if not action.is_empty():
			return handle_action(desk, brotato, action)
		return true
	if map_open:
		if keycode in [KEY_ESCAPE, KEY_TAB]:
			return handle_action(desk, brotato, "dg_map_close")
		return true
	if keycode == KEY_ESCAPE:
		if browsing and not paused:
			browsing = false
			hits.clear()
			return true
		if phase == "play":
			if paused:
				return handle_action(desk, brotato, "dg_resume")
			paused = true
		return true
	if paused or phase != "play":
		return true
	match keycode:
		KEY_G:
			if dsim.can_refine():
				return handle_action(desk, brotato, "dg_forge")
			return false
		KEY_TAB:
			return handle_action(desk, brotato, "dg_map")
		KEY_F:
			if dsim.near_shrine():
				return handle_action(desk, brotato, "dg_forge" if dsim.can_refine() else "dg_browse")
			if not dsim.state.room_cleared and dsim.sim != null and dsim.WILD_GU.has_fleeing(dsim.sim):
				return handle_action(desk, brotato, "dg_refine_wild")
			return handle_action(desk, brotato, "dg_enter_portal") if dsim.near_portal_idx >= 0 else false
		KEY_E:
			if not dsim.state.room_cleared and not dsim.awaiting_wild_gu() and dsim.sim != null:
				return handle_action(desk, brotato, "dg_control")
			return handle_action(desk, brotato, "dg_enter_portal") if dsim.near_portal_idx >= 0 else false
		KEY_R:
			if not dsim.state.room_cleared and dsim.sim != null and dsim.sim.can_unseal_dark_limit():
				return handle_action(desk, brotato, "dg_unseal_dark")
			return false
		KEY_X:
			return handle_action(desk, brotato, "dg_overcast")
		KEY_Q:
			return handle_action(desk, brotato, "dg_guard")
		KEY_T:
			return handle_action(desk, brotato, "dg_stone")
		KEY_1, KEY_2, KEY_3, KEY_4:
			return handle_action(desk, brotato, "dg_km:%d" % (keycode - KEY_1))
		KEY_M:
			return handle_action(desk, brotato, "dg_toggle_aim")
		KEY_SPACE, KEY_SHIFT:
			pending_dash = true
			return true
	return false


func handle_action(desk, brotato, action: String) -> bool:
	if not active:
		return false
	if forge.opened and not paused:
		if forge.act(dsim, brotato, action):
			_autosave(desk)
		return true
	if map_open or action in ["dg_map", "dg_map_close"]:
		if action == "dg_map_close" or (action == "dg_map" and is_live(brotato)):
			map_open = action == "dg_map"
			clear_input()
			hits.clear()
			if desk != null and "touch_controls" in desk and desk.touch_controls != null:
				desk.touch_controls.reset()
		return true
	if action == "dg_browse":
		if is_live(brotato) and dsim.near_shrine() and not dsim.can_refine():
			browsing = not browsing
			hits.clear()
		return true
	if action.begins_with("dg_material:") or action.begins_with("dg_event_choice_") or action == "dg_c1_supply":
		if not browsing or not dsim.near_shrine() or not is_live(brotato):
			return true
	if action.begins_with("dg_material:"):
		if is_live(brotato):
			var res := dsim.buy_material(action.get_slice(":", 1))
			if res.ok:
				_autosave(desk)
			elif desk != null:
				desk.notice(res.get("reason", "无法购买"))
		return true
	if action.begins_with("dg_km:"):
		if is_live(brotato) and not dsim.state.room_cleared:
			dsim.sim.trigger_killer_move(int(action.get_slice(":", 1)))
		return true
	match action:
		"dg_forge":
			if is_live(brotato) and dsim.can_refine() and dsim.near_shrine():
				forge.open(dsim)
				clear_input()
				hits.clear()
				if desk != null and "touch_controls" in desk and desk.touch_controls != null:
					desk.touch_controls.reset()
			return true
		"dg_enter_portal":
			if not paused and phase == "play" and dsim.interact_near_portal(desk.combat_audio if desk != null else null):
				dsim.sim.combat_mode = "guigu" if bool(brotato.guigu_mode) else "auto"
				_reset_motion()
				clear_input()
				_autosave(desk)
			return true
		"dg_refine_wild":
			if not paused and phase == "play" and dsim.sim != null:
				dsim.WILD_GU.try_refine(dsim.sim)
			return true
		"dg_abandon_wild":
			if not paused and phase == "play" and dsim.abandon_wild_gu_and_settle():
				_autosave(desk)
			return true
		"dg_unseal_dark":
			if not paused and phase == "play" and dsim.sim != null:
				dsim.sim.unseal_dark_limit()
			return true
		"dg_c1_supply":
			if not paused and phase == "play":
				var sr := dsim.buy_chapter1_supply()
				if bool(sr.get("ok", false)):
					browsing = not dsim.shrine_action().is_empty()
					hits.clear()
					_autosave(desk)
				elif desk != null and not str(sr.get("reason", "")).is_empty():
					desk.notice(str(sr["reason"]))
			return true
		"dg_event_choice_0", "dg_event_choice_1", "dg_event_choice_2":
			if not paused and phase == "play":
				var idx := int(action.right(1))
				var er := dsim.choose_event_option(idx)
				if bool(er.get("ok", false)):
					browsing = not dsim.shrine_action().is_empty()
					hits.clear()
					_autosave(desk)
				elif desk != null and not str(er.get("reason", "")).is_empty():
					desk.notice(str(er["reason"]))
			return true
		"dg_pause":
			paused = true
			return true
		"dg_resume":
			if save_blocked and not _autosave(desk):
				return true
			paused = false
			return true
		"dg_dash":
			if not paused:
				pending_dash = true
			return true
		"dg_right_skill":
			if not paused and phase == "play" and not dsim.state.room_cleared and dsim.sim != null:
				dsim.sim.trigger_right_skill(dsim.sim.player_pos + dsim.sim.facing_dir * 260.0)
			return true
		"dg_overcast":
			if is_live(brotato):
				var enabled := not bool(dsim.run.cult.get("overcast_enabled", false))
				dsim.run.cult.overcast_enabled = enabled
				dsim.room_banner = "开启越阶强催 · 耗元 ×2.2，慎防反噬" if enabled else "已关闭越阶强催"
				dsim.room_banner_timer = 2.5
			return true
		"dg_guard", "dg_stone", "dg_control":
			if is_live(brotato) and not dsim.state.room_cleared:
				match action:
					"dg_guard": dsim.sim.trigger_defense_gu()
					"dg_stone": dsim.sim.try_stone_absorb(true)
					"dg_control": dsim.sim.trigger_control_gu()
			return true
		"dg_toggle_aim":
			brotato.guigu_mode = not bool(brotato.guigu_mode)
			if dsim.sim != null:
				dsim.sim.combat_mode = "guigu" if bool(brotato.guigu_mode) else "auto"
			return true
		"dg_retry":
			if (save_blocked or has_pending_settlement()) and not _autosave(desk):
				return true
			if desk != null and "dungeon_save_path" in desk and not recover_pending_save(brotato, str(desk.dungeon_save_path)):
				desk.notice("旧地牢结算尚未完成，不能覆盖")
				return true
			start(brotato, last_start_arena, desk.combat_audio if desk != null else null)
			_autosave(desk)
			return true
		"dg_to_title":
			if not _autosave(desk):
				return true
			exit()
			brotato.phase = brotato.Phase.NONE
			return true
		"dg_to_hub":
			if not _autosave(desk):
				return true
			exit()
			if desk != null:
				desk._act("bt_hub")
			return true
	return false


func current_arena_id() -> String:
	return str(dsim.state.arena_id) if active else "qingmao"


func prepare_25d_layers(brotato, paint, vp: Vector2, ground_node: Node2D,
		telegraph_node: Node2D, shadow_node: Node2D, actors_node: Node2D) -> Dictionary:
	return DUNGEON_RENDERER.prepare_layers(self, brotato, paint, vp, ground_node, telegraph_node, shadow_node, actors_node)


func draw_telegraphs(brotato, ui: CanvasItem, paint, vp: Vector2) -> void:
	DUNGEON_RENDERER.draw_telegraphs(self, brotato, ui, paint, vp)


func draw_shadows(brotato, ui: CanvasItem, paint, vp: Vector2) -> void:
	DUNGEON_RENDERER.draw_shadows(self, brotato, ui, paint, vp)


func draw_actors(brotato, ui: CanvasItem, paint, vp: Vector2) -> void:
	DUNGEON_RENDERER.draw_actors(self, brotato, ui, paint, vp)


func render_ui(desk, brotato) -> void:
	var vp: Vector2 = desk.get_viewport_rect().size
	last_vp = vp
	hits.clear()
	if phase == "play":
		DUNGEON_RENDERER.draw_overlay(self, brotato, desk, desk.art, vp)
		if forge.opened:
			forge.draw(self, desk, brotato, vp)
		elif map_open:
			DUNGEON_VIEW.draw_map(self, desk, brotato, vp)
		else:
			DUNGEON_VIEW.draw_hud(self, desk, brotato, vp, bool(brotato.touch_ui_active))
		if bool(brotato.touch_ui_active) and "touch_controls" in desk and desk.touch_controls != null and not paused and not map_open and not forge.opened:
			var rim: Color = brotato.th.c("accent").lerp(Color("f3d7a1"), 0.46)
			desk.touch_controls.draw(desk, brotato.th, vp, Color(rim, 0.80), bool(brotato.guigu_mode))
		if paused:
			DUNGEON_VIEW.draw_pause(self, desk, brotato, vp)
	else:
		DUNGEON_VIEW.draw_end(self, desk, brotato, vp)
	desk.buttons.clear()
	for i in range(hits.size() - 1, -1, -1):
		var h: Dictionary = hits[i]
		desk.buttons.append({"rect": h["rect"], "action": str(h["id"]), "enabled": bool(h.get("enabled", true))})
