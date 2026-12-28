extends RefCounted

const MAX_EMBRYOS := 4
const ORBIT_CATEGORIES := ["weapon_upgrade", "relic", "aptitude", "canon_fusion", "liquor"]
const PROFICIENCY_CAP := 5000.0
const HUMAN_EXTRA_GOLD := 8
const HAIRY_MAIN_DESTROY_CHANCE := 0.25
const MAX_APTITUDE_USES := 4
const MAX_APTITUDE_ZHUANYUAN := 990.0

const MATERIAL_KEYS: Array[String] = ["mortal", "spirit", "rare"]
const MATERIAL_NAMES := {"mortal": "凡材", "spirit": "灵材", "rare": "珍材"}
const DISMANTLE_YIELDS := {
	1: {"mortal": 1},
	2: {"mortal": 1, "spirit": 1},
	3: {"spirit": 2},
	4: {"rare": 2},
	5: {"rare": 4}
}
const QUALITY_LABELS := {
	"normal": "凡品",
	"spirit": "灵品",
	"supreme": "极品",
	"mutated": "异变"
}
const QUALITY_COLORS := {
	"normal": "#cfd8dc",
	"spirit": "#72e6b8",
	"supreme": "#ffcf6e",
	"mutated": "#d98cff"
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
		"injured_weapons": {}
	}


static func start_new_wave(ref: Dictionary) -> void:
	ref["caravan_buys_wave"] = 0
	ref["dao_engrave_wave"] = false
	ref["dao_converge_wave"] = false
	# Light injuries naturally recover after 1 wave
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


static func is_guaranteed_pity(ref: Dictionary, recipe_id: String) -> bool:
	if recipe_id == "":
		return false
	var fails: Dictionary = ref.get("recipe_failures", {})
	return int(fails.get(recipe_id, 0)) >= 2


static func compute_success_chance(ref: Dictionary, base_rate: float, luck_stat: int, ref_marks: int, nurtured: bool, recipe_id: String) -> float:
	if is_guaranteed_pity(ref, recipe_id):
		return 1.0
	var prof_val: float = float(ref.get("proficiency", 0.0))
	var prof_bonus: float = clampf(prof_val / 5000.0 * 0.42, 0.0, 0.42)
	var dao_bonus: float = minf(0.08, float(maxi(0, ref_marks)) * 0.0008)
	if ref_marks >= 75 and prof_val >= 1501.0:
		dao_bonus += 0.05
	var floor_rate := 0.30 if (ref_marks >= 75 and prof_val >= 1501.0) else 0.25
	var nurture_b := 0.05 if nurtured else 0.0
	return clampf(base_rate + prof_bonus + nurture_b + float(luck_stat) * 0.004 + float(ref.get("pity", 0.0)) + dao_bonus, floor_rate, 0.98)


static func quality_bonus_stats(grade: String) -> Dictionary:
	match grade:
		"spirit":
			return {"dmg_mult": 1.10, "cd_mult": 0.96, "crit_add": 0.0, "range_mult": 1.0}
		"supreme":
			return {"dmg_mult": 1.20, "cd_mult": 0.93, "crit_add": 0.04, "range_mult": 1.0}
		"mutated":
			return {"dmg_mult": 1.15, "cd_mult": 1.0, "crit_add": 0.06, "range_mult": 1.15}
		_:
			return {"dmg_mult": 1.0, "cd_mult": 1.0, "crit_add": 0.0, "range_mult": 1.0}


static func can_use_hairy_style(ref: Dictionary, ref_marks: int) -> bool:
	return float(ref.get("proficiency", 0.0)) >= 301.0 or ref_marks >= 25


