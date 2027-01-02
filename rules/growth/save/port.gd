extends RefCounted

# A5 owns persistence for the growth mode only.  The default namespace is
# deliberately separate from run.v1, dungeon.v1, and the old journal saves.
# Callers may pass {"root": "...", "io": {...}} in args for an isolated test
# store.  The injected writer receives (path, PackedByteArray) and returns bool.

const RoomSnapshot = preload("res://rules/growth/rooms/snapshot.gd")

# File/envelope v1 is independent of the version of the generated map.
const SCHEMA := 1
const FILE_FORMAT := 1
const GENERATOR_VERSION := 1
const DEFAULT_ROOT := "user://growth/v1"
const MAX_BYTES := 16 * 1024 * 1024
const INDEX_NAME := "index.v1"
const ACCOUNT_NAME := "account.v1"
const CHARACTERS_DIR := "characters"
const TRANSACTIONS_DIR := "transactions"

# An ambiguous write must not be followed by another debit from stale memory.
# Only an explicit, successful load of this slot releases the write barrier.
static var _unresolved := {}


static func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
	match op:
		"list":
			return list(args)
		"create":
			return create(state, args)
		"save":
			return save(state, args)
		"load":
			return _load_slot(args)
		"commit":
			return commit(state, args)
		"recover":
			return recover(args)
		_:
			return _error("unsupported")


static func list(args: Dictionary = {}) -> Dictionary:
	var recovery := _recover_all(args)
	if not recovery.ok:
		return recovery
	var root := _root(args)
	var index_result := _read_index(root, args, true)
	if not index_result.ok:
		return index_result
	var characters: Dictionary = index_result.value.characters
	var ids: Array = characters.keys()
	ids.sort()
	var entries: Array = []
	for id in ids:
		entries.append(characters[id])
	return _ok({"characters": entries})


static func create(state: Dictionary = {}, args: Dictionary = {}) -> Dictionary:
	var character_id := _requested_character_id(state, args)
	if not _valid_id(character_id):
		return _error("bad_input")
	var initial := _initial_dictionary(state, args)
	if initial.get("snapshot") is Dictionary:
		initial = initial.snapshot
	var seed_value: Variant = args.get("seed", state.get("seed", initial.get("seed", 0)))
	if not seed_value is int:
		return _error("bad_input")
	var generator_version: Variant = args.get("generator_version",
		state.get("generator_version", initial.get("generator_version", GENERATOR_VERSION)))
	if not generator_version is int or generator_version not in [GENERATOR_VERSION, RoomSnapshot.VERSION]:
		return _error("unsupported")
	var default_template := "growth_default"
	if generator_version == RoomSnapshot.VERSION and initial.get("actor") is Dictionary:
		default_template = str(initial.actor.get("char_id", ""))
	var template_id := str(args.get("template_id", state.get("template_id", initial.get("template_id", default_template))))
	if template_id.is_empty() or template_id.length() > 128:
		return _error("bad_input")

	var root := _root(args)
	var recovery := _recover_all(args)
	if not recovery.ok:
		return recovery
	var index_result := _read_index(root, args, true)
	if not index_result.ok:
		return index_result
	var index: Dictionary = index_result.value
	var role_path := _role_path(root, character_id)
	if _unresolved.has(role_path):
		return _uncertain(role_path)
	var recovered: Dictionary = index_result.recovered
	if not recovered.has(character_id) and (index.characters.has(character_id) or _exists(role_path, args)):
		return _error("already_exists")

	var account_result := _read_account(root, args, index.characters.is_empty())
	if not account_result.ok:
		return account_result
	var account_created := bool(account_result.get("missing", false))
	var account_record: Dictionary = account_result.value
	var error := _header_error(initial, character_id, seed_value, generator_version, template_id)
	if not error.is_empty():
		return _error(error)
	var role := _normalize_snapshot(initial, character_id, seed_value, generator_version, template_id, 0)
	var validation := _validate_snapshot(role, character_id)
	if not validation.ok:
		return validation

	# A retry from a still-open roster may have just recovered its own create.
	# Only acknowledge the exact initial image; never replace a different slot.
	if recovered.has(character_id):
		if not _same_record(recovered[character_id], role):
			return _error("already_exists")
		return _saved(role, account_record)

	# Creation never overwrites an existing account.
	if account_created and not _write_record(_account_path(root), account_record, args):
		return _error("io_error")
	if not _write_record(role_path, role, args):
		if account_created:
			_remove(_account_path(root), args)
		return _error("io_error")
	index.characters[character_id] = _index_entry(role)
	if not _write_record(_index_path(root), index, args):
		# If rollback is blocked, keep the account with the formal role.
		if _remove(role_path, args) and account_created:
			_remove(_account_path(root), args)
		return _error("io_error")
	return _saved(role, account_record)


static func save(state: Dictionary = {}, args: Dictionary = {}) -> Dictionary:
	var recovery := _recover_all(args)
	if not recovery.ok:
		return recovery
	var character_id := _requested_character_id(state, args)
	if not _valid_id(character_id):
		return _error("bad_input")
	var root := _root(args)
	var path := _role_path(root, character_id)
	if _unresolved.has(path):
		return _uncertain(path)
	var role_result := _read_role(root, character_id, args)
	if not role_result.ok:
		return role_result
	var current: Dictionary = role_result.value
	var account_result := _read_account(root, args, false)
	if not account_result.ok:
		return account_result
	var account_record: Dictionary = account_result.value
	var expected_revision: Variant = args.get("expected_revision", state.get("expected_revision", null))
	if expected_revision != null:
		if not expected_revision is int or int(expected_revision) != int(current.revision):
			return _error("stale")

	var source := _initial_dictionary(state, args)
	if source.is_empty():
		return _error("bad_input")
	var template_id := _template_id(current)
	var error := _header_error(source, character_id, current.seed, current.generator_version, template_id)
	if not error.is_empty():
		return _error(error)
	var candidate := _normalize_snapshot(source, character_id, int(current.seed),
		int(current.generator_version), template_id, int(current.revision) + 1)
	var validation := _validate_snapshot(candidate, character_id)
	if not validation.ok:
		return validation
	if current.generator_version == RoomSnapshot.VERSION and not RoomSnapshot.follows(current, candidate):
		return _error("stale")
	# Refuse a damaged catalogue before touching the authoritative role.
	var index_result := _read_index(root, args, false)
	if not index_result.ok:
		return index_result
	var index: Dictionary = index_result.value
	index.characters[character_id] = _index_entry(candidate)
	if not _write_record(path, candidate, args) or not _write_record(_index_path(root), index, args):
		return _reconcile_save(root, current, candidate, account_record, args)
	return _saved(candidate, account_record)


