extends RefCounted

# 青茅备战大厅 2.5D 四层渲染器（与秘境守擂渲染完全独立，仅复用底层相机与弹道特效静态函数）

const SCENERY_FX = preload("res://app/ui/scenery_fx.gd")
const HUB_SIM = preload("res://rules/hub/hub_sim.gd")
const GU_VFX = preload("res://rules/brotato/gu_vfx_atlas.gd")
const GU_ATTACK_ART = preload("res://app/gu_attack_art.gd")
const BATTLE_ART = preload("res://app/battle_art.gd")
const BATTLE_RENDERER = preload("res://app/ui/battle_renderer.gd")
const SWORD_ART = preload("res://app/sword_art.gd")

const HUB_LIGHTING := {
	"tint": Vector3(0.95, 0.96, 0.94),
	"light": Vector3(0.92, 1.06, 0.88),
	"rim": Vector3(0.62, 1.02, 0.96),
	"haze": Vector3(0.24, 0.36, 0.38),
	"water": 0.0,
	"vignette": 0.42,
}


static func _cmp_item(a: Dictionary, b: Dictionary) -> bool:
	var ay: float = float(a["y"])
	var by: float = float(b["y"])
	if ay == by:
		return int(a["uid"]) < int(b["uid"])
	return ay < by


static func begin_frame(ctrl, vp: Vector2, depth_25d: bool) -> void:
	var sim = ctrl.hub_sim.sim
	var motion = ctrl.motion
	motion.sync_if_needed(sim)
	var shake: Vector2 = motion.shake if bool(ctrl.show_fx) and int(ctrl.detail) > 0 else Vector2.ZERO
	if depth_25d:
		ctrl.depth_cam.begin_frame(vp, sim.arena_rect, motion.player, shake, true)
		# A wider view fits the two northern gates and the side stalls at the entry point.
		# The same camera instance drives the ground, objects and inverse aim.
		ctrl.depth_cam.zoom = 0.91
		ctrl.depth_cam.slope = 0.78
		ctrl.depth_cam.perspective = 0.00022
		ctrl.depth_cam.focus = (motion.player as Vector2).clamp(Vector2(715, 478), Vector2(1205, 620))
	else:
		ctrl.depth_cam.begin_frame(vp, sim.arena_rect, motion.player, Vector2.ZERO, false, 0.80)
	ctrl.last_vp = vp


static func prepare_layers(ctrl, paint, vp: Vector2, ground_node: Node2D, telegraph_node: Node2D,
		shadow_node: Node2D, actors_node: Node2D, depth_25d: bool) -> Dictionary:
	var hs = ctrl.hub_sim
	var sim = hs.sim
	var motion = ctrl.motion
	var depth_cam = ctrl.depth_cam
	if sim == null or not depth_25d:
		ground_node.visible = false
		telegraph_node.visible = false
		shadow_node.visible = false
		actors_node.visible = false
		return {}
	begin_frame(ctrl, vp, true)

	var tex: Texture2D = paint._texture(HUB_SIM.HUB_GROUND_TEX) if paint.enabled else null
	var light_wp: Vector2 = motion.player
	var mobile_fast := bool(ctrl.mobile_perf_mode) or int(ctrl.detail) == 0

	var g_mat := ground_node.material as ShaderMaterial
	if g_mat != null:
		g_mat.set_shader_parameter("use_art", tex != null)
		g_mat.set_shader_parameter("viewport_size", vp)
		g_mat.set_shader_parameter("origin", depth_cam.origin)
		g_mat.set_shader_parameter("focus", depth_cam.focus)
		g_mat.set_shader_parameter("projection", Vector4(depth_cam.zoom, depth_cam.slope, depth_cam.perspective, 0.0))
		g_mat.set_shader_parameter("arena_size", sim.arena_rect.size)
		g_mat.set_shader_parameter("tex_size", tex.get_size() if tex != null else Vector2.ONE)
		g_mat.set_shader_parameter("env_tint", HUB_LIGHTING["tint"])
		g_mat.set_shader_parameter("light_world", Vector3(light_wp.x, light_wp.y, 44.0))
		g_mat.set_shader_parameter("light_color", HUB_LIGHTING["light"])
		g_mat.set_shader_parameter("light_energy", 0.42 if int(ctrl.detail) > 0 else 0.0)
		g_mat.set_shader_parameter("mine_pos_0", Vector2(-9999.0, -9999.0))
		g_mat.set_shader_parameter("mine_pos_1", Vector2(-9999.0, -9999.0))
		g_mat.set_shader_parameter("time_sec", motion.time)
		g_mat.set_shader_parameter("water_shimmer", 0.0)
		g_mat.set_shader_parameter("vignette_strength", float(HUB_LIGHTING["vignette"]))
		g_mat.set_shader_parameter("lit", int(ctrl.detail) > 0)
		g_mat.set_shader_parameter("mobile_fast", mobile_fast)

	var a_mat := actors_node.material as ShaderMaterial
	if a_mat != null:
		a_mat.set_shader_parameter("viewport_size", vp)
		a_mat.set_shader_parameter("light_screen", depth_cam.project(light_wp, 44.0))
		a_mat.set_shader_parameter("light_color", HUB_LIGHTING["rim"])
		a_mat.set_shader_parameter("haze_color", HUB_LIGHTING["haze"])
		a_mat.set_shader_parameter("energy", 0.34 if int(ctrl.detail) > 0 else 0.0)
		a_mat.set_shader_parameter("lit", int(ctrl.detail) > 0)
		a_mat.set_shader_parameter("mobile_fast", mobile_fast)

	var s_mat := shadow_node.material as ShaderMaterial
	if s_mat != null:
		s_mat.set_shader_parameter("mobile_fast", mobile_fast)

	ground_node.visible = true
	telegraph_node.visible = true
	shadow_node.visible = (int(ctrl.detail) > 0)
	actors_node.visible = true
	return {"tex": tex, "vp": vp}


