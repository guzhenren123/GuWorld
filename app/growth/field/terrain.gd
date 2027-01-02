extends RefCounted

## Visible cells only. Retain private, immutable drawing records; edits and
## water can change in place, independently and even at the same revision.
const Camera = preload("res://app/depth_camera.gd")
const NO_DOOR := {}
var _cache := {}
var _cover := {}


static func _key(cell: Dictionary) -> String:
	return "%s:%d:%d" % [cell.layout, cell.x, cell.y]


static func _seen(seen: Variant, key: String) -> bool:
	if seen is Dictionary:
		return bool(seen.get(key, false))
	return seen is Array and key in seen


func concealed(foot: Vector2, band: int) -> bool:
	for rect in _cover.get(band, []):
		if rect.has_point(foot):
			return true
	return false


# The original S pocket is bounded by rock and its brittle front. Keep the
# whole pocket under the rock cap, including actors and water, until explored.
# Inspect the authored rows, never a path, a combat trace or a mutable edit.
func _cabin_cover(layout: Dictionary, origin: Vector2, size: float, seen: Variant, player: Vector2) -> void:
	var rows: Array = layout.rows
	for y in rows.size():
		var x: int = rows[y].find("S")
		if x < 0:
			continue
		var key := "%s:%d:%d" % [layout.id, x, y]
		if _seen(seen, key):
			continue
		var left := x
		var right := x + 1
		while left > 0 and rows[y][left - 1] == ".":
			left -= 1
		while right < rows[y].length() and rows[y][right] == ".":
			right += 1
		var top := y
		var bottom := y + 1
		var floor_row := ".".repeat(right - left)
		while top > 0 and rows[top - 1].substr(left, right - left) == floor_row:
			top -= 1
		while bottom < rows.size() and rows[bottom].substr(left, right - left) == floor_row:
			bottom += 1
		var room := Rect2(origin + Vector2(left, top) * size, Vector2(right - left, bottom - top) * size)
		if not room.has_point(player):
			if not _cover.has(layout.band):
				_cover[layout.band] = []
			_cover[layout.band].append(room)


static func _warnings(water: Dictionary) -> Dictionary:
	var warnings: Variant = water.get("warnings", [])
	if warnings is Dictionary:
		return warnings
	var result := {}
	for warning in warnings:
		if warning is Dictionary:
			var notice: Dictionary = warning.get("payload", warning)
			var kind: String = notice.get("kind", "rise")
			if notice.get("bell", false):
				result["gate"] = kind
			if notice.get("cell") is Dictionary:
				result[_key(notice.cell)] = kind
			for cell in notice.get("wet_line", notice.get("cells", [])):
				result[_key(cell) if cell is Dictionary else str(cell)] = kind
		elif warning is String and warning.contains(":"):
			result[warning] = "rise"
		else:
			result["gate"] = "rise"
	return result


