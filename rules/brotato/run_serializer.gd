extends RefCounted

const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")
const DAO = preload("res://rules/brotato/dao_traits.gd")


static func _migrate_liquor_clue(ref: Dictionary) -> void:
	const OLD := "item_ri_liquor_worm"
	const ITEM := "item_ri_liquor_worm_1"
	var partials: Variant = ref.get("partial_recipes")
	var clue: Variant = partials.get("qingmao_liquor_clue") if partials is Dictionary else null
	if clue is Dictionary:
		if clue.get("answer_id") == OLD:
			clue.answer_id = ITEM
		if clue.get("unlock_recipe_id") == "liquor_four_flavor":
			clue.unlock_recipe_id = "liquor_2"
		for key in ["candidates", "excluded"]:
			if not clue.get(key) is Array:
				continue
			var fixed := []
			for id in clue[key]:
				var changed: Variant = ITEM if id == OLD else id
				if not fixed.has(changed) and not (key == "excluded" and changed == clue.get("answer_id")):
					fixed.append(changed)
			clue[key] = fixed
	var unlocked: Variant = ref.get("unlocked_recipes")
	if unlocked is Array and unlocked.has("liquor_four_flavor"):
		unlocked.erase("liquor_four_flavor")
		if not unlocked.has("liquor_2"):
			unlocked.append("liquor_2")


static func _restore_single_moves(run, data: Dictionary) -> void:
	run.custom_killer_moves.clear()
	run._custom_km_seq = maxi(0, data.custom_km_seq) if data.get("custom_km_seq") is int else 0
	if not data.get("custom_killer_moves") is Array:
		return
	var seen := {}
	for km in run.defs.killer_moves:
		seen[km.id] = true
	for raw in data.custom_killer_moves:
		if not raw is Dictionary or not raw.get("id") is String or raw.id.is_empty():
			continue
		# Preserve a suspended design even if an old component has been retired.
		# A single-core save cannot supply graph flags or derived combat stats.
		var instance := {
			"id": raw.id, "is_custom": true, "name": str(raw.get("name", "自创杀招")),
			"core_gu_id": str(raw.get("core_gu_id", "")), "morphology": str(raw.get("morphology", "cone")),
			"aux_list": raw.aux_list.duplicate(true) if raw.get("aux_list") is Array else [],
			"mastery_casts": maxi(0, raw.mastery_casts) if raw.get("mastery_casts") is int else 0,
		}
		if seen.has(instance.id) or instance.id.begins_with("woven_"):
			var cd := float(run.km_cooldowns.get(instance.id, 0.0))
			instance.id = run._new_custom_id()
			run.km_cooldowns[instance.id] = cd
		seen[instance.id] = true
		run.custom_killer_moves.append(instance)
	run._custom_km_seq = maxi(run.custom_killer_moves.size(), run._custom_km_seq)


