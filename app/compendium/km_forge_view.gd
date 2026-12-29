extends RefCounted

const CUSTOM_KM = preload("res://rules/brotato/custom_km_builder.gd")
const CANON_COMBAT = preload("res://rules/brotato/canon_combat.gd")
const WEAPON_KM = preload("res://rules/brotato/weapon_and_km.gd")

const NAME_PRESETS: Array[String] = ["破锋式", "截步式", "惊涛式", "裂空式", "凝霜式", "镇魂式"]


static func _ensure_core(comp, run) -> String:
	var core := str(comp.ckm_core_id)
	if not core.is_empty() and run.weapons.any(func(w): return str(w["id"]) == core and not bool(run.is_utility_gu(str(w["id"])))):
		return core
	for w in run.weapons:
		var wid := str(w["id"])
		if not bool(run.is_utility_gu(wid)):
			comp.ckm_core_id = wid
			return wid
	return ""


static func handle_action(comp, act: String, run) -> bool:
	if act == "km_toggle_forge":
		comp.km_forge_open = not bool(comp.km_forge_open)
		if bool(comp.km_forge_open):
			_ensure_core(comp, run)
		return true
	if act.begins_with("ckm_core:"):
		comp.ckm_core_id = act.substr(9)
		return true
	if act.begins_with("ckm_morph:"):
		var m := act.substr(10)
		if CUSTOM_KM.MORPHOLOGIES.has(m) and bool(CUSTOM_KM.MORPHOLOGIES[m]["enabled"]):
			comp.ckm_morph = m
		else:
			comp.notice = str(CUSTOM_KM.MORPHOLOGIES.get(m, {}).get("reason", "暂未开放"))
		return true
	if act.begins_with("ckm_aux_toggle:"):
		var gid := act.substr(15)
		var aux: Array = comp.ckm_aux
		var found := -1
		for i in range(aux.size()):
			if str((aux[i] as Dictionary).get("gu_id", "")) == gid:
				found = i
				break
		if found >= 0:
			aux.remove_at(found)
		else:
			aux.append({"gu_id": gid, "role": "finisher"})
		return true
	if act.begins_with("ckm_role:"):
		var idx := int(act.substr(9))
		var aux: Array = comp.ckm_aux
		if idx >= 0 and idx < aux.size():
			var cur := str((aux[idx] as Dictionary).get("role", "finisher"))
			var pos := CUSTOM_KM.AUX_ROLE_ORDER.find(cur)
			aux[idx]["role"] = CUSTOM_KM.AUX_ROLE_ORDER[(pos + 1) % CUSTOM_KM.AUX_ROLE_ORDER.size()]
		return true
	if act == "ckm_cycle_name":
		comp.ckm_name_idx = (int(comp.ckm_name_idx) + 1) % NAME_PRESETS.size()
		return true
	if act == "ckm_forge":
		var draft := {
			"name": NAME_PRESETS[int(comp.ckm_name_idx) % NAME_PRESETS.size()],
			"core_gu_id": _ensure_core(comp, run),
			"aux_list": (comp.ckm_aux as Array).duplicate(true),
			"morphology": str(comp.ckm_morph),
		}
		var res: Dictionary = run.save_custom_km(draft)
		comp.notice = "已定型自创杀招：%s" % str(res["km"]["name"]) if bool(res["ok"]) else str(res.get("reason", "无法定型"))
		return true
	if act.begins_with("ckm_rename:"):
		var kid := act.substr(11)
		comp.ckm_name_idx = (int(comp.ckm_name_idx) + 1) % NAME_PRESETS.size()
		var rr: Dictionary = run.rename_custom_km(kid, NAME_PRESETS[int(comp.ckm_name_idx) % NAME_PRESETS.size()])
		comp.notice = "已更名：%s（冷却不变）" % str(rr.get("name", "")) if bool(rr["ok"]) else str(rr.get("reason", ""))
		return true
	if act.begins_with("ckm_del:"):
		run.delete_custom_km(act.substr(8))
		comp.notice = "已移除该自创杀招"
		return true
	return false


