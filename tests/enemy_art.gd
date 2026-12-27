extends SceneTree

const Arena = preload("res://rules/brotato/arena_sim.gd")
const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const Art = preload("res://app/battle_art.gd")
const Frames = preload("res://tools/enemy_frames.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	var loader := Frames.new()
	var specs := loader.load_catalog()
	for issue in loader.errors:
		printerr(issue)
	check(loader.errors.is_empty(), "every arena enemy has an original strip")
	var art := Art.new()
	check(art._rows.size() == specs.size() and specs.size() > 0, "atlas covers the art catalog")
	for id: String in specs:
		var icon := Art.ENEMY_ROOT + id + ".png"
		var row: Dictionary = art._rows.get(icon, {})
		check(int(row.get("attack_frame", -1)) == int(specs[id].get("attack_frame", -1)),
			id + " uses the authored attack frame")
	_test_attack_frames(art)
	print("ENEMY_ART checks=", checks, " failures=", failures)
	quit(int(failures > 0))


func _sample_enemy_pose(art: Art, sim: Arena, is_25d: bool) -> Art.VisibleEnemy:
	var sample_time := art.motion.time
	var enemy := art.collect_visible_enemies(sim, sim.arena_rect, Vector2.ZERO)[0]
	art.motion.time = sample_time
	art._prepare_enemy_pose(enemy, is_25d)
	return enemy


func _test_attack_frames(art: Art) -> void:
	var defs := Catalog.new()
	if not defs.load_all():
		check(false, "battle catalog loads")
		return
	var run := Run.new(defs, "character_ri_fang_yuan_proto", "", "shang_arena", 412)
	var sim := Arena.new(run)
	var strike_icon := Art.ENEMY_ROOT + "wei_yang.png"
	sim._spawn_enemy({"icon": strike_icon, "attacks": ["lunge"]}, false)
	var enemy: Dictionary = sim.enemies.back()
	enemy["spawn_t"] = 0.0
	enemy["pos"] = sim.player_pos + Vector2(150.0, 0.0)
	enemy["vel"] = Vector2.LEFT * float(enemy["speed"])
	art.motion.player = sim.player_pos
	art.motion.time = (PI * 0.5 - int(enemy["uid"]) * 2.297) / (9.0 * PI)
	check(_sample_enemy_pose(art, sim, false).frame == 0, "walking never selects the strike frame")
	art.motion.time += PI / (9.0 * PI)
	check(_sample_enemy_pose(art, sim, true).frame == 2, "walking uses the step frame")

	const DT := 1.0 / 60.0
	enemy["attack_cd"] = 0.0
	sim.elapsed = 1.0
	sim._enemy_attack_velocity(enemy, sim.player_pos, 1.0, DT)
	art.motion.time = sim.elapsed
	check(enemy.attack_windup > 0.0 and _sample_enemy_pose(art, sim, false).frame == 0,
		"lunge telegraph keeps the guard pose")
	for tick in 25:
		if float(enemy.attack_windup) <= 0.0:
			break
		sim.elapsed += DT
		sim._enemy_attack_velocity(enemy, sim.player_pos, 1.0, DT)
	art.motion.time = sim.elapsed
	var strike := _sample_enemy_pose(art, sim, true)
	check(enemy.charge_t > 0.0 and strike.frame == 1 and strike.facing_left, "lunge release uses its aimed strike")
	art.motion.time += Art.ATTACK_POSE_SECONDS + DT
	check(_sample_enemy_pose(art, sim, false).frame != 1, "strike ends after the display interval")

	enemy["charge_t"] = 0.0
	enemy["attack_windup"] = 0.0
	enemy["attack_cd"] = 0.0
	enemy["attacks"] = ["aimed"]
	sim.elapsed += 1.0
	sim._enemy_attack_velocity(enemy, sim.player_pos, 1.0, DT)
	art.motion.time = sim.elapsed
	check(sim.enemy_shots.size() == 1 and _sample_enemy_pose(art, sim, false).frame == 1,
		"ranged attack frame accompanies a real projectile")

	enemy["icon"] = Art.ENEMY_ROOT + "arena_brawler.png"
	enemy["attacks"] = []
	enemy["pos"] = sim.player_pos + Vector2(25.0, 0.0)
	sim.elapsed += 1.0
	sim._tick_enemies(DT)
	art.motion.time = sim.elapsed
	check(is_equal_approx(float(enemy.attack_pose_at), sim.elapsed) and _sample_enemy_pose(art, sim, true).frame == 1,
		"contact striker shows its punch at the contact event")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)
