extends RefCounted

const DungeonState = preload("res://rules/dungeon/dungeon_state.gd")
const Difficulty = preload("res://rules/brotato/difficulty.gd")
const GENERATOR_VERSION := 2
const CHAPTER := 1


static func build(defs, seed_value: Variant, start_arena_id: String) -> Array[Dictionary]:
	# 在入口检查原始类型，避免浮点种子被 int 形参静默截断。
	if not seed_value is int or start_arena_id not in DungeonState.CHAPTERS[CHAPTER - 1].arenas:
		return []
	if not (defs is Object or defs is Dictionary) or not defs.get("arenas_by_id") is Dictionary \
			or not defs.arenas_by_id.get(start_arena_id) is Dictionary:
		return []

	var state := DungeonState.new()
	state.chapter = CHAPTER
	state.arena_id = start_arena_id
	state.start_arena_id = start_arena_id
	# 路线独占随机流；只抽到首领门，不调用第 10 房的跨章选门。
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var rooms: Array[Dictionary] = [_candidate(CHAPTER, 1, 0, "gu_room", start_arena_id)]
	for depth in range(1, DungeonState.ROOMS_PER_CHAPTER):
		state.room = depth
		var portals := state.roll_next_portals(defs, rng)
		# 下次 roll 会清空同一数组，按本次门序取出目标字段。
		for slot in portals.size():
			var portal := portals[slot]
			rooms.append(_candidate(portal.target_chapter, portal.target_room, slot,
				portal.room_type, portal.target_arena_id))
	return rooms


static func _candidate(chapter: int, depth: int, slot: int, room_type: String, arena_id: String) -> Dictionary:
	# X0 路线的 slot 从 0 起；落图时由 A1 用 id + ":gate" 标识房门。
	return {
		"id": "c%d.r%02d.%s" % [chapter, depth, "abc"[slot]],
		"chapter": chapter, "depth": depth, "slot": slot,
		"room_type": room_type, "arena_id": arena_id,
	}


static func quota(room: Dictionary, difficulty_id: String) -> Dictionary:
	# 仅借用敌人编制和难度曲线，不引入旧旅程的经济规则。
	if difficulty_id not in Difficulty.ORDER or not room.get("chapter") is int or room.chapter != CHAPTER \
			or not room.get("depth") is int or room.depth < 1 or room.depth > DungeonState.ROOMS_PER_CHAPTER \
			or not room.get("room_type") is String or not DungeonState.ROOM_TYPES.has(room.room_type):
		return {}
	if (room.depth == 1 and room.room_type != "gu_room") \
			or (room.depth == 2 and room.room_type not in DungeonState.COMBAT_POOL) \
			or (room.depth == DungeonState.ROOMS_PER_CHAPTER) != (room.room_type == "boss_room"):
		return {}

	var state := DungeonState.new()
	state.chapter = room.chapter
	state.room = room.depth
	state.room_type = room.room_type
	var profile := Difficulty.profile(difficulty_id)
	var result := state.room_quota(profile)
	result["wave"] = state.effective_wave_index()
	# total 已含强制精英，首领另计。这里给出最终血量；EnemyAI 的模板仍须传基础值。
	result["boss_hp"] = state.boss_hp_for_chapter() * float(profile.boss_hp) if result.has_boss else 0
	return result
