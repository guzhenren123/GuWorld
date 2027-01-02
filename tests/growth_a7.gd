extends SceneTree

const Atlas = preload("res://app/growth/atlas/view.gd")
const ROWS := [
	"#############################################################",
	"###.....####...........###############.......####........####",
	"###.....####.......###.....###########.......####........####",
	"#....W..####..R....###.....+++++++....~~~~~~~####.....A.....#",
	"#..........................+++++++...~~~~~~~~..~~~~~...F....#",
	"#............#####.........#######...~~~#######~~~~~~~~.....#",
	"#......#####.............#########...~~~#####..~~~~~~~~..####",
	"#......###.........##....#########...~~~~~~~~~~~~~~~~~~..####",
	"####...###.....M...#####.###########.~~~~~~~G~~.....~~~..####",
	"####...............#####...+++++++~~~~~~~.~~~~...############",
	"####...........##.....~~~~~+++++++~~~~~~~~~~~~...############",
	"####........#####.....~~~~~#######......~~~~.......+++++....#",
	"########....#####.......############....~~~~######.#####.S..#",
	"########....#####.....v.############.v..~~~~######.#####....#",
	"#############################################################",
]
const NAMES := [
	["", "", "天梯山门", "狐仙福地", "逆雨天台", "", ""],
	["", "峭壁飞栈", "断云高岭", "", "悬瀑崖口", "白骨风梁", "三峰雷池"],
	["西陲盐泽", "商家城", "古驿长坡", "青茅山", "黄龙江", "白骨山", "三叉山"],
	["废弃盐井", "城下暗市", "元石废矿", "石林秘洞", "江底旧渡", "乳泉骨窟", "犬王兽穴"],
	["地下茧海", "", "矿车长廊", "落江眼", "盲鱼深潭", "地底骨海", "三王旧阵"],
	["", "", "地火古炉", "地心泉眼", "冲天水井", "熔骨石闸", ""],
]
const W := "ferry4:5:3"
const CUT := "ferry4:27:3"
const GATE := "ferry4:44:8"
const SECRET := ["ferry4:55:4", "ferry4:57:12", "ferry4:15:8"]
const LOSSES := ["石林挑战 · 额外元石 × 12", "不伤通关 · 隐石蛊线索"]

var atlas := Atlas.new()
var checks := 0
var failures := 0
var canvas := Node2D.new()
var drawing := {}
var draws := 0
var capture := false
var size := Vector2i(960, 600)


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", size, " ", label)


func _pos(band: int, x: int, y: int) -> Dictionary:
	return {"band":band, "x":(x + 0.5) * 64, "y":(y + 0.5) * 64}


func _door(x: int, y: int, dest: String) -> Dictionary:
	return {"from":{"layout":"ferry4", "x":x, "y":y}, "dest":dest}


