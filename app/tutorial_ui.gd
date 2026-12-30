extends RefCounted

var tutorial_open := false
var chapter_idx := 0
var theme_picker_open := false
var settings_open := false


func handle_action(act: String, th, ext) -> bool:
	if act == "tut_close":
		tutorial_open = false
		return true
	if act == "theme_close":
		theme_picker_open = false
		return true
	if act == "settings_close":
		settings_open = false
		return true
	if act == "open_settings":
		tutorial_open = false
		theme_picker_open = false
		settings_open = true
		return true
	if act == "open_theme_from_settings":
		settings_open = false
		theme_picker_open = true
		return true
	if act.begins_with("tut_ch:"):
		var idx := int(act.substr(7))
		var chs: Array = ext.tutorial
		chapter_idx = clampi(idx, 0, maxi(0, chs.size() - 1))
		return true
	if act.begins_with("theme_preset:"):
		th.set_preset(act.substr(13))
		return true
	if act == "theme_reset":
		th.reset_default()
		return true
	return false


func draw_tutorial(ui: CanvasItem, th, ext, hits: Array, vp: Vector2) -> void:
	if not tutorial_open:
		return
	var chapters: Array = ext.tutorial
	if chapters.is_empty():
		return
	chapter_idx = clampi(chapter_idx, 0, chapters.size() - 1)
	var chapter: Dictionary = chapters[chapter_idx]
	ui.draw_rect(Rect2(Vector2.ZERO, vp), Color("021719af"))
	var size := Vector2(minf(1240, vp.x - 28), minf(768, vp.y - 22))
	var book: Dictionary = th.draw_book_folio(ui, Rect2((vp - size) * 0.5, size))
	var left: Rect2 = book.left
	var right: Rect2 = book.right
	var scenes := ["qingmao", "white_bone", "furnace", "hu_immortal", "sancha", "huanglong", "market"]
	var banner := Rect2(left.position + Vector2(10, 5), Vector2(left.size.x - 20, 110))
	th.landscape_band(ui, ui.art, banner, scenes[chapter_idx % scenes.size()], "蛊师修行手册", "点选章节翻阅   ·   F1 或 Esc 合卷")
	var step := (left.size.y - 292) / chapters.size()
	for i in chapters.size():
		var row := Rect2(banner.position.x, banner.end.y + 15 + step * i, banner.size.x, step - 7)
		th.tab_btn(ui, hits, "tut_ch:%d" % i, row, chapters[i].nav, i == chapter_idx, true, 15)
	var notes := [["操作", chapter.controls], ["贴士", chapter.tip]]
	for i in notes.size():
		var note := Rect2(banner.position.x, left.end.y - 153 + i * 76, banner.size.x, 69)
		th.panel(ui, note, "bg_sidebar", "border_warm", 1.0)
		th.txt(ui, "ui_bold", note.position + Vector2(12, 25), notes[i][0], 14, th.c("accent"))
		th.draw_wrapped(ui, "ui", note.position + Vector2(58, 23), note.size.x - 70, notes[i][1], 13, th.c("ink_primary"), 18, 3)

	var x := right.position.x + 15
	var width := right.size.x - 30
	th.txt(ui, "ui_bold", Vector2(x, right.position.y + 28), "第 %d 章    /    共 %d 章" % [chapter_idx + 1, chapters.size()], 14, th.c("accent"))
	th.seal_btn(ui, hits, "tut_close", Rect2(right.end.x - 128, right.position.y + 3, 115, 36), "合卷 [Esc]", true, 14)
	th.txt(ui, "brush", Vector2(x, right.position.y + 77), chapter.title, 23, th.c("ink_title"))
	th.txt(ui, "ui_bold", Vector2(x, right.position.y + 103), chapter.subtitle, 14, th.c("accent"))
	th.divider(ui, x, x + width, right.position.y + 119, false)
	var y: float = th.draw_wrapped(ui, "ui", Vector2(x, right.position.y + 146), width, chapter.summary, 14, th.c("ink_primary"), 19)
	for section in chapter.sections:
		y += 13.0
		ui.art.diamond(ui, Vector2(x + 6, y - 5), 4.5, th.c("accent"), true)
		th.txt(ui, "bold", Vector2(x + 20, y), section.heading, 16, th.c("ink_title"))
		y = th.draw_wrapped(ui, "ui", Vector2(x, y + 23), width, section.body, 14, th.c("ink_primary"), 19)


