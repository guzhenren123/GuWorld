extends SceneTree

const Catalog = preload("res://rules/catalog.gd")
const Journey = preload("res://rules/run/journey.gd")
const Guide = preload("res://app/guide.gd")
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	var defs := Catalog.new()
	check(defs.load_content(),"base content")
	var pending := Catalog.new()
	var rows := defs.entries.values().duplicate(true)
	rows.back().erase("source")
	check(not pending.register_all(rows) and pending.entries.is_empty(),"missing source aborts batch")
	rows = defs.entries.values().duplicate(true)
	rows[0].name = " "
	check(not pending.register_all(rows) and pending.entries.is_empty(),"missing display name")
	var saved: Dictionary = defs.offers.little_light
	defs.offers.erase("little_light")
	check(not defs._references_valid(),"recipe cannot be reached")
	defs.offers.little_light = saved
	var extra: Dictionary = defs.entries.little_light.duplicate(true)
	extra.id = "support_fixture"
	extra.name = "测试辅助"
	check(defs.register_all([extra]),"second support without rules changes")
	defs.offers[extra.id] = {"id":extra.id,"name":extra.name,"price":1,"bundle":1,"source":"test"}
	check(defs._references_valid(),"extended catalog")
	var run := Journey.new(defs,"route")
	run.fight.stones = 6
	check(run.supplies.purchase(extra.id),"second support purchased")
	run.fight.roster.assisted = true
	var power := run.fight.roster.blade_spec()
	check(power.uids == [1,2] and power.power == 64,"second support participates")
	run.supplies.grant("little_light",1)
	check(run.fight.roster.blade_spec() == power,"shared limit")
	var replay := Journey.new(defs,"short")
	check(replay.restore(run.snapshot()) and replay.snapshot() == run.snapshot(),"same save format")
	var guide := Guide.new()
	guide.observe(run,false)
	check(guide.seen.has("gu/support_fixture") and guide._entries(defs).size() == 11,"discovery and catalog")
	var bad: Dictionary = run.snapshot()
	bad.fight.roster.items[2].owner = 99
	check(not replay.restore(bad) and replay.snapshot() == run.snapshot(),"foreign owner")
	bad = run.snapshot()
	bad.supplies.stock.petals = -9
	check(not replay.restore(bad) and replay.snapshot() == run.snapshot(),"invalid inventory")
	print("CONTENT failures=",failures)
	quit(int(failures > 0))
