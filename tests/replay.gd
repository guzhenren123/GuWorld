extends SceneTree

const Catalog = preload("res://rules/catalog.gd")
const Journey = preload("res://rules/run/journey.gd")
const Replay = preload("res://adapters/replay.gd")
const Save = Replay.Save
const Pilot = preload("res://tools/pilot.gd")
const Field = preload("res://app/field.gd")
const PATH := "user://replay-test.tmp"
var defs := Catalog.new()
var pilot := Pilot.new("moon")
var run: Journey
var recorder := Replay.new()
var field := Field.new()
var failures := 0
var started := 0
var realtime := false
var count := 0
var hit_events := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	check(defs.load_content(),"catalog")
	realtime = "--realtime" in OS.get_cmdline_user_args()
	run = Journey.new(defs,"short",42)
	started = Time.get_ticks_msec()
	if not realtime:
		while run.phase != "end" and count < 18000:
			_step()
		_finish()

func _physics_process(_delta: float) -> bool:
	if realtime:
		_step()
		if run.phase == "end" or count >= 18000:
			realtime = false
			_finish()
	return false

func _step() -> void:
	if run.phase == "camp":
		pilot.camp(run)
	var command := pilot.decide(run)
	recorder.before(run,command[0],command[1])
	run.tick(command[0],command[1])
	count += 1
	field.observe(run,true)
	for event in run.fight.events:
		if event.type == "hit":
			hit_events += 1
	if run.phase != "fight" or run.round_no != recorder.initial.round_no:
		recorder.after(run,false)
		_verify_round()
		recorder = Replay.new()

func _verify_round() -> void:
	var copy := Replay.new()
	var before := run.snapshot()
	check(Save.write_data(recorder.recording(),PATH),"write replay")
	var data: Variant = Save.read_data(PATH)
	var ok := copy.start(defs,data)
	check(ok,"load replay")
	if ok:
		var no_fx := Field.new()
		for i in copy.total:
			copy.advance()
			no_fx.observe(copy.playback,false)
		check(no_fx.effects.is_empty() and copy.matched(),"same outcome with no effects")
		check(run.snapshot() == before,"original untouched")
		data.changes[0][1] = Vector2.INF
		check(not copy.start(defs,data),"invalid input")
	DirAccess.remove_absolute(PATH)
	print("Replay round ",recorder.initial.round_no," frames=",recorder.total," damage=",run.fight.stats.damage," hp=",run.fight.hero.hp)

func _finish() -> void:
	check(count == 18000 and run.records.size() == 4 and run.result == "survived","complete sample")
	check(hit_events > 0 and run.fight.stats.damage > 0,"nonzero hits")
	print("REPLAY frames=",count," hits=",hit_events," wall_ms=",Time.get_ticks_msec()-started," failures=",failures)
	quit(int(failures > 0))
