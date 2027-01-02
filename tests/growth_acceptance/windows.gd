extends "res://tests/growth_acceptance/window_input.gd"

# A6's published round-trip bound (tests/growth_a6.gd). Physical and
# logical coordinates are kept separate; an input to _input is logical.
const EPS := 0.01
var samples := {}
var file_sizes := []
var max_world := 0.0
var max_pixel := 0.0


# Observe the actual frame passed by X. A point-blank wall can consume the
# projectile before it ever appears in the committed combat.projectiles.
class ShotLog:
	var real
	var Field
	var Adapter
	var frames := []

	func _init(port) -> void:
		real = port
		Field = real.Field
		Adapter = real.Adapter

	func resolve(op: String, state: Dictionary, args: Dictionary) -> Dictionary:
		if op == "step" and args.get("actions") is Object:
			frames.append({"command": args.command_id, "actions": args.actions.actions.duplicate(true)})
		return real.resolve(op, state, args)


func _elapsed(label: String, start: int) -> void:
	if not samples.has(label):
		samples[label] = []
	samples[label].append(Time.get_ticks_usec() - start)


func _aim(foot: Dictionary) -> bool:
	var view: Vector2 = game.vp_size()
	var ok: bool = ui.model.band == foot.band and ui.model.player == _point(foot)
	var edge_error := 0.0
	var center_error := 0.0
	for p in [view / 2.0, Vector2(2, 2), view - Vector2(2, 2), Vector2(2, view.y - 2), Vector2(view.x - 2, 2)]:
		var action: Dictionary = ui.field.intent({"kind": "aim", "point": p}, ui.model)
		if action.get("op") != "aim" or action.args.pos.band != foot.band:
			return false
		var pixel: Vector2 = ui.field.world_to_screen(action.args.pos)
		edge_error = maxf(edge_error, pixel.distance_to(p))
		if p == view / 2.0:
			center_error = _point(action.args.pos).distance_to(_point(foot))
	max_pixel = maxf(max_pixel, edge_error)
	max_world = maxf(max_world, center_error)
	return ok and center_error < EPS and edge_error < EPS


func _door(src: String, dest: String, position: Dictionary, label: String) -> bool:
	var s: Dictionary = session.state
	var old: Dictionary = s.nav.pos
	ui._present_field(game)
	var ok: bool = s.nav.site == src and _aim(old)
	# Leave a real right-click aim pending, then immediately cross via F.
	var focus_before_right: String = ui.focus
	var window_focus_before_right: bool = game.get_window().has_focus()
	var aim_before_right: Dictionary = ui._aim.duplicate(true)
	_click(game.vp_size() / 2.0, MOUSE_BUTTON_RIGHT)
	var focus_after_right: String = ui.focus
	var window_focus_after_right: bool = game.get_window().has_focus()
	var aim_after_right: Dictionary = ui._aim.duplicate(true)
	var right_aim: bool = ui._aim.get("band") == old.band
	# A focus loss invokes the real pause screen. In that state the first
	# right-click is the documented resume gesture, so it cannot also create
	# an aim. Preserve the observation and accept the resume branch; the
	# following F still tests the requested layer transition.
	var right_resume: bool = focus_before_right == "pause" and focus_after_right == "field" \
		and aim_after_right.is_empty()
	ok = ok and (right_aim or right_resume)
	var t := Time.get_ticks_usec()
	driver.key(KEY_F)
	_elapsed("well" if src + dest in ["D3D4", "D4D3"] else "other_exit", t)
	var landed: Dictionary = session.state.nav
	var cleared: bool = ui._aim.is_empty() and not ui._skill
	var focus_after_f: String = ui.focus
	var window_focus_after_f: bool = game.get_window().has_focus()
	var aim_after_f: Dictionary = ui._aim.duplicate(true)
	var aim := _aim(position)
	for i in 3:
		ui.step(game)
	var rested: Dictionary = session.state.nav
	var q: Dictionary = session.dispatch("A1", "locate", {"pos": rested.pos})
	var standable: bool = q.ok and session.dispatch("A2", "query", {"cell": q.value.cell}).value.get("walkable", false)
	var result: bool = landed.site == dest and landed.pos == position and rested.pos == position and standable
	var ev := {"seed": s.meta.seed, "before": old, "after": landed.pos, "settled": rested.pos,
		"expected": position, "standable": standable, "old_aim_cleared": cleared, "center": max_world,
		"edge_px": max_pixel, "focus_before_right": focus_before_right,
		"window_focus_before_right": window_focus_before_right, "aim_before_right": aim_before_right,
		"focus_after_right": focus_after_right, "window_focus_after_right": window_focus_after_right,
		"aim_after_right": aim_after_right, "right_aim": right_aim, "right_resume": right_resume,
		"focus_after_f": focus_after_f, "window_focus_after_f": window_focus_after_f,
		"aim_after_f": aim_after_f}
	await _image(label)
	driver.record("G1.1-02/" + label, "A1/A2/A8/X", result, ev)
	driver.record("G1.4-01/" + label, "A6/A8/X", result and ok and cleared and aim, ev)
	return result


