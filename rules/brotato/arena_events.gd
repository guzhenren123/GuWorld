extends RefCounted

const REFINE = preload("res://rules/brotato/refinement_system.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")

const EVENT_COLORS := {
	"qingmao": Color("6ce6cd"),
	"stone_forest": Color("e9bb70"),
	"huanglong": Color("6ce3d5"),
	"white_bone": Color("a6f6e5"),
	"shang_arena": Color("ffd86b"),
	"sancha": Color("ffad5c"),
	"hu_immortal": Color("f0a0c0")
}


static func setup_arena(sim: Object) -> void:
	var run: Object = sim.run
	var aid: String = run.arena_id
	var st: Dictionary = sim.event_state
	st.clear()
	st["arena_id"] = aid
	st["major_active"] = false
	st["major_timer"] = 0.0
	st["major_hold"] = 0.0
	st["major_done"] = false
	st["hazards"] = []
	st["pillars"] = []
	st["mine_timer"] = 10.0
	st["mines_spawned"] = 0
	st["sub_sites"] = []
	st["shang_bounty"] = {"state": "idle", "hold": 0.0, "kills": 0, "left": 0.0}
	st["tame_target_uid"] = -1
	st["tame_hold"] = 0.0
	st["tame_done"] = false
	st["gutstones"] = []

	# Spawn 4 destructible props (石柱 / 翠竹 / 礁木 / 骨簇 / 木桩 / 传承碑 / 胆石) dropping Dao materials
	var w_bounds: Rect2 = sim.arena_rect
	var ctr := w_bounds.get_center()
	var offsets: Array[Vector2] = [Vector2(-320, -180), Vector2(320, -180), Vector2(-320, 180), Vector2(320, 180)]
	var prop_name: String = str(run.arena.get("prop_name", "灵柱"))
	for i in range(offsets.size()):
		(st["pillars"] as Array).append({
			"uid": 9000 + i,
			"name": prop_name,
			"pos": ctr + offsets[i],
			"hp": 45.0 + float(run.wave) * 12.0,
			"max_hp": 45.0 + float(run.wave) * 12.0,
			"alive": true
		})

	_spawn_mine(sim)

	# Check Major Wave Event
	var ev_waves: Array = run.arena.get("event_waves", [])
	if ev_waves.has(run.wave):
		st["major_delay"] = 3.5
		st["major_ready"] = true
		_setup_major_sites(sim, st, aid, ctr)

	# Sub-events by Arena & Wave
	if aid == "white_bone":
		if [4, 6, 9].has(run.wave):
			(st["sub_sites"] as Array).append({
				"kind": "milk_spring", "title": "白骨奶泉（站立1秒领/升骨枪）",
				"pos": ctr + Vector2(-240, -190), "radius": 62.0, "hold": 0.0, "need": 1.0, "done": false
			})
		if [8, 11, 14].has(run.wave) and not _has_bone_pillar_item(run):
			var bone_choices := [
				{"id": "item_ri_rib_shield_gu", "label": "肋骨盾蛊", "dx": -290.0},
				{"id": "item_ri_flying_bone_shield_gu", "label": "飞骨盾蛊", "dx": 0.0},
				{"id": "item_ri_arm_bone_wings_gu", "label": "臂骨翼蛊", "dx": 290.0}
			]
			for bc in bone_choices:
				(st["sub_sites"] as Array).append({
					"kind": "bone_pillar", "item_id": str(bc["id"]), "title": str(bc["label"]) + "肉柱",
					"pos": ctr + Vector2(float(bc["dx"]), 20.0), "radius": 58.0, "hold": 0.0, "need": 1.0, "done": false
				})
	elif aid == "shang_arena" and [6, 10, 14, 18].has(run.wave):
		st["shang_bounty"] = {"state": "available", "hold": 0.0, "kills": 0, "left": 12.0, "pos": ctr}
	elif aid == "hu_immortal" and [6, 10, 14, 18, 20].has(run.wave):
		(st["sub_sites"] as Array).append({
			"kind": "dang_hun_bell", "title": "荡魂山坪（站1.2秒震波+显胆石）",
			"pos": ctr, "radius": 64.0, "hold": 0.0, "need": 1.2, "done": false
		})


