extends SceneTree

const F = preload("res://tests/growth_rooms_fixtures.gd")
const Session = preload("res://rules/growth/integration/session.gd")
const Ports = preload("res://rules/growth/integration/ports.gd")
const Adapter = preload("res://rules/growth/combat/arena_adapter.gd")
const Route = preload("res://rules/growth/rooms/route.gd")
const Services = preload("res://rules/growth/rooms/services.gd")
const A5 = preload("res://rules/growth/save/port.gd")

var checks := 0
var failures := 0
var defs := F.Catalog.new()
var root_path := "user://growth-rooms-x-%d-%d/" % [OS.get_process_id(), Time.get_ticks_usec()]
var before := {}
var branch := ""
var room_id := ""
var action := {}
var finished := []


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)
		if not before.is_empty():
			var path := root_path + "before-%d.var" % failures
			var file := FileAccess.open(path, FileAccess.WRITE)
			var attempt: int = before.rooms.attempts.get(room_id, 1)
			var frame := Session.new()._character(before)
			if file != null:
				file.store_var({"state": frame, "action": action, "branch": branch, "label": label,
					"room_id": room_id, "attempt": attempt})
				file.close()
			print("X_FAILURE seed=", before.meta.seed, " room=", room_id, " gate=", room_id, ":gate attempt=",
				attempt, " tick=", before.meta.tick, " input=", action, " pre-frame=",
				ProjectSettings.globalize_path(path) if file != null else str(frame))
	return ok


func _step(session: Session, move := Vector2.ZERO, dash := false) -> Dictionary:
	# The transaction replaces the state. Keep the previous frame by reference;
	# only materialize its character snapshot if the step or an invariant fails.
	before = session.state
	action = {"move": move, "dash": dash}
	var result := session.step(move, {}, dash)
	if not result.ok:
		_ok(result, "Session.step")
	return result


func _fixtures() -> void:
	var stages := {}
	for stage in F.STAGES:
		var s := F.sample(stage, defs)
		stages[stage] = s
		if not check(s.has_all(["save", "rooms", "world", "frame", "actor"]), stage + " sample"):
			return
		check(s.is_read_only() and s.rooms.attempts.is_read_only() and s.actor.cult.is_read_only()
			and s.world.rooms[F.FIRST].spawn_cells.is_read_only() and s.frame.choices.is_read_only(), stage + " immutable")
		check(s.save.meta.generator_version == 2 and s.meta.seed == 0 and s.meta.start_arena_id == "qingmao"
			and s.actor.difficulty_id == "standard" and not s.save.has("world")
			and not s.frame.has("rooms") and not s.frame.has("spawn_cells"), stage + " private world")
		var run = F.actor_copy(defs, s.actor)
		if not check(run != null, stage + " RunState copy"):
			return
		run.gold += 1
		check(run.gold == s.actor.gold + 1, stage + " no actor alias")
		if s.combat.status == "active":
			check(Adapter.restore(run, s.combat, s.nav.pos) != null, stage + " playable snapshot")
			check(s.combat.checkpoint.opening.entities.size() == 4 and s.journal.opener.rooms == s.rooms,
				stage + " both halves describe this attempt")
	var w: Dictionary = stages.well.world
	check(stages.well.nav.pos == F.center(F.cell(5, 3)) and stages.well.rooms.revision == 0, "D3 well")
	check(stages.outside.nav.pos == F.center(F.cell(14, 12)) and w.rooms[F.FIRST].gate == F.cell(13, 12)
		and stages.opening.nav.pos == {"band": 3, "x": 800.0, "y": 800.0}, "first gate")
	var gap: Dictionary = stages.gap
	check(gap.rooms.trail == [] and gap.rooms.picked == F.FIRST and gap.combat.status == "active"
		and gap.combat.entities == [] and gap.combat.spawn.left == 6 and gap.combat.spawn.acc == 0.0
		and gap.actor.gold == stages.well.actor.gold and gap.frame.settlement.is_empty()
		and gap.combat.cleared_nests.is_empty(), "no premature victory")
	var fork: Dictionary = stages.fork
	check(fork.rooms.trail == [F.FIRST] and fork.rooms.picked == "" and fork.frame.choices.map(
		func(choice): return choice.gate_id) == ["c1.r02.a:gate", "c1.r02.b:gate"], "ordered fork")
	check(w.rooms[F.RELIC].gate == F.cell(17, 12) and w.rooms[F.MINE].gate == F.cell(13, 25)
		and fork.frame.choices[0].source == "开宝匣取蛊材" and fork.frame.choices[1].source == "寻矿脉采元石", "distinct gates and finds")
	var paid: Dictionary = fork.journal.settlement
	check(fork.actor.gold == 30 and fork.actor.level == 2 and is_equal_approx(fork.actor.xp, 28.0)
		and fork.actor.kills_total == 10 and fork.actor.cult.feeding.battle_serial == 1
		and fork.actor.pending_levelups == 1 and fork.actor.insight_pending_levels == 1
		and fork.actor.levelup_choices.size() == 4 and fork.actor.insight_offers.size() == 3, "fork actor")
	check(paid.gold_before == 30 and fork.journal.room_gold == 30 and paid.picked_gold == 2
		and fork.journal.picked_gold == 2 and fork.journal.ground.size() == 8 and paid.upkeep == 2
		and not paid.has("clear_gold") and paid.net_gold == 0 and paid.xp == 50 and paid.net_mortal == 0
		and paid.pending_upgrades == F.Rewards.Services.pending_upgrades(F.actor_copy(defs, fork.actor))
		and paid.pending_upgrades[0].choices.is_read_only() and fork.frame.settlement == paid
		and fork.journal.picked_sources.size() == 12 and fork.journal.events.has(paid.encounter_id + ":won"),
		"fork receipt, pending offers and source ledger")
	for stage in ["mine", "retry"]:
		var s: Dictionary = stages[stage]
		check(stages[stage + "_outside"].nav.pos == F.center(F.cell(14, 25)) and s.nav.pos == F.center(F.cell(12, 25))
			and s.rooms.trail == [F.FIRST] and s.rooms.picked == F.MINE and s.combat.entities.size() == 4
			and s.combat.spawn.left == 7 and s.frame.choices.size() == 1 and s.frame.choices[0].gate_id == F.MINE + ":gate",
			stage + " mine locked in")
		check(s.journal.room_gold == 30 and s.journal.picked_gold == 0 and s.actor.wave_kills == 0
			and s.journal.opener.picked_sources == fork.journal.picked_sources and s.journal.opener.actor == s.actor
			and s.journal.opener.room_gold == 30 and s.journal.opener.picked_gold == 0, stage + " opening balance")
	check(stages.mine.rooms.attempts[F.MINE] == 1 and stages.camp.nav.pos == stages.well.nav.pos
		and stages.camp.rooms.picked == F.MINE and stages.retry.rooms.attempts[F.MINE] == 2
		and stages.retry.combat.resolved_ids.get(stages.mine.combat.encounter_id) == "retreat"
		and not stages.retry.combat.resolved_ids.has(stages.retry.combat.encounter_id), "separate retry identity")
	var req := F.requests()
	check(req.first.reply.patch.rooms == stages.opening.rooms and req.mine.reply.patch.rooms == stages.mine.rooms
		and req.retry.reply.patch.rooms == stages.retry.rooms and stages.retry.journal.commands.has(req.retry.command_id)
		and stages.camp.journal.commands.has("x0-retreat"), "RM patches and attempt command ledger")
	check(req.mine.args == req.duplicate.args and req.duplicate.reply.ok and req.duplicate.reply.value.get("duplicate")
		and req.stale.reply.code == "stale" and req.blocked.reply.code == "blocked"
		and req.retry.args.expected_revision == stages.retry_outside.rooms.revision, "receipt contract")
	var old := F.v1(defs)
	var session := Session.new(defs, root_path + "legacy/")
	check(old.meta.generator_version == 1 and not old.has("rooms") and not old.meta.has("start_arena_id"), "v1 snapshot")
	var saved := session._storage("create", F.ROLE, {"seed": 0, "generator_version": 1,
		"template_id": F.TEMPLATE.char_id, "snapshot": old})
	check(saved.ok and session.resume(F.ROLE).ok and session.state.meta == old.meta
		and session.state.world.generator_version == 1 and not session.state.has("rooms"), "v1 fixture reopens on v1 map")


func _route() -> void:
	var rooms := Route.build(defs, 0, "qingmao")
	for i in 3:
		var expected: Dictionary = F.route()[i]
		check(rooms.size() > i and expected.keys().all(func(k): return rooms[i].get(k) == expected[k]), "R1 prefix %d" % i)
	for room in rooms.slice(0, 3):
		var q := Route.quota(room, "standard")
		check(q.total == (10 if room.depth == 1 else 11) and q.wave == 1 and q.max_alive == 12
			and is_equal_approx(q.spawn_interval, 0.52) and not q.has("clear_gold"),
			"R1 standard quota " + room.id)
	check(Route.build(defs, 17, "qingmao")[1].room_type == "mine_room", "seed 17 reverses the fork")


func _world() -> void:
	var session := Session.new(defs, root_path)
	var base := F.world()
	for n in [0, 17]:
		var built := session._build({"schema": 1, "generator_version": 2, "character_id": F.ROLE,
			"seed": n, "tick": 0, "start_arena_id": "qingmao"})
		if not check(built.ok, "R2 / A2 / A3 build %d: %s %s" % [n, built.code, str(built.value) if not built.ok else ""]):
			continue
		var world: Dictionary = built.patch.world
		var route := Route.build(defs, n, "qingmao")
		var groups := {}
		var locks := {}
		var matches := true
		for item in route:
			if not groups.has(item.depth):
				groups[item.depth] = []
			groups[item.depth].append(item.id)
			var room: Dictionary = world.rooms.get(item.id, {})
			matches = matches and item.keys().all(func(k): return room.get(k) == item[k])
			if room.get("has_lock", false):
				locks[Session.Grid.cell_key(room.gate)] = room.gate_id
		check(world.is_read_only() and world.groups.size() == 10 and world.rooms.size() == 23
			and matches and world.groups == groups and world.gate_by_cell == locks
			and base.groups.keys().all(func(d): return world.groups.get(d) == base.groups[d])
			and base.gate_by_cell.keys().all(func(k): return world.gate_by_cell.get(k) == base.gate_by_cell[k]),
			"stable gate index: X0 prefix and full physical locks %d" % n)
		for id in base.rooms:
			var actual: Dictionary = world.rooms[id]
			var expected: Dictionary = base.rooms[id]
			check(actual.outside == expected.outside and actual.gate == expected.gate and actual.inside == expected.inside
				and actual.spawn_cells.slice(0, 5) == expected.spawn_cells, "gate geometry " + id)
		check(world.rooms[F.MINE].room_type == ("mine_room" if n == 0 else "relic_room"), "layout follows route")


func _ok(reply: Dictionary, label: String) -> bool:
	return check(reply.ok, "%s: %s %s" % [label, reply.code, "" if reply.ok else str(reply.value)])


func _request(session: Session, name: String) -> Dictionary:
	var request: Dictionary = F.requests()[name]
	before = session.state
	action = {"op": request.op, "args": request.args, "command_id": request.command_id}
	return session.dispatch(request.target, request.op, request.args, request.command_id)


func _load_sample(stage: String) -> Session:
	var session := Session.new(defs, root_path + stage + "/")
	var saved := session._storage("create", F.ROLE, {"snapshot": F.sample(stage, defs).save})
	if not _ok(saved, "R6 install " + stage) or not _ok(session.resume(F.ROLE), "resume " + stage):
		return null
	return session


