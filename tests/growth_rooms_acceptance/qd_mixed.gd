# Q10. First process leaves real files at the two rename gaps. Reopen in a
# second Godot process. Keep negative fixtures away from the good mixed list.
extends "res://tests/growth_rooms_journey.gd"

const Session = preload("res://rules/growth/integration/session.gd")
const A5 = preload("res://rules/growth/save/port.gd")
const Dungeon = preload("res://rules/dungeon/dungeon_state.gd")
const DATA := "user://qd/"
const MIX := DATA + "mixed/"
const YOUNG := "river-000002"
const RETIRE := "qd-retreat"
const OLD := ["brotato.v1", "dungeon.v1", "meta_progress.v1"]
const CASES := ["baseline", "short", "role-gap", "index-gap"]
var defs
var records := {}


class Injected extends Session:
	var test := ""
	var stopped := false
	var writes := []

	func _storage(op: String, id: String, args := {}) -> Dictionary:
		if op != "save" or test == "baseline":
			return super._storage(op, id, args)
		var target := "index.v1" if test == "index-gap" else "characters/x0.v1"
		var change := func(src, dst):
			if stopped:
				return false
			var ok := DirAccess.rename_absolute(src, dst) == OK
			stopped = ok and src.ends_with(target) and dst == src + ".previous"
			return ok
		var put := func(path, bytes):
			writes.append([path, bytes.size()])
			if test == "short":
				return A5._write_raw(path, bytes.slice(0, bytes.size() / 2), {})
			return not stopped and A5._write_raw(path, bytes, {})
		var remove := func(path): return not stopped and DirAccess.remove_absolute(path) == OK
		return super._storage(op, id, args.merged({"io": {"write": put, "rename": change, "remove": remove}}))


func _hashes(dir: String, paths: Array) -> Dictionary:
	var values := {}
	for name in paths:
		var path: String = dir + name
		if check(FileAccess.file_exists(path), "real file " + path):
			values[name] = [FileAccess.get_sha256(path), FileAccess.get_modified_time(path)]
	return values


func _siblings(dir: String) -> Dictionary:
	return _hashes(dir, ["account.v1", "index.v1", "characters/x0.v1", "characters/" + YOUNG + ".v1"])


func _legacy_files() -> bool:
	var game = desk.brotato
	game.start_new_run(0, 0, 0, 8117)
	if game.phase_tag() == "awaken":
		desk._act("awk_confirm")
	if not check(game.save_run(desk.save_path) and game.run.rng.seed == 8117, "survival 8117"):
		return false
	records.survival = [game.run.char_id, game.run.difficulty_id, game.run.wave, game.run.gold, game.run.rng.seed]
	desk._act("bt_hub")
	game.setup_seed = 17
	desk._act("hub_dg_arena:qingmao")
	desk._act("hub_launch_dungeon")
	if not check(desk.dungeon.active and desk.dungeon.save_run(desk.dungeon_save_path), "old dungeon save"):
		return false
	var d = desk.dungeon.dsim
	records.dungeon = [d.state.chapter, d.state.room, d.state.room_type, d.state.start_arena_id, d.run.rng.seed, d.run.gold]
	check(Dungeon.MAX_CHAPTERS == 4 and Dungeon.CHAPTERS.size() == 4 and d.run.rng.seed == 17, "old four chapter mode")
	check(game.meta.save(), "authentic meta_progress file")
	records.meta = game.meta._payload().duplicate(true)
	desk._act("bt_hub")
	records.legacy = _hashes("user://", OLD)
	print("QD BEFORE old survival=", records.survival, " dungeon=", records.dungeon, " files=", records.legacy)
	return check(records.legacy.size() == 3 and not FileAccess.file_exists("user://run.v1"), "three originals and no run.v1")


