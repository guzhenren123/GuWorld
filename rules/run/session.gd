extends RefCounted

const Aperture = preload("res://rules/cultivator/aperture.gd")
const Roster = preload("res://rules/gu/roster.gd")
const Damage = preload("res://rules/combat/damage.gd")
const Foes = preload("res://rules/combat/foes.gd")
const STEP := 1.0 / 60.0
const FIST_RANGE := 66.0
const FIST_COS := 0.38
const FIST_WINDUP := 5
const FIST_CD := 18
const BLADE_STEP := 20.0
const MOVE_SPEED := 190.0
const MOVE_ACCEL := 76.0
const MOVE_DECEL := 95.0
const DASH_SPEED := 460.0
const DASH_TIME := 10
const DASH_CD := 84
const INPUT_BUF := 6
const KNOCKBACK := 8.0
const MAX_BLADES := 12
const FIELDS := ["hero","pos","vel","enemies","next_actor","cooldown","fist_cd","kills",
	"blades","swing","cast_id","last_hit","last_hurt","clock","strength","guard","guard_cd",
	"dash_time","dash_cd","dash_dir","cast_buf","fist_buf","dash_buf","buf_aim","buf_fist_aim",
	"buf_dash_dir","reserve","rest","absorb","stones","regen","stats"]

var catalog
var roster: Roster
var aperture := Aperture.new()
var rng := RandomNumberGenerator.new()
var lab: bool
var hero := {"id":1, "hp":100}
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var enemies := []
var next_actor := 2
var cooldown := 0
var fist_cd := 0
var kills := 0
var blades := []
var swing := {}
var cast_id := 0
var last_hit := {}
var last_hurt := {}
var clock := 0
var strength := 0
var guard := 0
var guard_cd := 0
var dash_time := 0
var dash_cd := 0
var dash_dir := Vector2.RIGHT
var cast_buf := 0
var fist_buf := 0
var dash_buf := 0
var buf_aim := Vector2.ZERO
var buf_fist_aim := Vector2.ZERO
var buf_dash_dir := Vector2.ZERO
var reserve := false
var rest := 0
var absorb := 0
var stones := 0
var regen := "off"
var stats := {"low":0, "dry":0, "absorbed":0, "casts":0, "damage":0, "taken":0, "blocks":0, "idle":0, "wait":0, "wolf":0, "leaper":0, "crown":0}
var events := []

# Compatibility accessors for single-projectile inspection and original lab.
var blade: Dictionary:
	get: return {} if blades.is_empty() else blades[0]
	set(value):
		blades.clear()
		if not value.is_empty():
			blades.append(value)
var wolf: Dictionary:
	get: return enemies[0]
var enemy: Vector2:
	get: return wolf.pos
	set(value): wolf.pos = value

func _init(defs, run_seed: int = 42, training := true):
	catalog = defs
	rng.seed = run_seed
	lab = training
	roster = Roster.new(defs, hero.id)
	roster.acquire("moonlight")
	if lab:
		spawn()

func spawn(kind := "wolf", point := Vector2.INF) -> Dictionary:
	if point == Vector2.INF:
		point = pos + Vector2.RIGHT.rotated(rng.randf_range(-PI, PI)) * 300
	var foe := Foes.make(next_actor, kind, point)
	next_actor += 1
	enemies.append(foe)
	return foe

func clear_field() -> void:
	pos = Vector2.ZERO
	vel = Vector2.ZERO
	enemies.clear()
	swing.clear()
	blades.clear()
	events.clear()
	cooldown = 0
	fist_cd = 0
	guard = 0
	guard_cd = 0
	dash_time = 0
	dash_cd = 0
	cast_buf = 0
	fist_buf = 0
	dash_buf = 0
	buf_aim = Vector2.ZERO
	buf_fist_aim = Vector2.ZERO
	buf_dash_dir = Vector2.ZERO
	rest = 0
	absorb = 0