func _contracts() -> void:
	var session := _load_sample("gap")
	if session == null:
		return
	room_id = F.FIRST
	var original := session._character(session.state).duplicate(true)
	for op in ["start", "step", "hit", "reinforce", "finish", "rewind"]:
		check(session.dispatch("A4", op, {}, "external").code == "unsupported", "reject A4." + op)
	for op in ["start", "finish", "settle"]:
		check(session.dispatch("RM", op, {}, "external").code == "unsupported", "reject RM." + op)
	var inspect := session.dispatch("RM", "inspect")
	check(inspect.ok and inspect.patch.is_empty() and inspect.events.is_empty()
		and inspect.value.interactable_gate_id.is_empty() and session._character(session.state) == original,
		"inspection and rejected commands have no side effects")
	var paused := session.dispatch("A8", "move", {"to": session.state.nav.pos, "radius": Session.BODY_RADIUS})
	check(paused.ok and session.state.combat == original.combat and session.state.rooms == original.rooms
		and session.state.actor.snapshot() == original.actor and not session.state.journal.has("settlement"),
		"empty interval cannot win during a non-clock command")
	var sweep := session.dispatch("A2", "sweep", {"from": session.state.nav.pos, "to": F.center(F.cell(14, 12)),
		"radius": Session.BODY_RADIUS, "gate_pass": F.FIRST + ":gate"})
	check(sweep.ok and sweep.value.hit, "client cannot grant a gate pass")
	for i in 32:
		if not _ok(_step(session), "gap tick %d" % (i + 1)):
			return
		if i == 30:
			check(session.state.combat.entities.is_empty() and session.state.combat.spawn.left == 6,
				"no reinforcement through step 31")
	check(session.state.combat.spawn.left == 5 and session.state.combat.entities.size() == 1
		and session.state.rooms == original.rooms, "step 32 reinforces once after reloading gap")
	room_id = F.MINE
	session = _load_sample("retry_outside")
	if session == null or not _ok(_request(session, "retry"), "reconfirm b"):
		return
	check(session.state.rooms.attempts[F.MINE] == 2 and session.state.rooms.trail == [F.FIRST]
		and session.state.combat.encounter_id == F.ROLE + ":" + F.MINE + ":2", "new attempt only")
	var late := session.ports.invoke("RM", "settle", session._view(session.state), {"room_id": F.MINE,
		"encounter_id": F.ROLE + ":" + F.MINE + ":1", "expected_revision": 5}, "old-result")
	check(late.code == "stale" and late.patch.is_empty(), "old result cannot settle the retry")
	before = {}


func _walk(session: Session, x: int, y: int) -> bool:
	var target := Vector2(x * 64 + 32, y * 64 + 32)
	for i in 900:
		var p: Dictionary = session.state.nav.pos
		var delta := target - Vector2(p.x, p.y)
		if delta.length() < 0.01:
			return true
		var speed: float = session.state.actor.compute_stats().move_speed
		if not _step(session, delta / (speed * Session.Tick.DT)).ok:
			return false
	return check(false, "blocked walking to %s at %s" % [target, session.state.nav.pos])


func _start(session: Session) -> bool:
	if not _ok(session.create(F.ROLE, 0, F.TEMPLATE), "default new slot"):
		return false
	var s := session.state
	var start := session.dispatch("RM", "inspect")
	if not check(s.meta.generator_version == 2 and s.nav.pos == F.center(F.cell(5, 3)) and start.ok
			and start.value.waypoint == F.cell(14, 3) and start.value.interactable_gate_id.is_empty(), "first turn"):
		return false
	check(_request(session, "first").code == "blocked" and not s.journal.commands.has("x0-first"),
		"remote gate rejected; same command may be retried")
	if not _walk(session, 14, 3) or not _walk(session, 14, 12):
		return false
	check(session.state.meta.tick == 322 and session.state.journal.hp == s.journal.hp, "safe 322-step approach")
	# Exercise the explicit RM command contract one step short of the door.
	# The ten-room route below uses the actual movement trigger.
	for i in 5:
		if not _step(session, Vector2.LEFT).ok:
			return false
	var near := session.dispatch("RM", "inspect")
	check(near.ok and near.value.interactable_gate_id == F.FIRST + ":gate"
		and session.state.nav.pos.x < 928 and session.state.nav.pos.x >= 908
		and session.state.combat.status == "idle", "approach does not pick before contact")
	if not _replay(session, F.FIRST, 0, "x0-first", "stale", ""):
		return false
	var prior := session.state
	var entry := _request(session, "first")
	if not _ok(entry, "open first gate"):
		return false
	s = session.state
	var opening := F.sample("opening", defs)
	check(entry.value == F.requests().first.reply.value and entry.patch.rooms == opening.rooms
		and s.combat.entities == opening.combat.entities and s.combat.spawn == opening.combat.spawn,
		"X0 first receipt, spawn stream and full roster agree with real A4")
	check(s.nav.pos == F.center(F.cell(12, 12)) and s.rooms.picked == F.FIRST and s.rooms.revision == 1
		and s.combat.entities.size() == 4 and s.combat.spawn.left == 6 and s.combat.spawn.acc == 0
		and s.combat.elapsed == 0 and s.journal.opener.rooms == s.rooms and not s.has("gate_pass")
		and s.journal.motion == prior.journal.motion and s.journal.hp == prior.journal.hp
		and s.actor.cult.zhenyuan == prior.actor.cult.zhenyuan, "correct landing, encounter and resource continuity")
	check(not is_same(s.actor, prior.actor) and prior.rooms.picked.is_empty() and prior.combat.status == "idle"
		and s.nav.seen.has("surface3:13:12") and s.terrain.edits.is_empty(), "A8 owns passage; candidate uses private actor")
	var loaded := Session.new(defs, session.save_root)
	check(loaded.resume(F.ROLE).ok and loaded.state.combat == s.combat and loaded.state.rooms == s.rooms
		and loaded.revision == 1 and _request(loaded, "first").value.get("duplicate") == true, "entry autosave and replay")
	return true


func _reload(session: Session, label: String) -> bool:
	before = session.state
	action = {"op": "resume", "stage": label}
	var image := session._character(before)
	var disk := session.revision
	if not _ok(session.resume(F.ROLE), label + " resume"):
		return false
	if not check(session._character(session.state) == image and session.revision == disk,
			label + " full snapshot, checkpoint and command ledger survive resume"):
		return false
	# Preserve each milestone independently of subsequent autosaves.
	var source := session.save_root.path_join("characters/" + F.ROLE + ".v1")
	var dest := root_path + branch + "-" + label + ".v1"
	var copied := DirAccess.copy_absolute(ProjectSettings.globalize_path(source), ProjectSettings.globalize_path(dest))
	print("X_SAVE branch=", branch, " stage=", label, " tick=", before.meta.tick,
		" disk=", disk, " rooms=", before.rooms.revision, " file=", dest.get_file())
	return check(copied == OK and FileAccess.get_sha256(source) == FileAccess.get_sha256(dest),
		"archive " + label)


func _door(session: Session, id: String, open: bool) -> bool:
	var room: Dictionary = session.state.world.rooms[id]
	var segment := {"from": F.center(room.inside), "to": F.center(room.outside), "radius": Session.BODY_RADIUS}
	var sweep := session.dispatch("A2", "sweep", segment)
	var ray := session.dispatch("A2", "trace", segment)
	return check(sweep.ok and ray.ok and sweep.value.hit != open and ray.value.clear == open
		and (not open or sweep.value.pos == segment.to), "%s collision/ray open=%s" % [id, open])


func _replay(session: Session, id: String, rev: int, command: String, expected: String, role := F.ROLE) -> bool:
	before = session.state
	var image := session._character(before).duplicate(true)
	var disk := session.revision
	var args := {"character_id": role, "gate_id": id + ":gate", "expected_revision": rev}
	if role.is_empty():
		args.erase("character_id")
	action = {"op": "enter", "args": args, "command_id": command}
	var reply := session.dispatch("RM", "enter", args, command)
	var duplicate := expected == "duplicate"
	return check(reply == (Ports.result("ok", {"duplicate": true}) if duplicate else Ports.result(expected))
		and is_same(session.state, before) and session._character(session.state) == image and session.revision == disk,
		"enter %s rev=%d %s -> %s (no write)" % [id, rev, command, expected])


func _fight(session: Session) -> bool:
	var start := session.state
	var room: Dictionary = start.world.rooms[room_id]
	var total := 10 if room_id == F.FIRST else 11
	var near := 19 if room_id == F.RELIC else 11
	var far := 28 if room_id == F.RELIC else 2
	var y: int = room.gate.y
	var corners := [Vector2(near, y - 4), Vector2(far, y - 4), Vector2(far, y + 5), Vector2(near, y + 5)]
	var corner := 0
	var uids := {}
	var elites := {}
	var victories := []
	var saved := false
	var last_left := total
	if not _door(session, room_id, false):
		return false
	for i in 7200:
		var s := session.state
		var c: Dictionary = s.combat
		if c.status != "active":
			break
		if c.rewound:
			return check(false, "lethal hit during no-rewind route at hp=%s" % before.journal.hp)
		for enemy in c.entities:
			if uids.get(enemy.spawn_index, enemy.uid) != enemy.uid:
				return check(false, "spawn index reused with a different UID")
			if not uids.has(enemy.spawn_index) and enemy.uid in uids.values():
				return check(false, "enemy UID reused by a later reinforcement")
			uids[enemy.spawn_index] = enemy.uid
			if enemy.is_elite:
				elites[enemy.spawn_index] = true
		if c.spawn.left != last_left:
			print("X_WAVE seed=", s.meta.seed, " branch=", branch, " id=", c.encounter_id, " tick=", s.meta.tick,
				" live=", c.entities.size(), " left=", c.spawn.left, " kills=", s.actor.wave_kills, " hp=", s.journal.hp)
			last_left = c.spawn.left
		if s.rooms != start.rooms or c.encounter_id != start.combat.encounter_id \
				or s.actor.kills_total - start.actor.kills_total + c.entities.size() + c.spawn.left != total \
				or uids.size() + c.spawn.left != total or s.journal.events.has(c.encounter_id + ":won") \
				or s.journal.get("settlement", {}) != start.journal.get("settlement", {}) \
				or s.actor.gold - start.actor.gold != s.journal.picked_gold:
			return check(false, "live quota, identity or contact credit diverged before victory")
		# On this route the purse changes only on contact before the last frame.
		# F5 after a pickup also exercises the split between live and opening ledgers.
		if not saved and (s.journal.picked_gold > 0 or i == 600):
			before = s
			action = {"op": "save"}
			if not _ok(session.save(), "F5 mid-battle") or not _reload(session, room_id + "-combat"):
				return false
			saved = true
		var delta: Vector2 = corners[corner] * 64 + Vector2(32, 32) - Vector2(s.nav.pos.x, s.nav.pos.y)
		# Finish the current stride near each corner before turning. Use the
		# same analog stick route in both rooms, mirrored at the opposite gate.
		if delta.length() < 10.0:
			corner = (corner + 1) % corners.size()
		var reply := _step(session, delta.normalized())
		if not reply.ok:
			return false
		for event in reply.events:
			if event.type == "encounter.finished":
				victories.append(event.id)
	var end := session.state
	var encounter: String = start.combat.encounter_id
	var won := encounter + ":won"
	if not check(end.combat.status == "won" and end.journal.hp > 0 and victories == [won]
			and end.rooms.trail == start.rooms.trail + [room_id] and end.rooms.picked == ""
			and end.rooms.revision == start.rooms.revision + 1 and end.rooms.attempts == start.rooms.attempts
			and end.combat.resolved_ids.get(encounter) == "won" and end.combat.cleared_nests.get(room_id) == encounter
			and end.journal.events.has(won) and end.journal.opener.is_empty() and end.combat.checkpoint.is_empty(),
			"one automatic settlement for " + encounter):
		return false
	check(saved and start.actor.kills_total + total == end.actor.kills_total and uids.size() == total
		and end.combat.entities.is_empty() and end.combat.spawn.left == 0 and end.combat.projectiles.is_empty()
		and end.combat.shockwaves.is_empty() and end.combat.arena.is_empty()
		and not end.combat.drops.any(func(d): return d.kind in ["gold", "rough"]), "all enemies and pickups resolved")
	if not _receipt(start, end, total, elites.size()) or not _door(session, room_id, true) or not _reload(session, room_id + "-won"):
		return false
	var first_idle := _step(session)
	return first_idle.ok and check(first_idle.events.is_empty() and session.state.journal.hp == end.journal.hp
		and session.state.journal.settlement == end.journal.settlement and session.state.rooms == end.rooms
		and session.state.actor.gold == end.actor.gold and session.state.actor.cult.feeding == end.actor.cult.feeding,
		"no residual damage or second payout after reading the win")


