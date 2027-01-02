extends "res://tests/growth_acceptance/interruptions.gd"

# A separate process per break / recovery. Only the test process itself
# can stop here; the production port has just completed a real rename.
var cut := 0
const CUTS := {
	4: "rename:/characters/demo-a.v1->/characters/demo-a.v1.previous",
	7: "rename:/account.v1->/account.v1.previous",
	10: "rename:/transactions/q-g1-a-1.v1->/transactions/q-g1-a-1.v1.previous",
	11: "rename:/transactions/q-g1-a-1.v1.tmp->/transactions/q-g1-a-1.v1",
}


func _marker_path(ordinal: int) -> String:
	# Keep the witness outside the storage tree whose contents we compare.
	return "user://break%d.marker" % ordinal


func _end(ok: bool) -> bool:
	if ok and CUTS.has(cut) and sequence.size() == cut and sequence.back() == CUTS[cut]:
		var marker := FileAccess.open(_marker_path(cut), FileAccess.WRITE)
		marker.store_string(JSON.stringify({"pid": OS.get_process_id(), "steps": sequence, "root": root}))
		marker.close()
		print("Q_BREAK ", cut, " ", sequence)
		OS.kill(OS.get_process_id())
		push_error("Q: interrupted process continued")
		return false
	return ok


func _save_again(q, stage: String, request: Dictionary, image: Dictionary) -> void:
	# A stale prepared receipt must not roll the role back after later progress.
	var receipt := _receipt(image, request)
	var first := _call("commit", request)
	var unchanged: bool = _recover() == image
	var progress: Dictionary = image.character.duplicate(true)
	progress.meta.tick = 8117
	var saved := _call("save", {"snapshot": progress, "expected_revision": image.revision})
	var wanted := image.duplicate(true)
	wanted.revision += 1
	wanted.index.characters[0].revision = wanted.revision
	wanted.character = progress.duplicate(true)
	wanted.character.revision = wanted.revision
	var advanced := _recover()
	var second := _call("commit", request)
	var last := _recover()
	var valid: bool = first.ok and second.ok and first.value == receipt and second.value == receipt \
		and unchanged and saved.ok and advanced == wanted and last == wanted
	q.record("G1.3-08/" + stage, "A5", valid, {"receipt_before": first.code, "receipt_after": second.code,
		"equal": first.value == receipt and second.value == receipt, "save": saved.code,
		"role_revisions": [image.revision, advanced.get("revision"), last.get("revision")],
		"account_revisions": [image.account_revision, advanced.get("account_revision"), last.get("account_revision")],
		"same_image": unchanged, "saved_image": advanced == wanted, "final_image": last == wanted, "error": recovery_error})


