extends RefCounted

# One encounter per eligible wave. Only plain values go into event_state so
# saves and Spring Autumn Cicada never keep references to a previous arena.
const COST := 36.0
const REACH := 100.0
const FLIGHT := 7.0
const RELEASE_RATIO := 0.30
const PAIRS := {
	"qingmao": ["weapon_ri_thunder_shield", "item_ri_lightning_wing_gu", "item_ri_control_lightning"],
	"stone_forest": ["item_ri_earth_stone_armor", "item_ri_control_earth", "item_ri_control_shadow"],
	"huanglong": ["item_ri_fish_scale_gu", "item_ri_control_poison", "item_ri_control_water"],
	"white_bone": ["item_ri_rib_shield_gu", "item_ri_arm_bone_wings_gu", "item_ri_control_bone"],
	"shang_arena": ["item_ri_jade_skin_gu", "item_ri_control_strength", "item_ri_control_metal"],
	"sancha": ["item_ri_iron_skin_gu", "item_ri_control_lightning", "item_ri_lightning_wing_gu"],
	"hu_immortal": ["item_ri_water_armor", "item_ri_control_soul", "item_ri_control_earth"],
}


static func bind_host(sim, enemy: Dictionary) -> void:
	var run = sim.run
	if sim.event_state.has("wild_gu") or not PAIRS.has(run.arena_id):
		return
	var boss := bool(enemy["is_boss"])
	if not boss and (float(sim.elapsed) < 2.0 or int(run.wave) not in [1, 3, 8, 13, 18]):
		return
	var pool: Array = PAIRS[run.arena_id]
	var second := str(pool[1 if boss or int(run.wave) == 1 else 2])
	var wing: bool = run.weapon_role(second) == "movement"
	enemy["gu_guard"] = 0.08 if boss else 0.20
	enemy["gu_wing"] = wing
	sim.event_state["wild_gu"] = {
		"host": enemy["uid"], "ids": [pool[0], second], "fleeing": [],
		"left": 0.0, "target": -1, "progress": 0.0,
	}
	if not boss and float(sim.banner_timer) <= 0.0:
		sim.banner_text = _host_notice(sim, enemy)
		sim.banner_timer = 2.6


static func _host_notice(sim, enemy: Dictionary) -> String:
	var title := "擂台彩头" if sim.run.arena_id == "shang_arena" else "野蛊寄生"
	return "%s · 击伤%s，追蛊按 F 炼化其一" % [title, enemy["name"]]


static func release_if_hurt(sim, enemy: Dictionary) -> void:
	if not enemy.has("gu_guard") or float(enemy.hp) > float(enemy.max_hp) * RELEASE_RATIO:
		return
	enemy.erase("gu_guard")
	enemy.erase("gu_wing")
	var state: Dictionary = sim.event_state.get("wild_gu", {})
	if int(state.get("host", -1)) != int(enemy.uid):
		return
	if sim.banner_text == _host_notice(sim, enemy):
		sim.banner_timer = 0.0
		sim.banner_text = ""
	state.host = -1
	state.left = FLIGHT
	var origin: Vector2 = enemy.pos
	var side := origin.direction_to(sim.player_pos).orthogonal()
	if side.is_zero_approx():
		side = Vector2.RIGHT
	# Start apart even if the host is killed against a wall.
	var bounds: Rect2 = sim.arena_rect.grow(-36.0)
	origin = origin.clamp(bounds.position + Vector2.ONE * 54, bounds.end - Vector2.ONE * 54)
	for i in 2:
		var dir := side if i == 0 else -side
		state.fleeing.append({"id": state.ids[i], "pos": origin + dir * 54.0, "dir": dir})
	sim._spawn_ring(enemy.pos, 86.0, Color("ffe4a1"), 0.36)
	sim._spawn_float(enemy.pos + Vector2(0, -54), "双蛊离体", Color("ffe4a1"))


static func nearest(sim) -> int:
	var state: Dictionary = sim.event_state.get("wild_gu", {})
	var flying: Array = state.get("fleeing", [])
	var distance := REACH * REACH
	var result := -1
	for i in flying.size():
		var d: float = sim.player_pos.distance_squared_to(flying[i].pos)
		if d <= distance and (result < 0 or d < distance):
			result = i
			distance = d
	return result


