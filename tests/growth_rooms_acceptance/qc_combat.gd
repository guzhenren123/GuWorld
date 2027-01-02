extends RefCounted

const Adapter = preload("res://rules/growth/combat/arena_adapter.gd")
const E = preload("res://tests/growth_rooms_acceptance/expected.gd")
const Recovery = preload("res://tests/growth_rooms_acceptance/qc_retries.gd")


static func total(r: Dictionary) -> int:
	if r.depth == 10:
		return 6
	return 8 if r.room_type == "elite_room" else 10 + floori(r.depth / 2.0)


static func forced(r: Dictionary) -> int:
	if r.room_type == "elite_room":
		return 2
	return int(r.depth >= 6 and r.depth < 10)


static func opening(q) -> bool:
	var s: Dictionary = q.state()
	var c: Dictionary = s.combat
	var r: Dictionary = q.focus_room
	var boss: bool = r.depth == 10
	var screen: Dictionary = q.ctrl.model.battle
	var count := 4 + int(boss)
	var quota := total(r)
	var guarantee := forced(r)
	var first: Array = c.entities.map(func(e): return [e.spawn_index, e.kind, e.get("forced_elite", false), e.hp])
	q.record("Q07 开场" if boss else "Q06 战斗开场", "%d+%d, 保底%d含在编制中" % [count, quota-count, guarantee], first)
	if not q.check(c.entities.size() == count and c.spawn.left == quota - count and screen.get("alive") == count
			and screen.left == quota - count and c.boss == boss and c.spawn.cursor == 4 and c.spawn.elites_left == 0
			and c.entities.all(func(e): return (e.get("forced_elite", false) == (e.spawn_index < guarantee)
				and (e.spawn_index >= guarantee or (e.is_elite and e.kind == "elite")))), "initial roster " + str(first)):
		return false
	if r.room_type == "elite_room":
		if not q.check(is_equal_approx(c.spawn.interval, 0.62) and c.spawn.max_alive == 10, "elite cadence and cap"):
			return false
	if boss:
		var title := "雷冠头狼" if s.meta.seed == 0 else "玉眼石猴王"
		return q.check(c.entities.filter(func(e): return e.is_boss).size() == 1 and c.entities.back().is_boss
			and c.entities.back().hp == 680 and c.entities.back().max_hp == 680 and screen.boss.get("name") == title
			and screen.boss.hp == 680 and screen.boss.max_hp == 680 and not screen.boss.defeated
			and c.spawn.boss_spawned and not c.spawn.boss_defeated and is_equal_approx(c.spawn.interval, 1.8)
			and c.spawn.max_alive == 8 and q.ctrl.model.room.completed == 9, "boss 680 + 4 active, fifth after 1.8 s: " + str(screen))
	return true


static func observe(q, start: Dictionary, seen: Dictionary) -> bool:
	var s: Dictionary = q.state()
	var c: Dictionary = s.combat
	var r: Dictionary = q.focus_room
	var quota := total(r)
	var ids := {}
	for enemy in c.entities:
		var i: int = enemy.spawn_index
		var item := [enemy.uid, enemy.is_boss, enemy.is_elite, enemy.get("forced_elite", false)]
		if ids.has(i) or seen.get(i, item) != item or enemy.hp <= 0 or i < 0 or i >= quota \
				or enemy.is_boss != (r.depth == 10 and i == 4) or item[3] != (i < forced(r)):
			return q.check(false, "spawn index UID / boss / forced elite " + str([i, item, seen]))
		ids[i] = true
		seen[i] = item
	var id: String = c.encounter_id
	var clear_signal: bool = s.journal.events.has(id + ":won") or c.resolved_ids.has(id) or c.cleared_nests.has(r.id)
	return q.check(s.rooms == start.rooms and not clear_signal and seen.size() + c.spawn.left == quota
		and E.feed_count(s) == E.feed_count(start) and c.entities.size() + c.spawn.left > 0
		and s.journal.get("settlement", {}).get("room_id") != r.id, "no win or payment while occupied/pending: " + id)


