extends RefCounted

# 南疆问道 · 闯关模式状态与关卡路由（每章 10 房 × 4 章，独立于秘境守擂与青茅大厅）

const ROOMS_PER_CHAPTER := 10
const MAX_CHAPTERS := 4
const PORTAL_Y := 210.0

const CHAPTERS := [
	{
		"index": 1,
		"name": "初入蛊途",
		"rank_range": "一转 ~ 二转",
		"arenas": ["qingmao", "stone_forest"],
	},
	{
		"index": 2,
		"name": "南疆流亡",
		"rank_range": "二转 ~ 三转",
		"arenas": ["huanglong", "white_bone"],
	},
	{
		"index": 3,
		"name": "魔道争锋",
		"rank_range": "三转 ~ 四转",
		"arenas": ["shang_arena", "sancha"],
	},
	{
		"index": 4,
		"name": "福地问鼎",
		"rank_range": "四转 ~ 五转",
		"arenas": ["hu_immortal"],
	},
]

const ROOM_TYPES := {
	"gu_room": {
		"id": "gu_room",
		"name": "妖兽蛊窟",
		"short": "蛊窟",
		"subtitle": "清剿妖兽 · 后续接入蛊虫三选一",
		"accent": "#6ce6cd",
		"portal_tex": "res://art/mod/hub/hub_portal_survival.png",
		"is_combat": true,
	},
	"mine_room": {
		"id": "mine_room",
		"name": "元矿秘窟",
		"short": "元矿",
		"subtitle": "清剿守矿妖兽 · 额外元石",
		"accent": "#e9bb70",
		"portal_tex": "res://art/mod/hub/hub_portal_survival.png",
		"is_combat": true,
	},
	"relic_room": {
		"id": "relic_room",
		"name": "古仙宝匣",
		"short": "宝匣",
		"subtitle": "清剿守卫 · 后续接入秘宝三选一",
		"accent": "#7fb8ff",
		"portal_tex": "res://art/mod/hub/hub_portal_dungeon.png",
		"is_combat": true,
	},
	"elite_room": {
		"id": "elite_room",
		"name": "凶兽精英",
		"short": "精英",
		"subtitle": "强敌镇守 · 高额元石与经验",
		"accent": "#ff7362",
		"portal_tex": "res://art/mod/hub/hub_portal_dungeon.png",
		"is_combat": true,
	},
	"shop_room": {
		"id": "shop_room",
		"name": "商家坊市",
		"short": "坊市",
		"subtitle": "安全休整 · 回复气血并获补给元石",
		"accent": "#ffd86b",
		"portal_tex": "res://art/mod/hub/hub_portal_survival.png",
		"is_combat": false,
	},
	"forge_room": {
		"id": "forge_room",
		"name": "炼蛊石室",
		"short": "石室",
		"subtitle": "安全休整 · 后续接入合炼与重铸",
		"accent": "#c89bff",
		"portal_tex": "res://art/mod/hub/hub_portal_dungeon.png",
		"is_combat": false,
	},
	"event_room": {
		"id": "event_room",
		"name": "机缘奇遇",
		"short": "奇遇",
		"subtitle": "安全休整 · 后续接入魔坛赌石灵泉",
		"accent": "#d8ebe6",
		"portal_tex": "res://art/mod/hub/hub_portal_survival.png",
		"is_combat": false,
	},
	"boss_room": {
		"id": "boss_room",
		"name": "章末首领",
		"short": "首领",
		"subtitle": "击败本章原著大妖 · 通往下一章",
		"accent": "#ff9e58",
		"portal_tex": "res://art/mod/hub/hub_portal_dungeon.png",
		"is_combat": true,
	},
}

const COMBAT_POOL: Array[String] = ["gu_room", "mine_room", "relic_room"]
const SAFE_POOL: Array[String] = ["shop_room", "forge_room", "event_room"]

