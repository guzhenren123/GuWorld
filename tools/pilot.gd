extends RefCounted

# Deterministic player policy. Uses only exposed run state and player actions.
const ROUTES := {
	"moon":[0,0,1,0,0,1,1,0,0,0,1,0],
	"wine":[1,1,1,1,1,1,1,1,1,1,1,0],
	"body":[2,2,2,0,2,2,2,0,0,2,0,0]
}
var build: String

func _init(profile: String):
	build = profile

func choose(run) -> void:
	run.choose(ROUTES[build][run.round_no-1])

func _buy_to(run, kind: String, count: int) -> void:
	while run.fight.roster.ids(kind).size() < count:
		if not run.action("buy",kind):
			break

func camp(run) -> void:
	var f = run.fight
	var owned = f.roster
	var bag = run.supplies
	while run.action("trade"):
		pass
	while f.hero.hp <= 70 and run.action("heal"):
		pass
	if build == "moon" and owned.items[owned.main].kind == "moonlight":
		_buy_to(run,"little_light",2)
	elif build == "wine":
		_buy_to(run,"liquor",1)
		if f.aperture.stage == 4 and f.stones >= 6:
			_buy_to(run,"jade_skin",1)
	elif build == "body":
		_buy_to(run,"white_boar",1)
		_buy_to(run,"jade_skin",1)
	for key in bag.shortages(4):
		while bag.shortages(4).has(key) and run.action("buy",key):
			pass
	run.action("feed")
	run.action("repair")
	for i in (4 if build == "wine" else 2):
		if f.aperture.stage >= 4:
			break
		if build == "wine":
			while run.action("purify"):
				pass
		if not run.action("train"):
			if run.action("restore"):
				if build == "wine":
					while run.action("purify"):
						pass
				run.action("train")
	if build == "moon" and f.aperture.stage == 4:
		for i in 2:
			var support: Array = owned.ids("little_light")
			if support.size() < 2:
				break
			var offer: Dictionary = run.forge.preview("moon_merge",[owned.main,support[0],support[1]],true)
			if not run.refine(offer) or run.forge.history.back().success:
				break
			run.action("repair")
			_buy_to(run,"little_light",2)
	if f.aperture.current <= 240:
		run.action("restore")
	if build == "wine":
		while run.action("purify"):
			pass
	run.depart()

func play(run) -> void:
	if run.phase == "route":
		choose(run)
		return
	if run.phase == "camp":
		camp(run)
		return
	var controls := decide(run)
	run.tick(controls[0],controls[1])

func decide(run) -> Array:
	var f = run.fight
	var target: Dictionary = f.nearest()
	var goal: String = run.node().goal
	var destination := Vector2.ZERO
	var leaving: bool = goal == "exit" and run.duration() - run.elapsed <= 20 * 60
	if leaving:
		destination = run.EXIT
	elif not run.points.is_empty() and goal != "exit" and run.progress < run.target:
		destination = run.points[0]
	var move: Vector2 = f.pos.direction_to(destination) if f.pos.distance_to(destination) > 12 else Vector2.ZERO
	var danger := false
	var distance := INF
	if not target.is_empty():
		distance = f.pos.distance_to(target.pos)
		var to: Vector2 = f.pos.direction_to(target.pos)
		if distance < 62:
			move = -to
		elif distance < 110:
			move = to.orthogonal()
		elif move == Vector2.ZERO:
			move = to
		for enemy in f.enemies:
			if enemy.phase not in ["windup","dash"]:
				continue
			if enemy.kind == "wolf":
				if f.pos.distance_to(enemy.pos) < 65:
					move = enemy.pos.direction_to(f.pos)
					danger = true
				continue
			var offset: Vector2 = f.pos - enemy.pos
			if absf(offset.cross(enemy.dir)) < 45 and offset.dot(enemy.dir) > -30:
				var side: Vector2 = enemy.dir.orthogonal()
				move = side if side.dot(offset) > 0 else -side
				var next: Vector2 = run.Foes.inside(f.pos + move * 65,run.Foes.HERO_RADIUS)
				var needed: float = run.Foes.STATS[enemy.kind].radius + run.Foes.HERO_RADIUS + 3
				if (next - enemy.pos).dot(move) < needed:
					move = -move
				danger = true
	if leaving:
		move = f.pos.direction_to(destination)
	var budget := 2 if f.aperture.stage == 4 else (10 if build == "wine" else 7)
	var drawing: bool = f.aperture.current < 95 and f.stones > budget and distance > 270 and not danger and not leaving
	var use_blade: bool = not target.is_empty() and f.blade.is_empty() and target.phase != "dash"
	if use_blade and target.kind != "crown":
		use_blade = distance > 74 and target.hp > 20 and (build != "body" or distance > 165)
	var command := {"support":build == "moon" and not f.roster.assisted and not f.roster.ids("little_light").is_empty(),
		"guard":danger and build in ["body","wine"], "cast":use_blade, "fist":true,
		"reserve":build in ["body","wine"] and not f.reserve,"draw":drawing}
	return [Vector2.ZERO if drawing else move,command]
