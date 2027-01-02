extends RefCounted

const Arena = preload("res://rules/brotato/arena_sim.gd")
const Snapshot = preload("res://rules/brotato/arena_snapshot.gd")
const AI = preload("res://rules/brotato/enemy_ai.gd")
const Difficulty = preload("res://rules/brotato/difficulty.gd")
const Field = preload("res://rules/growth/combat/field.gd")

# X can pass a completed frame as step.actions. Live arena objects, signal
# connections and services never become part of combat or its opening frame.
var encounter_id: String
var band: int
var field: Field
var move_player: Callable
var actions := []
var _killed := {}
var _snapshot := {}
var _base_command: String
var _spawn_indices := {}
var _pickups := []
var _drop_spawn := -1
var _room_mode := false


static func arena_definition(actor, arena_id: String) -> Dictionary:
	if actor is Object:
		return actor.defs.arenas_by_id.get(arena_id, {})
	var arenas: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content/mod/arenas.json"))
	if arenas is Array:
		for arena in arenas:
			if arena.id == arena_id:
				return arena
	return {}


# Use the existing roster, difficulty curves, attack lists and uid allocator.
# An encounter-local stream avoids advancing the read-only RunState's RNG.
static func spawn(state: Dictionary, combat: Dictionary, home: Dictionary, boss: bool, cell_size: float) -> void:
	var arena := arena_definition(state.actor, "stone_forest")
	if arena.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([state.meta.get("seed", 0), combat.encounter_id])
	var sim := {
		"run": {"rng": rng, "wave": combat.wave, "arena_id": combat.region_id},
		"_difficulty": Difficulty.profile(combat.difficulty_id),
		"player_pos": Field.xy(state.nav.pos), "arena_rect": Rect2(Vector2.ZERO, Arena.ARENA_SIZE),
		"enemies": [], "next_uid": 1,
	}
	for template in arena.enemies:
		if template.kind == "rush":
			AI.spawn_enemy(sim, template, false)
			break
	if boss:
		AI.spawn_enemy(sim, {
			"name": arena.boss, "icon": arena.boss_icon, "kind": "boss",
			"attacks": arena.boss_attacks, "hp": AI.BOSS_HP_BY_WAVE[5], "speed": 96.0,
		}, true)
	for e in sim.enemies:
		e.id = enemy_id(combat.encounter_id, e.uid)
		e.pos = home.duplicate()
		if boss and not e.is_boss:
			e.pos.x -= cell_size
		e.home = e.pos.duplicate()
		# Attack lists on spawned enemies can alias the catalog's definitions.
		combat.entities.append(e.duplicate(true))
	combat.next_uid = sim.next_uid


static func enemy_id(encounter: String, uid: int) -> String:
	return "%s:enemy:%d" % [encounter, uid]


static func object_id(encounter: String, uid: int) -> String:
	return "%s:object:%d" % [encounter, uid]


# Native and environmental kills share the same drops. A chapter boss
# has its own bounty, independent of the arena's difficulty curve.
const BOSS_GOLD := 8


static func kill_gold(enemy: Dictionary) -> int:
	return BOSS_GOLD if enemy.is_boss else (2 if enemy.is_elite else 1)


# Both ArenaSim and A3 can land a lethal hit. The caller owns this spawn
# dictionary; the opening checkpoint and the previous frame stay immutable.
static func count_kill(combat: Dictionary, enemy: Dictionary) -> void:
	if enemy.is_boss:
		combat.spawn.boss_defeated = true
	elif enemy.is_elite:
		combat.spawn.elites_defeated = combat.spawn.get("elites_defeated", 0) + 1


# Called by X on a private, already restored RunState. The luck penalty is
# derived from cicada_uses in existing rules. Do not also debit current luck.
static func cicada_cost(run, expected_uses: int) -> bool:
	if expected_uses < 0 or expected_uses >= 2 or run.cicada_uses != expected_uses \
			or not run.char_def.get("mechanisms", []).has("cicada"):
		return false
	var cult: Dictionary = run.cult
	if not Field.number(cult.get("zuida_zhenyuan")) or cult.zuida_zhenyuan <= 0.0 \
			or not Field.number(cult.get("zhenyuan")):
		return false
	run.cicada_uses += 1
	if run.is_hardcore():
		cult.heaven_gaze = mini(2, int(cult.get("heaven_gaze", 0)) + 1)
	cult.zhenyuan = maxf(0.0, cult.zhenyuan - cult.zuida_zhenyuan * 0.20)
	cult.purified_essence = Arena.CULT_V2.get_purified_essence(cult)
	return true