static func _saved(candidate: Dictionary, account_record: Dictionary) -> Dictionary:
	return _ok({
		"character": candidate.duplicate(true),
		"account": account_record.account.duplicate(true),
		"revision": int(candidate.revision),
	})


static func _uncertain(path: String) -> Dictionary:
	_unresolved[path] = true
	var result := _error("io_error")
	result.value = {"save_state": "unknown", "requires_reload": true, "retryable": false}
	return result


static func _reconcile_save(root: String, before: Dictionary, after: Dictionary,
		account: Dictionary, args: Dictionary) -> Dictionary:
	var id: String = before.character_id
	var disk := _read_role(root, id, args)
	if disk.ok:
		var role: Dictionary = disk.value
		if role.revision == before.revision and _same_record(role, before):
			var failed := _error("io_error")
			failed.value = {"save_state": "not_applied", "retryable": true}
			return failed
		# The storage command_id is not a gameplay command. Compare the entire
		# committed journal (including commands), even for an F5 without a new id.
		if role.revision == after.revision and role.journal == after.journal and _same_record(role, after):
			var result := _saved(role, account)
			result.value.save_state = "applied"
			result.value.index_pending = not _repair_index(root, role, args)
			return result
	return _uncertain(_role_path(root, id))


static func _repair_index(root: String, role: Dictionary, args: Dictionary) -> bool:
	# Only retry the catalogue. Never rebuild a missing/damaged index from
	# a single slot: that would hide all the other characters.
	var index := _read_index(root, args, false)
	if not index.ok:
		return false
	var entry := _index_entry(role)
	if index.value.characters.get(role.character_id) == entry:
		return true
	if not index.value.characters.has(role.character_id):
		var refreshed := _refresh_index(root, index.value, args)
		return refreshed.ok and refreshed.value.characters.get(role.character_id) == entry
	index.value.characters[role.character_id] = entry
	return _write_record(_index_path(root), index.value, args)


static func load(args: Dictionary = {}) -> Dictionary:
	return _load_slot(args)


static func _load_slot(args: Dictionary = {}) -> Dictionary:
	var recovery := _recover_all(args)
	if not recovery.ok:
		return recovery
	var character_id := str(args.get("character_id", ""))
	if not _valid_id(character_id):
		return _error("bad_input")
	var root := _root(args)
	var role_result := _read_role(root, character_id, args)
	if not role_result.ok:
		return role_result
	var account_result := _read_account(root, args, false)
	if not account_result.ok:
		return account_result
	var role: Dictionary = role_result.value
	var account: Dictionary = account_result.value
	# A direct resume can precede the first roster read, including after an
	# index short write that left the old formal catalogue and no sidecars.
	if not _repair_index(root, role, args):
		return _error("io_error")
	_unresolved.erase(_role_path(root, character_id))
	return _ok({
		"character": role.duplicate(true),
		"account": account.account.duplicate(true),
		"revision": int(role.revision),
		"account_revision": int(account.revision),
	})


static func commit(state: Dictionary = {}, args: Dictionary = {}) -> Dictionary:
	var recovery := _recover_all(args)
	if not recovery.ok:
		return recovery
	var tx_id := str(args.get("tx_id", ""))
	var character_id := _requested_character_id(state, args)
	if not _valid_id(tx_id) or not _valid_id(character_id):
		return _error("bad_input")
	var root := _root(args)
	if _unresolved.has(_role_path(root, character_id)):
		return _uncertain(_role_path(root, character_id))
	var tx_path := _transaction_path(root, tx_id)
	if _exists(tx_path, args):
		var tx_result := _read_transaction(root, tx_id, args)
		if not tx_result.ok:
			return tx_result
		var existing_tx: Dictionary = tx_result.value
		if str(existing_tx.get("tx_id", "")) != tx_id:
			return _error("io_error")
		if str(existing_tx.get("character_id", "")) != character_id:
			return _error("wrong_identity")
		if str(existing_tx.get("status", "")) == "committed":
			return _ok(existing_tx.receipt.duplicate(true))
		return _finish_transaction(existing_tx, args)

	var changes: Variant = args.get("changes")
	if not changes is Dictionary or not changes.has("character") or not changes.has("account"):
		return _error("bad_input")
	if not changes.character is Dictionary or not changes.account is Dictionary:
		return _error("bad_input")
	if not args.get("expected_revision") is int:
		return _error("bad_input")

	var role_result := _read_role(root, character_id, args)
	if not role_result.ok:
		return role_result
	var account_result := _read_account(root, args, false)
	if not account_result.ok:
		return account_result
	var old_role: Dictionary = role_result.value
	var old_account: Dictionary = account_result.value
	if int(args.expected_revision) != int(old_role.revision):
		return _error("stale")
	if args.has("expected_account_revision"):
		if not args.expected_account_revision is int or int(args.expected_account_revision) != int(old_account.revision):
			return _error("stale")
	var claim_code := _claim_conflict(old_account.account, changes.account)
	if not claim_code.is_empty():
		return _error(claim_code)

	var new_role := _apply_character_change(old_role, changes.character, character_id)
	if new_role.is_empty():
		return _error("bad_input")
	var error := _header_error(new_role, character_id, old_role.seed, old_role.generator_version, _template_id(old_role))
	if not error.is_empty():
		return _error(error)
	new_role = _normalize_snapshot(new_role, character_id, int(old_role.seed),
		int(old_role.generator_version), _template_id(old_role), int(old_role.revision) + 1)
	var role_validation := _validate_snapshot(new_role, character_id)
	if not role_validation.ok:
		return role_validation
	if old_role.generator_version == RoomSnapshot.VERSION and not RoomSnapshot.follows(old_role, new_role):
		return _error("stale")
	var new_account_data := _apply_account_change(old_account.account, changes.account)
	var new_account := old_account.duplicate(true)
	new_account["account"] = new_account_data
	new_account["revision"] = int(old_account.revision) + 1
	var receipt := {
		"tx_id": tx_id,
		"character_id": character_id,
		"revision": int(new_role.revision),
		"account_revision": int(new_account.revision),
		"character": new_role.duplicate(true),
		"account": new_account_data.duplicate(true),
	}
	var intent := {
		"schema": SCHEMA,
		"tx_id": tx_id,
		"character_id": character_id,
		"expected_revision": int(args.expected_revision),
		"status": "prepared",
		"old_character": old_role.duplicate(true),
		"new_character": new_role.duplicate(true),
		"old_account": old_account.duplicate(true),
		"new_account": new_account.duplicate(true),
		"receipt": receipt.duplicate(true),
	}
	if not _write_record(tx_path, intent, args):
		return _error("io_error")
	return _finish_transaction(intent, args)