func nearest() -> Dictionary:
	var result := {}
	var best := INF
	for foe in enemies:
		var dist := pos.distance_squared_to(foe.pos)
		if dist < best:
			best = dist
			result = foe
	return result

func guard_spec(target_uid := 0) -> Dictionary:
	if target_uid > 0 and roster.items.has(target_uid):
		var chosen: Dictionary = roster.items[target_uid]
		var chosen_def: Dictionary = catalog.entries[chosen.kind]
		if chosen_def.role == "guard" and roster.usable(target_uid):
			return {"cost":chosen_def.cost, "duration":roster.strength(target_uid), "uid":target_uid, "cooldown":chosen_def.cooldown}
		return {}
	for item in roster.items.values():
		var def: Dictionary = catalog.entries[item.kind]
		if def.role == "guard" and roster.usable(item.uid):
			return {"cost":def.cost, "duration":roster.strength(item.uid), "uid":item.uid, "cooldown":def.cooldown}
	return {}

func reserved() -> int:
	return guard_spec().get("cost", 0) if reserve else 0

func protect(target_uid := 0) -> bool:
	var spec := guard_spec(target_uid)
	if hero.hp <= 0 or spec.is_empty() or guard_cd > 0 or not aperture.spend(spec.cost):
		return false
	guard = spec.duration
	guard_cd = spec.cooldown
	absorb = 0
	rest = 0
	events.append({"type":"guard","actor":hero.id,"pos":pos,"uid":spec.uid})
	return true

func dash(dir := Vector2.ZERO) -> bool:
	if hero.hp <= 0 or dash_cd > 0 or dash_time > 0 or not dir.is_finite():
		return false
	var move_dir := dir.normalized() if dir.length_squared() > 0.0001 else (vel.normalized() if vel.length_squared() > 0.0001 else dash_dir)
	if move_dir.length_squared() <= 0.0001:
		move_dir = Vector2.RIGHT
	dash_dir = move_dir
	dash_time = DASH_TIME
	dash_cd = DASH_CD
	absorb = 0
	rest = 0
	events.append({"type":"dash","actor":hero.id,"pos":pos,"dir":dash_dir})
	return true

func attack(use_gu: bool, aim := Vector2.ZERO) -> bool:
	if hero.hp <= 0 or not aim.is_finite():
		return false
	if use_gu:
		if cooldown > 0 or blades.size() >= MAX_BLADES:
			return false
	else:
		if fist_cd > 0 or not swing.is_empty():
			return false
	var spec := roster.blade_spec() if use_gu else {"range":FIST_RANGE + 16, "cooldown":FIST_CD}
	if spec.is_empty():
		return false
	if aim == Vector2.ZERO:
		var target := nearest()
		if target.is_empty() or pos.distance_to(target.pos) > spec.range:
			return false
		aim = target.pos - pos
	var dir := aim.normalized() if aim != Vector2.ZERO else Vector2.RIGHT
	if use_gu:
		if catalog.entries[spec.source].rank > aperture.rank():
			return false
		if not aperture.spend(spec.cost, reserved()):
			return false
	cast_id += 1
	absorb = 0
	rest = 0
	dash_dir = dir
	if use_gu:
		cooldown = spec.cooldown
		blades.append({"pos":pos,"dir":dir,"left":float(spec.range),"power":spec.power,
			"source":spec.source,"uids":spec.uids,"hits":[],"limit":spec.pierce + 1,"id":cast_id})
		stats.casts += 1
	else:
		fist_cd = FIST_CD
		swing = {"dir":dir,"time":FIST_WINDUP,"id":cast_id}
	events.append({"type":"cast","id":cast_id,"actor":hero.id,"dir":dir,"pos":pos,
		"source":spec.source if use_gu else "fist"})
	return true