static func _native(records: Array) -> Array:
	var result := records.duplicate(true)
	for entry in result:
		entry.pos = Field.xy(entry.pos)
	return result


# ArenaSnapshot checks the types of its top-level fields. Check A4's world
# coordinates and identities before converting them to native arrays. Missing
# uid/id pairs must never be regenerated from the current array order.
static func valid_records(combat: Dictionary) -> bool:
	if not combat.get("encounter_id") is String or combat.encounter_id.is_empty() \
			or not combat.get("next_uid") is int or combat.next_uid < 1 or not combat.get("band") is int \
			or not combat.get("shockwaves") is Array:
		return false
	var room_mode := combat.has("room_id")
	var slots := 0
	if room_mode:
		if not combat.get("arena") is Dictionary or not combat.get("spawn") is Dictionary \
				or not combat.spawn.get("cursor") is int or not combat.spawn.get("boss_spawned") is bool:
			return false
		slots = combat.spawn.cursor + int(combat.spawn.boss_spawned)
		var events = combat.arena.get("event_state", {})
		if not events is Dictionary or not events.get("ambush", {}) is Dictionary \
				or not events.get("wild_gu", {}) is Dictionary or not events.get("wild_gu", {}).get("fleeing", []) is Array:
			return false
	var seen := {}
	var uids := {}
	var indices := {}
	var sources := {}
	for key in ["entities", "projectiles", "drops"]:
		if not combat.get(key) is Array:
			return false
		for item in combat[key]:
			if not item is Dictionary or not item.get("id") is String or item.id.is_empty() \
					or seen.has(item.id) or item.id == combat.get("character_id") \
					or not Field.valid(item.get("pos")) or item.pos.band != combat.band:
				return false
			seen[item.id] = true
			if room_mode:
				if not item.get("uid") is int or item.uid < 1 or item.uid >= combat.next_uid or uids.has(item.uid):
					return false
				uids[item.uid] = true
				if key == "entities":
					if not item.get("spawn_index") is int or item.spawn_index < 0 \
							or item.spawn_index >= slots or indices.has(item.spawn_index):
						return false
					indices[item.spawn_index] = true
				elif item.id != object_id(combat.encounter_id, item.uid):
					return false
			if item.has("vel") and (not item.vel is Vector2 or not item.vel.is_finite()):
				return false
			match key:
				"entities":
					if not item.get("uid") is int or item.uid < 1 or item.uid >= combat.next_uid \
							or item.id != enemy_id(combat.encounter_id, item.uid) \
							or not Field.valid(item.get("home")) or item.home.band != combat.band \
							or not Field.number(item.get("hp")) or item.hp <= 0 \
							or not Field.number(item.get("radius")) or item.radius <= 0 \
							or not item.get("is_boss") is bool or not item.get("is_elite") is bool \
							or not item.get("boss_enraged") is bool or not item.get("attacks") is Array \
							or not item.get("attack_index") is int or item.attack_index < 0 \
							or item.attack_index >= maxi(1, item.attacks.size()):
						return false
					for stat in ["max_hp", "speed", "dmg", "spawn_t", "attack_cd"]:
						if not Field.number(item.get(stat)):
							return false
				"projectiles":
					if not _valid_shot(item):
						return false
				"drops":
					# Both contact pickup and the victory payout consume these
					# values directly. Reject a damaged save before either can run.
					if not item.get("kind") is String or not item.get("val") is int \
							or (item.kind == "gold" and item.val <= 0) \
							or (item.kind == "rough" and not item.get("stone") is Dictionary):
						return false
					if room_mode and (item.kind in ["gold", "fruit"] or item.has("spawn_index") or item.has("drop_index")):
						if not item.get("spawn_index") is int or item.spawn_index < 0 or item.spawn_index >= slots \
								or indices.has(item.spawn_index) or not item.get("drop_index") is int \
								or item.drop_index != (1 if item.kind == "fruit" else 0):
							return false
						if item.kind == "fruit" and item.val != 3:
							return false
						var source := Vector2i(item.spawn_index, item.drop_index)
						if sources.has(source):
							return false
						sources[source] = true
	for wave in combat.shockwaves:
		if not wave is Dictionary or not wave.get("pos") is Vector2 or not wave.pos.is_finite() \
				or not Field.number(wave.get("radius")) or not Field.number(wave.get("reach")) \
				or not Field.number(wave.get("dmg")) or not wave.get("spent") is bool:
			return false
	return true


