extends RefCounted

const W = preload("res://rules/brotato/killer_weave.gd")
const Style = preload("res://app/expedition_style.gd")
const CUSTOM = preload("res://rules/brotato/custom_km_builder.gd")
const SWORD_ART = preload("res://app/sword_art.gd")
const STEP := Vector2(124, 111)
const DROP_TOLERANCE := 13.0
const PRESETS := [
	Vector2(0.06, 0.48), Vector2(0.49, 0.10), Vector2(0.49, 0.88),
	Vector2(0.94, 0.48), Vector2(0.06, 1.0), Vector2(0.94, 0.0),
]

var area := Rect2()
var field := Rect2()
var wires := []
var hint := ""
var invalid_wire := false
var _centers := []
var _edges := []


func resize(rect: Rect2) -> void:
	if rect != area:
		_centers.clear()
	area = rect
	field = rect.grow_individual(-56, -42, -70, -75)


func point(pos: Vector2) -> Vector2:
	return field.position + pos * field.size


func normalized(p: Vector2) -> Vector2:
	return ((p - field.position) / field.size).clamp(Vector2.ZERO, Vector2.ONE)


func _fits(points: Array, pos: Vector2, skip: int) -> bool:
	for i in points.size():
		if i == skip:
			continue
		var delta: Vector2 = ((points[i] - pos) * field.size).abs()
		if delta.x < STEP.x and delta.y < STEP.y:
			return false
	return true


# Find the closest vacant patch of paper without shifting the other Gu.
func place(points: Array, wanted: Vector2, skip := -1) -> Vector2:
	if _fits(points, wanted, skip):
		return wanted
	var best := Vector2.INF
	var distance := INF
	for y in 15:
		for x in 25:
			var pos := Vector2(x / 24.0, y / 14.0)
			var d := ((pos - wanted) * field.size).length_squared()
			if d < distance and _fits(points, pos, skip):
				distance = d
				best = pos
	return best


func arrange(graph: Dictionary) -> void:
	var n: int = graph.ids.size()
	graph.points.clear()
	if n == 0:
		return
	var sequence := W.GRAPH.order(n, graph.edges)
	var levels := []
	var depths := {}
	var fallback := false
	for i in sequence:
		var depth := 0
		for edge in graph.edges:
			if edge[1] == i:
				depth = maxi(depth, int(depths[edge[0]]) + 1)
		depths[i] = depth
		if levels.size() <= depth:
			levels.append([])
		levels[depth].append(i)
		fallback = fallback or levels[depth].size() > 3 or depth > 3
	graph.points.resize(n)
	if fallback:
		for j in sequence.size():
			graph.points[sequence[j]] = Vector2(0.08 + (j if j < 3 else 5 - j) * 0.42, 0.16 if j < 3 else 0.84)
		return
	for i in levels.size():
		var column: Array = levels[i]
		var dx := minf(0.60, 0.96 / maxi(1, levels.size() - 1))
		var x := 0.5 + dx * (i - (levels.size() - 1) * 0.5)
		for j in column.size():
			var dy := 0.70 if column.size() <= 2 else 0.49
			graph.points[column[j]] = Vector2(x, 0.50 + dy * (j - (column.size() - 1) * 0.5))


func ensure_positions(graph: Dictionary) -> void:
	if graph.points.size() != graph.ids.size():
		arrange(graph)
		return
	for i in graph.points.size():
		if not _fits(graph.points, graph.points[i], i):
			arrange(graph)
			return


func edge_at(p: Vector2, tolerance := 8.0) -> Array:
	# The token and its output port own the pointer even if a curve passes
	# underneath. A drop should only splice a visible section of the line.
	for center in _centers:
		if Rect2(center - Vector2(36, 34), Vector2(72, 68)).has_point(p) \
				or Rect2(center + Vector2(36, -16), Vector2(30, 32)).has_point(p) \
				or Rect2(center + Vector2(-53, 35), Vector2(106, 38)).has_point(p):
			return []
	var best := tolerance
	var edge := []
	for wire in wires:
		var line: PackedVector2Array = wire.line
		for j in range(1, line.size()):
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, line[j - 1], line[j]))
			if d < best:
				best = d
				edge = wire.edge
	return edge


func midpoint(edge: Array) -> Vector2:
	for wire in wires:
		if wire.edge == edge and not wire.line.is_empty():
			return normalized(wire.line[wire.line.size() / 2])
	return Vector2(0.5, 0.5)


func _sync_wires(centers: Array, edges: Array) -> void:
	if _centers == centers and _edges == edges:
		return
	_centers = centers
	_edges = edges.duplicate(true)
	wires.clear()
	for edge in _edges:
		var line := _curve(centers[edge[0]], centers[edge[1]], centers)
		wires.append({"edge": edge, "line": line})


