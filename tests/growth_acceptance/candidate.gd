extends RefCounted

# Loaded only by growth_q.gd -- --candidate=... . No production preload:
# check isolation before loading even the title scene.
const C = preload("res://tests/growth_acceptance/g1_cases.gd")
const Q = preload("res://tests/growth_acceptance/g1_checks.gd")
const Trips = preload("res://tests/growth_acceptance/journeys.gd")
const Faults = preload("res://tests/growth_acceptance/interruptions.gd")
const TEMPLATE := {"char_id": "character_ri_fang_yuan_proto", "weapon_id": "weapon_ri_moon_blade"}

var tree: SceneTree
var game
var session
var prefix := ""
var checks := 0
var failures := 0
var skipped := 0


func _isolated(candidate: String) -> bool:
	var directory := ProjectSettings.globalize_path("res://tests/growth_acceptance").simplify_path()
	var data := OS.get_environment("APPDATA").simplify_path()
	var actual := OS.get_user_data_dir().simplify_path()
	return DisplayServer.get_name() == "headless" and not candidate.strip_edges().is_empty() \
		and OS.get_environment("GUWORLD_Q_CANDIDATE") == candidate \
		and data.get_base_dir().get_base_dir() == directory \
		and data.get_base_dir().get_file().begins_with(".q-candidate-") \
		and data.get_file() == "APPDATA" and actual.begins_with(data + "/")


func record(id: String, owner: String, ok: bool, evidence: Dictionary) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("Q_PROBE ", JSON.stringify({"id": id, "owner": owner, "probe": "PASS" if ok else "FAIL",
		"evidence": evidence}))


func unavailable(id: String, owner: String, why: String) -> void:
	skipped += 1
	print("Q_PROBE ", JSON.stringify({"id": id, "owner": owner, "probe": "UNTESTED", "reason": why}))


func run(scene_tree: SceneTree, candidate: String) -> int:
	if not _isolated(candidate):
		printerr("Q: refused to load main scene outside a fresh candidate APPDATA")
		return 2
	tree = scene_tree
	prefix = "user://q-g1-%d/" % OS.get_process_id()
	if DirAccess.dir_exists_absolute(prefix) or DirAccess.make_dir_absolute(prefix) != OK:
		printerr("Q: cannot allocate a fresh save directory")
		return 2
	print("Q_CANDIDATE ", JSON.stringify({"id": candidate, "root": ProjectSettings.globalize_path(prefix),
		"engine": Engine.get_version_info().string, "os": OS.get_name(), "cpu": OS.get_processor_name(),
		"ram_bytes": OS.get_memory_info().get("physical"), "display": DisplayServer.get_name()}))
	_world_samples()
	_conductivity()
	if await mount("entry", true):
		_ui()
	if await mount("map-off", false):
		await _map_off()
	for route in ["high", "low", "deep"]:
		if await mount(route, true):
			var trip = Trips.new()
			await trip.run(self, route)
	if await mount("slots", true):
		_slots()
		_fast()
		_fast(17)
		_gate()
		_battle()
	await _close()
	var faults = Faults.new()
	faults.run(self)
	print("GROWTH_Q scope=candidate_headless checks=%d failures=%d skipped=%d G1=PENDING_REVIEW" % [
		checks, failures, skipped])
	return 1 if failures else (2 if skipped or checks == 0 else 0)


func _close() -> void:
	session = null
	if is_instance_valid(game):
		game.queue_free()
		game = null
		await tree.process_frame


func key(code: Key) -> void:
	for input in C.key_pair(code):
		game._input(input)


