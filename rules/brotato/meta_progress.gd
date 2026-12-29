extends RefCounted

# Purely non-numerical meta-progression ("蛊界志"):
# records career stats, codex discoveries, milestone achievements, honor titles,
# and lore-paced unlocks for arenas, difficulties, and starting Gu.
# Never modifies any combat stat, essence capacity, damage, or economy number.

const SAVE = preload("res://adapters/save.gd")
const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")

const DEFAULT_PATH := "user://meta_progress.v1"
const VERSION := 2
const TX = preload("res://rules/brotato/meta_transaction.gd")
const CUSTOM_KM = preload("res://rules/brotato/custom_km_builder.gd")

const INITIAL_ARENAS: Array[String] = ["qingmao", "stone_forest"]
const INITIAL_DIFFICULTIES: Array[String] = ["easy", "standard"]
const INITIAL_CHAR_WEAPONS := {
	"character_ri_fang_yuan_proto": ["weapon_ri_moon_blade", "weapon_ri_white_boar_gu"],
	"character_ri_bai_ning_bing": ["weapon_ri_ice_blade", "weapon_ri_spiral_water_arrow", "weapon_ri_sword_gu", "weapon_ri_flying_sword"],
	"character_ri_hei_lou_lan": ["weapon_ri_white_boar_gu", "weapon_ri_giant_spirit_body_gu", "weapon_ri_blade_gu"],
}
const EXTRA_CHAR_WEAPONS := {
	"character_ri_fang_yuan_proto": ["weapon_ri_fire_snake", "weapon_ri_sword_split_light"],
	"character_ri_bai_ning_bing": ["weapon_ri_sword_gu", "weapon_ri_flying_sword"],
	"character_ri_hei_lou_lan": ["weapon_ri_blade_gu"],
}

const ARENA_NAMES := {
	"qingmao": "青茅山狼潮",
	"stone_forest": "石林秘洞",
	"huanglong": "黄龙江畔",
	"white_bone": "白骨山脉",
	"shang_arena": "商家城演武场",
	"sancha": "三叉山传承",
	"hu_immortal": "狐仙福地",
}

const GU_DISPLAY_NAMES := {
	"weapon_ri_moon_blade": "月光蛊",
	"weapon_ri_white_boar_gu": "白豕蛊",
	"weapon_ri_ice_blade": "冰刃蛊",
	"weapon_ri_blood_moon": "血月蛊",
	"weapon_ri_thunder_shield": "雷盾蛊",
	"weapon_ri_fire_snake": "火蛇蛊",
	"weapon_ri_sword_split_light": "分光剑蛊",
	"weapon_ri_sword_gu": "剑蛊",
	"weapon_ri_flying_sword": "飞剑蛊",
	"weapon_ri_blade_gu": "刃蛊",
	"weapon_ri_spiral_water_arrow": "螺旋水箭蛊",
	"weapon_ri_giant_spirit_body_gu": "巨力蛊",
	"weapon_ri_earth_blade_gu": "地刃蛊",
}

const ARENA_HINTS := {
	"huanglong": "通关青茅山/石林，或单局坚持至第 10 波解锁",
	"white_bone": "通关黄龙江畔，或累计通关任意 1 次解锁",
	"shang_arena": "通关白骨山脉，或通关 2 张不同战场解锁",
	"sancha": "通关商家城演武场，或通关 3 张不同战场解锁",
	"hu_immortal": "通关三叉山传承，或通关 4 张不同战场解锁",
}

const DIFF_HINTS := {
	"hard": "以「标准」或更高难度通关任意战场 1 次解锁",
	"inferno": "以「困难」或更高难度通关任意战场 1 次解锁",
}

const WEAPON_HINTS := {
	"character_ri_fang_yuan_proto::weapon_ri_ice_blade": "累计击杀 120 敌或用白凝冰完成 1 局解锁",
	"character_ri_fang_yuan_proto::weapon_ri_blood_moon": "领悟任意 1 门凡人杀招或通关任意战场解锁",
	"character_ri_fang_yuan_proto::weapon_ri_thunder_shield": "局内炼化 1 只野蛊或通关青茅山解锁",
	"character_ri_fang_yuan_proto::weapon_ri_fire_snake": "通关黄龙江畔或白骨山脉解锁",
	"character_ri_fang_yuan_proto::weapon_ri_sword_split_light": "通关商家城演武场或通关 3 张不同战场解锁",
	"character_ri_bai_ning_bing::weapon_ri_moon_blade": "用白凝冰坚持至第 10 波或通关任意战场解锁",
	"character_ri_hei_lou_lan::weapon_ri_earth_blade_gu": "用黑楼兰坚持至第 10 波或通关任意战场解锁",
}

