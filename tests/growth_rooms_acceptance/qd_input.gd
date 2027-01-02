extends SceneTree

const Main = preload("res://app/main.tscn")
const F = preload("res://tests/growth_rooms_fixtures.gd")
const Session = preload("res://rules/growth/integration/session.gd")
const Frame = preload("res://app/growth/integration/frame.gd")
const VP := Vector2(1280, 800)
const FIRST_HINT := "第一房 · 妖兽蛊窟　沿山路往东"
const FIRST_OFFER := "妖兽蛊窟　10 敌 · 猎兽拾元石　向西走入"
var checks := 0
var failures := 0
var desk
var ctrl
var defs
var folder := ""
var capture := "--capture" in OS.get_cmdline_user_args()
var small_window := "--small-window" in OS.get_cmdline_user_args()


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label, " focus=", ctrl.focus if ctrl != null else "setup")
	return ok


func _physical(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.pressed = down
		e.keycode = code
		desk._input(e)


func _move_key(dir: Vector2) -> Key:
	return KEY_A if dir.x < 0 else KEY_D if dir.x > 0 else KEY_W if dir.y < 0 else KEY_S


func _screen_input(e: InputEvent, point: Vector2) -> void:
	var transform := root.get_final_transform()
	e.position = (transform * point).round()
	root.push_input(e.xformed_by(transform.affine_inverse()), true)


func _touch(point: Vector2, down: bool, pointer := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = pointer
	e.pressed = down
	_screen_input(e, point)


func _drag(point: Vector2, pointer: int) -> void:
	var e := InputEventScreenDrag.new()
	e.index = pointer
	_screen_input(e, point)


func _hit_point(action: String) -> Vector2:
	var hits: Array = ctrl.atlas_model.hits if ctrl.focus == "atlas" else desk.buttons
	for h in hits:
		if h.get("enabled", true) and h.action == action:
			return h.rect.get_center()
	check(false, "missing enabled " + action)
	return Vector2.ZERO


func _resume_after_blur() -> void:
	if ctrl.focus == "pause":
		var old: Dictionary = ctrl.session.state
		print("QD FOCUS lost; resume via Esc at t=", old.meta.tick)
		_key(KEY_ESCAPE)
		check(ctrl.focus == "field" and is_same(old, ctrl.session.state), "blur without state change")
