extends RefCounted

# Old saves store a linear array. New canvas recipes store Gu, arrows and
# layout only. Never load damage, timing or derived reactions from a recipe.
const GRAPH = preload("res://rules/brotato/weave_graph.gd")
const CUSTOM = preload("res://rules/brotato/custom_km_builder.gd")
const SLOTS := 3
const MAX_LENGTH := 6
const BEAT := 0.32
const REPEAT_DELAY := 0.16
const REPEAT_POWER := 0.65
const TRIGGER_WINDOW := 4.0
const TRIGGER_POWER := 1.4
const TIMEOUT_POWER := 0.7
const TRIGGERS := {
	"item_ri_space_focus_gu": "冲刺", "item_ri_phantom_support_gu": "冲刺",
	"item_ri_enslavement_focus_gu": "击杀", "item_ri_theft_support_gu": "击杀",
}
const OPERATORS := {
	"item_ri_sword_haste_gu": "连催", "item_ri_sword_heart_gu": "并催",
	"item_ri_time_support_gu": "连催", "item_ri_sound_support_gu": "连催",
	"item_ri_wisdom_support_gu": "连催", "item_ri_rule_two_gu": "连催",
	"item_ri_space_support_gu": "并催", "item_ri_formation_support_gu": "并催",
	"item_ri_human_support_gu": "并催", "item_ri_cloud_support_gu": "并催",
}
const SUMMONERS := ["weapon_ri_enslavement_wolf", "item_ri_soul_beast_command_gu_proto"]
const ACTIVE := ["攻伐", "召唤", "控场"]
const FORMS := {
	"爆": {"name": "落星", "range": 360.0, "radius": 155.0, "power": 1.10},
	"环": {"name": "震环", "range": 0.0, "radius": 230.0, "power": 1.00},
	"斩": {"name": "贯虹", "range": 460.0, "radius": 140.0, "power": 1.45},
	"阵": {"name": "叠阵", "range": 310.0, "radius": 150.0, "power": 0.72},
}
const GU_FORMS := {
	"weapon_ri_blade_gu": "环", "weapon_ri_flying_sword": "爆",
	"weapon_ri_bone_spear": "斩", "weapon_ri_dark_edge": "斩",
	"weapon_ri_earth_dragon": "爆", "weapon_ri_formation_pin": "阵",
	"weapon_ri_flying_leaf_gu": "斩", "weapon_ri_moon_radiance": "爆",
	"weapon_ri_phantom_lance": "斩", "weapon_ri_refinement_furnace": "阵",
	"weapon_ri_spiral_water_arrow": "斩", "weapon_ri_star_light": "阵",
	"weapon_ri_thunder_burst": "爆", "weapon_ri_transformation_tiger": "斩",
	"weapon_ri_water_surge": "阵", "weapon_ri_sword_split_light": "阵",
}
const RANK_THREE := {"斩": "贯穿两敌后追斩 50%", "爆": "击杀再爆 60%", "阵": "额外震击一次", "环": "清除环内敌弹"}

const PATH_NATURE := {
	"flame": "炎", "refinement": "炎",
	"ice": "霜", "cloud": "霜", "dream": "霜",
	"lightning": "雷", "light": "雷", "star": "雷",
	"water": "潮", "wood": "潮", "qi": "潮",
	"sword": "锋", "blade": "锋", "metal": "锋", "moon": "锋",
	"strength": "力", "transformation": "力", "human": "力", "enslavement": "力",
	"earth": "壁", "bone": "壁", "formation": "壁", "rule": "壁",
	"poison": "蚀", "blood": "蚀", "dark": "蚀",
	"soul": "影", "shadow": "影", "phantom": "影",
	"wind": "风", "space": "风",
	"time": "音", "sound": "音", "wisdom": "音", "information": "音",
	"food": "元", "luck": "元", "theft": "元", "heaven": "元", "general": "元",
}

