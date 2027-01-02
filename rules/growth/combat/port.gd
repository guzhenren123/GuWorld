extends RefCounted

const Adapter = preload("res://rules/growth/combat/arena_adapter.gd")
const Battle = preload("res://rules/growth/combat/battle.gd")
const Field = preload("res://rules/growth/combat/field.gd")
const RoomSpawn = preload("res://rules/growth/combat/room_spawn.gd")
const Run = preload("res://rules/brotato/run_state.gd")


static func _reject(code: String) -> Dictionary:
	return {"ok": false, "code": code, "value": {}, "patch": {}, "events": []}


static func _commit(combat: Dictionary, args: Dictionary, value := {}, events := []) -> Dictionary:
	combat.last_command_id = args.command_id
	for i in events.size():
		var event: Dictionary = events[i]
		event.source = "A4"
		event.id = event.get("id", "%s:A4:%d" % [args.command_id, i])
	return {"ok": true, "code": "ok", "value": value, "patch": {"combat": combat}, "events": events}


static func _id(s: Variant) -> bool:
	return s is String and not s.strip_edges().is_empty()


static func _hp(state: Dictionary, fallback: float) -> float:
	var actor = state.get("actor", {})
	var hp = state.get("journal", {}).get("hp", actor.get("hp", fallback) if actor is Dictionary else fallback)
	return float(hp) if Field.number(hp) else 0.0


static func _uses(actor) -> int:
	if actor == null:
		return -1
	var definition = actor.get("char_def", {}) if actor is Dictionary else actor.char_def
	var count = actor.get("cicada_uses", 0) if actor is Dictionary else actor.cicada_uses
	if not definition is Dictionary or not definition.get("mechanisms") is Array \
			or not definition.mechanisms.has("cicada") or not count is int or count < 0 or count >= 2:
		return -1
	return count


static func _active(c: Dictionary) -> bool:
	if not c.has("room_id") and (c.get("site") != "D4" or c.get("region_id") != "stone_forest" or c.get("band") != 4):
		return false
	if not _id(c.get("encounter_id")) or not _id(c.get("character_id")) or not _id(c.get("nest_id")) \
			or not c.get("boss") is bool or not c.get("rewound") is bool or not c.get("difficulty_id") is String \
			or not c.get("wave") is int or c.wave < 1 or not Field.number(c.get("hp")) \
			or not Field.number(c.get("elapsed")) or c.elapsed < 0:
		return false
	for key in ["checkpoint", "arena", "hit_commands", "resolved_ids", "cleared_nests"]:
		if not c.get(key) is Dictionary:
			return false
	return c.get("used_paths") is Array and c.get("hit_move_ids") is Array \
		and not c.resolved_ids.has(c.encounter_id) and not c.cleared_nests.has(c.nest_id) \
		and Adapter.valid_records(c)