func _receipt(start: Dictionary, end: Dictionary, total: int, elites: int) -> bool:
	var paid: Dictionary = end.journal.get("settlement", {})
	var coins := range(total).map(func(i): return "%s:%d:0" % [room_id, i])
	var hunts := range(total).map(func(i): return "%s:%d:hunt" % [room_id, i])
	var actor: F.Run = end.actor
	if not check(paid.get("room_id") == room_id and paid.get("encounter_id") == start.combat.encounter_id
			and paid.gold_before == start.actor.gold and paid.gold_before == end.journal.room_gold
			and paid.picked_gold == end.journal.picked_gold and paid.upkeep == start.actor.gu_upkeep_cost()
			and paid.upkeep_due == 0 and paid.net_gold == actor.gold - start.actor.gold
			and paid.net_gold == paid.picked_gold - paid.upkeep and not paid.has("collected_gold")
			and not paid.has("clear_gold") and paid.net_mortal == elites and paid.net_spirit == 0
			and actor.refinement.materials.mortal - start.actor.refinement.materials.mortal == elites
			and end.journal.picked_sources.has_all(hunts)
			and coins.all(func(key): return end.journal.picked_sources.has(key) != end.journal.ground.has(key))
			and end.journal.picked_sources.has_all(start.journal.picked_sources.keys()), "settlement bill " + room_id):
		return false
	print("X_PAID seed=", end.meta.seed, " branch=", branch, " id=", paid.encounter_id, " tick=", end.meta.tick,
		" kills=", actor.wave_kills, " start=", paid.gold_before, " picked=", paid.picked_gold,
		" on_ground=", end.journal.ground.size(), " upkeep=", paid.upkeep, " end=", actor.gold,
		" mortal+=", paid.net_mortal, " pending=", actor.pending_levelups, "/", actor.insight_pending_levels,
		" hp=", end.journal.hp)
	var expected: F.Run = F.actor_copy(defs, start.actor.snapshot())
	var xp := (total + elites) * 5
	expected.gain_xp(xp)
	return check(paid.xp == xp and is_equal_approx(actor.xp, expected.xp) and actor.level == expected.level
		and actor.pending_levelups == expected.pending_levelups and actor.insight_pending_levels == expected.insight_pending_levels
		and paid.pending_upgrades == F.Rewards.Services.pending_upgrades(actor)
		and actor.cult.feeding.battle_serial == start.actor.cult.get("feeding", {}).get("battle_serial", 0) + 1,
		"one meal, kill XP only, pending choices")


func _choose(session: Session) -> bool:
	var fork := session.dispatch("RM", "inspect")
	if not check(fork.ok and fork.value.revision == 2 and fork.value.choices == F.sample("fork", defs).frame.choices
			and fork.value.interactable_gate_id.is_empty(), "both alternatives visible on first clear"):
		return false
	if not _walk(session, 12, 12) or not _walk(session, 14, 12):
		return false
	var s := session.state
	for id in [F.RELIC, F.MINE]:
		var room: Dictionary = s.world.rooms[id]
		var view := session.dispatch("RM", "inspect", {"preview_gate_id": room.gate_id})
		if not check(view.ok and view.value.waypoint == room.outside and view.value.choices == fork.value.choices
				and is_same(s, session.state) and s.rooms.picked == "", "preview " + id) or not _door(session, id, false):
			return false
	var req: Dictionary = F.requests()[branch]
	var other := F.MINE if room_id == F.RELIC else F.RELIC
	var destination: Dictionary = s.world.rooms[room_id]
	if not _replay(session, room_id, 2, req.command_id, "blocked") \
			or not _walk(session, destination.outside.x, destination.outside.y):
		return false
	var near := session.dispatch("RM", "inspect")
	if not check(near.ok and near.value.interactable_gate_id == destination.gate_id, "second gate confirmable") \
			or not _replay(session, other, 2, req.command_id, "blocked"):
		return false
	var entry := _request(session, branch)
	if not _ok(entry, "choose " + branch):
		return false
	s = session.state
	if not check(entry.value == req.reply.value and entry.patch.rooms == req.reply.patch.rooms
			and s.nav.pos == F.center(destination.inside) and s.combat.encounter_id == req.reply.value.encounter_id
			and s.combat.entities.size() == 4 and s.combat.spawn.left == 7 and s.combat.spawn.clock == 0
			and s.combat.drops.is_empty() and s.journal.opener.rooms == s.rooms and s.journal.room_gold == s.actor.gold
			and s.journal.picked_gold == 0 and s.journal.opener.picked_sources == s.journal.picked_sources
			and s.journal.commands.has(req.command_id), "second encounter and opening ledger"):
		return false
	if not _replay(session, room_id, 2, req.command_id, "duplicate") or not _reload(session, branch + "-entry"):
		return false
	var locked := session.dispatch("RM", "inspect")
	return check(locked.ok and locked.value.choices.size() == 1 and locked.value.choices[0].gate_id == destination.gate_id
		and locked.value.choices[0].locked and locked.value.interactable_gate_id.is_empty(), "only the chosen branch remains") \
		and _replay(session, room_id, 2, req.command_id, "stale", "") \
		and _replay(session, room_id, 2, req.command_id, "stale", "other-role") \
		and _replay(session, room_id, 2, req.command_id, "duplicate") \
		and _replay(session, other, 2, "x0-other", "stale") and _replay(session, other, 3, "x0-other", "blocked") \
		and _door(session, other, false)


func _journey(name: String) -> void:
	branch = name
	room_id = F.FIRST
	before = {}
	var session := Session.new(defs, root_path + name + "/")
	session.map_enabled = false
	if not _start(session) or not _fight(session):
		return
	room_id = F.RELIC if name == "relic" else F.MINE
	if not _choose(session) or not _fight(session):
		return
	var s := session.state
	var here: Dictionary = s.world.rooms[room_id]
	var other := F.MINE if room_id == F.RELIC else F.RELIC
	var there: Dictionary = s.world.rooms[other]
	if not _walk(session, here.inside.x, here.inside.y) or not _walk(session, here.outside.x, here.outside.y) \
			or not _walk(session, 14, 12) or not _walk(session, 12, 12) or not _walk(session, 14, 12) \
			or not _walk(session, there.outside.x, there.outside.y):
		return
	if not _door(session, other, false) or not _replay(session, other, 4, "x0-other", "blocked") \
			or not _replay(session, room_id, 2, F.requests()[name].command_id, "duplicate"):
		return
	var gathered := 0
	for key in s.journal.ground:
		if session.state.journal.picked_sources.has(key):
			gathered += s.journal.ground[key].val
	if check(session.state.rooms == s.rooms and session.state.combat.status == "won"
			and session.state.journal.settlement == s.journal.settlement and session.state.actor.gold == s.actor.gold + gathered
			and session.state.actor.kills_total == 21 and session.state.rooms.trail == [F.FIRST, room_id],
			"cleared path remains walkable, unchosen gate stays shut"):
		finished.append(name)
		print("X_COMPLETE seed=0 arena=qingmao difficulty=standard branch=", name, " trail=", s.rooms.trail,
			" attempts=", s.rooms.attempts, " tick=", session.state.meta.tick, " disk=", session.revision)


# B/C: dispatch, receipts, and a real A5 write failure on the first clear.
class RefuseWrite:
	var writes := 0

	func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
		args.writer = func(_path, _bytes):
			writes += 1
			return false
		return A5.resolve(op, state, args)


func _no_write(session: Session, op: String, args: Dictionary, command: String, code: String, value := {}) -> void:
	var current := session.state
	before = current if current.has("rooms") else {}
	action = {"op": op, "args": args.duplicate(true), "command_id": command}
	var image := session._character(current).duplicate(true)
	var disk := session.revision
	var path := session.save_root.path_join("characters/" + F.ROLE + ".v1")
	var digest := "" if session.save_root.is_empty() else FileAccess.get_sha256(path)
	var reply := session.dispatch("RM", op, args, command)
	check(reply == Ports.result(code, value) and args == action.args and is_same(current, session.state)
		and session._character(current) == image and session.revision == disk
		and (session.save_root.is_empty() or (not digest.is_empty() and FileAccess.get_sha256(path) == digest)),
		"%s %s -> %s without publication or save (got %s)" % [op, args, code, reply.code])


func _intent_guards(session: Session, op: String, args: Dictionary) -> void:
	_no_write(session, op, args, "", "bad_input")
	_no_write(session, op, args, " \t", "bad_input")
	_no_write(session, op, args.merged({"command_id": " "}), "", "bad_input")
	_no_write(session, op, args.merged({"command_id": 3}), "", "bad_input")
	_no_write(session, op, args.merged({"command_id": "other"}), "cmd", "bad_input")
	_no_write(session, op, args.merged({"character_id": "other"}), "cmd", "stale")
	_no_write(session, op, args.merged({"option_id": 4}, true), "cmd", "bad_input")
	_no_write(session, op, args.merged({"option_id": ""}, true), "cmd", "bad_input")


func _upgrades() -> void:
	branch = "upgrade"
	room_id = F.FIRST
	var legacy := Session.new(defs, root_path + "legacy/")
	var ops := ["service_options", "service", "choose_upgrade"]
	for op in ops:
		check(legacy.dispatch("RM", op).code == "unmet", op + " without a character")
	if not _ok(legacy.resume(F.ROLE), "legacy slot for RM guards"):
		return
	for op in ops:
		_no_write(legacy, op, {}, "v1", "unsupported")
	var session := _load_sample("fork")
	if session == null or not _reload(session, "fork"):
		return
	var start := session.state
	var actor: F.Run = start.actor
	var groups := Services.pending_upgrades(actor)
	if not check(groups.size() == 2 and groups[0].kind == "levelup" and groups[1].kind == "insight"
			and actor.pending_levelups == 1 and actor.insight_pending_levels == 1, "two pending first-clear choices"):
		return
	var choice: Dictionary = groups[0].choices[0]
	var stat: String = groups[0].option_ids[0]
	var path: String = groups[1].choices[0]
	var insight: String = groups[1].option_ids[0]
	var args := {"option_id": stat}
	var command := "x-stat"
	var original := actor.compute_stats()
	var preview := actor.compute_stats({}, "", choice)
	var gain := actor.preview_level_insight(path)
	var query := {"room_id": "", "in_battle": false, "usable": false, "options": [], "pending_upgrades": groups}
	_no_write(session, "service_options", {}, "", "ok", query)
	for id in ["", F.FIRST, "unknown"]:
		_no_write(session, "service_options", {"room_id": id}, command, "ok", query.merged({"room_id": id}, true))
	_no_write(session, "service_options", {"room_id": 4}, "", "bad_input")
	_no_write(session, "service_options", {"character_id": "other"}, "", "stale")
	var offered := session.dispatch("RM", "service_options")
	offered.value.pending_upgrades[0].choices[0].value = -1
	check(actor.levelup_choices[0] == choice and start.journal.settlement.pending_upgrades == groups,
		"preview exposes neither the actor nor the settlement by reference")
	_intent_guards(session, "choose_upgrade", args)
	_no_write(session, "choose_upgrade", {"option_id": "levelup:2:absent"}, command, "stale",
		{"reason": "该升级选项已失效"})
	_no_write(session, "service", {"room_id": F.FIRST, "option_id": "material:mortal", "expected_revision": 2},
		"non-service", "blocked")
	var capped := Session.new(defs, "")
	capped.state = start.merged({"actor": F.actor_copy(defs, actor.snapshot())}, true)
	capped.state.actor.insight[path] = F.Run.DAO.MAX_INSIGHT
	_no_write(capped, "choose_upgrade", {"option_id": insight}, "full", "unmet", {"reason": "该流派造诣已满"})
	for present in [false, true]:
		var tx := session._begin(start, command)
		tx.next.journal.erase("settlement")
		if present:
			tx.next.journal.settlement = {}
		var chosen := session._choose_upgrade_intent(tx, args)
		check(chosen.ok and tx.next.journal.has("settlement") == present and tx.next.journal.get("settlement", {}).is_empty()
			and tx.next.rooms == start.rooms and tx.next.actor.pending_levelups == 0 and actor.pending_levelups == 1,
			"no settlement invented for an upgrade")
	# Refuse only the physical write. A5 still validates and reconciles the candidate.
	var fault := RefuseWrite.new()
	session.ports.modules.A5 = fault
	_no_write(session, "choose_upgrade", args, command, "io_error", {"save_state": "not_applied", "retryable": true})
	session.ports.modules.A5 = A5
	var concurrent := Session.new(defs, session.save_root)
	if not check(fault.writes == 1 and concurrent.resume(F.ROLE).ok and concurrent.revision == session.revision
			and concurrent._character(concurrent.state) == session._character(start), "failed upgrade leaves the first clear intact"):
		return
	print("X_UPGRADE_IO not_applied writes=", fault.writes, " disk=", session.revision, " retry=", command)
	var picked := _confirmed(session, stat, command, "levelup")
	if picked.is_empty():
		return
	var upgraded: F.Run = session.state.actor
	check(picked.stat == choice.stat and picked.gain == choice.value and preview != original
		and upgraded.compute_stats() == preview and upgraded.pending_levelups == 0 and upgraded.insight_pending_levels == 1
		and picked.pending_upgrades == [groups[1]] and upgraded.insight_offers == actor.insight_offers,
		"level choice immediately changes combat stats and preserves insight")
	print("X_STAT ", stat, " ", original[choice.stat], "->", preview[choice.stat], " pending=1/1->0/1")
	# Same room revision, but another session holds an older disk revision.
	_no_write(concurrent, "choose_upgrade", {"option_id": insight}, "x-insight", "stale")
	picked = _confirmed(session, insight, "x-insight", "insight")
	if picked.is_empty():
		return
	var final: F.Run = session.state.actor
	check(picked.path == path and not picked.skipped and picked.gain == gain.insight_gain
		and picked.marks_gain == gain.marks_gain and final.insight[path] == gain.after
		and final.marks[path] == actor.marks[path] + gain.marks_gain and final.stats_bonus == upgraded.stats_bonus
		and final.pending_levelups == 0 and final.insight_pending_levels == 0 and picked.pending_upgrades.is_empty(),
		"confirmed insight, marks and stat bonus all survive resume")
	print("X_INSIGHT ", insight, " ", actor.insight[path], "->", final.insight[path],
		" marks=", actor.marks[path], "->", final.marks[path], " pending=0/1->0/0")
	_no_write(session, "service_options", {}, "", "ok", query.merged({"pending_upgrades": []}, true))
	# Walk out of the first room and start the next battle with the reloaded actor.
	room_id = F.RELIC
	if not _walk(session, 14, 12) or not _walk(session, 16, 12) or not _ok(_request(session, "relic"), "after upgrades"):
		return
	var s := session.state
	var sim = Adapter.restore(F.actor_copy(defs, s.actor.snapshot()), s.combat, s.nav.pos)
	check(sim != null and sim.cached_stats == final.compute_stats() and s.journal.opener.actor.stats_bonus == final.stats_bonus
		and s.actor.insight == final.insight and s.actor.marks == final.marks, "next live arena receives the saved upgrades")
	_reload(session, "next-battle")


