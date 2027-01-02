extends RefCounted

## X keeps a presenter for the opened atlas. Pass character_id and focus=atlas,
## plus the latest preview_fast reply while reviewing. Show the model, forward
## one press to intent(), then present() again even for a local {} action.
## Input: {kind:"click"/"tap", point} in canvas coordinates as in A6, or
## {kind:"key", keycode}. X can use {action:...} from model.hits instead,
## and frame.focus_action for Enter and drawing focus. No frame or nav is cached.
const Knowledge = preload("res://app/growth/atlas/knowledge.gd")
const Sheet = preload("res://app/growth/atlas/sheet.gd")

var _sheet := Sheet.new()
var _character := ""
var _home := 0
var _band := 0
var _section := false
var _zoom := 1
var _site := ""
var _cell := ""
var _hint_page := 0
var _pending := ""
var _loss_page := 0
var _review := 0
var _serial := 0


func _layer(band: int) -> void:
	_band = band
	_section = false
	_zoom = 1
	_site = ""
	_cell = ""
	_pending = ""


func present(frame: Dictionary) -> Dictionary:
	_serial += 1
	var focus := str(frame.get("focus", "atlas"))
	if not frame.get("nav") is Dictionary:
		_home = 0
		_layer(0)
		return {}
	var character := str(frame.get("character_id", frame.get("meta", {}).get("character_id", "")))
	var player := Knowledge.position(frame.get("nav", {}).get("pos"))
	var home := int(player.get("band", 0))
	if character != _character or home != _home or focus == "field":
		_character = character
		_home = home
		_hint_page = 0
		_layer(home)
	if home == 0 or focus not in ["atlas", "modal"]:
		return {}
	var vp := Knowledge.point(frame.get("viewport", [1280, 800]))
	if not vp.is_finite() or vp.x <= 0 or vp.y <= 0:
		return {}
	var m := Knowledge.read(frame, _band, _section)
	if not _pending.is_empty() and _pending not in m.camps:
		# A destination removed during review must not strand the atlas on
		# its now-unknown layer or leave a valid confirmation behind.
		_layer(home)
		if focus == "atlas":
			m = Knowledge.read(frame, _band, _section)
	if focus == "modal" and _pending.is_empty():
		return {}
	if _site not in m.sites:
		_site = ""
	if _cell not in m.cells:
		_cell = ""
	var selection := {}
	if not _site.is_empty():
		var site: Dictionary = m.sites[_site]
		selection = {"site":_site, "pos":site.pos, "label":site.name}
	elif not _cell.is_empty():
		var cell: Dictionary = m.cells[_cell]
		selection = {"cell":_cell, "pos":cell.pos, "label":cell.note if cell.note else "手绘标记"}
	m.merge({"serial":_serial, "viewport":vp, "focus":focus, "zoom":_zoom, "selection":selection,
		"time":float(frame.get("time", 0.0)),
		"hint_page":_hint_page, "focus_action":"", "touch":frame.get("touch", false),
		"preview":{}, "hits":[], "texts":[]})
	if not _pending.is_empty():
		m.preview = _preview(frame.get("preview_fast", {}))
		if frame.get("room_travel", false):
			if not m.preview.ready:
				m.preview.reason = "需踩过目标营地、达到相应房次，且当前不在该营地。"
			elif m.preview.requires_confirmation:
				m.preview.losses.append("保留经验、已得物品与分支；重试不会重复获奖。")
		var review := hash([m.preview, vp])
		if _review != review:
			_loss_page = 0
			_review = review
		m.loss_page = _loss_page
	_sheet.layout(m)
	for hit in m.hits:
		if hit.enabled and hit.action == frame.get("focus_action"):
			m.focus_action = hit.action
			break
	return m


# X returns A8's resolve result (or its value) on frame.preview_fast. Never
# infer permission from combat state, a previous dialog, or a client flag.
func _preview(result: Variant) -> Dictionary:
	var invalid := {"site":_pending, "ready":false}
	if not result is Dictionary or result.get("ok", true) != true:
		return invalid
	var value: Variant = result.get("value", result)
	if not value is Dictionary or value.get("site") != _pending:
		return invalid
	if not value.get("requires_confirmation") is bool or not value.get("losses") is Array:
		return invalid
	for loss in value.losses:
		if not loss is String or loss.strip_edges().is_empty():
			return invalid
	return {"site":_pending, "ready":true, "requires_confirmation":value.requires_confirmation,
		"losses":value.losses.duplicate()}


func draw(canvas: CanvasItem, model: Dictionary, pointer := Vector2.INF, pressed := false) -> void:
	if canvas != null and not model.is_empty() and model.get("serial") == _serial:
		_sheet.draw(canvas, model, pointer, pressed)