func _exits(seed_value: int) -> void:
	var key := "s%d-" % seed_value
	if not session.create("exits-%d" % seed_value, seed_value, driver.TEMPLATE).ok:
		driver.unavailable("G1.1-02", "Q", "entry")
		return
	var sites: Dictionary = session.state.world.sites
	for dest in ["D4", "D3", "D4"]:
		var src: String = session.state.nav.site
		if not await _door(src, dest, point(5, 3) if dest == "D4" else sites.D3.pos, key + src + "-" + dest):
			return
		key += "i"
	if seed_value == 0:
		await _privacy(false)
	if not walk([[5, 4], [18, 4], [18, 10], [22, 10], [22, 13]]):
		driver.unavailable("G1.1-02", "Q", "to D5")
		return
	if not await _door("D4", "D5", sites.D5.pos, key + "dive"):
		return
	if not await _door("D5", "D4", point(22, 13), key + "dive-back"):
		return
	if not await _door("D4", "D5", sites.D5.pos, key + "dive-repeat"):
		return
	if not _road(sites.E5.pos):
		driver.unavailable("G1.1-02", "Q", issue)
		return
	if not await _door("E5", "E4", point(37, 13), key + "rise"):
		return
	if not await _door("E4", "E5", sites.E5.pos, key + "rise-back"):
		return
	if not await _door("E5", "E4", point(37, 13), key + "rise-repeat"):
		return
	if not walk([[43, 13], [43, 11], [44, 11], [44, 8], [54, 8], [54, 3]]):
		driver.unavailable("G1.1-02", "Q", "to anchor")
		return
	if not await _door("E4", "E3", sites.E3.pos, key + "anchor"):
		return
	if not await _door("E3", "E4", point(54, 3), key + "anchor-back"):
		return
	if seed_value == 0:
		await _cabin()


func _cabin() -> void:
	var ok := _connected(C.A, C.S, false) and walk([[54, 8], [44, 8]])
	driver.key(KEY_F)
	ok = ok and session.state.water.gate == "down" and walk([[48, 8], [48, 11], [50, 11]])
	await _image("cabin-closed")
	var steps := []
	for x in range(51, 56):
		var tile := C.cell(Vector2i(x, 11))
		var hit: Dictionary = session.dispatch("A2", "dig", {"cells": [tile]})
		var open := _connected(C.A, C.S, x == 55)
		ok = ok and hit.ok and open and move_to(point(x, 11))
		steps.append([x, hit.code, open, session.state.terrain.edits.size()])
	await _image("cabin-open")
	ok = ok and walk([[57, 11], [57, 12]]) and _connected(C.W, C.A, false)
	await _image("cabin-inside")
	driver.record("G1.1-08/cabin", "A1/A2/A6/A8", ok and session.state.terrain.edits.size() == 5 \
		and ui.model.cells.get("ferry4:57:12", {}).get("symbol") == "S",
		{"steps": steps, "edits": session.state.terrain.edits, "end": session.state.nav.pos})


