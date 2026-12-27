extends RefCounted

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const REFINE = preload("res://rules/brotato/refinement_system.gd")
const DAO = preload("res://rules/brotato/dao_traits.gd")
const DAO_TALENT = preload("res://rules/brotato/dao_talent_tree.gd")
const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")
const MOD_EXT = preload("res://rules/brotato/mod_catalog_ext.gd")
const MOD_CATALOG = preload("res://rules/brotato/mod_catalog.gd")

const MAX_WEAPONS := 6
const SHOP_SLOTS := 4
const CICADA_LUCK_COST := 10

const STAT_NAMES := MOD_CATALOG.STAT_LABELS

const STAT_DETAILS := {
	"stat_max_hp": "壮养体魄，提高气血上限",
	"stat_hp_regeneration": "生机流转，战中自行回复气血",
	"stat_lifesteal": "攻伐命中时，有机会汲血疗伤",
	"stat_percent_damage": "增幅主战蛊与杀招的伤害",
	"stat_melee_damage": "增幅贴身攻伐类蛊术的伤害",
	"stat_ranged_damage": "增幅隔空攻伐类蛊术的伤害",
	"stat_elemental_damage": "增幅冰、火、雷等术法的威能",
	"stat_attack_speed": "缩短主战蛊两次催动的间隔",
	"stat_crit_chance": "提高攻伐时打出会心重击的几率",
	"stat_engineering": "增幅部分阵道手段的威能",
	"stat_range": "延长主战蛊可触及的距离",
	"stat_armor": "护持周身，减轻受击伤害",
	"stat_dodge": "提高受击时避开伤害的几率",
	"stat_speed": "加快蛊师走位与腾挪",
	"stat_luck": "利于觅得珍稀货品与破境机缘",
	"stat_harvesting": "扩大拾取范围，增加波末收成",
}

const PERCENT_STATS: Array[String] = [
	"stat_percent_damage", "stat_attack_speed", "stat_crit_chance", "stat_dodge", "stat_speed",
]

const STAT_ORDER: Array[String] = [
	"stat_max_hp", "stat_hp_regeneration", "stat_lifesteal", "stat_percent_damage",
	"stat_melee_damage", "stat_ranged_damage", "stat_elemental_damage", "stat_attack_speed",
	"stat_crit_chance", "stat_engineering", "stat_range", "stat_armor",
	"stat_dodge", "stat_speed", "stat_luck", "stat_harvesting"
]

const UPGRADE_POOL := [
	{"stat": "stat_max_hp", "title": "强体锻骨", "values": [3, 6, 9, 12]},
	{"stat": "stat_hp_regeneration", "title": "生机滋养", "values": [2, 3, 5, 8]},
	{"stat": "stat_lifesteal", "title": "血道汲取", "values": [1, 2, 4, 6]},
	{"stat": "stat_percent_damage", "title": "杀伐凌厉", "values": [5, 8, 12, 18]},
	{"stat": "stat_melee_damage", "title": "近身摧折", "values": [2, 4, 6, 9]},
	{"stat": "stat_ranged_damage", "title": "驭蛊击远", "values": [2, 4, 6, 9]},
	{"stat": "stat_elemental_damage", "title": "灵韵暴涨", "values": [2, 4, 6, 9]},
	{"stat": "stat_attack_speed", "title": "催蛊迅捷", "values": [5, 10, 15, 22]},
	{"stat": "stat_crit_chance", "title": "要害洞察", "values": [3, 5, 8, 12]},
	{"stat": "stat_armor", "title": "铁皮护体", "values": [1, 2, 4, 6]},
	{"stat": "stat_dodge", "title": "幻影身法", "values": [3, 6, 9, 12]},
	{"stat": "stat_speed", "title": "疾风御行", "values": [3, 5, 8, 11]},
	{"stat": "stat_luck", "title": "气运加身", "values": [5, 10, 15, 22]},
	{"stat": "stat_harvesting", "title": "收拢战利", "values": [5, 8, 12, 18]},
	{"stat": "stat_range", "title": "催蛊及远", "values": [15, 25, 40, 60]},
	{"stat": "stat_engineering", "title": "阵道精巧", "values": [2, 4, 6, 9]}
]

var defs
var ext: MOD_EXT
var rng := RandomNumberGenerator.new()

var char_id := "character_ri_fang_yuan_proto"
var arena_id := "qingmao"
var char_def: Dictionary = {}
var arena: Dictionary = {}
var difficulty_id := DIFFICULTY.STANDARD

var wave := 1
var max_waves := 20
var gold := 30
var rough_stones: Array = []
var stone_shop_bought_wave := -1
var stone_shop_stock: Dictionary = {}

const ROUGH_GRADES := [
	{"id": "mixed", "name": "杂等顽石", "price": 12, "empty": 55, "material": 23, "gu": 9, "materials": 2, "gold_min": 8, "gold_max": 18, "icon": "res://art/mod/ui/rough_mixed.png"},
	{"id": "lower", "name": "下等顽石", "price": 20, "empty": 42, "material": 24, "gu": 15, "materials": 3, "gold_min": 10, "gold_max": 24, "icon": "res://art/mod/ui/rough_lower.png"},
	{"id": "middle", "name": "中等顽石", "price": 33, "empty": 33, "material": 24, "gu": 21, "materials": 4, "gold_min": 16, "gold_max": 38, "icon": "res://art/mod/ui/rough_middle.png"},
	{"id": "higher", "name": "高等顽石", "price": 53, "empty": 23, "material": 25, "gu": 28, "materials": 5, "gold_min": 24, "gold_max": 58, "icon": "res://art/mod/ui/rough_higher.png"},
	{"id": "special", "name": "特等顽石", "price": 82, "empty": 15, "material": 24, "gu": 38, "materials": 7, "gold_min": 35, "gold_max": 85, "icon": "res://art/mod/ui/rough_special.png"},
]
var xp := 0.0
var level := 1
var xp_next := 22.0
var pending_levelups := 0
var levelup_choices: Array = []

var reroll_count := 0
var free_rerolls := 0

var weapons: Array = []
var items: Dictionary = {}
var item_order: Array[String] = []
var unlocked_specials: Dictionary = {}
var stats_bonus: Dictionary = {}

var cult: Dictionary = {}
var soul: Dictionary = {}
var refinement: Dictionary = {}

var marks: Dictionary = {}
var insight: Dictionary = {}
var dao_talents: Dictionary = {}
var wave_damage_paths: Dictionary = {}

var engrave_available := 0
var engrave_used := 0
var engrave_last_undo: Dictionary = {}
var insight_pending_levels := 0
var insight_offers: Array[String] = []
var ref_marks_wave := 0

var killer_moves: Array = []
var km_cooldowns: Dictionary = {}
var auto_cast_km := true

var shop_offers: Array = []
var shop_locked: Array = []

var cicada_uses := 0
var cicada_last_wave := -1
var awakening_pending := true
var pending_perk_pick := false

var kills_total := 0
var wave_kills := 0
var wave_summary: Dictionary = {}
var log: Array[String] = []


func _init(p_defs, p_char_id: String, p_weapon_id: String, p_arena_id: String, seed_val: int = 42,
		p_difficulty_id: String = DIFFICULTY.STANDARD) -> void:
	defs = p_defs
	ext = MOD_EXT.new()
	ext.ensure_loaded()
	rng.seed = seed_val
	char_id = p_char_id
	arena_id = p_arena_id
	char_def = defs.characters_by_id.get(char_id, defs.characters[0] if not defs.characters.is_empty() else {})
	arena = defs.arenas_by_id.get(arena_id, defs.arenas[0] if not defs.arenas.is_empty() else {})
	difficulty_id = DIFFICULTY.normalize(p_difficulty_id)
	gold = int(DIFFICULTY.profile(difficulty_id)["opening_gold"])

	var all_p: Array = all_path_ids()
	cult = CULT_V2.new_cultivation(all_p)
	soul = SOUL.new_soul()
	refinement = REFINE.new_refinement()
	cult["soul"] = soul
	cult["refinement"] = refinement

	for p in all_p:
		marks[str(p)] = 0
		insight[str(p)] = 0

	var sw := p_weapon_id
	if sw == "" and char_def.has("starting_weapons"):
		var sws: Array = char_def["starting_weapons"]
		if not sws.is_empty():
			sw = str(sws[0])
	if sw == "" or not defs.weapons_by_id.has(sw):
		sw = "weapon_ri_moon_blade"
	add_weapon(sw, 0)

	var mechs: Array = char_def.get("mechanisms", [])
	if mechs.has("cicada"):
		refinement["natal_gu"] = {"type": "cicada", "id": "cicada", "slot": -1, "locked": true}

	var w_path: String = str((defs.weapons_by_id.get(sw, {}) as Dictionary).get("path", "moon"))
	if all_p.has(w_path):
		cult["main_path"] = w_path

	var a_mode: String = str(char_def.get("awakening_mode", "random"))
	if a_mode == "fixed_extreme":
		CULT_V2.awaken_character(cult, _state_view(), all_p, char_def, arena, "extreme", str(char_def.get("physique", "")), rng)
		awakening_pending = false
	else:
		var op: Dictionary = arena.get("opening", {})
		if int(op.get("rank", 1)) > 1:
			CULT_V2.awaken_character(cult, _state_view(), all_p, char_def, arena, "arena", "", rng)
		else:
			CULT_V2.awaken_character(cult, _state_view(), all_p, char_def, arena, "safe_random", "", rng)
		awakening_pending = true

	refresh_killer_moves()
	add_log("踏入 %s · 起手 %s" % [str(arena.get("name", "青茅山")), str((defs.weapons_by_id.get(sw, {}) as Dictionary).get("name", sw))])


func _state_view() -> Dictionary:
	return {"marks": marks, "insight": insight, "cultivation": cult}


func all_path_ids() -> Array:
	var names: Dictionary = defs.paths.get("names", {})
	var keys := names.keys()
	keys.sort()
	return keys


func path_name(p: String) -> String:
	return defs.path_name(p)


func path_color(p: String) -> Color:
	var syn: Dictionary = defs.paths.get("synergy", {})
	var entry: Dictionary = syn.get(p, {})
	return Color.html(str(entry.get("color", "#6ce6cd")))


func essence_color() -> Color:
	return CULT_V2.essence_color(cult)


func essence_stage_label() -> String:
	return CULT_V2.essence_stage_label(cult)


func aptitude_label() -> String:
	if EXTREME.is_active_extreme(cult):
		return str(EXTREME.get_profile(EXTREME.get_physique_key(cult)).get("name", "十绝体"))
	return str(CULT_V2.GRADE_LABELS.get(str(cult.get("grade", "bing")), "丙等")) + "资质"


func weapon_tier_data(w_entry: Dictionary) -> Dictionary:
	var wdef: Dictionary = defs.weapons_by_id.get(str(w_entry.get("id", "")), {})
	var tiers: Array = wdef.get("tiers", [])
	var tidx: int = clampi(int(w_entry.get("tier", 0)), 0, maxi(0, tiers.size() - 1))
	return tiers[tidx] if not tiers.is_empty() else {}


func get_weapon_gu_rank(w_entry: Dictionary) -> int:
	if bool(w_entry.get("rank5", false)):
		return 5
	return clampi(int(w_entry.get("tier", 0)) + 1, 1, 4)


func can_activate_weapon(slot: int) -> bool:
	if slot < 0 or slot >= weapons.size():
		return false
	var weapon: Dictionary = weapons[slot]
	return get_weapon_gu_rank(weapon) <= int(cult.get("zhuanshu", 1)) or can_use_lotus_bridge(weapon)


