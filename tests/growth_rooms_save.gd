extends SceneTree

const F = preload("res://tests/growth_rooms_fixtures.gd")
const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Session = preload("res://rules/growth/integration/session.gd")
const A5 = preload("res://rules/growth/save/port.gd")
const Snapshot = preload("res://rules/growth/rooms/snapshot.gd")
const Services = preload("res://rules/growth/rooms/services.gd")
const Route = preload("res://rules/growth/rooms/route.gd")
const Gates = Snapshot.Gates
const Grid = Session.Grid
const COLD_FILE := "user://growth/r6-cold.var"
const OLD_SAVES := ["user://dungeon.v1", "user://brotato.v1", "user://run.v1", "user://meta_progress.v1"]

var checks := 0
var failures := 0
var defs := Catalog.new()
var folder := ""
var samples := {}
var cold := {}


class ShortWriteSession extends Session:
	var cut := true

	func _storage(op: String, id: String, args := {}) -> Dictionary:
		if cut and op == "save":
			args = args.merged({"writer": func(path, bytes):
				return A5._write_raw(path, bytes.slice(0, bytes.size() / 2), {})})
		return super._storage(op, id, args)


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)
	return ok


func _run() -> void:
	folder = "user://growth/r6-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var old := _old_files()
	var session_script: Script = Session
	if not check(defs.load_all() and session_script.can_instantiate(), "load definitions and Session"):
		quit(1)
		return
	if "--r6-read" in OS.get_cmdline_user_args():
		_cold_read()
	else:
		for stage in F.STAGES:
			var sample := F.sample(stage, defs)
			samples[stage] = sample.save
			var valid := Snapshot.validate(sample.save, sample.world)
			check(valid.ok, "X0 %s: %s" % [stage, valid.code])
		_legacy()
		_round_trip("gap", "opening")
		_round_trip("fork", "gap")
		_gates()
		_live_frame()
		_reinforcement()
		_rejections()
		_save_results()
		_mixed()
		_interruptions()
		_upgrade_saves()
		print("R6_BASE through_upgrade checks=", checks, " failures=", failures)
		_service_saves()
		_catalogue_recovery()
		if "--r6-write" in OS.get_cmdline_user_args():
			_cold_write()
	check(_old_files() == old, "no creation or modification of old mode files")
	print("GROWTH_ROOMS_SAVE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _old_files() -> Dictionary:
	var old := {}
	for path in OLD_SAVES:
		if FileAccess.file_exists(path):
			old[path] = [FileAccess.get_sha256(path), FileAccess.get_modified_time(path)]
	return old


func _request(name: String, op: String, extra := {}) -> Dictionary:
	var args := {"root": folder.path_join(name), "character_id": F.ROLE}
	args.merge(extra)
	return A5.resolve(op, {}, args)


func _file(name: String) -> String:
	return folder.path_join(name).path_join("characters/" + F.ROLE + ".v1")


func _legacy() -> void:
	# A surface tile that was open in v1 is a shut gate in v2.
	var legacy := F.v1(defs).duplicate(true)
	legacy.nav.pos = F.center(F.cell(13, 12))
	var created := _request("legacy", "create", {"snapshot": legacy})
	if not check(created.ok, "write frozen v1 input: " + created.code):
		return
	var digest := FileAccess.get_sha256(_file("legacy"))
	var session := Session.new(defs, folder.path_join("legacy"))
	var reply := session.resume(F.ROLE)
	if not check(reply.ok, "resume v1: " + reply.code):
		return
	var state: Dictionary = session.state
	check(state.meta.generator_version == 1 and state.world.generator_version == 1 \
		and not state.has("rooms") and not state.world.has("rooms"), "v1 uses original map and logic")
	check(state.world.layouts.surface3.rows.size() == 15 and state.world.layouts.surface3.rows[12][13] == "." \
		and state.nav.pos == legacy.nav.pos and state.actor.snapshot() == legacy.actor, "old foot remains on old floor")
	check(FileAccess.get_sha256(_file("legacy")) == digest, "no v1 migration on read")


# Each output folder is a complete independent Session save root for X.
func _round_trip(stage: String, initial: String) -> void:
	var sample: Dictionary = samples[stage]
	var created := _request(stage, "create", {"snapshot": samples[initial]})
	if not check(created.ok, stage + " create: " + created.code):
		return
	var saved := _request(stage, "save", {"snapshot": sample, "expected_revision": 0})
	if not check(saved.ok and saved.value.revision == 1, stage + " save: " + saved.code):
		return
	var path := _file(stage)
	var raw: Dictionary = bytes_to_var(FileAccess.get_file_as_bytes(path)).payload
	var expected := sample.merged({"schema": 1, "revision": 1})
	check(raw == expected and raw == saved.value.character, stage + " only X0 fields plus schema and disk revision")
	check(raw.meta.generator_version == 2 and raw.meta.seed == 0 and raw.meta.start_arena_id == "qingmao" \
		and raw.rooms.has_all(["trail", "picked", "attempts", "services", "revision"]), stage + " rebuild inputs")
	if stage == "gap":
		check(raw.combat.status == "active" and raw.combat.entities.is_empty() and raw.combat.spawn.left == 6 \
			and raw.combat.checkpoint.opening.entities.size() == 4 and raw.journal.opener.rooms == raw.rooms \
			and raw.rooms.trail.is_empty() and raw.rooms.picked == F.FIRST, "waiting for six; opening preserved")
	else:
		check(raw.rooms.trail == [F.FIRST] and raw.rooms.picked == "" and raw.journal.settlement.xp == 50 \
			and raw.journal.ground.size() == 8 and not raw.journal.settlement.has("clear_gold") \
			and raw.journal.opener.is_empty() and raw.combat.checkpoint.is_empty(), "won once; waiting for choice")
	var loaded := _request(stage, "load")
	check(loaded.ok and loaded.value.character == expected and loaded.value.revision == 1, stage + " A5 round trip")
	var session := Session.new(defs, folder.path_join(stage))
	var reply := session.resume(F.ROLE)
	if not check(reply.ok, stage + " Session.resume: " + reply.code):
		return
	var state: Dictionary = session.state
	var image := session._character(state)
	check(Snapshot.validate(image, state.world).ok and session.revision == 1, stage + " X _character validates")
	for key in Snapshot.BLOCKS:
		check(image[key] == sample[key], stage + " Session block " + key)
	var prefix: Dictionary = F.world().groups
	check(state.world.generator_version == 2 and prefix.keys().all(func(depth):
		return state.world.groups.get(depth) == prefix[depth]), stage + " rebuilt X0 gate groups")
	var route := Route.build(defs, sample.seed, sample.meta.start_arena_id)
	var groups := {}
	for item in route:
		if item.slot == 0:
			groups[item.depth] = []
		groups[item.depth].append(item.id)
		var placed: Dictionary = state.world.rooms.get(item.id, {})
		check(item.keys().all(func(k): return placed.get(k) == item[k]), stage + " R1 order and type " + item.id)
	check(state.world.groups == groups and groups.size() == 10 and route.size() == 23 and state.world.rooms.size() == 23,
		stage + " complete rebuilt gate groups")
	if stage == "fork":
		var inspect := session.dispatch("RM", "inspect")
		check(inspect.ok and inspect.value.choices.map(func(r): return r.gate_id) == [F.RELIC + ":gate", F.MINE + ":gate"],
			"Session exposes relic then mine")
	check(raw == _request(stage, "load").value.character, stage + " resume did not resave")
	_remember(stage, session)
	print("R6_SNAPSHOT ", stage, " ", ProjectSettings.globalize_path(path))


func _gates() -> void:
	var world := F.A1.build({"generator_version": 2, "seed": 0, "start_arena_id": "qingmao", "route": F.route()})
	if not check(world.get("groups") == F.world().groups, "generated first two groups in X0 order"):
		return
	for gate in [[F.FIRST, 14, 12, 12], [F.RELIC, 16, 12, 18], [F.MINE, 14, 25, 12]]:
		var room: Dictionary = world.rooms[gate[0]]
		check(room.outside == F.cell(gate[1], gate[2]) and room.inside == F.cell(gate[3], gate[2]),
			"outside/inside " + gate[0])
	check(samples.outside.nav.pos == F.center(F.cell(14, 12)) and samples.gap.nav.pos == F.center(F.cell(12, 12)) \
		and samples.mine_outside.nav.pos == F.center(F.cell(14, 25)) and samples.mine.nav.pos == F.center(F.cell(12, 25)),
		"first and mine foot positions")
	var wrong_order := world.duplicate(true)
	wrong_order.groups[2].reverse()
	check(not Snapshot.validate(samples.fork, wrong_order).ok, "reject rebuilt world with swapped branch order")
	var foot: Dictionary = samples.fork.duplicate(true)
	foot.nav.pos = F.center(world.rooms[F.FIRST].gate)
	check(Snapshot.validate(foot, world).ok, "cleared gate admits a saved foot")
	for id in [F.RELIC, F.MINE]:
		for spot in ["gate", "inside"]:
			foot.nav.pos = F.center(world.rooms[id][spot])
			check(not Snapshot.validate(foot, world).ok, "cannot resume at unchosen %s %s" % [id, spot])
	var created := _request("branch", "create", {"snapshot": samples.mine_outside})
	if not check(created.ok, "create at mine entrance"):
		return
	var saved := _request("branch", "save", {"snapshot": samples.mine, "expected_revision": 0})
	check(saved.ok and saved.value.character.rooms.picked == F.MINE and saved.value.character.combat.spawn.left == 7,
		"second room attempt 1 saved")
	var swap := _request("branch", "save", {"snapshot": samples.fork, "expected_revision": 1})
	check(not swap.ok and swap.code == "stale", "older valid choice cannot unlock the other branch")


func _live_frame() -> void:
	# X owns movement, spawning and the automatic save. Exercise a normal F5
	# with an actual ArenaSim frame as well as the two controlled X0 snapshots.
	for spec in [["outside", "first"], ["fork", "relic"], ["mine_outside", "mine"]]:
		var name: String = "live-" + spec[1]
		var session := Session.new(defs, folder.path_join(name))
		if not check(_request(name, "create", {"snapshot": samples[spec[0]]}).ok and session.resume(F.ROLE).ok,
				name + " reopen"):
			continue
		if spec[1] == "relic":
			var moved := session.dispatch("A8", "move", {"to": F.center(F.cell(16, 12)), "radius": Session.BODY_RADIUS})
			if not check(moved.ok and not moved.value.hit, name + " exit through cleared gate"):
				continue
		var id: String = {"first": F.FIRST, "relic": F.RELIC, "mine": F.MINE}[spec[1]]
		var room: Dictionary = F.world().rooms[id]
		var inspect := session.dispatch("RM", "inspect")
		if not check(inspect.ok and inspect.value.interactable_gate_id == room.gate_id \
				and session.state.nav.pos == F.center(room.outside), name + " confirm outside only"):
			continue
		var command: String = "x0-" + spec[1]
		var entered := session.dispatch("RM", "enter", {"character_id": F.ROLE,
			"gate_id": room.gate_id, "expected_revision": inspect.value.revision}, command)
		if not check(entered.ok and session.revision == 1, name + " enter and save: " + entered.code):
			continue
		var opening := _request(name, "load")
		check(opening.ok and opening.value.character.journal.commands.has(command) \
			and opening.value.character.combat.encounter_id == F.ROLE + ":" + id + ":1" \
			and opening.value.character.nav.pos == F.center(room.inside) \
			and opening.value.character.nav.pos == session.state.nav.pos, name + " durable entry receipt")
		if id == F.FIRST:
			_remember("opening", session)
		var move := Vector2.RIGHT if id == F.RELIC else Vector2.LEFT
		if not check(session.step(move).ok, name + " advance one battle frame"):
			continue
		var image := session._character(session.state)
		var saved := session.save()
		if not check(saved.ok and session.revision == 2 and not image.combat.arena.is_empty(), name + " F5: " + saved.code):
			continue
		var resumed := session.resume(F.ROLE)
		check(resumed.ok and image == session._character(session.state), name + " Session frame unchanged: " + resumed.code)
		var damaged := image.duplicate(true)
		damaged.combat.arena = {}
		check(not Snapshot.validate(damaged, session.state.world).ok, name + " cannot reset a played frame to its opening")


func _reinforcement() -> void:
	# Use a separate root so consuming the first spawn never changes X's gap.
	var name := "clock"
	var session := Session.new(defs, folder.path_join(name))
	if not check(_request(name, "create", {"snapshot": samples.gap}).ok and session.resume(F.ROLE).ok,
			"resume empty interval"):
		return
	for i in 31:
		if not session.step().ok:
			check(false, "step before first reinforcement: %d" % i)
			return
	var pending: Dictionary = session.state.combat
	if not check(pending.entities.is_empty() and pending.spawn.left == 6 and pending.spawn.acc > 0 \
			and pending.spawn.acc < pending.spawn.interval and session.save().ok, "F5 before reinforcement"):
		return
	if not check(session.resume(F.ROLE).ok and session.state.combat == pending \
			and session.state.rooms == samples.gap.rooms and not session.state.journal.has("settlement"),
			"read preserves the clock, queue, RNG and absence of a win"):
		return
	if not check(session.step().ok, "first step after reading the clock"):
		return
	var next: Dictionary = session.state.combat
	check(next.entities.size() == 1 and next.spawn.cursor == 5 and next.spawn.left == 5 \
		and next.entities[0].spawn_index == 4 and next.spawn.rng_state != pending.spawn.rng_state \
		and next.checkpoint == pending.checkpoint, "only one reinforcement was consumed")
	check(session.save().ok and session.resume(F.ROLE).ok and session.state.combat == next,
		"reinforced encounter remains playable")


func _rejections() -> void:
	var name := "refuse"
	if not check(_request(name, "create", {"snapshot": samples.gap}).ok, "negative test baseline"):
		return
	var before := FileAccess.get_sha256(_file(name))
	var loot: Dictionary = samples.gap.duplicate(true)
	var uid: int = loot.combat.next_uid
	loot.combat.next_uid += 1
	loot.combat.drops.append({"id": Snapshot.Adapter.object_id(loot.combat.encounter_id, uid), "uid": uid,
		"kind": "gold", "val": 1, "pos": loot.combat.checkpoint.opening.entities[0].home,
		"spawn_index": 0, "drop_index": 0})
	check(Snapshot.validate(loot).ok, "uncollected drop in the quiet interval")
	loot.journal.picked_sources[F.FIRST + ":0:0"] = true
	check(not Snapshot.validate(loot).ok, "a picked source cannot also be waiting for payout")
	for fault in [
		["schema", 2], ["generator_version", 12], ["meta.generator_version", 1], ["meta.character_id", "another"],
		["meta.seed", 17], ["meta.start_arena_id", "missing"], ["actor.char_id", "other"], ["actor.gold", -1],
		["rooms.trail", [F.MINE]], ["rooms.trail", [F.FIRST, F.FIRST]], ["rooms.picked", F.RELIC],
		["rooms.attempts", {F.FIRST: 1, F.MINE: 1}], ["rooms.services", {F.MINE: "future"}],
		["rooms.revision", 3], ["combat.room_id", F.MINE], ["combat.encounter_id", "x0:c1.r01.a:2"],
		["combat.band", 4], ["combat.spawn.left", 5], ["combat.spawn.interval", 0.1],
		["combat.spawn.clock", 0.5], ["combat.spawn.acc", 1.0], ["combat.spawn.boss_pending", true],
		["combat.spawn.rng_state", "invalid"], ["combat.spawn.rng_state", 17], ["combat.arena", {"v": 1}],
		["water.cells", 1], ["terrain.edits", {"surface3:13:12": "."}], ["journal.commands", {}],
		["journal.events", {"x0:c1.r02.b:1:won": true}], ["journal.picked_gold", -1], ["nav.pos.x", "invalid"],
		["nav.pos", F.center(F.cell(14, 12))], ["nav.pos", F.center(F.cell(12, 25))],
		["journal.opener.nav.pos", F.center(F.cell(11, 12))], ["journal.opener.rooms.picked", F.MINE],
		["journal.opener.cooldowns", {"regen": -1}], ["journal.opener.motion", {"dash_timer": -1.0}],
		["journal.opener.water.flow", {}], ["combat.checkpoint.opening.next_uid", 10],
		["combat.checkpoint.opening.spawn.left", 7], ["combat.checkpoint.opening.nest_id", F.MINE],
		["combat.checkpoint.character_id", "other"], ["world", F.world()], ["journal.opener.camera", Vector2.ONE],
		["gate_pass", F.FIRST + ":gate"], ["journal.opener.world", F.world()],
		["journal.opener.entry_cells", [F.cell(12, 12)]], ["journal.lock_cells", []],
		["journal.callback", Callable(self, "_old_files")],
	]:
		var bad: Dictionary = samples.gap.duplicate(true)
		var keys: PackedStringArray = fault[0].split(".")
		var target := bad
		for i in keys.size() - 1:
			target = target[keys[i]]
		target[keys[-1]] = fault[1]
		var result := _request(name, "save", {"expected_revision": 0, "snapshot": bad})
		check(not result.ok and FileAccess.get_sha256(_file(name)) == before, "refuse " + fault[0])
	# A correct envelope checksum is insufficient proof of progress.
	for key in ["broken", "version", "identity", "future", "receipt"]:
		var original := _request(key, "create", {"snapshot": samples.fork})
		if not check(original.ok, "prepare " + key):
			continue
		var role: Dictionary = original.value.character
		match key:
			"version": role.generator_version = 99
			"identity": role.meta.character_id = "alien"
			"future": role.rooms.trail = [F.MINE]
			"receipt": role.combat.cleared_nests.clear()
		var path := _file(key)
		var bytes := A5._encode(role)
		if key == "broken":
			bytes = PackedByteArray([1, 2, 3])
		if not check(A5._write_raw(path, bytes, {}), "stage " + key):
			continue
		var rejected := _request(key, "load")
		var write := _request(key, "save", {"snapshot": samples.fork, "expected_revision": 0})
		check(not rejected.ok and rejected.value.is_empty() and not write.ok and FileAccess.get_file_as_bytes(path) == bytes \
			and FileAccess.get_file_as_bytes(path + ".recoverable") == bytes, "refuse and preserve " + key)


func _save_results() -> void:
	var name := "save-result"
	if not check(_request(name, "create", {"snapshot": samples.outside}).ok, "save result baseline"):
		return
	var args := {"snapshot": samples.gap, "expected_revision": 0}
	var failed := _request(name, "save", args.merged({"writer": func(_path, _bytes): return false}))
	check(not failed.ok and failed.code == "io_error" and failed.value.get("save_state") == "not_applied" \
		and failed.value.get("retryable") == true and _request(name, "load").value.revision == 0,
		"role write refused: original revision retryable")
	var writes := {"role": 0, "index": 0}
	var writer := func(path, bytes):
		if path.ends_with("index.v1.tmp"):
			writes.index += 1
			if writes.index == 1:
				return false
		else:
			writes.role += 1
		return A5._write_raw(path, bytes, {})
	var applied := _request(name, "save", args.merged({"writer": writer}))
	check(applied.ok and applied.value.get("save_state") == "applied" and not applied.value.index_pending \
		and writes.role == 1 and writes.index == 2, "role committed: only retry index")
	var disk := _request(name, "load")
	check(disk.ok and disk.value.revision == 1 and disk.value.character.journal.commands == samples.gap.journal.commands \
		and _request(name, "save", args).code == "stale", "applied command cannot be charged twice")
	# A conflicting receipt at the target revision is not an acknowledgement.
	# Only override the comparison read. Keep the real slot intact for reload.
	var read_conflict := func(path):
		var bytes := FileAccess.get_file_as_bytes(path)
		if path == _file(name):
			var role := A5._decode(bytes)
			if role.revision == 2:
				role.journal.commands["other-command"] = true
				return A5._encode(role)
		return bytes
	var fail_index := func(path, bytes):
		return not path.ends_with("index.v1.tmp") and A5._write_raw(path, bytes, {})
	var unknown := _request(name, "save", {"snapshot": samples.fork, "expected_revision": 1,
		"io": {"read": read_conflict, "write": fail_index}})
	check(not unknown.ok and unknown.code == "io_error" and unknown.value.get("save_state") == "unknown" \
		and unknown.value.get("requires_reload") == true and not unknown.value.retryable,
		"different command at same revision requires reload")
	var blocked := _request(name, "save", {"snapshot": samples.fork, "expected_revision": 2})
	check(not blocked.ok and blocked.value.get("requires_reload") == true, "uncertain slot blocks subsequent consumption")
	var purchase := _request(name, "commit", {"tx_id": "r6-spend", "expected_revision": 2,
		"changes": {"character": {}, "account": {"claim_id": "r6-spend"}}})
	check(not purchase.ok and purchase.value.get("requires_reload") == true, "uncertain slot blocks account changes")
	var refreshed := _request(name, "load")
	check(refreshed.ok and refreshed.value.revision == 2 and refreshed.value.character.rooms == samples.fork.rooms \
		and _request(name, "save", {"snapshot": samples.fork, "expected_revision": 2}).ok, "explicit reload clears barrier")
	var pending := _request(name, "save", {"snapshot": samples.fork, "expected_revision": 3, "writer": fail_index})
	check(pending.ok and pending.value.get("save_state") == "applied" and pending.value.get("index_pending") == true \
		and pending.value.revision == 4 and _request(name, "load").value.character == pending.value.character,
		"persistent index failure cannot undo an applied save")
	var index := A5._read_record(A5._index_path(folder.path_join(name)), {})
	check(index.ok and index.value.characters[F.ROLE] == A5._index_entry(pending.value.character),
		"direct load repairs the stale formal revision even without a temporary index")
	print("R6_SAVE_FAILURE role=", failed.value.get("save_state"), " index=", applied.value.get("save_state"),
		" conflict=", unknown.value.get("save_state"), " requires_reload=", blocked.value.get("requires_reload"),
		" index_pending=", pending.value.get("index_pending"))


func _mixed() -> void:
	var name := "mixed"
	var root := folder.path_join(name)
	var game := Session.new(defs, root)
	var old := "old-monkey"
	if not check(game.create(old, 0, F.TEMPLATE.merged({"generator_version": 1})).ok
			and game.dispatch("A8", "cross", {"exit_id": "well_up_surface"}).ok, "v1 well"):
		return
	for xy in [Vector2i(5, 4), Vector2i(12, 4), Vector2i(12, 8), Vector2i(13, 8)]:
		var foot := Grid.center(game.state.world, {"layout": "ferry4", "x": xy.x, "y": xy.y})
		if not check(game.dispatch("A8", "move", {"to": foot, "radius": Session.BODY_RADIUS}).ok
				and game.state.nav.pos == foot, "v1 approach " + str(xy)):
			return
	if not check(game.step().ok and game.state.combat.status == "active" and game.state.combat.nest_id == "D4:M"
			and game.step().ok and game.save().ok, "v1 monkey active save"):
		return
	var legacy := game._character(game.state).duplicate(true)
	var path := A5._role_path(root, old)
	var digest := FileAccess.get_sha256(path)
	var account := FileAccess.get_sha256(A5._account_path(root))
	var fresh := _request(name, "create", {"snapshot": samples.gap})
	var listed := game.list_characters()
	if not check(fresh.ok and listed.ok and listed.value.characters == [
			{"character_id": old, "generator_version": 1, "seed": 0, "template_id": F.TEMPLATE.char_id, "revision": 1},
			{"character_id": F.ROLE, "generator_version": 2, "seed": 0, "template_id": F.TEMPLATE.char_id, "revision": 0,
				"start_arena_id": "qingmao"}], "mixed sorted index with per-version fields"):
		return
	check(game.resume(F.ROLE).ok and game.state.has("rooms") and game.state.combat.spawn.left == 6
		and game.save().ok and FileAccess.get_sha256(path) == digest, "v2 F5 leaves v1 intact")
	var role := _request(name, "load").value.character as Dictionary
	var bad := role.duplicate(true)
	bad.meta.generator_version = 1
	var bytes := A5._encode(bad)
	var index := FileAccess.get_sha256(A5._index_path(root))
	if not check(A5._write_raw(_file(name), bytes, {}), "inject mixed version"):
		return
	var previous := game._character(game.state).duplicate(true)
	var refused := game.resume(F.ROLE)
	check(not refused.ok and refused.code == "unknown_version" and game._character(game.state) == previous
		and not game.list_characters().ok and FileAccess.get_file_as_bytes(_file(name)) == bytes
		and FileAccess.get_file_as_bytes(_file(name) + ".recoverable") == bytes, "bad version preserved, session unchanged")
	check(game.resume(old).ok and game._character(game.state) == legacy and not game.state.has("rooms")
		and game.step().ok and game.state.combat.elapsed > legacy.combat.elapsed
		and game.state.combat.encounter_id == legacy.combat.encounter_id, "other slot still resumes and fights")
	check(FileAccess.get_sha256(path) == digest and FileAccess.get_sha256(A5._account_path(root)) == account
		and FileAccess.get_sha256(A5._index_path(root)) == index, "no bad-slot write to old role, account or index")
	print("R6_MIXED ", listed.value.characters, " wrong_version=", refused.code, " resumed=", game.state.combat.encounter_id)


# Stop all writes after moving the formal file aside, including in-process
# rollback. A fresh read must choose the last committed bytes, never .tmp.
func _interruptions() -> void:
	for target in ["role", "index"]:
		var name: String = "stop-" + target
		var path := _file(name) if target == "role" else A5._index_path(folder.path_join(name))
		var start := _request(name, "create", {"snapshot": samples.opening})
		if not check(start.ok, name + " initial role"):
			continue
		var stop := {"reached": false}
		var rename := func(src, dst):
			if stop.reached:
				return false
			var ok := DirAccess.rename_absolute(src, dst) == OK
			stop.reached = ok and src == path and dst == path + ".previous"
			return ok
		var io := {"rename": rename, "remove": func(file):
			return not stop.reached and DirAccess.remove_absolute(file) == OK}
		var result := _request(name, "save", {"snapshot": samples.fork, "expected_revision": 0, "io": io})
		if not check(stop.reached and not FileAccess.file_exists(path) and FileAccess.file_exists(path + ".previous")
				and FileAccess.file_exists(path + ".tmp"), name + " frozen replacement gap"):
			continue
		var applied: bool = target == "index"
		check(result.ok == applied and result.value.get("save_state") == ("applied" if applied else "unknown")
			and result.value.get("index_pending" if applied else "requires_reload") == true, name + " disposition")
		var readback := _request(name, "load")
		if applied:
			var formal := A5._read_record(path, {})
			check(readback.ok and formal.ok and formal.value.characters[F.ROLE] == A5._index_entry(readback.value.character)
				and not FileAccess.file_exists(path + ".tmp"), "direct load alone publishes the applied index")
		var list_result := _request(name, "list")
		var expected := A5._normalize_snapshot(samples.fork if applied else samples.opening, F.ROLE, 0, 2,
			F.TEMPLATE.char_id, int(applied))
		check(readback.ok and readback.value.character == expected and list_result.ok
			and list_result.value.characters == [A5._index_entry(expected)] and _request(name, "load") == readback
			and FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".previous"), name + " complete stable state")
		var retry := _request(name, "save", {"snapshot": samples.fork, "expected_revision": 0})
		check((retry.code == "stale" if applied else retry.ok) and _request(name, "load").value.revision == 1,
			name + " one and only one first clear")
		print("R6_INTERRUPT ", target, " state=", result.value.get("save_state"), " restored=", readback.value.get("revision"),
			" retry=", retry.code, " ", ProjectSettings.globalize_path(path))
	# A transaction interrupted after the role write has a durable intent;
	# account recovery and repeated commit must agree on a single receipt.
	var name := "stop-account"
	var args := {"tx_id": "r6-first", "expected_revision": 0,
		"changes": {"character": {"snapshot": samples.fork}, "account": {"claim_id": "first"}}}
	var stop_account := func(path, bytes):
		return not path.ends_with("account.v1.tmp") and A5._write_raw(path, bytes, {})
	if not check(_request(name, "create", {"snapshot": samples.gap}).ok
			and _request(name, "commit", args.merged({"writer": stop_account})).code == "io_error",
			"interrupted prepared v2 transaction"):
		return
	var loaded := _request(name, "load")
	var replay := _request(name, "commit", args)
	check(loaded.ok and loaded.value.revision == 1 and loaded.value.account_revision == 1
		and loaded.value.account.claims == {"first": true} and loaded.value.character.rooms == samples.fork.rooms
		and replay.ok and replay.value.character == loaded.value.character and _request(name, "commit", args) == replay
		and _request(name, "load") == loaded, "recover both records and replay the exact receipt")
	print("R6_INTERRUPT account recovered=", loaded.value.get("account_revision"), " replay=", replay.code)
	_recovery_guards()


