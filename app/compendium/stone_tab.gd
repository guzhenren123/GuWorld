extends RefCounted

const STONE_REVEAL_TIME := 2.0


static func draw(comp, ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	th.panel(ui, r, "bg_card", "border_gold", 1.2)
	th.frame(ui, r)
	var x: float = r.position.x + 25.0
	var y: float = r.position.y + 38.0
	th.txt(ui, "brush", Vector2(x, y), "顽石坊", 26, th.c("ink_title"))
	th.txt(ui, "body", Vector2(x + 120, y), "五等品相   ·   每种每波限购一块", 13, th.c("ink_muted"))
	var gap := 8.0
	var card_w: float = (r.size.x - 50.0 - gap * 4.0) / 5.0
	var top: float = y + 24.0
	for i in range(run.ROUGH_GRADES.size()):
		var grade: Dictionary = run.ROUGH_GRADES[i]
		var card := Rect2(x + i * (card_w + gap), top, card_w, 205)
		th.panel(ui, card, "bg_sidebar", "border_warm", 1.0)
		var center := card.position + Vector2(card_w * 0.5, 54)
		var tone := Color(["856d53", "4e826e", "3f7b9e", "775eaf", "b97529"][i])
		paint.fade(ui, card, Color(tone, 0.25), Color(tone, 0))
		ui.draw_arc(center, 45, 0, TAU, 56, Color(tone, 0.58), 1.5, true)
		if not paint.draw_file(ui, str(grade["icon"]), center, Vector2(90, 90)):
			ui.draw_circle(center, 30, Color("8a6e53"))
		th.txt_center(ui, "bold", Rect2(card.position + Vector2(0, 103), Vector2(card_w, 24)), str(grade["name"]), 17, th.c("ink_title"))
		th.txt_center(ui, "body", Rect2(card.position + Vector2(0, 129), Vector2(card_w, 20)), "蛊虫 %d%% · 空石 %d%%" % [grade["gu"], grade["empty"]], 13, th.c("ink_muted"))
		var sold: bool = int(run.stone_shop_stock.get(grade["id"], -1)) == run.wave or (grade["id"] == "mixed" and run.stone_shop_bought_wave == run.wave)
		th.btn(ui, hits, "stone_buy:" + str(grade["id"]), Rect2(card.position + Vector2(8, 160), Vector2(card_w - 16, 34)),
			"已售" if sold else "%d 元石" % grade["price"], false, not sold and run.gold >= int(grade["price"]), true, 13)
	var bag_y: float = top + 224.0
	var count: int = run.rough_stones.size()
	var stone: Dictionary = run.rough_stones[0] if count > 0 else {}
	var grade: Dictionary = run.rough_grade(str(stone.get("grade", "mixed")))
	var sale: int = maxi(5, int(floor(float(grade["price"]) * 0.4)))
	var counter := Rect2(x, bag_y, r.size.x - 50, r.end.y - bag_y - 25.0)
	var ink := Color("0c2427")
	ui.draw_rect(counter, ink)
	paint.landscape(ui, "jade_cutting", counter)
	paint.fade(ui, counter, Color(ink, 0.98), Color(ink, 0.04), true)
	ui.draw_rect(counter, th.c("border_gold"), false, 1.3)
	var inner := counter.position + Vector2(31, counter.size.y * 0.5 - 108)
	th.txt(ui, "brush", inner + Vector2(0, 29), "石囊", 30, Color("ffe3ab"))
	th.txt(ui, "ui_bold", inner + Vector2(82, 27), "%d 块" % count, 18, Color("ffe3ab"))
	var caption := "下一块   %s" % str(grade["name"]) if count > 0 else "开矿或购石后，可在此解石"
	th.txt(ui, "ui_bold", inner + Vector2(0, 69), caption, 18, Color("fff7e1"))
	th.txt(ui, "ui", inner + Vector2(0, 100), "按入囊顺序解石或出售，售价约为标价的四成。", 14, Color("fcf1d9"))
	th.txt(ui, "ui", inner + Vector2(0, 123), "蛊虫满额时，所得转为凡材。", 14, Color("fcf1d9"))
	if count > 0:
		paint.draw_file(ui, str(grade["icon"]), inner + Vector2(393, 67), Vector2(108, 108))
	th.seal_btn(ui, hits, "stone_open", Rect2(inner + Vector2(0, 159), Vector2(162, 45)), "解开一块", count > 0, 16)
	th.btn(ui, hits, "stone_sell", Rect2(inner + Vector2(177, 159), Vector2(165, 45)),
		"售出 · %d 元石" % sale if count > 0 else "售出", false, count > 0, false, 15)
	if bool(comp.stone_anim_active):
		_draw_stone_reveal(comp, ui, paint, th, run, hits, r)


static func _draw_stone_reveal(comp, ui: CanvasItem, paint, th, run: Object, hits: Array, bounds: Rect2) -> void:
	hits.clear()
	ui.draw_rect(Rect2(Vector2.ZERO, ui.get_viewport_rect().size), Color(0.025, 0.035, 0.03, 0.77))
	var size := Vector2(minf(520.0, bounds.size.x - 24.0), minf(420.0, bounds.size.y - 24.0))
	var panel := Rect2(bounds.get_center() - size * 0.5, size)
	var paper: Color = th.c("bg_card")
	paper.a = 1.0
	ui.draw_rect(panel, paper)
	th.txt_center(ui, "brush", Rect2(panel.position + Vector2(12, 17), Vector2(size.x - 24, 34)), "解  石", 25, th.c("ink_title"))
	var center := panel.position + Vector2(size.x * 0.5, size.y * 0.48)
	var anim_stone: Dictionary = comp.stone_anim_stone
	var grade: Dictionary = run.rough_grade(str(anim_stone.get("grade", "mixed")))
	var t: float = float(comp.stone_anim_time)
	var reveal: bool = t >= STONE_REVEAL_TIME
	var kind := str(anim_stone.get("display_kind", anim_stone.get("kind", "empty")))
	var glow := Color("b9a472") if kind == "empty" else Color("e5cb79")
	if not reveal:
		_draw_stone_shell(ui, paint, str(grade["icon"]), center, t)
	if reveal:
		ui.draw_circle(center, 76, Color(glow, 0.12))
		if kind == "gu":
			var item: Dictionary = run.defs.items_by_id.get(str(anim_stone.get("id", "")), {})
			paint.draw_file(ui, str(item.get("icon", "")), center, Vector2.ONE * 125.0)
		elif kind == "material":
			paint.draw_material(ui, "mortal", center, 125.0)
		elif kind == "gold":
			ui.draw_circle(center, 32, Color("d6b65e"))
			ui.draw_circle(center, 24, Color("f5e3a2"))
			th.txt_center(ui, "bold", Rect2(center - Vector2(22, 17), Vector2(44, 34)), "元", 22, Color("74572f"))
		else:
			th.txt_center(ui, "brush", Rect2(center - Vector2(60, 22), Vector2(120, 44)), "空", 35, th.c("ink_muted"))
		th.txt_center(ui, "bold", Rect2(panel.position + Vector2(20, size.y - 105), Vector2(size.x - 40, 28)), str(comp.stone_anim_message), 16, th.c("ink_title"))
		th.btn(ui, hits, "stone_reveal_close", Rect2(panel.get_center().x - 75, panel.end.y - 58, 150, 36), "收下", false, true, true, 14)
	else:
		var phase_text := "细磨石皮……" if t < 0.7 else ("石皮崩落……" if t < 1.45 else "揭晓机缘……")
		th.txt_center(ui, "body", Rect2(panel.position + Vector2(20, size.y - 80), Vector2(size.x - 40, 28)), phase_text, 15, th.c("ink_muted"))


static func _draw_stone_shell(ui: CanvasItem, paint, icon: String, center: Vector2, elapsed: float) -> void:
	const FIRST_TAP := 0.31
	const SECOND_TAP := 0.56
	const BREAK_TIME := 0.86
	var texture: Texture2D = paint._texture(icon) if paint.enabled else null
	var art_size := texture.get_size() if texture != null else Vector2(174, 152)
	art_size *= 174.0 / maxf(art_size.x, art_size.y)
	var floor_y := center.y + 80.0
	var stone_center := Vector2(center.x, floor_y - art_size.y * 0.5)
	var strike := stone_center + Vector2(39, -art_size.y * 0.28)
	var shadow_alpha := 1.0 - smoothstep(1.64, STONE_REVEAL_TIME, elapsed)

	ui.draw_set_transform(Vector2(center.x, floor_y - 2.0), 0.0, Vector2(1.0, 0.16))
	for band in range(5):
		ui.draw_circle(Vector2.ZERO, 86.0 - band * 11.0, Color(0.23, 0.19, 0.13, 0.045 * shadow_alpha))
	ui.draw_set_transform(Vector2.ZERO)

	_draw_stone_dust(ui, strike, elapsed - FIRST_TAP, 5, 0.7)
	_draw_stone_dust(ui, strike, elapsed - SECOND_TAP, 7, 1.0)
	if elapsed < BREAK_TIME:
		var tap_age := elapsed - (SECOND_TAP if elapsed >= SECOND_TAP else FIRST_TAP)
		var hit := 0.0
		if tap_age >= 0.0:
			hit = sin(tap_age * 44.0) * (1.0 - smoothstep(0.0, 0.14, tap_age))
		paint.draw_file(ui, icon, stone_center + Vector2(-4.5 * hit, -absf(hit) * 2.3),
			art_size, Color.WHITE, -0.045 * hit)
		return

	var age := elapsed - BREAK_TIME
	var shell_fade := 1.0 - smoothstep(0.04, 0.19, age)
	if shell_fade > 0.0:
		paint.draw_file(ui, icon, stone_center + Vector2(-age * 18.0, age * 36.0),
			art_size, Color(1, 1, 1, shell_fade), -age * 0.22)
	if texture != null:
		_draw_stone_fragments(ui, texture, stone_center, floor_y, age)
	_draw_stone_dust(ui, strike, age, 13, 1.2)
	_draw_stone_dust(ui, Vector2(center.x - 23, floor_y - 3), age - 0.36, 10, 0.66)


static func _draw_stone_fragments(ui: CanvasItem, texture: Texture2D, center: Vector2,
		floor_y: float, age: float) -> void:
	const GRAVITY := 590.0
	const CHUNKS := [
		[Vector2(10, -36), 49.0, 82.0, 0.01],
		[Vector2(-20, -16), 64.0, -78.0, 0.08],
		[Vector2(30, 9), 44.0, 104.0, 0.11],
		[Vector2(-42, -18), 23.0, -123.0, 0.13],
		[Vector2(47, 17), 24.0, 145.0, 0.05],
		[Vector2(3, 30), 52.0, -26.0, 0.15],
		[Vector2(-24, 40), 21.0, -62.0, 0.19],
	]
	for index in range(CHUNKS.size()):
		var chunk: Array = CHUNKS[index]
		var life := age - float(chunk[3])
		if life < 0.0:
			continue
		var start := center + Vector2(chunk[0])
		var extent: float = chunk[1]
		var floor := floor_y - 9.0 + float(index) * 2.2
		var drop := maxf(0.0, floor - extent * 0.49 - start.y)
		var lift := -32.0 - float(index % 3) * 12.0
		var landing := (-lift + sqrt(lift * lift + 2.0 * GRAVITY * drop)) / GRAVITY
		var flight := minf(life, landing)
		var settle := maxf(0.0, life - landing)
		var fall := lift * flight + 0.5 * GRAVITY * flight * flight
		fall += minf(0.0, -31.0 * settle + 0.5 * GRAVITY * settle * settle)
		var slide := 0.055 * (1.0 - exp(-settle * 17.0))
		var pos := start + Vector2(float(chunk[2]) * (flight + slide), fall)
		var rotation_time := flight + slide
		var rotation := Vector3(-0.30 + rotation_time * 2.2, float(index) * 1.37 + rotation_time * 3.3,
			-0.14 + rotation_time * signf(float(chunk[2])) * 1.0)
		var alpha := smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.82, 1.13, age))
		_draw_solid_stone_chunk(ui, texture, pos, floor, extent, rotation, alpha, index)


