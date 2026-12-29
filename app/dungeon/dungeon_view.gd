extends RefCounted

# 南疆问道 · 闯关模式 HUD、沿途交互提示、暂停与结算页

const ART = preload("res://app/dungeon/dungeon_art.gd")
const DUNGEON_STATE = preload("res://rules/dungeon/dungeon_state.gd")
const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")

const GOLD := Color("f3d7a1")
const AQUA := Color("94dcb9")
const HEALTH := Color("e36960")
const ESSENCE := Color("6dcbb0")
const STAMINA := Color("e1ad59")
const TEXT := Color("f4eee0")
const MUTED := Color("c2c4bd")


static func _plate(ui: CanvasItem, rect: Rect2, rim: Color, bg_alpha: float = 0.90) -> void:
	ART.panel(ui, rect, rim, Color(ART.INK, bg_alpha))


static func _btn(ui: CanvasItem, hits: Array, id: String, rect: Rect2, label: String,
		th, rim: Color, active: bool = false, fsize: int = 14) -> void:
	var hover := rect.has_point(ui.get_local_mouse_position())
	var bg := ART.INK.lerp(rim, 0.22 if hover else (0.14 if active else 0.015))
	ART.panel(ui, rect, Color(rim, 1.0 if hover or active else 0.64), Color(bg, 0.96))
	th.txt_center(ui, "ui_bold", rect, label, fsize, rim.lightened(0.22) if active else TEXT)
	hits.append({"id": id, "rect": rect, "enabled": true})


static func _vitals(ui: CanvasItem, th, ds, vp: Vector2) -> void:
	var sim = ds.sim
	var box := Rect2(16, 14, minf(306, vp.x * 0.267), 86)
	_plate(ui, box, Color(GOLD, 0.63))
	var names := ["气血", "真元", "耐力"]
	var colors := [HEALTH, ESSENCE, STAMINA]
	var values := [float(sim.hp), float(ds.run.cult.get("zhenyuan", 0)), float(sim.stamina)]
	var caps := [maxf(1, sim.cached_stats.get("max_hp", 15)), maxf(1, ds.run.cult.get("zuida_zhenyuan", 440)), 100.0]
	for i in 3:
		var p := box.position + Vector2(14, 19 + 24 * i)
		var ink: Color = colors[i]
		th.txt(ui, "ui_bold", p + Vector2(0, 5), names[i], 14, ink.lightened(0.35))
		var track := Rect2(p + Vector2(43, -4), Vector2(box.size.x - 158, 8))
		_bar(ui, track, float(values[i]) / caps[i], ink)
		var label := "%d / %d" % [ceili(values[i]), roundi(caps[i])]
		th.txt_center(ui, "ui_bold", Rect2(track.end + Vector2(5, -15), Vector2(90, 22)), label, 13, TEXT)


static func _progress(ui: CanvasItem, th, ds, vp: Vector2) -> void:
	var st = ds.state
	var center := vp.x * 0.5
	var box := Rect2(center - 212, 14, 424, 75)
	_plate(ui, box, Color(GOLD, 0.72))
	var p := box.position
	var stamp := Rect2(p + Vector2(13, 10), Vector2(50, 54))
	ART.panel(ui, stamp, Color(GOLD, 0.85), Color("933f2f"), 4)
	th.txt_center(ui, "brush", Rect2(stamp.position, Vector2(50, 31)), ["壹", "贰", "叁", "肆"][st.chapter - 1], 23, TEXT)
	th.txt_center(ui, "ui_bold", Rect2(stamp.position + Vector2(0, 29), Vector2(50, 22)), "第%d房" % st.room, 12, TEXT)
	th.txt(ui, "ui_bold", p + Vector2(77, 30), "%s  ·  %s" % [ART.AREAS[st.arena_id], st.room_info().name], 18, TEXT)
	var status := "已清房" if st.room_cleared else ("野蛊逃逸" if ds.awaiting_wild_gu() else "余敌  %d" % ds.remaining_enemies())
	th.txt_center(ui, "ui_bold", Rect2(p + Vector2(315, 8), Vector2(101, 31)), status, 16, AQUA if st.room_cleared else GOLD)
	var a := p + Vector2(83, 52)
	var step := 23
	var count := DUNGEON_STATE.ROOMS_PER_CHAPTER
	ui.draw_line(a, a + Vector2(step * (count - 1), 0), Color("667574"), 1.6)
	for i in range(1, count + 1):
		var current: bool = i == st.room
		var col := GOLD if current else (AQUA if i < st.room else Color("718181"))
		ART.diamond(ui, a, 8.5 if current else 5.0, col)
		if current or i > st.room:
			ART.diamond(ui, a, 4.5 if current else 3.0, Color("8d412d") if current else ART.INK)
		a.x += step
	th.txt_center(ui, "ui_bold", Rect2(p + Vector2(306, 38), Vector2(111, 26)), "元石  %d" % ds.run.gold, 14, GOLD)


