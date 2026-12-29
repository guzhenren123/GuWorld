extends RefCounted

# 青茅备战大厅独立规则模块（与秘境守擂 / 后续问道闯关完全解耦）
# 负责大厅空间、6 座交互设施位置与碰撞、演武木人桩靶型切换与 5 秒实时 DPS 统计。

const RUN_STATE = preload("res://rules/brotato/run_state.gd")
const ARENA_SIM = preload("res://rules/brotato/arena_sim.gd")

const HUB_SIZE := Vector2(1920.0, 1080.0)
const HUB_GROUND_TEX := "res://art/mod/hub/hub_ground.png"
const HUB_DUMMY_TEX := "res://art/mod/hub/hub_training_dummy.png"
const DPS_WINDOW_SEC := 5.0
const DUMMY_CENTER := Vector2(960.0, 724.0)
const SPAWN_POS := Vector2(960.0, 496.0)

const WALK_MIN := Vector2(290.0, 260.0)
const WALK_MAX := Vector2(1630.0, 868.0)

const DUMMY_MODES: Array[String] = ["single", "armored", "triple"]
const DUMMY_LABELS := {
	"single": "标准木桩",
	"armored": "铁甲木桩",
	"triple": "三桩群靶",
}

const STATION_DEFS := [
	{
		"id": "portal_survival",
		"title": "秘境守擂门",
		"subtitle": "土豆兄弟 · 20 波限时生存",
		"pos": Vector2(632.0, 232.0),
		"tex": "res://art/mod/hub/hub_portal_survival.png",
		"draw_w": 248.0,
		"draw_h": 276.0,
		"interact_radius": 146.0,
		"collision_radius": 52.0,
		"accent": "#6ce6cd",
	},
	{
		"id": "portal_dungeon",
		"title": "问道闯关门",
		"subtitle": "南疆问道 · 即将开启",
		"pos": Vector2(1288.0, 232.0),
		"tex": "res://art/mod/hub/hub_portal_dungeon.png",
		"draw_w": 252.0,
		"draw_h": 276.0,
		"interact_radius": 146.0,
		"collision_radius": 52.0,
		"accent": "#f5b85c",
	},
	{
		"id": "station_hero",
		"title": "化形古铜仙镜",
		"subtitle": "切换蛊师与形貌",
		"pos": Vector2(436.0, 424.0),
		"tex": "res://art/mod/hub/hub_station_hero.png",
		"draw_w": 116.0,
		"draw_h": 186.0,
		"interact_radius": 124.0,
		"collision_radius": 40.0,
		"accent": "#7fd8ff",
	},
	{
		"id": "station_gu",
		"title": "起手百蛊灵龛",
		"subtitle": "切换起手蛊虫 · 即刻试手感",
		"pos": Vector2(1484.0, 424.0),
		"tex": "res://art/mod/hub/hub_station_gu.png",
		"draw_w": 168.0,
		"draw_h": 166.0,
		"interact_radius": 130.0,
		"collision_radius": 44.0,
		"accent": "#e9bb70",
	},
	{
		"id": "station_meta",
		"title": "蛊界志功德玉碑",
		"subtitle": "成就 · 称号 · 图鉴",
		"pos": Vector2(368.0, 728.0),
		"tex": "res://art/mod/hub/hub_station_meta.png",
		"draw_w": 122.0,
		"draw_h": 186.0,
		"interact_radius": 128.0,
		"collision_radius": 42.0,
		"accent": "#94dcb9",
	},
	{
		"id": "station_settings",
		"title": "天机星案",
		"subtitle": "难度 · 种子 · 靶型 · 设置",
		"pos": Vector2(1552.0, 728.0),
		"tex": "res://art/mod/hub/hub_station_settings.png",
		"draw_w": 166.0,
		"draw_h": 134.0,
		"interact_radius": 130.0,
		"collision_radius": 46.0,
		"accent": "#e3b868",
	},
]

var hub_run
var sim
var stations: Array[Dictionary] = []
var near_station: Dictionary = {}

var dummy_mode := "single"
var dummy_total_damage := 0.0
var dummy_last_hit := 0.0
var dummy_max_hit := 0.0
var dummy_last_hit_at := -10.0
var dummy_hit_log: Array[Dictionary] = []
var _dummy_cursor := 0
var hub_time := 0.0


