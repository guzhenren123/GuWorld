extends RefCounted

const Grid = preload("res://rules/growth/travel/grid.gd")
const Gates = preload("res://rules/growth/rooms/gates.gd")
const ROPE := "E6-E2"


static func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
	if op not in ["move", "cross", "mark", "preview_fast", "fast", "return_camp", "lower_rope"]:
		return _fail("unsupported")
	if op != "preview_fast" and (not _id(args.get("command_id")) or not _id(args.get("character_id"))):
		return _fail("bad_input")
	if not state.get("meta", {}) is Dictionary or not args.get("services", {}) is Dictionary:
		return _fail("bad_input")
	var character = state.get("meta", {}).get("character_id")
	if character != null and args.get("character_id", character) != character:
		return _fail("stale")
	var world = state.get("world")
	var nav = state.get("nav")
	if not world is Dictionary or not world.get("sites") is Dictionary or not world.get("layouts") is Dictionary:
		return _fail("bad_input")
	if not world.get("links", []) is Array or not world.get("camps", []) is Array:
		return _fail("bad_input")
	if not nav is Dictionary or not _id(nav.get("site")):
		return _fail("bad_input")
	if not nav.get("seen", {}) is Dictionary or not nav.get("marks", []) is Array or not nav.get("ropes", {}) is Dictionary:
		return _fail("bad_input")
	if not state.get("water", {}) is Dictionary or not state.get("combat", {}) is Dictionary:
		return _fail("bad_input")
	if world.get("generator_version") == 2:
		if not Gates.valid_progress(state.get("rooms")) or not world.get("rooms") is Dictionary \
				or not world.get("groups") is Dictionary \
				or not state.get("combat", {}).get("status") is String or not _id(character):
			return _fail("bad_input")
		if op == "lower_rope":
			return _fail("unsupported")
		# 战中仍可只读预览撤出的损失。确认本身不能把未结束的遭遇移到营地。
		if (op != "move" and state.get("gate_pass", "") != "") \
				or (op in ["cross", "fast"] and (state.combat.get("status") == "active" \
					or Gates.pending_entry(state.rooms))):
			return _fail("blocked")
	var start := Grid.position(nav.get("pos"))
	if start.is_empty():
		return _fail("bad_input")
	var here := Grid.locate(world, args, start)
	if here.get("site") != nav.site:
		return _fail("stale")
	here.pos = start
	match op:
		"move":
			return _move(state, args, here)
		"cross":
			return _cross(state, args, here)
		"mark":
			return _mark(state, args)
		"lower_rope":
			return _lower_rope(state, here)
		_:
			return _camp(op, state, args, here)


static func _id(v: Variant) -> bool:
	return v is String and not v.strip_edges().is_empty()


static func _fail(code: String) -> Dictionary:
	return {"ok": false, "code": code, "value": {}, "patch": {}, "events": []}


static func _ok(value := {}, nav := {}, events := []) -> Dictionary:
	var patch := {} if nav.is_empty() else {"nav": nav}
	return {"ok": true, "code": "ok", "value": value, "patch": patch, "events": events}


# 未改动的记录可以沿用。移动同一格时不随每帧复制整张已探表。
static func _copy(nav: Dictionary) -> Dictionary:
	var result := nav.duplicate()
	result.merge({"seen": {}, "marks": [], "ropes": {}, "last_camp": ""})
	return result


static func _link(world: Dictionary, a: String, b: String) -> Dictionary:
	for link in world.get("links", []):
		if link.a == a and link.b == b:
			return link
		if link.a == b and link.b == a and (link.bidirectional or link.kind == "lift"):
			return link
	return {}


