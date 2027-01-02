extends "res://tests/growth_rooms_journey.gd"

# New independent Q06-Q08 driver. Only inherited input, observations and A5 checks.
const Grid = preload("res://rules/growth/travel/grid.gd")
const Fights = preload("res://tests/growth_rooms_acceptance/qc_combat.gd")
const Safe = preload("res://tests/growth_rooms_acceptance/qc_safety.gd")
const Controlled = preload("res://tests/growth_rooms_acceptance/qc_control.gd")
const Recovery = preload("res://tests/growth_rooms_acceptance/qc_retries.gd")
const BAI := "character_ri_bai_ning_bing"
const STOPS := ["shop_room", "forge_room", "event_room"]
# Independent expectations: generation §1, one letter per room, in portal order.
const PLAN := {
	0: ["gu", "relic mine", "mine gu", "shop event", "elite mine relic", "shop relic mine",
		"forge shop relic", "elite gu forge", "event gu forge", "boss"],
	17: ["gu", "mine relic", "event gu", "shop gu elite", "elite shop forge", "mine elite",
		"forge shop event", "elite event shop", "gu forge shop", "boss"]
}
const RUNS := {"main0": "aaaaaaaaaa", "main17": "aaaaaaaaaa", "boss0": "aaaaaaaaaa", "boss17": "aaaabaacca",
	"retry0": "aaa", "retry17": "aa", "alt0": "abbbbabca", "empty17": "aaaaba"}
var chapter_seed := 0
var arena := "qingmao"
var controlled := false
var out := ""
var log_rows: FileAccess
var focus_room := {}
var upgrade := {}
var verified_stat := false
var base_cd := 0.0
var cooldown_verified := false
var springs := 0
var mutual_ledger := {}
var stamps := 0
var fought := []


func record(action: String, expect: String, actual: Variant) -> void:
	var s := state()
	var row := {"suite": route, "mode": "controlled" if controlled else "main", "seed": chapter_seed,
		"arena": arena, "difficulty": s.actor.difficulty_id, "hero": s.actor.char_id, "room": room,
		"gate": room + ":gate", "attempt": s.rooms.attempts.get(room, 0), "tick": s.meta.tick,
		"action": action, "expect": expect, "actual": actual, "trail": s.rooms.trail,
		"hp": s.journal.hp, "gold": s.actor.gold, "feed": E.feed_count(s), "uses": s.actor.cicada_uses,
		"combat_encounter": s.combat.encounter_id, "receipt": s.journal.get("settlement", {}).get("encounter_id", ""),
		"status": s.combat.status, "site": s.nav.site}
	var line := JSON.stringify(row)
	log_rows.store_line(line)
	log_rows.flush()
	print("QC ", room, "/", row.attempt, " ", action, " -> ", expect, " : ", actual)


func stamp(label: String, s := {}) -> bool:
	if s.is_empty():
		s = state()
	stamps += 1
	var name := "%03d-%s-%d-%s.var" % [stamps, room, s.rooms.attempts.get(room, 0), label]
	var file := FileAccess.open(out.path_join(name), FileAccess.WRITE)
	if not check(file != null, "open " + name):
		return false
	file.store_var(ctrl.session._character(s))
	file.close()
	print("SNAP ", name, " t=", s.meta.tick, " serial=", s.journal.serial)
	return true


func _launch() -> bool:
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
	desk.seed_value = chapter_seed
	await process_frame
	_key(KEY_E)
	if not check(desk.hub.active, "title E -> hub"):
		return false
	var hero := BAI if route in ["retry17", "boss17"] else E.HERO
	if hero == BAI:
		var idx: int = desk.brotato.defs.characters.find_custom(func(c): return c.id == BAI)
		if not check(idx >= 0, "select Bai Ning Bing"):
			return false
		desk._act("hub_hero:%d" % idx)
	var hub = desk.hub.hub_sim
	for i in 240:
		if hub.near_station.get("id") == "portal_dungeon":
			break
		_hold([KEY_D, KEY_W] if hub.sim.player_pos.y > 315 else [KEY_D])
		desk._physics_process(DT)
	_hold([])
	_key(KEY_F)
	if not check(desk.hub.modal == "portal_dungeon", "F 南疆问道 " + str(hub.sim.player_pos)):
		return false
	desk._act("hub_dg_arena:" + arena)
	desk._act("hub_diff:standard")
	_key(KEY_E)
	if not check(ctrl.active and ctrl.focus == "slots" and ctrl.characters.is_empty(), "new isolated A5 slots"):
		return false
	_key(KEY_ENTER)
	if not check(ctrl.focus == "field" and not state().is_empty(), "Enter create " + desk.info):
		return false
	var s := state()
	record("E / 南疆问道 F / 秘境·标准 / E / Enter", "D3, v2, 30", [s.meta, s.actor.char_id, s.actor.weapons[0].id, s.nav.pos])
	return check(s.meta.seed == chapter_seed and s.meta.start_arena_id == arena and s.actor.char_id == hero
		and s.actor.difficulty_id == "standard" and s.meta.generator_version == 2 and s.nav.site == "D3"
		and s.actor.gold == 30 and s.rooms.trail.is_empty() and s.combat.status == "idle", "chapter launch")


