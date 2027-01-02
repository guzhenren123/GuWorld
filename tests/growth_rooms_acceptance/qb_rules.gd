extends SceneTree

# Q04 规则遍历。只有 _test 调用待测的 Route；基准不加载 DungeonState / Difficulty。
const Route = preload("res://rules/growth/rooms/route.gd")
const Catalog = preload("res://tests/growth_rooms_fixtures.gd").Catalog
const STARTS := ["qingmao", "stone_forest"]
const POOL := ["gu", "mine", "relic", "elite", "shop", "forge", "event"]
const MUST := {4: "shop", 5: "elite", 7: "forge", 8: "elite"}
const SAMPLES := {
	0: ["gu", "relic/mine", "mine/gu", "shop/event", "elite/mine/relic", "shop/relic/mine",
		"forge/shop/relic", "elite/gu/forge", "event/gu/forge", "boss"],
	17: ["gu", "mine/relic", "event/gu", "shop/gu/elite", "elite/shop/forge", "mine/elite",
		"forge/shop/event", "elite/event/shop", "gu/forge/shop", "boss"],
}
# 第一章按难度手算：普通房第 1、2/3、4/5、6/7、8/9 房；精英；首领随从；首领生命。
const QUOTAS := {
	"easy": [8, 9, 9, 10, 11, 6, 4, 462.4],
	"standard": [10, 11, 12, 13, 14, 8, 5, 680.0],
	"hard": [11, 12, 13, 15, 16, 9, 6, 816.0],
	"inferno": [12, 14, 15, 16, 17, 10, 6, 965.6],
}
var checks := 0
var failures := 0
var cases := 0
var doors := 0
var defs := Catalog.new()


static func groups(n: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = n
	var sequence := ["gu"]
	for depth in range(2, 10):
		var size := 2 if depth == 2 or rng.randf() < 0.35 else 3
		var pool := POOL.slice(0, 3 if depth == 2 else 7)
		var row := []
		if depth in [4, 7]:
			# 旧路线的安全房抽签仍占用一次随机数，首章用固定类型替代该签。
			rng.randi_range(0, 2)
		if depth in MUST:
			row.append(MUST[depth])
			pool.erase(MUST[depth])
		for slot in size - row.size():
			row.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
		sequence.append("/".join(row))
	return sequence + ["boss"]


static func expected(n: int, arena: String) -> Array:
	var rows := groups(n)
	var result := []
	for i in rows.size():
		var names: PackedStringArray = rows[i].split("/")
		for slot in names.size():
			result.append({"chapter": 1, "arena_id": arena, "depth": i + 1, "slot": slot,
				"id": "c1.r%02d.%s" % [i + 1, "abc"[slot]], "room_type": names[slot] + "_room"})
	return result


static func quota(r: Dictionary, diff: String) -> Dictionary:
	var v: Array = QUOTAS[diff]
	var out := {"total": 0, "elites": 0, "has_boss": false, "boss_hp": 0,
		"wave": [1,1,2,2,3,3,4,4,5,5][r.depth - 1], "spawn_interval": 0.6, "max_alive": 1}
	match r.room_type:
		"gu_room", "mine_room", "relic_room":
			out.total = v[floori(r.depth * 0.5)]
			out.elites = int(r.depth >= 6)
			out.spawn_interval = 0.52
			out.max_alive = 12
		"elite_room":
			out.total = v[5]
			out.elites = 2
			out.spawn_interval = 0.62
			out.max_alive = 10
		"boss_room":
			out.total = v[6]
			out.has_boss = true
			out.boss_hp = v[7]
			out.spawn_interval = 1.8
			out.max_alive = 8
	return out


func check(ok: bool, label: String, actual = null) -> bool:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 20:
			print("FAIL ", label, " got=", actual)
	return ok


func _test(n: int, arena: String, diff: String, wanted: Array) -> void:
	var label := "%s/%s/%d " % [arena, diff, n]
	var route := Route.build(defs, n, arena)
	if not check(route == wanted, label + "order, ids, mandatory offers " + str(groups(n)), route):
		return
	var again := Route.build(defs, n, arena)
	if not check(again == wanted and again == route, label + "determinism", again):
		return
	for i in wanted.size():
		var reference := quota(wanted[i], diff)
		var got := Route.quota(route[i], diff)
		var valid := got == Route.quota(again[i], diff) and got.size() == reference.size()
		for k in reference:
			if k == "boss_hp":
				valid = valid and absf(got.get(k, -1) - reference[k]) < 0.000001
			else:
				valid = valid and got.get(k) == reference[k]
		if not check(valid, label + wanted[i].id + " expected=" + str(reference), got):
			return
		doors += 1
	cases += 1


func _initialize() -> void:
	if check(defs.load_all(), "catalog"):
		for n in SAMPLES:
			check(groups(n) == SAMPLES[n], "independent golden seed " + str(n), groups(n))
		for arena in STARTS:
			for diff in QUOTAS:
				var start := cases
				var initial := doors
				for n in 1000:
					_test(n, arena, diff, expected(n, arena))
				print("RULES ", arena, " ", diff, " seeds=0..999 completed=", cases - start,
					" doors=", doors - initial, " repeats=2")
	check(cases == 8000 and doors >= 144000, "complete matrix", [cases, doors])
	print("QB_RULES checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
