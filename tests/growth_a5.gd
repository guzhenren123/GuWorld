extends SceneTree

const PORT = preload("res://rules/growth/save/port.gd")

var checks := 0
var failures := 0
var root_path := ""
var writer_calls := 0
var fail_write_at := -1
var stop_root := ""
var stop_sequence: Array = []
var stop_ordinal := -1
var stop_reached := false
var stop_stopped := false


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func _write_with_failure(path: String, bytes: PackedByteArray) -> bool:
	writer_calls += 1
	if fail_write_at > 0 and writer_calls == fail_write_at:
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.flush()
	var ok := file.get_error() == OK and file.get_position() == bytes.size()
	file.close()
	return ok


func _args(extra := {}) -> Dictionary:
	var result := {"root": root_path}
	for key in extra:
		result[key] = extra[key]
	return result


func _run() -> void:
	root_path = "user://growth/a5-isolated-%d" % OS.get_process_id()
	_remove_tree(root_path)
	_test_independent_roles()
	_test_save_and_resume()
	_test_transaction_recovery()
	_test_stop_after_sidecars()
	_test_rejections_and_backup()
	_remove_tree(root_path)
	print("GROWTH_A5 checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _test_independent_roles() -> void:
	var a := PORT.resolve("create", {}, _args({
		"character_id": "demo-a", "seed": 0, "template_id": "ferry",
		"snapshot": {
			"world_diff": {"ferry4:27:3": "open"},
			"character": {"id": "demo-a", "inventory": ["gu_anchor"], "water": 3},
			"position": {"band": 4, "x": 27.5, "y": 3.5},
			"explored": ["D3", "D4"],
			"enemies": [{"id": "demo-a:monkey:1", "hp": 18}],
			"projectiles": [{"id": "demo-a:shot:1", "x": 4}],
			"pending": [{"id": "demo-a:drop:1", "kind": "relic"}],
			"rollback": {"encounter_id": "demo-a:monkey:1", "water": 3},
			"journal": {"serial": 2, "commands": [{1: "dig"}], "events": [], "opener": {"hp": 15}, "hp": 12},
			"combat": {"uid_map": {7: {"uid": 7, "hp": 18}}, "tint": Color(0.1, 0.2, 0.3, 0.4)},
		},
	}))
	var b := PORT.resolve("create", {}, _args({
		"character_id": "demo-b", "seed": 17, "template_id": "ferry",
		"snapshot": {
			"world_diff": {}, "character": {"id": "demo-b", "inventory": ["gu_river"]},
			"position": {"band": 4, "x": 5.5, "y": 3.5}, "explored": ["D3"],
		},
	}))
	check(a.ok and b.ok, "create two independent growth roles")
	var listed := PORT.resolve("list", {}, _args())
	check(listed.ok and listed.value.characters.size() == 2, "list exposes both role slots")
	var loaded_a := PORT.resolve("load", {}, _args({"character_id": "demo-a"}))
	var loaded_b := PORT.resolve("load", {}, _args({"character_id": "demo-b"}))
	check(loaded_a.ok and loaded_b.ok, "load both roles")
	check(loaded_a.value.character.world.diff.get("ferry4:27:3") == "open"
		and loaded_b.value.character.world.diff.is_empty(), "world differences do not cross slots")
	check(loaded_a.value.character.character.inventory == ["gu_anchor"]
		and loaded_b.value.character.character.inventory == ["gu_river"], "backpacks do not cross slots")
	check(loaded_a.value.character.position.x == 27.5 and loaded_b.value.character.position.x == 5.5,
		"positions remain per-role")
	check(loaded_a.value.character.journal is Dictionary
		and loaded_a.value.character.journal.serial == 2
		and loaded_a.value.character.journal.commands[0][1] == "dig"
		and loaded_a.value.character.combat.uid_map[7].uid == 7,
		"structured journal and integer uid keys survive unchanged")
	check(is_equal_approx(loaded_a.value.character.combat.tint.r, 0.1)
		and is_equal_approx(loaded_a.value.character.combat.tint.g, 0.2)
		and is_equal_approx(loaded_a.value.character.combat.tint.b, 0.3)
		and is_equal_approx(loaded_a.value.character.combat.tint.a, 0.4),
		"Color values survive snapshot validation and reload")


func _test_save_and_resume() -> void:
	var before := PORT.resolve("load", {}, _args({"character_id": "demo-a"}))
	var snapshot: Dictionary = before.value.character.duplicate(true)
	snapshot.world.diff["ferry4:33:4"] = "open-low"
	snapshot.character.inventory.append("drop_stone")
	snapshot.enemies[0].hp = 7
	snapshot.projectiles.append({"id": "demo-a:shot:2", "x": 9})
	snapshot.pending.append({"id": "demo-a:choice:1", "kind": "reward"})
	snapshot.rollback["checkpoint"] = "after-dig"
	var saved := PORT.resolve("save", {"character_id": "demo-a", "snapshot": snapshot},
		_args({"character_id": "demo-a", "expected_revision": 0, "snapshot": snapshot}))
	check(saved.ok and saved.value.revision == 1, "save increments role revision")
	var resumed := PORT.resolve("load", {}, _args({"character_id": "demo-a"}))
	check(resumed.ok and resumed.value.character.world.diff.get("ferry4:33:4") == "open-low"
		and resumed.value.character.character.inventory.has("drop_stone")
		and int(resumed.value.character.enemies[0].hp) == 7
		and resumed.value.character.projectiles.size() == 2
		and resumed.value.character.pending.size() == 2
		and resumed.value.character.rollback.checkpoint == "after-dig",
		"world inventory combat pending and rollback survive restart")
	var other := PORT.resolve("load", {}, _args({"character_id": "demo-b"}))
	check(other.ok and other.value.character.revision == 0 and other.value.character.world.diff.is_empty(),
		"resuming one role leaves the other unchanged")
	var old_b: Dictionary = other.value.character.duplicate(true)
	var rename_failed := PORT.resolve("save", {}, _args({
		"character_id": "demo-b", "expected_revision": 0,
		"snapshot": old_b,
		"io": {"rename": Callable(self, "_rename_fail_on_replace")},
	}))
	var still_old := PORT.resolve("load", {}, _args({"character_id": "demo-b"}))
	check(not rename_failed.ok and rename_failed.code == "io_error"
		and still_old.ok and still_old.value.character.revision == 0
		and still_old.value.character.character.inventory == old_b.character.inventory,
		"failed replacement rename restores the old role file")


func _test_transaction_recovery() -> void:
	var loaded := PORT.resolve("load", {}, _args({"character_id": "demo-a"}))
	var revision: int = loaded.value.revision
	var changes := {
		"character": {"character": {"inventory": ["gu_anchor", "claim_relic"]}},
		"account": {"claim_id": "relic:stone"},
	}
	var first := PORT.resolve("commit", {}, _args({
		"character_id": "demo-a", "tx_id": "claim-a-1", "expected_revision": revision,
		"changes": changes,
	}))
	check(first.ok and first.value.revision == revision + 1, "commit returns a durable receipt")
	var repeated := PORT.resolve("commit", {}, _args({
		"character_id": "demo-a", "tx_id": "claim-a-1", "expected_revision": 0,
		"changes": changes,
	}))
	check(repeated.ok and repeated.value == first.value, "repeated tx id reuses original receipt")
	var second_slot := PORT.resolve("commit", {}, _args({
		"character_id": "demo-b", "tx_id": "claim-b-1", "expected_revision": 0,
		"changes": {"character": {"character": {"inventory": ["gu_river", "claim_relic"]}},
			"account": {"claim_id": "relic:stone"}},
	}))
	check(not second_slot.ok and second_slot.code == "already_claimed", "second slot cannot claim the same account item")

	var next_revision: int = int(first.value.revision)
	writer_calls = 0
	fail_write_at = 3
	var interrupted := PORT.resolve("commit", {}, _args({
		"character_id": "demo-a", "tx_id": "claim-a-2", "expected_revision": next_revision,
		"changes": {"character": {"character": {"inventory": ["gu_anchor", "claim_relic", "new_drop"]}},
			"account": {"dao": 1}},
		"writer": Callable(self, "_write_with_failure"),
	}))
	check(not interrupted.ok and interrupted.code == "io_error", "injected write failure interrupts transaction")
	fail_write_at = -1
	var recovered := PORT.resolve("recover", {}, _args({"tx_id": "claim-a-2"}))
	check(recovered.ok and recovered.value.account.dao == 1 and recovered.value.revision == next_revision + 1,
		"recover completes an interrupted transaction")
	var loaded_after := PORT.resolve("load", {}, _args({"character_id": "demo-a"}))
	check(loaded_after.ok and loaded_after.value.account.dao == 1
		and loaded_after.value.character.character.inventory.has("new_drop"),
		"fresh load sees complete character and account state")
	var recovered_again := PORT.resolve("recover", {}, _args({"tx_id": "claim-a-2"}))
	check(recovered_again.ok and recovered_again.value == recovered.value, "recovery is idempotent")


func _test_stop_after_sidecars() -> void:
	for ordinal in [4, 7, 10, 11]:
		var case_root := "user://growth/a5-isolated-%d-stop-%d" % [OS.get_process_id(), ordinal]
		_remove_tree(case_root)
		var create_args := {"root": case_root, "character_id": "demo-a", "seed": 0,
			"generator_version": 1, "template_id": "stop-after"}
		var created := PORT.resolve("create", {}, create_args)
		check(created.ok, "stop_after %d creates isolated role" % ordinal)
		var old := PORT.resolve("load", {}, {"root": case_root, "character_id": "demo-a"})
		check(old.ok, "stop_after %d reads old baseline" % ordinal)
		if not old.ok:
			_remove_tree(case_root)
			continue
		var old_role: Dictionary = old.value.character.duplicate(true)
		var new_role: Dictionary = old_role.duplicate(true)
		new_role.character.inventory = ["q:stop:%d" % ordinal]
		new_role.actor.inventory = ["q:stop:%d" % ordinal]
		var new_account: Dictionary = old.value.account.duplicate(true)
		new_account["q_token"] = "q:stop:%d" % ordinal
		var request := {
			"root": case_root, "character_id": "demo-a", "tx_id": "stop-after-%d" % ordinal,
			"expected_revision": int(old.value.revision),
			"changes": {"character": {"replace": new_role}, "account": {"replace": new_account}},
			"io": {"write": Callable(self, "_stop_write"), "rename": Callable(self, "_stop_rename"),
				"remove": Callable(self, "_stop_remove")},
		}
		stop_root = case_root
		stop_sequence = []
		stop_ordinal = ordinal
		stop_reached = false
		stop_stopped = false
		var interrupted := PORT.resolve("commit", {}, request)
		var expected_step := "rename:/characters/demo-a.v1->/characters/demo-a.v1.previous" \
			if ordinal == 4 else ("rename:/account.v1->/account.v1.previous" \
			if ordinal == 7 else ("rename:/transactions/stop-after-10.v1->/transactions/stop-after-10.v1.previous"
			if ordinal == 10 else "rename:/transactions/stop-after-11.v1.tmp->/transactions/stop-after-11.v1"))
		var expected_commit: bool = interrupted.ok if ordinal == 11 else (not interrupted.ok and interrupted.code == "io_error")
		check(expected_commit and stop_reached and stop_stopped
			and stop_sequence.size() >= ordinal and stop_sequence[ordinal - 1] == expected_step,
			"stop_after %d freezes after the selected rename" % ordinal)
		var first := _stop_readback(case_root)
		var second := _stop_readback(case_root)
		var index_ok: bool = not first.is_empty() and first.index.characters.size() == 1 \
			and first.index.characters[0].character_id == "demo-a" \
			and first.index.characters[0].revision == first.revision
		var old_image: bool = not first.is_empty() and first.revision == int(old.value.revision) \
			and first.account_revision == int(old.value.account_revision)
		var new_image: bool = not first.is_empty() and first.revision == int(old.value.revision) + 1 \
			and first.account_revision == int(old.value.account_revision) + 1
		check(not first.is_empty() and first == second and index_ok and (old_image or new_image),
			"stop_after %d recovers a complete stable image twice" % ordinal)
		if ordinal in [10, 11]:
			var replay_args := request.duplicate(true)
			replay_args.erase("io")
			var replay_before := PORT.resolve("commit", {}, replay_args)
			var replay_before_again := PORT.resolve("commit", {}, replay_args)
			var progress: Dictionary = first.character.duplicate(true) if not first.is_empty() else {}
			if not progress.is_empty():
				progress.position["resume_tick"] = ordinal
			var saved := PORT.resolve("save", {}, {
				"root": case_root, "character_id": "demo-a",
				"expected_revision": int(first.get("revision", -1)), "snapshot": progress,
			})
			var after := _stop_readback(case_root)
			var replay_after := PORT.resolve("commit", {}, replay_args)
			var replay_after_again := PORT.resolve("commit", {}, replay_args)
			check(replay_before.ok and replay_before_again.ok
				and replay_before.value == replay_before_again.value
				and saved.ok and not after.is_empty()
				and after.revision == first.revision + 1
				and after.account_revision == first.account_revision
				and replay_after.ok and replay_after_again.ok
				and replay_after.value == replay_before.value
				and replay_after.value == replay_after_again.value,
				"stop_after %d recovers, saves +1, and replays the original receipt" % ordinal)
		_remove_tree(case_root)


func _stop_write(path: String, bytes: PackedByteArray) -> bool:
	if stop_stopped or not path.begins_with(stop_root + "/"):
		return false
	var step := "write:" + path.trim_prefix(stop_root)
	if not _stop_begin(step):
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.flush()
	var complete := file.get_error() == OK and file.get_position() == bytes.size()
	file.close()
	if complete and stop_reached:
		stop_stopped = true
	return complete


func _stop_rename(from: String, to: String) -> bool:
	if stop_stopped or not from.begins_with(stop_root + "/") or not to.begins_with(stop_root + "/"):
		return false
	var step := "rename:" + from.trim_prefix(stop_root) + "->" + to.trim_prefix(stop_root)
	if not _stop_begin(step):
		return false
	var complete := DirAccess.rename_absolute(from, to) == OK
	if complete and stop_reached:
		stop_stopped = true
	return complete


func _stop_remove(path: String) -> bool:
	return not stop_stopped and path.begins_with(stop_root + "/") and DirAccess.remove_absolute(path) == OK


func _stop_begin(step: String) -> bool:
	stop_sequence.append(step)
	if stop_sequence.size() == stop_ordinal:
		stop_reached = true
	return true


func _stop_readback(case_root: String) -> Dictionary:
	var recovered := PORT.resolve("recover", {}, {"root": case_root})
	var role := PORT.resolve("load", {}, {"root": case_root, "character_id": "demo-a"})
	var index := PORT.resolve("list", {}, {"root": case_root})
	if not recovered.ok or not role.ok or not index.ok:
		return {}
	return {
		"character": role.value.character.duplicate(true),
		"account": role.value.account.duplicate(true),
		"revision": int(role.value.revision),
		"account_revision": int(role.value.account_revision),
		"index": index.value.duplicate(true),
	}


func _test_rejections_and_backup() -> void:
	var stale := PORT.resolve("save", {"character_id": "demo-a", "snapshot": {}},
		_args({"character_id": "demo-a", "expected_revision": 0, "snapshot": {}}))
	check(not stale.ok and stale.code == "stale", "stale save is rejected")
	var bad_tx := PORT.resolve("commit", {}, _args({
		"character_id": "demo-a", "tx_id": "claim-a-3", "expected_revision": 99,
		"changes": {"character": {}, "account": {}},
	}))
	check(not bad_tx.ok and bad_tx.code == "stale", "stale transaction is rejected")

	var role_path := root_path.path_join("characters").path_join("demo-b.v1")
	var file := FileAccess.open(role_path, FileAccess.WRITE)
	file.store_buffer(var_to_bytes({"format": 1, "checksum": "bad", "payload": {}}))
	file.close()
	var damaged := PORT.resolve("load", {}, _args({"character_id": "demo-b"}))
	check(not damaged.ok and damaged.code == "corrupt", "corrupt role is refused")
	check(FileAccess.file_exists(role_path + ".recoverable"), "corrupt role keeps a recoverable copy")

	var unknown := PORT.resolve("load", {}, _args({"character_id": "demo-a"}))
	var unknown_path := root_path.path_join("characters").path_join("demo-a.v1")
	var envelope: Variant = bytes_to_var(FileAccess.get_file_as_bytes(unknown_path))
	envelope.payload.schema = 99
	var payload_bytes := var_to_bytes(envelope.payload)
	envelope.checksum = payload_bytes.hex_encode().sha256_text()
	file = FileAccess.open(unknown_path, FileAccess.WRITE)
	file.store_buffer(var_to_bytes(envelope))
	file.close()
	unknown = PORT.resolve("load", {}, _args({"character_id": "demo-a"}))
	check(not unknown.ok and unknown.code == "unknown_version", "unknown role version is refused")
	check(FileAccess.file_exists(unknown_path + ".recoverable"), "unknown role keeps a recoverable copy")
	check(unknown.is_empty() or unknown.value.is_empty(), "bad reads do not expose mutable state")


func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entries: Array[String] = []
	while true:
		var name := dir.get_next()
		if name.is_empty():
			break
		entries.append(name)
	dir.list_dir_end()
	for name in entries:
		var child := path.path_join(name)
		if DirAccess.dir_exists_absolute(child):
			_remove_tree(child)
		else:
			DirAccess.remove_absolute(child)
	DirAccess.remove_absolute(path)


func _rename_fail_on_replace(from: String, to: String) -> bool:
	if from.ends_with(".tmp") and to.ends_with(".v1"):
		return false
	return DirAccess.rename_absolute(from, to) == OK
