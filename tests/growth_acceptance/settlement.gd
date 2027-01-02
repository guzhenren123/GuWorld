extends RefCounted

# Passive A4 observer. Tick also reads these two scripts directly from A4.
# Forward the exact inputs and reply; copy the receipt before X empties it.
var real
var Field
var Adapter
var start: Dictionary
var quotes := []
var fees := {}
var total := 0
var calls := []
var original
var at_finish := {}


func _init(session) -> void:
	var run = session.state.actor
	start = run.snapshot().duplicate(true)
	for i in start.weapons.size():
		var weapon: Dictionary = start.weapons[i]
		var rank := 5 if weapon.get("rank5", false) else clampi(int(weapon.get("tier", 0)) + 1, 1, 4)
		# Independent old diet table: ranks 1/2, 3/4 and 5 cost 1, 2 and 3.
		var price: int = 0 if weapon.id == "cicada" else [0, 1, 1, 2, 2, 3][rank]
		var profile: Dictionary = run.weapon_diet_profile(i)
		quotes.append({"slot": i, "id": weapon.id, "rank": rank, "expected": price,
			"proxy_gold": profile.get("proxy_gold"), "exempt": profile.get("exempt")})
		if price > 0:
			fees["slot_%d" % i] = price
			total += price
	real = session.ports.modules.A4
	Field = real.Field
	Adapter = real.Adapter
	session.ports.modules.A4 = self


func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
	if op != "finish":
		return real.resolve(op, state, args)
	original = state.actor
	at_finish = original.snapshot().duplicate(true)
	var pending: Array = state.combat.drops.filter(func(d): return d.kind in ["gold", "rough"])
	var reply: Dictionary = real.resolve(op, state, args)
	calls.append({"command": args.command_id, "encounter": state.combat.encounter_id, "code": reply.code,
		"outcome": reply.value.get("outcome"), "pending": pending, "collected": reply.value.get("collected"),
		"gold": at_finish.gold, "xp": at_finish.xp, "feeding": feeding(at_finish.cult)}.duplicate(true))
	return reply


static func feeding(cult: Dictionary) -> Dictionary:
	var state: Dictionary = cult.get("feeding", {})
	return {"serial": state.get("battle_serial", 0), "due": cult.get("gu_feed_due", 0),
		"slots": state.get("due", {}), "missed": state.get("missed", {}),
		"dormant": state.get("dormant", {})}.duplicate(true)


# These samples use casual mode, with no level-up, purchases or other income.
func close(session, expected_gold: int, expected_xp: float) -> Dictionary:
	session.ports.modules.A4 = real
	var run = session.state.actor
	var before := feeding(start.cult)
	var after := feeding(run.cult)
	var paid := total if start.gold + expected_gold >= total else 0
	var expected := {"serial": int(before.serial) + 1, "due": total - paid, "slots": {}, "missed": {}, "dormant": {}}
	if expected.due > 0:
		expected.slots = fees
		for key in fees:
			expected.missed[key] = 1
	var report := {"ok": false, "calls": calls, "diets": quotes, "fee": total, "expected_paid": paid,
		"expected_gross": expected_gold, "expected_xp": expected_xp, "gold": [start.gold, run.gold],
		"xp": [start.xp, run.xp], "before": before, "after": after, "expected": expected}
	if calls.size() != 1 or not calls[0].collected is Array:
		return report
	var receipt: Dictionary = calls[0]
	var unclaimed := 0
	var rough: Array = at_finish.rough_stones.duplicate(true)
	var ids := {}
	for drop in receipt.collected:
		if not drop is Dictionary or not drop.has("id") or ids.has(drop.id):
			return report
		ids[drop.id] = true
		if drop.get("kind") == "gold" and drop.get("val") is int and drop.val > 0:
			unclaimed += drop.val
		elif drop.get("kind") == "rough" and drop.has("stone"):
			rough.append(drop.stone)
		else:
			return report
	var picked: int = at_finish.gold - start.gold
	report.picked = picked
	report.pending_gold = unclaimed
	report.gross = picked + unclaimed
	report.paid = at_finish.gold + unclaimed - run.gold
	report.net = run.gold - start.gold
	report.private_copy = original != run and original.snapshot() == at_finish
	report.ok = receipt.code == "ok" and receipt.outcome == "won" and receipt.encounter == session.state.combat.encounter_id \
		and receipt.pending == receipt.collected and receipt.feeding == before and report.private_copy \
		and total > 0 and quotes.all(func(q): return q.proxy_gold == q.expected and q.exempt == (q.expected == 0)) \
		and picked >= 0 and is_equal_approx(at_finish.xp - start.xp, picked * 2.4) and report.gross == expected_gold \
		and is_equal_approx(run.xp - start.xp, expected_xp) and report.paid == paid and report.net == expected_gold - paid \
		and run.cult.has("gu_feed_due") and after == expected and run.rough_stones == rough and run.wave == start.wave \
		and not session.state.combat.drops.any(func(d): return d.kind in ["gold", "rough"])
	return report
