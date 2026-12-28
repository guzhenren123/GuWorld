extends RefCounted

signal wave_cleared(arena)

const MOD_CATALOG = preload("res://rules/brotato/mod_catalog.gd")
const RUN_STATE = preload("res://rules/brotato/run_state.gd")
const DIFFICULTY = RUN_STATE.DIFFICULTY
const ARENA_SIM = preload("res://rules/brotato/arena_sim.gd")
const ARENA_SNAPSHOT = preload("res://rules/brotato/arena_snapshot.gd")
const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const DAO = preload("res://rules/brotato/dao_traits.gd")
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
const ICE_BLADE_ART = preload("res://app/ice_blade_art.gd")
const EXTREME_ART = preload("res://app/extreme_art.gd")
const DISPLAY_SETTINGS = preload("res://app/display_settings.gd")
const DEPTH_CAMERA = preload("res://app/depth_camera.gd")
const WAVE_OUTRO = preload("res://app/wave_outro.gd")

const PICKUP_ATLAS := "res://art/mod/ui/battle_pickups.png"
const PICKUP_GRADES := ["mixed", "lower", "middle", "higher", "special"]
const GUTSTONE_DRAW_RADIUS := 44.0
const ARENA_LIGHTING := {
	"qingmao": {"tint": Vector3(0.88, 0.91, 0.91), "light": Vector3(0.36, 1.00, 1.48), "rim": Vector3(0.34, 0.94, 1.24), "haze": Vector3(0.30, 0.51, 0.57), "water": 0.0, "vignette": 0.58},
	"stone_forest": {"tint": Vector3(0.85, 0.88, 0.93), "light": Vector3(0.62, 0.90, 1.32), "rim": Vector3(0.56, 0.84, 1.20), "haze": Vector3(0.28, 0.36, 0.46), "water": 0.0, "vignette": 0.60},
	"huanglong": {"tint": Vector3(0.92, 0.91, 0.85), "light": Vector3(1.06, 0.90, 0.58), "rim": Vector3(1.00, 0.88, 0.54), "haze": Vector3(0.34, 0.45, 0.42), "water": 0.34, "vignette": 0.52},
	"white_bone": {"tint": Vector3(0.82, 0.85, 0.90), "light": Vector3(0.72, 0.92, 1.38), "rim": Vector3(0.66, 0.90, 1.28), "haze": Vector3(0.38, 0.45, 0.54), "water": 0.0, "vignette": 0.62},
	"shang_arena": {"tint": Vector3(0.94, 0.89, 0.84), "light": Vector3(1.26, 0.88, 0.46), "rim": Vector3(1.18, 0.86, 0.48), "haze": Vector3(0.40, 0.34, 0.28), "water": 0.0, "vignette": 0.54},
	"sancha": {"tint": Vector3(0.91, 0.87, 0.82), "light": Vector3(1.12, 0.84, 0.46), "rim": Vector3(1.08, 0.82, 0.48), "haze": Vector3(0.38, 0.35, 0.30), "water": 0.0, "vignette": 0.56},
	"hu_immortal": {"tint": Vector3(0.86, 0.92, 0.94), "light": Vector3(0.48, 1.20, 1.24), "rim": Vector3(0.46, 1.12, 1.18), "haze": Vector3(0.30, 0.50, 0.56), "water": 0.0, "vignette": 0.48},
}
var _frame_light_wp := Vector2(1110.0, 705.0)
var _frame_light_h := 38.0
var _frame_light_e := 0.0
var _frame_draw_list: Array = []
var _frame_scene_objects: Array[Dictionary] = []
var _frame_vis_enemies: Array = []
var _frame_player_occluded := false
var _frame_occluded_windups: Array = []
var _frame_cache_ready := false

enum Phase { NONE, SETUP, AWAKEN, WAVE, LEVELUP, SHOP, VICTORY, DEFEAT }

var defs
var catalog # Alias for main.gd compatibility
var th: THEMES
var tut_ui: TUTORIAL_UI
var ref_ui: REFINEMENT_UI
var comp_ui: COMPENDIUM_UI
var disp: DISPLAY_SETTINGS
var heroes := HEROES.new()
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

var awaken_sub := "main" # "main", "extreme_pick", "path_pick"
var manual_aim := false
var guigu_mode := true
var hud_controls_open := false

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


func save_run(path: String) -> bool:
	if run == null:
		return false
	var app_key: String = str(heroes.current(run.char_def).get("key", ""))
	var data := {
		"brotato_save": true,
		"resume_version": 1,
		"phase": phase_tag(),
		"appearance": app_key,
		"run": run.snapshot(),
		"setup_weapon": setup_weapon,
		"guigu_mode": guigu_mode,
	}
	if phase == Phase.WAVE:
		if sim == null:
			return false
		data["battle"] = ARENA_SNAPSHOT.capture(sim)
	elif phase == Phase.SHOP:
		data["shop_tab"] = comp_ui.tab
		data["selected_weapon"] = comp_ui.sel_weapon
		if ref_ui.is_open():
			data["orbit"] = ref_ui.session
	return SAVE.write_data(data, path)


func load_run(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var parsed: Variant = SAVE.read_data(path)
	if not (parsed is Dictionary):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null and f.get_length() <= SAVE.MAX_BYTES:
			parsed = JSON.parse_string(f.get_as_text())
			f.close()
	return open_save(parsed)


func dispatch(desk, action: String) -> bool:
	ensure_loaded()
	if action == "bt_open":
		start_setup()
		return true
	if action == "bt_gallery":
		heroes.toggle_book()
		return true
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
	return true


func handle_key(desk, keycode: int) -> bool:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = keycode
	var res := on_key(ev)
	if res == "save":
		_autosave(desk)
	return res != ""


func _autosave(desk) -> void:
	if desk != null and "save_path" in desk and not save_run(str(desk.save_path)):
		desk.notice("自动保存失败，原存档未变")


func step_idle(delta: float) -> bool:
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
	if phase != Phase.WAVE or sim == null:
		return
	var dt := float(desk.get_physics_process_delta_time())
	var mx := 0.0
	var my := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): mx -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): mx += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): my -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): my += 1.0
	var mv := Vector2(mx, my)
	var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var tapped := pending_aim.is_finite()
	var lmb := (held or tapped) and not bool(desk.mouse_blocked)
	var mpos: Vector2 = pending_aim if tapped and not held else desk.get_local_mouse_position()
	var r_pos: Vector2 = pending_right_skill
	var dash_held := pending_dash or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_SHIFT)
	clear_input()
	var ev := tick(dt, mv, lmb, mpos, dash_held, r_pos)
	if ev == "wave_end" or ev == "victory":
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
	var vp: Vector2 = desk.get_viewport_rect().size
	draw_ui(desk, desk.art, vp)
	desk.buttons.clear()
	# Add full-canvas orbit drop area at lowest click priority when Orbit Stage is active
	if phase == Phase.SHOP and ref_ui.is_open() and str(ref_ui.session.get("phase", "")) == "orbiting":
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
	return phase != Phase.NONE or heroes.opened


func start_setup() -> void:
	ensure_loaded()
	comp_ui.reset_stone_animation()
	phase = Phase.SETUP
	awaken_sub = "main"
	run = null
	sim = null


func open_save(raw: Variant) -> bool:
	if not raw is Dictionary or not ensure_loaded():
		return false
	var saved_phase := str(raw.get("phase", ""))
	if raw.has("resume_version") and (raw["resume_version"] != 1 or not raw.has("run") \
			or saved_phase not in ["awaken", "wave", "levelup", "shop", "victory", "defeat"]):
		return false
	var tmp_run := RUN_STATE.new(defs, "character_ri_fang_yuan_proto", "", "qingmao", 42)
	if not tmp_run.restore(raw.get("run", raw), saved_phase == "wave"):
		return false
	var next_phase := _resume_phase(tmp_run, saved_phase)
	if raw.has("battle") and next_phase != Phase.WAVE:
		return false
	if raw.has("orbit") and (next_phase != Phase.SHOP or not REFINE.valid_saved_orbit(raw["orbit"], tmp_run)):
		return false
	var next_sim: ARENA_SIM
	if next_phase == Phase.WAVE:
		if raw.has("battle") or raw.has("resume_version"):
			next_sim = ARENA_SNAPSHOT.restore(tmp_run, raw.get("battle"))
			if next_sim == null:
				return false
		else:
			# Old wave saves contain an already-prepared run, without a battlefield.
			next_sim = ARENA_SIM.new(tmp_run, ARENA_SIM.Start.PREPARED)
			next_sim.combat_mode = "guigu" if guigu_mode else "auto"
			next_sim.km_channel_enabled = true

	# Commit only after all saved sections have been checked against the candidate run.
	run = tmp_run
	setup_char = maxi(0, defs.characters.find(run.char_def))
	setup_arena = maxi(0, defs.arenas.find(run.arena))
	var starters := _starting_weapons_for(run.char_def)
	setup_weapon = clampi(int(raw.get("setup_weapon", starters.find(run.weapons[0].id))), 0, starters.size() - 1)
	setup_seed = run.rng.seed
	setup_difficulty = run.difficulty_id
	heroes.restore(run.char_def, raw.get("appearance", ""))
	heroes.opened = false
	tut_ui.settings_open = false
	tut_ui.tutorial_open = false
	tut_ui.theme_picker_open = false
	awaken_sub = "main"
	manual_aim = false
	guigu_mode = bool(raw.get("guigu_mode", guigu_mode))
	comp_ui = COMPENDIUM_UI.new()
	comp_ui.tab = clampi(int(raw.get("shop_tab", 0)), 0, COMPENDIUM_UI.TAB_NAMES.size() - 1)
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
	comp_ui.reset_stone_animation()
	if char_idx >= 0: setup_char = clampi(char_idx, 0, maxi(0, defs.characters.size() - 1))
	if arena_idx >= 0: setup_arena = clampi(arena_idx, 0, maxi(0, defs.arenas.size() - 1))
	var ch: Dictionary = defs.characters[setup_char]
	var ar: Dictionary = defs.arenas[setup_arena]
	var sws := _starting_weapons_for(ch)
	setup_weapon = clampi(weapon_idx if weapon_idx >= 0 else setup_weapon, 0, sws.size() - 1)
	if seed_val >= 0:
		setup_seed = seed_val
	run = RUN_STATE.new(defs, str(ch["id"]), str(sws[setup_weapon]), str(ar["id"]), setup_seed, setup_difficulty)
	ref_ui.close()
	comp_ui.tab = 0
	if run.awakening_pending:
		awaken_sub = "main"
		phase = Phase.AWAKEN
	else:
		_begin_wave()


func _starting_weapons_for(ch: Dictionary) -> Array:
	var arr: Array = ch.get("starting_weapons", [])
	if arr.is_empty():
		return ["weapon_ri_moon_blade", "weapon_ri_white_boar_gu"]
	return arr


func _begin_wave() -> void:
	run.awakening_pending = false
	sim = ARENA_SIM.new(run)
	sim.combat_mode = "guigu" if guigu_mode else "auto"
	sim.km_channel_enabled = true
	phase = Phase.WAVE


func tick(dt: float, move_vec: Vector2, lmb_held: bool, mouse_screen: Vector2, dash_pressed: bool = false, right_screen: Vector2 = Vector2.INF) -> String:
	ensure_loaded()
	if tut_ui.tutorial_open or tut_ui.theme_picker_open or tut_ui.settings_open:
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
		return "defeat"
	if sim.wave_over:
		run.finish_wave({"kills": run.wave_kills})
		if run.wave >= run.max_waves:
			phase = Phase.VICTORY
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
	if heroes.opened:
		if kc == KEY_ESCAPE or kc == KEY_H:
			heroes.toggle_book()
			return "ui"
		if kc == KEY_SPACE:
			heroes.next_motion()
			return "ui"
		if kc >= KEY_1 and kc <= KEY_3:
			var idx := kc - KEY_1
			if idx < defs.characters.size():
				heroes.cycle(defs.characters[idx])
			return "ui"
		return ""
	if kc == KEY_F1:
		tut_ui.tutorial_open = not tut_ui.tutorial_open
		return "ui"
	if kc == KEY_ESCAPE:
		if tut_ui.settings_open:
			tut_ui.settings_open = false
			return "ui"
		if tut_ui.theme_picker_open:
			tut_ui.theme_picker_open = false
			return "ui"
		if tut_ui.tutorial_open:
			tut_ui.tutorial_open = false
			return "ui"
		if phase == Phase.SHOP and ref_ui.is_open():
			return on_action("orb_back")
		if phase == Phase.SETUP:
			phase = Phase.NONE
			return "title"
		return ""
	if tut_ui.tutorial_open or tut_ui.theme_picker_open or tut_ui.settings_open:
		return ""

	if phase == Phase.SHOP and ref_ui.is_open():
		if kc == KEY_SPACE or kc == KEY_ENTER:
			return on_action("orb_done" if ref_ui.session.get("phase") == "done" else "orb_drop")
		return ""

	if phase == Phase.WAVE and sim != null:
		if kc == KEY_T:
			sim.try_stone_absorb(true)
			return "ui"
		if kc == KEY_Q:
			sim.trigger_defense_gu()
			return "ui"
		if kc == KEY_E or kc == KEY_C:
			sim.trigger_control_gu()
			return "ui"
		if kc == KEY_X:
			var next_oc: bool = not bool(run.cult.get("overcast_enabled", false))
			run.cult["overcast_enabled"] = next_oc
			sim.banner_text = "开启越阶强催（耗元×2.2 · 慎防反噬）" if next_oc else "关闭越阶强催"
			sim.banner_timer = 1.6
			return "ui"
		if kc == KEY_M:
			guigu_mode = not guigu_mode
			manual_aim = false
			sim.combat_mode = "guigu" if guigu_mode else "auto"
			return "ui"
		if kc == KEY_SPACE:
			pending_dash = true
			return "ui"
		if kc == KEY_R:
			sim.trigger_divine_skill(-1)
			return "ui"
		if kc >= KEY_1 and kc <= KEY_4:
			var km_aim: Vector2 = sim.aim_world_pos if sim.manual_aim_active else Vector2.ZERO
			sim.trigger_killer_move(kc - KEY_1, km_aim)
			return "ui"
	elif phase == Phase.LEVELUP:
		if kc >= KEY_1 and kc <= KEY_4:
			return on_action("lvl_pick:%d" % (kc - KEY_1))
	elif phase == Phase.SETUP:
		if kc == KEY_ENTER or kc == KEY_SPACE:
			return on_action("start_run")
		if kc >= KEY_1 and kc <= KEY_4:
			return on_action("set_difficulty:" + DIFFICULTY.ORDER[kc - KEY_1])
		if kc == KEY_H:
			heroes.toggle_book()
			return "ui"
		if kc == KEY_X and setup_char < defs.characters.size():
			heroes.cycle(defs.characters[setup_char])
			return "ui"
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
	if act == "bt_gallery":
		heroes.toggle_book()
		return "ui"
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
		phase = Phase.NONE
		run = null
		sim = null
		return "title"

	if phase == Phase.SETUP:
		if act.begins_with("set_ch:"):
			setup_char = clampi(int(act.substr(7)), 0, maxi(0, defs.characters.size() - 1))
			setup_weapon = 0
			return "ui"
		if act.begins_with("set_wp:"):
			setup_weapon = int(act.substr(7))
			return "ui"
		if act.begins_with("set_ar:"):
			setup_arena = clampi(int(act.substr(7)), 0, maxi(0, defs.arenas.size() - 1))
			return "ui"
		if act.begins_with("set_difficulty:"):
			setup_difficulty = DIFFICULTY.normalize(act.trim_prefix("set_difficulty:"))
			return "ui"
		if act == "start_run":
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
		if act.begins_with("awk_ext:"):
			CULT_V2.convert_opening_to_extreme(run.cult, run._state_view(), run.all_path_ids(), act.substr(8), run.rng)
			awaken_sub = "main"
			return "save"
		if act.begins_with("awk_path:"):
			var p := act.substr(9)
			run.cult["main_path"] = p
			run.cult["main_path_locked"] = true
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
		if act == "hud_divine":
			sim.trigger_divine_skill(-1)
			return "ui"
		if act.begins_with("hud_km:"):
			var km_aim: Vector2 = sim.aim_world_pos if sim.manual_aim_active else Vector2.ZERO
			sim.trigger_killer_move(int(act.substr(7)), km_aim)
			return "ui"
		return ""

	if phase == Phase.LEVELUP:
		if act.begins_with("lvl_pick:"):
			run.pick_levelup_stat(int(act.substr(9)))
		elif act.begins_with("ins_pick:"):
			run.pick_level_insight(act.substr(9))
		elif act.begins_with("perk_pick:"):
			run.apply_breakthrough_perk(act.substr(10))
		else:
			return ""
		if run.pending_levelups <= 0 and run.insight_pending_levels <= 0 and not run.pending_perk_pick:
			comp_ui.tab = 0
			phase = Phase.SHOP
		return "save"

	if phase == Phase.SHOP:
		if ref_ui.is_open():
			return "save" if ref_ui.handle_action(act, run, tut_ui) else ""
		var res := comp_ui.handle_action(act, run, ref_ui, tut_ui)
		if res == "start_wave":
			if run.pending_levelups > 0 or run.insight_pending_levels > 0 or run.pending_perk_pick:
				phase = Phase.LEVELUP
				return "save"
			if run.wave >= run.max_waves:
				phase = Phase.VICTORY
				return "save"
			run.wave += 1
			_begin_wave()
			return "save"
		elif res == "stay":
			return "save"
		return ""

	if phase == Phase.VICTORY or phase == Phase.DEFEAT:
		if act == "restart":
			start_setup()
			return "ui"
		if act == "retry":
			if run != null:
				setup_seed = run.rng.seed
				setup_difficulty = run.difficulty_id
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
	var effects: int = sim.fx_rings.size() + sim.fx_rays.size() + sim.fx_slashes.size() + sim.fx_ten_paths.size()
	var crowd := 0.72 * smoothstep(76.0, 144.0, float(battle_enemy_count))
	return maxf(crowd, maxf(smoothstep(12.0, 36.0, float(effects)),
		smoothstep(30.0, 78.0, float(battle_objects.projectiles.size()))))