static func _draw_solid_stone_chunk(ui: CanvasItem, texture: Texture2D, center: Vector2, floor: float,
		extent: float, rotation: Vector3, alpha: float, variant: int) -> void:
	const RIM := [
		Vector2(-0.52, 0.17), Vector2(-0.33, -0.43), Vector2(0.21, -0.50),
		Vector2(0.55, -0.05), Vector2(0.28, 0.45),
	]
	const LIGHT := Vector3(-0.36, -0.73, 0.58)
	var basis := Basis.from_euler(rotation)
	var points := PackedVector3Array()
	var bottom_y := 0.0
	for ring in range(3):
		var width: float = [0.71, 1.0, 0.64][ring]
		var height: float = [0.43, -0.04, -0.47][ring]
		for corner in RIM.size():
			var rim: Vector2 = RIM[corner]
			var bevel := 0.86 + 0.065 * float((corner * 3 + variant) % 5)
			var thickness := 0.83 + 0.11 * float(variant % 4)
			var vertex := Vector3(rim.x * width * bevel + float(ring - 1) * 0.065,
				height * thickness, rim.y * width * bevel)
			var point := (basis * vertex) * extent
			points.append(point)
			bottom_y = maxf(bottom_y, point.y)
	center.y = minf(center.y, floor - bottom_y)

	for corner in RIM.size():
		var next := (corner + 1) % RIM.size()
		_draw_stone_face(ui, texture, points, [5 + corner, corner, next, 5 + next], center,
			LIGHT, alpha, variant + corner)
		_draw_stone_face(ui, texture, points, [10 + corner, 5 + corner, 5 + next, 10 + next], center,
			LIGHT, alpha, variant + corner + 3)
	_draw_stone_face(ui, texture, points, [10, 11, 12, 13, 14], center, LIGHT, alpha, variant)
	_draw_stone_face(ui, texture, points, [4, 3, 2, 1, 0], center, LIGHT, alpha, variant + 4)


