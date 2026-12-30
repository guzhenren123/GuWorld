extends RefCounted

const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const GU_VFX = preload("res://rules/brotato/gu_vfx_atlas.gd")
const ARENA_SIM = preload("res://rules/brotato/arena_sim.gd")
const SCENERY_FX = preload("res://app/ui/scenery_fx.gd")
const BATTLE_ART = preload("res://app/battle_art.gd")
const GU_ATTACK_ART = preload("res://app/gu_attack_art.gd")
const GU_SIGNATURE_ART = preload("res://app/gu_signature_art.gd")
const ICE_BLADE_ART = preload("res://app/ice_blade_art.gd")
const SWORD_ART = preload("res://app/sword_art.gd")
const EXTREME_ART = preload("res://app/extreme_art.gd")

const HUD_AQUA := Color("94dcb9")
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


static func is_mobile_perf(game) -> bool:
	return bool(game.mobile_perf_mode)


static func _cmp_scene_item(a: Dictionary, b: Dictionary) -> bool:
	var ay: float = a["y"]
	var by: float = b["y"]
	if ay == by:
		return int(a["uid"]) < int(b["uid"])
	return ay < by


static func _acquire_scene_item(pool: Array[Dictionary], idx: int) -> Dictionary:
	if idx >= pool.size():
		pool.append({})
	return pool[idx]


static func combat_fx_pressure(game) -> float:
	var sim = game.sim
	var effects: int = sim.fx_rings.size() + sim.fx_rays.size() + sim.fx_slashes.size() + sim.fx_ten_paths.size()
	var crowd := 0.72 * smoothstep(76.0, 144.0, float(game.battle_enemy_count))
	return maxf(crowd, maxf(smoothstep(12.0, 36.0, float(effects)),
		smoothstep(30.0, 78.0, float(game.battle_objects.projectiles.size()))))


static func compute_scene_light(game) -> void:
	var sim = game.sim
	var motion = game.motion
	var p_wp: Vector2 = motion.player
	game._frame_light_wp = p_wp
	game._frame_light_h = 38.0
	game._frame_light_e = 0.0
	if not bool(game.show_fx) or int(game.detail) <= 0 or sim == null:
		return
	var pressure := combat_fx_pressure(game)
	if not sim.active_kms.is_empty():
		var ak: Dictionary = sim.active_kms[0]
		game._frame_light_wp = ak.get("pos", p_wp)
		game._frame_light_h = 30.0
		game._frame_light_e = 1.28 * lerpf(1.0, 0.42, pressure)
	elif not game.battle_objects.projectiles.is_empty():
		var pr: Dictionary = game.battle_objects.projectiles.back()
		game._frame_light_wp = motion.position(pr)
		game._frame_light_h = 36.0
		game._frame_light_e = 1.12 * (1.0 - pressure)
	elif not sim.fx_rings.is_empty():
		var rg: Dictionary = sim.fx_rings[sim.fx_rings.size() - 1]
		game._frame_light_wp = rg.get("pos", p_wp)
		game._frame_light_h = 26.0
		var tex := str(rg.get("tex", ""))
		var restrained_light := tex.begins_with("physique:") or tex in [GU_VFX.ICE_BLADE_SWEEP, GU_VFX.ICE_BLADE_IMPACT]
		game._frame_light_e = (0.42 if restrained_light else 0.86) * (1.0 - pressure)
	else:
		game._frame_light_wp = p_wp + Vector2(18.0, 0.0)
		game._frame_light_h = 40.0
		game._frame_light_e = 0.46


static func prepare_25d_layers(game, paint, vp: Vector2, ground_node: Node2D, telegraph_node: Node2D,
		shadow_node: Node2D, actors_node: Node2D, floor_override := "") -> Dictionary:
	var sim = game.sim
	var run = game.run
	var motion = game.motion
	var depth_cam = game.depth_cam
	var detail: int = int(game.detail)
	if sim == null or not bool(game.depth_25d):
		ground_node.visible = false
		telegraph_node.visible = false
		shadow_node.visible = false
		actors_node.visible = false
		game._frame_cache_ready = false
		return {}
	motion.sync_if_needed(sim)
	var shake: Vector2 = motion.shake if bool(game.show_fx) and detail > 0 else Vector2.ZERO
	depth_cam.begin_frame(vp, sim.arena_rect, motion.player, shake, true)
	game._last_view_size = vp
	game._last_draw_offset = depth_cam.ground_offset_2d()
	compute_scene_light(game)
	build_frame_scene_cache(game, vp)

	var aid := str(run.arena_id)
	var lit_cfg: Dictionary = ARENA_LIGHTING.get(aid, ARENA_LIGHTING["qingmao"])
	var g_art := floor_override if not floor_override.is_empty() else str(run.arena.get("ground_art", ""))
	var tex: Texture2D = paint._texture(g_art) if paint.enabled and not g_art.is_empty() else null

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

	var light_wp: Vector2 = game._frame_light_wp
	var light_h: float = float(game._frame_light_h)
	var light_e: float = float(game._frame_light_e)

	var mobile_fast := is_mobile_perf(game) or detail == 0
	var g_mat := ground_node.material as ShaderMaterial
	if g_mat != null:
		g_mat.set_shader_parameter("use_art", tex != null)
		g_mat.set_shader_parameter("viewport_size", vp)
		g_mat.set_shader_parameter("origin", depth_cam.origin)
		g_mat.set_shader_parameter("focus", depth_cam.focus)
		g_mat.set_shader_parameter("projection", Vector4(depth_cam.zoom, depth_cam.slope, depth_cam.perspective, 0.0))
		g_mat.set_shader_parameter("arena_size", sim.arena_rect.size)
		g_mat.set_shader_parameter("tex_size", tex.get_size() if tex != null else Vector2.ONE)
		g_mat.set_shader_parameter("env_tint", lit_cfg["tint"])
		g_mat.set_shader_parameter("light_world", Vector3(light_wp.x, light_wp.y, light_h))
		g_mat.set_shader_parameter("light_color", lit_cfg["light"])
		g_mat.set_shader_parameter("light_energy", light_e)
		g_mat.set_shader_parameter("mine_pos_0", m0)
		g_mat.set_shader_parameter("mine_pos_1", m1)
		g_mat.set_shader_parameter("time_sec", motion.time)
		g_mat.set_shader_parameter("water_shimmer", float(lit_cfg.get("water", 0.0))
			if game.show_fx and not mobile_fast and tex != null else 0.0)
		g_mat.set_shader_parameter("vignette_strength", float(lit_cfg.get("vignette", 0.56)))
		g_mat.set_shader_parameter("lit", detail > 0)
		g_mat.set_shader_parameter("mobile_fast", mobile_fast)

	var a_mat := actors_node.material as ShaderMaterial
	if a_mat != null:
		a_mat.set_shader_parameter("viewport_size", vp)
		a_mat.set_shader_parameter("light_screen", depth_cam.project(light_wp, light_h))
		a_mat.set_shader_parameter("light_color", lit_cfg["rim"])
		a_mat.set_shader_parameter("haze_color", lit_cfg["haze"])
		a_mat.set_shader_parameter("energy", light_e)
		a_mat.set_shader_parameter("lit", detail > 0)
		a_mat.set_shader_parameter("mobile_fast", mobile_fast)

	var s_mat := shadow_node.material as ShaderMaterial
	if s_mat != null:
		s_mat.set_shader_parameter("mobile_fast", mobile_fast)

	ground_node.visible = true
	telegraph_node.visible = true
	shadow_node.visible = (detail > 0)
	actors_node.visible = true
	return {"tex": tex, "vp": vp}


