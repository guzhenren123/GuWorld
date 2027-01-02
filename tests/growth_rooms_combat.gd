extends SceneTree

# R4 controlled rule tests. All timed frames run the actual ArenaSim, with
# automatic fire held. Damage injections use its native kill/drop callbacks.
const F = preload("res://tests/growth_rooms_fixtures.gd")
const Ports = preload("res://rules/growth/integration/ports.gd")
const A4 = preload("res://rules/growth/combat/port.gd")
const Adapter = A4.Adapter
const Route = preload("res://rules/growth/rooms/route.gd")
const Spawn = A4.RoomSpawn
const Field = A4.Field
const Gates = Field.Gates
const Dungeon = preload("res://rules/dungeon/dungeon_state.gd")
const Session = preload("res://rules/growth/integration/session.gd")
const COLD_FILE := "user://r4-controlled.var"
const ARENAS := ["qingmao", "stone_forest"]
const LEVELS := ["easy", "standard", "hard", "inferno"]
const BOSS_HP := [462.4, 680.0, 816.0, 965.6]
const ESCORTS := [4, 5, 6, 6]
const ROUTES := {
	0: ["gu", "mine", "gu", "shop", "elite", "relic", "forge", "elite", "event", "boss"],
	17: ["gu", "relic", "event", "shop", "elite", "mine", "forge", "elite", "gu", "boss"],
}
const DT := 1.0 / 60.0
const ARRIVALS := [32, 63, 94, 125, 156, 188]

var defs := F.Catalog.new()
var ports := Ports.new()
var checks := 0
var failures := 0
var command := 0
var worlds := {}
var coverage := {}


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)
	return ok


func _call(s: Dictionary, op: String, args: Dictionary) -> Dictionary:
	command += 1
	return ports.invoke("A4", op, s, args, "r4:%d" % command)


func _apply(s: Dictionary, op: String, args: Dictionary) -> Dictionary:
	var reply := _call(s, op, args)
	if not reply.ok or reply.patch.keys() != ["combat"]:
		check(false, "%s %s failed: %s" % [s.rooms.picked, op, reply.code])
		return {}
	s.combat = reply.patch.combat
	Ports.freeze(s.combat)
	return reply


func _denied(reply: Dictionary, label: String) -> void:
	check(not reply.ok and reply.events.is_empty() and reply.patch.is_empty() and not reply.value.has("collected"), label)


func _sample(stage: String) -> Dictionary:
	var fixture := F.sample(stage, defs)
	var s: Dictionary = fixture.save.duplicate(true)
	s.world = fixture.world
	s.actor = F.actor_copy(defs, fixture.actor)
	return s


# Input at the internal A4.start boundary, after RM selection and crossing.
func _at_entry(id: String, attempt: int, difficulty: String) -> Dictionary:
	var s := _sample("well" if id == F.FIRST else ("fork" if attempt == 1 else "camp"))
	if difficulty != "standard":
		s.actor = F.Run.new(defs, F.TEMPLATE.char_id, F.TEMPLATE.weapon_id, "qingmao", 0, difficulty)
		s.actor.game_mode = "growth"
		s.actor.awakening_pending = false
		s.journal.hp = s.actor.compute_stats().max_hp
	var room: Dictionary = s.world.rooms[id]
	s.nav.pos = F.center(room.inside)
	s.rooms.picked = id
	s.rooms.attempts[id] = attempt
	s.rooms.revision += 1
	Ports.freeze(s.rooms)
	Ports.freeze(s.combat)
	return s


func _start_args(s: Dictionary) -> Dictionary:
	var id: String = s.rooms.picked
	var room: Dictionary = s.world.rooms[id]
	var quota := Route.quota(room, s.actor.difficulty_id)
	var encounter := "%s:%s:%d" % [F.ROLE, id, s.rooms.attempts[id]]
	return {"room_id": id, "nest_id": id, "encounter_id": encounter, "site": room.site,
		"region_id": room.arena_id, "boss": quota.has_boss, "quota": quota}


func _invalid_start() -> void:
	var s := _at_entry(F.FIRST, 1, "standard")
	var args := _start_args(s)
	var before: Dictionary = s.actor.snapshot()
	for fault in [{"room_id": F.RELIC}, {"nest_id": "D4:M"}, {"encounter_id": "x0:c1.r01.a:2"},
			{"site": "D4"}, {"region_id": "stone_forest"}, {"boss": true},
			{"quota": Route.quota(s.world.rooms[F.MINE], "standard")}]:
		_denied(_call(s, "start", args.merged(fault, true)), "wrong start " + str(fault.keys()))
	s.nav.pos = F.center(s.world.rooms[F.FIRST].outside)
	_denied(_call(s, "start", args), "must cross before starting")
	s.nav.pos = F.center(s.world.rooms[F.FIRST].inside)
	s.world = s.world.duplicate(true)
	s.world.rooms[F.FIRST].spawn_cells.resize(3)
	_denied(_call(s, "start", args), "partial opening rolls back")
	check(s.combat.status == "idle" and s.actor.snapshot() == before, "rejected openings leave the input unchanged")


func _open(id := F.FIRST, attempt := 1, difficulty := "standard") -> Dictionary:
	var s := _at_entry(id, attempt, difficulty)
	var room: Dictionary = s.world.rooms[id]
	var args := _start_args(s)
	var encounter: String = args.encounter_id
	var before: Dictionary = s.actor.snapshot()
	var reply := _apply(s, "start", args)
	if reply.is_empty():
		return {}
	var c: Dictionary = s.combat
	check(c.status == "active" and c.site == "D3" and c.band == 3 and c.region_id == "qingmao"
		and c.nest_id == id and c.room_id == id and c.encounter_id == encounter and c.wave == 1, encounter + " identity")
	var total := 14 if difficulty == "inferno" else (10 if id == F.FIRST else 11)
	check(c.entities.size() == 4 and c.next_uid == 5 and c.spawn.cursor == 4 and c.spawn.acc == 0.0
		and c.spawn.clock == 0.0 and c.spawn.left == total - 4 and c.spawn.interval == 0.52
		and c.spawn.max_alive == 12 and c.spawn.elites_left == 0 and not c.spawn.boss_pending
		and not c.spawn.boss_spawned and not c.spawn.boss_defeated, encounter + " opening quota")
	check(c.checkpoint.opening.spawn == c.spawn and c.checkpoint.opening.entities == c.entities
		and c.checkpoint.checkpoint_id == reply.value.checkpoint_id, encounter + " opening queue and warnings")
	check(s.actor.snapshot() == before and reply.events.is_empty(), encounter + " leaves actor and run RNG alone")
	for i in 4:
		var e: Dictionary = c.entities[i]
		check(e.uid == i + 1 and e.spawn_index == i and e.spawn_t == 0.45 and e.attack_cd > 0.0
			and e.home == F.center(room.spawn_cells[i]) and e.pos == e.home, encounter + " initial slot %d" % i)
	return s


func _frame(s: Dictionary, effect := Callable(), advance := true) -> Dictionary:
	var sim := Adapter.restore(s.actor, s.combat, s.nav.pos)
	if sim == null or not sim.external_spawner:
		check(false, "restore native arena")
		return {}
	sim.hold_gu_fire = true
	sim.visual_fx_enabled = false
	var frame := Adapter.new()
	frame.begin(sim, s, ports.services(s))
	frame.move_player = func(_from, to): return to
	if advance:
		sim.step(DT, Vector2.ZERO, false, Vector2.ZERO)
	if effect.is_valid():
		effect.call(sim)
	frame.end(sim)
	s.journal.hp = sim.hp
	return _apply(s, "step", {"dt": DT, "actions": frame})


func _reinforce(s: Dictionary) -> Dictionary:
	return _apply(s, "reinforce", {"dt": DT})


func _ledger(s: Dictionary, defeated: int, step: int) -> void:
	var c: Dictionary = s.combat
	var alive: int = c.entities.size()
	check(defeated + alive + c.spawn.left == 10 and c.spawn.cursor == defeated + alive
		and Adapter.valid_records(c), "step=%d defeated=%d alive=%d left=%d" % [step, defeated, alive, c.spawn.left])
	print("R4 step=%d defeated=%d alive=%d left=%d acc=%.9f next_uid=%d" %
		[step, defeated, alive, c.spawn.left, c.spawn.acc, c.next_uid])


func _cadence() -> void:
	var s := _open()
	if s.is_empty():
		return
	var opening: Dictionary = s.combat
	var arrivals := []
	_ledger(s, 0, 0)
	for i in range(1, 189):
		var previous: int = s.combat.entities.size()
		if _frame(s).is_empty():
			return
		var applied: Dictionary = s.combat
		var reply := _reinforce(s)
		if reply.is_empty():
			return
		var c: Dictionary = s.combat
		check(applied.entities.size() == previous and absf(c.elapsed - i * DT) < 1.0e-9
			and reply.value.remaining == 10 and not A4.can_win(s), "native clock and original survivors at %d" % i)
		if c.entities.size() != previous:
			arrivals.append(i)
			var e: Dictionary = c.entities.back()
			check(reply.value.spawned == 1 and e.uid == applied.next_uid and c.next_uid == e.uid + 1
				and e.spawn_index == previous and e.spawn_t == 0.45 and e.attack_cd > 0.0, "new warning at %d" % i)
			check(absf(c.spawn.acc - (i * DT - arrivals.size() * 0.52)) < 1.0e-9, "interval remainder at %d" % i)
			_ledger(s, 0, i)
	check(arrivals == ARRIVALS and s.combat.entities.size() == 10 and s.combat.spawn.left == 0,
		"expected %s actual %s" % [ARRIVALS, arrivals])
	check(opening.entities.size() == 4 and opening.spawn.left == 6 and opening.spawn.acc == 0.0
		and s.combat.checkpoint.opening.spawn == opening.spawn, "immutable opener")
	print("R4 arrivals=", arrivals, " elapsed=", s.combat.elapsed)
	_last_enemy(s)


