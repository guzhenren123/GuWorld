extends RefCounted

# Immutable terminal statistics, independent of gameplay RNG and save-file path.
# Only one terminal event per real expedition/run. No gold/XP or numerical buffs
# are transferred into permanent progression.
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")
const VERSION := 1


static func new_run_id() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


static func valid_id(value: Variant) -> bool:
	return value is String and value.length() == 32 and value.is_valid_hex_number(false) and value == value.to_lower()


static func legacy_id(raw: Dictionary) -> String:
	# Stable for an identical historical save; not a claim that two different
	# old snapshots can be identified as the same run before identities existed.
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(raw))
	return h.finish().hex_encode().substr(0, 32)


static func digest(event: Dictionary) -> String:
	# The event is a strictly typed JSON-compatible record. Sorted keys make
	# receipt identity independent of dictionary insertion order.
	return JSON.stringify(event, "", true).sha256_text()


static func make_event(run, id: String, mode: String, won: bool, progress: int) -> Dictionary:
	var gu := {}
	for w in run.weapons:
		var gid := str(w["id"])
		gu[gid] = maxi(int(gu.get(gid, 0)), int(run.get_weapon_gu_rank(w)))
	for iid in run.items:
		if int(run.items[iid]) > 0 and bool(run.is_utility_gu(str(iid))):
			gu[str(iid)] = maxi(int(gu.get(str(iid), 0)), 1)
	var kms: Array[String] = []
	for km in run.killer_moves:
		var kid := str(km.get("id", ""))
		if not kid.is_empty() and not kms.has(kid):
			kms.append(kid)
	kms.sort()
	return {
		"v": VERSION, "id": "%s:%s:end:v1" % [mode, id], "mode": mode, "run_id": id,
		"won": won, "progress": progress, "char_id": str(run.char_id), "arena_id": str(run.arena_id),
		"difficulty_id": DIFFICULTY.normalize(str(run.difficulty_id)),
		"kills": int(run.kills_total), "rank": clampi(int(run.cult.get("zhuanshu", 1)), 1, 5),
		"wild": int(run.meta_wild_gu_refined), "refines": int(run.meta_orbit_refined),
		"extreme_refines": int(run.meta_orbit_extreme), "stones": int(run.meta_rough_opened),
		"rewinds": int(run.cicada_uses), "bosses": int(run.meta_bosses_slain),
		"gu": gu, "kms": kms,
		"physique": EXTREME.get_physique_key(run.cult) if EXTREME.is_active_extreme(run.cult) else "",
	}


static func valid_event(raw: Variant) -> bool:
	if not raw is Dictionary or not raw.get("v") is int or raw.v != VERSION:
		return false
	if not valid_id(raw.get("run_id")) or not raw.get("mode") is String or raw.mode not in ["survival", "dungeon"] or not raw.get("id") is String:
		return false
	if raw.id != "%s:%s:end:v1" % [raw.mode, raw.run_id] or not raw.get("won") is bool:
		return false
	for key in ["char_id", "arena_id", "difficulty_id", "physique"]:
		if not raw.get(key) is String or raw[key].length() > 128:
			return false
	if raw.char_id.is_empty() or raw.arena_id.is_empty() or DIFFICULTY.normalize(raw.difficulty_id) != raw.difficulty_id:
		return false
	for key in ["progress", "kills", "rank", "wild", "refines", "extreme_refines", "stones", "rewinds", "bosses"]:
		if not raw.get(key) is int or raw[key] < 0 or raw[key] > 1000000000:
			return false
	var maximum := 20 if raw.mode == "survival" else 40
	if raw.progress > maximum or (raw.mode == "survival" and raw.progress < 1) or (raw.won and raw.progress != maximum):
		return false
	if raw.rank < 1 or raw.rank > 5 or raw.rewinds > 2:
		return false
	if not raw.get("gu") is Dictionary or not raw.get("kms") is Array or raw.gu.size() > 512 or raw.kms.size() > 512:
		return false
	for key in raw.gu:
		if not key is String or key.is_empty() or key.length() > 128 or not raw.gu[key] is int or raw.gu[key] < 1 or raw.gu[key] > 6:
			return false
	var seen := {}
	for key in raw.kms:
		if not key is String or key.is_empty() or key.length() > 128 or seen.has(key):
			return false
		seen[key] = true
	return true


static func has_outbox_data(raw: Dictionary) -> bool:
	return raw.has("meta_outbox") and (not raw.meta_outbox is Dictionary or not raw.meta_outbox.is_empty())


static func make_outbox(event: Dictionary) -> Dictionary:
	return {"status": "pending", "event": event.duplicate(true), "report": {}}


static func valid_outbox(raw: Variant, expected: Dictionary) -> bool:
	if not raw is Dictionary:
		return false
	if expected.is_empty():
		return raw.is_empty()
	if raw.get("status") is String and raw.status == "legacy":
		return raw.size() == 1
	if not raw.get("status") is String or raw.status not in ["pending", "applied"] or not raw.get("report") is Dictionary or not valid_event(raw.get("event")):
		return false
	if raw.event != expected:
		return false
	return raw.status != "pending" or raw.report.is_empty()


# The callback MUST durably persist the current run/outbox atomically. A second
# invocation writes the acknowledgement after the independent meta commit.
# On ack failure we retain pending in memory as well as on disk.
static func flush(meta, outbox: Dictionary, write_run: Callable) -> bool:
	if outbox.is_empty() or outbox.get("status") == "legacy":
		return bool(write_run.call())
	if meta == null:
		return false
	var event: Dictionary = outbox.event
	if outbox.status == "applied":
		var receipt: Dictionary = meta.lookup_receipt(event)
		return bool(receipt.get("ok", false)) and bool(write_run.call())
	if not bool(write_run.call()):
		return false
	var applied: Dictionary = meta.apply_transaction(event)
	if not bool(applied.get("ok", false)):
		return false
	outbox.status = "applied"
	outbox.report = applied.get("report", {}).duplicate(true)
	if not bool(write_run.call()):
		outbox.status = "pending"
		outbox.report = {}
		return false
	return true
