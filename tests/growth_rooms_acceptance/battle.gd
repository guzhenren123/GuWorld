extends RefCounted

const E = preload("res://tests/growth_rooms_acceptance/expected.gd")


# 用 WASD 绕开阔房形跑圈，月光蛊用游戏默认的自动索敌。所有伤害与结算都来自主场景帧。
static func _corners(id: String) -> Array:
	var y: int = E.ROOMS[id].gate.y
	var near := 19 if id == E.RELIC else 11
	var far := 28 if id == E.RELIC else 2
	var points := [Vector2(near, y - 4), Vector2(far, y - 4), Vector2(far, y + 5), Vector2(near, y + 5)]
	# 首房先向左下，再沿下边往西，让豪电狼能在清场前开火。两条分支用同一组输入。
	if id == E.FIRST:
		points.reverse()
	return points


static func _keys(delta: Vector2) -> Array:
	var keys := []
	if absf(delta.x) > 5:
		keys.append(KEY_D if delta.x > 0 else KEY_A)
	if absf(delta.y) > 5:
		keys.append(KEY_S if delta.y > 0 else KEY_W)
	return keys


static func _door(q, id: String, opened: bool) -> bool:
	var e: Dictionary = E.ROOMS[id]
	var args := {"from": E.foot(e.inside), "to": E.foot(e.outside), "radius": 12}
	var sweep: Dictionary = q.ctrl.session.dispatch("A2", "sweep", args)
	return q.check(sweep.ok and sweep.value.get("hit") == (not opened)
		and (not opened or sweep.value.pos == args.to), "battle gate open=%s" % opened)


static func _account(q, start: Dictionary, id: String, uids: Dictionary) -> bool:
	var s: Dictionary = q.state()
	var c: Dictionary = s.combat
	var e: Dictionary = E.ROOMS[id]
	var kills: int = s.actor.kills_total - start.actor.kills_total
	for enemy in c.entities:
		if enemy.get("hp", 0) <= 0 or not enemy.has("uid") or enemy.get("is_boss", false):
			return q.check(false, "invalid live enemy")
		uids[enemy.uid] = true
	if kills + c.entities.size() + c.spawn.left != e.total or uids.size() + c.spawn.left != e.total:
		return q.check(false, "kills + alive + left / distinct UID quota " + str(uids.keys()))
	if s.rooms != start.rooms or c.cleared_nests.has(id) or c.resolved_ids.has(c.encounter_id) \
			or s.journal.events.has(c.encounter_id + ":won") or s.journal.get("settlement", {}).get("room_id") == id:
		return q.check(false, "premature win/payment")
	return true


static func _instant(q, previous: Dictionary, id: String) -> bool:
	var now: Dictionary = q.state()
	var living := {}
	for entity in now.combat.entities:
		living[entity.uid] = true
	var expected := 0
	var count := 0
	for enemy in previous.combat.entities:
		if not living.has(enemy.uid):
			expected += 10 if enemy.is_elite else 5
			count += 1
	var levels: int = now.actor.level - previous.actor.level
	var delta: float = now.actor.xp - previous.actor.xp + levels * previous.actor.xp_next
	if count > 0:
		print("XP ", id, " t=", now.meta.tick, " kills=", count, " expected=", expected,
			" actual=", delta, " level=", now.actor.level, " xp=", now.actor.xp,
			" hunt=", now.journal.hunt.xp, " status=", now.combat.status)
	return q.check(levels in [0, 1] and delta == expected
		and now.actor.kills_total - previous.actor.kills_total == count
		and now.journal.hunt.xp - previous.journal.hunt.xp == expected,
		"Q02 kill frame: XP, level rollover, hunt and deaths at tick %d" % now.meta.tick)


static func fight(q, id: String) -> bool:
	var start: Dictionary = q.state()
	q.present()
	var display: Dictionary = q.ctrl.model.get("battle", {})
	var e: Dictionary = E.ROOMS[id]
	var points := _corners(id)
	var corner := 0
	var uids := {}
	var last := []
	q.trace("opening " + display.get("text", ""))
	if not q.check(display.get("alive") == 4 and display.get("left") == e.left
			and E.text(display, ["在场4", "待出%d" % e.left], "text"), "opening HUD 4+%d" % e.left) \
			or not _door(q, id, false):
		return false
	for i in 60 * 120:
		var s: Dictionary = q.state()
		var c: Dictionary = s.combat
		if c.status != "active":
			return _settled(q, start, id, uids)
		if not _account(q, start, id, uids):
			return false
		var counts := [c.entities.size(), c.spawn.left]
		if counts != last:
			q.trace("wave uid=" + str(uids.keys()))
			last = counts
		var delta: Vector2 = points[corner] * 64 + Vector2(32, 32) - q.xy()
		if delta.length() < 12.0:
			corner = (corner + 1) % points.size()
			delta = points[corner] * 64 + Vector2(32, 32) - q.xy()
		if not q.step(_keys(delta)) or not _instant(q, s, id):
			return false
	return q.check(false, "battle exceeded 120 simulated seconds")


