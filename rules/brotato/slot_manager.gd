extends RefCounted

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const REFINE = preload("res://rules/brotato/refinement_system.gd")
const FEEDING = preload("res://rules/brotato/feeding_system.gd")


static func weapon_role(run, id: String) -> String:
	var k := str(((run.defs.weapons_by_id as Dictionary).get(id, {}) as Dictionary).get("kind", "ranged"))
	if k in ["defense", "movement", "control"]:
		return k
	return "attack"


static func attack_slot_cap(run) -> int:
	var tier_idx := SOUL.get_tier_index(float((run.soul as Dictionary).get("value", 10.0)))
	if tier_idx >= 5:
		return 4
	if tier_idx >= 3:
		return 3
	if tier_idx >= 1:
		return 2
	return 1


static func role_slot_cap(run, role: String) -> int:
	return attack_slot_cap(run) if role == "attack" else 1


static func max_weapon_slots(run) -> int:
	return attack_slot_cap(run) + 3


static func next_attack_slot_soul_req(run) -> Dictionary:
	var cap := attack_slot_cap(run)
	if cap <= 1:
		return {"slot": 2, "tier_name": "十人魂", "min": 100}
	if cap == 2:
		return {"slot": 3, "tier_name": "千人魂", "min": 700}
	if cap == 3:
		return {"slot": 4, "tier_name": "十万人魂", "min": 2500}
	return {}


static func find_role_slots(run, role: String) -> Array[int]:
	var out: Array[int] = []
	var weapons: Array = run.weapons
	for i in range(weapons.size()):
		if weapon_role(run, str(weapons[i]["id"])) == role:
			out.append(i)
	return out


static func find_role_slot(run, role: String) -> int:
	var weapons: Array = run.weapons
	for i in range(weapons.size()):
		if weapon_role(run, str(weapons[i]["id"])) == role:
			return i
	return -1


static func weapon_sell_price(run, slot: int) -> int:
	var weapons: Array = run.weapons
	if slot < 0 or slot >= weapons.size():
		return 0
	var td: Dictionary = run.weapon_tier_data(weapons[slot])
	return maxi(5, int(round(float(td.get("value", 15)) * 0.60)))


static func new_weapon_entry(run, fam_id: String, tier: int) -> Dictionary:
	var wdef: Dictionary = run.defs.weapons_by_id[fam_id]
	return {
		"id": fam_id,
		"tier": clampi(tier, int(wdef.get("minimum_tier", 0)), 3),
		"rank5": false,
		"path": str(wdef.get("path", "moon")),
		"kills": 0,
		"dmg": 0
	}


static func record_owned_rank(run, fam_id: String, rank: int) -> void:
	var cult: Dictionary = run.cult
	var m: Dictionary = cult.get("owned_gu_ranks", {})
	var arr: Array = m.get(fam_id, [])
	if not arr.has(rank):
		arr.append(rank)
		arr.sort()
	m[fam_id] = arr
	cult["owned_gu_ranks"] = m


static func add_weapon(run, fam_id: String, tier: int = 0) -> bool:
	var weapons: Array = run.weapons
	if weapons.size() >= max_weapon_slots(run) or not (run.defs.weapons_by_id as Dictionary).has(fam_id):
		return false
	var role := weapon_role(run, fam_id)
	if find_role_slots(run, role).size() >= role_slot_cap(run, role):
		return false
	var w := new_weapon_entry(run, fam_id, tier)
	weapons.append(w)
	record_owned_rank(run, fam_id, int(w["tier"]) + 1)
	CULT_V2.add_proficiency(run.cult, str(w["path"]), 8.0, true)
	run.refresh_killer_moves()
	return true


static func replace_weapon_in_slot(run, slot: int, new_fam_id: String, tier: int) -> bool:
	var weapons: Array = run.weapons
	if slot < 0 or slot >= weapons.size() or not (run.defs.weapons_by_id as Dictionary).has(new_fam_id):
		return false
	var old: Dictionary = weapons[slot]
	var role := weapon_role(run, new_fam_id)
	if weapon_role(run, str(old.id)) != role and find_role_slots(run, role).size() >= role_slot_cap(run, role):
		return false
	var path: String = str(((run.defs.weapons_by_id as Dictionary)[new_fam_id] as Dictionary).get("path", "moon"))
	weapons[slot] = {
		"id": new_fam_id,
		"tier": clampi(tier, 0, 3),
		"rank5": false,
		"path": path,
		"kills": int(old.get("kills", 0)),
		"dmg": int(old.get("dmg", 0))
	}
	inherit_natal_on_upgrade(run, slot, str(old["id"]), new_fam_id)
	run.refresh_killer_moves()
	return true