func _compute_scene_light() -> void:
	_frame_light_wp = motion.player
	_frame_light_h = 38.0
	_frame_light_e = 0.0
	if not show_fx or detail <= 0 or sim == null:
		return
	var pressure := _combat_fx_pressure()
	if not sim.active_kms.is_empty():
		var ak: Dictionary = sim.active_kms[0]
		_frame_light_wp = ak.get("pos", motion.player)
		_frame_light_h = 30.0
		_frame_light_e = 1.28 * lerpf(1.0, 0.42, pressure)
	elif not battle_objects.projectiles.is_empty():
		# Pick the newest flying projectile for vibrant dynamic rim/floor light.
		var pr: Dictionary = battle_objects.projectiles.back()
		_frame_light_wp = motion.position(pr)
		_frame_light_h = 36.0
		_frame_light_e = 1.12 * (1.0 - pressure)
	elif not sim.fx_rings.is_empty():
		var rg: Dictionary = sim.fx_rings[sim.fx_rings.size() - 1]
		_frame_light_wp = rg.get("pos", motion.player)
		_frame_light_h = 26.0
		var tex := str(rg.get("tex", ""))
		var restrained_light := tex.begins_with("physique:") or tex in [GU_VFX.ICE_BLADE_SWEEP, GU_VFX.ICE_BLADE_IMPACT]
		_frame_light_e = (0.42 if restrained_light else 0.86) * (1.0 - pressure)
	else:
		# Subtle ambient spirit-light aura around the cultivator & orbiting Gu.
		_frame_light_wp = motion.player + Vector2(18.0, 0.0)
		_frame_light_h = 40.0
		_frame_light_e = 0.46


func prepare_25d_layers(paint, vp: Vector2, ground_node: Node2D, telegraph_node: Node2D,
		shadow_node: Node2D, actors_node: Node2D) -> Dictionary:
	if sim == null or not depth_25d:
		ground_node.visible = false
		telegraph_node.visible = false
		shadow_node.visible = false
		actors_node.visible = false
		_frame_cache_ready = false
		return {}
	motion.sync_if_needed(sim)
	var shake: Vector2 = motion.shake if show_fx and detail > 0 else Vector2.ZERO
	depth_cam.begin_frame(vp, sim.arena_rect, motion.player, shake, true)
	_last_view_size = vp
	_last_draw_offset = depth_cam.ground_offset_2d()
	_compute_scene_light()
	_build_frame_scene_cache(vp)

	var aid := str(run.arena_id)
	var lit_cfg: Dictionary = ARENA_LIGHTING.get(aid, ARENA_LIGHTING["qingmao"])
	var g_art := str(run.arena.get("ground_art", ""))
	var tex: Texture2D = paint._texture(g_art) if paint.enabled and not g_art.is_empty() else null

	# Live primeval stone mine positions for warm golden ground glow
	var m0 := Vector2(-9999.0, -9999.0)
	var m1 := Vector2(-9999.0, -9999.0)
	var mi := 0
	for pillar in sim.event_state.get("pillars", []):
		if bool(pillar.get("alive", false)) and bool(pillar.get("is_mine", false)):
			if mi == 0:
				m0 = pillar["pos"]
			elif mi == 1:
				m1 = pillar["pos"]
			mi += 1

	var g_mat := ground_node.material as ShaderMaterial
	if g_mat != null and tex != null:
		g_mat.set_shader_parameter("viewport_size", vp)
		g_mat.set_shader_parameter("origin", depth_cam.origin)
		g_mat.set_shader_parameter("focus", depth_cam.focus)
		g_mat.set_shader_parameter("projection", Vector4(depth_cam.zoom, depth_cam.slope, depth_cam.perspective, 0.0))
		g_mat.set_shader_parameter("arena_size", sim.arena_rect.size)
		g_mat.set_shader_parameter("tex_size", tex.get_size())
		g_mat.set_shader_parameter("env_tint", lit_cfg["tint"])
		g_mat.set_shader_parameter("light_world", Vector3(_frame_light_wp.x, _frame_light_wp.y, _frame_light_h))
		g_mat.set_shader_parameter("light_color", lit_cfg["light"])
		g_mat.set_shader_parameter("light_energy", _frame_light_e)
		g_mat.set_shader_parameter("mine_pos_0", m0)
		g_mat.set_shader_parameter("mine_pos_1", m1)
		g_mat.set_shader_parameter("time_sec", motion.time)
		g_mat.set_shader_parameter("water_shimmer", float(lit_cfg.get("water", 0.0)))
		g_mat.set_shader_parameter("vignette_strength", float(lit_cfg.get("vignette", 0.56)))
		g_mat.set_shader_parameter("lit", detail > 0)

	var a_mat := actors_node.material as ShaderMaterial
	if a_mat != null:
		a_mat.set_shader_parameter("viewport_size", vp)
		a_mat.set_shader_parameter("light_screen", depth_cam.project(_frame_light_wp, _frame_light_h))
		a_mat.set_shader_parameter("light_color", lit_cfg["rim"])
		a_mat.set_shader_parameter("haze_color", lit_cfg["haze"])
		a_mat.set_shader_parameter("energy", _frame_light_e)
		a_mat.set_shader_parameter("lit", detail > 0)

	ground_node.visible = (tex != null)
	telegraph_node.visible = true
	shadow_node.visible = (detail > 0)
	actors_node.visible = true
	return {"tex": tex, "vp": vp}


func _build_frame_scene_cache(vp: Vector2) -> void:
	var view := Rect2(Vector2.ZERO, vp)
	_frame_vis_enemies = battle_art.collect_visible_enemies(sim, view, depth_cam, wave_outro)
	var pillars_arr: Array = sim.event_state.get("pillars", [])
	var p_world: Vector2 = motion.player
	var pscr := depth_cam.project(p_world, 0.0)
	var p_sc := depth_cam.scale_at(p_world)
	var p_box := Rect2(pscr + Vector2(-18.0 * p_sc, -48.0 * p_sc), Vector2(36.0 * p_sc, 56.0 * p_sc))
	_frame_player_occluded = false
	_frame_occluded_windups.clear()
	_frame_scene_objects.clear()

	for pillar in pillars_arr:
		if not bool(pillar.get("alive", false)):
			continue
		var pwp: Vector2 = pillar["pos"]
		var psp := depth_cam.project(pwp, 0.0)
		var psc_p := depth_cam.scale_at(pwp)
		if not view.grow(130.0 * psc_p).has_point(psp):
			continue
		var prect: Rect2 = battle_art.prop_screen_rect(pwp, pillar, run.arena, depth_cam)
		var occ := false
		if pwp.y > p_world.y and prect.intersects(p_box):
			occ = true
			_frame_player_occluded = true
		for ve in _frame_vis_enemies:
			if ve.death < 0.0 and float(ve.enemy.get("attack_windup", 0.0)) > 0.0 and pwp.y > ve.world.y:
				var er := Rect2(ve.center + Vector2(-24.0 * ve.scale, -44.0 * ve.scale), Vector2(48.0 * ve.scale, 52.0 * ve.scale))
				if prect.intersects(er):
					occ = true
					_frame_occluded_windups.append(ve)
		_frame_scene_objects.append({"kind": "prop", "y": pwp.y, "uid": int(pillar.get("uid", 9000)), "data": pillar, "occ": occ})

	for a in sim.allies:
		var awp: Vector2 = motion.position(a)
		var asp := depth_cam.project(awp, 0.0)
		if view.grow(52.0 * depth_cam.scale_at(awp)).has_point(asp):
			_frame_scene_objects.append({"kind": "ally", "y": awp.y, "uid": int(a.get("uid", 8000)), "data": a, "wp": awp, "sp": asp})

	for pickup in battle_objects.pickups:
		var kw: Vector2 = motion.position(pickup)
		var kp := depth_cam.project(kw, 0.0)
		if view.grow(52.0 * depth_cam.scale_at(kw)).has_point(kp):
			_frame_scene_objects.append({"kind": "pickup", "y": kw.y, "uid": int(pickup.get("uid", 7000)), "data": pickup, "wp": kw, "sp": kp})

	_frame_scene_objects.append({"kind": "player", "y": p_world.y, "uid": 0})
	_frame_scene_objects.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ay: float = a["y"]
		var by: float = b["y"]
		if ay == by:
			return int(a["uid"]) < int(b["uid"])
		return ay < by
	)
	# Enemies are already depth sorted. Merge the smaller object list without
	# sorting the entire crowd again or allocating an enemy wrapper each frame.
	_frame_draw_list.clear()
	var enemy_index := 0
	var enemy_count := _frame_vis_enemies.size()
	for item in _frame_scene_objects:
		var item_y: float = item["y"]
		var item_uid: int = item["uid"]
		while enemy_index < enemy_count:
			var enemy: BATTLE_ART.VisibleEnemy = _frame_vis_enemies[enemy_index]
			if enemy.world.y > item_y or (enemy.world.y == item_y and enemy.uid > item_uid):
				break
			_frame_draw_list.append(enemy)
			enemy_index += 1
		_frame_draw_list.append(item)
	while enemy_index < enemy_count:
		_frame_draw_list.append(_frame_vis_enemies[enemy_index])
		enemy_index += 1
	_frame_cache_ready = true


func draw_25d_telegraphs(ui: CanvasItem, paint, vp: Vector2) -> void:
	if sim == null or not depth_cam.valid:
		return
	var view := Rect2(Vector2.ZERO, vp)
	_draw_ground_events(ui, paint, view)
	_draw_physique_aura(ui, paint, motion.player)
	battle_art.draw_player_effects(ui, sim, depth_cam, view)
	_draw_ground_transients(ui, paint, view)
	battle_art.draw_enemy_telegraphs(ui, depth_cam, detail, false)


func draw_25d_shadows(ui: CanvasItem, paint, vp: Vector2) -> void:
	if sim == null or not depth_cam.valid or detail <= 0:
		return
	var view := Rect2(Vector2.ZERO, vp)
	var pillars_arr: Array = sim.event_state.get("pillars", [])
	battle_art.draw_border_shadows(ui, paint, run.arena_id, sim.arena_rect, view, depth_cam, detail)
	battle_art.draw_shadows(ui, paint, sim, view, depth_cam, detail,
		pillars_arr, run.arena, heroes, run.char_def, motion.left, motion.hero_pose(sim),
		_frame_light_wp, _frame_light_e, _combat_fx_pressure())


func draw_25d_actors(ui: CanvasItem, paint, _vp: Vector2) -> void:
	if sim == null or not depth_cam.valid or not _frame_cache_ready:
		return
	paint.smooth_motion = true
	battle_art.clear_body_centers()
	var atlas_tex: Texture2D = paint._texture(BATTLE_ART.ATLAS + ".png") if paint.enabled else null
	var p_world: Vector2 = motion.player
	var pscr := depth_cam.project(p_world, 0.0)
	var p_sc := depth_cam.scale_at(p_world)
	var view := Rect2(Vector2.ZERO, _vp)
	var p_box := Rect2(pscr + Vector2(-18.0 * p_sc, -48.0 * p_sc), Vector2(36.0 * p_sc, 56.0 * p_sc))
	var border_decor: Array = battle_art.border_decor_for(run.arena_id, sim.arena_rect)
	var b_idx := 0
	var b_cnt := border_decor.size()
	for item in _frame_draw_list:
		var item_y: float = item.world.y if item is BATTLE_ART.VisibleEnemy else float(item["y"])
		while b_idx < b_cnt and float((border_decor[b_idx] as Dictionary)["pos"].y) <= item_y:
			battle_art.draw_border_decor_item(ui, paint, border_decor[b_idx], view, depth_cam, detail, p_world, p_box)
			b_idx += 1
		if item is BATTLE_ART.VisibleEnemy:
			battle_art.draw_single_enemy_body(ui, paint, sim, item, depth_cam, atlas_tex)
			continue
		match str(item["kind"]):
			"prop":
				var pil: Dictionary = item["data"]
				battle_art.draw_arena_prop_body(ui, paint, pil["pos"], pil, run.arena, detail, depth_cam, bool(item["occ"]))
			"ally":
				var a: Dictionary = item["data"]
				var asc_a := depth_cam.scale_at(item["wp"])
				var ap: Vector2 = item["sp"]
				_draw_gu_ally(ui, paint, a, ap, asc_a)
			"player":
				for gh in sim.dash_ghosts if show_fx and detail > 0 else []:
					var gp := depth_cam.project(gh["pos"], 0.0) + (gh.get("offset", Vector2.ZERO) as Vector2) * p_sc
					var ghost_alpha := float(gh["max_alpha"]) * clampf((float(gh["life"]) + motion.step_lag) / float(gh["max_life"]), 0.0, 1.0)
					heroes.battle(ui, run.char_def, gp + Vector2(0, 14.0 * p_sc), bool(gh["left"]), str(gh["motion"]),
						Color(0.55, 0.96, 0.92, ghost_alpha), float(gh.get("tilt", 0.0)), p_sc)
				var p_tint := Color.WHITE
				if motion.dash_left > 0.0:
					p_tint = Color(0.82, 1.0, 0.98, 0.90)
				elif sim.invuln_timer > 0.0:
					p_tint.a -= (0.19 + 0.07 * sin(motion.time * 27.0)) * smoothstep(0.0, 0.10, sim.invuln_timer)
				_draw_battle_hero(ui, paint, pscr + Vector2(0, 14.0 * p_sc) + motion.hero_offset(sim) * p_sc, p_tint, p_sc)
	while b_idx < b_cnt:
		battle_art.draw_border_decor_item(ui, paint, border_decor[b_idx], view, depth_cam, detail, p_world, p_box)
		b_idx += 1
	paint.smooth_motion = false


func _camera_center(vp: Vector2) -> Vector2:
	if sim == null:
		return Vector2(1110, 705)
	motion.sync_if_needed(sim)
	var half := vp * 0.5
	var lo: Vector2 = sim.arena_rect.position + half
	var hi: Vector2 = sim.arena_rect.end - half
	return Vector2(_camera_axis(motion.player.x, lo.x, hi.x), _camera_axis(motion.player.y, lo.y, hi.y))


# Ease into the map bounds without a trailing camera or a hard stop at the edge.
static func _camera_axis(value: float, lo: float, hi: float) -> float:
	if hi <= lo:
		return (lo + hi) * 0.5
	var zone := minf(26.0, (hi - lo) * 0.25)
	if value < lo + zone:
		var x := maxf(0.0, value - lo + zone)
		return lo + x * x / (4.0 * zone)
	if value > hi - zone:
		var x := maxf(0.0, hi - value + zone)
		return hi - x * x / (4.0 * zone)
	return value


func prepare_menu_art(paint) -> void:
	# Setup displays every map thumbnail together. Decode those pages during
	# the title screen, then warm only the selected build's battle artwork.
	for arena in defs.arenas:
		paint.prepare(str(arena.get("ground_art", "")))
	paint.prepare(BATTLE_ART.ATLAS + ".png")
	paint.prepare(EXTREME_ART.ATLAS)
	paint.prepare(EXTREME_ART.BODY_MARKS)
	if show_fx:
		paint.prepare(GU_VFX.HIT_ATLAS)


func _prepare_battle_art(paint, arena: Dictionary, character: Dictionary) -> void:
	paint.prepare(str(arena.get("ground_art", "")))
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
		Phase.LEVELUP: _draw_levelup(ui, paint, vp)
		Phase.SHOP:
			if ref_ui.is_open():
				ref_ui.draw(ui, paint, th, hits, vp)
			else:
				comp_ui.draw(ui, paint, th, run, hits, vp)
		Phase.VICTORY, Phase.DEFEAT: _draw_end(ui, paint, vp)

	if tut_ui.tutorial_open or tut_ui.theme_picker_open or tut_ui.settings_open:
		hits.clear()
	if tut_ui.tutorial_open:
		var ext_src = run.ext if run != null else _ext_fallback()
		tut_ui.draw_tutorial(ui, th, ext_src, hits, vp)
	tut_ui.draw_theme_picker(ui, th, hits, vp)
	tut_ui.draw_settings(ui, th, disp, detail, BATTLE_ART.DETAIL_NAMES, show_fx, hud_layout, hits, vp)