func collect(frame: Dictionary, cam: Camera, band: int) -> Dictionary:
	var terrain: Dictionary = frame.get("terrain_view", {})
	var water: Dictionary = frame.get("water_view", {})
	var seen: Variant = frame.nav.get("seen", {})
	var warnings := _warnings(water)
	var window := Rect2(Vector2.ZERO, cam.viewport_size).grow(185.0)
	var area := Rect2(cam.unproject(window.position), Vector2.ZERO)
	area = area.expand(cam.unproject(Vector2(window.end.x, window.position.y)))
	area = area.expand(cam.unproject(window.end))
	var visible := {}
	_cover.clear()
	var bridges: Dictionary = terrain.get("bridges", {})
	var edits: Dictionary = terrain.get("edits", {})
	var gates: Dictionary = terrain.get("gates", {})
	var levels: Dictionary = water.get("cells", {})
	for layout in terrain.get("layouts", {}).values():
		if not layout is Dictionary or not layout.has("id") or layout.get("band") not in [band, band - 1, band + 1]:
			continue
		if layout.band != band and bridges.is_empty():
			continue
		var size := float(layout.get("cell_size", 0))
		if not is_finite(size) or size <= 0 or not layout.get("rows") is Array \
				or not layout.get("origin") is Array or layout.origin.size() != 2:
			continue
		var origin := Vector2(layout.origin[0], layout.origin[1])
		var start := Vector2i(((area.position - origin) / size).floor())
		var end := Vector2i(((area.end - origin) / size).ceil())
		if start.y >= layout.rows.size() or end.y <= 0 or end.x <= 0:
			continue
		# Even through planks a concealed room must not expose its inhabitants.
		_cabin_cover(layout, origin, size, seen, cam.focus if layout.band == band else Vector2.INF)
		if layout.band > band:
			continue
		var exits := {}
		for link in layout.get("exits", []):
			exits[_key(link.from)] = link
		for y in range(maxi(0, start.y), mini(end.y, layout.rows.size())):
			var row: String = layout.rows[y]
			for x in range(maxi(0, start.x), mini(end.x, row.length())):
				var key := "%s:%d:%d" % [layout.id, x, y]
				var material: Variant = bridges.get(key)
				var deck: bool = material in ["temporary", true]
				if layout.band != band and not deck:
					continue
				var rect := Rect2(origin + Vector2(x, y) * size, Vector2.ONE * size)
				var base := row[x]
				var symbol := str(edits.get(key, base))
				var door: Dictionary = gates.get(key, NO_DOOR)
				var exit_info: Dictionary = exits.get(key, {})
				var wet: Dictionary = levels.get(key, {})
				if not door.is_empty():
					symbol = "." if door.open else "#"
				elif concealed(rect.get_center(), layout.band):
					symbol = "#"
					deck = false
					wet = {}
					exit_info = {}
				elif material is String and material == "crust":
					symbol = "."
					wet = {}
				elif symbol == "F" and not _seen(seen, key):
					symbol = "."
				elif symbol in [".", "~"] and not exit_info.is_empty():
					# The other side of an authored portal can be unmarked land.
					if layout.band == 3:
						symbol = {"D4": "W", "E4": "A"}.get(exit_info.get("dest", ""), symbol)
					elif layout.band == 5:
						symbol = "v"
				var warn := str(warnings.get(key, warnings.get("gate", "") if symbol == "G" else ""))
				if symbol == "#":
					warn = ""
				var record := _record(key, rect, layout.band, symbol, base == "+", deck,
					str(exit_info.get("id", "")), wet, warn, door)
				if not record.has("coord"):
					record.coord = {"layout": layout.id, "x": x, "y": y}
				visible[key] = record
	_cache = visible
	return visible


func _record(key: String, rect: Rect2, band: int, symbol: String, brittle: bool,
		deck: bool, exit_id: String, water: Dictionary, warning: String, door: Dictionary) -> Dictionary:
	var wet := bool(water.get("wet", symbol == "~")) and symbol not in ["#", "+"]
	var ice := wet and bool(water.get("frozen", false))
	var live := wet and not ice and bool(water.get("charged", false))
	var depth := float(water.get("depth", 1.0 if wet else 0.0))
	var breach := brittle and symbol not in ["#", "+"]
	var old: Dictionary = _cache.get(key, {})
	if not old.is_empty() and old.rect == rect and old.band == band and old.symbol == symbol \
			and old.wet == wet and old.ice == ice and old.live == live and old.depth == depth \
			and old.warning == warning and old.breach == breach and old.bridge == deck and old.exit_id == exit_id \
			and old.door == door:
		return old
	var unit := rect.size.x
	# Adjacent string keys often differ only in the low bits. Scatter the
	# brushes in world space to avoid repeating a diagonal stamp pattern.
	var seed_value := hash(Vector3i(int(rect.position.x), int(rect.position.y), band)) % 997
	return {"key": key, "symbol": symbol, "rect": rect, "band": band, "center": rect.get_center(),
		"wet": wet, "ice": ice, "live": live, "depth": depth, "warning": warning,
		"breach": breach, "bridge": deck, "exit_id": exit_id, "variant": seed_value, "door": door,
		"height": unit * (0.38 if symbol == "+" else 0.46 + (seed_value % 6) * 0.035)}
