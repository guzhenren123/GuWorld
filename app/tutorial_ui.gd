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
	var chs: Array = ext.tutorial
	if chs.is_empty():
		return
	chapter_idx = clampi(chapter_idx, 0, chs.size() - 1)
	ui.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.06, 0.05, 0.04, 0.56), true)
	var mcs: bool = th.is_mcs()
	var box: Rect2
	var side: Rect2
	var body_r: Rect2
	if mcs:
		var outer_b := Rect2(maxf(44.0, (vp.x - 1180.0) * 0.5), 44.0, minf(1180.0, vp.x - 88.0), vp.y - 88.0)
		var bk: Dictionary = th.draw_book_folio(ui, outer_b)
		box = bk["full"]
		var lp: Rect2 = bk["left"]
		var rp: Rect2 = bk["right"]
		th.txt(ui, "brush", lp.position + Vector2(12, 32), "蛊师修行手册", 28, th.c("ink_title"))
		th.txt(ui, "body", lp.position + Vector2(12, 54), "七章凡道修行总纲 · 点选左页章节翻阅", 12, th.c("ink_muted"))
		th.divider(ui, lp.position.x + 8, lp.end.x - 8, lp.position.y + 68)
		for i in range(chs.size()):
			var cdict: Dictionary = chs[i]
			var r := Rect2(lp.position.x + 12, lp.position.y + 82 + float(i) * 58.0, lp.size.x - 24, 46)
			th.tab_btn(ui, hits, "tut_ch:%d" % i, r, str(cdict.get("nav", "章 %d" % (i + 1))), i == chapter_idx, true, 14)
		th.seal_btn(ui, hits, "tut_close", Rect2(rp.end.x - 106, rp.position.y + 4, 98, 34), "合卷 [Esc]", true, 13)
		body_r = Rect2(rp.position.x + 4, rp.position.y + 42, rp.size.x - 8, rp.size.y - 46)
	else:
		box = Rect2(100, 68, vp.x - 200, vp.y - 136)
		th.panel(ui, box, "bg_card", "border_gold", 1.2)
		th.frame(ui, box)
		th.txt(ui, "brush", box.position + Vector2(24, 38), "蛊师修行手册", 26, th.c("ink_title"))
		th.btn(ui, hits, "tut_close", Rect2(box.position.x + box.size.x - 108, box.position.y + 14, 90, 32), "关闭 [Esc]", false, true, true, 13)
		th.divider(ui, box.position.x + 20, box.end.x - 20, box.position.y + 50, false)
		side = Rect2(box.position.x + 18, box.position.y + 56, 198, box.size.y - 74)
		th.panel(ui, side, "bg_sidebar", "border_warm", 1.2)
		for i in range(chs.size()):
			var cdict: Dictionary = chs[i]
			var r := Rect2(side.position.x + 8, side.position.y + 10 + float(i) * 50.0, side.size.x - 16, 42)
			th.btn(ui, hits, "tut_ch:%d" % i, r, str(cdict.get("nav", "章 %d" % (i + 1))), i == chapter_idx, true, i == chapter_idx, 13)
		body_r = Rect2(side.position.x + side.size.x + 14, side.position.y, box.size.x - side.size.x - 50, side.size.y)
		th.panel(ui, body_r, "bg_card", "border_warm", 1.4)
	var ch: Dictionary = chs[chapter_idx]
	var x := body_r.position.x + 22.0
	var y := body_r.position.y + 34.0
	var max_w := body_r.size.x - 44.0

	var f_body := 12 if mcs else 13
	var lh_body := 16.0 if mcs else 19.0
	th.txt(ui, "bold", Vector2(x, y), str(ch.get("title", "")), 19 if mcs else 20, th.c("ink_title"))
	y += 22.0 if mcs else 24.0
	th.txt(ui, "body", Vector2(x, y), str(ch.get("subtitle", "")), f_body, th.c("accent"))
	y += 19.0 if mcs else 22.0
	y = th.draw_wrapped(ui, "body", Vector2(x, y), max_w, str(ch.get("summary", "")), f_body, th.c("ink_primary"), lh_body, 4)
	y += 4.0 if mcs else 6.0

	for sec in ch.get("sections", []):
		if y > body_r.position.y + body_r.size.y - (116.0 if mcs else 95.0):
			break
		th.txt(ui, "bold", Vector2(x, y), "◆ " + str(sec.get("heading", "")), 14 if mcs else 15, th.c("ink_title"))
		y += 18.0 if mcs else 20.0
		y = th.draw_wrapped(ui, "body", Vector2(x + 10, y), max_w - 10, str(sec.get("body", "")), f_body, th.c("ink_primary"), lh_body, 5 if mcs else 6)
		y += 6.0 if mcs else 8.0

	# Bottom Controls & Tip strip
	var ctrl_r := Rect2(x, body_r.position.y + body_r.size.y - 84, max_w, 34)
	th.panel(ui, ctrl_r, "bg_card_alt", "border_warm", 1.0)
	th.draw_wrapped(ui, "bold", ctrl_r.position + Vector2(10, 21), max_w - 20, "操作：" + str(ch.get("controls", "")), 12, th.c("accent"), 15.0, 2)
	var tip_r := Rect2(x, body_r.position.y + body_r.size.y - 44, max_w, 34)
	th.panel(ui, tip_r, "pill_bg", "border_gold", 1.0)
	th.draw_wrapped(ui, "body", tip_r.position + Vector2(10, 21), max_w - 20, "贴士：" + str(ch.get("tip", "")), 12, th.c("ink_title"), 15.0, 2)