# Reload the actual scene for cold-read comparisons. Only the walk to the
# existing lobby station is shortened; growth movement is never assigned.
func mount(group: String, start: bool, setup_seed := -1) -> bool:
	await _close()
	var begin := Time.get_ticks_usec()
	var scene := load("res://app/main.tscn") as PackedScene
	if scene == null:
		unavailable(group, "X", "main.tscn missing")
		return false
	game = scene.instantiate()
	if game.get("growth") == null:
		game.free()
		game = null
		unavailable(group, "X", "growth controller unavailable")
		return false
	var root := prefix + group + "/"
	game.growth.save_root = root
	game.save_path = prefix + "brotato.v1"
	game.dungeon_save_path = prefix + "dungeon.v1"
	game.brotato.meta = game.brotato.META_PROGRESS.new(prefix + "meta.v1")
	tree.root.add_child(game)
	game.set_physics_process(false)
	game.bgm_player.enabled = false
	game.combat_audio.enabled = false
	game.transition.enabled = false
	await tree.process_frame
	key(KEY_E)
	await tree.process_frame
	if not game.hub.active:
		record(group + "/entry", "X", false, {"input": "E", "expected": "hub"})
		return false
	var station: Dictionary = game.hub.hub_sim.station_by_id("portal_dungeon")
	if not station.has("pos"):
		unavailable(group, "X", "missing portal_dungeon")
		return false
	game.hub.hub_sim.sim.player_pos = station.pos + Vector2(0, 96)
	game.hub.hub_sim.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.INF, false)
	key(KEY_F)
	await tree.process_frame
	if game.hub.modal != "portal_dungeon":
		record(group + "/entry", "X", false, {"input": "F", "modal": game.hub.modal})
		return false
	# The title's default setup seed is not the fixed fourth-band sample.
	# Select the requested new-game input before opening the roster.
	if setup_seed >= 0:
		game.brotato.setup_seed = setup_seed
	game._act("growth_open")
	if start:
		key(KEY_ENTER)
	await tree.process_frame
	session = game.growth.session
	if session == null or session.save_root != root:
		unavailable(group, "A5/X", "no session or save root injection not effective")
		return false
	var entered: bool = game.growth.active and (not start or not session.state.is_empty())
	record(group + "/entry", "X", entered, {"new": start, "focus": game.growth.focus,
		"elapsed_us": Time.get_ticks_usec() - begin, "root": root})
	return entered


func snapshot() -> Dictionary:
	var state: Dictionary = session.state
	var result := {"actor": state.actor.snapshot()}
	for block in ["meta", "nav", "terrain", "water", "combat", "journal"]:
		result[block] = state[block]
	return result.duplicate(true)


func differences(before: Dictionary) -> Array:
	var now := snapshot()
	var changed := []
	for block in before:
		if before[block] != now.get(block):
			changed.append(block)
	return changed


func _ui() -> void:
	var before := snapshot()
	key(KEY_TAB)
	var focus: String = game.growth.focus
	key(KEY_ESCAPE)
	var changed := differences(before)
	record("G1.4-04/keyboard", "A7/X", focus == "atlas" and game.growth.focus == "field" and changed.is_empty(),
		{"sequence": ["Tab", focus, "Esc", game.growth.focus], "changed": changed})
	if session.state.nav.site == "D3":
		key(KEY_F)
		var nav: Dictionary = session.state.nav
		record("G1.1-02/well", "A1/A8/X", nav.site == "D4" and nav.pos.band == 4, {"site": nav.site, "pos": nav.pos})
		_atlas_cancel(false)
	var old_revision: int = session.revision
	key(KEY_F5)
	var saved: int = session.revision
	key(KEY_ESCAPE)
	key(KEY_H)
	record("G1.3-02/save-keys", "A5/X", saved > old_revision and game.hub.active and not game.growth.active,
		{"input": "F5 Esc H", "old_revision": old_revision, "saved": saved, "hub": game.hub.active})


