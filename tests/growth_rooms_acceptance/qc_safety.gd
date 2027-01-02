extends RefCounted

const E = preload("res://tests/growth_rooms_acceptance/expected.gd")
const LEVELS := {"hp_regeneration": [2, 3, 5, 8], "attack_speed": [5, 10, 15, 22], "armor": [1, 2, 4, 6],
	"max_hp": [3, 6, 9, 12], "range": [15, 25, 40, 60], "speed": [3, 5, 8, 11], "crit_chance": [3, 5, 8, 12]}


static func arrival(q, prev: Dictionary) -> bool:
	var s: Dictionary = q.state()
	var r: Dictionary = q.focus_room
	var bill: Dictionary = s.journal.settlement
	var model: Dictionary = q.ctrl.model
	var summary := {"gold": [prev.actor.gold, s.actor.gold], "hp": [prev.journal.hp, s.journal.hp],
		"feed": [E.feed_count(prev), E.feed_count(s)], "spawn_cells": r.spawn_cells.size(),
		"alive": s.combat.entities.size(), "left": s.combat.spawn.left, "service": model.room.service_id,
		"receipt": [bill.xp, bill.upkeep, bill.picked_gold, bill.net_gold, bill.net_mortal, bill.net_spirit]}
	q.record("Q06 跨入 " + r.room_type, "零刷怪; 余额/气血/喂养不变; 不自动消费", summary)
	if not q.stamp("pre-visit", prev) or not q.check(s.combat == prev.combat and s.combat.status != "active"
			and s.combat.entities.is_empty() and s.combat.spawn.left == 0 and r.spawn_cells.is_empty()
			and s.actor.gold == prev.actor.gold and s.journal.hp == prev.journal.hp and s.actor.xp == prev.actor.xp
			and s.actor.level == prev.actor.level and s.actor.refinement.materials == prev.actor.refinement.materials
			and s.journal.picked_sources == prev.journal.picked_sources and s.rooms.services == prev.rooms.services
			and bill.room_id == r.id and bill.safe and bill.gold_before == prev.actor.gold
			and summary.receipt == [0, 0, 0, 0, 0, 0] and E.feed_count(s) == E.feed_count(prev)
			and model.battle.is_empty() and model.result.is_empty() and model.room.service_id == r.id,
			"safe visit " + str(summary)):
		return false
	for i in 120:
		if not q.step([]):
			return false
		var t: Dictionary = q.state()
		if t.combat != s.combat or t.rooms != s.rooms or t.journal.hp != s.journal.hp or t.actor.gold != s.actor.gold:
			return q.check(false, "automatic effect during idle frame %d" % i)
	return q.check(q.present().service_id == r.id, "no spawn or automatic use after 2 s")


static func _select(q, option: String, service: bool) -> bool:
	q.present()
	var actions: Dictionary = q.ctrl.offers.actions
	var target := ""
	for action in actions:
		if actions[action].args.option_id == option:
			target = action
			break
	if not q.check(not target.is_empty(), "enabled panel option " + option + " in " + str(actions.keys())):
		return false
	var cmd: String = actions[target].command_id
	var old: Dictionary = q.state()
	if service:
		q.desk._act(target)
	else:
		for i in actions.size() + 1:
			q._key(KEY_L)
			if q.ctrl.offer_focus == target:
				break
		if not q.check(q.ctrl.offer_focus == target and is_same(old, q.state()), "L focuses " + option):
			return false
		q._key(KEY_ENTER)
	var s: Dictionary = q.state()
	return q.check(s.journal.commands.has(cmd) and not old.journal.commands.has(cmd)
		and s.rooms.trail == old.rooms.trail and s.rooms.attempts == old.rooms.attempts
		and s.rooms.revision == old.rooms.revision + int(service) and E.feed_count(s) == E.feed_count(old),
		"one confirmed " + cmd) and q.autosave()


