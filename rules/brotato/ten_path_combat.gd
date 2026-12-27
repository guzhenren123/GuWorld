extends RefCounted

# Standalone adaptations of Local-Starter v0.6.0's ten weapon families and finishers.
const WEAPONS := {
	"weapon_ri_wind_sickle": "wind", "weapon_ri_light_prism": "light",
	"weapon_ri_dark_edge": "dark", "weapon_ri_sound_bell": "sound",
	"weapon_ri_star_light": "star", "weapon_ri_cloud_drift": "cloud",
	"weapon_ri_dream_butterfly": "dream", "weapon_ri_blade_wing": "blade",
	"weapon_ri_phantom_lance": "phantom", "weapon_ri_theft_hook": "theft",
}

const FINISHERS := {
	"ri_wind_sickle_mortal_v1": "wind", "ri_light_prism_mortal_v1": "light",
	"ri_dark_edge_mortal_v1": "dark", "ri_sound_bell_mortal_v1": "sound",
	"ri_star_light_mortal_v1": "star", "ri_cloud_drift_mortal_v1": "cloud",
	"ri_dream_butterfly_mortal_v1": "dream", "ri_blade_wing_mortal_v1": "blade",
	"ri_phantom_lance_mortal_v1": "phantom", "ri_theft_hook_mortal_v1": "theft",
}


static func fire(sim, path: String, target: Vector2, damage: float, reach: float, special: bool, options: Dictionary, slot: int = -1) -> void:
	var origin: Vector2 = sim.player_pos
	var dir := origin.direction_to(target)
	if dir == Vector2.ZERO:
		dir = sim.facing_dir
	var support := int(sim.run.items.get("item_ri_%s_support_gu" % path, 0)) > 0
	var focus := int(sim.run.items.get("item_ri_%s_focus_gu" % path, 0)) > 0
	var cast := {
		"path": path, "damage": damage, "reach": reach, "color": sim.run.path_color(path),
		"special": special, "support": support, "focus": focus, "options": options, "slot": slot,
	}
	match path:
		"wind": _wind(sim, cast, origin, target, dir)
		"light": _light(sim, cast, origin, target, dir)
		"dark": _dark(sim, cast, target, dir)
		"sound": _sound(sim, cast, origin, dir)
		"star": _star(sim, cast, origin, target, dir)
		"cloud": _cloud(sim, cast, origin, dir)
		"dream": _dream(sim, cast, origin, target, dir)
		"blade": _blade(sim, cast, origin, dir)
		"phantom": _phantom(sim, cast, origin, target, dir)
		"theft": _theft(sim, cast, origin, target, dir)
		"sword": _sword(sim, cast, origin, target, dir)


static func tick(sim) -> void:
	var jobs: Array = sim.weapon_runtime.get("ten_path_jobs", [])
	if not jobs.is_empty():
		var pending: Array = []
		for job in jobs:
			if float(job["due"]) <= sim.elapsed + 0.0001:
				_resolve(sim, job)
			else:
				pending.append(job)
		sim.weapon_runtime["ten_path_jobs"] = pending

	if sim.elapsed >= float(sim.weapon_runtime.get("theft_until", 0.0)):
		sim.weapon_runtime.erase("theft_stacks")
		return
	var stacks := int(sim.weapon_runtime.get("theft_stacks", 0))
	var focus := int(sim.run.items.get("item_ri_theft_focus_gu", 0)) > 0
	sim.trait_temp_stats["stat_attack_speed"] = int(sim.trait_temp_stats.get("stat_attack_speed", 0)) + stacks * 4
	sim.trait_temp_stats["stat_speed"] = int(sim.trait_temp_stats.get("stat_speed", 0)) + stacks * 3 + (4 if focus and stacks >= 3 else 0)
	if focus and stacks >= 3:
		sim.trait_temp_stats["stat_crit_chance"] = int(sim.trait_temp_stats.get("stat_crit_chance", 0)) + 12


static func _queue(sim, cast: Dictionary, delay: float, lines: Array, multiplier: float, width: float, effect: Dictionary = {}) -> void:
	var job := {
		"due": sim.elapsed + delay, "lines": lines, "power": float(cast["damage"]) * multiplier,
		"width": width, "cast": cast, "effect": effect,
	}
	if delay <= 0.0:
		_resolve(sim, job)
	else:
		var jobs: Array = sim.weapon_runtime.get("ten_path_jobs", [])
		jobs.append(job)
		sim.weapon_runtime["ten_path_jobs"] = jobs


