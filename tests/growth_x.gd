extends SceneTree

const Session = preload("res://rules/growth/integration/session.gd")
const Ports = preload("res://rules/growth/integration/ports.gd")
const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Frame = preload("res://app/growth/integration/frame.gd")
const Main = preload("res://app/main.tscn")
const HERO := "character_ri_fang_yuan_proto"
const TEMPLATE := {"char_id": HERO, "weapon_id": "weapon_ri_moon_blade", "generator_version": 1}

var checks := 0
var failures := 0
var defs := Catalog.new()
var test_root := "user://growth-x-%d-%d/" % [OS.get_process_id(), Time.get_ticks_usec()]
var capture := "--capture" in OS.get_cmdline_user_args()
var desk


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


# Deliberately hostile ports exercise rejection and rollback paths that are not
# permitted results of the real A packages. Never injected into a game scene.
class Fixture:
	var fail_landing := true
	var bad_query := false
	var loop := false
	var root := ""
	var saw_context := false

	func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
		var reply := Ports.result()
		match op:
			"recover", "list":
				root = args.root
			"dig":
				saw_context = state.is_read_only() and state.meta.is_read_only() and state.world.is_read_only() \
						and args.command_id != "" and args.character_id == "demo-a" and not args.services.has("A4.finish")
				var contact: Dictionary = args.services["A2.query"].call({})
				if not contact.ok:
					return contact
				reply.patch.terrain = {"revision": state.terrain.revision + 1}
				var event := {"id": args.command_id + ":0", "source": "A2", "type": "terrain.changed",
						"payload": {"revision": reply.patch.terrain.revision, "cells": []}}
				reply.events = [event, event]
			"query":
				if bad_query:
					reply.patch.terrain = {}
			"bridge":
				reply.patch.nav = {"site": "forged"}
			"reflow":
				reply.patch.water = {"revision": state.terrain.revision, "count": state.water.count + 1}
				if loop:
					reply.events.append({"id": args.command_id + ":0", "source": "A3", "type": "terrain.request",
							"payload": {"op": "dig", "args": {}}})
			"preview_fast":
				reply.value = {"site": args.site, "requires_confirmation": state.combat.status == "active", "losses": ["挑战"]}
			"finish":
				reply.patch.combat = {"status": "retreat"}
				reply.events = [{"id": "enc1:retreat", "type": "encounter.finished", "source": "A4",
						"payload": {"encounter_id": "enc1", "outcome": "retreat"}}]
			"fast":
				if fail_landing or state.combat.status != "retreat":
					return Ports.result("blocked")
				reply.patch.nav = {"site": args.site}
				reply.events = [{"id": "trip:1", "source": "A8", "type": "nav.arrived",
						"payload": {"from": state.nav.site, "to": args.site, "via": "fast"}}]
			_:
				return Ports.result("unsupported")
		return reply


func _contract() -> void:
	var session := Session.new(null, "user://growth-x-%d/" % OS.get_process_id())
	check(not session.dispatch("A1", "build").ok, "cannot play without a character")
	check(not session.list_characters().ok, "missing save port is closed")
	var fixture := Fixture.new()
	for id in Ports.PATHS:
		session.ports.modules[id] = fixture
	check(session.list_characters().ok and fixture.root == session.save_root, "root injected for recovery and listing")
	session.state = {
		"meta": {"character_id": "demo-a"}, "world": {}, "terrain": {"revision": 3, "old": true},
		"water": {"count": 0}, "nav": {"site": "D4"}, "combat": {"status": "active"},
		"journal": {"commands": {}, "events": {}, "serial": 0, "opener": {"id": "enc1"}},
	}
	Ports.freeze(session.state)
	var before := session.state.duplicate(true)
	var fast := {"site": "E3"}
	var preview := session.dispatch("A8", "preview_fast", fast)
	check(preview.ok and preview.value.requires_confirmation and session.state == before, "preview is read-only")
	check(not session.dispatch("A8", "fast", fast).ok and session.state == before, "cannot silently retreat")
	fast.confirmed = true
	check(not session.dispatch("A8", "fast", fast, "trip").ok and session.state == before, "landing failure rolls back retreat and journal")
	fixture.fail_landing = false
	var travel := session.dispatch("A8", "fast", fast, "trip")
	check(travel.ok and session.state.nav.site == "E3" and session.state.combat.status == "retreat", "retry commits both blocks")
	check(travel.events.size() == 2 and travel.events[0].type == "encounter.finished" and travel.events[1].type == "nav.arrived",
			"retreat precedes arrival")
	check(session.dispatch("A8", "fast", fast, "trip").events.is_empty(), "duplicate has no events")
	check(not fast.has("services") and not fast.has("character_id"), "caller-owned intent stays clean")
	before = session.state.duplicate(true)
	check(not session.dispatch("A2", "dig", {"character_id": "demo-b"}).ok, "wrong character")
	check(not session.dispatch("A2", "bridge").ok, "cannot replace another owner's key")
	fixture.bad_query = true
	check(not session.dispatch("A2", "dig").ok and session.state == before, "reject a service query with a patch")
	fixture.bad_query = false
	fixture.loop = true
	check(not session.dispatch("A2", "dig").ok and session.state == before, "cyclic events have a finite budget and roll back")
	fixture.loop = false
	check(session.dispatch("A2", "dig", {"tool": "crush"}).code == "unsupported" and session.state == before,
			"an explicit restricted tool cannot default to basic")
	var request := {"services": {"A4.finish": true}}
	var dug := session.dispatch("A2", "dig", request, "dig:1")
	check(dug.ok and fixture.saw_context, "state, services and identity are controlled by X")
	check(not request.has("tool"), "basic tool default leaves the caller's request unchanged")
	check(session.state.terrain == {"revision": 4}, "replace entire keys without merging")
	check(session.state.water == {"revision": 4, "count": 1} and dug.events.size() == 1, "reflow sees new terrain, repeated event only once")
	check(session.dispatch("A2", "dig", {}, "dig:1").patch.is_empty() and session.state.terrain.revision == 4, "replay has no write")


func _ok(reply: Dictionary, label: String) -> bool:
	check(reply.ok, "%s: %s %s" % [label, reply.code, "" if reply.ok else str(reply.value)])
	return reply.ok