# Individual Gu can have a different nature from others on the same path.
const GU_NATURE := {
	"item_ri_sword_reach_gu": "风", "item_ri_sword_might_gu": "力",
	"item_ri_sword_intent_gu": "音", "item_ri_sword_nurture_gu": "元",
	"item_ri_sword_scabbard": "壁", "item_ri_sword_sword_coat_gu": "壁",
	"item_ri_arm_bone_wings_gu": "风", "item_ri_iron_skin_gu": "壁",
	"item_ri_soul_armor_gu": "壁", "item_ri_lightning_wing_gu": "风",
	"item_ri_wood_armor_gu": "壁", "item_ri_self_reliance_gu": "影",
	"item_ri_strength_qi_gu": "力", "item_ri_wind_qi_gu": "风",
	"item_ri_blood_strength_gu": "力", "item_ri_little_light_gu": "元",
	"item_ri_fierce_wind_gu": "风", "weapon_ri_blood_moon": "蚀",
}

# [attack form, effect on the initial strike, additive effects]
const NATURES := {
	"炎": ["爆", "灼烧 2 秒", {"burn": 0.16}],
	"霜": ["阵", "减速 40% 持续 2 秒", {"slow": 0.40}],
	"雷": ["斩", "跳电追击另一敌", {"chain": 1}],
	"潮": ["环", "命中回 12 体力", {"stamina": 12}],
	"锋": ["斩", "威力 +15%", {"power": 0.15}],
	"力": ["环", "击退敌人", {"push": 210}],
	"壁": ["环", "清除身边敌弹", {"clear": 190}],
	"蚀": ["阵", "叠加 1 层毒", {"poison": 1}],
	"影": ["爆", "命中回 2 气血", {"heal": 2}],
	"风": ["斩", "范围 +20%", {"size": 0.20}],
	"音": ["阵", "延迟回响 40%", {"echo": 0.40}],
	"元": ["爆", "耗元 −20%", {"save": 0.20}],
}

# An unordered pair grants its effect once, even with a second copy of a nature.
const LINKS := {
	"炎霜": ["冰火相激", "半秒后再爆 65%", {"echo": 0.65}],
	"炎风": ["风助火势", "灼烧伤害翻倍", {"burn": 0.16}],
	"炎蚀": ["焚毒", "再叠 1 层毒", {"poison": 1}],
	"炎潮": ["沸海", "范围 +25%", {"size": 0.25}],
	"炎力": ["火山崩", "威力 +25%", {"power": 0.25}],
	"霜潮": ["凝江", "减速增至 70%", {"slow": 0.30}],
	"霜锋": ["碎冰", "追加 50% 裂爆", {"echo": 0.50}],
	"霜壁": ["冰垒", "清弹半径 +140", {"clear": 140}],
	"雷潮": ["水雷相引", "跳电多追 3 敌", {"chain": 3}],
	"雷锋": ["天雷引剑", "跳电多追 2 敌", {"chain": 2}],
	"雷风": ["迅雷", "冷却 −20%", {"haste": 0.20}],
	"雷音": ["雷音震荡", "回响威力 +45%", {"echo": 0.45}],
	"锋风": ["御风破阵", "威力 +20%", {"power": 0.20}],
	"锋力": ["摧山", "击退力翻倍", {"push": 210}],
	"锋影": ["影刃", "追加 45% 影击", {"echo": 0.45}],
	"锋壁": ["剑衣护体", "命中回 3 气血", {"heal": 3}],
	"力壁": ["不动如山", "命中多回 20 体力", {"stamina": 20}],
	"力潮": ["排山倒海", "范围 +25%", {"size": 0.25}],
	"蚀影": ["噬魂", "命中多回 3 气血", {"heal": 3}],
	"蚀风": ["瘴风", "范围 +25%", {"size": 0.25}],
	"音影": ["百鬼夜行", "回响威力 +40%", {"echo": 0.40}],
	"音元": ["余音绕梁", "冷却 −20%", {"haste": 0.20}],
	"潮元": ["源远流长", "耗元再减 15%", {"save": 0.15}],
	"壁元": ["固本培元", "命中回 4 气血", {"heal": 4}],
}
const TRIADS := {
	"炎霜雷": ["三劫齐临", "雷击多追 3 敌", {"chain": 3}],
	"锋风音": ["万刃归宗", "回响威力 +60%", {"echo": 0.60}],
	"潮壁元": ["生生不息", "冷却 −25%", {"haste": 0.25}],
	"蚀影炎": ["幽火蚀骨", "直接叠满 3 层毒", {"poison": 1}],
}
const SAME_PATH := ["同道共鸣", "冷却 −18%", {"haste": 0.18}]
const SAME_NATURE := ["叠印", "同蛊性合一，威力 +20%", {"power": 0.20}]


