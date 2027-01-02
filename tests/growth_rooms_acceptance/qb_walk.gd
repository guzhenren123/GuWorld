extends "res://tests/growth_rooms_acceptance/qb_player.gd"

# Q05：青茅山 0 / 石林 17，各自从空名册沿 a 支路走完十房。
const Reference = preload("res://tests/growth_rooms_acceptance/qb_rules.gd")
const Duel = preload("res://tests/growth_rooms_acceptance/qb_fight.gd")
const ROAD := ["D3", "D4", "D5", "E5", "E4", "E3", "D3"]
const STAIRS := ["D3>D4", "D4>D5", "E5>E4", "E4>E3"]
const STATS := ["stat_ranged_damage", "stat_attack_speed", "stat_percent_damage", "stat_hp_regeneration",
	"stat_lifesteal", "stat_max_hp", "stat_armor", "stat_dodge", "stat_crit_chance", "stat_range"]
var expected := []
var wins := []
var tries := {}
var kills := 0


func _no_atlas() -> bool:
	var s := state()
	_key(KEY_TAB)
	return check(ctrl.focus == "field" and not ctrl.session.map_enabled and ctrl.atlas_model.is_empty()
		and is_same(state(), s), "Tab refused, no chart or travel")


func _road(depth: int) -> bool:
	match depth:
		3: return cross_layer(E.WELL, E.WELL, "D4")
		5: return cross_layer(Vector2i(22,13), Vector2i(5,3), "D5")
		6: return go(Vector2i(39,3)) and check(state().nav.site == "E5", "walk across river")
		7: return cross_layer(Vector2i(55,3), Vector2i(37,13), "E4")
		9: return cross_layer(Vector2i(54,3), Vector2i(55,4), "E3")
		10: return go(E.TURN) and check(state().nav.site == "D3", "walk on surface back to D3")
	return true


func _progress(depth: int) -> bool:
	var s := state()
	var model := present()
	var actual := []
	for offer in model.choices:
		actual.append([offer.room_id, offer.room_type])
	var wanted := []
	if depth < 10:
		var names: PackedStringArray = expected[depth].split("/")
		for i in names.size():
			wanted.append(["c1.r%02d.%s" % [depth + 1, "abc"[i]], names[i] + "_room"])
	trace("PROGRESS %d/10 next=%s" % [depth, actual])
	return check(model.completed == depth and model.chapter_complete == (depth == 10)
		and not model.hint.is_empty() and not model.hint.contains("暂无通路")
		and (depth < 10 or E.text(model, ["初入蛊途", "10/10", "可继续行旅"]))
		and actual == wanted and s.rooms.trail == wins and s.rooms.picked == "" and s.rooms.attempts == tries
		and s.rooms.revision == 2 * depth and s.rooms.services == {} and s.actor.kills_total == kills
		and s.journal.hp > 0 and s.terrain.edits.is_empty() and s.meta.tick == frame_count,
		"ten-room itinerary and independent next choices, depth %d wanted=%s" % [depth, wanted])


func _select(r: Dictionary, safe: bool) -> bool:
	if not go(G.pt(r.outside)):
		return false
	var start := state()
	var key := _direction(G.pt(r.gate) - G.pt(r.outside))
	if not check(start.nav.site == r.site and start.rooms.trail == wins and start.rooms.picked.is_empty()
			and (not r.has_lock or present().interactable_gate_id == r.gate_id), "outside correct room"):
		return false
	for i in 50:
		if not step([key]):
			return false
		var s := state()
		if s.rooms == start.rooms:
			continue
		_hold([])
		tries[r.id] = 1
		trace("ENTER %s lock=%s safe=%s steps=%d" % [r.room_type, r.has_lock, safe, i + 1])
		if not check(cell_here() == G.pt(r.inside) and s.rooms.attempts == tries
				and s.rooms.revision == 2 * wins.size() + (2 if safe else 1),
				"entry landed once with correct attempt and revision") or not autosave():
			return false
		if safe:
			return check(s.combat == start.combat and s.rooms.picked.is_empty()
				and s.rooms.trail == wins + [r.id] and present().service_id == r.id, "safe arrival")
		return check(s.rooms.trail == wins and s.rooms.picked == r.id and s.combat.status == "active"
			and s.combat.elapsed == 0 and s.combat.encounter_id == "%s:%s:1" % [s.meta.character_id, r.id],
			"real encounter started on inward movement")
	return check(false, "no room entered at " + r.id)