var chapter := 1
var room := 1
var arena_id := "qingmao"
var room_type := "gu_room"
# Distinguish actual rooms/battles from the 20-wave difficulty mapping.
var expedition_id := ""
var start_arena_id := "qingmao"
var start_weapon_id := ""
var battle_serial := 0
var rooms_cleared := 0
var room_cleared := false
var victory := false
var next_portals: Array[Dictionary] = []
# Sparse history for the atlas. Older saves have no room names for the past.
var trail: Dictionary = {}


func init_expedition(start_arena_id: String, _rng: RandomNumberGenerator) -> void:
	chapter = 1
	room = 1
	var first_arenas: Array = CHAPTERS[0]["arenas"]
	arena_id = start_arena_id if first_arenas.has(start_arena_id) else str(first_arenas[0])
	room_type = "gu_room"
	trail.clear()
	self.start_arena_id = arena_id
	expedition_id = Crypto.new().generate_random_bytes(16).hex_encode()
	battle_serial = 0
	rooms_cleared = 0
	room_cleared = false
	victory = false
	next_portals.clear()


func chapter_info(ch_idx: int = -1) -> Dictionary:
	var idx := chapter if ch_idx < 0 else ch_idx
	return CHAPTERS[clampi(idx - 1, 0, CHAPTERS.size() - 1)]


func room_info(rt: String = "") -> Dictionary:
	var key := room_type if rt.is_empty() else rt
	return ROOM_TYPES.get(key, ROOM_TYPES["gu_room"])


func is_safe_room() -> bool:
	return not bool(room_info().get("is_combat", true))


func room_index() -> int:
	return (chapter - 1) * ROOMS_PER_CHAPTER + room


func effective_wave_index() -> int:
	var progress: int = room_index()
	return clampi(int(ceil(float(progress) * 0.5)), 1, 20)


func boss_hp_for_chapter() -> int:
	match chapter:
		1: return 680
		2: return 1320
		3: return 2550
		_: return 5200


func room_quota(diff_profile: Dictionary) -> Dictionary:
	if is_safe_room():
		return {
			"total": 0,
			"elites": 0,
			"has_boss": false,
			"spawn_interval": 0.6,
			"max_alive": 1,
		}
	var spawn_rate: float = float(diff_profile.get("spawn_rate", 1.0))
	if room_type == "boss_room" or room >= ROOMS_PER_CHAPTER:
		return {
			"total": maxi(3, roundi(float(4 + chapter) * minf(1.4, spawn_rate))),
			"elites": 0,
			"has_boss": true,
			"spawn_interval": 1.8,
			"max_alive": 8,
		}
	if room_type == "elite_room":
		return {
			"total": maxi(5, roundi(float(6 + chapter * 2) * spawn_rate)),
			"elites": 2,
			"has_boss": false,
			"spawn_interval": 0.62,
			"max_alive": 10,
		}
	return {
		"total": maxi(6, roundi(float(7 + chapter * 3 + int(room / 2)) * spawn_rate)),
		"elites": 1 if room >= 6 else 0,
		"has_boss": false,
		"spawn_interval": 0.52,
		"max_alive": 12,
	}


func clear_gold_reward() -> int:
	if is_safe_room():
		return 10 + chapter * 4
	if room_type == "boss_room":
		return 45 + chapter * 25
	if room_type == "elite_room":
		return 24 + chapter * 10
	if room_type == "mine_room":
		return 28 + chapter * 10
	return 14 + chapter * 6 + room


