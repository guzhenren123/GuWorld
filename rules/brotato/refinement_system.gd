extends RefCounted

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")

const MAX_EMBRYOS := 4
const ORBIT_CATEGORIES := ["weapon_upgrade", "relic", "aptitude", "canon_fusion", "liquor"]
const PROFICIENCY_CAP := 5000.0
const HUMAN_EXTRA_GOLD := 8
const HAIRY_MAIN_DESTROY_CHANCE := 0.25
const MAX_APTITUDE_USES := 4
const MAX_APTITUDE_ZHUANYUAN := 990.0

const STEP_NAMES: Array[String] = ["溶材", "融胚", "凝形", "化意", "归印"]
const AGITATION_HUMAN_START := 35.0
const AGITATION_HAIRY_START := 45.0
const AGITATION_SUB_ADD := 10.0
const AGITATION_START_CAP := 85.0
const AGITATION_PERFECT := -12.0
const AGITATION_GOOD := -4.0
const AGITATION_MISS := 18.0
const AGITATION_IMPURITY := 10.0
const AGITATION_INTERFERENCE_HC := 10.0
const AGITATION_INTERFERENCE_CASUAL := 5.0
const STEADY_COST_CASUAL := 10.0
const STEADY_COST_HARDCORE := 15.0
const IMPURITY_ARC := 0.36

const MATERIAL_KEYS: Array[String] = ["mortal", "spirit", "rare"]
const MATERIAL_NAMES := {"mortal": "凡材", "spirit": "灵材", "rare": "珍材"}
const DISMANTLE_YIELDS := {
	1: {"mortal": 1},
	2: {"mortal": 1, "spirit": 1},
	3: {"spirit": 2},
	4: {"rare": 2},
	5: {"rare": 4}
}

const SLOT_ICONS: Array[String] = [
	"res://art/mod/ui/refinement/icon_dao_material.png",
	"res://art/mod/ui/refinement/icon_embryo.png",
	"res://art/mod/ui/refinement/action_suppress_essence.png",
	"res://art/mod/ui/refinement/action_soul_guide.png",
	"res://art/mod/ui/refinement/action_heaven_borrow.png"
]


static func new_refinement() -> Dictionary:
	return {
		"materials": {"mortal": 2, "spirit": 0, "rare": 0},
		"dao_materials": {},
		"embryos": [],
		"proficiency": 0.0,
		"pity": 0.0,
		"aptitude_uses": 0,
		"caravan_buys_wave": 0,
		"dao_engrave_wave": false,
		"dao_converge_wave": false,
		"next_wave_essence_ratio": 1.0,
		"success_count": 0,
		"fail_count": 0,
		"natal_gu": {},
		"recipe_failures": {},
		"nurtured_weapons": {},
		"injured_weapons": {},
		"improved_recipes": {},
		"partial_recipes": {},
		"unlocked_recipes": []
	}


static func effective_proficiency(cult: Dictionary, ref: Dictionary) -> float:
	var ref_p := float(ref.get("proficiency", 0.0))
	var cult_p := float((cult.get("proficiency", {}) as Dictionary).get("refinement", 0.0))
	return clampf(maxf(ref_p, cult_p), 0.0, PROFICIENCY_CAP)


static func agitation_zone(agitation: float) -> String:
	if agitation >= 100.0:
		return "exploded"
	if agitation >= 80.0:
		return "critical"
	if agitation >= 40.0:
		return "fluctuate"
	return "stable"


static func agitation_zone_label(agitation: float) -> String:
	match agitation_zone(agitation):
		"exploded": return "炸炉!"
		"critical": return "危急(-25%)"
		"fluctuate": return "波动(0%)"
		_: return "稳定(+10%)"


static func agitation_chance_delta(agitation: float) -> float:
	match agitation_zone(agitation):
		"exploded": return -1.0
		"critical": return -0.25
		"fluctuate": return 0.0
		_: return 0.10


static func recompute_projected_chance(session: Dictionary) -> float:
	var ag := float(session.get("agitation", 0.0))
	var base := float(session.get("base_chance", 0.7))
	var guaranteed := bool(session.get("pity_guaranteed", false))
	var out := 1.0 if guaranteed else (0.0 if ag >= 100.0 else clampf(base + agitation_chance_delta(ag), 0.15, 0.98))
	session["current_chance"] = out
	return out