static func bind_host_dungeon(sim, enemy: Dictionary, room_idx: int) -> bool:
	var run = sim.run
	if sim.event_state.has("wild_gu") or not PAIRS.has(run.arena_id):
		return false
	var done_rooms: Dictionary = run.cult.get("wild_gu_rooms", {}) if run.cult.get("wild_gu_rooms") is Dictionary else {}
	var key := str(room_idx)
	if done_rooms.has(key):
		return false
	var pool: Array = PAIRS[run.arena_id]
	var second := str(pool[1 if bool(enemy.get("is_boss", false)) or room_idx <= 2 else 2])
	var wing: bool = run.weapon_role(second) == "movement"
	enemy["gu_guard"] = 0.08 if bool(enemy.get("is_boss", false)) else 0.20
	enemy["gu_wing"] = wing
	done_rooms[key] = true
	run.cult["wild_gu_rooms"] = done_rooms
	sim.event_state["wild_gu"] = {
		"host": enemy["uid"], "ids": [pool[0], second], "fleeing": [],
		"left": 0.0, "target": -1, "progress": 0.0,
	}
	if float(sim.banner_timer) <= 0.0:
		sim.banner_text = _host_notice(sim, enemy)
		sim.banner_timer = 2.6
	return true


static func has_fleeing(sim) -> bool:
	if sim == null:
		return false
	var st: Variant = sim.event_state.get("wild_gu")
	return st is Dictionary and not (st.get("fleeing", []) as Array).is_empty()


static func abandon_fleeing(sim) -> bool:
	if not has_fleeing(sim):
		return false
	var st: Dictionary = sim.event_state.wild_gu
	st["target"] = -1
	st["left"] = 0.0
	st["progress"] = 0.0
	(st["fleeing"] as Array).clear()
	sim.run.add_log("放弃追捕逃散野蛊")
	return true


static func refining(sim) -> bool:
	return int(sim.event_state.get("wild_gu", {}).get("target", -1)) >= 0


static func has_cicada(run) -> bool:
	return run.refinement.get("natal_gu", {}).get("id", "") == "cicada"


static func refine_duration(sim) -> float:
	if has_cicada(sim.run):
		return 0.0
	var mind_cut := 0.10 * float(maxi(0, int(sim.mind_concurrency()) - 1))
	var rank_cut := 0.20 if int(sim.run.cult.get("zhuanshu", 1)) >= 2 else 0.0
	# High rank and thousand-man soul do not double-stack; take the stronger cut.
	return clampf(0.75 - maxf(mind_cut, rank_cut), 0.45, 0.75)


static func has_time(sim, state: Dictionary) -> bool:
	var left := minf(float(state.left), float(sim.time_left))
	return left > 0.0 and left + 0.000001 >= refine_duration(sim)


static func valid_snapshot(sim) -> bool:
	if not sim.event_state.has("wild_gu"):
		return true
	var state: Variant = sim.event_state.wild_gu
	if not state is Dictionary or not state.get("host") is int or not state.get("target") is int \
			or not state.get("fleeing") is Array or not state.get("ids") is Array \
			or not state.get("left") is float or not state.get("progress") is float:
		return false
	var pool: Array = PAIRS.get(sim.run.arena_id, [])
	if pool.is_empty() or state.ids.size() != 2 or state.ids[0] != pool[0] or state.ids[1] not in pool.slice(1):
		return false
	if state.target < -1 or state.target >= state.fleeing.size() or not is_finite(state.left) \
			or not is_finite(state.progress) or state.left < 0 or state.left > FLIGHT \
			or state.progress < 0.0 or state.progress > 1.0 or state.host < -1:
		return false
	if state.fleeing.is_empty():
		if state.left != 0.0:
			return false
		if state.has("caught"):
			return state.host == -1 and state.caught in state.ids and state.progress == 1.0
		if state.progress != 0.0:
			return false
		if state.host == -1:
			return true
		for enemy in sim.enemies:
			if enemy is Dictionary and enemy.get("uid") == state.host and enemy.has("gu_guard"):
				return true
		return false
	if state.fleeing.size() != 2 or state.host != -1 or state.left <= 0.0 or state.has("caught") \
			or (state.target >= 0 and sim.is_channeling_km()) or (state.target < 0 and state.progress != 0.0):
		return false
	for i in 2:
		var prey: Variant = state.fleeing[i]
		if not prey is Dictionary or prey.get("id") != state.ids[i] or not prey.get("pos") is Vector2 \
				or not prey.get("dir") is Vector2 or not prey.pos.is_finite() or not prey.dir.is_finite():
			return false
	return true


