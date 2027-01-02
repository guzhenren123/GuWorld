extends RefCounted

const Grid = preload("res://rules/growth/travel/grid.gd")
const Gates = preload("res://rules/growth/rooms/gates.gd")
const FOOT_RADIUS := Gates.FOOT_RADIUS
const EXITS := {
	"well_up_surface": "下井", "well_up": "沿井返回",
	"drop_d4": "沿左潜梯下潜", "drop_d4_river": "沿左潜梯上行",
	"rise_e4": "沿右潜梯下潜", "rise_e4_river": "沿右潜梯上行",
	"bank_up": "沿断锚上岸", "bank_up_surface": "沿断锚下潜",
}

# 只缓存上次提示的第一段。沿原路移动可直接取下一个拐点；不把路径写进行旅档。
static var _last := {}


static func _walk(world: Dictionary, args: Dictionary, start: Dictionary, goal: Dictionary) -> Array:
	var a := Grid.center(world, start)
	var b := Grid.center(world, goal)
	if a.is_empty() or b.is_empty() or a.band != b.band:
		return []
	return Grid.query(args, "A2.path", {"from": a, "to": b, "radius": FOOT_RADIUS}).get("cells", [])


static func _earlier(a: Dictionary, b: Dictionary) -> bool:
	return a.distance < b.distance or (a.distance == b.distance and a.tie < b.tie)


# Dijkstra 的节点是出发格和每个出口的落脚格。同带步行边必须由 A2 实测，
# 不用地标邻接关系猜测 D4、E4 是否已通。跨带只取有向的 from → to，计一步。
static func route(world: Dictionary, args: Dictionary, start: Dictionary, goal: Dictionary, state := {}) -> Dictionary:
	return _route(world, args, start, [goal], state)


# 同一开放区域的入口共享一轮出口搜索。等长时先按出口 ID，再按生成器入口顺序。
static func _route(world: Dictionary, args: Dictionary, start: Dictionary, goals: Array, state: Dictionary) -> Dictionary:
	if Grid.center(world, start).is_empty() or goals.is_empty():
		return {}
	var pending := [{"at": start, "distance": 0, "tie": "", "exit_id": "", "cells": [], "crossings": 0}]
	var exits := {}
	for layout in world.layouts.values():
		if not exits.has(layout.band):
			exits[layout.band] = []
		for door in layout.get("exits", []):
			if Gates.can_land(state, door.from) and Gates.can_land(state, door.to):
				exits[layout.band].append(door)
	var visited := {}
	var best := {}
	while not pending.is_empty():
		pending.sort_custom(_earlier)
		var node: Dictionary = pending.pop_front()
		var k := Grid.cell_key(node.at)
		if visited.has(k):
			continue
		visited[k] = true
		if not best.is_empty() and node.distance > best.distance:
			break
		var band: int = world.layouts[node.at.layout].band
		for goal in goals:
			if not world.layouts.has(goal.get("layout")) or world.layouts[goal.layout].band != band:
				continue
			if not best.is_empty() and node.at.layout == goal.layout and node.distance \
					+ absi(node.at.x - goal.x) + absi(node.at.y - goal.y) > best.distance:
				continue
			var finish := _walk(world, args, node.at, goal)
			if finish.is_empty():
				continue
			var path := {"distance": node.distance + finish.size() - 1, "tie": node.tie, "crossings": node.crossings,
				"cells": finish if node.cells.is_empty() else node.cells, "exit_id": node.exit_id, "goal": goal}
			if best.is_empty() or _earlier(path, best):
				best = path
		for door in exits[band]:
			if visited.has(Grid.cell_key(door.to)):
				continue
			# 同图四向移动的步数下界。不同布局的局部坐标不能直接相减。
			var lower := 1
			if door.from.layout == node.at.layout:
				lower += absi(node.at.x - door.from.x) + absi(node.at.y - door.from.y)
			if not best.is_empty() and node.distance + lower > best.distance:
				continue
			var segment := _walk(world, args, node.at, door.from)
			if segment.is_empty():
				continue
			pending.append({"at": door.to, "distance": node.distance + segment.size(),
				"tie": node.tie + door.id + "\u001f", "crossings": node.crossings + 1,
				"cells": segment if node.cells.is_empty() else node.cells,
				"exit_id": door.id if node.cells.is_empty() else node.exit_id})
	return best