static func draw(comp, ui: CanvasItem, paint, th, run, hits: Array, r: Rect2) -> void:
	var mcs: bool = th.is_mcs()
	var km_r := r
	var left: Rect2
	var right: Rect2
	if mcs:
		var book: Dictionary = th.draw_book_folio(ui, Rect2(r.position.x - 16, r.position.y - 12, r.size.x + 32, r.size.y + 24))
		km_r = book["full"]
		left = book["left"]
		right = book["right"]
	else:
		th.panel(ui, r, "bg_card", "border_gold", 1.0)
		th.frame(ui, r)
		left = Rect2(r.position.x + 18, r.position.y + 12, (r.size.x - 52) * 0.56, r.size.y - 24)
		right = Rect2(left.end.x + 16, r.position.y + 12, r.size.x - 52 - left.size.x, r.size.y - 24)

	th.txt(ui, "brush", km_r.position + Vector2(12 if mcs else 24, 28 if mcs else 38), "自创杀招推演台", 22, th.c("ink_title"))
	th.btn(ui, hits, "km_toggle_forge", Rect2(km_r.end.x - 160, km_r.position.y + (4 if mcs else 14), 146, 30), "返回名家图鉴", false, true, false, 12)
	th.divider(ui, km_r.position.x + 8, km_r.end.x - 8, km_r.position.y + (42 if mcs else 52), false)

	var core_id := _ensure_core(comp, run)
	var core_path := str((run.defs.weapons_by_id.get(core_id, {}) as Dictionary).get("path", "moon"))
	var aux_cap := CUSTOM_KM.max_aux_count(run, core_path)
	var lx := left.position.x + 8.0
	var lw := left.size.x - 16.0
	var ly := km_r.position.y + (56.0 if mcs else 66.0)

	# 1. Core Gu row
	th.txt(ui, "bold", Vector2(lx, ly), "1. 核心攻伐蛊（决定流派与威能）", 12, th.c("ink_title"))
	ly += 10.0
	var cx := lx
	for w in run.weapons:
		var wid := str(w["id"])
		if bool(run.is_utility_gu(wid)):
			continue
		var wn := str((run.defs.weapons_by_id.get(wid, {}) as Dictionary).get("name", wid)).split("（")[0]
		var bw := 112.0
		th.btn(ui, hits, "ckm_core:%s" % wid, Rect2(cx, ly, bw, 30), wn, wid == core_id, true, wid == core_id, 11)
		cx += bw + 6.0
		if cx + bw > lx + lw:
			break
	ly += 42.0

	# 2. Morphology row
	th.txt(ui, "bold", Vector2(lx, ly), "2. 杀招形态（首期开放扇斩与震环，其余待验收）", 12, th.c("ink_title"))
	ly += 10.0
	var mw := (lw - 18.0) / 4.0
	for mi in range(CUSTOM_KM.MORPH_ORDER.size()):
		var mkey := CUSTOM_KM.MORPH_ORDER[mi]
		var minfo: Dictionary = CUSTOM_KM.MORPHOLOGIES[mkey]
		var en := bool(minfo["enabled"])
		var mx := lx + float(mi % 4) * (mw + 6.0)
		var my := ly + float(int(mi / 4)) * 34.0
		var lbl := str(minfo["name"]) + ("" if en else "·待开")
		th.btn(ui, hits, "ckm_morph:%s" % mkey, Rect2(mx, my, mw, 28), lbl, str(comp.ckm_morph) == mkey, en, en and str(comp.ckm_morph) == mkey, 10)
	ly += 80.0

	# 3. Auxiliary Gu & Role Ordering
	var aux_list: Array = comp.ckm_aux
	th.txt(ui, "bold", Vector2(lx, ly), "3. 辅蛊与顺位（已选 %d / 上限 %d · 魂阶×%s熟练）" % [aux_list.size(), aux_cap, run.path_name(core_path)], 12, th.c("ink_title"))
	ly += 12.0
	for ai in range(mini(3, aux_list.size())):
		var a: Dictionary = aux_list[ai]
		var agid := str(a.get("gu_id", ""))
		var arole := str(a.get("role", "finisher"))
		var aname := CUSTOM_KM._gu_name(run, agid)
		var ar := Rect2(lx, ly, lw, 30)
		th.panel(ui, ar, "bg_card_alt", "accent", 1.1)
		th.txt(ui, "bold", ar.position + Vector2(10, 19), "顺位%d：%s" % [ai + 1, aname], 11, th.c("ink_primary"))
		th.quiet_btn(ui, hits, "ckm_role:%d" % ai, Rect2(ar.end.x - 166, ar.position.y + 4, 88, 22), str(CUSTOM_KM.AUX_ROLES[arole]), true, true, false, 10)
		th.quiet_btn(ui, hits, "ckm_aux_toggle:%s" % agid, Rect2(ar.end.x - 70, ar.position.y + 4, 62, 22), "卸下", false, true, false, 10)
		ly += 34.0

	ly += 4.0
	var cand_ids: Array[String] = []
	for w in run.weapons:
		var wid := str(w["id"])
		if wid != core_id and not cand_ids.has(wid):
			cand_ids.append(wid)
	for iid in run.item_order:
		var s := str(iid)
		if int(run.items.get(s, 0)) > 0 and not bool(run.is_utility_gu(s)) and not cand_ids.has(s):
			cand_ids.append(s)
	var cw := (lw - 12.0) / 3.0
	for ci in range(mini(9, cand_ids.size())):
		var gid := cand_ids[ci]
		var cx2 := lx + float(ci % 3) * (cw + 6.0)
		var cy2 := ly + float(int(ci / 3)) * 32.0
		if cy2 + 28.0 > left.end.y - 8.0:
			break
		var picked := aux_list.any(func(e): return str((e as Dictionary).get("gu_id", "")) == gid)
		var gname := CUSTOM_KM._gu_name(run, gid)
		th.btn(ui, hits, "ckm_aux_toggle:%s" % gid, Rect2(cx2, cy2, cw, 26), gname.left(6), picked, true, false, 10)

	# Right Column: Preview & Saved Custom Moves
	var rx := right.position.x + 8.0
	var rw := right.size.x - 16.0
	var ry := km_r.position.y + (56.0 if mcs else 66.0)
	var cur_name := NAME_PRESETS[int(comp.ckm_name_idx) % NAME_PRESETS.size()]
	var draft := {"name": cur_name, "core_gu_id": core_id, "aux_list": aux_list, "morphology": str(comp.ckm_morph)}
	var prev: Dictionary = run.preview_custom_km(draft)
	var ok_p := bool(prev["ok"])
	var pbox := Rect2(rx, ry, rw, 152.0)
	th.panel(ui, pbox, "bg_card_alt" if ok_p else "bg_sidebar", "accent" if ok_p else "border_warm", 1.4)
	th.txt(ui, "bold", pbox.position + Vector2(12, 22), "推演预览 · %s" % cur_name, 14, th.c("ink_title"))
	th.quiet_btn(ui, hits, "ckm_cycle_name", Rect2(pbox.end.x - 78, pbox.position.y + 8, 66, 24), "切招名", false, true, false, 10)
	if ok_p:
		var km: Dictionary = prev["km"]
		var ch_dur := CANON_COMBAT.killer_move_channel_duration(run, km)
		var cost := WEAPON_KM.killer_move_cost(run.cult, km)
		var lines := "形态：%s · 威能 %.0f · 范围 %.0f · 冷却 %.1fs\n耗元：%.1f · 凝招：%.2fs · 跨道：%d\n特性：%s" % [
			str(CUSTOM_KM.MORPHOLOGIES[str(km["morphology"])]["name"]), float(km["damage"]), float(km["radius"]), float(km["cooldown"]),
			cost, ch_dur, int(km["cross_path_count"]), str(km["description"])
		]
		th.draw_wrapped(ui, "body", pbox.position + Vector2(12, 46), rw - 24, lines, 11, th.c("ink_primary"), 18.0, 4)
	else:
		th.draw_wrapped(ui, "body", pbox.position + Vector2(12, 48), rw - 24, str(prev.get("reason", "请选择组件")), 11, Color("b83a2c"), 18.0, 3)
	th.seal_btn(ui, hits, "ckm_forge", Rect2(rx + 12, pbox.end.y - 42, rw - 24, 34), "定型入招" if ok_p else "条件未满", ok_p, 13)
	ry = pbox.end.y + 14.0

	th.txt(ui, "bold", Vector2(rx, ry), "已创杀招（%d 式 · 改名不清冷却）" % (run.custom_killer_moves as Array).size(), 12, th.c("ink_title"))
	ry += 12.0
	for ckm in run.custom_killer_moves:
		if ry + 56.0 > right.end.y - 8.0:
			break
		var cr := Rect2(rx, ry, rw, 52.0)
		var active := bool(ckm.get("active", false))
		th.panel(ui, cr, "bg_card_alt" if active else "bg_sidebar", "accent" if active else "border_warm", 1.2)
		var st_name := CUSTOM_KM.mastery_stage_name(int(ckm.get("mastery_casts", 0)))
		var sub := "生效 · %s(%d次)" % [st_name, int(ckm.get("mastery_casts", 0))] if active else ("缺件：" + "、".join(ckm.get("missing", [])))
		th.txt(ui, "bold", cr.position + Vector2(10, 20), str(ckm.get("name", "自创杀招")), 12, th.c("accent") if active else th.c("ink_muted"))
		th.txt(ui, "body", cr.position + Vector2(10, 38), sub, 10, th.c("ink_primary") if active else Color("b83a2c"))
		th.quiet_btn(ui, hits, "ckm_rename:%s" % str(ckm["id"]), Rect2(cr.end.x - 122, cr.position.y + 14, 54, 24), "改名", false, true, false, 10)
		th.quiet_btn(ui, hits, "ckm_del:%s" % str(ckm["id"]), Rect2(cr.end.x - 62, cr.position.y + 14, 52, 24), "移除", false, true, false, 10)
		ry += 58.0
