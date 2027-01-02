# One writer process and one new reader process per save. The reader gets a
# byte-for-byte copy of the three A5 files and a separate comparison oracle.
extends "res://tests/growth_rooms_acceptance/qd_input.gd"

const STAGES := ["entry", "gap", "fork", "shop", "half", "end"]
const DIR := "user://qd/"
const SLOT := DIR + "growth/"
const ORACLE := DIR + "before.var"
const HERO := "river-000001"
const SHOP := "c1.r04.a"
const LAST := "c1.r10.a"
var stage := ""
var job := ""
var times := {}


class TimedSession extends Session:
	var build_us := 0
	var entries := {}
	var crossings := []

	func _build(meta: Dictionary) -> Dictionary:
		var start := Time.get_ticks_usec()
		var reply := super._build(meta)
		build_us = Time.get_ticks_usec() - start
		return reply

	func step(move := Vector2.ZERO, aim := {}, dash := false, control := false, skill := false) -> Dictionary:
		var count := crossings.size()
		var start := Time.get_ticks_usec()
		var reply := super.step(move, aim, dash, control, skill)
		var elapsed := Time.get_ticks_usec() - start
		for event in reply.events:
			if event.type == "room.enter_requested":
				crossings.append(event.payload.room_id)
		if crossings.size() == count + 1:
			entries[crossings.back()] = elapsed
		return reply


func _disk() -> Dictionary:
	var files := {}
	for file in ["account.v1", "index.v1", "characters/" + HERO + ".v1"]:
		var f := FileAccess.open(SLOT + file, FileAccess.READ)
		if not check(f != null, "required A5 file " + file):
			continue
		files[file] = {"bytes": f.get_length(), "sha256": FileAccess.get_sha256(SLOT + file)}
		f.close()
	return files


func _gates(s: Dictionary) -> Dictionary:
	var gates := {}
	for room in s.world.rooms.values():
		gates[room.id] = Session.Gates.surface(s, Session.Gates.gate_id(room))
	return gates


func _enemies(c: Dictionary) -> Array:
	return c.entities.map(func(e): return [e.uid, e.id, e.hp, e.spawn_index])


func _clock_fields(data: Dictionary) -> Dictionary:
	var timers := {}
	for key in data:
		if "cool" in str(key) or "timer" in str(key) or "rng" in str(key):
			timers[key] = data[key]
	return timers


func _fields(game: TimedSession) -> Dictionary:
	var s := game.state
	var r := game.dispatch("RM", "inspect")
	check(r.ok, "inspect " + r.code)
	var c: Dictionary = s.combat
	var a: Dictionary = s.actor.snapshot()
	return {"stage": stage, "seed": s.meta.seed, "arena": s.meta.start_arena_id, "difficulty": s.actor.difficulty_id,
		"tick": s.meta.tick, "disk": game.revision, "choices": Session.Gates.candidates(s),
		"foot": s.nav.pos, "site": s.nav.site, "status": c.status, "uid_id_hp_index": _enemies(c),
		"next_uid": c.next_uid, "queue": c.spawn, "journal_cooldowns": s.journal.cooldowns,
		"arena_clocks": _clock_fields(c.get("arena", {})), "actor_clocks": _clock_fields(a),
		"rng_seed": str(a.rng_seed), "rng_state": str(a.rng_state), "materials": a.refinement.materials,
		"gold": a.gold, "rooms": s.rooms, "gates": _gates(s), "command_count": s.journal.commands.size(),
		"events": s.journal.events, "settlement": s.journal.get("settlement", {}), "hunt": s.journal.hunt,
		"picked_sources": s.journal.picked_sources, "ground": s.journal.ground,
		"inspect": r.value, "chapter_complete": r.value.chapter_complete}


