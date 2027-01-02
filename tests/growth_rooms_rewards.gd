extends SceneTree

const F = preload("res://tests/growth_rooms_fixtures.gd")
const Rewards = preload("res://rules/growth/rooms/rewards.gd")
const Services = preload("res://rules/growth/rooms/services.gd")
const RM = preload("res://rules/growth/rooms/port.gd")
const Route = preload("res://rules/growth/rooms/route.gd")
const Snapshot = preload("res://rules/growth/rooms/snapshot.gd")
const Session = preload("res://rules/growth/integration/session.gd")
const Pickups = preload("res://rules/brotato/arena_pickups.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Ports = preload("res://rules/growth/integration/ports.gd")

var defs := Catalog.new()
var ports := Ports.new()
var checks := 0
var failures := 0
var opening: Dictionary
var fork: Dictionary
var snapshots := []
var live := "--r5-live" in OS.get_cmdline_user_args()


func _initialize() -> void:
	if check(defs.load_all(), "catalog") and check(ports.load_rules(), "registered room ports"):
		opening = F.sample("opening", defs)
		fork = F.sample("fork", defs)
		_previews()
		_first_two()
		_feeding_order()
		_safe_rooms()
		_receipts()
		_upgrades()
		_market()
		_forge()
		_events()
		_chapter_rewards()
		if live:
			_live(F.RELIC)
			_live(F.MINE)
			_write_snapshots()
	print("GROWTH_ROOMS_REWARDS checks=%d failures=%d" % [checks, failures])
	quit(1 if failures or not checks else 0)


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)
	return ok


func _previews() -> void:
	var choices: Array = opening.frame.choices + fork.frame.choices
	for i in choices.size():
		var room: Dictionary = F.route()[i]
		var choice: Dictionary = choices[i]
		for difficulty in Run.DIFFICULTY.ORDER:
			var offer := Rewards.preview(room, difficulty)
			check(offer.source == choice.source and not offer.has("clear_gold") \
				and not offer.has("xp") and not offer.safe, "%s %s door preview" % [difficulty, room.id])


# 独立控制击杀数和拾取数，核对无掉落时也不会凭空产生收益。
func _combat(run: Run, room: Dictionary, picked: int, kills: int, trail: Array = []) -> Dictionary:
	var gold_before := run.gold
	var hunt := Rewards.empty_hunt()
	for i in kills:
		Rewards.hunt(run, {"is_elite": false, "is_boss": false}, hunt)
	run.gold += picked
	var before_feed := run.gold
	run.cult.gu_feed_due = run.gu_upkeep_cost()
	if run.cult.gu_feed_due == 0 or run.settle_gu_upkeep():
		Run.FEEDING.bump_battle_serial(run.cult)
	else:
		Run.FEEDING.on_upkeep_unpaid(run)
	var context := {"room": room, "encounter_id": "%s:%s:1" % [F.ROLE, room.id],
		"trail": trail.duplicate(),
		"hp": opening.journal.hp, "gold_before": gold_before, "picked_gold": picked,
		"hunt": hunt, "upkeep": before_feed - run.gold}
	Ports.freeze(context)
	return context


func _snapshot(run: Run) -> Dictionary:
	return {"gold": run.gold, "mortal": run.refinement.materials.mortal, "level": run.level,
		"xp": roundf(run.xp * 10.0) / 10.0, "xp_next": run.xp_next, "pending": run.pending_levelups,
		"insight": run.insight_pending_levels, "battles": run.cult.get("feeding", {}).get("battle_serial", 0)}


# 控制普通敌数量验证成长曲线，真实走位与精英另测。
func _first_two() -> void:
	var original: Run = F.actor_copy(defs, opening.actor)
	var untouched := original.snapshot()
	var first: Run = F.actor_copy(defs, untouched)
	var context := _combat(first, opening.world.rooms[F.FIRST], 2, 10)
	var reward := Rewards.settle(first, context)
	if not check(reward.ok, "first room: " + reward.code):
		return
	var receipt: Dictionary = reward.value.settlement
	print("R5_SNAPSHOT ", context.encounter_id, " ", _snapshot(original), " -> ", _snapshot(first))
	check(original.snapshot() == untouched and opening.actor.gold == 30, "settlement leaves source actor untouched")
	check(reward.patch.is_empty() and reward.events.is_empty() and context.trail.is_empty(),
		"only RM can append to trail")
	check(receipt.room_id == F.FIRST and receipt.encounter_id == fork.journal.settlement.encounter_id \
		and not receipt.has("clear_gold") and receipt.xp == 50 and receipt.net_mortal == 0, "first hunt")
	check(receipt.picked_gold == 2 and not receipt.has("collected_gold") and receipt.upkeep == 2 \
		and receipt.net_gold == 0 and reward.value.hp == opening.journal.hp, "first split and net")
	check(_snapshot(first) == {"gold": 30, "mortal": 2, "level": 2, "xp": 28.0, "xp_next": 78.0,
		"pending": 1, "insight": 1, "battles": 1}, "first snapshot")
	check(first.levelup_choices.size() == 4 and first.insight_offers.size() == 3 \
		and receipt.pending_upgrades == Services.pending_upgrades(first), "unclaimed stat and insight choices")
	var post_first := first.snapshot()
	receipt.pending_upgrades[0].choices[0].value = -1
	receipt.pending_upgrades[1].choices.clear()
	check(first.snapshot() == post_first, "display receipt has no mutable references to actor choices")
	for id in [F.RELIC, F.MINE]:
		var relic: bool = id == F.RELIC
		var branch: Run = F.actor_copy(defs, post_first)
		context = _combat(branch, opening.world.rooms[id], 4 if relic else 2, 11, fork.rooms.trail)
		reward = Rewards.settle(branch, context)
		if not check(reward.ok, "%s: %s" % [id, reward.code]):
			continue
		print("R5_SNAPSHOT ", context.encounter_id, " ", _snapshot(first), " -> ", _snapshot(branch))
		receipt = reward.value.settlement
		check(not receipt.has("clear_gold") and receipt.net_mortal == 0 and receipt.xp == 55, id + " no free search")
		check(receipt.picked_gold == context.picked_gold and not receipt.has("collected_gold") \
			and receipt.upkeep == 2 and receipt.net_gold == (2 if relic else 0) \
			and branch.gold - first.gold == receipt.net_gold, id + " net")
		check(_snapshot(branch) == {"gold": 32 if relic else 30, "mortal": 2, "level": 3,
			"xp": 5.0, "xp_next": 109.0, "pending": 2, "insight": 2, "battles": 2}, id + " snapshot")
		check(branch.levelup_choices == first.levelup_choices and branch.insight_offers == first.insight_offers \
			and branch.rng.state == first.rng.state and branch.stats_bonus == first.stats_bonus \
			and receipt.pending_upgrades[0].count == 2 and receipt.pending_upgrades[1].count == 2,
			id + " more XP queues choices without reroll or activation")
		var after := branch.snapshot()
		var repeat := context.merged({"trail": [F.FIRST, id]}, true)
		check(Rewards.settle(branch, repeat).code == "already_claimed" and branch.snapshot() == after,
			id + " no second subsidy, XP or material")
		check(Services.choose_upgrade(branch, "levelup:0").code == "stale" and branch.snapshot() == after,
			id + " a bare slot cannot select an upgrade")
	check(first.snapshot() == post_first, "branch copies independent")