func _recovery_guards() -> void:
	# A complete temporary image is still not a committed role. An ambiguous
	# backup set must be left intact for inspection, even when both decode.
	for mode in ["tmp", "ambiguous", "damaged", "formal"]:
		var name: String = "guard-" + mode
		var path := _file(name)
		var created := _request(name, "create", {"snapshot": samples.gap})
		if not check(created.ok, name + " create"):
			continue
		var original := FileAccess.get_file_as_bytes(path)
		var candidate := A5._encode(A5._normalize_snapshot(samples.fork, F.ROLE, 0, 2, F.TEMPLATE.char_id, 1))
		var damaged := PackedByteArray([1, 2, 3])
		if not check(A5._write_raw(path + ".tmp", candidate, {}) and DirAccess.remove_absolute(path) == OK,
				name + " replacement interrupted"):
			continue
		if mode != "tmp":
			check(A5._write_raw(path + ".previous", damaged if mode == "damaged" else original, {}), name + " sidecar")
		if mode == "ambiguous":
			check(A5._write_raw(path + ".previous.1", candidate, {}), name + " other backup")
		elif mode == "formal":
			check(A5._write_raw(path, damaged, {}), name + " corrupt formal role")
		var result := _request(name, "load")
		var expected := "not_found" if mode == "tmp" else ("io_error" if mode == "ambiguous" else "corrupt")
		check(result.code == expected and FileAccess.file_exists(path) == (mode == "formal")
			and FileAccess.get_file_as_bytes(path + ".tmp") == candidate
			and (mode == "tmp" or FileAccess.file_exists(path + ".previous")), name + " never guess or overwrite")
		if mode in ["damaged", "formal"]:
			var bad_path := path + ".previous" if mode == "damaged" else path
			check(FileAccess.get_file_as_bytes(bad_path) == damaged
				and FileAccess.get_file_as_bytes(bad_path + ".recoverable") == damaged, name + " retained bytes")
		print("R6_RECOVERY_GUARD ", mode, "=", result.code)
	# Stop after the intent, before the role. A well-formed envelope with a
	# forged revision or mismatched receipt must never debit either target.
	for fault in ["revision", "receipt"]:
		var name: String = "intent-" + fault
		var root := folder.path_join(name)
		var path := A5._transaction_path(root, name)
		var prepare := func(file, bytes):
			return file == path + ".tmp" and A5._write_raw(file, bytes, {})
		var args := {"tx_id": name, "expected_revision": 0, "writer": prepare,
			"changes": {"character": {"snapshot": samples.fork}, "account": {"claim_id": name}}}
		if not check(_request(name, "create", {"snapshot": samples.gap}).ok
				and _request(name, "commit", args).code == "io_error", name + " prepared only"):
			continue
		var role := FileAccess.get_sha256(_file(name))
		var account := FileAccess.get_sha256(A5._account_path(root))
		var intent := A5._decode(FileAccess.get_file_as_bytes(path))
		if fault == "revision":
			intent.expected_revision += 1
		else:
			intent.receipt.character.actor.gold += 1
		var bytes := A5._encode(intent)
		if not check(A5._write_raw(path, bytes, {}), name + " write damaged intent"):
			continue
		var rejected := _request(name, "recover")
		check(not rejected.ok and not _request(name, "commit", args).ok and FileAccess.get_file_as_bytes(path) == bytes
			and FileAccess.get_sha256(_file(name)) == role and FileAccess.get_sha256(A5._account_path(root)) == account,
			name + " never apply a damaged intent")
		print("R6_RECOVERY_GUARD ", name, "=", rejected.code)


