extends RefCounted

const SCHEMA_VERSION := 2
const PRESSURE_TENSE := 40.0
const PRESSURE_CRITICAL := 70.0
const PRESSURE_BURST := 100.0
const SURGE_THRESHOLD := 50.0
const SURGE_COOLDOWN := 16.0
const SUPPRESS_COSTS := [12, 18, 26, 36, 48]
const SUPPRESS_RELIEF := 10
const SELF_DESTRUCT_SEAL_WAVES := 2
const SEALED_CAPACITY_V2 := 800.0

const COMBAT_EXTRAS := {
	"beiming_bingpo": "寒衣反震 · 受伤使近敌减速35%（1.6秒，8秒冷却）",
	"dali_zhenwu": "真武守势 · 潮涌期间下一击抵消4点伤害",
	"yanhuang_leize": "雷火余烬 · 炎雷柱点燃敌人2秒，每秒4点伤害",
	"xiaoyao_zhixin": "洞见破局 · 攻击标记敌人，最长杀招冷却减1秒（5秒冷却）",
	"wanjin_miaohua": "金息护体 · 积财得元石时护甲+2，持续3秒",
	"tairi_yangmang": "日芒回息 · 日环清到敌弹时恢复12体力（4秒冷却）",
	"guyue_yinhuang": "踏影 · 击杀敌人后移速+12%，持续2.5秒（8秒冷却）",
	"chunmeng_qiuzhen": "梦蝶回响 · 潮涌0.85秒后在原处回响，再减速55%（1.4秒）",
}

const SELECTABLE_POOL: Array[String] = [
	"beiming_bingpo", "dali_zhenwu", "yanhuang_leize", "xiaoyao_zhixin",
	"wanjin_miaohua", "tairi_yangmang", "guyue_yinhuang", "chunmeng_qiuzhen"
]
const NEW_GAME_POOL: Array[String] = [
	"beiming_bingpo", "dali_zhenwu", "yanhuang_leize", "xiaoyao_zhixin",
	"wanjin_miaohua", "tairi_yangmang", "guyue_yinhuang"
]

