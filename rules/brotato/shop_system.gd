extends RefCounted

const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")
const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const DAO_TALENT = preload("res://rules/brotato/dao_talent_tree.gd")
const REFINE = preload("res://rules/brotato/refinement_system.gd")
const SWORDS = preload("res://rules/brotato/sword_gu.gd")


static func missing_killer_move_components(run) -> Dictionary:
	var w_counts := {}
	for w in run.weapons:
		var wid := str(w["id"])
		w_counts[wid] = int(w_counts.get(wid, 0)) + 1
	var unlocked := {}
	for km in run.killer_moves:
		unlocked[str(km["id"])] = true
	var finish_one := {}
	var progress := {}
	var moves: Array = run.defs.killer_moves.duplicate()
	for i in run.custom_recipes.size():
		if run.custom_recipes[i].is_empty() or unlocked.has("woven_%d" % i):
			continue
		var plan: Dictionary = run.WEAVE.build(run, i, run.custom_recipes[i])
		if plan.error == "":
			moves.push_front(plan)
	for km in moves:
		var kid := str(km["id"])
		if unlocked.has(kid):
			continue
		var kname := str(km["name"])
		var groups: Array = []
		var req: Array = km.get("required_gu", [])
		if not req.is_empty():
			groups.append(req)
		for alt in km.get("alternate_required_gu", []):
			if alt is Array and not alt.is_empty():
				groups.append(alt)
		for grp in groups:
			var have := 0
			var missing: Array[String] = []
			for r in grp:
				var gid := str(r.get("gu_id", ""))
				var need := maxi(1, int(r.get("count", 1)))
				var gtype := str(r.get("type", ""))
				var owned := int(w_counts.get(gid, 0)) if (gtype == "weapon" or run.defs.weapons_by_id.has(gid)) else int(run.items.get(gid, 0))
				if owned >= need:
					have += 1
				else:
					for _m in range(need - owned):
						missing.append(gid)
			if have <= 0 or missing.is_empty():
				continue
			if missing.size() == 1:
				if not finish_one.has(missing[0]):
					finish_one[missing[0]] = kname
			else:
				for gid in missing:
					if not progress.has(gid):
						progress[gid] = kname
	return {"finish_one": finish_one, "progress": progress}


static func offer_build_badge(run, off: Dictionary) -> Dictionary:
	if off.is_empty() or bool(off.get("bought", false)):
		return {"label": "", "tone": ""}
	var id := str(off.get("id", ""))
	var gaps := missing_killer_move_components(run)
	var finish_one: Dictionary = gaps["finish_one"]
	if finish_one.has(id):
		return {"label": "差1成招·" + str(finish_one[id]).left(4), "tone": "gold"}
	if bool(off.get("featured", false)):
		return {"label": "珍宝特供", "tone": "gold"}
	if str(off.get("kind", "")) == "weapon":
		var tier := int(off.get("tier", 0))
		var status := shop_offer_status(run, off)
		var can_merge := str(status.get("mode", "")) == "combined"
		if not can_merge and tier < 3:
			for w in run.weapons:
				if str(w["id"]) == id and int(w["tier"]) == tier:
					can_merge = true
					break
		if can_merge:
			return {"label": "可升阶", "tone": "mint"}
	var progress: Dictionary = gaps["progress"]
	if progress.has(id):
		return {"label": "杀招缺口", "tone": "gold"}
	var main_p := str(run.cult.get("main_path", ""))
	if main_p != "" and str(off.get("path", "")) == main_p:
		return {"label": "主修契合", "tone": "blue"}
	return {"label": "", "tone": ""}


static func shop_max_tier_for_rank(player_rank: int) -> int:
	return clampi(player_rank, 1, 3)


