extends RefCounted

# 南疆问道 · 闯关模式 2.5D 四层渲染器（复用 BattleRenderer 底层管线 + 绘制北侧分支传送门）

const ART = preload("res://app/dungeon/dungeon_art.gd")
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
	var info: Dictionary = BATTLE_RENDERER.prepare_25d_layers(adapter, paint, vp, ground_node,
		telegraph_node, shadow_node, actors_node, ctrl.floor_art)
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

	_draw_circles(ctrl, ui)


static func _draw_circles(ctrl, ui: CanvasItem) -> void:
	var ds = ctrl.dsim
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
		for pt in ds.state.next_portals:
			for radius in [75.0, 62.0, 48.0]:
				var pts: PackedVector2Array = ctrl.depth_cam.project_ground_circle(pt.pos, radius, 32)
				ui.draw_colored_polygon(pts, Color(0.015, 0.052, 0.04, 0.12))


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
	var cam = ctrl.depth_cam
	for i in ds.state.next_portals.size():
		var pt: Dictionary = ds.state.next_portals[i]
		var wp: Vector2 = pt.pos
		var sp: Vector2 = cam.project(wp)
		var sc: float = cam.scale_at(wp)
		if sp.y < 46 or sp.y > ctrl.last_vp.y + 200 or sp.x < -96 or sp.x > ctrl.last_vp.x + 96:
			continue
		var near: bool = i == int(ds.near_portal_idx)
		var acc := Color(str(pt.accent))
		var boss: bool = pt.room_type == "boss_room"
		var tex: Texture2D = paint._texture(ART.BOSS if boss else ART.GATE) if paint.enabled else null
		var h := minf((182.0 if boss else 160.0) * sc, maxf(92.0, sp.y - 90.0))
		var w := h * (float(tex.get_width()) / tex.get_height() if tex else 1.0)
		var rect := Rect2(sp.x - w * 0.5, sp.y - h + 16.0 * sc, w, h)
		var center := rect.get_center()
		var glow := 1.0 if near else 0.55
		for radius in [0.50, 0.36, 0.24]:
			ui.draw_circle(center, h * radius, Color(acc, glow * 0.13))
		if tex != null:
			ui.draw_texture_rect(tex, rect, false, Color.WHITE.lerp(acc, 0.10 if boss else 0.26))
		else:
			ui.draw_arc(center, h * 0.40, 0, TAU, 48, acc, 5.0, true)
		if ctrl.show_fx and ctrl.detail > 0:
			for j in 8:
				var t := fposmod(float(ctrl.motion.time) * 0.50 + j * 0.127, 1.0)
				var at := center + Vector2(sin(j * 4.53 + t * 2.0) * h * 0.27, (0.36 - t * 0.78) * h)
				ART.diamond(ui, at, (3.0 if near else 2.0) * sin(t * PI), Color(acc.lightened(0.4), sin(t * PI)))


# Draw names after the actors so that a tall hero never covers the selected exit.
static func _draw_labels(ctrl, ui: CanvasItem, th, vp: Vector2) -> void:
	var ds = ctrl.dsim
	for i in ds.state.next_portals.size():
		var pt: Dictionary = ds.state.next_portals[i]
		var sp: Vector2 = ctrl.depth_cam.project(pt.pos)
		if sp.y < 46 or sp.y > vp.y - 62 or sp.x < 0 or sp.x > vp.x:
			continue
		var near: bool = i == int(ds.near_portal_idx)
		var acc := Color(str(pt.accent))
		var title := ART.destination(pt)
		var w := maxf(126.0, title.length() * 16.0 + 46.0)
		var box := Rect2(clampf(sp.x - w * 0.5, 6, vp.x - w - 6), maxf(108, sp.y + 30), w, 32)
		var player: Vector2 = ctrl.depth_cam.project(ctrl.motion.player)
		if box.intersects(Rect2(player - Vector2(42, 92), Vector2(84, 110))):
			box.position.y = player.y + 32.0
		ART.panel(ui, box, Color(acc, 1.0 if near else 0.72), Color("122729f6"))
		ART.diamond(ui, box.position + Vector2(13, 16), 4.0, acc)
		ART.diamond(ui, box.end - Vector2(13, 16), 4.0, acc)
		th.txt_center(ui, "ui_bold", box, title, 16 if near else 15, acc.lightened(0.35) if near else ART.CREAM)


static func _flat_portals(ctrl, brotato, ui: CanvasItem, paint) -> void:
	_draw_circles(ctrl, ui)
	_draw_portals(ctrl, brotato, ui, paint)


static func draw_overlay(ctrl, brotato, ui: CanvasItem, paint, vp: Vector2) -> void:
	if ctrl.dsim == null or ctrl.dsim.sim == null:
		return
	var adapter = _make_game_adapter(ctrl, brotato)
	adapter.copy_cache_from(ctrl)
	var scenery := Callable()
	if not brotato.depth_25d and ctrl.dsim.state.room_cleared:
		scenery = _flat_portals.bind(ctrl, brotato, ui, paint)
	BATTLE_RENDERER.draw_wave(adapter, ui, paint, vp, ctrl.floor_art, scenery)
	ctrl._sync_from_adapter(adapter)
	if ctrl.dsim.state.room_cleared:
		_draw_labels(ctrl, ui, brotato.th, vp)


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
	var defs
	var battle_hud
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
		defs = brotato.defs
		battle_hud = brotato.battle_hud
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