func _curve(a: Vector2, b: Vector2, centers: Array) -> PackedVector2Array:
	var delta := b - a
	var along := Vector2(delta.x * 0.48, 0)
	var bend := Vector2.ZERO
	# Approach vertical neighbours from the side to clear their captions.
	if absf(delta.x) < 105:
		var side := -1.0 if minf(a.x, b.x) > area.position.x + 116 else 1.0
		along = Vector2.ZERO
		bend = Vector2(side * 112.0, 0)
	for p in centers:
		if p == a or p == b:
			continue
		var near := Geometry2D.get_closest_point_to_segment(p, a, b)
		if near.distance_to(p) < 70 and bend == Vector2.ZERO:
			var normal := delta.normalized().orthogonal()
			if normal.dot(p - near) > 0:
				normal = -normal
			bend = normal * 114.0
			break
	var line := PackedVector2Array()
	for j in 41:
		var p := a.bezier_interpolate(a + along + bend, b - along + bend, b, j / 40.0)
		var port_side := p.x > b.x + 25 and absf(p.y - b.y) <= 17
		if p.distance_to(a) >= 30 and p.distance_to(b) >= (65 if port_side else 34):
			line.append(p.clamp(area.position + Vector2.ONE * 7, area.end - Vector2.ONE * 7))
	return line


func _arrow(ui, th, line: PackedVector2Array, color: Color, bright: bool) -> void:
	if line.size() < 2:
		return
	var tip := line[-1]
	var dir := line[-2].direction_to(tip)
	var cross := dir.orthogonal() * 5.5
	var tail := tip - dir * 13
	ui.draw_polyline(line, Color(th.c("bg_card"), 0.96), 8.0, true)
	ui.draw_polyline(line, color, 3.2 if bright else 2.1, true)
	ui.draw_colored_polygon(PackedVector2Array([tip, tail - cross, tail + dir * 3, tail + cross]), color)
	if line.size() > 10:
		var mid := line[line.size() / 2]
		Style.diamond(ui, mid, 4.5, color)
		Style.diamond(ui, mid, 1.8, th.c("bg_card"))


func _background(ui, paint, th, empty: bool) -> void:
	var tint: Color = th.accent_ink()
	var gold: Color = th.c("border_gold")
	var paper: Color = th.c("bg_card")
	ui.draw_rect(area, paper)
	paint.landscape(ui, "sancha", area, Color(Color.WHITE, 0.21 if th.is_light() else 0.13))
	paint.fade(ui, area, Color(paper, 0.22), Color(paper, 0.88))
	var seal := area.get_center() - Vector2(0, 31 if empty else 0)
	var diameter := area.size.y * (0.69 if empty else 0.87)
	th.draw_astrolabe(ui, seal, diameter, Color(1, 1, 1, 0.35 if th.is_light() else 0.075))
	ui.draw_arc(seal, diameter * 0.5 + 6, 0, TAU, 100, Color(gold, 0.33), 1, true)
	ui.draw_rect(area, gold, false, 1.5)
	ui.draw_rect(area.grow(-5), Color(gold, 0.54), false)
	paint.filigree(ui, area.grow(-2), gold, 25)
	for x in range(int(area.position.x) + 18, int(area.end.x) - 8, 24):
		for y in range(int(area.position.y) + 18, int(area.end.y) - 8, 24):
			ui.draw_circle(Vector2(x, y), 1.05, Color(tint, 0.16), true, -1, true)


func _empty(ui, th, editable: bool, single: bool, travel: bool) -> void:
	var c := area.get_center()
	var ink: Color = th.accent_ink()
	var a := c - Vector2(142, 36)
	var b := c + Vector2(0, -96)
	var d := c + Vector2(0, 25)
	var e := c + Vector2(142, -36)
	for pair in [[a,b], [a,d], [b,e], [d,e]]:
		_arrow(ui, th, _curve(pair[0], pair[1], []), Color(ink, 0.56), false)
	var seals := [a, b, d, e]
	var colors := [Style.INK, Color("903d2c"), Color("2e566e"), Style.INK]
	for i in seals.size():
		var p: Vector2 = seals[i]
		ui.draw_circle(p, 34, Color(colors[i], 0.22), true, -1, true)
		ui.draw_circle(p, 29, colors[i], true, -1, true)
		ui.draw_circle(p, 29, Style.GILT, false, 2, true)
		ui.draw_circle(p, 25, Color(Style.GILT, 0.66), false, 1, true)
		Style.diamond(ui, p - Vector2(0, 29), 4, Style.GILT)
		th.txt_center(ui, "brush", Rect2(p - Vector2(27, 27), Vector2(54, 54)), ["引", "炎", "霜", "合"][i], 27, Style.SILK)
	var hint := "从左侧选蛊，或拖到卷中"
	if single:
		hint = "先选一只攻伐蛊作核心"
	if not editable:
		hint = "此式尚未收录"
	th.txt_center(ui, "bold", Rect2(c - Vector2(220, -76), Vector2(440, 36)), hint, 20, th.c("ink_title"))
	var info := "从蛊旁的加号拉线，可分流、交叉与汇合" if editable else "回到波间休整点后即可推演"
	if travel:
		info = "可在联动谱中查阅蛊虫搭配"
	if single and editable:
		info = "辅蛊自动接入核心，选中可切换用途"
	th.txt_center(ui, "body", Rect2(c - Vector2(225, -114), Vector2(450, 28)), info, 16, th.c("ink_primary"))