func can_use_lotus_bridge(weapon: Dictionary) -> bool:
	return str(weapon.get("id", "")) == "item_ri_back_armor_gu" and get_weapon_gu_rank(weapon) == 2 \
		and int(cult.get("zhuanshu", 1)) == 1 and float(cult.get("zuida_zhenyuan", 0.0)) >= 800.0 \
		and int(items.get("item_ri_heavenly_essence_lotus", 0)) > 0


func add_weapon(fam_id: String, tier: int = 0, quality: String = "normal") -> bool:
	if weapons.size() >= MAX_WEAPONS or not defs.weapons_by_id.has(fam_id):
		return false
	var w := _new_weapon_entry(fam_id, tier, quality)
	weapons.append(w)
	_record_owned_rank(fam_id, int(w["tier"]) + 1)
	CULT_V2.add_proficiency(cult, str(w["path"]), 8.0, true)
	refresh_killer_moves()
	return true


func _new_weapon_entry(fam_id: String, tier: int, quality := "normal") -> Dictionary:
	var wdef: Dictionary = defs.weapons_by_id[fam_id]
	return {
		"id": fam_id,
		"tier": clampi(tier, int(wdef.get("minimum_tier", 0)), 3),
		"rank5": false,
		"quality": quality,
		"path": str(wdef.get("path", "moon")),
		"kills": 0,
		"dmg": 0
	}


func _record_owned_rank(fam_id: String, rank: int) -> void:
	var m: Dictionary = cult.get("owned_gu_ranks", {})
	var arr: Array = m.get(fam_id, [])
	if not arr.has(rank):
		arr.append(rank)
		arr.sort()
	m[fam_id] = arr
	cult["owned_gu_ranks"] = m


func replace_weapon_in_slot(slot: int, new_fam_id: String, tier: int, quality: String = "normal") -> bool:
	if slot < 0 or slot >= weapons.size() or not defs.weapons_by_id.has(new_fam_id):
		return false
	var old: Dictionary = weapons[slot]
	var path: String = str((defs.weapons_by_id[new_fam_id] as Dictionary).get("path", "moon"))
	weapons[slot] = {
		"id": new_fam_id,
		"tier": clampi(tier, 0, 3),
		"rank5": false,
		"quality": quality,
		"path": path,
		"kills": int(old.get("kills", 0)),
		"dmg": int(old.get("dmg", 0))
	}
	_inherit_natal_on_upgrade(slot, str(old["id"]), new_fam_id)
	refresh_killer_moves()
	return true


func add_item(item_id: String, count: int = 1) -> bool:
	if not defs.items_by_id.has(item_id):
		return false
	if is_utility_gu(item_id) and count > 0 and weapons.size() < MAX_WEAPONS:
		if count == 1:
			return add_weapon(item_id)
		while count > 0 and weapons.size() < MAX_WEAPONS:
			add_weapon(item_id)
			count -= 1
		if count == 0:
			return true
	var item: Dictionary = defs.items_by_id[item_id]
	var max_nb: int = -1 if is_utility_gu(item_id) else int(item.get("max_nb", -1))
	var cur: int = int(items.get(item_id, 0))
	if max_nb > 0 and cur >= max_nb:
		return false
	var add_c: int = count if max_nb <= 0 else mini(count, max_nb - cur)
	if add_c <= 0:
		return false
	items[item_id] = cur + add_c
	if not item_order.has(item_id):
		item_order.append(item_id)
	var path: String = str(item.get("path", "general"))
	if defs.paths.get("names", {}).has(path):
		CULT_V2.add_proficiency(cult, path, 6.0, false)
	refresh_killer_moves()
	return true


func remove_item(item_id: String, count: int = 1) -> bool:
	var cur: int = int(items.get(item_id, 0))
	if cur < count or count <= 0:
		return false
	var left: int = cur - count
	if left <= 0:
		items.erase(item_id)
		item_order.erase(item_id)
	else:
		items[item_id] = left
	refresh_killer_moves()
	return true


func is_utility_gu(id: String) -> bool:
	return bool((defs.weapons_by_id.get(id, {}) as Dictionary).get("utility", false))


func equip_reserve_gu(id: String) -> bool:
	if not is_utility_gu(id) or int(items.get(id, 0)) <= 0 or not add_weapon(id):
		return false
	remove_item(id)
	return true


func fusion_material_count(id: String) -> int:
	var count := int(items.get(id, 0))
	if is_utility_gu(id):
		for slot in range(weapons.size()):
			if str(weapons[slot]["id"]) == id and not is_weapon_natal(slot):
				count += 1
	return count


func _consume_fusion_material(id: String, count: int) -> void:
	var in_bag := mini(int(items.get(id, 0)), count)
	if in_bag > 0:
		remove_item(id, in_bag)
	count -= in_bag
	for slot in range(weapons.size() - 1, -1, -1):
		if count <= 0:
			break
		if str(weapons[slot]["id"]) == id and not is_weapon_natal(slot):
			weapons.remove_at(slot)
			_shift_slot_maps_after_remove(slot)
			count -= 1


func add_insight(path: String, amount: int, source: String = "") -> int:
	if path == "" or amount <= 0:
		return 0
	var cur: int = int(insight.get(path, 0))
	var gained: int = mini(DAO.MAX_INSIGHT - cur, amount)
	if gained > 0:
		insight[path] = cur + gained
		marks[path] = mini(DAO.MAX_MARKS, int(marks.get(path, 0)) + gained)
		CULT_V2.add_proficiency(cult, path, float(gained) * 0.8, false)
		if source != "":
			add_log("%s心印 +%d（当前 %d）" % [path_name(path), gained, int(insight[path])])
	return gained


func add_marks(path: String, amount: int, source: String = "") -> int:
	if path == "" or amount <= 0:
		return 0
	var cur: int = int(marks.get(path, 0))
	var gained: int = mini(DAO.MAX_MARKS - cur, amount)
	if gained > 0:
		marks[path] = cur + gained
		insight[path] = mini(DAO.MAX_INSIGHT, int(insight.get(path, 0)) + maxi(1, int(floor(float(gained) * 0.25))))
		if source != "":
			add_log("%s道痕 +%d（总 %d）" % [path_name(path), gained, int(marks[path])])
	return gained


func dao_talent_points_earned(path: String) -> int:
	return DAO_TALENT.earned_points_for_marks(int(marks.get(path, 0)))


func dao_talent_points_available(path: String) -> int:
	return DAO_TALENT.available_points(marks, dao_talents, path)


func dao_talent_total_available() -> int:
	return DAO_TALENT.total_available_points(marks, dao_talents, all_path_ids())


func upgrade_dao_talent(path: String, node_id: String) -> Dictionary:
	var res := DAO_TALENT.upgrade_node(marks, dao_talents, path, node_id)
	if bool(res.get("ok", false)):
		var tree := DAO_TALENT.get_tree(path, defs.paths)
		var nd: Dictionary = tree.get(node_id, {})
		add_log("道痕悟道：%s · %s (%d/%d)" % [path_name(path), str(nd.get("name", node_id)), int(res["rank"]), int(res["max_rank"])])
	return res


func reset_dao_talents(path: String) -> Dictionary:
	var refunded := DAO_TALENT.reset_path(dao_talents, path)
	if refunded <= 0:
		return {"ok": false, "reason": "当前流派尚未分配天赋点"}
	add_log("散印洗点：%s 返还 %d 点道痕悟道点" % [path_name(path), refunded])
	return {"ok": true, "refunded": refunded}


func dao_multiplier_for(path: String) -> Dictionary:
	var pmods := DAO_TALENT.aggregate_path_mods(dao_talents, path, defs.paths)
	var gmods := DAO_TALENT.aggregate_global_mods(dao_talents, defs.paths)
	var same_pct := float(pmods.get("same_mark_bonus_pct", 0.0))
	var conf_red := float(pmods.get("conflict_reduce", 0.0)) + float(gmods.get("global_conflict_reduce", 0.0))
	return DAO.compute_multiplier_from_marks(marks, insight, path, cult, diverse_path_count(), same_pct, conf_red)


func diverse_path_count() -> int:
	var seen := {}
	for w in weapons:
		seen[str(w.get("path", ""))] = true
	for iid in items.keys():
		if is_utility_gu(str(iid)):
			continue
		var p: String = str((defs.items_by_id.get(iid, {}) as Dictionary).get("path", ""))
		if defs.paths.get("names", {}).has(p):
			seen[p] = true
	for p in insight.keys():
		if int(insight[p]) > 0:
			seen[str(p)] = true
	seen.erase("")
	return seen.size()


func compute_stats(trait_temp_stats: Dictionary = {}, added_weapon_path := "") -> Dictionary:
	var out := {}
	for s in STAT_ORDER:
		out[s] = 0
	out["stat_max_hp"] = 15

	var cstats: Dictionary = char_def.get("stats", {})
	for k in cstats.keys():
		out[str(k)] = int(out.get(str(k), 0)) + int(round(float(cstats[k])))

	for iid in items.keys():
		if is_utility_gu(str(iid)):
			continue
		var cnt: int = int(items[iid])
		var istats: Dictionary = (defs.items_by_id.get(iid, {}) as Dictionary).get("stats", {})
		for k in istats.keys():
			out[str(k)] = int(out.get(str(k), 0)) + int(round(float(istats[k]))) * cnt

	for k in stats_bonus.keys():
		out[str(k)] = int(out.get(str(k), 0)) + int(stats_bonus[k])

	if not dao_talents.is_empty():
		var t_stats := DAO_TALENT.aggregate_stats(dao_talents, defs.paths)
		for tk in t_stats.keys():
			out[str(tk)] = int(out.get(str(tk), 0)) + int(t_stats[tk])

	var path_counts := {}
	for w in weapons:
		var wp: String = str(w.get("path", ""))
		path_counts[wp] = int(path_counts.get(wp, 0)) + 1
	if not added_weapon_path.is_empty():
		path_counts[added_weapon_path] = int(path_counts.get(added_weapon_path, 0)) + 1
	var syn: Dictionary = defs.paths.get("synergy", {})
	for p in path_counts.keys():
		var c: int = int(path_counts[p])
		if c >= 2 and syn.has(p):
			var mult: int = c / 2
			var sb: Dictionary = syn[p]
			for sk in sb.keys():
				if sk != "color":
					out[str(sk)] = int(out.get(str(sk), 0)) + int(sb[sk]) * mult

	if EXTREME.is_active_extreme(cult):
		var prof := EXTREME.get_profile(EXTREME.get_physique_key(cult))
		var sb: Dictionary = prof.get("stat_bonuses", {})
		for sk in sb.keys():
			out[str(sk)] = int(out.get(str(sk), 0)) + int(sb[sk])
		var pmod := EXTREME.get_pressure_modifiers(cult)
		out["stat_percent_damage"] = int(out["stat_percent_damage"]) + int(pmod.get("damage_bonus", 0))
		var hp_pen: float = float(pmod.get("hp_penalty_ratio", 0.0))
		if hp_pen > 0.0:
			out["stat_max_hp"] = maxi(1, int(round(float(out["stat_max_hp"]) * (1.0 - hp_pen))))

	var s_tier := SOUL.get_tier(float(soul.get("value", 10.0)))
	out["stat_max_hp"] = int(out["stat_max_hp"]) + int(s_tier.get("max_hp", 0))
	out["stat_percent_damage"] = int(out["stat_percent_damage"]) + int(s_tier.get("pct", 0))
	if SOUL.is_injured(soul):
		out["stat_percent_damage"] = int(out["stat_percent_damage"]) - 15

	for tk in trait_temp_stats.keys():
		out[str(tk)] = int(out.get(str(tk), 0)) + int(trait_temp_stats[tk])

	out["stat_luck"] = int(out["stat_luck"]) - cicada_uses * CICADA_LUCK_COST
	var max_hp := maxi(5, int(out["stat_max_hp"]))
	var move_spd := clampf(215.0 * (1.0 + float(out["stat_speed"]) / 100.0), 110.0, 440.0)
	out["max_hp"] = max_hp
	out["move_speed"] = move_spd
	out["hp_regeneration"] = int(out["stat_hp_regeneration"])
	out["lifesteal"] = int(out["stat_lifesteal"])
	out["percent_damage"] = int(out["stat_percent_damage"])
	out["melee_damage"] = int(out["stat_melee_damage"])
	out["ranged_damage"] = int(out["stat_ranged_damage"])
	out["elemental_damage"] = int(out["stat_elemental_damage"])
	out["attack_speed"] = clampi(int(out["stat_attack_speed"]), -60, 260)
	out["crit_chance"] = clampi(int(out["stat_crit_chance"]), 0, 95)
	out["engineering"] = int(out["stat_engineering"])
	out["range"] = clampi(int(out["stat_range"]), -120, 450)
	out["armor"] = int(out["stat_armor"])
	out["dodge"] = clampi(int(out["stat_dodge"]), 0, 65)
	out["speed"] = int(out["stat_speed"])
	out["luck"] = int(out["stat_luck"])
	out["harvesting"] = int(out["stat_harvesting"])
	return out


