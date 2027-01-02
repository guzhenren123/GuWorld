extends "res://tests/growth_acceptance/routes.gd"

const Settlement = preload("res://tests/growth_acceptance/settlement.gd")
const OIL := "item_ri_fuel_oil_gu"
const STONE := "item_ri_earth_stone_armor"
const WINE := "item_ri_liquor_bitter_wine"
const ID := "demo-a"
const ENCOUNTER := "demo-a:monkey:1"
var opening := {}
var mid := {}
var before_nest := {}


func _progress(cult: Dictionary) -> Dictionary:
	return {"feeding": cult.get("feeding"), "due": cult.get("gu_feed_due"),
		"meal": Settlement.feeding(cult), "proficiency": cult.get("proficiency")}.duplicate(true)


func _log(label: String, s: Dictionary) -> void:
	var file := FileAccess.open(driver.prefix + label + ".bin", FileAccess.WRITE)
	file.store_var(s)
	file.close()
	print("Q_SNAPSHOT ", label, " ", JSON.stringify({"id": s.meta.character_id, "seed": s.meta.seed, "tick": s.meta.tick,
		"encounter": s.combat.encounter_id, "status": s.combat.status, "pos": s.nav.pos, "camp": s.nav.last_camp,
		"enemies": s.combat.entities.map(func(e): return [e.id, e.pos, e.hp]), "shots": s.combat.projectiles.map(func(p): return p.id),
		"drops": s.combat.get("drops", []), "bag": s.actor.items, "hp": s.journal.hp, "essence": s.actor.cult.zhenyuan,
		"cap": s.actor.cult.zuida_zhenyuan, "uses": s.actor.cicada_uses, "gold": s.actor.gold,
		"xp": s.actor.xp, "gate": s.water.gate, "stock": s.water.reservoirs, "edits": s.terrain.edits,
		"gear": s.actor.weapons.map(func(w): return w.id), "auto_stone": s.actor.cult.auto_stone,
		"stone_cooldown": s.actor.cult.stone_cooldown,
		"cp": s.journal.opener.get("checkpoint_id"), "cleared": s.combat.get("cleared_nests")}))


func _setup(name: String, no_cicada := false) -> bool:
	session.save_root = driver.prefix + name + "/"
	var template: Dictionary = driver.TEMPLATE.duplicate()
	if no_cicada:
		template.char_id = "character_ri_bai_ning_bing"
	if not session.create(ID, 0, template).ok or not session.state.actor.add_item(OIL) \
			or not _cross("D3", "D4") or not walk([[5, 4], [26, 4], [26, 3]]):
		return false
	before_nest = _progress(session.state.actor.cult)
	if not session.dispatch("A2", "dig", {"cells": [C.cell(Vector2i(27, 3))]}, "pre:high").ok \
			or not session.dispatch("A8", "mark", {"pos": session.state.nav.pos, "label": "before M"}).ok \
			or not walk([[26, 4], [12, 4], [12, 8], [13, 8]]) or not session.step().ok:
		return false
	opening = driver.snapshot()
	_log(name + "-T0", opening)
	return opening.combat.status == "active" and opening.combat.encounter_id == ENCOUNTER \
		and opening.combat.entities.size() == 2 and opening.combat.checkpoint.is_empty() == no_cicada


func _fire(dir: Vector2, damage: float, distance: float, key: String, speed := 2400.0, pierce := 0) -> Dictionary:
	# Accepted straight shot at A4's rule input; actual segment, impacts,
	# ownership and settlement are determined by the candidate.
	var shot := {"pos": _point(session.state.nav.pos), "vel": dir * speed, "dmg": damage, "dist_left": distance,
		"path": "moon", "move_id": key, "piercing": pierce}
	return session.dispatch("A4", "step", {"dt": 1.0 / 60.0, "actions": [{"type": "fire", "projectile": shot}]}, key)


