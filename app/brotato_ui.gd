extends RefCounted

signal wave_cleared(arena)

const MOD_CATALOG = preload("res://rules/brotato/mod_catalog.gd")
const RUN_STATE = preload("res://rules/brotato/run_state.gd")
const DIFFICULTY = RUN_STATE.DIFFICULTY
const ARENA_SIM = preload("res://rules/brotato/arena_sim.gd")
const ARENA_SNAPSHOT = preload("res://rules/brotato/arena_snapshot.gd")
const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const REFINE = preload("res://rules/brotato/refinement_system.gd")
const GU_VFX = preload("res://rules/brotato/gu_vfx_atlas.gd")
const WEAPON_KM = preload("res://rules/brotato/weapon_and_km.gd")
const BATTLE_ART = preload("res://app/battle_art.gd")
const BATTLE_HUD = preload("res://app/battle_hud.gd")
const GU_ATTACK_ART = preload("res://app/gu_attack_art.gd")
const GU_SIGNATURE_ART = preload("res://app/gu_signature_art.gd")
const HUD_AQUA := Color("94dcb9")
const HEROES = preload("res://app/heroes.gd")
const SAVE = preload("res://adapters/save.gd")
const THEMES = preload("res://app/themes.gd")
const TUTORIAL_UI = preload("res://app/tutorial_ui.gd")
const REFINEMENT_UI = preload("res://app/refinement_ui.gd")
const COMPENDIUM_UI = preload("res://app/compendium_ui.gd")
const META_PROGRESS = preload("res://rules/brotato/meta_progress.gd")
const META_TX = preload("res://rules/brotato/meta_transaction.gd")
const META_UI = preload("res://app/meta_ui.gd")
const ICE_BLADE_ART = preload("res://app/ice_blade_art.gd")
const EXTREME_ART = preload("res://app/extreme_art.gd")
const DISPLAY_SETTINGS = preload("res://app/display_settings.gd")
const DEPTH_CAMERA = preload("res://app/depth_camera.gd")
const WAVE_OUTRO = preload("res://app/wave_outro.gd")
const SETUP_AWAKEN_VIEW = preload("res://app/ui/setup_awaken_view.gd")
const LEVELUP_END_VIEW = preload("res://app/ui/levelup_end_view.gd")
const BATTLE_RENDERER = preload("res://app/ui/battle_renderer.gd")
const CHARACTER_BOOK = preload("res://app/compendium/character_book.gd")
const REWARDS = preload("res://app/compendium/rewards.gd")
const EXPEDITION_UI = preload("res://app/expedition_ui.gd")

const PICKUP_ATLAS := BATTLE_RENDERER.PICKUP_ATLAS
const PICKUP_GRADES := BATTLE_RENDERER.PICKUP_GRADES
const GUTSTONE_DRAW_RADIUS := BATTLE_RENDERER.GUTSTONE_DRAW_RADIUS
const ARENA_LIGHTING := BATTLE_RENDERER.ARENA_LIGHTING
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
var mobile_perf_mode := false

enum Phase { NONE, SETUP, AWAKEN, WAVE, LEVELUP, SHOP, VICTORY, DEFEAT }

var defs
var catalog # Alias for main.gd compatibility
var th: THEMES
var tut_ui: TUTORIAL_UI
var ref_ui: REFINEMENT_UI
var comp_ui: COMPENDIUM_UI
var meta: META_PROGRESS
var meta_ui: META_UI
var run_meta_settled := false
var meta_outbox: Dictionary = {}
var discovery_pending := false
var save_blocked := false
var load_error := ""
var last_run_meta_report: Dictionary = {}
var setup_lock_notice := ""
var disp: DISPLAY_SETTINGS
var heroes := HEROES.new()
var study_page := ""
var study_stat := "stat_max_hp"
var expedition := EXPEDITION_UI.new()
var battle_art := BATTLE_ART.new()
var battle_hud := BATTLE_HUD.new()
var hud_layout := BATTLE_HUD.DEFAULT_LAYOUT
var depth_cam := DEPTH_CAMERA.new()
var depth_25d := true
var motion := battle_art.motion
var pending_dash := false
var pending_aim := Vector2.INF
var pending_right_skill := Vector2.INF
var _last_view_size := Vector2.ZERO
var _last_draw_offset := Vector2.ZERO
var _warmed_gu := {}
var detail := 1
var show_fx := true:
	set(value):
		show_fx = value
		if sim != null:
			sim.visual_fx_enabled = value
			if not value:
				clear_fx()

var phase: int = Phase.NONE
var setup_char := 0
var setup_weapon := 0
var setup_arena := 0
var setup_seed := 42
var setup_difficulty := DIFFICULTY.STANDARD
var setup_dao_mode := RUN_STATE.DAO_MODE_CASUAL

var awaken_sub := "main" # "main", "extreme_pick", "path_pick"
var manual_aim := false
var guigu_mode := true
var hud_controls_open := false
var touch_ui_active := false

var run
var combat_audio
var wave_outro: WAVE_OUTRO
var transition_epoch := 0
# Only the five lists removed at wave end need a presentation copy.
var battle_objects:
	get:
		return wave_outro if wave_outro != null else sim
# Keep the same lighting and bar budgets as the frozen frame while the
# number of targets drops. Otherwise distant bars and effects can pop in.
var battle_enemy_count: int:
	get:
		return wave_outro.bodies.size() if wave_outro != null else sim.enemies.size()
var battle_pressure: float:
	get:
		return wave_outro.pressure if wave_outro != null else float(run.cult.get("yali", 0.0))
var sim:
	set(value):
		if sim != null:
			sim.wave_cleared.disconnect(wave_cleared.emit)
		sim = value
		wave_outro = null
		hud_controls_open = false
		motion = BATTLE_ART.MOTION.new()
		battle_art.motion = motion
		clear_input()
		_last_view_size = Vector2.ZERO
		depth_cam.valid = false
		_frame_cache_ready = false
		if sim != null:
			sim.visual_fx_enabled = show_fx
			sim.wave_cleared.connect(wave_cleared.emit)
			# The first input may arrive before the next draw sets up the camera.
			motion.sync_if_needed(sim)
			if combat_audio != null:
				combat_audio.bind_arena(sim)
var hits: Array = []

var last_vp := Vector2(1280, 800)


func ensure_loaded() -> bool:
	if defs == null:
		defs = MOD_CATALOG.new()
		if not defs.load_all():
			return false
		catalog = defs
	if th == null:
		th = THEMES.new()
		th.ensure_loaded()
	if tut_ui == null:
		tut_ui = TUTORIAL_UI.new()
	if ref_ui == null:
		ref_ui = REFINEMENT_UI.new()
	if comp_ui == null:
		comp_ui = COMPENDIUM_UI.new()
	if meta == null:
		meta = META_PROGRESS.new()
	meta.load_data()
	if meta_ui == null:
		meta_ui = META_UI.new()
	if disp == null:
		disp = DISPLAY_SETTINGS.new()
	return true


func phase_tag() -> String:
	match phase:
		Phase.SETUP: return "setup"
		Phase.AWAKEN: return "awaken"
		Phase.WAVE: return "wave"
		Phase.LEVELUP: return "levelup"
		Phase.SHOP: return "shop"
		Phase.VICTORY: return "victory"
		Phase.DEFEAT: return "defeat"
		_: return "none"


func current_arena_id() -> String:
	if run != null and not str(run.arena_id).is_empty():
		return str(run.arena_id)
	if phase == Phase.SETUP and defs != null and not defs.arenas.is_empty():
		var idx := clampi(setup_arena, 0, defs.arenas.size() - 1)
		return str(defs.arenas[idx].get("id", ""))
	return ""


