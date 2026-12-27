extends RefCounted

var catalog
var owner: int
var items := {}
var next_uid := 1
var main := 0
var selected := 0
var assisted := false

func _init(defs, actor_id: int):
	catalog = defs
	owner = actor_id

func acquire(kind: String, vital := false) -> int:
	if not catalog.entries.has(kind):
		return 0
	var uid := next_uid
	next_uid += 1
	items[uid] = {"uid":uid, "kind":kind, "owner":owner, "hunger":0, "injured":false, "vital":vital}
	if main == 0 and catalog.entries[kind].role == "blade":
		main = uid
		if selected == 0:
			selected = uid
	return uid

func hotbar() -> Array:
	var order := items.keys()
	order.sort()
	return order.slice(0, 10)

func active_uid() -> int:
	return selected if items.has(selected) else main

func select_slot(slot: int) -> Dictionary:
	var bar := hotbar()
	if slot < 0 or slot >= bar.size():
		return {}
	var uid: int = bar[slot]
	var item: Dictionary = items[uid]
	var spec: Dictionary = catalog.entries[item.kind]
	selected = uid
	match spec.role:
		"blade":
			main = uid
		"support":
			assisted = not assisted
	return {"slot":slot, "uid":uid, "kind":item.kind, "role":spec.role}

func ids(kind: String) -> Array:
	var result := []
	for item in items.values():
		if item.kind == kind:
			result.append(item.uid)
	return result

func usable(uid: int) -> bool:
	return items.has(uid) and items[uid].owner == owner and not items[uid].injured and items[uid].hunger < 2

func strength(uid: int) -> int:
	var base: int = catalog.entries[items[uid].kind].power
	return base if items[uid].hunger == 0 else floori(base * 0.75)

# Resolve contributors before payment. The projectile keeps the resulting values.
func blade_spec() -> Dictionary:
	if not usable(main):
		return {}
	var base: Dictionary = catalog.entries[items[main].kind]
	var result := {"source":base.id, "uids":[main], "power":strength(main),
		"cost":base.cost, "range":base.range, "cooldown":base.cooldown, "pierce":base.pierce}
	if not assisted:
		return result
	var used := {}
	for item in items.values():
		var spec: Dictionary = catalog.entries[item.kind]
		if spec.role != "support" or spec.target != base.id or not usable(item.uid):
			continue
		var count: int = used.get(spec.group, 0)
		if count >= spec.limit:
			continue
		used[spec.group] = count + 1
		result.uids.append(item.uid)
		result.power += strength(item.uid)
		result.cost += spec.cost
		result.pierce += spec.pierce
	return result

func snapshot() -> Dictionary:
	return {"items":items.duplicate(true), "next_uid":next_uid, "main":main, "selected":active_uid(), "assisted":assisted}

func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("items") is Dictionary or not data.get("next_uid") is int:
		return false
	if not data.get("main") is int or not data.get("assisted") is bool or not data.items.has(data.main):
		return false
	var sel: Variant = data.get("selected", data.main)
	if not sel is int or not data.items.has(sel):
		return false
	var vital_count := 0
	for uid in data.items:
		var item: Variant = data.items[uid]
		if not uid is int or uid < 1 or uid >= data.next_uid or not item is Dictionary:
			return false
		if not item.get("uid") is int or item.uid != uid or not item.get("owner") is int or item.owner != owner:
			return false
		if not item.get("kind") is String or not catalog.entries.has(item.kind):
			return false
		if not item.get("vital") is bool or not item.get("injured") is bool:
			return false
		if not item.get("hunger") is int or item.hunger < 0 or item.hunger > 2:
			return false
		vital_count += int(item.vital)
	if vital_count > 1 or catalog.entries[data.items[data.main].kind].role != "blade":
		return false
	items = data.items.duplicate(true)
	next_uid = data.next_uid
	main = data.main
	selected = sel
	assisted = data.assisted
	return true
