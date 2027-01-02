extends RefCounted

# 自创杀招推演规则（纯规则层，无 UI/渲染依赖）
# 约束：魂魄阶 × 核心流派熟练度双约束；先开放已验收的 cone / ring 两形态，其余 6 形态置灰标明原因。

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")

const MAX_BLUEPRINTS := 12
const CORE_COST := 38.0
const AUX_COST := 10.0

const MORPHOLOGIES := {
	"cone": {"name": "扇斩", "enabled": true, "reason": ""},
	"ring": {"name": "震环", "enabled": true, "reason": ""},
	"corridor": {"name": "贯线", "enabled": false, "reason": "该形态待后续验收开放"},
	"sweeping_rect": {"name": "横压", "enabled": false, "reason": "该形态待后续验收开放"},
	"polyline_grid": {"name": "阵线", "enabled": false, "reason": "该形态待后续验收开放"},
	"chain_polygon": {"name": "连锁", "enabled": false, "reason": "该形态待后续验收开放"},
	"trail_ribbon": {"name": "拖尾", "enabled": false, "reason": "该形态待后续验收开放"},
	"buff_transform": {"name": "化身", "enabled": false, "reason": "该形态待后续验收开放"},
}

const MORPH_ORDER: Array[String] = [
	"cone", "ring", "corridor", "sweeping_rect",
	"polyline_grid", "chain_polygon", "trail_ribbon", "buff_transform",
]

const AUX_ROLES := {
	"guard": "起手护持",
	"control": "前置控场",
	"morph": "变阵扩展",
	"finisher": "收势强化",
}

const AUX_ROLE_ORDER: Array[String] = ["finisher", "control", "morph", "guard"]


static func soul_aux_cap(soul: Dictionary) -> int:
	var idx := SOUL.get_tier_index(float(soul.get("value", 10.0)))
	if idx >= 4: # 万人魂起
		return 3
	if idx >= 1: # 十人至千人魂
		return 2
	return 1 # 常人魂


static func path_proficiency(cult: Dictionary, path: String) -> float:
	if path.is_empty():
		return 0.0
	return float((cult.get("proficiency", {}) as Dictionary).get(path, 0.0))


static func path_aux_cap(cult: Dictionary, path: String) -> int:
	var prof := path_proficiency(cult, path)
	if prof < 1.0:
		return 0 # 未入门不可定型
	if prof >= 1501.0: # 宗师起
		return 3
	if prof >= 101.0: # 准大师至准宗师
		return 2
	return 1 # 普通


static func max_aux_count(run, core_path: String) -> int:
	return mini(soul_aux_cap(run.soul), path_aux_cap(run.cult, core_path))


static func can_cross_path(cult: Dictionary, core_path: String) -> bool:
	return path_proficiency(cult, core_path) >= 101.0


static func mind_concurrency(run) -> int:
	var tier := SOUL.get_tier_index(float(run.soul.get("value", 10.0)))
	return 4 if tier >= 5 else (3 if tier >= 3 else (2 if tier >= 1 else 1))


static func foreign_gu(run, core_id: String, gid: String) -> bool:
	return _gu_path(run, gid) != _gu_path(run, core_id) and not (
		core_id == "weapon_ri_moon_blade" and gid == "item_ri_little_light_gu")


static func cross_path_blocker(run, core_id: String, gid: String) -> String:
	var core_path := _gu_path(run, core_id)
	if not can_cross_path(run.cult, core_path):
		return "%s未达准大师（101），不可跨道搭配「%s」" % [run.path_name(core_path), _gu_name(run, gid)]
	var path := _gu_path(run, gid)
	if path_proficiency(run.cult, path) < 1.0:
		return "辅道%s尚未入门（熟练度需≥1）" % run.path_name(path)
	return ""


static func power_multiplier(aux_count: int) -> float:
	return 1.25 + 0.18 * aux_count


static func base_cooldown(aux_count: int) -> float:
	return clampf(7.5 + 1.5 * aux_count, 7.5, 13.5)


static func base_cost(aux_count: int, cross_count: int) -> float:
	return (CORE_COST + AUX_COST * aux_count) * (1.0 + 0.12 * cross_count)


