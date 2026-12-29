extends RefCounted

# The simulation runs on fixed ticks. Only presentation reads these samples.
# The per-object origins travel with their objects, even when a hit removes
# an earlier entry from a packed list during the tick.
const Sim = preload("res://rules/brotato/arena_sim.gd")
const STRIDE_LENGTH := 64.0
const MAX_TRAVEL_SQUARED := 96.0 * 96.0
const HURT_POSE := 0.105
const PROJECTILE_TRAIL_SAMPLES := 5


class Gait:
	var phase := 0.0
	var phase_from := 0.0
	var weight := 0.0
	var weight_from := 0.0
	var crouch := 0.0
	var crouch_from := 0.0
	var charge := 0.0
	var charge_from := 0.0
	var left := false


class Gu:
	var origin: Vector2
	var previous: Vector2
	var angle: float
	var previous_angle: float
	var flash := 0.0
	var previous_flash := 0.0
	var left := false


var alpha := 1.0
var time := 0.0
# Combat timers freeze on impact. Transient art still advances at the hitstop rate.
var step_lag := 0.0
var fx_lag := 0.0
var player: Vector2
var shake: Vector2
var left := false
var distance := 0.0
var movement := 0.0
var lean := 0.0
var kick := Vector2.ZERO
var slots: Array[Gu] = []

var _start := 0.0
var _end := -1.0
var _held := false
var _fx_step := 0.0
var _player_from: Vector2
var _shake_from: Vector2
var _shake_to: Vector2
var _travel := 0.0
var _travel_from := 0.0
var _movement := 0.0
var _movement_from := 0.0
var _lean := 0.0
var _lean_from := 0.0
var _kick := Vector2.ZERO
var _kick_from := Vector2.ZERO
var _dash_from := 0.0
var dash_left := 0.0
var _dash_duration := 0.16


static func projectile_trail_opacity(count: int) -> float:
	return 1.0 - smoothstep(12.0, 42.0, float(count))


func before_step(sim: Sim, allow_projectile_trails := true) -> void:
	_start = sim.elapsed
	_player_from = sim.player_pos
	_shake_from = _shake_to
	_dash_from = sim.dash_timer
	for objects in [sim.enemies, sim.allies, sim.pickups, sim.enemy_shots, sim.fx_floats]:
		for obj in objects:
			obj["_draw_from"] = obj["pos"]
	if sim.weapon_runtime.has("sword_flights"):
		for flight in sim.weapon_runtime.sword_flights.values():
			for blade in flight.blades:
				blade["_draw_from"] = blade.pos
	var keep_trail := allow_projectile_trails and sim.visual_fx_enabled and projectile_trail_opacity(sim.projectiles.size()) > 0.02
	for projectile in sim.projectiles:
		projectile["_draw_from"] = projectile["pos"]
		if not keep_trail:
			projectile.erase("_draw_trail")
			continue
		var history: PackedVector2Array = projectile.get("_draw_trail", PackedVector2Array())
		history.append(projectile["pos"])
		if history.size() > PROJECTILE_TRAIL_SAMPLES:
			history.remove_at(0)
		projectile["_draw_trail"] = history
	for wave in sim.enemy_shockwaves:
		wave["_draw_radius"] = wave["radius"]
	_sync_slots(sim)


