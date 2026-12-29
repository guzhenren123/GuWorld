extends RefCounted

const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")
const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const DAO = preload("res://rules/brotato/dao_traits.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const GU_VFX = preload("res://rules/brotato/gu_vfx_atlas.gd")


static func _draw_cultivation_glance(game, ui: CanvasItem, r: Rect2) -> void:
	var th = game.th
	var run = game.run
	var cult: Dictionary = run.cult
	var st: Dictionary = run.compute_stats()
	var essence := float(cult.get("zhenyuan", 0.0))
	var capacity := maxf(1.0, float(cult.get("zuida_zhenyuan", 440.0)))
	var purified := CULT_V2.get_purified_essence(cult)
	var progress := clampf(float(cult.get("xiulian_current", 0.0)) / maxf(1.0, float(cult.get("xiulian_target", 340.0))), 0.0, 1.0)
	var bc_entries: Array = run.body_cultivation_entries()
	var bc_detail := "气血 %d · 体魄 %d · 力量 %d" % [int(st.get("max_hp", 15)), int(st.get("armor", 0)), int(st.get("melee_damage", 0))]
	if not bc_entries.is_empty():
		var parts := PackedStringArray()
		for e in bc_entries:
			parts.append("%s %s" % [str(e["label"]), str(e["bonus"])])
		bc_detail = " · ".join(parts)
	var s_tier: Dictionary = SOUL.get_tier(float(run.soul.get("value", 10.0)))
	var s_idx := int(s_tier.get("index", 0))
	var atk_slots := 4 if s_idx >= 5 else (3 if s_idx >= 3 else (2 if s_idx >= 1 else 1))
	var path := str(cult.get("main_path", ""))
	var luck_val := int(st.get("luck", 0))
	var dao_mode_lbl := "硬核" if str(run.dao_mode) == "hardcore" else "休闲"
	var path_status := "未定主修"
	var path_detail := "%s(%+d) · %s道途" % [run.luck_tier_label(luck_val), luck_val, dao_mode_lbl]
	if not path.is_empty():
		var p_info: Dictionary = CULT_V2.get_proficiency_info(cult, path)
		path_status = "%s · %s" % [run.path_name(path), str(p_info.get("name", "无"))]
		path_detail = "道痕 %d · %s(%+d) · %s" % [int(run.marks.get(path, 0)), run.luck_tier_label(luck_val), luck_val, dao_mode_lbl]
	var entries := [
		["肉身淬体", "血%d · 魄%d · 力%d" % [int(st.get("max_hp", 15)), int(st.get("armor", 0)), int(st.get("melee_damage", 0))], bc_detail],
		["空窍元海", "%.0f / %.0f" % [essence, capacity], ("精元 %.0f · " % purified if purified > 0.0 else "") + "%s · 修为 %.0f%%" % [run.essence_stage_label(), progress * 100.0]],
		["魂魄底蕴", "%s · 一心%d用" % [str(s_tier.get("name", "常人魂")), atk_slots], "攻%d槽 · 魂伤 %.0f%% · 杂浊 %.0f%%" % [atk_slots, float(run.soul.get("injury", 0.0)), float(run.soul.get("impurity", 0.0))]],
		["道途与气运", path_status, path_detail],
	]
	var w := (r.size.x - 24.0) * 0.25
	for i in range(entries.size()):
		var entry: Array = entries[i]
		var cell := Rect2(r.position + Vector2(float(i) * (w + 8), 0), Vector2(w, r.size.y))
		th.panel(ui, cell, "bg_card", "border_warm", 1.0)
		th.txt(ui, "bold", cell.position + Vector2(12, 19), str(entry[0]), 12, th.c("ink_muted"))
		th.txt(ui, "bold", cell.position + Vector2(12, 39), str(entry[1]), 14, th.c("ink_title"))
		if not str(entry[2]).is_empty():
			th.txt(ui, "body", cell.position + Vector2(12, 58), str(entry[2]), 10, th.c("ink_muted"))
		if i == 1:
			th.bar(ui, Rect2(cell.position + Vector2(12, cell.size.y - 11), Vector2(w - 24, 4)),
				essence / capacity, run.essence_color())


static func draw_levelup(game, ui: CanvasItem, paint, vp: Vector2) -> void:
	var th = game.th
	var run = game.run
	var hits: Array = game.hits

	th.backdrop(ui, vp)
	var mcs: bool = th.is_mcs()
	var box := Rect2(44, 28, vp.x - 88, vp.y - 56) if mcs else Rect2(76, 62, vp.x - 152, vp.y - 124)
	if not mcs:
		th.panel(ui, box, "bg_card", "border_gold", 1.0)
		th.frame(ui, box)
	var st: Dictionary = run.compute_stats()

	if int(run.pending_levelups) > 0:
		th.txt_center(ui, "brush", Rect2(box.position.x, box.position.y + 8, box.size.x, 42), "修行心得 · 择一参悟（尚余 %d 次）" % run.pending_levelups, 30, th.c("ink_title"))
		th.divider(ui, box.position.x + 120, box.end.x - 120, box.position.y + 52)
		var n_ch := maxi(1, run.levelup_choices.size())
		var tcols: Array = run.defs.TIER_COLORS
		if mcs:
			var sw := minf(276.0, (box.size.x - 36.0) / float(n_ch))
			var gap := 12.0
			var total_w := float(n_ch) * sw + float(n_ch - 1) * gap
			var sx0 := box.position.x + (box.size.x - total_w) * 0.5
			for i in range(run.levelup_choices.size()):
				var c: Dictionary = run.levelup_choices[i]
				var stagger := -14.0 if (i == 1 or i == 2) else 4.0
				var sr := Rect2(sx0 + float(i) * (sw + gap), box.position.y + 68.0 + stagger, sw, 412.0)
				var tier_i: int = clampi(int(c.get("tier", 0)), 0, tcols.size() - 1)
				var tcol: Color = tcols[tier_i] if not tcols.is_empty() else th.c("accent")
				var inn: Rect2 = th.draw_scroll_v(ui, sr)
				th.pill(ui, Rect2(inn.position.x + inn.size.x * 0.5 - 32, inn.position.y + 6, 64, 20), ["小悟", "领会", "深悟", "顿悟"][tier_i], tcol, 10)
				th.txt_center(ui, "brush", Rect2(inn.position.x, inn.position.y + 38, inn.size.x, 34), "[%d] %s" % [i + 1, str(c["title"])], 21, th.c("ink_title"))
				var skey: String = str(c.get("stat", ""))
				var cur_val: int = int(st.get(skey, 0))
				var add_val: int = int(c.get("value", 0))
				th.txt_center(ui, "bold", Rect2(inn.position.x, inn.position.y + 84, inn.size.x, 30), run.stat_gain_text(skey, add_val), 18, th.c("cinnabar") if tier_i >= 2 else th.c("accent"))
				th.txt_center(ui, "body", Rect2(inn.position.x, inn.position.y + 120, inn.size.x, 20),
					"%s → %s" % [run.format_stat_value(skey, cur_val), run.format_stat_value(skey, cur_val + add_val)], 11, th.c("ink_muted"))
				th.draw_wrapped(ui, "body", inn.position + Vector2(6, 152), inn.size.x - 12, str(run.STAT_DETAILS.get(skey, "")), 11, th.c("ink_primary"), 15.0, 3)
				th.seal_btn(ui, hits, "lvl_pick:%d" % i, Rect2(inn.position.x + 12, inn.end.y - 46, inn.size.x - 24, 40), "感悟吸收 [%d]" % (i + 1), true, 13)
			var strip_r := Rect2(box.position.x + 20, box.end.y - 216, box.size.x - 40, 206)
			ui.draw_rect(strip_r, Color(0.96, 0.93, 0.86, 0.84), true)
			ui.draw_line(strip_r.position, Vector2(strip_r.end.x, strip_r.position.y), Color(th.c("border_gold"), 0.72), 1.3)
			ui.draw_line(Vector2(strip_r.position.x, strip_r.end.y), strip_r.end, Color(th.c("border_gold"), 0.55), 1.1)
			th.txt(ui, "brush", strip_r.position + Vector2(16, 22), "蛊师本领一览（按 1～4 参悟）", 15, th.c("ink_title"))
			var cols_s := 4
			var sw_s := (strip_r.size.x - 32.0) / float(cols_s)
			for si in range(run.CANON_STAT_ORDER.size()):
				var sk: String = run.CANON_STAT_ORDER[si]
				var v: int = int(st.get(sk, 0))
				var col_x := strip_r.position.x + 16.0 + float(si % cols_s) * sw_s
				var row_y := strip_r.position.y + 44.0 + float(int(si / cols_s)) * 22.0
				th.txt(ui, "body", Vector2(col_x, row_y), str(run.STAT_NAMES[sk]), 11, th.c("ink_muted"))
				th.txt(ui, "bold", Vector2(col_x + 112, row_y), run.format_stat_value(sk, v, true), 11, th.c("accent") if v > 0 else (Color("b33a2c") if v < 0 else th.c("ink_primary")))
			_draw_cultivation_glance(game, ui, Rect2(strip_r.position + Vector2(16, 126), Vector2(strip_r.size.x - 32, 72)))
			return
		var cw := (box.size.x - 90.0) / 4.0
		for i in range(run.levelup_choices.size()):
			var c: Dictionary = run.levelup_choices[i]
			var cr := Rect2(box.position.x + 24.0 + float(i) * (cw + 14.0), box.position.y + 84.0, cw, 286.0)
			var tier_i: int = clampi(int(c.get("tier", 0)), 0, tcols.size() - 1)
			var tcol: Color = tcols[tier_i] if not tcols.is_empty() else th.c("accent")
			ui.draw_rect(cr, th.c("bg_card_alt"), true)
			ui.draw_rect(Rect2(cr.position.x, cr.position.y, cr.size.x, 6.0), tcol, true)
			ui.draw_rect(cr, tcol, false, 2.0)

			var badge_r := Rect2(cr.position.x + cr.size.x * 0.5 - 32, cr.position.y + 18, 64, 20)
			ui.draw_rect(badge_r, Color(tcol.r, tcol.g, tcol.b, 0.18), true)
			th.txt_center(ui, "bold", badge_r, ["小悟", "领会", "深悟", "顿悟"][tier_i], 11, tcol.darkened(0.45 if th.is_light() else 0.0))

			th.txt_center(ui, "brush", Rect2(cr.position.x + 8, cr.position.y + 52, cr.size.x - 16, 36), "[%d] %s" % [i + 1, str(c["title"])], 22, th.c("ink_title"))
			var skey: String = str(c.get("stat", ""))
			var cur_val: int = int(st.get(skey, 0))
			var add_val: int = int(c.get("value", 0))
			th.txt_center(ui, "bold", Rect2(cr.position.x + 12, cr.position.y + 112, cr.size.x - 24, 34),
				run.stat_gain_text(skey, add_val), 18, th.c("accent"))
			th.txt_center(ui, "body", Rect2(cr.position.x + 12, cr.position.y + 151, cr.size.x - 24, 22),
				"当前 %s  →  提升后 %s" % [run.format_stat_value(skey, cur_val), run.format_stat_value(skey, cur_val + add_val)],
				12, th.c("ink_muted"))
			th.txt_center(ui, "body", Rect2(cr.position.x + 12, cr.position.y + 184, cr.size.x - 24, 22),
				str(run.STAT_DETAILS.get(skey, "")), 12, th.c("ink_primary"))
			th.btn(ui, hits, "lvl_pick:%d" % i, Rect2(cr.position.x + 20, cr.position.y + 220, cr.size.x - 40, 44), "感悟吸收 [%d]" % (i + 1), true, true, true, 14)

		var strip_r := Rect2(box.position.x + 24, box.position.y + 394, box.size.x - 48, box.size.y - 420)
		th.panel(ui, strip_r, "bg_sidebar", "border_warm", 1.2)
		th.txt(ui, "bold", strip_r.position + Vector2(16, 22), "蛊师本领一览（按 1～4 参悟）", 13, th.c("ink_title"))
		var cols_s := 4
		var sw_s := (strip_r.size.x - 32.0) / float(cols_s)
		for si in range(run.CANON_STAT_ORDER.size()):
			var sk: String = run.CANON_STAT_ORDER[si]
			var v: int = int(st.get(sk, 0))
			var col_x := strip_r.position.x + 16.0 + float(si % cols_s) * sw_s
			var row_y := strip_r.position.y + 48.0 + float(int(si / cols_s)) * 28.0
			th.txt(ui, "body", Vector2(col_x, row_y), str(run.STAT_NAMES[sk]), 12, th.c("ink_muted"))
			th.txt(ui, "bold", Vector2(col_x + 120, row_y), run.format_stat_value(sk, v, true), 12, th.c("accent") if v > 0 else (Color("d94a4a") if v < 0 else th.c("ink_primary")))
		_draw_cultivation_glance(game, ui, Rect2(strip_r.position + Vector2(16, 152), Vector2(strip_r.size.x - 32, 82)))

	elif int(run.insight_pending_levels) > 0:
		th.txt_center(ui, "brush", Rect2(box.position.x, box.position.y + 12, box.size.x, 40), "流派机缘 · 择一道参悟（尚余 %d 次）" % run.insight_pending_levels, 28, th.c("ink_title"))
		if mcs:
			var n_i := maxi(1, run.insight_offers.size())
			var sw := 336.0
			var gap := 24.0
			var sx0 := box.position.x + (box.size.x - (float(n_i) * sw + float(n_i - 1) * gap)) * 0.5
			for i in range(run.insight_offers.size()):
				var p := str(run.insight_offers[i])
				var pcol: Color = run.path_color(p)
				var lift := -16.0 if i == 1 else 6.0
				var sr := Rect2(sx0 + float(i) * (sw + gap), box.position.y + 68.0 + lift, sw, 474.0)
				var inn: Rect2 = th.draw_scroll_v(ui, sr)
				var offer: Dictionary = run.preview_level_insight(p)
				var cur_ins := int(offer["current"])
				var next_ins := int(offer["after"])
				var ic_r := Rect2(inn.position.x + inn.size.x * 0.5 - 32, inn.position.y + 4, 64, 64)
				th.draw_jade_slot(ui, ic_r)
				paint.draw_vfx(ui, GU_VFX.resolve_path_proj(p), GU_VFX.SHEET_FRAMES, ic_r.get_center(), Vector2(40, 40))
				th.txt_center(ui, "brush", Rect2(inn.position.x, inn.position.y + 74, inn.size.x, 30), "%s道心印" % run.path_name(p).trim_suffix("道"), 24, th.c("ink_title"))
				th.txt_center(ui, "bold", Rect2(inn.position.x, inn.position.y + 108, inn.size.x, 22), "心印 +%d · 道痕 +%d" % [int(offer["insight_gain"]), int(offer["marks_gain"])], 13, th.readable_accent(pcol))
				th.bar(ui, Rect2(inn.position.x + 8, inn.position.y + 136, inn.size.x - 16, 15), float(next_ins) / 100.0, pcol, "心印 %d → %d" % [cur_ins, next_ins], 10)
				var m_dict: Dictionary = run.defs.paths.get("milestones", {}).get(p, {})
				var next_th := int(offer["milestone"])
				var unlocks := bool(offer["unlocks_milestone"])
				var progress_text := "心印圆满"
				if next_th > 0:
					th.draw_wrapped(ui, "body", inn.position + Vector2(8, 168), inn.size.x - 16,
						"%d 心印质变：%s" % [next_th, str(m_dict.get(str(next_th), m_dict.get(next_th, "")))],
						11, th.c("ink_primary"), 15.0, 4)
					progress_text = "本次开启 %d 心印质变" % next_th if unlocks else "距质变还差 %d 心印" % (next_th - next_ins)
				th.txt_center(ui, "bold", Rect2(inn.position.x, inn.end.y - 72, inn.size.x, 18), progress_text, 11, th.c("cinnabar") if unlocks else th.c("ink_muted"))
				th.seal_btn(ui, hits, "ins_pick:%s" % p, Rect2(inn.position.x + 12, inn.end.y - 46, inn.size.x - 24, 40), "参悟此道", true, 14)
			th.tab_btn(ui, hits, "ins_pick:skip", Rect2(box.position.x + box.size.x * 0.5 - 98, box.end.y - 54, 196, 38), "本次跳过参悟", false, true, 13)
			return
		var cw := (box.size.x - 80.0) / 3.0
		for i in range(run.insight_offers.size()):
			var p := str(run.insight_offers[i])
			var pcol: Color = run.path_color(p)
			var cr := Rect2(box.position.x + 24.0 + float(i) * (cw + 16.0), box.position.y + 84.0, cw, 316.0)
			ui.draw_rect(cr, th.c("bg_card_alt"), true)
			ui.draw_rect(Rect2(cr.position.x, cr.position.y, cr.size.x, 6.0), pcol, true)
			ui.draw_rect(cr, th.c("border_gold"), false, 2.0)
			var offer: Dictionary = run.preview_level_insight(p)
			var cur_ins := int(offer["current"])
			var next_ins := int(offer["after"])
			var ic_r := Rect2(cr.position.x + cr.size.x * 0.5 - 28, cr.position.y + 18, 56, 56)
			ui.draw_rect(ic_r, th.c("bg_card"), true)
			ui.draw_rect(ic_r, pcol, false, 1.4)
			paint.draw_vfx(ui, GU_VFX.resolve_path_proj(p), GU_VFX.SHEET_FRAMES, ic_r.get_center(), Vector2(44, 44))
			th.txt_center(ui, "brush", Rect2(cr.position.x, cr.position.y + 82, cr.size.x, 34), "%s道心印" % run.path_name(p).trim_suffix("道"), 24, th.c("ink_title"))
			th.txt_center(ui, "bold", Rect2(cr.position.x, cr.position.y + 120, cr.size.x, 24),
				"心印 +%d  ·  道痕 +%d" % [int(offer["insight_gain"]), int(offer["marks_gain"])], 14, th.c("accent"))
			th.bar(ui, Rect2(cr.position.x + 24, cr.position.y + 150, cr.size.x - 48, 16), float(next_ins) / 100.0,
				pcol, "心印 %d → %d / 100" % [cur_ins, next_ins], 10)
			var m_dict: Dictionary = run.defs.paths.get("milestones", {}).get(p, {})
			var next_th := int(offer["milestone"])
			var unlocks := bool(offer["unlocks_milestone"])
			var progress_text := "心印圆满"
			if next_th > 0:
				th.draw_wrapped(ui, "body", cr.position + Vector2(20, 184), cr.size.x - 40,
					"%d 心印质变  %s" % [next_th, str(m_dict.get(str(next_th), m_dict.get(next_th, "")))],
					11, th.c("ink_primary"), 16.0, 4)
				progress_text = "本次开启 %d 心印质变" % next_th if unlocks else "距质变还差 %d 心印" % (next_th - next_ins)
			th.txt_center(ui, "bold", Rect2(cr.position.x + 12, cr.position.y + 236, cr.size.x - 24, 18),
				progress_text, 11, th.c("accent") if unlocks else th.c("ink_muted"))
			th.btn(ui, hits, "ins_pick:%s" % p, Rect2(cr.position.x + 24, cr.position.y + 264, cr.size.x - 48, 40), "参悟此道", true, true, true, 14)

		var f_r := Rect2(box.position.x + 24, box.position.y + 422, box.size.x - 48, 84)
		th.panel(ui, f_r, "bg_sidebar", "border_warm", 1.2)
		th.txt(ui, "bold", f_r.position + Vector2(16, 22), "当前主修与已修流派心印", 12, th.c("ink_title"))
		var px := f_r.position.x + 16.0
		var shown := 0
		for pid in run.all_path_ids():
			var iv := int(run.insight.get(str(pid), 0))
			if iv > 0 and shown < 8:
				var pr := Rect2(px, f_r.position.y + 36, 118, 32)
				th.panel(ui, pr, "bg_card", "accent" if str(pid) == str(run.cult.get("main_path", "")) else "border_warm", 1.3)
				th.txt_center(ui, "bold", pr, "%s %d/100" % [run.path_name(str(pid)), iv], 11, th.c("ink_primary"))
				px += 126.0
				shown += 1
		th.btn(ui, hits, "ins_pick:skip", Rect2(box.position.x + box.size.x * 0.5 - 96, box.position.y + box.size.y - 60, 192, 38), "本次跳过参悟", false, true, false, 13)

	elif bool(run.pending_perk_pick):
		var pb: Rect2 = th.draw_scroll_h(ui, Rect2((vp.x - 1140.0) * 0.5, (vp.y - 580.0) * 0.5, 1140.0, 580.0)) if mcs else box
		th.txt_center(ui, "brush", Rect2(pb.position.x, pb.position.y + 12, pb.size.x, 38), "破转大典 · 自选一项空窍破境天赋", 28, th.c("ink_title"))
		var avail := CULT_V2.available_perk_ids(run.cult)
		var cw := (pb.size.x - 48.0) / 4.0
		for i in range(avail.size()):
			var pid := str(avail[i])
			var pk: Dictionary = CULT_V2.BREAKTHROUGH_PERKS[pid]
			var cr := Rect2(pb.position.x + 12.0 + float(i % 4) * (cw + 8.0), pb.position.y + 62.0 + float(int(i / 4)) * 172.0, cw, 160.0)
			th.panel(ui, cr, "bg_card_alt", "border_gold", 1.4)
			th.txt(ui, "bold", cr.position + Vector2(12, 26), "%d. %s" % [i + 1, str(pk["title"])], 15, th.c("ink_title"))
			th.draw_wrapped(ui, "body", cr.position + Vector2(12, 48), cr.size.x - 24, str(pk["desc"]), 11, th.c("ink_primary"), 16.0, 4)
			th.seal_btn(ui, hits, "perk_pick:%s" % pid, Rect2(cr.position.x + 12, cr.end.y - 42, cr.size.x - 24, 34), "刻入空窍", true, 12)


static func draw_end(game, ui: CanvasItem, _paint, vp: Vector2) -> void:
	var th = game.th
	var run = game.run
	var sim = game.sim
	var hits: Array = game.hits

	th.backdrop(ui, vp)
	var mcs: bool = th.is_mcs()
	var box: Rect2
	if mcs:
		box = th.draw_scroll_h(ui, Rect2((vp.x - 920.0) * 0.5, (vp.y - 540.0) * 0.5, 920.0, 540.0))
	else:
		box = Rect2((vp.x - 700) * 0.5, (vp.y - 460) * 0.5, 700, 460)
		th.panel(ui, box, "bg_card", "border_gold", 1.2)
		th.frame(ui, box)
	var won: bool = int(game.phase) == int(game.Phase.VICTORY)
	var result_title := "大功告成 · 傲立于世" if won else "身死道消"
	if not won and sim != null and bool(sim.aperture_ruptured):
		result_title = "空窍崩毁 · 身死道消"
	th.txt_center(ui, "brush", Rect2(box.position.x, box.position.y + 18, box.size.x, 46), result_title, 34, th.c("accent") if won else th.c("cinnabar"))
	th.divider(ui, box.position.x + 32, box.end.x - 32, box.position.y + 72)

	var stats_cards := [
		["镇守战场", str(run.arena.get("name", "")), "%s · 第 %d / %d 波" % [DIFFICULTY.profile(run.difficulty_id)["name"], run.wave, run.max_waves]],
		["空窍境界", CULT_V2.essence_stage_label(run.cult), run.aptitude_label()],
		["沙场战绩", "击杀 %d 敌" % run.kills_total, "持有元石 %d" % run.gold],
		["魂魄底蕴", str(SOUL.get_tier(float(run.soul.get("value", 10.0)))["name"]), "已领悟杀招 %d 式" % run.killer_moves.size()]
	]
	var cw := (box.size.x - 64.0 - 16.0) * 0.5
	for i in range(4):
		var sc: Array = stats_cards[i]
		var sr := Rect2(box.position.x + 32.0 + float(i % 2) * (cw + 16.0), box.position.y + 92.0 + float(int(i / 2)) * 80.0, cw, 68.0)
		th.panel(ui, sr, "bg_sidebar", "border_warm", 1.1)
		th.txt(ui, "body", sr.position + Vector2(14, 19), str(sc[0]), 11, th.c("ink_muted"))
		th.txt(ui, "bold", sr.position + Vector2(14, 41), str(sc[1]), 16, th.c("ink_title"))
		th.txt(ui, "body", sr.position + Vector2(14, 58), str(sc[2]), 11, th.c("accent"))

	# Out-of-run Meta Progress Summary ("本局蛊界志收获")
	var meta_box := Rect2(box.position.x + 32, box.position.y + 258, box.size.x - 64, 126 if mcs else 112)
	th.panel(ui, meta_box, "bg_card_alt", "border_gold", 1.2)
	th.txt(ui, "bold", meta_box.position + Vector2(14, 22), "本局蛊界志收获（纯记录与解锁，不加数值）", 12, th.c("ink_title"))
	var rep: Dictionary = game.last_run_meta_report
	var line1 := ""
	var line2 := ""
	var line3 := ""
	if not rep.is_empty():
		var parts1 := PackedStringArray()
		for a in rep.get("new_achievements", []):
			parts1.append("「%s」" % str(a.get("name", "")))
		line1 = ("新达成成就：" + "、".join(parts1)) if not parts1.is_empty() else "本局未新增成就"
		var parts2 := PackedStringArray()
		for u in rep.get("new_unlocks", []):
			parts2.append(str(u))
		line2 = ("新解锁内容：" + "、".join(parts2)) if not parts2.is_empty() else "当前进度：成就 %d/%d · 蛊虫图鉴 %d/%d" % [
			game.meta.achievement_count(), game.meta.ACHIEVEMENTS.size(), game.meta.gu_codex_count(), game.defs.weapons.size()]
		var parts3 := PackedStringArray()
		if not (rep.get("new_gu", []) as Array).is_empty():
			parts3.append("新收录蛊虫 +%d" % (rep["new_gu"] as Array).size())
		if not (rep.get("new_km", []) as Array).is_empty():
			parts3.append("新收录杀招 +%d" % (rep["new_km"] as Array).size())
		if not (rep.get("new_physiques", []) as Array).is_empty():
			parts3.append("新收录十绝体 +%d" % (rep["new_physiques"] as Array).size())
		for rec_s in rep.get("new_records", []):
			parts3.append("新纪录：" + str(rec_s))
		line3 = " · ".join(parts3) if not parts3.is_empty() else "总战绩：出征 %d 局 · 通关 %d 局 · 累计击杀 %d" % [
			int(game.meta.stats["runs_played"]), int(game.meta.stats["runs_won"]), int(game.meta.stats["total_kills"])]
	else:
		line1 = "累计出征 %d 局 · 通关 %d 局 · 累计斩敌 %d" % [
			int(game.meta.stats["runs_played"]), int(game.meta.stats["runs_won"]), int(game.meta.stats["total_kills"])]
		line2 = "成就 %d / %d · 蛊虫图鉴 %d / %d · 杀招 %d / %d" % [
			game.meta.achievement_count(), game.meta.ACHIEVEMENTS.size(), game.meta.gu_codex_count(),
			game.defs.weapons.size(), game.meta.km_codex_count(), game.defs.killer_moves.size()]
		line3 = "当前佩戴称号：" + (str(game.meta.equipped_title) if not str(game.meta.equipped_title).is_empty() else "未佩戴")
	th.draw_wrapped(ui, "bold", meta_box.position + Vector2(14, 46), meta_box.size.x - 28, line1, 11, th.c("cinnabar") if mcs else th.c("accent"), 15.0, 2)
	th.draw_wrapped(ui, "body", meta_box.position + Vector2(14, 72), meta_box.size.x - 28, line2, 11, th.c("ink_primary"), 15.0, 2)
	th.draw_wrapped(ui, "body", meta_box.position + Vector2(14, 98), meta_box.size.x - 28, line3, 11, th.c("ink_muted"), 15.0, 1)

	var btn_y := box.end.y - 58.0
	var bw5 := (box.size.x - 64.0 - 40.0) / 5.0
	th.seal_btn(ui, hits, "restart", Rect2(box.position.x + 32, btn_y, bw5, 46), "重整旗鼓", true, 15)
	th.tab_btn(ui, hits, "bt_hub", Rect2(box.position.x + 32 + bw5 + 10, btn_y, bw5, 46), "青茅大厅", false, true, 14)
	th.tab_btn(ui, hits, "open_meta", Rect2(box.position.x + 32 + (bw5 + 10) * 2, btn_y, bw5, 46), "查看蛊界志", false, true, 14)
	th.tab_btn(ui, hits, "shop_stats", Rect2(box.position.x + 32 + (bw5 + 10) * 3, btn_y, bw5, 46), "蛊师属性 [P]", false, true, 14)
	th.tab_btn(ui, hits, "back_title", Rect2(box.position.x + 32 + (bw5 + 10) * 4, btn_y, bw5, 46), "返回标题", false, true, 14)