func effective_weapon_stats(slot: int, st: Dictionary) -> Dictionary:
	var w: Dictionary = weapons[slot]
	var gu_rank := get_weapon_gu_rank(w)
	var td := weapon_tier_data(w)
	var base_dmg: float = float(td.get("damage", 8))
	var scalings: Array = td.get("scaling", [])
	for pair in scalings:
		if pair is Array and pair.size() >= 2:
			var skey: String = str(pair[0])
			var coef: float = float(pair[1])
			base_dmg += float(st.get(skey, 0)) * coef

	var dmg_pct: float = 1.0 + float(st.get("percent_damage", 0)) / 100.0
	var dmg: float = maxf(1.0, base_dmg * maxf(0.25, dmg_pct))
	var rng_px: float = float(td.get("range", 240)) + float(st.get("range", 0)) * 0.55
	var crit_ch: float = float(td.get("crit_chance", 0.05)) + float(st.get("crit_chance", 0)) / 100.0

	if gu_rank == 5:
		dmg *= 1.30
		crit_ch += 0.06
		rng_px *= 1.12

	var qbonus := REFINE.quality_bonus_stats(str(w.get("quality", "normal")))
	dmg *= float(qbonus["dmg_mult"])
	var cd_frames := _weapon_cooldown_frames(gu_rank, td, qbonus)
	crit_ch += float(qbonus["crit_add"])
	rng_px *= float(qbonus["range_mult"])

	var wdef: Dictionary = defs.weapons_by_id.get(str(w.get("id", "")), {})
	var path: String = str(w.get("path", wdef.get("path", "moon")))
	if wdef.get("kind", "") == "melee":
		rng_px += 9.0
	var pmods := DAO_TALENT.aggregate_path_mods(dao_talents, path, defs.paths)
	var dao_mult := dao_multiplier_for(path)
	dmg *= float(dao_mult["multiplier"])
	dmg *= (1.0 + float(pmods.get("path_dmg_pct", 0.0)))
	crit_ch += float(pmods.get("path_crit_add", 0.0))
	rng_px += float(pmods.get("path_range_add", 0.0))

	var prof_info := CULT_V2.get_proficiency_info(cult, path)
	crit_ch += float(prof_info.get("crit", 0.0))

	var p_rank: int = clampi(int(cult.get("zhuanshu", 1)), 1, 5)
	if p_rank > gu_rank:
		var per_rank := 0.09 if (cult.get("perks", []) as Array).has("yazhi") else 0.05
		dmg *= (1.0 + float(p_rank - gu_rank) * per_rank)

	dmg *= CULT_V2.combat_essence_power(cult)
	if CULT_V2.combat_essence_ratio(cult) >= CULT_V2.ESSENCE_RICH_RATIO and (cult.get("perks", []) as Array).has("houji"):
		dmg *= 1.12

	if str(cult.get("essence_policy", "balanced")) == "primary_gu" and slot == int(cult.get("primary_weapon_slot", 0)):
		dmg *= 1.12

	var tkey := "slot_%d" % slot
	if int((refinement.get("injured_weapons", {}) as Dictionary).get(tkey, 0)) > 0:
		dmg *= 0.85

	return {
		"damage": maxf(1.0, dmg),
		"cooldown": _effective_weapon_cooldown(cd_frames, st, pmods, 24.0 if bool(wdef.get("utility", false)) else 3.2),
		"cooldown_frames": cd_frames,
		"range": clampf(rng_px, 68.0, 760.0),
		"crit_chance": clampf(crit_ch, 0.0, 0.95),
		"crit_damage": float(td.get("crit_damage", 1.5)) + float(pmods.get("path_crit_dmg", 0.0)),
		"piercing": int(td.get("piercing", 0)) + (1 if int(insight.get("space", 0)) >= 25 else 0) + int(pmods.get("path_pierce_add", 0)),
		"bounce": int(td.get("bounce", 0)),
		"nb_projectiles": int(td.get("nb_projectiles", 1)) + int(pmods.get("path_proj_add", 0)),
		"spread": float(td.get("spread", 0.15)),
		"projectile_speed": float(td.get("projectile_speed", 1100.0)),
		"knockback": float(td.get("knockback", 3.0)),
		"lifesteal": float(td.get("lifesteal", 0.0)),
		"essence_save_pct": float(pmods.get("essence_save_pct", 0.0))
	}


func _weapon_cooldown_frames(rank: int, tier: Dictionary, quality: Dictionary) -> float:
	var rank_factor := 0.92 if rank == 5 else 1.0
	return float(tier.get("cooldown", 45)) * rank_factor * float(quality["cd_mult"])


func _effective_weapon_cooldown(frames: float, stats: Dictionary, path_mods: Dictionary, limit := 3.2) -> float:
	var speed := 1.0 + float(stats.get("attack_speed", 0)) / 100.0 + float(path_mods.get("path_aspd_pct", 0.0))
	if float(cult.get("stone_haste_timer", 0.0)) > 0.0:
		speed += 0.25
	if float(cult.get("depleted_timer", 0.0)) > 0.0:
		speed *= 0.45
	return clampf((frames / 60.0) / maxf(0.35, speed), 0.14, limit)


func weapon_essence_cost(slot: int, stats: Dictionary) -> float:
	return _weapon_essence_cost(weapons[slot], float(stats["cooldown_frames"]),
		float(stats["essence_save_pct"]), cult)


func _weapon_essence_cost(weapon: Dictionary, frames: float, path_discount: float, cultivation: Dictionary) -> float:
	var definition: Dictionary = defs.weapons_by_id.get(str(weapon.get("id", "")), {})
	var cost_weight := float(definition.get("essence_weight", 1.0))
	if bool(definition.get("utility", false)):
		frames = 1.0
		cost_weight = float(definition["cost"]) / 30.0
	if can_use_lotus_bridge(weapon):
		cost_weight *= 1.5
	if int(cultivation.get("gu_feed_due", 0)) > 0:
		cost_weight *= 1.25
	var base := CULT_V2.compute_weapon_essence_cost(cultivation, get_weapon_gu_rank(weapon),
		frames, str(weapon.get("path", definition.get("path", "moon"))), cost_weight)
	return base * (1.0 - clampf(path_discount, 0.0, 0.50))


func refresh_killer_moves() -> void:
	var w_counts := {}
	for w in weapons:
		var wid := str(w["id"])
		w_counts[wid] = int(w_counts.get(wid, 0)) + 1

	var newly_unlocked: Array[String] = []
	var old_ids := {}
	for km in killer_moves:
		old_ids[str(km["id"])] = true

	killer_moves.clear()
	for km in defs.killer_moves:
		if _matches_requirements(km.get("required_gu", []), w_counts):
			killer_moves.append(km)
		elif _matches_alt_requirements(km.get("alternate_required_gu", []), w_counts):
			killer_moves.append(km)
		else:
			continue
		var kid: String = str(km["id"])
		if not km_cooldowns.has(kid):
			km_cooldowns[kid] = 0.0
		if not old_ids.has(kid):
			newly_unlocked.append(str(km["name"]))
	if not newly_unlocked.is_empty():
		add_log("领悟杀招：%s！" % "、".join(newly_unlocked))


func _matches_requirements(req_list: Array, w_counts: Dictionary) -> bool:
	if req_list.is_empty():
		return false
	for req in req_list:
		var gid: String = str(req.get("gu_id", ""))
		var cnt: int = int(req.get("count", 1))
		var gtype: String = str(req.get("type", ""))
		var owned := 0
		if gtype == "weapon" or defs.weapons_by_id.has(gid):
			owned = int(w_counts.get(gid, 0))
		else:
			owned = int(items.get(gid, 0))
		if owned < cnt:
			return false
	return true


func can_activate_killer_move(km: Dictionary) -> bool:
	var usable := {}
	for slot in range(weapons.size()):
		if can_activate_weapon(slot):
			var id := str(weapons[slot]["id"])
			usable[id] = int(usable.get(id, 0)) + 1
	return _matches_requirements(km.get("required_gu", []), usable) \
		or _matches_alt_requirements(km.get("alternate_required_gu", []), usable)


func _matches_alt_requirements(alt_groups: Array, w_counts: Dictionary) -> bool:
	if alt_groups.is_empty():
		return false
	for grp in alt_groups:
		if grp is Array and _matches_requirements(grp, w_counts):
			return true
	return false


func is_weapon_natal(slot: int) -> bool:
	if slot < 0 or slot >= weapons.size():
		return false
	var nat: Dictionary = refinement.get("natal_gu", {})
	return str(nat.get("type", "")) == "weapon" and int(nat.get("slot", -1)) == slot


func natal_gu_profile() -> Dictionary:
	var nat: Dictionary = refinement.get("natal_gu", {})
	if str(nat.get("id", "")) == "cicada":
		return {
			"name": "春秋蝉",
			"detail": "六转宙道 · 余 %d 次回溯 · 每次气运 -%d" % [maxi(0, 2 - cicada_uses), CICADA_LUCK_COST],
		}
	var slot := int(nat.get("slot", -1))
	if is_weapon_natal(slot):
		var weapon: Dictionary = weapons[slot]
		var name := str((defs.weapons_by_id.get(str(weapon["id"]), {}) as Dictionary).get("name", "主战蛊"))
		var rank := get_weapon_gu_rank(weapon)
		return {
			"name": name.split("（")[0],
			"detail": "%d 转 · 本命已定" % rank,
		}
	return {"name": "尚未定蛊", "detail": "可在商铺立定一只本命蛊"}


func natal_binding_block_reason(slot: int) -> String:
	if slot < 0 or slot >= weapons.size():
		return "无效武器槽位"
	var nat: Dictionary = refinement.get("natal_gu", {})
	if bool(nat.get("locked", false)) or str(nat.get("id", "")) == "cicada":
		return "春秋蝉已锁定"
	if str(nat.get("id", "")) != "":
		return "本命蛊已绑定"
	return ""


func bind_natal_weapon(slot: int) -> Dictionary:
	var reason := natal_binding_block_reason(slot)
	if not reason.is_empty():
		return {"ok": false, "reason": reason}
	refinement["natal_gu"] = {"type": "weapon", "id": str(weapons[slot]["id"]), "slot": slot, "locked": false}
	add_log("绑定本命蛊：%s" % str((defs.weapons_by_id.get(str(weapons[slot]["id"]), {}) as Dictionary).get("name", "")))
	return {"ok": true}