func locate() -> Dictionary:
	var reply: Dictionary = ctrl.session.dispatch("A1", "locate", {"pos": state().nav.pos})
	return reply.value.cell if reply.ok else {}


func center(cell: Dictionary) -> Vector2:
	var p := Grid.center(state().world, cell)
	return Vector2(p.x, p.y)


func _dir(key: Vector2) -> int:
	return KEY_D if key.x > 0 else KEY_A if key.x < 0 else KEY_S if key.y > 0 else KEY_W


# Always walk through the controller in the main runs. In controlled runs the
# approaches use A8.move with collision and one neighbouring cell per command.
func travel(to: Dictionary, crossing := false) -> bool:
	var start := state()
	var target := center(to)
	if controlled:
		before = start
		var move := {"to": Grid.center(start.world, to), "radius": 12.0}
		var reply: Dictionary = ctrl.session.dispatch("A8", "move", move)
		return check(reply.ok and (xy().is_equal_approx(target) or (crossing and state().rooms != start.rooms)),
			"A8.move " + str(to) + " " + reply.code + " " + str(xy()))
	for i in 900:
		var d := target - xy()
		if maxf(absf(d.x), absf(d.y)) < 2.2:
			return true
		var k := _dir(Vector2(d.x, 0) if absf(d.x) > 2.1 else Vector2(0, d.y))
		var pos := xy()
		if not step([k]):
			return false
		if start.rooms != state().rooms:
			return check(crossing, "unexpected entry at " + str(xy()))
		if xy() == pos:
			return check(false, "stuck " + str([pos, target, to, desk.info]))
	return check(false, "walking limit " + str(to))


func path_to(goal: Dictionary) -> bool:
	var s := state()
	var start := locate()
	var path: Dictionary = ctrl.session.dispatch("A2", "path", {"from": Grid.center(s.world, start),
		"to": Grid.center(s.world, goal), "radius": 12})
	if not check(path.ok and not path.value.cells.is_empty(), "walk back to " + str(goal) + ": " + path.code):
		return false
	for cell in path.value.cells:
		if not travel(cell):
			return false
	_hold([])
	present()
	return check(locate() == goal and state().rooms == s.rooms and state().combat == s.combat, "revisit via floor")


func enter(depth: int, slot: int) -> bool:
	var old := state()
	var options: PackedStringArray = PLAN[chapter_seed][depth-1].split(" ")
	var id := "c1.r%02d.%s" % [depth, "abc"[slot]]
	room = id
	var attempt: int = old.rooms.attempts.get(id, 0) + 1
	var view := present()
	var expected_ids := []
	for k in options.size():
		expected_ids.append("c1.r%02d.%s" % [depth, "abc"[k]])
	if attempt > 1:
		expected_ids = [id]
	var listed: Array = view.choices.map(func(x): return x.room_id)
	var expected_type := options[slot] + "_room"
	if not check(listed == expected_ids and old.rooms.trail.size() == depth - 1 and old.world.rooms.has(id),
			"depth %d attempt %d expected %s actual %s" % [depth, attempt, expected_ids, listed]):
		return false
	focus_room = old.world.rooms[id]
	var r := focus_room
	_key(KEY_1 + (slot if attempt == 1 else 0))
	var preview: Dictionary = present().detail
	if not check(is_same(state(), old) and preview.get("room_id") == id and preview.get("room_type") == expected_type
			and r.room_type == expected_type and r.arena_id == arena, "preview " + expected_type + " " + str(preview)):
		return false
	print("APPROACH ", id, "/", attempt, " expected=", expected_type, " ", preview, " entry=", r.entry)
	var safe := expected_type in STOPS
	if depth == 10:
		record("Q07 第九房已清 / 首领门", "9/10; 唯一锁门, 首领另加5随从", view.choices)
		if not check(view.completed == 9 and not view.chapter_complete and r.has_lock and preview.gate_id == id + ":gate"
				and preview.risk == "首领＋5 随从" and old.world.groups[10] == [id], "one actual boss gate"):
			return false
	if not travel(locate()):
		return false
	for n in 480:
		var here := locate()
		var signpost: Dictionary = ctrl.session.dispatch("RM", "inspect", {"preview_gate_id": id + ":gate"})
		if not check(signpost.ok and state().rooms == old.rooms, "approach crossing " + str(here)):
			return false
		var sign: Dictionary = signpost.value
		if r.has_lock and sign.interactable_gate_id == id + ":gate":
			var key := _dir(Vector2(r.gate.x - r.outside.x, r.gate.y - r.outside.y))
			for t in 28:
				if not step([key]):
					return false
				if state().rooms != old.rooms:
					break
			break
		var turn: Dictionary = sign.waypoint
		if turn.is_empty():
			return check(false, "no waypoint " + str([here, sign]))
		if turn == here:
			_hold([])
			present()
			_key(KEY_F)
			if not check(here != locate(), "F cross " + sign.exit_id + " " + desk.info):
				return false
			continue
		var next := {"layout": here.layout, "x": here.x + signi(turn.x - here.x), "y": here.y + signi(turn.y - here.y)}
		if not travel(next, not r.has_lock):
			return false
		if state().rooms != old.rooms:
			break
	_hold([])
	var now := state()
	var shown := present()
	var encounter := "%s:%s:%d" % [old.meta.character_id, id, attempt]
	record("进入 " + expected_type, encounter, [now.journal.settlement.encounter_id if safe else now.combat.encounter_id,
		now.rooms.picked, now.rooms.attempts.get(id), now.nav.pos,
		"lock" if r.has_lock else "open", now.combat.entities.size(), now.combat.get("spawn", {}).get("left", 0)])
	if not check(now.rooms.attempts.get(id) == attempt and now.rooms.trail == (old.rooms.trail + [id] if safe else old.rooms.trail)
			and now.rooms.picked == ("" if safe else id) and now.rooms.services == old.rooms.services
			and shown.completed == (depth if safe else depth - 1) and not shown.chapter_complete and
			(now.journal.settlement.encounter_id == encounter if safe else
				(now.combat.status == "active" and now.combat.encounter_id == encounter)), "entered expected " + encounter):
		return false
	if not autosave() or not stamp("entry"):
		return false
	return Safe.arrival(self, before) if safe else Fights.opening(self)


