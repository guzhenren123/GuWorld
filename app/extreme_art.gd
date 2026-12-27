extends RefCounted

const ATLAS := "res://art/mod/vfx/extreme_physique_parts.png"
const BODY_MARKS := "res://art/mod/vfx/extreme_body_marks.png"
const MARK_CELL := 80
const CELL := 160
const ROWS := {
	"beiming_bingpo": 0, "dali_zhenwu": 1, "yanhuang_leize": 2, "xiaoyao_zhixin": 3,
	"wanjin_miaohua": 4, "tairi_yangmang": 5, "guyue_yinhuang": 6, "chunmeng_qiuzhen": 7,
}


static func emblem(ui: CanvasItem, paint, key: String, point: Vector2, size: float,
		alpha := 1.0, angle := 0.0, tint := Color.WHITE) -> void:
	if alpha <= 0.01 or not ROWS.has(key):
		return
	var cell := int(ROWS[key])
	var source := Rect2((cell % 4) * CELL, floori(cell / 4.0) * CELL, CELL, CELL)
	paint.draw_region(ui, ATLAS, source, point, Vector2.ONE * size, Color(tint, alpha), angle)


static func idle(ui: CanvasItem, paint, cam, key: String, world: Vector2, time: float, detail: int) -> void:
	var sc: float = cam.scale_at(world)
	# Keep both pieces below the hands and the face, including in the flat view.
	var ground: Vector2 = cam.project(world) + Vector2(0.0, 15.0 * sc)
	var bob := sin(time * 3.2)
	emblem(ui, paint, key, ground + Vector2(-17.0, -2.0 - bob * 2.0) * sc, 24.0 * sc, 0.34, -0.19)
	if detail > 0:
		emblem(ui, paint, key, ground + Vector2(18.0, 3.0 + bob * 1.7) * sc, 18.0 * sc, 0.27, 0.26)


static func body_mark(ui: CanvasItem, paint, key: String, foot: Vector2, pose: String, left: bool,
		tilt: float, sc: float, tint: Color, time: float, vivid: float, secondary := false) -> void:
	if not ROWS.has(key):
		return
	var cell := int(ROWS[key])
	# The lower rows are neutral so the secondary mark can take its own path color.
	var row := floori(cell / 4.0) + (2 if secondary else 0)
	var source := Rect2((cell % 4) * MARK_CELL, row * MARK_CELL, MARK_CELL, MARK_CELL)
	var side := -1.0 if left else 1.0
	var lean := 9.0 if pose.begins_with("run") else (0.0 if pose == "hurt" else 5.0)
	var local := Vector2((lean - (6.0 if secondary else 0.0)) * side, -31.0 + (5.0 if secondary else 0.0))
	var position := foot + local.rotated(tilt) * sc
	var extent := Vector2.ONE * (8.0 if secondary else 13.0) * sc
	var strength := (0.67 + 0.13 * sin(time * 5.0)) * vivid * (0.78 if secondary else 1.0)
	var ink := Color.WHITE.lerp(tint, 0.68) if secondary else Color.WHITE
	paint.draw_region(ui, BODY_MARKS, source, position, extent, Color(ink, strength), tilt + side * 0.14, left)


static func effect(ui: CanvasItem, paint, cam, ring: Dictionary, age: float, detail: int) -> void:
	var token: String = ring["tex"]
	var key := token.get_slice(":", 1)
	var stage := token.get_slice(":", 2)
	var world: Vector2 = ring["pos"]
	var reach := float(ring["radius"])
	var sc: float = cam.scale_at(world)
	var surge := stage == "surge" or stage == "seal"
	var seal := stage == "seal"
	var fade := 1.0 - smoothstep(0.23, 1.0, age)
	var easing := 1.0 - pow(1.0 - age, 2.7)
	if stage == "mark":
		var lift := lerpf(18.0, 38.0, easing)
		var point: Vector2 = cam.project(world, lift)
		emblem(ui, paint, key, point, lerpf(26.0, 37.0, easing) * sc, fade, (age - 0.5) * 0.44)
		return
	if key == "yanhuang_leize":
		var height := lerpf(43.0, 5.0, smoothstep(0.0, 0.25, age))
		var size := 104.0 if surge else 74.0
		emblem(ui, paint, key, cam.project(world, height), size * sc, fade, -0.14)
	elif key == "dali_zhenwu":
		var height := lerpf(36.0, 3.0, smoothstep(0.0, 0.23, age))
		emblem(ui, paint, key, cam.project(world, height), 81.0 * sc, fade * 0.82, -0.09)
	elif key == "tairi_yangmang":
		emblem(ui, paint, key, cam.project(world, 8.0), 72.0 * sc, fade * (1.0 - smoothstep(0.1, 0.48, age)), 0.08)

	var count := (3 if detail == 0 else 5) if surge else (2 if detail == 0 else 4)
	var heading := float(ring["angle"])
	for i in count:
		var step_angle := TAU * float(i) / float(count)
		var angle := heading + step_angle
		var offset := lerpf(0.39, 0.84, easing)
		var height := sin(age * PI) * 13.0
		var size := (41.0 if surge else 28.0) * (1.0 - age * 0.33)
		var turn := angle + PI * 0.5
		match key:
			"beiming_bingpo":
				height *= 2.0 - maxf(0.0, age - 0.5)
				turn = sin(step_angle) * 0.44
			"dali_zhenwu":
				height *= 0.23
				offset = lerpf(0.20, 0.76, easing)
				size *= 0.72
			"yanhuang_leize":
				height *= 1.35
				offset *= 0.78
				size *= 0.90
			"wanjin_miaohua":
				angle += age * 0.31
				height *= 0.35
				size *= 1.22
			"tairi_yangmang":
				height *= 0.25
				size *= 0.85
			"guyue_yinhuang":
				angle -= easing * 0.30
				offset = lerpf(0.80, 0.45, easing)
				turn = angle + PI
			"chunmeng_qiuzhen":
				angle += sin(age * TAU + step_angle) * 0.25
				height += age * 25.0
				turn = sin(age * 9.0 + step_angle) * 0.55
		var at := world + Vector2.from_angle(angle) * reach * offset
		var tint := Color("ffd0b2") if seal and age < 0.26 else Color.WHITE
		emblem(ui, paint, key, cam.project(at, height), size * cam.scale_at(at), fade, turn, tint)
