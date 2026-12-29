extends RefCounted

# 南疆问道 · 闯关模式 HUD、门前交互提示、暂停与结算页

const DUNGEON_STATE = preload("res://rules/dungeon/dungeon_state.gd")
const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")

const GOLD := Color("f3d7a1")
const AQUA := Color("94dcb9")
const HEALTH := Color("e36960")
const ESSENCE := Color("6dcbb0")
const STAMINA := Color("e1ad59")
const TEXT := Color("f4eee0")
const MUTED := Color("c2c4bd")


static func _plate(ui: CanvasItem, rect: Rect2, rim: Color, bg_alpha: float = 0.84) -> void:
	ui.draw_rect(rect, Color(0.05, 0.09, 0.10, bg_alpha), true)
	ui.draw_rect(rect, rim, false, 1.4)


static func _btn(ui: CanvasItem, hits: Array, id: String, rect: Rect2, label: String,
		th, rim: Color, active: bool = false, fsize: int = 12) -> void:
	var fill := Color(rim.r, rim.g, rim.b, 0.24) if active else Color(0.07, 0.12, 0.13, 0.88)
	ui.draw_rect(rect, fill, true)
	ui.draw_rect(rect, rim.lightened(0.2) if active else Color(rim, 0.72), false, 1.5 if active else 1.1)
	th.txt_center(ui, "ui_bold", rect, label, fsize, TEXT if active else Color("e9e3d5"))
	hits.append({"id": id, "rect": rect, "enabled": true})


