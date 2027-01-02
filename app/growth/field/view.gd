extends RefCounted

## A6 is a per-viewport presenter. Keep the returned model for both _draw and
## pointer input. Coordinates are local to the CanvasItem, after window stretch.
## The contract frame needs no motion data. X can supply time (seconds),
## previous_pos and alpha [0, 1] and actors[].previous_pos for fixed steps.
const Camera = preload("res://app/depth_camera.gd")
const Terrain = preload("res://app/growth/field/terrain.gd")
const Renderer = preload("res://app/growth/field/renderer.gd")
const BAND_HEIGHT := 42.0
const MAX_STEP := 96.0

var _camera: Camera
var _band := 0
var _terrain := Terrain.new()
var _renderer := Renderer.new()


static func _number(v: Variant) -> bool:
	return (v is int or v is float) and is_finite(float(v))


static func _point(v: Variant) -> Vector2:
	if v is Vector2 or v is Vector2i:
		return Vector2(v)
	if v is Array and v.size() == 2 and _number(v[0]) and _number(v[1]):
		return Vector2(v[0], v[1])
	return Vector2.INF


static func _valid(pos: Variant) -> bool:
	return pos is Dictionary and _number(pos.get("x")) and _number(pos.get("y")) \
		and _number(pos.get("band")) and pos.band >= 1 and pos.band <= 6 and pos.band == int(pos.band)


static func _pos(p: Vector2, band: int) -> Dictionary:
	return {"band": band, "x": p.x, "y": p.y}


# Only X's two samples of the same step can be blended. No per-id position
# survives a change of character, a missed tick, or a vertical crossing.
static func _sample(pos: Dictionary, previous: Variant, alpha: float) -> Vector2:
	var p := Vector2(pos.x, pos.y)
	if alpha < 1.0 and _valid(previous) and previous.band == pos.band:
		var start := Vector2(previous.x, previous.y)
		if start.distance_squared_to(p) < MAX_STEP * MAX_STEP:
			return start.lerp(p, alpha)
	return p


func world_to_screen(pos: Dictionary) -> Vector2:
	if _camera == null or not _valid(pos):
		return Vector2.INF
	return _camera.project(Vector2(pos.x, pos.y), (_band - int(pos.band)) * BAND_HEIGHT)


func screen_to_world(point: Vector2, band: int) -> Dictionary:
	if _camera == null or not point.is_finite() or band < 1 or band > 6:
		return {}
	var cam := _camera
	var h := (_band - band) * BAND_HEIGHT
	# At height h, y' = y_ground * (1 - h * perspective / slope) - h * zoom
	# relative to the origin. Remove that transform before the shared inverse.
	var rel := point - cam.origin
	var q := rel / cam.zoom
	var p: Vector2
	if cam.perspective > 0.0 and q.y * 0.20 + h >= 0.80 * cam.slope / cam.perspective:
		# scale_at caps magnification at 5x for distant off-screen points.
		p = cam.focus + Vector2(q.x * 0.20, (q.y * 0.20 + h) / cam.slope)
	else:
		rel.y = (rel.y + h * cam.zoom) / (1.0 - h * cam.perspective / cam.slope)
		p = cam.unproject(cam.origin + rel)
	return _pos(p, band)