static func build_frame_scene_cache(game, vp: Vector2) -> void:
	var sim = game.sim
	var run = game.run
	var motion = game.motion
	var depth_cam = game.depth_cam
	var battle_art = game.battle_art
	var view := Rect2(Vector2.ZERO, vp)
	var vis_enemies: Array = battle_art.collect_visible_enemies(sim, view, depth_cam, game.wave_outro)
	game._frame_vis_enemies = vis_enemies
	var pillars_arr: Array = sim.event_state.get("pillars", [])
	var p_world: Vector2 = motion.player
	var pscr: Vector2 = depth_cam.project(p_world, 0.0)
	var p_sc: float = depth_cam.scale_at(p_world)
	var p_box := Rect2(pscr + Vector2(-18.0 * p_sc, -48.0 * p_sc), Vector2(36.0 * p_sc, 56.0 * p_sc))
	var occluded_windups: Array = game._frame_occluded_windups
	var scene_objects: Array[Dictionary] = game._frame_scene_objects
	var pool: Array[Dictionary] = game._scene_item_pool
	var pool_idx := 0
	var draw_list: Array = game._frame_draw_list
	game._frame_player_occluded = false
	occluded_windups.clear()
	scene_objects.clear()

	for pillar in pillars_arr:
		if not bool(pillar.get("alive", false)):
			continue
		var pwp: Vector2 = pillar["pos"]
		var psp: Vector2 = depth_cam.project(pwp, 0.0)
		var psc_p: float = depth_cam.scale_at(pwp)
		if not view.grow(130.0 * psc_p).has_point(psp):
			continue
		var prect: Rect2 = battle_art.prop_screen_rect(pwp, pillar, run.arena, depth_cam)
		var occ := false
		if pwp.y > p_world.y and prect.intersects(p_box):
			occ = true
			game._frame_player_occluded = true
		for ve in vis_enemies:
			if ve.death < 0.0 and float(ve.enemy.get("attack_windup", 0.0)) > 0.0 and pwp.y > ve.world.y:
				var er := Rect2(ve.center + Vector2(-24.0 * ve.scale, -44.0 * ve.scale), Vector2(48.0 * ve.scale, 52.0 * ve.scale))
				if prect.intersects(er):
					occ = true
					occluded_windups.append(ve)
		var p_item := _acquire_scene_item(pool, pool_idx)
		pool_idx += 1
		p_item["kind"] = "prop"
		p_item["y"] = pwp.y
		p_item["uid"] = int(pillar.get("uid", 9000))
		p_item["data"] = pillar
		p_item["occ"] = occ
		scene_objects.append(p_item)

	for a in sim.allies:
		var awp: Vector2 = motion.position(a)
		var asp: Vector2 = depth_cam.project(awp, 0.0)
		if view.grow(52.0 * depth_cam.scale_at(awp)).has_point(asp):
			var a_item := _acquire_scene_item(pool, pool_idx)
			pool_idx += 1
			a_item["kind"] = "ally"
			a_item["y"] = awp.y
			a_item["uid"] = int(a.get("uid", 8000))
			a_item["data"] = a
			a_item["wp"] = awp
			a_item["sp"] = asp
			scene_objects.append(a_item)

	for pickup in game.battle_objects.pickups:
		var kw: Vector2 = motion.position(pickup)
		var kp: Vector2 = depth_cam.project(kw, 0.0)
		if view.grow(52.0 * depth_cam.scale_at(kw)).has_point(kp):
			var k_item := _acquire_scene_item(pool, pool_idx)
			pool_idx += 1
			k_item["kind"] = "pickup"
			k_item["y"] = kw.y
			k_item["uid"] = int(pickup.get("uid", 7000))
			k_item["data"] = pickup
			k_item["wp"] = kw
			k_item["sp"] = kp
			scene_objects.append(k_item)

	var pl_item := _acquire_scene_item(pool, pool_idx)
	pl_item["kind"] = "player"
	pl_item["y"] = p_world.y
	pl_item["uid"] = 0
	scene_objects.append(pl_item)
	scene_objects.sort_custom(_cmp_scene_item)
	draw_list.clear()
	var enemy_index := 0
	var enemy_count := vis_enemies.size()
	for item in scene_objects:
		var item_y: float = item["y"]
		var item_uid: int = item["uid"]
		while enemy_index < enemy_count:
			var enemy: BATTLE_ART.VisibleEnemy = vis_enemies[enemy_index]
			if enemy.world.y > item_y or (enemy.world.y == item_y and enemy.uid > item_uid):
				break
			draw_list.append(enemy)
			enemy_index += 1
		draw_list.append(item)
	while enemy_index < enemy_count:
		draw_list.append(vis_enemies[enemy_index])
		enemy_index += 1
	game._frame_cache_ready = true


static func draw_25d_telegraphs(game, ui: CanvasItem, paint, vp: Vector2) -> void:
	if game.sim == null or not bool(game.depth_cam.valid):
		return
	var view := Rect2(Vector2.ZERO, vp)
	_draw_ground_events(game, ui, paint, view, not ("indoor" in game and bool(game.indoor)))
	_draw_physique_aura(game, ui, paint, game.motion.player)
	game.battle_art.draw_player_effects(ui, game.sim, game.depth_cam, view)
	_draw_ground_transients(game, ui, paint, view)
	game.battle_art.draw_enemy_telegraphs(ui, game.depth_cam, int(game.detail), false)


static func draw_25d_shadows(game, ui: CanvasItem, paint, vp: Vector2) -> void:
	var detail: int = int(game.detail)
	if game.sim == null or not bool(game.depth_cam.valid) or detail <= 0:
		return
	var view := Rect2(Vector2.ZERO, vp)
	var mobile_fast := is_mobile_perf(game) or detail == 0
	var pillars_arr: Array = game.sim.event_state.get("pillars", [])
	if game.run.game_mode != "dungeon":
		game.battle_art.draw_border_shadows(ui, paint, game.run.arena_id, game.sim.arena_rect, view, game.depth_cam, detail, mobile_fast)
	game.battle_art.draw_shadows(ui, paint, game.sim, view, game.depth_cam, detail,
		pillars_arr, game.run.arena, game.heroes, game.run.char_def, game.motion.left, game.motion.hero_pose(game.sim),
		game._frame_light_wp, game._frame_light_e, combat_fx_pressure(game), mobile_fast)