static func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
	if op not in ["start", "step", "hit", "reinforce", "finish", "rewind"]:
		return _reject("unsupported")
	if not _id(args.get("character_id")) or not _id(args.get("command_id")) \
			or not state.get("meta") is Dictionary or not state.get("combat", {}) is Dictionary \
			or not state.get("journal", {}) is Dictionary or not state.get("nav", {}) is Dictionary \
			or not state.get("terrain", {}) is Dictionary or not state.get("water", {}) is Dictionary \
			or not state.get("water", {}).get("ice", {}) is Dictionary \
			or not (state.get("actor", {}) is Dictionary or state.get("actor") is Run) \
			or not args.get("services", {}) is Dictionary:
		return _reject("bad_input")
	var current: Dictionary = state.get("combat", {})
	if args.character_id != state.meta.get("character_id") \
			or current.get("character_id", args.character_id) != args.character_id:
		return _reject("stale")
	if current.get("last_command_id") == args.command_id:
		return _reject("already_claimed")
	var room_mode: bool = state.meta.get("generator_version") == 2
	if room_mode and (args.has("entities") or args.has("enemies") or args.has("spawn")):
		return _reject("bad_input")
	if op == "start":
		return _start(state, current, args)
	if args.get("encounter_id", current.get("encounter_id", "")) != current.get("encounter_id", ""):
		return _reject("stale")
	if current.get("status") != "active":
		if op == "hit":
			return _outside_hit(state, current, args)
		return _reject("already_claimed" if op == "finish" and current.get("status") in ["won", "retreat", "defeat"] else "unmet")
	if not _active(current) or room_mode != current.has("room_id") or (room_mode and not RoomSpawn.valid(state, current)):
		return _reject("stale")
	if op == "rewind":
		return _rewind(state, current, args, args.get("checkpoint_id"))
	if op == "finish":
		return _finish(state, current, args)
	if not Field.valid(state.get("nav", {}).get("pos")):
		return _reject("bad_input")
	if state.nav.pos.band != current.band:
		return _reject("blocked")
	if op in ["step", "reinforce"] and (not Field.number(args.get("dt")) or args.dt <= 0.0):
		return _reject("bad_input")
	if room_mode and op == "step" and not args.get("actions") is Adapter:
		return _reject("bad_input")
	# A completed native frame can be lethal and still have outstanding A3
	# contacts. Let X drain them before it chooses defeat/rewind over victory.
	var dead := _dead(state, current)
	if op == "reinforce":
		if not room_mode:
			return _reject("unsupported")
		if dead:
			return _reject("blocked")
		return _reinforce(state, current, args)
	if dead and op == "step" and not args.get("actions") is Adapter:
		return _reject("blocked")
	var next := current.duplicate()
	if room_mode:
		next.spawn = current.spawn.duplicate()
	# Immutable opener, resolved history and arena sidecar can be shared. Only
	# duplicate the arrays that this simulation command will update in place.
	for key in ["used_paths", "hit_move_ids"]:
		next[key] = current[key].duplicate()
	if not args.get("actions") is Adapter or op != "step":
		for key in ["entities", "projectiles", "drops", "shockwaves"]:
			next[key] = current[key].duplicate(true)
	var battle := Battle.new(next, state, args.get("services", {}))
	var code: String
	if op == "step":
		code = battle.advance(minf(args.dt, 0.05), args.get("actions", []))
	else:
		if current.hit_commands.has(args.command_id):
			return _reject("already_claimed")
		code = battle.hazard(args.get("entity_ids"), args.get("kind"), not dead)
		next.hit_commands = current.hit_commands.duplicate()
		next.hit_commands[args.command_id] = true
	if code != "ok":
		return _reject(code)
	var remaining: int = RoomSpawn.remaining(next) if room_mode else next.entities.size()
	return _commit(next, args, {"remaining": remaining}, battle.events)


static func _reinforce(state: Dictionary, current: Dictionary, args: Dictionary) -> Dictionary:
	var next := current.duplicate()
	next.spawn = current.spawn.duplicate()
	var code := RoomSpawn.reinforce(state, next, args.dt, args.get("services", {}))
	if code != "ok":
		return _reject(code)
	var value := {"remaining": RoomSpawn.remaining(next), "left": next.spawn.left,
		"alive": next.entities.size(), "spawned": next.entities.size() - current.entities.size(),
		"counts": RoomSpawn.counts(next)}
	if next.spawn.get("waiting", false):
		value.waiting = "no_spawn_cell"
		value.room_id = next.room_id
		value.hint = "暂无安全增援位置，请走开或撤回重试"
	return _commit(next, args, value)


