# Q10: create the next slot from the real mixed roster, then restart once.
# Only the writer injects I/O faults. Reader uses the unmodified controller
# and a plain Session, both on a clone made after the writer stopped.
extends "res://tests/growth_rooms_acceptance/qd_input.gd"

const A5 = preload("res://rules/growth/save/port.gd")
const ROOT := "user://qd/mixed/"
const NEW_ID := "river-000003"
const ROLE := ROOT + "characters/" + NEW_ID + ".v1"
const INDEX := ROOT + "index.v1"
var original := {}


class Fault extends Session:
	var mode := ""
	var stopped := false
	var index_writes := 0
	var events := []

	func _storage(op: String, id: String, args := {}) -> Dictionary:
		if op != "create":
			return super._storage(op, id, args)
		var put := func(path, bytes):
			events.append(["write", path, bytes.size()])
			if path.ends_with("index.v1.tmp"):
				index_writes += 1
				if mode == "short":
					return A5._write_raw(path, bytes.slice(0, bytes.size() / 2), {})
			return not stopped and A5._write_raw(path, bytes, {})
		var move := func(src, dst):
			events.append(["rename", src, dst, "denied" if stopped else "allowed"])
			if stopped:
				return false
			var ok := DirAccess.rename_absolute(src, dst) == OK
			stopped = ok and mode == "cut" and src.ends_with("/index.v1") and dst == src + ".previous"
			return ok
		var remove := func(path):
			events.append(["remove", path, "denied" if stopped else "allowed"])
			return not stopped and DirAccess.remove_absolute(path) == OK
		return super._storage(op, id, args.merged({"io": {"write": put, "rename": move, "remove": remove}}))


func _hash(path: String) -> String:
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "-"


func _unchanged() -> bool:
	for name in ["account.v1", "characters/x0.v1", "characters/river-000002.v1"]:
		var path: String = ROOT + name
		if not check([_hash(path), FileAccess.get_modified_time(path)] == original.mixed[name], "intact " + name):
			return false
	return true


func _files(stage: String) -> void:
	print("QD CREATE ", stage, " role=", _hash(ROLE), " index=", _hash(INDEX),
		" previous=", _hash(INDEX + ".previous"), " tmp=", _hash(INDEX + ".tmp"))


func _open() -> bool:
	_key(KEY_E)
	var hub = desk.hub.hub_sim
	for i in 240:
		if hub.near_station.get("id") == "portal_dungeon":
			break
		_physical(KEY_D, true)
		_physical(KEY_W, hub.sim.player_pos.y > 315)
		desk._physics_process(Session.Tick.DT)
	_physical(KEY_D, false)
	_physical(KEY_W, false)
	_key(KEY_F)
	desk._act("hub_dg_arena:qingmao")
	desk._act("hub_diff:standard")
	_key(KEY_E)
	return check(ctrl.active and ctrl.focus == "slots" and ctrl.seed_value == 0
		and ctrl.template.start_arena_id == "qingmao" and ctrl.template.difficulty_id == "standard",
		"open mixed roster at 0/qingmao/standard: " + desk.info)


func _new_role(s: Session) -> bool:
	return not s.state.is_empty() and s.state.meta.character_id == NEW_ID and s.revision == 0 \
		and s.state.meta.generator_version == 2 and s.state.meta.start_arena_id == "qingmao" \
		and s.state.actor.difficulty_id == "standard" and s.state.meta.seed == 0 \
		and s.state.nav.site == "D3" and s.state.rooms.attempts.is_empty()


func _write(mode: String) -> void:
	if not check(ctrl.characters == [original.list[1], original.list[0]] and _hash(ROLE) == "-"
			and _hash(INDEX) == original.mixed["index.v1"][0], "exact original roster"):
		return
	var s := Fault.new(defs, ROOT)
	s.mode = mode
	ctrl.session = s
	_key(KEY_ENTER)
	print("QD CREATE writer mode=", mode, " notice=", desk.info, " focus=", ctrl.focus, " calls=", s.events)
	check(s.index_writes == 1 and s.stopped == (mode == "cut"), "hit target index write")
	if mode == "clean":
		check(ctrl.focus == "field" and _new_role(s), "ordinary slot 3 created")
	else:
		check(ctrl.focus == "slots" and "io_error" in desk.info and s.state.is_empty(), "creation error remains visible")
		if mode == "short":
			check(_hash(ROLE) == "-" and _hash(INDEX) == original.mixed["index.v1"][0]
				and _hash(INDEX + ".tmp") == "-", "failed index short write cleaned up")
		else:
			check(_hash(INDEX) == "-" and _hash(INDEX + ".previous") == original.mixed["index.v1"][0]
				and _hash(INDEX + ".tmp") != "-" and _hash(ROLE) != "-", "physical interruption between renames")


