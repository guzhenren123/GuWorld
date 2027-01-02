extends RefCounted

const Ports = preload("res://rules/growth/integration/ports.gd")
const World = preload("res://rules/growth/world/port.gd")
const Gates = preload("res://rules/growth/rooms/gates.gd")
const Dungeon = preload("res://rules/dungeon/dungeon_state.gd")
const Events = preload("res://rules/dungeon/dungeon_events.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const FORGE := {
	"spirit": {"stat": "stat_max_hp", "gain": 3, "name": "灵材锻体"},
	"rare": {"stat": "stat_percent_damage", "gain": 8, "name": "珍材淬锋"},
}


# 在脱战的私有人物上补齐尚未生成的一组。沿用 RunState 的快照字段和选项。
static func prepare_upgrades(run: Run) -> void:
	if run.insight_pending_levels > 0 and run.insight_offers.is_empty():
		run.insight_offers = Run.DAO.generate_insight_offers(run.all_path_ids(), run)
	if run.pending_levelups > 0 and run.levelup_choices.is_empty():
		run.roll_levelup_choices()


# 保留 X0 的原选项和顺序。用待领队首的等级标识这一组：再升级时不变，确认后前进。
# 这样即使下一组也有同一属性或流派，旧按钮换命令号重发也不能消费下一次。
static func pending_upgrades(run: Run) -> Array:
	var pending := []
	if run.pending_levelups > 0:
		var level := run.level - run.pending_levelups + 1
		var ids: Array[String] = []
		for choice in run.levelup_choices:
			ids.append("levelup:%d:%s" % [level, choice.stat] if _valid_stat(choice) else "")
		pending.append({"kind": "levelup", "count": run.pending_levelups,
			"choices": run.levelup_choices.duplicate(true), "option_ids": ids})
	if run.insight_pending_levels > 0:
		var level := run.level - run.insight_pending_levels + 1
		var ids: Array[String] = []
		for path in run.insight_offers:
			ids.append("insight:%d:%s" % [level, path] if run.defs.paths.names.has(path) else "")
		pending.append({"kind": "insight", "count": run.insight_pending_levels,
			"choices": run.insight_offers.duplicate(), "option_ids": ids, "skip_id": "insight:%d:skip" % level})
	return pending


# 旧人物恢复只校验候选数组的类型。不给损坏条目签发按钮 ID，也不在读取时重抽。
static func _valid_stat(choice: Variant) -> bool:
	if not choice is Dictionary or not choice.get("value") is int or not choice.get("tier") is int or choice.tier < 0:
		return false
	for entry in Run.UPGRADE_POOL:
		if entry.stat == choice.get("stat"):
			return choice.tier < entry["values"].size() and choice.value == entry["values"][choice.tier]
	return false


# X 在非战时传入私有人物。确认不领取房间服务；成功后须一并保存人物与最新待选。
static func choose_upgrade(run: Run, option_id: String) -> Dictionary:
	if run == null or option_id.is_empty():
		return Ports.result("bad_input")
	for group in pending_upgrades(run):
		var index: int = group.option_ids.find(option_id)
		var skip: bool = option_id == group.get("skip_id", "")
		if index < 0 and not skip:
			continue
		var value := {"kind": group.kind, "option_id": option_id}
		if group.kind == "levelup":
			var choice: Dictionary = group.choices[index]
			if not run.pick_levelup_stat(index):
				return Ports.result("stale")
			value.merge({"stat": choice.stat, "gain": choice.value, "message": run.stat_gain_text(choice.stat, choice.value)})
		else:
			var path: String = "skip" if skip else group.choices[index]
			if not skip and run.preview_level_insight(path).insight_gain <= 0:
				return Ports.result("unmet", {"reason": "该流派造诣已满"})
			var marks := int(run.marks.get(path, 0))
			var picked := run.pick_level_insight(path)
			if not picked.ok:
				return Ports.result("stale")
			value.merge({"path": path, "gain": picked.get("gained", 0),
				"marks_gain": int(run.marks.get(path, 0)) - marks, "skipped": skip})
			value.message = "已跳过本次参悟" if skip else "%s心印 +%d" % [run.path_name(path), value.gain]
		value.pending_upgrades = pending_upgrades(run)
		return Ports.result("ok", value)
	return Ports.result("stale", {"reason": "该升级选项已失效"})