func _breach() -> bool:
	if not walk([[13, 9], [18, 9], [18, 10], [26, 10]]):
		return false
	for x in range(27, 34):
		var target := Vector2i(x, 10)
		var hit: Dictionary
		if x == 27 or x == 33:
			hit = _fire(Vector2.RIGHT, 1, 630, "wall:%d" % x)
			print("Q_IMPACT ", x, " ", JSON.stringify({"events": hit.events.map(func(e): return [e.id, e.type]),
				"shots": session.state.combat.projectiles.size(), "credit": session.state.combat.hit_move_ids}))
			if not hit.events.any(func(e): return e.type == "terrain.changed" and e.payload.cells == [C.cell(target)]) \
					or not session.state.combat.projectiles.is_empty():
				return false
		else:
			hit = session.dispatch("A2", "dig", {"cells": [C.cell(target)]}, "low:%d" % x)
		if not hit.ok or not move_to(point(x, 10)):
			return false
	return move_to(point(40, 10))


func _identities() -> Array:
	return session.state.combat.entities.map(func(e): return e.id)


func _wall_pursuit() -> void:
	# Place an ordinary, provoked A4 encounter across the low wall. A4
	# creates the pursuer; the only terrain edits come from real shots.
	session.save_root = driver.prefix + "wall/"
	if not session.create("q-wall", 0, driver.TEMPLATE).ok or not _cross("D3", "D4") \
			or not walk([[5, 4], [24, 4], [24, 10], [26, 10]]):
		driver.unavailable("G1.2-05/wall", "Q", "entry")
		return
	var spawned: Dictionary = session.dispatch("A4", "start", {"encounter_id": "wall:1", "site": "D4",
		"region_id": "stone_forest", "boss": false, "provoked": true, "home": point(35, 10)})
	if not spawned.ok or _identities().size() != 1:
		driver.unavailable("G1.2-05/wall", "Q", spawned.code)
		return
	var initial: Dictionary = session.state.combat.entities.front()
	var steps := []
	var ok := true
	for x in range(27, 34):
		if x in [27, 33]:
			for i in 10:
				var step: Dictionary = session.dispatch("A4", "step", {"dt": 0.05, "actions": []})
				ok = ok and step.ok and _identities() == [initial.id] and session.state.combat.entities[0].pos.x >= 34 * 64
		var hit: Dictionary = _fire(Vector2.RIGHT, 1, 900, "occluded:%d" % x, 40000)
		var enemy: Dictionary = session.state.combat.entities.front()
		var types: Array = hit.events.map(func(e): return e.type)
		ok = ok and hit.ok and enemy.id == initial.id and enemy.hp == initial.hp and session.state.combat.projectiles.is_empty() \
			and types == ["terrain.request", "terrain.changed", "water.warning", "water.changed"] \
			and hit.events[1].payload.cells == [C.cell(Vector2i(x, 10))] and session.state.terrain.edits.size() == x - 26
		steps.append([x, types, hit.code, enemy.pos, enemy.hp])
	var direct: Dictionary = _fire(Vector2.RIGHT, 1, 900, "clear", 40000)
	var struck: Dictionary = session.state.combat.entities.front()
	ok = ok and direct.ok and struck.id == initial.id and struck.hp < initial.hp and "clear" in session.state.combat.hit_move_ids
	var west := false
	if walk([[24, 10]]):
		for i in 200:
			var step: Dictionary = session.dispatch("A4", "step", {"dt": 0.05, "actions": []})
			if not step.ok or _identities() != [initial.id]:
				break
			if session.state.combat.entities[0].pos.x < 27 * 64:
				west = true
				break
	driver.record("G1.2-05/wall", "A2/A3/A4/X", ok and west,
		{"enemy": initial.id, "before": initial.hp, "barrier": steps, "after": struck.hp, "crossed": west,
		"end": session.state.combat.entities.map(func(e): return e.pos), "credit": session.state.combat.hit_move_ids})