static func recover(args: Dictionary = {}) -> Dictionary:
	var tx_id := str(args.get("tx_id", ""))
	if not tx_id.is_empty():
		if not _valid_id(tx_id):
			return _error("bad_input")
		var result := _read_transaction(_root(args), tx_id, args)
		if not result.ok:
			return result
		return _finish_transaction(result.value, args)
	return _recover_all(args)


static func _recover_all(args: Dictionary) -> Dictionary:
	var root := _root(args)
	var paths := _transaction_paths(root, args)
	for path in paths:
		var tx_result := _read_record(path, args)
		if not tx_result.ok:
			if tx_result.code == "not_found":
				continue
			return _error("io_error")
		var tx: Variant = tx_result.value
		if not tx is Dictionary or not _valid_id(tx.get("tx_id")) \
				or _transaction_base(path) != _transaction_path(root, tx.tx_id) \
				or not _valid_receipt(tx):
			_preserve_bad(path, args)
			return _error("io_error")
		if tx.status == "committed":
			var formal_path := _transaction_path(root, str(tx.tx_id))
			if path != formal_path and not _write_record(formal_path, tx, args):
				return _error("io_error")
			_cleanup_transaction_sidecars(_transaction_path(root, str(tx.tx_id)), args)
			continue
		if tx.status != "prepared":
			_preserve_bad(path, args)
			return _error("io_error")
		var finished := _finish_transaction(tx, args)
		if not finished.ok:
			return finished
	return _ok({})


# A duplicate commit returns the stored receipt. Check it against the intent
# before recovering either target or publishing a surviving acknowledgement.
static func _valid_receipt(tx: Dictionary) -> bool:
	var receipt = tx.get("receipt")
	var role = tx.get("new_character")
	var account = tx.get("new_account")
	return tx.get("status") in ["prepared", "committed"] and _valid_id(tx.get("character_id")) \
		and receipt is Dictionary and role is Dictionary and account is Dictionary \
		and receipt.get("tx_id") == tx.get("tx_id") and receipt.get("character_id") == tx.character_id \
		and role.get("character_id") == tx.character_id and role.get("revision") is int and account.get("revision") is int \
		and receipt.get("revision") == role.revision and receipt.get("account_revision") == account.revision \
		and receipt.get("character") == role and account.get("account") is Dictionary and receipt.get("account") == account.account


static func _finish_transaction(tx: Dictionary, args: Dictionary) -> Dictionary:
	if int(tx.get("schema", -1)) != SCHEMA or str(tx.get("status", "")) not in ["prepared", "committed"]:
		return _error("io_error")
	var tx_id := str(tx.get("tx_id", ""))
	var character_id := str(tx.get("character_id", ""))
	if not _valid_id(tx_id) or not _valid_id(character_id):
		return _error("io_error")
	if not tx.get("old_character") is Dictionary or not tx.get("old_account") is Dictionary or not _valid_receipt(tx):
		return _error("io_error")
	var root := _root(args)
	if tx.status == "committed":
		var formal_path := _transaction_path(root, tx_id)
		if not _exists(formal_path, args) and not _write_record(formal_path, tx, args):
			return _error("io_error")
		_cleanup_transaction_sidecars(_transaction_path(root, tx_id), args)
		return _ok(tx.receipt.duplicate(true))
	var old_role: Dictionary = tx.old_character
	var new_role: Dictionary = tx.new_character
	var old_account: Dictionary = tx.old_account
	var new_account: Dictionary = tx.new_account
	if not _validate_snapshot(old_role, character_id).ok or not _validate_snapshot(new_role, character_id).ok \
			or not _valid_account_record(old_account) or not _valid_account_record(new_account):
		return _error("corrupt")
	if not tx.get("expected_revision") is int or tx.expected_revision != old_role.revision \
			or new_role.revision != old_role.revision + 1 \
			or new_account.revision != old_account.revision + 1 \
			or not _header_error(new_role, character_id, old_role.seed, old_role.generator_version, _template_id(old_role)).is_empty() \
			or (old_role.generator_version == RoomSnapshot.VERSION and not RoomSnapshot.follows(old_role, new_role)):
		return _error("corrupt")
	if not _restore_missing_target(_role_path(root, character_id), old_role, args) \
			or not _restore_missing_target(_account_path(root), old_account, args):
		return _error("io_error")
	var role_result := _read_role(root, character_id, args)
	if not role_result.ok:
		return role_result
	var account_result := _read_account(root, args, false)
	if not account_result.ok:
		return account_result
	var current_role: Dictionary = role_result.value
	var current_account: Dictionary = account_result.value
	if not _same_record_identity(current_role, old_role, new_role) \
			or not _same_record_identity(current_account, old_account, new_account):
		return _error("stale")

	if not _same_record(current_role, new_role):
		if not _write_record(_role_path(root, character_id), new_role, args):
			return _error("io_error")
	if not _same_record(current_account, new_account):
		if not _write_record(_account_path(root), new_account, args):
			return _error("io_error")

	var committed := tx.duplicate(true)
	committed["status"] = "committed"
	if not _write_record(_transaction_path(root, tx_id), committed, args):
		# Both target records are already the complete new state.  A later
		# recovery sees that fact and only retries this small acknowledgement.
		return _error("io_error")
	_cleanup_transaction_sidecars(_transaction_path(root, tx_id), args)
	return _ok(committed.receipt.duplicate(true))


static func _restore_missing_target(path: String, old_value: Dictionary, args: Dictionary) -> bool:
	if _exists(path, args):
		# A valid formal target wins over all sidecars.  Recovery must never
		# replace it with a stale .previous or .tmp.
		return true
	for candidate in _backup_candidates(path, args):
		var result := _read_record(candidate, args)
		if result.ok and result.value is Dictionary and _same_record(result.value, old_value):
			# Keep the I/O abstraction in the recovery path so injected
			# failures retain their meaning.  .tmp is intentionally ignored.
			return _raw_rename(candidate, path, args)
	# The durable transaction intent is authoritative when no matching
	# sidecar exists.  This also overwrites an abandoned .tmp through the
	# normal writer instead of promoting it blindly.
	return _write_record(path, old_value, args)