static func definition(run, id: String) -> Dictionary:
	return run.defs.weapons_by_id.get(id, run.defs.items_by_id.get(id, {}))


static func gu_name(run, id: String) -> String:
	return str(definition(run, id).get("name", id)).get_slice("（", 0)


static func nature(run, id: String) -> String:
	return GU_NATURE.get(id, PATH_NATURE.get(definition(run, id).get("path", ""), ""))


static func capacity(run) -> int:
	var rank := int(run.cult.get("zhuanshu", 1))
	return 6 if rank >= 4 else (5 if rank >= 2 else 4)


static func role(run, id: String) -> String:
	if OPERATORS.has(id):
		return OPERATORS[id]
	if TRIGGERS.has(id):
		return "伏招"
	if id in SUMMONERS:
		return "召唤"
	if run.defs.weapons_by_id.has(id):
		match run.weapon_role(id):
			"control": return "控场"
			"attack": return "攻伐"
	return "常驻" if nature(run, id) == "元" else "增幅"


static func form_for(run, id: String) -> String:
	if role(run, id) == "控场":
		return "环" if definition(run, id).get("self", false) else "爆"
	return GU_FORMS.get(id, NATURES[nature(run, id)][0])


static func badge(run, id: String) -> String:
	var kind := role(run, id)
	if kind == "伏招":
		return "伏招 · " + TRIGGERS[id]
	if OPERATORS.has(id):
		return kind + (" · 再击" if kind == "连催" else " · 齐发")
	return kind + " · " + nature(run, id)


static func eligible(run, id: String) -> bool:
	if run.defs.weapons_by_id.has(id):
		return true
	if not run.defs.items_by_id.has(id) or id == "item_ri_eternal_aperture_gu" or run.defs.items_by_id[id].get("cosmetic", false):
		return false
	# Brewing ingredients are not Gu. The five ranks of liquor worm are.
	return not id.begins_with("item_ri_liquor_") or id.begins_with("item_ri_liquor_worm_")


static func valid_ids(run, ids: Variant) -> bool:
	if not ids is Array or ids.size() > MAX_LENGTH:
		return false
	for i in ids.size():
		if not ids[i] is String or not eligible(run, ids[i]) or ids.find(ids[i]) != i:
			return false
	return true


static func copy_recipe(recipe: Variant) -> Variant:
	return GRAPH.copy_recipe(recipe) if recipe is Dictionary else recipe.duplicate()


# Combat signatures deliberately collapse equivalent actions. The book
# keeps different Gu and wiring, ignoring only layout and wire drawing order.
static func recipe_key(recipe: Variant) -> Array:
	if recipe is Array:
		return recipe
	var edges: Array = recipe.edges.duplicate()
	edges.sort_custom(func(a, b): return a[1] < b[1] if a[0] == b[0] else a[0] < b[0])
	return [recipe.ids, edges]


static func restore_recipes(run, raw: Variant) -> Array:
	var result := [[], [], []]
	var seen := {}
	if raw is Array:
		for i in mini(raw.size(), SLOTS):
			if not raw[i] is Array and not raw[i] is Dictionary:
				continue
			var plan := build(run, i, raw[i])
			if plan.error == "" and not seen.has(plan.signature):
				result[i] = copy_recipe(raw[i])
				seen[plan.signature] = true
	return result


static func restore_reserve(run, raw: Variant) -> Array:
	var result := []
	if raw is Array:
		var seen := {}
		for recipe in run.custom_recipes:
			seen[recipe_key(recipe)] = true
		for entry in raw:
			if not entry is Dictionary:
				continue
			# Recompile to validate structure. Missing Gu or insufficient soul
			# only prevent equipping; they must not erase a saved formula.
			var plan := build(run, 0, entry.get("recipe"))
			if plan.error != "":
				continue
			var key := recipe_key(entry.recipe)
			if seen.has(key):
				continue
			var mastery := 0
			if entry.recipe is Dictionary and entry.get("mastery") is int:
				mastery = maxi(0, entry.mastery)
			result.append({"recipe": copy_recipe(entry.recipe), "mastery": mastery})
			seen[key] = true
	return result


static func availability(run, id: String) -> String:
	if run.defs.weapons_by_id.has(id):
		var equipped := false
		for i in run.weapons.size():
			if run.weapons[i].id == id:
				equipped = true
				if run.can_activate_weapon(i):
					return ""
		if equipped:
			return "休眠或转数不足"
		return "须装配" if int(run.items.get(id, 0)) > 0 else "未装配"
	return "" if int(run.items.get(id, 0)) > 0 else "未持有"