func _pursuit(back: bool, diagnostic := false) -> bool:
	var ids := _identities()
	var frames := []
	var zones := {}
	var last := {}
	var stable := true
	var fired := false
	var crossed := false
	var shot := ""
	var resources: Dictionary = session.state.actor.snapshot().duplicate(true)
	var goal := (26.0 * 64 if diagnostic else 1109.0) if back else 35.0 * 64
	var change := {}
	var stop := 0
	for i in 900:
		var result: Dictionary
		if not back and i == 0:
			result = _fire(Vector2.LEFT, 0.1, 1900, "westbound", 3600, 2)
			if not session.state.combat.projectiles.is_empty():
				shot = session.state.combat.projectiles[0].id
				fired = true
		else:
			result = session.dispatch("A4", "step", {"dt": 0.05, "actions": []})
		var s: Dictionary = session.state
		stop = i
		var actor: Dictionary = s.actor.snapshot()
		if not result.ok or s.combat.status != "active" or _identities() != ids or s.journal.nest_attempts != 1 \
				or s.combat.encounter_id != ENCOUNTER or actor != resources:
			change = {"code": result.code, "status": s.combat.status, "ids": _identities(),
				"attempts": s.journal.nest_attempts, "encounter": s.combat.encounter_id, "events": result.events,
				"actor_delta": actor.keys().filter(func(k): return resources.get(k) != actor[k]),
				"hp": s.journal.hp, "foot": s.nav.pos}
			stable = false
			break
		for record in s.combat.entities + s.combat.projectiles:
			if record.id not in ids and record.id != shot:
				continue
			var zone := floori(record.pos.x / 1110.0)
			if last.get(record.id) != zone:
				frames.append([i, record.id, zone, record.pos])
				last[record.id] = zone
				if not zones.has(record.id):
					zones[record.id] = []
				zones[record.id].append(zone)
		if s.combat.entities.all(func(e): return e.pos.x <= goal if back else e.pos.x >= goal):
			crossed = true
			break
	if diagnostic:
		# Preserve the exact old return probe. Its target at x=1504 lies
		# inside zone 1 and allows the boss to reach contact range.
		print("Q_OLD_RETURN ", JSON.stringify({"last": stop, "crossed": crossed, "change": change,
			"end": session.state.combat.entities.map(func(e): return e.pos)}))
		return stable and crossed
	var expected := [2, 1, 0] if back else [0, 1, 2]
	var valid: bool = stable and crossed and ids.size() == 2 and ids.all(func(id): return zones.get(id) == expected) \
		and (back or (fired and zones.get(shot) == [2, 1, 0]))
	driver.record("G1.2-06/return" if back else "G1.2-06/forward", "A2/A4/A8/X", valid,
		{"frames": frames, "last": stop, "zones": zones, "stable": stable, "crossed": crossed, "ids": ids,
			"change": change, "end": session.state.combat.entities.map(func(e): return e.pos)})
	return stable and crossed


func _channel() -> void:
	var id_list := _identities()
	var saved: bool = session.save().ok
	if not saved or id_list.size() != 2:
		driver.unavailable("G1.2-04", "Q", "missing enemies")
		return
	for phase in ["open", "ice", "melt", "dry"]:
		if not session.resume(ID).ok:
			driver.unavailable("G1.2-04", "A5", "reload")
			return
		# Keep the prescribed virtual occupant cells independent from AI positions.
		# Use real combat IDs and the live breach; dry control uses a separate
		# A3 view so that no river or enemy state is modified by the test.
		var input := C.shock_input()
		var names := {"hero": ID, "monkey-w": id_list[0], "monkey-e": id_list[1]}
		for target in input.entities:
			target.id = names.get(target.id, target.id)
		if phase in ["ice", "melt"]:
			var freeze: Dictionary = session.dispatch("A3", "freeze", {"cells": [C.cell(C.ICE)], "ticks": 2})
			if not freeze.ok or (phase == "melt" and not session.dispatch("A3", "step", {"ticks": 2}).ok):
				driver.unavailable("G1.2-04", "A3", "ice")
				continue
		var hp := _health()
		var shock: Dictionary
		var result: Dictionary
		var key: String = "q:channel:" + phase
		if phase == "dry":
			var water: Dictionary = session.state.water.duplicate(true)
			water.levels.erase("ferry4:30:10")
			shock = session.ports.modules.A3.resolve("shock", {"water": water}, input.merged({"command_id": key}))
			result = session.dispatch("A4", "hit", shock.events[0].payload, key) if not shock.events.is_empty() else shock
		else:
			shock = session.dispatch("A3", "shock", input, key)
			result = shock
		var after := _health()
		var expected := [ID, id_list[0]]
		var connected: bool = phase in ["open", "melt"]
		if connected:
			expected.append(id_list[1])
		var valid: bool = result.ok and Q.hits_match(shock.events, expected) and hp[ID] - after[ID] == 2 \
			and hp[id_list[0]] - after[id_list[0]] == 17 and hp[id_list[1]] - after[id_list[1]] == (17 if connected else 0)
		driver.record("G1.2-04/hp-" + phase, "A3/A4/X", valid, {"before": hp, "after": after, "input": input,
			"events": shock.events, "component": shock.value.get("cells"), "code": result.code})
	session.resume(ID)