static func draw_25d_actors(game, ui: CanvasItem, paint, _vp: Vector2) -> void:
	var sim = game.sim
	var run = game.run
	var motion = game.motion
	var depth_cam = game.depth_cam
	var battle_art = game.battle_art
	var heroes = game.heroes
	var detail: int = int(game.detail)
	if sim == null or not bool(depth_cam.valid) or not bool(game._frame_cache_ready):
		return
	paint.smooth_motion = true
	battle_art.clear_body_centers()
	var atlas_tex: Texture2D = paint._texture(BATTLE_ART.ATLAS + ".png") if paint.enabled else null
	var p_world: Vector2 = motion.player
	var pscr: Vector2 = depth_cam.project(p_world, 0.0)
	var p_sc: float = depth_cam.scale_at(p_world)
	var view := Rect2(Vector2.ZERO, _vp)
	var p_box := Rect2(pscr + Vector2(-18.0 * p_sc, -48.0 * p_sc), Vector2(36.0 * p_sc, 56.0 * p_sc))
	var border_decor: Array = [] if run.game_mode == "dungeon" else battle_art.border_decor_for(run.arena_id, sim.arena_rect)
	var b_idx := 0
	var b_cnt := border_decor.size()
	for item in game._frame_draw_list:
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
				var asc_a: float = depth_cam.scale_at(item["wp"])
				var ap: Vector2 = item["sp"]
				_draw_gu_ally(game, ui, paint, a, ap, asc_a)
			"player":
				for gh in sim.dash_ghosts if bool(game.show_fx) and detail > 0 else []:
					var gp: Vector2 = depth_cam.project(gh["pos"], 0.0) + (gh.get("offset", Vector2.ZERO) as Vector2) * p_sc
					var ghost_alpha := float(gh["max_alpha"]) * clampf((float(gh["life"]) + float(motion.step_lag)) / float(gh["max_life"]), 0.0, 1.0)
					heroes.battle(ui, run.char_def, gp + Vector2(0, 14.0 * p_sc), bool(gh["left"]), str(gh["motion"]),
						Color(0.55, 0.96, 0.92, ghost_alpha), float(gh.get("tilt", 0.0)), p_sc)
				var p_tint := Color.WHITE
				if float(motion.dash_left) > 0.0:
					p_tint = Color(0.82, 1.0, 0.98, 0.90)
				elif float(sim.invuln_timer) > 0.0:
					p_tint.a -= (0.19 + 0.07 * sin(float(motion.time) * 27.0)) * smoothstep(0.0, 0.10, float(sim.invuln_timer))
				_draw_battle_hero(game, ui, paint, pscr + Vector2(0, 14.0 * p_sc) + (motion.hero_offset(sim) as Vector2) * p_sc, p_tint, p_sc)
	while b_idx < b_cnt:
		battle_art.draw_border_decor_item(ui, paint, border_decor[b_idx], view, depth_cam, detail, p_world, p_box)
		b_idx += 1
	paint.smooth_motion = false


static func camera_center(game, vp: Vector2) -> Vector2:
	var sim = game.sim
	if sim == null:
		return Vector2(1110, 705)
	var motion = game.motion
	motion.sync_if_needed(sim)
	var half := vp * 0.5
	var lo: Vector2 = sim.arena_rect.position + half
	var hi: Vector2 = sim.arena_rect.end - half
	var p_wp: Vector2 = motion.player
	return Vector2(camera_axis(p_wp.x, lo.x, hi.x), camera_axis(p_wp.y, lo.y, hi.y))


static func camera_axis(value: float, lo: float, hi: float) -> float:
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


