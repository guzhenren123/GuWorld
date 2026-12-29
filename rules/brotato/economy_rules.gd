extends RefCounted

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const REFINE = preload("res://rules/brotato/refinement_system.gd")
const FEEDING = preload("res://rules/brotato/feeding_system.gd")
const DAO = preload("res://rules/brotato/dao_traits.gd")
const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")


static func rough_grade(run, id: String) -> Dictionary:
	var grades: Array = run.ROUGH_GRADES
	for grade in grades:
		if str(grade["id"]) == id:
			return grade
	return grades[0]


static func make_rough_stone(run, grade_id: String = "mixed") -> Dictionary:
	var grade := rough_grade(run, grade_id)
	var rng: RandomNumberGenerator = run.rng
	var luck_val := int(run.compute_stats().get("luck", 0))
	var empty_w := float(grade["empty"]) * float(run.luck_empty_stone_mult(luck_val))
	var mat_w := float(grade["material"])
	var gu_w := float(grade["gu"])
	var gold_w := maxf(1.0, 100.0 - float(grade["empty"]) - mat_w - gu_w)
	var total_w := empty_w + mat_w + gold_w + gu_w
	var roll := rng.randf() * total_w
	var stone := {"grade": grade["id"], "kind": "empty"}
	if roll < empty_w:
		return stone
	if roll < empty_w + mat_w:
		stone["kind"] = "material"
		stone["amount"] = rng.randi_range(maxi(1, int(grade["materials"]) - 1), int(grade["materials"]) + 1)
	elif roll < empty_w + mat_w + gold_w:
		stone["kind"] = "gold"
		stone["amount"] = rng.randi_range(int(grade["gold_min"]), int(grade["gold_max"]))
	else:
		var eligible: Array = []
		var w: int = int(run.wave)
		for item in run.defs.items:
			if bool(item.get("can_loot", false)) and int(item.get("tier", 1)) <= 2 and int(item.get("shang_wave", 0)) <= w:
				eligible.append(str(item["id"]))
		if eligible.is_empty():
			stone["kind"] = "material"
			stone["amount"] = 2
		else:
			stone["kind"] = "gu"
			stone["id"] = eligible[rng.randi_range(0, eligible.size() - 1)]
	return stone


static func make_mine_rough_stone(run) -> Dictionary:
	var roll: int = (run.rng as RandomNumberGenerator).randi_range(1, 100)
	var index := 0 if roll <= 55 else (1 if roll <= 80 else (2 if roll <= 93 else (3 if roll <= 99 else 4)))
	return make_rough_stone(run, str(run.ROUGH_GRADES[index]["id"]))


static func buy_rough_stone(run, grade_id: String = "mixed") -> Dictionary:
	var grade := rough_grade(run, grade_id)
	if str(grade["id"]) != grade_id:
		return {"ok": false, "reason": "无效的顽石品相"}
	var stock: Dictionary = run.stone_shop_stock
	var w: int = int(run.wave)
	if int(stock.get(grade_id, -1)) == w or (grade_id == "mixed" and int(run.stone_shop_bought_wave) == w):
		return {"ok": false, "reason": "本波此品顽石已售"}
	var price: int = int(grade["price"])
	if int(run.gold) < price:
		return {"ok": false, "reason": "需要 %d 元石" % price}
	run.gold = int(run.gold) - price
	(run.rough_stones as Array).append(make_rough_stone(run, grade_id))
	stock[grade_id] = w
	if grade_id == "mixed":
		run.stone_shop_bought_wave = w
	return {"ok": true, "message": "购得%s，已收入石囊" % str(grade["name"])}


static func open_rough_stone(run) -> Dictionary:
	var stones: Array = run.rough_stones
	if stones.is_empty():
		return {"ok": false, "reason": "石囊里没有顽石"}
	var stone: Dictionary = stones.pop_front()
	var display_kind := str(stone.get("kind", "empty"))
	var message := "石皮磨尽，内里空无一物"
	match display_kind:
		"material":
			var amount := maxi(1, int(stone.get("amount", 1)))
			REFINE.add_materials(run.refinement, {"mortal": amount})
			message = "解得凡材 ×%d" % amount
		"gold":
			var amount := maxi(1, int(stone.get("amount", 8)))
			run.gold = int(run.gold) + amount
			message = "解得元石 ×%d" % amount
		"gu":
			var id := str(stone.get("id", ""))
			if bool(run.add_item(id, 1)):
				message = "解出蛊虫「%s」" % str((run.defs.items_by_id[id] as Dictionary).get("name", id))
			else:
				REFINE.add_materials(run.refinement, {"mortal": 2})
				message = "蛊虫已达持有上限，化为凡材 ×2"
				display_kind = "material"
	run.meta_rough_opened = int(run.meta_rough_opened) + 1
	run.add_log("解石：%s" % message)
	return {"ok": true, "message": message, "display_kind": display_kind}


static func sell_rough_stone(run) -> Dictionary:
	var stones: Array = run.rough_stones
	if stones.is_empty():
		return {"ok": false, "reason": "石囊里没有顽石"}
	var stone: Dictionary = stones.pop_front()
	var price: int = int(rough_grade(run, str(stone.get("grade", "mixed")))["price"])
	var proceeds := maxi(5, int(floor(float(price) * 0.4)))
	run.gold = int(run.gold) + proceeds
	return {"ok": true, "message": "售出顽石，获得 %d 元石" % proceeds}