# 仅约束服务，不参与下一房的开门条件。按实际脚点判断，同一地点可有多个安全房。
static func can_use(state: Dictionary, room_id: String) -> bool:
	if not state.get("rooms") is Dictionary or not state.rooms.get("trail") is Array \
			or not state.get("nav") is Dictionary or not state.get("combat") is Dictionary \
			or not state.get("world") is Dictionary or not state.world.get("rooms") is Dictionary:
		return false
	var rooms: Dictionary = state.rooms
	var trail: Array = rooms.trail
	if room_id.is_empty() or room_id not in trail or not rooms.get("services") is Dictionary \
			or not state.combat.has("status") or not Gates.ready(state):
		return false
	var room = state.world.rooms.get(room_id)
	if not room is Dictionary or room.get("id") != room_id or room.get("chapter") != 1 or room.get("depth") != trail.find(room_id) + 1 \
			or (room.get("room_type") != "shop_room" and rooms.services.has(room_id)) \
			or room.get("room_type") not in Dungeon.SAFE_POOL or not room.get("layout") is String \
			or not room.get("bounds") is Dictionary or not room.bounds.has_all(["x", "y", "w", "h"]):
		return false
	var foot := World.locate({"world": state.world, "pos": state.nav.get("pos")})
	return foot.found and not foot.site.is_empty() and state.nav.get("site") == foot.site \
		and room.get("site") == foot.site and Gates.contains(room, foot.cell)


# 只读预览。价格来自商队和首章补货表；奇遇的消耗、效果及可选项由原事件提供。
static func service_options(run: Run, state: Dictionary, room_id: String) -> Array:
	if run == null or not can_use(state, room_id):
		return []
	var room: Dictionary = state.world.rooms[room_id]
	var options := _options(run, room, _event(run, state, room))
	var sold := Gates.claims(state.rooms.services, room_id)
	return options.filter(func(o): return o.option_id not in sold)


static func _options(run: Run, room: Dictionary, event: Dictionary) -> Array:
	var options := []
	match room.room_type:
		"shop_room":
			var caravan: Dictionary = run.ext.recipes_full.get("caravan", {})
			for material in caravan:
				var offer: Dictionary = caravan[material]
				options.append({"kind": "material", "option_id": "material:" + material, "material": material,
					"label": "购入%s" % offer.name, "price": int(offer.gold), "cost_desc": "%d 元石" % offer.gold,
					"detail": "%s ×1" % offer.name, "reason": "元石不足" if run.gold < offer.gold else ""})
			var supply := Events.chapter1_supply_offer(run, room.chapter, room.room_type)
			if not supply.is_empty():
				options.append({"kind": "supply", "option_id": "supply:" + supply.id, "item_id": supply.id,
					"label": supply.name, "price": supply.cost, "cost_desc": "%d 元石" % supply.cost,
					"detail": "首章补货 ×1", "reason": "元石不足" if run.gold < supply.cost else ""})
		"forge_room":
			for slot in run.weapons.size():
				var weapon: String = run.weapons[slot].id
				var name: String = run.defs.weapons_by_id[weapon].name
				var key := "slot_%d" % slot
				var injured: bool = run.refinement.injured_weapons.get(key, 0) > 0
				var reason := ""
				if not Run.REFINE.has_materials(run.refinement, {"mortal": 1}):
					reason = "需要 1 凡材"
				elif not injured and run.refinement.nurtured_weapons.get(key, false):
					reason = "已完成护持"
				options.append({"kind": "nurture", "option_id": "nurture:%d:%s" % [slot, weapon],
					"slot": slot, "weapon_id": weapon, "label": "温养 %d · %s" % [slot + 1, name],
					"cost_desc": "1 凡材", "detail": "治愈轻伤" if injured else "护持蛊虫", "reason": reason})
			for material in FORGE:
				var recipe: Dictionary = FORGE[material]
				var cost := "1 %s" % Run.REFINE.MATERIAL_NAMES[material]
				options.append({"kind": "forge", "option_id": "forge:" + material, "material": material,
					"label": recipe.name, "cost_desc": cost, "detail": run.stat_gain_text(recipe.stat, recipe.gain),
					"reason": "" if Run.REFINE.has_materials(run.refinement, {material: 1}) else "需要 " + cost})
		"event_room":
			for choice in event.get("choices", []):
				var detail: String = choice.detail
				if choice.id == "rest_essence":
					var missing := float(run.cult.zuida_zhenyuan) - float(run.cult.zhenyuan)
					detail = _rest_detail(clampf(missing, 0.0, 80.0), 10)
				options.append({"kind": "event", "option_id": "event:%s:%s" % [event.id, choice.id],
					"event_id": event.id, "title": event.title, "choice_id": choice.id, "label": choice.label,
					"cost_desc": choice.cost_desc, "detail": detail, "reason": ""})
	for option in options:
		option.room_id = room.id
	return options