const ACHIEVEMENTS := [
	{"id": "first_blood_wave5", "name": "初试蛊道", "desc": "任意一局坚持至第 5 波", "title": "一转新秀", "unlock": "称号「一转新秀」"},
	{"id": "wave10_survivor", "name": "崭露头角", "desc": "任意一局坚持至第 10 波", "title": "族中翘楚", "unlock": "称号「族中翘楚」· 黄龙江畔"},
	{"id": "kill_120", "name": "狼潮试锋", "desc": "累计击杀 120 名敌人", "title": "", "unlock": "方源起手「冰刃蛊」"},
	{"id": "kill_1000", "name": "血染荒原", "desc": "累计击杀 1000 名敌人", "title": "百战蛊师", "unlock": "称号「百战蛊师」"},
	{"id": "kill_5000", "name": "魔威赫赫", "desc": "累计击杀 5000 名敌人", "title": "魔道巨擘", "unlock": "称号「魔道巨擘」"},
	{"id": "wild_gu_first", "name": "野蛊入囊", "desc": "累计在战中炼化 1 只野蛊", "title": "", "unlock": "方源起手「雷盾蛊」"},
	{"id": "killer_move_first", "name": "杀招初成", "desc": "局内领悟任意 1 门凡人杀招", "title": "", "unlock": "方源起手「血月蛊」"},
	{"id": "refine_first", "name": "初开炼炉", "desc": "在同心圆环炼蛊台成功炼成 1 次", "title": "炼道门徒", "unlock": "称号「炼道门徒」"},
	{"id": "refine_master", "name": "巧夺天工", "desc": "炼出极品或异变成色蛊虫 1 次", "title": "毛民传人", "unlock": "称号「毛民传人」"},
	{"id": "stone_gambler", "name": "赌石慧眼", "desc": "在顽石坊累计解石 10 次", "title": "顽石行家", "unlock": "称号「顽石行家」"},
	{"id": "rank_four", "name": "四转之境", "desc": "任意一局空窍突破至四转及以上", "title": "四转豪雄", "unlock": "称号「四转豪雄」"},
	{"id": "cicada_fate", "name": "光阴逆流", "desc": "触发春秋蝉逆转死劫 1 次", "title": "逆流之人", "unlock": "称号「逆流之人」"},
	{"id": "clear_qingmao", "name": "青茅破局", "desc": "通关「青茅山狼潮」", "title": "", "unlock": "解锁后续秘境线索"},
	{"id": "clear_huanglong", "name": "踏浪黄龙", "desc": "通关「黄龙江畔」", "title": "", "unlock": "方源起手「火蛇蛊」"},
	{"id": "clear_white_bone", "name": "白骨遗藏", "desc": "通关「白骨山脉」", "title": "", "unlock": "方源起手「火蛇蛊」"},
	{"id": "clear_shang_arena", "name": "演武魁首", "desc": "通关「商家城演武场」", "title": "", "unlock": "方源起手「分光剑蛊」"},
	{"id": "clear_sancha", "name": "三叉问鼎", "desc": "通关「三叉山传承」", "title": "", "unlock": "解锁狐仙福地"},
	{"id": "clear_hu_immortal", "name": "荡魂福主", "desc": "通关「狐仙福地」", "title": "狐仙福主", "unlock": "称号「狐仙福主」"},
	{"id": "clear_standard", "name": "凡道立身", "desc": "以「标准」或以上难度通关 1 次", "title": "", "unlock": "解锁「困难」难度"},
	{"id": "clear_hard", "name": "百炼成钢", "desc": "以「困难」或以上难度通关 1 次", "title": "十绝克星", "unlock": "解锁「炼狱」难度 · 称号「十绝克星」"},
	{"id": "clear_inferno", "name": "炼狱独行", "desc": "以「炼狱」难度通关 1 次", "title": "大爱仙尊", "unlock": "称号「大爱仙尊」"},
	{"id": "all_heroes_clear", "name": "三雄并世", "desc": "使用全部三位蛊师各通关 1 次", "title": "蛊界尊者", "unlock": "称号「蛊界尊者」"},
]

var save_path := DEFAULT_PATH
var loaded := false
var unlock_all := false
var equipped_title := ""
var stats: Dictionary = {}
var clears: Dictionary = {}
var codex: Dictionary = {}
var achievements: Dictionary = {}
var unlocked: Dictionary = {}
var dungeon_stats: Dictionary = {}
var applied_transactions: Dictionary = {}
var custom_km_blueprints: Array = []
var _loaded_path := ""
var _storage_ok := false


func _init(p_path: String = DEFAULT_PATH) -> void:
	save_path = p_path
	_reset_in_memory()


func _reset_in_memory() -> void:
	unlock_all = false
	equipped_title = ""
	stats = {
		"runs_played": 0,
		"runs_won": 0,
		"total_kills": 0,
		"total_waves_cleared": 0,
		"best_wave": 0,
		"best_kills_run": 0,
		"best_rank": 1,
		"wild_gu_refined": 0,
		"orbit_refined_ok": 0,
		"orbit_extreme_ok": 0,
		"rough_stones_opened": 0,
		"killer_moves_unlocked_total": 0,
		"cicada_rewinds": 0,
		"bosses_slain": 0,
	}
	clears = {
		"arenas": {},
		"characters": {},
		"difficulties": {},
	}
	codex = {
		"gu": {},
		"killer_moves": {},
		"physiques": {},
		"arenas": {},
	}
	achievements = {}
	custom_km_blueprints = []
	dungeon_stats = {
		"runs_played": 0, "runs_won": 0, "total_rooms_cleared": 0, "best_room": 0,
		"total_kills": 0, "best_kills_run": 0, "best_rank": 1, "bosses_slain": 0,
		"cicada_rewinds": 0, "wild_gu_refined": 0, "orbit_refined_ok": 0,
		"orbit_extreme_ok": 0, "rough_stones_opened": 0, "killer_moves_unlocked_total": 0,
		"character_wins": {}, "difficulty_wins": {},
	}
	applied_transactions = {}
	var char_weapons := {}
	for cid in INITIAL_CHAR_WEAPONS:
		for wid in INITIAL_CHAR_WEAPONS[cid]:
			char_weapons[_wkey(str(cid), str(wid))] = true
	unlocked = {
		"arenas": INITIAL_ARENAS.duplicate(),
		"difficulties": INITIAL_DIFFICULTIES.duplicate(),
		"char_weapons": char_weapons,
	}