func after_step(sim: Sim, dt: float) -> void:
	_held = false
	_end = sim.elapsed
	var step := _end - _start
	_fx_step = step if step > 0.0 else 0.35 * clampf(dt, 0.0, 0.05)
	_shake_to = _shake_from.lerp(sim.shake_offset, 0.72) if sim.visual_fx_enabled else Vector2.ZERO
	if _shake_to.length_squared() < 0.0025:
		_shake_to = Vector2.ZERO
	var delta := sim.player_pos - _player_from
	if delta.length_squared() > MAX_TRAVEL_SQUARED:
		_player_from = sim.player_pos
		delta = Vector2.ZERO
	_travel_from = _travel
	_movement_from = _movement
	_lean_from = _lean
	_kick_from = _kick
	var speed := maxf(1.0, float(sim.cached_stats["move_speed"]))
	var stride := minf(delta.length(), speed * step)
	var running := clampf(stride / maxf(0.001, speed * step), 0.0, 1.0)
	_movement = move_toward(_movement, running, step * (14.0 if running > _movement else 11.0))
	if absf(sim.facing_dir.x) > 0.10:
		left = sim.facing_dir.x < 0.0
	if _dash_from <= 0.0 and sim.dash_timer > 0.0:
		_dash_duration = sim.dash_timer + step
		_dash_from = _dash_duration
	if _dash_from <= 0.0 and sim.dash_timer <= 0.0:
		var reverse := delta.x > 0.0 if left else delta.x < 0.0
		_travel += stride * (-1.0 if reverse and absf(delta.x) > absf(delta.y) else 1.0)
	if _movement == 0.0:
		_travel = 0.0
		_travel_from = 0.0
	var target_lean := clampf(delta.x / maxf(0.001, speed * step), -1.0, 1.0)
	_lean = lerpf(_lean, target_lean, 1.0 - exp(-19.0 * step))
	_advance_gu(sim, step)
	for enemy in sim.enemies:
		_advance_gait(sim, enemy, step)
	sample(sim, 1.0)
	# Capture the stance once. A vertical dash keeps the last horizontal facing.
	for ghost in sim.dash_ghosts:
		if not ghost.has("tilt"):
			ghost["left"] = left
			ghost["tilt"] = hero_tilt(sim)
			ghost["offset"] = hero_offset(sim)


func hold() -> void:
	# The engine's fraction wraps even while a menu prevents simulation steps.
	# Keep the exact displayed pose until the first new step after resume.
	_held = true


func sample(sim: Sim, fraction: float) -> void:
	# Standalone previews can advance an arena directly, without a UI tick.
	if _end != sim.elapsed:
		player = sim.player_pos
		shake = sim.shake_offset
		time = sim.elapsed
		alpha = 1.0
		step_lag = 0.0
		fx_lag = 0.0
		left = sim.facing_dir.x < 0.0
		dash_left = sim.dash_timer
		distance = time * STRIDE_LENGTH * 3.0
		movement = clampf(sim.player_vel.length() / 95.0, 0.0, 1.0)
		return
	if _held:
		return
	alpha = clampf(fraction, 0.0, 1.0)
	time = lerpf(_start, _end, alpha)
	step_lag = _end - time
	fx_lag = _fx_step * (1.0 - alpha)
	player = _player_from.lerp(sim.player_pos, alpha)
	shake = _shake_from.lerp(_shake_to, alpha) if sim.visual_fx_enabled else Vector2.ZERO
	dash_left = lerpf(_dash_from, sim.dash_timer, alpha)
	distance = lerpf(_travel_from, _travel, alpha)
	movement = lerpf(_movement_from, _movement, alpha)
	lean = lerpf(_lean_from, _lean, alpha)
	kick = _kick_from.lerp(_kick, alpha)


func sync_if_needed(sim: Sim) -> void:
	if _end != sim.elapsed:
		sample(sim, 1.0)


func position(obj: Dictionary) -> Vector2:
	var to: Vector2 = obj["pos"]
	if alpha == 1.0:
		return to
	var from: Vector2 = obj.get("_draw_from", to)
	return from.lerp(to, alpha) if from.distance_squared_to(to) < MAX_TRAVEL_SQUARED else to


func _sync_slots(sim: Sim) -> void:
	var count: int = sim.run.weapons.size()
	if slots.size() > count:
		slots.resize(count)
	while slots.size() < count:
		var i := slots.size()
		var gu := Gu.new()
		gu.origin = sim.weapon_world_pos(i) - sim.player_pos
		gu.previous = gu.origin
		gu.angle = sim.weapon_aim_angles[i] if i < sim.weapon_aim_angles.size() else 0.0
		gu.previous_angle = gu.angle
		gu.left = cos(gu.angle) < 0.0
		slots.append(gu)


func _advance_gu(sim: Sim, step: float) -> void:
	_sync_slots(sim)
	var strongest := Vector2.ZERO
	for i in mini(slots.size(), sim.weapon_aim_angles.size()):
		var gu := slots[i]
		gu.previous = gu.origin
		gu.previous_angle = gu.angle
		gu.previous_flash = gu.flash
		var swing := sim.weapon_swing_t[i] / 0.20
		var recoil := sim.weapon_recoil[i] / 11.0
		var target := sim.weapon_world_pos(i) - sim.player_pos
		var angle := sim.weapon_aim_angles[i]
		var flash := maxf(swing, recoil)
		var attack := flash > gu.flash
		var follow := 1.0 - exp(-(52.0 if attack else 37.0) * step)
		gu.origin = gu.origin.lerp(target, follow)
		gu.flash = lerpf(gu.flash, flash, follow)
		var arc := sin(PI * swing) * sim.weapon_swing_dir[i] * 0.38
		gu.angle = rotate_toward(gu.angle, angle + arc, step * (58.0 if attack else 36.0))
		if absf(cos(gu.angle)) > 0.12:
			gu.left = cos(gu.angle) < 0.0
		var impulse := Vector2.from_angle(angle) * (swing * 2.0 - recoil * 1.6)
		if impulse.length_squared() > strongest.length_squared():
			strongest = impulse
	_kick = _kick.lerp(strongest, 1.0 - exp(-32.0 * step))