func _last_enemy(s: Dictionary) -> void:
	var hit := func(sim):
		for e in sim.enemies.slice(1):
			sim._damage_enemy(e, 500.0, false, false, "moon")
	if _frame(s, hit).is_empty() or _reinforce(s).is_empty():
		return
	if not check(s.combat.entities.size() == 1 and not A4.can_win(s), "one survivor prevents victory"):
		return
	_ledger(s, 9, 189)
	var last_hit := func(sim):
		sim._fire_enemy_volley(sim.enemies[0], "ring", Vector2.LEFT)
		sim._damage_enemy(sim.enemies[0], 500.0, false, false, "moon")
	var lethal := s.duplicate(true)
	lethal.actor = F.actor_copy(defs, s.actor.snapshot())
	var mutual := func(sim):
		last_hit.call(sim)
		sim._hurt_player(100000, Vector2.ZERO, false)
	if _frame(lethal, mutual).is_empty():
		return
	check(lethal.combat.entities.is_empty() and lethal.journal.hp <= 0 and not A4.can_win(lethal), "same-frame mutual kill")
	_denied(_call(lethal, "reinforce", {"dt": DT}), "dead player cannot advance spawner")
	_denied(_call(lethal, "finish", {"outcome": "won"}), "death precedes clear")
	if _frame(s, last_hit).is_empty() or _reinforce(s).is_empty():
		return
	_ledger(s, 10, 190)
	check(A4.can_win(s) and not s.combat.projectiles.is_empty(), "surviving final kill, shots still to clear")
	for pending in [{"ambush": {"state": "scheduled"}}, {"wild_gu": {"fleeing": [{}]}}]:
		var held := s.duplicate(true)
		held.combat.arena.event_state.merge(pending, true)
		check(not A4.can_win(held), "pending event %s" % pending.keys()[0])
		_denied(_call(held, "finish", {"outcome": "won"}), "same predicate for finish")
	var stale := s.duplicate(true)
	stale.rooms.attempts[F.FIRST] += 1
	check(not A4.can_win(stale), "old attempt cannot finish a retry")
	stale = s.duplicate(true)
	stale.nav.pos = F.center(stale.world.rooms[F.RELIC].inside)
	check(not A4.can_win(stale), "different room on the same band")
	_invalid_clear(s)
	var won := _apply(s, "finish", {"outcome": "won"})
	if won.is_empty():
		return
	var c: Dictionary = s.combat
	check(c.status == "won" and not A4.can_win(s) and won.events.size() == 1
		and won.events[0].id == c.encounter_id + ":won" and c.cleared_nests[F.FIRST] == c.encounter_id
		and c.projectiles.is_empty() and c.shockwaves.is_empty() and c.arena.is_empty(), "one clear and no stray shots")
	var sources: Array = won.value.ground.map(func(drop): return drop.spawn_index)
	sources.sort()
	check(sources == range(10), "one native gold drop per stable spawn index")
	_denied(_call(s, "finish", {"outcome": "won"}), "new command cannot settle again")
	print("R4 finish=", won.events[0].id, " receipts=", won.events.size(), " gold_sources=", sources)


func _invalid_clear(s: Dictionary) -> void:
	for fault in [{"boss_pending": true}, {"boss_spawned": true}, {"boss_defeated": true}, {"clock": 0.0},
			{"acc": s.combat.elapsed + DT}, {"cursor": 9}, {"rng_state": null}]:
		var damaged := s.duplicate(true)
		damaged.combat.spawn.merge(fault, true)
		check(not A4.can_win(damaged), "invalid queue " + str(fault.keys()))
		_denied(_call(damaged, "finish", {"outcome": "won"}), "invalid queue must not produce a receipt")
	for events in [null, {"ambush": []}, {"wild_gu": {"fleeing": 0}}]:
		var damaged := s.duplicate(true)
		damaged.combat.arena.event_state = events
		check(not A4.can_win(damaged), "invalid pending event data")
	var duplicate := s.duplicate(true)
	var c: Dictionary = duplicate.combat
	var extra: Dictionary = c.drops[0].duplicate(true)
	extra.uid = c.next_uid
	extra.id = Adapter.object_id(c.encounter_id, c.next_uid)
	c.next_uid += 1
	c.drops.append(extra)
	check(not A4.can_win(duplicate), "new UID cannot duplicate a kill drop")
	_denied(_call(duplicate, "finish", {"outcome": "won"}), "duplicate source cannot settle")


func _gap() -> void:
	var s := _open()
	if s.is_empty():
		return
	var gold: int = s.actor.gold
	# Shock can interrupt an enemy while spawn_t is still positive.
	while not s.combat.entities.is_empty():
		var ids: Array = s.combat.entities.map(func(e): return e.id)
		var hit := _apply(s, "hit", {"entity_ids": ids, "kind": "shock"})
		if hit.is_empty() or not check(hit.events.is_empty() and s.combat.spawn.acc == 0.0, "shock without time"):
			return
		if s.combat.hit_commands.size() > 10:
			check(false, "shock did not remove the opening")
			return
	_ledger(s, 4, 0)
	var killed: Array = s.combat.drops.map(func(drop): return drop.spawn_index)
	killed.sort()
	check(killed == range(4) and s.combat.drops.all(func(drop): return drop.drop_index == 0),
		"shock drops retain the four warning enemies' source indices")
	var gate: Dictionary = s.world.rooms[F.FIRST].gate
	var surface := ports.invoke("A2", "query", s, {"cell": gate}, "")
	check(not A4.can_win(F.sample("gap", defs)) and not A4.can_win(s) and s.combat.status == "active"
		and s.rooms.picked == F.FIRST and s.rooms.trail.is_empty() and surface.ok and not surface.value.walkable
		and s.actor.gold == gold and not s.journal.has("settlement") and s.combat.cleared_nests.is_empty(),
		"empty gap: no reward, locked gate, no trail")
	_denied(_call(s, "finish", {"outcome": "won"}), "empty room with six pending")
	if _reinforce(s).is_empty() or _frame(s).is_empty():
		return
	for i in 2:
		if _frame(s, Callable(), false).is_empty() or _reinforce(s).is_empty():
			return
	check(s.combat.spawn.acc == DT and s.combat.elapsed == DT, "entry and two extra frames credit only one step")
	for i in range(2, 33):
		if _frame(s).is_empty() or _reinforce(s).is_empty():
			return
	check(s.combat.entities.size() == 1 and s.combat.spawn.left == 5 and s.combat.entities[0].spawn_index == 4,
		"real step restarts the empty field")
	_ledger(s, 4, 32)


func _occupied_and_uids() -> void:
	var s := _open()
	if s.is_empty():
		return
	for i in 31:
		if _frame(s).is_empty() or _reinforce(s).is_empty():
			return
	var before: Dictionary = s.combat
	var lethal := s.duplicate(true)
	lethal.actor = F.actor_copy(defs, s.actor.snapshot())
	if _frame(lethal, func(sim): sim._hurt_player(100000, Vector2.ZERO, false)).is_empty():
		return
	check(lethal.journal.hp <= 0 and lethal.combat.elapsed >= 0.52 and lethal.combat.spawn == before.spawn,
		"death on a due step leaves the full queue unspent")
	_denied(_call(lethal, "reinforce", {"dt": DT}), "death preempts a due reinforcement")
	var effect := func(sim):
		sim._fire_single_proj(sim.player_pos, Vector2.LEFT, 700, 8.0, 650, 0, Color.WHITE, "moon")
		sim._damage_enemy(sim.enemies[0], 500.0, false, false, "moon")
	if _frame(s, effect).is_empty():
		return
	var post: Dictionary = s.combat
	check(post.projectiles.back().uid == before.next_uid and post.drops[0].uid == before.next_uid + 1
		and post.drops[0].spawn_index == 0 and post.next_uid == before.next_uid + 1 + post.drops.size(),
		"native shot and kill drops share the allocator")
	var blocked := s.duplicate()
	blocked.world = s.world.duplicate(true)
	var cell := A4.Field.new(s, {}).cell_at(post.entities[1].pos)
	blocked.world.rooms[F.FIRST].spawn_cells = [cell]
	Ports.freeze(blocked.world)
	if _reinforce(blocked).is_empty():
		return
	var held: Dictionary = blocked.combat
	check(held.entities == post.entities and held.next_uid == post.next_uid and held.spawn.left == 6
		and held.spawn.cursor == 4 and held.spawn.acc >= 0.52 and held.spawn.rng_state == post.spawn.rng_state,
		"only candidate occupied: interval, UID, quota and roster retained")
	_ledger(blocked, 1, 32)
	var near := s.duplicate(true)
	var cells: Array = s.world.rooms[F.FIRST].spawn_cells
	near.nav.pos = F.center(cells[4])
	if _reinforce(near).is_empty():
		return
	check(near.combat.entities.back().home == F.center(cells[0]), "avoid the player, use the next free point")
	if _reinforce(s).is_empty():
		return
	var arrival: Dictionary = s.combat.entities.back()
	check(arrival.uid == post.next_uid and arrival.spawn_index == 4 and s.combat.next_uid == post.next_uid + 1,
		"reinforce after native apply on the same frame")
	blocked.world = s.world
	if _frame(blocked).is_empty() or _reinforce(blocked).is_empty():
		return
	check(blocked.combat.entities.back() == arrival and blocked.combat.spawn.rng_state == s.combat.spawn.rng_state,
		"released point receives the same delayed spawn")
	_ledger(blocked, 1, 33)


func _capacity() -> void:
	# An ordinary second room on inferno has 14 regulars and 12 places.
	var s := _open(F.MINE, 1, "inferno")
	if s.is_empty():
		return
	for i in 360:
		if _frame(s).is_empty() or _reinforce(s).is_empty():
			return
		if s.combat.spawn.acc >= 0.52 and s.combat.entities.size() == 12:
			break
	var full: Dictionary = s.combat
	if not check(full.entities.size() == 12 and full.spawn.left == 2 and full.spawn.acc >= 0.52,
			"full arena holds the two pending enemies"):
		return
	if _frame(s).is_empty() or _reinforce(s).is_empty():
		return
	check(s.combat.spawn.rng_state == full.spawn.rng_state and s.combat.spawn.cursor == 12
		and s.combat.spawn.left == 2 and s.combat.entities.size() == 12, "capacity consumes no roster rolls")
	print("R4 mine inferno full=", full.entities.size(), " left=", full.spawn.left, " acc=", full.spawn.acc)


func _identity_and_fork() -> void:
	var mine := _open(F.MINE)
	var retry := _open(F.MINE, 2)
	var relic := _open(F.RELIC)
	if mine.is_empty() or retry.is_empty() or relic.is_empty():
		return
	check(mine.combat.spawn == retry.combat.spawn and mine.combat.entities.map(func(e): return e.name)
		== retry.combat.entities.map(func(e): return e.name), "attempt-independent mine roster")
	_denied(_call(retry, "reinforce", {"dt": DT, "encounter_id": mine.combat.encounter_id}), "old attempt")
	_denied(_call(relic, "step", {"dt": DT, "actions": []}), "v2 requires native frame")
	_denied(_call(relic, "reinforce", {"dt": DT, "entities": mine.combat.entities}), "no submitted enemies")
	var sim := Adapter.restore(mine.actor, mine.combat, mine.nav.pos)
	var frame := Adapter.new()
	frame.begin(sim, mine, ports.services(mine))
	sim.enemies.append(sim.enemies[0].duplicate(true))
	frame.end(sim)
	_denied(_call(mine, "step", {"dt": DT, "actions": frame}), "native frame cannot introduce an enemy")
	print("R4 fork=", relic.combat.encounter_id, " ", mine.combat.encounter_id, " retry=", retry.combat.encounter_id)


