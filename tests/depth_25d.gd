extends SceneTree

const MAIN_SCENE = preload("res://app/main.tscn")
const SCENERY_FX = preload("res://app/ui/scenery_fx.gd")
const DEPTH_CAMERA = preload("res://app/depth_camera.gd")
const HIT_FEEDBACK = preload("res://rules/brotato/hit_feedback.gd")
const EVENTS = preload("res://rules/brotato/arena_events.gd")
const ARENA_SIM = preload("res://rules/brotato/arena_sim.gd")

var checks := 0
var failures := 0
var capture := false
var ui


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("FAIL: ", msg)


func _initialize() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	call_deferred("_run")


func _run() -> void:
	ui = MAIN_SCENE.instantiate()
	root.add_child(ui)
	ui.set_physics_process(false)
	await process_frame

	_test_a03_gutstone_radius()
	_test_a04_toggle_and_save_isolation()
	_test_a05_projection_roundtrip()
	_test_a06_ground_telegraphs()
	_test_a07_decoupled_collection_and_sorting()
	_test_a08_armored_and_dedup()
	await _test_a09_qingmao_six_segments()
	await _test_b01_b05_seven_arenas()
	_test_border_decor()
	await _test_a10_benchmarks()
	if capture:
		await _capture_koi_and_warning()
		await _capture_six_slot_volley()
		await _capture_shop_choices()
		await _test_scenery_layers()

	print("DEPTH_25D checks=%d failures=%d" % [checks, failures])
	ui.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)


# Isolate the world overlay so enemy poses, lights and HUD pulses cannot mask
# a broken FX switch or a clock that keeps running while paused.
func _test_scenery_layers() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(800, 500)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var layer := Node2D.new()
	vp.add_child(layer)
	var cam := DEPTH_CAMERA.new()
	var bounds := Rect2(0, 0, 800, 500)
	cam.begin_frame(bounds.size, bounds, bounds.get_center(), Vector2.ZERO, false)
	var scene := {
		"show_fx": false, "detail": 2, "mobile_perf_mode": false, "depth_cam": cam,
		"motion": {"time": 0.0, "player": bounds.get_center()}, "id": "qingmao", "pressure": 0.0,
	}
	layer.draw.connect(func(): SCENERY_FX.draw(scene, layer, scene.id, scene.pressure))
	var blank := await _scenery_frame(layer)
	check(blank.get_used_rect().has_area() == false, "Disabled FX draws no scenery")
	scene.show_fx = true
	for key in SCENERY_FX.WINDS:
		scene.id = key
		var frame := await _scenery_frame(layer)
		check(frame.get_used_rect().has_area(), "Visible scenery for " + key)
		check(not frame.get_region(Rect2i(350, 200, 100, 100)).get_used_rect().has_area(),
			"Scenery stays clear of player for " + key)
	var paused := await _scenery_frame(layer)
	check((await _scenery_frame(layer)).get_data() == paused.get_data(), "Frozen motion clock keeps scenery still")
	scene.motion.time += 1.5
	check((await _scenery_frame(layer)).get_data() != paused.get_data(), "Scenery moves with the world clock")
	scene.detail = 0
	check((await _scenery_frame(layer)).get_data() == blank.get_data(), "Low detail suppresses scenery")
	scene.detail = 1
	scene.mobile_perf_mode = true
	check((await _scenery_frame(layer)).get_data() == blank.get_data(), "Mobile performance mode suppresses scenery")
	scene.mobile_perf_mode = false
	scene.pressure = 0.72
	check((await _scenery_frame(layer)).get_data() == blank.get_data(), "Packed combat suppresses scenery")
	vp.queue_free()
	await process_frame


func _scenery_frame(layer: Node2D) -> Image:
	layer.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	return layer.get_viewport().get_texture().get_image()


func _start_arena(arena_id: String, seed_val: int, wave_num: int = 1) -> void:
	var bt = ui.brotato
	var ar_idx := 0
	for i in range(bt.defs.arenas.size()):
		if str(bt.defs.arenas[i].get("id", "")) == arena_id:
			ar_idx = i
			break
	bt.start_new_run(0, 0, ar_idx, seed_val)
	bt.on_action("awk_confirm")
	bt.run.wave = wave_num
	bt.sim = ARENA_SIM.new(bt.run)
	bt.phase = bt.Phase.WAVE
	ui.paused = false
	ui.info = ""