static func _backup_candidates(path: String, args: Dictionary) -> Array:
	var candidates: Array = []
	var first := path + ".previous"
	if _exists(first, args):
		candidates.append(first)
	for suffix in range(1, 101):
		var candidate := "%s.previous.%d" % [path, suffix]
		if _exists(candidate, args):
			candidates.append(candidate)
	return candidates


static func _same_record_identity(current: Dictionary, old_value: Dictionary, new_value: Dictionary) -> bool:
	return _same_record(current, old_value) or _same_record(current, new_value)


static func _same_record(left: Dictionary, right: Dictionary) -> bool:
	return _digest(left) == _digest(right)


static func _digest(value: Dictionary) -> String:
	return var_to_bytes(value).hex_encode().sha256_text()


static func _apply_character_change(old_role: Dictionary, change: Dictionary, character_id: String) -> Dictionary:
	var result := old_role.duplicate(true)
	if change.has("replace"):
		if not change.replace is Dictionary:
			return {}
		result = change.replace.duplicate(true)
	elif change.has("snapshot"):
		if not change.snapshot is Dictionary:
			return {}
		result = change.snapshot.duplicate(true)
	else:
		for key in change:
			var copied: Variant = change[key].duplicate(true) if change[key] is Array or change[key] is Dictionary else change[key]
			var key_name := str(key)
			if key_name in ["schema", "character_id", "seed", "generator_version", "template_id", "revision",
					"world", "character", "actor", "position", "explored", "enemies", "projectiles", "pending",
					"rollback", "meta", "journal", "terrain", "water", "nav", "combat", "rooms"]:
				result[key_name] = copied
			else:
				var character: Dictionary = result.get("character", {}) if result.get("character", {}) is Dictionary else {}
				character[key_name] = copied
				result["character"] = character
	if result.has("character_id") and str(result.character_id) != character_id:
		return {}
	result["character_id"] = character_id
	return result


static func _apply_account_change(old_account: Dictionary, change: Dictionary) -> Dictionary:
	if change.has("replace"):
		return change.replace.duplicate(true) if change.replace is Dictionary else {}
	if change.has("account"):
		return change.account.duplicate(true) if change.account is Dictionary else {}
	var result := old_account.duplicate(true)
	for key in change:
		result[key] = change[key].duplicate(true) if change[key] is Array or change[key] is Dictionary else change[key]
	var claim_id := str(change.get("claim_id", ""))
	if not claim_id.is_empty():
		var claims: Dictionary = result.get("claims", {}) if result.get("claims", {}) is Dictionary else {}
		claims[claim_id] = true
		result["claims"] = claims
	if change.get("claims") is Dictionary:
		var claims2: Dictionary = result.get("claims", {}) if result.get("claims", {}) is Dictionary else {}
		for key in change.claims:
			claims2[str(key)] = change.claims[key]
		result["claims"] = claims2
	return result


static func _claim_conflict(account: Dictionary, change: Dictionary) -> String:
	var claims: Variant = account.get("claims", {})
	if not claims is Dictionary:
		claims = {}
	var claim_id := str(change.get("claim_id", ""))
	if not claim_id.is_empty() and bool(claims.get(claim_id, false)):
		return "already_claimed"
	var requested: Variant = change.get("claims", {})
	if requested is Dictionary:
		for key in requested:
			if bool(requested[key]) and bool(claims.get(str(key), false)):
				return "already_claimed"
	elif requested is Array:
		for key in requested:
			if bool(claims.get(str(key), false)):
				return "already_claimed"
	return ""


# An ordinary save has no prepared transaction. A stop between the two
# replacement renames leaves the committed bytes in .previous. Validate
# them before restoring; never promote .tmp or replace a damaged formal file.
static func _read_replaceable(path: String, args: Dictionary) -> Dictionary:
	var result := _read_record(path, args)
	if result.code != "not_found":
		return result
	var backups := _backup_candidates(path, args)
	if backups.is_empty():
		return result
	if backups.size() != 1:
		return _error("io_error")
	result = _read_record(backups[0], args)
	if result.ok:
		result.backup = backups[0]
	return result


static func _read_role(root: String, character_id: String, args: Dictionary) -> Dictionary:
	var path := _role_path(root, character_id)
	var result := _read_replaceable(path, args)
	if not result.ok:
		return _error("not_found") if result.code == "not_found" else _error(result.code)
	var role: Variant = result.value
	var validation := _validate_snapshot(role, character_id)
	if not validation.ok:
		_preserve_bad(result.get("backup", path), args)
		return validation
	if result.has("backup") and (_exists(path, args) or not _raw_rename(result.backup, path, args)):
		return _error("io_error")
	return {"ok": true, "code": "ok", "value": role, "patch": {}, "events": []}


static func _read_account(root: String, args: Dictionary, allow_missing: bool) -> Dictionary:
	var path := _account_path(root)
	var result := _read_record(path, args)
	if not result.ok:
		if result.code == "not_found" and allow_missing:
			return {"ok": true, "code": "ok", "value": _new_account(), "missing": true, "patch": {}, "events": []}
		return _error(result.code)
	var account: Variant = result.value
	if not _valid_account_record(account):
		_preserve_bad(path, args)
		return _error("corrupt")
	return {"ok": true, "code": "ok", "value": account, "patch": {}, "events": []}


static func _valid_account_record(value: Variant) -> bool:
	return value is Dictionary and value.get("schema") is int and value.schema == SCHEMA \
		and value.get("revision") is int and int(value.revision) >= 0 \
		and value.get("account") is Dictionary and _valid_value(value.account)


# Roster reads and creation need the complete membership, even on the first
# create. A normal single-slot save/load only needs the existing catalogue.
static func _read_index(root: String, args: Dictionary, full: bool) -> Dictionary:
	var path := _index_path(root)
	var result := _read_replaceable(path, args)
	var missing: bool = result.code == "not_found"
	if missing:
		result = _ok(_new_index())
	elif not result.ok:
		return _error(result.code)
	var index: Variant = result.value
	if not index is Dictionary or int(index.get("schema", -1)) != SCHEMA \
			or not index.get("characters") is Dictionary:
		_preserve_bad(result.get("backup", path), args)
		return _error("corrupt")
	for raw_id in index.characters:
		if not _valid_id(raw_id) or not index.characters[raw_id] is Dictionary:
			_preserve_bad(result.get("backup", path), args)
			return _error("corrupt")
	if full or missing or result.has("backup"):
		var refreshed := _refresh_index(root, index, args, result.get("backup", ""))
		if refreshed.ok and not full and index.characters.is_empty():
			return _error("not_found")
		return refreshed
	return _ok(index)


