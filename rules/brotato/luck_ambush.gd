extends RefCounted

# 煞运截杀（气运 ≤ -16 时启用）：
# - 地牢：每章最多触发 1 次，仅限第 3~9 房的普通战斗房（非安全房/首领房）
# - 守擂：第 6~19 波非首领波，每 5 波一组最多 1 次，演武模式不触发
# - 概率：10% + 5% × 硬核天意注视层数（上限 40%）
# - 击败给保底额外报酬（可用活蛊/道材/残方线索）；未击败不给；回溯自动撤销。

const ENEMY_AI = preload("res://rules/brotato/enemy_ai.gd")
const REFINE = preload("res://rules/brotato/refinement_system.gd")
const ARENA_SIM = preload("res://rules/brotato/arena_sim.gd")

const DIRS := ["北方", "东北", "东方", "东南", "南方", "西南", "西方", "西北"]


static func ambush_chance(run) -> float:
	var luck := int(run.compute_stats().get("luck", 0))
	if luck > -16:
		return 0.0
	var gaze := clampi(int(run.cult.get("heaven_gaze", 0)), 0, 2)
	return minf(0.40, 0.10 + 0.05 * float(gaze))


static func _direction_from_offset(offset: Vector2) -> String:
	var ang := fposmod(offset.angle() + PI * 0.5, TAU)
	var idx := int(round(ang / (TAU / 8.0))) % 8
	return DIRS[idx]


static func try_schedule_dungeon(dsim, forced_roll: float = -1.0) -> bool:
	if dsim == null or dsim.sim == null:
		return false
	var st = dsim.state
	var run = dsim.run
	if st.is_safe_room() or st.room_type == "boss_room":
		return false
	if st.room < 3 or st.room > 9:
		return false
	var chance := ambush_chance(run)
	if chance <= 0.0:
		return false
	var done: Dictionary = run.cult.get("ambush_chapters", {}) if run.cult.get("ambush_chapters") is Dictionary else {}
	var scope := str(st.chapter)
	if done.has(scope):
		return false
	var roll := float(run.rng.randf()) if forced_roll < 0.0 else forced_roll
	if roll >= chance:
		return false
	dsim.sim.event_state["ambush"] = {
		"state": "scheduled",
		"trigger_at": 1.6,
		"uid": -1,
		"scope": scope,
		"is_dungeon": true,
		"rewarded": false,
		"dir_label": DIRS[int(run.rng.randi_range(0, DIRS.size() - 1))],
	}
	dsim.room_banner = "煞气预警 · %s似有截杀者逼近" % str(dsim.sim.event_state["ambush"]["dir_label"])
	dsim.room_banner_timer = 2.8
	return true


static func try_schedule_survival(sim, forced_roll: float = -1.0) -> bool:
	if sim == null or sim.practice_mode:
		return false
	var run = sim.run
	if run.game_mode == "dungeon":
		return false
	var w := int(run.wave)
	if w < 6 or w > 19 or (w in [5, 10, 15, 20]):
		return false
	var chance := ambush_chance(run)
	if chance <= 0.0:
		return false
	var done: Dictionary = run.cult.get("ambush_wave_groups", {}) if run.cult.get("ambush_wave_groups") is Dictionary else {}
	var grp := str(int((w - 1) / 5))
	if done.has(grp):
		return false
	var roll := float(run.rng.randf()) if forced_roll < 0.0 else forced_roll
	if roll >= chance:
		return false
	sim.event_state["ambush"] = {
		"state": "scheduled",
		"trigger_at": 2.2,
		"uid": -1,
		"scope": grp,
		"is_dungeon": false,
		"rewarded": false,
		"dir_label": DIRS[int(run.rng.randi_range(0, DIRS.size() - 1))],
	}
	return true


