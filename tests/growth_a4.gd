extends SceneTree

const Port = preload("res://rules/growth/combat/port.gd")
const Field = preload("res://rules/growth/combat/field.gd")
const Adapter = preload("res://rules/growth/combat/arena_adapter.gd")
const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const Shots = preload("res://rules/brotato/arena_projectiles.gd")
const START := {"encounter_id": "demo-a:monkey:1", "site": "D4", "region_id": "stone_forest"}
const WALL := {"layout": "pass4", "x": 3, "y": 8}
const FORD := {"layout": "ford4", "x": 6, "y": 8}
const HERO := "character_ri_fang_yuan_proto"
const MOON := "weapon_ri_moon_blade"

var catalog := Catalog.new()
var checks := 0
var failures := 0
var serial := 0
var queries := {"sweep": 0, "path": 0, "trace": 0, "query": 0}
var sealed := false
var detour := false


func _initialize() -> void:
	if not catalog.load_all():
		quit(1)
		return
	_invalid_and_bypass()
	_wall_and_water()
	_corner()
	_king_attacks()
	_cross_and_settle()
	_victory_pickups()
	_outcomes()
	_arena_roundtrip()
	# The standalone suite must also run before the other packages are installed.
	if "--a4-live" in OS.get_cmdline_user_args():
		_live_ferry()
	print("GROWTH_A4 checks=%d failures=%d" % [checks, failures])
	quit(1 if failures or not checks else 0)


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: ", label)


func _p(x: int, y := 8) -> Dictionary:
	return {"band": 4, "x": x * 64.0 + 32.0, "y": y * 64.0 + 32.0}


# Test strip, same W/M/A and world scale as the slice. Three separately
# loaded layouts let a single chase cross two real origin discontinuities.
func _layout(id: String, first: int, width: int) -> Dictionary:
	var rows := []
	for y in 15:
		var row := ".".repeat(width)
		if first == 0 and y == 8:
			row[15] = "M"
		if first == 0 and y == 3:
			row[5] = "W"
		if first == 24 and y == 8:
			row[3] = "+"
		if first == 34 and y == 3:
			row[20] = "A"
		if first == 34 and y == 8:
			row = "~".repeat(width)
		rows.append(row)
	return {"id": id, "origin": [first * 64, 0], "band": 4, "cell_size": 64, "rows": rows, "exits": []}


func _world() -> Dictionary:
	sealed = false
	detour = false
	return {
		"meta": {"schema": 1, "character_id": "demo-a", "seed": 0, "generator_version": 1, "tick": 0},
		"actor": {"wave": 1, "char_def": {"mechanisms": []}, "cicada_uses": 0, "gold": 30},
		"journal": {"hp": 12.0, "events": {}, "opener": {}}, "account": {"balance": 7},
		"world": {"layouts": {"ferry4": _layout("ferry4", 0, 24),
			"pass4": _layout("pass4", 24, 10), "ford4": _layout("ford4", 34, 27)}},
		"nav": {"site": "D4", "pos": _p(16), "last_camp": "D3"},
		"terrain": {"revision": 0, "edits": {}, "bridges": {}},
		"water": {"gate": "west", "levels": {"ford4:6:8": 1}, "reservoirs": {"D4": 9, "E4": 1}},
		"combat": {"status": "idle", "encounter_id": "", "entities": [], "projectiles": [],
			"resolved_ids": {}, "checkpoint": {}, "drops": [{"id": "prior", "pos": _p(13), "kind": "gold", "val": 1}]},
	}


func _result(value: Dictionary, code := "ok") -> Dictionary:
	return {"ok": code == "ok", "code": code, "value": value, "patch": {}, "events": []}


func _query(args: Dictionary, op: String) -> Dictionary:
	queries[op] += 1
	if op == "query":
		var wall: bool = args.cell == WALL and sealed
		return _result({"material": "+" if wall else ".", "destructible": wall, "opaque": wall,
			"walkable": not wall, "wet": args.cell.layout == "ford4" and args.cell.y == 8})
	var a: Dictionary = args.from
	var b: Dictionary = args.to
	if a.band != b.band:
		return _result({}, "blocked")
	var hit: bool = sealed and a.x < 27 * 64 and b.x >= 27 * 64
	if op == "path":
		if detour:
			return _result({"cells": [{"layout": "ferry4", "x": 15, "y": 8},
				{"layout": "ferry4", "x": 15, "y": 7}, {"layout": "ferry4", "x": 16, "y": 7}]})
		return _result({"cells": []}, "blocked")
	if op == "trace":
		return _result({"clear": not hit, "hit_cell": WALL if hit else {}})
	var safe := b.duplicate()
	if hit:
		safe.x = 27 * 64 - args.radius - 0.01
	return _result({"pos": safe, "hit": hit, "cell": WALL if hit else {}})


func _services() -> Dictionary:
	var services := {}
	for name in queries:
		services["A2." + name] = _query.bind(name)
	return services


func _call(state: Dictionary, op: String, args: Dictionary, command := "") -> Dictionary:
	serial += 1
	var input := args.duplicate(true)
	input.character_id = state.meta.character_id
	input.command_id = command if not command.is_empty() else "demo-a:cmd:%d" % serial
	if not input.has("services"):
		input.services = _services()
	return Port.resolve(op, state, input)


func _accept(state: Dictionary, reply: Dictionary, label: String) -> void:
	check(reply.ok and reply.code == "ok" and reply.patch.keys() == ["combat"], label + " / " + reply.code)
	if reply.ok:
		state.combat = reply.patch.combat


func _deny(reply: Dictionary, code: String, label: String) -> void:
	check(not reply.ok and reply.code == code and reply.patch.is_empty() and reply.events.is_empty() \
		and not reply.value.has("collected"),
		label + " / " + reply.code)


func _freeze(value: Variant) -> void:
	if value is Array or value is Dictionary:
		value.make_read_only()
		for child in value:
			_freeze(value[child] if value is Dictionary else child)


func _step(state: Dictionary, actions := []) -> Dictionary:
	var reply := _call(state, "step", {"dt": 0.05, "actions": actions})
	_accept(state, reply, "advance")
	return reply


func _shot(a: Dictionary, speed: float, damage: float, length: float, move_id: String, direction := Vector2.RIGHT) -> Dictionary:
	var source := {"projectiles": []}
	Shots.fire_single_proj(source, Field.xy(a), direction, speed, damage, length, 1, Color.WHITE, "moon")
	var projectile: Dictionary = source.projectiles[0]
	projectile.move_id = move_id
	return {"type": "fire", "projectile": projectile}