func _inherit_natal_on_upgrade(slot: int, _old_id: String, new_id: String) -> void:
	var nat: Dictionary = refinement.get("natal_gu", {})
	if str(nat.get("type", "")) == "weapon" and int(nat.get("slot", -1)) == slot:
		nat["id"] = new_id


func nurture_weapon(slot: int) -> Dictionary:
	if slot < 0 or slot >= weapons.size():
		return {"ok": false, "reason": "无效槽位"}
	if not REFINE.has_materials(refinement, {"mortal": 1}):
		return {"ok": false, "reason": "需要 1 凡材"}
	var tkey := "slot_%d" % slot
	var inj: Dictionary = refinement.get("injured_weapons", {})
	if int(inj.get(tkey, 0)) > 0:
		REFINE.spend_materials(refinement, {"mortal": 1})
		inj.erase(tkey)
		add_log("温养愈合：%s 轻伤痊愈" % str((defs.weapons_by_id[weapons[slot]["id"]] as Dictionary).get("name", "")))
		return {"ok": true, "mode": "heal"}
	var nur: Dictionary = refinement.get("nurtured_weapons", {})
	if bool(nur.get(tkey, false)):
		return {"ok": false, "reason": "已完成护持"}
	REFINE.spend_materials(refinement, {"mortal": 1})
	nur[tkey] = true
	return {"ok": true, "mode": "nurture"}


func dismantle_weapon(slot: int) -> Dictionary:
	if weapons.size() <= 1 or slot < 0 or slot >= weapons.size():
		return {"ok": false, "reason": "至少保留 1 只武器蛊"}
	if is_weapon_natal(slot):
		return {"ok": false, "reason": "本命蛊受保护不可拆解"}
	var w: Dictionary = weapons[slot]
	var r := get_weapon_gu_rank(w)
	var p: String = str(w.get("path", ""))
	var yields := REFINE.get_dismantle_yield(r, int(insight.get("refinement", 0)))
	REFINE.add_materials(refinement, yields)
	if p != "":
		REFINE.add_dao_material(refinement, p, 1)
	weapons.remove_at(slot)
	_shift_slot_maps_after_remove(slot)
	refresh_killer_moves()
	add_log("拆解 %s：获精材与%s道痕精材 +1" % [str((defs.weapons_by_id[w["id"]] as Dictionary).get("name", "")), path_name(p)])
	return {"ok": true, "materials": yields, "dao_path": p}


func _shift_slot_maps_after_remove(removed_slot: int) -> void:
	var nat: Dictionary = refinement.get("natal_gu", {})
	if str(nat.get("type", "")) == "weapon":
		var ns: int = int(nat.get("slot", -1))
		if ns > removed_slot:
			nat["slot"] = ns - 1
		elif ns == removed_slot:
			nat.clear()
	for map_key in ["injured_weapons", "nurtured_weapons"]:
		var states: Dictionary = refinement.get(map_key, {})
		for slot in range(removed_slot, weapons.size()):
			var slot_key := "slot_%d" % slot
			var next_key := "slot_%d" % (slot + 1)
			if states.has(next_key):
				states[slot_key] = states[next_key]
			else:
				states.erase(slot_key)
		states.erase("slot_%d" % weapons.size())


func preview_recipe_check(recipe: Dictionary, options: Dictionary) -> Dictionary:
	var cat: String = str(recipe.get("category", ""))
	var style: String = str(options.get("style", "human"))
	var resume_id: String = str(options.get("resume_embryo_id", ""))
	var use_dao: bool = bool(options.get("use_dao_material", false))
	var use_sub: bool = bool(options.get("use_substitute", false))
	var slot: int = int(options.get("weapon_slot", -1))
	var req_gold: int = 0 if resume_id != "" else (int(recipe.get("gold", 0)) + (REFINE.HUMAN_EXTRA_GOLD if style == "human" and ["weapon_upgrade", "canon_fusion", "liquor"].has(cat) else 0))
	var req_mats: Dictionary = {} if resume_id != "" else recipe.get("materials", {}).duplicate()

	if gold < req_gold:
		return {"ok": false, "reason": "需 %d 元石" % req_gold, "gold": req_gold}
	if not use_sub and not REFINE.has_materials(refinement, req_mats):
		return {"ok": false, "reason": "炼蛊精材不足", "gold": req_gold}
	if use_sub and REFINE.total_dao_materials(refinement) <= 0:
		return {"ok": false, "reason": "无可用道痕精材替代", "gold": req_gold}
	if use_dao:
		var dp: String = str(options.get("path", recipe.get("path", "")))
		if REFINE.dao_material_count(refinement, dp) <= 0 and REFINE.total_dao_materials(refinement) <= 0:
			return {"ok": false, "reason": "无对应道痕精材助炼", "gold": req_gold}

	match cat:
		"weapon_upgrade":
			var from_r: int = int(recipe.get("from_rank", 1))
			if slot < 0 or slot >= weapons.size():
				return {"ok": false, "reason": "请选择装备中的武器蛊", "gold": req_gold}
			if get_weapon_gu_rank(weapons[slot]) != from_r:
				return {"ok": false, "reason": "该武器不是 %d 转" % from_r, "gold": req_gold}
			if style == "hairy" and not is_weapon_natal(slot) and weapons.size() <= 1:
				return {"ok": false, "reason": "毛民流仅余1把非本命蛊有毁损风险", "gold": req_gold}
		"relic":
			if int(cult.get("jieduan", 1)) >= 4 or int(cult.get("zhuanshu", 1)) != int(recipe.get("rank", 1)):
				return {"ok": false, "reason": "需在 %d 转初~高阶使用" % int(recipe.get("rank", 1)), "gold": req_gold}
		"aptitude":
			if EXTREME.is_active_extreme(cult) or int(refinement.get("aptitude_uses", 0)) >= REFINE.MAX_APTITUDE_USES or float(cult.get("zuida_zhenyuan", 0.0)) >= REFINE.MAX_APTITUDE_ZHUANYUAN:
				return {"ok": false, "reason": "十绝体或资质已达上限(990/4次)", "gold": req_gold}
		"canon_fusion":
			var need_w: String = str(recipe.get("input_weapon", ""))
			var need_i: String = str(recipe.get("input_item", ""))
			var required_i: String = str(recipe.get("required_item", ""))
			var need_c: int = int(recipe.get("input_count", 0))
			var alt_i: String = str(recipe.get("input_reward", ""))
			if need_w != "":
				var found := -1
				for i in range(weapons.size()):
					if str(weapons[i]["id"]) == need_w:
						found = i
						break
				if found < 0:
					return {"ok": false, "reason": "缺少武器蛊：%s" % str((defs.weapons_by_id.get(need_w, {}) as Dictionary).get("name", need_w)), "gold": req_gold}
			if not required_i.is_empty() and fusion_material_count(required_i) < 1:
				return {"ok": false, "reason": "缺少辅蛊：%s" % str((defs.items_by_id.get(required_i, {}) as Dictionary).get("name", required_i)), "gold": req_gold}
			if need_i != "" and need_c > 0:
				var ok_item := fusion_material_count(need_i) >= need_c or (alt_i != "" and fusion_material_count(alt_i) >= 1)
				if not ok_item:
					return {"ok": false, "reason": "缺少辅蛊：%s×%d" % [str((defs.items_by_id.get(need_i, {}) as Dictionary).get("name", need_i)), need_c], "gold": req_gold}
				if weapons.size() >= MAX_WEAPONS and is_utility_gu(str(recipe.get("out_id", ""))) and not bool(recipe.get("out_weapon", false)) and need_w.is_empty():
					var use_alt := fusion_material_count(need_i) < need_c
					var material := alt_i if use_alt else need_i
					var count := 1 if use_alt else need_c
					if int(items.get(material, 0)) >= count and (required_i.is_empty() or int(items.get(required_i, 0)) > 0):
						return {"ok": false, "reason": "请先腾出蛊槽，合炼成品将直接装入", "gold": req_gold}
		"liquor":
			var f_rank: int = int(recipe.get("from_rank", 0))
			var w_cnt: int = int(recipe.get("worm_count", 0))
			if f_rank > 0 and int(items.get(CULT_V2.LIQUOR_ITEM_IDS[f_rank - 1], 0)) < w_cnt:
				return {"ok": false, "reason": "缺少 %d 只 %d 转酒虫" % [w_cnt, f_rank], "gold": req_gold}
			for r_id in recipe.get("reagents", []):
				if int(items.get(str(r_id), 0)) < 1:
					return {"ok": false, "reason": "缺少酒材：%s" % str((defs.items_by_id.get(str(r_id), {}) as Dictionary).get("name", str(r_id))), "gold": req_gold}

	return {"ok": true, "gold": req_gold, "materials": req_mats}


func begin_orbit_refinement(recipe: Dictionary, options: Dictionary) -> Dictionary:
	var chk := preview_recipe_check(recipe, options)
	if not bool(chk["ok"]):
		return chk
	var st := compute_stats()
	var session_options := options.duplicate()
	session_options["is_natal"] = str(recipe.get("category", "")) == "weapon_upgrade" \
		and is_weapon_natal(int(options.get("weapon_slot", -1)))
	var sess := REFINE.start_orbit_session(recipe, session_options, cult, insight, int(st.get("luck", 0)))
	if not bool(sess.get("ok", false)):
		return sess
	gold -= int(chk["gold"])
	var resume_id: String = str(options.get("resume_embryo_id", ""))
	if resume_id == "":
		if bool(options.get("use_substitute", false)):
			REFINE.spend_any_dao_material(refinement, str(sess.get("path", "")))
		else:
			REFINE.spend_materials(refinement, chk["materials"])
	if bool(options.get("use_dao_material", false)):
		REFINE.spend_any_dao_material(refinement, str(sess.get("path", "")))
	if resume_id != "":
		var embs: Array = refinement.get("embryos", [])
		for ei in range(embs.size()):
			if str(embs[ei].get("id", "")) == resume_id:
				embs.remove_at(ei)
				break
	sess["weapon_slot"] = int(options.get("weapon_slot", -1))
	return sess