func present(frame: Dictionary) -> Dictionary:
	var vp := _point(frame.get("viewport"))
	var nav: Variant = frame.get("nav")
	if not vp.is_finite() or vp.x <= 0 or vp.y <= 0 or not nav is Dictionary or not _valid(nav.get("pos")) \
			or not frame.get("terrain_view", {}) is Dictionary or not frame.get("water_view", {}) is Dictionary \
			or not frame.get("actors", []) is Array or not frame.get("hints", []) is Array:
		_camera = null
		return {}
	_band = int(nav.pos.band)
	var alpha := 1.0
	if _number(frame.get("alpha")) and (not frame.has("previous_pos") or
			(_valid(frame.previous_pos) and frame.previous_pos.band == _band)):
		alpha = clampf(frame.alpha, 0.0, 1.0)
	var player := _sample(nav.pos, frame.get("previous_pos"), alpha)
	# The old camera soft-clamps near an arena edge. Its framing rectangle
	# moves with the foot, independently of which chunks are loaded.
	_camera = Camera.new()
	_camera.begin_frame(vp, Rect2(player - vp, vp * 2.0), player, Vector2.ZERO, true)
	var cells := _terrain.collect(frame, _camera, _band)
	var site := str(nav.get("site", ""))
	var model := {
		"camera": _camera, "viewport": vp, "band": _band, "rise": BAND_HEIGHT, "player": player,
		"focus": frame.get("focus", "field"), "time": float(frame.get("time", Time.get_ticks_msec() * 0.001)),
		"title": str(frame.get("sites", {}).get(site, {}).get("name", "")), "hint": "",
		"room": frame.get("room", {}), "battle": frame.get("battle", {}), "arrow": {},
		"areas": [], "result": frame.get("result", {}),
		"gate": frame.get("water_view", {}).get("gate", "west"),
		"cells": cells, "objects": [], "actors": [], "bridges": [], "markers": [], "near_find": {},
		"wheel": false, "wheel_cell": "", "wheel_angle": 0.0, "tracks": false, "track_cells": [],
	}
	var cabin := false
	for cell: Dictionary in cells.values():
		if cell.bridge:
			model.bridges.append(cell)
		if cell.symbol == "S":
			cabin = true
		var door: bool = not cell.door.is_empty() and not cell.door.open
		if cell.band == _band and (door or cell.symbol in ["W", "A", "R", "v", "G", "S", "F"]
				or not cell.exit_id.is_empty()):
			# A tall chain or wheel can extend beyond the cell's projected
			# footprint. Clicking the prop still requests its original cell.
			var scale: float = _camera.scale_at(cell.center) * cell.rect.size.x / 64.0
			var p := _camera.project(cell.center)
			var height: float = 27 if door else {"A": 93, "G": 52, "W": 50}.get(cell.symbol, 0)
			var hit := Rect2(p - Vector2(23, height) * scale, Vector2(46, height) * scale)
			if door and cell.door.reason.is_empty():
				hit = Rect2(p - Vector2(32, 52) * scale, Vector2(64, 52) * scale)
				hit = hit.merge(Renderer.door_plaque(p, scale, cell.door.label))
			model.markers.append({"cell": cell, "hit": hit})
		if cell.symbol not in [".", "~"] or cell.bridge or not cell.door.is_empty():
			model.objects.append({"type": "tile", "cell": cell, "band": cell.band,
				"y": cell.center.y, "id": cell.key})
	if site == "D4" and _band == 4 and model.focus == "field":
		_bank(model, frame.get("water_view", {}))
	for hint in frame.get("hints", []):
		if hint is Dictionary and hint.get("site") == site and (cabin or hint.get("kind") in [
				"well", "petal", "dust", "bell", "gate", "water", "anchor"]):
			model.hint = str(hint.get("text", ""))
			break
	if not model.room.is_empty():
		model.hint = model.room.hint
		for area in frame.get("areas", []):
			_add_area(model, area)
		if not model.room.waypoint.is_empty():
			model.arrow = _arrow(world_to_screen(model.room.waypoint), vp)
	_add_actor(model, {"id": "player", "kind": "player"}, player, _band)
	for item in frame.get("loot", []):
		_add_loot(model, item)
	for actor in frame.get("actors", []):
		if not actor is Dictionary or not _valid(actor.get("pos")) or not actor.has("kind") \
				or str(actor.get("id", "")).is_empty():
			continue
		if actor.get("kind") == "player" or actor.id == "player":
			continue # nav owns the single player foot
		var foot := _sample(actor.pos, actor.get("previous_pos"), alpha)
		_add_actor(model, actor, foot, int(actor.pos.band))
	model.objects.sort_custom(_before)
	return model


func _add_loot(model: Dictionary, item: Dictionary) -> void:
	var pos: Dictionary = item.pos
	if pos.band != _band:
		return
	var foot := Vector2(pos.x, pos.y)
	var screen := world_to_screen(pos)
	if not Rect2(Vector2.ZERO, model.viewport).grow(64).has_point(screen) or _terrain.concealed(foot, _band):
		return
	var scale := _camera.scale_at(foot)
	var obj := {"type": "loot", "band": _band, "id": item.id, "kind": item.kind, "y": foot.y,
		"screen": screen, "scale": scale, "label": item.get("label", ""), "near": false}
	if item.has("action"):
		obj.hit = Rect2(screen - Vector2(25, 47) * scale, Vector2(50, 55) * scale)
		obj.near = preload("res://rules/growth/world/finds.gd").near(_pos(model.player, _band), pos)
		if obj.near:
			model.near_find = {"find_id": item.id, "action": item.action, "label": item.label}
	model.objects.append(obj)