func _read(mode: String) -> void:
	# The public roster can be either a complete pre-image or a complete
	# post-image. An unlisted role which prevents another Enter is neither.
	var ids: Array = ctrl.characters.map(func(entry): return entry.character_id)
	var visible := ids.has(NEW_ID)
	var s := Session.new(defs, ROOT)
	var direct := s.resume(NEW_ID)
	var exists := _hash(ROLE) != "-"
	var pre: bool = not exists and not direct.ok and direct.code == "not_found" \
		and ids == ["x0", "river-000002"] and _hash(INDEX) == original.mixed["index.v1"][0]
	var post: bool = exists and direct.ok and _new_role(s) and ids == ["x0", NEW_ID, "river-000002"]
	print("QD CREATE cold mode=", mode, " ids=", ids, " visible=", visible, " direct=", direct.code,
		" pre=", pre, " post=", post, " disk=", exists)
	check(pre or post, "cold creation is a complete pre-image or post-image")
	if mode != "cut":
		check(post if mode == "clean" else pre, "normal and transient control outcomes")
	_files("before-input")
	# Select an existing role, or use the default New Journey button if the
	# role was rolled back. No fault injection in this process.
	_key(KEY_2 if visible else KEY_ENTER)
	print("QD CREATE action=", "2" if visible else "Enter", " result=", ctrl.focus, " notice=", desk.info)
	if not check(ctrl.focus == "field" and _new_role(ctrl.session), "select committed slot or retry from roster") \
			and ctrl.focus == "slots":
		_key(KEY_ENTER)
		print("QD CREATE second Enter focus=", ctrl.focus, " notice=", desk.info)
	var final := s.list_characters()
	print("QD CREATE final public list=", final.value.get("characters"))
	check(final.ok and final.value.characters.map(func(entry): return entry.character_id) ==
		["river-000002", NEW_ID, "x0"], "three named slots after recovery")
	var young := check(s.resume("river-000002").ok and s._character(s.state) == original.young, "existing v2 still loadable")
	var monkey := check(s.resume("x0").ok and s._character(s.state) == original.monkey and s.step().ok
		and s.state.combat.elapsed > original.monkey.combat.elapsed, "v1 monkey fight still playable")
	print("QD CREATE existing v1 fight=", monkey, " v2=", young)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not check(args.size() == 2 and args[0] in ["write", "read"] and args[1] in ["clean", "short", "cut"],
			"write|read clean|short|cut"):
		quit(2)
		return
	var file := FileAccess.open("user://qd/expected.var", FileAccess.READ)
	if not check(file != null, "require a fresh copy of the mixed writer output"):
		quit(2)
		return
	original = file.get_var(false)
	file.close()
	print("QD CREATE pid=", OS.get_process_id(), " args=", args, " root=", ProjectSettings.globalize_path(ROOT))
	_files("start")
	desk = Main.instantiate()
	ctrl = desk.growth
	ctrl.save_root = ROOT
	desk.seed_value = 0
	root.add_child(desk)
	desk.set_physics_process(false)
	desk.transitions_enabled = false
	desk.transition.enabled = false
	desk.bgm_player.enabled = false
	desk.combat_audio.enabled = false
	defs = desk.brotato.defs
	await process_frame
	if _unchanged() and _open():
		if args[0] == "write":
			_write(args[1])
		else:
			_read(args[1])
		_unchanged()
	_files("finish")
	if ctrl.active:
		ctrl._close(desk)
	desk.free()
	await process_frame
	print("QD_CREATION checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