func _map_off() -> void:
	# A switch check only. The first-time navigation study needs a human.
	key(KEY_M)
	key(KEY_ENTER)
	if session.state.is_empty() or game.growth.focus != "field":
		record("G1.4-08/switch", "X", false, {"input": "M Enter", "focus": game.growth.focus})
		return
	var before := snapshot()
	var slot: String = before.meta.character_id
	key(KEY_TAB)
	var blocked: bool = not session.map_enabled and game.growth.focus == "field"
	var codes := {}
	for op in ["mark", "preview_fast", "fast"]:
		var args := {"site": "E3"}
		if op == "mark":
			args = {"pos": before.nav.pos, "label": "map-off"}
		elif op == "fast":
			args.confirmed = true
		var reply: Dictionary = session.dispatch("A8", op, args)
		codes[op] = reply.code
		blocked = blocked and not reply.ok and reply.patch.is_empty() and reply.events.is_empty()
	var changed := differences(before)
	record("G1.4-08/switch", "A7/A8/X", blocked and changed.is_empty(),
		{"slot": slot, "focus": game.growth.focus, "codes": codes, "changed": changed})
	if not blocked:
		return
	key(KEY_F5)
	if not await mount("map-off", false):
		unavailable("G1.4-08/reset", "X", "could not reopen roster")
		return
	game._act("growth_resume:" + slot)
	var reopened: bool = game.growth.focus == "field" and not session.state.is_empty()
	if reopened:
		key(KEY_TAB)
	record("G1.4-08/reset", "A5/A7/X", reopened and session.map_enabled and game.growth.focus == "atlas"
		and differences(before).is_empty(), {"slot": slot, "map_enabled": session.map_enabled,
			"focus": game.growth.focus})


func _atlas_press(action: String, touch: bool) -> bool:
	for hit in game.growth.atlas_model.get("hits", []):
		if hit.action == action and hit.enabled:
			var point: Vector2 = hit.rect.get_center()
			if touch:
				for event in C.touch_pair(point):
					game._input(event)
			for event in C.mouse_pair(point, MOUSE_BUTTON_LEFT):
				if touch:
					event.device = InputEvent.DEVICE_ID_EMULATION
				game._input(event)
			return true
	return false


func _atlas_cancel(in_battle: bool) -> void:
	for touch in [false, true]:
		var before := snapshot()
		key(KEY_TAB)
		var atlas: Dictionary = game.growth.atlas_model
		var cells: Dictionary = atlas.get("cells", {})
		var camps: Array = atlas.get("camps", [])
		var hidden := not cells.has("ferry4:57:12") and not cells.has("ferry4:55:4")
		var correct: bool = game.growth.focus == "atlas" and atlas.get("band") == before.nav.pos.band \
			and camps.size() == 3 and C.CAMPS.all(func(id): return id in camps)
		record("G1.4-02/model", "A7/X", correct and hidden, {"band": atlas.get("band"), "camps": camps,
			"hidden_F_S": hidden, "battle": in_battle})
		var opened := _atlas_press("site:E3", touch) and _atlas_press("preview_fast", touch)
		var preview: Dictionary = game.growth.atlas_model.get("preview", {}).duplicate(true)
		var canceled: bool = _atlas_press("cancel", touch) and game.growth.focus == "atlas" \
			and game.growth.atlas_model.get("preview", {}).is_empty()
		key(KEY_ESCAPE)
		var changed := differences(before)
		record("G1.4-04/cancel", "A4/A7/A8/X", opened and canceled and game.growth.focus == "field"
			and preview.get("site") == "E3" and preview.get("requires_confirmation") == in_battle
			and (not in_battle or not preview.get("losses", []).is_empty()) and changed.is_empty(),
			{"synthetic_touch": touch, "battle": in_battle, "preview": preview, "changed": changed})
		if game.growth.focus != "field":
			return


func _world_samples() -> void:
	var port = load("res://rules/growth/world/port.gd")
	if port == null:
		unavailable("G1.1-01", "A1", "world port missing")
		return
	var zero := {}
	for seed_value in C.SEEDS:
		var args := {"seed": seed_value, "generator_version": 1, "profile": "slice"}
		var a: Dictionary = port.resolve("build", {}, args.duplicate(true))
		var b: Dictionary = port.resolve("build", {}, args.duplicate(true))
		var world: Dictionary = a.patch.get("world", {})
		var issue := Q.slice_error(world, seed_value)
		if seed_value == 0:
			zero = world.get("layouts", {}).duplicate(true)
		var identical: bool = a.ok and b.ok and world == b.patch.get("world")
		var varied: bool = seed_value != 17 or world.get("layouts") != zero
		record("G1.1-01/rebuild", "A1", identical and varied and issue.is_empty(),
			{"seed": seed_value, "same": identical, "issue": issue, "variation_check": varied})
	var reject: Dictionary = port.resolve("build", {}, {"seed": 0, "generator_version": 999, "profile": "slice"})
	record("G1.1-02/version", "A1", not reject.ok and reject.patch.is_empty() and reject.events.is_empty(),
		{"version": 999, "code": reject.code})