# The catalogue is derived. Keep every old member, validate the complete
# roster before publishing changes, and never take membership from a .tmp.
static func _refresh_index(root: String, index: Dictionary, args: Dictionary, backup := "") -> Dictionary:
	var entries := {}
	var known := {}
	for id in index.characters:
		var role := _read_role(root, id, args)
		if not role.ok:
			return _error("io_error") if role.code in ["corrupt", "unknown_version", "wrong_identity"] else role
		entries[id] = _index_entry(role.value)
		known[_role_path(root, id)] = true

	# A failed create can leave a complete revision-zero role even if writing
	# the index failed before either rename. Only its canonical formal path,
	# validated snapshot and an intact account can establish that post-image.
	var recovered := {}
	for path in _record_paths(root.path_join(CHARACTERS_DIR), args):
		if not path.ends_with(".v1") or known.has(path):
			continue
		var record := _read_record(path, args)
		if not record.ok:
			return _error("io_error")
		var role: Dictionary = record.value
		if not _validate_snapshot(role).ok or _role_path(root, role.character_id) != path or role.revision != 0:
			return _error("io_error")
		recovered[role.character_id] = role
		entries[role.character_id] = _index_entry(role)

	if not entries.is_empty() and not _read_account(root, args, false).ok:
		return _error("io_error")
	var path := _index_path(root)
	if not backup.is_empty() and _exists(path, args):
		return _error("io_error")
	if entries != index.characters:
		index.characters = entries
		# Keep the old catalogue until publication. A staged index is usable
		# only if it is byte-for-byte the independently reconstructed envelope.
		var tmp := path + ".tmp"
		if not backup.is_empty() and _exists(tmp, args) and _read_raw(tmp, args) == _encode(index):
			if not _raw_rename(tmp, path, args):
				return _error("io_error")
		elif not _write_record(path, index, args):
			return _error("io_error")
		if not backup.is_empty():
			_remove(backup, args)
	elif not backup.is_empty() and not _raw_rename(backup, path, args):
		return _error("io_error")
	var result := _ok(index)
	result.recovered = recovered
	return result


static func _read_transaction(root: String, tx_id: String, args: Dictionary) -> Dictionary:
	var path := _transaction_path(root, tx_id)
	var result := _read_record(path, args)
	if result.ok:
		return _validate_transaction_result(path, tx_id, result.value, args)
	if _exists(path, args):
		# A present but damaged formal file is authoritative.  Sidecars must
		# never replace it during a duplicate-tx lookup.
		return result
	var candidates := _transaction_artifacts(root, tx_id, args)
	var prepared: Dictionary = {}
	var saw_corrupt := false
	for candidate in candidates:
		var candidate_result := _read_record(candidate, args)
		if not candidate_result.ok:
			saw_corrupt = saw_corrupt or candidate_result.code not in ["not_found"]
			continue
		var checked := _validate_transaction_result(candidate, tx_id, candidate_result.value, args)
		if not checked.ok:
			return checked
		var tx: Dictionary = checked.value
		if str(tx.get("status", "")) == "committed":
			return checked
		if prepared.is_empty():
			prepared = tx
	if not prepared.is_empty():
		return {"ok": true, "code": "ok", "value": prepared, "patch": {}, "events": []}
	return _error("corrupt") if saw_corrupt else _error("not_found")


static func _validate_transaction_result(path: String, tx_id: String, value: Variant, args: Dictionary) -> Dictionary:
	if not value is Dictionary or value.get("tx_id") != tx_id or not _valid_receipt(value):
		_preserve_bad(path, args)
		return _error("corrupt")
	return {"ok": true, "code": "ok", "value": value, "patch": {}, "events": []}


static func _new_account() -> Dictionary:
	return {"schema": SCHEMA, "revision": 0, "account": {"claims": {}}}


static func _new_index() -> Dictionary:
	return {"schema": SCHEMA, "characters": {}}


static func _template_id(role: Dictionary) -> String:
	return str(role.get("template_id", role.get("world", {}).get("template_id", "")))


static func _index_entry(role: Dictionary) -> Dictionary:
	var entry := {
		"character_id": str(role.character_id),
		"seed": int(role.seed),
		"generator_version": int(role.generator_version),
		"template_id": _template_id(role),
		"revision": int(role.revision),
	}
	if role.generator_version == RoomSnapshot.VERSION:
		entry.start_arena_id = role.meta.start_arena_id
	return entry


static func _header_error(source: Dictionary, character_id: String, seed: int,
		generator_version: int, template_id: String) -> String:
	# Never normalize away an explicit conflicting identity or version.
	if not source.get("schema", SCHEMA) is int or source.get("schema", SCHEMA) != SCHEMA \
			or not source.get("generator_version", generator_version) is int \
			or source.get("generator_version", generator_version) != generator_version:
		return "unsupported"
	if source.get("character_id", character_id) != character_id or source.get("template_id", template_id) != template_id \
			or not source.get("seed", seed) is int or source.get("seed", seed) != seed:
		return "wrong_identity"
	return ""


