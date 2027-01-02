extends RefCounted

const C = preload("res://tests/growth_acceptance/g1_cases.gd")
const Q = preload("res://tests/growth_acceptance/g1_checks.gd")
const NUMBERS := {"high": "G1.1-04", "low": "G1.1-05", "deep": "G1.1-06"}
const RADIUS := 12.0

var session
var game
var issue := ""
var arrivals := []
var drilled := []
var footfalls := []


func _fail(reason: String) -> bool:
	if issue.is_empty():
		issue = reason
	return false


func _center(cell: Dictionary) -> Dictionary:
	var layout: Dictionary = session.state.world.layouts[cell.layout]
	return {"band": layout.band,
		"x": layout.origin[0] + (cell.x + 0.5) * layout.cell_size,
		"y": layout.origin[1] + (cell.y + 0.5) * layout.cell_size}


func _point(pos: Dictionary) -> Vector2:
	return Vector2(pos.x, pos.y)


func _observe(reply: Dictionary, action: String) -> bool:
	if not reply.ok:
		return _fail("%s: %s at %s" % [action, reply.code, session.state.nav.pos])
	for event in reply.events:
		if event.type == "nav.arrived":
			arrivals.append(event)
	return true


# Use the 60 Hz entry even on the way around the nest: plain A8.move by itself
# would skip automatic encounter checks. Stop immediately on contact in the
# dedicated battle setup, so its first snapshot is the true encounter opening.
func _walk_to(pos: Dictionary, seek_nest := false) -> bool:
	var speed: float = session.state.actor.compute_stats().move_speed / 60.0
	if speed <= 0 or session.state.nav.pos.band != pos.band:
		return _fail("wrong band or speed: " + str(pos))
	for _tick in 240:
		var before := _point(session.state.nav.pos)
		var delta := _point(pos) - before
		if delta.length() < 0.05:
			footfalls.append([pos.band, pos.x, pos.y])
			return true
		var result: Dictionary = session.step((delta / speed).limit_length(1.0))
		if not _observe(result, "step"):
			return false
		if session.state.combat.status == "active":
			return seek_nest or _fail("unexpected fight at " + str(session.state.nav.pos))
		if _point(session.state.nav.pos) == before:
			return _fail("blocked at %s toward %s" % [session.state.nav.pos, pos])
	return _fail("did not reach next grid center: " + str(pos))


func _dig(p: Vector2i) -> bool:
	# Use an actual field click on the high wall. The low wall exercises
	# command-id replay separately, where the command and events are visible.
	if p.y == 3:
		game.growth._present_field(game)
		var point: Vector2 = game.growth.field.world_to_screen(_center(C.cell(p)))
		if not point.is_finite():
			return _fail("no projection for " + str(p))
		var foot: Dictionary = session.state.nav.pos.duplicate()
		for event in C.mouse_pair(point, MOUSE_BUTTON_LEFT):
			game._input(event)
		if session.state.nav.pos != foot:
			return _fail("dig click moved the player at " + str(p))
		var key := "ferry4:%d:%d" % [p.x, p.y]
		if session.state.terrain.edits.get(key) != ".":
			return _fail("click %s did not excavate %s" % [point, key])
		drilled.append([p.x, p.y])
		return true
	var command := "q:%s:%d:%d" % [session.state.meta.character_id, p.x, p.y]
	var args := {"tool": "basic", "cells": [C.cell(p)]}
	var result: Dictionary = session.dispatch("A2", "dig", args, command)
	if not _observe(result, command):
		return false
	var terrain: Dictionary = session.state.terrain
	var revision: int = terrain.revision
	var retry: Dictionary = session.dispatch("A2", "dig", args, command)
	if not retry.events.is_empty() or not retry.patch.is_empty() or revision != session.state.terrain.revision:
		return _fail("replayed dig changed state: " + command)
	if not result.events.any(func(e): return e.type == "terrain.changed" and C.cell(p) in e.payload.cells):
		return _fail("missing changed cell: " + command)
	drilled.append([p.x, p.y])
	return true


func _turns(turns: Array, seek_nest := false) -> bool:
	var p: Vector2i = turns[0]
	if _point(session.state.nav.pos).distance_to(_point(_center(C.cell(p)))) >= 0.05:
		return _fail("wrong start for turns: " + str(session.state.nav.pos))
	for i in range(1, turns.size()):
		var d: Vector2i = (turns[i] - p).sign()
		if d not in Q.NEIGHBORS:
			return _fail("non-axis turn")
		while p != turns[i]:
			p += d
			if C.ROWS[p.y][p.x] == "+" and not _dig(p):
				return false
			if not _walk_to(_center(C.cell(p)), seek_nest):
				return false
			if p == C.G:
				var foot: Dictionary = session.state.nav.pos.duplicate()
				for event in C.key_pair(KEY_F):
					game._input(event)
				if session.state.water.gate != "down" or session.state.nav.pos != foot:
					return _fail("F did not change the gate in place at G")
			if seek_nest and session.state.combat.status == "active":
				return true
	return true