func _expected(f: Dictionary) -> bool:
	var room: String = F.FIRST if stage in ["entry", "gap", "fork"] else (SHOP if stage == "shop" else LAST)
	var common: bool = f.seed == 0 and f.arena == "qingmao" and f.difficulty == "standard" \
		and f.rooms.attempts.get(room) == 1 and f.rooms.attempts.values().all(func(n): return n == 1)
	if not check(common, "seed, arena, difficulty, attempt " + room):
		return false
	match stage:
		"entry", "gap":
			var alive := 4 if stage == "entry" else 0
			return check(f.choices == [F.FIRST] and f.foot == F.center(F.cell(12, 12)) and f.status == "active"
				and f.uid_id_hp_index.size() == alive and f.queue.left == 6 and f.queue.cursor == 4
				and f.rooms.trail.is_empty() and f.gates[F.FIRST].gate_state == "active", "locked first room %d+6" % alive)
		"fork":
			return check(f.status == "won" and f.rooms.trail == [F.FIRST] and f.rooms.picked.is_empty()
				and f.choices == [F.RELIC, F.MINE] and f.gates[F.FIRST].gate_state == "cleared"
				and f.gates[F.RELIC].gate_state == "candidate" and f.gates[F.MINE].gate_state == "candidate",
				"two mutually exclusive doors, no decision")
		"shop":
			return check(f.rooms.trail.size() == 4 and f.rooms.trail.back() == SHOP and f.rooms.revision == 9
				and f.rooms.services == {SHOP: "material:mortal"} and f.settlement.safe, "one purchase in market")
		"half":
			return check(f.rooms.trail.size() == 9 and f.choices == [LAST] and f.status == "active"
				and f.queue.left == 1 and f.uid_id_hp_index.size() == 5 and f.uid_id_hp_index.back()[2] == 340
				and f.queue.boss_hp == 680 and not f.queue.boss_defeated and not f.chapter_complete, "340/680 with 4+1 escorts")
		"end":
			return check(f.rooms.trail.size() == 10 and f.rooms.trail.back() == LAST and f.rooms.revision == 21
				and f.choices.is_empty() and f.chapter_complete and f.queue.boss_defeated and f.queue.left == 0
				and f.uid_id_hp_index.is_empty() and f.settlement.room_id == LAST and f.status == "won", "10/10 paid once")
	return false


# Controlled native hit, not a player damage or difficulty override. No
# assignment to the enemy list, queue, progress, position or victory state.
func _half(game: TimedSession) -> bool:
	var tx := game._begin(game.state, "qd-half")
	var s: Dictionary = tx.next
	s.actor = F.actor_copy(defs, s.actor.snapshot())
	var sim := Session.Combat.Adapter.restore(s.actor, s.combat, s.nav.pos)
	if not check(sim != null, "live arena"):
		return false
	var view := game._view(s, true)
	var adapter := Session.Combat.Adapter.new()
	adapter.begin(sim, view, game.ports.services(view))
	adapter.move_player = Session.Tick._move.bind(game, tx)
	sim.hold_gu_fire = true
	sim.step(Session.Tick.DT, Vector2.ZERO, false, Vector2.ZERO)
	var boss: Dictionary = sim.enemies.back()
	if not check(boss.is_boss and boss.hp == 680 and boss.max_hp == 680, "original boss at full health"):
		return false
	sim._damage_enemy(boss, 340.0, false, false, "moon", 0.0, 0.0, boss.pos)
	var result := Session.Tick._finish_frame(game, tx, sim, adapter)
	tx.battle_dt = Session.Tick.DT
	return check(result.ok and game._commit(tx, result.value).ok, "commit native half-health frame")