# A3's actual port with a deliberately controlled one-cell-wide wet strip.
# Damage to a real enemy is a separate A4 observation.
func _conductivity() -> void:
	var port = load("res://rules/growth/water/port.gd")
	if port == null:
		unavailable("G1.2-04", "A3", "water port missing")
		return
	var water := {"gate": "west", "levels": {}, "reservoirs": {"main": 17.0}, "ice": {},
		"charge": {}, "lift_ready": false}
	for x in range(23, 40):
		water.levels["ferry4:%d:10" % x] = 1.0
	var gap := "ferry4:%d:%d" % [C.ICE.x, C.ICE.y]
	for phase in ["open", "ice", "melt", "dry"]:
		if phase == "ice":
			var freeze: Dictionary = port.resolve("freeze", {"water": water}, {
				"cells": [C.cell(C.ICE)], "ticks": 2, "command_id": "q:freeze", "character_id": "hero"})
			if not freeze.ok:
				record("G1.2-04/freeze", "A3", false, {"code": freeze.code})
				return
			water = freeze.patch.water
		elif phase == "melt":
			for tick in [1, 2]:
				var step: Dictionary = port.resolve("step", {"water": water}, {
					"ticks": 1, "command_id": "q:melt:%d" % tick, "character_id": "hero"})
				if not step.ok:
					record("G1.2-04/melt", "A3", false, {"code": step.code})
					return
				water = step.patch.water
				var events: Array = step.events.map(func(e): return e.type)
				record("G1.2-03/melt", "A3", water.ice.has(gap) == (tick == 1)
					and ("water.warning" in events if tick == 1 else "water.changed" in events),
					{"tick": tick, "events": events, "ice": water.ice})
		elif phase == "dry":
			water = water.duplicate(true)
			water.levels.erase(gap)
		var args := C.shock_input().merged({"command_id": "q:shock:" + phase, "character_id": "hero"})
		var hit: Dictionary = port.resolve("shock", {"water": water}, args)
		var expected: Array = C.CONNECTED if phase in ["open", "melt"] else C.ISOLATED
		record("G1.2-04/" + phase, "A3", hit.ok and Q.hits_match(hit.events, expected)
			and hit.patch.get("water", {}).get("reservoirs") == {"main": 17.0},
			{"code": hit.code, "events": hit.events, "expected": expected})
		if hit.ok:
			water = hit.patch.water


func _slots() -> void:
	var saved := {}
	for pair in [["demo-a", 0], ["demo-b", 17], ["twin", 0]]:
		var id: String = pair[0]
		var created: Dictionary = session.create(id, pair[1], TEMPLATE.duplicate())
		if not created.ok:
			record("G1.3-01/create", "A5/X", false, {"id": id, "code": created.code})
			return
		var issue := Q.slice_error(session.state.world, pair[1])
		record("G1.1-01/slice", "A1", issue.is_empty(), {"slot": id, "seed": pair[1], "issue": issue})
		if id == "demo-a":
			var moved: Dictionary = session.dispatch("A3", "set_gate", {"mode": "down"})
			var mark: Dictionary = session.dispatch("A8", "mark", {"pos": session.state.nav.pos, "label": "Q-a"})
			if not moved.ok or not mark.ok or not session.save().ok:
				record("G1.3-01/setup", "A3/A5/A8/X", false, {"gate": moved.code, "mark": mark.code})
				return
		saved[id] = snapshot()
	for id in ["demo-a", "demo-b", "twin", "demo-a", "demo-b"]:
		var readback: Dictionary = session.resume(id)
		var changed := differences(saved[id]) if readback.ok else ["load rejected"]
		record("G1.3-01/switch", "A5/X", readback.ok and changed.is_empty(),
			{"id": id, "code": readback.code, "changed": changed})