static func soul_suppress_cap(cult: Dictionary) -> int:
	var s_val := float((cult.get("soul", {}) as Dictionary).get("value", 10.0))
	var idx := SOUL.get_tier_index(s_val)
	if idx >= 3:
		return 2
	if idx >= 2:
		return 1
	return 0


static func start_new_wave(ref: Dictionary) -> void:
	ref["caravan_buys_wave"] = 0
	ref["dao_engrave_wave"] = false
	ref["dao_converge_wave"] = false


static func recover_injuries_after_battle(ref: Dictionary) -> void:
	# Light injuries only recover after an actual battle completes, never during wave prep or safe rooms.
	var inj: Dictionary = ref.get("injured_weapons", {})
	for k in inj.keys():
		var left: int = int(inj[k]) - 1
		if left <= 0:
			inj.erase(k)
		else:
			inj[k] = left


static func has_materials(ref: Dictionary, req: Dictionary) -> bool:
	var mats: Dictionary = ref.get("materials", {})
	for k in req.keys():
		if int(mats.get(str(k), 0)) < int(req[k]):
			return false
	return true


static func spend_materials(ref: Dictionary, req: Dictionary) -> bool:
	if not has_materials(ref, req):
		return false
	var mats: Dictionary = ref.get("materials", {})
	for k in req.keys():
		mats[str(k)] = maxi(0, int(mats.get(str(k), 0)) - int(req[k]))
	return true


static func add_materials(ref: Dictionary, gains: Dictionary) -> void:
	var mats: Dictionary = ref.get("materials", {})
	for k in MATERIAL_KEYS:
		var v: int = int(gains.get(k, 0))
		if v > 0:
			mats[k] = int(mats.get(k, 0)) + v


static func add_dao_material(ref: Dictionary, path_id: String, amount: int = 1) -> void:
	if path_id == "" or amount <= 0:
		return
	var d: Dictionary = ref.get("dao_materials", {})
	d[path_id] = int(d.get(path_id, 0)) + amount
	ref["dao_materials"] = d


static func dao_material_count(ref: Dictionary, path_id: String) -> int:
	if path_id == "":
		return 0
	return int((ref.get("dao_materials", {}) as Dictionary).get(path_id, 0))


static func total_dao_materials(ref: Dictionary) -> int:
	var total := 0
	var d: Dictionary = ref.get("dao_materials", {})
	for k in d.keys():
		total += int(d[k])
	return total


static func spend_dao_material(ref: Dictionary, path_id: String, amount: int = 1) -> bool:
	if dao_material_count(ref, path_id) < amount:
		return false
	var d: Dictionary = ref["dao_materials"]
	var left: int = int(d[path_id]) - amount
	if left <= 0:
		d.erase(path_id)
	else:
		d[path_id] = left
	return true


static func spend_any_dao_material(ref: Dictionary, preferred_path: String = "") -> String:
	if preferred_path != "" and spend_dao_material(ref, preferred_path, 1):
		return preferred_path
	var d: Dictionary = ref.get("dao_materials", {})
	for k in d.keys():
		var ks := str(k)
		if int(d[ks]) > 0:
			spend_dao_material(ref, ks, 1)
			return ks
	return ""


static func wave_supply(ref: Dictionary, wave: int, harvesting: int) -> Dictionary:
	var gains := {"mortal": 1, "spirit": 0, "rare": 0}
	if wave >= 12:
		gains["spirit"] = 1
		gains["rare"] = 1
	elif wave >= 6:
		gains["spirit"] = 1
	gains["mortal"] = int(gains["mortal"]) + mini(2, maxi(0, harvesting / 30))
	add_materials(ref, gains)
	return gains


static func get_dismantle_yield(gu_rank: int, refinement_marks: int) -> Dictionary:
	var g: Dictionary = (DISMANTLE_YIELDS.get(clampi(gu_rank, 1, 5), {"mortal": 1}) as Dictionary).duplicate()
	if refinement_marks >= 75:
		var core := "mortal" if gu_rank <= 2 else ("spirit" if gu_rank == 3 else "rare")
		g[core] = int(g.get(core, 0)) + 1
	return g


static func is_guaranteed_pity(ref: Dictionary, recipe_id: String, dao_mode: String = "casual") -> bool:
	if dao_mode == "hardcore" or recipe_id == "":
		return false
	for egg in ref.get("embryos", []):
		if egg.get("recipe_id") == recipe_id and egg.get("pity_guaranteed", false):
			return false
	var fails: Dictionary = ref.get("recipe_failures", {})
	return int(fails.get(recipe_id, 0)) >= 2