static func _draw_ground_events(game, ui: CanvasItem, paint, view: Rect2, allow_scenery := true) -> void:
	var sim = game.sim
	var th = game.th
	var run = game.run
	var depth_cam = game.depth_cam
	var motion = game.motion
	var show_fx: bool = bool(game.show_fx)
	var detail: int = int(game.detail)
	var is_25d: bool = bool(depth_cam.enabled)
	var pressure := combat_fx_pressure(game)
	if paint.enabled and allow_scenery:
		SCENERY_FX.draw(game, ui, run.arena_id, pressure)
	var st: Dictionary = sim.event_state
	if st.has("spring_pos") and bool(st.get("major_active", false)):
		var swp: Vector2 = st["spring_pos"]
		_draw_ground_zone(depth_cam, ui, swp, 68.0, Color("6ce6cd"), 0.18, 2.5)
		var sp_lbl: Vector2 = depth_cam.project(swp, 0.0)
		th.txt_center(ui, "bold", Rect2(sp_lbl.x - 60, sp_lbl.y - 84 * float(depth_cam.scale_at(swp)), 120, 20), "灵泉回血", 12, Color("6ce6cd"))

	for hz in st.get("hazards", []):
		var hwp: Vector2 = hz["pos"]
		var hr: float = float(hz["radius"])
		var hp: Vector2 = depth_cam.project(hwp, 0.0)
		if not view.grow(hr * 1.4 + 8.0).has_point(hp):
			continue
		var hcol := Color("ff6b4a") if str(hz["kind"]) != "thunder_zone" else Color("6ce6cd")
		_draw_ground_zone(depth_cam, ui, hwp, hr, hcol, 0.22, 2.5)

	for site in st.get("sub_sites", []):
		if bool(site.get("done", false)):
			continue
		var swp: Vector2 = site["pos"]
		var sr: float = float(site["radius"])
		var sp: Vector2 = depth_cam.project(swp, 0.0)
		_draw_ground_zone(depth_cam, ui, swp, sr, Color("ffd86b"), 0.18, 2.2)
		var prog := float(site.get("hold", 0.0)) / maxf(0.1, float(site.get("need", 1.0)))
		if prog > 0.01:
			if is_25d:
				var arc_pts: PackedVector2Array = depth_cam.project_ground_arc(swp, sr - 5.0, -PI * 0.5, -PI * 0.5 + TAU * prog, 32)
				ui.draw_polyline(arc_pts, Color("47e09b"), 4.0, true)
			else:
				ui.draw_arc(sp, sr - 5.0, -PI * 0.5, -PI * 0.5 + TAU * prog, 32, Color("47e09b"), 4.0)
		th.txt_center(ui, "bold", Rect2(sp.x - 95, sp.y - sr * float(depth_cam.scale_at(swp)) * float(depth_cam.slope) - 22, 190, 20), str(site["title"]), 12, Color.WHITE)

	for gs in st.get("gutstones", []):
		if bool(gs.get("done", false)):
			continue
		var gwp: Vector2 = gs["pos"]
		var gp: Vector2 = depth_cam.project(gwp, 0.0)
		_draw_ground_zone(depth_cam, ui, gwp, GUTSTONE_DRAW_RADIUS, Color("90f5d8"), 0.22, 2.0)
		th.txt_center(ui, "bold", Rect2(gp.x - 50, gp.y - 54 * float(depth_cam.scale_at(gwp)) * float(depth_cam.slope), 100, 18), "胆识石", 11, Color("c3f7e8"))

	var b: Dictionary = st.get("bounty", {})
	if str(b.get("state", "")) == "active":
		var bkind := str(b.get("kind", ""))
		if bkind == "spirit_array":
			var bwp: Vector2 = b["pos"]
			var br := float(b.get("radius", 88.0))
			var bsp: Vector2 = depth_cam.project(bwp, 0.0)
			_draw_ground_zone(depth_cam, ui, bwp, br, Color("6ce6cd"), 0.16, 2.6)
			var bprog := clampf(float(b.get("hold", 0.0)) / 3.0, 0.0, 1.0)
			if bprog > 0.01:
				if is_25d:
					var barc: PackedVector2Array = depth_cam.project_ground_arc(bwp, br - 6.0, -PI * 0.5, -PI * 0.5 + TAU * bprog, 32)
					ui.draw_polyline(barc, Color("ffd86b"), 4.2, true)
				else:
					ui.draw_arc(bsp, br - 6.0, -PI * 0.5, -PI * 0.5 + TAU * bprog, 32, Color("ffd86b"), 4.2)
			th.txt_center(ui, "bold", Rect2(bsp.x - 86, bsp.y - br * float(depth_cam.scale_at(bwp)) * float(depth_cam.slope) - 22, 172, 20),
				"聚灵阵眼 · %.0fs" % maxf(0.0, ceilf(float(b.get("left", 0.0)))), 12, Color("a6f6e5"))
		elif bkind == "bounty_elite":
			for e in game.battle_objects.enemies:
				if bool(e.get("bounty", false)):
					var ewp: Vector2 = motion.position(e)
					_draw_ground_zone(depth_cam, ui, ewp, float(e.get("radius", 26.0)) + 14.0, Color("ffd86b"), 0.22, 2.8)
					break

	var sh: Dictionary = st.get("shang_bounty", {})
	if str(sh.get("state", "idle")) in ["available", "active"]:
		var shwp: Vector2 = sh["pos"]
		var shp: Vector2 = depth_cam.project(shwp, 0.0)
		var shr := 195.0 if str(sh["state"]) == "active" else 48.0
		_draw_ground_zone(depth_cam, ui, shwp, shr, Color("ffd86b"), 0.04, 2.5, 64)
		var msg := "踏入擂台报名" if str(sh["state"]) == "available" else "守擂击杀 %d/5 (%.0fs)" % [int(sh["kills"]), float(sh["left"])]
		th.txt_center(ui, "bold", Rect2(shp.x - 90, shp.y - shr * float(depth_cam.scale_at(shwp)) * float(depth_cam.slope) - 22, 180, 20), msg, 13, Color("ffd86b"))

	var field_secondary := 1.0 - pressure
	for zh in sim.zone_hazards:
		var zwp: Vector2 = zh["pos"]
		var zp: Vector2 = depth_cam.project(zwp, 0.0)
		var zr := float(zh["radius"])
		var zsc: float = depth_cam.scale_at(zwp)
		if not view.grow(zr * 1.4 * zsc).has_point(zp):
			continue
		var zt := clampf((float(zh.get("left", 1.0)) + float(motion.step_lag)) / maxf(0.1, float(zh.get("max_dur", 1.0))), 0.0, 1.0)
		var zkind := str(zh.get("kind", ""))
		var zcol: Color = zh.get("color", HUD_AQUA)
		if show_fx and paint.enabled:
			var zpath := "cloud" if zkind == "cloud_slow" else ("flame" if zkind in ["fire", "burn"] else "formation")
			var tick := clampf(float(zh["tick"]) / maxf(0.01, float(zh["interval"])), 0.0, 1.0)
			var gu_id := str(zh.get("source", {}).get("gu_id", ""))
			if GU_ATTACK_ART.draw_field(ui, paint, depth_cam, zwp, zr, zcol, zpath, tick, float(motion.time),
					minf(zt * 2.0, 0.76), gu_id, field_secondary):
				continue
		_draw_ground_zone(depth_cam, ui, zwp, zr, Color(zcol, 0.54), 0.065, 1.5)

	for ak in sim.active_kms:
		var awp: Vector2 = ak.get("pos", motion.player)
		var ap_ctr: Vector2 = depth_cam.project(awp, 0.0)
		var arad := float(ak.get("radius", 180.0))
		var asc: float = depth_cam.scale_at(awp)
		var apath := str(ak.get("path", "moon"))
		var atex := str(ak.get("tex", ""))
		if atex == "":
			atex = GU_VFX.resolve_path_ring(apath)
		var a_alpha := clampf(float(ak.get("left", 1.0)) + float(motion.step_lag), 0.0, 1.0) * 0.78
		if not view.grow(arad * 1.4 * asc).has_point(ap_ctr):
			continue
		var accent: Color = run.path_color(apath)
		if show_fx and paint.enabled and apath not in ["ice", "sword"]:
			var tick := clampf(float(ak.get("tick", 0.0)) / maxf(0.01, float(ak.get("interval", 0.25))), 0.0, 1.0)
			if GU_ATTACK_ART.draw_field(ui, paint, depth_cam, awp, arad, accent, apath, tick, float(motion.time), a_alpha, "", field_secondary):
				continue
		if not show_fx or not paint.draw_vfx(ui, atex, GU_VFX.SHEET_FRAMES, ap_ctr,
				Vector2(arad * 2.12 * asc, arad * 2.12 * asc * float(depth_cam.slope)),
				Color(1, 1, 1, a_alpha * (0.63 if detail == 2 else 0.46)), float(motion.time) * 1.20):
			_draw_ground_zone(depth_cam, ui, awp, arad, accent, a_alpha * 0.19, 1.8)


static func _draw_pickup_item(sim, ui: CanvasItem, paint, pickup: Dictionary, ground: Vector2, scale: float) -> void:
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

	var age := maxf(0.0, float(sim.elapsed) - float(pickup.get("born_at", -1.0)))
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


