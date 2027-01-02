extends RefCounted

const Ports = preload("res://rules/growth/integration/ports.gd")
const Arena = preload("res://rules/brotato/arena_sim.gd")
const RoomArena = preload("res://rules/growth/integration/room_arena.gd")
const DT := 1.0 / 60.0
const MOTION := ["stamina", "_stamina_recovery_wait", "dash_cd", "dash_timer", "dash_utility_speed",
		"dash_dir", "facing_dir", "invuln_timer", "right_skill_cd", "base_guard_cd"]


static func valid_motion(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	for key in data:
		if key not in MOTION:
			return false
		if key in ["dash_dir", "facing_dir"]:
			if not data[key] is Vector2 or not data[key].is_finite() or data[key].length_squared() > 1.001:
				return false
		elif not data[key] is float or not is_finite(data[key]) or data[key] < 0.0:
			return false
	return data.get("stamina", 0.0) <= Arena.STAMINA_MAX


static func _remember(sim: Arena, journal: Dictionary) -> void:
	var motion := {}
	for key in MOTION:
		motion[key] = sim.get(key)
	journal.motion = motion


static func _carry(sim: Arena, s: Dictionary) -> void:
	for key in s.journal.motion:
		sim.set(key, s.journal.motion[key])
	sim.essence_recovery_wait = maxf(0.0, (s.journal.cooldowns.get("regen", 0) - s.meta.tick) * DT)


# Field travel uses the same stamina, activation and cooldown as a combat dash.
# Do not start a wave, refill a resource or tick enemy AI to move on foot.
static func _travel_velocity(s: Dictionary, move: Vector2, aim: Dictionary, dash: bool) -> Vector2:
	var speed: float = s.actor.compute_stats().move_speed
	var motion: Dictionary = s.journal.motion
	if not dash and motion.get("stamina", Arena.STAMINA_MAX) == Arena.STAMINA_MAX \
			and motion.get("dash_cd", 0.0) <= 0 and motion.get("dash_timer", 0.0) <= 0 \
			and motion.get("invuln_timer", 0.0) <= 0 and motion.get("right_skill_cd", 0.0) <= 0 \
			and motion.get("base_guard_cd", 0.0) <= 0:
		if not move.is_zero_approx():
			s.journal.motion = {"facing_dir": move.normalized()}
		return move * speed
	var sim := Arena.new(s.actor, Arena.Start.RESUME)
	_carry(sim, s)
	sim._recover_stamina(DT)
	for timer in ["dash_cd", "invuln_timer", "right_skill_cd", "base_guard_cd"]:
		sim.set(timer, maxf(0.0, sim.get(timer) - DT))
	if dash:
		sim.cached_stats = s.actor.compute_stats()
		sim.player_pos = Vector2(s.nav.pos.x, s.nav.pos.y)
		sim._sync_weapon_arrays()
		var dir := move
		if dir.is_zero_approx() and not aim.is_empty():
			dir = Vector2(aim.x, aim.y) - sim.player_pos
		sim.trigger_dash(dir)
	if sim.dash_timer > 0:
		sim.dash_timer = maxf(0.0, sim.dash_timer - DT)
		move = sim.dash_dir * 3.15 * sim.dash_utility_speed
	elif not move.is_zero_approx():
		sim.facing_dir = move.normalized()
	_remember(sim, s.journal)
	return move * speed


static func advance(session, tx: Dictionary, move: Vector2, aim: Dictionary, dash: bool, control: bool, skill: bool) -> Dictionary:
	var s: Dictionary = tx.next
	var field = session.ports.modules.A4.Field
	if not aim.is_empty() and (not field.valid(aim) or aim.band != s.nav.pos.band):
		return Ports.result("blocked")
	s.meta = s.meta.duplicate()
	s.meta.tick += 1
	Ports.freeze(s.meta)
	if not s.water.ice.is_empty():
		var thaw: Dictionary = session._apply(tx, "A3", "step", {"ticks": 1})
		if not thaw.ok:
			return thaw
	if s.combat.status == "active":
		return _battle(session, tx, move, aim, dash, control, skill)
	if dash or control:
		s.actor = session._restore_actor(s.actor.snapshot())
		if s.actor == null:
			return Ports.result("stale")
	var velocity := _travel_velocity(s, move, aim, dash)
	if not velocity.is_zero_approx():
		var origin: Vector2 = field.xy(s.nav.pos)
		_move(origin, origin + velocity * DT, session, tx)
		if tx.has("error"):
			return tx.error
		if tx.has("entry"):
			# The crossing is the end of this travel tick. No field cast or
			# regeneration may run after the new opening has been captured.
			return Ports.result("ok", tx.entry)
	if control:
		var sim := Arena.new(s.actor, Arena.Start.RESUME)
		_carry(sim, s)
		sim.cached_stats = s.actor.compute_stats()
		sim.player_pos = field.xy(s.nav.pos)
		sim.hp = s.journal.hp
		sim._sync_weapon_arrays()
		var cast := _control(session, tx, sim, aim)
		if not cast.ok or s.journal.hp <= 0:
			return cast
	# The same real-time regeneration rule applies on foot; a jump between
	# camps itself consumes no time and never triggers a refill.
	if not control and s.meta.tick % 12 == 0 and s.actor.cult.zhenyuan < s.actor.cult.zuida_zhenyuan:
		s.actor = session._restore_actor(s.actor.snapshot())
		if s.actor == null:
			return Ports.result("stale")
		var resting := Arena.new(s.actor, Arena.Start.RESUME)
		resting.hold_gu_fire = true
		resting.essence_recovery_wait = maxf(0.0, (s.journal.cooldowns.get("regen", 0) - s.meta.tick) * DT)
		resting._tick_essence(12 * DT)
	if s.meta.generator_version == 1 and s.nav.site == "D4" and not s.combat.get("cleared_nests", {}).has("D4:M"):
		var attempt: int = s.journal.nest_attempts + 1
		var start: Dictionary = session._apply(tx, "A4", "start", {
			"site": "D4", "region_id": "stone_forest", "encounter_id": "%s:monkey:%d" % [s.meta.character_id, attempt],
		})
		if start.ok:
			s.journal.nest_attempts = attempt
		elif start.code != "unmet":
			return start
	return Ports.result()


static func _move(origin: Vector2, to: Vector2, session, tx: Dictionary) -> Vector2:
	if tx.has("error") or origin == to:
		return origin
	var field = session.ports.modules.A4.Field
	var foot: Dictionary = tx.next.nav.pos
	if not origin.is_equal_approx(field.xy(foot)):
		tx.error = Ports.result("stale")
		return origin
	var moved: Dictionary = session._apply(tx, "A8", "move", {"to": field.pos(foot.band, to), "radius": session.BODY_RADIUS})
	if not moved.ok:
		tx.error = moved
		return origin
	if moved.value.get("hit", false) and not tx.has("entry"):
		var stop: Vector2 = field.xy(tx.next.nav.pos)
		var rest := to - stop
		if not is_zero_approx(rest.x) and not is_zero_approx(rest.y):
			# The derived axes are collision response, not a new decision to
			# turn into a doorway while travelling along the corridor.
			var axes := [Vector2(rest.x, 0), Vector2(0, rest.y)]
			if absf(rest.y) > absf(rest.x):
				axes.reverse()
			for axis in axes:
				var slide: Dictionary = session._apply(tx, "A8", "move", {
						"to": field.pos(foot.band, stop + axis), "radius": session.BODY_RADIUS, "slide": true})
				if not slide.ok:
					tx.error = slide
					return origin
				if field.xy(tx.next.nav.pos) != stop:
					break
	return field.xy(tx.next.nav.pos)


static func _battle(session, tx: Dictionary, move: Vector2, aim: Dictionary, dash: bool, control: bool, skill: bool) -> Dictionary:
	var s: Dictionary = tx.next
	var adapter = session.ports.modules.A4.Adapter
	s.actor = session._restore_actor(s.actor.snapshot())
	if s.actor == null:
		return Ports.result("stale")
	var sim: Arena = adapter.restore(s.actor, s.combat, s.nav.pos)
	if sim == null:
		return Ports.result("stale")
	if s.has("rooms"):
		sim = RoomArena.new(sim, s.combat.room_id, s.journal.picked_sources)
	if s.combat.arena.is_empty():
		_carry(sim, s)
	sim.hp = s.journal.hp
	var view: Dictionary = session._view(s, true)
	var frame = adapter.new()
	frame.begin(sim, view, session.ports.services(view))
	frame.move_player = _move.bind(session, tx)
	var target := Vector2.ZERO if aim.is_empty() else Vector2(aim.x, aim.y)
	var slot: int = s.actor.find_role_slot("control")
	if slot >= 0:
		var path: String = s.actor.weapons[slot].path
		sim.weapon_cds[slot] = maxf(sim.weapon_cds[slot], (s.journal.cooldowns.get(path, 0) - s.meta.tick) * DT)
	if control:
		var cast := _control(session, tx, sim, aim)
		if not cast.ok:
			frame.end(sim)
			return cast
	if skill:
		sim.trigger_right_skill(target)
	sim.step(DT, move, not aim.is_empty(), target, dash)
	# Only the main simulation advances the room clock. hurt() can submit
	# further arena snapshots before the session drains all contact events.
	tx.battle_dt = DT
	return _finish_frame(session, tx, sim, frame)


static func _finish_frame(session, tx: Dictionary, sim: Arena, frame) -> Dictionary:
	frame.end(sim)
	if tx.has("error"):
		return tx.error
	var s: Dictionary = tx.next
	var slot: int = s.actor.find_role_slot("control")
	s.journal.hp = sim.hp
	_remember(sim, s.journal)
	s.journal.cooldowns = s.journal.cooldowns.duplicate()
	s.journal.cooldowns.regen = s.meta.tick + roundi(sim.essence_recovery_wait / DT)
	if slot >= 0:
		s.journal.cooldowns[s.actor.weapons[slot].path] = s.meta.tick + roundi(sim.weapon_cds[slot] / DT)
	if sim is RoomArena:
		tx.spawned_drops = sim.spawned
	return session._apply(tx, "A4", "step", {"dt": DT, "actions": frame})


static func hurt(session, tx: Dictionary, args: Dictionary) -> Dictionary:
	var s: Dictionary = tx.next
	var adapter = session.ports.modules.A4.Adapter
	var field = session.ports.modules.A4.Field
	if not args.get("amount") is int or args.amount <= 0 or not field.valid(args.get("from")) \
			or args.from.band != s.nav.pos.band:
		return Ports.result("bad_input")
	if s.journal.hp <= 0 or s.journal.motion.get("invuln_timer", 0.0) > 0:
		return Ports.result()
	s.actor = session._restore_actor(s.actor.snapshot())
	if s.actor == null:
		return Ports.result("stale")
	var fighting: bool = s.combat.status == "active"
	var sim: Arena = adapter.restore(s.actor, s.combat, s.nav.pos) if fighting else Arena.new(s.actor, Arena.Start.RESUME)
	if sim == null:
		return Ports.result("stale")
	sim.hp = s.journal.hp
	var frame = adapter.new()
	if fighting:
		if s.has("rooms"):
			sim = RoomArena.new(sim, s.combat.room_id, s.journal.picked_sources)
		var view: Dictionary = session._view(s, true)
		frame.begin(sim, view, session.ports.services(view))
		frame.move_player = _move.bind(session, tx)
	else:
		sim.player_pos = field.xy(s.nav.pos)
		sim.cached_stats = s.actor.compute_stats()
		sim._sync_weapon_arrays()
	if not fighting or s.combat.arena.is_empty():
		_carry(sim, s)
	# Use the original armor, shields, dodge and knockback. Commit the updated
	# arena through A4 without advancing AI, projectiles or the clock twice.
	sim._hurt_player(args.amount, field.xy(args.from), args.get("kind") == "projectile")
	if fighting:
		return _finish_frame(session, tx, sim, frame)
	_remember(sim, s.journal)
	s.journal.hp = sim.hp
	return Ports.result()


static func _control(session, tx: Dictionary, sim: Arena, aim: Dictionary) -> Dictionary:
	var s: Dictionary = tx.next
	var actor = s.actor
	var slot: int = actor.find_role_slot("control")
	if slot < 0 or not actor.can_activate_weapon(slot) or sim.weapon_cds[slot] > 0 or aim.is_empty() \
			or (sim.is_channeling_km() and sim.mind_concurrency() < 3):
		return Ports.result("unmet")
	var path: String = actor.weapons[slot].path
	if path not in ["ice", "lightning"] or s.journal.cooldowns.get(path, 0) > s.meta.tick:
		return Ports.result("unmet")
	var point := Vector2(aim.x, aim.y)
	if point.distance_to(sim.player_pos) > Arena.CONTROL_GU.CAST_RANGE:
		return Ports.result("blocked")
	var trace: Dictionary = session._query(s, "A2", "trace", {"from": s.nav.pos, "to": aim})
	if not trace.ok or not trace.value.clear:
		return Ports.result("blocked")
	var field = session.ports.modules.A4.Field.new(s, {})
	var cell: Dictionary = field.cell_at(aim)
	var material: Dictionary = session._query(s, "A2", "query", {"cell": cell})
	if not material.ok or not material.value.wet:
		sim.manual_aim_active = true
		sim.aim_world_pos = point
		return Ports.result("ok" if sim.growth_frame != null and sim.trigger_control_gu() else "unmet")
	var stats: Dictionary = actor.effective_weapon_stats(slot, sim.cached_stats)
	if not sim._spend_essence(actor.weapon_essence_cost(slot, stats), path):
		return Ports.result("unmet")
	s.journal.cooldowns = s.journal.cooldowns.duplicate()
	s.journal.cooldowns[path] = s.meta.tick + ceili(stats.cooldown / DT)
	s.journal.cooldowns.regen = s.meta.tick + ceili(sim.essence_recovery_wait / DT)
	sim.weapon_cds[slot] = stats.cooldown
	sim.weapon_cd_max[slot] = stats.cooldown
	if sim.growth_frame != null:
		sim.weapon_cast.emit(path, false)
		sim.growth_frame.contact(point, {}, path)
		return Ports.result()
	if path == "ice":
		return session._apply(tx, "A3", "freeze", {"cells": [cell], "ticks": roundi(actor.defs.control_gu.ice.duration / DT)})
	var player := {"id": s.meta.character_id, "cell": field.cell_at(s.nav.pos)}
	return session._apply(tx, "A3", "shock", {"cell": cell, "entities": [player]})