static func compute_success_chance(ref: Dictionary, base_rate: float, luck_stat: int, ref_marks: int, nurtured: bool, recipe_id: String, dao_mode: String = "casual") -> float:
	if is_guaranteed_pity(ref, recipe_id, dao_mode):
		return 1.0
	var prof_val: float = float(ref.get("proficiency", 0.0))
	var prof_bonus: float = clampf(prof_val / 5000.0 * 0.42, 0.0, 0.42)
	var dao_bonus: float = minf(0.08, float(maxi(0, ref_marks)) * 0.0008)
	if ref_marks >= 75 and prof_val >= 1501.0:
		dao_bonus += 0.05
	var floor_rate := 0.30 if (ref_marks >= 75 and prof_val >= 1501.0) else 0.25
	var nurture_b := 0.05 if nurtured else 0.0
	return clampf(base_rate + prof_bonus + nurture_b + float(luck_stat) * 0.004 + float(ref.get("pity", 0.0)) + dao_bonus, floor_rate, 0.98)


static func can_use_hairy_style(ref: Dictionary, ref_marks: int, cult := {}) -> bool:
	return effective_proficiency(cult, ref) >= 301.0 or ref_marks >= 25


static func find_embryo(ref: Dictionary, id: String, recipe_id: String) -> Dictionary:
	var found: Dictionary = {}
	for egg in ref.get("embryos", []):
		if egg is Dictionary and egg.get("id") == id:
			if not found.is_empty() or egg.get("recipe_id") != recipe_id:
				return {}
			found = egg
	return found


static func orbit_rate(recipe: Dictionary, prof: float, style: String, mode: String, nurtured: bool,
		use_dao: bool, guaranteed: bool) -> float:
	if guaranteed:
		return 1.0
	var rate := float(recipe.get("base_rate", 0.78)) + minf(0.20, prof / 5000.0 * 0.42)
	rate += (0.05 if nurtured else 0.0) + (0.05 if use_dao else 0.0)
	rate += (0.04 if style == "hairy" else 0.0) + (0.05 if mode == "plus_rate" else 0.0)
	return clampf(rate, 0.15, 0.98)