func _invalid_and_bypass() -> void:
	var s := _world()
	_deny(_call(s, "unknown", {}), "unsupported", "unknown operation")
	_deny(_call(s, "start", {}), "bad_input", "missing encounter")
	_deny(_call(s, "finish", {"outcome": "won"}), "unmet", "empty world cannot grant victory")
	# A8 substitute: move along the north road after opening the high breach.
	s.nav.pos = _p(5, 3)
	var road := [_p(5, 4)]
	for x in range(6, 55):
		road.append(_p(x, 4))
	road.append(_p(54, 3))
	var bypass := true
	for to in road:
		s.nav.pos = _query({"from": s.nav.pos, "to": to, "radius": 28.0}, "sweep").value.pos
		var attempt := _call(s, "start", START)
		bypass = bypass and attempt.code == "unmet" and attempt.patch.is_empty() and attempt.events.is_empty()
	check(bypass, "none of the 51 steps along the north road aggros the nest")
	check(s.combat.status == "idle" and s.nav.pos == _p(54, 3), "anchor reached without boss settlement")
	s.nav.site = "E3"
	s.nav.pos = _p(55, 4)
	s.nav.pos.band = 3
	var outside := _call(s, "hit", {"entity_ids": ["demo-a", "demo-a"], "kind": "shock"}, "shore")
	_accept(s, outside, "out-of-combat shock")
	check(s.combat.status == "idle" and outside.events.size() == 1 and outside.events[0].type == "actor.request" \
		and outside.events[0].payload.op == "hurt" and outside.events[0].payload.args.amount == 2,
		"one actor request, no nest")
	_deny(_call(s, "hit", {"entity_ids": ["demo-a"], "kind": "shock"}, "shore"), "already_claimed", "repeat shock")
	s.nav.pos = _p(16)
	s.nav.site = "D4"
	var before := s.duplicate(true)
	var start := _call(s, "start", START)
	check(before == s, "start keeps input immutable")
	_accept(s, start, "start at M")
	var gap := Field.new(s, _services())
	check(gap.cell_at({"band": 4, "x": -1, "y": 256}).is_empty(), "floor coordinates at negative layout boundary")
	var boundary := _services()
	boundary["A2.trace"] = func(_args): return _result({"clear": false, "hit_cell": {}})
	boundary["A2.sweep"] = func(args): return _result({"hit": true, "pos": args.from, "cell": {}})
	var outside_ground := _call(s, "step", {"dt": 0.01, "actions": [_shot(_p(16), 1000, 3, 1000, "")],
		"services": boundary})
	check(outside_ground.ok and outside_ground.events.is_empty() and outside_ground.patch.combat.projectiles.is_empty(),
		"unloaded world boundary absorbs shot without rejecting the transaction")
	_deny(_call(s, "step", {"dt": NAN, "actions": []}), "bad_input", "NaN dt")
	_deny(_call(s, "step", {"dt": 0.01, "actions": [123]}), "bad_input", "malformed action")
	_deny(_call(s, "step", {"dt": 0.01, "services": {}}), "unsupported", "missing sweep")
	var faulty := _services()
	faulty["A2.sweep"] = func(_args): return _result({"hit": true, "pos": {"band": 4, "x": NAN, "y": 3}})
	_deny(_call(s, "step", {"dt": 0.01, "services": faulty}), "bad_input", "bad query result")
	_deny(_call(s, "step", {"dt": 0.01, "actions": [{"type": "confirmed", "move_id": "fake"}]}),
		"bad_input", "cannot declare a hit")
	_deny(_call(s, "finish", {"outcome": "won"}), "unmet", "living king")
	_deny(_call(s, "finish", {"outcome": "defeat"}), "unmet", "living character")
	_deny(_call(s, "finish", {"outcome": "escape"}), "bad_input", "unknown outcome")
	_deny(_call(s, "rewind", {"checkpoint_id": "x"}), "unmet", "no cicada")
	s.meta.character_id = "demo-b"
	_deny(_call(s, "finish", {"outcome": "retreat"}), "stale", "character isolation")
	s.meta.character_id = "demo-a"
	s.nav.pos.band = 5
	_deny(_call(s, "step", {"dt": 0.05}), "blocked", "no cross-band hits")
	var intent := Field.move_intent(_p(15), Vector2(200, 0), 0.05)
	check(intent.target == "A8" and intent.args.to.x == 1002 and intent.args.radius == 28, "only an A8 movement intent")


func _wall_and_water() -> void:
	var s := _world()
	var regular := START.duplicate()
	regular.boss = false
	_accept(s, _call(s, "start", regular), "regular monkey")
	var monkey: Dictionary = s.combat.entities[0]
	sealed = true
	s.nav.pos = _p(40)
	var blocked := _step(s, [_shot(_p(16), 40000.0, 100.0, 3000.0, "miss")])
	check(queries.path > 0 and queries.sweep > 0 and queries.trace > 0 and queries.query > 0, "all A2 queries used")
	check(s.combat.entities[0].pos == monkey.home and s.combat.projectiles.is_empty(), "no path and shot stops at wall")
	check(blocked.events.size() == 1 and blocked.events[0].type == "terrain.request" \
		and blocked.events[0].payload == {"op": "dig", "args": {"cells": [WALL], "from": _p(27), "tool": "basic"}},
		"far wall receives only the traced impact cell and world center")
	check(s.terrain.edits.is_empty() and s.combat.hit_move_ids.is_empty(), "no terrain write or hit credit on wall")
	detour = true
	_step(s)
	check(s.combat.entities[0].pos.y < monkey.home.y and s.combat.entities[0].pos.x == monkey.home.x,
		"follow the first non-origin path cell around an obstruction")
	sealed = false
	_step(s)
	check(s.combat.entities[0].pos.x > monkey.home.x, "immediate pursuit after breach")
	var shock := _step(s, [{"type": "impact", "tool": "lightning", "to": _p(40)}])
	var freeze := _step(s, [{"type": "impact", "tool": "ice", "to": _p(40)}])
	check(shock.events.size() == 1 and shock.events[0].type == "water.request" \
		and shock.events[0].payload.op == "shock" and shock.events[0].payload.args.cell == FORD \
		and shock.events[0].payload.args.entities == [{"id": monkey.id, "cell": {"layout": "ferry4", "x": 15, "y": 8}},
			{"id": "demo-a", "cell": FORD}], "both sides handed to A3 as id/cell")
	check(freeze.events.size() == 1 and freeze.events[0].payload.op == "freeze" \
		and freeze.events[0].payload.args.cells == [FORD], "ice cast on shallow water")
	var before := s.duplicate(true)
	var args := {"entity_ids": [monkey.id, "demo-a", monkey.id, "demo-a"], "kind": "shock"}
	_deny(_call(s, "hit", {"entity_ids": [monkey.id, "foreign"], "kind": "shock"}), "stale", "unknown id rolls back")
	_deny(_call(s, "step", {"dt": 0.05, "actions": [
		{"type": "impact", "tool": "lightning", "to": _p(40)}, {"type": "fire", "projectile": {}}]}),
		"bad_input", "failed action suppresses earlier shock request")
	var hit := _call(s, "hit", args, "arc:1")
	check(s == before, "hazard is a candidate, not an in-place edit")
	_accept(s, hit, "shock through A3")
	check(s.combat.entities[0].hp == monkey.hp - 17.0 and hit.events.size() == 1 \
		and hit.events[0].payload.args.amount == 2 and s.journal.hp == 12, "one deduction per target")
	_step(s)
	_deny(_call(s, "hit", args, "arc:1"), "already_claimed", "out-of-order hazard replay")
	s.journal.hp = 0
	var last_arc := _call(s, "hit", args, "arc:2")
	_accept(s, last_arc, "finish a pending water contact after a lethal shot")
	check(last_arc.events.is_empty() and s.combat.entities.is_empty(), "last shock kills the pursuer, no second player hit")
	_deny(_call(s, "finish", {"outcome": "won"}), "unmet", "mutual water kill cannot win")
	check(_call(s, "finish", {"outcome": "defeat"}).ok, "pending contact allows ordinary defeat")


func _corner() -> void:
	# Both axes push into the upper lip of a one-cell breach. Only a tangent
	# checked by a second sweep can slide around its corner toward the gap.
	var s := _world()
	var attempts := []
	var start := Field.pos(4, Vector2(27 * 64 - 16.8, 8 * 64 - 22.4))
	var services := _services()
	services["A2.sweep"] = func(args):
		attempts.append(args)
		var first := attempts.size() == 1
		return _result({"pos": args.from if first else args.to, "hit": first, "cell": WALL if first else {}})
	var field := Field.new(s, services)
	var origin := Field.xy(start)
	var delta := Vector2(3.0, 1.0)
	var stop := Field.xy(field.slide(start, Field.pos(4, origin + delta), Field.foot_radius(36.0)))
	check(attempts.size() == 2 and attempts[0].radius == 28.0 and attempts[1].radius == 28.0 \
		and attempts[1].from == start and stop == Field.xy(attempts[1].to), "corner slide swept twice at foot radius")
	check(stop.x > origin.x and stop.y < origin.y and stop.distance_to(origin) <= delta.length(),
		"corner contact redirects without adding speed")


func _king_attacks() -> void:
	var s := _world()
	_accept(s, _call(s, "start", START), "king attack opener")
	s.nav.pos = _p(44)
	var king: Dictionary = s.combat.entities[1]
	king.pos = _p(40)
	king.spawn_t = 0.0
	king.attack_cd = 0.0
	king.attack_index = 2
	_step(s)
	check(s.combat.projectiles.size() == 8 and s.combat.projectiles.all(func(p): return p.hostile),
		"existing ring volley spawns eight hostile shots")
	var copy: Dictionary = bytes_to_var(var_to_bytes(s.combat))
	var resumed := Adapter.restore(_run_actor(), copy, s.nav.pos)
	check(resumed != null and resumed.enemy_shots.size() == 8, "data-driven hostile shots restore in ArenaSim")
	var first: Dictionary = copy.projectiles[0]
	_step(s)
	check(s.combat.projectiles[0].pos.x > 2220 and s.combat.projectiles[0].pos != first.pos \
		and s.combat.projectiles[0].id == first.id, "hostile shot continues beyond old bounds")
	king = s.combat.entities[1]
	king.pos = _p(43)
	king.attack_index = 1
	king.attack_cd = 0.0
	var hit := false
	for i in 15:
		for event in _step(s).events:
			if event.type == "actor.request" and event.payload.args.kind == "shockwave":
				hit = true
	check(hit, "stomp windup, expanding ring and actor damage request")


