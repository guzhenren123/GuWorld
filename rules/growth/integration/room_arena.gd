extends "res://rules/brotato/arena_sim.gd"

const Snapshot = preload("res://rules/brotato/arena_snapshot.gd")
const Adapter = preload("res://rules/growth/combat/arena_adapter.gd")

# One native frame. ArenaSim can both create and consume a drop before
# Adapter.end assigns a UID. Keep its source even if it never reaches the floor.
var spawned := {}
var _room_id: String
var _claimed: Dictionary
var _spawn_index := -1


func _init(restored, room_id: String, claimed: Dictionary) -> void:
	super(restored.run, Start.RESUME)
	# Adapter.restore has already validated and unpacked a private simulation.
	# Take ownership of those fields, including references in pending attacks.
	for key in Snapshot.FIELDS:
		set(key, restored.get(key))
	_visual_rng = restored._visual_rng
	cached_stats = restored.cached_stats
	sword_owners = restored.sword_owners
	external_spawner = true
	_room_id = room_id
	_claimed = claimed


static func source(room_id: String, drop: Dictionary) -> String:
	return "%s:%d:%d" % [room_id, drop.spawn_index, drop.drop_index] if drop.has_all(
		["spawn_index", "drop_index"]) else drop.id


func _drop_kill_gold(enemy: Dictionary) -> void:
	_spawn_pickup(enemy.pos, "gold", Adapter.kill_gold(enemy))


func _collect_gold(value: int) -> void:
	# Session credits XP on death, independently of when the traveler reaches the stone.
	run.gold += value


func _kill_enemy(idx: int) -> void:
	# An on-kill effect may kill another enemy recursively.
	var previous := _spawn_index
	if idx >= 0 and idx < enemies.size():
		_spawn_index = enemies[idx].spawn_index
	super(idx)
	_spawn_index = previous


func _spawn_pickup(pos: Vector2, kind: String, val: int) -> void:
	# Consume the native RNG rolls even on a retry. Suppress the duplicate
	# before contact can apply XP, healing, sword feeding or trait effects.
	super(pos, kind, val)
	if _spawn_index < 0 or kind not in ["gold", "fruit"]:
		return
	var drop: Dictionary = pickups.back()
	drop.spawn_index = _spawn_index
	drop.drop_index = int(kind == "fruit")
	var key := source(_room_id, drop)
	if _claimed.has(key):
		pickups.pop_back()
	else:
		spawned[key] = val if kind == "gold" else 0