static func _wkey(char_id: String, weapon_id: String) -> String:
	return "%s::%s" % [char_id, weapon_id]


func extra_starting_weapons(char_id: String) -> Array:
	return (EXTRA_CHAR_WEAPONS.get(char_id, []) as Array).duplicate()


func load_data(force: bool = false) -> bool:
	if loaded and not force and _loaded_path == save_path:
		return _storage_ok
	loaded = true
	_loaded_path = save_path
	if not FileAccess.file_exists(save_path):
		_reset_in_memory()
		_storage_ok = true
		return true
	var raw: Variant = SAVE.read_data(save_path)
	if not _valid_payload(raw):
		_storage_ok = false
		return false
	_reset_in_memory()
	var d: Dictionary = raw
	unlock_all = bool(d.get("unlock_all", false))
	equipped_title = str(d.get("equipped_title", ""))
	if d.get("stats") is Dictionary:
		for k in stats.keys():
			stats[k] = int((d["stats"] as Dictionary).get(k, stats[k]))
	if d.get("clears") is Dictionary:
		var cl: Dictionary = d["clears"]
		for key in ["arenas", "characters", "difficulties"]:
			if cl.get(key) is Dictionary:
				clears[key] = (cl[key] as Dictionary).duplicate(true)
	if d.get("codex") is Dictionary:
		var cx: Dictionary = d["codex"]
		for key in ["gu", "killer_moves", "physiques", "arenas"]:
			if cx.get(key) is Dictionary:
				codex[key] = (cx[key] as Dictionary).duplicate(true)
	if d.get("achievements") is Dictionary:
		achievements = (d["achievements"] as Dictionary).duplicate(true)
	if d.get("unlocked") is Dictionary:
		var u: Dictionary = d["unlocked"]
		if u.get("arenas") is Array:
			var ar_list: Array = []
			for a in u["arenas"]:
				ar_list.append(str(a))
			for base_a in INITIAL_ARENAS:
				if not ar_list.has(base_a):
					ar_list.append(base_a)
			unlocked["arenas"] = ar_list
		if u.get("difficulties") is Array:
			var df_list: Array = []
			for df in u["difficulties"]:
				df_list.append(str(df))
			for base_d in INITIAL_DIFFICULTIES:
				if not df_list.has(base_d):
					df_list.append(base_d)
			unlocked["difficulties"] = df_list
		if u.get("char_weapons") is Dictionary:
			var cw: Dictionary = (u["char_weapons"] as Dictionary).duplicate(true)
			for cid in INITIAL_CHAR_WEAPONS:
				for wid in INITIAL_CHAR_WEAPONS[cid]:
					cw[_wkey(str(cid), str(wid))] = true
			unlocked["char_weapons"] = cw
	if d.v == VERSION:
		dungeon_stats = d.dungeon_stats.duplicate(true)
		applied_transactions = d.applied_transactions.duplicate(true)
	if d.get("custom_km_blueprints") is Array:
		custom_km_blueprints = (d["custom_km_blueprints"] as Array).duplicate(true)
	if not equipped_title.is_empty() and not available_titles().has(equipped_title):
		equipped_title = ""
	_storage_ok = true
	return true


func _payload() -> Dictionary:
	var out := {
		"v": VERSION,
		"unlock_all": unlock_all,
		"equipped_title": equipped_title,
		"stats": stats.duplicate(true),
		"clears": clears.duplicate(true),
		"codex": codex.duplicate(true),
		"achievements": achievements.duplicate(true),
		"unlocked": unlocked.duplicate(true),
		"dungeon_stats": dungeon_stats.duplicate(true),
		"applied_transactions": applied_transactions.duplicate(true),
	}
	if not custom_km_blueprints.is_empty():
		out["custom_km_blueprints"] = custom_km_blueprints.duplicate(true)
	return out