func clear_fx() -> void:
	if sim != null:
		sim.fx_rings.clear()
		sim.fx_impacts.clear()
		for enemy in sim.enemies:
			enemy.erase("hit_pose")
		sim.fx_floats.clear()
		sim.dash_ghosts.clear()
		sim.shake_amp = 0.0
		sim.shake_offset = Vector2.ZERO


func has_save(path: String) -> bool:
	return FileAccess.file_exists(path)


func _terminal_event() -> Dictionary:
	if run == null or phase not in [Phase.VICTORY, Phase.DEFEAT]:
		return {}
	return META_TX.make_event(run, run.meta_run_id, "survival", phase == Phase.VICTORY, int(run.wave))


func has_pending_settlement() -> bool:
	if run != null and phase in [Phase.VICTORY, Phase.DEFEAT] and meta_outbox.is_empty():
		meta_outbox = META_TX.make_outbox(_terminal_event())
	return meta_outbox.get("status") == "pending"


func _save_payload() -> Dictionary:
	if run == null:
		return {}
	has_pending_settlement()
	var app_key: String = str(heroes.current(run.char_def).get("key", ""))
	var data := {
		"brotato_save": true,
		"resume_version": 2,
		"phase": phase_tag(),
		"appearance": app_key,
		"run": run.snapshot(),
		"run_id": run.meta_run_id,
		"meta_outbox": meta_outbox.duplicate(true),
		"discovery_pending": discovery_pending,
		"setup_weapon": setup_weapon,
		"guigu_mode": guigu_mode,
	}
	if phase == Phase.WAVE:
		if sim == null:
			return {}
		data["battle"] = ARENA_SNAPSHOT.capture(sim)
	elif phase == Phase.SHOP:
		data["shop_tab"] = comp_ui.tab
		data["selected_weapon"] = comp_ui.sel_weapon
		if ref_ui.is_open():
			data["orbit"] = ref_ui.session
	return data


func save_run(path: String, writer := Callable()) -> bool:
	if run == null:
		return false
	has_pending_settlement()
	var event: Dictionary = meta_outbox.get("event", {})
	if not META_TX.valid_outbox(meta_outbox, _terminal_event()) or not recover_pending_save(path, event, false, run.meta_run_id):
		save_blocked = true
		return false
	if not meta_outbox.is_empty() and _parse_save(_save_payload()).is_empty():
		save_blocked = true
		return false
	# A safe-phase discovery is a monotonic codex update, but must also be
	# recoverable if the process exits after the run write and before meta.
	discovery_pending = phase in [Phase.SHOP, Phase.LEVELUP]
	var write_run := func() -> bool:
		var data := _save_payload()
		return not data.is_empty() and (bool(writer.call(data, path)) if writer.is_valid() else SAVE.write_data(data, path))
	var ok := META_TX.flush(meta, meta_outbox, write_run)
	if ok and discovery_pending:
		ok = bool(meta.apply_discoveries(run).get("ok", false))
		if ok:
			discovery_pending = false
			ok = bool(write_run.call())
			if not ok:
				discovery_pending = true
	save_blocked = not ok
	if save_blocked:
		clear_input()
	run_meta_settled = meta_outbox.get("status") == "applied" or meta_outbox.get("status") == "legacy"
	last_run_meta_report = meta_outbox.get("report", {}).duplicate(true)
	return ok


func _read_save(path: String) -> Variant:
	var parsed: Variant = SAVE.read_data(path)
	if not (parsed is Dictionary) and FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null and f.get_length() <= SAVE.MAX_BYTES:
			parsed = JSON.parse_string(f.get_as_text())
			f.close()
	return parsed


func recover_pending_save(path: String, current_event := {}, strict := true, current_id := "") -> bool:
	if not FileAccess.file_exists(path):
		return true
	var raw: Variant = _read_save(path)
	if not raw is Dictionary:
		return false
	var suspect: bool = META_TX.has_outbox_data(raw) or (raw.has("discovery_pending") and (not raw.discovery_pending is bool or raw.discovery_pending))
	if not raw.has("resume_version"):
		return not suspect and (not strict or not _parse_save(raw).is_empty())
	if not raw.resume_version is int or raw.resume_version not in [1, 2]:
		return not strict and not suspect
	if raw.resume_version == 1:
		return not suspect
	if not raw.get("meta_outbox") is Dictionary:
		return false
	var box: Dictionary = raw.meta_outbox
	if box.is_empty() and not bool(raw.get("discovery_pending", false)):
		return not raw.has("discovery_pending") or raw.discovery_pending is bool
	var candidate := _parse_save(raw)
	if candidate.is_empty():
		return false
	if candidate.discovery_pending:
		if not bool(meta.apply_discoveries(candidate.run).get("ok", false)):
			return false
		raw.discovery_pending = false
		return SAVE.write_data(raw, path)
	if box.status == "legacy":
		return true
	if not current_id.is_empty() and candidate.run.meta_run_id == current_id:
		return not current_event.is_empty() and candidate.outbox.get("event") == current_event
	if box.status == "applied":
		return bool(meta.lookup_receipt(box.event).get("ok", false))
	raw.meta_outbox = candidate.outbox
	return META_TX.flush(meta, candidate.outbox, func() -> bool: return SAVE.write_data(raw, path))


func load_run(path: String) -> bool:
	load_error = "未找到有效守擂存档"
	if not FileAccess.file_exists(path):
		return false
	return open_save(_read_save(path), path)


func _guard_run_action(desk, action: String) -> bool:
	if desk == null or not "save_path" in desk:
		return true
	# Leave the retry controls responsive, but not the game/economy while
	# an unacknowledged terminal result or failed save is outstanding.
	if (action in ["retry", "restart", "back_title", "bt_open"] and has_pending_settlement()) or (save_blocked and action not in ["save", "load", "load_dungeon", "open_meta", "meta_close", "open_settings", "settings_close"] and not action.begins_with("meta_")):
		if not _autosave(desk):
			return false
	if action in ["start_run", "retry"] and not recover_pending_save(str(desk.save_path)):
		desk.notice("旧守擂结算或存档尚未处理，不能覆盖")
		return false
	return true


func dispatch(desk, action: String) -> bool:
	ensure_loaded()
	if not _guard_run_action(desk, action):
		return true
	if action == "bt_open":
		start_setup()
		return true
	if action == "bt_gallery":
		heroes.toggle_book()
		return true
	if action == "open_meta" or action == "meta_close" or action.begins_with("meta_"):
		return meta_ui.handle_action(action, meta, defs)
	if action.begins_with("bt_portrait:"):
		setup_char = clampi(int(action.substr(12)), 0, maxi(0, defs.characters.size() - 1))
		setup_weapon = 0
		start_setup()
		return true
	var res := on_action(action)
	if res == "":
		return false
	if res == "save":
		_autosave(desk)
	elif res == "locked" and desk != null and not setup_lock_notice.is_empty():
		desk.notice(setup_lock_notice)
		setup_lock_notice = ""
	return true


func handle_key(desk, keycode: int) -> bool:
	var guard := "input"
	if phase == Phase.SETUP and keycode in [KEY_ENTER, KEY_SPACE]:
		guard = "start_run"
	elif phase in [Phase.VICTORY, Phase.DEFEAT] and keycode == KEY_R:
		guard = "retry"
	if not _guard_run_action(desk, guard):
		return true
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = keycode
	var res := on_key(ev)
	if res == "save":
		_autosave(desk)
	return res != ""


