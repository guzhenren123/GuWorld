extends RefCounted

# 南疆问道 · 闯关清剿与传送门模拟（独立于秘境守擂波次逻辑）

const RUN_STATE = preload("res://rules/brotato/run_state.gd")
const ARENA_SIM = preload("res://rules/brotato/arena_sim.gd")
const ENEMY_AI = preload("res://rules/brotato/enemy_ai.gd")
const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")
const DUNGEON_STATE = preload("res://rules/dungeon/dungeon_state.gd")

const PORTAL_INTERACT_RADIUS := 152.0
const PORTAL_COLLISION_RADIUS := 54.0

var run
var state := DUNGEON_STATE.new()
var sim

var spawn_left := 0
var elites_left := 0
var boss_pending := false
var spawn_acc := 0.0
var spawn_interval := 0.55
var max_alive := 10
var near_portal_idx := -1
var room_banner := ""
var room_banner_timer := 0.0
var campaign_won := false
var player_dead := false


func start_expedition(defs, char_id: String, weapon_id: String, start_arena_id: String,
		difficulty_id: String, seed_val: int, combat_audio = null) -> void:
	state = DUNGEON_STATE.new()
	var rng_init := RandomNumberGenerator.new()
	rng_init.seed = seed_val
	state.init_expedition(start_arena_id, rng_init)
	run = RUN_STATE.new(defs, char_id, weapon_id, state.arena_id, seed_val, difficulty_id)
	run.awakening_pending = false
	campaign_won = false
	player_dead = false
	enter_current_room(combat_audio)


func enter_current_room(combat_audio = null) -> void:
	run.arena_id = state.arena_id
	run.arena = run.defs.arenas_by_id.get(state.arena_id, run.arena)
	run.wave = state.effective_wave_index()

	sim = ARENA_SIM.new(run, ARENA_SIM.Start.NEW_WAVE)
	sim.external_spawner = true
	sim.km_channel_enabled = true
	sim.player_pos = Vector2(ARENA_SIM.HALF.x, ARENA_SIM.ARENA_SIZE.y * 0.72)
	sim.facing_dir = Vector2.UP
	sim.event_state["major_active"] = false
	sim.event_state.erase("bounty")

	if combat_audio != null:
		combat_audio.bind_arena(sim)

	var diff: Dictionary = DIFFICULTY.profile(str(run.difficulty_id))
	var quota: Dictionary = state.room_quota(diff)
	spawn_left = int(quota["total"])
	elites_left = int(quota["elites"])
	boss_pending = bool(quota["has_boss"])
	spawn_interval = float(quota["spawn_interval"])
	max_alive = int(quota["max_alive"])
	spawn_acc = 0.0
	near_portal_idx = -1
	state.room_cleared = false
	state.next_portals.clear()

	if spawn_left <= 0 and not boss_pending:
		# 安全休整房：回血 + 少量补给元石，直接开启北侧分支门
		var mhp: float = float(sim.cached_stats.get("max_hp", 15))
		sim.hp = minf(mhp, sim.hp + ceilf(mhp * 0.25))
		run.gold += state.clear_gold_reward()
		_mark_room_cleared("安全休整 · 气血已恢复，请往北门按 F 择路")
	else:
		var opener := mini(spawn_left, 4)
		for _i in range(opener):
			_spawn_one_regular()
		if boss_pending:
			_spawn_chapter_boss()
		room_banner = "第 %d 章 · 第 %d/%d 房 · %s" % [
			state.chapter, state.room, DUNGEON_STATE.ROOMS_PER_CHAPTER, str(state.room_info()["name"])
		]
		room_banner_timer = 2.6


func remaining_enemies() -> int:
	if sim == null:
		return 0
	return sim.enemies.size() + spawn_left + (1 if boss_pending else 0)


func step(dt: float, move_vec: Vector2, aim_on: bool, world_aim: Vector2,
		dash_pressed: bool = false, right_world: Vector2 = Vector2.INF) -> void:
	if sim == null or campaign_won or player_dead:
		return
	var sdt := minf(0.05, maxf(0.0, dt))
	if room_banner_timer > 0.0:
		room_banner_timer = maxf(0.0, room_banner_timer - sdt)

	if right_world.is_finite():
		sim.trigger_right_skill(right_world)
	sim.step(sdt, move_vec, aim_on, world_aim, dash_pressed)

	if sim.player_dead:
		var rewound = sim.rewind_with_cicada()
		if rewound != null:
			sim = rewound
			sim.external_spawner = true
			room_banner = "春秋蝉逆流 · 重返本房开场"
			room_banner_timer = 2.4
			return
		player_dead = true
		return

	if not state.room_cleared:
		_tick_spawner(sdt)
		if spawn_left <= 0 and not boss_pending and sim.enemies.is_empty():
			_on_combat_room_cleared()
	else:
		_update_portal_proximity_and_collision()