func _storage() -> void:
	var a := Session.new(defs, test_root)
	if not _ok(a.create("demo-a", 0, TEMPLATE), "create A"):
		return
	check(a.state.nav.seen.has_all(["D3", "surface3:5:3"]) and a.state.water.levels.has("ferry4:37:4"), "real placement and water")
	var public := Frame.build(a.state, Vector2(1280, 800), "atlas")
	check(public.terrain_view.layouts.keys() == ["surface3"] and public.water_view.cells.is_empty() \
			and public.sites.size() == 3 and public.links.is_empty(), "only known terrain, no hidden ferry or paths")
	check(not a.create("demo-a", 17, TEMPLATE).ok and a.state.meta.seed == 0, "duplicate create preserves A")
	if not _ok(a.dispatch("A8", "cross", {"exit_id": "well_up_surface"}), "descend real well"):
		return
	check(a.state.nav.last_camp == "D4" and a.state.nav.pos == {"band": 4, "x": 352.0, "y": 224.0}, "real coordinates")
	var west: Dictionary = a.state.water
	var surface: Dictionary = Frame.build(a.state, Vector2(1280, 800), "field").water_view
	check(a.state.terrain.edits.is_empty() and surface.wheel and not surface.tracks and not surface.cells.has("E6"),
			"unbroken wall: west canal drives the D4 wheel without rendering downstream sites")
	_ok(a.dispatch("A3", "set_gate", {"mode": "down"}, "gate:1"), "water change")
	surface = Frame.build(a.state, Vector2(1280, 800), "field").water_view
	check(surface.tracks and not surface.wheel, "downstream diversion reveals D4 tracks")
	var map_water: Dictionary = Frame.build(a.state, Vector2(1280, 800), "atlas").water_view
	check(map_water.gate.is_empty() and not map_water.has("wheel") and not map_water.has("tracks") \
			and not map_water.has("flow") and not map_water.cells.has("E6"), "unseen gate and downstream state stay off the map")
	a.state.actor.gold = 99
	var rng: int = a.state.actor.rng.state
	if not _ok(a.save(), "save A"):
		return
	var b := Session.new(defs, test_root)
	if not _ok(b.create("demo-b", 17, TEMPLATE), "create B"):
		return
	check(b.state.actor.gold != 99 and b.state.water.gate == "west" and b.state.nav.site == "D3", "same template isolated")
	var listing := b.list_characters()
	check(listing.ok and listing.value.characters.size() == 2 and listing.value.characters[1].seed == 17, "slot list keeps nonzero seed")
	if not _ok(b.resume("demo-a"), "resume A"):
		return
	check(b.state.actor.game_mode == "growth" and b.state.actor.gold == 99 and b.state.actor.rng.state == rng \
			and b.state.world == a.state.world and b.state.nav == a.state.nav and b.state.water == a.state.water, "complete restore and world rebuild")
	var down: Dictionary = b.state.water
	check(down.has("flow") and west.has("flow") and down.flow.route == ["E4", "E5", "D5", "D6", "E6"] \
			and down.flow.pressure > west.flow.pressure and down.levels.E5 > west.levels.E5 \
			and down.reservoirs == west.reservoirs and down.lift_ready and not west.lift_ready,
			"reopen retains downstream order and pressure without adding water")
	check(b.dispatch("A3", "set_gate", {"mode": "west"}, "gate:1").value.get("duplicate") and b.state.water.gate == "down", "command ids persist")
	_ok(a.save(), "save A another revision")
	check(b.save().code == "stale" and b.revision == 1, "stale write rejected")
	check(not b.resume("no-such-role").ok and b.state.meta.character_id == "demo-a" and b.revision == 1, "failed load leaves live character")
	_ok(b.resume("demo-b"), "restore B")
	check(b.state.meta.seed == 17 and b.state.world.seed == 17 and b.state.nav.site == "D3", "nonzero world restored independently")


# Interrupt after moving the old file aside or after installing the receipt
# but before cleanup. Exercise the slot picker and Continue with a real RunState.
func _interrupted_resume() -> void:
	var stops := {4: "characters/traveler", 7: "account", 10: "transactions/travel-cost", 11: "transactions/travel-cost"}
	for step in stops:
		var target: String = stops[step]
		var folder := test_root + "recover-%d/" % step
		var path := folder + target + ".v1"
		var stop_at := path if step == 11 else path + ".previous"
		var s := Session.new(defs, folder)
		if not _ok(s.create("traveler", 17, TEMPLATE), "create for recovery " + target) \
				or not _ok(s.dispatch("A8", "cross", {"exit_id": "well_up_surface"}), "descend before interruption"):
			return
		s.state.actor.gold -= 3
		var request := {"tx_id": "travel-cost", "expected_revision": s.revision,
				"changes": {"character": {"snapshot": s._character(s.state)}, "account": {"marker": target}}}
		var disk := {"stopped": false}
		var write := func(path: String, bytes: PackedByteArray) -> bool:
			if disk.stopped:
				return false
			var handle := FileAccess.open(path, FileAccess.WRITE)
			if handle == null:
				return false
			handle.store_buffer(bytes)
			handle.flush()
			var complete := handle.get_error() == OK and handle.get_position() == bytes.size()
			handle.close()
			return complete
		var rename := func(src: String, dst: String) -> bool:
			if disk.stopped or DirAccess.rename_absolute(src, dst) != OK:
				return false
			# The first rename to the receipt path writes the prepared intent.
			disk.stopped = dst == stop_at and FileAccess.file_exists(path + ".previous")
			return true
		var remove := func(path: String) -> bool:
			return not disk.stopped and DirAccess.remove_absolute(path) == OK
		var io := {"write": write, "rename": rename, "remove": remove}
		var reply := s._storage("commit", "traveler", request.merged({"io": io}))
		check(disk.stopped and reply.code == ("ok" if step == 11 else "io_error") \
				and FileAccess.file_exists(path) == (step == 11) and FileAccess.file_exists(path + ".previous") \
				and FileAccess.file_exists(path + ".tmp") == (step != 11), "interruption at step %d" % step)
		var fresh := Session.new(defs, folder)
		var slots := fresh.list_characters()
		var loaded := fresh.resume("traveler")
		if not _ok(slots, "recover before listing " + target) or not _ok(loaded, "resume after interruption " + target):
			continue
		check(slots.value.characters.size() == 1 and slots.value.characters[0].revision == fresh.revision \
				and fresh.revision == s.revision + 1 and fresh.state.nav == s.state.nav \
				and fresh.state.actor.snapshot() == s.state.actor.snapshot() and loaded.value.account.get("marker") == target,
				"recovered slot, traveler and account agree for " + target)
		var replay := fresh._storage("commit", "traveler", request)
		check(replay.ok and replay.value.revision == fresh.revision and fresh.resume("traveler").value == loaded.value,
				"reopen and replay cannot charge twice for " + target)
		fresh.state.actor.gold += 1
		var gold: int = fresh.state.actor.gold
		check(fresh.save().ok and fresh.resume("traveler").ok and fresh.state.actor.gold == gold \
				and fresh.revision == s.revision + 2, "an old receipt cannot block the next save for " + target)
		var late := fresh._storage("commit", "traveler", request)
		check(late.ok and late.value == replay.value and fresh.resume("traveler").ok \
				and fresh.revision == s.revision + 2 and fresh.state.actor.gold == gold,
				"replay after a later save preserves the new revision at step %d" % step)