static func shop_tier_chances(player_rank: int, luck: int, mode: String = DIFFICULTY.STANDARD) -> Array[float]:
	var lp := maxf(0.0, float(luck))
	var p1 := 0.0
	var p2 := 0.0
	var p3 := 0.0
	match clampi(player_rank, 1, 5):
		1:
			p1 = clampf(0.10 + lp * 0.003, 0.10, 0.35)
		2:
			p2 = clampf(0.08 + lp * 0.0025, 0.08, 0.26)
			p1 = clampf(0.28 + lp * 0.0035, 0.28, 0.50)
		3:
			p3 = clampf(0.06 + lp * 0.0020, 0.06, 0.20)
			p2 = clampf(0.22 + lp * 0.0030, 0.22, 0.40)
			p1 = 0.34
		4:
			p3 = clampf(0.14 + lp * 0.0028, 0.14, 0.34)
			p2 = clampf(0.28 + lp * 0.0022, 0.28, 0.40)
			p1 = 0.32
		_:
			p3 = clampf(0.20 + lp * 0.0030, 0.20, 0.42)
			p2 = clampf(0.30 + lp * 0.0020, 0.30, 0.40)
			p1 = 0.28
	var sum_hi := p1 + p2 + p3
	if sum_hi > 0.92:
		var scale := 0.92 / sum_hi
		p1 *= scale
		p2 *= scale
		p3 *= scale
		sum_hi = 0.92
	var high_tier_rate := float(DIFFICULTY.profile(mode)["shop_high_tier"])
	var rare_mult := 1.15 if luck >= 20 else (0.90 if luck <= -16 else 1.0)
	var hi_scaled := minf(0.96, sum_hi * rare_mult) * high_tier_rate
	var scale_out := (hi_scaled / sum_hi) if sum_hi > 0.0001 else 0.0
	var p0 := maxf(0.0, 1.0 - hi_scaled)
	return [p0, p1 * scale_out, p2 * scale_out, p3 * scale_out]


static func roll_shop_tier(run, player_rank: int, luck: int) -> int:
	var chances := shop_tier_chances(player_rank, luck, str(run.difficulty_id))
	var r: float = run.rng.randf()
	var acc := 0.0
	for t in [3, 2, 1]:
		acc += chances[t]
		if r < acc:
			return t
	return 0


static func roll_shop(run, is_reroll: bool = false, boss_harvest: bool = false) -> void:
	var st: Dictionary = run.compute_stats()
	var luck: int = int(st.get("luck", 0))
	var luck_factor: float = float(luck) * 0.004
	var player_rank: int = clampi(int(run.cult.get("zhuanshu", 1)), 1, 5)
	var main_p: String = str(run.cult.get("main_path", ""))
	var locked: bool = bool(run.cult.get("main_path_locked", false))
	var w_rep_rate := 0.45 if locked else 0.32
	var i_rep_rate := 0.32 if locked else 0.22
	var km_gaps := missing_killer_move_components(run)

	var new_offers: Array = []
	var new_locked: Array = []
	var old_offers: Array = run.shop_offers
	var old_locked: Array = run.shop_locked
	var wave: int = int(run.wave)
	var slot_count: int = int(run.SHOP_SLOTS)
	var max_slots: int = int(run.max_weapon_slots())
	for slot in range(slot_count):
		var previous: Dictionary = old_offers[slot] if slot < old_offers.size() and old_offers[slot] is Dictionary else {}
		if slot < old_locked.size() and bool(old_locked[slot]) and not previous.is_empty() and not bool(previous.get("bought", false)):
			new_offers.append(previous.duplicate(true))
			new_locked.append(true)
			continue
		new_locked.append(false)
		if boss_harvest and slot == 0:
			var feat := pick_featured_offer(run, player_rank, luck, luck_factor, main_p, km_gaps)
			if not feat.is_empty():
				feat["featured"] = true
				new_offers.append(feat)
				continue
		var early_stock := not is_reroll and wave <= 3 and slot < 2
		var is_weapon: bool = early_stock or float(run.rng.randf()) < (0.48 if (run.weapons as Array).size() < max_slots else 0.31)
		if is_weapon:
			new_offers.append(pick_shop_weapon(run, player_rank, luck, main_p, w_rep_rate, early_stock, km_gaps))
		else:
			var it_offer := pick_shop_item(run, player_rank, luck, luck_factor, main_p, i_rep_rate, km_gaps)
			if it_offer.is_empty():
				it_offer = pick_shop_weapon(run, player_rank, luck, main_p, w_rep_rate, false, km_gaps)
			new_offers.append(it_offer)
	run.shop_offers = new_offers
	run.shop_locked = new_locked