static func snapshot(run) -> Dictionary:
	var out := {
		"v": 2,
		"rng_seed": run.rng.seed,
		"rng_state": run.rng.state,
		"char_id": run.char_id,
		"arena_id": run.arena_id,
		"difficulty_id": run.difficulty_id,
		"dao_mode": run.dao_mode,
		"wave": run.wave,
		"gold": run.gold,
		"rough_stones": (run.rough_stones as Array).duplicate(true),
		"stone_shop_bought_wave": run.stone_shop_bought_wave,
		"stone_shop_stock": (run.stone_shop_stock as Dictionary).duplicate(true),
		"xp": run.xp,
		"level": run.level,
		"xp_next": run.xp_next,
		"pending_levelups": run.pending_levelups,
		"levelup_choices": (run.levelup_choices as Array).duplicate(true),
		"insight_pending_levels": run.insight_pending_levels,
		"insight_offers": (run.insight_offers as Array).duplicate(),
		"reroll_count": run.reroll_count,
		"free_rerolls": run.free_rerolls,
		"weapons": (run.weapons as Array).duplicate(true),
		"items": (run.items as Dictionary).duplicate(true),
		"item_order": (run.item_order as Array).duplicate(),
		"unlocked_specials": (run.unlocked_specials as Dictionary).duplicate(true),
		"stats_bonus": (run.stats_bonus as Dictionary).duplicate(true),
		"cult": (run.cult as Dictionary).duplicate(true),
		"soul": (run.soul as Dictionary).duplicate(true),
		"refinement": (run.refinement as Dictionary).duplicate(true),
		"marks": (run.marks as Dictionary).duplicate(true),
		"insight": (run.insight as Dictionary).duplicate(true),
		"dao_talents": (run.dao_talents as Dictionary).duplicate(true),
		"engrave_available": run.engrave_available,
		"engrave_used": run.engrave_used,
		"engrave_last_undo": (run.engrave_last_undo as Dictionary).duplicate(true),
		"cicada_uses": run.cicada_uses,
		"cicada_last_wave": run.cicada_last_wave,
		"awakening_pending": run.awakening_pending,
		"pending_perk_pick": run.pending_perk_pick,
		"auto_cast_km": run.auto_cast_km,
		"custom_recipes": run.custom_recipes.duplicate(true),
		"weave_mastery": run.weave_mastery.duplicate(),
		"weave_reserve": run.weave_reserve.duplicate(true),
		"kills_total": run.kills_total,
		"wave_kills": run.wave_kills,
		"meta_wild_gu_refined": run.meta_wild_gu_refined,
		"meta_orbit_refined": run.meta_orbit_refined,
		"meta_orbit_extreme": run.meta_orbit_extreme,
		"meta_rough_opened": run.meta_rough_opened,
		"meta_bosses_slain": run.meta_bosses_slain,
		"wave_damage_paths": run.wave_damage_paths.duplicate(true),
		"wave_summary": run.wave_summary.duplicate(true),
		"ref_marks_wave": run.ref_marks_wave,
		"km_cooldowns": run.km_cooldowns.duplicate(),
		"shop_offers": (run.shop_offers as Array).duplicate(true),
		"shop_locked": (run.shop_locked as Array).duplicate(true),
		"log": (run.log as Array).duplicate()
	}
	if str(run.game_mode) == "dungeon":
		out["game_mode"] = "dungeon"
	if not (run.custom_killer_moves as Array).is_empty():
		out["custom_killer_moves"] = (run.custom_killer_moves as Array).duplicate(true)
		out["custom_km_seq"] = int(run._custom_km_seq)
	return out


static func _restore_weapons(run, saved: Array) -> void:
	# Preserve acquisition order. Natal, injuries, embryos and cooldowns use the same indices.
	run.weapons = saved.duplicate(true)
	for weapon in run.weapons:
		var definition: Dictionary = run.defs.weapons_by_id[str(weapon["id"])]
		weapon["path"] = str(definition.get("path", weapon.get("path", "moon")))
		weapon.erase("quality")

	# Earlier builds sometimes saved a sorted inventory with the old natal slot.
	var natal: Dictionary = run.refinement.get("natal_gu", {})
	if natal.get("type") == "weapon":
		var slot := int(natal.get("slot", -1))
		var id := str(natal.get("id", ""))
		if slot < 0 or slot >= run.weapons.size() or run.weapons[slot]["id"] != id:
			var match_slot: int = run.weapons.find_custom(func(w): return w["id"] == id)
			if match_slot >= 0:
				natal["slot"] = match_slot
			else:
				natal.clear()

	# Only legacy over-cap roles need selection. Remove surplus entries back to front
	# through the same slot adjustment as a sale, retaining the bound Gu first.
	var surplus: Array[int] = []
	for role in run.SLOT_ROLES:
		var slots: Array[int] = run.find_role_slots(role)
		var cap: int = run.role_slot_cap(role)
		if slots.size() <= cap:
			continue
		slots.sort_custom(func(a: int, b: int) -> bool:
			if run.is_weapon_natal(a) != run.is_weapon_natal(b):
				return run.is_weapon_natal(a)
			var rank_a: int = run.get_weapon_gu_rank(run.weapons[a])
			var rank_b: int = run.get_weapon_gu_rank(run.weapons[b])
			return rank_a > rank_b if rank_a != rank_b else a < b)
		surplus.append_array(slots.slice(cap))
	surplus.sort()
	surplus.reverse()
	for slot in surplus:
		var id := str(run.weapons[slot]["id"])
		if run.is_utility_gu(id):
			run.items[id] = int(run.items.get(id, 0)) + 1
			if not run.item_order.has(id):
				run.item_order.append(id)
		run.weapons.remove_at(slot)
		run._shift_slot_maps_after_remove(slot)