const CANON_EXTREME_BODIES := {
	"beiming_bingpo": {
		"key": "beiming_bingpo", "path": "ice", "secondary_path": "",
		"name": "北冥冰魄体", "starting_marks": {"ice": 60}, "starting_proficiency": {"ice": 60.0},
		"stat_bonuses": {}, "pressure_rate_mult": 1.0, "artificial": false,
		"desc": "冰道绝体：真元≥60%每4秒扩散极寒冰环减速并伤敌；压力≥50触发「北冥冰潮」扩域冻结。"
	},
	"dali_zhenwu": {
		"key": "dali_zhenwu", "path": "strength", "secondary_path": "",
		"name": "大力真武体", "starting_marks": {"strength": 60}, "starting_proficiency": {"strength": 60.0},
		"stat_bonuses": {"stat_max_hp": 6}, "pressure_rate_mult": 1.0, "artificial": false,
		"desc": "力道绝体：最大生命+6，受击减免15%，攻击叠10层「真武劲」爆发冲击波；压力≥50触发4秒霸体狂攻。"
	},
	"yanhuang_leize": {
		"key": "yanhuang_leize", "path": "flame", "secondary_path": "lightning",
		"name": "炎煌雷泽体", "starting_marks": {"flame": 45, "lightning": 25}, "starting_proficiency": {"flame": 60.0, "lightning": 35.0},
		"stat_bonuses": {}, "pressure_rate_mult": 1.0, "artificial": false,
		"desc": "炎雷双道（游戏改编）：炎雷互斥减免50%，炎雷柱灼敌，压力≥50连降三柱。"
	},
	"xiaoyao_zhixin": {
		"key": "xiaoyao_zhixin", "path": "wisdom", "secondary_path": "",
		"name": "逍遥智心体", "starting_marks": {"wisdom": 60}, "starting_proficiency": {"wisdom": 60.0},
		"stat_bonuses": {"stat_percent_damage": 6}, "pressure_rate_mult": 1.0, "artificial": false,
		"desc": "智道绝体：全伤+6%，冷却流速+15%，商店免费刷新+1且参悟7折；压力≥50标记3名高血敌增伤回元。"
	},
	"wanjin_miaohua": {
		"key": "wanjin_miaohua", "path": "water", "secondary_path": "metal",
		"name": "万金妙华体", "starting_marks": {"water": 40, "metal": 20}, "starting_proficiency": {"water": 50.0, "metal": 30.0},
		"stat_bonuses": {"stat_luck": 10}, "pressure_rate_mult": 1.0, "artificial": false,
		"desc": "水金共修（游戏改编）：气运+10，化解20%跨道冲突，15击/8杀得元石；压力≥50全伤+18%。"
	},
	"tairi_yangmang": {
		"key": "tairi_yangmang", "path": "light", "secondary_path": "space",
		"name": "太日阳莽体", "starting_marks": {"light": 45, "space": 25}, "starting_proficiency": {"light": 60.0, "space": 35.0},
		"stat_bonuses": {"stat_range": 45}, "pressure_rate_mult": 1.0, "artificial": false,
		"desc": "光宇双道（游戏改编）：+45射程，远击附20%光伤，日环清弹减速；压力≥50太日耀界清弹。"
	},
	"guyue_yinhuang": {
		"key": "guyue_yinhuang", "path": "dark", "secondary_path": "time",
		"name": "古月阴荒体", "starting_marks": {"dark": 45, "time": 25}, "starting_proficiency": {"dark": 60.0, "time": 35.0},
		"stat_bonuses": {"stat_crit_chance": 8}, "pressure_rate_mult": 1.0, "artificial": false,
		"desc": "暗宙双道（游戏改编）：+8%要害，追击残敌附暗伤并回元；压力≥50对残敌双倍真伤。"
	},
	"chunmeng_qiuzhen": {
		"key": "chunmeng_qiuzhen", "path": "dream", "secondary_path": "",
		"name": "纯梦求真体", "starting_marks": {"dream": 60}, "starting_proficiency": {"dream": 60.0},
		"stat_bonuses": {}, "pressure_rate_mult": 1.20, "artificial": true,
		"desc": "人造十绝独立位：梦域清弹重缓，潮涌增梦道心印+3，空窍压力增速×1.20。"
	}
}


static func is_canon_key(key: String) -> bool:
	return CANON_EXTREME_BODIES.has(key)


static func is_active_extreme(cult: Dictionary) -> bool:
	return bool(cult.get("awakened", false)) and str(cult.get("grade", "")) == "extreme"


static func get_physique_key(cult: Dictionary) -> String:
	return str(cult.get("physique_key", ""))


static func get_profile(key: String) -> Dictionary:
	return CANON_EXTREME_BODIES.get(key, {})


static func roll_random_key(preferred_path: String = "", rng: RandomNumberGenerator = null) -> String:
	var pool: Array[String] = []
	for key in NEW_GAME_POOL:
		pool.append(key)
		var prof: Dictionary = CANON_EXTREME_BODIES[key]
		if preferred_path != "" and (str(prof["path"]) == preferred_path or str(prof["secondary_path"]) == preferred_path):
			pool.append(key)
			pool.append(key)
	var idx := (randi() % pool.size()) if rng == null else rng.randi_range(0, pool.size() - 1)
	return pool[idx]


static func apply_starting_grants(state: Dictionary, cult: Dictionary, paths: Array, key: String) -> void:
	if not CANON_EXTREME_BODIES.has(key):
		return
	var profile: Dictionary = CANON_EXTREME_BODIES[key]
	cult["physique_key"] = key
	cult["tizhi_path"] = str(profile["path"])
	var insight: Dictionary = state.get("insight", {})
	var marks: Dictionary = state.get("marks", {})
	var prof_map: Dictionary = cult.get("proficiency", {})
	var s_marks: Dictionary = profile["starting_marks"]
	for p in s_marks.keys():
		if paths.has(str(p)):
			var val: int = int(s_marks[p])
			insight[str(p)] = mini(100, int(insight.get(str(p), 0)) + val)
			marks[str(p)] = int(marks.get(str(p), 0)) + val
	var s_prof: Dictionary = profile["starting_proficiency"]
	for p in s_prof.keys():
		if paths.has(str(p)):
			prof_map[str(p)] = maxf(float(prof_map.get(str(p), 0.0)), float(s_prof[p]))
	state["insight"] = insight
	state["marks"] = marks
	cult["proficiency"] = prof_map
	if paths.has(str(cult["tizhi_path"])):
		cult["main_path"] = str(cult["tizhi_path"])


