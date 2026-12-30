extends SceneTree

const Main = preload("res://app/main.tscn")
const State = preload("res://rules/dungeon/dungeon_state.gd")
var desk
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func frame(label: String) -> void:
	for _i in range(3):
		desk.queue_redraw()
		await process_frame
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		check(not image.is_empty() and image.save_png("user://journey-" + label + ".png") == OK, "capture " + label)


func key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = code
	desk._input(ev)


func _forge(ctrl, game, guaranteed: bool) -> void:
	var d = ctrl.dsim
	d.state.room = 7
	d.state.rooms_cleared = 6
	d.state.room_type = "forge_room"
	d.enter_current_room()
	d.run.gold = 90
	if guaranteed:
		d.run.refinement.recipe_failures.moon_radiance = 2
	ctrl._reset_motion()
	await frame("distant-furnace")
	desk._act("dg_forge")
	check(not ctrl.forge.opened and not ctrl.hits.any(func(h): return h.id == "dg_forge"), "distant furnace cannot open")
	d.sim.player_pos = d.shrine_position()
	ctrl._reset_motion()
	await frame("forge-room")
	check(ctrl.hits.any(func(h): return h.id == "dg_forge"), "stone room has a usable furnace")
	key(KEY_G)
	desk._act("dg_forge_buy")
	desk._act("dg_forge_buy")
	await frame("forge-menu")
	check(not ctrl.is_live(game) and ctrl.hits.any(func(h): return h.id == "dg_forge_begin"), "forge selection blocks movement and exposes a quote")
	if not ctrl.hits.any(func(h): return h.id == "dg_forge_begin"):
		return
	desk._act("dg_forge_begin")
	await frame("forge-live")
	check(d.run.gold == 38 and d.run.refinement.materials.mortal == 0 and not d.orbit.is_empty(), "buy two light Gu and pay 32 exactly once")
	if d.orbit.is_empty():
		return
	check(not d.interact_near_portal() and not d.buy_chapter1_supply().ok, "an active furnace cannot be left for supplies or a door")
	key(KEY_ESCAPE)
	await frame("confirm-abort")
	check(ctrl.hits.any(func(h): return h.id == "dg_forge_abort"), "unsealable work asks before abandoning")
	key(KEY_ESCAPE)
	d.orbit.slots[0].angle = -PI * 0.5
	key(KEY_SPACE)
	check(d.orbit.active_index == 1 and not ctrl.pending_dash, "space drops a ring, never a dash")
	var last_id: String = d.orbit.session_id
	var before: Dictionary = d.snapshot()
	var damaged := before.duplicate(true)
	damaged.orbit.slots[0].erase("angle")
	check(not ctrl.DUNGEON_SIM.from_snapshot(game.defs, damaged), "damaged dungeon furnace rejected")
	key(KEY_F5)
	key(KEY_F9)
	check(ctrl.paused and ctrl.dsim.orbit == before.orbit and ctrl.dsim.run.gold == 38, "save and load live furnace")
	if ctrl.dsim.orbit.is_empty():
		return
	d = ctrl.dsim
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	check(d.orbit.is_empty() and d.run.refinement.embryos.size() == 1, "escape after 33% seals one attempt")
	desk._act("dg_forge_resume:0")
	check(not d.orbit.is_empty() and d.orbit.session_id == last_id and d.orbit.slots[0].status == "perfect", "resume original paid ring")
	if d.orbit.is_empty():
		return
	for i in range(1, d.orbit.slots.size()):
		d.orbit.slots[i].angle = -PI * 0.5
		key(KEY_ENTER)
	await frame("forge-done")
	check(d.orbit.phase == "done", "after third drop the furnace settles")
	if guaranteed:
		check(d.orbit.outcome.status == "success" and d.run.weapons[0].id == "weapon_ri_moon_radiance", "guaranteed attempt produces moon radiance")
	else:
		check(d.orbit.outcome.status == "exploded" and d.run.weapons[0].id == "weapon_ri_moon_blade" and d.run.refinement.fail_count == 1, "seed 8117 fails once while keeping the main Gu")
	var count: int = d.run.refinement.success_count
	key(KEY_F9)
	d = ctrl.dsim
	check(ctrl.paused and d.orbit.get("phase") == "done" and d.run.refinement.success_count == count, "autosaved result never applies twice")
	key(KEY_ESCAPE)
	key(KEY_ENTER)
	key(KEY_ESCAPE)
	check(d.orbit.is_empty() and ctrl.is_live(game), "close furnace and resume safe room")
	d.sim.player_pos = d.state.next_portals[0].pos + Vector2(0, 92)
	d.step(0.016, Vector2.ZERO, false, Vector2.ZERO)
	key(KEY_F)
	check(d.state.room == 8 and not d.state.room_cleared and d.sim.enemies.size() > 0, "leave furnace and begin next fight")
	await frame("next-fight")
	if guaranteed:
		check(not d.run.can_activate_weapon(0), "second rank needs explicit consent to overcast")
		key(KEY_X)
		check(d.run.can_activate_weapon(0) and d.run.is_weapon_overcast(0), "X allows the newly crafted second rank Gu")
		key(KEY_X)
		check(not d.run.can_activate_weapon(0), "X turns off overcasting")