func _health() -> Dictionary:
	var hp := {ID: session.state.journal.hp}
	for enemy in session.state.combat.entities:
		hp[enemy.id] = enemy.hp
	return hp


func _t1(name: String) -> bool:
	var run = session.state.actor
	if not run.remove_item(OIL) or not run.add_item(STONE) or not run.add_item(WINE):
		return false
	var paid: Dictionary = run.CULT_V2.spend_essence_pools(run.cult, 53.0, true)
	if not paid.paid or not _fire(Vector2.RIGHT, 1000, 100, "first-kill").ok:
		return false
	if session.state.combat.entities.size() != 1 or not session.state.combat.entities.front().is_boss:
		return false
	if not _breach() or not session.dispatch("A3", "set_gate", {"mode": "down"}).ok:
		return false
	if not _fire(Vector2.LEFT, 0.1, 1400, "inflight", 1200).ok:
		return false
	mid = driver.snapshot()
	_log(name + "-T1", mid)
	return mid.actor.items.get(WINE) == 1 and not mid.actor.items.has(OIL) and opening.actor.items.get(OIL) == 1 \
		and mid.combat.status == "active" and not mid.combat.projectiles.is_empty() and not mid.combat.drops.is_empty() \
		and mid.terrain.edits.size() == 8 and mid.nav.site == "E4" and mid.nav.last_camp == "D4"


func _slots_and_suspend() -> void:
	var saves := {ID: mid}
	var ok: bool = session.save().ok
	for pair in [["demo-b", 17], ["twin", 0]]:
		ok = ok and session.create(pair[0], pair[1], driver.TEMPLATE).ok
		saves[pair[0]] = driver.snapshot()
	var listing: Dictionary = session.list_characters()
	var trace := []
	for slot in [ID, "demo-b", "twin", ID, "demo-b", ID]:
		var readback: Dictionary = session.resume(slot)
		var changed: Array = driver.differences(saves[slot])
		trace.append([slot, readback.code, changed, session.state.terrain.revision, session.state.combat.status])
		ok = ok and readback.ok and changed.is_empty()
	driver.record("G1.3-01/active", "A5/X", ok and listing.value.characters.size() == 3,
		{"slots": listing.value.characters, "trace": trace})
	var rev: int = session.revision
	game.notification(MainLoop.NOTIFICATION_APPLICATION_PAUSED)
	var pause: bool = game.growth.focus == "pause" and session.revision > rev
	game.notification(MainLoop.NOTIFICATION_APPLICATION_RESUMED)
	driver.key(KEY_ESCAPE)
	var equal: bool = driver.differences(mid).is_empty()
	driver.record("G1.3-02/suspend", "A4/A5/X", pause and equal and game.growth.focus == "field",
		{"pause_saved": pause, "identical": equal, "focus": game.growth.focus, "revision": session.revision})
	var next: Dictionary = session.step()
	if next.ok:
		_log("first-tick", driver.snapshot())
	session.resume(ID)
	driver.key(KEY_ESCAPE)
	driver.key(KEY_H)
	driver.record("G1.3-02/exit", "A5/X", next.ok and game.hub.active and not game.growth.active,
		{"input": "Esc H", "next_tick": next.code, "hub": game.hub.active})


