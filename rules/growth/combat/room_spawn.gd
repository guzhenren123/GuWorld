extends RefCounted

const Route = preload("res://rules/growth/rooms/route.gd")
const Adapter = preload("res://rules/growth/combat/arena_adapter.gd")
const Field = preload("res://rules/growth/combat/field.gd")
const AI = preload("res://rules/brotato/enemy_ai.gd")
const Difficulty = preload("res://rules/brotato/difficulty.gd")
const Dungeon = preload("res://rules/dungeon/dungeon_state.gd")
const OPENING := 4
const EPSILON := 1.0e-9


# Both the start request and the active combat must describe RM's current
# attempt. The layout determines the band; the room determines the roster.
static func current_room(state: Dictionary, record: Dictionary) -> Dictionary:
	if not state.get("meta") is Dictionary or state.meta.get("generator_version") != 2 \
			or not state.meta.get("seed") is int or not state.meta.get("character_id") is String \
			or not state.get("world") is Dictionary or not state.get("rooms") is Dictionary \
			or not state.get("nav") is Dictionary or not Field.valid(state.nav.get("pos")):
		return {}
	var world: Dictionary = state.world
	var progress: Dictionary = state.rooms
	var id = record.get("room_id")
	if not id is String or id.is_empty() or not world.get("rooms") is Dictionary \
			or not world.rooms.get(id) is Dictionary or not world.get("layouts") is Dictionary \
			or progress.get("picked") != id or record.get("nest_id") != id \
			or not progress.get("trail") is Array or id in progress.trail \
			or not progress.get("attempts") is Dictionary or world.get("seed", state.meta.seed) != state.meta.seed:
		return {}
	var attempt = progress.attempts.get(id)
	var room: Dictionary = world.rooms[id]
	if not attempt is int or attempt < 1 or record.get("character_id") != state.meta.get("character_id") \
			or record.get("encounter_id") != "%s:%s:%d" % [state.meta.character_id, id, attempt] \
			or room.get("id") != id or room.get("depth") != progress.trail.size() + 1 \
			or not room.has_all(["site", "arena_id", "layout", "chapter", "room_type"]) \
			or room.arena_id not in Dungeon.CHAPTERS[0].arenas or not room.get("spawn_cells") is Array \
			or world.get("start_arena_id", room.arena_id) != room.arena_id \
			or state.meta.get("start_arena_id", room.arena_id) != room.arena_id \
			or record.get("site") != room.site or record.get("region_id") != room.arena_id \
			or not world.layouts.has(room.layout) or id not in world.get("groups", {}).get(room.depth, [id]):
		return {}
	var band = world.layouts[room.layout].band
	var cell := Field.new(state, {}).cell_at(state.nav.pos)
	if record.get("band", band) != band or state.nav.pos.band != band or cell.get("layout") != room.layout:
		return {}
	# RM confirms an open encounter on entry. Once engaged, an unguarded
	# boundary does not become a collision wall when the player steps back.
	if (not record.has("spawn") or Field.Gates.has_lock(room)) \
			and (state.nav.get("site") != room.site or not Field.in_room(room, cell)):
		return {}
	return room


static func counts(combat: Dictionary) -> Dictionary:
	# Actor.wave_kills includes bosses and omits environmental damage. Use
	# accepted spawn indices and the surviving entities for the room ledger.
	var s: Dictionary = combat.spawn
	var elites := 0
	var bosses := 0
	for e in combat.entities:
		if e.is_boss:
			bosses += 1
		elif e.is_elite:
			elites += 1
	var alive: int = combat.entities.size() - bosses
	return {"defeated": s.cursor - alive, "alive": alive, "left": s.left,
		"elites_defeated": s.get("elites_defeated", 0), "elites_alive": elites, "elites_left": s.elites_left,
		"boss_alive": bosses, "boss_defeated": int(s.boss_defeated), "boss_pending": int(s.boss_pending)}