static func draw_hud(ctrl, ui: CanvasItem, brotato, vp: Vector2, touch_active: bool) -> void:
	var th = brotato.th
	var ds = ctrl.dsim
	var sim = ds.sim
	var st = ds.state
	var hits: Array = ctrl.hits
	var center := vp.x * 0.5
	_vitals(ui, th, ds, vp)
	_progress(ui, th, ds, vp)
	var width := 97 if touch_active else 104
	var right := vp.x - 16
	_btn(ui, hits, "dg_pause", Rect2(right - 74, 14, 74, 46), "暂停", th, GOLD)
	_btn(ui, hits, "dg_map", Rect2(right - 84 - width, 14, width, 46), "舆图" if touch_active else "舆图 [Tab]", th, GOLD)
	var aim := "心念" if brotato.guigu_mode else "自发"
	_btn(ui, hits, "dg_toggle_aim", Rect2(right - 94 - 2 * width, 14, width, 46), aim if touch_active else aim + " [M]", th, AQUA, brotato.guigu_mode)
	var y := 98.0
	for e in sim.enemies:
		if bool(e.get("is_boss", false)):
			var bp := Rect2(center - 192, y, 384, 48)
			_plate(ui, bp, Color(GOLD, 0.9))
			var text := str(e.name) + ("   ·   二阶段" if int(e.get("phase", 1)) >= 2 else "")
			th.txt_center(ui, "ui_bold", Rect2(bp.position + Vector2(0, 3), Vector2(384, 25)), text, 16, TEXT)
			_bar(ui, Rect2(bp.position + Vector2(14, 30), Vector2(356, 8)), float(e.hp) / maxf(1, e.max_hp), HEALTH)
			y += 56
			break
	var notice := str(ds.room_banner) if ds.room_banner_timer > 0.0 else ""
	if not st.room_cleared and sim.banner_timer > 0.0 and not str(sim.banner_text).is_empty():
		notice = str(sim.banner_text)
	if not notice.is_empty() and st.room_cleared and not ctrl.browsing:
		y = vp.y - (160 if touch_active else 70)
	if not notice.is_empty():
		var w := clampf(notice.length() * 14.0 + 48, 324, 760)
		if st.room_cleared and ctrl.browsing:
			y = vp.y - (321 if touch_active else 289)
			if not ds.active_event().is_empty():
				y -= 66.0
		var banner := Rect2(center - w * 0.5, y, w, 34)
		_plate(ui, banner, Color(GOLD, 0.58))
		th.txt_center(ui, "ui_bold", banner, notice, 14, TEXT)
	if not st.room_cleared and sim.can_unseal_dark_limit():
		_btn(ui, hits, "dg_unseal_dark", Rect2(right - 146, 70, 146, 44), "解封暗渡" if touch_active else "解封暗渡 [R]", th, GOLD, true)
	var overcast: bool = ds.run.cult.get("overcast_enabled", false)
	var above_rank := false
	for weapon in ds.run.weapons:
		if ds.run.get_weapon_gu_rank(weapon) == int(ds.run.cult.zhuanshu) + 1 and not ds.run.can_use_lotus_bridge(weapon):
			above_rank = true
			break
	if above_rank or overcast:
		var toggle := "越阶已开  ·  关闭" if overcast else "越阶强催  ·  ×2.2"
		_btn(ui, hits, "dg_overcast", Rect2(16, 110, 190, 45), toggle if touch_active else toggle + " [X]", th, HEALTH if overcast else GOLD, overcast)
	var by := vp.y - (110 if touch_active else 78)
	if ds.awaiting_wild_gu():
		_btn(ui, hits, "dg_refine_wild", Rect2(center - 176, by, 168, 50), "炼化野蛊" if touch_active else "[F] 炼化野蛊", th, GOLD, true, 16)
		_btn(ui, hits, "dg_abandon_wild", Rect2(center + 8, by, 168, 50), "放弃并结算", th, HEALTH, false, 16)
	elif st.room_cleared:
		_draw_exits(ctrl, ui, th, vp, touch_active, by)
	elif ds.WILD_GU.has_fleeing(sim):
		_btn(ui, hits, "dg_refine_wild", Rect2(center - 94, by, 188, 50), "炼化野蛊" if touch_active else "[F] 炼化野蛊", th, GOLD, true, 16)
	if touch_active:
		_btn(ui, hits, "dg_dash", Rect2(vp.x - 134, vp.y - 132, 114, 50), "冲刺", th, GOLD, false, 15)
		if not st.room_cleared:
			_btn(ui, hits, "dg_right_skill", Rect2(vp.x - 258, vp.y - 132, 114, 50), "主动技", th, AQUA, false, 15)
			_btn(ui, hits, "dg_guard", Rect2(vp.x - 134, vp.y - 194, 114, 50), "护体", th, AQUA, false, 15)
			_btn(ui, hits, "dg_stone", Rect2(vp.x - 258, vp.y - 194, 114, 50), "碎石回元", th, GOLD, false, 15)
			if ds.run.find_role_slot("control") >= 0:
				_btn(ui, hits, "dg_control", Rect2(vp.x - 134, vp.y - 256, 114, 50), "辅蛊", th, AQUA, false, 15)


