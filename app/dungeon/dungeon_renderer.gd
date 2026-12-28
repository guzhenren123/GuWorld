extends RefCounted

# 南疆问道 · 闯关模式 2.5D 四层渲染器（复用 BattleRenderer 底层管线 + 绘制北侧分支传送门）

const BATTLE_RENDERER = preload("res://app/ui/battle_renderer.gd")
const DUNGEON_SIM = preload("res://rules/dungeon/dungeon_sim.gd")


static func _make_game_adapter(ctrl, brotato):
	return _DungeonGameAdapter.new(ctrl, brotato)


static func prepare_layers(ctrl, brotato, paint, vp: Vector2, ground_node: Node2D,
		telegraph_node: Node2D, shadow_node: Node2D, actors_node: Node2D) -> Dictionary:
	var ds = ctrl.dsim
	if ds == null or ds.sim == null:
		ground_node.visible = false
		telegraph_node.visible = false
		shadow_node.visible = false
		actors_node.visible = false
		return {}
	var adapter = _make_game_adapter(ctrl, brotato)
	var info: Dictionary = BATTLE_RENDERER.prepare_25d_layers(adapter, paint, vp, ground_node, telegraph_node, shadow_node, actors_node)
	ctrl.last_vp = vp
	ctrl._sync_from_adapter(adapter)
	return info


static func draw_telegraphs(ctrl, brotato, ui: CanvasItem, paint, vp: Vector2) -> void:
	var ds = ctrl.dsim
	if ds == null or ds.sim == null or not bool(ctrl.depth_cam.valid):
		return
	var adapter = _make_game_adapter(ctrl, brotato)
	adapter.copy_cache_from(ctrl)
	BATTLE_RENDERER.draw_25d_telegraphs(adapter, ui, paint, vp)

	# 绘制清房后北侧传送门地面光环
	if ds.state.room_cleared and not ds.state.next_portals.is_empty():
		var pulse: float = 0.5 + 0.5 * sin(float(ctrl.motion.time) * 4.4)
		for i in range(ds.state.next_portals.size()):
			var pt: Dictionary = ds.state.next_portals[i]
			var pp: Vector2 = pt["pos"]
			var acc := Color(str(pt.get("accent", "#94dcb9")))
			var is_near: bool = (i == int(ds.near_portal_idx))
			var rad: float = DUNGEON_SIM.PORTAL_COLLISION_RADIUS + (20.0 + pulse * 6.0 if is_near else 12.0)
			var pts: PackedVector2Array = ctrl.depth_cam.project_ground_circle(pp, rad, 32)
			if is_near:
				ui.draw_colored_polygon(pts, Color(acc.r, acc.g, acc.b, 0.22 + pulse * 0.10))
				ui.draw_polyline(pts, Color(acc.r, acc.g, acc.b, 0.96), 3.0, true)
			else:
				ui.draw_colored_polygon(pts, Color(acc.r, acc.g, acc.b, 0.10))
				ui.draw_polyline(pts, Color(acc.r, acc.g, acc.b, 0.58), 1.8, true)


static func draw_shadows(ctrl, brotato, ui: CanvasItem, paint, vp: Vector2) -> void:
	var ds = ctrl.dsim
	if ds == null or ds.sim == null or not bool(ctrl.depth_cam.valid):
		return
	var adapter = _make_game_adapter(ctrl, brotato)
	adapter.copy_cache_from(ctrl)
	BATTLE_RENDERER.draw_25d_shadows(adapter, ui, paint, vp)
	if ds.state.room_cleared and not ds.state.next_portals.is_empty():
		var col := Color(0.02, 0.04, 0.05, 0.36)
		for pt in ds.state.next_portals:
			var pts: PackedVector2Array = ctrl.depth_cam.project_ground_circle((pt["pos"] as Vector2) + Vector2(6.0, 8.0), 86.0, 24)
			ui.draw_colored_polygon(pts, col)


static func draw_actors(ctrl, brotato, ui: CanvasItem, paint, vp: Vector2) -> void:
	var ds = ctrl.dsim
	if ds == null or ds.sim == null or not bool(ctrl.depth_cam.valid):
		return
	# 先画北侧传送门（位于房间北缘 y=210，天然处在绝大多数战斗角色后方）
	if ds.state.room_cleared and not ds.state.next_portals.is_empty():
		_draw_portals(ctrl, brotato, ui, paint)
	var adapter = _make_game_adapter(ctrl, brotato)
	adapter.copy_cache_from(ctrl)
	BATTLE_RENDERER.draw_25d_actors(adapter, ui, paint, vp)


