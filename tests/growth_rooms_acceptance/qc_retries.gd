extends RefCounted

const E = preload("res://tests/growth_rooms_acceptance/expected.gd")


static func _wealth(s: Dictionary) -> Array:
	return [s.actor.gold, s.actor.level, s.actor.xp, s.actor.refinement.materials.duplicate(),
		s.actor.pending_levelups, s.actor.insight_pending_levels, E.feed_count(s), s.actor.cult.get("gu_feed_due", 0)]


static func _signature(s: Dictionary) -> Array:
	return s.combat.entities.map(func(e): return [e.spawn_index, e.home, e.kind, e.is_boss, e.is_elite, e.hp, e.max_hp])


static func rewind(q, opening: Dictionary, discarded: Dictionary) -> bool:
	q._hold([])
	var s: Dictionary = q.state()
	var model: Dictionary = q.present()
	var c: Dictionary = s.combat
	var source: Dictionary = opening.combat
	var j: Dictionary = opening.journal
	var id: String = source.encounter_id
	var expected: Dictionary = opening.actor.snapshot().duplicate(true)
	var used: int = expected.cicada_uses
	var initial: float = expected.cult.zhenyuan
	var cap: float = expected.cult.zuida_zhenyuan
	var cost := maxf(0.0, initial - 0.20 * cap)
	expected.cicada_uses = used + 1
	expected.cult.zhenyuan = cost
	expected.cult.purified_essence = clampf(expected.cult.get("purified_essence", 0.0), 0.0, cost)
	var old_luck: int = opening.actor.compute_stats().luck
	var summary := {"uses": [used, s.actor.cicada_uses], "essence": [initial, discarded.actor.cult.zhenyuan, s.actor.cult.zhenyuan],
		"cap": cap, "luck": [old_luck, s.actor.compute_stats().luck], "hp": [j.hp, discarded.journal.hp, s.journal.hp],
		"sources": [j.picked_sources.size(), discarded.journal.picked_sources.size(), s.journal.picked_sources.size()],
		"gold": [opening.actor.gold, discarded.actor.gold, s.actor.gold], "alive": c.entities.size(), "left": c.spawn.left,
		"hint": q.ctrl.model.battle.get("cicada"), "elapsed": c.elapsed, "progress": model.completed}
	q.record("致命判定 / 春秋蝉", "原尝试开场 + 1次; 真元=%s; 气运=%d; 无清房" % [cost, old_luck-10], summary)
	if not q.stamp("discarded", discarded) or not q.stamp("rewound"):
		return false
	if not q.check(c.status == "active" and c.rewound and c.encounter_id == id and source.checkpoint.get("uses") == used
			and s.rooms == opening.rooms and s.nav == opening.nav and s.water == opening.water and s.terrain == opening.terrain
			and c.resolved_ids == source.resolved_ids and c.cleared_nests == source.cleared_nests
			and c.entities == source.entities and c.spawn == source.spawn and c.drops == source.drops
			and c.projectiles == source.projectiles and c.shockwaves == source.shockwaves and c.arena == source.arena
			and c.elapsed == 0 and c.hp == source.hp and s.journal.hp == j.hp and s.journal.motion == j.motion
			and c.next_uid >= discarded.combat.next_uid and c.checkpoint.is_empty() and s.journal.opener.is_empty()
			and s.journal.cooldowns.size() == j.cooldowns.size()
			and j.cooldowns.keys().all(func(k): return s.journal.cooldowns.get(k) == s.meta.tick + maxi(0, j.cooldowns[k]-opening.meta.tick))
			and s.actor.snapshot() == expected and s.actor.compute_stats().luck == old_luck - 10
			and s.journal.ground == j.ground and s.journal.picked_sources == j.picked_sources and s.journal.hunt == j.hunt
			and s.journal.room_gold == j.room_gold and s.journal.picked_gold == j.picked_gold
			and s.journal.get("settlement") == j.get("settlement") and s.journal.events.has(id + ":rewind")
			and not s.journal.events.has(id + ":won") and not c.resolved_ids.has(id)
			and s.journal.commands.has_all(discarded.journal.commands.keys()) and s.journal.events.has_all(discarded.journal.events.keys())
			and not s.journal.events.has(id + ":defeat") and not s.journal.events.has(id + ":retreat")
			and not model.retry and not model.chapter_complete and model.completed == opening.rooms.trail.size()
			and q.ctrl.model.result.is_empty() and not q.ctrl.model.battle.ready and "本战已回溯" in summary.hint,
			"exact checkpoint, one cost, same attempt; actor diff=" + str(expected.keys().filter(func(k): return expected[k] != s.actor.snapshot().get(k)))):
		return false
	q._key(KEY_F5)
	return q.autosave()


