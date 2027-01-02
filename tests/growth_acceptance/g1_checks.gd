extends RefCounted

const Cases = preload("res://tests/growth_acceptance/g1_cases.gd")
const NEIGHBORS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


# Only the paper layout. Never call the game's pathfinder to derive an answer.
static func component(start: Vector2i, holes: Array, avoid_nest := false) -> Dictionary:
	var seen := {}
	var queue := [start]
	var index := 0
	while index < queue.size():
		var p: Vector2i = queue[index]
		index += 1
		if seen.has(p) or not Rect2i(0, 0, 61, 15).has_point(p):
			continue
		if avoid_nest and Rect2i(Cases.M - Vector2i(2, 2), Vector2i(5, 5)).has_point(p):
			continue
		var tile: String = Cases.ROWS[p.y][p.x]
		if tile == "#" or (tile == "+" and p not in holes):
			continue
		seen[p] = true
		for d in NEIGHBORS:
			queue.append(p + d)
	return seen


static func walkable(turns: Array, holes: Array) -> bool:
	if turns.size() < 2:
		return false
	var allowed := component(turns[0], holes, true)
	var p: Vector2i = turns[0]
	for i in range(1, turns.size()):
		var step: Vector2i = (turns[i] - p).sign()
		if step not in NEIGHBORS:
			return false
		while p != turns[i]:
			p += step
			if p not in allowed:
				return false
	return true


# Compare the contract-facing world with the frozen slice. Do not rely on
# edge ordering, orientation, or the name chosen for a particular link ID.
static func slice_error(world: Dictionary, seed_value: int) -> String:
	var sites: Dictionary = world.get("sites", {})
	var camps: Array = world.get("camps", [])
	if sites.size() != Cases.SITES.size() or camps.size() != Cases.CAMPS.size():
		return "site/camp count"
	for id in Cases.SITES:
		var site: Dictionary = sites.get(id, {})
		if site.get("id") != id or site.get("name") != Cases.SITES[id] or site.get("band") != int(id[1]):
			return "site " + id
		if (id in camps) != (id in Cases.CAMPS):
			return "camp " + id
	var pending := Cases.RING + [Cases.SHORTCUT]
	var ids := {}
	for edge in world.get("links", []):
		var id: String = edge.get("id", "")
		if id.is_empty() or ids.has(id) or edge.get("bidirectional") != true:
			return "invalid link id or direction: " + id
		ids[id] = true
		var key := [edge.get("a"), edge.get("b"), edge.get("kind")]
		if key not in pending:
			key = [key[1], key[0], key[2]]
		if key not in pending:
			return "unexpected or duplicate link: " + id
		pending.erase(key)
	if not pending.is_empty():
		return "missing links: " + str(pending)
	var layout: Dictionary = world.get("layouts", {}).get("ferry4", {})
	if layout.get("band") != 4 or layout.get("id") != "ferry4":
		return "missing ferry4"
	if seed_value == 0 and Array(layout.get("rows", [])) != Cases.ROWS:
		return "seed 0 layout"
	return ""


# Feed the committed events for one uninterrupted trip, including non-nav
# events. Reject shortcuts via fast travel, defeat, or a silent second arrival.
static func trip_error(events: Array, sites: Array, excluded_encounters: Array = []) -> String:
	var ids := {}
	var i := 1
	for event in events:
		if event.get("type") == "encounter.finished" and event.get("payload", {}).get("encounter_id") in excluded_encounters:
			return "forbidden encounter: " + str(event.get("id"))
		if event.get("type") != "nav.arrived":
			continue
		var id: String = event.get("id", "")
		if id.is_empty() or ids.has(id) or event.get("source") != "A8":
			return "arrival identity: " + id
		ids[id] = true
		var p: Dictionary = event.get("payload", {})
		if i >= sites.size() or p.get("from") != sites[i - 1] or p.get("to") != sites[i]:
			return "arrival %d: %s" % [i, p]
		var dug: bool = sites[i - 1] == "D4" and sites[i] == "E4" and p.get("via") == "dig"
		if not dug and p.get("via") != "walk":
			return "wrong travel mode: " + id
		i += 1
	return "" if i == sites.size() else "missing arrival %d" % i


# One row at rest, then one row per actual switch. Use one exact integer unit
# throughout; stock contains disjoint stores, including ice and unloaded water.
static func gate_error(rows: Array, switches: int, closed: bool) -> String:
	if switches <= 0 or rows.size() != switches + 1:
		return "gate sample count"
	var previous := 0
	for i in rows.size():
		var row: Dictionary = rows[i]
		var mode := "west" if i % 2 == 0 else "down"
		if row.get("gate") != mode:
			return "gate at %d" % i
		var stock: Array = row.get("stock", [])
		if stock.is_empty() or not stock.all(func(v): return v is int and v >= 0):
			return "missing or negative stock at %d" % i
		if not (row.get("in") is int and row.get("out") is int):
			return "missing or non-integral flow at %d" % i
		var incoming: int = row["in"]
		var outgoing: int = row["out"]
		if incoming < 0 or outgoing < 0 or ((closed or i == 0) and (incoming + outgoing != 0)):
			return "invalid flow at %d" % i
		var total: int = stock.reduce(func(a, b): return a + b, 0)
		if i == 0 and total == 0:
			return "empty test reservoir"
		if i > 0 and total != previous + incoming - outgoing:
			return "balance at %d: %d + %d - %d != %d" % [i, previous, incoming, outgoing, total]
		previous = total
	return ""


# One electric discharge. An ID must occur just once across all chunk reports.
static func hits_match(events: Array, expected: Array) -> bool:
	var left := expected.duplicate()
	var seen := {}
	for event in events:
		if event.get("type") != "hazard.hit":
			continue
		var event_id: String = event.get("id", "")
		if event_id.is_empty() or event_id in seen:
			return false
		seen[event_id] = true
		var payload: Dictionary = event.get("payload", {})
		if event.get("source") != "A3" or not payload.get("kind") or not payload.has("entity_ids"):
			return false
		for id in payload.entity_ids:
			if id not in left:
				return false
			left.erase(id)
	return left.is_empty()


# Check invariant observations separately from full scene/snapshot comparisons.
static func branch_error(branch: String, observation: Dictionary) -> String:
	if branch not in Cases.BRANCHES:
		return "unknown branch: " + branch
	for i in Cases.BRANCH_FIELDS.size():
		var key: String = Cases.BRANCH_FIELDS[i]
		if observation.get(key) != Cases.BRANCHES[branch][i]:
			return "%s: %s" % [branch, key]
	return ""


# Compare complete readbacks including the character, account, index and save
# revision. A second recovery must not alter any of them.
static func atomic(before: Dictionary, after: Dictionary, first: Dictionary, second: Dictionary) -> bool:
	for key in ["character", "account", "index", "revision"]:
		if not before.has(key) or not after.has(key):
			return false
	return before != after and first == second and (first == before or first == after)
