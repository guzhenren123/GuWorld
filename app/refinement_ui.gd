extends RefCounted

const REFINE = preload("res://rules/brotato/refinement_system.gd")

var session: Dictionary = {}
var outcome: Dictionary = {}
var elapsed := 0.0
var feedback := ""
var feedback_col := Color.WHITE
var feedback_t := 0.0
var flight := {}


func is_open() -> bool:
	return not session.is_empty()


func open_session(s: Dictionary) -> void:
	session = s
	outcome = s.get("outcome", {})
	elapsed = 0.0
	feedback = ""
	feedback_t = 0.0
	flight = {}


func close() -> void:
	session = {}
	outcome = {}
	flight = {}


func tick(dt: float, run: Object, paused: bool) -> void:
	if session.is_empty() or paused:
		return
	elapsed += dt
	if feedback_t > 0.0:
		feedback_t = maxf(0.0, feedback_t - dt)
	var ph: String = str(session.get("phase", ""))
	if ph == "orbiting":
		REFINE.tick_orbit(session, dt)
	elif ph == "forging" and outcome.is_empty():
		outcome = run.finish_orbit_refinement(session)
		var st: String = str(outcome.get("status", "exploded"))
		if st == "success":
			if bool(outcome.get("all_perfect", false)):
				feedback = "炼成 · 全环契合！"
				feedback_col = Color("ffd166")
			else:
				feedback = "炼蛊大成！"
				feedback_col = Color("72e6b8")
		elif bool(outcome.get("exploded_by_agitation", false)):
			feedback = "躁动爆炉 · 炼制失败！"
			feedback_col = Color("ff4d4d")
		else:
			feedback = "炸炉反噬 · 炼制失败"
			feedback_col = Color("ff6565")
		feedback_t = 1.6


func trigger_drop(run: Object) -> bool:
	if session.is_empty():
		return false
	if str(session.get("phase", "")) != "orbiting":
		return false
	var slots: Array = session["slots"]
	var idx: int = int(session["active_index"])
	var prev_icon := ""
	var prev_ang := 0.0
	var prev_ratio := 0.5
	if idx >= 0 and idx < slots.size():
		var sl: Dictionary = slots[idx]
		prev_icon = str(sl.get("icon", ""))
		prev_ang = float(sl.get("angle", 0.0))
		prev_ratio = float(sl.get("ring_ratio", 0.5))
	var res := REFINE.trigger_drop(session)
	if not bool(res.get("ok", false)):
		return false
	var gr: String = str(res.get("grade", "miss"))
	if bool(res.get("exploded", false)):
		feedback = "炉躁动满值 · 炸炉!"
		feedback_col = Color("ff4d4d")
	elif bool(res.get("suppressed", false)):
		feedback = "魂念镇压 · 抵消躁动!"
		feedback_col = Color("9ad8ff")
	elif bool(res.get("hit_impurity", false)):
		feedback = "误中杂质! 躁动 +28"
		feedback_col = Color("ff5c5c")
	elif gr == "perfect":
		feedback = "完美契合! 躁动 -12" if not bool(session.get("all_perfect", false)) else "全槽完美无暇！"
		feedback_col = Color("5fe3a1")
	elif gr == "good":
		feedback = "稳妥入炉 · 躁动 -4"
		feedback_col = Color("ffd166")
	else:
		feedback = "火候偏离 · 躁动 +%.0f" % float(res.get("delta", 18.0))
		feedback_col = Color("ff7875")
	feedback_t = 0.95
	flight = {"icon": prev_icon, "angle": prev_ang, "ratio": prev_ratio, "t": 0.35}
	if bool(res.get("done", false)):
		tick(0.01, run, false)
	return true