func _capture_koi_and_warning() -> void:
	_start_arena("qingmao", 82, 5)
	var bt = ui.brotato
	bt.show_fx = true
	bt.detail = 2
	bt.depth_25d = true
	var sim: ARENA_SIM = bt.sim
	var target := sim.player_pos + Vector2(160.0, 35.0)
	var enemy_template: Dictionary = sim.run.arena["enemies"][0].duplicate()
	enemy_template["hp"] = 150.0
	enemy_template["speed"] = 0.0
	enemy_template["attacks"] = ["stomp"]
	sim._spawn_enemy(enemy_template, false)
	var foe: Dictionary = sim.enemies.back()
	foe["pos"] = target
	foe["spawn_t"] = 0.0
	sim._begin_enemy_attack(foe, "stomp", Vector2.LEFT, 3.0, 0.42)
	sim.queue_delayed_effect({
		"kind": "koi_drop", "left": 0.45, "max_left": 0.45,
		"pos": target, "radius": 68.0, "dmg": 8.0, "path": "luck", "color": Color("e9ba68"),
		"tex": "sheet:luck", "wopts": {"gu_id": "weapon_ri_luck_koi"},
	})
	sim._pulse_aoe(target + Vector2(45.0, -6.0), 90.0, 0.0, Color("ff9b42"), "flame")
	sim._tick_fx(0.09)
	sim._tick_delayed_effects(0.28)
	sim.elapsed += 0.28
	bt.motion.sync_if_needed(sim)
	await _capture_combat_frame("depth-koi-descent")
	sim._tick_delayed_effects(0.17)
	sim.elapsed += 0.17
	bt.motion.sync_if_needed(sim)
	await _capture_combat_frame("depth-koi-landing")


func _capture_combat_frame(name: String) -> void:
	ui.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png("user://" + name + ".png") == OK, "rendered combat capture " + name)


func _capture_six_slot_volley() -> void:
	_start_arena("qingmao", 73, 15)
	var bt = ui.brotato
	bt.show_fx = true
	bt.detail = 2
	bt.depth_25d = true
	bt.run.weapons.clear()
	for id in ["weapon_ri_fire_snake", "item_ri_jade_skin_gu", "item_ri_lightning_wing_gu", "item_ri_control_ice"]:
		bt.run.add_weapon(id, 1)
	bt.sim = ARENA_SIM.new(bt.run)
	var sim: ARENA_SIM = bt.sim
	sim.run.cult["zhenyuan"] = 1500.0
	sim.run.cult["zuida_zhenyuan"] = 1500.0
	var center := sim.player_pos
	var template: Dictionary = sim.run.arena["enemies"][0].duplicate()
	template["hp"] = 20000.0
	template["speed"] = 0.0
	var warning_center := center + Vector2(165.0, 54.0)
	for i in range(144):
		sim._spawn_enemy(template, false)
		var enemy: Dictionary = sim.enemies.back()
		enemy["pos"] = warning_center if i == 0 else center + Vector2.from_angle(i * TAU / 24.0) * (140.0 + floori(i / 24.0) * 31.0)
		enemy["spawn_t"] = 0.0
	var warning: Dictionary = sim.enemies[0]
	warning["attacks"] = ["stomp"]
	sim._begin_enemy_attack(warning, "stomp", Vector2.LEFT, 3.0, 0.42)
	warning["attack_windup"] = 0.24
	for i in range(sim.run.weapons.size()):
		var aim := center + Vector2.from_angle(i * TAU / 6.0) * 145.0
		var stats: Dictionary = sim.run.effective_weapon_stats(i, sim.cached_stats)
		ARENA_SIM.WEAPON_KM.fire_weapon(sim, i, sim.run.weapons[i], stats, {"pos": aim})
	var moves: Array = sim.run.defs.killer_moves.filter(func(move): return move["id"] == "ri_fire_sea_twin_dragons_mortal_v1")
	check(not moves.is_empty() and bool(ARENA_SIM.WEAPON_KM.cast_killer_move(sim, moves[0])["ok"]),
		"stress fixture triggers a real killer move alongside the six weapons")
	var paths := ["moon", "lightning", "water", "flame", "bone"]
	for i in range(80 - sim.projectiles.size()):
		var heading := Vector2.from_angle(float(i) * 2.40)
		var path: String = paths[i % paths.size()]
		sim._fire_single_proj(center + heading * (100.0 + float(i % 8) * 21.0), heading, 600.0, 0.0,
			400.0, 1, sim.run.path_color(path), path)
	sim._pulse_aoe(warning_center + Vector2(40.0, 0.0), 112.0, 0.0, Color("ff9b42"), "flame")
	sim._tick_fx(0.08)
	sim.elapsed += 0.08
	bt.motion.sync_if_needed(sim)
	check(sim.run.weapons.size() == 4 and sim.enemies.size() == 144 and sim.projectiles.size() == 80,
		"stress scene has four armed role slots, 144 enemies and 80 simultaneous projectiles")
	await _capture_combat_frame("depth-six-slot-volley")
	var frame := root.get_texture().get_image()
	var red_edges := 0
	for offset in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var screen: Vector2 = bt.depth_cam.project(warning_center + offset * 74.0)
		var pixel := Vector2i((root.get_final_transform() * screen).round())
		if _has_danger_pixel(frame, pixel):
			red_edges += 1
	check(red_edges >= 3, "stomp warning stays visible at its projected boundary in the mixed volley (%d/4)" % red_edges)


