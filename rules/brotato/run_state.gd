extends RefCounted

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const REFINE = preload("res://rules/brotato/refinement_system.gd")
const DAO = preload("res://rules/brotato/dao_traits.gd")
const DAO_TALENT = preload("res://rules/brotato/dao_talent_tree.gd")
const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")
const SHOP_SYS = preload("res://rules/brotato/shop_system.gd")
const SERIALIZER = preload("res://rules/brotato/run_serializer.gd")
const ECON = preload("res://rules/brotato/economy_rules.gd")
const SLOTS = preload("res://rules/brotato/slot_manager.gd")
const STATS = preload("res://rules/brotato/stat_aggregator.gd")
const FEEDING = preload("res://rules/brotato/feeding_system.gd")
const CUSTOM_KM = preload("res://rules/brotato/custom_km_builder.gd")
const MOD_EXT = preload("res://rules/brotato/mod_catalog_ext.gd")
const MOD_CATALOG = preload("res://rules/brotato/mod_catalog.gd")
const WEAVE = preload("res://rules/brotato/killer_weave.gd")

const MAX_WEAPONS := 4
const SLOT_ROLES: Array[String] = ["attack", "defense", "movement", "control"]
const ROLE_NAMES := {"attack": "攻", "defense": "防", "movement": "移", "control": "辅"}
const SHOP_SLOTS := 4
const CICADA_LUCK_COST := 10
const CICADA_HARDCORE_LUCK_COST := 15
const DAO_MODE_CASUAL := "casual"
const DAO_MODE_HARDCORE := "hardcore"


static func normalize_dao_mode(mode: String) -> String:
	return DAO_MODE_HARDCORE if mode == DAO_MODE_HARDCORE else DAO_MODE_CASUAL

const STAT_NAMES := MOD_CATALOG.STAT_LABELS