func _autosave(desk) -> bool:
	if desk == null or not "save_path" in desk:
		return true
	if save_run(str(desk.save_path)):
		return true
	desk.notice("守擂保存/结算未完成，当前进度保留；请按 F5 重试")
	return false


func step_idle(delta: float) -> bool:
	if save_blocked:
		return false
	if phase == Phase.SHOP and comp_ui != null and comp_ui.stone_anim_active:
		var paused_ov: bool = tut_ui.tutorial_open or tut_ui.theme_picker_open or tut_ui.settings_open
		return false if paused_ov else comp_ui.tick_stone_animation(delta)
	if phase == Phase.SHOP and ref_ui != null and ref_ui.is_open():
		var paused_ov: bool = tut_ui.tutorial_open or tut_ui.theme_picker_open or tut_ui.settings_open
		ref_ui.tick(delta, run, paused_ov)
		return not paused_ov
	return false


func clear_input() -> void:
	pending_dash = false
	pending_aim = Vector2.INF
	pending_right_skill = Vector2.INF


func step_wave(desk) -> void:
	if save_blocked or phase != Phase.WAVE or sim == null:
		return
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
		var touch_mv: Vector2 = desk.touch_controls.move_vec
		if touch_mv.length_squared() > 0.001:
			mv = touch_mv
		touch_aim_held = touch_on and bool(desk.touch_controls.aim_held)
		touch_aim_pos = desk.touch_controls.aim_pos
	var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if touch_on and not touch_aim_held and (desk.touch_controls.move_touch_id != -1 or DISPLAY_SETTINGS.is_mobile()):
		held = false
	var tapped := pending_aim.is_finite()
	var lmb := (held or tapped or touch_aim_held) and not bool(desk.mouse_blocked)
	var mpos: Vector2
	if touch_aim_held and touch_aim_pos.is_finite():
		mpos = touch_aim_pos
	elif tapped and not held:
		mpos = pending_aim
	else:
		mpos = desk.get_local_mouse_position()
	var r_pos: Vector2 = pending_right_skill
	var dash_held := pending_dash or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_SHIFT)
	clear_input()
	var ev := tick(dt, mv, lmb, mpos, dash_held, r_pos)
	if ev in ["wave_end", "victory", "defeat"]:
		_autosave(desk)


func render(desk) -> void:
	ensure_loaded()
	if wave_outro != null:
		# Neither the frozen HUD nor the unseen destination has live buttons.
		desk.buttons.clear()
		_draw_wave(desk, desk.art, desk.vp_size())
		hits.clear()
		return
	if heroes.opened:
		desk.buttons.clear()
		heroes.render(desk, defs.characters)
		return
	if meta_ui.opened:
		var mvp: Vector2 = desk.get_viewport_rect().size
		hits.clear()
		meta_ui.render(desk, desk.art, th, meta, defs, heroes, hits, mvp)
		desk.buttons.clear()
		for i in range(hits.size() - 1, -1, -1):
			var h: Dictionary = hits[i]
			desk.buttons.append({"rect": h["rect"], "action": str(h["id"]), "enabled": h.get("enabled", true)})
		return
	var vp: Vector2 = desk.get_viewport_rect().size
	draw_ui(desk, desk.art, vp)
	desk.buttons.clear()
	# Add full-canvas orbit drop area at lowest click priority when Orbit Stage is active
	if phase == Phase.SHOP and ref_ui.is_open() and str(ref_ui.session.get("phase", "")) == "orbiting" \
			and not (tut_ui.settings_open or tut_ui.tutorial_open or tut_ui.theme_picker_open):
		hits.push_front({"id": "orb_drop", "rect": Rect2(20, 70, vp.x - 390, vp.y - 90), "enabled": true})
	# Reverse hits so foreground overlays/buttons win clicks before background rects
	for i in range(hits.size() - 1, -1, -1):
		var h: Dictionary = hits[i]
		var button := {"rect": h["rect"], "action": str(h["id"]), "enabled": h.get("enabled", true)}
		if h.has("shape"):
			button["shape"] = h["shape"]
		desk.buttons.append(button)


func render_overlay(desk) -> void:
	ensure_loaded()
	if not (tut_ui.tutorial_open or tut_ui.theme_picker_open or tut_ui.settings_open):
		return
	var vp: Vector2 = desk.get_viewport_rect().size
	last_vp = vp
	hits.clear()
	if tut_ui.tutorial_open:
		var ext_src = run.ext if run != null else _ext_fallback()
		tut_ui.draw_tutorial(desk, th, ext_src, hits, vp)
	tut_ui.draw_theme_picker(desk, th, hits, vp)
	tut_ui.draw_settings(desk, th, disp, detail, BATTLE_ART.DETAIL_NAMES, show_fx, hud_layout, hits, vp)
	desk.buttons.clear()
	for i in range(hits.size() - 1, -1, -1):
		var h: Dictionary = hits[i]
		desk.buttons.append({"rect": h["rect"], "action": str(h["id"]), "enabled": h.get("enabled", true)})


func is_active() -> bool:
	return phase != Phase.NONE or heroes.opened or (meta_ui != null and meta_ui.opened)


func _ensure_valid_setup_selection() -> void:
	if defs == null or meta == null:
		return
	if not defs.arenas.is_empty():
		var cur_aid := str(defs.arenas[clampi(setup_arena, 0, defs.arenas.size() - 1)].get("id", ""))
		if not meta.is_arena_unlocked(cur_aid):
			for i in range(defs.arenas.size()):
				if meta.is_arena_unlocked(str(defs.arenas[i].get("id", ""))):
					setup_arena = i
					break
	if not meta.is_difficulty_unlocked(setup_difficulty):
		for did in DIFFICULTY.ORDER:
			if meta.is_difficulty_unlocked(did):
				setup_difficulty = did
				break
	if not defs.characters.is_empty():
		var ch: Dictionary = defs.characters[clampi(setup_char, 0, defs.characters.size() - 1)]
		var cid := str(ch.get("id", ""))
		var sws := _starting_weapons_for(ch)
		setup_weapon = clampi(setup_weapon, 0, maxi(0, sws.size() - 1))
		if not sws.is_empty() and not meta.is_starting_weapon_unlocked(cid, str(sws[setup_weapon])):
			for wi in range(sws.size()):
				if meta.is_starting_weapon_unlocked(cid, str(sws[wi])):
					setup_weapon = wi
					break


func has_study_overlay() -> bool:
	return study_page != ""


func _can_study() -> bool:
	if run == null or wave_outro != null or heroes.opened or save_blocked or (meta_ui != null and meta_ui.opened):
		return false
	if tut_ui.tutorial_open or tut_ui.settings_open or tut_ui.theme_picker_open:
		return false
	if phase == Phase.SHOP:
		return not ref_ui.is_open() and comp_ui.pending_safety.is_empty() and not comp_ui.stone_anim_active
	return phase in [Phase.WAVE, Phase.LEVELUP, Phase.VICTORY, Phase.DEFEAT]


func start_setup() -> void:
	ensure_loaded()
	study_page = ""
	expedition.reset()
	comp_ui.reset_stone_animation()
	meta_ui.close()
	phase = Phase.SETUP
	awaken_sub = "main"
	run = null
	sim = null
	run_meta_settled = false
	meta_outbox = {}
	discovery_pending = false
	save_blocked = false
	last_run_meta_report = {}
	_ensure_valid_setup_selection()