static func _offers_match(s: Dictionary, receipt: Dictionary) -> bool:
	var pending: Array = receipt.get("pending_upgrades", [])
	var a = s.actor
	if pending.size() != int(a.pending_levelups > 0) + int(a.insight_pending_levels > 0):
		return false
	var used := {}
	for group in pending:
		var levels: bool = group.kind == "levelup"
		var choices: Array = a.levelup_choices if levels else a.insight_offers
		var count: int = a.pending_levelups if levels else a.insight_pending_levels
		var level: int = a.level - count + 1
		if group.kind not in ["levelup", "insight"] or used.has(group.kind) or group.count != count or count <= 0 \
				or group.choices != choices or choices.is_empty() or group.option_ids.size() != choices.size():
			return false
		for i in choices.size():
			var suffix: String = choices[i].stat if levels else choices[i]
			if group.option_ids[i] != "%s:%d:%s" % [group.kind, level, suffix]:
				return false
		if not levels and group.get("skip_id") != "insight:%d:skip" % level:
			return false
		used[group.kind] = true
	return true


static func _prior_receipt(a: Dictionary, b: Dictionary) -> bool:
	var old: Dictionary = a.journal.get("settlement", {}).duplicate()
	var now: Dictionary = b.journal.get("settlement", {}).duplicate()
	if old.is_empty():
		return not b.journal.has("settlement")
	if not _offers_match(b, now):
		return false
	old.erase("pending_upgrades")
	now.erase("pending_upgrades")
	return old == now


static func _atlas_click(q, key: String) -> bool:
	for hit in q.ctrl.atlas_model.hits:
		if hit.action == key and hit.get("enabled", true):
			q._click(hit.rect.get_center())
			return true
	return q.check(false, "atlas missing " + key)


static func withdraw(q, fast: bool) -> bool:
	var opening: Dictionary = q.state()
	# Earn kills on the first attempt so the replay checks more than an
	# empty room. The second attempt is compared before its first shot.
	if not fast:
		for i in 1200:
			if q.state().journal.hunt.xp >= 10:
				break
			if not q.step([]):
				return false
		if not q.check(q.state().journal.hunt.xp >= 10 and q.state().combat.status == "active"
				and not q.state().combat.rewound, "earn XP before withdrawal"):
			return false
	else:
		for i in 15:
			if not q.step([]):
				return false
	var last: Dictionary = q.state()
	var site: String = "D3" if fast else last.nav.last_camp
	var method := "fast" if fast else "pause"
	if not q.check(q.present().can_retreat and last.rooms.trail.size() >= 1 and last.world.groups[q.focus_room.depth].size() > 1,
			"retreat with cleared rooms and a real branch"):
		return false
	if fast:
		q._key(KEY_TAB)
		if not q.check(q.ctrl.focus == "atlas" and site in q.ctrl.atlas_model.camps and site != last.nav.site,
				"atlas D3 from " + last.nav.site) or not _atlas_click(q, "site:D3") or not _atlas_click(q, "preview_fast"):
			return false
		var preview: Dictionary = q.ctrl.atlas_model.preview
		q.record("Q08 Tab / D3 / 快行预览", "待确认，尚未撤退", [preview, last.nav.site, site])
		if not q.check(preview.get("ready") and preview.requires_confirmation and is_same(q.state(), last)
				and preview.site == "D3" and "尚未拾取" in str(preview.losses) and "保留经验" in str(preview.losses),
				"fast preview must require confirmation") or not _atlas_click(q, "confirm"):
			return false
	else:
		q._key(KEY_ESCAPE)
		q._key(KEY_T)
		if not q.check(q.ctrl.focus == "retreat" and is_same(q.state(), last), "pause / T preview only"):
			return false
		q._key(KEY_ESCAPE)
		if not q.check(q.ctrl.focus == "pause" and is_same(q.state(), last), "cancel without change"):
			return false
		q._key(KEY_T)
		q.record("Q08 Esc / T / Esc / T / Enter", "取消不提交; 确认撤出一次", [last.journal.hunt, last.journal.picked_gold])
		q._key(KEY_ENTER)
	return q.check(q.ctrl.focus == "field", "return to field") and retry(q, opening, last, "retreat", method, site)