func _feeding_order() -> void:
	for amount in [0, 1, 2]:
		var run: Run = F.actor_copy(defs, opening.actor)
		run.gold = 0
		run.refinement.injured_weapons = {"slot_0": 2, "slot_1": 1}
		var context := _combat(run, opening.world.rooms[F.FIRST], amount, 2)
		var reward := Rewards.settle(run, context)
		if not check(reward.ok, "feed after collecting %d" % amount):
			continue
		var receipt: Dictionary = reward.value.settlement
		var paid := 2 if amount == 2 else 0
		check(receipt.upkeep == paid and receipt.upkeep_due == 2 - paid and run.is_weapon_hungry(0) == (paid == 0) \
			and run.cult.feeding.battle_serial == 1, "feeding only uses carried gold")
		check(run.gold == amount - paid and receipt.net_gold == run.gold \
			and is_equal_approx(run.xp, 10.0), "only kills give XP")
		check(run.refinement.injured_weapons == {"slot_0": 1}, "heal injuries once per victory")
	# 战中另花过元石时，净增取实际余额差，不能只把收益栏相加。
	var spent: Run = F.actor_copy(defs, opening.actor)
	spent.gold -= 3
	var bill := _combat(spent, opening.world.rooms[F.FIRST], 2, 1).merged({"gold_before": opening.actor.gold}, true)
	var result := Rewards.settle(spent, bill)
	check(result.ok and result.value.settlement.net_gold == -3 and spent.gold == 27 \
		and result.value.settlement.picked_gold == 2, "separate spending from pickup credit")


func _safe_rooms() -> void:
	for sample in [[4, "a", "shop_room"], [7, "a", "forge_room"], [4, "b", "event_room"]]:
		var run: Run = F.actor_copy(defs, opening.actor)
		run.refinement.injured_weapons = {"slot_0": 2}
		run.refinement.caravan_buys_wave = 3
		if sample[2] == "event_room":
			run.gain_xp(run.xp_next)
			Services.prepare_upgrades(run)
		var pending := Services.pending_upgrades(run)
		var room := {"id": "c1.r%02d.%s" % [sample[0], sample[1]], "chapter": 1, "depth": sample[0], "room_type": sample[2]}
		var trail := []
		for i in range(1, room.depth):
			trail.append("c1.r%02d.a" % i)
		var maximum := float(run.compute_stats().max_hp)
		var hp := maximum - 0.5 if room.room_type == "forge_room" else 1.0
		var context := {"room": room, "trail": trail, "encounter_id": "", "hp": hp,
			"gold_before": run.gold, "picked_gold": 0, "collected_gold": 0, "upkeep": 0}
		var before := run.snapshot()
		check(not Rewards.settle(run, context.merged({"upkeep": 1}, true)).ok and run.snapshot() == before,
			"safe entry rejects a battle bill before mutation")
		var result := Rewards.settle(run, context)
		if not check(result.ok, room.room_type + " safe entry"):
			continue
		var receipt: Dictionary = result.value.settlement
		print("R5_SAFE ", room.id, " ", room.room_type, " hp=", hp, "->", result.value.hp,
			"/", maximum, " gold=", receipt.net_gold)
		check(result.value.hp == hp and not receipt.has("healed"), room.room_type + " no passive heal")
		check(not receipt.has("clear_gold") and receipt.net_gold == 0 and run.gold == before.gold \
			and receipt.xp == 0 and receipt.upkeep == 0 and receipt.pending_upgrades == pending, room.room_type + " visit only")
		check(run.wave == before.wave and run.cult.get("feeding") == before.cult.get("feeding") \
			and run.refinement.injured_weapons == before.refinement.injured_weapons and run.xp == before.xp \
			and run.rng.state == before.rng_state and run.cult.zhenyuan == before.cult.zhenyuan, "no battle clock or upkeep")
		check(run.refinement.caravan_buys_wave == 3, "visiting a market does not mutate wave counters")
		if room.room_type == "shop_room":
			run.refinement.caravan_buys_wave = 1
		var after := run.snapshot()
		var again := context.merged({"trail": trail + [room.id], "hp": result.value.hp}, true)
		check(Rewards.settle(run, again).code == "already_claimed" and run.snapshot() == after, "no repeat heal or gold")
		_service_bounds(run, room, again.trail)


func _service_bounds(run: Run, room: Dictionary, trail: Array) -> void:
	# 借 X0 保底房形校验脚点，安全房不在本轮实际铺设的前两房内。
	var shape: Dictionary = opening.world.rooms[F.FIRST].merged(room, true)
	var world: Dictionary = opening.world.merged({"rooms": {room.id: shape}}, true)
	var state := {"world": world, "rooms": {"trail": trail, "picked": "", "services": {}},
		"nav": {"site": shape.site, "pos": F.center(shape.inside)}, "combat": {"status": "idle"},
		"journal": {"commands": {}}}
	var before := run.snapshot()
	var options := Services.service_options(run, state, room.id)
	if not check(Services.can_use(state, room.id) and not options.is_empty() \
			and Services.service(run, state, room.id, "offer").code == "stale" \
			and run.snapshot() == before and state.rooms.services.is_empty(), "optional service, no automatic transaction"):
		return
	var option: String = options[0].option_id
	state.nav.pos = F.center(shape.outside)
	_blocked(run, state, room.id, option, "must be inside latest room")
	state.nav.pos = {}
	_blocked(run, state, room.id, option, "cannot locate foot")
	state.nav.pos = F.center(shape.inside)
	state.nav.erase("site")
	_blocked(run, state, room.id, option, "missing nav site")
	state.nav.site = "wrong-site"
	_blocked(run, state, room.id, option, "inconsistent position and site")
	state.nav.site = shape.site
	shape.site = "wrong-site"
	_blocked(run, state, room.id, option, "wrong room site in the same layout")
	shape.site = state.nav.site
	state.combat.clear()
	_blocked(run, state, room.id, option, "missing combat status")
	state.combat.status = "active"
	_blocked(run, state, room.id, option, "no service during combat")
	state.combat.status = "won"
	check(Services.can_use(state, room.id), "can return to latest room before claiming")
	state.rooms.services[room.id] = option
	if room.room_type == "shop_room":
		check(Services.can_use(state, room.id) and Services.service_options(run, state, room.id).size() == options.size() - 1 \
			and Services.service(run, state, room.id, option).code == "already_claimed", "one item sold")
	else:
		_blocked(run, state, room.id, option, "claimed service unavailable", "already_claimed")
	state.rooms.services.clear()
	state.rooms.picked = "next"
	_blocked(run, state, room.id, option, "service closes when next room picked")
	state.rooms.picked = ""
	state.rooms.trail = trail + ["next"]
	check(Services.can_use(state, room.id) and Services.service_options(run, state, room.id) == options, "return after next room")