# A stronger, dormant copy must not lend its rank or damage to a usable Gu.
static func best_slot_for(run, gu_id: String, require_active: bool) -> int:
	var best := -1
	var rank := -1
	for i in run.weapons.size():
		if run.weapons[i].id != gu_id or (require_active and not run.can_activate_weapon(i)):
			continue
		var current: int = run.get_weapon_gu_rank(run.weapons[i])
		if current > rank:
			rank = current
			best = i
	return best


static func mastery_stage_name(casts: int) -> String:
	if casts >= 15:
		return "炉火纯青"
	if casts >= 5:
		return "熟稔"
	return "初创"


static func channel_time_mult(casts: int) -> float:
	if casts >= 15:
		return 0.80
	if casts >= 5:
		return 1.00
	return 1.25


static func _gu_def(run, gu_id: String) -> Dictionary:
	if run.defs.weapons_by_id.has(gu_id):
		return run.defs.weapons_by_id[gu_id]
	return run.defs.items_by_id.get(gu_id, {})


static func _gu_name(run, gu_id: String) -> String:
	var d := _gu_def(run, gu_id)
	return str(d.get("name", gu_id)).split("（")[0]


static func _gu_path(run, gu_id: String) -> String:
	return str(_gu_def(run, gu_id).get("path", "moon"))


static func _equipped_counts(run, require_activatable: bool = false) -> Dictionary:
	var out := {}
	for slot in range(run.weapons.size()):
		if require_activatable and not bool(run.can_activate_weapon(slot)):
			continue
		var wid := str(run.weapons[slot]["id"])
		out[wid] = int(out.get(wid, 0)) + 1
	return out


static func _available_aux_count(run, gu_id: String, equipped: Dictionary) -> int:
	if bool(run.is_utility_gu(gu_id)) or bool(run.defs.weapons_by_id.has(gu_id)):
		# Equipped weapon/utility Gu must come from active slots, never borrowed from reserve bag.
		return int(equipped.get(gu_id, 0))
	return int(run.items.get(gu_id, 0))


static func aux_error(run, id: String) -> String:
	var definition := _gu_def(run, id)
	if definition.is_empty():
		return "包含未知辅蛊定义"
	if definition.get("cosmetic", false):
		return "「%s」仅改变外观，不能用作辅蛊" % _gu_name(run, id)
	# Brewing ingredients are not Gu. The five ranks of liquor worm are.
	if id.begins_with("item_ri_liquor_") and not id.begins_with("item_ri_liquor_worm_"):
		return "酿酒材料不能用作辅蛊"
	if id == "item_ri_eternal_aperture_gu":
		return "「%s」不能用作辅蛊" % _gu_name(run, id)
	return ""