static func _move(state: Dictionary, args: Dictionary, here: Dictionary) -> Dictionary:
	var start: Dictionary = here.pos
	var to := Grid.position(args.get("to"))
	var radius = args.get("radius")
	if to.is_empty() or to.band != start.band or not Grid.number(radius) or radius < 0:
		return _fail("bad_input")
	var crossing: bool = state.get("gate_pass", "") != ""
	if crossing and (radius != Gates.FOOT_RADIUS or not Gates.allows_step(state, here, to)):
		return _fail("blocked")
	if state.has("rooms") and radius != Gates.FOOT_RADIUS:
		return _fail("bad_input")
	var sweep := Grid.query(args, "A2.sweep", {"from": start, "to": to, "radius": radius})
	var pos := Grid.position(sweep.get("pos"))
	if pos.is_empty() or pos.band != start.band:
		return _fail("blocked")
	# 普通移动可在墙前停步。过门时任一段未完整到达都要让 X 丢弃整个候选。
	if crossing and (sweep.get("hit") != false or pos != to):
		return _fail("blocked")
	var value := {"pos": pos, "hit": sweep.get("hit", false)}
	var gate := ""
	if value.hit and not crossing and not args.get("slide", false):
		gate = Gates.gate_on_contact(state, sweep, to)
	if pos == start:
		# A save may already be flush with the door. Only a fresh inward
		# movement can request entry, even if the sweep cannot advance at all.
		if not gate.is_empty():
			return _arrive(state, args, pos, [here], "", value, gate)
		# X 建档也用同点 move：登记出生格，不制造一条到达事件。
		if state.nav.get("seen", {}).has_all([here.site, Grid.cell_key(here.cell)]):
			return _ok(value)
		if start == to and value.hit:
			return _fail("blocked")
		return _arrive(state, args, pos, [here], "", value)
	var there := Grid.locate(state.world, args, pos)
	if there.is_empty():
		return _fail("blocked")
	var path := [here]
	if here.cell != there.cell:
		for point in Grid.between(state.world, start, pos):
			# 起、终格已经定位过，通常的一步只走这两格。
			if Grid.contains(state.world.layouts[here.cell.layout], point, here.cell) \
					or Grid.contains(state.world.layouts[there.cell.layout], point, there.cell):
				continue
			var place := Grid.locate(state.world, args, point)
			if place.is_empty():
				return _fail("blocked")
			if place != path.back():
				path.append(place)
				# 长步或冲刺可能一次越过整个开放区域。只提交首次踏入处及之前的
				# 足迹，X 在同一事务中处理入场；这是扫掠线上真实的点，不是传送。
				if not crossing and not Gates.open_at(state, place.cell, path[-2].cell).is_empty():
					return _arrive(state, args, point, path, "", {"pos": point, "hit": false})
		path.append(there)
	return _arrive(state, args, pos, path, "", value, gate)


# 出口 ID 只在当前脚下解析。升流若只有一条向上的定义，放索后可从上端原路返回。
static func _exit_at(world: Dictionary, here: Dictionary, exit_id: String) -> Dictionary:
	for door in world.layouts[here.cell.layout].get("exits", []):
		if door.get("id") == exit_id and door.get("from") == here.cell:
			return door
	if here.site == "E2":
		var lift := _lift_at_top(world, here.cell, exit_id)
		if not lift.is_empty():
			return {"to": lift.from, "dest": "E6"}
	return {}


static func _lift_at_top(world: Dictionary, cell: Dictionary, id := "") -> Dictionary:
	for layout in world.layouts.values():
		if layout.band != 6:
			continue
		for door in layout.get("exits", []):
			if door.get("dest") == "E2" and door.get("to") == cell and (id.is_empty() or door.get("id") == id):
				return door
	return {}


static func _landing(state: Dictionary, args: Dictionary, cell: Dictionary, pos: Dictionary) -> bool:
	if not state.has("rooms"):
		return Grid.walkable(args, cell)
	return Gates.can_land(state, cell) and Gates.valid_foot(state, args, cell, pos)


