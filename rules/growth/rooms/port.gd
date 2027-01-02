extends RefCounted

const Ports = preload("res://rules/growth/integration/ports.gd")
const Grid = preload("res://rules/growth/travel/grid.gd")
const Route = preload("res://rules/growth/rooms/route.gd")
const Rewards = preload("res://rules/growth/rooms/rewards.gd")
const Gates = preload("res://rules/growth/rooms/gates.gd")
const Guidance = preload("res://rules/growth/rooms/guidance.gd")
const Dungeon = preload("res://rules/dungeon/dungeon_state.gd")


static func initial_state() -> Dictionary:
	return {"trail": [], "picked": "", "attempts": {}, "services": {}, "revision": 0}


# RM 只提交 rooms。X 在同一事务内采用移动、人物、命令账及进度：
# 有锁先 enter 后两段 A8.move，无锁在 A8 到达区域时 enter，保持当前脚点。
# 安全房随即 Rewards.settle(run, context) + RM.settle，不启动 A4。
static func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
	if op not in ["inspect", "enter", "settle", "retreat", "service"]:
		return Ports.result("unsupported")
	if not state.get("meta") is Dictionary or not state.meta.get("character_id") is String \
			or state.meta.character_id.is_empty():
		return Ports.result("bad_input")
	var role: String = state.meta.character_id
	if args.get("character_id", role if op == "inspect" else "") != role:
		return Ports.result("stale")
	if op != "inspect":
		var command = args.get("command_id")
		if not command is String or command.strip_edges().is_empty():
			return Ports.result("bad_input")
		if state.get("journal", {}).get("commands", {}).has(command):
			return Ports.result("ok", {"duplicate": true})
	var progress = state.get("rooms")
	if not Gates.valid_progress(progress) or not state.get("world") is Dictionary \
			or not state.world.get("rooms") is Dictionary or not state.world.get("groups") is Dictionary \
			or not state.get("combat") is Dictionary or not state.combat.get("status") is String \
			or not state.get("nav") is Dictionary:
		return Ports.result("bad_input")
	if op != "inspect" and (not args.get("expected_revision") is int or args.expected_revision != progress.revision):
		return Ports.result("stale")
	# 保留独立调用的 Ports 引用直至所有查询完成；Callable 不会持有它的宿主。
	var ports: Ports
	if not args.has("services"):
		ports = Ports.new()
		ports.modules = {"A1": preload("res://rules/growth/world/port.gd"),
			"A2": preload("res://rules/growth/terrain/port.gd"), "A3": preload("res://rules/growth/water/port.gd")}
		args = args.merged({"services": ports.services(state)})
	if not args.services is Dictionary or Grid.position(state.nav.get("pos")).is_empty():
		return Ports.result("bad_input")
	if op in ["settle", "retreat"]:
		return _finish(op, state, args)
	var here := Grid.locate(state.world, args, state.nav.pos)
	if here.is_empty() or here.site != state.nav.get("site"):
		return Ports.result("blocked")
	match op:
		"inspect":
			return _inspect(state, args, here)
		"enter":
			return _enter(state, args, here)
		_:
			return _service(state, args, here)


static func _inspect(state: Dictionary, args: Dictionary, here: Dictionary) -> Dictionary:
	var done: int = state.rooms.trail.size()
	var picked: Dictionary = state.world.rooms.get(state.rooms.picked, {})
	var value := {"revision": state.rooms.revision, "depth": mini(done + 1, Dungeon.ROOMS_PER_CHAPTER),
		"completed": done, "chapter_complete": done == Dungeon.ROOMS_PER_CHAPTER,
		"can_retreat": state.combat.status == "active" and not picked.is_empty()
			and picked.room_type not in Dungeon.SAFE_POOL and Gates.pending_entry(state.rooms),
		"retry": Gates.retry_ready(state),
		"choices": [], "interactable_gate_id": "", "auto_enter_room_id": "", "waypoint": {}}
	var difficulty: String = state.get("difficulty_id", "standard")
	for id in Gates.candidates(state):
		var room: Dictionary = state.world.rooms[id]
		var offer := Rewards.preview(room, difficulty)
		if offer.is_empty():
			return Ports.result("bad_input")
		var quota := Route.quota(room, difficulty)
		var info: Dictionary = Dungeon.ROOM_TYPES[room.room_type]
		var key := Gates.gate_id(room)
		var has_lock := Gates.has_lock(room)
		var choice := {"gate_id": key, "site": room.site,
			"short": info.name if room.depth == 1 else info.short,
			"quota": quota.total, "source": offer.source,
			"locked": Gates.status(state, key) != "candidate" or not Gates.ready(state)}
		# X0 1.6 对前两房逐字段比对。旧 choices 缺省为有锁；locked 表示当前
		# 不能选择，与是否存在实体锁分开。只投影入口，不泄露区域或刷怪点。
		if room.depth > 2 or not has_lock:
			choice.merge({"room_id": id, "has_lock": has_lock, "entry": Gates.entry(room).duplicate(),
				"safe": offer.safe, "has_boss": quota.has_boss, "elites": quota.elites})
		value.choices.append(choice)
		if Gates.can_confirm(state, args, room, here):
			if has_lock:
				value.interactable_gate_id = key
			else:
				value.auto_enter_room_id = id
	value.merge(Guidance.project(state, args, here.cell, value), true)
	return Ports.result("ok", value)


