extends "res://tests/growth_rooms_journey.gd"

# Q05 公用输入。沿用主场景、按键队列、物理步和失败现场；只读脚下的图来规划按键。
const G = preload("res://tests/growth_rooms_acceptance/qb_grid.gd")
var charts := false
var sites := []
var crossings := []
var frame_count := 0


func _mouse(point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	if ctrl.focus == "field":
		before = state()
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = button
	event.pressed = true
	desk._input(event)
	event.pressed = false
	desk._input(event)


func _redraw() -> void:
	desk.queue_redraw()
	await process_frame
	await process_frame


func _button(id: String) -> bool:
	for hit in desk.buttons:
		if hit.action == id and hit.get("enabled", true):
			print("BUTTON ", id, " pos=", hit.rect.get_center())
			_mouse(hit.rect.get_center())
			return true
	return check(false, "missing active button " + id + " found=" + str(desk.buttons.map(func(h): return h.action)))


func start_trip(arena: String, n: int, allow_charts: bool) -> bool:
	charts = allow_charts
	var base := folder + route + "/"
	print("SAVES ", ProjectSettings.globalize_path(base))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base))
	desk = Main.instantiate()
	ctrl = desk.growth
	ctrl.save_root = base + "growth/"
	desk.save_path = base + "survival.v1"
	desk.dungeon_save_path = base + "dungeon.v1"
	root.add_child(desk)
	desk.brotato.meta.save_path = base + "meta.v1"
	desk.set_physics_process(false)
	desk.bgm_player.enabled = false
	desk.transitions_enabled = false
	desk.transition.enabled = false
	desk.seed_value = n # 只设大厅的起程种子；角色、难度、版本与装备由正常入口提供。
	await process_frame
	_key(KEY_E)
	if not check(desk.hub.active, "E into hub"):
		return false
	var hub = desk.hub.hub_sim
	for i in 240:
		if hub.near_station.get("id") == "portal_dungeon":
			break
		_hold([KEY_D, KEY_W] if hub.sim.player_pos.y > 315 else [KEY_D])
		desk._physics_process(DT)
	_hold([])
	_key(KEY_F)
	if not check(desk.hub.modal == "portal_dungeon", "walk to 南疆问道"):
		return false
	await _redraw()
	if not _button("hub_dg_arena:" + arena):
		return false
	await _redraw()
	if not _button("hub_diff:standard"):
		return false
	_key(KEY_E)
	if not check(ctrl.active and ctrl.focus == "slots" and ctrl.characters.is_empty()
			and ctrl.template.start_arena_id == arena and ctrl.session.map_enabled, "E, new roster and start"):
		return false
	if not charts:
		_key(KEY_M)
	print("HUB ", arena, " seed=", n, " E / WD,D / F / card, standard / E / ",
		"Enter" if charts else "M / Enter", " map_enabled=", ctrl.session.map_enabled)
	_key(KEY_ENTER)
	if not check(ctrl.focus == "field" and not state().is_empty(), "new slot " + desk.info):
		return false
	var s := state()
	sites = [s.nav.site]
	trace("OPEN " + arena)
	return check(s.meta.seed == n and s.meta.start_arena_id == arena and s.meta.generator_version == 2
		and s.actor.char_id == E.HERO and s.actor.weapons[0].id == E.GU and s.actor.difficulty_id == "standard"
		and s.rooms.trail.is_empty() and s.rooms.picked == "" and s.meta.tick == 0
		and s.nav.site == "D3" and s.nav.pos == E.foot(E.WELL) and s.journal.hp > 0
		and ctrl.session.map_enabled == charts and ctrl.atlas_model.is_empty(), "v2 new run from title")


func step(keys: Array) -> bool:
	var was: String = state().nav.site
	if not super.step(keys):
		return false
	frame_count += 1
	if state().nav.site != was:
		sites.append(state().nav.site)
		trace("road %s -> %s" % [was, state().nav.site])
	if ctrl.session.map_enabled != charts:
		return check(false, "map permission changed")
	return true