static func _draw_portals(ctrl, brotato, ui: CanvasItem, paint) -> void:
	var ds = ctrl.dsim
	var th = brotato.th
	var depth_cam = ctrl.depth_cam
	for i in range(ds.state.next_portals.size()):
		var pt: Dictionary = ds.state.next_portals[i]
		var wp: Vector2 = pt["pos"]
		var sp: Vector2 = depth_cam.project(wp, 0.0)
		var sc: float = depth_cam.scale_at(wp)
		var dw: float = 218.0 * sc
		var dh: float = 242.0 * sc
		var rect := Rect2(sp.x - dw * 0.5, sp.y - dh + 26.0 * sc, dw, dh)
		var is_near: bool = (i == int(ds.near_portal_idx))
		var acc := Color(str(pt.get("accent", "#94dcb9")))
		var tint := Color(1.0, 1.0, 1.0, 1.0).lerp(acc.lightened(0.25), 0.22 if is_near else 0.12)
		var tex: Texture2D = paint._texture(str(pt["portal_tex"])) if paint.enabled else null
		if tex != null:
			ui.draw_texture_rect(tex, rect, false, tint)
		else:
			ui.draw_rect(rect, Color(acc, 0.55), true)
		var title := str(pt.get("title", "秘境门"))
		var lw: float = maxf(126.0, float(title.length()) * 15.0 + 24.0)
		var lrect := Rect2(sp.x - lw * 0.5, rect.position.y - 26.0 * sc, lw, 24.0)
		ui.draw_rect(lrect, Color(0.05, 0.09, 0.10, 0.90 if is_near else 0.72), true)
		ui.draw_rect(lrect, Color(acc, 0.98 if is_near else 0.58), false, 1.8 if is_near else 1.1)
		th.txt_center(ui, "ui_bold", lrect, title, 12, acc.lightened(0.18) if is_near else Color("efe8da"))


static func draw_overlay(ctrl, brotato, ui: CanvasItem, paint, vp: Vector2) -> void:
	var ds = ctrl.dsim
	if ds == null or ds.sim == null:
		return
	var is_25d: bool = bool(brotato.depth_25d)
	var adapter = _make_game_adapter(ctrl, brotato)
	adapter.copy_cache_from(ctrl)
	if not is_25d:
		var arect := Rect2(ds.sim.arena_rect.position + ctrl.depth_cam.ground_offset_2d(), ds.sim.arena_rect.size)
		var g_art := str(ds.run.arena.get("ground_art", ""))
		if not paint.scene(ui, g_art, arect, Color(0.84, 0.89, 0.88)):
			ui.draw_rect(arect, Color("233431"), true)
		if ds.state.room_cleared and not ds.state.next_portals.is_empty():
			draw_telegraphs(ctrl, brotato, ui, paint, vp)
			_draw_portals(ctrl, brotato, ui, paint)
	var pressure: float = BATTLE_RENDERER.combat_fx_pressure(adapter)
	var view := Rect2(Vector2.ZERO, vp)
	BATTLE_RENDERER._draw_transient_fx(adapter, ui, paint, view, ctrl.depth_cam, pressure)
	var p_world: Vector2 = ctrl.motion.player
	var p_sc: float = ctrl.depth_cam.scale_at(p_world)
	var proj_elev := 36.0 if is_25d else 0.0
	for p in ds.sim.projectiles:
		var pwp: Vector2 = ctrl.motion.position(p)
		var pp: Vector2 = ctrl.depth_cam.project(pwp, proj_elev)
		var psc_pr: float = ctrl.depth_cam.scale_at(pwp)
		var dsz := float(p.get("size", 72.0)) * psc_pr
		if not view.grow(dsz * 0.6).has_point(pp):
			continue
		var vel: Vector2 = p["vel"]
		var color: Color = p["color"]
		var dir := Vector2(vel.x, vel.y * float(ctrl.depth_cam.slope)).normalized() if is_25d else vel.normalized()
		if bool(ctrl.show_fx) and paint.enabled and (str(p.get("path", "")) != "sword" or (p.get("wopts", {}) as Dictionary).has("gu_id")):
			if BATTLE_RENDERER.GU_ATTACK_ART.draw_projectile(ui, paint, p, pp, pwp, ctrl.depth_cam, proj_elev, dsz, 1.0, float(ctrl.motion.time), 0.7):
				continue
		if not bool(ctrl.show_fx) or not paint.draw_vfx(ui, str(p["tex"]), BATTLE_RENDERER.GU_VFX.SHEET_FRAMES, pp, Vector2.ONE * dsz, Color.WHITE, dir.angle()):
			ui.draw_circle(pp, 5.0 * psc_pr, Color(color, 0.48), true, -1, true)
			ui.draw_circle(pp, 3.0 * psc_pr, color, true, -1, true)
	for shot in ds.sim.enemy_shots:
		var swp: Vector2 = ctrl.motion.position(shot)
		var sp: Vector2 = ctrl.depth_cam.project(swp, 20.0 if is_25d else 0.0)
		var ssc: float = ctrl.depth_cam.scale_at(swp)
		if not view.grow(18.0 * ssc).has_point(sp):
			continue
		var velocity: Vector2 = shot["vel"]
		var sdir := Vector2(velocity.x, velocity.y * float(ctrl.depth_cam.slope)) if is_25d else velocity
		if not bool(ctrl.show_fx) or not paint.draw_file(ui, "res://art/mod/vfx/vfx_thunder_orb_proj.png",
				sp, Vector2(31, 31) * ssc, Color(1.0, 0.49, 0.35), sdir.angle()):
			ui.draw_circle(sp, 6.4 * ssc, BATTLE_RENDERER.BATTLE_ART.DANGER, true, -1, true)
		ui.draw_circle(sp, 2.5 * ssc, Color("fff0cc"), true, -1, true)
	# 浮游蛊虫
	var gu_elev := 38.0 if is_25d else 0.0
	for i in range(ds.run.weapons.size()):
		var wd: Dictionary = ds.run.defs.weapons_by_id.get(str(ds.run.weapons[i]["id"]), {})
		var wpos: Vector2 = ctrl.depth_cam.project(ds.sim.weapon_world_pos(i), gu_elev)
		var rot: float = float(ds.sim.weapon_aim_angles[i]) if i < ds.sim.weapon_aim_angles.size() else 0.0
		var flip_y := cos(rot) < 0.0
		if flip_y:
			rot += PI
		if not paint.draw_file(ui, str(wd.get("icon", "")), wpos, Vector2.ONE * 34.0 * p_sc, Color.WHITE, rot, flip_y):
			ui.draw_circle(wpos, 5.0 * p_sc, ds.run.path_color(str(wd.get("path", "moon"))), true, -1.0, true)
	# 伤害飘字
	if bool(ctrl.show_fx) and not ds.sim.fx_floats.is_empty():
		var th = brotato.th
		var start_i := maxi(0, ds.sim.fx_floats.size() - 24)
		for fi in range(start_i, ds.sim.fx_floats.size()):
			var fl: Dictionary = ds.sim.fx_floats[fi]
			var fwp: Vector2 = ctrl.motion.position(fl)
			var float_pos: Vector2 = ctrl.depth_cam.project(fwp, 26.0 if is_25d else 0.0)
			if not view.grow(24.0).has_point(float_pos):
				continue
			var col: Color = fl["color"]
			var life_r := clampf((float(fl["left"]) + float(ctrl.motion.fx_lag)) / maxf(0.01, float(fl.get("max_left", 0.6))), 0.0, 1.0)
			col.a = clampf(life_r * 1.8, 0.0, 1.0)
			var is_crit := bool(fl.get("is_crit", false))
			var fsize := 22 if is_crit else 15
			var label := str(fl["text"])
			ui.draw_string_outline(th.font("ui_bold"), float_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
				fsize, 2, Color(0.01, 0.03, 0.04, col.a * 0.85))
			th.txt(ui, "ui_bold", float_pos, label, fsize, col)
	if not is_25d:
		var pscr: Vector2 = ctrl.depth_cam.project(p_world, 0.0)
		brotato.heroes.battle(ui, ds.run.char_def, pscr + Vector2(0, 14.0), bool(ctrl.motion.left),
			str(ctrl.motion.hero_pose(ds.sim)), Color.WHITE, float(ctrl.motion.hero_tilt(ds.sim)), 1.0)
	ctrl.battle_art.draw_enemy_shockwaves(ui, ds.sim, ctrl.depth_cam, view)
	ctrl.battle_art.draw_enemy_telegraphs(ui, ctrl.depth_cam, int(ctrl.detail), true)