func _go(s, x: int, y: int) -> bool:
	var to := {"band": s.state.nav.pos.band, "x": (x + 0.5) * 64.0, "y": (y + 0.5) * 64.0}
	var moved: Dictionary = s.dispatch("A8", "move", {"to": to, "radius": Session.BODY_RADIUS})
	var reached: bool = moved.ok and s.state.nav.pos == to
	check(reached, "move %s to %d,%d: %s" % [s.state.nav.site, x, y, str(moved.value)])
	return reached


func _travel() -> void:
	var s := Session.new(defs, test_root)
	s.map_enabled = false
	if not _ok(s.create("foot", 0, TEMPLATE), "walk-only hero"):
		return
	var before: Dictionary = s.state
	check(s.dispatch("A8", "preview_fast", {"site": "E3"}).code == "blocked" \
			and s.dispatch("A8", "fast", {"site": "E3", "confirmed": true}).code == "blocked" \
			and s.state == before, "walking mode disables preview and travel")
	_ok(s.dispatch("A8", "cross", {"exit_id": "well_up_surface"}), "walk-only well")
	_go(s, 5, 4)
	_go(s, 26, 4)
	var start: Dictionary = s.state.nav.pos
	_ok(s.step(Vector2.RIGHT, {}, true), "dash into closed wall")
	var motion: Dictionary = s.state.journal.motion
	check(s.state.nav.pos.x > start.x and motion.dash_timer > 0 and motion.stamina == 65.0, "same dash cost as combat")
	if not _ok(s.save(), "save during dash") or not _ok(s.resume("foot"), "restore dash"):
		return
	check(motion == s.state.journal.motion, "stamina and in-progress dash persist")
	for i in 12:
		var tick := s.step(Vector2.RIGHT, {}, true)
		if not tick.ok:
			_ok(tick, "sweep against rock")
			return
	check(s.state.nav.pos.x <= 27 * 64 - Session.BODY_RADIUS + 0.01 and s.state.journal.motion.stamina == 65.0 \
			and s.state.terrain.revision == 0, "dash neither clips nor opens rock, cooldown respected")
	_ok(s.save(), "save at wall")
	_ok(s.resume("foot"), "standing at wall is a valid save")
	_ok(s.step(Vector2(1, -1)), "glancing contact")
	check(s.state.nav.pos.y < start.y and s.state.nav.pos.x <= 27 * 64 - Session.BODY_RADIUS + 0.01, "slide along face")
	_ok(s.dispatch("A2", "dig", {"cells": [{"layout": "ferry4", "x": 27, "y": 4}]}), "basic attack at face")
	for i in 16:
		var tick := s.step(Vector2.RIGHT)
		if not tick.ok:
			_ok(tick, "walk through breach")
			return
	check(s.state.nav.pos.x > 27 * 64 and s.state.nav.seen.has("ferry4:27:4"), "sweep and seen use the same breach")
	var view := Frame.build(s.state, Vector2(1280, 800), "atlas")
	check(view.terrain_view.edits.size() == 1 and view.terrain_view.edits.has("ferry4:27:4"), "known breach on atlas")
	s.map_enabled = true
	var after: Dictionary = s.state.journal.motion
	_ok(s.dispatch("A8", "fast", {"site": "E3"}), "travel after dash")
	check(after == s.state.journal.motion, "camp travel preserves stamina and timers")


func _legacy_water(s: Session) -> void:
	# The first A saves contained cell depths but no named downstream route.
	# Both snapshots in a live encounter must retain their own gate and grid.
	var old := s._character(s.state).duplicate(true)
	var current: Dictionary = s.state.water
	var opening: Dictionary = s.state.journal.opener.water
	for water in [old.water, old.journal.opener.water]:
		water.erase("flow")
		for key in water.levels.keys():
			if not key.contains(":"):
				water.levels.erase(key)
	var put := s._storage("save", "battle", {"snapshot": old, "expected_revision": s.revision})
	if not _ok(put, "store legacy water snapshots") or not _ok(s.resume("battle"), "open legacy water snapshots"):
		return
	check(s.state.water == current and s.state.journal.opener.water == opening,
			"restore named flow without changing current or opening cell depths")
	var disk := s._storage("load", "battle")
	check(disk.ok and disk.value.revision == s.revision and not disk.value.character.water.has("flow") \
			and not disk.value.character.journal.opener.water.has("flow"), "opening a legacy save does not migrate it on disk")
	# A missing summary is recoverable, but a missing grid is not. Try each
	# damaged copy in a separate root, while another character is selected.
	for fault in ["current-grid", "opening-grid", "current-flow", "opening-flow"]:
		var damaged := old.duplicate(true)
		var at_start: bool = fault.begins_with("opening")
		var block: Dictionary = damaged.journal.opener.water if at_start else damaged.water
		if fault.ends_with("grid"):
			block.erase("levels")
		else:
			block.flow = (opening.flow if at_start else current.flow).duplicate(true)
			block.flow["tracks" if at_start else "wheel"] = "off"
		var reader := Session.new(defs, test_root + fault + "/")
		if not _ok(reader.create("other", 0, TEMPLATE), "select other before " + fault) \
				or not _ok(reader.save(), "advance other slot revision"):
			continue
		var copy := reader._storage("create", "battle", {"snapshot": damaged, "seed": damaged.meta.seed,
				"generator_version": 1, "template_id": damaged.actor.char_id})
		if not _ok(copy, "store isolated copy " + fault):
			continue
		var prior := reader._character(reader.state).duplicate(true)
		var revision := reader.revision
		var slot := reader.save_root + "characters/"
		var original := FileAccess.get_sha256(slot + "battle.v1")
		var other := FileAccess.get_sha256(slot + "other.v1")
		var rejected := reader.resume("battle")
		check(rejected.code == "bad_input" and reader.revision == revision and reader._character(reader.state) == prior,
				"refuse damaged water without replacing the live slot or its revision: " + fault)
		check(not original.is_empty() and not other.is_empty() and original == FileAccess.get_sha256(slot + "battle.v1") \
				and other == FileAccess.get_sha256(slot + "other.v1"), "refusal leaves both files intact: " + fault)