static func start_orbit_session(recipe: Dictionary, options: Dictionary, cult: Dictionary, insight: Dictionary, luck_stat: int, rng: RandomNumberGenerator = null) -> Dictionary:
	var ref: Dictionary = cult.get("refinement", {})
	var recipe_id: String = str(recipe.get("id", ""))
	var rank: int = clampi(int(recipe.get("rank", 1)), 1, 5)
	var raw_steps: int = clampi(int(recipe.get("steps", 3 + int((rank - 1) / 2))), 3, 5)
	var improved_mode := str(options.get("improved_mode", (ref.get("improved_recipes", {}) as Dictionary).get(recipe_id, "")))
	var steps := maxi(3, raw_steps - 1) if (improved_mode == "less_step" and raw_steps > 3) else raw_steps
	var style: String = str(options.get("style", "human"))
	var ref_marks: int = int(insight.get("refinement", 0))
	var eff_prof := effective_proficiency(cult, ref)
	if style not in ["human", "hairy"] or (style == "hairy" and not can_use_hairy_style(ref, ref_marks, cult)):
		return {"ok": false, "reason": "未解锁此炼蛊流派"}
	var embryo_id: String = str(options.get("resume_embryo_id", ""))
	var resumed_slots := 0
	var progress := 0.0
	var resumed_emb := {}
	if embryo_id != "":
		resumed_emb = find_embryo(ref, embryo_id, recipe_id)
		if resumed_emb.is_empty() or resumed_emb.get("style", "human") != style:
			return {"ok": false, "reason": "蛊胚与蛊方或流派不符"}
		if resumed_emb.has("orbit"):
			# Restore the paid attempt before any rolls. Binding may have shifted
			# after selling a different Gu, but no ring or resource is recreated.
			var original: Dictionary = resumed_emb.orbit.duplicate(true)
			original.weapon_slot = int(options.get("weapon_slot", -1))
			original.path = str(options.get("path", original.path))
			original.is_natal = bool(options.get("is_natal", false))
			original.resumed_embryo_id = embryo_id
			return original
		# Early versions retained only progress, agitation and suppression.
		improved_mode = str(resumed_emb.get("improved_mode", improved_mode))
		steps = maxi(3, raw_steps - 1) if improved_mode == "less_step" else raw_steps
		resumed_slots = clampi(int(resumed_emb.get("completed_slots", 0)), 0, steps - 1)
		progress = float(resumed_emb.get("progress", 0.0))

	var use_dao: bool = bool(options.get("use_dao_material", false))
	var use_sub: bool = bool(options.get("use_substitute", false))
	var nurtured: bool = bool(options.get("nurtured", false))
	var is_natal: bool = bool(options.get("is_natal", false))
	var wisdom_guide: bool = int(insight.get("wisdom", 0)) >= 25 or float((cult.get("proficiency", {}) as Dictionary).get("wisdom", 0.0)) >= 301.0
	var dao_mode: String = str(options.get("dao_mode", "casual"))
	var is_hc := dao_mode == "hardcore"
	var guaranteed: bool = bool(resumed_emb.get("pity_guaranteed", is_guaranteed_pity(ref, recipe_id, dao_mode)))
	if is_hc:
		guaranteed = false
	var base_chance := orbit_rate(recipe, eff_prof, style, improved_mode, nurtured, use_dao, guaranteed)
	var perfect_total: float = 0.08 if style == "hairy" else (0.12 + 0.015 * float(rank - 1))
	var max_chance: float = 1.0 if guaranteed else clampf(base_chance + 0.10, 0.15, 0.98)

	var start_ag := (AGITATION_HAIRY_START if style == "hairy" else AGITATION_HUMAN_START) + (AGITATION_SUB_ADD if use_sub else 0.0)
	start_ag = clampf(start_ag, 0.0, AGITATION_START_CAP)
	var agitation := clampf(float(resumed_emb.get("agitation", start_ag)), 0.0, 99.0 if guaranteed else 100.0)
	var sup_max := soul_suppress_cap(cult)
	var sup_left := clampi(int(resumed_emb.get("suppress_left", sup_max)), 0, sup_max)

	var gaze := clampi(int(cult.get("heaven_gaze", 0)), 0, 2)
	var base_inter_rate := 0.10 if luck_stat >= 20 else (0.30 if luck_stat <= -16 else 0.20)
	var inter_rate := minf(0.40, base_inter_rate + 0.05 * float(gaze))
	var inter_amt := AGITATION_INTERFERENCE_HC if is_hc else AGITATION_INTERFERENCE_CASUAL
	var slots: Array = []
	var ratios: Array[float] = [0.42, 0.56, 0.70, 0.82, 0.92]
	for i in range(steps):
		var spd: float = (1.9 + 0.35 * float(i)) * (-1.0 if (i % 2 == 1) else 1.0)
		var event := ""
		var event_label := ""
		var event_add := 0.0
		if style == "hairy" and i >= 1:
			var roll := rng.randf() if rng != null else fmod(float(i * 37 + rank * 19 + luck_stat), 100.0) / 100.0
			if roll < inter_rate:
				event = "interference"
				event_label = "天意干扰(+%.0f躁)" % inter_amt
				event_add = inter_amt
			elif roll < inter_rate + 0.22:
				event = "speed_shift"
				event_label = "天地变速"
				spd *= 1.32
			elif roll < inter_rate + 0.40:
				event = "reverse"
				event_label = "风向逆转"
				spd = -spd
		var has_imp := (i == 0 or i >= 2)
		var imp_angle := fposmod(PI * 0.5 + (0.65 if i % 2 == 0 else -0.65) + PI, TAU) - PI
		var status := "good" if i < resumed_slots else "pending"
		slots.append({
			"index": i,
			"name": STEP_NAMES[i % STEP_NAMES.size()],
			"icon": SLOT_ICONS[i % SLOT_ICONS.size()],
			"ring_ratio": ratios[i % ratios.size()],
			"angle": -PI * 0.5 + 1.2 + float(i) * 1.1,
			"speed": spd,
			"perfect_arc": 0.24 if style == "human" else 0.20,
			"good_arc": 0.58 if style == "human" else 0.50,
			"status": status,
			"bonus_gain": 0.0,
			"steady_used": false,
			"impurity_angle": imp_angle,
			"impurity_arc": IMPURITY_ARC if has_imp else 0.0,
			"hit_impurity": false,
			"agitation_delta": 0.0,
			"event": event,
			"event_label": event_label,
			"event_add": event_add
		})

	var session := {
		"ok": true,
		"active": true,
		"phase": "orbiting",
		"session_id": embryo_id if not embryo_id.is_empty() else "orb_%d_%d" % [Time.get_ticks_msec(), randi() % 9999],
		"recipe": recipe.duplicate(true),
		"recipe_id": recipe_id,
		"rank": rank,
		"path": str(options.get("path", recipe.get("path", ""))),
		"style": style,
		"improved_mode": improved_mode,
		"slots": slots,
		"active_index": resumed_slots,
		"progress": progress,
		"wisdom_guide": wisdom_guide,
		"use_dao_material": use_dao,
		"use_substitute": use_sub,
		"nurtured": nurtured,
		"is_natal": is_natal,
		"weapon_slot": int(options.get("weapon_slot", -1)),
		"resumed_embryo_id": embryo_id,
		"dao_mode": dao_mode,
		"pity_guaranteed": guaranteed,
		"base_chance": base_chance,
		"perfect_total_bonus": perfect_total,
		"max_chance": max_chance,
		"current_chance": base_chance,
		"agitation": agitation,
		"suppress_max": sup_max,
		"suppress_left": sup_left,
		"suppress_armed": false,
		"interference_rate": inter_rate,
		"heaven_gaze": gaze,
		"exploded_by_agitation": false,
		"last_event_note": "",
		"perfect_count": 0,
		"good_count": resumed_slots,
		"miss_count": 0,
		"all_perfect": false,
		"outcome": {}
	}
	recompute_projected_chance(session)
	return session