func _confirmed(session: Session, option: String, command: String, label: String, stage := "") -> Dictionary:
	before = session.state
	var old := session._character(before).duplicate(true)
	var disk := session.revision
	var args := {"option_id": option}
	if label != "levelup":
		args.command_id = command
	action = {"op": "choose_upgrade", "args": args, "command_id": command}
	var result := session.dispatch("RM", "choose_upgrade", args, command if label == "levelup" else "")
	if not _ok(result, "confirm " + option):
		return {}
	var s := session.state
	var pending := Services.pending_upgrades(s.actor)
	var settled := session._character(s).duplicate(true)
	var value: Dictionary = result.value.duplicate(true)
	check(value.option_id == option and value.kind == ("levelup" if label == "levelup" else "insight")
		and not value.message.is_empty() and value.pending_upgrades == pending and result.events.is_empty()
		and not result.patch.has("rooms") and result.patch.actor == s.actor.snapshot() and result.patch.journal == s.journal,
		"upgrade receipt and committed UI snapshots " + label)
	check(session.revision == disk + 1 and is_same(s.rooms, before.rooms) and session._character(before) == old
		and s.journal.serial == old.journal.serial + 1 and s.journal.commands == old.journal.commands.merged({command: true})
		and s.journal.settlement == old.journal.settlement.merged({"pending_upgrades": pending}, true)
		and s.actor.gold == old.actor.gold and s.actor.refinement == old.actor.refinement
		and s.actor.cult.feeding == old.actor.cult.feeding and s.actor.xp == old.actor.xp,
		"one command, one disk revision, unchanged previous state " + label)
	result.patch.actor.stats_bonus.clear()
	result.patch.journal.commands.clear()
	result.patch.journal.settlement.clear()
	result.value.pending_upgrades.clear()
	check(session._character(s) == settled, "client edits cannot affect " + label)
	if not _reload(session, label if stage.is_empty() else stage):
		return {}
	_no_write(session, "choose_upgrade", args, command, "ok", {"duplicate": true})
	_no_write(session, "choose_upgrade", {"option_id": option, "character_id": "other"}, command, "stale")
	_no_write(session, "choose_upgrade", {"option_id": option}, command + ":old", "stale", {"reason": "该升级选项已失效"})
	print("X_UPGRADE ", label, " ", option, " gain=", value.gain, " disk=", disk, "->", session.revision,
		" rooms=", s.rooms.revision, " serial=", old.journal.serial, "->", s.journal.serial, " duplicate=ok old=stale")
	return value


func _skip_and_battle() -> void:
	branch = "upgrade"
	room_id = F.FIRST
	var session := _load_sample("mine_outside")
	if session == null:
		return
	var start := session.state
	var groups := Services.pending_upgrades(start.actor)
	var skipped := _confirmed(session, groups[1].skip_id, "x-skip", "skip")
	if skipped.is_empty():
		return
	check(skipped.skipped and skipped.gain == 0 and skipped.marks_gain == 0 and skipped.pending_upgrades == [groups[0]]
		and session.state.actor.insight == start.actor.insight and session.state.actor.marks == start.actor.marks,
		"explicit skip consumes just the insight")
	room_id = F.MINE
	if not _ok(_request(session, "mine"), "battle with pending levelup"):
		return
	_no_write(session, "service_options", {}, "", "ok", {"room_id": "", "usable": false, "in_battle": true,
		"options": [], "pending_upgrades": [groups[0]]})
	_no_write(session, "choose_upgrade", {"option_id": groups[0].option_ids[0]}, "active", "blocked")
	_no_write(session, "choose_upgrade", {"option_id": groups[1].skip_id}, "x-skip", "ok", {"duplicate": true})


# The original journey left two earned upgrades of each kind in the actual
# second-room save. Exercise queue advancement and the new roll on a copy.
func _queued_upgrades() -> void:
	branch = "queued"
	room_id = F.RELIC
	var source := Session.new(defs, root_path + "relic/")
	if not _ok(source.resume(F.ROLE), "reopen live relic victory"):
		return
	var session := Session.new(defs, root_path + "queued/")
	var image := source._character(source.state)
	if not _ok(session._storage("create", F.ROLE, {"snapshot": image}), "copy live relic victory") \
			or not _ok(session.resume(F.ROLE), "load queued upgrades"):
		return
	var groups := Services.pending_upgrades(session.state.actor)
	if not check(groups.size() == 2 and groups[0].count == 2 and groups[1].count == 2, "two real earned choices per kind"):
		return
	for group in groups:
		var option: String = group.option_ids[0]
		var pending := _confirmed(session, option, "queue:" + option, group.kind)
		if pending.is_empty():
			return
		var next := Services.pending_upgrades(session.state.actor)
		var index := 0 if group.kind == "levelup" else 1
		check(next.size() == 2 and next[index].count == 1 and option not in next[index].option_ids
			and pending.pending_upgrades == next and (index == 1 or next[1] == groups[1]),
			"saved next offer cannot be claimed with the old " + group.kind + " button")


# B/C: controlled safety rooms. Capture just the Session -> storage request in
# memory; no file, save validation override or invented encounter history.
class ServiceBuffer extends Session:
	var requests := 0
	var image := {}
	var reject := false

	func _storage(op: String, id: String, args := {}) -> Dictionary:
		if op != "save" or id != state.meta.character_id or args.get("expected_revision") != revision:
			return Ports.result("bad_input")
		requests += 1
		if reject:
			return Ports.result("io_error")
		image = bytes_to_var(var_to_bytes(args.snapshot))
		return Ports.result("ok", {"revision": revision + 1})


# Force a stale RM decision *after* R5 has charged its private actor. Also
# exercise an apparently successful port with a missing or incorrect receipt.
class ClaimFault:
	var mode := "refuse"

	func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
		if mode == "refuse":
			args.expected_revision -= 1
		var result := F.RM.resolve(op, state, args)
		if not result.ok:
			return result
		match mode:
			"empty":
				result.patch.clear()
			"wrong":
				result.patch.rooms.services[args.room_id] = "other"
			"revision":
				result.patch.rooms.revision += 1
			"receipt":
				result.value.option_id = "other"
			"trail":
				result.patch.rooms.trail.pop_back()
		return result


func _service_guards(bridge: ServiceBuffer, args: Dictionary, command: String) -> void:
	var start := bridge.state
	var old := bridge._character(start).duplicate(true)
	_intent_guards(bridge, "service", args)
	_no_write(bridge, "service", {"room_id": room_id, "option_id": args.option_id}, command, "stale")
	for rev in [start.rooms.revision - 1, float(start.rooms.revision), str(start.rooms.revision)]:
		_no_write(bridge, "service", args.merged({"expected_revision": rev}, true), command, "stale")
	_no_write(bridge, "service", args.merged({"room_id": 4}, true), command, "bad_input")
	_no_write(bridge, "service", args.merged({"room_id": ""}, true), command, "bad_input")
	_no_write(bridge, "service", args.merged({"room_id": "c1.r04.b"}, true), command, "blocked")
	_no_write(bridge, "service", args.merged({"option_id": "material:fake"}, true), command, "stale",
		{"reason": "该房没有这个服务选项"})
	_no_write(bridge, "service", args.merged({"option_id": "material:rare"}, true), command, "unmet",
		{"reason": "元石不足"})
	var outside := F.center(start.world.rooms[room_id].outside)
	var uncleared: Array = start.rooms.trail.slice(0, -1)
	for change in [{"nav": start.nav.merged({"pos": outside}, true)},
			{"rooms": start.rooms.merged({"trail": []}, true)},
			{"rooms": start.rooms.merged({"trail": uncleared, "picked": room_id}, true)},
			{"rooms": start.rooms.merged({"picked": "c1.r05.a"}, true)},
			{"combat": {"status": "active"}}]:
		bridge.state = start.merged(change, true)
		_no_write(bridge, "service", args, command, "blocked")
		_no_write(bridge, "service_options", {"room_id": room_id}, "", "ok", {"room_id": room_id, "usable": false,
			"in_battle": change.has("combat"), "options": [], "pending_upgrades": Services.pending_upgrades(start.actor)})
	_no_write(bridge, "service", args.merged({"expected_revision": -1}, true), command, "stale")
	bridge.state = start
	var broken := ClaimFault.new()
	bridge.ports.modules.RM = broken
	var tx := bridge._begin(start, command)
	var refused := bridge._service_intent(tx, args)
	check(refused.code == "stale" and tx.calls == 1 and tx.patch.is_empty() and is_same(tx.next.actor, start.actor)
		and bridge._character(tx.next) == old, "RM rejection after payment discards the actor and leaves no patch")
	for mode in ["empty", "wrong", "revision", "receipt", "trail"]:
		broken.mode = mode
		_no_write(bridge, "service", args, command, "stale")
	bridge.ports.modules.RM = F.RM
	check(bridge.requests == 0 and bridge._character(start) == old, "no invalid service reaches storage")
	bridge.reject = true
	_no_write(bridge, "service", args, command, "io_error")
	bridge.reject = false
	check(bridge.requests == 1 and bridge.image.is_empty(), "storage failure does not publish the payment")


