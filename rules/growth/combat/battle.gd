extends RefCounted

const AI = preload("res://rules/brotato/enemy_ai.gd")
const Shots = preload("res://rules/brotato/arena_projectiles.gd")
const Difficulty = preload("res://rules/brotato/difficulty.gd")
const Adapter = preload("res://rules/growth/combat/arena_adapter.gd")
const Field = preload("res://rules/growth/combat/field.gd")

var combat: Dictionary
var player: Dictionary
var field: Field
var events := []
var difficulty: Dictionary


func _init(candidate: Dictionary, state: Dictionary, services: Dictionary) -> void:
	combat = candidate
	player = state.nav.pos
	field = Field.new(state, services)
	difficulty = Difficulty.profile(combat.difficulty_id)


func _occupants() -> Array:
	var result := []
	for e in combat.entities:
		result.append({"id": e.id, "cell": field.cell_at(e.pos)})
	result.append({"id": combat.character_id, "cell": field.cell_at(player)})
	return result


func _impact(cell: Dictionary, tool: String) -> void:
	var request := field.impact(cell, tool, _occupants() if tool == "lightning" else [])
	if not request.is_empty() and not events.has(request):
		events.append(request)


func _record(list: Array, id: Variant) -> void:
	if id is String and not id.is_empty() and not list.has(id):
		list.append(id)


# Arrays contain *accepted* actions from the combat controller, not UI inputs.
# A full Arena frame has already advanced its own timers, AI and projectiles.
func advance(dt: float, actions: Variant) -> String:
	if player.band != combat.band:
		return "blocked"
	var live := actions is Adapter
	if live:
		var code: String = actions.apply(combat)
		if code != "ok":
			return code
		actions = actions.actions
	if not actions is Array:
		return "bad_input"
	for action in actions:
		if not action is Dictionary:
			return "bad_input"
		match action.get("type"):
			"cast":
				if not action.get("path") is String or action.path.is_empty():
					return "bad_input"
				_record(combat.used_paths, action.path)
			"confirmed":
				if not live:
					return "bad_input"
				_record(combat.hit_move_ids, action.move_id)
			"contact":
				if not live:
					return "bad_input"
				_impact(action.cell, action.tool)
			"impact":
				if not Field.valid(action.get("to")) or action.get("tool") not in ["basic", "crush", "sink", "ice", "lightning"]:
					return "bad_input"
				var clip := field.segment(player, action.to)
				if field.error != "":
					return field.error
				_impact(field.cell_at(clip.to) if clip.wall.is_empty() else clip.wall, action.tool)
			"fire":
				if live or not _launch(action.get("projectile")):
					return "bad_input"
			_:
				return "unsupported"
	if not live:
		combat.elapsed += dt
		_fly(dt)
		if field.error == "":
			_pursue(dt)
			combat.steering = field.steering
	return field.error if field.error != "" else "ok"


# Data-driven straight shots and the live adapter share a save format. Rebuild
# from scalar fields, keeping arbitrary caller objects out of the snapshot.
func _launch(p: Variant, hostile := false) -> bool:
	if not p is Dictionary or not p.get("pos") is Vector2 or not p.pos.is_finite() \
			or not p.get("vel") is Vector2 or not p.vel.is_finite() or p.vel.is_zero_approx() \
			or not Field.number(p.get("dmg")) or p.dmg <= 0:
		return false
	var remaining: Variant = p.get("left" if hostile else "dist_left")
	if not Field.number(remaining) or remaining <= 0 or not p.get("path", "") is String \
			or not p.get("move_id", "") is String or not p.get("piercing", 0) is int:
		return false
	var shot: Dictionary
	if hostile:
		shot = {"vel": p.vel, "dmg": p.dmg, "left": remaining, "_draw_from": p.pos}
	else:
		var path := str(p.get("path", ""))
		var source := {"projectiles": []}
		Shots.fire_single_proj(source, p.pos, p.vel, p.vel.length(), p.dmg, remaining,
			p.get("piercing", 0), Color.WHITE, path)
		shot = source.projectiles[0]
		shot.move_id = p.get("move_id", "")
		_record(combat.used_paths, path)
	shot.pos = Field.pos(combat.band, p.pos)
	shot.id = Adapter.object_id(combat.encounter_id, combat.next_uid)
	shot.hostile = hostile
	combat.projectiles.append(shot)
	combat.next_uid += 1
	return true


func _fly(dt: float) -> void:
	var in_flight := []
	for p in combat.projectiles:
		var a := Field.xy(p.pos)
		var dir: Vector2 = p.vel.normalized()
		var distance: float = p.vel.length() * p.left if p.hostile else p.dist_left
		var length := minf(distance, p.vel.length() * dt)
		var clip := field.segment(p.pos, Field.pos(combat.band, a + dir * length))
		if field.error != "":
			return
		var travel := a.distance_to(Field.xy(clip.to))
		var consumed := false
		if p.hostile:
			if Shots.segment_entry(a, dir, travel, Field.xy(player), 18.0) < INF \
					and field.segment(p.pos, player).get("wall", {}).is_empty():
				_hurt(p.dmg, p.pos, "projectile")
				consumed = true
		else:
			var hits := []
			for e in combat.entities:
				if p.hit_uids.has(e.uid):
					continue
				var entry := Shots.segment_entry(a, dir, travel, Field.xy(e.pos), e.radius + 10.0)
				if entry < INF and field.segment(p.pos, e.pos).get("wall", {}).is_empty():
					hits.append({"entry": entry, "enemy": e})
			hits.sort_custom(Shots.earlier_hit)
			for hit in hits:
				p.hit_uids.append(hit.enemy.uid)
				_damage(hit.enemy, p.dmg)
				_record(combat.hit_move_ids, p.get("move_id", ""))
				if p.piercing <= 0:
					consumed = true
					clip.to = Field.pos(combat.band, a + dir * hit.entry)
					clip.wall = {}
					break
				p.piercing -= 1
		p.pos = clip.to
		if p.hostile:
			p.left -= dt
		else:
			p.dist_left -= length
		if not consumed and clip.wall.is_empty() and distance > length:
			in_flight.append(p)
		elif not p.hostile:
			var tool: String = p.path if p.path in ["ice", "lightning"] else "basic"
			_impact(field.cell_at(p.pos) if clip.wall.is_empty() else clip.wall, tool)
	combat.projectiles = in_flight