func _draw_setup(ui: CanvasItem, paint, vp: Vector2) -> void:
	th.backdrop(ui, vp)
	var mcs: bool = th.is_mcs()
	if not mcs:
		var outer := Rect2(14, 10, vp.x - 28, vp.y - 20)
		th.panel(ui, outer, "bg_card", "border_gold", 1.0)
		th.frame(ui, outer)

	th.txt(ui, "brush", Vector2(30, 44), "蛊真人 · 蛊界出征台", 28, th.c("ink_title"))
	if mcs:
		th.tab_btn(ui, hits, "bt_gallery", Rect2(vp.x - 504, 18, 112, 34), "蛊师列传 [H]", false, true, 12)
		th.tab_btn(ui, hits, "open_settings", Rect2(vp.x - 384, 18, 76, 34), "设置", false, true, 12)
		th.tab_btn(ui, hits, "open_theme", Rect2(vp.x - 302, 18, 76, 34), "配色", false, true, 12)
		th.tab_btn(ui, hits, "open_help", Rect2(vp.x - 220, 18, 76, 34), "教程", false, true, 12)
		th.tab_btn(ui, hits, "back_title", Rect2(vp.x - 138, 18, 104, 34), "返回标题", false, true, 12)
	else:
		th.btn(ui, hits, "bt_gallery", Rect2(vp.x - 498, 20, 106, 32), "蛊师列传 [H]", false, true, false, 13)
		th.btn(ui, hits, "open_settings", Rect2(vp.x - 384, 20, 74, 32), "设置", false, true, false, 13)
		th.btn(ui, hits, "open_theme", Rect2(vp.x - 302, 20, 74, 32), "配色", false, true, false, 13)
		th.btn(ui, hits, "open_help", Rect2(vp.x - 220, 20, 74, 32), "教程", false, true, false, 13)
		th.btn(ui, hits, "back_title", Rect2(vp.x - 138, 20, 102, 32), "返回标题", false, true, false, 13)
	th.divider(ui, 30.0, vp.x - 30.0, 78.0)

	# 1. Character Cards (Top Row — preserves exact hitboxes for tests/heroes.gd!)
	var cy := 88.0
	var ch_w := (vp.x - 60.0 - 32.0) / 3.0
	var ch_accents := [Color("2b7862") if mcs else Color("6ce6cd"), Color("2e6f99") if mcs else Color("7fd8ff"), Color("9e6b2b") if mcs else Color("e8b85a")]
	for i in range(defs.characters.size()):
		var c: Dictionary = defs.characters[i]
		var r := Rect2(30.0 + float(i) * (ch_w + 16.0), cy, ch_w, 172.0)
		var sel := (i == setup_char)
		var acc_c: Color = ch_accents[i % ch_accents.size()]
		var form := heroes.current(c)
		if mcs:
			# Translucent Xuan scroll plaque with circular celadon jade portrait ring
			var fill_a := 0.92 if sel else 0.72
			var bgc: Color = th.c("bg_card")
			ui.draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0.20, 0.15, 0.08, 0.12 if sel else 0.07), true)
			ui.draw_rect(r, Color(bgc.r, bgc.g, bgc.b, fill_a), true)
			ui.draw_rect(Rect2(r.position.x, r.position.y, 4.0, r.size.y), th.c("cinnabar") if sel else Color(acc_c, 0.55), true)
			ui.draw_line(r.position + Vector2(4, 0.5), Vector2(r.end.x, r.position.y + 0.5), Color(th.c("border_gold"), 0.75 if sel else 0.35), 1.2)
			ui.draw_line(Vector2(r.position.x + 4, r.end.y - 0.5), r.end - Vector2(0, 0.5), Color(th.c("border_gold"), 0.75 if sel else 0.35), 1.2)
			var pctr := r.position + Vector2(46, 44)
			heroes.face(ui, c, form, pctr, Vector2(46, 46))
			th.draw_portrait_ring(ui, pctr, 68.0)
			th.txt(ui, "brush", r.position + Vector2(92, 39), str(c.get("name", "")), 22, th.c("cinnabar") if sel else th.c("ink_title"))
			th.txt(ui, "bold", r.position + Vector2(92, 60), "%s · %s" % [str(form.get("label", "初始")), str(c.get("physique_name", "")).split("（")[0]], 12, acc_c)
			th.draw_wrapped(ui, "body", r.position + Vector2(18, 106), r.size.x - 34, str(c.get("bio", c.get("description", ""))), 11, th.c("ink_primary"), 15.5, 4)
			hits.append({"id": "set_ch:%d" % i, "rect": r, "enabled": true})
			th.btn(ui, hits, "bt_change:%d" % i, Rect2(r.position.x + r.size.x - 86, r.position.y + 10, 74, 24), "换形貌", sel, true, false, 11)
		else:
			th.panel(ui, r, "bg_card_alt" if sel else "bg_sidebar", "accent" if sel else "border_warm", 2.0 if sel else 1.2)
			ui.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 3.5), acc_c if sel else Color(acc_c, 0.48), true)
			if sel:
				th.corner_ticks(ui, r, th.c("border_gold"), 8.0)
			var fp := Rect2(r.position + Vector2(14, 16), Vector2(68, 68))
			th.panel(ui, fp, "bg_card", "border_gold" if sel else "border_warm", 1.3)
			heroes.face(ui, c, form, fp.get_center(), Vector2(62, 62))
			th.txt(ui, "brush", r.position + Vector2(94, 38), str(c.get("name", "")), 22, th.c("ink_title"))
			th.txt(ui, "bold", r.position + Vector2(94, 60), "%s · %s" % [str(form.get("label", "初始")), str(c.get("physique_name", "")).split("（")[0]], 12, th.readable_accent(acc_c))
			th.draw_wrapped(ui, "body", r.position + Vector2(16, 100), r.size.x - 32, str(c.get("bio", c.get("description", ""))), 11, th.c("ink_primary"), 16.0, 4)
			hits.append({"id": "set_ch:%d" % i, "rect": r, "enabled": true})
			th.btn(ui, hits, "bt_change:%d" % i, Rect2(r.position.x + r.size.x - 86, r.position.y + 10, 74, 24), "换形貌", false, true, false, 11)

	# 2. Starting Weapon Row — Octagonal Jade Medallion Slots in Mi Chang Sheng mode!
	var sel_ch: Dictionary = defs.characters[setup_char]
	var sws := _starting_weapons_for(sel_ch)
	setup_weapon = clampi(setup_weapon, 0, maxi(0, sws.size() - 1))
	if paint.enabled:
		_prepare_battle_art(paint, defs.arenas[setup_arena], sel_ch)
		_prepare_gu(paint, sws[setup_weapon])
	th.txt(ui, "brush", Vector2(34, 306), "起手主战蛊", 18, th.c("ink_title"))
	var sw_gap := 12.0
	var sw_x0 := 146.0
	var sw_avail := vp.x - sw_x0 - 34.0
	var sw_w := minf(242.0, (sw_avail - float(maxi(0, sws.size() - 1)) * sw_gap) / float(maxi(1, sws.size())))
	for wi in range(sws.size()):
		var wid := str(sws[wi])
		var wd: Dictionary = defs.weapons_by_id.get(wid, {})
		var wpath := str(wd.get("path", ""))
		var wp_col := Color.html(str(defs.paths.get("colors", {}).get(wpath, "#2b7862")))
		var wr := Rect2(sw_x0 + float(wi) * (sw_w + sw_gap), 272.0, sw_w, 60.0)
		var is_s := (wi == setup_weapon)
		if mcs:
			# Floating octagonal jade slot + airy calligraphy tag (NO rigid rectangular card!)
			var j_r := Rect2(wr.position + Vector2(2, 2), Vector2(56, 56))
			if is_s:
				ui.draw_rect(Rect2(wr.position + Vector2(28, 10), Vector2(wr.size.x - 32, 40)), Color(0.96, 0.93, 0.85, 0.85), true)
				ui.draw_line(wr.position + Vector2(56, 50), Vector2(wr.end.x - 8, wr.position.y + 50), th.c("cinnabar"), 1.6)
			th.draw_jade_slot(ui, j_r, Color(1.06, 1.05, 1.0, 1.0) if is_s else Color(0.94, 0.92, 0.88, 0.92))
			paint.draw_file(ui, str(wd.get("icon", "")), j_r.get_center(), Vector2(34, 34))
			th.txt(ui, "bold", wr.position + Vector2(64, 27), str(wd.get("name", wid)).split("（")[0].split("(")[0], 14, th.c("cinnabar") if is_s else th.c("ink_title"))
			th.txt(ui, "body", wr.position + Vector2(64, 45), "%s · %s" % [str(defs.paths.get("names", {}).get(wpath, "")), "近战" if str(wd.get("kind", "")) == "melee" else "远程"], 11, th.readable_accent(wp_col))
			hits.append({"id": "set_wp:%d" % wi, "rect": wr, "enabled": true})
		else:
			th.panel(ui, wr, "bg_card_alt" if is_s else "bg_sidebar", "accent" if is_s else "border_warm", 2.0 if is_s else 1.1)
			ui.draw_rect(Rect2(wr.position.x + 1, wr.position.y + 1, 3.5, wr.size.y - 2), wp_col, true)
			var wic := Rect2(wr.position + Vector2(10, 11), Vector2(38, 38))
			ui.draw_rect(wic, th.c("bg_card"), true)
			ui.draw_rect(wic, Color(wp_col, 0.72), false, 1.0)
			paint.draw_file(ui, str(wd.get("icon", "")), wic.get_center(), Vector2(32, 32))
			th.txt(ui, "bold", wr.position + Vector2(56, 27), str(wd.get("name", wid)).split("（")[0].split("(")[0], 13, th.c("ink_title"))
			th.txt(ui, "body", wr.position + Vector2(56, 45), "%s · %s" % [str(defs.paths.get("names", {}).get(wpath, "")), "近战" if str(wd.get("kind", "")) == "melee" else "远程"], 11, th.readable_accent(wp_col))
			hits.append({"id": "set_wp:%d" % wi, "rect": wr, "enabled": true})

	# 3. Seven Canonical Arenas Grid + Vertical Hanging Scroll Briefing Card
	th.txt(ui, "brush", Vector2(34, 360), "七大原著秘境战场", 18, th.c("ink_title"))
	th.txt(ui, "body", Vector2(194, 358), "各具专属首领、奇遇事件与道痕精材掉落", 12, th.c("ink_muted"))
	var right_w := 376.0 if mcs else 352.0
	var aw := (vp.x - right_w - 92.0 - 36.0) / 4.0
	for ai in range(defs.arenas.size()):
		var a: Dictionary = defs.arenas[ai]
		var col := ai % 4
		var row := int(ai / 4)
		var ar := Rect2(34.0 + float(col) * (aw + 12.0), 374.0 + float(row) * 168.0, aw, 154.0)
		var is_s := (ai == setup_arena)
		if mcs:
			# Floating watercolor landscape slip (delicate ink border, lifted when selected!)
			var lift_a := -4.0 if is_s else 0.0
			var dr := Rect2(ar.position + Vector2(0, lift_a), ar.size)
			ui.draw_rect(Rect2(dr.position + Vector2(2, 4), dr.size), Color(0.18, 0.14, 0.08, 0.16 if is_s else 0.09), true)
			ui.draw_rect(dr, Color(0.96, 0.93, 0.86, 0.92 if is_s else 0.82), true)
			var img_r := Rect2(dr.position.x + 6, dr.position.y + 6, dr.size.x - 12, 78)
			paint.scene(ui, str(a.get("ground_art", "")), img_r)
			ui.draw_rect(img_r, th.c("cinnabar") if is_s else th.c("border_gold"), false, 1.5 if is_s else 1.0)
			ui.draw_rect(dr, th.c("cinnabar") if is_s else Color(th.c("border_gold"), 0.55), false, 1.6 if is_s else 1.0)
			th.txt(ui, "bold", dr.position + Vector2(10, 104), str(a.get("name", "")), 14, th.c("cinnabar") if is_s else th.c("ink_title"))
			th.txt(ui, "body", dr.position + Vector2(10, 123), "首领：%s" % str(a.get("boss", "")), 11, th.c("accent"))
			th.txt(ui, "body", dr.position + Vector2(10, 141), "奇遇：%s" % str(a.get("event_title", "")), 11, th.c("ink_muted"))
			hits.append({"id": "set_ar:%d" % ai, "rect": ar, "enabled": true})
		else:
			th.panel(ui, ar, "bg_card_alt" if is_s else "bg_sidebar", "accent" if is_s else "border_warm", 2.2 if is_s else 1.1)
			var img_r := Rect2(ar.position.x + 8, ar.position.y + 8, ar.size.x - 16, 74)
			paint.draw_file(ui, str(a.get("ground_art", "")), img_r.get_center(), img_r.size)
			ui.draw_rect(img_r, th.c("border_gold") if is_s else th.c("border_warm"), false, 1.1)
			ui.draw_rect(Rect2(ar.position.x + 8, ar.position.y + 84, ar.size.x - 16, 64), th.c("bg_card"), true)
			th.txt(ui, "bold", ar.position + Vector2(13, 102), str(a.get("name", "")), 14, th.c("ink_title"))
			th.txt(ui, "body", ar.position + Vector2(13, 121), "首领：%s" % str(a.get("boss", "")), 11, th.c("accent"))
			th.txt(ui, "body", ar.position + Vector2(13, 139), "奇遇：%s" % str(a.get("event_title", "")), 11, th.c("ink_muted"))
			if is_s:
				th.corner_ticks(ui, ar, th.c("border_gold"), 7.0)
			hits.append({"id": "set_ar:%d" % ai, "rect": ar, "enabled": true})

	_draw_difficulty_picker(ui, Rect2(34.0, 705.0, aw * 4.0 + 36.0, 74.0))

	# Right Selected Arena Briefing — Hanging Scroll in Mi Chang Sheng mode!
	var sel_a: Dictionary = defs.arenas[setup_arena]
	if mcs:
		var br_outer := Rect2(vp.x - right_w - 20.0, 324.0, right_w + 6.0, vp.y - 332.0)
		var inn := th.draw_scroll_v(ui, br_outer)
		var b_img := Rect2(inn.position.x + 6, inn.position.y + 2, inn.size.x - 12, 84)
		paint.scene(ui, str(sel_a.get("ground_art", "")), b_img)
		ui.draw_rect(b_img, th.c("border_gold"), false, 1.2)
		th.txt_center(ui, "brush", Rect2(inn.position.x, b_img.end.y + 6, inn.size.x, 30), str(sel_a.get("name", "")), 22, th.c("ink_title"))
		th.divider(ui, inn.position.x + 12, inn.end.x - 12, b_img.end.y + 38, true)
		th.draw_wrapped(ui, "body", Vector2(inn.position.x + 8, b_img.end.y + 54), inn.size.x - 16, str(sel_a.get("description", "")) + "\n【奇遇】" + str(sel_a.get("event_hint", "")), 11, th.c("ink_primary"), 15.5, 6)
		_draw_arena_materials(ui, paint, sel_a, Vector2(inn.position.x + 8, inn.end.y - 84))
		th.seal_btn(ui, hits, "start_run", Rect2(inn.position.x + 10, inn.end.y - 52, inn.size.x - 20, 46), "踏入仙途 · 第1波 [Enter]", true, 15)
	else:
		var br := Rect2(vp.x - right_w - 34.0, 372.0, right_w, vp.y - 404.0)
		th.panel(ui, br, "bg_sidebar", "border_gold", 1.3)
		th.frame(ui, br)
		var b_img := Rect2(br.position.x + 16, br.position.y + 16, br.size.x - 32, 114)
		paint.draw_file(ui, str(sel_a.get("ground_art", "")), b_img.get_center(), b_img.size)
		ui.draw_rect(b_img, th.c("border_gold"), false, 1.3)
		th.txt(ui, "brush", br.position + Vector2(18, 160), str(sel_a.get("name", "")), 24, th.c("ink_title"))
		th.divider(ui, br.position.x + 18, br.end.x - 18, br.position.y + 168, false)
		th.draw_wrapped(ui, "body", br.position + Vector2(18, 186), br.size.x - 36, str(sel_a.get("description", "")) + "\n\n【独特奇遇】" + str(sel_a.get("event_hint", "")), 12, th.c("ink_primary"), 17.0, 7)
		_draw_arena_materials(ui, paint, sel_a, Vector2(br.position.x + 18, br.end.y - 112))
		th.btn(ui, hits, "start_run", Rect2(br.position.x + 18, br.position.y + br.size.y - 68, br.size.x - 36, 48), "踏入仙途 · 开始第1波 [Enter]", true, true, true, 16)


