extends RefCounted

# 独立基准：growth-room-generation §1、§2.1/2.2、§3 与 growth-room-probe。
# 不从 X0、生产路线、RM.inspect、奖励函数或存档反算期望。
const FIRST := "c1.r01.a"
const RELIC := "c1.r02.a"
const MINE := "c1.r02.b"
const HERO := "character_ri_fang_yuan_proto"
const GU := "weapon_ri_moon_blade"
const WELL := Vector2i(5, 3)
const TURN := Vector2i(14, 3)
const LIMIT := 15 * 60
const ROOMS := {
	FIRST: {"kind": "gu_room", "name": "蛊窟", "gate": Vector2i(13, 12),
		"outside": Vector2i(14, 12), "inside": Vector2i(12, 12), "total": 10, "left": 6, "source": "猎兽拾元石"},
	RELIC: {"kind": "relic_room", "name": "宝匣", "gate": Vector2i(17, 12),
		"outside": Vector2i(16, 12), "inside": Vector2i(18, 12), "total": 11, "left": 7, "source": "开宝匣取蛊材"},
	MINE: {"kind": "mine_room", "name": "元矿", "gate": Vector2i(13, 25),
		"outside": Vector2i(14, 25), "inside": Vector2i(12, 25), "total": 11, "left": 7, "source": "寻矿脉采元石"},
}


static func cell(p: Vector2i, layout := "surface3") -> Dictionary:
	return {"layout": layout, "x": p.x, "y": p.y}


static func foot(p: Vector2i, band := 3) -> Dictionary:
	return {"band": band, "x": p.x * 64.0 + 32, "y": p.y * 64.0 + 32}


static func text(model: Dictionary, words: Array, key := "hint") -> bool:
	var shown := str(model.get(key, "")).replace(" ", "").replace("　", "")
	return words.all(func(word): return shown.contains(word))


static func feed_count(s: Dictionary) -> int:
	return s.actor.cult.get("feeding", {}).get("battle_serial", 0)


static func ledger(s: Dictionary) -> Dictionary:
	return {"gold": s.actor.gold, "mortal": s.actor.refinement.materials.mortal, "kills": s.actor.kills_total,
		"spirit": s.actor.refinement.materials.spirit, "xp": s.actor.xp, "level": s.actor.level,
		"stones": s.actor.rough_stones.duplicate(true),
		"feed": feed_count(s), "receipt": s.journal.get("settlement", {}).duplicate(true),
		"cleared": s.combat.cleared_nests.duplicate(), "resolved": s.combat.resolved_ids.duplicate(),
		"sources": s.journal.picked_sources.duplicate(), "ground": s.journal.ground.duplicate(true)}


static func fork(offers: Array) -> bool:
	return offers.size() == 2 and offers[0].get("gate_id") == RELIC + ":gate" \
		and offers[1].get("gate_id") == MINE + ":gate" \
		and text(offers[0], ["对面", "宝匣", "取蛊材"], "text") \
		and text(offers[1], ["南", "元矿", "采元石"], "text") \
		and not str(offers[1].text).contains("凡材")


static func geometry(world: Dictionary, id: String) -> bool:
	var r: Dictionary = world.get("rooms", {}).get(id, {})
	var e: Dictionary = ROOMS[id]
	return r.get("id") == id and r.get("room_type") == e.kind and r.get("site") == "D3" \
		and r.get("arena_id") == "qingmao" and r.get("gate_id") == id + ":gate" \
		and r.get("gate") == cell(e.gate) and r.get("outside") == cell(e.outside) and r.get("inside") == cell(e.inside)


static func choices(frame: Dictionary, ids: Array) -> bool:
	var list: Array = frame.get("choices", [])
	if list.size() != ids.size():
		return false
	for i in ids.size():
		var choice: Dictionary = list[i]
		var e: Dictionary = ROOMS[ids[i]]
		if choice.get("gate_id") != ids[i] + ":gate" or choice.get("site") != "D3" \
				or not str(choice.get("short", "")).contains(e.name) or choice.get("quota") != e.total \
				or choice.get("source") != e.source or choice.get("locked", false):
			return false
		if choice.has("clear_gold") or choice.has("bonus"):
			return false
	return true


static func opening(s: Dictionary, id: String) -> bool:
	var c: Dictionary = s.combat
	var e: Dictionary = ROOMS[id]
	var spawn: Dictionary = c.get("spawn", {})
	return s.rooms.picked == id and s.rooms.attempts.get(id) == 1 \
		and s.rooms.trail == ([] if id == FIRST else [FIRST]) and s.nav.pos == foot(e.inside) \
		and c.status == "active" and c.get("room_id") == id and c.get("nest_id") == id \
		and c.encounter_id == "%s:%s:1" % [s.meta.character_id, id] and c.entities.size() == 4 \
		and spawn.get("left") == e.left and c.entities.size() + e.left == e.total \
		and spawn.get("interval") == 0.52 and spawn.get("max_alive") == 12