func _bridge() -> void:
	# There is no player-built bridge on the A circuit. Exercise A6 on a
	# separate presentation frame, never add a deck or actors to the save.
	var view = ui.field.get_script().new()
	var frame := {"viewport": game.vp_size(), "focus": "field", "nav": {"pos": point(5, 4)},
		"terrain_view": {"layouts": {"ferry4": session.state.world.layouts.ferry4}, "bridges": {}},
		"water_view": {}, "actors": []}
	for y in range(0, 10):
		frame.terrain_view.bridges["ferry4:7:%d" % y] = "temporary"
	view.present(frame)
	var top := point(7, 4)
	var p: Vector2 = view.world_to_screen(top)
	var below: Dictionary = view.screen_to_world(p, 5)
	frame.actors = [{"id": "Q-under", "kind": "enemy", "pos": below}, {"id": "Q-top", "kind": "enemy", "pos": top}]
	var model: Dictionary = view.present(frame)
	var hit: Dictionary = view.intent({"kind": "aim", "point": p}, model)
	frame.actors.pop_back()
	var only: Dictionary = view.present(frame)
	var reject: Dictionary = view.intent({"kind": "aim", "point": p}, only)
	driver.record("G1.4-01/deck-fixture", "A6", model.actors.size() == 3 and hit.get("args", {}).get("actor_id") == "Q-top" \
		and only.actors.size() == 2 and reject.is_empty(), {"point": p, "upper": top, "lower": below, "action": hit,
		"lower_only": reject, "visible": model.actors.map(func(a): return a.id)})


func _ice() -> void:
	var cell := C.cell(Vector2i(43, 8))
	var k := "ferry4:43:8"
	var frozen: Dictionary = session.dispatch("A3", "freeze", {"cells": [cell], "ticks": 4})
	var t: int = session.state.meta.tick
	driver.key(KEY_ESCAPE)
	for i in 12:
		ui.step(game)
	await _image("ice-pause")
	var ok: bool = frozen.ok and ui.focus == "pause" and t == session.state.meta.tick and session.state.water.ice.get(k) == 4
	driver.key(KEY_ESCAPE)
	var frames := []
	for i in 4:
		ui.step(game)
		ui._present_field(game)
		var tile: Dictionary = ui.model.cells.get(k, {})
		frames.append([session.state.meta.tick, tile.get("ice"), tile.get("warning"), tile.get("wet")])
		if i >= 2:
			await _image("ice-" + str(i))
	ok = ok and frames[2][1] == true and frames[2][2] == "ice_melt" and frames[3][1] == false \
		and frames[3][3] == true and session.state.water.ice.is_empty() and move_to(point(43, 8))
	driver.record("G1.2-03/thaw", "A3/A6/A8/X", ok, {"tick_at_pause": t, "frames": frames, "foot": session.state.nav.pos})


# An impact from a previous input can still be playing. Only inspect slots
# used synchronously by this gesture (a stone impact can precede the bell).
func _new_bells(start: int) -> int:
	var audio = game.combat_audio
	var count := 0
	var used := posmod(audio.next_impact - start, audio.VOICES)
	for i in used:
		var player = audio.players[audio.VOICES + (start + i) % audio.VOICES]
		if player.stream == audio.streams.hit_bell and player.playing:
			count += 1
	return count


func _gate_turn(left: bool) -> void:
	var start := point(43 if left else 45, 8)
	var side := "west" if left else "east"
	var moved := move_to(start)
	var prior: String = session.state.water.gate
	var audio = game.combat_audio
	var slot: int = audio.next_impact
	driver.key(KEY_F)
	var bells := _new_bells(slot)
	var warning: Array = ui.warnings.duplicate(true)
	var gate: String = session.state.water.gate
	var old: String = ui.model.gate
	var seen: Array = ui.model.cells.values().filter(func(tile): return tile.warning != "")
	await _image("gate-" + side + "-warning")
	var delay := 0
	while delay < 90 and ui.model.gate == prior:
		ui.step(game)
		ui._present_field(game)
		delay += 1
	await _image("gate-" + side + "-after")
	var valid: bool = moved and gate != prior and old == prior and delay > 0 and ui.model.gate == gate \
		and bells == 1 and not seen.is_empty() and not warning.is_empty() and not warning[0].payload.get("wet_line", []).is_empty() \
		and session.state.nav.pos == start
	driver.record("G1.2-03/" + side, "A3/A6/X", valid,
		{"pos": start, "prior": prior, "first_display": old, "new_bells": bells,
			"warning_tiles": seen.size(), "delay_ticks": delay, "after": ui.model.gate, "rule_gate": gate})


