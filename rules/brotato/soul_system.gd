extends RefCounted

const MAX_SOUL_V2 := 6000.0
const MAX_WAVE_CAPTURES := 20
const MAX_SHOP_OPS_V2 := 2
const NOURISH_PRICE_V2 := 14
const NOURISH_GUTS_PRICE_V2 := 10
const NOURISH_GAIN_V2 := 22.0
const NOURISH_GUTS_GAIN_V2 := 32.0
const REFINE_PRICE_V2 := 18
const REFINE_IMPURITY_REDUCTION_V2 := 25.0
const REFINE_RAW_INJURY_V2 := 14.0
const SOOTHE_PRICE_V2 := 16
const SOOTHE_HEAL_V2 := 35.0
const INJURY_THRESHOLD := 60.0
const INJURY_DAMAGE_PENALTY := 15

const TIERS := [
	{"name": "常人魂", "min": 0.0, "max_hp": 0, "pct": 0, "resist": 0.00, "summon_cap": 1, "portrait": 0},
	{"name": "十人魂", "min": 100.0, "max_hp": 2, "pct": 3, "resist": 0.15, "summon_cap": 1, "portrait": 1},
	{"name": "百人魂", "min": 300.0, "max_hp": 4, "pct": 6, "resist": 0.28, "summon_cap": 2, "portrait": 2},
	{"name": "千人魂", "min": 700.0, "max_hp": 6, "pct": 10, "resist": 0.42, "summon_cap": 2, "portrait": 3},
	{"name": "万人魂", "min": 1400.0, "max_hp": 9, "pct": 15, "resist": 0.56, "summon_cap": 3, "portrait": 4},
	{"name": "十万人魂", "min": 2500.0, "max_hp": 12, "pct": 21, "resist": 0.70, "summon_cap": 3, "portrait": 5},
	{"name": "百万人魂", "min": 4200.0, "max_hp": 16, "pct": 28, "resist": 0.85, "summon_cap": 4, "portrait": 6}
]


static func new_soul() -> Dictionary:
	return {
		"value": 10.0,
		"injury": 0.0,
		"impurity": 0.0,
		"wave_captures": 0,
		"shop_ops_wave": 0,
		"shop_used_types": [],
		"last_wave_gain": 0.0,
		"total_haunted_kills": 0
	}


static func get_tier_index(val: float) -> int:
	for i in range(TIERS.size() - 1, 0, -1):
		if val >= float(TIERS[i]["min"]):
			return i
	return 0


static func get_tier(val: float) -> Dictionary:
	var idx := get_tier_index(val)
	var d: Dictionary = (TIERS[idx] as Dictionary).duplicate()
	d["index"] = idx
	d["next_min"] = float(TIERS[idx + 1]["min"]) if idx + 1 < TIERS.size() else MAX_SOUL_V2
	return d


static func is_injured(soul: Dictionary) -> bool:
	return float(soul.get("injury", 0.0)) >= INJURY_THRESHOLD


static func injury_label(soul: Dictionary) -> String:
	var injury := float(soul.get("injury", 0.0))
	# Resistance can leave a fraction just below the threshold. Never round it into a heavy injury.
	if injury < INJURY_THRESHOLD and injury >= INJURY_THRESHOLD - 0.05:
		return "<%.0f%%" % INJURY_THRESHOLD
	return "%.1f%%" % injury


static func impurity_efficiency(impurity: float) -> float:
	if impurity > 60.0:
		return 0.50
	if impurity > 30.0:
		return 0.75
	return 1.00


static func get_portrait_path(soul: Dictionary) -> String:
	if is_injured(soul):
		return "res://art/mod/soul_spirits/soul_spirit_injured.png"
	var idx := clampi(int(get_tier(float(soul.get("value", 10.0)))["portrait"]), 0, 6)
	return "res://art/mod/soul_spirits/soul_spirit_%d.png" % idx


static func wave_capture_gain(soul: Dictionary, double_zone: bool = false) -> float:
	var val: float = float(soul.get("value", 10.0))
	var base := 3.0
	if val >= 2500.0:
		base = 1.0
	elif val >= 1400.0:
		base = 2.0
	return base * (2.0 if double_zone else 1.0)


static func record_wave_capture(soul: Dictionary, double_zone: bool = false) -> void:
	if int(soul.get("wave_captures", 0)) >= MAX_WAVE_CAPTURES:
		return
	soul["wave_captures"] = int(soul.get("wave_captures", 0)) + 1
	soul["total_haunted_kills"] = int(soul.get("total_haunted_kills", 0)) + 1
	add_soul_gain(soul, wave_capture_gain(soul, double_zone))


static func add_soul_gain(soul: Dictionary, raw_amount: float, add_impurity: bool = true) -> Dictionary:
	if raw_amount <= 0.0:
		return {"gained": 0.0}
	var eff := impurity_efficiency(float(soul.get("impurity", 0.0)))
	var actual := floorf(raw_amount * eff)
	var before: float = float(soul.get("value", 10.0))
	var after: float = minf(MAX_SOUL_V2, before + actual)
	var gained: float = maxf(0.0, after - before)
	soul["value"] = after
	if add_impurity and gained > 0.0:
		soul["impurity"] = minf(100.0, float(soul.get("impurity", 0.0)) + ceilf(gained / 5.0))
	return {
		"gained": gained,
		"before_tier": get_tier_index(before),
		"after_tier": get_tier_index(after),
		"upgraded": get_tier_index(after) > get_tier_index(before)
	}


