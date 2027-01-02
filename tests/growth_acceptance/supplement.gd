extends SceneTree

const Adapter = preload("res://tests/growth_acceptance/candidate.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var stage := OS.get_environment("GUWORLD_Q_STAGE")
	var data := OS.get_environment("APPDATA").simplify_path()
	var directory := ProjectSettings.globalize_path("res://tests/growth_acceptance").simplify_path()
	var candidate := OS.get_environment("GUWORLD_Q_CANDIDATE")
	var part := ""
	match stage:
		"break4", "recover4", "break7", "recover7", "break10", "recover10", "break11", "recover11", "store", "replay":
			part = "storage"
		"absent", "prepare", "present", "readback": part = "legacy"
		"routes": part = "routes"
		"raw": part = "raw_origin"
		"battle", "reload": part = "battle"
		"1280x800", "960x600": part = "windows"
	if part.is_empty() or candidate.is_empty() or "--candidate=" + candidate not in OS.get_cmdline_user_args() \
			or data.get_base_dir().get_base_dir() != directory or data.get_file() != "APPDATA" \
			or not data.get_base_dir().get_file().begins_with(".q-extended-") \
			or not OS.get_user_data_dir().simplify_path().begins_with(data + "/") \
			or (part == "windows") == (DisplayServer.get_name() == "headless"):
		quit(2)
		return
	var q := Adapter.new()
	q.tree = self
	q.prefix = "user://" + (stage if part == "windows" else part) + "/"
	DirAccess.make_dir_recursive_absolute(q.prefix)
	print("Q_STAGE ", JSON.stringify({"candidate": candidate, "stage": stage, "pid": OS.get_process_id(),
		"user": OS.get_user_data_dir(), "engine": Engine.get_version_info().string, "display": DisplayServer.get_name()}))
	var script = load("res://tests/growth_acceptance/%s.gd" % part)
	if script == null or not script.can_instantiate():
		quit(2)
		return
	var probe = script.new()
	await probe.measure(q, stage)
	await q._close()
	print("Q_STAGE_END ", stage, " checks=", q.checks, " failures=", q.failures, " skipped=", q.skipped)
	quit(1 if q.failures else (2 if q.skipped or q.checks == 0 else 0))