func _fast(seed_value := 0) -> void:
	if not session.create("q-travel-%d" % seed_value, seed_value, TEMPLATE.duplicate()).ok:
		unavailable("G1.4-06", "A8/X", "travel setup")
		return
	var targets := ["D4", "E3", "D4", "D3", "E3", "D3"]
	for i in 100:
		targets.append_array(["E3", "D3"])
	var start := snapshot()
	for i in targets.size():
		var from: String = session.state.nav.site
		var reply: Dictionary = session.dispatch("A8", "fast", {"site": targets[i], "confirmed": true})
		var s: Dictionary = session.state
		var arrivals: Array = reply.events.filter(func(e): return e.type == "nav.arrived")
		if not reply.ok or s.nav.site != targets[i] or arrivals.size() != 1 \
				or arrivals[0].payload.get("via") != "fast" or arrivals[0].payload.get("from") != from \
				or arrivals[0].payload.get("to") != targets[i] or s.actor.snapshot() != start.actor \
				or s.journal.hp != start.journal.hp or s.journal.cooldowns != start.journal.cooldowns \
				or s.water != start.water or s.meta.tick != start.meta.tick:
			record("G1.4-06/travel", "A8/X", false, {"step": i + 1, "from": from, "to": targets[i],
				"code": reply.code, "arrivals": arrivals, "changed": differences(start)})
			return
	record("G1.4-06/travel", "A8/X", true, {"seed": seed_value, "directions": targets.slice(0, 6),
		"round_trips": 100, "same_actor": true, "hp": start.journal.hp,
		"cooldowns": start.journal.cooldowns, "gate": start.water.gate, "stock": start.water.reservoirs})
	for site in ["E4", "S", "F", "M", "F3"]:
		var before := snapshot()
		var reject: Dictionary = session.dispatch("A8", "fast", {"site": site, "confirmed": true})
		record("G1.4-06/reject", "A8/X", not reject.ok and reject.patch.is_empty() and reject.events.is_empty()
			and differences(before).is_empty(), {"seed": seed_value, "target": site, "code": reject.code})


func _stock() -> Array:
	var stock := []
	for value in session.state.water.reservoirs.values():
		if not (value is float or value is int) or value < 0 or not is_finite(value) or value != int(value):
			return []
		stock.append(int(value))
	return stock


func _gate() -> void:
	if not session.create("q-gate", 0, TEMPLATE.duplicate()).ok:
		unavailable("G1.2-01", "A3/X", "gate setup")
		return
	var rows := [{"gate": session.state.water.gate, "stock": _stock(), "in": 0, "out": 0}]
	for i in range(1, 201):
		var mode := "down" if i % 2 else "west"
		var result: Dictionary = session.dispatch("A3", "set_gate", {"mode": mode})
		var ledger: Dictionary = result.value.get("ledger", {})
		var types: Array = result.events.map(func(e): return e.type)
		var stock := _stock()
		if not result.ok or stock.is_empty() or ledger.get("in") != 0 or ledger.get("out") != 0 \
				or ledger.get("before") != rows.back().stock.reduce(func(a, b): return a + b, 0) \
				or ledger.get("after") != stock.reduce(func(a, b): return a + b, 0) \
				or types.find("water.warning") < 0 or types.find("water.changed") <= types.find("water.warning"):
			record("G1.2-01/gate", "A3/X", false, {"switch": i, "code": result.code, "ledger": ledger,
				"stock": stock, "events": types})
			return
		rows.append({"gate": session.state.water.gate, "stock": stock, "in": 0, "out": 0})
		if i in [1, 2]:
			var before := snapshot()
			var ok: bool = session.save().ok and session.resume("q-gate").ok
			var changed := differences(before)
			record("G1.2-01/reload", "A3/A5/X", ok and changed.is_empty(), {"mode": mode, "changed": changed})
		if i in [100, 200]:
			var issue := Q.gate_error(rows, i, true)
			record("G1.2-01/gate", "A3/X", issue.is_empty(), {"switches": i, "issue": issue, "stock": stock})
	print("Q_WATER ", JSON.stringify(rows))