func _blocked(run: Run, state: Dictionary, id: String, option: String, label: String, code := "blocked") -> void:
	var before := run.snapshot()
	var rooms: Dictionary = state.rooms.duplicate(true)
	check(not Services.can_use(state, id) and Services.service_options(run, state, id).is_empty() \
		and Services.service(run, state, id, option).code == code and run.snapshot() == before \
		and rooms == state.rooms and state.journal.commands.is_empty(), label)


func _upgrades() -> void:
	var run: Run = F.actor_copy(defs, fork.actor)
	var first := Services.pending_upgrades(run)
	run.gain_xp(run.xp_next - run.xp)
	Services.prepare_upgrades(run)
	var groups := Services.pending_upgrades(run)
	check(groups[0].option_ids == first[0].option_ids and groups[1].option_ids == first[1].option_ids \
		and groups[0].count == 2 and groups[1].count == 2, "queued levels preserve both unclaimed offers")
	var before := run.snapshot()
	Services.prepare_upgrades(run)
	check(Services.pending_upgrades(run) == groups and run.snapshot() == before, "prepared offers never reroll")
	for id in ["", "levelup:2:bogus", "levelup:3:stat_armor", "insight:2:made_up", "insight:2:skip:extra"]:
		check(not Services.choose_upgrade(run, id).ok and run.snapshot() == before, "invalid upgrade: " + id)
	var damaged: Run = F.actor_copy(defs, before)
	damaged.levelup_choices[0].value += 1
	damaged.insight_offers[0] = "unknown"
	var corrupt := damaged.snapshot()
	check(not Services.choose_upgrade(damaged, groups[0].option_ids[0]).ok \
		and not Services.choose_upgrade(damaged, "insight:2:unknown").ok and damaged.snapshot() == corrupt,
		"invalid saved offers do not mint stats, reroll or consume an opportunity")
	var capped: Run = F.actor_copy(defs, before)
	capped.insight[groups[1].choices[0]] = Run.DAO.MAX_INSIGHT
	var full := capped.snapshot()
	check(Services.choose_upgrade(capped, groups[1].option_ids[0]).code == "unmet" and capped.snapshot() == full,
		"capped insight cannot silently spend a choice")
	var stats := run.compute_stats()
	var choice: Dictionary = groups[0].choices[0]
	var expected := run.compute_stats({}, "", choice)
	var stat_id: String = groups[0].option_ids[0]
	var picked := Services.choose_upgrade(run, stat_id)
	if not check(picked.ok and picked.value.stat == choice.stat and picked.value.gain == choice.value \
			and run.compute_stats() == expected and expected != stats and run.pending_levelups == 1 \
			and run.insight_pending_levels == 2, "stat pick affects real combat stats"):
		return
	_record("stat", before, run, picked.value)
	print("R5_STAT ", stat_id, " ", stats[choice.stat], "->", expected[choice.stat], " pending=2/2->1/2")
	before = run.snapshot()
	check(Services.choose_upgrade(run, stat_id).code == "stale" \
		and Services.choose_upgrade(run, groups[0].option_ids[1]).code == "stale" and run.snapshot() == before,
		"double stat click cannot consume the next level")
	var restored: Run = F.actor_copy(defs, bytes_to_var(var_to_bytes(before)))
	check(picked.value.pending_upgrades == Services.pending_upgrades(restored) and restored.rng.state == run.rng.state \
		and restored.compute_stats() == expected, "restore without reroll or stat loss")
	var path: String = groups[1].choices[0]
	var insight_id: String = groups[1].option_ids[0]
	var gain := restored.preview_level_insight(path)
	picked = Services.choose_upgrade(restored, insight_id)
	if not check(picked.ok and picked.value.gain == gain.insight_gain and picked.value.marks_gain == gain.marks_gain \
			and restored.insight[path] == gain.after \
			and restored.marks[path] == before.marks[path] + gain.marks_gain \
			and restored.insight_pending_levels == 1 and restored.pending_levelups == 1, "insight and marks applied once"):
		return
	_record("insight", before, restored, picked.value)
	print("R5_INSIGHT ", insight_id, " ", before.insight[path], "->", restored.insight[path],
		" marks=", before.marks[path], "->", restored.marks[path], " pending=1/2->1/1")
	before = restored.snapshot()
	restored = F.actor_copy(defs, bytes_to_var(var_to_bytes(before)))
	check(restored.snapshot() == before and Services.pending_upgrades(restored) == picked.value.pending_upgrades,
		"restore confirmed insight, marks, RNG and queued offers")
	check(Services.choose_upgrade(restored, insight_id).code == "stale" \
		and Services.choose_upgrade(restored, groups[1].skip_id).code == "stale" \
		and restored.snapshot() == before, "old insight choice and skip cannot consume next offer")
	var remaining := Services.pending_upgrades(restored)
	picked = Services.choose_upgrade(restored, remaining[0].option_ids[0])
	check(picked.ok and restored.pending_levelups == 0 and restored.insight_pending_levels == 1, "finish stat queue")
	_record("stat", before, restored, picked.value)
	before = restored.snapshot()
	picked = Services.choose_upgrade(restored, remaining[1].skip_id)
	check(picked.ok and picked.value.skipped and restored.insight == before.insight and restored.marks == before.marks \
		and Services.pending_upgrades(restored).is_empty(), "explicitly skip final insight")
	_record("skip", before, restored, picked.value)
	before = restored.snapshot()
	restored = F.actor_copy(defs, bytes_to_var(var_to_bytes(before)))
	Services.prepare_upgrades(restored)
	check(Services.pending_upgrades(restored).is_empty() and Services.choose_upgrade(restored, remaining[1].skip_id).code == "stale" \
		and restored.snapshot() == before, "no spent choices reappear after restore")
	print("R5_UPGRADES ", stat_id, " +", choice.value, " ", insight_id, " +", gain.insight_gain, " pending=0/0")