func _has_danger_pixel(frame: Image, center: Vector2i) -> bool:
	for y in range(center.y - 5, center.y + 6):
		for x in range(center.x - 5, center.x + 6):
			if x < 0 or y < 0 or x >= frame.get_width() or y >= frame.get_height():
				continue
			var sample := frame.get_pixel(x, y)
			if sample.r > 0.82 and absf(sample.g - 0.47) < 0.13 and absf(sample.b - 0.37) < 0.13:
				return true
	return false


func _capture_shop_choices() -> void:
	_start_arena("qingmao", 73, 3)
	var bt = ui.brotato
	bt.phase = bt.Phase.SHOP
	bt.run.weapons.clear()
	for id in ["weapon_ri_moon_blade", "item_ri_jade_skin_gu", "item_ri_hidden_stone_gu", "item_ri_control_ice"]:
		bt.run.add_weapon(id)
	bt.run.refinement["natal_gu"] = {"type": "weapon", "slot": 0, "id": "weapon_ri_moon_blade"}
	var lunar: Dictionary = bt.run.defs.weapons_by_id["weapon_ri_moon_blade"]
	var wave: Dictionary = bt.run.defs.weapons_by_id["weapon_ri_water_surge"]
	bt.run.gold = 100
	bt.run.shop_offers = [
		{"kind": "weapon", "id": lunar["id"], "name": lunar["name"], "path": lunar["path"],
			"icon": lunar["icon"], "desc": lunar["description"], "tier": 0, "price": 20},
		{"kind": "weapon", "id": wave["id"], "name": wave["name"], "path": wave["path"],
			"icon": wave["icon"], "desc": wave["description"], "tier": 0, "price": 20},
		{}, {},
	]
	bt.run.shop_locked = [false, false, false, false]
	await _capture_combat_frame("shop-weapon-preview")
	var enabled := {}
	for hit: Dictionary in bt.hits:
		enabled[hit["id"]] = hit["enabled"]
	check(enabled.get("shop_buy:0", false) and not enabled.get("shop_buy:1", true),
		"rendered shop enables a merge and disables an unmatched purchase when slots are full")


func _test_a03_gutstone_radius() -> void:
	var bt = ui.brotato
	_start_arena("hu_immortal", 777, 6)
	check(is_equal_approx(bt.GUTSTONE_DRAW_RADIUS, 44.0), "A03: gutstone display radius matches authoritative 44.0")
	var gs_pos: Vector2 = bt.sim.arena_rect.get_center()
	for dist in [42.0, 44.0, 46.0]:
		bt.sim.event_state["gutstones"] = [{"pos": gs_pos, "hold": 0.0, "done": false}]
		bt.sim.player_pos = gs_pos + Vector2(dist, 0.0)
		EVENTS.tick_events(bt.sim, 0.1)
		var held := float((bt.sim.event_state["gutstones"][0] as Dictionary)["hold"])
		if dist <= 44.0:
			check(held > 0.05, "A03: gutstone picks up at dist=%.1f (hold=%.3f)" % [dist, held])
		else:
			check(is_zero_approx(held), "A03: gutstone does NOT pick up outside radius at dist=%.1f" % dist)
	print("A03 OK: gutstone draw=44.0, pickup inside(42)=true, edge(44)=true, outside(46)=false")


func _test_a04_toggle_and_save_isolation() -> void:
	var fresh_bt = load("res://app/brotato_ui.gd").new()
	check(fresh_bt.depth_25d, "A04: fresh BrotatoUI defaults depth_25d to true")
	var bt = ui.brotato
	bt.depth_25d = true
	_start_arena("qingmao", 123, 1)
	var ev := InputEventKey.new()
	ev.keycode = KEY_F7
	ev.pressed = true
	ev.echo = false
	ui._input(ev)
	check(not bt.depth_25d, "A04: F7 toggles depth_25d off")
	var save_path := "user://test_depth_25d.v1"
	check(bt.save_run(save_path), "A04: save_run succeeds")
	var raw := FileAccess.get_file_as_bytes(save_path)
	var flag := "depth_25d".to_utf8_buffer()
	var contains_flag := false
	for i in range(raw.size() - flag.size() + 1):
		if raw[i] == flag[0] and raw.slice(i, i + flag.size()) == flag:
			contains_flag = true
			break
	check(not raw.is_empty() and not contains_flag, "A04: save file does not store presentation flag depth_25d")
	check(not bt.run.snapshot().has("depth_25d"), "A04: run snapshot excludes presentation flag depth_25d")
	ui._input(ev)
	check(bt.depth_25d, "A04: F7 toggles depth_25d back on")
	check(bt.load_run(save_path), "A04: load_run succeeds")
	check(bt.depth_25d, "A04: load_run preserves current depth_25d presentation setting")
	DirAccess.remove_absolute(save_path)
	# Verify graphics.cfg round-trip
	var cfg := ConfigFile.new()
	var gpath := "user://test_depth_graphics.cfg"
	cfg.set_value("graphics", "depth_25d", false)
	cfg.save(gpath)
	var cfg2 := ConfigFile.new()
	check(cfg2.load(gpath) == OK and not bool(cfg2.get_value("graphics", "depth_25d", true)), "A04: graphics.cfg persists depth_25d")
	DirAccess.remove_absolute(gpath)
	# Restore user graphics.cfg default true so tests leave clean state
	var ucfg := ConfigFile.new()
	if ucfg.load("user://graphics.cfg") == OK:
		ucfg.set_value("graphics", "depth_25d", true)
		ucfg.save("user://graphics.cfg")
	print("A04 OK: F7 toggle + save isolation + graphics.cfg persistence")


