extends SceneTree

const Catalog = preload("res://rules/catalog.gd")
const Session = preload("res://rules/run/session.gd")
const Supplies = preload("res://rules/economy/supplies.gd")
const Forge = preload("res://rules/refinement/forge.gd")
var defs := Catalog.new()
var failures := 0

func check(ok: bool, title: String) -> void:
	if not ok:
		failures += 1
		push_error(title)

func _initialize() -> void:
	check(defs.load_content(), "catalog")
	food()
	cultivate()
	accelerate()
	merge()
	print("CAMP failures=", failures)
	quit(int(failures > 0))

func food() -> void:
	var run := Session.new(defs,7,false)
	var pack := Supplies.new(run)
	run.stones = 8
	pack.grant("little_light",2)
	pack.grant("white_boar",1)
	pack.grant("liquor",1)
	check(pack.purchase("wine") and pack.purchase("meat") and pack.purchase("petals"), "bundle purchase")
	check(pack.daily() == {"petals":6,"wine":1,"meat":1}, "both supports fed")
	pack.travel(2)
	check(run.strength == 4 and run.roster.items[1].hunger == 0 and run.roster.items[2].hunger == 1, "priority and growth")
	pack.travel(2)
	check(pack.stock.wine == 0 and run.strength == 8 and run.roster.blade_spec().is_empty(), "dormancy")
	check(pack.purchase("petals") and pack.supplement() and pack.stock.petals == 4, "resupply")
	check(not pack.supplement() and run.strength == 8, "no double feeding")
	var other := Supplies.new(Session.new(defs,7,false))
	check(other.restore(pack.snapshot()) and other.snapshot() == pack.snapshot(), "supply snapshot")
	run.stones = 0
	var snapshot := pack.snapshot()
	check(not pack.purchase("jade") and pack.snapshot() == snapshot, "failed trade")
	for i in 240:
		run.tick(Vector2.ZERO)
	check(pack.days == 4 and pack.stock.petals == 4, "separate clocks")

func cultivate() -> void:
	var run := Session.new(defs,7,false)
	var pack := Supplies.new(run)
	run.stones = 16
	check(not pack.purify(), "liquor required")
	pack.grant("liquor",1)
	pack.grant("jade_skin",1)
	var sea := run.aperture
	check(pack.purify() and sea.current == 430 and sea.refined == 90 and sea.stage == 0, "shared capacity")
	check(sea.spend(100) and sea.current == 345 and sea.refined == 5, "pay pure first")
	check(sea.spend(100) and sea.refined == 0 and sea.current == 245, "mixed single payment")
	run.reserve = true
	check(sea.uses(100,run.reserved()) == 1, "reserve display")
	check(run.attack(true,Vector2.RIGHT), "first cast with reserve")
	for i in 24:
		run.tick(Vector2.ZERO)
	check(not run.attack(true,Vector2.RIGHT) and run.protect() and sea.current == 65, "reserve actually available")
	run.spawn("wolf",Vector2.RIGHT * 32)
	for i in 25:
		run.tick(Vector2.ZERO)
	check(run.hero.hp == 98 and run.stats.blocks == 6, "guard damage")
	check(pack.refill() and pack.train() and pack.refill() and pack.train() and not pack.train(), "camp training limit")
	pack.training = 0
	check(pack.refill() and pack.train() and pack.refill() and pack.train() and sea.rank() == 2, "rank two")
	check(sea.capacity == 440 and sea.refined == 0 and not pack.train(), "capacity unchanged")

func accelerate() -> void:
	var run := Session.new(defs,7,false)
	var bag := Supplies.new(run)
	run.stones = 16
	bag.grant("liquor",1)
	for i in 4:
		if i >= 2:
			check(not bag.train(),"extra advancement requires refined essence")
		while bag.purify():
			pass
		check(bag.train(),"wine can accelerate cultivation")
		if run.aperture.current < 200:
			bag.refill()
	check(run.aperture.stage == 4 and bag.training == 4, "rank two in first camp")
	while bag.purify():
		pass
	check(bag.purifications <= 12,"meditation time cap")

func merge() -> void:
	var successes := 0
	var losses := 0
	for seed_value in 30:
		var run := Session.new(defs,7,false)
		var pack := Supplies.new(run)
		var forge := Forge.new(pack,seed_value)
		run.stones = 12
		run.aperture.stage = 4
		pack.grant("little_light",2)
		var owned := run.roster
		owned.items[1].vital = true
		var bad := forge.preview("moon_merge",[1,2,2])
		var before := run.snapshot()
		var initial := forge.rng.state
		check(not forge.commit(bad) and run.snapshot() == before and forge.rng.state == initial, "reject repeated uid")
		var offer := forge.preview("moon_merge",[1,2,3])
		check(forge.commit(offer) and run.stones == 9 and not forge.commit(offer), "one payment")
		if forge.history.back().success:
			successes += 1
			check(owned.items.size() == 1 and owned.items[4].vital and owned.main == 4, "upgrade preserves bond")
			check(run.attack(true,Vector2.RIGHT) and run.blade.source == "moon_radiance", "result usable")
		else:
			losses += 1
			check(owned.items[1].injured and owned.items[1].vital and owned.ids("little_light") == [2], "failure protection")
			check(pack.repair() and pack.purchase("little_light") and forge.commit(forge.preview("moon_merge",[1,2,4],true)), "recover and retry")
	check(successes > 0 and losses > 0, "both outcomes")