func setup(defs, char_id: String, weapon_id: String, difficulty_id: String, seed_val: int,
		combat_audio = null, preserve_pos: bool = false) -> void:
	var prev_pos := SPAWN_POS
	var prev_facing := Vector2.DOWN
	var prev_dummy_mode := dummy_mode
	if preserve_pos and sim != null:
		prev_pos = sim.player_pos
		prev_facing = sim.facing_dir

	hub_run = RUN_STATE.new(defs, char_id, weapon_id, "qingmao", seed_val, difficulty_id)
	hub_run.awakening_pending = false
	hub_run.cult["auto_stone"] = false

	sim = ARENA_SIM.new(hub_run, ARENA_SIM.Start.PREPARED)
	sim.practice_mode = true
	sim.arena_rect = Rect2(Vector2.ZERO, HUB_SIZE)
	sim.combat_mode = "guigu" # 2.A：大厅默认手动御蛊，仅按攻击时才打木桩
	sim.km_channel_enabled = true
	sim.event_state["pillars"] = []
	sim.event_state["sub_sites"] = []
	sim.event_state["gutstones"] = []
	sim.event_state["hazards"] = []
	sim.event_state.erase("bounty")
	sim.event_state.erase("spring_pos")
	sim.event_state["major_active"] = false
	sim.event_state["wild_gu"] = {"host": -1, "fleeing": [], "chosen": -1, "hold": 0.0}
	sim.player_pos = prev_pos
	sim.facing_dir = prev_facing
	sim.enemies.clear()
	sim.dummy_hits.clear()
	_dummy_cursor = 0

	if combat_audio != null:
		combat_audio.bind_arena(sim)

	stations.clear()
	for sdef in STATION_DEFS:
		stations.append((sdef as Dictionary).duplicate(true))

	dummy_mode = prev_dummy_mode if prev_dummy_mode in DUMMY_MODES else "single"
	_spawn_dummies()
	_update_near_station()


func _spawn_dummies() -> void:
	if sim == null:
		return
	sim.enemies.clear()
	var armored := dummy_mode == "armored"
	var positions: Array[Vector2] = []
	if dummy_mode == "triple":
		positions = [
			DUMMY_CENTER + Vector2(0.0, -44.0),
			DUMMY_CENTER + Vector2(-78.0, 32.0),
			DUMMY_CENTER + Vector2(78.0, 32.0),
		]
	else:
		positions = [DUMMY_CENTER]

	for i in range(positions.size()):
		var uid: int = int(sim.next_uid)
		sim.next_uid = uid + 1
		var label := "铁甲木桩" if armored else ("群靶木桩" if dummy_mode == "triple" else "演武木桩")
		sim.enemies.append({
			"uid": uid,
			"name": label,
			"icon": HUB_DUMMY_TEX,
			"kind": "dummy",
			"pos": positions[i],
			"vel": Vector2.ZERO,
			"kb_vel": Vector2.ZERO,
			"hp": 999999.0,
			"max_hp": 999999.0,
			"armor": 12.0 if armored else 0.0,
			"speed": 0.0,
			"dmg": 0,
			"radius": 28.0,
			"is_boss": false,
			"is_elite": false,
			"is_dummy": true,
			"spawn_t": 0.0,
			"attack_cd": 99.0,
			"attacks": [],
			"attack_index": 0,
			"boss_enraged": false,
			"phase": 1,
			"phase_transition_t": 0.0,
			"phase2_cd": 0.0,
			"boss_arena_id": "",
			"burn_t": 0.0,
			"burn_dps": 0.0,
			"bleed_stacks": [],
			"poison_stacks": 0,
			"poison_t": 0.0,
			"poison_tick": 0.0,
			"poison_dmg": 0.0,
			"law_mark_t": 0.0,
			"slow_t": 0.0,
			"slow_ratio": 0.0,
			"haunted_t": 0.0,
			"star_mark_t": 0.0,
			"dream_mark_t": 0.0,
			"wisdom_mark_t": 0.0,
			"flash_t": 0.0,
		})


func set_dummy_mode(mode: String) -> void:
	if mode not in DUMMY_MODES:
		return
	dummy_mode = mode
	_spawn_dummies()
	reset_dummy_stats()


func cycle_dummy_mode() -> void:
	var idx := DUMMY_MODES.find(dummy_mode)
	set_dummy_mode(DUMMY_MODES[(idx + 1) % DUMMY_MODES.size()])


func dummy_mode_label() -> String:
	return str(DUMMY_LABELS.get(dummy_mode, "标准木桩"))