func _hit(foe: Dictionary, power: int, source: String, id: int, uids: Array) -> void:
	last_hit = Damage.apply(foe, power, source)
	last_hit.merge({"type":"hit","cast":id,"actor":hero.id,"uids":uids,"target":foe.id,
		"kind":foe.kind,"pos":foe.pos,"tick":clock})
	stats.damage += last_hit.dealt
	events.append(last_hit)
	if last_hit.killed:
		kills += 1

func _hurt(foe: Dictionary, raw: int) -> void:
	if hero.hp <= 0:
		return
	if dash_time > 2:
		events.append({"type":"evade","actor":hero.id,"source":foe.kind,"pos":pos})
		return
	var amount := ceili(raw * 0.25) if guard > 0 else raw
	stats.blocks += raw - amount
	rest = 0
	absorb = 0
	last_hurt = Damage.apply(hero, amount, foe.kind)
	last_hurt.merge({"type":"hurt","actor":foe.id,"target":hero.id,"tick":clock,
		"pos":pos,"blocked":raw - amount,"leg":foe.leg})
	stats.taken += last_hurt.dealt
	stats[foe.kind] += last_hurt.dealt
	events.append(last_hurt)

func _push(foe: Dictionary, dir: Vector2, force: float) -> void:
	if foe.hp <= 0 or foe.kind == "crown" or foe.phase == "dash":
		return
	foe.pos = Foes.inside(foe.pos + dir * force, Foes.STATS[foe.kind].radius)

func _advance_blades(previous: Dictionary) -> void:
	var kept := []
	for b in blades:
		var travel := minf(BLADE_STEP, b.left)
		var end: Vector2 = b.pos + b.dir * travel
		var contacts := []
		for foe in enemies:
			if foe.id in b.hits or foe.hp <= 0:
				continue
			var radius: float = Foes.STATS[foe.kind].radius + 2
			var t := Foes.contact(b.pos - previous[foe.id], end - foe.pos, radius)
			if t <= 1:
				contacts.append({"t":t, "foe":foe})
		contacts.sort_custom(func(a, c): return a.t < c.t if a.t != c.t else a.foe.id < c.foe.id)
		var alive := true
		for contact in contacts:
			var foe: Dictionary = contact.foe
			b.hits.append(foe.id)
			_hit(foe, b.power, b.source, b.id, b.uids)
			_push(foe, b.dir, KNOCKBACK)
			if b.hits.size() >= b.limit:
				alive = false
				break
		if alive:
			b.pos = end
			b.left -= travel
			if b.left > 0:
				kept.append(b)
	blades = kept

func _advance_fist() -> void:
	swing.time -= 1
	if swing.time > 0:
		return
	for foe in enemies:
		if foe.hp > 0 and Foes.in_arc(pos, swing.dir, foe.pos, FIST_RANGE, FIST_COS):
			var counter: bool = foe.phase in ["turn","rest"] and foe.kind != "wolf"
			_hit(foe, 15 + strength + (12 if counter else 0), "fist", swing.id, [])
			_push(foe, swing.dir, KNOCKBACK + 2.0)
	events.append({"type":"sweep","pos":pos,"dir":swing.dir})
	swing.clear()

func _recover(draw_stone: bool) -> void:
	if draw_stone and stones > 0 and aperture.current < aperture.capacity:
		absorb += 1
		if absorb >= 90:
			stones -= 1
			stats.absorbed += 1
			aperture.recover(200)
			absorb = 0
	else:
		absorb = 0
	if regen == "off":
		return
	var closest := nearest()
	if not closest.is_empty() and pos.distance_to(closest.pos) < 125:
		rest = 0
	else:
		rest += 1
	if rest >= 150 and clock % 3 == 0:
		aperture.recover(1)
	elif regen == "B" and rest < 150 and clock % 10 == 0:
		aperture.recover(1)

func _cast_active(aim: Vector2) -> bool:
	var uid := roster.active_uid()
	if roster.items.has(uid) and catalog.entries[roster.items[uid].kind].role == "guard":
		return protect(uid)
	return attack(true, aim)