func _add_area(model: Dictionary, area: Dictionary) -> void:
	var visible := {}
	var anchor := Vector2.INF
	var nearest := INF
	for key in area.cells:
		var cell: Dictionary = model.cells.get(key, {})
		if cell.is_empty() or cell.band != _band or cell.symbol in ["#", "+", " "]:
			continue
		var coord: Dictionary = cell.coord
		var edges := 0
		var offsets := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
		for i in offsets.size():
			var other: Vector2i = Vector2i(coord.x, coord.y) + offsets[i]
			if not area.cells.has("%s:%d:%d" % [coord.layout, other.x, other.y]):
				edges |= 1 << i
		visible[key] = edges
		if area.cells[key]:
			var distance: float = cell.center.distance_squared_to(model.player)
			if distance < nearest:
				nearest = distance
				anchor = _camera.project(cell.center)
	if not visible.is_empty():
		model.areas.append({"room_id": area.room_id, "mode": area.mode, "focused": area.focused,
			"cells": visible, "anchor": anchor, "label": area.label})


# Clip along the line to RM's next turn. Keep both the arrowhead and its
# shadow clear of the captions, preview buttons and bottom action bar.
static func _arrow(target: Vector2, vp: Vector2) -> Dictionary:
	var delta := target - vp * 0.5
	if not delta.is_finite() or delta.length() < 28:
		return {}
	# Both side panels can extend down to the action bar when upgrades,
	# a service and a receipt coexist. Keep the turn in the central lane.
	var margin := Vector2(minf(440, vp.x * 0.36), 136 if delta.y > 0 else 130)
	var limit := (vp * 0.5 - margin).max(Vector2.ONE)
	var ratio := maxf(1.0, maxf(absf(delta.x) / limit.x, absf(delta.y) / limit.y))
	return {"tip": vp * 0.5 + delta / ratio, "direction": delta.normalized()}


# The old west channel works even with the middle wall intact. These are
# frame-local marks, never terrain edits, actors, exits or hit targets.
static func _bank(m: Dictionary, water: Dictionary) -> void:
	if water.get("wheel", m.gate == "west") and _visible_bank_cell(m, "ferry4:25:10", "~"):
		m.wheel = true
		m.wheel_cell = "ferry4:25:10"
		m.wheel_angle = fposmod(m.time * 1.3, TAU)
	if water.get("tracks", m.gate == "down"):
		for x in range(18, 22):
			var key := "ferry4:%d:10" % x
			if _visible_bank_cell(m, key, ".") and not m.cells[key].wet:
				m.track_cells.append(key)
		m.tracks = not m.track_cells.is_empty()


static func _visible_bank_cell(m: Dictionary, key: String, symbol: String) -> bool:
	var cell: Dictionary = m.cells.get(key, {})
	if cell.is_empty() or cell.band != 4 or cell.symbol != symbol or cell.bridge or not cell.exit_id.is_empty():
		return false
	var cam: Camera = m.camera
	if not cam.is_screen_in_viewport(cam.project(cell.center)):
		return false
	# Cull only this decoration, using the already-presented wall silhouettes.
	# A segment overlaps a rectangular tile if their x/y extents overlap and
	# the tile reaches the line along the segment's perpendicular axis.
	var delta: Vector2 = cell.center - m.player
	var span := Rect2(m.player, delta).abs()
	var normal := delta.orthogonal()
	for obj in m.objects:
		if obj.type != "tile" or obj.band != 4 or obj.cell.symbol not in ["#", "+", " "]:
			continue
		var wall: Rect2 = obj.cell.rect
		if span.intersects(wall, true) and absf(normal.dot(wall.get_center() - m.player)) <= normal.abs().dot(wall.size) * 0.5:
			return false
	return true


static func _before(a: Dictionary, b: Dictionary) -> bool:
	if a.band != b.band:
		return a.band > b.band
	# Planks are the floor of the upper layer, including its northern half.
	var deck_a: bool = a.type == "tile" and a.cell.bridge
	var deck_b: bool = b.type == "tile" and b.cell.bridge
	if deck_a != deck_b:
		return deck_a
	if a.y != b.y:
		return a.y < b.y
	if a.type != b.type:
		return a.type == "tile" or (a.type == "loot" and b.type == "actor")
	return a.id < b.id