static func valid_saved_orbit(raw: Variant, run) -> bool:
	if not raw is Dictionary or not raw.get("recipe") is Dictionary or not raw.get("slots") is Array:
		return false
	var recipe: Dictionary = raw["recipe"]
	if not recipe.has_all(["id", "category"]) or recipe["id"] != raw.get("recipe_id") \
			or recipe["category"] not in ORBIT_CATEGORIES:
		return false
	var recipes: Array = run.ext.recipes_full.get(recipe["category"], [])
	if not recipes.any(func(r): return r["id"] == recipe["id"]):
		return false
	if not raw.has_all(["session_id", "current_chance", "max_chance", "perfect_total_bonus", "progress"]) \
			or not raw.get("active_index") is int or not raw.get("outcome") is Dictionary:
		return false
	var slots: Array = raw["slots"]
	var index := int(raw.get("active_index", -1))
	if slots.size() < 3 or slots.size() > 5 or index < 0 or index > slots.size():
		return false
	for i in slots.size():
		var slot: Variant = slots[i]
		if not slot is Dictionary or not slot.has_all(["name", "angle", "speed", "perfect_arc", "good_arc", "status", "ring_ratio", "icon", "bonus_gain"]):
			return false
		if slot.status not in ["pending", "perfect", "good", "miss"]:
			return false
		for key in ["angle", "speed", "perfect_arc", "good_arc", "ring_ratio", "bonus_gain"]:
			if not (slot[key] is float or slot[key] is int) or not is_finite(float(slot[key])):
				return false
		if (i >= index) != (slot["status"] == "pending"):
			return false
	if raw.has("agitation"):
		var ag: Variant = raw["agitation"]
		if not (ag is int or ag is float) or not is_finite(float(ag)) or float(ag) < 0.0 or float(ag) > 100.0:
			return false
	if raw.has("suppress_left"):
		var sl: Variant = raw["suppress_left"]
		if not (sl is int or sl is float) or int(sl) < 0 or int(sl) > 4:
			return false
	if not raw.get("session_id") is String or raw.session_id.is_empty() or raw.get("style", "human") not in ["human", "hairy"]:
		return false
	for key in ["progress", "current_chance", "max_chance", "perfect_total_bonus"]:
		if not (raw[key] is float or raw[key] is int) or not is_finite(float(raw[key])):
			return false
	if not is_equal_approx(float(raw.progress), index * 100.0 / slots.size()):
		return false
	var guaranteed: bool = raw.get("pity_guaranteed") == true
	var overheated: bool = raw.get("exploded_by_agitation") == true
	if raw.get("phase") == "done":
		var outcome: Dictionary = raw.outcome
		if outcome.get("status") not in ["success", "exploded"] or index == 0:
			return false
		if guaranteed and outcome.status != "success":
			return false
		if index < slots.size() or overheated or raw.get("agitation") == 100.0:
			if not overheated or raw.get("agitation") != 100.0 or guaranteed or outcome.status != "exploded" \
					or outcome.get("exploded_by_agitation") != true or outcome.get("agitation") != 100.0 or outcome.get("chance") != 0.0:
				return false
			for grade in ["perfect", "good", "miss"]:
				if raw.get(grade + "_count") != slots.filter(func(s): return s.status == grade).size():
					return false
		return true
	if overheated or raw.get("agitation") == 100.0:
		return false
	if raw.get("phase") != "orbiting" or index >= slots.size() or not raw["outcome"].is_empty():
		return false
	if raw.get("dao_mode", run.dao_mode) != run.dao_mode:
		return false
	if recipe.get("category") == "weapon_upgrade":
		var target := int(raw.get("weapon_slot", -1))
		if target < 0 or target >= run.weapons.size():
			return false
	elif recipe.get("category") == "canon_fusion":
		if not bool(run.fusion_plan(recipe, int(raw.get("weapon_slot", -1))).get("ok", false)):
			return false
	return true