static func _normalize_snapshot(source: Dictionary, character_id: String, seed: int,
		generator_version: int, template_id: String, revision: int) -> Dictionary:
	var result := source.duplicate(true)
	result["schema"] = SCHEMA
	result["character_id"] = character_id
	result["seed"] = seed
	result["generator_version"] = generator_version
	result["template_id"] = template_id
	result["revision"] = revision
	if generator_version == RoomSnapshot.VERSION:
		# X already supplied the complete actor and delta blocks. In particular,
		# don't manufacture the legacy world, actor mirror or empty battle arrays.
		return result

	var world: Dictionary = result.get("world", {}) if result.get("world", {}) is Dictionary else {}
	world["template_id"] = str(world.get("template_id", template_id))
	world["seed"] = int(world.get("seed", seed))
	world["generator_version"] = int(world.get("generator_version", generator_version))
	world["base"] = world.get("base", _base_world(world.template_id, world.seed, world.generator_version))
	world["diff"] = world.get("diff", result.get("world_diff", {}))
	if not world.diff is Dictionary:
		world["diff"] = {}
	result["world"] = world
	result.erase("world_diff")

	var character: Dictionary = result.get("character", {}) if result.get("character", {}) is Dictionary else {}
	if character.is_empty() and result.get("actor") is Dictionary:
		character = result.actor.duplicate(true)
	if character.is_empty():
		character = {"id": character_id, "template_id": template_id, "inventory": [], "resources": {}}
	character["id"] = str(character.get("id", character_id))
	result["character"] = character
	result["actor"] = result.get("actor", character.duplicate(true)) if result.get("actor", character) is Dictionary else character.duplicate(true)

	var position: Dictionary = result.get("position", {}) if result.get("position", {}) is Dictionary else {}
	if position.is_empty() and result.actor.get("pos") is Dictionary:
		position = result.actor.pos.duplicate(true)
	result["position"] = position
	result["explored"] = result.get("explored", result.get("seen", [])) if result.get("explored", result.get("seen", [])) is Array else []
	result.erase("seen")
	result["enemies"] = result.get("enemies", []) if result.get("enemies", []) is Array else []
	result["projectiles"] = result.get("projectiles", []) if result.get("projectiles", []) is Array else []
	result["pending"] = result.get("pending", result.get("pending_records", [])) if result.get("pending", result.get("pending_records", [])) is Array else []
	result.erase("pending_records")
	result["rollback"] = result.get("rollback", {}) if result.get("rollback", {}) is Dictionary else {}
	result["meta"] = result.get("meta", {
		"schema": SCHEMA, "character_id": character_id, "seed": seed,
		"generator_version": generator_version, "tick": 0,
	}) if result.get("meta", {}) is Dictionary else {}
	# Journal is owned by X and may be a structured replay record
	# ({serial, commands, events, opener, hp}).  Preserve its container and
	# every field verbatim; older callers may still provide an Array.
	var journal_value: Variant = result.get("journal", [])
	result["journal"] = journal_value if journal_value is Array or journal_value is Dictionary else []
	result["terrain"] = result.get("terrain", {"revision": 0, "edits": {}, "bridges": {}}) \
		if result.get("terrain", {}) is Dictionary else {"revision": 0, "edits": {}, "bridges": {}}
	result["water"] = result.get("water", {"gate": "west", "levels": {}, "reservoirs": {}, "ice": {}, "charge": {}, "lift_ready": false}) \
		if result.get("water", {}) is Dictionary else {"gate": "west", "levels": {}, "reservoirs": {}, "ice": {}, "charge": {}, "lift_ready": false}
	result["nav"] = result.get("nav", {"pos": position, "site": "", "last_camp": "", "seen": result.explored, "marks": [], "ropes": []}) \
		if result.get("nav", {}) is Dictionary else {"pos": position, "site": "", "last_camp": "", "seen": result.explored, "marks": [], "ropes": []}
	if not result.get("combat") is Dictionary:
		result["combat"] = {
			"encounter_id": "", "status": "none", "entities": result.enemies.duplicate(true),
			"projectiles": result.projectiles.duplicate(true), "resolved_ids": [],
			"checkpoint": result.rollback.duplicate(true),
		}
	return result


static func _base_world(template_id: String, seed: int, generator_version: int) -> Dictionary:
	# A1 may replace the generated layout later.  The descriptor is enough to
	# reconstruct a known base version and keeps per-character differences small.
	return {
		"template_id": template_id,
		"generator_version": generator_version,
		"seed": seed,
		"layout_key": "%s:%d:%d" % [template_id, generator_version, seed],
		"sites": [],
		"links": [],
		"layouts": [],
	}


static func _validate_snapshot(value: Variant, expected_id := "") -> Dictionary:
	if not value is Dictionary:
		return _error("corrupt")
	var role: Dictionary = value
	if not role.get("schema") is int or role.schema != SCHEMA:
		return _error("unknown_version")
	if not _valid_id(role.get("character_id")) or (not expected_id.is_empty() and str(role.character_id) != expected_id):
		return _error("wrong_identity")
	if not role.get("seed") is int or not role.get("generator_version") is int \
			or role.generator_version not in [GENERATOR_VERSION, RoomSnapshot.VERSION] or not role.get("revision") is int \
			or int(role.revision) < 0:
		return _error("unsupported")
	if role.generator_version == RoomSnapshot.VERSION:
		if not role.get("template_id") is String or not _valid_value(role, 0, true):
			return _error("corrupt")
		var checked := RoomSnapshot.validate(role)
		return _ok({}) if checked.ok else _error(checked.code)
	if role.has("rooms"):
		return _error("corrupt")
	for key in ["world", "character", "actor", "position", "rollback", "meta", "terrain", "water", "nav", "combat"]:
		if not role.get(key) is Dictionary:
			return _error("corrupt")
	for key in ["explored", "enemies", "projectiles", "pending"]:
		if not role.get(key) is Array:
			return _error("corrupt")
	if not role.get("journal") is Array and not role.get("journal") is Dictionary:
		return _error("corrupt")
	if role.meta.get("generator_version", GENERATOR_VERSION) != GENERATOR_VERSION:
		return _error("unsupported")
	if role.meta.get("character_id", role.character_id) != role.character_id or role.meta.get("seed", role.seed) != role.seed:
		return _error("wrong_identity")
	if str(role.world.get("template_id", "")) == "" or role.world.get("generator_version") != GENERATOR_VERSION \
			or not role.world.get("diff") is Dictionary or not role.world.get("base") is Dictionary:
		return _error("corrupt")
	if role.world.get("seed", role.seed) != role.seed:
		return _error("wrong_identity")
	if role.actor.get("character_id", role.character_id) is String \
			and not str(role.actor.get("character_id", role.character_id)).is_empty() \
			and str(role.actor.get("character_id", role.character_id)) != str(role.character_id):
		return _error("wrong_identity")
	for collection_key in ["enemies", "projectiles"]:
		var seen := {}
		for entry in role[collection_key]:
			if not entry is Dictionary or not entry.get("id") is String or str(entry.id).is_empty() or seen.has(str(entry.id)):
				return _error("corrupt")
			seen[str(entry.id)] = true
	if not _valid_value(role):
		return _error("corrupt")
	return _ok({})


static func _valid_value(value: Variant, depth := 0, rooms := false) -> bool:
	if depth > 64:
		return false
	if value == null or value is bool or value is int or value is String or value is StringName:
		return true
	if value is float:
		return is_finite(value)
	if value is Vector2:
		return value.is_finite()
	if value is Vector3:
		return value.is_finite()
	if value is Color:
		return is_finite(float(value.r)) and is_finite(float(value.g)) \
			and is_finite(float(value.b)) and is_finite(float(value.a))
	if value is PackedByteArray or value is PackedInt32Array or value is PackedInt64Array \
			or value is PackedFloat32Array or value is PackedFloat64Array \
			or value is PackedStringArray or value is PackedVector2Array \
			or value is PackedVector3Array or value is PackedColorArray:
		return true
	if value is Array:
		for item in value:
			if not _valid_value(item, depth + 1, rooms):
				return false
		return true
	if value is Dictionary:
		for key in value:
			# ArenaSnapshot and enemy runtime maps use integer uid keys.
			if not key is String and not key is StringName and not key is int:
				return false
			# Command/event IDs are arbitrary strings mapped to true. A runtime
			# block must not be smuggled in through an opening or an arena sidecar.
			if rooms and not value[key] is bool and key in ["world", "layouts", "gate_by_cell",
					"spawn_cells", "entry_cells", "lock_cells", "camera", "gate_pass", "node", "callbacks"]:
				return false
			if not _valid_value(value[key], depth + 1, rooms):
				return false
		return true
	return false


