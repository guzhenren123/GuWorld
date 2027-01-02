extends RefCounted

const DISPLAY_SETTINGS = preload("res://app/display_settings.gd")

const JOYSTICK_RADIUS := 72.0
const JOYSTICK_DEADZONE := 10.0
const KNOB_RADIUS := 26.0
const TOUCH_BUTTON_SLOP := 8.0
const MODES: Array[String] = ["auto", "on", "off"]
const MODE_LABELS := {
	"auto": "自动",
	"on": "开启",
	"off": "关闭",
}

var mode := "auto"
var _seen_touch := false
var move_touch_id := -1
var move_origin := Vector2.ZERO
var move_pos := Vector2.ZERO
var move_vec := Vector2.ZERO
var aim_touch_id := -1
var aim_pos := Vector2.INF
var aim_held := false
var button_touches: Dictionary = {}


func is_active() -> bool:
	if mode == "on":
		return true
	if mode == "off":
		return false
	return DISPLAY_SETTINGS.is_mobile() or _seen_touch


func set_mode(new_mode: String) -> String:
	var normalized := new_mode if new_mode in MODES else "auto"
	mode = normalized
	if not is_active():
		reset()
	return str(MODE_LABELS.get(mode, "自动"))


func reset() -> void:
	move_touch_id = -1
	move_origin = Vector2.ZERO
	move_pos = Vector2.ZERO
	move_vec = Vector2.ZERO
	reset_actions()


func reset_actions() -> void:
	aim_touch_id = -1
	aim_pos = Vector2.INF
	aim_held = false
	button_touches.clear()


func load_from(config: ConfigFile) -> void:
	var raw := str(config.get_value("input", "touch_controls", "auto"))
	mode = raw if raw in MODES else "auto"


func save_to(config: ConfigFile) -> void:
	config.set_value("input", "touch_controls", mode)


func handle_event(event: InputEvent, desk, brotato) -> bool:
	var battle_live: bool = desk._battle_active()
	if event is InputEventScreenTouch:
		_seen_touch = true
		if not battle_live:
			if not event.pressed:
				desk.pointer = Vector2(-1.0, -1.0)
				desk.mouse_blocked = false
			return false
	if not is_active() or not battle_live:
		return false

	# Prevent emulated mouse clicks/drags from fighting with multi-touch joystick & aim.
	if (event is InputEventMouseButton or event is InputEventMouseMotion) and event.device == InputEvent.DEVICE_ID_EMULATION:
		return true

	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			var hit_entry := _find_button(desk.buttons, touch.position, brotato)
			if not hit_entry.is_empty():
				button_touches[touch.index] = str(hit_entry.get("action", ""))
				if bool(hit_entry.get("enabled", true)):
					desk._act(str(hit_entry["action"]))
				return true
			var vp: Vector2 = desk.vp_size()
			if touch.position.x < vp.x * 0.48 and move_touch_id == -1:
				move_touch_id = touch.index
				move_origin = Vector2(
					clampf(touch.position.x, 92.0, maxf(92.0, vp.x * 0.42)),
					clampf(touch.position.y, 160.0, maxf(160.0, vp.y - 92.0))
				)
				_update_move(touch.position)
				return true
			if aim_touch_id == -1:
				aim_touch_id = touch.index
				aim_pos = touch.position
				aim_held = true
				return true
			return true
		else:
			if button_touches.has(touch.index):
				button_touches.erase(touch.index)
				return true
			if touch.index == move_touch_id:
				move_touch_id = -1
				move_pos = Vector2.ZERO
				move_vec = Vector2.ZERO
				return true
			if touch.index == aim_touch_id:
				aim_touch_id = -1
				aim_pos = Vector2.INF
				aim_held = false
				return true
			return true

	if event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == move_touch_id:
			_update_move(drag.position)
			return true
		if drag.index == aim_touch_id:
			aim_pos = drag.position
			aim_held = true
			return true
		return true

	return false


