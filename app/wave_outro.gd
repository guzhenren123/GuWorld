extends RefCounted

# The arena settles immediately. Only these discarded lists outlive the last
# tick; their elements are read-only and the combat clock stays frozen.
const FREEZE := 0.20
const SWEEP := 0.74
const DEATH := 0.26
const COVER := 0.18
const MIN_REACH := 480.0

var bodies: Array # Includes the enemies still playing their death motion.
var enemies: Array # Intact targets for the HUD, warnings and boss bar.
var pickups: Array
var projectiles: Array
var enemy_shots: Array
var enemy_shockwaves: Array
var aim: Vector2
var gold: int
var level: int
var xp: float
var xp_next: float
var can_stone: bool
var control_ready: bool
var pressure: float
var elapsed := 0.0
var duration: float
var _death: float
var _cover: float
var _contact: Dictionary[int, float] = {}


func _init(arena, reduced: bool, cursor: Vector2, control_ready_in: bool = false) -> void:
	bodies = arena.enemies.duplicate()
	enemies = bodies.duplicate()
	pickups = arena.pickups.duplicate()
	projectiles = arena.projectiles.duplicate()
	enemy_shots = arena.enemy_shots.duplicate()
	enemy_shockwaves = arena.enemy_shockwaves.duplicate()
	aim = cursor
	gold = arena.run.gold
	level = arena.run.level
	xp = arena.run.xp
	xp_next = arena.run.xp_next
	can_stone = arena.can_stone_absorb()
	control_ready = control_ready_in
	pressure = float(arena.run.cult.get("yali", 0.0))
	var freeze := 0.11 if reduced else FREEZE
	_death = 0.14 if reduced else DEATH
	_cover = 0.10 if reduced else COVER
	duration = freeze + _cover
	if bodies.is_empty():
		return
	var sweep := 0.38 if reduced else SWEEP
	var reach := MIN_REACH
	var nearest := INF
	var origin: Vector2 = arena.player_pos
	for enemy in bodies:
		var distance := maxf(0.0, origin.distance_to(enemy.pos) - float(enemy.radius))
		_contact[enemy.uid] = distance
		reach = maxf(reach, distance)
		nearest = minf(nearest, distance)

	# Invert radius = reach * (time / sweep)^2 once. Touch the near edge
	# of each hitbox. If only distant enemies remain, trim the empty lead-in
	# to one extra beat without changing the intervals between impacts.
	var skip := maxf(0.0, sweep * sqrt(nearest / reach) - freeze)
	for uid in _contact:
		var at := freeze + sweep * sqrt(_contact[uid] / reach) - skip
		_contact[uid] = at
		duration = maxf(duration, at + _death + _cover)


func advance(delta: float) -> bool:
	elapsed = minf(duration, elapsed + maxf(0.0, delta))
	for i in range(enemies.size() - 1, -1, -1):
		if elapsed >= _contact[enemies[i].uid]:
			enemies.remove_at(i)
	return elapsed < duration


# Negative: intact. At contact the enemy loses its bar, shadow and attack.
# Its body can still be drawn until the death motion reaches 1.
func death_progress(uid: int) -> float:
	return (elapsed - _contact[uid]) / _death


func cover_opacity() -> float:
	return smoothstep(duration - _cover, duration, elapsed)