static func _has_bone_pillar_item(run: Object) -> bool:
	for iid in ["item_ri_rib_shield_gu", "item_ri_flying_bone_shield_gu", "item_ri_arm_bone_wings_gu"]:
		if int(run.items.get(iid, 0)) > 0:
			return true
	return false


static func _setup_major_sites(_sim: Object, st: Dictionary, aid: String, ctr: Vector2) -> void:
	match aid:
		"qingmao":
			st["spring_pos"] = ctr
			st["hazards"] = [
				{"kind": "thunder_zone", "pos": ctr + Vector2(-210, -110), "radius": 78.0, "left": 15.0, "tick": 0.0},
				{"kind": "thunder_zone", "pos": ctr + Vector2(210, 110), "radius": 78.0, "left": 15.0, "tick": 0.0}
			]
		"stone_forest":
			st["hazards"] = [
				{"kind": "rock_warn", "pos": ctr + Vector2(-140, 80), "radius": 84.0, "left": 1.4, "tick": 0.0},
				{"kind": "rock_warn", "pos": ctr + Vector2(150, -90), "radius": 84.0, "left": 1.9, "tick": 0.0}
			]
		"huanglong":
			(st["sub_sites"] as Array).append({
				"kind": "raft", "title": "金光夺宝竹筏(2秒)",
				"pos": ctr + Vector2(210, 130), "radius": 65.0, "hold": 0.0, "need": 2.0, "done": false
			})
		"sancha":
			(st["sub_sites"] as Array).append({
				"kind": "three_kings", "title": "三王传承光柱(1.5秒)",
				"pos": ctr + Vector2(0, -160), "radius": 64.0, "hold": 0.0, "need": 1.5, "done": false
			})
		"white_bone":
			st["hazards"] = [
				{"kind": "bone_eruption", "pos": ctr + Vector2(-180, -90), "radius": 74.0, "left": 1.6, "tick": 0.0},
				{"kind": "bone_eruption", "pos": ctr + Vector2(180, 90), "radius": 74.0, "left": 2.1, "tick": 0.0}
			]


static func _spawn_mine(sim: Object) -> void:
	var st: Dictionary = sim.event_state
	var alive_mines := 0
	for pillar in st["pillars"]:
		if bool(pillar.get("is_mine", false)) and bool(pillar.get("alive", false)):
			alive_mines += 1
	if alive_mines >= 2:
		return
	var pos := Vector2.ZERO
	var found := false
	for attempt in 12:
		var angle: float = sim.run.rng.randf_range(0.0, TAU)
		var distance: float = sim.run.rng.randf_range(220.0, 320.0)
		pos = sim.player_pos + Vector2.from_angle(angle) * distance
		pos.x = clampf(pos.x, 56.0, sim.arena_rect.size.x - 56.0)
		pos.y = clampf(pos.y, 56.0, sim.arena_rect.size.y - 56.0)
		found = true
		for pillar in st["pillars"]:
			if bool(pillar.get("alive", false)) and (pillar["pos"] as Vector2).distance_squared_to(pos) < 80.0 * 80.0:
				found = false
				break
		if found:
			break
	if not found:
		return
	st["mines_spawned"] = int(st["mines_spawned"]) + 1
	(st["pillars"] as Array).append({
		"uid": 100000 + int(st["mines_spawned"]), "name": "元石矿",
		"pos": pos, "hp": 6.0, "max_hp": 6.0, "alive": true, "is_mine": true,
	})