# Two hazard callbacks inside one actual Tick on an independent fixture.
func _contacts(session_script) -> void:
	var session = session_script.new(defs, "")
	session.state = _sample("opening")
	var opening: Dictionary = session.state
	var tx: Dictionary = session._begin(opening, "r4:contact")
	var tick: Dictionary = session_script.Tick.advance(session, tx, Vector2.ZERO, {}, false, false, false)
	if not check(tick.ok, "live main frame"):
		return
	for i in 2:
		var shock: Dictionary = session._apply(tx, "A4", "hit", {"kind": "shock", "entity_ids": [F.ROLE]})
		if not check(shock.ok and shock.events.size() == 1, "two routed shocks"):
			return
	if not check(session._commit(tx, tick.value).ok and session.state.journal.hp < opening.journal.hp
			and session.state.combat.elapsed == DT and session.state.combat.spawn.acc == DT,
			"hazard and hurt frames do not double-count"):
		return
	check(session.step().ok and session.state.combat.elapsed == DT and session.state.combat.spawn.acc == DT,
		"hitstop freezes both clocks")


func _walk(session, cell: Dictionary) -> bool:
	var destination := A4.Field.xy(F.center(cell))
	var stride: float = session.state.actor.compute_stats().move_speed * DT
	for i in 400:
		var delta := destination - A4.Field.xy(session.state.nav.pos)
		if delta.length() < 0.01:
			return true
		if not session.step(delta / stride).ok:
			break
	return check(false, "live walk to " + str(cell))


# From the door onward use just RM.enter and Session.step in this slot.
func _live() -> void:
	var session_script = load("res://rules/growth/integration/session.gd")
	_contacts(session_script)
	var root := "user://growth/r4-%d-%d/" % [OS.get_process_id(), Time.get_ticks_usec()]
	var session = session_script.new(defs, root)
	var saved: Dictionary = session._storage("create", F.ROLE, {"snapshot": F.sample("outside", defs).save})
	var request: Dictionary = F.requests().first
	if not check(saved.ok and session.resume(F.ROLE).ok and session.dispatch(
			request.target, request.op, request.args, request.command_id).ok, "live entry from X0 outside"):
		return
	var victories := 0
	# Keep moving around the open D3 floor with the normal auto-aim.
	var middle := Vector2(448, 832)
	for i in 1800:
		var origin := A4.Field.xy(session.state.nav.pos)
		var target := middle + Vector2.from_angle((origin - middle).angle() + 0.18) * 268.0
		var reply: Dictionary = session.step(origin.direction_to(target))
		if not reply.ok:
			check(false, "live frame %d: %s" % [i, reply.code])
			return
		if i % 300 == 0:
			var c: Dictionary = session.state.combat
			print("R4 live frame=", i, " hp=", session.state.journal.hp, " alive=", c.entities.size(), " left=", c.spawn.left)
		for event in reply.events:
			if event.type == "encounter.finished" and event.payload.outcome == "won":
				victories += 1
		if session.state.combat.status != "active":
			break
	var s: Dictionary = session.state
	print("R4 live tick=", s.meta.tick, " hp=", s.journal.hp, " status=", s.combat.status,
		" victories=", victories, " save=", ProjectSettings.globalize_path(root))
	if not check(victories == 1 and s.combat.status == "won" and s.rooms.trail == [F.FIRST]
			and not s.journal.settlement.has("clear_gold") and s.journal.settlement.xp >= 50, "victory after ten kills"):
		return
	check(range(10).all(func(i): return s.journal.picked_sources.has("%s:%d:0" % [F.FIRST, i]) \
		!= s.journal.ground.has("%s:%d:0" % [F.FIRST, i])), "carried or left on ground for all ten sources")
	var surface: Dictionary = session.dispatch("A2", "query", {"cell": s.world.rooms[F.FIRST].gate})
	check(surface.ok and surface.value.walkable and s.combat.projectiles.is_empty(), "physical gate opens on victory")
	var gold: int = s.actor.gold
	var next: Dictionary = session.step()
	check(next.ok and next.events.is_empty() and session.state.actor.gold == gold and session.state.rooms == s.rooms,
		"following frame cannot grant a second payout")
	for point in [s.world.rooms[F.FIRST].inside, s.world.rooms[F.FIRST].outside, s.world.rooms[F.MINE].outside]:
		if not _walk(session, point):
			return
	request = F.requests().mine
	var entered: Dictionary = session.dispatch(request.target, request.op, request.args, request.command_id)
	var mine: Dictionary = session.state.combat
	if not check(entered.ok and mine.room_id == F.MINE and mine.entities.size() == 4 and mine.spawn.left == 7
			and mine.elapsed == 0.0 and mine.drops.is_empty() and mine.next_uid == 5, "fresh second room via RM"):
		return
	print("R4 live second=", mine.encounter_id, " alive=", mine.entities.size(), " left=", mine.spawn.left)
	for i in 60:
		var reply: Dictionary = session.step()
		if not reply.ok:
			check(false, "second room frame %d: %s" % [i, reply.code])
			return
		var c: Dictionary = session.state.combat
		if c.spawn.left != 7:
			check(c.status == "active" and c.encounter_id == mine.encounter_id and c.spawn.left == 6
				and c.spawn.cursor == 5 and c.entities.back().spawn_index == 4 and c.entities.back().spawn_t == 0.45
				and c.elapsed >= 0.52 and c.elapsed < 0.52 + DT, "second room advances its own reinforcement clock")
			print("R4 live mine step=", i + 1, " elapsed=", c.elapsed, " alive=", c.entities.size(), " left=", c.spawn.left)
			return
	check(false, "missing second room reinforcement")


# B/C. Controlled entries place the fixture immediately before RM confirmation.
# Use the real route, A1 map, A2/A3 state, RM, A8, A4 and payout rules. This
# test bypasses inter-room travel and uses deterministic damage at the target.
func _world(seed_value: int, arena: String) -> Dictionary:
	var key := "%s:%d" % [arena, seed_value]
	if not worlds.has(key):
		var route := Route.build(defs, seed_value, arena)
		var built := F.A1.resolve("build", {}, {"seed": seed_value, "generator_version": 2,
			"start_arena_id": arena, "route": route})
		var w: Dictionary = built.value
		if not check(built.ok and w.get("groups", {}).size() == 10 and w.rooms.size() == route.size(),
				key + " complete A1 map: " + str(built.get("errors", []))):
			return {}
		Ports.freeze(w)
		worlds[key] = w
	return worlds[key]


func _chapter(seed_value: int, arena: String, difficulty: String) -> Dictionary:
	var w := _world(seed_value, arena)
	if w.is_empty():
		return {}
	var s := _sample("well")
	s.world = w
	s.meta.seed = seed_value
	s.meta.start_arena_id = arena
	s.difficulty_id = difficulty
	s.actor = F.Run.new(defs, F.TEMPLATE.char_id, F.TEMPLATE.weapon_id, arena, seed_value, difficulty)
	s.actor.game_mode = "growth"
	s.actor.awakening_pending = false
	s.journal.hp = s.actor.compute_stats().max_hp
	var mode := "west" if seed_value == 0 else "down"
	var water := ports.invoke("A3", "reflow" if mode == "west" else "set_gate", s,
		{"mode": mode, "cells": []}, "r4:water")
	if not check(water.ok and water.patch.water.gate == mode, "water " + mode):
		return {}
	s.water = water.patch.water
	Ports.freeze(s.water)
	return s


func _room(s: Dictionary, depth: int) -> Dictionary:
	var kind: String = ROUTES[s.meta.seed][depth - 1] + "_room"
	for id in s.world.groups[depth]:
		if s.world.rooms[id].room_type == kind:
			return s.world.rooms[id]
	check(false, "missing route choice %d %s" % [depth, kind])
	return {}


func _label(s: Dictionary, room: Dictionary) -> String:
	return "%d/%s/%s/%s:%d" % [s.meta.seed, room.arena_id, s.actor.difficulty_id,
		room.id, s.rooms.attempts.get(room.id, 1)]


func _entry(s: Dictionary, room: Dictionary, foot := {}) -> bool:
	var field := Field.new(s, {})
	var lock := Gates.has_lock(room)
	var pos := field.center(Gates.entry(room)) if foot.is_empty() else foot
	s.nav = s.nav.merged({"site": room.site, "pos": pos}, true)
	var reply := ports.invoke("RM", "enter", s, {"gate_id": room.gate_id, "expected_revision": s.rooms.revision},
		"r4:enter:" + room.id)
	if not check(reply.ok and reply.value.room_id == room.id, _label(s, room) + " RM.enter " + reply.code):
		return false
	s.rooms = reply.patch.rooms
	Ports.freeze(s.rooms)
	if lock:
		var moved := ports.invoke("A8", "move", s.merged({"gate_pass": room.gate_id}),
			{"to": field.center(room.inside), "radius": 12.0}, "r4:enter:" + room.id + ":move")
		if not check(moved.ok and not moved.value.hit and moved.patch.nav.pos == field.center(room.inside),
				_label(s, room) + " cross the lock " + moved.code):
			return false
		s.nav = moved.patch.nav
	s.actor.wave = Route.quota(room, s.actor.difficulty_id).wave
	s.actor.wave_kills = 0
	s.journal.room_gold = s.actor.gold
	s.journal.picked_gold = 0
	return true


func _begin_room(s: Dictionary, room: Dictionary) -> bool:
	var key := _label(s, room)
	var before: Dictionary = s.actor.snapshot().duplicate(true)
	var args := _start_args(s)
	var q: Dictionary = args.quota
	var reply := _apply(s, "start", args)
	if reply.is_empty():
		return false
	var c: Dictionary = s.combat
	var first := mini(4, q.total)
	if not check(c.entities.size() == first + int(q.has_boss) and c.spawn.left == q.total - first
			and c.spawn.cursor == first and c.next_uid == c.entities.size() + 1
			and c.spawn.elites_left == 0 and c.spawn.boss_spawned == q.has_boss
			and not c.spawn.boss_pending and not c.spawn.boss_defeated and c.spawn.acc == 0
			and c.checkpoint.opening.spawn == c.spawn and c.checkpoint.opening.entities == c.entities
			and s.actor.snapshot() == before and Spawn.valid_opening(s, c) and Adapter.valid_records(c), key + " opener"):
		return false
	check(c.entities.filter(func(e): return e.get("forced_elite", false)).size() == q.elites
		and (room.room_type != "elite_room" or q.elites == 2), key + " guaranteed quota")
	if q.has_boss:
		var level := LEVELS.find(c.difficulty_id)
		var boss: Dictionary = c.entities.back()
		var sim := Adapter.restore(s.actor, c, s.nav.pos)
		if not check(room.depth == 10 and Dungeon.new().boss_hp_for_chapter() == 680
				and q.total == ESCORTS[level] and q.elites == 0 and q.max_alive == 8 and q.spawn_interval == 1.8
				and is_equal_approx(q.boss_hp, BOSS_HP[level]) and c.spawn.boss and c.spawn.boss_hp == q.boss_hp
				and boss.is_boss and boss.hp == q.boss_hp and boss.max_hp == q.boss_hp
				and boss.spawn_index == first and boss.radius == 36 and Field.foot_radius(boss.radius) == 28
				and sim != null and sim.boss_spawned and sim.external_spawner, key + " scaled exactly once"):
			return false
		print("R4_BOSS ", key, " name=", boss.name, " hp=", boss.hp, " escorts=", q.total,
			" opening=", first, "+1 left=", c.spawn.left, " uid=", boss.uid, " index=", boss.spawn_index)
	return true