static func requirements_blocker(run, plan: Dictionary) -> String:
	if plan.error != "":
		return plan.error
	for id in plan.ids:
		var status := availability(run, id)
		if status != "":
			return gu_name(run, id) + " · " + status
	if plan.get("graph", false):
		return GRAPH.restriction(run, plan)
	return ""


static func equivalent_slot(run, plan: Dictionary, skip := -1) -> int:
	for i in SLOTS:
		if i != skip and not run.custom_recipes[i].is_empty():
			if build(run, i, run.custom_recipes[i]).signature == plan.signature:
				return i
	return -1


static func save_blocker(run, plan: Dictionary) -> String:
	var reason := requirements_blocker(run, plan)
	if reason != "":
		return reason
	var other := equivalent_slot(run, plan, plan.slot)
	return "与第 %d 式的出手和增幅相同" % (other + 1) if other >= 0 else ""


static func links_for(run, ids: Array) -> Array:
	var paths := {}
	var types: Array[String] = []
	var links := []
	for id in ids:
		if id == "":
			continue
		var path: String = definition(run, id).path
		var tag := nature(run, id)
		if paths.has(path) and not links.has(SAME_PATH):
			links.append(SAME_PATH)
		paths[path] = true
		if tag in types:
			if not links.has(SAME_NATURE):
				links.append(SAME_NATURE)
			continue
		for prev in types:
			var pair := prev + tag if LINKS.has(prev + tag) else tag + prev
			if LINKS.has(pair):
				links.append(LINKS[pair])
		types.append(tag)
	if types.size() >= 3:
		for key in TRIADS:
			if key[0] in types and key[1] in types and key[2] in types:
				links.append(TRIADS[key])
	return links


static func _add(effects: Dictionary, mods: Dictionary) -> void:
	for key in mods:
		effects[key] = effects.get(key, 0) + mods[key]


static func make_step(run, id: String, sources: Array, parents: Array) -> Dictionary:
	var core := definition(run, id)
	var shape := form_for(run, id)
	var form: Dictionary = FORMS[shape]
	var effects := {}
	var seen := {}
	var contributors := sources + [id] + parents
	for contributor in contributors:
		var tag := nature(run, contributor)
		if not seen.has(tag):
			_add(effects, NATURES[tag][2])
			seen[tag] = true
	var links := links_for(run, contributors)
	for link in links:
		_add(effects, link[2])
	var size_mult := 1.0 + float(effects.get("size", 0.0))
	return {
		"gu": id, "sources": sources.duplicate(), "parents": parents.duplicate(),
		"previous": parents.front() if not parents.is_empty() else "", "path": core.path,
		"shape": shape, "effects": effects, "links": links,
		"range": float(form.range) * size_mult, "radius": float(form.radius) * size_mult,
		"power": float(form.power) * (1.0 + float(effects.get("power", 0.0))),
	}


static func usable_rank(run, id: String) -> int:
	var slot := CUSTOM.best_slot_for(run, id, true)
	return run.get_weapon_gu_rank(run.weapons[slot]) if slot >= 0 else 1