func _draw_difficulty_picker(ui: CanvasItem, area: Rect2) -> void:
	th.panel(ui, area, "bg_card", "border_warm", 1.0)
	th.txt(ui, "ui_bold", area.position + Vector2(12, 24), "难度", 15, th.c("ink_title"))
	var gap := 7.0
	var width := (area.size.x - 80.0 - gap * 3.0) / 4.0
	for i in range(DIFFICULTY.ORDER.size()):
		var id := DIFFICULTY.ORDER[i]
		var profile := DIFFICULTY.profile(id)
		var active := id == setup_difficulty
		var button := Rect2(area.position + Vector2(68.0 + i * (width + gap), 5.0), Vector2(width, 28))
		th.quiet_btn(ui, hits, "set_difficulty:" + id, button, "%s [%d]" % [profile["name"], i + 1], active, true, false, 13)
		if active:
			ui.draw_rect(Rect2(button.position + Vector2(2, button.size.y - 2), Vector2(button.size.x - 4, 2)),
				th.readable_accent(profile["color"]))
	var selected := DIFFICULTY.profile(setup_difficulty)
	var factors := "相对标准  ·  敌人生命 %d%%  ·  首领生命 %d%%  ·  伤害 %d%%  ·  移速 %d%%  ·  出怪频率 %d%%  ·  随机精英率 %d%%" % [
		roundi(float(selected["enemy_hp"]) * 100), roundi(float(selected["boss_hp"]) * 100),
		roundi(float(selected["damage"]) * 100), roundi(float(selected["move_speed"]) * 100),
		roundi(float(selected["spawn_rate"]) * 100), roundi(float(selected["elite_rate"]) * 100)]
	th.txt(ui, "ui", area.position + Vector2(12, 50), factors, 12, th.c("ink_primary"))
	var resources := "出招频率 %d%%  ·  十绝窍压增长 %d%%  ·  高转抽取 ×%.2f  ·  初始 %d 元石  ·  每波额外 %d 元石" % [
		roundi(float(selected["attack_rate"]) * 100), roundi(float(selected["pressure_gain"]) * 100),
		selected["shop_high_tier"], selected["opening_gold"], selected["wave_gold_bonus"]]
	th.txt(ui, "ui", area.position + Vector2(12, 67), resources, 12, th.c("ink_muted"))


func _draw_arena_materials(ui: CanvasItem, paint, arena: Dictionary, pos: Vector2) -> void:
	th.txt(ui, "bold", pos + Vector2(0, 16), "精材", 11, th.c("ink_muted"))
	var left := pos.x + 38.0
	for entry in arena.get("dao_materials", []):
		var path := str(entry)
		var label := str(defs.paths.get("names", {}).get(path, path))
		var color := Color.html(str(defs.paths.get("colors", {}).get(path, "#87cdb0")))
		var badge := Rect2(left, pos.y, 70.0, 24.0)
		th.pill(ui, badge, "", color, 11)
		var label_area := badge
		if paint.draw_material(ui, path, badge.position + Vector2(14, 12), 24.0):
			label_area.position.x += 25.0
			label_area.size.x -= 25.0
		th.txt_center(ui, "bold", label_area, label, 11, th.readable_accent(color))
		left += 77.0


func _draw_awaken(ui: CanvasItem, paint, vp: Vector2) -> void:
	th.backdrop(ui, vp)
	var mcs: bool = th.is_mcs()
	var cult: Dictionary = run.cult
	var outer_w := minf(1200.0, vp.x - 84.0) if mcs else (vp.x - 172.0)
	var outer_h := minf(668.0, vp.y - 66.0) if mcs else (vp.y - 112.0)
	var scroll_outer := Rect2((vp.x - outer_w) * 0.5, (vp.y - outer_h) * 0.5, outer_w, outer_h)
	var box: Rect2
	if mcs:
		box = th.draw_scroll_h(ui, scroll_outer)
	else:
		box = scroll_outer
		th.panel(ui, box, "bg_card", "border_gold", 1.2)
		th.frame(ui, box)

	if awaken_sub == "extreme_pick":
		th.txt(ui, "brush", box.position + Vector2(12, 30), "逆天开窍 · 择定八大十绝体（满盈真元海 1000）", 23, th.c("ink_title"))
		th.btn(ui, hits, "awk_back", Rect2(box.end.x - 102, box.position.y + 4, 92, 32), "返回", false, true, false, 12)
		th.divider(ui, box.position.x + 10, box.end.x - 10, box.position.y + 44)
		var cw := (box.size.x - 36.0) / 2.0
		var bodies: Array = run.ext.physiques.get("bodies", [])
		var row_h := clampf((box.size.y - 110.0) / 4.0, 82.0, 108.0)
		for i in range(bodies.size()):
			var b: Dictionary = bodies[i]
			var bpath := str(b["path"])
			var pcol: Color = run.path_color(bpath)
			var is_cur_ek := EXTREME.get_physique_key(cult) == str(b["key"])
			var cr := Rect2(box.position.x + 10.0 + float(i % 2) * (cw + 16.0), box.position.y + 54.0 + float(int(i / 2)) * row_h, cw, row_h - 8.0)
			if mcs:
				ui.draw_rect(cr, Color(0.97, 0.94, 0.87, 0.82 if is_cur_ek else 0.52), true)
				ui.draw_line(cr.position, Vector2(cr.end.x, cr.position.y), th.c("cinnabar") if is_cur_ek else Color(pcol, 0.55), 1.6 if is_cur_ek else 1.0)
				ui.draw_line(Vector2(cr.position.x, cr.end.y), cr.end, Color(th.c("border_warm"), 0.55), 1.0)
			else:
				th.panel(ui, cr, "bg_card_alt" if is_cur_ek else "bg_sidebar", "accent" if is_cur_ek else "border_warm", 2.0 if is_cur_ek else 1.1)
				ui.draw_rect(Rect2(cr.position.x + 1, cr.position.y + 1, cr.size.x - 2, 3.5), pcol, true)
				if is_cur_ek:
					th.corner_ticks(ui, cr, th.c("border_gold"), 7.0)
			var ip := Rect2(cr.position.x + 10, cr.position.y + (cr.size.y - 58.0) * 0.5, 58, 58)
			if mcs:
				th.draw_jade_slot(ui, ip)
			else:
				ui.draw_rect(ip, th.c("bg_card"), true)
				ui.draw_rect(ip, Color(pcol, 0.78), false, 1.3)
			EXTREME_ART.emblem(ui, paint, str(b["key"]), ip.get_center(), 48.0)
			var tag_s := "%s%s" % [str(b["name"]), " · 人造彩蛋" if bool(b.get("artificial", false)) else ""]
			th.txt(ui, "bold", cr.position + Vector2(78, 24), tag_s, 14, th.c("cinnabar") if is_cur_ek and mcs else th.c("ink_title"))
			var pr_r := Rect2(cr.end.x - 160, cr.position.y + 8, 150, 18)
			th.pill(ui, pr_r, "先天 " + _innate_marks_label(str(b["key"])), pcol, 10)
			th.draw_wrapped(ui, "body", cr.position + Vector2(78, 41), cr.size.x - 88, str(b["desc"]), 10, th.c("ink_primary"), 12.0, 2)
			var extra := str(EXTREME.COMBAT_EXTRAS.get(str(b["key"]), ""))
			th.draw_wrapped(ui, "bold", Vector2(cr.position.x + 78.0, cr.end.y - 8.0),
				cr.size.x - 88, extra, 10, th.readable_accent(pcol), 12.0, 1)
			hits.append({"id": "awk_ext:%s" % str(b["key"]), "rect": cr, "enabled": true})
		th.seal_btn(ui, hits, "awk_ext_random", Rect2(box.position.x + 10, box.end.y - 42, 246, 38), "天命随机择一原生十绝", true, 13)
		return

	if awaken_sub == "path_pick":
		th.txt(ui, "brush", box.position + Vector2(12, 30), "择定开局主修流派（从第 1 波起引导道痕并提高商店本道概率）", 22, th.c("ink_title"))
		th.btn(ui, hits, "awk_back", Rect2(box.end.x - 102, box.position.y + 4, 92, 32), "返回", false, true, false, 12)
		th.divider(ui, box.position.x + 10, box.end.x - 10, box.position.y + 44)
		var all_p: Array = run.all_path_ids()
		var cols := 6
		var pw := (box.size.x - 40.0) / float(cols)
		for i in range(all_p.size()):
			var p := str(all_p[i])
			var pr := Rect2(box.position.x + 10.0 + float(i % cols) * (pw + 4.0), box.position.y + 56.0 + float(int(i / cols)) * 44.0, pw, 36)
			th.btn(ui, hits, "awk_path:%s" % p, pr, run.path_name(p), str(cult.get("main_path", "")) == p, true, false, 12)
		return

	# Main Awakening View (Floating Horizontal Parchment Scroll + Carved Jade Portrait Ring!)
	var awk_form := heroes.current(run.char_def)
	var p_ctr := Vector2(box.position.x + box.size.x * 0.5, box.position.y + (36.0 if mcs else 84.0))
	if mcs:
		heroes.face(ui, run.char_def, awk_form, p_ctr, Vector2(78, 78))
		th.draw_portrait_ring(ui, p_ctr, 114.0)
	else:
		ui.draw_circle(p_ctr, 64.0, Color(th.c("accent").r, th.c("accent").g, th.c("accent").b, 0.10))
		ui.draw_arc(p_ctr, 64.0, 0.0, TAU, 48, Color(th.c("border_gold"), 0.45), 1.3, true)
		var pp_r := Rect2(p_ctr - Vector2(54, 54), Vector2(108, 108))
		th.panel(ui, pp_r, "bg_sidebar", "border_gold", 2.0)
		heroes.face(ui, run.char_def, awk_form, pp_r.get_center(), Vector2(98, 98))

	var g_lbl: String = str(CULT_V2.GRADE_LABELS.get(str(cult.get("grade", "bing")), "丙等"))
	var g_is_ext: bool = EXTREME.is_active_extreme(cult)
	var header := "开窍大典 · %s" % str(run.char_def.get("name", "古月方源"))
	var h_y := box.position.y + (112.0 if mcs else 150.0)
	th.txt_center(ui, "brush", Rect2(box.position.x, h_y, box.size.x, 36), header, 28, th.c("ink_title"))

	var g_badge := Rect2(box.position.x + box.size.x * 0.5 - 134, h_y + 40.0, 268, 24)
	var g_text: String = "%s · 真元海 %.0f / 1000" % [g_lbl if not g_is_ext else str(EXTREME.get_profile(EXTREME.get_physique_key(cult)).get("name", "十绝体")), float(cult.get("zuida_zhenyuan", 440.0))]
	if mcs:
		th.pill(ui, g_badge, g_text, th.c("cinnabar") if g_is_ext else th.c("accent"), 12)
	else:
		th.panel(ui, g_badge, "bg_card_alt", "accent" if g_is_ext else "border_gold", 1.4)
		th.txt_center(ui, "bold", g_badge, g_text, 12, th.c("accent"))

	var sub_txt := "%s · 主修【%s】· 开局可自选主修流派或逆天改换八大十绝体" % [CULT_V2.essence_stage_label(cult), run.path_name(str(cult.get("main_path", "moon")))]
	if g_is_ext:
		var key := EXTREME.get_physique_key(cult)
		var prof := EXTREME.get_profile(key)
		sub_txt = "先天道痕 " + _innate_marks_label(key) + "　·　" + str(prof.get("desc", ""))
		th.txt_center(ui, "bold", Rect2(box.position.x + 24, h_y + 81.0, box.size.x - 48, 16),
			str(EXTREME.COMBAT_EXTRAS.get(key, "")), 11, th.c("cinnabar"))
	th.txt_center(ui, "body", Rect2(box.position.x + 24, h_y + (63.0 if g_is_ext else 70.0), box.size.x - 48, 18),
		sub_txt, 12, th.c("ink_muted"))
	th.divider(ui, box.position.x + 24, box.end.x - 24, h_y + 98.0)

	# 2-Column Info Sections (Airy open Xuan layout in MCS mode, framed cards in dark themes)
	var col_w: float = (box.size.x - 68.0) * 0.5
	var c_y: float = h_y + 110.0
	var c_h: float = 186.0 if mcs else 200.0
	var l_card := Rect2(box.position.x + 24, c_y, col_w, c_h)
	if not mcs:
		th.panel(ui, l_card, "bg_sidebar", "border_warm", 1.5)
		ui.draw_rect(Rect2(l_card.position.x, l_card.position.y, l_card.size.x, 4.0), th.c("accent"), true)
	else:
		ui.draw_line(Vector2(l_card.end.x + 10, l_card.position.y + 8), Vector2(l_card.end.x + 10, l_card.end.y - 8), Color(th.c("border_gold"), 0.38), 1.0)
	th.txt(ui, "brush", l_card.position + Vector2(12, 24), "起手主战蛊与天赋", 17, th.c("ink_title"))
	if not run.weapons.is_empty():
		var w0: Dictionary = run.weapons[0]
		var wd0: Dictionary = run.defs.weapons_by_id.get(str(w0["id"]), {})
		var w_plaque := Rect2(l_card.position.x + 12, l_card.position.y + 38, 62, 62)
		if mcs:
			th.draw_jade_slot(ui, w_plaque)
		else:
			th.panel(ui, w_plaque, "bg_card", "border_gold", 1.3)
		paint.draw_file(ui, str(wd0.get("icon", "")), w_plaque.get_center(), Vector2(42, 42))
		var st0: Dictionary = run.compute_stats()
		var ws0: Dictionary = run.effective_weapon_stats(0, st0)
		th.txt(ui, "bold", l_card.position + Vector2(86, 58), "%s（%s）" % [str(wd0.get("name", "")).split("（")[0], run.path_name(str(wd0.get("path", "")))], 14, th.c("ink_title"))
		th.txt(ui, "body", l_card.position + Vector2(86, 80), "伤 %.0f · 攻速 %.2fs · 射程 %.0f" % [float(ws0["damage"]), float(ws0["cooldown"]), float(ws0["range"])], 12, th.c("accent"))
		th.draw_wrapped(ui, "body", l_card.position + Vector2(12, 118), l_card.size.x - 24, str(wd0.get("description", "")), 11, th.c("ink_primary"), 15.0, 3)
		th.divider(ui, l_card.position.x + 12, l_card.end.x - 12, l_card.end.y - 26, false)
		th.txt(ui, "bold", Vector2(l_card.position.x + 12, l_card.end.y - 8), "初始属性：生命 %.0f · 护甲 %.0f · 移速 %.0f · 元石 %d" % [float(st0.get("max_hp", 20)), float(st0.get("armor", 0)), float(st0.get("move_speed", 210)), run.gold], 11, th.c("accent"))

	var r_card := Rect2(l_card.position.x + col_w + 20, c_y, col_w, c_h)
	if not mcs:
		th.panel(ui, r_card, "bg_sidebar", "border_warm", 1.5)
		ui.draw_rect(Rect2(r_card.position.x, r_card.position.y, r_card.size.x, 4.0), th.c("border_gold"), true)
	th.txt(ui, "brush", r_card.position + Vector2(12, 24), "当前秘境：%s" % str(run.arena.get("name", "")), 17, th.c("ink_title"))
	var g_art := str(run.arena.get("ground_art", ""))
	if g_art != "":
		paint.scene(ui, g_art, Rect2(r_card.position.x + 12, r_card.position.y + 38, r_card.size.x - 24, 78))
		ui.draw_rect(Rect2(r_card.position.x + 12, r_card.position.y + 38, r_card.size.x - 24, 78), th.c("border_gold"), false, 1.3)
	var ar_boss := str(run.arena.get("boss", ""))
	th.txt(ui, "bold", r_card.position + Vector2(12, 134), "镇守首领：%s · 奇遇：%s" % [ar_boss, str(run.arena.get("event_title", ""))], 12, th.c("accent"))
	th.draw_wrapped(ui, "body", r_card.position + Vector2(12, 152), r_card.size.x - 24, str(run.arena.get("event_hint", "")), 11, th.c("ink_muted"), 15.5, 2)

	# Bottom Controls Whisper Line
	var ctl_y := c_y + c_h + 10.0
	if not mcs:
		var ctl_r := Rect2(box.position.x + 24, ctl_y, box.size.x - 48, 30)
		th.panel(ui, ctl_r, "pill_bg", "border_warm", 1.0)
		th.txt_center(ui, "bold", ctl_r, "WASD 走位 · 左键催蛊 · 右键/1-4 杀招 · Q 护体 · 空格/Shift 腾挪 · E 辅蛊 · R 元海潮涌 · T 碎石 · X 越阶 · M 御蛊", 11, th.c("ink_primary"))
	else:
		th.txt_center(ui, "body", Rect2(box.position.x + 24, ctl_y, box.size.x - 48, 22), "WASD 走位 · 左键催蛊 · 右键/1-4 杀招 · Q 护体 · 空格腾挪 · E 辅蛊 · R 元海潮涌 · T 碎石 · X 越阶 · F1 教程", 11, th.c("ink_muted"))

	var b_y := box.end.y - (52.0 if mcs else 62.0)
	if mcs:
		th.tab_btn(ui, hits, "awk_path_menu", Rect2(box.position.x + 24, b_y, 212, 44), "自选开局主修流派", false, true, 13)
		th.tab_btn(ui, hits, "awk_extreme_menu", Rect2(box.position.x + 248, b_y, 232, 44), "逆天开窍 · 择定十绝体", false, true, 13)
		th.seal_btn(ui, hits, "awk_confirm", Rect2(box.end.x - 278, b_y - 2, 254, 48), "踏入仙途 · 第 1 波 [Enter]", true, 15)
	else:
		th.btn(ui, hits, "awk_path_menu", Rect2(box.position.x + 24, b_y, 224, 46), "自选开局主修流派", false, true, false, 14)
		th.btn(ui, hits, "awk_extreme_menu", Rect2(box.position.x + 264, b_y, 252, 46), "逆天开窍 · 择定十绝体", false, true, false, 14)
		th.btn(ui, hits, "awk_confirm", Rect2(box.end.x - 284, b_y, 260, 46), "踏入仙途 · 开战第 1 波 [Enter]", true, true, true, 16)


