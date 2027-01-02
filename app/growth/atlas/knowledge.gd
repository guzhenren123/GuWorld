extends RefCounted

# X crops the frame first. Build a second, positive list here: in particular,
# knowing a camp does not grant knowledge of its layout, exits or neighbours.
const BANDS := ["", "云外", "山巅", "地表", "浅地", "深地", "炉底"]
const FEATURES := {"W":"井口", "A":"锚链", "v":"下潜", "R":"石台", "G":"分水闸",
	"M":"猴王巢", "F":"地藏花", "S":"沉船舱"}
const HINTS := {"rumor":"传闻", "gu":"缺蛊", "missing_gu":"缺蛊", "material":"材料",
	"burial":"遗藏", "legacy":"遗藏"}
const EDGES := [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN]


static func valid_band(value: Variant) -> bool:
	return (value is int or value is float) and value >= 1 and value <= 6 and value == int(value)


static func position(value: Variant) -> Dictionary:
	if not value is Dictionary or not valid_band(value.get("band")):
		return {}
	for axis in ["x", "y"]:
		if not (value.get(axis) is int or value.get(axis) is float) or not is_finite(value[axis]):
			return {}
	return {"band":int(value.band), "x":float(value.x), "y":float(value.y)}


static func xy(pos: Dictionary) -> Vector2:
	return Vector2(pos.x, pos.y)


static func point(value: Variant) -> Vector2:
	if value is Vector2 or value is Vector2i:
		return Vector2(value)
	if value is Array and value.size() == 2 and (value[0] is int or value[0] is float) \
			and (value[1] is int or value[1] is float):
		return Vector2(value[0], value[1])
	return Vector2.INF


static func read(frame: Dictionary, band: int, section: bool) -> Dictionary:
	var nav: Dictionary = frame.get("nav", {})
	# A8 records site IDs, link IDs and layout:x:y keys in one per-character set.
	var seen: Dictionary = nav.seen if nav.get("seen") is Dictionary else {}
	var here := str(nav.get("site", ""))
	var m := {"band":band, "section":section, "player":position(nav.get("pos")), "here":"",
		"sites":{}, "camps":[], "routes":[], "cells":{}, "marks":[], "hints":[]}
	var sites: Dictionary = frame.get("sites", {})
	for id in sites:
		var site: Variant = sites[id]
		if not id is String or id.is_empty() or not site is Dictionary or site.get("hidden", false):
			continue
		var pos := position(site.get("pos"))
		if pos.is_empty() or site.get("band") != pos.band or site.get("id") != id:
			continue
		var visited: bool = id == here or seen.get(id) == true
		if not visited and id not in frame.get("camps", []):
			continue
		m.sites[id] = {"pos":pos, "name":str(site.get("name", id)), "visited":visited}
		if id == here:
			m.here = id
	for id in frame.get("camps", []):
		if id in m.sites and id not in m.camps:
			m.camps.append(id)
	for link in frame.get("links", []):
		if not link is Dictionary or link.get("hidden", false) or seen.get(link.get("id")) != true:
			continue
		var a := str(link.get("a", ""))
		var b := str(link.get("b", ""))
		if a in m.sites and b in m.sites and m.sites[a].visited and m.sites[b].visited:
			m.routes.append({"a":a, "b":b, "kind":str(link.get("kind", ""))})
	if not section:
		_read_cells(m, frame, seen)
		_read_marks(m, nav.get("marks", []))
	_read_hints(m, frame.get("hints", []))
	return m


static func _exit_bands(layout: Dictionary, sites: Dictionary) -> Dictionary:
	var exits := {}
	for exit in layout.get("exits", []):
		if not exit is Dictionary or exit.get("hidden", false) or exit.get("dest") not in sites:
			continue
		var cell: Variant = exit.get("from")
		var band: int = sites[exit.dest].pos.band
		if cell is Dictionary and cell.get("layout") == layout.id and cell.has_all(["x", "y"]) \
				and band != layout.band:
			exits[Vector2i(cell.x, cell.y)] = band
	return exits