static func get_pressure_tier(cult: Dictionary) -> int:
	if not is_active_extreme(cult):
		return 0
	var yali: float = float(cult.get("yali", 0.0))
	if yali >= PRESSURE_BURST:
		return 3
	if yali >= PRESSURE_CRITICAL:
		return 2
	if yali >= PRESSURE_TENSE:
		return 1
	return 0


static func get_pressure_tier_label(tier: int) -> String:
	match tier:
		1: return "紧绷"
		2: return "危殆"
		3: return "爆窍临界"
		_: return "平稳"


static func get_pressure_modifiers(cult: Dictionary) -> Dictionary:
	var tier := get_pressure_tier(cult)
	match tier:
		1:
			return {"tier": 1, "damage_bonus": 10, "hp_penalty_ratio": 0.10, "regen_mult": 1.0, "wave_hp_loss_ratio": 0.0}
		2, 3:
			return {"tier": tier, "damage_bonus": 20, "hp_penalty_ratio": 0.18, "regen_mult": 1.25, "wave_hp_loss_ratio": 0.10}
		_:
			return {"tier": 0, "damage_bonus": 0, "hp_penalty_ratio": 0.0, "regen_mult": 1.0, "wave_hp_loss_ratio": 0.0}


static func is_dark_limit_masked(cult: Dictionary) -> bool:
	return is_active_extreme(cult) and get_physique_key(cult) == "dali_zhenwu" \
		and not bool(cult.get("dark_limit_unsealed", false)) and bool(cult.get("dark_limit_masked", true))


static func is_dark_limit_unsealed(cult: Dictionary) -> bool:
	return is_active_extreme(cult) and get_physique_key(cult) == "dali_zhenwu" \
		and bool(cult.get("dark_limit_unsealed", false))


static func get_pressure_rate_mult(cult: Dictionary) -> float:
	var profile := get_profile(get_physique_key(cult))
	var mult := float(profile.get("pressure_rate_mult", 1.0))
	if is_dark_limit_unsealed(cult):
		mult *= 1.5
	elif is_dark_limit_masked(cult):
		mult *= 0.75
	return mult


static func get_shop_pressure_gain(cult: Dictionary) -> float:
	return 18.0 * get_pressure_rate_mult(cult)


static func seal_extreme(cult: Dictionary) -> bool:
	if not is_active_extreme(cult) or int(cult.get("extreme_sealed_waves", 0)) > 0:
		return false
	cult["extreme_sealed_waves"] = SELF_DESTRUCT_SEAL_WAVES
	cult["zuida_zhenyuan"] = SEALED_CAPACITY_V2
	cult["zhenyuan"] = minf(float(cult.get("zhenyuan", 0.0)), SEALED_CAPACITY_V2)
	return true


static func conflict_discount_for_path(marks: Dictionary, path: String, physique_key: String) -> int:
	var pair: Array[String] = []
	match physique_key:
		"yanhuang_leize": pair = ["flame", "lightning"]
		"tairi_yangmang": pair = ["light", "space"]
		"guyue_yinhuang": pair = ["dark", "time"]
	if pair.size() == 2:
		if path == pair[0]:
			return int(floor(float(maxi(0, int(marks.get(pair[1], 0)))) * 0.50))
		if path == pair[1]:
			return int(floor(float(maxi(0, int(marks.get(pair[0], 0)))) * 0.50))
	return 0


static func get_global_conflict_mitigation(physique_key: String) -> float:
	return 0.20 if physique_key == "wanjin_miaohua" else 0.0
