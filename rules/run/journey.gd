extends RefCounted

const Session = preload("res://rules/run/session.gd")
const Supplies = preload("res://rules/economy/supplies.gd")
const Forge = preload("res://rules/refinement/forge.gd")
const Foes = Session.Foes
const RULES_VERSION := 3
const BUILD := "0.2.0"
const MODES := {
	"short":{"name":"山寨试炼","rounds":4,"seconds":75,"camp":2},
	"route":{"name":"青茅山行程","rounds":12,"seconds":90,"camp":4},
	"waves":{"name":"二十波挑战","rounds":20,"seconds":45,"camp":4},
	"lab":{"name":"旧版练习场","rounds":1,"seconds":0,"camp":1}
}
const GOALS := {"hunt":"猎杀狼群","hold":"守住隘口","gather":"收集药篓","exit":"撤离"}
const SECTIONS := ["学堂与山寨","山野与商队","狼潮与撤离"]
const ZONE_RADIUS := 76.0
const PICKUP_RADIUS := 36.0
const EXIT := Vector2(425, 0)
const EXIT_RADIUS := 57.0
const EXIT_WINDOW := 25 * 60
const FIELDS := ["mode","run_seed","phase","round_no","choice","elapsed","progress","target",
	"points","warning","next_spawn","spawn_count","records","start_kills","result","rank_tick",
	"boss_tick","boss_kill","boss_hp","last_bonus","care_log"]

var catalog
var fight: Session
var supplies: Supplies
var forge: Forge
var route_rng := RandomNumberGenerator.new()
var loot_rng := RandomNumberGenerator.new()
var mode: String
var run_seed: int
var phase := "route"
var round_no := 1
var choice := -1
var elapsed := 0
var progress := 0
var target := 0
var points := []
var warning := {}
var next_spawn := 0
var spawn_count := 0
var records := []
var start_kills := 0
var result := ""
var rank_tick := -1
var boss_tick := -1
var boss_kill := -1
var boss_hp := -1
var last_bonus := false
var care_log := {}

func _init(defs, kind := "short", seed_value := 42, recovery := "B"):
	catalog = defs
	mode = kind
	run_seed = seed_value
	route_rng.seed = run_seed ^ 0x8d301
	loot_rng.seed = run_seed ^ 0x64ddc
	fight = Session.new(catalog, run_seed, mode == "lab")
	supplies = Supplies.new(fight)
	forge = Forge.new(supplies, run_seed)
	if mode == "lab":
		phase = "fight"
		return
	fight.regen = recovery
	fight.stones = 4
	supplies.grant("petals",24)
	if mode == "short":
		supplies.grant("little_light",2)
		fight.roster.assisted = true
	if mode != "route":
		choose(0)

func duration() -> int:
	return MODES[mode].seconds * 60

func final_round() -> bool:
	return round_no == MODES[mode].rounds

func section() -> String:
	if mode == "route":
		return SECTIONS[floori((round_no - 1) / 4.0)]
	return MODES[mode].name

func options() -> Array:
	if mode == "lab":
		return []
	if mode == "route":
		return catalog.routes[round_no - 1]
	var goals := ["hunt","gather","hold","hunt"]
	var goal: String = goals[(round_no - 1) % goals.size()]
	var label: String = "第 %02d 波" % round_no if mode == "waves" else ["月下试锋","采药归寨","守卫山门","狼群夜袭"][round_no-1]
	return [{"id":"%s_%d" % [mode,round_no],"name":label,"goal":goal,"days":1,
		"risk":1 + int(round_no > 2), "reward":{"stones":1,"petals":6}}]

func node() -> Dictionary:
	return options()[choice] if choice >= 0 else {}

func choose(index: int) -> bool:
	if phase != "route" or index < 0 or index >= options().size():
		return false
	choice = index
	phase = "fight"
	elapsed = 0
	progress = 0
	next_spawn = 0
	spawn_count = 0
	start_kills = fight.kills
	points.clear()
	warning.clear()
	fight.clear_field()
	match node().goal:
		"hunt":
			target = 6 + floori(duration() / 900.0) + floori(round_no / 3.0)
		"hold":
			target = 12 * 60
			points.append(Vector2(route_rng.randi_range(-180,180),route_rng.randi_range(-100,100)))
		"gather":
			target = 3
			for x in [-330,0,330]:
				points.append(Vector2(x,route_rng.randi_range(95,205) * (-1 if route_rng.randi_range(0,1) else 1)))
		"exit":
			target = 1
			points.append(EXIT)
	return true

