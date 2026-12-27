extends RefCounted

# Each row in the generated sheets is three hand-painted animation cels.
const FLIGHT := "res://art/mod/vfx/gu_flight_frames.png"
const ELEMENT_FLIGHT := "res://art/mod/vfx/gu_element_frames.png"
const STRIKE := "res://art/mod/vfx/gu_strike_frames.png"
const BURST := "res://art/mod/vfx/gu_burst_frames.png"
const CELL := Vector2(256, 192)
const SIGNATURE = preload("res://app/gu_signature_art.gd")


static func prepare(paint) -> void:
	for sheet in [FLIGHT, ELEMENT_FLIGHT, STRIKE, BURST]:
		paint.prepare(sheet)


static func _project(cam, point: Vector2, elevation := 0.0) -> Vector2:
	return cam.project(point, elevation) if cam is Object else point + cam


static func _tint(color: Color, alpha: float) -> Color:
	# Mix the path color into the painted palette without crushing the highlights.
	return Color(Color.WHITE.lerp(color.lightened(0.22), 0.62), clampf(alpha, 0.0, 1.0))


static func _cel(ui: CanvasItem, paint, sheet: String, row: int, frame: int, center: Vector2,
		size: Vector2, tint: Color, angle := 0.0) -> bool:
	var texture: Texture2D = paint._texture(sheet)
	if texture == null:
		return false
	var source := Rect2(Vector2(frame, row) * CELL, CELL)
	ui.draw_set_transform(center, angle)
	ui.draw_texture_rect_region(texture, Rect2(-size * 0.5, size), source, tint)
	ui.draw_set_transform(Vector2.ZERO)
	return true


static func _flight_row(path: String) -> int:
	match path:
		"moon", "blade", "ice":
			return 0
		"lightning", "light", "rule", "formation", "star", "space", "time", "wisdom":
			return 2
		"flame", "blood", "refinement":
			return 3
		"poison", "soul", "dream", "dark", "shadow", "theft", "phantom":
			return 4
		"bone", "wood", "metal", "strength", "earth", "enslavement", "transformation", "human":
			return 5
		_:
			return 1


static func _burst_row(path: String) -> int:
	match path:
		"flame", "strength", "earth", "human", "transformation", "blood", "refinement":
			return 0
		"soul", "shadow", "dark", "dream", "phantom", "theft", "poison", "rule", "formation":
			return 1
		_:
			return 2


static func draw_projectile(ui: CanvasItem, paint, p: Dictionary, point: Vector2, world: Vector2,
		cam, elev: float, size: float, opacity: float, time: float, trail_opacity: float) -> bool:
	var velocity: Vector2 = p["vel"]
	var heading := point.direction_to(_project(cam, world + velocity.normalized() * 12.0, elev))
	var color: Color = p["color"]
	var path: String = p["path"]
	var id := str(p.get("wopts", {}).get("gu_id", ""))
	var variant := int(SIGNATURE.ANIMATED.get(id, _flight_row(path)))
	var sheet := ELEMENT_FLIGHT if variant >= 3 else FLIGHT
	var row := variant % 3
	var frame := [0, 1, 2, 1][posmod(floori(time * 14.0 + float(p["max_dist"]) * 0.025), 4)] as int
	var signature_size := Vector2.ONE * size * 1.17
	var signature_center := point - heading * size * 0.25
	if SIGNATURE.regions.has(id):
		var elapsed := maxf(0.0, float(p["max_dist"]) - float(p["dist_left"])) / maxf(1.0, velocity.length())
		var pulse := 1.0 + 0.13 * sin(elapsed * 27.0)
		var tilt := 0.0
		if id == "weapon_ri_flying_leaf_gu":
			tilt = sin(time * 25.0) * 0.52
		elif id in ["weapon_ri_enslavement_wolf", "weapon_ri_white_boar_gu"]:
			signature_center.y -= (0.5 + 0.5 * sin(elapsed * 30.0)) * size * 0.10
		var history: PackedVector2Array = p.get("_draw_trail", PackedVector2Array())
		if trail_opacity > 0.02 and history.size() >= 3:
			var behind := _project(cam, history[1], elev)
			var earlier := _project(cam, history[0], elev)
			if behind.distance_squared_to(point) > 25.0 and earlier.distance_squared_to(behind) > 1.0:
				var tangent := earlier.direction_to(behind)
				_cel(ui, paint, sheet, row, frame, behind - tangent * size * 0.25,
					Vector2(size, size * 0.47), _tint(color, opacity * trail_opacity * 0.34), tangent.angle())
		if SIGNATURE.draw(ui, paint, id, signature_center, signature_size * pulse, opacity, heading.angle() + tilt):
			return true
	var extent := Vector2(size * 1.03, size * 0.64)
	var source := point - heading * extent.x * 0.38
	if trail_opacity > 0.02:
		var history: PackedVector2Array = p.get("_draw_trail", PackedVector2Array())
		if history.size() >= 3:
			var behind := _project(cam, history[1], elev)
			var earlier := _project(cam, history[0], elev)
			if behind.distance_squared_to(point) > 16.0 and earlier.distance_squared_to(behind) > 1.0:
				var tangent := earlier.direction_to(behind)
				_cel(ui, paint, sheet, row, 2, behind - tangent * extent.x * 0.26,
					extent * 0.69, _tint(color, opacity * trail_opacity * 0.25), tangent.angle())
	return _cel(ui, paint, sheet, row, frame, source, extent, _tint(color, opacity), heading.angle())