static func valid(state: Dictionary, combat: Dictionary) -> bool:
	var room := current_room(state, combat)
	if room.is_empty() or not combat.get("spawn") is Dictionary or combat.get("difficulty_id") not in Difficulty.ORDER \
			or state.get("difficulty_id", combat.difficulty_id) != combat.difficulty_id:
		return false
	var s: Dictionary = combat.spawn
	var quota := Route.quota(room, combat.difficulty_id)
	if quota.is_empty() or not combat.get("entities") is Array or not combat.get("drops") is Array \
			or not combat.get("next_uid") is int \
			or not Field.number(combat.get("elapsed")) or not combat.get("arena") is Dictionary:
		return false
	var first := mini(OPENING, quota.total)
	if not s.get("left") is int or s.left < 0 or not s.get("cursor") is int \
			or first == 0 or s.cursor < first or s.cursor > quota.total or s.cursor + s.left != quota.total \
			or s.cursor + int(quota.has_boss) >= combat.next_uid or combat.get("wave") != quota.wave \
			or not s.get("elites_left") is int or s.elites_left != maxi(0, quota.elites - s.cursor) \
			or not s.get("elites_defeated", 0) is int or s.get("elites_defeated", 0) < 0 \
			or not s.get("boss_pending") is bool or not s.get("boss_spawned") is bool \
			or not s.get("boss_defeated") is bool or combat.get("boss") != quota.has_boss \
			or s.get("boss", false) != quota.has_boss or s.get("boss_hp", 0) != quota.boss_hp \
			or s.boss_pending or s.boss_spawned != quota.has_boss or (not combat.boss and s.boss_defeated) \
			or (not combat.arena.is_empty() and combat.arena.get("boss_spawned") != s.boss_spawned) \
			or not s.get("max_alive") is int or s.max_alive != quota.max_alive or combat.entities.size() > s.max_alive \
			or not Field.number(s.get("interval")) or absf(s.interval - quota.spawn_interval) > EPSILON \
			or not Field.number(s.get("acc")) or s.acc < 0.0 or not s.get("rng_state") is int \
			or not Field.number(s.get("clock")) or s.clock < 0.0 or s.clock > combat.elapsed:
		return false
	# Each successful reinforcement may round a boundary up by EPSILON.
	if s.acc + (s.cursor - first) * (s.interval - EPSILON) > s.clock + EPSILON \
			or not s.get("waiting", false) is bool \
			or (s.get("waiting", false) and (s.left == 0 or s.acc + EPSILON < s.interval)):
		return false
	# The boss occupies the next source slot after the opening group. Its
	# death never releases that slot to a later escort.
	var forced_alive := 0
	for e in combat.entities:
		if not e is Dictionary or not e.get("spawn_index") is int or e.spawn_index < 0 \
				or e.spawn_index >= s.cursor + int(s.boss_spawned) \
				or e.get("is_boss") != (s.boss_spawned and e.spawn_index == first) \
				or not e.get("kind") is String or not Field.number(e.get("hp")) or not Field.number(e.get("max_hp")) \
				or e.hp <= 0 or e.hp > e.max_hp \
				or not e.get("is_elite") is bool or e.get("forced_elite", false) != (e.spawn_index < quota.elites):
			return false
		if e.is_boss:
			if not e.is_elite or e.kind != "boss" or e.get("boss_arena_id") != room.arena_id \
					or e.max_hp != quota.boss_hp or e.get("radius") != 36.0:
				return false
		elif e.kind == "boss" or (e.kind == "elite" and not e.is_elite):
			return false
		elif e.get("forced_elite", false):
			if e.kind != "elite":
				return false
			forced_alive += 1
	# Even after its owner disappears the guaranteed slot fixes the coin's
	# value. Other templates may have promoted at spawn time.
	for drop in combat.drops:
		if not drop is Dictionary:
			return false
		if drop.get("kind") != "gold":
			continue
		if not drop.get("spawn_index") is int or not drop.get("val") is int:
			return false
		if quota.has_boss and drop.spawn_index == first:
			if drop.val != Adapter.BOSS_GOLD:
				return false
		elif drop.val not in [1, 2] or (drop.spawn_index < quota.elites and drop.val != 2):
			return false
	var ledger := counts(combat)
	# An incidental promotion cannot stand in for a missing guaranteed elite.
	return ledger.boss_alive + ledger.boss_defeated == int(quota.has_boss) \
		and ledger.elites_defeated <= ledger.defeated \
		and ledger.elites_defeated + forced_alive + ledger.elites_left >= quota.elites