static func won(q, start: Dictionary, seen: Dictionary) -> bool:
	q._hold([])
	var view: Dictionary = q.present()
	var s: Dictionary = q.state()
	var r: Dictionary = q.focus_room
	var c: Dictionary = s.combat
	var id: String = start.combat.encounter_id
	var receipt: Dictionary = s.journal.get("settlement", {})
	if c.status != "won":
		q.record("实战未能清房", "存活全清", [c.status, c.entities.size(), c.spawn.left, view.completed, s.actor.cicada_uses])
		return q.check(false, "no surviving full clear " + id + ": " + c.status)
	var elites := 0
	var xp := 0
	var mortal := 0
	var spirit := 0
	var uids := {}
	var gold := 0
	var replayed := []
	for i in seen:
		var row: Array = seen[i]
		uids[row[0]] = true
		elites += int(row[2] and not row[1])
		if not start.journal.picked_sources.has("%s:%d:hunt" % [r.id, i]):
			xp += 40 if row[1] else 10 if row[2] else 5
			mortal += int(row[2] and not row[1])
			spirit += int(row[1])
		else:
			replayed.append(i)
		var key := "%s:%d:0" % [r.id, i]
		if not q.check(s.journal.picked_sources.has("%s:%d:hunt" % [r.id, i])
				and s.journal.ground.has(key) != s.journal.picked_sources.has(key),
				"kill once and either picked or on ground " + key):
			return false
		if s.journal.picked_sources.has(key) and not start.journal.picked_sources.has(key):
			gold += 8 if row[1] else 2 if row[2] else 1
	var expected_level: int = start.actor.level
	var expected_xp: float = start.actor.xp + xp
	var threshold: float = start.actor.xp_next
	if not q.check(threshold > 0, "positive opening XP threshold"):
		return false
	while expected_xp >= threshold:
		expected_xp -= threshold
		expected_level += 1
		threshold = roundf(25 + expected_level * 20 + 5 * pow(expected_level, 1.42))
	var data := {"uids": uids.keys(), "spawn_indices": seen.keys(), "elites": elites, "boss": c.spawn.boss_defeated,
		"hp": s.journal.hp, "alive": c.entities.size(), "left": c.spawn.left, "xp": receipt.get("xp"),
		"mortal": receipt.get("net_mortal"), "spirit": receipt.get("net_spirit"), "progress": view.completed,
		"hint": view.hint, "feeding": [E.feed_count(start), E.feed_count(s)], "replayed": replayed,
		"picked_gold": receipt.get("picked_gold"), "upkeep": receipt.get("upkeep"), "level": s.actor.level, "level_xp": s.actor.xp}
	q.record("Q07 存活全清" if r.depth == 10 else "Q06 实际编制与清房", "%d 个不同敌人, 保底 %d, XP %d" % [total(r), forced(r), xp], data)
	if not q.check(c.status == "won" and s.journal.hp > 0 and c.entities.is_empty() and c.spawn.left == 0
			and seen.size() == total(r) and uids.size() == total(r) and elites >= forced(r)
			and c.spawn.get("elites_defeated", 0) == elites
			and (elites > 0 or seen.values().all(func(x): return not x[2] or x[1]))
			and c.spawn.boss_defeated == (r.depth == 10) and s.rooms.trail == start.rooms.trail + [r.id]
			and s.rooms.picked == "" and s.rooms.attempts == start.rooms.attempts
			and s.rooms.revision == start.rooms.revision + 1 and c.resolved_ids.get(id) == "won"
			and c.cleared_nests.get(r.id) == id and s.journal.events.has(id + ":won") and E.feed_count(s) == E.feed_count(start) + 1
			and receipt.get("encounter_id") == id and receipt.xp == xp and receipt.net_mortal == mortal and receipt.net_spirit == spirit
			and s.actor.level == expected_level and s.actor.xp == expected_xp and receipt.picked_gold == gold
			and s.actor.refinement.materials.mortal == start.actor.refinement.materials.mortal + mortal
			and s.actor.refinement.materials.spirit == start.actor.refinement.materials.spirit + spirit
			and (replayed.is_empty() if start.rooms.attempts[r.id] == 1 else not replayed.is_empty())
			and s.actor.gold == start.actor.gold + receipt.picked_gold - receipt.upkeep and not receipt.safe
			and view.completed == r.depth and view.chapter_complete == (r.depth == 10)
			and (r.depth != 10 or view.choices.is_empty())
			and (("10/10" in view.hint) == (r.depth == 10)) and q.ctrl.model.result.get("outcome") == "won"
			and q.ctrl.model.result.room_id == r.id and q.ctrl.model.result.attempt == s.rooms.attempts[r.id],
			"surviving full clear, progress, bill, no duplicate hunt: " + str(data)):
		return false
	q.fought.append(r.depth)
	return q.autosave() and q.stamp("won")


static func _vector(p: Dictionary) -> Vector2:
	return Vector2(p.x, p.y)