func _reload() -> void:
	for path in ["resume-T1.bin", "first-tick.bin"]:
		if not FileAccess.file_exists(driver.prefix + path):
			driver.unavailable("G1.3-02/cold", "Q", "missing reference " + path)
			return
	if not await driver.mount("resume", false):
		return
	driver.game._act("growth_resume:" + ID)
	session = driver.session
	var saved: Dictionary = FileAccess.open(driver.prefix + "resume-T1.bin", FileAccess.READ).get_var()
	var predicted: Dictionary = FileAccess.open(driver.prefix + "first-tick.bin", FileAccess.READ).get_var()
	var changes: Array = driver.differences(saved)
	var tick: Dictionary = session.step()
	var delta: Array = driver.differences(predicted)
	driver.record("G1.3-02/cold", "A4/A5/X", changes.is_empty() and tick.ok and delta.is_empty(),
		{"before_tick": changes, "after_tick": delta, "tick": session.state.meta.tick, "events": tick.events})


func _outcome(name: String) -> void:
	var number: String = {"retreat":"G1.3-03", "defeat":"G1.3-04", "rewind":"G1.3-05"}[name]
	var account: String = session.save_root + "account.v1"
	var old_hash := FileAccess.get_sha256(account)
	var reply: Dictionary
	if name == "retreat":
		reply = session.dispatch("A4", "finish", {"outcome": "retreat"}, "q:withdraw")
	else:
		if name == "defeat":
			var empty = session.state.actor
			empty.cult.auto_stone = false
			empty.CULT_V2.spend_essence_pools(empty.cult, empty.CULT_V2.get_equivalent_essence(empty.cult), true)
			print("Q_NO_CICADA ", empty.char_id, " essence=", empty.cult.zhenyuan, " cp=", session.state.combat.checkpoint)
		reply = driver._lethal_hits(number, name == "defeat")
	if reply.is_empty():
		driver.unavailable(number, "A4/X", "lethal outcome not observed")
		return
	var now: Dictionary = driver.snapshot()
	_log(name + "-end", now)
	var finished: Array = reply.events.filter(func(e): return e.type == "encounter.finished")
	var victory_free: bool = finished.is_empty() if name == "rewind" else \
		finished.size() == 1 and _outcome_event(finished[0], name)
	var meals := [before_nest.meal, Settlement.feeding(opening.actor.cult),
		Settlement.feeding(mid.actor.cult), Settlement.feeding(now.actor.cult)]
	var resolved: Dictionary = {} if name == "rewind" else {ENCOUNTER: name}
	driver.record("G1.2-07/" + name, "A4/X", reply.ok and victory_free and now.combat.cleared_nests.is_empty() \
		and now.combat.resolved_ids == resolved and meals.all(func(m): return m == before_nest.meal) \
		and not now.journal.events.has(ENCOUNTER + ":won") and now.actor.xp == mid.actor.xp and now.actor.gold == mid.actor.gold,
		{"finished": finished, "gold": [mid.actor.gold, now.actor.gold], "xp": [mid.actor.xp, now.actor.xp],
			"resolved": now.combat.resolved_ids, "meals": meals, "before_nest": before_nest, "after": _progress(now.actor.cult)})
	var valid: bool = reply.ok and now.combat.cleared_nests.is_empty() and now.journal.opener.is_empty()
	var extra := {}
	if name == "rewind":
		var retry: Dictionary = session.dispatch("A4", "rewind", {"checkpoint_id": opening.combat.checkpoint.checkpoint_id})
		var expected := maxf(0, opening.actor.cult.zhenyuan - 0.2 * opening.actor.cult.zuida_zhenyuan)
		valid = valid and now.combat.rewound and now.combat.entities == opening.combat.entities \
			and now.combat.drops == opening.combat.drops and now.combat.projectiles == opening.combat.projectiles \
			and now.terrain == opening.terrain and now.water == opening.water and now.nav == opening.nav \
			and now.actor.items == opening.actor.items and now.actor.weapons == opening.actor.weapons \
			and now.actor.gold == opening.actor.gold and now.actor.xp == opening.actor.xp \
			and now.actor.cicada_uses == opening.actor.cicada_uses + 1 and is_equal_approx(now.actor.cult.zhenyuan, expected) \
			and retry.code == "unmet" and driver.differences(now).is_empty() \
			and reply.events.any(func(e): return e.type == "actor.request" and e.payload.op == "cicada_rewind")
		extra = {"quote_ratio": 0.2, "expected": expected, "retry": retry.code}
	else:
		valid = valid and now.combat.status == name and now.actor.items == mid.actor.items and now.actor.gold == mid.actor.gold \
			and now.actor.weapons.map(func(w): return w.id) == mid.actor.weapons.map(func(w): return w.id) \
			and now.terrain == mid.terrain and now.water == mid.water and now.combat.used_paths.is_empty() \
			and now.combat.hit_move_ids.is_empty() and now.combat.entities.any(func(e): return e.is_boss and e.pos == e.home) \
			and reply.events.any(func(e): return e.type == "encounter.finished" and e.payload.outcome == name)
		if name == "defeat":
			valid = valid and now.nav.pos == session.state.world.sites.D4.pos and now.actor.cicada_uses == 0 \
				and is_zero_approx(now.actor.cult.zhenyuan) and now.combat.checkpoint.is_empty() \
				and reply.events.any(func(e): return e.type == "nav.arrived" and e.payload.via == "defeat" and e.payload.to == "D4")
			extra = {"remaining": now.actor.cult.zhenyuan, "camp": now.nav.last_camp, "zero_auto": not now.actor.cult.auto_stone,
				"wallet": [mid.actor.gold, now.actor.gold], "home": now.combat.entities.map(func(e): return e.pos == e.home),
				"bag": now.actor.items == mid.actor.items, "terrain": now.terrain == mid.terrain, "water": now.water == mid.water}
		else:
			valid = valid and now.actor.cult.zhenyuan == mid.actor.cult.zhenyuan
	var readback: bool = session.save().ok and session.resume(ID).ok and driver.differences(now).is_empty()
	driver.record(number + "/T1", "A4/A5/A8/X", valid and readback and old_hash == FileAccess.get_sha256(account),
		{"events": reply.events, "status": now.combat.status, "identical": readback, "prices": extra, "account": old_hash})