static func _cross(state: Dictionary, args: Dictionary, here: Dictionary) -> Dictionary:
	if not _id(args.get("exit_id")):
		return _fail("bad_input")
	var door := _exit_at(state.world, here, args.exit_id)
	if not _id(door.get("dest")):
		return _fail("blocked")
	var link := _link(state.world, here.site, door.dest)
	if link.is_empty() or door.get("link_id", link.id) != link.id or door.get("from_site", here.site) != here.site:
		return _fail("blocked")
	var via := "walk"
	if link.kind == "lift":
		# 有升流时从下端乘水上行；无升流或从上端下行只能走已放的绞索。
		if here.site == "E6" and door.dest == "E2" and state.get("water", {}).get("lift_ready") == true:
			via = "lift"
		elif state.nav.get("ropes", {}).get(ROPE) == true:
			via = "rope"
		else:
			return _fail("unmet")
	elif link.kind not in ["vertical", "trail", "rift"]:
		return _fail("blocked")
	var pos := Grid.center(state.world, door.get("to"))
	var there := Grid.locate(state.world, args, pos)
	if there.get("site") != door.dest or there.cell != door.to or not _landing(state, args, there.cell, pos):
		return _fail("blocked")
	if state.has("rooms") and not _landing(state, args, here.cell, here.pos):
		return _fail("blocked")
	return _arrive(state, args, pos, [here, there], via)


static func _lower_rope(state: Dictionary, here: Dictionary) -> Dictionary:
	if here.site != "E2" or _link(state.world, "E6", "E2").get("kind") != "lift":
		return _fail("unmet")
	if state.nav.get("ropes", {}).get(ROPE) == true:
		return _fail("already_claimed")
	if _lift_at_top(state.world, here.cell).is_empty():
		return _fail("unmet")
	var nav := _copy(state.nav)
	nav.ropes = nav.ropes.duplicate()
	nav.ropes[ROPE] = true
	return _ok({}, nav)


static func _mark(state: Dictionary, args: Dictionary) -> Dictionary:
	var pos := Grid.position(args.get("pos"))
	if not _id(args.get("label")) or Grid.locate(state.world, args, pos).is_empty():
		return _fail("bad_input")
	var mark := {"pos": pos, "label": args.label.strip_edges()}
	var nav := _copy(state.nav)
	nav.marks = nav.marks.duplicate()
	for i in range(nav.marks.size()):
		var saved = nav.marks[i]
		if not saved is Dictionary or not saved.has_all(["pos", "label"]):
			return _fail("bad_input")
		# JSON 读回的 band 可能是 4.0。先归一再比，避免原地重复标记。
		if Grid.position(saved.pos) == pos:
			if saved.label == mark.label:
				return _ok()
			nav.marks[i] = mark
			return _ok({}, nav)
	nav.marks.append(mark)
	return _ok({}, nav)


static func _camp_pos(world: Dictionary, site: String) -> Dictionary:
	if site not in world.get("camps", []):
		return {}
	return Grid.position(world.sites.get(site, {}).get("pos"))


# 徒步可以提前探路，快行只回到本人踩过、且已推进至此的营地。
# 不从 seen[地点] 推断到过营地，也不按地图高度猜房次（首领仍在 D3）。
static func _fast_unlocked(state: Dictionary, there: Dictionary) -> bool:
	if not state.has("rooms"):
		return true
	if state.nav.get("seen", {}).get(Grid.cell_key(there.cell)) != true:
		return false
	if there.site == "D3":
		return true
	for room in state.world.rooms.values():
		if room.site == there.site and room.depth <= state.rooms.trail.size() + 1:
			return true
	return false