func _reward(journal: Dictionary, event: Dictionary) -> void:
	if event.type != "encounter.finished" or event.payload.outcome != "won" or journal.events.has(event.id):
		return
	# X deduplicates deliveries. A downstream consumer also remembers the
	# encounter, since an import or a retry can use a different event id.
	journal.events[event.id] = true
	var wins: Dictionary = journal.get_or_add("wins", {})
	if not wins.has(event.payload.encounter_id):
		wins[event.payload.encounter_id] = event.id
		journal.rewards = journal.get("rewards", 0) + 1


func _cross_and_settle() -> void:
	var s := _world()
	_accept(s, _call(s, "start", START), "one nest")
	var ids: Array = s.combat.entities.map(func(e): return e.id)
	check(ids.size() == 2 and ids[0] != ids[1] and s.combat.entities[0].speed == 112.0 \
		and s.combat.entities[1].max_hp == 640 and s.combat.entities[1].attacks == ["slam", "stomp", "ring"],
		"stone_forest roster and boss balance")
	s.nav.pos = _p(45)
	var flight := _shot(_p(16), 1400.0, 1.0, 2050.0, "never_hit")
	_step(s, [flight])
	var shot_id: String = s.combat.projectiles[0].id
	var seen := {}
	var field := Field.new(s, _services())
	for i in 295:
		if i == 19:
			s.nav.site = "E4"
			s = bytes_to_var(var_to_bytes(s))
			_deny(_call(s, "start", START), "blocked", "crossing cannot restart active nest")
		var step := _call(s, "step", {"dt": 0.05, "actions": []})
		if not step.ok or not step.events.is_empty():
			check(false, "unexpected failure or settlement at step %d: %s" % [i, step.code])
			return
		s.combat = step.patch.combat
		seen[field.cell_at(s.combat.entities[1].pos).layout] = true
		if i == 19:
			check(s.combat.projectiles[0].id == shot_id and s.combat.projectiles[0].pos.x > 2220.0,
				"original projectile still active beyond old rectangle after reload")
	check(seen.keys() == ["ferry4", "pass4", "ford4"] and s.combat.entities.map(func(e): return e.id) == ids,
		"three blocks, same uid pair")
	check(s.combat.projectiles.is_empty() and s.combat.hit_move_ids.is_empty(), "range expires, misses not credited")
	var id: String = s.combat.entities[0].id
	var water := _step(s, [{"type": "impact", "to": _p(40), "tool": "lightning"}])
	check(water.events[0].payload.args.entities[0].cell.layout == "ford4", "actual pursuer enters shallows")
	_accept(s, _call(s, "hit", {"entity_ids": [id], "kind": "shock"}), "conductive hit")
	_step(s, [{"type": "cast", "path": "ice"}, {"type": "cast", "path": "moon"},
		_shot(_p(45), 30000, 1000, 1500, "woven:17", Vector2.LEFT)])
	check(s.combat.entities.is_empty() and s.combat.drops.size() == 3, "both kills, ordinary drops keep prior identity")
	var before := s.duplicate(true)
	var victory := _call(s, "finish", {"outcome": "won"})
	_accept(s, victory, "finish only once")
	check(victory.value.get("collected") == before.combat.drops and s.combat.drops.is_empty(),
		"victory hands off both kills and the unclaimed opening drop in order")
	_deny(_call(s, "finish", {"outcome": "won"}), "already_claimed", "no second handoff after commit")
	var event: Dictionary = victory.events[0]
	check(victory.events.size() == 1 and event.id == "demo-a:monkey:1:won" and event.source == "A4" \
		and event.type == "encounter.finished" and event.payload.site == "D4" and event.payload.region_id == "stone_forest" \
		and event.payload.size() == 8 and event.payload.encounter_id == START.encounter_id \
		and event.payload.nest_id == s.combat.nest_id and event.payload.outcome == "won" \
		and event.payload.boss and event.payload.used_paths == ["moon", "ice"] \
		and event.payload.hit_move_ids == ["woven:17"], "stable victory, ordered paths and only confirmed move ids")
	_reward(s.journal, event)
	_reward(s.journal, event)
	_reward(s.journal, _call(before, "finish", {"outcome": "won"}).events[0])
	before.combat.drops.clear()
	var empty := _call(before, "finish", {"outcome": "won"})
	check(empty.ok and empty.value.get("collected") == [] and empty.events == victory.events,
		"no pending drops gives an empty array and the same v1 event")
	s = bytes_to_var(var_to_bytes(s))
	var redelivery := event.duplicate(true)
	redelivery.id = START.encounter_id + ":retry"
	_reward(s.journal, redelivery)
	check(s.journal.events.size() == 2 and s.journal.wins == {START.encounter_id: event.id} \
		and s.journal.rewards == 1, "new event id after reload cannot pay the same encounter twice")
	_deny(_call(s, "finish", {"outcome": "won"}), "already_claimed", "no second settlement on reload")
	_deny(_call(s, "start", START), "already_claimed", "resolved id persists")
	var alias := START.duplicate()
	alias.encounter_id = "demo-a:monkey:2"
	_deny(_call(s, "start", alias), "already_claimed", "renumbered encounter cannot pay this nest again")
	alias.nest_id = "renamed"
	alias.home = _p(15)
	alias.provoked = true
	_deny(_call(s, "start", alias), "already_claimed", "renaming M cannot pay the same physical nest again")
	check(s.journal.rewards == 1 and s.combat.resolved_ids.size() == 1, "replay, reload and re-entry pay exactly once")
	print("A4 chase blocks=", seen.keys(), " ids=", ids, " rewards=", s.journal.rewards, " event=", event.id)


func _run_actor():
	var run := Run.new(catalog, HERO, MOON, "qingmao", 0)
	run.game_mode = "growth"
	run.awakening_pending = false
	return run


func _victory_pickups() -> void:
	var s := _world()
	s.actor = _run_actor()
	s.combat.drops[0].pos = _p(16)
	var regular := START.duplicate()
	regular.boss = false
	_accept(s, _call(s, "start", regular), "ordinary pickup encounter")
	var sim := Adapter.restore(s.actor, s.combat, s.nav.pos)
	var frame := Adapter.new()
	frame.begin(sim, s, _services())
	var initial_gold: int = s.actor.gold
	Adapter.Arena.PICKUPS.tick_pickups(sim, 0.05)
	check(sim.pickups.is_empty() and s.actor.gold == initial_gold + 1, "opening gold collected during play")
	sim._damage_enemy(sim.enemies[0], 500.0, false, false, "moon")
	sim._spawn_pickup(sim.player_pos, "fruit", 3)
	sim._spawn_pickup(sim.player_pos, "rough", 1)
	frame.end(sim)
	_accept(s, _call(s, "step", {"dt": 0.05, "actions": frame}), "last native kill and mixed drops")
	var drops: Array = s.combat.drops.duplicate(true)
	var fruit := drops.filter(func(item): return item.kind == "fruit")
	var before: Dictionary = s.actor.snapshot().duplicate(true)
	for invalid in [{"kind": "gold", "val": -1}, {"kind": "rough", "stone": null}]:
		var damaged := s.duplicate(true)
		damaged.combat.drops.back().merge(invalid, true)
		_deny(_call(damaged, "finish", {"outcome": "won"}), "stale", "invalid pending " + invalid.kind)
	_freeze(s.combat)
	var victory := _call(s, "finish", {"outcome": "won"})
	check(victory.ok and drops.front().kind == "gold" and drops.back().kind == "rough" \
		and victory.value.get("collected") == [drops.front(), drops.back()] \
		and victory.patch.combat.drops == fruit and not fruit.is_empty(),
		"only pending gold and rough leave the combat block, fruit stays")
	if not victory.ok or not victory.value.has("collected"):
		return
	# X substitute: freeze the patch, then let the real payout drain the separate receipt.
	_freeze(victory.patch.combat)
	var candidate = _run_actor()
	check(candidate.restore(before.duplicate(true), true), "restore private payout candidate")
	Adapter.Arena.PICKUPS.settle_wave_end_pickups({"run": candidate, "pickups": victory.value.collected})
	check(candidate.gold == initial_gold + 2 and is_equal_approx(candidate.xp, s.actor.xp + 2.4) \
		and candidate.rough_stones == [drops.back().stone], "one gold with XP, original rough stone, no double credit")
	check(victory.value.collected.is_empty() and victory.patch.combat.drops == fruit \
		and s.actor.snapshot() == before and s.combat.drops == drops, "payout leaves input and retained drops untouched")
	var retry := _call(s, "finish", {"outcome": "won"})
	check(retry.ok and retry.value.get("collected") == [drops.front(), drops.back()],
		"discarding both candidates permits an unchanged retry")