static func _line(a: Vector2, b: Vector2) -> Array:
	return [a, b]


static func _polyline(points: Array, closed: bool = false) -> Array:
	var result := []
	for i in range(points.size() - 1):
		result.append(points[i])
		result.append(points[i + 1])
	if closed:
		result.append(points.back())
		result.append(points.front())
	return result


# The point and direction come from the segment that actually touched the foe.
# Arcs propagate radially. A returning hook or blade travels back along its own path.
static func _contact(pos: Vector2, pad: float, lines: Array, width: float, wedge: Dictionary) -> Dictionary:
	if not wedge.is_empty():
		var delta: Vector2 = pos - wedge["origin"]
		var dist := delta.length()
		if dist < float(wedge["near"]) - pad or dist > float(wedge["far"]) + pad:
			return {}
		var heading: Vector2 = wedge["dir"]
		if dist > pad and heading.dot(delta) + pad < dist * cos(float(wedge["angle"])):
			return {}
		var radial := delta.normalized() if dist > 0.001 else heading
		return {"direction": radial, "position": pos - radial * minf(pad, dist)}

	var reach := width + pad
	for i in range(0, lines.size(), 2):
		var start: Vector2 = lines[i]
		var end: Vector2 = lines[i + 1]
		var closest := Geometry2D.get_closest_point_to_segment(pos, start, end)
		if closest.distance_squared_to(pos) <= reach * reach:
			return {"direction": start.direction_to(end), "position": pos + (closest - pos).limit_length(pad)}
	return {}


static func _resolve(sim, job: Dictionary) -> void:
	var cast: Dictionary = job["cast"]
	var effect: Dictionary = job["effect"]
	var path: String = cast["path"]
	var lines: Array = job["lines"]
	var width: float = job["width"]
	if effect.has("wind"):
		var flight: Dictionary = effect["wind"]
		var t: float = effect["t"]
		var from: Vector2 = flight["pos"]
		var a: Vector2 = sim.player_pos if effect["returning"] else flight["origin"]
		var b: Vector2 = flight["tip"]
		var control := a.lerp(b, 0.5) + (flight["bow"] as Vector2) * (-0.7 if effect["returning"] else 1.0)
		var next := a.lerp(control, t).lerp(control.lerp(b, t), t)
		flight["pos"] = next
		lines = _line(from, next)
	elif effect.has("hooks"):
		lines = []
		for hook in effect["hooks"]:
			var unit: Dictionary = hook["target"]
			var tip: Vector2 = unit["pos"] if not unit.is_empty() and float(unit["hp"]) > 0.0 else hook["tip"]
			lines.append(tip)
			lines.append(sim.player_pos)

	_show_attack(sim, cast, lines, width, effect)
	if effect.has("next_preview"):
		_show_attack(sim, cast, effect["next_preview"], width, {"preview": true, "life": 0.26})
	if bool(effect.get("cut_props", false)):
		for prop in sim.event_state.get("pillars", []):
			if bool(prop.get("alive", false)) and not _contact(prop["pos"], 0.0, lines, width, {}).is_empty():
				sim.damage_arena_prop(prop, float(job["power"]))

	var struck: Dictionary = effect.get("hits", {})
	var cap := int(effect.get("cap", 100))
	var trigger_traits := not bool(cast["special"]) and not bool(effect.get("derived", false))
	var hit_count := 0
	for foe in sim.enemies.duplicate():
		var uid := int(foe["uid"])
		var pos: Vector2 = foe["pos"]
		var earlier := int(struck.get(uid, 0))
		if earlier >= cap or float(foe["hp"]) <= 0.0:
			continue
		var contact := _contact(pos, float(foe["radius"]), lines, width, effect.get("wedge", {}))
		if contact.is_empty():
			continue
		struck[uid] = earlier + 1
		hit_count += 1
		var multiplier := 1.0
		if float(foe["hp"]) <= float(foe["max_hp"]) * float(effect.get("threshold", 0.0)):
			multiplier *= float(effect.get("execute", 1.0))
		if bool(foe["is_elite"]):
			multiplier *= float(effect.get("heavy", 1.0))
		multiplier *= 1.0 + float(effect.get("overlap", 0.0)) * float(earlier > 0)
		var mark: String = effect.get("mark", "")
		if not mark.is_empty():
			if float(foe.get(mark, 0.0)) > sim.elapsed:
				multiplier *= float(effect.get("marked_bonus", 1.0))
			foe[mark] = sim.elapsed + 1.55
		if float(foe["slow_t"]) > 0.0:
			multiplier *= float(effect.get("slow_bonus", 1.0))
		if float(effect.get("slow", 0.0)) > 0.0:
			foe["slow_t"] = maxf(float(foe["slow_t"]), 1.2)
			foe["slow_ratio"] = maxf(float(foe["slow_ratio"]), float(effect["slow"]))
		if bool(effect.get("pull", false)) and not bool(foe["is_elite"]):
			foe["kb_vel"] = (foe.get("kb_vel", Vector2.ZERO) as Vector2) + pos.direction_to(sim.player_pos) * 230.0
		sim._damage_enemy(foe, float(job["power"]) * multiplier, trigger_traits, trigger_traits, path, 0.0, 0.0,
			lines[0], float(effect.get("push", 0.0)), cast["options"], contact)

	if hit_count > 0 and bool(effect.get("steal", false)):
		var maximum := 3 if bool(cast["focus"]) else 2
		var stacks := int(sim.weapon_runtime.get("theft_stacks", 0))
		sim.weapon_runtime["theft_stacks"] = maximum if bool(cast["special"]) else mini(maximum, stacks + 1)
		sim.weapon_runtime["theft_until"] = sim.elapsed + 3.2