# 受控安全房：R1 真实种子及房次，借 X0 的空房形核验脚点。独立调用正式 RM.service 取得领取补丁。
func _rest(run: Run, id: String, seed_value := 0) -> Dictionary:
	var route := Route.build(defs, seed_value, run.arena_id)
	var index := route.find_custom(func(entry): return entry.id == id)
	if not check(index >= 0, "route contains " + id):
		return {}
	var room: Dictionary = opening.world.rooms[F.FIRST].merged(route[index], true)
	room.gate_id = id + ":gate"
	var progress := RM.initial_state()
	for entry in route:
		if entry.depth >= room.depth:
			break
		if entry.slot == 0:
			progress.trail.append(entry.id)
	run.game_mode = "growth"
	run.awakening_pending = false
	run.wave = Route.quota(room, run.difficulty_id).wave
	var paid := Rewards.settle(run, {"room": room, "encounter_id": "", "trail": progress.trail,
		"hp": 1, "gold_before": run.gold, "picked_gold": 0, "collected_gold": 0, "upkeep": 0})
	if not check(room.id == id and paid.ok and paid.value.settlement.safe, id + " enter safe room"):
		return {}
	progress.trail.append(id)
	for visited in progress.trail:
		progress.attempts[visited] = 1
	progress.revision = 2 * room.depth
	var state := {"meta": {"character_id": F.ROLE, "generator_version": 2, "start_arena_id": run.arena_id},
		"world": opening.world.merged({"rooms": {id: room}, "start_arena_id": run.arena_id}, true),
		"terrain": opening.terrain, "water": opening.water,
		"nav": {"site": room.site, "pos": F.center(room.inside)}, "rooms": progress, "combat": {"status": "idle"},
		"journal": {"commands": {}, "hp": paid.value.hp, "settlement": paid.value.settlement}}
	Ports.freeze(state)
	return state


func _reject(run: Run, state: Dictionary, option: String, code: String, reason := "") -> void:
	var before := run.snapshot()
	var id: String = state.rooms.trail.back()
	if not reason.is_empty():
		check(Services.service_options(run, state, id).any(func(o): return o.option_id == option and o.reason == reason),
			option + " explains: " + reason)
	var result := Services.service(run, state, id, option)
	check(result.code == code and (code != "unmet" or not result.value.get("reason", "").is_empty()) \
		and (reason.is_empty() or result.value.reason == reason) \
		and result.patch.is_empty() and result.events.is_empty() and run.snapshot() == before \
		and state.rooms.services.is_empty() and state.journal.commands.is_empty(), option + " rejected: " + code)


func _claim(run: Run, state: Dictionary, option: String) -> Dictionary:
	var id: String = state.rooms.trail.back()
	var before := run.snapshot()
	var pending := Services.pending_upgrades(run)
	var view := Services.service_options(run, state, id)
	check(view.any(func(o): return o.option_id == option and o.room_id == id) and run.snapshot() == before,
		option + " read-only preview")
	var alternate := option
	for preview in view:
		if preview.option_id != option:
			alternate = preview.option_id
		preview.price = 0
		preview.option_id = "wrong"
	# 受控调用 X 的候选事务，故意让 R5 成功后 RM 拒绝。丢弃副本，同号重试。
	var bridge := Session.new(defs, "")
	var current := state.merged({"actor": bridge._restore_actor(before)})
	var command := "r5:" + id
	var args := {"room_id": id, "option_id": option, "expected_revision": state.rooms.revision}
	var tx := bridge._begin(current, command)
	var discarded: Run = bridge._restore_actor(before)
	var trial := Services.service(discarded, bridge._view(tx.next), id, option)
	var stale := bridge._apply(tx, "RM", "service", args.merged({"expected_revision": -1}, true))
	check(trial.ok and stale.code == "stale" and tx.patch.is_empty() and current.actor.snapshot() == before \
		and current.rooms.services.is_empty() and current.journal.commands.is_empty(), option + " discard on RM failure")
	tx = bridge._begin(current, command)
	var paid := Services.service(run, bridge._view(tx.next), id, option)
	if not check(paid.ok and paid.patch.is_empty() and paid.events.is_empty() and state.rooms.services.is_empty(),
			option + " candidate payment " + str(paid)):
		return {}
	var marked := bridge._apply(tx, "RM", "service", args)
	if not check(marked.ok and marked.patch.rooms.services[id] == option \
			and marked.patch.rooms.revision == state.rooms.revision + 1, option + " RM receipt: " + marked.code):
		return {}
	check(tx.next.rooms == marked.patch.rooms and run.snapshot() == discarded.snapshot() \
		and current.actor.snapshot() == before and current.rooms.services.is_empty(), option + " single retry effect")
	var value: Dictionary = paid.value
	check(value.net_gold == run.gold - before.gold and value.net_mortal == run.refinement.materials.mortal \
		- before.refinement.materials.mortal and value.net_zhenyuan == run.cult.zhenyuan - before.cult.zhenyuan \
		and value.net_spirit == run.refinement.materials.spirit - before.refinement.materials.spirit \
		and run.rng.state == before.rng_state and Services.pending_upgrades(run) == pending \
		and run.level == before.level and run.xp == before.xp and run.xp_next == before.xp_next \
		and run.cult.get("feeding") == before.cult.get("feeding"), option + " separate service ledger")
	tx.next.actor = run
	tx.next.journal.commands = state.journal.commands.merged({command: true})
	_record(id + ":" + option, before, run, value, tx.next.rooms)
	_check_service_replay(bridge, tx.next, args, command, alternate)
	print("R5_SERVICE ", run.arena_id, " ", id, " ", option, " gold=", before.gold, "->", run.gold,
		" mortal=", before.refinement.materials.mortal, "->", run.refinement.materials.mortal,
		" spirit=", before.refinement.materials.spirit, "->", run.refinement.materials.spirit,
		" level=", run.level, " xp=", snappedf(run.xp, 0.1), " pending=", run.pending_levelups, "/", run.insight_pending_levels,
		" battles=", run.cult.get("feeding", {}).get("battle_serial", 0), " nurtured=", run.refinement.nurtured_weapons.keys(),
		" essence=", before.cult.zhenyuan, "->", run.cult.zhenyuan, " ", value.message)
	return value


