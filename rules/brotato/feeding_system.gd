extends RefCounted

# 养蛊食性生态与断粮状态机（纯规则层）
# 状态统一挂在 cult["feeding"]，避免改变 weapons 字典必需结构，天然兼容旧档与地牢校验器。

const HARDCORE_LOSS_CHANCE := 0.15


static func diet_profile(gu_id: String, gu_path: String, gu_rank: int) -> Dictionary:
	var rank := clampi(gu_rank, 1, 5)
	var proxy := ceili(float(rank) / 2.0)
	if gu_id == "cicada":
		return {"food_key": "time", "food_name": "光阴（免口粮）", "cycle": 0, "qty": 0, "proxy_gold": 0, "exempt": true}
	if gu_id in ["weapon_ri_moon_blade", "weapon_ri_moon_radiance", "item_ri_little_light_gu"]:
		return {"food_key": "flower", "food_name": "月兰花瓣", "cycle": 1, "qty": 1, "proxy_gold": proxy, "exempt": false}
	if gu_id == "item_ri_jade_skin_gu":
		return {"food_key": "jade", "food_name": "玉石", "cycle": 1, "qty": 1, "proxy_gold": proxy, "exempt": false}
	if gu_id == "item_ri_white_jade_gu":
		return {"food_key": "jade", "food_name": "玉石", "cycle": 2, "qty": 4, "proxy_gold": proxy, "exempt": false}
	if gu_id in ["weapon_ri_white_boar_gu", "weapon_ri_blood_moon"] or gu_path == "blood":
		return {"food_key": "flesh", "food_name": "兽肉/鲜血", "cycle": 1, "qty": 1, "proxy_gold": proxy, "exempt": false}
	if gu_id.begins_with("item_ri_liquor_worm_"):
		return {"food_key": "wine", "food_name": "醇酒", "cycle": 1, "qty": 1, "proxy_gold": proxy, "exempt": false}
	if gu_path in ["soul", "enslavement", "wisdom"]:
		return {"food_key": "soul_wisp", "food_name": "魂念", "cycle": 1, "qty": 1, "proxy_gold": proxy, "exempt": false}
	return {"food_key": "gold", "food_name": "元石代购", "cycle": 1, "qty": 1, "proxy_gold": proxy, "exempt": false}


static func ensure_state(cult: Dictionary) -> Dictionary:
	if not cult.has("feeding") or not (cult["feeding"] is Dictionary):
		cult["feeding"] = {"missed": {}, "dormant": {}, "battle_serial": 0}
	var fs: Dictionary = cult["feeding"]
	if not (fs.get("missed") is Dictionary):
		fs["missed"] = {}
	if not (fs.get("dormant") is Dictionary):
		fs["dormant"] = {}
	if not fs.has("battle_serial"):
		fs["battle_serial"] = 0
	return fs


static func missed_count(cult: Dictionary, slot: int) -> int:
	if not cult.has("feeding") or not (cult["feeding"] is Dictionary):
		return 0
	return int(((cult["feeding"] as Dictionary).get("missed", {}) as Dictionary).get("slot_%d" % slot, 0))


static func is_dormant(cult: Dictionary, slot: int) -> bool:
	if not cult.has("feeding") or not (cult["feeding"] is Dictionary):
		return false
	return bool(((cult["feeding"] as Dictionary).get("dormant", {}) as Dictionary).get("slot_%d" % slot, false))


static func is_hungry(cult: Dictionary, slot: int) -> bool:
	if is_dormant(cult, slot):
		return false
	if missed_count(cult, slot) >= 1:
		return true
	var fs: Dictionary = cult.get("feeding", {})
	if fs.has("due"):
		return int(fs.due.get("slot_%d" % slot, 0)) > 0
	# Very old saves have a single amount and no affected-slot data yet.
	return fs.get("missed", {}).is_empty() and fs.get("dormant", {}).is_empty() and int(cult.get("gu_feed_due", 0)) > 0


static func _total(cult: Dictionary, fs: Dictionary) -> void:
	var total := 0
	for amount in fs.due.values():
		total += int(amount)
	cult.gu_feed_due = total