static func start_orbit_session(recipe: Dictionary, options: Dictionary, cult: Dictionary, insight: Dictionary, luck_stat: int) -> Dictionary:
	var ref: Dictionary = cult.get("refinement", {})
	var recipe_id: String = str(recipe.get("id", ""))
	var rank: int = clampi(int(recipe.get("rank", 1)), 1, 5)
	var steps: int = clampi(int(recipe.get("steps", 3 + int((rank - 1) / 2))), 3, 5)
	var style: String = str(options.get("style", "human"))
	var ref_marks: int = int(insight.get("refinement", 0))
	if style == "hairy" and not can_use_hairy_style(ref, ref_marks):
		style = "human"
	var embryo_id: String = str(options.get("resume_embryo_id", ""))
	var resumed_slots := 0
	var progress := 0.0
	if embryo_id != "":
		for e in ref.get("embryos", []):
			if str(e.get("id", "")) == embryo_id:
				resumed_slots = clampi(int(e.get("completed_slots", 0)), 0, steps - 1)
				progress = float(e.get("progress", 0.0))
				break

	var use_dao: bool = bool(options.get("use_dao_material", false))
	var use_sub: bool = bool(options.get("use_substitute", false))
	var nurtured: bool = bool(options.get("nurtured", false))
	var is_natal: bool = bool(options.get("is_natal", false))
	var wisdom_guide: bool = int(insight.get("wisdom", 0)) >= 25 or float((cult.get("proficiency", {}) as Dictionary).get("wisdom", 0.0)) >= 301.0
	var base_rate: float = float(recipe.get("base_rate", 0.78))
	var guaranteed: bool = is_guaranteed_pity(ref, recipe_id)
	var base_chance: float = 1.0 if guaranteed else minf(0.98, compute_success_chance(ref, base_rate, luck_stat, ref_marks, nurtured, recipe_id) + (0.05 if use_dao else 0.0) + (0.04 if style == "hairy" else 0.0))
	var perfect_total: float = 0.08 if style == "hairy" else (0.12 + 0.015 * float(rank - 1))
	var max_chance: float = 1.0 if guaranteed else minf(0.98, base_chance + perfect_total)

	var slots: Array = []
	var ratios: Array[float] = [0.42, 0.56, 0.70, 0.82, 0.92]
	var slot_labels: Array[String] = ["凡胚引子", "灵枢凝纹", "道韵淬火", "窍火收束", "天地归印"]
	for i in range(steps):
		var spd: float = (1.9 + 0.35 * float(i)) * (-1.0 if (i % 2 == 1) else 1.0)
		var status := "good" if i < resumed_slots else "pending"
		slots.append({
			"index": i,
			"name": slot_labels[i % slot_labels.size()],
			"icon": SLOT_ICONS[i % SLOT_ICONS.size()],
			"ring_ratio": ratios[i % ratios.size()],
			"angle": -PI * 0.5 + 1.2 + float(i) * 1.1,
			"speed": spd,
			"perfect_arc": 0.24 if style == "human" else 0.20,
			"good_arc": 0.58 if style == "human" else 0.50,
			"status": status,
			"bonus_gain": 0.0
		})

	return {
		"ok": true,
		"active": true,
		"phase": "orbiting",
		"session_id": "orb_%d_%d" % [Time.get_ticks_msec(), randi() % 9999],
		"recipe": recipe.duplicate(true),
		"recipe_id": recipe_id,
		"rank": rank,
		"path": str(options.get("path", recipe.get("path", ""))),
		"style": style,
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
		"pity_guaranteed": guaranteed,
		"base_chance": base_chance,
		"perfect_total_bonus": perfect_total,
		"max_chance": max_chance,
		"current_chance": base_chance,
		"perfect_count": 0,
		"good_count": resumed_slots,
		"miss_count": 0,
		"all_perfect": false,
		"outcome": {}
	}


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
		if (i >= index) != (slot["status"] == "pending"):
			return false
	if raw.get("phase") == "done":
		return index == slots.size() and raw["outcome"].get("status") in ["success", "exploded"]
	if raw.get("phase") != "orbiting" or index >= slots.size() or not raw["outcome"].is_empty():
		return false
	if recipe.get("category") == "weapon_upgrade":
		var target := int(raw.get("weapon_slot", -1))
		if target < 0 or target >= run.weapons.size():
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
	var gain: float = -0.03
	if grade == "perfect":
		gain = float(session["perfect_total_bonus"]) / float(slots.size())
	elif grade == "good":
		gain = (float(session["perfect_total_bonus"]) / float(slots.size())) * 0.45
	var before: float = float(session["current_chance"])
	session["current_chance"] = clampf(before + gain, 0.15, float(session["max_chance"]))
	slot["status"] = grade
	slot["bonus_gain"] = float(session["current_chance"]) - before
	session["active_index"] = idx + 1
	session["progress"] = float(idx + 1) * 100.0 / float(slots.size())
	var done: bool = int(session["active_index"]) >= slots.size()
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
		session["all_perfect"] = (p_cnt == slots.size())
		session["phase"] = "forging"
	return {"ok": true, "grade": grade, "done": done, "bonus": float(slot["bonus_gain"])}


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
	var guaranteed: bool = bool(session.get("pity_guaranteed", false))
	var chance: float = clampf(float(session.get("current_chance", 0.7)), 0.15, 0.98)
	var roll: float = rng.randf() if forced_roll < 0.0 else forced_roll
	var ref: Dictionary = cult.get("refinement", {})
	var recipe_id: String = str(session.get("recipe_id", ""))
	var rank: int = int(session.get("rank", 1))
	var recipe: Dictionary = session.get("recipe", {})
	var success: bool = guaranteed or roll < chance

	var rf: Dictionary = ref.get("recipe_failures", {})
	if success:
		rf.erase(recipe_id)
		ref["pity"] = 0.0
		ref["success_count"] = int(ref.get("success_count", 0)) + 1
		var prof_win: float = float(recipe.get("prof_win", 20.0)) * maxf(0.0, prof_mult)
		ref["proficiency"] = clampf(float(ref.get("proficiency", 0.0)) + prof_win, 0.0, PROFICIENCY_CAP)
		var qgrade := "normal"
		var p_cnt: int = int(session.get("perfect_count", 0))
		var m_cnt: int = int(session.get("miss_count", 0))
		var total_s: int = maxi(1, (session["slots"] as Array).size())
		if bool(session.get("all_perfect", false)):
			qgrade = "mutated" if (str(session.get("style", "human")) == "hairy" or bool(session.get("use_substitute", false))) else "supreme"
		elif p_cnt >= int(ceil(float(total_s) * 0.5)) and m_cnt == 0:
			qgrade = "spirit"
		session["outcome"] = {"status": "success", "grade": qgrade, "chance": chance}
	else:
		rf[recipe_id] = int(rf.get(recipe_id, 0)) + 1
		ref["pity"] = minf(0.60, float(ref.get("pity", 0.0)) + 0.15)
		ref["fail_count"] = int(ref.get("fail_count", 0)) + 1
		ref["next_wave_essence_ratio"] = minf(float(ref.get("next_wave_essence_ratio", 1.0)), 0.70)
		var prof_fail: float = float(recipe.get("prof_fail", 10.0)) * maxf(0.0, prof_mult)
		ref["proficiency"] = clampf(float(ref.get("proficiency", 0.0)) + prof_fail, 0.0, PROFICIENCY_CAP)
		if str(cult.get("grade", "")) == "extreme":
			cult["yali"] = minf(100.0, float(cult.get("yali", 0.0)) + 6.0)
		var is_natal: bool = bool(session.get("is_natal", false))
		var destroy_main: bool = (str(session.get("style", "human")) == "hairy" and not is_natal and rng.randf() < HAIRY_MAIN_DESTROY_CHANCE)
		var injure_main: bool = not destroy_main
		var outcome := {
			"status": "exploded",
			"chance": chance,
			"soul_injury": clampf(12.0 + float(rank - 1) * 6.0, 12.0, 36.0),
			"destroy_main_gu": destroy_main,
			"injure_main_gu": injure_main,
			"embryo": {}
		}
		if str(session.get("resumed_embryo_id", "")) == "" and (int(session.get("perfect_count", 0)) + int(session.get("good_count", 0))) > 0 and (ref.get("embryos", []) as Array).size() < MAX_EMBRYOS:
			var emb := {
				"id": str(session["session_id"]),
				"recipe_id": recipe_id,
				"name": str(recipe.get("name", recipe_id)),
				"rank": rank,
				"path": str(session.get("path", "")),
				"style": str(session.get("style", "human")),
				"progress": clampf(float(session.get("progress", 0.0)) * 0.5, 35.0, 65.0),
				"completed_slots": clampi(int(session.get("active_index", 0)) / 2, 1, maxi(1, (session["slots"] as Array).size() - 1)),
				"weapon_slot": int(session.get("weapon_slot", -1))
			}
			(ref["embryos"] as Array).append(emb)
			outcome["embryo"] = emb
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
	var keep: bool = progress >= 33.0 and (ref.get("embryos", []) as Array).size() < MAX_EMBRYOS and str(session.get("resumed_embryo_id", "")) == ""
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
			"progress": progress,
			"completed_slots": clampi(int(session.get("active_index", 0)), 1, maxi(1, (session["slots"] as Array).size() - 1)),
			"weapon_slot": int(session.get("weapon_slot", -1))
		}
		(ref["embryos"] as Array).append(emb)
	session["outcome"] = {"status": "embryo" if keep else "aborted", "embryo": emb}
	session["phase"] = "done"
	session["active"] = false
	return session["outcome"]