# Intentionally pass more than a cropped frame: full rows, enemies, secret
# annotations and all sites. Atlas must independently enforce knowledge.
func _frame(full := false) -> Dictionary:
	var camps := ["D3", "D4", "E3"]
	if full:
		camps.append_array(["F3", "B3", "G3", "D1"])
	var sites := {}
	for y in NAMES.size():
		for x in NAMES[y].size():
			var id := "ABCDEFG"[x] + str(y + 1)
			if not NAMES[y][x] or (not full and id not in ["D3", "E3", "D4", "E4", "D5", "E5"]):
				continue
			var pos := _pos(y + 1, (x - 3) * 49 + 5, 3)
			sites[id] = {"id":id, "band":y + 1, "name":NAMES[y][x], "pos":pos}
	var layout := {"id":"ferry4", "band":4, "origin":[0, 0], "cell_size":64, "rows":ROWS.duplicate(),
		"exits":[_door(5, 3, "D3"), _door(54, 3, "E3"), _door(22, 13, "D5"), _door(37, 13, "E5")]}
	var nav := {"site":"D4", "pos":_pos(4, 5, 3), "last_camp":"D4", "seen":{"D4":true, W:true},
		"marks":[{"label":"F 埋点", "pos":_pos(4, 55, 4)}], "ropes":{}}
	return {"viewport":[size.x, size.y], "character_id":"demo-a", "focus":"atlas", "nav":nav,
		"sites":sites, "camps":camps, "links":[
			{"id":"well", "a":"D3", "b":"D4", "kind":"vertical"},
			{"id":"wall", "a":"D4", "b":"E4", "kind":"shortcut"},
			{"id":"bank", "a":"E4", "b":"E3", "kind":"vertical"}],
		"terrain_view":{"revision":0, "layouts":{"ferry4":layout}, "edits":{"ferry4:55:11":"."}},
		"water_view":{"gate":"west", "cells":{"ferry4:40:3":{"wet":true, "charged":true}}},
		"actors":[{"kind":"boss", "id":"monkey_king", "pos":_pos(4, 15, 8)}],
		"hints":[{"kind":"rumor", "site":"E4", "text":"循水声寻旧渡。"},
			{"kind":"room", "site":"E4", "text":"沉船舱"},
			{"kind":"rumor", "site":"E4", "text":"沉船舱"},
			{"kind":"burial", "site":"E4", "text":"F 埋点 55，4"},
			{"kind":"legacy", "site":"E4", "text":"锚下 55,4"},
			{"kind":"legacy", "site":"E4", "text":"锚下 x55 y4"},
			{"kind":"legacy", "site":"E4", "text":{"pos":_pos(4, 55, 4)}},
			{"kind":"gu", "text":"猴王巢", "hidden":true}],
		"actor":{"bag":["鱼鳞蛊"], "gold":22}, "account":{"revision":7, "claimed":[]}}


func _explored() -> Dictionary:
	var f := _frame()
	for id in ["D3", "D5", "E3", "E4", "E5", "well", "bank"]:
		f.nav.seen[id] = true
	for y in ROWS.size():
		for x in ROWS[y].length():
			if ROWS[y][x] in ["M", "S", "F"] or (x >= 51 and y > 10):
				continue
			f.nav.seen["ferry4:%d:%d" % [x, y]] = true
	f.nav.marks.append({"pos":_pos(4, 18, 4), "label":"回程歇脚"})
	f.hints.append_array([{"kind":"missing_gu", "site":"D4", "text":"隐石蛊 · 石林寻宿主"},
		{"kind":"material", "site":"D4", "text":"凡材 ×2"},
		{"kind":"burial", "site":"E4", "pos":_pos(4, 55, 4), "text":"断锚以东，静听潮声。"}])
	return f


func _hit(m: Dictionary, action: String) -> Dictionary:
	for h in m.hits:
		if h.action == action:
			return h
	return {}


func _press(m: Dictionary, action: String, mode := "touch", key := 0) -> Dictionary:
	var hit := _hit(m, action)
	check(hit.get("enabled", false), mode + " enabled: " + action)
	if hit.is_empty():
		return {}
	if mode == "key":
		return atlas.intent({"kind":mode, "keycode":key}, m)
	var p: Vector2 = hit.rect.get_center()
	return atlas.intent({"kind":mode, "point":[p.x, p.y], "pressed":true}, m)


func _local(f: Dictionary, m: Dictionary, action: String, mode := "touch", key := 0) -> Dictionary:
	check(_press(m, action, mode, key).is_empty(), action + " only changes temporary UI")
	return atlas.present(f)


func _shows(m: Dictionary, match_text: String) -> bool:
	for line in m.texts:
		if match_text in line.text:
			return true
	return false


