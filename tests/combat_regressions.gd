extends SceneTree

const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const Arena = preload("res://rules/brotato/arena_sim.gd")
const Feed = preload("res://rules/brotato/feeding_system.gd")
const Builder = preload("res://rules/brotato/custom_km_builder.gd")
const Cast = preload("res://rules/brotato/weapon_and_km.gd")
const Traits = preload("res://rules/brotato/dao_traits.gd")
const MOON := "weapon_ri_moon_blade"
const LIGHT := "item_ri_little_light_gu"
const HERO := "character_ri_fang_yuan_proto"
const FORM := {"name": "月刃截步", "core_gu_id": MOON, "aux_list": [{"gu_id": LIGHT, "role": "finisher"}], "morphology": "cone"}
var cat := Catalog.new()
var checks := 0
var failures := 0


func fresh():
	var r := Run.new(cat, HERO, MOON, "qingmao", 3001)
	r.gold = 400
	r.cult.proficiency.moon = 20.0
	return r


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func _initialize() -> void:
	if not cat.load_all():
		quit(1)
		return
	_hunger()
	_combat()
	_blueprints()
	_cast(1.0)
	_cast(0.15)
	_cast(0.70, 100, 35)
	_cast(0.20, 40, 0, "morph")
	print("COMBAT_REGRESSIONS checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _hunger() -> void:
	var r = fresh()
	r.soul.value = 100.0
	r.add_weapon(MOON, 0)
	var normal: float = r.weapon_essence_cost(0, r.effective_weapon_stats(0, r.compute_stats()))
	r.cult.gu_feed_due = 2
	Feed.on_upkeep_unpaid(r)
	check(r.feed_weapon_slot(0).ok and r.cult.gu_feed_due == 1, "pay only the first slot")
	check(not r.is_weapon_hungry(0) and r.is_weapon_hungry(1), "same-name Gu retain independent hunger")
	var paid: float = r.weapon_essence_cost(0, r.effective_weapon_stats(0, r.compute_stats()))
	check(is_equal_approx(normal, paid), "no surcharge on a fed slot")
	var snapshot: Dictionary = r.snapshot()
	check(not r.feed_weapon_slot(0).ok and r.snapshot() == snapshot, "duplicate payment leaves the run untouched")
	var loaded = fresh()
	check(loaded.restore(snapshot) and not loaded.is_weapon_hungry(0) and loaded.is_weapon_hungry(1), "partial payment survives save")
	loaded.weapons[1].tier = 2
	check(loaded.feed_weapon_slot(1).get("cost") == 1 and loaded.cult.gu_feed_due == 0, "rank change does not inflate a past bill")
	r.restore(snapshot)
	r.sell_weapon(0)
	check(r.weapons.size() == 1 and r.is_weapon_hungry(0) and r.cult.gu_feed_due == 1, "debt shifts with its instance")
	r.restore(snapshot)
	r.sell_weapon(1)
	check(r.cult.gu_feed_due == 0 and not r.is_weapon_hungry(0), "sold debt no longer burdens another slot")
	r = fresh()
	r.soul.value = 100.0
	r.add_weapon(MOON)
	r.cult.gu_feed_due = 2
	check(r.is_weapon_hungry(1) and r.feed_weapon_slot(0).ok and not r.is_weapon_hungry(0), "legacy aggregate split on first payment")
	check(r.settle_gu_upkeep() and r.gold == 398 and not r.is_weapon_hungry(1), "bulk settlement charges only the outstanding slot")


func _combat() -> void:
	var r = fresh()
	r.cult.proficiency.moon = 1
	r.cult.zhuanshu = 1
	r.cult.jieduan = 1
	r.cult.perks = []
	r.cult.essence_policy = "balanced"
	r.cult.zuida_zhenyuan = 440.0
	r.marks.clear()
	r.insight.clear()
	r.soul.value = 10.0
	var st: Dictionary = r.compute_stats()
	for pair in [[0.1999, 16.15], [0.2, 19.0], [0.6999, 19.0], [0.7, 21.28]]:
		r.cult.zhenyuan = pair[0] * 440.0
		check(is_equal_approx(r.effective_weapon_stats(0, st).damage, pair[1]), "moon power threshold " + str(pair[0]))
	var bonuses := []
	for luck in [-16, -15, 19, 20, 90]:
		var actor = fresh()
		actor.insight.luck = 75
		var arena := Arena.new(actor)
		arena.cached_stats.luck = luck
		Traits.tick_all_traits(arena, 0.2)
		bonuses.append(arena.trait_temp_stats.get("stat_crit_chance", 0))
	check(bonuses.all(func(v): return v == bonuses[0]), "luck stat does not directly change a combat trait")


func _blueprints() -> void:
	var r = fresh()
	r.add_item(LIGHT)
	var bp := Builder.to_blueprint(r.save_custom_km(FORM).km)
	var receiver = fresh()
	var result: Dictionary = receiver.import_custom_km_blueprint(bp)
	check(result.get("draft", false) and not result.km.active, "incomplete delivery stays inactive")
	var first: Dictionary = result.km
	receiver.add_item(LIGHT)
	var current: Dictionary = receiver.preview_custom_km(FORM).km
	check(first.active and first.damage > 0 and is_equal_approx(first.damage, current.damage) and first.has_finisher, "restored components rebuild live stats")
	check(first.required_gu.all(func(g): return not g.get("gu_name", "").is_empty()), "channel stages have display names")
	receiver.record_custom_km_cast(first.id, false)
	receiver.km_cooldowns[first.id] = 4.0
	var again: Dictionary = receiver.import_custom_km_blueprint(bp)
	check(again.ok and again.km.id != first.id and again.km.mastery_casts == 0 and receiver.km_cooldowns[again.km.id] == 0.0, "local IDs and cooldowns are independent")
	receiver.cult.proficiency.moon = 0.0
	receiver.refresh_killer_moves(false)
	check(not first.active and not receiver.can_activate_killer_move(first), "a learned blueprint still needs its path")
	receiver.cult.proficiency.moon = 20.0
	receiver.refresh_killer_moves(false)
	check(first.active and first.mastery_casts == 1 and receiver.km_cooldowns[first.id] == 4.0, "rebuilding keeps mastery and cooldown")
	var invalid := bp.duplicate(true)
	invalid.aux_list[0].role = "bad"
	check(not receiver.import_custom_km_blueprint(invalid).ok, "invalid role rejected")
	invalid = bp.duplicate(true)
	invalid.core_gu_id = "missing_id"
	check(not receiver.import_custom_km_blueprint(invalid).ok, "unknown core rejected")
	invalid = bp.duplicate(true)
	invalid.morphology = "corridor"
	check(not receiver.import_custom_km_blueprint(invalid).ok, "disabled form rejected")
	var untrained = fresh()
	untrained.add_item(LIGHT)
	untrained.cult.proficiency.moon = 0.0
	var draft: Dictionary = untrained.import_custom_km_blueprint(bp)
	check(draft.get("draft", false) and not draft.km.active and not untrained.can_activate_killer_move(draft.km), "no bypass on import")


func _cast(ratio: float, marks := 0, percent := 0, role := "finisher") -> void:
	var r = fresh()
	r.add_item(LIGHT)
	var fight := Arena.new(r)
	r.marks.clear()
	r.insight.clear()
	r.cult.essence_policy = "balanced"
	r.cult.zuida_zhenyuan = 440.0
	r.cult.zhenyuan = 440.0
	r.soul.value = 10.0
	var draft := FORM.duplicate(true)
	draft.aux_list[0].role = role
	var saved: Dictionary = r.save_custom_km(draft).km
	r.cult.zhenyuan = 440.0 * ratio
	r.marks.moon = marks
	r.stats_bonus.stat_percent_damage = percent
	fight.cached_stats = r.compute_stats()
	var preview: Dictionary = r.preview_custom_km(draft).km
	fight.facing_dir = Vector2.RIGHT
	var foe := {"uid": 77, "hp": 5000.0, "max_hp": 5000.0, "pos": fight.player_pos + Vector2(100, 0),
		"vel": Vector2.ZERO, "is_dummy": true, "is_boss": false, "is_elite": false, "radius": 22.0}
	fight.enemies = [foe]
	if role == "morph":
		var outside := foe.duplicate(true)
		outside.uid = 78
		outside.pos = fight.player_pos + Vector2(preview.radius + 35.0, 0)
		fight.enemies.append(outside)
	var cost := Cast.killer_move_cost(r.cult, preview)
	var result := Cast.cast_killer_move(fight, saved)
	var sum := 0.0
	for hit in fight.dummy_hits:
		if hit.uid == 77:
			sum += hit.dmg
	var expected: float = preview.damage * (2.174 if role == "finisher" else 2.45)
	check(result.ok and absf(sum - expected) < 0.01, "pre-payment live damage %.3f versus %.3f" % [sum, expected])
	check(is_equal_approx(r.cult.zhenyuan, 440.0 * ratio - cost), "charge once")
	if role == "morph":
		check(not fight.dummy_hits.any(func(hit): return hit.uid == 78), "morph radius is applied only once")
