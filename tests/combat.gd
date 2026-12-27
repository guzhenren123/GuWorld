extends SceneTree

const Catalog = preload("res://rules/catalog.gd")
const Session = preload("res://rules/run/session.gd")
const Foes = Session.Foes
var defs := Catalog.new()
var failures := 0

func check(ok: bool, title: String) -> void:
	if not ok:
		failures += 1
		push_error(title)

func _initialize() -> void:
	check(defs.load_content(), "content")
	test_assistance()
	test_hits()
	test_dodge()
	test_recovery()
	test_guigu_feel()
	test_old()
	print("COMBAT failures=", failures)
	quit(int(failures > 0))

func test_assistance() -> void:
	var run := Session.new(defs, 4, false)
	var owned := run.roster
	var plain := owned.blade_spec()
	var first := owned.acquire("little_light")
	owned.assisted = true
	var boosted := owned.blade_spec()
	check(boosted.power == plain.power + 32 and boosted.cost == plain.cost + 25, "one contributor")
	var second := owned.acquire("little_light")
	check(first != second and boosted == owned.blade_spec(), "two instances, one charge")
	owned.items[first].injured = true
	check(owned.blade_spec().uids == [1,second], "skip injured")
	owned.items[first].injured = false
	run.aperture.current = 124
	var before := run.snapshot()
	check(not run.attack(true, Vector2.RIGHT) and run.snapshot() == before, "combined fee atomic")
	run.aperture.current = 125
	check(run.attack(true, Vector2.RIGHT) and run.aperture.current == 0, "full exact payment")
	owned.assisted = false
	check(run.blade.power == 64 and run.blade.uids == [1,first], "cast snapshot")
	var replay := Session.new(defs, 0, false)
	check(replay.restore(run.snapshot()) and replay.snapshot() == run.snapshot(), "detached in-flight replay")
	var bad := run.snapshot()
	bad.roster.items[first].uid = second
	check(not replay.restore(bad) and replay.snapshot() == run.snapshot(), "reject duplicate")
	bad = run.snapshot()
	bad.blade.power = 9999
	check(not replay.restore(bad) and replay.snapshot() == run.snapshot(), "reject changed damage")
	var extra: Dictionary = defs.entries.little_light.duplicate(true)
	extra.id = "test_only"
	extra.target = "missing"
	check(not defs.register_all([extra]), "missing reference")
	extra.target = "moonlight"
	extra.limit = 2
	check(not defs.register_all([extra]), "inconsistent group")
	extra.limit = 1
	check(defs.register_all([extra]), "data-only addition")
	owned.acquire(extra.id)
	owned.assisted = true
	check(owned.blade_spec() == boosted, "same-group extension")

func test_hits() -> void:
	var run := Session.new(defs, 4, false)
	var far := run.spawn("wolf", Vector2(220,0))
	var mid := run.spawn("leaper", Vector2(150,0))
	var near := run.spawn("wolf", Vector2(75,0))
	run.roster.acquire("little_light")
	run.roster.assisted = true
	check(run.attack(true), "assisted cast")
	for i in 15:
		run.tick(Vector2.ZERO)
	check(near.hp == 0 and mid.hp == 12 and far.hp == 60 and run.kills == 1, "nearest two only")
	check(run.last_hit.target == mid.id and run.last_hit.uids == [1,2], "attribution")
	check(Foes.contact(Vector2(-24, 0), Vector2(24, 0), 1) < 1, "swept collision")
	run.clear_field()
	run.aperture.current = 0
	var front := run.spawn("wolf", Vector2(55,0))
	var rear := run.spawn("wolf", Vector2(-55,0))
	check(run.attack(false,Vector2.RIGHT) and front.hp == 60, "no essence, windup")
	for i in Session.FIST_WINDUP:
		run.tick(Vector2.ZERO)
	check(front.hp == 45 and rear.hp == 60 and run.pos.x > 0, "directional sweep and step")
	check(not run.attack(false), "recovery window")

func test_dodge() -> void:
	for dodge in [false,true]:
		var run := Session.new(defs, 4, false)
		var foe := run.spawn("leaper",Vector2(-150,0))
		run.tick(Vector2.ZERO)
		var end: Vector2 = foe.end
		check(foe.phase == "windup" and end.x > 0, "lock before pounce")
		for i in 70:
			run.tick(Vector2.UP if dodge else Vector2.ZERO)
		check(foe.phase == "rest" and foe.pos.is_equal_approx(end), "follow telegraph")
		check(run.hero.hp == (100 if dodge else 87), "sidestep or one hit per dash")
	var boss_run := Session.new(defs, 4, false)
	var boss := boss_run.spawn("crown",Vector2(-150,0))
	for i in 250:
		boss_run.tick(Vector2.ZERO)
	check(boss.leg == 3 and boss.phase == "rest" and boss_run.hero.hp == 46, "three legs then recovery")

