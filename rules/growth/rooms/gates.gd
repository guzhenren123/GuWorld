extends RefCounted

const Grid = preload("res://rules/growth/travel/grid.gd")
const Dungeon = preload("res://rules/dungeon/dungeon_state.gd")
const FOOT_RADIUS := 12.0


# gate_id 同时是界面的候选键。开放区域也可以有这个键，但不因此生成门格。
# 旧 D3/X0 只有 gate、outside、inside，shape_id="open" 指内部无柱，并非无锁。
static func gate_id(room: Dictionary) -> String:
	var key: String = room.get("gate_id", "")
	return key if not key.is_empty() else room.id + ":gate"


static func has_lock(room: Dictionary) -> bool:
	return room.get("has_lock", not room.get("gate", {}).is_empty())


static func contains(room: Dictionary, cell: Dictionary) -> bool:
	if cell.get("layout") != room.get("layout") or not cell.has_all(["layout", "x", "y"]):
		return false
	# 包围框不能填平河湾的缺口或两块空地之间的间隙。即使集合为空也不回退。
	var cells = room.get("cells")
	if cells is Dictionary:
		return cells.has(Grid.cell_key(cell))
	if cells is Array:
		return cell in cells
	var box: Dictionary = room.get("bounds", {})
	return box.has_all(["x", "y", "w", "h"]) and cell.x >= box.x and cell.x < box.x + box.w \
		and cell.y >= box.y and cell.y < box.y + box.h


# R2 用格子数组；也接受按 Grid.cell_key 建的集合。只有旧样例缺失 cells。
static func area_cells(room: Dictionary) -> Array:
	var cells = room.get("cells")
	if cells is Array:
		return cells
	var out := []
	if cells is Dictionary:
		for key in cells:
			var parts := str(key).split(":")
			if parts.size() == 3 and parts[0] == room.layout and parts[1].is_valid_int() and parts[2].is_valid_int():
				out.append({"layout": room.layout, "x": int(parts[1]), "y": int(parts[2])})
	else:
		var box: Dictionary = room.get("bounds", {})
		if box.has_all(["x", "y", "w", "h"]):
			for y in range(box.y, box.y + box.h):
				for x in range(box.x, box.x + box.w):
					out.append({"layout": room.layout, "x": x, "y": y})
	return out


static func entry(room: Dictionary) -> Dictionary:
	if has_lock(room):
		return room.get("outside", room.get("entry", {}))
	for cell in [room.get("entry", {})] + room.get("entry_cells", []) + [room.get("inside", {})]:
		if contains(room, cell):
			return cell
	var cells := area_cells(room)
	return {} if cells.is_empty() else cells.front()


# 锁房的 entry_cells 在锁内，不是交互目标。开放区可从任一实际入口走入。
static func entries(room: Dictionary) -> Array:
	var first := entry(room)
	if first.is_empty():
		return []
	var out := [first]
	if not has_lock(room):
		for cell in room.get("entry_cells", []):
			if cell not in out and contains(room, cell):
				out.append(cell)
	return out


# 组内顺序来自生成器。撤回后 picked 仍在，只有原门可重试。
static func candidates(state: Dictionary) -> Array:
	var progress: Dictionary = state.rooms
	if progress.trail.size() >= Dungeon.ROOMS_PER_CHAPTER:
		return []
	var group: Array = state.world.groups.get(progress.trail.size() + 1, [])
	if progress.picked.is_empty():
		return group
	return [progress.picked] if progress.picked in group else []


# RM 写入进度与 A8 发出带修订号的入场意图都需要完整的 v2 块。
static func valid_progress(p: Variant) -> bool:
	return p is Dictionary and p.get("trail") is Array and p.get("picked") is String \
		and p.get("attempts") is Dictionary and p.get("services") is Dictionary \
		and p.get("revision") is int and p.revision >= 0


# A single receipt stays a string, including those in existing saves.
# Additional purchases at the same market append to its ordered history.
static func claims(services: Dictionary, id: String) -> Array:
	if not services.has(id):
		return []
	var record = services[id]
	return record if record is Array else [record]


static func service_count(services: Dictionary) -> int:
	var count := 0
	for id in services:
		count += services[id].size() if services[id] is Array else 1
	return count


static func with_service(services: Dictionary, id: String, option: String) -> Dictionary:
	var result := services.duplicate()
	if services.has(id):
		result[id] = claims(services, id) + [option]
	else:
		result[id] = option
	return result


# 每次入场和结束各记一次，安全房也一样。不要用 A4.resolved_ids 计数：
# 安全房无需发起战斗。R2 的静态探路视图只提供 trail/picked。
static func pending_entry(progress: Dictionary) -> bool:
	if progress.picked.is_empty():
		return false
	if not progress.has("revision"):
		return true
	if not progress.get("attempts") is Dictionary or not progress.get("services") is Dictionary:
		return false
	var count := 0
	for n in progress.attempts.values():
		if not n is int or n < 1:
			return false
		count += n
	return progress.attempts.has(progress.picked) and progress.revision == 2 * count - 1 + service_count(progress.services)


static func encounter_id(state: Dictionary, id: String, attempt: int) -> String:
	return "%s:%s:%d" % [state.meta.character_id, id, attempt]


# A8 产生边界意图、RM 显示与接受重试必须核对同一份已结束的战果。
static func retry_ready(state: Dictionary) -> bool:
	var p: Dictionary = state.rooms
	var combat: Dictionary = state.combat
	if p.picked.is_empty() or combat.status not in ["retreat", "defeat"] or pending_entry(p):
		return false
	var attempt: int = p.attempts.get(p.picked, 0)
	var previous := encounter_id(state, p.picked, attempt)
	return attempt > 0 and combat.get("character_id", state.meta.character_id) == state.meta.character_id \
		and combat.get("encounter_id") == previous and combat.get("room_id") == p.picked \
		and combat.get("resolved_ids", {}).get(previous) == combat.status


