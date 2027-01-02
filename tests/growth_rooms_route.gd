extends SceneTree

const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Difficulty = preload("res://rules/brotato/difficulty.gd")
const Dungeon = preload("res://rules/dungeon/dungeon_state.gd")
const Arena = preload("res://rules/brotato/arena_sim.gd")
const EnemyAI = preload("res://rules/brotato/enemy_ai.gd")
const Run = preload("res://rules/brotato/run_state.gd")
const Route = preload("res://rules/growth/rooms/route.gd")
const Fixtures = preload("res://tests/growth_rooms_fixtures.gd")

# 固定样例，期望值不调用被测规则。标准难度：
# 房型、非首领总数、其中强制精英、增援间隔、在场上限、首领基础血量。
const GU_1 := ["gu_room", 10, 0, 0.52, 12, 0]
const GU_3 := ["gu_room", 11, 0, 0.52, 12, 0]
const GU_4 := ["gu_room", 12, 0, 0.52, 12, 0]
const GU_8 := ["gu_room", 14, 1, 0.52, 12, 0]
const GU_9 := ["gu_room", 14, 1, 0.52, 12, 0]
const RELIC_2 := ["relic_room", 11, 0, 0.52, 12, 0]
const RELIC_5 := ["relic_room", 12, 0, 0.52, 12, 0]
const RELIC_6 := ["relic_room", 13, 1, 0.52, 12, 0]
const RELIC_7 := ["relic_room", 13, 1, 0.52, 12, 0]
const MINE_2_3 := ["mine_room", 11, 0, 0.52, 12, 0]
const MINE_5 := ["mine_room", 12, 0, 0.52, 12, 0]
const MINE_6 := ["mine_room", 13, 1, 0.52, 12, 0]
const SHOP := ["shop_room", 0, 0, 0.6, 1, 0]
const FORGE := ["forge_room", 0, 0, 0.6, 1, 0]
const EVENT := ["event_room", 0, 0, 0.6, 1, 0]
const ELITE := ["elite_room", 8, 2, 0.62, 10, 0]
const BOSS := ["boss_room", 5, 0, 1.8, 8, 680]

# 生成规则 §1：同一组按 a、b、c 排列，不能排序后再比。
const WAVES := [1, 1, 2, 2, 3, 3, 4, 4, 5, 5]
const GROUPS := {
	0: [
		[GU_1], [RELIC_2, MINE_2_3], [MINE_2_3, GU_3], [SHOP, EVENT],
		[ELITE, MINE_5, RELIC_5], [SHOP, RELIC_6, MINE_6], [FORGE, SHOP, RELIC_7],
		[ELITE, GU_8, FORGE], [EVENT, GU_9, FORGE], [BOSS],
	],
	17: [
		[GU_1], [MINE_2_3, RELIC_2], [EVENT, GU_3], [SHOP, GU_4, ELITE],
		[ELITE, SHOP, FORGE], [MINE_6, ELITE], [FORGE, SHOP, EVENT],
		[ELITE, EVENT, SHOP], [GU_9, FORGE, SHOP], [BOSS],
	],
}
const OTHER_TOTALS := {
	"c1.r01.a": {"easy": 8, "hard": 11, "inferno": 12},
	"c1.r02.a": {"easy": 9, "hard": 12, "inferno": 14},
	"c1.r02.b": {"easy": 9, "hard": 12, "inferno": 14},
	"c1.r05.a": {"easy": 6, "hard": 9, "inferno": 10},
	"c1.r10.a": {"easy": 4, "hard": 6, "inferno": 6},
}

const ARENAS := ["qingmao", "stone_forest"]
const BOSS_SCALE := {"easy": 0.68, "standard": 1.0, "hard": 1.20, "inferno": 1.42}
const EARLY := ["gu_room", "mine_room", "relic_room"]
const SAFE := ["shop_room", "forge_room", "event_room"]
const TYPES := EARLY + SAFE + ["elite_room", "boss_room"]
const GUARANTEES := {1: "gu_room", 4: "shop_room", 5: "elite_room",
	7: "forge_room", 8: "elite_room", 10: "boss_room"}
const QUOTA_KEYS := ["wave", "total", "elites", "has_boss", "spawn_interval", "max_alive", "boss_hp"]
# docs/growth-room-probe.md「排房验算」：同一种子只统计一份候选数。
const HISTOGRAM := {19: 4, 20: 55, 21: 135, 22: 294, 23: 281, 24: 182, 25: 49}

var defs := Catalog.new()
var show_samples := "--route-samples" in OS.get_cmdline_user_args()
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", label)
	return ok