func _test_a05_projection_roundtrip() -> void:
	var cam := DEPTH_CAMERA.new()
	var viewports := [Vector2(1280, 720), Vector2(1920, 1080), Vector2(2560, 1440), Vector2(2560, 1080)]
	var shakes := [Vector2.ZERO, Vector2(11.5, -8.25)]
	var arena := Rect2(Vector2.ZERO, ARENA_SIM.ARENA_SIZE)
	var max_w_err := 0.0
	var max_s_err := 0.0
	var tested := 0
	for vp in viewports:
		for is_25d in [false, true]:
			for sh in shakes:
				cam.begin_frame(vp, arena, Vector2(520.0, 390.0), sh, is_25d)
				for gx in range(9):
					for gy in range(9):
						var wp := Vector2(lerpf(0.0, arena.size.x, float(gx) / 8.0), lerpf(0.0, arena.size.y, float(gy) / 8.0))
						var sp := cam.project(wp, 0.0)
						var w_back := cam.unproject(sp)
						var s_back := cam.project(w_back, 0.0)
						max_w_err = maxf(max_w_err, wp.distance_to(w_back))
						max_s_err = maxf(max_s_err, sp.distance_to(s_back))
						tested += 1
				# Viewport bounds guard
				check(not cam.is_screen_in_viewport(Vector2(-5.0, 10.0)), "A05: negative letterbox point rejected")
				check(not cam.is_screen_in_viewport(vp + Vector2(2.0, 0.0)), "A05: outside viewport point rejected")
	check(max_w_err < 0.01, "A05: world round-trip error=%.6f < 0.01 (%d samples)" % [max_w_err, tested])
	check(max_s_err < 0.01, "A05: screen round-trip error=%.6f < 0.01 (%d samples)" % [max_s_err, tested])
	print("A05 OK: %d round-trips max_world_err=%.6f max_screen_err=%.6f" % [tested, max_w_err, max_s_err])


func _test_a06_ground_telegraphs() -> void:
	var cam := DEPTH_CAMERA.new()
	cam.begin_frame(Vector2(1920, 1080), Rect2(Vector2.ZERO, ARENA_SIM.ARENA_SIZE), ARENA_SIM.HALF, Vector2.ZERO, true)
	var center := ARENA_SIM.HALF
	var radius := 84.0
	var poly := cam.project_ground_circle(center, radius, 36)
	var max_err := 0.0
	for pt in poly:
		var w := cam.unproject(pt)
		max_err = maxf(max_err, absf(w.distance_to(center) - radius))
	check(max_err < 0.02, "A06: ground telegraph polygon unprojects onto authoritative circle radius (err=%.5f)" % max_err)
	var lane := cam.project_ground_lane(center, Vector2(1.0, 0.2).normalized(), 190.0, 26.0)
	check(lane.size() == 5 and lane[0] == lane[4], "A06: ground charge lane polygon is closed")
	print("A06 OK: ground warning circle max_radius_err=%.6f" % max_err)