static func death(q, eligible: bool) -> bool:
	var opening: Dictionary = q.state()
	var used: int = opening.actor.cicada_uses
	var after_rewind := false
	if not q.check(opening.combat.checkpoint.is_empty() != eligible and q.ctrl.model.battle.ready == eligible,
			"expected cicada readiness " + str(eligible)):
		return false
	# Seek contact using physical movement. Do not issue hurt, change HP, or
	# alter an invulnerability timer, even to shorten the wait for death.
	var keys := []
	for i in 5400:
		var s: Dictionary = q.state()
		if s.combat.status != "active":
			if not q.check(s.combat.status == "defeat" and after_rewind == eligible
					and s.actor.cicada_uses == used + int(eligible), "death without extra cicada"):
				return false
			return retry(q, opening, q.before, "defeat", "again" if eligible else "no-life", q.before.nav.last_camp)
		if s.combat.rewound and not after_rewind:
			if not q.check(eligible and q.before.journal.picked_sources.size() > opening.journal.picked_sources.size(),
					"lost timeline earned sources before rewind") or not rewind(q, opening, q.before) or not q._resume():
				return false
			after_rewind = true
			if not q.check(q.state().combat.rewound and not q.ctrl.model.battle.ready and q.state().actor.cicada_uses == used+1,
					"reload does not rearm the same encounter"):
				return false
			s = q.state()
		if i % 8 == 0:
			var distance := INF
			var target := Vector2.ZERO
			for e in s.combat.entities:
				var delta: Vector2 = Vector2(e.pos.x, e.pos.y) - q.xy()
				if delta.length() < distance:
					distance = delta.length()
					target = delta
			keys = []
			if absf(target.x) > 9:
				keys.append(KEY_D if target.x > 0 else KEY_A)
			if absf(target.y) > 9:
				keys.append(KEY_S if target.y > 0 else KEY_W)
		if not eligible:
			# Approach the enemies, aiming outwards. Use the same click
			# event as a missed manual cast, without changing any damage.
			q.present()
			var event := InputEventMouseButton.new()
			event.position = q.desk.vp_size() * 0.5 + Vector2(-140, -40)
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = true
			q.desk._input(event)
			event.pressed = false
			q.desk._input(event)
			if i == 0:
				q.record("Q08 无蝉，贴近敌群，向左上方瞄准", "受敌方正常伤害", [event.position, q.ctrl._aim])
			if not q.check(not q.ctrl._aim.is_empty() and is_same(s, q.state()), "manual aim only"):
				return false
		if not q.step(keys):
			return false
		if s.journal.hp != q.state().journal.hp:
			q.trace("Q08 contact hp %s -> %s" % [s.journal.hp, q.state().journal.hp])
	return q.check(false, "natural defeat not reached")