static func _start(state: Dictionary, current: Dictionary, args: Dictionary) -> Dictionary:
	if not _id(args.get("encounter_id")) or not _id(args.get("site")) or not _id(args.get("region_id")) \
			or not state.has("actor") or not Field.valid(state.get("nav", {}).get("pos")) \
			or not args.get("boss", true) is bool or not args.get("provoked", false) is bool:
		return _reject("bad_input")
	var room_mode: bool = state.meta.get("generator_version") == 2
	if not room_mode and (args.has("room_id") or args.site != "D4" or args.region_id != "stone_forest"):
		return _reject("unsupported")
	var boss: bool = args.get("boss", not room_mode)
	var nest = args.get("nest_id") if room_mode else args.get("nest_id", "D4:M" if boss else "D4:monkey")
	if not _id(nest):
		return _reject("bad_input")
	var resolved: Variant = current.get("resolved_ids", {})
	var cleared: Variant = current.get("cleared_nests", {})
	if not resolved is Dictionary or not cleared is Dictionary or not current.get("drops", []) is Array:
		return _reject("bad_input")
	if resolved.has(args.encounter_id) or cleared.has(nest):
		return _reject("already_claimed")
	if current.get("status") == "active":
		return _reject("blocked")
	var field := Field.new(state, args.get("services", {}))
	var foot: Dictionary = state.nav.pos
	var home: Variant
	var size := 0.0
	if not room_mode:
		home = args.home if args.has("home") else field.marker("M", foot.band)
		if not Field.valid(home) or home.band != 4 or home.band != foot.band or field.cell_at(home).is_empty():
			return _reject("blocked")
		var cell := field.cell_at(home)
		# The physical v1 M marker cannot be renamed to mint another win.
		if boss and field.layouts[cell.layout].rows[cell.y][cell.x] == "M":
			if cleared.has("D4:M"):
				return _reject("already_claimed")
			nest = "D4:M"
		size = field.layouts[cell.layout].cell_size
		var delta := (Field.xy(foot) - Field.xy(home)).abs()
		if not args.get("provoked", false) and maxf(delta.x, delta.y) > 2.5 * size:
			return _reject("unmet")
	var actor = state.actor
	var wave = actor.get("wave", 1) if actor is Dictionary else actor.wave
	var difficulty = actor.get("difficulty_id", "standard") if actor is Dictionary else actor.difficulty_id
	var have_hp: bool = actor is Dictionary or state.get("journal", {}).has("hp")
	var hp := _hp(state, 1.0 if have_hp else float(actor.compute_stats().max_hp))
	if hp <= 0.0 or not wave is int or wave < 1 or not difficulty is String:
		return _reject("unmet")
	var combat := {
		"character_id": args.character_id, "encounter_id": args.encounter_id, "nest_id": nest,
		"status": "active", "site": args.site, "region_id": args.region_id, "boss": boss,
		"band": foot.band, "wave": wave, "difficulty_id": difficulty, "hp": hp,
		"elapsed": 0.0, "entities": [], "projectiles": [], "shockwaves": [], "arena": {},
		"drops": [] if room_mode else current.get("drops", []).duplicate(true), "used_paths": [], "hit_move_ids": [],
		"resolved_ids": resolved.duplicate(), "cleared_nests": cleared.duplicate(),
		"checkpoint": {}, "rewound": false, "hit_commands": {},
	}
	if room_mode:
		var code := RoomSpawn.start(state, combat, args, field)
		if code != "ok":
			return _reject(code)
	else:
		Adapter.spawn(state, combat, home, boss, size)
	if combat.entities.is_empty():
		return _reject("unmet")
	var valid := RoomSpawn.valid_opening(state, combat) if room_mode else Adapter.valid_records(combat)
	if not valid:
		return _reject("stale")
	# X saves the matching actor, hp, nav, terrain and water in journal.opener.
	# This half contains combat only; never copy journal, world or account here.
	var checkpoint_id := ""
	var uses := _uses(actor)
	if uses >= 0:
		checkpoint_id = args.encounter_id + ":opening"
		combat.checkpoint = {"checkpoint_id": checkpoint_id, "character_id": args.character_id,
			"encounter_id": args.encounter_id, "uses": uses, "opening": combat.duplicate(true)}
	return _commit(combat, args, {"checkpoint_id": checkpoint_id, "encounter_id": args.encounter_id})


static func _dead(state: Dictionary, combat: Dictionary) -> bool:
	return _hp(state, combat.hp) <= 0.0 or combat.arena.get("player_dead", false) \
		or (combat.has("room_id") and combat.hp <= 0.0)


# Shared by Session._commit and finish(won). A quiet interval, including
# an empty arena with a scheduled ambush, must not produce a win event.
static func can_win(state: Dictionary) -> bool:
	if not state.get("combat") is Dictionary or not state.get("meta") is Dictionary \
			or not state.get("journal", {}) is Dictionary:
		return false
	var c: Dictionary = state.combat
	if c.get("status") != "active" or not c.get("entities") is Array or not c.entities.is_empty() \
			or not _active(c) or _dead(state, c) or c.arena.get("wave_over", false):
		return false
	if state.meta.get("generator_version") != 2:
		return not c.has("room_id")
	if not RoomSpawn.valid(state, c) or RoomSpawn.remaining(c) != 0:
		return false
	if c.boss and not (c.spawn.boss_spawned and c.spawn.boss_defeated):
		return false
	var events: Dictionary = c.arena.get("event_state", {})
	return events.get("wild_gu", {}).get("fleeing", []).is_empty()