func _bounds(m: Dictionary, label: String) -> void:
	if m.has("compass"):
		check(not m.section and m.chart.encloses(m.compass) and
			not m.cells.values().any(func(cell): return cell.rect.has_area() and cell.rect.intersects(m.compass)) and
			not m.hits.any(func(hit): return hit.rect.intersects(m.compass)), label + " compass only uses blank paper")
	var vp := Rect2(Vector2.ZERO, Vector2(size))
	for i in m.hits.size():
		var h: Dictionary = m.hits[i]
		check(vp.encloses(h.rect) and h.rect.size.x >= 44 and h.rect.size.y >= 44,
			label + " touch target: " + h.action)
		for j in i:
			if h.rect.intersects(m.hits[j].rect.grow(-0.5)):
				check(false, label + " hit overlap: " + h.action + " / " + m.hits[j].action)
	for i in m.texts.size():
		var line: Dictionary = m.texts[i]
		check(vp.encloses(line.rect) and line.bounds.grow(1).encloses(line.rect),
			label + " text bounds: " + line.text)
		for j in i:
			if line.rect.intersects(m.texts[j].rect.grow(-0.5)):
				check(false, label + " text overlap: " + line.text + " / " + m.texts[j].text)
		for h in m.hits:
			if h.rect.intersects(line.rect.grow(-0.5)) and not h.rect.grow(1).encloses(line.rect):
				check(false, label + " text crosses button: " + line.text + " / " + h.action)


func _draw() -> void:
	if not drawing.is_empty():
		atlas.draw(canvas, drawing)
		draws += 1


func _render(m: Dictionary, label: String) -> void:
	_bounds(m, label)
	var before := m.duplicate(true)
	var count := draws
	drawing = m
	canvas.queue_redraw()
	await process_frame
	await process_frame
	if capture:
		canvas.queue_redraw()
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var path := "user://atlas-%d-%dx%d-%s.png" % [OS.get_process_id(), size.x, size.y, label]
		check(image.get_size() == size and image.save_png(path) == OK, "capture: " + label)
		print(ProjectSettings.globalize_path(path))
	check(draws > count and m == before, label + " draw is read-only")
	drawing = {}


func _hidden(m: Dictionary) -> void:
	var dump := var_to_str(m)
	for secret in SECRET + ["沉船舱", "地藏花", "F 埋点", "猴王巢", "monkey_king", "55,4", "55，4", "x55"]:
		check(secret not in dump, "no leaked identifier, mark or text: " + secret)


