extends SceneTree

const Main = preload("res://app/main.tscn")
const F = preload("res://tests/growth_rooms_fixtures.gd")
const E = preload("res://tests/growth_rooms_acceptance/expected.gd")
const Contracts = preload("res://tests/growth_rooms_acceptance/contracts.gd")
const Battle = preload("res://tests/growth_rooms_acceptance/battle.gd")
const DT := 1.0 / 60.0

var checks := 0
var failures := 0
var folder := "user://rooms-Q-%d-%d/" % [OS.get_process_id(), Time.get_ticks_usec()]
var desk
var ctrl
var route := "X0"
var room := E.FIRST
var held := []
var before := {}
var completed := []


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", route, " ", label)
		if route != "X0" and ctrl.session != null and not ctrl.session.state.is_empty():
			trace("failure")
			var path := folder + route + "/before-%d.var" % failures
			var file := FileAccess.open(path, FileAccess.WRITE)
			if file != null:
				file.store_var(ctrl.session._character(state() if before.is_empty() else before))
				file.close()
				print("BEFORE ", ProjectSettings.globalize_path(path))
	return ok


func state() -> Dictionary:
	return ctrl.session.state


func trace(label: String) -> void:
	var s := state()
	var c: Dictionary = s.combat
	var rooms: Dictionary = s.get("rooms", {})
	print("TRACE ", route, " seed=", s.meta.seed, " t=", s.meta.tick, " ", label,
		" gate=", room + ":gate" if route != "v1" else "D4:M",
		" attempt=", rooms.get("attempts", {}).get(room, s.journal.nest_attempts),
		" site=", s.nav.site, " xy=", Vector2(s.nav.pos.x, s.nav.pos.y), " hp=", s.journal.hp,
		" ", c.status, " ", c.entities.size(), "+", c.get("spawn", {}).get("left", 0),
		" kills=", s.actor.kills_total, " gold=", s.actor.gold, " mortal=", s.actor.refinement.materials.mortal)


func _key(code: int) -> void:
	if ctrl.focus == "field":
		before = state()
		trace("key " + OS.get_keycode_string(code))
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	desk._input(event)
	event.pressed = false
	desk._input(event)


func _click(point: Vector2, double_click := false) -> void:
	before = state()
	trace("click %s double=%s" % [point, double_click])
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.double_click = double_click
	event.pressed = true
	desk._input(event)
	event.pressed = false
	desk._input(event)


# WASD 在 Controller.step 内轮询，必须通过 Input 而非直接给角色位移。
func _hold(keys: Array) -> void:
	if keys == held:
		return
	for code in [KEY_A, KEY_D, KEY_W, KEY_S]:
		if held.has(code) == keys.has(code):
			continue
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = keys.has(code)
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	held = keys.duplicate()
	if ctrl.focus == "field":
		trace("hold " + "+".join(keys.map(func(k): return OS.get_keycode_string(k))))


func step(keys: Array) -> bool:
	before = state()
	_hold(keys)
	desk._physics_process(DT)
	if ctrl.focus != "field" or not ctrl.atlas_model.is_empty() or state().meta.tick != before.meta.tick + 1:
		return check(false, "expected one field tick; focus=%s notice=%s" % [ctrl.focus, desk.info])
	return true


func present() -> Dictionary:
	ctrl._present_field(desk)
	return ctrl.model.get("room", {})


func _arrow(direction: Vector2) -> bool:
	var data: Dictionary = ctrl.model.get("arrow", {})
	# 格心与按键松开时的脚点相差至多半步，允许箭头有相应小角度误差。
	return not data.is_empty() and data.direction.dot(direction) > 0.999 \
		and Rect2(Vector2.ZERO, desk.vp_size()).has_point(data.tip)


func xy() -> Vector2:
	var p: Dictionary = state().nav.pos
	return Vector2(p.x, p.y)