func _tick_spawner(dt: float) -> void:
	if spawn_left <= 0 and not boss_pending:
		return
	spawn_acc += dt
	while spawn_acc >= spawn_interval and spawn_left > 0 and sim.enemies.size() < max_alive:
		spawn_acc -= spawn_interval
		_spawn_one_regular()
	if boss_pending and sim.enemies.size() < max_alive:
		_spawn_chapter_boss()


func _spawn_one_regular() -> void:
	var roster: Array = run.arena.get("enemies", [])
	if roster.is_empty() or spawn_left <= 0:
		spawn_left = 0
		return
	spawn_left -= 1
	var tmpl: Dictionary = {}
	if elites_left > 0:
		elites_left -= 1
		for item in roster:
			if str(item.get("kind", "")) == "elite":
				tmpl = (item as Dictionary).duplicate(true)
				break
		if tmpl.is_empty():
			tmpl = (roster[roster.size() - 1] as Dictionary).duplicate(true)
			tmpl["kind"] = "elite"
	else:
		tmpl = (roster[run.rng.randi_range(0, roster.size() - 1)] as Dictionary).duplicate(true)
	ENEMY_AI.spawn_enemy(sim, tmpl, false)


func _spawn_chapter_boss() -> void:
	var roster: Array = run.arena.get("enemies", [])
	if roster.is_empty():
		boss_pending = false
		return
	boss_pending = false
	var b_tmpl := {
		"name": str(run.arena.get("boss", "荒兽首领")),
		"icon": str(run.arena.get("boss_icon", roster[0].get("icon", ""))),
		"kind": "boss",
		"attacks": run.arena.get("boss_attacks", ENEMY_AI.ENEMY_ATTACKS["boss"]),
		"hp": state.boss_hp_for_chapter(),
		"speed": 98.0,
	}
	ENEMY_AI.spawn_enemy(sim, b_tmpl, true)


func _on_combat_room_cleared() -> void:
	ARENA_SIM.PICKUPS.settle_wave_end_pickups(sim)
	sim.enemy_shots.clear()
	sim.enemy_shockwaves.clear()
	sim.projectiles.clear()
	run.gold += state.clear_gold_reward()
	run.gain_xp(18.0 + float(state.chapter) * 10.0)
	_mark_room_cleared("本房已清 · 走向北侧传送门按 F 择路")


func _mark_room_cleared(banner_msg: String) -> void:
	state.room_cleared = true
	state.rooms_cleared += 1
	if state.chapter >= DUNGEON_STATE.MAX_CHAPTERS and state.room >= DUNGEON_STATE.ROOMS_PER_CHAPTER:
		state.victory = true
		campaign_won = true
		room_banner = "四章尽破 · 问道大成！"
		room_banner_timer = 5.0
		return
	state.roll_next_portals(run.defs, run.rng)
	room_banner = banner_msg
	room_banner_timer = 4.0
	_update_portal_proximity_and_collision()


func _update_portal_proximity_and_collision() -> void:
	near_portal_idx = -1
	if state.next_portals.is_empty() or sim == null:
		return
	var p: Vector2 = sim.player_pos
	for pt in state.next_portals:
		var pp: Vector2 = pt["pos"]
		var min_d := PORTAL_COLLISION_RADIUS + 18.0
		var diff := p - pp
		var d2 := diff.length_squared()
		if d2 < min_d * min_d:
			var push := diff.normalized() if d2 > 0.01 else Vector2.DOWN
			p = pp + push * min_d
	sim.player_pos = Vector2(
		clampf(p.x, 28.0, sim.arena_rect.size.x - 28.0),
		clampf(p.y, 28.0, sim.arena_rect.size.y - 28.0)
	)
	# 严格规则 A：仅记录最近门索引，绝不自动传送！
	var best_d := 1e18
	for i in range(state.next_portals.size()):
		var pt_i: Dictionary = state.next_portals[i]
		var d: float = sim.player_pos.distance_to(pt_i["pos"])
		if d <= PORTAL_INTERACT_RADIUS and d < best_d:
			best_d = d
			near_portal_idx = i


func near_portal() -> Dictionary:
	if near_portal_idx >= 0 and near_portal_idx < state.next_portals.size():
		return state.next_portals[near_portal_idx]
	return {}


func interact_near_portal(combat_audio = null) -> bool:
	if not state.room_cleared or near_portal_idx < 0 or near_portal_idx >= state.next_portals.size():
		return false
	var chosen: Dictionary = state.next_portals[near_portal_idx]
	state.advance_by_portal(chosen)
	enter_current_room(combat_audio)
	return true