static func restore(run, raw: Variant, in_wave := false) -> bool:
	if not (raw is Dictionary):
		return false
	var d: Dictionary = raw
	# Legacy JSON parses integer version tags as floating-point numbers.
	var version: Variant = d.get("v", 1)
	if version != 1 and version != 2:
		return false
	for key in ["wave_damage_paths", "wave_summary", "km_cooldowns", "cult", "soul", "refinement"]:
		if d.has(key) and not d[key] is Dictionary:
			return false
	for key in ["shop_offers", "insight_offers", "levelup_choices"]:
		if d.has(key) and not d[key] is Array:
			return false
	for offer in d.get("shop_offers", []):
		if not offer is Dictionary or (not offer.is_empty() and not offer.has_all(["id", "kind", "price"])):
			return false
	var ref: Dictionary = d.get("refinement", {})
	for key in ["natal_gu", "injured_weapons", "nurtured_weapons"]:
		if ref.has(key) and not ref[key] is Dictionary:
			return false
	if not ref.get("embryos", []) is Array:
		return false
	for embryo in ref.get("embryos", []):
		if not embryo is Dictionary or not embryo.has_all(["id", "recipe_id", "name", "completed_slots", "progress"]):
			return false
	if not (d.get("weapons") is Array) or (d["weapons"] as Array).is_empty():
		return false
	for w in d["weapons"]:
		if not (w is Dictionary) or not w.has("id") or not run.defs.weapons_by_id.has(str(w["id"])):
			return false
	var cid: String = str(d.get("char_id", ""))
	if cid == "" or not run.defs.characters_by_id.has(cid):
		return false
	var aid: String = str(d.get("arena_id", run.arena_id))
	if aid != "" and not run.defs.arenas_by_id.has(aid):
		return false
	if d.has("rng_seed"):
		run.rng.seed = int(d["rng_seed"])
	if d.has("rng_state"):
		run.rng.state = int(d["rng_state"])
	run.char_id = cid
	run.arena_id = aid
	run.char_def = run.defs.characters_by_id[cid]
	run.arena = run.defs.arenas_by_id.get(aid, run.arena)
	run.difficulty_id = DIFFICULTY.normalize(str(d.get("difficulty_id", DIFFICULTY.STANDARD)))
	run.dao_mode = run.normalize_dao_mode(str(d.get("dao_mode", "casual")))
	run.game_mode = "dungeon" if str(d.get("game_mode", "survival")) == "dungeon" else "survival"
	run.wave = clampi(int(d.get("wave", 1)), 1, int(run.max_waves))
	run.gold = maxi(0, int(d.get("gold", 30)))
	run.rough_stones = (d.get("rough_stones", []) as Array).duplicate(true) if d.get("rough_stones", []) is Array else []
	run.stone_shop_bought_wave = int(d.get("stone_shop_bought_wave", -1))
	run.stone_shop_stock = (d.get("stone_shop_stock", {}) as Dictionary).duplicate(true) if d.get("stone_shop_stock", {}) is Dictionary else {}
	run.xp = maxf(0.0, float(d.get("xp", 0.0)))
	run.level = maxi(1, int(d.get("level", 1)))
	run.xp_next = maxf(10.0, float(d.get("xp_next", 22.0)))
	run.pending_levelups = maxi(0, int(d.get("pending_levelups", 0)))
	run.insight_pending_levels = maxi(0, int(d.get("insight_pending_levels", 0)))
	run.reroll_count = maxi(0, int(d.get("reroll_count", 0)))
	run.free_rerolls = maxi(0, int(d.get("free_rerolls", 0)))
	if d.get("soul") is Dictionary:
		run.soul = (d["soul"] as Dictionary).duplicate(true)
	if d.get("items") is Dictionary:
		run.items = (d["items"] as Dictionary).duplicate(true)
	if d.get("item_order") is Array:
		run.item_order.clear()
		for k in d["item_order"]:
			run.item_order.append(str(k))
	if d.get("refinement") is Dictionary:
		run.refinement = (d["refinement"] as Dictionary).duplicate(true)
		_migrate_liquor_clue(run.refinement)
	if d.get("cult") is Dictionary:
		run.cult = (d["cult"] as Dictionary).duplicate(true)
	_restore_weapons(run, d["weapons"])
	if d.get("unlocked_specials") is Dictionary:
		run.unlocked_specials = (d["unlocked_specials"] as Dictionary).duplicate(true)
	if d.get("stats_bonus") is Dictionary:
		run.stats_bonus = (d["stats_bonus"] as Dictionary).duplicate(true)
	if d.get("cult") is Dictionary:
		if not run.cult.has("overcast_enabled"):
			run.cult["overcast_enabled"] = false
		if not run.cult.has("body_cultivation") or not (run.cult["body_cultivation"] is Dictionary):
			var bc := {}
			var old_boar := clampi(int(run.cult.get("boar_strength", 0)), 0, 3)
			if not d.has("dao_mode") and old_boar > 0:
				bc["white_boar"] = old_boar
			run.cult["body_cultivation"] = bc
		run.cult.erase("rank_overrides")
		run.cult.erase("yali_suppressed_wave")
		var former_ownership: Dictionary = run.cult.get("control_gu_owned", {})
		for path in former_ownership:
			var gu: Dictionary = run.defs.control_gu.get(str(path), {})
			if gu.is_empty() or not bool(former_ownership[path]):
				continue
			var item_id := str(gu["id"])
			run.items[item_id] = 1
			if not (run.item_order as Array).has(item_id):
				run.item_order.append(item_id)
		run.cult.erase("control_gu_owned")
		if int(run.cult.get("slotted_utility_version", 0)) < 1:
			var preferred: Dictionary = run.defs.control_gu.get(str(run.cult.get("control_gu_path", "")), {})
			var candidates: Array = (run.item_order as Array).duplicate()
			if not preferred.is_empty() and candidates.has(preferred["id"]):
				candidates.erase(preferred["id"])
				candidates.push_front(preferred["id"])
			for item_id in candidates:
				if not bool(run.is_utility_gu(str(item_id))):
					continue
				var count := int(run.items.get(item_id, 0))
				if count > 0 and run.find_role_slot(run.weapon_role(item_id)) < 0:
					run.weapons.append(run._new_weapon_entry(str(item_id), 0))
					run._record_owned_rank(str(item_id), 1)
					count -= 1
				if count <= 0:
					run.items.erase(item_id)
					run.item_order.erase(item_id)
				else:
					run.items[item_id] = count
			run.cult["slotted_utility_version"] = 1
		run.cult.erase("control_gu_path")
	run.cult["soul"] = run.soul
	run.cult["refinement"] = run.refinement
	run.marks.clear()
	run.insight.clear()
	for p in run.all_path_ids():
		run.marks[str(p)] = 0
		run.insight[str(p)] = 0
	if d.get("marks") is Dictionary:
		for k in (d["marks"] as Dictionary).keys():
			run.marks[str(k)] = int(d["marks"][k])
	if d.get("insight") is Dictionary:
		for k in (d["insight"] as Dictionary).keys():
			run.insight[str(k)] = int(d["insight"][k])
	# Merge legacy insight into proficiency only for pre-Phase-1 saves (missing dao_mode)
	# so exact V2 snapshot roundtrips remain byte-for-byte identical.
	if not d.has("dao_mode"):
		var prof_restore: Dictionary = run.cult.get("proficiency", {})
		for pk in run.insight.keys():
			var ps := str(pk)
			var iv := int(run.insight[ps])
			if iv > 0:
				var min_prof := float(run.CULT_V2.milestone_to_proficiency(iv))
				if float(prof_restore.get(ps, 0.0)) < min_prof:
					prof_restore[ps] = min_prof
		run.cult["proficiency"] = prof_restore
	run.dao_talents.clear()
	if d.get("dao_talents") is Dictionary:
		for pk in (d["dao_talents"] as Dictionary).keys():
			var pt_raw: Variant = (d["dao_talents"] as Dictionary)[pk]
			if pt_raw is Dictionary:
				var clean_pt := {}
				for nk in (pt_raw as Dictionary).keys():
					clean_pt[str(nk)] = int((pt_raw as Dictionary)[nk])
				run.dao_talents[str(pk)] = clean_pt
	run.engrave_available = int(d.get("engrave_available", 0))
	run.engrave_used = int(d.get("engrave_used", 0))
	if d.get("engrave_last_undo") is Dictionary:
		run.engrave_last_undo = (d["engrave_last_undo"] as Dictionary).duplicate(true)
	else:
		run.engrave_last_undo.clear()
	run.cicada_uses = int(d.get("cicada_uses", 0))
	run.cicada_last_wave = int(d.get("cicada_last_wave", -1))
	run.awakening_pending = bool(d.get("awakening_pending", false))
	run.pending_perk_pick = bool(d.get("pending_perk_pick", false))
	run.auto_cast_km = bool(d.get("auto_cast_km", true))
	run.kills_total = int(d.get("kills_total", 0))
	run.wave_kills = int(d.get("wave_kills", 0))
	run.meta_wild_gu_refined = int(d.get("meta_wild_gu_refined", 0))
	run.meta_orbit_refined = int(d.get("meta_orbit_refined", 0))
	run.meta_orbit_extreme = int(d.get("meta_orbit_extreme", 0))
	run.meta_rough_opened = int(d.get("meta_rough_opened", 0))
	run.meta_bosses_slain = int(d.get("meta_bosses_slain", 0))
	run.wave_damage_paths = d.get("wave_damage_paths", {}).duplicate(true)
	run.wave_summary = d.get("wave_summary", {}).duplicate(true)
	run.ref_marks_wave = int(d.get("ref_marks_wave", 0))
	run.km_cooldowns = d.get("km_cooldowns", {}).duplicate()
	if d.get("shop_offers") is Array:
		run.shop_offers = (d["shop_offers"] as Array).duplicate(true)
		for offer in run.shop_offers:
			if not offer is Dictionary or offer.is_empty():
				continue
			var id := str(offer.get("id", ""))
			var definition: Dictionary = run.defs.weapons_by_id.get(id, run.defs.items_by_id.get(id, {}))
			if definition.get("icon") == "" and offer.has("icon"):
				offer["icon"] = ""
			if not offer.has("path"):
				continue
			offer["path"] = str(definition.get("path", offer["path"]))
			if offer.get("kind") == "item" and bool(run.is_utility_gu(id)):
				offer["kind"] = "weapon"
				offer["tier"] = 0
				offer["desc"] = str(definition["description"])
	var locks: Array = d["shop_locked"] if d.get("shop_locked") is Array else []
	run.shop_locked.clear()
	for i in run.shop_offers.size():
		var offer = run.shop_offers[i]
		run.shop_locked.append(i < locks.size() and bool(locks[i]) and offer is Dictionary
			and not offer.is_empty() and not bool(offer.get("bought", false)))
	if d.get("log") is Array:
		run.log.clear()
		for l in d["log"]:
			run.log.append(str(l))
	run.insight_offers.clear()
	for io in d.get("insight_offers", []):
		run.insight_offers.append(str(io))
	# Gaining XP in combat only queues choices. Rolling them early changes the spawn RNG.
	if not in_wave and int(run.insight_pending_levels) > 0 and (run.insight_offers as Array).is_empty():
		run.insight_offers = DAO.generate_insight_offers(run.all_path_ids(), run)
	if int(run.pending_levelups) <= 0:
		run.levelup_choices.clear()
	elif d.get("levelup_choices") is Array and not (d["levelup_choices"] as Array).is_empty():
		run.levelup_choices = (d["levelup_choices"] as Array).duplicate(true)
	elif not in_wave:
		run.roll_levelup_choices()
	else:
		run.levelup_choices.clear()
	_restore_single_moves(run, d)
	run.custom_recipes = run.WEAVE.restore_recipes(run, d.get("custom_recipes", []))
	run.weave_mastery = [0, 0, 0]
	if d.get("weave_mastery") is Array:
		for i in mini(run.WEAVE.SLOTS, d.weave_mastery.size()):
			if run.custom_recipes[i] is Dictionary and d.weave_mastery[i] is int:
				run.weave_mastery[i] = maxi(0, d.weave_mastery[i])
	run.weave_reserve = run.WEAVE.restore_reserve(run, d.get("weave_reserve", []))
	run.refresh_killer_moves(false)
	return true