static func draw_wave(game, ui: CanvasItem, paint, vp: Vector2, floor_override := "",
		flat_scenery: Callable = Callable()) -> void:
	var sim = game.sim
	if sim == null:
		return
	var run = game.run
	var th = game.th
	var motion = game.motion
	var depth_cam = game.depth_cam
	var battle_art = game.battle_art
	var heroes = game.heroes
	var show_fx: bool = bool(game.show_fx)
	var detail: int = int(game.detail)
	var shake: Vector2 = motion.shake if show_fx and detail > 0 else Vector2.ZERO
	motion.sync_if_needed(sim)
	depth_cam.begin_frame(vp, sim.arena_rect, motion.player, shake, bool(game.depth_25d))
	var offset: Vector2 = depth_cam.ground_offset_2d()
	game._last_view_size = vp
	game._last_draw_offset = offset
	paint.smooth_motion = true
	var view := Rect2(Vector2.ZERO, vp)
	var is_25d: bool = bool(depth_cam.enabled)
	var p_world: Vector2 = motion.player
	var pscr: Vector2 = depth_cam.project(p_world, 0.0)
	var p_sc: float = depth_cam.scale_at(p_world)
	var player_occluded := false
	var occluded_windups: Array = []
	var mobile_perf := is_mobile_perf(game)
	var reduce_bars: bool = int(game.battle_enemy_count) >= (40 if mobile_perf else 90)
	var aim_world: Vector2 = sim.aim_world_pos if bool(sim.manual_aim_active) else Vector2.INF

	if is_25d:
		if not bool(game._frame_cache_ready):
			build_frame_scene_cache(game, vp)
		player_occluded = bool(game._frame_player_occluded)
		occluded_windups = game._frame_occluded_windups
		if detail > 0:
			paint.fade(ui, Rect2(0, 0, vp.x, 128), Color(0.018, 0.036, 0.045, 0.42), Color.TRANSPARENT)
			paint.fade(ui, Rect2(0, vp.y - 110, vp.x, 110), Color.TRANSPARENT, Color(0.018, 0.032, 0.040, 0.36))
		for item in game._frame_draw_list:
			if item is BATTLE_ART.VisibleEnemy:
				battle_art.draw_single_enemy_ui(ui, paint, item, depth_cam, reduce_bars, aim_world)
				continue
			match str(item["kind"]):
				"pickup":
					_draw_pickup_item(sim, ui, paint, item["data"], item["sp"], float(depth_cam.scale_at(item["wp"])))
				"prop":
					var pil: Dictionary = item["data"]
					battle_art.draw_arena_prop_ui(ui, paint, th, pil["pos"], pil, run.arena, depth_cam)
	else:
		ui.draw_rect(Rect2(Vector2.ZERO, vp), Color("0d1216"), true)
		var arect := Rect2(sim.arena_rect.position + offset, sim.arena_rect.size)
		var g_art := floor_override if not floor_override.is_empty() else str(run.arena.get("ground_art", ""))
		if not paint.scene(ui, g_art, arect, Color(0.83, 0.88, 0.88)):
			ui.draw_rect(arect, Color("233431"), true)
		ui.draw_rect(arect.grow(-2), Color("788575"), false, 2.0)
		if detail > 0:
			paint.fade(ui, Rect2(0, 0, vp.x, 142), Color(0.022, 0.043, 0.052, 0.72), Color.TRANSPARENT)
			paint.fade(ui, Rect2(0, vp.y - 125, vp.x, 125), Color.TRANSPARENT, Color(0.022, 0.036, 0.043, 0.68))
		_draw_ground_events(game, ui, paint, view, floor_override.is_empty() and not ("indoor" in game and bool(game.indoor)))
		_draw_physique_aura(game, ui, paint, p_world)
		battle_art.draw_player_effects(ui, sim, depth_cam, view)
		_draw_ground_transients(game, ui, paint, view)
		build_frame_scene_cache(game, vp)
		battle_art.draw_shadows(ui, paint, sim, view, depth_cam, detail, sim.event_state.get("pillars", []), run.arena,
			null, {}, false, "idle", Vector2(-9999.0, -9999.0), 0.0, 0.0, mobile_perf or detail == 0)
		if flat_scenery.is_valid():
			flat_scenery.call()
		if floor_override.is_empty():
			battle_art.draw_border_shadows(ui, paint, run.arena_id, sim.arena_rect, view, depth_cam, detail, mobile_perf or detail == 0)
		battle_art.draw_enemy_telegraphs(ui, depth_cam, detail, false)
		player_occluded = bool(game._frame_player_occluded)
		occluded_windups = game._frame_occluded_windups
		battle_art.clear_body_centers()
		var atlas_tex: Texture2D = paint._texture(BATTLE_ART.ATLAS + ".png") if paint.enabled else null
		var p_box_2d := Rect2(pscr + Vector2(-18.0 * p_sc, -48.0 * p_sc), Vector2(36.0 * p_sc, 56.0 * p_sc))
		var border_decor_2d: Array = [] if not floor_override.is_empty() else battle_art.border_decor_for(run.arena_id, sim.arena_rect)
		var b_idx_2d := 0
		var b_cnt_2d := border_decor_2d.size()
		for item in game._frame_draw_list:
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
					_draw_gu_ally(game, ui, paint, a, ap, 1.0)
				"pickup":
					_draw_pickup_item(sim, ui, paint, item["data"], item["sp"], 1.0)
				"player":
					for gh in sim.dash_ghosts if show_fx and detail > 0 else []:
						var gp: Vector2 = depth_cam.project(gh["pos"], 0.0) + (gh.get("offset", Vector2.ZERO) as Vector2)
						var ghost_alpha := float(gh["max_alpha"]) * clampf((float(gh["life"]) + float(motion.step_lag)) / float(gh["max_life"]), 0.0, 1.0)
						heroes.battle(ui, run.char_def, gp + Vector2(0, 14.0), bool(gh["left"]), str(gh["motion"]),
							Color(0.55, 0.96, 0.92, ghost_alpha), float(gh.get("tilt", 0.0)), 1.0)
					var p_tint := Color.WHITE
					if float(motion.dash_left) > 0.0:
						p_tint = Color(0.82, 1.0, 0.98, 0.90)
					elif float(sim.invuln_timer) > 0.0:
						p_tint.a -= (0.19 + 0.07 * sin(float(motion.time) * 27.0)) * smoothstep(0.0, 0.10, float(sim.invuln_timer))
					_draw_battle_hero(game, ui, paint, pscr + Vector2(0, 14.0) + (motion.hero_offset(sim) as Vector2), p_tint, 1.0)
		while b_idx_2d < b_cnt_2d:
			battle_art.draw_border_decor_item(ui, paint, border_decor_2d[b_idx_2d], view, depth_cam, detail, p_world, p_box_2d)
			b_idx_2d += 1

	var pressure := combat_fx_pressure(game)
	_draw_transient_fx(game, ui, paint, view, depth_cam, pressure)

	var projectiles: Array = game.battle_objects.projectiles
	var density := smoothstep(12.0, 60.0, float(projectiles.size()))
	var trail_opacity: float = BATTLE_ART.MOTION.projectile_trail_opacity(projectiles.size()) if detail > 0 else 0.0
	var proj_elev := 36.0 if is_25d else 0.0
	for p in projectiles:
		var pwp: Vector2 = motion.position(p)
		var pp: Vector2 = depth_cam.project(pwp, proj_elev)
		var psc_pr: float = depth_cam.scale_at(pwp)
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
		var dir := Vector2(vel.x, vel.y * float(depth_cam.slope)).normalized() if is_25d else vel.normalized()
		if p.get("wopts", {}).get("gu_id") == SWORD_ART.SWORDS.SWORD:
			SWORD_ART.draw_volley(ui, pp, dir, dsz, run, opacity, trail_opacity if show_fx else 0.0)
			continue
		if show_fx and paint.enabled and (p["path"] != "sword" or p.get("wopts", {}).has("gu_id")):
			if GU_ATTACK_ART.draw_projectile(ui, paint, p, pp, pwp, depth_cam, proj_elev, dsz, opacity,
					float(motion.time), trail_opacity * (1.0 - pressure * 0.66)):
				continue
		if not show_fx or not paint.draw_vfx(ui, str(p["tex"]), GU_VFX.SHEET_FRAMES,
				pp, Vector2.ONE * dsz, Color(1, 1, 1, opacity), dir.angle()):
			ui.draw_circle(pp, 5.0 * psc_pr, Color(color, 0.48), true, -1, true)
			ui.draw_circle(pp, 3.0 * psc_pr, color, true, -1, true)

	if show_fx and not sim.fx_impacts.is_empty():
		var impact_detail := maxi(0, detail - int(pressure > 0.72))
		battle_art.draw_impacts(ui, paint, sim.fx_impacts, view, depth_cam, impact_detail)

	var shot_elev := 20.0 if is_25d else 0.0
	for shot in game.battle_objects.enemy_shots:
		var swp: Vector2 = motion.position(shot)
		var p: Vector2 = depth_cam.project(swp, shot_elev)
		var ssc: float = depth_cam.scale_at(swp)
		if not view.grow(18.0 * ssc).has_point(p):
			continue
		var velocity: Vector2 = shot["vel"]
		var sdir := Vector2(velocity.x, velocity.y * float(depth_cam.slope)) if is_25d else velocity
		var danger: Color = BATTLE_ART.DANGER
		if not show_fx or not paint.draw_file(ui, "res://art/mod/vfx/vfx_thunder_orb_proj.png",
				p, Vector2(31, 31) * ssc, Color(1.0, 0.49, 0.35), sdir.angle()):
			ui.draw_circle(p, 6.4 * ssc, danger, true, -1, true)
		ui.draw_circle(p, 2.5 * ssc, Color("fff0cc"), true, -1, true)

	var gu_elev := 38.0 if is_25d else 0.0
	for i in range(run.weapons.size()):
		var wd: Dictionary = run.defs.weapons_by_id.get(str(run.weapons[i]["id"]), {})
		if run.weapons[i].id == SWORD_ART.SWORDS.FLYING:
			continue # This slot's swords are drawn at their actual orbit / flight positions.
		var wpos: Vector2
		var rot: float
		var flip_y: bool
		var firing := 0.0
		if i < motion.slots.size():
			var gu = motion.slots[i]
			var loc: Vector2 = (gu.previous as Vector2).lerp(gu.origin, float(motion.alpha))
			wpos = depth_cam.project(p_world + loc, gu_elev)
			rot = lerp_angle(float(gu.previous_angle), float(gu.angle), float(motion.alpha))
			flip_y = bool(gu.left)
			firing = lerpf(float(gu.previous_flash), float(gu.flash), float(motion.alpha))
		else:
			wpos = depth_cam.project(sim.weapon_world_pos(i), gu_elev)
			rot = float(sim.weapon_aim_angles[i]) if i < sim.weapon_aim_angles.size() else 0.0
			flip_y = cos(rot) < 0.0
		if flip_y:
			rot += PI
		if show_fx and (int(sim.ice_blade_ready_slots) & (1 << i)) != 0:
			var ready_fraction := 1.0 - (float(sim.weapon_cds[i]) + float(motion.step_lag)) / ARENA_SIM.ICE_BLADE_READY_TIME
			var heading := Vector2.from_angle(float(sim.weapon_aim_angles[i]))
			ICE_BLADE_ART.draw_ready(ui, paint, wpos, heading, p_sc, ready_fraction)
		var accent: Color = run.path_color(str(run.weapons[i].get("path", wd.get("path", "moon"))))
		var size := (34.0 + (6.0 * firing if show_fx else 0.0)) * p_sc
		if not paint.draw_file(ui, str(wd.get("icon", "")), wpos, Vector2.ONE * size, Color.WHITE, rot, flip_y):
			ui.draw_circle(wpos, 5.0 * p_sc, accent, true, -1.0, true)

	var orbit_items: Array[String] = []
	for oid in run.item_order:
		if oid != "item_ri_shadow_orb_gu":
			orbit_items.append(oid)
			if orbit_items.size() >= (4 if detail == 0 else 8):
				break
	for oi in range(orbit_items.size()):
		var oid: String = orbit_items[oi]
		var it: Dictionary = run.defs.items_by_id.get(oid, {})
		var o_ang: float = -float(motion.time) * 0.95 + TAU * float(oi) / float(maxi(1, orbit_items.size()))
		var a_pos: Vector2 = depth_cam.project(p_world + Vector2(cos(o_ang) * 86.0, sin(o_ang) * 62.0), 18.0 if is_25d else 0.0)
		paint.draw_file(ui, str(it.get("icon", "")), a_pos, Vector2(22, 22) * p_sc, Color(1, 1, 1, 0.85))
	if int(run.items.get("item_ri_shadow_orb_gu", 0)) > 0:
		for oi in range(2):
			var opos: Vector2 = depth_cam.project(p_world + Vector2.RIGHT.rotated(float(motion.time) * 2.5 + PI * float(oi)) * 74.0, 20.0 if is_25d else 0.0)
			paint.draw_file(ui, "res://art/mod/icons/i_item_ri_shadow_orb_gu.png", opos, Vector2(28, 28) * p_sc)

	if show_fx and not sim.fx_floats.is_empty():
		var float_limit: int = 18 if mobile_perf else sim.fx_floats.size()
		var float_start := maxi(0, sim.fx_floats.size() - float_limit)
		for fi in range(float_start, sim.fx_floats.size()):
			var fl: Dictionary = sim.fx_floats[fi]
			var fwp: Vector2 = motion.position(fl)
			var float_pos: Vector2 = depth_cam.project(fwp, 26.0 if is_25d else 0.0)
			if not view.grow(24).has_point(float_pos):
				continue
			var col: Color = fl["color"]
			var life_r := clampf((float(fl["left"]) + float(motion.fx_lag)) / maxf(0.01, float(fl.get("max_left", 0.6))), 0.0, 1.0)
			col.a = clampf(life_r * 1.8, 0.0, 1.0)
			var is_crit := bool(fl.get("is_crit", false))
			var fsize := 22 if is_crit else 15
			var label := str(fl["text"])
			if not mobile_perf or is_crit:
				ui.draw_string_outline(th.font("ui_bold"), float_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
					fsize, 2, Color(0.01, 0.03, 0.04, col.a * 0.85))
			th.txt(ui, "ui_bold", float_pos, label, fsize, col)

	paint.smooth_motion = false

	battle_art.draw_enemy_shockwaves(ui, game.battle_objects, depth_cam, view)
	battle_art.draw_enemy_telegraphs(ui, depth_cam, detail, true)
	if player_occluded:
		var p_ring: PackedVector2Array = depth_cam.project_ground_circle(p_world, 22.0, 24)
		ui.draw_polyline(p_ring, Color("94dcb9", 0.85), 2.2, true)
	for ove in occluded_windups:
		var e_ring: PackedVector2Array = depth_cam.project_ground_circle(ove.world, float(ove.enemy["radius"]) + 4.0, 20)
		ui.draw_polyline(e_ring, Color(BATTLE_ART.DANGER, 0.92), 2.4, true)

	if bool(sim.manual_aim_active) and (sim.aim_world_pos as Vector2) != Vector2.ZERO:
		var ap: Vector2 = game.wave_outro.aim if game.wave_outro != null else ui.get_local_mouse_position()
		var rcol := HUD_AQUA
		ui.draw_arc(ap, 14.0, 0.0, TAU, 24, rcol, 1.6, true)
		ui.draw_line(ap + Vector2(-20, 0), ap + Vector2(-8, 0), rcol, 1.6, true)
		ui.draw_line(ap + Vector2(8, 0), ap + Vector2(20, 0), rcol, 1.6, true)
		ui.draw_line(ap + Vector2(0, -20), ap + Vector2(0, -8), rcol, 1.6, true)
		ui.draw_line(ap + Vector2(0, 8), ap + Vector2(0, 20), rcol, 1.6, true)

	_draw_offscreen_indicators(game, ui, vp)
	game.battle_hud.draw_world_status(ui, paint, game, vp)
	if floor_override.is_empty():
		_draw_battle_hud(game, ui, paint, vp)