static func pick_featured_offer(run, player_rank: int, luck: int, luck_factor: float, main_p: String, km_gaps: Dictionary) -> Dictionary:
	var max_tier := shop_max_tier_for_rank(player_rank)
	var finish_one: Dictionary = km_gaps.get("finish_one", {})
	var gap_weapons: Array[Dictionary] = []
	var gap_items: Array[Dictionary] = []
	for gid in finish_one:
		var id := str(gid)
		if run.defs.weapons_by_id.has(id):
			var w: Dictionary = run.defs.weapons_by_id[id]
			var lootable := bool(w.get("can_loot", true)) or (id == "item_ri_hidden_stone_gu" and bool(run.unlocked_specials.get("hidden_stone", false)))
			if lootable and int(w.get("minimum_tier", 0)) <= max_tier:
				gap_weapons.append(w)
		elif run.defs.items_by_id.has(id):
			var it: Dictionary = run.defs.items_by_id[id]
			var max_nb := int(it.get("max_nb", -1))
			if bool(it.get("can_loot", true)) and int(it.get("tier", 0)) <= max_tier and (max_nb <= 0 or int(run.items.get(id, 0)) < max_nb):
				gap_items.append(it)
	if not gap_weapons.is_empty() or not gap_items.is_empty():
		var prefer_w: bool = (not gap_weapons.is_empty()) and (gap_items.is_empty() or float(run.rng.randf()) < 0.65)
		if prefer_w:
			var chosen_w: Dictionary = gap_weapons[run.rng.randi_range(0, gap_weapons.size() - 1)]
			var wtier := maxi(mini(max_tier, maxi(roll_shop_tier(run, player_rank, luck), mini(max_tier, 1))), int(chosen_w.get("minimum_tier", 0)))
			return build_weapon_offer(run, chosen_w, wtier)
		var chosen_it: Dictionary = gap_items[run.rng.randi_range(0, gap_items.size() - 1)]
		return build_item_offer(run, chosen_it, luck_factor)
	var feat_w := pick_shop_weapon(run, player_rank, luck, main_p, 0.80, false, km_gaps)
	if not feat_w.is_empty():
		feat_w["tier"] = clampi(maxi(int(feat_w.get("tier", 0)), mini(max_tier, 1)), 0, max_tier)
		var wdef: Dictionary = run.defs.weapons_by_id.get(str(feat_w["id"]), {})
		if not wdef.is_empty():
			return build_weapon_offer(run, wdef, int(feat_w["tier"]))
		return feat_w
	return pick_shop_item(run, player_rank, luck, luck_factor, main_p, 0.80, km_gaps)


static func build_weapon_offer(run, chosen: Dictionary, tier: int) -> Dictionary:
	var tiers: Array = chosen["tiers"]
	var final_tier := maxi(tier, int(chosen.get("minimum_tier", 0)))
	var td: Dictionary = tiers[clampi(final_tier, 0, tiers.size() - 1)]
	var price := maxi(10, int(round(float(td.get("value", 20)) * (1.0 + 0.04 * float(run.wave)))))
	return {
		"kind": "weapon",
		"id": str(chosen["id"]),
		"tier": final_tier,
		"price": price,
		"bought": false,
		"name": str(chosen["name"]),
		"path": str(chosen["path"]),
		"icon": str(chosen["icon"]),
		"desc": str(chosen["description"])
	}