func _draw_ground_events(ui: CanvasItem, paint, view: Rect2) -> void:
	var is_25d := depth_cam.enabled
	var st: Dictionary = sim.event_state
	if st.has("spring_pos") and bool(st.get("major_active", false)):
		var swp: Vector2 = st["spring_pos"]
		_draw_ground_zone(ui, swp, 68.0, Color("6ce6cd"), 0.18, 2.5)
		var sp_lbl := depth_cam.project(swp, 0.0)
		th.txt_center(ui, "bold", Rect2(sp_lbl.x - 60, sp_lbl.y - 84 * depth_cam.scale_at(swp), 120, 20), "灵泉回血", 12, Color("6ce6cd"))

	for hz in st.get("hazards", []):
		var hwp: Vector2 = hz["pos"]
		var hr: float = float(hz["radius"])
		var hp := depth_cam.project(hwp, 0.0)
		if not view.grow(hr * 1.4 + 8.0).has_point(hp):
			continue
		var hcol := Color("ff6b4a") if str(hz["kind"]) != "thunder_zone" else Color("6ce6cd")
		_draw_ground_zone(ui, hwp, hr, hcol, 0.22, 2.5)

	for site in st.get("sub_sites", []):
		if bool(site.get("done", false)):
			continue
		var swp: Vector2 = site["pos"]
		var sr: float = float(site["radius"])
		var sp := depth_cam.project(swp, 0.0)
		_draw_ground_zone(ui, swp, sr, Color("ffd86b"), 0.18, 2.2)
		var prog := float(site.get("hold", 0.0)) / maxf(0.1, float(site.get("need", 1.0)))
		if prog > 0.01:
			if is_25d:
				var arc_pts := depth_cam.project_ground_arc(swp, sr - 5.0, -PI * 0.5, -PI * 0.5 + TAU * prog, 32)
				ui.draw_polyline(arc_pts, Color("47e09b"), 4.0, true)
			else:
				ui.draw_arc(sp, sr - 5.0, -PI * 0.5, -PI * 0.5 + TAU * prog, 32, Color("47e09b"), 4.0)
		th.txt_center(ui, "bold", Rect2(sp.x - 95, sp.y - sr * depth_cam.scale_at(swp) * depth_cam.slope - 22, 190, 20), str(site["title"]), 12, Color.WHITE)

	# A03: Gutstone display radius matches authoritative pickup check (44.0)
	for gs in st.get("gutstones", []):
		if bool(gs.get("done", false)):
			continue
		var gwp: Vector2 = gs["pos"]
		var gp := depth_cam.project(gwp, 0.0)
		_draw_ground_zone(ui, gwp, GUTSTONE_DRAW_RADIUS, Color("90f5d8"), 0.22, 2.0)
		th.txt_center(ui, "bold", Rect2(gp.x - 50, gp.y - 54 * depth_cam.scale_at(gwp) * depth_cam.slope, 100, 18), "胆识石", 11, Color("c3f7e8"))

	var b: Dictionary = st.get("bounty", {})
	if str(b.get("state", "")) == "active":
		var bkind := str(b.get("kind", ""))
		if bkind == "spirit_array":
			var bwp: Vector2 = b["pos"]
			var br := float(b.get("radius", 88.0))
			var bsp := depth_cam.project(bwp, 0.0)
			_draw_ground_zone(ui, bwp, br, Color("6ce6cd"), 0.16, 2.6)
			var bprog := clampf(float(b.get("hold", 0.0)) / 3.0, 0.0, 1.0)
			if bprog > 0.01:
				if is_25d:
					var barc := depth_cam.project_ground_arc(bwp, br - 6.0, -PI * 0.5, -PI * 0.5 + TAU * bprog, 32)
					ui.draw_polyline(barc, Color("ffd86b"), 4.2, true)
				else:
					ui.draw_arc(bsp, br - 6.0, -PI * 0.5, -PI * 0.5 + TAU * bprog, 32, Color("ffd86b"), 4.2)
			th.txt_center(ui, "bold", Rect2(bsp.x - 86, bsp.y - br * depth_cam.scale_at(bwp) * depth_cam.slope - 22, 172, 20),
				"聚灵阵眼 · %.0fs" % maxf(0.0, ceilf(float(b.get("left", 0.0)))), 12, Color("a6f6e5"))
		elif bkind == "bounty_elite":
			for e in battle_objects.enemies:
				if bool(e.get("bounty", false)):
					var ewp: Vector2 = motion.position(e)
					_draw_ground_zone(ui, ewp, float(e.get("radius", 26.0)) + 14.0, Color("ffd86b"), 0.22, 2.8)
					break

	var sh: Dictionary = st.get("shang_bounty", {})
	if str(sh.get("state", "idle")) in ["available", "active"]:
		var shwp: Vector2 = sh["pos"]
		var shp := depth_cam.project(shwp, 0.0)
		var shr := 195.0 if str(sh["state"]) == "active" else 48.0
		_draw_ground_zone(ui, shwp, shr, Color("ffd86b"), 0.04, 2.5, 64)
		var msg := "踏入擂台报名" if str(sh["state"]) == "available" else "守擂击杀 %d/5 (%.0fs)" % [int(sh["kills"]), float(sh["left"])]
		th.txt_center(ui, "bold", Rect2(shp.x - 90, shp.y - shr * depth_cam.scale_at(shwp) * depth_cam.slope - 22, 180, 20), msg, 13, Color("ffd86b"))

	var field_secondary := 1.0 - _combat_fx_pressure()
	for zh in sim.zone_hazards:
		var zwp: Vector2 = zh["pos"]
		var zp := depth_cam.project(zwp, 0.0)
		var zr := float(zh["radius"])
		var zsc := depth_cam.scale_at(zwp)
		if not view.grow(zr * 1.4 * zsc).has_point(zp):
			continue
		var zt := clampf((float(zh.get("left", 1.0)) + motion.step_lag) / maxf(0.1, float(zh.get("max_dur", 1.0))), 0.0, 1.0)
		var zkind := str(zh.get("kind", ""))
		var zcol: Color = zh.get("color", HUD_AQUA)
		if show_fx and paint.enabled:
			var zpath := "cloud" if zkind == "cloud_slow" else ("flame" if zkind in ["fire", "burn"] else "formation")
			var tick := clampf(float(zh["tick"]) / maxf(0.01, float(zh["interval"])), 0.0, 1.0)
			var gu_id := str(zh.get("source", {}).get("gu_id", ""))
			if GU_ATTACK_ART.draw_field(ui, paint, depth_cam, zwp, zr, zcol, zpath, tick, motion.time,
					minf(zt * 2.0, 0.76), gu_id, field_secondary):
				continue
		_draw_ground_zone(ui, zwp, zr, Color(zcol, 0.54), 0.065, 1.5)

	for ak in sim.active_kms:
		var awp: Vector2 = ak.get("pos", motion.player)
		var ap_ctr := depth_cam.project(awp, 0.0)
		var arad := float(ak.get("radius", 180.0))
		var asc := depth_cam.scale_at(awp)
		var apath := str(ak.get("path", "moon"))
		var atex := str(ak.get("tex", ""))
		if atex == "":
			atex = GU_VFX.resolve_path_ring(apath)
		var a_alpha := clampf(float(ak.get("left", 1.0)) + motion.step_lag, 0.0, 1.0) * 0.78
		if not view.grow(arad * 1.4 * asc).has_point(ap_ctr):
			continue
		var accent: Color = run.path_color(apath)
		if show_fx and paint.enabled and apath not in ["ice", "sword"]:
			var tick := clampf(float(ak.get("tick", 0.0)) / maxf(0.01, float(ak.get("interval", 0.25))), 0.0, 1.0)
			if GU_ATTACK_ART.draw_field(ui, paint, depth_cam, awp, arad, accent, apath, tick, motion.time, a_alpha, "", field_secondary):
				continue
		if not show_fx or not paint.draw_vfx(ui, atex, GU_VFX.SHEET_FRAMES, ap_ctr,
				Vector2(arad * 2.12 * asc, arad * 2.12 * asc * depth_cam.slope),
				Color(1, 1, 1, a_alpha * (0.63 if detail == 2 else 0.46)), motion.time * 1.20):
			_draw_ground_zone(ui, awp, arad, accent, a_alpha * 0.19, 1.8)


func _draw_pickup_item(ui: CanvasItem, paint, pickup: Dictionary, ground: Vector2, scale: float) -> void:
	var kind := str(pickup["kind"])
	var cell := 3
	var size := 26.0
	var fallback := Color("e37055")
	if kind == "gold":
		var value := int(pickup["val"])
		cell = 0 if value <= 1 else (1 if value <= 3 else 2)
		size = 24.0 + cell * 4.0
		fallback = Color("cbe8d5")
	elif kind == "rough":
		var grade := str(pickup.get("stone", {}).get("grade", "mixed"))
		cell = 4 + maxi(0, PICKUP_GRADES.find(grade))
		size = 34.0
		fallback = Color("baa1c7")
	size *= scale

	var age := maxf(0.0, sim.elapsed - float(pickup.get("born_at", -1.0)))
	var first_hop := clampf(age / 0.28, 0.0, 1.0)
	var second_hop := clampf((age - 0.28) / 0.18, 0.0, 1.0)
	var height := (56.0 * first_hop * (1.0 - first_hop) + 16.0 * second_hop * (1.0 - second_hop)) * scale
	var tilt := float(pickup.get("roll", 0.0)) * (0.38 * (1.0 - first_hop) + 0.12)
	if bool(pickup.get("magnet", false)):
		var drift: Vector2 = pickup.get("vel", Vector2.ZERO)
		height = maxf(height, minf(drift.length() * 0.022, 10.0) * scale)
		tilt += clampf(drift.x * 0.0004, -0.22, 0.22)

	var lift := clampf(height / (14.0 * scale), 0.0, 1.0)
	var shade := ground + Vector2(5.0, 2.0) * scale * lift
	paint.draw_region(ui, PICKUP_ATLAS, Rect2(64, 128, 64, 64), shade,
		Vector2.ONE * size * lerpf(1.0, 1.3, lift), Color(0.025, 0.048, 0.05, lerpf(0.83, 0.44, lift)))
	var source := Rect2((cell % 4) * 64, floori(cell / 4.0) * 64, 64, 64)
	var body := ground - Vector2(0.0, size * 0.4375 + height)
	if not paint.draw_region(ui, PICKUP_ATLAS, source, body, Vector2.ONE * size, Color.WHITE, tilt):
		ui.draw_circle(body + Vector2(0.0, size * 0.16), size * 0.23, fallback)