static func add_injury(soul: Dictionary, raw_injury: float) -> float:
	if raw_injury <= 0.0:
		return 0.0
	var resist: float = float(get_tier(float(soul.get("value", 10.0)))["resist"])
	var actual: float = raw_injury * (1.0 - resist)
	soul["injury"] = clampf(float(soul.get("injury", 0.0)) + actual, 0.0, 100.0)
	return actual


static func heal_injury(soul: Dictionary, amount: float) -> float:
	var before: float = float(soul.get("injury", 0.0))
	var after: float = maxf(0.0, before - amount)
	soul["injury"] = after
	return before - after


static func preview_nourish(soul: Dictionary, has_guts_gu: bool) -> Dictionary:
	var ops_used: int = int(soul.get("shop_ops_wave", 0))
	var used_types: Array = soul.get("shop_used_types", [])
	var price: int = NOURISH_GUTS_PRICE_V2 if has_guts_gu else NOURISH_PRICE_V2
	var raw: float = NOURISH_GUTS_GAIN_V2 if has_guts_gu else NOURISH_GAIN_V2
	var eff := impurity_efficiency(float(soul.get("impurity", 0.0)))
	var gain := floorf(raw * eff)
	var reason := ""
	if ops_used >= MAX_SHOP_OPS_V2:
		reason = "本波魂修已达2次上限"
	elif used_types.has("nourish"):
		reason = "本波已凝炼壮魂"
	elif float(soul.get("value", 10.0)) >= MAX_SOUL_V2:
		reason = "已达百万人魂巅峰"
	return {"ok": reason == "", "reason": reason, "price": price, "raw": raw, "eff": eff, "gain": gain}


static func preview_refine(soul: Dictionary) -> Dictionary:
	var ops_used: int = int(soul.get("shop_ops_wave", 0))
	var used_types: Array = soul.get("shop_used_types", [])
	var reason := ""
	if ops_used >= MAX_SHOP_OPS_V2:
		reason = "本波魂修已达2次上限"
	elif used_types.has("refine"):
		reason = "本波已澄魂祛杂"
	elif float(soul.get("impurity", 0.0)) <= 0.1:
		reason = "魂魄澄澈无杂"
	elif is_injured(soul):
		reason = "魂伤沉重，需先养魂安魄"
	return {"ok": reason == "", "reason": reason, "price": REFINE_PRICE_V2}


static func preview_soothe(soul: Dictionary) -> Dictionary:
	var ops_used: int = int(soul.get("shop_ops_wave", 0))
	var used_types: Array = soul.get("shop_used_types", [])
	var reason := ""
	if ops_used >= MAX_SHOP_OPS_V2:
		reason = "本波魂修已达2次上限"
	elif used_types.has("soothe"):
		reason = "本波已养魂安魄"
	elif float(soul.get("injury", 0.0)) <= 0.1:
		reason = "魂魄无伤"
	return {"ok": reason == "", "reason": reason, "price": SOOTHE_PRICE_V2}


static func shop_nourish(soul: Dictionary, has_guts_gu: bool) -> Dictionary:
	var prev := preview_nourish(soul, has_guts_gu)
	if not bool(prev["ok"]):
		return {"ok": false, "reason": prev["reason"]}
	soul["shop_ops_wave"] = int(soul.get("shop_ops_wave", 0)) + 1
	(soul["shop_used_types"] as Array).append("nourish")
	var res := add_soul_gain(soul, float(prev["raw"]), true)
	res["ok"] = true
	res["price"] = int(prev["price"])
	return res


static func shop_refine_impurity(soul: Dictionary) -> Dictionary:
	var prev := preview_refine(soul)
	if not bool(prev["ok"]):
		return {"ok": false, "reason": prev["reason"]}
	soul["shop_ops_wave"] = int(soul.get("shop_ops_wave", 0)) + 1
	(soul["shop_used_types"] as Array).append("refine")
	soul["impurity"] = maxf(0.0, float(soul.get("impurity", 0.0)) - REFINE_IMPURITY_REDUCTION_V2)
	soul["injury"] = minf(100.0, float(soul.get("injury", 0.0)) + REFINE_RAW_INJURY_V2)
	return {"ok": true, "price": REFINE_PRICE_V2}


static func shop_soothe(soul: Dictionary) -> Dictionary:
	var prev := preview_soothe(soul)
	if not bool(prev["ok"]):
		return {"ok": false, "reason": prev["reason"]}
	soul["shop_ops_wave"] = int(soul.get("shop_ops_wave", 0)) + 1
	(soul["shop_used_types"] as Array).append("soothe")
	var healed := heal_injury(soul, SOOTHE_HEAL_V2)
	return {"ok": true, "price": SOOTHE_PRICE_V2, "healed": healed}


static func start_new_wave(soul: Dictionary) -> void:
	soul["wave_captures"] = 0
	soul["shop_ops_wave"] = 0
	soul["shop_used_types"] = []