# Cut creation both between index renames and before any usable index write.
# In the latter case allow cleanup of everything except the new formal role.
func _catalogue_recovery() -> void:
	var start := checks
	for mode in ["cut", "forged", "retry", "conflict", "first"]:
		var name: String = "catalogue-" + mode
		var root := folder.path_join(name)
		var path := A5._index_path(root)
		var account := A5._account_path(root)
		var old := "old:slot"
		var old_path := A5._role_path(root, old)
		var expected := A5._new_index()
		var old_hash := ""
		var account_hash := ""
		if mode != "first":
			var legacy := A5.create({}, {"root": root, "character_id": old, "seed": 17})
			if not check(legacy.ok, name + " v1 sibling"):
				continue
			expected.characters[old] = A5._index_entry(legacy.value.character)
			old_hash = FileAccess.get_sha256(old_path)
			account_hash = FileAccess.get_sha256(account)
		var gap: bool = mode in ["cut", "forged"]
		var stop := {"reached": false}
		var put := func(file, bytes):
			return (gap or file != path + ".tmp") and A5._write_raw(file, bytes, {})
		var move := func(src, dst):
			if stop.reached:
				return false
			var ok := DirAccess.rename_absolute(src, dst) == OK
			stop.reached = ok and src == path and dst == path + ".previous"
			return ok
		var remove := func(file):
			return not stop.reached and file != _file(name) and DirAccess.remove_absolute(file) == OK
		var io := {"write": put, "rename": move, "remove": remove}
		var failed := _request(name, "create", {"snapshot": samples.gap, "io": io})
		if not check(failed.code == "io_error" and stop.reached == gap and FileAccess.file_exists(_file(name))
				and FileAccess.file_exists(account) and FileAccess.file_exists(path + ".tmp") == gap,
				name + " failed cleanup leaves an intact role and account"):
			continue
		var role := A5._normalize_snapshot(samples.gap, F.ROLE, 0, 2, F.TEMPLATE.char_id, 0)
		var digest := FileAccess.get_sha256(_file(name))
		if gap:
			check(_request(name, "list", {"io": io}).code == "io_error" and not FileAccess.file_exists(path)
				and FileAccess.get_file_as_bytes(path + ".previous") == A5._encode(expected),
				name + " recovery can itself be interrupted without losing the old catalogue")
		if mode == "forged":
			# Valid checksum, but drops a sibling, changes the seed and adds
			# a ghost backed only by an uncommitted temporary character.
			var ghost := A5._normalize_snapshot({}, "ghost", 17, 1, "test", 0)
			var fake := A5._new_index()
			fake.characters["ghost"] = A5._index_entry(ghost)
			fake.characters[F.ROLE] = A5._index_entry(role).merged({"seed": 17}, true)
			check(A5._write_raw(A5._role_path(root, "ghost") + ".tmp", A5._encode(ghost), {})
				and A5._write_raw(path + ".tmp", A5._encode(fake), {}), "stage misleading temporary files")
		if mode in ["retry", "conflict"]:
			var retry := _request(name, "create", {"snapshot": samples.gap if mode == "retry" else samples.fork})
			check((retry.ok and retry.value.character == role) if mode == "retry" else retry.code == "already_exists",
				name + " only an exact retry may acknowledge the recovered role")
		elif mode == "first":
			check(_request(name, "load").ok, "first creation remains loadable without a previous index")
		expected.characters[F.ROLE] = A5._index_entry(role)
		var listed := _request(name, "list")
		check(listed.ok and listed.value.characters == expected.characters.values()
			and FileAccess.get_file_as_bytes(path) == A5._encode(expected)
			and not FileAccess.file_exists(path + ".previous") and not FileAccess.file_exists(path + ".tmp")
			and not FileAccess.file_exists(A5._role_path(root, "ghost")), name + " complete formal roster before resume")
		var direct := _request(name, "load")
		check(direct.ok and direct.value.character == role and _request(name, "list") == listed
			and _request(name, "create", {"snapshot": samples.gap}).code == "already_exists"
			and FileAccess.get_sha256(_file(name)) == digest and (mode == "first" or
				(FileAccess.get_sha256(old_path) == old_hash and FileAccess.get_sha256(account) == account_hash)),
			name + " stable reread, existing IDs reserved and sibling bytes untouched")
	print("R6_CATALOGUE cut/forged/retry/conflict/first added=", checks - start)