func draw_theme_picker(ui: CanvasItem, th, hits: Array, vp: Vector2) -> void:
	if not theme_picker_open:
		return
	ui.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.05, 0.04, 0.03, 0.52), true)
	var mcs: bool = th.is_mcs()
	var box: Rect2
	if mcs:
		box = th.draw_scroll_h(ui, Rect2((vp.x - 1060.0) * 0.5, (vp.y - 410.0) * 0.5, 1060.0, 410.0))
	else:
		box = Rect2((vp.x - 860.0) * 0.5, (vp.y - 300.0) * 0.5, 860.0, 300.0)
		th.panel(ui, box, "bg_card", "border_gold", 1.2)
		th.frame(ui, box)
	th.txt(ui, "brush", box.position + Vector2(18, 36), "界面配色", 26, th.c("ink_title"))
	th.txt(ui, "body", box.position + Vector2(138, 34), "五套典藏仙侠主题 · 实时切换持久生效", 12, th.c("ink_muted"))
	th.divider(ui, box.position.x + 18, box.end.x - 18, box.position.y + 50)

	var cur_p: String = str(th.config.get("preset", th.DEFAULT_PRESET))
	var px := box.position.x + 18.0
	var count: int = maxi(1, th.order.size())
	var bw := (box.size.x - 36.0 - 10.0 * (count - 1)) / count
	for i in range(th.order.size()):
		var pid: String = str(th.order[i])
		var r := Rect2(px + float(i) * (bw + 10.0), box.position.y + 64.0, bw, 138.0)
		var pinfo: Dictionary = th.presets.get(pid, {})
		var bg_c := Color.html(str(pinfo.get("bg_paper", "#f3ecdc")))
		var card_c := Color.html(str(pinfo.get("bg_card", "#faf6ec")))
		var gold_c := Color.html(str(pinfo.get("border_gold", "#b59049")))
		var acc_c := Color.html(str(pinfo.get("accent", "#2f8f6e")))
		var ink_c := Color.html(str(pinfo.get("ink_primary", "#2b2318")))
		var is_cur := (pid == cur_p)
		ui.draw_rect(r, bg_c, true)
		ui.draw_rect(Rect2(r.position.x + 8, r.position.y + 8, r.size.x - 16, 44), card_c, true)
		ui.draw_rect(Rect2(r.position.x + 8, r.position.y + 8, r.size.x - 16, 44), gold_c, false, 1.0)
		ui.draw_rect(Rect2(r.position.x + 14, r.position.y + 14, r.size.x - 28, 9), acc_c, true)
		ui.draw_rect(Rect2(r.position.x + 14, r.position.y + 29, (r.size.x - 28) * 0.58, 6), Color(ink_c, 0.55), true)
		ui.draw_rect(Rect2(r.position.x + 14, r.position.y + 40, (r.size.x - 28) * 0.36, 5), Color(gold_c, 0.78), true)
		ui.draw_rect(r, th.c("cinnabar") if (is_cur and mcs) else (th.c("accent") if is_cur else gold_c), false, 2.5 if is_cur else 1.4)
		if is_cur:
			th.corner_ticks(ui, r, gold_c, 6.0)
		th.txt(ui, "bold", r.position + Vector2(10, 82), str(pinfo.get("label", pid)), 13, ink_c)
		th.txt(ui, "body", r.position + Vector2(10, 108), "★ 当前启用" if is_cur else "点击切换", 11, acc_c)
		hits.append({"id": "theme_preset:%s" % pid, "rect": r, "enabled": true})

	var fy_t := box.end.y - 46.0
	th.tab_btn(ui, hits, "theme_reset", Rect2(box.position.x + 18, fy_t, 150, 38), "恢复默认", false, true, 13)
	th.seal_btn(ui, hits, "theme_close", Rect2(box.end.x - 154, fy_t, 136, 38), "完成 [Esc]", true, 14)