# A valid mid-fight gap is not an opening. Rewinding must restore every
# warning, including the extra boss, even if it died before its escorts.
static func valid_opening(state: Dictionary, combat: Dictionary) -> bool:
	if not Adapter.valid_records(combat) or not valid(state, combat):
		return false
	var s: Dictionary = combat.spawn
	var first := mini(OPENING, s.cursor + s.left)
	if combat.get("status") != "active" or combat.get("rewound") != false \
			or s.cursor != first or combat.entities.size() != first + int(combat.boss) \
			or combat.next_uid != combat.entities.size() + 1 or combat.elapsed != 0.0 \
			or s.acc != 0.0 or s.clock != 0.0 \
			or not combat.arena.is_empty() or not combat.projectiles.is_empty() \
			or not combat.drops.is_empty() or not combat.shockwaves.is_empty() or combat.get("hit_commands") != {}:
		return false
	var field := Field.new(state, {})
	var room: Dictionary = state.world.rooms[combat.room_id]
	var homes := {}
	for e in combat.entities:
		var cell := field.cell_at(e.home)
		if e.uid != e.spawn_index + 1 or e.hp != e.max_hp or e.pos != e.home or e.spawn_t != 0.45 or e.attack_cd <= 0.0 \
				or homes.has(cell) or cell not in room.spawn_cells or not Field.in_room(room, cell) \
				or field.center(cell) != e.home or e.boss_enraged or e.get("phase") != 1:
			return false
		homes[cell] = true
	return true


static func remaining(combat: Dictionary) -> int:
	var s: Dictionary = combat.spawn
	var events: Dictionary = combat.arena.get("event_state", {})
	var incoming: bool = events.get("ambush", {}).get("state") == "scheduled"
	return combat.entities.size() + s.left + int(s.boss_pending) + int(incoming)


static func start(state: Dictionary, combat: Dictionary, args: Dictionary, field: Field) -> String:
	var room := current_room(state, args)
	if room.is_empty() or combat.difficulty_id not in Difficulty.ORDER \
			or state.get("difficulty_id", combat.difficulty_id) != combat.difficulty_id:
		return "stale"
	var quota := Route.quota(room, combat.difficulty_id)
	if quota.is_empty() or args.get("quota") != quota or combat.boss != quota.has_boss or combat.wave != quota.wave:
		return "stale"
	if quota.total == 0:
		return "unsupported"
	if not field.can_enter(room, state.nav.pos):
		return field.error if field.error != "" else "blocked"
	var arena_id = state.actor.get("arena_id", room.arena_id) if state.actor is Dictionary else state.actor.arena_id
	if arena_id != room.arena_id:
		return "stale"
	var rng := RandomNumberGenerator.new()
	rng.seed = ("2:%d:%s:%s:spawn:0" % [state.meta.seed, room.arena_id, room.id]).hash()
	combat.room_id = room.id
	combat.next_uid = 1
	combat.spawn = {
		"left": quota.total, "elites_left": quota.elites, "boss_pending": quota.has_boss,
		"boss_spawned": false, "boss_defeated": false, "interval": quota.spawn_interval,
		"acc": 0.0, "clock": 0.0, "max_alive": quota.max_alive, "cursor": 0, "rng_state": rng.state,
	}
	for i in mini(OPENING, quota.total):
		if not _place(state, combat, room, field):
			return field.error if field.error != "" else "blocked"
	if quota.has_boss:
		# The opening and its checkpoint commit together. An invalid map must
		# not publish a partial group or advance the player's RNG.
		combat.spawn.boss = true
		combat.spawn.boss_hp = quota.boss_hp
		if not _place(state, combat, room, field, true):
			return field.error if field.error != "" else "blocked"
	return "ok"