static func draw_telegraphs(ctrl, ui: CanvasItem, paint, _vp: Vector2) -> void:
	var hs = ctrl.hub_sim
	var depth_cam = ctrl.depth_cam
	if hs == null or hs.sim == null or not bool(depth_cam.valid):
		return
	if paint.enabled:
		SCENERY_FX.draw(ctrl, ui, "courtyard")
	var near_id := str(hs.near_station.get("id", ""))
	var pulse := 0.5 + 0.5 * sin(float(ctrl.motion.time) * 3.2)
	for st in hs.stations:
		if str(st.id) != near_id:
			continue
		var col := Color(str(st.accent))
		var radius := float(st.collision_radius) + 26.0
		var pts: PackedVector2Array = depth_cam.project_ground_circle(st.pos, radius, 36)
		ui.draw_colored_polygon(pts, Color(col, 0.11 + pulse * 0.05))
		ui.draw_polyline(pts, Color(col, 0.8), 1.6, true)
		break


	# 玩家足下光环
	var ppts: PackedVector2Array = depth_cam.project_ground_circle(ctrl.motion.player, 24.0, 24)
	ui.draw_polyline(ppts, Color(0.58, 0.88, 0.75, 0.42), 1.6, true)


static func draw_shadows(ctrl, ui: CanvasItem, _paint, _vp: Vector2) -> void:
	var hs = ctrl.hub_sim
	var depth_cam = ctrl.depth_cam
	if hs == null or hs.sim == null or not bool(depth_cam.valid):
		return
	for st in hs.stations:
		var size := float(st.draw_w) * _station_scale(st, depth_cam.enabled)
		_shadow(ui, depth_cam, st.pos, size * 0.49, size * 0.17)
	for e in hs.sim.enemies:
		_shadow(ui, depth_cam, e.pos, 35, 17)
	_shadow(ui, depth_cam, ctrl.motion.player, 20, 10)


static func _station_scale(st: Dictionary, perspective: bool) -> float:
	if str(st.id).begins_with("portal_"):
		return 0.66 if perspective else 0.56
	return 0.88


static func _shadow(ui: CanvasItem, cam, foot: Vector2, w: float, h: float) -> void:
	var center: Vector2 = cam.project(foot + Vector2(5, 6))
	var scale: float = cam.scale_at(foot)
	ui.draw_set_transform(center, 0.0, Vector2(w, h) * scale)
	for i in 5:
		ui.draw_circle(Vector2.ZERO, 1.12 - 0.12 * i, Color(0.025, 0.05, 0.054, 0.105), true, -1.0, true)
	ui.draw_set_transform(Vector2.ZERO)


