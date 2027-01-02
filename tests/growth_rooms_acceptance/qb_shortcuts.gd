extends "res://tests/growth_rooms_acceptance/qb_player.gd"

const Sight = preload("res://tests/growth_rooms_acceptance/qb_sight.gd")
const WHEEL := Vector2i(44, 8)
const ICE := Vector2i(43, 8)


func _unchanged(msg: String) -> bool:
	var s := state()
	return check(s.rooms.trail == [] and s.rooms.picked.is_empty() and s.rooms.attempts == {}
		and s.rooms.services == {} and s.rooms.revision == 0 and s.combat.status == "idle"
		and s.actor.kills_total == 0 and s.journal.hp == s.actor.compute_stats().max_hp, msg)


func _early_boss() -> bool:
	room = "c1.r10.a"
	if not go(Vector2i(15, 31)):
		return false
	var p: Vector2 = ctrl.field.world_to_screen(G.pos(Vector2i(15,32), 3))
	_click(p)
	_key(KEY_F)
	_key(KEY_SPACE)
	for i in 45:
		if not step([KEY_S]):
			return false
		if i == 0 and not check(state().journal.motion.get("dash_timer", 0) > 0, "boss gate dash activated"):
			return false
		if state().combat.status != "idle" or xy().y > 32 * 64 - 12 + 0.01:
			return check(false, "early breach at boss")
	_hold([])
	var model := present()
	trace("EARLY boss " + str(model.get("lock_reason")))
	return check(absf(xy().y - (32 * 64 - 12)) < 0.1 and model.get("interactable_gate_id") == ""
		and state().terrain.edits.is_empty(), "real contact against unearned gate") and _unchanged("boss locked")


func _breach(y: int, eastbound: bool) -> bool:
	var approach := 26 if eastbound else 34
	var d := 1 if eastbound else -1
	if not go(Vector2i(approach, y)):
		return false
	for i in range(1, 8):
		var p := Vector2i(approach + d * i, y)
		var k := G.key("ferry4", p)
		var s := state()
		var point: Vector2 = ctrl.field.world_to_screen(G.pos(p, 4))
		if not check(s.world.layouts.ferry4.rows[p.y][p.x] == "+" and not s.terrain.edits.has(k)
				and Rect2(Vector2.ZERO, desk.vp_size()).has_point(point), "visible brittle rock " + k):
			return false
		_click(point)
		trace("DIG " + k + " " + str(state().terrain.edits.get(k)))
		if not check(state().terrain.revision == s.terrain.revision + 1 and state().terrain.edits.get(k) == "."
				and state().nav.pos == s.nav.pos and state().rooms == s.rooms, "single click breaks only rock " + k):
			return false
		if not go(p):
			return false
	if not go(Vector2i(approach + d * 8, y)):
		return false
	trace("BREACH completed y=" + str(y))
	return check(state().nav.site == ("E4" if eastbound else "D4"), "actually crossed " + str(y)) \
		and _unchanged("no progress after digging")


func _turn(mode: String) -> bool:
	if not go(WHEEL):
		return false
	var old := state()
	_key(KEY_F)
	var s := state()
	trace("WHEEL %s -> %s" % [old.water.gate, s.water.gate])
	return check(old.water.gate != mode and s.water.gate == mode and s.water.levels != old.water.levels
		and s.nav.pos == old.nav.pos and s.rooms == old.rooms, "hand wheel actually changed flow")


func _freeze_melt() -> bool:
	var s := state()
	var slot: int = s.actor.find_role_slot("control")
	if not check(slot >= 0, "control Gu equipped"):
		return false
	if s.actor.weapons[slot].path != "ice":
		_key(KEY_R)
	var key := G.key("ferry4", ICE)
	if not check(state().actor.weapons[slot].path == "ice" and s.water.levels.get(key, 0) > 0
			and s.water.ice.is_empty(), "target wet natural tile " + key):
		return false
	present()
	await _redraw()
	if not _button("growth_target") or not check(ctrl._targeting, "selected cast from HUD"):
		return false
	var screen: Vector2 = ctrl.field.world_to_screen(G.pos(ICE, 4))
	_click(screen)
	if not step([]):
		return false
	var ticks: int = state().water.ice.get(key, 0)
	trace("ICE " + str(state().water.ice) + " note=" + desk.info)
	if not check(ticks > 0 and ticks < 600 and state().journal.cooldowns.get("ice", 0) > state().meta.tick,
			"real ice cast") or not Sight.check_map(self, "frozen", true, false):
		return false
	for i in ticks:
		if not step([]) or not check(state().water.ice.get(key, 0) == ticks - i - 1, "natural ice countdown"):
			return false
	var after: Dictionary = ctrl.session.dispatch("A2", "query", {"cell": E.cell(ICE, "ferry4")})
	trace("THAW after %d ticks %s" % [ticks, after.value])
	return check(after.ok and after.value.wet and after.value.walkable and state().water.ice.is_empty(),
		"water restored") and Sight.check_map(self, "thawed", true, false) and _unchanged("thaw")