static func improve(q) -> bool:
	var s: Dictionary = q.state()
	if s.actor.pending_levelups <= 0 or not q.upgrade.is_empty():
		return true
	var roll: Array = s.actor.levelup_choices
	print("LEVEL ", s.actor.level, " pending=", s.actor.pending_levelups, " ", roll)
	for key in LEVELS:
		for choice in roll:
			if choice.stat != "stat_" + key:
				continue
			var gain: int = LEVELS[key][choice.tier]
			var number: int = s.actor.level - s.actor.pending_levelups + 1
			var option := "levelup:%d:%s" % [number, choice.stat]
			var old: int = s.actor.compute_stats()[key]
			if not q.check(choice.value == gain, "level tier " + option + " expected " + str(gain)) or not _select(q, option, false):
				return false
			var t: Dictionary = q.state()
			q.upgrade = {"key": key, "option": option, "before": old, "after": old + gain}
			q.record("Q06 L / Enter " + option, "+%d; 队列 -1" % gain, [old, t.actor.compute_stats()[key],
				s.actor.pending_levelups, t.actor.pending_levelups])
			return q.check(t.actor.pending_levelups == s.actor.pending_levelups - 1 and t.actor.compute_stats()[key] == old + gain
				and t.actor.gold == s.actor.gold and t.rooms == s.rooms, "upgrade exactly once") and q.stamp("level")
	return true


static func spring(q) -> bool:
	var r: Dictionary = q.focus_room
	var id: String = r.id + ":find"
	if not q.path_to(r.service_cell):
		return false
	var s: Dictionary = q.state()
	var cap: float = s.actor.compute_stats().max_hp
	var target := minf(cap, s.journal.hp + ceilf(cap * 0.25))
	if not q.check(s.journal.hp < cap and q.ctrl.model.near_find.get("find_id") == id and not s.journal.picked_sources.has(id),
			"injured body near unused spring " + str([s.journal.hp, cap, q.ctrl.model.near_find])):
		return false
	q._key(KEY_F)
	var t: Dictionary = q.state()
	var replay: Dictionary = q.ctrl.session.dispatch("RM", "search", {"character_id": t.meta.character_id, "find_id": id,
		"expected_revision": t.rooms.revision}, "qc:again:" + id)
	q.record("Q06 泉边 F / 新命令再取", "HP %s; already_claimed" % target,
		[s.journal.hp, t.journal.hp, cap, replay.code, q.desk.info])
	q.springs += 1
	return q.check(t.journal.hp == target and t.actor.gold == s.actor.gold and s.rooms == t.rooms
		and t.journal.picked_sources == s.journal.picked_sources.merged({id: true}) and is_same(t, q.state())
		and replay.code == "already_claimed" and q.ctrl.model.near_find.is_empty(), "one spring dose") \
		and q.autosave() and q.stamp("spring")


static func _service(q, option: String) -> bool:
	var s: Dictionary = q.state()
	var id: String = q.room
	var a = s.actor
	if not _select(q, option, true):
		return false
	var t: Dictionary = q.state()
	var b = t.actor
	var change := [b.gold - a.gold, b.refinement.materials.mortal - a.refinement.materials.mortal,
		b.refinement.materials.spirit - a.refinement.materials.spirit, b.cult.zhenyuan - a.cult.zhenyuan]
	var due := [0, 0, 0, 0.0]
	match option:
		"material:mortal": due = [-10, 1, 0, 0.0]
		"material:spirit": due = [-22, 0, 1, 0.0]
		"material:rare": due = [-45, 0, 0, 0.0]
		"event:qingmao_flower_wine:leave", "event:stone_forest_cave:leave": due = [0, 0, 0, 0.0]
		"event:qingmao_flower_wine:liquor_clue": due = [12, 1, 0, 0.0]
		"event:stone_forest_cave:rest_essence": due = [10, 0, 0, minf(80.0, a.cult.zuida_zhenyuan - a.cult.zhenyuan)]
		"nurture:0:weapon_ri_moon_blade":
			due = [0, -1, 0, 0.0]
			if not q.check(b.refinement.nurtured_weapons.get("slot_0") == true, "nurtured main gu"):
				return false
		_: return q.check(false, "unknown transaction " + option)
	var denied: Dictionary = q.ctrl.session.dispatch("RM", "service", {"room_id": id, "option_id": option,
		"expected_revision": t.rooms.revision}, "qc:again:" + id + option)
	q.record("Q06 主场景确认 " + option + " / 再发", "元石·凡材·灵材·真元 " + str(due) + "; already_claimed", [change, denied.code])
	return q.check(change.slice(0, 3) == due.slice(0, 3) and is_equal_approx(change[3], due[3])
		and b.refinement.materials.rare - a.refinement.materials.rare == int(option == "material:rare")
		and t.rooms.services.get(id) == option and t.journal.hp == s.journal.hp
		and denied.code == "already_claimed" and is_same(t, q.state()), "transaction once " + option) and q.stamp("service")