# Walk to each preview waypoint via A8. Stop just outside an open area and
# use the same input step for its boundary as for a closed door.
func _approach(game: TimedSession, room: Dictionary) -> bool:
	var old := game.state
	var disk := game.revision
	var count := game.crossings.size()
	ctrl._present_field(desk)
	_key(KEY_1 + room.slot)
	if not check(ctrl.model.room.detail.room_id == room.id and is_same(old, game.state), "preview " + room.id):
		return false
	for n in 320:
		var s := game.state
		var here: Dictionary = game.dispatch("A1", "locate", {"pos": s.nav.pos}).value.cell
		var view := game.dispatch("RM", "inspect", {"preview_gate_id": room.gate_id})
		if not view.ok or s.rooms != old.rooms or disk != game.revision:
			return check(false, "unexpected entry " + room.id)
		var dir := Vector2.ZERO
		if room.has_lock and view.value.interactable_gate_id == room.gate_id:
			dir = Vector2(room.gate.x - room.outside.x, room.gate.y - room.outside.y)
		else:
			var turn: Dictionary = view.value.waypoint
			if turn.is_empty():
				return check(false, "missing route " + room.id)
			if turn == here:
				if not check(game.dispatch("A8", "cross", {"exit_id": view.value.exit_id}).ok, "cross " + room.id):
					return false
				continue
			dir = Vector2(signi(turn.x - here.x), signi(turn.y - here.y))
			var next := {"layout": here.layout, "x": here.x + int(dir.x), "y": here.y + int(dir.y)}
			var pos := Frame.Grid.center(s.world, next)
			var edge: bool = not room.has_lock and Frame.Gates.contains(room, next)
			if edge:
				var gap: float = s.world.layouts[here.layout].cell_size * 0.5 + 1.0
				pos.x -= dir.x * gap
				pos.y -= dir.y * gap
			var moved := game.dispatch("A8", "move", {"to": pos, "radius": Session.BODY_RADIUS})
			if not moved.ok or game.state.nav.pos != pos or game.state.rooms != old.rooms:
				return check(false, "failed to reach " + str(next) + " " + moved.code)
			if not edge:
				continue
		ctrl._present_field(desk)
		_physical(_move_key(dir), true)
		for i in 20:
			ctrl.step(desk)
			if game.state.rooms.revision != old.rooms.revision or ctrl.focus != "field":
				break
		_physical(_move_key(dir), false)
		break
	print("QD CROSS ", room.id, " at=", game.state.nav.pos, " disk=", disk, "->", game.revision)
	return check(game.crossings.size() == count + 1 and game.crossings.back() == room.id
		and game.state.rooms.attempts.get(room.id) == 1 and ctrl.focus == "field" and game.revision == disk + 1
		and game.state.journal.commands.size() == old.journal.commands.size() + 1 and ctrl._aim.is_empty()
		and "已走入" in desk.info, "one automatic entry " + room.id)


func _impact(game: TimedSession, ids: Array) -> bool:
	var tx := game._begin(game.state, "qd-arc:%d" % game.state.journal.serial)
	var event := game._apply(tx, "A4", "hit", {"kind": "lightning", "entity_ids": ids})
	return check(event.ok and game._commit(tx, {}).ok, "native A4 lightning " + event.code)


func _settle(game: TimedSession, room: Dictionary) -> bool:
	var disk := game.revision
	for i in 1200:
		var c: Dictionary = game.state.combat
		if c.status != "active":
			break
		if c.entities.is_empty():
			if not game.step().ok:
				return check(false, "reinforcement " + room.id)
		elif not _impact(game, c.entities.map(func(enemy): return enemy.id)):
			return false
	ctrl._present_field(desk)
	var s := game.state
	var bill: Dictionary = s.journal.get("settlement", {})
	var safe: bool = room.room_type in Frame.Dungeon.SAFE_POOL
	var result: Dictionary = ctrl.model.result
	print("QD BILL ", room.id, " safe=", safe, " net=", bill.net_gold, " gold=", s.actor.gold)
	return check(s.rooms.trail.size() == room.depth and s.rooms.trail.back() == room.id
		and game.revision == disk + int(not safe) and bill.room_id == room.id and bill.safe == safe
		and ctrl.model.battle.is_empty() and (result.is_empty() if safe else
			(result.get("room_id") == room.id and result.attempt == 1 and result.outcome == "won"))
		and s.actor.gold == bill.gold_before + bill.net_gold, "finalized " + room.id)


func _prepare(game: TimedSession) -> bool:
	var last_depth := 1 if stage in ["entry", "gap", "fork"] else (4 if stage == "shop" else 10)
	for depth in range(1, last_depth + 1):
		var room: Dictionary = game.state.world.rooms["c1.r%02d.a" % depth]
		if not _approach(game, room):
			return false
		if depth == 1 and stage == "entry":
			return true
		if depth == 1 and stage == "gap":
			for i in 100:
				var enemies: Array = game.state.combat.entities
				if enemies.is_empty():
					return true
				if not _impact(game, enemies.map(func(e): return e.id)):
					return false
			return check(false, "no gap")
		if depth == 10 and not _half(game):
			return false
		if depth == 10 and stage == "half":
			return true
		if not _settle(game, room):
			return false
		if depth == 4:
			var old := game._character(game.state).duplicate(true)
			var args := {"character_id": HERO, "room_id": SHOP, "expected_revision": 8, "option_id": "material:mortal"}
			var paid := game.dispatch("RM", "service", args, "qd-buy")
			print("QD BUY ", paid.code, " gold=", old.actor.gold, "->", game.state.actor.gold,
				" mortal=", old.actor.refinement.materials.mortal, "->", game.state.actor.refinement.materials.mortal)
			if not check(paid.ok and game.state.actor.gold == old.actor.gold - 10 and
					game.state.actor.refinement.materials.mortal == old.actor.refinement.materials.mortal + 1,
					"market charges 10, grants 1 mortal"):
				return false
			ctrl._present_field(desk)
	return true