func _draw_wave(ui: CanvasItem, paint, vp: Vector2) -> void:
	if sim == null:
		return
	var shake: Vector2 = motion.shake if show_fx and detail > 0 else Vector2.ZERO
	motion.sync_if_needed(sim)
	depth_cam.begin_frame(vp, sim.arena_rect, motion.player, shake, depth_25d)
	var offset := depth_cam.ground_offset_2d()
	_last_view_size = vp
	_last_draw_offset = offset
	paint.smooth_motion = true
	var view := Rect2(Vector2.ZERO, vp)
	var is_25d := depth_cam.enabled
	var p_world: Vector2 = motion.player
	var pscr := depth_cam.project(p_world, 0.0)
	var p_sc := depth_cam.scale_at(p_world)
	var player_occluded := false
	var occluded_windups: Array = []
	var reduce_bars := battle_enemy_count >= 90
	var aim_world: Vector2 = sim.aim_world_pos if sim.manual_aim_active else Vector2.INF

	if is_25d:
		# Layers z=-4..-1 already drew ground, telegraphs, silhouetted shadows, and lit Y-sorted bodies.
		if not _frame_cache_ready:
			_build_frame_scene_cache(vp)
		player_occluded = _frame_player_occluded
		occluded_windups = _frame_occluded_windups
		if detail > 0:
			paint.fade(ui, Rect2(0, 0, vp.x, 128), Color(0.018, 0.036, 0.045, 0.42), Color.TRANSPARENT)
			paint.fade(ui, Rect2(0, vp.y - 110, vp.x, 110), Color.TRANSPARENT, Color(0.018, 0.032, 0.040, 0.36))
		# Draw sharp unshaded pickups, prop/enemy labels & HP bars, and hero extreme aura on top
		for item in _frame_draw_list:
			if item is BATTLE_ART.VisibleEnemy:
				battle_art.draw_single_enemy_ui(ui, paint, item, depth_cam, reduce_bars, aim_world)
				continue
			match str(item["kind"]):
				"pickup":
					_draw_pickup_item(ui, paint, item["data"], item["sp"], depth_cam.scale_at(item["wp"]))
				"prop":
					var pil: Dictionary = item["data"]
					battle_art.draw_arena_prop_ui(ui, paint, th, pil["pos"], pil, run.arena, depth_cam)
	else:
		# Classic 2D fallback (zero visual change when F7 toggles 2.5D off)
		ui.draw_rect(Rect2(Vector2.ZERO, vp), Color("0d1216"), true)
		var arect := Rect2(sim.arena_rect.position + offset, sim.arena_rect.size)
		var g_art := str(run.arena.get("ground_art", ""))
		if not paint.scene(ui, g_art, arect, Color(0.83, 0.88, 0.88)):
			ui.draw_rect(arect, Color("233431"), true)
		ui.draw_rect(arect.grow(-2), Color("788575"), false, 2.0)
		if detail > 0:
			paint.fade(ui, Rect2(0, 0, vp.x, 142), Color(0.022, 0.043, 0.052, 0.72), Color.TRANSPARENT)
			paint.fade(ui, Rect2(0, vp.y - 125, vp.x, 125), Color.TRANSPARENT, Color(0.022, 0.036, 0.043, 0.68))
		_draw_ground_events(ui, paint, view)
		_draw_physique_aura(ui, paint, p_world)
		battle_art.draw_player_effects(ui, sim, depth_cam, view)
		_draw_ground_transients(ui, paint, view)
		_build_frame_scene_cache(vp)
		battle_art.draw_shadows(ui, paint, sim, view, depth_cam, detail, sim.event_state.get("pillars", []), run.arena)
		battle_art.draw_border_shadows(ui, paint, run.arena_id, sim.arena_rect, view, depth_cam, detail)
		battle_art.draw_enemy_telegraphs(ui, depth_cam, detail, false)
		player_occluded = _frame_player_occluded
		occluded_windups = _frame_occluded_windups
		battle_art.clear_body_centers()
		var atlas_tex: Texture2D = paint._texture(BATTLE_ART.ATLAS + ".png") if paint.enabled else null
		var p_box_2d := Rect2(pscr + Vector2(-18.0 * p_sc, -48.0 * p_sc), Vector2(36.0 * p_sc, 56.0 * p_sc))
		var border_decor_2d: Array = battle_art.border_decor_for(run.arena_id, sim.arena_rect)
		var b_idx_2d := 0
		var b_cnt_2d := border_decor_2d.size()
		for item in _frame_draw_list:
			var item_y_2d: float = item.world.y if item is BATTLE_ART.VisibleEnemy else float(item["y"])
			while b_idx_2d < b_cnt_2d and float((border_decor_2d[b_idx_2d] as Dictionary)["pos"].y) <= item_y_2d:
				battle_art.draw_border_decor_item(ui, paint, border_decor_2d[b_idx_2d], view, depth_cam, detail, p_world, p_box_2d)
				b_idx_2d += 1
			if item is BATTLE_ART.VisibleEnemy:
				battle_art.draw_single_enemy(ui, paint, sim, item, depth_cam, atlas_tex, reduce_bars, aim_world)
				continue
			match str(item["kind"]):
				"prop":
					var pil: Dictionary = item["data"]
					battle_art.draw_arena_prop(ui, paint, th, pil["pos"], pil, run.arena, detail, depth_cam, bool(item["occ"]))
				"ally":
					var a: Dictionary = item["data"]
					var ap: Vector2 = item["sp"]
					_draw_gu_ally(ui, paint, a, ap, 1.0)
				"pickup":
					_draw_pickup_item(ui, paint, item["data"], item["sp"], 1.0)
				"player":
					for gh in sim.dash_ghosts if show_fx and detail > 0 else []:
						var gp := depth_cam.project(gh["pos"], 0.0) + (gh.get("offset", Vector2.ZERO) as Vector2)
						var ghost_alpha := float(gh["max_alpha"]) * clampf((float(gh["life"]) + motion.step_lag) / float(gh["max_life"]), 0.0, 1.0)
						heroes.battle(ui, run.char_def, gp + Vector2(0, 14.0), bool(gh["left"]), str(gh["motion"]),
							Color(0.55, 0.96, 0.92, ghost_alpha), float(gh.get("tilt", 0.0)), 1.0)
					var p_tint := Color.WHITE
					if motion.dash_left > 0.0:
						p_tint = Color(0.82, 1.0, 0.98, 0.90)
					elif sim.invuln_timer > 0.0:
						p_tint.a -= (0.19 + 0.07 * sin(motion.time * 27.0)) * smoothstep(0.0, 0.10, sim.invuln_timer)
					_draw_battle_hero(ui, paint, pscr + Vector2(0, 14.0) + motion.hero_offset(sim), p_tint, 1.0)
		while b_idx_2d < b_cnt_2d:
			battle_art.draw_border_decor_item(ui, paint, border_decor_2d[b_idx_2d], view, depth_cam, detail, p_world, p_box_2d)
			b_idx_2d += 1

	# Pass 5: Elevated / airborne effects, weapons, projectiles, impacts, floats
	var pressure := _combat_fx_pressure()
	_draw_transient_fx(ui, paint, view, depth_cam, pressure)

	var projectiles: Array = battle_objects.projectiles
	var density := smoothstep(12.0, 60.0, float(projectiles.size()))
	var trail_opacity := BATTLE_ART.MOTION.projectile_trail_opacity(projectiles.size()) if detail > 0 else 0.0
	var proj_elev := 36.0 if is_25d else 0.0
	for p in projectiles:
		var pwp: Vector2 = motion.position(p)
		var pp := depth_cam.project(pwp, proj_elev)
		var psc_pr := depth_cam.scale_at(pwp)
		var dsz := float(p.get("size", 72.0)) * psc_pr
		var opacity := 1.0
		if density > 0.0:
			var near_player := 1.0 - smoothstep(38.0, 145.0, pscr.distance_to(pp))
			dsz *= 1.0 - density * (0.27 + 0.34 * near_player)
			opacity -= density * (0.18 + 0.62 * near_player)
		if not view.grow(dsz * 0.6).has_point(pp):
			continue
		var vel: Vector2 = p["vel"]
		var color: Color = p["color"]
		var dir := Vector2(vel.x, vel.y * depth_cam.slope).normalized() if is_25d else vel.normalized()
		if show_fx and paint.enabled and (p["path"] != "sword" or p.get("wopts", {}).has("gu_id")):
			if GU_ATTACK_ART.draw_projectile(ui, paint, p, pp, pwp, depth_cam, proj_elev, dsz, opacity,
					motion.time, trail_opacity * (1.0 - pressure * 0.66)):
				continue
		if not show_fx or not paint.draw_vfx(ui, str(p["tex"]), GU_VFX.SHEET_FRAMES,
				pp, Vector2.ONE * dsz, Color(1, 1, 1, opacity), dir.angle()):
			ui.draw_circle(pp, 5.0 * psc_pr, Color(color, 0.48), true, -1, true)
			ui.draw_circle(pp, 3.0 * psc_pr, color, true, -1, true)

	if show_fx and not sim.fx_impacts.is_empty():
		var impact_detail := maxi(0, detail - int(pressure > 0.72))
		battle_art.draw_impacts(ui, paint, sim.fx_impacts, view, depth_cam, impact_detail)

	var shot_elev := 20.0 if is_25d else 0.0
	for shot in battle_objects.enemy_shots:
		var swp: Vector2 = motion.position(shot)
		var p := depth_cam.project(swp, shot_elev)
		var ssc := depth_cam.scale_at(swp)
		if not view.grow(18.0 * ssc).has_point(p):
			continue
		var velocity: Vector2 = shot["vel"]
		var sdir := Vector2(velocity.x, velocity.y * depth_cam.slope) if is_25d else velocity
		var danger := BATTLE_ART.DANGER
		if not show_fx or not paint.draw_file(ui, "res://art/mod/vfx/vfx_thunder_orb_proj.png",
				p, Vector2(31, 31) * ssc, Color(1.0, 0.49, 0.35), sdir.angle()):
			ui.draw_circle(p, 6.4 * ssc, danger, true, -1, true)
		ui.draw_circle(p, 2.5 * ssc, Color("fff0cc"), true, -1, true)

	# Flanking 6 Weapon Slots (elevated in 2.5D without affecting world aim)
	var gu_elev := 38.0 if is_25d else 0.0
	for i in range(run.weapons.size()):
		var wd: Dictionary = run.defs.weapons_by_id.get(str(run.weapons[i]["id"]), {})
		var wpos: Vector2
		var rot: float
		var flip_y: bool
		var firing := 0.0
		if i < motion.slots.size():
			var gu := motion.slots[i]
			var loc: Vector2 = gu.previous.lerp(gu.origin, motion.alpha)
			wpos = depth_cam.project(p_world + loc, gu_elev)
			rot = lerp_angle(gu.previous_angle, gu.angle, motion.alpha)
			flip_y = gu.left
			firing = lerpf(gu.previous_flash, gu.flash, motion.alpha)
		else:
			wpos = depth_cam.project(sim.weapon_world_pos(i), gu_elev)
			rot = float(sim.weapon_aim_angles[i]) if i < sim.weapon_aim_angles.size() else 0.0
			flip_y = cos(rot) < 0.0
		if flip_y:
			rot += PI
		if show_fx and (sim.ice_blade_ready_slots & (1 << i)) != 0:
			var ready_fraction := 1.0 - (float(sim.weapon_cds[i]) + motion.step_lag) / ARENA_SIM.ICE_BLADE_READY_TIME
			var heading := Vector2.from_angle(float(sim.weapon_aim_angles[i]))
			ICE_BLADE_ART.draw_ready(ui, paint, wpos, heading, p_sc, ready_fraction)
		var accent: Color = run.path_color(str(run.weapons[i].get("path", wd.get("path", "moon"))))
		var size := (34.0 + (6.0 * firing if show_fx else 0.0)) * p_sc
		if not paint.draw_file(ui, str(wd.get("icon", "")), wpos, Vector2.ONE * size, Color.WHITE, rot, flip_y):
			ui.draw_circle(wpos, 5.0 * p_sc, accent, true, -1.0, true)

	# Orbiting Auxiliary Items & Shadow Orbs
	var orbit_items: Array[String] = []
	for oid in run.item_order:
		if oid != "item_ri_shadow_orb_gu":
			orbit_items.append(oid)
			if orbit_items.size() >= (4 if detail == 0 else 8):
				break
	for oi in range(orbit_items.size()):
		var oid: String = orbit_items[oi]
		var it: Dictionary = run.defs.items_by_id.get(oid, {})
		var o_ang: float = -motion.time * 0.95 + TAU * float(oi) / float(maxi(1, orbit_items.size()))
		var a_pos := depth_cam.project(p_world + Vector2(cos(o_ang) * 86.0, sin(o_ang) * 62.0), 18.0 if is_25d else 0.0)
		paint.draw_file(ui, str(it.get("icon", "")), a_pos, Vector2(22, 22) * p_sc, Color(1, 1, 1, 0.85))
	if int(run.items.get("item_ri_shadow_orb_gu", 0)) > 0:
		for oi in range(2):
			var opos := depth_cam.project(p_world + Vector2.RIGHT.rotated(motion.time * 2.5 + PI * float(oi)) * 74.0, 20.0 if is_25d else 0.0)
			paint.draw_file(ui, "res://art/mod/icons/i_item_ri_shadow_orb_gu.png", opos, Vector2(28, 28) * p_sc)

	# Floating combat numbers
	for fl in sim.fx_floats if show_fx else []:
		var fwp: Vector2 = motion.position(fl)
		var float_pos := depth_cam.project(fwp, 26.0 if is_25d else 0.0)
		if not view.grow(24).has_point(float_pos):
			continue
		var col: Color = fl["color"]
		var life_r := clampf((float(fl["left"]) + motion.fx_lag) / maxf(0.01, float(fl.get("max_left", 0.6))), 0.0, 1.0)
		col.a = clampf(life_r * 1.8, 0.0, 1.0)
		var fsize := 22 if bool(fl.get("is_crit", false)) else 15
		var label := str(fl["text"])
		ui.draw_string_outline(th.font("ui_bold"), float_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
			fsize, 2, Color(0.01, 0.03, 0.04, col.a * 0.85))
		th.txt(ui, "ui_bold", float_pos, label, fsize, col)

	paint.smooth_motion = false

	# Pass 6: Occlusion outline overlays & manual aim reticle (never hidden by foreground props)
	battle_art.draw_enemy_shockwaves(ui, battle_objects, depth_cam, view)
	battle_art.draw_enemy_telegraphs(ui, depth_cam, detail, true)
	if player_occluded:
		var p_ring := depth_cam.project_ground_circle(p_world, 22.0, 24)
		ui.draw_polyline(p_ring, Color("94dcb9", 0.85), 2.2, true)
	for ove in occluded_windups:
		var e_ring := depth_cam.project_ground_circle(ove.world, float(ove.enemy["radius"]) + 4.0, 20)
		ui.draw_polyline(e_ring, Color(BATTLE_ART.DANGER, 0.92), 2.4, true)

	if sim.manual_aim_active and sim.aim_world_pos != Vector2.ZERO:
		var ap: Vector2 = wave_outro.aim if wave_outro != null else ui.get_local_mouse_position()
		var rcol := HUD_AQUA
		ui.draw_arc(ap, 14.0, 0.0, TAU, 24, rcol, 1.6)
		ui.draw_line(ap + Vector2(-20, 0), ap + Vector2(-8, 0), rcol, 1.6)
		ui.draw_line(ap + Vector2(8, 0), ap + Vector2(20, 0), rcol, 1.6)
		ui.draw_line(ap + Vector2(0, -20), ap + Vector2(0, -8), rcol, 1.6)
		ui.draw_line(ap + Vector2(0, 8), ap + Vector2(0, 20), rcol, 1.6)

	# 8. Battle HUD and pause overlay
	_draw_battle_hud(ui, paint, vp)


func _draw_ground_zone(ui: CanvasItem, center: Vector2, radius: float, color: Color, fill_a: float, line_w: float, segments: int = 36) -> void:
	if depth_cam.enabled:
		var pts := depth_cam.project_ground_circle(center, radius, segments)
		if fill_a > 0.001:
			ui.draw_colored_polygon(pts, Color(color.r, color.g, color.b, fill_a))
		# Thin dark backing stroke keeps danger edges legible on bright maps (e.g. white_bone).
		ui.draw_polyline(pts, Color(0.03, 0.05, 0.07, 0.68), line_w + 1.8, true)
		ui.draw_polyline(pts, color, line_w, true)
	else:
		var sp := depth_cam.project(center, 0.0)
		if fill_a > 0.001:
			ui.draw_circle(sp, radius, Color(color.r, color.g, color.b, fill_a))
		ui.draw_arc(sp, radius, 0.0, TAU, segments, Color(0.03, 0.05, 0.07, 0.68), line_w + 1.8, true)
		ui.draw_arc(sp, radius, 0.0, TAU, segments, color, line_w, true)


func _innate_marks_label(key: String) -> String:
	var innate: Dictionary = EXTREME.get_profile(key).get("starting_marks", {})
	var labels := PackedStringArray()
	for path: String in innate:
		labels.append("%s %d" % [run.path_name(path), int(innate[path])])
	return " · ".join(labels)


func _draw_battle_hero(ui: CanvasItem, paint, anchor: Vector2, tint: Color, sc: float) -> void:
	var pose := motion.hero_pose(sim)
	var tilt := motion.hero_tilt(sim)
	heroes.battle(ui, run.char_def, anchor, motion.left, pose, tint, tilt, sc)
	if not show_fx or not paint.enabled or not EXTREME.is_active_extreme(run.cult):
		return
	var key := EXTREME.get_physique_key(run.cult)
	var profile := EXTREME.get_profile(key)
	var foot := anchor + Vector2(0.0, 4.0 * sc)
	var pressure := clampf(battle_pressure / 100.0, 0.0, 1.0)
	var vivid := (0.78 + 0.22 * pressure) * tint.a
	EXTREME_ART.body_mark(ui, paint, key, foot, pose, motion.left, tilt, sc,
		run.path_color(str(profile.get("path", ""))), motion.time, vivid)
	var secondary := str(profile.get("secondary_path", ""))
	if not secondary.is_empty():
		EXTREME_ART.body_mark(ui, paint, key, foot, pose, motion.left, tilt, sc,
			run.path_color(secondary), motion.time, vivid, true)


func _draw_physique_aura(ui: CanvasItem, paint, world: Vector2) -> void:
	if not show_fx or not EXTREME.is_active_extreme(run.cult):
		return
	EXTREME_ART.idle(ui, paint, depth_cam, EXTREME.get_physique_key(run.cult), world, motion.time, detail)


func _draw_ground_transients(ui: CanvasItem, paint, view: Rect2) -> void:
	if not show_fx:
		return
	var ring_budget := [14, 36, 72]
	for i in range(maxi(0, sim.fx_rings.size() - int(ring_budget[detail])), sim.fx_rings.size()):
		var ring: Dictionary = sim.fx_rings[i]
		var tex := str(ring.get("tex", ""))
		var physique := tex.begins_with("physique:") and not tex.ends_with(":mark")
		if tex != GU_VFX.ICE_BLADE_SWEEP and not physique:
			continue
		var center: Vector2 = ring["pos"]
		if not view.grow(float(ring["radius"]) * depth_cam.scale_at(center)).has_point(depth_cam.project(center)):
			continue
		var age := 1.0 - clampf((float(ring["left"]) + motion.fx_lag) / float(ring["max_dur"]), 0.0, 1.0)
		if physique:
			EXTREME_ART.effect(ui, paint, depth_cam, ring, age, detail)
		else:
			ICE_BLADE_ART.draw_ground(ui, paint, depth_cam, ring, age)


func _draw_transient_fx(ui: CanvasItem, paint, view: Rect2, cam, pressure: float) -> void:
	var is_cam: bool = cam is Object
	var is_25d: bool = is_cam and bool(cam.enabled)
	if show_fx and paint.enabled:
		for pending in sim.delayed_effects:
			if pending["kind"] == "koi_drop":
				GU_ATTACK_ART.draw_koi_drop(ui, paint, cam, view, pending, motion.step_lag)
	var ring_budget := [14, 36, 72]
	var ring_limit := roundi(lerpf(float(ring_budget[detail]), float(mini(18, int(ring_budget[detail]))), pressure))
	var ring_skip := maxi(0, sim.fx_rings.size() - ring_limit)
	for i in range(sim.fx_rings.size()):
		var ring: Dictionary = sim.fx_rings[i]
		var tex: String = str(ring.get("tex", ""))
		if i < ring_skip and tex not in [GU_VFX.ICE_BLADE_SWEEP, GU_VFX.ICE_BLADE_IMPACT] and ring.get("gu_id") != "weapon_ri_luck_koi":
			continue
		var rwp: Vector2 = ring["pos"]
		var center: Vector2 = cam.project(rwp, 0.0) if is_cam else (rwp + cam)
		var rsc: float = cam.scale_at(rwp) if is_cam else 1.0
		var radius: float = float(ring["radius"]) * rsc
		if not view.grow(radius * 1.28).has_point(center):
			continue
		var life := clampf((float(ring["left"]) + motion.fx_lag) / maxf(0.01, float(ring["max_dur"])), 0.0, 1.0)
		if tex.begins_with("physique:"):
			if show_fx and tex.ends_with(":mark"):
				EXTREME_ART.effect(ui, paint, depth_cam, ring, 1.0 - life, detail)
			continue
		var diameter := radius * 2.0 * lerpf(1.13, 0.54, life * life)
		var color: Color = ring["color"]
		if tex == GU_VFX.ICE_BLADE_SWEEP:
			if show_fx:
				ICE_BLADE_ART.draw_release(ui, paint, cam, ring, 1.0 - life)
				var angle := float(ring.get("angle", 0.0))
				var edge := Vector2.from_angle(angle) * radius * lerpf(0.32, 0.87, 1.0 - life)
				GU_SIGNATURE_ART.draw(ui, paint, str(ring.get("gu_id", "")), center + edge,
					Vector2.ONE * radius * 0.73, life, angle)
			continue
		if tex == GU_VFX.ICE_BLADE_IMPACT:
			if show_fx:
				ICE_BLADE_ART.draw_impact(ui, paint, cam, ring, 1.0 - life, detail)
			continue
		if show_fx and paint.enabled and ring.has("attack_path") and ring["attack_path"] != "sword":
			if GU_ATTACK_ART.draw_pulse(ui, paint, cam, ring, 1.0 - life):
				continue
		var opacity := life * (0.76 if radius < 75.0 else 0.52)
		var ext := Vector2(diameter, diameter * (float(cam.slope) if is_25d else 1.0))
		if detail == 0 or not paint.draw_vfx(ui, tex, GU_VFX.SHEET_FRAMES, center,
				ext, Color(1, 1, 1, opacity), (1.0 - life) * 0.5):
			if is_25d:
				var pts: PackedVector2Array = cam.project_ground_circle(rwp, float(ring["radius"]) * lerpf(1.13, 0.54, life * life), 24)
				ui.draw_colored_polygon(pts, Color(color, opacity * 0.23))
			else:
				ui.draw_circle(center, diameter * 0.5, Color(color, opacity * 0.23))
	for ray in sim.fx_rays:
		var a: Vector2 = cam.project(ray["a"], 16.0 if is_25d else 0.0) if is_cam else ((ray["a"] as Vector2) + cam)
		var b: Vector2 = cam.project(ray["b"], 16.0 if is_25d else 0.0) if is_cam else ((ray["b"] as Vector2) + cam)
		if not Rect2(a, Vector2.ZERO).expand(b).grow(28).intersects(view):
			continue
		var life := clampf((float(ray["left"]) + motion.fx_lag) / maxf(0.01, float(ray["max_left"])), 0.0, 1.0)
		var color: Color = ray["color"]
		var path := str(ray.get("path", ""))
		if show_fx and paint.enabled and path != "sword":
			if GU_ATTACK_ART.draw_ray(ui, paint, a, b, color, 1.0 - life):
				continue
		if not show_fx or not paint.draw_beam(ui, str(ray["tex"]), GU_VFX.SHEET_FRAMES, a, b,
				12.0 + 16.0 * life, Color(1, 1, 1, life * 0.70)):
			BATTLE_ART.draw_path_pips(ui, a, b, 2.6 + life * 1.4, Color(color, life * 0.74))
	battle_art.draw_ten_path_attacks(ui, paint, sim.fx_ten_paths, view, cam, detail, show_fx)
	for slash in sim.fx_slashes:
		var swp: Vector2 = slash["pos"]
		var center: Vector2 = cam.project(swp, 16.0 if is_25d else 0.0) if is_cam else (swp + cam)
		var ssc: float = cam.scale_at(swp) if is_cam else 1.0
		var radius: float = float(slash["radius"]) * ssc
		if not view.grow(radius * 1.25).has_point(center):
			continue
		var dir: Vector2 = slash["dir"]
		var life := clampf((float(slash["left"]) + motion.fx_lag) / maxf(0.01, float(slash["max_left"])), 0.0, 1.0)
		var color: Color = slash["color"]
		if show_fx and paint.enabled and slash.get("path") != "sword":
			if GU_ATTACK_ART.draw_slash(ui, paint, cam, slash, 1.0 - life):
				continue
		var vdir := Vector2(dir.x, dir.y * float(cam.slope)).normalized() if is_25d else dir
		var angle := vdir.angle()
		var reach := radius * lerpf(1.04, 0.62, life)
		var extent := Vector2.ONE * radius * lerpf(1.62, 1.19, life)
		if not show_fx or not paint.draw_vfx(ui, str(slash["tex"]), GU_VFX.SHEET_FRAMES,
				center + vdir * (reach * 0.5), extent, Color(1, 1, 1, life * 0.68), angle):
			for step in [-1, 0, 1]:
				var mark := center + vdir.rotated(float(step) * 0.76) * reach
				ui.draw_circle(mark, 4.0 + life * 3.0, Color(color, life * 0.58))

	if show_fx and paint.enabled:
		_draw_gu_tethers(ui, paint, view, cam)