func _valid_payload(raw: Variant) -> bool:
	if not raw is Dictionary or not raw.get("v") is int or raw.v not in [1, VERSION]:
		return false
	if not raw.get("unlock_all") is bool or not raw.get("equipped_title") is String:
		return false
	for key in ["stats", "clears", "codex", "achievements", "unlocked"]:
		if not raw.get(key) is Dictionary:
			return false
	for key in stats:
		if not raw.stats.get(key) is int or raw.stats[key] < 0:
			return false
	for key in ["arenas", "characters", "difficulties"]:
		if not raw.clears.get(key) is Dictionary:
			return false
	for key in ["gu", "killer_moves", "physiques", "arenas"]:
		if not raw.codex.get(key) is Dictionary:
			return false
	for key in ["arenas", "difficulties"]:
		if not raw.unlocked.get(key) is Array:
			return false
		for value in raw.unlocked[key]:
			if not value is String:
				return false
	if raw.has("custom_km_blueprints") and not (raw["custom_km_blueprints"] is Array):
		return false
	if not raw.unlocked.get("char_weapons") is Dictionary:
		return false
	for key in raw.unlocked.char_weapons:
		if not key is String or not raw.unlocked.char_weapons[key] is bool:
			return false
	for map_key in ["arenas", "characters"]:
		for key in raw.clears[map_key]:
			var entry: Variant = raw.clears[map_key][key]
			if not key is String or not entry is Dictionary:
				return false
			for k in ["wins", "best_wave"]:
				if not entry.get(k) is int or entry[k] < 0:
					return false
			if not entry.get("difficulties") is Array or (entry.has("arenas") and not entry.arenas is Array):
				return false
	for key in raw.clears.difficulties:
		if not key is String or not raw.clears.difficulties[key] is int or raw.clears.difficulties[key] < 0:
			return false
	for map_key in raw.codex:
		if map_key not in ["gu", "killer_moves", "physiques", "arenas"]:
			continue
		for key in raw.codex[map_key]:
			var entry: Variant = raw.codex[map_key][key]
			if not key is String or not entry is Dictionary or not entry.get("wins") is int or entry.wins < 0:
				return false
			if map_key == "gu" and (not entry.get("max_rank") is int or entry.max_rank < 1):
				return false
	if raw.v == VERSION:
		if not raw.get("dungeon_stats") is Dictionary or not raw.get("applied_transactions") is Dictionary:
			return false
		for key in dungeon_stats:
			if key in ["character_wins", "difficulty_wins"]:
				if not raw.dungeon_stats.get(key) is Dictionary:
					return false
				for id in raw.dungeon_stats[key]:
					if not id is String or not raw.dungeon_stats[key][id] is int or raw.dungeon_stats[key][id] < 0:
						return false
			elif not raw.dungeon_stats.get(key) is int or raw.dungeon_stats[key] < 0:
				return false
		for key in raw.applied_transactions:
			var receipt: Variant = raw.applied_transactions[key]
			if not key is String or not receipt is Dictionary or not receipt.get("digest") is String or receipt.digest.length() != 64 or not receipt.digest.is_valid_hex_number(false) or not _valid_report(receipt.get("report")):
				return false
	return true


func _valid_report(report: Variant) -> bool:
	if not report is Dictionary:
		return false
	if report.is_empty():
		return true
	if not report.get("won") is bool:
		return false
	for key in ["new_gu", "new_km", "new_physiques", "new_unlocks", "new_records"]:
		if not report.get(key, []) is Array:
			return false
		for text in report.get(key, []):
			if not text is String:
				return false
	if not report.get("new_achievements", []) is Array:
		return false
	for achievement in report.get("new_achievements", []):
		if not achievement is Dictionary or not achievement.get("name") is String:
			return false
	return true


func _fresh_candidate():
	var candidate = get_script().new(save_path)
	return candidate if candidate.load_data(true) else null


func _adopt(candidate) -> void:
	unlock_all = candidate.unlock_all
	equipped_title = candidate.equipped_title
	stats = candidate.stats
	clears = candidate.clears
	codex = candidate.codex
	achievements = candidate.achievements
	unlocked = candidate.unlocked
	dungeon_stats = candidate.dungeon_stats
	applied_transactions = candidate.applied_transactions
	loaded = true
	_loaded_path = save_path
	_storage_ok = true


func _publish(candidate) -> bool:
	if not SAVE.write_data(candidate._payload(), save_path):
		return false
	_adopt(candidate)
	return true


func save() -> bool:
	# Do not overwrite corrupt metadata, or a newer ledger via a stale copy.
	var current = _fresh_candidate()
	if current == null or current.applied_transactions != applied_transactions:
		return false
	return SAVE.write_data(_payload(), save_path)


func reset_progress() -> void:
	var candidate = _fresh_candidate()
	if candidate == null:
		return
	var receipts: Dictionary = candidate.applied_transactions.duplicate(true)
	candidate._reset_in_memory()
	# Reset visible progress, not transaction identities. Old pending
	# checkpoints cannot resurrect rewards after a deliberate reset.
	for id in receipts:
		receipts[id].report = {}
	candidate.applied_transactions = receipts
	_publish(candidate)


func set_unlock_all(enabled: bool) -> void:
	var candidate = _fresh_candidate()
	if candidate != null:
		candidate.unlock_all = enabled
		_publish(candidate)


func is_arena_unlocked(arena_id: String) -> bool:
	if unlock_all or arena_id in INITIAL_ARENAS:
		return true
	return (unlocked["arenas"] as Array).has(arena_id)


func arena_lock_hint(arena_id: String) -> String:
	return str(ARENA_HINTS.get(arena_id, "完成前序秘境挑战解锁"))


func is_difficulty_unlocked(diff_id: String) -> bool:
	var norm := DIFFICULTY.normalize(diff_id)
	if unlock_all or norm in INITIAL_DIFFICULTIES:
		return true
	return (unlocked["difficulties"] as Array).has(norm)


func difficulty_lock_hint(diff_id: String) -> String:
	return str(DIFF_HINTS.get(DIFFICULTY.normalize(diff_id), "通关前序难度解锁"))


func is_starting_weapon_unlocked(char_id: String, weapon_id: String) -> bool:
	if unlock_all:
		return true
	var init_list: Array = INITIAL_CHAR_WEAPONS.get(char_id, [])
	if init_list.has(weapon_id):
		return true
	var cw: Dictionary = unlocked["char_weapons"]
	return bool(cw.get(_wkey(char_id, weapon_id), false))


func starting_weapon_lock_hint(char_id: String, weapon_id: String) -> String:
	return str(WEAPON_HINTS.get(_wkey(char_id, weapon_id), "达成对应局外成就解锁"))


func arena_wins(arena_id: String) -> int:
	var rec: Dictionary = (clears["arenas"] as Dictionary).get(arena_id, {})
	return int(rec.get("wins", 0))