func _knowledge() -> void:
	var f := _frame()
	var original := f.duplicate(true)
	var m := atlas.present(f)
	check(m.band == 4 and m.zoom == 1 and not m.section and m.player == f.nav.pos, "open at feet")
	check(m.has("compass") and _shows(m, "北") and _shows(m, "1 ×"), "map orientation and magnification")
	check(m.camps == ["D3", "D4", "E3"] and m.sites.size() == 3, "only enabled camps")
	check(m.routes.is_empty() and m.cells.keys() == [W] and m.marks.is_empty(), "no route or layout leak")
	check(m.cells[W].edges == 15 and m.hints.size() == 1 and _shows(m, "循水声")
		and not _shows(m, "分水闸"), "one isolated tile and rumour only")
	_hidden(m)
	await _render(m, "arrival")
	for forged in ["cell:ferry4:55:4", "site:E4", "pin:E4", "mark", "preview_fast", "confirm"]:
		check(atlas.intent({"action":forged}, m).is_empty(), "forged: " + forged)
	m = _local(f, m, "zoom_out", "key", KEY_MINUS)
	check(m.section and m.roads.is_empty() and m.sites.size() == 3, "unknown section")
	_hidden(m)
	m = _local(f, m, "band:6", "key", KEY_6)
	check(m.band == 6 and _shows(m, "尚未踏足") and not m.has("compass"), "unvisited band blank")
	m = _local(f, m, "home", "key", KEY_HOME)
	check(f == original and m.band == 4, "browsing preserves nav / bag / account")
	var crop := f.duplicate(true)
	crop.terrain_view.layouts.ferry4.rows = ["", "", "", "     W"]
	crop.terrain_view.edits = {}
	crop.water_view = {}
	crop.actors = []
	crop.nav.seen["ferry4:5:2"] = true
	var cropped := atlas.present(crop)
	m.erase("serial")
	cropped.erase("serial")
	check(cropped == m, "hidden world data cannot affect projection, outline or hit targets")
	f = _explored()
	original = f.duplicate(true)
	m = atlas.present(f)
	check(m.routes.size() == 2 and m.roads.is_empty(), "known endpoints do not unlock shortcut")
	check(m.cells[W].pos == _pos(4, 5, 3) and _shows(m, "井口 ↑ 地表3") and _shows(m, "↓ 深地5"),
		"exit directions and bands")
	check(m.cells[GATE].note == "分水闸 · 西流" and m.cells["ferry4:40:3"].kind == "charged", "known water")
	check(m.marks.size() == 1 and _shows(m, "回程歇脚"), "restore only known marks")
	check(_shows(m, "缺蛊") and _shows(m, "凡材") and _shows(m, "断锚以东"), "gu, materials, inherited clue")
	check(m.cells[CUT].kind == "fragile" and not m.cells[CUT].gap, "intact wall before")
	_hidden(m)
	await _render(m, "before")
	check(f == original, "redraw did not write back")
	f.terrain_view.revision = 1
	for x in range(27, 34):
		f.terrain_view.edits["ferry4:%d:3" % x] = "."
	f.nav.seen.wall = true
	f.water_view.gate = "down"
	m = atlas.present(f)
	check(m.cells[CUT].gap and m.cells[CUT].rect.has_area() and m.routes.size() == 3, "visible dug passage")
	check(m.cells[GATE].note == "分水闸 · 下泄", "observed gate changed")
	_hidden(m)
	await _render(m, "after")
	m = atlas.present(original)
	check(not m.cells[CUT].gap and m.roads.is_empty(), "restored terrain has no stale gap")
	original.terrain_view.edits["ferry4:27:10"] = "v"
	m = atlas.present(original)
	check(m.cells["ferry4:27:10"].gap and not m.cells[CUT].gap, "independent low opening")
	for key in SECRET:
		f.nav.seen[key] = true
	m = atlas.present(f)
	check(m.cells[SECRET[0]].note != "" and m.cells[SECRET[1]].note == "沉船舱"
		and m.cells[SECRET[2]].note == "猴王巢", "discover by individual cell")
	var b := _frame()
	b.character_id = "demo-b"
	m = atlas.present(b)
	check(m.marks.is_empty() and m.routes.is_empty() and m.cells.keys() == [W], "new save has own knowledge")
	_hidden(m)
	m = atlas.present(f)
	check(m.cells.has(SECRET[0]) and m.marks.size() == 2, "first save knowledge restored")


func _layers() -> void:
	var f := _frame(true)
	var m := atlas.present(f)
	check(m.camps.size() == 7 and m.sites.size() == 7, "full world initially seven camps")
	check(atlas.intent({"kind":"mouse", "button_index":MOUSE_BUTTON_WHEEL_DOWN}, m).is_empty(), "wheel")
	m = atlas.present(f)
	check(m.section and m.sites.size() == 7 and m.roads.is_empty(), "wheel to section")
	_hidden(m)
	_bounds(m, "seven")
	for id in f.sites:
		f.nav.seen[id] = true
	f.nav.seen.well = true
	m = atlas.present(f)
	check(m.sites.size() == 32 and m.roads.size() == 1, "all explored sites, only one known link")
	await _render(m, "section")
	for band in range(1, 7):
		m = _local(f, m, "band:" + str(band), "tap")
		check(not m.section and m.band == band and m.zoom == 1, "touch selects band " + str(band))
		_bounds(m, "plan " + str(band))
		m = _local(f, m, "zoom_out", "click")
	m = _local(f, m, "pin:C5", "mouse")
	check(m.band == 5 and m.selection.site == "C5" and not _hit(m, "preview_fast").enabled,
		"noncamp selection never enables fast travel")
	for id in f.camps:
		m = _local(f, m, "site:" + id, "touch")
		check(m.selection.site == id and m.band == f.sites[id].band, "camp hit " + id)
	m = _local(f, m, "home")
	m = _local(f, m, "zoom_in", "key", KEY_PLUS)
	m = _local(f, m, "zoom_in", "touch")
	check(m.zoom == 4 and not _hit(m, "zoom_in").enabled, "max zoom")
	_bounds(m, "zoom")
	check(atlas.intent({"kind":"mouse", "button_index":MOUSE_BUTTON_RIGHT}, m).is_empty(), "right return")
	m = atlas.present(f)
	check(not m.section and m.band == 4 and m.zoom == 1 and m.selection.is_empty(), "return to player")
	check(atlas.intent({"kind":"key", "keycode":KEY_ESCAPE}, m) == {"target":"X", "op":"close_atlas",
		"args":{}}, "outer close belongs to X")