static func _show_attack(sim, cast: Dictionary, lines: Array, width: float, effect: Dictionary) -> void:
	if lines.size() < 2:
		return
	const MAX_VISIBLE_EFFECTS := 48
	var path: String = cast["path"]
	var life := float(effect.get("life", 0.24 if bool(cast["special"]) else 0.18))
	var visual: Dictionary = {}
	var reuse := false
	var points := PackedVector2Array(lines)
	var travel := 0.0
	var returning := effect.has("hooks")
	if effect.has("wind"):
		var flight: Dictionary = effect["wind"]
		visual = flight.get("visual", {})
		reuse = not visual.is_empty() and sim.fx_ten_paths.has(visual)
		returning = bool(effect["returning"])
		if reuse and returning == bool(visual["returning"]):
			points = visual["points"]
			if points.size() >= 5:
				points.remove_at(0)
			points.append(lines[1])
		# Keep the blade visible at the apex between its outbound and return sweeps.
		var at_apex := not returning and float(effect["t"]) >= 0.99
		life = (0.45 if bool(cast["special"]) else 0.19) if at_apex else 0.14
		travel = 0.05 if returning else 0.043
		if not reuse:
			visual = {}
			flight["visual"] = visual

	var stroke := PackedVector2Array()
	if path in ["cloud", "sound", "dream", "star"] and points.size() > 2:
		stroke.append(points[0])
		for i in range(1, points.size(), 2):
			stroke.append(points[i])
	var bounds := Rect2(points[0], Vector2.ZERO)
	for p in points:
		bounds = bounds.expand(p)
	var motion: Vector2 = effect.get("drift", Vector2.ZERO)
	visual.merge({
		"path": path, "points": points, "stroke": stroke, "color": cast["color"], "special": cast["special"],
		"width": width, "bounds": bounds.grow(maxf(width, 90.0) + motion.length() * life),
		"drift": motion, "wedge": effect.get("wedge", {}), "returning": returning,
		"paired": bool(effect.get("art_each", false)), "travel": travel, "left": life, "max_left": life,
		"preview": bool(effect.get("preview", false)),
	}, true)
	if not reuse:
		if sim.fx_ten_paths.size() >= MAX_VISIBLE_EFFECTS:
			sim.fx_ten_paths.pop_front()
		sim.fx_ten_paths.append(visual)