static func _draw_ground_zone(depth_cam, ui: CanvasItem, center: Vector2, radius: float, color: Color, fill_a: float, line_w: float, segments: int = 36) -> void:
	if bool(depth_cam.enabled):
		var pts: PackedVector2Array = depth_cam.project_ground_circle(center, radius, segments)
		if fill_a > 0.001:
			ui.draw_colored_polygon(pts, Color(color.r, color.g, color.b, fill_a))
		ui.draw_polyline(pts, Color(0.03, 0.05, 0.07, 0.68), line_w + 1.8, true)
		ui.draw_polyline(pts, color, line_w, true)
	else:
		var sp: Vector2 = depth_cam.project(center, 0.0)
		if fill_a > 0.001:
			ui.draw_circle(sp, radius, Color(color.r, color.g, color.b, fill_a))
		ui.draw_arc(sp, radius, 0.0, TAU, segments, Color(0.03, 0.05, 0.07, 0.68), line_w + 1.8, true)
		ui.draw_arc(sp, radius, 0.0, TAU, segments, color, line_w, true)


static func _draw_battle_hero(game, ui: CanvasItem, paint, anchor: Vector2, tint: Color, sc: float) -> void:
	var sim = game.sim
	var run = game.run
	var motion = game.motion
	var pose: String = str(motion.hero_pose(sim))
	var tilt: float = float(motion.hero_tilt(sim))
	game.heroes.battle(ui, run.char_def, anchor, bool(motion.left), pose, tint, tilt, sc)
	if not bool(game.show_fx) or not paint.enabled or not EXTREME.is_active_extreme(run.cult):
		return
	var key := EXTREME.get_physique_key(run.cult)
	var profile := EXTREME.get_profile(key)
	var foot := anchor + Vector2(0.0, 4.0 * sc)
	var pressure := clampf(float(game.battle_pressure) / 100.0, 0.0, 1.0)
	var vivid := (0.78 + 0.22 * pressure) * tint.a
	EXTREME_ART.body_mark(ui, paint, key, foot, pose, bool(motion.left), tilt, sc,
		run.path_color(str(profile.get("path", ""))), float(motion.time), vivid)
	var secondary := str(profile.get("secondary_path", ""))
	if not secondary.is_empty():
		EXTREME_ART.body_mark(ui, paint, key, foot, pose, bool(motion.left), tilt, sc,
			run.path_color(secondary), float(motion.time), vivid, true)