static func draw_hud(ctrl, ui: CanvasItem, brotato, vp: Vector2, touch_active: bool) -> void:
	var th = brotato.th
	var ds = ctrl.dsim
	var sim = ds.sim
	var st = ds.state
	var hits: Array = ctrl.hits
	var rim := Color(AQUA, 0.78)
	var center := vp.x * 0.5

	# 顶部中央闯关进度条
	var top := Rect2(center - 224.0, 12.0, 448.0, 44.0)
	_plate(ui, top, Color(GOLD, 0.86) if st.room_cleared else rim)
	var arena_name := str(ds.run.arena.get("name", ""))
	var left_txt := "第 %d/%d 章 · %d/%d 房" % [st.chapter, DUNGEON_STATE.MAX_CHAPTERS, st.room, DUNGEON_STATE.ROOMS_PER_CHAPTER]
	th.txt(ui, "ui_bold", top.position + Vector2(14, 19), left_txt, 12, GOLD)
	th.txt(ui, "ui", top.position + Vector2(14, 36), "%s · %s" % [arena_name, str(st.room_info()["name"])], 11, MUTED)

	var mid_txt := "已清 · 请择门" if st.room_cleared else ("剩余敌妖 %d" % ds.remaining_enemies())
	var mid_col := AQUA.lightened(0.15) if st.room_cleared else (HEALTH.lightened(0.2) if ds.remaining_enemies() <= 3 else TEXT)
	th.txt_center(ui, "ui_bold", Rect2(center + 20.0, 12.0, 124.0, 44.0), mid_txt, 14, mid_col)
	th.txt_center(ui, "ui_bold", Rect2(top.end.x - 86.0, 12.0, 78.0, 44.0), "元石 %d" % int(ds.run.gold), 13, GOLD)

	# 右上角快捷按钮
	_btn(ui, hits, "dg_pause", Rect2(vp.x - 88.0, 16.0, 72.0, 34.0), "暂停", th, rim)
	var aim_label := "心念 [M]" if bool(brotato.guigu_mode) else "自发 [M]"
	_btn(ui, hits, "dg_toggle_aim", Rect2(vp.x - 180.0, 16.0, 84.0, 34.0), aim_label, th, rim, bool(brotato.guigu_mode))

	var notice_y := 66.0
	# 章末首领血条
	for e in sim.enemies:
		if bool(e.get("is_boss", false)):
			var bw := 400.0
			var br := Rect2(center - bw * 0.5, notice_y + 18.0, bw, 8.0)
			var ratio := clampf(float(e["hp"]) / maxf(1.0, float(e["max_hp"])), 0.0, 1.0)
			th.txt_center(ui, "ui_bold", Rect2(center - 200.0, notice_y - 2.0, 400.0, 18.0),
				str(e["name"]) + (" · 二阶段" if int(e.get("phase", 1)) >= 2 else ""), 13, TEXT)
			ui.draw_rect(br, Color(0.12, 0.06, 0.06, 0.86), true)
			ui.draw_rect(Rect2(br.position, Vector2(br.size.x * ratio, br.size.y)), HEALTH, true)
			ui.draw_rect(br, Color(GOLD, 0.72), false, 1.0)
			notice_y += 38.0
			break

	# 房内提示横幅
	if float(ds.room_banner_timer) > 0.0 and not str(ds.room_banner).is_empty():
		var banner := Rect2(center - 230.0, notice_y, 460.0, 28.0)
		_plate(ui, banner, Color(rim, 0.65), 0.78)
		th.txt_center(ui, "ui_bold", banner, str(ds.room_banner), 12, TEXT)
		notice_y += 32.0
	if not st.room_cleared and sim.can_unseal_dark_limit():
		_btn(ui, hits, "dg_unseal_dark", Rect2(center - 74.0, notice_y, 148.0, 28.0), "解封暗渡 [R]", th, GOLD, true, 12)
		notice_y += 32.0

	# 左下气血 / 真元 / 耐力条
	if not touch_active:
		var vr := Rect2(18.0, vp.y - 68.0, 260.0, 50.0)
		_plate(ui, vr, Color(rim, 0.68))
		var mhp := maxf(1.0, float(sim.cached_stats.get("max_hp", 15)))
		var ess := float(ds.run.cult.get("zhenyuan", 0.0))
		var cap := maxf(1.0, float(ds.run.cult.get("zuida_zhenyuan", 440.0)))
		var stm := float(sim.stamina)
		_bar(ui, Rect2(vr.position + Vector2(12, 10), Vector2(170, 7)), float(sim.hp) / mhp, HEALTH)
		th.txt(ui, "ui_bold", vr.position + Vector2(190, 17), "%d/%d" % [ceili(sim.hp), roundi(mhp)], 10, TEXT)
		_bar(ui, Rect2(vr.position + Vector2(12, 23), Vector2(170, 6)), ess / cap, ESSENCE)
		th.txt(ui, "ui", vr.position + Vector2(190, 29), "真元", 10, ESSENCE)
		_bar(ui, Rect2(vr.position + Vector2(12, 35), Vector2(170, 5)), stm / 100.0, STAMINA)
		th.txt(ui, "ui", vr.position + Vector2(190, 41), "耐力", 10, STAMINA)

	# 靠近北侧传送门时的交互提示（规则 A：必须按 F 或点击按钮才进门）
	var near_pt: Dictionary = ds.near_portal()
	var has_near: bool = st.room_cleared and not near_pt.is_empty()
	var awaiting_wild: bool = ds.awaiting_wild_gu()
	if awaiting_wild:
		var bar_y := vp.y - (168.0 if touch_active else 92.0)
		_btn(ui, hits, "dg_refine_wild", Rect2(center - 170.0, bar_y, 160.0, 40.0), "[F] 炼化野蛊", th, GOLD, true, 13)
		_btn(ui, hits, "dg_abandon_wild", Rect2(center + 10.0, bar_y, 160.0, 40.0), "放弃并结算", th, HEALTH, false, 13)
	elif has_near:
		var acc := Color(str(near_pt.get("accent", "#94dcb9")))
		var ptxt := "[F] 踏入 · %s（%s）" % [str(near_pt["title"]), str(near_pt["subtitle"])]
		var pw: float = maxf(320.0, float(ptxt.length()) * 13.0 + 40.0)
		var pr := Rect2(center - pw * 0.5, vp.y - (118.0 if touch_active else 88.0), pw, 42.0)
		_plate(ui, pr, acc, 0.92)
		th.txt_center(ui, "ui_bold", pr, ptxt, 14, acc.lightened(0.2))
		hits.append({"id": "dg_enter_portal", "rect": pr, "enabled": true})

	# 安全房奇遇卡片与首章补货
	var ev: Dictionary = ds.active_event()
	if not ev.is_empty():
		var ew := minf(680.0, vp.x - 48.0)
		var ex := center - ew * 0.5
		var ey := vp.y - (280.0 if touch_active else 218.0)
		var er := Rect2(ex, ey, ew, 118.0)
		_plate(ui, er, Color(GOLD, 0.85), 0.92)
		th.txt(ui, "ui_bold", er.position + Vector2(16, 22), "奇遇 · " + str(ev.get("title", "")), 14, GOLD)
		th.txt(ui, "ui", er.position + Vector2(16, 42), str(ev.get("desc", "")), 11, MUTED)
		var choices: Array = ev.get("choices", [])
		var cw := (ew - 32.0 - 16.0) / maxf(1.0, float(choices.size()))
		for ci in range(choices.size()):
			var ch: Dictionary = choices[ci]
			var cr := Rect2(ex + 16.0 + float(ci) * (cw + 8.0), ey + 54.0, cw, 50.0)
			var clabel := "%s（%s）\n%s" % [str(ch.get("label", "")), str(ch.get("cost_desc", "")), str(ch.get("detail", ""))]
			_btn(ui, hits, "dg_event_choice_%d" % ci, cr, clabel, th, GOLD if ci == 0 else rim, false, 11)
	var sup: Dictionary = ds.chapter1_supply()
	if not sup.is_empty():
		var sy := notice_y + 4.0
		var sbtn := "%s · %d元石" % [str(sup["name"]), int(sup["cost"])]
		_btn(ui, hits, "dg_c1_supply", Rect2(center - 130.0, sy, 260.0, 32.0), sbtn, th, GOLD, int(ds.run.gold) >= int(sup["cost"]), 12)

	# 安卓触控右下角大按钮
	if touch_active:
		if not st.room_cleared and ds.WILD_GU.has_fleeing(sim):
			_btn(ui, hits, "dg_refine_wild", Rect2(vp.x - 258, vp.y - 196, 114, 52), "炼野蛊", th, GOLD, true, 14)
		if has_near:
			var pacc := Color(str(near_pt.get("accent", "#94dcb9")))
			_btn(ui, hits, "dg_enter_portal", Rect2(vp.x - 134, vp.y - 196, 114, 52), "进门", th, pacc, true, 15)
		_btn(ui, hits, "dg_dash", Rect2(vp.x - 134, vp.y - 132, 114, 50), "冲刺", th, Color(GOLD, 0.85), false, 14)
		_btn(ui, hits, "dg_right_skill", Rect2(vp.x - 258, vp.y - 132, 114, 50), "主动技", th, Color(AQUA, 0.85), false, 14)


static func _bar(ui: CanvasItem, rect: Rect2, ratio: float, color: Color) -> void:
	ui.draw_rect(rect, Color(0.10, 0.14, 0.15, 0.9), true)
	ui.draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(ratio, 0.0, 1.0), rect.size.y)), color, true)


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