func _tick(game: TimedSession, before: Dictionary, disk: Dictionary) -> Dictionary:
	var rev := game.revision
	var t := Time.get_ticks_usec()
	var step := game.step()
	times.first_us = Time.get_ticks_usec() - t
	var after := game._character(game.state).duplicate(true)
	check(step.ok and after.meta.tick == before.meta.tick + 1, "first simulation frame " + step.code)
	check(after.rooms == before.rooms and after.journal.events == before.journal.events
		and after.journal.commands == before.journal.commands and after.journal.get("settlement") == before.journal.get("settlement")
		and after.journal.picked_sources == before.journal.picked_sources and after.actor.gold == before.actor.gold
		and after.actor.refinement.materials == before.actor.refinement.materials, "no new receipt, spend, reward or entry")
	check(after.combat.entities.map(func(e): return e.uid) == before.combat.entities.map(func(e): return e.uid)
		and after.combat.spawn.left == before.combat.spawn.left and after.combat.spawn.cursor == before.combat.spawn.cursor
		and after.combat.status == before.combat.status, "no respawn or early reinforcement")
	check(rev == game.revision and _disk() == disk, "no F5 or autosave on frame 1")
	var out := {"image": after, "events": step.events, "view": game.dispatch("RM", "inspect").value}
	if stage == "gap":
		for n in range(2, 33):
			t = Time.get_ticks_usec()
			var next := game.step()
			var delta := Time.get_ticks_usec() - t
			var c: Dictionary = game.state.combat
			if n < 32:
				check(next.ok and c.entities.is_empty() and c.spawn.left == 6 and c.status == "active", "still waiting %d" % n)
			else:
				times.reinforcement_us = delta
				check(next.ok and c.entities.size() == 1 and c.entities[0].spawn_index == 4
					and c.spawn.cursor == 5 and c.spawn.left == 5 and c.status == "active", "exactly one reinforcement at 32")
				out.frame32 = game._character(game.state).duplicate(true)
				print("QD REINFORCEMENT frame=32 ", _enemies(c), " queue=", c.spawn.left, " us=", delta)
	return out


func _summarize(fields: Dictionary, disk: Dictionary) -> void:
	var report := {"pid": OS.get_process_id(), "job": job, "fields": fields, "files": disk, "time": times}
	var f := FileAccess.open(DIR + job + ".json", FileAccess.WRITE)
	check(f != null and f.store_string(JSON.stringify(report, "\t", true, true)), "record measurements")
	f.close()
	print("QD ", job, " ", stage, " pid=", OS.get_process_id(), " choices=", fields.choices, " pos=", fields.foot,
		" uid/id/hp/index=", fields.uid_id_hp_index, " left=", fields.queue.left, " gold=", fields.gold,
		" rooms=", fields.rooms, " disk=", fields.disk, " timings=", times, " path=", ProjectSettings.globalize_path(SLOT))


