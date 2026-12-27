extends RefCounted

const STATS := {
	"wolf":{"name":"普通狼", "hp":60, "speed":86, "damage":8, "radius":14,
		"trigger":44, "distance":56, "windup":23, "dash":0, "rest":41, "legs":1},
	"leaper":{"name":"扑击狼", "hp":76, "speed":101, "damage":13, "radius":16,
		"trigger":225, "distance":255, "windup":38, "dash":25, "rest":75, "legs":1},
	"crown":{"name":"雷冠头狼", "hp":1250, "speed":115, "damage":18, "radius":24,
		"trigger":300, "distance":330, "windup":43, "dash":27, "rest":108, "legs":3}
}
const HALF := Vector2(500, 280)
const HERO_RADIUS := 11.0
const BITE_COS := 0.45

static func inside(point: Vector2, margin: float) -> Vector2:
	var edge := HALF - Vector2.ONE * margin
	return point.clamp(-edge, edge)

static func make(id: int, kind: String, at: Vector2) -> Dictionary:
	var spec: Dictionary = STATS[kind]
	var point := inside(at, spec.radius)
	return {"id":id, "kind":kind, "pos":point, "hp":spec.hp, "phase":"hunt",
		"time":0, "dir":Vector2.RIGHT, "end":point, "leg":0, "struck":false}

static func lock(foe: Dictionary, target: Vector2) -> void:
	var spec: Dictionary = STATS[foe.kind]
	foe.phase = "windup"
	foe.time = spec.windup
	foe.dir = foe.pos.direction_to(target) if foe.pos != target else Vector2.RIGHT
	foe.struck = false
	var distance: float = spec.distance
	for axis in 2:
		if absf(foe.dir[axis]) > 0.00001:
			var boundary: float = signf(foe.dir[axis]) * (HALF[axis] - spec.radius)
			distance = minf(distance, (boundary - foe.pos[axis]) / foe.dir[axis])
	foe.end = foe.pos + foe.dir * maxf(0, distance)

static func in_arc(origin: Vector2, dir: Vector2, target: Vector2, radius: float, min_cos: float) -> bool:
	var offset := target - origin
	return offset.length() <= radius and (offset.is_zero_approx() or dir.dot(offset.normalized()) >= min_cos)

# Earliest contact of a moving point and a disc, in relative coordinates.
static func contact(start: Vector2, finish: Vector2, radius: float) -> float:
	var c := start.length_squared() - radius * radius
	if c <= 0:
		return 0
	var motion := finish - start
	var a := motion.length_squared()
	var b := start.dot(motion)
	var discriminant := b * b - a * c
	if a == 0 or b >= 0 or discriminant < 0:
		return INF
	var t := (-b - sqrt(discriminant)) / a
	return t if t <= 1 else INF

static func _rest(foe: Dictionary) -> void:
	foe.phase = "rest"
	foe.time = STATS[foe.kind].rest

static func step(foe: Dictionary, before: Vector2, target: Vector2) -> int:
	var spec: Dictionary = STATS[foe.kind]
	foe.time = maxi(0, foe.time - 1)
	match foe.phase:
		"hunt":
			if foe.pos.distance_to(target) <= spec.trigger:
				foe.leg = 1
				lock(foe, target)
			else:
				foe.pos = inside(foe.pos.move_toward(target, spec.speed / 60.0), spec.radius)
		"windup":
			if foe.time == 0:
				if spec.dash > 0:
					foe.phase = "dash"
					foe.time = spec.dash
				else:
					_rest(foe)
					if in_arc(foe.pos, foe.dir, target, spec.distance, BITE_COS):
						return spec.damage
		"dash":
			var start: Vector2 = foe.pos
			foe.pos = start.lerp(foe.end, 1.0 / (foe.time + 1))
			var hit: bool = not foe.struck and contact(start - before, foe.pos - target, spec.radius + HERO_RADIUS) <= 1
			if hit:
				foe.struck = true
			if foe.time == 0:
				if foe.leg < spec.legs:
					foe.leg += 1
					foe.phase = "turn"
					foe.time = 18
				else:
					_rest(foe)
			if hit:
				return spec.damage
		"turn":
			if foe.time == 0:
				lock(foe, target)
		"rest":
			if foe.time == 0:
				foe.phase = "hunt"
	return 0

static func separate(enemies: Array) -> void:
	for foe in enemies:
		if foe.phase != "hunt":
			continue
		var radius: int = STATS[foe.kind].radius
		for other in enemies:
			if other.id == foe.id:
				continue
			var offset: Vector2 = foe.pos - other.pos
			var overlap: float = radius + STATS[other.kind].radius - offset.length()
			if overlap > 0:
				var normal := Vector2.RIGHT if offset.is_zero_approx() else offset.normalized()
				foe.pos = inside(foe.pos + normal * overlap * 0.5, radius)
