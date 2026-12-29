extends SceneTree

const Main = preload("res://app/main.tscn")
const BrotatoUI = preload("res://app/brotato_ui.gd")
const Outro = preload("res://app/wave_outro.gd")
const Save = preload("res://adapters/save.gd")

var ui
var failures := 0
var checks := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)


func _initialize() -> void:
	call_deferred("_run")


func _settle() -> void:
	ui.queue_redraw()
	await process_frame
	await process_frame


func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = code
	ui._input(ev)


func _wave(hero := 1):
	var game = ui.brotato
	ui.paused = false
	game.start_new_run(hero, 0, 0, 8117)
	if game.phase_tag() == "awaken":
		game.on_action("awk_confirm")
	ui._process(1.0)
	game.sim.time_left = 0.0
	return game.sim


func _finish_with_enemies() -> void:
	var sim = _wave()
	# Offset the player from the viewport center. With 480 units of reach,
	# distances 30, 120, 270, 480 must be hit at 1/4, 1/2, 3/4, 1 of the sweep.
	sim.player_pos = Vector2(430, 650)
	var offsets := [Vector2(50, 0), Vector2(0, -140), Vector2(-156, 0),
		Vector2(0, 290), Vector2(500, 0)]
	var roster: Array = sim.run.arena.enemies
	for i in offsets.size():
		sim._spawn_enemy(roster[i % roster.size()], i == 2)
		var enemy: Dictionary = sim.enemies.back()
		enemy.pos = sim.player_pos + offsets[i]
		enemy.speed = 0.0
		enemy.spawn_t = 0.0
		enemy.radius = 36.0 if i == 2 else 20.0
	sim._spawn_pickup(sim.player_pos + Vector2(270, -130), "gold", ceili(sim.run.xp_next / 2.4))
	sim._fire_enemy_volley(sim.enemies[4], "aimed", Vector2.LEFT)
	sim._fire_single_proj(sim.player_pos + Vector2(-75, 150), Vector2.LEFT, 300, 5, 220, 0, Color.WHITE, "moon")
	ui._physics_process(1.0 / 60.0)


func _frame(label: String) -> Image:
	await _settle()
	if "--capture" not in OS.get_cmdline_user_args():
		return null
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(not image.is_empty() and image.save_png("user://outro-%s.png" % label) == OK, "capture " + label)
	return image