func _service_case(id: String, option: String, seed_value := 0, arena_id := "qingmao") -> void:
	room_id = id
	branch = "service"
	before = {}
	var sample := F.service_room(id, defs, seed_value, arena_id)
	if not check(not sample.is_empty() and not sample.has("save") and sample.rooms.services.is_read_only()
			and sample.rooms.trail.back() == id and sample.rooms.attempts[id] == 1 and sample.journal.settlement.safe,
			"controlled service room " + id):
		return
	var run: F.Run = F.actor_copy(defs, sample.actor)
	var kind := option.get_slice(":", 0)
	if option.ends_with(":rest_essence"):
		run.cult.zhenyuan = run.cult.zuida_zhenyuan - 5.25
	var start := sample.merged({"actor": run}, true)
	var bridge := ServiceBuffer.new(defs, "")
	bridge.state = start
	var old := bridge._character(start).duplicate(true)
	var command := "x-service:" + option
	var args := {"room_id": id, "option_id": option, "expected_revision": start.rooms.revision}
	var pending := Services.pending_upgrades(run)
	var offers := Services.service_options(run, start, id)
	var view := {"room_id": id, "in_battle": false, "usable": true, "pending_upgrades": pending, "options": offers}
	_no_write(bridge, "service_options", {"room_id": id}, "", "ok", view)
	var query := bridge.dispatch("RM", "service_options", {"room_id": id, "command_id": command})
	if not check(query.ok and query.value == view and offers.any(func(o): return o.option_id == option \
			and o.kind == kind and o.room_id == id and o.reason.is_empty() and o.has_all(["label", "cost_desc", "detail"])),
			option + " visible in service preview"):
		return
	query.value.options.clear()
	query.value.pending_upgrades.clear()
	if option == "material:mortal":
		_service_guards(bridge, args, command)
	if kind in ["material", "nurture"]:
		var poor: F.Run = F.actor_copy(defs, old.actor)
		poor.gold = 0
		poor.refinement.materials.mortal = 0
		bridge.state = start.merged({"actor": poor}, true)
		_no_write(bridge, "service", args, command, "unmet", {"reason": "元石不足" if kind == "material" else "需要 1 凡材"})
		bridge.state = start
	before = start
	action = {"op": "service", "args": args, "command_id": command}
	var tx := bridge._begin(start, command)
	var trial := bridge._service_intent(tx, args)
	if not _ok(trial, "private service " + option):
		return
	var actor: F.Run = tx.next.actor
	var value: Dictionary = trial.value
	check(not is_same(actor, run) and tx.patch.rooms == tx.next.rooms and tx.next.rooms.services == {id: option}
		and tx.next.rooms.revision == old.rooms.revision + 1 and tx.next.journal == old.journal
		and bridge._character(start) == old and not start.journal.commands.has(command), "private payment and RM claim " + option)
	check(value.room_id == id and value.option_id == option and value.kind == kind and not value.message.is_empty()
		and value.net_gold == actor.gold - run.gold and value.net_mortal == actor.refinement.materials.mortal - run.refinement.materials.mortal
		and value.net_spirit == actor.refinement.materials.spirit - run.refinement.materials.spirit
		and value.net_zhenyuan == actor.cult.zhenyuan - run.cult.zhenyuan and Services.pending_upgrades(actor) == pending
		and actor.rng.state == run.rng.state and actor.xp == run.xp and actor.level == run.level,
		"net changes agree with both actor snapshots " + option)
	match kind:
		"material":
			check(value.net_gold == -10 and value.net_mortal == 1 and actor.refinement.caravan_buys_wave == run.refinement.caravan_buys_wave, "market purchase")
		"supply":
			check(value.net_gold == -10 and actor.cult.chapter1_light_grants == 1 and value.item_id == "item_ri_little_light_gu",
				"chapter one supply")
		"nurture":
			check(value.net_mortal == -1 and actor.refinement.nurtured_weapons == {"slot_0": true}, "nurture selected slot")
		"event":
			if value.choice_id == "liquor_clue":
				check(value.net_gold == 12 and value.net_mortal == 1 and actor.refinement.partial_recipes.has("qingmao_liquor_clue"),
					"flower wine clue")
			elif value.choice_id == "rest_essence":
				check(value.net_gold == 10 and value.net_zhenyuan == 5.25 and value.message == actor.log.back()
					and "5.25" in value.message, "stone forest actual recovery")
			else:
				check(value.net_spirit == 1 and value.net_mortal == 2 and value.net_zhenyuan == -30, "stone forest pursuit")
	var writes := bridge.requests
	var result := bridge.dispatch("RM", "service", args.merged({"command_id": command}))
	if not _ok(result, "service dispatch " + option):
		return
	var s := bridge.state
	check(result.value == value and result.events.is_empty() and result.patch.rooms == tx.patch.rooms
		and result.patch.actor == actor.snapshot() and result.patch.journal == s.journal and bridge._character(start) == old,
		"dispatch matches direct transaction and leaves the old state untouched")
	check(bridge.image == bridge._character(s) and bridge.revision == 1 and bridge.requests == writes + 1
		and s.journal.commands == {command: true} and s.journal.serial == old.journal.serial + 1
		and s.journal.settlement == old.journal.settlement and bridge.image.rooms.services[id] == option,
		"single in-memory storage request includes paid actor, ledger and claim " + option)
	# Decode the controlled buffer with a fresh actor and replay through the public dispatcher.
	var readback := bridge.image.duplicate(true)
	readback.actor = bridge._restore_actor(readback.actor)
	bridge.state = readback.merged({"world": start.world})
	_no_write(bridge, "service", args, command, "ok", {"duplicate": true})
	_no_write(bridge, "service", args.merged({"character_id": "other"}), command, "stale")
	_no_write(bridge, "service", args, command + ":old", "stale")
	var retry := args.merged({"expected_revision": s.rooms.revision}, true)
	_no_write(bridge, "service", retry, command + ":new", "already_claimed")
	var alternate := offers.filter(func(o): return o.option_id != option)
	if start.world.rooms[id].room_type == "shop_room":
		var unsold := Services.service_options(bridge.state.actor, bridge.state, id)
		check(unsold.size() == alternate.size() and unsold.all(func(o): return o.option_id != option), "only purchased goods retire")
		_no_write(bridge, "service_options", {"room_id": id}, "", "ok", view.merged({"options": unsold}, true))
	elif check(not alternate.is_empty(), "another button for " + option):
		_no_write(bridge, "service", retry.merged({"option_id": alternate[0].option_id}, true), command + ":other", "already_claimed")
		_no_write(bridge, "service_options", {"room_id": id}, "", "ok", view.merged({"usable": false, "options": []}, true))
	check(bridge.requests == writes + 1 and bridge.image == bridge._character(bridge.state), "no save or charge on replay " + option)
	var path := "controlled-%s-%s.var" % [id, option.rsplit(":", true, 1)[-1]]
	var file := FileAccess.open(root_path + path, FileAccess.WRITE)
	if check(file != null, "archive controlled service " + option):
		file.store_var({"before": old.actor, "after": bridge.image.actor, "receipt": value, "rooms": s.rooms, "journal": s.journal})
		file.close()
	print("X_SERVICE controlled seed=", seed_value, " ", arena_id, " ", id, "/1 ", option, " rooms=", old.rooms.revision,
		"->", s.rooms.revision, " gold=", run.gold, "->", actor.gold, " mortal=", run.refinement.materials.mortal, "->",
		actor.refinement.materials.mortal, " spirit=", value.net_spirit, " essence=", value.net_zhenyuan, " ", value.message)


const Gates = Session.Gates
const Grid = Session.Grid
const DT = Session.Tick.DT


func _region_contracts(game: Session) -> void:
	var s := game.state
	var route := Route.build(defs, s.meta.seed, s.meta.start_arena_id)
	var short := F.A1.build({"seed": 0, "generator_version": 2, "start_arena_id": "qingmao", "route": F.route()})
	check(Session.RoomMap.verify(game.ports, s.meta, short, F.route(), Session.BODY_RADIUS).ok,
		"original three-candidate X0 still passes the two-depth probe")
	var id := "c1.r04.a"
	for fault in ["order", "missing", "phantom", "cells", "inlet", "service", "boss"]:
		var world: Dictionary = s.world.duplicate(true)
		var room: Dictionary = world.rooms[id]
		match fault:
			"order":
				world.groups[4].reverse()
			"missing":
				world.groups.erase(10)
			"phantom":
				world.gate_by_cell[Grid.cell_key(room.gate)] = room.gate_id
			"cells":
				room.cells = null
			"inlet":
				room.entry_cells.append(room.outside)
			"service":
				room.service_cell = room.outside
			"boss":
				world.rooms["c1.r10.a"].spawn_cells.resize(4)
		check(Session.RoomMap.verify(game.ports, s.meta, world, route, Session.BODY_RADIUS).code == "blocked",
			"reject invalid full route " + fault)


# Wrap the real ports. In particular, a failed RM.settle below is reached
# only after the native frame, victory, collection and R5 payment succeeded.
class FaultPorts extends Ports:
	var fault := ""
	var trace := []
	var passes := []

	func invoke(target: String, op: String, view: Dictionary, args: Dictionary, command_id: String, stack := []) -> Dictionary:
		var key := target + "." + op
		var reply := super.invoke(target, op, view, args, command_id, stack)
		if not reply.ok or key in QUERIES:
			return reply
		trace.append(key)
		if key == "A8.move" and view.has("gate_pass"):
			passes.append([view.gate_pass, args.to])
		if fault == key:
			return result("blocked")
		if fault == key + ":receipt":
			reply.value.encounter_id += ":old"
		if fault == key + ":patch":
			reply.patch.rooms.revision += 1
		if key == "A4.finish":
			if fault == "outcome":
				reply.events[0].payload.encounter_id = "old"
			if fault == "collection":
				reply.value.ground.pop_back()
		if key == "A8.move" and reply.value.has("auto_enter_room_id"):
			match fault:
				"revision":
					reply.events.back().payload.expected_revision -= 1
				"role":
					reply.events.back().payload.character_id = "other"
				"command":
					reply.events.back().id = "old"
				"nav":
					reply.patch.clear()
				"wrong":
					reply.events.back().payload.room_id = F.FIRST
					reply.value.auto_enter_room_id = F.FIRST
				"event":
					reply.events.clear()
				"value":
					reply.value.erase("auto_enter_room_id")
				"both":
					reply.events.clear()
					reply.value.erase("auto_enter_room_id")
				"foot":
					reply.patch.nav.pos = view.nav.pos
					reply.value.pos = view.nav.pos
		return reply


func _rollback(game: Session, fault: String, call: Callable, reached: String) -> bool:
	var ports := FaultPorts.new()
	var original := game.ports
	ports.modules = original.modules.duplicate()
	ports.fault = fault
	var writer := RefuseWrite.new()
	if fault == "write":
		ports.modules.A5 = writer
	game.ports = ports
	before = game.state
	action = {"fault": fault, "reached": reached}
	var image := game._character(before).duplicate(true)
	var disk := game.revision
	var path := game.save_root.path_join("characters/" + F.ROLE + ".v1")
	var digest := FileAccess.get_sha256(path)
	var reply: Dictionary = call.call()
	game.ports = original
	var code := "io_error" if fault == "write" else ("blocked" if fault == reached else "stale")
	var hit: bool = writer.writes > 0 and reply.value.get("save_state") == "not_applied" \
		and reply.value.get("retryable") == true if fault == "write" else reached in ports.trace
	if reached in ["RM.retreat", "RM.settle"] and before.combat.status == "active":
		hit = hit and "A4.finish" in ports.trace and ports.trace.find("A4.finish") < ports.trace.find(reached)
	var label := "%s %s -> %s after %s" % [room_id, fault, reply.code, ports.trace]
	print("X_ROLLBACK ", label, " disk=", disk)
	return check(hit and not reply.ok and reply.code == code and reply.patch == {} and reply.events == []
		and is_same(game.state, before) and game._character(game.state) == image and game.revision == disk
		and not digest.is_empty() and FileAccess.get_sha256(path) == digest, label)


func _move_to(game: Session, pos: Dictionary) -> Dictionary:
	return game.dispatch("A8", "move", {"to": pos, "radius": Session.BODY_RADIUS})


func _visit(game: Session, room: Dictionary, why: String) -> bool:
	var old := game.state
	var disk := game.revision
	var path := game.dispatch("A2", "path", {"from": old.nav.pos, "to": Grid.center(old.world, room.outside),
		"radius": Session.BODY_RADIUS})
	if not check(not room.has_lock and path.ok, "walk to " + why + " region"):
		return false
	var cells: Array = path.value.cells.duplicate()
	var back := cells.duplicate()
	back.reverse()
	for cell in cells + [room.inside] + back:
		before = game.state
		action = {"visit": why, "cell": cell}
		var to := Grid.center(old.world, cell)
		var step := _move_to(game, to)
		if not check(step.ok and game.state.nav.pos == to and not step.value.has("auto_enter_room_id")
				and not step.events.any(func(e): return e.type == "room.enter_requested") and game.revision == disk
				and game.state.rooms == old.rooms and game.state.combat == old.combat, "walk through " + why):
			return false
		if cell == room.inside:
			_no_write(game, "enter", {"character_id": F.ROLE, "room_id": room.id,
				"expected_revision": old.rooms.revision}, "skip:" + why, "blocked")
	print("X_VISIT ", why, " ", room.id, " unchanged rooms=", old.rooms.revision, " disk=", disk)
	return true