func _write_fixture(path: String, data: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(data)
	file.close()


func _damage(q, seed_value: int, kind: String) -> void:
	var group := "damaged-%d-%s" % [seed_value, kind]
	var session = q.session
	session.save_root = q.prefix + group
	var ready: bool = session.create("b", 17 - seed_value, q.TEMPLATE).ok and session.create("a", seed_value, q.TEMPLATE).ok
	if not ready:
		q.unavailable("G1.3-09/" + group, "A5/X", "creation")
		return
	var before: Dictionary = q.snapshot()
	var path: String = session.save_root + "/characters/a.v1"
	var other: String = session.save_root + "/characters/b.v1"
	var original := FileAccess.get_file_as_bytes(path)
	var neighbor := FileAccess.get_file_as_bytes(other)
	var bad := original.slice(0, 2)
	if kind == "identity":
		bad = neighbor
	elif kind == "version":
		var record: Dictionary = bytes_to_var(original)
		record.payload.generator_version = 999
		record.payload.meta.generator_version = 999
		record.checksum = var_to_bytes(record.payload).hex_encode().sha256_text()
		bad = var_to_bytes(record)
	_write_fixture(path + ".previous", original)
	_write_fixture(path, bad)
	var resumed: Dictionary = session.resume("a")
	var saved: Dictionary = session.save()
	var preserved: bool = FileAccess.get_file_as_bytes(path) == bad and FileAccess.get_file_as_bytes(other) == neighbor \
		and FileAccess.get_file_as_bytes(path + ".previous") == original and q.differences(before).is_empty()
	_write_fixture(path, FileAccess.get_file_as_bytes(path + ".previous"))
	var restored: bool = session.resume("a").ok and q.differences(before).is_empty()
	q.record("G1.3-09/" + group, "A5/X", not resumed.ok and not saved.ok and preserved and restored,
		{"seed": seed_value, "input": kind, "resume": resumed.code, "save": saved.code,
		"previous_and_neighbor_unchanged": preserved, "restored": restored})


func _water_saves(q) -> void:
	# A pre-flow v1 save had cell depths in both snapshots. The current gate
	# need not match the checkpoint, and a missing grid is not a legacy grid.
	root = q.prefix + "water-snapshots"
	var session = q.session
	session.save_root = root
	var trip = q.Trips.new()
	if not session.create("demo-b", 17, q.TEMPLATE).ok or not session.create(ROLE, 0, q.TEMPLATE).ok \
			or not trip.enter_nest(q) or not session.dispatch("A3", "set_gate", {"mode": "down"}).ok \
			or not session.dispatch("A3", "freeze", {"cells": [C.cell(Vector2i(43, 8))], "ticks": 9}).ok \
			or not session.save().ok:
		q.unavailable("G1.3-09/water", "Q", "two characters, active nest, gate change and ice required")
		return
	var current: Dictionary = q.snapshot()
	var original := _call("load")
	if not original.ok or not current.journal.opener.has("water") or not current.water.has("flow") \
			or not current.journal.opener.water.has("flow"):
		q.unavailable("G1.3-09/water", "A3/A5/X", "missing live or checkpoint water")
		return
	var revision: int = original.value.revision
	var path := root + "/characters/demo-a.v1"
	var other := root + "/characters/demo-b.v1"
	var other_hash := FileAccess.get_sha256(other)
	for kind in ["legacy", "live-grid", "opening-grid", "live-wheel", "opening-tracks"]:
		if not session.resume("demo-b").ok:
			q.unavailable("G1.3-09/water", "A5/X", "cannot switch to control character")
			return
		var control: Dictionary = q.snapshot()
		var control_revision: int = session.revision
		var role: Dictionary = original.value.character.duplicate(true)
		if kind in ["legacy", "live-grid", "opening-grid"]:
			for water in [role.water, role.journal.opener.water]:
				water.erase("flow")
				for key in ["D4", "E4", "E5", "D5", "D6", "E6"]:
					water.levels.erase(key)
		match kind:
			"live-grid": role.water.erase("levels")
			"opening-grid": role.journal.opener.water.erase("levels")
			"live-wheel": role.water.flow.wheel = "false"
			"opening-tracks": role.journal.opener.water.flow.tracks = "false"
		# Use the public writer in the isolated root so the wire representation
		# is valid. Check the intended input actually reached disk before resume.
		var put := _call("save", {"snapshot": role, "expected_revision": revision})
		var disk := _call("load")
		if not put.ok or not disk.ok or disk.value.character.water != role.water \
				or disk.value.character.journal.opener.water != role.journal.opener.water:
			q.unavailable("G1.3-09/" + kind, "Q/A5", "fixture not stored: " + put.code + "/" + disk.code)
			return
		revision = disk.value.revision
		var old_hash := FileAccess.get_sha256(path)
		var result: Dictionary = session.resume(ROLE)
		var same: bool = old_hash != "" and old_hash == FileAccess.get_sha256(path) \
			and other_hash != "" and other_hash == FileAccess.get_sha256(other)
		var delta: Array = q.differences(current if kind == "legacy" else control)
		var valid: bool = not result.ok and result.events.is_empty() and result.patch.is_empty() \
			and session.revision == control_revision
		var evidence := {"case": kind, "resume": result.code, "changed": delta, "disk_unchanged": same,
			"role": session.state.meta.character_id, "revision": session.revision}
		if kind == "legacy":
			var live: Dictionary = session.state.water.get("flow", {})
			var start: Dictionary = session.state.journal.opener.get("water", {}).get("flow", {})
			evidence.live = live
			evidence.opening = start
			valid = result.ok and session.revision == revision and live.get("route") == ["E4", "E5", "D5", "D6", "E6"] \
				and start.get("route") == ["E4", "D4"] and live.get("tracks") == true and start.get("wheel") == true \
				and live.get("pressure", 0) > start.get("pressure", 0)
		q.record("G1.3-09/" + kind, "A3/A5/X", valid and same and delta.is_empty(), evidence)


func measure(q, stage: String) -> void:
	port = load("res://rules/growth/save/port.gd")
	if stage.begins_with("break"):
		if not _setup(q.prefix + stage):
			q.unavailable("G1.3-07", "Q", "not a new root")
			return
		var old := _initial(q, "G1.3-07/" + stage)
		if old.is_empty():
			return
		var input := _request(old)
		_write_fixture(q.prefix + stage + ".bin", var_to_bytes([old, input]))
		cut = int(stage.trim_prefix("break"))
		_commit(input)
		q.record("G1.3-07/kill", "Q", false, {"stage": stage, "steps": sequence})
	elif stage.begins_with("recover"):
		var ordinal := int(stage.trim_prefix("recover"))
		root = q.prefix + "break" + str(ordinal)
		if not FileAccess.file_exists(root + ".bin") or not FileAccess.file_exists(_marker_path(ordinal)):
			q.unavailable("G1.3-07/" + stage, "Q", "interruption evidence missing")
			return
		var witness = JSON.parse_string(FileAccess.get_file_as_string(_marker_path(ordinal)))
		if not witness is Dictionary or witness.get("root") != root or not witness.get("steps") is Array \
				or witness.steps.size() != ordinal or witness.steps.back() != CUTS.get(ordinal):
			q.unavailable("G1.3-07/" + stage, "Q", "interruption marker does not match cut")
			return
		var fixture: Array = bytes_to_var(FileAccess.get_file_as_bytes(root + ".bin"))
		var old: Dictionary = fixture[0]
		var wanted := _expected(old, fixture[1])
		var tries := []
		var images := []
		for i in 2:
			recovery_error = ""
			var readback := _recover()
			images.append(readback)
			tries.append({"error": recovery_error, "role": readback.get("revision"),
					"account": readback.get("account_revision"), "index": readback.get("index")})
		var after: Dictionary = images[0]
		var fresh: bool = after == wanted
		var listing := _call("list")
		var loaded := _call("load")
		q.record("G1.3-07/" + stage, "A5", (after == old or fresh) and images[0] == images[1] and listing.ok and loaded.ok,
			{"root": root, "attempts": tries, "list": listing.code, "load": loaded.code,
			"image": "old" if after == old else ("new" if fresh else "incomplete"), "repeat_equal": images[0] == images[1]})
		if fresh and images[0] == images[1]:
			_save_again(q, stage, fixture[1], wanted)
		else:
			q.unavailable("G1.3-08/" + stage, "A5", "no stable new image for receipt replay")
	elif stage == "store":
		if not _setup(q.prefix + "replay"):
			q.unavailable("G1.3-08", "Q", "not a new root")
			return
		var old := _initial(q, "G1.3-08/" + stage)
		if old.is_empty():
			return
		var request := _request(old)
		request.changes.character.replace.terrain.revision = 8117
		var wanted := _expected(old, request)
		var receipt := _receipt(wanted, request)
		var result := _commit(request)
		var observed := _recover()
		_write_fixture(q.prefix + "control.bin", var_to_bytes([request, receipt, wanted]))
		q.record("G1.3-08/commit", "A5", result.ok and result.value == receipt and observed == wanted,
			{"receipt": result.value, "exact_receipt": result.value == receipt, "exact_image": observed == wanted})
		if await q.mount("corrupt", false):
			for seed_value in [0, 17]:
				for kind in ["truncate", "identity", "version"]:
					_damage(q, seed_value, kind)
			_water_saves(q)
	elif stage == "replay":
		root = q.prefix + stage
		if not FileAccess.file_exists(q.prefix + "control.bin"):
			q.unavailable("G1.3-08/cold-replay", "Q", "control fixture missing")
			return
		var control: Array = bytes_to_var(FileAccess.get_file_as_bytes(q.prefix + "control.bin"))
		var replay := _call("commit", control[0])
		var stale := _call("commit", control[0].merged({"tx_id": "q:g1:new"}, true))
		var after := _recover()
		q.record("G1.3-08/cold-replay", "A5", replay.ok and replay.value == control[1] \
			and stale.code == "stale" and stale.events.is_empty() and stale.patch.is_empty() \
			and after == control[2] and after.character.terrain.revision == 8117,
			{"same_id": replay.code, "receipt": replay.value, "stale": stale.code, "identical": after == control[2],
				"terrain": after.character.terrain.revision, "account": after.account_revision, "role": after.revision})