# Credit only time actually advanced by ArenaSim.step. A hurt frame may carry
# the same dt as the main frame, including when hitstop froze the native clock.
static func reinforce(state: Dictionary, combat: Dictionary, dt: float, services: Dictionary) -> String:
	var s: Dictionary = combat.spawn
	var delta := minf(dt, combat.elapsed - s.clock)
	if delta <= 0.0 or s.left == 0:
		return "ok"
	s.clock = combat.elapsed
	s.acc += delta
	if s.acc + EPSILON < s.interval or combat.entities.size() >= s.max_alive:
		return "ok"
	var room: Dictionary = state.world.rooms[combat.room_id]
	var field := Field.new(state, services)
	combat.entities = combat.entities.duplicate()
	while s.acc + EPSILON >= s.interval and s.left > 0 and combat.entities.size() < s.max_alive:
		if not _place(state, combat, room, field):
			s.waiting = true
			break
		s.erase("waiting")
		s.acc = maxf(0.0, s.acc - s.interval)
	return field.error if field.error != "" else "ok"


static func _template(arena: Dictionary, room: Dictionary, boss: bool, forced: bool,
		rng: RandomNumberGenerator) -> Dictionary:
	if boss:
		var dungeon := Dungeon.new()
		dungeon.chapter = room.chapter
		return {"name": arena.boss, "icon": arena.boss_icon, "kind": "boss", "attacks": arena.boss_attacks,
			"hp": dungeon.boss_hp_for_chapter(), "speed": 98.0}
	var roster: Array = arena.enemies
	if not forced:
		# DungeonSim draws uniformly, then EnemyAI rolls promotions.
		return roster[rng.randi_range(0, roster.size() - 1)]
	for template in roster:
		if template.kind == "elite":
			return template
	# Stone Forest has no innate elite. Preserve the guardian's base stats
	# and avoid changing the shared catalog for the next unforced draw.
	return roster.back().merged({"kind": "elite"}, true)


static func _place(state: Dictionary, combat: Dictionary, room: Dictionary, field: Field, boss := false) -> bool:
	var arena := Adapter.arena_definition(state.actor, room.arena_id)
	if arena.get("enemies", []).is_empty() or (boss and not arena.has_all(["boss", "boss_icon", "boss_attacks"])):
		field.error = "unsupported"
		return false
	var s: Dictionary = combat.spawn
	var forced: bool = not boss and s.elites_left > 0
	var index: int = s.cursor + int(s.boss_spawned)
	var rng := RandomNumberGenerator.new()
	rng.state = s.rng_state
	var layout: Dictionary = field.layouts[room.layout]
	# EnemyAI also rolls a legacy arena position. Use a fixed origin for that
	# discarded roll so movement on a retry cannot change the next template.
	var sim := {
		"run": {"rng": rng, "wave": combat.wave, "arena_id": room.arena_id},
		"_difficulty": Difficulty.profile(combat.difficulty_id),
		"player_pos": Field.xy(field.entry_point(room)),
		"arena_rect": Rect2(Vector2.ZERO, Vector2(layout.rows[0].length(), layout.rows.size()) * layout.cell_size),
		"next_uid": combat.next_uid, "enemies": [],
	}
	AI.spawn_enemy(sim, _template(arena, room, boss, forced, rng), boss)
	var e: Dictionary = sim.enemies[0].duplicate(true)
	if (boss and e.max_hp != s.boss_hp) or (forced and not e.is_elite):
		field.error = "stale"
		return false
	var point := field.spawn_point(room, state.nav.pos, combat.entities, index, e.radius)
	if point.is_empty():
		return false
	e.id = Adapter.enemy_id(combat.encounter_id, e.uid)
	e.spawn_index = index
	e.pos = point
	e.home = point.duplicate()
	combat.entities.append(e)
	combat.next_uid = sim.next_uid
	s.rng_state = rng.state
	if boss:
		s.boss_pending = false
		s.boss_spawned = true
	else:
		if forced:
			e.forced_elite = true
			s.elites_left -= 1
		s.cursor += 1
		s.left -= 1
	return true