static func ready(state: Dictionary) -> bool:
	return state.combat.status in ["idle", "won"] if state.rooms.picked.is_empty() else retry_ready(state)


# 五态描述的是房次进度，只有 has_lock 的入口才改变碰撞。放行只读 X 的
# gate_pass，不接受客户端参数；撤回后即使误传旧授权也不能再开门。
static func status(state: Dictionary, key: String) -> String:
	var id := key.trim_suffix(":gate")
	var room: Dictionary = state.world.get("rooms", {}).get(id, {})
	var progress: Dictionary = state.get("rooms", {})
	if room.is_empty() or gate_id(room) != key or progress.is_empty():
		return "locked"
	if id in progress.trail:
		return "cleared"
	if room.depth != progress.trail.size() + 1 or id not in candidates(state):
		return "locked"
	var combat: Dictionary = state.get("combat", {})
	if combat.get("status") == "active":
		return "active"
	if progress.picked == id and has_lock(room) and state.get("gate_pass") == key and pending_entry(progress):
		# finish 与 RM.retreat 之间仍有未结算入场，但旧尝试已经结束，不能重用授权。
		if combat.get("room_id") == id and state.has("meta") and combat.get("encounter_id") == \
				encounter_id(state, id, progress.get("attempts", {}).get(id, 0)):
			return "candidate"
		return "passing"
	return "candidate"


static func surface(state: Dictionary, key: String) -> Dictionary:
	var mode := status(state, key)
	var room: Dictionary = state.world.get("rooms", {}).get(key.trim_suffix(":gate"), {})
	var open := mode in ["cleared", "passing"] or (not room.is_empty() and gate_id(room) == key and not has_lock(room))
	return {"gate_id": key, "gate_state": mode, "material": "." if open else "#",
		"walkable": open, "opaque": not open, "wet": false, "destructible": false}


# A8 的边界触发和 RM.inspect/enter 共用判定；不在当前组的开放区仍是普通地面。
static func open_at(state: Dictionary, cell: Dictionary, previous := {}) -> String:
	if not state.has("rooms") or not ready(state):
		return ""
	for id in candidates(state):
		var room: Dictionary = state.world.rooms[id]
		if not has_lock(room) and contains(room, cell) and not contains(room, previous):
			return id
	return ""


# 只有人物从门外迎着门槛走，且 A2 首先扫到这扇门，才选中分支。
# 沿廊擦过门边、从侧墙撞上门角、停在门外格都不算。允许斜向走入。
static func gate_on_contact(state: Dictionary, sweep: Dictionary, to: Dictionary) -> String:
	var cell: Dictionary = sweep.get("cell", {})
	if not state.has("rooms") or cell.is_empty() or sweep.get("hit") != true:
		return ""
	var key: String = state.world.get("gate_by_cell", {}).get(Grid.cell_key(cell), "")
	if key.is_empty() or not ready(state) or status(state, key) != "candidate":
		return ""
	var room: Dictionary = state.world.rooms[key.trim_suffix(":gate")]
	if not has_lock(room) or cell != room.gate \
			or not Grid.contains(state.world.layouts[room.layout], sweep.pos, room.outside):
		return ""
	var normal := Vector2(cell.x - room.outside.x, cell.y - room.outside.y)
	var motion := Vector2(to.x - state.nav.pos.x, to.y - state.nav.pos.y)
	var inward := motion.dot(normal)
	return room.id if inward > 0.0 and inward + 0.001 >= absf(motion.cross(normal)) else ""


# 换层、快行和回营是离散落脚，没有 A2.sweep 穿过沿途的锁。
static func can_land(state: Dictionary, cell: Dictionary) -> bool:
	if not state.has("rooms"):
		return true
	for room in state.world.rooms.values():
		if has_lock(room) and room.id not in state.rooms.trail and (contains(room, cell) \
				or cell == room.get("gate") or cell in room.get("lock_cells", [])):
			return false
	return true


static func valid_foot(state: Dictionary, args: Dictionary, cell: Dictionary, position := {}) -> bool:
	if not Grid.walkable(args, cell):
		return false
	var pos: Dictionary = state.nav.pos if position.is_empty() else position
	return Grid.query(args, "A2.sweep", {"from": pos, "to": pos, "radius": FOOT_RADIUS}).get("hit") == false


# 贴墙时脚点可能离格心还有一段。射线只到门外格心，绝不预先开门。
static func can_confirm(state: Dictionary, args: Dictionary, room: Dictionary, here: Dictionary) -> bool:
	if here.get("site") != room.site or status(state, gate_id(room)) != "candidate" or not ready(state):
		return false
	if not has_lock(room):
		return open_at(state, here.cell) == room.id and valid_foot(state, args, here.cell)
	if here.cell != room.outside or not valid_foot(state, args, here.cell):
		return false
	var outside := Grid.center(state.world, room.outside)
	return not outside.is_empty() and Grid.query(args, "A2.trace",
		{"from": state.nav.pos, "to": outside}).get("clear") == true


# X 分两次提交 A8.move。即使拿到过门视图，也只能对齐门外格心，再直行到门内格心。
static func allows_step(state: Dictionary, here: Dictionary, to: Dictionary) -> bool:
	if not state.gate_pass is String or status(state, state.gate_pass) != "passing":
		return false
	var room: Dictionary = state.world.rooms[state.rooms.picked]
	if here.cell != room.outside:
		return false
	var outside := Grid.center(state.world, room.outside)
	return to == outside or (here.pos == outside and to == Grid.center(state.world, room.inside))