static func draw_slash(ui: CanvasItem, paint, cam, slash: Dictionary, age: float) -> bool:
	var center: Vector2 = slash["pos"]
	var dir: Vector2 = slash["dir"]
	var radius: float = slash["radius"]
	var color: Color = slash["color"]
	var path: String = slash["path"]
	var row := 1 if path in ["strength", "earth", "transformation", "enslavement", "bone"] else 0
	var frame := _phase(age, 0.14, 0.58)
	var elevation := 16.0 if cam is Object and cam.enabled else 0.0
	var start := _project(cam, center, elevation)
	var end := _project(cam, center + dir * radius, elevation)
	var reach := start.distance_to(end)
	var stroke := start.direction_to(end).rotated(lerpf(-0.31, 0.25, age))
	var extent := Vector2(reach * 1.26, reach * 1.52) * lerpf(0.88, 1.14, age)
	var id := str(slash.get("gu_id", ""))
	var at := start + stroke * reach * 0.53
	var fade := 1.0 - smoothstep(0.37, 1.0, age)
	var angle := stroke.angle()
	if id == "weapon_ri_giant_spirit_body_gu":
		at.y -= lerpf(reach * 0.53, 0.0, smoothstep(0.0, 0.40, age))
		angle = 0.0
	if SIGNATURE.draw(ui, paint, id, at, extent, fade, angle):
		return true
	return _cel(ui, paint, STRIKE, row, frame, start + stroke * reach * 0.53, extent,
		_tint(color, fade), stroke.angle())


static func draw_ray(ui: CanvasItem, paint, a: Vector2, b: Vector2, color: Color,
		age: float, width := 1.0) -> bool:
	if a.distance_squared_to(b) < 1.0:
		return true
	var frame := _phase(age, 0.10, 0.63)
	var start := a.lerp(b, smoothstep(0.38, 1.0, age) * 0.43)
	var end := a.lerp(b, lerpf(0.90, 1.0, smoothstep(0.0, 0.23, age)))
	var length := start.distance_to(end)
	return _cel(ui, paint, STRIKE, 2, frame, start.lerp(end, 0.5), Vector2(length * 1.12, (16.0 + 22.0 * (1.0 - age)) * width),
		_tint(color, 1.0 - smoothstep(0.38, 1.0, age)), start.angle_to_point(end))


static func _phase(age: float, peak: float, decay: float) -> int:
	if age < peak:
		return 0
	if age < decay:
		return 1
	return 2


static func _burst(ui: CanvasItem, paint, center: Vector2, radius: float, color: Color, path: String,
		age: float, alpha: float, flatten: float, spin := 0.0) -> bool:
	var frame := _phase(age, 0.20, 0.61)
	var spread := (0.64 + 0.50 * smoothstep(0.0, 0.75, age))
	var size := Vector2(2.0, 1.54 * flatten) * radius * spread
	return _cel(ui, paint, BURST, _burst_row(path), frame, center, size, _tint(color, alpha), spin)