func _outcomes() -> void:
	for outcome in ["defeat", "retreat", "rewind"]:
		var s := _world()
		var run = _run_actor()
		run.cicada_uses = 2 if outcome == "defeat" else 0
		run.cult.zhenyuan = 100.0
		run.cult.zuida_zhenyuan = 100.0
		run.cult.purified_essence = 92.0
		run.gold = 30
		s.actor = run
		var start := _call(s, "start", START)
		_accept(s, start, "start " + outcome)
		var original: Array = s.combat.entities.duplicate(true)
		var opener := {"checkpoint_id": start.value.checkpoint_id, "actor": run.snapshot(), "hp": s.journal.hp,
			"nav": s.nav.duplicate(true), "water": s.water.duplicate(true), "terrain": s.terrain.duplicate(true)}
		run.cult.zhenyuan = 60.0
		run.gold = 23
		run.items["item_ri_little_light_gu"] = 1
		s.terrain.edits["pass4:3:8"] = "."
		s.terrain.revision += 1
		s.water.gate = "down"
		s.water.reservoirs = {"D4": 5, "E4": 5}
		s.water.levels["ford4:6:8"] = 2
		s.nav.pos = _p(40)
		s.nav.site = "E4"
		_step(s, [_shot(_p(16), 1400, 1, 600, "miss")])
		_accept(s, _call(s, "hit", {"entity_ids": [original[1].id], "kind": "shock"}), "damage king")
		s.combat.drops.append({"id": "fresh", "kind": "gold", "val": 1, "pos": _p(25)})
		s.combat.drops.append({"id": "ore", "kind": "rough", "val": 1, "pos": _p(26), "stone": run.make_mine_rough_stone()})
		var unclaimed: Array = s.combat.drops.duplicate(true)
		s.account.balance = 9
		if outcome != "retreat":
			s.journal.hp = 0
		s.combat = bytes_to_var(var_to_bytes(s.combat))
		var result := _call(s, "finish", {"outcome": "retreat" if outcome == "retreat" else "defeat"})
		check(not result.value.has("collected"), "no pickup handoff on " + outcome)
		if outcome == "rewind":
			_deny(_call(s, "rewind", {"checkpoint_id": "another:opening"}), "stale", "wrong checkpoint")
			var corrupt := s.duplicate(true)
			corrupt.combat.checkpoint.opening.character_id = "demo-b"
			_deny(_call(corrupt, "finish", {"outcome": "defeat"}), "stale", "reject foreign opener before payment")
			corrupt = s.duplicate(true)
			corrupt.combat.checkpoint.opening.entities[0].id = "demo-b:monkey:1:enemy:1"
			_deny(_call(corrupt, "rewind", {"checkpoint_id": opener.checkpoint_id}), "stale", "reject alien enemy before payment")
			var explicit := _call(s, "rewind", {"checkpoint_id": opener.checkpoint_id})
			check(result.ok and result.events == explicit.events and result.value == explicit.value \
				and result.value.rewound, "lethal auto and explicit rewind agree")
			var request: Dictionary = explicit.events[0].payload
			check(explicit.events.size() == 1 and explicit.events[0].type == "actor.request" \
				and request.op == "cicada_rewind" and request.args.checkpoint_id == opener.checkpoint_id \
				and s.combat.status == "active" and run.cicada_uses == 0 and run.cult.zhenyuan == 60,
				"no cost or side effects before X validates opener")
			# Fake X: restore all five participants on a private candidate, then pay.
			var restored = _run_actor()
			check(restored.restore(opener.actor, true), "restore RunState opener")
			s.actor = restored
			s.journal.hp = opener.hp
			for key in ["terrain", "water", "nav"]:
				s[key] = opener[key]
			_accept(s, explicit, "restore combat")
			check(Adapter.cicada_cost(restored, request.args.expected_uses), "pay once after restoration")
			check(not Adapter.cicada_cost(restored, request.args.expected_uses), "duplicate debit blocked")
			check(restored.cult.zhenyuan == 80.0 and restored.cult.purified_essence == 80.0 \
				and restored.cicada_uses == 1 and restored.gold == 30 and not restored.items.has("item_ri_little_light_gu"),
				"restores bag and 100 then charges 20% capacity")
			check(s.nav.pos == _p(16) and s.terrain.edits.is_empty() and s.water.gate == "west" \
				and s.water.reservoirs == {"D4": 9, "E4": 1} and s.water.levels["ford4:6:8"] == 1 \
				and s.combat.entities == original and s.combat.drops.size() == 1 \
				and s.combat.drops[0].id == "prior" and s.combat.projectiles.is_empty() \
				and s.combat.used_paths.is_empty() and s.combat.resolved_ids.is_empty(), "same encounter opener, no duplicated drops")
			s.journal.hp = 0
			_deny(_call(s, "rewind", {"checkpoint_id": opener.checkpoint_id}), "unmet", "once per encounter")
			check(_call(s, "finish", {"outcome": "defeat"}).value.outcome == "defeat", "second death returns to camp")
		else:
			_accept(s, result, outcome)
			_reward(s.journal, result.events[0])
			check(not s.journal.has("wins") and not s.journal.has("rewards"), "no downstream win on " + outcome)
			check(s.combat.drops == unclaimed, "all unclaimed drops retained on " + outcome)
			check(result.events.size() == 1 and result.events[0].payload.outcome == outcome \
				and result.events[0].payload.used_paths.is_empty() and result.events[0].payload.hit_move_ids.is_empty() \
				and not result.events[0].payload.boss and s.combat.cleared_nests.is_empty(), "no challenge credit")
			check(s.combat.entities[1].pos == original[1].home and s.combat.entities[1].hp == 623.0 \
				and s.combat.projectiles.is_empty() and s.combat.checkpoint.is_empty(), "unbeaten king home")
			check(run.cult.zhenyuan == 60 and run.gold == 23 and run.items.has("item_ri_little_light_gu") \
				and s.terrain.edits.has("pass4:3:8") and s.water.gate == "down" and s.water.reservoirs.E4 == 5,
				"world and spending survive " + outcome)
			check(result.value.has("travel") == (outcome == "defeat"), "only defeat requests return_camp")
			var retry := START.duplicate()
			retry.encounter_id = "demo-a:monkey:2"
			retry.provoked = true
			var revisit := s.duplicate(true)
			revisit.journal.hp = 1
			check(_call(revisit, "start", retry).ok, "incomplete challenge can be retried with a new attempt id")
			_deny(_call(revisit, "start", START), "already_claimed", "closed attempt cannot be replayed")
		check(s.account.balance == 9, "account outside combat rollback")
		print("A4 ", outcome, " essence=", s.actor.cult.zhenyuan, " gold=", s.actor.gold,
			" holes=", s.terrain.edits.size(), " gate=", s.water.gate, " water=", s.water.reservoirs,
			" king_hp=", s.combat.entities[1].hp, " bonus=", s.combat.cleared_nests.size())
	var dry := _world()
	dry.actor.cult = {"zhenyuan": 0}
	_accept(dry, _call(dry, "start", START), "dry start")
	dry.journal.hp = 0
	var loss := _call(dry, "finish", {"outcome": "defeat"})
	check(loss.ok and loss.value.travel.op == "return_camp" and loss.patch.combat.status == "defeat" \
		and dry.nav.last_camp == "D3", "no essence or survival skill required to return")
	var hardcore = _run_actor()
	hardcore.dao_mode = "hardcore"
	hardcore.cult.zhenyuan = 0
	hardcore.cult.heaven_gaze = 1
	hardcore.cicada_uses = 1
	check(Adapter.cicada_cost(hardcore, 1) and hardcore.cult.heaven_gaze == 2 \
		and hardcore.cicada_uses == 2 and hardcore.cult.zhenyuan == 0, "hardcore penalty and zero floor")
	check(not Adapter.cicada_cost(hardcore, 2), "maximum two uses per character")