static func _sword(sim, cast: Dictionary, origin: Vector2, target: Vector2, dir: Vector2) -> void:
	var reach := float(cast["reach"])
	var distance := origin.distance_to(target)
	if not bool(cast["special"]):
		const WING_ANGLE := PI / 8.0
		var forward := dir.rotated(-WING_ANGLE) if distance > reach * 0.83 + 17.0 else dir
		var cuts := _line(origin + forward * 12.0, origin + forward * reach * 0.83)
		for side in [-1.0, 1.0]:
			var wing := forward.rotated(WING_ANGLE * side)
			cuts.append_array(_line(origin + wing * 18.0, origin + wing * reach))
		_queue(sim, cast, 0.0, cuts, 1.0, 17.0, {"cut_props": true, "life": 0.19})
		return
	var side := dir.orthogonal()
	var focus := origin + dir * clampf(distance, reach * 0.34, reach)
	var rails := []
	var cross := []
	for sign_value in [-1.0, 1.0]:
		var offset := side * (reach * 0.17 * float(sign_value))
		rails.append_array(_line(origin + dir * 36.0 + offset, origin + dir * reach + offset))
		var diagonal := dir * (reach * 0.30) - side * (reach * 0.26 * float(sign_value))
		cross.append_array(_line(focus - diagonal, focus + diagonal))
	_show_attack(sim, cast, rails, 24.0, {"preview": true, "life": 0.14})
	_queue(sim, cast, 0.14, rails, 1.0, 24.0, {"next_preview": cross, "life": 0.22})
	_queue(sim, cast, 0.40, cross, 1.0, 24.0, {"life": 0.22})


static func _wind(sim, cast: Dictionary, origin: Vector2, target: Vector2, dir: Vector2) -> void:
	var special: bool = cast["special"]
	var focus: bool = cast["focus"]
	var angles := [-0.49, 0.49, -0.18, 0.18] if special else ([0.08, -0.08] if bool(cast["support"]) else [0.0])
	for i in range(angles.size()):
		var heading := dir.rotated(float(angles[i]))
		var length := minf(float(cast["reach"]) * 1.2, maxf(92.0, origin.distance_to(target) + (85.0 if special else 52.0)))
		var flight := {"origin": origin, "tip": origin + heading * length, "pos": origin,
			"bow": heading.orthogonal() * (52.0 if i % 2 == 0 else -52.0)}
		var outward := {}
		var inward := {}
		var start := float(i) * 0.07 if special else 0.0
		var weight := 0.72 if special else (1.0 if i == 0 else 0.70)
		for step in range(1, 7):
			var t := float(step) / 6.0
			_queue(sim, cast, start + t * 0.26, [], weight * 0.9, 14.0,
				{"wind": flight, "t": t, "returning": false, "hits": outward, "cap": 1})
			_queue(sim, cast, (0.66 if special else 0.40) + t * 0.30, [], weight * (1.45 if focus else 1.0), 22.0 if focus else 14.0,
				{"wind": flight, "t": 1.0 - t, "returning": true, "hits": inward, "cap": 1,
				"push": 55.0 if focus else 0.0, "derived": true})


static func _light(sim, cast: Dictionary, origin: Vector2, target: Vector2, dir: Vector2) -> void:
	var focus: bool = cast["focus"]
	if bool(cast["special"]):
		var prisms := [target + dir * 135.0, target + dir.rotated(2.83) * 135.0, target + dir.rotated(-2.83) * 135.0]
		var start := origin
		var hits := {}
		for i in range(7):
			var end: Vector2 = prisms[i % 3]
			_queue(sim, cast, float(i) * 0.065, _line(start, end), 0.95 + float(i) * 0.06, 19.0,
				{"slow": 0.20, "hits": hits, "cap": 3})
			start = end
		return
	var start := origin
	var end := target + dir * 28.0
	var used: Array = []
	var primary: Dictionary = sim._nearest_enemy(target, 36.0)
	if not primary.is_empty():
		used.append(primary["uid"])
	for i in range(4 if bool(cast["support"]) else 3):
		_queue(sim, cast, float(i) * 0.06, _line(start, end), 1.0 + (float(i) * 0.25 if focus else 0.0), 15.0,
			{"slow": 0.20 if focus and i > 0 else 0.0, "derived": i > 0})
		var previous := start.direction_to(end)
		start = end
		var next: Dictionary = sim._nearest_enemy(start, minf(float(cast["reach"]) * 0.48, 250.0), -1, used)
		if not next.is_empty():
			used.append(next["uid"])
			end = next["pos"]
		else:
			end = start + previous.rotated(1.12 if i % 2 == 0 else -1.85) * 135.0