static func _camp(op: String, state: Dictionary, args: Dictionary, here: Dictionary) -> Dictionary:
	var defeat := op == "return_camp"
	var site = state.nav.get("last_camp") if defeat else args.get("site")
	if not _id(site) or not args.get("confirmed", false) is bool:
		return _fail("bad_input")
	var pos := _camp_pos(state.world, site)
	var there := Grid.locate(state.world, args, pos)
	if there.get("site") != site or not _landing(state, args, there.cell, pos):
		return _fail("blocked")
	if not defeat and not _fast_unlocked(state, there):
		return _fail("blocked")
	var combat: Dictionary = state.get("combat", {})
	var fighting: bool = combat.get("status") == "active"
	var at_camp: bool = pos == here.pos
	if defeat:
		# 仅 X 在保命失败后调用；野外死亡可处于 idle，遭遇结束后可处于 defeat。
		if fighting:
			return _fail("unmet")
		if at_camp:
			return _ok()
		return _arrive(state, args, pos, [here, there], "defeat")
	if at_camp:
		return _fail("blocked")
	if op == "preview_fast":
		var losses := []
		if fighting:
			if combat.get("losses") is Array:
				for loss in combat.losses:
					if _id(loss):
						losses.append(loss)
			if state.has("rooms"):
				losses.append("本次交战中尚未拾取的掉落会消失。")
			elif losses.is_empty():
				losses.append("未完成挑战的额外奖励")
		return _ok({"site": site, "requires_confirmation": fighting, "losses": losses})
	# confirmed 只是用户意愿。X 必须先在候选状态完成 A4.finish(retreat)，
	# 再调用 fast；双方都成功才提交，并按撤出、到达的顺序派发事件。
	if fighting:
		return _fail("unmet")
	return _arrive(state, args, pos, [here, there], "fast")


# 只有越过地标边界或实际落到营地才产生到达事件。同一地标内每帧只更新脚点与足迹。
static func _arrive(state: Dictionary, args: Dictionary, pos: Dictionary, path: Array, via: String,
		value := {}, gate_room := "") -> Dictionary:
	var nav := _copy(state.nav)
	var events := []
	var discovered := {}
	for place in path:
		var key := Grid.cell_key(place.cell)
		if not nav.seen.has(key):
			discovered[key] = true
		if not nav.seen.has(place.site):
			discovered[place.site] = true
		var camp := _camp_pos(state.world, place.site)
		if not camp.is_empty() and Grid.contains(state.world.layouts[place.cell.layout], camp, place.cell):
			nav.last_camp = place.site
		if place.site == nav.site:
			continue
		var method := via
		# 快行和战败只记录两端，不要求相邻，也不揭开中间道路。
		if method not in ["fast", "defeat"]:
			var link := _link(state.world, nav.site, place.site)
			if method.is_empty():
				if link.get("kind") not in ["road", "shortcut"]:
					return _fail("blocked")
				method = "dig" if link.kind == "shortcut" else "walk"
			if not nav.seen.has(link.id):
				discovered[link.id] = true
		events.append(_event(args.command_id, events.size(), nav.site, place.site, method))
		nav.site = place.site
	if events.is_empty() and via in ["fast", "defeat"]:
		events.append(_event(args.command_id, 0, nav.site, nav.site, via))
	if not discovered.is_empty():
		nav.seen = nav.seen.merged(discovered)
	nav.pos = pos
	# A8 只走到门外。进入开放区或触及实体门都交给同一笔入场事务；
	# 长步先踏入开放区时，以先经过的边界为准。
	var id := ""
	if path.size() > 1 and via != "defeat" and state.get("gate_pass", "") == "":
		id = Gates.open_at(state, path.back().cell, path[-2].cell)
	if id.is_empty():
		id = gate_room
	if not id.is_empty():
		value.auto_enter_room_id = id
		events.append({"id": args.command_id + ":enter:" + id, "type": "room.enter_requested",
			"source": "A8", "payload": {"room_id": id, "expected_revision": state.rooms.revision}})
	return _ok(value, nav, events)


static func _event(command: String, index: int, a: String, b: String, via: String) -> Dictionary:
	return {
		"id": "%s:%d" % [command, index], "type": "nav.arrived", "source": "A8",
		"payload": {"from": a, "to": b, "via": via},
	}
