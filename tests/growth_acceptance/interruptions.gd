extends RefCounted

# Storage-level probes only. Use a fresh on-disk A5 store for EACH interruption.
# No user files are copied, replaced or cleaned up by this test.
const C = preload("res://tests/growth_acceptance/g1_cases.gd")
const Q = preload("res://tests/growth_acceptance/g1_checks.gd")
const ROLE := "demo-a"
const ITEM := "q:ore:1"

var port
var root := ""
var sequence := []
var fault := {}
var reached := false
var stopped := false
var recovery_error := ""


func _call(op: String, args := {}) -> Dictionary:
	return port.resolve(op, {}, args.merged({"root": root, "character_id": ROLE}, true))


func _setup(path: String) -> bool:
	root = path
	sequence = []
	fault = {}
	reached = false
	stopped = false
	recovery_error = ""
	if DirAccess.dir_exists_absolute(root):
		return false
	return _call("create", {"seed": 0, "generator_version": 1, "template_id": "q-storage"}).ok


func _begin(step: String) -> bool:
	if stopped:
		return false
	sequence.append(step)
	if fault.get("ordinal") == sequence.size() and fault.step == step:
		reached = true
		if fault.phase == "fail_before":
			return false
	return true


func _end(ok: bool) -> bool:
	# Freeze the durable image after the selected operation. Deny ALL later
	# changes, including rollback/cleanup, until recovery without hooks.
	if ok and reached and fault.phase == "stop_after":
		stopped = true
	return ok


func _write(path: String, bytes: PackedByteArray) -> bool:
	if not path.begins_with(root + "/") or not _begin("write:" + path.trim_prefix(root)):
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.flush()
	var complete := file.get_error() == OK and file.get_position() == bytes.size()
	file.close()
	return _end(complete)


func _rename(from: String, to: String) -> bool:
	if not from.begins_with(root + "/") or not to.begins_with(root + "/"):
		return false
	if not _begin("rename:" + from.trim_prefix(root) + "->" + to.trim_prefix(root)):
		return false
	return _end(DirAccess.rename_absolute(from, to) == OK)


func _remove(path: String) -> bool:
	return not stopped and path.begins_with(root + "/") and DirAccess.remove_absolute(path) == OK


func _recover() -> Dictionary:
	# No injected writer on reopen. Read through A5's public API and check both
	# the role and the user-visible index, including the account revision.
	var recovered := _call("recover")
	if not recovered.ok:
		recovery_error = "recover:" + recovered.code
		return {}
	var role := _call("load")
	var index := _call("list")
	if not role.ok or not index.ok:
		recovery_error = "load:%s list:%s" % [role.code, index.code]
		return {}
	var readback: Dictionary = role.value.duplicate(true)
	readback.index = index.value
	return readback


func _commit(request: Dictionary) -> Dictionary:
	return _call("commit", request.duplicate(true).merged({"io": {"write": _write, "rename": _rename, "remove": _remove}}))


func _initial(q, label: String) -> Dictionary:
	var old := _recover()
	var entries: Array = old.get("index", {}).get("characters", [])
	if entries.size() != 1 or entries[0].get("character_id") != ROLE or entries[0].get("revision") != 0 \
			or old.get("revision") != 0 or old.get("account_revision") != 0 \
			or old.get("character", {}).get("character_id") != ROLE or old.character.get("seed") != 0:
		q.record(label, "A5", false, {"error": recovery_error, "initial": old})
		return {}
	return old


func _request(old: Dictionary) -> Dictionary:
	var role: Dictionary = old.character.duplicate(true)
	role.actor.inventory = [ITEM]
	role.character.inventory = [ITEM]
	var account: Dictionary = old.account.duplicate(true)
	account.q_token = "q:receipt:1"
	return C.commit_input(old.revision, {"replace": role}, {"replace": account})


# Build the entire expected readback before commit. A successful control
# enumerates file operations; it must not decide what persisted state is valid.
func _expected(old: Dictionary, request: Dictionary) -> Dictionary:
	var image := old.duplicate(true)
	image.character = request.changes.character.replace.duplicate(true)
	image.account = request.changes.account.replace.duplicate(true)
	image.revision += 1
	image.character.revision = image.revision
	image.index.characters[0].revision = image.revision
	image.account_revision += 1
	return image


func _receipt(image: Dictionary, request: Dictionary) -> Dictionary:
	var receipt := image.duplicate(true)
	receipt.erase("index")
	receipt.tx_id = request.tx_id
	receipt.character_id = ROLE
	return receipt


func run(q) -> void:
	port = load("res://rules/growth/save/port.gd")
	if port == null or not _setup(q.prefix + "tx-control"):
		q.unavailable("G1.3-07/08", "A5", "storage control missing")
		return
	var old := _initial(q, "G1.3-07/control")
	if old.is_empty():
		return
	var request := _request(old)
	var new := _expected(old, request)
	var receipt := _receipt(new, request)
	var control := _commit(request)
	var schedule := C.fault_points(sequence)
	var observed := _recover()
	var valid: bool = control.ok and not schedule.is_empty() and observed == new
	q.record("G1.3-07/control", "A5", valid, {"code": control.code, "steps": sequence, "error": recovery_error,
		"exact_image": observed == new, "expected": {} if valid else new, "actual": {} if valid else observed})
	if not valid:
		return
	var replay := _call("commit", request.duplicate(true))
	var stale := _call("commit", request.merged({"tx_id": "q-g1-stale"}, true))
	var same: bool = control.value == receipt and replay.ok and replay.value == receipt and not stale.ok and stale.code == "stale" \
		and stale.patch.is_empty() and stale.events.is_empty() and _recover() == new
	q.record("G1.3-08/replay", "A5", same, {"same_id": replay.code, "other_id": stale.code,
		"original_receipt": control.value == receipt, "replayed_receipt": replay.value == receipt})
	for point in schedule:
		var path: String = q.prefix + "tx-%02d-%s" % [point.ordinal, point.phase]
		if not _setup(path) or _recover() != old:
			q.unavailable("G1.3-07", "A5", "initial image differs: " + path)
			continue
		fault = point
		var reply := _commit(request)
		var injected: bool = reached and (stopped if point.phase == "stop_after" else not reply.ok)
		if not injected:
			q.unavailable("G1.3-07", "A5", "fault not reached: " + str(point))
			continue
		var first := _recover()
		var second := _recover()
		var outcome := "old" if first == old else ("new" if first == new else "incomplete")
		q.record("G1.3-07/interruption", "A5", Q.atomic(old, new, first, second),
			{"root": root, "fault": fault, "commit": reply.code, "image": outcome,
				"repeat_equal": first == second, "error": recovery_error})