func arena_best_wave(arena_id: String) -> int:
	var rec: Dictionary = (clears["arenas"] as Dictionary).get(arena_id, {})
	return int(rec.get("best_wave", 0))


func arena_cleared_difficulties(arena_id: String) -> Array:
	var rec: Dictionary = (clears["arenas"] as Dictionary).get(arena_id, {})
	return rec.get("difficulties", [])


func arena_highest_diff_label(arena_id: String) -> String:
	var diffs: Array = arena_cleared_difficulties(arena_id)
	for i in range(DIFFICULTY.ORDER.size() - 1, -1, -1):
		var did: String = DIFFICULTY.ORDER[i]
		if diffs.has(did):
			return str(DIFFICULTY.profile(did)["name"])
	return ""


func char_wins(char_id: String) -> int:
	var rec: Dictionary = (clears["characters"] as Dictionary).get(char_id, {})
	return int(rec.get("wins", 0))


func char_best_wave(char_id: String) -> int:
	var rec: Dictionary = (clears["characters"] as Dictionary).get(char_id, {})
	return int(rec.get("best_wave", 0))


func char_cleared_difficulties(char_id: String) -> Array:
	var rec: Dictionary = (clears["characters"] as Dictionary).get(char_id, {})
	return rec.get("difficulties", [])


func diff_wins(diff_id: String) -> int:
	return int((clears["difficulties"] as Dictionary).get(DIFFICULTY.normalize(diff_id), 0))


func distinct_arenas_cleared() -> int:
	var cnt := 0
	var arenas_map: Dictionary = clears["arenas"]
	for aid in arenas_map:
		if int((arenas_map[aid] as Dictionary).get("wins", 0)) > 0:
			cnt += 1
	return cnt


func available_titles() -> Array[String]:
	var out: Array[String] = []
	for ach in ACHIEVEMENTS:
		var aid := str(ach["id"])
		var title := str(ach.get("title", ""))
		if not title.is_empty() and achievements.has(aid) and not out.has(title):
			out.append(title)
	return out


func equip_title(title: String) -> bool:
	var candidate = _fresh_candidate()
	if candidate == null or (not title.is_empty() and not candidate.available_titles().has(title)):
		return false
	candidate.equipped_title = title
	return _publish(candidate)


func achievement_def(ach_id: String) -> Dictionary:
	for ach in ACHIEVEMENTS:
		if str(ach["id"]) == ach_id:
			return ach
	return {}


func achievement_count() -> int:
	return achievements.size()


func gu_codex_count() -> int:
	return (codex["gu"] as Dictionary).size()


func km_codex_count() -> int:
	return (codex["killer_moves"] as Dictionary).size()


func physique_codex_count() -> int:
	return (codex["physiques"] as Dictionary).size()


func _record_codex_gu(gu_id: String, gu_rank: int, won_inc: int, report_new: Array[String]) -> void:
	if gu_id.is_empty():
		return
	var gmap: Dictionary = codex["gu"]
	if not gmap.has(gu_id):
		gmap[gu_id] = {"max_rank": maxi(1, gu_rank), "wins": won_inc}
		report_new.append(gu_id)
	else:
		var entry: Dictionary = gmap[gu_id]
		entry["max_rank"] = maxi(int(entry.get("max_rank", 1)), gu_rank)
		entry["wins"] = int(entry.get("wins", 0)) + won_inc


func _record_codex_km(km_id: String, won_inc: int, report_new: Array[String]) -> void:
	if km_id.is_empty():
		return
	var kmap: Dictionary = codex["killer_moves"]
	if not kmap.has(km_id):
		kmap[km_id] = {"wins": won_inc}
		report_new.append(km_id)
	elif won_inc > 0:
		var entry: Dictionary = kmap[km_id]
		entry["wins"] = int(entry.get("wins", 0)) + won_inc


func _record_codex_physique(pkey: String, won_inc: int, report_new: Array[String]) -> void:
	if pkey.is_empty():
		return
	var pmap: Dictionary = codex["physiques"]
	if not pmap.has(pkey):
		pmap[pkey] = {"wins": won_inc}
		report_new.append(pkey)
	elif won_inc > 0:
		var entry: Dictionary = pmap[pkey]
		entry["wins"] = int(entry.get("wins", 0)) + won_inc


func _record_discoveries_in_memory(run) -> void:
	var dummy_gu: Array[String] = []
	var dummy_km: Array[String] = []
	var dummy_ph: Array[String] = []
	for w in run.weapons:
		_record_codex_gu(str(w.get("id", "")), int(run.get_weapon_gu_rank(w)), 0, dummy_gu)
	for iid in run.items:
		if int(run.items[iid]) > 0 and bool(run.is_utility_gu(str(iid))):
			_record_codex_gu(str(iid), 1, 0, dummy_gu)
	for km in run.killer_moves:
		if bool(km.get("is_custom", false)) or bool(km.get("woven", false)):
			continue
		_record_codex_km(str(km.get("id", "")), 0, dummy_km)
	if EXTREME.is_active_extreme(run.cult):
		_record_codex_physique(EXTREME.get_physique_key(run.cult), 0, dummy_ph)


func apply_discoveries(run) -> Dictionary:
	if run == null:
		return {"ok": false, "changed": false}
	var candidate = _fresh_candidate()
	if candidate == null:
		return {"ok": false, "changed": false}
	var before: Dictionary = candidate.codex.duplicate(true)
	candidate._record_discoveries_in_memory(run)
	var changed: bool = candidate.codex != before
	if not changed:
		_adopt(candidate)
		return {"ok": true, "changed": false}
	var ok := _publish(candidate)
	return {"ok": ok, "changed": ok}