func _update_move(pos: Vector2) -> void:
	var delta := pos - move_origin
	var dist := delta.length()
	if dist > JOYSTICK_RADIUS:
		delta = delta.normalized() * JOYSTICK_RADIUS
		dist = JOYSTICK_RADIUS
	move_pos = move_origin + delta
	if dist <= JOYSTICK_DEADZONE:
		move_vec = Vector2.ZERO
	else:
		move_vec = delta / JOYSTICK_RADIUS


func _find_button(buttons: Array, pos: Vector2, brotato) -> Dictionary:
	for entry in buttons:
		if brotato.ui_hit_contains(entry, pos):
			return entry
	for entry in buttons:
		var rect: Rect2 = entry["rect"]
		if rect.grow(TOUCH_BUTTON_SLOP).has_point(pos):
			return entry
	return {}


func draw(ui: CanvasItem, _th, vp: Vector2, rim: Color, show_aim_reticle: bool) -> void:
	var active := move_touch_id != -1
	var center := move_origin if active else Vector2(138.0, vp.y - 138.0)
	var base_alpha := 0.72 if active else 0.40
	var ring_alpha := 0.88 if active else 0.46
	var knob_pos := move_pos if active else center

	# Outer jade/obsidian disc and gilded ring
	ui.draw_circle(center, JOYSTICK_RADIUS, Color(0.05, 0.09, 0.10, base_alpha * 0.65))
	ui.draw_arc(center, JOYSTICK_RADIUS, 0.0, TAU, 48, Color(rim, ring_alpha), 2.2 if active else 1.5, true)
	ui.draw_arc(center, JOYSTICK_RADIUS - 8.0, 0.0, TAU, 36, Color(rim, ring_alpha * 0.35), 1.0, true)

	# Cardinal diamond markers
	for dir in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		var p: Vector2 = center + dir * (JOYSTICK_RADIUS - 14.0)
		var d := PackedVector2Array([
			p + Vector2(0.0, -4.0), p + Vector2(4.0, 0.0),
			p + Vector2(0.0, 4.0), p + Vector2(-4.0, 0.0)
		])
		ui.draw_colored_polygon(d, Color(rim, ring_alpha * (0.95 if active else 0.65)))

	if active and knob_pos.distance_to(center) > 4.0:
		ui.draw_line(center, knob_pos, Color(rim, 0.68), 2.0, true)

	# Inner thumb knob
	ui.draw_circle(knob_pos + Vector2(0.0, 2.0), KNOB_RADIUS, Color(0.0, 0.0, 0.0, 0.32 * base_alpha))
	ui.draw_circle(knob_pos, KNOB_RADIUS, Color(0.09, 0.15, 0.16, 0.86 if active else 0.58))
	ui.draw_arc(knob_pos, KNOB_RADIUS, 0.0, TAU, 32, Color(rim.lightened(0.22 if active else 0.0), ring_alpha), 2.0, true)
	ui.draw_circle(knob_pos, 7.0, Color(rim.lightened(0.18), 0.72 if active else 0.42))

	# Optional right-side aim reticle when actively dragging aim in manual mode
	if show_aim_reticle and aim_held and aim_pos.is_finite():
		var col := Color(Color("f3d7a1"), 0.85)
		ui.draw_arc(aim_pos, 16.0, 0.0, TAU, 24, col, 1.6, true)
		ui.draw_line(aim_pos + Vector2(-22.0, 0.0), aim_pos + Vector2(-9.0, 0.0), col, 1.5, true)
		ui.draw_line(aim_pos + Vector2(9.0, 0.0), aim_pos + Vector2(22.0, 0.0), col, 1.5, true)
		ui.draw_line(aim_pos + Vector2(0.0, -22.0), aim_pos + Vector2(0.0, -9.0), col, 1.5, true)
		ui.draw_line(aim_pos + Vector2(0.0, 9.0), aim_pos + Vector2(0.0, 22.0), col, 1.5, true)