static func _read_cells(m: Dictionary, frame: Dictionary, seen: Dictionary) -> void:
	var terrain: Dictionary = frame.get("terrain_view", {})
	var water: Dictionary = frame.get("water_view", {})
	var layouts: Dictionary = terrain.get("layouts", {})
	for id in layouts:
		var layout: Dictionary = layouts[id]
		if layout.get("band") != m.band or layout.get("id") != id:
			continue
		var size := float(layout.get("cell_size", 0))
		var base := point(layout.get("origin"))
		if not is_finite(size) or size <= 0 or not base.is_finite():
			continue
		var foot := Vector2i(-1, -1)
		if m.player.get("band") == m.band:
			foot = Vector2i(((xy(m.player) - base) / size).floor())
		var exits := _exit_bands(layout, m.sites)
		var explored := {}
		var rows: Array = layout.get("rows", [])
		for y in rows.size():
			if not rows[y] is String:
				continue
			var row: String = rows[y]
			for x in row.length():
				var key := "%s:%d:%d" % [id, x, y]
				var cell := Vector2i(x, y)
				if cell != foot and seen.get(key) != true:
					continue
				var symbol := row[x]
				if symbol not in ["#", ".", "+", "~"] and symbol not in FEATURES:
					continue # Includes the unrevealed spaces in cropped rows.
				var center := base + (Vector2(cell) + Vector2.ONE * 0.5) * size
				var tile: String = symbol
				var edit: Variant = terrain.get("edits", {}).get(key)
				if symbol == "+" and edit in [".", "v"]:
					tile = edit
				var layer: Dictionary = water.get("cells", {}).get(key, {})
				var kind := "dry"
				if tile == "#" or tile == "+":
					kind = "rock" if tile == "#" else "fragile"
				elif layer.get("frozen", false):
					kind = "ice"
				elif layer.get("wet", tile == "~"):
					kind = "charged" if layer.get("charged", false) else "water"
				var note: String = terrain.get("notes", {}).get(key, FEATURES.get(tile, ""))
				if symbol == "G":
					note += {"west":" · 西流", "down":" · 下泄"}.get(water.get("gate", ""), "")
				if exits.has(cell):
					var dest: int = exits[cell]
					note += (" ↑ " if dest < m.band else " ↓ ") + BANDS[dest] + str(dest)
				m.cells[key] = {"pos":{"band":m.band, "x":center.x, "y":center.y}, "size":size,
					"kind":kind, "gap":tile != symbol, "note":note, "edges":0, "banks":0}
				explored[cell] = m.cells[key]
		# Trace the known perimeter only. An unseen neighbour's material must
		# have no effect on the silhouette, size or projection of the map.
		for cell in explored:
			for i in EDGES.size():
				var next: Dictionary = explored.get(cell + EDGES[i], {})
				if next.is_empty():
					explored[cell].edges |= 1 << i
				elif next.kind != explored[cell].kind or next.gap != explored[cell].gap:
					explored[cell].banks |= 1 << i


static func cell_at(m: Dictionary, p: Vector2) -> String:
	for key in m.cells:
		var cell: Dictionary = m.cells[key]
		var size := Vector2.ONE * float(cell.size)
		if Rect2(xy(cell.pos) - size * 0.5, size).has_point(p):
			return key
	return ""


static func _read_marks(m: Dictionary, marks: Variant) -> void:
	if marks is Dictionary:
		marks = marks.values()
	if not marks is Array:
		return
	for mark in marks:
		if not mark is Dictionary or mark.get("hidden", false):
			continue
		var pos := position(mark.get("pos"))
		if pos.get("band") != m.band:
			continue
		var known := not cell_at(m, xy(pos)).is_empty()
		for site in m.sites.values():
			if pos == site.pos:
				known = true
				break
		if known:
			m.marks.append({"pos":pos, "label":str(mark.get("label", "手绘标记"))})


static func _read_hints(m: Dictionary, hints: Array) -> void:
	# Only public prose crosses this boundary. An inherited clue may name an
	# unvisited area; it supplies neither a selectable landmark nor a pin.
	var coords := RegEx.create_from_string("(?i)\\d+\\s*[,，:：]\\s*-?\\d+|[xy]\\s*[=:：]\\s*-?\\d|x\\s*-?\\d+\\s*y\\s*-?\\d")
	for hint in hints:
		if not hint is Dictionary or hint.get("kind") not in HINTS or hint.get("hidden", false):
			continue
		if not hint.get("text") is String:
			continue
		var text := str(hint.text).strip_edges().replace("\n", " ")
		if text.is_empty() or FEATURES.S in text or "埋点" in text or coords.search(text) != null:
			continue
		m.hints.append({"title":HINTS[hint.kind], "text":text})