static func _turn(cells: Array, index: int) -> Dictionary:
	for i in range(index + 1, cells.size() - 1):
		var a: Dictionary = cells[i - 1]
		var b: Dictionary = cells[i]
		var c: Dictionary = cells[i + 1]
		if b.x - a.x != c.x - b.x or b.y - a.y != c.y - b.y:
			return b
	return cells.back()


static func _same_water(before: Dictionary, now: Dictionary) -> bool:
	if is_same(before, now):
		return true
	# A3.step 在冰面倒计时期间每帧替换 water。只要冰格仍在、水位和闸向未变，
	# A2 的可通行性就没变；融冰、增冰或改闸仍要重新寻路。
	if not now.is_read_only() or before.get("gate") != now.get("gate") or before.get("levels") != now.get("levels") \
			or before.get("cells") != now.get("cells") or not before.get("ice") is Dictionary \
			or not now.get("ice") is Dictionary or before.ice.size() != now.ice.size():
		return false
	for key in before.ice:
		if not before.ice[key] is int or not now.ice.get(key) is int or before.ice[key] <= 0 or now.ice[key] <= 0:
			return false
	return true


static func _arrow(state: Dictionary, args: Dictionary, here: Dictionary, goals: Array) -> Dictionary:
	var path := {}
	var index := -1
	# X 的世界、进度和地表块只读，切档、开门、破壁和水冰变化都会替换相应块。
	if not _last.is_empty() and is_same(_last.world, state.world) and is_same(_last.rooms, state.rooms) \
			and is_same(_last.terrain, state.get("terrain")) and _last.goals == goals \
			and _same_water(_last.water, state.get("water", {})):
		path = _last.path
		index = path.cells.find(here)
	if index < 0:
		path = _route(state.world, args, here, goals, state)
		if path.is_empty():
			return {}
		if state.world.is_read_only() and state.rooms.is_read_only() and state.has_all(["terrain", "water"]) \
				and state.terrain.is_read_only() and state.water.is_read_only():
			_last = {"world": state.world, "rooms": state.rooms, "terrain": state.terrain,
				"water": state.water, "goals": goals, "path": path}
		index = 0
	var turn := _turn(path.cells, index)
	var distance: int = path.distance - index
	return {"waypoint": turn.duplicate(), "target": path.cells.back().duplicate(), "goal": path.goal.duplicate(),
		"exit_id": path.exit_id, "distance": distance, "crossings": path.crossings,
		"walk_steps": distance - path.crossings, "direction": _direction(here, turn)}


static func _direction(here: Dictionary, turn: Dictionary) -> String:
	if turn.x != here.x:
		return "东" if turn.x > here.x else "西"
	if turn.y != here.y:
		return "南" if turn.y > here.y else "北"
	return ""


static func gate_action(room: Dictionary) -> String:
	return "向%s走入" % _direction(room.outside, room.gate)


static func _unreachable(state: Dictionary, args: Dictionary, here: Dictionary,
		site: String, goal: Dictionary) -> Dictionary:
	var world: Dictionary = state.world
	var name: String = world.sites[site].name
	var nearest := ""
	var sites: Array = world.sites.values()
	var back := _route(world, args, here, sites.map(func(p): return p.cell), state)
	if not back.is_empty():
		for place in sites:
			if place.cell == back.goal:
				nearest = place.name
				break
	var key := Grid.cell_key(goal) if not goal.is_empty() else "?"
	var tile := Grid.query(args, "A2.query", {"cell": goal}) if not goal.is_empty() else {}
	var reason := "道路不连通"
	if tile.is_empty():
		reason = "找不到入口"
	elif not tile.walkable:
		reason = "入口被阻挡" if tile.opaque else "入口水太深"
	var hint := "%s　暂无通路：%s" % [name, reason]
	if not nearest.is_empty():
		hint += "，可返回" + nearest
	hint += "（种子 %d，目标 %s）" % [state.meta.seed, key]
	return {"hint": hint, "waypoint": {}, "reason": reason, "return_site": nearest,
		"diagnostic": {"seed": state.meta.seed, "target": goal.duplicate()}}


static func _first_hint(here: Dictionary, turn: Dictionary, label: String) -> String:
	var direction := "沿廊向南"
	if turn.x > here.x:
		direction = "沿山路往东"
	elif turn.x < here.x:
		direction = "沿路往西"
	elif turn.y < here.y:
		direction = "沿廊向北"
	return "第一房 · %s　%s" % [label, direction]