static func build_item_offer(run, chosen: Dictionary, luck_factor: float) -> Dictionary:
	var price := maxi(8, int(round(float(chosen.get("value", 20)) * (1.0 + 0.04 * float(run.wave)) * (1.0 + luck_factor * 0.05))))
	return {
		"kind": "item",
		"id": str(chosen["id"]),
		"tier": int(chosen.get("tier", 0)),
		"price": price,
		"bought": false,
		"name": str(chosen["name"]),
		"path": str(chosen["path"]),
		"icon": str(chosen["icon"]),
		"desc": str(chosen["description"])
	}


static func pick_shop_weapon(run, player_rank: int, luck: int, main_p: String, replace_rate: float, attack_only := false, km_gaps: Dictionary = {}) -> Dictionary:
	var attack_pool: Array[Dictionary] = []
	var utility_pool: Array[Dictionary] = []
	for w in run.defs.weapons:
		var lootable := bool(w.get("can_loot", true)) or (str(w["id"]) == "item_ri_hidden_stone_gu" and bool(run.unlocked_specials.get("hidden_stone", false)))
		if lootable:
			if bool(w.get("utility", false)):
				utility_pool.append(w)
			else:
				attack_pool.append(w)
	var eligible: Array[Dictionary] = utility_pool if not attack_only and not utility_pool.is_empty() and float(run.rng.randf()) < 0.42 else attack_pool
	if not attack_only and int(run.wave) <= 6 and not utility_pool.is_empty():
		var missing_roles: Array[String] = []
		for role in ["defense", "movement", "control"]:
			if int(run.find_role_slot(role)) < 0:
				missing_roles.append(role)
		if not missing_roles.is_empty() and float(run.rng.randf()) < 0.48:
			var want_role: String = missing_roles[run.rng.randi_range(0, missing_roles.size() - 1)]
			var role_pool: Array[Dictionary] = []
			for w in utility_pool:
				if str(run.weapon_role(str(w["id"]))) == want_role:
					role_pool.append(w)
			if not role_pool.is_empty():
				eligible = role_pool
	if eligible.is_empty():
		return {}
	var chosen: Dictionary = eligible[run.rng.randi_range(0, eligible.size() - 1)]
	var max_tier := shop_max_tier_for_rank(player_rank)
	var tier := roll_shop_tier(run, player_rank, luck)
	var gap_picked := false
	var finish_one: Dictionary = km_gaps.get("finish_one", {})
	if not finish_one.is_empty() and float(run.rng.randf()) < 0.26:
		var gap_pool: Array[Dictionary] = []
		for w in (attack_pool if attack_only else attack_pool + utility_pool):
			if finish_one.has(str(w["id"])) and int(w.get("minimum_tier", 0)) <= max_tier:
				gap_pool.append(w)
		if not gap_pool.is_empty():
			chosen = gap_pool[run.rng.randi_range(0, gap_pool.size() - 1)]
			gap_picked = true
	if not gap_picked and main_p != "" and str(chosen.get("path", "")) != main_p and float(run.rng.randf()) < replace_rate:
		var same_p: Array[Dictionary] = []
		for w in eligible:
			if str(w.get("path", "")) == main_p:
				same_p.append(w)
		if not same_p.is_empty():
			chosen = same_p[run.rng.randi_range(0, same_p.size() - 1)]
	if not gap_picked and (run.weapons as Array).size() == int(run.max_weapon_slots()) and float(run.rng.randf()) < 0.38:
		var upgrade_options: Array[Dictionary] = []
		for owned in run.weapons:
			if attack_only and bool(run.is_utility_gu(str(owned["id"]))):
				continue
			if int(owned["tier"]) < 3 and int(owned["tier"]) < player_rank and bool((run.defs.weapons_by_id[owned["id"]] as Dictionary).get("can_loot", true)):
				upgrade_options.append(owned)
		if not upgrade_options.is_empty():
			var owned: Dictionary = upgrade_options[run.rng.randi_range(0, upgrade_options.size() - 1)]
			var matched_tier := mini(int(owned["tier"]), max_tier)
			var high_tier_rate := float(DIFFICULTY.profile(str(run.difficulty_id))["shop_high_tier"])
			if matched_tier <= tier or high_tier_rate >= 1.0 or float(run.rng.randf()) < high_tier_rate:
				chosen = run.defs.weapons_by_id[owned["id"]]
				tier = matched_tier
	return build_weapon_offer(run, chosen, tier)