func _outcome_event(event: Dictionary, outcome: String) -> bool:
	var p: Dictionary = event.get("payload", {})
	if event.get("source") != "A4" or event.get("id") != ENCOUNTER + ":" + outcome \
			or p.get("encounter_id") != ENCOUNTER or p.get("outcome") != outcome \
			or p.get("site") != "D4" or p.get("region_id") != "stone_forest" \
			or not p.get("used_paths") is Array or not p.get("hit_move_ids") is Array:
		return false
	if outcome == "won":
		return p.get("boss") == true and "moon" in p.used_paths and p.hit_move_ids == ["finish-shot"]
	return p.used_paths.is_empty() and p.hit_move_ids.is_empty()


func _won() -> void:
	var hp := _health()
	var start := _progress(session.state.actor.cult)
	var gold: int = session.state.actor.gold
	var xp: float = session.state.actor.xp
	var observer := Settlement.new(session)
	var shot := _fire(Vector2.LEFT, 1000, 900, "finish-shot", 1200, 2)
	var code: String = shot.code
	var results: Array = shot.events.duplicate(true)
	for i in 65:
		if code != "ok" or session.state.combat.status != "active":
			break
		var step: Dictionary = session.step()
		code = step.code
		results.append_array(step.events)
	var receipt := observer.close(session, 7, 16.8)
	var finished: Array = results.filter(func(e): return e.type == "encounter.finished")
	var win: Dictionary = driver.snapshot()
	_log("victory", win)
	var first: Dictionary = session.dispatch("A4", "finish", {"outcome": "won"}, ENCOUNTER + ":won")
	var deltas := {"repeat": driver.differences(win)}
	var cold: bool = session.save().ok and session.resume(ID).ok
	deltas.resume = driver.differences(win)
	var again: Dictionary = session.dispatch("A4", "finish", {"outcome": "won"}, ENCOUNTER + ":retry")
	deltas.retry = driver.differences(win)
	var other: Dictionary = session.dispatch("A4", "start", {"site": "D4", "region_id": "stone_forest",
		"encounter_id": ID + ":monkey:2", "provoked": true})
	deltas.new_id = driver.differences(win)
	var denied: bool = [first, again, other].all(func(r):
		return not r.ok and r.code == "already_claimed" and r.patch.is_empty() and r.events.is_empty())
	var valid: bool = code == "ok" and win.combat.status == "won" and finished.size() == 1 and _outcome_event(finished[0], "won") \
		and win.combat.resolved_ids == {ENCOUNTER: "won"} and finished[0].payload.used_paths == win.combat.used_paths \
		and finished[0].payload.hit_move_ids == win.combat.hit_move_ids \
		and win.combat.cleared_nests == {"D4:M": ENCOUNTER} and win.journal.events.has(ENCOUNTER + ":won") \
		and cold and denied and deltas.values().all(func(delta): return delta.is_empty()) \
		and before_nest.meal == Settlement.feeding(opening.actor.cult) and before_nest.meal == start.meal \
		and receipt.ok and receipt.before == start.meal and receipt.expected_paid > 0
	driver.record("G1.2-07/settlement", "A4/A5/X", valid, {"input_hp": hp, "finished": finished,
		"code": code, "receipt": receipt, "resolved": win.combat.resolved_ids, "net_gold": win.actor.gold - gold,
		"xp": win.actor.xp - xp, "replays": [first.code, again.code, other.code],
		"changed_after_replay": deltas, "no_side_effects": denied, "reload": cold,
		"before_nest": before_nest, "opening": _progress(opening.actor.cult), "after_crossing": start,
		"won": _progress(win.actor.cult), "after_replays": _progress(session.state.actor.cult),
		"cleared": win.combat.cleared_nests, "remaining": win.combat.drops})


