extends RefCounted

const EXTREME = preload("res://rules/brotato/extreme_system.gd")

const ZHUAN_NAMES: Array[String] = ["", "一转青铜", "二转赤铁", "三转白银", "四转黄金", "五转紫晶"]
const JIEDUAN_NAMES: Array[String] = ["", "初阶", "中阶", "高阶", "巅峰"]
const GRADE_LABELS := {
	"extreme": "十绝体",
	"jia": "甲等",
	"yi": "乙等",
	"bing": "丙等",
	"ding": "丁等"
}

const ESSENCE_STAGE_NAMES := {
	1: ["", "翠绿", "苍绿", "深绿", "墨绿"],
	2: ["", "浅红", "绯红", "深红", "暗红"],
	3: ["", "淡银", "花银", "亮银", "雪银"],
	4: ["", "淡金", "亮金", "精金", "真金"],
	5: ["", "淡紫", "嫣紫", "深紫", "晶紫"]
}

const ESSENCE_STAGE_COLORS := {
	1: [Color(0.25, 0.64, 0.48), Color(0.63, 0.87, 0.71), Color(0.44, 0.78, 0.58), Color(0.27, 0.68, 0.49), Color(0.22, 0.59, 0.42)],
	2: [Color(0.83, 0.29, 0.23), Color(0.98, 0.68, 0.68), Color(0.94, 0.52, 0.56), Color(0.89, 0.41, 0.47), Color(0.83, 0.34, 0.41)],
	3: [Color(0.86, 0.89, 0.93), Color(0.88, 0.91, 0.95), Color(0.78, 0.84, 0.89), Color(0.69, 0.76, 0.84), Color(0.61, 0.68, 0.76)],
	4: [Color(0.95, 0.76, 0.31), Color(0.98, 0.91, 0.68), Color(0.95, 0.81, 0.47), Color(0.91, 0.71, 0.29), Color(0.85, 0.64, 0.21)],
	5: [Color(0.66, 0.39, 0.96), Color(0.88, 0.78, 0.97), Color(0.84, 0.65, 0.94), Color(0.70, 0.54, 0.93), Color(0.64, 0.45, 0.89)]
}

const V2_STAGE_COST_FACTORS: Array[float] = [1.0, 0.85, 0.70, 0.55]
const BREAKTHROUGH_EQUIV_COSTS := {1: 300.0, 2: 440.0, 3: 600.0, 4: 800.0}
const LIQUOR_PURIFY_INPUT := 100.0
const LIQUOR_PURIFY_OUTPUT := 50.0
const LIQUOR_PURIFY_EQUIV_MULT := 2.4
const MAX_LIQUOR_PURIFY_WAVE := 2
const ESSENCE_LOW_RATIO := 0.20
const ESSENCE_RICH_RATIO := 0.70
const ESSENCE_LOW_POWER := 0.85
const ESSENCE_RICH_POWER := 1.12
const MANUAL_STONE_RESTORE_RATIOS: Array[float] = [0.45, 0.36, 0.28, 0.21, 0.15]
const AUTO_STONE_RESTORE_RATIOS: Array[float] = [0.25, 0.20, 0.15, 0.11, 0.08]
const V2_ESSENCE_POLICIES: Array[String] = ["balanced", "killer_move", "primary_gu"]
const POLICY_LABELS := {
	"balanced": "均衡分配",
	"killer_move": "优先杀招",
	"primary_gu": "优先主蛊"
}
const LIQUOR_ITEM_IDS: Array[String] = [
	"item_ri_liquor_worm_1",
	"item_ri_liquor_worm_2",
	"item_ri_liquor_worm_3",
	"item_ri_liquor_worm_4",
	"item_ri_liquor_worm_5"
]

const BREAKTHROUGH_PERK_ORDER: Array[String] = [
	"ningyuan", "yongquan", "jieshi", "shazhao_yinyuan",
	"houji", "yazhi", "yizhan", "juejing"
]