static func _finish(state: Dictionary, current: Dictionary, args: Dictionary) -> Dictionary:
	var outcome = args.get("outcome")
	if outcome not in ["won", "retreat", "defeat"]:
		return _reject("bad_input")
	if (outcome == "defeat") != _dead(state, current):
		return _reject("unmet")
	if outcome == "defeat" and not current.rewound and _uses(state.get("actor")) >= 0:
		return _rewind(state, current, args, current.checkpoint.get("checkpoint_id"))
	var won: bool = outcome == "won"
	if won and not can_win(state):
		return _reject("unmet")
	var next := current.duplicate(true)
	next.status = outcome
	next.resolved_ids[next.encounter_id] = outcome
	next.checkpoint = {}
	next.projectiles.clear()
	next.shockwaves.clear()
	next.arena.clear()
	next.erase("steering")
	next.hit_commands.clear()
	var value := {"outcome": outcome}
	if won:
		next.cleared_nests[next.nest_id] = next.encounter_id
		# Room drops move to the persistent field. The original single-nest save
		# format has no field inventory and keeps its old collection contract.
		var durable := []
		var remaining := []
		for drop in next.drops:
			if drop.kind in ["gold", "rough"]:
				durable.append(drop)
			else:
				remaining.append(drop)
		next.drops = remaining
		value["ground" if next.has("room_id") else "collected"] = durable
	else:
		next.used_paths.clear()
		next.hit_move_ids.clear()
		for e in next.entities:
			e.pos = e.home.duplicate()
			e.vel = Vector2.ZERO
			e.kb_vel = Vector2.ZERO
			e.attack_windup = 0.0
			e.charge_t = 0.0
	var payload := {"encounter_id": next.encounter_id, "site": next.site, "region_id": next.region_id,
		"outcome": outcome, "used_paths": next.used_paths.duplicate(), "hit_move_ids": next.hit_move_ids.duplicate(),
		"nest_id": next.nest_id, "boss": won and next.boss}
	if outcome == "defeat":
		value.travel = {"target": "A8", "op": "return_camp", "args": {}}
	return _commit(next, args, value, [{"id": next.encounter_id + ":" + outcome,
		"type": "encounter.finished", "payload": payload}])


static func _rewind(state: Dictionary, current: Dictionary, args: Dictionary, id: Variant) -> Dictionary:
	var uses := _uses(state.get("actor"))
	if current.rewound or uses < 0 or not _dead(state, current):
		return _reject("unmet")
	var cp: Dictionary = current.checkpoint
	if not _id(id) or id != current.encounter_id + ":opening" or id != cp.get("checkpoint_id") \
			or cp.get("character_id") != args.character_id or cp.get("encounter_id") != current.encounter_id \
			or cp.get("uses") != uses \
			or not cp.get("opening") is Dictionary or not _active(cp.opening) or cp.opening.encounter_id != current.encounter_id \
			or (current.has("room_id") and not RoomSpawn.valid_opening(state, cp.opening)) \
			or cp.opening.character_id != args.character_id or cp.opening.get("status") != "active" \
			or cp.opening.nest_id != current.nest_id or cp.opening.boss != current.boss \
			or cp.opening.wave != current.wave or cp.opening.difficulty_id != current.difficulty_id \
			or cp.opening.rewound or not cp.opening.checkpoint.is_empty() or cp.opening.elapsed != 0.0 \
			or cp.opening.entities.is_empty() or cp.opening.hp <= 0:
		return _reject("stale")
	var next: Dictionary = cp.opening.duplicate(true)
	if current.has("room_id"):
		# Restore the formation and timers, while retiring all identifiers
		# allocated on the discarded timeline of this same encounter.
		next.next_uid = maxi(next.next_uid, current.next_uid)
	next.checkpoint = {}
	next.rewound = true
	next.resolved_ids = current.resolved_ids
	next.cleared_nests = current.cleared_nests
	next.hit_commands = current.hit_commands.duplicate()
	var request := {"op": "cicada_rewind", "reason_id": current.encounter_id, "args": {
		"checkpoint_id": id, "encounter_id": current.encounter_id, "expected_uses": uses, "capacity_ratio": 0.20,
	}}
	return _commit(next, args, {"checkpoint_id": id, "rewound": true},
		[{"id": current.encounter_id + ":rewind", "type": "actor.request", "payload": request}])


static func _outside_hit(state: Dictionary, current: Dictionary, args: Dictionary) -> Dictionary:
	if not Field.valid(state.get("nav", {}).get("pos")):
		return _reject("bad_input")
	var actor = state.get("actor", {})
	var wave = actor.get("wave", 1) if actor is Dictionary else actor.wave
	var difficulty = actor.get("difficulty_id", "standard") if actor is Dictionary else actor.difficulty_id
	var battle := Battle.new({"character_id": args.character_id, "encounter_id": args.command_id,
		"entities": [], "wave": wave, "difficulty_id": difficulty}, state, {})
	var code := battle.hazard(args.get("entity_ids"), args.get("kind"))
	if code != "ok":
		return _reject(code)
	return _commit(current.duplicate(), args, {}, battle.events)