static func _changed(next: Dictionary, value: Dictionary) -> Dictionary:
	next.revision += 1
	var reply := Ports.result("ok", value)
	reply.patch["rooms"] = next
	return reply


static func _enter(state: Dictionary, args: Dictionary, here: Dictionary) -> Dictionary:
	var progress: Dictionary = state.rooms
	for id in Gates.candidates(state):
		var room: Dictionary = state.world.rooms[id]
		# 对无锁区域，X 可直接提交脚下的 room_id。两个标识都传时必须同指一房。
		var key := Gates.gate_id(room)
		if args.get("room_id", id) != id or args.get("gate_id", key) != key \
				or (not args.has("gate_id") and (Gates.has_lock(room) or not args.has("room_id"))) \
				or not Gates.can_confirm(state, args, room, here):
			continue
		var next := progress.duplicate(true)
		next.picked = id
		next.attempts[id] = next.attempts.get(id, 0) + 1
		var value := {"room_id": id, "encounter_id": Gates.encounter_id(state, id, next.attempts[id])}
		if room.depth > 2 or not Gates.has_lock(room):
			value.merge({"has_lock": Gates.has_lock(room), "safe": room.room_type in Dungeon.SAFE_POOL})
		return _changed(next, value)
	return Ports.result("blocked")


# 战斗只采用本次 A4.finish 的回执。安全房没有战果，改验本次入场和实际落脚。
static func _finish(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
	var progress: Dictionary = state.rooms
	var id: String = progress.picked
	if id.is_empty() or id not in Gates.candidates(state) or args.get("room_id", id) != id:
		return Ports.result("stale")
	var attempt: int = progress.attempts.get(id, 0)
	var encounter := Gates.encounter_id(state, id, attempt)
	var combat: Dictionary = state.combat
	if attempt <= 0 or args.get("encounter_id", combat.get("encounter_id")) != encounter \
			or not Gates.pending_entry(progress) \
			or combat.get("character_id", state.meta.character_id) != state.meta.character_id:
		return Ports.result("stale")
	var room: Dictionary = state.world.rooms[id]
	var safe: bool = room.room_type in Dungeon.SAFE_POOL
	if safe:
		if op != "settle" or attempt != 1 or combat.status not in ["idle", "won"] or state.get("journal", {}).get("hp", 1) <= 0:
			return Ports.result("blocked")
		var here := Grid.locate(state.world, args, state.nav.pos)
		if here.get("site") != room.site or state.nav.get("site") != room.site \
				or not Gates.contains(room, here.cell) or not Gates.valid_foot(state, args, here.cell):
			return Ports.result("blocked")
	else:
		if combat.get("room_id") != id or combat.get("nest_id") != id or combat.get("encounter_id") != encounter:
			return Ports.result("stale")
		if combat.get("resolved_ids", {}).get(encounter) != combat.status:
			return Ports.result("blocked")
	var next := progress.duplicate(true)
	var result := {"room_id": id, "encounter_id": encounter}
	if op == "settle":
		if not args.has_all(["room_id", "encounter_id"]) or (not safe and (combat.status != "won" \
				or combat.get("cleared_nests", {}).get(id) != encounter)):
			return Ports.result("blocked")
		if room.room_type == "boss_room" and (combat.get("boss") != true \
				or not combat.get("spawn") is Dictionary or combat.spawn.get("boss_defeated") != true \
				or combat.spawn.get("boss_spawned") != true or combat.spawn.get("boss_pending") != false \
				or combat.spawn.get("left") != 0 or combat.get("entities") != []):
			return Ports.result("blocked")
		next.trail.append(id)
		next.picked = ""
		if room.depth > 2:
			result.merge({"safe": safe, "chapter_complete": next.trail.size() == Dungeon.ROOMS_PER_CHAPTER})
	else:
		# X 先核对确认意图、执行 A4.finish，再记本次撤出/失败并调用 A8.return_camp。
		if combat.status not in ["retreat", "defeat"] or args.get("confirmed", true) != true:
			return Ports.result("blocked")
	return _changed(next, result)


# 已到访的地点可以回来。商坊按每种货品记库存，其余地点记录一次选择。
static func _service(state: Dictionary, args: Dictionary, here: Dictionary) -> Dictionary:
	var progress: Dictionary = state.rooms
	var id = args.get("room_id")
	var option = args.get("option_id")
	if not option is String or option.strip_edges().is_empty() or not id is String:
		return Ports.result("bad_input")
	if id not in progress.trail or not Gates.ready(state) or not state.world.rooms.has(id):
		return Ports.result("blocked")
	var room: Dictionary = state.world.rooms[id]
	if room.room_type not in Dungeon.SAFE_POOL or room.site != here.site or not Gates.contains(room, here.cell) \
			or not Gates.valid_foot(state, args, here.cell):
		return Ports.result("blocked")
	if progress.services.has(id) and (room.room_type != "shop_room" or option in Gates.claims(progress.services, id)):
		return Ports.result("already_claimed")
	var next := progress.duplicate(true)
	next.services = Gates.with_service(progress.services, id, option)
	return _changed(next, {"room_id": id, "option_id": option})