# Control only the approach between rooms and A4 hazard targets. X performs
# the actual crossing, encounter, reinforcement, settlement and automatic save.
func _approach(session: Session, room: Dictionary, inlet := 0) -> Dictionary:
	var pos := Grid.center(session.state.world, room.outside)
	var to := {}
	if not Gates.has_lock(room):
		var cell: Dictionary = room.entry_cells[inlet]
		to = Grid.center(session.state.world, cell)
		to.x += 3.25
		to.y -= 1.5
		var from := cell.duplicate()
		if inlet >= 5: # The two additional entrances on the east river bank.
			from.x += 1
		else:
			from.x += room.gate.x - room.inside.x
			from.y += room.gate.y - room.inside.y
		pos = Grid.center(session.state.world, from)
	session.state.nav = session.state.nav.merged({"site": room.site, "pos": pos}, true)
	return to


func _enter(session: Session, room: Dictionary, inlet := 0) -> bool:
	var previous: Dictionary = session.state.rooms
	var before: Dictionary = session.state.combat
	var disk := session.revision
	var to := _approach(session, room, inlet)
	var command := "enter:%s:%d" % [room.id, previous.revision]
	var reply: Dictionary
	if Gates.has_lock(room):
		reply = session.dispatch("RM", "enter", {"character_id": F.ROLE, "gate_id": room.gate_id,
			"expected_revision": previous.revision}, command)
		to = Grid.center(session.state.world, room.inside)
	else:
		reply = session.dispatch("A8", "move", {"to": to, "radius": Session.BODY_RADIUS}, command)
		if not check(reply.ok and reply.value.get("auto_enter_room_id") == room.id,
				room.id + " actual A8 crossing: " + reply.code):
			return false
	var s := session.state
	if not check(reply.ok and session.revision == disk + 1 and s.nav.pos == to and s.journal.commands.has(command)
			and Snapshot.validate(session._character(s), s.world).ok, room.id + " durable entry: " + reply.code):
		return false
	if room.room_type not in Route.DungeonState.SAFE_POOL:
		return check(s.combat.status == "active" and s.rooms.picked == room.id and s.rooms.revision == previous.revision + 1
			and s.journal.opener.nav.pos == to, room.id + " active opening at the accepted foot")
	var encounter := Gates.encounter_id(s, room.id, 1)
	return check(s.rooms.trail == previous.trail + [room.id] and s.rooms.picked.is_empty() and s.rooms.attempts[room.id] == 1
		and s.rooms.revision == previous.revision + 2 and s.combat == before and not s.combat.cleared_nests.has(room.id)
		and not s.combat.resolved_ids.has(encounter) and not s.journal.events.has(encounter + ":won")
		and s.journal.settlement.safe and s.journal.settlement.room_id == room.id, room.id + " no invented battle")


func _hit(session: Session, ids: Array) -> bool:
	var tx := session._begin(session.state, "r6:shock:%d" % session.state.journal.serial)
	var reply := session._apply(tx, "A4", "hit", {"entity_ids": ids, "kind": "lightning"})
	if reply.ok:
		reply = session._commit(tx, reply.value)
	return reply.ok or check(false, "A4 hit/commit: " + reply.code)


func _clear(session: Session) -> bool:
	var encounter: String = session.state.combat.encounter_id
	var disk := session.revision
	for i in 1200:
		var c: Dictionary = session.state.combat
		if c.status != "active":
			return check(c.status == "won" and c.resolved_ids.get(encounter) == "won" and session.revision == disk + 1
				and session.state.journal.events.has(encounter + ":won"), "one durable A4 win " + encounter)
		if c.entities.is_empty():
			var step := session.step()
			if not step.ok:
				return check(false, "reinforce %s frame %d: %s" % [encounter, i, step.code])
		elif not _hit(session, c.entities.map(func(e): return e.id)):
			return false
	return check(false, "timeout " + encounter)


func _reload(session: Session, label: String) -> bool:
	var image := session._character(session.state).duplicate(true)
	var revision := session.revision
	var path := A5._role_path(session.save_root, F.ROLE)
	var digest := FileAccess.get_sha256(path)
	var result := session.resume(F.ROLE)
	return check(result.ok and session.revision == revision and session._character(session.state) == image
		and FileAccess.get_sha256(path) == digest, label + " exact resume: " + result.code)


func _regions(world: Dictionary, after_two: Dictionary) -> void:
	var future: Dictionary = world.rooms["c1.r04.a"]
	var locked: Dictionary = world.rooms["c1.r04.b"]
	var name := "passing"
	var game := Session.new(defs, folder.path_join(name))
	if not check(_request(name, "create", {"snapshot": after_two}).ok and game.resume(F.ROLE).ok,
			"passing slot at 2/10"):
		return
	var to := _approach(game, future, 4)
	var pass_through := game.dispatch("A8", "move", {"to": to, "radius": Session.BODY_RADIUS})
	check(pass_through.ok and not pass_through.value.has("auto_enter_room_id") and game.state.nav.pos == to
		and game.state.rooms == after_two.rooms and game.state.combat == after_two.combat and game.save().ok
		and _reload(game, "future bank"), "walking through an open future room grants no progress")
	var image := game._character(game.state).duplicate(true)
	check(not future.has_lock and not world.gate_by_cell.has(Grid.cell_key(future.gate)) and locked.has_lock
		and world.gate_by_cell.get(Grid.cell_key(locked.gate)) == locked.gate_id, "only physical locks indexed")
	for field in ["cells", "has_lock", "entry", "entry_cells", "retry"]:
		var incomplete := world.duplicate(true)
		incomplete.rooms[future.id].erase(field)
		check(Snapshot.validate(image, incomplete).code == "wrong_identity", "missing region field " + field)
	var fake := world.duplicate(true)
	fake.gate_by_cell[Grid.cell_key(future.gate)] = locked.gate_id
	check(Snapshot.validate(image, fake).code == "wrong_identity", "no extra gate index on an open bank")
	fake = world.duplicate(true)
	fake.rooms[future.id].entry_cells.append(future.gate)
	check(Snapshot.validate(image, fake).code == "wrong_identity", "reject false secondary entrance")
	for spot in [locked.inside, locked.gate, locked.cells.back()]:
		image.nav.pos = Grid.center(world, spot)
		check(not Snapshot.validate(image, world).ok, "still guarded: " + Grid.cell_key(spot))
	image.nav.pos = Grid.center(world, future.gate)
	check(Snapshot.validate(image, world).ok, "open landmark itself remains ordinary ground")
	image.terrain.revision = 1
	for key in ["edits", "bridges"]:
		image.terrain[key] = {Grid.cell_key(locked.gate): "." if key == "edits" else "temporary"}
		check(not Snapshot.validate(image, world).ok, "reject lock " + key)
		image.terrain[key] = {}
	var wet := image.duplicate(true)
	wet.water.levels[Grid.cell_key(future.gate)] = 99
	check(not Snapshot.validate(wet, world).ok, "open landmark cannot cover deep water")
	# Give a locked area a walkable hole within its envelope. Both supported
	# cell representations must leave it open, and still guard the adjacent tile.
	var shape := world.duplicate(true)
	var room: Dictionary = shape.rooms[F.FIRST]
	var hole := F.cell(6, 12)
	room.cells.erase(hole)
	var foot: Dictionary = samples.outside.duplicate(true)
	for mode in ["array", "dictionary"]:
		if mode == "dictionary":
			var members := {}
			for cell in room.cells:
				members[Grid.cell_key(cell)] = true
			room.cells = members
			room.erase("bounds")
		foot.nav.pos = F.center(hole)
		check(Snapshot.validate(foot, shape).ok, mode + " real hole is outside the locked region")
		foot.nav.pos = F.center(F.cell(7, 12))
		check(not Snapshot.validate(foot, shape).ok, mode + " adjacent locked member")
	print("R6_PASS future=", future.id, " foot=", to, " trail=", game.state.rooms.trail)