func tick(direction: Vector2, input := {}) -> void:
	events.clear()
	if hero.hp <= 0:
		return
	clock += 1
	cooldown = maxi(0, cooldown - 1)
	fist_cd = maxi(0, fist_cd - 1)
	guard = maxi(0, guard - 1)
	guard_cd = maxi(0, guard_cd - 1)
	dash_cd = maxi(0, dash_cd - 1)
	var before := pos
	if dash_time > 0:
		dash_time -= 1
		vel = dash_dir * DASH_SPEED
		pos = Foes.inside(pos + vel * STEP, Foes.HERO_RADIUS)
		if dash_time % 3 == 0:
			events.append({"type":"afterimage","pos":before,"dir":dash_dir})
	else:
		if input.get("draw", false) and direction == Vector2.ZERO:
			vel = Vector2.ZERO
		elif direction != Vector2.ZERO:
			vel = vel.move_toward(direction.limit_length() * MOVE_SPEED, MOVE_ACCEL)
		else:
			vel = vel.move_toward(Vector2.ZERO, MOVE_DECEL)
		pos = Foes.inside(pos + vel * STEP, Foes.HERO_RADIUS)
		if not swing.is_empty() and direction.dot(swing.dir) >= 0:
			pos = Foes.inside(pos + swing.dir * 3.2, Foes.HERO_RADIUS)
	var previous := {}
	var pending := []
	Foes.separate(enemies)
	for foe in enemies:
		previous[foe.id] = foe.pos
		var raw := Foes.step(foe, before, pos)
		if raw > 0:
			pending.append([foe, raw])
	if not blades.is_empty():
		_advance_blades(previous)
	if not swing.is_empty():
		_advance_fist()
	for pair in pending:
		if pair[0].hp > 0:
			_hurt(pair[0], pair[1])
	for i in range(enemies.size() - 1, -1, -1):
		if enemies[i].hp <= 0:
			enemies.remove_at(i)
	if lab and enemies.is_empty():
		spawn()
	if hero.hp <= 0:
		return
	var slot: int = input.get("slot", -1)
	if slot >= 0:
		var picked := roster.select_slot(slot)
		if not picked.is_empty():
			events.append(picked.merged({"type":"slot"}))
	if input.get("support", false):
		roster.assisted = not roster.assisted
	if input.get("reserve", false):
		reserve = not reserve
	if input.get("guard", false):
		protect()
	if input.get("dash", false):
		var d_dir: Vector2 = input.get("dash_dir", direction)
		if not dash(d_dir):
			dash_buf = INPUT_BUF
			buf_dash_dir = d_dir
	elif dash_buf > 0:
		dash_buf -= 1
		if dash(buf_dash_dir):
			dash_buf = 0
	var drawing: bool = (dash_time == 0 and input.get("draw", false) and direction == Vector2.ZERO
		and pos == before and stones > 0 and aperture.current < aperture.capacity)
	_recover(drawing and (last_hurt.is_empty() or last_hurt.tick != clock))
	if not drawing:
		var aim: Vector2 = input.get("aim", Vector2.ZERO)
		if input.get("cast_tap", false):
			if not _cast_active(aim):
				cast_buf = INPUT_BUF
				buf_aim = aim
		elif input.get("cast", false):
			if _cast_active(aim):
				cast_buf = 0
		elif cast_buf > 0:
			cast_buf -= 1
			if _cast_active(buf_aim):
				cast_buf = 0
		var f_aim: Vector2 = input.get("fist_aim", Vector2.ZERO)
		if input.get("fist_tap", false):
			if not attack(false, f_aim):
				fist_buf = INPUT_BUF
				buf_fist_aim = f_aim
		elif input.get("fist", false):
			if attack(false, f_aim):
				fist_buf = 0
		elif fist_buf > 0:
			fist_buf -= 1
			if attack(false, buf_fist_aim):
				fist_buf = 0
	if hero.hp <= 0:
		return
	if hero.hp <= 25:
		stats.low += 1
	var spec := roster.blade_spec()
	if spec.is_empty() or not aperture.can_spend(spec.cost, reserved()):
		stats.dry += 1
		if before == pos and cooldown == 0 and absorb == 0 and not enemies.is_empty():
			stats.idle += 1
	if absorb > 0:
		stats.wait += 1