const BREAKTHROUGH_PERKS := {
	"ningyuan": {"id": "ningyuan", "title": "凝元诀", "desc": "武器与杀招真元消耗降低 20%。"},
	"yongquan": {"id": "yongquan", "title": "涌泉窍", "desc": "真元自然恢复速度提高 35%。"},
	"jieshi": {"id": "jieshi", "title": "借石还魂", "desc": "碎石消耗减半，并提升 25% 攻速 2.5 秒。"},
	"shazhao_yinyuan": {"id": "shazhao_yinyuan", "title": "杀招引元", "desc": "催动杀招后返还 35% 所耗真元。"},
	"houji": {"id": "houji", "title": "厚积薄发", "desc": "真元达到 70% 时，额外再提高 12% 武器威能。"},
	"yazhi": {"id": "yazhi", "title": "真元压制", "desc": "高转催动低转蛊时，每转威能加成由 5% 提高至 9%。"},
	"yizhan": {"id": "yizhan", "title": "以战养窍", "desc": "战斗耗元折算的窍壁磨砺提高至 19%，每波上限提高至 55%。"},
	"juejing": {"id": "juejing", "title": "绝境聚气", "desc": "真元枯竭期从 1.2 秒缩短至 0.6 秒。"}
}

const PROFICIENCY_STAGES := [
	{"threshold": 0.0, "name": "无", "cost_save": 0.00, "crit": 0.00, "km_cd_save": 0.00, "km_cost_save": 0.00, "mitigation": 0.00, "gm_boost": false},
	{"threshold": 1.0, "name": "普通", "cost_save": 0.05, "cost": 0.05, "crit": 0.00, "km_cd_save": 0.00, "km_cost_save": 0.00, "mitigation": 0.00, "gm_boost": false},
	{"threshold": 101.0, "name": "准大师", "cost_save": 0.10, "crit": 0.05, "km_cd_save": 0.00, "km_cost_save": 0.00, "mitigation": 0.00, "gm_boost": false},
	{"threshold": 301.0, "name": "大师", "cost_save": 0.16, "crit": 0.07, "km_cd_save": 0.12, "km_cost_save": 0.16, "mitigation": 0.00, "gm_boost": false},
	{"threshold": 701.0, "name": "准宗师", "cost_save": 0.22, "crit": 0.09, "km_cd_save": 0.18, "km_cost_save": 0.22, "mitigation": 0.30, "gm_boost": false},
	{"threshold": 1501.0, "name": "宗师", "cost_save": 0.27, "crit": 0.11, "km_cd_save": 0.24, "km_cost_save": 0.26, "mitigation": 0.65, "gm_boost": false},
	{"threshold": 2201.0, "name": "准大宗师", "cost_save": 0.31, "crit": 0.13, "km_cd_save": 0.30, "km_cost_save": 0.30, "mitigation": 0.85, "gm_boost": false},
	{"threshold": 3001.0, "name": "大宗师", "cost_save": 0.35, "crit": 0.15, "km_cd_save": 0.35, "km_cost_save": 0.35, "mitigation": 1.00, "gm_boost": true},
	{"threshold": 3801.0, "name": "准无上大宗师", "cost_save": 0.38, "crit": 0.18, "km_cd_save": 0.40, "km_cost_save": 0.38, "mitigation": 1.00, "gm_boost": true},
	{"threshold": 4501.0, "name": "无上大宗师", "cost_save": 0.42, "crit": 0.20, "km_cd_save": 0.45, "km_cost_save": 0.42, "mitigation": 1.00, "gm_boost": true}
]
const PROFICIENCY_CAPS: Array[float] = [100.0, 300.0, 700.0, 1500.0, 3000.0]