static func tick(sim, _dt: float) -> void:
	if sim == null or sim.player_dead or sim.wave_over:
		return
	var amb: Variant = sim.event_state.get("ambush")
	if not amb is Dictionary or (amb as Dictionary).is_empty():
		return
	var state_str := str(amb.get("state", ""))
	if state_str == "scheduled" and float(sim.elapsed) >= float(amb.get("trigger_at", 1.6)):
		_spawn_ambush_enemy(sim, amb)
		return
	if state_str == "active":
		var uid := int(amb.get("uid", -1))
		var alive := false
		for e in sim.enemies:
			if e is Dictionary and int(e.get("uid", -2)) == uid:
				alive = true
				break
		if not alive and not bool(amb.get("rewarded", false)):
			amb["state"] = "defeated"
			amb["rewarded"] = true
			var msg := _grant_ambush_reward(sim.run)
			amb["reward_desc"] = msg
			sim.banner_text = "煞运截杀破除 · " + msg
			sim.banner_timer = 3.0
			sim.run.add_log("煞运截杀破除：" + msg)


static func _spawn_ambush_enemy(sim, amb: Dictionary) -> void:
	var run = sim.run
	var roster: Array = run.arena.get("enemies", [])
	var base_tmpl: Dictionary = (roster[0] as Dictionary).duplicate(true) if not roster.is_empty() else {"icon": "", "speed": 115.0}
	var w := maxi(1, int(run.wave))
	base_tmpl["name"] = "煞运截杀者"
	base_tmpl["kind"] = "elite"
	base_tmpl["hp"] = 95.0 + float(w) * 28.0
	base_tmpl["speed"] = 118.0
	ENEMY_AI.spawn_enemy(sim, base_tmpl, false)
	var enemy: Dictionary = sim.enemies[sim.enemies.size() - 1]
	enemy["is_ambush"] = true
	amb["uid"] = int(enemy["uid"])
	amb["state"] = "active"
	var dlabel := _direction_from_offset((enemy["pos"] as Vector2) - (sim.player_pos as Vector2))
	amb["dir_label"] = dlabel
	if bool(amb.get("is_dungeon", false)):
		var map: Dictionary = run.cult.get("ambush_chapters", {}) if run.cult.get("ambush_chapters") is Dictionary else {}
		map[str(amb.get("scope", "1"))] = true
		run.cult["ambush_chapters"] = map
	else:
		var map: Dictionary = run.cult.get("ambush_wave_groups", {}) if run.cult.get("ambush_wave_groups") is Dictionary else {}
		map[str(amb.get("scope", "1"))] = true
		run.cult["ambush_wave_groups"] = map
	sim.banner_text = "煞运截杀 · 来敌自%s逼近！" % dlabel
	sim.banner_timer = 2.8
	sim._spawn_ring(enemy["pos"], 108.0, Color("ff5c5c"), 0.45)


static func _grant_ambush_reward(run) -> String:
	var main_p := str(run.cult.get("main_path", ""))
	if main_p == "":
		main_p = str(run.arena.get("path", "strength"))
	var max_tier := clampi(int(run.cult.get("zhuanshu", 1)), 1, 3)
	var candidate_ids: Array[String] = []
	for item in run.defs.items:
		if bool(item.get("can_loot", false)) and int(item.get("tier", 1)) <= max_tier:
			var iid := str(item["id"])
			if int(run.items.get(iid, 0)) == 0:
				candidate_ids.append(iid)
	if not candidate_ids.is_empty():
		var pick := candidate_ids[int(run.rng.randi_range(0, candidate_ids.size() - 1))]
		if bool(run.add_item(pick, 1)):
			var name_s := str((run.defs.items_by_id.get(pick, {}) as Dictionary).get("name", pick))
			return "缴获蛊虫「%s」" % name_s
	REFINE.add_materials(run.refinement, {"mortal": 1, "spirit": 1})
	if main_p != "":
		REFINE.add_dao_material(run.refinement, main_p, 1)
	run.gold = int(run.gold) + 18
	return "缴获凡材×1、灵材×1、道材×1、元石×18"