func _pursuit(session: Session, room: Dictionary) -> bool:
	var state := session.state
	var world: Dictionary = state.world
	var opened := session._character(state).duplicate(true)
	var foot := Grid.center(world, room.entry_cells[2])
	var other: Dictionary = world.rooms["c1.r03.b"]
	if not check(not room.has_lock and room.entry_cells.size() == 5 and foot != opened.nav.pos
			and opened.journal.opener.nav.pos == opened.nav.pos and _reload(session, "off-centre opening"),
			"open area accepts secondary entry"):
		return false
	_remember("open-entry", session)
	var bad := opened.duplicate(true)
	bad.journal.opener.nav.pos = Grid.center(world, room.gate)
	check(not Snapshot.validate(bad, world).ok, "open checkpoint cannot start outside the region")
	var exit_pos := Grid.center(world, room.gate)
	var moved := session.dispatch("A8", "move", {"to": exit_pos, "radius": Session.BODY_RADIUS})
	if not check(moved.ok and not moved.value.hit and session.state.nav.pos == exit_pos and session.state.rooms == opened.rooms
			and session.save().ok and _reload(session, "open pursuit"), "F5 after crossing back out"):
		return false
	_remember("pursuit", session)
	var chase := session._character(session.state).duplicate(true)
	chase.combat.entities[0].pos = Grid.center(world, room.outside)
	chase.nav.pos = Grid.center(world, other.entry_cells[1])
	check(Snapshot.validate(chase, world).ok and chase.rooms == opened.rooms, "enemy follows; other open branch remains unselected")
	var outside := Session.new(defs, folder.path_join("both-outside"))
	check(_request("both-outside", "create", {"snapshot": chase}).ok and outside.resume(F.ROLE).ok
		and outside._character(outside.state) == chase and outside.step().ok and outside.state.rooms == opened.rooms,
		"restore both combatants outside and continue the original attempt")
	var guarded: Dictionary = world.rooms["c1.r04.b"]
	for intruder in ["player", "enemy"]:
		bad = chase.duplicate(true)
		var actor: Dictionary = bad.nav if intruder == "player" else bad.combat.entities[0]
		actor.pos = Grid.center(world, guarded.inside)
		check(not Snapshot.validate(bad, world).ok, intruder + " cannot cross a closed lock during pursuit")
	bad = chase.duplicate(true)
	bad.combat.entities[0].home = Grid.center(world, room.gate)
	check(not Snapshot.validate(bad, world).ok, "roaming never changes the spawn cell")
	bad = chase.duplicate(true)
	bad.nav = bad.nav.merged({"pos": F.center(F.cell(5, 3)), "site": "D3"}, true)
	check(not Snapshot.validate(bad, world).ok, "pursuit stays on the same layout")
	print("R6_OPEN ", opened.combat.encounter_id, " inlet=", room.entry_cells[2], " foot=", opened.nav.pos,
		" outside=", exit_pos, " revision=", opened.rooms.revision)
	return true


func _locked_safe(world: Dictionary, after_three: Dictionary) -> void:
	var name := "locked-safe"
	var session := Session.new(defs, folder.path_join(name))
	var room: Dictionary = world.rooms["c1.r04.b"]
	if not check(_request(name, "create", {"snapshot": after_three}).ok and session.resume(F.ROLE).ok,
			"independent locked safe branch") or not _enter(session, room):
		return
	if not _reload(session, "locked safe without service"):
		return
	var progress: Dictionary = session.state.rooms
	var left := session.dispatch("A8", "move", {"to": Grid.center(world, room.outside), "radius": Session.BODY_RADIUS})
	check(left.ok and not left.value.hit and session.state.rooms == progress and progress.services.is_empty()
		and not Services.can_use(session.state, room.id) and session.save().ok and _reload(session, "left safe room"),
		"may leave a cleared lock without buying")
	var open: Dictionary = world.rooms["c1.r04.a"]
	var to := _approach(session, open, 1)
	var visit := session.dispatch("A8", "move", {"to": to, "radius": Session.BODY_RADIUS})
	check(visit.ok and session.state.nav.pos == to and session.state.rooms == progress and not visit.value.has("auto_enter_room_id")
		and session.save().ok and _reload(session, "skipped alternative"), "unchosen open bank allows transit only")
	if _enter(session, world.rooms["c1.r05.a"]) and _reload(session, "next battle without service"):
		check(not Services.can_use(session.state, room.id) and session.state.rooms.services.is_empty(),
			"cannot claim earlier safe service in the next room")


func _safe_faults(world: Dictionary, before: Dictionary) -> void:
	var id: String = before.rooms.trail.back()
	var encounter := Gates.encounter_id(before, id, 1)
	var name := "short-write"
	var game := ShortWriteSession.new(defs, folder.path_join(name))
	if not check(_request(name, "create", {"snapshot": before}).ok and game.resume(F.ROLE).ok, "short write shop"):
		return
	var digest := FileAccess.get_sha256(_file(name))
	var args := {"character_id": F.ROLE, "room_id": id, "option_id": "material:mortal",
		"expected_revision": before.rooms.revision}
	var failed := game.dispatch("RM", "service", args, "r6-buy")
	check(not failed.ok and failed.value.get("save_state") == "not_applied" and failed.value.retryable
		and game.revision == 0 and game._character(game.state) == before and FileAccess.get_sha256(_file(name)) == digest
		and not FileAccess.file_exists(_file(name) + ".tmp"), "short writer returned true; neither inventory nor command published")
	game.cut = false
	var retried := game.dispatch("RM", "service", args, "r6-buy")
	check(retried.ok and game.revision == 1 and game.state.actor.gold == before.actor.gold - 10
		and game.state.rooms.services.get(id) == "material:mortal" and _reload(game, "retry purchase"),
		"same command retries the failed write exactly once")
	print("R6_SHORT_WRITE ", failed.value.get("save_state"), " retry=", retried.code, " gold=", before.actor.gold,
		"->", game.state.actor.gold)
	for fault in ["win", "extra_event", "prior", "repeat", "pending", "receipt", "empty_id", "xp", "upkeep", "pickup", "revision",
			"option", "skip", "skip_stat", "duplicate", "future"]:
		var bad := before.duplicate(true)
		match fault:
			"win":
				bad.combat.cleared_nests[id] = encounter
				bad.combat.resolved_ids[encounter] = "won"
				bad.journal.events[encounter + ":won"] = true
				bad.combat.merge({"room_id": id, "nest_id": id, "encounter_id": encounter}, true)
			"extra_event": bad.journal.events[encounter + ":won"] = true
			"prior": bad.combat.cleared_nests.erase(F.FIRST)
			"repeat":
				bad.rooms.attempts[id] = 2
				bad.rooms.revision += 2
			"pending":
				bad.rooms.trail.pop_back()
				bad.rooms.picked = id
				bad.rooms.revision -= 1
			"receipt": bad.journal.settlement.encounter_id = bad.combat.encounter_id
			"empty_id": bad.journal.settlement.encounter_id = ""
			"xp": bad.journal.settlement.xp = 28
			"upkeep": bad.journal.settlement.upkeep = 1
			"pickup": bad.journal.picked_gold = 1
			"revision": bad.rooms.revision -= 2
			"option": bad.journal.settlement.pending_upgrades[0].option_ids[0] = "material:mortal"
			"skip": bad.journal.settlement.pending_upgrades[1].skip_id = "insight:99:skip"
			"skip_stat": bad.journal.settlement.pending_upgrades[0].skip_id = "levelup:2:skip"
			"duplicate":
				var group: Dictionary = bad.journal.settlement.pending_upgrades[0]
				group.choices[1] = group.choices[0]
				group.option_ids[1] = group.option_ids[0]
				bad.actor.levelup_choices = group.choices
			"future": bad.rooms.trail[-1] = "c1.r06.a"
		check(not Snapshot.validate(bad, world).ok, "reject safe room " + fault)