static func new_cultivation(paths: Array) -> Dictionary:
	var prof := {}
	for p in paths:
		prof[str(p)] = 0.0
	return {
		"rules_version": 2,
		"awakened": false,
		"kongqiao": 0,
		"grade": "bing",
		"physique_key": "",
		"tizhi_path": "",
		"zhuanshu": 1,
		"jieduan": 1,
		"zuida_zhenyuan": 440.0,
		"zhenyuan": 440.0,
		"purified_essence": 0.0,
		"breakthrough_invested": 0.0,
		"essence_policy": "balanced",
		"slotted_utility_version": 1,
		"primary_weapon_slot": 0,
		"owned_gu_ranks": {},
		"liquor_purify_uses_wave": 0,
		"essence_restore_uses_wave": 0,
		"shop_cultivation_push_wave": false,
		"xiulian_current": 0.0,
		"xiulian_target": 340.0,
		"combat_xiulian_wave": 0.0,
		"yali": 0.0,
		"burst_cooldown": 0.0,
		"self_destruct_used": false,
		"extreme_sealed_waves": 0,
		"pity": 0.0,
		"stabilize_bonus": 0.0,
		"stabilize_uses_wave": 0,
		"stone_cooldown": 0.0,
		"auto_stone": true,
		"overcast_enabled": false,
		"depleted_timer": 0.0,
		"stone_haste_timer": 0.0,
		"main_path": "",
		"main_path_locked": false,
		"main_path_change_wave": -1,
		"proficiency": prof,
		"perks": [],
		"body_cultivation": {}
	}


static func compute_xiulian_target(zhuanshu: int, jieduan: int) -> float:
	return float(round((240.0 + 100.0 * float(jieduan)) * pow(1.65, float(max(0, zhuanshu - 1)))))


static func grade_from_kongqiao(kq: int) -> String:
	match kq:
		3: return "extreme"
		2: return "jia"
		1, 4: return "yi"
		5, 6, 7: return "bing"
		_: return "ding"


static func refresh_aptitude_grade(cult: Dictionary) -> void:
	if str(cult.get("grade", "")) == "extreme" and int(cult.get("extreme_sealed_waves", 0)) > 0:
		cult["kongqiao"] = 3
		return
	if str(cult.get("grade", "")) == "extreme" and str(cult.get("physique_key", "")) != "":
		return
	var cap: float = float(cult.get("zuida_zhenyuan", 0.0))
	var apt := 8
	if cap >= 1000.0:
		apt = 3
	elif cap >= 800.0:
		apt = 2
	elif cap >= 600.0:
		apt = 1
	elif cap >= 400.0:
		apt = 5
	var g := grade_from_kongqiao(apt)
	if grade_from_kongqiao(int(cult.get("kongqiao", 0))) != g:
		cult["kongqiao"] = apt
	cult["grade"] = g


static func get_proficiency_cap(cult: Dictionary) -> float:
	var rank: int = clampi(int(cult.get("zhuanshu", 1)), 1, 5)
	if rank == 5 and (str(cult.get("grade", "")) == "extreme" or int(cult.get("jieduan", 1)) >= 4):
		return 5000.0
	return PROFICIENCY_CAPS[rank - 1]


static func get_proficiency_info(cult: Dictionary, path: String) -> Dictionary:
	var prof_map: Dictionary = cult.get("proficiency", {})
	var value: float = float(prof_map.get(path, 0.0))
	var idx := 0
	for i in range(PROFICIENCY_STAGES.size() - 1, 0, -1):
		if value >= float(PROFICIENCY_STAGES[i]["threshold"]):
			idx = i
			break
	var info: Dictionary = (PROFICIENCY_STAGES[idx] as Dictionary).duplicate()
	info["path"] = path
	info["value"] = value
	info["stage_index"] = idx
	info["cap"] = get_proficiency_cap(cult)
	return info


static func add_proficiency(cult: Dictionary, path: String, amount: float, allow_auto_main: bool = true) -> float:
	var prof_map: Dictionary = cult.get("proficiency", {})
	if amount <= 0.0 or path == "":
		return 0.0
	var prev: float = float(prof_map.get(path, 0.0))
	var cap: float = get_proficiency_cap(cult)
	var updated: float = maxf(prev, minf(cap, prev + amount))
	prof_map[path] = updated
	if allow_auto_main and not bool(cult.get("main_path_locked", false)):
		var main_p: String = str(cult.get("main_path", ""))
		if updated > 0.0 and (main_p == "" or updated > float(prof_map.get(main_p, 0.0))):
			cult["main_path"] = path
	return updated - prev


