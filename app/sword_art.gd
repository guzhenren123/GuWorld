extends RefCounted

const SWORDS = preload("res://rules/brotato/sword_gu.gd")
const JADE := Color("79f4dc")
const VIOLET := Color("cc92ff")
const STEEL := Color("f4ffff")
const INK := Color("112332")
const GOLD := Color("ffd486")

# Local coordinates, point facing +X. Keep the silhouette legible at orbit size
# and when the player disables textures or trails.
static var _blade := PackedVector2Array([Vector2(-16, -4), Vector2(21, -2.8), Vector2(32, 0),
	Vector2(21, 2.8), Vector2(-16, 4)])
static var _bevel := PackedVector2Array([Vector2(-16, 0), Vector2(31, 0), Vector2(21, 2.8), Vector2(-16, 4)])
static var _guard := PackedVector2Array([Vector2(-19, 2), Vector2(-19, -2), Vector2(-17, -8), Vector2(-12, -11),
	Vector2(-14, -5), Vector2(-10, 0), Vector2(-14, 5), Vector2(-12, 11), Vector2(-17, 8), Vector2(-19, 2)])
static var _gem := PackedVector2Array([Vector2(-18, 0), Vector2(-15, -3), Vector2(-11, 0), Vector2(-15, 3)])


static func draw_blade(ui: CanvasItem, center: Vector2, heading: Vector2, size: float, color: Color, alpha := 1.0) -> void:
	var ink := Color(INK, alpha)
	var gold := Color(GOLD, alpha)
	ui.draw_set_transform(center, heading.angle(), Vector2.ONE * (size / 64.0))
	ui.draw_line(Vector2(-30, 0), Vector2(-14, 0), ink, 6.0, true)
	ui.draw_line(Vector2(-29, 0), Vector2(-16, 0), Color(color.darkened(0.32), alpha), 2.4, true)
	ui.draw_circle(Vector2(-29, 0), 4.0, ink, true, -1, true)
	ui.draw_circle(Vector2(-29, 0), 2.7, gold, true, -1, true)
	ui.draw_polyline(_blade, ink, 3.2, true)
	ui.draw_colored_polygon(_blade, Color(STEEL, alpha))
	ui.draw_colored_polygon(_bevel, Color(color, alpha))
	ui.draw_line(Vector2(-13, 0), Vector2(21, 0), Color(color.darkened(0.38), alpha), 1.2, true)
	ui.draw_polyline(_guard, ink, 3.0, true)
	ui.draw_colored_polygon(_guard, gold)
	ui.draw_colored_polygon(_gem, ink)
	ui.draw_circle(Vector2(-15, 0), 1.6, Color(color, alpha), true, -1, true)
	ui.draw_set_transform(Vector2.ZERO)


static func _trail(ui: CanvasItem, center: Vector2, dir: Vector2, size: float, color: Color, alpha := 1.0) -> void:
	var tail := center - dir * size
	var side := dir.orthogonal() * size * 0.13
	ui.draw_colored_polygon(PackedVector2Array([tail - side, center + side * 0.6,
		center - side * 0.6]), Color(color, 0.46 * alpha))
	ui.draw_line(tail - side, center, Color(color, 0.86 * alpha), 1.8, true)
	ui.draw_line(center - dir * size * 0.72 + side * 0.25, center, Color(STEEL, 0.8 * alpha), 1.2, true)


static func draw_volley(ui: CanvasItem, center: Vector2, dir: Vector2, size: float, run, alpha: float, trail_alpha: float) -> void:
	var color := VIOLET if SWORDS.has_gu(run, "item_ri_sword_pattern") else JADE
	if trail_alpha > 0.02 and not dir.is_zero_approx():
		_trail(ui, center, dir, size, color, alpha * trail_alpha)
	draw_blade(ui, center, dir, size * 0.62, color, alpha)