# Keep the amount due when the missed meal occurred. Upgrading tomorrow
# cannot increase yesterday's bill. Split aggregate-only legacy saves lazily.
static func slot_cost(run, slot: int) -> int:
	var fs := ensure_state(run.cult)
	if not fs.has("due"):
		var remaining := int(run.cult.get("gu_feed_due", 0))
		var pending := {}
		for i in run.weapons.size():
			if not is_hungry(run.cult, i) and not is_dormant(run.cult, i):
				continue
			var amount := mini(remaining, int(run.weapon_diet_profile(i).proxy_gold))
			if amount > 0:
				pending["slot_%d" % i] = amount
				remaining -= amount
		fs.due = pending
		_total(run.cult, fs)
	return int(fs.due.get("slot_%d" % slot, 0))


static func clear_all_hunger(cult: Dictionary) -> void:
	if not cult.has("feeding") or not (cult["feeding"] is Dictionary):
		return
	var fs: Dictionary = cult["feeding"]
	fs["missed"] = {}
	fs["dormant"] = {}
	fs.erase("due")
	cult.gu_feed_due = 0


static func clear_slot_hunger(cult: Dictionary, slot: int) -> void:
	var fs := ensure_state(cult)
	var key := "slot_%d" % slot
	(fs["missed"] as Dictionary).erase(key)
	(fs["dormant"] as Dictionary).erase(key)
	if fs.has("due"):
		fs.due.erase(key)
		_total(cult, fs)


static func shift_after_remove(cult: Dictionary, removed_slot: int, new_weapon_count: int) -> void:
	if not cult.has("feeding") or not (cult["feeding"] is Dictionary):
		return
	var fs: Dictionary = cult["feeding"]
	for map_key in ["missed", "dormant", "due"]:
		if not fs.has(map_key):
			continue
		var states: Dictionary = fs.get(map_key, {})
		for slot in range(removed_slot, new_weapon_count):
			var cur_key := "slot_%d" % slot
			var next_key := "slot_%d" % (slot + 1)
			if states.has(next_key):
				states[cur_key] = states[next_key]
			else:
				states.erase(cur_key)
		states.erase("slot_%d" % new_weapon_count)
		fs[map_key] = states
	if fs.has("due"):
		_total(cult, fs)


static func bump_battle_serial(cult: Dictionary) -> int:
	var fs := ensure_state(cult)
	fs["battle_serial"] = int(fs.get("battle_serial", 0)) + 1
	return int(fs["battle_serial"])


static func on_upkeep_unpaid(run) -> Array[String]:
	var cult: Dictionary = run.cult
	var fs := ensure_state(cult)
	bump_battle_serial(cult)
	var missed: Dictionary = fs["missed"]
	var dormant: Dictionary = fs["dormant"]
	var losses: Array[String] = []
	var is_hc: bool = bool(run.is_hardcore())
	fs.due = {}

	for slot in range(run.weapons.size() - 1, -1, -1):
		var key := "slot_%d" % slot
		var w: Dictionary = run.weapons[slot]
		var wid := str(w["id"])
		var prof := diet_profile(wid, str(w.get("path", "")), int(run.get_weapon_gu_rank(w)))
		if bool(prof["exempt"]):
			continue
		fs.due[key] = int(prof.proxy_gold)
		if not is_hc:
			missed[key] = 1
			dormant.erase(key)
			continue
		var next_m := int(missed.get(key, 0)) + 1
		missed[key] = next_m
		if next_m >= 2:
			dormant[key] = true
		if next_m >= 3 and not bool(run.is_weapon_natal(slot)) and run.weapons.size() > 1:
			if (run.rng as RandomNumberGenerator).randf() < HARDCORE_LOSS_CHANCE:
				var wname := str(((run.defs.weapons_by_id as Dictionary).get(wid, {}) as Dictionary).get("name", wid))
				losses.append(wname)
				run.weapons.remove_at(slot)
				run._shift_slot_maps_after_remove(slot)
				run.add_log("欠粮断供：%s 逃逸/饿毙！" % wname)
	_total(cult, fs)
	if not losses.is_empty():
		run.refresh_killer_moves()
	return losses