static func _draw_physique_aura(game, ui: CanvasItem, paint, world: Vector2) -> void:
	if not bool(game.show_fx) or not EXTREME.is_active_extreme(game.run.cult):
		return
	EXTREME_ART.idle(ui, paint, game.depth_cam, EXTREME.get_physique_key(game.run.cult), world, float(game.motion.time), int(game.detail))


static func _draw_ground_transients(game, ui: CanvasItem, paint, view: Rect2) -> void:
	if not bool(game.show_fx):
		return
	var sim = game.sim
	var depth_cam = game.depth_cam
	var motion = game.motion
	var detail: int = int(game.detail)
	var ring_budget := [14, 36, 72]
	for i in range(maxi(0, sim.fx_rings.size() - int(ring_budget[detail])), sim.fx_rings.size()):
		var ring: Dictionary = sim.fx_rings[i]
		var tex := str(ring.get("tex", ""))
		var physique := tex.begins_with("physique:") and not tex.ends_with(":mark")
		if tex != GU_VFX.ICE_BLADE_SWEEP and not physique:
			continue
		var center: Vector2 = ring["pos"]
		if not view.grow(float(ring["radius"]) * float(depth_cam.scale_at(center))).has_point(depth_cam.project(center)):
			continue
		var age := 1.0 - clampf((float(ring["left"]) + float(motion.fx_lag)) / float(ring["max_dur"]), 0.0, 1.0)
		if physique:
			EXTREME_ART.effect(ui, paint, depth_cam, ring, age, detail)
		else:
			ICE_BLADE_ART.draw_ground(ui, paint, depth_cam, ring, age)


static func _draw_transient_fx(game, ui: CanvasItem, paint, view: Rect2, cam, pressure: float) -> void:
	var sim = game.sim
	var motion = game.motion
	var depth_cam = game.depth_cam
	var show_fx: bool = bool(game.show_fx)
	var detail: int = int(game.detail)
	var is_cam: bool = cam is Object
	var is_25d: bool = is_cam and bool(cam.enabled)
	if show_fx and paint.enabled:
		for pending in sim.delayed_effects:
			if pending["kind"] == "koi_drop":
				GU_ATTACK_ART.draw_koi_drop(ui, paint, cam, view, pending, float(motion.step_lag))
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
		var life := clampf((float(ring["left"]) + float(motion.fx_lag)) / maxf(0.01, float(ring["max_dur"])), 0.0, 1.0)
		if tex.begins_with("physique:"):
			if show_fx and tex.ends_with(":mark"):
				EXTREME_ART.effect(ui, paint, depth_cam, ring, 1.0 - life, detail)
			continue
		var diameter := radius * 2.0 * lerpf(1.13, 0.54, life * life)
		var color: Color = ring["color"]
		if is_cam and ring.get("gu_id") == SWORD_ART.SWORDS.BLADE:
			SWORD_ART.draw_cut(ui, cam, ring, life, true)
			continue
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
		var life := clampf((float(ray["left"]) + float(motion.fx_lag)) / maxf(0.01, float(ray["max_left"])), 0.0, 1.0)
		var color: Color = ray["color"]
		var path := str(ray.get("path", ""))
		if show_fx and paint.enabled and path != "sword":
			if GU_ATTACK_ART.draw_ray(ui, paint, a, b, color, 1.0 - life):
				continue
		if not show_fx or not paint.draw_beam(ui, str(ray["tex"]), GU_VFX.SHEET_FRAMES, a, b,
				12.0 + 16.0 * life, Color(1, 1, 1, life * 0.70)):
			BATTLE_ART.draw_path_pips(ui, a, b, 2.6 + life * 1.4, Color(color, life * 0.74))
	game.battle_art.draw_ten_path_attacks(ui, paint, sim.fx_ten_paths, view, cam, detail, show_fx)
	for slash in sim.fx_slashes:
		var swp: Vector2 = slash["pos"]
		var center: Vector2 = cam.project(swp, 16.0 if is_25d else 0.0) if is_cam else (swp + cam)
		var ssc: float = cam.scale_at(swp) if is_cam else 1.0
		var radius: float = float(slash["radius"]) * ssc
		if not view.grow(radius * 1.25).has_point(center):
			continue
		var dir: Vector2 = slash["dir"]
		var life := clampf((float(slash["left"]) + float(motion.fx_lag)) / maxf(0.01, float(slash["max_left"])), 0.0, 1.0)
		var color: Color = slash["color"]
		if is_cam and slash.get("gu_id") == SWORD_ART.SWORDS.SWORD:
			SWORD_ART.draw_cut(ui, cam, slash, life, false)
			continue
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
		_draw_gu_tethers(game, ui, paint, view, cam)
	if is_cam:
		SWORD_ART.draw_flights(game, ui, cam)