func handle_action(act: String, run: Object, tut_ui) -> bool:
	if session.is_empty():
		return false
	if act == "orb_drop":
		return trigger_drop(run)
	if act == "orb_steady":
		var sr := REFINE.steady_fire(session, run.cult)
		if bool(sr.get("ok", false)):
			feedback = "稳火降速扩弧 (-%.0f元)" % float(sr["cost"])
			feedback_col = Color("6ce6cd")
		else:
			feedback = str(sr.get("reason", "无法稳火"))
			feedback_col = Color("ff9f68")
		feedback_t = 0.9
		return bool(sr.get("ok", false))
	if act == "orb_suppress":
		var sp := REFINE.arm_soul_suppress(session)
		if bool(sp.get("ok", false)):
			feedback = "魂念蓄势 · 抵消下次躁动!"
			feedback_col = Color("c792ea")
		else:
			feedback = str(sp.get("reason", "无法镇压"))
			feedback_col = Color("ff9f68")
		feedback_t = 0.9
		return bool(sp.get("ok", false))
	if act == "orb_back":
		if str(session.get("phase", "")) == "orbiting":
			var ab := REFINE.abort_orbit(session, run.cult)
			if str(ab.get("status", "")) == "embryo":
				run.add_log("封存蛊胚（进度 %.0f%%），日后可免基础费续炼" % float(session.get("progress", 0.0)))
		close()
		return true
	if act == "orb_done":
		close()
		return true
	if act == "orb_theme":
		tut_ui.theme_picker_open = true
		return true
	if act == "orb_help":
		tut_ui.chapter_idx = 2 # Circle Refinement chapter
		tut_ui.tutorial_open = true
		return true
	return false