static func draw_pulse(ui: CanvasItem, paint, cam, ring: Dictionary, age: float) -> bool:
	var world: Vector2 = ring["pos"]
	var scale_factor: float = cam.scale_at(world) if cam is Object else 1.0
	var slope: float = cam.slope if cam is Object and cam.enabled else 1.0
	var id := str(ring.get("gu_id", ""))
	var radius := float(ring["radius"]) * scale_factor
	var at := _project(cam, world)
	var fade := 1.0 - smoothstep(0.27, 1.0, age)
	if id == "weapon_ri_luck_koi":
		return _burst(ui, paint, at, radius, ring["color"], "water", age, fade, slope)
	var extent := Vector2.ONE * radius * lerpf(1.38, 2.16, smoothstep(0.0, 0.73, age))
	if SIGNATURE.draw(ui, paint, id, at, extent, fade):
		return true
	return _burst(ui, paint, at, radius, ring["color"], ring["attack_path"], age, fade, slope)


static func draw_koi_drop(ui: CanvasItem, paint, cam, view: Rect2, pending: Dictionary, step_lag: float) -> void:
	var world: Vector2 = pending["pos"]
	var scale_factor: float = cam.scale_at(world) if cam is Object else 1.0
	var radius := float(pending["radius"]) * scale_factor
	var landing := _project(cam, world)
	if not view.grow(radius * 2.0).has_point(landing):
		return
	# Follow the same fixed time as the queued hit, including pauses on impact.
	var duration := maxf(0.01, float(pending["max_left"]))
	var progress := 1.0 - clampf((float(pending["left"]) + step_lag) / duration, 0.0, 1.0)
	var height := radius * 1.22 * (1.0 - progress * progress)
	var size := Vector2.ONE * radius * lerpf(1.20, 1.60, progress)
	SIGNATURE.draw(ui, paint, "weapon_ri_luck_koi", landing - Vector2(0.0, height), size,
		lerpf(0.45, 1.0, smoothstep(0.0, 0.28, progress)), lerpf(0.75, 0.19, progress))


static func draw_field(ui: CanvasItem, paint, cam, world: Vector2, radius: float, color: Color,
		path: String, tick: float, time: float, alpha: float, gu_id := "", secondary := 1.0) -> bool:
	var center := _project(cam, world)
	var extent := Vector2(2.16, 1.5 * float(cam.slope)) * radius * float(cam.scale_at(world))
	var row := _burst_row(path)
	var pulse := sin(tick * PI)
	if SIGNATURE.draw(ui, paint, gu_id, center, Vector2.ONE * extent.x * lerpf(0.89, 1.0, pulse),
			alpha * lerpf(0.75, 1.0, pulse)):
		return true
	var painted := _cel(ui, paint, BURST, row, 2, center, extent, _tint(color, alpha * 0.77))
	if secondary <= 0.02:
		return painted
	return _cel(ui, paint, BURST, row, 1, center, extent * lerpf(0.84, 1.0, tick),
		_tint(color, secondary * alpha * (0.22 + 0.52 * pulse)), sin(time * 1.2) * 0.12) or painted


