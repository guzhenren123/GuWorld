extends SceneTree

const Main = preload("res://app/main.tscn")
var ui
var failures := 0
var capture := false

func _initialize() -> void:
	call_deferred("_test")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _key(key: int) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = key
	ui._input(event)

func _click(point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	ui._input(event)
	event.pressed = false
	ui._input(event)

func _frame(label: String) -> void:
	ui.queue_redraw()
	await process_frame
	await process_frame
	if capture:
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_check(image.save_png("user://ui-"+label+".png") == OK, "capture "+label)

func _test() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	ui = Main.instantiate()
	root.add_child(ui)
	ui.set_physics_process(false)
	ui.save_path = "user://ui-test.tmp"
	await _frame("title")
	_check(ui.buttons.size() >= 9,"title buttons")
	_key(KEY_P)
	_key(KEY_3)
	await _frame("archive")
	_check(ui.archive and ui.archive_mode == "waves","archive")
	_key(KEY_ESCAPE)
	_key(KEY_F2)
	_key(KEY_RIGHT)
	await _frame("guide")
	_check(ui.guide.index == 1,"guide navigation")
	_key(KEY_ESCAPE)
	_key(KEY_F1)
	await _frame("help")
	_key(KEY_ESCAPE)
	await _frame("back")
	_click(Vector2(250,421))
	_check(ui.run != null and ui.run.mode == "route","route card clickable")
	if not ui.run:
		quit(1)
		return
	await _frame("route")
	_key(KEY_2)
	_check(ui.run.phase == "fight" and ui.run.choice == 1,"choose by number")
	ui.run.fight.spawn("leaper",Vector2(-190,30))
	ui.run.fight.spawn("wolf",Vector2(42,0))
	ui.run.fight.spawn("crown",Vector2(225,108))
	for i in 14:
		ui.run.tick(Vector2.ZERO)
	ui.pointer = Vector2(148,304)
	await _frame("battle")
	_key(KEY_ENTER)
	await _frame("pause")
	_check(ui.paused,"pause")
	var saved: Dictionary = ui.run.snapshot()
	_key(KEY_F5)
	_key(KEY_F9)
	await _frame("confirm")
	_key(KEY_ENTER)
	_check(ui.run.snapshot() == saved and ui.paused,"read pause")
	DirAccess.remove_absolute(ui.save_path)
	_key(KEY_R)
	_key(KEY_ENTER)
	_check(ui.run.round_no == 1 and ui.run.phase == "route","restart")
	ui._act("start:short")
	for i in 2:
		ui.run.elapsed = ui.run.duration()-1
		ui._physics_process(1.0/60.0)
	_check(ui.run.phase == "camp","camp reached")
	ui.info = ""
	await _frame("food")
	var camp_state: Dictionary = ui.run.snapshot()
	_key(KEY_P)
	_check(ui.watch != null,"watch from camp")
	ui._physics_process(1.0/60.0)
	_check(ui.watch == null and ui.run.snapshot() == camp_state,"watch isolated")
	ui.info = ""
	await _frame("after_watch")
	_key(KEY_2)
	await _frame("train")
	_click(Vector2(150,385))
	_check(ui.run.fight.aperture.stage == 1,"train click")
	ui.run.fight.aperture.stage = 4
	ui.run.fight.stones = 12
	_key(KEY_3)
	await _frame("forge")
	_click(Vector2(1010,550))
	_check(not ui.camp.proposal.is_empty(),"confirm visible")
	await _frame("preview")
	_key(KEY_ENTER)
	_check(ui.run.forge.history.size() == 1,"single commit")
	_key(KEY_ENTER)
	_check(ui.run.phase == "fight","depart")
	for i in 1600:
		ui.run.tick(Vector2.ZERO)
	await _frame("summary")
	_check(ui.run.result == "defeat","idle defeat")
	_key(KEY_ESCAPE)
	_check(ui.run == null,"back to title")
	print("SCREENS failures=",failures)
	quit(int(failures > 0))