func _advance_gait(sim: Sim, enemy: Dictionary, step: float) -> void:
	var gait: Gait = enemy.get("_gait")
	var pos: Vector2 = enemy["pos"]
	var face := sim.player_pos - pos
	var prep := float(enemy.get("attack_windup", 0.0))
	var charge := float(enemy.get("charge_t", 0.0))
	if (prep > 0.0 or charge > 0.0) and enemy["active_attack"] != "stomp":
		face = enemy["attack_dir"] * 100.0
	if gait == null:
		gait = Gait.new()
		gait.phase = float(int(enemy["uid"]) % 31) * 2.297
		gait.left = face.x < 0.0
		enemy["_gait"] = gait
	if absf(face.x) > 3.0:
		gait.left = face.x < 0.0
	gait.weight_from = gait.weight
	gait.phase_from = gait.phase
	gait.crouch_from = gait.crouch
	gait.charge_from = gait.charge
	var target := smoothstep(0.0, 1.0, 1.0 - prep / float(enemy["attack_windup_max"])) if prep > 0.0 else 0.0
	gait.crouch = move_toward(gait.crouch, target, step * 17.0)
	gait.charge = move_toward(gait.charge, 1.0 if charge > 0.0 else 0.0, step * 16.0)
	var from: Vector2 = enemy.get("_draw_from", pos)
	var speed := float(enemy["speed"])
	var knockback: Vector2 = enemy.get("kb_vel", Vector2.ZERO)
	var travel := pos - from
	# Only count self-propelled movement and never animate a backwards slide
	# into a wall as a forward stride.
	var walk := minf((travel - knockback * step).length(), minf(travel.length(), speed * step * 1.18))
	if knockback.length_squared() > speed * speed or travel.length_squared() > MAX_TRAVEL_SQUARED:
		walk = 0.0
	if enemy.has("hit_pose") and sim.visual_fx_enabled:
		var pose: Dictionary = enemy["hit_pose"]
		if sim.elapsed < float(pose["start"]) + float(pose["hold"]):
			return
	if prep > 0.0 or charge > 0.0:
		walk = 0.0
	var amount := clampf(walk / maxf(0.001, speed * step), 0.0, 1.0)
	gait.weight = move_toward(gait.weight, amount, step * 12.0)
	gait.phase += walk * TAU / maxf(30.0, float(enemy["radius"]) * 1.95)


func hero_pose(sim: Sim) -> String:
	if dash_left > 0.0:
		return "run_0" if dash_left > _dash_duration * 0.5 else "run_2"
	if time - sim.last_hurt_at < HURT_POSE:
		return "hurt"
	if movement < 0.12:
		return "idle"
	return "run_%d" % posmod(roundi(distance * 4.0 / STRIDE_LENGTH) + 1, 4)


func hero_offset(sim: Sim) -> Vector2:
	var hurt := 1.0 - smoothstep(0.02, 0.19, time - sim.last_hurt_at)
	var bounce := sin(distance * TAU / STRIDE_LENGTH)
	var lift := 1.8 * bounce * bounce * movement
	if dash_left > 0.0:
		lift = 3.0 * sin(PI * clampf(dash_left / _dash_duration, 0.0, 1.0))
	return Vector2.UP * lift + kick + sim.hurt_direction * hurt * 3.4


func hero_tilt(sim: Sim) -> float:
	var hurt := 1.0 - smoothstep(0.02, 0.18, time - sim.last_hurt_at)
	var dash := smoothstep(0.0, 0.048, dash_left) * smoothstep(0.0, 0.028, _dash_duration - dash_left)
	return lean * 0.04 + sim.dash_dir.x * dash * 0.11 + kick.x * 0.015 + sim.hurt_direction.x * 0.075 * hurt
