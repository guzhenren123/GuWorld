extends SceneTree

const Main = preload("res://app/main.tscn")
const F = preload("res://tests/growth_rooms_fixtures.gd")
const Session = preload("res://rules/growth/integration/session.gd")
const Frame = preload("res://app/growth/integration/frame.gd")
const VP := Vector2(1280, 800)
const FIRST_HINT := "第一房 · 妖兽蛊窟　沿山路往东"
const FIRST_OFFER := "妖兽蛊窟　10 敌 · 猎兽拾元石　向西走入"
const FORK := ["出门正对面：宝匣 开宝匣取蛊材", "沿廊向南：元矿 寻矿脉采元石"]
const STONE_FORK := ["出门正对面：元矿 寻矿脉采元石", "沿廊向南：宝匣 开宝匣取蛊材"]
const FIRST_KEY := "surface3:13:12"
const RELIC_KEY := "surface3:17:12"

var checks := 0
var failures := 0
var completed := []
var desk
var ctrl
var defs
var folder := "user://growth-rooms-ui-%d-%d/" % [OS.get_process_id(), Time.get_ticks_usec()]
var capture := "--capture" in OS.get_cmdline_user_args()
var small_window := "--small-window" in OS.get_cmdline_user_args()


# A door tap, the interaction action and F must never select a room. Count
# attempted commands even if a guard or the command ledger would reject them.
class RejectedDoor extends Session:
	var sent := []

	func dispatch(target: String, op: String, args := {}, command_id := "") -> Dictionary:
		if target == "RM" and op not in ["inspect", "service_options"]:
			sent.append({"op": op, "args": args.duplicate(), "command_id": command_id})
			return Ports.result("blocked")
		return super.dispatch(target, op, args, command_id)


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)
	return ok