static func _initial_dictionary(state: Dictionary, args: Dictionary) -> Dictionary:
	for key in ["snapshot", "initial", "character_state"]:
		var value: Variant = args.get(key)
		if value is Dictionary:
			return value.duplicate(true)
	var state_snapshot: Variant = state.get("snapshot")
	if state_snapshot is Dictionary:
		return state_snapshot.duplicate(true)
	if not state.is_empty():
		return state.duplicate(true)
	var character: Variant = args.get("character")
	if character is Dictionary:
		return {"character": character.duplicate(true)}
	return {}


static func _requested_character_id(state: Dictionary, args: Dictionary) -> String:
	var raw: Variant = args.get("character_id", state.get("character_id", ""))
	if raw is String and not str(raw).is_empty():
		return str(raw)
	var source := _initial_dictionary(state, args)
	return str(source.get("character_id", ""))


static func _valid_id(value: Variant) -> bool:
	if not value is String:
		return false
	var text := str(value)
	if text.is_empty() or text.length() > 128:
		return false
	for ch in text:
		var code := ch.unicode_at(0)
		if not ((code >= 48 and code <= 57) or (code >= 65 and code <= 90)
				or (code >= 97 and code <= 122) or code in [45, 58, 95, 46]):
			return false
	return true


static func _root(args: Dictionary) -> String:
	var raw: Variant = args.get("root", DEFAULT_ROOT)
	return str(raw) if raw is String and not str(raw).is_empty() else DEFAULT_ROOT


static func _index_path(root: String) -> String:
	return root.path_join(INDEX_NAME)


static func _account_path(root: String) -> String:
	return root.path_join(ACCOUNT_NAME)


static func _role_path(root: String, character_id: String) -> String:
	return root.path_join(CHARACTERS_DIR).path_join(_file_key(character_id) + ".v1")


static func _transaction_path(root: String, tx_id: String) -> String:
	return root.path_join(TRANSACTIONS_DIR).path_join(_file_key(tx_id) + ".v1")


static func _file_key(value: String) -> String:
	var safe := true
	for ch in value:
		var code := ch.unicode_at(0)
		if not ((code >= 48 and code <= 57) or (code >= 65 and code <= 90)
				or (code >= 97 and code <= 122) or code == 45 or code == 95):
			safe = false
			break
	return value if safe else value.sha256_text().substr(0, 40)


static func _record_paths(folder: String, args: Dictionary) -> Array:
	var io := _io(args)
	var listed: Variant = io.get("list", Callable())
	var raw_paths: Array = []
	if listed is Callable and listed.is_valid():
		var values: Variant = listed.call(folder)
		if values is Array:
			for item in values:
				var path := str(item)
				var full_path := path if path.begins_with(folder) else folder.path_join(path)
				if _is_record_artifact(full_path.get_file()):
					raw_paths.append(full_path)
	else:
		var dir := DirAccess.open(folder)
		if dir == null:
			return []
		dir.list_dir_begin()
		while true:
			var name := dir.get_next()
			if name.is_empty():
				break
			if not dir.current_is_dir() and _is_record_artifact(name):
				raw_paths.append(folder.path_join(name))
		dir.list_dir_end()
	return raw_paths


static func _transaction_paths(root: String, args: Dictionary) -> Array:
	var raw_paths := _record_paths(root.path_join(TRANSACTIONS_DIR), args)
	var groups: Dictionary = {}
	for path in raw_paths:
		var base := _transaction_base(path)
		if not groups.has(base):
			groups[base] = []
		groups[base].append(path)
	var bases: Array = groups.keys()
	bases.sort()
	var result: Array = []
	for base in bases:
		var group: Array = groups[base]
		# A valid formal file is authoritative.  Sidecars are not even read
		# in this case, so a stale or damaged .tmp cannot interfere.
		if group.has(base):
			result.append(base)
		else:
			var selected := _select_transaction_sidecar(base, group, args)
			if not selected.is_empty():
				result.append(selected)
	return result


static func _transaction_base(path: String) -> String:
	if path.ends_with(".tmp"):
		return path.substr(0, path.length() - 4)
	var marker := path.find(".previous")
	return path.substr(0, marker) if marker >= 0 else path


static func _select_transaction_sidecar(base: String, group: Array, args: Dictionary) -> String:
	var ordered: Array = []
	var tmp := base + ".tmp"
	if group.has(tmp):
		ordered.append(tmp)
	var previous := base + ".previous"
	if group.has(previous):
		ordered.append(previous)
	for suffix in range(1, 101):
		var candidate := "%s.previous.%d" % [base, suffix]
		if group.has(candidate):
			ordered.append(candidate)
	for path in group:
		if not ordered.has(path):
			ordered.append(path)
	var prepared := ""
	var invalid := ""
	for path in ordered:
		var result := _read_record(path, args)
		if not result.ok:
			if invalid.is_empty():
				invalid = path
			continue
		var tx: Variant = result.value
		if not tx is Dictionary:
			if invalid.is_empty():
				invalid = path
			continue
		if str(tx.get("status", "")) == "committed":
			return path
		if str(tx.get("status", "")) == "prepared" and prepared.is_empty():
			prepared = path
	return prepared if not prepared.is_empty() else invalid


static func _transaction_artifacts(root: String, tx_id: String, args: Dictionary) -> Array:
	var path := _transaction_path(root, tx_id)
	var candidates: Array = []
	# A committed acknowledgement can be left in .tmp after the old
	# transaction file was moved to .previous.  Prefer it over the older
	# prepared copy.  Never promote an artifact without validating its tx_id.
	for candidate in [path + ".tmp", path + ".previous"]:
		if _exists(candidate, args):
			candidates.append(candidate)
	for suffix in range(1, 101):
		var candidate := "%s.previous.%d" % [path, suffix]
		if _exists(candidate, args):
			candidates.append(candidate)
	return candidates