func _battle() -> void:
	var s := Session.new(defs, test_root)
	if not _ok(s.create("battle", 17, TEMPLATE), "combatant"):
		return
	_ok(s.dispatch("A8", "cross", {"exit_id": "well_up_surface"}), "well")
	_go(s, 5, 4)
	_go(s, 12, 4)
	_go(s, 12, 8)
	_go(s, 13, 8)
	if not _ok(s.step(), "first step into nest"):
		return
	check(s.state.combat.status == "active" and s.state.combat.entities.size() == 2 \
			and not s.state.journal.opener.is_empty(), "one encounter and matched checkpoint")
	var hp: float = s.state.journal.hp
	var essence: float = s.state.actor.cult.zhenyuan
	var opened: Dictionary = s.state.nav
	var gold: int = s.state.actor.gold
	var meals := _meals(s)
	var began := Time.get_ticks_usec()
	for i in 30:
		var tick := s.step(Vector2.LEFT if i < 8 else Vector2.ZERO)
		if not tick.ok:
			_ok(tick, "live frame %d" % i)
			return
	print("GROWTH_X combat 30 ticks usec=", Time.get_ticks_usec() - began)
	check(s.state.nav.pos.x < opened.pos.x and s.state.combat.elapsed > 0, "sole movement authority in battle")
	_ok(s.dispatch("A3", "set_gate", {"mode": "down"}), "gate during encounter")
	_ok(s.dispatch("A3", "freeze", {"cells": [{"layout": "ferry4", "x": 43, "y": 8}], "ticks": 90}),
			"ice in the current snapshot only")
	s.state.actor.gold -= 1
	var saved: Dictionary = s.state.combat
	if not _ok(s.save(), "mid-fight save") or not _ok(s.resume("battle"), "mid-fight load"):
		return
	check(saved == s.state.combat, "combat snapshot and uids round trip")
	_legacy_water(s)
	if not _ok(s.step(), "resume live combat"):
		return
	check(not s.dispatch("A8", "fast", {"site": "E3"}).ok and s.state.combat.status == "active", "unconfirmed pursuit")
	var ret := s.dispatch("A8", "fast", {"site": "E3", "confirmed": true})
	check(ret.ok and ret.events.size() == 2 and ret.events[0].type == "encounter.finished" \
			and ret.events[1].type == "nav.arrived" and s.state.combat.status == "retreat" \
			and s.state.actor.gold == gold - 1 and s.state.water.gate == "down" and _meals(s) == meals,
			"withdraw without refund or upkeep")
	if not _ok(s.resume("battle"), "reopen before withdrawal"):
		return
	var shock := {"entity_ids": ["battle", "battle"], "kind": "shock"}
	s.state.journal.hp = 1
	var death := s.dispatch("A4", "hit", shock)
	if not _ok(death, "rewind"):
		return
	check(s.state.combat.rewound and s.state.combat.status == "active" and not s.state.combat.arena.size() \
			and s.state.nav == opened and s.state.water.gate == "west" and s.state.water.get("flow", {}).get("wheel", false) \
			and s.state.water.ice.is_empty() \
			and s.state.actor.gold == gold and _meals(s) == meals \
			and s.state.journal.hp == hp and s.state.actor.cicada_uses == 1 \
			and is_equal_approx(s.state.actor.cult.zhenyuan, maxf(0, essence - s.state.actor.cult.zuida_zhenyuan * 0.20)),
			"restore encounter before charging exactly once")
	_ok(s.step(), "rewound combat can advance")
	s.state.journal.hp = 1
	s.state.actor.gold -= 3
	death = s.dispatch("A4", "hit", shock)
	check(death.ok and death.events.filter(func(e): return e.type == "nav.arrived").size() == 1 \
			and s.state.combat.status == "defeat" and s.state.actor.gold == gold - 3 and s.state.nav.pos == s.state.world.sites.D4.pos \
			and s.state.journal.hp == 1 and _meals(s) == meals, "ordinary defeat returns once and keeps costs without upkeep")
	_ok(s.dispatch("A8", "cross", {"exit_id": "well_up"}), "leave after defeat")
	var old_hp: float = s.state.journal.hp
	_ok(s.dispatch("A4", "hit", shock), "repeat during hurt protection")
	check(s.state.journal.hp == old_hp and s.state.journal.motion.invuln_timer > 0, "hazards respect invulnerability")
	for i in 40:
		if not s.step().ok:
			check(false, "protection expiry")
			return
	_ok(s.dispatch("A4", "hit", shock), "outside lethal")
	check(s.state.nav.site == "D3" and s.state.journal.hp == 1, "outside returns alive")


func _meals(s: Session) -> int:
	return s.state.actor.cult.get("feeding", {}).get("battle_serial", 0)


func _pursuit(s: Session) -> void:
	var opening: Dictionary = s.state.combat
	var actor: Dictionary = s.state.actor.snapshot()
	_go(s, 13, 9)
	_go(s, 18, 9)
	_go(s, 18, 10)
	_go(s, 26, 10)
	for x in range(27, 34):
		var dig := s.dispatch("A2", "dig", {"cells": [{"layout": "ferry4", "x": x, "y": 10}]})
		if not _ok(dig, "open low passage in combat") or not _go(s, x, 10):
			return
	_go(s, 40, 10)
	var ids: Array = opening.entities.map(func(e): return e.id)
	var crossed := false
	for i in 900:
		var frame := s.dispatch("A4", "step", {"dt": 0.05, "actions": []})
		var c: Dictionary = s.state.combat
		if not frame.ok or c.status != "active" or c.encounter_id != opening.encounter_id \
				or c.entities.map(func(e): return e.id) != ids:
			check(false, "pursuit retains both enemies and the encounter at step %d" % i)
			return
		if c.entities.all(func(e): return e.pos.x >= 2220.0):
			crossed = true
			break
	check(crossed and opening.entities.all(func(e): return e.pos.x < 1110.0) \
			and s.state.nav.site == "E4" and s.state.actor.snapshot() == actor,
			"three chunks, no early rewards, training or feeding")
	check(s.save().ok and s.resume("victory").ok and s.state.actor.snapshot() == actor \
			and s.state.combat.encounter_id == opening.encounter_id, "reload in pursuit keeps the original encounter")


func _win_with_shock(s: Session) -> String:
	var id: String = s.state.combat.encounter_id
	var wins := 0
	var last := ""
	# A4 receives the same deduplicated entity-list input used by water hazards.
	# Never set enemy HP, fabricate loot or force a successful finish.
	for i in 120:
		var ids: Array = s.state.combat.entities.map(func(e): return e.id)
		last = "%s:shock:%d" % [id, i]
		var hit := s.dispatch("A4", "hit", {"entity_ids": ids, "kind": "shock"}, last)
		if not hit.ok:
			_ok(hit, "shock enemies")
			return ""
		for event in hit.events:
			if event.type == "encounter.finished" and event.payload.outcome == "won" and event.payload.encounter_id == id:
				wins += 1
		if s.state.combat.status != "active":
			break
	var combat: Dictionary = s.state.combat
	check(wins == 1 and combat.status == "won" and combat.cleared_nests.get(combat.nest_id) == id, "one won event per nest")
	return last