func draw(ui: CanvasItem, paint, th, hits: Array, vp: Vector2, in_dungeon := false) -> void:
	if session.is_empty():
		return
	th.backdrop(ui, vp)

	# Header strip (Airy floating calligraphy header in Mi Chang Sheng mode)
	var mcs: bool = th.is_mcs()
	var hdr := Rect2(20, 14, vp.x - 40, 48)
	if not mcs:
		th.panel(ui, hdr, "bg_card", "border_gold", 1.0)
		th.frame(ui, hdr)
	else:
		th.divider(ui, hdr.position.x, hdr.end.x, hdr.end.y + 2.0, false)
	var rec: Dictionary = session.get("recipe", {})
	var style_lbl := "毛民天地流" if str(session.get("style", "human")) == "hairy" else "人族隔绝流"
	th.txt(ui, "brush", hdr.position + Vector2(18, 34), "同心圆环炼蛊台 · %s" % str(rec.get("name", "")), 24 if mcs else 23, th.c("ink_title"))
	th.txt(ui, "bold", hdr.position + Vector2(460, 31), "炉流派：%s%s" % [style_lbl, " · 必成保底" if bool(session.get("pity_guaranteed", false)) else ""], 14, th.c("accent"))
	if mcs:
		th.tab_btn(ui, hits, "orb_theme", Rect2(hdr.end.x - 294, hdr.position.y + 7, 76, 34), "调色", false, true, 12)
		th.tab_btn(ui, hits, "orb_help", Rect2(hdr.end.x - 212, hdr.position.y + 7, 76, 34), "教程", false, true, 12)
	else:
		th.btn(ui, hits, "orb_theme", Rect2(hdr.position.x + hdr.size.x - 290, hdr.position.y + 8, 74, 32), "调色", false, true, false, 13)
		th.btn(ui, hits, "orb_help", Rect2(hdr.position.x + hdr.size.x - 208, hdr.position.y + 8, 74, 32), "教程", false, true, false, 13)
	var back_lbl := "返回(完成)" if str(session.get("phase", "")) == "done" else ("封存返回" if float(session.get("progress", 0.0)) >= 33.0 else "中止返回")
	var back_act := "orb_done" if str(session.get("phase", "")) == "done" else "orb_back"
	th.seal_btn(ui, hits, back_act, Rect2(hdr.end.x - 128, hdr.position.y + 6, 120, 36), back_lbl, true, 13)

	# Main Concentric Orbit Canvas (Left ~68%)
	var center := Vector2(vp.x * 0.40, vp.y * 0.51)
	var radius := minf(vp.x * 0.25, vp.y * 0.36)
	var slots: Array = session.get("slots", [])
	var active_idx: int = int(session.get("active_index", 0))
	var phase: String = str(session.get("phase", "orbiting"))

	# Outer decorative dial ticks & cardinal diamonds (or Mi Chang Sheng Astrolabe Disc!)
	var outer_r := radius + 18.0
	var gold_c: Color = th.c("border_gold")
	if mcs:
		th.draw_astrolabe(ui, center, (outer_r + 22.0) * 2.0, Color(1.0, 1.0, 1.0, 0.88))
	else:
		ui.draw_circle(center, radius * 0.58, Color(th.c("accent").r, th.c("accent").g, th.c("accent").b, 0.08), true, -1, true)
		ui.draw_circle(center, radius * 0.42, Color(th.c("accent").r, th.c("accent").g, th.c("accent").b, 0.11), true, -1, true)
		ui.draw_arc(center, outer_r, 0.0, TAU, 96, Color(gold_c.r, gold_c.g, gold_c.b, 0.42), 1.3, true)
		ui.draw_arc(center, outer_r + 6.0, 0.0, TAU, 96, Color(gold_c.r, gold_c.g, gold_c.b, 0.22), 1.0, true)
		for ti in range(24):
			var ta := float(ti) * (TAU / 24.0)
			var t_in := outer_r - (9.0 if ti % 6 == 0 else 4.0)
			ui.draw_line(center + Vector2(cos(ta), sin(ta)) * t_in, center + Vector2(cos(ta), sin(ta)) * outer_r, Color(gold_c.r, gold_c.g, gold_c.b, 0.75 if ti % 6 == 0 else 0.32), 1.8 if ti % 6 == 0 else 1.0)
			if ti % 6 == 0:
				var dm := center + Vector2(cos(ta), sin(ta)) * (outer_r + 6.0)
				ui.draw_colored_polygon(PackedVector2Array([dm + Vector2(0, -4), dm + Vector2(4, 0), dm + Vector2(0, 4), dm + Vector2(-4, 0)]), gold_c)

	for i in range(slots.size()):
		var sl: Dictionary = slots[i]
		var r := radius * float(sl["ring_ratio"])
		var is_cur := (phase == "orbiting" and i == active_idx)
		var ring_col: Color = th.c("accent") if is_cur else th.c("border_warm")
		if str(sl["status"]) == "perfect":
			ring_col = Color("5fe3a1")
		elif str(sl["status"]) == "good":
			ring_col = Color("ffd166")
		elif str(sl["status"]) == "miss":
			ring_col = Color("ff7875")
		ui.draw_arc(center, r, 0.0, TAU, 96, ring_col, 3.0 if is_cur else 1.4, true)
		if is_cur:
			var g_arc := float(sl["good_arc"])
			var p_arc := float(sl["perfect_arc"])
			var imp_arc := float(sl.get("impurity_arc", 0.0))
			if imp_arc > 0.0:
				var imp_ang := float(sl.get("impurity_angle", PI * 0.5))
				ui.draw_arc(center, r, imp_ang - imp_arc, imp_ang + imp_arc, 24, Color(0.82, 0.22, 0.20, 0.82), 7.0, true)
				var imp_pt := center + Vector2(cos(imp_ang), sin(imp_ang)) * (r + 14.0)
				th.txt_center(ui, "bold", Rect2(imp_pt - Vector2(10, 9), Vector2(20, 18)), "杂", 11, Color("b83a2c"))
			ui.draw_arc(center, r, -PI * 0.5 - g_arc, -PI * 0.5 + g_arc, 32, Color(0.95, 0.78, 0.30, 0.72), 6.0, true)
			ui.draw_arc(center, r, -PI * 0.5 - p_arc, -PI * 0.5 + p_arc, 24, Color("38e08e"), 8.0, true)

	# Top crosshair pointer
	ui.draw_line(center + Vector2(0, -radius - 14), center + Vector2(0, -radius * 0.30), th.c("accent"), 2.2)
	ui.draw_circle(center + Vector2(0, -radius - 14), 5.0, th.c("accent"))

	# Center Furnace PNG
	var f_tex := "res://art/mod/ui/ui_refine_furnace_hairy.png" if str(session.get("style", "human")) == "hairy" else "res://art/mod/ui/ui_refine_furnace.png"
	var f_sz := radius * 0.76 * (1.0 + 0.03 * sin(elapsed * 4.0))
	paint.draw_file(ui, f_tex, center, Vector2(f_sz, f_sz))

	# Active orbiting slot icon
	if phase == "orbiting" and active_idx >= 0 and active_idx < slots.size():
		var csl: Dictionary = slots[active_idx]
		var ang: float = float(csl["angle"])
		var pt := center + Vector2(cos(ang), sin(ang)) * (radius * float(csl["ring_ratio"]))
		ui.draw_circle(pt, 24.0, th.c("bg_card"))
		ui.draw_arc(pt, 24.0, 0.0, TAU, 32, th.c("accent"), 2.4)
		paint.draw_file(ui, str(csl.get("icon", "")), pt, Vector2(36, 36))

	# Feedback banner over furnace & active ring event / wisdom preview
	if feedback_t > 0.0 and feedback != "":
		var fc := feedback_col
		fc.a = clampf(feedback_t * 2.2, 0.0, 1.0)
		th.txt_center(ui, "brush", Rect2(center.x - 220, center.y - radius * 0.50, 440, 40), feedback, 26, fc)
	if phase == "orbiting" and active_idx >= 0 and active_idx < slots.size():
		var cur_ev := str(slots[active_idx].get("event_label", ""))
		if not cur_ev.is_empty():
			th.pill(ui, Rect2(center.x - 86, center.y + outer_r + 12, 172, 24), "当环：" + cur_ev, Color("c95a38"), 11)
		if bool(session.get("wisdom_guide", false)) and active_idx + 1 < slots.size():
			var next_sl: Dictionary = slots[active_idx + 1]
			var nw_txt := "智道预警 · 下环%s" % str(next_sl.get("name", ""))
			if not str(next_sl.get("event_label", "")).is_empty():
				nw_txt += " · " + str(next_sl.get("event_label", ""))
			elif float(next_sl.get("impurity_arc", 0.0)) > 0.0:
				nw_txt += " · 含杂质区"
			th.txt_center(ui, "bold", Rect2(center.x - 190, center.y + outer_r + 40, 380, 20), nw_txt, 11, th.c("accent"))

	# Right Control Sidebar — Floating Vertical Hanging Scroll in Mi Chang Sheng mode!
	var sb: Rect2
	if mcs:
		sb = th.draw_scroll_v(ui, Rect2(vp.x - 420, 44, 404, vp.y - 54))
	else:
		sb = Rect2(vp.x - 360, 76, 336, vp.y - 96)
		th.panel(ui, sb, "bg_card", "border_gold", 1.2)
		th.frame(ui, sb)
	var sx := sb.position.x + (10.0 if mcs else 18.0)
	var sw_in := sb.size.x - (20.0 if mcs else 36.0)
	var sy := sb.position.y + (18.0 if mcs else 28.0)
	th.txt(ui, "brush" if mcs else "bold", Vector2(sx, sy), "当前炼制火候", 18 if mcs else 16, th.c("ink_title"))
	th.divider(ui, sx, sx + sw_in, sy + 8.0, false)
	sy += 16.0
	var ag := float(session.get("agitation", 35.0))
	var ag_zone := REFINE.agitation_zone(ag)
	var ag_col := Color("d6453d") if ag_zone == "exploded" or ag_zone == "critical" else (Color("c9922c") if ag_zone == "fluctuate" else Color("34a373"))
	th.bar(ui, Rect2(sx, sy, sw_in, 20), ag / 100.0, ag_col, "炉躁动 %.0f / 100 · %s" % [ag, REFINE.agitation_zone_label(ag)], 10)
	sy += 26.0
	var cur_ch := float(session.get("current_chance", 0.7))
	th.bar(ui, Rect2(sx, sy, sw_in, 20), cur_ch, th.c("accent"), "预计成率 %.0f%% (基础%.0f%%)" % [cur_ch * 100.0, float(session.get("base_chance", 0.7)) * 100.0], 10)
	sy += 36.0
	th.txt(ui, "bold", Vector2(sx, sy), "工序轮次（%d / %d）" % [mini(active_idx, slots.size()), slots.size()], 12, th.c("ink_primary"))
	sy += 10.0

	for i in range(slots.size()):
		var sl: Dictionary = slots[i]
		var sr := Rect2(sx, sy + float(i) * 40.0, sw_in, 35)
		var is_a := (phase == "orbiting" and i == active_idx)
		th.panel(ui, sr, "bg_card_alt" if is_a else "bg_sidebar", "accent" if is_a else "border_warm", 1.8 if is_a else 1.0)
		paint.draw_file(ui, str(sl.get("icon", "")), sr.position + Vector2(18, 17.5), Vector2(24, 24))
		th.txt(ui, "bold", sr.position + Vector2(38, 16), "%d. %s%s" % [i + 1, str(sl["name"]), " · 稳" if bool(sl.get("steady_used", false)) else ""], 11, th.c("ink_title"))
		var st_str := "待投入"
		var st_c: Color = th.c("ink_muted")
		if str(sl["status"]) == "perfect":
			st_str = "精准 (躁动-12)"
			st_c = Color("2b7862") if mcs else Color("31a66d")
		elif str(sl["status"]) == "good":
			st_str = "合格 (躁动-4)"
			st_c = Color("b07614")
		elif str(sl["status"]) == "miss":
			st_str = "失手%s (躁%+.0f)" % ["·杂质" if bool(sl.get("hit_impurity", false)) else "", float(sl.get("agitation_delta", 18.0))]
			st_c = Color("b83a2c")
		elif is_a:
			st_str = "瞄准中 · " + (str(sl.get("event_label", "")) if not str(sl.get("event_label", "")).is_empty() else "避开「杂」区")
			st_c = th.c("accent")
		th.txt(ui, "body", sr.position + Vector2(38, 30), st_str, 10, st_c)

	sy += float(slots.size()) * 40.0 + 10.0
	if phase == "orbiting":
		th.seal_btn(ui, hits, "orb_drop", Rect2(sx, sy, sw_in, 44), "投入材料 [Space / Enter]", true, 15)
		sy += 50.0
		var tool_w := (sw_in - 8.0) * 0.5
		var cur_steady := active_idx < slots.size() and bool(slots[active_idx].get("steady_used", false))
		var steady_cost := REFINE.STEADY_COST_HARDCORE if str(session.get("dao_mode", "casual")) == "hardcore" else REFINE.STEADY_COST_CASUAL
		th.btn(ui, hits, "orb_steady", Rect2(sx, sy, tool_w, 34), "已稳火" if cur_steady else "稳火[Q]·%.0f元" % steady_cost, cur_steady, not cur_steady, false, 11)
		var sup_left := int(session.get("suppress_left", 0))
		var sup_armed := bool(session.get("suppress_armed", false))
		var sup_lbl := "魂念已蓄势" if sup_armed else "镇压[E](余%d)" % sup_left
		th.btn(ui, hits, "orb_suppress", Rect2(sx + tool_w + 8.0, sy, tool_w, 34), sup_lbl, sup_armed, (not sup_armed and sup_left > 0), false, 11)
		sy += 42.0
		var tip_r := Rect2(sx, sy, sw_in, 56)
		th.panel(ui, tip_r, "bg_sidebar", "border_warm", 1.0)
		var tip_txt := "危急区(≥80)成率-25%，满100立刻炸炉！可先镇压再投料或进度≥33%封胚。" if ag >= 80.0 else "精准-12躁，合格-4，失手+18，误中「杂」再+10。≥33%可封存蛊胚。"
		th.draw_wrapped(ui, "body", tip_r.position + Vector2(10, 16), tip_r.size.x - 20, tip_txt, 10, Color("b83a2c") if ag >= 80.0 else th.c("ink_primary"), 15.0, 3)
		sy = tip_r.end.y + 8.0
	elif phase == "done" and not outcome.is_empty():
		var ok := str(outcome.get("status", "")) == "success"
		var res_box := Rect2(sx, sy, sw_in, 102)
		th.panel(ui, res_box, "bg_card_alt", "accent" if ok else "border_gold", 1.8)
		if ok:
			var perfect_all := bool(outcome.get("all_perfect", false))
			th.txt(ui, "brush", res_box.position + Vector2(12, 30), "炼蛊大成 · 全环契合！" if perfect_all else "炼蛊大成！", 19, th.c("accent"))
			var done_desc := "全环精准投料，炼道熟练度额外精进 25%。" if perfect_all else "蛊虫已按本转原著真精成炼，无品阶差异。"
			th.draw_wrapped(ui, "body", res_box.position + Vector2(12, 52), res_box.size.x - 24, done_desc, 11, th.c("ink_primary"), 16.0, 3)
		else:
			th.txt(ui, "brush", res_box.position + Vector2(12, 30), "躁动爆炉！" if bool(outcome.get("exploded_by_agitation", false)) else "炸炉反噬！", 19, Color("b83a2c"))
			var fail_tip := "魂伤 +%.0f%%；硬核无双败保底，炸炉不自动留残胚。" if str(session.get("dao_mode", "casual")) == "hardcore" else "魂伤 +%.0f%%；已计入该方连败保底，炸炉不留残胚。"
			th.draw_wrapped(ui, "body", res_box.position + Vector2(12, 52), res_box.size.x - 24, fail_tip % float(outcome.get("soul_injury", 12.0)), 11, th.c("ink_primary"), 16.0, 3)
		th.seal_btn(ui, hits, "orb_done", Rect2(sx, sy + 112, sw_in, 42), "收炉返回石室" if in_dungeon else "收炉返回宝鉴", true, 15)
		sy += 164.0

	# Bottom Dao Mode & Furnace Legend Card
	var leg_h := sb.end.y - sy - 6.0
	if leg_h >= 66.0:
		var leg_r := Rect2(sx, sy, sw_in, minf(leg_h, 88.0))
		var hc := str(session.get("dao_mode", "casual")) == "hardcore"
		th.panel(ui, leg_r, "bg_sidebar", "border_gold", 1.0)
		th.txt(ui, "bold", leg_r.position + Vector2(10, 19), "道途与炼炉规则", 11, th.c("ink_title"))
		th.txt(ui, "body", leg_r.position + Vector2(10, 36), "· 全环契合 → 炼道熟练度 +25%", 10, Color("2b7862") if mcs else Color("31a66d"))
		th.txt(ui, "body", leg_r.position + Vector2(10, 52), "· 进度 ≥33% → 可中止封胚续炼", 10, Color("b07614"))
		if leg_r.size.y >= 72.0:
			th.txt(ui, "body", leg_r.position + Vector2(10, 68), "· 硬核无保底 · 本命炸炉双倍反噬" if hc else "· 休闲双败必成 · 不毁主蛊", 10, th.c("accent"))