func _plan_spawn() -> void:
	var boss: bool = final_round() and mode in ["route","waves"] and spawn_count == 0
	var risk: int = node().risk
	var level: float = (round_no - 1.0) / MODES[mode].rounds
	var fraction: float = 0.1 + level * 0.22 + (risk - 1) * 0.06
	var kind := "leaper" if fight.rng.randf() < fraction else "wolf"
	if mode == "short" and round_no == 1 and spawn_count < 4:
		kind = "wolf"
	if boss:
		kind = "crown"
	var at := Vector2.ZERO
	for i in 12:
		var side := fight.rng.randi_range(0,3)
		if side < 2:
			at = Vector2(465 if side == 0 else -465, fight.rng.randi_range(-235,235))
		else:
			at = Vector2(fight.rng.randi_range(-445,445), 245 if side == 2 else -245)
		if at.distance_to(fight.pos) >= 280:
			break
	warning = {"kind":kind,"pos":at,"due":elapsed + 54}
	spawn_count += 1
	var spacing := 230 - roundi(level * 100) - (risk - 1) * 16
	if mode == "waves":
		spacing -= 25
	if boss or boss_hp > 0:
		spacing += 60
	next_spawn = elapsed + maxi(70, spacing + fight.rng.randi_range(-22,22))

func _spawns() -> void:
	if not warning.is_empty() and elapsed >= warning.due:
		var foe := fight.spawn(warning.kind, warning.pos)
		if warning.kind == "crown":
			boss_tick = fight.clock
			boss_hp = foe.hp
		warning.clear()
	if warning.is_empty() and elapsed >= next_spawn and duration() - elapsed > 180 and fight.enemies.size() < 12:
		_plan_spawn()

func _objective() -> void:
	match node().goal:
		"hunt":
			progress = mini(target, fight.kills - start_kills)
		"hold":
			if fight.pos.distance_to(points[0]) <= ZONE_RADIUS:
				progress = mini(target, progress + 1)
		"gather":
			for point in points:
				if fight.pos.distance_to(point) <= PICKUP_RADIUS:
					points.erase(point)
					progress += 1
					break
		"exit":
			if duration() - elapsed <= EXIT_WINDOW and fight.pos.distance_to(EXIT) <= EXIT_RADIUS:
				progress = 1

func _record_damage() -> void:
	for event in fight.events:
		if event.type != "hit":
			continue
		if event.kind == "crown":
			boss_hp -= event.dealt
			if event.killed:
				boss_kill = fight.clock
		if event.killed and loot_rng.randi_range(1,5) == 1:
			supplies.pelts += 1

func tick(direction: Vector2, input := {}) -> void:
	if phase != "fight":
		return
	if mode != "lab":
		_spawns()
	fight.tick(direction,input)
	elapsed += 1
	_record_damage()
	if fight.hero.hp == 0:
		phase = "end"
		result = "defeat"
		return
	if mode == "lab":
		return
	_objective()
	if node().goal == "exit":
		if progress == 1:
			_finish()
		elif elapsed >= duration():
			phase = "end"
			result = "stranded"
	elif elapsed >= duration():
		_finish()

func _finish() -> void:
	var current := node()
	last_bonus = progress >= target and current.goal != "exit"
	if last_bonus:
		fight.stones += 1
		fight.hero.hp = mini(100, fight.hero.hp + 8)
	supplies.travel(current.days)
	for key in current.reward:
		var amount: int = current.reward[key]
		if key == "heal":
			fight.hero.hp = mini(100,fight.hero.hp + amount)
		else:
			supplies.grant(key,amount)
	records.append({"id":current.id,"name":current.name,"days":current.days,"bonus":last_bonus,
		"kills":fight.kills - start_kills,"ticks":elapsed,"hp":fight.hero.hp})
	fight.clear_field()
	warning.clear()
	if final_round():
		phase = "end"
		result = "survived"
		return
	fight.hero.hp = mini(100, fight.hero.hp + 10)
	fight.aperture.recover(100)
	if round_no % MODES[mode].camp == 0:
		phase = "camp"
		fight.hero.hp = mini(100, fight.hero.hp + 25)
		fight.aperture.recover(fight.aperture.capacity)
		supplies.training = 0
		supplies.purifications = 0
		care_log = supplies.missed.duplicate()
	else:
		_next()

func _next() -> void:
	round_no += 1
	choice = -1
	phase = "route"
	if mode != "route":
		choose(0)

func depart() -> bool:
	if phase != "camp":
		return false
	_next()
	return true