func reset_dummy_stats() -> void:
	dummy_total_damage = 0.0
	dummy_last_hit = 0.0
	dummy_max_hit = 0.0
	dummy_last_hit_at = -10.0
	dummy_hit_log.clear()
	if sim != null:
		sim.dummy_hits.clear()
	_dummy_cursor = 0


func get_dummy_dps() -> float:
	if dummy_hit_log.is_empty():
		return 0.0
	var total := 0.0
	var oldest: float = hub_time
	for entry in dummy_hit_log:
		total += float(entry["dmg"])
		var et: float = float(entry["t"])
		if et < oldest:
			oldest = et
	var span := clampf(hub_time - oldest, 0.5, DPS_WINDOW_SEC)
	return total / span


func has_recent_dummy_hits() -> bool:
	return dummy_total_damage > 0.0 and (hub_time - dummy_last_hit_at) <= 8.0


func step(dt: float, move_vec: Vector2, attack_held: bool, aim_world: Vector2,
		dash_pressed: bool = false, right_world: Vector2 = Vector2.INF) -> void:
	if sim == null:
		return
	var sdt := minf(0.05, maxf(0.0, dt))
	hub_time += sdt
	# 2.A：严格保持 guigu 手动模式，未按攻击键时绝不自动朝木桩开火
	sim.combat_mode = "guigu"
	sim.guigu_fire_held = attack_held
	var aim_on := attack_held and aim_world.is_finite()
	if right_world.is_finite():
		sim.trigger_right_skill(right_world)
	sim.step(sdt, move_vec, aim_on, aim_world if aim_on else Vector2.ZERO, dash_pressed)

	# 庭院围栏边界与建筑底脚柔性碰撞推离
	var px := clampf(sim.player_pos.x, WALK_MIN.x, WALK_MAX.x)
	var py := clampf(sim.player_pos.y, WALK_MIN.y, WALK_MAX.y)
	var p := Vector2(px, py)
	for st in stations:
		var sp: Vector2 = st["pos"]
		var min_d := float(st["collision_radius"]) + 18.0
		var diff := p - sp
		var d2 := diff.length_squared()
		if d2 < min_d * min_d:
			var push := diff.normalized() if d2 > 0.01 else Vector2.DOWN
			p = sp + push * min_d
	for e in sim.enemies:
		if bool(e.get("is_dummy", false)):
			var ep: Vector2 = e["pos"]
			var md := float(e["radius"]) + 16.0
			var diff_d := p - ep
			var d2_d := diff_d.length_squared()
			if d2_d < md * md:
				var push_d := diff_d.normalized() if d2_d > 0.01 else Vector2.DOWN
				p = ep + push_d * md
	sim.player_pos = Vector2(clampf(p.x, WALK_MIN.x, WALK_MAX.x), clampf(p.y, WALK_MIN.y, WALK_MAX.y))

	# 消费演武木桩受击日志
	while _dummy_cursor < sim.dummy_hits.size():
		var h: Dictionary = sim.dummy_hits[_dummy_cursor]
		_dummy_cursor += 1
		var d := float(h.get("dmg", 0.0))
		if d > 0.0:
			dummy_total_damage += d
			dummy_last_hit = d
			if d > dummy_max_hit:
				dummy_max_hit = d
			dummy_last_hit_at = hub_time
			dummy_hit_log.append({"t": hub_time, "dmg": d})
	if sim.dummy_hits.size() > 64:
		sim.dummy_hits.clear()
		_dummy_cursor = 0

	var cutoff := hub_time - DPS_WINDOW_SEC
	while not dummy_hit_log.is_empty() and float(dummy_hit_log[0]["t"]) < cutoff:
		dummy_hit_log.remove_at(0)

	_update_near_station()


func _update_near_station() -> void:
	near_station = {}
	if sim == null:
		return
	var best_d := 1e18
	for st in stations:
		var d: float = sim.player_pos.distance_to(st["pos"])
		if d <= float(st["interact_radius"]) and d < best_d:
			best_d = d
			near_station = st


func station_by_id(station_id: String) -> Dictionary:
	for st in stations:
		if str(st["id"]) == station_id:
			return st
	return {}


func load_custom_km_for_practice(draft: Dictionary) -> Dictionary:
	if hub_run == null:
		return {"ok": false, "reason": "大厅演武尚未初始化"}
	return hub_run.save_custom_km(draft)