func _ordinary(slot: String, nest: String, n: int) -> String:
	# A non-boss can still roll elite. Select on spawn type only, before
	# any shot or reward; restore the saved input before trying the next ID.
	var baseline: Dictionary = driver.snapshot()
	if not session.save().ok:
		return ""
	for attempt in 8:
		var encounter := "%s:ordinary:%d:%d" % [slot, n, attempt]
		var spawned: Dictionary = session.dispatch("A4", "start", {"encounter_id": encounter, "site": "D4",
			"region_id": "stone_forest", "boss": false, "provoked": true, "nest_id": nest, "home": point(5 + n, 4)})
		if not spawned.ok or session.state.combat.entities.size() != 1:
			print("Q_SPAWN_STOP ", encounter, " ", spawned.code)
			return ""
		var enemy: Dictionary = session.state.combat.entities[0]
		print("Q_SPAWN ", encounter, " elite=", enemy.is_elite, " hp=", enemy.hp, " home=", enemy.home)
		if not enemy.is_elite and not enemy.is_boss:
			return encounter
		if not session.resume(slot).ok or not driver.differences(baseline).is_empty():
			driver.record("G1.2-07/spawn-reload", "A5/X", false, {"id": encounter, "changes": driver.differences(baseline)})
			return ""
	return ""


