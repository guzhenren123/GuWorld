extends SceneTree

const Main = preload("res://app/main.tscn")
const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const Arena = preload("res://rules/brotato/arena_sim.gd")
const Snapshot = preload("res://rules/brotato/arena_snapshot.gd")
const Sword = preload("res://rules/brotato/sword_gu.gd")
const SwordArt = preload("res://app/sword_art.gd")
const Cast = Arena.WEAPON_KM
const Weave = Run.WEAVE
const FANG := "character_ri_fang_yuan_proto"
const BAI := "character_ri_bai_ning_bing"
const HEI := "character_ri_hei_lou_lan"
const INTENT := "item_ri_sword_intent_gu"
const HONE := "item_ri_sword_hone_gu"
const REACH := "item_ri_sword_reach_gu"
const HASTE := "item_ri_sword_haste_gu"
const DAMAGE := "item_ri_sword_damage_gu"
const MIGHT := "item_ri_sword_might_gu"
const HEART := "item_ri_sword_heart_gu"
const SLASH := "item_ri_sword_slash_gu"
const PATTERN := "item_ri_sword_pattern"
const NURTURE := "item_ri_sword_nurture_gu"

var defs := Catalog.new()
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	check(defs.load_all(), "sword catalog")
	_catalog()
	_cosmetic()
	_close_and_return()
	_intent_and_marks()
	_sweep()
	_flight()
	_slots()
	_wear()
	_recovery()
	_weave()
	await _scene()
	print("sword_gu checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))


func _arena(weapon: String, items := []) -> Arena:
	var run := Run.new(defs, FANG, weapon, "qingmao", 910)
	run.awakening_pending = false
	for id in items:
		check(run.add_item(id), "equip " + id)
	var sim := Arena.new(run)
	sim.spawn_acc = -999.0
	sim.event_state.pillars.clear()
	run.cult.auto_stone = false
	run.cult.zhenyuan = 300.0
	run.cult.purified_essence = 0.0
	return sim


func _foe(sim: Arena, offset: Vector2, hp := 8000.0) -> Dictionary:
	sim._spawn_enemy({"hp": hp, "speed": 0.0}, false)
	var e: Dictionary = sim.enemies.back()
	e.pos = sim.player_pos + offset
	e.spawn_t = 0.0
	e.hp = hp
	e.max_hp = hp
	return e


func _fire(sim: Arena, target: Dictionary) -> void:
	var ws: Dictionary = sim.run.effective_weapon_stats(0, sim.cached_stats)
	ws.crit_chance = 0.0
	Cast.fire_weapon(sim, 0, sim.run.weapons[0], ws, target)


func _advance(sim: Arena, frames: int) -> void:
	for i in frames:
		sim.elapsed += 0.02
		Sword.tick(sim, 0.02)


func _resume(sim: Arena) -> Arena:
	var run := Run.new(defs, FANG, Sword.SWORD, "qingmao", 1)
	check(run.restore(bytes_to_var(var_to_bytes(sim.run.snapshot())), true), "resume run")
	var result := Snapshot.restore(run, bytes_to_var(var_to_bytes(Snapshot.capture(sim))))
	check(result != null, "resume sword state")
	return result


func _catalog() -> void:
	var sim := _arena(Sword.FLYING)
	var run: Run = sim.run
	var before: Dictionary = run.cult.proficiency.duplicate()
	var ws := run.effective_weapon_stats(0, run.compute_stats())
	check(run.add_item(PATTERN) and not Weave.eligible(run, PATTERN), "pattern is cosmetic")
	check(run.cult.proficiency == before and run.effective_weapon_stats(0, run.compute_stats()) == ws, "pattern does not train or buff")
	for id in [INTENT, HONE, REACH, HASTE, DAMAGE, MIGHT, HEART, SLASH, NURTURE]:
		var item: Dictionary = defs.items_by_id[id]
		var off := Run.SHOP_SYS.build_item_offer(run, item, 0.0)
		check(item.path == "sword" and item.can_loot and item.max_nb == 1 and Weave.eligible(run, id), "available " + id)
		check(run.add_item(id) and not run.add_item(id) and run.shop_offer_status(off).mode == "capped", "no stacking " + id)
	check(_resume(sim).run.items == run.items, "support inventory restored")
	for id in [Sword.SWORD, Sword.FLYING, Sword.BLADE]:
		var family: Dictionary = defs.weapons_by_id[id]
		check(family.tiers.size() == 4 and family.can_loot and run.weapon_role(id) == "attack", "shop family " + id)
		var last := 0.0
		for rank in range(1, 6):
			var entry := run._new_weapon_entry(id, mini(rank - 1, 3))
			entry.rank5 = rank == 5
			var data := run.weapon_tier_data(entry)
			check(run.get_weapon_gu_rank(entry) == rank and data.damage > last, "increasing rank " + id)
			last = data.damage
	var fast := run.effective_weapon_stats(0, run.compute_stats())
	run.soul.value = 700.0
	var trained := run.effective_weapon_stats(0, run.compute_stats())
	check(trained.cooldown < fast.cooldown and fast.cooldown < ws.cooldown and trained.projectile_speed == ws.projectile_speed,
		"soul and haste shorten recovery, not travel")
	check(trained.range == ws.range, "reach does not extend flight")
	var off := Run.SHOP_SYS.build_weapon_offer(run, defs.weapons_by_id[Sword.FLYING], 0)
	check(off.icon == "", "flying sword shop slot is intentionally blank")
	var old_offer := off.duplicate()
	old_offer.icon = defs.weapons_by_id[Sword.SWORD].icon
	var legacy := old_offer.duplicate()
	legacy.erase("path")
	run.shop_offers = [old_offer, legacy]
	run.shop_locked = [true, true]
	var restored := _resume(sim)
	check(restored.run.shop_offers.all(func(offer): return offer.icon == "") and restored.run.shop_locked == [true, true],
		"restoring locked offers cannot revive an old borrowed icon, even without a path")
	var timing := Run.SHOP_SYS.shop_weapon_timing(run, off, {"mode": "full"}, run.compute_stats())
	check(is_equal_approx(timing.cooldown, trained.cooldown), "shop and battle speed agree")
	run.marks.sword = 60
	run.marks.strength = 100
	check(is_equal_approx(Sword.damage_bonus(run), 0.10) and is_equal_approx(Sword.melee_mult(run), 1.15), "distinct mark scaling")
	run.marks.sword = 5000
	run.marks.strength = 5000
	check(is_equal_approx(Sword.damage_bonus(run), 0.22) and is_equal_approx(Sword.melee_mult(run), 1.25), "mark bonuses capped")


func _cosmetic() -> void:
	var moon := _arena("weapon_ri_moon_blade")
	var paths := int(moon.run.diverse_path_count())
	check(moon.run.add_item(PATTERN) and moon.run.diverse_path_count() == paths, "pattern grants no extra path")
	check(moon.run.add_item(HONE) and moon.run.diverse_path_count() == paths + 1, "real supports still count")
	var sim := _arena(Sword.SWORD, [PATTERN])
	var run: Run = sim.run
	var recipe := {"core_gu_id": Sword.SWORD, "morphology": "cone",
		"aux_list": [{"gu_id": PATTERN, "role": "finisher"}]}
	var result := run.preview_custom_km(recipe)
	check(not result.ok and "仅改变外观" in result.reason, "legacy preview explains the cosmetic restriction")
	check(not run.save_custom_km(recipe).ok, "legacy editor cannot record the pattern")
	var bp := Run.CUSTOM_KM.to_blueprint(recipe)
	check(not run.import_custom_km_blueprint(bp).ok and run.custom_killer_moves.is_empty(), "no cosmetic blueprint or draft")
	check(not moon.run.import_custom_km_blueprint(bp).ok, "missing core does not bypass the blueprint check")
	check(not Weave.eligible(run, PATTERN) and run.record_killer_move(0, [PATTERN, Sword.SWORD]) != "",
		"weave rejects cosmetic components")
	recipe.merge({"id": "custom_km_1", "is_custom": true, "active": true})
	run.custom_killer_moves.append(recipe)
	var loaded: Run = _resume(sim).run
	check(not loaded.custom_killer_moves[0].active and loaded.killer_moves.is_empty(), "old cosmetic recipe stays inactive")


func _close_and_return() -> void:
	var sim := _arena(Sword.SWORD, ["item_ri_sword_scabbard", "item_ri_sword_sharpener"])
	var front := _foe(sim, Vector2(155, 0))
	var rear := _foe(sim, Vector2(-80, 0))
	_fire(sim, front)
	check(sim.projectiles.size() == 1 and sim.projectiles[0].boomerang and sim.projectiles[0].return_speed_mult > 1.0,
		"legacy returning sword and scabbard")
	sim.projectiles.clear()
	sim.run.add_item(REACH)
	_fire(sim, front)
	check(sim.projectiles.is_empty() and front.hp < front.max_hp and rear.hp == rear.max_hp, "extended close cut respects arc")
	_fire(sim, front)
	check(sim.projectiles.size() == 6 and not sim.projectiles[0].boomerang, "third cast array spans both stances")
	sim.enemies.clear()
	sim.run.weapons[0].tier = 3
	_fire(sim, _foe(sim, Vector2(310, 0)))
	check(sim.projectiles.size() == 10 and sim.projectiles[-1].boomerang, "fourth rank still launches four returning swords")


func _intent_and_marks() -> void:
	var forms := _arena(Sword.SWORD, [INTENT, HONE, "item_ri_sword_scabbard", "item_ri_sword_sharpener"])
	var close := _foe(forms, Vector2(75, 0))
	close.is_dummy = true
	for hit in 3:
		check(Sword.intent_charge(forms, 0) == hit, "intent shows completed hits before close cut %d" % (hit + 1))
		_fire(forms, close)
	check(Sword.intent_charge(forms, 0) == 0 and forms.dummy_hits.size() == 4, "intent resets after the echo")
	check(forms.projectiles.size() == 6 and forms.projectiles.all(func(p): return not p.wopts.has("sword_intent")),
		"simultaneous sword array never inherits close-cut intent")
	check(not forms.item_runtime.has("hone_hits"), "training dummies never count towards honing")
	close.pos += Vector2(170, 0)
	_fire(forms, close)
	check(forms.projectiles[-1].boomerang and Sword.intent_charge(forms, 0) == 0, "returning swords do not charge intent")
	check(forms.trigger_right_skill(close.pos), "commanded sword against dummy")
	_advance(forms, 35)
	check(Sword.intent_charge(forms, 0) == 0 and not forms.item_runtime.has("hone_hits"), "commanded cut is not a close cut")
	var echoes := []
	for items in [[INTENT], [INTENT, DAMAGE, MIGHT]]:
		var sim := _arena(Sword.SWORD, items)
		sim.run.marks.sword = 90
		sim.run.marks.strength = 60
		var dummy := _foe(sim, Vector2(80, 0))
		dummy.is_dummy = true
		_fire(sim, dummy)
		_fire(sim, dummy)
		var fragile := _foe(sim, Vector2(80, 30), 1.0)
		var contacts := []
		sim.enemy_hit.connect(func(hit): contacts.append(hit.target_uid))
		_fire(sim, dummy)
		check(sim.dummy_hits.size() == 4 and contacts.count(dummy.uid) == 2, "third close hit releases one echo")
		check(contacts.count(fragile.uid) == 1 and not sim.enemies.has(fragile), "no echo against a dead target")
		check(sim.combo_count == 5, "four attacks and one kill; echo does not trigger another combo")
		echoes.append(sim.dummy_hits[-1].dmg)
	check(is_equal_approx(echoes[0], echoes[1]), "melee multipliers do not amplify intent")
	var grind := _arena(Sword.BLADE, [HONE])
	# Coincident victims stay in range through repeated radial knockback.
	var enemy := _foe(grind, Vector2.ZERO)
	_foe(grind, Vector2.ZERO)
	var marks := int(grind.run.marks.get("sword", 0))
	for i in 5:
		_fire(grind, enemy)
		grind.elapsed += 0.6
	check(grind.item_runtime.hone_hits == 5 and int(grind.run.marks.get("sword", 0)) == marks, "sweep counts once")
	grind = _resume(grind)
	for i in 22:
		_fire(grind, grind.enemies[0])
		grind.elapsed += 0.6
	check(grind.run.marks.sword == marks + 6 and grind.item_runtime.hone_hits == 18, "hone persists, then stops at the wave cap")
	var next := Arena.new(grind.run)
	check(not next.item_runtime.has("hone_hits") and next.run.marks.sword == marks + 6, "only earned marks persist between waves")


func _sweep() -> void:
	var sim := _arena(Sword.BLADE)
	var radius: float = sim.run.effective_weapon_stats(0, sim.cached_stats).range
	sim.run.add_item(REACH)
	check(sim.run.effective_weapon_stats(0, sim.cached_stats).range == radius, "reach excludes sweep")
	var rear := _foe(sim, Vector2(-85, 0))
	var side := _foe(sim, Vector2(0, 70))
	var far := _foe(sim, Vector2(radius + 20, 0))
	var prop := {"alive": true, "is_mine": true, "hp": 3.0, "pos": sim.player_pos - Vector2(10, 70)}
	sim.event_state.pillars.append(prop)
	Arena.CAST_SCHED.tick_weapons_and_kms(sim, 0.01, true, far.pos)
	check(rear.hp < rear.max_hp and side.hp < side.max_hp and far.hp == far.max_hp and sim.combo_count == 2, "one sweep all around")
	check(prop.hp == 2.0 and sim.projectiles.is_empty(), "sweep strikes a mine once")
	sim.gu_momentum = 60
	sim.enemy_shots = [{"pos": rear.pos}, {"pos": sim.player_pos + Vector2(300, 0)}]
	check(sim.trigger_right_skill(far.pos) and far.hp < far.max_hp and sim.enemy_shots.size() == 1, "empowered sweep clears only nearby shots")


func _flight() -> void:
	var sim := _arena(Sword.FLYING)
	var legacy := Snapshot.capture(sim)
	check(not legacy.weapon_runtime.has("sword_flights") and not legacy.item_runtime.has("sword_bait")
		and Snapshot.restore(sim.run, legacy) != null, "old snapshots need no sword fields")
	sim.run.cult.zhenyuan = sim.run.cult.zuida_zhenyuan
	var initial := float(sim.run.cult.zhenyuan)
	sim.combat_mode = "guigu"
	sim.guigu_fire_held = true
	_foe(sim, Vector2(510, 0))
	sim.step(0.02, Vector2.ZERO, true, sim.enemies[0].pos)
	check(not sim.trigger_right_skill() and sim.run.cult.zhenyuan == initial and sim.weapon_cds[0] == 0.0, "no cost without reachable target")
	var bystander := _foe(sim, Vector2(140, 0))
	var target := _foe(sim, Vector2(290, 0))
	check(Sword.target_for(sim, 380, Vector2.ZERO) == bystander, "auto prefers nearest")
	sim.step(0.02, Vector2.ZERO, true, target.pos)
	var flight: Dictionary = sim.weapon_runtime.sword_flights[0]
	var blade: Dictionary = flight.blades[0]
	check(blade.uid == target.uid and sim.projectiles.is_empty() and sim.run.cult.zhenyuan < initial, "paid manual lock, no projectile")
	var paid := float(sim.run.cult.zhenyuan)
	sim.weapon_cds[0] = 0.0
	Arena.CAST_SCHED.tick_weapons_and_kms(sim, 0.01, true, target.pos)
	check(not sim.trigger_right_skill() and sim.run.cult.zhenyuan == paid, "no relaunch or payment before return")
	target.pos += Vector2(0, 35)
	_advance(sim, 13)
	check(blade.phase == Sword.Phase.LOCKED and blade.point == target.pos and sim.combo_count == 0, "tracks only during approach")
	var arrived := _foe(sim, Vector2(290, 45))
	target.pos += Vector2(95, 0)
	var copy := _resume(sim)
	_advance(sim, 10)
	_advance(copy, 10)
	check(sim.combo_count == 1 and target.hp == target.max_hp and bystander.hp == bystander.max_hp and arrived.hp < arrived.max_hp, "lock can miss and hit a late arrival")
	check(copy.enemies[-1].hp == arrived.hp and copy.weapon_runtime == sim.weapon_runtime, "loaded lock strikes the same point once")
	var bad := Snapshot.capture(copy)
	bad.weapon_runtime.sword_flights[0].blades[0].point = Vector2(INF, 0)
	check(Snapshot.restore(copy.run, bad) == null, "reject corrupt flight")
	copy = _resume(sim)
	_advance(copy, 25)
	check(copy.combo_count == 1 and not Sword.busy(copy, 0), "no repeat damage while returning after load")
	var lost := _arena(Sword.FLYING)
	var foe := _foe(lost, Vector2(200, 0))
	_fire(lost, foe)
	_advance(lost, 8)
	lost.enemies.erase(foe)
	var replacement := _foe(lost, Vector2(200, 0))
	_advance(lost, 35)
	check(replacement.hp == replacement.max_hp and not Sword.busy(lost, 0) and not lost.weapon_runtime.has("sword_wear_0"),
		"lost target cancels the cut")
	var twin := _arena(Sword.SWORD, [SLASH, HEART])
	var a := _foe(twin, Vector2(125, 0))
	var b := _foe(twin, Vector2(-240, 0))
	check(twin.trigger_right_skill(b.pos), "sword right skill commands flight")
	var pair: Dictionary = twin.weapon_runtime.sword_flights[0]
	check(pair.blades.size() == 2 and pair.blades[0].uid == b.uid and pair.blades[1].uid == a.uid and pair.radius == flight.radius + 25,
		"heart splits targets, slash increases radius")
	pair.opts.crit_chance = 0.0
	_advance(twin, 45)
	check(is_equal_approx(a.max_hp - a.hp, (b.max_hp - b.hp) * 0.55) and b.hp < b.max_hp, "second blade has its own reduced damage")
	var pillar_sim := _arena(Sword.FLYING)
	var pillar := {"alive": true, "is_mine": true, "hp": 3.0, "pos": pillar_sim.player_pos + Vector2(200, 0)}
	pillar_sim.event_state.pillars.append(pillar)
	pillar_sim.step(0.02)
	_advance(pillar_sim, 40)
	check(pillar.hp == 2.0, "automatic flight can cut an arena pillar")


func _slots() -> void:
	var sim := _arena(Sword.FLYING)
	sim.run.soul.value = 700.0
	check(sim.run.add_weapon(Sword.FLYING), "two flying sword slots")
	sim._sync_weapon_arrays()
	var target := _foe(sim, Vector2(230, 0))
	_fire(sim, target)
	var first: Dictionary = sim.weapon_runtime.sword_flights[0]
	_fire(sim, target)
	check(is_same(first, sim.weapon_runtime.sword_flights[0]) and sim.recent_attacks.size() == 1,
		"a second launch cannot overwrite the same slot or create a replay")
	Cast.fire_weapon(sim, 1, sim.run.weapons[1], sim.run.effective_weapon_stats(1, sim.cached_stats), target)
	check(Sword.busy(sim, 0) and Sword.busy(sim, 1)
		and not is_same(first, sim.weapon_runtime.sword_flights[1]), "duplicate family has independent flights")
	sim = _resume(sim)
	check(sim.run.replace_weapon_in_slot(0, Sword.FLYING, 0), "replace with an identical copy")
	sim = _resume(sim)
	check(not Sword.busy(sim, 0) and Sword.busy(sim, 1), "only the replaced copy loses its lock")
	check(sim.run.replace_weapon_in_slot(1, Sword.BLADE, 0), "change from a flying sword to a sweep")
	_advance(sim, 35)
	check(not sim.weapon_runtime.has("sword_flights") and sim.enemies[0].hp == sim.enemies[0].max_hp,
		"changing Gu cancels pending hits and removes the last flight")
	_fire(sim, sim.enemies[0])
	sim.run.weapons.clear()
	var removed := Snapshot.capture(sim)
	check(sim.weapon_cds.is_empty() and not sim.weapon_runtime.has("sword_flights")
		and Snapshot.restore(sim.run, removed) != null, "removed slots leave a restorable arena")
	var ranged := _arena(Sword.SWORD, ["item_ri_sword_scabbard", "item_ri_sword_sharpener"])
	var far := _foe(ranged, Vector2(230, 0))
	_fire(ranged, far)
	_fire(ranged, far)
	check(ranged.run.replace_weapon_in_slot(0, Sword.SWORD, 0), "replace after two returning swords")
	_advance(ranged, 1)
	_fire(ranged, far)
	check(ranged.projectiles.size() == 3 and ranged.weapon_runtime.sw_arr_0 == 1, "new sword starts its own array count")


func _wear() -> void:
	var sim := _arena(Sword.FLYING, [HEART, NURTURE])
	var enemy := _foe(sim, Vector2(180, 0), 50000.0)
	for n in 18:
		_fire(sim, enemy)
		_advance(sim, 40)
		if n == 5:
			check(sim.item_runtime.sword_bait == 1 and not Sword.resting(sim, 0), "one bait per six volleys, regardless of blade count")
	check(sim.item_runtime.sword_bait == 0 and Sword.resting(sim, 0) and sim.weapon_cds[0] >= 2.0, "spent swords rest")
	sim = _resume(sim)
	sim.hp -= 4.0
	var hp := sim.hp
	sim._spawn_pickup(sim.player_pos, "fruit", 2)
	sim._tick_pickups(0.01)
	check(sim.hp > hp and not Sword.resting(sim, 0) and sim.weapon_cds[0] == 0.0, "fruit heals and immediately feeds a resting sword")
	for i in 5:
		sim._spawn_pickup(sim.player_pos, "fruit", 2)
	sim._tick_pickups(0.01)
	check(sim.item_runtime.sword_bait == Sword.MAX_BAIT, "extra fruit capped")


func _recovery() -> void:
	var sim := _arena(Sword.FLYING, [NURTURE])
	_foe(sim, Vector2(165, 0))
	sim.item_runtime.sword_bait = 0
	sim.weapon_runtime.sword_wear_0 = 5
	sim.step(0.02)
	sim.hold_gu_fire = true
	for frame in 25:
		sim.step(0.02)
	check(Sword.resting(sim, 0) and not sim.trigger_right_skill(), "sixth strike blocks right skill during recovery")
	var copy := _resume(sim)
	check(copy.weapon_cds == sim.weapon_cds and copy.weapon_cd_max == sim.weapon_cd_max
		and copy.weapon_runtime.sword_rest_0 == sim.weapon_runtime.sword_rest_0 and copy.item_runtime.sword_bait == 0,
		"save preserves rest deadline, cooldown and depleted bait")
	for frame in 120:
		copy.step(0.02)
		sim.step(0.02)
	check(not Sword.resting(copy, 0) and copy.weapon_cds[0] == 0.0 and copy.weapon_cds == sim.weapon_cds
		and copy.trigger_right_skill(), "loaded rest expires without replenishing bait or delaying the next cast")
	for key in ["sword_rest_0", "sword_wear_0", "sword_intent_0"]:
		var bad := Snapshot.capture(sim)
		bad.weapon_runtime[key] = NAN
		check(Snapshot.restore(sim.run, bad) == null, "reject malformed " + key)
	var bad_bait := Snapshot.capture(sim)
	bad_bait.item_runtime.sword_bait = Sword.MAX_BAIT + 1
	check(Snapshot.restore(sim.run, bad_bait) == null, "reject excess sword bait")
	sim.weapon_runtime.sword_wear_0 = 5
	Sword._wear(sim, 0)
	sim.run.replace_weapon_in_slot(0, Sword.SWORD, 0)
	_advance(sim, 1)
	check(not Sword.busy(sim, 0) and not sim.weapon_runtime.has("sword_wear_0")
		and sim.weapon_cds[0] == 0.0, "rest and wear belong to the old Gu")


func _weave() -> void:
	var sim := _arena(Sword.FLYING, [REACH, INTENT, MIGHT, HASTE, HEART])
	var run: Run = sim.run
	run.soul.value = 1400.0
	run.cult.proficiency.sword = 180.0
	check(run.add_weapon(Sword.BLADE) and Weave.role(run, HASTE) == "连催" and Weave.role(run, HEART) == "并催", "sword operators")
	check(Weave.build(run, 0, [HASTE, Sword.FLYING]).icon == "", "a flying sword recipe also keeps its icon blank")
	var draft := Weave.GRAPH.draft([HEART, Sword.BLADE, Sword.FLYING], [[0, 1], [0, 2]])
	var plan := Weave.build(run, 0, draft)
	check(plan.error == "" and plan.steps[0].shape == "环" and plan.steps[1].shape == "爆" and plan.minds == 1, "parallel circle and burst")
	check(run.record_killer_move(0, draft) == "", "record sword formula")
	sim._sync_weapon_arrays()
	sim.km_channel_enabled = true
	var foe := _foe(sim, Vector2(75, 0))
	check(sim.trigger_right_skill(foe.pos) and sim.is_channeling_km() and not Sword.busy(sim, 0), "right skill prioritizes the recorded move")
	sim._tick_km_channel(3.0)
	check(foe.hp < foe.max_hp and run.km_cooldowns.woven_0 > 0.0, "woven circle and burst execute")
	check(sim.trigger_right_skill(foe.pos) and Sword.busy(sim, 0), "cooling move falls back to a flight")


func _has_blade(shot: Image, center: Vector2, radius: float, tint: Color) -> bool:
	var box := Rect2i(Rect2(center, Vector2.ZERO).grow(radius)).intersection(Rect2i(Vector2i.ZERO, shot.get_size()))
	var guard := 0
	var edge := 0
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var c := shot.get_pixel(x, y)
			if c.r > 0.97 and absf(c.g - SwordArt.GOLD.g) < 0.02 and absf(c.b - SwordArt.GOLD.b) < 0.02:
				guard += 1
			if absf(c.r - tint.r) < 0.02 and absf(c.g - tint.g) < 0.02 and absf(c.b - tint.b) < 0.02:
				edge += 1
			if guard >= 4 and edge >= 4:
				return true
	return false


func _check_hud_icons(game, shot: Image, id: String) -> void:
	var idx: int = game.hits.find_custom(func(hit): return hit.id == "hud_right_skill")
	check(idx >= 0, "sword HUD visible")
	if idx < 0:
		return
	var center: Vector2 = game.hits[idx].rect.get_center()
	var screen := root.get_final_transform()
	# Sample the interiors of the two desktop diamonds, away from their labels
	# and cooldown rims. The other starters provide a positive icon control.
	for offset in [Vector2(-41, -35), Vector2(0, -4)]:
		var pos := Vector2i(screen * (center + offset))
		var radius := maxi(2, roundi(6.0 * screen.x.length()))
		var lo := 1.0
		var hi := 0.0
		for y in range(pos.y - radius, pos.y + radius):
			for x in range(pos.x - radius, pos.x + radius):
				var value := shot.get_pixel(x, y).v
				lo = minf(lo, value)
				hi = maxf(hi, value)
		check((hi - lo < 0.12) == (id == Sword.FLYING), "only flying sword leaves the HUD icon blank: %s %s" % [id, offset])


func _hub_frame(desk, label: String, point: Vector2, radius: float, height: float) -> void:
	var cam = desk.hub.depth_cam
	for depth in [false, true]:
		desk.brotato.depth_25d = depth
		desk.hub.show_fx = depth
		desk.queue_redraw()
		await process_frame
		await process_frame
		if "--capture" in OS.get_cmdline_user_args():
			var shot := root.get_texture().get_image()
			var screen := root.get_final_transform()
			var at: Vector2 = screen * cam.project(point, height if depth else 0.0)
			var name := "hub-%s-%d" % [label, int(depth)]
			check(cam.valid and cam.enabled == depth, "hub projection " + name)
			check(_has_blade(shot, at, radius * cam.scale_at(point) * screen.x.length(), SwordArt.JADE), "jade blade " + name)
			check(shot.save_png("user://%s.png" % name) == OK, "capture " + name)


func _hub(desk) -> void:
	var game = desk.brotato
	game.phase = game.Phase.NONE
	var hero: Dictionary = game.defs.characters_by_id[BAI]
	game.setup_char = game.defs.characters.find(hero)
	for id in [Sword.FLYING, Sword.SWORD]:
		game.setup_weapon = game._starting_weapons_for(hero).find(id)
		desk.hub.enter(game, desk.combat_audio)
		var hs = desk.hub.hub_sim
		hs.reset_dummy_stats()
		var sim: Arena = hs.sim
		var target: Vector2 = sim.enemies[0].pos
		check(sim.run.weapons[0].id == id, "hub starter " + id)
		hs.step(0.02, Vector2.ZERO, false, target)
		if id == Sword.FLYING:
			await _hub_frame(desk, "orbit", Sword.orbit(sim.player_pos, sim.elapsed, 0, 0), 28.0, 38.0)
		hs.step(0.02, Vector2.ZERO, true, target)
		for i in 6:
			hs.step(0.02, Vector2.ZERO, false, target)
		if id == Sword.FLYING:
			check(Sword.busy(sim, 0), "hub flight launched at dummy")
			for i in 20:
				if not Sword.busy(sim, 0) or sim.weapon_runtime.sword_flights[0].blades[0].phase == Sword.Phase.LOCKED:
					break
				hs.step(0.02, Vector2.ZERO, false, target)
			check(Sword.busy(sim, 0) and sim.weapon_runtime.sword_flights[0].blades[0].phase == Sword.Phase.LOCKED, "hub locks onto dummy")
			await _hub_frame(desk, "locked", target, 50.0, 38.0)
		else:
			check(not sim.projectiles.is_empty(), "hub returning sword launched")
			if not sim.projectiles.is_empty():
				await _hub_frame(desk, "volley", sim.projectiles[0].pos, 40.0, 36.0)
		for i in 50:
			hs.step(0.02, Vector2.ZERO, false, target)
		check(hs.dummy_total_damage > 0.0 and not Sword.busy(sim, 0), "hub hit and return " + id)
		desk.hub.exit()


func _scene() -> void:
	var desk = Main.instantiate()
	root.add_child(desk)
	desk.get_window().focus_exited.disconnect(desk._blur)
	desk.set_physics_process(false)
	desk.bgm_player.enabled = false
	desk.combat_audio.enabled = false
	var game = desk.brotato
	for pair in [[BAI, Sword.SWORD], [BAI, Sword.FLYING], [HEI, Sword.BLADE]]:
		check(game._starting_weapons_for(game.defs.characters_by_id[pair[0]]).has(pair[1]) \
			and game.meta.is_starting_weapon_unlocked(pair[0], pair[1]), "playable starter " + pair[1])
	game.phase = game.Phase.WAVE
	game.hud_layout = 1
	desk.art.enabled = true
	for id in [Sword.FLYING, Sword.SWORD, Sword.BLADE]:
		var sim := _arena(id, [PATTERN, HEART, NURTURE, INTENT])
		game.run = sim.run
		game.sim = sim
		var target := _foe(sim, Vector2(220, -118) if id == Sword.FLYING else Vector2(86, 26))
		_foe(sim, Vector2(-190, 105))
		_fire(sim, target)
		_advance(sim, 11 if id == Sword.FLYING else 4)
		sim._tick_fx(0.08)
		game.motion.sample(sim, 1.0)
		for depth in [true, false]:
			game.depth_25d = depth
			game.show_fx = depth
			desk.queue_redraw()
			await process_frame
			await process_frame
			check(not desk.paused, "unpaused sword scene " + id)
			if "--capture" in OS.get_cmdline_user_args():
				var shot := root.get_texture().get_image()
				_check_hud_icons(game, shot, id)
				if id == Sword.FLYING:
					var screen := root.get_final_transform()
					for blade in sim.weapon_runtime.sword_flights[0].blades:
						var at: Vector2 = game.depth_cam.project(blade.point, 38.0 if depth else 0.0)
						var radius: float = 95.0 * game.depth_cam.scale_at(blade.point) * screen.x.length()
						check(_has_blade(shot, screen * at, radius, SwordArt.VIOLET), "visible blade and guard at each target, depth=%s" % depth)
				check(shot.save_png("user://%s-%d.png" % [id, int(depth)]) == OK, "capture " + id)
	await _hub(desk)
	var msim := _arena(Sword.BLADE, [])
	msim.run.soul.value = 100.0
	check(msim.run.add_weapon(Sword.FLYING, 0) and msim.run.weapons.size() == 2, "equip second flying sword for slot migration")
	msim.weapon_cds.resize(2)
	msim.weapon_cd_max.resize(2)
	msim.sword_owners[1] = msim.run.weapons[1]
	msim.weapon_runtime["sword_wear_1"] = 5
	msim.weapon_runtime["sword_rest_1"] = 1.2
	msim.weapon_cds[1] = 0.7
	msim.weapon_cd_max[1] = 1.5
	msim.run.weapons.remove_at(0)
	msim.run._shift_slot_maps_after_remove(0)
	Sword.sync_slots(msim)
	check(int(msim.weapon_runtime.get("sword_wear_0", 0)) == 5
		and is_equal_approx(float(msim.weapon_runtime.get("sword_rest_0", 0.0)), 1.2)
		and not msim.weapon_runtime.has("sword_wear_1")
		and is_equal_approx(float(msim.weapon_cds[0]), 0.7),
		"removing earlier slot migrates flying sword wear/rest/cooldown")
	desk.queue_free()
	await process_frame
