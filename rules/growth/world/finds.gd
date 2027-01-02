extends RefCounted

const Grid = preload("res://rules/growth/travel/grid.gd")

# These pockets are off the main paths, on the permanent banks. They are
# available even before the traveler picks a route, with the atlas disabled.
const BANKS := [
	["surface3", 2, 1, "山道行囊", "pack"],
	["surface3", 57, 1, "商队遗箱", "chest"],
	["ferry4", 14, 1, "石隙元矿", "mine"],
	["ferry4", 58, 5, "渡口遗箱", "chest"],
	["river5", 2, 5, "浅滩行囊", "pack"],
	["river5", 55, 11, "沉船遗箱", "chest"],
]
const ACTIONS := {"pack": "搜寻", "mine": "采矿", "chest": "开匣", "spring": "疗伤"}
const REACH := 76.0


static func build(world: Dictionary) -> Dictionary:
	var finds := {}
	for spec in BANKS:
		var cell := {"layout": spec[0], "x": spec[1], "y": spec[2]}
		var key := "field:" + Grid.cell_key(cell)
		finds[key] = _point(world, key, cell, spec[3], spec[4])
	for room in world.rooms.values():
		var key: String = room.id + ":find"
		if not room.service_cell.is_empty():
			finds[key] = _point(world, key, room.service_cell, "疗伤泉", "spring", room.id)
		elif room.room_type in ["mine_room", "relic_room"] and not room.spawn_cells.is_empty():
			# Spawn candidates have already passed the floor and access checks.
			# Use a deep point without advancing the encounter's random stream.
			var cell: Dictionary = room.spawn_cells[0]
			var best := -1
			for candidate in room.spawn_cells:
				var distance := absi(candidate.x - room.inside.x) + absi(candidate.y - room.inside.y)
				if distance > best:
					best = distance
					cell = candidate
			var mine: bool = room.room_type == "mine_room"
			finds[key] = _point(world, key, cell, "元矿脉" if mine else "古仙宝匣", "mine" if mine else "chest", room.id)
	return finds


static func _point(world: Dictionary, key: String, cell: Dictionary, label: String, kind: String, room_id := "") -> Dictionary:
	return {"id": key, "room_id": room_id, "label": label, "kind": kind, "action": ACTIONS[kind],
		"pos": Grid.center(world, cell)}


static func visible(state: Dictionary, point: Dictionary) -> bool:
	if point.pos.band != state.nav.pos.band or state.journal.picked_sources.has(point.id):
		return false
	if state.combat.status == "active":
		return point.room_id == state.rooms.picked
	return point.room_id.is_empty() or point.room_id in state.rooms.trail


static func near(pos: Dictionary, target: Dictionary, radius := REACH) -> bool:
	return pos.band == target.band and Vector2(pos.x, pos.y).distance_squared_to(
		Vector2(target.x, target.y)) <= radius * radius