static func _draw_gu_ally(game, ui: CanvasItem, paint, ally: Dictionary, screen: Vector2, scale_factor: float) -> void:
	var world: Vector2 = ally["pos"]
	var previous: Vector2 = ally.get("_draw_from", world)
	var moved := world - previous
	var sprite := str(ally.get("source", {}).get("gu_id", ""))
	var opacity := clampf(float(ally["left"]) * 4.0, 0.0, 0.92)
	var bob := (0.5 + 0.5 * sin(float(game.motion.time) * 19.0 + world.x * 0.024)) * scale_factor * 6.0
	if bool(game.show_fx) and paint.enabled and GU_SIGNATURE_ART.draw(ui, paint, sprite, screen - Vector2(0.0, bob),
			Vector2.ONE * scale_factor * 88.0, opacity, 0.0, moved.x < -0.1):
		return
	if not paint.draw_vfx(ui, str(ally.get("icon", "res://art/mod/vfx/vfx_bronze_war_thrall.png")),
			GU_VFX.SHEET_FRAMES, screen, Vector2.ONE * 62.0 * scale_factor, Color(0.82, 1.0, 0.94, 0.85)):
		ui.draw_circle(screen, 10.0 * scale_factor, HUD_AQUA, false, 2.0, true)


static func _draw_gu_tethers(game, ui: CanvasItem, paint, view: Rect2, cam) -> void:
	var pins: Array = game.sim.tether_pins
	if pins.is_empty():
		return
	var age := clampf(float(pins[0]["tick"]) / 0.45, 0.0, 1.0)
	for i in range(pins.size()):
		var pin: Dictionary = pins[i]
		var at: Vector2 = cam.project(pin["pos"], 10.0) if cam is Object else (pin["pos"] as Vector2) + cam
		if view.grow(44.0).has_point(at):
			GU_SIGNATURE_ART.draw(ui, paint, "weapon_ri_formation_pin", at, Vector2.ONE * 48.0,
				clampf(float(pin["left"]) * 4.0, 0.0, 0.92), PI * 0.44)
		if i + 1 >= pins.size():
			continue
		var target: Vector2 = cam.project(pins[i + 1]["pos"], 10.0) if cam is Object else (pins[i + 1]["pos"] as Vector2) + cam
		if Rect2(at, Vector2.ZERO).expand(target).grow(24.0).intersects(view):
			GU_ATTACK_ART.draw_ray(ui, paint, at, target, Color("e4c981"), age * 0.83, 0.58)


static func _draw_battle_hud(game, ui: CanvasItem, paint, vp: Vector2) -> void:
	game.battle_hud.draw(ui, paint, game, vp)
	if bool(game.touch_ui_active) and "touch_controls" in ui and ui.touch_controls != null and not ("paused" in ui and bool(ui.paused)):
		var rim: Color = game.th.c("accent").lerp(Color("f3d7a1"), 0.46)
		ui.touch_controls.draw(ui, game.th, vp, Color(rim, 0.80), bool(game.guigu_mode))
	if "paused" in ui and bool(ui.paused):
		_draw_battle_pause(game, ui, vp)


static func _draw_offscreen_indicators(game, ui: CanvasItem, vp: Vector2) -> void:
	var sim = game.sim
	var depth_cam = game.depth_cam
	var motion = game.motion
	var th = game.th
	if sim == null or not bool(depth_cam.valid):
		return
	var targets: Array = []
	for e in game.battle_objects.enemies:
		if bool(e.get("is_boss", false)):
			targets.append({"pos": motion.position(e), "label": "首领", "color": Color("ff726a"), "prio": 0})
			break
	var st: Dictionary = sim.event_state
	var b: Dictionary = st.get("bounty", {})
	var wild: Dictionary = st.get("wild_gu", {})
	for gu in wild.get("fleeing", []):
		targets.append({"pos": gu.pos, "label": game.defs.weapons_by_id[gu.id].name, "color": Color("ffe3a1"), "prio": 0})
	if int(wild.get("host", -1)) >= 0:
		for e in game.battle_objects.enemies:
			if e.uid == wild.host and not e.is_boss:
				targets.append({"pos": motion.position(e), "label": "持蛊", "color": Color("ffe3a1"), "prio": 1})
				break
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
	var p_wp: Vector2 = motion.player
	for pil in st.get("pillars", []):
		if bool(pil.get("alive", false)) and bool(pil.get("is_mine", false)) and not bool(pil.get("is_rich_mine", false)):
			var d := (pil["pos"] as Vector2).distance_squared_to(p_wp)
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
		var sp: Vector2 = depth_cam.project(t["pos"], 0.0)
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


static func _draw_battle_pause(game, ui: CanvasItem, vp: Vector2) -> void:
	var th = game.th
	var run = game.run
	var hits: Array = game.hits
	hits.clear()
	var subtitle := "%s    ·    第 %d / %d 波" % [run.arena.name, run.wave, run.max_waves]
	var body: Rect2 = th.pause_panel(ui, vp, 498, run.arena.id, "战斗暂停", subtitle)
	var x := body.position.x
	var y := body.position.y
	var w := (body.size.x - 12) * 0.5
	var auto := bool(run.cult.get("auto_stone", true))
	th.seal_btn(ui, hits, "resume", Rect2(x, y, body.size.x, 50), "继续战斗  [Esc]", true, 18)
	th.tab_btn(ui, hits, "open_settings", Rect2(x, y + 66, w, 39), "设置  [F10]", false, true, 15)
	th.tab_btn(ui, hits, "save", Rect2(x + w + 12, y + 66, w, 39), "保存  [F5]", false, true, 15)
	th.tab_btn(ui, hits, "graphics", Rect2(x, y + 115, w, 39), "画质 · %s" % BATTLE_ART.DETAIL_NAMES[game.detail], false, true, 15)
	th.tab_btn(ui, hits, "toggle_fx", Rect2(x + w + 12, y + 115, w, 39), "特效 · " + ("开" if game.show_fx else "关"), game.show_fx, true, 15)
	th.tab_btn(ui, hits, "open_help", Rect2(x, y + 164, w, 39), "教程  [F1]", false, true, 15)
	th.tab_btn(ui, hits, "hud_auto_stone", Rect2(x + w + 12, y + 164, w, 39), "自动补元 · " + ("开" if auto else "关"), auto, true, 15)
	var book_actions := ["shop_stats", "exp_inventory", "exp_cultivation", "exp_killer"]
	var book_labels := ["属性 [P]", "背包 [I]", "修炼 [U]", "杀招 [K]"]
	var bw4 := (body.size.x - 24.0) * 0.25
	for i in book_actions.size():
		th.tab_btn(ui, hits, book_actions[i], Rect2(x + i * (bw4 + 8.0), y + 213, bw4, 38), book_labels[i], false, true, 13)
	th.divider(ui, x, body.end.x, y + 269, false)
	th.quiet_btn(ui, hits, "bt_abort", Rect2(x, y + 282, body.size.x, 44), "退回主界面", false, true, false, 15)