static func gu_upkeep_cost(run) -> int:
	var cost := 0
	for weapon in run.weapons:
		cost += ceili(float(run.get_weapon_gu_rank(weapon)) / 2.0)
	return cost


static func settle_gu_upkeep(run) -> bool:
	var cult: Dictionary = run.cult
	var cost := int(cult.get("gu_feed_due", 0))
	if cost <= 0 or int(run.gold) < cost:
		return false
	run.gold = int(run.gold) - cost
	cult["gu_feed_due"] = 0
	FEEDING.clear_all_hunger(cult)
	return true


static func start_wave_prep(run) -> void:
	run.reset_wave_combat_counters()
	var cult: Dictionary = run.cult
	var ref: Dictionary = run.refinement
	cult["combat_xiulian_wave"] = 0.0
	cult["shop_cultivation_push_wave"] = false
	cult["stabilize_uses_wave"] = 0
	cult["liquor_purify_uses_wave"] = 0
	cult["essence_restore_uses_wave"] = 0
	cult["burst_cooldown"] = 0.0
	cult["depleted_timer"] = 0.0
	cult["stone_cooldown"] = 0.0
	cult["stone_haste_timer"] = 0.0
	cult["dark_limit_unsealed"] = false
	SOUL.start_new_wave(run.soul)
	REFINE.start_new_wave(ref)
	var ratio: float = clampf(float(ref.get("next_wave_essence_ratio", 1.0)), 0.0, 1.0)
	ref["next_wave_essence_ratio"] = 1.0
	var capacity := float(cult.get("zuida_zhenyuan", 440.0))
	var carry := float(cult.get("zhenyuan", capacity)) + capacity * 0.15
	cult["zhenyuan"] = minf(capacity, maxf(capacity * 0.40, carry)) * ratio
	cult["purified_essence"] = CULT_V2.get_purified_essence(cult)
	if EXTREME.is_active_extreme(cult) and int(cult.get("extreme_sealed_waves", 0)) > 0:
		cult["extreme_sealed_waves"] = int(cult["extreme_sealed_waves"]) - 1
		if int(cult["extreme_sealed_waves"]) <= 0:
			cult["zuida_zhenyuan"] = 1000.0


static func finish_wave(run, sim_summary: Dictionary = {}) -> Dictionary:
	var st: Dictionary = run.compute_stats()
	var difficulty: Dictionary = DIFFICULTY.profile(str(run.difficulty_id))
	var w: int = int(run.wave)
	var cult: Dictionary = run.cult
	var harvest_gold := int(st.get("harvesting", 0)) + 5 + w * 2 + int(difficulty["wave_gold_bonus"])
	if int((run.items as Dictionary).get("item_ri_heavenly_essence_lotus", 0)) > 0:
		harvest_gold += 4
	run.gold = int(run.gold) + harvest_gold
	var upkeep_paid := 0
	if w < int(run.max_waves) and int(cult.get("gu_feed_wave", 0)) != w:
		cult["gu_feed_wave"] = w
		var upkeep := gu_upkeep_cost(run)
		cult["gu_feed_due"] = upkeep
		if settle_gu_upkeep(run):
			upkeep_paid = upkeep
			FEEDING.bump_battle_serial(cult)
		elif upkeep > 0:
			FEEDING.on_upkeep_unpaid(run)
	REFINE.recover_injuries_after_battle(run.refinement)
	cult["dark_limit_unsealed"] = false
	if (run.refinement as Dictionary).has("nurtured_weapons"):
		((run.refinement as Dictionary)["nurtured_weapons"] as Dictionary).clear()
	var supply := REFINE.wave_supply(run.refinement, w, int(st.get("harvesting", 0)))
	var insight_sum := DAO.settle_wave_insight(run, w)
	run.insight_offers = DAO.generate_insight_offers(run.all_path_ids(), run)
	if EXTREME.is_active_extreme(cult):
		var gain_y := EXTREME.get_shop_pressure_gain(cult) * float(difficulty["pressure_gain"])
		cult["yali"] = minf(EXTREME.PRESSURE_BURST, float(cult.get("yali", 0.0)) + gain_y)
		if EXTREME.get_physique_key(cult) == "wanjin_miaohua":
			var interest := mini(18, maxi(0, int(int(run.gold) * 0.08)))
			run.gold = int(run.gold) + interest
	run.reroll_count = 0
	var boss_harvest := w in [5, 10, 15]
	run.free_rerolls = (1 if (EXTREME.is_active_extreme(cult) and EXTREME.get_physique_key(cult) == "xiaoyao_zhixin") else 0) + (1 if boss_harvest else 0)
	(run.engrave_last_undo as Dictionary).clear()
	run.roll_shop(false, boss_harvest)
	if int(run.pending_levelups) > 0 and (run.levelup_choices as Array).is_empty():
		run.roll_levelup_choices()
	run.wave_summary = {
		"wave": w,
		"kills": int(run.wave_kills),
		"harvest_gold": harvest_gold,
		"gu_upkeep_paid": upkeep_paid,
		"supply": supply,
		"insight": insight_sum,
		"sim": sim_summary
	}
	return run.wave_summary


static func wave_duration(run) -> float:
	var w: int = int(run.wave)
	if w == 20:
		return 55.0
	return minf(60.0, 22.0 + float(w) * 1.8)