func _pursue(dt: float) -> void:
	var frame := {"elapsed": combat.elapsed, "_difficulty": difficulty, "enemy_shots": [],
		"enemy_shockwaves": combat.shockwaves}
	for e in combat.entities:
		var from: Dictionary = e.pos
		var radius := Field.foot_radius(e.radius)
		var goal := field.waypoint(from, player, radius)
		if field.error != "":
			return
		e.spawn_t = maxf(0.0, e.spawn_t - dt)
		var origin := Field.xy(from)
		var destination := Field.xy(goal)
		var velocity := Vector2.ZERO
		var charging: bool = e.get("charge_t", 0.0) > 0.0
		if goal == player or charging or e.get("attack_windup", 0.0) > 0:
			e.pos = origin
			velocity = AI.enemy_attack_velocity(frame, e, destination, 1.0, dt)
			if charging and e.charge_t <= 0.0 and e.active_attack == "slam":
				AI.enemy_shockwave(frame, e, 98.0)
		else:
			velocity = origin.direction_to(destination) * e.speed
		var delta := velocity * dt
		if not charging:
			delta = delta.limit_length(origin.distance_to(destination))
		e.pos = field.slide(from, Field.pos(combat.band, origin + delta), radius)
		e.vel = (Field.xy(e.pos) - origin) / dt
		var contact := Geometry2D.get_closest_point_to_segment(Field.xy(player), origin, Field.xy(e.pos))
		if e.spawn_t <= 0.0 and contact.distance_to(Field.xy(player)) <= e.radius + 14.0 \
				and field.segment(e.pos, player).get("wall", {}).is_empty():
			_hurt(e.dmg, e.pos, "contact")
	for shot in frame.enemy_shots:
		_launch(shot, true)
	for wave in combat.shockwaves:
		var distance: float = wave.pos.distance_to(Field.xy(player))
		wave.radius = minf(wave.reach, wave.radius + 360.0 * dt)
		if not wave.spent and distance <= minf(wave.radius + 12.0, wave.reach):
			var center := Field.pos(combat.band, wave.pos)
			if field.segment(center, player).get("wall", {}).is_empty():
				_hurt(wave.dmg, center, "shockwave")
			wave.spent = true
	combat.shockwaves = combat.shockwaves.filter(func(w): return w.radius < w.reach)


func _hurt(amount: int, origin: Dictionary, kind: String) -> void:
	events.append({"type": "actor.request", "payload": {"op": "hurt",
		"args": {"amount": amount, "from": origin.duplicate(), "kind": kind}, "reason_id": combat.encounter_id}})


func _damage(enemy: Dictionary, amount: float) -> void:
	enemy.hp -= amount * (0.30 if enemy.get("phase_transition_t", 0.0) > 0.0 else 1.0)
	if enemy.hp <= 0.0:
		combat.entities.erase(enemy)
		var gold := Adapter.kill_gold(enemy)
		if not combat.has("room_id") and enemy.is_boss:
			gold = 6 + int(combat.wave / 2)
		var drop := {"id": enemy.id + ":gold", "kind": "gold", "val": gold, "pos": enemy.pos.duplicate()}
		if combat.has("room_id"):
			Adapter.count_kill(combat, enemy)
			drop.uid = combat.next_uid
			drop.id = Adapter.object_id(combat.encounter_id, drop.uid)
			drop.spawn_index = enemy.spawn_index
			drop.drop_index = 0
			combat.next_uid += 1
		combat.drops.append(drop)
		# Environmental hits have no RunState RNG. Keep the old shock payout
		# and the guaranteed fruit for the room's sentries and chapter boss.
		if combat.has("room_id") and (enemy.is_boss or enemy.get("forced_elite", false)):
			combat.drops.append({"id": Adapter.object_id(combat.encounter_id, combat.next_uid),
				"uid": combat.next_uid, "kind": "fruit", "val": 3, "pos": enemy.pos.duplicate(),
				"spawn_index": enemy.spawn_index, "drop_index": 1})
			combat.next_uid += 1


# The same lightning damage as ArenaEvents.thunder_zone. A3 owns connectivity;
# here an id is hit at most once, even when two loaded chunks report it.
func hazard(ids: Variant, kind: Variant, player_alive := true) -> String:
	if not ids is Array or ids.is_empty() or kind not in ["shock", "lightning"]:
		return "bad_input"
	var targets := {}
	for e in combat.entities:
		targets[e.id] = e
	var unique := {}
	for id in ids:
		if not id is String or (id != combat.character_id and not targets.has(id)):
			return "stale"
		unique[id] = true
	for id in unique:
		if id == combat.character_id:
			if player_alive:
				var amount := AI.scale_enemy_damage({"_difficulty": difficulty}, 2 + int(combat.wave / 3))
				_hurt(amount, player, kind)
		else:
			_damage(targets[id], 14.0 + combat.wave * 3.0)
	return "ok"