func _draw_gu_ally(ui: CanvasItem, paint, ally: Dictionary, screen: Vector2, scale_factor: float) -> void:
	var world: Vector2 = ally["pos"]
	var previous: Vector2 = ally.get("_draw_from", world)
	var moved := world - previous
	var sprite := str(ally.get("source", {}).get("gu_id", ""))
	var opacity := clampf(float(ally["left"]) * 4.0, 0.0, 0.92)
	var bob := (0.5 + 0.5 * sin(motion.time * 19.0 + world.x * 0.024)) * scale_factor * 6.0
	if show_fx and paint.enabled and GU_SIGNATURE_ART.draw(ui, paint, sprite, screen - Vector2(0.0, bob),
			Vector2.ONE * scale_factor * 88.0, opacity, 0.0, moved.x < -0.1):
		return
	if not paint.draw_vfx(ui, str(ally.get("icon", "res://art/mod/vfx/vfx_bronze_war_thrall.png")),
			GU_VFX.SHEET_FRAMES, screen, Vector2.ONE * 62.0 * scale_factor, Color(0.82, 1.0, 0.94, 0.85)):
		ui.draw_circle(screen, 10.0 * scale_factor, HUD_AQUA, false, 2.0, true)


func _draw_gu_tethers(ui: CanvasItem, paint, view: Rect2, cam) -> void:
	var pins: Array = sim.tether_pins
	if pins.is_empty():
		return
	var age := clampf(float(pins[0]["tick"]) / 0.45, 0.0, 1.0)
	for i in range(pins.size()):
		var pin: Dictionary = pins[i]
		var at: Vector2 = cam.project(pin["pos"], 10.0) if cam is Object else pin["pos"] + cam
		if view.grow(44.0).has_point(at):
			GU_SIGNATURE_ART.draw(ui, paint, "weapon_ri_formation_pin", at, Vector2.ONE * 48.0,
				clampf(float(pin["left"]) * 4.0, 0.0, 0.92), PI * 0.44)
		if i + 1 >= pins.size():
			continue
		var target: Vector2 = cam.project(pins[i + 1]["pos"], 10.0) if cam is Object else pins[i + 1]["pos"] + cam
		if Rect2(at, Vector2.ZERO).expand(target).grow(24.0).intersects(view):
			GU_ATTACK_ART.draw_ray(ui, paint, at, target, Color("e4c981"), age * 0.83, 0.58)


func _draw_battle_hud(ui: CanvasItem, paint, vp: Vector2) -> void:
	_draw_offscreen_indicators(ui, vp)
	battle_hud.draw_world_status(ui, paint, self, vp)
	battle_hud.draw(ui, paint, self, vp)
	if "paused" in ui and bool(ui.paused):
		_draw_battle_pause(ui, vp)


func _draw_offscreen_indicators(ui: CanvasItem, vp: Vector2) -> void:
	if sim == null or not depth_cam.valid:
		return
	var targets: Array = []
	for e in battle_objects.enemies:
		if bool(e.get("is_boss", false)):
			targets.append({"pos": motion.position(e), "label": "首领", "color": Color("ff726a"), "prio": 0})
			break
	var st: Dictionary = sim.event_state
	var b: Dictionary = st.get("bounty", {})
	if str(b.get("state", "")) == "active":
		var left_s := "%ds" % maxi(0, ceili(float(b.get("left", 0.0))))
		var bname := "富矿" if str(b.get("kind", "")) == "rich_mine" else ("悬赏" if str(b.get("kind", "")) == "bounty_elite" else "阵眼")
		targets.append({"pos": b["pos"], "label": "%s %s" % [bname, left_s], "color": Color("ffd86b"), "prio": 1})
	if st.has("spring_pos") and bool(st.get("major_active", false)):
		targets.append({"pos": st["spring_pos"], "label": "灵泉", "color": Color("6ce6cd"), "prio": 2})
	for site in st.get("sub_sites", []):
		if not bool(site.get("done", false)):
			targets.append({"pos": site["pos"], "label": str(site.get("title", "奇遇")).left(4), "color": Color("7fe8d6"), "prio": 2})
	for gs in st.get("gutstones", []):
		if not bool(gs.get("done", false)):
			targets.append({"pos": gs["pos"], "label": "胆石", "color": Color("90f5d8"), "prio": 2})
			break
	var best_mine_d := INF
	var best_mine_pos := Vector2.ZERO
	for pil in st.get("pillars", []):
		if bool(pil.get("alive", false)) and bool(pil.get("is_mine", false)) and not bool(pil.get("is_rich_mine", false)):
			var d := (pil["pos"] as Vector2).distance_squared_to(motion.player)
			if d < best_mine_d:
				best_mine_d = d
				best_mine_pos = pil["pos"]
	if best_mine_d < INF:
		targets.append({"pos": best_mine_pos, "label": "矿脉", "color": Color("e9bb70"), "prio": 3})

	targets.sort_custom(func(a: Dictionary, b_item: Dictionary) -> bool:
		return int(a["prio"]) < int(b_item["prio"])
	)
	var inner_view := Rect2(Vector2.ZERO, vp).grow(-36.0)
	var safe := Rect2(42.0, 104.0, maxf(120.0, vp.x - 84.0), maxf(120.0, vp.y - 200.0))
	var center := vp * 0.5
	var shown := 0
	for t in targets:
		if shown >= 4:
			break
		var sp := depth_cam.project(t["pos"], 0.0)
		if inner_view.has_point(sp):
			continue
		var dir := (sp - center)
		if dir.length_squared() < 1.0:
			continue
		var sx := ((safe.end.x - center.x) / dir.x) if dir.x > 0.0 else (((safe.position.x - center.x) / dir.x) if dir.x < 0.0 else INF)
		var sy := ((safe.end.y - center.y) / dir.y) if dir.y > 0.0 else (((safe.position.y - center.y) / dir.y) if dir.y < 0.0 else INF)
		var k := minf(sx, sy)
		var tip := center + dir * k
		var ndir := dir.normalized()
		var side := ndir.orthogonal()
		var col: Color = t["color"]
		var tri := PackedVector2Array([tip + ndir * 6.0, tip - ndir * 8.0 + side * 6.5, tip - ndir * 8.0 - side * 6.5])
		ui.draw_colored_polygon(tri, col)
		var tag_pos := tip - ndir * 24.0
		tag_pos.x = clampf(tag_pos.x, safe.position.x + 28.0, safe.end.x - 28.0)
		tag_pos.y = clampf(tag_pos.y, safe.position.y + 12.0, safe.end.y - 12.0)
		var tag := Rect2(tag_pos - Vector2(28.0, 10.0), Vector2(56.0, 20.0))
		ui.draw_rect(tag, Color(0.05, 0.09, 0.09, 0.86))
		ui.draw_rect(tag, Color(col, 0.78), false, 1.2)
		th.txt_center(ui, "ui_bold", tag, str(t["label"]), 11, col)
		shown += 1


func _draw_battle_pause(ui: CanvasItem, vp: Vector2) -> void:
	hits.clear()
	ui.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.015, 0.025, 0.031, 0.64))
	var panel := Rect2((vp - Vector2(376, 326)) * 0.5, Vector2(376, 326))
	th.panel(ui, panel, "bg_card", "border_warm", 1.0)
	th.txt(ui, "brush", panel.position + Vector2(22, 40), "战斗暂停", 25, th.c("ink_title"))
	th.txt(ui, "ui", panel.position + Vector2(22, 65),
		"%s · 第 %d/%d 波" % [str(run.arena.get("name", "")), run.wave, run.max_waves], 12, th.c("ink_muted"))
	var x := panel.position.x + 22
	var y := panel.position.y + 88
	th.quiet_btn(ui, hits, "resume", Rect2(x, y, 332, 40), "继续战斗 [Esc]", false, true, true, 15)
	th.quiet_btn(ui, hits, "open_settings", Rect2(x, y + 48, 160, 35), "设置 [F10]")
	th.quiet_btn(ui, hits, "save", Rect2(x + 172, y + 48, 160, 35), "保存 [F5]")
	th.quiet_btn(ui, hits, "graphics", Rect2(x, y + 87, 160, 35), "画质 %s" % BATTLE_ART.DETAIL_NAMES[detail])
	th.quiet_btn(ui, hits, "toggle_fx", Rect2(x + 172, y + 87, 160, 35), "特效 " + ("开" if show_fx else "关"), show_fx)
	th.quiet_btn(ui, hits, "open_help", Rect2(x, y + 126, 160, 35), "教程 [F1]")
	th.quiet_btn(ui, hits, "hud_auto_stone", Rect2(x + 172, y + 126, 160, 35),
		"自动补元 " + ("开" if bool(run.cult.get("auto_stone", true)) else "关"), bool(run.cult.get("auto_stone", true)))
	ui.draw_rect(Rect2(x, y + 170, 332, 1), th.c("border_warm"))
	th.quiet_btn(ui, hits, "bt_abort", Rect2(x, y + 181, 332, 31), "退回主界面")


func _draw_cultivation_glance(ui: CanvasItem, r: Rect2) -> void:
	var cult: Dictionary = run.cult
	var essence := float(cult.get("zhenyuan", 0.0))
	var capacity := maxf(1.0, float(cult.get("zuida_zhenyuan", 440.0)))
	var purified := CULT_V2.get_purified_essence(cult)
	var progress := clampf(float(cult.get("xiulian_current", 0.0)) / maxf(1.0, float(cult.get("xiulian_target", 340.0))), 0.0, 1.0)
	var natal: Dictionary = run.natal_gu_profile()
	var path := str(cult.get("main_path", ""))
	var path_status := "未定主修"
	var path_detail := ""
	if not path.is_empty():
		var dao := DAO.compute_multiplier_from_marks(run.marks, run.insight, path, cult, run.diverse_path_count())
		path_status = "%s · 道痕 %d · 心印 %d" % [run.path_name(path), int(dao["target_marks"]), int(run.insight.get(path, 0))]
		path_detail = "同道增幅 %.1f%% · 异道相斥 %.1f%%" % [float(dao["same_bonus"]) * 100.0, float(dao["conflict_penalty"]) * 100.0]
	var entries := [
		["空窍境界", run.essence_stage_label(), "%s · 窍壁修为 %.0f%%" % [run.aptitude_label(), progress * 100.0]],
		["元海真元", "%.0f / %.0f" % [essence, capacity], "内含提纯精元 %.0f" % purified if purified > 0.0 else ""],
		["本命蛊", str(natal["name"]), str(natal["detail"])],
		["本道修持", path_status, path_detail],
	]
	var w := (r.size.x - 24.0) * 0.25
	for i in range(entries.size()):
		var entry: Array = entries[i]
		var cell := Rect2(r.position + Vector2(float(i) * (w + 8), 0), Vector2(w, r.size.y))
		th.panel(ui, cell, "bg_card", "border_warm", 1.0)
		th.txt(ui, "bold", cell.position + Vector2(12, 19), str(entry[0]), 12, th.c("ink_muted"))
		th.txt(ui, "bold", cell.position + Vector2(12, 39), str(entry[1]), 15, th.c("ink_title"))
		if not str(entry[2]).is_empty():
			th.txt(ui, "body", cell.position + Vector2(12, 58), str(entry[2]), 11, th.c("ink_muted"))
		if i == 1:
			th.bar(ui, Rect2(cell.position + Vector2(12, cell.size.y - 11), Vector2(w - 24, 4)),
				essence / capacity, run.essence_color())