func _check_service_replay(bridge: Session, state: Dictionary, args: Dictionary, command: String, alternate: String) -> void:
	# A 版存档校验尚不接受服务房。序列化人物、RM 补丁和命令账，不伪造正式 v2 存档。
	var id: String = args.room_id
	var option: String = args.option_id
	var saved: Dictionary = bytes_to_var(var_to_bytes({"actor": state.actor.snapshot(), "rooms": state.rooms,
		"journal": state.journal}))
	var readback: Run = bridge._restore_actor(saved.actor)
	var resumed := state.merged({"actor": readback, "rooms": saved.rooms, "journal": saved.journal}, true)
	check(RM.resolve("service", resumed, args.merged({"character_id": "other", "command_id": command})).code == "stale",
		option + " wrong character rejected before command replay")
	var duplicate := ports.invoke("RM", "service", resumed, args, command)
	check(ports.invoke("RM", "service", resumed, args, command + ":old").code == "stale", option + " stale revision")
	var retry := args.merged({"expected_revision": saved.rooms.revision}, true)
	var changed := retry.merged({"option_id": alternate}, true)
	var shop: bool = state.world.rooms[id].room_type == "shop_room"
	check(duplicate.ok and duplicate.value.get("duplicate") == true and duplicate.patch.is_empty() \
		and ports.invoke("RM", "service", resumed, retry, command + ":retry").code == "already_claimed" \
		and ports.invoke("RM", "service", resumed, changed, command + ":other").code == ("ok" if shop else "already_claimed"),
		option + " duplicate, alternate option and new command")
	var after := readback.snapshot()
	var away := resumed.merged({"nav": state.nav.merged({"pos": F.center(state.world.rooms[id].outside)}, true)}, true)
	check(Services.service_options(readback, away, id).is_empty() and Services.can_use(resumed, id) == shop,
		option + " only markets retain other stock")
	check(Services.service_options(readback, resumed, id).is_empty() != shop \
		and Services.service(readback, resumed, id, option).code == "already_claimed" \
		and (shop or Services.service(readback, resumed, id, alternate).code == "already_claimed") \
		and resumed.journal.commands == {command: true} and readback.snapshot() == after and after == state.actor.snapshot() \
		and Services.pending_upgrades(readback) == state.journal.settlement.pending_upgrades, option + " no repeat after restore")
	var replay := Rewards.settle(readback, {"room": state.world.rooms[id], "encounter_id": "%s:%s:2" % [F.ROLE, id],
		"trail": resumed.rooms.trail, "hp": resumed.journal.hp, "gold_before": readback.gold,
		"picked_gold": 0, "collected_gold": 0, "upkeep": 0})
	check(replay.code == "already_claimed" and readback.snapshot() == after, option + " retry cannot reset stock or rewards")


func _owned(run: Run, id: String) -> int:
	return int(run.items.get(id, 0)) + run.weapons.filter(func(w): return w.id == id).size()


func _market() -> void:
	var run: Run = F.actor_copy(defs, fork.actor)
	run.refinement.caravan_buys_wave = 2
	var state := _rest(run, "c1.r04.a")
	var offers := Services.service_options(run, state, "c1.r04.a")
	check(run.refinement.caravan_buys_wave == 2 and offers.any(func(o): return o.option_id == "material:mortal" and o.price == 10) \
		and offers.any(func(o): return o.option_id == "material:spirit" and o.price == 22) \
		and offers.any(func(o): return o.option_id == "material:rare" and o.price == 45), "market prices and new allowance")
	var rich: Run = F.actor_copy(defs, run.snapshot())
	rich.gold = 67
	check(_claim(rich, state, "material:spirit").net_spirit == 1 and _claim(rich, state, "material:rare").net_rare == 1 \
		and rich.gold == 0, "early access at actual price")
	_reject(run, state, "material:rare", "unmet", "元石不足")
	_reject(run, state, "material:mortal:0", "stale")
	_reject(run, state, "supply:item_ri_jade_skin_gu", "stale")
	var poor: Run = F.actor_copy(defs, run.snapshot())
	poor.gold = 0
	_reject(poor, state, "material:mortal", "unmet", "元石不足")
	_reject(poor, state, "supply:item_ri_little_light_gu", "unmet")
	var paid := _claim(run, state, "material:mortal")
	check(paid.get("net_gold") == -10 and paid.get("price") == 10 and paid.get("net_mortal") == 1 \
		and run.refinement.caravan_buys_wave == 2,
		"buy one material using the caravan table")
	state = _rest(run, "c1.r06.a")
	check(run.refinement.caravan_buys_wave == 2, "markets keep independent inventories")
	for id in ["c1.r06.a", "c1.r07.b"]:
		if id == "c1.r07.b":
			state = _rest(run, id)
		var held := _owned(run, "item_ri_little_light_gu")
		paid = _claim(run, state, "supply:item_ri_little_light_gu")
		check(paid.get("net_gold") == -10 and paid.get("item_id") == "item_ri_little_light_gu" \
			and _owned(run, "item_ri_little_light_gu") == held + 1, "moon blade supply")
		run = F.actor_copy(defs, bytes_to_var(var_to_bytes(run.snapshot())))
	check(run.cult.get("chapter1_light_grants") == 2 and not Services.service_options(run, state, "c1.r07.b").any(
		func(o): return o.kind == "supply"), "no further supply after two grants")
	var boar := Run.new(defs, F.TEMPLATE.char_id, "weapon_ri_white_boar_gu", "qingmao", 0)
	state = _rest(boar, "c1.r04.a")
	paid = _claim(boar, state, "supply:item_ri_jade_skin_gu")
	check(paid.get("net_gold") == -14 and paid.get("item_id") == "item_ri_jade_skin_gu" \
		and _owned(boar, "item_ri_jade_skin_gu") == 1, "white boar supply")


func _forge() -> void:
	var run: Run = F.actor_copy(defs, fork.actor)
	var state := _rest(run, "c1.r07.a")
	var target := "nurture:0:" + str(run.weapons[0].id)
	_reject(run, state, "nurture:0:wrong_weapon", "stale")
	_reject(run, state, "nurture:-1:weapon_ri_moon_blade", "stale")
	_reject(run, state, "material:mortal", "stale")
	var poor: Run = F.actor_copy(defs, run.snapshot())
	poor.refinement.materials.mortal = 0
	_reject(poor, state, target, "unmet", "需要 1 凡材")
	var weapon := run.effective_weapon_stats(0, run.compute_stats())
	var cost := run.weapon_essence_cost(0, weapon)
	var paid := _claim(run, state, target)
	check(paid.get("mode") == "nurture" and paid.get("net_mortal") == -1 and run.refinement.nurtured_weapons == {"slot_0": true} \
		and run.weapon_essence_cost(0, weapon) < cost, "one mortal protects selected slot and reduces cost")
	state = _rest(run, "c1.r08.c")
	_reject(run, state, target, "unmet", "已完成护持")
	run.refinement.injured_weapons = {"slot_0": 2, "slot_1": 1}
	paid = _claim(run, state, "nurture:1:" + str(run.weapons[1].id))
	check(paid.get("mode") == "heal" and paid.get("net_mortal") == -1 \
		and run.refinement.injured_weapons == {"slot_0": 2}, "heal only the chosen weapon")