static func is_utility_gu(run, id: String) -> bool:
	return bool(((run.defs.weapons_by_id as Dictionary).get(id, {}) as Dictionary).get("utility", false))


static func equip_reserve_gu(run, id: String) -> bool:
	var items: Dictionary = run.items
	if not is_utility_gu(run, id) or int(items.get(id, 0)) <= 0 or not add_weapon(run, id):
		return false
	run.remove_item(id, 1)
	return true


static func is_weapon_natal(run, slot: int) -> bool:
	if slot < 0 or slot >= (run.weapons as Array).size():
		return false
	var nat: Dictionary = (run.refinement as Dictionary).get("natal_gu", {})
	return str(nat.get("type", "")) == "weapon" and int(nat.get("slot", -1)) == slot


static func natal_gu_profile(run) -> Dictionary:
	var nat: Dictionary = (run.refinement as Dictionary).get("natal_gu", {})
	if str(nat.get("id", "")) == "cicada":
		return {
			"name": "春秋蝉",
			"detail": "六转宙道 · 余 %d 次回溯 · 每次气运 -%d" % [maxi(0, 2 - int(run.cicada_uses)), int(run.cicada_luck_penalty_per_use())],
		}
	var slot := int(nat.get("slot", -1))
	if is_weapon_natal(run, slot):
		var weapon: Dictionary = run.weapons[slot]
		var wname := str(((run.defs.weapons_by_id as Dictionary).get(str(weapon["id"]), {}) as Dictionary).get("name", "主战蛊"))
		var rank: int = int(run.get_weapon_gu_rank(weapon))
		return {
			"name": wname.split("（")[0],
			"detail": "%d 转 · 本命已定" % rank,
		}
	return {"name": "尚未定蛊", "detail": "可在商铺立定一只本命蛊"}


static func natal_binding_block_reason(run, slot: int) -> String:
	if slot < 0 or slot >= (run.weapons as Array).size():
		return "无效武器槽位"
	var nat: Dictionary = (run.refinement as Dictionary).get("natal_gu", {})
	if bool(nat.get("locked", false)) or str(nat.get("id", "")) == "cicada":
		return "春秋蝉已锁定"
	if str(nat.get("id", "")) != "":
		return "本命蛊已绑定"
	return ""


static func bind_natal_weapon(run, slot: int) -> Dictionary:
	var reason := natal_binding_block_reason(run, slot)
	if not reason.is_empty():
		return {"ok": false, "reason": reason}
	var wid := str(run.weapons[slot]["id"])
	run.refinement["natal_gu"] = {"type": "weapon", "id": wid, "slot": slot, "locked": false}
	run.add_log("绑定本命蛊：%s" % str(((run.defs.weapons_by_id as Dictionary).get(wid, {}) as Dictionary).get("name", "")))
	return {"ok": true}


static func inherit_natal_on_upgrade(run, slot: int, _old_id: String, new_id: String) -> void:
	var nat: Dictionary = (run.refinement as Dictionary).get("natal_gu", {})
	if str(nat.get("type", "")) == "weapon" and int(nat.get("slot", -1)) == slot:
		nat["id"] = new_id


static func nurture_weapon(run, slot: int) -> Dictionary:
	var weapons: Array = run.weapons
	if slot < 0 or slot >= weapons.size():
		return {"ok": false, "reason": "无效槽位"}
	var ref: Dictionary = run.refinement
	if not REFINE.has_materials(ref, {"mortal": 1}):
		return {"ok": false, "reason": "需要 1 凡材"}
	var tkey := "slot_%d" % slot
	var inj: Dictionary = ref.get("injured_weapons", {})
	if int(inj.get(tkey, 0)) > 0:
		REFINE.spend_materials(ref, {"mortal": 1})
		inj.erase(tkey)
		run.add_log("温养愈合：%s 轻伤痊愈" % str(((run.defs.weapons_by_id as Dictionary)[weapons[slot]["id"]] as Dictionary).get("name", "")))
		return {"ok": true, "mode": "heal"}
	var nur: Dictionary = ref.get("nurtured_weapons", {})
	if bool(nur.get(tkey, false)):
		return {"ok": false, "reason": "已完成护持"}
	REFINE.spend_materials(ref, {"mortal": 1})
	nur[tkey] = true
	return {"ok": true, "mode": "nurture"}