# Evaluate ordinary WASD choices with short floor sweeps. This only chooses
# keys; the main controller owns movement, targeting, cooldowns and damage.
static func evade(q, frame: int) -> Array:
	var s: Dictionary = q.state()
	var c: Dictionary = s.combat
	var here: Vector2 = q.xy()
	var best := -INF
	var keys := []
	var stride := 47.0
	var retry: bool = s.rooms.attempts[q.room] > 1
	var middle := here
	if retry:
		var box: Dictionary = q.focus_room.bounds
		middle = q.center({"layout": q.focus_room.layout, "x": box.x + floori(box.w * 0.5), "y": box.y + floori(box.h * 0.5)})
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			var direction := Vector2(dx, dy).normalized()
			var to := here + direction * stride
			var foot := {"x": to.x, "y": to.y, "band": s.nav.pos.band}
			var sweep: Dictionary = q.ctrl.session.dispatch("A2", "sweep", {"from": s.nav.pos, "to": foot, "radius": 12.0})
			if not sweep.ok or sweep.value.hit:
				continue
			var score := 0.0
			var near := 1.0e6
			var closest := here
			for e in c.entities:
				var enemy := _vector(e.pos)
				var dist := enemy.distance_to(to)
				if dist < near:
					near = dist
					closest = enemy
				score -= maxf(0, 135 - dist) * 2.5
				score -= maxf(0, 85 - dist) * 7.0
			if not c.entities.is_empty():
				score -= absf(near - 168) * 0.45
				score += direction.dot(here.direction_to(closest).orthogonal()) * (28.0 if frame % 900 < 600 else -28.0)
			if retry:
				# On a half-health retry leave room to turn before hitting a wall.
				score -= maxf(0, to.distance_to(middle) - 210) * 0.7
				score -= maxf(0, 150 - near) * 1.2
				if s.journal.hp < s.actor.compute_stats().max_hp:
					for item in c.drops:
						if item.kind == "fruit":
							score += maxf(0, 160 - _vector(item.pos).distance_to(to)) * 0.6
			for shot in c.projectiles:
				if shot.hostile:
					var p := _vector(shot.pos)
					var v: Vector2 = shot.get("vel", Vector2.ZERO)
					var end := p + v * 0.22
					var d := Vector2.ZERO.distance_to(Geometry2D.get_closest_point_to_segment(Vector2.ZERO, p - here, end - to))
					score -= maxf(0, 52.0 - d) * 11.0
			if score > best:
				keys = []
				if dx:
					keys.append(KEY_D if dx > 0 else KEY_A)
				if dy:
					keys.append(KEY_S if dy > 0 else KEY_W)
				best = score
	return keys


static func clear(q) -> bool:
	var start: Dictionary = q.state()
	var seen := {}
	var last := []
	var keys := []
	var rewinds := 0
	var first_shot := false
	for i in 10800:
		var s: Dictionary = q.state()
		var c: Dictionary = s.combat
		if c.status != "active":
			return won(q, start, seen)
		if c.rewound and rewinds == 0 and not start.combat.rewound:
			if not Recovery.rewind(q, start, q.before):
				return false
			q.record("回溯后重新核对编制", "弃线来源失效，当前时间线独立统计", seen.keys())
			seen = {}
			rewinds += 1
			keys = []
		if not observe(q, start, seen):
			return false
		if not first_shot and not c.arena.is_empty() and c.arena.weapon_cd_max[0] > 0:
			first_shot = true
			var speed: int = s.actor.compute_stats().attack_speed
			var cd: float = c.arena.weapon_cd_max[0]
			q.record("Q06 主战蛊首次实际冷却", "记录实战值", [s.actor.weapons[0].id, speed, cd])
			if q.route == "main0" and q.focus_room.depth in [1, 2]:
				if q.focus_room.depth == 1:
					q.base_cd = cd
				elif not q.check(speed == 5 and q.base_cd > cd and is_equal_approx(cd, q.base_cd / 1.05),
						"attack speed +5%, cooldown " + str([q.base_cd, cd])):
					return false
				else:
					q.cooldown_verified = true
		if q.focus_room.depth == 10 and c.entities.size() == 1 and c.spawn.left == 0 and last.size() > 0 and last[0] != 1:
			var model: Dictionary = q.present()
			q.record("Q07 实战只余一敌", "9/10; 不结算", [c.entities[0].kind, model.completed, q.ctrl.model.battle.boss])
			if not q.check(model.completed == 9 and not model.chapter_complete and q.ctrl.model.result.is_empty(),
					"one enemy left prevents victory") or not q.stamp("one-left"):
				return false
		var numbers := [c.entities.size(), c.spawn.left, c.spawn.boss_defeated, s.journal.hp, c.rewound]
		if numbers != last or i % 600 == 0:
			q.trace("wave " + str(numbers) + " seen=" + str(seen.keys()) + " essence=" + str(s.actor.cult.zhenyuan))
			last = numbers
		if i == 1 and not q.upgrade.is_empty():
			var sim := Adapter.restore(s.actor, c, s.nav.pos)
			var key: String = q.upgrade.key
			if not q.check(sim != null and sim.cached_stats[key] == q.upgrade.after and q.upgrade.after > q.upgrade.before,
					"real combat stat " + str(q.upgrade)):
				return false
			q.record("Q06 实战帧恢复 " + key, q.upgrade.option + ": " + str(q.upgrade.after), [sim.cached_stats[key], c.elapsed, c.arena.weapon_cd_max])
			q.verified_stat = true
			q.upgrade = {}
		if i % (5 if q.focus_room.depth == 10 or s.rooms.attempts[q.room] > 1 else 9) == 0:
			keys = evade(q, i)
		if not q.step(keys):
			return false
	return q.check(false, "main combat exceeded 180 simulated seconds")