func _draw_gu_token(ui: CanvasItem, paint, th, run, gu_id: String, pos: Vector2, size: float, alpha := 1.0) -> void:
	var def: Dictionary = W.definition(run, gu_id)
	var icon := str(def.get("icon", ""))
	if not icon.is_empty() and paint.draw_file(ui, icon, pos, Vector2.ONE * size, Color(1, 1, 1, alpha)):
		return
	if gu_id == SWORD_ART.SWORDS.FLYING:
		var color: Color = SWORD_ART.VIOLET if SWORD_ART.SWORDS.has_gu(run, "item_ri_sword_pattern") else SWORD_ART.JADE
		SWORD_ART.draw_blade(ui, pos, Vector2(0.76, -0.65).normalized(), size * 0.92, color, alpha)
		return
	var glyph := str(def.get("name", gu_id)).left(1)
	th.txt_center(ui, "bold", Rect2(pos - Vector2.ONE * size * 0.5, Vector2.ONE * size), glyph, maxi(12, roundi(size * 0.42)), Color(th.c("ink_title"), alpha))


func draw(ui, paint, th, run, hits: Array, editor, graph: Dictionary, editable: bool, single: bool, core: String) -> void:
	_background(ui, paint, th, graph.ids.is_empty())
	hint = ""
	invalid_wire = false
	if graph.ids.is_empty():
		_sync_wires([], [])
		if editable and editor.drag.begins_with("weave:add:") and area.has_point(ui.pointer):
			_draw_gu_token(ui, paint, th, run, editor.drag.get_slice(":", 2), ui.pointer, 56.0, 0.9)
		else:
			_empty(ui, th, editable, single, editor.travel_reader)
		return
	var centers := []
	for pos in graph.points:
		centers.append(point(pos))
	_sync_wires(centers, graph.edges)
	var selected: int = editor.selected
	var source: int = editor.source
	var drag_idx := -1
	var adding := ""
	if editable and editor.drag != "" and ui.pointer.distance_to(editor.drag_start) >= 6.0:
		var arg: String = editor.drag.get_slice(":", 2)
		if editor.drag.begins_with("weave:add:"):
			adding = arg
		elif editor.drag.begins_with("weave:port:"):
			source = int(arg)
		else:
			drag_idx = int(arg)
	var accent: Color = th.accent_ink()
	var hovered := edge_at(ui.pointer, DROP_TOLERANCE if adding != "" else 8.0) if area.has_point(ui.pointer) else []
	var origin := drag_idx if drag_idx >= 0 else source
	var target := -1
	var wire_color := accent
	if editable and not single:
		for i in centers.size():
			if Rect2(centers[i] - Vector2(36, 34), Vector2(72, 68)).has_point(ui.pointer):
				hovered = []
				if origin >= 0 and origin < centers.size() and origin != i:
					target = i
					var action := W.GRAPH.wire_action(graph, origin, target)
					var verb := "连接"
					if action == "cycle":
						verb = "会形成回路，无法连接"
						invalid_wire = true
						wire_color = th.ui_text_color("health")
					elif action == "disconnect":
						verb = "断开已有连线"
						wire_color = th.c("cinnabar")
					hint = "%s → %s · %s" % [W.gu_name(run, graph.ids[origin]), W.gu_name(run, graph.ids[target]), verb]
				break
		if editor.replacing >= 0 or origin >= 0:
			hovered = []
		elif not editor.inserting.is_empty():
			hovered = editor.inserting
		elif not hovered.is_empty():
			var start := W.gu_name(run, graph.ids[hovered[0]])
			var end := W.gu_name(run, graph.ids[hovered[1]])
			if adding != "":
				hint = "松开插蛊 · %s → %s → %s" % [start, W.gu_name(run, adding), end]
			else:
				hint = "%s → %s · 点线插蛊，右键断开连线" % [start, end]
	for wire in wires:
		var edge: Array = wire.edge
		var a: int = edge[0]
		var color: Color = run.path_color(W.definition(run, graph.ids[a]).path).lerp(th.c("ink_primary"), 0.48)
		var bright: bool = edge == hovered or (hovered.is_empty() and selected in edge)
		if not bright:
			color.a = 0.64
		_arrow(ui, th, wire.line, accent if edge == hovered else color, bright)
	if adding != "":
		_draw_gu_token(ui, paint, th, run, adding, ui.pointer, 56.0, 0.85)
		if not hovered.is_empty():
			ui.draw_circle(point(midpoint(hovered)), 12, accent, false, 2.5, true)
	if source >= 0 and source < centers.size() and area.has_point(ui.pointer):
		var p: Vector2 = centers[source] + Vector2(51, 0)
		ui.draw_dashed_line(p, ui.pointer, wire_color, 2.5, 7.0, true, true)
	for i in centers.size():
		var id: String = graph.ids[i]
		var p: Vector2 = centers[i]
		var body := Rect2(p - Vector2(36, 34), Vector2(72, 68))
		var port := Rect2(p + Vector2(36, -16), Vector2(30, 32))
		var active := selected == i or source == i
		var hot := body.has_point(ui.pointer)
		var missing := W.availability(run, id) != ""
		var ink: Color = th.ui_text_color("health") if missing else (accent if active or hot else th.c("ink_title"))
		var hue: Color = run.path_color(W.definition(run, id).path)
		if target == i or editor.replacing == i:
			ui.draw_circle(p, 37, wire_color, false, 2.2, true)
		elif active or id == core:
			ui.draw_circle(p, 37, th.c("border_gold"), false, 1.8, true)
			Style.diamond(ui, p - Vector2(0, 37), 4.5, th.c("border_gold"))
		ui.draw_circle(p + Vector2(0, 3), 32, Color(th.c("ink_primary"), 0.11), true, -1, true)
		ui.draw_circle(p, 32, th.c("bg_card"), true, -1, true)
		ui.draw_circle(p, 29, Color(hue, 0.16), true, -1, true)
		ui.draw_circle(p, 32, ink if active or hot else Color(ink, 0.54), false, 3 if active else 1.3, true)
		Style.medallion(ui, th, p, 27, ink)
		_draw_gu_token(ui, paint, th, run, id, p, 45.0, 0.4 if missing else 1.0)
		var seal := p - Vector2(24, 22)
		ui.draw_circle(seal, 11, Style.primary_fill(th) if active else th.c("ink_primary"), true, -1, true)
		th.txt_center(ui, "bold", Rect2(seal - Vector2.ONE * 11, Vector2.ONE * 22), str(i + 1), 14, th.c("btn_on_accent") if active else th.c("bg_card"))
		var label := W.gu_name(run, id)
		var tag := W.badge(run, id)
		if id == core:
			tag = "核心 · " + W.nature(run, id)
		if single:
			tag = "核心" if i == 0 else CUSTOM.AUX_ROLES[graph.roles[i - 1]]
		if missing:
			tag = W.availability(run, id)
		var box := Rect2(p + Vector2(-53, 35), Vector2(106, 38))
		ui.draw_colored_polygon(th._chamfer_points(box, 5), Color(th.c("bg_card"), 0.92))
		th.txt_center(ui, "bold", Rect2(box.position, Vector2(106, 19)), Style.fit(th, "bold", label, 15, 102), 15, ink)
		th.txt_center(ui, "body", Rect2(box.position + Vector2(0, 19), Vector2(106, 18)), tag, 13, ink if missing else th.c("ink_primary"))
		hits.append({"id": "weave:pick:%d" % i, "rect": body, "enabled": true})
		if editable and not single:
			var handle := port.get_center()
			var filled := source == i or port.has_point(ui.pointer)
			ui.draw_circle(handle, 12, Style.primary_fill(th) if filled else th.c("bg_card"), true, -1, true)
			ui.draw_circle(handle, 12, accent, false, 1.6, true)
			for axis in [Vector2.RIGHT, Vector2.DOWN]:
				ui.draw_line(handle - axis * 5, handle + axis * 5, th.c("btn_on_accent") if filled else accent, 2)
			hits.append({"id": "weave:port:%d" % i, "rect": port, "enabled": true})
	if target < 0 and drag_idx >= 0 and drag_idx < centers.size():
		ui.draw_dashed_line(centers[drag_idx], ui.pointer, accent, 2, 6)
		_draw_gu_token(ui, paint, th, run, graph.ids[drag_idx], ui.pointer, 56.0, 0.82)