static func sync_auto_main_path(cult: Dictionary) -> String:
	var prof_map: Dictionary = cult.get("proficiency", {})
	var main_p: String = str(cult.get("main_path", ""))
	var best_val: float = float(prof_map.get(main_p, 0.0))
	for p in prof_map.keys():
		var v: float = float(prof_map[p])
		if v > best_val:
			best_val = v
			main_p = str(p)
	cult["main_path"] = main_p
	return main_p


static func awaken_character(cult: Dictionary, state: Dictionary, paths: Array, char_def: Dictionary, arena_def: Dictionary, mode: String = "auto", physique_key: String = "", rng: RandomNumberGenerator = null) -> void:
	var roll := randi() % 10 + 1 if rng == null else rng.randi_range(1, 10)
	var char_physique: String = str(char_def.get("physique", ""))
	if mode == "extreme" or (mode == "auto" and char_physique != ""):
		var chosen := physique_key if EXTREME.is_canon_key(physique_key) else (char_physique if EXTREME.is_canon_key(char_physique) else EXTREME.roll_random_key(str(cult.get("main_path", "")), rng))
		cult["kongqiao"] = 3
		var opening: Dictionary = arena_def.get("opening", {})
		cult["grade"] = "extreme"
		cult["zhuanshu"] = clampi(int(opening.get("rank", 1)), 1, 5)
		cult["jieduan"] = clampi(int(opening.get("stage", 1)), 1, 4)
		cult["zuida_zhenyuan"] = 1000.0
		cult["zhenyuan"] = 1000.0
		cult["awakened"] = true
		EXTREME.apply_starting_grants(state, cult, paths, chosen)
	elif mode == "canon_c44":
		cult["kongqiao"] = 5
		cult["grade"] = "bing"
		cult["zhuanshu"] = 1
		cult["jieduan"] = 1
		cult["zuida_zhenyuan"] = 440.0
		cult["zhenyuan"] = 440.0
		cult["yali"] = 0.0
		cult["burst_cooldown"] = 0.0
		cult["self_destruct_used"] = false
		cult["extreme_sealed_waves"] = 0
		cult["physique_key"] = ""
		cult["tizhi_path"] = ""
		cult["awakened"] = true
	elif mode == "arena":
		var op: Dictionary = arena_def.get("opening", {})
		var r: int = clampi(int(op.get("rank", 1)), 1, 5)
		var st: int = clampi(int(op.get("stage", 1)), 1, 4)
		cult["zhuanshu"] = r
		cult["jieduan"] = st
		cult["zuida_zhenyuan"] = float(op.get("capacity", 440.0))
		cult["zhenyuan"] = float(cult["zuida_zhenyuan"])
		cult["grade"] = str(op.get("grade", "bing"))
		cult["kongqiao"] = 2 if cult["grade"] == "jia" else 5
		cult["awakened"] = true
	else:
		# Classic random or forced-kq opening roll; cap natural random at Jia unless Extreme invoked
		var g := grade_from_kongqiao(roll)
		if g == "extreme" and mode == "safe_random":
			g = "jia"
			roll = 2
		cult["kongqiao"] = roll
		cult["grade"] = g
		var cap_by_grade := {"extreme": 1000.0, "jia": 800.0, "yi": 600.0, "bing": 400.0, "ding": 200.0}
		var base_cap: float = float(cap_by_grade.get(g, 400.0))
		if g == "extreme":
			var key := EXTREME.roll_random_key(str(cult.get("main_path", "")), rng)
			cult["zuida_zhenyuan"] = 1000.0
			EXTREME.apply_starting_grants(state, cult, paths, key)
		else:
			var extra := float((randi() % 20 if rng == null else rng.randi_range(0, 19)) * 10)
			cult["zuida_zhenyuan"] = base_cap + extra
		cult["zhuanshu"] = 1
		cult["jieduan"] = 1
		cult["zhenyuan"] = float(cult["zuida_zhenyuan"])
		cult["awakened"] = true
	cult["xiulian_current"] = 0.0
	cult["xiulian_target"] = compute_xiulian_target(int(cult["zhuanshu"]), int(cult["jieduan"]))