static func draw_actors(ctrl, ui: CanvasItem, paint, _vp: Vector2, heroes, th) -> void:
	var hs = ctrl.hub_sim
	var sim = hs.sim
	var motion = ctrl.motion
	var depth_cam = ctrl.depth_cam
	if sim == null or not bool(depth_cam.valid):
		return
	paint.smooth_motion = true
	var items: Array[Dictionary] = []
	var p_world: Vector2 = motion.player
	var pscr: Vector2 = depth_cam.project(p_world, 0.0)
	var p_sc: float = depth_cam.scale_at(p_world)
	var p_box := Rect2(pscr + Vector2(-18.0 * p_sc, -48.0 * p_sc), Vector2(36.0 * p_sc, 56.0 * p_sc))

	for i in range(hs.stations.size()):
		var st: Dictionary = hs.stations[i]
		items.append({"kind": "station", "y": float((st["pos"] as Vector2).y), "uid": 100 + i, "data": st})
	for e in sim.enemies:
		items.append({"kind": "dummy", "y": float((e["pos"] as Vector2).y), "uid": int(e["uid"]), "data": e})
	items.append({"kind": "player", "y": p_world.y, "uid": 0})
	items.sort_custom(_cmp_item)

	var near_id := str(hs.near_station.get("id", ""))
	for it in items:
		match str(it["kind"]):
			"station":
				var st: Dictionary = it["data"]
				var wp: Vector2 = st["pos"]
				var sp: Vector2 = depth_cam.project(wp, 0.0)
				var sc: float = depth_cam.scale_at(wp) * _station_scale(st, depth_cam.enabled)
				var dw := float(st["draw_w"]) * sc
				var dh := float(st["draw_h"]) * sc
				var rect := Rect2(sp.x - dw * 0.5, sp.y - dh + 26.0 * sc, dw, dh)
				var alpha := 1.0
				if wp.y > p_world.y and rect.intersects(p_box):
					alpha = 0.62
				var tex: Texture2D = paint._texture(str(st["tex"])) if paint.enabled else null
				var is_near := (str(st["id"]) == near_id)
				var tint := Color(1.08, 1.08, 1.05, alpha) if is_near else Color(1.0, 1.0, 1.0, alpha)
				if tex != null:
					ui.draw_texture_rect(tex, rect, false, tint)
				else:
					ui.draw_rect(rect, Color(str(st["accent"]), 0.45 * alpha), true)
			"dummy":
				var e: Dictionary = it["data"]
				var dwp: Vector2 = e["pos"]
				var dsp: Vector2 = depth_cam.project(dwp, 0.0)
				var dsc: float = depth_cam.scale_at(dwp)
				var flash := float(e.get("flash_t", 0.0))
				var wobble := sin(float(motion.time) * 58.0) * (flash * 42.0) if flash > 0.0 else 0.0
				var ddw := 82.0 * dsc
				var ddh := 120.0 * dsc
				var drect := Rect2(dsp.x - ddw * 0.5 + wobble, dsp.y - ddh + 18.0 * dsc, ddw, ddh)
				var dtex: Texture2D = paint._texture(HUB_SIM.HUB_DUMMY_TEX) if paint.enabled else null
				var dtint := Color(1.55, 1.48, 1.35, 1.0) if flash > 0.0 else (Color(0.86, 0.92, 1.02, 1.0) if float(e.get("armor", 0.0)) > 0.0 else Color.WHITE)
				if dtex != null:
					ui.draw_texture_rect(dtex, drect, false, dtint)
				else:
					ui.draw_circle(dsp, 22.0 * dsc, Color("c48a4e"), true)
				var dtag := str(e.get("name", "演武木桩"))
				var dtr := Rect2(dsp.x - 42.0, drect.position.y - 20.0, 84.0, 18.0)
				ui.draw_rect(dtr, Color(0.06, 0.09, 0.10, 0.66), true)
				th.txt_center(ui, "ui", dtr, dtag, 10, Color("f3d7a1") if float(e.get("armor", 0.0)) <= 0.0 else Color("a8d8ff"))
			"player":
				for gh in sim.dash_ghosts if bool(ctrl.show_fx) and int(ctrl.detail) > 0 else []:
					var gp: Vector2 = depth_cam.project(gh["pos"], 0.0)
					var g_alpha := float(gh["max_alpha"]) * clampf((float(gh["life"]) + float(motion.step_lag)) / float(gh["max_life"]), 0.0, 1.0)
					heroes.battle(ui, hs.hub_run.char_def, gp + Vector2(0.0, 14.0 * p_sc), bool(gh["left"]), str(gh["motion"]),
						Color(0.55, 0.96, 0.92, g_alpha), float(gh.get("tilt", 0.0)), p_sc)
				var ptint := Color(0.82, 1.0, 0.98, 0.90) if float(motion.dash_left) > 0.0 else Color.WHITE
				heroes.battle(ui, hs.hub_run.char_def, pscr + Vector2(0.0, 14.0 * p_sc) + (motion.hero_offset(sim) as Vector2) * p_sc,
					bool(motion.left), str(motion.hero_pose(sim)), ptint, float(motion.hero_tilt(sim)), p_sc)

	paint.smooth_motion = false


