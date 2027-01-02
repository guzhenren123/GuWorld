extends RefCounted

## All offsets are local to the projected foot, including the foundation stones.
const INK := Color("10232a")
const GOLD := Color("ffda8c")
const BRASS := Color("b77941")
const LIME := Color("beeed1")
const WATER := Color("69d5d9")
const RED := Color("e16345")
const WOOD := Color("704734")
const WOOD_LIGHT := Color("c18455")
const SAIL := Color("d8ead4")
const FOAM := Color("d8f0df")


static func draw(c: CanvasItem, foot: Vector2, scale: float, cell: Dictionary, m: Dictionary) -> void:
	c.draw_set_transform(foot, 0.0, Vector2.ONE * scale * cell.rect.size.x / 64.0)
	match cell.symbol:
		"W":
			_well(c, m.time, m.band == 3)
		"A":
			# Keep the flukes above the landing character's head. The wet
			# mooring ring stays on the exact exit foot on both sides.
			_ellipse(c, Vector2.ZERO, 24, 11, Color(WATER, 0.7))
			_ellipse(c, Vector2.ZERO, 21, 9, INK)
			c.draw_line(Vector2(0, -56), Vector2.ZERO, BRASS, 3.5)
			c.draw_line(Vector2(1, -56), Vector2(1, 0), GOLD, 1)
			var unit: float = scale * cell.rect.size.x / 64.0
			c.draw_set_transform(foot + Vector2.UP * 56 * unit, 0, Vector2.ONE * unit)
			_anchor(c, m.time, m.band == 3)
		"G":
			_gate(c, m.time, m.gate == "down", not cell.warning.is_empty())
		"R":
			_ellipse(c, Vector2.ZERO, 31, 16, INK)
			_ellipse(c, Vector2(0, -6), 28, 14, Color("92a89b"))
			_ellipse(c, Vector2(0, -7), 21, 10, Color("456461"))
			_flame(c, Vector2(0, -15), m.time)
		"v":
			_stone_ring(c, false)
			for x in [-10, 10]:
				c.draw_line(Vector2(x, -17), Vector2(x * 0.74, 8), Color("72573e"), 4)
				c.draw_line(Vector2(x-1, -17), Vector2(x * 0.74 - 1, 8), GOLD, 1)
			for i in 4:
				var rung := Vector2(10 - i * 0.8, i * 6 - 14)
				var left := Vector2(-rung.x, rung.y)
				c.draw_line(left, rung, BRASS.darkened(i * 0.12), 3)
				c.draw_line(left + Vector2.UP, rung + Vector2.UP, GOLD.darkened(i * 0.18), 0.9)
		"F":
			for i in 6:
				c.draw_circle(Vector2.from_angle(i * TAU / 6) * 8, 5.5, RED)
			c.draw_circle(Vector2.ZERO, 5, GOLD)
		"S":
			for i in 5:
				c.draw_rect(Rect2(-26, -20 + i * 8, 52 - i, 7), BRASS)
			_bell(c, Vector2(0, -20), m.time, true)
	c.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