func _upgrade() -> bool:
	for i in 48:
		present()
		var s := state()
		var n: int = s.actor.pending_levelups + s.actor.insight_pending_levels
		if n == 0:
			return true
		if not check(not ctrl.offers.get("upgrades", []).is_empty(), "pending upgrade visible"):
			return false
		var chosen := {}
		var best := -1
		for option in ctrl.offers.upgrades[0].options:
			if option.get("action", "").is_empty() or not option.has("stat"):
				continue
			var rank := STATS.find(option.stat)
			var weight := 30 - rank if rank >= 0 else (12 if option.path == "moon" else 0)
			if weight > best:
				best = weight
				chosen = option
		if not check(not chosen.is_empty(), "at least one selectable stat or insight"):
			return false
		for j in ctrl.offers.actions.size():
			_key(KEY_L)
			if ctrl.offer_focus == chosen.action:
				break
		if not check(ctrl.offer_focus == chosen.action, "keyboard focus on upgrade"):
			return false
		_key(KEY_ENTER)
		var after := state()
		trace("UPGRADE " + chosen.label + " " + str(ctrl.upgrade_note))
		if not check(after.actor.pending_levelups + after.actor.insight_pending_levels == n - 1
				and after.rooms == s.rooms and after.nav == s.nav, "one normal upgrade") or not autosave():
			return false
	return check(false, "upgrade selection did not end")


func _find() -> bool:
	var id := room + ":find"
	var find: Dictionary = state().world.finds.get(id, {})
	if find.is_empty():
		return true
	var target := Vector2i(floori(find.pos.x / 64), floori(find.pos.y / 64))
	if not go(target):
		return false
	var s := state()
	var maximum: float = s.actor.compute_stats().max_hp
	if find.kind == "spring" and s.journal.hp == maximum:
		trace("SPRING visited in full health")
		return true
	if not check(ctrl.model.near_find.get("find_id") == id, "near " + id):
		return false
	_key(KEY_F)
	var after := state()
	trace("F " + find.kind + " " + desk.info)
	return check(after.journal.picked_sources.has(id) and s.rooms == after.rooms
		and (find.kind != "spring" or after.journal.hp == minf(maximum, s.journal.hp + ceilf(maximum * 0.25))),
		"search on foot " + id) and autosave()


func _room(depth: int) -> bool:
	room = "c1.r%02d.a" % depth
	var r: Dictionary = state().world.rooms[room]
	var kind: String = expected[depth - 1].split("/")[0] + "_room"
	var quota := Reference.quota({"depth": depth, "room_type": kind}, "standard")
	var safe: bool = quota.total == 0
	if not check(r.room_type == kind, "a-branch kind") or not _road(depth) or not _no_atlas() or not _select(r, safe):
		return false
	if not safe:
		if not Duel.new().play(self, r, quota) or not autosave():
			return false
		kills += quota.total + int(quota.has_boss)
	wins.append(room)
	if not _progress(depth):
		return false
	if depth < 10:
		# 冲刺末尾松键等惯性走完，再对准格心离开。
		for i in 12:
			if not step([]):
				return false
		if not _upgrade() or not _find() or not go(G.pt(r.outside)):
			return false
	return true


func _walk_ten(n: int) -> bool:
	expected = Reference.SAMPLES[n]
	if not _progress(0):
		return false
	for d in range(1, 11):
		if not _room(d):
			return false
	var report: Dictionary = ctrl.model.result
	print("CHAPTER ", route, " ", report)
	if not check(report.room_id == room and report.outcome == "won" and report.depth == 10
			and report.attempt == 1 and not report.lines.is_empty() and state().combat.spawn.boss_defeated
			and sites == ROAD and crossings == STAIRS and tries.size() == 10 and wins.size() == 10,
			"10/10 including both ladders, river and return") or not _no_atlas():
		return false
	for i in 12:
		if not step([]):
			return false
	if not go(Vector2i(15,31)) or not go(E.WELL) or not _progress(10):
		return false
	_key(KEY_F5)
	return autosave() and check(state().nav.site == "D3" and sites == ROAD and not ctrl.session.map_enabled,
		"walk out after chapter and save at well")


func _run() -> void:
	var stone := OS.get_cmdline_user_args().has("stone_forest")
	route = "stone_forest" if stone else "qingmao"
	var n := 17 if stone else 0
	var ok := await start_trip(route, n, false)
	if ok:
		ok = _walk_ten(n)
	wrap_up(ok, "QB_WALK")