func _arena_roundtrip() -> void:
	var s := _world()
	s.actor = _run_actor()
	var before: Dictionary = s.actor.snapshot()
	_accept(s, _call(s, "start", START), "real RunState, same roster")
	_freeze(s.combat)
	check(not s.actor.defs.arenas_by_id.stone_forest.boss_attacks.is_read_only(), "freezing combat leaves the catalog mutable")
	check(s.actor.snapshot() == before, "spawning never consumes actor RNG")
	var sim := Adapter.restore(s.actor, s.combat, s.nav.pos)
	check(sim != null and sim.external_spawner and sim.enemies.size() == 2, "resume real Arena without prep")
	if sim == null:
		return
	var frame := Adapter.new()
	frame.begin(sim, s, _services())
	frame.move_player = func(_a, b): return b
	sealed = true
	var origin := Field.xy(_p(16))
	var beyond := Field.xy(_p(40))
	var clip := frame.segment(origin, beyond)
	check(clip.wall == WALL and clip.to.x < 27 * 64 and frame.sweep(origin, beyond, 20.0).x < clip.to.x \
		and frame.waypoint(origin, beyond, 20.0) == origin, "native action hooks use A2 trace, radius and path")
	frame.contact(clip.to, clip.wall, "basic")
	frame.contact(clip.to, clip.wall, "basic")
	sim.weapon_cast.emit("moon", false)
	frame.record_path("moon")
	sim._fire_single_proj(sim.player_pos, Vector2.RIGHT, 700, 8.0, 650, 0, Color.WHITE, "moon")
	sim._fire_enemy_volley(sim.enemies[1], "ring", Vector2.LEFT)
	sim._spawn_pickup(sim.player_pos + Vector2(180, 0), "gold", 1)
	sim.weapon_cds[0] = 0.75
	sim._damage_enemy(sim.enemies[0], 500.0, false, false, "moon")
	frame.end(sim)
	var result := _call(s, "step", {"dt": 0.05, "actions": frame})
	_accept(s, result, "commit real candidate")
	_freeze(s.combat)
	check(result.events.size() == 1 and result.events[0].type == "terrain.request" \
		and result.events[0].payload.args.from == _p(27), "same physical surface is requested once per frame")
	sealed = false
	_deny(_call(s, "step", {"dt": 0.05, "actions": frame}), "stale", "same completed frame cannot advance twice")
	var copy: Dictionary = bytes_to_var(var_to_bytes(s.combat))
	_bad_snapshots(s, copy)
	var resumed := Adapter.restore(s.actor, copy, _p(22))
	check(resumed != null and resumed.player_pos == Field.xy(_p(22)) and resumed.enemies.size() == 1 \
		and resumed.enemies[0].uid == sim.enemies[0].uid and resumed.enemy_shots.size() == 8 \
		and resumed.projectiles.size() == 1 and resumed.projectiles[0].id == sim.projectiles[0].id \
		and resumed.pickups[1].id == sim.pickups[1].id and resumed.weapon_cds[0] == 0.75, "native snapshot, ids and cooldowns")
	if resumed == null:
		return
	s.nav.pos = _p(22)
	frame.begin(resumed, s, _services())
	frame.move_player = func(_from, to): return to
	var previous_time := resumed.elapsed
	resumed.step(0.025)
	frame.end(resumed)
	_accept(s, _call(s, "step", {"dt": 0.025, "actions": frame}), "continue restored Arena")
	check(is_equal_approx(s.combat.elapsed, previous_time + 0.025) \
		and s.combat.projectiles[0].id == sim.projectiles[0].id and s.combat.used_paths == ["moon"],
		"ArenaSim owns this tick; no second simulation in A4")
	copy = bytes_to_var(var_to_bytes(s.combat))
	frame.begin(resumed, s, _services())
	resumed.enemies.clear()
	frame.end(resumed)
	_deny(_call(s, "step", {"dt": 0.05, "actions": frame}), "stale", "chunk unload cannot impersonate a kill")
	resumed = Adapter.restore(s.actor, copy, s.nav.pos)
	frame.begin(resumed, s, _services())
	resumed.enemies[0].id = "another-nest"
	frame.end(resumed)
	_deny(_call(s, "step", {"dt": 0.05, "actions": frame}), "stale", "a native frame cannot relabel a survivor")
	resumed = Adapter.restore(s.actor, copy, s.nav.pos)
	frame.begin(resumed, s, _services())
	frame.record_kill(resumed.enemies[0].uid)
	resumed.enemies.clear()
	frame.end(resumed)
	_accept(s, _call(s, "step", {"dt": 0.05, "actions": frame}), "explicit periodic kill")
	check(_call(s, "finish", {"outcome": "won"}).ok, "verified kill opens settlement")
	s.journal.hp = 0
	_deny(_call(s, "finish", {"outcome": "won"}), "unmet", "mutual kill checks survival first")
	var saved := _call(s, "finish", {"outcome": "defeat"})
	check(saved.ok and saved.value.rewound and saved.events[0].type == "actor.request" \
		and saved.patch.combat.entities.size() == 2, "lethal tick reopens the same boss encounter")


func _bad_snapshots(s: Dictionary, snapshot: Dictionary) -> void:
	for change in [
		["entities", "uid", 0], ["entities", "id", "another:enemy:2"], ["entities", "hp", NAN],
		["entities", "attacks", null], ["entities", "attack_index", 42], ["entities", "speed", INF],
		["entities", "home", {"band": 3, "x": 10, "y": 1}], ["projectiles", "vel", Vector2.INF],
		["projectiles", "wopts", null], ["drops", "id", snapshot.projectiles[0].id],
	]:
		var copy := snapshot.duplicate(true)
		copy[change[0]][0][change[1]] = change[2]
		check(Adapter.restore(s.actor, copy, s.nav.pos) == null, "reject invalid %s.%s" % [change[0], change[1]])
	var duplicate := snapshot.duplicate(true)
	duplicate.entities.append(duplicate.entities[0].duplicate(true))
	check(Adapter.restore(s.actor, duplicate, s.nav.pos) == null, "reject duplicated enemy identity")
	var stale := s.duplicate()
	stale.combat = duplicate
	_deny(_call(stale, "finish", {"outcome": "retreat"}), "stale", "malformed save cannot become a resolved encounter")
	check(snapshot == s.combat, "snapshot validation never changes a live record")


func _ok(reply: Dictionary, label: String) -> bool:
	check(reply.ok, "%s: %s %s" % [label, reply.code, str(reply.value) if not reply.ok else ""])
	return reply.ok


func _walk(session, points: Array) -> bool:
	for p in points:
		var move: Dictionary = session.dispatch("A8", "move", {"to": p, "radius": session.BODY_RADIUS})
		var reached: bool = move.ok and session.state.nav.pos == p
		check(reached, "A8 move to %s: %s" % [p, move.value])
		if not reached:
			return false
	return true