func _key(code: int, m: Dictionary) -> String:
	match code:
		KEY_ESCAPE: return "back"
		KEY_ENTER, KEY_KP_ENTER:
			if m.focus_action != "":
				return m.focus_action
			if not m.preview.is_empty():
				return "loss_next" if m.get("more_losses", false) else "confirm"
			return "preview_fast"
		KEY_M: return "mark"
		KEY_HOME: return "home"
		KEY_MINUS, KEY_KP_SUBTRACT: return "zoom_out"
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: return "zoom_in"
		KEY_Q, KEY_E:
			if not m.camps.is_empty():
				var index: int = m.camps.find(_site if _site else m.here)
				if index < 0 and code == KEY_Q:
					index = 0
				return "site:" + m.camps[posmod(index + (-1 if code == KEY_Q else 1), m.camps.size())]
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN:
			var origin: Dictionary = m.selection.get("pos", m.player)
			if origin.band != _band:
				return ""
			var current := Knowledge.cell_at(m, Knowledge.xy(origin))
			if current.is_empty():
				return ""
			var delta: Vector2 = {KEY_LEFT:Vector2.LEFT, KEY_RIGHT:Vector2.RIGHT,
				KEY_UP:Vector2.UP, KEY_DOWN:Vector2.DOWN}[code]
			var tile: Dictionary = m.cells[current]
			return "cell:" + Knowledge.cell_at(m, Knowledge.xy(tile.pos) + delta * tile.size)
	if code >= KEY_1 and code <= KEY_6:
		return "band:" + str(code - KEY_1 + 1)
	return ""


func _pointer(input: Dictionary, m: Dictionary) -> String:
	if input.kind in ["mouse", "click"]:
		match input.get("button_index", MOUSE_BUTTON_LEFT):
			MOUSE_BUTTON_RIGHT: return "back"
			MOUSE_BUTTON_WHEEL_UP: return "zoom_in"
			MOUSE_BUTTON_WHEEL_DOWN: return "zoom_out"
			MOUSE_BUTTON_LEFT: pass
			_: return ""
	elif input.get("index", 0) != 0:
		return ""
	var point := Knowledge.point(input.get("point", input.get("position")))
	if not point.is_finite():
		return ""
	for hit in m.hits:
		if hit.rect.has_point(point):
			return hit.action if hit.enabled else ""
	if not m.preview.is_empty() or not m.chart.has_point(point):
		return ""
	if m.section:
		return "band:" + str(1 + floori((point.y - m.chart.position.y) * 6.0 / m.chart.size.y))
	if m.scale <= 0:
		return ""
	return "cell:" + Knowledge.cell_at(m, (point - m.origin) / m.scale)


# X may dispatch an action from model.hits or a normalized mouse/touch/key
# press. Tab, pause, the outer focus loop and event consumption stay with X.
func intent(input: Dictionary, model: Dictionary) -> Dictionary:
	if model.get("serial") != _serial or input.get("pressed", true) != true or input.get("echo", false):
		return {}
	if input.get("device") == InputEvent.DEVICE_ID_EMULATION or input.get("canceled", false) \
			or input.get("double_click", false) or input.get("double_tap", false) \
			or input.get("handled", false) or input.get("focus", model.focus) != model.focus:
		return {}
	var action := ""
	match input.get("kind", "action"):
		"key":
			if input.get("keycode") is int:
				action = _key(input.keycode, model)
		"touch", "mouse", "click", "tap": action = _pointer(input, model)
		"action": action = str(input.get("action", ""))
	if action == "back":
		if not _pending.is_empty():
			action = "cancel"
		else:
			action = "home" if _section or _zoom > 1 else "close"
	if action.begins_with("cell:") and _pending.is_empty():
		var cell := action.trim_prefix("cell:")
		if cell in model.cells:
			_cell = cell
			_site = ""
			_serial += 1
		return {}
	# Validate even keyboard shortcuts against the *visible* enabled controls.
	for hit in model.hits:
		if hit.enabled and hit.action == action:
			_serial += 1
			return _activate(action, input, model)
	return {}


func _activate(action: String, input: Dictionary, m: Dictionary) -> Dictionary:
	if action.begins_with("site:") or action.begins_with("pin:"):
		var id := action.substr(action.find(":") + 1)
		_layer(m.sites[id].pos.band)
		_site = id
	elif action.begins_with("band:"):
		_layer(action.trim_prefix("band:").to_int())
	elif action == "zoom_out":
		if _zoom == 1:
			_section = true
			_cell = ""
			_site = ""
		else:
			_zoom >>= 1
	elif action == "zoom_in":
		if _section:
			_layer(_band)
		else:
			_zoom *= 2
	elif action == "hint_next":
		_hint_page = (m.hint_page + 1) % m.hint_pages
	elif action == "home" or action == "close":
		_layer(_home)
		if action == "close":
			return {"target":"X", "op":"close_atlas", "args":{}}
	elif action == "mark":
		var label := str(input.get("label", "")).strip_edges()
		if label.is_empty():
			label = m.selection.label
		return {"target":"A8", "op":"mark", "args":{"pos":m.selection.pos.duplicate(), "label":label}}
	elif action == "preview_fast":
		_pending = _site
		_loss_page = 0
		return {"target":"A8", "op":"preview_fast", "args":{"site":_pending}}
	elif action == "loss_next":
		_loss_page += 1
	elif action == "cancel":
		_pending = ""
	elif action == "confirm":
		# A peaceful preview never authorizes a retreat if combat has since
		# started. X rechecks against the live A8 state before committing.
		var args := {"site":_pending, "confirmed":m.preview.requires_confirmation}
		_pending = ""
		return {"target":"A8", "op":"fast", "args":args}
	return {}