static func convert_opening_to_extreme(cult: Dictionary, state: Dictionary, paths: Array, physique_key: String = "", rng: RandomNumberGenerator = null) -> void:
	if EXTREME.is_active_extreme(cult):
		return
	var chosen := physique_key if EXTREME.is_canon_key(physique_key) else EXTREME.roll_random_key(str(cult.get("main_path", "")), rng)
	cult["kongqiao"] = 3
	cult["grade"] = "extreme"
	cult["zuida_zhenyuan"] = 1000.0
	cult["zhenyuan"] = 1000.0
	cult["yali"] = 0.0
	cult["burst_cooldown"] = 0.0
	cult["self_destruct_used"] = false
	cult["extreme_sealed_waves"] = 0
	cult["awakened"] = true
	cult["xiulian_target"] = compute_xiulian_target(int(cult.get("zhuanshu", 1)), int(cult.get("jieduan", 1)))
	EXTREME.apply_starting_grants(state, cult, paths, chosen)


static func convert_opening_to_canon_c44(cult: Dictionary) -> void:
	if EXTREME.is_active_extreme(cult):
		return
	cult["kongqiao"] = 5
	cult["grade"] = "bing"
	cult["zhuanshu"] = 1
	cult["jieduan"] = 1
	cult["zuida_zhenyuan"] = 440.0
	cult["zhenyuan"] = 440.0
	cult["yali"] = 0.0
	cult["burst_cooldown"] = 0.0
	cult["self_destruct_used"] = false
	cult["extreme_sealed_waves"] = 0
	cult["physique_key"] = ""
	cult["tizhi_path"] = ""
	cult["awakened"] = true
	cult["xiulian_target"] = compute_xiulian_target(1, 1)


static func get_purified_essence(cult: Dictionary) -> float:
	return clampf(float(cult.get("purified_essence", 0.0)), 0.0, float(cult.get("zhenyuan", 0.0)))


static func get_normal_essence(cult: Dictionary) -> float:
	return maxf(0.0, float(cult.get("zhenyuan", 0.0)) - get_purified_essence(cult))


static func get_equivalent_essence(cult: Dictionary) -> float:
	return get_normal_essence(cult) + get_purified_essence(cult) * LIQUOR_PURIFY_EQUIV_MULT


static func combat_essence_ratio(cult: Dictionary) -> float:
	return float(cult.get("zhenyuan", 0.0)) / maxf(1.0, float(cult.get("zuida_zhenyuan", 440.0)))


static func combat_essence_power(cult: Dictionary) -> float:
	var ratio := combat_essence_ratio(cult)
	if ratio >= ESSENCE_RICH_RATIO:
		return ESSENCE_RICH_POWER
	if ratio < ESSENCE_LOW_RATIO:
		return ESSENCE_LOW_POWER
	return 1.0


static func stone_absorb_cost(cult: Dictionary) -> int:
	var rank := clampi(int(cult.get("zhuanshu", 1)), 1, 5)
	return (rank + 1) if (cult.get("perks", []) as Array).has("jieshi") else (rank + 1) * 2


static func stone_absorb_ratio(cult: Dictionary, manual: bool = true) -> float:
	var rank_index := clampi(int(cult.get("zhuanshu", 1)), 1, 5) - 1
	return MANUAL_STONE_RESTORE_RATIOS[rank_index] if manual else AUTO_STONE_RESTORE_RATIOS[rank_index]


static func get_active_liquor_worm_rank(cult: Dictionary, item_counts: Dictionary) -> int:
	var r: int = clampi(int(cult.get("zhuanshu", 1)), 1, 5)
	if int(item_counts.get(LIQUOR_ITEM_IDS[r - 1], 0)) > 0:
		return r
	return 0