func _write_case(game: TimedSession) -> bool:
	var t := Time.get_ticks_usec()
	_key(KEY_ENTER)
	times.new_slot_us = Time.get_ticks_usec() - t
	times.build_us = game.build_us
	if not check(ctrl.focus == "field" and game.state.meta.character_id == HERO
			and game.state.meta.generator_version == 2, "default new v2") or not _prepare(game):
		return false
	times.entry_us = game.entries
	var image := game._character(game.state).duplicate(true)
	var revision := game.revision
	t = Time.get_ticks_usec()
	_key(KEY_F5)
	times.f5_us = Time.get_ticks_usec() - t
	if not check(game.revision == revision + 1 and game._character(game.state) == image, "one F5, no frame consumed"):
		return false
	var fields := _fields(game)
	if not _expected(fields):
		return false
	var disk := _disk()
	var raw := game._storage("load", HERO)
	check(raw.ok and raw.value.revision == game.revision and image.keys().all(
		func(k): return raw.value.character[k] == image[k]), "disk contents before process exit")
	var first := _tick(game, image, disk)
	var f := FileAccess.open(ORACLE, FileAccess.WRITE)
	if not check(f != null, "write oracle"):
		return false
	f.store_var({"pid": OS.get_process_id(), "fields": fields, "image": image, "first": first, "disk": disk})
	f.flush()
	check(f.get_error() == OK, "oracle written")
	f.close()
	_summarize(fields, disk)
	return true


func _read_case(game: TimedSession) -> bool:
	var file := FileAccess.open(ORACLE, FileAccess.READ)
	if not check(file != null, "writer evidence required"):
		return false
	var ref: Dictionary = file.get_var(false)
	file.close()
	if not check(ref.pid != OS.get_process_id() and ref.fields.stage == stage and ref.disk == _disk(),
			"new process, same archive"):
		return false
	var t := Time.get_ticks_usec()
	_key(KEY_1)
	times.slot1_us = Time.get_ticks_usec() - t
	times.build_us = game.build_us
	if not check(ctrl.focus == "field" and game.state.meta.character_id == HERO, "resume from slot 1: " + desk.info):
		return false
	var image := game._character(game.state).duplicate(true)
	var fields := _fields(game)
	if not _expected(fields):
		return false
	check(image == ref.image and fields == ref.fields, "full character and RM.inspect")
	for k in ref.image:
		check(image.get(k) == ref.image[k], "cold block " + k)
	for k in ref.fields:
		check(fields.get(k) == ref.fields[k], "cold field " + k)
	check(_disk() == ref.disk, "resume did not rewrite any slot file")
	var first := _tick(game, image, ref.disk)
	check(first == ref.first, "exact uninterrupted tick, events, RM.inspect and (gap) frame 32")
	print("QD COLD writer=", ref.pid, " reader=", OS.get_process_id(), " equal_blocks=", image == ref.image,
		" equal_fields=", fields == ref.fields, " equal_next=", first == ref.first, " equal_disk=", _disk() == ref.disk)
	_summarize(fields, ref.disk)
	return true


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not check(args.size() == 2 and args[0] in ["write", "read"] and args[1] in STAGES, "write|read entry|gap|fork|shop|half|end"):
		quit(2)
		return
	job = args[0]
	stage = args[1]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	desk = Main.instantiate()
	ctrl = desk.growth
	ctrl.save_root = SLOT
	desk.seed_value = 0
	root.add_child(desk)
	desk.set_physics_process(false)
	desk.transitions_enabled = false
	desk.transition.enabled = false
	desk.bgm_player.enabled = false
	desk.combat_audio.enabled = false
	defs = desk.brotato.defs
	await process_frame
	_key(KEY_E)
	var hub = desk.hub.hub_sim
	for i in 240:
		if hub.near_station.get("id") == "portal_dungeon":
			break
		_physical(KEY_D, true)
		_physical(KEY_W, hub.sim.player_pos.y > 315)
		desk._physics_process(Session.Tick.DT)
	_physical(KEY_D, false)
	_physical(KEY_W, false)
	_key(KEY_F)
	desk._act("hub_dg_arena:qingmao")
	desk._act("hub_diff:standard")
	_key(KEY_E)
	if check(ctrl.focus == "slots" and ctrl.characters.size() == int(job == "read"), "hub and slot count"):
		var game := TimedSession.new(defs, SLOT)
		ctrl.session = game
		if job == "write":
			check(_write_case(game), "writer completed")
		else:
			check(_read_case(game), "reader completed")
	if ctrl.active:
		# Do not let scene removal save a second time *after* the oracle tick.
		ctrl._close(desk)
	desk.free()
	await process_frame
	print("QD_COLD checks=%d failures=%d" % [checks, failures])
	quit(int(failures != 0))