func _return_old() -> bool:
	var game = desk.brotato
	desk._act("bt_hub")
	desk._act("load_dungeon")
	if not check(desk.dungeon.active and desk.dungeon.paused and desk.dungeon.phase == "play", "back to old dungeon via Main"):
		return false
	var d = desk.dungeon.dsim
	var current := [d.state.chapter, d.state.room, d.state.room_type, d.state.start_arena_id, d.run.rng.seed, d.run.gold]
	check(current == records.dungeon and d.state.chapter_info(4) == Dungeon.CHAPTERS[3], "unchanged four chapter expedition")
	desk._act("bt_hub")
	desk._act("load")
	if not check(game.run != null and not desk.hub.active, "resume survival via Main"):
		return false
	check([game.run.char_id, game.run.difficulty_id, game.run.wave, game.run.gold, game.run.rng.seed] == records.survival,
		"unchanged survival slot")
	desk._act("bt_hub")
	desk._act("hub_open_meta")
	check(game.meta_ui.opened and game.meta.load_data(true) and game.meta._payload() == records.meta, "open and verify meta")
	for tab in 4:
		desk._act("meta_tab:%d" % tab)
		check(game.meta_ui.tab == tab and game.meta_ui.opened, "codex tab %d" % tab)
	desk._act("meta_close")
	var files := _hashes("user://", OLD)
	print("QD AFTER old survival=", records.survival, " dungeon=", current,
		" codex_tabs=4 files=", files, " unchanged=", files == records.legacy)
	return check(files == records.legacy and not FileAccess.file_exists("user://run.v1"), "legacy hashes, mtimes, absence")


func _mixed_write() -> bool:
	desk.seed_value = 0
	route = "v1"
	var s := Session.new(defs, MIX)
	var old := F.v1(defs)
	if not check(s._storage("create", F.ROLE, {"snapshot": old, "generator_version": 1,
			"template_id": F.TEMPLATE.char_id, "seed": 0}).ok, "original v1 role") or not _portal():
		return false
	_key(KEY_1)
	if not check(ctrl.focus == "field" and not state().has("rooms"), "mixed legacy role"):
		return false
	_key(KEY_F)
	for p in [Vector2i(5, 4), Vector2i(12, 4), Vector2i(12, 8), Vector2i(13, 8)]:
		if not walk(p):
			return false
	if not step([]) or not check(state().combat.status == "active" and state().combat.nest_id == "D4:M",
			"live monkey encounter"):
		return false
	_key(KEY_F5)
	records.monkey = ctrl.session._character(state()).duplicate(true)
	_key(KEY_ESCAPE)
	_key(KEY_H)
	var v1 := _hashes(MIX, ["account.v1", "characters/x0.v1"])
	route = "X0"
	if not _portal():
		return false
	_key(KEY_ENTER)
	if not check(ctrl.focus == "field" and state().meta.character_id == YOUNG and state().meta.generator_version == 2
			and state().meta.seed == 0 and state().meta.start_arena_id == "qingmao", "ordinary new v2 beside v1"):
		return false
	_key(KEY_F5)
	records.young = ctrl.session._character(state()).duplicate(true)
	_key(KEY_ESCAPE)
	_key(KEY_H)
	var result := s.list_characters()
	if not check(result.ok and result.value.characters.map(func(x): return [x.character_id, x.generator_version]) ==
			[[YOUNG, 2], [F.ROLE, 1]], "two mixed records"):
		return false
	records.list = result.value.characters
	records.mixed = _siblings(MIX)
	print("QD MIX ", records.list, " monkey=", records.monkey.combat.encounter_id, " files=", records.mixed)
	return check(_hashes(MIX, v1.keys()) == v1, "v2 creates and saves without touching the v1 or account")


func _mixed_read() -> bool:
	route = "X0"
	desk.seed_value = 0
	var s := Session.new(defs, MIX)
	if not check(_siblings(MIX) == records.mixed and s.list_characters().value.characters == records.list,
			"same mixed roster after restart") or not _portal():
		return false
	if not check(ctrl.characters == [records.list[1], records.list[0]], "UI presents both entries, reversed index order"):
		return false
	_key(KEY_2)
	if not check(ctrl.focus == "field" and ctrl.session._character(state()) == records.young, "2 restores v2 exactly"):
		return false
	ctrl._close(desk)
	desk._act("bt_hub")
	route = "v1"
	if not _portal():
		return false
	_key(KEY_1)
	if not check(ctrl.focus == "field" and ctrl.session._character(state()) == records.monkey, "1 restores v1 exactly"):
		return false
	for i in 15:
		if not step([]):
			return false
	var c: Dictionary = state().combat
	print("QD MONKEY ", c.encounter_id, " site=", state().nav.site, " elapsed=", records.monkey.combat.elapsed, "->", c.elapsed)
	check(c.nest_id == "D4:M" and c.encounter_id == records.monkey.combat.encounter_id and c.status == "active"
		and c.elapsed > records.monkey.combat.elapsed and not state().has("rooms"), "same monkey fight continues")
	ctrl._close(desk)
	desk._act("bt_hub")
	route = "X0"
	return check(_siblings(MIX) == records.mixed, "loading and fighting did not rewrite any sibling")


