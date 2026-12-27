extends SceneTree

const Journey = preload("res://rules/run/journey.gd")
const Catalog = preload("res://rules/catalog.gd")
const Pilot = preload("res://tools/pilot.gd")
const Save = preload("res://adapters/save.gd")
const FILE := "user://continuity-test.tmp"
var defs := Catalog.new()
var failures := 0
var checkpoints := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	check(defs.load_content(),"catalog")
	_compare("waves","moon",109)
	_compare("route","body",110)
	var file := FileAccess.open(FILE,FileAccess.WRITE)
	file.store_32(2000)
	file.store_32(4)
	file.close()
	var run := Journey.new(defs)
	var before := run.snapshot()
	check(not Save.read(run,FILE) and before == run.snapshot(),"truncated save leaves state untouched")
	DirAccess.remove_absolute(FILE)
	print("CONTINUITY checkpoints=",checkpoints," failures=",failures)
	quit(int(failures > 0))

func _compare(mode: String, profile: String, seed_value: int) -> void:
	var a := Journey.new(defs,mode,seed_value)
	var b := Journey.new(defs,mode,seed_value)
	var pilot := Pilot.new(profile)
	var saw_dash := false
	var saw_hit := false
	var previous := ""
	for frame in 70000:
		if a.phase == "end":
			break
		var key := "%s-%d" % [a.phase,a.round_no]
		var checkpoint := key != previous or frame % 671 == 0
		previous = key
		if not saw_hit and not a.fight.blade.is_empty() and not a.fight.blade.hits.is_empty():
			checkpoint = true
			saw_hit = true
		if not saw_dash:
			for foe in a.fight.enemies:
				if foe.kind == "crown" and foe.phase == "dash":
					checkpoint = true
					saw_dash = true
		if checkpoint:
			checkpoints += 1
			var next := Journey.new(defs)
			if not Save.write(b,FILE) or not Save.read(next,FILE) or next.snapshot() != a.snapshot():
				check(false,"%s failed to resume at %d, %s" % [mode,frame,key])
				return
			b = next
		pilot.play(a)
		pilot.play(b)
	check(a.result == "survived" and a.snapshot() == b.snapshot(),mode+" final state")
	check(saw_dash,mode+" saved in boss dash")
	if mode == "waves":
		check(saw_hit,"saved between piercing hits")
		check(a.forge.history.size() == 2 and not a.forge.history[0].success and a.forge.history[1].success,"failed, repaired, repurchased, succeeded")
		check(b.fight.roster.ids("moon_radiance").size() == 1 and b.fight.roster.ids("little_light").is_empty(),"single output")
	print(mode," result=",b.result," hp=",b.fight.hero.hp," kills=",b.fight.kills)