static func tick_orbit(session: Dictionary, dt: float) -> void:
	if str(session.get("phase", "")) != "orbiting":
		return
	var slots: Array = session["slots"]
	var idx: int = int(session["active_index"])
	if idx < 0 or idx >= slots.size():
		return
	var slot: Dictionary = slots[idx]
	slot["angle"] = fposmod(float(slot["angle"]) + float(slot["speed"]) * maxf(0.0, dt) + PI, TAU) - PI


static func steady_fire(session: Dictionary, cult: Dictionary) -> Dictionary:
	if str(session.get("phase", "")) != "orbiting":
		return {"ok": false, "reason": "当前不在投料阶段"}
	var slots: Array = session["slots"]
	var idx: int = int(session["active_index"])
	if idx < 0 or idx >= slots.size():
		return {"ok": false, "reason": "无效轮次"}
	var slot: Dictionary = slots[idx]
	if bool(slot.get("steady_used", false)):
		return {"ok": false, "reason": "本环已稳火"}
	var cost := STEADY_COST_HARDCORE if str(session.get("dao_mode", "casual")) == "hardcore" else STEADY_COST_CASUAL
	if CULT_V2.get_equivalent_essence(cult) + 0.001 < cost:
		return {"ok": false, "reason": "需要 %.0f 等效真元" % cost}
	var spent := CULT_V2.spend_essence_pools(cult, cost, true)
	if not bool(spent.get("paid", false)):
		return {"ok": false, "reason": "真元不足"}
	slot["steady_used"] = true
	slot["speed"] = float(slot["speed"]) * 0.62
	slot["perfect_arc"] = minf(0.42, float(slot["perfect_arc"]) + 0.08)
	slot["good_arc"] = minf(0.85, float(slot["good_arc"]) + 0.12)
	return {"ok": true, "cost": cost}


static func arm_soul_suppress(session: Dictionary) -> Dictionary:
	if str(session.get("phase", "")) != "orbiting":
		return {"ok": false, "reason": "当前不在投料阶段"}
	if bool(session.get("suppress_armed", false)):
		return {"ok": false, "reason": "魂念已蓄势"}
	var left := int(session.get("suppress_left", 0))
	if left <= 0:
		return {"ok": false, "reason": "魂念镇压次数已尽"}
	session["suppress_left"] = left - 1
	session["suppress_armed"] = true
	return {"ok": true, "left": left - 1}