static func _valid_shot(shot: Dictionary) -> bool:
	if not shot.get("hostile") is bool or not shot.get("vel") is Vector2 or not Field.number(shot.get("dmg")):
		return false
	if shot.hostile:
		return Field.number(shot.get("left"))
	return shot.get("wopts") is Dictionary and shot.get("move_id", "") is String \
		and shot.get("hit_uids") is Array and shot.get("piercing") is int and shot.get("path") is String \
		and Field.number(shot.get("dist_left")) and Field.number(shot.get("max_dist")) \
		and shot.has_all(["boomerang", "returning", "bounce", "hit_tex", "slow", "burn", "kb"])


# Start.RESUME skips prep/refills. Never invoke DungeonSim.enter_current_room
# for a chunk transition. Snapshot.restore needs native vectors and integer uids.
static func restore(run, combat: Dictionary, foot: Dictionary) -> Arena:
	if combat.get("status") != "active" or not Field.valid(foot) or foot.band != combat.get("band") \
			or not combat.get("arena") is Dictionary or not Field.number(combat.get("hp")) \
			or not Field.number(combat.get("elapsed")) or combat.elapsed < 0.0 or not valid_records(combat):
		return null
	var data: Dictionary = combat.arena.duplicate(true)
	if combat.has("room_id") and (run.arena_id != combat.region_id or run.difficulty_id != combat.difficulty_id \
			or run.wave != combat.wave or data.get("boss_spawned", combat.spawn.boss_spawned) != combat.spawn.boss_spawned):
		return null
	if data.is_empty():
		var opener := Arena.new(run, Arena.Start.RESUME)
		opener.cached_stats = run.compute_stats()
		opener.hp = float(combat.hp)
		if combat.has("room_id"):
			opener.boss_spawned = combat.spawn.boss_spawned
		opener.event_state = {"arena_id": run.arena_id, "pillars": []}
		opener.km_channel_enabled = true
		data = Snapshot.capture(opener)
	data.player_pos = Field.xy(foot)
	data.enemies = _native(combat.entities)
	data.pickups = _native(combat.drops)
	data.projectiles = []
	data.enemy_shots = []
	for shot in _native(combat.projectiles):
		# The array controller stores the firing move on the shot. Native
		# projectiles pass wopts as the source to ArenaSim._report_hit.
		if not shot.hostile and shot.get("move_id", "") != "":
			shot.wopts.move_id = shot.move_id
		var target: Array = data.enemy_shots if shot.hostile else data.projectiles
		target.append(shot)
	data.enemy_shockwaves = combat.shockwaves.duplicate(true)
	data.next_uid = combat.next_uid
	data.elapsed = combat.elapsed
	var sim := Snapshot.restore(run, data)
	if sim != null:
		sim.external_spawner = true
	return sim


func begin(sim: Arena, state: Dictionary, services: Dictionary) -> void:
	actions.clear()
	_killed.clear()
	_snapshot.clear()
	encounter_id = state.combat.encounter_id
	_base_command = state.combat.last_command_id
	band = state.combat.band
	_room_mode = state.combat.has("room_id")
	_spawn_indices.clear()
	_drop_spawn = -1
	if _room_mode:
		_pickups = sim.pickups
		for e in state.combat.entities:
			_spawn_indices[e.uid] = e.spawn_index
	field = Field.new(state, services)
	if _room_mode and state.combat.boss:
		# Phase-two lightning uses the native arena size for targeting. Its
		# coordinates are on the full layout, including distant bends and banks.
		var room: Dictionary = state.world.rooms[state.combat.room_id]
		var layout: Dictionary = field.layouts[room.layout]
		sim.arena_rect.size = Vector2(layout.origin[0], layout.origin[1]) \
			+ Vector2(layout.rows[0].length(), layout.rows.size()) * layout.cell_size
	sim.external_spawner = true
	if "growth_frame" in sim:
		sim.set("growth_frame", self)
	sim.weapon_cast.connect(_cast)
	sim.enemy_hit.connect(_hit)


func waypoint(origin: Vector2, target: Vector2, radius: float) -> Vector2:
	return Field.xy(field.waypoint(Field.pos(band, origin), Field.pos(band, target), Field.foot_radius(radius)))


func sweep(origin: Vector2, target: Vector2, radius: float) -> Vector2:
	return Field.xy(field.slide(Field.pos(band, origin), Field.pos(band, target), Field.foot_radius(radius)))


func segment(origin: Vector2, target: Vector2) -> Dictionary:
	var clip := field.segment(Field.pos(band, origin), Field.pos(band, target))
	if clip.is_empty():
		return {"to": origin, "wall": {}}
	return {"to": Field.xy(clip.to), "wall": clip.wall}


