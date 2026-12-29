extends RefCounted

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")


static func _aperture_value(ui: CanvasItem, th, r: Rect2, label: String, value: String, highlighted := false) -> void:
	var y: float = r.position.y + r.size.y * 0.5 + 4.0
	th.txt(ui, "body", Vector2(r.position.x + 2, y), label, 12, th.c("ink_muted"))
	var font: Font = th.font("bold")
	var width: float = font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	th.txt(ui, "bold", Vector2(r.end.x - width - 2, y), value, 13,
		th.c("accent") if highlighted else th.c("ink_primary"))


static func draw_aperture(_comp, ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	var mcs: bool = th.is_mcs()
	var ar := r
	if mcs:
		ar = th.draw_scroll_h(ui, Rect2(r.position.x - 40, r.position.y - 16, r.size.x + 80, r.size.y + 32))
	else:
		th.panel(ui, r, "bg_card", "border_gold", 1.0)
		th.frame(ui, r)
	var cult: Dictionary = run.cult
	var rank := clampi(int(cult.get("zhuanshu", 1)), 1, 5)
	var stage := clampi(int(cult.get("jieduan", 1)), 1, 4)
	var essence := float(cult.get("zhenyuan", 0.0))
	var capacity := maxf(1.0, float(cult.get("zuida_zhenyuan", 440.0)))
	var sea_ratio := clampf(essence / capacity, 0, 1)
	var stage_color: Color = run.essence_color()
	var brass: Color = th.c("border_gold")
	var muted: Color = th.c("ink_muted")
	var content_y: float = ar.position.y + (52.0 if mcs else 73.0)
	var footer_y: float = ar.end.y - (66.0 if mcs else 86.0)
	var x: float = ar.position.x + (14.0 if mcs else 24.0)
	var right_edge: float = ar.end.x - (14.0 if mcs else 24.0)
	var left := Rect2(x, content_y, 230 if mcs else 246, footer_y - content_y - 10.0)
	var middle := Rect2(left.end.x + (18.0 if mcs else 24.0), content_y, 340 if mcs else 386, left.size.y)
	var right := Rect2(middle.end.x + (18.0 if mcs else 24.0), content_y, right_edge - middle.end.x - (18.0 if mcs else 24.0), left.size.y)
	ui.draw_line(Vector2(x, content_y - 10), Vector2(right_edge, content_y - 10), brass, 1.0)
	ui.draw_line(Vector2(x, footer_y), Vector2(right_edge, footer_y), brass, 1.0)
	for edge in [left.end.x + (9.0 if mcs else 12.0), middle.end.x + (9.0 if mcs else 12.0)]:
		ui.draw_line(Vector2(edge, content_y), Vector2(edge, footer_y - 10), th.c("border_warm"), 1.0)
		ui.draw_rect(Rect2(edge - 1.5, content_y - 1.5, 3, 3), brass)
		ui.draw_rect(Rect2(edge - 1.5, footer_y - 11.5, 3, 3), brass)

	th.txt(ui, "brush", Vector2(x + 3, ar.position.y + (32 if mcs else 41)), "空  窍", 28 if mcs else 30, th.c("ink_title"))
	var dao_tag := "硬核道途" if str(run.dao_mode) == "hardcore" else "休闲道途"
	th.txt(ui, "body", Vector2(x + 108, ar.position.y + (30 if mcs else 38)), "%s · %s" % [run.essence_stage_label(), dao_tag], 13 if mcs else 14, th.c("ink_primary"))
	_aperture_value(ui, th, Rect2(right_edge - 175, ar.position.y + (6 if mcs else 15), 174, 34), "持有元石", "%d" % run.gold)
	var shop_y: float = ar.position.y + (9.0 if mcs else 18.0)
	if EXTREME.is_active_extreme(cult):
		var fortify := "item_ri_eternal_aperture_gu"
		var covered := int(run.items.get(fortify, 0)) > 0
		th.btn(ui, hits, "apt_fortify", Rect2(right_edge - 476, shop_y, 140, 30),
			"永固加固已备" if covered else "永固加固 · %d石" % int(run.defs.items_by_id[fortify]["value"]),
			covered, run.can_buy_aperture_item(fortify), false, 12)
	if rank == 1 and capacity >= 800.0:
		var lotus := "item_ri_heavenly_essence_lotus"
		var owned_lotus := int(run.items.get(lotus, 0)) > 0
		th.btn(ui, hits, "apt_lotus", Rect2(right_edge - 326, shop_y, 140, 30),
			"天元宝莲已持有" if owned_lotus else "天元宝莲 · %d石" % int(run.defs.items_by_id[lotus]["value"]),
			owned_lotus, run.can_buy_aperture_item(lotus), false, 12)
	th.txt(ui, "bold", left.position + Vector2(1, 19), "空窍根基", 15, th.c("ink_title"))
	var natal: Dictionary = run.natal_gu_profile()
	var main_path := str(cult.get("main_path", ""))
	var affiliations := [
		["资质", run.aptitude_label()],
		["主修流派", run.path_name(main_path) if not main_path.is_empty() else "尚未立道"],
		["本命蛊", str(natal["name"])],
		["本阶耗元倍率", "%.0f%%" % (CULT_V2.V2_STAGE_COST_FACTORS[stage - 1] * 100.0)],
	]
	for i in range(affiliations.size()):
		var line: Array = affiliations[i]
		var lr := Rect2(left.position + Vector2(0, 31 + i * 40), Vector2(left.size.x, 35))
		_aperture_value(ui, th, lr, str(line[0]), str(line[1]))
	th.draw_wrapped(ui, "body", left.position + Vector2(0, 209), left.size.x, str(natal["detail"]), 12, muted, 17.0, 2)
	var bc_list: Array = run.body_cultivation_entries()
	if not bc_list.is_empty():
		var bc_parts := PackedStringArray()
		for be in bc_list:
			bc_parts.append("%s %s" % [str(be["label"]), str(be["bonus"])])
		th.txt(ui, "body", left.position + Vector2(0, 238), "常驻淬体：" + " · ".join(bc_parts), 10, th.c("accent"))
	ui.draw_line(left.position + Vector2(0, 244), left.position + Vector2(left.size.x, 244), th.c("border_warm"), 1.0)
	if EXTREME.is_active_extreme(cult):
		var profile := EXTREME.get_profile(EXTREME.get_physique_key(cult))
		var pressure := float(cult.get("yali", 0.0))
		var tier := EXTREME.get_pressure_tier(cult)
		var ext_y := 254.0 if mcs else 269.0
		th.txt(ui, "bold", left.position + Vector2(0, ext_y), "十绝空窍", 14 if mcs else 15, th.c("ink_title"))
		_aperture_value(ui, th, Rect2(left.position + Vector2(0, ext_y + 7), Vector2(left.size.x, 28)),
			"窍壁压力", "%.0f / 100 · %s" % [pressure, EXTREME.get_pressure_tier_label(tier)])
		th.bar(ui, Rect2(left.position + Vector2(0, ext_y + 38), Vector2(left.size.x, 5)),
			pressure / 100.0, Color("d56f56") if tier >= 2 else Color("cfa45f"))
		th.draw_wrapped(ui, "body", left.position + Vector2(0, ext_y + 58), left.size.x,
			str(profile.get("desc", "")), 10 if mcs else 11, muted, 13.5 if mcs else 15.0, 3 if mcs else 4)
		var sup_y := minf(left.size.y - 36.0, 364.0 if mcs else 400.0)
		var suppress: Dictionary = run.extreme_suppression_quote()
		if run.can_yin_yang_turn():
			var bw := (left.size.x - 6.0) * 0.5
			th.btn(ui, hits, "apt_suppress", Rect2(left.position + Vector2(0, sup_y), Vector2(bw, 34)),
				"镇压-%d·%d石" % [suppress["relief"], suppress["cost"]], false, bool(suppress["available"]) and run.gold >= int(suppress["cost"]), false, 11)
			th.btn(ui, hits, "apt_yin_yang_turn", Rect2(left.position + Vector2(bw + 6.0, sup_y), Vector2(bw, 34)),
				"阴阳转身·甲900", false, true, false, 11)
		else:
			th.btn(ui, hits, "apt_suppress", Rect2(left.position + Vector2(0, sup_y), Vector2(left.size.x, 34)),
				"镇压 -%d · %d元石" % [suppress["relief"], suppress["cost"]], false, bool(suppress["available"]) and run.gold >= int(suppress["cost"]), false, 12)
	else:
		th.txt(ui, "bold", left.position + Vector2(0, 269), "四阶耗元", 15, th.c("ink_title"))
		for i in range(4):
			_aperture_value(ui, th, Rect2(left.position + Vector2(0, 275 + i * 35), Vector2(left.size.x, 30)),
				CULT_V2.JIEDUAN_NAMES[i + 1], "%.0f%%" % (CULT_V2.V2_STAGE_COST_FACTORS[i] * 100.0), i + 1 == stage)

	th.txt_center(ui, "bold", Rect2(middle.position, Vector2(middle.size.x, 22)), "元海", 15, th.c("ink_title"))
	var center := middle.position + Vector2(middle.size.x * 0.5, 118.0 if mcs else 143.0)
	var radius := 101.0
	if mcs:
		th.draw_astrolabe(ui, center, 210.0)
		var sea_r := 45.0
		ui.draw_circle(center, sea_r + 2.0, Color("123d39"), true, -1, true)
		paint.draw_file(ui, "res://art/mod/ui/ui_aperture_sea.png", center, Vector2.ONE * (sea_r * 2.0))
		ui.draw_arc(center, sea_r + 3.0, -PI * 0.5, -PI * 0.5 + TAU * sea_ratio, 64, stage_color, 3.0, true)
	else:
		ui.draw_circle(center + Vector2(0, 3), radius + 9, Color(0.013, 0.044, 0.045, 0.8), true, -1, true)
		ui.draw_circle(center, radius + 2, Color("123d39"), true, -1, true)
		if not paint.draw_file(ui, "res://art/mod/ui/ui_aperture_sea.png", center, Vector2.ONE * (radius * 2.0)):
			ui.draw_circle(center, radius - 4, stage_color.darkened(0.52), true, -1, true)
			ui.draw_arc(center + Vector2(-12, -18), 31, PI * 0.10, PI * 1.45, 34, stage_color, 4, true)
		ui.draw_arc(center, radius + 2, 0, TAU, 96, brass, 2.0, true)
		ui.draw_arc(center, radius + 8, 0, TAU, 96, th.c("border_warm"), 1.8, true)
		if sea_ratio > 0.0:
			ui.draw_arc(center, radius + 8, -PI * 0.5, -PI * 0.5 + TAU * sea_ratio, 96,
				stage_color.lightened(0.20), 2.5, true)
	var num_y := 228.0 if mcs else 264.0
	th.txt_center(ui, "bold", Rect2(middle.position + Vector2(0, num_y), Vector2(middle.size.x, 32)),
		"%.0f / %.0f 真元" % [essence, capacity], 24 if mcs else 27, th.c("ink_primary"))
	var purified := CULT_V2.get_purified_essence(cult)
	var sea_detail := "元海充盈 %.0f%%" % (sea_ratio * 100.0) if purified <= 0.0 else "精元 %.0f · 催蛊与破境 ×2.4" % purified
	th.txt_center(ui, "body", Rect2(middle.position + Vector2(0, num_y + 32), Vector2(middle.size.x, 20)), sea_detail, 12, th.c("accent"))
	var progress := float(cult.get("xiulian_current", 0.0))
	var progress_needed := maxf(1.0, float(cult.get("xiulian_target", 340.0)))
	var info_rect := Rect2(middle.position + Vector2(12, num_y + 58), Vector2(middle.size.x - 24, 22))
	_aperture_value(ui, th, info_rect, "窍壁修为", "%.0f / %.0f" % [progress, progress_needed])
	th.bar(ui, Rect2(info_rect.position + Vector2(0, 24), Vector2(info_rect.size.x, 6)), progress / progress_needed, th.c("accent"))
	if rank < 5:
		var needed := maxf(1.0, CULT_V2.get_breakthrough_required(rank))
		var invested := float(cult.get("breakthrough_invested", 0.0))
		info_rect.position.y += 42 if mcs else 49
		_aperture_value(ui, th, info_rect, "破境蓄元", "%.0f / %.0f 等效元" % [invested, needed])
		th.bar(ui, Rect2(info_rect.position + Vector2(0, 24), Vector2(info_rect.size.x, 6)), invested / needed, brass)
		if stage < 4:
			th.txt(ui, "body", Vector2(middle.position.x + 12, info_rect.position.y + 46), "小境界至巅峰后可灌注破境蓄元", 11, muted)
	else:
		th.txt(ui, "bold", Vector2(middle.position.x + 12, info_rect.position.y + 46), "凡转修行已至五转", 13, th.c("ink_title"))

	th.txt(ui, "bold", right.position + Vector2(1, 19), "调息与修持", 15, th.c("ink_title"))
	var w := (right.size.x - 9.0) * 0.5
	var ctrl := right.position + Vector2(0, 33)
	th.btn(ui, hits, "apt_push", Rect2(ctrl, Vector2(w, 37)), "静修 +35% · 12 元石", false, run.can_push_cultivation(), false, 13)
	th.btn(ui, hits, "apt_ess", Rect2(ctrl + Vector2(w + 9, 0), Vector2(w, 37)), "温养 +100 真元 · 10 元石",
		false, essence < capacity - 1.0 and run.gold >= 10, false, 13)
	th.btn(ui, hits, "apt_purify", Rect2(ctrl + Vector2(0, 44), Vector2(w, 37)), "酒虫提纯 · 100 普元转 50 精元",
		false, CULT_V2.can_purify_liquor(cult, run.items), false, 12)
	th.btn(ui, hits, "apt_stab", Rect2(ctrl + Vector2(w + 9, 44), Vector2(w, 37)),
		"温壁增效 · 当前 %.0f%%" % (float(cult.get("stabilize_bonus", 0.0)) * 100.0),
		false, rank < 5 and run.gold >= 14 * rank, false, 12)
	var policy := str(cult.get("essence_policy", "balanced"))
	th.btn(ui, hits, "cycle_policy", Rect2(ctrl + Vector2(0, 88), Vector2(w, 34)),
		"耗元策略 · " + str(CULT_V2.POLICY_LABELS.get(policy, "均衡")), true, true, false, 12)
	var auto_stone := bool(cult.get("auto_stone", true))
	th.btn(ui, hits, "toggle_auto_stone", Rect2(ctrl + Vector2(w + 9, 88), Vector2(w, 34)),
		"自动碎石 · " + ("开" if auto_stone else "关"), auto_stone, true, false, 12)

	var owned_perks: Array = cult.get("perks", [])
	var pk_top := 172.0 if mcs else 186.0
	var pk_step := 47.0 if mcs else 58.0
	var pk_h := 43.0 if mcs else 51.0
	th.txt(ui, "bold", right.position + Vector2(0, pk_top), "破境天赋  %d / %d" %
		[owned_perks.size(), CULT_V2.BREAKTHROUGH_PERK_ORDER.size()], 14 if mcs else 15, th.c("ink_title"))
	for i in range(CULT_V2.BREAKTHROUGH_PERK_ORDER.size()):
		var key: String = CULT_V2.BREAKTHROUGH_PERK_ORDER[i]
		var perk: Dictionary = CULT_V2.BREAKTHROUGH_PERKS[key]
		var owned := owned_perks.has(key)
		var tile := Rect2(right.position + Vector2((i % 2) * (w + 9.0), pk_top + 11.0 + floori(i / 2.0) * pk_step), Vector2(w, pk_h))
		th.panel(ui, tile, "bg_card_alt" if owned else "bg_sidebar", "accent" if owned else "border_warm", 1.0)
		th.txt(ui, "bold", tile.position + Vector2(8, 15), str(perk["title"]), 11 if mcs else 12, th.c("accent") if owned else th.c("ink_primary"))
		th.draw_wrapped(ui, "body", tile.position + Vector2(8, 28), w - 16, str(perk["desc"]), 10, muted, 11.5, 2)

	var ladder_w := (right.position.x - x - 22.0 - 4 * 7.0) / 5.0
	for i in range(5):
		var rung := Rect2(x + i * (ladder_w + 7.0), footer_y + 10.0, ladder_w, 46)
		var is_rank := i + 1 == rank
		th.panel(ui, rung, "bg_card_alt" if is_rank else "bg_sidebar", "border_gold" if is_rank else "border_warm", 1.0)
		ui.draw_rect(Rect2(rung.position + Vector2(2, 2), Vector2(rung.size.x - 4, 2)), CULT_V2.ESSENCE_STAGE_COLORS[i + 1][0])
		th.txt_center(ui, "bold", Rect2(rung.position + Vector2(0, 6), Vector2(ladder_w, 18)), CULT_V2.ZHUAN_NAMES[i + 1], 11,
			th.c("ink_title") if is_rank else th.c("ink_primary"))
		var rank_detail := CULT_V2.JIEDUAN_NAMES[stage] if is_rank else ("已圆满" if i + 1 < rank else "尚未踏入")
		th.txt_center(ui, "body", Rect2(rung.position + Vector2(0, 25), Vector2(ladder_w, 17)), rank_detail, 10, muted)
	var footer_ctrl := Vector2(right.position.x, footer_y + 11.0)
	th.btn(ui, hits, "apt_invest", Rect2(footer_ctrl, Vector2(w, 44)), "灌注真元",
		false, CULT_V2.can_invest_breakthrough(cult), false, 14)
	var breakthrough_label := "破境 · 升 %d 转" % (rank + 1) if rank < 5 else "已至五转"
	th.btn(ui, hits, "apt_break", Rect2(footer_ctrl + Vector2(w + 9, 0), Vector2(w, 44)),
		breakthrough_label, false, CULT_V2.can_breakthrough(cult), true, 15)


static func draw_soul(_comp, ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	var mcs: bool = th.is_mcs()
	var sr := r
	if mcs:
		sr = th.draw_scroll_h(ui, Rect2(r.position.x - 40, r.position.y - 16, r.size.x + 80, r.size.y + 32))
	else:
		th.panel(ui, r, "bg_card", "border_gold", 1.0)
		th.frame(ui, r)

	var soul: Dictionary = run.soul
	var sval := float(soul.get("value", 10.0))
	var stier := SOUL.get_tier(sval)
	var stier_idx := int(stier.get("index", 0))
	var brass: Color = th.c("border_gold")
	var ops_left := SOUL.MAX_SHOP_OPS_V2 - int(soul.get("shop_ops_wave", 0))

	var x: float = sr.position.x + (14.0 if mcs else 24.0)
	var right_edge: float = sr.end.x - (14.0 if mcs else 24.0)
	var content_y: float = sr.position.y + (50.0 if mcs else 66.0)
	var s_atk_cur := 4 if stier_idx >= 5 else (3 if stier_idx >= 3 else (2 if stier_idx >= 1 else 1))
	th.txt(ui, "brush", Vector2(x + 2, sr.position.y + (30 if mcs else 40)), "魂  魄", 26 if mcs else 28, th.c("ink_title"))
	th.txt(ui, "body", Vector2(x + 106, sr.position.y + (29 if mcs else 38)), "%s · 一心%d用 · 攻%d槽" % [str(stier["name"]), s_atk_cur, s_atk_cur], 13 if mcs else 14, th.c("ink_primary"))
	_aperture_value(ui, th, Rect2(right_edge - 210, sr.position.y + (6 if mcs else 14), 210, 34), "本波可魂修", "%d / %d 次" % [maxi(0, ops_left), SOUL.MAX_SHOP_OPS_V2], ops_left > 0)
	ui.draw_line(Vector2(x, content_y - 8), Vector2(right_edge, content_y - 8), brass, 1.0)

	var split_x: float = sr.position.x + sr.size.x * 0.44
	ui.draw_line(Vector2(split_x, content_y), Vector2(split_x, sr.end.y - 12), th.c("border_warm"), 1.0)
	ui.draw_rect(Rect2(split_x - 1.5, content_y - 1.5, 3, 3), brass)
	ui.draw_rect(Rect2(split_x - 1.5, sr.end.y - 13.5, 3, 3), brass)

	var left := Rect2(x, content_y, split_x - x - 16.0, sr.end.y - content_y - 10.0)
	var right := Rect2(split_x + 16.0, content_y, right_edge - split_x - 16.0, left.size.y)

	var soul_col := Color("b84444") if (mcs and SOUL.is_injured(soul)) else (Color("6e45b8") if mcs else (Color("e66e6e") if SOUL.is_injured(soul) else Color("a97df5")))
	var ctr := Vector2(left.position.x + left.size.x * 0.5, left.position.y + (102.0 if mcs else 126.0))
	var m_rad := 104.0
	var snext := float(stier.get("next_min", 6000.0))
	var s_prog := clampf(sval / maxf(1.0, snext), 0.04, 1.0)
	if mcs:
		th.draw_astrolabe(ui, ctr, 200.0)
		ui.draw_arc(ctr, 48.0, -PI * 0.5, -PI * 0.5 + TAU * s_prog, 64, soul_col, 3.0, true)
		paint.draw_file(ui, SOUL.get_portrait_path(soul), ctr, Vector2(106, 106))
	else:
		ui.draw_circle(ctr + Vector2(0, 3), m_rad + 10.0, Color(0.015, 0.012, 0.032, 0.65), true, -1, true)
		ui.draw_circle(ctr, m_rad + 4.0, Color(soul_col.r, soul_col.g, soul_col.b, 0.14), true, -1, true)
		ui.draw_circle(ctr, m_rad * 0.86, Color(soul_col.r, soul_col.g, soul_col.b, 0.16), true, -1, true)
		for ti in range(24):
			var ta := float(ti) * (TAU / 24.0)
			var t_in := m_rad + 6.0
			var t_out := m_rad + (13.0 if ti % 6 == 0 else 9.0)
			ui.draw_line(ctr + Vector2(cos(ta), sin(ta)) * t_in, ctr + Vector2(cos(ta), sin(ta)) * t_out, Color(brass, 0.72 if ti % 6 == 0 else 0.32), 1.4 if ti % 6 == 0 else 1.0)
		ui.draw_arc(ctr, m_rad + 2.0, 0.0, TAU, 72, brass, 1.8, true)
		ui.draw_arc(ctr, m_rad + 7.0, -PI * 0.5, -PI * 0.5 + TAU * s_prog, 72, soul_col, 2.6, true)
		paint.draw_file(ui, SOUL.get_portrait_path(soul), ctr, Vector2(194, 194))
	var stat_y := 206.0 if mcs else 244.0
	th.txt_center(ui, "bold", Rect2(left.position.x, left.position.y + stat_y, left.size.x, 20), "生命+%d · 全伤+%d%% · 魂抗 %.0f%% · 魂兽上限 %d" % [int(stier["max_hp"]), int(stier["pct"]), float(stier["resist"]) * 100.0, int(stier["summon_cap"])], 11 if mcs else 12, th.c("accent"))

	var sl_top := 230.0 if mcs else 272.0
	var sl_r := Rect2(left.position.x, left.position.y + sl_top, left.size.x, left.size.y - sl_top - 2.0)
	th.panel(ui, sl_r, "bg_sidebar", "border_warm", 1.1)
	th.txt(ui, "bold", sl_r.position + Vector2(12, 20), "七阶魂魄境界阶梯", 12, th.c("ink_title"))
	var row_h := maxf(21.0, (sl_r.size.y - 34.0) / float(SOUL.TIERS.size()))
	for ti in range(SOUL.TIERS.size()):
		var tinfo: Dictionary = SOUL.TIERS[ti]
		var tr_r := Rect2(sl_r.position.x + 10, sl_r.position.y + 28.0 + float(ti) * row_h, sl_r.size.x - 20, row_h - 3.0)
		var is_cur := (ti == stier_idx)
		var is_past := (ti < stier_idx)
		if is_cur:
			ui.draw_rect(tr_r, Color(0.55, 0.30, 0.85, 0.24), true)
			ui.draw_rect(tr_r, Color("b48cf7"), false, 1.3)
		elif ti % 2 == 0:
			ui.draw_rect(tr_r, th.c("bg_card"), true)
		th.txt(ui, "bold", tr_r.position + Vector2(8, tr_r.size.y * 0.68), "%s%s" % ["▶ " if is_cur else ("✓ " if is_past else "· "), str(tinfo["name"])], 11, th.c("accent") if is_cur else (th.c("ink_primary") if is_past else th.c("ink_muted")))
		th.txt(ui, "body", tr_r.position + Vector2(118, tr_r.size.y * 0.68), "门槛 %.0f" % float(tinfo["min"]), 10, th.c("ink_muted"))
		var atk_unlock := 4 if ti >= 5 else (3 if ti >= 3 else (2 if ti >= 1 else 1))
		th.txt(ui, "body", tr_r.position + Vector2(tr_r.size.x - 196, tr_r.size.y * 0.68), "%d用 · 攻%d槽 · 伤+%d%% · 兽%d" % [atk_unlock, atk_unlock, int(tinfo["pct"]), int(tinfo["summon_cap"])], 10, th.c("accent") if is_cur else th.c("ink_muted"))

	var rx: float = right.position.x + 4.0
	var ry: float = right.position.y + 18.0
	var rw: float = right.size.x - 8.0
	th.txt(ui, "bold", Vector2(rx, ry), "魂海底蕴与清浊状态", 15, th.c("ink_title"))
	ry += 14.0
	th.bar(ui, Rect2(rx, ry, rw, 25), sval / maxf(1.0, snext), Color("8b5cd4"), "魂魄底蕴 %.0f / %.0f (%s)" % [sval, snext, str(stier["name"])], 12)
	ry += 34.0
	var imp := float(soul.get("impurity", 0.0))
	var eff := SOUL.impurity_efficiency(imp)
	th.bar(ui, Rect2(rx, ry, rw, 23), imp / 100.0, Color("c48c3b"), "魂魄杂浊 %.0f%% · 吸收效率 %.0f%%" % [imp, eff * 100.0], 11)
	ry += 31.0
	var inj := float(soul.get("injury", 0.0))
	th.bar(ui, Rect2(rx, ry, rw, 23), inj / 100.0, Color("d94a4a"), "魂魄损伤 %.0f%% %s" % [inj, "【重伤-15%全伤！】" if SOUL.is_injured(soul) else "(≥60%触发重伤)"], 11)
	ry += 36.0
	th.divider(ui, rx, rx + rw, ry, false)
	ry += 22.0

	th.txt(ui, "bold", Vector2(rx, ry), "三法魂修（每波限 %d 次）" % SOUL.MAX_SHOP_OPS_V2, 15, th.c("ink_title"))
	ry += 14.0

	var has_guts := int(run.items.get("item_ri_guts_gu", 0)) > 0
	var pn := SOUL.preview_nourish(soul, has_guts)
	var pr := SOUL.preview_refine(soul)
	var ps := SOUL.preview_soothe(soul)

	var methods := [
		{"id": "soul_nourish", "title": "1. 凝炼壮魂 · %d 元石" % int(pn["price"]), "desc": "魂魄 +%.0f（受杂浊效率折算，附增少许杂浊）%s" % [float(pn["gain"]), " [胆识蛊减费提产!]" if has_guts else ""], "btn": "凝炼", "ok": bool(pn["ok"]) and run.gold >= int(pn["price"]), "col": Color("a97df5")},
		{"id": "soul_refine", "title": "2. 澄魂祛杂 · %d 元石" % int(pr["price"]), "desc": "清除杂浊 25%，恢复吸收效率（附加约14%轻微魂伤）", "btn": "澄魂", "ok": bool(pr["ok"]) and run.gold >= int(pr["price"]), "col": Color("d9a35f")},
		{"id": "soul_soothe", "title": "3. 养魂安魄 · %d 元石" % int(ps["price"]), "desc": "直接抚平 35% 魂魄损伤，解除重伤减益", "btn": "安魄", "ok": bool(ps["ok"]) and run.gold >= int(ps["price"]), "col": Color("6ce6cd")},
	]
	for mi in range(methods.size()):
		var m: Dictionary = methods[mi]
		var mc := Rect2(rx, ry + float(mi) * 74.0, rw, 64.0)
		var ok_m: bool = bool(m["ok"])
		th.panel(ui, mc, "bg_card_alt" if ok_m else "bg_sidebar", "border_gold" if ok_m else "border_warm", 1.2)
		ui.draw_rect(Rect2(mc.position.x + 1, mc.position.y + 1, 4.0, mc.size.y - 2), m["col"] if ok_m else th.c("border_warm"), true)
		th.txt(ui, "bold", mc.position + Vector2(14, 24), str(m["title"]), 14, th.c("ink_title") if ok_m else th.c("ink_muted"))
		th.txt(ui, "body", mc.position + Vector2(14, 46), str(m["desc"]), 11, th.c("ink_primary") if ok_m else th.c("ink_muted"))
		th.btn(ui, hits, str(m["id"]), Rect2(mc.end.x - 124, mc.position.y + 13, 110, 38), str(m["btn"]) if ok_m else "不可用", ok_m, ok_m, ok_m, 13)

	var sr_y := ry + 228.0
	var sr_h: float = right.end.y - sr_y - 4.0
	if sr_h >= 72.0:
		var sr_box := Rect2(rx, sr_y, rw, sr_h)
		th.panel(ui, sr_box, "bg_sidebar", "border_gold", 1.1)
		th.txt(ui, "bold", sr_box.position + Vector2(14, 21), "魂魄增益与修持规则", 13, th.c("ink_title"))
		var is_hu_xian: bool = (str(run.arena_id) == "hu_immortal")
		var rule_lines := "· 魂兽召阵上限：%d 只  |  重伤阈值：≥60%%（-15%% 全伤并显现裂魂立绘）\n· 胆识蛊加成：%s  |  狐仙福地：%s\n· 每波战斗最多摄取 %d 份魂魄；杂浊 >30%% 效率 75%%，>60%% 效率 50%%。" % [
			int(stier["summon_cap"]),
			"已激活（凝炼减费提产）" if has_guts else "未持有",
			"当前福地 · 双倍摄魂" if is_hu_xian else "非狐仙福地",
			SOUL.MAX_WAVE_CAPTURES
		]
		th.draw_wrapped(ui, "body", sr_box.position + Vector2(14, 40), sr_box.size.x - 28, rule_lines, 11, th.c("ink_primary"), 17.0, 4)