static func _draw_stone_face(ui: CanvasItem, texture: Texture2D, points: PackedVector3Array, face: Array,
		center: Vector2, light: Vector3, alpha: float, pattern: int) -> void:
	var edge_a := points[face[1]] - points[face[0]]
	var edge_b := points[face[2]] - points[face[0]]
	var normal := edge_a.cross(edge_b).normalized()
	if normal.z <= 0.0:
		return
	var positions := PackedVector2Array()
	for vertex in face:
		var point := points[vertex]
		positions.append(center + Vector2(point.x, point.y))
	var exposure := 0.50 + 0.63 * maxf(0.0, normal.dot(light))
	var pigment := PackedColorArray([Color(exposure, exposure, exposure, alpha)])
	var sample := Vector2(0.36 + float(pattern % 3) * 0.055, 0.33 + float(pattern % 4) * 0.045)
	var uvs := PackedVector2Array([sample, sample + Vector2(0.0, 0.22),
		sample + Vector2(0.24, 0.19), sample + Vector2(0.22, 0.02)])
	if face.size() == 5:
		uvs = PackedVector2Array([sample, sample + Vector2(0.05, 0.20),
			sample + Vector2(0.22, 0.24), sample + Vector2(0.28, 0.12), sample + Vector2(0.20, 0.01)])
	ui.draw_polygon(positions, pigment, uvs, texture)


static func _draw_stone_dust(ui: CanvasItem, center: Vector2, age: float, count: int, strength: float) -> void:
	const LIFETIME := 0.45
	if age < 0.0 or age >= LIFETIME:
		return
	for index in range(count):
		var variation := float((index * 29) % 19) / 18.0
		var time := maxf(0.0, age - float(index % 4) * 0.018)
		var alpha := smoothstep(0.0, 0.035, time) * (1.0 - smoothstep(0.10, LIFETIME, age))
		var velocity := Vector2(lerpf(-83.0, 49.0, variation), -18.0 - float(index % 5) * 8.0)
		var offset := (velocity * time + Vector2(0, 57.0 * time * time)) * strength
		var grain := (1.0 + float(index % 3)) * strength
		var shade := lerpf(0.38, 0.69, variation)
		ui.draw_rect(Rect2((center + offset).round(), Vector2.ONE * grain), Color(shade, shade * 0.86, shade * 0.68, alpha * 0.72))