func finish_orbit_refinement(sess: Dictionary, forced_roll: float = -1.0) -> Dictionary:
	var outcome := REFINE.finalize_orbit(sess, cult, forced_roll)
	var recipe: Dictionary = sess.get("recipe", {})
	var cat: String = str(recipe.get("category", ""))
	var slot: int = int(sess.get("weapon_slot", -1))
	var status: String = str(outcome.get("status", "exploded"))

	if ref_marks_wave < 6:
		var m_amt := mini(2 if status == "success" else 1, 6 - ref_marks_wave)
		ref_marks_wave += add_insight("refinement", m_amt, "炼道感悟")
	if status == "success":
		CULT_V2.add_proficiency(cult, "refinement", float(recipe.get("prof_win", 18.0)) * 0.4, false)
		var qgrade: String = str(outcome.get("grade", "normal"))
		match cat:
			"weapon_upgrade":
				if slot >= 0 and slot < weapons.size():
					var from_r: int = int(recipe.get("from_rank", 1))
					if from_r == 4:
						weapons[slot]["rank5"] = true
					else:
						weapons[slot]["tier"] = mini(3, int(weapons[slot]["tier"]) + 1)
					weapons[slot]["quality"] = qgrade
					_record_owned_rank(str(weapons[slot]["id"]), get_weapon_gu_rank(weapons[slot]))
					refinement["injured_weapons"].erase("slot_%d" % slot)
					if int(insight.get("refinement", 0)) >= 50:
						gold += 15
			"relic":
				CULT_V2.apply_relic_gu(cult, int(cult.get("zhuanshu", 1)))
			"aptitude":
				refinement["aptitude_uses"] = int(refinement.get("aptitude_uses", 0)) + 1
				var cap_gain := 40.0 if str(recipe.get("kind", "")) == "essence" else 120.0
				cult["zuida_zhenyuan"] = minf(REFINE.MAX_APTITUDE_ZHUANYUAN, float(cult["zuida_zhenyuan"]) + cap_gain)
				cult["zhenyuan"] = minf(float(cult["zuida_zhenyuan"]), float(cult["zhenyuan"]) + cap_gain)
				CULT_V2.refresh_aptitude_grade(cult)
				if int(recipe.get("blood_marks", 0)) > 0:
					add_marks("blood", int(recipe["blood_marks"]), "血颅术")
			"canon_fusion":
				var in_w: String = str(recipe.get("input_weapon", ""))
				var in_i: String = str(recipe.get("input_item", ""))
				var in_c: int = int(recipe.get("input_count", 0))
				var alt_i: String = str(recipe.get("input_reward", ""))
				var required_i: String = str(recipe.get("required_item", ""))
				if in_i != "" and in_c > 0:
					if alt_i != "" and fusion_material_count(alt_i) >= 1 and fusion_material_count(in_i) < in_c:
						_consume_fusion_material(alt_i, 1)
					else:
						_consume_fusion_material(in_i, in_c)
				if not required_i.is_empty():
					_consume_fusion_material(required_i, 1)
				if bool(recipe.get("out_weapon", false)):
					var out_w: String = str(recipe.get("out_id", ""))
					var wslot := -1
					for i in range(weapons.size()):
						if str(weapons[i]["id"]) == in_w:
							wslot = i
							break
					if wslot >= 0:
						replace_weapon_in_slot(wslot, out_w, maxi(1, int(recipe.get("rank", 2)) - 1), qgrade)
					else:
						add_weapon(out_w, maxi(1, int(recipe.get("rank", 2)) - 1), qgrade)
				else:
					if in_w != "":
						for i in range(weapons.size()):
							if str(weapons[i]["id"]) == in_w and weapons.size() > 1:
								weapons.remove_at(i)
								_shift_slot_maps_after_remove(i)
								break
					var output := str(recipe.get("out_id", ""))
					if is_utility_gu(output) and weapons.size() < MAX_WEAPONS:
						add_weapon(output, maxi(0, int(recipe.get("rank", 1)) - 1), qgrade)
					else:
						add_item(output, 1)
			"liquor":
				var fr: int = int(recipe.get("from_rank", 0))
				var wc: int = int(recipe.get("worm_count", 0))
				if fr > 0 and wc > 0:
					remove_item(CULT_V2.LIQUOR_ITEM_IDS[fr - 1], wc)
				for r_id in recipe.get("reagents", []):
					remove_item(str(r_id), 1)
				add_item(str(recipe.get("out_id", "")), 1)
		add_log("炼成 %s（%s）" % [str(recipe.get("name", "奇蛊")), str(REFINE.QUALITY_LABELS.get(qgrade, "凡品"))])
	else:
		SOUL.add_injury(soul, float(outcome.get("soul_injury", 12.0)))
		if cat == "weapon_upgrade" and slot >= 0 and slot < weapons.size():
			if bool(outcome.get("destroy_main_gu", false)) and not is_weapon_natal(slot) and weapons.size() > 1:
				add_log("毛民流爆炉：主蛊 %s 损毁！" % str((defs.weapons_by_id[weapons[slot]["id"]] as Dictionary).get("name", "")))
				weapons.remove_at(slot)
				_shift_slot_maps_after_remove(slot)
			elif bool(outcome.get("injure_main_gu", false)):
				refinement["injured_weapons"]["slot_%d" % slot] = 1
				add_log("炼蛊反噬：主蛊轻伤1波")
	refresh_killer_moves()
	return outcome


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
	var p0 := maxf(0.0, 1.0 - sum_hi * high_tier_rate)
	return [p0, p1 * high_tier_rate, p2 * high_tier_rate, p3 * high_tier_rate]


func _roll_shop_tier(player_rank: int, luck: int) -> int:
	var chances := shop_tier_chances(player_rank, luck, difficulty_id)
	var r := rng.randf()
	var acc := 0.0
	for t in [3, 2, 1]:
		acc += chances[t]
		if r < acc:
			return t
	return 0


func roll_shop(is_reroll: bool = false) -> void:
	var st := compute_stats()
	var luck: int = int(st.get("luck", 0))
	var luck_factor: float = float(luck) * 0.004
	var player_rank: int = clampi(int(cult.get("zhuanshu", 1)), 1, 5)
	var main_p: String = str(cult.get("main_path", ""))
	var locked: bool = bool(cult.get("main_path_locked", false))
	var w_rep_rate := 0.45 if locked else 0.32
	var i_rep_rate := 0.32 if locked else 0.22

	var new_offers: Array = []
	var new_locked: Array = []
	for slot in range(SHOP_SLOTS):
		var previous: Dictionary = shop_offers[slot] if slot < shop_offers.size() and shop_offers[slot] is Dictionary else {}
		if slot < shop_locked.size() and bool(shop_locked[slot]) and not previous.is_empty() and not bool(previous.get("bought", false)):
			new_offers.append(previous.duplicate(true))
			new_locked.append(true)
			continue
		new_locked.append(false)
		var early_stock := not is_reroll and wave <= 3 and slot < 2
		var is_weapon := early_stock or rng.randf() < (0.48 if weapons.size() < MAX_WEAPONS else 0.31)
		if is_weapon:
			new_offers.append(_pick_shop_weapon(player_rank, luck, main_p, w_rep_rate, early_stock))
		else:
			var it_offer := _pick_shop_item(player_rank, luck, luck_factor, main_p, i_rep_rate)
			if it_offer.is_empty():
				it_offer = _pick_shop_weapon(player_rank, luck, main_p, w_rep_rate)
			new_offers.append(it_offer)
	shop_offers = new_offers
	shop_locked = new_locked


func _pick_shop_weapon(player_rank: int, luck: int, main_p: String, replace_rate: float, attack_only := false) -> Dictionary:
	var attack_pool: Array[Dictionary] = []
	var utility_pool: Array[Dictionary] = []
	for w in defs.weapons:
		var lootable := bool(w.get("can_loot", true)) or (str(w["id"]) == "item_ri_hidden_stone_gu" and bool(unlocked_specials.get("hidden_stone", false)))
		if lootable:
			if bool(w.get("utility", false)):
				utility_pool.append(w)
			else:
				attack_pool.append(w)
	var eligible := utility_pool if not attack_only and not utility_pool.is_empty() and rng.randf() < 0.33 else attack_pool
	if eligible.is_empty():
		return {}
	var chosen: Dictionary = eligible[rng.randi_range(0, eligible.size() - 1)]
	if main_p != "" and str(chosen.get("path", "")) != main_p and rng.randf() < replace_rate:
		var same_p: Array[Dictionary] = []
		for w in eligible:
			if str(w.get("path", "")) == main_p:
				same_p.append(w)
		if not same_p.is_empty():
			chosen = same_p[rng.randi_range(0, same_p.size() - 1)]
	var max_tier := shop_max_tier_for_rank(player_rank)
	var tier := _roll_shop_tier(player_rank, luck)
	if weapons.size() == MAX_WEAPONS and rng.randf() < 0.30:
		var upgrade_options: Array[Dictionary] = []
		for owned in weapons:
			if attack_only and is_utility_gu(str(owned["id"])):
				continue
			if int(owned["tier"]) < 3 and int(owned["tier"]) < player_rank and bool((defs.weapons_by_id[owned["id"]] as Dictionary).get("can_loot", true)):
				upgrade_options.append(owned)
		if not upgrade_options.is_empty():
			var owned: Dictionary = upgrade_options[rng.randi_range(0, upgrade_options.size() - 1)]
			var matched_tier := mini(int(owned["tier"]), max_tier)
			var high_tier_rate := float(DIFFICULTY.profile(difficulty_id)["shop_high_tier"])
			if matched_tier <= tier or high_tier_rate >= 1.0 or rng.randf() < high_tier_rate:
				chosen = defs.weapons_by_id[owned["id"]]
				tier = matched_tier
	var tiers: Array = chosen["tiers"]
	tier = maxi(tier, int(chosen.get("minimum_tier", 0)))
	var td: Dictionary = tiers[clampi(tier, 0, tiers.size() - 1)]
	var price := maxi(10, int(round(float(td.get("value", 20)) * (1.0 + 0.04 * float(wave)))))
	return {
		"kind": "weapon",
		"id": str(chosen["id"]),
		"tier": tier,
		"price": price,
		"bought": false,
		"name": str(chosen["name"]),
		"path": str(chosen["path"]),
		"icon": str(chosen["icon"]),
		"desc": str(chosen["description"])
	}


func _pick_shop_item(player_rank: int, luck: int, luck_factor: float, main_p: String, replace_rate: float) -> Dictionary:
	var max_tier := shop_max_tier_for_rank(player_rank)
	var eligible: Array[Dictionary] = []
	for it in defs.items:
		var ok_loot := bool(it.get("can_loot", true))
		var iid := str(it["id"])
		if not ok_loot:
			continue
		if int(it.get("tier", 0)) > max_tier:
			continue
		var max_nb: int = int(it.get("max_nb", -1))
		if max_nb > 0 and int(items.get(iid, 0)) >= max_nb:
			continue
		eligible.append(it)
	if eligible.is_empty():
		return {}
	var target_tier := mini(_roll_shop_tier(player_rank, luck), max_tier)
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
	var chosen: Dictionary = tier_pool[rng.randi_range(0, tier_pool.size() - 1)]
	if main_p != "" and str(chosen.get("path", "")) != main_p and rng.randf() < replace_rate:
		var same_p: Array[Dictionary] = []
		for it in tier_pool:
			if str(it.get("path", "")) == main_p:
				same_p.append(it)
		if not same_p.is_empty():
			chosen = same_p[rng.randi_range(0, same_p.size() - 1)]
	var price := maxi(8, int(round(float(chosen.get("value", 20)) * (1.0 + 0.04 * float(wave)) * (1.0 + luck_factor * 0.05))))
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


func shang_market_offers() -> Array:
	if arena_id != "shang_arena" or wave < 6:
		return []
	var out: Array = []
	for iid in ["item_ri_self_reliance_gu", "item_ri_bitter_strength_gu", "item_ri_wind_qi_gu"]:
		if not defs.items_by_id.has(iid):
			continue
		var it: Dictionary = defs.items_by_id[iid]
		var w_req: int = int(it.get("shang_wave", 8))
		var owned := int(items.get(iid, 0))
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


func buy_shang_offer(iid: String) -> Dictionary:
	for off in shang_market_offers():
		if str(off["id"]) == iid:
			if not bool(off["unlocked"]):
				return {"ok": false, "reason": "需第 %d 波开启" % int(off["wave_req"])}
			if bool(off["owned"]):
				return {"ok": false, "reason": "已持有上限"}
			var p: int = int(off["price"])
			if gold < p:
				return {"ok": false, "reason": "元石不足"}
			gold -= p
			add_item(iid)
			add_log("商家坊市购入：%s" % str(off["name"]))
			return {"ok": true}
	return {"ok": false, "reason": "无效商品"}


func reroll_cost() -> int:
	return 0 if free_rerolls > 0 else (3 + reroll_count * 2 + int(wave / 3))


func reroll_shop() -> bool:
	var c := reroll_cost()
	if gold < c:
		return false
	if free_rerolls > 0:
		free_rerolls -= 1
	else:
		gold -= c
		reroll_count += 1
	roll_shop(true)
	return true