static func retry(q, opening: Dictionary, last: Dictionary, outcome: String, method: String, target: String) -> bool:
	q._hold([])
	var s: Dictionary = q.state()
	var view: Dictionary = q.present()
	var ui: Dictionary = q.ctrl.model.result
	var r: Dictionary = q.focus_room
	var encounter: String = opening.combat.encounter_id
	var n: int = opening.rooms.attempts[r.id]
	var raw: Dictionary = q.ctrl.session.dispatch("RM", "inspect")
	var values := {"attempt": n, "old": _wealth(last), "camp": _wealth(s), "hint": view.hint,
		"path": raw.value.get("waypoint"), "choices": view.choices.map(func(o): return o.room_id),
		"retry": view.retry, "result": ui, "picked": s.rooms.picked, "uses": [last.actor.cicada_uses, s.actor.cicada_uses],
		"receipt": s.journal.get("settlement", {}).get("room_id"), "sources": s.journal.picked_sources.size(),
		"drops": last.combat.drops.size(), "hunt": s.journal.hunt, "picked_gold": s.journal.picked_gold,
		"pending": [opening.actor.pending_levelups, s.actor.pending_levelups],
		"hp": [last.journal.hp, s.journal.hp], "feed": [E.feed_count(opening), E.feed_count(last), E.feed_count(s)]}
	q.record(method + " / 回营", "%s %s; 仅 %s→%d; 无胜利/额外收益/重喂" % [target, outcome, r.id, n+1], values)
	if not q.stamp("last-" + method, last) or not q.stamp("camp-" + method):
		return false
	if not q.check(s.combat.status == outcome and s.nav.site == target and s.nav.pos == s.world.sites[target].pos
			and (s.journal.hp == ceilf(s.actor.compute_stats().max_hp * 0.5) if outcome == "defeat" else s.journal.hp == last.journal.hp)
			and s.rooms == opening.rooms.merged({"revision": opening.rooms.revision + 1}, true) and s.rooms.picked == r.id
			and s.combat.resolved_ids.get(encounter) == outcome and not s.combat.cleared_nests.has(r.id)
			and not s.journal.events.has(encounter + ":won") and s.journal.events.has(encounter + ":" + outcome)
			and s.journal.ground == last.journal.ground and s.journal.picked_sources == last.journal.picked_sources
			and s.journal.hunt == last.journal.hunt and _wealth(s) == _wealth(last) and _prior_receipt(opening, s)
			and s.actor.cult.get("feeding", {}) == opening.actor.cult.get("feeding", {})
			and s.journal.picked_gold == last.journal.picked_gold and s.actor.gold == opening.actor.gold + s.journal.picked_gold
			and s.actor.refinement.materials.mortal == opening.actor.refinement.materials.mortal + s.journal.hunt.mortal
			and s.actor.refinement.materials.spirit == opening.actor.refinement.materials.spirit + s.journal.hunt.spirit
			and not ui.has("rows") and "保留分支、经验与已拾物" in ui.lines[0]
			and s.actor.cicada_uses == last.actor.cicada_uses and E.feed_count(s) == E.feed_count(opening)
			and s.combat.checkpoint.is_empty() and s.journal.opener.is_empty()
			and s.journal.events.has(encounter + ":rewind") == (method == "again")
			and raw.ok and raw.value.retry and not raw.value.waypoint.is_empty() and "重试" in raw.value.hint
			and view.retry and not view.chapter_complete and view.completed == r.depth - 1 and "重试" in view.hint
			and values.choices == [r.id] and view.focused_room_id == r.id and ui.get("outcome") == outcome
			and ui.room_id == r.id and ui.attempt == n and "第 %d 次挑战" % (n+1) in ui.lines[1]
			and ("原门" if r.has_lock else "原区域") in ui.lines[1], "failure without reward and retry hint " + method):
		return false
	if not q.autosave() or not q._resume():
		return false
	var restored: Dictionary = q.state()
	for other in s.world.groups[r.depth]:
		if other == r.id:
			continue
		var choice: Dictionary = s.world.rooms[other]
		var args := {"character_id": s.meta.character_id, "expected_revision": s.rooms.revision, "room_id": other}
		if choice.has_lock:
			args.gate_id = other + ":gate"
		var refused: Dictionary = q.ctrl.session.dispatch("RM", "enter", args, "qc:other:" + encounter + other)
		var signpost: Dictionary = q.ctrl.session.dispatch("RM", "inspect", {"preview_gate_id": other + ":gate"})
		if not q.check(refused.code == "blocked" and is_same(restored, q.state()) and signpost.ok
				and signpost.value.choices.size() == 1 and signpost.value.choices[0].gate_id == r.id + ":gate",
				"reject switching " + other):
			return false
		q.record("重读 / 请求旁门 " + other, "blocked; 唯一原分支", [refused.code, signpost.value.choices[0].gate_id])
	if not q.enter(r.depth, r.slot):
		return false
	var t: Dictionary = q.state()
	q.record(method + " / 原路重试", "%s 第%d次; 编制复原; 不重喂" % [r.id, n+1],
		[t.combat.encounter_id, _signature(t), _wealth(t), t.journal.picked_sources.size()])
	return q.check(t.rooms.attempts == s.rooms.attempts.merged({r.id: n+1}, true) and t.rooms.trail == s.rooms.trail
		and t.rooms.services == s.rooms.services and t.rooms.picked == r.id and _signature(t) == _signature(opening)
		and t.combat.spawn == opening.combat.spawn and t.combat.resolved_ids.get(encounter) == outcome
		and t.combat.encounter_id != encounter and t.combat.elapsed == 0 and t.combat.drops.is_empty()
		and t.actor.cicada_uses == s.actor.cicada_uses and t.actor.level == s.actor.level and t.actor.xp == s.actor.xp
		and t.actor.refinement.materials == s.actor.refinement.materials and E.feed_count(t) == E.feed_count(s)
		and t.actor.cult.get("feeding", {}) == s.actor.cult.get("feeding", {}) and t.journal.ground == s.journal.ground
		and t.journal.get("settlement") == s.journal.get("settlement") and t.journal.picked_gold == 0
		and t.journal.hunt == {"xp": 0, "mortal": 0, "spirit": 0} and t.journal.picked_sources == s.journal.picked_sources
		and t.actor.gold == s.actor.gold, "retry # and no rewards " + method)