func _member(s: Dictionary, room: Dictionary, e: Dictionary, book: Dictionary) -> bool:
	var key := _label(s, room)
	var field := Field.new(s, ports.services(s))
	var cell := field.cell_at(e.pos)
	var catalog: Dictionary = defs.arenas_by_id[room.arena_id]
	var forced: bool = e.spawn_index < book.q.elites
	var name: String = e.name
	var level := LEVELS.find(s.actor.difficulty_id)
	var expected: float
	var kind: String
	if e.is_boss:
		expected = BOSS_HP[level]
		kind = "boss"
		check(book.q.has_boss and name == catalog.boss and e.boss_arena_id == room.arena_id
			and e.icon == catalog.boss_icon and e.attacks == catalog.boss_attacks and e.is_elite, key + " boss pool")
		book.boss += 1
	else:
		var index: int = catalog.enemies.find_custom(func(template): return template.name == name)
		if not check(index >= 0, key + " illegal member " + name):
			return false
		var template: Dictionary = catalog.enemies[index]
		kind = "elite" if forced else template.kind
		var promoted: bool = kind != "elite" and e.is_elite
		expected = template.hp * (1.0 + (book.q.wave - 1) * 0.14) * (1.6 if promoted else 1.0)
		expected *= [0.75, 1.0, 1.16, 1.32][level]
		check(e.icon == template.icon and e.get("forced_elite", false) == forced
			and (kind != "elite" or e.is_elite) and e.radius == (26 if e.is_elite else 20)
			and (not forced or name == ("狡电狈" if room.arena_id == "qingmao" else "石林守卫")),
			key + " ordinary / native / promoted / forced elite")
		book.elites += int(e.is_elite)
		coverage[room.arena_id + ":" + name] = true
	var feet := Field.foot_radius(e.radius)
	var side: float = s.world.layouts[room.layout].cell_size
	var path := ports.invoke("A2", "path", s, {"from": e.pos, "to": s.nav.pos, "radius": feet}, "")
	var stand := ports.invoke("A2", "sweep", s, {"from": e.pos, "to": e.pos, "radius": feet}, "")
	if not check(e.kind == kind and is_equal_approx(e.max_hp, expected) and e.hp == e.max_hp
			and e.spawn_t == 0.45 and e.attack_cd > 0 and e.pos == e.home
			and e.spawn_index == book.members.size() and not book.uids.has(e.uid)
			and Field.xy(e.pos).distance_to(Field.xy(s.nav.pos)) >= 4 * side
			and room.entry_cells.all(func(p): return Field.xy(e.pos).distance_to(Field.xy(field.center(p))) >= 4 * side)
			and s.combat.entities.all(func(other): return other.uid == e.uid \
				or Field.xy(e.pos).distance_to(Field.xy(other.pos)) >= e.radius + other.radius)
			and Gates.contains(room, cell) and cell in room.spawn_cells and stand.ok and not stand.value.hit
			and path.ok and not path.value.cells.is_empty(), key + " legal warning " + name):
		return false
	book.uids[e.uid] = true
	book.members.append(name + ("B" if e.is_boss else ("F" if forced else ("E" if e.is_elite else ""))))
	book.coins.append(8 if e.is_boss else (2 if e.is_elite else 1))
	return true


func _batch(s: Dictionary, room: Dictionary, book: Dictionary, tick: int) -> bool:
	var key := _label(s, room)
	var c: Dictionary = s.combat
	var q: Dictionary = book.q
	var n := Spawn.counts(c)
	var alive := 0
	var elites := 0
	var bosses := 0
	for e in c.entities:
		if e.is_boss:
			bosses += 1
		else:
			alive += 1
			elites += int(e.is_elite)
	var dead: int = book.kills.size() - book.boss_kills
	print("R4_BATCH ", key, " tick=", tick, " t=%.6f acc=%.9f" % [c.elapsed, c.spawn.acc],
		" regular=%d/%d/%d elite=%d/%d/%d boss=%d/%d/%d" % [dead, alive, c.spawn.left,
		book.elite_kills, elites, c.spawn.elites_left, book.boss_kills, bosses, int(c.spawn.boss_pending)],
		" next_uid=", c.next_uid, " remaining=", Spawn.remaining(c), " hp=", c.hp, " drops=", c.drops.size())
	return check(n.defeated == dead and n.alive == alive and dead + alive == c.spawn.cursor
		and dead + alive + c.spawn.left == q.total and n.elites_defeated == book.elite_kills
		and n.elites_alive == elites and book.elites == book.elite_kills + elites
		and book.elites >= q.elites and n.boss_defeated == book.boss_kills and n.boss_alive == bosses
		and book.boss_kills + bosses + int(c.spawn.boss_pending) == int(q.has_boss)
		and book.boss == int(q.has_boss) and c.entities.size() <= q.max_alive
		and Spawn.remaining(c) == q.total + int(q.has_boss) - book.kills.size()
		and Spawn.valid(s, c) and Adapter.valid_records(c), key + " batch at " + str(tick))


func _strike(sim, e: Dictionary) -> void:
	# A local controlled hit, so the fixture doesn't depend on line of sight
	# from the entrance. ArenaSim handles damage, kills, drops and hitstop.
	sim._damage_enemy(e, 5000.0, false, false, "moon", 0.0, 0.0, e.pos)


func _fight_room(s: Dictionary, room: Dictionary) -> Dictionary:
	var key := _label(s, room)
	var q := Route.quota(room, s.actor.difficulty_id)
	var book := {"q": q, "uids": {}, "members": [], "coins": [], "boss": 0, "elites": 0,
		"kills": {}, "boss_kills": 0, "elite_kills": 0}
	if not _begin_room(s, room):
		return {}
	for e in s.combat.entities:
		if not _member(s, room, e, book):
			return {}
	if not _batch(s, room, book, 0):
		return {}
	var boss_first: bool = s.meta.seed == 0
	var elapsed_ticks := 0
	for tick in range(1, 720):
		var before: Dictionary = s.combat
		var hit := func(sim):
			for e in sim.enemies.duplicate():
				if q.has_boss:
					if boss_first and not before.spawn.boss_defeated and not e.is_boss:
						continue
					if not boss_first and e.is_boss and (before.spawn.left > 0 or before.entities.size() > 1):
						continue
				_strike(sim, e)
		var stepped := _frame(s, hit)
		if stepped.is_empty():
			return {}
		var step: Dictionary = s.combat
		elapsed_ticks += int(step.elapsed > before.elapsed)
		for e in before.entities:
			if step.entities.any(func(other): return other.uid == e.uid):
				continue
			book.kills[e.uid] = true
			book.boss_kills += int(e.is_boss)
			book.elite_kills += int(e.is_elite and not e.is_boss)
		var rng: int = s.actor.rng.state
		var reply := _reinforce(s)
		if reply.is_empty():
			return {}
		var c: Dictionary = s.combat
		var due := mini(q.total, 4 + floori((elapsed_ticks * DT + 1.0e-9) / q.spawn_interval))
		var expected: int = due - before.spawn.cursor
		if not check(s.actor.rng.state == rng and c.spawn.cursor == due and reply.value.spawned == expected
				and reply.value.remaining == Spawn.remaining(c) and reply.value.alive == c.entities.size()
				and reply.value.counts == Spawn.counts(c) and c.next_uid == step.next_uid + expected
				and (expected > 0 or c.spawn.rng_state == before.spawn.rng_state)
				and absf(c.spawn.acc - (c.spawn.clock - (due - 4) * q.spawn_interval)) < 1.0e-8
				and A4.can_win(s) == (book.kills.size() == q.total + int(q.has_boss)),
				key + " independent interval/remaining/win frame=%d elapsed=%f" % [tick, c.elapsed]):
			return {}
		if expected > 0:
			if not check(c.entities.back().uid == step.next_uid, key + " post-frame uid") \
					or not _member(s, room, c.entities.back(), book):
				return {}
		if expected > 0 or before.entities.size() != step.entities.size():
			if not _batch(s, room, book, tick):
				return {}
		if not A4.can_win(s):
			if q.has_boss and tick == 1:
				check(c.spawn.boss_defeated == boss_first and c.entities.size() == (4 if boss_first else 1),
					key + " first kill order")
				_denied(_call(s, "finish", {"outcome": "won"}), key + " guarded boss clear")
			continue
		var won := _apply(s, "finish", {"outcome": "won"})
		if won.is_empty():
			return {}
		var gold := 0
		var sources := {}
		for drop in won.value.ground + s.combat.drops:
			var source := Vector2i(drop.spawn_index, drop.drop_index)
			check(not sources.has(source) and (drop.kind == "gold" and drop.drop_index == 0
				and drop.val == book.coins[drop.spawn_index] or drop.kind == "fruit" and drop.drop_index == 1
				and drop.val == 3), key + " source " + str(source))
			sources[source] = true
			if drop.kind == "gold":
				gold += drop.val
		for i in book.coins.size():
			check(sources.has(Vector2i(i, 0)) and (book.coins[i] == 1 or sources.has(Vector2i(i, 1))),
				key + " payout index " + str(i))
		check(won.events.size() == 1 and won.events[0].payload.boss == q.has_boss
			and won.events[0].id == c.encounter_id + ":won" and s.combat.resolved_ids[c.encounter_id] == "won"
			and s.combat.cleared_nests[room.id] == c.encounter_id and s.combat.arena.is_empty()
			and s.combat.projectiles.is_empty() and s.combat.shockwaves.is_empty(), key + " victory receipt")
		_denied(_call(s, "finish", {"outcome": "won"}), key + " cannot pay twice")
		print("R4_CLEAR ", key, " ", room.site, " ", room.room_type, " ", room.shape_id, " lock=", Gates.has_lock(room),
			" frame=", tick, " total=", q.total, " forced=", q.elites, " interval=", q.spawn_interval, " max=", q.max_alive,
			" hp=", c.hp, " gold=", gold, " fruit=", s.combat.drops.size(), " elites=", book.elites,
			" boss=", book.boss_kills, " members=", ",".join(book.members))
		return won
	check(false, key + " chapter combat timed out")
	return {}