func _battle() -> void:
	if not session.create("q-fight", 0, TEMPLATE.duplicate()).ok:
		unavailable("G1.3-02", "A4/X", "battle setup")
		return
	var trip = Trips.new()
	if not trip.enter_nest(self):
		record("G1.3-02/encounter", "A4/A8/X", false, {"issue": trip.issue})
		return
	var start := snapshot()
	var changed: Dictionary = session.dispatch("A3", "set_gate", {"mode": "down"})
	var live := snapshot()
	var ok: bool = changed.ok and session.save().ok and session.resume("q-fight").ok
	var diff := differences(live)
	record("G1.3-02/encounter", "A4/A5/X", ok and diff.is_empty(), {"id": live.combat.encounter_id,
		"enemies": live.combat.entities.size(), "projectiles": live.combat.projectiles.size(), "changed": diff})
	if not ok:
		return
	_atlas_cancel(true)
	var preview: Dictionary = session.dispatch("A8", "preview_fast", {"site": "E3"})
	var cancel: Dictionary = session.dispatch("A8", "fast", {"site": "E3", "confirmed": false})
	record("G1.4-04/preview", "A4/A8/X", preview.ok and preview.value.get("requires_confirmation") == true
		and not preview.value.get("losses", []).is_empty() and not cancel.ok and differences(live).is_empty(),
		{"preview": preview.value, "decline": cancel.code})
	var retreat: Dictionary = session.dispatch("A8", "fast", {"site": "E3", "confirmed": true})
	var s: Dictionary = session.state
	var types: Array = retreat.events.map(func(e): return e.type)
	record("G1.3-03/retreat", "A4/A8/X", retreat.ok and s.nav.site == "E3" and s.combat.status == "retreat"
		and s.water == live.water and s.actor.snapshot() == live.actor and types.count("encounter.finished") == 1
		and types.count("nav.arrived") == 1 and types.find("encounter.finished") < types.find("nav.arrived"),
		{"code": retreat.code, "events": types, "gate": s.water.gate})
	if start.combat.checkpoint.is_empty() or start.journal.opener.is_empty():
		unavailable("G1.3-05", "A4/X", "no opening checkpoint")
		return
	if not session.resume("q-fight").ok:
		record("G1.3-05/reopen", "A4/A5/X", false, {"id": "q-fight"})
		return
	var args := {"checkpoint_id": start.combat.checkpoint.checkpoint_id}
	var rewind := _lethal_hits("G1.3-05")
	if rewind.is_empty():
		unavailable("G1.3-04/second-death", "A4/X", "first rewind not reached")
		return
	var restored := snapshot()
	var price: float = start.actor.cult.zuida_zhenyuan * 0.2
	var expected := maxf(0.0, start.actor.cult.zhenyuan - price)
	var repeated: Dictionary = session.dispatch("A4", "rewind", args)
	var rewound: bool = rewind.ok and restored.combat.get("rewound") == true \
		and rewind.events.any(func(e): return e.type == "actor.request" and e.payload.op == "cicada_rewind") \
		and not rewind.events.any(func(e): return e.type == "encounter.finished")
	record("G1.3-05/rewind", "A4/X", rewound and not repeated.ok and differences(restored).is_empty()
		and restored.water == start.water and restored.terrain == start.terrain and restored.nav == start.nav
		and restored.combat.entities == start.combat.entities and restored.combat.drops == start.combat.drops
		and restored.journal.hp == start.journal.hp and restored.journal.motion == start.journal.motion
		and restored.actor.cicada_uses == start.actor.cicada_uses + 1
		and is_equal_approx(restored.actor.cult.zhenyuan, expected),
		{"code": rewind.code, "repeat": repeated.code, "gate": restored.water.gate,
			"expected_essence": expected, "actual_essence": restored.actor.cult.zhenyuan})
	if not rewound:
		return
	# The same encounter can only rewind once, even if a lifetime use remains.
	var gate: Dictionary = session.dispatch("A3", "set_gate", {"mode": "down"})
	var defeat := _lethal_hits("G1.3-04")
	if defeat.is_empty():
		return
	s = session.state
	record("G1.3-04/second-death", "A4/A8/X", gate.ok and defeat.ok and s.combat.status == "defeat"
		and s.nav.site == start.nav.last_camp and s.water.gate == "down"
		and s.actor.cicada_uses == restored.actor.cicada_uses
		and defeat.events.any(func(e): return e.type == "nav.arrived" and e.payload.via == "defeat"),
		{"code": defeat.code, "status": s.combat.status, "camp": s.nav.site, "gate": s.water.gate})