func walk(cell: Vector2i, y_first := false) -> bool:
	# 全程由主场景消费方向键。215/60 不是整数，格心误差最多半个步长。
	var target := Vector2(cell) * 64 + Vector2(32, 32)
	var start := state()
	for i in E.LIMIT:
		var delta := target - xy()
		if maxf(absf(delta.x), absf(delta.y)) <= 2.0:
			_hold([])
			trace("arrive " + str(cell))
			return true
		var vertical := absf(delta.y) > 2.0 and (y_first or absf(delta.x) <= 2.0)
		var key := (KEY_S if delta.y > 0 else KEY_W) if vertical else (KEY_D if delta.x > 0 else KEY_A)
		var pos := xy()
		if not step([key]):
			return false
		if pos == xy():
			return check(false, "stuck walking to " + str(cell))
		if route != "v1" and (state().combat.status != start.combat.status or state().rooms != start.rooms \
				or state().journal.hp != start.journal.hp):
			return check(false, "unexpected encounter, progress or damage walking to " + str(cell))
	return check(false, "walk timeout " + str(cell))


func _portal() -> bool:
	if not desk.hub.active:
		_key(KEY_E)
	if not check(desk.hub.active, "title E -> hub"):
		return false
	var hub = desk.hub.hub_sim
	for i in 240:
		if hub.near_station.get("id") == "portal_dungeon":
			break
		_hold([KEY_D, KEY_W] if hub.sim.player_pos.y > 315 else [KEY_D])
		desk._physics_process(DT)
	_hold([])
	_key(KEY_F)
	if not check(desk.hub.modal == "portal_dungeon", "walk to 南疆问道 F at " + str(hub.sim.player_pos)):
		return false
	desk._act("hub_dg_arena:qingmao")
	desk._act("hub_diff:standard")
	_key(KEY_E)
	print("HUB ", route, " portal_dungeon F / qingmao standard / E slots=", ctrl.characters.size())
	return check(ctrl.active and ctrl.focus == "slots" and not desk.hub.active, "hub E -> growth slots")


func _open() -> bool:
	var base := folder + route + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base))
	desk = Main.instantiate()
	ctrl = desk.growth
	ctrl.save_root = base + "growth/"
	desk.save_path = base + "survival.v1"
	desk.dungeon_save_path = base + "dungeon.v1"
	root.add_child(desk)
	desk.brotato.meta.save_path = base + "meta.v1"
	desk.set_physics_process(false)
	desk.bgm_player.enabled = false
	desk.transitions_enabled = false
	desk.transition.enabled = false
	desk.seed_value = 0
	await process_frame
	if route == "v1":
		var old := F.v1(desk.brotato.defs)
		var store = ctrl.Session.new(desk.brotato.defs, ctrl.save_root)
		var put = store._storage("create", old.character_id, {"snapshot": old, "seed": 0,
			"generator_version": 1, "template_id": E.HERO})
		if not check(put.ok, "X0 v1 A5.create " + put.code):
			return false
	if not _portal():
		return false
	check(ctrl.characters.size() == (1 if route == "v1" else 0), "isolated slots")
	if route != "v1":
		check(ctrl.template.get("generator_version", 2) == 2, "Q01 unchanged default template")
	print("SLOT ", route, " ", "1 resume explicit v1" if route == "v1" else "default Enter")
	_key(KEY_1 if route == "v1" else KEY_ENTER)
	if not check(ctrl.focus == "field" and not ctrl.session.state.is_empty(), "open field: " + desk.info):
		return false
	var s: Dictionary = ctrl.session.state
	print("OPEN ", route, " seed=", s.meta.seed, " v=", s.meta.generator_version, " actor=", s.actor.char_id,
		" gu=", s.actor.weapons[0].id, " difficulty=", s.actor.difficulty_id, " pos=", s.nav.pos, " hint=", ctrl.model.get("hint"))
	check(s.meta.seed == 0 and s.actor.char_id == E.HERO and s.actor.weapons[0].id == E.GU
		and s.actor.difficulty_id == "standard" and s.nav.pos == E.foot(E.WELL) and s.nav.site == "D3"
		and s.journal.hp == s.actor.compute_stats().max_hp and s.combat.status == "idle", "safe D3 spawn / template")
	if route == "v1":
		return check(s.meta.generator_version == 1 and not s.has("rooms"), "explicit v1 slot")
	return check(s.meta.generator_version == 2 and s.meta.get("start_arena_id") == "qingmao" and s.has("rooms"),
		"Q01 default Enter -> v2 qingmao + rooms; got " + str(s.meta))