func snapshot() -> Dictionary:
	var data := {"version":2, "lab":lab, "rng":rng.state, "current":aperture.current,
		"refined":aperture.refined, "stage":aperture.stage, "roster":roster.snapshot(), "blade":blade}
	for key in FIELDS:
		data[key] = get(key)
	return data.duplicate(true)

func _legacy(old: Dictionary) -> Dictionary:
	var sample := {"hp":0,"wolf":0,"pos":Vector2.ZERO,"enemy":Vector2.ZERO,"rng":0,
		"current":0,"cooldown":0,"bite":0,"kills":0,"kind":""}
	if not _matches(old, sample) or old.kind != "moonlight" or old.bite < 0 or old.bite > 60:
		return {}
	var data: Dictionary = get_script().new(catalog).snapshot()
	data.hero.hp = old.hp
	data.pos = Foes.inside(old.pos, Foes.HERO_RADIUS)
	var foe := Foes.make(2, "wolf", Foes.inside(data.pos + old.enemy - old.pos, 14))
	foe.hp = old.wolf
	if old.bite > 0:
		foe.time = old.bite
		foe.phase = "rest"
	data.enemies = [foe]
	for key in ["rng","current","cooldown","kills"]:
		data[key] = old[key]
	var flight: Variant = old.get("blade", {})
	if not flight is Dictionary:
		return {}
	if not flight.is_empty():
		if not _matches(flight, {"pos":Vector2.ZERO,"dir":Vector2.ZERO,"left":0.0}):
			return {}
		data.cast_id = 1
		var b := {"pos":data.pos + flight.pos - old.pos,"dir":flight.dir,"left":flight.left,
			"power":32,"source":"moonlight","uids":[1],"hits":[],"limit":1,"id":1}
		data.blades = [b]
		data.blade = b
	return data

static func _matches(data: Variant, sample: Dictionary) -> bool:
	if not data is Dictionary:
		return false
	for key in sample:
		var value: Variant = data.get(key)
		if typeof(value) != typeof(sample[key]):
			return false
		if value is Vector2 and not value.is_finite():
			return false
		if value is float and not is_finite(value):
			return false
	return true