func _settle(s: Dictionary, room: Dictionary, won: Dictionary) -> bool:
	var id: String = room.id
	var key := _label(s, room)
	var encounter: String = "%s:%s:%d" % [F.ROLE, id, s.rooms.attempts[id]]
	var ground := 0
	var upkeep := 0
	if not won.is_empty():
		var before: int = s.actor.gold
		for drop in won.value.ground:
			ground += drop.val
		s.actor.cult.gu_feed_due = s.actor.gu_upkeep_cost()
		if s.actor.cult.gu_feed_due == 0 or s.actor.settle_gu_upkeep():
			F.Run.FEEDING.bump_battle_serial(s.actor.cult)
		else:
			F.Run.FEEDING.on_upkeep_unpaid(s.actor)
		upkeep = before - s.actor.gold
	var reward := F.Rewards.settle(s.actor, {"room": room, "encounter_id": encounter, "trail": s.rooms.trail,
		"hp": s.journal.hp, "gold_before": s.journal.room_gold, "picked_gold": 0,
		"upkeep": upkeep})
	var done := ports.invoke("RM", "settle", s, {"room_id": id, "encounter_id": encounter,
		"expected_revision": s.rooms.revision}, "r4:done:" + id)
	if not check(reward.ok and done.ok and done.patch.rooms.trail.size() == room.depth
			and done.patch.rooms.trail.back() == id and done.patch.rooms.picked.is_empty()
			and not reward.value.settlement.has("clear_gold") and reward.value.settlement.net_gold == -upkeep,
			key + " R5 + RM settlement " + reward.code + "/" + done.code):
		return false
	s.rooms = done.patch.rooms
	s.journal.hp = reward.value.hp
	print("R4_SETTLE ", key, " depth=", room.depth, " ground=", ground, " upkeep=", upkeep,
		" net=", reward.value.settlement.net_gold,
		" balance=", s.actor.gold, " hp=", s.journal.hp)
	if room.depth == 10:
		if not check(done.value.get("chapter_complete") == true and Gates.candidates(s).is_empty()
				and ground >= 8 and s.actor.gold == s.journal.room_gold - upkeep, key + " 10/10"):
			return false
		print("R4_TERMINAL ", key, " trail=", s.rooms.trail, " ground=", ground, " upkeep=", upkeep,
			" gold=", s.actor.gold, " hp=", s.journal.hp)
	return true


func _matrix() -> bool:
	var totals := {"chapters": 0, "combat": 0, "safe": 0, "elite": 0, "boss": 0}
	for seed_value in [0, 17]:
		for arena in ARENAS:
			var route := Route.build(defs, seed_value, arena)
			for difficulty in LEVELS:
				var s := _chapter(seed_value, arena, difficulty)
				if s.is_empty():
					return false
				for depth in range(1, 11):
					var room := _room(s, depth)
					if room.is_empty() or not _entry(s, room):
						return false
					var won := {}
					if room.room_type in Dungeon.SAFE_POOL:
						var before: Dictionary = s.combat
						_denied(_call(s, "start", _start_args(s)), "safe rooms cannot launch A4")
						check(Route.quota(room, difficulty).total == 0 and s.combat == before
							and s.combat.status != "active", "safe room: no queue and no encounter")
						print("R4_SAFE ", _label(s, room), " ", room.site, " ", room.room_type,
							" lock=", Gates.has_lock(room), " enemies=0 hp=", s.journal.hp)
						totals.safe += 1
					else:
						won = _fight_room(s, room)
						if won.is_empty():
							return false
						totals.combat += 1
						totals.elite += int(room.room_type == "elite_room")
						totals.boss += int(room.room_type == "boss_room")
					if not _settle(s, room, won):
						return false
				check(Route.build(defs, seed_value, arena) == route, "no combat RNG leaks into route")
				totals.chapters += 1
	for arena in ARENAS:
		for template in defs.arenas_by_id[arena].enemies:
			check(coverage.has(arena + ":" + template.name), "saw " + template.name)
	print("R4_MATRIX ", totals, " pools=", coverage.keys())
	return totals == {"chapters": 16, "combat": 112, "safe": 48, "elite": 32, "boss": 16}


# Targeted interruptions. The prefix is controlled history, not a claim
# about travel or earnings. RM owns the actual entry; X captures both halves
# of the opener. RunState, A4 and its clock are real from that point on.
func _prefix(depth: int, arena: String, seed_value := 0) -> Dictionary:
	var s := _chapter(seed_value, arena, "hard")
	if s.is_empty():
		return {}
	for i in range(1, depth):
		var room := _room(s, i)
		if room.is_empty():
			return {}
		var id: String = room.id
		var encounter := "%s:%s:1" % [F.ROLE, id]
		s.rooms.trail.append(id)
		s.rooms.attempts[id] = 1
		s.rooms.revision += 2
		s.journal.commands["prefix:" + id] = true
		var offer := F.Rewards.preview(room, s.difficulty_id)
		s.journal.settlement = offer.merged({"room_id": id, "encounter_id": encounter, "room_type": room.room_type,
			"difficulty_id": s.difficulty_id, "picked_gold": 0, "upkeep": 0, "economy": 2,
			"net_gold": 0, "net_mortal": 0, "net_spirit": 0, "xp": 0, "gold_before": s.actor.gold})
		# A safe stop advances RM without replacing the
		# previous A4 result or issuing an encounter.finished event.
		if offer.safe:
			continue
		s.journal.events[encounter + ":won"] = true
		s.combat.resolved_ids[encounter] = "won"
		s.combat.cleared_nests[id] = encounter
		s.combat.merge({"status": "won", "room_id": id, "nest_id": id, "encounter_id": encounter}, true)
	return s


func _target(depth: int, arena: String) -> Dictionary:
	var s := _prefix(depth, arena)
	if s.is_empty():
		return {}
	var room := _room(s, depth)
	if room.is_empty() or not _entry(s, room):
		return {}
	return _session_start(s, room)


func _session_start(s: Dictionary, room: Dictionary) -> Dictionary:
	var session := Session.new(defs, "")
	var tx := session._begin(s, "r4:start:" + room.id)
	var opened := session._apply(tx, "A4", "start", _start_args(s))
	if not check(opened.ok and Spawn.valid_opening(tx.next, tx.next.combat)
			and session._valid_battle(tx.next), "controlled X opener " + room.id + ": " + opened.code):
		return {}
	tx.next.journal.commands[tx.id] = true
	tx.next.journal.serial = tx.next.rooms.revision
	return tx.next


# The full fights above choose one branch per depth. Check every other
# candidate too, including combat on open terrain and gated safe areas.
func _choices() -> bool:
	var counts := {"open_combat": 0, "locked_combat": 0, "open_safe": 0, "locked_safe": 0}
	var total := 0
	for seed_value in [0, 17]:
		for arena in ARENAS:
			var choices := Route.build(defs, seed_value, arena)
			for choice in choices:
				var s := _prefix(choice.depth, arena, seed_value)
				if s.is_empty():
					return false
				var room: Dictionary = s.world.rooms[choice.id]
				if not _entry(s, room):
					return false
				var key := "locked_" if Gates.has_lock(room) else "open_"
				if room.room_type in Dungeon.SAFE_POOL:
					_denied(_call(s, "start", _start_args(s)), "no encounter in " + _label(s, room))
					counts[key + "safe"] += 1
				else:
					if not _begin_room(s, room):
						return false
					counts[key + "combat"] += 1
				total += 1
	print("R4_CHOICES hard openings=", total, " by_type=", counts)
	return total > 40 and counts.values().all(func(n): return n > 0)


# Stop strictly between two arrivals. r05 has no living enemy, r08 keeps a
# guaranteed elite and r10 keeps its half-health boss in the second phase.
func _to_gap(s: Dictionary) -> bool:
	var depth: int = s.rooms.trail.size() + 1
	var names := []
	for tick in 180:
		var before: Dictionary = s.combat
		var effect := func(sim):
			for e in sim.enemies.duplicate():
				if e.is_boss:
					if before.spawn.cursor == 5 and e.hp == e.max_hp:
						sim._damage_enemy(e, e.max_hp / 2.0, false, false, "moon", 0.0, 0.0, e.pos)
				elif depth != 8 or e.spawn_index != 0:
					_strike(sim, e)
		if _frame(s, effect).is_empty():
			return false
		var uid: int = s.combat.next_uid
		var step := _reinforce(s)
		if step.is_empty():
			return false
		var c: Dictionary = s.combat
		if step.value.spawned:
			names.append(c.entities.back().name)
			check(c.entities.back().uid == uid and c.next_uid == uid + 1, "first arrival follows all drops")
		if c.spawn.cursor == 5 and c.spawn.acc >= 0.10:
			var n := Spawn.counts(c)
			var gap: bool = c.entities.is_empty() if depth == 5 else c.entities.size() == 1
			if depth == 8 and gap:
				gap = c.entities[0].get("forced_elite", false) and c.entities[0].spawn_t <= 0.0 \
					and n.elites_alive == 1 and n.elites_defeated >= 1
			if depth == 10 and gap:
				var boss: Dictionary = c.entities[0]
				gap = boss.is_boss and boss.hp * 2.0 == c.spawn.boss_hp and boss.boss_enraged and boss.phase == 2
			print("R4_GAP ", c.encounter_id, " arena=", c.region_id, " arrival=", names,
				" next_uid=", c.next_uid, " queue=", c.spawn, " counts=", n)
			return check(gap and names.size() == 1 and c.spawn.left > 0 and c.spawn.acc < c.spawn.interval
				and c.spawn.clock == c.elapsed and Spawn.valid(s, c) and not A4.can_win(s),
				"interrupted encounter " + c.room_id)
	return check(false, "missing gap " + s.rooms.picked)


func _image(s: Dictionary) -> Dictionary:
	return Session.new(defs, "")._character(s).duplicate(true)


func _hydrate(image: Dictionary) -> Dictionary:
	var session := Session.new(defs, "")
	var s := image.duplicate(true)
	s.world = _world(s.meta.seed, s.meta.start_arena_id)
	s.actor = session._restore_actor(s.actor)
	if not check(s.actor != null and not s.world.is_empty() and Spawn.valid(s, s.combat)
			and session._valid_battle(s) and session._character(s) == image, "restore controlled image"):
		return {}
	s.difficulty_id = s.actor.difficulty_id
	for part in Ports.blocks(s.meta):
		Ports.freeze(s[part])
	return s


