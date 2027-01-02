# Q10 supplement: distinguish the public, role-derived listing from the
# revision physically present in the catalogue. Only run on a fresh clone
# of qd_mixed's user://qd/. No injected I/O or direct writes here.
extends SceneTree

const A5 = preload("res://rules/growth/save/port.gd")
const Session = preload("res://rules/growth/integration/session.gd")
const F = preload("res://tests/growth_rooms_fixtures.gd")
const ROOT := "user://qd/index-gap/"
const ROLE := ROOT + "characters/x0.v1"
const INDEX := ROOT + "index.v1"
const BASE := "user://qd/baseline/"
var checks := 0
var failures := 0


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		print("FAIL ", label)
		failures += 1
	return ok


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	return A5._decode(FileAccess.get_file_as_bytes(path))


func _row(path: String) -> Dictionary:
	return _read(path).get("characters", {}).get(F.ROLE, {})


func _observe(session: Session, phase: String, wanted: int, image: Dictionary) -> void:
	var listing := session.list_characters()
	var loaded := session.resume(F.ROLE)
	var role := _read(ROLE)
	var row := _row(INDEX)
	var desired := _row(BASE + "index.v1").merged({"revision": wanted}, true)
	var tmp := _row(INDEX + ".tmp")
	print("QD INDEX ", phase, " list=", listing.value.get("characters"), " resume=", loaded.value.get("revision"),
		" role=", role.get("revision"), " index=", row.get("revision"), " tmp=", tmp.get("revision"),
		" previous=", FileAccess.file_exists(INDEX + ".previous"),
		" sha_role=", FileAccess.get_sha256(ROLE), " sha_index=", FileAccess.get_sha256(INDEX))
	check(listing.ok and listing.value.characters == [desired] and loaded.ok and session.revision == wanted
		and role.revision == wanted and role == loaded.value.character and session._character(session.state) == image,
		"complete post-image and public roster " + phase)
	check(row == desired, "formal index must match committed role after " + phase)


func _exercise(phase: String) -> void:
	var f := FileAccess.open("user://qd/expected.var", FileAccess.READ)
	if not check(f != null, "copy qd_mixed output first"):
		return
	var ref: Dictionary = f.get_var(false)
	f.close()
	var defs := F.Catalog.new()
	if not check(defs.load_all() and ref.pid != OS.get_process_id(), "fresh cold process"):
		return
	print("QD INDEX case=", phase, " pid=", OS.get_process_id(), " root=", ProjectSettings.globalize_path(ROOT),
		" before index=", _row(INDEX).get("revision"), " tmp=", _row(INDEX + ".tmp").get("revision"),
		" previous=", _row(INDEX + ".previous").get("revision"))
	var account := FileAccess.get_sha256(ROOT + "account.v1")
	var s := Session.new(defs, ROOT)
	if phase == "save":
		var public := s.list_characters()
		if not check(public.ok and public.value.characters == [_row(BASE + "index.v1")] and s.resume(F.ROLE).ok
			and s.revision == 1 and s._character(s.state) == ref.post, "read complete post-image before explicit save"):
			return
		var result := s.save()
		if not check(result.ok and result.value.revision == 2 and not result.value.get("index_pending", false),
				"normal save at next revision"):
			return
		_observe(s, phase, 2, ref.post)
		check(not FileAccess.file_exists(INDEX + ".tmp") and not FileAccess.file_exists(INDEX + ".previous"),
			"no leftover index after normal save")
	elif phase == "saved":
		_observe(s, phase, 2, ref.post)
	else:
		_observe(s, phase, 1, ref.post)
	if not s.state.is_empty():
		var rev := s.revision
		var previous := FileAccess.get_sha256(ROLE)
		var duplicate := s.dispatch("RM", "retreat", ref.args, "qd-retreat")
		check(duplicate.ok and duplicate.value.get("duplicate") == true and s.revision == rev
			and s._character(s.state) == ref.post and FileAccess.get_sha256(ROLE) == previous, "no second receipt or charge")
	check(FileAccess.get_sha256(ROOT + "account.v1") == account, "account unchanged")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if check(args.size() == 1 and args[0] in ["list", "again", "save", "saved"], "list|again|save|saved"):
		_exercise(args[0])
	print("QD_INDEX checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