func _vitals() -> Dictionary:
	var s: Dictionary = session.state
	return {"tick": s.meta.tick, "hp": s.journal.hp, "invuln": s.journal.motion.get("invuln_timer", 0.0),
		"status": s.combat.status, "rewound": s.combat.get("rewound", false), "enemies": s.combat.entities.size()}


func _shock(command: String) -> Dictionary:
	return session.dispatch("A4", "hit", {"entity_ids": [session.state.meta.character_id], "kind": "shock"}, command)


func _lethal_hits(id: String, empty_on_hit := false) -> Dictionary:
	# Advance actual simulation ticks. An enemy attack can restart immunity,
	# win the race to the lethal hit or end the encounter during any step.
	var last_shock := -1
	var checked_immunity := false
	var shocks := 0
	var steps := 0
	var encounter: String = session.state.combat.encounter_id
	# Bound the test driver, not game performance. Exhaustion is inconclusive.
	while steps < 60 * 180:
		var before := _vitals()
		var wait_for_next: bool = before.invuln > 0.0 or before.tick == last_shock
		var source := "session.step" if wait_for_next else "A4.hit"
		var reply: Dictionary
		if wait_for_next:
			reply = session.step()
			steps += 1
		else:
			last_shock = before.tick
			shocks += 1
			# Natural recovery continues while waiting out hit immunity. Exercise
			# the zero-essence boundary on the actual final hit too.
			if empty_on_hit:
				var actor = session.state.actor
				var total: float = actor.CULT_V2.get_equivalent_essence(actor.cult)
				if total > 0.0:
					actor.CULT_V2.spend_essence_pools(actor.cult, total, true)
				before.essence = actor.CULT_V2.get_equivalent_essence(actor.cult)
				before.gold = actor.gold
				if not is_zero_approx(before.essence) or actor.cult.auto_stone:
					unavailable(id + "/zero", "Q", str(before))
					return {}
			reply = _shock("q:%s:%d" % [id, shocks])
		var after := _vitals()
		var ended: bool = not reply.ok or after.status != "active" or after.rewound != before.rewound \
			or reply.events.any(func(e):
				return e.type == "encounter.finished" or (e.type == "actor.request" and e.payload.op == "cicada_rewind"))
		if ended or not wait_for_next or after.hp != before.hp or after.invuln > before.invuln \
				or after.enemies != before.enemies:
			print("Q_DAMAGE ", JSON.stringify({"case": id, "encounter": encounter, "source": source,
				"shocks": shocks, "steps": steps, "before": before, "after": after, "code": reply.code,
				"events": reply.events.map(func(e): return e.type)}))
		if ended:
			if not checked_immunity:
				unavailable(id + "/same-frame", "A4/X", "no nonlethal shock with active immunity")
			if reply.ok and after.status == "won":
				unavailable(id + "/lethal", "A4/X", "victory before lethal damage at tick %d" % after.tick)
				return {}
			return reply
		if after.tick != before.tick + (1 if wait_for_next else 0):
			record(id + "/tick", "X", false, {"source": source, "before": before, "after": after})
			return {}
		if wait_for_next:
			continue
		if not checked_immunity and after.invuln > 0.0 and after.hp < before.hp:
			# A different command ID excludes duplicate-command filtering.
			checked_immunity = true
			var second := _shock("q:%s:protected" % id)
			var protected := _vitals()
			var stable: bool = second.ok and protected == after
			record(id + "/same-frame", "A4/X", stable,
				{"after_hit": after, "same_tick_second": protected, "code": second.code})
			if not stable:
				return {}
	unavailable(id + "/lethal", "A4/X", "test bound reached: %d steps, %d shocks, %s" % [steps, shocks, _vitals()])
	return {}