func _initialize() -> void:
	if check(defs.load_all(), "load catalog"):
		for seed_value in [0, 17]:
			_check_route(seed_value)
		for arena in ["huanglong", "unknown", ""]:
			check(Route.build(defs, 0, arena).is_empty(), "reject invalid start '%s'" % arena)
		print("R1_A assertions=%d failed=%d" % [checks, failures])
		# 依赖脚本出错时 Godot 可能只中断单个函数，不能把少跑的样例算成通过。
		check(checks == 142, "all 142 A assertions completed")
		var prior_checks := checks
		var prior_failures := failures
		_check_boundaries()
		check(_check_matrix(), "complete Q04 rule matrix")
		_check_combat_rng()
		print("R1_BC assertions=%d failed=%d" % [checks - prior_checks, failures - prior_failures])
	print("GROWTH_ROOMS_ROUTE checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _check_route(seed_value: int) -> void:
	var actor = Fixtures.actor_copy(defs)
	var rooms := Route.build(defs, seed_value, "qingmao")
	var label := "seed=%d arena=qingmao" % seed_value
	if not check(rooms.size() == 23, "%s candidates=%d" % [label, rooms.size()]):
		return
	var original := rooms.duplicate(true)
	if seed_value == 0:
		check(rooms.slice(0, 3) == Fixtures.route(), "X0 first room and both choices")
		var world := Fixtures.world()
		if not check(world.get("generator_version") == Route.GENERATOR_VERSION, "X0 generator version"):
			return
		for room in rooms.slice(0, 3):
			var placed: Dictionary = world.rooms.get(room.id, {})
			if check(placed.get("gate_id") == room.id + ":gate", "X0 gate for " + room.id):
				check(Route.quota(placed, "standard") == Route.quota(room, "standard"),
					"X0 read-only world quota for " + room.id)

	var cursor := 0
	var groups: Array = GROUPS[seed_value]
	for i in groups.size():
		for slot in groups[i].size():
			var sample: Array = groups[i][slot]
			var id := "c1.r%02d.%s" % [i + 1, "abc"[slot]]
			var room := rooms[cursor]
			cursor += 1
			var expected := {"id": id, "chapter": 1, "depth": i + 1, "slot": slot,
				"room_type": sample[0], "arena_id": "qingmao"}
			if check(room == expected, "%s expected=%s actual=%s" % [label, expected, room]):
				_check_quota(room, sample, WAVES[i], label)
	check(cursor == rooms.size(), label + " ends after the boss gate")

	for i in 37:
		actor.rng.randi()
	var combat_state: int = actor.rng.state
	var rebuilt := Route.build(defs, seed_value, "qingmao")
	check(actor.rng.state == combat_state, label + " route leaves combat RNG untouched")
	check(rebuilt == original and rooms == original, label + " stable rebuild after combat draws")


func _check_quota(room: Dictionary, sample: Array, wave: int, label: String) -> void:
	var expected := {"wave": wave, "total": sample[1], "elites": sample[2],
		"spawn_interval": sample[3], "max_alive": sample[4], "has_boss": sample[5] > 0,
		"boss_hp": sample[5]}
	var totals := {"standard": sample[1]}
	totals.merge(OTHER_TOTALS.get(room.id, {}))
	for level in totals:
		expected.total = totals[level]
		if expected.has_boss:
			expected.boss_hp = sample[5] * BOSS_SCALE[level]
		var actual := Route.quota(room, level)
		if show_samples:
			print("%s id=%s type=%s difficulty=%s %s" % [
				label, room.id, room.room_type, level, JSON.stringify(actual)])
		check(actual == expected, "%s %s %s expected=%s actual=%s" % [label, room.id, level, expected, actual])


# B/C：用只读样例和不完整的输入验证拒绝路径，不让旧函数回退为蛊窟或标准难度。
func _check_boundaries() -> void:
	for bad_seed in [null, true, false, 0.0, 17.9, "17", "", [], {}]:
		check(Route.build(defs, bad_seed, "qingmao").is_empty(), "reject seed " + var_to_str(bad_seed))
	for arena in ["stone_foreST", " qingmao", "white_bone", "shang_arena", "sancha", "hu_immortal"]:
		check(Route.build(defs, 17, arena).is_empty(), "reject start " + arena)
	for catalog in [null, [], {}, Catalog.new(), {"arenas_by_id": []}, {"arenas_by_id": {"qingmao": null}}]:
		check(Route.build(catalog, 17, "qingmao").is_empty(), "reject missing arena definition")

	var first: Dictionary = Fixtures.route()[0]
	for level in ["", "unknown", "STANDARD", "hard ", "nightmare"]:
		check(Route.quota(first, level).is_empty(), "reject difficulty " + level)
	check(Route.quota({}, "standard").is_empty(), "reject empty room")
	for key in ["chapter", "depth", "room_type"]:
		var partial := first.duplicate()
		partial.erase(key)
		check(Route.quota(partial, "standard").is_empty(), "reject missing " + key)
	for patch in [{"chapter": 0}, {"chapter": 2}, {"chapter": 1.0}, {"chapter": null},
			{"depth": 0}, {"depth": 11}, {"depth": 1.0}, {"depth": "1"}, {"depth": null},
			{"room_type": ""}, {"room_type": "unknown"}, {"room_type": null}, {"room_type": 1},
			{"room_type": "relic_room"}, {"depth": 2, "room_type": "shop_room"},
			{"depth": 9, "room_type": "boss_room"}, {"depth": 10}]:
		check(Route.quota(first.merged(patch, true), "standard").is_empty(), "reject " + str(patch))
	var service := {"chapter": 1, "depth": 4, "room_type": "shop_room"}
	check(Route.quota(service, "standard").get("total") == 0 and not Route.quota(service, "standard").has("clear_gold"),
		"R5 can query a service using only quota inputs")


# 用独立的旧规则对象逐组消费旧门；下一次 roll 会清空上次结果。
func _check_doors(rooms: Array[Dictionary], seed_value: int, arena: String, label: String) -> bool:
	var old := Dungeon.new()
	old.chapter = 1
	old.arena_id = arena
	old.start_arena_id = arena
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var cursor := 0
	var doors: Array = [{"target_chapter": 1, "target_room": 1, "target_arena_id": arena, "room_type": "gu_room"}]
	for depth in range(1, 11):
		if depth > 1:
			old.room = depth - 1
			doors = old.roll_next_portals(defs, rng)
		var count := doors.size()
		var valid_count := count == 1 if depth in [1, 10] else count == 2 or (depth >= 3 and count == 3)
		if not check(valid_count, "%s depth=%d doors=%d" % [label, depth, count]):
			return false
		var seen := {}
		for slot in count:
			var door: Dictionary = doors[slot]
			var id := "c1.r%02d.%s" % [depth, "abc"[slot]]
			var expected := {"id": id, "chapter": 1, "depth": depth, "slot": slot,
				"room_type": door.room_type, "arena_id": arena}
			if not check(door.target_chapter == 1 and door.target_room == depth and door.target_arena_id == arena
					and cursor < rooms.size() and rooms[cursor] == expected, label + " legacy gate " + id):
				print("expected=", expected, " actual=", rooms[cursor] if cursor < rooms.size() else {})
				return false
			var kind: String = rooms[cursor].room_type
			if not check(kind in TYPES and (depth != 2 or kind in EARLY) and (kind == "boss_room") == (depth == 10)
					and not seen.has(kind), "%s %s pool/duplicate %s" % [label, id, kind]):
				return false
			seen[kind] = true
			cursor += 1
		if GUARANTEES.has(depth) and not check(seen.has(GUARANTEES[depth]), "%s depth=%d guarantee" % [label, depth]):
			return false
	return check(cursor == rooms.size(), label + " no extra doors after chapter one")


func _quota_valid(q: Dictionary, room: Dictionary, level: String) -> bool:
	var boss: bool = room.room_type == "boss_room"
	return q.size() == QUOTA_KEYS.size() and q.has_all(QUOTA_KEYS) \
		and q.wave == ceili(room.depth * 0.5) and not q.has("clear_gold") \
		and q.spawn_interval > 0.0 and q.max_alive > 0 and q.elites >= 0 and q.elites <= q.total \
		and (q.total == 0) == (room.room_type in SAFE) and (room.room_type != "elite_room" or q.elites >= 2) \
		and q.has_boss == boss and q.boss_hp == (680 * BOSS_SCALE[level] if boss else 0)


func _compare_quotas(rooms: Array[Dictionary], arena: String, level: String, label: String, seen: Dictionary) -> int:
	var old := Dungeon.new()
	old.chapter = 1
	old.arena_id = arena
	old.start_arena_id = arena
	var profile := Difficulty.profile(level)
	for room in rooms:
		old.room = room.depth
		old.room_type = room.room_type
		var expected := old.room_quota(profile)
		expected["wave"] = old.effective_wave_index()
		expected["boss_hp"] = old.boss_hp_for_chapter() * profile.boss_hp if expected.has_boss else 0
		var actual := Route.quota(room, level)
		if not check(actual == expected and _quota_valid(actual, room, level), label + " quota " + room.id):
			print("type=", room.room_type, " expected=", expected, " actual=", actual)
			return 0
		seen[room.room_type] = seen.get(room.room_type, 0) + 1
	return rooms.size()


func _check_matrix() -> bool:
	var histogram := {}
	var coverage := {}
	var routes := 0
	var quotas := 0
	for seed_value in 1000:
		var types := []
		for arena in ARENAS:
			var label := "seed=%d arena=%s" % [seed_value, arena]
			var rooms := Route.build(defs, seed_value, arena)
			if not _check_doors(rooms, seed_value, arena, label):
				return false
			var sequence := rooms.map(func(room): return room.room_type)
			if arena == "qingmao":
				types = sequence
				histogram[rooms.size()] = histogram.get(rooms.size(), 0) + 1
			else:
				check(sequence == types, label + " same door order as qingmao")
			# 难度不参与抽门。每档查遍全章再重建，连同原数组一起和深拷贝比较。
			var original := rooms.duplicate(true)
			for level in Difficulty.ORDER:
				var key: String = arena + "/" + level
				if not coverage.has(key):
					coverage[key] = {}
				var context: String = label + " difficulty=" + level
				var compared := _compare_quotas(rooms, arena, level, context, coverage[key])
				if compared == 0:
					return false
				quotas += compared
				check(rooms == original and Route.build(defs, seed_value, arena) == original, context + " deep rebuild")
				routes += 1
	for key in coverage:
		check(coverage[key].has_all(TYPES), key + " all eight room types")
		if show_samples:
			print("R1_COVERAGE ", key, " ", JSON.stringify(coverage[key]))
	check(histogram == HISTOGRAM, "probe histogram: " + str(histogram))
	print("R1_MATRIX seeds=0..999 combinations=%d routes=%d quotas=%d histogram=%s" % [
		coverage.size(), routes, quotas, JSON.stringify(histogram)])
	return coverage.size() == 8 and routes == 8000 and quotas == 180280


# 由旧 EnemyAI 实际消耗人物随机流，同时对照生成后的首领血量。无需 world 几何。
func _check_attempts(seed_value: int, arena: String, level: String, route: Array[Dictionary]) -> int:
	var run := Run.new(defs, Fixtures.TEMPLATE.char_id, Fixtures.TEMPLATE.weapon_id, arena, seed_value, level)
	var sim := Arena.new(run, Arena.Start.RESUME)
	var boss_base := Dungeon.new().boss_hp_for_chapter()
	var original := route.duplicate(true)
	var rebuilds := 0
	for room in route:
		if room.slot != 0:
			continue
		for attempt in [1, 2, 3]:
			var label := "seed=%d %s %s %s attempt=%d" % [seed_value, arena, level, room.id, attempt]
			var before := run.rng.state
			var q := Route.quota(room, level)
			if not check(not q.is_empty() and run.rng.state == before, label + " quota leaves RNG untouched"):
				return 0
			run.wave = q.wave
			for draw in attempt * room.depth:
				run.rng.randi()
			if q.total > 0:
				var template := {"kind": "boss", "hp": boss_base}
				if not q.has_boss:
					var roster: Array = run.arena.enemies
					template = roster[run.rng.randi_range(0, roster.size() - 1)]
				var rng_before_spawn := run.rng.state
				var count := sim.enemies.size()
				EnemyAI.spawn_enemy(sim, template, q.has_boss)
				if not check(sim.enemies.size() == count + 1 and run.rng.state != rng_before_spawn, label + " spawn draws"):
					return 0
				if q.has_boss:
					check(sim.enemies.back().max_hp == q.boss_hp, label + " legacy boss HP scaled once")
			var after := run.rng.state
			var rebuilt := Route.build(defs, seed_value, arena)
			check(before != after and run.rng.state == after, label + " combat alone advances RNG")
			check(rebuilt == original and route == original, label + " all subsequent doors stable")
			rebuilds += 1
	return rebuilds


func _check_combat_rng() -> void:
	var rebuilds := 0
	for seed_value in [0, 17, 999]:
		for arena in ARENAS:
			var route := Route.build(defs, seed_value, arena)
			for level in Difficulty.ORDER:
				rebuilds += _check_attempts(seed_value, arena, level, route)
	check(rebuilds == 720, "three attempts at each of ten depths in both arenas and four difficulties")
	print("R1_RNG seeds=0,17,999 attempts=1..3 rebuilds=", rebuilds)