static func can_purify_liquor(cult: Dictionary, item_counts: Dictionary) -> bool:
	if not bool(cult.get("awakened", false)) or int(cult.get("jieduan", 1)) >= 4:
		return false
	if int(cult.get("liquor_purify_uses_wave", 0)) >= MAX_LIQUOR_PURIFY_WAVE:
		return false
	if get_active_liquor_worm_rank(cult, item_counts) <= 0:
		return false
	return get_normal_essence(cult) >= LIQUOR_PURIFY_INPUT


static func purify_liquor_essence(cult: Dictionary, item_counts: Dictionary) -> Dictionary:
	if not can_purify_liquor(cult, item_counts):
		return {"ok": false}
	var normal_after: float = get_normal_essence(cult) - LIQUOR_PURIFY_INPUT
	var purified_after: float = get_purified_essence(cult) + LIQUOR_PURIFY_OUTPUT
	cult["purified_essence"] = purified_after
	cult["zhenyuan"] = minf(float(cult.get("zuida_zhenyuan", 0.0)), normal_after + purified_after)
	cult["liquor_purify_uses_wave"] = int(cult.get("liquor_purify_uses_wave", 0)) + 1
	return {
		"ok": true,
		"purified_after": purified_after,
		"zhenyuan_after": float(cult["zhenyuan"]),
		"uses_wave": int(cult["liquor_purify_uses_wave"])
	}


static func spend_essence_pools(cult: Dictionary, raw_cost: float, allow_purified: bool) -> Dictionary:
	var cost: float = maxf(0.0, raw_cost)
	if cost <= 0.0:
		return {"paid": true, "normal_used": 0.0, "purified_used": 0.0, "equiv_spent": 0.0}
	var purified: float = get_purified_essence(cult)
	var normal: float = get_normal_essence(cult)
	var purified_used := 0.0
	var remaining: float = cost
	if allow_purified and purified > 0.0:
		purified_used = minf(purified, remaining / LIQUOR_PURIFY_EQUIV_MULT)
		remaining = maxf(0.0, remaining - purified_used * LIQUOR_PURIFY_EQUIV_MULT)
	var normal_used: float = minf(normal, remaining)
	var new_purified: float = maxf(0.0, purified - purified_used)
	var new_normal: float = maxf(0.0, normal - normal_used)
	cult["purified_essence"] = new_purified
	cult["zhenyuan"] = minf(float(cult.get("zuida_zhenyuan", 0.0)), new_normal + new_purified)
	var equiv: float = purified_used * LIQUOR_PURIFY_EQUIV_MULT + normal_used
	return {
		"paid": equiv + 0.01 >= cost,
		"normal_used": normal_used,
		"purified_used": purified_used,
		"equiv_spent": equiv
	}


static func compute_weapon_cooldown_seconds(cooldown_frames: float) -> float:
	var seconds: float = cooldown_frames if cooldown_frames <= 8.0 else cooldown_frames / 60.0
	return clampf(seconds, 0.25, 3.0)


static func compute_weapon_essence_cost(cult: Dictionary, gu_rank: int, cooldown_frames: float, path: String = "", weight_coef: float = 1.0) -> float:
	var clamped_gu_rank: int = clampi(gu_rank, 1, 5)
	var player_rank: int = clampi(int(cult.get("zhuanshu", 1)), 1, 5)
	var prof_save: float = float(get_proficiency_info(cult, path).get("cost_save", 0.0)) if path != "" else 0.0
	var perk_factor: float = 0.80 if (cult.get("perks", []) as Array).has("ningyuan") else 1.0
	var seconds: float = compute_weapon_cooldown_seconds(cooldown_frames)
	var coef: float = weight_coef if weight_coef > 0.0 else 1.0
	var v2_base: float = 30.0 * seconds * coef
	var rank_difference := clamped_gu_rank - player_rank
	var v2_rank_factor := pow(1.68 if rank_difference > 0 else 2.0, float(rank_difference))
	var v2_stage_idx: int = clampi(int(cult.get("jieduan", 1)), 1, 4) - 1
	var v2_stage_factor: float = V2_STAGE_COST_FACTORS[v2_stage_idx]
	return maxf(0.5, v2_base * v2_rank_factor * v2_stage_factor * (1.0 - prof_save) * perk_factor)