static func tick_events(sim: Object, dt: float) -> void:
	var run: Object = sim.run
	var st: Dictionary = sim.event_state
	var ppos: Vector2 = sim.player_pos
	var aid: String = str(st.get("arena_id", ""))
	st["mine_timer"] = float(st.get("mine_timer", 10.0)) - dt
	if float(st["mine_timer"]) <= 0.0:
		st["mine_timer"] = 10.0
		_spawn_mine(sim)

	# Major event countdown & hazards
	if bool(st.get("major_ready", false)) and not bool(st.get("major_done", false)):
		st["major_delay"] = float(st.get("major_delay", 0.0)) - dt
		if float(st["major_delay"]) <= 0.0 and not bool(st.get("major_active", false)):
			st["major_active"] = true
			sim.banner_text = str(run.arena.get("event_title", "奇遇降临"))
			sim.banner_timer = 2.6

	var hazards: Array = st.get("hazards", [])
	for i in range(hazards.size() - 1, -1, -1):
		var h: Dictionary = hazards[i]
		h["left"] = float(h["left"]) - dt
		var hpos: Vector2 = h["pos"]
		var hrad: float = float(h["radius"])
		var hk: String = str(h["kind"])
		if hk == "thunder_zone":
			h["tick"] = float(h.get("tick", 0.0)) + dt
			if float(h["tick"]) >= 0.65:
				h["tick"] = 0.0
				for e in sim.enemies:
					if hpos.distance_to(e["pos"]) <= hrad:
						sim._damage_enemy(e, 14.0 + float(run.wave) * 3.0, false, false, "lightning",
							0.0, 0.0, hpos, 0.0, {}, {"position": e["pos"], "direction": Vector2.DOWN})
				if ppos.distance_to(hpos) <= hrad and sim.invuln_timer <= 0.0:
					sim._hurt_player(sim.scale_enemy_damage(2 + run.wave / 3), hpos)
			if float(h["left"]) <= 0.0:
				hazards.remove_at(i)
		elif hk == "rock_warn" or hk == "bone_eruption":
			if float(h["left"]) <= 0.0:
				sim._spawn_ring(hpos, hrad, EVENT_COLORS.get(aid, Color.GOLD), 0.4)
				for e in sim.enemies:
					if hpos.distance_to(e["pos"]) <= hrad:
						sim._damage_enemy(e, 28.0 + float(run.wave) * 4.5, false, false, "earth" if hk == "rock_warn" else "bone",
							0.0, 0.0, hpos, 0.0, {}, {"position": e["pos"], "direction": Vector2.DOWN if hk == "rock_warn" else Vector2.UP})
				if ppos.distance_to(hpos) <= hrad and sim.invuln_timer <= 0.0:
					sim._hurt_player(sim.scale_enemy_damage(4 + run.wave / 2), hpos)
				# Reward crystal drop
				sim._spawn_pickup(hpos, "gold", 3)
				hazards.remove_at(i)

	# Qingmao spring buff when major active
	if aid == "qingmao" and bool(st.get("major_active", false)) and st.has("spring_pos"):
		var spos: Vector2 = st["spring_pos"]
		if ppos.distance_to(spos) <= 68.0:
			st["spring_t"] = float(st.get("spring_t", 0.0)) + dt
			if float(st["spring_t"]) >= 1.2:
				st["spring_t"] = 0.0
				sim._heal_player(2)
				run.gold += 2

	# Sub-event sites (Milk Spring, Bone Pillars, Raft, Three Kings, Dang Hun Bell, Gutstones)
	var sites: Array = st.get("sub_sites", [])
	for site in sites:
		if bool(site.get("done", false)):
			continue
		var dist := ppos.distance_to(site["pos"])
		if dist <= float(site["radius"]):
			site["hold"] = float(site.get("hold", 0.0)) + dt
			if float(site["hold"]) >= float(site.get("need", 1.0)):
				site["done"] = true
				_complete_site(sim, site)
		else:
			site["hold"] = maxf(0.0, float(site.get("hold", 0.0)) - dt * 1.5)

	# Gutstones (Hu Immortal)
	for gs in st.get("gutstones", []):
		if bool(gs.get("done", false)):
			continue
		if ppos.distance_to(gs["pos"]) <= 44.0:
			gs["hold"] = float(gs.get("hold", 0.0)) + dt
			if float(gs["hold"]) >= 0.70:
				gs["done"] = true
				run.add_marks("soul", 6, "胆识蛊")
				SOUL.add_soul_gain(run.soul, 16.0, true)
				sim.banner_text = "采集胆石 · 魂道道痕+6 · 魂魄+16"
				sim.banner_timer = 2.0

	# Shang Arena Bounty Ring
	var sh: Dictionary = st.get("shang_bounty", {})
	if str(sh.get("state", "idle")) == "available":
		if ppos.distance_to(sh["pos"]) <= 48.0:
			sh["hold"] = float(sh.get("hold", 0.0)) + dt
			if float(sh["hold"]) >= 0.70:
				sh["state"] = "active"
				sh["left"] = 12.0
				sh["kills"] = 0
				sim.banner_text = "商家擂台开擂！12秒内圈内击杀5敌得15元石！"
				sim.banner_timer = 2.2
	elif str(sh.get("state", "idle")) == "active":
		sh["left"] = float(sh.get("left", 0.0)) - dt
		if ppos.distance_to(sh["pos"]) > 195.0:
			sh["out_t"] = float(sh.get("out_t", 0.0)) + dt
			if float(sh["out_t"]) > 1.2:
				sh["state"] = "lost"
		else:
			sh["out_t"] = 0.0
		if float(sh["left"]) <= 0.0:
			sh["state"] = "lost"
		elif int(sh.get("kills", 0)) >= 5:
			sh["state"] = "won"
			run.gold += 15
			sim.banner_text = "演武守擂胜出 · 赏金 +15 元石！"
			sim.banner_timer = 2.4

	# Sancha Trials Hound Taming (<45% HP hound within 135px held for 0.55s)
	if aid == "sancha" and not bool(st.get("tame_done", false)):
		var best_h: Dictionary = {}
		var best_d := 135.0
		for e in sim.enemies:
			if not bool(e.get("is_boss", false)) and "hound" in str(e.get("kind", "")) and float(e["hp"]) > 0.0 and float(e["hp"]) <= float(e["max_hp"]) * 0.45:
				var d := ppos.distance_to(e["pos"])
				if d <= best_d:
					best_d = d
					best_h = e
		if not best_h.is_empty():
			if int(st.get("tame_target_uid", -1)) == int(best_h["uid"]):
				st["tame_hold"] = float(st.get("tame_hold", 0.0)) + dt
			else:
				st["tame_target_uid"] = int(best_h["uid"])
				st["tame_hold"] = dt
			if float(st["tame_hold"]) >= 0.55:
				st["tame_done"] = true
				best_h["hp"] = 0.0
				best_h["tamed"] = true
				sim.allies.append({
					"name": str(best_h["name"]) + "(驯服)",
					"icon": str(best_h.get("icon", "")),
					"pos": best_h["pos"],
					"left": 8.5,
					"atk_cd": 0.2,
					"dmg": 18.0 + float(run.wave) * 3.0
				})
				sim._spawn_ring(best_h["pos"], 55.0, Color("ffad5c"), 0.5)
				sim.banner_text = "三叉山驯服犬兽助战 8 秒！"
				sim.banner_timer = 2.0
		else:
			st["tame_hold"] = 0.0