func _zoom_and_mark() -> void:
	var f := _explored()
	var layout: Dictionary = f.terrain_view.layouts.ferry4
	layout.origin = [-640, 256]
	layout.cell_size = 32
	f.nav.pos = {"band":4, "x":-464.0, "y":368.0}
	f.sites.D4.pos = f.nav.pos
	f.sites.E4.pos = {"band":4, "x":1104.0, "y":368.0}
	f.nav.marks = []
	var m := atlas.present(f)
	m = _local(f, m, "zoom_in", "mouse")
	m = _local(f, m, "zoom_in", "mouse")
	var hit: Rect2 = m.cells["ferry4:6:3"].rect
	check(hit.size.x >= 44 and hit.size.y >= 44, "zoomed individual tile has a full touch target")
	check(atlas.intent({"kind":"tap", "point":hit.get_center()}, m).is_empty(), "select shifted tile")
	m = atlas.present(f)
	var mark := atlas.intent({"action":"mark", "label":"  井东  "}, m)
	check(mark == {"target":"A8", "op":"mark", "args":{"pos":{"band":4, "x":-432.0, "y":368.0},
		"label":"井东"}}, "shifted origin, custom label and grid size")
	m = atlas.present(f)
	await _render(m, "zoom")
	_local(f, m, "home")


func _preview(f: Dictionary, battle: bool) -> Dictionary:
	f.focus = "modal"
	f.preview_fast = {"ok":true, "value":{"site":"E3", "requires_confirmation":battle,
		"losses":LOSSES.duplicate() if battle else []}, "patch":{}, "events":[]}
	return atlas.present(f)


func _inputs(mode: String) -> void:
	var f := _explored()
	var original := f.duplicate(true)
	var m := atlas.present(f)
	var point: Vector2 = m.cells["ferry4:6:3"].rect.get_center()
	var select := {"kind":mode, "position":point, "keycode":KEY_RIGHT}
	check(atlas.intent(select, m).is_empty(), mode + " local select")
	m = atlas.present(f)
	check(_press(m, "mark", mode, KEY_M) == {"target":"A8", "op":"mark",
		"args":{"pos":_pos(4, 6, 3), "label":"手绘标记"}}, mode + " cell mark in world units")
	check(atlas.intent({"action":"mark"}, m).is_empty(), "duplicate submit blocked")
	m = atlas.present(f)
	m = _local(f, m, "site:E3", mode, KEY_E)
	check(_press(m, "mark", mode, KEY_M) == {"target":"A8", "op":"mark",
		"args":{"pos":f.sites.E3.pos, "label":"黄龙江"}}, mode + " camp mark")
	m = atlas.present(f)
	for scenario in ["peace", "cancel", "battle"]:
		var req := _press(m, "preview_fast", mode, KEY_ENTER)
		check(req == {"target":"A8", "op":"preview_fast", "args":{"site":"E3"}}, mode + " preview")
		check(atlas.intent({"action":"confirm"}, m).is_empty(), "stale pre-preview frame")
		m = _preview(f, scenario != "peace")
		check(m.preview.ready and m.hits.size() == 2, "modal blocks atlas actions")
		check(atlas.intent({"action":"mark"}, m).is_empty(), "no mark through modal")
		if scenario != "peace":
			check(_shows(m, LOSSES[0]) and _shows(m, LOSSES[1]), mode + " see both losses before fast")
		if mode == "touch" and scenario != "cancel":
			await _render(m, scenario)
		if scenario == "cancel":
			check(_press(m, "cancel", mode, KEY_ESCAPE).is_empty(), mode + " cancel emits nothing")
		else:
			var fast := _press(m, "confirm", mode, KEY_ENTER)
			check(fast == {"target":"A8", "op":"fast", "args":{"site":"E3",
				"confirmed":scenario == "battle"}}, mode + " " + scenario + " confirmed")
		check(atlas.intent({"action":"confirm"}, m).is_empty(), "no stale confirmation")
		f.erase("preview_fast")
		f.focus = "atlas"
		check(f == original, "preview and intents preserve nav / bag / account")
		m = atlas.present(f)
		check(m.preview.is_empty(), "dialog closed")
	_local(f, m, "home")