static func draw_flights(game, ui: CanvasItem, cam) -> void:
	var sim = game.sim
	var run = sim.run
	var motion = game.motion
	var flights: Dictionary = sim.weapon_runtime.get("sword_flights", {})
	for slot in run.weapons.size():
		var job: Dictionary = flights.get(slot, {})
		if job.is_empty() and (run.weapons[slot].id != SWORDS.FLYING or not run.can_activate_weapon(slot)):
			continue
		var color := VIOLET if SWORDS.has_gu(run, "item_ri_sword_pattern") else JADE
		var resting := SWORDS.resting(sim, slot)
		var blades: Array = job.get("blades", [])
		var count := blades.size() if not blades.is_empty() else (2 if SWORDS.has_gu(run, "item_ri_sword_heart_gu") else 1)
		for i in count:
			var blade: Dictionary = blades[i] if not blades.is_empty() else {}
			var phase := int(blade.get("phase", SWORDS.Phase.HOME))
			var idle := phase == SWORDS.Phase.HOME
			var world := SWORDS.orbit(motion.player, motion.time, slot, i, resting)
			var dir := (world - (motion.player as Vector2)).normalized().rotated(PI * 0.5)
			if not idle:
				world = motion.position(blade)
				dir = blade.dir
			if phase == SWORDS.Phase.LOCKED:
				var t := clampf(1.0 - (float(blade.until) - float(motion.time)) / SWORDS.WINDUP, 0.0, 1.0)
				var radius := float(job.radius)
				# Start and finish at the locked point, so the turn joins both
				# flight segments without teleporting across the targeting circle.
				var turn := PI * t * (1.0 if i == 0 else -1.0)
				var angle := dir.angle() + turn
				world += Vector2.from_angle(angle) * (radius * 0.78 * sin(PI * t))
				dir = Vector2.from_angle(angle + turn)
				ui.draw_polyline(cam.project_ground_circle(blade.point, radius, 32), Color(color, 0.62), 1.6, true)
				if game.show_fx:
					var start := angle - (1.5 if i == 0 else -1.5)
					ui.draw_polyline(cam.project_ground_arc(blade.point, radius * 0.82, start, angle, 16),
						Color(color, 0.85), 4.0, true)
			var height := 0.0 if not cam.enabled else (18.0 if resting else 38.0)
			var center: Vector2 = cam.project(world, height)
			var heading := center.direction_to(cam.project(world + dir * 12.0, height))
			if heading.is_zero_approx():
				heading = Vector2.RIGHT
			var scale := float(cam.scale_at(world)) * (0.82 if i > 0 else 1.0)
			var size := (41.0 if idle else 58.0) * scale
			if game.show_fx and not resting:
				_trail(ui, center, heading, size * (0.85 if idle else 1.45), color)
			draw_blade(ui, center, heading, size, color, 0.48 if resting else 1.0)


static func draw_cut(ui: CanvasItem, cam, fx: Dictionary, life: float, sweep: bool) -> void:
	var color: Color = fx.color
	var radius := float(fx.radius) * lerpf(1.04, 0.72, life * life)
	var angle := float(fx.angle) if sweep else (fx.dir as Vector2).angle()
	var span := PI if sweep else acos(0.25)
	var head := angle - span + 2.0 * span * smoothstep(0.0, 0.65, 1.0 - life)
	var rim: PackedVector2Array = cam.project_ground_arc(fx.pos, radius, angle - span, angle + span, 40)
	ui.draw_polyline(rim, Color(color, 0.38 * life), 3.0, true)
	for i in (2 if sweep else 1):
		var end := head + PI * i
		var start := end - 1.95 if sweep else maxf(angle - span, end - 1.95)
		if end - start < 0.01:
			continue
		var cut: PackedVector2Array = cam.project_ground_arc(fx.pos, radius * 0.95, start, end, 20)
		ui.draw_polyline(cut, Color(color, 0.46 * life), 13.0, true)
		ui.draw_polyline(cut, Color(STEEL, life), 3.5, true)
		ui.draw_circle(cut[-1], 4.0 * life, Color(color, life), true, -1, true)