static func trigger_drop(session: Dictionary) -> Dictionary:
	if str(session.get("phase", "")) != "orbiting":
		return {"ok": false}
	var slots: Array = session["slots"]
	var idx: int = int(session["active_index"])
	if idx < 0 or idx >= slots.size():
		return {"ok": false}
	var slot: Dictionary = slots[idx]
	var angle: float = float(slot["angle"])
	# Top marker sits at -PI/2
	var diff: float = absf(atan2(sin(angle + PI * 0.5), cos(angle + PI * 0.5)))
	var grade := "miss"
	if diff <= float(slot["perfect_arc"]):
		grade = "perfect"
	elif diff <= float(slot["good_arc"]):
		grade = "good"

	var hit_impurity := false
	var imp_arc := float(slot.get("impurity_arc", 0.0))
	if grade == "miss" and imp_arc > 0.0:
		var imp_ang := float(slot.get("impurity_angle", PI * 0.5))
		var imp_diff := absf(atan2(sin(angle - imp_ang), cos(angle - imp_ang)))
		if imp_diff <= imp_arc:
			hit_impurity = true

	var delta := AGITATION_PERFECT if grade == "perfect" else (AGITATION_GOOD if grade == "good" else AGITATION_MISS)
	if hit_impurity:
		delta += AGITATION_IMPURITY
	var event_add := float(slot.get("event_add", 0.0))
	if event_add > 0.0:
		delta += event_add

	var suppressed := false
	if bool(session.get("suppress_armed", false)) and delta > 0.0:
		delta = 0.0
		suppressed = true
		session["suppress_armed"] = false

	var guaranteed := bool(session.get("pity_guaranteed", false))
	var ag_before := float(session.get("agitation", 0.0))
	var ag_after := clampf(ag_before + delta, 0.0, 99.0 if guaranteed else 100.0)
	session["agitation"] = ag_after
	var before: float = float(session["current_chance"])
	recompute_projected_chance(session)
	var after: float = float(session["current_chance"])

	slot["status"] = grade
	slot["hit_impurity"] = hit_impurity
	slot["agitation_delta"] = delta
	slot["bonus_gain"] = after - before
	var note := str(slot.get("event_label", ""))
	if suppressed:
		note = "魂念镇压抵消躁动!"
	elif hit_impurity:
		note = "误中杂质(+10躁)"
	session["last_event_note"] = note

	session["active_index"] = idx + 1
	session["progress"] = float(idx + 1) * 100.0 / float(slots.size())
	var exploded := (ag_after >= 100.0 and not guaranteed)
	var done: bool = exploded or int(session["active_index"]) >= slots.size()
	if exploded:
		session["exploded_by_agitation"] = true
	if done:
		var p_cnt := 0
		var g_cnt := 0
		var m_cnt := 0
		for entry in slots:
			match str(entry["status"]):
				"perfect": p_cnt += 1
				"good": g_cnt += 1
				"miss": m_cnt += 1
		session["perfect_count"] = p_cnt
		session["good_count"] = g_cnt
		session["miss_count"] = m_cnt
		session["all_perfect"] = (not exploded and p_cnt == slots.size())
		session["phase"] = "forging"
	return {
		"ok": true,
		"grade": grade,
		"done": done,
		"exploded": exploded,
		"hit_impurity": hit_impurity,
		"suppressed": suppressed,
		"agitation": ag_after,
		"delta": delta,
		"bonus": after - before
	}