static func compute_natural_regen(cult: Dictionary) -> float:
	var unsealed_extreme := EXTREME.is_active_extreme(cult) and int(cult.get("extreme_sealed_waves", 0)) <= 0
	var regen := 60.0 if unsealed_extreme else 40.0
	if (cult.get("perks", []) as Array).has("yongquan"):
		regen *= 1.35
	var pmod: Dictionary = EXTREME.get_pressure_modifiers(cult)
	return regen * float(pmod.get("regen_mult", 1.0))


static func add_xiulian(cult: Dictionary, amount: float) -> int:
	if amount <= 0.0:
		return 0
	var ups := 0
	cult["xiulian_current"] = float(cult.get("xiulian_current", 0.0)) + amount
	while int(cult.get("jieduan", 1)) < 4 and float(cult["xiulian_current"]) >= float(cult.get("xiulian_target", 340.0)):
		var tgt: float = maxf(1.0, float(cult["xiulian_target"]))
		var overflow: float = (float(cult["xiulian_current"]) - tgt) / tgt
		cult["jieduan"] = int(cult["jieduan"]) + 1
		ups += 1
		cult["xiulian_target"] = compute_xiulian_target(int(cult["zhuanshu"]), int(cult["jieduan"]))
		cult["xiulian_current"] = overflow * float(cult["xiulian_target"])
	cult["xiulian_current"] = minf(float(cult["xiulian_current"]), float(cult["xiulian_target"]))
	return ups


static func get_breakthrough_required(zhuanshu: int) -> float:
	return float(BREAKTHROUGH_EQUIV_COSTS.get(zhuanshu, 0.0))


static func get_breakthrough_efficiency(cult: Dictionary, luck_stat: int = 0) -> float:
	return 1.0 + clampf(float(luck_stat) * 0.005 + float(cult.get("pity", 0.0)) + float(cult.get("stabilize_bonus", 0.0)), 0.0, 0.35)


static func can_invest_breakthrough(cult: Dictionary) -> bool:
	var z: int = int(cult.get("zhuanshu", 1))
	var req: float = get_breakthrough_required(z)
	return z < 5 and int(cult.get("jieduan", 1)) >= 4 and float(cult.get("xiulian_current", 0.0)) >= float(cult.get("xiulian_target", 1.0)) - 0.01 and float(cult.get("breakthrough_invested", 0.0)) < req - 0.01 and float(cult.get("zhenyuan", 0.0)) > 0.01


static func invest_breakthrough_essence(cult: Dictionary, max_equiv: float = -1.0, luck_stat: int = 0) -> Dictionary:
	var z: int = int(cult.get("zhuanshu", 1))
	var req: float = get_breakthrough_required(z)
	if z >= 5 or int(cult.get("jieduan", 1)) < 4 or float(cult.get("xiulian_current", 0.0)) < float(cult.get("xiulian_target", 1.0)) - 0.01:
		return {"ok": false}
	var eff: float = get_breakthrough_efficiency(cult, luck_stat)
	var needed_prog: float = maxf(0.0, req - float(cult.get("breakthrough_invested", 0.0)))
	if needed_prog <= 0.01:
		return {"ok": true, "ready": true}
	var needed_equiv: float = needed_prog / eff
	var target_equiv: float = needed_equiv if max_equiv < 0.0 else minf(needed_equiv, maxf(0.0, max_equiv))
	var spent := spend_essence_pools(cult, target_equiv, true)
	var gained: float = float(spent["equiv_spent"]) * eff
	cult["breakthrough_invested"] = minf(req, float(cult.get("breakthrough_invested", 0.0)) + gained)
	return {
		"ok": float(spent["equiv_spent"]) > 0.0,
		"equiv_spent": float(spent["equiv_spent"]),
		"progress_gained": gained,
		"invested": float(cult["breakthrough_invested"]),
		"required": req,
		"ready": float(cult["breakthrough_invested"]) >= req - 0.01
	}