func _parse_save(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not ensure_loaded():
		return {}
	var saved_phase := str(raw.get("phase", ""))
	var modern: bool = raw.has("resume_version")
	if modern and (not raw.resume_version is int or raw.resume_version not in [1, 2] or not raw.has("run") \
			or saved_phase not in ["awaken", "wave", "levelup", "shop", "victory", "defeat"]):
		return {}
	var v2: bool = modern and raw.resume_version == 2
	if not v2 and (META_TX.has_outbox_data(raw) or (raw.has("discovery_pending") and (not raw.discovery_pending is bool or raw.discovery_pending))):
		return {}
	if v2 and (not raw.get("brotato_save") is bool or not raw.brotato_save or not META_TX.valid_id(raw.get("run_id"))):
		return {}
	var tmp_run := RUN_STATE.new(defs, "character_ri_fang_yuan_proto", "", "qingmao", 42)
	if not tmp_run.restore(raw.get("run", raw), saved_phase == "wave"):
		return {}
	tmp_run.meta_run_id = raw.run_id if v2 else META_TX.legacy_id(raw)
	var next_phase := _resume_phase(tmp_run, saved_phase)
	if raw.has("battle") and next_phase != Phase.WAVE:
		return {}
	if raw.has("orbit") and (next_phase != Phase.SHOP or not REFINE.valid_saved_orbit(raw["orbit"], tmp_run)):
		return {}
	var next_sim: ARENA_SIM
	if next_phase == Phase.WAVE:
		if raw.has("battle") or modern:
			next_sim = ARENA_SNAPSHOT.restore(tmp_run, raw.get("battle"))
			if next_sim == null:
				return {}
		else:
			next_sim = ARENA_SIM.new(tmp_run, ARENA_SIM.Start.PREPARED)
			next_sim.combat_mode = "guigu" if guigu_mode else "auto"
			next_sim.km_channel_enabled = true
	var terminal: bool = next_phase in [Phase.VICTORY, Phase.DEFEAT]
	var expected := META_TX.make_event(tmp_run, tmp_run.meta_run_id, "survival", next_phase == Phase.VICTORY, int(tmp_run.wave)) if terminal else {}
	var box: Dictionary = {}
	var pending_discovery := false
	if v2:
		if (saved_phase in ["victory", "defeat"]) != terminal or not META_TX.valid_outbox(raw.get("meta_outbox"), expected):
			return {}
		if raw.has("discovery_pending") and not raw.discovery_pending is bool:
			return {}
		pending_discovery = bool(raw.get("discovery_pending", false))
		if pending_discovery and next_phase not in [Phase.SHOP, Phase.LEVELUP]:
			return {}
		box = raw.meta_outbox.duplicate(true)
	elif terminal:
		box = {"status": "legacy"}
	return {"run": tmp_run, "sim": next_sim, "phase": next_phase, "outbox": box, "discovery_pending": pending_discovery}


func open_save(raw: Variant, path := "") -> bool:
	var candidate := _parse_save(raw)
	if candidate.is_empty():
		return false
	var tmp_run = candidate.run
	var next_phase: int = candidate.phase
	var next_sim: ARENA_SIM = candidate.sim
	var box: Dictionary = candidate.outbox
	if not path.is_empty():
		if box.get("status") == "pending":
			var saved: Dictionary = raw.duplicate(true)
			saved.meta_outbox = box
			if not META_TX.flush(meta, box, func() -> bool: return SAVE.write_data(saved, path)):
				load_error = "守擂结算未完成，请修复存档后重试 F9"
				return false
		elif box.get("status") == "applied":
			var receipt := meta.lookup_receipt(box.event)
			if not bool(receipt.get("ok", false)):
				load_error = "守擂结算凭证无法核对，当前局未变"
				return false
			box.report = receipt.get("report", {}).duplicate(true)
		if candidate.discovery_pending:
			if not bool(meta.apply_discoveries(tmp_run).get("ok", false)):
				load_error = "蛊界志存档未能同步，当前局未变"
				return false
			var saved: Dictionary = raw.duplicate(true)
			saved.discovery_pending = false
			if not SAVE.write_data(saved, path):
				load_error = "图鉴确认写入失败，当前局未变"
				return false
			candidate.discovery_pending = false
	# Commit only after all saved sections have been checked against the candidate run.
	study_page = ""
	study_stat = "stat_max_hp"
	expedition.reset()
	run = tmp_run
	setup_char = maxi(0, defs.characters.find(run.char_def))
	setup_arena = maxi(0, defs.arenas.find(run.arena))
	var starters := _starting_weapons_for(run.char_def)
	setup_weapon = clampi(int(raw.get("setup_weapon", starters.find(run.weapons[0].id))), 0, starters.size() - 1)
	setup_seed = run.rng.seed
	setup_difficulty = run.difficulty_id
	setup_dao_mode = run.dao_mode
	heroes.restore(run.char_def, raw.get("appearance", ""))
	heroes.opened = false
	meta_ui.close()
	meta_outbox = box
	discovery_pending = candidate.discovery_pending
	run_meta_settled = box.get("status") in ["applied", "legacy"]
	last_run_meta_report = box.get("report", {}).duplicate(true)
	save_blocked = box.get("status") == "pending" or discovery_pending
	load_error = ""
	tut_ui.settings_open = false
	tut_ui.tutorial_open = false
	tut_ui.theme_picker_open = false
	awaken_sub = "main"
	manual_aim = false
	guigu_mode = bool(raw.get("guigu_mode", guigu_mode))
	comp_ui = COMPENDIUM_UI.new()
	comp_ui.tab = clampi(int(raw.get("shop_tab", 0)), 0, COMPENDIUM_UI.TAB_NAMES.size() - 1)
	if comp_ui.tab == 5:
		comp_ui.tab = 0
	comp_ui.focus_main_path(run)
	comp_ui.sel_weapon = clampi(int(raw.get("selected_weapon", 0)), 0, run.weapons.size() - 1)
	sim = next_sim
	ref_ui.close()
	phase = next_phase
	if raw.has("orbit"):
		ref_ui.open_session(raw["orbit"].duplicate(true))
	transition_epoch += 1
	return true


func _resume_phase(saved_run, tag: String) -> int:
	if saved_run.awakening_pending:
		return Phase.AWAKEN
	match tag:
		"wave": return Phase.WAVE
		"victory": return Phase.VICTORY
		"defeat": return Phase.DEFEAT
	if saved_run.pending_levelups > 0 or saved_run.insight_pending_levels > 0 \
			or (tag == "levelup" and saved_run.pending_perk_pick):
		return Phase.LEVELUP
	return Phase.SHOP


func snapshot() -> Variant:
	if run == null:
		return null
	return run.snapshot()


func start_new_run(char_idx: int = -1, weapon_idx: int = -1, arena_idx: int = -1, seed_val: int = -1) -> void:
	ensure_loaded()
	study_page = ""
	study_stat = "stat_max_hp"
	expedition.reset()
	comp_ui = COMPENDIUM_UI.new()
	if char_idx >= 0: setup_char = clampi(char_idx, 0, maxi(0, defs.characters.size() - 1))
	if arena_idx >= 0: setup_arena = clampi(arena_idx, 0, maxi(0, defs.arenas.size() - 1))
	var ch: Dictionary = defs.characters[setup_char]
	var ar: Dictionary = defs.arenas[setup_arena]
	var sws := _starting_weapons_for(ch)
	setup_weapon = clampi(weapon_idx if weapon_idx >= 0 else setup_weapon, 0, sws.size() - 1)
	if seed_val >= 0:
		setup_seed = seed_val
	run = RUN_STATE.new(defs, str(ch["id"]), str(sws[setup_weapon]), str(ar["id"]), setup_seed, setup_difficulty, setup_dao_mode)
	run_meta_settled = false
	meta_outbox = {}
	discovery_pending = false
	save_blocked = false
	last_run_meta_report = {}
	meta_ui.close()
	comp_ui.focus_main_path(run)
	ref_ui.close()
	comp_ui.tab = 0
	if run.awakening_pending:
		awaken_sub = "main"
		phase = Phase.AWAKEN
	else:
		_begin_wave()


func _starting_weapons_for(ch: Dictionary) -> Array:
	var arr: Array = (ch.get("starting_weapons", []) as Array).duplicate()
	if arr.is_empty():
		arr = ["weapon_ri_moon_blade", "weapon_ri_white_boar_gu"]
	if meta != null:
		for extra_id in meta.extra_starting_weapons(str(ch.get("id", ""))):
			if not arr.has(extra_id) and defs != null and defs.weapons_by_id.has(str(extra_id)):
				arr.append(extra_id)
	return arr


func _settle_run_meta(won: bool) -> void:
	# Queue only; the caller must durably checkpoint before applying meta.
	if run == null or not meta_outbox.is_empty():
		return
	meta_outbox = META_TX.make_outbox(META_TX.make_event(run, run.meta_run_id, "survival", won, int(run.wave)))


func _begin_wave() -> void:
	run.awakening_pending = false
	comp_ui.notice = ""
	comp_ui.soul_preview = -1
	sim = ARENA_SIM.new(run)
	sim.combat_mode = "guigu" if guigu_mode else "auto"
	sim.km_channel_enabled = true
	phase = Phase.WAVE


func tick(dt: float, move_vec: Vector2, lmb_held: bool, mouse_screen: Vector2, dash_pressed: bool = false, right_screen: Vector2 = Vector2.INF) -> String:
	ensure_loaded()
	if has_study_overlay():
		return ""
	if save_blocked or tut_ui.tutorial_open or tut_ui.theme_picker_open or tut_ui.settings_open:
		return ""
	if phase == Phase.SHOP:
		if ref_ui.is_open():
			ref_ui.tick(dt, run, false)
		return ""
	if phase != Phase.WAVE or sim == null:
		return ""

	sim.combat_mode = "guigu" if guigu_mode else "auto"
	sim.guigu_fire_held = lmb_held
	var in_vp := Rect2(Vector2.ZERO, last_vp).has_point(mouse_screen)
	var aim_on := (guigu_mode or manual_aim or lmb_held) and in_vp
	var world_aim := _screen_to_world(mouse_screen, last_vp) if aim_on else Vector2.ZERO
	motion.before_step(sim, detail > 0)
	if right_screen.is_finite():
		sim.trigger_right_skill(_screen_to_world(right_screen, last_vp))
	sim.step(dt, move_vec, aim_on, world_aim, dash_pressed)
	motion.after_step(sim, dt)

	if sim.player_dead:
		var rewound = sim.rewind_with_cicada()
		if rewound != null:
			sim = rewound
			transition_epoch += 1
			return ""
		phase = Phase.DEFEAT
		_settle_run_meta(false)
		return "defeat"
	if sim.wave_over:
		run.finish_wave({"kills": run.wave_kills})
		if run.wave >= run.max_waves:
			phase = Phase.VICTORY
			_settle_run_meta(true)
			return "victory"
		if run.pending_levelups > 0 or run.insight_pending_levels > 0 or run.pending_perk_pick:
			phase = Phase.LEVELUP
		else:
			comp_ui.tab = 0
			phase = Phase.SHOP
		return "wave_end"
	return ""


func on_key(ev: InputEventKey) -> String:
	if not ev.pressed or ev.echo:
		return ""
	ensure_loaded()
	var kc := ev.keycode
	if meta_ui.opened:
		if kc == KEY_ESCAPE or kc == KEY_G:
			return on_action("meta_close")
		return ""
	if heroes.opened:
		if kc == KEY_ESCAPE or kc == KEY_H:
			return on_action("bt_gallery")
		if kc == KEY_SPACE:
			return on_action("bt_motion")
		if kc >= KEY_1 and kc <= KEY_3:
			var idx := kc - KEY_1
			if idx < defs.characters.size():
				return on_action("bt_change:%d" % idx)
			return "ui"
		return ""
	if kc == KEY_F1:
		return on_action("tut_close" if tut_ui.tutorial_open else "open_help")
	if kc == KEY_ESCAPE:
		if tut_ui.settings_open:
			return on_action("settings_close")
		if tut_ui.theme_picker_open:
			return on_action("theme_close")
		if tut_ui.tutorial_open:
			return on_action("tut_close")
		if has_study_overlay():
			if study_page == "killer":
				return on_action(expedition.killer.back_action())
			return on_action("study_close")
		if phase == Phase.SHOP and not comp_ui.pending_safety.is_empty():
			return on_action("gu_warning_cancel")
		if phase == Phase.SHOP and ref_ui.is_open():
			return on_action("orb_back")
		if phase == Phase.SHOP and comp_ui.stone_anim_active:
			return on_action("stone_reveal_close")
		if phase == Phase.SHOP and comp_ui.tab != 0:
			return on_action("tab:0")
		if phase == Phase.SETUP:
			return on_action("back_title")
		return ""
	if tut_ui.tutorial_open or tut_ui.theme_picker_open or tut_ui.settings_open:
		return ""

	if has_study_overlay():
		if kc == KEY_P:
			return on_action("study_close" if study_page == "stats" else "exp_tab:0")
		if kc == KEY_I:
			return on_action("study_close" if study_page == "inventory" else "exp_tab:1")
		if kc == KEY_U:
			return on_action("study_close" if study_page == "cultivation" else "exp_tab:2")
		if kc == KEY_K:
			return on_action("study_close" if study_page == "killer" else "exp_tab:3")
		if study_page == "killer" and kc in [KEY_DELETE, KEY_BACKSPACE]:
			return on_action("weave:remove")
		if kc in [KEY_Q, KEY_E]:
			if study_page != "perks":
				return on_action("exp_tab:%d" % posmod(expedition.page + (-1 if kc == KEY_Q else 1), EXPEDITION_UI.PAGE_IDS.size()))
		if study_page == "stats" and kc in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			study_stat = CHARACTER_BOOK.step_stat(study_stat, kc)
		elif study_page in ["inventory", "cultivation"] and kc in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			expedition.step_selection(run, kc)
		return "ui"
	if kc == KEY_P and _can_study():
		return on_action("shop_stats")
	if kc == KEY_I and _can_study():
		return on_action("exp_inventory")
	if kc == KEY_U and _can_study():
		return on_action("exp_cultivation")
	if kc == KEY_K and _can_study():
		return on_action("exp_killer")

	if phase == Phase.SHOP and not comp_ui.pending_safety.is_empty():
		if kc == KEY_ENTER or kc == KEY_SPACE:
			return on_action("gu_warning_confirm")
		return ""

	if phase == Phase.SHOP and ref_ui.is_open():
		if kc == KEY_SPACE or kc == KEY_ENTER:
			return on_action("orb_done" if ref_ui.session.get("phase") == "done" else "orb_drop")
		if kc == KEY_Q or kc == KEY_1:
			return on_action("orb_steady")
		if kc == KEY_E or kc == KEY_2:
			return on_action("orb_suppress")
		return ""

	if phase == Phase.WAVE and sim != null:
		if kc == KEY_T:
			return on_action("hud_stone")
		if kc == KEY_F:
			return on_action("hud_wild_gu")
		if kc == KEY_Q:
			return on_action("hud_defense_gu")
		if kc == KEY_E or kc == KEY_C:
			return on_action("hud_control_gu")
		if kc == KEY_X:
			return on_action("hud_overcast")
		if kc == KEY_M:
			return on_action("hud_aim")
		if kc == KEY_SPACE:
			return on_action("hud_dash")
		if kc == KEY_R:
			if sim.can_unseal_dark_limit():
				return on_action("hud_unseal_dark")
			return on_action("hud_divine")
		if kc >= KEY_1 and kc <= KEY_4:
			return on_action("hud_km:%d" % (kc - KEY_1))
	elif phase == Phase.LEVELUP:
		if kc >= KEY_1 and kc <= KEY_8:
			var pick := REWARDS.pick_action(run, kc - KEY_1)
			return on_action(pick) if pick != "" else ""
	elif phase == Phase.SHOP and not comp_ui.stone_anim_active:
		if kc >= KEY_1 and kc <= KEY_7:
			return on_action("tab:%d" % (kc - KEY_1))
		if kc in [KEY_LEFT, KEY_RIGHT, KEY_Q, KEY_E]:
			var direction := -1 if kc in [KEY_LEFT, KEY_Q] else 1
			return on_action("tab:%d" % posmod(comp_ui.tab + direction, COMPENDIUM_UI.TAB_NAMES.size()))
		if kc == KEY_N:
			return on_action("next_wave")
	elif phase == Phase.SETUP:
		if kc == KEY_ENTER or kc == KEY_SPACE:
			return on_action("start_run")
		if kc >= KEY_1 and kc <= KEY_4:
			return on_action("set_difficulty:" + DIFFICULTY.ORDER[kc - KEY_1])
		if kc == KEY_H:
			return on_action("bt_gallery")
		if kc == KEY_G:
			return on_action("open_meta")
		if kc == KEY_X and setup_char < defs.characters.size():
			return on_action("bt_change:%d" % setup_char)
	elif phase == Phase.AWAKEN:
		if kc == KEY_ENTER or kc == KEY_SPACE:
			return on_action("awk_confirm")
	elif phase == Phase.VICTORY or phase == Phase.DEFEAT:
		if kc == KEY_R:
			return on_action("retry")
	return ""


static func ui_hit_contains(hit: Dictionary, pos: Vector2) -> bool:
	return (hit["rect"] as Rect2).has_point(pos) \
		and (not hit.has("shape") or Geometry2D.is_point_in_polygon(pos, hit["shape"]))


func on_click(pos: Vector2) -> String:
	ensure_loaded()
	for i in range(hits.size() - 1, -1, -1):
		var h: Dictionary = hits[i]
		if ui_hit_contains(h, pos):
			if not bool(h.get("enabled", true)):
				return "blocked"
			return on_action(str(h["id"]))
	if phase == Phase.SHOP and ref_ui.is_open() and pos.y > 70 and pos.x < last_vp.x - 370:
		ref_ui.trigger_drop(run)
		return "ui"
	return ""


func on_action(act: String) -> String:
	if tut_ui.handle_action(act, th, run.ext if run != null else _ext_fallback()):
		return "ui"
	if act == "tab:5" and phase == Phase.SHOP and not has_study_overlay():
		act = "exp_killer"
	if act in ["shop_stats", "exp_inventory", "exp_cultivation", "exp_killer"] or act == "study_perks" or act.begins_with("study_stat:"):
		if not _can_study():
			return ""
		clear_input()
		if act == "exp_killer":
			study_page = "killer"
			expedition.set_page(3)
			comp_ui.mark_killer_seen(run)
		elif act == "exp_inventory":
			study_page = "inventory"
			expedition.set_page(1)
		elif act == "exp_cultivation":
			study_page = "cultivation"
			expedition.set_page(2)
		else:
			study_page = "perks" if act == "study_perks" else "stats"
			if study_page == "stats":
				expedition.set_page(0)
		var key := act.get_slice(":", 1)
		if key in run.STAT_ORDER:
			study_stat = key
		return "ui"
	if has_study_overlay():
		if act in ["study_close", "exp_close"]:
			study_page = ""
			expedition.killer.leave()
			expedition.return_context.clear()
			return "ui"
		if act.begins_with("exp_tab:") and _can_study():
			var target := clampi(int(act.get_slice(":", 1)), 0, EXPEDITION_UI.PAGE_IDS.size() - 1)
			expedition.set_page(target)
			study_page = EXPEDITION_UI.PAGE_IDS[target]
			if study_page == "killer":
				comp_ui.mark_killer_seen(run)
			return "ui"
		if study_page == "killer" and act.begins_with("weave:") and _can_study():
			var result := expedition.killer.handle(act, self)
			if result == "save":
				comp_ui.mark_killer_seen(run)
			return result
		if act.begins_with("study_tab:") and phase == Phase.SHOP and _can_study():
			study_page = ""
			var target := int(act.get_slice(":", 1))
			if target == 3:
				comp_ui.focus_main_path(run)
			return on_action("tab:%d" % target)
		if act.begins_with("exp_soul:") or act.begins_with("soul_"):
			if study_page != "cultivation" or expedition.practice_mode != "soul" or not _can_study():
				return "ui"
			return expedition.soul_page.handle_action(act, self)
		if act.begins_with("exp_"):
			if not _can_study() or study_page == "perks":
				return ""
			var inventory_res := expedition.handle_action(act, self, comp_ui)
			if inventory_res != "none":
				# A locked-slot jump changes the visible page and its input route together.
				study_page = EXPEDITION_UI.PAGE_IDS[expedition.page]
				return inventory_res
		if study_page == "cultivation" and expedition.practice_mode == "aperture" and \
				act in ["apt_push", "apt_ess", "apt_invest", "apt_break"]:
			if phase != Phase.SHOP or run.pending_perk_pick or not _can_study():
				return "ui"
			var practice_res := comp_ui.handle_action(act, run, ref_ui, tut_ui)
			if act == "apt_break" and run.pending_perk_pick:
				study_page = ""
				expedition.return_context.clear()
				phase = Phase.LEVELUP
				return "save"
			if practice_res == "stay":
				return "save"
			return "ui"
		# A hidden battle, choice or shop action must not run behind the book.
		if act not in ["back_title", "open_theme", "open_help"]:
			return ""
	if act == "bt_gallery":
		heroes.toggle_book()
		return "ui"
	if act == "open_meta" or act == "meta_close" or act.begins_with("meta_"):
		return "ui" if meta_ui.handle_action(act, meta, defs) else ""
	if act == "bt_motion":
		heroes.next_motion()
		return "ui"
	if act.begins_with("bt_look:"):
		var parts := act.split(":")
		if parts.size() >= 3:
			var ci := int(parts[1])
			var fj := int(parts[2])
			if ci >= 0 and ci < defs.characters.size():
				heroes.select(defs.characters[ci], fj)
		return "ui"
	if act.begins_with("bt_change:"):
		var ci := int(act.substr(10))
		if ci >= 0 and ci < defs.characters.size():
			heroes.cycle(defs.characters[ci])
		return "ui"
	if act == "open_theme":
		tut_ui.theme_picker_open = true
		return "ui"
	if act == "open_help":
		tut_ui.tutorial_open = true
		return "ui"
	if act == "back_title":
		study_page = ""
		phase = Phase.NONE
		run = null
		sim = null
		return "title"

	if phase == Phase.SETUP:
		if act.begins_with("set_ch:"):
			setup_char = clampi(int(act.substr(7)), 0, maxi(0, defs.characters.size() - 1))
			setup_weapon = 0
			_ensure_valid_setup_selection()
			return "ui"
		if act.begins_with("set_wp:"):
			var idx_w := int(act.substr(7))
			var ch_sel: Dictionary = defs.characters[setup_char]
			var sws_sel := _starting_weapons_for(ch_sel)
			if idx_w >= 0 and idx_w < sws_sel.size():
				var wid_sel := str(sws_sel[idx_w])
				if not meta.is_starting_weapon_unlocked(str(ch_sel["id"]), wid_sel):
					setup_lock_notice = "未解锁：%s" % meta.starting_weapon_lock_hint(str(ch_sel["id"]), wid_sel)
					return "locked"
				setup_weapon = idx_w
			return "ui"
		if act.begins_with("set_ar:"):
			var idx_a := clampi(int(act.substr(7)), 0, maxi(0, defs.arenas.size() - 1))
			var aid_sel := str(defs.arenas[idx_a].get("id", ""))
			if not meta.is_arena_unlocked(aid_sel):
				setup_lock_notice = "未解锁：%s" % meta.arena_lock_hint(aid_sel)
				return "locked"
			setup_arena = idx_a
			return "ui"
		if act.begins_with("set_difficulty:"):
			var did_sel := DIFFICULTY.normalize(act.trim_prefix("set_difficulty:"))
			if not meta.is_difficulty_unlocked(did_sel):
				setup_lock_notice = "未解锁：%s" % meta.difficulty_lock_hint(did_sel)
				return "locked"
			setup_difficulty = did_sel
			return "ui"
		if act.begins_with("set_dao_mode:"):
			setup_dao_mode = RUN_STATE.normalize_dao_mode(act.trim_prefix("set_dao_mode:"))
			return "ui"
		if act == "start_run":
			_ensure_valid_setup_selection()
			start_new_run()
			return "save"
		return ""

	if phase == Phase.AWAKEN:
		if act == "awk_confirm":
			_begin_wave()
			return "save"
		if act == "awk_extreme_menu":
			awaken_sub = "extreme_pick"
			return "ui"
		if act == "awk_path_menu":
			awaken_sub = "path_pick"
			return "ui"
		if act == "awk_back":
			awaken_sub = "main"
			return "ui"
		if act == "awk_ext_random":
			CULT_V2.convert_opening_to_extreme(run.cult, run._state_view(), run.all_path_ids(), "", run.rng)
			awaken_sub = "main"
			return "save"
		if act == "awk_canon_c44":
			if not EXTREME.is_active_extreme(run.cult):
				CULT_V2.convert_opening_to_canon_c44(run.cult)
				run.add_log("原著开窍：丙等资质 · 真元海 440（四成四）")
			awaken_sub = "main"
			return "save"
		if act.begins_with("awk_ext:"):
			CULT_V2.convert_opening_to_extreme(run.cult, run._state_view(), run.all_path_ids(), act.substr(8), run.rng)
			awaken_sub = "main"
			return "save"
		if act.begins_with("awk_path:"):
			var p := act.substr(9)
			run.cult["main_path"] = p
			run.cult["main_path_locked"] = true
			comp_ui.focus_main_path(run)
			run.add_log("开局立志主修：%s" % run.path_name(p))
			awaken_sub = "main"
			return "save"
		return ""

	if phase == Phase.WAVE and sim != null:
		if act == "hud_more":
			hud_controls_open = not hud_controls_open
			return "ui"
		if act == "hud_stone":
			sim.try_stone_absorb(true)
			return "ui"
		if act == "hud_wild_gu":
			ARENA_SIM.WILD_GU.try_refine(sim)
			return "ui"
		if act == "hud_overcast":
			var next_oc: bool = not bool(run.cult.get("overcast_enabled", false))
			run.cult["overcast_enabled"] = next_oc
			sim.banner_text = "开启越阶强催（耗元×2.2 · 慎防反噬）" if next_oc else "关闭越阶强催"
			sim.banner_timer = 1.6
			return "ui"
		if act == "hud_aim":
			guigu_mode = not guigu_mode
			manual_aim = false
			sim.combat_mode = "guigu" if guigu_mode else "auto"
			return "ui"
		if act == "hud_auto_stone":
			run.cult["auto_stone"] = not bool(run.cult.get("auto_stone", true))
			return "ui"
		if act == "hud_hold_gu":
			sim.hold_gu_fire = not sim.hold_gu_fire
			return "ui"
		if act == "hud_right_skill":
			var target: Vector2 = sim.aim_world_pos if sim.manual_aim_active else sim.player_pos + sim.facing_dir * 260.0
			sim.trigger_right_skill(target)
			return "ui"
		if act == "hud_defense_gu":
			sim.trigger_defense_gu()
			return "ui"
		if act == "hud_dash":
			pending_dash = true
			return "ui"
		if act == "hud_control_gu":
			sim.trigger_control_gu()
			return "ui"
		if act == "hud_unseal_dark":
			sim.unseal_dark_limit()
			return "ui"
		if act == "hud_divine":
			sim.trigger_divine_skill(-1)
			return "ui"
		if act.begins_with("hud_km:"):
			var km_aim: Vector2 = sim.aim_world_pos if sim.manual_aim_active else Vector2.ZERO
			sim.trigger_killer_move(int(act.substr(7)), km_aim)
			return "ui"
		return ""

	if phase == Phase.LEVELUP:
		if act.begins_with("lvl_pick:") and run.pending_levelups > 0:
			if not run.pick_levelup_stat(int(act.substr(9))):
				return ""
		elif act.begins_with("ins_pick:") and run.pending_levelups == 0 and run.insight_pending_levels > 0:
			var path := act.substr(9)
			if path != "skip" and path not in run.insight_offers:
				return ""
			run.pick_level_insight(path)
			if path != "skip":
				comp_ui.focus_path(run, path)
		elif act.begins_with("perk_pick:") and run.pending_perk_pick and run.pending_levelups == 0 and run.insight_pending_levels == 0:
			if act.substr(10) not in CULT_V2.available_perk_ids(run.cult):
				return ""
			run.apply_breakthrough_perk(act.substr(10))
			comp_ui.notice = "已刻入「%s」" % CULT_V2.BREAKTHROUGH_PERKS[act.substr(10)].title
		else:
			return ""
		if run.pending_levelups <= 0 and run.insight_pending_levels <= 0 and not run.pending_perk_pick:
			comp_ui.tab = 1 if act.begins_with("perk_pick:") else 0
			phase = Phase.SHOP
		return "save"

	if phase == Phase.SHOP:
		if ref_ui.is_open():
			return "save" if ref_ui.handle_action(act, run, tut_ui) else ""
		var res := comp_ui.handle_action(act, run, ref_ui, tut_ui)
		if act == "apt_break" and run.pending_perk_pick and _can_study():
			phase = Phase.LEVELUP
			return "save"
		if res == "start_wave":
			if run.pending_levelups > 0 or run.insight_pending_levels > 0 or run.pending_perk_pick:
				phase = Phase.LEVELUP
				return "save"
			if run.wave >= run.max_waves:
				phase = Phase.VICTORY
				_settle_run_meta(true)
				return "save"
			run.wave += 1
			_begin_wave()
			return "save"
		elif res == "stay":
			return "save"
		elif res == "view":
			return "ui"
		return ""

	if phase == Phase.VICTORY or phase == Phase.DEFEAT:
		if act == "restart":
			start_setup()
			return "ui"
		if act == "retry":
			if run != null:
				setup_seed = run.rng.seed
				setup_difficulty = run.difficulty_id
				setup_dao_mode = run.dao_mode
			start_new_run()
			return "save"
		return ""

	return ""


func _ext_fallback():
	var e := RUN_STATE.MOD_EXT.new()
	e.ensure_loaded()
	return e


func _screen_to_world(spos: Vector2, vp: Vector2) -> Vector2:
	if sim == null:
		return Vector2.ZERO
	# Aim at the exact frame the player saw, including perspective & interpolated shake.
	if depth_cam.valid and depth_cam.viewport_size == vp:
		return depth_cam.unproject(spos)
	var shake: Vector2 = motion.shake if show_fx and detail > 0 else Vector2.ZERO
	var tmp := DEPTH_CAMERA.new()
	tmp.begin_frame(vp, sim.arena_rect, motion.player, shake, depth_25d)
	return tmp.unproject(spos)


func _world_offset(vp: Vector2) -> Vector2:
	var shake: Vector2 = motion.shake if show_fx and detail > 0 else Vector2.ZERO
	depth_cam.begin_frame(vp, sim.arena_rect if sim != null else Rect2(0, 0, 2220, 1410),
		motion.player if sim != null else Vector2(1110, 705), shake, depth_25d)
	return depth_cam.ground_offset_2d()


func _combat_fx_pressure() -> float:
	return BATTLE_RENDERER.combat_fx_pressure(self)


func _compute_scene_light() -> void:
	BATTLE_RENDERER.compute_scene_light(self)


func prepare_25d_layers(paint, vp: Vector2, ground_node: Node2D, telegraph_node: Node2D,
		shadow_node: Node2D, actors_node: Node2D) -> Dictionary:
	return BATTLE_RENDERER.prepare_25d_layers(self, paint, vp, ground_node, telegraph_node, shadow_node, actors_node)


func _build_frame_scene_cache(vp: Vector2) -> void:
	BATTLE_RENDERER.build_frame_scene_cache(self, vp)


func draw_25d_telegraphs(ui: CanvasItem, paint, vp: Vector2) -> void:
	BATTLE_RENDERER.draw_25d_telegraphs(self, ui, paint, vp)


func draw_25d_shadows(ui: CanvasItem, paint, vp: Vector2) -> void:
	BATTLE_RENDERER.draw_25d_shadows(self, ui, paint, vp)


func draw_25d_actors(ui: CanvasItem, paint, _vp: Vector2) -> void:
	BATTLE_RENDERER.draw_25d_actors(self, ui, paint, _vp)


func _camera_center(vp: Vector2) -> Vector2:
	return BATTLE_RENDERER.camera_center(self, vp)


static func _camera_axis(value: float, lo: float, hi: float) -> float:
	return BATTLE_RENDERER.camera_axis(value, lo, hi)


func prepare_menu_art(paint) -> void:
	# On mobile, avoid eagerly decoding all 7 arena ground textures into RAM/VRAM.
	if mobile_perf_mode:
		if not defs.arenas.is_empty():
			var idx := clampi(setup_arena, 0, defs.arenas.size() - 1)
			paint.prepare(str(defs.arenas[idx].get("ground_art", "")))
	else:
		for arena in defs.arenas:
			paint.prepare(str(arena.get("ground_art", "")))
	paint.prepare(BATTLE_ART.ATLAS + ".png")
	paint.prepare(EXTREME_ART.ATLAS)
	paint.prepare(EXTREME_ART.BODY_MARKS)
	if show_fx:
		paint.prepare(GU_VFX.HIT_ATLAS)


func _prepare_battle_art(paint, arena: Dictionary, character: Dictionary) -> void:
	var ground_path := str(arena.get("ground_art", ""))
	if mobile_perf_mode and not ground_path.is_empty() and paint.has_method("trim_arena_textures"):
		paint.trim_arena_textures([ground_path])
	paint.prepare(ground_path)
	paint.prepare(str(arena.get("prop_art", "")))
	battle_art.prepare_border_art(paint, str(arena.get("id", "")))
	paint.prepare("res://art/mod/ui/primeval_mine.png")
	paint.prepare(PICKUP_ATLAS)
	paint.prepare(heroes.current(character).key + "_idle")
	if show_fx:
		paint.prepare(GU_VFX.HIT_ATLAS)
		paint.prepare("res://art/mod/vfx/vfx_thunder_orb_proj.png")
		GU_ATTACK_ART.prepare(paint)


func _prepare_gu(paint, wid: String) -> void:
	if not show_fx or not paint.enabled or _warmed_gu.has(wid):
		return
	_warmed_gu[wid] = true
	GU_SIGNATURE_ART.prepare(paint, wid)
	var wd: Dictionary = defs.weapons_by_id.get(wid, {})
	var path := str(wd.get("path", "moon"))
	var spec := GU_VFX.resolve_weapon(wid, path, str(wd.get("kind", "ranged")))
	if wid == "weapon_ri_ice_blade":
		paint.prepare(ICE_BLADE_ART.ATLAS)
		return
	for key in ["tex", "hit"]:
		var id: String = spec[key]
		if id.begins_with("sheet:"):
			id = str(GU_VFX.SHEET_FRAMES.get(id, {}).get("path", ""))
		paint.prepare(id)


func draw_ui(ui: CanvasItem, paint, vp: Vector2) -> void:
	ensure_loaded()
	last_vp = vp
	hits.clear()
	if paint.enabled and run != null and phase in [Phase.AWAKEN, Phase.SHOP, Phase.LEVELUP]:
		_prepare_battle_art(paint, run.arena, run.char_def)
		paint.prepare(SOUL.get_portrait_path(run.soul))
		for w in run.weapons:
			_prepare_gu(paint, w["id"])

	match phase:
		Phase.SETUP: _draw_setup(ui, paint, vp)
		Phase.AWAKEN: _draw_awaken(ui, paint, vp)
		Phase.WAVE: _draw_wave(ui, paint, vp)
		Phase.LEVELUP: REWARDS.draw(ui, paint, th, run, hits, vp)
		Phase.SHOP:
			if ref_ui.is_open():
				ref_ui.draw(ui, paint, th, hits, vp)
			else:
				comp_ui.draw(ui, paint, th, run, hits, vp)
		Phase.VICTORY, Phase.DEFEAT: _draw_end(ui, paint, vp)

	if has_study_overlay():
		hits.clear()
		ui.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.035, 0.054, 0.049, 0.78 if phase == Phase.WAVE else 0.91))
		if study_page in EXPEDITION_UI.PAGE_IDS:
			expedition.draw(ui, paint, th, self, hits, vp)
		else:
			REWARDS.draw_perks(ui, th, run, hits, vp, false)
	if tut_ui.tutorial_open or tut_ui.theme_picker_open or tut_ui.settings_open:
		hits.clear()
	if tut_ui.tutorial_open:
		var ext_src = run.ext if run != null else _ext_fallback()
		tut_ui.draw_tutorial(ui, th, ext_src, hits, vp)
	tut_ui.draw_theme_picker(ui, th, hits, vp)
	tut_ui.draw_settings(ui, th, disp, detail, BATTLE_ART.DETAIL_NAMES, show_fx, hud_layout, hits, vp)


func _draw_setup(ui: CanvasItem, paint, vp: Vector2) -> void:
	SETUP_AWAKEN_VIEW.draw_setup(self, ui, paint, vp)


func _draw_awaken(ui: CanvasItem, paint, vp: Vector2) -> void:
	SETUP_AWAKEN_VIEW.draw_awaken(self, ui, paint, vp)


func _draw_wave(ui: CanvasItem, paint, vp: Vector2) -> void:
	BATTLE_RENDERER.draw_wave(self, ui, paint, vp)


func _draw_levelup(ui: CanvasItem, paint, vp: Vector2) -> void:
	LEVELUP_END_VIEW.draw_levelup(self, ui, paint, vp)


func _draw_end(ui: CanvasItem, paint, vp: Vector2) -> void:
	LEVELUP_END_VIEW.draw_end(self, ui, paint, vp)