static func _dark(sim, cast: Dictionary, center: Vector2, dir: Vector2) -> void:
	var special: bool = cast["special"]
	var focus: bool = cast["focus"]
	var support: bool = cast["support"]
	var angles := [PI * 0.25, -PI * 0.25, 0.0, PI * 0.5] if special else [PI * 0.25, -PI * 0.25]
	var length := 140.0 if special else (100.0 if support else 74.0)
	var hits := {}
	var close := []
	for i in range(angles.size()):
		var delta := dir.rotated(float(angles[i])) * length
		var split := _line(center - delta, center + delta)
		close.append_array(split)
		_queue(sim, cast, float(i) * 0.065, split, 0.72, 22.0 if special else 18.0,
			{"threshold": 0.50 if focus else 0.35, "execute": 1.8 if focus else 1.4,
			"hits": hits, "overlap": 0.48 if support and not special else 0.0, "derived": i > 0})
	if special:
		_queue(sim, cast, 0.36, close, 0.85, 26.0, {"threshold": 0.50, "execute": 1.82, "art_each": true})


static func _sound(sim, cast: Dictionary, origin: Vector2, dir: Vector2) -> void:
	var special: bool = cast["special"]
	var focus: bool = cast["focus"]
	var support: bool = cast["support"]
	var lanes := [0.0, -0.45, 0.45] if special else [0.0]
	var length := float(cast["reach"]) + 40.0
	for lane in range(lanes.size()):
		var heading := dir.rotated(float(lanes[lane]))
		var hits := {}
		for beat in range(4 if support and not special else 3):
			var inner := length * float([0.0, 0.30, 0.62, 0.90][beat])
			var outer := length * float([0.38, 0.70, 1.04, 1.28][beat])
			var arc := float([0.42, 0.56, 0.72, 0.82][beat]) + (0.09 if support else 0.0)
			var line := []
			for segment in range(9):
				line.append(origin + heading.rotated(lerpf(-arc, arc, float(segment) / 8.0)) * ((inner + outer) * 0.5))
			_queue(sim, cast, float(lane) * 0.10 + float(beat) * 0.14, _polyline(line), 0.85 + float(beat) * 0.15, (outer - inner) * 0.5,
				{"wedge": {"origin": origin, "dir": heading, "near": inner, "far": outer, "angle": arc},
				"slow": 0.42 if special else (0.20 if focus else 0.0), "push": 105.0,
				"mark": "ten_echo_until" if focus else "", "marked_bonus": 1.35,
				"derived": beat > 0 or lane > 0, "hits": hits, "cap": 3 if focus else 2})


static func _star(sim, cast: Dictionary, origin: Vector2, target: Vector2, dir: Vector2) -> void:
	var special: bool = cast["special"]
	var focus: bool = cast["focus"]
	var anchors := [target]
	if special:
		var pattern := [Vector2(-165, -48), Vector2(-112, -17), Vector2(-57, -29),
			Vector2(0, 0), Vector2(78, 8), Vector2(91, 86), Vector2(-3, 76)]
		anchors.clear()
		for point in pattern:
			anchors.append(target + point.rotated(dir.angle()))
	else:
		var count := 4 if bool(cast["support"]) else 3
		var used: Array = []
		var primary: Dictionary = sim._nearest_enemy(target, 30.0)
		if not primary.is_empty():
			used.append(primary["uid"])
		for i in range(1, count):
			var prev: Vector2 = anchors.back()
			var other: Dictionary = sim._nearest_enemy(prev, 230.0 if count == 3 else 290.0, -1, used)
			if not other.is_empty() and origin.distance_to(other["pos"]) <= float(cast["reach"]) + 110.0:
				used.append(other["uid"])
				anchors.append(other["pos"])
			else:
				anchors.append(prev + dir.rotated(0.85 if i % 2 == 0 else -0.85) * 70.0)

	for i in range(anchors.size()):
		var anchor: Vector2 = anchors[i]
		_queue(sim, cast, float(i) * 0.03, _line(anchor - dir * 13.0, anchor + dir * 13.0), 0.44, 16.0,
			{"derived": i > 0})
	var width := 28.0 if focus or special else 20.0
	_queue(sim, cast, 0.24 if special else 0.15, _polyline(anchors), 1.0, width, {"art_each": true})
	if focus or special:
		anchors.reverse()
		_queue(sim, cast, 0.43, _polyline(anchors), 0.65 if special else 0.55, width,
			{"derived": true, "art_each": true})
	if special:
		_queue(sim, cast, 0.60, _line(anchors[0], anchors[3]), 1.1, width)