static func _caption(ui: CanvasItem, th, box: Rect2, title: String, tint: Color, focus: bool) -> void:
	var size := 18 if focus else 16
	for delta in [Vector2(0,2),Vector2(-1,0),Vector2(1,0),Vector2(0,-1)]:
		th.txt_center(ui, "ui_bold", Rect2(box.position + delta, box.size), title, size, Color("101c1c"))
	th.txt_center(ui, "ui_bold", box, title, size, tint)


static func _draw_exits(ctrl, ui: CanvasItem, th, vp: Vector2, touch: bool, y: float) -> void:
	var ds = ctrl.dsim
	var cx := vp.x * 0.5
	var hits: Array = ctrl.hits
	var cam = ctrl.depth_cam
	var player: Vector2 = cam.project(ctrl.motion.player)
	var doors: Array = ds.state.next_portals
	for i in doors.size():
		var door: Dictionary = doors[i]
		var pos: Vector2 = cam.project(door.pos)
		var near: bool = i == ds.near_portal_idx
		var title := ART.destination(door)
		var acc := Color(door.accent).lightened(0.42)
		var width := 174.0
		if near:
			var desc: String = door.subtitle if door.is_next_chapter else ART.PURPOSE[door.room_type]
			title = ("前往 " if touch else "[F] ") + title + "  ·  " + desc
			width = maxf(282.0, title.length() * 18.0 + 32)
		var x := clampf(pos.x, width * 0.5 + 10, vp.x - width * 0.5 - 10)
		var top := pos.y < 106
		if top:
			x = cx + (i - (doors.size()-1) * 0.5) * 202.0
			title = "↑  " + title
		elif pos.x < 0 or pos.x > vp.x:
			continue
		var box := Rect2(x - width * 0.5, 105 if top else pos.y + 10, width, 48)
		if box.intersects(Rect2(player - Vector2(44,93),Vector2(88,115))):
			box.position.y = player.y + 24 if near or pos.y < 170 else pos.y - 70
		_caption(ui, th, box, title, acc, near)
		if near:
			hits.append({"id":"dg_enter_portal", "rect":box.grow(6), "enabled":true})
			hits.append({"id":"dg_enter_portal", "rect":Rect2(pos - Vector2(36, 30), Vector2(72, 60)), "enabled":true})
	if ds.shrine_action().is_empty():
		return
	var forge: bool = ds.can_refine()
	var anchor: Vector2 = cam.project(ds.shrine_position())
	var close: bool = ds.near_shrine()
	var label: String = ds.shrine_action()
	if close:
		if ctrl.browsing:
			label = "收起"
		label = ("轻触 · " if touch else ("[G] " if forge else "[F] ")) + label
	else:
		var delta := anchor - player
		var arrow := ("← " if delta.x < 0 else "→ ") if absf(delta.x) > absf(delta.y) else ("↑ " if delta.y < 0 else "↓ ")
		label = arrow + label
	var box := Rect2(clampf(anchor.x - 110, 12, vp.x - 232), clampf(anchor.y + 16, 161, y - 56), 220, 48)
	if box.intersects(Rect2(player - Vector2(44,93),Vector2(88,115))):
		box.position.y = player.y + 24
	if ctrl.browsing:
		box.position = Vector2(cx - 110, y)
	_caption(ui, th, box, label, GOLD, close)
	if not close:
		return
	hits.append({"id":"dg_forge" if forge else "dg_browse", "rect":box, "enabled":true})
	if not ctrl.browsing:
		hits.append({"id":"dg_forge" if forge else "dg_browse", "rect":Rect2(anchor - Vector2(40, 32), Vector2(80, 64)), "enabled":true})
	if not ctrl.browsing or forge:
		return
	var ev: Dictionary = ds.active_event()
	if not ev.is_empty():
		_draw_event(ui, th, hits, ev, cx, y - 164)
	elif ds.state.room_type == "shop_room":
		var offers: Array = []
		for key in ["mortal", "spirit", "rare"]:
			if ds.run.wave >= ds.run.ext.recipes_full.caravan[key].min_wave:
				offers.append(key)
		var left := 2 - int(ds.run.refinement.get("caravan_buys_wave", 0))
		for i in offers.size():
			var offer: Dictionary = ds.run.ext.recipes_full.caravan[offers[i]]
			var r := Rect2(cx - 102 * offers.size() + 204 * i + 4, y - 122, 196, 48)
			if left > 0:
				_btn(ui, hits, "dg_material:" + offers[i], r, "%s  ·  %d 石  余%d购" % [offer.name, offer.gold, left], th, AQUA, true, 15)
			elif i == 0:
				var sold_out := Rect2(cx - 120, y - 122, 240, 48)
				_plate(ui, sold_out, AQUA)
				th.txt_center(ui, "ui_bold", sold_out, "本房炼材已售罄", 15, MUTED)
	var sup: Dictionary = ds.chapter1_supply()
	if not sup.is_empty():
		var txt := "%s   ·   %d 元石" % [sup.name, sup.cost]
		_btn(ui, hits, "dg_c1_supply", Rect2(cx - 165, y - (225 if not ev.is_empty() else 61), 330, 48), txt, th, GOLD, ds.run.gold >= sup.cost, 16)