static func draw_path_attack(ui: CanvasItem, paint, effect: Dictionary, points: PackedVector2Array,
		path: String, age: float, detailed: bool) -> bool:
	var color: Color = effect["color"]
	var strength := 1.0 - smoothstep(0.30, 1.0, age)
	var power := 1.25 if bool(effect["special"]) else 1.0
	var frame := _phase(age, 0.16, 0.60)
	var a := points[0]
	var painted := false
	if SIGNATURE.PATHS.has(path):
		var id := "weapon_ri_" + str(SIGNATURE.PATHS[path])
		if path == "sword" and bool(effect.get("preview", false)):
			strength *= 0.30
		if _draw_path_signature(ui, paint, id, path, points, power, age, strength, detailed):
			return true
	if path == "sword":
		return false
	match path:
		"wind":
			var head := points[-1]
			var heading := points[-2].direction_to(head)
			return _cel(ui, paint, FLIGHT, 0, frame, head - heading * 33.0 * power, Vector2(88, 54) * power, _tint(color, strength), heading.angle())
		"light", "star":
			for i in range(0, points.size() - 1, 2):
				var end := points[i + 1]
				painted = draw_ray(ui, paint, points[i], end, color, age, 0.85) or painted
				if detailed or i == 0:
					painted = _burst(ui, paint, end, 25.0 * power, color, path, age, strength, 1.0) or painted
		"sound":
			var mid := points[points.size() >> 1]
			var across := a.distance_to(points[-1])
			var facing := a.lerp(points[-1], 0.5).direction_to(mid)
			var size := Vector2(maxf(49.0, across * 0.90), maxf(55.0, across * 1.15))
			return _cel(ui, paint, STRIKE, 0, frame, mid, size, _tint(color, strength), facing.angle())
		"cloud", "dream":
			var last := points.size() - 1
			var count := mini((points.size() >> 1), 3 if detailed else 1)
			for i in range(count):
				var index := mini(last, roundi(float(last) * (float(i) + 0.5) / float(count)))
				var size := 56.0 if path == "cloud" else 44.0
				painted = _burst(ui, paint, points[index], size * power, color, path, age, strength * 0.78, 0.92) or painted
		_:
			for i in range(0, mini(points.size(), 8 if detailed else 4) - 1, 2):
				var start := points[i]
				var end := points[i + 1]
				var distance := start.distance_to(end)
				var heading := start.direction_to(end)
				var at := start.lerp(end, lerpf(0.28, 0.83, smoothstep(0.0, 0.71, age)))
				var slash := path in ["blade", "dark"]
				var size := Vector2(clampf(distance * 0.83, 45.0, 160.0), 65.0 * power)
				painted = _cel(ui, paint, STRIKE if slash else ELEMENT_FLIGHT, 0 if slash else 1, frame,
					at, size, _tint(color, strength), heading.angle()) or painted
	return painted


static func _draw_path_signature(ui: CanvasItem, paint, id: String, path: String, points: PackedVector2Array,
		power: float, age: float, alpha: float, detailed: bool) -> bool:
	var first := points[0]
	var last := points[-1]
	if path == "wind":
		var direction := points[-2].direction_to(last)
		return SIGNATURE.draw(ui, paint, id, last - direction * 13.0, Vector2.ONE * 88.0 * power,
			alpha, direction.angle() + sin(age * PI) * 0.48)
	if path == "sound":
		var middle := points[points.size() >> 1]
		var facing := first.lerp(last, 0.5).direction_to(middle)
		var extent := clampf(first.distance_to(last), 70.0, 225.0) * lerpf(0.82, 1.14, age)
		return SIGNATURE.draw(ui, paint, id, middle, Vector2.ONE * extent, alpha, facing.angle())
	if path in ["cloud", "dream"]:
		var count := mini(points.size() >> 1, 3 if detailed and path == "cloud" else 1)
		var painted := false
		for i in range(count):
			var index := mini(points.size() - 2, floori((float(i) + 0.5) * float(points.size() - 1) / count))
			var start := points[index]
			var end := points[index + 1]
			var at := start.lerp(end, lerpf(0.24, 0.84, age))
			var size := Vector2(130, 92) if path == "cloud" else Vector2(93, 75 + 16 * sin(age * TAU * 2.0))
			painted = SIGNATURE.draw(ui, paint, id, at, size * power, alpha * 0.86, start.angle_to_point(end) * 0.48) or painted
		return painted
	var painted := false
	var count := mini(points.size(), 12 if detailed else 6)
	for i in range(0, count - 1, 2):
		var start := points[i]
		var end := points[i + 1]
		var distance := start.distance_to(end)
		var angle := start.angle_to_point(end)
		if path == "star":
			if distance > 35.0:
				painted = draw_ray(ui, paint, start, end, Color("95c3e4"), age, 0.48) or painted
			painted = SIGNATURE.draw(ui, paint, id, end, Vector2.ONE * lerpf(61.0, 30.0, age) * power,
				alpha, age * 0.45) or painted
		elif path in ["light", "sword", "dark"]:
			var at := start.lerp(end, lerpf(0.46, 0.59, age))
			var size := Vector2(maxf(24.0, distance * 1.08), lerpf(100.0, 52.0, age)) * power
			painted = SIGNATURE.draw(ui, paint, id, at, size, alpha, angle, false, true) or painted
		else:
			var at := start.lerp(end, lerpf(0.25, 0.89, smoothstep(0.0, 0.72, age)))
			var size := Vector2.ONE * clampf(distance, 60.0, 125.0) * power
			painted = SIGNATURE.draw(ui, paint, id, at, size, alpha, angle) or painted
	return painted