static func _settled(q, start: Dictionary, id: String, uids: Dictionary) -> bool:
	var s: Dictionary = q.state()
	var c: Dictionary = s.combat
	var encounter: String = start.combat.encounter_id
	var e: Dictionary = E.ROOMS[id]
	var receipt: Dictionary = s.journal.get("settlement", {})
	var shots: Array = q.before.combat.projectiles
	var hostile := shots.filter(func(shot): return shot.hostile)
	if id == E.FIRST:
		print("Q02 ", q.route, " pre_tick=", q.before.meta.tick, " pre_hp=", q.before.journal.hp,
			" hostile=", hostile, " won_shots=", c.projectiles.size(), " won_shockwaves=", c.shockwaves.size())
	q.trace("finished pre_alive=%d pre_shots=%d pre_hostile=%d" % [q.before.combat.entities.size(),
		shots.size(), hostile.size()])
	var report := receipt.duplicate()
	report.erase("pending_upgrades")
	print("RECEIPT ", id, " ", report)
	if not q.check(c.status == "won" and s.journal.hp > 0 and c.entities.is_empty() and c.spawn.left == 0
			and q.before.combat.entities.size() > 0 and q.before.combat.spawn.left == 0
			and uids.size() == e.total and s.actor.kills_total - start.actor.kills_total == e.total,
			"last enemy dies, all distinct enemies accounted for") or not _door(q, id, true):
		return false
	if not q.check(s.rooms.trail == start.rooms.trail + [id] and s.rooms.picked == ""
			and s.rooms.revision == start.rooms.revision + 1 and s.rooms.attempts == start.rooms.attempts
			and c.resolved_ids.get(encounter) == "won" and c.cleared_nests.get(id) == encounter
			and s.journal.events.has(encounter + ":won") and E.feed_count(s) == E.feed_count(start) + 1,
			"one room, one win, one feeding"):
		return false
	# 普通/精英掉落 1/2 元石；独立用落地和实拾总量反推精英数。
	var minted: int = receipt.picked_gold
	for drop in s.journal.ground.values():
		if drop.room_id == id and drop.kind == "gold":
			minted += drop.val
	var elites: int = minted - e.total
	if id == E.FIRST:
		print("GROUND ", q.route, " minted=", minted, " picked=", receipt.picked_gold,
			" left=", minted - receipt.picked_gold, " drops=", s.journal.ground)
		if not q.check(minted > receipt.picked_gold and not s.journal.ground.is_empty(),
				"Q02 real uncollected gold on ground after clear"):
			return false
	if not q.check(receipt.get("room_id") == id and receipt.get("encounter_id") == encounter
			and not receipt.has("clear_gold") and not receipt.has("collected_gold") and elites >= 0
			and receipt.get("gold_before") == start.actor.gold and receipt.get("net_gold") == s.actor.gold - start.actor.gold
			and receipt.get("net_mortal") == elites and receipt.get("xp") == 5 * (e.total + elites)
			and s.actor.refinement.materials.mortal - start.actor.refinement.materials.mortal == elites
			and not s.journal.picked_sources.has(id + ":find")
			and s.actor.gold - start.actor.gold == receipt.picked_gold - receipt.upkeep,
			"kill XP, elite materials and contact pickups only"):
		return false
	if not q.autosave():
		return false
	if id == E.FIRST:
		var offers: Array = q.present().get("choices", [])
		q.trace("first clear offers=" + str(offers))
		if not q.check(E.fork(offers), "Q03 both directions and resources on first clear frame"):
			return false
		if not q.check(not hostile.is_empty(), "Q02 need live hostile projectiles on last pre-win frame"):
			return false
	var ledger := E.ledger(s)
	for i in 120:
		var current: Dictionary = q.state()
		if current.journal.hp != s.journal.hp or not current.combat.projectiles.is_empty() \
				or not current.combat.shockwaves.is_empty() or not current.combat.arena.is_empty() \
				or current.rooms != s.rooms or E.ledger(current) != ledger:
			return q.check(false, "residual harm or duplicate settlement at +%d" % i)
		if not q.step([]):
			return false
	q.trace("post-clear +120 shots=%d shockwaves=%d" % [
		q.state().combat.projectiles.size(), q.state().combat.shockwaves.size()])
	return q.check(q.state().journal.hp == s.journal.hp and E.ledger(q.state()) == ledger, "post-clear stable")
