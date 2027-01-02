extends RefCounted

# Validation only. X passes its rebuilt, frozen world; A5 has no live session
# and reconstructs the same rooms from the three immutable generator inputs.
const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Route = preload("res://rules/growth/rooms/route.gd")
const Gates = preload("res://rules/growth/rooms/gates.gd")
const Services = preload("res://rules/growth/rooms/services.gd")
const Ports = preload("res://rules/growth/integration/ports.gd")
const World = preload("res://rules/growth/world/port.gd")
const Terrain = preload("res://rules/growth/terrain/port.gd")
const Adapter = preload("res://rules/growth/combat/arena_adapter.gd")
const Field = preload("res://rules/growth/combat/field.gd")
const RoomSpawn = preload("res://rules/growth/combat/room_spawn.gd")
const Tick = preload("res://rules/growth/integration/tick.gd")
const VERSION := 2
const BLOCKS := ["meta", "actor", "journal", "rooms", "nav", "terrain", "water", "combat"]
const HEADER := ["schema", "character_id", "seed", "generator_version", "template_id", "revision"]
static var _defs := Catalog.new()
# A5 checks both sides of a save. Keep only the last internally generated
# layout, never a caller's world, a character block or a mutable terrain view.
static var _rebuilt := {}
# Historical receipts use R5's ID syntax. The current inventory and offers may
# have changed since the claim, so never regenerate them to validate the ID.
static var _service_ids := {
	"shop_room": RegEx.create_from_string(r"(*UCP)\A(?:material|supply):[^:\s]+\z"),
	"forge_room": RegEx.create_from_string(r"(*UCP)\A(?:nurture:[0-9]+:[^:\s]+|forge:(?:spirit|rare))\z"),
	"event_room": RegEx.create_from_string(r"(*UCP)\Aevent:[^:\s]+:[^:\s]+\z"),
}


static func _result(code: String) -> Dictionary:
	return {"ok": code == "ok", "code": code}


static func validate(snapshot: Dictionary, world := {}) -> Dictionary:
	for key in snapshot:
		if key not in BLOCKS and key not in HEADER:
			return _result("corrupt")
	for key in BLOCKS:
		if not snapshot.get(key) is Dictionary:
			return _result("corrupt")
	var meta: Dictionary = snapshot.meta
	if not snapshot.get("schema", 1) is int or snapshot.get("schema", 1) != 1 \
			or not meta.get("schema") is int or meta.schema != 1 \
			or not snapshot.get("generator_version") is int or not meta.get("generator_version") is int \
			or snapshot.generator_version != VERSION or meta.generator_version != VERSION:
		return _result("unknown_version")
	if not meta.get("character_id") is String or meta.character_id.is_empty() \
			or snapshot.get("character_id") != meta.character_id or not meta.get("seed") is int \
			or not snapshot.get("seed") is int or snapshot.seed != meta.seed or not meta.get("start_arena_id") is String \
			or not _defs.load_all() or not _actor(snapshot.actor, meta) \
			or snapshot.get("template_id", snapshot.actor.char_id) != snapshot.actor.char_id:
		return _result("wrong_identity")
	var journal: Dictionary = snapshot.journal
	if not _counter(snapshot.get("revision", 0)) or not _counter(meta.get("tick")) \
			or not _counter(journal.get("serial")) or not _counter(journal.get("nest_attempts", 0)) or not _timers(journal) \
			or not _counter(journal.get("room_gold")) or not _counter(journal.get("picked_gold")) \
			or not _flags(journal.get("commands")) or not _flags(journal.get("events")) \
			or not _flags(journal.get("picked_sources")) \
			or not journal.get("opener") is Dictionary or not _positive(journal.get("hp")):
		return _result("corrupt")
	var route := Route.build(_defs, meta.seed, meta.start_arena_id)
	if route.is_empty():
		return _result("wrong_identity")
	if world.is_empty():
		if _rebuilt.get("seed") != meta.seed or _rebuilt.get("start_arena_id") != meta.start_arena_id:
			var built := World.build({"seed": meta.seed, "generator_version": VERSION,
				"start_arena_id": meta.start_arena_id, "route": route, "profile": "slice"})
			Ports.freeze(built)
			_rebuilt = built
		world = _rebuilt
	if world.get("unrepaired_generation_errors", []) != [] or world.get("generator_version") != VERSION \
			or world.get("seed") != meta.seed \
			or world.get("start_arena_id") != meta.start_arena_id or not _route_matches(world, route):
		return _result("wrong_identity")
	if not _progress(snapshot, world) or not _loot(snapshot, world) or not _position(snapshot, world, snapshot.combat):
		return _result("corrupt")
	var combat: Dictionary = snapshot.combat
	if combat.status == "active":
		if not _battle(snapshot, world) or not _opening(snapshot, world):
			return _result("corrupt")
	elif not journal.opener.is_empty() or not combat.checkpoint.is_empty():
		return _result("corrupt")
	return _result("ok")