func shop_offer_status(off: Dictionary) -> Dictionary:
	if off.is_empty() or bool(off.get("bought", false)):
		return {"ok": false, "mode": "sold", "reason": "已售罄"}
	var id := str(off.get("id", ""))
	var result := {"ok": true, "mode": "item", "reason": ""}
	if off.get("kind") == "weapon":
		if not defs.weapons_by_id.has(id):
			return {"ok": false, "mode": "unavailable", "reason": "货品不可用"}
		var tier := int(off["tier"])
		var target := weapons.size()
		if target >= MAX_WEAPONS:
			target = -1
			if tier < 3:
				for i in range(weapons.size()):
					if weapons[i]["id"] == id and int(weapons[i]["tier"]) == tier:
						target = i
						break
		if target < 0:
			return {"ok": false, "mode": "full", "reason": "武器栏已满且无同阶可合一"}
		result["weapon_slot"] = target
		result["mode"] = "equipped" if target == weapons.size() else "combined"
	else:
		var item: Dictionary = defs.items_by_id.get(id, {})
		if item.is_empty():
			return {"ok": false, "mode": "unavailable", "reason": "货品不可用"}
		var limit := int(item.get("max_nb", -1))
		if limit > 0 and int(items.get(id, 0)) >= limit:
			return {"ok": false, "mode": "capped", "reason": "已达持有上限"}
	if gold < int(off.get("price", 0)):
		result["ok"] = false
		result["reason"] = "元石不足"
	return result


func shop_weapon_timing(off: Dictionary, status: Dictionary, stats: Dictionary) -> Dictionary:
	var mode: String = status["mode"]
	if mode not in ["equipped", "combined", "full"]:
		return {}
	var slot: int = int(status.get("weapon_slot", -1))
	var weapon := _new_weapon_entry(off["id"], off["tier"])
	var cultivation := cult
	if mode == "combined":
		weapon = weapons[slot].duplicate()
		weapon["tier"] = int(weapon["tier"]) + 1
	elif mode == "equipped":
		# Equipping a weapon can complete a path synergy or a proficiency stage.
		var path: String = weapon["path"]
		stats = compute_stats({}, path)
		cultivation = cult.duplicate()
		cultivation["proficiency"] = (cult.get("proficiency", {}) as Dictionary).duplicate()
		CULT_V2.add_proficiency(cultivation, path, 8.0, true)
	var mods := DAO_TALENT.aggregate_path_mods(dao_talents, str(weapon["path"]), defs.paths)
	var rank := get_weapon_gu_rank(weapon)
	var frames := _weapon_cooldown_frames(rank, weapon_tier_data(weapon),
		REFINE.quality_bonus_stats(str(weapon["quality"])))
	return {
		"essence": _weapon_essence_cost(weapon, frames, float(mods.get("essence_save_pct", 0.0)), cultivation),
		"cooldown": _effective_weapon_cooldown(frames, stats, mods, 24.0 if is_utility_gu(str(weapon["id"])) else 3.2),
	}


func buy_offer(slot: int) -> Dictionary:
	if slot < 0 or slot >= shop_offers.size():
		return {"ok": false, "reason": "无效槽位"}
	var off: Dictionary = shop_offers[slot]
	var status := shop_offer_status(off)
	if not bool(status["ok"]):
		return status
	var price: int = int(off.get("price", 0))
	var id: String = off["id"]
	match str(status["mode"]):
		"equipped":
			if not add_weapon(id, int(off["tier"])):
				return {"ok": false, "reason": "无法装配此蛊"}
		"combined":
			var target: int = status["weapon_slot"]
			weapons[target]["tier"] = int(off["tier"]) + 1
			_record_owned_rank(id, int(off["tier"]) + 2)
			if int(insight.get("refinement", 0)) >= 50:
				gold += 15
			refresh_killer_moves()
		"item":
			if not add_item(id):
				return {"ok": false, "reason": "已达持有上限"}
	gold -= price
	off["bought"] = true
	shop_locked[slot] = false
	return {"ok": true, "mode": status["mode"]}


func sell_weapon(slot: int) -> Dictionary:
	if weapons.size() <= 1 or slot < 0 or slot >= weapons.size():
		return {"ok": false, "reason": "至少保留 1 只武器蛊"}
	if is_weapon_natal(slot):
		return {"ok": false, "reason": "本命蛊不可售出"}
	var w: Dictionary = weapons[slot]
	var td := weapon_tier_data(w)
	var refund := maxi(5, int(round(float(td.get("value", 15)) * 0.60)))
	gold += refund
	weapons.remove_at(slot)
	_shift_slot_maps_after_remove(slot)
	refresh_killer_moves()
	return {"ok": true, "gold": refund}


func combine_weapon_slot(slot: int) -> Dictionary:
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
		if is_weapon_natal(other_slot):
			upgraded_slot = other_slot
			consumed_slot = slot
		weapons[upgraded_slot]["tier"] = tier + 1
		_record_owned_rank(str(w["id"]), tier + 2)
		weapons.remove_at(consumed_slot)
		_shift_slot_maps_after_remove(consumed_slot)
		if consumed_slot < upgraded_slot:
			upgraded_slot -= 1
		if int(insight.get("refinement", 0)) >= 50:
			gold += 15
		refresh_killer_moves()
		return {"ok": true, "new_tier": tier + 1, "weapon_slot": upgraded_slot}
	return {"ok": false, "reason": "缺少另一只同种同转武器"}


func format_stat_value(stat_key: String, value: int, signed := false) -> String:
	var number := "%+d" % value if signed and value != 0 else str(value)
	return number + ("%" if stat_key in PERCENT_STATS else "")


func stat_gain_text(stat_key: String, amount: int) -> String:
	return "%s %s" % [str(STAT_NAMES.get(stat_key, stat_key)), format_stat_value(stat_key, amount, true)]


func roll_levelup_choices() -> void:
	levelup_choices.clear()
	var pool := UPGRADE_POOL.duplicate()
	var tier := 0
	var r := rng.randf() + float(compute_stats().get("luck", 0)) * 0.005
	if wave >= 14 and r > 0.72: tier = 3
	elif wave >= 8 and r > 0.50: tier = 2
	elif wave >= 3 and r > 0.30: tier = 1
	for _i in range(4):
		if pool.is_empty():
			break
		var idx: int = rng.randi_range(0, pool.size() - 1)
		var entry: Dictionary = pool[idx]
		pool.remove_at(idx)
		var val: int = int((entry["values"] as Array)[tier])
		levelup_choices.append({
			"stat": str(entry["stat"]),
			"title": str(entry["title"]),
			"value": val,
			"tier": tier,
			"desc": stat_gain_text(str(entry["stat"]), val)
		})


func pick_levelup_stat(idx: int) -> bool:
	if pending_levelups <= 0 or idx < 0 or idx >= levelup_choices.size():
		return false
	var c: Dictionary = levelup_choices[idx]
	var skey: String = str(c["stat"])
	stats_bonus[skey] = int(stats_bonus.get(skey, 0)) + int(c["value"])
	pending_levelups -= 1
	if pending_levelups > 0:
		roll_levelup_choices()
	else:
		levelup_choices.clear()
	add_log("破境感悟：%s" % stat_gain_text(skey, int(c["value"])))
	return true


func preview_level_insight(path_id: String) -> Dictionary:
	var current := int(insight.get(path_id, 0))
	var marks_current := int(marks.get(path_id, 0))
	var gain := 0 if path_id.is_empty() else clampi(DAO.MAX_INSIGHT - current, 0, 20 if current == 0 else 12)
	var milestone := 0
	for threshold in DAO.BREAKTHROUGHS:
		if current < threshold:
			milestone = threshold
			break
	return {
		"current": current,
		"after": current + gain,
		"insight_gain": gain,
		"marks_gain": clampi(DAO.MAX_MARKS - marks_current, 0, gain),
		"milestone": milestone,
		"unlocks_milestone": milestone > 0 and current + gain >= milestone,
	}


func pick_level_insight(path_id: String) -> Dictionary:
	if insight_pending_levels <= 0:
		return {"ok": false}
	if path_id == "skip":
		insight_pending_levels -= 1
		insight_offers = DAO.generate_insight_offers(all_path_ids(), self)
		return {"ok": true, "skipped": true}
	var offer := preview_level_insight(path_id)
	var gained := add_insight(path_id, int(offer["insight_gain"]), "机缘参悟")
	if int(offer["current"]) == 0 and gained > 0:
		CULT_V2.add_proficiency(cult, path_id, 15.0, false)
	insight_pending_levels -= 1
	insight_offers = DAO.generate_insight_offers(all_path_ids(), self)
	return {"ok": true, "path": path_id, "gained": gained}


func apply_breakthrough_perk(perk_id: String) -> bool:
	if not pending_perk_pick or not CULT_V2.BREAKTHROUGH_PERKS.has(perk_id):
		return false
	var perks: Array = cult.get("perks", [])
	if not perks.has(perk_id):
		perks.append(perk_id)
	cult["perks"] = perks
	pending_perk_pick = false
	add_log("破转得天赋：%s" % str(CULT_V2.BREAKTHROUGH_PERKS[perk_id]["title"]))
	return true


func can_push_cultivation() -> bool:
	return not bool(cult.get("shop_cultivation_push_wave", false)) and gold >= 12 and (int(cult["jieduan"]) < 4 or float(cult["xiulian_current"]) < float(cult["xiulian_target"]))


func shop_push_cultivation() -> bool:
	if not can_push_cultivation():
		return false
	gold -= 12
	cult["shop_cultivation_push_wave"] = true
	CULT_V2.add_xiulian(cult, float(cult["xiulian_target"]) * 0.35)
	return true


func shop_stabilize_wall() -> bool:
	if int(cult["zhuanshu"]) >= 5 or int(cult.get("stabilize_uses_wave", 0)) >= 2 or float(cult.get("stabilize_bonus", 0.0)) >= 0.30:
		return false
	var cost: int = maxi(14, 14 * int(cult["zhuanshu"]))
	if gold < cost:
		return false
	gold -= cost
	cult["stabilize_uses_wave"] = int(cult.get("stabilize_uses_wave", 0)) + 1
	cult["stabilize_bonus"] = minf(0.30, float(cult.get("stabilize_bonus", 0.0)) + 0.10)
	return true


func shop_buy_essence_restore() -> bool:
	var cap: float = float(cult.get("zuida_zhenyuan", 0.0))
	if float(cult.get("zhenyuan", 0.0)) >= cap - 0.1 or gold < 10:
		return false
	gold -= 10
	cult["zhenyuan"] = minf(cap, float(cult["zhenyuan"]) + 100.0)
	cult["essence_restore_uses_wave"] = int(cult.get("essence_restore_uses_wave", 0)) + 1
	return true


func extreme_suppression_quote() -> Dictionary:
	var rank_index := clampi(int(cult.get("zhuanshu", 1)), 1, 5) - 1
	var cost: int = EXTREME.SUPPRESS_COSTS[rank_index]
	var available := EXTREME.is_active_extreme(cult) and float(cult.get("yali", 0.0)) > 0.0
	return {"cost": cost, "relief": EXTREME.SUPPRESS_RELIEF, "available": available}


func shop_suppress_extreme_pressure() -> Dictionary:
	var quote := extreme_suppression_quote()
	if not bool(quote["available"]):
		return {"ok": false, "reason": "当前无需镇压"}
	var cost: int = quote["cost"]
	if gold < cost:
		return {"ok": false, "reason": "需 %d 元石" % cost}
	gold -= cost
	cult["yali"] = maxf(0.0, float(cult["yali"]) - float(quote["relief"]))
	add_log("镇压十绝空窍：压力降至 %.0f%%" % float(cult["yali"]))
	return {"ok": true}


