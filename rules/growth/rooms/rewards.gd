extends RefCounted

const Ports = preload("res://rules/growth/integration/ports.gd")
const Services = preload("res://rules/growth/rooms/services.gd")
const Dungeon = preload("res://rules/dungeon/dungeon_state.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const SOURCES := {
	"gu_room": "猎兽拾元石", "mine_room": "寻矿脉采元石", "relic_room": "开宝匣取蛊材",
	"elite_room": "精英掉凡材", "boss_room": "首领掉灵材",
	"shop_room": "交易补给", "forge_room": "温养蛊虫", "event_room": "自择奇遇",
}


# 路标只说明当地可做的事。进度、击杀、实拾和搜寻各自记账。
static func preview(room: Dictionary, difficulty_id: String) -> Dictionary:
	if room.get("chapter") != 1 or not room.get("depth") is int or room.depth < 1 \
			or room.depth > Dungeon.ROOMS_PER_CHAPTER or not Dungeon.ROOM_TYPES.has(room.get("room_type")) \
			or difficulty_id not in Run.DIFFICULTY.ORDER:
		return {}
	return {"safe": room.room_type in Dungeon.SAFE_POOL, "source": SOURCES[room.room_type]}


static func empty_hunt() -> Dictionary:
	return {"xp": 0, "mortal": 0, "spirit": 0}


# 仅在 A4 接受了目标死亡的那一帧调用。掉落的元石与杀敌经验分开。
static func hunt(run: Run, enemy: Dictionary, tally: Dictionary) -> void:
	var xp := 40 if enemy.is_boss else 10 if enemy.is_elite else 5
	run.gain_xp(xp)
	tally.xp += xp
	if enemy.is_elite:
		var material := "spirit" if enemy.is_boss else "mortal"
		Run.REFINE.add_materials(run.refinement, {material: 1})
		tally[material] += 1


static func search(run: Run, point: Dictionary, hp: float) -> Dictionary:
	var gold := 0
	var materials := {}
	var gains := PackedStringArray()
	match point.kind:
		"pack":
			gold = 6
			materials = {"mortal": 1}
		"mine":
			gold = 18
		"chest":
			materials = {"mortal": 2, "spirit": 1}
		"spring":
			var maximum: float = run.compute_stats().max_hp
			var healed := minf(maximum - hp, ceilf(maximum * 0.25))
			if healed <= 0:
				return Ports.result("unmet", {"reason": "气血已满，受伤后可回来疗伤"})
			hp += healed
			gains.append("气血 +%s" % String.num(healed, 2))
		_:
			return Ports.result("bad_input")
	if gold > 0:
		run.gold += gold
		gains.append("元石 +%d" % gold)
	if not materials.is_empty():
		Run.REFINE.add_materials(run.refinement, materials)
		for key in materials:
			gains.append("%s +%d" % [Run.REFINE.MATERIAL_NAMES[key], materials[key]])
	var message := "%s · %s" % [point.label, "　".join(gains)]
	run.add_log(message)
	return Ports.result("ok", {"find_id": point.id, "hp": hp, "message": message, "gold": gold, "materials": materials})


# 到访和战斗结束只记进度与当次实绩。掉落、搜寻、交易都不能由此函数补发。
static func settle(run: Run, context: Dictionary) -> Dictionary:
	if run == null or not context.get("room") is Dictionary or not context.get("trail") is Array \
			or not context.get("encounter_id") is String or typeof(context.get("hp")) not in [TYPE_INT, TYPE_FLOAT] \
			or not is_finite(context.hp):
		return Ports.result("bad_input")
	var room: Dictionary = context.room
	var detail := preview(room, run.difficulty_id)
	if detail.is_empty() or not room.get("id") is String or room.id.is_empty():
		return Ports.result("bad_input")
	if room.id in context.trail:
		return Ports.result("already_claimed")
	if room.depth != context.trail.size() + 1:
		return Ports.result("stale")
	if context.hp <= 0 or (not detail.safe and context.encounter_id.strip_edges().is_empty()):
		return Ports.result("blocked")
	for key in ["gold_before", "picked_gold", "upkeep"]:
		if not context.get(key) is int or context[key] < 0:
			return Ports.result("bad_input")
	var tally = context.get("hunt", empty_hunt())
	if context.get("collected_gold", 0) != 0 or not tally is Dictionary:
		return Ports.result("bad_input")
	for key in empty_hunt():
		if not tally.get(key) is int or tally[key] < 0:
			return Ports.result("bad_input")
	if detail.safe and (context.picked_gold != 0 or context.upkeep != 0 or tally != empty_hunt() \
			or run.gold != context.gold_before):
		return Ports.result("bad_input")

	if not detail.safe:
		Run.REFINE.recover_injuries_after_battle(run.refinement)
		run.cult.dark_limit_unsealed = false
		Services.prepare_upgrades(run)
	detail.merge({
		"economy": 2, "xp": tally.xp, "net_mortal": tally.mortal, "net_spirit": tally.spirit,
		"room_id": room.id, "encounter_id": context.encounter_id, "room_type": room.room_type,
		"difficulty_id": run.difficulty_id,
		"gold_before": context.gold_before, "picked_gold": context.picked_gold,
		"upkeep": context.upkeep, "upkeep_due": run.cult.get("gu_feed_due", 0),
		"net_gold": run.gold - context.gold_before, "pending_upgrades": Services.pending_upgrades(run),
	})
	return Ports.result("ok", {"hp": context.hp, "settlement": detail})