func _safety() -> void:
	var f := _frame()
	var m := atlas.present(f)
	var p: Vector2 = _hit(m, "site:E3").rect.get_center()
	for input in [{"kind":"tap", "point":p, "index":1}, {"kind":"click", "point":p, "canceled":true},
			{"kind":"mouse", "point":p, "device":InputEvent.DEVICE_ID_EMULATION},
			{"kind":"click", "point":p, "double_click":true}, {"kind":"tap", "point":p, "double_tap":true},
			{"kind":"key", "keycode":KEY_E, "echo":true}, {"kind":"key", "keycode":KEY_TAB},
			{"kind":"touch", "point":p, "pressed":false}, {"kind":"tap", "point":p, "handled":true},
			{"kind":"tap", "point":p, "focus":"field"}, {"kind":"tap", "point":[INF, 0]},
			{"kind":"mouse", "point":["bad", 1]}, {"kind":"key", "keycode":null}, {}]:
		check(atlas.intent(input, m).is_empty(), "ignore invalid or consumed input")
	m = atlas.present(f)
	check(m.selection.is_empty(), "no side effects of ignored actions")
	f.focus_action = "site:E3"
	m = _local(f, atlas.present(f), "site:E3", "key", KEY_ENTER)
	f.erase("focus_action")
	check(m.selection.site == "E3", "activate X-focused button")
	_press(m, "preview_fast")
	for reply in [{}, {"ok":false}, {"site":"D3", "losses":[], "requires_confirmation":true},
			{"site":"E3", "requires_confirmation":true, "losses":[1]}]:
		f.preview_fast = reply
		m = atlas.present(f)
		check(not m.preview.ready and atlas.intent({"action":"confirm"}, m).is_empty(), "invalid preview")
	f.preview_fast = {"site":"E3", "requires_confirmation":true, "losses":[
		"很长的一项奖励".repeat(16), "第二项", "第三项", "第四项", "最后一项"]}
	m = atlas.present(f)
	_bounds(m, "wrapped losses")
	check(m.more_losses and atlas.intent({"action":"confirm"}, m).is_empty(), "cannot skip loss pages")
	m = _local(f, m, "loss_next")
	f.preview_fast.losses[0] = "更改后的额外奖励"
	m = atlas.present(f)
	check(m.loss_page == 0 and _shows(m, "更改后的额外奖励"), "refresh review after losses change")
	m = _local(f, m, "loss_next", "key", KEY_ENTER)
	check(_shows(m, "最后一项") and _hit(m, "confirm").enabled, "final loss shown")
	var b := _frame()
	b.character_id = "demo-b"
	b.nav.marks = []
	b.preview_fast = f.preview_fast
	var next := atlas.present(b)
	check(next.selection.is_empty() and next.preview.is_empty() and next.band == 4, "switch saves resets UI")
	check(atlas.intent({"action":"confirm"}, m).is_empty(), "discard previous character model")
	b.focus = "field"
	check(atlas.present(b).is_empty(), "closed in field")
	b.focus = "modal"
	check(atlas.present(b).is_empty(), "unrelated modal stays with X")
	check(atlas.present({}).is_empty(), "missing nav")
	f.nav.pos.x = NAN
	check(atlas.present(f).is_empty(), "bad player position")
	f.nav.pos = _pos(4, 5, 3)
	f.viewport = [0, -1]
	check(atlas.present(f).is_empty(), "bad viewport")