# Opt-in supplement to the tests with query doubles. Exercise X's real movement,
# water routing, Arena tick and save codec in a private, process-specific root.
func _live_ferry() -> void:
	var session_script = load("res://rules/growth/integration/session.gd")
	var root_path := "user://growth-a4-%d-%d/" % [OS.get_process_id(), Time.get_ticks_usec()]
	_live_bypass(session_script.new(catalog, root_path))
	_live_river(session_script.new(catalog, root_path))
	_live_upkeep_boundary(session_script.new(catalog, root_path + "exact/"), true)
	_live_upkeep_boundary(session_script.new(catalog, root_path + "short/"), false)
	# Check both rows of each shortcut independently, not a double-wide cut.
	for row in [3, 4, 9, 10]:
		var session = session_script.new(catalog, root_path)
		var id := "chase-%d" % row
		if not _ok(session.create(id, 0, {"char_id": HERO, "weapon_id": MOON}), "live create") \
				or not _ok(session.swap_control(), "equip lightning") \
				or not _ok(session.dispatch("A8", "cross", {"exit_id": "well_up_surface"}), "live well") \
				or not _walk(session, [_p(5, 4), _p(12, 4), _p(12), _p(13)]) \
				or not _ok(session.step(), "enter M"):
			continue
		var opening: Dictionary = session.state.combat
		check(opening.status == "active" and opening.entities.size() == 2, "real nest spawned")
		var approach := [_p(12), _p(12, 4), _p(26, 4)] if row <= 4 else [_p(13, 9), _p(18, 9), _p(18, 10), _p(26, 10)]
		if row in [3, 9]:
			approach.append(_p(26, row))
		if not _walk(session, approach):
			continue
		if not _cut(session, row) or not _walk(session, [_p(40, row)]):
			continue
		_live_chase(session, row, opening)


func _cut(session, row: int) -> bool:
	for x in range(27, 34):
		var cell := {"layout": "ferry4", "x": x, "y": row}
		if x == 27 and session.state.combat.status == "active":
			# Confirm that the first projectile actually changes A2 and A3 in
			# this transaction; leave the rest of the cut to the normal tool.
			var shot := _shot(session.state.nav.pos, 1200, 5, 600, "wall-only")
			var impact: Dictionary = session.dispatch("A4", "step", {"dt": 0.05, "actions": [shot]})
			if not _ok(impact, "hit first rock"):
				return false
			check(impact.events.any(func(e): return e.type == "terrain.changed" and e.payload.cells.has(cell)) \
				and session.state.combat.hit_move_ids.is_empty(), "first hit opened rock, no move credit")
		elif not _ok(session.dispatch("A2", "dig", {"tool": "basic", "cells": [cell]}), "open cut"):
			return false
		if not _walk(session, [_p(x, row)]):
			return false
	return true


func _live_bypass(session) -> void:
	if not _ok(session.create("bypass", 0, {"char_id": HERO, "weapon_id": MOON}), "bypass create") \
			or not _ok(session.dispatch("A8", "cross", {"exit_id": "well_up_surface"}), "bypass well"):
		return
	for point in [_p(5, 4), _p(14, 4), _p(14, 3), _p(14, 4), _p(26, 4)]:
		if not _walk(session, [point]) or not _ok(session.step(), "check aggro along W-R"):
			return
	if not _cut(session, 4) or not _walk(session, [_p(54, 4), _p(54, 3)]) \
			or not _ok(session.step(), "arrive at A") \
			or not _ok(session.dispatch("A8", "cross", {"exit_id": "bank_up"}), "board from anchor"):
		return
	check(session.state.nav.site == "E3" and session.state.journal.nest_attempts == 0 \
		and session.state.combat.status == "idle", "W-R-A-E3 bypass without a challenge or a reward")
	print("A4 live bypass=W-R-A-", session.state.nav.site, " attempts=", session.state.journal.nest_attempts)


func _live_river(session) -> void:
	if not _ok(session.create("river", 0, {"char_id": HERO, "weapon_id": MOON}), "river create") \
			or not _ok(session.dispatch("A8", "cross", {"exit_id": "well_up_surface"}), "river well"):
		return
	for point in [_p(5, 4), _p(24, 4), _p(24, 10), _p(22, 10), _p(22, 13)]:
		if not _walk(session, [point]) or not _ok(session.step(), "east of M"):
			return
	var river := _p(55, 3)
	river.band = 5
	if not _ok(session.dispatch("A8", "cross", {"exit_id": "drop_d4"}), "drop to D5") \
			or not _walk(session, [river]) or not _ok(session.step(), "cross to E5") \
			or not _ok(session.dispatch("A8", "cross", {"exit_id": "rise_e4_river"}), "rise to E4") \
			or not _walk(session, [_p(37, 4), _p(54, 4), _p(54, 3)]) or not _ok(session.step(), "reach A"):
		return
	var s: Dictionary = session.state
	check(s.combat.status == "idle" and s.journal.nest_attempts == 0 and s.terrain.edits.is_empty(),
		"D5-E5 detour neither opens the wall nor wakes the nest")
	if not _ok(session.dispatch("A8", "cross", {"exit_id": "bank_up"}), "board after detour"):
		return
	check(session.state.nav.site == "E3", "board without digging or fighting")
	if not _ok(session.dispatch("A8", "cross", {"exit_id": "bank_up_surface"}), "return to shore") \
			or not _walk(session, [_p(54, 4), _p(50, 4)]):
		return
	session.state.journal.hp = 1
	session.state.actor.cult.zhenyuan = 0.0
	var wet := {"layout": "ferry4", "x": 50, "y": 4}
	var hurt: Dictionary = session.dispatch("A3", "shock", {"cell": wet, "entities": [{"id": "river", "cell": wet}]})
	check(hurt.ok and session.state.combat.status == "idle" and session.state.journal.hp == 1 \
		and session.state.actor.cicada_uses == 0 and session.state.actor.cult.zhenyuan == 0.0 \
		and session.state.nav.pos == session.state.world.sites.E3.pos \
		and hurt.events.any(func(e): return e.type == "nav.arrived" and e.payload.via == "defeat"),
		"fatal field shock returns to camp without a combat opener or payment")


func _live_chase(session, row: int, opening: Dictionary) -> void:
	var state: Dictionary = session.state
	var sim := Adapter.restore(state.actor, state.combat, state.nav.pos)
	var frame := Adapter.new()
	frame.begin(sim, state, session.ports.services(state))
	# Keep both chasers alive. Fire one long shot west through the opened row.
	sim.hold_gu_fire = true
	sim._fire_single_proj(sim.player_pos, Vector2.LEFT, 800, 1.0, 990, 0, Color.WHITE, "moon")
	frame.end(sim)
	if not _ok(session.dispatch("A4", "step", {"dt": 1.0 / 60, "actions": frame}), "live frame"):
		return
	var ids: Array = opening.entities.map(func(e): return e.id)
	var crossed := false
	var hostile_id := ""
	var volley_crossed := false
	var began := Time.get_ticks_usec()
	var stationary := 0
	var before := []
	for i in 1500:
		var tick: Dictionary = session.step()
		if not tick.ok:
			_ok(tick, "live chase %d" % i)
			return
		var c: Dictionary = session.state.combat
		if i == 52:
			check(c.projectiles.size() == 1 and c.projectiles[0].pos.x < 30 * 64, "live shot crosses cut to D4")
			if not _ok(session.save(), "save live chase") or not _ok(session.resume(c.character_id), "resume live chase"):
				return
			check(c == session.state.combat, "disk retains actors, shot, opener and timers")
		var positions: Array = c.entities.map(func(e): return e.pos)
		if c.entities.size() != 2 or c.status != "active":
			break
		if hostile_id.is_empty() and positions[1].x >= 29 * 64:
			# Put the king's ring on the centerline with one eastbound fragment.
			state = session.state
			sim = Adapter.restore(state.actor, c, state.nav.pos)
			frame.begin(sim, state, session.ports.services(state))
			sim._fire_enemy_volley(sim.enemies[1], "ring", Vector2.RIGHT.rotated(-PI / 8.0))
			frame.end(sim)
			hostile_id = sim.enemy_shots[0].id
			if not _ok(session.dispatch("A4", "step", {"dt": 1.0 / 60, "actions": frame}), "live ring"):
				return
		for shot in c.projectiles:
			if shot.hostile and shot.id == hostile_id and shot.pos.x > 2220:
				volley_crossed = true
		if positions.all(func(p): return p.x >= 37 * 64):
			crossed = true
			break
		stationary = stationary + 1 if positions == before else 0
		before = positions
		if stationary > 30:
			break
	var combat: Dictionary = session.state.combat
	print("A4 live row=", row, " tick=", session.state.meta.tick, " usec=", Time.get_ticks_usec() - began,
		" pos=", combat.entities.map(func(e): return e.pos))
	check(crossed and combat.encounter_id == opening.encounter_id and combat.entities.map(func(e): return e.id) == ids \
		and session.state.journal.nest_attempts == 1, "both native chasers reach E4 through row %d" % row)
	check(volley_crossed, "hostile fragment crosses the same cut and the old rectangle")
	check(not combat.projectiles.any(func(p): return not p.hostile), "westbound shot ends at its range limit")
	if not crossed or row in [3, 9]:
		return
	if row == 4:
		if not _ok(session.save(), "save before simultaneous impacts"):
			return
		_live_lethal_shot(session)
		if not _ok(session.resume(combat.character_id), "reload before lightning"):
			return
	var hp: float = session.state.journal.hp
	var shock: Dictionary = session.step(Vector2.ZERO, session.state.nav.pos, false, true)
	if not _ok(shock, "real cast on connected shallows"):
		return
	var hazards: Array = shock.events.filter(func(e): return e.type == "hazard.hit")
	check(hazards.size() == 1 and hazards[0].payload.entity_ids == ids + [combat.character_id] \
		and session.state.journal.hp == hp - 2 and session.state.combat.entities[0].hp == combat.entities[0].hp - 17 \
		and session.state.combat.entities[1].hp == combat.entities[1].hp - 17, "A3 to A4, all three hit once")
	if not _ok(session.dispatch("A3", "set_gate", {"mode": "down"}), "change live gate") \
			or not _ok(session.save(), "save affected terrain and water"):
		return
	if row == 4:
		_live_outcomes(session, opening)
	else:
		_live_victory(session, opening)