static func validate_and_preview(run, draft: Dictionary, stats := {}, require_active := false, check_only := false) -> Dictionary:
	var morph := str(draft.get("morphology", "cone"))
	if not MORPHOLOGIES.has(morph):
		return {"ok": false, "reason": "未知杀招形态"}
	var m_info: Dictionary = MORPHOLOGIES[morph]
	if not bool(m_info["enabled"]):
		return {"ok": false, "reason": str(m_info["reason"])}

	var core_id := str(draft.get("core_gu_id", ""))
	if core_id.is_empty() or not run.defs.weapons_by_id.has(core_id):
		return {"ok": false, "reason": "请先选择一只已装备的核心攻击蛊"}
	if bool(run.is_utility_gu(core_id)):
		return {"ok": false, "reason": "核心须为可催动的攻击蛊"}
	var equipped := _equipped_counts(run, require_active)
	if int(equipped.get(core_id, 0)) <= 0:
		return {"ok": false, "reason": "核心蛊未装备在蛊槽中"}

	var core_path := _gu_path(run, core_id)
	var aux_cap := max_aux_count(run, core_path)
	if aux_cap <= 0:
		return {"ok": false, "reason": "%s尚未入门（熟练度需≥1），不可定型杀招" % run.path_name(core_path)}

	if not draft.get("aux_list", []) is Array:
		return {"ok": false, "reason": "无效辅蛊组合"}
	var raw_aux: Array = draft.get("aux_list", [])
	if raw_aux.is_empty():
		return {"ok": false, "reason": "至少选择 1 只辅蛊（1～%d）" % aux_cap}
	if raw_aux.size() > aux_cap:
		return {"ok": false, "reason": "当前魂魄与流派境界最多容纳 %d 只辅蛊" % aux_cap}

	var used := {core_id: 1}
	var cross_count := 0
	var has_guard := false
	var has_control := false
	var has_morph := false
	var has_finisher := false
	var aux_clean: Array = []
	var req_gu: Array = [{"gu_id": core_id, "gu_name": _gu_name(run, core_id), "count": 1, "type": "weapon", "role": "core"}]
	var comp_paths: Array[String] = [core_path]

	for entry in raw_aux:
		var gid := str(entry.get("gu_id", "")) if entry is Dictionary else str(entry)
		var role := str(entry.get("role", "finisher")) if entry is Dictionary else "finisher"
		if not AUX_ROLES.has(role):
			return {"ok": false, "reason": "未知辅蛊用途"}
		var error := aux_error(run, gid)
		if not error.is_empty():
			return {"ok": false, "reason": error}
		var avail := _available_aux_count(run, gid, equipped)
		var next_need := int(used.get(gid, 0)) + 1
		if next_need > avail:
			if bool(run.is_utility_gu(gid)) and int(run.items.get(gid, 0)) > 0:
				return {"ok": false, "reason": "功能蛊「%s」须先装备在槽中，不可从备用囊借用" % _gu_name(run, gid)}
			return {"ok": false, "reason": "「%s」可用数量不足（需 %d / 实有 %d）" % [_gu_name(run, gid), next_need, avail]}
		used[gid] = next_need

		var apath := _gu_path(run, gid)
		if foreign_gu(run, core_id, gid):
			var blocker := cross_path_blocker(run, core_id, gid)
			if not blocker.is_empty():
				return {"ok": false, "reason": blocker}
			cross_count += 1
		comp_paths.append(apath)
		match role:
			"guard": has_guard = true
			"control": has_control = true
			"morph": has_morph = true
			"finisher": has_finisher = true
		var is_w := bool(run.defs.weapons_by_id.has(gid))
		aux_clean.append({"gu_id": gid, "role": role})
		req_gu.append({"gu_id": gid, "gu_name": _gu_name(run, gid), "count": 1, "type": "weapon" if is_w else "item", "role": role})

	if check_only:
		return {"ok": true}
	var best_slot := best_slot_for(run, core_id, require_active)
	var core_dmg := 18.0
	var core_range := 220.0
	if best_slot >= 0:
		var ws: Dictionary = run.effective_weapon_stats(best_slot, run.compute_stats() if stats.is_empty() else stats)
		core_dmg = float(ws.get("damage", 18.0))
		core_range = float(ws.get("range", 220.0))

	var aux_cnt := aux_clean.size()
	var km_dmg := core_dmg * power_multiplier(aux_cnt)
	var km_rad := clampf((150.0 if morph == "ring" else 170.0) + 18.0 * float(aux_cnt), 130.0, 320.0)
	if has_morph:
		km_rad *= 1.22
	var km_range := clampf(maxf(core_range, km_rad), 160.0, 360.0)
	var casts := int(draft.get("mastery_casts", 0))
	var k_name := str(draft.get("name", "")).strip_edges()
	if k_name.is_empty():
		k_name = "%s·%s式" % [_gu_name(run, core_id).left(3), str(m_info["name"])]

	var km_id := str(draft.get("id", ""))
	var core_def := _gu_def(run, core_id)
	var km := {
		"id": km_id,
		"name": k_name,
		"is_custom": true,
		"active": true,
		"missing": [],
		"path": core_path,
		"morphology": morph,
		"core_gu_id": core_id,
		"aux_list": aux_clean,
		"component_paths": comp_paths,
		"required_gu": req_gu,
		"alternate_required_gu": [],
		"damage": km_dmg,
		"radius": km_rad,
		"range": km_range,
		"cooldown": base_cooldown(aux_cnt),
		"essence_cost": base_cost(aux_cnt, cross_count),
		"cross_path_count": cross_count,
		"has_guard": has_guard,
		"has_control": has_control,
		"has_morph": has_morph,
		"has_finisher": has_finisher,
		"mastery_casts": casts,
		"scaling": {},
		"icon": str(core_def.get("icon", "")),
		"description": "自创%s · %d辅%s%s" % [
			str(m_info["name"]), aux_cnt,
			" · 跨%d道" % cross_count if cross_count > 0 else "",
			" · 收势+20%" if has_finisher else "",
		],
	}
	return {"ok": true, "km": km, "aux_cap": aux_cap, "cross_path_count": cross_count}