func _service_saves() -> void:
	var name := "chapter"
	var session := Session.new(defs, folder.path_join(name))
	if not check(_request(name, "create", {"snapshot": samples.fork}).ok and session.resume(F.ROLE).ok,
			"resume X0 fork for the full generated chapter"):
		return
	var world: Dictionary = session.state.world
	var claims := {
		"c1.r04.a": ["material:mortal", -10, 1],
		"c1.r06.a": ["supply:item_ri_little_light_gu", -10, 0],
		"c1.r07.a": ["nurture:0:weapon_ri_moon_blade", 0, -1],
		"c1.r09.a": ["event:qingmao_flower_wine:liquor_clue", 12, 1],
	}
	var s: Dictionary = samples.fork
	var shop := {}
	for depth in range(2, 10):
		var id: String = world.groups[depth][0]
		var room: Dictionary = world.rooms[id]
		if not _enter(session, room, 6 if depth == 6 else (0 if room.has_lock else 2)):
			return
		if depth == 3 and not _pursuit(session, room):
			return
		if session.state.combat.status == "active" and not _clear(session):
			return
		var before := session._character(session.state).duplicate(true)
		if not check(not before.is_empty() and Snapshot.validate(before, world).ok and Snapshot.follows(s, before),
				"controlled clear keeps all earlier receipts " + id):
			return
		s = before
		if depth == 2:
			_regions(world, before)
		if depth == 3:
			_locked_safe(world, before)
		if not claims.has(id):
			continue
		if not _reload(session, "unclaimed " + id):
			return
		if depth == 4:
			_safe_faults(world, before)
		var option: String = claims[id][0]
		var command := "service:" + id
		var view := before.merged({"world": world})
		var run: F.Run = F.actor_copy(defs, before.actor)
		var paid := Services.service(run, view, id, option)
		var marked := session.ports.invoke("RM", "service", view,
			{"room_id": id, "option_id": option, "expected_revision": before.rooms.revision}, command)
		if not check(paid.ok and marked.ok and marked.patch.rooms.services.get(id) == option,
				"%s %s R5 payment=%s RM receipt=%s" % [id, option, paid.code, marked.code]):
			return
		s = before.duplicate(true)
		s.actor = run.snapshot()
		s.rooms = marked.patch.rooms
		s.journal.commands[command] = true
		s.journal.serial += 1
		check(s.actor.gold == before.actor.gold + claims[id][1] and s.actor.refinement.materials.mortal \
			== before.actor.refinement.materials.mortal + claims[id][2], option + " changes balances exactly once")
		check(s.rooms.revision == 2 * depth + s.rooms.services.size() and Snapshot.validate(s, world).ok \
			and Snapshot.follows(before, s) and not Snapshot.follows(s, before), option + " forward only")

		var path := _file(name)
		var record := A5._normalize_snapshot(s, F.ROLE, 0, 2, F.TEMPLATE.char_id, session.revision + 1)
		var args := {"character_id": F.ROLE, "room_id": id, "option_id": option, "expected_revision": before.rooms.revision}
		var result := session.dispatch("RM", "service", args, command)
		if not check(A5._valid_value(record, 0, true) and result.ok and FileAccess.get_file_as_bytes(path).size() <= A5.MAX_BYTES,
				option + " A5 field and size limits"):
			return
		var readback := A5._read_record(path, {})
		if not check(readback.ok and readback.value == record and readback.value.rooms == s.rooms \
				and readback.value.actor == s.actor and readback.value.journal == s.journal \
				and Snapshot.validate(readback.value, world).ok and _reload(session, option),
				option + " exact A5 disk round trip"):
			return
		var repeated := session.dispatch("RM", "service", args, command)
		check(repeated.ok and repeated.value.get("duplicate") == true and session.revision == record.revision
			and session.dispatch("RM", "service", args, command + ":old").code == "stale",
			option + " duplicate and stale commands after resume")
		_remember(id, session)
		s = readback.value
		var restored: F.Run = F.actor_copy(defs, s.actor)
		match paid.value.kind:
			"material": check(restored.refinement.caravan_buys_wave == before.actor.refinement.caravan_buys_wave, "market independent of waves")
			"supply": check(restored.cult.chapter1_light_grants == 1, "supply count persisted")
			"nurture": check(restored.refinement.nurtured_weapons == {"slot_0": true}, "weapon protection persisted")
			"event": check(restored.refinement.partial_recipes.has("qingmao_liquor_clue"), "event clue persisted")
			_: check(false, "unknown service kind " + str(paid.value.kind))
		check(Services.service(restored, s.merged({"world": world}), id, option).code == "already_claimed" \
			and restored.snapshot() == s.actor, option + " no repeat on restore")
		print("R6_SERVICE ", id, ":1 ", option, " gold=", before.actor.gold, "->", s.actor.gold,
			" mortal=", before.actor.refinement.materials.mortal, "->", s.actor.refinement.materials.mortal,
			" revision=", s.rooms.revision, " ", ProjectSettings.globalize_path(path))
		if depth == 4:
			shop = s
			_service_battle(world, shop)
	if check(s.rooms.services.size() == claims.size() and not shop.is_empty(), "all four service ID shapes"):
		_service_rejections(world, shop, s)
		_boss(session)


func _service_battle(world: Dictionary, shop: Dictionary) -> void:
	var name := "withdraw"
	var session := Session.new(defs, folder.path_join(name))
	var room: Dictionary = world.rooms["c1.r05.b"]
	if not check(_request(name, "create", {"snapshot": shop}).ok and session.resume(F.ROLE).ok,
			"resume separate shop slot") or not _enter(session, room, 1):
		return
	var image := session._character(session.state).duplicate(true)
	check(image.combat.status == "active" and image.rooms.revision == 10 and image.rooms.services == shop.rooms.services \
		and Snapshot.validate(image, world).ok and Snapshot.follows(shop, image), "service plus active entry and opening")
	var broken := image.duplicate(true)
	broken.journal.opener.rooms.services = {}
	check(broken.rooms == image.rooms and not Snapshot.validate(broken, world).ok, "opening cannot forget the pre-battle claim")
	var enemy: Dictionary = image.combat.entities.front()
	for i in 100:
		if not session.state.combat.drops.is_empty():
			break
		if not _hit(session, [enemy.id]):
			return
	var source := "%s:%d:0" % [room.id, enemy.spawn_index]
	if not check(not session.state.combat.drops.is_empty(), "retry source on the floor"):
		return
	session.state.nav = session.state.nav.merged({"pos": session.state.combat.drops.front().pos}, true)
	if not check(session.step().ok and session.state.journal.picked_sources.has(source), "bank a coin before withdrawing"):
		return
	var leave := session.dispatch("RM", "retreat", {"confirmed": true, "character_id": F.ROLE,
		"expected_revision": image.rooms.revision}, "r6-withdraw")
	if not check(leave.ok and _reload(session, "withdraw"), "withdraw after claiming a service: " + leave.code):
		return
	var camp := session._character(session.state)
	check(camp.rooms.picked == room.id and camp.rooms.revision == 11 and camp.rooms.services == shop.rooms.services \
		and Snapshot.validate(camp, world).ok and Snapshot.follows(image, camp), "withdrawal preserves service and attempt")
	print("R6_CONTROLLED_BATTLE ", image.combat.encounter_id, " ", image.combat.status, "->", camp.combat.status,
		" revision=", image.rooms.revision, "->", camp.rooms.revision, " claims=", camp.rooms.services)
	if _enter(session, room, 3) and _reload(session, "retry"):
		check(session.state.rooms.attempts[room.id] == 2 and session.state.rooms.revision == 12
			and session.state.combat.resolved_ids[image.combat.encounter_id] == "retreat"
			and session.state.combat.encounter_id == F.ROLE + ":" + room.id + ":2", "re-enter same branch only")
		var retry := session._character(session.state).duplicate(true)
		check(retry.journal.opener.picked_sources.has(source) and Snapshot.follows(camp, retry),
			"a retry starts with the banked coin")
		retry.journal.opener.picked_sources.erase(source)
		check(not Snapshot.follows(camp, retry), "cannot remove a previous attempt's coin from the retry checkpoint")


func _boss_profiles(session: Session, room: Dictionary) -> void:
	# Controlled 9/10 prefix for the other difficulties. Generate each actual
	# A4 formation and both opening blocks anew; don't hand-edit boss records.
	var expected := {"easy": 462.4, "hard": 816.0, "inferno": 965.6}
	for difficulty in expected:
		var s := session.state.duplicate()
		s.actor = F.actor_copy(defs, s.actor.snapshot())
		s.actor.difficulty_id = difficulty
		s.nav = s.nav.merged({"site": room.site, "pos": Grid.center(s.world, room.outside)}, true)
		s.journal = s.journal.duplicate(true)
		s.journal.settlement.difficulty_id = difficulty
		# A different difficulty has a different roster. Do not transplant
		# the standard route's unclaimed spawns into this synthetic prefix.
		s.journal.ground.clear()
		var tx := session._begin(s, "r6-boss-" + difficulty)
		var reply := session._enter(tx, {"gate_id": room.gate_id, "expected_revision": s.rooms.revision})
		if not check(reply.ok, "generate " + difficulty + " boss: " + reply.code):
			continue
		tx.next.journal.commands[tx.id] = true
		tx.next.journal.serial += 1
		var image := session._character(tx.next)
		var q := Route.quota(room, difficulty)
		var name: String = "boss-" + difficulty
		var game := Session.new(defs, folder.path_join(name))
		var stored := _request(name, "create", {"snapshot": image})
		check(stored.ok and game.resume(F.ROLE).ok and game._character(game.state) == image
			and is_equal_approx(image.combat.spawn.boss_hp, expected[difficulty])
			and image.combat.entities.back().max_hp == q.boss_hp and image.combat.spawn.left == q.total - 4,
			difficulty + " scaled once and resumed: " + stored.code)
		print("R6_BOSS_PROFILE ", difficulty, " hp=", q.boss_hp, " escorts=", q.total, " A5=", stored.code)


func _half_health(session: Session) -> bool:
	# Apply exactly half health through the native hit path, then let X store
	# the real frame (including the arena, combat RNG and warning cooldowns).
	var tx := session._begin(session.state, "r6-half")
	var s: Dictionary = tx.next
	s.actor = F.actor_copy(defs, s.actor.snapshot())
	var sim := Snapshot.Adapter.restore(s.actor, s.combat, s.nav.pos)
	if not check(sim != null, "restore native boss arena"):
		return false
	var view := session._view(s, true)
	var frame := Snapshot.Adapter.new()
	frame.begin(sim, view, session.ports.services(view))
	frame.move_player = Session.Tick._move.bind(session, tx)
	sim.hold_gu_fire = true
	sim.step(Session.Tick.DT, Vector2.ZERO, false, Vector2.ZERO)
	var boss: Dictionary = sim.enemies.back()
	sim._damage_enemy(boss, boss.max_hp / 2.0, false, false, "moon", 0.0, 0.0, boss.pos)
	var result := Session.Tick._finish_frame(session, tx, sim, frame)
	tx.battle_dt = Session.Tick.DT
	if result.ok:
		result = session._commit(tx, result.value)
	return check(result.ok and session.state.combat.entities.back().hp == 340.0
		and session.state.combat.spawn.left == 1, "native 340/680 with one escort queued: " + result.code)


func _boss(session: Session) -> void:
	var world: Dictionary = session.state.world
	var room: Dictionary = world.rooms["c1.r10.a"]
	_boss_profiles(session, room)
	if not _enter(session, room) or not _reload(session, "boss opening"):
		return
	var opening: Dictionary = session.state.combat
	var boss: Dictionary = opening.entities.back()
	if not check(opening.boss and opening.entities.size() == 5 and boss.is_boss and boss.spawn_index == 4
			and opening.spawn.boss_hp == 680.0 and opening.spawn.boss_spawned and not opening.spawn.boss_pending
			and not opening.spawn.boss_defeated and opening.checkpoint.opening.entities == opening.entities
			and opening.next_uid == 6, "four escorts plus one boss, one checkpoint"):
		return
	_remember("boss-opening", session)
	if not _half_health(session) or not check(session.save().ok and _reload(session, "boss half"), "boss F5"):
		return
	var half := session._character(session.state).duplicate(true)
	_remember("boss-half", session)
	_boss_faults(half, world, false)
	print("R6_BOSS ", opening.encounter_id, " hp=", half.combat.entities.back().hp, "/", opening.spawn.boss_hp,
		" uid=", boss.uid, " left=", half.combat.spawn.left, " acc=", half.combat.spawn.acc)
	for i in 100:
		if session.state.combat.spawn.boss_defeated:
			break
		if not _hit(session, [boss.id]):
			return
	var c: Dictionary = session.state.combat
	if not check(c.spawn.boss_spawned and c.spawn.boss_defeated and not c.spawn.boss_pending
			and c.entities.size() == 4 and c.spawn.left == 1 and c.status == "active"
			and session.state.rooms.trail.size() == 9 and session.save().ok and _reload(session, "boss down, escorts remain"),
			"no premature terminal payout"):
		return
	_remember("escorts", session)
	var resurrected := half.duplicate(true)
	resurrected.combat.next_uid = c.next_uid
	check(Snapshot.validate(resurrected, world).ok and session._storage("save", F.ROLE,
		{"snapshot": resurrected, "expected_revision": session.revision}).code == "stale",
		"an earlier valid frame cannot respawn the boss without a rewind")
	_rewind(session._character(session.state))
	if not _clear(session) or not _reload(session, "terminal"):
		return
	var terminal := session._character(session.state).duplicate(true)
	var inspect := session.dispatch("RM", "inspect")
	check(inspect.ok and inspect.value.chapter_complete and inspect.value.choices.is_empty()
		and terminal.rooms.trail.size() == 10 and terminal.rooms.revision == 24 and terminal.rooms.services.size() == 4
		and terminal.combat.cleared_nests.size() == 6 and terminal.combat.spawn.left == 0
		and terminal.combat.spawn.boss_defeated and not terminal.journal.settlement.has("clear_gold")
		and terminal.journal.events.has(opening.encounter_id + ":won"), "chapter complete, six victories and four safe rooms")
	_remember("terminal", session)
	_boss_faults(terminal, world, true)
	var revision := session.revision
	var path := A5._role_path(session.save_root, F.ROLE)
	var hash_before := FileAccess.get_sha256(path)
	for i in 2:
		var result := session.step()
		check(result.ok and result.events.is_empty() and session.state.actor.gold == terminal.actor.gold
			and session.state.rooms == terminal.rooms and session.state.combat == terminal.combat
			and session.state.journal.settlement == terminal.journal.settlement and session.revision == revision
			and session.resume(F.ROLE).ok and session._character(session.state) == terminal,
			"terminal reread, no new boss, reward or revision")
	var rollback := session._storage("save", F.ROLE, {"snapshot": half, "expected_revision": revision})
	check(rollback.code == "stale" and FileAccess.get_sha256(path) == hash_before, "no rollback to live boss")
	print("R6_TERMINAL ", terminal.rooms.trail, " rooms=", terminal.rooms.revision, " disk=", revision,
		" gold=", terminal.actor.gold, " hunt=", terminal.journal.settlement.xp, " ", ProjectSettings.globalize_path(path))