func test_recovery() -> void:
	for mode in ["A","B"]:
		var run := Session.new(defs,1,false)
		run.regen = mode
		run.aperture.current = 0
		run.spawn("wolf",Vector2(110,0))
		for i in 60:
			run.tick(Vector2.ZERO)
		check(run.aperture.current == (0 if mode == "A" else 6),"combat recovery "+mode)
		run.clear_field()
		for i in 180:
			run.tick(Vector2.ZERO)
		check(run.aperture.current >= 10, "out of combat "+mode)
	var draw := Session.new(defs,1,false)
	draw.stones = 1
	draw.aperture.current = 40
	for i in 89:
		draw.tick(Vector2.ZERO,{"draw":true})
	draw.tick(Vector2.RIGHT,{"draw":true})
	check(draw.absorb == 0 and draw.aperture.current == 40 and draw.stones == 1,"interrupted draw")
	for i in 90:
		draw.tick(Vector2.ZERO,{"draw":true})
	check(draw.aperture.current == 240 and draw.stones == 0, "draw once")
	for full in [false,true]:
		var blocked := Session.new(defs,1,false)
		blocked.aperture.current = 440 if full else 0
		blocked.stones = 1 if full else 0
		blocked.spawn("wolf",Vector2(48,0))
		blocked.tick(Vector2.ZERO,{"draw":true,"fist":true})
		check(not blocked.swing.is_empty(),"unavailable draw does not block melee")
	var foe := draw.spawn("leaper",Vector2(42,0))
	foe.phase = "rest"
	foe.time = 60
	var origin: Vector2 = draw.pos
	draw.attack(false)
	for i in 5:
		draw.tick(Vector2.LEFT)
	check(draw.pos.x < origin.x and foe.hp == 49,"retreat counter")

func test_guigu_feel() -> void:
	# Multi-projectile parallel flight (moon_radiance range 445, cooldown 22 -> 23 frames flight)
	var run := Session.new(defs, 7, false)
	run.aperture.stage = 4
	run.aperture.current = 440
	var rad := run.roster.acquire("moon_radiance")
	run.roster.main = rad
	run.roster.selected = rad
	check(run.attack(true, Vector2.RIGHT), "first radiance")
	for i in 22:
		run.tick(Vector2.ZERO)
	check(run.blades.size() == 1 and run.attack(true, Vector2.RIGHT), "second projectile while first still in flight")
	check(run.blades.size() == 2, "two projectiles parallel")
	var copy := Session.new(defs, 0, false)
	check(copy.restore(run.snapshot()) and copy.snapshot() == run.snapshot(), "multi-blade snapshot roundtrip")
	# Independent melee cooldown does not get blocked by blade cooldown
	check(run.cooldown > 0 and run.attack(false, Vector2.RIGHT), "right-click melee independent from gu cooldown")
	# Hotbar 1..0 slot switching: attack gu, support toggle, guard selection -> left click casts guard
	var hot := Session.new(defs, 9, false)
	var ll := hot.roster.acquire("little_light")
	var js := hot.roster.acquire("jade_skin")
	var bar := hot.roster.hotbar()
	check(bar == [1, ll, js], "hotbar ordered by uid")
	hot.tick(Vector2.ZERO, {"slot":1})
	check(hot.roster.active_uid() == ll and hot.roster.assisted, "slot 2 toggles support")
	hot.tick(Vector2.ZERO, {"slot":2})
	check(hot.roster.active_uid() == js, "slot 3 selects jade_skin")
	hot.tick(Vector2.ZERO, {"cast":true, "aim":Vector2.RIGHT})
	check(hot.guard > 0 and hot.blades.is_empty(), "left click triggers selected guard gu")
	hot.tick(Vector2.ZERO, {"slot":0})
	check(hot.roster.active_uid() == 1, "slot 1 switches back to moonlight")
	# Space dash burst movement + brief evade window + input buffer
	var ev := Session.new(defs, 11, false)
	var foe := ev.spawn("wolf", Vector2(36, 0))
	for i in 20:
		ev.tick(Vector2.ZERO)
	var before_dash := ev.pos
	ev.tick(Vector2.UP, {"dash":true, "dash_dir":Vector2.UP})
	for i in 5:
		ev.tick(Vector2.ZERO)
	check(ev.hero.hp == 100 and ev.pos.y < before_dash.y - 30.0, "space dash burst and evade")
	check(ev.dash_cd > 0, "dash cooldown active")
	# Knockback on hit
	var kb := Session.new(defs, 12, false)
	var target := kb.spawn("wolf", Vector2(52, 0))
	var start_x: float = target.pos.x
	kb.attack(false, Vector2.RIGHT)
	for i in Session.FIST_WINDUP:
		kb.tick(Vector2.ZERO)
	check(target.hp == 45 and target.pos.x > start_x, "melee knockback")

func test_old() -> void:
	var run := Session.new(defs)
	var old := {"version":1,"hp":91,"wolf":44,"pos":Vector2(700,0),"enemy":Vector2(550,0),
		"current":340,"bite":0,"cooldown":22,"rng":12,"kills":3,"kind":"moonlight",
		"blade":{"dir":Vector2.LEFT,"left":320.0,"pos":Vector2(660,0)}}
	check(run.restore(old) and run.kills == 3 and run.hero.hp == 91, "v1 migration")
	for i in 10:
		run.tick(Vector2.ZERO)
	check(run.wolf.hp == 12 and run.aperture.current == 340, "v1 projectile")