func _run() -> void:
	desk = Main.instantiate()
	root.add_child(desk)
	if desk.get_window().focus_exited.is_connected(desk._blur):
		desk.get_window().focus_exited.disconnect(desk._blur)
	desk.set_physics_process(false)
	desk.transition.enabled = false
	desk.bgm_player.enabled = false
	desk.combat_audio.enabled = false
	desk.dungeon_save_path = "user://journey-save-%d.tmp" % OS.get_process_id()
	desk.brotato.meta.save_path = "user://journey-meta-%d.tmp" % OS.get_process_id()
	var game = desk.brotato
	var ctrl = desk.dungeon
	game.setup_seed = 8117
	game.setup_char = 0
	game.setup_weapon = 0
	game.depth_25d = true
	ctrl.start(game, "qingmao", null)
	var d = ctrl.dsim
	var original: String = d.run.arena.ground_art
	d.room_banner_timer = 0
	d.sim.player_pos = Vector2(1110, 705)
	for j in d.sim.enemies.size():
		var foe: Dictionary = d.sim.enemies[j]
		foe.pos = d.sim.player_pos + Vector2.RIGHT.rotated(j * 1.5 + 0.4) * 210
		foe.hp = foe.max_hp * 0.72
	ctrl._reset_motion()
	await frame("depth")
	check(desk._ground_draw_info.get("tex") != desk.art._texture(original), "dungeon has a dedicated illustrated battlefield")
	check(d.run.arena.ground_art == original, "arena definitions remain unchanged")
	check(ctrl._frame_vis_enemies.size() == 4, "four projected enemies")
	game.depth_25d = false
	ctrl._reset_motion()
	await frame("flat")
	check(ctrl.depth_cam.valid and not ctrl.depth_cam.enabled, "flat view rebuilds the camera")
	check(ctrl._frame_cache_ready and ctrl._frame_vis_enemies.size() == 4, "flat view draws combatants")
	check(ctrl.depth_cam.unproject(ctrl.depth_cam.project(d.sim.player_pos)).is_equal_approx(d.sim.player_pos), "flat view aim projects to player")
	game.depth_25d = true
	var before: Dictionary = d.snapshot()
	key(KEY_TAB)
	await frame("atlas")
	check(not ctrl.is_live(game), "open atlas suspends combat")
	check(ctrl.hits.any(func(hit): return hit.id == "dg_map_close"), "atlas has touch exit")
	check(not ctrl.hits.any(func(hit): return hit.id == "dg_enter_portal"), "atlas cannot enter portals")
	key(KEY_ESCAPE)
	check(ctrl.is_live(game) and not ctrl.paused, "escape returns from map to original state")
	check(before == d.snapshot(), "map does not reroll or mutate the run")
	d.state.room = 4
	d.state.rooms_cleared = 3
	d.state.room_type = "shop_room"
	d.enter_current_room()
	ctrl._reset_motion()
	var gold: int = d.run.gold
	desk._act("dg_browse")
	desk._act("dg_material:mortal")
	check(not ctrl.browsing and gold == d.run.gold, "no remote trading")
	d.sim.player_pos = d.shrine_position()
	ctrl._reset_motion()
	await frame("shop-near")
	check(ctrl.hits.any(func(h): return h.id == "dg_browse") and not ctrl.browsing, "approach only reveals a prompt")
	key(KEY_F)
	await frame("shop-open")
	check(ctrl.browsing and ctrl.hits.any(func(h): return h.id == "dg_material:mortal"), "inspect the weave to trade")
	key(KEY_ESCAPE)
	check(not ctrl.browsing and not ctrl.paused, "escape packs goods away")
	key(KEY_F)
	var fork: Vector2 = d.state.next_portals[0].pos
	d.sim.player_pos = fork
	ctrl.step(desk, game)
	check(not ctrl.browsing and d.sim.player_pos == fork and d.near_portal_idx == 0, "walk through the mark without collision or automatic travel")
	ctrl._reset_motion()
	await frame("at-fork")
	check(ctrl.hits.any(func(h): return h.id == "dg_enter_portal"), "touch travel at the branch")
	ctrl.start(game, "qingmao", null)
	await _forge(ctrl, game, false)
	ctrl.start(game, "qingmao", null)
	await _forge(ctrl, game, true)
	desk.queue_free()
	await process_frame
	print("DUNGEON_JOURNEY checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