static func _cleanup_transaction_sidecars(path: String, args: Dictionary) -> void:
	var sidecars: Array = [path + ".tmp"]
	sidecars.append_array(_backup_candidates(path, args))
	for sidecar in sidecars:
		if _exists(sidecar, args):
			_remove(sidecar, args)


static func _is_record_artifact(name: String) -> bool:
	if name.ends_with(".v1") or name.ends_with(".v1.tmp") or name.ends_with(".v1.previous"):
		return true
	var marker := name.rfind(".v1.previous.")
	if marker < 0:
		return false
	var suffix := name.substr(marker + ".v1.previous.".length())
	return suffix.is_valid_int() and int(suffix) >= 1 and int(suffix) <= 100


static func _io(args: Dictionary) -> Dictionary:
	var raw: Variant = args.get("io", {})
	return raw if raw is Dictionary else {}


static func _exists(path: String, args: Dictionary) -> bool:
	var io := _io(args)
	var fn: Variant = io.get("exists", Callable())
	if fn is Callable and fn.is_valid():
		return bool(fn.call(path))
	return FileAccess.file_exists(path)


static func _read_raw(path: String, args: Dictionary) -> PackedByteArray:
	var io := _io(args)
	var fn: Variant = io.get("read", Callable())
	if fn is Callable and fn.is_valid():
		var value: Variant = fn.call(path)
		return value if value is PackedByteArray else PackedByteArray()
	return FileAccess.get_file_as_bytes(path)


static func _write_raw(path: String, bytes: PackedByteArray, args: Dictionary) -> bool:
	var io := _io(args)
	var fn: Variant = io.get("write", args.get("writer", Callable()))
	if fn is Callable and fn.is_valid():
		var value: Variant = fn.call(path, bytes)
		return bool(value)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	file.flush()
	var ok := file.get_error() == OK and file.get_position() == bytes.size()
	file.close()
	return ok


static func _remove(path: String, args: Dictionary) -> bool:
	if not _exists(path, args):
		return true
	var io := _io(args)
	var fn: Variant = io.get("remove", Callable())
	if fn is Callable and fn.is_valid():
		return bool(fn.call(path))
	return DirAccess.remove_absolute(path) == OK


static func _rename(from: String, to: String, args: Dictionary) -> bool:
	if _exists(to, args):
		var backup := to + ".previous"
		var suffix := 0
		while _exists(backup, args) and suffix < 100:
			suffix += 1
			backup = "%s.%d" % [to + ".previous", suffix]
		# Never remove the old target before a replacement has a safe place
		# to return to.  This matters on Windows, where rename-over-existing
		# commonly fails.
		if not _raw_rename(to, backup, args):
			return false
		if _raw_rename(from, to, args):
			_remove(backup, args)
			return true
		# Keep the old bytes at the original path whenever possible.  If a
		# second filesystem fault prevents that, the .previous copy remains.
		if not _exists(to, args):
			_raw_rename(backup, to, args)
		return false
	return _raw_rename(from, to, args)


static func _raw_rename(from: String, to: String, args: Dictionary) -> bool:
	var io := _io(args)
	var fn: Variant = io.get("rename", Callable())
	if fn is Callable and fn.is_valid():
		var value: Variant = fn.call(from, to)
		return bool(value) if value is bool else int(value) == OK
	return DirAccess.rename_absolute(from, to) == OK


static func _ensure_dir(path: String, args: Dictionary) -> bool:
	var io := _io(args)
	var fn: Variant = io.get("mkdir", Callable())
	if fn is Callable and fn.is_valid():
		return bool(fn.call(path))
	return DirAccess.make_dir_recursive_absolute(path) == OK


static func _encode(value: Dictionary) -> PackedByteArray:
	var payload := var_to_bytes(value)
	var envelope := {
		"format": FILE_FORMAT,
		"checksum": payload.hex_encode().sha256_text(),
		"payload": value,
	}
	return var_to_bytes(envelope)


static func _decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty() or bytes.size() > MAX_BYTES:
		return {}
	# Avoid feeding arbitrary damaged bytes to the Variant decoder.  Godot
	# reports malformed type headers as ERROR:, which would obscure the
	# recoverable-copy path during a save test.
	if bytes.size() < 64 or (bytes.decode_u32(0) & 0xff) != TYPE_DICTIONARY:
		return {}
	var envelope: Variant = bytes_to_var(bytes)
	if not envelope is Dictionary or not envelope.get("format") is int or envelope.format != FILE_FORMAT \
			or not envelope.get("checksum") is String or not envelope.get("payload") is Dictionary:
		return {}
	var payload: Dictionary = envelope.payload
	var expected := var_to_bytes(payload).hex_encode().sha256_text()
	if envelope.checksum != expected:
		return {}
	return payload


static func _write_record(path: String, value: Dictionary, args: Dictionary) -> bool:
	if not _valid_value(value):
		return false
	var bytes := _encode(value)
	if bytes.size() > MAX_BYTES:
		return false
	if not _ensure_dir(path.get_base_dir(), args):
		return false
	var tmp := path + ".tmp"
	if not _write_raw(tmp, bytes, args) or not _exists(tmp, args) or _read_raw(tmp, args) != bytes:
		_remove(tmp, args)
		return false
	if not _rename(tmp, path, args):
		_remove(tmp, args)
		return false
	return true


static func _read_record(path: String, args: Dictionary) -> Dictionary:
	if not _exists(path, args):
		return _error("not_found")
	var bytes := _read_raw(path, args)
	var value := _decode(bytes)
	if value.is_empty():
		_preserve_bad(path, args)
		return _error("corrupt")
	if not value.get("schema") is int or value.schema != SCHEMA:
		_preserve_bad(path, args)
		return _error("unknown_version")
	return {"ok": true, "code": "ok", "value": value, "patch": {}, "events": []}


static func _preserve_bad(path: String, args: Dictionary) -> void:
	if not _exists(path, args):
		return
	var bytes := _read_raw(path, args)
	if bytes.is_empty():
		return
	var candidate := path + ".recoverable"
	var suffix := 0
	while _exists(candidate, args) and suffix < 100:
		suffix += 1
		candidate = "%s.%d" % [path + ".recoverable", suffix]
	if not _exists(candidate, args):
		_write_raw(candidate, bytes, args)


static func _error(code: String) -> Dictionary:
	return {"ok": false, "code": code, "value": {}, "patch": {}, "events": []}


static func _ok(value: Variant) -> Dictionary:
	return {"ok": true, "code": "ok", "value": value, "patch": {}, "events": []}