func _dash_across() -> void:
	# Cross the actual D4/E4 boundary inside the opened low passage.
	if not move_to(point(30, 10)) or session.state.nav.site != "D4":
		driver.unavailable("G1.4-01/dash", "Q", "cannot stand on west lip")
		return
	await _image("dash-west")
	var start: Dictionary = session.state.nav.pos
	var target := point(33, 10)
	_click(ui.field.world_to_screen(target))
	var aimed: Dictionary = ui._aim
	driver.key(KEY_SPACE)
	var ok: bool = ui._dash and not aimed.is_empty() and _point(aimed).distance_to(_point(target)) < EPS
	var crossed := false
	var trace := []
	for i in 16:
		ui.step(game)
		ui._present_field(game)
		var s: Dictionary = session.state
		var now: Dictionary = s.nav.pos
		var timer: float = s.journal.motion.get("dash_timer", 0.0)
		var east: bool = now.x >= 31 * 64
		trace.append([s.meta.tick, s.nav.site, now, timer])
		ok = ok and now.band == 4 and absf(now.y - start.y) < EPS and s.nav.site == ("E4" if east else "D4") \
			and _aim(now) and ui.focus == "field" and s.journal.nest_attempts == 0
		if east and not crossed:
			crossed = true
			await _image("dash-east")
		if timer <= 0:
			break
	driver.record("G1.4-01/dash", "A2/A4/A6/A8/X", ok and crossed and trace[0][3] > 0,
		{"start": start, "target": target, "aimed": aimed, "trace": trace, "edge_px": max_pixel, "center": max_world})


func _water() -> void:
	if not session.create("water", 0, driver.TEMPLATE).ok or not _cross("D3", "D4") \
			or not walk([[5, 4], [24, 4], [24, 10], [26, 10]]):
		driver.unavailable("G1.2-03", "Q", "low bank")
		return
	game.combat_audio.enabled = true
	await _image("wall-closed")
	var wheel: bool = ui.model.get("wheel", false) and not ui.model.get("tracks", false)
	var angle: float = ui.model.get("wheel_angle", 0.0)
	for i in 10:
		ui.step(game)
	await _image("west-wheel")
	driver.record("G1.2-02/wheel", "A3/A6/X", wheel and angle != ui.model.get("wheel_angle") \
		and session.state.terrain.edits.is_empty(), {"gate": ui.model.gate, "wheel": wheel,
		"angles": [angle, ui.model.get("wheel_angle")], "at": ui.model.get("wheel_cell")})
	var results := []
	for x in range(27, 34):
		var p: Vector2 = ui.field.world_to_screen(point(x, 10))
		var slot: int = game.combat_audio.next_impact
		var t := Time.get_ticks_usec()
		if x % 2 == 0:
			_touch(p)
		else:
			_click(p)
		_elapsed("breach", t)
		var k := "ferry4:%d:10" % x
		var old_tile: Dictionary = ui.model.cells.get(k, {})
		var line: bool = not old_tile.get("warning", "").is_empty()
		var bells := _new_bells(slot)
		if x == 27 or x == 33:
			await _image("wall-warn-" + str(x))
		for i in 25:
			ui.step(game)
		ui._present_field(game)
		var tile: Dictionary = ui.model.cells.get(k, {})
		var moved := move_to(point(x, 10))
		results.append({"x": x, "old_wet": old_tile.get("wet"), "line": line, "new_bells": bells,
			"breach": tile.get("breach"), "wet": tile.get("wet"), "moved": moved, "revision": session.state.terrain.revision})
		if not moved:
			break
		ui._present_field(game)
	await _image("wall-open")
	var clear: bool = results.size() == 7 and results.all(func(r): return r.breach and r.wet and r.moved and r.revision == r.x - 26)
	driver.record("G1.2-05/breach", "A2/A3/A6/X", clear, {"steps": results})
	driver.record("G1.2-03/breach", "A3/A6/X", clear and results.all(func(r): return r.line and r.new_bells == 1 and not r.old_wet),
		{"steps": results})
	if results.size() == 7 and results.all(func(r): return r.moved):
		await _dash_across()
	else:
		driver.unavailable("G1.4-01/dash", "Q", "breach incomplete")
	if not walk([[44, 10], [44, 8]]):
		driver.unavailable("G1.2-03", "Q", "to handwheel")
		return
	await _gate_turn(true)
	await _privacy(true)
	var returned := walk([[43, 10], [20, 10]])
	await _image("down-tracks")
	driver.record("G1.2-02/tracks", "A3/A6/X", returned and ui.model.get("tracks", false) \
		and not ui.model.get("wheel", false) and not ui.model.get("track_cells", []).is_empty(),
		{"gate": ui.model.gate, "at": ui.model.get("track_cells"), "site": session.state.nav.site})
	if not walk([[45, 10], [45, 8]]):
		driver.unavailable("G1.2-03", "Q", "return to east handwheel")
		return
	await _gate_turn(false)
	await _ice()
	game.combat_audio.enabled = false