func action(key: String, arg := "") -> bool:
	if phase != "camp":
		return false
	match key:
		"buy": return supplies.purchase(arg)
		"heal": return supplies.heal()
		"restore": return supplies.refill()
		"repair": return supplies.repair()
		"trade": return supplies.trade()
		"purify": return supplies.purify()
		"feed": return supplies.supplement()
		"train":
			if not supplies.train():
				return false
			if fight.aperture.rank() == 2:
				rank_tick = fight.clock
			return true
		"support":
			fight.roster.assisted = not fight.roster.assisted
			return true
		"reserve":
			fight.reserve = not fight.reserve
			return true
	return false

func refine(proposal: Dictionary) -> bool:
	return phase == "camp" and forge.commit(proposal)

func snapshot() -> Dictionary:
	var data := {"version":RULES_VERSION,"content":catalog.revision,"fight":fight.snapshot(),
		"supplies":supplies.snapshot(),"route_rng":route_rng.state,"loot_rng":loot_rng.state,
		"forge_rng":forge.rng.state,"history":forge.history}
	for key in FIELDS:
		data[key] = get(key)
	return data.duplicate(true)

func _valid_progress() -> bool:
	if phase not in ["fight","camp","route","end"] or round_no < 1 or round_no > MODES[mode].rounds:
		return false
	if phase == "end":
		if result not in ["survived","defeat","stranded"] or (result == "survived" and not final_round()):
			return false
	elif result != "":
		return false
	if (result == "defeat") != (fight.hero.hp == 0):
		return false
	if mode == "lab":
		return phase in ["fight","end"] and choice == -1
	if phase == "route":
		if mode != "route" or choice != -1:
			return false
	elif choice < 0 or choice >= options().size():
		return false
	if phase == "camp" and (round_no % MODES[mode].camp != 0 or final_round()):
		return false
	var completed := round_no if phase == "camp" or result == "survived" else round_no - 1
	if records.size() != completed or elapsed < 0 or elapsed > duration():
		return false
	var days := 0
	for i in records.size():
		var row: Variant = records[i]
		if not Session._matches(row, {"id":"","name":"","days":0,"bonus":false,"kills":0,"ticks":0,"hp":0}):
			return false
		if row.days <= 0 or row.ticks < 1 or row.ticks > duration() or row.hp <= 0 or row.hp > 100:
			return false
		days += row.days
	if supplies.days != days or spawn_count < 0 or progress < 0 or progress > target or start_kills > fight.kills:
		return false
	if phase == "fight":
		if elapsed >= duration() or target < 1:
			return false
		if node().goal in ["hold","exit"] and points.size() != 1:
			return false
		if node().goal == "gather" and points.size() + progress != 3:
			return false
	for point in points:
		if not point is Vector2 or not point.is_finite():
			return false
	if not warning.is_empty():
		if not Session._matches(warning, {"pos":Vector2.ZERO,"due":0,"kind":""}):
			return false
		if not Foes.STATS.has(warning.kind) or warning.due < elapsed or warning.due > elapsed + 54:
			return false
	if not care_log.is_empty() and not Session._matches(care_log,supplies.missed):
		return false
	if phase in ["route","camp"] and (not fight.enemies.is_empty() or not fight.blade.is_empty() or not fight.swing.is_empty()):
		return false
	return true

func _read(data: Dictionary) -> bool:
	if not Session._matches(data,snapshot()) or data.version != RULES_VERSION or data.content != catalog.revision:
		return false
	if not fight.restore(data.fight) or not supplies.restore(data.supplies):
		return false
	for key in FIELDS:
		set(key,data[key])
	if not _valid_progress() or not forge.restore(data.history, data.forge_rng):
		return false
	route_rng.state = data.route_rng
	loot_rng.state = data.loot_rng
	return true

func restore(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	var candidate
	if raw.get("version") == 1 or raw.get("version") == 2:
		candidate = get_script().new(catalog,"lab")
		if not candidate.fight.restore(raw):
			return false
		if candidate.fight.hero.hp <= 0:
			candidate.phase = "end"
			candidate.result = "defeat"
	else:
		if not raw.get("mode") is String or not MODES.has(raw.mode) or not raw.get("run_seed") is int:
			return false
		candidate = get_script().new(catalog,raw.mode,raw.run_seed)
		if not candidate._read(raw.duplicate(true)):
			return false
	for key in FIELDS:
		set(key,candidate.get(key))
	fight = candidate.fight
	supplies = candidate.supplies
	forge = candidate.forge
	route_rng = candidate.route_rng
	loot_rng = candidate.loot_rng
	return true