# Compile once per edit or inventory change. Operators only consume upcoming
# attacks, so even nested combinations have a fixed, bounded number of hits.
static func build(run, slot: int, recipe: Variant) -> Dictionary:
	var plan := {"slot": slot, "ids": [], "steps": [], "signature": [],
		"required_gu": [], "error": "", "essence_cost": 0.0, "tail": 0.0, "cooldown": 0.0}
	if recipe is Dictionary:
		return GRAPH.compile_graph(run, plan, recipe)
	var ids: Array = recipe if recipe is Array else []
	if slot < 0 or slot >= SLOTS or not valid_ids(run, ids):
		plan.error = "蛊序无效，不能重复使用同种蛊"
		return plan
	plan.ids = ids.duplicate()
	var globals := []
	for id in ids:
		plan.required_gu.append({"gu_id": id, "count": 1})
		if role(run, id) == "常驻":
			globals.append(id)
	var sources := globals.duplicate()
	var trigger := ""
	var previous := ""
	var repeat_next := false
	var simultaneous := 0
	var last_buff := -1
	var last_attack := -1
	var haste := 0.0
	var at := 0.0
	for i in ids.size():
		var id: String = ids[i]
		match role(run, id):
			"常驻":
				continue
			"增幅":
				sources.append(id)
				last_buff = i
				continue
			"伏招":
				if trigger != "":
					plan.error = "一式只能设一道伏招"
				elif previous == "" or last_attack < last_buff or repeat_next or simultaneous > 0:
					plan.error = "伏招左侧须先完成一次出手，增幅和催法不能跨段"
				trigger = TRIGGERS[id]
				sources = globals.duplicate()
				previous = ""
				repeat_next = false
				simultaneous = 0
				at = 0.0
				continue
			"连催":
				if repeat_next:
					plan.error = "两只连催蛊之间需要一次出手"
				repeat_next = true
				continue
			"并催":
				if simultaneous > 0:
					plan.error = "上一组并催还缺出手蛊"
				simultaneous = 2
				continue
		var step := make_step(run, id, sources, [previous] if previous != "" else [])
		# Preserve the original balance for pre-canvas saves only.
		var core := definition(run, id)
		var base := float(core.tiers[0].get("damage", 0)) if core.has("tiers") else 6.0
		step.damage = 22.0 + minf(18, base) + 6.0 * sources.size()
		step.scaling = {"stat_elemental_damage": 1.0}
		if core.has("tiers") and not core.tiers[0].get("scaling", []).is_empty():
			step.scaling.clear()
			for pair in core.tiers[0].scaling:
				step.scaling[pair[0]] = float(pair[1])
		if previous != "" and simultaneous != 1:
			at += BEAT
		step.index = i
		step.at = at
		step.trigger = trigger
		step.repeat = repeat_next
		step.parallel = simultaneous > 0
		var cost := 30.0 + (sources.size() - globals.size()) * 9.0 + (4.0 if step.parallel else 0.0)
		step.cost = cost * (1.45 if repeat_next else 1.0) * (1.0 - float(step.effects.get("save", 0.0)))
		plan.essence_cost += step.cost
		if trigger == "":
			plan.tail = maxf(plan.tail, at + (REPEAT_DELAY if repeat_next else 0.0))
		haste = maxf(haste, float(step.effects.get("haste", 0.0)))
		plan.steps.append(step)
		var applied := sources.duplicate()
		applied.sort()
		plan.signature.append([id, applied, at, repeat_next, trigger])
		last_attack = i
		previous = id
		repeat_next = false
		simultaneous = maxi(0, simultaneous - 1)
	if ids.size() > capacity(run):
		plan.error = "当前修为只能编入 %d 只蛊" % capacity(run)
	elif last_attack < 0:
		plan.error = "请加入攻伐、召唤或控场蛊"
	elif trigger != "" and previous == "":
		plan.error = "伏招右侧还需一次出手"
	elif repeat_next:
		plan.error = "连催右侧还需一次出手"
	elif simultaneous > 0:
		plan.error = "并催右侧还缺 %d 次出手" % simultaneous
	elif last_buff > last_attack:
		plan.error = "增幅只向右生效，请移到出手蛊之前"
	elif ids.size() < 2:
		plan.error = "至少用两种蛊组成杀招"
	name_plan(run, plan, trigger)
	if not plan.steps.is_empty():
		plan.cooldown = (5.0 + 0.85 * ids.size() + plan.steps.size()) * (1.0 - minf(haste, 0.45))
	return plan


static func name_plan(run, plan: Dictionary, trigger: String) -> void:
	if not plan.steps.is_empty():
		var first: Dictionary = plan.steps[0]
		var last: Dictionary = plan.steps.back()
		var stem := gu_name(run, first.gu).trim_suffix("蛊").left(2)
		var suffix := nature(run, plan.ids[0]) + str(last.shape)
		if trigger != "":
			suffix = "踏影" if trigger == "冲刺" else "追魂"
		elif plan.steps.size() > 1:
			suffix = gu_name(run, last.gu).trim_suffix("蛊").left(2)
		elif first.repeat:
			suffix = "叠催"
		var move_name := stem + suffix
		for triad in TRIADS.values():
			if last.links.has(triad):
				move_name = triad[0]
				break
		plan.merge({"id": "woven_%d" % plan.slot, "name": move_name, "path": first.path,
			"woven": true, "icon": definition(run, first.gu).icon, "range": first.range,
			"radius": first.radius})