func _add_actor(model: Dictionary, actor: Dictionary, foot: Vector2, band: int) -> void:
	var local := band == _band
	if not local:
		var through_bridge := false
		for deck in model.bridges:
			if band in [deck.band, deck.band + 1] and deck.rect.has_point(foot):
				through_bridge = true
				break
		if not through_bridge:
			return
	var pos := _pos(foot, band)
	var screen := world_to_screen(pos)
	if not Rect2(Vector2.ZERO, _camera.viewport_size).grow(112).has_point(screen):
		return
	if actor.kind != "player" and _terrain.concealed(foot, band):
		return
	var scale := _camera.scale_at(foot)
	var item := {"type": "actor", "kind": str(actor.kind), "id": str(actor.id),
		"pos": pos, "band": band, "y": foot.y, "screen": screen, "scale": scale,
		"local": local, "hit": Rect2(screen - Vector2(19, 42) * scale, Vector2(38, 49) * scale)}
	if item.kind == "enemy":
		item.icon = actor.get("icon", "")
		item.name = actor.get("name", "")
		item.health = actor.get("health", 1.0)
		item.spawning = actor.get("spawning", false)
		item.boss = actor.get("boss", false)
		item.elite = actor.get("elite", false)
		if item.boss:
			item.hit = Rect2(screen - Vector2(36, 78) * scale, Vector2(72, 86) * scale)
	elif item.kind == "projectile":
		item.hostile = actor.get("hostile", false)
		item.target = world_to_screen(actor.get("target", {})) if item.hostile and local else Vector2.INF
	model.actors.append(item)
	model.objects.append(item)


func draw(canvas: CanvasItem, model: Dictionary, hero := {}) -> void:
	if canvas != null and _camera != null and model.get("camera") == _camera:
		_renderer.draw(canvas, model, hero)


## X resolves reachability, trace, damage and state changes. Do not re-use a
## pointer event captured on the other side of an atlas/modal or frame change.
func intent(input: Dictionary, model: Dictionary) -> Dictionary:
	if _camera == null or model.get("camera") != _camera or model.get("focus") != "field" \
			or input.get("focus", "field") != "field" or input.get("handled", false) \
			or not input.get("pressed", true) or input.get("canceled", false) or input.get("echo", false) \
			or input.get("double_click", false) or input.get("double_tap", false) \
			or input.get("device") == InputEvent.DEVICE_ID_EMULATION:
		return {}
	var kind: String = str(input.get("kind", ""))
	var point := _point(input.get("point", input.get("position")))
	if kind not in ["click", "tap", "mouse", "touch", "aim", "interact"] \
			or not _camera.is_screen_in_viewport(point) or input.get("index", 0) != 0 \
			or input.get("button_index", MOUSE_BUTTON_LEFT) != MOUSE_BUTTON_LEFT:
		return {}
	var pos := screen_to_world(point, _band)
	var ground := Vector2(pos.x, pos.y)
	var other_layer := false
	# The closest eligible sprite in draw order wins, even when a ghost on
	# the other plane projects to precisely the same pixel.
	for i in range(model.objects.size() - 1, -1, -1):
		var obj: Dictionary = model.objects[i]
		if obj.type != "actor" or obj.kind in ["player", "projectile"] or not obj.hit.has_point(point):
			continue
		if not obj.local:
			other_layer = true
		elif kind != "interact":
			return {"target": "X", "op": "aim", "args": {"pos": obj.pos.duplicate(), "actor_id": obj.id}}
	if kind != "aim":
		for obj in model.objects:
			if obj.type == "loot" and obj.has("hit") and obj.hit.has_point(point):
				return {"target": "X", "op": "interact", "args": {"find_id": obj.id,
					"character_id": model.room.character_id, "revision": model.room.revision}}
		for marker in model.markers:
			var cell: Dictionary = marker.cell
			if not cell.rect.has_point(ground) and not marker.hit.has_point(point):
				continue
			if not cell.door.is_empty():
				var gate := {"gate_id": cell.door.gate_id, "revision": model.room.revision,
					"character_id": model.room.character_id}
				if not cell.door.reason.is_empty():
					gate.reason = cell.door.reason
				return {"target": "X", "op": "interact", "args": gate}
			var args := {"cell": cell.coord.duplicate(), "pos": _pos(cell.center, _band)}
			if not cell.exit_id.is_empty():
				args.exit_id = cell.exit_id
			return {"target": "X", "op": "interact", "args": args}
	if other_layer or kind == "interact":
		return {}
	return {"target": "X", "op": "aim", "args": {"pos": pos}}