func _live_lethal_shot(session) -> void:
	var s: Dictionary = session.state
	var sim := Adapter.restore(s.actor, s.combat, s.nav.pos)
	var frame := Adapter.new()
	frame.begin(sim, s, session.ports.services(s))
	sim.invuln_timer = 0.0
	var from := sim.player_pos - Vector2(19, 0)
	sim.enemy_shots.append({"pos": from, "_draw_from": from, "vel": Vector2(230, 0), "left": 0.3, "dmg": 10.0})
	frame.end(sim)
	if not _ok(session.dispatch("A4", "step", {"dt": 1.0 / 60, "actions": frame}), "incoming hostile shot"):
		return
	session.state.journal.hp = 1.0
	var result: Dictionary = session.step(Vector2.ZERO, s.nav.pos, false, true)
	check(result.ok and session.state.combat.rewound and session.state.actor.cicada_uses == 1 \
		and result.events.any(func(e): return e.type == "hazard.hit") \
		and not result.events.any(func(e): return e.type == "encounter.finished" or \
			(e.type == "actor.request" and e.payload.op == "hurt")),
		"lethal native shot and water contact in one tick: %s" % result.code)


# Only the final landing fails. X still runs the real preview, A4 retreat,
# and event route before reaching this controlled failure.
class BlockLanding:
	var travel
	var saw_retreat := false

	func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
		if op == "fast":
			saw_retreat = state.combat.status == "retreat"
			return {"ok": false, "code": "blocked", "patch": {}, "events": [], "value": {}}
		return travel.resolve(op, state, args)


func _live_outcomes(session, opening: Dictionary) -> void:
	var s: Dictionary = session.state
	var id: String = opening.character_id
	var before_retreat := _feeding_balance(s.actor)
	var request := {"site": "E3", "confirmed": true}
	var blocked := BlockLanding.new()
	blocked.travel = session.ports.modules.A8
	session.ports.modules.A8 = blocked
	var failed: Dictionary = session.dispatch("A8", "fast", request, "live:travel")
	session.ports.modules.A8 = blocked.travel
	_deny(failed, "blocked", "landing failed after tentative retreat")
	check(blocked.saw_retreat and is_same(session.state, s) and s.combat.status == "active" \
		and not s.journal.opener.is_empty() and not s.journal.commands.has("live:travel"), "failed fast travel keeps the fight open")
	check(_feeding_balance(session.state.actor) == before_retreat, "failed retreat cannot settle upkeep")
	var retreat: Dictionary = session.dispatch("A8", "fast", request, "live:travel")
	check(retreat.ok and session.state.combat.status == "retreat" and session.state.nav.site == "E3" \
		and session.state.terrain == s.terrain and session.state.water == s.water \
		and session.state.combat.entities[1].pos == opening.entities[1].home \
		and session.state.actor.cult.zhenyuan == s.actor.cult.zhenyuan \
		and retreat.events.map(func(e): return e.type) == ["encounter.finished", "nav.arrived"],
		"retry commits one retreat before landing, keeps the cast cost, cut and water")
	check(_feeding_balance(session.state.actor) == before_retreat, "retreat does not settle upkeep")
	if not _ok(session.resume(id), "reload before withdrawal"):
		return
	var lethal := {"entity_ids": [id], "kind": "shock"}
	# The native hurt route retains its invulnerability timer across loads.
	if session.state.journal.get("motion", {}).get("invuln_timer", 0.0) > 0:
		var hp: float = session.state.journal.hp
		check(session.dispatch("A4", "hit", lethal).ok and session.state.journal.hp == hp, "resume retains hit immunity")
		# Let the timer run out away from the king's follow-up attack.
		if not _walk(session, [_p(54, 4)]):
			return
		for i in 60:
			if session.state.journal.motion.invuln_timer <= 0:
				break
			var tick: Dictionary = session.step()
			if not tick.ok:
				_ok(tick, "advance hit immunity")
				return
		var remaining: float = session.state.journal.motion.invuln_timer
		check(remaining <= 0 and session.state.journal.hp == hp, "no new hits during immunity countdown: %s" % remaining)
		if remaining > 0:
			return
	var before_lethal: Dictionary = session.state.combat
	session.state.journal.hp = 1
	var opener: Dictionary = session.state.journal.opener
	var opening_balance := _feeding_balance(opener.actor)
	var wrong := opener.duplicate()
	wrong.character_id = "another-hero"
	session.state.journal.opener = wrong
	_deny(session.dispatch("A4", "hit", lethal, "live:lethal"), "stale", "foreign X opener rolls back lethal hit")
	check(session.state.combat == before_lethal and session.state.actor.cicada_uses == 0 \
		and session.state.terrain == s.terrain and session.state.water == s.water, "failed rewind kept all costs and state")
	session.state.journal.opener = opener
	var rewind: Dictionary = session.dispatch("A4", "hit", lethal, "live:lethal")
	check(rewind.ok and session.state.combat.rewound and session.state.combat.entities == opening.entities \
		and session.state.terrain.edits.is_empty() and session.state.water == s.journal.opener.water \
		and session.state.nav == s.journal.opener.nav and session.state.actor.cicada_uses == 1 \
		and is_equal_approx(session.state.actor.cult.zhenyuan, maxf(0.0, opener.actor.cult.zhenyuan - 0.2 * opener.actor.cult.zuida_zhenyuan)) \
		and session.state.journal.opener.is_empty(), "real rewind undoes seven digs and gate change before charging")
	check(_feeding_balance(session.state.actor) == opening_balance, "rewind restores opening gold and feeding without upkeep")
	if not _ok(session.save(), "save rewind") or not _ok(session.resume(id), "reload rewind"):
		return
	var duplicate: Dictionary = session.dispatch("A4", "hit", lethal, "live:lethal")
	check(duplicate.ok and duplicate.events.is_empty() and session.state.actor.cicada_uses == 1 \
		and session.state.journal.hp == s.journal.opener.hp, "no second payment after resume")
	check(_feeding_balance(session.state.actor) == opening_balance, "replayed rewind leaves feeding unchanged")
	session.state.actor.cult.zhenyuan = 0.0
	session.state.journal.hp = 1
	var defeat: Dictionary = session.dispatch("A4", "hit", lethal)
	check(defeat.ok and session.state.combat.status == "defeat" and session.state.nav.pos == s.world.sites.D4.pos \
		and session.state.actor.cult.zhenyuan == 0.0 and session.state.actor.cicada_uses == 1 \
		and session.state.journal.hp == 1, "once per fight, return to D4 without essence")
	check(_feeding_balance(session.state.actor) == opening_balance, "ordinary defeat does not settle upkeep")
	_ok(session.dispatch("A8", "fast", {"site": "E3"}), "can travel again after ordinary defeat")