func _draw_levelup(ui: CanvasItem, paint, vp: Vector2) -> void:
	th.backdrop(ui, vp)
	var mcs: bool = th.is_mcs()
	var box := Rect2(44, 28, vp.x - 88, vp.y - 56) if mcs else Rect2(76, 62, vp.x - 152, vp.y - 124)
	if not mcs:
		th.panel(ui, box, "bg_card", "border_gold", 1.0)
		th.frame(ui, box)
	var st: Dictionary = run.compute_stats()

	if run.pending_levelups > 0:
		th.txt_center(ui, "brush", Rect2(box.position.x, box.position.y + 8, box.size.x, 42), "修行心得 · 择一参悟（尚余 %d 次）" % run.pending_levelups, 30, th.c("ink_title"))
		th.divider(ui, box.position.x + 120, box.end.x - 120, box.position.y + 52)
		var n_ch := maxi(1, run.levelup_choices.size())
		var tcols: Array = run.defs.TIER_COLORS
		if mcs:
			# 4 Staggered Vertical Hanging Scrolls floating gracefully over mountain mist!
			var sw := minf(276.0, (box.size.x - 36.0) / float(n_ch))
			var gap := 12.0
			var total_w := float(n_ch) * sw + float(n_ch - 1) * gap
			var sx0 := box.position.x + (box.size.x - total_w) * 0.5
			for i in range(run.levelup_choices.size()):
				var c: Dictionary = run.levelup_choices[i]
				var stagger := -14.0 if (i == 1 or i == 2) else 4.0
				var sr := Rect2(sx0 + float(i) * (sw + gap), box.position.y + 68.0 + stagger, sw, 412.0)
				var tier_i: int = clampi(int(c.get("tier", 0)), 0, tcols.size() - 1)
				var tcol: Color = tcols[tier_i] if not tcols.is_empty() else th.c("accent")
				var inn := th.draw_scroll_v(ui, sr)
				th.pill(ui, Rect2(inn.position.x + inn.size.x * 0.5 - 32, inn.position.y + 6, 64, 20), ["小悟", "领会", "深悟", "顿悟"][tier_i], tcol, 10)
				th.txt_center(ui, "brush", Rect2(inn.position.x, inn.position.y + 38, inn.size.x, 34), "[%d] %s" % [i + 1, str(c["title"])], 21, th.c("ink_title"))
				var skey: String = str(c.get("stat", ""))
				var cur_val: int = int(st.get(skey, 0))
				var add_val: int = int(c.get("value", 0))
				th.txt_center(ui, "bold", Rect2(inn.position.x, inn.position.y + 84, inn.size.x, 30), run.stat_gain_text(skey, add_val), 18, th.c("cinnabar") if tier_i >= 2 else th.c("accent"))
				th.txt_center(ui, "body", Rect2(inn.position.x, inn.position.y + 120, inn.size.x, 20),
					"%s → %s" % [run.format_stat_value(skey, cur_val), run.format_stat_value(skey, cur_val + add_val)], 11, th.c("ink_muted"))
				th.draw_wrapped(ui, "body", inn.position + Vector2(6, 152), inn.size.x - 12, str(run.STAT_DETAILS.get(skey, "")), 11, th.c("ink_primary"), 15.0, 3)
				th.seal_btn(ui, hits, "lvl_pick:%d" % i, Rect2(inn.position.x + 12, inn.end.y - 46, inn.size.x - 24, 40), "感悟吸收 [%d]" % (i + 1), true, 13)
			# Airy translucent Xuan summary scroll strip at bottom
			var strip_r := Rect2(box.position.x + 20, box.end.y - 216, box.size.x - 40, 206)
			ui.draw_rect(strip_r, Color(0.96, 0.93, 0.86, 0.84), true)
			ui.draw_line(strip_r.position, Vector2(strip_r.end.x, strip_r.position.y), Color(th.c("border_gold"), 0.72), 1.3)
			ui.draw_line(Vector2(strip_r.position.x, strip_r.end.y), strip_r.end, Color(th.c("border_gold"), 0.55), 1.1)
			th.txt(ui, "brush", strip_r.position + Vector2(16, 22), "蛊师本领一览（按 1～4 参悟）", 15, th.c("ink_title"))
			var cols_s := 4
			var sw_s := (strip_r.size.x - 32.0) / float(cols_s)
			for si in range(run.STAT_ORDER.size()):
				var sk: String = run.STAT_ORDER[si]
				var v: int = int(st.get(sk, 0))
				var col_x := strip_r.position.x + 16.0 + float(si % cols_s) * sw_s
				var row_y := strip_r.position.y + 44.0 + float(int(si / cols_s)) * 22.0
				th.txt(ui, "body", Vector2(col_x, row_y), str(run.STAT_NAMES[sk]), 11, th.c("ink_muted"))
				th.txt(ui, "bold", Vector2(col_x + 112, row_y), run.format_stat_value(sk, v, true), 11, th.c("accent") if v > 0 else (Color("b33a2c") if v < 0 else th.c("ink_primary")))
			_draw_cultivation_glance(ui, Rect2(strip_r.position + Vector2(16, 126), Vector2(strip_r.size.x - 32, 72)))
			return
		var cw := (box.size.x - 90.0) / 4.0
		for i in range(run.levelup_choices.size()):
			var c: Dictionary = run.levelup_choices[i]
			var cr := Rect2(box.position.x + 24.0 + float(i) * (cw + 14.0), box.position.y + 84.0, cw, 286.0)
			var tier_i: int = clampi(int(c.get("tier", 0)), 0, tcols.size() - 1)
			var tcol: Color = tcols[tier_i] if not tcols.is_empty() else th.c("accent")
			ui.draw_rect(cr, th.c("bg_card_alt"), true)
			ui.draw_rect(Rect2(cr.position.x, cr.position.y, cr.size.x, 6.0), tcol, true)
			ui.draw_rect(cr, tcol, false, 2.0)

			var badge_r := Rect2(cr.position.x + cr.size.x * 0.5 - 32, cr.position.y + 18, 64, 20)
			ui.draw_rect(badge_r, Color(tcol.r, tcol.g, tcol.b, 0.18), true)
			th.txt_center(ui, "bold", badge_r, ["小悟", "领会", "深悟", "顿悟"][tier_i], 11, tcol.darkened(0.45 if th.is_light() else 0.0))

			th.txt_center(ui, "brush", Rect2(cr.position.x + 8, cr.position.y + 52, cr.size.x - 16, 36), "[%d] %s" % [i + 1, str(c["title"])], 22, th.c("ink_title"))
			var skey: String = str(c.get("stat", ""))
			var cur_val: int = int(st.get(skey, 0))
			var add_val: int = int(c.get("value", 0))
			th.txt_center(ui, "bold", Rect2(cr.position.x + 12, cr.position.y + 112, cr.size.x - 24, 34),
				run.stat_gain_text(skey, add_val), 18, th.c("accent"))
			th.txt_center(ui, "body", Rect2(cr.position.x + 12, cr.position.y + 151, cr.size.x - 24, 22),
				"当前 %s  →  提升后 %s" % [run.format_stat_value(skey, cur_val), run.format_stat_value(skey, cur_val + add_val)],
				12, th.c("ink_muted"))
			th.txt_center(ui, "body", Rect2(cr.position.x + 12, cr.position.y + 184, cr.size.x - 24, 22),
				str(run.STAT_DETAILS.get(skey, "")), 12, th.c("ink_primary"))
			th.btn(ui, hits, "lvl_pick:%d" % i, Rect2(cr.position.x + 20, cr.position.y + 220, cr.size.x - 40, 44), "感悟吸收 [%d]" % (i + 1), true, true, true, 14)

		# Live 16-stat compact strip at bottom so choices are informed
		var strip_r := Rect2(box.position.x + 24, box.position.y + 394, box.size.x - 48, box.size.y - 420)
		th.panel(ui, strip_r, "bg_sidebar", "border_warm", 1.2)
		th.txt(ui, "bold", strip_r.position + Vector2(16, 22), "蛊师本领一览（按 1～4 参悟）", 13, th.c("ink_title"))
		var cols_s := 4
		var sw_s := (strip_r.size.x - 32.0) / float(cols_s)
		for si in range(run.STAT_ORDER.size()):
			var sk: String = run.STAT_ORDER[si]
			var v: int = int(st.get(sk, 0))
			var col_x := strip_r.position.x + 16.0 + float(si % cols_s) * sw_s
			var row_y := strip_r.position.y + 48.0 + float(int(si / cols_s)) * 28.0
			th.txt(ui, "body", Vector2(col_x, row_y), str(run.STAT_NAMES[sk]), 12, th.c("ink_muted"))
			th.txt(ui, "bold", Vector2(col_x + 120, row_y), run.format_stat_value(sk, v, true), 12, th.c("accent") if v > 0 else (Color("d94a4a") if v < 0 else th.c("ink_primary")))
		_draw_cultivation_glance(ui, Rect2(strip_r.position + Vector2(16, 152), Vector2(strip_r.size.x - 32, 82)))

	elif run.insight_pending_levels > 0:
		th.txt_center(ui, "brush", Rect2(box.position.x, box.position.y + 12, box.size.x, 40), "流派机缘 · 择一道参悟（尚余 %d 次）" % run.insight_pending_levels, 28, th.c("ink_title"))
		if mcs:
			var n_i := maxi(1, run.insight_offers.size())
			var sw := 336.0
			var gap := 24.0
			var sx0 := box.position.x + (box.size.x - (float(n_i) * sw + float(n_i - 1) * gap)) * 0.5
			for i in range(run.insight_offers.size()):
				var p := str(run.insight_offers[i])
				var pcol: Color = run.path_color(p)
				var lift := -16.0 if i == 1 else 6.0
				var sr := Rect2(sx0 + float(i) * (sw + gap), box.position.y + 68.0 + lift, sw, 474.0)
				var inn := th.draw_scroll_v(ui, sr)
				var offer: Dictionary = run.preview_level_insight(p)
				var cur_ins := int(offer["current"])
				var next_ins := int(offer["after"])
				var ic_r := Rect2(inn.position.x + inn.size.x * 0.5 - 32, inn.position.y + 4, 64, 64)
				th.draw_jade_slot(ui, ic_r)
				paint.draw_vfx(ui, GU_VFX.resolve_path_proj(p), GU_VFX.SHEET_FRAMES, ic_r.get_center(), Vector2(40, 40))
				th.txt_center(ui, "brush", Rect2(inn.position.x, inn.position.y + 74, inn.size.x, 30), "%s道心印" % run.path_name(p).trim_suffix("道"), 24, th.c("ink_title"))
				th.txt_center(ui, "bold", Rect2(inn.position.x, inn.position.y + 108, inn.size.x, 22), "心印 +%d · 道痕 +%d" % [int(offer["insight_gain"]), int(offer["marks_gain"])], 13, th.readable_accent(pcol))
				th.bar(ui, Rect2(inn.position.x + 8, inn.position.y + 136, inn.size.x - 16, 15), float(next_ins) / 100.0, pcol, "心印 %d → %d" % [cur_ins, next_ins], 10)
				var m_dict: Dictionary = run.defs.paths.get("milestones", {}).get(p, {})
				var next_th := int(offer["milestone"])
				var unlocks := bool(offer["unlocks_milestone"])
				var progress_text := "心印圆满"
				if next_th > 0:
					th.draw_wrapped(ui, "body", inn.position + Vector2(8, 168), inn.size.x - 16,
						"%d 心印质变：%s" % [next_th, str(m_dict.get(str(next_th), m_dict.get(next_th, "")))],
						11, th.c("ink_primary"), 15.0, 4)
					progress_text = "本次开启 %d 心印质变" % next_th if unlocks else "距质变还差 %d 心印" % (next_th - next_ins)
				th.txt_center(ui, "bold", Rect2(inn.position.x, inn.end.y - 72, inn.size.x, 18), progress_text, 11, th.c("cinnabar") if unlocks else th.c("ink_muted"))
				th.seal_btn(ui, hits, "ins_pick:%s" % p, Rect2(inn.position.x + 12, inn.end.y - 46, inn.size.x - 24, 40), "参悟此道", true, 14)
			th.tab_btn(ui, hits, "ins_pick:skip", Rect2(box.position.x + box.size.x * 0.5 - 98, box.end.y - 54, 196, 38), "本次跳过参悟", false, true, 13)
			return
		var cw := (box.size.x - 80.0) / 3.0
		for i in range(run.insight_offers.size()):
			var p := str(run.insight_offers[i])
			var pcol: Color = run.path_color(p)
			var cr := Rect2(box.position.x + 24.0 + float(i) * (cw + 16.0), box.position.y + 84.0, cw, 316.0)
			ui.draw_rect(cr, th.c("bg_card_alt"), true)
			ui.draw_rect(Rect2(cr.position.x, cr.position.y, cr.size.x, 6.0), pcol, true)
			ui.draw_rect(cr, th.c("border_gold"), false, 2.0)
			var offer: Dictionary = run.preview_level_insight(p)
			var cur_ins := int(offer["current"])
			var next_ins := int(offer["after"])
			var ic_r := Rect2(cr.position.x + cr.size.x * 0.5 - 28, cr.position.y + 18, 56, 56)
			ui.draw_rect(ic_r, th.c("bg_card"), true)
			ui.draw_rect(ic_r, pcol, false, 1.4)
			paint.draw_vfx(ui, GU_VFX.resolve_path_proj(p), GU_VFX.SHEET_FRAMES, ic_r.get_center(), Vector2(44, 44))
			th.txt_center(ui, "brush", Rect2(cr.position.x, cr.position.y + 82, cr.size.x, 34), "%s道心印" % run.path_name(p).trim_suffix("道"), 24, th.c("ink_title"))
			th.txt_center(ui, "bold", Rect2(cr.position.x, cr.position.y + 120, cr.size.x, 24),
				"心印 +%d  ·  道痕 +%d" % [int(offer["insight_gain"]), int(offer["marks_gain"])], 14, th.c("accent"))
			th.bar(ui, Rect2(cr.position.x + 24, cr.position.y + 150, cr.size.x - 48, 16), float(next_ins) / 100.0,
				pcol, "心印 %d → %d / 100" % [cur_ins, next_ins], 10)
			var m_dict: Dictionary = run.defs.paths.get("milestones", {}).get(p, {})
			var next_th := int(offer["milestone"])
			var unlocks := bool(offer["unlocks_milestone"])
			var progress_text := "心印圆满"
			if next_th > 0:
				th.draw_wrapped(ui, "body", cr.position + Vector2(20, 184), cr.size.x - 40,
					"%d 心印质变  %s" % [next_th, str(m_dict.get(str(next_th), m_dict.get(next_th, "")))],
					11, th.c("ink_primary"), 16.0, 4)
				progress_text = "本次开启 %d 心印质变" % next_th if unlocks else "距质变还差 %d 心印" % (next_th - next_ins)
			th.txt_center(ui, "bold", Rect2(cr.position.x + 12, cr.position.y + 236, cr.size.x - 24, 18),
				progress_text, 11, th.c("accent") if unlocks else th.c("ink_muted"))
			th.btn(ui, hits, "ins_pick:%s" % p, Rect2(cr.position.x + 24, cr.position.y + 264, cr.size.x - 48, 40), "参悟此道", true, true, true, 14)

		# Active high-insight paths footer
		var f_r := Rect2(box.position.x + 24, box.position.y + 422, box.size.x - 48, 84)
		th.panel(ui, f_r, "bg_sidebar", "border_warm", 1.2)
		th.txt(ui, "bold", f_r.position + Vector2(16, 22), "当前主修与已修流派心印", 12, th.c("ink_title"))
		var px := f_r.position.x + 16.0
		var shown := 0
		for pid in run.all_path_ids():
			var iv := int(run.insight.get(str(pid), 0))
			if iv > 0 and shown < 8:
				var pr := Rect2(px, f_r.position.y + 36, 118, 32)
				th.panel(ui, pr, "bg_card", "accent" if str(pid) == str(run.cult.get("main_path", "")) else "border_warm", 1.3)
				th.txt_center(ui, "bold", pr, "%s %d/100" % [run.path_name(str(pid)), iv], 11, th.c("ink_primary"))
				px += 126.0
				shown += 1
		th.btn(ui, hits, "ins_pick:skip", Rect2(box.position.x + box.size.x * 0.5 - 96, box.position.y + box.size.y - 60, 192, 38), "本次跳过参悟", false, true, false, 13)

	elif run.pending_perk_pick:
		var pb := th.draw_scroll_h(ui, Rect2((vp.x - 1140.0) * 0.5, (vp.y - 580.0) * 0.5, 1140.0, 580.0)) if mcs else box
		th.txt_center(ui, "brush", Rect2(pb.position.x, pb.position.y + 12, pb.size.x, 38), "破转大典 · 自选一项空窍破境天赋", 28, th.c("ink_title"))
		var avail := CULT_V2.available_perk_ids(run.cult)
		var cw := (pb.size.x - 48.0) / 4.0
		for i in range(avail.size()):
			var pid := str(avail[i])
			var pk: Dictionary = CULT_V2.BREAKTHROUGH_PERKS[pid]
			var cr := Rect2(pb.position.x + 12.0 + float(i % 4) * (cw + 8.0), pb.position.y + 62.0 + float(int(i / 4)) * 172.0, cw, 160.0)
			th.panel(ui, cr, "bg_card_alt", "border_gold", 1.4)
			th.txt(ui, "bold", cr.position + Vector2(12, 26), "%d. %s" % [i + 1, str(pk["title"])], 15, th.c("ink_title"))
			th.draw_wrapped(ui, "body", cr.position + Vector2(12, 48), cr.size.x - 24, str(pk["desc"]), 11, th.c("ink_primary"), 16.0, 4)
			th.seal_btn(ui, hits, "perk_pick:%s" % pid, Rect2(cr.position.x + 12, cr.end.y - 42, cr.size.x - 24, 34), "刻入空窍", true, 12)


func _draw_end(ui: CanvasItem, _paint, vp: Vector2) -> void:
	th.backdrop(ui, vp)
	var mcs: bool = th.is_mcs()
	var box: Rect2
	if mcs:
		box = th.draw_scroll_h(ui, Rect2((vp.x - 880.0) * 0.5, (vp.y - 500.0) * 0.5, 880.0, 500.0))
	else:
		box = Rect2((vp.x - 660) * 0.5, (vp.y - 400) * 0.5, 660, 400)
		th.panel(ui, box, "bg_card", "border_gold", 1.2)
		th.frame(ui, box)
	var won := (phase == Phase.VICTORY)
	var result_title := "大功告成 · 傲立于世" if won else "身死道消"
	if not won and sim != null and sim.aperture_ruptured:
		result_title = "空窍崩毁 · 身死道消"
	th.txt_center(ui, "brush", Rect2(box.position.x, box.position.y + 18, box.size.x, 46), result_title, 34, th.c("accent") if won else th.c("cinnabar"))
	th.divider(ui, box.position.x + 32, box.end.x - 32, box.position.y + 72)

	var stats_cards := [
		["镇守战场", str(run.arena.get("name", "")), "%s · 第 %d / %d 波" % [DIFFICULTY.profile(run.difficulty_id)["name"], run.wave, run.max_waves]],
		["空窍境界", CULT_V2.essence_stage_label(run.cult), run.aptitude_label()],
		["沙场战绩", "击杀 %d 敌" % run.kills_total, "持有元石 %d" % run.gold],
		["魂魄底蕴", str(SOUL.get_tier(float(run.soul.get("value", 10.0)))["name"]), "已领悟杀招 %d 式" % run.killer_moves.size()]
	]
	var cw := (box.size.x - 64.0 - 16.0) * 0.5
	for i in range(4):
		var sc: Array = stats_cards[i]
		var sr := Rect2(box.position.x + 32.0 + float(i % 2) * (cw + 16.0), box.position.y + 92.0 + float(int(i / 2)) * 82.0, cw, 70.0)
		th.panel(ui, sr, "bg_sidebar", "border_warm", 1.1)
		th.txt(ui, "body", sr.position + Vector2(14, 19), str(sc[0]), 11, th.c("ink_muted"))
		th.txt(ui, "bold", sr.position + Vector2(14, 41), str(sc[1]), 16, th.c("ink_title"))
		th.txt(ui, "body", sr.position + Vector2(14, 59), str(sc[2]), 11, th.c("accent"))

	var btn_y := box.end.y - 58.0
	th.seal_btn(ui, hits, "restart", Rect2(box.position.x + 32, btn_y, 260, 48), "重整旗鼓", true, 16)
	th.tab_btn(ui, hits, "back_title", Rect2(box.end.x - 292, btn_y, 260, 48), "返回标题", false, true, 15)
