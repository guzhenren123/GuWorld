extends RefCounted

const C = preload("res://tests/growth_acceptance/g1_cases.gd")
const DT := 1.0 / 60.0

var q
var moves := []
var casts := []


func _stationary(origin: Vector2, dest: Vector2) -> Vector2:
	moves.append([origin, dest])
	return dest


func _cast(path: String, melee: bool, sim) -> void:
	casts.append({"path": path, "melee": melee, "manual": sim.manual_aim_active,
		"aim": sim.aim_world_pos, "foot": sim.player_pos, "weapon_world_pos": sim.weapon_world_pos(0)})


# Diagnostic only. In the windows probe the main scene commits real A8/A4
# steps. Here we hold a stationary arena open to observe transient cast data.
# Calling the scheduler directly would bypass ArenaSim.step's aim assignment.
func measure(driver, _stage: String) -> void:
	q = driver
	if not await q.mount("raw", true, 0):
		return
	var session = q.session
	if not _prepare(session):
		q.unavailable("G1.4-01/raw", "Q", "failed to prepare clear shot")
		return
	var target := _center(session, C.cell(Vector2i(12, 5)))
	var target_world := Vector2(target.x, target.y)
	var sim = session.ports.modules.A4.Adapter.restore(session.state.actor,
		session.state.combat, session.state.nav.pos)
	var view: Dictionary = session._view(session.state, true)
	var frame = session.ports.modules.A4.Adapter.new()
	frame.begin(sim, view, session.ports.services(view))
	frame.move_player = _stationary
	sim.hp = session.state.journal.hp
	var foot: Vector2 = sim.player_pos
	var hp: float = sim.enemies[0].hp
	var observe := _cast.bind(sim)
	sim.weapon_cast.connect(observe)
	var pre_world := []
	for slot in sim.run.weapons.size():
		pre_world.append(sim.weapon_world_pos(slot))
	var traces := []
	# Piercing moon blades continue beyond the target. Track through the
	# northern boundary, using the same 18-step horizon as the wall controls.
	for step in 18:
		var contacts_before: int = frame.actions.size()
		sim.step(DT, Vector2.ZERO, step == 0, target_world if step == 0 else Vector2.ZERO)
		var after := []
		for projectile in sim.projectiles:
			after.append({"origin": projectile.get("_draw_from"), "path": projectile.path,
				"pos": projectile.pos, "vel": projectile.vel, "piercing": projectile.piercing,
				"remaining": projectile.dist_left, "hit_uids": projectile.hit_uids.duplicate()})
		var contacts: Array = frame.actions.slice(contacts_before)
		traces.append({"step": step + 1, "after": after, "actions": contacts,
			"hp": sim.enemies[0].hp if not sim.enemies.is_empty() else 0.0})
		if sim.projectiles.is_empty():
			break
	sim.weapon_cast.disconnect(observe)
	frame.end(sim)
	var ok: bool = not casts.is_empty() and casts[0].manual and casts[0].aim == target_world \
		and casts[0].weapon_world_pos == foot and casts[0].path == "moon" \
		and not traces[0].after.is_empty() and traces[0].after[0].origin == foot \
		and traces[-1].hp < hp and traces[-1].after.is_empty() \
		and not moves.is_empty() and moves.all(func(m): return m[0] == foot and m[1] == foot)
	q.record("G1.4-01/raw", "A2/A4/X", ok, {"player": foot, "target": target,
		"pre_manual_weapon_world_pos": pre_world, "casts": casts, "initial_hp": hp,
		"trace": traces, "frame_actions": frame.actions, "moves": moves})


func _prepare(session) -> bool:
	var character_id := "clear-target"
	var created: Dictionary = session.create(character_id, 0, q.TEMPLATE)
	if not created.ok:
		print("Q_RAW_PREP create failed reply=", created, " existing=", session.state)
		return false
	var exit_id := ""
	for layout in session.state.world.layouts.values():
		for door in layout.exits:
			if door.get("dest", "") == "D4" and door.get("from_site", "D3") == "D3":
				exit_id = door.id
				break
		if not exit_id.is_empty():
			break
	if exit_id.is_empty() or not session.dispatch("A8", "cross", {"exit_id": exit_id}).ok:
		print("Q_RAW_PREP cross failed id=", exit_id, " nav=", session.state.nav)
		return false
	var pos := _center(session, C.cell(Vector2i(12, 7)))
	var moved: Dictionary = {}
	for cell in [Vector2i(5, 4), Vector2i(12, 4), Vector2i(12, 7)]:
		moved = session.dispatch("A8", "move",
			{"to": _center(session, C.cell(cell)), "radius": 12.0})
		if not moved.ok:
			break
	if not moved.ok or session.state.nav.pos != pos:
		print("Q_RAW_PREP move failed reply=", moved, " nav=", session.state.nav.pos, " pos=", pos)
		return false
	var target := _center(session, C.cell(Vector2i(12, 5)))
	var started: Dictionary = session.dispatch("A4", "start", {"encounter_id": character_id + ":1",
		"site": "D4", "region_id": "stone_forest", "boss": false,
		"provoked": true, "home": target})
	var ok: bool = started.ok and session.state.combat.entities.size() == 1 \
		and session.state.combat.entities[0].pos == target
	if not ok:
		print("Q_RAW_PREP start failed reply=", started, " entities=", session.state.combat.entities)
	return ok


func _center(session, cell: Dictionary) -> Dictionary:
	var layout: Dictionary = session.state.world.layouts[cell.layout]
	return {"band": layout.band,
		"x": layout.origin[0] + (cell.x + 0.5) * layout.cell_size,
		"y": layout.origin[1] + (cell.y + 0.5) * layout.cell_size}