static func _draw_event(ui: CanvasItem, th, hits: Array, ev: Dictionary, cx: float, y: float) -> void:
	var box := Rect2(cx - 400, y, 800, 148)
	_plate(ui, box, GOLD, 0.96)
	th.txt(ui, "ui_bold", box.position + Vector2(20, 32), str(ev.title), 19, GOLD)
	th.txt(ui, "ui", box.position + Vector2(223, 31), str(ev.desc), 14, TEXT)
	var w := (box.size.x - 24) / maxi(1, ev.choices.size())
	for i in ev.choices.size():
		var ch: Dictionary = ev.choices[i]
		var r := Rect2(box.position + Vector2(16 + i * w, 47), Vector2(w - 8, 86))
		var tint := GOLD if i == 0 else AQUA
		var bg := ART.INK.lerp(tint, 0.21 if r.has_point(ui.get_local_mouse_position()) else 0.065)
		ART.panel(ui, r, Color(tint, 0.67), bg)
		th.txt_center(ui, "ui_bold", Rect2(r.position + Vector2(0, 5), Vector2(r.size.x, 27)), ch.label, 17, tint)
		th.txt_center(ui, "ui", Rect2(r.position + Vector2(0, 32), Vector2(r.size.x, 22)), ch.cost_desc, 14, TEXT)
		th.txt_center(ui, "ui", Rect2(r.position + Vector2(0, 55), Vector2(r.size.x, 22)), ch.detail, 13, MUTED)
		hits.append({"id": "dg_event_choice_%d" % i, "rect": r, "enabled": true})