static func _ellipse(c: CanvasItem, p: Vector2, rx: float, ry: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 32:
		points.append(p + Vector2.from_angle(i * TAU / 32.0) * Vector2(rx, ry))
	c.draw_colored_polygon(points, color)


# Paint below all characters. The mill sits in the north half of the channel;
# the staggered thumb and four long fingers point west along the gravel bank.
static func bank(c: CanvasItem, m: Dictionary) -> void:
	if m.wheel:
		var channel: Dictionary = m.cells[m.wheel_cell]
		var scale: float = m.camera.scale_at(channel.center) * channel.rect.size.x / 64.0
		c.draw_set_transform(m.camera.project(channel.center), 0, Vector2.ONE * scale)
		_waterwheel(c, m.wheel_angle)
	for key in m.track_cells:
		var beach: Dictionary = m.cells[key]
		var scale: float = m.camera.scale_at(beach.center) * beach.rect.size.x / 64.0
		c.draw_set_transform(m.camera.project(beach.center), 0, Vector2.ONE * scale)
		for i in 5:
			var pebble := Vector2(-26 + 13 * i, (-16 if i % 2 else 16) + sin(i + beach.variant) * 2)
			_ellipse(c, pebble, 2.8, 1.5, Color("baa682"))
		_print_mark(c, Vector2(16, -6), -1.0)
		_print_mark(c, Vector2(-14, 6), 1.0)
	c.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


static func _waterwheel(c: CanvasItem, angle: float) -> void:
	var hub := Vector2(0, -28)
	_ellipse(c, Vector2.ZERO, 30, 8, Color(INK, 0.65))
	for side in [-1, 1]:
		var base := Vector2(side * 21, 2)
		c.draw_line(base, hub, INK, 9, true)
		c.draw_line(base, hub, BRASS, 5, true)
		c.draw_line(base, base + Vector2.UP * 27, INK, 6, true)
	_ellipse(c, hub, 24, 24, Color(INK, 0.72))
	c.draw_arc(hub, 23, 0, TAU, 48, BRASS, 5, true)
	c.draw_arc(hub, 21, 0, TAU, 48, GOLD, 1.5, true)
	for i in 8:
		var spoke := Vector2.from_angle(angle + i * TAU / 8.0)
		var rim := hub + spoke * 27
		var paddle := spoke.orthogonal() * 6
		c.draw_line(hub, rim, BRASS, 4, true)
		c.draw_line(hub, rim, GOLD, 1.3, true)
		c.draw_line(rim - paddle, rim + paddle, INK, 8, true)
		c.draw_line(rim - paddle, rim + paddle, RED if i == 0 else GOLD, 4.5, true)
	c.draw_circle(hub, 7, INK)
	c.draw_circle(hub, 5, GOLD)
	c.draw_circle(hub, 2, BRASS)
	for i in 4:
		var u := fposmod(angle * 4.0 / PI + i * 0.25, 1.0)
		var drop := Vector2(-8 - 21 * u, 5 - 10 * sin(PI * u))
		c.draw_line(drop, drop + Vector2(-4, 1), Color(LIME, 1.0 - u), 2.2, true)


static func _print_mark(c: CanvasItem, p: Vector2, side: float) -> void:
	# Pale displaced silt outlines the dark impression against the stone art.
	for edge in [true, false]:
		var color := Color("ffd69b") if edge else Color("321f1a")
		var extra := 1.4 if edge else 0.0
		_ellipse(c, p + Vector2(2, 0), 6 + extra, 5.6 + extra, color)
		_ellipse(c, p + Vector2(7, side), 3.5 + extra, 4 + extra, color)
		for i in 4:
			var finger := Vector2(-7, (i - 1.5) * 5)
			var tip := finger + Vector2(-4 if i in [1, 2] else -2, finger.y * 0.18)
			c.draw_line(p + finger, p + tip, color, 2.8 + extra * 2, true)
		_ellipse(c, p + Vector2(0, -side * 9.5), 2.8 + extra, 2.1 + extra, color)


static func _flame(c: CanvasItem, p: Vector2, t: float) -> void:
	for i in 6:
		c.draw_circle(p, 36 - i * 5, Color(GOLD, 0.075))
	c.draw_colored_polygon([p + Vector2(-7, 2), p + Vector2(sin(t * 4) * 4, -18),
		p + Vector2(7, 2), p + Vector2(0, 6)], GOLD)
	c.draw_circle(p, 4, Color.WHITE)


static func _stone_ring(c: CanvasItem, above: bool) -> void:
	_ellipse(c, Vector2(2, 3), 37, 22, Color("06161ba3"))
	_ellipse(c, Vector2.ZERO, 34, 21, INK)
	var center := Vector2(0, -7)
	_ellipse(c, center, 33, 20, INK)
	_ellipse(c, center + Vector2.DOWN * 3, 22, 11, Color("112e36") if above else Color("216271"))
	_ellipse(c, center + Vector2.DOWN * 5, 16, 7, Color("07181e"))
	var stone := Color("94997b") if above else Color("678e91")
	for i in 14:
		var a := Vector2.from_angle((i + 0.045) * TAU / 14)
		var b := Vector2.from_angle((i + 0.955) * TAU / 14)
		var offset := center + Vector2(0, sin(i * 1.69) * 0.65)
		var ba := offset + a * Vector2(34, 20)
		var bb := offset + b * Vector2(34, 20)
		var ia := offset + a * Vector2(23, 13)
		var ib := offset + b * Vector2(23, 13)
		var cap := stone.lerp(Color("e4deaf"), 0.33 - 0.28 * a.x + 0.12 * sin(i * 3))
		if i < 7:
			c.draw_polygon([ba, bb, bb + Vector2.DOWN * 7, ba + Vector2.DOWN * 7],
				[cap.darkened(0.27), cap.darkened(0.4), INK, INK])
		c.draw_polygon([ba, bb, ib, ia], [cap, cap, stone.darkened(0.23), stone])
		c.draw_line(ba, bb, cap.lightened(0.29), 1.1, true)
		if i % 3 == 1:
			c.draw_line(ba.lerp(bb, 0.4), ib.lerp(ba, 0.52), Color("334b43"), 0.9, true)
		if above and i % 4 == 2:
			for j in 4:
				_ellipse(c, ba.lerp(bb, 0.22 * j), 2.2 + sin(j), 1.15, Color("59733b"))
		elif not above:
			c.draw_line(ia, ib, WATER, 1.4, true)


static func _well(c: CanvasItem, t: float, above: bool) -> void:
	if not above:
		c.draw_polygon([Vector2(-76, -230), Vector2(-3, -230), Vector2(29, 3), Vector2(-28, 3)],
			[Color(LIME, 0.0), Color(LIME, 0.0), Color(LIME, 0.22), Color(LIME, 0.36)])
	_stone_ring(c, above)
	if above:
		# A timber cap and tiled roof make the surface exit read as a built
		# well. The stone mouth remains visible beneath the structure.
		for x in [-29, 29]:
			c.draw_line(Vector2(x, -4), Vector2(x, -58), INK, 8)
			c.draw_line(Vector2(x, -5), Vector2(x, -58), WOOD, 6)
			c.draw_line(Vector2(x-2, -6), Vector2(x-2, -58), BRASS, 1.8)
			for y in [-54, -42, -13, -10]:
				c.draw_line(Vector2(x-4, y), Vector2(x+4, y+1), GOLD, 1.5)
		c.draw_line(Vector2(-38, -49), Vector2(38, -49), INK, 8)
		c.draw_line(Vector2(-37, -49), Vector2(37, -49), WOOD_LIGHT, 5)
		c.draw_line(Vector2(-37, -51), Vector2(37, -51), GOLD, 1)
		var roof := PackedVector2Array([
			Vector2(-48, -58), Vector2(0, -84), Vector2(48, -58),
			Vector2(39, -54), Vector2(0, -75), Vector2(-39, -54),
		])
		c.draw_colored_polygon(PackedVector2Array([roof[0], roof[1], roof[2]]), INK)
		c.draw_colored_polygon(PackedVector2Array([
			Vector2(-41, -59), Vector2(0, -78), Vector2(41, -59),
			Vector2(33, -57), Vector2(0, -71), Vector2(-33, -57),
		]), WOOD)
		for i in 7:
			var tile := Vector2(-31 + i * 10.3, -63 - absf(i - 3) * 3.0)
			c.draw_line(tile, tile + Vector2(8, 4), WOOD_LIGHT, 2.2, true)
		c.draw_line(Vector2(-40, -58), Vector2(40, -58), GOLD, 1.4, true)
		c.draw_circle(Vector2(0, -78), 3.2, GOLD)
		c.draw_circle(Vector2(0, -78), 1.3, Color("fff4bc"))
		c.draw_line(Vector2(38, -49), Vector2(43, -39), BRASS, 4)
		c.draw_line(Vector2(43, -39), Vector2(48, -39), GOLD, 3)
	var rope_top := -49 if above else -128
	c.draw_line(Vector2(-8, rope_top), Vector2(-8, 2), BRASS, 4)
	c.draw_line(Vector2(-7, rope_top), Vector2(-7, 2), GOLD, 1.3)
	# The bucket catches a small warm highlight at the lip of the shaft.
	c.draw_arc(Vector2(-8, 0), 8, 0.0, PI, 16, INK, 3.0, true)
	c.draw_arc(Vector2(-8, -1), 6, 0.0, PI, 16, GOLD, 1.2, true)
	if not above:
		for i in 3:
			var ripple := 11.0 + fposmod(t * 7.0 + i * 8.0, 18.0)
			c.draw_arc(Vector2(0, -7), ripple, 0.08, PI - 0.08,
				18, Color(WATER, 0.42 - i * 0.1), 1.3, true)
	for i in 10:
		var u := fposmod(t * 0.21 + i * 0.17, 1.0)
		var p := Vector2(22 * sin(i * 3.75 + u * TAU), -120 * (1 - u))
		var dir := Vector2.from_angle(i + t * 2)
		c.draw_line(p - dir * 3, p + dir * 3, Color(FOAM, 0.62), 3.2, true)
		c.draw_circle(p + dir * 2, 1.5, Color("fff5c7"))


static func _anchor(c: CanvasItem, t: float, above: bool) -> void:
	# A small moored ferry serves both sides of the crossing. Its waterline,
	# timber grain and sail remain readable when the lower layer is dimmed.
	var swing := sin(t * 1.45) * 6.0
	var p := Vector2(swing, -34 + cos(t * 2.9))
	for i in 5:
		c.draw_circle(p, 55 - 8 * i, Color(GOLD, 0.05))
	_ellipse(c, Vector2(0, -48), 103, 19, Color(WATER, 0.16 if above else 0.23))
	c.draw_arc(Vector2(-4, -48), 88, 0.1, PI - 0.1, 32, Color(FOAM, 0.48), 2.2, true)
	c.draw_line(Vector2(-72, -38), Vector2(-112, -31), Color(FOAM, 0.58), 2.0, true)
	c.draw_line(Vector2(72, -38), Vector2(111, -31), Color(FOAM, 0.42), 1.7, true)

	# Shadow, keel and warm planks.
	_ellipse(c, Vector2(0, -50), 90, 11, Color("06161b", 0.72))
	var hull := PackedVector2Array([
		Vector2(-87, -89), Vector2(-31, -80), Vector2(37, -80),
		Vector2(83, -93), Vector2(57, -64), Vector2(-60, -64),
	])
	c.draw_colored_polygon(hull, INK)
	c.draw_colored_polygon(PackedVector2Array([
		Vector2(-77, -84), Vector2(-29, -75), Vector2(35, -75),
		Vector2(70, -87), Vector2(51, -69), Vector2(-54, -69),
	]), WOOD if above else Color("263f46"))
	c.draw_polyline(PackedVector2Array([
		Vector2(-87, -89), Vector2(-31, -80), Vector2(37, -80), Vector2(83, -93),
	]), GOLD if above else BRASS, 3.0, true)
	c.draw_line(Vector2(-58, -66), Vector2(56, -66), WOOD_LIGHT, 3.0, true)
	c.draw_line(Vector2(-45, -75), Vector2(39, -75), Color("f0c879", 0.82), 1.5, true)
	for x in [-39, -18, 3, 24]:
		c.draw_line(Vector2(x, -77), Vector2(x + 4, -68), Color("4a3028", 0.9), 1.2, true)
	c.draw_colored_polygon(PackedVector2Array([
		Vector2(58, -88), Vector2(84, -93), Vector2(67, -78),
	]), RED)
	c.draw_line(Vector2(64, -84), Vector2(76, -88), Color("ffb16d"), 1.2, true)

	# A low cabin gives the boat a recognisable silhouette in the deep layer.
	c.draw_colored_polygon(PackedVector2Array([
		Vector2(-17, -82), Vector2(26, -82), Vector2(23, -62), Vector2(-15, -62),
	]), INK)
	c.draw_colored_polygon(PackedVector2Array([
		Vector2(-12, -78), Vector2(21, -78), Vector2(19, -66), Vector2(-11, -66),
	]), Color("9c623e") if above else Color("345b60"))
	c.draw_line(Vector2(-17, -82), Vector2(26, -82), GOLD, 2.0, true)
	c.draw_rect(Rect2(-5, -75, 9, 8), Color("1b3135"))
	c.draw_line(Vector2(-3, -73), Vector2(1, -73), Color("f4d58b", 0.85), 1.2, true)

	if above:
		c.draw_line(Vector2(-28, -82), Vector2(-28, -163), INK, 6, true)
		c.draw_line(Vector2(-28, -82), Vector2(-28, -163), BRASS, 3.0, true)
		c.draw_colored_polygon(PackedVector2Array([
			Vector2(-25, -155), Vector2(35, -133), Vector2(-25, -101),
		]), INK)
		c.draw_colored_polygon(PackedVector2Array([
			Vector2(-23, -151), Vector2(28, -133), Vector2(-23, -106),
		]), SAIL)
		c.draw_polyline(PackedVector2Array([
			Vector2(-23, -151), Vector2(28, -133), Vector2(-23, -106),
		]), Color("4d7773"), 1.4, true)
		for i in 3:
			c.draw_line(Vector2(-20, -145 + i * 14), Vector2(19 - i * 5, -135 + i * 5),
				Color("8ab7a5", 0.75), 1.0, true)
		c.draw_colored_polygon(PackedVector2Array([
			Vector2(-29, -165), Vector2(-7, -160), Vector2(-29, -155),
		]), RED)
	else:
		# The same mast survives below the surface as a folded, teal canopy.
		c.draw_line(Vector2(-28, -82), Vector2(-28, -128), INK, 5, true)
		c.draw_line(Vector2(-28, -83), Vector2(-28, -127), Color("78aaa1"), 2, true)
		c.draw_colored_polygon(PackedVector2Array([
			Vector2(-25, -122), Vector2(20, -108), Vector2(-25, -91),
		]), Color("315d63", 0.92))
		c.draw_polyline(PackedVector2Array([
			Vector2(-25, -122), Vector2(20, -108), Vector2(-25, -91),
		]), Color("9ed3bf", 0.75), 1.2, true)
		c.draw_circle(Vector2(-28, -132), 4, Color("ffe4a0"))

	# The mooring line and anchor remain the interaction landmark.
	for i in 4:
		var link := Vector2(0, -78).lerp(p, i * 0.22)
		_ellipse(c, link, 5 if i % 2 == 0 else 3.5, 7.5, BRASS)
		_ellipse(c, link, 2, 4.8, INK)
	c.draw_arc(p, 6, 0, TAU, 24, GOLD, 3, true)
	for width in [8.0, 4.0]:
		var color := INK if width > 5 else GOLD
		c.draw_line(p + Vector2(0, 6), p + Vector2(0, 33), color, width, true)
		c.draw_line(p + Vector2(-13, 11), p + Vector2(13, 11), color, width, true)
		c.draw_arc(p + Vector2(0, 11), 22, 0.89, PI - 0.2, 24, color, width, true)
	c.draw_colored_polygon([p + Vector2(-27, 23), p + Vector2(-24, 10), p + Vector2(-13, 18)], GOLD)
	c.draw_line(p + Vector2(13, 25), p + Vector2(18, 30), Color("fff8c7"), 2)


static func _gate(c: CanvasItem, t: float, down: bool, warning: bool) -> void:
	_ellipse(c, Vector2(0, 4), 36, 11, Color("06171bc7"))
	for i in 7:
		var x := -27 + i * 8
		c.draw_rect(Rect2(x, -32, 8, 37), Color("573c30") if i % 2 else Color("674632"))
		c.draw_line(Vector2(x, -32), Vector2(x, 5), INK, 1)
		c.draw_line(Vector2(x + 2, -32), Vector2(x + 2, 2), Color("bd895779"), 1)
	for y in [-33, 2]:
		c.draw_rect(Rect2(-30, y, 60, 4), Color("865631"))
		c.draw_line(Vector2(-30, y), Vector2(30, y), GOLD, 1)
		for x in [-27, 27]:
			c.draw_circle(Vector2(x, y+2), 1.5, INK)
	for y in [-20, -9]:
		c.draw_line(Vector2(-25, y), Vector2(24, y), Color("73a8a1"), 2)
	c.draw_line(Vector2(-25, -24 if down else -12), Vector2(25, -24 if down else -12), WATER, 3)
	var hub := Vector2(-8, -27)
	c.draw_arc(hub, 21, 0, TAU, 32, INK, 6, true)
	for i in 6:
		var axis := Vector2.from_angle(i * PI / 3 + (0.5 if down else 0.0))
		c.draw_line(hub, hub + axis * 24, BRASS, 4)
		c.draw_line(hub, hub + axis * 23, GOLD, 1.1)
	c.draw_arc(hub, 20, 0, TAU, 32, GOLD, 3, true)
	c.draw_circle(hub, 6, GOLD)
	c.draw_circle(hub, 3, INK)
	c.draw_line(Vector2(22, 2), Vector2(22, -58), BRASS, 4)
	_bell(c, Vector2(22, -48), t, warning or down)


static func _bell(c: CanvasItem, p: Vector2, t: float, ringing: bool) -> void:
	if ringing:
		p.x += sin(t * 8) * 3.0
		for i in 3:
			var u := fposmod(t * 0.72 + i / 3.0, 1.0)
			c.draw_arc(p, 14 + u * 32, -0.62, 0.86, 16, Color(GOLD, 1 - u), 2.5, true)
	c.draw_circle(p + Vector2.DOWN * 9, 3, BRASS)
	c.draw_colored_polygon([p + Vector2(-5, -7), p + Vector2(5, -7),
		p + Vector2(10, 6), p + Vector2(-10, 6)], GOLD)