func _boss_faults(image: Dictionary, world: Dictionary, terminal: bool) -> void:
	var name := "corrupt-end" if terminal else "corrupt-boss"
	if not check(_request(name, "create", {"snapshot": image}).ok, name + " initial"):
		return
	var digest := FileAccess.get_sha256(_file(name))
	var faults := ["pending", "spawned", "defeated", "scaled", "cursor", "missing", "flag", "left", "limit", "rng", "uid"]
	if not terminal:
		faults.append_array(["identity", "phase", "max_hp", "slot", "checkpoint", "opener-gold", "opener-sources",
			"missing-history", "arena"])
	for fault in faults:
		var bad := image.duplicate(true)
		var c: Dictionary = bad.combat
		match fault:
			"pending": c.spawn.boss_pending = true
			"spawned": c.spawn.boss_spawned = false
			"defeated": c.spawn.boss_defeated = not terminal
			"scaled": c.spawn.boss_hp *= 1.2
			"cursor": c.spawn.cursor += 1
			"missing": c.erase("spawn")
			"flag": c.boss = false
			"left": c.spawn.left += 1
			"limit": c.spawn.max_alive += 1
			"rng": c.spawn.rng_state = "bad"
			"uid": c.next_uid = 5
			"identity": c.entities.back().boss_arena_id = "stone_forest"
			"phase": c.checkpoint.opening.entities.back().phase = 2
			"max_hp": c.entities.back().max_hp *= 1.2
			"slot": c.entities.back().spawn_index = 3
			"checkpoint": c.checkpoint.opening.entities.pop_back()
			"opener-gold": bad.journal.opener.room_gold += 10
			"opener-sources": bad.journal.opener.picked_sources["foreign"] = true
			"missing-history": bad.journal.opener.picked_sources.clear()
			"arena": c.arena.boss_spawned = false
		var result := _request(name, "save", {"snapshot": bad, "expected_revision": 0})
		check(result.code == "corrupt" and FileAccess.get_sha256(_file(name)) == digest,
			name + " reject " + fault)
	var role: Dictionary = _request(name, "load").value.character
	role.combat.spawn.boss_defeated = not terminal
	var encoded := A5._encode(role)
	check(not Snapshot.validate(role, world).ok and A5._write_raw(_file(name), encoded, {})
		and _request(name, "load").code == "corrupt" and FileAccess.get_file_as_bytes(_file(name) + ".recoverable") == encoded,
		name + " even with a correct checksum")


func _rewind(after_kill: Dictionary) -> void:
	var name := "rewind"
	var game := Session.new(defs, folder.path_join(name))
	if not check(_request(name, "create", {"snapshot": after_kill}).ok and game.resume(F.ROLE).ok,
			"resume before rewind"):
		return
	var opener: Dictionary = game.state.journal.opener
	var start: Dictionary = game.state.combat.checkpoint.opening
	var key: String = start.room_id + ":4:0"
	var coin: Dictionary = game.state.combat.drops.filter(func(d): return d.kind == "gold").front()
	game.state.nav = game.state.nav.merged({"pos": coin.pos}, true)
	if not check(game.step().ok and game.state.journal.picked_sources.has(key) and game.state.journal.picked_gold == coin.val
			and game.save().ok and _reload(game, "contact pickup"), "bank the boss drop before death"):
		return
	var saved := game._character(game.state).duplicate(true)
	var lethal := game._begin(game.state, "r6-lethal")
	lethal.next.journal.hp = 0.0
	var rewound := game._commit(lethal, {})
	if not check(rewound.ok and game.state.combat.rewound and game.state.actor.cicada_uses == 1
			and game.state.combat.entities == start.entities and game.state.combat.spawn == start.spawn
			and game.state.combat.next_uid == saved.combat.next_uid and game.state.combat.checkpoint.is_empty()
			and game.state.journal.opener.is_empty() and game.state.rooms == opener.rooms and game.state.nav == opener.nav
			and game.state.journal.picked_sources == opener.picked_sources and game.state.journal.picked_gold == 0
			and game.state.actor.gold == opener.actor.gold and game.state.journal.events.has(start.encounter_id + ":rewind"),
			"restore both openers with original loot, same attempt, high-water UID and cost: " + rewound.code):
		return
	if not check(game.save().ok and _reload(game, "rewound boss"), "rewind saved"):
		return
	var image := game._character(game.state).duplicate(true)
	_remember("rewound", game)
	var bad := image.duplicate(true)
	bad.combat.next_uid = start.next_uid
	check(not Snapshot.follows(saved, bad), "rewind cannot reuse previously issued UIDs")
	bad = image.duplicate(true)
	bad.journal.picked_sources.clear()
	check(Snapshot.follows(saved, image) and not Snapshot.follows(saved, bad) and not Snapshot.follows(image, bad),
		"rewind cannot drop historical sources or undo a later pickup")
	bad = image.duplicate(true)
	bad.journal.events.erase(start.encounter_id + ":rewind")
	check(not Snapshot.validate(bad, game.state.world).ok, "rewind requires event")
	bad = image.duplicate(true)
	bad.combat.checkpoint = saved.combat.checkpoint
	bad.journal.opener = saved.journal.opener
	check(not Snapshot.validate(bad, game.state.world).ok, "cannot restore a consumed checkpoint")
	print("R6_REWIND ", start.encounter_id, " uid=", start.next_uid, "->", image.combat.next_uid,
		" picked=", saved.journal.picked_gold, "->", image.journal.picked_gold, " uses=", image.actor.cicada_uses)
	var second := game._begin(game.state, "r6-second-death")
	second.next.journal.hp = 0.0
	var defeat := game._commit(second, {})
	check(defeat.ok and game.state.combat.status == "defeat" and game.state.rooms.picked == start.room_id
		and game.state.rooms.revision == image.rooms.revision + 1 and game.state.rooms.trail.size() == 9
		and game.state.actor.cicada_uses == 1 and Gates.retry_ready(game.state) and _reload(game, "defeat after rewind"),
		"second death resolves defeat once and saves camp")


func _service_rejections(world: Dictionary, shop: Dictionary, full: Dictionary) -> void:
	var initial_checks := checks
	var initial_failures := failures
	var id := "c1.r04.a"
	var option := "material:mortal"
	var other := "supply:item_ri_little_light_gu"
	# A syntactically valid claim and a matching revision must not turn the
	# official first combat room into a market, even on a real A5 save.
	var forged: Dictionary = samples.fork.duplicate(true)
	forged.rooms.services[F.FIRST] = option
	forged.rooms.revision += 1
	forged.journal.serial += 1
	forged.journal.commands["fake-service"] = true
	var name := "fake-service"
	if not check(_request(name, "create", {"snapshot": samples.fork}).ok, "create valid slot before forged purchase"):
		return
	var digest := FileAccess.get_sha256(_file(name))
	var refused := _request(name, "save", {"snapshot": forged, "expected_revision": 0})
	check(not refused.ok and refused.code == "corrupt" and FileAccess.get_sha256(_file(name)) == digest \
		and _request(name, "load").value.revision == 0, "A5 rejects first-room service and preserves original slot")
	var wrong := world.duplicate(true)
	wrong.rooms[F.RELIC].room_type = "shop_room"
	check(Snapshot.validate(shop, wrong).code == "wrong_identity", "cannot turn the real second room into a shop")
	wrong = world.duplicate(true)
	wrong.groups[4].reverse()
	check(Snapshot.validate(shop, wrong).code == "wrong_identity", "check later candidate order too")
	wrong = world.duplicate(true)
	wrong.rooms.erase(id)
	check(Snapshot.validate(shop, wrong).code == "wrong_identity", "claimed room must exist in the rebuilt world")
	wrong = F.world().duplicate(true)
	wrong.groups.erase(2)
	wrong.rooms.erase(F.RELIC)
	wrong.rooms.erase(F.MINE)
	check(Snapshot.validate(samples.fork, wrong).code == "wrong_identity", "D3 always requires both groups")
	for entries in [null, [], {42: option}, {"unknown": option}, {F.FIRST: option}, {"c1.r06.a": option},
			{"c1.r04.b": "event:qingmao_flower_wine:leave"},
			full.rooms.services.merged({"c1.r04.b": "event:qingmao_flower_wine:leave"})]:
		var bad := shop.duplicate(true)
		bad.rooms.services = entries
		if entries is Dictionary:
			bad.rooms.revision = 2 * bad.rooms.trail.size() + entries.size()
		check(Snapshot.validate(bad, world).code == "corrupt", "invalid services " + str(entries))
	var faults := {
		id: ["", 1, null, &"material:mortal", "material:", "supply:", "material:mortal:0", "material::mortal",
			"material:mor tal", "supply:item\tid", "material:mortal\n", "supply:item\u3000id", "nurture:0:weapon", "shop:item"],
		"c1.r07.a": ["event:story:leave", "nurture:", "nurture:0", "nurture::weapon", "nurture:0:",
			"nurture:-1:weapon", "nurture:x:weapon", "nurture:0:we apon", "nurture:0:weapon:extra"],
		"c1.r09.a": [option, "event:", "event:story", "event::choice", "event:story:", "event:sto ry:leave", "event:a:b:c"],
	}
	for room_id in faults:
		for invalid in faults[room_id]:
			var bad := full.duplicate(true)
			bad.rooms.services[room_id] = invalid
			check(Snapshot.validate(bad, world).code == "corrupt", "invalid %s option %s" % [room_id, str(invalid)])
	for revision in [8, 10]:
		var bad := shop.duplicate(true)
		bad.rooms.revision = revision
		check(Snapshot.validate(bad, world).code == "corrupt", "wrong service revision " + str(revision))
	var changed := shop.duplicate(true)
	changed.rooms.services[id] = other
	check(Snapshot.validate(changed, world).ok and not Snapshot.follows(shop, changed), "cannot exchange a paid option")
	var too_many := full.duplicate(true)
	too_many.rooms.revision = shop.rooms.revision + 1
	check(not Snapshot.follows(shop, too_many), "one revision cannot add three receipts")
	# The later snapshot has more rooms, events, commands and revisions. Each
	# variant validates by itself; the previous service history must still win.
	for action in ["remove_all", "remove_first", "replace_first"]:
		var later := full.duplicate(true)
		match action:
			"remove_all": later.rooms.services.clear()
			"remove_first": later.rooms.services.erase(id)
			"replace_first": later.rooms.services[id] = other
		later.rooms.revision = 2 * later.rooms.trail.size() + later.rooms.services.size()
		check(Snapshot.validate(later, world).ok and not Snapshot.follows(shop, later), "later save cannot " + action)
	var shorter := full.duplicate(true)
	shorter.rooms.trail.pop_back()
	check(not Snapshot.validate(shorter, world).ok and not Snapshot.follows(full, shorter), "cannot truncate a serviced trail")
	check(Snapshot.validate(shop, world).ok and Snapshot.validate(full, world).ok and Snapshot.follows(shop, full),
		"original service records still valid after all refusals")
	print("R6_SERVICE_REJECTIONS checks=", checks - initial_checks, " failures=", failures - initial_failures,
		" forged_first=", refused.code)