func cell_here() -> Vector2i:
	return Vector2i((xy() / 64).floor())


func _direction(d: Vector2i) -> int:
	if d.x != 0:
		return KEY_D if d.x > 0 else KEY_A
	return KEY_S if d.y > 0 else KEY_W


func _segment(p: Vector2i) -> bool:
	var target := Vector2(p) * 64 + Vector2.ONE * 32
	var start := state()
	for i in 1600:
		var delta := target - xy()
		if maxf(absf(delta.x), absf(delta.y)) <= 2.3:
			return true
		var key := (KEY_D if delta.x > 0 else KEY_A) if absf(delta.x) > absf(delta.y) else (KEY_S if delta.y > 0 else KEY_W)
		var prev := xy()
		if not step([key]):
			return false
		var s := state()
		if xy() == prev or s.rooms != start.rooms or s.nav.pos.band != start.nav.pos.band \
				or s.combat.status != start.combat.status or s.journal.hp != start.journal.hp:
			return check(false, "unexpected stop, damage, layer or progress walking to %s: %s" % [p, desk.info])
	return check(false, "walk timeout to " + str(p))


func go(dest: Vector2i) -> bool:
	var s := state()
	var layout: String = G.LAYOUT[s.nav.pos.band]
	var floor_set := G.tiles(s, layout)
	# 禁止把穿过另一个开放候选当成去目标的近路。
	for id in s.world.groups.get(s.rooms.trail.size() + 1, []):
		var r: Dictionary = s.world.rooms[id]
		if r.layout == layout and not r.has_lock:
			for c in r.cells:
				floor_set.erase(G.pt(c))
	var start := cell_here()
	var path := G.route(floor_set, start, dest)
	if not check(not path.is_empty(), "no unassisted route %s -> %s" % [start, dest]):
		return false
	var corners := [start]
	for i in range(1, path.size() - 1):
		if path[i] - path[i - 1] != path[i + 1] - path[i]:
			corners.append(path[i])
	if start != dest:
		corners.append(dest)
	trace("walk " + str(corners))
	for p in corners:
		if not _segment(p):
			return false
	_hold([])
	var model := present()
	trace("arrive %s %s" % [dest, model.get("hint", "")])
	return check(cell_here() == dest, "arrived on foot")


func cross_layer(origin: Vector2i, dest: Vector2i, site: String) -> bool:
	if not go(origin):
		return false
	var previous := state()
	if not charts:
		var sign: String = {"D4": "下井", "D5": "左潜梯", "E4": "右潜梯", "E3": "断锚"}[site]
		if not check(E.text(ctrl.model.room, ["F", sign]), "on-foot guidance at " + sign):
			return false
	_key(KEY_F)
	var s := state()
	var band := int(site.substr(1))
	trace("F cross %s -> %s" % [previous.nav.site, s.nav.site])
	if not check(s.nav.site == site and s.nav.pos == G.pos(dest, band) and s.rooms == previous.rooms
			and s.journal.hp == previous.journal.hp and s.combat.status == previous.combat.status
			and s.meta.tick == previous.meta.tick, "cross layer at foot " + site):
		return false
	crossings.append("%s>%s" % [previous.nav.site, site])
	sites.append(site)
	return true


func wrap_up(ok: bool, suite: String) -> void:
	_hold([])
	if ok and failures == 0:
		print("COMPLETE ", route, " sites=", sites, " transitions=", crossings, " steps=", frame_count,
			" map_enabled=", ctrl.session.map_enabled, " trail=", state().rooms.trail)
	else:
		check(false, "incomplete " + route)
		print("BLOCKED ", route, " no credit beyond last verified operation")
	desk.free()
	print("%s checks=%d failures=%d" % [suite, checks, failures])
	quit(int(failures > 0))