func _measure_save() -> void:
	var before: Dictionary = driver.snapshot()
	var name: String = before.meta.character_id
	var path: String = session.save_root.path_join("characters/" + name + ".v1")
	var same := true
	for i in 5:
		var t := Time.get_ticks_usec()
		var saved: Dictionary = session.save()
		_elapsed("save", t)
		var file := FileAccess.open(path, FileAccess.READ)
		if file == null:
			same = false
			break
		file_sizes.append(file.get_length())
		file.close()
		t = Time.get_ticks_usec()
		var loaded: Dictionary = session.resume(name)
		_elapsed("resume", t)
		same = same and saved.ok and loaded.ok and driver.differences(before).is_empty()
	driver.record("G1.4-09/save", "Q/X", same, {"file": path, "bytes": file_sizes, "snapshot_equal": same})


func _well_release() -> void:
	if not session.create("held-well", 0, driver.TEMPLATE).ok:
		driver.unavailable("G1.4-01/held-well", "Q", "entry")
		return
	for dest in ["D4", "D3"]:
		var label: String = "held-well-" + dest
		await _image(label + "-before")
		var p: Vector2 = game.vp_size() / 2.0
		var pair := C.touch_pair(p)
		var old: Dictionary = session.state.nav.pos.duplicate()
		game._input(pair[0])
		var registered: bool = ui._field_taps.has(pair[0].index)
		driver.key(KEY_F)
		var landed: Dictionary = session.state.nav.duplicate(true)
		var before: Dictionary = driver.snapshot()
		var cleared: bool = ui._field_taps.is_empty() and ui._tap_start == Vector2.INF
		await _image(label + "-after")
		game._input(pair[1])
		_click(p, MOUSE_BUTTON_LEFT, true)
		var changed: Array = driver.differences(before)
		var expected: Dictionary = point(5, 3) if dest == "D4" else session.state.world.sites.D3.pos
		var ok: bool = registered and cleared and landed.site == dest and landed.pos == expected \
			and ui.focus == "field" and changed.is_empty() and ui._aim.is_empty() and not ui._held \
			and not game.touch_controls.aim_held and game.touch_controls.move_vec.is_zero_approx()
		driver.record("G1.4-01/" + label, "A6/A8/X", ok, {"before": old, "registered": registered,
			"landed": landed.pos, "cleared": cleared, "after_release": session.state.nav.pos,
			"changed": changed, "aim": ui._aim, "held": ui._held})


