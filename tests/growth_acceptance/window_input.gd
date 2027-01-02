extends "res://tests/growth_acceptance/routes.gd"

# Observe every port call. Each negative case changes one input view in
# isolation; the actual A4 and A8 decide whether to reject the operation.
class Trace:
	var real
	var block := ""
	var logbook: Array

	func _init(port, log: Array, fail: String) -> void:
		real = port
		logbook = log
		block = fail

	func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
		var row := {"op": op, "args": args.duplicate()}
		row.args.erase("services")
		logbook.append(row)
		var observed := state
		if op == block:
			observed = state.duplicate()
			if op == "finish":
				observed.journal = {"hp": 0.0}
				row.condition = "dead before retreat"
			else:
				observed.world = state.world.duplicate()
				observed.world.camps = state.world.camps.duplicate()
				observed.world.camps.erase("E3")
				row.condition = "E3 removed from camps"
		var reply: Dictionary = real.resolve(op, observed, args)
		row.code = reply.code
		row.events = reply.events
		return reply


var ui
var size := ""
var captures := []
var bad_images := []
var bad_bounds := []


func _image(name: String) -> void:
	game.queue_redraw()
	await driver.tree.process_frame
	await RenderingServer.frame_post_draw
	if name == "entry":
		print("Q_STARTUP ", JSON.stringify({"unix_us": int(Time.get_unix_time_from_system() * 1000000),
			"process_start_us": int(OS.get_environment("GUWORLD_Q_START"))}))
	var image: Image = driver.tree.root.get_texture().get_image()
	if image == null or image.is_empty() or image.get_size() != driver.tree.root.size \
			or image.save_png(driver.prefix + "images/" + name + ".png") != OK:
		bad_images.append(name)
	else:
		captures.append(name)


func _bounds() -> void:
	var screen := Rect2(Vector2.ZERO, game.vp_size()).grow(0.01)
	for r in ui.atlas_model.hits + ui.atlas_model.texts:
		if not screen.encloses(r.rect):
			bad_bounds.append([r.get("action", r.get("text")), r.rect])


func _hit(action: String) -> Vector2:
	for hit in ui.atlas_model.get("hits", []):
		if hit.action == action and hit.enabled:
			return hit.rect.get_center()
	return Vector2.INF


func _click(p: Vector2, button := MOUSE_BUTTON_LEFT, emulated := false, double := false) -> void:
	for ev in C.mouse_pair(p, button):
		ev.double_click = double
		if emulated:
			ev.device = InputEvent.DEVICE_ID_EMULATION
		game._input(ev)


func _touch(p: Vector2) -> void:
	for ev in C.touch_pair(p):
		game._input(ev)
	_click(p, MOUSE_BUTTON_LEFT, true)


func _button(action: String, touch := false) -> bool:
	var p := _hit(action)
	if not p.is_finite():
		return false
	if touch:
		_touch(p)
	else:
		_click(p)
	return true


func _watch(history: Array, op := "") -> void:
	for code in ["A4", "A8"]:
		session.ports.modules[code] = Trace.new(session.ports.modules[code], history, op)


func _restore() -> void:
	for code in ["A4", "A8"]:
		session.ports.modules[code] = session.ports.modules[code].real


# Check the X → A7 boundary as well as the displayed model. The view's own
# filtering could otherwise hide an unvisited passage supplied by X.
func _atlas_leaks(frame: Dictionary, nav: Dictionary) -> Array:
	var leaks := []
	var water: Dictionary = frame.water_view
	for key in ["flow", "route", "pressure", "wheel", "tracks", "reservoirs", "lift_ready"]:
		if water.has(key):
			leaks.append("water." + key)
	if not nav.seen.has("ferry4:44:8") and not water.get("gate", "").is_empty():
		leaks.append("unseen gate")
	for key in water.cells:
		if not nav.seen.has(key) or not key.contains(":"):
			leaks.append("water:" + key)
	for id in frame.sites:
		if id not in C.CAMPS and id != nav.site and not nav.seen.has(id):
			leaks.append("site:" + id)
	for link in frame.links:
		if not nav.seen.has(link.id) or not nav.seen.has(link.a) or not nav.seen.has(link.b):
			leaks.append("link:" + link.id)
	for layout in frame.terrain_view.layouts.values():
		for y in layout.rows.size():
			var row: String = layout.rows[y]
			for x in row.length():
				var key := "%s:%d:%d" % [layout.id, x, y]
				if row[x] != " " and not nav.seen.has(key):
					leaks.append("terrain:" + key)
	for change in [frame.terrain_view.edits, frame.terrain_view.bridges]:
		for key in change:
			if not nav.seen.has(key):
				leaks.append("edit:" + key)
	if not frame.actors.is_empty() or not water.warnings.is_empty():
		leaks.append("actors or warnings")
	return leaks