static func dismantle_weapon(run, slot: int) -> Dictionary:
	var weapons: Array = run.weapons
	if weapons.size() <= 1 or slot < 0 or slot >= weapons.size():
		return {"ok": false, "reason": "至少保留 1 只武器蛊"}
	if is_weapon_natal(run, slot):
		return {"ok": false, "reason": "本命蛊受保护不可拆解"}
	var w: Dictionary = weapons[slot]
	var r: int = int(run.get_weapon_gu_rank(w))
	var p: String = str(w.get("path", ""))
	var yields := REFINE.get_dismantle_yield(r, int((run.insight as Dictionary).get("refinement", 0)))
	var ref: Dictionary = run.refinement
	REFINE.add_materials(ref, yields)
	if p != "":
		REFINE.add_dao_material(ref, p, 1)
	weapons.remove_at(slot)
	shift_slot_maps_after_remove(run, slot)
	run.refresh_killer_moves()
	run.add_log("拆解 %s：获精材与%s道痕精材 +1" % [str(((run.defs.weapons_by_id as Dictionary)[w["id"]] as Dictionary).get("name", "")), str(run.path_name(p))])
	return {"ok": true, "materials": yields, "dao_path": p}


static func shift_slot_maps_after_remove(run, removed_slot: int) -> void:
	var cult: Dictionary = run.cult
	var ref: Dictionary = run.refinement
	var weapons: Array = run.weapons
	var primary := int(cult.get("primary_weapon_slot", 0))
	if primary >= removed_slot:
		cult["primary_weapon_slot"] = primary - 1 if primary > removed_slot else 0
	for embryo in ref.get("embryos", []):
		var bound := int(embryo.get("weapon_slot", -1))
		if bound >= removed_slot:
			embryo["weapon_slot"] = bound - 1 if bound > removed_slot else -1
	var nat: Dictionary = ref.get("natal_gu", {})
	if str(nat.get("type", "")) == "weapon":
		var ns: int = int(nat.get("slot", -1))
		if ns > removed_slot:
			nat["slot"] = ns - 1
		elif ns == removed_slot:
			nat.clear()
	for map_key in ["injured_weapons", "nurtured_weapons"]:
		var states: Dictionary = ref.get(map_key, {})
		for slot in range(removed_slot, weapons.size()):
			var slot_key := "slot_%d" % slot
			var next_key := "slot_%d" % (slot + 1)
			if states.has(next_key):
				states[slot_key] = states[next_key]
			else:
				states.erase(slot_key)
		states.erase("slot_%d" % weapons.size())
	FEEDING.shift_after_remove(cult, removed_slot, weapons.size())


static func sell_weapon(run, slot: int) -> Dictionary:
	var weapons: Array = run.weapons
	if weapons.size() <= 1 or slot < 0 or slot >= weapons.size():
		return {"ok": false, "reason": "至少保留 1 只武器蛊"}
	if is_weapon_natal(run, slot):
		return {"ok": false, "reason": "本命蛊不可售出"}
	var w: Dictionary = weapons[slot]
	var td: Dictionary = run.weapon_tier_data(w)
	var refund := maxi(5, int(round(float(td.get("value", 15)) * 0.60)))
	run.gold = int(run.gold) + refund
	weapons.remove_at(slot)
	shift_slot_maps_after_remove(run, slot)
	run.refresh_killer_moves()
	return {"ok": true, "gold": refund}


static func combine_weapon_slot(run, slot: int) -> Dictionary:
	if not bool(run.allows_quick_combine()):
		return {"ok": false, "reason": "硬核与地牢仅限炼蛊炉按方升炼"}
	var weapons: Array = run.weapons
	if slot < 0 or slot >= weapons.size():
		return {"ok": false, "reason": "无效槽位"}
	var w: Dictionary = weapons[slot]
	var tier: int = int(w.get("tier", 0))
	if tier >= 3:
		return {"ok": false, "reason": "已达 4 转，请于炼蛊台破境 5 转"}
	for other_slot in range(weapons.size()):
		if other_slot == slot or weapons[other_slot]["id"] != w["id"] or int(weapons[other_slot]["tier"]) != tier:
			continue
		var upgraded_slot := slot
		var consumed_slot := other_slot
		if is_weapon_natal(run, other_slot):
			upgraded_slot = other_slot
			consumed_slot = slot
		weapons[upgraded_slot]["tier"] = tier + 1
		record_owned_rank(run, str(w["id"]), tier + 2)
		weapons.remove_at(consumed_slot)
		shift_slot_maps_after_remove(run, consumed_slot)
		if consumed_slot < upgraded_slot:
			upgraded_slot -= 1
		if int((run.insight as Dictionary).get("refinement", 0)) >= 50:
			run.gold = int(run.gold) + 15
		run.refresh_killer_moves()
		return {"ok": true, "new_tier": tier + 1, "weapon_slot": upgraded_slot}
	return {"ok": false, "reason": "缺少另一只同种同转武器"}