static func finalize_orbit(session: Dictionary, cult: Dictionary, rng: RandomNumberGenerator, forced_roll: float = -1.0, prof_mult: float = 1.0) -> Dictionary:
	if str(session.get("phase", "")) == "orbiting":
		# Quick finish remaining slots as good if called headless
		var slots: Array = session["slots"]
		for i in range(int(session["active_index"]), slots.size()):
			slots[i]["status"] = "good"
			session["good_count"] = int(session["good_count"]) + 1
		session["active_index"] = slots.size()
		session["progress"] = 100.0
		session["phase"] = "forging"
	if str(session.get("phase", "")) != "forging":
		return {"ok": false}
	var exploded_ag: bool = bool(session.get("exploded_by_agitation", false))
	var guaranteed: bool = bool(session.get("pity_guaranteed", false))
	var chance: float = 1.0 if guaranteed else (0.0 if exploded_ag else clampf(float(session.get("current_chance", 0.7)), 0.15, 0.98))
	var roll: float = rng.randf() if forced_roll < 0.0 else forced_roll
	var ref: Dictionary = cult.get("refinement", {})
	var recipe_id: String = str(session.get("recipe_id", ""))
	var rank: int = int(session.get("rank", 1))
	var recipe: Dictionary = session.get("recipe", {})
	var success: bool = (not exploded_ag) and (guaranteed or roll < chance)

	var rf: Dictionary = ref.get("recipe_failures", {})
	var dao_mode: String = str(session.get("dao_mode", "casual"))
	var is_hardcore := dao_mode == "hardcore"
	if success:
		rf.erase(recipe_id)
		ref["pity"] = 0.0
		ref["success_count"] = int(ref.get("success_count", 0)) + 1
		var prof_win: float = float(recipe.get("prof_win", 20.0)) * maxf(0.0, prof_mult)
		if bool(session.get("all_perfect", false)):
			prof_win *= 1.25
		ref["proficiency"] = clampf(float(ref.get("proficiency", 0.0)) + prof_win, 0.0, PROFICIENCY_CAP)
		session["outcome"] = {
			"status": "success",
			"all_perfect": bool(session.get("all_perfect", false)),
			"chance": chance,
			"agitation": float(session.get("agitation", 0.0))
		}
	else:
		rf[recipe_id] = int(rf.get(recipe_id, 0)) + 1
		ref["pity"] = 0.0 if is_hardcore else minf(0.60, float(ref.get("pity", 0.0)) + 0.15)
		ref["fail_count"] = int(ref.get("fail_count", 0)) + 1
		ref["next_wave_essence_ratio"] = minf(float(ref.get("next_wave_essence_ratio", 1.0)), 0.70)
		var prof_fail: float = float(recipe.get("prof_fail", 10.0)) * maxf(0.0, prof_mult)
		ref["proficiency"] = clampf(float(ref.get("proficiency", 0.0)) + prof_fail, 0.0, PROFICIENCY_CAP)
		if str(cult.get("grade", "")) == "extreme":
			cult["yali"] = minf(100.0, float(cult.get("yali", 0.0)) + 6.0)
		var is_natal: bool = bool(session.get("is_natal", false))
		var high_risk := str(session.get("style", "human")) == "hairy" or float(session.get("agitation", 0.0)) >= 80.0
		var destroy_main: bool = (is_hardcore and high_risk and not is_natal and rng.randf() < HAIRY_MAIN_DESTROY_CHANCE)
		var injure_main: bool = not destroy_main
		var base_soul_inj := clampf(12.0 + float(rank - 1) * 6.0, 12.0, 36.0)
		var final_soul_inj := base_soul_inj * (2.0 if (is_hardcore and is_natal) else 1.0)
		var outcome := {
			"status": "exploded",
			"chance": chance,
			"agitation": float(session.get("agitation", 0.0)),
			"exploded_by_agitation": exploded_ag,
			"soul_injury": final_soul_inj,
			"destroy_main_gu": destroy_main,
			"injure_main_gu": injure_main,
			"embryo": {}
		}
		session["outcome"] = outcome
	ref["recipe_failures"] = rf
	session["phase"] = "done"
	session["active"] = false
	return session["outcome"]


static func abort_orbit(session: Dictionary, cult: Dictionary) -> Dictionary:
	if str(session.get("phase", "")) != "orbiting":
		return {"status": "aborted"}
	var ref: Dictionary = cult.get("refinement", {})
	var progress: float = float(session.get("progress", 0.0))
	var slots: Array = session.get("slots", [])
	var has_remaining := int(session.get("active_index", 0)) < slots.size()
	var keep: bool = progress >= 33.0 and has_remaining and (ref.get("embryos", []) as Array).size() < MAX_EMBRYOS
	var emb := {}
	if keep:
		var recipe: Dictionary = session.get("recipe", {})
		emb = {
			"id": str(session["session_id"]),
			"recipe_id": str(session.get("recipe_id", "")),
			"name": str(recipe.get("name", "")),
			"rank": int(session.get("rank", 1)),
			"path": str(session.get("path", "")),
			"style": str(session.get("style", "human")),
			"improved_mode": str(session.get("improved_mode", "")),
			"progress": progress,
			"completed_slots": clampi(int(session.get("active_index", 0)), 1, maxi(1, slots.size() - 1)),
			"weapon_slot": int(session.get("weapon_slot", -1)),
			"agitation": float(session.get("agitation", 35.0)),
			"suppress_left": int(session.get("suppress_left", 0)),
			"pity_guaranteed": bool(session.get("pity_guaranteed", false)),
			"orbit": session.duplicate(true)
		}
		(ref["embryos"] as Array).append(emb)
	elif session.get("pity_guaranteed", false):
		# A cancelled attempt owns no pending guarantee.
		ref.recipe_failures[session.recipe_id] = maxi(2, int(ref.recipe_failures.get(session.recipe_id, 0)))
	session["outcome"] = {"status": "embryo" if keep else "aborted", "embryo": emb}
	session["phase"] = "done"
	session["active"] = false
	return session["outcome"]