# The surface and deep river have no fixed grid in the design. Use the
# candidate's path only to steer; check the actual destination and event trace
# against the independent D3/D4/D5/E5/E4/E3 itineraries.
func _road(pos: Dictionary) -> bool:
	var args := {"from": session.state.nav.pos, "to": pos, "radius": RADIUS}
	var route: Dictionary = session.dispatch("A2", "path", args)
	if not route.ok or route.value.get("cells", []).is_empty():
		return _fail("road to %s: %s" % [pos, route.code])
	for cell in route.value.cells:
		if not _walk_to(_center(cell)):
			return false
	return _point(session.state.nav.pos).distance_to(_point(pos)) < 0.05 or _fail("wrong road endpoint")


func _cross(from: String, to: String) -> bool:
	for layout in session.state.world.layouts.values():
		if layout.band != session.state.nav.pos.band:
			continue
		for door in layout.exits:
			if door.dest != to or door.get("from_site", from) != from:
				continue
			if layout.band != 4 and not _road(_center(door.from)):
				return false
			if session.state.nav.site != from:
				return _fail("wrong side of exit " + door.id)
			var result: Dictionary = session.dispatch("A8", "cross", {"exit_id": door.id})
			if not _observe(result, "cross " + door.id):
				return false
			var nav: Dictionary = session.state.nav
			if nav.site != to or nav.pos.band != int(to[1]) or nav.pos != _center(door.to):
				return _fail("wrong landing: " + str(nav))
			return true
	return _fail("missing exit " + from + "->" + to)


func _connected(first: Vector2i, last: Vector2i, expected: bool) -> bool:
	var route: Dictionary = session.dispatch("A2", "path",
		{"from": _center(C.cell(first)), "to": _center(C.cell(last)), "radius": RADIUS})
	if expected:
		return route.ok and not route.value.get("cells", []).is_empty()
	return route.code == "blocked" and route.value.get("cells", []).is_empty()


func enter_nest(q) -> bool:
	session = q.session
	game = q.game
	# Come from the east; the upper wall directly north of M is solid.
	if not _cross("D3", "D4") or not _turns([C.W, Vector2i(5, 4), Vector2i(18, 4),
			Vector2i(18, 8), C.M], true):
		return false
	return session.state.combat.status == "active" or _fail("no encounter at M")


func _journey(route: String) -> bool:
	if not _cross("D3", "D4"):
		return false
	if not _connected(C.W, C.A, false) or not _connected(C.A, C.S, false):
		return _fail("initial W-A or A-S isolation")
	if route == "deep":
		if not _turns(C.DOWN) or not _cross("D4", "D5") or not _cross("E5", "E4") or not _turns(C.UP):
			return false
	elif not _turns(C.HIGH if route == "high" else C.LOW):
		return false
	if not _connected(C.W, C.A, route != "deep") or not _connected(C.A, C.S, false):
		return _fail("wrong connectivity after opening")
	if not _cross("E4", "E3") or not _road(session.state.world.sites.D3.pos):
		return false
	var s: Dictionary = session.state
	var expected := 0 if route == "deep" else 7
	if s.nav.site != "D3" or s.combat.status == "active" or s.journal.nest_attempts != 0 \
			or drilled.size() != expected or s.terrain.edits.size() != expected:
		return _fail("homecoming, nest or edit count")
	issue = Q.trip_error(arrivals, C.DEEP if route == "deep" else C.DIRECT)
	return issue.is_empty()


func run(q, route: String) -> void:
	session = q.session
	game = q.game
	var id := "q-" + route
	var created: Dictionary = session.create(id, 0, q.TEMPLATE.duplicate())
	if not created.ok:
		q.record(NUMBERS[route], "X/A5", false, {"slot": id, "create": created.code})
		return
	issue = Q.slice_error(session.state.world, 0)
	var complete := issue.is_empty() and _journey(route)
	q.record(NUMBERS[route] + "/steps", "A1/A2/A8/X", complete, {"slot": id, "seed": 0,
		"issue": issue, "arrivals": arrivals, "opened": drilled, "footfalls": footfalls,
		"map_enabled": session.map_enabled, "fast_events": arrivals.filter(func(e): return e.payload.via == "fast").size(),
		"tick": session.state.meta.tick, "nest_attempts": session.state.journal.nest_attempts})
	if not complete:
		q.unavailable("G1.1-07/" + route, "A5/X", "trip incomplete")
		return
	var mark: Dictionary = session.dispatch("A8", "mark", {"pos": session.state.nav.pos, "label": id})
	var before: Dictionary = q.snapshot()
	var revision: int = session.revision
	q.key(KEY_F5)
	if not mark.ok or before.water.gate != "down" or session.revision <= revision:
		q.record("G1.1-07/" + route, "A3/A5/A8/X", false, {"mark": mark.code, "gate": before.water.gate})
		return
	session = null
	game = null
	if not await q.mount(route, false):
		q.unavailable("G1.1-07/" + route, "X", "reopening scene failed")
		return
	session = q.session
	game = q.game
	var listed: bool = game.growth.characters.any(func(entry): return entry.character_id == id)
	if listed:
		game._act("growth_resume:" + id)
	var resumed: bool = listed and game.growth.focus == "field" and not session.state.is_empty()
	var changed: Array = q.differences(before) if resumed else ["resume rejected"]
	var intact: bool = resumed and changed.is_empty() and _connected(C.W, C.A, route != "deep") \
		and _connected(C.A, C.S, false)
	q.record("G1.1-07/" + route, "A2/A3/A5/A8/X", intact, {"slot": id, "listed": listed, "changed": changed})