func _valid_field(data: Dictionary, owned: Roster) -> bool:
	if data.next_actor < 2 or data.enemies.size() > 64 or (data.lab and data.enemies.size() != 1):
		return false
	var seen := {}
	for foe in data.enemies:
		if not _matches(foe, Foes.make(2,"wolf",Vector2.ZERO)) or not Foes.STATS.has(foe.kind):
			return false
		var spec: Dictionary = Foes.STATS[foe.kind]
		if foe.id <= 1 or foe.id >= data.next_actor or seen.has(foe.id) or foe.hp <= 0 or foe.hp > spec.hp:
			return false
		if foe.phase not in ["hunt","rest","windup","dash","turn"] or not foe.dir.is_normalized():
			return false
		if foe.time < 0 or foe.time > 108 or foe.leg < 0 or foe.leg > spec.legs:
			return false
		if not foe.pos.is_equal_approx(Foes.inside(foe.pos, spec.radius)) or not foe.end.is_equal_approx(Foes.inside(foe.end, spec.radius)):
			return false
		seen[foe.id] = true
	if not data.swing.is_empty():
		if not _matches(data.swing, {"dir":Vector2.ZERO,"time":0,"id":0}):
			return false
		if not data.swing.dir.is_normalized() or data.swing.time < 1 or data.swing.time > FIST_WINDUP:
			return false
		if data.swing.id < 1 or data.swing.id > data.cast_id:
			return false
	if data.blades.size() > MAX_BLADES:
		return false
	var expected_first: Dictionary = {} if data.blades.is_empty() else data.blades[0]
	if data.blade != expected_first:
		return false
	var saved_main := owned.main
	var saved_assisted := owned.assisted
	for raw_b in data.blades:
		if not _matches(raw_b, {"pos":Vector2.ZERO,"dir":Vector2.ZERO,"left":0.0,"power":0,
				"source":"","uids":[],"hits":[],"limit":0,"id":0}):
			owned.main = saved_main
			owned.assisted = saved_assisted
			return false
		var b: Dictionary = raw_b
		if not b.dir.is_normalized() or b.id < 1 or b.id > data.cast_id or b.uids.is_empty():
			owned.main = saved_main
			owned.assisted = saved_assisted
			return false
		var primary: Variant = b.uids[0]
		if not primary is int or not owned.items.has(primary) or owned.items[primary].kind != b.source:
			owned.main = saved_main
			owned.assisted = saved_assisted
			return false
		if b.left <= 0 or b.left > catalog.entries[b.source].range or b.hits.size() >= b.limit:
			owned.main = saved_main
			owned.assisted = saved_assisted
			return false
		owned.main = primary
		owned.assisted = b.uids.size() > 1
		var spec := owned.blade_spec()
		if spec.is_empty() or b.uids != spec.uids or b.power != spec.power or b.limit != spec.pierce + 1:
			owned.main = saved_main
			owned.assisted = saved_assisted
			return false
		var struck := {}
		for uid in b.hits:
			if not uid is int or uid < 2 or uid >= data.next_actor or struck.has(uid):
				owned.main = saved_main
				owned.assisted = saved_assisted
				return false
			struck[uid] = true
	owned.main = saved_main
	owned.assisted = saved_assisted
	return true

func restore(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	var data: Dictionary = _legacy(raw) if raw.get("version") == 1 else raw
	if not _matches(data, snapshot()) or data.version != 2 or data.lab != lab:
		return false
	if not _matches(data.hero, hero) or data.hero.id != hero.id or data.hero.hp < 0 or data.hero.hp > 100:
		return false
	if not data.pos.is_equal_approx(Foes.inside(data.pos, Foes.HERO_RADIUS)):
		return false
	if data.vel.length() > DASH_SPEED + 1.0 or not data.dash_dir.is_normalized():
		return false
	if data.dash_time < 0 or data.dash_time > DASH_TIME or data.dash_cd < 0 or data.dash_cd > DASH_CD:
		return false
	if data.cast_buf < 0 or data.cast_buf > INPUT_BUF or data.fist_buf < 0 or data.fist_buf > INPUT_BUF or data.dash_buf < 0 or data.dash_buf > INPUT_BUF:
		return false
	if data.stage < 0 or data.stage >= Aperture.STAGES.size() or data.refined < 0 or data.refined > data.current:
		return false
	if data.current > aperture.capacity or not _matches(data.stats, stats) or data.regen not in ["off","A","B"]:
		return false
	for key in ["cooldown","fist_cd","kills","cast_id","clock","strength","guard","guard_cd","rest","absorb","stones"]:
		if data[key] < 0:
			return false
	for key in stats:
		if data.stats[key] < 0:
			return false
	if not data.last_hurt.is_empty():
		if not _matches(data.last_hurt, {"source":"","leg":0,"dealt":0,"actor":0,"tick":0,"blocked":0}) or not Foes.STATS.has(data.last_hurt.source):
			return false
	var owned := Roster.new(catalog, hero.id)
	if not owned.restore(data.roster) or not _valid_field(data, owned):
		return false
	roster = owned
	rng.state = data.rng
	aperture.current = data.current
	aperture.stage = data.stage
	aperture.refined = data.refined
	var copy := data.duplicate(true)
	for key in FIELDS:
		set(key, copy[key])
	events.clear()
	return true