func _wall_target(label: String, path: Array, target_cell: Vector2i, barrier := Vector2i(-1, -1)) -> void:
	# The expected first wall comes from the frozen seed-0 map, independently
	# of the terrain trace. The diagonal crosses (7,6) before it reaches x=7.
	var blocked := barrier.x >= 0
	if not session.create(label, 0, driver.TEMPLATE).ok or not _cross("D3", "D4") or not walk(path):
		driver.unavailable("G1.4-01/" + label, "Q", "firing position")
		return
	var foot: Dictionary = session.state.nav.pos.duplicate()
	var target := point(target_cell.x, target_cell.y)
	var start: Dictionary = session.dispatch("A4", "start", {"encounter_id": label + ":1", "site": "D4",
		"region_id": "stone_forest", "boss": false, "provoked": true, "home": target})
	if not start.ok or session.state.combat.entities.size() != 1 or session.state.combat.entities[0].pos != target:
		driver.unavailable("G1.4-01/" + label, "Q/A4", "controlled enemy: " + start.code)
		return
	var first: Dictionary = session.state.combat.entities[0].duplicate(true)
	await _image(label)
	var p: Vector2 = ui.field.world_to_screen(target)
	var intent: Dictionary = ui.field.intent({"kind": "aim", "point": p}, ui.model)
	_click(p)
	var aim: Dictionary = ui._aim.duplicate()
	var trace := []
	var hit := false
	var matched := true
	var observer := ShotLog.new(session.ports.modules.A4)
	session.ports.modules.A4 = observer
	var first_shot := {}
	var contacts := []
	var cast := false
	for i in 18:
		var s: Dictionary = session.state
		var enemy: Dictionary = s.combat.entities[0]
		var ray: Dictionary = session.dispatch("A2", "trace", {"from": s.nav.pos, "to": enemy.pos})
		matched = matched and ray.ok and ray.value.clear != blocked and enemy.id == first.id
		if blocked and (i == 0 or label == "wall-target"):
			matched = matched and ray.value.get("hit_cell") == C.cell(barrier)
		ui.step(game)
		var combat: Dictionary = session.state.combat
		if i == 0 and not combat.projectiles.is_empty():
			var shot: Dictionary = combat.projectiles[0]
			first_shot = {"origin": shot.get("_draw_from"), "pos": shot.pos, "vel": shot.vel,
				"path": shot.path, "id": shot.id, "manual": combat.arena.manual_aim_active,
				"aim": combat.arena.aim_world_pos}
		var remaining: Array = session.state.combat.entities
		hit = remaining.is_empty() or remaining[0].hp < first.hp
		trace.append([i, enemy.pos, ray.value.get("hit_cell"), session.state.combat.projectiles.size(),
			0 if remaining.is_empty() else remaining[0].hp])
		if hit or ui.focus != "field":
			break
	session.ports.modules.A4 = observer.real
	for frame in observer.frames:
		for action in frame.actions:
			if action.type == "contact":
				contacts.append({"cell": action.cell, "command": frame.command})
			if action.type == "cast" and action.path == "moon":
				cast = true
	var selected: bool = intent.get("args", {}).get("actor_id") == first.id and aim == target
	var origin_ok: bool = first_shot.get("manual", false) and first_shot.origin == _point(foot) \
		and first_shot.aim == _point(target) and first_shot.path == "moon"
	var ok: bool = matched and cast and ui.focus == "field" and session.state.terrain.edits.is_empty() \
		and ((blocked and not hit and trace.size() == 18 and not contacts.is_empty() \
			and contacts[0].cell == C.cell(barrier)) or (not blocked and selected and hit and origin_ok))
	driver.record("G1.4-01/" + label, "A2/A4/A6/X", ok, {"screen": p, "intent": intent, "aim": aim,
		"id": first.id, "target": target, "hp": first.hp, "hit": hit, "trace": trace,
		"foot": foot, "cast": cast, "first_shot": first_shot, "contacts": contacts})