func can_buy_aperture_item(id: String) -> bool:
	var item: Dictionary = defs.items_by_id.get(id, {})
	if item.is_empty() or gold < int(item["value"]) or int(items.get(id, 0)) > 0:
		return false
	match id:
		"item_ri_eternal_aperture_gu":
			return EXTREME.is_active_extreme(cult)
		"item_ri_heavenly_essence_lotus":
			return int(cult.get("zhuanshu", 1)) == 1 and float(cult.get("zuida_zhenyuan", 0.0)) >= 800.0
	return false


func buy_aperture_item(id: String) -> bool:
	if not can_buy_aperture_item(id) or not add_item(id):
		return false
	gold -= int(defs.items_by_id[id]["value"])
	return true


func shop_action_cost_discounted(base_gold: int) -> int:
	var ref_m := int(insight.get("refinement", 0))
	if ref_m >= 100:
		return maxi(1, int(ceil(float(base_gold) * 0.65)))
	if ref_m >= 50:
		return maxi(1, int(ceil(float(base_gold) * 0.80)))
	return maxi(1, base_gold)


func perform_engrave(path_id: String) -> Dictionary:
	if engrave_available <= 0 or engrave_used >= 4:
		return {"ok": false, "reason": "暂无铭刻次数（每4波获1次）"}
	if int(insight.get(path_id, 0)) < 25:
		return {"ok": false, "reason": "%s心印需先达 25" % path_name(path_id)}
	var gold_c := shop_action_cost_discounted(20)
	if gold < gold_c or not REFINE.has_materials(refinement, {"mortal": 2}):
		return {"ok": false, "reason": "需要 %d 元石与 2 凡材" % gold_c}
	gold -= gold_c
	REFINE.spend_materials(refinement, {"mortal": 2})
	engrave_available -= 1
	engrave_used += 1
	var gained := add_marks(path_id, 50, "定向铭刻")
	engrave_last_undo = {"path": path_id, "amount": gained, "gold": gold_c, "wave": wave}
	return {"ok": true, "gained": gained}


func undo_last_engrave() -> bool:
	if engrave_last_undo.is_empty() or int(engrave_last_undo.get("wave", -1)) != wave:
		return false
	var p: String = str(engrave_last_undo["path"])
	var amt: int = int(engrave_last_undo["amount"])
	var g: int = int(engrave_last_undo["gold"])
	marks[p] = maxi(0, int(marks.get(p, 0)) - amt)
	if DAO_TALENT.reconcile_path(marks, dao_talents, p):
		add_log("道痕回落：%s天赋点已自动返还" % path_name(p))
	gold += g
	REFINE.add_materials(refinement, {"mortal": 2})
	engrave_available += 1
	engrave_used = maxi(0, engrave_used - 1)
	engrave_last_undo.clear()
	add_log("撤回铭刻：%s" % path_name(p))
	return true


func perform_converge(src_path: String, dst_path: String) -> Dictionary:
	if src_path == dst_path or src_path == "" or dst_path == "":
		return {"ok": false, "reason": "需选不同流派"}
	if bool(refinement.get("dao_converge_wave", false)):
		return {"ok": false, "reason": "每波限归流 1 次"}
	if int(insight.get(src_path, 0)) <= 0 or int(insight.get(dst_path, 0)) >= 100:
		return {"ok": false, "reason": "源心印为0或目标已满"}
	var gold_c := shop_action_cost_discounted(24)
	if gold < gold_c or not REFINE.has_materials(refinement, {"mortal": 1}):
		return {"ok": false, "reason": "需要 %d 元石与 1 凡材" % gold_c}
	gold -= gold_c
	REFINE.spend_materials(refinement, {"mortal": 1})
	refinement["dao_converge_wave"] = true
	var removed := mini(15, int(insight.get(src_path, 0)))
	insight[src_path] = int(insight.get(src_path, 0)) - removed
	marks[src_path] = maxi(0, int(marks.get(src_path, 0)) - removed)
	if DAO_TALENT.reconcile_path(marks, dao_talents, src_path):
		add_log("道痕归流回落：%s天赋点已自动返还" % path_name(src_path))
	var gained := maxi(1, int(round(float(removed) * 0.80)))
	add_insight(dst_path, gained, "异道归流")
	return {"ok": true, "removed": removed, "gained": gained}


func buy_caravan_material(mat_key: String) -> Dictionary:
	if int(refinement.get("caravan_buys_wave", 0)) >= 2:
		return {"ok": false, "reason": "本波限购 2 次"}
	var caravan: Dictionary = ext.recipes_full.get("caravan", {})
	var off: Dictionary = caravan.get(mat_key, {})
	if off.is_empty():
		return {"ok": false, "reason": "未知材料"}
	if wave < int(off.get("min_wave", 1)):
		return {"ok": false, "reason": "第 %d 波起供应" % int(off["min_wave"])}
	var c: int = int(off["gold"])
	if gold < c:
		return {"ok": false, "reason": "元石不足"}
	gold -= c
	refinement["caravan_buys_wave"] = int(refinement["caravan_buys_wave"]) + 1
	REFINE.add_materials(refinement, {mat_key: 1})
	return {"ok": true}


func perform_reverse_refine(rev_id: String) -> Dictionary:
	for r in ext.recipes_full.get("reverse", []):
		if str(r["id"]) == rev_id:
			var in_id: String = str(r["input_id"])
			var out_id: String = str(r["output_id"])
			var c: int = int(r["gold"])
			if fusion_material_count(in_id) <= 0:
				return {"ok": false, "reason": "未持有输入蛊虫"}
			if gold < c:
				return {"ok": false, "reason": "元石不足"}
			gold -= c
			_consume_fusion_material(in_id, 1)
			add_item(out_id, 1)
			REFINE.add_materials(refinement, r.get("materials", {}))
			add_log("转炼成功 · %s" % str(r["name"]))
			return {"ok": true}
	return {"ok": false, "reason": "无效配方"}


func rough_grade(id: String) -> Dictionary:
	for grade in ROUGH_GRADES:
		if grade["id"] == id:
			return grade
	return ROUGH_GRADES[0]


func make_rough_stone(grade_id: String = "mixed") -> Dictionary:
	var grade := rough_grade(grade_id)
	var roll := rng.randi_range(1, 100)
	var stone := {"grade": grade["id"], "kind": "empty"}
	if roll <= int(grade["empty"]):
		return stone
	if roll <= int(grade["empty"]) + int(grade["material"]):
		stone["kind"] = "material"
		stone["amount"] = rng.randi_range(maxi(1, int(grade["materials"]) - 1), int(grade["materials"]) + 1)
	elif roll <= 100 - int(grade["gu"]):
		stone["kind"] = "gold"
		stone["amount"] = rng.randi_range(int(grade["gold_min"]), int(grade["gold_max"]))
	else:
		var eligible := []
		for item in defs.items:
			if bool(item.get("can_loot", false)) and int(item.get("tier", 1)) <= 2 and int(item.get("shang_wave", 0)) <= wave:
				eligible.append(str(item["id"]))
		if eligible.is_empty():
			stone["kind"] = "material"
			stone["amount"] = 2
		else:
			stone["kind"] = "gu"
			stone["id"] = eligible[rng.randi_range(0, eligible.size() - 1)]
	return stone


func make_mine_rough_stone() -> Dictionary:
	var roll := rng.randi_range(1, 100)
	var index := 0 if roll <= 55 else (1 if roll <= 80 else (2 if roll <= 93 else (3 if roll <= 99 else 4)))
	return make_rough_stone(str(ROUGH_GRADES[index]["id"]))


func buy_rough_stone(grade_id: String = "mixed") -> Dictionary:
	var grade := rough_grade(grade_id)
	if grade["id"] != grade_id:
		return {"ok": false, "reason": "无效的顽石品相"}
	if int(stone_shop_stock.get(grade_id, -1)) == wave or (grade_id == "mixed" and stone_shop_bought_wave == wave):
		return {"ok": false, "reason": "本波此品顽石已售"}
	var price: int = grade["price"]
	if gold < price:
		return {"ok": false, "reason": "需要 %d 元石" % price}
	gold -= price
	rough_stones.append(make_rough_stone(grade_id))
	stone_shop_stock[grade_id] = wave
	if grade_id == "mixed":
		stone_shop_bought_wave = wave
	return {"ok": true, "message": "购得%s，已收入石囊" % grade["name"]}


func open_rough_stone() -> Dictionary:
	if rough_stones.is_empty():
		return {"ok": false, "reason": "石囊里没有顽石"}
	var stone: Dictionary = rough_stones.pop_front()
	var display_kind := str(stone.get("kind", "empty"))
	var message := "石皮磨尽，内里空无一物"
	match str(stone.get("kind", "empty")):
		"material":
			var amount := maxi(1, int(stone.get("amount", 1)))
			REFINE.add_materials(refinement, {"mortal": amount})
			message = "解得凡材 ×%d" % amount
		"gold":
			var amount := maxi(1, int(stone.get("amount", 8)))
			gold += amount
			message = "解得元石 ×%d" % amount
		"gu":
			var id := str(stone.get("id", ""))
			if add_item(id, 1):
				message = "解出蛊虫「%s」" % str((defs.items_by_id[id] as Dictionary).get("name", id))
			else:
				REFINE.add_materials(refinement, {"mortal": 2})
				message = "蛊虫已达持有上限，化为凡材 ×2"
				display_kind = "material"
	add_log("解石：%s" % message)
	return {"ok": true, "message": message, "display_kind": display_kind}


func sell_rough_stone() -> Dictionary:
	if rough_stones.is_empty():
		return {"ok": false, "reason": "石囊里没有顽石"}
	var stone: Dictionary = rough_stones.pop_front()
	var price: int = rough_grade(str(stone.get("grade", "mixed")))["price"]
	var proceeds := maxi(5, int(floor(price * 0.4)))
	gold += proceeds
	return {"ok": true, "message": "售出顽石，获得 %d 元石" % proceeds}


func reset_wave_combat_counters() -> void:
	wave_kills = 0
	ref_marks_wave = 0
	wave_damage_paths = {}
	for kid in km_cooldowns.keys():
		km_cooldowns[kid] = 0.0


func start_wave_prep() -> void:
	reset_wave_combat_counters()
	cult["combat_xiulian_wave"] = 0.0
	cult["shop_cultivation_push_wave"] = false
	cult["stabilize_uses_wave"] = 0
	cult["liquor_purify_uses_wave"] = 0
	cult["essence_restore_uses_wave"] = 0
	cult["burst_cooldown"] = 0.0
	cult["depleted_timer"] = 0.0
	cult["stone_cooldown"] = 0.0
	cult["stone_haste_timer"] = 0.0
	SOUL.start_new_wave(soul)
	REFINE.start_new_wave(refinement)
	var ratio: float = clampf(float(refinement.get("next_wave_essence_ratio", 1.0)), 0.0, 1.0)
	refinement["next_wave_essence_ratio"] = 1.0
	var capacity := float(cult.get("zuida_zhenyuan", 440.0))
	var carry := float(cult.get("zhenyuan", capacity)) + capacity * 0.15
	cult["zhenyuan"] = minf(capacity, maxf(capacity * 0.40, carry)) * ratio
	cult["purified_essence"] = CULT_V2.get_purified_essence(cult)
	if EXTREME.is_active_extreme(cult) and int(cult.get("extreme_sealed_waves", 0)) > 0:
		cult["extreme_sealed_waves"] = int(cult["extreme_sealed_waves"]) - 1
		if int(cult["extreme_sealed_waves"]) <= 0:
			cult["zuida_zhenyuan"] = 1000.0


