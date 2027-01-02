extends SceneTree

# Q04 故障注入。仅给临时 A1 指定坏模板，未对游戏中的角色、地形或进度作写入。
const Rules = preload("res://tests/growth_rooms_acceptance/qb_rules.gd")
const F = preload("res://tests/growth_rooms_fixtures.gd")
const Session = preload("res://rules/growth/integration/session.gd")
const A1 = preload("res://rules/growth/world/port.gd")
const A2 = preload("res://rules/growth/terrain/port.gd")
const BAD := "c1.r05.a"
const LANDING := {"layout": "river5", "x": 6, "y": 7}
var checks := 0
var failures := 0


class Broken:
	var calls := []
	var include_fallback := false

	func shape(w: Dictionary, r: Dictionary, attempt: int) -> Dictionary:
		var result := A1._footprint(w, r, attempt)
		if r.id == BAD:
			calls.append(attempt)
			if attempt < 8 or include_fallback:
				result.shape_id = "qb_no_landing"
				result.cells.erase(LANDING)
		return result

	func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
		if op == "build":
			return A1._build_result(args, shape)
		return A1.resolve(op, state, args)


func check(ok: bool, msg: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", msg)
	return ok


func faults(errors: Array, amount: int) -> bool:
	print("INJECTION ", errors)
	if not check(errors.size() == amount, "fault count %d" % amount):
		return false
	for i in amount:
		var expected := {"seed": 0, "arena_id": "qingmao", "room_id": BAD, "cell": LANDING,
			"reason": "landing", "shape_id": "qb_no_landing", "retry": i}
		if not check(errors[i] == expected, "wrong diagnostic " + str(errors[i])):
			return false
	return true


func fallback() -> bool:
	var spec := {"seed": 0, "generator_version": 2, "start_arena_id": "qingmao",
		"route": Rules.expected(0, "qingmao")}
	var good := A1.resolve("build", {}, spec)
	var provider := Broken.new()
	var repaired := provider.resolve("build", {}, spec)
	if not check(good.ok and repaired.ok and provider.calls == range(9), "baseline and fallback"):
		return false
	var g: Dictionary = good.value
	var w: Dictionary = repaired.value
	var r: Dictionary = w.rooms[BAD]
	if not check(g.fallback_count == 0 and g.generation_errors.is_empty() and w.fallback_count == 1
			and r.retry == 8 and r.shape_id == "sandbar_fallback" and r.cells != g.rooms[BAD].cells
			and r.inside == LANDING and r.has_lock and r.room_type == "elite_room"
			and w.groups == g.groups and w.gate_by_cell == g.gate_by_cell and w.finds == g.finds,
			"one actual local repair, same offers and locks") or not faults(w.generation_errors, 8):
		return false
	for id in g.rooms:
		if id != BAD and not check(w.rooms[id] == g.rooms[id], "unrelated room " + id):
			return false
	for key in ["id", "chapter", "arena_id", "depth", "slot", "room_type", "gate", "inside", "outside", "gate_id"]:
		if not check(r[key] == g.rooms[BAD][key], "room identity " + key):
			return false
	var changes := 0
	for layout in g.layouts:
		var rows: Array = w.layouts[layout].rows
		var old: Array = g.layouts[layout].rows
		for y in rows.size():
			if rows[y] == old[y]:
				continue
			for x in rows[y].length():
				if rows[y][x] != old[y][x]:
					changes += 1
					var cell := {"layout": layout, "x": x, "y": y}
					if not check(cell in r.cells or cell in g.rooms[BAD].cells, "foreign terrain " + str(cell)):
						return false
	var reachable := A2.resolve("path", {"world": w, "water": {}, "terrain": {}},
		{"from": {"band": 5, "x": 416, "y": 480}, "to": {"band": 5, "x": 416, "y": 608}, "radius": 28})
	print("FALLBACK ", BAD, " retries=", provider.calls, " terrain_changes=", changes,
		" preserved=", w.rooms.size() - 1, " shape=", r.shape_id, " path=", reachable.code)
	return check(changes > 0 and reachable.ok and Rules.quota(r, "standard").total == 8
		and Rules.Route.quota(r, "standard") == Rules.quota(r, "standard"), "quota and safe floor preserved")


func reject() -> bool:
	var catalog := F.Catalog.new()
	if not check(catalog.load_all(), "catalog"):
		return false
	var folder := "user://qb-fault/"
	var game := Session.new(catalog, folder)
	if not check(game.create(F.ROLE, 17, F.TEMPLATE).ok, "pre-existing character"):
		return false
	var before := game.state
	var disk := game._storage("load", F.ROLE)
	var roster := game.list_characters()
	var broken := Broken.new()
	broken.include_fallback = true
	game.ports.modules.A1 = broken
	var denied := game.create("qb-bad", 0, F.TEMPLATE)
	var absent := game._storage("load", "qb-bad")
	var reopened := Session.new(catalog, folder)
	var restored := reopened.resume(F.ROLE)
	var disk_after := reopened._storage("load", F.ROLE)
	var roster_after := reopened.list_characters()
	var prior := game._character(before)
	var memory := reopened._character(reopened.state) if restored.ok else {}
	print("SAME A5=", disk.value == disk_after.value, " roster=", roster.value == roster_after.value,
		" memory=", prior == memory, " A5_only_fields=", disk.value.character.keys().filter(func(k): return not prior.has(k)))
	print("REJECT code=", denied.code, " attempts=", broken.calls, " new=", absent.code,
		" prior=", restored.code, " disk=", ProjectSettings.globalize_path(folder))
	return check(broken.calls == range(9) and not denied.ok and denied.code == "blocked" and denied.patch == {}
		and absent.code == "not_found" and is_same(game.state, before), "broken fallback must not create or adopt") \
		and faults(denied.get("errors", []), 9) \
		and check(restored.ok and roster.ok and roster_after.ok and roster.value == roster_after.value
			and disk.ok and disk_after.ok and disk.value == disk_after.value
			and prior == memory and before.world == reopened.state.world, "original save exact after rejection")


func _initialize() -> void:
	var repaired := fallback()
	var refused := reject()
	check(repaired and refused, "both fault branches")
	print("QB_FAULT checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
