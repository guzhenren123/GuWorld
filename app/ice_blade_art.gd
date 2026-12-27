extends RefCounted

const ATLAS := "res://art/mod/vfx/ice_blade_animation.png"
const BLADE_CELL := Vector2(256, 96)
const CHIP_CELL := Vector2(96, 96)
const BLADE_COUNT := 3


static func draw_ground(ui: CanvasItem, paint, cam, effect: Dictionary, age: float) -> void:
	var sheet: Texture2D = paint._texture(ATLAS) if paint.enabled else null
	if sheet == null:
		return
	var center: Vector2 = effect["pos"]
	var reach := float(effect["radius"])
	var open := smoothstep(0.0, 0.20, age)
	var opacity := 0.94 * (1.0 - smoothstep(0.36, 0.86, age))
	if opacity <= 0.001:
		return
	var frame := 0 if age < 0.10 else (1 if age < 0.35 else 2)
	var src := Rect2(Vector2(BLADE_CELL.x * frame, 0), BLADE_CELL)
	for i in BLADE_COUNT:
		var angle := float(effect["angle"]) + i * TAU / BLADE_COUNT + lerpf(-0.14, 0.45, open)
		var outward := Vector2.from_angle(angle)
		var tangent := Vector2(-outward.y, outward.x)
		var position := center + outward * reach * lerpf(0.68, 0.80, open)
		# The projected corners stay within the simulated radius in world space.
		var side := tangent * reach * lerpf(0.54, 0.74, open)
		var inward := -outward * reach * 0.23
		var pivot: Vector2 = cam.project(position)
		var x: Vector2 = cam.project(position + side * 0.5) - cam.project(position - side * 0.5)
		var y: Vector2 = cam.project(position + inward * 0.5) - cam.project(position - inward * 0.5)
		ui.draw_set_transform_matrix(Transform2D(x, y, pivot))
		ui.draw_texture_rect_region(sheet, Rect2(-0.5, -0.5, 1.0, 1.0), src, Color(0.91, 0.98, 1.0, opacity), false, true)
	ui.draw_set_transform_matrix(Transform2D.IDENTITY)


static func draw_ready(ui: CanvasItem, paint, wpos: Vector2, heading: Vector2, scale_factor: float, progress: float) -> void:
	var strength := smoothstep(0.02, 0.85, progress)
	var position := wpos + heading * lerpf(10.0, 19.0, strength) * scale_factor
	_draw_chip(ui, paint, 2, position, lerpf(9.0, 22.0, strength) * scale_factor,
		heading.angle() + 0.55, strength * 0.92)


static func draw_release(ui: CanvasItem, paint, cam, effect: Dictionary, age: float) -> void:
	if age >= 0.36:
		return
	var source: Vector2 = effect["source"]
	var outward := Vector2.from_angle(float(effect["angle"]))
	var open := smoothstep(0.0, 0.3, age)
	var position := source + outward * lerpf(9.0, 26.0, open)
	var height := 38.0 if bool(cam.enabled) else 0.0
	_draw_chip(ui, paint, 2, cam.project(position, height),
		lerpf(25.0, 11.0, open) * cam.scale_at(position), outward.angle() + 0.56,
		1.0 - smoothstep(0.08, 0.36, age))


static func draw_impact(ui: CanvasItem, paint, cam, effect: Dictionary, age: float, detail: int) -> void:
	var center: Vector2 = effect["pos"]
	var size := clampf(float(effect["radius"]), 15.0, 27.0)
	var spin := float(effect["angle"])
	var height := float(effect.get("height", size * 0.5))
	var scale_factor: float = cam.scale_at(center)
	if age < 0.37:
		_draw_chip(ui, paint, 2, cam.project(center, height), size * 1.9 * scale_factor,
			spin + 0.6, 1.0 - smoothstep(0.10, 0.37, age))
	var count := 2 if detail == 0 else (3 if detail == 1 else 5)
	for i in count:
		var phase := TAU * float(i) / float(count)
		var bearing := Vector2.from_angle(spin + phase)
		var travel := size * (0.18 + lerpf(0.7, 1.7, sin(phase + 0.7) * 0.5 + 0.5) * (1.0 - pow(1.0 - age, 1.6)))
		var rise := size * (0.35 + 0.45 * cos(phase)) * sin(PI * age)
		var position: Vector2 = cam.project(center + bearing * travel, height * (1.0 - age) + rise)
		var extent := size * (0.81 if i % 2 == 0 else 0.54) * (1.0 - age * 0.3) * scale_factor
		_draw_chip(ui, paint, i % 2, position, extent, spin + phase + age * (1.0 if i % 2 == 0 else -1.3),
			1.0 - smoothstep(0.22, 0.98, age))


static func _draw_chip(ui: CanvasItem, paint, frame: int, position: Vector2, size: float, angle: float, alpha: float) -> void:
	if alpha <= 0.001:
		return
	var source := Rect2(Vector2(CHIP_CELL.x * frame, BLADE_CELL.y), CHIP_CELL)
	paint.draw_region(ui, ATLAS, source, position, Vector2.ONE * size, Color(0.91, 0.98, 1.0, alpha), angle)