# Keep a separate record at every change to the queue or the survivors. An
# uninterrupted run, Variant reload and fresh-process reload must agree.
func _tail(s: Dictionary) -> Array:
	if s.is_empty():
		return []
	var rows := []
	var q := Route.quota(s.world.rooms[s.rooms.picked], s.actor.difficulty_id)
	var first_uid: int = s.combat.next_uid
	var next_index: int = s.combat.spawn.cursor + int(s.combat.boss)
	var clear := func(sim):
		for e in sim.enemies.duplicate():
			_strike(sim, e)
	for tick in range(1, 480):
		var before: Dictionary = s.combat
		if _frame(s, clear).is_empty():
			return []
		var uid: int = s.combat.next_uid
		var reply := _reinforce(s)
		if reply.is_empty():
			return []
		var c: Dictionary = s.combat
		if before.entities.is_empty() and not reply.value.spawned:
			continue
		var n := Spawn.counts(c)
		if not check(n.defeated + n.alive + n.left == q.total and n.boss_alive + n.boss_defeated == int(q.has_boss)
				and Spawn.valid(s, c) and Adapter.valid_records(c) and uid >= first_uid
				and c.next_uid == uid + reply.value.spawned, "reloaded batch " + str(tick)):
			return []
		if reply.value.spawned:
			var e: Dictionary = c.entities.back()
			if not check(e.uid == uid and e.spawn_index == next_index and e.spawn_t == 0.45
					and not e.is_boss, "resumed monotone UID and source"):
				return []
			next_index += 1
		rows.append([tick, c.spawn, n, c.entities, c.next_uid, c.drops, c.hp, s.actor.rng.state])
		if A4.can_win(s):
			var won := _apply(s, "finish", {"outcome": "won"})
			if won.is_empty() or not check(next_index == q.total + int(q.has_boss) and won.events.size() == 1
					and won.events[0].payload.boss == q.has_boss, "one resumed win"):
				return []
			return rows
	check(false, "resumed tail did not clear")
	return []


func _interrupted(s: Dictionary, persist_replay := false) -> void:
	var c: Dictionary = s.combat
	var opening: Dictionary = c.checkpoint.opening
	var room: Dictionary = s.world.rooms[c.room_id]
	var key := _label(s, room)
	var image := _image(s)
	var normal := _tail(_hydrate(image))
	var loaded := _hydrate(bytes_to_var(var_to_bytes(image)))
	if loaded.is_empty() or not check(not normal.is_empty() and _tail(loaded) == normal, key + " all resumed batches"):
		return
	# Death while the next reinforcement is still pending. X selects the
	# cicada, restores actor/nav and pays once. No extra timer step or payout.
	var fatal := func(sim): sim._hurt_player(100000, sim.player_pos, false)
	if _frame(s, fatal).is_empty():
		return
	var high: int = s.combat.next_uid
	var damaged := s.duplicate()
	damaged.combat = s.combat.duplicate(true)
	damaged.combat.checkpoint.opening.entities.pop_back()
	_denied(_call(damaged, "finish", {"outcome": "defeat"}), key + " missing opening warning")
	var session := Session.new(defs, "")
	var tx := session._begin(s, "r4:death:" + c.room_id)
	tx.battle_dt = DT
	var revived := session._commit(tx, {})
	var cost: Dictionary = s.journal.opener.actor.cult
	if not check(revived.ok and revived.events.size() == 1 and revived.events[0].id == c.encounter_id + ":rewind",
			key + " X chooses rewind " + revived.code):
		return
	s = session.state
	var reset: Dictionary = s.combat
	if not check(reset.rewound and reset.checkpoint.is_empty() and s.journal.opener.is_empty()
			and reset.spawn == opening.spawn and reset.entities == opening.entities and reset.next_uid == high
			and reset.drops.is_empty() and reset.projectiles.is_empty() and reset.hp == s.journal.hp
			and s.nav == image.journal.opener.nav and s.rooms == image.rooms and s.actor.cicada_uses == 1
			and is_equal_approx(s.actor.cult.zhenyuan, maxf(0.0, cost.zhenyuan - 0.2 * cost.zuida_zhenyuan))
			and s.journal.events.has(c.encounter_id + ":rewind") and s.journal.settlement == image.journal.settlement,
			key + " restore checkpoint and retire discarded UIDs"):
		return
	if not _to_gap(s):
		return
	var replay: Dictionary = s.combat
	check(replay.spawn == c.spawn and Spawn.counts(replay) == Spawn.counts(c)
		and replay.next_uid == high + c.next_uid - opening.next_uid and replay.drops.all(func(d): return d.uid >= high),
		key + " replay queue matches with retired UID range")
	var restored: Dictionary
	if persist_replay:
		# Preserve the source disk image so --r4-read can be repeated. Verify
		# the actual A5 transition from the saved gap to the replayed gap.
		var root := "user://growth/r4-replay-%d-%d/" % [OS.get_process_id(), Time.get_ticks_usec()]
		var copy := Session.new(defs, root)
		var created := copy._storage("create", F.ROLE, {"snapshot": image})
		if not check(created.ok, key + " seed replay disk " + created.code):
			return
		copy.revision = created.value.revision
		copy.state = s
		var saved := copy.save()
		if not check(saved.ok and copy.revision == 1, key + " save after rewind " + saved.code):
			return
		var fresh := Session.new(defs, root)
		var loaded_replay := fresh.resume(F.ROLE)
		if not check(loaded_replay.ok and fresh._character(fresh.state) == _image(s),
				key + " resume after rewind " + loaded_replay.code):
			return
		restored = fresh.state
		print("R4_REPLAY_DISK ", key, " next=", restored.combat.next_uid, " root=", ProjectSettings.globalize_path(root))
	else:
		restored = _hydrate(_image(s))
	var again := _tail(restored)
	if not check(again.size() == normal.size(), key + " replay batch count"):
		return
	for i in normal.size():
		var a: Array = normal[i]
		var b: Array = again[i]
		check(a.slice(0, 3) == b.slice(0, 3) and b[4] == high + a[4] - opening.next_uid
			and a[3].map(func(e): return [e.spawn_index, e.name, e.max_hp, e.attack_cd])
			== b[3].map(func(e): return [e.spawn_index, e.name, e.max_hp, e.attack_cd]),
			key + " replay timing, RNG, counts and UID " + str(i))
	print("R4_REWIND ", key, " batches=", normal.size(), " retired_below=", high,
		" replay_next=", replay.next_uid, " final_next=", again.back()[4], " uses=", s.actor.cicada_uses)
	_mutual(s, room, opening)


# A second death cannot rewind. Kill the last elite / boss together with
# the player after every escort has appeared; keep the old branch for retry.
func _mutual(s: Dictionary, room: Dictionary, opening: Dictionary) -> void:
	var key := _label(s, room)
	var old: Dictionary = s.combat
	var gold: int = s.actor.gold
	var feed: int = s.actor.cult.get("feeding", {}).get("battle_serial", 0)
	var fatal := func(sim):
		for e in sim.enemies.duplicate():
			_strike(sim, e)
		sim._hurt_player(100000, sim.player_pos, false)
	for i in 440:
		if s.combat.spawn.left == 0:
			break
		if _frame(s).is_empty() or _reinforce(s).is_empty():
			return
	if not check(s.combat.spawn.left == 0 and not s.combat.entities.is_empty(), key + " all deployed"):
		return
	if _frame(s, fatal).is_empty():
		return
	if not check(s.journal.hp == 0 and Spawn.remaining(s.combat) == 0 and not A4.can_win(s)
			and s.combat.spawn.boss_defeated == old.boss, key + " simultaneous last kill"):
		return
	_denied(_call(s, "finish", {"outcome": "won"}), key + " no posthumous victory")
	var lost := _apply(s, "finish", {"outcome": "defeat"})
	if lost.is_empty() or not check(lost.events.size() == 1 and lost.events[0].id == old.encounter_id + ":defeat"
			and not lost.events[0].payload.boss and not lost.value.has("collected")
			and not s.combat.cleared_nests.has(room.id) and s.actor.cicada_uses == 1
			and s.actor.gold == gold and s.actor.cult.get("feeding", {}).get("battle_serial", 0) == feed,
			key + " no payout or second cost"):
		return
	var back := ports.invoke("RM", "retreat", s, {"room_id": room.id, "encounter_id": old.encounter_id,
		"expected_revision": s.rooms.revision}, "r4:back")
	if not check(back.ok and back.patch.rooms.picked == room.id, key + " preserve branch"):
		return
	s.rooms = back.patch.rooms
	s.journal.hp = 1.0
	for i in 7:
		s.actor.rng.randi()
	if not _entry(s, room) or not _begin_room(s, room):
		return
	var retry: Dictionary = s.combat
	check(retry.encounter_id != old.encounter_id and s.rooms.attempts[room.id] == 2
		and retry.drops.is_empty() and retry.spawn == opening.spawn
		and retry.resolved_ids.get(old.encounter_id) == "defeat", key + " retry with new identities")
	for i in opening.entities.size():
		var e: Dictionary = retry.entities[i]
		check(e.id != opening.entities[i].id and e.merged({"id": opening.entities[i].id}, true) == opening.entities[i],
			key + " retry stream independent of battle and actor RNG")
	print("R4_MUTUAL ", key, " resolved=", lost.events[0].id, " gold=", gold, " feed=", feed,
		" retry=", retry.encounter_id, " next_uid=", retry.next_uid)


# Keep the actual geometry and A2 services. Limit the candidate list only,
# then release the original cells after two whole intervals have accrued.
func _limited(s: Dictionary, candidates: Array) -> Dictionary:
	var w: Dictionary = s.world.duplicate()
	w.rooms = w.rooms.duplicate()
	var id: String = s.rooms.picked
	w.rooms[id] = w.rooms[id].merged({"spawn_cells": candidates}, true)
	Ports.freeze(w)
	return w