const STAT_DETAILS := {
	"stat_max_hp": "壮养体魄，提高气血上限",
	"stat_hp_regeneration": "生机流转，战中自行回复气血",
	"stat_lifesteal": "攻伐命中时，有机会汲血疗伤",
	"stat_percent_damage": "增幅主战蛊与杀招的杀伐威能",
	"stat_melee_damage": "淬炼筋骨气力，增幅贴身与兽力攻伐",
	"stat_ranged_damage": "旧档遗留属性（新规则已改由各蛊底值决定）",
	"stat_elemental_damage": "旧档遗留属性（新规则已改由道痕与各蛊决定）",
	"stat_attack_speed": "缩短主战蛊两次催动的间隔",
	"stat_crit_chance": "剑/风/暗/影/刀道提升被动要害率；其余流派转为破绽增伤（上限 ×2.0）",
	"stat_engineering": "旧档遗留属性（新规则已改由魂魄容量决定）",
	"stat_range": "延长主战蛊可触及的距离",
	"stat_armor": "护持周身肉身体魄，减轻受击伤害",
	"stat_dodge": "提高受击时避开伤害的几率",
	"stat_speed": "加快蛊师走位与腾挪",
	"stat_luck": "利于觅得珍稀货品、顽石与破境机缘，不直接加伤",
	"stat_harvesting": "旧档遗留属性（新规则已拆分拾取与元石奖励）",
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

const CANON_STAT_ORDER: Array[String] = [
	"stat_max_hp", "stat_hp_regeneration", "stat_lifesteal", "stat_armor",
	"stat_melee_damage", "stat_dodge", "stat_speed", "stat_percent_damage",
	"stat_attack_speed", "stat_range", "stat_crit_chance", "stat_luck"
]

const LEGACY_STAT_KEYS: Array[String] = [
	"stat_ranged_damage", "stat_elemental_damage", "stat_engineering", "stat_harvesting"
]

const UPGRADE_POOL := [
	{"stat": "stat_max_hp", "title": "强体锻骨", "values": [3, 6, 9, 12]},
	{"stat": "stat_hp_regeneration", "title": "生机滋养", "values": [2, 3, 5, 8]},
	{"stat": "stat_lifesteal", "title": "血道汲取", "values": [1, 2, 4, 6]},
	{"stat": "stat_percent_damage", "title": "杀伐凌厉", "values": [5, 8, 12, 18]},
	{"stat": "stat_melee_damage", "title": "筋骨添力", "values": [2, 4, 6, 9]},
	{"stat": "stat_attack_speed", "title": "催蛊迅捷", "values": [5, 10, 15, 22]},
	{"stat": "stat_crit_chance", "title": "要害洞察", "values": [3, 5, 8, 12]},
	{"stat": "stat_armor", "title": "体魄坚韧", "values": [1, 2, 4, 6]},
	{"stat": "stat_dodge", "title": "幻影身法", "values": [3, 6, 9, 12]},
	{"stat": "stat_speed", "title": "疾风御行", "values": [3, 5, 8, 11]},
	{"stat": "stat_luck", "title": "气运加身", "values": [5, 10, 15, 22]},
	{"stat": "stat_range", "title": "催蛊及远", "values": [15, 25, 40, 60]}
]

var defs
var ext: MOD_EXT
var rng := RandomNumberGenerator.new()

var char_id := "character_ri_fang_yuan_proto"
var arena_id := "qingmao"
var char_def: Dictionary = {}
var arena: Dictionary = {}
var difficulty_id := DIFFICULTY.STANDARD
var dao_mode := DAO_MODE_CASUAL
var game_mode := "survival"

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
var custom_killer_moves: Array = []
var _custom_km_seq := 0
var custom_recipes := [[], [], []]
var weave_mastery := [0, 0, 0]
# Only equipped recipes own combat slots. Each other formula occurs once
# in the reserve, together with the mastery earned by that formula.
var weave_reserve := []
# Includes suspended slots: losing a component must not let the player
# equip an equivalent formula which would collide on reacquisition.
var _weave_signatures := [[], [], []]
var km_cooldowns: Dictionary = {}
var auto_cast_km := true

var shop_offers: Array = []
var shop_locked: Array = []

var meta_run_id := Crypto.new().generate_random_bytes(16).hex_encode()
var cicada_uses := 0
var cicada_last_wave := -1
var awakening_pending := true
var pending_perk_pick := false

var kills_total := 0
var wave_kills := 0
var meta_wild_gu_refined := 0
var meta_orbit_refined := 0
var meta_orbit_extreme := 0
var meta_rough_opened := 0
var meta_bosses_slain := 0
var wave_summary: Dictionary = {}
var log: Array[String] = []


func _init(p_defs, p_char_id: String, p_weapon_id: String, p_arena_id: String, seed_val: int = 42,
		p_difficulty_id: String = DIFFICULTY.STANDARD, p_dao_mode: String = DAO_MODE_CASUAL) -> void:
	defs = p_defs
	ext = MOD_EXT.new()
	ext.ensure_loaded()
	rng.seed = seed_val
	char_id = p_char_id
	arena_id = p_arena_id
	char_def = defs.characters_by_id.get(char_id, defs.characters[0] if not defs.characters.is_empty() else {})
	arena = defs.arenas_by_id.get(arena_id, defs.arenas[0] if not defs.arenas.is_empty() else {})
	difficulty_id = DIFFICULTY.normalize(p_difficulty_id)
	dao_mode = normalize_dao_mode(p_dao_mode)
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


func is_hardcore() -> bool:
	return dao_mode == DAO_MODE_HARDCORE


func allows_quick_combine() -> bool:
	return not is_hardcore() and game_mode != "dungeon"


func cicada_luck_cost() -> int:
	return CICADA_HARDCORE_LUCK_COST if is_hardcore() else CICADA_LUCK_COST


func weapon_tier_data(w_entry: Dictionary) -> Dictionary:
	var wdef: Dictionary = defs.weapons_by_id.get(str(w_entry.get("id", "")), {})
	var tiers: Array = wdef.get("tiers", [])
	if tiers.is_empty():
		return {}
	if bool(w_entry.get("rank5", false)):
		var t5: Dictionary = (tiers[tiers.size() - 1] as Dictionary).duplicate(true)
		t5["damage"] = maxf(1.0, round(float(t5.get("damage", 8.0)) * 1.30))
		t5["cooldown"] = maxf(8.0, round(float(t5.get("cooldown", 45.0)) * 0.92))
		t5["range"] = round(float(t5.get("range", 240.0)) * 1.12)
		t5["crit_chance"] = float(t5.get("crit_chance", 0.05)) + 0.06
		return t5
	var tidx: int = clampi(int(w_entry.get("tier", 0)), 0, maxi(0, tiers.size() - 1))
	return tiers[tidx]


func get_weapon_gu_rank(w_entry: Dictionary) -> int:
	if bool(w_entry.get("rank5", false)):
		return 5
	return clampi(int(w_entry.get("tier", 0)) + 1, 1, 4)


func is_weapon_overcast(slot: int) -> bool:
	if slot < 0 or slot >= weapons.size():
		return false
	if not bool(cult.get("overcast_enabled", false)):
		return false
	var weapon: Dictionary = weapons[slot]
	return get_weapon_gu_rank(weapon) == int(cult.get("zhuanshu", 1)) + 1 and not can_use_lotus_bridge(weapon)


func can_activate_weapon(slot: int) -> bool:
	if slot < 0 or slot >= weapons.size():
		return false
	return can_activate_weapon_entry(weapons[slot], slot)


func can_activate_weapon_entry(weapon: Dictionary, slot := -1) -> bool:
	if slot >= 0 and FEEDING.is_dormant(cult, slot):
		return false
	if get_weapon_gu_rank(weapon) <= int(cult.get("zhuanshu", 1)) or can_use_lotus_bridge(weapon):
		return true
	return slot >= 0 and bool(cult.get("overcast_enabled", false)) \
		and get_weapon_gu_rank(weapon) == int(cult.get("zhuanshu", 1)) + 1 \
		and not can_use_lotus_bridge(weapon)


func count_usable_attack_weapons(entries: Array, removed_slot := -1) -> int:
	var count := 0
	for i in range(entries.size()):
		var source_slot := i + 1 if removed_slot >= 0 and i >= removed_slot else i
		if weapon_role(str(entries[i].get("id", ""))) == "attack" and can_activate_weapon_entry(entries[i], source_slot):
			count += 1
	return count


func attack_loss_warning(predicted: Array, operation: String, detail: String, removed_slot := -1) -> Dictionary:
	var before := count_usable_attack_weapons(weapons)
	var after := count_usable_attack_weapons(predicted, removed_slot)
	if before > 0 and after == 0:
		return {
			"warning": true,
			"before": before,
			"after": after,
			"operation": operation,
			"detail": detail,
		}
	return {}


func combine_weapon_warning(slot: int) -> Dictionary:
	if not allows_quick_combine() or slot < 0 or slot >= weapons.size():
		return {}
	var w: Dictionary = weapons[slot]
	var tier := int(w.get("tier", 0))
	if tier >= 3:
		return {}
	for other_slot in range(weapons.size()):
		if other_slot == slot or str(weapons[other_slot].get("id", "")) != str(w.get("id", "")) \
				or int(weapons[other_slot].get("tier", 0)) != tier:
			continue
		var predicted: Array = weapons.duplicate(true)
		var upgraded_slot := slot
		var consumed_slot := other_slot
		if is_weapon_natal(other_slot):
			upgraded_slot = other_slot
			consumed_slot = slot
		predicted[upgraded_slot]["tier"] = tier + 1
		predicted.remove_at(consumed_slot)
		if consumed_slot < upgraded_slot:
			upgraded_slot -= 1
		var name := str((defs.weapons_by_id.get(str(w.get("id", "")), {}) as Dictionary).get("name", "此蛊"))
		return attack_loss_warning(predicted, "二合一后", "%s升至%d转" % [name, tier + 2], consumed_slot)
	return {}


func weapon_removal_warning(slot: int, operation: String) -> Dictionary:
	if slot < 0 or slot >= weapons.size():
		return {}
	var predicted: Array = weapons.duplicate(true)
	var w: Dictionary = predicted[slot]
	predicted.remove_at(slot)
	var name := str((defs.weapons_by_id.get(str(w.get("id", "")), {}) as Dictionary).get("name", "此蛊"))
	return attack_loss_warning(predicted, operation, "移除%s" % name, slot)


func is_weapon_hungry(slot: int) -> bool:
	if slot < 0 or slot >= weapons.size():
		return false
	return FEEDING.is_hungry(cult, slot)


func is_weapon_dormant(slot: int) -> bool:
	if slot < 0 or slot >= weapons.size():
		return false
	return FEEDING.is_dormant(cult, slot)


func weapon_diet_profile(slot: int) -> Dictionary:
	if slot < 0 or slot >= weapons.size():
		return {}
	var w: Dictionary = weapons[slot]
	return FEEDING.diet_profile(str(w["id"]), str(w.get("path", "")), get_weapon_gu_rank(w))


func feed_weapon_slot(slot: int) -> Dictionary:
	if slot < 0 or slot >= weapons.size():
		return {"ok": false, "reason": "无效槽位"}
	if not is_weapon_hungry(slot) and not is_weapon_dormant(slot):
		return {"ok": false, "reason": "该蛊当前无需补喂"}
	var cost := FEEDING.slot_cost(self, slot)
	if gold < cost:
		return {"ok": false, "reason": "补喂需要 %d 元石" % cost}
	gold -= cost
	FEEDING.clear_slot_hunger(cult, slot)
	add_log("补喂唤醒：%s（-%d 元石）" % [str((defs.weapons_by_id.get(str(weapons[slot]["id"]), {}) as Dictionary).get("name", "")), cost])
	return {"ok": true, "cost": cost}


func can_use_lotus_bridge(weapon: Dictionary) -> bool:
	return str(weapon.get("id", "")) == "item_ri_back_armor_gu" and get_weapon_gu_rank(weapon) == 2 \
		and int(cult.get("zhuanshu", 1)) == 1 and float(cult.get("zuida_zhenyuan", 0.0)) >= 800.0 \
		and int(items.get("item_ri_heavenly_essence_lotus", 0)) > 0


func weapon_role(id: String) -> String:
	return SLOTS.weapon_role(self, id)


func attack_slot_cap() -> int:
	return SLOTS.attack_slot_cap(self)


static func attack_slots_for_tier(tier_idx: int) -> int:
	return STATS.soul_atk_slots(tier_idx)


func role_slot_cap(role: String) -> int:
	return SLOTS.role_slot_cap(self, role)


func max_weapon_slots() -> int:
	return SLOTS.max_weapon_slots(self)


func next_attack_slot_soul_req() -> Dictionary:
	return SLOTS.next_attack_slot_soul_req(self)


func find_role_slots(role: String) -> Array[int]:
	return SLOTS.find_role_slots(self, role)


func find_role_slot(role: String) -> int:
	return SLOTS.find_role_slot(self, role)


func weapon_sell_price(slot: int) -> int:
	return SLOTS.weapon_sell_price(self, slot)


func add_weapon(fam_id: String, tier: int = 0) -> bool:
	return SLOTS.add_weapon(self, fam_id, tier)


func _new_weapon_entry(fam_id: String, tier: int) -> Dictionary:
	return SLOTS.new_weapon_entry(self, fam_id, tier)


func _record_owned_rank(fam_id: String, rank: int) -> void:
	SLOTS.record_owned_rank(self, fam_id, rank)


func replace_weapon_in_slot(slot: int, new_fam_id: String, tier: int) -> bool:
	return SLOTS.replace_weapon_in_slot(self, slot, new_fam_id, tier)


func add_item(item_id: String, count: int = 1) -> bool:
	if not defs.items_by_id.has(item_id):
		return false
	if is_utility_gu(item_id) and count > 0 and weapons.size() < max_weapon_slots() and find_role_slots(weapon_role(item_id)).size() < role_slot_cap(weapon_role(item_id)):
		if add_weapon(item_id):
			count -= 1
			if count <= 0:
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
	if not item.get("cosmetic", false) and defs.paths.get("names", {}).has(path):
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
	return SLOTS.is_utility_gu(self, id)


func equip_reserve_gu(id: String) -> bool:
	return SLOTS.equip_reserve_gu(self, id)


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


func path_mastery_level(path: String) -> int:
	var prof_map: Dictionary = cult.get("proficiency", {})
	return maxi(int(insight.get(path, 0)), CULT_V2.proficiency_to_milestone(float(prof_map.get(path, 0.0))))


func sync_insight_from_proficiency() -> void:
	var prof_map: Dictionary = cult.get("proficiency", {})
	for p in all_path_ids():
		var ps := str(p)
		var derived := CULT_V2.proficiency_to_milestone(float(prof_map.get(ps, 0.0)))
		if derived > int(insight.get(ps, 0)):
			insight[ps] = derived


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
			var info := CULT_V2.get_proficiency_info(cult, path)
			add_log("%s流派造诣 +%d（%s）" % [path_name(path), gained, str(info.get("name", "普通"))])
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
		var item: Dictionary = defs.items_by_id.get(iid, {})
		if is_utility_gu(str(iid)) or item.get("cosmetic", false):
			continue
		var p := str(item.get("path", ""))
		if defs.paths.get("names", {}).has(p):
			seen[p] = true
	for p in insight.keys():
		if int(insight[p]) > 0:
			seen[str(p)] = true
	seen.erase("")
	return seen.size()


# Record the actual deltas, including rounding from aperture pressure. Only the
# open character book needs a ledger; normal simulation doesn't allocate one.
class StatLedger:
	var key: String
	var sources := {}
	var total := 0

	func _init(stat: String) -> void:
		key = stat

	func record(source: String, stats: Dictionary) -> void:
		var value := int(stats.get(key, 0))
		if value != total:
			sources[source] = int(sources.get(source, 0)) + value - total
			total = value


func compute_stats(trait_temp_stats: Dictionary = {}, added_weapon_path := "",
		upgrade: Dictionary = {}, ledger: StatLedger = null, preview_soul: Dictionary = {}) -> Dictionary:
	return STATS.compute_stats(self, trait_temp_stats, added_weapon_path, upgrade, ledger, preview_soul)


static func luck_tier(luck_val: int) -> String:
	if luck_val >= 20:
		return "blessed"
	if luck_val <= -16:
		return "cursed"
	return "neutral"


static func luck_tier_label(luck_val: int) -> String:
	match luck_tier(luck_val):
		"blessed": return "鸿运"
		"cursed": return "煞运"
		_: return "平运"


static func luck_rare_weight_mult(luck_val: int) -> float:
	match luck_tier(luck_val):
		"blessed": return 1.15
		"cursed": return 0.90
		_: return 1.0


static func luck_empty_stone_mult(luck_val: int) -> float:
	match luck_tier(luck_val):
		"blessed": return 0.90
		"cursed": return 1.10
		_: return 1.0


func cicada_luck_penalty_per_use() -> int:
	return 15 if is_hardcore() else 10


func partial_exclude_scope_key() -> int:
	return int(cult.get("dungeon_room_index", wave)) if game_mode == "dungeon" else wave


func can_free_partial_exclude(partial_id: String = "") -> bool:
	if char_id != "character_ri_fang_yuan_proto":
		return false
	if int(cult.get("free_partial_exclude_wave", -1)) == partial_exclude_scope_key():
		return false
	if partial_id == "":
		return true
	var partials: Dictionary = refinement.get("partial_recipes", {})
	if not partials.has(partial_id):
		return false
	var p: Dictionary = partials[partial_id]
	if bool(p.get("solved", false)):
		return false
	var answer := str(p.get("answer_id", ""))
	var excluded: Array = p.get("excluded", [])
	for c in p.get("candidates", []):
		var cs := str(c)
		if cs != answer and not excluded.has(cs):
			return true
	return false


func exclude_partial_recipe_free(partial_id: String) -> Dictionary:
	if not can_free_partial_exclude(partial_id):
		return {"ok": false, "reason": "本轮免费排错已用或无错项可排"}
	var partials: Dictionary = refinement.get("partial_recipes", {})
	var p: Dictionary = partials[partial_id]
	var answer := str(p.get("answer_id", ""))
	var excluded: Array = p.get("excluded", [])
	var picked := ""
	for c in p.get("candidates", []):
		var cs := str(c)
		if cs != answer and not excluded.has(cs):
			picked = cs
			break
	if picked == "":
		return {"ok": false, "reason": "无错项可排"}
	excluded.append(picked)
	p["excluded"] = excluded
	cult["free_partial_exclude_wave"] = partial_exclude_scope_key()
	add_log("宿世记忆 · 免费排除残方错项")
	return {"ok": true, "excluded_id": picked, "excluded": excluded.duplicate()}


func can_yin_yang_turn() -> bool:
	# Driven strictly by physique/story state, never by skin/appearance.
	return EXTREME.is_active_extreme(cult) \
		and EXTREME.get_physique_key(cult) == "beiming_bingpo" \
		and not bool(cult.get("yin_yang_turned", false))


func perform_yin_yang_turn() -> Dictionary:
	if not can_yin_yang_turn():
		return {"ok": false, "reason": "当前不满足阴阳转身条件"}
	cult["grade"] = "jia"
	cult["zuida_zhenyuan"] = 900.0
	cult["zhenyuan"] = minf(float(cult.get("zhenyuan", 0.0)), 900.0)
	cult["purified_essence"] = CULT_V2.get_purified_essence(cult)
	cult["yali"] = 0.0
	cult["extreme_sealed_waves"] = 0
	cult["yin_yang_turned"] = true
	add_log("阴阳转身：北冥冰魄暂转甲等（容量900，压力与十绝特权暂停）")
	return {"ok": true, "zuida_zhenyuan": 900.0, "grade": "jia"}


func body_cultivation_entries() -> Array:
	return STATS.body_cultivation_summary(cult)


func four_pillar_summary(st: Dictionary) -> Array:
	return STATS.four_pillar_summary(self, st)


func effective_weapon_stats(slot: int, st: Dictionary) -> Dictionary:
	return STATS.effective_weapon_stats(self, slot, st)


func _weapon_cooldown_frames(rank: int, tier: Dictionary) -> float:
	return STATS.weapon_cooldown_frames(rank, tier)


func _effective_weapon_cooldown(frames: float, stats: Dictionary, path_mods: Dictionary, limit := 3.2) -> float:
	return STATS.effective_weapon_cooldown(cult, frames, stats, path_mods, limit)


func weapon_essence_cost(slot: int, stats: Dictionary) -> float:
	return STATS.weapon_essence_cost(self, slot, stats)


func _weapon_essence_cost(weapon: Dictionary, frames: float, path_discount: float, cultivation: Dictionary, slot: int = -1) -> float:
	return STATS.calc_weapon_essence_cost(self, weapon, frames, path_discount, cultivation, slot)


func _matches_requirements(req_list: Array, w_counts: Dictionary, max_w_rank: Dictionary = {}) -> bool:
	if req_list.is_empty():
		return false
	for req in req_list:
		var gid: String = str(req.get("gu_id", ""))
		var cnt: int = int(req.get("count", 1))
		var gtype: String = str(req.get("type", ""))
		var owned := 0
		if gtype == "weapon" or defs.weapons_by_id.has(gid):
			owned = int(w_counts.get(gid, 0))
			if cnt > 1 and int(max_w_rank.get(gid, 0)) >= cnt:
				owned = cnt
		else:
			owned = int(items.get(gid, 0))
		if owned < cnt:
			return false
	return true


func _reserved_index(key: Array) -> int:
	for i in weave_reserve.size():
		var recipe: Variant = weave_reserve[i].recipe
		# Most entries use different Gu. Avoid copying and sorting all of
		# their wires on every lookup of an editor draft.
		if recipe is Dictionary and (key.is_empty() or not key[0] is Array or key[0] != recipe.ids):
			continue
		if WEAVE.recipe_key(recipe) == key:
			return i
	return -1


func weave_entry_for(recipe: Variant) -> Dictionary:
	var key := WEAVE.recipe_key(recipe)
	for i in WEAVE.SLOTS:
		if not custom_recipes[i].is_empty() and WEAVE.recipe_key(custom_recipes[i]) == key:
			return {"slot": i, "mastery": weave_mastery[i]}
	var index := _reserved_index(key)
	if index >= 0:
		return {"index": index, "mastery": weave_reserve[index].mastery}
	return {}


func equivalent_weave_slot(signature: Array, skip: int) -> int:
	if not signature.is_empty():
		for i in WEAVE.SLOTS:
			if i != skip and _weave_signatures[i] == signature:
				return i
	return -1


func has_weave_recipe(recipe: Variant) -> bool:
	return not weave_entry_for(recipe).is_empty()


func store_killer_move(recipe: Variant) -> String:
	var plan := WEAVE.build(self, 0, recipe)
	var reason := WEAVE.requirements_blocker(self, plan)
	if reason != "":
		return reason
	if has_weave_recipe(recipe):
		return "招库中已有此式"
	weave_reserve.push_front({"recipe": WEAVE.copy_recipe(recipe), "mastery": 0})
	return ""


func record_killer_move(slot: int, recipe: Variant) -> String:
	return _equip_weave(slot, recipe, -1)


func equip_reserved_killer_move(slot: int, index: int) -> String:
	if index < 0 or index >= weave_reserve.size():
		return "请选择招库中的备用杀招"
	return _equip_weave(slot, weave_reserve[index].recipe, index)


func _equip_weave(slot: int, recipe: Variant, index: int) -> String:
	var plan := WEAVE.build(self, slot, recipe)
	var reason := WEAVE.save_blocker(self, plan)
	if reason != "":
		return reason
	# Drawing a stored formula again is equivalent to taking it from the book.
	# Validate before moving either recipe, and leave slot cooldowns untouched.
	var key := WEAVE.recipe_key(recipe)
	var entry := weave_entry_for(recipe) if index < 0 else {"index": index, "mastery": weave_reserve[index].mastery}
	if entry.has("index"):
		weave_reserve.remove_at(entry.index)
	if WEAVE.recipe_key(custom_recipes[slot]) != key and not custom_recipes[slot].is_empty():
		_stow_weave(slot)
	weave_mastery[slot] = entry.get("mastery", 0)
	custom_recipes[slot] = WEAVE.copy_recipe(recipe)
	refresh_killer_moves(false)
	add_log("杀招上阵 · %s" % plan.name)
	return ""


func _stow_weave(slot: int) -> void:
	weave_reserve.push_front({"recipe": custom_recipes[slot], "mastery": weave_mastery[slot]})


func unequip_killer_move(slot: int) -> bool:
	if slot < 0 or slot >= WEAVE.SLOTS or custom_recipes[slot].is_empty():
		return false
	_stow_weave(slot)
	forget_killer_move(slot)
	return true


func forget_reserved_killer_move(index: int) -> bool:
	if index < 0 or index >= weave_reserve.size():
		return false
	weave_reserve.remove_at(index)
	return true


func forget_killer_move(slot: int) -> void:
	if slot < 0 or slot >= WEAVE.SLOTS:
		return
	custom_recipes[slot] = []
	weave_mastery[slot] = 0
	refresh_killer_moves(false)


func refresh_killer_moves(announce := true) -> void:
	var w_counts := {}
	var max_w_rank := {}
	for w in weapons:
		var wid := str(w["id"])
		w_counts[wid] = int(w_counts.get(wid, 0)) + 1
		max_w_rank[wid] = maxi(int(max_w_rank.get(wid, 0)), int(w.get("tier", 0)) + 1)

	var newly_unlocked: Array[String] = []
	var old_ids := {}
	for km in killer_moves:
		old_ids[str(km["id"])] = true

	killer_moves.clear()
	# Retain incomplete formulas in the book. Equipped, complete ones get the
	# first hotkeys, followed by every unlocked inherited move as before.
	for i in WEAVE.SLOTS:
		_weave_signatures[i] = []
		if custom_recipes[i].is_empty():
			continue
		var plan := WEAVE.build(self, i, custom_recipes[i], false)
		if plan.error != "":
			continue
		_weave_signatures[i] = plan.signature
		if plan.ids.size() <= WEAVE.capacity(self) and _matches_requirements(plan.required_gu, w_counts, max_w_rank) \
				and (not plan.get("graph", false) or WEAVE.GRAPH.restriction(self, plan) == ""):
			killer_moves.append(plan)
			if not km_cooldowns.has(plan.id):
				km_cooldowns[plan.id] = 0.0
	for km in defs.killer_moves:
		if _matches_requirements(km.get("required_gu", []), w_counts, max_w_rank):
			killer_moves.append(km)
		elif _matches_alt_requirements(km.get("alternate_required_gu", []), w_counts, max_w_rank):
			killer_moves.append(km)
		else:
			continue
		var kid: String = str(km["id"])
		if not km_cooldowns.has(kid):
			km_cooldowns[kid] = 0.0
		if not old_ids.has(kid):
			newly_unlocked.append(str(km["name"]))
	for ckm in custom_killer_moves:
		# A draft can become usable after a purchase, or lose a prerequisite.
		# Update the same Dictionary so any UI selection keeps its local ID.
		var rebuilt := CUSTOM_KM.validate_and_preview(self, ckm)
		if not rebuilt.ok:
			ckm.active = false
			ckm.missing = [str(rebuilt.reason)]
		else:
			ckm.merge(rebuilt.km, true)
			killer_moves.append(ckm)
			var ckid := str(ckm["id"])
			if not km_cooldowns.has(ckid):
				km_cooldowns[ckid] = 0.0
			if not old_ids.has(ckid):
				newly_unlocked.append(str(ckm["name"]))
	if announce and not newly_unlocked.is_empty():
		add_log("领悟杀招：%s！" % "、".join(newly_unlocked))


func can_activate_killer_move(km: Dictionary) -> bool:
	if km.get("woven", false):
		return WEAVE.requirements_blocker(self, km) == ""
	elif bool(km.get("is_custom", false)):
		return bool(km.get("active", false)) and bool(CUSTOM_KM.validate_and_preview(self, km, {}, true, true).ok)
	var usable := {}
	var max_w_rank := {}
	for slot in range(weapons.size()):
		if can_activate_weapon(slot):
			var id := str(weapons[slot]["id"])
			usable[id] = int(usable.get(id, 0)) + 1
			max_w_rank[id] = maxi(int(max_w_rank.get(id, 0)), int(weapons[slot].get("tier", 0)) + 1)
	return _matches_requirements(km.get("required_gu", []), usable, max_w_rank) \
		or _matches_alt_requirements(km.get("alternate_required_gu", []), usable, max_w_rank)


func preview_custom_km(draft: Dictionary) -> Dictionary:
	return CUSTOM_KM.validate_and_preview(self, draft)


func _new_custom_id() -> String:
	while true:
		_custom_km_seq += 1
		var id := "custom_km_%d" % _custom_km_seq
		if not km_cooldowns.has(id) and not custom_killer_moves.any(func(k): return k.id == id):
			return id
	return ""


func save_custom_km(draft: Dictionary, require_active := false) -> Dictionary:
	var prev := CUSTOM_KM.validate_and_preview(self, draft, {}, require_active)
	if not bool(prev["ok"]):
		return prev
	var km: Dictionary = prev["km"]
	var kid := str(km.get("id", ""))
	if kid.is_empty() or not custom_killer_moves.any(func(k): return k.id == kid):
		kid = _new_custom_id()
		km["id"] = kid
		km.mastery_casts = 0
	var replaced := false
	for i in range(custom_killer_moves.size()):
		if str(custom_killer_moves[i].get("id", "")) == kid:
			km["mastery_casts"] = int(custom_killer_moves[i].get("mastery_casts", 0))
			custom_killer_moves[i] = km
			replaced = true
			break
	if not replaced:
		custom_killer_moves.append(km)
	if not km_cooldowns.has(kid):
		km_cooldowns[kid] = 0.0
	refresh_killer_moves(false)
	add_log("%s自创杀招：%s" % ["更新" if replaced else "定型", str(km["name"])])
	return {"ok": true, "km": km}


func rename_custom_km(km_id: String, new_name: String) -> Dictionary:
	var clean := new_name.strip_edges()
	if clean.is_empty():
		return {"ok": false, "reason": "招名不可为空"}
	for ckm in custom_killer_moves:
		if str(ckm.get("id", "")) == km_id:
			ckm["name"] = clean
			refresh_killer_moves(false)
			return {"ok": true, "id": km_id, "name": clean}
	return {"ok": false, "reason": "未找到该自创杀招"}


func delete_custom_km(km_id: String) -> bool:
	for i in range(custom_killer_moves.size()):
		if str(custom_killer_moves[i].get("id", "")) == km_id:
			custom_killer_moves.remove_at(i)
			km_cooldowns.erase(km_id)
			refresh_killer_moves(false)
			return true
	return false


func import_custom_km_blueprint(bp: Dictionary) -> Dictionary:
	var res := CUSTOM_KM.from_blueprint(self, bp)
	if not bool(res["ok"]):
		return res
	var km: Dictionary = res["km"]
	# A stored blueprint ID belongs to the library, never to a live cooldown.
	km.id = _new_custom_id()
	custom_killer_moves.append(km)
	refresh_killer_moves(false)
	return res


func record_custom_km_cast(km_id: String, is_practice: bool) -> void:
	if is_practice:
		return
	for ckm in custom_killer_moves:
		if str(ckm.get("id", "")) == km_id:
			ckm["mastery_casts"] = int(ckm.get("mastery_casts", 0)) + 1
			break


func _matches_alt_requirements(alt_groups: Array, w_counts: Dictionary, max_w_rank: Dictionary = {}) -> bool:
	if alt_groups.is_empty():
		return false
	for grp in alt_groups:
		if grp is Array and _matches_requirements(grp, w_counts, max_w_rank):
			return true
	return false


func missing_killer_move_components() -> Dictionary:
	return SHOP_SYS.missing_killer_move_components(self)


func offer_build_badge(off: Dictionary) -> Dictionary:
	return SHOP_SYS.offer_build_badge(self, off)


func shop_attack_warning(off: Dictionary, status: Dictionary = {}) -> Dictionary:
	return SHOP_SYS.shop_attack_warning(self, off, status)


func is_weapon_natal(slot: int) -> bool:
	return SLOTS.is_weapon_natal(self, slot)


func natal_gu_profile() -> Dictionary:
	return SLOTS.natal_gu_profile(self)


func natal_binding_block_reason(slot: int) -> String:
	return SLOTS.natal_binding_block_reason(self, slot)


func bind_natal_weapon(slot: int) -> Dictionary:
	return SLOTS.bind_natal_weapon(self, slot)


func _inherit_natal_on_upgrade(slot: int, old_id: String, new_id: String) -> void:
	SLOTS.inherit_natal_on_upgrade(self, slot, old_id, new_id)


func nurture_weapon(slot: int) -> Dictionary:
	return SLOTS.nurture_weapon(self, slot)


func dismantle_weapon(slot: int) -> Dictionary:
	return SLOTS.dismantle_weapon(self, slot)


func _shift_slot_maps_after_remove(removed_slot: int) -> void:
	SLOTS.shift_slot_maps_after_remove(self, removed_slot)


# Plan the exact equipped instances before charging. A worn auxiliary can
# release the role needed by the output, even if a spare also sits in the bag.
func fusion_plan(recipe: Dictionary, preferred: int) -> Dictionary:
	var primary := str(recipe.get("input_weapon", ""))
	var main := -1
	if not primary.is_empty():
		if preferred >= 0 and preferred < weapons.size() and weapons[preferred].id == primary:
			main = preferred
		else:
			main = weapons.find_custom(func(w): return w.id == primary)
		if main < 0:
			return {"ok": false, "reason": "缺少主蛊 " + str(defs.weapons_by_id.get(primary, {}).get("name", primary))}
		if is_weapon_dormant(main):
			return {"ok": false, "reason": "休眠蛊需先补粮唤醒"}
	var material := str(recipe.get("input_item", ""))
	var alt := str(recipe.get("input_reward", ""))
	var count := int(recipe.get("input_count", 0))
	if not alt.is_empty() and fusion_material_count(material) < count:
		material = alt
		count = 1
	var required := str(recipe.get("required_item", ""))
	var needs := {}
	if not material.is_empty() and count > 0:
		needs[material] = count
	if not required.is_empty():
		needs[required] = int(needs.get(required, 0)) + 1
	var output := str(recipe.get("out_id", ""))
	var equip := bool(recipe.get("out_weapon", false)) or is_utility_gu(output)
	var role := weapon_role(output) if equip else ""
	var consumed: Array[int] = []
	var taken := {}
	for id in needs:
		var left := int(needs[id])
		var bag := mini(left, int(items.get(id, 0)))
		# Do not destroy a bound Gu or use the same Gu in two positions.
		for i in range(weapons.size() - 1, -1, -1):
			if left <= 0 or (left <= bag and weapon_role(id) != role):
				break
			if i != main and weapons[i].id == id and not is_weapon_natal(i):
				consumed.append(i)
				left -= 1
		if left > bag:
			var name := str(defs.items_by_id.get(id, {}).get("name", id))
			return {"ok": false, "reason": "缺少可用辅蛊 %s ×%d" % [name, needs[id]]}
		if left > 0:
			taken[id] = left
	if equip:
		var remaining := 0
		for i in find_role_slots(role):
			if i != main and i not in consumed:
				remaining += 1
		if remaining >= role_slot_cap(role):
			return {"ok": false, "reason": "请先腾出成品所需的%s槽" % {"attack":"攻击", "defense":"防御", "control":"控制", "movement":"移动"}.get(role, "对应")}
		if main < 0 and weapons.size() - consumed.size() >= max_weapon_slots():
			return {"ok": false, "reason": "请先腾出成品蛊槽"}
	else:
		var limit := int(defs.items_by_id.get(output, {}).get("max_nb", -1))
		if limit > 0 and int(items.get(output, 0)) >= limit:
			return {"ok": false, "reason": "成品已达持有上限"}
	consumed.sort()
	consumed.reverse()
	return {"ok": true, "slot": main, "remove": consumed, "bag": taken}


func _apply_fusion(recipe: Dictionary, plan: Dictionary) -> void:
	var slot := int(plan.slot)
	for id in plan.bag:
		remove_item(id, int(plan.bag[id]))
	for i in plan.remove:
		weapons.remove_at(i)
		_shift_slot_maps_after_remove(i)
		if i < slot:
			slot -= 1
	var output := str(recipe.out_id)
	var tier := maxi(0, int(recipe.get("rank", 1)) - 1)
	if slot >= 0 and bool(recipe.get("out_weapon", false)):
		replace_weapon_in_slot(slot, output, tier)
	elif is_utility_gu(output):
		add_weapon(output, tier)
	else:
		add_item(output, 1)


func preview_recipe_check(recipe: Dictionary, options: Dictionary) -> Dictionary:
	var cat := str(recipe.get("category", ""))
	var recipe_id := str(recipe.get("id", ""))
	if cat not in REFINE.ORBIT_CATEGORIES or not (ext.recipes_full.get(cat, []) as Array).has(recipe):
		return {"ok": false, "reason": "蛊方无效"}
	var slot := int(options.get("weapon_slot", -1))
	var style := str(options.get("style", "human"))
	if style not in ["human", "hairy"] or (style == "hairy" and not REFINE.can_use_hairy_style(refinement, int(insight.get("refinement", 0)), cult)):
		return {"ok": false, "reason": "未解锁此炼蛊流派"}
	var resume_id := str(options.get("resume_embryo_id", ""))
	var is_resume := not resume_id.is_empty()
	var egg := {}
	var saved := {}
	var improved_mode := str(refinement.get("improved_recipes", {}).get(recipe_id, ""))
	var use_dao := bool(options.get("use_dao_material", false))
	var use_sub := bool(options.get("use_substitute", false))
	var path := str(recipe.get("path", ""))
	if cat == "weapon_upgrade" and slot >= 0 and slot < weapons.size():
		path = str(weapons[slot].get("path", defs.weapons_by_id.get(weapons[slot].id, {}).get("path", "")))
	if is_resume:
		egg = REFINE.find_embryo(refinement, resume_id, recipe_id)
		if egg.is_empty() or egg.get("style", "human") != style or use_sub or use_dao:
			return {"ok": false, "reason": "蛊胚不存在、蛊方不符或重复加料"}
		var bound := int(egg.get("weapon_slot", -1))
		if cat in ["weapon_upgrade", "canon_fusion"] and bound >= 0 and slot != bound:
			return {"ok": false, "reason": "请选择封胚时的主蛊"}
		if egg.has("orbit"):
			if not egg.orbit is Dictionary:
				return {"ok": false, "reason": "蛊胚记录损坏"}
			saved = egg.orbit.duplicate(true)
			saved.weapon_slot = slot
			if not REFINE.valid_saved_orbit(saved, self) or saved.get("phase") != "orbiting" \
					or saved.get("session_id") != resume_id or saved.get("recipe") != recipe or saved.get("style") != style \
					or saved.get("dao_mode") != dao_mode or saved.get("active_index") != egg.completed_slots \
					or saved.get("pity_guaranteed") != egg.get("pity_guaranteed"):
				return {"ok": false, "reason": "蛊胚无法对应本炉"}
		improved_mode = str(egg.get("improved_mode", ""))
	if options.has("improved_mode") and options.improved_mode != improved_mode:
		return {"ok": false, "reason": "尚未掌握此改良蛊方"}
	var req_gold := 0 if is_resume else int(recipe.get("gold", 0))
	if not is_resume and style == "human" and cat in ["weapon_upgrade", "canon_fusion", "liquor"]:
		req_gold += REFINE.HUMAN_EXTRA_GOLD
	var req_mats: Dictionary = {} if is_resume else recipe.get("materials", {}).duplicate()
	var dao_count := int(use_dao) + int(use_sub)
	if dao_count > 0:
		if path.is_empty() or options.get("path", path) != path or REFINE.dao_material_count(refinement, path) < dao_count:
			return {"ok": false, "reason": "需 %d 份同道精材" % dao_count, "gold": req_gold}
	var mortal := maxi(0, int(req_mats.get("mortal", 0)) - int(style == "hairy") - int(improved_mode == "less_mat"))
	if use_sub:
		if mortal < 1:
			return {"ok": false, "reason": "没有可替代的凡材", "gold": req_gold}
		mortal -= 1
	if mortal <= 0:
		req_mats.erase("mortal")
	else:
		req_mats["mortal"] = mortal
	if gold < req_gold:
		return {"ok": false, "reason": "需 %d 元石" % req_gold, "gold": req_gold}
	if not REFINE.has_materials(refinement, req_mats):
		return {"ok": false, "reason": "炼蛊精材不足", "gold": req_gold, "materials": req_mats}

	match cat:
		"weapon_upgrade":
			var from_r: int = int(recipe.get("from_rank", 1))
			if slot < 0 or slot >= weapons.size():
				return {"ok": false, "reason": "请选择装备中的武器蛊", "gold": req_gold}
			if is_weapon_dormant(slot):
				return {"ok": false, "reason": "休眠蛊需先补粮唤醒", "gold": req_gold}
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
			var plan := fusion_plan(recipe, slot)
			if not plan.ok:
				return plan
			slot = int(plan.slot)
		"liquor":
			var f_rank: int = int(recipe.get("from_rank", 0))
			var w_cnt: int = int(recipe.get("worm_count", 0))
			if f_rank > 0 and int(items.get(CULT_V2.LIQUOR_ITEM_IDS[f_rank - 1], 0)) < w_cnt:
				return {"ok": false, "reason": "缺少 %d 只 %d 转酒虫" % [w_cnt, f_rank], "gold": req_gold}
			for r_id in recipe.get("reagents", []):
				if int(items.get(str(r_id), 0)) < 1:
					return {"ok": false, "reason": "缺少酒材：%s" % str((defs.items_by_id.get(str(r_id), {}) as Dictionary).get("name", str(r_id))), "gold": req_gold}

	var eff_prof := REFINE.effective_proficiency(cult, refinement)
	var ag := REFINE.AGITATION_HAIRY_START if style == "hairy" else REFINE.AGITATION_HUMAN_START
	var start_ag := float(egg.get("agitation", minf(REFINE.AGITATION_START_CAP, ag + (REFINE.AGITATION_SUB_ADD if use_sub else 0.0))))
	var guaranteed := bool(egg.get("pity_guaranteed", REFINE.is_guaranteed_pity(refinement, recipe_id, dao_mode))) and not is_hardcore()
	var nurtured := cat in ["weapon_upgrade", "canon_fusion"] and slot >= 0 and bool(refinement.nurtured_weapons.get("slot_%d" % slot, false))
	var base_ch := float(saved.get("base_chance", REFINE.orbit_rate(recipe, eff_prof, style, improved_mode, nurtured, use_dao, guaranteed)))
	var worst_risk := "硬核：躁动≥80或毛民有25%毁非本命主蛊" if is_hardcore() else "休闲：失败主蛊轻伤，不毁主蛊"
	return {
		"ok": true,
		"gold": req_gold,
		"materials": req_mats,
		"dao_count": dao_count,
		"path": path,
		"weapon_slot": slot,
		"nurtured": nurtured,
		"start_agitation": start_ag,
		"base_chance": base_ch,
		"current_chance": 1.0 if guaranteed else clampf(base_ch + REFINE.agitation_chance_delta(start_ag), 0.15, 0.98),
		"pity_guaranteed": guaranteed,
		"worst_risk": worst_risk,
		"improved_mode": improved_mode
	}


func can_improve_recipe(recipe: Dictionary) -> Dictionary:
	var rid := str(recipe.get("id", ""))
	if rid.is_empty():
		return {"ok": false, "reason": "无效配方", "modes": []}
	var improved: Dictionary = refinement.get("improved_recipes", {})
	if improved.has(rid):
		return {"ok": false, "reason": "本局已改良", "modes": [], "current": str(improved[rid])}
	var ref_p := REFINE.effective_proficiency(cult, refinement)
	var wis_p := float((cult.get("proficiency", {}) as Dictionary).get("wisdom", 0.0))
	var ok_master := ref_p >= 301.0 or wis_p >= 301.0 or path_mastery_level("refinement") >= 50 or path_mastery_level("wisdom") >= 50
	if not ok_master:
		return {"ok": false, "reason": "需炼道或智道大师", "modes": []}
	var modes: Array[String] = ["less_mat", "plus_rate"]
	if int(recipe.get("steps", 3)) >= 4:
		modes.append("less_step")
	return {"ok": true, "reason": "", "modes": modes}


func improve_recipe(recipe: Dictionary, mode: String) -> Dictionary:
	var chk := can_improve_recipe(recipe)
	if not bool(chk["ok"]):
		return chk
	var modes: Array = chk["modes"]
	if not modes.has(mode):
		return {"ok": false, "reason": "不支持的改良方向"}
	var rid := str(recipe.get("id", ""))
	var improved: Dictionary = refinement.get("improved_recipes", {})
	improved[rid] = mode
	refinement["improved_recipes"] = improved
	var m_lbl := "少一份凡材" if mode == "less_mat" else ("成率+5%" if mode == "plus_rate" else "减一工序环")
	add_log("改良蛊方 · %s（%s）" % [str(recipe.get("name", rid)), m_lbl])
	return {"ok": true, "mode": mode}


func register_partial_recipe(partial_id: String, title: String, candidates: Array, answer_id: String, unlock_recipe_id: String) -> void:
	var partials: Dictionary = refinement.get("partial_recipes", {})
	if partials.has(partial_id):
		return
	partials[partial_id] = {
		"id": partial_id,
		"name": title,
		"candidates": candidates.duplicate(),
		"excluded": [],
		"answer_id": answer_id,
		"unlock_recipe_id": unlock_recipe_id,
		"solved": false
	}
	refinement["partial_recipes"] = partials


func try_deduce_partial_recipe(partial_id: String, guess_id: String) -> Dictionary:
	var partials: Dictionary = refinement.get("partial_recipes", {})
	if not partials.has(partial_id):
		return {"ok": false, "reason": "未知残方"}
	var p: Dictionary = partials[partial_id]
	if bool(p.get("solved", false)):
		return {"ok": false, "reason": "此残方已补全"}
	var excluded: Array = p.get("excluded", [])
	if excluded.has(guess_id):
		return {"ok": false, "reason": "该候选已排除"}
	if guess_id == str(p.get("answer_id", "")):
		p["solved"] = true
		var unlocked: Array = refinement.get("unlocked_recipes", [])
		var rec_id := str(p.get("unlock_recipe_id", ""))
		if rec_id != "" and not unlocked.has(rec_id):
			unlocked.append(rec_id)
		refinement["unlocked_recipes"] = unlocked
		add_log("破译残方 · %s" % str(p.get("name", partial_id)))
		return {"ok": true, "solved": true, "unlock_recipe_id": rec_id}
	if gold < 2:
		return {"ok": false, "reason": "推演需 2 元石"}
	gold -= 2
	if is_hardcore():
		SOUL.add_injury(soul, 12.0)
		add_log("硬核残方猜错：扣 2 元石，魂伤 +12%")
		return {"ok": true, "solved": false, "exploded": true, "soul_injury": 12.0}
	excluded.append(guess_id)
	p["excluded"] = excluded
	add_log("残方推演排错：扣 2 元石，已排除候选")
	return {"ok": true, "solved": false, "exploded": false, "excluded": excluded.duplicate()}


func begin_orbit_refinement(recipe: Dictionary, options: Dictionary) -> Dictionary:
	var chk := preview_recipe_check(recipe, options)
	if not bool(chk["ok"]):
		return chk
	var st := compute_stats()
	var session_options := options.duplicate()
	for key in ["weapon_slot", "improved_mode", "nurtured", "path"]:
		session_options[key] = chk[key]
	session_options["dao_mode"] = dao_mode
	session_options["is_natal"] = int(chk.weapon_slot) >= 0 and is_weapon_natal(int(chk.weapon_slot))
	var sess := REFINE.start_orbit_session(recipe, session_options, cult, insight, int(st.get("luck", 0)), rng)
	if not bool(sess.get("ok", false)):
		return sess
	gold -= int(chk.gold)
	REFINE.spend_materials(refinement, chk.materials)
	if chk.dao_count > 0:
		REFINE.spend_dao_material(refinement, chk.path, chk.dao_count)
	var resume_id := str(options.get("resume_embryo_id", ""))
	if not resume_id.is_empty():
		var embs: Array = refinement.embryos
		embs.remove_at(embs.find_custom(func(e): return e.id == resume_id))
	if sess.pity_guaranteed:
		refinement.recipe_failures.erase(sess.recipe_id)
	return sess


func finish_orbit_refinement(sess: Dictionary, forced_roll: float = -1.0) -> Dictionary:
	if sess.get("phase") == "done":
		return sess.get("outcome", {})
	var plan := {}
	if sess.get("recipe", {}).get("category") == "canon_fusion":
		plan = fusion_plan(sess.recipe, int(sess.get("weapon_slot", -1)))
		if not plan.ok:
			return plan
	var prof_mult: float = float(char_def.get("refinement_prof_mult", 1.0))
	var outcome := REFINE.finalize_orbit(sess, cult, rng, forced_roll, prof_mult)
	if not outcome.has("status"):
		return outcome
	var recipe: Dictionary = sess.get("recipe", {})
	var cat: String = str(recipe.get("category", ""))
	var slot: int = int(sess.get("weapon_slot", -1))
	var status: String = str(outcome.get("status", "exploded"))
	if slot >= 0 and bool(sess.get("nurtured", false)):
		((refinement as Dictionary).get("nurtured_weapons", {}) as Dictionary).erase("slot_%d" % slot)

	if ref_marks_wave < 6:
		var m_amt := mini(2 if status == "success" else 1, 6 - ref_marks_wave)
		ref_marks_wave += add_insight("refinement", m_amt, "炼道感悟")
	if status == "success":
		meta_orbit_refined += 1
		CULT_V2.add_proficiency(cult, "refinement", float(recipe.get("prof_win", 18.0)) * 0.4 * prof_mult, false)
		if bool(outcome.get("all_perfect", false)):
			meta_orbit_extreme += 1
		match cat:
			"weapon_upgrade":
				if slot >= 0 and slot < weapons.size():
					var from_r: int = int(recipe.get("from_rank", 1))
					if from_r == 4:
						weapons[slot]["rank5"] = true
					else:
						weapons[slot]["tier"] = mini(3, int(weapons[slot]["tier"]) + 1)
					_record_owned_rank(str(weapons[slot]["id"]), get_weapon_gu_rank(weapons[slot]))
					refinement["injured_weapons"].erase("slot_%d" % slot)
					if path_mastery_level("refinement") >= 50:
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
				_apply_fusion(recipe, plan)
			"liquor":
				var fr: int = int(recipe.get("from_rank", 0))
				var wc: int = int(recipe.get("worm_count", 0))
				if fr > 0 and wc > 0:
					remove_item(CULT_V2.LIQUOR_ITEM_IDS[fr - 1], wc)
				for r_id in recipe.get("reagents", []):
					remove_item(str(r_id), 1)
				add_item(str(recipe.get("out_id", "")), 1)
		add_log("炼成 %s" % str(recipe.get("name", "奇蛊")))
	else:
		SOUL.add_injury(soul, float(outcome.get("soul_injury", 12.0)))
		if cat in ["weapon_upgrade", "canon_fusion"] and slot >= 0 and slot < weapons.size():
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
	return SHOP_SYS.shop_max_tier_for_rank(player_rank)


static func shop_tier_chances(player_rank: int, luck: int, mode: String = DIFFICULTY.STANDARD) -> Array[float]:
	return SHOP_SYS.shop_tier_chances(player_rank, luck, mode)


func _roll_shop_tier(player_rank: int, luck: int) -> int:
	return SHOP_SYS.roll_shop_tier(self, player_rank, luck)


func roll_shop(is_reroll: bool = false, boss_harvest: bool = false) -> void:
	SHOP_SYS.roll_shop(self, is_reroll, boss_harvest)


func _pick_featured_offer(player_rank: int, luck: int, luck_factor: float, main_p: String, km_gaps: Dictionary) -> Dictionary:
	return SHOP_SYS.pick_featured_offer(self, player_rank, luck, luck_factor, main_p, km_gaps)


func _build_weapon_offer(chosen: Dictionary, tier: int) -> Dictionary:
	return SHOP_SYS.build_weapon_offer(self, chosen, tier)


func _build_item_offer(chosen: Dictionary, luck_factor: float) -> Dictionary:
	return SHOP_SYS.build_item_offer(self, chosen, luck_factor)


func _pick_shop_weapon(player_rank: int, luck: int, main_p: String, replace_rate: float, attack_only := false, km_gaps: Dictionary = {}) -> Dictionary:
	return SHOP_SYS.pick_shop_weapon(self, player_rank, luck, main_p, replace_rate, attack_only, km_gaps)


func _pick_shop_item(player_rank: int, luck: int, luck_factor: float, main_p: String, replace_rate: float, km_gaps: Dictionary = {}) -> Dictionary:
	return SHOP_SYS.pick_shop_item(self, player_rank, luck, luck_factor, main_p, replace_rate, km_gaps)


func shang_market_offers() -> Array:
	return SHOP_SYS.shang_market_offers(self)


func buy_shang_offer(iid: String) -> Dictionary:
	return SHOP_SYS.buy_shang_offer(self, iid)


func reroll_cost() -> int:
	return 0 if free_rerolls > 0 else (2 + reroll_count * 2 + int(wave / 5))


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
	return SHOP_SYS.shop_offer_status(self, off)


func shop_weapon_timing(off: Dictionary, status: Dictionary, stats: Dictionary) -> Dictionary:
	return SHOP_SYS.shop_weapon_timing(self, off, status, stats)


func buy_offer(slot: int) -> Dictionary:
	return SHOP_SYS.buy_offer(self, slot)


func sell_weapon(slot: int) -> Dictionary:
	return SLOTS.sell_weapon(self, slot)


func combine_weapon_slot(slot: int) -> Dictionary:
	return SLOTS.combine_weapon_slot(self, slot)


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


const CULTIVATION_COST := 12
const CULTIVATION_GAIN := 0.35
const ESSENCE_RESTORE_COST := 10
const ESSENCE_RESTORE_GAIN := 100.0


func can_push_cultivation() -> bool:
	return not bool(cult.get("shop_cultivation_push_wave", false)) and gold >= CULTIVATION_COST and not CULT_V2.is_peak_complete(cult)


func shop_push_cultivation() -> bool:
	if not can_push_cultivation():
		return false
	gold -= CULTIVATION_COST
	cult["shop_cultivation_push_wave"] = true
	CULT_V2.add_xiulian(cult, float(cult["xiulian_target"]) * CULTIVATION_GAIN)
	return true


func wall_stabilization_quote() -> Dictionary:
	var cost := maxi(14, 14 * int(cult["zhuanshu"]))
	var bonus := float(cult.get("stabilize_bonus", 0.0))
	var reason := ""
	if int(cult["zhuanshu"]) >= 5:
		reason = "五转无需温壁"
	elif CULT_V2.can_breakthrough(cult):
		reason = "蓄元已满，无需再温壁"
	elif bonus >= 0.30:
		reason = "温壁增益已满"
	elif int(cult.get("stabilize_uses_wave", 0)) >= 2:
		reason = "本波已温壁两次"
	elif gold < cost:
		reason = "还缺 %d 元石" % (cost - gold)
	return {"cost": cost, "reason": reason, "after": minf(0.30, bonus + 0.10)}


func shop_stabilize_wall() -> bool:
	var quote := wall_stabilization_quote()
	if not str(quote.reason).is_empty():
		return false
	gold -= int(quote.cost)
	cult["stabilize_uses_wave"] = int(cult.get("stabilize_uses_wave", 0)) + 1
	cult["stabilize_bonus"] = float(quote.after)
	return true


func shop_buy_essence_restore() -> bool:
	var cap: float = float(cult.get("zuida_zhenyuan", 0.0))
	if float(cult.get("zhenyuan", 0.0)) >= cap - 0.1 or gold < ESSENCE_RESTORE_COST:
		return false
	gold -= ESSENCE_RESTORE_COST
	cult["zhenyuan"] = minf(cap, float(cult["zhenyuan"]) + ESSENCE_RESTORE_GAIN)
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
	return ECON.rough_grade(self, id)


func make_rough_stone(grade_id: String = "mixed") -> Dictionary:
	return ECON.make_rough_stone(self, grade_id)


func make_mine_rough_stone() -> Dictionary:
	return ECON.make_mine_rough_stone(self)


func buy_rough_stone(grade_id: String = "mixed") -> Dictionary:
	return ECON.buy_rough_stone(self, grade_id)


func open_rough_stone() -> Dictionary:
	return ECON.open_rough_stone(self)


func sell_rough_stone() -> Dictionary:
	return ECON.sell_rough_stone(self)


func reset_wave_combat_counters() -> void:
	wave_kills = 0
	ref_marks_wave = 0
	wave_damage_paths = {}
	for kid in km_cooldowns.keys():
		km_cooldowns[kid] = 0.0


func start_wave_prep() -> void:
	ECON.start_wave_prep(self)


func gu_upkeep_cost() -> int:
	return ECON.gu_upkeep_cost(self)


func settle_gu_upkeep() -> bool:
	return ECON.settle_gu_upkeep(self)


func finish_wave(sim_summary: Dictionary = {}) -> Dictionary:
	return ECON.finish_wave(self, sim_summary)


func gain_xp(amount: float) -> void:
	xp += amount
	while xp >= xp_next:
		xp -= xp_next
		level += 1
		pending_levelups += 1
		insight_pending_levels += 1
		xp_next = float(round(25.0 + float(level) * 20.0 + pow(float(level), 1.42) * 5.0))


func wave_duration() -> float:
	return ECON.wave_duration(self)


func add_log(line: String) -> void:
	log.append(line)
	if log.size() > 28:
		log.remove_at(0)


func snapshot() -> Dictionary:
	return SERIALIZER.snapshot(self)


func restore(raw: Variant, in_wave := false) -> bool:
	return SERIALIZER.restore(self, raw, in_wave)
