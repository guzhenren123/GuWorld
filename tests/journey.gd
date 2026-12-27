extends SceneTree

const Catalog = preload("res://rules/catalog.gd")
const Journey = preload("res://rules/run/journey.gd")
const Save = preload("res://adapters/save.gd")
var defs := Catalog.new()
var failures := 0

func check(ok: bool, title: String) -> void:
	if not ok:
		failures += 1
		push_error(title)

func _initialize() -> void:
	check(defs.load_content(),"definitions")
	match_inputs()
	phases()
	retreat()
	persist()
	print("JOURNEY failures=", failures)
	quit(int(failures > 0))

func match_inputs() -> void:
	var a := Journey.new(defs,"short",17)
	var b := Journey.new(defs,"waves",101)
	for i in 1600:
		if i % 137 == 0:
			check(b.restore(a.snapshot()),"fight restore %d" % i)
		var direction := Vector2.RIGHT.rotated(i / 70.0)
		var input := {"cast":true,"fist":true,"support":i % 215 == 0}
		a.tick(direction,input)
		b.tick(direction,input)
		if i % 60 == 0:
			check(a.snapshot() == b.snapshot(),"fixed replay %d" % i)
	check(a.fight.stats.damage > 0 and a.snapshot() == b.snapshot(), "replay dealt damage")
	var invalid := a.snapshot()
	invalid.warning = {"kind":"other","pos":Vector2.ZERO,"due":invalid.elapsed}
	check(not b.restore(invalid) and b.snapshot() == a.snapshot(),"atomic invalid field")
	invalid = a.snapshot()
	invalid.content = "other"
	check(not b.restore(invalid) and b.snapshot() == a.snapshot(),"content version")

func finish_round(run) -> void:
	run.elapsed = run.duration() - 1
	if run.node().goal == "exit":
		run.fight.pos = Journey.EXIT
	run.tick(Vector2.ZERO)

func phases() -> void:
	var run := Journey.new(defs,"route",7)
	check(not run.choose(-1) and not run.action("heal") and not run.depart(), "phase gates")
	for i in 12:
		check(run.phase == "route" and run.round_no == i+1,"route number")
		check(run.choose(i%3) and not run.choose(0),"single node")
		check(not run.action("buy","wine"),"no mid-battle shopping")
		finish_round(run)
		if run.phase == "camp":
			var before := run.snapshot()
			run.tick(Vector2.RIGHT,{"cast":true})
			check(run.snapshot() == before, "camp clock stopped")
			check(run.depart() and not run.depart(),"depart once")
	check(run.result == "survived" and run.records.size() == 12, "route completion")
	var trial := Journey.new(defs)
	var camps := 0
	for i in 4:
		finish_round(trial)
		if trial.phase == "camp":
			camps += 1
			trial.depart()
	check(camps == 1 and trial.result == "survived" and trial.supplies.days == 4,"short camp")
	var waves := Journey.new(defs,"waves")
	for i in 20:
		finish_round(waves)
		if waves.phase == "camp":
			waves.depart()
	check(waves.records.size() == 20 and waves.phase == "end","challenge completion")

func retreat() -> void:
	var run := Journey.new(defs,"route")
	run.round_no = 12
	run.choose(1)
	run.fight.pos = Journey.EXIT
	run.tick(Vector2.ZERO)
	check(run.phase == "fight" and run.warning.kind == "crown", "early exit locked")
	run.fight.pos = Vector2.ZERO
	run.elapsed = run.duration() - 1
	run.tick(Vector2.ZERO)
	check(run.result == "stranded","missed retreat")
	var death := Journey.new(defs,"short")
	for i in 1500:
		death.tick(Vector2.ZERO)
	check(death.result == "defeat" and death.fight.last_hurt.killed,"cause of death")

func persist() -> void:
	var run := Journey.new(defs,"short",7)
	finish_round(run)
	finish_round(run)
	run.fight.stones = 20
	run.fight.aperture.stage = 4
	var path := "user://journey-test.tmp"
	var replay := Journey.new(defs,"route",555)
	check(Save.write(run,path) and Save.read(replay,path),"camp disk")
	var offer := run.forge.preview("moon_merge",[1,2,3])
	check(run.refine(offer) and replay.refine(offer),"same investment")
	check(run.snapshot() == replay.snapshot() and not run.refine(offer),"reload no reroll")
	check(Save.write(run,path) and Save.read(replay,path) and not replay.refine(offer),"commit persisted")
	var bad := run.snapshot()
	bad.fight.roster.items[3] = {"uid":3,"kind":"little_light","owner":1,"hunger":0,"injured":false,"vital":false}
	check(not replay.restore(bad) and replay.snapshot() == run.snapshot(),"reject restored consumed support")
	bad = run.snapshot()
	bad.history[0].roll += 1
	check(not replay.restore(bad) and replay.snapshot() == run.snapshot(),"verify deterministic roll")
	DirAccess.remove_absolute(path)