func _events() -> void:
	var run: Run = F.actor_copy(defs, fork.actor)
	var state := _rest(run, "c1.r04.b")
	_reject(run, state, "event:stone_forest_cave:rest_essence", "stale")
	var other: Run = F.actor_copy(defs, run.snapshot())
	other.gold = 5
	_reject(other, state, "event:qingmao_flower_wine:little_light", "unmet")
	other.gold = 6
	var paid := _claim(other, state, "event:qingmao_flower_wine:little_light")
	check(paid.get("net_gold") == -6 and other.gold == 0 and _owned(other, "item_ri_little_light_gu") == 1,
		"event price differs from supply price")
	paid = _claim(run, state, "event:qingmao_flower_wine:liquor_clue")
	check(paid.get("net_gold") == 12 and paid.get("net_mortal") == 1 \
		and run.refinement.partial_recipes.has("qingmao_liquor_clue") \
		and run.cult.dungeon_events_done["4"] == "liquor_clue", "flower wine recipe and reward")
	_reject(run, state, "event:qingmao_flower_wine:liquor_clue", "stale")
	state = _rest(run, "c1.r09.a")
	run.gold = 0
	paid = _claim(run, state, "event:qingmao_flower_wine:leave")
	check(paid.get("net_gold") == 0 and paid.get("net_mortal") == 0 and run.cult.dungeon_events_done["9"] == "leave",
		"later event may be left at no cost")
	var stone := Run.new(defs, F.TEMPLATE.char_id, F.TEMPLATE.weapon_id, "stone_forest", 17)
	state = _rest(stone, "c1.r03.a", 17)
	stone.cult.zhenyuan = 29.0
	_reject(stone, state, "event:stone_forest_cave:chase_hidden", "unmet")
	stone.cult.zhenyuan = 30.0
	paid = _claim(stone, state, "event:stone_forest_cave:chase_hidden")
	check(paid.get("net_zhenyuan") == -30 and paid.get("net_mortal") == 2 and paid.get("net_spirit") == 1 \
		and stone.refinement.materials.spirit == 1 \
		and stone.refinement.dao_materials.get("space") == 1, "stone forest pays essence for three materials")
	state = _rest(stone, "c1.r07.c", 17)
	for missing in [5.0, 0.0, 5.25, 100.0]:
		var resting: Run = F.actor_copy(defs, stone.snapshot())
		resting.cult.zhenyuan = resting.cult.zuida_zhenyuan - missing
		if missing == 5.0:
			for i in 28:
				resting.add_log("before %d" % i)
		var history := resting.log.duplicate()
		var gain := minf(missing, 80.0)
		var detail := "真元+%s、元石+10" % gain
		var options := Services.service_options(resting, state, "c1.r07.c")
		check(options.any(func(o): return o.choice_id == "rest_essence" and o.detail == detail) and resting.log == history,
			"rest preview accounts for the cap: " + detail)
		paid = _claim(resting, state, "event:stone_forest_cave:rest_essence")
		var message := "留元静息 · " + detail
		history.append(message)
		check(paid.get("net_gold") == 10 and paid.get("net_zhenyuan") == gain and paid.get("message") == message \
			and resting.log == history.slice(-28) and resting.cult.dungeon_events_done["7"] == "rest_essence",
			"rest receipt and a single persisted log line: " + message)


func _receipts() -> void:
	var run: Run = F.actor_copy(defs, opening.actor)
	var context := _combat(run, opening.world.rooms[F.FIRST], 0, 0)
	var before := run.snapshot()
	check(Snapshot.validate(fork.save, fork.world).ok, "X0 fork trail, events and cleared_nests agree")
	var no_trail: Dictionary = fork.save.duplicate(true)
	no_trail.rooms.trail.clear()
	check(not Snapshot.validate(no_trail, fork.world).ok, "events and cleared_nests cannot replace trail")
	for key in ["events", "cleared_nests"]:
		var damaged: Dictionary = fork.save.duplicate(true)
		if key == "events":
			damaged.journal.events.clear()
		else:
			damaged.combat.cleared_nests.clear()
		check(not Snapshot.validate(damaged, fork.world).ok, "reject mismatch with " + key)
		var issued := context.merged({"trail": damaged.rooms.trail}, true)
		check(Rewards.settle(run, issued).code == "already_claimed" and run.snapshot() == before,
			"trail sufficient without " + key)
	for invalid in [{"trail": null}, {"hp": 0}, {"hp": NAN}, {"encounter_id": ""}, {"upkeep": -1},
			{"room": opening.world.rooms[F.RELIC]}, {"room": context.room.merged({"room_type": "unknown"}, true)}]:
		var result := Rewards.settle(run, context.merged(invalid, true))
		check(not result.ok and result.value.is_empty() and run.snapshot() == before, "invalid context: " + str(invalid.keys()))


# 所有难度和房型：无击杀记录、未拾取时，走完路线也不会凭空发放战利品。
func _chapter_rewards() -> void:
	for sample in [[0, "qingmao"], [17, "stone_forest"]]:
		var route := Route.build(defs, sample[0], sample[1])
		for difficulty in Run.DIFFICULTY.ORDER:
			var run := Run.new(defs, F.TEMPLATE.char_id, F.TEMPLATE.weapon_id, sample[1], sample[0], difficulty)
			var trail := []
			var battles := 0
			for room in route:
				if room.slot != 0:
					continue
				var quota := Route.quota(room, difficulty)
				run.wave = quota.wave
				var safe: bool = quota.total == 0
				var before := run.snapshot()
				var context := {"room": room, "encounter_id": "", "trail": trail.duplicate(), "hp": 1,
					"gold_before": run.gold, "picked_gold": 0, "collected_gold": 0, "upkeep": 0}
				if not safe:
					context = _combat(run, room, 0, 0, trail)
					battles += 1
				var paid := Rewards.settle(run, context)
				if not check(paid.ok, "chapter %s %s %s: %s" % [sample[1], difficulty, room.id, paid.code]):
					return
				var r: Dictionary = paid.value.settlement
				check(not r.has("clear_gold") and r.net_gold == -r.upkeep and run.gold == before.gold - r.upkeep \
					and r.net_mortal == 0 and r.xp == 0 and run.xp == before.xp and run.refinement.materials == before.refinement.materials \
					and run.cult.feeding.battle_serial == battles, room.id + " no automatic income; feeding per battle")
				trail.append(room.id)
				var after := run.snapshot()
				if difficulty == "standard":
					_record("%s:%s" % [sample[1], room.id], before, run, r)
				run = F.actor_copy(defs, bytes_to_var(var_to_bytes(after)))
				var restored := run.snapshot()
				var replay := context.merged({"trail": trail, "encounter_id": "%s:%s:2" % [F.ROLE, room.id]}, true)
				check(Rewards.settle(run, replay).code == "already_claimed" and run.snapshot() == restored \
					and Services.pending_upgrades(run) == r.pending_upgrades and run.rng.state == after.rng_state,
					room.id + " restored trail rejects a different attempt")
			check(trail.size() == 10 and trail.back() == "c1.r10.a", "first branch through final reward")
			print("R5_RULES ", sample[0], " ", sample[1], " ", difficulty, " rooms=", trail.size(), " ", _snapshot(run))