func draw_theme_picker(ui: CanvasItem, th, hits: Array, vp: Vector2) -> void:
	if not theme_picker_open:
		return
	ui.draw_rect(Rect2(Vector2.ZERO, vp), Color("061d23ac"))
	var size := Vector2(1100, 412)
	var box := Rect2(((vp - size) * 0.5).floor(), size)
	th.panel(ui, box, "bg_card", "border_gold", 1.5)
	th.landscape_band(ui, ui.art, Rect2(box.position, Vector2(box.size.x, 87)),
		"huanglong", "界面配色", "选择下方样式，立即预览并保存。")
	var cur_p: String = str(th.config.get("preset", th.DEFAULT_PRESET))
	var count := maxi(1, th.order.size())
	var bw := (box.size.x - 48.0 - 12.0 * (count - 1)) / count
	for i in th.order.size():
		var pid := str(th.order[i])
		var r := Rect2(box.position + Vector2(24 + i * (bw + 12), 112), Vector2(bw, 210))
		var info: Dictionary = th.presets.get(pid, {})
		var paper := Color.html(str(info.get("bg_paper", "#f3ecdc")))
		var card := Color.html(str(info.get("bg_card", "#faf6ec")))
		var gold := Color.html(str(info.get("border_gold", "#b59049")))
		var accent := Color.html(str(info.get("accent", "#2f8f6e")))
		var ink := Color.html(str(info.get("ink_primary", "#2b2318")))
		var selected := pid == cur_p
		var hot := "pointer" in ui and r.has_point(ui.pointer)
		var edge := accent if selected or hot else gold
		ui.draw_rect(r, paper)
		ui.draw_rect(r, edge, false, 3.0 if selected else 1.5)
		var sample := Rect2(r.position + Vector2(10, 10), Vector2(bw - 20, 106))
		ui.draw_rect(sample, card)
		ui.art.landscape(ui, "qingmao", sample)
		ui.art.fade(ui, sample, Color(paper, 0.04), Color(paper, 0.95))
		ui.draw_rect(sample, gold, false, 1)
		th.txt_center(ui, "brush", Rect2(r.position + Vector2(6, 119), Vector2(bw - 12, 36)),
			str(info.get("label", pid)), 19, ink)
		var button := Rect2(r.position + Vector2(20, 160), Vector2(bw - 40, 34))
		th.plaque(ui, button, accent if selected or hot else card, edge)
		var on_accent := Color("142220") if accent.get_luminance() > 0.38 else Color("fff8e9")
		th.txt_center(ui, "ui_bold", button, "当前启用" if selected else "选用", 14, on_accent if selected or hot else ink)
		hits.append({"id": "theme_preset:%s" % pid, "rect": r, "enabled": true})
	var fy := box.end.y - 63.0
	th.tab_btn(ui, hits, "theme_reset", Rect2(box.position.x + 24, fy, 150, 40), "恢复默认", false, true, 14)
	th.seal_btn(ui, hits, "theme_close", Rect2(box.end.x - 174, fy, 150, 40), "完成 [Esc]", true, 15)