func _journey_qc() -> bool:
	var selection: String = RUNS[route]
	for i in selection.length():
		if not enter(i + 1, "abc".find(selection[i])):
			return false
		if route == "empty17" and i >= 2:
			if i == 5:
				var s := state()
				record("Q06 零元石从第5房离开 / 第6房实战", "未消费且无第5房服务记录", [s.actor.gold, s.rooms.services, s.combat.status])
				return check(s.actor.gold == 0 and s.rooms.services == {"c1.r03.a": "event:stone_forest_cave:leave",
					"c1.r04.a": "material:rare"} and s.rooms.trail.back() == "c1.r05.b"
					and s.rooms.picked == "c1.r06.a", "walk away from alternative shop without paying") and Fights.clear(self)
			if not Safe.empty_market(self):
				return false
			continue
		if route == "alt0":
			if focus_room.room_type in STOPS:
				if not Safe.alternate(self):
					return false
			elif not Controlled.stage(self):
				return false
			if i == 8:
				return check(state().actor.gold == 0 and state().rooms.trail.size() == 9
					and not state().rooms.services.has("c1.r07.b") and present().choices.size() == 1
					and present().choices[0].room_type == "boss_room", "free leave at zero opens boss route")
			continue
		if route.begins_with("retry") and i == selection.length() - 1:
			if route == "retry0" and (not Recovery.withdraw(self, false) or not Recovery.withdraw(self, true)):
				return false
			if not Recovery.death(self, route == "retry0"):
				return false
			return check(state().rooms.attempts[room] == (4 if route == "retry0" else 2), "every failed challenge retried") \
				and Fights.clear(self)
		if route.begins_with("boss"):
			if i == 9:
				return Controlled.boss(self)
			if focus_room.room_type not in STOPS and not Controlled.stage(self):
				return false
			if i == 8 and not Controlled.wound(self):
				return false
			continue
		if focus_room.room_type in STOPS:
			if not Safe.visit(self):
				return false
		elif not Fights.clear(self):
			return false
		if route == "retry17":
			record("Q08 保留升级待选", "无保命人物，未领取额外回复", [state().actor.pending_levelups, state().journal.hp])
		elif i < 9 and not Safe.improve(self):
			return false
	return check(verified_stat and fought.has(5) and fought.has(8) and fought.has(10)
		and (route != "main0" or (springs > 0 and cooldown_verified))
		and state().rooms.trail.size() == 10 and present().chapter_complete, "all main objectives")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = OS.get_environment("QC_OUT").replace("\\", "/")
	if args.size() != 1 or not RUNS.has(args[0]) or not out.begins_with("F:/") or not ProjectSettings.globalize_path(folder).begins_with("F:/"):
		print("BLOCKED bad suite or non-F output: ", args, " ", out, " ", ProjectSettings.globalize_path(folder))
		quit(2)
		return
	route = args[0]
	chapter_seed = 17 if route.ends_with("17") else 0
	arena = "stone_forest" if chapter_seed == 17 else "qingmao"
	controlled = route.begins_with("boss") or route.begins_with("alt")
	log_rows = FileAccess.open(out.path_join("events.jsonl"), FileAccess.WRITE)
	print("QC_START ", route, " controlled=", controlled, " saves=", ProjectSettings.globalize_path(folder))
	var ok := await _launch() and _journey_qc()
	if not ok and failures == 0:
		check(false, "route returned incomplete")
	if failures or not ok:
		print("BLOCKED ", route, " dependent steps not credited")
		if ctrl.session != null and not state().is_empty():
			stamp("failed")
	else:
		print("COMPLETE ", route)
	_hold([])
	desk.free()
	log_rows.close()
	await process_frame
	print("QC_%s checks=%d failures=%d" % [route.to_upper(), checks, failures])
	quit(1 if failures else 0)