static func _cloud(sim, cast: Dictionary, origin: Vector2, dir: Vector2) -> void:
	var special: bool = cast["special"]
	var focus: bool = cast["focus"]
	var support: bool = cast["support"]
	var span := 240.0 if special else (210.0 if support else 160.0)
	var width := 32.0 if special else (30.0 if support else 24.0)
	var life := 2.0 if special else (2.2 if support else 1.6)
	var drift := dir * 145.0 + dir.orthogonal() * clampf((sim.player_vel as Vector2).dot(dir.orthogonal()) * 0.28, -95.0, 95.0)
	for band in range(2 if special else 1):
		for i in range(ceili(life / 0.25)):
			var center := origin + dir * 68.0 + drift * float(i) * 0.25
			var points := []
			for segment in range(7):
				var t := float(segment) / 6.0
				points.append(center + dir * (t - 0.5) * span
					+ dir.orthogonal() * sin(t * TAU) * (38.0 if band == 0 else -38.0))
			_queue(sim, cast, float(band) * 0.18 + float(i) * 0.25, _polyline(points), 0.46, width,
				{"slow": 0.35 if focus else 0.20, "slow_bonus": 1.30 if focus else 1.0,
				"derived": i > 0 or band > 0, "drift": drift})


static func _dream(sim, cast: Dictionary, origin: Vector2, target: Vector2, dir: Vector2) -> void:
	var focus: bool = cast["focus"]
	var support: bool = cast["support"]
	var effect := {"mark": "ten_dream_until", "marked_bonus": 1.45 if focus else 1.0,
		"slow": 0.35 if support else 0.20}
	if bool(cast["special"]):
		var vertices := [target + dir * 115.0,
			target + dir.rotated(2.12) * 113.0, target + dir.rotated(-2.12) * 113.0]
		var used: Array = []
		for i in range(vertices.size()):
			var near: Dictionary = sim._nearest_enemy(vertices[i], 56.0, -1, used)
			if not near.is_empty() and origin.distance_to(near["pos"]) <= float(cast["reach"]) + 90.0:
				used.append(near["uid"])
				vertices[i] = near["pos"]
		for i in range(3):
			_queue(sim, cast, float(i) * 0.07, _line(vertices[i], vertices[(i + 1) % 3]), 0.76, 23.0, effect)
		var center: Vector2 = (vertices[0] + vertices[1] + vertices[2]) / 3.0
		for i in range(3):
			var points := []
			for v in vertices:
				points.append(center.lerp(v, float([0.75, 0.42, 0.12][i])))
			_queue(sim, cast, 0.24 + float(i) * 0.10, _polyline(points, true), 0.60 + float(i) * 0.15, 20.0, effect)
		return

	var points := []
	for i in range(13):
		var t := float(i) / 12.0 * TAU
		points.append(target + Vector2(sin(t) * 105.0, sin(t * 2.0) * 52.0).rotated(dir.angle() + 0.22))
	var flight := effect.duplicate()
	flight["hits"] = {}
	flight["cap"] = 2
	for i in range(12):
		_queue(sim, cast, float(i) * 0.04, _line(points[i], points[i + 1]), 0.60, 14.0, flight)
	var powder := effect.duplicate()
	powder["derived"] = true
	for i in range(8 if support else 4):
		_queue(sim, cast, 0.35 + float(i) * 0.32, _polyline(points), 0.25, 12.0, powder)