static func visit(q) -> bool:
	var r: Dictionary = q.focus_room
	var s: Dictionary = q.state()
	if r.depth >= 6 and s.journal.hp < s.actor.compute_stats().max_hp and not spring(q):
		return false
	if r.room_type == "shop_room" and r.depth == 4:
		if s.journal.hp < s.actor.compute_stats().max_hp and not spring(q):
			return false
		var prev: Dictionary = q.state()
		if not q.path_to(r.outside) or not q.check(q.ctrl.model.room.service_id == "" and not q.state().rooms.services.has(r.id)
				and not q.ctrl.model.room.choices.is_empty(), "skip service, leave for free"):
			return false
		if not q.path_to(r.service_cell):
			return false
		var now: Dictionary = q.state()
		q.record("Q06 不买离开 / 徒步回坊市", "可继续选门; 回访无消费无重复进度", [q.ctrl.model.room.service_id,
			now.rooms.attempts, now.rooms.services, now.actor.gold, now.journal.hp])
		return q.check(now.rooms == prev.rooms and now.actor.gold == prev.actor.gold and now.journal.hp == prev.journal.hp
			and q.ctrl.model.room.service_id == r.id and now.journal.picked_sources == prev.journal.picked_sources,
			"market on return") and _service(q, "material:mortal")
	if r.room_type == "forge_room":
		return _service(q, "nurture:0:weapon_ri_moon_blade")
	if r.room_type == "event_room":
		return _service(q, "event:qingmao_flower_wine:liquor_clue" if q.chapter_seed == 0 else "event:stone_forest_cave:rest_essence")
	q.record("Q06 略过服务，继续前往下一房", "无服务记录", s.rooms.services)
	return q.check(not s.rooms.services.has(r.id), "optional facility")


static func alternate(q) -> bool:
	var s: Dictionary = q.state()
	var depth: int = q.focus_room.depth
	if depth == 4:
		return _service(q, "event:qingmao_flower_wine:leave")
	if depth == 6:
		if not q.check(s.actor.gold == 22, "30 opening - 2 x 4 meals = 22, got " + str(s.actor.gold)) \
				or not _service(q, "material:spirit"):
			return false
	elif depth == 9:
		return _service(q, "event:qingmao_flower_wine:leave")
	elif depth == 8:
		return q.check(s.actor.gold == 0 and s.rooms.trail.size() == 8 and not s.rooms.services.has("c1.r07.b"),
			"zero balance did not block leaving the shop")
	return _insufficient(q)


static func empty_market(q) -> bool:
	var s: Dictionary = q.state()
	if q.focus_room.depth == 3:
		return _service(q, "event:stone_forest_cave:leave")
	if q.focus_room.depth == 4:
		return q.check(s.actor.gold == 45, "walked into market with exactly 45 stones") \
			and _service(q, "material:rare") and q._resume() and _insufficient(q)
	return q.check(q.room == "c1.r05.b" and s.actor.gold == 0 and not s.rooms.services.has(q.room),
		"enter separate unspent stall with nothing") and _insufficient(q)


static func _insufficient(q) -> bool:
	var id: String = q.room
	var prev: Dictionary = q.state()
	q.present()
	var panel: Dictionary = q.ctrl.offers.service
	var refused: Dictionary = q.ctrl.session.dispatch("RM", "service", {"expected_revision": prev.rooms.revision,
		"room_id": id, "option_id": "material:mortal"}, "qc:empty:" + id)
	q.record("Q06 零余额尝试买凡材 / 离开", "unmet; UI 元石不足; 无扣款; 可继续选门",
		[prev.actor.gold, panel.selectable, refused.code, refused.value, q.ctrl.model.room.choices.map(func(x): return x.room_id)])
	return q.check(prev.actor.gold == 0 and is_same(prev, q.state()) and not panel.selectable and not panel.options.is_empty()
		and panel.options.all(func(o): return o.reason == "元石不足" and o.action == "")
		and refused.code == "unmet" and refused.value.reason == "元石不足" and not q.ctrl.model.room.choices.is_empty(),
		"zero-balance refusal and way out") and q.stamp("empty")