static func _complete_site(sim: Object, site: Dictionary) -> void:
	var run: Object = sim.run
	var kind: String = str(site.get("kind", ""))
	match kind:
		"milk_spring":
			var found_spear := -1
			for i in range(run.weapons.size()):
				if str(run.weapons[i]["id"]) == "weapon_ri_bone_spear":
					found_spear = i
					break
			if found_spear >= 0:
				run.weapons[found_spear]["tier"] = mini(3, int(run.weapons[found_spear]["tier"]) + 1)
				sim.banner_text = "奶泉锻骨：骨枪蛊升阶为螺旋骨枪蛊！"
			elif run.weapons.size() < run.MAX_WEAPONS:
				run.add_weapon("weapon_ri_bone_spear", 0)
				sim.banner_text = "白骨奶泉显圣：获得 1转「骨枪蛊」！"
			else:
				run.gold += 18
				sim.banner_text = "武器栏已满，白骨奶泉赐 +18 元石！"
			sim.banner_timer = 2.5
		"bone_pillar":
			var iid := str(site.get("item_id", ""))
			if iid != "":
				run.add_item(iid, 1)
				for other in sim.event_state.get("sub_sites", []):
					if str(other.get("kind", "")) == "bone_pillar":
						other["done"] = true
				sim.banner_text = "白骨肉柱择一成功：%s！" % str(site["title"]).replace("肉柱", "")
				sim.banner_timer = 2.5
		"raft":
			run.gold += 14
			REFINE.add_dao_material(run.refinement, "water", 1)
			sim._pulse_aoe(site["pos"], 220.0, 26.0 + float(run.wave) * 3.0, Color("6ce3d5"), "water", 180.0)
			sim.banner_text = "江潮夺宝成功 · +14元石 · +1水道精材！"
			sim.banner_timer = 2.3
		"three_kings":
			run.add_marks("strength", 8, "三王传承")
			sim._heal_player(8)
			run.gold += 10
			sim.banner_text = "获三王祝福 · 生命+8 · 力道痕+8 · +10元石！"
			sim.banner_timer = 2.3
		"dang_hun_bell":
			sim._pulse_aoe(site["pos"], 260.0, 28.0 + float(run.wave) * 3.5, Color("c3eadd"), "soul", 150.0)
			var gs: Array = sim.event_state.get("gutstones", [])
			for o in [Vector2(100, 0), Vector2(-100, 0)]:
				gs.append({"pos": (site["pos"] as Vector2) + o, "hold": 0.0, "done": false})
			sim.banner_text = "荡魂钟鸣震退百蟹 · 胆石显现！"
			sim.banner_timer = 2.3