static func _labels(ctrl, ui: CanvasItem, vp: Vector2, th) -> void:
	var cam = ctrl.depth_cam
	var player: Vector2 = cam.project(ctrl.motion.player)
	var near_id := str(ctrl.hub_sim.near_station.get("id", ""))
	var label_area := Rect2(0, 69, vp.x, vp.y - 131)
	for station in ctrl.hub_sim.stations:
		var foot: Vector2 = cam.project(station.pos)
		if not label_area.has_point(foot):
			continue
		var near: bool = str(station.id) == near_id
		var tone := Color(str(station.accent))
		var width := 44.0 + 15.0 * str(station.title).length()
		var left := clampf(foot.x - width * 0.5, 8, vp.x - width - 8)
		var tag := Rect2(left, foot.y + 17, width, 29)
		if tag.intersects(Rect2(player - Vector2(36, 66), Vector2(72, 88))):
			tag.position.y = player.y + 30
		th.plaque(ui, tag, Color("0b2528ed"), Color(tone, 0.95 if near else 0.60))
		th.txt_center(ui, "ui_bold", tag, station.title, 14, tone.lightened(0.26) if near else Color("fff1d3"))


static func draw_overlay_fx(ctrl, ui: CanvasItem, paint, vp: Vector2, th) -> void:
	var hs = ctrl.hub_sim
	var sim = hs.sim
	var motion = ctrl.motion
	var depth_cam = ctrl.depth_cam
	if sim == null or not bool(depth_cam.valid):
		return
	var view := Rect2(Vector2.ZERO, vp)
	var is_25d := bool(depth_cam.enabled)
	var show_fx: bool = bool(ctrl.show_fx)
	var p_world: Vector2 = motion.player
	var p_sc: float = depth_cam.scale_at(p_world)
	paint.smooth_motion = true

	# 若关闭 2.5D（传统 2D 模式），直接绘制完整底图与场景物
	if not is_25d:
		ui.draw_rect(view, Color("0d1216"), true)
		var arect := Rect2(depth_cam.project(sim.arena_rect.position), sim.arena_rect.size * depth_cam.zoom)
		if not paint.scene(ui, HUB_SIM.HUB_GROUND_TEX, arect, Color.WHITE):
			ui.draw_rect(arect, Color("203230"), true)
		draw_telegraphs(ctrl, ui, paint, vp)
		if int(ctrl.detail) > 0:
			draw_shadows(ctrl, ui, paint, vp)
		draw_actors(ctrl, ui, paint, vp, ctrl.heroes_ref, th)

	_labels(ctrl, ui, vp, th)

	# 复用战斗模块临时特效、弹道、浮游蛊与飘字
	var adapter := _FxAdapter.new(ctrl)
	BATTLE_RENDERER._draw_transient_fx(adapter, ui, paint, view, depth_cam, 0.0)

	var proj_elev := 36.0 if is_25d else 0.0
	for p in sim.projectiles:
		var pwp: Vector2 = motion.position(p)
		var pp: Vector2 = depth_cam.project(pwp, proj_elev)
		var psc_pr: float = depth_cam.scale_at(pwp)
		var dsz := float(p.get("size", 72.0)) * psc_pr
		if not view.grow(dsz * 0.6).has_point(pp):
			continue
		var vel: Vector2 = p["vel"]
		var color: Color = p["color"]
		var dir := Vector2(vel.x, vel.y * float(depth_cam.slope)).normalized() if is_25d else vel.normalized()
		if p.get("wopts", {}).get("gu_id") == SWORD_ART.SWORDS.SWORD:
			SWORD_ART.draw_volley(ui, pp, dir, dsz, hs.hub_run, 1.0, 0.7 if show_fx else 0.0)
			continue
		if show_fx and paint.enabled and (str(p.get("path", "")) != "sword" or (p.get("wopts", {}) as Dictionary).has("gu_id")):
			if GU_ATTACK_ART.draw_projectile(ui, paint, p, pp, pwp, depth_cam, proj_elev, dsz, 1.0, float(motion.time), 0.7):
				continue
		if not show_fx or not paint.draw_vfx(ui, str(p["tex"]), GU_VFX.SHEET_FRAMES, pp, Vector2.ONE * dsz, Color.WHITE, dir.angle()):
			ui.draw_circle(pp, 5.0 * psc_pr, Color(color, 0.48), true, -1, true)
			ui.draw_circle(pp, 3.0 * psc_pr, color, true, -1, true)

	if show_fx and not sim.fx_impacts.is_empty():
		ctrl.battle_art.draw_impacts(ui, paint, sim.fx_impacts, view, depth_cam, int(ctrl.detail))

	# 主角身旁浮游蛊虫
	var gu_elev := 38.0 if is_25d else 0.0
	for i in range(hs.hub_run.weapons.size()):
		if hs.hub_run.weapons[i].id == SWORD_ART.SWORDS.FLYING:
			continue
		var wd: Dictionary = hs.hub_run.defs.weapons_by_id.get(str(hs.hub_run.weapons[i]["id"]), {})
		var wpos: Vector2 = depth_cam.project(sim.weapon_world_pos(i), gu_elev)
		var rot: float = float(sim.weapon_aim_angles[i]) if i < sim.weapon_aim_angles.size() else 0.0
		var flip_y := cos(rot) < 0.0
		if flip_y:
			rot += PI
		if not paint.draw_file(ui, str(wd.get("icon", "")), wpos, Vector2.ONE * 34.0 * p_sc, Color.WHITE, rot, flip_y):
			ui.draw_circle(wpos, 5.0 * p_sc, hs.hub_run.path_color(str(wd.get("path", "moon"))), true, -1.0, true)

	# 伤害飘字
	if show_fx and not sim.fx_floats.is_empty():
		for fl in sim.fx_floats:
			var fwp: Vector2 = motion.position(fl)
			var float_pos: Vector2 = depth_cam.project(fwp, 26.0 if is_25d else 0.0)
			if not view.grow(24.0).has_point(float_pos):
				continue
			var col: Color = fl["color"]
			var life_r := clampf((float(fl["left"]) + float(motion.fx_lag)) / maxf(0.01, float(fl.get("max_left", 0.6))), 0.0, 1.0)
			col.a = clampf(life_r * 1.8, 0.0, 1.0)
			var is_crit := bool(fl.get("is_crit", false))
			var fsize := 22 if is_crit else 15
			var label := str(fl["text"])
			ui.draw_string_outline(th.font("ui_bold"), float_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1,
				fsize, 2, Color(0.01, 0.03, 0.04, col.a * 0.85))
			th.txt(ui, "ui_bold", float_pos, label, fsize, col)

	paint.smooth_motion = false


class _FxAdapter:
	var sim
	var motion
	var depth_cam
	var battle_art
	var show_fx := true
	var detail := 1

	func _init(ctrl) -> void:
		sim = ctrl.hub_sim.sim
		motion = ctrl.motion
		depth_cam = ctrl.depth_cam
		battle_art = ctrl.battle_art
		show_fx = bool(ctrl.show_fx)
		detail = int(ctrl.detail)