func _victory() -> void:
	var s := Session.new(defs, test_root)
	if not _ok(s.create("victory", 0, TEMPLATE), "winner"):
		return
	_ok(s.dispatch("A8", "cross", {"exit_id": "well_up_surface"}), "winner enters D4")
	_go(s, 5, 4)
	_go(s, 12, 4)
	_go(s, 12, 8)
	_go(s, 13, 8)
	# A separate, ordinary monkey drops just one stone. Its victory incurs
	# hunger; the king's encounter in the very same wave can pay from loot.
	s.state.actor.gold = 0
	var cost: int = s.state.actor.gu_upkeep_cost()
	var wave: int = s.state.actor.wave
	var start := {"site": "D4", "region_id": "stone_forest", "encounter_id": "victory:scout", "boss": false}
	if not _ok(s.dispatch("A4", "start", start), "open ordinary encounter"):
		return
	var scout := _win_with_shock(s)
	var hungry: Dictionary = s.state.actor.snapshot()
	check(cost > 1 and _meals(s) == 1 and hungry.gold == 1 and hungry.cult.get("gu_feed_due") == cost \
			and is_equal_approx(hungry.xp, 2.4) and s.state.actor.is_weapon_hungry(0),
			"insufficient loot leaves a single unpaid meal with slot hunger")
	check(s.save().ok and s.resume("victory").ok and s.dispatch("A4", "hit", {}, scout).value.get("duplicate") \
			and s.state.actor.snapshot() == hungry, "unpaid victory survives reload and resubmission")
	if not _ok(s.step(), "open real nest"):
		return
	check(s.state.combat.nest_id == "D4:M" and s.state.actor.snapshot() == hungry, "entry does not advance upkeep")
	_pursuit(s)
	var id: String = s.state.combat.encounter_id
	var prior_actor = s.state.actor
	var last := _win_with_shock(s)
	check(s.state.combat.drops.is_empty() and s.state.actor.gold == hungry.gold + 7 - cost \
			and is_equal_approx(s.state.actor.xp, hungry.xp + 7 * 2.4), "collect gross loot and XP once, then pay upkeep")
	check(_meals(s) == 2 and s.state.actor.wave == wave and s.state.actor.cult.get("gu_feed_due") == 0 \
			and not s.state.actor.is_weapon_hungry(0), "same wave, second victory clears hunger exactly once")
	check(prior_actor.snapshot() == hungry, "victory leaves the pre-transaction actor unchanged")
	var actor: Dictionary = s.state.actor.snapshot()
	if not _ok(s.save(), "save victory") or not _ok(s.resume("victory"), "reopen victory"):
		return
	var replay := s.dispatch("A4", "hit", {}, last)
	check(replay.ok and replay.value.get("duplicate") and replay.events.is_empty() and s.state.actor.snapshot() == actor,
			"winning command cannot pay or feed twice after reload")
	check(s.dispatch("A4", "finish", {"outcome": "won", "encounter_id": id}, "new:won").code == "already_claimed" \
			and s.step().ok and s.state.actor.snapshot() == actor and s.state.combat.status == "won", "resolved nest remains cleared")


func _water() -> void:
	var s := Session.new(defs, test_root)
	if not _ok(s.create("water", 0, TEMPLATE), "water user"):
		return
	_ok(s.dispatch("A8", "fast", {"site": "E3"}), "reach bank")
	_ok(s.dispatch("A8", "cross", {"exit_id": "bank_up_surface"}), "anchor")
	_go(s, 54, 4)
	_go(s, 50, 4)
	var pos: Dictionary = s.state.nav.pos
	var hp: float = s.state.journal.hp
	var essence: float = s.state.actor.cult.zhenyuan
	if not _ok(s.step(Vector2.ZERO, pos, false, true), "cast equipped ice"):
		return
	check(s.state.water.ice.has("ferry4:50:4") and s.state.actor.cult.zhenyuan < essence, "ice costs essence")
	var spent: float = s.state.actor.cult.zhenyuan
	var adjacent := {"band": 4, "x": pos.x - 64.0, "y": pos.y}
	check(not s.step(Vector2.ZERO, adjacent, false, true).ok and s.state.actor.cult.zhenyuan == spent, "cooldown is not free recast")
	_ok(s.swap_control(), "swap reserve")
	_ok(s.step(Vector2.ZERO, adjacent, false, true), "equipped lightning")
	check(s.state.journal.hp == hp and s.state.water.charge.has("ferry4:49:4") and not s.state.water.charge.has("ferry4:50:4"), "ice stops shock")
	_ok(s.save(), "save ice")
	_ok(s.resume("water"), "load ice")
	_ok(s.swap_control(), "swap to ice")
	check(not s.step(Vector2.ZERO, adjacent, false, true).ok, "slot and save cannot reset cooldown")
	var warned := false
	for i in 81:
		var reply := s.step()
		if not reply.ok:
			_ok(reply, "thaw")
			return
		warned = warned or (not reply.events.is_empty() and reply.events[0].type == "water.warning" and not s.state.water.ice.is_empty())
	check(warned and s.state.water.ice.is_empty(), "melt after warning")


func _conducts(s: Session) -> bool:
	# Check the component itself; the combat suite checks damage to occupants.
	var hit := s.dispatch("A3", "shock", {"cell": "ferry4:24:10", "entities": []})
	check(hit.ok and hit.value.get("cells", []).has("ferry4:26:10"), "west shallows conduct up to the wall")
	return hit.ok and hit.value.cells.has("ferry4:36:10")


