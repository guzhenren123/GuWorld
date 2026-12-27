extends SceneTree

const Catalog = preload("res://rules/catalog.gd")
const Session = preload("res://rules/run/session.gd")
const Save = preload("res://adapters/save.gd")
var failures := 0

func check(ok: bool, title: String) -> void:
	if not ok:
		failures += 1
		push_error(title)

func _initialize() -> void:
	var defs := Catalog.new()
	check(defs.load_content(), "content")
	check(not defs.load_content(), "duplicates")
	var run := Session.new(defs)
	var other := Session.new(defs)
	check(run.snapshot() == other.snapshot(), "seed")
	var manual := Session.new(defs)
	manual.enemy = Vector2.RIGHT * 300
	check(manual.attack(true, Vector2.UP) and manual.wolf.hp == 60, "launch")
	for frame in 18:
		manual.tick(Vector2.ZERO)
	check(manual.blade.is_empty() and manual.wolf.hp == 60 and manual.aperture.current == 340, "miss")
	var replay := Session.new(defs)
	for i in 4:
		check(run.attack(true), "valid cast")
		check(not run.attack(true), "cooldown")
		check(replay.restore(run.snapshot()), "restore flight")
		for j in 24:
			replay.tick(Vector2.ZERO)
			run.tick(Vector2.ZERO)
		check(replay.snapshot() == run.snapshot(), "flight replay")
	check(run.aperture.current == 40 and not run.attack(true), "fifth cast")
	check(other.aperture.current == 440 and run.kills == 2, "ownership")
	var path := "user://core-test.tmp"
	check(Save.write(other,path) and Save.write(run,path) and Save.read(other,path), "disk")
	DirAccess.remove_absolute(path)
	check(run.snapshot() == other.snapshot(), "roundtrip")
	var bad := run.snapshot()
	bad.current = -1
	check(not run.restore(bad) and run.snapshot() == other.snapshot(), "invalid save")
	for i in 240:
		run.tick(Vector2.ZERO)
	check(run.hero.hp < 100 and run.attack(false), "bite and melee")
	other.tick(Vector2.ONE)
	check(other.pos.length() > 0, "movement")
	for i in 1000:
		run.tick(Vector2.ZERO)
	check(run.hero.hp == 0 and not run.attack(false), "death")
	print("RESULT failures=", failures)
	quit(int(failures > 0))


