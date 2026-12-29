extends RefCounted

# 南疆问道 · 四章七场景原著奇遇事件与首章路线补货（纯逻辑、单次结算、存档安全）

const REFINE = preload("res://rules/brotato/refinement_system.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const CULT = preload("res://rules/brotato/cultivation_v2.gd")
const ECON = preload("res://rules/brotato/economy_rules.gd")


static func event_for_room(run, chapter: int, arena_id: String, room_idx: int) -> Dictionary:
	var done: Dictionary = run.cult.get("dungeon_events_done", {}) if run.cult.get("dungeon_events_done") is Dictionary else {}
	if done.has(str(room_idx)):
		return {}
	match arena_id:
		"qingmao":
			return {
				"id": "qingmao_flower_wine",
				"title": "花酒遗藏",
				"desc": "石隙隐露酒香与月光残痕，可择一机缘（离开无代价）。",
				"choices": [
					{"id": "little_light", "label": "取小光蛊", "cost_desc": "耗 6 元石", "detail": "获得「小光蛊」×1"},
					{"id": "liquor_clue", "label": "寻酒虫线索", "cost_desc": "无消耗", "detail": "元石+12 · 凡材×1 · 记残方线索"},
					{"id": "leave", "label": "谨慎离开", "cost_desc": "无消耗", "detail": "直接继续前路"},
				],
			}
		"stone_forest":
			return {
				"id": "stone_forest_cave",
				"title": "石林秘洞",
				"desc": "玉眼石猴踪迹未散，洞内封存隐石余韵。",
				"choices": [
					{"id": "chase_hidden", "label": "追隐石踪", "cost_desc": "耗 30 真元", "detail": "凡材×2 · 灵材×1 · 宇道材×1"},
					{"id": "rest_essence", "label": "留元静息", "cost_desc": "无消耗", "detail": "回真元+80 · 元石+10"},
					{"id": "leave", "label": "离开", "cost_desc": "无消耗", "detail": "直接继续前路"},
				],
			}
		"huanglong":
			return {
				"id": "huanglong_raft",
				"title": "黄龙江渡筏",
				"desc": "江潮汹涌，沉箱随浪浮沉，可涉险打捞或固筏保给。",
				"choices": [
					{"id": "salvage", "label": "涉险打捞", "cost_desc": "扣15%生命(留1)", "detail": "元石+28 · 凡材×2 · 灵材×1"},
					{"id": "stabilize", "label": "固筏保给", "cost_desc": "无消耗", "detail": "回20%生命 · 凡材×1"},
					{"id": "leave", "label": "离开", "cost_desc": "无消耗", "detail": "直接继续前路"},
				],
			}
		"white_bone":
			return {
				"id": "white_bone_spring",
				"title": "白骨山奶泉",
				"desc": "奶泉温润，远处隐有骨枪传承机关与追兵哨声。",
				"choices": [
					{"id": "drink_spring", "label": "饮泉疗伤", "cost_desc": "无消耗", "detail": "回35%生命 · 魂伤-10%"},
					{"id": "bone_mechanism", "label": "探骨枪机关", "cost_desc": "耗 12 元石", "detail": "灵材×1 · 骨道材×2"},
					{"id": "leave", "label": "避兵离开", "cost_desc": "无消耗", "detail": "直接继续前路"},
				],
			}
		"shang_arena":
			return {
				"id": "shang_gamble_stone",
				"title": "商家城赌石擂台",
				"desc": "石坊摊主高声叫卖中品顽石，旁有风气蛊残线索流通。",
				"choices": [
					{"id": "cut_stone", "label": "切中品顽石", "cost_desc": "耗 15 元石", "detail": "当场解石一次（随气运权重）"},
					{"id": "wind_clue", "label": "购风气残索", "cost_desc": "耗 12 元石", "detail": "灵材×2 · 风道材×1"},
					{"id": "leave", "label": "离开", "cost_desc": "无消耗", "detail": "直接继续前路"},
				],
			}
		"sancha":
			return {
				"id": "sancha_hound_trial",
				"title": "三叉山犬王试炼",
				"desc": "山谷回荡犬吠，传承残印可暂借驭犬心得参试（结束后归还）。",
				"choices": [
					{"id": "borrow_trial", "label": "借心得参试", "cost_desc": "耗真元上限的 10%", "detail": "奴道+%d（受上限限制）· 灵材×2 · 元石+20" % _trial_gain(run)},
					{"id": "watch_soul", "label": "观战养魂", "cost_desc": "无消耗", "detail": "魂魄底蕴+15"},
					{"id": "leave", "label": "离开", "cost_desc": "无消耗", "detail": "直接继续前路"},
				],
			}
		"hu_immortal":
			return {
				"id": "hu_immortal_gutstone",
				"title": "狐仙福地采胆石",
				"desc": "荡魂山震颤生出胆石（注：外带为气囊蛊简化方式，不设百万人魂门槛）。",
				"choices": [
					{"id": "eat_now", "label": "当场服胆石", "cost_desc": "无消耗", "detail": "魂魄底蕴+45 · 魂伤-15%"},
					{"id": "bag_carry", "label": "气囊简装带走", "cost_desc": "无消耗", "detail": "珍材×2 · 元石+25"},
					{"id": "leave", "label": "离开", "cost_desc": "无消耗", "detail": "直接继续前路"},
				],
			}
		_:
			if chapter == 1:
				return event_for_room(run, 1, "qingmao", room_idx)
			if chapter == 2:
				return event_for_room(run, 2, "huanglong", room_idx)
			if chapter == 3:
				return event_for_room(run, 3, "shang_arena", room_idx)
			return event_for_room(run, 4, "hu_immortal", room_idx)


static func _trial_gain(run) -> int:
	var prof := float(run.cult.get("proficiency", {}).get("enslavement", 0.0))
	return floori(clampf(CULT.get_proficiency_cap(run.cult) - prof, 0, 25))


static func resolve_event_choice(run, sim, room_idx: int, event_data: Dictionary, choice_idx: int) -> Dictionary:
	if event_data.is_empty():
		return {"ok": false, "reason": "本房无奇遇"}
	var done: Dictionary = run.cult.get("dungeon_events_done", {}) if run.cult.get("dungeon_events_done") is Dictionary else {}
	var rkey := str(room_idx)
	if done.has(rkey):
		return {"ok": false, "reason": "此奇遇已结算"}
	var choices: Array = event_data.get("choices", [])
	if choice_idx < 0 or choice_idx >= choices.size():
		return {"ok": false, "reason": "无效选项"}
	var ch: Dictionary = choices[choice_idx]
	var cid := str(ch.get("id", "leave"))
	var msg := "已离开奇遇"
	match str(event_data.get("id", "")):
		"qingmao_flower_wine":
			if cid == "little_light":
				if int(run.gold) < 6:
					return {"ok": false, "reason": "需 6 元石"}
				if not run.add_item("item_ri_little_light_gu", 1):
					return {"ok": false, "reason": "小光蛊已达持有上限"}
				run.gold -= 6
				msg = "花酒遗藏 · 购得小光蛊×1"
			elif cid == "liquor_clue":
				run.gold += 12
				REFINE.add_materials(run.refinement, {"mortal": 1})
				run.register_partial_recipe("qingmao_liquor_clue", "酒虫残方", ["item_ri_liquor_worm_1", "item_ri_little_light_gu", "item_ri_jade_skin_gu"], "item_ri_liquor_worm_1", "liquor_2")
				msg = "花酒遗藏 · 元石+12、凡材×1，获酒虫残方线索"
		"stone_forest_cave":
			if cid == "chase_hidden":
				if float(run.cult.get("zhenyuan", 0.0)) < 30.0:
					return {"ok": false, "reason": "需 30 真元"}
				run.cult["zhenyuan"] -= 30.0
				run.cult["purified_essence"] = CULT.get_purified_essence(run.cult)
				REFINE.add_materials(run.refinement, {"mortal": 2, "spirit": 1})
				REFINE.add_dao_material(run.refinement, "space", 1)
				msg = "石林秘洞 · 凡材×2、灵材×1、宇道材×1"
			elif cid == "rest_essence":
				var cap := float(run.cult.get("zuida_zhenyuan", 440.0))
				run.cult["zhenyuan"] = minf(cap, float(run.cult.get("zhenyuan", 0.0)) + 80.0)
				run.gold += 10
				msg = "石林秘洞 · 回复 80 真元、元石+10"
		"huanglong_raft":
			if cid == "salvage":
				if sim != null:
					var mhp := float(sim.cached_stats.get("max_hp", 15))
					sim.hp = maxf(1.0, sim.hp - ceilf(mhp * 0.15))
				run.gold += 28
				REFINE.add_materials(run.refinement, {"mortal": 2, "spirit": 1})
				msg = "黄龙江渡筏 · 元石+28、凡材×2、灵材×1"
			elif cid == "stabilize":
				if sim != null:
					var mhp2 := float(sim.cached_stats.get("max_hp", 15))
					sim.hp = minf(mhp2, sim.hp + ceilf(mhp2 * 0.20))
				REFINE.add_materials(run.refinement, {"mortal": 1})
				msg = "黄龙江渡筏 · 回复20%生命、凡材×1"
		"white_bone_spring":
			if cid == "drink_spring":
				if sim != null:
					var mhp3 := float(sim.cached_stats.get("max_hp", 15))
					sim.hp = minf(mhp3, sim.hp + ceilf(mhp3 * 0.35))
				run.soul["injury"] = maxf(0.0, float(run.soul.get("injury", 0.0)) - 10.0)
				msg = "白骨山奶泉 · 回35%生命、魂伤-10%"
			elif cid == "bone_mechanism":
				if int(run.gold) < 12:
					return {"ok": false, "reason": "需 12 元石"}
				run.gold -= 12
				REFINE.add_materials(run.refinement, {"spirit": 1})
				REFINE.add_dao_material(run.refinement, "bone", 2)
				msg = "白骨山机关 · 灵材×1、骨道材×2"
		"shang_gamble_stone":
			if cid == "cut_stone":
				if int(run.gold) < 15:
					return {"ok": false, "reason": "需 15 元石"}
				run.gold -= 15
				(run.rough_stones as Array).push_front(ECON.make_rough_stone(run, "middle"))
				var res := ECON.open_rough_stone(run)
				msg = "赌石擂台 · " + str(res.get("message", "切石完毕"))
			elif cid == "wind_clue":
				if int(run.gold) < 12:
					return {"ok": false, "reason": "需 12 元石"}
				run.gold -= 12
				REFINE.add_materials(run.refinement, {"spirit": 2})
				REFINE.add_dao_material(run.refinement, "wind", 1)
				msg = "商家城摊 · 灵材×2、风道材×1"
		"sancha_hound_trial":
			if cid == "borrow_trial":
				var cost := float(run.cult.get("zuida_zhenyuan", 440.0)) * 0.10
				if cost <= 0.0 or float(run.cult.get("zhenyuan", 0.0)) < cost:
					return {"ok": false, "reason": "参试需要 %d 真元" % ceili(cost)}
				run.cult["zhenyuan"] -= cost
				run.cult["purified_essence"] = CULT.get_purified_essence(run.cult)
				var gain := CULT.add_proficiency(run.cult, "enslavement", 25.0, false)
				REFINE.add_materials(run.refinement, {"spirit": 2})
				run.gold += 20
				msg = "三叉山试炼 · 奴道熟练+%d、灵材×2、元石+20（心得已归还）" % floori(gain)
			elif cid == "watch_soul":
				SOUL.add_soul_gain(run.soul, 15.0, true)
				msg = "三叉山观战 · 魂魄底蕴+15"
		"hu_immortal_gutstone":
			if cid == "eat_now":
				SOUL.add_soul_gain(run.soul, 45.0, true)
				run.soul["injury"] = maxf(0.0, float(run.soul.get("injury", 0.0)) - 15.0)
				msg = "狐仙福地 · 服食胆石，魂魄底蕴+45、魂伤-15%"
			elif cid == "bag_carry":
				REFINE.add_materials(run.refinement, {"rare": 2})
				run.gold += 25
				msg = "狐仙福地 · 气囊简装带走：珍材×2、元石+25"
	done[rkey] = cid
	run.cult["dungeon_events_done"] = done
	run.add_log(msg)
	return {"ok": true, "choice_id": cid, "message": msg}


static func chapter1_supply_offer(run, chapter: int, room_type: String) -> Dictionary:
	if chapter != 1 or room_type not in ["shop_room", "forge_room", "event_room"]:
		return {}
	var has_moon := false
	var has_boar := false
	var jade_count := int(run.items.get("item_ri_jade_skin_gu", 0))
	var light_count := int(run.items.get("item_ri_little_light_gu", 0))
	for w in run.weapons:
		var wid := str(w.get("id", ""))
		if wid == "weapon_ri_moon_blade":
			has_moon = true
		elif wid == "weapon_ri_white_boar_gu":
			has_boar = true
		elif wid == "item_ri_jade_skin_gu":
			jade_count += 1
		elif wid == "item_ri_little_light_gu":
			light_count += 1
	if has_moon and light_count < 2 and int(run.cult.get("chapter1_light_grants", 0)) < 2:
		return {"id": "item_ri_little_light_gu", "name": "小光蛊（首章补货）", "cost": 10}
	if has_boar and jade_count <= 0:
		return {"id": "item_ri_jade_skin_gu", "name": "玉皮蛊（首章补货）", "cost": 14}
	return {}


static func buy_chapter1_supply(run, chapter: int, room_type: String) -> Dictionary:
	var offer := chapter1_supply_offer(run, chapter, room_type)
	if offer.is_empty():
		return {"ok": false, "reason": "当前无首章补货"}
	var cost := int(offer["cost"])
	if int(run.gold) < cost:
		return {"ok": false, "reason": "需 %d 元石" % cost}
	var iid := str(offer["id"])
	if not run.add_item(iid, 1):
		return {"ok": false, "reason": "此蛊已达持有上限"}
	run.gold -= cost
	if iid == "item_ri_little_light_gu":
		run.cult["chapter1_light_grants"] = int(run.cult.get("chapter1_light_grants", 0)) + 1
	var msg := "首章补货 · 获得%s" % str(offer["name"])
	run.add_log(msg)
	return {"ok": true, "item_id": iid, "message": msg}