static func _counter(value: Variant) -> bool:
	return value is int and value >= 0


static func _positive(value: Variant) -> bool:
	return Field.number(value) and value > 0


static func _flags(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	for key in data:
		if not key is String or key.is_empty() or data[key] != true:
			return false
	return true


static func _timers(frame: Dictionary) -> bool:
	if not Tick.valid_motion(frame.get("motion")) or not frame.get("cooldowns") is Dictionary:
		return false
	for until in frame.cooldowns.values():
		if not _counter(until):
			return false
	return true


static func _actor(actor: Dictionary, meta: Dictionary) -> bool:
	if not actor.get("weapons") is Array or actor.weapons.is_empty():
		return false
	for weapon in actor.weapons:
		if not weapon is Dictionary or not _defs.weapons_by_id.has(weapon.get("id")):
			return false
	return actor.get("character_id", meta.character_id) == meta.character_id \
		and _defs.characters_by_id.has(actor.get("char_id")) and actor.get("arena_id") == meta.start_arena_id \
		and actor.get("difficulty_id") in Route.Difficulty.ORDER and actor.get("rng_seed") is int \
		and actor.rng_seed == meta.seed and actor.get("rng_state") is int and actor.get("cult") is Dictionary \
		and actor.get("wave") is int and actor.wave > 0 and _counter(actor.get("gold")) \
		and actor.get("v") == 2 and _counter(actor.get("cicada_uses"))


static func _route_matches(world: Dictionary, route: Array) -> bool:
	if not world.get("rooms") is Dictionary or not world.get("groups") is Dictionary or not world.get("camps") is Array \
			or not world.get("gate_by_cell") is Dictionary or not world.get("layouts") is Dictionary:
		return false
	# X0 explicitly supplies just the three D3 candidates. A chapter cannot
	# silently lose its last group(s) and still look like a valid prefix.
	var placed: int = world.groups.size()
	if placed not in [2, Route.DungeonState.ROOMS_PER_CHAPTER]:
		return false
	var expected := {}
	var locks := {}
	var count := 0
	for item in route:
		if item.depth > placed:
			break
		if not expected.has(item.depth):
			expected[item.depth] = []
		expected[item.depth].append(item.id)
		count += 1
		var room = world.rooms.get(item.id)
		if not room is Dictionary or room.get("gate_id") != item.id + ":gate" \
				or not room.get("has_lock", true) is bool or not room.get("spawn_cells") is Array \
				or not room.get("site") is String or not world.layouts.has(room.get("layout")) \
				or not room.get("gate") is Dictionary or not room.gate.has_all(["layout", "x", "y"]) \
				or room.gate.layout != room.layout or not room.get("inside") is Dictionary or not room.get("outside") is Dictionary:
			return false
		for key in item:
			if room.get(key) != item[key]:
				return false
		if room.has("cells"):
			if not (room.cells is Array or room.cells is Dictionary) or room.cells.is_empty():
				return false
		elif placed != 2 or not room.get("bounds") is Dictionary:
			return false
		if not Gates.contains(room, room.inside):
			return false
		if placed != 2:
			if not room.get("has_lock") is bool or not _counter(room.get("retry")) \
					or not room.get("entry_cells") is Array or room.inside not in room.entry_cells \
					or room.get("entry") != (room.outside if room.has_lock else room.inside):
				return false
			for cell in room.entry_cells:
				if not cell is Dictionary or not Gates.contains(room, cell):
					return false
		if Gates.has_lock(room):
			var key := Gates.Grid.cell_key(room.gate)
			if locks.has(key):
				return false
			locks[key] = room.gate_id
	return world.groups == expected and world.rooms.size() == count and world.gate_by_cell == locks


static func _services(p: Dictionary, world: Dictionary) -> bool:
	if not p.get("services") is Dictionary or p.services.size() > p.trail.size():
		return false
	for id in p.services:
		if not id is String or id not in p.trail or not world.rooms.has(id):
			return false
		var pattern: RegEx = _service_ids.get(world.rooms[id].room_type)
		var entries := Gates.claims(p.services, id)
		if pattern == null or entries.is_empty() or (p.services[id] is Array and \
				(entries.size() < 2 or world.rooms[id].room_type != "shop_room")):
			return false
		for i in entries.size():
			var option = entries[i]
			if not option is String or pattern.search(option) == null or entries.find(option) != i:
				return false
	return true


static func _loot(s: Dictionary, world: Dictionary) -> bool:
	var journal: Dictionary = s.journal
	var ground = journal.get("ground", {})
	if not ground is Dictionary:
		return false
	if journal.has("hunt"):
		if not journal.hunt is Dictionary:
			return false
		for key in ["xp", "mortal", "spirit"]:
			if not _counter(journal.hunt.get(key)):
				return false
	for key in journal.picked_sources:
		if key.begins_with("field:") or key.ends_with(":find"):
			var point: Dictionary = world.get("finds", {}).get(key, {})
			if point.is_empty() or (point.room_id != "" and not s.rooms.attempts.has(point.room_id)):
				return false
	var quotas := {}
	for key in ground:
		var drop = ground[key]
		if not key is String or journal.picked_sources.has(key) or not drop is Dictionary \
				or drop.get("room_id") not in s.rooms.trail or not Field.valid(drop.get("pos")):
			return false
		var room: Dictionary = world.rooms[drop.room_id]
		if room.room_type in Route.DungeonState.SAFE_POOL or drop.pos.band != world.layouts[room.layout].band \
				or not World.locate({"world": world, "pos": drop.pos}).found:
			return false
		if drop.get("kind") == "rough":
			var encounter := Gates.encounter_id(s, room.id, s.rooms.attempts[room.id])
			if not key.begins_with(encounter + ":object:") or not drop.get("stone") is Dictionary:
				return false
			continue
		if drop.get("kind") != "gold" or not _counter(drop.get("val")):
			return false
		if not quotas.has(room.id):
			quotas[room.id] = Route.quota(room, s.actor.difficulty_id)
		var q: Dictionary = quotas[room.id]
		var index := int(key.get_slice(":", 1))
		if index < 0 or index >= q.total + int(q.has_boss) or key != "%s:%d:0" % [room.id, index]:
			return false
		if q.has_boss and index == mini(RoomSpawn.OPENING, q.total):
			if drop.val != Adapter.BOSS_GOLD:
				return false
		elif drop.val not in [1, 2] or (index < q.elites and drop.val != 2):
			return false
	return true


static func _progress(s: Dictionary, world: Dictionary) -> bool:
	var p: Dictionary = s.rooms
	var c: Dictionary = s.combat
	if p.size() != 5 or not p.get("trail") is Array or not p.get("picked") is String \
			or not p.get("attempts") is Dictionary or not _counter(p.get("revision")) \
			or c.get("status") not in ["idle", "active", "won", "retreat", "defeat"] \
			or c.get("character_id", s.character_id) != s.character_id or not c.get("checkpoint") is Dictionary \
			or not c.get("resolved_ids") is Dictionary or not c.get("cleared_nests") is Dictionary \
			or not c.get("entities") is Array or not c.get("projectiles") is Array or not c.get("drops") is Array:
		return false
	var cleared: Dictionary = c.cleared_nests
	var active: bool = c.status == "active"
	if active and (p.picked.is_empty() or not c.get("last_command_id") is String or c.last_command_id.is_empty()):
		return false
	var path: Array = p.trail.duplicate()
	if not p.picked.is_empty():
		path.append(p.picked)
	if path.size() > world.groups.size() or p.attempts.size() != path.size() or not _services(p, world):
		return false
	var last_battle := ""
	var battle_results := 0
	var safe_count := 0
	# A tick crossing records its frame ID. Each entry (including a retry)
	# and each purchase therefore needs a distinct durable command.
	var commands := Gates.service_count(p.services)
	for i in path.size():
		var id = path[i]
		if not id is String or id not in world.groups.get(i + 1, []) or path.find(id) != i:
			return false
		var count = p.attempts.get(id)
		if not count is int or count < 1 or count > c.resolved_ids.size() + 1:
			return false
		var room: Dictionary = world.rooms[id]
		commands += count
		if room.room_type in Route.DungeonState.SAFE_POOL:
			# RM.enter + RM.settle are one transaction. A safe area has no
			# pending, failed or repeated attempt and never replaces A4's record.
			if count != 1 or i >= p.trail.size():
				return false
			safe_count += 1
			continue
		last_battle = id
		for attempt in range(1, count + 1):
			var encounter := "%s:%s:%d" % [s.character_id, id, attempt]
			var outcome = c.resolved_ids.get(encounter)
			if attempt == count and i < p.trail.size():
				if outcome != "won" or cleared.get(id) != encounter:
					return false
			elif active and id == p.picked and attempt == count:
				if c.resolved_ids.has(encounter):
					return false
				continue
			elif outcome not in ["retreat", "defeat"]:
				return false
			if s.journal.events.get(encounter + ":" + outcome) != true:
				return false
			battle_results += 1
	var resolved := battle_results + safe_count
	if battle_results != c.resolved_ids.size() or cleared.size() != p.trail.size() - safe_count \
			or s.journal.commands.size() < commands or p.revision != 2 * resolved + int(active) + Gates.service_count(p.services):
		return false
	for event in s.journal.events:
		var outcome: String = event.rsplit(":", true, 1)[-1]
		if outcome in ["won", "retreat", "defeat"] and c.resolved_ids.get(event.trim_suffix(":" + outcome)) != outcome:
			return false
	if not _settlement(s, world):
		return false
	if not active and (not c.projectiles.is_empty() or c.get("shockwaves", []) != [] or c.get("arena", {}) != {}):
		return false
	if c.status == "idle":
		return path.is_empty() and c.get("encounter_id", "") == "" and c.get("room_id", "") == "" \
			and c.get("nest_id", "") == "" and c.entities.is_empty() and c.drops.is_empty() and not c.has("spawn")
	if last_battle.is_empty() or (c.status == "won") != p.picked.is_empty():
		return false
	var current := Gates.encounter_id(s, last_battle, p.attempts[last_battle])
	if c.get("room_id") != last_battle or c.get("nest_id") != last_battle or c.get("encounter_id") != current \
			or (not active and c.resolved_ids.get(current) != c.status):
		return false
	if c.status != "won":
		return true
	return _won(c, world.rooms[last_battle], s.actor.difficulty_id)


static func _settlement(s: Dictionary, world: Dictionary) -> bool:
	var receipt = s.journal.get("settlement", {})
	var p: Dictionary = s.rooms
	if not receipt is Dictionary or receipt.is_empty() != p.trail.is_empty():
		return false
	if receipt.is_empty():
		return true
	var room: Dictionary = world.rooms[p.trail.back()]
	var safe: bool = room.room_type in Route.DungeonState.SAFE_POOL
	var encounter := Gates.encounter_id(s, room.id, p.attempts[room.id])
	if receipt.get("room_id") != room.id or receipt.get("encounter_id") != encounter or receipt.get("safe", false) != safe \
			or receipt.get("room_type", room.room_type) != room.room_type \
			or receipt.get("difficulty_id", s.actor.difficulty_id) != s.actor.difficulty_id:
		return false
	if receipt.has("economy"):
		if receipt.economy != 2 or receipt.has("clear_gold") or receipt.has("collected_gold") \
				or not receipt.get("net_gold") is int:
			return false
		for key in ["xp", "net_mortal", "net_spirit", "picked_gold", "upkeep"]:
			if not _counter(receipt.get(key)) or (safe and receipt[key] != 0):
				return false
		if safe and receipt.net_gold != 0:
			return false
	else:
		# Read-only compatibility with pre-field receipts. Never replay their
		# payout or rewrite the player's existing inventory on load.
		var legacy := Route.DungeonState.new()
		legacy.chapter = room.chapter
		legacy.room = room.depth
		legacy.room_type = room.room_type
		if receipt.get("clear_gold") != legacy.clear_gold_reward():
			return false
		if safe and (receipt.get("net_gold") != receipt.clear_gold or receipt.get("collected_gold") != 0):
			return false
	if safe:
		for key in ["xp", "picked_gold", "upkeep"]:
			if receipt.get(key) != 0:
				return false
		if p.picked.is_empty() and s.journal.picked_gold != 0:
			return false
	return _upgrades(receipt.get("pending_upgrades", []), s.actor, p.picked.is_empty())


# A later battle may already have granted XP. Only the most recent settlement
# at rest must mirror the exact pending counts; the queue head keeps its ID.
static func _upgrades(pending: Variant, actor: Dictionary, at_rest: bool) -> bool:
	if not pending is Array or not _counter(actor.get("level")):
		return false
	var index := 0
	for kind in ["levelup", "insight"]:
		var count = actor.get("pending_levelups" if kind == "levelup" else "insight_pending_levels")
		var choices = actor.get("levelup_choices" if kind == "levelup" else "insight_offers")
		if not _counter(count) or count > actor.level or not choices is Array:
			return false
		if index >= pending.size() or not pending[index] is Dictionary or pending[index].get("kind") != kind:
			if at_rest and count > 0:
				return false
			continue
		var group: Dictionary = pending[index]
		index += 1
		if not _counter(group.get("count")) or group.count == 0 or group.count > count \
				or (at_rest and group.count != count) or group.get("choices") != choices \
				or not group.get("option_ids") is Array or group.option_ids.size() != choices.size():
			return false
		var prefix := "%s:%d:" % [kind, actor.level - count + 1]
		if kind == "levelup" and (choices.is_empty() or group.has("skip_id")):
			return false
		if kind == "insight" and group.get("skip_id") != prefix + "skip":
			return false
		for i in choices.size():
			var choice = choices[i]
			if kind == "levelup":
				if not Services._valid_stat(choice):
					return false
				choice = choice.stat
			elif not choice is String or not _defs.paths.names.has(choice):
				return false
			if not group.option_ids[i] is String or group.option_ids[i] != prefix + choice \
					or group.option_ids.find(group.option_ids[i]) != i:
				return false
	return index == pending.size()


static func _won(c: Dictionary, room: Dictionary, difficulty: String) -> bool:
	if not c.entities.is_empty():
		return false
	for drop in c.drops:
		if not drop is Dictionary or drop.get("kind") in ["gold", "rough"]:
			return false
	var q := Route.quota(room, difficulty)
	# Compact X0 wins have no queue. A final victory always needs proof of
	# both the last escort and the separate, difficulty-scaled boss.
	if not c.has("spawn"):
		return not q.has_boss and not c.has("next_uid") and c.get("boss", false) == false
	if not Adapter.valid_records(c):
		return false
	var queue: Dictionary = c.spawn
	return c.get("boss") == q.has_boss and c.get("difficulty_id") == difficulty and c.get("wave") == q.wave \
		and c.get("site") == room.site and c.get("region_id") == room.arena_id and c.next_uid > q.total + int(q.has_boss) \
		and queue.cursor == q.total and queue.get("left") == 0 and queue.get("elites_left") == 0 \
		and queue.get("max_alive") == q.max_alive and queue.get("interval") == q.spawn_interval \
		and queue.get("rng_state") is int and queue.get("waiting", false) == false \
		and queue.get("boss_pending") == false and queue.boss_spawned == q.has_boss \
		and queue.get("boss_defeated") == q.has_boss and queue.get("boss", false) == q.has_boss \
		and queue.get("boss_hp", 0) == q.boss_hp


static func _position(frame: Dictionary, world: Dictionary, combat: Dictionary, opening := false) -> bool:
	var nav: Dictionary = frame.nav
	var terrain: Dictionary = frame.terrain
	var p: Dictionary = frame.rooms
	if not Field.valid(nav.get("pos")) or nav.get("last_camp") not in world.camps \
			or not nav.get("seen") is Dictionary or not nav.get("marks") is Array or not nav.get("ropes") is Dictionary \
			or not _counter(terrain.get("revision")) or not terrain.get("edits") is Dictionary \
			or not terrain.get("bridges") is Dictionary or frame.water.get("gate") not in ["west", "down", "broken"] \
			or not frame.water.get("cells", {}) is Dictionary:
		return false
	for key in ["levels", "reservoirs", "ice", "charge"]:
		if not frame.water.get(key) is Dictionary:
			return false
	if frame.water.has("flow"):
		var flow = frame.water.flow
		if not flow is Dictionary or not flow.get("route") is Array or not Field.number(flow.get("pressure")) \
				or not flow.get("wheel") is bool or not flow.get("tracks") is bool:
			return false
	var here := World.locate({"world": world, "pos": nav.pos})
	if not here.found or here.site != nav.get("site"):
		return false
	var view := {"world": world, "terrain": terrain, "water": frame.water, "rooms": p, "combat": combat}
	if not _terrain(view):
		return false
	if combat.get("status") == "active":
		var room: Dictionary = world.rooms[p.picked]
		if not _battle_cell(view, room, here, opening):
			return false
		if opening and (here.site != room.site or (Gates.has_lock(room) and (here.cell != room.inside or nav.pos != here.center))):
			return false
	elif not Gates.can_land(view, here.cell):
		return false
	return _foot(view, nav.pos, Gates.FOOT_RADIUS)


# A2 only digs brittle rock. Neither a bridge nor a fictitious edit can turn
# a physical lock, a reserved marker or a wall inside the envelope into floor.
static func _terrain(view: Dictionary) -> bool:
	var t: Dictionary = view.terrain
	if t.edits.is_empty() and t.bridges.is_empty():
		return true
	var grid := Terrain.Grid.new()
	if t.revision == 0 or not grid.load_state(view, {}):
		return false
	for key in t.edits.keys() + t.bridges.keys():
		if not key is String or grid.reserved.has(key):
			return false
		var parts: PackedStringArray = key.split(":")
		if parts.size() != 3 or not parts[1].is_valid_int() or not parts[2].is_valid_int():
			return false
		var cell := grid.cell({"layout": parts[0], "x": int(parts[1]), "y": int(parts[2])})
		if cell.is_empty() or Terrain.Grid.key(cell) != key:
			return false
		var raw := grid.raw(cell)
		if t.edits.has(key) and (raw != "+" or t.edits[key] not in [".", "v"]):
			return false
		if t.bridges.has(key) and (t.bridges[key] not in ["temporary", "crust"] \
				or t.edits.get(key, raw) not in [".", "~"]):
			return false
	return true


static func _foot(view: Dictionary, pos: Dictionary, radius: float) -> bool:
	var body := Terrain.resolve("sweep", view, {"from": pos, "to": pos, "radius": radius})
	return body.ok and not body.value.hit


static func _battle_cell(view: Dictionary, room: Dictionary, here: Dictionary, opening: bool) -> bool:
	if not here.found or here.layout != room.layout:
		return false
	if Gates.has_lock(room):
		return Gates.contains(room, here.cell)
	# The checkpoint belongs inside the selected area. During pursuit the
	# whole layout is available except for other, still-locked areas.
	return (not opening or Gates.contains(room, here.cell)) and Gates.can_land(view, here.cell)


static func _battle(s: Dictionary, world: Dictionary, opening := false) -> bool:
	var frame: Dictionary = s.journal.opener if opening else s
	var c: Dictionary = s.combat.checkpoint.opening if opening else s.combat
	var room: Dictionary = world.rooms[frame.rooms.picked]
	var view := {"meta": s.meta, "world": world, "nav": frame.nav, "rooms": frame.rooms,
		"difficulty_id": frame.actor.difficulty_id, "combat": c, "terrain": frame.terrain, "water": frame.water}
	var hp = frame.hp if opening else s.journal.hp
	# Validate record shapes before passing the untrusted frame to R4's live
	# identity, UID and quota checks. A gap is legal while reinforcements remain.
	if c.get("status") != "active" or not c.get("boss") is bool or not c.get("rewound") is bool \
			or c.get("difficulty_id") != frame.actor.difficulty_id or not c.get("wave") is int \
			or frame.actor.get("wave") != c.wave or c.get("hp") != hp \
			or not Field.number(c.get("elapsed")) or c.elapsed < 0 or not c.get("arena") is Dictionary \
			or not _flags(c.get("hit_commands")) or not c.get("used_paths") is Array \
			or not c.get("hit_move_ids") is Array:
		return false
	if opening:
		if c.get("checkpoint") != {} or not RoomSpawn.valid_opening(view, c):
			return false
	elif not Adapter.valid_records(c) or not RoomSpawn.valid(view, c):
		return false
	# The adapter synthesizes an arena only at the opening. Losing its sidecar
	# later would silently reset aiming, cooldowns and other simulated state.
	if c.arena.is_empty():
		if c.elapsed != 0:
			return false
	elif c.arena.get("v") != 1 or c.arena.get("wave") != c.wave or c.arena.get("hp") != hp \
			or not c.arena.get("visual_rng_state") is int or c.arena.get("player_dead") != false \
			or c.arena.get("wave_over") != false or not c.arena.get("event_state") is Dictionary \
			or c.arena.event_state.get("arena_id") != c.region_id:
		return false
	# R4 checks unique sources within the drop array. X also records contact
	# pickups in the journal, so they must no longer be waiting on the floor.
	for drop in c.drops:
		var source: String = drop.id
		if drop.has_all(["spawn_index", "drop_index"]):
			source = "%s:%d:%d" % [room.id, drop.spawn_index, drop.drop_index]
		if s.journal.picked_sources.has(source):
			return false
	var events: Dictionary = c.arena.get("event_state", {})
	if RoomSpawn.remaining(c) == 0 and events.get("wild_gu", {}).get("fleeing", []).is_empty():
		return false
	for enemy in c.entities:
		var here := World.locate({"world": world, "pos": enemy.pos})
		if not _battle_cell(view, room, here, opening) or not _foot(view, enemy.pos, Field.foot_radius(enemy.radius)):
			return false
		var home := World.locate({"world": world, "pos": enemy.home})
		if not home.found or not home.standable or home.center != enemy.home or home.cell not in room.spawn_cells \
				or not Gates.contains(room, home.cell):
			return false
	return true


static func _opening(s: Dictionary, world: Dictionary) -> bool:
	var c: Dictionary = s.combat
	var cp: Dictionary = c.checkpoint
	var o: Dictionary = s.journal.opener
	var hero: Dictionary = _defs.characters_by_id[s.actor.char_id]
	if c.rewound != s.journal.events.has(c.encounter_id + ":rewind") \
			or (c.rewound and s.actor.cicada_uses == 0):
		return false
	var available: bool = not c.rewound and s.actor.cicada_uses < 2 and "cicada" in hero.get("mechanisms", [])
	if not available:
		return cp.is_empty() and o.is_empty()
	for key in ["actor", "nav", "rooms", "terrain", "water"]:
		if not o.get(key) is Dictionary:
			return false
	if not cp.get("opening") is Dictionary or cp.get("checkpoint_id") != c.encounter_id + ":opening" \
			or o.get("checkpoint_id") != cp.checkpoint_id or cp.get("uses") != s.actor.cicada_uses \
			or not _actor(o.actor, s.meta) or o.actor.char_id != s.actor.char_id or o.actor.cicada_uses != cp.uses \
			or o.actor.difficulty_id != s.actor.difficulty_id or not _positive(o.get("hp")) \
			or not _timers(o) or not _counter(o.get("tick")) or o.tick > s.meta.tick or o.rooms != s.rooms \
			or o.actor.gold != s.journal.room_gold or o.get("room_gold") != o.actor.gold or o.get("picked_gold") != 0 \
			or not _flags(o.get("picked_sources")) or not s.journal.picked_sources.has_all(o.picked_sources.keys()):
		return false
	for part in [c, cp, o, cp.opening]:
		if part.get("character_id") != s.character_id or part.get("encounter_id") != c.encounter_id:
			return false
	# Rewind may remove pickups from this encounter only. Omitting a source
	# from an earlier room in the opener would let that receipt disappear.
	for source in s.journal.picked_sources:
		if not o.picked_sources.has(source) and not source.begins_with(c.room_id + ":") \
				and not source.begins_with(c.encounter_id + ":object:"):
			return false
	if cp.opening.get("resolved_ids") != c.resolved_ids or cp.opening.get("cleared_nests") != c.cleared_nests \
			or not _position(o, world, cp.opening, true) or not _battle(s, world, true):
		return false
	# Nothing but a successful reinforcement advances the room-local stream.
	return c.spawn.cursor != cp.opening.spawn.cursor or c.spawn.rng_state == cp.opening.spawn.rng_state


# A valid older snapshot must not undo a locked branch or mint a second award.
static func follows(before: Dictionary, after: Dictionary) -> bool:
	var a: Dictionary = before.rooms
	var b: Dictionary = after.rooms
	if before.meta.start_arena_id != after.meta.start_arena_id or before.actor.difficulty_id != after.actor.difficulty_id \
			or b.revision < a.revision or (b.revision == a.revision and b != a) \
			or b.trail.slice(0, a.trail.size()) != a.trail \
			or not a.get("services") is Dictionary or not b.get("services") is Dictionary:
		return false
	var added := Gates.service_count(b.services) - Gates.service_count(a.services)
	if added < 0 or added > b.revision - a.revision:
		return false
	for id in a.services:
		var prior := Gates.claims(a.services, id)
		if Gates.claims(b.services, id).slice(0, prior.size()) != prior:
			return false
	var old_ground: Dictionary = before.journal.get("ground", {})
	var ground: Dictionary = after.journal.get("ground", {})
	for key in old_ground:
		if not after.journal.picked_sources.has(key) and ground.get(key) != old_ground[key]:
			return false
	for key in ground:
		if not old_ground.has(key) and ground[key].room_id in a.trail:
			return false
	for id in a.attempts:
		if b.attempts.get(id, 0) < a.attempts[id]:
			return false
	if not after.journal.commands.has_all(before.journal.commands.keys()) \
			or not after.journal.events.has_all(before.journal.events.keys()) \
			or after.actor.cicada_uses < before.actor.cicada_uses:
		return false
	var sources: Dictionary = before.journal.picked_sources
	if before.combat.status == "active":
		var rewind: String = before.combat.encounter_id + ":rewind"
		var same_fight: bool = after.combat.status == "active" and before.combat.encounter_id == after.combat.encounter_id
		if same_fight and after.combat.next_uid < before.combat.next_uid:
			return false
		if not before.journal.events.has(rewind) and after.journal.events.has(rewind):
			# Only the first rewind of this attempt may undo contact pickups.
			# A later F5 with rewound=true must preserve the new timeline too.
			if before.journal.opener.is_empty() or after.actor.cicada_uses <= before.actor.cicada_uses:
				return false
			sources = before.journal.opener.picked_sources
		elif same_fight and (before.journal.opener != after.journal.opener \
				or before.combat.checkpoint != after.combat.checkpoint or after.combat.elapsed < before.combat.elapsed \
				or after.combat.spawn.cursor < before.combat.spawn.cursor \
				or (before.combat.spawn.boss_defeated and not after.combat.spawn.boss_defeated)):
			return false
	# A retry shares the room's drop IDs with the previous attempt. Its new
	# checkpoint must already include the sources banked before re-entry.
	if not after.journal.opener.is_empty() and before.combat.get("encounter_id") != after.combat.encounter_id \
			and not after.journal.opener.picked_sources.has_all(sources.keys()):
		return false
	return after.journal.picked_sources.has_all(sources.keys())