func _breach(seed_value: int, row: int) -> void:
	var id := "canal-%d-%d" % [seed_value, row]
	var s := Session.new(defs, test_root)
	if not _ok(s.create(id, seed_value, TEMPLATE), id) \
			or not _ok(s.dispatch("A8", "cross", {"exit_id": "well_up_surface"}), "descend " + id):
		return
	var low := row == 10
	var stock: Dictionary = s.state.water.reservoirs
	if row != 0:
		_go(s, 5, 4)
		_go(s, 24 if low else 26, 4)
		if low:
			_go(s, 24, row)
		_go(s, 26, row)
		for x in range(27, 34):
			var cell := {"layout": "ferry4", "x": x, "y": row}
			var dig := s.dispatch("A2", "dig", {"cells": [cell]})
			if not _ok(dig, "open %s at %d" % [id, x]) or not _go(s, x, row):
				return
			check(dig.events.map(func(e): return e.type) == ["terrain.changed", "water.warning", "water.changed"],
					"one reflow after the terrain change")
			if x == 32:
				check(not _conducts(s), "last rock still isolates the banks")
	var center := {"layout": "ferry4", "x": 30, "y": 10}
	for mode in ["west", "down", "west"]:
		if mode != s.state.water.gate and not _ok(s.dispatch("A3", "set_gate", {"mode": mode}), "turn " + id):
			return
		var w: Dictionary = s.state.water
		var wet := 0
		for x in range(27, 34):
			if w.levels.get("ferry4:%d:10" % x, 0.0) > 0:
				wet += 1
			check(w.levels.get("ferry4:%d:3" % x, 0.0) == 0, "high passage stays dry")
		var floor_cell := s.dispatch("A2", "query", {"cell": center})
		check(wet == (7 if low else 0) and floor_cell.ok and floor_cell.value.wet == low \
				and w.reservoirs == stock and w.flow.pressure == w.levels.E6 and w.lift_ready == (mode == "down"),
				"water and terrain agree after turning " + mode + " " + id)
		if not _ok(s.save(), "save " + id) or not _ok(s.resume(id), "reopen " + id):
			return
		check(s.state.water == w, "saving preserves the full water block " + mode + " " + id)
		if row != 0:
			var known := Frame.build(s.state, Vector2(1280, 800), "atlas")
			var key := "ferry4:30:%d" % row
			check(known.terrain_view.edits.has(key) and known.water_view.cells.get(key, {}).get("wet", false) == low \
					and known.water_view.gate.is_empty(), "known breach and water on the atlas, unseen gate hidden")
		var connected := _conducts(s)
		check(connected == low, "only the lower passage conducts after reload " + mode + " " + id)
		print("GROWTH_X ", id, " ", mode, " wet=", wet, " connected=", connected, " E6=", w.flow.pressure)
		if low and connected:
			_ok(s.dispatch("A3", "freeze", {"cells": [center], "ticks": 2}), "freeze the middle")
			check(not _conducts(s), "ice interrupts conduction in " + mode)
			check(s.dispatch("A3", "step", {"ticks": 2}).ok and _conducts(s), "melt reconnects both banks in " + mode)
	if row == 0:
		# No reservoir supply: a deep local tile must not operate either
		# downstream mechanism or enable the later lift.
		_ok(s.dispatch("A3", "set_gate", {"mode": "down"}), "turn before drainage")
		var drain := s.dispatch("A3", "reflow", {"cells": [], "out": 100})
		check(drain.ok and drain.value.ledger.after == 0, "drain the initial reservoir exactly")
		for mode in ["down", "west"]:
			if mode != s.state.water.gate:
				_ok(s.dispatch("A3", "set_gate", {"mode": mode}), "turn with empty reservoir")
			var dry: Dictionary = s.state.water
			var view: Dictionary = Frame.build(s.state, Vector2(1280, 800), "field").water_view
			check(dry.levels.E6 == 0 and dry.flow.pressure == 0 and not dry.lift_ready \
					and not view.wheel and not view.tracks, "zero pressure and idle mechanisms " + mode)


func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	desk._input(ev)


func _click(point: Vector2, button := MOUSE_BUTTON_LEFT, emulated := false) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = point
	ev.button_index = button
	ev.pressed = true
	if emulated:
		ev.device = InputEvent.DEVICE_ID_EMULATION
	desk._input(ev)
	ev.pressed = false
	desk._input(ev)


func _tap(point: Vector2) -> void:
	var ev := InputEventScreenTouch.new()
	ev.position = point
	ev.pressed = true
	desk._input(ev)
	ev.pressed = false
	desk._input(ev)
	_click(point, MOUSE_BUTTON_LEFT, true)


func _frame(label: String) -> void:
	desk.queue_redraw()
	await process_frame
	if not capture:
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image != null and not image.is_empty() and image.get_size() == root.size, "rendered " + label)
	if image != null:
		var file := test_root + "%d-%s.png" % [root.size.x, label]
		check(image.save_png(file) == OK, file)


func _open() -> void:
	if not desk.hub.active:
		_key(KEY_E)
	var station: Dictionary = desk.hub.hub_sim.station_by_id("portal_dungeon")
	desk.hub.hub_sim.sim.player_pos = station.pos + Vector2(0, 96)
	desk.hub.hub_sim.step(1.0 / 60.0, Vector2.ZERO, false, Vector2.INF, false)
	_key(KEY_F)
	check(desk.hub.modal == "portal_dungeon", "real portal")
	await _frame("portal")
	if capture:
		var actions: Array = desk.buttons.map(func(hit): return hit.action)
		check("growth_open" in actions and "load_dungeon" in actions and "hub_launch_dungeon" in actions, "old and new destinations")
	_key(KEY_E)
	check(desk.growth.active and desk.growth.focus == "slots" and not desk.hub.active, "open separate slots")


func _well_inputs(s: Session, ctrl) -> void:
	# A queued skill and a finger still on the well both belong to the old band.
	for band in [4, 3, 4, 3]:
		var point: Vector2 = ctrl.field.world_to_screen(s.state.nav.pos)
		_click(point, MOUSE_BUTTON_RIGHT)
		check(ctrl._skill and ctrl._aim.get("band") == s.state.nav.pos.band, "right-click queues old-band skill")
		var finger := InputEventScreenTouch.new()
		finger.position = point
		finger.pressed = true
		desk._input(finger)
		check(ctrl._field_taps.has(finger.index), "touch starts on well")
		_key(KEY_F)
		var landing: Dictionary = s.state.nav.pos
		check(landing.band == band and ctrl.model.band == band and ctrl._aim.is_empty() and not ctrl._skill,
				"well consumes old aim before next tick")
		finger.pressed = false
		desk._input(finger)
		check(s.state.nav.pos == landing and ctrl._aim.is_empty() and not ctrl._held,
				"releasing old touch cannot cross back or aim on new band")
		desk._physics_process(1.0 / 60.0)
		check(s.state.nav.pos == landing and ctrl.focus == "field", "stationary after well input")


func _check_flank(s: Session) -> void:
	var adapter = s.ports.modules.A4.Adapter
	var sim = adapter.restore(s._restore_actor(s.state.actor.snapshot()), s.state.combat, s.state.nav.pos)
	var flank: Vector2 = sim.weapon_world_pos(0)
	sim.manual_aim_active = true
	check(flank != sim.player_pos and sim.weapon_world_pos(0) == flank, "ordinary arena keeps manual flank")
	sim.manual_aim_active = false
	var frame = adapter.new()
	var view := s._view(s.state, true)
	frame.begin(sim, view, s.ports.services(view))
	check(sim.weapon_world_pos(0) == flank, "automatic field aim keeps unobstructed flank")
	frame.end(sim)