static func matches_strict_components(run, km: Dictionary, require_activatable: bool = false) -> Dictionary:
	var req_list: Array = km.get("required_gu", [])
	if req_list.is_empty():
		return {"ok": false, "missing": ["空招式"]}
	var equipped := _equipped_counts(run, require_activatable)
	var need := {}
	for req in req_list:
		var gid := str(req.get("gu_id", ""))
		var cnt := maxi(1, int(req.get("count", 1)))
		need[gid] = int(need.get(gid, 0)) + cnt
	var missing: Array[String] = []
	for gid in need.keys():
		var required_n := int(need[gid])
		var avail := _available_aux_count(run, str(gid), equipped)
		if avail < required_n or not aux_error(run, gid).is_empty():
			missing.append(_gu_name(run, str(gid)))
	return {"ok": missing.is_empty(), "missing": missing}


static func to_blueprint(km: Dictionary) -> Dictionary:
	return {
		"v": 1,
		"id": str(km.get("id", "")),
		"name": str(km.get("name", "自创杀招")),
		"core_gu_id": str(km.get("core_gu_id", "")),
		"aux_list": (km.get("aux_list", []) as Array).duplicate(true),
		"morphology": str(km.get("morphology", "cone")),
	}


static func from_blueprint(run, bp: Dictionary) -> Dictionary:
	if not bp is Dictionary or str(bp.get("core_gu_id", "")).is_empty():
		return {"ok": false, "reason": "无效招谱"}
	if not run.defs.weapons_by_id.has(bp.core_gu_id) or run.is_utility_gu(bp.core_gu_id):
		return {"ok": false, "reason": "未知或无效的核心蛊"}
	if not bp.get("aux_list") is Array or bp.aux_list.size() < 1 or bp.aux_list.size() > 3:
		return {"ok": false, "reason": "无效的辅蛊数量"}
	for part in bp.aux_list:
		if not part is Dictionary or not AUX_ROLES.has(part.get("role")):
			return {"ok": false, "reason": "未知的辅蛊或用途"}
		# Invalid components must never enter the recoverable missing-Gu draft below.
		var error := aux_error(run, str(part.get("gu_id", "")))
		if not error.is_empty():
			return {"ok": false, "reason": error}
	# Never accept inherited mastery, damage or an activation flag from a blueprint.
	var res := validate_and_preview(run, to_blueprint(bp))
	if bool(res["ok"]):
		return res
	var morph := str(bp.get("morphology", "cone"))
	if not MORPHOLOGIES.has(morph) or not bool(MORPHOLOGIES[morph]["enabled"]):
		return res
	var core_id := str(bp.get("core_gu_id", ""))
	var req_gu: Array = [{"gu_id": core_id, "gu_name": _gu_name(run, core_id), "count": 1, "type": "weapon", "role": "core"}]
	for entry in bp.get("aux_list", []):
		if entry is Dictionary:
			var gid := str(entry.get("gu_id", ""))
			req_gu.append({"gu_id": gid, "gu_name": _gu_name(run, gid), "count": 1, "type": "weapon" if run.defs.weapons_by_id.has(gid) else "item", "role": str(entry.get("role", "finisher"))})
	var draft_km := {
		"id": str(bp.get("id", "")),
		"name": str(bp.get("name", "草稿杀招")),
		"is_custom": true,
		"active": false,
		"missing": [str(res.get("reason", "缺件"))],
		"path": _gu_path(run, core_id),
		"morphology": morph,
		"core_gu_id": core_id,
		"aux_list": (bp.get("aux_list", []) as Array).duplicate(true),
		"required_gu": req_gu,
		"alternate_required_gu": [],
		"damage": 0.0,
		"radius": 150.0,
		"range": 180.0,
		"cooldown": 9.0,
		"essence_cost": 48.0,
		"cross_path_count": 0,
		"has_guard": false,
		"has_control": false,
		"has_morph": false,
		"has_finisher": false,
		"mastery_casts": 0,
		"scaling": {},
		"icon": str(_gu_def(run, core_id).get("icon", "")),
		"description": "招谱草稿（%s）" % str(res.get("reason", "缺件")),
	}
	return {"ok": true, "draft": true, "km": draft_km, "reason": str(res.get("reason", "缺件"))}