static func on_enemy_killed(sim: Object, enemy: Dictionary) -> void:
	var st: Dictionary = sim.event_state
	var run: Object = sim.run
	var ppos: Vector2 = sim.player_pos
	# Shang bounty kill check
	var sh: Dictionary = st.get("shang_bounty", {})
	if str(sh.get("state", "idle")) == "active" and ppos.distance_to(sh["pos"]) <= 195.0:
		sh["kills"] = int(sh.get("kills", 0)) + 1
	# Arena Dao material drops on elites / bosses
	var dm_pool: Array = run.arena.get("dao_materials", [])
	if (bool(enemy.get("is_elite", false)) or bool(enemy.get("is_boss", false))) and not dm_pool.is_empty():
		var dp := str(dm_pool[run.rng.randi_range(0, dm_pool.size() - 1)])
		REFINE.add_dao_material(run.refinement, dp, 2 if bool(enemy.get("is_boss", false)) else 1)
		run.add_log("战利：%s精材 +%d" % [run.path_name(dp), 2 if bool(enemy.get("is_boss", false)) else 1])
	# Stone Forest King unlocks Hidden Stone Gu!
	if run.arena_id == "stone_forest" and bool(enemy.get("is_boss", false)) and not bool(run.unlocked_specials.get("hidden_stone", false)):
		run.unlocked_specials["hidden_stone"] = true
		run.add_log("击败玉眼石猴王 · 解锁奇蛊「隐石蛊」（今后商店可见）！")
		sim.banner_text = "击败玉眼石猴王 · 解锁「隐石蛊」！"
		sim.banner_timer = 2.8


static func on_pillar_destroyed(sim: Object, pillar: Dictionary) -> void:
	var run: Object = sim.run
	if bool(pillar.get("is_mine", false)):
		sim._spawn_pickup(pillar["pos"], "gold", 4)
		sim._spawn_pickup(pillar["pos"] + Vector2(18, 0), "rough", 1)
		sim._spawn_ring(pillar["pos"], 46.0, Color("e9bb70"), 0.35)
		return
	var dm_pool: Array = run.arena.get("dao_materials", [])
	if not dm_pool.is_empty():
		var dp := str(dm_pool[run.rng.randi_range(0, dm_pool.size() - 1)])
		REFINE.add_dao_material(run.refinement, dp, 1)
	sim._spawn_pickup(pillar["pos"], "gold", 4)
	sim._spawn_pickup(pillar["pos"] + Vector2(14, 0), "fruit", 2)
	sim._spawn_ring(pillar["pos"], 46.0, EVENT_COLORS.get(run.arena_id, Color.GOLD), 0.35)
