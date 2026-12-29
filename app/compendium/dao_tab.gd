extends RefCounted

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const REFINE = preload("res://rules/brotato/refinement_system.gd")
const DAO_TALENT = preload("res://rules/brotato/dao_talent_tree.gd")


static func sync_dao_group_for_path(comp, run: Object, path_id: String) -> void:
	var groups: Dictionary = run.defs.paths.get("groups", {})
	var gorder := ["combat_weapons", "supreme_laws", "nature_mystic", "craft_command"]
	for gi in range(gorder.size()):
		var members: Array = groups.get(gorder[gi], [])
		if members.has(path_id):
			comp.dao_group_idx = gi
			return


static func best_focus_node(run: Object, path_id: String) -> String:
	for nid in DAO_TALENT.NODE_ORDER:
		if bool(DAO_TALENT.can_upgrade(run.marks, run.dao_talents, path_id, nid)["ok"]):
			return nid
	return "root"


static func draw(comp, ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	var groups: Dictionary = run.defs.paths.get("groups", {})
	var gnames: Dictionary = run.defs.paths.get("group_names", {})
	var gorder := ["combat_weapons", "supreme_laws", "nature_mystic", "craft_command"]
	var grp_idx: int = clampi(int(comp.dao_group_idx), 0, gorder.size() - 1)
	comp.dao_group_idx = grp_idx
	var sel_p: String = str(comp.sel_path)

	var mcs: bool = th.is_mcs()
	var left: Rect2
	var right: Rect2
	if mcs:
		var book: Dictionary = th.draw_book_folio(ui, Rect2(r.position.x - 16, r.position.y - 12, r.size.x + 32, r.size.y + 24))
		left = book["left"]
		right = book["right"]
	else:
		left = Rect2(r.position.x, r.position.y, r.size.x * 0.50, r.size.y)
		right = Rect2(left.position.x + left.size.x + 12, r.position.y, r.size.x - left.size.x - 12, r.size.y)
		th.panel(ui, left, "bg_card", "border_gold", 1.2)
		th.frame(ui, left)
		th.panel(ui, right, "bg_card", "border_gold", 1.2)
		th.frame(ui, right)

	var gw: float = (left.size.x - 52.0) / 4.0
	for gi in range(gorder.size()):
		var gid: String = gorder[gi]
		th.btn(ui, hits, "dao_grp:%d" % gi, Rect2(left.position.x + 20.0 + float(gi) * (gw + 4.0), left.position.y + 18.0, gw, 34), str(gnames.get(gid, gid)), gi == grp_idx, true, gi == grp_idx, 13)

	var members: Array = groups.get(gorder[grp_idx], [])
	var gx: float = left.position.x + 18.0
	var gy: float = left.position.y + 58.0
	var cw: float = (left.size.x - 50.0) / 3.0
	var ch := 64.0
	var main_p := str(run.cult.get("main_path", ""))
	var locked := bool(run.cult.get("main_path_locked", false))
	for i in range(members.size()):
		var p: String = str(members[i])
		var col := i % 3
		var row := int(i / 3)
		var cr := Rect2(gx + float(col) * (cw + 7.0), gy + float(row) * (ch + 7.0), cw, ch)
		var is_sel := (p == sel_p)
		var is_main := (p == main_p)
		var ins_v := int(run.insight.get(p, 0))
		var mk_v := int(run.marks.get(p, 0))
		var t_earned := DAO_TALENT.earned_points_for_marks(mk_v)
		var t_spent := DAO_TALENT.spent_points(run.dao_talents, p)
		var t_avail := maxi(0, t_earned - t_spent)
		th.panel(ui, cr, "bg_card_alt" if is_sel else "bg_sidebar", "accent" if is_sel else ("border_gold" if (is_main or t_avail > 0) else "border_warm"), 2.2 if is_sel else 1.2)
		var pcol: Color = run.path_color(p)
		ui.draw_rect(Rect2(cr.position.x + 6, cr.position.y + 8, 5, cr.size.y - 16), pcol, true)
		th.txt(ui, "bold", cr.position + Vector2(18, 22), "%s%s" % [run.path_name(p), " [主]" if is_main else ""], 14, th.c("ink_title"))
		if t_avail > 0:
			th.pill(ui, Rect2(cr.end.x - 46, cr.position.y + 7, 40, 17), "+%d点" % t_avail, th.c("cinnabar") if mcs else pcol, 9)
		elif t_spent > 0:
			th.txt(ui, "bold", Vector2(cr.end.x - 40, cr.position.y + 20), "%d/%d" % [t_spent, t_earned], 10, th.readable_accent(pcol))
		var prof_c := CULT_V2.get_proficiency_info(run.cult, p)
		th.txt(ui, "body", cr.position + Vector2(18, 42), "道痕 %d · %s" % [mk_v, str(prof_c["name"])], 11, th.c("accent") if (t_avail > 0 or ins_v >= 25) else th.c("ink_muted"))
		hits.append({"id": "dao_sel:%s" % p, "rect": cr, "enabled": true})

	var rows_used := int(ceil(float(members.size()) / 3.0))
	var act_y: float = gy + float(rows_used) * (ch + 7.0) + 12.0
	var act_h: float = left.end.y - act_y - 18.0
	if act_h >= 68.0:
		var act_r := Rect2(gx, act_y, left.size.x - 36.0, act_h)
		th.panel(ui, act_r, "bg_sidebar", "border_warm", 1.2)
		var active_ps: Array[String] = []
		var ready_ps: Array[String] = []
		for pid in run.all_path_ids():
			var ps := str(pid)
			var av := DAO_TALENT.available_points(run.marks, run.dao_talents, ps)
			var sp := DAO_TALENT.spent_points(run.dao_talents, ps)
			if av > 0:
				ready_ps.append(ps)
			elif sp > 0 or int(run.insight.get(ps, 0)) >= 25 or int(run.marks.get(ps, 0)) >= 10:
				active_ps.append(ps)
		var quick_ps: Array[String] = []
		quick_ps.append_array(ready_ps)
		quick_ps.append_array(active_ps)
		var hdr_s := "已悟道流派速览（余 %d 点可分配 · 点击跳转）" % run.dao_talent_total_available() if run.dao_talent_total_available() > 0 else "已悟道流派速览（道痕 ≥ 10 即可启树 · 点击跳转）"
		th.txt(ui, "bold", act_r.position + Vector2(12, 22), hdr_s, 12, th.c("ink_title"))
		if quick_ps.is_empty():
			th.txt(ui, "body", act_r.position + Vector2(12, 46), "任意流派道痕达 10 即可获得首点悟道点，点亮本道天赋树分支。", 11, th.c("ink_muted"))
		else:
			var px: float = act_r.position.x + 12.0
			var py: float = act_r.position.y + 32.0
			for ap in quick_ps:
				var av_p := DAO_TALENT.available_points(run.marks, run.dao_talents, ap)
				var sp_p := DAO_TALENT.spent_points(run.dao_talents, ap)
				var pw := 120.0
				if px + pw > act_r.end.x - 10.0:
					px = act_r.position.x + 12.0
					py += 34.0
				if py + 28.0 > act_r.end.y - 6.0:
					break
				var pr := Rect2(px, py, pw, 28.0)
				var acol: Color = run.path_color(ap)
				var is_a_sel := (ap == sel_p)
				th.panel(ui, pr, "bg_card_alt" if is_a_sel else "bg_card", "accent" if (is_a_sel or av_p > 0) else "border_gold", 1.8 if is_a_sel else 1.1)
				ui.draw_rect(Rect2(pr.position.x, pr.position.y, 4.0, pr.size.y), acol, true)
				var tag_s := "%s +%d点" % [run.path_name(ap), av_p] if av_p > 0 else "%s %d阶" % [run.path_name(ap), sp_p]
				th.txt_center(ui, "bold", Rect2(pr.position.x + 4, pr.position.y, pr.size.x - 4, pr.size.y), tag_s, 11, th.c("cinnabar") if (mcs and av_p > 0) else th.c("ink_primary"))
				hits.append({"id": "dao_sel:%s" % ap, "rect": pr, "enabled": true})
				px += pw + 8.0

	var sp_col: Color = run.path_color(sel_p)
	var accent_pcol: Color = th.readable_accent(sp_col)
	ui.draw_rect(Rect2(right.position.x + 34, right.position.y + 8, right.size.x - 68, 3.5), sp_col, true)
	var rx: float = right.position.x + 18.0
	var rw: float = right.size.x - 36.0
	var ry: float = right.position.y + 34.0
	var ins_s := int(run.insight.get(sel_p, 0))
	var mk_s := int(run.marks.get(sel_p, 0))
	var d_mult: Dictionary = run.dao_multiplier_for(sel_p)
	var prof := CULT_V2.get_proficiency_info(run.cult, sel_p)
	var pts_earned := DAO_TALENT.earned_points_for_marks(mk_s)
	var pts_spent := DAO_TALENT.spent_points(run.dao_talents, sel_p)
	var pts_avail := maxi(0, pts_earned - pts_spent)
	var next_mk := DAO_TALENT.next_point_marks(mk_s)
	var view_mode: String = str(comp.dao_view_mode)

	th.txt(ui, "brush", Vector2(rx, ry), "%s · %d 道痕" % [run.path_name(sel_p), mk_s], 21, th.c("ink_title"))
	var sw_w := 80.0
	var sw_y: float = right.position.y + 14.0
	if mcs:
		th.tab_btn(ui, hits, "dao_view:tree", Rect2(right.end.x - 18.0 - sw_w * 2.0 - 4.0, sw_y, sw_w, 28), "天赋星图", view_mode == "tree", true, 11)
		th.tab_btn(ui, hits, "dao_view:milestones", Rect2(right.end.x - 18.0 - sw_w, sw_y, sw_w, 28), "境界质变", view_mode == "milestones", true, 11)
	else:
		th.btn(ui, hits, "dao_view:tree", Rect2(right.end.x - 18.0 - sw_w * 2.0 - 4.0, sw_y, sw_w, 28), "天赋星图", view_mode == "tree", true, view_mode == "tree", 11)
		th.btn(ui, hits, "dao_view:milestones", Rect2(right.end.x - 18.0 - sw_w, sw_y, sw_w, 28), "境界质变", view_mode == "milestones", true, view_mode == "milestones", 11)

	ry += 18.0
	var next_str := "下点需 %d 痕" % next_mk if next_mk > 0 else "已满阶"
	th.txt(ui, "bold", Vector2(rx, ry), "威能 ×%.2f (冲突-%.0f%%) · 悟道点 余%d/共%d (%s)" % [float(d_mult["multiplier"]), float(d_mult["conflict_penalty"]) * 100.0, pts_avail, pts_earned, next_str], 11, th.c("cinnabar") if (mcs and pts_avail > 0) else th.c("accent"))
	ry += 10.0

	if view_mode == "milestones":
		_draw_dao_milestones_view(comp, ui, paint, th, run, hits, right, rx, rw, ry, ins_s, sp_col, prof, main_p, locked)
	else:
		_draw_dao_talent_tree_view(comp, ui, th, run, hits, right, rx, rw, ry, pts_spent, pts_avail, sp_col, accent_pcol, main_p, locked, mcs, ins_s)


static func _draw_dao_talent_tree_view(comp, ui: CanvasItem, th, run: Object, hits: Array, right: Rect2, rx: float, rw: float, ry: float, pts_spent: int, pts_avail: int, sp_col: Color, accent_pcol: Color, main_p: String, locked: bool, mcs: bool, ins_s: int) -> void:
	var sel_p: String = str(comp.sel_path)
	var tree := DAO_TALENT.get_tree(sel_p, run.defs.paths)
	var sel_node: String = str(comp.sel_talent_node)
	if not tree.has(sel_node):
		sel_node = "root"
		comp.sel_talent_node = sel_node

	var footer_h := 34.0
	var detail_h := 112.0
	var footer_y: float = right.end.y - footer_h - 14.0
	var detail_y: float = footer_y - detail_h - 8.0
	var tree_r := Rect2(rx, ry, rw, maxf(195.0, detail_y - ry - 8.0))

	th.panel(ui, tree_r, "bg_sidebar", "border_gold", 1.2)
	th.corner_ticks(ui, tree_r, th.c("border_gold"), 7.0)
	var astro_sz := minf(tree_r.size.x, tree_r.size.y) * 0.84
	th.draw_astrolabe(ui, tree_r.get_center() + Vector2(0, 6.0), astro_sz, Color(1, 1, 1, 0.16 if mcs else 0.11))

	var npos := {}
	for nid in DAO_TALENT.NODE_ORDER:
		var nd: Dictionary = tree[nid]
		var rel: Vector2 = nd["pos"]
		npos[nid] = Vector2(
			tree_r.position.x + tree_r.size.x * rel.x,
			tree_r.position.y + tree_r.size.y * rel.y
		)

	var tier_marks := [["道果", 0.14], ["二重", 0.39], ["一重", 0.63], ["道源", 0.87]]
	for tm in tier_marks:
		th.txt(ui, "body", Vector2(tree_r.position.x + 8.0, tree_r.position.y + tree_r.size.y * float(tm[1]) + 4.0), str(tm[0]), 9, Color(th.c("ink_muted"), 0.78))
	var cap_mid: Vector2 = (npos["cap_a"] + npos["cap_b"]) * 0.5
	th.txt_center(ui, "bold", Rect2(cap_mid.x - 28, cap_mid.y - 9, 56, 18), "二选一", 9, th.c("cinnabar") if mcs else th.c("border_gold"))

	for edge in DAO_TALENT.EDGES:
		var a_id: String = str(edge[0])
		var b_id: String = str(edge[1])
		var pa: Vector2 = npos[a_id]
		var pb: Vector2 = npos[b_id]
		var rk_a := DAO_TALENT.node_rank(run.dao_talents, sel_p, a_id)
		var rk_b := DAO_TALENT.node_rank(run.dao_talents, sel_p, b_id)
		var chk_b := DAO_TALENT.can_upgrade(run.marks, run.dao_talents, sel_p, b_id)
		if rk_a > 0 and rk_b > 0:
			ui.draw_line(pa, pb, Color(sp_col, 0.30), 6.0, true)
			ui.draw_line(pa, pb, accent_pcol, 2.3, true)
			var mid := (pa + pb) * 0.5
			ui.draw_circle(mid, 2.8, sp_col)
		elif rk_a > 0 and bool(chk_b["ok"]):
			ui.draw_line(pa, pb, Color(th.c("border_gold"), 0.72), 2.0, true)
		else:
			ui.draw_line(pa, pb, Color(th.c("border_warm"), 0.42), 1.4, true)

	var compact := tree_r.size.y < 245.0
	var std_sz := 38.0 if compact else 44.0
	var cap_sz := 44.0 if compact else 50.0
	for nid in DAO_TALENT.NODE_ORDER:
		var nd: Dictionary = tree[nid]
		var ctr: Vector2 = npos[nid]
		var is_cap := int(nd["tier"]) == 3
		var sz := cap_sz if is_cap else std_sz
		var nr := Rect2(ctr - Vector2.ONE * (sz * 0.5), Vector2.ONE * sz)
		var rk := DAO_TALENT.node_rank(run.dao_talents, sel_p, nid)
		var max_r := int(nd["max_rank"])
		var chk := DAO_TALENT.can_upgrade(run.marks, run.dao_talents, sel_p, nid)
		var state := str(chk["state"])
		var is_sel := (nid == sel_node)
		var hovered := "pointer" in ui and nr.has_point(ui.pointer)

		if rk > 0:
			ui.draw_circle(ctr, sz * 0.55, Color(sp_col, 0.24 if rk >= max_r else 0.16))
		elif state == "available":
			ui.draw_circle(ctr, sz * 0.56, Color(th.c("border_gold"), 0.26 if hovered else 0.18))

		if is_cap:
			var seal_tex: Texture2D = th.ui_tex("cinnabar_seal") if mcs else null
			if seal_tex != null:
				var st_tint := Color(1.08, 1.04, 1.0, 1.0) if (rk > 0 or hovered) else (Color(0.95, 0.90, 0.85, 0.92) if state == "available" else Color(0.62, 0.58, 0.55, 0.55))
				ui.draw_texture_rect(seal_tex, nr, false, st_tint)
			else:
				var bg_c: Color = th.c("cinnabar") if rk > 0 else (th.c("bg_card_alt") if state == "available" else th.c("bg_card"))
				ui.draw_circle(ctr, sz * 0.46, bg_c)
				ui.draw_arc(ctr, sz * 0.46, 0.0, TAU, 32, th.c("border_gold") if (rk > 0 or state == "available") else th.c("border_warm"), 2.0, true)
		else:
			var slot_tint := Color(1.06, 1.04, 1.0, 1.0) if (rk > 0 or hovered) else (Color(1.0, 0.98, 0.92, 0.96) if state == "available" else Color(0.76, 0.74, 0.70, 0.74))
			if mcs:
				th.draw_jade_slot(ui, nr, slot_tint)
				if rk > 0:
					ui.draw_arc(ctr, sz * 0.40, 0.0, TAU, 28, accent_pcol, 2.0, true)
				elif state == "available":
					ui.draw_arc(ctr, sz * 0.42, 0.0, TAU, 28, th.c("border_gold"), 1.6, true)
			else:
				var fill_c: Color = th.c("bg_card_alt") if (rk > 0 or state == "available") else th.c("bg_card")
				ui.draw_rect(nr, fill_c, true)
				ui.draw_rect(nr, sp_col if rk > 0 else (th.c("border_gold") if state == "available" else th.c("border_warm")), false, 2.0 if rk > 0 else 1.2)

		if is_sel:
			var sel_r := nr.grow(3.5)
			ui.draw_rect(sel_r, th.c("cinnabar") if mcs else th.c("accent"), false, 2.0)
			th.corner_ticks(ui, sel_r.grow(1.5), th.c("border_gold"), 5.5)

		var tc: Color
		if is_cap and mcs:
			tc = Color("fff9ec") if (rk > 0 or state == "available") else Color("e4ddd2")
		elif rk > 0:
			tc = accent_pcol if mcs else th.c("ink_title")
		elif state == "available":
			tc = th.c("ink_title")
		else:
			tc = th.c("ink_muted")
		th.txt_center(ui, "bold", Rect2(nr.position.x - 4, nr.position.y + 1, nr.size.x + 8, nr.size.y - 8), str(nd["short"]), 11 if is_cap else 10, tc)

		var rk_lbl := "★" if (is_cap and rk > 0) else ("互斥" if state == "locked_excl" else ("%d/%d" % [rk, max_r]))
		var rb := Rect2(ctr.x - 16.0, nr.end.y - 10.0, 32.0, 13.0)
		var rb_bg: Color
		if rk >= max_r:
			rb_bg = accent_pcol
		elif rk > 0:
			rb_bg = th.c("border_gold").darkened(0.22) if mcs else accent_pcol.darkened(0.18)
		elif state == "available":
			rb_bg = th.c("cinnabar") if mcs else th.c("bg_card_alt")
		else:
			rb_bg = th.c("bg_card")
		ui.draw_rect(rb, rb_bg, true)
		ui.draw_rect(rb, th.c("border_gold") if (rk > 0 or state == "available") else th.c("border_warm"), false, 0.9)
		var rb_tc: Color = Color("fff8ea") if (rk > 0 or (mcs and state == "available")) else (th.c("ink_title") if state == "available" else th.c("ink_muted"))
		th.txt_center(ui, "bold", rb, rk_lbl, 8, rb_tc)

		hits.append({"id": "dao_node:%s" % nid, "rect": nr.grow(3.0), "enabled": true})

	var det_r := Rect2(rx, detail_y, rw, detail_h)
	var sel_nd: Dictionary = tree[sel_node]
	var sel_chk := DAO_TALENT.can_upgrade(run.marks, run.dao_talents, sel_p, sel_node)
	var sel_rk := int(sel_chk["rank"])
	var sel_max := int(sel_chk["max_rank"])
	var sel_ok := bool(sel_chk["ok"])
	th.panel(ui, det_r, "bg_card_alt" if (sel_rk > 0 or sel_ok) else "bg_sidebar", "accent" if sel_ok else "border_gold", 1.4)
	ui.draw_rect(Rect2(det_r.position.x + 1, det_r.position.y + 1, 4.5, det_r.size.y - 2), sp_col, true)

	th.txt(ui, "bold", det_r.position + Vector2(14, 21), "%s  (%d / %d)" % [str(sel_nd["name"]), sel_rk, sel_max], 14, th.c("ink_title"))
	th.pill(ui, Rect2(det_r.end.x - 122, det_r.position.y + 6, 112, 18), str(sel_nd["tier_label"]), th.c("cinnabar") if int(sel_nd["tier"]) == 3 else sp_col, 9)
	th.draw_wrapped(ui, "body", det_r.position + Vector2(14, 38), det_r.size.x - 24, str(sel_nd["desc"]), 11, th.c("ink_primary"), 15.0, 2)

	var act_y: float = det_r.end.y - 35.0
	var reset_w := 88.0
	var up_w := 162.0 if (mcs and sel_ok) else (det_r.size.x - reset_w - 30.0)
	var up_lbl := "参悟点亮 (余%d点)" % pts_avail if sel_ok else str(sel_chk["reason"])
	if mcs and sel_ok:
		th.txt(ui, "body", Vector2(det_r.position.x + 14, act_y + 18), "纯道痕悟道 · 再次点击节点亦可点亮", 10, th.c("ink_muted"))
		th.seal_btn(ui, hits, "dao_node_up", Rect2(det_r.end.x - reset_w - up_w - 18, act_y - 2, up_w, 31), up_lbl, true, 12)
	else:
		th.btn(ui, hits, "dao_node_up", Rect2(det_r.position.x + 12, act_y, up_w, 28), up_lbl, sel_ok, sel_ok, sel_ok, 11)
	th.btn(ui, hits, "dao_tree_reset", Rect2(det_r.end.x - reset_w - 10, act_y, reset_w, 28), "免费洗点" if pts_spent > 0 else "未加点", false, pts_spent > 0, false, 11)

	var ubw := (rw - 18.0) / 4.0
	var is_locked_here := (main_p == sel_p and locked)
	th.btn(ui, hits, "dao_lock_main", Rect2(rx, footer_y, ubw, footer_h), "已锁主修" if is_locked_here else "锁为主修", is_locked_here, true, is_locked_here, 11)
	th.btn(ui, hits, "dao_engrave", Rect2(rx + (ubw + 6.0), footer_y, ubw, footer_h), "刻痕+50(%d)" % run.engrave_available, false, run.engrave_available > 0 and ins_s >= 25, false, 11)
	th.btn(ui, hits, "dao_undo_engrave", Rect2(rx + (ubw + 6.0) * 2.0, footer_y, ubw, footer_h), "撤回铭刻", false, not run.engrave_last_undo.is_empty(), false, 11)
	var conv_src: String = str(comp.converge_src)
	if conv_src == "" or conv_src == sel_p:
		for p in run.all_path_ids():
			if str(p) != sel_p and int(run.insight.get(str(p), 0)) > 0:
				conv_src = str(p)
				comp.converge_src = conv_src
				break
	th.btn(ui, hits, "dao_converge", Rect2(rx + (ubw + 6.0) * 3.0, footer_y, ubw, footer_h), "异道归流", false, conv_src != "" and conv_src != sel_p and not bool(run.refinement.get("dao_converge_wave", false)), false, 11)


static func _draw_dao_milestones_view(comp, ui: CanvasItem, paint, th, run: Object, hits: Array, _right: Rect2, rx: float, rw: float, ry: float, ins_s: int, sp_col: Color, prof: Dictionary, main_p: String, locked: bool) -> void:
	var sel_p: String = str(comp.sel_path)
	th.txt(ui, "body", Vector2(rx, ry + 8), "流派境界：%s (熟练度 %.0f/%.0f) · 达 101/301/701/1501 自动激活质变" % [str(prof["name"]), float(prof["value"]), float(prof["cap"])], 11, th.c("ink_primary"))
	ry += 16.0
	var material_x := rx
	if paint.draw_material(ui, sel_p, Vector2(rx + 14, ry + 7), 28.0):
		material_x += 34.0
	th.txt(ui, "body", Vector2(material_x, ry + 12), "%s精材 ×%d" % [run.path_name(sel_p), REFINE.dao_material_count(run.refinement, sel_p)], 12, th.c("ink_primary"))
	ry += 24.0

	var bar_r := Rect2(rx, ry, rw, 18)
	var eff_lvl := maxi(ins_s, CULT_V2.proficiency_to_milestone(float(prof["value"])))
	th.bar(ui, bar_r, clampf(float(prof["value"]) / 1501.0, 0.0, 1.0), sp_col, "熟练进度 %.0f / 1501 · %s" % [float(prof["value"]), str(prof["name"])], 10)
	for tk in [25, 50, 75]:
		var tx := bar_r.position.x + bar_r.size.x * (CULT_V2.milestone_to_proficiency(tk) / 1501.0)
		ui.draw_line(Vector2(tx, bar_r.position.y), Vector2(tx, bar_r.end.y), Color(1, 1, 1, 0.72), 1.4)
	ry += 26.0

	var milestones: Dictionary = run.defs.paths.get("milestones", {}).get(sel_p, {})
	for thres in [25, 50, 75, 100]:
		var unlocked: bool = eff_lvl >= thres
		var m_r := Rect2(rx, ry, rw, 48)
		th.panel(ui, m_r, "bg_card_alt" if unlocked else "bg_sidebar", "accent" if unlocked else "border_warm", 1.5 if unlocked else 1.0)
		ui.draw_rect(Rect2(m_r.position.x, m_r.position.y, 4.0, m_r.size.y), sp_col if unlocked else th.c("border_warm"), true)
		th.txt(ui, "bold", m_r.position + Vector2(12, 18), "境界 %d 质变（熟练 %.0f）" % [thres, CULT_V2.milestone_to_proficiency(thres)], 12, th.c("accent") if unlocked else th.c("ink_muted"))
		var mb_r := Rect2(m_r.end.x - 62, m_r.position.y + 6, 54, 17)
		if unlocked:
			th.pill(ui, mb_r, "已觉醒", sp_col, 9)
		else:
			ui.draw_rect(mb_r, Color(0.5, 0.5, 0.5, 0.14), true)
			th.txt_center(ui, "bold", mb_r, "未解锁", 9, th.c("ink_muted"))
		th.txt(ui, "body", m_r.position + Vector2(12, 37), str(milestones.get(str(thres), milestones.get(thres, "强化流派特性"))), 12, th.c("ink_primary") if unlocked else th.c("ink_muted"))
		ry += 54.0

	ry += 6.0
	var bw := (rw - 10.0) / 2.0
	var is_locked_here := (main_p == sel_p and locked)
	th.btn(ui, hits, "dao_lock_main", Rect2(rx, ry, bw, 36), "已锁主修(点解除)" if is_locked_here else "设为并锁定主修", is_locked_here, true, true, 12)
	th.btn(ui, hits, "dao_engrave", Rect2(rx + bw + 10, ry, bw, 36), "定向刻痕+50(余%d次)" % run.engrave_available, false, run.engrave_available > 0 and ins_s >= 25, false, 12)
	ry += 42.0
	th.btn(ui, hits, "dao_undo_engrave", Rect2(rx, ry, bw, 34), "撤回本波铭刻", false, not run.engrave_last_undo.is_empty(), false, 12)
	var conv_src: String = str(comp.converge_src)
	if conv_src == "" or conv_src == sel_p:
		for p in run.all_path_ids():
			if str(p) != sel_p and int(run.insight.get(str(p), 0)) > 0:
				conv_src = str(p)
				comp.converge_src = conv_src
				break
	th.btn(ui, hits, "dao_converge", Rect2(rx + bw + 10, ry, bw, 34), "异道归流(%s->%s)" % [run.path_name(conv_src), run.path_name(sel_p)], false, conv_src != "" and conv_src != sel_p and not bool(run.refinement.get("dao_converge_wave", false)), false, 11)