func _privacy(after: bool) -> void:
	var before: Dictionary = driver.snapshot()
	driver.key(KEY_TAB)
	var atlas: Dictionary = ui.atlas_model
	var frame: Dictionary = ui.Frame.build(session.state, game.vp_size(), "atlas")
	var exposed := _atlas_leaks(frame, before.nav)
	_bounds()
	var leaks := []
	var breach := []
	for k in atlas.cells:
		if not before.nav.seen.has(k):
			leaks.append(k)
		if atlas.cells[k].gap:
			breach.append(k)
	for secret in ["ferry4:57:12", "ferry4:55:4", "ferry4:15:8"]:
		if atlas.cells.has(secret) and not before.nav.seen.has(secret):
			leaks.append(secret)
	var info := {"sites": atlas.sites.keys(), "routes": atlas.routes, "camps": atlas.camps,
		"unknown": leaks, "breach": breach, "cells": atlas.cells.size(), "hints": atlas.hints,
		"well": atlas.cells.get("ferry4:5:3"), "gate": atlas.cells.get("ferry4:44:8"),
		"frame_leaks": exposed, "known_water": frame.water_view.cells.size(), "water_fields": frame.water_view.keys()}
	var ok: bool = ui.focus == "atlas" and atlas.band == before.nav.pos.band and leaks.is_empty() \
		and atlas.camps.size() == 3 and C.CAMPS.all(func(id): return id in atlas.camps) \
		and not atlas.hints.is_empty() and "3" in atlas.cells.get("ferry4:5:3", {}).get("note", "")
	if after:
		for x in range(27, 34):
			ok = ok and ("ferry4:%d:10" % x) in breach
		ok = ok and "下泄" in atlas.cells.get("ferry4:44:8", {}).get("note", "")
	else:
		ok = ok and breach.is_empty() and atlas.routes.size() < 6 and not atlas.cells.has("ferry4:44:8")
	var label := "visited" if after else "initial"
	await _image("map-" + label)
	driver.key(KEY_MINUS)
	_bounds()
	info.section = ui.atlas_model.section
	await _image("section-" + label)
	driver.key(KEY_4)
	info.layer = ui.atlas_model.band
	var layer: bool = not ui.atlas_model.section and info.layer == 4
	driver.key(KEY_TAB)
	info.changed = driver.differences(before)
	driver.record("G1.4-02/" + label, "A6/A7/X", ok and info.section and layer and ui.focus == "field" \
		and info.changed.is_empty() and exposed.is_empty(), info)


func _marking(seed_value: int) -> void:
	var outputs := []
	for device in ["keyboard", "mouse", "touch"]:
		var name := "mark-%d-%s" % [seed_value, device]
		if not session.create(name, seed_value, driver.TEMPLATE).ok:
			driver.unavailable("G1.4-03", "Q", name)
			return
		ui._present_field(game)
		var before: Dictionary = driver.snapshot()
		var rev: int = session.revision
		driver.key(KEY_TAB)
		var cleared: bool = ui.atlas_model.selection.is_empty() and ui.atlas_model.preview.is_empty()
		driver.key(KEY_EQUAL)
		var zoomed: bool = ui.atlas_model.zoom > 1
		driver.key(KEY_HOME)
		_bounds()
		if device == "keyboard":
			driver.key(KEY_Q) # wrap from D3 to E3
		else:
			_button("site:E3", device == "touch")
		_bounds()
		var selected: Dictionary = ui.atlas_model.selection
		var read_only: bool = driver.differences(before).is_empty() and session.revision == rev
		var calls := []
		_watch(calls)
		if device == "keyboard":
			driver.key(KEY_M)
		else:
			_button("mark", device == "touch")
		_restore()
		await _image(name)
		driver.key(KEY_ESCAPE)
		var marks: Array = session.state.nav.marks
		var valid: bool = selected.get("site") == "E3" and marks.size() == 1 and calls.size() == 1 \
			and calls[0].op == "mark" and calls[0].code == "ok" and marks[0].pos == session.state.world.sites.E3.pos \
			and marks[0].label == selected.label and ui.focus == "field" and cleared and read_only and zoomed
		outputs.append(marks)
		driver.record("G1.4-03/" + name, "A7/A8/X", valid and outputs[0] == marks,
			{"calls": calls, "marks": marks, "cleared": cleared, "no_write": read_only, "zoom": zoomed})