func _key_event(code: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	desk._input(event)


func _key(code: Key) -> void:
	_key_event(code, true)
	_key_event(code, false)


func _click(point: Vector2, double := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.double_click = double
	desk._input(event)
	event.pressed = false
	desk._input(event)


func _button(action: String) -> void:
	if not capture:
		desk._act(action)
		return
	for entry in desk.buttons:
		if entry.action == action:
			var rect: Rect2 = entry.rect
			check(Rect2(Vector2.ZERO, desk.vp_size()).encloses(rect), "button fits: " + action)
			_click(rect.get_center())
			return
	check(false, "missing button: " + action)


func _resume_after_blur() -> void:
	# Main._blur pauses the game when another desktop window takes focus.
	# Resume through the menu before sending any more scripted field inputs.
	if ctrl.focus == "pause":
		var state: Dictionary = ctrl.session.state
		print("CAPTURE focus lost at t=", state.meta.tick, "; resume with Esc")
		_key(KEY_ESCAPE)
		check(ctrl.focus == "field" and is_same(state, ctrl.session.state), "resume after focus loss without a command")


func _capture(label: String) -> void:
	if not capture:
		return
	desk.queue_redraw()
	await RenderingServer.frame_post_draw
	check(ctrl.focus == ("slots" if label.ends_with("-slots") else "field"), label + " visible: " + ctrl.focus)
	var image := root.get_texture().get_image()
	if small_window:
		check(image != null and image.get_size() == Vector2i(960, 600) and image.save_png(folder + label + ".png") == OK, label)
		return
	check(image != null and image.get_size() == Vector2i(VP) and image.save_png(folder + label + ".png") == OK, label)


func _walk(s: Session, x: int, y: int) -> bool:
	var target := Vector2(x * 64 + 32, y * 64 + 32)
	var speed: float = s.state.actor.compute_stats().move_speed
	for i in 400:
		var pos: Dictionary = s.state.nav.pos
		var motion := target - Vector2(pos.x, pos.y)
		if motion.length() < 0.01:
			ctrl._present_field(desk)
			return true
		if not s.step(motion / (speed * Session.Tick.DT)).ok:
			break
	return check(false, "walk to %s from %s" % [target, s.state.nav.pos])


func _begin(arena: String, seed_value: int, label: String) -> bool:
	desk.seed_value = seed_value
	if not desk.hub.active:
		_key(KEY_E)
	var hub = desk.hub.hub_sim
	var station: Dictionary = hub.station_by_id("portal_dungeon")
	for i in 180:
		if hub.near_station.get("id") == "portal_dungeon":
			break
		var dir: Vector2 = hub.sim.player_pos.direction_to(station.pos)
		hub.step(Session.Tick.DT, dir, false, Vector2.INF, false)
	_key(KEY_F)
	if not check(desk.hub.modal == "portal_dungeon", "enter 南疆问道"):
		return false
	desk._act("hub_dg_arena:" + arena)
	_key(KEY_E)
	if not check(ctrl.focus == "slots" and ctrl.template.get("start_arena_id") == arena and not desk.hub.active,
			"copy start arena before leaving hub: " + arena):
		return false
	await _capture(label + "-slots")
	_key(KEY_ENTER)
	if not check(ctrl.focus == "field", "create " + arena + ": " + desk.info):
		return false
	var s: Dictionary = ctrl.session.state
	check(s.meta.seed == seed_value and s.meta.start_arena_id == arena and s.meta.generator_version == 2
		and s.actor.difficulty_id == "standard", "new character carries setup")
	check(s.nav.site == "D3" and s.nav.pos == F.center(F.cell(5, 3)) and ctrl.model.title == "青茅山",
		"both campaigns start at the same D3 well")
	var disk := Session.new(defs, ctrl.save_root)
	check(disk.resume(s.meta.character_id).ok and disk.state.meta.start_arena_id == arena, "saved arena: " + arena)
	return true


func _live(arena: String, seed_value: int, south := false) -> void:
	var label := arena + ("-south" if arena == "qingmao" and south else "")
	if not await _begin(arena, seed_value, label):
		return
	if capture and label == "qingmao":
		# Exercise the existing Main._blur -> Esc check even on an idle desktop.
		root.focus_exited.emit()
	var s: Session = ctrl.session
	var m: Dictionary = ctrl.model
	if not check(m.hint == FIRST_HINT and not m.arrow.is_empty() and m.arrow.direction == Vector2.RIGHT,
			"start hint and eastward turn: " + m.hint):
		return
	check(m.room.interactable_gate_id == "" and m.arrow.tip.x < m.viewport.x, "no remote confirm; arrow fits")
	await _capture(label + "-well")
	_key_event(KEY_F, true)
	check(s.state.nav.site == "D4" and ctrl.model.hint == "蛊窟在地表　F 沿井返回", "wrong turn points back")
	_key_event(KEY_F, true, true)
	_key_event(KEY_F, true)
	_key_event(KEY_F, false)
	check(s.state.nav.site == "D4", "key repeat cannot bounce across the well")
	if arena == "qingmao" and not south:
		await _capture("qingmao-wrong-turn")
	_key(KEY_F)
	check(s.state.nav.site == "D3" and ctrl.model.hint == FIRST_HINT, "well remains usable")
	if not _walk(s, 14, 3):
		return
	check(ctrl.model.arrow.get("direction") == Vector2.DOWN, "arrow turns with the road")
	if arena == "qingmao" and not south:
		await _capture("qingmao-turn")
	_key_event(KEY_F, true)
	if not _walk(s, 14, 12):
		_key_event(KEY_F, false)
		return
	_key_event(KEY_F, true)
	_key_event(KEY_F, false)
	check(s.state.rooms.picked.is_empty() and ctrl.model.room.interactable_gate_id != "", "held before arrival cannot enter")
	desk.info = "" # The scripted walk skips wall-clock toast expiration.
	m = ctrl.model
	if not check(m.hint == FIRST_OFFER and m.cells[FIRST_KEY].door.near and m.cells[FIRST_KEY].door.inward == Vector2.LEFT
			and m.cells[FIRST_KEY].symbol == "#"
			and s.state.rooms.picked == "" and s.state.combat.status == "idle"
			and ctrl.Panels.FieldHud._interact_label(ctrl) == "交互", "standing beside the doorway: " + m.hint):
		return
	await _capture(label + "-gate")
	if label == "qingmao":
		await _navigation()
		_button("growth_back")
		await _shot("pause", "pause")
	else:
		_key(KEY_ESCAPE)
	_key(KEY_F)
	check(ctrl.focus == "pause" and s.state.rooms.picked == "", "menu owns F")
	_key(KEY_ESCAPE)
	_click(ctrl.field.world_to_screen(s.state.nav.pos) + Vector2(18, 0))
	check(not ctrl._aim.is_empty(), "aim queued before entry")
	_motion(Vector2.LEFT, false, true)
	if not check(s.state.combat.status == "active" and s.state.rooms.picked == F.FIRST
			and s.state.rooms.attempts == {F.FIRST: 1}, "walk in once: " + str(desk.info)):
		return
	m = ctrl.model
	check(ctrl._aim.is_empty() and not ctrl._held and not ctrl._targeting, "entry consumes previous aim")
	check(s.state.nav.pos == F.center(F.cell(12, 12)) and m.room.interactable_gate_id.is_empty()
		and m.arrow.is_empty() and m.room.lock_reason == "战斗中 · 清敌后开门"
		and m.cells[FIRST_KEY].door.reason == m.room.lock_reason, "land inside a sealed room")
	check(m.battle.text == "在场 4 · 待出 6" and s.state.combat.region_id == arena, "opening counts and roster")
	var roster: Array = defs.arenas_by_id[arena].enemies.map(func(e): return e.icon)
	var rendered := 0
	for actor in m.actors:
		if actor.kind != "enemy":
			continue
		rendered += 1
		var match_entity: bool = s.state.combat.entities.any(func(e):
			return e.id == actor.id and e.icon == actor.icon and e.name == actor.name)
		check(match_entity and actor.icon in roster and actor.spawning and actor.name in m.battle.names,
			"actual prewarning art and name: " + actor.id)
	check(rendered > 0, "at least one opening enemy visible")
	print("LIVE ", seed_value, " ", arena, " ", s.state.combat.encounter_id, " ", m.battle)
	await _capture(label + "-opening")
	if capture:
		var art = ctrl.field._renderer._art
		check(art.textures.get(m.cells[FIRST_KEY].door.portal) != null, "portal texture loaded")
		for actor in m.actors:
			if actor.kind == "enemy":
				check(art.textures.get(actor.icon) != null, "enemy texture loaded: " + actor.name)
	if await _clear_first(s, label):
		await _second(s, label, south)


# Exercise the first clear with ordinary motion and auto-aim. No injected
# combat result: the second-room UI must appear on the actual winning frame.
func _clear_first(s: Session, label: String) -> bool:
	var path := [Vector2(11, 8), Vector2(2, 8), Vector2(2, 17), Vector2(11, 17)]
	var corner := 0
	for i in 1800:
		if s.state.combat.status != "active":
			break
		var foot: Dictionary = s.state.nav.pos
		var delta: Vector2 = path[corner] * 64 + Vector2(32, 32) - Vector2(foot.x, foot.y)
		if delta.length() < 10:
			corner = (corner + 1) % path.size()
		var step := s.step(delta.normalized())
		if not step.ok:
			return check(false, "%s first fight step %d: %s" % [label, i, step.code])
		if i == 64:
			ctrl._present_field(desk)
			var wave: Dictionary = ctrl.model.battle
			check(wave.alive == s.state.combat.entities.size() and wave.left == 4 and ctrl.model.arrow.is_empty(),
				"live HUD updates after two reinforcements")
			await _capture(label + "-battle")
		elif capture and i % 60 == 0:
			await process_frame
	ctrl._present_field(desk)
	print("CLEAR ", label, " t=", s.state.meta.tick, " ", s.state.combat.status, " ", ctrl.model.room.choices)
	return check(s.state.combat.status == "won" and s.state.rooms.trail == [F.FIRST] and s.state.rooms.picked == ""
		and ctrl.model.battle.is_empty(), "first clear: " + label)


func _second(s: Session, label: String, south: bool) -> void:
	var expected := FORK if s.state.meta.seed == 0 else STONE_FORK
	var choices: Array = ctrl.model.room.choices
	if not check(choices.map(func(c): return c.text) == expected, "both live directions and payouts: " + label):
		return
	check("走入" in ctrl.model.hint and "点" not in ctrl.model.hint, "fork explains movement without requiring a tap")
	await _capture(label + "-fork")
	if not _walk(s, 12, 12) or not _walk(s, 14, 12):
		return
	var before: Dictionary = s.state.rooms.duplicate(true)
	var seen: Dictionary = s.state.nav.seen.duplicate(true)
	_key(KEY_1 if south else KEY_2)
	_key(KEY_2 if south else KEY_1)
	var index := 1 if south else 0
	var id := "c1.r02.b" if south else "c1.r02.a"
	check(ctrl.model.room.focused_gate_id == id + ":gate" and s.state.rooms == before and s.state.nav.seen == seen
		and ctrl.model.arrow.get("direction") == (Vector2.DOWN if south else Vector2.RIGHT), "only preview: " + label)
	if not _walk(s, 14 if south else 16, 25 if south else 12):
		return
	var offer := "宝匣　11 敌 · 开宝匣取蛊材" if "宝匣" in expected[index] else "元矿　11 敌 · 寻矿脉采元石"
	offer += "　向西走入" if south else "　向东走入"
	if not check(ctrl.model.hint == offer and ctrl.model.room.interactable_gate_id == id + ":gate"
			and s.state.rooms == before, "live second offer: " + ctrl.model.hint):
		return
	await _capture(label + "-second-gate")
	# The optional preview must not override the player's physical choice.
	_key(KEY_1 if south else KEY_2)
	_motion(Vector2.LEFT if south else Vector2.RIGHT, false, true)
	print("SECOND ", label, " ", s.state.combat.encounter_id, " ", ctrl.model.battle)
	if check(s.state.rooms.picked == id and s.state.rooms.attempts == {F.FIRST: 1, id: 1}
		and ctrl.model.battle.get("text") == "在场 4 · 待出 7" and ctrl.model.room.choices.is_empty()
		and ctrl.model.arrow.is_empty(), "walking opens the intended second fight: " + label):
		completed.append(label)
	await _capture(label + "-second-opening")


func _sample(probe: RejectedDoor, stage: String) -> Dictionary:
	var sample := F.sample(stage, defs)
	probe.state = sample.duplicate()
	probe.state.actor = F.actor_copy(defs, sample.actor)
	desk.info = ""
	ctrl._preview_gate_id = ""
	ctrl._present_field(desk)
	var m: Dictionary = ctrl.model
	check(m.room.get("revision") == sample.frame.revision and m.room.get("interactable_gate_id") == sample.frame.interactable_gate_id,
		"RM.inspect agrees with X0: " + stage)
	return m


func _fixtures() -> void:
	var original: Session = ctrl.session
	var probe := RejectedDoor.new(defs, "")
	ctrl.session = probe
	var m := _sample(probe, "outside")
	if not check(m.hint == FIRST_OFFER, "X0 gate offer"):
		ctrl.session = original
		return
	var locked: Dictionary = m.cells[RELIC_KEY].door
	check(not locked.near and "第一房" in locked.reason, "future room explains prerequisite")
	_click(ctrl.field.world_to_screen(F.center(F.cell(17, 12))))
	check(probe.sent.is_empty() and desk.info == locked.reason, "explicit locked click cannot select adjacent first door")
	await _capture("x0-locked")
	var plaque: Vector2 = ctrl.field.world_to_screen(F.center(F.cell(13, 12))) + Vector2(-34, -78)
	var request: Dictionary = ctrl.field.intent({"kind": "click", "point": plaque}, ctrl.model).get("args", {})
	var stationary := probe.state
	if check(request.get("gate_id") == F.FIRST + ":gate", "plaque edge targets first door"):
		var old := request.duplicate()
		old.revision -= 1
		ctrl._interact(desk, old)
		old = request.duplicate()
		old.character_id = "another-role"
		ctrl._interact(desk, old)
		check(probe.sent.is_empty() and ctrl._preview_gate_id == "", "stale pointer cannot redirect the guide")
	_key_event(KEY_F, true)
	for i in 3:
		_key_event(KEY_F, true, true)
		_key_event(KEY_F, true)
	_key_event(KEY_F, false)
	_key(KEY_F)
	_click(plaque)
	_click(plaque, true)
	await _capture("x0-preview")
	_button("growth_interact")
	check(probe.sent.is_empty() and is_same(stationary, probe.state) and ctrl._preview_gate_id == F.FIRST + ":gate"
		and "向西走入" in desk.info, "F, HUD and plaque only indicate the route")
	probe.sent.clear()
	m = _sample(probe, "gap")
	check(m.battle.text == "在场 0 · 待出 6　增援将至" and m.room.choices.is_empty()
		and m.cells[FIRST_KEY].symbol == "#" and m.arrow.is_empty(), "gap keeps gate closed, no branch prompt")
	await _capture("x0-gap")
	m = _sample(probe, "fork")
	check(m.room.choices.map(func(c): return c.text) == FORK and m.cells[FIRST_KEY].symbol == "."
		and not m.cells[RELIC_KEY].door.near, "fork shows both payouts and opens old gate")
	await _capture("x0-fork")
	if _walk(probe, 14, 12):
		var before: Dictionary = probe.state.nav.seen.duplicate(true)
		var progress: Dictionary = probe.state.rooms.duplicate(true)
		var journal: Dictionary = probe.state.journal.duplicate(true)
		_key(KEY_2)
		check(ctrl.model.room.focused_gate_id == F.MINE + ":gate" and ctrl.model.arrow.get("direction") == Vector2.DOWN,
			"preview south")
		await _capture("x0-south")
		_button("growth_preview:" + F.RELIC + ":gate")
		check(ctrl.model.room.focused_gate_id == F.RELIC + ":gate" and ctrl.model.arrow.get("direction") == Vector2.RIGHT,
			"preview across")
		await _capture("x0-across")
		_click(ctrl.field.world_to_screen(F.center(F.cell(17, 12))))
		check(probe.sent.is_empty() and probe.state.nav.seen == before and probe.state.rooms == progress
			and probe.state.journal == journal, "previews and distant click do not choose, discover or commit")
		var atlas := Frame.build(probe.state, VP, "atlas")
		check(not atlas.has("room") and not atlas.terrain_view.has("gates") and atlas.actors.is_empty()
			and atlas.terrain_view.layouts.surface3.rows[12][18] == " ", "no branch interior or room details in atlas")
	m = _sample(probe, "mine_outside")
	check("元矿　11 敌 · 寻矿脉采元石　向西走入" == m.hint, "mine offer")
	await _capture("x0-mine-gate")
	_key(KEY_1)
	check(ctrl.model.room.focused_gate_id == F.RELIC + ":gate" and ctrl.model.room.interactable_gate_id == F.MINE + ":gate"
		and ctrl.model.hint == m.hint, "previewing another route does not redirect the nearby door")
	var point: Vector2 = ctrl.field.world_to_screen(F.center(F.cell(13, 25)))
	_click(point)
	_click(point, true)
	check(probe.sent.is_empty() and ctrl.model.room.focused_gate_id == F.MINE + ":gate",
		"clicking the other door changes only the preview")
	m = _sample(probe, "mine")
	check(m.battle.text == "在场 4 · 待出 7" and m.room.choices.is_empty(), "mine prewarnings count as live")
	_sample(probe, "camp")
	if _walk(probe, 14, 3) and _walk(probe, 14, 12) and _walk(probe, 16, 12):
		check("已选" in ctrl.model.hint and ctrl.model.room.interactable_gate_id == "", "unchosen branch explains lock")
		_key(KEY_F)
		check(probe.sent.is_empty() and "已选" in desk.info, "unchosen gate rejects F locally")
		await _capture("x0-other-lock")
	ctrl.session = original
	ctrl._present_field(desk)


func _enemy_projection() -> void:
	var sample := F.sample("opening", defs)
	for arena_id in ["qingmao", "stone_forest"]:
		var s := sample.duplicate(true)
		s.actor = F.actor_copy(defs, sample.actor)
		s.meta.start_arena_id = arena_id
		var arena: Dictionary = defs.arenas_by_id[arena_id]
		# A controlled frame, independent of the live playthrough.
		s.combat.entities[0].hp = 0
		s.combat.entities[1].is_boss = true
		s.combat.spawn.elites_left = 1
		var f := Frame.build(s, VP, "field")
		check(f.battle.alive == 3 and f.battle.left == 6 and f.actors.size() == 3, "dead excluded, elites included once")
		check(f.actors[0].icon == arena.boss_icon and f.actors[0].name == arena.boss, "boss identity: " + arena_id)


# B/C 1. X0 safety rooms have no playable history. Only the final storage
# request is buffered here; prices, claims, receipts and replays all use X.
class ServiceSession extends Session:
	var queries := []
	var sent := []
	var saved := []
	var last := {}
	var fail_write := false
	var during_write: Callable

	func dispatch(target: String, op: String, args := {}, command_id := "") -> Dictionary:
		if target == "RM" and op == "service_options":
			queries.append({"args": args.duplicate(), "command_id": command_id})
		if target == "RM" and op in ["service", "choose_upgrade", "search"]:
			sent.append({"op": op, "args": args.duplicate(), "command_id": command_id})
			last = super.dispatch(target, op, args, command_id)
			return last
		return super.dispatch(target, op, args, command_id)

	func _storage(op: String, id: String, args := {}) -> Dictionary:
		if op != "save" or id != state.meta.character_id or args.get("expected_revision") != revision:
			return Ports.result("bad_input")
		if during_write.is_valid():
			var callback := during_write
			during_write = Callable()
			callback.call()
		if fail_write:
			return Ports.result("io_error", {"save_state": "not_applied", "retryable": true})
		saved.append(args.snapshot.duplicate(true))
		return Ports.result("ok", {"revision": revision + 1})


func _controlled(sample: Dictionary) -> ServiceSession:
	var bridge := ServiceSession.new(defs, "")
	bridge.state = sample.merged({"actor": F.actor_copy(defs, sample.actor)}, true)
	ctrl.session = bridge
	desk.info = ""
	ctrl._preview_gate_id = ""
	ctrl._set_focus(desk, "field")
	return bridge


func _field_loot() -> void:
	var sample := F.sample("well", defs)
	var world: Dictionary = sample.world.merged({"finds": Session.Finds.build(sample.world)})
	var id := "field:surface3:2:1"
	for input in ["keyboard", "mouse", "touch"]:
		var nav: Dictionary = sample.nav.merged({"pos": F.center(F.cell(3, 1))}, true)
		var game := _controlled(sample.merged({"nav": nav, "world": world}, true))
		var loot: Array = ctrl.model.objects.filter(func(o): return o.type == "loot" and o.id == id)
		if not check(loot.size() == 1 and ctrl.model.near_find.get("action") == "搜寻",
				"visible pack without any combat: " + input):
			return
		var point: Vector2 = loot.front().hit.get_center()
		if input == "keyboard":
			await _capture("loot-pack")
			_key(KEY_F)
		elif input == "mouse":
			_click(point)
			_click(point, true)
		else:
			_touch(point, true)
			_touch(point, false, 0, false, true)
			check(game.sent.is_empty(), "canceling a tap leaves the pack intact")
			_tap(point)
		check(game.sent.size() == 1 and game.sent.front().args.find_id == id and game.saved.size() == 1
			and game.state.actor.gold == sample.actor.gold + 6 and game.state.journal.picked_sources.has(id)
			and ctrl.model.near_find.is_empty() and not ctrl.model.objects.any(func(o): return o.id == id),
			"one field interaction and immediate removal: " + input)
	var mine := F.sample("mine", defs)
	var point: Dictionary = world.finds[F.MINE + ":find"]
	var pos: Dictionary = point.pos.merged({"x": point.pos.x - 64.0}, true)
	var battle := _controlled(mine.merged({"world": world, "nav": mine.nav.merged({"pos": pos}, true)}, true))
	check(ctrl.model.near_find.get("action") == "采矿" and not ctrl.model.battle.is_empty(), "vein visible before victory")
	await _capture("loot-mine")
	_key(KEY_F)
	check(battle.state.actor.gold == mine.actor.gold + 18 and battle.state.combat.status == "active"
		and battle.state.journal.picked_gold == 0 and ctrl.model.near_find.is_empty(), "mining separate from kill drops")
	var fork := F.sample("fork", defs)
	var ground_pos: Dictionary = fork.journal.ground.values().front().pos
	var field := _controlled(fork.merged({"world": world, "nav": fork.nav.merged({"pos": ground_pos}, true)}, true))
	check(ctrl.model.objects.any(func(o): return o.type == "loot" and o.kind == "gold")
		and ctrl.model.result.lines.any(func(line): return "地上还有 8 元石" in line), "unclaimed coins on field and report")
	await _capture("loot-ground")
	var walk := field.step(Vector2.RIGHT)
	ctrl._present_field(desk)
	check(walk.ok and walk.value.get("field_gold", 0) > 0 and not ctrl.model.result.lines.any(
		func(line): return "地上还有 8 元石" in line), "walking updates remaining visible loot")


func _choose(action: String) -> void:
	# Use the rendered rectangle in the window; send the same bound HUD
	# action without a renderer. Always include the second double-click event.
	var point := Vector2.ZERO
	if capture:
		desk.queue_redraw()
		await RenderingServer.frame_post_draw
		var drawn := []
		for entry in desk.buttons:
			if entry.action.begins_with("growth_choice:"):
				var rect: Rect2 = entry.rect
				check(entry.get("enabled", true) and ctrl.offers.actions.has(entry.action)
					and Rect2(Vector2.ZERO, VP).encloses(rect) and drawn.all(func(other): return not rect.intersects(other)),
					"visible, distinct hit rectangle: " + entry.action)
				drawn.append(rect)
			if entry.action == action:
				point = entry.rect.get_center()
		check(drawn.size() == ctrl.offers.actions.size(), "each enabled option has one rendered button")
	_button(action)
	_click(point, true)


func _upgrade_disk(s: Session, revision: int) -> bool:
	var reader := Session.new(defs, s.save_root)
	if not check(reader.resume(F.ROLE).ok and reader.revision == revision and s.revision == revision
			and reader._character(reader.state) == s._character(s.state), "A5 cold resume at revision %d" % revision):
		return false
	var src := ProjectSettings.globalize_path(s.save_root + "characters/x0.v1")
	var dst := ProjectSettings.globalize_path(folder + "upgrade-%d.v1" % revision)
	return check(DirAccess.copy_absolute(src, dst) == OK, "preserve actual upgrade save %d" % revision)


func _open_fork() -> bool:
	ctrl.open(desk)
	if not check(ctrl.focus == "slots" and ctrl.characters.size() == 1, "isolated upgrade slot"):
		return false
	_key(KEY_1)
	return check(ctrl.focus == "field" and ctrl.session.state.meta.character_id == F.ROLE
		and ctrl.session.state.rooms.revision == 2, "controller resumed the first-clear slot")


func _upgrade_ui() -> void:
	ctrl.save_root = folder + "upgrades/"
	var sample := F.sample("fork", defs)
	var seed_session := Session.new(defs, ctrl.save_root)
	if not check(seed_session._storage("create", F.ROLE, {"snapshot": sample.save}).ok, "create real first-clear save") \
			or not _open_fork():
		return
	var s: Session = ctrl.session
	var groups: Array = s.state.journal.settlement.pending_upgrades
	var view: Dictionary = ctrl.offers
	if not check(view.counts == {"levelup": 1, "insight": 1} and view.service.is_empty() and not view.in_battle
			and view.upgrades.size() == 2 and groups.size() == 2, "first clear offers a stat and an insight"):
		return
	var before: Dictionary = s.state
	for i in groups.size():
		var group: Dictionary = groups[i]
		var options: Array = view.upgrades[i].options
		for j in group.choices.size():
			var choice = group.choices[j]
			var request: Dictionary = view.actions[options[j].action]
			var label: String = before.actor.stat_gain_text(choice.stat, choice.value) if i == 0 else before.actor.path_name(choice)
			check(label in options[j].label and request.op == "choose_upgrade"
				and request.args == {"option_id": group.option_ids[j], "character_id": F.ROLE}
				and not request.command_id.is_empty(), "visible upgrade and exact X intent: " + group.option_ids[j])
	check(view.actions[view.upgrades[1].options.back().action].args.option_id == groups[1].skip_id, "explicit skip ID")
	var old: String = view.upgrades[0].options[0].action
	_key(KEY_G)
	_key(KEY_L)
	_key(KEY_ENTER)
	check(ctrl.upgrade_folded and ctrl.offers.actions.is_empty() and ctrl.offer_focus == "" and is_same(s.state, before),
		"folding suspends choices without discarding the queue")
	_key(KEY_G)
	desk._act(old)
	check("失效" in desk.info and is_same(s.state, before), "an old button cannot choose from a reopened list")
	desk.info = ""
	_key(KEY_2)
	var preview: Dictionary = ctrl.model.room.duplicate(true)
	check(preview.focused_gate_id == F.MINE + ":gate" and is_same(s.state, before), "door preview with upgrades open")
	if not _upgrade_disk(s, 0):
		return
	await _capture("bc1-upgrades")
	var stat: Dictionary = ctrl.offers.upgrades[0].options[0]
	var request: Dictionary = ctrl.offers.actions[stat.action]
	var expected: Dictionary = before.actor.compute_stats({}, "", groups[0].choices[0])
	await _choose(stat.action)
	if not check(not ctrl.upgrade_note.get("failed", true) and ctrl.upgrade_note.message == stat.label
			and stat.label == "催蛊速度 +5%" and s.state.actor.compute_stats() == expected
			and s.state.actor.stats_bonus.stat_attack_speed == 5, "real level-up changes stats and displays the actual gain"):
		return
	check(ctrl.offers.counts == {"levelup": 0, "insight": 1} and s.state.journal.settlement.pending_upgrades == [groups[1]]
		and ctrl.offers.upgrades.size() == 1 and ctrl.offers.upgrades[0].title == "流派参悟", "remaining choices 0/1")
	check(s.state.rooms == before.rooms and s.state.nav == before.nav and ctrl.model.room == preview
		and s.state.meta.tick == before.meta.tick and s.state.journal.serial == before.journal.serial + 1
		and s.state.journal.commands.has(request.command_id), "one stat command keeps door preview, foot, clock and rooms")
	await _capture("bc1-stat-receipt")
	var after: Dictionary = s.state
	desk._act(stat.action)
	var replay := s.dispatch("RM", request.op, request.args, request.command_id)
	check("失效" in desk.info and replay.ok and replay.value == {"duplicate": true} and is_same(s.state, after),
		"retired button and same-command replay do not spend an insight")
	if not _upgrade_disk(s, 1):
		return
	print("BC1 STAT ", request.command_id, " ", ctrl.upgrade_note, " pending=1/1->0/1 disk=0->1 rooms=2")
	# Close without a second, unrelated manual save. Reopening goes through
	# the normal list -> controller -> Session.resume path.
	var previous := s
	ctrl._close(desk)
	if not _open_fork():
		return
	s = ctrl.session
	check(s != previous and s.state.actor.compute_stats() == expected and s.state.actor.snapshot() == after.actor.snapshot()
		and ctrl.upgrade_note.is_empty() and ctrl.offers.counts == {"levelup": 0, "insight": 1}
		and s.state.journal.settlement.pending_upgrades == [groups[1]], "reopened HUD agrees with the upgraded actor")
	var insight: Dictionary = ctrl.offers.upgrades[0].options[0]
	var insight_request: Dictionary = ctrl.offers.actions[insight.action]
	_key(KEY_J)
	check(ctrl.offer_focus == ctrl.offers.upgrades[0].options.back().action, "backward focus reaches skip")
	_key(KEY_L)
	check(ctrl.offer_focus == insight.action and s.revision == 1, "forward focus wraps without writing")
	_key_event(KEY_ENTER, true)
	_key_event(KEY_ENTER, true, true)
	_key_event(KEY_ENTER, true)
	_key_event(KEY_ENTER, false)
	check(ctrl.upgrade_note.message == "月道心印 +20" and s.state.actor.insight.moon == 20 and s.state.actor.marks.moon == 20
		and s.state.actor.stats_bonus == after.actor.stats_bonus, "insight receipt, insight, marks and prior stat")
	check(ctrl.offers.counts == {"levelup": 0, "insight": 0} and ctrl.offers.actions.is_empty()
		and s.state.journal.settlement.pending_upgrades.is_empty() and s.state.journal.serial == after.journal.serial + 1
		and s.state.journal.commands.has(insight_request.command_id) and s.state.rooms == before.rooms,
		"held Enter confirms once and leaves 0/0, room revision unchanged")
	if not _upgrade_disk(s, 2):
		return
	print("BC1 INSIGHT ", insight_request.command_id, " ", ctrl.upgrade_note, " pending=0/1->0/0 disk=1->2 rooms=2")
	await _capture("bc1-insight-receipt")
	_key(KEY_G)
	check(ctrl.upgrade_note.is_empty() and s.revision == 2, "close final receipt without another save")
	if _walk(s, 14, 12) and _walk(s, 16, 12):
		_motion(Vector2.RIGHT, false, true)
		check(s.state.rooms.picked == F.RELIC and s.state.combat.status == "active"
			and s.state.journal.opener.actor.stats_bonus.stat_attack_speed == 5 and s.state.actor.insight.moon == 20
			and ctrl.upgrade_note.is_empty() and ctrl.offers.actions.is_empty(), "upgraded character in next real encounter")
		var arena = s.ports.modules.A4.Adapter.restore(F.actor_copy(defs, s.state.actor.snapshot()), s.state.combat, s.state.nav.pos)
		check(arena != null and arena.cached_stats == s.state.actor.compute_stats(), "next combat receives upgraded stats")


func _queued_upgrades() -> void:
	# Continue a copy of the first live route. The second win earns another
	# choice in each group, so even a button in the *same slot* must retire.
	var live := Session.new(defs, folder + "growth/")
	var id := "river-000001"
	if not check(live.resume(id).ok and live.state.rooms.picked == F.RELIC, "read the live relic encounter"):
		return
	var s := Session.new(defs, folder + "queued/")
	if not check(s._storage("create", id, {"snapshot": live._character(live.state)}).ok, "preserve A and copy live route"):
		return
	ctrl.session = s
	ctrl._select(desk, id)
	if not check(ctrl.offers.in_battle and ctrl.offers.actions.is_empty()
			and ctrl.offers.counts == {"levelup": 1, "insight": 1}, "live battle shows both outstanding counts"):
		return
	var path := [Vector2(19, 8), Vector2(28, 8), Vector2(28, 17), Vector2(19, 17)]
	var corner := 0
	for i in 1800:
		if s.state.combat.status != "active":
			break
		var foot: Dictionary = s.state.nav.pos
		var delta: Vector2 = path[corner] * 64 + Vector2(32, 32) - Vector2(foot.x, foot.y)
		if delta.length() < 10:
			corner = (corner + 1) % path.size()
		if not s.step(delta.normalized()).ok:
			check(false, "live relic step %d" % i)
			return
		if capture and i % 60 == 0:
			await process_frame
	ctrl._present_field(desk)
	if not check(s.state.combat.status == "won" and s.state.rooms.trail == [F.FIRST, F.RELIC]
			and ctrl.offers.counts == {"levelup": 2, "insight": 2}, "real second victory displays two of each kind"):
		return
	var start: Dictionary = s.state
	var old: String = ctrl.offers.upgrades[0].options[0].action
	await _choose(old)
	var next: String = ctrl.offers.upgrades[0].options[0].action
	desk._act(old)
	check(old != next and "失效" in desk.info and ctrl.offers.counts == {"levelup": 1, "insight": 2}
		and s.state.rooms == start.rooms and s.state.journal.serial == start.journal.serial + 1,
		"old level button cannot spend the next level")
	var reader := Session.new(defs, s.save_root)
	check(reader.resume(id).ok and reader.state.actor.snapshot() == s.state.actor.snapshot()
		and reader.state.journal.settlement == s.state.journal.settlement, "newly rolled next group survives cold resume")
	print("BC1 QUEUED ", start.combat.encounter_id, " t=", start.meta.tick, " 2/2->1/2 ", ctrl.upgrade_note)


func _upgrade_guards() -> void:
	var fork := F.sample("fork", defs)
	var bridge := _controlled(fork)
	var group: Dictionary = ctrl.offers.upgrades[1]
	bridge.state.actor.insight.moon = F.Run.DAO.MAX_INSIGHT
	var before := bridge._character(bridge.state).duplicate(true)
	desk._act(group.options[0].action)
	check(bridge.last.code == "unmet" and ctrl.upgrade_note.message == "该流派造诣已满"
		and bridge._character(bridge.state) == before and bridge.saved.is_empty(), "capped insight shows the rule reason")
	desk._act(group.options[0].action)
	check(bridge.sent.size() == 1 and ctrl.offers.counts.insight == 1, "retired refused action isn't retried")
	var skip: String = ctrl.offers.upgrades[1].options.back().action
	await _choose(skip)
	check(bridge.last.ok and bridge.sent.back().args.option_id == fork.journal.settlement.pending_upgrades[1].skip_id
		and ctrl.upgrade_note.message == "已跳过本次参悟" and bridge.state.actor.insight == before.actor.insight
		and ctrl.offers.counts == {"levelup": 1, "insight": 0}, "skip consumes only the displayed insight")
	var stale: String = ctrl.offers.upgrades[0].options[0].action
	var request: Dictionary = ctrl.offers.actions[stale]
	# A different confirmation lands between drawing and receiving the click.
	check(bridge.dispatch("RM", request.op, request.args, "another-upgrade").ok, "advance stat queue before stale click")
	desk._act(stale)
	check(bridge.last.code == "stale" and "失效" in ctrl.upgrade_note.message and ctrl.offers.actions.is_empty()
		and bridge.saved.size() == 2, "stale upgrade refreshes the list without applying twice")
	bridge = _controlled(fork)
	stale = ctrl.offers.upgrades[0].options[0].action
	var mine := F.sample("mine", defs)
	bridge.state = mine.merged({"actor": F.actor_copy(defs, mine.actor)}, true)
	desk._act(stale)
	check(bridge.last.code == "blocked" and "战斗" in desk.info and bridge.saved.is_empty(), "battle wins the input race")
	_key(KEY_L)
	_key(KEY_ENTER)
	check(ctrl.offers.in_battle and ctrl.offers.counts == {"levelup": 1, "insight": 1} and ctrl.offers.actions.is_empty()
		and ctrl.offers.service.is_empty() and bridge.sent.size() == 1 and bridge.state.meta.tick == mine.meta.tick,
		"battle keeps counts without accepting an upgrade or stepping")


func _shop_ui() -> void:
	var id := "c1.r04.a"
	var sample := F.service_room(id, defs)
	var bridge := _controlled(sample)
	var service: Dictionary = ctrl.offers.service
	if not check(not sample.has("save") and sample.rooms.services.is_read_only() and service.get("title") == "商家坊市"
			and service.options.size() == 4 and "元石 30" in service.balance and "凡材 2" in service.balance,
			"X0 1.6 market: four rows and actual balances"):
		return
	var before := bridge._character(bridge.state).duplicate(true)
	var rev: int = bridge.dispatch("RM", "inspect").value.revision
	for i in 8:
		ctrl._present_field(desk)
	check(bridge.queries == [{"args": {"room_id": id}, "command_id": ""}] and bridge.sent.is_empty()
		and bridge.saved.is_empty() and bridge._character(bridge.state) == before,
		"stationary projections use one query, no command, write, tick or mutation")
	var buy: Dictionary = service.options[0]
	check(buy.label == "购入凡材" and buy.cost_desc == "10 元石" and buy.detail == "凡材 ×1" and buy.reason == "",
		"material label, price and exact detail")
	check(service.options[1].action != "" and service.options[1].reason == "" and service.options[2].reason == "元石不足"
		and service.options[1].cost_desc == "22 元石" and service.options[2].action == ""
		and "小光蛊" in service.options[3].label, "locked rows retain their costs, reasons and no action")
	_key(KEY_L)
	check(ctrl.offer_focus == ctrl.offers.upgrades[0].options[0].action, "upgrade keys avoid the market")
	_key(KEY_ESCAPE)
	desk._act(buy.action)
	_key(KEY_ESCAPE)
	check(bridge.sent.is_empty() and ctrl.focus == "field" and ctrl.offer_focus.is_empty(), "pause cancels selection and owns input")
	_key_event(KEY_F, true)
	_key_event(KEY_F, true, true)
	_key_event(KEY_F, true)
	_key_event(KEY_F, false)
	check(ctrl.offer_focus == buy.action and bridge.sent.is_empty(), "held F highlights one service without buying")
	_key(KEY_F)
	check(ctrl.offer_focus == service.options[1].action and bridge.sent.is_empty(), "spirit is available on arrival")
	_key(KEY_F)
	check(ctrl.offer_focus == service.options[3].action and bridge.sent.is_empty(), "F skips locked options")
	_key(KEY_F)
	await _capture("bc1-shop")
	if capture:
		for entry in desk.buttons:
			if entry.action == buy.action:
				_click(entry.rect.get_center() + Vector2(0, 132))
				check(ctrl._aim.is_empty() and not ctrl._held and bridge.sent.is_empty(), "disabled row eats the click")
				break
	bridge.during_write = func(): desk._act(buy.action)
	await _choose(buy.action)
	if not check(bridge.sent.size() == 1 and bridge.saved.size() == 1 and bridge.last.ok,
			"one paid service despite double click and reentrant input while saving"):
		return
	var sent: Dictionary = bridge.sent[0]
	check(sent.op == "service" and sent.args == {"room_id": id, "option_id": "material:mortal",
		"character_id": F.ROLE, "expected_revision": rev} and not sent.command_id.is_empty(),
		"RM.service uses the displayed role, room, opaque ID and inspect revision")
	var s := bridge.state
	check(s.rooms.revision == rev + 1 and s.rooms.services == {id: "material:mortal"} and ctrl.model.room.revision == rev + 1
		and s.journal.serial == before.journal.serial + 1 and s.journal.commands == {sent.command_id: true}
		and s.meta.tick == before.meta.tick and bridge.saved[0] == bridge._character(s), "one memory save with ledger and claim")
	check(ctrl.service_note.message == bridge.last.value.message and ctrl.service_note.net == "元石 −10 · 凡材 +1"
		and s.actor.gold == 20 and s.actor.refinement.materials.mortal == 3 and sample.actor.gold == 30,
		"service receipt matches both actor snapshots: " + str(ctrl.service_note))
	service = ctrl.offers.service
	check(service.options.size() == 3 and "每种限购" in service.status and "元石 20" in service.balance and "凡材 3" in service.balance
		and service.options[0].reason == "元石不足" and service.options.all(func(o): return o.label != buy.label)
		and ctrl.offers.counts == {"levelup": 1, "insight": 1} and ctrl.offer_focus == ""
		and bridge.queries.size() == 2, "claimed panel refreshes balances and keeps pending upgrades")
	await _capture("bc1-shop-receipt")
	_key(KEY_ENTER)
	desk._act(buy.action)
	check(bridge.sent.size() == 1 and is_same(s, bridge.state) and bridge.saved.size() == 1, "old market actions stay retired")
	print("BC1 SERVICE memory ", sent, " rooms=", rev, "->", s.rooms.revision, " ", ctrl.service_note)
	# The service changed the room revision. A pending upgrade is independent.
	desk._act(ctrl.offers.upgrades[0].options[0].action)
	check(bridge.last.ok and bridge.sent.size() == 2 and bridge.sent.back().command_id != sent.command_id
		and not bridge.sent.back().args.has("expected_revision") and bridge.state.rooms == s.rooms
		and ctrl.offers.service.options.size() == 3 and ctrl.upgrade_note.message == "催蛊速度 +5%"
		and ctrl.service_note.net == "元石 −10 · 凡材 +1", "upgrading preserves the paid service and both receipts")


func _other_services() -> void:
	var forge := _controlled(F.service_room("c1.r07.a", defs))
	var service: Dictionary = ctrl.offers.service
	if not check(service.get("title") == "炼蛊石室" and not service.options.is_empty(), "stone chamber offers weapon slots"):
		return
	var first: Dictionary = service.options.front()
	check("温养 1" in first.label and "月光蛊" in first.label and first.detail == "护持蛊虫" and first.cost_desc == "1 凡材",
		"weapon, slot and required material")
	_key(KEY_F)
	_key(KEY_ENTER)
	check(forge.sent.size() == 1 and forge.last.ok and forge.last.value.slot == 0 and forge.state.actor.refinement.materials.mortal == 1
		and forge.state.actor.refinement.nurtured_weapons.slot_0 and ctrl.service_note.net == "凡材 −1",
		"F and Enter nurture just the selected weapon")
	print("BC1 FORGE memory ", forge.sent, " ", ctrl.service_note)
	var sample := F.service_room("c1.r07.c", defs, 17, "stone_forest")
	var bridge := _controlled(sample)
	service = ctrl.offers.service
	if not check(service.get("title") == "奇遇 · 石林秘洞" and service.options.size() == 3
			and service.options[0].label == "追隐石踪" and service.options[0].cost_desc == "耗 30 真元"
			and service.options[0].detail == "凡材×2 · 灵材×1 · 宇道材×1", "stone forest event and actual tradeoff"):
		return
	await _capture("bc1-stone")
	await _choose(service.options[0].action)
	check(bridge.last.ok and bridge.sent.size() == 1 and bridge.sent[0].args.option_id == "event:stone_forest_cave:chase_hidden"
		and bridge.state.actor.cult.zhenyuan == sample.actor.cult.zhenyuan - 30 and ctrl.offers.service.options.is_empty()
		and ctrl.service_note.message == bridge.last.value.message and ctrl.service_note.net == "凡材 +2 · 灵材 +1 · 真元 −30",
		"stone pursuit applies multiple signed changes: " + str(ctrl.service_note))
	print("BC1 STONE memory ", bridge.sent, " ", ctrl.service_note)
	await _capture("bc1-stone-receipt")
	bridge = _controlled(sample)
	var resting = F.actor_copy(defs, sample.actor)
	resting.cult.zhenyuan = resting.cult.zuida_zhenyuan - 5.25
	bridge.state.actor = resting
	ctrl._present_field(desk)
	var rest: Dictionary = ctrl.offers.service.options[1]
	check("5.25" in rest.detail and rest.cost_desc == "无消耗", "actual fractional recovery in preview")
	desk._act(rest.action)
	check(bridge.last.ok and "5.25" in ctrl.service_note.message and ctrl.service_note.net == "元石 +10 · 真元 +5.25"
		and bridge.state.actor.cult.zhenyuan == resting.cult.zuida_zhenyuan, "fractional recovery is neither rounded nor nominal")
	print("BC1 REST memory ", bridge.sent, " ", ctrl.service_note)


func _service_guards() -> void:
	var sample := F.service_room("c1.r04.a", defs)
	var id: String = sample.rooms.trail.back()
	var bridge := _controlled(sample)
	var buy: String = ctrl.offers.service.options[0].action
	# A balance change between the rendered row and the click must be
	# rechecked by X. The next projection disables the row with the same reason.
	bridge.state.actor.gold = 0
	var before := bridge._character(bridge.state).duplicate(true)
	desk._act(buy)
	check(bridge.last.code == "unmet" and ctrl.service_note.message == "元石不足" and bridge._character(bridge.state) == before
		and ctrl.offers.service.options[0].reason == "元石不足" and ctrl.offers.service.options[0].action == ""
		and not ctrl.offers.service.selectable,
		"unmet refreshes the disabled market row with the actual reason")
	await _capture("bc1-unmet")
	_key(KEY_L)
	_key(KEY_F)
	_key(KEY_ENTER)
	desk._act(buy)
	check(bridge.sent.size() == 1 and bridge.saved.is_empty() and ctrl.focus == "field", "no retry of a disabled option")
	bridge = _controlled(sample)
	buy = ctrl.offers.service.options[0].action
	if _walk(bridge, 14, 12):
		check(ctrl.offers.service.is_empty() and bridge.sent.is_empty(), "walk away freely without buying")
		desk._act(buy)
		check(bridge.sent.is_empty() and "失效" in desk.info, "an out-of-room callback cannot spend")
		if _walk(bridge, 12, 12):
			desk._act(buy)
			check(not ctrl.offers.service.options.is_empty() and ctrl.offers.service.options[0].action != buy
				and bridge.sent.is_empty(), "unused service returns with fresh buttons on re-entry")
	# Independent controlled races exercise each real Session reply without
	# fabricating a successful RM result or touching the shared X0 fixtures.
	for code in ["blocked", "already_claimed", "stale", "duplicate", "io_error"]:
		bridge = _controlled(sample)
		buy = ctrl.offers.service.options[0].action
		var request: Dictionary = ctrl.offers.actions[buy]
		var message := ""
		match code:
			"blocked":
				bridge.state.combat = F.sample("mine", defs).combat
				message = "当前无法"
			"already_claimed":
				bridge.state.rooms = sample.rooms.merged({"services": {id: "material:mortal"}}, true)
				message = "已领取"
			"stale", "duplicate":
				var command: String = request.command_id if code == "duplicate" else "other-claim"
				check(bridge.dispatch("RM", "service", request.args, command).ok, "prior controlled claim: " + code)
				message = "已处理" if code == "duplicate" else "失效"
			"io_error":
				bridge.fail_write = true
				message = "重试"
		before = bridge._character(bridge.state).duplicate(true)
		var sent := bridge.sent.size()
		var writes := bridge.saved.size()
		desk._act(buy)
		var reply := bridge.last
		var text: String = ctrl.service_note.get("message", desk.info)
		check((reply.ok and reply.value.get("duplicate", false) if code == "duplicate" else reply.code == code)
			and message in text, "service %s: %s / %s" % [code, reply.code, text])
		print("BC1 GUARD ", code, " ", text)
		desk._act(buy)
		check(bridge.sent.size() == sent + 1 and bridge.saved.size() == writes and bridge._character(bridge.state) == before,
			"one refused/replayed click with no mutation: " + code)
		if code == "io_error":
			bridge.fail_write = false
			var retry: String = ctrl.offers.service.options[0].action
			desk._act(retry)
			check(retry != buy and bridge.sent[0] == bridge.sent[1] and bridge.saved.size() == 1 and bridge.state.actor.gold == 20,
				"only a fresh explicit retry with the original command charges and saves")
		else:
			check(ctrl.offers.service.get("options", []).all(func(o): return o.label != "购入凡材"), "retired market row after " + code)


# B/C 2. Count requests before the command ledger. A8 handles all thresholds
# in Tick; no second dispatch from any input handler should be observable.
class FieldSession extends Session:
	var inputs := []
	var crossings := []

	func dispatch(target: String, op: String, args := {}, command_id := "") -> Dictionary:
		if target + "." + op in ["RM.enter", "RM.retreat", "RM.service", "RM.choose_upgrade", "A8.fast"]:
			inputs.append({"op": op, "args": args.duplicate(), "command": command_id})
		return super.dispatch(target, op, args, command_id)

	func step(move := Vector2.ZERO, aim := {}, dash := false, control := false, skill := false) -> Dictionary:
		var result := super.step(move, aim, dash, control, skill)
		for event in result.events:
			if event.type == "room.enter_requested":
				crossings.append(event.payload.room_id)
		return result


func _screen_input(event: InputEvent, point: Vector2) -> void:
	if capture:
		# Quantize to an actual window pixel, then pass the local event through
		# the viewport's input chain, including Main's consumption of the event.
		var scale := root.get_final_transform()
		event.position = (scale * point).round()
		root.push_input(event.xformed_by(scale.affine_inverse()), true)
	else:
		event.position = point
		desk._input(event)


func _touch(p: Vector2, pressed: bool, finger := 0, double := false, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.pressed = pressed
	event.double_tap = double
	event.canceled = canceled
	_screen_input(event, p)


func _drag(p: Vector2, finger := 0) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	_screen_input(event, p)


func _tap(p: Vector2) -> void:
	_touch(p, true)
	_touch(p, true)
	_touch(p, false)
	_touch(p, true, 0, true)
	_touch(p, false)
	var mouse := InputEventMouseButton.new()
	mouse.device = InputEvent.DEVICE_ID_EMULATION
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	_screen_input(mouse, p)
	mouse.pressed = false
	_screen_input(mouse, p)


func _physical(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _hit_point(action: String) -> Vector2:
	var hits: Array = ctrl.atlas_model.hits if ctrl.focus == "atlas" else desk.buttons
	for hit in hits:
		if hit.action == action and hit.get("enabled", true):
			return hit.rect.get_center()
	check(false, "missing active rectangle: " + action + " in " + ctrl.focus)
	return Vector2.ZERO


func _navigation() -> void:
	var before: Dictionary = ctrl.session.state
	var hero: Dictionary = before.actor.snapshot()
	_button("growth_book")
	if not check(ctrl.focus == "book" and ctrl.book.study_page == "inventory", "open the travel inventory"):
		return
	await _shot("book", "book")
	var inventory = ctrl.book.expedition
	if capture:
		check(not desk.buttons.any(func(h): return h.action == "exp_filter:quest"), "hide empty travel categories")
	_button("exp_filter:resource")
	await _shot("book-gold", "book")
	if capture:
		check(inventory.selected_key == "gold", "the resource tab shows the actual gold balance")
	_button("exp_filter:gu")
	await _shot("book-gu", "book")
	var reserve := "item:" + str(ctrl.book.run.defs.control_gu.lightning.id)
	_button("exp_select:" + reserve)
	await _shot("book-reserve", "book")
	check(inventory.selected_key == reserve and not desk.buttons.any(func(h): return h.action.begins_with("exp_equip:")),
		"the field reader explains swapping without offering the old equipment action")
	for i in [2, 3]:
		_button("exp_tab:%d" % i)
		var page: String = ctrl.book.expedition.PAGE_IDS[i]
		check(ctrl.book.study_page == page, "travel tab " + page)
		await _shot("book-" + page, "book")
	check(inventory.killer.mode == "codex", "travel opens the recipe list")
	_button("exp_tab:0")
	check(ctrl.focus == "book" and ctrl.book.study_page == "stats", "travel book switches tabs")
	await _shot("book-stats", "book")
	_button("study_close")
	check(ctrl.focus == "field", "close the travel book")
	_key(KEY_K)
	check(ctrl.focus == "book" and ctrl.book.expedition.killer.mode == "codex", "K opens the same recipe list")
	_key(KEY_ESCAPE)
	check(ctrl.focus == "field", "one Escape returns from the recipe list")
	await _shot("field")
	_button("growth_atlas")
	check(ctrl.focus == "atlas", "open the map from the navigation bar")
	await _shot("map", "atlas")
	_click(_hit_point("zoom_in"))
	check(ctrl.atlas_model.zoom == 2, "map zoom button")
	_click(_hit_point("home"))
	check(ctrl.atlas_model.zoom == 1, "map recenters")
	_click(_hit_point("site:D3"))
	await _shot("map-camp", "atlas")
	check(ctrl.atlas_model.selection.get("site") == "D3" and ctrl.atlas_model.focus_action == "",
		"camp button only previews the destination")
	_click(_hit_point("close"))
	check(ctrl.focus == "field", "close map to field")
	if capture:
		var touch = desk.touch_controls
		var mode: String = touch.mode
		touch.set_mode("on")
		await _shot("touch")
		var dash := _hit_point("growth_dash")
		_touch(dash, true)
		check(ctrl._dash and "growth_dash" in touch.button_touches.values(), "held action button")
		await _shot("held-dash")
		_touch(dash, false)
		check(touch.button_touches.is_empty(), "button released")
		_tap(_hit_point("growth_book"))
		await _shot("touch-book", "book")
		var tab := _hit_point("exp_tab:0")
		_touch(tab, true)
		await _shot("held-tab", "book")
		_drag(tab + Vector2(0, 30))
		_touch(tab, false)
		check(ctrl.book.study_page == "inventory" and not ctrl._dash, "drag cancels tab and no old dash is pending")
		_tap(_hit_point("exp_close"))
		await _shot("touch-return")
		_tap(_hit_point("growth_atlas"))
		await _shot("touch-map", "atlas")
		check(ctrl.atlas_model.touch and not ctrl.atlas_model.hits.any(func(h): return h.has("key")),
			"touch map hides keyboard hints")
		_tap(_hit_point("zoom_out"))
		await _shot("touch-section", "atlas")
		_tap(_hit_point("band:3"))
		check(not ctrl.atlas_model.section and ctrl.atlas_model.band == 3, "touch map section to plan")
		_tap(_hit_point("close"))
		await _shot("touch-controls")
		_tap(_hit_point("growth_target"))
		await _shot("touch-target")
		_tap(_hit_point("growth_back"))
		check(ctrl.focus == "field" and not ctrl._targeting, "touch cancel keeps field focus")
		touch.set_mode(mode)
		await _shot("mouse-return")
	check(is_same(before, ctrl.session.state) and hero == before.actor.snapshot(), "navigation keeps the live journey untouched")


func _shot(label: String, wanted := "field") -> void:
	if not capture:
		return
	desk.queue_redraw()
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var size := Vector2i(960, 600) if small_window else Vector2i(VP)
	check(ctrl.focus == wanted and image != null and image.get_size() == size and
		image.save_png(folder + "bc2-" + label + ".png") == OK, "BC2 screen " + label)
	var bounds := Rect2(Vector2.ZERO, desk.vp_size())
	var visible := []
	for hit in desk.buttons:
		if hit.get("enabled", true):
			if not bounds.encloses(hit.rect) or visible.any(func(other): return hit.rect.intersects(other)):
				check(false, "overlapping/outside " + label + " " + hit.action + " " + str(hit.rect))
			visible.append(hit.rect)
	check(wanted == "atlas" or not visible.is_empty(), "active buttons in " + label)
	if wanted == "field" and desk.touch_controls.is_active():
		var center: Vector2 = ctrl.Panels.stick_center(desk)
		var radius: float = desk.touch_controls.JOYSTICK_RADIUS
		var ring := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2)
		check(bounds.encloses(ring) and not desk.buttons.any(func(hit): return hit.rect.intersects(ring)),
			"resting movement stick clear of panels and buttons " + label)


# Copy the three actual A5 files before the next autosave replaces them.
# A new Session must be able to use the evidence independently of the live slot.
func _preserve(game: FieldSession, label: String) -> bool:
	var id: String = game.state.meta.character_id
	var out := folder + "bc2-saves/%d-%s/" % [game.state.meta.seed, label]
	var dir := ProjectSettings.globalize_path(out)
	if not check(DirAccess.make_dir_recursive_absolute(dir + "characters") == OK, "save folder " + label):
		return false
	for file in ["account.v1", "index.v1", "characters/" + id + ".v1"]:
		var src := ProjectSettings.globalize_path(game.save_root + file)
		if DirAccess.copy_absolute(src, dir + file) != OK:
			return check(false, "preserve " + src)
	var reader := Session.new(defs, out)
	var reply := reader.resume(id)
	print("BC2 SAVE ", label, " seed=", game.state.meta.seed, " disk=", game.revision,
		" status=", game.state.combat.status, " resume=", reply.code)
	return check(reply.ok and reader.revision == game.revision
		and reader._character(reader.state) == game._character(game.state), "independent A5 copy " + label)


func _start_field(seed_value: int) -> FieldSession:
	ctrl.save_root = folder + "chapter-%d/" % seed_value
	ctrl.open(desk)
	var game := FieldSession.new(defs, ctrl.save_root)
	ctrl.session = game
	ctrl.seed_value = seed_value
	ctrl.template = F.TEMPLATE.duplicate()
	if seed_value == 17:
		ctrl.template.start_arena_id = "stone_forest"
		ctrl.template.char_id = "character_ri_bai_ning_bing"
	_key(KEY_ENTER)
	if not check(ctrl.focus == "field" and game.state.meta.seed == seed_value
			and game.state.actor.difficulty_id == "standard", "create chapter " + desk.info):
		return null
	return game


func _move_key(dir: Vector2) -> Key:
	return KEY_A if dir.x < 0 else KEY_D if dir.x > 0 else KEY_W if dir.y < 0 else KEY_S


func _motion(dir: Vector2, touch: bool, walk_in := false) -> void:
	var start := Vector2(460, 612)
	var code := _move_key(dir)
	var revision: int = ctrl.session.state.rooms.revision
	if touch:
		_touch(start, true, 2)
		_drag(start + dir * 84, 2)
		check(desk.touch_controls.move_vec.is_equal_approx(dir), "ScreenDrag vector " + str(dir))
	else:
		_physical(code, true)
	for i in (20 if walk_in else 1):
		ctrl.step(desk)
		if ctrl.session.state.rooms.revision != revision or ctrl.focus != "field":
			break
	if touch:
		check(desk.touch_controls.move_touch_id == 2 and desk.touch_controls.move_vec.is_equal_approx(dir),
			"touch movement persists until the player lifts the finger")
		_touch(start + dir * 84, false, 2)
		check(desk.touch_controls.move_vec.is_zero_approx() and ctrl._aim.is_empty()
			and not ctrl._held and ctrl._field_taps.is_empty(), "release does not also interact")
	else:
		_physical(code, false)
		check(not Input.is_key_pressed(code), "release physical %s" % OS.get_keycode_string(code))


func _area_view(game: FieldSession, room: Dictionary) -> void:
	var s := game.state
	var m: Dictionary = ctrl.model
	var key := Frame.Grid.cell_key(room.gate)
	var area: Array = m.areas.filter(func(a): return a.room_id == room.id)
	check(m.cells[key].door.is_empty() and m.cells[key].symbol == "." and m.room.interactable_gate_id == ""
		and not m.markers.any(func(marker): return marker.cell.key == key), "ordinary ground at " + key)
	check(area.size() == 1 and area[0].focused and area[0].mode == "candidate" and area[0].anchor.is_finite()
		and area[0].cells.size() > 1 and area[0].cells.keys().all(func(k):
			return Frame.Gates.contains(room, m.cells[k].coord)), "exact visible area " + room.id)
	var before := game.inputs.size()
	_key(KEY_F)
	_click(ctrl.field.world_to_screen(Frame.Grid.center(s.world, room.gate)))
	check(game.inputs.size() == before and game.state.rooms == s.rooms and not m.room.detail.has_lock
		and m.room.detail.gate_id == "" and "自动入场" in m.room.detail.action, "no gate action on open ground")
	var view: Dictionary = game.dispatch("RM", "inspect", {"preview_gate_id": room.gate_id}).value.duplicate(true)
	for choice in view.choices:
		if not choice.get("has_lock", true):
			choice.gate_id = ""
	var copy := s.duplicate()
	copy.world = s.world.duplicate()
	copy.world.rooms = s.world.rooms.duplicate()
	var bare := room.duplicate()
	bare.gate_id = ""
	bare.erase("gate")
	copy.world.rooms[room.id] = bare
	var frame := Frame.build(copy, VP, "field", [], view, room.id)
	check(frame.room.focused_room_id == room.id and frame.room.focused_gate_id == ""
		and not frame.terrain_view.gates.has(key) and frame.room.interactable_gate_id == ""
		and frame.areas.any(func(a): return a.room_id == room.id and a.focused), "empty gate ID and absent gate")


func _pass_through(game: FieldSession, room: Dictionary, label: String) -> bool:
	var old := game.state
	var sent := game.inputs.size()
	var disk := game.revision
	var path := game.dispatch("A2", "path", {"from": old.nav.pos, "to": Frame.Grid.center(old.world, room.outside),
		"radius": Session.BODY_RADIUS})
	if not check(path.ok and not room.has_lock, "route to " + label + " " + room.id):
		return false
	var cells: Array = path.value.cells
	var back := cells.duplicate()
	back.reverse()
	var expected: String = {"future": "尚未轮到", "unchosen": "未选", "cleared": "已清", "active": "交战中"}[label]
	var visit := cells.size() + 1
	var steps := cells + [room.gate, room.inside, room.gate] + back
	for i in steps.size():
		var pos := Frame.Grid.center(old.world, steps[i])
		var reply := game.dispatch("A8", "move", {"to": pos, "radius": Session.BODY_RADIUS})
		if not reply.ok or game.state.nav.pos != pos or reply.value.has("auto_enter_room_id") \
				or reply.events.any(func(e): return e.type == "room.enter_requested"):
			return check(false, "unexpected trigger " + label + " " + room.id + " " + str(steps[i]) + " " + reply.code)
		if i == visit:
			ctrl._present_field(desk)
			var m: Dictionary = ctrl.model
			var area: Array = m.areas.filter(func(a): return a.room_id == room.id)
			check(area.size() == 1 and expected in area[0].label and not area[0].focused
				and m.cells[Frame.Grid.cell_key(room.gate)].door.is_empty() and m.room.interactable_gate_id == ""
				and not m.room.choices.any(func(c): return c.room_id == room.id), "passable " + label + " " + room.id)
			await _shot("visit-" + label)
			_key(KEY_F)
	ctrl._present_field(desk)
	print("BC2 VISIT ", label, " ", room.id, " steps=", steps.size(), " disk=", disk, "->", game.revision,
		" requests=", game.inputs.size() - sent, " label=", expected)
	return check(game.state.rooms == old.rooms and game.state.combat == old.combat and game.inputs.size() == sent
		and game.revision == disk and game.state.actor.gold == old.actor.gold
		and game.state.journal.get("settlement") == old.journal.get("settlement"), "no repeat on " + label)


func _cancel_gate(game: FieldSession, point: Vector2) -> void:
	var old := game.state
	var sent := game.inputs.size()
	_touch(point, true)
	check(ctrl._marker_taps.has(0) and not desk.touch_controls.aim_held
		and desk.touch_controls.move_touch_id == -1, "holding door owns no joystick or aim")
	_touch(point, false, 0, false, true)
	_touch(point, false)
	_touch(point, true)
	_drag(point + Vector2(54, 0))
	_touch(point, false)
	_touch(point, true)
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	_touch(point, false)
	check(ctrl.focus == "field" and ctrl._marker_taps.is_empty() and ctrl._field_taps.is_empty()
		and game.inputs.size() == sent and is_same(old, game.state) and ctrl._aim.is_empty(),
		"cancel, drag back and release across menus never confirm")


# Follow RM's turns one cell at a time, then walk across every threshold
# using the physical keyboard or a finger held on the movement stick.
func _approach(game: FieldSession, room: Dictionary, touch: bool) -> bool:
	var old := game.state
	var progress: Dictionary = old.rooms
	var attempt: int = progress.attempts.get(room.id, 0) + 1
	var disk := game.revision
	var sent := game.inputs.size()
	var crossed := game.crossings.size()
	var label := "%d-%s-%d" % [old.meta.seed, room.id, attempt]
	var key: String = room.gate_id if room.has_lock else room.id
	ctrl._present_field(desk)
	if ctrl.model.room.choices.size() == 3 and attempt == 1:
		_key(KEY_3)
		check(ctrl.model.room.focused_room_id == old.world.groups[room.depth][2]
			and is_same(game.state, old), "third preview only " + label)
		await _shot(label + "-third")
	if capture and ctrl.model.room.choices.size() > 1:
		desk.queue_redraw()
		await RenderingServer.frame_post_draw
		var point := _hit_point("growth_preview:" + key)
		if touch:
			_tap(point)
		else:
			_click(point)
	else:
		_key(KEY_1 if progress.picked != "" else KEY_1 + room.slot)
	var choice: Dictionary = ctrl.model.room.detail
	if not check(choice.get("room_id") == room.id and choice.arena == defs.arenas_by_id[room.arena_id].name
			and choice.has_lock == room.has_lock and not choice.risk.is_empty() and choice.reward == F.Rewards.SOURCES[room.room_type]
			and is_same(game.state, old), "read-only preview " + label):
		return false
	for i in 320:
		var s := game.state
		var here: Dictionary = game.dispatch("A1", "locate", {"pos": s.nav.pos}).value.cell
		var sign := game.dispatch("RM", "inspect", {"preview_gate_id": room.gate_id})
		if not sign.ok or s.rooms != progress or game.revision != disk:
			return check(false, "unexpected entry " + label + " at " + str(here))
		if room.has_lock and sign.value.interactable_gate_id == key:
			ctrl._present_field(desk)
			var point: Vector2 = ctrl.field.world_to_screen(Frame.Grid.center(s.world, room.gate))
			if room.depth == 1 and attempt == 1:
				_cancel_gate(game, point)
			if room.depth in [1, 5, 10]:
				await _shot(label + "-door")
			var held: bool = room.depth == 1 and attempt == 1
			if held:
				_touch(point, true)
			var inward := Vector2(room.gate.x - room.outside.x, room.gate.y - room.outside.y)
			_motion(inward, touch, true)
			if held:
				_touch(point, false)
				check(ctrl._marker_taps.is_empty() and not desk.touch_controls.aim_held,
					"finger bound to old gate cannot target the new fight")
			break
		var turn: Dictionary = sign.value.waypoint
		if turn.is_empty():
			return check(false, label + " missing turn: " + str(sign.value))
		if turn == here:
			var exit_result := game.dispatch("A8", "cross", {"exit_id": sign.value.exit_id})
			if not exit_result.ok:
				return check(false, "crossing " + label + " " + exit_result.code)
			continue
		var dir := Vector2(signi(turn.x - here.x), signi(turn.y - here.y))
		var next := {"layout": here.layout, "x": here.x + int(dir.x), "y": here.y + int(dir.y)}
		var pos := Frame.Grid.center(s.world, next)
		var edge: bool = not room.has_lock and Frame.Gates.contains(room, next)
		if edge:
			var offset: float = s.world.layouts[here.layout].cell_size * 0.5 + 1
			pos.x -= dir.x * offset
			pos.y -= dir.y * offset
		var moved := game.dispatch("A8", "move", {"to": pos, "radius": Session.BODY_RADIUS})
		if not moved.ok or game.state.nav.pos != pos or game.state.rooms != progress:
			return check(false, label + " move to " + str(next) + " " + moved.code)
		if edge:
			ctrl._present_field(desk)
			_area_view(game, room)
			await _shot(label + "-bank")
			_motion(dir, touch)
			break
	var now := game.state
	print("BC2 ENTRY ", label, " ", room.room_type, " ", room.arena_id, " lock=", room.has_lock,
		" touch=", touch, " RM.enter=", game.inputs.size() - sent, " automatic=", game.crossings.size() - crossed,
		" disk=", disk, "->", game.revision, " at=", now.nav.pos, " notice=", desk.info)
	return check(game.inputs.size() == sent and game.crossings.size() == crossed + 1
		and game.revision == disk + 1 and now.rooms.attempts.get(room.id) == attempt and ctrl.focus == "field"
		and now.journal.commands.size() == old.journal.commands.size() + 1 and ctrl._aim.is_empty()
		and game.crossings.back() == room.id and "已走入" in desk.info,
		"one bound entry " + label)


# Controlled A4 hazards shorten the deeper encounters. The real wave clock,
# settlement, retry, checkpoint, attempt ledger and saves stay in Session.
func _impact(game: FieldSession, targets: Array, lethal := false) -> bool:
	var old := game.state
	var tx := game._begin(old, "ui-impact:%d" % old.journal.serial)
	if lethal:
		tx.next.journal.hp = 0.0
	else:
		var hit := game._apply(tx, "A4", "hit", {"kind": "lightning", "entity_ids": targets})
		if not hit.ok:
			return check(false, "controlled A4 impact " + hit.code)
	var result := game._commit(tx, {})
	if not result.ok:
		return check(false, "commit impact " + result.code)
	ctrl._effects(desk, result, old.water)
	return true


func _settle(game: FieldSession, room: Dictionary) -> bool:
	var disk := game.revision
	for i in 1200:
		var c: Dictionary = game.state.combat
		if c.status != "active":
			break
		if c.entities.is_empty():
			var step := game.step()
			if not step.ok:
				return check(false, "reinforcement " + room.id + " " + step.code)
		elif not _impact(game, c.entities.map(func(enemy): return enemy.id)):
			return false
	ctrl._present_field(desk)
	var s := game.state
	var safe: bool = room.room_type in Frame.Dungeon.SAFE_POOL
	var bill: Dictionary = s.journal.get("settlement", {})
	var result: Dictionary = ctrl.model.result
	if not check(s.rooms.trail.size() == room.depth and s.rooms.trail.back() == room.id and
			game.revision == disk + int(not safe) and bill.get("room_id") == room.id and bill.safe == safe
			and ctrl.model.battle.is_empty() and (result.is_empty() if safe else
				(result.get("room_id") == room.id and result.attempt == s.rooms.attempts[room.id] and result.outcome == "won")),
			"current receipt only " + room.id):
		return false
	if safe:
		await _shot("%d-%s-service" % [s.meta.seed, room.id])
		return check(ctrl.model.room.service_id == room.id and bill.xp == 0 and bill.net_gold == 0
			and s.actor.gold == bill.gold_before, "facility without combat receipt " + room.id)
	var text := "\n".join(result.lines)
	check(("战中拾取 %d" % bill.picked_gold) in text and "补收" not in text and "补贴" not in text
		and ("喂养 −%d" % bill.upkeep) in text and ("灵材 +%d" % bill.net_spirit) in text
		and ("元石净变 %+d" % bill.net_gold) in text and ("凡材 %+d" % bill.net_mortal) in text
		and ("击杀经验 +%d" % bill.xp) in text and "治疗" not in text
		and s.actor.gold == bill.gold_before + bill.net_gold, "all actual amounts " + room.id)
	print("BC2 BILL ", bill.encounter_id, " ", result.outcome, " ", result.lines)
	if room.depth in [2, 4, 6, 7, 9, 10]:
		await _shot("%d-%s-result" % [s.meta.seed, room.id])
	return true


func _atlas_guard(game: FieldSession) -> void:
	var s := game.state
	var view := Frame.build(s, VP, "atlas")
	var terrain: Dictionary = view.terrain_view
	var known := true
	for layout in terrain.layouts.values():
		for y in layout.rows.size():
			for x in layout.rows[y].length():
				if layout.rows[y][x] != " " and s.nav.seen.get("%s:%d:%d" % [layout.id, x, y]) != true:
					known = false
	for items in [terrain.edits, terrain.bridges, terrain.get("notes", {}), view.water_view.cells]:
		for key in items:
			known = known and s.nav.seen.get(key) == true
	check(known and view.actors.is_empty() and not view.has("room") and not view.has("battle")
		and not view.has("areas") and not view.has("result") and not terrain.has("gates")
		and not str(view).contains("spawn_cells") and not str(view).contains("c1.r10."),
		"atlas: every surviving tile and overlay surveyed; no chapter data")
	check(view.camps.all(func(site): return s.nav.seen.get(Frame.Grid.cell_key(s.world.sites[site].cell)) == true),
		"only visited v2 camps listed")
	var copy := s.duplicate()
	copy.nav = s.nav.duplicate()
	copy.nav.seen = s.nav.seen.merged({FIRST_KEY: true, RELIC_KEY: false}, true)
	var clipped := Frame.build(copy, VP, "atlas")
	var notes: Dictionary = clipped.terrain_view.get("notes", {})
	check(notes.has(FIRST_KEY) and not notes.has(RELIC_KEY) and clipped.terrain_view.layouts.surface3.rows[12][17] == " "
		and not str(notes).contains("c1.r") and is_same(s, game.state), "positive seen keys only; no door ID")


func _retreat_input(game: FieldSession) -> bool:
	var old := game.state
	var sent := game.inputs.size()
	game.map_enabled = false
	_key(KEY_TAB)
	check(ctrl.focus == "field", "disabled atlas leaves field live")
	_key(KEY_ESCAPE)
	_key(KEY_T)
	await _shot("retreat-review", "retreat")
	_key(KEY_F)
	_key(KEY_ESCAPE)
	if not check(ctrl.focus == "pause" and game.inputs.size() == sent and is_same(game.state, old),
			"cancel retreat preserves exact battle"):
		return false
	await _shot("pause-without-map", "pause")
	_button("growth_retreat")
	await _shot("retreat-confirm", "retreat")
	if capture:
		_tap(_hit_point("growth_confirm_retreat"))
	else:
		_key(KEY_ENTER)
	game.map_enabled = true
	var s := game.state
	if not check(ctrl.focus == "field" and game.inputs.size() == sent + 1 and game.inputs.back().op == "retreat"
			and game.inputs.back().args.confirmed and game.inputs.back().args.encounter_id == old.combat.encounter_id
			and game.inputs.back().args.expected_revision == old.rooms.revision and not game.inputs.back().command.is_empty()
			and s.rooms.picked == old.rooms.picked and s.rooms.trail == old.rooms.trail and ctrl.model.room.retry
			and ctrl.model.result.outcome == "retreat" and s.nav.site == old.nav.last_camp
			and s.actor.gold == old.actor.gold and s.journal.get("settlement") == old.journal.get("settlement"),
			"single confirmed RM retreat without map " + desk.info):
		return false
	print("BC2 RETREAT ", old.combat.encounter_id, " -> ", s.nav.site, " ", ctrl.model.result.lines)
	await _shot("retreat-retry")
	return _preserve(game, "retreat")


func _fast_input(game: FieldSession, fighting: bool) -> bool:
	var old := game.state
	var sent := game.inputs.size()
	_key(KEY_TAB)
	if not check(ctrl.focus == "atlas" and "D3" in ctrl.atlas_model.camps, "D3 in walked camps"):
		return false
	_atlas_guard(game)
	await _shot("atlas-%s" % fighting, "atlas")
	_tap(_hit_point("site:D3"))
	_click(_hit_point("preview_fast"))
	if not check(ctrl.atlas_model.preview.get("ready", false)
			and ctrl.atlas_model.preview.requires_confirmation == fighting and is_same(old, game.state),
			"actual preview_fast, no commit " + desk.info):
		return false
	await _shot("fast-review-%s" % fighting, "atlas")
	var point := _hit_point("confirm")
	_touch(point, true)
	_touch(point, false, 0, false, true)
	check(is_same(game.state, old) and ctrl.focus == "atlas" and game.inputs.size() == sent,
		"canceled travel confirmation")
	_touch(point, true)
	_drag(point + Vector2(48, 0))
	_touch(point, false)
	_key(KEY_ESCAPE)
	check(ctrl.focus == "atlas" and ctrl.atlas_model.preview.is_empty() and game.inputs.size() == sent
		and is_same(old, game.state), "drag back over confirm and cancel cost nothing")
	_key_event(KEY_ENTER, true)
	_key_event(KEY_ENTER, true)
	_key_event(KEY_ENTER, true, true)
	_key_event(KEY_ENTER, false)
	check(ctrl.focus == "atlas" and not ctrl.atlas_model.preview.is_empty()
		and is_same(old, game.state), "held Enter cannot confirm the preview")
	_tap(_hit_point("confirm"))
	var s := game.state
	print("BC2 FAST fighting=", fighting, " target=", s.nav.site, " status=", s.combat.status, " ", desk.info)
	return check(ctrl.focus == "field" and s.nav.pos == s.world.sites.D3.pos and game.inputs.size() == sent + 1
		and game.inputs.back().op == "fast" and game.inputs.back().args.confirmed == fighting
		and s.rooms.picked == old.rooms.picked and s.rooms.trail == old.rooms.trail and s.actor.gold == old.actor.gold
		and (ctrl.model.room.retry and s.combat.status == "retreat" if fighting else s.rooms == old.rooms)
		and ctrl._aim.is_empty() and not ctrl._held, "one A8.fast, no menu fall-through")


func _lethal(game: FieldSession, rewind: bool) -> bool:
	var old := game.state
	var used: int = old.actor.cicada_uses
	var before: float = old.actor.cult.zhenyuan
	var cap: float = old.actor.cult.zuida_zhenyuan
	if not _impact(game, [], true):
		return false
	ctrl._present_field(desk)
	var s := game.state
	print("BC2 LETHAL ", old.combat.encounter_id, " uses=", used, "->", s.actor.cicada_uses,
		" essence=", before, "->", s.actor.cult.zhenyuan, " status=", s.combat.status, " ", desk.info)
	if rewind:
		var notice: String = desk.info
		await _shot("cicada-rewound")
		_key(KEY_F5)
		if not _preserve(game, "rewound"):
			return false
		return check(s.combat.rewound and s.rooms == old.rooms and s.combat.status == "active"
			and s.actor.cicada_uses == used + 1 and s.actor.cult.zuida_zhenyuan == cap
			and is_equal_approx(s.actor.cult.zhenyuan, maxf(0, before - 0.2 * cap))
			and s.combat.entities == old.combat.checkpoint.opening.entities and ctrl.model.result.is_empty()
			and "本战已回溯" in ctrl.model.battle.cicada and "余 1 次" in ctrl.model.battle.cicada
			and not ctrl.model.battle.ready and "当前真元" in notice, "one rewind without retry")
	await _shot("defeat-%d" % s.meta.seed)
	if not _preserve(game, "defeat"):
		return false
	return check(s.combat.status == "defeat" and s.actor.cicada_uses == used and ctrl.model.room.retry
		and s.rooms.picked == old.rooms.picked and s.rooms.trail == old.rooms.trail
		and s.journal.hp == ceilf(s.actor.compute_stats().max_hp * 0.5) and s.nav.pos == s.world.sites[s.nav.last_camp].pos
		and ctrl.model.room.choices.size() == 1 and ctrl.model.room.focused_room_id == old.rooms.picked
		and ctrl.model.result.outcome == "defeat" and "经验与已拾物" in ctrl.model.result.lines[0]
		and s.journal.get("settlement") == old.journal.get("settlement") and s.actor.gold == old.actor.gold,
		"defeat retains choice without payment")


func _boss_view(game: FieldSession) -> bool:
	var c: Dictionary = game.state.combat
	var boss: Dictionary = c.entities.back()
	if not check(c.boss and boss.is_boss and ctrl.model.battle.boss.hp == boss.hp
			and ctrl.model.battle.boss.max_hp == 680 and ctrl.model.battle.left == 1
			and ctrl.model.room.completed == 9, "standard opening 4 escorts + boss + 1 pending"):
		return false
	var id: String = boss.id
	var tx := game._begin(game.state, "ui-half")
	var s: Dictionary = tx.next
	s.actor = F.actor_copy(defs, s.actor.snapshot())
	var sim := Session.Combat.Adapter.restore(s.actor, s.combat, s.nav.pos)
	if not check(sim != null, "restore live boss"):
		return false
	var view := game._view(s, true)
	var adapter := Session.Combat.Adapter.new()
	adapter.begin(sim, view, game.ports.services(view))
	adapter.move_player = Session.Tick._move.bind(game, tx)
	sim.hold_gu_fire = true
	sim.step(Session.Tick.DT, Vector2.ZERO, false, Vector2.ZERO)
	var target: Dictionary = sim.enemies.back()
	sim._damage_enemy(target, target.max_hp * 0.5, false, false, "moon", 0.0, 0.0, target.pos)
	var step := Session.Tick._finish_frame(game, tx, sim, adapter)
	tx.battle_dt = Session.Tick.DT
	if not check(step.ok and game._commit(tx, step.value).ok, "controlled native boss half"):
		return false
	ctrl._present_field(desk)
	var half: Dictionary = ctrl.model.battle.boss
	_key(KEY_F5)
	var reader := Session.new(defs, game.save_root)
	if not check(half.hp == 340 and half.max_hp == 680 and not half.defeated
			and reader.resume(game.state.meta.character_id).ok and reader.state.combat == game.state.combat,
			"half health and queue survive a new Session"):
		return false
	if not _preserve(game, "boss-half"):
		return false
	await _shot("boss-half")
	for i in 100:
		if game.state.combat.spawn.boss_defeated:
			break
		if not _impact(game, [id]):
			return false
	ctrl._present_field(desk)
	await _shot("boss-escorts")
	print("BC2 BOSS ", c.encounter_id, " half=", half, " down=", ctrl.model.battle)
	return check(ctrl.model.battle.boss.defeated and ctrl.model.battle.boss.hp == 0
		and ctrl.model.battle.left == 1 and ctrl.model.battle.alive == 4 and ctrl.model.result.is_empty()
		and not ctrl.model.room.chapter_complete and ctrl.model.room.completed == 9, "boss down, escorts block clear")


func _boss_last(game: FieldSession) -> bool:
	var boss: Dictionary = ctrl.model.battle.boss
	if not check(boss.get("name") == defs.arenas_by_id.stone_forest.boss and boss.hp == game.state.combat.entities.back().hp
			and ctrl.model.room.completed == 9 and ctrl.model.result.is_empty(), "stone boss blocks clear"):
		return false
	await _shot("stone-boss")
	for i in 300:
		var c: Dictionary = game.state.combat
		var escorts: Array = c.entities.filter(func(e): return not e.is_boss)
		if not escorts.is_empty():
			if not _impact(game, escorts.map(func(e): return e.id)):
				return false
		elif c.spawn.left == 0:
			break
		elif not game.step().ok:
			return check(false, "stone reinforcement with boss alive")
	ctrl._present_field(desk)
	var m: Dictionary = ctrl.model
	print("BC2 LAST ", game.state.combat.encounter_id, " ", m.battle)
	if not check(m.battle.get("alive") == 1 and m.battle.left == 0 and m.battle.boss.hp > 0 and m.result.is_empty()
			and m.room.completed == 9 and not m.room.chapter_complete, "only boss remains at 9/10"):
		return false
	await _shot("boss-alone")
	_key(KEY_F5)
	return _preserve(game, "boss-alone")


func _warnings(game: FieldSession) -> void:
	# Project controlled hostile and friendly records; never persist the overlay.
	var old := game.state
	var sample := old.duplicate()
	sample.combat = old.combat.duplicate()
	sample.combat.projectiles = [
		{"id": "warning", "hostile": true, "pos": F.center(F.cell(10, 12)), "vel": Vector2(640, 0), "left": 1.0},
		{"id": "short", "hostile": true, "pos": F.center(F.cell(11, 11)), "vel": Vector2(0, 320), "left": 0.1},
		{"id": "friendly", "hostile": false, "pos": F.center(F.cell(12, 11)), "vel": Vector2.DOWN, "left": 1.0}]
	game.state = sample
	ctrl._present_field(desk)
	var shots := {}
	for actor in ctrl.model.actors:
		if actor.kind == "projectile":
			shots[actor.id] = actor
	if check(shots.has_all(["warning", "short", "friendly"]), "project all three shots"):
		var hit: Dictionary = ctrl.field.screen_to_world(shots.warning.target, 3)
		var end: Dictionary = ctrl.field.screen_to_world(shots.short.target, 3)
		check(hit.x > 10.5 * 64 and hit.x <= 13 * 64 + 0.01 and is_equal_approx(end.y, 12.0 * 64)
			and not shots.friendly.target.is_finite(), "wall, lifetime, hostile-only projection")
		await _shot("danger")
		print("BC2 DANGER clipped=", hit, " short=", end)
	game.state = old
	ctrl._present_field(desk)


func _claim(game: FieldSession, op: String) -> void:
	var actions: Dictionary = ctrl.offers.actions
	var ids := actions.keys().filter(func(id): return actions[id].op == op)
	if not check(not ids.is_empty(), "live enabled " + op):
		return
	var sent := game.inputs.size()
	var disk := game.revision
	if capture:
		desk.queue_redraw()
		await RenderingServer.frame_post_draw
		var point := _hit_point(ids[0])
		var old := game.state
		_touch(point, true)
		_touch(point, false, 0, false, true)
		_touch(point, true)
		_drag(point + Vector2(0, 60))
		_touch(point, false)
		check(game.inputs.size() == sent and is_same(old, game.state), "canceled or dragged " + op)
		_tap(point)
	else:
		_key(KEY_F if op == "service" else KEY_L)
		_key(KEY_ENTER)
	check(game.inputs.size() == sent + 1 and game.inputs.back().op == op and game.revision == disk + 1
		and ctrl._aim.is_empty() and not ctrl._held, "panel action once " + op)
	print("BC2 CLAIM ", game.inputs.back(), " disk=", disk, "->", game.revision,
		" receipt=", ctrl.service_note if op == "service" else ctrl.upgrade_note)
	await _shot(op + "-receipt")
	_preserve(game, op)


func _chapter(seed_value: int) -> bool:
	var game := _start_field(seed_value)
	if game == null:
		return false
	var qing := seed_value == 0
	var world: Dictionary = game.state.world
	if qing:
		if capture:
			var scale := root.get_final_transform()
			check(desk.vp_size() == VP and (scale * VP).is_equal_approx(Vector2(root.size)), "window stretch")
			print("BC2 INPUT physical=", root.size, " logical=", desk.vp_size(), " scale=", scale.get_scale(),
				" touch=InputEventScreenTouch drag=InputEventScreenDrag")
		_key(KEY_TAB)
		_tap(_hit_point("site:D3"))
		_key(KEY_ENTER)
		check(ctrl.atlas_model.preview.get("ready") == false and not ctrl.atlas_model.preview.get("reason", "").is_empty()
			and game.inputs.is_empty(), "at-camp travel preview refused with a reason")
		await _shot("fast-unavailable", "atlas")
		_key(KEY_ESCAPE)
		_key(KEY_TAB)
		_key(KEY_F)
		if not await _pass_through(game, world.rooms["c1.r04.a"], "future"):
			return false
		_key(KEY_F)
		if not check(game.state.nav.site == "D3", "back from future bank"):
			return false
	var start: Dictionary = game.state.nav.pos
	_motion(Vector2.RIGHT, false)
	var first_x: float = game.state.nav.pos.x
	_motion(Vector2.RIGHT, true)
	check(first_x > start.x and game.state.nav.pos.x > first_x and game.state.meta.tick == 2,
		"WASD and drag advance one tick each")
	_touch(Vector2(646, 406), true)
	_key(KEY_TAB)
	_touch(Vector2(646, 406), false)
	_key(KEY_F)
	_tap(_hit_point("close"))
	check(ctrl.focus == "field" and game.inputs.is_empty() and ctrl._aim.is_empty()
		and not desk.touch_controls.aim_held and game.state.nav.site == "D3", "atlas absorbs release and F")
	for depth in range(1, 11):
		var slot := 1 if not qing and depth == 4 else 0
		var room: Dictionary = world.rooms[world.groups[depth][slot]]
		if not await _approach(game, room, depth % 2 == 0):
			return false
		if depth == 1 and qing:
			await _warnings(game)
			if not await _retreat_input(game) or not await _approach(game, room, true):
				return false
			if not await _fast_input(game, true) or not await _approach(game, room, false):
				return false
			if not check(ctrl.model.battle.ready and "余 2 次" in ctrl.model.battle.cicada,
					"checkpoint available before lethal") or not await _lethal(game, true):
				return false
			if not await _lethal(game, false) or not await _approach(game, room, true):
				return false
			check(game.state.rooms.attempts[room.id] == 4 and ctrl.model.result.is_empty(), "same lock, fourth attempt")
		if depth == 6 and not qing:
			if not check(not room.has_lock and game.state.combat.status == "active" and not ctrl.model.battle.ready,
					"stone forest open fight without cicada"):
				return false
			if not await _pass_through(game, room, "active") or not await _lethal(game, false) \
					or not await _approach(game, room, false):
				return false
			check(game.state.rooms.attempts[room.id] == 2 and ctrl.model.result.is_empty(), "same open bank, second attempt")
		if depth == 10 and qing and not await _boss_view(game):
			return false
		if depth == 10 and not qing and not await _boss_last(game):
			return false
		if not await _settle(game, room):
			return false
		if depth == 2 and qing:
			if not await _fast_input(game, false):
				return false
		if depth == 4 and qing:
			await _claim(game, "service")
			await _claim(game, "choose_upgrade")
			var s := game.state
			ctrl.step(desk)
			check(game.state.rooms == s.rooms and game.state.actor.gold == s.actor.gold
				and game.state.journal.settlement == s.journal.settlement and ctrl.model.result.is_empty(),
				"rest inside safe bank never re-enters or repays")
		if depth == 4 and not qing and not await _pass_through(game, world.rooms["c1.r04.a"], "unchosen"):
			return false
		if depth == 6 and qing and not await _pass_through(game, room, "cleared"):
			return false
		if capture:
			await process_frame
	if not _preserve(game, "complete"):
		return false
	if not qing:
		await _shot("stone-complete")
		print("BC2 STONE ", game.state.rooms.trail, " attempts=", game.state.rooms.attempts)
		if not check(ctrl.model.room.chapter_complete and ctrl.model.room.completed == 10
				and ctrl.model.result.room_id == "c1.r10.a", "second chapter route 10/10"):
			return false
		if capture:
			_tap(_hit_point("growth_finish_hub"))
		else:
			_key(KEY_H)
		return check(not ctrl.active and desk.hub.active, "leave second chapter probe")
	var paid := game.state
	if not check(ctrl.model.room.chapter_complete and ctrl.model.room.completed == 10
			and ctrl.model.room.choices.is_empty() and ctrl.model.arrow.is_empty()
			and ctrl.model.result.room_id == "c1.r10.a", "10/10 only after final escort"):
		return false
	if capture:
		await _shot("complete")
		_tap(_hit_point("growth_result"))
	else:
		_key(KEY_B)
	ctrl.step(desk)
	check(ctrl.result_folded and ctrl.focus == "field" and game.state.meta.tick == paid.meta.tick + 1
		and game.state.rooms == paid.rooms and game.state.actor.gold == paid.actor.gold, "continue exploration, no new payout")
	await _shot("continue")
	_key(KEY_B)
	await _shot("complete-reopen")
	if capture:
		_click(_hit_point("growth_finish_hub"))
	else:
		_key(KEY_H)
	var reader := Session.new(defs, game.save_root)
	var loaded := reader.resume(paid.meta.character_id)
	print("BC2 COMPLETE ", paid.rooms.trail, " attempts=", paid.rooms.attempts, " revision=", game.revision,
		" hub=", desk.hub.active, " reload=", loaded.code)
	return check(not ctrl.active and desk.hub.active and loaded.ok and reader.state.rooms == paid.rooms
		and reader.state.journal.settlement == paid.journal.settlement and reader.state.actor.gold == paid.actor.gold,
		"hub saves terminal receipt and trail")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	print("GROWTH_ROOMS_UI artifacts=", ProjectSettings.globalize_path(folder))
	desk = Main.instantiate()
	ctrl = desk.growth
	ctrl.save_root = folder + "growth/"
	desk.save_path = folder + "survival.v1"
	desk.dungeon_save_path = folder + "dungeon.v1"
	root.add_child(desk)
	desk.set_physics_process(false)
	if capture:
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(960, 600) if small_window else Vector2i(VP)
		root.focus_exited.connect(_resume_after_blur)
	desk.transitions_enabled = false
	desk.transition.enabled = false
	desk.bgm_player.enabled = false
	desk.combat_audio.enabled = false
	desk.brotato.meta.save_path = folder + "meta.v1"
	desk.brotato.setup_difficulty = "standard"
	defs = desk.brotato.defs
	await process_frame
	if capture:
		if small_window:
			check(root.size == Vector2i(960, 600), "small window size after main display settings")
		else:
			check(root.size == Vector2i(VP), "window size after main display settings")
		print("GROWTH_ROOMS_UI window=", root.size, " viewport=", desk.vp_size())
	await _live("qingmao", 0)
	if capture and "--controls" in OS.get_cmdline_user_args():
		check(completed == ["qingmao"], "navigation and first fork")
		await _finish()
		return
	if ctrl.focus == "field":
		await _fixtures()
	_enemy_projection()
	if ctrl.active:
		check(ctrl.leave(desk), "return to hub")
	await _live("qingmao", 0, true)
	if ctrl.active:
		check(ctrl.leave(desk), "return after south branch")
	await _live("stone_forest", 17, true)
	check(completed == ["qingmao", "qingmao-south", "stone_forest"], "all three live routes reached second opening")
	print("GROWTH_ROOMS_UI A original=%d failed=%d" % [checks, failures])
	if check(ctrl.leave(desk), "return before testing upgrade slot"):
		await _upgrade_ui()
		if ctrl.focus == "field":
			await _queued_upgrades()
			await _upgrade_guards()
			await _shop_ui()
			await _other_services()
			await _service_guards()
			await _field_loot()
			ctrl._close(desk)
	print("GROWTH_ROOMS_UI BC1 baseline=%d failed=%d" % [checks, failures])
	var baseline := checks
	if check(await _chapter(0), "BC2 qingmao terminal"):
		check(await _chapter(17), "BC2 stone forest through open retry and boss")
	if ctrl.active:
		ctrl._close(desk)
	print("GROWTH_ROOMS_UI BC2 added=%d" % (checks - baseline))
	await _finish()


func _finish() -> void:
	if capture:
		root.focus_exited.disconnect(_resume_after_blur)
	desk.free()
	await process_frame
	print("GROWTH_ROOMS_UI checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