func record_discoveries(run) -> bool:
	return bool(apply_discoveries(run).get("changed", false))


func _unlock_arena(aid: String, out: Array[String]) -> void:
	var list: Array = unlocked["arenas"]
	if not list.has(aid):
		list.append(aid)
		out.append("秘境 · " + str(ARENA_NAMES.get(aid, aid)))


func _unlock_diff(did: String, out: Array[String]) -> void:
	var norm := DIFFICULTY.normalize(did)
	var list: Array = unlocked["difficulties"]
	if not list.has(norm):
		list.append(norm)
		out.append("难度 · " + str(DIFFICULTY.profile(norm)["name"]))


func _unlock_weapon(cid: String, wid: String, out: Array[String]) -> void:
	var key := _wkey(cid, wid)
	var cw: Dictionary = unlocked["char_weapons"]
	if not bool(cw.get(key, false)):
		cw[key] = true
		var cname := "方源" if cid.contains("fang_yuan") else ("白凝冰" if cid.contains("bai_ning") else "黑楼兰")
		out.append("%s起手 · %s" % [cname, str(GU_DISPLAY_NAMES.get(wid, wid))])


func _grant_ach(aid: String, out_achs: Array[Dictionary]) -> void:
	if achievements.has(aid):
		return
	var def := achievement_def(aid)
	if def.is_empty():
		return
	achievements[aid] = {"at_run": int(stats["runs_played"])}
	out_achs.append(def)


func _evaluate_unlocks_and_achievements(run, won: bool, new_achs: Array[Dictionary], new_unlocks: Array[String]) -> void:
	var total_wins := int(stats["runs_won"])
	var distinct_a := distinct_arenas_cleared()
	var best_wave := int(stats["best_wave"])
	var total_kills := int(stats["total_kills"])
	var wild_ok := int(stats["wild_gu_refined"])
	var km_total := int(stats["killer_moves_unlocked_total"])
	var ref_ok := int(stats["orbit_refined_ok"])
	var ref_ext := int(stats["orbit_extreme_ok"])
	var stones := int(stats["rough_stones_opened"])
	var best_rank := int(stats["best_rank"])
	var cicada := int(stats["cicada_rewinds"])

	# Achievements
	if best_wave >= 5:
		_grant_ach("first_blood_wave5", new_achs)
	if best_wave >= 10:
		_grant_ach("wave10_survivor", new_achs)
	if total_kills >= 120:
		_grant_ach("kill_120", new_achs)
	if total_kills >= 1000:
		_grant_ach("kill_1000", new_achs)
	if total_kills >= 5000:
		_grant_ach("kill_5000", new_achs)
	if wild_ok >= 1:
		_grant_ach("wild_gu_first", new_achs)
	if km_total >= 1:
		_grant_ach("killer_move_first", new_achs)
	if ref_ok >= 1:
		_grant_ach("refine_first", new_achs)
	if ref_ext >= 1:
		_grant_ach("refine_master", new_achs)
	if stones >= 10:
		_grant_ach("stone_gambler", new_achs)
	if best_rank >= 4:
		_grant_ach("rank_four", new_achs)
	if cicada >= 1:
		_grant_ach("cicada_fate", new_achs)

	for aid in ["qingmao", "huanglong", "white_bone", "shang_arena", "sancha", "hu_immortal"]:
		if arena_wins(aid) > 0:
			_grant_ach("clear_" + aid, new_achs)
	if diff_wins("standard") + diff_wins("hard") + diff_wins("inferno") > 0:
		_grant_ach("clear_standard", new_achs)
	if diff_wins("hard") + diff_wins("inferno") > 0:
		_grant_ach("clear_hard", new_achs)
	if diff_wins("inferno") > 0:
		_grant_ach("clear_inferno", new_achs)
	var all_three := true
	for cid in INITIAL_CHAR_WEAPONS.keys():
		if char_wins(str(cid)) <= 0:
			all_three = false
			break
	if all_three:
		_grant_ach("all_heroes_clear", new_achs)

	# Arena unlocks
	if arena_wins("qingmao") > 0 or arena_wins("stone_forest") > 0 or best_wave >= 10:
		_unlock_arena("huanglong", new_unlocks)
	if arena_wins("huanglong") > 0 or total_wins >= 1:
		_unlock_arena("white_bone", new_unlocks)
	if arena_wins("white_bone") > 0 or distinct_a >= 2:
		_unlock_arena("shang_arena", new_unlocks)
	if arena_wins("shang_arena") > 0 or distinct_a >= 3:
		_unlock_arena("sancha", new_unlocks)
	if arena_wins("sancha") > 0 or distinct_a >= 4:
		_unlock_arena("hu_immortal", new_unlocks)

	# Difficulty unlocks
	if diff_wins("standard") + diff_wins("hard") + diff_wins("inferno") > 0:
		_unlock_diff("hard", new_unlocks)
	if diff_wins("hard") + diff_wins("inferno") > 0:
		_unlock_diff("inferno", new_unlocks)

	# Starting Gu unlocks
	var bai_rec: Dictionary = (clears["characters"] as Dictionary).get("character_ri_bai_ning_bing", {})
	var hei_rec: Dictionary = (clears["characters"] as Dictionary).get("character_ri_hei_lou_lan", {})
	if total_kills >= 120 or not bai_rec.is_empty():
		_unlock_weapon("character_ri_fang_yuan_proto", "weapon_ri_ice_blade", new_unlocks)
	if km_total >= 1 or total_wins >= 1:
		_unlock_weapon("character_ri_fang_yuan_proto", "weapon_ri_blood_moon", new_unlocks)
	if wild_ok >= 1 or arena_wins("qingmao") > 0:
		_unlock_weapon("character_ri_fang_yuan_proto", "weapon_ri_thunder_shield", new_unlocks)
	if arena_wins("huanglong") > 0 or arena_wins("white_bone") > 0:
		_unlock_weapon("character_ri_fang_yuan_proto", "weapon_ri_fire_snake", new_unlocks)
	if arena_wins("shang_arena") > 0 or distinct_a >= 3:
		_unlock_weapon("character_ri_fang_yuan_proto", "weapon_ri_sword_split_light", new_unlocks)
	if int(bai_rec.get("best_wave", 0)) >= 10 or total_wins >= 1:
		_unlock_weapon("character_ri_bai_ning_bing", "weapon_ri_moon_blade", new_unlocks)
	if int(hei_rec.get("best_wave", 0)) >= 10 or total_wins >= 1:
		_unlock_weapon("character_ri_hei_lou_lan", "weapon_ri_earth_blade_gu", new_unlocks)

	# Silence unused warning while keeping signature expressive
	if won and run != null and equipped_title.is_empty():
		var titles := available_titles()
		if not titles.is_empty():
			pass