func autosave() -> bool:
	# 在手动 F5 前只读 A5。单独核对选择、首清和二清落盘，手动保存不能掩盖漏写。
	var s := state()
	var reply: Dictionary = ctrl.session._storage("load", s.meta.character_id)
	var raw: Dictionary = reply.value.get("character", {})
	print("A5 ", route, " t=", s.meta.tick, " disk=", reply.value.get("revision"),
		" picked=", raw.get("rooms", {}).get("picked"), " trail=", raw.get("rooms", {}).get("trail"))
	return check(reply.ok and reply.value.revision == ctrl.session.revision and raw.get("meta") == s.meta
		and raw.get("rooms") == s.rooms and raw.get("nav") == s.nav and raw.get("journal") == s.journal
		and raw.get("actor") == s.actor.snapshot() and raw.get("combat") == s.combat, "A5 auto-save " + reply.code)


func _resume() -> bool:
	_hold([])
	var old := state()
	var revision: int = ctrl.session.revision
	_key(KEY_F5)
	if not check(ctrl.session.revision == revision + 1, "F5 advances disk revision once"):
		return false
	_key(KEY_ESCAPE)
	_key(KEY_H)
	if not check(desk.hub.active and not ctrl.active, "save & return to hub") or not _portal():
		return false
	if not check(ctrl.characters.size() == 1, "one saved slot"):
		return false
	_key(KEY_1)
	if not check(ctrl.focus == "field", "slot 1 resumes: " + desk.info):
		return false
	trace("resumed")
	var s := state()
	return check(s.meta == old.meta and s.nav.pos == old.nav.pos and s.combat == old.combat
		and s.get("rooms") == old.get("rooms") and s.journal == old.journal
		and s.actor.snapshot() == old.actor.snapshot(), "exact resume: role, position, fight, receipts and inventory")


func _legacy() -> bool:
	_key(KEY_F)
	if not check(state().nav.site == "D4", "v1 F descends"):
		return false
	for p in [Vector2i(5, 4), Vector2i(12, 4), Vector2i(12, 8), Vector2i(13, 8)]:
		if not walk(p):
			return false
	if not step([]):
		return false
	var c: Dictionary = state().combat
	return check(c.status == "active" and c.get("nest_id") == "D4:M" and c.elapsed > 0,
		"v1 automatic monkey nest") and _resume()


func _safe_start() -> bool:
	var s := state()
	var model := present()
	trace("birth " + model.get("hint", ""))
	return check(E.geometry(s.world, E.FIRST) and s.rooms.trail == [] and s.rooms.picked == ""
		and s.rooms.attempts == {} and s.meta.tick == 0, "Q01 first gate / fresh progress") \
		and check(E.geometry(s.world, E.RELIC) and E.geometry(s.world, E.MINE), "Q03 opposing and south gates") \
		and check(E.text(ctrl.model, ["第一房", "蛊窟", "东"]) and E.text(model, ["第一房", "蛊窟", "东"])
			and model.get("waypoint") == E.foot(E.TURN) and _arrow(Vector2.RIGHT)
			and model.get("interactable_gate_id") == "", "Q01 first screen: destination and east turn " + str(model))


func _well() -> bool:
	var initial := state()
	_key(KEY_F)
	var down := present()
	trace("descended " + down.get("hint", ""))
	if not check(state().nav.site == "D4" and state().nav.pos == E.foot(E.WELL, 4)
			and E.text(down, ["井", "地表", "F"]), "Q01 below the well: " + str(down)):
		return false
	if not walk(Vector2i(7, 3)):
		return false
	var lost := present()
	trace("wrong turn " + lost.get("hint", ""))
	if not check(E.text(lost, ["井", "地表"]) and lost.get("waypoint") == E.foot(E.WELL, 4) and _arrow(Vector2.LEFT),
			"Q01 walk away, guide back to well " + str(lost)) or not walk(E.WELL):
		return false
	_key(KEY_F)
	var back := present()
	trace("returned " + back.get("hint", ""))
	return check(state().nav.pos == E.foot(E.WELL) and state().nav.site == "D3" and state().rooms == initial.rooms
		and state().combat.status == "idle" and state().journal.hp == initial.journal.hp
		and E.text(back, ["第一房", "蛊窟", "东"]) and back.get("waypoint") == E.foot(E.TURN),
		"Q01 return to D3 with first guidance restored")