static func pick_shop_item(run, player_rank: int, luck: int, luck_factor: float, main_p: String, replace_rate: float, km_gaps: Dictionary = {}) -> Dictionary:
	var max_tier := shop_max_tier_for_rank(player_rank)
	var eligible: Array[Dictionary] = []
	for it in run.defs.items:
		var ok_loot := bool(it.get("can_loot", true))
		var iid := str(it["id"])
		if not ok_loot:
			continue
		if int(it.get("tier", 0)) > max_tier:
			continue
		var max_nb: int = int(it.get("max_nb", -1))
		if max_nb > 0 and int(run.items.get(iid, 0)) >= max_nb:
			continue
		eligible.append(it)
	if eligible.is_empty():
		return {}
	var finish_one: Dictionary = km_gaps.get("finish_one", {})
	if not finish_one.is_empty() and float(run.rng.randf()) < 0.26:
		var gap_items: Array[Dictionary] = []
		for it in eligible:
			if finish_one.has(str(it["id"])):
				gap_items.append(it)
		if not gap_items.is_empty():
			return build_item_offer(run, gap_items[run.rng.randi_range(0, gap_items.size() - 1)], luck_factor)
	var target_tier := mini(roll_shop_tier(run, player_rank, luck), max_tier)
	var tier_pool: Array[Dictionary] = []
	for t in range(target_tier, -1, -1):
		for it in eligible:
			if int(it.get("tier", 0)) == t:
				tier_pool.append(it)
		if not tier_pool.is_empty():
			break
	if tier_pool.is_empty():
		for t in range(target_tier + 1, max_tier + 1):
			for it in eligible:
				if int(it.get("tier", 0)) == t:
					tier_pool.append(it)
			if not tier_pool.is_empty():
				break
	if tier_pool.is_empty():
		tier_pool = eligible
	var chosen: Dictionary = tier_pool[run.rng.randi_range(0, tier_pool.size() - 1)]
	if main_p != "" and str(chosen.get("path", "")) != main_p and float(run.rng.randf()) < replace_rate:
		var same_p: Array[Dictionary] = []
		for it in tier_pool:
			if str(it.get("path", "")) == main_p:
				same_p.append(it)
		if not same_p.is_empty():
			chosen = same_p[run.rng.randi_range(0, same_p.size() - 1)]
	return build_item_offer(run, chosen, luck_factor)


static func shang_market_offers(run) -> Array:
	var wave: int = int(run.wave)
	if str(run.arena_id) != "shang_arena" or wave < 6:
		return []
	var out: Array = []
	for iid in ["item_ri_self_reliance_gu", "item_ri_bitter_strength_gu", "item_ri_wind_qi_gu"]:
		if not run.defs.items_by_id.has(iid):
			continue
		var it: Dictionary = run.defs.items_by_id[iid]
		var w_req: int = int(it.get("shang_wave", 8))
		var owned := int(run.items.get(iid, 0))
		var max_nb := int(it.get("max_nb", 1))
		var price := 110 if iid == "item_ri_wind_qi_gu" else maxi(24, int(round(float(it.get("value", 40)) * (1.0 + 0.03 * float(wave)))))
		out.append({
			"id": iid,
			"name": str(it["name"]),
			"icon": str(it["icon"]),
			"desc": str(it["description"]),
			"wave_req": w_req,
			"unlocked": wave >= w_req,
			"owned": max_nb > 0 and owned >= max_nb,
			"price": price
		})
	return out