func _test_a07_decoupled_collection_and_sorting() -> void:
	var bt = ui.brotato
	_start_arena("qingmao", 99, 5)
	bt.sim.enemies.clear()
	var tmpl: Dictionary = bt.run.arena["enemies"][0]
	var ctr: Vector2 = bt.sim.arena_rect.get_center()
	for i in range(6):
		bt.sim._spawn_enemy(tmpl, false)
		bt.sim.enemies[i]["pos"] = ctr + Vector2(-100.0 + float(i) * 28.0, 0.0 if i < 3 else 20.0)
		bt.sim.enemies[i]["uid"] = 100 + (6 - i)
	bt.motion.sync_if_needed(bt.sim)
	var cam := DEPTH_CAMERA.new()
	var baseline_uids: Array[int] = []
	for d in [0, 1, 2]:
		for fx in [false, true]:
			for is_25d in [false, true]:
				cam.begin_frame(Vector2(1920, 1080), bt.sim.arena_rect, bt.motion.player, Vector2.ZERO, is_25d)
				bt.detail = d
				bt.show_fx = fx
				var vis: Array = bt.battle_art.collect_visible_enemies(bt.sim, Rect2(0, 0, 1920, 1080), cam)
				var uids: Array[int] = []
				for ve in vis:
					uids.append(int(ve.enemy["uid"]))
				if baseline_uids.is_empty():
					baseline_uids = uids
				check(uids == baseline_uids, "A07: visible UID set identical at detail=%d fx=%s 25d=%s" % [d, fx, is_25d])
				# Verify stable sorting by (world.y, uid)
				for i in range(vis.size() - 1):
					var a = vis[i]
					var b = vis[i + 1]
					check(a.world.y < b.world.y or (a.world.y == b.world.y and int(a.enemy["uid"]) < int(b.enemy["uid"])),
						"A07: enemies stably sorted by (foot.y, uid)")
	bt.sim.event_state["pillars"] = [{"uid": 107, "alive": true, "pos": ctr + Vector2(2, 0)}]
	bt.sim.allies = [{"uid": 8000, "pos": ctr + Vector2(2, 5)}]
	bt.sim.pickups = [{"uid": 7000, "pos": ctr + Vector2(2, 10)}]
	bt.depth_cam.begin_frame(Vector2(1920, 1080), bt.sim.arena_rect, bt.motion.player, Vector2.ZERO, true)
	bt._build_frame_scene_cache(Vector2(1920, 1080))
	var layer_order: Array[int] = []
	for item in bt._frame_draw_list:
		layer_order.append(int(item["uid"]) if item is Dictionary else item.uid)
	check(layer_order == [0, 104, 105, 106, 107, 8000, 7000, 101, 102, 103],
		"A07: the character, enemies, prop, ally and pickup stay in foot-depth order including ties")
	print("A07 OK: decoupled collection & stable sort verified across 12 mode combinations (%d enemies)" % baseline_uids.size())


func _test_a08_armored_and_dedup() -> void:
	var hit_armored := {
		"path": "strength", "strength": 1.2, "knockback": Vector2.ZERO, "knockback_scale": 0.0,
		"periodic": false, "critical": false, "killer_move": false, "direction": Vector2.RIGHT
	}
	var pose := HIT_FEEDBACK.make_pose(hit_armored, 0.0, Color.WHITE)
	check(bool(pose.get("armored", false)) and (pose["recoil"] as Vector2).is_zero_approx(),
		"A08: armored/no-knockback hit produces zero fake displacement recoil")
	var bt = ui.brotato
	_start_arena("qingmao", 55, 2)
	bt.sim.enemies.clear()
	bt.sim._spawn_enemy(bt.run.arena["enemies"][0], false)
	var e: Dictionary = bt.sim.enemies[0]
	e["hp"] = 500.0
	e["max_hp"] = 500.0
	var seqs: Array[int] = []
	bt.sim.enemy_hit.connect(func(h: Dictionary) -> void: seqs.append(int(h.get("seq", 0))))
	bt.sim._report_hit(e, "moon", 10.0, false, Vector2.RIGHT, Vector2.ZERO, 0.0, {}, {"attack_id": 42})
	bt.sim._report_hit(e, "moon", 10.0, false, Vector2.RIGHT, Vector2.ZERO, 0.0, {}, {"attack_id": 42})
	check(seqs.size() == 2 and seqs[1] == seqs[0] + 1, "A08: hit events carry monotonic sequence numbers")
	check(bt.sim._hit_dedup.has("42:%d" % int(e["uid"])), "A08: duplicate attack_id+target recorded for visual dedup")
	print("A08 OK: armored zero-kick + monotonic hit seq + attack_id dedup")


func _test_a09_qingmao_six_segments() -> void:
	var segs := [
		{"id": "01-mine", "wave": 1, "seed": 202601, "move": Vector2(1, 0), "boss": false, "aim": false, "steps": 30},
		{"id": "02-wolves", "wave": 5, "seed": 202602, "move": Vector2(0, 1), "boss": false, "aim": false, "steps": 35},
		{"id": "03-ice-edge", "wave": 5, "seed": 202603, "move": Vector2(-1, 0), "boss": false, "aim": true, "steps": 30},
		{"id": "04-moon-lit", "wave": 3, "seed": 202604, "move": Vector2(0.7, -0.7), "boss": false, "aim": false, "steps": 35},
		{"id": "05-thunder-aim", "wave": 10, "seed": 202605, "move": Vector2(-0.6, 0.8), "boss": false, "aim": true, "steps": 30},
		{"id": "06-boss-stomp", "wave": 20, "seed": 202606, "move": Vector2(0, -1), "boss": true, "aim": false, "steps": 35},
	]
	for seg in segs:
		var r2d := await _run_segment(seg, false)
		var r25 := await _run_segment(seg, true)
		var same := (r2d == r25)
		check(same, "A09 [%s]: 2D vs 2.5D simulation parity (2d=%s vs 25d=%s)" % [seg["id"], str(r2d), str(r25)])
	print("A09 OK: Qingmao 6 segments deterministic 2D vs 2.5D parity verified")


