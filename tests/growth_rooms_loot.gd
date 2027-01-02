extends "res://tests/growth_rooms_save.gd"

# Reuse the save suite's isolated slots, real entry, lightning and cold-read
# helpers. Position the traveler between checks; all claims go through X.
const PACK := "field:surface3:2:1"
const SHOP := "c1.r04.a"
const FORGE := "c1.r07.a"


func _run() -> void:
	folder = "user://growth/loot-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	if check(defs.load_all(), "definitions"):
		_field()
		_ground()
		_mine()
		_revisit()
		_legacy_receipt()
	print("GROWTH_ROOMS_LOOT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _start(name: String, stage: String) -> ShortWriteSession:
	var game := ShortWriteSession.new(defs, folder.path_join(name))
	game.cut = false
	var image: Dictionary = F.sample(stage, defs).save
	if not check(_request(name, "create", {"snapshot": image}).ok and game.resume(F.ROLE).ok, name):
		return null
	return game


func _at(game: Session, pos: Dictionary) -> void:
	var here := game.dispatch("A1", "locate", {"pos": pos})
	game.state.nav = game.state.nav.merged({"site": here.value.site, "pos": pos}, true)


func _search(game: Session, id: String, command: String) -> Dictionary:
	return game.dispatch("RM", "search", {"find_id": id, "character_id": F.ROLE,
		"expected_revision": game.state.rooms.revision}, command)


func _field() -> void:
	var game := _start("field", "well")
	if game == null:
		return
	var s := game.state
	var count := 0
	for point in s.world.finds.values():
		var here: Dictionary = game.dispatch("A1", "locate", {"pos": point.pos}).value
		check(game.dispatch("A2", "query", {"cell": here.cell}).value.walkable, "walkable " + point.id)
		if point.room_id.is_empty():
			count += 1
			check(not s.world.rooms.values().any(func(r): return Gates.contains(r, here.cell)), "free bank " + point.id)
		else:
			check(Gates.contains(s.world.rooms[point.room_id], here.cell), "inside selected room " + point.id)
	check(count == 6 and s.world.finds.has(PACK), "six independent finds on three layers")
	check(_search(game, PACK, "pack").code == "blocked" and _search(game, F.MINE + ":find", "remote").code == "blocked"
		and _search(game, "free", "fake").code == "bad_input", "distance, access, unknown ID")
	_at(game, s.world.finds[PACK].pos)
	var old := game._character(s).duplicate(true)
	game.cut = true
	check(not _search(game, PACK, "pack").ok and game._character(game.state) == old and game.revision == 0
		and _request("field", "load").value.character.journal == old.journal, "short write rolls back pack and source")
	game.cut = false
	var found := _search(game, PACK, "pack")
	if not check(found.ok and game.state.actor.gold == old.actor.gold + 6 and game.state.actor.xp == old.actor.xp
			and game.state.actor.refinement.materials.mortal == old.actor.refinement.materials.mortal + 1
			and game.state.rooms == old.rooms and game.state.journal.picked_sources.has(PACK), "pack without a battle: " + found.code):
		return
	check(_reload(game, "field pack") and _search(game, PACK, "pack").value.get("duplicate", false)
		and _search(game, PACK, "again").code == "already_claimed" and game.revision == 1, "one pack per traveler")
	for point in s.world.finds.values():
		if point.room_id.is_empty() and point.id != PACK:
			_at(game, point.pos)
			check(_search(game, point.id, point.id).ok and _reload(game, point.id), "bank find " + point.id)
	check(game.state.actor.gold == 60 and game.state.actor.refinement.materials.mortal == 10
		and game.state.actor.refinement.materials.spirit == old.actor.refinement.materials.spirit + 3
		and game.state.rooms.trail.is_empty(), "all outdoor rewards, no room progress")


func _ground() -> void:
	var game := _start("ground", "fork")
	if game == null:
		return
	var key: String = game.state.journal.ground.keys().front()
	_at(game, game.state.journal.ground[key].pos)
	var before := game._character(game.state).duplicate(true)
	check(game.step().ok and game.state.journal.ground == before.journal.ground, "standing still does not sweep drops")
	var stationary := game._character(game.state).duplicate(true)
	game.cut = true
	check(not game.step(Vector2.RIGHT).ok and game._character(game.state) == stationary
		and game.revision == 0, "short write rolls back walking and gathering together")
	game.cut = false
	var walk := game.step(Vector2.RIGHT)
	var now := game._character(game.state).duplicate(true)
	var gold := 0
	for id in before.journal.ground:
		if not now.journal.ground.has(id):
			gold += before.journal.ground[id].val
			check(now.journal.picked_sources.has(id), "durable source " + id)
	check(walk.ok and gold > 0 and now.journal.ground.size() > 0 and walk.value.get("field_gold") == gold
		and now.actor.gold == before.actor.gold + gold and now.actor.xp == before.actor.xp
		and now.journal.settlement == before.journal.settlement, "nearby drops only, no second XP payment: " + walk.code)
	check(_reload(game, "walk") and game.step(Vector2.LEFT).ok and game.state.actor.gold == now.actor.gold,
		"walking back after resume cannot pay twice")
	var bad := before.duplicate(true)
	bad.journal.ground[key].val = 999
	check(not Snapshot.validate(bad).ok, "reject inflated coin")
	bad = before.duplicate(true)
	bad.journal.picked_sources[key] = true
	check(not Snapshot.validate(bad).ok, "reject a claimed coin on the ground")
	bad = before.duplicate(true)
	bad.journal.ground.erase(key)
	check(not Snapshot.follows(before, bad) and not Snapshot.follows(bad, before), "no lost or invented ground loot")


func _mine() -> void:
	var game := _start("mine", "fork")
	if game == null or not _enter(game, game.state.world.rooms[F.MINE]):
		return
	var id := F.MINE + ":find"
	var start := game.state
	var point: Dictionary = start.world.finds[id]
	_at(game, point.pos)
	var first := _search(game, id, "mine")
	if not check(first.ok and game.state.actor.gold == start.actor.gold + 18 and game.state.combat.status == "active"
			and game.state.journal.picked_gold == 0 and _reload(game, "mine before kills"), "mine during battle " + first.code):
		return
	var lethal := game._begin(game.state, "lethal")
	lethal.next.journal.hp = 0.0
	var rewind := game._commit(lethal, {})
	if not check(rewind.ok and game.state.combat.rewound and game.state.actor.gold == start.actor.gold
			and not game.state.journal.picked_sources.has(id) and game.save().ok and _reload(game, "ore rewind"),
			"rewind restores both the vein and the wallet"):
		return
	_at(game, point.pos)
	check(_search(game, id, "mine").value.get("duplicate", false) and _search(game, id, "mine-again").ok,
		"only a fresh interaction can mine on the restored timeline")
	var enemy: Dictionary = game.state.combat.entities.front()
	var earned := 10 if enemy.is_elite else 5
	for i in 40:
		if game.state.combat.entities.size() < 4 or not _hit(game, [enemy.id]):
			break
	var s := game.state
	check(s.journal.hunt.xp == earned and s.actor.xp == start.actor.xp + earned and s.actor.gold == start.actor.gold + 18
		and s.journal.picked_sources.has(F.MINE + ":0:hunt"), "first environmental kill pays without victory")
	var leave := game.dispatch("RM", "retreat", {"expected_revision": s.rooms.revision, "confirmed": true}, "withdraw")
	if not check(leave.ok and _reload(game, "withdraw") and game.state.actor.gold == s.actor.gold
			and game.state.actor.xp == s.actor.xp, "withdraw preserves earned rewards"):
		return
	if not _enter(game, s.world.rooms[F.MINE]):
		return
	_at(game, point.pos)
	check(_search(game, id, "third-mine").code == "already_claimed", "no ore reset on retry")
	for i in 40:
		if game.state.combat.entities.size() < 4 or not _hit(game, [game.state.combat.entities.front().id]):
			break
	check(game.state.actor.xp == s.actor.xp and game.state.journal.hunt.xp == 0
		and game.state.actor.refinement.materials == s.actor.refinement.materials, "no second kill payment")


func _buy(game: Session, id: String, option: String, command: String) -> Dictionary:
	return game.dispatch("RM", "service", {"room_id": id, "option_id": option, "character_id": F.ROLE,
		"expected_revision": game.state.rooms.revision}, command)


func _revisit() -> void:
	var game := _start("shop", "fork")
	if game == null:
		return
	var world: Dictionary = game.state.world
	var box := F.RELIC + ":find"
	var spring := SHOP + ":find"
	for depth in range(2, 8):
		var room: Dictionary = world.rooms[world.groups[depth][0]]
		if depth == 4:
			game.state.journal.hp = 1.0
		var gold: int = game.state.actor.gold
		if not _enter(game, room) or (game.state.combat.status == "active" and not _clear(game)):
			return
		if depth == 2:
			check(not game.state.journal.picked_sources.has(box), "winning does not open the chest")
		if depth == 4:
			check(game.state.journal.hp == 1 and game.state.actor.gold == gold, "shop visit neither heals nor pays")
			_at(game, world.finds[spring].pos)
			check(_search(game, spring, "heal").ok and game.state.journal.hp > 1
				and _search(game, spring, "heal-again").code == "already_claimed", "one explicit spring use")
			check(_buy(game, SHOP, "material:mortal", "one").ok, "first purchase")
		if depth == 5:
			_at(game, world.finds[box].pos)
			var previous := game.state
			check(_search(game, box, "chest").ok and game.state.actor.gold == previous.actor.gold
				and game.state.actor.refinement.materials.mortal == previous.actor.refinement.materials.mortal + 2
				and game.state.actor.refinement.materials.spirit == previous.actor.refinement.materials.spirit + 1
				and _reload(game, "old chest"), "treasure comes from opening on a later visit")
			_at(game, world.finds["field:ferry4:14:1"].pos)
			check(_search(game, "field:ferry4:14:1", "funds").ok, "mine to fund the return visit")
			_at(game, world.finds[spring].pos)
			var before := game._character(game.state).duplicate(true)
			var paid := _buy(game, SHOP, "material:spirit", "two")
			var now := game._character(game.state)
			check(paid.ok and now.actor.gold == before.actor.gold - 22 and now.actor.refinement.materials.spirit
				== before.actor.refinement.materials.spirit + 1 and now.rooms.services[SHOP] == ["material:mortal", "material:spirit"]
				and Snapshot.follows(before, now) and _reload(game, "revisited shop"), "later purchase in first shop: " + paid.code)
			check(_buy(game, SHOP, "material:mortal", "repeat").code == "already_claimed", "stock remains sold")
		if depth == 7:
			var before := game.state
			var result := _buy(game, FORGE, "forge:spirit", "forge")
			check(result.ok and game.state.actor.refinement.materials.spirit == before.actor.refinement.materials.spirit - 1
				and game.state.actor.compute_stats().max_hp == before.actor.compute_stats().max_hp + 3
				and _reload(game, "forge") and _buy(game, FORGE, "forge:rare", "repeat-forge").code == "already_claimed",
				"found materials can be used at the forge: " + result.code)


func _legacy_receipt() -> void:
	var image: Dictionary = F.sample("fork", defs).save.duplicate(true)
	image.journal.erase("ground")
	image.journal.erase("hunt")
	image.journal.picked_sources = {}
	for i in 10:
		image.journal.picked_sources["%s:%d:0" % [F.FIRST, i]] = true
	var bill: Dictionary = image.journal.settlement
	bill.erase("economy")
	bill.merge({"clear_gold": 21, "collected_gold": 8, "net_gold": 29, "xp": 28}, true)
	image.actor.gold = 59
	var game := Session.new(defs, folder.path_join("legacy"))
	if check(_request("legacy", "create", {"snapshot": image}).ok and game.resume(F.ROLE).ok, "pre-field room save"):
		check(game.state.actor.gold == 59 and game.state.journal.get("ground", {}).is_empty(), "old money kept, no re-drop")
		_at(game, game.state.world.finds[PACK].pos)
		check(_search(game, PACK, "fresh").ok and game.state.actor.gold == 65 and _reload(game, "old + new"),
			"new exploration works on old saves without replaying the bill")