static func buy_shang_offer(run, iid: String) -> Dictionary:
	for off in shang_market_offers(run):
		if str(off["id"]) == iid:
			if not bool(off["unlocked"]):
				return {"ok": false, "reason": "需第 %d 波开启" % int(off["wave_req"])}
			if bool(off["owned"]):
				return {"ok": false, "reason": "已持有上限"}
			var p: int = int(off["price"])
			if int(run.gold) < p:
				return {"ok": false, "reason": "元石不足"}
			run.gold = int(run.gold) - p
			run.add_item(iid)
			run.add_log("商家坊市购入：%s" % str(off["name"]))
			return {"ok": true}
	return {"ok": false, "reason": "无效商品"}


static func shop_offer_status(run, off: Dictionary) -> Dictionary:
	if off.is_empty() or bool(off.get("bought", false)):
		return {"ok": false, "mode": "sold", "reason": "已售罄"}
	var id := str(off.get("id", ""))
	var result := {"ok": true, "mode": "item", "reason": ""}
	if off.get("kind") == "weapon":
		if not run.defs.weapons_by_id.has(id):
			return {"ok": false, "mode": "unavailable", "reason": "货品不可用"}
		var tier := int(off["tier"])
		var role: String = str(run.weapon_role(id))
		var role_slots: Array[int] = run.find_role_slots(role)
		var cap: int = int(run.role_slot_cap(role))
		if role_slots.size() < cap and (run.weapons as Array).size() < int(run.max_weapon_slots()):
			result["weapon_slot"] = (run.weapons as Array).size()
			result["mode"] = "equipped"
		else:
			var merge_slot := -1
			if bool(run.allows_quick_combine()):
				for s in role_slots:
					if str(run.weapons[s]["id"]) == id and int(run.weapons[s]["tier"]) == tier and tier < 3:
						merge_slot = s
						break
			if merge_slot >= 0:
				result["weapon_slot"] = merge_slot
				result["mode"] = "combined"
			else:
				var rep_slot := -1
				for s in role_slots:
					if not bool(run.is_weapon_natal(s)):
						rep_slot = s
						break
				if rep_slot >= 0:
					result["weapon_slot"] = rep_slot
					result["mode"] = "replaced"
					result["refund"] = int(run.weapon_sell_price(rep_slot))
				else:
					return {"ok": false, "mode": "full", "reason": "本命蛊不可直接替换"}
	else:
		var item: Dictionary = run.defs.items_by_id.get(id, {})
		if item.is_empty():
			return {"ok": false, "mode": "unavailable", "reason": "货品不可用"}
		var limit := int(item.get("max_nb", -1))
		if limit > 0 and int(run.items.get(id, 0)) >= limit:
			return {"ok": false, "mode": "capped", "reason": "已达持有上限"}
	var net_price := maxi(0, int(off.get("price", 0)) - int(result.get("refund", 0)))
	result["net_price"] = net_price
	if int(run.gold) < net_price:
		result["ok"] = false
		result["reason"] = "元石不足（需 %d）" % net_price
	return result


static func shop_attack_warning(run, off: Dictionary, status: Dictionary = {}) -> Dictionary:
	if off.is_empty() or str(off.get("kind", "")) != "weapon":
		return {}
	var resolved := status if not status.is_empty() else shop_offer_status(run, off)
	if not bool(resolved.get("ok", false)):
		return {}
	var mode := str(resolved.get("mode", ""))
	if mode not in ["combined", "replaced"]:
		return {}
	var predicted: Array = run.weapons.duplicate(true)
	var target := int(resolved.get("weapon_slot", -1))
	if target < 0 or target >= predicted.size():
		return {}
	var new_weapon: Dictionary = run._new_weapon_entry(str(off["id"]), int(off["tier"]))
	if mode == "combined":
		predicted[target]["tier"] = int(off["tier"]) + 1
	else:
		predicted[target] = new_weapon
	var weapon_name := str(off.get("name", "此蛊")).split("（")[0].split("(")[0]
	var operation := "合并后" if mode == "combined" else "替换后"
	var result: Dictionary = run.attack_loss_warning(predicted, operation, "%s为%d转" % [weapon_name, int(predicted[target]["tier"]) + 1])
	if not result.is_empty():
		result["mode"] = mode
		result["slot"] = target
	return result