static func try_refine(sim) -> bool:
	if sim.wave_over or sim.player_dead or refining(sim):
		return false
	var idx := nearest(sim)
	if idx < 0:
		sim._spawn_fail_hint("靠近逃散的野蛊")
		return false
	if sim.is_channeling_km():
		sim._spawn_fail_hint("正催动杀招")
		return false
	var state: Dictionary = sim.event_state.wild_gu
	if not has_time(sim, state):
		sim._spawn_fail_hint("来不及炼化")
		return false
	if not sim.can_spend_essence(COST):
		sim._spawn_fail_hint("炼蛊需 %d 真元" % int(COST))
		return false
	state.target = idx
	state.progress = 0.0
	if has_cicada(sim.run):
		_finish(sim, state)
	return true


static func interrupt(sim, reason: String) -> void:
	if not refining(sim):
		return
	var state: Dictionary = sim.event_state.wild_gu
	state.target = -1
	state.progress = 0.0
	sim._spawn_float(sim.player_pos + Vector2(0, -62), reason, Color("ffae82"))


static func _finish(sim, state: Dictionary) -> void:
	var run = sim.run
	var id := str(state.fleeing[state.target].id)
	var gu: Dictionary = run.defs.weapons_by_id[id]
	state.target = -1
	if not sim._spend_essence(COST, gu.path):
		state.progress = 0.0
		sim._spawn_fail_hint("真元不足 · 炼化中断")
		return
	var slots: int = run.weapons.size()
	run.add_item(id)
	sim._sync_weapon_arrays()
	sim.cached_stats = run.compute_stats(sim.trait_temp_stats)
	state.fleeing.clear()
	state.progress = 1.0
	state.left = 0.0
	state.caught = id
	run.meta_wild_gu_refined += 1
	var dest := "收入备用" if run.weapons.size() == slots else str({"movement":"腾挪时催动", "defense":"按 Q 护体", "control":"按 E 控敌"}[gu.kind])
	var notice := "春秋蝉镇伏" if has_cicada(run) else "炼化成功"
	sim.banner_text = "%s · %s已入窍 · %s" % [notice, gu.name, dest]
	sim.banner_timer = 2.4
	run.add_log(sim.banner_text)
	sim._spawn_ring(sim.player_pos, 90.0, run.path_color(gu.path), 0.42)
	sim.weapon_cast.emit(gu.path, false)


static func tick(sim, dt: float) -> void:
	var state: Dictionary = sim.event_state.get("wild_gu", {})
	if state.is_empty() or state.fleeing.is_empty() or sim.player_dead or sim.wave_over:
		return
	if int(state.target) >= 0:
		var prey: Dictionary = state.fleeing[state.target]
		if sim.player_pos.distance_squared_to(prey.pos) > REACH * REACH:
			interrupt(sim, "离蛊太远 · 炼化中断")
		else:
			var duration := refine_duration(sim)
			var usable := minf(dt, float(state.left))
			state.progress = 1.0 if duration <= 0.0 else float(state.progress) + usable / duration
			if float(state.progress) >= 1.0 - 0.000001:
				_finish(sim, state)
				return
	state.left = maxf(0.0, float(state.left) - dt)
	if state.left <= 0.0:
		interrupt(sim, "野蛊挣脱")
		state.fleeing.clear()
		return
	var bounds: Rect2 = sim.arena_rect.grow(-36.0)
	for i in state.fleeing.size():
		if i == int(state.target):
			continue
		var gu: Dictionary = state.fleeing[i]
		var dir: Vector2 = gu.dir
		var pos: Vector2 = gu.pos + dir * dt * 56.0
		if pos.x < bounds.position.x or pos.x > bounds.end.x:
			dir.x *= -1.0
		if pos.y < bounds.position.y or pos.y > bounds.end.y:
			dir.y *= -1.0
		gu.dir = dir
		gu.pos = pos.clamp(bounds.position, bounds.end)