func _break_copy() -> bool:
	var bad := DATA + "broken/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(bad + "characters"))
	for key in records.mixed:
		check(DirAccess.copy_absolute(ProjectSettings.globalize_path(MIX + key),
			ProjectSettings.globalize_path(bad + key)) == OK, "copy sibling " + key)
	var other := ["characters/x0.v1", "account.v1", "index.v1"]
	var original := _hashes(bad, other)
	var path := bad + "characters/" + YOUNG + ".v1"
	var damage := FileAccess.get_file_as_bytes(path).slice(0, 23)
	if not check(A5._write_raw(path, damage, {}), "inject truncated copy"):
		return false
	var session := Session.new(defs, bad)
	if not check(session.resume(F.ROLE).ok, "other character directly accessible"):
		return false
	var read := session.resume(YOUNG)
	var list_reply := session.list_characters()
	check(not read.ok and read.code == "corrupt" and session._character(session.state) == records.monkey
		and not list_reply.ok and list_reply.code == "io_error", "corrupt slot reports error without replacing current role")
	check(FileAccess.get_file_as_bytes(path) == damage and FileAccess.get_file_as_bytes(path + ".recoverable") == damage,
		"preserve original damaged bytes and copy")
	ctrl.save_root = bad
	ctrl.open(desk)
	check(not ctrl.active and "io_error" in desk.info and "已保留原档" in desk.info, "visible broken roster message")
	print("QD CORRUPT ", read.code, " list=", list_reply.code, " ui=", desk.info, " healthy_resume=", session.state.combat.encounter_id)
	ctrl.save_root = MIX
	return check(session.step().ok and session.state.combat.elapsed > records.monkey.combat.elapsed
		and _hashes(bad, other) == original and _siblings(MIX) == records.mixed, "healthy fight and neighbors intact")


func _args(s: Session) -> Dictionary:
	return {"character_id": F.ROLE, "room_id": F.FIRST, "gate_id": F.FIRST + ":gate",
		"encounter_id": s.state.combat.encounter_id, "expected_revision": 1, "confirmed": true}


func _refusals(s: Session, args: Dictionary) -> void:
	var image := s._character(s.state).duplicate(true)
	var paths := ["account.v1", "index.v1", "characters/x0.v1"]
	var hashes := _hashes(s.save_root, paths)
	var wrong := s.dispatch("RM", "retreat", args.merged({"room_id": F.MINE}, true), "wrong-room")
	var late := s.dispatch("RM", "retreat", args.merged({"expected_revision": 0}, true), "too-old")
	var gate := s.dispatch("RM", "enter", {"character_id": F.ROLE, "gate_id": F.RELIC + ":gate",
		"expected_revision": 1}, "wrong-gate")
	print("QD REJECT wrong room=", wrong.code, " old revision=", late.code, " future gate=", gate.code)
	check(wrong.code == "stale" and late.code == "stale" and gate.code == "blocked"
		and _hashes(s.save_root, paths) == hashes and s._character(s.state) == image and s.revision == 0,
		"wrong room, old revision and alternate gate leave memory and disk intact")


func _fault_write(kind: String) -> bool:
	var dir := DATA + kind + "/"
	var s := Injected.new(defs, dir)
	s.test = kind
	var opening: Dictionary = F.sample("opening", defs).save
	if not check(s._storage("create", F.ROLE, {"snapshot": opening}).ok and s.resume(F.ROLE).ok, "fixture " + kind):
		return false
	var args := _args(s)
	_refusals(s, args)
	var old := s._character(s.state).duplicate(true)
	var result := s.dispatch("RM", "retreat", args, RETIRE)
	print("QD FAULT ", kind, " writes=", s.writes, " stopped=", s.stopped, " code=", result.code,
		" state=", result.value, " disk=", s.revision, " root=", ProjectSettings.globalize_path(dir))
	var new := s._character(s.state)
	if kind == "baseline":
		records.pre = old
		records.post = new.duplicate(true)
		records.args = args
		return check(result.ok and s.revision == 1 and new.combat.status == "retreat" and new.rooms.revision == 2
			and new.journal.commands.has(RETIRE) and new.nav.pos == F.center(F.cell(5, 3)), "expected applied image")
	if kind == "short":
		return check(result.code == "io_error" and result.value.get("save_state") == "not_applied"
			and result.value.retryable and new == records.pre and s.revision == 0 and s.writes.size() == 1, "short role write")
	var target := dir + ("index.v1" if kind == "index-gap" else "characters/x0.v1")
	check(s.stopped and FileAccess.file_exists(target + ".previous") and FileAccess.file_exists(target + ".tmp")
		and not FileAccess.file_exists(target), "interrupted between replacement renames " + kind)
	if kind == "index-gap":
		return check(result.ok and result.value.get("index_pending") == true and s.revision == 1
			and new == records.post, "role committed, index interrupted")
	return check(result.code == "io_error" and result.value.get("save_state") == "unknown"
		and result.value.requires_reload and not result.value.retryable and s.revision == 0 and new == records.pre
		and s.step().code == "io_error" and s.save().code == "io_error" and s.dispatch("RM", "retreat", args, RETIRE).code == "io_error"
		and s._character(s.state) == old, "uncertain role freezes until explicit reload")