func _test_wave_outro() -> void:
	# Step the presentation clock explicitly so rendering speed cannot change
	# the contact order or skip the short hold in a capture.
	ui.set_process(false)
	var game = ui.brotato
	game.depth_25d = true
	_finish_with_enemies()
	var outro = game.wave_outro
	check(outro != null and game.phase_tag() == "levelup" and ui._screen_tag() == "wave",
		"wave settles immediately, but the arena stays on screen")
	if outro == null:
		return
	var settled: Dictionary = game.run.snapshot()
	var state: int = game.run.rng.state
	var saved: Dictionary = Save.read_data(ui.save_path)
	check(saved.phase == "levelup" and not saved.has("battle"), "autosave is already at the destination")
	check(game.sim.enemies.is_empty() and game.sim.pickups.is_empty() and outro.enemies.size() == 5
		and outro.pickups.size() == 1 and outro.projectiles.size() == 1 and outro.enemy_shots.size() == 1,
		"discarded combat objects survive only in the presentation")
	var held := await _frame("01-freeze")
	var frozen_time: float = game.motion.time
	_key(KEY_1)
	var move := InputEventMouseMotion.new()
	move.position = Vector2(ui.vp_size().x * 0.5 - 140, 62)
	ui._input(move)
	ui._process(Outro.FREEZE * 0.8)
	var still := await _frame("02-hold")
	check(game.motion.time == frozen_time and game.battle_art.visible_enemies().size() == 5
		and ui.buttons.is_empty() and game.run.snapshot() == settled, "held arena ignores accidental picks")
	if held != null:
		check(held.get_data() == still.get_data(), "freeze frames are identical")
	var expected := [4, 2, 1, 0]
	for i in expected.size():
		var contact := Outro.FREEZE + Outro.SWEEP * 0.25 * (i + 1)
		ui._process(contact - outro.elapsed - 0.001)
		check(outro.enemies.size() == (5 if i == 0 else expected[i - 1]), "no early contact %d" % i)
		ui._process(0.061)
		check(outro.enemies.size() == expected[i] and not ui.transition.active and outro.cover_opacity() == 0.0,
			"accelerating contact at the hitbox edge %d" % i)
		await _frame("03-sweep-%d" % i)
		if i == 1:
			check(outro.enemies[0].uid == outro.bodies[3].uid and outro.death_progress(outro.bodies[2].uid) > 0,
				"equal edge distances hit together regardless of size or direction")
	ui._process(outro.duration - outro.elapsed - Outro.COVER * 0.5)
	await _frame("04-cover")
	check(game.battle_art.visible_enemies().is_empty() and is_equal_approx(outro.cover_opacity(), 0.5)
		and not ui.transition.active, "all deaths finish before the ink cover")
	ui._process(1.0)
	var ink := await _frame("05-ink")
	check(game.wave_outro == null and ui.transition.active and ui.transition.from_tag == "wave"
		and ui.transition.to_tag == "levelup" and ui.transition.reveal() == 0.0
		and ui.transition.duration > ui.transition.FULL_DURATION, "even a long frame starts a covered, slower reveal")
	if ink != null:
		check(ink.get_pixelv(ink.get_size() / 2) == ink.get_pixel(0, 0), "no destination leaking through the center")
	check(ui.buttons.is_empty(), "hidden destination clears buttons while fully inked")
	_key(KEY_1)
	check(game.phase_tag() == "levelup" and game.run.snapshot() == settled,
		"hotkey 1 does not pick a hidden upgrade during full ink hold")
	check(ui.transition.caption_opacity() == 0.0, "no hard cut to the wave caption")
	ui._process(0.16)
	await _frame("05-caption")
	check(ui.transition.caption_opacity() == 1.0 and ui.transition.reveal() == 0.0,
		"wave caption fades in before the destination is revealed")
	# Render the opening and closing edges too: a single mid-reveal capture
	# cannot catch inverted ink sectors at very small or large radii.
	for i in 45:
		ui._process(1.0 / 60.0)
		await process_frame
		if i == 18:
			await _frame("06-reveal")
	check(not ui.transition.active and game.run.snapshot() == settled and game.run.rng.state == state,
		"presentation does not repeat settlement or consume gameplay randomness")
	ui.transition.enabled = false
	_finish_with_enemies()
	check(game.wave_outro == null and game.run.snapshot() == settled and game.run.rng.state == state,
		"disabled and animated waves produce the same rewards, offers and RNG")
	ui.transition.enabled = true

	game.depth_25d = false
	game.show_fx = false
	_finish_with_enemies()
	check(game.wave_outro.duration < outro.duration, "reduced outro is shorter")
	ui._process(game.wave_outro.duration * 0.5)
	await _frame("07-flat-reduced")
	check(game.wave_outro.enemies.size() < 5 and not game.wave_outro.enemies.is_empty(),
		"reduced flat view keeps the outward sequence")
	ui.art.enabled = false
	await _settle()
	ui.art.enabled = true
	_key(KEY_F9)
	check(game.wave_outro == null and game.phase_tag() == "levelup", "loading cancels the frozen arena")
	_wave()
	game.step_wave(ui)
	check(game.wave_outro.duration < 0.4 and game.phase_tag() == "shop", "empty arena skips the sweep")
	ui._process(1.0)
	check(ui.transition.to_tag == "shop" and ui.transition.reduced and ui.transition.duration <= 0.4,
		"reduced shop reveal after an empty wave")
	game.show_fx = true
	var sim = _wave()
	sim._spawn_enemy(sim.run.arena.enemies[0], false)
	sim.enemies[0].pos = sim.player_pos + Vector2(900, 0)
	game.step_wave(ui)
	ui._process(2.0 * Outro.FREEZE + 0.001)
	check(game.wave_outro.enemies.is_empty() and game.wave_outro.cover_opacity() == 0.0,
		"one distant survivor does not leave the screen still for an entire sweep")
	_key(KEY_F1)
	ui._process(0.01)
	check(game.wave_outro == null and game.tut_ui.tutorial_open, "tutorial interrupts the outro")
	_key(KEY_F1)
	_wave()
	game.run.wave = game.run.max_waves
	game.step_wave(ui)
	_key(KEY_R)
	check(game.phase_tag() == "victory" and game.wave_outro != null, "final wave holds victory without retrying")
	ui._process(1.0)
	check(ui.transition.to_tag == "victory" and ui.transition.badge == "胜", "victory follows the hold")
	ui._process(ui.transition.duration * 0.55)
	check(ui.transition.caption_opacity() == 0 and ui.transition.badge_opacity() > 0, "victory seal fades last")
	_wave()._resolve_player_death()
	game.step_wave(ui)
	check(game.phase_tag() == "defeat" and game.wave_outro == null, "defeat never clears the enemy field")
	_wave(0)._resolve_player_death()
	game.step_wave(ui)
	check(game.phase_tag() == "wave" and game.wave_outro == null and game.run.cicada_uses == 1,
		"rewind never starts an outro")
	ui._process(0.01)
	check(ui.transition.active and ui.transition.style == "shutter" and ui.transition.to_tag == "wave",
		"cicada rewind triggers shutter transition even within wave phase")
	ui.transition.advance(10.0)

	# Same-phase F9 load triggers a transition via transition_epoch
	game.phase = BrotatoUI.Phase.SHOP
	await _settle()
	ui.transition.advance(10.0)
	check(game.save_run(ui.save_path), "save shop state for same-phase load")
	_key(KEY_F9)
	ui._process(0.01)
	check(ui.transition.active and ui.transition.style == "scroll" and ui.transition.to_tag == "shop",
		"same-phase F9 load triggers scroll transition")
	ui.transition.advance(10.0)