func _feeding_boundary(ranked: bool) -> void:
	# Two ordinary nests on one wave: first miss, then just enough after
	# collection. A separate funded actor varies the slot count and rank.
	var slot := "q-feeding-tier" if ranked else "q-feeding"
	session.save_root = driver.prefix + slot + "/"
	if not session.create(slot, 17 if ranked else 0, driver.TEMPLATE).ok or not _cross("D3", "D4") or not walk([[5, 4]]):
		driver.unavailable("G1.2-07/" + slot, "Q", "entry")
		return
	if ranked and not session.state.actor.add_weapon(STONE, 2):
		driver.unavailable("G1.2-07/tier", "Q", "rank-three earth armor")
		return
	session.state.actor.gold = 30 if ranked else 0
	var samples := [{"label": "debt", "fee": 2, "paid": 0, "gold": [0, 1]},
		{"label": "exact", "fee": 2, "paid": 2, "gold": [1, 0]}]
	if ranked:
		samples = [{"label": "tier", "fee": 4, "paid": 4, "gold": [30, 27]}]
	var resolved := {}
	var cleared := {}
	for n in range(1, samples.size() + 1):
		var sample: Dictionary = samples[n - 1]
		var nest := "D4:q:%d" % n
		var label: String = sample.label
		var prior := Settlement.feeding(session.state.actor.cult)
		var encounter := _ordinary(slot, nest, n)
		if encounter.is_empty():
			driver.unavailable("G1.2-07/" + label, "A4/A5/X", "ordinary encounter unavailable")
			return
		var observer := Settlement.new(session)
		var reply := _fire(Vector2.RIGHT, 1000, 210, encounter + ":shot", 12000)
		var receipt := observer.close(session, 1, 2.4)
		var win: Dictionary = driver.snapshot()
		_log("feeding-" + label, win)
		var finished: Array = reply.events.filter(func(e): return e.type == "encounter.finished")
		resolved[encounter] = "won"
		cleared[nest] = encounter
		var replay := _fire(Vector2.RIGHT, 1000, 210, encounter + ":shot", 12000)
		var changed := {"shot": driver.differences(win)}
		var loaded: bool = session.save().ok and session.resume(slot).ok
		changed.resume = driver.differences(win)
		var again: Dictionary = session.dispatch("A4", "finish", {"outcome": "won"}, encounter + ":retry")
		changed.retry = driver.differences(win)
		var valid: bool = reply.ok and finished.size() == 1 and finished[0].id == encounter + ":won" \
			and finished[0].payload.get("boss") == false and win.journal.events.has(encounter + ":won") \
			and win.combat.resolved_ids == resolved and win.combat.cleared_nests == cleared and win.actor.wave == 1 \
			and receipt.ok and receipt.before == prior and receipt.after.serial == n and receipt.fee == sample.fee \
			and receipt.paid == sample.paid and receipt.gold == sample.gold \
			and replay.ok and replay.value.get("duplicate") == true and replay.events.is_empty() and replay.patch.is_empty() \
			and loaded and not again.ok and again.code == "already_claimed" and again.events.is_empty() and again.patch.is_empty() \
			and changed.values().all(func(diff): return diff.is_empty())
		driver.record("G1.2-07/" + label, "A4/A5/X", valid, {"code": reply.code, "finished": finished,
			"prior": prior, "receipt": receipt, "resolved": win.combat.resolved_ids, "cleared": win.combat.cleared_nests,
			"shot_replay": replay.value, "reload": loaded, "retry": again.code, "changed": changed})
		if not valid:
			if label == "debt":
				driver.unavailable("G1.2-07/exact", "A4/A5/X", "debt prerequisite failed")
			return


func measure(q, stage: String) -> void:
	driver = q
	if stage == "reload":
		await _reload()
		return
	if not await q.mount("setup", true):
		return
	game = q.game
	session = q.session
	_wall_pursuit()
	_feeding_boundary(false)
	_feeding_boundary(true)
	for name in ["chase", "retreat", "defeat", "rewind", "resume"]:
		if not _setup(name, name == "defeat"):
			q.unavailable("G1.3/" + name, "Q", "opening " + str(session.state.nav.pos))
			continue
		if name == "chase":
			if not _breach():
				q.unavailable("G1.2-05", "Q", "breach")
				continue
			_channel()
			if _pursuit(false):
				var saved: bool = session.save().ok
				if saved and walk([[23, 10]]):
					_pursuit(true, true)
				if saved and session.resume(ID).ok and walk([[18, 10], [18, 9], [12, 9]]):
					_pursuit(true)
				else:
					q.unavailable("G1.2-06/return", "Q", "return route " + str(session.state.nav.pos))
				if saved and session.resume(ID).ok:
					_won()
		elif _t1(name):
			if name == "resume":
				_slots_and_suspend()
			else:
				_outcome(name)
		else:
			_log(name + "-incomplete", q.snapshot())
			q.unavailable("G1.3/" + name, "Q", "T1 preparation")