func _fault_read(kind: String) -> bool:
	var dir := DATA + kind + "/"
	var s := Session.new(defs, dir)
	var applied := kind in ["baseline", "index-gap"]
	var reply := s.resume(F.ROLE)
	if not check(reply.ok and s.revision == int(applied)
			and s._character(s.state) == (records.post if applied else records.pre), "exact durable image " + kind):
		return false
	var listed := s.list_characters()
	check(listed.ok and listed.value.characters.size() == 1 and listed.value.characters[0].revision == int(applied),
		"list agrees with authoritative role " + kind)
	var retry := s.dispatch("RM", "retreat", records.args, RETIRE)
	check(retry.ok and retry.value.get("duplicate", false) == applied and s._character(s.state) == records.post
		and s.revision == 1, "only one withdrawal, even across retry " + kind)
	var paths := ["account.v1", "index.v1", "characters/x0.v1"]
	var original := _hashes(dir, paths)
	var replay := s.dispatch("RM", "retreat", records.args, RETIRE)
	var stale := s.dispatch("RM", "retreat", records.args, "new-id-old-revision")
	var storage := s._storage("save", F.ROLE, {"snapshot": records.post, "expected_revision": 0})
	print("QD RECOVER ", kind, " cold_revision=", reply.value.revision, " recovered=", "POST" if applied else "PRE",
		" retry_duplicate=", retry.value.get("duplicate", false), " repeat=", replay.value,
		" RM=", stale.code, " A5=", storage.code, " final=", s.revision)
	return check(replay.ok and replay.value.get("duplicate") == true and stale.code == "stale" and storage.code == "stale"
		and s.resume(F.ROLE).ok and s.revision == 1 and s._character(s.state) == records.post
		and original == _hashes(dir, paths), "cold replay, stale RM/A5 and one final receipt " + kind)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DATA))
	desk = Main.instantiate()
	desk.growth.save_root = MIX
	ctrl = desk.growth
	root.add_child(desk)
	desk.set_physics_process(false)
	desk.bgm_player.enabled = false
	desk.combat_audio.enabled = false
	desk.transitions_enabled = false
	desk.transition.enabled = false
	defs = desk.brotato.defs
	await process_frame
	var phase := OS.get_cmdline_user_args()
	var file: FileAccess
	print("QD MIXED pid=", OS.get_process_id(), " phase=", phase, " path=", ProjectSettings.globalize_path("user://"))
	if phase == PackedStringArray(["write"]):
		records.pid = OS.get_process_id()
		if check(_legacy_files() and _mixed_write(), "mixed setup"):
			for kind in CASES:
				check(_fault_write(kind), "inject " + kind)
			check(_hashes("user://", OLD) == records.legacy, "old modes unchanged after growth and injections")
			file = FileAccess.open(DATA + "expected.var", FileAccess.WRITE)
			file.store_var(records)
			file.flush()
			check(file.get_error() == OK, "write oracle")
			file.close()
	elif phase == PackedStringArray(["read"]):
		file = FileAccess.open(DATA + "expected.var", FileAccess.READ)
		if check(file != null, "writer completed first"):
			records = file.get_var(false)
			file.close()
			check(records.pid != OS.get_process_id(), "separate reader")
			check(_mixed_read(), "mixed reload")
			for kind in CASES:
				check(_fault_read(kind), "recover " + kind)
			check(_break_copy(), "bad role alongside healthy v1")
			check(_return_old(), "back to three old modes")
	else:
		check(false, "expected write|read")
	_hold([])
	if ctrl.active:
		ctrl._close(desk)
	desk.free()
	await process_frame
	print("QD_MIXED checks=%d failures=%d" % [checks, failures])
	quit(int(failures != 0))