func _invalid_touches() -> void:
	driver.key(KEY_TAB)
	_button("site:E3", true)
	var before: Dictionary = driver.snapshot()
	var left := _hit("mark")
	if not left.is_finite():
		driver.unavailable("G1.4-07", "Q", "mark not visible")
		driver.key(KEY_TAB)
		return
	var calls := []
	_watch(calls)
	var fingers := C.touch_pair(left)
	var second := C.touch_pair(left, 1)
	game._input(fingers[0])
	game._input(second[0])
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = left + Vector2(40, 0)
	game._input(drag)
	game._input(second[1])
	game._input(fingers[1])
	_click(left, MOUSE_BUTTON_LEFT, true)
	fingers = C.touch_pair(left)
	game._input(fingers[0])
	fingers[1].canceled = true
	game._input(fingers[1])
	_touch(Vector2(1, 1))
	_restore()
	driver.key(KEY_TAB)
	var changed: Array = driver.differences(before)
	driver.record("G1.4-07/drag", "A7/A8/X", calls.is_empty() and changed.is_empty() and ui.focus == "field" \
		and ui._aim.is_empty() and not ui._held, {"start": left, "drag": drag.position, "calls": calls, "changed": changed})


func _preview(touch := false) -> bool:
	driver.key(KEY_TAB)
	if not _button("site:E3", touch) or not _button("preview_fast", touch):
		return false
	_bounds()
	var shown: Dictionary = ui.atlas_model.preview
	var asked: Dictionary = ui.preview.get("value", {})
	return ui.preview.get("ok", false) and shown.get("requires_confirmation") == true \
		and asked.get("site") == "E3" and shown.get("site") == "E3" and asked.get("requires_confirmation") == true \
		and not shown.get("losses", []).is_empty() and shown.losses == asked.get("losses")


func _cancellation() -> void:
	for mode in ["keyboard", "right", "touch"]:
		var before: Dictionary = driver.snapshot()
		var ok := _preview(mode == "touch")
		var preview: Dictionary = ui.atlas_model.get("preview", {}).duplicate(true)
		await _image("cancel-" + mode)
		var seq := [ui.focus, not ui.preview.is_empty()]
		for action in ["cancel", "close"]:
			if mode == "keyboard":
				driver.key(KEY_ESCAPE)
			elif mode == "right":
				_click(Vector2(600, 300), MOUSE_BUTTON_RIGHT)
			else:
				ok = _button(action, true) and ok
			seq.append_array([ui.focus, not ui.preview.is_empty()])
		var diff: Array = driver.differences(before)
		driver.record("G1.4-04/" + mode, "A4/A6/A7/A8/X", ok and diff.is_empty() and not ui._held and ui._aim.is_empty() \
			and seq == ["atlas", true, "atlas", false, "field", false] and ui.book == null,
			{"focus_and_modal": seq, "preview": preview, "changed": diff})
		if ui.focus != "field":
			return


func _confirmation() -> void:
	for op in ["preview_fast", "finish", "fast", ""]:
		var before: Dictionary = driver.snapshot()
		if ui.focus != "field" or not _preview():
			driver.unavailable("G1.4-05", "Q", "failed to preview " + op)
			return
		var center := _hit("confirm")
		if not center.is_finite():
			driver.unavailable("G1.4-05", "Q", "missing confirmation")
			return
		var logbook := []
		_watch(logbook, op)
		if op.is_empty():
			_touch(center)
			_click(center, MOUSE_BUTTON_LEFT, false, true)
		else:
			_click(center)
		_restore()
		var calls := logbook.map(func(row): return row.op)
		var delta: Array = driver.differences(before)
		var valid: bool
		var s: Dictionary = session.state
		if not op.is_empty():
			var expected := ["preview_fast", "finish", "fast"]
			var reason := "unmet" if op == "finish" else "blocked"
			valid = delta.is_empty() and ui.focus == "atlas" and calls == expected.slice(0, expected.find(op) + 1) \
				and logbook.back().code == reason and logbook.back().events.is_empty()
			driver.key(KEY_TAB)
		else:
			valid = calls == ["preview_fast", "finish", "fast"] and ui.focus == "field" \
				and logbook[1].events.size() == 1 and logbook[1].events[0].type == "encounter.finished" \
				and logbook[1].events[0].payload.outcome == "retreat" and logbook[2].events.size() == 1 \
				and logbook[2].events[0].type == "nav.arrived" and logbook[2].events[0].payload.via == "fast" \
				and s.nav.site == "E3" and s.combat.status == "retreat" and s.actor.snapshot() == before.actor \
				and not ui._held and ui._aim.is_empty() and s.journal.serial == before.journal.serial + 1
		driver.record("G1.4-05/" + (op if op else "confirm"), "A4/A7/A8/X", valid,
			{"input_changed_at": op, "trace": logbook, "changed": delta, "site": s.nav.site, "focus": ui.focus})