# Read both RunState and opener snapshots without initializing feeding on them.
func _feeding_balance(actor) -> Dictionary:
	var feeding: Dictionary = actor.cult.get("feeding", {})
	return {"gold": actor.gold, "serial": feeding.get("battle_serial", 0),
		"due": actor.cult.get("gu_feed_due", 0), "slots": feeding.get("due", {}),
		"missed": feeding.get("missed", {}), "dormant": feeding.get("dormant", {})}.duplicate(true)


# A single ordinary monkey drops one stone. In one case it completes the
# payment; in the other the purse is still one stone short after collection.
func _live_upkeep_boundary(session, funded: bool) -> void:
	# Reuse the non-elite spawn in _victory_pickups. Changing encounter_id
	# would also reroll elite promotion and could change the size of the drop.
	var id := "demo-a"
	var label := "feed-exact" if funded else "feed-short"
	if not _ok(session.create(id, 0, {"char_id": HERO, "weapon_id": MOON}), label + " create") \
			or not _ok(session.dispatch("A8", "cross", {"exit_id": "well_up_surface"}), label + " well") \
			or not _walk(session, [_p(5, 4), _p(12, 4), _p(12), _p(16)]):
		return
	var actor = session.state.actor
	var cost: int = actor.gu_upkeep_cost()
	check(cost >= 2, label + " has at least two stones of upkeep")
	if cost < 2:
		return
	actor.gold = cost - (1 if funded else 2)
	var before := _feeding_balance(actor)
	var xp: float = actor.xp
	var start := START.duplicate()
	start.boss = false
	if not _ok(session.dispatch("A4", "start", start), label + " ordinary encounter"):
		return
	var shot := _shot(session.state.nav.pos, 4000, 1000, 200, "", Vector2.LEFT)
	var args := {"dt": 0.05, "actions": [shot]}
	var command := label + ":shot"
	var win: Dictionary = session.dispatch("A4", "step", args, command)
	if not _ok(win, label + " winning hit"):
		return
	var after := _feeding_balance(session.state.actor)
	var paid := cost if funded else 0
	check(session.state.combat.status == "won" and session.state.combat.drops.is_empty() \
		and win.events.filter(func(e): return e.type == "encounter.finished" and e.payload.outcome == "won").size() == 1 \
		and is_equal_approx(session.state.actor.xp - xp, 2.4), label + " one monkey, one victory, one drop")
	check(after.gold == before.gold + 1 - paid and after.serial == before.serial + 1 \
		and after.due == cost - paid and after.dormant.is_empty(), label + " collect before all-or-nothing upkeep")
	var slots := {}
	var missed := {}
	if not funded:
		for i in actor.weapons.size():
			var profile: Dictionary = actor.weapon_diet_profile(i)
			if not profile.exempt:
				slots["slot_%d" % i] = profile.proxy_gold
				missed["slot_%d" % i] = 1
	check(after.slots == slots and after.missed == missed, label + " exact slot bills and missed meals")
	print("A4 live upkeep=", label, " cost=", cost, " paid=", paid, " balance=", after)
	if not _ok(session.save(), label + " save") or not _ok(session.resume(id), label + " reload"):
		return
	var replay: Dictionary = session.dispatch("A4", "step", args, command)
	check(replay.ok and replay.value.get("duplicate") == true and replay.events.is_empty() \
		and _feeding_balance(session.state.actor) == after and is_equal_approx(session.state.actor.xp - xp, 2.4),
		label + " winning command replay preserves gold, XP, serial and slot balances")


# Observe the real A4.finish inside X's automatic commit. The legacy pickup
# routine empties its input, so copy the receipt before returning it to X.
class VictoryProbe:
	const Field = Port.Field
	const Adapter = Port.Adapter
	var receipts := []

	func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
		var reply := Port.resolve(op, state, args)
		if op == "finish" and reply.ok and reply.value.get("outcome") == "won":
			receipts.append({"drops": reply.value.get("collected", []).duplicate(true),
				"actor": state.actor.snapshot().duplicate(true)})
		return reply


func _live_victory(session, opening: Dictionary) -> void:
	var observer := VictoryProbe.new()
	session.ports.modules.A4 = observer
	_land_victory_shot(session, opening)
	session.ports.modules.A4 = Port
	check(observer.receipts.size() == 1, "one pickup receipt across victory, reload and re-entry")
	if observer.receipts.size() != 1:
		return
	var receipt: Dictionary = observer.receipts.front()
	var amounts: Array = receipt.drops.map(func(p): return p.val if p.kind == "gold" else 0)
	amounts.sort()
	check(amounts == [1, 6], "A4 handed X the two uncollected gold drops")
	var candidate = session._restore_actor(receipt.actor)
	check(candidate != null, "X can restore the actor at the instant of victory")
	if candidate == null:
		return
	var gold: int = candidate.gold
	var xp: float = candidate.xp
	Adapter.Arena.PICKUPS.settle_wave_end_pickups({"run": candidate, "pickups": receipt.drops})
	print("A4 live handoff=", amounts, " isolated payout gold=", candidate.gold - gold, " xp=", candidate.xp - xp)
	check(candidate.gold - gold == 7 and is_equal_approx(candidate.xp - xp, 16.8) and receipt.drops.is_empty(),
		"the original pickup routine pays the observed receipt on a separate actor")


func _land_victory_shot(session, opening: Dictionary) -> void:
	var id: String = opening.character_id
	var before := _feeding_balance(session.state.actor)
	var cost: int = session.state.actor.gu_upkeep_cost()
	check(cost > 0 and before.gold + 7 >= cost, "boss victory can fully pay the equipped gu")
	var xp: float = session.state.actor.xp
	# Launch a test shot in the array controller, then let the native Arena
	# resolve its two impacts after a true A5 disk round trip.
	var shot := _shot(session.state.nav.pos, 1200, 1000, 600, "woven:17", Vector2.LEFT)
	if not _ok(session.dispatch("A4", "step", {"dt": 1.0 / 60, "actions": [shot]}), "fire test shot") \
			or not _ok(session.save(), "save airborne shot") or not _ok(session.resume(id), "resume to land shot"):
		return
	var finished := []
	for i in 30:
		var tick: Dictionary = session.step()
		if not tick.ok:
			_ok(tick, "live finish")
			return
		finished.append_array(tick.events.filter(func(e): return e.type == "encounter.finished"))
		if session.state.combat.status != "active":
			break
	var event_id: String = opening.encounter_id + ":won"
	var after := _feeding_balance(session.state.actor)
	var net: int = after.gold - before.gold
	var paid: int = cost - after.due
	print("A4 live settlement=", finished, " net=", net, " xp=", session.state.actor.xp - xp,
		" cost=", cost, " paid=", paid, " due=", after.due, " battle_serial=", after.serial)
	check(finished.size() == 1 and finished[0].id == event_id and finished[0].payload.outcome == "won" \
		and finished[0].payload.used_paths == ["moon", "lightning"] and finished[0].payload.hit_move_ids == ["woven:17"],
		"one native victory, only the confirmed shot credited")
	check(net == 7 - paid and is_equal_approx(session.state.actor.xp - xp, 7.0 * 2.4) \
		and not session.state.combat.drops.any(func(p): return p.kind == "gold"), "X pays pending combat gold and XP")
	check(after.serial == before.serial + 1 and paid == cost and after.due == 0 and after.slots.is_empty() \
		and after.missed.is_empty() and after.dormant.is_empty(), "one fully paid meal, no outstanding slot debt")
	if not _ok(session.save(), "save live finish") or not _ok(session.resume(id), "resume live finish"):
		return
	check(_feeding_balance(session.state.actor) == after, "A5 restores the settled feeding balance")
	_deny(session.dispatch("A4", "finish", {"outcome": "won"}), "already_claimed", "A5 reload cannot repay")
	_deny(session.dispatch("A4", "start", {"site": "D4", "region_id": "stone_forest", "encounter_id": id + ":2",
		"provoked": true}), "already_claimed", "same physical nest cannot pay another attempt")
	check(session.state.journal.events.has(event_id) and session.state.combat.cleared_nests == {"D4:M": opening.encounter_id} \
		and _feeding_balance(session.state.actor) == after and session.state.actor.gold == before.gold + 7 - paid \
		and is_equal_approx(session.state.actor.xp - xp, 7.0 * 2.4),
		"journal, actor and nest ledger agree after closing and loading")