func record_run_end(run, won: bool) -> Dictionary:
	# Compatibility helper for callers that explicitly supply a completed run.
	# Actual UI settlement uses the run-file outbox before this meta operation.
	var event := TX.make_event(run, run.meta_run_id, "survival", won, int(run.wave))
	var result := apply_transaction(event)
	return result.get("report", {})


func lookup_receipt(event: Dictionary) -> Dictionary:
	if not TX.valid_event(event):
		return {"ok": false}
	var candidate = _fresh_candidate()
	if candidate == null:
		return {"ok": false}
	var receipt: Variant = candidate.applied_transactions.get(event.id)
	if not receipt is Dictionary or receipt.digest != TX.digest(event):
		return {"ok": false}
	_adopt(candidate)
	return {"ok": true, "report": receipt.report.duplicate(true), "already_applied": true}


func apply_transaction(event: Dictionary) -> Dictionary:
	if not TX.valid_event(event):
		return {"ok": false}
	var candidate = _fresh_candidate()
	if candidate == null:
		return {"ok": false}
	var hash_value := TX.digest(event)
	if candidate.applied_transactions.has(event.id):
		var receipt: Dictionary = candidate.applied_transactions[event.id]
		if receipt.digest != hash_value:
			return {"ok": false}
		_adopt(candidate)
		return {"ok": true, "report": receipt.report.duplicate(true), "already_applied": true}
	var report: Dictionary = candidate._apply_survival(event) if event.mode == "survival" else candidate._apply_dungeon(event)
	candidate.applied_transactions[event.id] = {"digest": hash_value, "report": report.duplicate(true)}
	if not _publish(candidate):
		return {"ok": false}
	return {"ok": true, "report": report, "already_applied": false}


# Keep historical end-of-run receipts reproducible. Filter their move IDs
# only when updating the fixed inherited codex, never in the saved event.
static func _inherited_ids(event: Dictionary) -> Array:
	return event.kms.filter(func(id): return not id.begins_with("woven_") and not id.begins_with("custom_km_"))


