extends RefCounted

## The field, travel book and atlas use the same lacquer, brass and keycaps.
## Drawing only: the caller retains the hit rectangle and the bound action.
const ICONS := "res://art/mod/growth/controls.png"
const ICON := {"atlas": 0, "book": 1, "rest": 2, "dash": 3, "swap": 4, "interact": 5, "cancel": 6}
const GOLD := Color("f5cf87")
const SILK := Color("fff2d3")
const INK := Color("092427")
const MINT := Color("92e5ce")
# Upper wash, lower wash, rim.
const COLORS := {
	"plain": [Color("264946"), Color("102b30"), Color("719187")],
	"nav": [Color("234844f7"), Color("0a2228f5"), Color("c2a16b")],
	"row": [Color("1b3b3c"), Color("102d31"), Color("41655f")],
	"active": [Color("247565"), Color("10483f"), GOLD],
	"primary": [Color("ffdfa1"), Color("dca75d"), Color("fff1b9")],
	"danger": [Color("993f32"), Color("5c271f"), Color("e5986a")],
	"paper": [Color("fff6db"), Color("e4cfa1"), Color("81683e")],
	"disabled": [Color("233837"), Color("142929"), Color("49615d")],
	"cap": [Color("112a2c"), Color("091a1f"), Color("69867f")],
}


static func emblem(ui, id: String, center: Vector2, size: float, tint := Color.WHITE) -> bool:
	if not ICON.has(id):
		return false
	var src := Rect2(128 * ICON[id], 0, 128, 128)
	return ui.art.draw_region(ui, ICONS, src, center, Vector2.ONE * size, tint)


static func _outline(r: Rect2, cut: float) -> PackedVector2Array:
	var a := r.position
	var b := r.end
	return PackedVector2Array([a + Vector2(cut, 0), Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut),
		b - Vector2(0, cut), b - Vector2(cut, 0), Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut),
		a + Vector2(0, cut)])


static func _stroke(c: CanvasItem, shape: PackedVector2Array, tint: Color, width: float) -> void:
	shape.append(shape[0])
	c.draw_polyline(shape, tint, width, true)


static func plate(c: CanvasItem, r: Rect2, tone: String, hot := false, pressed := false,
		u := 1.0, accent := Color.TRANSPARENT) -> void:
	var colors: Array = COLORS[tone]
	var top: Color = colors[0]
	var bottom: Color = colors[1]
	var rim: Color = accent if accent.a > 0 else colors[2]
	var key := tone == "cap"
	var raised := tone in ["primary", "danger", "nav", "active"]
	var cut := minf(9 * u, minf(r.size.x, r.size.y) * 0.16)
	var rect := r.grow(-0.7 * u)
	if pressed:
		rect.position.y += 2 * u
		rect.size.y -= 2 * u
		top = bottom.darkened(0.2)
		rim = SILK
	elif hot:
		top = top.lerp(Color.WHITE if tone == "primary" else MINT, 0.22)
		bottom = bottom.lightened(0.09)
		rim = SILK
	elif tone == "disabled":
		raised = false
	if not pressed and not key:
		var shadow := rect
		shadow.position.y += (3 if raised else 2) * u
		c.draw_colored_polygon(_outline(shadow, cut), Color("010e127d"))
	var points := _outline(rect, cut)
	c.draw_polygon(points, PackedColorArray([top, top, top, bottom, bottom, bottom, bottom, top]))
	_stroke(c, points, rim, (1.45 if raised or hot else 1.0) * u)
	if key:
		return
	if raised and rect.size.y >= 35 * u:
		var inner := rect.grow(-3.5 * u)
		_stroke(c, _outline(inner, cut * 0.74), Color(INK if tone == "primary" else rim, 0.4), u)
	# A reflected glint on the top bevel and a matching run on the lower right.
	if tone != "disabled":
		var a := points[0]
		var b := points[4]
		var length := minf(37 * u, rect.size.x * 0.27)
		c.draw_line(a, a + Vector2(length, 0), Color(SILK, 0.74 if raised else 0.32), u, true)
		c.draw_line(b, b - Vector2(length, 0), Color(rim, 0.6), u, true)


static func key_width(key: String) -> float:
	if key == "空格":
		return 40
	return maxf(23, key.length() * 8 + 12)


static func keycap(c: CanvasItem, font: Font, p: Vector2, key: String, tint := SILK, u := 1.0) -> void:
	var size := Vector2(key_width(key), 22) * u
	var r := Rect2((p - size * 0.5).round(), size)
	plate(c, r, "cap", false, false, u, Color(tint, 0.58))
	var px := roundi(14 * u)
	c.draw_string(font, (r.position + Vector2(0, size.y * 0.5 + px * 0.36)).round(),
		key, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, tint)