static func shop_weapon_timing(run, off: Dictionary, status: Dictionary, stats: Dictionary) -> Dictionary:
	var mode: String = str(status["mode"])
	if mode not in ["equipped", "combined", "replaced", "full"]:
		return {}
	var slot: int = int(status.get("weapon_slot", -1))
	var weapon: Dictionary = run._new_weapon_entry(off["id"], off["tier"])
	var cultivation: Dictionary = run.cult
	if mode == "combined":
		weapon = (run.weapons[slot] as Dictionary).duplicate()
		weapon["tier"] = int(weapon["tier"]) + 1
	elif mode == "equipped" or mode == "replaced":
		var path: String = str(weapon["path"])
		var same_path_replace: bool = mode == "replaced" and slot >= 0 and slot < (run.weapons as Array).size() and str((run.weapons[slot] as Dictionary).get("path", "")) == path
		stats = run.compute_stats({}, "" if same_path_replace else path)
		cultivation = cultivation.duplicate()
		cultivation["proficiency"] = (run.cult.get("proficiency", {}) as Dictionary).duplicate()
		CULT_V2.add_proficiency(cultivation, path, 8.0, true)
	var w_path := str(weapon.get("path", (run.defs.weapons_by_id.get(str(weapon.get("id", "")), {}) as Dictionary).get("path", "moon")))
	var mods := DAO_TALENT.aggregate_path_mods(run.dao_talents, w_path, run.defs.paths)
	var rank: int = int(run.get_weapon_gu_rank(weapon))
	var frames: float = float(run._weapon_cooldown_frames(rank, run.weapon_tier_data(weapon)))
	var is_attack := not bool(run.is_utility_gu(str(weapon["id"])))
	if is_attack and w_path == "sword":
		SWORDS.apply_haste(run, str(weapon.id), mods)
	var cd: float = float(run._effective_weapon_cooldown(frames, stats, mods, 24.0 if not is_attack else 3.2))
	return {
		"essence": float(run._weapon_essence_cost(weapon, frames, float(mods.get("essence_save_pct", 0.0)), cultivation, slot if mode == "combined" else -1)),
		"cooldown": cd,
	}


static func buy_offer(run, slot: int) -> Dictionary:
	var offers: Array = run.shop_offers
	if slot < 0 or slot >= offers.size():
		return {"ok": false, "reason": "无效槽位"}
	var off: Dictionary = offers[slot]
	var status := shop_offer_status(run, off)
	if not bool(status["ok"]):
		return status
	var price: int = int(off.get("price", 0))
	var refund: int = int(status.get("refund", 0))
	var net_price: int = maxi(0, price - refund)
	var id: String = str(off["id"])
	match str(status["mode"]):
		"equipped":
			if not bool(run.add_weapon(id, int(off["tier"]))):
				return {"ok": false, "reason": "无法装配此蛊"}
		"combined":
			var target: int = int(status["weapon_slot"])
			run.weapons[target]["tier"] = int(off["tier"]) + 1
			run._record_owned_rank(id, int(off["tier"]) + 2)
			if int(run.insight.get("refinement", 0)) >= 50:
				run.gold = int(run.gold) + 15
			run.refresh_killer_moves()
		"replaced":
			var target: int = int(status["weapon_slot"])
			var replaced_w: Dictionary = run._new_weapon_entry(id, int(off["tier"]))
			run.weapons[target] = replaced_w
			run._record_owned_rank(id, int(replaced_w["tier"]) + 1)
			CULT_V2.add_proficiency(run.cult, str(replaced_w["path"]), 8.0, true)
			run.refresh_killer_moves()
		"item":
			if not bool(run.add_item(id)):
				return {"ok": false, "reason": "已达持有上限"}
	run.gold = int(run.gold) - net_price
	off["bought"] = true
	run.shop_locked[slot] = false
	return {"ok": true, "mode": status["mode"], "refund": refund, "net_price": net_price}