static func project(state: Dictionary, args: Dictionary, here: Dictionary, view: Dictionary) -> Dictionary:
	if state.combat.status == "active":
		var alive := 0
		for enemy in state.combat.get("entities", []):
			if enemy.get("hp", 1) > 0:
				alive += 1
		var spawn: Dictionary = state.combat.get("spawn", {})
		var left: int = spawn.get("left", 0) + int(spawn.get("boss_pending", false))
		return {"waypoint": {}, "hint": "增援将至" if alive == 0 and left > 0 else "在场 %d · 待出 %d" % [alive, left]}
	var world: Dictionary = state.world
	if view.chapter_complete:
		return {"waypoint": {}, "hint": "初入蛊途 · 10/10　可继续行旅", "lines": []}
	var preview = args.get("preview_gate_id", view.interactable_gate_id)
	var focused := {}
	var title := ""
	var lines := []
	var hint := ""
	for choice in view.choices:
		var room: Dictionary = world.rooms[choice.gate_id.trim_suffix(":gate")]
		if focused.is_empty() or choice.gate_id == preview:
			focused = room
			title = choice.short
		if choice.gate_id == view.interactable_gate_id:
			var risk := "休整" if choice.get("safe", false) else "%d 敌" % choice.quota
			if choice.get("has_boss", false):
				risk = "首领＋%d 随从" % choice.quota
			hint = "%s　%s · %s　%s" % [choice.short, risk, choice.source, gate_action(room)]
		if view.depth == 2:
			var side := "出门正对面" if room.slot == 0 else "沿廊向南"
			lines.append("%s：%s %s" % [side, choice.short, choice.source])
		elif view.depth > 2:
			var cell := Gates.entry(room)
			var side := world.sites[room.site].name as String
			if cell.get("layout") == here.layout:
				side = ("东" if cell.x > here.x else "西" if cell.x < here.x else "") \
					+ ("南" if cell.y > here.y else "北" if cell.y < here.y else "")
			lines.append("%s · %s　%s" % [side if not side.is_empty() else "脚下", choice.short, choice.source])
	var goals := []
	var site := ""
	if not view.auto_enter_room_id.is_empty():
		return {"waypoint": {}, "hint": "已进入" + world.sites[state.nav.site].name, "lines": lines,
			"distance": 0, "walk_steps": 0, "crossings": 0, "exit_id": "", "direction": "",
			"target": here.duplicate(), "goal": here.duplicate()}
	if not focused.is_empty():
		goals = Gates.entries(focused)
		site = focused.site
	elif view.depth == 3 and world.sites.has("D4"):
		# 前两房地图尚无第三房门，先引到井下的石林秘洞。
		site = "D4"
		if state.nav.site == site:
			return {"waypoint": {}, "hint": "第三房 · " + world.sites[site].name}
		goals = [world.sites[site].cell]
	else:
		return {"waypoint": {}, "hint": ""}
	var leaving := false
	for id in state.rooms.trail:
		var cleared: Dictionary = world.rooms.get(id, {})
		if Gates.has_lock(cleared) and (here == cleared.get("gate") or Gates.contains(cleared, here)):
			goals = [Gates.entry(cleared)]
			leaving = true
			break
	var result := _arrow(state, args, here, goals)
	if result.is_empty():
		result = _unreachable(state, args, here, site, {} if goals.is_empty() else goals[0])
		result.lines = lines
		result.candidates = view.choices.map(func(c): return c.gate_id)
		return result
	if hint.is_empty():
		if view.depth == 1 and result.exit_id == "well_up":
			hint = "蛊窟在地表　" + ("F 沿井返回" if result.target == here else "回井边上行")
		elif view.depth == 3 and result.exit_id == "well_up_surface":
			hint = "第三房 · 石林秘洞　" + ("F 下井" if result.target == here else "回井边下井")
		elif not result.exit_id.is_empty():
			var action: String = EXITS.get(result.exit_id, "换层")
			hint = "%s · %s　%s%s" % [world.sites[site].name, title,
				"F " if result.target == here else "往%s，" % result.direction, action]
		elif view.depth == 1:
			hint = _first_hint(here, result.waypoint, view.choices[0].short)
		elif view.depth == 2:
			hint = "\n".join(lines)
		elif leaving:
			hint = "先向%s离开，再往%s" % [result.direction, world.sites[site].name]
		else:
			var action := "穿过房门" if Gates.has_lock(focused) else "走入区域"
			hint = "第%d房 · %s · %s　向%s，%s" % [view.depth, world.sites[site].name, title, result.direction, action]
	if view.retry:
		hint = "重试 · " + hint
	result.hint = hint
	result.lines = lines
	return result