func _no_space(depth: int) -> void:
	var s := _target(depth, "stone_forest")
	if s.is_empty():
		return
	var room: Dictionary = s.world.rooms[s.rooms.picked]
	var key := _label(s, room)
	var opening: Dictionary = s.combat
	var w: Dictionary = s.world
	var short := s.duplicate()
	short.combat = {"status": "idle"}
	short.world = _limited(s, room.spawn_cells.slice(0, opening.entities.size() - 1))
	var before: int = s.actor.rng.state
	_denied(_call(short, "start", _start_args(short)), key + " no partial elite/boss opening")
	check(s.actor.rng.state == before, key + " cancelled start leaves RNG alone")
	short.world = w
	if not _begin_room(short, room):
		return
	check(short.combat.entities == opening.entities and short.combat.spawn == opening.spawn,
		key + " retry preserves all warnings, UIDs and RNG")
	var stacked := opening.duplicate(true)
	stacked.entities.back().pos = stacked.entities[0].pos
	stacked.entities.back().home = stacked.entities[0].home
	check(not Spawn.valid_opening(s, stacked), key + " reject stacked checkpoint")
	if depth == 5:
		var wrong := opening.duplicate(true)
		wrong.entities[0].erase("forced_elite")
		check(not Spawn.valid(s, wrong), key + " lost guarantee cannot count as incidental elite")
		print("R4_GUARANTEE ", key, " name=", opening.entities[0].name, " hp=", opening.entities[0].hp,
			" flags=", opening.entities.map(func(e): return e.get("forced_elite", false)))
	# Empty the field by a real A3-style shock, including the two sentries or
	# boss. This path has no actor kill counter, and can hit during warnings.
	for i in 48:
		if s.combat.entities.is_empty():
			break
		var ids: Array = s.combat.entities.map(func(e): return e.id)
		ids.append(ids[0])
		if _apply(s, "hit", {"kind": "shock", "entity_ids": ids}).is_empty():
			return
	var gap: Dictionary = s.combat
	var counts := Spawn.counts(gap)
	if not check(gap.entities.is_empty() and gap.spawn.left >= 2 and counts.defeated == 4
			and counts.boss_defeated == int(gap.boss) and not A4.can_win(s) and s.actor.wave_kills == 0
			and counts.elites_defeated == opening.entities.filter(func(e): return e.is_elite and not e.is_boss).size(),
			key + " shock ledger"):
		return
	for e in opening.entities:
		var drops: Array = gap.drops.filter(func(d): return d.spawn_index == e.spawn_index)
		check(drops[0].drop_index == 0 and drops[0].val == (8 if e.is_boss else (2 if e.is_elite else 1)),
			key + " shock coin")
		if e.is_boss or e.get("forced_elite", false):
			check(drops.size() == 2 and drops[1].kind == "fruit" and drops[1].drop_index == 1
				and drops[1].uid == drops[0].uid + 1, key + " shock fruit")
			var wrong := gap.duplicate(true)
			wrong.drops[gap.drops.find(drops[0])].val = 2 if e.is_boss else 1
			check(not Spawn.valid(s, wrong), key + " wrong guaranteed coin value")
			wrong = gap.duplicate(true)
			wrong.drops[gap.drops.find(drops[1])].val = 4
			check(not Adapter.valid_records(wrong), key + " wrong fruit value")
	s.world = _limited(s, [room.inside, room.gate, room.outside])
	var holds := 0
	for i in 240:
		if _frame(s).is_empty():
			return
		var reply := _reinforce(s)
		if reply.is_empty():
			return
		var c: Dictionary = s.combat
		if not check(c.next_uid == gap.next_uid and c.spawn.cursor == gap.spawn.cursor
				and c.spawn.rng_state == gap.spawn.rng_state and c.spawn.left == gap.spawn.left
				and reply.value.remaining == gap.spawn.left and reply.value.spawned == 0
				and reply.value.counts == counts and not A4.can_win(s), key + " held " + str(i)):
			return
		if c.elapsed + 1.0e-9 >= c.spawn.interval:
			if not check(c.spawn.get("waiting") == true and reply.value.get("waiting") == "no_spawn_cell"
					and reply.value.room_id == room.id and not reply.value.hint.is_empty(), key + " withdrawal hint"):
				return
			holds += 1
		if c.spawn.acc >= c.spawn.interval * 2.0:
			break
	var held: Dictionary = s.combat
	_denied(_call(s, "finish", {"outcome": "won"}), key + " no early reward after all occupied")
	s.world = w
	if _frame(s).is_empty():
		return
	var resumed := _reinforce(s)
	if resumed.is_empty():
		return
	var after: Dictionary = s.combat
	if not check(holds > 1 and resumed.value.spawned == 2 and after.next_uid == gap.next_uid + 2
			and not after.spawn.has("waiting") and not resumed.value.has("waiting")
			and after.spawn.left == gap.spawn.left - 2 and after.spawn.cursor == 6
			and absf(after.spawn.acc - (held.spawn.acc + DT - 2 * held.spawn.interval)) < 1.0e-8
			and Spawn.remaining(after) == Spawn.remaining(gap) and Spawn.valid(s, after), key + " release exactly two"):
		return
	for i in 2:
		var e: Dictionary = after.entities[i]
		check(e.uid == gap.next_uid + i and e.spawn_index == 4 + int(gap.boss) + i
			and not e.is_boss and e.spawn_t == 0.45, key + " delayed warnings")
	print("R4_WAIT ", key, " held_frames=", holds, " before=", counts, " next_uid=", gap.next_uid,
		" after=", resumed.value.counts, " next_uid=", after.next_uid, " acc=", after.spawn.acc)


# Test both sides of a real irregular bank. A hole in the area must stay
# empty even if the underlying tile is valid floor and inside its bounds.
func _open_bank() -> void:
	var s := _prefix(6, "qingmao", 17)
	if s.is_empty():
		return
	var room := _room(s, 6)
	if not check(not room.is_empty() and not Gates.has_lock(room) and room.entry_cells.size() > 1
			and room.cells.size() < room.bounds.w * room.bounds.h, "multiple entrances on an open bank"):
		return
	var field := Field.new(s, ports.services(s))
	var foot := field.center(room.entry_cells[1])
	foot.y -= 13.0
	if not _entry(s, room, foot):
		return
	s = _session_start(s, room)
	if s.is_empty():
		return
	var on_entry := Session.RoomSnapshot.validate(_image(s), s.world)
	var first: Dictionary = room.spawn_cells.front()
	var map := {}
	for cell in room.cells:
		if cell != first:
			map[Gates.Grid.cell_key(cell)] = true
	var hole := room.merged({"cells": map, "spawn_cells": [first, room.spawn_cells[1]]}, true)
	check(not Field.in_room(hole, first) and field.spawn_point(hole, foot, [], 0, 20.0)
		== field.center(room.spawn_cells[1]), "walkable hole excluded; alternate candidate accepted")
	var outside := field.center(room.outside)
	var moved := ports.invoke("A8", "move", s, {"to": outside, "radius": 12.0}, "r4:step-back")
	if not check(moved.ok and moved.patch.nav.pos == outside and not Field.in_room(room, field.cell_at(outside)),
			"step out of open bank " + moved.code):
		return
	s.nav = moved.patch.nav
	for i in 32:
		if _frame(s).is_empty() or _reinforce(s).is_empty():
			return
	var newcomer: Dictionary = s.combat.entities.back()
	check(s.combat.spawn.cursor == 5 and Field.in_room(room, field.cell_at(newcomer.home))
		and Spawn.valid(s, s.combat) and not A4.can_win(s), "active open bank follows player without new walls")
	var on_exit := Session.RoomSnapshot.validate(_image(s), s.world)
	print("R4_SHAPE ", _label(s, room), " area=", room.cells.size(), " entries=", room.entry_cells.size(),
		" entry=", foot, " outside=", s.nav.pos, " reinforcement=", newcomer.home,
		" R6_entry=", on_entry.code, " R6_outside=", on_exit.code)


# Pick a real occluded spawn on the ring and walk a boss-sized foot around
# its obstacle, checking each displacement and the closed exit with A2.
func _pursuit() -> void:
	var s := _target(10, "qingmao")
	if s.is_empty():
		return
	var room: Dictionary = s.world.rooms[s.rooms.picked]
	var field := Field.new(s, ports.services(s))
	var target: Dictionary = s.nav.pos
	var feet := Field.foot_radius(s.combat.entities.back().radius)
	var outside := field.center(room.outside)
	check(not field.segment(target, outside).wall.is_empty() and field.sweep(target, outside, feet) != outside,
		"closed ring blocks boss and shots")
	var start := {}
	for cell in room.spawn_cells:
		var point := field.center(cell)
		if not field.segment(point, target).wall.is_empty():
			start = point
			break
	if not check(not start.is_empty(), "occluded ring candidate"):
		return
	var pos := start
	for i in 300:
		var via := field.waypoint(pos, target, feet)
		var next := Field.pos(pos.band, Field.xy(pos).move_toward(Field.xy(via), 12.0))
		var moved := field.slide(pos, next, feet)
		if not check(field.error == "" and Field.in_room(room, field.cell_at(moved))
				and field.sweep(moved, moved, feet) == moved and field.segment(pos, moved).wall.is_empty(),
				"boss-sized foot stays on connected floor at " + str(i)):
			return
		pos = moved
		if Field.xy(pos).distance_to(Field.xy(target)) <= 28.0:
			print("R4_PURSUIT ", _label(s, room), " from=", start, " to=", target, " steps=", i + 1)
			return
	check(false, "blocked on ring at " + str(pos))


func _phase_and_last_shock(arena: String) -> void:
	var s := _target(10, arena)
	if s.is_empty() or not _to_gap(s):
		return
	var room: Dictionary = s.world.rooms[s.rooms.picked]
	var key := _label(s, room)
	# A stationary starting character can die to the monkey king's slam
	# before the second-phase signature. Protect only the observation window.
	if _frame(s, func(sim): sim.invuln_timer = 2.0, false).is_empty():
		return
	var start: Dictionary = s.combat
	for fault in [{"boss": false}, {"boss_hp": 680.0}, {"boss_pending": true}, {"boss_spawned": false},
			{"boss_defeated": true}, {"elites_defeated": 7}]:
		var bad := s.duplicate()
		bad.combat = start.duplicate(true)
		bad.combat.spawn.merge(fault, true)
		_denied(_call(bad, "reinforce", {"dt": DT}), key + " tampered boss queue " + str(fault.keys()))
	var signature := false
	for i in 180:
		if _frame(s).is_empty() or _reinforce(s).is_empty():
			return
		var c: Dictionary = s.combat
		if not signature and c.entities[0].phase2_cd > 2:
			var zones: Array = c.arena.zone_hazards
			var radii: Array = c.shockwaves.map(func(w): return w.reach)
			var lightning: bool = zones.size() >= 2 and Field.xy(s.nav.pos).is_equal_approx(zones[0].pos)
			signature = check(lightning if arena == "qingmao" else radii.has(145.0) and radii.has(210.0),
				key + " second phase reaches actual layout coordinates")
			print("R4_PHASE ", key, " hp=", c.entities[0].hp, " zones=", zones.size(), " waves=", radii)
		if c.spawn.left == 0:
			break
	if not check(signature and s.combat.spawn.left == 0 and s.combat.entities.size() == 2,
			key + " boss with last warning"):
		return
	# The player is already down by the time the A3 contact is drained.
	var lethal := func(sim):
		sim.invuln_timer = 0.0
		for e in sim.enemies.duplicate():
			if e.is_boss:
				sim._damage_enemy(e, e.hp - 1.0, false, false, "moon", 0.0, 0.0, e.pos)
			else:
				_strike(sim, e)
		sim._hurt_player(100000, sim.player_pos, false)
	if _frame(s, lethal).is_empty():
		return
	var shock := _apply(s, "hit", {"kind": "lightning", "entity_ids": [F.ROLE, start.entities[0].id]})
	if shock.is_empty() or not check(shock.events.is_empty() and s.journal.hp == 0 and s.combat.spawn.boss_defeated
			and shock.value.remaining == 0 and not A4.can_win(s), key + " terminal A3 hit after lethal frame"):
		return
	_denied(_call(s, "finish", {"outcome": "won"}), key + " no reward before cicada")
	var session := Session.new(defs, "")
	var tx := session._begin(s, "r4:terminal-shock")
	tx.battle_dt = DT
	var saved := session._commit(tx, {})
	check(saved.ok and saved.events.size() == 1 and saved.events[0].id == start.encounter_id + ":rewind"
		and session.state.combat.entities == start.checkpoint.opening.entities
		and session.state.rooms.trail.size() == 9 and session.state.combat.spawn.boss_spawned
		and not session.state.combat.spawn.boss_defeated and session.state.combat.next_uid == s.combat.next_uid,
		key + " death preempts terminal payout")