func _approach() -> bool:
	var start: int = state().meta.tick
	if not walk(E.TURN):
		return false
	var turn := present()
	trace("turn " + turn.get("hint", ""))
	var outside: Vector2i = E.ROOMS[E.FIRST].outside
	if not check(E.text(turn, ["南"]) and turn.get("waypoint") == E.foot(outside) and _arrow(Vector2.DOWN),
			"Q01 guide turns south " + str(turn)) or not walk(outside):
		return false
	var ticks: int = state().meta.tick - start
	var here := present()
	trace("Q01 ticks=%d seconds=%.3f " % [ticks, ticks * DT] + here.get("hint", ""))
	return check(ticks > 0 and ticks <= E.LIMIT and here.get("interactable_gate_id") == E.FIRST + ":gate"
		and E.text(here, ["蛊窟", "10", "猎兽拾元石", "向西走入"]), "Q01 within 15s with risk, source and direction")


func _graze_dash() -> bool:
	var initial := state()
	var point := _gate_point(E.FIRST)
	if not point.is_finite():
		return false
	_key(KEY_F)
	if not check(is_same(state(), initial) and desk.info.contains("向西走入"), "Q01 F only shows hint"):
		return false
	_click(point)
	_click(point, true)
	if not check(is_same(state(), initial), "Q01 click/double click only previews"):
		return false
	for i in 30:
		if not step([]) or state().rooms != initial.rooms or state().nav.pos != initial.nav.pos:
			return check(false, "Q01 idle must not enter")
	if not walk(Vector2i(14, 11)):
		return false
	# 在门北侧压向墙，贴着墙走过门槛。扫掠切线没有向内分量。
	for i in 12:
		if not step([KEY_A]):
			return false
	var wall := xy()
	for i in 36:
		if not step([KEY_S]) or state().rooms != initial.rooms or state().combat.status != "idle":
			return check(false, "Q01 tangential movement must not enter")
	trace("Q01 wall graze %s -> %s" % [wall, xy()])
	if not check(absf(wall.x - 908.0) < 0.1 and absf(wall.x - xy().x) < 0.1
			and wall.y < 12 * 64 and xy().y > 13 * 64 and state().journal.hp == initial.journal.hp,
			"Q01 actual contact traversed door y range") or not walk(Vector2i(14, 12)):
		return false
	var old := state()
	_key(KEY_SPACE)
	var opened := false
	for i in 20:
		if not step([KEY_A]):
			return false
		if i == 0 and not check(state().journal.motion.get("dash_timer", 0.0) > 0, "Q01 dash consumed"):
			return false
		if not opened and state().rooms != old.rooms:
			opened = true
			trace("Q01 dash inward step %d" % (i + 1))
			if not check(i < 5 and E.opening(state(), E.FIRST) and state().combat.elapsed == 0
					and state().journal.commands.size() == old.journal.commands.size() + 1, "Q01 single dash entry") \
					or not autosave():
				return false
	_hold([])
	trace("Q01 inward held 20 ticks")
	return check(opened and state().rooms.attempts == {E.FIRST: 1} and state().rooms.revision == 1
		and state().rooms.trail == [] and state().combat.elapsed > 0 and state().combat.status == "active",
		"Q01 held dash does not enter twice")


func _walk_in(id: String) -> bool:
	var s := state()
	for i in 30:
		if not step([]) or state().nav.pos != s.nav.pos or state().rooms != s.rooms:
			return check(false, "waiting in front of a door must not select it " + id)
	var key := KEY_D if id == E.RELIC else KEY_A
	for i in 12:
		if not step([key]):
			return false
		if state().rooms != s.rooms:
			_hold([])
			trace("walked through door")
			return check(E.opening(state(), id) and state().combat.elapsed == 0
				and state().journal.commands.size() == s.journal.commands.size() + 1,
				"one opening on the first inward contact " + id)
	_hold([])
	return check(false, "could not walk in without a button " + id)


func _dash_stop(id: String) -> bool:
	var s := state()
	var right := id == E.RELIC
	var outside: Vector2i = E.ROOMS[id].outside
	var contact := (outside.x + 1) * 64 - 12 if right else outside.x * 64 + 12
	for i in 30:
		if not step([]):
			return false
		if state().nav.pos != s.nav.pos or state().rooms != s.rooms or state().combat.status != s.combat.status:
			return check(false, "idle near gate must not enter " + id)
	_key(KEY_SPACE)
	for i in 60:
		if not step([KEY_D if right else KEY_A]):
			return false
		if i == 0 and not check(state().journal.motion.get("dash_timer", 0.0) > 0, "dash actually activated"):
			return false
		var clearance := (contact - xy().x) if right else (xy().x - contact)
		if clearance < -0.01 or state().rooms != s.rooms or state().combat.status != s.combat.status \
				or state().journal.hp != s.journal.hp:
			return check(false, "dash/hold crossed gate at step %d" % i)
	_hold([])
	var here := present()
	trace("dash contact " + here.get("hint", ""))
	return check(absf(xy().x - contact) < 0.1, "body stopped against door, not at cell center")