func record_kill(uid: int) -> void:
	_killed[uid] = true
	if _room_mode:
		# ArenaSim._kill_enemy calls this immediately before emitting its
		# gold and optional fruit. Close the previous batch even for an AoE.
		_tag_drops()
		_drop_spawn = _spawn_indices.get(uid, -1)


func _tag_drops() -> void:
	if _drop_spawn < 0:
		return
	for drop in _pickups:
		if not drop.has("id") and not drop.has("spawn_index") and drop.kind in ["gold", "fruit"]:
			drop.spawn_index = _drop_spawn
			drop.drop_index = 1 if drop.kind == "fruit" else 0


func record_path(path: String) -> void:
	if not path.is_empty():
		actions.append({"type": "cast", "path": path})


func _cast(path: String, _melee: bool) -> void:
	record_path(path)


func _hit(hit: Dictionary) -> void:
	if hit.damage <= 0:
		return
	if hit.lethal:
		_killed[hit.target_uid] = true
	if hit.get("move_id", "") != "":
		actions.append({"type": "confirmed", "move_id": hit.move_id})


func contact(point: Vector2, wall: Dictionary, tool: String) -> void:
	actions.append({"type": "contact", "cell": field.cell_at(Field.pos(band, point)) if wall.is_empty() else wall,
		"tool": tool})


func end(sim: Arena) -> void:
	sim.weapon_cast.disconnect(_cast)
	sim.enemy_hit.disconnect(_hit)
	if "growth_frame" in sim:
		sim.set("growth_frame", null)
	move_player = Callable()
	_tag_drops()
	_pickups = []
	# Assign an identity once on the candidate arena, before capturing it.
	for group in [sim.projectiles, sim.enemy_shots, sim.pickups]:
		for entry in group:
			if not entry.has("id"):
				entry.id = object_id(encounter_id, sim.next_uid)
				if _room_mode:
					entry.uid = sim.next_uid
				sim.next_uid += 1
	_snapshot = Snapshot.capture(sim)


func apply(combat: Dictionary) -> String:
	if _snapshot.is_empty() or encounter_id != combat.encounter_id or band != combat.band \
			or _base_command != combat.last_command_id:
		return "stale"
	if field.error != "":
		return field.error
	var data := _snapshot.duplicate(true)
	if data.wave_over or not Field.number(data.hp) or data.next_uid < combat.next_uid \
			or not Field.number(data.elapsed) or data.elapsed < combat.elapsed:
		return "stale"
	# This frame can only move original survivors or confirm their kills.
	# A4.reinforce runs after apply and uses the post-projectile/drop allocator.
	if data.enemies.size() + _killed.size() != combat.entities.size():
		return "stale"
	var survivors := {}
	for e in combat.entities:
		if not _killed.has(e.uid):
			survivors[e.uid] = e
		elif _room_mode:
			count_kill(combat, e)
	for e in data.enemies:
		if not survivors.has(e.get("uid")) or e.get("id") != survivors[e.uid].id \
				or e.get("home") != survivors[e.uid].home or not e.get("pos") is Vector2 \
				or e.get("spawn_index") != survivors[e.uid].get("spawn_index") \
				or e.get("is_boss") != survivors[e.uid].is_boss \
				or e.get("is_elite") != survivors[e.uid].is_elite \
				or e.get("forced_elite") != survivors[e.uid].get("forced_elite") \
				or e.get("kind") != survivors[e.uid].kind or e.get("max_hp") != survivors[e.uid].max_hp:
			return "stale"
		e.pos = Field.pos(band, e.pos)
		survivors.erase(e.uid)
	if not survivors.is_empty():
		return "stale"
	combat.entities = data.enemies
	combat.projectiles = []
	for key in ["projectiles", "enemy_shots"]:
		for p in data[key]:
			p.pos = Field.pos(band, p.pos)
			p.hostile = key == "enemy_shots"
			combat.projectiles.append(p)
	combat.drops = data.pickups
	for item in combat.drops:
		item.pos = Field.pos(band, item.pos)
	combat.elapsed = data.elapsed
	combat.steering = field.steering
	combat.next_uid = data.next_uid
	combat.hp = data.hp
	combat.shockwaves = data.enemy_shockwaves
	for key in ["player_pos", "enemies", "projectiles", "enemy_shots", "enemy_shockwaves", "pickups", "elapsed", "next_uid"]:
		data.erase(key)
	combat.arena = data
	return "ok" if valid_records(combat) else "stale"