func _run_segment(seg: Dictionary, is_25d: bool) -> Dictionary:
	var bt = ui.brotato
	bt.depth_25d = is_25d
	bt.detail = 2
	bt.show_fx = true
	_start_arena("qingmao", int(seg["seed"]), int(seg["wave"]))
	if bool(seg["boss"]):
		bt.sim._spawn_enemy(bt.run.arena["enemies"][0], true)
		var boss_e: Dictionary = bt.sim.enemies[bt.sim.enemies.size() - 1]
		boss_e["pos"] = bt.sim.player_pos + Vector2(110.0, -55.0)
		boss_e["attack_windup"] = 0.25
		boss_e["attack_windup_max"] = 0.42
		boss_e["active_attack"] = "stomp"
	else:
		for i in range(6):
			bt.sim._spawn_enemy(bt.run.arena["enemies"][i % bt.run.arena["enemies"].size()], false)
			var ang := TAU * float(i) / 6.0
			bt.sim.enemies[bt.sim.enemies.size() - 1]["pos"] = bt.sim.player_pos + Vector2(cos(ang), sin(ang)) * 165.0
	if str(seg["id"]) == "04-moon-lit":
		# Show flying needle bee & luminous moon blade arc symmetrically in both 2D & 2.5D captures
		var bee_tmpl := {"name": "毒针蜂", "icon": "res://art/mod/enemies/needle_bee.png", "kind": "rush", "hp": 60, "speed": 90}
		bt.sim._spawn_enemy(bee_tmpl, false)
		var bee_e: Dictionary = bt.sim.enemies[bt.sim.enemies.size() - 1]
		bee_e["pos"] = bt.sim.player_pos + Vector2(150.0, -110.0)
		bee_e["spawn_t"] = 0.0
	var hits_sig: Array[String] = []
	bt.sim.enemy_hit.connect(func(h: Dictionary) -> void:
		hits_sig.append("%d:%d:%.1f" % [int(h["target_uid"]), int(h["seq"]), float(h["damage"])])
	)
	var mv: Vector2 = seg["move"]
	var steps := int(seg["steps"])
	for s in range(steps):
		var aim_world: Vector2 = bt.sim.player_pos + Vector2(220.0, -40.0) if bool(seg["aim"]) else Vector2.ZERO
		bt.sim.step(1.0 / 60.0, mv, bool(seg["aim"]), aim_world)
	if str(seg["id"]) == "04-moon-lit" and capture:
		# Inject one visible moon-blade projectile solely for the still-frame lighting showcase
		var m_pos: Vector2 = bt.sim.player_pos + Vector2(125.0, -24.0)
		bt.sim._fire_single_proj(m_pos, Vector2(420.0, -20.0), 420.0, 0.0, 336.0, 1, Color("6ce6cd"), "moon")
	bt.motion.sync_if_needed(bt.sim)
	if capture:
		ui.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var tag := "25d" if is_25d else "2d"
		var path := "user://depth-%s-%s.png" % [tag, str(seg["id"])]
		img.save_png(path)
	return {
		"hp": snappedf(bt.sim.hp, 0.01),
		"px": snappedf(bt.sim.player_pos.x, 0.01),
		"py": snappedf(bt.sim.player_pos.y, 0.01),
		"kills": int(bt.run.wave_kills),
		"gold": int(bt.run.gold),
		"enemies": bt.sim.enemies.size(),
		"hits": hits_sig.size(),
	}