func _transitions() -> void:
	var f := _frame()
	f.hints.append({"kind":"material", "text":"凡材 x2，元石 22"})
	f.hints.append({"kind":"rumor", "text":"群山之间，逆雨而行。".repeat(8) + "九霄尽头"})
	var m := atlas.present(f)
	check(m.hint_pages > 1 and _shows(m, "凡材 x2"), "long rumours do not displace materials")
	for i in range(1, m.hint_pages):
		m = _local(f, m, "hint_next")
		_bounds(m, "hint page " + str(i + 1))
	check(_shows(m, "九霄尽头"), "last rumour page reachable")
	m = _local(f, m, "site:E3")
	_press(m, "preview_fast")
	m = _preview(f, true)
	check(atlas.intent({"kind":"mouse", "button_index":MOUSE_BUTTON_RIGHT}, m).is_empty(), "right cancel")
	f.focus = "atlas"
	m = atlas.present(f)
	check(m.preview.is_empty() and m.selection.get("site") == "E3", "modal returns to same map")
	check(atlas.intent({"kind":"key", "keycode":KEY_ESCAPE}, m).get("op") == "close_atlas",
		"second back returns control to X")
	m = _local(f, atlas.present(f), "site:E3")
	_press(m, "preview_fast")
	var old := _preview(f, true)
	f.camps.erase("E3")
	check(atlas.present(f).is_empty(), "removed target invalidates modal")
	check(atlas.intent({"action":"confirm"}, old).is_empty(), "removed camp cannot be confirmed")
	f.focus = "atlas"
	m = atlas.present(f)
	check(m.band == m.player.band and m.selection.is_empty() and _hit(m, "site:E3").is_empty(),
		"removed destination returns to the player's band")
	_press(m, "close")


func _scaled_window() -> void:
	# Project defaults stretch a 1280×800 logical canvas into a 960×600 window.
	# Feed canvas-local positions as main.gd would after the event transform.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_size = Vector2i(1280, 800)
	size = Vector2i(960, 600)
	root.size = size
	await process_frame
	await process_frame
	var vp := canvas.get_viewport_rect().size
	check(vp.is_equal_approx(Vector2(1280, 800)), "project logical canvas")
	var scale := root.get_stretch_transform()
	check((scale * vp).is_equal_approx(Vector2(size)), "actual window stretch")
	var f := _frame(true)
	f.viewport = vp
	var m := atlas.present(f)
	for action in ["site:E3", "preview_fast", "cancel"]:
		var h := _hit(m, action)
		check(h.get("enabled", false), action + " available at physical 960×600")
		if h.is_empty():
			return
		var box: Rect2 = scale * h.rect
		check(box.size.x >= 44 and box.size.y >= 44, action + " physical target")
		var ev := InputEventScreenTouch.new()
		ev.position = box.get_center().round()
		ev.pressed = true
		var local := ev.xformed_by(scale.affine_inverse()) as InputEventScreenTouch
		var result := atlas.intent({"kind":"tap", "point":local.position, "index":local.index,
			"pressed":local.pressed, "device":local.device}, m)
		if action == "preview_fast":
			check(result == {"target":"A8", "op":"preview_fast", "args":{"site":"E3"}}, "scaled preview")
			f.preview_fast = {"site":"E3", "requires_confirmation":true, "losses":LOSSES}
		else:
			check(result.is_empty(), "scaled local selection or cancel")
		m = atlas.present(f)
		check(m.selection.get("site") == "E3" and m.preview.is_empty() == (action != "preview_fast"),
			"scaled touch " + action)


func _run() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.add_child(canvas)
	canvas.draw.connect(_draw)
	for vp in [Vector2i(960, 600), Vector2i(1280, 800)]:
		size = vp
		root.size = size
		await process_frame
		await _knowledge()
		await _layers()
		await _zoom_and_mark()
		for mode in ["mouse", "key", "touch"]:
			await _inputs(mode)
		_safety()
		_transitions()
	if capture:
		await _scaled_window()
	print("growth_a7 checks=%d failures=%d draws=%d capture=%s" % [checks, failures, draws, capture])
	quit(0 if failures == 0 else 1)