func roll_next_portals(defs, rng: RandomNumberGenerator) -> Array[Dictionary]:
	next_portals.clear()
	if chapter >= MAX_CHAPTERS and room >= ROOMS_PER_CHAPTER:
		return next_portals

	# 第 9 房清完：居中出现章末首领门
	if room == ROOMS_PER_CHAPTER - 1:
		var bi: Dictionary = ROOM_TYPES["boss_room"]
		var adef: Dictionary = defs.arenas_by_id.get(arena_id, {})
		next_portals.append({
			"id": "boss_gate",
			"room_type": "boss_room",
			"title": "章末首领 · %s" % str(adef.get("boss", "大妖")),
			"subtitle": str(bi["subtitle"]),
			"accent": str(bi["accent"]),
			"portal_tex": str(bi["portal_tex"]),
			"pos": Vector2(1110.0, PORTAL_Y),
			"is_next_chapter": false,
			"target_chapter": chapter,
			"target_room": ROOMS_PER_CHAPTER,
			"target_arena_id": arena_id,
		})
		return next_portals

	# 第 10 房首领清完：跨章分支门（自选下一章原著秘境）
	if room >= ROOMS_PER_CHAPTER:
		var next_ch: int = chapter + 1
		var cinfo: Dictionary = chapter_info(next_ch)
		var arenas: Array = cinfo["arenas"]
		var xs: Array[float] = _portal_xs(arenas.size())
		for i in range(arenas.size()):
			var aid := str(arenas[i])
			var adef: Dictionary = defs.arenas_by_id.get(aid, {})
			next_portals.append({
				"id": "chapter_%d_%s" % [next_ch, aid],
				"room_type": "gu_room",
				"title": "第 %d 章 · %s" % [next_ch, str(adef.get("name", aid))],
				"subtitle": "%s（%s）" % [str(cinfo["name"]), str(cinfo["rank_range"])],
				"accent": str(adef.get("accent", "#f5b85c")),
				"portal_tex": "res://art/mod/hub/hub_portal_dungeon.png" if i % 2 == 1 else "res://art/mod/hub/hub_portal_survival.png",
				"pos": Vector2(xs[i], PORTAL_Y),
				"is_next_chapter": true,
				"target_chapter": next_ch,
				"target_room": 1,
				"target_arena_id": aid,
			})
		return next_portals

	# 第 1~8 房清完：生成 2~3 扇不重复类型的分支门
	var picked: Array[String] = []
	var count := 2 if (room == 1 or rng.randf() < 0.35) else 3
	var next_r := room + 1

	# 在第 4、7 房保底给出 1 扇安全休整门；第 5、8 房保底给出 1 扇精英门
	if next_r == 4 or next_r == 7:
		# Keep the old draw count and let a player bypass either service.
		var safe: String = SAFE_POOL[rng.randi_range(0, SAFE_POOL.size() - 1)]
		if chapter == 1:
			safe = "shop_room" if next_r == 4 else "forge_room"
		picked.append(safe)
	elif next_r == 5 or next_r == 8:
		picked.append("elite_room")

	var candidates: Array[String] = []
	for rt in COMBAT_POOL:
		candidates.append(rt)
	if next_r >= 3 and not picked.has("elite_room"):
		candidates.append("elite_room")
	if next_r >= 3:
		for st in SAFE_POOL:
			if not picked.has(st):
				candidates.append(st)

	while picked.size() < count and not candidates.is_empty():
		var idx := rng.randi_range(0, candidates.size() - 1)
		var rt_sel: String = candidates[idx]
		candidates.remove_at(idx)
		if not picked.has(rt_sel):
			picked.append(rt_sel)

	var pxs: Array[float] = _portal_xs(picked.size())
	for i in range(picked.size()):
		var rt_id: String = picked[i]
		var rinfo: Dictionary = ROOM_TYPES[rt_id]
		next_portals.append({
			"id": "portal_%d_%s" % [i, rt_id],
			"room_type": rt_id,
			"title": str(rinfo["name"]),
			"subtitle": str(rinfo["subtitle"]),
			"accent": str(rinfo["accent"]),
			"portal_tex": str(rinfo["portal_tex"]),
			"pos": Vector2(pxs[i], PORTAL_Y),
			"is_next_chapter": false,
			"target_chapter": chapter,
			"target_room": next_r,
			"target_arena_id": arena_id,
		})
	return next_portals