static func _blade(sim, cast: Dictionary, origin: Vector2, dir: Vector2) -> void:
	var length: float = cast["reach"]
	var special: bool = cast["special"]
	var support: bool = cast["support"]
	var focus: bool = cast["focus"]
	var key := "ten_blade_%d" % int(cast["slot"])
	var step := int(sim.weapon_runtime.get(key, 0)) + 1
	if not special:
		var cycle := 2 if support else 3
		sim.weapon_runtime[key] = step % cycle
		if step < cycle:
			var stride: bool = (sim.player_vel as Vector2).dot(dir) > 35.0
			var reach := length * (1.25 if support else 1.0) + (35.0 if stride else 0.0)
			_queue(sim, cast, 0.0, _line(origin, origin + dir * reach), 1.15 if stride else 1.0, 18.0)
			return

	var cuts := [0.0, 0.42, -0.42] if special else [-0.18, 0.0, 0.18]
	var hits := {}
	for i in range(cuts.size()):
		var heading := dir.rotated(float(cuts[i]))
		var edge := origin + heading * (length + 32.0)
		_queue(sim, cast, float(i) * (0.09 if special else 0.045), _line(origin, edge), 0.85 if special else 1.25, 36.0,
			{"hits": hits, "cap": 3 if special else 1, "heavy": 1.35 if focus else 1.0, "push": 150.0})
	if special:
		_queue(sim, cast, 0.36, _line(origin, origin + dir * (length + 70.0)), 1.23, 29.0,
			{"hits": hits, "overlap": 0.45, "heavy": 1.35 if focus else 1.0})


static func _phantom(sim, cast: Dictionary, origin: Vector2, target: Vector2, dir: Vector2) -> void:
	var width := 24.0 if bool(cast["support"]) else 16.0
	var focus: bool = cast["focus"]
	var reach: float = cast["reach"]
	if bool(cast["special"]):
		var span := clampf(reach * 0.60, 150.0, 230.0)
		for i in range(2):
			var delta := dir.rotated(float(i) * PI * 0.5) * span
			var a := target - delta
			var b := target + delta
			_queue(sim, cast, float(i) * 0.16, [a, b, b, a], 1.15, width + 4.0, {"art_each": true})
			_queue(sim, cast, 0.09 + float(i) * 0.16, _line(target - delta * 0.28, target + delta * 0.28),
				0.9 if focus else 0.6, width + 9.0, {"slow": 0.30 if focus else 0.0, "derived": true})
		return
	var lateral := clampf((sim.player_vel as Vector2).dot(dir.orthogonal()) / 220.0, -1.0, 1.0)
	var mirror := target + dir.rotated(lateral * 0.38) * clampf(origin.distance_to(target), 110.0, reach * 0.85)
	var mirror_dir := mirror.direction_to(target)
	_queue(sim, cast, 0.0, [origin, target + dir * 90.0, mirror, target + mirror_dir * 90.0], 1.0, width, {"art_each": true})
	_queue(sim, cast, 0.08, _line(target - dir * 72.0, target + dir * 72.0), 0.63 if focus else 0.42, width,
		{"slow": 0.30 if focus else 0.0, "derived": true})
	if bool(cast["support"]):
		_queue(sim, cast, 0.26, _line(mirror, target + mirror_dir * 64.0), 0.56, width, {"derived": true})


static func _theft(sim, cast: Dictionary, origin: Vector2, target: Vector2, dir: Vector2) -> void:
	var special: bool = cast["special"]
	var support: bool = cast["support"]
	var primary: Dictionary = sim._nearest_enemy(target, 44.0)
	var hooks := [{"target": primary, "tip": target + dir * 24.0}]
	var used := []
	if not primary.is_empty():
		used.append(primary["uid"])
	if special:
		for i in range(3):
			var other: Dictionary = sim._nearest_enemy(origin, float(cast["reach"]) + 80.0, -1, used)
			if other.is_empty():
				break
			used.append(other["uid"])
			hooks.append({"target": other, "tip": other["pos"]})
		while hooks.size() < 3:
			var phantom_tip := target + dir.rotated(0.52 if hooks.size() == 1 else -0.52) * 64.0
			hooks.append({"target": {}, "tip": phantom_tip})
	for i in range(hooks.size()):
		_queue(sim, cast, float(i) * 0.05, _line(origin, hooks[i]["tip"]), 0.70, 16.0,
			{"derived": i > 0})
	if support and not special:
		var other: Dictionary = sim._nearest_enemy(target, 190.0, -1, used)
		if not other.is_empty():
			_queue(sim, cast, 0.065, _line(target, other["pos"]), 0.65, 15.0, {"derived": true})
	_queue(sim, cast, 0.42 if special else 0.22, [], 1.25 if special else (1.45 if support else 1.0), 24.0,
		{"hooks": hooks, "steal": true, "pull": true, "derived": true, "art_each": special})