func _record(action: String, before: Dictionary, run: Run, receipt: Dictionary, rooms := {}) -> void:
	if live:
		snapshots.append({"action": action, "before": before, "after": run.snapshot(), "receipt": receipt, "rooms": rooms})


func _write_snapshots() -> void:
	var path := "user://r5-snapshots-%d-%d.bin" % [OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not check(file != null, "open isolated evidence"):
		return
	file.store_var(snapshots)
	file.close()
	file = FileAccess.open(path, FileAccess.READ)
	check(file != null and not snapshots.is_empty() and file.get_var() == snapshots, "full before and after snapshots on disk")
	print("R5_EVIDENCE records=", snapshots.size(), " path=", ProjectSettings.globalize_path(path))


# 独立加参复核：两个新档各走一门。走位和清房全程由 Session.step 驱动，核对实际事务。
func _live(branch: String) -> void:
	var root := "user://growth-r5-%d-%d/%s/" % [OS.get_process_id(), Time.get_ticks_usec(), branch]
	var session := Session.new(defs, root)
	print("R5_LIVE branch=", branch, " saves=", ProjectSettings.globalize_path(root))
	if not check(session.create(F.ROLE, 0, F.TEMPLATE).ok, "live create " + branch):
		return
	if not _walk(session, F.cell(14, 3)) or not _walk(session, opening.world.rooms[F.FIRST].outside):
		return
	if not _clear(session, F.FIRST):
		return
	if branch == F.RELIC:
		_saved_upgrade(session)
	var room: Dictionary = session.state.world.rooms[F.FIRST]
	for cell in [room.inside, room.outside, session.state.world.rooms[branch].outside]:
		if not _walk(session, cell):
			return
	if not _clear(session, branch):
		return
	var resumed := Session.new(defs, root)
	if not check(resumed.resume(F.ROLE).ok, branch + " resume after branch victory"):
		return
	var s := resumed.state
	check(s.rooms == session.state.rooms and s.journal.settlement == session.state.journal.settlement \
		and s.journal.picked_sources == session.state.journal.picked_sources and _snapshot(s.actor) == _snapshot(session.state.actor) \
		and s.actor.rng.state == session.state.actor.rng.state and Services.pending_upgrades(s.actor) == s.journal.settlement.pending_upgrades,
		branch + " actual save restores receipt, sources, balances and identical offers")


# 从首清实战复制一份独立测试档。直接测 R5 确认、A5 写盘、X 续档及下一战，未走 UI 确认。
func _saved_upgrade(source: Session) -> void:
	var root := "user://growth-r5-%d-%d/upgrade/" % [OS.get_process_id(), Time.get_ticks_usec()]
	var disk := Session.new(defs, root)
	var image := source._character(source.state).duplicate(true)
	if not check(disk._storage("create", F.ROLE, {"snapshot": image}).ok and disk.resume(F.ROLE).ok,
			"create controlled upgrade slot"):
		return
	var run: Run = disk.state.actor
	var groups := Services.pending_upgrades(run)
	var choice: Dictionary = groups[0].choices[0]
	var original := run.compute_stats()
	var expected := run.compute_stats({}, "", choice)
	var loaded := _save_pick(disk, groups[0].option_ids[0])
	if loaded == null:
		return
	var actor: Run = loaded.state.actor
	if not check(expected != original and actor.compute_stats() == expected and actor.pending_levelups == 0 \
			and actor.insight_pending_levels == 1 and actor.insight_offers == run.insight_offers,
			"confirmed stat changes actual attributes and keeps the pending insight"):
		return
	print("R5_LIVE_STAT ", choice.stat, " ", original[choice.stat], "->", expected[choice.stat])
	var room: Dictionary = loaded.state.world.rooms[F.FIRST]
	for cell in [room.inside, room.outside, loaded.state.world.rooms[F.RELIC].outside]:
		if not _walk(loaded, cell):
			return
	if not _clear(loaded, F.RELIC):
		return
	var next: Run = loaded.state.actor
	check(next.stats_bonus == actor.stats_bonus and next.pending_levelups == 1 and next.insight_pending_levels == 2 \
		and Services.pending_upgrades(next)[1].option_ids == groups[1].option_ids,
		"next battle preserves applied stats and the original pending insight")
	var path: String = groups[1].choices[0]
	var gain := next.preview_level_insight(path)
	var final := _save_pick(loaded, groups[1].option_ids[0])
	if final == null:
		return
	var confirmed: Run = final.state.actor
	check(confirmed.insight[path] == gain.after and confirmed.marks[path] == next.marks[path] + gain.marks_gain \
		and confirmed.pending_levelups == 1 and confirmed.insight_pending_levels == 1 \
		and confirmed.levelup_choices == next.levelup_choices and confirmed.stats_bonus == actor.stats_bonus \
		and source._character(source.state) == image, "saved insight and marks, original victory slot untouched")
	print("R5_LIVE_INSIGHT ", path, " ", next.insight[path], "->", confirmed.insight[path],
		" marks=", next.marks[path], "->", confirmed.marks[path], " ", _snapshot(next), " -> ", _snapshot(confirmed))


# 仅搭建受控的待保存候选。确认不写 rooms，故显式调用 A5；Session.dispatch 尚未开放该意图。
func _save_pick(disk: Session, option: String) -> Session:
	var before: Dictionary = disk.state.actor.snapshot()
	var command := "r5:" + option
	var tx := disk._begin(disk.state, command)
	var run: Run = disk._restore_actor(before)
	var result := Services.choose_upgrade(run, option)
	if not check(result.ok and result.patch.is_empty() and result.events.is_empty(), "choose " + option):
		return null
	check(run.gold == before.gold and run.refinement == before.refinement and run.cult.zhenyuan == before.cult.zhenyuan \
		and run.level == before.level and run.xp == before.xp and run.xp_next == before.xp_next \
		and run.cult.feeding == before.cult.feeding, option + " no currency, materials, essence, XP or battle clock change")
	tx.next.actor = run
	var journal: Dictionary = tx.next.journal
	journal.settlement = journal.settlement.merged({"pending_upgrades": result.value.pending_upgrades}, true)
	journal.commands = journal.commands.merged({command: true})
	journal.serial += 1
	var args := {"snapshot": disk._character(tx.next), "expected_revision": disk.revision}
	var saved := disk._storage("save", F.ROLE, args)
	if not check(saved.ok and saved.value.revision == disk.revision + 1 and disk.state.actor.snapshot() == before \
			and not disk.state.journal.commands.has(command), option + " saves only the private candidate"):
		return null
	check(disk._storage("save", F.ROLE, args).code == "stale", option + " stale disk retry rejected")
	var loaded := Session.new(defs, disk.save_root)
	if not check(loaded.resume(F.ROLE).ok, "resume " + option):
		return null
	var actor: Run = loaded.state.actor
	var readback := actor.snapshot()
	var copy: Run = loaded._restore_actor(readback)
	check(readback == run.snapshot() and loaded.revision == saved.value.revision and loaded.state.rooms == disk.state.rooms \
		and loaded.state.journal == journal and Services.pending_upgrades(actor) == result.value.pending_upgrades \
		and Services.choose_upgrade(copy, option).code == "stale" and copy.snapshot() == readback,
		option + " exact character, commands, offers and RNG after resume, old button rejected")
	_record("saved:" + option, before, actor, result.value, loaded.state.rooms)
	print("R5_UPGRADE_SAVE ", option, " gain=", result.value.gain, " ", _snapshot(disk.state.actor), " -> ", _snapshot(actor),
		" spirit=", actor.refinement.materials.spirit, " essence=", actor.cult.zhenyuan,
		" nurtured=", actor.refinement.nurtured_weapons.keys(), " saves=", ProjectSettings.globalize_path(disk.save_root))
	return loaded


func _walk(session: Session, cell: Dictionary) -> bool:
	var goal := Vector2(cell.x, cell.y) * 64 + Vector2(32, 32)
	for i in 600:
		var pos: Dictionary = session.state.nav.pos
		var delta := goal - Vector2(pos.x, pos.y)
		if delta.length() < 1.0:
			return true
		var tick := session.step(delta / (session.state.actor.compute_stats().move_speed * Session.Tick.DT))
		if not tick.ok:
			return check(false, "live walk %s: %s" % [cell, tick.code])
	return check(false, "walk timed out: " + str(cell))


func _clear(session: Session, id: String) -> bool:
	var room: Dictionary = session.state.world.rooms[id]
	var preview := session.dispatch("RM", "inspect")
	check(preview.ok and preview.value.choices.any(func(c): return c.gate_id == room.gate_id \
		and not c.has("clear_gold") and not c.source.is_empty()), id + " live door preview")
	var entry := session.dispatch("RM", "enter", {"character_id": F.ROLE, "gate_id": room.gate_id,
		"expected_revision": session.state.rooms.revision}, "r5:" + id)
	if not check(entry.ok, "enter %s: %s" % [id, entry.code]):
		return false
	var start := session.state
	if not start.actor.stats_bonus.is_empty():
		var actor: Run = session._restore_actor(start.actor.snapshot())
		var sim = Session.Combat.Adapter.restore(actor, start.combat, start.nav.pos)
		check(sim != null and sim.cached_stats == actor.compute_stats(), id + " live arena uses upgraded stats")
	var bounds: Dictionary = room.bounds
	var near_x: int = bounds.x + 1 if room.inside.x == bounds.x else bounds.x + bounds.w - 2
	var far_x: int = 2 * bounds.x + bounds.w - 1 - near_x
	var corners := [Vector2(near_x, bounds.y + 1), Vector2(far_x, bounds.y + 1),
		Vector2(far_x, bounds.y + bounds.h - 2), Vector2(near_x, bounds.y + bounds.h - 2)]
	var corner := 0
	for i in 7200:
		var s := session.state
		if s.combat.status != "active":
			break
		var delta: Vector2 = corners[corner] * 64 + Vector2(32, 32) - Vector2(s.nav.pos.x, s.nav.pos.y)
		if delta.length() < 10:
			corner = (corner + 1) % corners.size()
		var tick := session.step(delta.normalized())
		if not tick.ok:
			return check(false, "live %s step %d: %s" % [id, i, tick.code])
	var end := session.state
	var encounter: String = start.combat.encounter_id
	if not check(end.combat.status == "won" and end.rooms.trail == start.rooms.trail + [id] \
			and end.combat.cleared_nests.get(id) == encounter and end.journal.events.has(encounter + ":won"),
			"live clear %s: %s" % [encounter, end.combat.status]):
		return false
	var r: Dictionary = end.journal.settlement
	_record("live:%s:%s" % [session.save_root.get_base_dir().get_file(), encounter], start.actor.snapshot(), end.actor, r, end.rooms)
	print("R5_LIVE ", encounter, " ", _snapshot(start.actor), " -> ", _snapshot(end.actor),
		" hp=", start.journal.hp, "->", end.journal.hp, " picked=", r.picked_gold, " ground=", end.journal.ground.size(),
		" upkeep=", r.upkeep, " hunt=", r.xp, " net=", r.net_gold)
	var coins := range(10 if id == F.FIRST else 11).map(func(i): return "%s:%d:0" % [id, i])
	check(coins.all(func(k): return end.journal.picked_sources.has(k) != end.journal.ground.has(k)) \
		and end.actor.kills_total - start.actor.kills_total == coins.size(),
		id + " one source per spawn including contact pickups")
	check(r.room_id == id and r.encounter_id == encounter and not r.has("clear_gold") \
		and r.gold_before == start.actor.gold and r.net_gold == end.actor.gold - start.actor.gold \
		and r.upkeep == start.actor.gu_upkeep_cost() and r.upkeep_due == 0 \
		and r.net_gold == r.picked_gold - r.upkeep, id + " live gold")
	check(end.actor.refinement.materials.mortal \
		== start.actor.refinement.materials.mortal + r.net_mortal, id + " live material")
	# 每只精英额外 5 经验，地面余额与是否走过元石均不影响经验。
	var expected: Run = F.actor_copy(defs, start.actor.snapshot())
	var xp: int = (coins.size() + r.net_mortal) * 5
	expected.gain_xp(xp)
	check(r.xp == xp and end.actor.level == expected.level and is_equal_approx(end.actor.xp, expected.xp) \
		and end.actor.xp_next == expected.xp_next and end.actor.pending_levelups == expected.pending_levelups \
		and end.actor.insight_pending_levels == expected.insight_pending_levels, id + " live XP and pending counts")
	if id != F.FIRST:
		check((start.actor.levelup_choices.is_empty() or end.actor.levelup_choices == start.actor.levelup_choices) \
			and (start.actor.insight_offers.is_empty() or end.actor.insight_offers == start.actor.insight_offers),
			id + " live unclaimed choices survive the next battle")
	check(r.pending_upgrades == Services.pending_upgrades(end.actor) and end.actor.cult.feeding.battle_serial \
		== start.actor.cult.get("feeding", {}).get("battle_serial", 0) + 1, id + " live upgrades and feeding")
	return true