# Only the final cell edge uses Tick. Earlier steps use A8 one cell at a
# time, turning at RM waypoints and crossing floors at the actual exits.
func _approach(game: Session, room: Dictionary, faults := false) -> bool:
	room_id = room.id
	var progress: Dictionary = game.state.rooms
	var disk := game.revision
	var attempt: int = progress.attempts.get(room.id, 0) + 1
	var encounter := Gates.encounter_id(game.state, room.id, attempt)
	var safe: bool = room.room_type in Route.DungeonState.SAFE_POOL
	var call: Callable
	var command := ""
	var destination := {}
	for i in 320:
		before = game.state
		var here: Dictionary = game.dispatch("A1", "locate", {"pos": before.nav.pos}).value.cell
		var sign := game.dispatch("RM", "inspect", {"preview_gate_id": room.gate_id})
		action = {"towards": room.id, "from": here, "step": i}
		if not check(sign.ok and sign.value.has("distance") and sign.value.completed == room.depth - 1
				and not sign.value.chapter_complete and before.rooms == progress and game.revision == disk,
				"on foot to %s from %s: %s" % [room.id, here, sign.code]):
			return false
		if sign.value.interactable_gate_id == room.gate_id:
			if not check(room.has_lock and here == room.outside, "confirmation outside only"):
				return false
			command = "step:" + encounter
			var args := {"to": Grid.center(before.world, room.gate), "radius": Session.BODY_RADIUS,
				"expected_revision": progress.revision}
			call = game.dispatch.bind("A8", "move", args, command)
			destination = Grid.center(before.world, room.inside)
			if faults:
				for fault in ["revision", "role", "command", "wrong", "event", "value", "both", "foot", "nav"]:
					if not _rollback(game, fault, call, "A8.move"):
						return false
			break
		var turn: Dictionary = sign.value.waypoint
		if not check(not turn.is_empty(), "waypoint for " + room.id):
			return false
		var moved: Dictionary
		if turn == here:
			moved = game.dispatch("A8", "cross", {"exit_id": sign.value.exit_id})
		else:
			var dir := Vector2(signi(turn.x - here.x), signi(turn.y - here.y))
			var cell := {"layout": here.layout, "x": here.x + int(dir.x), "y": here.y + int(dir.y)}
			var pos := Grid.center(before.world, cell)
			if not room.has_lock and Gates.contains(room, cell):
				var edge: Vector2 = Vector2(pos.x, pos.y) - dir * (before.world.layouts[here.layout].cell_size * 0.5 + 1.0)
				var near := {"band": pos.band, "x": edge.x, "y": edge.y}
				if not _ok(_move_to(game, near), "one pixel before boundary") or not check(game.state.nav.pos == near
						and game.state.rooms == progress, "no premature selection"):
					return false
				before = game.state
				call = game.step.bind(dir)
				command = "%s:x:%d" % [F.ROLE, before.journal.serial + 1]
				var foot: Vector2 = edge + dir * before.actor.compute_stats().move_speed * DT
				destination = {"band": pos.band, "x": foot.x, "y": foot.y}
				if not check(destination != pos and cell in room.entry_cells, "off-centre physical crossing"):
					return false
				if faults:
					for fault in ["revision", "role", "command", "wrong", "event", "value", "both", "foot", "nav"]:
						if not _rollback(game, fault, call, "A8.move"):
							return false
				if room.depth == 3:
					# Also cross through the public command API and replay the
					# exact same input after the compound transaction commits.
					command = "step:" + encounter
					var args := {"to": destination, "radius": Session.BODY_RADIUS, "expected_revision": progress.revision}
					for wrong in [{"character_id": "other"}, {"expected_revision": -1}]:
						if not check(game.dispatch("A8", "move", args.merged(wrong, true), command).code == "stale"
								and is_same(before, game.state), "stale movement cannot enter"):
							return false
					call = game.dispatch.bind("A8", "move", args, command)
				break
			moved = _move_to(game, pos)
		if not _ok(moved, "directed step") or not check(not moved.value.get("hit", false) and not moved.patch.has("rooms"),
				"ordinary floor " + room.id):
			return false
	if not check(call.is_valid(), "reached actual entrance " + room.id):
		return false
	if faults:
		var op := "RM.settle" if safe else "A4.start"
		for fault in ["RM.enter:patch", op, op + ":receipt", "write"]:
			if not _rollback(game, fault, call, "RM.enter" if fault.begins_with("RM.enter") else op):
				return false
	before = game.state
	action = {"op": "enter", "room_id": room.id, "attempt": attempt, "command": command}
	var original := game.ports
	var ports := FaultPorts.new()
	ports.modules = original.modules
	game.ports = ports
	var entry: Dictionary = call.call()
	game.ports = original
	if not _ok(entry, "entry " + encounter):
		return false
	var s := game.state
	if command.begins_with("step:"):
		check(call.call().value.get("duplicate") == true and is_same(game.state, s), "replay crossing")
	var expected := ["A8.move", "RM.enter"]
	if room.has_lock:
		expected.append_array(["A8.move", "A8.move"])
	expected.append("RM.settle" if safe else "A4.start")
	expected.append("A5.save")
	var passes := [[room.gate_id, Grid.center(s.world, room.outside)], [room.gate_id, destination]] if room.has_lock else []
	var signals: Array = entry.events.filter(func(e): return e.type == "room.enter_requested")
	if not check(ports.trace == expected and ports.passes == passes and not s.has("gate_pass")
			and entry.value.get("room_id") == room.id and entry.value.get("encounter_id") == encounter
			and entry.value.get("auto_enter_room_id", "") == room.id
			and (not room.has_lock or (entry.value.pos == destination and not entry.value.hit))
			and signals.size() == 1 and signals.all(func(e): return s.journal.events.has(e.id))
			and s.nav.pos == destination and s.rooms.revision == progress.revision + 1 + int(safe)
			and s.rooms.attempts.get(room.id) == attempt and s.journal.commands.has(command)
			and s.journal.commands.size() == before.journal.commands.size() + 1 and game.revision == disk + 1,
			"single transaction %s trace=%s foot=%s expected=%s" % [encounter, ports.trace, s.nav.pos, destination]):
		return false
	print("X_ENTRY ", branch, " ", encounter, " ", room.room_type, " lock=", room.has_lock, " foot=", destination,
		" disk=", game.revision, " rooms=", s.rooms.revision, " trace=", ports.trace)
	if safe:
		var receipt: Dictionary = s.journal.settlement
		return check(s.rooms.trail == progress.trail + [room.id] and s.rooms.picked == "" and entry.value.safe
			and is_same(s.combat, before.combat) and s.journal.opener == {} and receipt.encounter_id == encounter
			and receipt.safe and receipt.picked_gold == 0 and not receipt.has("collected_gold") and receipt.xp == 0
			and receipt.upkeep == 0 and s.actor.gold == before.actor.gold and receipt.net_gold == 0
			and s.journal.hp == before.journal.hp and not s.combat.resolved_ids.has(encounter)
			and s.actor.cult.feeding.battle_serial == before.actor.cult.feeding.battle_serial
			and not s.journal.events.has(encounter + ":won"), "safe visit without automatic rewards " + room.id)
	return check(s.rooms.picked == room.id and s.rooms.trail == progress.trail and s.combat.status == "active"
		and s.combat.encounter_id == encounter and s.combat.elapsed == 0 and s.combat.drops.is_empty()
		and s.journal.picked_gold == 0 and s.journal.room_gold == s.actor.gold
		and (s.journal.opener.is_empty() or s.journal.opener.nav == s.nav)
		and game.dispatch("RM", "inspect").value.can_retreat, "new battle " + encounter)


# A controlled, local ArenaSim hit. Keep the real adapter, contact processing,
# finish, RM and disk writes; Session.step supplies the timed reinforcement gaps.
func _native(game: Session, ids: Array, touch := false, lethal := false, change := false) -> Dictionary:
	var command := "native:%d" % [game.state.journal.serial + 1]
	var tx := game._begin(game.state, command)
	var s: Dictionary = tx.next
	if change:
		# A controlled impact at the upper brittle shortcut also exercises
		# terrain.changed -> A3.reflow and its event IDs in this candidate.
		var rock := {"layout": "ferry4", "x": 27, "y": 4}
		var dug := game._apply(tx, "A2", "dig", {"cells": [rock], "from": Grid.center(s.world, rock)})
		if not dug.ok:
			return dug
		var water := game._apply(tx, "A3", "set_gate", {"mode": "down"})
		if not water.ok:
			return water
	s.actor = game._restore_actor(s.actor.snapshot())
	var restored := Adapter.restore(s.actor, s.combat, s.nav.pos)
	if restored == null:
		return Ports.result("stale")
	var sim := Session.Tick.RoomArena.new(restored, s.rooms.picked, s.journal.picked_sources)
	var frame := Adapter.new()
	var view := game._view(s, true)
	frame.begin(sim, view, game.ports.services(view))
	frame.move_player = Session.Tick._move.bind(game, tx)
	for e in sim.enemies.duplicate():
		if e.id in ids:
			if touch:
				e.pos = sim.player_pos
			sim._damage_enemy(e, 5000.0, false, false, "moon", 0.0, 0.0, e.pos)
	if touch:
		F.Pickups.tick_pickups(sim, DT)
	if lethal:
		sim.invuln_timer = 0.0
		sim._hurt_player(100000, sim.player_pos, false)
	var step := Session.Tick._finish_frame(game, tx, sim, frame)
	if not step.ok:
		return step
	if lethal and not check(sim.player_dead and s.journal.hp <= 0 and (ids.is_empty() or s.combat.entities == []),
			"lethal frame before adjudication " + command):
		return Ports.result("unmet")
	return game._commit(tx, step.value, command)


func _contact(game: Session, enemy: Dictionary, amount: int) -> bool:
	before = game.state
	action = {"touch": enemy.spawn_index, "gold": amount}
	var key := "%s:%d:" % [room_id, enemy.spawn_index]
	if not _ok(_native(game, [enemy.id], true), "same-frame contact"):
		return false
	var s := game.state
	print("X_CONTACT ", s.combat.encounter_id, " spawn=", enemy.spawn_index, " actor=", s.actor.gold - before.actor.gold,
		" ledger=", s.journal.picked_gold - before.journal.picked_gold, " fruit=", s.journal.picked_sources.has(key + "1"))
	var fallback := before.merged({"journal": before.journal.duplicate(true)}, true)
	return check(s.combat.status == "active" and s.actor.gold - before.actor.gold == amount
		and s.journal.picked_gold - before.journal.picked_gold == amount and Adapter.kill_gold(enemy) == amount
		and s.journal.picked_sources.has(key + "0") and (not enemy.is_elite or s.journal.picked_sources.has(key + "1"))
		and not s.combat.drops.any(func(d): return d.spawn_index == enemy.spawn_index)
		and game._record_contacts(fallback, s.combat) and fallback.journal.picked_gold == s.journal.picked_gold
		and s.journal.picked_sources.has_all(fallback.journal.picked_sources.keys()), "contact source " + key)


func _rewind_case(game: Session, opening: Dictionary, ids := []) -> bool:
	var logbook: Dictionary = opening.journal.opener
	var c: Dictionary = opening.combat
	var expected = game._restore_actor(logbook.actor)
	if not check(Adapter.cicada_cost(expected, c.checkpoint.uses),
			"one cicada cost"):
		return false
	before = game.state
	action = {"lethal": true, "ids": ids}
	var reply := _native(game, ids, false, true, true)
	if not _ok(reply, "rewind"):
		return false
	var s := game.state
	if not check(reply.value.get("rewound") == true and s.combat.rewound and s.combat.status == "active"
			and reply.value.get("remaining") == c.entities.size() + c.spawn.left
			and s.combat.encounter_id == c.encounter_id and s.rooms == opening.rooms and s.combat.entities == c.entities
			and s.combat.spawn == c.spawn and s.combat.drops == c.drops and s.combat.next_uid >= before.combat.next_uid
			and s.combat.checkpoint == {} and s.journal.opener == {} and s.actor.snapshot() == expected.snapshot()
			and s.nav == logbook.nav and s.journal.hp == logbook.hp and s.terrain == logbook.terrain and s.water == logbook.water
			and s.journal.motion == logbook.motion and s.journal.cooldowns.size() == logbook.cooldowns.size()
			and logbook.cooldowns.keys().all(func(k): return s.journal.cooldowns.get(k) == s.meta.tick + maxi(
				0, logbook.cooldowns[k] - logbook.tick))
			and s.journal.picked_gold == logbook.picked_gold and s.journal.room_gold == logbook.room_gold
			and s.journal.picked_sources == logbook.picked_sources and s.journal.events.has(c.encounter_id + ":rewind")
			and s.journal.events.has_all(before.journal.events.keys()) and s.journal.commands.has_all(before.journal.commands.keys())
			and not s.combat.resolved_ids.has(c.encounter_id) and not s.journal.events.has(c.encounter_id + ":won"),
			"restore exact opening and source ledger without losing history"):
		return false
	print("X_REWIND ", c.encounter_id, " sources=", before.journal.picked_sources.size(), "->", s.journal.picked_sources.size(),
		" gold=", before.actor.gold, "->", s.actor.gold, " uses=", s.actor.cicada_uses, " uid=", s.combat.next_uid)
	return _ok(game.save(), "F5 rewound") and _reload(game, room_id + "-rewound")


