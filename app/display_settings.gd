extends RefCounted

const WINDOW_MODES := [
	{"id": "windowed", "label": "窗口模式"},
	{"id": "fullscreen", "label": "无边框全屏"},
	{"id": "exclusive", "label": "独占全屏"},
]

const RESOLUTIONS := [
	{"w": 1280, "h": 720, "tag": "720p · 16:9"},
	{"w": 1280, "h": 800, "tag": "16:10 紧凑"},
	{"w": 1440, "h": 900, "tag": "16:10 标准"},
	{"w": 1600, "h": 900, "tag": "900p · 16:9"},
	{"w": 1600, "h": 1000, "tag": "16:10 高清"},
	{"w": 1920, "h": 1080, "tag": "1080p · 16:9"},
	{"w": 1920, "h": 1200, "tag": "16:10 高清"},
	{"w": 2560, "h": 1440, "tag": "2K · 16:9"},
	{"w": 2560, "h": 1600, "tag": "2.5K · 16:10"},
	{"w": 3840, "h": 2160, "tag": "4K · 16:9"},
]

const ASPECT_MODES := [
	{"id": "expand", "label": "宽屏铺满"},
	{"id": "keep", "label": "原比例 16:10"},
]

const FPS_CAPS := [60, 120, 144, 0]

var window_mode := "windowed" # "windowed" | "fullscreen" | "exclusive"
var resolution := Vector2i(1600, 900)
var aspect_mode := "expand" # "expand" | "keep"
var mobile_render_mode := "viewport" # "viewport" (800p 性能) | "native" (原生高分)
var vsync := true
var fps_cap := 0
var has_saved_display := false


static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


static func is_mobile() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")


func screen_size(root_window: Window = null) -> Vector2i:
	if is_headless():
		return Vector2i(1920, 1080)
	var idx := DisplayServer.window_get_current_screen() if root_window == null else root_window.current_screen
	var sz := DisplayServer.screen_get_size(idx)
	return sz if sz.x > 0 and sz.y > 0 else Vector2i(1920, 1080)


func usable_rect(root_window: Window = null) -> Rect2i:
	if is_headless():
		return Rect2i(Vector2i.ZERO, Vector2i(1920, 1080))
	var idx := DisplayServer.window_get_current_screen() if root_window == null else root_window.current_screen
	var ur := DisplayServer.screen_get_usable_rect(idx)
	if ur.size.x > 0 and ur.size.y > 0:
		return ur
	return Rect2i(Vector2i.ZERO, screen_size(root_window))


func recommended_resolution(root_window: Window = null) -> Vector2i:
	if is_headless():
		return Vector2i(1600, 900)
	var usable := usable_rect(root_window).size
	# Pick the crispest standard HD window that fits cleanly inside the desktop work area
	var candidates := [
		Vector2i(1920, 1080),
		Vector2i(1600, 900),
		Vector2i(1440, 900),
		Vector2i(1280, 720),
	]
	for cand in candidates:
		if cand.x <= usable.x - 24 and cand.y <= usable.y - 48:
			return cand
	return Vector2i(maxi(960, mini(1280, usable.x - 20)), maxi(600, mini(800, usable.y - 48)))


func load_from(config: ConfigFile, root_window: Window = null) -> void:
	has_saved_display = config.has_section("display")
	var raw_mode := str(config.get_value("display", "window_mode", "windowed"))
	window_mode = raw_mode if raw_mode in ["windowed", "fullscreen", "exclusive"] else "windowed"
	var def_res := recommended_resolution(root_window)
	var w := int(config.get_value("display", "width", def_res.x))
	var h := int(config.get_value("display", "height", def_res.y))
	resolution = Vector2i(clampi(w, 960, 7680), clampi(h, 600, 4320))
	var raw_aspect := str(config.get_value("display", "aspect_mode", "expand"))
	aspect_mode = raw_aspect if raw_aspect in ["expand", "keep"] else "expand"
	var raw_mob := str(config.get_value("display", "mobile_render_mode", "viewport"))
	mobile_render_mode = raw_mob if raw_mob in ["viewport", "native"] else "viewport"
	vsync = bool(config.get_value("display", "vsync", true))
	var default_fps := 60 if is_mobile() else 0
	var raw_fps := int(config.get_value("display", "fps_cap", default_fps))
	fps_cap = raw_fps if raw_fps in FPS_CAPS else default_fps


func save_to(config: ConfigFile) -> void:
	config.set_value("display", "window_mode", window_mode)
	config.set_value("display", "width", resolution.x)
	config.set_value("display", "height", resolution.y)
	config.set_value("display", "aspect_mode", aspect_mode)
	config.set_value("display", "mobile_render_mode", mobile_render_mode)
	config.set_value("display", "vsync", vsync)
	config.set_value("display", "fps_cap", fps_cap)
	has_saved_display = true


func reset_default(root_window: Window = null) -> void:
	window_mode = "windowed"
	resolution = recommended_resolution(root_window)
	aspect_mode = "expand"
	mobile_render_mode = "viewport"
	vsync = true
	fps_cap = 60 if is_mobile() else 0
	apply(root_window)