func _special() -> void:
	_open_bank()
	_pursuit()
	for depth in [5, 10]:
		_no_space(depth)
	for arena in ARENAS:
		_phase_and_last_shock(arena)
	for depth in [5, 8, 10]:
		var s := _target(depth, "stone_forest" if depth == 8 else "qingmao")
		if s.is_empty() or not _to_gap(s):
			return
		_interrupted(s)
	print("R4_SPECIAL checks=%d failures=%d" % [checks, failures])


# X can consume a victory even on builds where R6 cannot persist the
# intermediate five-entity opener yet. Start the disk history at 9/10;
# no active save is replaced or promoted to a victory by the test.
func _terminal(root: String) -> Dictionary:
	var prefix := _prefix(10, "stone_forest")
	var s := _target(10, "stone_forest")
	if s.is_empty() or prefix.is_empty():
		return {}
	var session := Session.new(defs, root)
	var created := session._storage("create", F.ROLE, {"snapshot": _image(prefix)})
	if not check(created.ok, "controlled nine-room disk prefix " + created.code):
		return {}
	session.revision = created.value.revision
	var opening: Dictionary = s.combat
	var kill := func(sim):
		for e in sim.enemies.duplicate():
			_strike(sim, e)
	for i in 300:
		if _frame(s, kill).is_empty():
			return {}
		var tx := session._begin(s, "r4:terminal:%d" % i)
		tx.battle_dt = DT
		var committed := session._commit(tx, {})
		if not check(committed.ok, "X terminal transaction " + committed.code):
			return {}
		s = session.state
		if s.combat.status == "active":
			if not check(committed.events.is_empty() and session.revision == 0 and s.rooms.trail.size() == 9,
					"no early terminal receipt"):
				return {}
			continue
		var paid: Dictionary = s.journal.settlement
		if not check(s.combat.status == "won" and committed.events.size() == 1
				and committed.events[0].id == opening.encounter_id + ":won" and committed.events[0].payload.boss
				and s.rooms.trail.size() == 10 and Gates.candidates(s).is_empty() and session.revision == 1
				and s.combat.spawn.boss_defeated and not paid.has("clear_gold") and s.journal.ground.size() == 7
				and s.actor.gold == paid.gold_before - paid.upkeep
				and range(7).all(func(j): return s.journal.ground.has("%s:%d:0" % [opening.room_id, j])),
				"X one winning transaction with all seven sources"):
			return {}
		print("R4_TERMINAL_X 10/10 frame=", i + 1, " ground=", s.journal.ground.size(),
			" upkeep=", paid.upkeep, " gold=", s.actor.gold, " file=", ProjectSettings.globalize_path(root))
		return _image(s)
	check(false, "X terminal timeout")
	return {}


# Point-blank ArenaSim pickups can disappear before Adapter.end assigns
# object IDs. Log the separate actor and X journal amounts for integration.
func _contact_probe() -> void:
	var s := _target(10, "stone_forest")
	if s.is_empty():
		return
	var first: Dictionary = s.combat
	var boss: Dictionary = first.entities.back()
	s.nav = s.nav.merged({"pos": boss.pos}, true)
	var gold: int = s.actor.gold
	var hit := func(sim):
		_strike(sim, sim.enemies.back())
		F.Pickups.tick_pickups(sim, DT)
	if _frame(s, hit, false).is_empty():
		return
	var after: Dictionary = s.combat
	var expected := Adapter.kill_gold(boss)
	check(expected == 8 and s.actor.gold - gold == expected and after.drops.is_empty()
		and after.spawn.boss_defeated and not A4.can_win(s), "native same-frame boss pickup")
	var session := Session.new(defs, "")
	s.combat = first
	var recorded := session._record_contacts(s, after)
	print("R4_CONTACT_X recorded=", recorded, " actor_delta=", s.actor.gold - gold,
		" journal_delta=", s.journal.picked_gold, " expected=", expected, " sources=", s.journal.picked_sources)
	s.combat = after
	var original: Dictionary = s.journal.opener
	if _frame(s, func(sim): sim._hurt_player(100000, sim.player_pos, false), false).is_empty():
		return
	var tx := session._begin(s, "r4:death-after-pickup")
	var revived := session._commit(tx, {})
	if not check(revived.ok and session.state.combat.rewound and session.state.actor.gold == gold
			and session.state.combat.entities == first.entities, "rewind after contact " + revived.code):
		return
	print("R4_CONTACT_REWIND_X gold=", session.state.actor.gold, " picked=", session.state.journal.picked_gold,
		" opener_picked=", original.picked_gold, " sources=", session.state.journal.picked_sources,
		" opener_sources=", original.picked_sources)


# Run --r4-write and --r4-read in separate processes with the same isolated
# user://. Store reference batches separately from the A5 character folder.
# The control file is an A4 test artifact, never a fallback for Session.resume.
func _cold_write() -> void:
	var pid := OS.get_process_id()
	var cases := []
	for depth in [5, 8, 10]:
		var s := _target(depth, "stone_forest" if depth == 8 else "qingmao")
		if s.is_empty():
			return
		var root := "user://growth/r4-%d-%d-%d/" % [depth, pid, Time.get_ticks_usec()]
		var session := Session.new(defs, root)
		var created := session._storage("create", F.ROLE, {"snapshot": _image(s)})
		if not _to_gap(s):
			return
		var image := _image(s)
		var validated := Session.RoomSnapshot.validate(image, s.world)
		print("R4_R6 ", s.combat.encounter_id, " opening.create=", created.code, " gap.validate=", validated.code)
		# Earlier R6 versions require exactly four enemies and reject bosses.
		# Report that boundary separately; never remove the boss to make a save.
		if not created.ok:
			if not check(depth == 10 and not validated.ok and created.code == "corrupt", "A5 opening " + created.code):
				return
		else:
			session.state = s
			session.revision = created.value.revision
			var saved := session.save()
			if not check(validated.ok and saved.ok, "A5 F5 " + saved.code):
				return
		var rows := _tail(s)
		if not check(not rows.is_empty(), "uninterrupted reference"):
			return
		cases.append({"image": image, "rows": rows, "a5": created.ok, "root": root})
		print("R4_COLD write pid=", pid, " room=", image.combat.room_id, " a5=", created.ok,
			" uid=", image.combat.next_uid, " batches=", rows.size(), " path=", ProjectSettings.globalize_path(root))
	_contact_probe()
	var terminal_root := "user://growth/r4-terminal-%d-%d/" % [pid, Time.get_ticks_usec()]
	var terminal := _terminal(terminal_root)
	if terminal.is_empty():
		return
	var file := FileAccess.open(COLD_FILE, FileAccess.WRITE)
	if check(file != null, "open controlled file"):
		file.store_var({"pid": pid, "cases": cases, "terminal_root": terminal_root, "terminal": terminal})
		check(file.get_error() == OK, "write controlled file")
		file.close()


func _cold_read() -> void:
	var file := FileAccess.open(COLD_FILE, FileAccess.READ)
	if not check(file != null, "run --r4-write first in the same isolated user directory"):
		return
	var saved: Dictionary = file.get_var()
	file.close()
	if not check(saved.pid != OS.get_process_id() and saved.cases.size() == 3, "independent process"):
		return
	for record in saved.cases:
		var image: Dictionary = record.image
		var s: Dictionary
		if record.a5:
			var session := Session.new(defs, record.root)
			var readback := session.resume(F.ROLE)
			if not check(readback.ok and session.revision == 1 and session._character(session.state) == image,
					"A5/X restore saved gap " + readback.code):
				continue
			s = session.state
		else:
			s = _hydrate(image)
		var rows := _tail(s)
		if not check(rows == record.rows, image.combat.room_id + " exact post-reload batches"):
			continue
		print("R4_COLD read pid=", OS.get_process_id(), " source=", saved.pid, " room=", image.combat.room_id,
			" a5=", record.a5, " uid=", image.combat.next_uid, " batches=", rows.size(),
			" final_next=", rows.back()[4], " queue=", image.combat.spawn)
		if record.a5:
			var retry := Session.new(defs, record.root)
			if check(retry.resume(F.ROLE).ok, "second independent resume of unchanged original"):
				_interrupted(retry.state, true)
	var terminal := Session.new(defs, saved.terminal_root)
	var result := terminal.resume(F.ROLE)
	if not check(result.ok and terminal._character(terminal.state) == saved.terminal,
			"restore terminal payout " + result.code):
		return
	var following := terminal.step()
	check(following.ok and following.events.is_empty() and terminal.revision == 1
		and terminal.state.rooms == saved.terminal.rooms and terminal.state.combat == saved.terminal.combat
		and terminal.state.actor.gold == saved.terminal.actor.gold
		and terminal.state.journal.settlement == saved.terminal.journal.settlement,
		"no repeat boss or payout after cold terminal read")
	print("R4_COLD terminal trail=", terminal.state.rooms.trail.size(), " status=", terminal.state.combat.status,
		" gold=", terminal.state.actor.gold, " disk=", terminal.revision, " events=", following.events.size())


func _initialize() -> void:
	var flags := OS.get_cmdline_user_args()
	if check(defs.load_all() and ports.load_rules(), "catalog and rule ports"):
		if "--r4-write" in flags:
			_cold_write()
		elif "--r4-read" in flags:
			_cold_read()
		elif "--r4-special" in flags:
			_special()
		else:
			_invalid_start()
			_cadence()
			_gap()
			_occupied_and_uids()
			_capacity()
			_identity_and_fork()
			print("R4 A checks=%d failures=%d" % [checks, failures])
			if "--r4-live" in flags:
				_live()
				print("R4 A live checks=%d failures=%d" % [checks, failures])
			check(_matrix(), "finished all sixteen chapters and 160 settlements")
			check(_choices(), "opened every candidate, with open and locked examples of both categories")
			_special()
	print("GROWTH_ROOMS_COMBAT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
