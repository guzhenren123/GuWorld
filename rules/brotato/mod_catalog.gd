extends RefCounted

const ROOT := "res://content/mod/"

const STAT_LABELS := {
	"stat_max_hp": "气血上限",
	"stat_hp_regeneration": "生机回转",
	"stat_lifesteal": "汲血疗伤",
	"stat_percent_damage": "杀伐威能",
	"stat_melee_damage": "肉身力量",
	"stat_ranged_damage": "隔空攻伐",
	"stat_elemental_damage": "术法威能",
	"stat_attack_speed": "催蛊速度",
	"stat_crit_chance": "要害洞察",
	"stat_engineering": "阵道威能",
	"stat_range": "攻伐距离",
	"stat_armor": "肉身体魄",
	"stat_dodge": "避伤几率",
	"stat_speed": "腾挪速度",
	"stat_luck": "气运",
	"stat_harvesting": "战利收益",
	"pickup_range": "拾取范围",
}

const TIER_COLORS := [
	Color("cfd8dc"), # 1阶 凡
	Color("6ec6ff"), # 2阶 灵
	Color("ce93d8"), # 3阶 珍
	Color("ff6e6e"), # 4阶 绝
]
const TIER_NAMES := ["一阶", "二阶", "三阶", "四阶"]

var loaded := false
var characters := []
var characters_by_id := {}
var weapons := []
var weapons_by_id := {}
var items := []
var items_by_id := {}
var killer_moves := []
var arenas := []
var arenas_by_id := {}
var recipes := []
var paths := {}
var control_gu := {}

func _load_json(name: String) -> Variant:
	var path := ROOT + name + ".json"
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func load_all() -> bool:
	if loaded:
		return true
	var c_raw: Variant = _load_json("characters")
	var w_raw: Variant = _load_json("weapons")
	var i_raw: Variant = _load_json("items")
	var k_raw: Variant = _load_json("killer_moves")
	var a_raw: Variant = _load_json("arenas")
	var r_raw: Variant = _load_json("recipes")
	var p_raw: Variant = _load_json("paths")
	var control_raw: Variant = _load_json("control_gu")
	var utility_raw: Variant = _load_json("utility_gu")
	var swords: Variant = _load_json("sword_gu")
	if not (c_raw is Array and w_raw is Array and i_raw is Array and k_raw is Array and a_raw is Array and r_raw is Array and p_raw is Dictionary and control_raw is Array and utility_raw is Dictionary):
		return false
	# Keep locally authored Gu outside the catalogs rebuilt by import_local_starter.py.
	if not swords is Dictionary or not swords.get("weapons") is Array or not swords.get("items") is Array:
		return false
	w_raw.append_array(swords.weapons)
	i_raw.append_array(swords.items)
	characters = c_raw
	for c in characters:
		characters_by_id[c.id] = c
	weapons = w_raw
	for w in weapons:
		weapons_by_id[w.id] = w
	items = i_raw
	for it in items:
		items_by_id[it.id] = it
	killer_moves = k_raw
	arenas = a_raw
	for a in arenas:
		arenas_by_id[a.id] = a
	recipes = r_raw
	paths = p_raw
	for gu in control_raw:
		var path := str(gu["path"])
		var id := "item_ri_control_" + path
		gu["id"] = id
		gu["icon"] = "res://art/mod/icons/i_item_ri_formation_support_gu.png"
		gu["kind"] = "control"
		gu["description"] = "【游戏原创】" + str(gu["description"])
		_register_utility(id, gu, gu)
		control_gu[path] = weapons_by_id[id]
	for id in utility_raw:
		var base: Dictionary = weapons_by_id.get(id, items_by_id.get(id, {}))
		if base.is_empty():
			return false
		_register_utility(str(id), base, utility_raw[id])
	loaded = not characters.is_empty() and not weapons.is_empty() and not items.is_empty()
	return loaded


func _register_utility(id: String, base: Dictionary, utility: Dictionary) -> void:
	var definition := base.duplicate(true)
	definition.merge(utility, true)
	definition["utility"] = true
	definition["can_loot"] = id != "item_ri_hidden_stone_gu"
	definition["description"] = utility["description"]
	var price := int(base.get("value", 36))
	var original: Dictionary = weapons_by_id.get(id, {})
	if original.is_empty():
		var tiers := []
		for tier in range(4):
			tiers.append({"tier": tier, "value": roundi(price * pow(1.65, tier)),
				"cooldown": float(utility["cooldown"]) * 60.0 * (1.0 - 0.07 * tier),
				"range": float(utility.get("radius", 110.0)), "damage": 0})
		definition["tiers"] = tiers
	else:
		var tiers: Array = definition["tiers"]
		for tier in range(tiers.size()):
			tiers[tier]["cooldown"] = float(utility["cooldown"]) * 60.0 * (1.0 - 0.07 * tier)
	var position := weapons.find(original) if not original.is_empty() else -1
	if position >= 0:
		weapons[position] = definition
	else:
		weapons.append(definition)
	weapons_by_id[id] = definition
	if items_by_id.has(id):
		var item: Dictionary = items_by_id[id]
		item["can_loot"] = false
		item["description"] = definition["description"]
	else:
		items_by_id[id] = definition

func path_name(path_id: String) -> String:
	var extra := {
		"general": "通用",
		"adventure_gu": "奇遇",
		"concealment": "隐道",
		"jade": "玉道",
		"strength_qi": "力气",
		"strength_support": "力道",
		"essence_bond": "真元",
	}
	if extra.has(path_id):
		return str(extra[path_id])
	var names: Dictionary = paths.get("names", {})
	return str(names.get(path_id, path_id))

func path_color(path_id: String) -> Color:
	var syn: Dictionary = paths.get("synergy", {})
	if syn.has(path_id):
		return Color(syn[path_id].get("color", "#7af9e0"))
	return Color("7af9e0")

func path_synergy(path_id: String) -> Dictionary:
	var syn: Dictionary = paths.get("synergy", {})
	return syn.get(path_id, {"stat_percent_damage": 4, "stat_attack_speed": 4})

func stat_label(key: String) -> String:
	return str(STAT_LABELS.get(key, key))