func draw_settings(ui: CanvasItem, th, disp, detail: int, detail_names: Array, show_fx: bool,
		hud_layout: int, hits: Array, vp: Vector2) -> void:
	if not settings_open or disp == null:
		return
	ui.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.05, 0.04, 0.03, 0.58), true)
	var mcs: bool = th.is_mcs()
	var box: Rect2
	var pad := 16.0 if mcs else 32.0
	if mcs:
		var sw_s := minf(1140.0, vp.x - 36.0)
		var sh_s := minf(752.0, vp.y - 24.0)
		box = th.draw_scroll_h(ui, Rect2((vp.x - sw_s) * 0.5, (vp.y - sh_s) * 0.5, sw_s, sh_s))
	else:
		var bw := minf(920.0, vp.x - 48.0)
		var bh := minf(604.0, vp.y - 44.0)
		box = Rect2((vp.x - bw) * 0.5, (vp.y - bh) * 0.5, bw, bh)
		th.panel(ui, box, "bg_card", "border_gold", 1.2)
		th.frame(ui, box)

	var inner_w := box.size.x - pad * 2.0
	var x0 := box.position.x + pad
	var y := box.position.y + (10.0 if mcs else 22.0)

	# Header
	th.txt(ui, "brush", Vector2(x0, y + 20), "画面与显示设置", 28, th.c("ink_title"))
	var root_win: Window = ui.get_window() if ui.has_method("get_window") else null
	var scr: Vector2i = disp.screen_size(root_win)
	var cur_sz: Vector2i = disp.current_render_size(root_win)
	var rec_sz: Vector2i = disp.recommended_resolution(root_win)
	var info_pill := Rect2(x0 + 216, y + 2, 370, 24)
	th.pill(ui, info_pill, "显示器 %d×%d · 当前渲染 %d×%d" % [scr.x, scr.y, cur_sz.x, cur_sz.y], th.c("accent"), 11)
	th.btn(ui, hits, "settings_close", Rect2(box.end.x - pad - 102, y - 2, 102, 32), "关闭 [Esc]", false, true, false, 12)
	th.divider(ui, x0, box.end.x - pad, y + 40)

	var is_mob: bool = disp.is_mobile()
	var touch_mode := "auto"
	if "touch_controls" in ui and ui.touch_controls != null:
		touch_mode = str(ui.touch_controls.mode)
	var aim_guigu: bool = bool(ui.brotato.guigu_mode) if ("brotato" in ui and ui.brotato != null) else true

	if is_mob:
		# Mobile: Replace desktop Window Mode & Resolution grid with Touch & Control card
		y += 54.0
		var mc := Rect2(x0, y, inner_w, 248.0)
		th.panel(ui, mc, "bg_sidebar", "border_gold", 1.2)
		ui.draw_rect(Rect2(mc.position.x + 1, mc.position.y + 1, mc.size.x - 2, 3.0), th.c("accent"), true)
		th.txt(ui, "bold", mc.position + Vector2(18, 28), "安卓触控与操控设置", 15, th.c("ink_title"))
		th.txt(ui, "body", mc.position + Vector2(18, 52), "系统返回键可关闭弹窗 / 暂停战斗；切后台时自动暂停并保存当前进度。", 12, th.c("ink_muted"))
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
				str(tm_opts[ti][1]), tsel, true, tsel, 12)
		my += 58.0
		th.txt(ui, "bold", Vector2(mx0, my + 24), "默认御蛊", 13, th.c("ink_primary"))
		var aim_w := (mw_in - 92.0 - 12.0) * 0.5
		th.btn(ui, hits, "hud_aim", Rect2(mx0 + 92.0, my, aim_w, 40.0),
			"自发御蛊（推荐触控）" + ("  ✓" if not aim_guigu else ""), not aim_guigu, true, not aim_guigu, 12)
		th.btn(ui, hits, "hud_aim", Rect2(mx0 + 92.0 + aim_w + 12.0, my, aim_w, 40.0),
			"心念御蛊（右半屏瞄准）" + ("  ✓" if aim_guigu else ""), aim_guigu, true, aim_guigu, 12)
		my += 52.0
		th.txt(ui, "bold", Vector2(mx0, my + 24), "渲染模式", 13, th.c("ink_primary"))
		var r_sel_vp: bool = (str(disp.mobile_render_mode) == "viewport")
		th.btn(ui, hits, "disp_mobile_render:viewport", Rect2(mx0 + 92.0, my, aim_w, 38.0),
			"性能 800p（省电稳帧）" + ("  ✓" if r_sel_vp else ""), r_sel_vp, true, r_sel_vp, 12)
		th.btn(ui, hits, "disp_mobile_render:native", Rect2(mx0 + 92.0 + aim_w + 12.0, my, aim_w, 38.0),
			"原生高分（画面更锐）" + ("  ✓" if not r_sel_vp else ""), not r_sel_vp, true, not r_sel_vp, 12)
		my += 48.0
		th.txt(ui, "body", Vector2(mx0, my + 10), "提示：非战斗界面全部支持单指点选；战斗中左手拖动摇杆走位，右手点击技能与炼化。", 11, th.c("ink_muted"))
		y += 248.0 + 16.0
	else:
		# Section 1: Window Mode
		y += 54.0
		th.txt(ui, "bold", Vector2(x0, y + 12), "显示模式", 14, th.c("ink_title"))
		th.txt(ui, "body", Vector2(x0 + 78, y + 12), "快捷键 F11 或 Alt+Enter 可在任意界面一键切换全屏 / 窗口", 11, th.c("ink_muted"))
		y += 22.0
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
		y += 58.0
		th.txt(ui, "bold", Vector2(x0, y + 12), "窗口分辨率", 14, th.c("ink_title"))
		th.txt(ui, "body", Vector2(x0 + 92, y + 12), "点击预设即时切换并居中 · 支持自由拖拽窗口边缘缩放 · 全屏时自动原生高清渲染", 11, th.c("ink_muted"))
		y += 22.0
		var cols := 5
		var r_gap := 10.0
		var r_w := (inner_w - r_gap * float(cols - 1)) / float(cols)
		var r_h := 56.0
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
			th.txt(ui, "body", rr.position + Vector2(12, 44), tag_s, 10,
				th.c("accent") if (is_sel or is_native or is_rec) else th.c("ink_muted"))
			hits.append({"id": "disp_res:%dx%d" % [rw, rh], "rect": rr, "enabled": true})

		# Section 3: 2-Column Display/Performance & Visual/Theme Cards
		y += r_h * 2.0 + 26.0
	var card_gap := 16.0
	var card_w := (inner_w - card_gap) * 0.5
	var card_h := 214.0 if not is_mob else 204.0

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
		th.btn(ui, hits, "disp_aspect:%s" % aid, Rect2(lx + float(ai) * (aw + 8.0), ly, aw, 34), str(a_item["label"]), a_sel, true, a_sel, 12)

	ly += 46.0
	th.btn(ui, hits, "disp_vsync", Rect2(lx, ly, lw_in, 34), "垂直同步 (VSync)：" + ("已开启（防撕裂）" if disp.vsync else "已关闭（低延迟）"), disp.vsync, true, false, 12)

	ly += 46.0
	th.txt(ui, "body", Vector2(lx, ly + 10), "帧率上限", 11, th.c("ink_muted"))
	var fw := (lw_in - 62.0 - 18.0) / 4.0
	for fi in range(disp.FPS_CAPS.size()):
		var fv: int = int(disp.FPS_CAPS[fi])
		var flbl := "%d" % fv if fv > 0 else "不限"
		var f_sel: bool = (int(disp.fps_cap) == fv)
		th.btn(ui, hits, "disp_fps:%d" % fv, Rect2(lx + 62.0 + float(fi) * (fw + 6.0), ly - 6, fw, 32), flbl, f_sel, true, f_sel, 12)

	var hud_names := preload("res://app/battle_hud.gd").LABELS
	ly += 33.0
	th.txt(ui, "body", Vector2(lx, ly + 19), "战斗 HUD", 11, th.c("ink_muted"))
	var hud_width := (lw_in - 68.0 - 12.0) / float(hud_names.size())
	for i in hud_names.size():
		var active := i == hud_layout
		th.btn(ui, hits, "set_hud_layout:%d" % i,
			Rect2(lx + 68.0 + i * (hud_width + 6.0), ly, hud_width, 29),
			hud_names[i], active, true, active, 11)

	# Right Card: Battle Detail, FX, Audio/BGM, Theme Shortcut
	var rc := Rect2(x0 + card_w + card_gap, y, card_w, card_h)
	th.panel(ui, rc, "bg_sidebar", "border_warm", 1.2)
	ui.draw_rect(Rect2(rc.position.x + 1, rc.position.y + 1, rc.size.x - 2, 3.0), th.c("border_gold"), true)
	th.txt(ui, "bold", rc.position + Vector2(16, 24), "画质、声乐与主题", 14, th.c("ink_title"))

	var rx := rc.position.x + 16.0
	var rw_in := rc.size.x - 32.0
	var ry := rc.position.y + 38.0
	var d_cnt := maxi(1, detail_names.size())
	var dw := (rw_in - float(d_cnt - 1) * 8.0) / float(d_cnt)
	for di in range(d_cnt):
		var d_sel := (detail == di)
		th.btn(ui, hits, "set_detail:%d" % di, Rect2(rx + float(di) * (dw + 8.0), ry, dw, 32), "画质 · " + str(detail_names[di]), d_sel, true, d_sel, 12)

	ry += 38.0
	var tri_w := (rw_in - 12.0) / 3.0
	var sound_on: bool = ui.combat_audio.enabled if "combat_audio" in ui else true
	var depth_on: bool = ui.brotato.depth_25d if ("brotato" in ui and ui.brotato != null) else true
	th.btn(ui, hits, "toggle_fx", Rect2(rx, ry, tri_w, 32), "特效 [V] · " + ("开" if show_fx else "关"), show_fx, true, false, 11)
	th.btn(ui, hits, "toggle_audio", Rect2(rx + tri_w + 6.0, ry, tri_w, 32), "音效 [B] · " + ("开" if sound_on else "关"), sound_on, true, false, 11)
	th.btn(ui, hits, "toggle_25d", Rect2(rx + (tri_w + 6.0) * 2.0, ry, tri_w, 32), "2.5D [F7] · " + ("开" if depth_on else "关"), depth_on, true, depth_on, 11)

	ry += 38.0
	var bgm_on: bool = ui.bgm_player.enabled if ("bgm_player" in ui and ui.bgm_player != null) else true
	var bgm_vol: int = ui.bgm_player.volume_percent if ("bgm_player" in ui and ui.bgm_player != null) else 60
	var bgm_btn_w := 124.0
	th.btn(ui, hits, "toggle_bgm", Rect2(rx, ry, bgm_btn_w, 32), "音乐 [F8] · " + ("开" if bgm_on else "关"), bgm_on, true, false, 11)
	var vol_steps: Array[int] = [20, 40, 60, 80, 100]
	var vx0 := rx + bgm_btn_w + 6.0
	var vw := (rw_in - bgm_btn_w - 6.0 - float(vol_steps.size() - 1) * 4.0) / float(vol_steps.size())
	for vi in range(vol_steps.size()):
		var vv: int = vol_steps[vi]
		var v_sel: bool = bgm_on and (bgm_vol == vv)
		th.btn(ui, hits, "bgm_vol:%d" % vv, Rect2(vx0 + float(vi) * (vw + 4.0), ry, vw, 32), "%d%%" % vv, v_sel, true, v_sel, 11)

	ry += 38.0
	var cur_theme_lbl: String = th.preset_label(str(th.config.get("preset", th.DEFAULT_PRESET)))
	th.btn(ui, hits, "open_theme_from_settings", Rect2(rx, ry, rw_in, 30 if not is_mob else 34), "界面主题配色（当前：%s） →" % cur_theme_lbl, false, true, false, 12)

	if not is_mob:
		ry += 35.0
		th.txt(ui, "body", Vector2(rx, ry + 17), "触控摇杆", 11, th.c("ink_muted"))
		var tm_items := [["auto", "自动"], ["on", "开启"], ["off", "关闭"]]
		var t_w := (rw_in - 64.0 - 12.0) / 3.0
		for ti in range(tm_items.size()):
			var tid := str(tm_items[ti][0])
			var t_sel := (touch_mode == tid)
			th.btn(ui, hits, "set_touch_mode:%s" % tid,
				Rect2(rx + 64.0 + float(ti) * (t_w + 6.0), ry, t_w, 25),
				str(tm_items[ti][1]), t_sel, true, t_sel, 11)

	# Footer Actions
	var fy := box.end.y - 54.0
	th.divider(ui, x0, box.end.x - pad, fy - 12.0, false)
	th.btn(ui, hits, "disp_reset", Rect2(x0, fy, 144, 38), "恢复默认设置", false, true, false, 13)
	th.btn(ui, hits, "disp_toggle_fs", Rect2(x0 + 154, fy, 168, 38), "切全屏 / 窗口 [F11]", false, true, false, 13)
	var bgm_lbl: String = ui.bgm_player.current_label() if ("bgm_player" in ui and ui.bgm_player != null) else "无配乐"
	var pill_x := x0 + 332.0
	var pill_w := maxf(160.0, (box.end.x - pad - 154.0) - pill_x - 10.0)
	th.pill(ui, Rect2(pill_x, fy + 6.0, pill_w, 26.0), "♪ 配乐：" + bgm_lbl, th.c("accent") if bgm_on else th.c("ink_muted"), 11)
	th.btn(ui, hits, "settings_close", Rect2(box.end.x - pad - 150, fy, 150, 38), "完成 [Esc]", true, true, true, 14)