class _DungeonGameAdapter:
	var sim
	var run
	var wave_outro = null
	var battle_objects:
		get:
			return sim
	var battle_enemy_count: int:
		get:
			return sim.enemies.size() if sim != null else 0
	var battle_pressure: float:
		get:
			return float(run.cult.get("yali", 0.0)) if run != null else 0.0
	var th
	var heroes
	var battle_art
	var depth_cam
	var motion
	var detail := 1
	var show_fx := true
	var depth_25d := true
	var mobile_perf_mode := false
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
	var _last_view_size := Vector2.ZERO
	var _last_draw_offset := Vector2.ZERO

	func _init(ctrl, brotato) -> void:
		sim = ctrl.dsim.sim
		run = ctrl.dsim.run
		th = brotato.th
		heroes = brotato.heroes
		battle_art = ctrl.battle_art
		depth_cam = ctrl.depth_cam
		motion = ctrl.motion
		detail = int(ctrl.detail)
		show_fx = bool(ctrl.show_fx)
		depth_25d = bool(brotato.depth_25d)
		mobile_perf_mode = bool(brotato.mobile_perf_mode)

	func copy_cache_from(ctrl) -> void:
		_frame_light_wp = ctrl._frame_light_wp
		_frame_light_h = ctrl._frame_light_h
		_frame_light_e = ctrl._frame_light_e
		_frame_draw_list = ctrl._frame_draw_list
		_frame_scene_objects = ctrl._frame_scene_objects
		_frame_vis_enemies = ctrl._frame_vis_enemies
		_frame_player_occluded = ctrl._frame_player_occluded
		_frame_occluded_windups = ctrl._frame_occluded_windups
		_frame_cache_ready = ctrl._frame_cache_ready
		_scene_item_pool = ctrl._scene_item_pool
