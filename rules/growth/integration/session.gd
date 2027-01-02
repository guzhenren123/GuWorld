extends RefCounted

const Ports = preload("res://rules/growth/integration/ports.gd")
const Pickups = preload("res://rules/brotato/arena_pickups.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const Tick = preload("res://rules/growth/integration/tick.gd")
const Combat = preload("res://rules/growth/combat/port.gd")
const Route = preload("res://rules/growth/rooms/route.gd")
const Gates = preload("res://rules/growth/rooms/gates.gd")
const RoomMap = preload("res://rules/growth/integration/room_map.gd")
const Grid = preload("res://rules/growth/travel/grid.gd")
const Finds = preload("res://rules/growth/world/finds.gd")
const RoomSnapshot = preload("res://rules/growth/rooms/snapshot.gd")
const Rewards = preload("res://rules/growth/rooms/rewards.gd")
const Services = preload("res://rules/growth/rooms/services.gd")
const Difficulty = preload("res://rules/brotato/difficulty.gd")
const SAVE_ROOT := "user://growth/v1/"
const EVENT_LIMIT := 64
const BODY_RADIUS := 12.0

var ports := Ports.new()
var state := {}
var save_root := SAVE_ROOT
var revision := 0
var _requires_reload := false
var defs
# A play session can be started with the atlas and camp travel put away.
# This is a UI preference, never part of a character or account snapshot.
var map_enabled := true


func _init(catalog = null, root := SAVE_ROOT) -> void:
	defs = catalog
	save_root = root
	if defs != null:
		ports.load_rules()


func _storage(op: String, id: String, args := {}) -> Dictionary:
	if save_root.is_empty():
		return Ports.result("bad_input")
	var request := args.duplicate()
	request.root = save_root
	var view := {"meta": {"character_id": id}}
	Ports.freeze(view)
	return ports.invoke("A5", op, view, request, "%s:%s:%d" % [id, op, revision])


func _recover() -> Dictionary:
	return _storage("recover", "")


func list_characters() -> Dictionary:
	var recovered := _recover()
	return _storage("list", "") if recovered.ok else recovered


func _build(meta: Dictionary) -> Dictionary:
	Ports.freeze(meta)
	var view := {"meta": meta}
	view.make_read_only()
	var spec := {"seed": meta.seed, "generator_version": meta.generator_version, "profile": "slice"}
	if meta.generator_version == 2:
		if not meta.get("start_arena_id") is String:
			return Ports.result("bad_input")
		spec.start_arena_id = meta.start_arena_id
		spec.route = Route.build(defs, meta.seed, meta.start_arena_id)
		if spec.route.is_empty():
			return Ports.result("bad_input")
	var built := ports.invoke("A1", "build", view, spec, meta.character_id + ":build")
	if not built.ok:
		return built
	var world: Dictionary = built.patch.get("world", {})
	if not world.has_all(["sites", "links", "layouts", "camps", "anchors"]) or not world.sites.has("D3"):
		return Ports.result("bad_input")
	if meta.generator_version == 2:
		var checked := RoomMap.verify(ports, meta, world, spec.route, BODY_RADIUS)
		if not checked.ok:
			return checked
	Ports.freeze(world)
	return built


func _character(candidate: Dictionary) -> Dictionary:
	var character := {
		"meta": candidate.meta, "journal": candidate.journal, "actor": candidate.actor.snapshot(),
		"character_id": candidate.meta.character_id, "seed": candidate.meta.seed,
		"generator_version": candidate.meta.generator_version,
	}
	for key in Ports.blocks(candidate.meta):
		character[key] = candidate[key]
	return character


func create(character_id: String, seed: int, template := {}) -> Dictionary:
	if defs == null or character_id.is_empty():
		return Ports.result("bad_input")
	var recovered := _recover()
	if not recovered.ok:
		return recovered
	var version: Variant = template.get("generator_version", 2)
	if not version is int or version not in [1, 2]:
		return Ports.result("unsupported")
	var meta := {"schema": 1, "character_id": character_id, "seed": seed, "generator_version": version, "tick": 0}
	if version == 2:
		meta.start_arena_id = template.get("start_arena_id", "qingmao")
		if template.get("difficulty_id", "standard") not in Difficulty.ORDER:
			return Ports.result("bad_input")
	var built := _build(meta)
	if not built.ok:
		return built
	var world: Dictionary = built.patch.world
	var hero := str(template.get("char_id", defs.characters[0].id))
	var weapon := str(template.get("weapon_id", ""))
	if not defs.characters_by_id.has(hero) or (not weapon.is_empty() and not defs.weapons_by_id.has(weapon)):
		return Ports.result("bad_input")
	var run := Run.new(defs, hero, weapon, meta.get("start_arena_id", "qingmao"), seed,
			str(template.get("difficulty_id", "standard")), str(template.get("dao_mode", "casual")))
	run.game_mode = "growth"
	run.awakening_pending = false
	# The two field tools share the existing control slot and bag.
	for path in ["ice", "lightning"]:
		if not run.add_item(defs.control_gu[path].id):
			return Ports.result("unmet")
	var candidate := {
		"meta": meta, "actor": run, "world": world,
		"journal": {"serial": 0, "commands": {}, "events": {}, "hp": run.compute_stats().max_hp, "opener": {},
				"cooldowns": {}, "motion": {}, "nest_attempts": 0},
		"terrain": {"revision": 0, "edits": {}, "bridges": {}},
		"water": {},
		"combat": {"status": "idle", "encounter_id": "", "entities": [], "projectiles": [], "resolved_ids": {}, "checkpoint": {}},
		"nav": {"pos": world.sites.D3.pos, "site": "D3", "last_camp": "D3", "seen": {}, "marks": [], "ropes": {}},
	}
	if version == 2:
		candidate.rooms = ports.modules.RM.initial_state()
		candidate.combat.merge({"cleared_nests": {}, "drops": []})
		candidate.journal.picked_sources = {}
		candidate.journal.ground = {}
		candidate.journal.hunt = Rewards.empty_hunt()
		candidate.journal.room_gold = run.gold
		candidate.journal.picked_gold = 0
	for key in Ports.blocks(meta):
		Ports.freeze(candidate[key])
	var tx := _begin(candidate, character_id + ":create")
	var hydrated := _apply(tx, "A3", "reflow", {"cells": []})
	if not hydrated.ok:
		return hydrated
	var placed := _apply(tx, "A8", "move", {"to": candidate.nav.pos, "radius": BODY_RADIUS})
	if not placed.ok:
		return placed
	var reply := _storage("create", character_id, {
		"snapshot": _character(tx.next), "seed": seed, "generator_version": meta.generator_version, "template_id": hero,
	})
	if reply.ok:
		state = tx.next
		revision = int(reply.value.revision)
		_requires_reload = false
	return reply


func save() -> Dictionary:
	if state.is_empty():
		return Ports.result("unmet")
	return _save_candidate(_character(state))


func _uncertain() -> Dictionary:
	return Ports.result("io_error", {"save_state": "unknown", "requires_reload": true, "retryable": false})


func _save_candidate(snapshot: Dictionary) -> Dictionary:
	if _requires_reload:
		return _uncertain()
	var reply := _storage("save", snapshot.character_id, {"snapshot": snapshot, "expected_revision": revision})
	if reply.ok:
		if not reply.value.get("revision") is int or reply.value.revision != revision + 1:
			_requires_reload = true
			return _uncertain()
		revision = reply.value.revision
	elif reply.value.get("requires_reload", false) or reply.value.get("save_state") == "unknown":
		# A5 could not identify the durable image. Also freeze operations
		# which normally do not write the slot, until a full resume succeeds.
		_requires_reload = true
	return reply


func _restore_actor(snapshot: Dictionary):
	if not snapshot.has_all(["char_id", "cult", "weapons", "rng_seed", "rng_state"]) \
			or not snapshot.rng_seed is int or not snapshot.rng_state is int or not defs.characters_by_id.has(snapshot.char_id):
		return null
	var actor := Run.new(defs, str(snapshot.char_id), "", "qingmao")
	if not actor.restore(snapshot, true):
		return null
	actor.game_mode = "growth"
	actor.awakening_pending = false
	return actor


func resume(character_id: String) -> Dictionary:
	if defs == null or character_id.is_empty():
		return Ports.result("bad_input")
	var recovered := _recover()
	if not recovered.ok:
		return recovered
	var reply := _storage("load", character_id)
	if not reply.ok:
		return reply
	if not reply.value.get("character") is Dictionary or not reply.value.get("revision") is int:
		return Ports.result("bad_input")
	var raw: Dictionary = reply.value.character
	if not raw.get("meta") is Dictionary or not raw.meta.get("generator_version") is int \
			or raw.meta.generator_version not in [1, 2] or (raw.meta.generator_version == 1 and raw.has("rooms")):
		return Ports.result("bad_input")
	for key in Ports.blocks(raw.meta) + ["actor", "journal"]:
		if not raw.get(key) is Dictionary:
			return Ports.result("bad_input")
	if raw.terrain.get("bridges") is Array and raw.terrain.bridges.is_empty():
		raw.terrain.bridges = {}
	raw.journal.merge({"cooldowns": {}, "motion": {}, "nest_attempts": 0})
	if raw.meta.get("schema") != 1 or raw.meta.get("character_id") != character_id or not raw.meta.get("seed") is int \
			or not raw.meta.get("tick") is int or raw.meta.tick < 0 \
			or raw.get("seed") != raw.meta.seed or raw.get("character_id") != character_id \
			or raw.get("generator_version") != raw.meta.generator_version or raw.get("revision") != reply.value.revision \
			or raw.get("template_id") != raw.actor.get("char_id") or not _valid_blocks(raw):
		return Ports.result("bad_input")
	var built := _build(raw.meta)
	if not built.ok:
		return built
	if raw.meta.generator_version == 2:
		var checked := RoomSnapshot.validate(raw, built.patch.world)
		if not checked.ok:
			return Ports.result(checked.code)
	# Never adopt an on-disk world or a character's copy of an account.
	var candidate := {"meta": raw.meta, "world": built.patch.world, "journal": raw.journal.duplicate(true), "actor": _restore_actor(raw.actor)}
	if candidate.actor == null:
		return Ports.result("bad_input")
	# Pre-flow v1 saves only contain cell depths. Ask A3 to fill in the
	# missing summary in memory, once per snapshot, without turning the gate.
	var opener: Dictionary = candidate.journal.opener
	for snapshot in [raw, opener]:
		if snapshot.is_empty():
			continue
		if not snapshot.get("water") is Dictionary or not _valid_water(snapshot.water):
			return Ports.result("bad_input")
		var water: Dictionary = snapshot.water
		if not water.has("flow") and water.get("gate") in ["west", "down"]:
			snapshot.water = ports.modules.A3.compat_water(water)
	for key in Ports.blocks(raw.meta):
		candidate[key] = raw[key]
		Ports.freeze(candidate[key])
	var place := _query(candidate, "A1", "locate", {"pos": raw.nav.pos})
	if not place.ok or not place.value.has("cell") or place.value.get("site") != raw.nav.get("site") \
			or raw.nav.last_camp not in candidate.world.camps:
		return Ports.result("bad_input")
	var foot := _query(candidate, "A2", "query", {"cell": place.value.cell})
	if not foot.ok or not foot.value.get("walkable", false):
		return Ports.result("blocked")
	var body := _query(candidate, "A2", "sweep", {"from": raw.nav.pos, "to": raw.nav.pos, "radius": BODY_RADIUS})
	if not body.ok or body.value.get("hit", true):
		return Ports.result("blocked")
	if not _valid_battle(candidate):
		return Ports.result("stale")
	# Match a freshly captured opening. The journal is shallow-copied at
	# frame start; a failed rewind must never alter the published checkpoint.
	Ports.freeze(opener)
	state = candidate
	revision = int(reply.value.revision)
	_requires_reload = false
	return reply


func _valid_blocks(raw: Dictionary) -> bool:
	var logbook: Dictionary = raw.journal
	if raw.meta.generator_version == 2 and (not logbook.get("picked_sources") is Dictionary \
			or not logbook.get("room_gold") is int or logbook.room_gold < 0 \
			or not logbook.get("picked_gold") is int or logbook.picked_gold < 0):
		return false
	if not logbook.cooldowns is Dictionary or not logbook.nest_attempts is int or logbook.nest_attempts < 0 \
			or not Tick.valid_motion(logbook.motion):
		return false
	for until in logbook.cooldowns.values():
		if not until is int or until < 0:
			return false
	if not logbook.get("serial") is int or logbook.serial < 0 or not logbook.get("commands") is Dictionary \
			or not logbook.get("events") is Dictionary or not logbook.get("opener") is Dictionary \
			or typeof(logbook.get("hp")) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(logbook.hp) or logbook.hp <= 0:
		return false
	if not raw.nav.get("pos") is Dictionary or not raw.nav.get("seen") is Dictionary or not raw.nav.get("last_camp") is String \
			or not raw.nav.get("marks") is Array or not raw.nav.get("ropes") is Dictionary:
		return false
	if not raw.terrain.get("revision") is int or not raw.terrain.get("edits") is Dictionary or not raw.terrain.get("bridges") is Dictionary:
		return false
	return raw.combat.get("status") in ["idle", "active", "won", "defeat", "retreat"]


# Validate both the live and rewind grids before A3 fills in the optional
# summary. Its defaults for a new world must not mask a damaged checkpoint.
func _valid_water(water: Dictionary) -> bool:
	if water.get("gate") not in ["west", "down", "broken"]:
		return false
	for key in ["levels", "reservoirs", "ice", "charge"]:
		if not water.get(key) is Dictionary:
			return false
	if not water.has("flow"):
		return true
	var flow = water.flow
	return flow is Dictionary and flow.get("route") is Array and typeof(flow.get("pressure")) in [TYPE_INT, TYPE_FLOAT] \
			and flow.get("wheel") is bool and flow.get("tracks") is bool


func _valid_battle(candidate: Dictionary) -> bool:
	var c: Dictionary = candidate.combat
	var opener: Dictionary = candidate.journal.opener
	if c.get("character_id", candidate.meta.character_id) != candidate.meta.character_id \
			or not c.get("checkpoint") is Dictionary or not c.get("resolved_ids") is Dictionary:
		return false
	if c.status != "active":
		return opener.is_empty() and c.checkpoint.is_empty()
	if not c.has_all(["encounter_id", "nest_id", "band", "last_command_id", "rewound", "site", "region_id", "hp"]) \
			or c.get("character_id") != candidate.meta.character_id or c.resolved_ids.has(c.encounter_id) \
			or c.band != candidate.nav.pos.band or not c.get("hit_commands") is Dictionary or not c.get("cleared_nests") is Dictionary:
		return false
	for key in ["shockwaves", "used_paths", "hit_move_ids", "entities", "projectiles", "drops"]:
		if not c.get(key) is Array:
			return false
	if not c.checkpoint.is_empty():
		var checkpoint: Dictionary = c.checkpoint
		if not _matches(opener, c, checkpoint.get("checkpoint_id", "")) or not checkpoint.get("opening") is Dictionary \
				or checkpoint.get("character_id") != c.character_id or checkpoint.get("encounter_id") != c.encounter_id \
				or checkpoint.get("uses") != candidate.actor.cicada_uses or checkpoint.opening.get("encounter_id") != c.encounter_id \
				or checkpoint.opening.get("character_id") != c.character_id or checkpoint.opening.get("nest_id") != c.nest_id:
			return false
		if candidate.has("rooms") and (opener.actor.get("gold") != candidate.journal.room_gold \
				or opener.get("room_gold", candidate.journal.room_gold) != candidate.journal.room_gold \
				or opener.get("picked_gold", 0) != 0):
			return false
		var old_actor = _restore_actor(opener.actor)
		if old_actor == null or old_actor.char_id != candidate.actor.char_id or old_actor.cicada_uses != checkpoint.uses \
				or ports.modules.A4.Adapter.restore(old_actor, checkpoint.opening, opener.nav.pos) == null:
			return false
	elif not opener.is_empty():
		return false
	var sim = ports.modules.A4.Adapter.restore(candidate.actor, c, candidate.nav.pos)
	return sim != null and not sim.player_dead and not sim.wave_over


func _view(candidate: Dictionary, for_battle := false, gate_pass := "") -> Dictionary:
	var view := {"meta": candidate.meta, "world": candidate.world}
	for key in Ports.blocks(candidate.meta):
		view[key] = candidate[key]
	if view.has("rooms"):
		view.difficulty_id = candidate.actor.difficulty_id
		if not gate_pass.is_empty():
			view.gate_pass = gate_pass
	if for_battle and candidate.has("actor"):
		view.actor = candidate.actor
		view.journal = {"hp": candidate.journal.hp}
		view.journal.make_read_only()
	view.make_read_only()
	return view


func _query(candidate: Dictionary, target: String, op: String, args: Dictionary) -> Dictionary:
	return ports.invoke(target, op, _view(candidate), args, "")


func _begin(current: Dictionary, id: String) -> Dictionary:
	# Top-level replacement is atomic, including all cross-package requests.
	# Only a write to the journal needs a private mutable copy of that field.
	var candidate := current.duplicate()
	candidate.journal = current.journal.duplicate()
	return {"id": id, "next": candidate, "patch": {}, "events": [], "ids": {}, "calls": 0}


func step(move := Vector2.ZERO, aim := {}, dash := false, control := false, skill := false) -> Dictionary:
	if _requires_reload:
		return _uncertain()
	if state.is_empty() or not move.is_finite():
		return Ports.result("bad_input")
	var tx := _begin(state, "%s:x:%d" % [state.meta.character_id, state.journal.serial + 1])
	var reply := Tick.advance(self, tx, move.limit_length(1.0), aim, dash, control, skill)
	return _commit(tx, reply.value) if reply.ok else reply


func swap_control() -> Dictionary:
	if _requires_reload:
		return _uncertain()
	if state.is_empty() or state.combat.status == "active":
		return Ports.result("blocked")
	var run = _restore_actor(state.actor.snapshot())
	if run == null:
		return Ports.result("stale")
	var slot: int = run.find_role_slot("control")
	if slot < 0 or run.is_weapon_natal(slot) or not run.can_activate_weapon(slot):
		return Ports.result("unmet")
	var old: String = run.weapons[slot].id
	var other: String = defs.control_gu.lightning.id if old == defs.control_gu.ice.id else defs.control_gu.ice.id
	# Swapping the two rank-one loaners is not another acquisition.
	if old not in [defs.control_gu.ice.id, defs.control_gu.lightning.id] or run.get_weapon_gu_rank(run.weapons[slot]) != 1 \
			or not run.remove_item(other) or not run.replace_weapon_in_slot(slot, other, 0):
		return Ports.result("unmet")
	run.items[old] = run.items.get(old, 0) + 1
	if not run.item_order.has(old):
		run.item_order.append(old)
	run._record_owned_rank(other, 1)
	run.refresh_killer_moves()
	state.actor = run
	return Ports.result("ok", {"name": defs.weapons_by_id[other].name})


func dispatch(target: String, op: String, args := {}, command_id := "") -> Dictionary:
	if state.is_empty():
		return Ports.result("unmet")
	if args.get("character_id", state.meta.character_id) != state.meta.character_id:
		return Ports.result("stale")
	var v2: bool = state.meta.get("generator_version") == 2
	if target == "RM":
		if not v2:
			return Ports.result("unsupported")
		if op == "service_options":
			return _service_options(args)
		# Gate confirmation must identify the role whose door was displayed, even on replay.
		if op == "enter" and not args.has("character_id"):
			return Ports.result("stale")
	if not map_enabled and target == "A8" and op in ["preview_fast", "fast", "mark"]:
		return Ports.result("blocked")
	if target + "." + op in Ports.QUERIES:
		return _query(state, target, op, args)
	if _requires_reload:
		return _uncertain()
	# Only room intents may change room state. Existing field interactions
	# stay available; damage, battle steps and the result are never intents.
	if v2 and target + "." + op not in ["RM.enter", "RM.retreat", "RM.service", "RM.choose_upgrade", "RM.search",
			"A2.dig", "A3.set_gate", "A8.move", "A8.cross", "A8.mark", "A8.fast"]:
		return Ports.result("unsupported")
	if target not in ["A2", "A3", "A4", "A8", "RM"]:
		return Ports.result("unsupported")
	if target == "A8" and op == "return_camp":
		return Ports.result("unsupported")
	if target == "A2" and op == "dig" and (args.has("from") or args.get("tool", "basic") != "basic"):
		return Ports.result("unsupported")
	var requested: Variant = args.get("command_id", command_id)
	if not requested is String or (target == "RM" and requested.strip_edges().is_empty()) \
			or (v2 and not command_id.is_empty() and requested != command_id):
		return Ports.result("bad_input")
	if not requested.is_empty() and state.journal.commands.has(requested):
		return Ports.result("ok", {"duplicate": true})
	var serial := int(state.journal.serial) + 1
	var id: String = requested if not requested.is_empty() else "%s:x:%d" % [state.meta.character_id, serial]
	var tx := _begin(state, id)
	if v2 and target == "A8":
		if op == "move" and args.get("radius") != BODY_RADIUS:
			return Ports.result("bad_input")
		if args.has("expected_revision") and (not args.expected_revision is int or args.expected_revision != state.rooms.revision):
			return Ports.result("stale")
	if target == "A8" and op == "cross" and state.combat.status == "active":
		return Ports.result("blocked")
	if target == "A8" and op == "fast":
		var preview := _query(state, "A8", "preview_fast", {"site": args.get("site", "")})
		if not preview.ok:
			return preview
		if preview.value.requires_confirmation:
			if args.get("confirmed") != true:
				return Ports.result("unmet")
			if v2:
				var trip := _retreat_intent(tx, args, true)
				return _commit(tx, trip.value, id) if trip.ok else trip
			var left := _apply(tx, "A4", "finish", {"outcome": "retreat"})
			if not left.ok:
				return left
	var reply: Dictionary
	match target + "." + op:
		"RM.enter":
			reply = _enter(tx, args)
		"RM.retreat":
			reply = _retreat_intent(tx, args)
		"RM.service":
			reply = _service_intent(tx, args)
		"RM.choose_upgrade":
			reply = _choose_upgrade_intent(tx, args)
		"RM.search":
			reply = _search(tx, args)
		_:
			reply = _apply(tx, target, op, args)
	if not reply.ok:
		return reply
	return _commit(tx, reply.value, requested)


func _search(tx: Dictionary, args: Dictionary) -> Dictionary:
	var s: Dictionary = tx.next
	if args.get("character_id") != s.meta.character_id or not args.get("expected_revision") is int \
			or args.expected_revision != s.rooms.revision:
		return Ports.result("stale")
	var id = args.get("find_id")
	if not id is String or not s.world.finds.has(id):
		return Ports.result("bad_input")
	if s.journal.picked_sources.has(id):
		return Ports.result("already_claimed")
	var point: Dictionary = s.world.finds[id]
	if not Finds.visible(s, point) or not Finds.near(s.nav.pos, point.pos) \
			or not _query(s, "A2", "trace", {"from": s.nav.pos, "to": point.pos}).value.get("clear", false):
		return Ports.result("blocked")
	var run = _restore_actor(s.actor.snapshot())
	if run == null:
		return Ports.result("stale")
	var found := Rewards.search(run, point, s.journal.hp)
	if not found.ok:
		return found
	s.journal.picked_sources = s.journal.picked_sources.merged({id: true})
	s.journal.hp = found.value.hp
	s.actor = run
	tx.persist_actor = true
	return found


# The actor is private to Session. A preview may be requested away from a
# service room, including during battle, to display outstanding upgrades.
func _service_options(args: Dictionary) -> Dictionary:
	var room_id = args.get("room_id", "")
	if not room_id is String:
		return Ports.result("bad_input")
	var run = _restore_actor(state.actor.snapshot())
	if run == null:
		return Ports.result("stale")
	return Ports.result("ok", {"room_id": room_id, "usable": Services.can_use(state, room_id),
		"in_battle": state.combat.status == "active", "options": Services.service_options(run, state, room_id),
		"pending_upgrades": Services.pending_upgrades(run)})


func _service_intent(tx: Dictionary, args: Dictionary) -> Dictionary:
	var s: Dictionary = tx.next
	if not args.get("expected_revision") is int or args.expected_revision != s.rooms.revision:
		return Ports.result("stale")
	if s.combat.status == "active":
		return Ports.result("blocked")
	var room_id = args.get("room_id")
	var option_id = args.get("option_id")
	if not room_id is String or not option_id is String:
		return Ports.result("bad_input")
	var run = _restore_actor(s.actor.snapshot())
	if run == null:
		return Ports.result("stale")
	var paid := Services.service(run, _view(s), room_id, option_id)
	if not paid.ok:
		return paid
	# RM alone records the claim. Adopt the payment only after verifying its receipt.
	var previous: Dictionary = s.rooms
	var marked := _apply(tx, "RM", "service", {"room_id": room_id, "option_id": option_id,
		"expected_revision": previous.revision})
	if not marked.ok:
		return marked
	var services := Gates.with_service(previous.services, room_id, option_id)
	if marked.value.get("room_id") != room_id or marked.value.get("option_id") != option_id \
			or marked.patch.get("rooms") != previous.merged({"services": services, "revision": previous.revision + 1}, true):
		return Ports.result("stale")
	s.actor = run
	tx.persist_actor = true
	return paid


func _choose_upgrade_intent(tx: Dictionary, args: Dictionary) -> Dictionary:
	var s: Dictionary = tx.next
	if s.combat.status == "active":
		return Ports.result("blocked")
	if not args.get("option_id") is String:
		return Ports.result("bad_input")
	var run = _restore_actor(s.actor.snapshot())
	if run == null:
		return Ports.result("stale")
	var reply := Services.choose_upgrade(run, args.option_id)
	if not reply.ok:
		return reply
	s.actor = run
	# _begin only copied the journal's top level. Keep both the prior receipt
	# and the caller's pending list independent of the new settlement.
	var settlement: Dictionary = s.journal.get("settlement", {})
	if not settlement.is_empty():
		s.journal.settlement = settlement.merged({"pending_upgrades": reply.value.pending_upgrades.duplicate(true)}, true)
	tx.persist_actor = true
	return reply


func _enter(tx: Dictionary, args: Dictionary) -> Dictionary:
	var s: Dictionary = tx.next
	var previous: Dictionary = s.rooms
	if args.get("character_id", s.meta.character_id) != s.meta.character_id \
			or not args.get("expected_revision") is int or args.expected_revision != previous.revision:
		return Ports.result("stale")
	if s.combat.status == "active":
		return Ports.result("blocked")
	var inspected := _query(s, "RM", "inspect", {})
	if not inspected.ok:
		return inspected
	var gate = args.get("gate_id", "")
	var id = args.get("room_id", "")
	if not gate is String or not id is String:
		return Ports.result("blocked")
	var request := {"expected_revision": previous.revision}
	if not gate.is_empty():
		id = gate.trim_suffix(":gate")
		if gate != inspected.value.get("interactable_gate_id") or args.get("room_id", id) != id:
			return Ports.result("blocked")
		request.gate_id = gate
	else:
		if id.is_empty() or id != inspected.value.get("auto_enter_room_id"):
			return Ports.result("blocked")
		request.room_id = id
	var room: Dictionary = s.world.rooms.get(id, {})
	if room.is_empty() or id not in Gates.candidates(s) or Gates.has_lock(room) != (not gate.is_empty()):
		return Ports.result("blocked")
	var chosen := _apply(tx, "RM", "enter", request)
	if not chosen.ok:
		return chosen
	var attempt: int = previous.attempts.get(id, 0) + 1
	var encounter := Gates.encounter_id(s, id, attempt)
	var attempts: Dictionary = previous.attempts.merged({id: attempt}, true)
	if chosen.patch.get("rooms") != previous.merged({"picked": id, "attempts": attempts,
			"revision": previous.revision + 1}, true) or not Gates.pending_entry(s.rooms) \
			or chosen.value.get("room_id") != id or chosen.value.get("encounter_id") != encounter \
			or chosen.value.get("has_lock", true) != Gates.has_lock(room) \
			or chosen.value.get("safe", false) != (room.room_type in Route.DungeonState.SAFE_POOL):
		return Ports.result("stale")
	# Only these two moves receive the pass. An open region keeps the exact
	# foot approved by RM, including an off-centre step at a secondary inlet.
	if Gates.has_lock(room):
		for cell in [room.outside, room.inside]:
			var to := Grid.center(s.world, cell)
			var moved := _apply(tx, "A8", "move", {"to": to, "radius": BODY_RADIUS}, gate)
			if not moved.ok:
				return moved
			if moved.value.get("hit", true) or moved.value.get("pos") != to or s.nav.pos != to:
				return Ports.result("blocked")
	var run = _restore_actor(s.actor.snapshot())
	if run == null:
		return Ports.result("stale")
	var quota := Route.quota(room, run.difficulty_id)
	if quota.is_empty():
		return Ports.result("stale")
	run.arena_id = room.arena_id
	run.arena = defs.arenas_by_id[room.arena_id]
	run.wave = quota.wave
	s.actor = run
	s.journal.room_gold = run.gold
	s.journal.picked_gold = 0
	s.journal.hunt = Rewards.empty_hunt()
	if quota.total == 0:
		# Register a visit without a victory, meal or automatic service.
		var safe := _clear_room(tx, run, encounter, 0)
		return chosen if safe.ok else safe
	# reset_wave_combat_counters also clears killer-move cooldowns. Those
	# belong to the traveler, so reset only the counters for this encounter.
	run.wave_kills = 0
	run.ref_marks_wave = 0
	run.wave_damage_paths = {}
	var started := _apply(tx, "A4", "start", {"room_id": id, "nest_id": id, "encounter_id": encounter,
		"site": room.site, "region_id": room.arena_id, "boss": quota.has_boss, "quota": quota})
	if not started.ok:
		return started
	if not started.patch.has("combat") or s.combat.status != "active" or s.combat.get("room_id") != id \
			or s.combat.encounter_id != encounter or started.value.get("encounter_id") != encounter:
		return Ports.result("stale")
	return chosen


func _retreat_intent(tx: Dictionary, args: Dictionary, fast := false) -> Dictionary:
	var s: Dictionary = tx.next
	var expected = args.get("expected_revision", s.rooms.revision if fast else null)
	if not expected is int or expected != s.rooms.revision or args.get("room_id", s.rooms.picked) != s.rooms.picked \
			or args.get("encounter_id", s.combat.encounter_id) != s.combat.encounter_id:
		return Ports.result("stale")
	if s.combat.status != "active" or not Gates.pending_entry(s.rooms) or args.get("confirmed") != true:
		return Ports.result("blocked")
	if args.get("gate_id", s.rooms.picked + ":gate") != s.rooms.picked + ":gate":
		return Ports.result("stale")
	return _leave_battle(tx, "retreat", args.get("site", "") if fast else "")


# Retire exactly one attempt. Rewind is an alternative A4 response to lethal
# damage; in that case the existing attempt continues without any RM write.
func _leave_battle(tx: Dictionary, outcome: String, fast_site := "") -> Dictionary:
	var s: Dictionary = tx.next
	var previous: Dictionary = s.rooms
	var id: String = previous.picked
	var encounter: String = s.combat.encounter_id
	var finished := _apply(tx, "A4", "finish", {"outcome": outcome, "encounter_id": encounter})
	if not finished.ok:
		return finished
	if finished.value.get("rewound", false):
		if outcome != "defeat" or s.combat.status != "active" or not s.combat.rewound \
				or s.combat.encounter_id != encounter or not tx.ids.has(encounter + ":rewind") \
				or not s.journal.opener.is_empty() or s.journal.hp <= 0:
			return Ports.result("stale")
		# A lethal step may have reported zero survivors on the discarded
		# timeline. Return the restored queue, including the boss, instead.
		return Ports.result("ok", finished.value.merged({"room_id": id, "encounter_id": encounter,
			"remaining": Combat.RoomSpawn.remaining(s.combat)}))
	if not tx.ids.has(encounter + ":" + outcome) or not s.journal.opener.is_empty():
		return Ports.result("stale")
	var marked := _apply(tx, "RM", "retreat", {"room_id": id, "encounter_id": encounter,
		"expected_revision": previous.revision, "confirmed": true})
	if not marked.ok:
		return marked
	if not marked.patch.has("rooms") or s.rooms != previous.merged({"revision": previous.revision + 1}, true) \
			or marked.value.get("room_id") != id or marked.value.get("encounter_id") != encounter or not Gates.retry_ready(s):
		return Ports.result("stale")
	var camp: String = s.nav.last_camp if fast_site.is_empty() else fast_site
	var landed := _apply(tx, "A8", "return_camp", {}) if fast_site.is_empty() else \
		_apply(tx, "A8", "fast", {"site": fast_site, "confirmed": true})
	if not landed.ok:
		return landed
	if s.nav.site != camp or s.nav.pos != s.world.sites[camp].pos:
		return Ports.result("stale")
	if outcome == "defeat":
		s.journal.hp = ceilf(s.actor.compute_stats().max_hp * 0.5)
	# A traveler may level up and leave without winning. Make those choices
	# usable back at camp, while keeping the published actor rollback-safe.
	if s.actor.pending_levelups > 0 or s.actor.insight_pending_levels > 0:
		s.actor = _restore_actor(s.actor.snapshot())
		if s.actor == null:
			return Ports.result("stale")
		Services.prepare_upgrades(s.actor)
		if not s.journal.get("settlement", {}).is_empty():
			s.journal.settlement = s.journal.settlement.merged({"pending_upgrades": Services.pending_upgrades(s.actor)}, true)
	return Ports.result("ok", marked.value.merged({"outcome": outcome, "site": camp, "retry": true}))


func _commit(tx: Dictionary, value: Dictionary, requested := "") -> Dictionary:
	var journal: Dictionary = tx.next.journal
	var combat: Dictionary = tx.next.combat
	if combat.status == "active":
		var dead: bool = journal.get("hp", 1.0) <= 0.0 or combat.get("arena", {}).get("player_dead", false) \
			or (tx.next.has("rooms") and combat.hp <= 0.0)
		if not dead and tx.next.has("rooms") and tx.has("battle_dt"):
			var spawned := _apply(tx, "A4", "reinforce", {"dt": tx.battle_dt, "encounter_id": combat.encounter_id})
			if not spawned.ok:
				return spawned
			if spawned.value.has("waiting"):
				value = value.merged(spawned.value, true)
		# The same pure predicate guards A4.finish for both versions. Legacy
		# event observers need only forward resolve(), not implement can_win().
		var won := not dead and Combat.can_win(_view(tx.next, true))
		if dead and tx.next.has("rooms"):
			var result := _leave_battle(tx, "defeat")
			if not result.ok:
				return result
			value = value.merged(result.value, true)
		elif dead or won:
			var ended := _apply(tx, "A4", "finish", {"outcome": "defeat" if dead else "won"})
			if not ended.ok:
				return ended
	elif journal.get("hp", 1.0) <= 0.0:
		var back := _apply(tx, "A8", "return_camp", {})
		if not back.ok:
			return back
		journal.hp = 1.0
	journal.serial += 1
	if tx.has("entry"):
		# A Tick crossing has no UI command. Record its deterministic frame ID
		# once, in the same durable journal as the A8 boundary event.
		if requested.is_empty():
			requested = tx.id
		value = value.merged(tx.entry, true)
	if not requested.is_empty():
		journal.commands = journal.commands.duplicate()
		journal.commands[requested] = true
	if not tx.ids.is_empty():
		journal.events = journal.events.duplicate()
		journal.events.merge(tx.ids)
	var persist_actor: bool = tx.get("persist_actor", false)
	if tx.patch.has("rooms") or persist_actor:
		# Persist the candidate including the receipt and event IDs before
		# publishing it. Room and disk revisions have independent clocks.
		var snapshot := _character(tx.next)
		var saved := _save_candidate(snapshot)
		if not saved.ok:
			return saved
		if saved.value.get("index_pending", false):
			value = value.merged({"index_pending": true}, true)
		if persist_actor or tx.has("cleared") or tx.next.combat.status == "defeat":
			tx.patch.actor = snapshot.actor
			tx.patch.journal = journal.duplicate(true)
	if tx.has("cleared"):
		value = value.merged(tx.cleared, true)
	if tx.has("field_gold"):
		value = value.merged({"field_gold": tx.field_gold})
	state = tx.next
	return {"ok": true, "code": "ok", "value": value, "patch": tx.patch, "events": tx.events}


func _apply(tx: Dictionary, target: String, op: String, args: Dictionary, gate_pass := "") -> Dictionary:
	if tx.calls >= EVENT_LIMIT:
		return Ports.result("blocked")
	var id: String = tx.id if tx.calls == 0 else "%s:sub:%d" % [tx.id, tx.calls]
	tx.calls += 1
	var reply := ports.invoke(target, op, _view(tx.next, target == "A4", gate_pass), args, id)
	if not reply.ok:
		return reply
	if target == "A8" and not _valid_arrival(tx, op, args, reply, gate_pass, id):
		return Ports.result("stale")
	if target == "A4" and tx.next.has("rooms"):
		if op in ["step", "hit"] and tx.next.combat.status == "active":
			if not reply.patch.get("combat", {}).get("entities") is Array or not _hunt(tx.next, reply.patch.combat):
				return Ports.result("stale")
		if op == "step":
			if not reply.patch.has("combat"):
				return Ports.result("stale")
			if not _record_contacts(tx.next, reply.patch.combat, tx.get("spawned_drops")):
				return Ports.result("already_claimed")
			tx.erase("spawned_drops")
		elif op == "hit" and tx.next.combat.status == "active":
			# Environmental kills bypass the native arena. Retire re-drops
			# before the next frame or F5.
			var logbook: Dictionary = tx.next.journal.picked_sources
			if not reply.patch.get("combat", {}).get("drops") is Array:
				return Ports.result("stale")
			var c: Dictionary = reply.patch.combat
			c.drops = c.drops.filter(func(d): return not logbook.has(_source(c.room_id, d)))
		elif op == "finish" and not _valid_finish(tx.next.combat, reply, args.outcome):
			return Ports.result("stale")
	var walked: bool = target == "A8" and op == "move" and gate_pass.is_empty() and tx.next.has("rooms") \
		and tx.next.combat.status != "active" and reply.patch.has("nav") and reply.patch.nav.pos != tx.next.nav.pos
	for key in reply.patch:
		Ports.freeze(reply.patch[key])
		tx.next[key] = reply.patch[key]
		tx.patch[key] = reply.patch[key]
	if walked and not _gather(tx):
		return Ports.result("stale")
	# A4 closes the encounter once. Only the original v1 nest has no
	# persistent field on which to leave its drops.
	if target == "A4" and op == "finish" and reply.value.get("outcome") == "won":
		var run = _restore_actor(tx.next.actor.snapshot())
		if run == null:
			return Ports.result("stale")
		if not tx.next.has("rooms"):
			if not reply.value.get("collected") is Array:
				return Ports.result("bad_input")
			Pickups.settle_wave_end_pickups({"run": run, "pickups": reply.value.collected.duplicate(true)})
		var before: int = run.gold
		run.cult.gu_feed_due = run.gu_upkeep_cost()
		if run.cult.gu_feed_due == 0 or run.settle_gu_upkeep():
			Run.FEEDING.bump_battle_serial(run.cult)
		else:
			Run.FEEDING.on_upkeep_unpaid(run)
		if tx.next.meta.get("generator_version") == 2:
			var settled := _settle(tx, run, reply, before - run.gold)
			if not settled.ok:
				return settled
		tx.next.actor = run
	if target == "A4" and op == "start" and not reply.value.get("checkpoint_id", "").is_empty():
		var s: Dictionary = tx.next
		s.journal.opener = {
			"character_id": s.meta.character_id, "encounter_id": s.combat.encounter_id,
			"checkpoint_id": reply.value.checkpoint_id, "actor": s.actor.snapshot().duplicate(true),
			"nav": s.nav, "hp": s.journal.hp, "terrain": s.terrain, "water": s.water,
			"cooldowns": s.journal.cooldowns.duplicate(), "motion": s.journal.motion.duplicate(), "tick": s.meta.tick,
		}
		if s.has("rooms"):
			s.journal.opener.rooms = s.rooms
			s.journal.opener.picked_sources = s.journal.picked_sources.duplicate()
			s.journal.opener.room_gold = s.journal.room_gold
			s.journal.opener.picked_gold = s.journal.picked_gold
		Ports.freeze(s.journal.opener)
	for event in reply.events:
		if tx.ids.has(event.id) or tx.next.journal.events.has(event.id):
			continue
		if tx.events.size() >= EVENT_LIMIT:
			return Ports.result("blocked")
		tx.ids[event.id] = true
		tx.events.append(event)
		var routed := _route(tx, event)
		if not routed.ok:
			return routed
	return reply


# Check the pair before adopting A8's nav. RM independently checks the new
# foot, progress and role once the nav patch is visible in the transaction.
func _valid_arrival(tx: Dictionary, op: String, args: Dictionary, reply: Dictionary, gate_pass: String, command: String) -> bool:
	var signals: Array = reply.events.filter(func(e): return e.type == "room.enter_requested")
	var s: Dictionary = tx.next
	var id = reply.value.get("auto_enter_room_id", "")
	var announced: bool = not signals.is_empty() or reply.value.has("auto_enter_room_id")
	if not s.has("rooms") or not gate_pass.is_empty() or op not in ["move", "cross", "fast"] or not Gates.ready(s):
		return not announced
	if not reply.patch.has("nav"):
		return not announced and op == "move" and reply.value.get("pos") == s.nav.pos
	var contact: bool = op == "move" and reply.value.get("hit", false) and not args.get("slide", false)
	if not announced and not contact and not Gates.candidates(s).any(func(k): return not Gates.has_lock(s.world.rooms[k])):
		return true
	var pos = reply.patch.nav.get("pos")
	if not pos is Dictionary or (op == "move" and reply.value.get("pos") != pos):
		return false
	var from := _query(s, "A1", "locate", {"pos": s.nav.pos})
	var to := _query(s, "A1", "locate", {"pos": pos})
	if not from.ok or not to.ok or to.value.get("site") != reply.patch.nav.get("site"):
		return false
	var actual := Gates.open_at(s, to.value.cell, from.value.cell)
	if actual.is_empty() and contact:
		# Verify the original movement against the still closed door. Neither
		# a displayed preview nor a claimed room ID grants permission to pass.
		var sweep := _query(s, "A2", "sweep", {"from": s.nav.pos, "to": args.to, "radius": BODY_RADIUS})
		if not sweep.ok or sweep.value.get("pos") != pos:
			return false
		actual = Gates.gate_on_contact(s, sweep.value, args.to)
	if actual.is_empty():
		return not announced
	if signals.size() != 1 or id != actual or tx.has("entry") or signals[0].id != command + ":enter:" + actual \
			or tx.ids.has(signals[0].id) or s.journal.events.has(signals[0].id) \
			or s.journal.commands.has(tx.id) or signals[0].payload.get("room_id") != id \
			or signals[0].payload.get("character_id", s.meta.character_id) != s.meta.character_id \
			or not signals[0].payload.get("expected_revision") is int \
			or signals[0].payload.get("expected_revision") != s.rooms.revision:
		return false
	return true


func _source(room_id: String, drop: Dictionary) -> String:
	return Tick.RoomArena.source(room_id, drop)


# Compare A4's accepted pre/post rosters before reinforcement. A retry may
# kill the same spawn again, even by a different method, but never earn XP
# again. This also handles native recursive kills and A3 lightning.
func _hunt(s: Dictionary, after: Dictionary) -> bool:
	var before: Dictionary = s.combat
	if before.entities.size() == after.entities.size():
		return true
	var killed := {}
	for enemy in before.entities:
		if after.entities.any(func(e): return e.uid == enemy.uid):
			continue
		var key := "%s:%d:hunt" % [before.room_id, enemy.spawn_index]
		if not s.journal.picked_sources.has(key):
			killed[key] = enemy
	if killed.is_empty():
		return true
	var run = _restore_actor(s.actor.snapshot())
	if run == null:
		return false
	s.journal.picked_sources = s.journal.picked_sources.duplicate()
	s.journal.hunt = s.journal.get("hunt", Rewards.empty_hunt()).duplicate()
	for key in killed:
		Rewards.hunt(run, killed[key], s.journal.hunt)
		s.journal.picked_sources[key] = true
	s.actor = run
	return true


# Only a walking step can pick up a durable field drop. Fast travel, room
# completion, a reload and a stationary tick leave the floor untouched.
func _gather(tx: Dictionary) -> bool:
	var s: Dictionary = tx.next
	var ground: Dictionary = s.journal.get("ground", {})
	if ground.is_empty():
		return true
	var radius := Tick.Arena.pickup_radius(s.actor.compute_stats())
	var nearby := []
	for key in ground:
		var pos: Dictionary = ground[key].pos
		if Finds.near(s.nav.pos, pos, radius) and _query(s, "A2", "trace", {"from": s.nav.pos, "to": pos}).value.get("clear", false):
			nearby.append(key)
	if nearby.is_empty():
		return true
	var run = _restore_actor(s.actor.snapshot())
	if run == null:
		return false
	s.journal.ground = ground.duplicate()
	s.journal.picked_sources = s.journal.picked_sources.duplicate()
	for key in nearby:
		if s.journal.picked_sources.has(key):
			return false
		var drop: Dictionary = ground[key]
		if drop.kind == "gold":
			run.gold += drop.val
			tx.field_gold = tx.get("field_gold", 0) + drop.val
		else:
			run.rough_stones.append(drop.stone.duplicate(true))
		s.journal.picked_sources[key] = true
		s.journal.ground.erase(key)
	s.actor = run
	tx.persist_actor = true
	return true


# ArenaSim already applied contact pickups. Compare accepted snapshots to
# keep their sources and amounts separate from uncollected victory drops.
func _record_contacts(s: Dictionary, after: Dictionary, spawned: Variant = null) -> bool:
	var before: Dictionary = s.combat
	if before.drops.is_empty() and before.entities.size() == after.entities.size():
		return true
	var remaining := {}
	for drop in after.drops:
		remaining[_source(before.room_id, drop)] = true
	var contacts := {}
	for drop in before.drops:
		var key := _source(before.room_id, drop)
		if not remaining.has(key):
			contacts[key] = drop.val if drop.kind == "gold" else 0
	if spawned is Dictionary:
		for key in spawned:
			if not remaining.has(key):
				contacts[key] = spawned[key]
	# Standalone A4 adapter frames do not carry the native spawn log.
	# Chapter-one kills guarantee coins, and elites also guarantee fruit.
	elif before.entities.size() > after.entities.size():
		for enemy in before.entities:
			if after.entities.any(func(e): return e.uid == enemy.uid):
				continue
			var prefix := "%s:%d:" % [before.room_id, enemy.spawn_index]
			if not remaining.has(prefix + "0"):
				contacts[prefix + "0"] = Combat.Adapter.kill_gold(enemy)
			if enemy.is_elite and not remaining.has(prefix + "1"):
				contacts[prefix + "1"] = 0
	if not contacts.is_empty():
		var sources: Dictionary = s.journal.picked_sources.duplicate()
		var amount := 0
		for key in contacts:
			if sources.has(key):
				return false
			sources[key] = true
			amount += contacts[key]
		s.journal.picked_gold += amount
		s.journal.picked_sources = sources
	return true


# Before adopting the combat patch or paying the actor, match the result
# to this attempt and to the actual items still lying on its floor.
func _valid_finish(current: Dictionary, finish: Dictionary, outcome: String) -> bool:
	var result: Dictionary = finish.patch.get("combat", {})
	var encounter: String = current.encounter_id
	if result.get("room_id") != current.room_id or result.get("encounter_id") != encounter \
			or result.get("character_id") != current.character_id or finish.events.size() != 1:
		return false
	var event: Dictionary = finish.events[0]
	if finish.value.get("rewound", false):
		return outcome == "defeat" and result.get("status") == "active" and result.get("rewound") == true \
			and event.type == "actor.request" and event.id == encounter + ":rewind" \
			and event.payload.get("op") == "cicada_rewind"
	if result.get("status") != outcome or finish.value.get("outcome") != outcome \
			or event.type != "encounter.finished" or event.id != encounter + ":" + outcome \
			or event.payload.get("outcome") != outcome or event.payload.get("encounter_id") != encounter:
		return false
	if outcome == "won":
		var ground: Array = current.drops.filter(func(d): return d.kind in ["gold", "rough"])
		return finish.value.get("ground") == ground and not finish.value.has("collected")
	return true


func _settle(tx: Dictionary, run: Run, finish: Dictionary, upkeep: int) -> Dictionary:
	var s: Dictionary = tx.next
	var id: String = s.rooms.picked
	var encounter: String = s.combat.encounter_id
	var event_id := encounter + ":won"
	if id.is_empty() or s.journal.events.has(event_id) or tx.ids.has(event_id):
		return Ports.result("stale")
	var ground: Dictionary = s.journal.get("ground", {}).duplicate()
	for drop in finish.value.ground:
		var key := _source(id, drop)
		if s.journal.picked_sources.has(key) or ground.has(key):
			return Ports.result("already_claimed")
		# A flying stone can be inside a wall on the final simulation frame.
		# Leave those at the entrance, where the player can still retrieve them.
		var pos: Dictionary = drop.pos
		var here := _query(s, "A1", "locate", {"pos": pos})
		if not here.ok or not _query(s, "A2", "query", {"cell": here.value.cell}).value.get("walkable", false):
			pos = Grid.center(s.world, s.world.rooms[id].inside)
		ground[key] = {"room_id": id, "kind": drop.kind, "pos": pos, "val": drop.val}
		if drop.kind == "rough":
			ground[key].stone = drop.stone
	s.journal.ground = ground
	return _clear_room(tx, run, encounter, upkeep)


func _clear_room(tx: Dictionary, run: Run, encounter: String, upkeep: int) -> Dictionary:
	var s: Dictionary = tx.next
	var progress: Dictionary = s.rooms
	var id: String = progress.picked
	var paid := Rewards.settle(run, {"room": s.world.rooms[id], "encounter_id": encounter, "trail": s.rooms.trail,
		"hp": s.journal.hp, "gold_before": s.journal.room_gold, "picked_gold": s.journal.picked_gold,
		"hunt": s.journal.get("hunt", Rewards.empty_hunt()), "upkeep": upkeep})
	if not paid.ok:
		return paid
	var settled := _apply(tx, "RM", "settle", {"room_id": id, "encounter_id": encounter,
		"expected_revision": s.rooms.revision})
	if not settled.ok:
		return settled
	var trail: Array = progress.trail + [id]
	var complete := trail.size() == Route.DungeonState.ROOMS_PER_CHAPTER
	if not settled.patch.has("rooms") or s.rooms != progress.merged({"picked": "", "trail": trail,
			"revision": progress.revision + 1}, true) or settled.value.get("room_id") != id \
			or settled.value.get("encounter_id") != encounter or settled.value.get("chapter_complete", false) != complete \
			or settled.value.get("safe", false) != paid.value.settlement.safe:
		return Ports.result("stale")
	s.journal.hp = paid.value.hp
	s.journal.settlement = paid.value.settlement
	tx.cleared = {"room_id": id, "encounter_id": encounter, "safe": paid.value.settlement.safe,
		"completed": trail.size(), "chapter_complete": complete}
	return settled


func _route(tx: Dictionary, event: Dictionary) -> Dictionary:
	var payload: Dictionary = event.payload
	match event.type:
		"room.enter_requested":
			if event.source != "A8" or not tx.next.has("rooms"):
				return Ports.result("bad_input")
			var request := {"room_id": payload.room_id, "expected_revision": payload.expected_revision,
				"character_id": tx.next.meta.character_id}
			var room: Dictionary = tx.next.world.rooms[payload.room_id]
			if Gates.has_lock(room):
				request.gate_id = Gates.gate_id(room)
			var entered := _enter(tx, request)
			if entered.ok:
				tx.entry = entered.value.merged({"auto_enter_room_id": payload.room_id})
				if Gates.has_lock(room):
					# The public move ends inside, beyond the initial contact.
					tx.entry.merge({"pos": tx.next.nav.pos, "hit": false})
			return entered
		"terrain.request", "water.request":
			var terrain: bool = event.type == "terrain.request"
			var allowed := ["dig", "bridge"] if terrain else ["freeze", "shock", "set_gate"]
			if payload.get("op") not in allowed or not payload.get("args") is Dictionary:
				return Ports.result("bad_input")
			return _apply(tx, "A2" if terrain else "A3", payload.op, payload.args)
		"terrain.changed":
			return _apply(tx, "A3", "reflow", {"cells": payload.cells})
		"hazard.hit":
			return _apply(tx, "A4", "hit", payload)
		"encounter.finished":
			tx.next.journal.opener = {}
			if payload.outcome == "defeat" and not tx.next.has("rooms"):
				tx.next.journal.hp = 1.0
				return _apply(tx, "A8", "return_camp", {})
		"actor.request":
			if event.source != "A4" or not payload.get("args") is Dictionary:
				return Ports.result("bad_input")
			match payload.get("op"):
				"hurt":
					return Tick.hurt(self, tx, payload.args)
				"cicada_rewind":
					return _rewind(tx, payload.args)
				_:
					return Ports.result("unsupported")
	return Ports.result()


func _matches(opener: Dictionary, combat: Dictionary, checkpoint_id: String) -> bool:
	return not checkpoint_id.is_empty() and opener.get("checkpoint_id") == checkpoint_id \
			and opener.get("character_id") == combat.character_id and opener.get("encounter_id") == combat.encounter_id \
			and opener.get("actor") is Dictionary and opener.get("nav") is Dictionary and opener.nav.get("pos") is Dictionary \
			and opener.get("terrain") is Dictionary and opener.get("water") is Dictionary \
			and opener.get("cooldowns") is Dictionary and opener.get("tick") is int \
			and Tick.valid_motion(opener.get("motion", {})) \
			and typeof(opener.get("hp")) in [TYPE_INT, TYPE_FLOAT] and opener.hp > 0


func _rewind(tx: Dictionary, args: Dictionary) -> Dictionary:
	var s: Dictionary = tx.next
	var opener: Dictionary = s.journal.opener
	if not _matches(opener, s.combat, args.get("checkpoint_id", "")) or args.get("encounter_id") != s.combat.encounter_id \
			or s.meta.character_id != opener.character_id or not s.combat.rewound:
		return Ports.result("stale")
	var actor = _restore_actor(opener.actor)
	if actor == null or actor.char_id != s.actor.char_id or s.actor.cicada_uses != args.expected_uses:
		return Ports.result("stale")
	if s.has("rooms"):
		if opener.get("rooms") != s.rooms or opener.get("hp") != s.combat.hp \
				or opener.get("room_gold") != actor.gold or opener.room_gold != s.journal.room_gold \
				or opener.get("picked_gold") != 0 or not opener.get("picked_sources") is Dictionary \
				or not s.journal.picked_sources.has_all(opener.picked_sources.keys()):
			return Ports.result("stale")
		# The attempt and RM revision have not changed. Restore its original
		# loot only; commands/events and A4's high-water UID survive the rewind.
		s.journal.room_gold = opener.room_gold
		s.journal.picked_gold = opener.picked_gold
		s.journal.picked_sources = opener.picked_sources.duplicate()
		s.journal.hunt = Rewards.empty_hunt()
	for key in ["nav", "terrain", "water"]:
		Ports.freeze(opener[key])
		s[key] = opener[key]
		tx.patch[key] = s[key]
	s.journal.hp = opener.hp
	s.journal.motion = opener.get("motion", {}).duplicate()
	s.journal.cooldowns = {}
	for key in opener.cooldowns:
		s.journal.cooldowns[key] = s.meta.tick + maxi(0, opener.cooldowns[key] - opener.tick)
	s.actor = actor
	s.journal.opener = {}
	if not ports.modules.A4.Adapter.cicada_cost(actor, args.expected_uses):
		return Ports.result("stale")
	return Ports.result()