static func _bar(ui: CanvasItem, rect: Rect2, ratio: float, color: Color) -> void:
	ui.draw_rect(rect, Color("344544"))
	var amount := Rect2(rect.position, Vector2(rect.size.x * clampf(ratio, 0.0, 1.0), rect.size.y))
	ui.draw_rect(amount, color)
	ui.draw_rect(Rect2(amount.position, Vector2(amount.size.x, 2)), Color(color.lightened(0.38), 0.8))


static func draw_map(ctrl, ui: CanvasItem, brotato, vp: Vector2) -> void:
	var st = ctrl.dsim.state
	var th = brotato.th
	ctrl.hits.clear()
	ui.draw_rect(Rect2(Vector2.ZERO, vp), Color("061618e6"))
	var w := minf(1160.0, vp.x - 76.0)
	var h := minf(w * 0.60, vp.y - 66.0)
	var frame := Rect2((vp - Vector2(w, h)) * 0.5, Vector2(w, h))
	ART.panel(ui, frame.grow(7), Color(GOLD, 0.94), ART.INK, 8)
	if not ui.art.scene(ui, ART.ATLAS, frame, Color("fffcf5")):
		ui.draw_rect(frame, Color("294748"))
	ui.art.fade(ui, Rect2(frame.position, Vector2(w, 150)), Color("071916d6"), Color.TRANSPARENT)
	ui.art.fade(ui, Rect2(frame.end - Vector2(w, 248), Vector2(w, 248)), Color.TRANSPARENT, Color("071b1d"))
	var origin := frame.position
	th.txt(ui, "brush", origin + Vector2(32, 52), "南疆行迹", 34, TEXT)
	th.txt(ui, "ui_bold", origin + Vector2(212, 48), "第 %d 章   ·   %s" % [st.chapter, st.chapter_info().name], 17, GOLD)
	_btn(ui, ctrl.hits, "dg_map_close", Rect2(frame.end.x - 166, origin.y + 19, 144, 44),
		"收起舆图" if brotato.touch_ui_active else "收起   [Tab]", th, GOLD, false, 16)
	var landmarks := [Vector2(0.137, 0.525), Vector2(0.36, 0.345), Vector2(0.603, 0.496), Vector2(0.856, 0.262)]
	var here := int(st.chapter) - 1
	var size := frame.size
	for i in range(1, landmarks.size()):
		var a: Vector2 = origin + size * landmarks[i - 1]
		var b: Vector2 = origin + size * landmarks[i]
		var c := a.lerp(b, 0.48) + Vector2(0, 58.0 if i == 2 else -46.0)
		for k in range(1, 24):
			var t := k / 24.0
			var point := a.lerp(c, t).lerp(c.lerp(b, t), t)
			ui.draw_circle(point, 3.1, Color("162727b0"))
			ui.draw_circle(point, 2.0, GOLD if i <= here else Color("f9f3daab"))
	for i in landmarks.size():
		var p: Vector2 = origin + size * landmarks[i]
		var ink := GOLD if i == here else (AQUA if i < here else Color("d8d6bf"))
		if i == here:
			ui.draw_circle(p, 40, Color(GOLD, 0.18))
			ui.draw_arc(p, 32, 0, TAU, 64, Color(GOLD, 0.85), 1.6, true)
		var radius := 26 if i == here else 21
		ui.draw_circle(p, radius, Color("933e2b") if i == here else Color("0e2426ea"))
		ui.draw_arc(p, radius - 1, 0, TAU, 64, ink, 2.0, true)
		th.txt_center(ui, "brush", Rect2(p - Vector2(25, 25), Vector2(50, 50)), ["壹", "贰", "叁", "肆"][i], 24, TEXT)
		var label := Rect2(p.x - 91, p.y + 36, 182, 58)
		ART.panel(ui, label, Color(ink, 0.85), Color("0b1d20ed"))
		var area: String = "  /  ".join((DUNGEON_STATE.CHAPTERS[i].arenas as Array).map(func(id): return ART.AREAS[id]))
		th.txt_center(ui, "ui_bold", Rect2(label.position + Vector2(0, 4), Vector2(182, 25)), DUNGEON_STATE.CHAPTERS[i].name, 17, ink)
		th.txt_center(ui, "ui", Rect2(label.position + Vector2(0, 30), Vector2(182, 21)), area, 14, TEXT)
	_draw_trail(st, ui, th, frame)