func _retry(game: Session, opening: Dictionary, outcome: String) -> bool:
	var camp := game.state
	var old: Dictionary = opening.combat
	var id: String = old.room_id
	var room: Dictionary = camp.world.rooms[id]
	# Kill XP can advance the queues without a win. Only the current offers
	# may change on the last receipt; leaving the first room creates none.
	var receipt: Dictionary = opening.journal.get("settlement", {})
	var pending := Services.pending_upgrades(camp.actor)
	if not receipt.is_empty():
		receipt = receipt.merged({"pending_upgrades": pending}, true)
	if not check(camp.journal.has("settlement") == opening.journal.has("settlement")
			and camp.journal.get("settlement", {}) == receipt, "previous receipt and current offers after " + outcome):
		return false
	var sign := game.dispatch("RM", "inspect")
	if not check(sign.ok and sign.value.retry and not sign.value.can_retreat and sign.value.choices.size() == 1
			and sign.value.choices[0].gate_id == room.gate_id and camp.rooms.picked == id
			and camp.rooms.trail == opening.rooms.trail and camp.rooms.attempts == opening.rooms.attempts
			and camp.rooms.services == opening.rooms.services
			and camp.rooms.revision == opening.rooms.revision + 1 and camp.combat.status == outcome
			and camp.combat.resolved_ids.get(old.encounter_id) == outcome and camp.nav.pos == camp.world.sites[camp.nav.last_camp].pos
			and camp.actor.cult.get("feeding", {}).get("battle_serial", 0) == opening.actor.cult.get("feeding", {}).get("battle_serial", 0)
			and (outcome != "defeat" or camp.journal.hp == ceilf(camp.actor.compute_stats().max_hp * 0.5)),
			"only original room remains retryable after " + outcome):
		return false
	var attempt: int = camp.rooms.attempts[id]
	if not _reload(game, "%s-%s-%d" % [id, outcome, attempt]) or not _approach(game, room):
		return false
	var s := game.state
	var late := game.ports.invoke("RM", "settle", game._view(s), {"room_id": id, "expected_revision": s.rooms.revision,
		"encounter_id": old.encounter_id}, "late")
	print("X_RETRY ", old.encounter_id, " ", outcome, " -> ", s.combat.encounter_id, " hp=", s.journal.hp,
		" old=", late.code, " sources=", s.journal.picked_sources.size())
	return check(late.code == "stale" and s.rooms.attempts[id] == attempt + 1 and s.combat.spawn == old.spawn
		and s.combat.entities.map(func(e): return [e.kind, e.home, e.max_hp, e.spawn_index]) ==
			old.entities.map(func(e): return [e.kind, e.home, e.max_hp, e.spawn_index])
		and s.journal.get("settlement", {}) == receipt and Services.pending_upgrades(s.actor) == pending
		and s.actor.level == camp.actor.level and s.actor.xp == camp.actor.xp
		and s.actor.refinement.materials == camp.actor.refinement.materials
		and s.journal.picked_sources == camp.journal.picked_sources and s.actor.gold == camp.actor.gold,
		"retry preserves plan and collected loot only")


# Drain both queues through the newly earned level on a copy of the retreat.
# The original retry keeps its unspent offers, combat stats and loot ledger.
func _camp_upgrades(opening: Dictionary, camp: Dictionary) -> bool:
	before = camp
	action = {"op": "service_options"}
	var actor: F.Run = camp.actor
	var expected: F.Run = F.actor_copy(defs, opening.actor.snapshot())
	expected.gain_xp(10)
	var groups := Services.pending_upgrades(expected)
	if not check(actor.level == opening.actor.level + 1 and actor.level == expected.level and actor.xp == expected.xp
			and actor.pending_levelups == opening.actor.pending_levelups + 1
			and actor.insight_pending_levels == opening.actor.insight_pending_levels + 1
			and actor.gold == opening.actor.gold + 2
			and actor.refinement.materials.mortal == opening.actor.refinement.materials.mortal + 1
			and camp.journal.picked_sources.has_all([room_id + ":0:hunt", room_id + ":0:0", room_id + ":0:1"])
			and groups.size() == 2 and Services.pending_upgrades(actor) == groups and camp.journal.settlement.pending_upgrades == groups,
			"elite XP and loot retained; existing queue heads do not reroll"):
		return false
	print("X_CAMP ", camp.combat.encounter_id, " receipt=", camp.journal.settlement.encounter_id,
		" level=", opening.actor.level, "->", actor.level, " gold=", opening.actor.gold, "->", actor.gold,
		" pending=", actor.pending_levelups, "/", actor.insight_pending_levels, " feeding=", actor.cult.feeding.battle_serial)
	var copy := Session.new(defs, root_path + "camp-upgrades/")
	if not _ok(copy._storage("create", F.ROLE, {"snapshot": copy._character(camp)}), "copy retreat") \
			or not _ok(copy.resume(F.ROLE), "resume retreat for upgrades"):
		return false
	for group in groups:
		for i in group.count:
			var current: F.Run = copy.state.actor
			var pending := Services.pending_upgrades(current)
			_no_write(copy, "service_options", {}, "", "ok", {"room_id": "", "in_battle": false,
				"usable": false, "options": [], "pending_upgrades": pending})
			var level: int = actor.level - group.count + 1 + i
			var stage := "camp-%s-%d" % [group.kind, level]
			if not check(not pending.is_empty() and pending[0].kind == group.kind and pending[0].count == group.count - i
					and not pending[0].option_ids.is_empty() and pending[0].option_ids[0].begins_with("%s:%d:" % [group.kind, level]),
					"next earned choice " + stage):
				return false
			var choice = pending[0].choices[0]
			var paid := _confirmed(copy, pending[0].option_ids[0], stage, group.kind, stage)
			if paid.is_empty():
				return false
			var after: F.Run = copy.state.actor
			if group.kind == "levelup":
				if not check(after.compute_stats() == current.compute_stats({}, "", choice)
						and after.insight_pending_levels == current.insight_pending_levels, "stat applied once " + stage):
					return false
			elif not check(paid.gain > 0 and after.insight[choice] == current.preview_level_insight(choice).after,
					"insight applied once " + stage):
				return false
	return check(copy.state.actor.pending_levelups == 0 and copy.state.actor.insight_pending_levels == 0
		and copy.state.journal.settlement.pending_upgrades == [] and copy.state.rooms == camp.rooms
		and copy.state.journal.picked_sources == camp.journal.picked_sources, "all camp upgrades spent without room rewards")


func _retreat(game: Session, fast := false) -> Dictionary:
	var s := game.state
	var args := {"character_id": F.ROLE, "room_id": room_id, "encounter_id": s.combat.encounter_id,
		"expected_revision": s.rooms.revision, "confirmed": true}
	var command: String = "retreat:" + s.combat.encounter_id
	if fast:
		return game.dispatch("A8", "fast", args.merged({"site": "D3"}), command)
	return game.dispatch("RM", "retreat", args, command)


class IndexFault:
	var conflict := false
	var writes := 0

	func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
		var role := A5._role_path(args.root, args.character_id)
		var read := func(path):
			var bytes := FileAccess.get_file_as_bytes(path)
			if conflict and path == role:
				var image := A5._decode(bytes)
				if image.revision == args.expected_revision + 1:
					image.journal.commands["different-command"] = true
					return A5._encode(image)
			return bytes
		var write := func(path, bytes):
			if path.ends_with("index.v1.tmp"):
				return false
			writes += 1
			return A5._write_raw(path, bytes, {})
		return A5.resolve(op, state, args.merged({"io": {"read": read, "write": write}}))


func _failure_cases() -> void:
	branch = "faults"
	room_id = F.FIRST
	before = {}
	var game := _load_sample("outside")
	if game == null:
		return
	var request: Dictionary = F.requests().first
	var enter := game.dispatch.bind("RM", "enter", request.args, request.command_id)
	for fault in ["A8.move", "A4.start", "A4.start:receipt", "write"]:
		if not _rollback(game, fault, enter, "A8.move" if fault == "A8.move" else "A4.start"):
			return
	# Lose the acknowledgement after the role reached disk. Simulate an
	# ambiguous comparison read only; recovery must use the real saved bytes.
	before = game.state
	var disk := game.revision
	var image := game._character(before).duplicate(true)
	var index := IndexFault.new()
	index.conflict = true
	game.ports.modules.A5 = index
	var uncertain: Dictionary = enter.call()
	game.ports.modules.A5 = A5
	if not check(uncertain.code == "io_error" and uncertain.value.get("requires_reload") == true
			and uncertain.value.get("save_state") == "unknown" and uncertain.patch == {} and uncertain.events == []
			and index.writes == 1 and game.step().code == "io_error" and game.swap_control().code == "io_error"
			and enter.call().code == "io_error" and game.save().code == "io_error" and game.dispatch("RM", "inspect").ok
			and game.revision == disk and is_same(game.state, before) and game._character(game.state) == image,
			"unknown disposition freezes even non-durable actions"):
		return
	if not _ok(game.resume(F.ROLE), "explicit recovery") or not check(game.revision == disk + 1
			and enter.call().value.get("duplicate") == true and game.state.combat.status == "active",
			"committed entry acknowledged exactly once"):
		return
	var opening := game.state
	var ordinary: Dictionary = opening.combat.entities.filter(func(e): return not e.is_elite).front()
	var another: Dictionary = opening.combat.entities.filter(func(e): return e.id != ordinary.id).front()
	var amount := Adapter.kill_gold(another)
	if not _contact(game, ordinary, 1) or not _ok(_native(game, [another.id]), "uncollected drop") \
			or not check(not game.state.combat.drops.is_empty() and game.state.journal.picked_gold == 1,
				"coins on ground have no ledger entry") or not _ok(game.save(), "save mixed drops") \
			or not _reload(game, "ground"):
		return
	var s := game.state
	var cmd: String = "retreat:" + s.combat.encounter_id
	var args := {"confirmed": true, "character_id": F.ROLE, "expected_revision": s.rooms.revision}
	_no_write(game, "retreat", args, "", "bad_input")
	_no_write(game, "retreat", args.merged({"confirmed": false}, true), cmd, "blocked")
	for bad in [{"room_id": F.MINE}, {"gate_id": F.MINE + ":gate"}, {"encounter_id": "old"},
			{"expected_revision": 0}, {"character_id": "other"}]:
		_no_write(game, "retreat", args.merged(bad, true), cmd, "stale")
	game.map_enabled = false
	var leave := _retreat.bind(game)
	for fault in ["A4.finish", "RM.retreat", "RM.retreat:patch", "RM.retreat:receipt", "A8.return_camp", "write"]:
		if not _rollback(game, fault, leave, fault.get_slice(":", 0)):
			return
	index = IndexFault.new()
	game.ports.modules.A5 = index
	var done: Dictionary = leave.call()
	game.ports.modules.A5 = A5
	if not _ok(done, "retreat while map disabled") or not check(index.writes == 1 and done.value.get("index_pending")
			and game.state.actor.gold == s.actor.gold and game.state.journal.picked_sources == s.journal.picked_sources
			and done.events.map(func(e): return e.type) == ["encounter.finished", "nav.arrived"]
			and game.dispatch("RM", "retreat", args, cmd).value.get("duplicate") == true,
			"durable role, pending catalogue: no second charge") or not _retry(game, opening, "retreat"):
		return
	opening = game.state
	var same: Dictionary = opening.combat.entities[ordinary.spawn_index]
	if not _ok(_native(game, [same.id], true), "retry claimed native drop") or not check(
			game.state.actor.gold == opening.actor.gold and game.state.actor.xp == opening.actor.xp
			and game.state.journal.picked_gold == 0 and not game.state.combat.drops.any(func(d): return d.kind == "gold"),
			"same source cannot give gold or XP twice") or not _contact(game, opening.combat.entities[another.spawn_index], amount):
		return
	game.map_enabled = true
	var preview := game.dispatch("A8", "preview_fast", {"site": "D3"})
	if not check(preview.ok and preview.value.requires_confirmation and game.dispatch("A8", "fast", {"site": "D3"}).code == "unmet",
			"fast withdrawal requires confirmation") or not _rollback(game, "A8.fast", _retreat.bind(game, true), "A8.fast") \
			or not _ok(_retreat(game, true), "fast withdrawal") or not _retry(game, opening, "retreat"):
		return
	opening = game.state
	# The second retry uses the other kill path (A3 -> A4.hit). Its coins
	# must not reappear on the floor for end-of-battle collection.
	for i in 100:
		var ids: Array = game.state.combat.entities.filter(func(e): return e.spawn_index in [
			ordinary.spawn_index, another.spawn_index]).map(func(e): return e.id)
		if ids.is_empty():
			break
		var tx := game._begin(game.state, "shock:%d" % i)
		var hit := game._apply(tx, "A4", "hit", {"entity_ids": ids, "kind": "lightning"})
		if not _ok(hit, "environmental kill") or not _ok(game._commit(tx, hit.value), "accept environmental hit"):
			return
	if not check(game.state.combat.entities.size() == 2 and game.state.combat.drops == [] and game.state.journal.picked_gold == 0,
			"old environmental drops suppressed") or not _to_last(game):
		return
	var ids := [game.state.combat.entities.front().id]
	if not _rewind_case(game, opening, ids) or not _to_last(game):
		return
	var death := _native.bind(game, [game.state.combat.entities.front().id], false, true, true)
	for fault in ["RM.retreat", "A8.return_camp", "write"]:
		if not _rollback(game, fault, death, fault):
			return
	var defeat: Dictionary = death.call()
	if not _ok(defeat, "second simultaneous death") or not check(defeat.value.get("outcome") == "defeat"
			and game.state.actor.cicada_uses == 1 and not game.state.journal.has("settlement")
			and game.state.terrain.revision == opening.terrain.revision + 1 and game.state.water.gate == "down",
			"second death pays no clear and spends no second life") or not _retry(game, opening, "defeat"):
		return
	print("X_BC failures: unknown->resume, index_pending, retreat/fast/defeat, simultaneous death, retry=",
		game.state.combat.encounter_id, " disk=", game.revision)
	finished.append("faults")