func _fork() -> bool:
	var fork := present()
	var choices: Array = fork.get("choices", [])
	trace("Q03 " + str(choices))
	if not check(E.fork(choices), "Q03 simultaneous direction, name and resource for both doors"):
		return false
	if not walk(E.ROOMS[E.FIRST].outside, true):
		return false
	var start := state()
	for key in ([KEY_2, KEY_1, KEY_2] if room == E.MINE else [KEY_2, KEY_1]):
		_key(key)
		var id := E.RELIC if key == KEY_1 else E.MINE
		var preview := present()
		trace("preview " + str(preview.get("focused_gate_id")) + " -> " + str(preview.get("waypoint")))
		var info: Dictionary = ctrl.session.dispatch("RM", "inspect")
		if not check(preview.get("focused_gate_id") == id + ":gate"
				and preview.get("waypoint") == E.foot(E.ROOMS[id].outside)
				and _arrow(Vector2.RIGHT if id == E.RELIC else Vector2.DOWN)
				and state().rooms == start.rooms and state().nav.pos == start.nav.pos
				and state().journal == start.journal and state().actor.snapshot() == start.actor.snapshot()
				and info.ok and E.choices(info.value, [E.RELIC, E.MINE]), "Q03 switch guide only: " + str(preview)):
			return false
	var far := _gate_point(E.RELIC)
	if not far.is_finite():
		return false
	_click(far)
	trace("distant click -> " + desk.info)
	return check(state().rooms == start.rooms and state().nav.pos == start.nav.pos
		and state().combat == start.combat and state().actor.snapshot() == start.actor.snapshot(),
		"Q03 distant click cannot select a door")


func _gate_point(id: String) -> Vector2:
	present()
	var screen: Vector2 = ctrl.field.world_to_screen(E.foot(E.ROOMS[id].gate))
	var intent: Dictionary = ctrl.field.intent({"kind": "click", "point": screen}, ctrl.model)
	if not check(Rect2(Vector2.ZERO, desk.vp_size()).has_point(screen) and intent.get("op") == "interact"
			and intent.get("args", {}).get("gate_id") == id + ":gate", "Q03 actual gate hit " + str(intent)):
		return Vector2.INF
	return screen


func _second() -> bool:
	if not walk(E.ROOMS[room].outside):
		return false
	if not check(present().get("interactable_gate_id") == room + ":gate", "Q03 near selected gate"):
		return false
	var point := _gate_point(room)
	if not point.is_finite():
		return false
	var near := state()
	_key(KEY_F)
	_click(point)
	_click(point, true)
	if not check(is_same(state(), near), "Q03 clicking a door only previews it") or not _walk_in(room):
		return false
	var opened := state()
	var other := E.MINE if room == E.RELIC else E.RELIC
	var id: String = room + ":gate"
	var inspected: Dictionary = ctrl.session.dispatch("RM", "inspect", {"preview_gate_id": other + ":gate"})
	var choices: Array = inspected.value.get("choices", [])
	return check(inspected.ok and choices.size() == 1 and choices[0].gate_id == id and choices[0].locked
		and not opened.rooms.attempts.has(other), "Q03 only selected door remains; locked during battle") \
		and autosave() and Battle.fight(self, room)


func _search() -> bool:
	var key := room + ":find"
	var find: Dictionary = state().world.finds.get(key, {})
	if not check(find.get("kind") == ("chest" if room == E.RELIC else "mine"), "Q03 find in selected room"):
		return false
	var p: Dictionary = find.pos
	if not walk(Vector2i(floori(p.x / 64.0), floori(p.y / 64.0))):
		return false
	present()
	if not check(ctrl.model.get("near_find", {}).get("find_id") == key
			and not state().journal.picked_sources.has(key), "Q03 near unclaimed " + key):
		return false
	var old := state()
	var expected := E.ledger(old)
	expected.sources[key] = true
	if room == E.RELIC:
		expected.mortal += 2
		expected.spirit += 1
	else:
		expected.gold += 18
	_key(KEY_F)
	present()
	trace("Q03 search %s %s spirit=%s" % [key, desk.info, state().actor.refinement.materials.spirit])
	if not check(state().rooms == old.rooms and E.ledger(state()) == expected
			and ctrl.model.get("near_find", {}).is_empty(), "Q03 exact one-time search " + key) or not autosave():
		return false
	_key(KEY_F)
	return check(E.ledger(state()) == expected, "Q03 second F gives nothing")


