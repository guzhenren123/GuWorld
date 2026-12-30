extends "res://app/themes.gd"

# Observe actual text after wrapping. Reset at the start of the foreground
# sheet so the frozen battle, shop or reward screen never enters the checks.
var pages := {}
var lines: Array[Dictionary] = []


func draw_book_folio(ui: CanvasItem, r: Rect2, tint := Color.WHITE) -> Dictionary:
	pages = super(ui, r, tint)
	lines.clear()
	return pages


func draw_scroll_sheet(ui: CanvasItem, bounds: Rect2) -> Rect2:
	var sheet := super(ui, bounds)
	pages = {"full": sheet}
	lines.clear()
	return sheet


func txt(ui: CanvasItem, kind: String, pos: Vector2, s: String, fsize: int, col: Color) -> void:
	super(ui, kind, pos, s, fsize, col)
	if not pages.is_empty() and not s.is_empty():
		var length := font(kind).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		var rect := Rect2(pos - Vector2(0, fsize * 0.8), Vector2(length, fsize))
		lines.append({"text": s, "rect": rect, "color": col})


func shows(fragment: String, ink := Color.TRANSPARENT) -> bool:
	for line in lines:
		if fragment in line.text and (ink == Color.TRANSPARENT or ink == line.color):
			return true
	return false


func within_page(r: Rect2) -> bool:
	if pages.has("left"):
		return pages.left.encloses(r) or pages.right.encloses(r)
	return pages.full.encloses(r)


func overlaps(i: int) -> String:
	var line := lines[i]
	for j in i:
		var prev := lines[j]
		if line.rect.grow(-0.5).intersects(prev.rect.grow(-0.5)):
			return "text overlap: %s / %s" % [line.text, prev.text]
	return ""