static func _portal_xs(count: int) -> Array[float]:
	if count <= 1:
		return [1110.0]
	if count == 2:
		return [790.0, 1430.0]
	return [650.0, 1110.0, 1570.0]


func advance_by_portal(portal: Dictionary) -> void:
	trail[str(room_index())] = room_type
	chapter = clampi(int(portal.get("target_chapter", chapter)), 1, MAX_CHAPTERS)
	room = clampi(int(portal.get("target_room", room + 1)), 1, ROOMS_PER_CHAPTER)
	arena_id = str(portal.get("target_arena_id", arena_id))
	room_type = str(portal.get("room_type", "gu_room"))
	room_cleared = false
	next_portals.clear()


func snapshot() -> Dictionary:
	return {
		"expedition_id": expedition_id, "chapter": chapter, "room": room,
		"start_arena_id": start_arena_id, "start_weapon_id": start_weapon_id,
		"arena_id": arena_id, "room_type": room_type, "battle_serial": battle_serial,
		"rooms_cleared": rooms_cleared, "room_cleared": room_cleared, "victory": victory,
		"next_portals": next_portals.duplicate(true), "trail": trail.duplicate(),
	}


# Strict new-format save: do not clamp impossible routes into a valid room.
func restore(raw: Variant, defs) -> bool:
	if not raw is Dictionary:
		return false
	for key in ["chapter", "room", "battle_serial", "rooms_cleared"]:
		if not raw.get(key) is int:
			return false
	for key in ["expedition_id", "arena_id", "room_type", "start_arena_id", "start_weapon_id"]:
		if not raw.get(key) is String:
			return false
	if not raw.get("room_cleared") is bool or not raw.get("victory") is bool or not raw.get("next_portals") is Array:
		return false
	if raw.start_arena_id not in CHAPTERS[0]["arenas"] or not defs.weapons_by_id.has(raw.start_weapon_id):
		return false
	if raw.expedition_id.length() != 32 or not raw.expedition_id.is_valid_hex_number(false):
		return false
	if raw.chapter < 1 or raw.chapter > MAX_CHAPTERS or raw.room < 1 or raw.room > ROOMS_PER_CHAPTER:
		return false
	if raw.arena_id not in CHAPTERS[raw.chapter - 1]["arenas"] or not defs.arenas_by_id.has(raw.arena_id):
		return false
	if not ROOM_TYPES.has(raw.room_type) or (raw.room == ROOMS_PER_CHAPTER) != (raw.room_type == "boss_room"):
		return false
	if (raw.room == 1 and raw.room_type != "gu_room") or (raw.room == 2 and raw.room_type not in COMBAT_POOL):
		return false
	if raw.chapter == 1 and raw.arena_id != raw.start_arena_id:
		return false
	var idx: int = (raw.chapter - 1) * ROOMS_PER_CHAPTER + raw.room
	if raw.rooms_cleared != idx - (0 if raw.room_cleared else 1):
		return false
	if raw.battle_serial < 1 or raw.battle_serial > idx:
		return false
	if raw.victory != (raw.room_cleared and idx == MAX_CHAPTERS * ROOMS_PER_CHAPTER):
		return false
	if raw.room_type in SAFE_POOL and not raw.room_cleared:
		return false
	var doors: Array = raw.next_portals
	if not raw.room_cleared or raw.victory:
		if not doors.is_empty():
			return false
	elif raw.room == ROOMS_PER_CHAPTER - 1:
		if doors.size() != 1:
			return false
	elif raw.room == ROOMS_PER_CHAPTER:
		if doors.size() != CHAPTERS[raw.chapter]["arenas"].size():
			return false
	elif doors.size() < 2 or doors.size() > 3 or (raw.room == 1 and doors.size() != 2):
		return false
	var ids: Dictionary = {}
	var destinations: Dictionary = {}
	for i in doors.size():
		var door: Variant = doors[i]
		if not door is Dictionary:
			return false
		for key in ["id", "room_type", "target_arena_id", "title", "subtitle", "accent", "portal_tex"]:
			if not door.get(key) is String:
				return false
		if not door.get("target_chapter") is int or not door.get("target_room") is int or not door.get("is_next_chapter") is bool or not door.get("pos") is Vector2:
			return false
		if ids.has(door.id) or door.pos != Vector2(_portal_xs(doors.size())[i], PORTAL_Y):
			return false
		ids[door.id] = true
		if raw.room == ROOMS_PER_CHAPTER:
			if door.target_chapter != raw.chapter + 1 or door.target_room != 1 or not door.is_next_chapter or door.room_type != "gu_room":
				return false
			if door.target_arena_id != CHAPTERS[raw.chapter]["arenas"][i] or door.id != "chapter_%d_%s" % [int(raw.chapter) + 1, door.target_arena_id] or destinations.has(door.target_arena_id) or not defs.arenas_by_id.has(door.target_arena_id):
				return false
			var adef: Dictionary = defs.arenas_by_id[door.target_arena_id]
			var cinfo: Dictionary = CHAPTERS[raw.chapter]
			if door.title != "第 %d 章 · %s" % [int(raw.chapter) + 1, str(adef.get("name", door.target_arena_id))] or door.subtitle != "%s（%s）" % [str(cinfo.name), str(cinfo.rank_range)]:
				return false
			if door.accent != str(adef.get("accent", "#f5b85c")) or door.portal_tex != ("res://art/mod/hub/hub_portal_dungeon.png" if i % 2 == 1 else "res://art/mod/hub/hub_portal_survival.png"):
				return false
			destinations[door.target_arena_id] = true
		else:
			if door.target_chapter != raw.chapter or door.target_room != raw.room + 1 or door.target_arena_id != raw.arena_id or door.is_next_chapter:
				return false
			if not ROOM_TYPES.has(door.room_type) or (raw.room == ROOMS_PER_CHAPTER - 1) != (door.room_type == "boss_room") or destinations.has(door.room_type):
				return false
			if raw.room == 1 and door.room_type not in COMBAT_POOL:
				return false
			var info: Dictionary = ROOM_TYPES[door.room_type]
			var expected_title: String = str(info.name)
			var expected_id := "portal_%d_%s" % [i, door.room_type]
			if raw.room == ROOMS_PER_CHAPTER - 1:
				expected_id = "boss_gate"
				expected_title = "章末首领 · %s" % str(defs.arenas_by_id[raw.arena_id].get("boss", "大妖"))
			if door.id != expected_id or door.title != expected_title or door.subtitle != info.subtitle or door.accent != info.accent or door.portal_tex != info.portal_tex:
				return false
			destinations[door.room_type] = true
	if raw.room in [3, 6] and raw.room_cleared and not destinations.keys().any(func(rt): return rt in SAFE_POOL):
		return false
	if raw.room in [4, 7] and raw.room_cleared and not destinations.has("elite_room"):
		return false
	var history: Variant = raw.get("trail", {})
	if not history is Dictionary or history.size() >= idx:
		return false
	for key in history:
		if not key is String or not key.is_valid_int() or key != str(int(key)):
			return false
		if int(key) < 1 or int(key) >= idx or not history[key] is String or not ROOM_TYPES.has(history[key]):
			return false
	trail = history.duplicate()
	expedition_id = raw.expedition_id
	start_arena_id = raw.start_arena_id
	start_weapon_id = raw.start_weapon_id
	chapter = raw.chapter
	room = raw.room
	arena_id = raw.arena_id
	room_type = raw.room_type
	battle_serial = raw.battle_serial
	rooms_cleared = raw.rooms_cleared
	room_cleared = raw.room_cleared
	victory = raw.victory
	next_portals.assign(doors.duplicate(true))
	return true
