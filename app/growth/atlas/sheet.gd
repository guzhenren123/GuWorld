extends RefCounted

# Measure once per presentation. The painter, focus loop and pointer use the
# same rectangles. World units never leave the atlas as screen coordinates.
const Knowledge = preload("res://app/growth/atlas/knowledge.gd")
const Ink = preload("res://app/growth/atlas/ink.gd")
const BANDS := Knowledge.BANDS
const LEGEND := [["脚下", Ink.RED], ["已探", Ink.LAND], ["水域", Ink.WATER],
	["可挖", Ink.CLAY], ["破口", Ink.OCHRE]]
const LOSS_ROWS := 4
var _ink := Ink.new()


func draw(canvas: CanvasItem, m: Dictionary, pointer := Vector2.INF, pressed := false) -> void:
	_ink.draw(canvas, m, pointer, pressed)


func _fit(text: String, font: Font, px: int, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
		return text
	var lo := 0
	var hi := text.length()
	while lo + 1 < hi:
		var mid := (lo + hi) >> 1
		if font.get_string_size(text.left(mid) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
			lo = mid
		else:
			hi = mid
	return text.left(lo) + "…"


func _lines(text: String, width: float, px: int) -> Array:
	var lines := []
	for part in text.split("\n", false):
		var rest := part.strip_edges()
		while not rest.is_empty():
			var line := _fit(rest, _ink.fonts.body, px, width)
			if line != rest:
				var count := maxi(1, line.length() - 1)
				# Keep the end of a sentence together when a page wraps.
				if count >= 8 and rest.length() - count < 5:
					count = rest.length() - 5
				line = rest.left(count)
			lines.append(line)
			rest = rest.substr(line.length())
	return lines


func _text(m: Dictionary, bounds: Rect2, text: String, size: int, color: Color,
		center := false, face := "body") -> void:
	if text.is_empty():
		return
	var font: Font = _ink.fonts[face]
	var px := roundi(size * m.u)
	while px > 10 and font.get_height(px) > bounds.size.y:
		px -= 1
	var line := _fit(text, font, px, bounds.size.x - 2)
	var width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var p := bounds.get_center() - Vector2(width, font.get_height(px)) * 0.5
	if not center:
		p.x = bounds.position.x
	p = p.round()
	m.texts.append({"text":line, "rect":Rect2(p, Vector2(width, font.get_height(px))),
		"bounds":bounds, "baseline":p + Vector2(0, font.get_ascent(px)), "face":face, "px":px, "color":color})


func _button(m: Dictionary, rect: Rect2, action: String, label: String, style := "normal",
		enabled := true, key := "") -> void:
	var u: float = m.u
	var hit := {"rect":rect, "action":action, "style":style, "enabled":enabled}
	m.hits.append(hit)
	var color: Color = Ink.GOLD if style == "camp" else Ink.WHITE
	if style in ["paper", "primary"]:
		color = Ink.DARK
	if not enabled:
		color = Ink.DIM
	var box := rect.grow(-5 * u)
	if action in ["close", "zoom_in", "zoom_out", "home", "mark", "preview_fast"]:
		hit.symbol = rect.position + Vector2(19 * u, rect.size.y * 0.5)
		box = box.grow_individual(-24 * u, 0, -3 * u, 0)
	if not m.touch and not key.is_empty():
		hit.key = key
		box.size.x -= (Ink.Controls.key_width(key) + 8) * u
	var large := action in ["close", "mark", "preview_fast", "confirm", "cancel"]
	_text(m, box, label, 19 if large else 16, color, true, "brush" if large else "body")


func layout(m: Dictionary) -> void:
	var vp: Vector2 = m.viewport
	var u := minf(vp.x / 960.0, vp.y / 600.0)
	m.u = u
	if not m.preview.is_empty():
		_dialog(m)
		return
	var paper := Rect2(18 * u, 70 * u, vp.x - 36 * u, vp.y - 204 * u)
	m.paper = paper
	m.chart = paper.grow_individual(-8 * u, -59 * u, -8 * u, -8 * u)
	m.pins = []
	m.roads = []
	m.legend = []
	_header(m)
	var y := paper.position.y + 6 * u
	var title := "六带剖面" if m.section else "第 %d 带  ·  %s" % [m.band, BANDS[m.band]]
	_text(m, Rect2(paper.position.x + 16 * u, y, 163 * u, 46 * u), title, 21, Ink.GOLD)
	if m.section:
		var message := "点选层带查看俯图" if m.touch else "点选层带或按 1–6 查看俯图"
		_text(m, Rect2(210 * u, y, 340 * u, 46 * u), message, 15, Ink.PALE)
	else:
		for i in LEGEND.size():
			var x := (212 + i * 65) * u
			m.legend.append({"point":Vector2(x, y + 23 * u), "color":LEGEND[i][1]})
			_text(m, Rect2(x + 10 * u, y, 50 * u, 46 * u), LEGEND[i][0], 14, Ink.PALE)
		_text(m, Rect2(paper.end.x - 372 * u, y, 72 * u, 46 * u), "%d ×" % m.zoom, 16, Ink.GOLD, true)
	var right := paper.end.x - 10 * u
	_button(m, Rect2(right - 289 * u, y, 103 * u, 46 * u), "home", "回脚下")
	_button(m, Rect2(right - 178 * u, y, 85 * u, 46 * u), "zoom_out",
		"剖面" if m.zoom == 1 else "缩小", "normal", not m.section)
	_button(m, Rect2(right - 85 * u, y, 85 * u, 46 * u), "zoom_in",
		"俯图" if m.section else "放大", "normal", m.zoom < 4)
	if m.section:
		_section(m)
	else:
		_plan(m)
	_footer(m)


func _header(m: Dictionary) -> void:
	var u: float = m.u
	var end: float = m.paper.end.x
	_text(m, Rect2(69 * u, 2 * u, 128 * u, 64 * u), "山河舆图", 31, Ink.WHITE, false, "brush")
	_button(m, Rect2(end - 125 * u, 11 * u, 125 * u, 48 * u), "close", "收起舆图", "nav")
	var tracking := PackedStringArray()
	var clues := PackedStringArray()
	for hint in m.hints:
		var group := tracking if hint.title in ["缺蛊", "材料"] else clues
		group.append(hint.title + "  " + hint.text)
	var width := end - 430 * u
	var lines := []
	for group in [tracking, clues]:
		lines.append_array(_lines("    ·    ".join(group), width - 4, roundi(15 * u)))
	if lines.is_empty():
		lines = ["青山有路，水下有天。", "营地可快行，未踏足之处留白。"]
	m.hint_pages = ceili(lines.size() / 2.0)
	m.hint_page %= m.hint_pages
	for i in 2:
		var index: int = m.hint_page * 2 + i
		if index < lines.size():
			_text(m, Rect2(220 * u, (8 + 26 * i) * u, width, 26 * u),
				lines[index], 15, Ink.GOLD if i == 0 else Ink.PALE)
	if m.hint_pages > 1:
		_button(m, Rect2(end - 202 * u, 11 * u, 65 * u, 48 * u), "hint_next",
			"%d/%d" % [m.hint_page + 1, m.hint_pages])


func _footer(m: Dictionary) -> void:
	var u: float = m.u
	var paper: Rect2 = m.paper
	var y := paper.end.y + 10 * u
	_text(m, Rect2(paper.position.x, y, 66 * u, (46 if m.touch else 24) * u), "营地", 19, Ink.GOLD, true, "brush")
	if not m.touch:
		_text(m, Rect2(paper.position.x, y + 24 * u, 66 * u, 22 * u), "Q / E", 13, Ink.PALE, true)
	var step := minf(176 * u, (paper.size.x - 72 * u) / maxi(1, m.camps.size()))
	for i in m.camps.size():
		var id: String = m.camps[i]
		var site: Dictionary = m.sites[id]
		var r := Rect2(paper.position.x + 79 * u + step * i, y, step - 7 * u, 46 * u)
		var label := "%s · %d" % [site.name, site.pos.band]
		_button(m, r, "site:" + id, label, "active" if m.selection.get("site") == id else "camp")
	if m.camps.is_empty():
		_text(m, Rect2(paper.position.x + 79 * u, y, 240 * u, 46 * u), "尚未发现营地", 16, Ink.PALE)
	y += 57 * u
	var title := "脚下  ·  " + str(m.sites.get(m.here, {}).get("name", BANDS[m.player.band]))
	var help := "点选已探地面或地名，再落笔标记。" + ("" if m.touch else "方向键可逐格选点。")
	if not m.selection.is_empty():
		title = "选中  ·  " + m.selection.label + "    /    " + BANDS[m.band]
		help = "快行前可查看本次行程。" if m.selection.get("site") in m.camps else "仅营地可快行。"
	elif m.section:
		help = "金字为营地，墨线为走过的路。"
	_text(m, Rect2(paper.position.x, y, paper.size.x - 382 * u, 29 * u), title, 19, Ink.WHITE)
	_text(m, Rect2(paper.position.x, y + 30 * u, paper.size.x - 382 * u, 25 * u), help, 14, Ink.PALE)
	_button(m, Rect2(paper.end.x - 370 * u, y, 166 * u, 54 * u),
		"mark", "落笔标记", "normal", not m.selection.is_empty(), "M")
	_button(m, Rect2(paper.end.x - 194 * u, y, 194 * u, 54 * u),
		"preview_fast", "快行预览", "primary", m.selection.get("site") in m.camps, "Enter")


func _dialog(m: Dictionary) -> void:
	var u: float = m.u
	var size := Vector2(560, 364) * u
	var box := Rect2((m.viewport - size) * 0.5, size)
	m.dialog = box
	var x := box.position.x + 30 * u
	var y := box.position.y + 22 * u
	var p: Dictionary = m.preview
	var name: String = m.sites[p.site].name
	var combat: bool = p.get("requires_confirmation", false)
	var title := ("撤出并前往  ·  " if combat else "前往营地  ·  ") + name
	_text(m, Rect2(x, y, 500 * u, 54 * u), title, 29, Ink.GOLD, true, "brush")
	var prompt: String = p.get("reason", "尚无有效预览，请取消后重试。")
	var lines := []
	if p.ready:
		prompt = "本次交战将结束，确认撤出并快行？" if combat else "确认前往这处营地？"
		for loss in p.losses:
			lines.append_array(_lines("·  " + loss, 465 * u, roundi(17 * u)))
		if lines.is_empty():
			lines.append("已拾物品保留。" if combat else "快行不消耗元石，也不恢复气血或真元。")
	_text(m, Rect2(x, y + 65 * u, 500 * u, 32 * u), prompt, 17, Ink.WHITE)
	var start: int = m.loss_page * LOSS_ROWS
	for i in LOSS_ROWS:
		if start + i < lines.size():
			_text(m, Rect2(x + 14 * u, y + (111 + 32 * i) * u, 470 * u, 32 * u),
				lines[start + i], 17, Ink.WARNING if combat else Ink.PALE)
	var bottom := box.end.y - 80 * u
	m.more_losses = start + LOSS_ROWS < lines.size()
	_button(m, Rect2(x, bottom, 218 * u, 52 * u), "cancel", "取消  ·  留在原地")
	var right := Rect2(x + 232 * u, bottom, 268 * u, 52 * u)
	if m.more_losses:
		_button(m, right, "loss_next", "继续查看损失  %d/%d" % [m.loss_page + 1,
			ceili(float(lines.size()) / LOSS_ROWS)], "active")
	else:
		_button(m, right, "confirm", "确认撤出并前往" if combat else "确认前往",
			"danger" if combat else "primary", p.ready)


func _routes(m: Dictionary, points: Dictionary) -> void:
	for link in m.routes:
		if link.a in points and link.b in points:
			m.roads.append({"a":points[link.a], "b":points[link.b], "kind":link.kind})


func _section(m: Dictionary) -> void:
	var u: float = m.u
	var box: Rect2 = m.chart
	var row := box.size.y / 6.0
	var col := (box.size.x - 92 * u) / 7.0
	for band in range(1, 7):
		var r := Rect2(box.position + Vector2(4 * u, (band - 0.5) * row - 23 * u), Vector2(84, 46) * u)
		_button(m, r, "band:" + str(band), "%d  %s" % [band, BANDS[band]],
			"active" if band == m.band else "normal")
	var points := {}
	for id in m.sites:
		var site: Dictionary = m.sites[id]
		var column := "ABCDEFG".find(id.left(1))
		if column < 0:
			continue
		var center := box.position + Vector2(92 * u + (column + 0.5) * col, (site.pos.band - 0.5) * row)
		var size := Vector2(minf(94 * u, col - 4 * u), 46 * u)
		points[id] = center
		var style := "camp" if id in m.camps else "paper"
		_button(m, Rect2(center - size * 0.5, size), "pin:" + id, site.name, style)
		if id == m.here:
			m.pins.append({"kind":"player", "point":center - Vector2(size.x * 0.5, 0)})
	_routes(m, points)


func _plan(m: Dictionary) -> void:
	var bounds := []
	for site in m.sites.values():
		if site.pos.band == m.band:
			bounds.append(Knowledge.xy(site.pos))
	if m.player.band == m.band:
		bounds.append(Knowledge.xy(m.player))
	for mark in m.marks:
		bounds.append(Knowledge.xy(mark.pos))
	for cell in m.cells.values():
		var center := Knowledge.xy(cell.pos)
		var half: Vector2 = Vector2.ONE * cell.size * 0.5
		bounds.append(center - half)
		bounds.append(center + half)
	m.scale = 0.0
	if bounds.is_empty():
		_text(m, m.chart, "尚未踏足此地", 25, Ink.DARK, true, "brush")
		return
	var extent := Rect2(bounds[0], Vector2.ZERO)
	for p in bounds:
		extent = extent.expand(p)
	var area: Rect2 = m.chart.grow(-54 * m.u)
	m.scale = minf(area.size.x / maxf(320, extent.size.x), area.size.y / maxf(256, extent.size.y)) * m.zoom
	var center := extent.get_center()
	if m.zoom > 1:
		if not m.selection.is_empty():
			center = Knowledge.xy(m.selection.pos)
		elif m.player.band == m.band:
			center = Knowledge.xy(m.player)
	m.origin = area.get_center() - center * m.scale
	for cell in m.cells.values():
		var size: Vector2 = Vector2.ONE * cell.size * m.scale
		var point := _project(m, cell.pos)
		cell.full_rect = Rect2(point - size * 0.5, size)
		cell.rect = cell.full_rect.intersection(m.chart)
	var points := {}
	for id in m.sites:
		var site: Dictionary = m.sites[id]
		if site.pos.band == m.band:
			var p := _project(m, site.pos)
			if _pin(m, p, "site", site.name, id):
				points[id] = p
	# On a surveyed floor the actual path can bend around a wall, or go
	# through either of two breaches. A straight link would imply a false path.
	if m.cells.is_empty():
		_routes(m, points)
	for cell in m.cells.values():
		if cell.note != "":
			_pin(m, _project(m, cell.pos), "feature", cell.note)
	for mark in m.marks:
		_pin(m, _project(m, mark.pos), "mark", mark.label)
	if not m.selection.is_empty():
		_pin(m, _project(m, m.selection.pos), "selection")
	if m.player.band == m.band:
		_pin(m, _project(m, m.player), "player")
	# Reserve only blank paper. A zoom, mark or newly explored path can use this corner.
	var rose := Rect2(Vector2(m.chart.end.x - 139 * m.u, m.chart.position.y + 23 * m.u), Vector2.ONE * 116 * m.u)
	if _clear_margin(m, rose):
		m.compass = rose
		for i in 4:
			var p: Vector2 = rose.get_center() + Vector2.UP.rotated(i * PI / 2) * 45 * m.u
			_text(m, Rect2(p - Vector2.ONE * 12 * m.u, Vector2.ONE * 24 * m.u), "北东南西"[i],
				18, Ink.RED if i == 0 else Ink.DARK, true, "brush")


func _clear_margin(m: Dictionary, rect: Rect2) -> bool:
	if _occupied(m, rect):
		return false
	for cell in m.cells.values():
		if cell.rect.has_area() and rect.intersects(cell.rect):
			return false
	for pin in m.pins:
		if rect.grow(22 * m.u).has_point(pin.point):
			return false
		if pin.has("rect") and rect.intersects(Rect2(pin.point, Vector2.ZERO).expand(pin.rect.get_center())):
			return false
	for road in m.roads:
		if rect.intersects(Rect2(road.a, Vector2.ZERO).expand(road.b)):
			return false
	return true


func _project(m: Dictionary, pos: Dictionary) -> Vector2:
	return m.origin + Knowledge.xy(pos) * m.scale


func _pin(m: Dictionary, point: Vector2, kind: String, label := "", id := "") -> bool:
	var u: float = m.u
	var box: Rect2 = m.chart
	if not box.grow(-10 * u).has_point(point):
		return false
	var pin := {"kind":kind, "point":point}
	if kind == "site":
		pin.site = id
	m.pins.append(pin)
	if label.is_empty():
		return true
	var width := clampf(_ink.fonts.body.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(16 * u)).x
		+ 22 * u, 74 * u, 164 * u)
	var size := Vector2(width, (46 if kind == "site" else 30) * u)
	var top := point.y <= box.get_center().y
	for side in [top, not top]:
		var y := box.position.y + 5 * u if side else box.end.y - size.y - 5 * u
		for shift in [0, 1, -1, 2, -2, 3, -3]:
			var x := clampf(point.x - width / 2 + shift * (width + 6 * u),
				box.position.x + 6 * u, box.end.x - width - 6 * u)
			var rect := Rect2(Vector2(x, y), size)
			if _occupied(m, rect):
				continue
			pin.rect = rect
			if kind == "site":
				var style := "camp" if id in m.camps else "paper"
				_button(m, rect, "pin:" + id, label, "active" if id == m.selection.get("site") else style)
			else:
				_text(m, rect.grow(-2 * u), label, 14, Ink.DARK, true)
			return true
	return true


func _occupied(m: Dictionary, rect: Rect2) -> bool:
	for pin in m.pins:
		if pin.has("rect") and pin.rect.intersects(rect.grow(3 * m.u)):
			return true
	return false