func _apply_survival(event: Dictionary) -> Dictionary:
	var won: bool = event.won
	var prev_best_wave := int(stats["best_wave"])
	var prev_best_kills := int(stats["best_kills_run"])
	var run_wave: int = event.progress
	var run_kills: int = event.kills
	var run_rank: int = event.rank
	var cid: String = event.char_id
	var aid: String = event.arena_id
	var did: String = event.difficulty_id

	stats["runs_played"] = int(stats["runs_played"]) + 1
	if won:
		stats["runs_won"] = int(stats["runs_won"]) + 1
	stats["total_kills"] = int(stats["total_kills"]) + run_kills
	stats["total_waves_cleared"] = int(stats["total_waves_cleared"]) + (run_wave if won else maxi(0, run_wave - 1))
	stats["best_wave"] = maxi(prev_best_wave, run_wave)
	stats["best_kills_run"] = maxi(prev_best_kills, run_kills)
	stats["best_rank"] = maxi(int(stats["best_rank"]), run_rank)
	stats["wild_gu_refined"] = int(stats["wild_gu_refined"]) + int(event.wild)
	stats["orbit_refined_ok"] = int(stats["orbit_refined_ok"]) + int(event.refines)
	stats["orbit_extreme_ok"] = int(stats["orbit_extreme_ok"]) + int(event.extreme_refines)
	stats["rough_stones_opened"] = int(stats["rough_stones_opened"]) + int(event.stones)
	var inherited := _inherited_ids(event)
	stats["killer_moves_unlocked_total"] = int(stats["killer_moves_unlocked_total"]) + inherited.size()
	stats["cicada_rewinds"] = int(stats["cicada_rewinds"]) + int(event.rewinds)
	stats["bosses_slain"] = int(stats["bosses_slain"]) + int(event.bosses)

	# Arena & character clear records
	var a_map: Dictionary = clears["arenas"]
	var a_rec: Dictionary = a_map.get(aid, {"wins": 0, "best_wave": 0, "difficulties": []})
	a_rec["best_wave"] = maxi(int(a_rec.get("best_wave", 0)), run_wave)
	if won:
		a_rec["wins"] = int(a_rec.get("wins", 0)) + 1
		var adiffs: Array = a_rec.get("difficulties", [])
		if not adiffs.has(did):
			adiffs.append(did)
		a_rec["difficulties"] = adiffs
	a_map[aid] = a_rec

	var c_map: Dictionary = clears["characters"]
	var c_rec: Dictionary = c_map.get(cid, {"wins": 0, "best_wave": 0, "difficulties": [], "arenas": []})
	c_rec["best_wave"] = maxi(int(c_rec.get("best_wave", 0)), run_wave)
	if won:
		c_rec["wins"] = int(c_rec.get("wins", 0)) + 1
		var cdiffs: Array = c_rec.get("difficulties", [])
		if not cdiffs.has(did):
			cdiffs.append(did)
		c_rec["difficulties"] = cdiffs
		var carenas: Array = c_rec.get("arenas", [])
		if not carenas.has(aid):
			carenas.append(aid)
		c_rec["arenas"] = carenas
	c_map[cid] = c_rec

	if won:
		var d_map: Dictionary = clears["difficulties"]
		d_map[did] = int(d_map.get(did, 0)) + 1

	# Codex updates
	var new_gu: Array[String] = []
	var new_km: Array[String] = []
	var new_ph: Array[String] = []
	var won_inc := 1 if won else 0
	for id in event.gu:
		_record_codex_gu(str(id), int(event.gu[id]), won_inc, new_gu)
	for id in inherited:
		_record_codex_km(str(id), won_inc, new_km)
	_record_codex_physique(str(event.physique), won_inc, new_ph)
	var ax_map: Dictionary = codex["arenas"]
	var ax_rec: Dictionary = ax_map.get(aid, {"wins": 0})
	ax_rec["wins"] = int(ax_rec.get("wins", 0)) + won_inc
	ax_map[aid] = ax_rec

	var new_achs: Array[Dictionary] = []
	var new_unlocks: Array[String] = []
	_evaluate_unlocks_and_achievements(null, won, new_achs, new_unlocks)

	var new_records: Array[String] = []
	if run_wave > prev_best_wave and prev_best_wave > 0:
		new_records.append("最高波次 %d" % run_wave)
	if run_kills > prev_best_kills and prev_best_kills > 0:
		new_records.append("单局击杀 %d" % run_kills)

	return {
		"won": won,
		"new_achievements": new_achs,
		"new_unlocks": new_unlocks,
		"new_gu": new_gu,
		"new_km": new_km,
		"new_physiques": new_ph,
		"new_records": new_records,
	}


func _apply_dungeon(event: Dictionary) -> Dictionary:
	# Dungeon wins/rooms NEVER masquerade as survival clears or difficulty
	# unlocks. The shared codex may discover entries, but gains no survival wins.
	var d := dungeon_stats
	d.runs_played += 1
	if event.won:
		d.runs_won += 1
		for key in ["character_wins", "difficulty_wins"]:
			var id: String = event.char_id if key == "character_wins" else event.difficulty_id
			d[key][id] = int(d[key].get(id, 0)) + 1
	d.total_rooms_cleared += event.progress
	d.best_room = maxi(d.best_room, event.progress)
	d.total_kills += event.kills
	d.best_kills_run = maxi(d.best_kills_run, event.kills)
	d.best_rank = maxi(d.best_rank, event.rank)
	d.bosses_slain += event.bosses
	d.cicada_rewinds += event.rewinds
	d.wild_gu_refined += event.wild
	d.orbit_refined_ok += event.refines
	d.orbit_extreme_ok += event.extreme_refines
	d.rough_stones_opened += event.stones
	var inherited := _inherited_ids(event)
	d.killer_moves_unlocked_total += inherited.size()
	var new_gu: Array[String] = []
	var new_km: Array[String] = []
	var new_ph: Array[String] = []
	for id in event.gu:
		_record_codex_gu(str(id), int(event.gu[id]), 0, new_gu)
	for id in inherited:
		_record_codex_km(str(id), 0, new_km)
	_record_codex_physique(str(event.physique), 0, new_ph)
	return {"won": event.won, "mode": "dungeon", "new_gu": new_gu, "new_km": new_km, "new_physiques": new_ph}


func save_custom_km_blueprint(km: Dictionary) -> bool:
	if not km is Dictionary or km.get("woven", false) or str(km.get("core_gu_id", "")).is_empty():
		return false
	var bp := CUSTOM_KM.to_blueprint(km)
	var bpid := str(bp.get("id", ""))
	if bpid.is_empty():
		bpid = "bp_%d" % (custom_km_blueprints.size() + 1)
		bp["id"] = bpid
	for i in range(custom_km_blueprints.size()):
		if str(custom_km_blueprints[i].get("id", "")) == bpid:
			custom_km_blueprints[i] = bp
			return true
	if custom_km_blueprints.size() >= CUSTOM_KM.MAX_BLUEPRINTS:
		return false
	custom_km_blueprints.append(bp)
	return true


func delete_custom_km_blueprint(bp_id: String) -> bool:
	for i in range(custom_km_blueprints.size()):
		if str(custom_km_blueprints[i].get("id", "")) == bp_id:
			custom_km_blueprints.remove_at(i)
			return true
	return false