func draw_settings(ui: CanvasItem, th, disp, detail: int, detail_names: Array, show_fx: bool,
		hud_layout: int, hits: Array, vp: Vector2) -> void:
	if not settings_open or disp == null:
		return
	ui.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.05, 0.04, 0.03, 0.58), true)
	var size := Vector2(minf(1116.0, vp.x - 44.0), minf(718.0, vp.y - 24.0))
	var box := Rect2(((vp - size) * 0.5).floor(), size)
	th.panel(ui, box, "bg_card", "border_gold", 1.5)
	var pad := 25.0
	var inner_w := box.size.x - pad * 2.0
	var x0 := box.position.x + pad
	var y := box.position.y + 106.0
	var root_win: Window = ui.get_window()
	var scr: Vector2i = disp.screen_size(root_win)
	var cur_sz: Vector2i = disp.current_render_size(root_win)
	var rec_sz: Vector2i = disp.recommended_resolution(root_win)
	var info := "显示器 %d × %d    ·    当前渲染 %d × %d" % [scr.x, scr.y, cur_sz.x, cur_sz.y]
	th.landscape_band(ui, ui.art, Rect2(box.position, Vector2(box.size.x, 84)), "white_bone", "画面与显示设置", info)
	th.btn(ui, hits, "settings_close", Rect2(box.end.x - pad - 130, box.position.y + 22, 130, 40), "关闭 [Esc]", false, true, false, 14)

	var is_mob: bool = disp.is_mobile()
	var touch_mode := "auto"
	if "touch_controls" in ui and ui.touch_controls != null:
		touch_mode = str(ui.touch_controls.mode)
	var aim_guigu: bool = bool(ui.brotato.guigu_mode) if ("brotato" in ui and ui.brotato != null) else true

	if is_mob:
		# Mobile: Replace desktop Window Mode & Resolution grid with Touch & Control card
		var mc := Rect2(x0, y, inner_w, 248.0)
		th.panel(ui, mc, "bg_sidebar", "border_gold", 1.2)
		ui.draw_rect(Rect2(mc.position.x + 1, mc.position.y + 1, mc.size.x - 2, 3.0), th.c("accent"), true)
		th.txt(ui, "bold", mc.position + Vector2(18, 28), "安卓触控与操控设置", 15, th.c("ink_title"))
		th.txt(ui, "ui", mc.position + Vector2(18, 52), "系统返回键可关闭弹窗 / 暂停战斗；切后台时自动暂停并保存当前进度。", 12, th.c("ink_muted"))
		var mx0 := mc.position.x + 18.0
		var mw_in := mc.size.x - 36.0
		var my := mc.position.y + 72.0
		th.txt(ui, "bold", Vector2(mx0, my + 24), "虚拟摇杆", 13, th.c("ink_primary"))
		var tm_opts := [["auto", "自动（触控时开启）"], ["on", "始终开启"], ["off", "关闭"]]
		var tm_w := (mw_in - 92.0 - 16.0) / 3.0
		for ti in range(tm_opts.size()):
			var tid := str(tm_opts[ti][0])
			var tsel := (touch_mode == tid)
			th.btn(ui, hits, "set_touch_mode:%s" % tid, Rect2(mx0 + 92.0 + float(ti) * (tm_w + 8.0), my, tm_w, 40.0),
				str(tm_opts[ti][1]), tsel, true, tsel, 13)
		my += 58.0
		th.txt(ui, "bold", Vector2(mx0, my + 24), "默认御蛊", 13, th.c("ink_primary"))
		var aim_w := (mw_in - 92.0 - 12.0) * 0.5
		th.btn(ui, hits, "hud_aim", Rect2(mx0 + 92.0, my, aim_w, 40.0),
			"自发御蛊（推荐触控）" + ("  ✓" if not aim_guigu else ""), not aim_guigu, true, not aim_guigu, 13)
		th.btn(ui, hits, "hud_aim", Rect2(mx0 + 92.0 + aim_w + 12.0, my, aim_w, 40.0),
			"心念御蛊（右半屏瞄准）" + ("  ✓" if aim_guigu else ""), aim_guigu, true, aim_guigu, 13)
		my += 52.0
		th.txt(ui, "bold", Vector2(mx0, my + 24), "渲染模式", 13, th.c("ink_primary"))
		var r_sel_vp: bool = (str(disp.mobile_render_mode) == "viewport")
		th.btn(ui, hits, "disp_mobile_render:viewport", Rect2(mx0 + 92.0, my, aim_w, 38.0),
			"性能 800p（省电稳帧）" + ("  ✓" if r_sel_vp else ""), r_sel_vp, true, r_sel_vp, 13)
		th.btn(ui, hits, "disp_mobile_render:native", Rect2(mx0 + 92.0 + aim_w + 12.0, my, aim_w, 38.0),
			"原生高分（画面更锐）" + ("  ✓" if not r_sel_vp else ""), not r_sel_vp, true, not r_sel_vp, 13)
		my += 48.0
		th.txt(ui, "ui", Vector2(mx0, my + 10), "提示：非战斗界面全部支持单指点选；战斗中左手拖动摇杆走位，右手点击技能与炼化。", 13, th.c("ink_muted"))
		y += 248.0 + 16.0
	else:
		# Section 1: Window Mode
		th.txt(ui, "bold", Vector2(x0, y + 12), "显示模式", 14, th.c("ink_title"))
		th.txt(ui, "ui", Vector2(x0 + 78, y + 12), "快捷键 F11 或 Alt+Enter 可在任意界面一键切换全屏 / 窗口", 13, th.c("ink_muted"))
		y += 26.0
		var m_gap := 12.0
		var m_w := (inner_w - m_gap * 2.0) / 3.0
		for mi in range(disp.WINDOW_MODES.size()):
			var m_item: Dictionary = disp.WINDOW_MODES[mi]
			var mid := str(m_item["id"])
			var active: bool = (str(disp.window_mode) == mid)
			var mr := Rect2(x0 + float(mi) * (m_w + m_gap), y, m_w, 42.0)
			th.btn(ui, hits, "disp_mode:%s" % mid, mr, str(m_item["label"]) + ("  ✓" if active else ""), active, true, active, 14)
			if active:
				th.corner_ticks(ui, mr, th.c("border_gold"), 6.0)

		# Section 2: Resolution Presets (2 x 5 Grid)
		y += 64.0
		th.txt(ui, "bold", Vector2(x0, y + 12), "窗口分辨率", 14, th.c("ink_title"))
		th.txt(ui, "ui", Vector2(x0 + 92, y + 12), "点击预设即时切换并居中 · 支持自由拖拽窗口边缘缩放 · 全屏时自动原生高清渲染", 13, th.c("ink_muted"))
		y += 26.0
		var cols := 5
		var r_gap := 10.0
		var r_w := (inner_w - r_gap * float(cols - 1)) / float(cols)
		var r_h := 62.0
		for ri in range(disp.RESOLUTIONS.size()):
			var res_item: Dictionary = disp.RESOLUTIONS[ri]
			var rw := int(res_item["w"])
			var rh := int(res_item["h"])
			var rcol := ri % cols
			var rrow := int(ri / cols)
			var rr := Rect2(x0 + float(rcol) * (r_w + r_gap), y + float(rrow) * (r_h + 10.0), r_w, r_h)
			var is_sel: bool = (int(disp.resolution.x) == rw and int(disp.resolution.y) == rh)
			var is_native := (scr.x == rw and scr.y == rh)
			var is_rec := (rec_sz.x == rw and rec_sz.y == rh)
			var exceeds := (rw > scr.x or rh > scr.y)
			var hovered := "pointer" in ui and rr.has_point(ui.pointer)
			th.panel(ui, rr, "bg_card_alt" if (is_sel or hovered) else "bg_sidebar",
				"accent" if (is_sel or hovered) else ("border_gold" if is_native else "border_warm"),
				2.0 if is_sel else 1.1)
			if is_sel:
				ui.draw_rect(Rect2(rr.position.x + 1, rr.position.y + 1, rr.size.x - 2, 3.0), th.c("accent"), true)
				th.corner_ticks(ui, rr, th.c("border_gold"), 5.5)
			th.txt(ui, "bold", rr.position + Vector2(12, 24), "%d × %d" % [rw, rh], 14,
				th.c("ink_title") if not exceeds else th.c("ink_muted"))
			var tag_s := str(res_item["tag"])
			if is_native:
				tag_s = "屏幕原生 · " + tag_s.split(" ")[0]
			elif is_rec:
				tag_s = "推荐窗口 · " + tag_s.split(" ")[0]
			elif exceeds:
				tag_s = "高于本屏"
			th.txt(ui, "ui", rr.position + Vector2(12, 44), tag_s, 12,
				th.c("accent") if (is_sel or is_native or is_rec) else th.c("ink_muted"))
			hits.append({"id": "disp_res:%dx%d" % [rw, rh], "rect": rr, "enabled": true})

		# Section 3: 2-Column Display/Performance & Visual/Theme Cards
		y += r_h * 2.0 + 26.0
	var card_gap := 16.0
	var card_w := (inner_w - card_gap) * 0.5
	var card_h := 250.0 if not is_mob else 230.0

	# Left Card: Aspect Ratio, VSync, FPS Cap
	var lc := Rect2(x0, y, card_w, card_h)
	th.panel(ui, lc, "bg_sidebar", "border_warm", 1.2)
	ui.draw_rect(Rect2(lc.position.x + 1, lc.position.y + 1, lc.size.x - 2, 3.0), th.c("accent"), true)
	th.txt(ui, "bold", lc.position + Vector2(16, 26), "画面比例与性能", 14, th.c("ink_title"))

	var lx := lc.position.x + 16.0
	var lw_in := lc.size.x - 32.0
	var ly := lc.position.y + 42.0
	var aw := (lw_in - 8.0) * 0.5
	for ai in range(disp.ASPECT_MODES.size()):
		var a_item: Dictionary = disp.ASPECT_MODES[ai]
		var aid := str(a_item["id"])
		var a_sel: bool = (str(disp.aspect_mode) == aid)
		th.btn(ui, hits, "disp_aspect:%s" % aid, Rect2(lx + float(ai) * (aw + 8.0), ly, aw, 34), str(a_item["label"]), a_sel, true, a_sel, 13)

	ly += 51.0
	th.btn(ui, hits, "disp_vsync", Rect2(lx, ly, lw_in, 34), "垂直同步 (VSync)：" + ("已开启（防撕裂）" if disp.vsync else "已关闭（低延迟）"), disp.vsync, true, false, 13)

	ly += 51.0
	th.txt(ui, "ui", Vector2(lx, ly + 10), "帧率上限", 13, th.c("ink_muted"))
	var fw := (lw_in - 62.0 - 18.0) / 4.0
	for fi in range(disp.FPS_CAPS.size()):
		var fv: int = int(disp.FPS_CAPS[fi])
		var flbl := "%d" % fv if fv > 0 else "不限"
		var f_sel: bool = (int(disp.fps_cap) == fv)
		th.btn(ui, hits, "disp_fps:%d" % fv, Rect2(lx + 62.0 + float(fi) * (fw + 6.0), ly - 6, fw, 32), flbl, f_sel, true, f_sel, 13)

	var hud_names := preload("res://app/battle_hud.gd").LABELS
	ly += 40.0
	th.txt(ui, "ui", Vector2(lx, ly + 19), "战斗界面", 13, th.c("ink_muted"))
	var hud_width := (lw_in - 68.0 - 12.0) / float(hud_names.size())
	for i in hud_names.size():
		var active := i == hud_layout
		th.btn(ui, hits, "set_hud_layout:%d" % i,
			Rect2(lx + 68.0 + i * (hud_width + 6.0), ly, hud_width, 34),
			hud_names[i], active, true, active, 13)

	# Right Card: Battle Detail, FX, Audio/BGM, Theme Shortcut
	var rc := Rect2(x0 + card_w + card_gap, y, card_w, card_h)
	th.panel(ui, rc, "bg_sidebar", "border_warm", 1.2)
	ui.draw_rect(Rect2(rc.position.x + 1, rc.position.y + 1, rc.size.x - 2, 3.0), th.c("border_gold"), true)
	th.txt(ui, "bold", rc.position + Vector2(16, 24), "画质、声音与主题", 14, th.c("ink_title"))

	var rx := rc.position.x + 16.0
	var rw_in := rc.size.x - 32.0
	var ry := rc.position.y + 38.0
	var d_cnt := maxi(1, detail_names.size())
	var dw := (rw_in - float(d_cnt - 1) * 8.0) / float(d_cnt)
	for di in range(d_cnt):
		var d_sel := (detail == di)
		th.btn(ui, hits, "set_detail:%d" % di, Rect2(rx + float(di) * (dw + 8.0), ry, dw, 32), "画质 · " + str(detail_names[di]), d_sel, true, d_sel, 13)

	ry += 42.0
	var tri_w := (rw_in - 12.0) / 3.0
	var sound_on: bool = ui.combat_audio.enabled if "combat_audio" in ui else true
	var depth_on: bool = ui.brotato.depth_25d if ("brotato" in ui and ui.brotato != null) else true
	th.btn(ui, hits, "toggle_fx", Rect2(rx, ry, tri_w, 32), "特效 [V] · " + ("开" if show_fx else "关"), show_fx, true, false, 13)
	th.btn(ui, hits, "toggle_audio", Rect2(rx + tri_w + 6.0, ry, tri_w, 32), "音效 [B] · " + ("开" if sound_on else "关"), sound_on, true, false, 13)
	th.btn(ui, hits, "toggle_25d", Rect2(rx + (tri_w + 6.0) * 2.0, ry, tri_w, 32), "2.5D [F7] · " + ("开" if depth_on else "关"), depth_on, true, depth_on, 13)

	ry += 42.0
	var bgm_on: bool = ui.bgm_player.enabled if ("bgm_player" in ui and ui.bgm_player != null) else true
	var bgm_vol: int = ui.bgm_player.volume_percent if ("bgm_player" in ui and ui.bgm_player != null) else 60
	var bgm_btn_w := 124.0
	th.btn(ui, hits, "toggle_bgm", Rect2(rx, ry, bgm_btn_w, 32), "音乐 [F8] · " + ("开" if bgm_on else "关"), bgm_on, true, false, 13)
	var vol_steps: Array[int] = [20, 40, 60, 80, 100]
	var vx0 := rx + bgm_btn_w + 6.0
	var vw := (rw_in - bgm_btn_w - 6.0 - float(vol_steps.size() - 1) * 4.0) / float(vol_steps.size())
	for vi in range(vol_steps.size()):
		var vv: int = vol_steps[vi]
		var v_sel: bool = bgm_on and (bgm_vol == vv)
		th.btn(ui, hits, "bgm_vol:%d" % vv, Rect2(vx0 + float(vi) * (vw + 4.0), ry, vw, 32), "%d%%" % vv, v_sel, true, v_sel, 13)

	ry += 42.0
	var cur_theme_lbl: String = th.preset_label(str(th.config.get("preset", th.DEFAULT_PRESET)))
	th.btn(ui, hits, "open_theme_from_settings", Rect2(rx, ry, rw_in, 30 if not is_mob else 34), "界面主题配色（当前：%s） →" % cur_theme_lbl, false, true, false, 13)

	if not is_mob:
		ry += 41.0
		th.txt(ui, "ui", Vector2(rx, ry + 17), "触控摇杆", 13, th.c("ink_muted"))
		var tm_items := [["auto", "自动"], ["on", "开启"], ["off", "关闭"]]
		var t_w := (rw_in - 64.0 - 12.0) / 3.0
		for ti in range(tm_items.size()):
			var tid := str(tm_items[ti][0])
			var t_sel := (touch_mode == tid)
			th.btn(ui, hits, "set_touch_mode:%s" % tid,
				Rect2(rx + 64.0 + float(ti) * (t_w + 6.0), ry, t_w, 30),
				str(tm_items[ti][1]), t_sel, true, t_sel, 13)

	# Footer Actions
	var fy := box.end.y - 54.0
	th.divider(ui, x0, box.end.x - pad, fy - 12.0, false)
	th.btn(ui, hits, "disp_reset", Rect2(x0, fy, 144, 38), "恢复默认设置", false, true, false, 13)
	th.btn(ui, hits, "disp_toggle_fs", Rect2(x0 + 154, fy, 168, 38), "切全屏 / 窗口 [F11]", false, true, false, 13)
	var bgm_lbl: String = ui.bgm_player.current_label() if ("bgm_player" in ui and ui.bgm_player != null) else "无配乐"
	var pill_x := x0 + 332.0
	var pill_w := maxf(160.0, (box.end.x - pad - 154.0) - pill_x - 10.0)
	th.pill(ui, Rect2(pill_x, fy + 6.0, pill_w, 26.0), "♪ 配乐：" + bgm_lbl, th.c("accent") if bgm_on else th.c("ink_muted"), 13)
	th.btn(ui, hits, "settings_close", Rect2(box.end.x - pad - 150, fy, 150, 38), "完成 [Esc]", true, true, true, 14)