func _test_border_decor() -> void:
	var bt = ui.brotato
	var arena_rect: Rect2 = bt.sim.arena_rect
	var inner := Rect2(44.0, 44.0, arena_rect.size.x - 88.0, arena_rect.size.y - 88.0)
	var summary := []
	for arena in bt.defs.arenas:
		var aid := str(arena["id"])
		var decor: Array = bt.battle_art.border_decor_for(aid, arena_rect)
		var decor_again: Array = bt.battle_art.border_decor_for(aid, arena_rect)
		check(decor.size() >= 40 and decor.size() <= 120, "border decor count sane for %s (%d)" % [aid, decor.size()])
		check(decor == decor_again, "border decor deterministic cache for " + aid)
		var arts := {}
		var flips := {}
		var prev_y := -10000.0
		var ok_order := true
		var ok_band := true
		var ok_files := true
		for item in decor:
			var pos: Vector2 = item["pos"]
			var art := str(item["art"])
			if pos.y < prev_y:
				ok_order = false
			prev_y = pos.y
			if inner.has_point(pos):
				ok_band = false
			if not art.begins_with("res://art/mod/props/") or not FileAccess.file_exists(art):
				ok_files = false
			arts[art] = true
			flips[bool(item.get("flip_x", false))] = true
		check(ok_order, "border decor sorted by y for " + aid)
		check(ok_band, "border decor stays outside inner combat area for " + aid)
		check(ok_files, "border decor reuses existing props art for " + aid)
		check(arts.size() >= 2 and flips.size() == 2, "border decor varies art and facing for " + aid)
		summary.append("%s=%d(%d)" % [aid, decor.size(), arts.size()])
	print("BORDER OK: " + ", ".join(summary))


func _test_a10_benchmarks() -> void:
	var cases := [
		{"label": "default-detail2-normal", "detail": 2, "count": 24, "frames": 60, "budget_p95": 16.7},
		{"label": "low-detail0-fixed96", "detail": 0, "count": 96, "frames": 60, "budget_p95": 16.7},
		{"label": "stress-detail0-144", "detail": 0, "count": 144, "frames": 45, "budget_p95": 33.3},
	]
	var bt = ui.brotato
	bt.depth_25d = true
	for c in cases:
		_start_arena("qingmao", 4242, 12)
		bt.detail = int(c["detail"])
		bt.show_fx = (bt.detail > 0)
		bt.sim.enemies.clear()
		var tmpl: Dictionary = bt.run.arena["enemies"][0]
		for i in range(int(c["count"])):
			bt.sim._spawn_enemy(tmpl, false)
			bt.sim.enemies[i]["pos"] = Vector2(
				120.0 + fmod(float(i) * 97.0, bt.sim.arena_rect.size.x - 240.0),
				120.0 + fmod(float(i) * 73.0, bt.sim.arena_rect.size.y - 240.0)
			)
		var times: Array[float] = []
		for f in range(int(c["frames"])):
			var t0 := Time.get_ticks_usec()
			bt.sim.step(1.0 / 60.0, Vector2(cos(float(f) * 0.1), sin(float(f) * 0.1)), false, Vector2.ZERO)
			bt.motion.sync_if_needed(bt.sim)
			bt.depth_cam.begin_frame(Vector2(1920, 1080), bt.sim.arena_rect, bt.motion.player, Vector2.ZERO, true)
			bt.battle_art.collect_visible_enemies(bt.sim, Rect2(0, 0, 1920, 1080), bt.depth_cam)
			var dt_ms := float(Time.get_ticks_usec() - t0) / 1000.0
			times.append(dt_ms)
		times.sort()
		var p50 := times[int(times.size() * 0.50)]
		var p95 := times[mini(times.size() - 1, int(times.size() * 0.95))]
		var p99 := times[mini(times.size() - 1, int(times.size() * 0.99))]
		print("A10 [%s] enemies=%d cpu_p50=%.2fms cpu_p95=%.2fms cpu_p99=%.2fms" % [c["label"], int(c["count"]), p50, p95, p99])
		check(p95 <= float(c["budget_p95"]), "A10 [%s]: cpu p95 %.2fms <= %.1fms" % [c["label"], p95, float(c["budget_p95"])])
		check(bt.sim.enemies.size() > 0, "A10 [%s]: no entity drop/crash" % c["label"])
	# Recovery back to normal density
	_start_arena("qingmao", 4242, 1)
	check(bt.sim.enemies.size() <= ARENA_SIM.MAX_ENEMIES, "A10: recovery to normal wave density succeeds")