static func _draw_trail(st, ui: CanvasItem, th, frame: Rect2) -> void:
	var strip := Rect2(frame.position.x, frame.end.y - 154, frame.size.x, 154)
	ui.draw_rect(strip, Color("091e20ef"))
	ui.draw_line(strip.position, strip.position + Vector2(strip.size.x, 0), Color(GOLD, 0.8), 1.2)
	var title := "%s   /   第 %d 房    %s" % [ART.AREAS[st.arena_id], st.room, st.room_info().name]
	th.txt(ui, "ui_bold", strip.position + Vector2(27, 29), title, 17, TEXT)
	th.txt(ui, "ui_bold", Vector2(strip.end.x - 166, strip.position.y + 29), "已清   %d / 40   房" % st.rooms_cleared, 16, GOLD)
	var count := DUNGEON_STATE.ROOMS_PER_CHAPTER
	var step := (strip.size.x - 68) / count
	var p := strip.position + Vector2(34 + step * 0.5, 64)
	ui.draw_line(p, p + Vector2((count - 1) * step, 0), Color("546664"), 2)
	if st.room > 1:
		ui.draw_line(p, p + Vector2((st.room - 1) * step, 0), AQUA, 2)
	for i in range(1, count + 1):
		var current: bool = i == st.room
		var color := GOLD if current else (AQUA if i < st.room else Color("8b9a97"))
		var name := "首领" if i == count else "未探"
		if current:
			name = st.room_info().short
		elif i < st.room:
			var previous: String = st.trail.get(str((st.chapter - 1) * count + i), "")
			name = st.room_info(previous).short if not previous.is_empty() else "已过"
		ART.diamond(ui, p, 20 if current else 15, color)
		ART.diamond(ui, p, 17 if current else 13, Color("8c422c") if current else ART.INK)
		th.txt_center(ui, "ui_bold", Rect2(p - Vector2(18, 12), Vector2(36, 24)), str(i), 14, TEXT if current else color)
		th.txt_center(ui, "ui_bold", Rect2(p + Vector2(-35, 20), Vector2(70, 22)), name, 14, color)
		p.x += step
	var msg := "清房后可查看蝶迹去向"
	if not st.next_portals.is_empty():
		var exits := PackedStringArray()
		for door in st.next_portals:
			exits.append(ART.destination(door))
		msg = "蝶迹从左至右     " + "    ·    ".join(exits)
	th.txt_center(ui, "ui_bold", Rect2(strip.position + Vector2(0, 112), Vector2(strip.size.x, 32)), msg, 15, GOLD)