func _run() -> void:
	ui = Main.instantiate()
	root.add_child(ui)
	ui.set_physics_process(false)
	ui.set_process_input(false)
	ui.save_path = "user://transition-%d.tmp" % OS.get_process_id()
	ui.bgm_player.enabled = false
	ui.combat_audio.enabled = false
	await _settle()

	var command_disabled := "--no-transitions" in OS.get_cmdline_user_args()
	check(not ui.transition.active, "title idle has no transition")
	check(ui.transition.enabled == not command_disabled, "command line transition switch")
	if command_disabled:
		ui.brotato.start_setup()
		await _settle()
		check(not ui.transition.active, "command line switch skips transition")
		_finish_with_enemies()
		check(ui.brotato.wave_outro == null and ui._screen_tag() == "levelup", "command line skips the wave outro")
		DirAccess.remove_absolute(ui.save_path)
		print("TRANSITIONS checks=%d failures=%d" % [checks, failures])
		quit(0 if failures == 0 else 1)
		return

	ui.transition.begin("none", "probe", {"title": "probe"})
	check(ui.transition.active and ui.transition.reveal() == 0.0, "transition begins covered")
	var stable_a = load("res://app/phase_transition.gd").new()
	var stable_b = load("res://app/phase_transition.gd").new()
	stable_a.begin("wave", "shop", {"wave": 3})
	stable_b.begin("wave", "shop", {"wave": 3})
	check(stable_a.seed_value == stable_b.seed_value and stable_a._edge == stable_b._edge,
		"same phase and wave produce deterministic brush jitter")
	ui.transition.advance(10.0)
	check(not ui.transition.active and ui.transition.progress() == 1.0, "probe transition ends")

	ui.brotato.start_setup()
	await _settle()
	check(ui.transition.active, "setup transition starts")
	check(ui.transition.style == "scroll", "setup uses scroll")
	check(ui.transition.from_tag == "none" and ui.transition.to_tag == "setup", "setup tags")
	check(ui.transition.reveal() < 0.6, "cut is covered")
	check(ui.transition.title == "出征台", "setup caption")
	var p0: float = ui.transition.progress()
	ui.transition.advance(0.2)
	check(ui.transition.progress() > p0, "progress advances")
	ui.transition.advance(10.0)
	check(not ui.transition.active, "transition ends")

	ui.brotato.start_setup()
	await _settle()
	check(not ui.transition.active, "same phase does not retrigger")

	ui.brotato.start_new_run(0, 0, 0, 42)
	await _settle()
	check(ui.transition.active, "run start transition")
	var tag: String = ui.transition.to_tag
	check(tag in ["awaken", "wave"], "run start target tag")
	if tag == "wave":
		check(ui.transition.style == "shutter", "wave uses shutter")
		check(ui.transition.title.begins_with("第"), "wave caption")
		check(not ui.transition.subtitle.is_empty(), "wave subtitle")
	else:
		check(ui.transition.style == "bloom", "awaken uses bloom")
	ui.transition.advance(10.0)

	ui.brotato.phase = BrotatoUI.Phase.SHOP
	await _settle()
	check(ui.transition.active, "shop transition starts")
	check(ui.transition.style == "scroll", "shop uses scroll")
	check(ui.transition.to_tag == "shop", "shop tag")
	check(ui.transition.subtitle.contains("波后 · 波间整备"), "wave to shop subtitle includes wave number")
	ui.transition.advance(10.0)

	ui.brotato.phase = BrotatoUI.Phase.LEVELUP
	await _settle()
	ui.transition.advance(10.0)
	ui.brotato.phase = BrotatoUI.Phase.SHOP
	await _settle()
	check(ui.transition.subtitle == "波间整备", "levelup to shop subtitle is concise")
	ui.transition.advance(10.0)

	# Shutter full sweep (r: 0 -> 1) rendered without degenerate polygon errors
	ui.brotato.phase = BrotatoUI.Phase.WAVE
	await _settle()
	check(ui.transition.style == "shutter", "shop to wave uses shutter")
	for step_i in range(42):
		ui.transition.advance(1.0 / 60.0)
		await _settle()
	check(not ui.transition.active, "shutter sweep completes cleanly")

	# Light vs dark theme text color contrast switch
	var pt = load("res://app/phase_transition.gd").new()
	pt.begin("none", "setup", {"paper": Color("efe6d2")})
	check(pt._text_color() == Color("efe6d2"), "light paper keeps light theme color")
	pt.begin("none", "setup", {"paper": Color("1a2228")})
	check(pt._text_color() == Color("efe6d2"), "dark paper falls back to readable cream text")

	# graphics.cfg [ui] transitions persistence round-trip
	var had_cfg := FileAccess.file_exists(ui.GRAPHICS_PATH)
	var old_cfg_text := FileAccess.get_file_as_string(ui.GRAPHICS_PATH) if had_cfg else ""
	ui.transitions_enabled = false
	ui._save_graphics()
	ui.transitions_enabled = true
	ui.transition.enabled = true
	ui._load_graphics()
	check(not ui.transitions_enabled and not ui.transition.enabled,
		"graphics.cfg [ui] transitions=false persists across reload")
	if had_cfg:
		var f := FileAccess.open(ui.GRAPHICS_PATH, FileAccess.WRITE)
		if f != null:
			f.store_string(old_cfg_text)
			f.close()
	else:
		DirAccess.remove_absolute(ui.GRAPHICS_PATH)
	ui.transitions_enabled = true
	ui.transition.enabled = true

	ui.brotato.phase = BrotatoUI.Phase.VICTORY
	await _settle()
	check(ui.transition.style == "veil", "victory uses veil")
	check(ui.transition.badge == "胜", "victory badge")
	ui.transition.t = ui.transition.duration * 0.46
	check(ui.transition.caption_opacity() < 0.01 and ui.transition.badge_opacity() > 0.01,
		"victory seal remains after caption fade")
	ui.transition.t = ui.transition.duration * 0.85
	check(ui.transition.badge_opacity() > 0.01, "victory seal persists until near the end of veil")
	ui.transition.advance(10.0)

	ui.brotato.show_fx = false
	ui.brotato.phase = BrotatoUI.Phase.DEFEAT
	await _settle()
	check(ui.transition.reduced, "reduced when fx off")
	check(ui.transition.duration <= 0.4, "reduced duration shorter")
	check(ui.transition.badge == "败", "defeat badge")
	ui.transition.advance(10.0)
	ui.brotato.show_fx = true

	ui.transition.enabled = false
	ui.brotato.phase = BrotatoUI.Phase.SETUP
	await _settle()
	check(not ui.transition.active, "disabled skips transition")
	ui.transition.enabled = true

	ui.brotato.heroes.opened = true
	await _settle()
	check(ui.transition.active and ui.transition.to_tag == "gallery", "gallery transition")
	check(ui.transition.title == "蛊师列传", "gallery caption")
	ui.brotato.phase = BrotatoUI.Phase.SHOP
	await _settle()
	check(ui.transition.active and ui._last_screen_tag == "shop|gallery",
		"underlying phase change preserves gallery entrance")
	ui.transition.advance(10.0)
	ui.brotato.heroes.opened = false
	await _settle()
	check(ui.transition.active and ui.transition.from_tag == "gallery", "gallery close transition")
	ui.transition.advance(10.0)

	ui.brotato.phase = BrotatoUI.Phase.NONE
	await _settle()
	check(ui.transition.style == "veil", "title uses veil")
	check(ui.transition.title == "蛊界", "title caption")
	ui.transition.advance(10.0)
	check(not ui.transition.active, "title transition ends")

	# Hub / Meta / Dungeon transition mappings
	ui.hub.enter(ui.brotato, ui.combat_audio)
	await _settle()
	check(ui.transition.active and ui.transition.style == "scroll" and ui.transition.to_tag == "hub",
		"hub uses scroll transition")
	check(ui.transition.title == "青茅大厅", "hub caption")
	ui.transition.advance(10.0)

	ui.brotato.meta_ui.open(0)
	await _settle()
	check(ui.transition.active and ui.transition.style == "bloom" and ui.transition.to_tag == "meta",
		"meta UI uses bloom transition")
	check(ui.transition.title == "宿命传承", "meta caption")
	ui.transition.advance(10.0)
	ui.brotato.meta_ui.close()
	await _settle()
	check(ui.transition.active and ui.transition.from_tag == "meta" and ui.transition.to_tag == "hub",
		"closing meta UI returns to hub with scroll")
	ui.transition.advance(10.0)

	ui.hub.exit()
	ui.dungeon.start(ui.brotato, "qingmao", ui.combat_audio)
	await _settle()
	check(ui.transition.active and ui.transition.style == "shutter" and ui.transition.to_tag == "dungeon",
		"dungeon uses shutter transition")
	check(ui.transition.title == "秘境地牢", "dungeon caption")
	ui.transition.advance(10.0)

	ui.dungeon.phase = "victory"
	await _settle()
	check(ui.transition.active and ui.transition.style == "veil" and ui.transition.to_tag == "dungeon_victory"
		and ui.transition.badge == "胜", "dungeon victory uses veil with win seal")
	ui.transition.advance(10.0)

	ui.dungeon.phase = "defeat"
	await _settle()
	check(ui.transition.active and ui.transition.style == "veil" and ui.transition.to_tag == "dungeon_defeat"
		and ui.transition.badge == "败", "dungeon defeat uses veil with lose seal")
	ui.transition.advance(10.0)
	ui.dungeon.exit()
	await _settle()
	ui.transition.advance(10.0)

	await _test_wave_outro()
	DirAccess.remove_absolute(ui.save_path)

	print("TRANSITIONS checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
