extends SceneTree

# Use a real rendering device, for example
# godot --path . --script res://tools/benchmark_motion.gd -- 120 0
# godot --path . --script res://tools/benchmark_motion.gd -- 120 144
# A zero population tracks uninterrupted motion. A positive one stresses
# volleys and hit effects, where hitstop intentionally repeats positions.

const Main = preload("res://app/main.tscn")
const Run = preload("res://rules/brotato/run_state.gd")
const Arena = preload("res://rules/brotato/arena_sim.gd")
const WOLF := "res://art/mod/enemies/bold_lightning_wolf.png"

var ui
var paths := Arena.HIT_FEEDBACK.PROFILES.keys()
var steps := 0
var paints := 0
var population := 0


func _initialize() -> void:
	call_deferred("_run")


func _on_draw() -> void:
	paints += 1


func _before_physics() -> void:
	ui.paused = false
	var sim: Arena = ui.brotato.sim
	steps += 1
	# Coasting at 200 px/s after the ordinary deceleration, without input.
	sim.player_vel = Vector2(200.0 + 3400.0 / Engine.physics_ticks_per_second, 0)
	if population == 0:
		return
	sim.invuln_timer = 99.0
	if steps % 12 == 0:
		var path: String = paths[(steps / 12) % paths.size()]
		sim._pulse_aoe(sim.player_pos, 490.0, 1.0, sim.run.path_color(path), path)
	for i in range(80 - sim.projectiles.size()):
		var heading := Vector2.RIGHT.rotated(float(steps * 5 + i) * 0.719)
		var path: String = paths[(steps + i) % paths.size()]
		# Keep the pressure ring stable instead of steadily pushing every target away.
		sim._fire_single_proj(sim.player_pos, heading, 960.0, 1.0, 400.0, 1, Color.WHITE, path,
			0.0, 0, 0.0, "", false, 0.0)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Motion benchmark needs a rendering window.")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var rate := clampi(int(args[0]), 30, 360) if not args.is_empty() else 120
	population = clampi(int(args[1]), 0, 240) if args.size() > 1 else 0
	ui = Main.instantiate()
	root.add_child(ui)
	ui.combat_audio.enabled = false
	ui.set_process_input(false)
	var bt = ui.brotato
	bt.detail = 2
	bt.show_fx = true
	bt.run = Run.new(bt.catalog, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 73)
	bt.run.weapons.clear()
	bt.run.auto_cast_km = false
	bt._begin_wave()
	var sim: Arena = bt.sim
	sim.spawn_acc = -999.0
	sim.player_pos = Vector2(510, 470)
	sim.event_state["pillars"].clear()
	for i in maxi(population, 1):
		sim._spawn_enemy({"hp": 200000, "speed": 0.0, "icon": WOLF, "attacks": []}, false)
		var angle := TAU * float(i % 24) / 24.0
		var offset := Vector2.from_angle(angle) * (100.0 + float(i / 24) * 54.0)
		sim.enemies[i]["pos"] = sim.player_pos + (offset if population > 0 else Vector2(210, 140))
		sim.enemies[i]["spawn_t"] = 0.0
	var probe := {}
	if population == 0:
		sim._fire_single_proj(Vector2(110, 310), Vector2.RIGHT, 396, 1, 1480.0, 0, Color.WHITE, "moon")
		probe = sim.projectiles[0]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = rate
	physics_frame.connect(_before_physics)
	ui.draw.connect(_on_draw)
	while steps < 30:
		await RenderingServer.frame_post_draw

	var times: Array[int] = []
	var repeated_draw := 0
	var repeated_player := 0
	var repeated_shot := 0
	var last_paints := paints
	var first_paints := paints
	var first_step := steps
	var player: Vector2 = bt.motion.player
	var shot: Vector2 = bt.motion.position(probe) if population == 0 else Vector2.ZERO
	var start := Time.get_ticks_usec()
	var previous := start
	while previous - start < 2000000:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append(now - previous)
		previous = now
		if last_paints == paints:
			repeated_draw += 1
		last_paints = paints
		if population == 0:
			var next_shot: Vector2 = bt.motion.position(probe)
			repeated_player += int(player.is_equal_approx(bt.motion.player))
			repeated_shot += int(shot.is_equal_approx(next_shot))
			player = bt.motion.player
			shot = next_shot
	physics_frame.disconnect(_before_physics)
	times.sort()
	var seconds := (previous - start) / 1000000.0
	print("MOTION target=", rate, " enemies=", sim.enemies.size(), " frames=", times.size(),
		" fps=", snappedf(times.size() / seconds, 0.01), " draws/s=", snappedf((paints - first_paints) / seconds, 0.01),
		" repeated_draw=", repeated_draw, " ticks=", steps - first_step,
		" frame_us p50=", times[times.size() / 2], " p95=", times[int(times.size() * 0.95)],
		" p99=", times[int(times.size() * 0.99)])
	if population == 0:
		print("Repeated positions player=", repeated_player, " shot=", repeated_shot)
	ui.queue_free()
	await process_frame
	quit()