static func draw_pause(ctrl, ui: CanvasItem, brotato, vp: Vector2) -> void:
	var th = brotato.th
	var st = ctrl.dsim.state
	var hits: Array = ctrl.hits
	hits.clear()
	ui.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.015, 0.025, 0.032, 0.65), true)
	var box := Rect2((vp - Vector2(360, 318)) * 0.5, Vector2(360, 318))
	th.panel(ui, box, "bg_card", "border_gold", 1.4)
	th.txt(ui, "brush", box.position + Vector2(24, 40), "南疆问道 · 暂停", 25, th.c("ink_title"))
	th.txt(ui, "ui", box.position + Vector2(24, 64),
		"第 %d/%d 章 · 第 %d/%d 房 · %s" % [st.chapter, DUNGEON_STATE.MAX_CHAPTERS, st.room, DUNGEON_STATE.ROOMS_PER_CHAPTER, str(ctrl.dsim.run.arena.get("name", ""))],
		12, th.c("ink_muted"))
	var x := box.position.x + 24.0
	var y := box.position.y + 88.0
	th.seal_btn(ui, hits, "dg_resume", Rect2(x, y, 312, 42), "重试保存并继续 [Esc]" if ctrl.save_blocked else "继续闯关 [Esc]", true, 14)
	th.tab_btn(ui, hits, "dg_to_hub", Rect2(x, y + 54, 150, 38), "返回青茅大厅", false, true, 13)
	th.tab_btn(ui, hits, "dg_to_title", Rect2(x + 162, y + 54, 150, 38), "返回标题", false, true, 13)
	th.tab_btn(ui, hits, "save", Rect2(x, y + 104, 150, 38), "保存地牢 [F5]", false, true, 13)
	th.tab_btn(ui, hits, "load_dungeon", Rect2(x + 162, y + 104, 150, 38), "读取地牢 [F9]", false, true, 13)
	th.tab_btn(ui, hits, "open_settings", Rect2(x, y + 154, 312, 36), "显示与触控设置 [F10]", false, true, 12)


static func draw_end(ctrl, ui: CanvasItem, brotato, vp: Vector2) -> void:
	var th = brotato.th
	var ds = ctrl.dsim
	var st = ds.state
	var hits: Array = ctrl.hits
	hits.clear()
	th.backdrop(ui, vp)
	var box := Rect2((vp - Vector2(640, 360)) * 0.5, Vector2(640, 360))
	th.panel(ui, box, "bg_card", "border_gold", 1.5)
	var won: bool = (str(ctrl.phase) == "victory")
	th.txt_center(ui, "brush", Rect2(box.position.x, box.position.y + 22, box.size.x, 44),
		"四章尽破 · 问道大成" if won else "身死道消 · 问道折戟", 32, th.c("accent") if won else th.c("cinnabar"))
	th.divider(ui, box.position.x + 32, box.end.x - 32, box.position.y + 74)

	var stats_lines := [
		"抵达进度：第 %d/%d 章 · 第 %d/%d 房（累计清房 %d）" % [st.chapter, DUNGEON_STATE.MAX_CHAPTERS, st.room, DUNGEON_STATE.ROOMS_PER_CHAPTER, st.rooms_cleared],
		"难度与秘境：%s · %s" % [str(DIFFICULTY.profile(ds.run.difficulty_id)["name"]), str(ds.run.arena.get("name", ""))],
		"斩妖战绩：击杀 %d 敌 · 持有元石 %d" % [int(ds.run.kills_total), int(ds.run.gold)],
	]
	for i in range(stats_lines.size()):
		var sr := Rect2(box.position.x + 40, box.position.y + 98 + float(i) * 48, box.size.x - 80, 38)
		th.panel(ui, sr, "bg_sidebar", "border_warm", 1.0)
		th.txt_center(ui, "bold", sr, stats_lines[i], 14, th.c("ink_primary"))

	var status := str(ds.meta_outbox.get("status", ""))
	var summary := "局外战绩待保存 · F5 重试"
	if status == "applied":
		summary = "问道战绩已记入蛊界志（独立于守擂）"
	elif status == "legacy":
		summary = "旧版历史结局 · 不补记局外战绩"
	if ctrl.save_blocked:
		summary = "结算或存档未完成 · 保留当前局 · F5 重试"
	th.txt_center(ui, "body", Rect2(box.position.x + 40, box.position.y + 246, box.size.x - 80, 30), summary, 13, th.c("accent") if status == "applied" and not ctrl.save_blocked else th.c("ink_muted"))
	var bw := (box.size.x - 80.0 - 24.0) / 3.0
	var by := box.end.y - 66.0
	th.seal_btn(ui, hits, "dg_retry", Rect2(box.position.x + 40, by, bw, 44), "再入问道", true, 14)
	th.tab_btn(ui, hits, "dg_to_hub", Rect2(box.position.x + 40 + bw + 12, by, bw, 44), "返回青茅大厅", false, true, 13)
	th.tab_btn(ui, hits, "dg_to_title", Rect2(box.position.x + 40 + (bw + 12) * 2, by, bw, 44), "返回标题", false, true, 13)