# The real first-clear slot can consume both upgrades without entering a new
# room. Compute the expected actor on a separate copy before the public intent.
func _upgrade_saves() -> void:
	var name := "upgrade"
	var session := Session.new(defs, folder.path_join(name))
	if not check(_request(name, "create", {"snapshot": samples.fork}).ok and session.resume(F.ROLE).ok,
			"resume independent first-clear upgrade slot"):
		return
	for kind in ["levelup", "insight"]:
		var before := session._character(session.state).duplicate(true)
		var old_revision := session.revision
		var actor: F.Run = session.state.actor
		var groups := Services.pending_upgrades(actor)
		if not check(groups == before.journal.settlement.pending_upgrades and not groups.is_empty() \
				and groups[0].kind == kind and not groups[0].option_ids.is_empty(), "first outstanding " + kind):
			return
		var option: String = groups[0].option_ids[0]
		var choice = groups[0].choices[0]
		var expected: F.Run = F.actor_copy(defs, before.actor)
		var picked := Services.choose_upgrade(expected, option)
		if not check(picked.ok and picked.value.gain > 0, "private confirmation " + option):
			return
		var command := "r6:" + option
		var args := {"character_id": F.ROLE, "option_id": option, "expected_revision": before.rooms.revision}
		var journal: Dictionary = before.journal.duplicate(true)
		journal.commands[command] = true
		journal.serial += 1
		journal.settlement.pending_upgrades = picked.value.pending_upgrades
		var saved := session.dispatch("RM", "choose_upgrade", args, command)
		if not check(saved.ok and session.revision == old_revision + 1 and saved.value == picked.value \
				and actor.snapshot() == before.actor, option + " automatic save: " + saved.code):
			return
		session = Session.new(defs, folder.path_join(name))
		var loaded := session.resume(F.ROLE)
		if not check(loaded.ok and session.revision == old_revision + 1, "resume " + option + ": " + loaded.code):
			return
		var after := session._character(session.state).duplicate(true)
		var restored: F.Run = session.state.actor
		check(Snapshot.validate(loaded.value.character).ok and Snapshot.validate(after, session.state.world).ok \
			and after.actor == expected.snapshot() and after.journal == journal and after.rooms == before.rooms \
			and Services.pending_upgrades(restored) == journal.settlement.pending_upgrades,
			option + " actor, RNG, commands, room revision and pending receipt")
		if kind == "levelup":
			check(restored.stats_bonus.get(choice.stat) == actor.stats_bonus.get(choice.stat, 0) + choice.value \
				and restored.compute_stats() == actor.compute_stats({}, "", choice) and restored.compute_stats() != actor.compute_stats() \
				and restored.pending_levelups == 0 and restored.insight_pending_levels == 1 \
				and restored.insight_offers == actor.insight_offers, "stat active, same pending insight")
		else:
			var preview := actor.preview_level_insight(choice)
			check(restored.insight[choice] == preview.after and restored.marks[choice] == actor.marks[choice] + preview.marks_gain \
				and restored.stats_bonus == actor.stats_bonus and Services.pending_upgrades(restored).is_empty(),
				"insight and marks active, previous bonus kept, pending empty")
		var digest := FileAccess.get_sha256(_file(name))
		var archive := folder.path_join("upgrade/" + kind + ".v1")
		check(DirAccess.copy_absolute(_file(name), archive) == OK and FileAccess.get_sha256(archive) == digest,
			option + " retain exact post-confirmation bytes")
		var duplicate := session.dispatch("RM", "choose_upgrade", args, command)
		var retry := session.dispatch("RM", "choose_upgrade", args, command + ":again")
		check(duplicate.ok and duplicate.value.get("duplicate") == true and not retry.ok and retry.code == "stale" \
			and session._character(session.state) == after and session.revision == old_revision + 1,
			option + " same command duplicate, old option with fresh command stale")
		# Supply the CURRENT disk revision: only follows() can stop this valid
		# earlier character. Both snapshots have identical rooms.
		check(Snapshot.follows(before, after) and not Snapshot.follows(after, before), option + " command history is monotone")
		var rollback := _request(name, "save", {"snapshot": before, "expected_revision": session.revision})
		var tx := _request(name, "commit", {"tx_id": "rollback-" + kind, "expected_revision": session.revision,
			"changes": {"character": {"snapshot": before}, "account": {}}})
		check(not rollback.ok and rollback.code == "stale" and not tx.ok and tx.code == "stale" \
			and FileAccess.get_sha256(_file(name)) == digest \
			and _request(name, "load").value.character == loaded.value.character, option + " refuse rollback without rewriting")
		print("R6_UPGRADE ", option, " gain=", picked.value.gain, " pending=", Services.pending_upgrades(restored).size(),
			" rooms=", after.rooms.revision, " disk=", session.revision, " retry=", retry.code,
			" rollback_save=", rollback.code, " rollback_commit=", tx.code, " ", ProjectSettings.globalize_path(archive))


# Use -- --r6-write, then -- --r6-read in a different process with the same
# isolated user://. The reference contains only comparisons, never a fallback
# for A5. Each case gets the exact on-disk role, index and account bytes.
func _remember(stage: String, session: Session) -> void:
	if "--r6-write" not in OS.get_cmdline_user_args():
		return
	var root := folder.path_join("cold-" + stage)
	if not check(DirAccess.make_dir_recursive_absolute(root.path_join("characters")) == OK, stage + " cold root"):
		return
	var digests := {}
	for file in ["account.v1", "index.v1", "characters/" + F.ROLE + ".v1"]:
		var src := session.save_root.path_join(file)
		var dst := root.path_join(file)
		if not check(DirAccess.copy_absolute(src, dst) == OK and FileAccess.get_sha256(src) == FileAccess.get_sha256(dst),
				stage + " exact archive " + file):
			return
		digests[file] = FileAccess.get_sha256(src)
	var first := Session.new(defs, root)
	first.state = session.state.duplicate()
	first.revision = session.revision
	var before := session._character(session.state).duplicate(true)
	var inspect := session.dispatch("RM", "inspect")
	var step := first.step()
	if not check(inspect.ok and step.ok and first.revision == session.revision and session._character(session.state) == before,
			stage + " uninterrupted first frame"):
		return
	cold[stage] = {"root": root, "image": before, "revision": session.revision, "view": inspect.value,
		"after": first._character(first.state).duplicate(true), "events": step.events,
		"digests": digests}


func _cold_write() -> void:
	if not check(cold.has_all(["opening", "gap", "fork", "open-entry", "pursuit", "c1.r04.a", "c1.r06.a",
			"c1.r07.a", "c1.r09.a", "boss-opening", "boss-half", "escorts", "rewound", "terminal"]),
			"all cold starts captured"):
		return
	var file := FileAccess.open(COLD_FILE, FileAccess.WRITE)
	if not check(file != null, "open cold reference"):
		return
	file.store_var({"pid": OS.get_process_id(), "cases": cold})
	file.flush()
	check(file.get_error() == OK, "write cold reference")
	file.close()
	print("R6_COLD_WRITE pid=", OS.get_process_id(), " stages=", cold.size(), " ", ProjectSettings.globalize_path(folder))


func _cold_read() -> void:
	var file := FileAccess.open(COLD_FILE, FileAccess.READ)
	if not check(file != null, "run --r6-write in the same isolated user directory first"):
		return
	var stored: Dictionary = file.get_var()
	file.close()
	if not check(stored.pid != OS.get_process_id() and stored.cases.size() == 14, "separate Godot reader process"):
		return
	for stage in stored.cases:
		var test: Dictionary = stored.cases[stage]
		var game := Session.new(defs, test.root)
		var restored := game.resume(F.ROLE)
		if not check(restored.ok and game.revision == test.revision, stage + " cold load: " + restored.code):
			continue
		var image := game._character(game.state)
		var view := game.dispatch("RM", "inspect")
		check(view.ok and view.value == test.view and image == test.image, stage + " cold candidates, nav and all blocks")
		var frame := game.step()
		check(frame.ok and frame.events == test.events and game._character(game.state) == test.after,
			stage + " exact uninterrupted first frame")
		check(game.revision == test.revision and game.state.rooms == image.rooms and game.state.actor.gold == image.actor.gold
			and game.state.journal.commands == image.journal.commands and game.state.journal.events == image.journal.events
			and test.digests.keys().all(func(path): return FileAccess.get_sha256(test.root.path_join(path)) == test.digests[path]),
			stage + " no new payment, command, receipt or disk write")
		if stage == "gap":
			for i in 31:
				if not game.step().ok:
					check(false, "cold reinforcement frame " + str(i))
					return
			check(game.state.combat.entities.size() == 1 and game.state.combat.entities[0].spawn_index == 4
				and game.state.combat.spawn.left == 5 and game.state.combat.spawn.cursor == 5,
				"first cold reinforcement arrives on schedule exactly once")
		print("R6_COLD_READ pid=", OS.get_process_id(), " writer=", stored.pid, " stage=", stage,
			" rooms=", image.rooms.revision, " disk=", test.revision, " uid=", image.combat.get("next_uid", 0),
			" queue=", image.combat.get("spawn", {}).get("left", 0), " gold=", image.actor.gold)