func _camp(id: String, permitted: bool) -> bool:
	var initial := state()
	_key(KEY_TAB)
	if not check(ctrl.focus == "atlas" and id in ctrl.atlas_model.get("camps", []), "visited camp listed " + id):
		return false
	for i in 4:
		if ctrl.atlas_model.selection.get("site") == id:
			break
		_key(KEY_E)
		print("ATLAS E ", ctrl.atlas_model.selection.get("site"))
	if not check(ctrl.atlas_model.selection.get("site") == id, "camp selected " + id):
		return false
	_key(KEY_ENTER)
	var preview: Dictionary = ctrl.atlas_model.get("preview", {})
	print("ATLAS Enter ", id, " preview=", preview, " code=", ctrl.preview.get("code"), " note=", desk.info)
	if not check(is_same(initial, state()) and preview.get("site") == id and preview.get("ready") == permitted
			and ctrl.preview.get("code") == ("ok" if permitted else "blocked"), "fast permissions " + id):
		return false
	_key(KEY_ENTER)
	if permitted:
		if not check(ctrl.focus == "field" and state().nav.site == id and state().nav.pos == state().world.sites[id].pos
				and state().meta.tick == initial.meta.tick and state().rooms == initial.rooms, "confirmed fast " + id):
			return false
		sites.append("fast:" + id)
	else:
		if not check(ctrl.focus == "atlas" and is_same(initial, state()), "denied fast leaves player unchanged"):
			return false
		for i in 2:
			if ctrl.focus == "atlas":
				_key(KEY_TAB)
	trace("FAST %s permitted=%s" % [id, permitted])
	return check(ctrl.focus == "field", "back from atlas") and _unchanged("fast does not advance rooms")


func _detour() -> bool:
	if not _early_boss() or not cross_layer(E.WELL, E.WELL, "D4"):
		return false
	if not Sight.check_map(self, "before", false, false) or not _breach(3, true) \
			or not Sight.check_map(self, "high", true, false):
		return false
	room = "c1.r07.a"
	if not go(Vector2i(37, 17)):
		return false
	_key(KEY_F)
	if not check(state().world.rooms[room].inside == E.cell(Vector2i(37, 17), "ferry4")
			and present().service_id == "" and ctrl.offers.get("service", {}).is_empty()
			and ctrl.model.get("near_find", {}).is_empty(), "no early service or spring") \
			or not _unchanged("future open bank remains explorable but gives no service"):
		return false
	if not _turn("down") or not Sight.check_map(self, "down", true, false) or not await _freeze_melt():
		return false
	if not _turn("west") or not Sight.check_map(self, "west", true, false):
		return false
	if not cross_layer(Vector2i(54,3), Vector2i(55,4), "E3") \
			or not cross_layer(Vector2i(55,4), Vector2i(54,3), "E4"):
		return false
	if not _breach(9, false) or not Sight.check_map(self, "both", true, true):
		return false
	if not _camp("E3", false) or not _camp("D3", true) or not _camp("D4", false):
		return false
	room = E.FIRST
	if not _unchanged("completed detour") or not check(state().terrain.edits.size() == 14
			and state().water.gate == "west" and sites == ["D3","D4","E4","E3","E4","D4","fast:D3"],
			"both shortcuts walked and all three camps tested"):
		return false
	if not _approach() or not _walk_in(E.FIRST):
		return false
	return autosave() and check(state().rooms.trail == [] and state().rooms.picked == E.FIRST
		and state().terrain.edits.size() == 14, "first door still works after detour")


func _run() -> void:
	route = "cuts"
	var ok := await start_trip("qingmao", 0, true)
	if ok:
		ok = await _detour()
	wrap_up(ok, "QB_SHORTCUTS")