static func can_breakthrough(cult: Dictionary) -> bool:
	var z: int = int(cult.get("zhuanshu", 1))
	var req: float = get_breakthrough_required(z)
	return z < 5 and int(cult.get("jieduan", 1)) >= 4 and float(cult.get("xiulian_current", 0.0)) >= float(cult.get("xiulian_target", 1.0)) - 0.01 and float(cult.get("breakthrough_invested", 0.0)) >= req - 0.01


static func attempt_rank_breakthrough(cult: Dictionary) -> Dictionary:
	if not can_breakthrough(cult):
		return {"ok": false}
	cult["zhuanshu"] = int(cult.get("zhuanshu", 1)) + 1
	cult["jieduan"] = 1
	cult["xiulian_current"] = 0.0
	cult["xiulian_target"] = compute_xiulian_target(int(cult["zhuanshu"]), 1)
	cult["breakthrough_invested"] = 0.0
	cult["purified_essence"] = 0.0
	cult["pity"] = 0.0
	cult["stabilize_bonus"] = 0.0
	cult["yali"] = 0.0
	if str(cult.get("grade", "")) == "extreme" and int(cult.get("extreme_sealed_waves", 0)) > 0:
		cult["extreme_sealed_waves"] = 0
		cult["zuida_zhenyuan"] = 1000.0
	cult["zhenyuan"] = float(cult["zuida_zhenyuan"])
	return {"ok": true, "zhuanshu": int(cult["zhuanshu"]), "choose_perk": true}


static func apply_relic_gu(cult: Dictionary, target_rank: int) -> bool:
	if target_rank < 1 or target_rank > 5 or int(cult.get("zhuanshu", 1)) != target_rank or int(cult.get("jieduan", 1)) >= 4:
		return false
	cult["jieduan"] = int(cult["jieduan"]) + 1
	cult["xiulian_current"] = 0.0
	cult["xiulian_target"] = compute_xiulian_target(int(cult["zhuanshu"]), int(cult["jieduan"]))
	return true


static func essence_stage_label(cult: Dictionary) -> String:
	var z: int = clampi(int(cult.get("zhuanshu", 1)), 1, 5)
	var j: int = clampi(int(cult.get("jieduan", 1)), 1, 4)
	var ess_map: Array = ESSENCE_STAGE_NAMES[z]
	return "%s%s（%s）" % [ZHUAN_NAMES[z], JIEDUAN_NAMES[j], str(ess_map[j])]


static func essence_color(cult: Dictionary) -> Color:
	var z: int = clampi(int(cult.get("zhuanshu", 1)), 1, 5)
	var j: int = clampi(int(cult.get("jieduan", 1)), 1, 4)
	var cols: Array = ESSENCE_STAGE_COLORS[z]
	return cols[j]


static func available_perk_ids(cult: Dictionary) -> Array[String]:
	var owned: Array = cult.get("perks", [])
	var out: Array[String] = []
	for pid in BREAKTHROUGH_PERK_ORDER:
		if not owned.has(pid):
			out.append(pid)
	return out


static func proficiency_to_milestone(prof_val: float) -> int:
	if prof_val >= 1501.0:
		return 100
	if prof_val >= 701.0:
		return 75 + int(floor((prof_val - 701.0) / 800.0 * 25.0))
	if prof_val >= 301.0:
		return 50 + int(floor((prof_val - 301.0) / 400.0 * 25.0))
	if prof_val >= 101.0:
		return 25 + int(floor((prof_val - 101.0) / 200.0 * 25.0))
	return clampi(int(floor(prof_val / 101.0 * 25.0)), 0, 24)


static func milestone_to_proficiency(score: int) -> float:
	if score >= 100:
		return 1501.0
	if score >= 75:
		return 701.0 + float(score - 75) / 25.0 * 800.0
	if score >= 50:
		return 301.0 + float(score - 50) / 25.0 * 400.0
	if score >= 25:
		return 101.0 + float(score - 25) / 25.0 * 200.0
	return maxf(0.0, float(score) / 25.0 * 101.0)