func _test_b01_b05_seven_arenas() -> void:
	var maps := [
		{"id": "stone_forest", "wave": 6, "seed": 3101},
		{"id": "huanglong", "wave": 6, "seed": 3102},
		{"id": "shang_arena", "wave": 6, "seed": 3103},
		{"id": "hu_immortal", "wave": 6, "seed": 3104},
		{"id": "white_bone", "wave": 4, "seed": 3105},
		{"id": "sancha", "wave": 6, "seed": 3106},
	]
	var bt = ui.brotato
	var cam := DEPTH_CAMERA.new()
	for m in maps:
		var aid: String = str(m["id"])
		var r2d := await _run_map_case(aid, int(m["seed"]), int(m["wave"]), false, 2, false)
		var r25 := await _run_map_case(aid, int(m["seed"]), int(m["wave"]), true, 2, capture)
		check(r2d == r25, "B05 [%s]: 2D vs 2.5D simulation parity (2d=%s vs 25d=%s)" % [aid, str(r2d), str(r25)])
		# Verify low-detail vs high-detail visible enemy UID set equality
		bt.motion.sync_if_needed(bt.sim)
		cam.begin_frame(Vector2(1920, 1080), bt.sim.arena_rect, bt.motion.player, Vector2.ZERO, true)
		var vis_hi: Array = bt.battle_art.collect_visible_enemies(bt.sim, Rect2(0, 0, 1920, 1080), cam)
		var uids_hi: Array[int] = []
		for ve in vis_hi:
			uids_hi.append(int(ve.enemy["uid"]))
		bt.detail = 0
		bt.show_fx = false
		var vis_lo: Array = bt.battle_art.collect_visible_enemies(bt.sim, Rect2(0, 0, 1920, 1080), cam)
		var uids_lo: Array[int] = []
		for ve in vis_lo:
			uids_lo.append(int(ve.enemy["uid"]))
		check(uids_hi == uids_lo, "B05 [%s]: low-detail visible enemy UID set matches high-detail" % aid)
		if aid == "stone_forest" and capture:
			# Low-detail screenshot comparison for B01 acceptance
			ui.queue_redraw()
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("user://depth-25d-map-stone_forest-low.png")
	print("B01-B05 OK: all 6 additional arenas parity + high/low visible UID check passed")


func _run_map_case(aid: String, seed_val: int, wave_num: int, is_25d: bool, p_detail: int, do_capture: bool) -> Dictionary:
	var bt = ui.brotato
	bt.depth_25d = is_25d
	bt.detail = p_detail
	bt.show_fx = (p_detail > 0)
	_start_arena(aid, seed_val, wave_num)
	var tmpls: Array = bt.run.arena["enemies"]
	bt.sim.enemies.clear()
	for i in range(mini(6, tmpls.size())):
		bt.sim._spawn_enemy(tmpls[i], false)
		var ang := TAU * float(i) / float(maxi(1, mini(6, tmpls.size())))
		var e: Dictionary = bt.sim.enemies[bt.sim.enemies.size() - 1]
		e["pos"] = bt.sim.player_pos + Vector2(cos(ang), sin(ang)) * 175.0
		e["spawn_t"] = 0.0
	# Representative per-map hazard / event visuals (injected symmetrically in 2D & 2.5D)
	var st: Dictionary = bt.sim.event_state
	var ctr: Vector2 = bt.sim.player_pos
	match aid:
		"stone_forest":
			st["hazards"] = [{"kind": "rock_warn", "pos": ctr + Vector2(120, -40), "radius": 84.0, "left": 1.2, "tick": 0.0}]
		"huanglong":
			st["sub_sites"] = [{"kind": "raft", "title": "金光夺宝竹筏(2秒)", "pos": ctr + Vector2(150, 90), "radius": 65.0, "hold": 0.8, "need": 2.0, "done": false}]
		"shang_arena":
			st["shang_bounty"] = {"state": "active", "hold": 0.0, "kills": 2, "left": 9.5, "pos": ctr}
		"hu_immortal":
			st["gutstones"] = [{"pos": ctr + Vector2(-110, 40), "hold": 0.0, "done": false}, {"pos": ctr + Vector2(110, 40), "hold": 0.0, "done": false}]
		"white_bone":
			st["sub_sites"] = [{"kind": "milk_spring", "title": "白骨奶泉", "pos": ctr + Vector2(-140, -60), "radius": 62.0, "hold": 0.4, "need": 1.0, "done": false}]
			st["hazards"] = [{"kind": "bone_spike", "pos": ctr + Vector2(120, 40), "radius": 72.0, "left": 1.4, "tick": 0.0}]
		"sancha":
			st["hazards"] = [{"kind": "thunder_zone", "pos": ctr + Vector2(115, -55), "radius": 78.0, "left": 8.0, "tick": 0.0}]
	for s in range(20):
		bt.sim.step(1.0 / 60.0, Vector2(0.5, -0.2), false, Vector2.ZERO)
	if do_capture:
		var m_pos: Vector2 = bt.sim.player_pos + Vector2(95.0, -30.0)
		bt.sim._fire_single_proj(m_pos, Vector2.RIGHT, 400.0, 0.0, 320.0, 1, Color("6ce6cd"), "moon")
	bt.motion.sync_if_needed(bt.sim)
	if do_capture:
		ui.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://depth-25d-map-%s.png" % aid)
	return {
		"hp": snappedf(bt.sim.hp, 0.01),
		"px": snappedf(bt.sim.player_pos.x, 0.01),
		"py": snappedf(bt.sim.player_pos.y, 0.01),
		"kills": int(bt.run.wave_kills),
		"gold": int(bt.run.gold),
		"enemies": bt.sim.enemies.size(),
	}