static func _rest_detail(essence: float, gold: int) -> String:
	return "真元+%s、元石%+d" % [essence, gold]


# 首章旧奇遇按起程秘境和全局房次记账，不跟脚下地名变化。
static func _event(run: Run, state: Dictionary, room: Dictionary) -> Dictionary:
	if room.room_type != "event_room":
		return {}
	var arena = state.get("meta", {}).get("start_arena_id", room.get("arena_id", run.arena_id))
	if arena not in Dungeon.CHAPTERS[0].arenas or room.get("arena_id", arena) != arena:
		return {}
	return Events.event_for_room(run, room.chapter, arena, room.depth)


# X 传入私有人物与领取前的只读视图；只按当前候选匹配 ID。RM 独占 services，
# X 将成功的 RM 补丁、人物和命令号一同采用，任一步失败都丢弃本次副本。
static func service(run: Run, state: Dictionary, room_id: String, option_id: String) -> Dictionary:
	if run == null or room_id.is_empty() or option_id.is_empty():
		return Ports.result("bad_input")
	if not can_use(state, room_id):
		if state.get("rooms") is Dictionary and state.rooms.get("services") is Dictionary and state.rooms.services.has(room_id):
			return Ports.result("already_claimed")
		return Ports.result("blocked")
	var room: Dictionary = state.world.rooms[room_id]
	if option_id in Gates.claims(state.rooms.services, room_id):
		return Ports.result("already_claimed")
	var event := _event(run, state, room)
	for option in _options(run, room, event):
		if option.option_id != option_id:
			continue
		if not option.reason.is_empty():
			return Ports.result("unmet", {"reason": option.reason})
		var gold := run.gold
		var mortal: int = run.refinement.materials.mortal
		var spirit: int = run.refinement.materials.spirit
		var rare: int = run.refinement.materials.rare
		var essence: float = run.cult.zhenyuan
		var result: Dictionary
		match option.kind:
			"material":
				# The price comes from the same catalog as the preview. Stock
				# belongs to this stall, independent of the arena's wave counter.
				run.gold -= option.price
				Run.REFINE.add_materials(run.refinement, {option.material: 1})
				result = {"ok": true}
			"supply":
				result = Events.buy_chapter1_supply(run, room.chapter, room.room_type)
			"nurture":
				result = run.nurture_weapon(option.slot)
			"forge":
				var recipe: Dictionary = FORGE[option.material]
				if not Run.REFINE.spend_materials(run.refinement, {option.material: 1}):
					return Ports.result("unmet", {"reason": "蛊材不足"})
				run.stats_bonus[recipe.stat] = run.stats_bonus.get(recipe.stat, 0) + recipe.gain
				result = {"ok": true, "stat": recipe.stat, "gain": recipe.gain}
			"event":
				var index: int = event.choices.find_custom(func(c): return c.id == option.choice_id)
				result = Events.resolve_event_choice(run, null, room.depth, event, index)
		if not result.ok:
			return Ports.result("unmet", {"reason": result.reason})
		result.erase("ok")
		result.merge({"room_id": room_id, "option_id": option_id, "kind": option.kind,
			"message": "%s · %s" % [option.label, option.detail], "net_gold": run.gold - gold,
			"net_mortal": run.refinement.materials.mortal - mortal, "net_spirit": run.refinement.materials.spirit - spirit,
			"net_rare": run.refinement.materials.rare - rare, "net_zhenyuan": run.cult.zhenyuan - essence})
		# 旧事件已写入一行固定回复量。只在成长人物副本上改这一行，不重复记账。
		if result.get("choice_id") == "rest_essence":
			var message := "%s · %s" % [option.label, _rest_detail(result.net_zhenyuan, result.net_gold)]
			if not run.log.is_empty() and run.log.back() == result.message:
				run.log[-1] = message
			result.message = message
		for key in ["material", "slot", "weapon_id", "event_id", "price"]:
			if option.has(key):
				result[key] = option[key]
		return Ports.result("ok", result)
	return Ports.result("stale", {"reason": "该房没有这个服务选项"})