func gu_upkeep_cost() -> int:
	var cost := 0
	for weapon in weapons:
		cost += ceili(float(get_weapon_gu_rank(weapon)) / 2.0)
	return cost


func settle_gu_upkeep() -> bool:
	var cost := int(cult.get("gu_feed_due", 0))
	if cost <= 0 or gold < cost:
		return false
	gold -= cost
	cult["gu_feed_due"] = 0
	return true


func finish_wave(sim_summary: Dictionary = {}) -> Dictionary:
	var st := compute_stats()
	var difficulty := DIFFICULTY.profile(difficulty_id)
	var harvest_gold := int(st.get("harvesting", 0)) + 5 + wave * 2 + int(difficulty["wave_gold_bonus"])
	if int(items.get("item_ri_heavenly_essence_lotus", 0)) > 0:
		harvest_gold += 4
	gold += harvest_gold
	var upkeep_paid := 0
	if wave < max_waves and int(cult.get("gu_feed_wave", 0)) != wave:
		cult["gu_feed_wave"] = wave
		var upkeep := gu_upkeep_cost()
		cult["gu_feed_due"] = upkeep
		if settle_gu_upkeep():
			upkeep_paid = upkeep
	var supply := REFINE.wave_supply(refinement, wave, int(st.get("harvesting", 0)))
	var insight_sum := DAO.settle_wave_insight(self, wave)
	insight_offers = DAO.generate_insight_offers(all_path_ids(), self)
	if EXTREME.is_active_extreme(cult):
		var gain_y := EXTREME.get_shop_pressure_gain(cult) * float(difficulty["pressure_gain"])
		cult["yali"] = minf(EXTREME.PRESSURE_BURST, float(cult.get("yali", 0.0)) + gain_y)
		if EXTREME.get_physique_key(cult) == "wanjin_miaohua":
			var interest := mini(18, maxi(0, int(gold * 0.08)))
			gold += interest
	reroll_count = 0
	free_rerolls = 1 if (EXTREME.is_active_extreme(cult) and EXTREME.get_physique_key(cult) == "xiaoyao_zhixin") else 0
	engrave_last_undo.clear()
	roll_shop(false)
	if pending_levelups > 0 and levelup_choices.is_empty():
		roll_levelup_choices()
	wave_summary = {
		"wave": wave,
		"kills": wave_kills,
		"harvest_gold": harvest_gold,
		"gu_upkeep_paid": upkeep_paid,
		"supply": supply,
		"insight": insight_sum,
		"sim": sim_summary
	}
	return wave_summary


func gain_xp(amount: float) -> void:
	xp += amount
	while xp >= xp_next:
		xp -= xp_next
		level += 1
		pending_levelups += 1
		insight_pending_levels += 1
		xp_next = float(round(25.0 + float(level) * 18.0 + pow(float(level), 1.35) * 4.5))


func wave_duration() -> float:
	if wave == 20:
		return 55.0
	return minf(60.0, 22.0 + float(wave) * 1.8)


func add_log(line: String) -> void:
	log.append(line)
	if log.size() > 28:
		log.remove_at(0)


func snapshot() -> Dictionary:
	return {
		"v": 2,
		"char_id": char_id,
		"arena_id": arena_id,
		"difficulty_id": difficulty_id,
		"wave": wave,
		"gold": gold,
		"rough_stones": rough_stones.duplicate(true),
		"stone_shop_bought_wave": stone_shop_bought_wave,
		"stone_shop_stock": stone_shop_stock.duplicate(true),
		"xp": xp,
		"level": level,
		"xp_next": xp_next,
		"pending_levelups": pending_levelups,
		"insight_pending_levels": insight_pending_levels,
		"insight_offers": insight_offers.duplicate(),
		"reroll_count": reroll_count,
		"free_rerolls": free_rerolls,
		"weapons": weapons.duplicate(true),
		"items": items.duplicate(true),
		"item_order": item_order.duplicate(),
		"unlocked_specials": unlocked_specials.duplicate(true),
		"stats_bonus": stats_bonus.duplicate(true),
		"cult": cult.duplicate(true),
		"soul": soul.duplicate(true),
		"refinement": refinement.duplicate(true),
		"marks": marks.duplicate(true),
		"insight": insight.duplicate(true),
		"dao_talents": dao_talents.duplicate(true),
		"engrave_available": engrave_available,
		"engrave_used": engrave_used,
		"cicada_uses": cicada_uses,
		"cicada_last_wave": cicada_last_wave,
		"awakening_pending": awakening_pending,
		"pending_perk_pick": pending_perk_pick,
		"auto_cast_km": auto_cast_km,
		"kills_total": kills_total,
		"shop_offers": shop_offers.duplicate(true),
		"shop_locked": shop_locked.duplicate(true),
		"log": log.duplicate()
	}


func restore(raw: Variant) -> bool:
	if not (raw is Dictionary):
		return false
	var d: Dictionary = raw
	if not (d.get("weapons") is Array) or (d["weapons"] as Array).is_empty():
		return false
	var cid: String = str(d.get("char_id", ""))
	if cid == "" or not defs.characters_by_id.has(cid):
		return false
	var aid: String = str(d.get("arena_id", arena_id))
	if aid != "" and not defs.arenas_by_id.has(aid):
		return false
	char_id = cid
	arena_id = aid
	char_def = defs.characters_by_id[char_id]
	arena = defs.arenas_by_id.get(arena_id, arena)
	difficulty_id = DIFFICULTY.normalize(str(d.get("difficulty_id", DIFFICULTY.STANDARD)))
	wave = clampi(int(d.get("wave", 1)), 1, max_waves)
	gold = maxi(0, int(d.get("gold", 30)))
	rough_stones = (d.get("rough_stones", []) as Array).duplicate(true) if d.get("rough_stones", []) is Array else []
	stone_shop_bought_wave = int(d.get("stone_shop_bought_wave", -1))
	stone_shop_stock = (d.get("stone_shop_stock", {}) as Dictionary).duplicate(true) if d.get("stone_shop_stock", {}) is Dictionary else {}
	xp = maxf(0.0, float(d.get("xp", 0.0)))
	level = maxi(1, int(d.get("level", 1)))
	xp_next = maxf(10.0, float(d.get("xp_next", 22.0)))
	pending_levelups = maxi(0, int(d.get("pending_levelups", 0)))
	insight_pending_levels = maxi(0, int(d.get("insight_pending_levels", 0)))
	reroll_count = maxi(0, int(d.get("reroll_count", 0)))
	free_rerolls = maxi(0, int(d.get("free_rerolls", 0)))
	if d.get("weapons") is Array:
		weapons = (d["weapons"] as Array).duplicate(true)
		for weapon in weapons:
			var definition: Dictionary = defs.weapons_by_id.get(str(weapon["id"]), {})
			weapon["path"] = str(definition.get("path", weapon.get("path", "moon")))
	if d.get("items") is Dictionary:
		items = (d["items"] as Dictionary).duplicate(true)
	if d.get("item_order") is Array:
		item_order.clear()
		for k in d["item_order"]:
			item_order.append(str(k))
	if d.get("unlocked_specials") is Dictionary:
		unlocked_specials = (d["unlocked_specials"] as Dictionary).duplicate(true)
	if d.get("stats_bonus") is Dictionary:
		stats_bonus = (d["stats_bonus"] as Dictionary).duplicate(true)
	if d.get("cult") is Dictionary:
		cult = (d["cult"] as Dictionary).duplicate(true)
		cult.erase("rank_overrides")
		cult.erase("yali_suppressed_wave")
		var former_ownership: Dictionary = cult.get("control_gu_owned", {})
		for path in former_ownership:
			var gu: Dictionary = defs.control_gu.get(str(path), {})
			if gu.is_empty() or not bool(former_ownership[path]):
				continue
			var item_id := str(gu["id"])
			items[item_id] = 1
			if not item_order.has(item_id):
				item_order.append(item_id)
		cult.erase("control_gu_owned")
		if int(cult.get("slotted_utility_version", 0)) < 1:
			var preferred: Dictionary = defs.control_gu.get(str(cult.get("control_gu_path", "")), {})
			var candidates := item_order.duplicate()
			if not preferred.is_empty() and candidates.has(preferred["id"]):
				candidates.erase(preferred["id"])
				candidates.push_front(preferred["id"])
			for item_id in candidates:
				if not is_utility_gu(str(item_id)):
					continue
				var count := int(items.get(item_id, 0))
				while count > 0 and weapons.size() < MAX_WEAPONS:
					weapons.append(_new_weapon_entry(str(item_id), 0))
					_record_owned_rank(str(item_id), 1)
					count -= 1
				if count <= 0:
					items.erase(item_id)
					item_order.erase(item_id)
				else:
					items[item_id] = count
			cult["slotted_utility_version"] = 1
		cult.erase("control_gu_path")
	if d.get("soul") is Dictionary:
		soul = (d["soul"] as Dictionary).duplicate(true)
	if d.get("refinement") is Dictionary:
		refinement = (d["refinement"] as Dictionary).duplicate(true)
	cult["soul"] = soul
	cult["refinement"] = refinement
	if d.get("marks") is Dictionary:
		for k in (d["marks"] as Dictionary).keys():
			marks[str(k)] = int(d["marks"][k])
	if d.get("insight") is Dictionary:
		for k in (d["insight"] as Dictionary).keys():
			insight[str(k)] = int(d["insight"][k])
	dao_talents.clear()
	if d.get("dao_talents") is Dictionary:
		for pk in (d["dao_talents"] as Dictionary).keys():
			var pt_raw: Variant = (d["dao_talents"] as Dictionary)[pk]
			if pt_raw is Dictionary:
				var clean_pt := {}
				for nk in (pt_raw as Dictionary).keys():
					clean_pt[str(nk)] = int((pt_raw as Dictionary)[nk])
				dao_talents[str(pk)] = clean_pt
	engrave_available = int(d.get("engrave_available", 0))
	engrave_used = int(d.get("engrave_used", 0))
	cicada_uses = int(d.get("cicada_uses", 0))
	cicada_last_wave = int(d.get("cicada_last_wave", -1))
	awakening_pending = bool(d.get("awakening_pending", false))
	pending_perk_pick = bool(d.get("pending_perk_pick", false))
	auto_cast_km = bool(d.get("auto_cast_km", true))
	kills_total = int(d.get("kills_total", 0))
	if d.get("shop_offers") is Array:
		shop_offers = (d["shop_offers"] as Array).duplicate(true)
		for offer in shop_offers:
			if not offer is Dictionary or not offer.has("path"):
				continue
			var id := str(offer.get("id", ""))
			var definition: Dictionary = defs.weapons_by_id.get(id, defs.items_by_id.get(id, {}))
			offer["path"] = str(definition.get("path", offer["path"]))
			if offer.get("kind") == "item" and is_utility_gu(id):
				offer["kind"] = "weapon"
				offer["tier"] = 0
				offer["desc"] = str(definition["description"])
	if d.get("shop_locked") is Array:
		shop_locked = (d["shop_locked"] as Array).duplicate(true)
	if d.get("log") is Array:
		log.clear()
		for l in d["log"]:
			log.append(str(l))
	insight_offers.clear()
	for io in d.get("insight_offers", []):
		insight_offers.append(str(io))
	if insight_pending_levels > 0 and insight_offers.is_empty():
		insight_offers = DAO.generate_insight_offers(all_path_ids(), self)
	if pending_levelups > 0:
		roll_levelup_choices()
	refresh_killer_moves()
	return true
