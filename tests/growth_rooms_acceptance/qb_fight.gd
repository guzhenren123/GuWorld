extends RefCounted

# Q05 走位：读本帧敌人、弹道与房间地面，选下一小段的 WASD。没有模拟分支、回档或预知刷怪。
const G = preload("res://tests/growth_rooms_acceptance/qb_grid.gd")
const DIRS := [Vector2.RIGHT, Vector2(1,1), Vector2.DOWN, Vector2(-1,1),
	Vector2.LEFT, Vector2(-1,-1), Vector2.UP, Vector2(1,-1), Vector2.ZERO]
const STEP := 5
var area := {}
var current := Vector2.ZERO
var speed := 0.0


static func _pos(item: Dictionary) -> Vector2:
	return Vector2(item.pos.x, item.pos.y)


func _inside(point: Vector2) -> bool:
	for dx in [-13, 13]:
		for dy in [-13, 13]:
			if not area.has(Vector2i(((point + Vector2(dx, dy)) / 64).floor())):
				return false
	return true


static func _miss(offset: Vector2, relative: Vector2, time: float) -> float:
	var t := clampf(-offset.dot(relative) / maxf(0.001, relative.length_squared()), 0.0, time)
	return (offset + t * relative).length()


func _choose(p: Vector2, c: Dictionary, near: Dictionary) -> Vector2:
	var best := -INF
	var selected := Vector2.ZERO
	for candidate: Vector2 in DIRS:
		var dir := candidate.normalized()
		var score := 8.0 * current.dot(dir)
		var walk_time := 0.0
		for i in range(1, 7):
			if not _inside(p + dir * speed * (i * 0.09)):
				break
			walk_time = i * 0.09
		if walk_time < 0.09 and dir != Vector2.ZERO:
			continue
		var vel := dir * speed
		var end := p + vel * minf(0.38, walk_time)
		score += walk_time * 36.0
		if not near.is_empty():
			var to := _pos(near) - p
			var preferred := 240.0 if near.is_boss else 180.0
			score -= 0.31 * absf(preferred - end.distance_to(_pos(near)))
			score += 11.0 * to.normalized().orthogonal().dot(dir)
		for enemy in c.entities:
			var delta := _pos(enemy) - p
			var ev: Vector2 = enemy.get("vel", Vector2.ZERO)
			var clearance: float = enemy.radius + 14
			var gap := _miss(delta, ev - vel, minf(walk_time, 0.38)) - clearance
			var after := (delta + ev * 0.26 + p - end).length() - clearance
			score -= maxf(0, 110 - after) * 0.77
			score -= maxf(0, 40 - gap) * 2.0 + maxf(0, 6 - gap) * 12.0
			if enemy.get("attack_windup", 0) > 0 and enemy.active_attack in ["lunge", "slam"]:
				var at_dash := delta - vel * minf(0.36, enemy.attack_windup)
				var dist := _miss(at_dash, enemy.attack_dir * 860.0 - vel, 0.24)
				score -= maxf(0, clearance + 38 - dist) * 2.6
		for shot in c.projectiles:
			if shot.hostile:
				var gap := _miss(_pos(shot) - p, shot.vel - vel, minf(walk_time, minf(0.32, shot.left)))
				score -= maxf(0, 44 - gap) * 2.0 + maxf(0, 22 - gap) * 14.0
		for wave in c.shockwaves:
			if not wave.spent:
				score -= maxf(0, wave.reach + 28 - end.distance_to(wave.pos)) * 1.8
		if score > best:
			best = score
			selected = dir
	return selected


func _keys(q, c: Dictionary) -> Array:
	var p: Vector2 = q.xy()
	var closest := {}
	var distance := INF
	for e in c.entities:
		var d := p.distance_to(_pos(e))
		if d < distance:
			distance = d
			closest = e
	current = _choose(p, c, closest)
	var motion: Dictionary = q.state().journal.motion
	if distance < 315.0 and motion.get("right_skill_cd", 0) <= 0 and motion.get("dash_timer", 0) <= 0:
		q.present()
		var screen: Vector2 = q.ctrl.field.world_to_screen(closest.pos)
		if Rect2(Vector2.ZERO, q.desk.vp_size()).has_point(screen):
			q.trace("right " + str(screen) + " target=" + str(closest.uid))
			q._mouse(screen, MOUSE_BUTTON_RIGHT)
	if not current.is_zero_approx() and motion.get("dash_cd", 0) <= 0 and motion.get("invuln_timer", 0) <= 0:
		var danger: bool = not closest.is_empty() and distance < closest.radius + 39
		for shot in c.projectiles:
			if shot.hostile and _miss(_pos(shot) - p, shot.vel - current * speed, 0.105) < 22:
				danger = true
		if danger:
			q._key(KEY_SPACE)
	var result := []
	if current.x != 0:
		result.append(KEY_D if current.x > 0 else KEY_A)
	if current.y != 0:
		result.append(KEY_S if current.y > 0 else KEY_W)
	return result


func play(q, r: Dictionary, quota: Dictionary) -> bool:
	var opening: Dictionary = q.state()
	var count: int = quota.total + int(quota.has_boss)
	for cell in r.cells:
		area[G.pt(cell)] = true
	speed = opening.actor.compute_stats().move_speed
	var inputs := []
	var seen := {}
	var bosses := {}
	var last := []
	q.trace("BEGIN %s quota=%s" % [r.room_type, quota])
	for i in 60 * 180:
		var s: Dictionary = q.state()
		var c: Dictionary = s.combat
		var kills: int = s.actor.kills_total - opening.actor.kills_total
		if c.status != "active":
			q._hold([])
			q.trace("END %s unique=%d bosses=%s" % [r.room_type, seen.size(), bosses])
			var id: String = opening.combat.encounter_id
			return q.check(c.status == "won" and s.journal.hp > 0 and c.resolved_ids.get(id) == "won"
				and c.cleared_nests.get(r.id) == id and c.entities.is_empty() and c.spawn.left == 0
				and c.spawn.boss_defeated == quota.has_boss and bosses.size() == int(quota.has_boss)
				and seen.size() == count and kills == count and s.journal.settlement.room_id == r.id
				and c.projectiles.is_empty() and c.shockwaves.is_empty(), "all enemies defeated " + r.id)
		for enemy in c.entities:
			seen[enemy.uid] = true
			if enemy.is_boss:
				bosses[enemy.uid] = enemy.name
				if not quota.has_boss or enemy.max_hp != quota.boss_hp:
					return q.check(false, "wrong boss or max HP")
		if not q.check(s.rooms == opening.rooms and c.room_id == r.id and s.journal.hp > 0
				and kills + c.entities.size() + c.spawn.left == count
				and seen.size() + c.spawn.left == count and bosses.size() == int(quota.has_boss),
				"pending progress, quota and lives " + r.id):
			return false
		var now := [c.entities.size(), c.spawn.left, kills, s.journal.hp]
		if last != now or i % 300 == 0:
			q.trace("fight %s elapsed=%.2f essence=%.2f" % [r.id, c.elapsed, s.actor.cult.zhenyuan])
			last = now
		if i % STEP == 0:
			inputs = _keys(q, c)
		if not q.step(inputs):
			return false
	return q.check(false, "battle exceeded 180 simulated seconds " + r.id)