func _return_visit() -> bool:
	var original := state()
	if not _resume():
		return false
	present()
	_key(KEY_F)
	if not check(ctrl.model.get("near_find", {}).is_empty() and E.ledger(state()) == E.ledger(original),
			"Q03 no resource respawn on reload") or not walk(E.ROOMS[room].outside, true):
		return false
	var other := E.RELIC if room == E.MINE else E.MINE
	room = other
	if not walk(E.ROOMS[other].outside) or not _dash_stop(other):
		return false
	var blocked := present()
	if not check(blocked.get("interactable_gate_id") == "" and E.text(blocked, ["已选", "封闭"], "lock_reason"),
			"Q03 other door locked after load " + str(blocked)):
		return false
	_key(KEY_F)
	if not check(state().rooms == original.rooms and state().combat == original.combat,
			"Q03 cannot take other branch after reload"):
		return false
	room = E.FIRST
	if not walk(E.ROOMS[room].outside) or not walk(E.ROOMS[room].inside):
		return false
	var target := ""
	for key in state().journal.ground:
		var drop: Dictionary = state().journal.ground[key]
		if drop.room_id == E.FIRST and drop.kind == "gold":
			target = key
			break
	if not check(not target.is_empty(), "Q03 first-room gold survived next fight and reload"):
		return false
	var pos: Dictionary = state().journal.ground[target].pos
	var dest := Vector2i(floori(pos.x / 64.0), floori(pos.y / 64.0))
	var balance: int = state().actor.gold
	if not walk(dest):
		return false
	trace("Q03 recovered %s gold %d -> %d" % [target, balance, state().actor.gold])
	if not check(state().journal.picked_sources.has(target) and not state().journal.ground.has(target)
			and state().actor.gold > balance, "Q03 walked over first-room gold"):
		return false
	_key(KEY_F)
	for i in 60:
		if not step([]):
			return false
	trace("old room +60, trail=" + str(state().rooms.trail))
	var expected := E.ledger(original)
	for key in original.journal.ground:
		if state().journal.picked_sources.has(key):
			if expected.ground[key].kind == "gold":
				expected.gold += expected.ground[key].val
			else:
				expected.stones.append(expected.ground[key].stone)
			expected.sources[key] = true
			expected.ground.erase(key)
	if not check(state().rooms == original.rooms and state().combat == original.combat
			and E.ledger(state()) == expected, "Q03 returning only gathers existing ground drops") or not _resume():
		return false
	return check(E.ledger(state()) == expected and not state().journal.ground.has(target),
		"Q03 old room pickup stays consumed across second reload")


func _journey() -> bool:
	if route == "v1":
		return _legacy()
	if not _safe_start() or (route == "well" and not _well()) or not _approach():
		return false
	if route == "well":
		return _graze_dash()
	if not _walk_in(E.FIRST) or not autosave() or not Battle.fight(self, room):
		return false
	room = E.RELIC if route == "relic" else E.MINE
	return _fork() and _second() and _search() and _return_visit()


func _run() -> void:
	print("ROOMS_Q saves=", ProjectSettings.globalize_path(folder))
	var defs := F.Catalog.new()
	if check(defs.load_all(), "catalog"):
		Contracts.run(self, defs)
		for path in ["v1", "well", "relic", "mine"]:
			route = path
			room = E.FIRST
			before = {}
			var errors := failures
			if await _open() and _journey() and failures == errors:
				completed.append(route)
				print("COMPLETE ", route)
			else:
				print("BLOCKED ", route, " prerequisites; no dependent steps credited")
			_hold([])
			desk.free()
			await process_frame
	if failures == 0:
		check(completed == ["v1", "well", "relic", "mine"], "all four journeys required")
	print("GROWTH_ROOMS_JOURNEY checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
