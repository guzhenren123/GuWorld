extends RefCounted

# 南疆问道 · 闯关模式 2.5D 四层渲染器（复用 BattleRenderer 底层管线 + 绘制分岔蝶迹）

const ART = preload("res://app/dungeon/dungeon_art.gd")
const BATTLE_RENDERER = preload("res://app/ui/battle_renderer.gd")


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

	_trails(ctrl, ui)


# 地绘从场心分岔，端点与实际交互坐标共用一次投影。
static func _trails(ctrl, ui: CanvasItem) -> void:
	var ds = ctrl.dsim
	if not ds.state.room_cleared:
		return
	var cam = ctrl.depth_cam
	var root: Vector2 = ds.shrine_position()
	var animated: bool = ctrl.show_fx and ctrl.detail > 0
	var time := float(ctrl.motion.time) if animated else 0.0
	for i in ds.state.next_portals.size():
		var door: Dictionary = ds.state.next_portals[i]
		var end: Vector2 = door.pos
		var near: bool = i == ds.near_portal_idx
		var gold := Color("f5d797").lerp(Color(door.accent), 0.65 if near else 0.35)
		var path := PackedVector2Array()
		var vein := PackedVector2Array()
		var side := -1.0 if end.x < root.x else 1.0
		for j in 41:
			var t := j / 40.0
			var at := root.bezier_interpolate(root + Vector2(0,-210), end + Vector2(0,185), end, t)
			at.x += side * sin(t * TAU) * 21.0
			path.append(cam.project(at))
			vein.append(cam.project(at + Vector2.RIGHT * sin(t * PI * 3.0) * 8.0))
		ui.draw_polyline(path, Color(gold, 0.066), 9.0, true)
		ui.draw_polyline(path, Color(gold, 0.56 if near else 0.30), 1.6, true)
		ui.draw_polyline(vein, Color(gold, 0.24), 1.0, true)
		for j in 4:
			var t := fposmod(time * 0.20 + j * 0.25, 1.0)
			var idx := minf(t * 40.0, 39.999)
			var pos := path[int(idx)].lerp(path[int(idx)+1], idx - floorf(idx))
			ART.diamond(ui, pos, 3.4 * sin(PI*t), Color(gold, sin(PI*t)))
		_butterfly(ui, path[40], gold, time + i, 1.35 if near or door.room_type == "boss_room" else 0.88)
	if not ds.shrine_action().is_empty():
		var p: Vector2 = cam.project(ds.shrine_position())
		var fire: bool = ds.can_refine()
		var hue := Color("ffbb64") if fire else Color("ffdf99")
		for j in 18:
			var phase := fposmod(j * 0.38197 + time * 0.32, 1.0)
			var x := sin(j * 4.85 + phase) * (74.0 if fire else 49.0)
			var spark := p + Vector2(x, -phase * (146.0 if fire else 74.0) + 9)
			ART.diamond(ui, spark, 2.8 * sin(PI * phase), Color(hue, sin(PI * phase)))
		_butterfly(ui, p, hue, time, 1.15)


static func _butterfly(ui: CanvasItem, p: Vector2, gold: Color, time: float, scale: float) -> void:
	for j in 10:
		ui.draw_circle(p, (40.0 - 3.5*j) * scale, Color(gold, 0.025 + j * 0.004))
	var span := (0.84 + 0.15 * cos(time * 3.6)) * scale
	for side in [-1.0, 1.0]:
		var wing := PackedVector2Array()
		for v in [Vector2(0,1),Vector2(9,-9),Vector2(24,-13),Vector2(17,-2),Vector2(8,1),Vector2(14,4),Vector2(9,10),Vector2(3,7),Vector2(0,1)]:
			wing.append(p + Vector2(v.x * float(side) * span, v.y * scale))
		ui.draw_colored_polygon(wing, Color(gold, 0.44))
		ui.draw_polyline(wing, gold.lightened(0.25), 1.5, true)
	ART.diamond(ui, p, 4.0, Color("fff6d1"))


static func draw_shadows(ctrl, brotato, ui: CanvasItem, paint, vp: Vector2) -> void:
	var ds = ctrl.dsim
	if ds == null or ds.sim == null or not bool(ctrl.depth_cam.valid):
		return
	var adapter = _make_game_adapter(ctrl, brotato)
	adapter.copy_cache_from(ctrl)
	BATTLE_RENDERER.draw_25d_shadows(adapter, ui, paint, vp)


static func draw_actors(ctrl, brotato, ui: CanvasItem, paint, vp: Vector2) -> void:
	var ds = ctrl.dsim
	if ds == null or ds.sim == null or not bool(ctrl.depth_cam.valid):
		return
	var adapter = _make_game_adapter(ctrl, brotato)
	adapter.copy_cache_from(ctrl)
	BATTLE_RENDERER.draw_25d_actors(adapter, ui, paint, vp)


static func draw_overlay(ctrl, brotato, ui: CanvasItem, paint, vp: Vector2) -> void:
	if ctrl.dsim == null or ctrl.dsim.sim == null:
		return
	var adapter = _make_game_adapter(ctrl, brotato)
	adapter.copy_cache_from(ctrl)
	var scenery := Callable()
	if not brotato.depth_25d and ctrl.dsim.state.room_cleared:
		scenery = _trails.bind(ctrl, ui)
	BATTLE_RENDERER.draw_wave(adapter, ui, paint, vp, ctrl.floor_art, scenery)
	ctrl._sync_from_adapter(adapter)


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
	var indoor := false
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
		indoor = ctrl.dsim.state.room_type in ["shop_room", "forge_room"]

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