func apply(root_window: Window = null) -> void:
	Engine.max_fps = fps_cap
	if is_headless():
		return
	if root_window != null:
		if is_mobile() and mobile_render_mode == "viewport":
			root_window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		else:
			root_window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		root_window.content_scale_aspect = (
			Window.CONTENT_SCALE_ASPECT_EXPAND if aspect_mode == "expand"
			else Window.CONTENT_SCALE_ASPECT_KEEP
		)
	if is_mobile():
		return
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	)
	var target_mode := DisplayServer.WINDOW_MODE_WINDOWED
	if window_mode == "fullscreen":
		target_mode = DisplayServer.WINDOW_MODE_FULLSCREEN
	elif window_mode == "exclusive":
		target_mode = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN

	if target_mode != DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(target_mode)
		return

	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, false)
	var ur := usable_rect(root_window)
	var eff := Vector2i(
		mini(resolution.x, maxi(960, ur.size.x)),
		mini(resolution.y, maxi(600, ur.size.y - 32))
	)
	DisplayServer.window_set_size(eff)
	var pos := ur.position + (ur.size - eff) / 2
	pos.x = maxi(ur.position.x, pos.x)
	pos.y = maxi(ur.position.y + 28, pos.y)
	DisplayServer.window_set_position(pos)


func toggle_fullscreen(root_window: Window = null) -> String:
	if window_mode == "windowed":
		window_mode = "fullscreen"
	else:
		window_mode = "windowed"
	apply(root_window)
	return "无边框全屏" if window_mode == "fullscreen" else ("窗口模式 %d×%d" % [resolution.x, resolution.y])


func sync_from_window(root_window: Window = null) -> void:
	if is_headless() or root_window == null:
		return
	var cur := DisplayServer.window_get_mode()
	if cur == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		window_mode = "exclusive"
	elif cur == DisplayServer.WINDOW_MODE_FULLSCREEN:
		window_mode = "fullscreen"
	else:
		window_mode = "windowed"
		var ws := DisplayServer.window_get_size()
		if ws.x >= 960 and ws.y >= 600:
			resolution = ws


func handle_action(act: String, root_window: Window = null) -> String:
	if act.begins_with("disp_mode:"):
		if is_mobile():
			return ""
		var m := act.substr(10)
		if m in ["windowed", "fullscreen", "exclusive"]:
			window_mode = m
			apply(root_window)
			return "已切换至 " + mode_label(window_mode)
	elif act.begins_with("disp_res:"):
		if is_mobile():
			return ""
		var parts := act.substr(9).split("x")
		if parts.size() == 2:
			var w := clampi(int(parts[0]), 960, 7680)
			var h := clampi(int(parts[1]), 600, 4320)
			resolution = Vector2i(w, h)
			if window_mode != "windowed":
				window_mode = "windowed"
			apply(root_window)
			return "窗口分辨率已设为 %d×%d" % [w, h]
	elif act.begins_with("disp_aspect:"):
		var a := act.substr(12)
		if a in ["expand", "keep"]:
			aspect_mode = a
			apply(root_window)
			return "画面比例已设为 " + ("宽屏铺满" if a == "expand" else "原比例 16:10")
	elif act.begins_with("disp_mobile_render:"):
		var rm := act.substr(19)
		if rm in ["viewport", "native"]:
			mobile_render_mode = rm
			apply(root_window)
			return "渲染模式 · " + ("性能 800p" if rm == "viewport" else "原生高分")
	elif act == "disp_vsync":
		vsync = not vsync
		apply(root_window)
		return "垂直同步 · " + ("开" if vsync else "关")
	elif act.begins_with("disp_fps:"):
		var f := int(act.substr(9))
		if f in FPS_CAPS:
			fps_cap = f
			apply(root_window)
			return "帧率上限 · " + (("%d FPS" % f) if f > 0 else "无限制")
	elif act == "disp_toggle_fs":
		if is_mobile():
			return ""
		return "已切换至 " + toggle_fullscreen(root_window)
	elif act == "disp_reset":
		reset_default(root_window)
		return "已恢复默认显示设置"
	return ""


func mode_label(m: String = "") -> String:
	var key := window_mode if m.is_empty() else m
	for item in WINDOW_MODES:
		if str(item["id"]) == key:
			return str(item["label"])
	return "窗口模式"


func current_render_size(root_window: Window = null) -> Vector2i:
	if is_headless():
		return resolution
	var sz := DisplayServer.window_get_size()
	return sz if sz.x > 0 and sz.y > 0 else resolution


func summary(root_window: Window = null) -> String:
	var cur := current_render_size(root_window)
	if is_mobile():
		var rlabel := "性能 800p" if mobile_render_mode == "viewport" else "原生高分"
		return "%s · %d×%d" % [rlabel, cur.x, cur.y]
	return "%s · %d×%d" % [mode_label(), cur.x, cur.y]