func _to_last(game: Session, boss_last := false) -> bool:
	for i in 1200:
		before = game.state
		var c: Dictionary = before.combat
		var targets: Array = c.entities.filter(func(e): return not (boss_last and e.is_boss))
		if c.spawn.left == 0 and (targets.is_empty() if boss_last else targets.size() == 1):
			return check(c.status == "active" and c.entities.size() == 1 and c.entities[0].is_boss == boss_last
				and not game.dispatch("RM", "inspect").value.chapter_complete, "last enemy still blocks clear " + room_id)
		action = {"batch": i, "left": c.spawn.left, "alive": c.entities.size()}
		if not targets.is_empty():
			if not _ok(_native(game, targets.map(func(e): return e.id)), "native controlled kills"):
				return false
		elif not _step(game).ok:
			return false
		if game.state.combat.status != "active":
			break
	return check(false, "no final foe in " + room_id)


func _service_live(game: Session, room: Dictionary) -> bool:
	var offered := game.dispatch("RM", "service_options", {"room_id": room.id})
	if not check(offered.ok and offered.value.usable, "service at actual entry " + room.id):
		return false
	var options: Array = offered.value.options.filter(func(o): return o.reason.is_empty())
	if not check(not options.is_empty(), "affordable service " + room.id):
		return false
	var claim := {"character_id": F.ROLE, "option_id": options[0].option_id, "room_id": room.id,
		"expected_revision": game.state.rooms.revision}
	var command: String = "buy:" + room.id
	before = game.state
	action = claim
	var paid := game.dispatch("RM", "service", claim, command)
	if not _ok(paid, "live service") or not check(game.state.rooms.services.get(room.id) == claim.option_id
			and game.state.actor.gold == before.actor.gold + paid.value.net_gold, "charge once"):
		return false
	var choices: Array = offered.value.pending_upgrades
	if not choices.is_empty():
		var upgrade := {"character_id": F.ROLE, "option_id": choices[0].option_ids[0]}
		if not _ok(game.dispatch("RM", "choose_upgrade", upgrade, "upgrade:" + room.id), "live upgrade"):
			return false
	if not _reload(game, room.id + "-service"):
		return false
	var disk := game.revision
	var remaining: Dictionary = game.dispatch("RM", "service_options", {"room_id": room.id}).value
	return check(game.dispatch("RM", "service", claim, command).value.get("duplicate") == true and game.revision == disk
			and remaining.usable == (room.room_type == "shop_room")
			and remaining.options.all(func(o): return o.option_id != claim.option_id),
			"claimed across reload " + room.id)


func _chapter(n: int) -> void:
	branch = "chapter-%d" % n
	before = {}
	var game := Session.new(defs, root_path + branch + "/")
	game.map_enabled = false
	var template := F.TEMPLATE.duplicate()
	if n == 17:
		template.start_arena_id = "stone_forest"
		template.char_id = "character_ri_bai_ning_bing"
	var plan := "abbbaaaaaa" if n == 0 else "abaaaaaaaa"
	if not _ok(game.create(F.ROLE, n, template), branch + " new role"):
		return
	if n == 0:
		_region_contracts(game)
		room_id = "c1.r04.a"
		if not _ok(game.dispatch("A8", "cross", {"exit_id": "well_up_surface"}), "early descent") \
				or not _visit(game, game.state.world.rooms[room_id], "future") \
				or not _ok(game.dispatch("A8", "cross", {"exit_id": "well_up"}), "return to first route"):
			return
	for d in range(1, 11):
		var room: Dictionary = game.state.world.rooms["c1.r%02d.%s" % [d, plan[d - 1]]]
		if not _approach(game, room, (d in [4, 5] and n == 0) or d == 6):
			return
		var opened := game.state
		if room.room_type in Route.DungeonState.SAFE_POOL:
			if not _reload(game, room.id + "-safe") or not _service_live(game, room):
				return
			if n == 0 and d == 4 and not _visit(game, opened.world.rooms["c1.r04.a"], "unchosen"):
				return
			if n == 0 and d == 6 and not _visit(game, room, "cleared"):
				return
		else:
			if d == 5 and n == 0:
				var prior: Dictionary = opened.journal.settlement.duplicate(true)
				if not _contact(game, opened.combat.entities.front(), 2) or not _ok(_retreat(game), "bank elite loot"):
					return
				var camp := game.state
				if not check(opened.journal.settlement == prior, "retreat leaves the opening receipt untouched") \
						or not _retry(game, opened, "retreat") or not _camp_upgrades(opened, camp):
					return
				var retry := game.state
				var first: Dictionary = retry.combat.entities.front()
				before = retry
				action = {"touch": first.spawn_index, "gold": 0}
				if not _ok(_native(game, [first.id], true), "repeat elite kill") or not check(
						game.state.journal.picked_sources == retry.journal.picked_sources and game.state.journal.picked_gold == 0
						and game.state.actor.xp == retry.actor.xp and game.state.actor.gold == retry.actor.gold
						and game.state.actor.level == retry.actor.level
						and game.state.actor.refinement.materials == retry.actor.refinement.materials
						and Services.pending_upgrades(game.state.actor) == Services.pending_upgrades(retry.actor)
						and game.state.journal.hp == retry.journal.hp and game.state.combat.drops == [],
						"no repeat XP, materials, coin or fruit from the same elite"):
					return
			if d == 6 and n == 17:
				if not _reload(game, room.id + "-open") or not _visit(game, room, "active") \
						or not _ok(_retreat(game), "open retreat") \
						or not _retry(game, opened, "retreat"):
					return
			if d == 10:
				if not _reload(game, "boss-opening"):
					return
				if n == 0:
					if not _contact(game, opened.combat.entities.back(), 8) or not _ok(game.save(), "F5 after boss contact") \
							or not _reload(game, "escorts") or not _rewind_case(game, opened) \
							or not _contact(game, opened.combat.entities.back(), 8):
						return
				else:
					if not _to_last(game, true) or not _ok(game.save(), "F5 boss alone") or not _reload(game, "boss-alone"):
						return
					var lost := _native(game, [game.state.combat.entities[0].id], false, true)
					if not _ok(lost, "boss tie") or not check(lost.value.get("outcome") == "defeat"
							and lost.patch.has_all(["actor", "journal", "rooms", "nav"]) and game.state.rooms.trail.size() == 9
							and game.state.combat.spawn.boss_defeated and not game.dispatch("RM", "inspect").value.chapter_complete,
							"dead player cannot win the chapter") or not _retry(game, opened, "defeat"):
						return
			if not _to_last(game, d == 10 and n == 17):
				return
			var last := _native.bind(game, [game.state.combat.entities[0].id], false, false, d == 10 and n == 0)
			if d == 10 and n == 0:
				for fault in ["outcome", "collection"]:
					if not _rollback(game, fault, last, "A4.finish"):
						return
				for fault in ["RM.settle", "RM.settle:patch", "RM.settle:receipt", "write"]:
					if not _rollback(game, fault, last, "RM.settle"):
						return
			var win: Dictionary = last.call()
			if not _ok(win, "last foe " + room.id) or not check(win.value.get("chapter_complete") == (d == 10)
					and win.value.completed == d and game.state.combat.status == "won"
					and game.state.journal.settlement.encounter_id == game.state.combat.encounter_id
					and game.state.journal.settlement.picked_gold == game.state.journal.picked_gold, "win receipt"):
				return
			if d == 10:
				var paid: Dictionary = game.state.journal.settlement
				var battle: Dictionary = game.state.combat
				var ledger: Dictionary = game.state.journal
				var keys := range(6).map(func(i): return "%s:%d:0" % [room.id, i])
				var left := 0
				for key in keys:
					left += ledger.ground.get(key, {}).get("val", 0)
				if not check(battle.spawn.boss_defeated and battle.spawn.boss_spawned and battle.spawn.cursor == 5
						and battle.spawn.left == 0 and battle.entities == [] and game.state.journal.hp > 0
						and keys.all(func(key): return ledger.picked_sources.has(key) != ledger.ground.has(key))
						and paid.picked_gold == (8 if n == 0 else 0) and left >= (5 if n == 0 else 13)
						and paid.net_gold == paid.picked_gold - paid.upkeep and paid.net_spirit == (1 if n == 0 else 0),
						"six distinct sources; boss material once, money only on contact"):
					return
				print("X_BOSS ", battle.encounter_id, " picked=", paid.picked_gold, " ground=", left,
					" upkeep=", paid.upkeep, " net=", paid.net_gold)
		var s := game.state
		var same := _move_to(game, s.nav.pos)
		if not check(same.ok and same.events == [] and game.state.rooms == s.rooms and s.rooms.trail.size() == d
				and s.rooms.trail.back() == room.id and s.rooms.picked == "" and s.journal.settlement.room_id == room.id
				and game.state.actor.gold == s.actor.gold, "no reentry or payment at rest"):
			return
	# The last stationary move is not a save point: reload the actual win.
	var won := game.state
	if not _ok(game.resume(F.ROLE), "terminal resume") or not check(game.state.rooms == won.rooms
			and game.state.combat == won.combat and game.state.actor.snapshot() == won.actor.snapshot()
			and game.state.journal.settlement == won.journal.settlement, "no boss resurrection"):
		return
	var sign := game.dispatch("RM", "inspect")
	if not check(sign.ok and sign.value.chapter_complete and sign.value.completed == 10 and sign.value.choices == []
			and sign.value.waypoint.is_empty() and not sign.value.can_retreat and not sign.value.retry
			and Gates.candidates(game.state).is_empty() and "10/10" in sign.value.hint, "no eleventh room") \
			or not _reload(game, "terminal"):
		return
	_no_write(game, "enter", {"gate_id": room_id + ":gate", "character_id": F.ROLE,
		"expected_revision": won.rooms.revision}, "again", "blocked")
	print("X_CHAPTER ", branch, " ", template.start_arena_id, " standard controlled native, map=false 10/10 attempts=",
		won.rooms.attempts, " services=", won.rooms.services, " disk=", game.revision, " rooms=", won.rooms.revision)
	finished.append(branch)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var focus := args.has("--x-0") or args.has("--x-17") or args.has("--x-faults")
	if check(defs.load_all(), "catalog") and not focus:
		_fixtures()
		_route()
		_world()
		_contracts()
		_journey("relic")
		_journey("mine")
		before = {}
		check(finished == ["relic", "mine"], "two complete independent journeys")
		print("X_A original=%d failed=%d" % [checks, failures])
		_upgrades()
		_skip_and_battle()
		_queued_upgrades()
		_service_case("c1.r04.a", "material:mortal")
		_service_case("c1.r04.a", "supply:item_ri_little_light_gu")
		_service_case("c1.r07.a", "nurture:0:" + F.TEMPLATE.weapon_id)
		_service_case("c1.r04.b", "event:qingmao_flower_wine:liquor_clue")
		_service_case("c1.r03.a", "event:stone_forest_cave:chase_hidden", 17, "stone_forest")
		_service_case("c1.r07.c", "event:stone_forest_cave:rest_essence", 17, "stone_forest")
	if failures == 0:
		if not focus or args.has("--x-faults"):
			_failure_cases()
			check(finished.has("faults"), "failure transactions completed")
		for n in [0, 17]:
			if not focus or args.has("--x-%d" % n):
				_chapter(n)
				check(finished.has("chapter-%d" % n), "chapter %d completed" % n)
		print("X_BC checks so far: ", checks, " failed=", failures)
	print("GROWTH_ROOMS_X saves=", ProjectSettings.globalize_path(root_path))
	print("GROWTH_ROOMS_X checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