func _aim_shot(s: Session, ctrl, label: String, route: Array, enemy: Vector2i, blocked: bool) -> void:
	# Reopen the untouched starting save between fights; no shared cooldowns.
	ctrl._select(desk, s.state.meta.character_id)
	check(s.state.nav.site == "D3" and s.state.meta.tick == 0, label + " starts at the surface")
	_key(KEY_F)
	for stop in [Vector2i(5, 4)] + route:
		if not _go(s, stop.x, stop.y):
			return
	var target := {"band": 4, "x": (enemy.x + 0.5) * 64.0, "y": (enemy.y + 0.5) * 64.0}
	var start := s.dispatch("A4", "start", {"encounter_id": label + ":1", "site": "D4",
			"region_id": "stone_forest", "boss": false, "provoked": true, "home": target})
	if not _ok(start, label):
		return
	if s.state.combat.entities.size() != 1:
		check(false, label + " requires one stone monkey")
		return
	if not blocked:
		_check_flank(s)
	var monkey: Dictionary = s.state.combat.entities[0]
	ctrl._present_field(desk)
	await _frame(label)
	var screen: Vector2 = ctrl.field.world_to_screen(target)
	var intent: Dictionary = ctrl.field.intent({"kind": "aim", "point": screen}, ctrl.model)
	_click(screen)
	check(monkey.pos == target and intent.get("args", {}).get("actor_id") == monkey.id and ctrl._aim == target,
			label + " selected by click")
	var hp: float = monkey.hp
	var tick: int = s.state.meta.tick
	for i in 18:
		var pos: Dictionary = s.state.combat.entities[0].pos
		var ray := s.dispatch("A2", "trace", {"from": s.state.nav.pos, "to": pos})
		check(ray.ok and ray.value.clear != blocked, label + " expected line of sight at step %d" % i)
		desk._physics_process(1.0 / 60.0)
		var combat: Dictionary = s.state.combat
		if i == 0:
			check(combat.arena.weapon_cds[0] > 0.0, label + " fires even when the wall stops the shot")
		if i == 0 and not blocked:
			var shots: Array = combat.projectiles.filter(func(p): return not p.hostile)
			check(shots.size() == 1, label + " fires one moon blade")
			if shots.size() == 1:
				print("GROWTH_X ", label, " origin=", shots[0].get("_draw_from"), " first=", shots[0].pos)
				check(shots[0].get("_draw_from") == Vector2(s.state.nav.pos.x, s.state.nav.pos.y) \
						and is_equal_approx(shots[0].pos.x, target.x) and shots[0].pos.y < s.state.nav.pos.y,
						label + " flies along the clear column")
		hp = 0.0 if combat.entities.is_empty() else combat.entities[0].hp
		if hp < monkey.hp:
			break
	var steps: int = s.state.meta.tick - tick
	print("GROWTH_X ", label, " steps=", steps, " hp=", monkey.hp, " -> ", hp)
	check(ctrl.focus == "field" and s.state.terrain.edits.is_empty(), label + " leaves terrain intact")
	check((steps == 18 and hp == monkey.hp) if blocked else hp < monkey.hp, label + " damage respects real terrain")


func _canal(s: Session, ctrl) -> void:
	for mode in ["west", "down"]:
		_go(s, 5, 4)
		_go(s, 24, 4)
		_go(s, 24, 10)
		_go(s, 22, 10)
		ctrl._present_field(desk)
		check(ctrl.model.gate == mode and s.state.terrain.edits.is_empty(), "unbroken D4 reacts to " + mode)
		check(ctrl.model.wheel == (mode == "west") and ctrl.model.tracks == (mode == "down"),
				"real D4 camera shows the matching mechanism for " + mode)
		await _frame("canal-" + mode)
		if mode == "down":
			check(ctrl.model.track_cells.size() == 4, "monkey prints cross four exposed bank cells")
			break
		var angle: float = ctrl.model.wheel_angle
		desk._physics_process(1.0 / 60.0)
		ctrl._present_field(desk)
		check(ctrl.model.wheel and ctrl.model.wheel_angle != angle, "live simulation turns the west wheel")
		_ok(s.dispatch("A8", "fast", {"site": "E3"}), "approach handwheel from the bank")
		_ok(s.dispatch("A8", "cross", {"exit_id": "bank_up_surface"}), "descend anchor")
		_go(s, 54, 8)
		_go(s, 44, 8)
		ctrl._present_field(desk)
		var audio = desk.combat_audio
		var bell = audio.players[audio.VOICES + audio.next_impact]
		_key(KEY_F)
		check(s.state.water.gate == "down" and ctrl.model.gate == "west" and not ctrl.warnings.is_empty(),
				"handwheel sounds warning before the visible water changes")
		check(bell.stream == audio.streams.hit_bell and bell.playing \
				and ctrl.model.cells["ferry4:43:8"].warning == "gate_change", "bell and wet line start together")
		await _frame("gate-warning")
		var tick: int = s.state.meta.tick
		_key(KEY_ESCAPE)
		desk._physics_process(1.0 / 60.0)
		_key(KEY_ESCAPE)
		check(s.state.meta.tick == tick and ctrl.model.gate == "west", "pause does not consume warning time")
		for i in 23:
			desk._physics_process(1.0 / 60.0)
		ctrl._present_field(desk)
		check(ctrl.model.gate == "west" and not ctrl.warnings.is_empty(), "old surface remains through tick 23")
		desk._physics_process(1.0 / 60.0)
		ctrl._present_field(desk)
		check(ctrl.model.gate == "down" and ctrl.warnings.is_empty(), "downstream surface follows warning")
		_ok(s.dispatch("A8", "fast", {"site": "D4"}), "return to D4 without opening wall")
	_go(s, 24, 10)
	_go(s, 26, 10)
	ctrl._present_field(desk)
	var key := "ferry4:27:10"
	var point: Vector2 = ctrl.field.world_to_screen({"band": 4, "x": 1760, "y": 672})
	_click(point)
	check(s.state.terrain.revision == 1 and s.state.water.levels.get(key, 0) > 0 \
			and ctrl.model.cells[key].breach and not ctrl.model.cells[key].wet \
			and ctrl.model.cells[key].warning == "breach", "wet line precedes water in an actual low breach")
	await _frame("breach-warning")
	for i in 24:
		desk._physics_process(1.0 / 60.0)
	ctrl._present_field(desk)
	check(ctrl.model.cells[key].wet and ctrl.model.cells[key].warning.is_empty(), "the breached cell floods on tick 24")
	await _frame("breach-water")
	_go(s, 24, 10)
	_go(s, 24, 4)