func _combat() -> void:
	if not session.create("fight", 0, driver.TEMPLATE).ok or not _cross("D3", "D4") \
			or not walk([[5, 4], [12, 4], [12, 8], [13, 8]]) or not session.step().ok \
			or session.state.combat.status != "active":
		driver.unavailable("G1.4-04", "Q", "fight preparation")
		return
	await _image("nest")
	var enemy: Dictionary = session.state.combat.entities.front()
	var p: Vector2 = ui.field.world_to_screen(point(14, 8))
	var intent: Dictionary = ui.field.intent({"kind": "aim", "point": p}, ui.model)
	var id: String = enemy.id
	_click(p)
	var selected: Dictionary = ui._aim
	var activity := []
	for i in 32:
		var t := Time.get_ticks_usec()
		ui.step(game)
		_elapsed("pursuit_step", t)
		game.queue_redraw()
		await driver.tree.process_frame
		await RenderingServer.frame_post_draw
		_elapsed("pursuit_frame", t)
		if i in [0, 7, 15, 31]:
			activity.append([session.state.meta.tick, session.state.combat.entities.map(func(e): return [e.id, e.hp])])
	var remaining: Array = session.state.combat.entities.filter(func(e): return e.id == id)
	var hit: bool = remaining.is_empty() or remaining[0].hp < enemy.hp
	driver.record("G1.4-01/target", "A2/A4/A6/X", selected == enemy.pos and intent.get("args", {}).get("actor_id") == id and hit,
		{"selected": selected, "expected_pos": enemy.pos, "expected_id": id, "initial_hp": enemy.hp,
			"intent": intent, "trace": activity, "hit": hit})
	await _image("pursuit")
	await _cancellation()
	_measure_save()
	await _confirmation()


func measure(q, stage: String) -> void:
	driver = q
	size = stage
	DirAccess.make_dir_recursive_absolute(q.prefix + "images")
	var t := Time.get_ticks_usec()
	if not await q.mount("main", true, 0):
		return
	session = q.session
	game = q.game
	ui = game.growth
	# The title scene applies its saved/default desktop size on entry.
	# Change the actual window after mount and wait for the viewport to resize.
	var desired := Vector2i(int(stage.get_slice("x", 0)), int(stage.get_slice("x", 1)))
	q.tree.root.size = desired
	await q.tree.process_frame
	await q.tree.process_frame
	await _image("entry")
	_elapsed("mount_to_png", t)
	var win: Vector2i = q.tree.root.size
	var logical: Vector2 = game.vp_size()
	var meta := {"physical": win, "logical": logical, "scale": Vector2(win) / logical,
		"cpu": OS.get_processor_name(), "gpu": RenderingServer.get_video_adapter_name(),
		"ram_bytes": OS.get_memory_info().get("physical"), "os": OS.get_name(), "version": OS.get_version(),
		"engine": Engine.get_version_info().string, "renderer": RenderingServer.get_current_rendering_method()}
	driver.record("G1.4-09/window", "Q/X", win == desired, meta)
	for seed_value in [0, 17]:
		await _exits(seed_value)
		await _marking(seed_value)
	_bridge()
	_invalid_touches()
	await _water()
	await _wall_target("clear-target", [[5, 4], [12, 4], [12, 7]], Vector2i(12, 5))
	await _wall_target("wall-target", [[5, 4], [12, 4], [12, 7], [10, 7]], Vector2i(10, 5), Vector2i(10, 6))
	await _wall_target("corner-target", [[5, 5], [7, 5]], Vector2i(6, 7), Vector2i(7, 6))
	await _well_release()
	await _combat()
	driver.record("G1.4-03/bounds", "A7/X", bad_bounds.is_empty(), {"outside": bad_bounds})
	driver.record("G1.4-09/captures", "Q/X", bad_images.is_empty() and not captures.is_empty(),
		{"saved": captures, "failed": bad_images})
	print("Q_PERF ", JSON.stringify({"stage": stage, "microseconds": samples, "role_bytes": file_sizes,
		"max_pixel": max_pixel, "max_world": max_world, "env": meta}))