func _scene(size: Vector2i) -> void:
	var cwd := test_root + str(size.x) + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(cwd))
	desk = Main.instantiate()
	desk.growth.save_root = cwd + "growth/"
	desk.save_path = cwd + "brotato.v1"
	desk.dungeon_save_path = cwd + "dungeon.v1"
	root.add_child(desk)
	# _ready() applies the desktop preset. Test sizes must be set afterwards.
	if capture:
		root.mode = Window.MODE_WINDOWED
		root.size = size
		await process_frame
		check(root.size == size, "physical window %s" % size)
		print("GROWTH_X window=", root.size, " viewport=", desk.vp_size())
	desk.set_physics_process(false)
	desk.bgm_player.enabled = false
	desk.combat_audio.enabled = true
	desk.transitions_enabled = false
	desk.transition.enabled = false
	desk.seed_value = 0
	desk.brotato.meta.save_path = cwd + "meta.v1"
	var old: Array = [desk.save_path, desk.dungeon_save_path]
	for path in old:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string("untouched:" + path)
		file.close()
	await process_frame
	await _open()
	if not desk.growth.active:
		desk.free()
		return
	await _frame("slots")
	_key(KEY_M)
	check(not desk.growth.session.map_enabled, "M hides map and fast travel")
	_key(KEY_M)
	check(desk.growth.session.map_enabled, "M restores map access")
	# The original scene exercises the v1 D4 monkey nest through real Enter.
	desk.growth.template.generator_version = 1
	_key(KEY_ENTER)
	var ctrl = desk.growth
	var s: Session = ctrl.session
	check(ctrl.focus == "field" and not s.state.is_empty() and s.state.nav.site == "D3" and s.state.meta.seed == 0, "create through title, hub, slots")
	if s.state.is_empty():
		desk.free()
		return
	var id: String = s.state.meta.character_id
	await _frame("surface")
	_well_inputs(s, ctrl)
	var column := [Vector2i(12, 4), Vector2i(12, 7)]
	await _aim_shot(s, ctrl, "clear-column", column, Vector2i(12, 5), false)
	await _aim_shot(s, ctrl, "solid-column", column + [Vector2i(10, 7)], Vector2i(10, 5), true)
	await _aim_shot(s, ctrl, "solid-corner", [Vector2i(7, 4), Vector2i(7, 5)], Vector2i(6, 7), true)
	ctrl._select(desk, id)
	_key(KEY_F)
	check(ctrl.model.band == 4 and s.state.nav.site == "D4" and desk._battle_active(), "switch layer and camera before next input")
	await _frame("well")
	_click(ctrl.field.world_to_screen(s.state.nav.pos))
	check(s.state.nav.site == "D3", "A6 click well from below")
	_key(KEY_F)
	var tick: int = s.state.meta.tick
	_key(KEY_TAB)
	await _frame("atlas")
	desk._physics_process(1.0 / 60.0)
	check(ctrl.focus == "atlas" and ctrl.atlas_model.band == 4 and ctrl.atlas_model.cells.size() == 1 \
			and s.state.meta.tick == tick and not desk._battle_active(), "atlas is cropped and paused")
	_key(KEY_MINUS)
	check(ctrl.atlas_model.section, "atlas section")
	_key(KEY_ESCAPE)
	check(not ctrl.atlas_model.section and ctrl.focus == "atlas", "back from section")
	_key(KEY_E)
	_key(KEY_ENTER)
	check(ctrl.preview.get("ok", false) and ctrl.preview.value.site == "E3", "preview from real atlas")
	_click(Vector2.ZERO, MOUSE_BUTTON_RIGHT)
	check(ctrl.focus == "atlas" and ctrl.preview.is_empty() and s.state.nav.site == "D4", "right click cancels only top page")
	desk._handle_back_request()
	check(ctrl.focus == "field" and s.state.meta.tick == tick, "mobile back from map")
	for k in [KEY_I, KEY_P, KEY_U, KEY_K]:
		_key(k)
		check(ctrl.focus == "book" and desk.brotato.run == null, "isolated travel book %d" % k)
		await _frame("book-%d" % k)
		_key(KEY_ESCAPE)
		check(ctrl.focus == "field" and s.state.meta.tick == tick, "close book without old actions")
	await _canal(s, ctrl)
	_go(s, 5, 4)
	_go(s, 26, 4)
	ctrl._present_field(desk)
	var point: Vector2 = ctrl.field.world_to_screen({"band": 4, "x": 1760, "y": 288})
	_tap(point)
	check(s.state.terrain.revision == 2 and s.state.terrain.edits.has("ferry4:27:4") \
			and ctrl.warnings.is_empty(), "one projected tap breaks one high rock without a flood warning")
	await _frame("breach")
	_go(s, 12, 4)
	_go(s, 12, 8)
	_go(s, 13, 8)
	for i in 15:
		desk._physics_process(1.0 / 60.0)
	check(s.state.combat.status == "active" and s.state.combat.elapsed > 0, "scene enters nest")
	await _frame("combat")
	_key(KEY_TAB)
	_key(KEY_E)
	_key(KEY_ENTER)
	await _frame("retreat")
	check(not ctrl.preview.is_empty() and ctrl.preview.value.requires_confirmation, "active retreat needs review")
	var before: Dictionary = s.state.combat
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	check(ctrl.focus == "field" and s.state.combat == before, "cancel preserves encounter")
	desk._handle_app_paused()
	await _frame("pause")
	check(ctrl.focus == "pause" and s.revision > 0, "background save")
	_key(KEY_H)
	check(desk.hub.active and not ctrl.active, "save to hub")
	await _open()
	await _frame("continue")
	_key(KEY_1)
	check(ctrl.focus == "field" and ctrl.session.state.meta.character_id == id \
			and ctrl.session.state.combat == before and ctrl.session.state.terrain.revision == 2 \
			and ctrl.session.state.water.levels.has("ferry4:27:10"), "resume exact fight and both breaches from real slot")
	desk._physics_process(1.0 / 60.0)
	var latest: Dictionary = ctrl.session.state.combat
	desk.free()
	var loaded := Session.new(defs, cwd + "growth/")
	check(loaded.resume(id).ok and loaded.state.combat == latest and latest.elapsed > before.elapsed, "exit tree stores latest tick")
	for path in old:
		check(FileAccess.get_file_as_string(path) == "untouched:" + path, "legacy bytes untouched: " + path)
	await process_frame


func _run() -> void:
	_contract()
	check(defs.load_all(), "load real catalog")
	_storage()
	_interrupted_resume()
	_travel()
	_water()
	for seed_value in [0, 17]:
		for row in [0, 3, 10]:
			_breach(seed_value, row)
	_battle()
	_victory()
	await _scene(Vector2i(1280, 800))
	if capture:
		await _scene(Vector2i(960, 600))
		print("GROWTH_X captures=", ProjectSettings.globalize_path(test_root))
	print("GROWTH_X checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
