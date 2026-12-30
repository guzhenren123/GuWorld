extends RefCounted

const REFINE = preload("res://rules/brotato/refinement_system.gd")
const BOOK = preload("res://app/compendium/character_book.gd")
const PRACTICE = preload("res://app/compendium/aperture_soul_tab.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")


static func can_combine_slot(run: Object, slot: int) -> bool:
	if not bool(run.allows_quick_combine()):
		return false
	if slot < 0 or slot >= run.weapons.size():
		return false
	var w: Dictionary = run.weapons[slot]
	var tier: int = int(w.get("tier", 0))
	if tier >= 3:
		return false
	for j in range(run.weapons.size()):
		if j != slot and str(run.weapons[j]["id"]) == str(w["id"]) and int(run.weapons[j]["tier"]) == tier:
			return true
	return false


static func is_km_component(run: Object, gu_id: String) -> bool:
	for km in run.defs.killer_moves:
		for req in km.get("required_gu", []):
			if str(req.get("gu_id", "")) == gu_id:
				return true
		for grp in km.get("alternate_required_gu", []):
			if grp is Array:
				for req in grp:
					if str(req.get("gu_id", "")) == gu_id:
						return true
	return false


static func shop_tier_color(run: Object, tier: int) -> Color:
	var cols: Array = run.defs.TIER_COLORS
	return cols[clampi(tier, 0, cols.size() - 1)] if not cols.is_empty() else Color("c9a452")


static func draw(comp, ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	var left_w: float = r.size.x - 320.0
	var st: Dictionary = run.compute_stats()
	var main_p: String = str(run.cult.get("main_path", ""))
	var main_locked: bool = bool(run.cult.get("main_path_locked", false))

	var offer_w: float = (left_w - 30.0) / 4.0
	var top_h := 242.0
	for i in range(4):
		var cr := Rect2(r.position.x + i * (offer_w + 10.0), r.position.y, offer_w, top_h)
		var offer: Dictionary = run.shop_offers[i] if i < run.shop_offers.size() else {}
		var locked: bool = i < run.shop_locked.size() and bool(run.shop_locked[i])
		th.panel(ui, cr, "bg_card_alt" if locked else "bg_card", "accent" if locked else "border_warm", 1.5 if locked else 1.0)
		var bought := bool(offer.get("bought", false)) if not offer.is_empty() else false
		if not offer.is_empty() and bool(offer.get("featured", false)) and not bought:
			ui.draw_rect(cr, Color("e6bd62"), false, 1.5)
		if offer.is_empty():
			th.txt_center(ui, "body", cr, "暂无货品", 12, th.c("ink_muted"))
			continue

		var id := str(offer["id"])
		var path := str(offer.get("path", ""))
		var is_weapon: bool = offer.get("kind") == "weapon"
		var tier := clampi(int(offer.get("tier", 0)), 0, 3)
		var status: Dictionary = run.shop_offer_status(offer)
		var mode: String = status["mode"]
		var definition: Dictionary = run.defs.weapons_by_id.get(id, {})
		var type := "辅蛊"
		if is_weapon:
			type = str({"control": "控制", "defense": "防御", "movement": "移动"}.get(definition.get("kind"), "攻击"))
		var name := str(offer.get("name", "")).split("（")[0].split("(")[0]
		var tint := Color.WHITE if not bought else Color(1, 1, 1, 0.35)
		var tone: Color = shop_tier_color(run, tier).lerp(run.path_color(path), 0.47)
		var header := Rect2(cr.position + Vector2.ONE, Vector2(cr.size.x - 2, 82))
		paint.fade(ui, header, Color(tone, 0.24), Color(tone, 0.03))
		ui.draw_rect(Rect2(header.position, Vector2(header.size.x, 3)), tone)
		var center := cr.position + Vector2(40, 43)
		ui.draw_circle(center, 29, Color(tone, 0.24))
		ui.draw_arc(center, 30, 0, TAU, 48, Color(th.readable_accent(tone), 0.68), 1.4, true)
		paint.draw_file(ui, str(offer.get("icon", "")), center, Vector2.ONE * 49, tint)
		var ink: Color = th.c("ink_muted") if bought else th.c("ink_title")
		th.txt(ui, "ui_bold", cr.position + Vector2(80, 29), th.fit_line(th.font("ui_bold"), name, 17, cr.size.x - 86), 17, ink)
		var meta := "%s · %s" % [run.path_name(path), type]
		if is_weapon:
			meta += " · %d转" % (tier + 1)
		var meta_color: Color = th.ui_text_color(str(definition.get("kind", "")))
		th.txt(ui, "ui", cr.position + Vector2(80, 51), meta, 12, th.c("ink_muted") if bought else meta_color)
		if run.WEAVE.eligible(run, id):
			th.txt_right(ui, "bold", Vector2(cr.end.x - 10, cr.position.y + 51),
				run.WEAVE.badge(run, id), 11, th.c("ink_muted") if bought else th.accent_ink())
		th.divider(ui, cr.position.x + 12, cr.end.x - 12, cr.position.y + 83, false)
		if not bought:
			var badge: Dictionary = run.offer_build_badge(offer)
			var blabel := str(badge.get("label", ""))
			if blabel != "":
				var btone := str(badge.get("tone", ""))
				var bbg := Color("4f3c18") if btone == "gold" else (Color("18453a") if btone == "mint" else Color("1d364d"))
				var bfg := Color("f7d983") if btone == "gold" else (Color("8cf0d2") if btone == "mint" else Color("9cd2f5"))
				var br := Rect2(cr.position + Vector2(80, 57), Vector2(cr.size.x - 94.0, 19.0))
				ui.draw_rect(br, bbg)
				ui.draw_rect(br, Color(bfg, 0.55), false, 1.0)
				th.txt_center(ui, "ui_bold", br, blabel, 11, bfg)
		var detail_line := ""
		if not bought and not bool(status["ok"]):
			detail_line = str(status["reason"])
		elif not bought and is_weapon:
			var timing: Dictionary = run.shop_weapon_timing(offer, status, st)
			if not timing.is_empty():
				var prefix := "合后 " if mode == "combined" else ""
				detail_line = "%s%.1f 真元 · %.2fs" % [prefix, timing["essence"], timing["cooldown"]]
			if mode == "replaced":
				detail_line += (" · " if detail_line != "" else "") + "抵旧%d石" % int(status.get("refund", 0))
		if detail_line != "":
			th.txt(ui, "ui_bold", cr.position + Vector2(14, 104), th.fit_line(th.font("ui_bold"), detail_line, 13, cr.size.x - 28), 13, th.c("ink_primary"))
		var desc: String = str(offer.get("desc", ""))
		if not bought and is_km_component(run, id):
			desc = "杀招材料 · " + desc
		th.draw_wrapped(ui, "ui", cr.position + Vector2(14, 126 if detail_line != "" else 106), cr.size.x - 28, desc, 13, th.c("ink_muted") if bought else th.c("ink_primary"), 17.0, 4 if detail_line != "" else 5)

		var can_buy: bool = status["ok"]
		var buy_label := "购买 %d 元石" % int(offer["price"])
		if bought:
			buy_label = "已售罄"
		elif mode == "combined":
			buy_label = "合并 %d 元石" % int(offer["price"])
		elif mode == "replaced":
			buy_label = "替换 %d 石" % int(status.get("net_price", offer["price"]))
		th.quiet_btn(ui, hits, "shop_buy:%d" % i, Rect2(cr.position.x + 12, cr.end.y - 46, cr.size.x - 76, 34),
			buy_label, false, can_buy, can_buy, 15)
		if not bought:
			th.quiet_btn(ui, hits, "shop_lock:%d" % i, Rect2(cr.end.x - 58, cr.end.y - 46, 47, 34),
				"已锁" if locked else "锁定", locked, true, false, 13)

	var bar_r := Rect2(r.position.x, r.position.y + top_h + 10, left_w, 40)
	var rr_cost: int = run.reroll_cost()
	var rr_lbl := "免费刷新 (%d)" % run.free_rerolls if run.free_rerolls > 0 else "刷新货摊 (%d 元石)" % rr_cost
	th.btn(ui, hits, "shop_reroll", Rect2(bar_r.position.x, bar_r.position.y + 1, 160, 35), rr_lbl, false, run.gold >= rr_cost, false, 13)

	var shang: Array = run.shang_market_offers()
	if not shang.is_empty():
		var sx: float = bar_r.position.x + 180.0
		th.txt(ui, "bold", Vector2(sx, bar_r.position.y + 24), "商家坊市", 12, th.c("ink_title"))
		sx += 68.0
		for soff in shang:
			var label := "%s(%s)" % [str(soff["name"]), "已满" if bool(soff["owned"]) else ("%d元石" % int(soff["price"]) if bool(soff["unlocked"]) else "W%d" % int(soff["wave_req"]))]
			th.quiet_btn(ui, hits, "shang_buy:%s" % str(soff["id"]), Rect2(sx, bar_r.position.y + 3, 152, 34), label, false, bool(soff["unlocked"]) and not bool(soff["owned"]) and run.gold >= int(soff["price"]), false, 11)
			sx += 158.0
	else:
		var main_label: String = run.path_name(main_p) if main_p != "" else "未定"
		th.txt(ui, "body", bar_r.position + Vector2(176, 23),
			"主修 %s%s   ·   气运 %d" % [main_label, "（锁定）" if main_locked else "", int(st.get("luck", 0))], 14, th.c("ink_muted"))

	var atk_cap: int = run.attack_slot_cap()
	var atk_slots: Array[int] = run.find_role_slots("attack")
	var eq_y: float = bar_r.position.y + 50.0
	var eq_r := Rect2(r.position.x, eq_y, left_w, r.position.y + r.size.y - eq_y)
	th.panel(ui, eq_r, "bg_card", "border_warm", 1.4)
	th.txt(ui, "bold", eq_r.position + Vector2(14, 22),
		"蛊槽 %d / %d（攻伐 %d/%d · 防 · 移 · 辅）" % [run.weapons.size(), run.max_weapon_slots(), atk_slots.size(), atk_cap],
		14, th.c("ink_title"))
	var next_req: Dictionary = run.next_attack_slot_soul_req()
	var feed_due := int(run.cult.get("gu_feed_due", 0))
	var feed_paid := int(run.wave_summary.get("gu_upkeep_paid", 0))
	if feed_due > 0:
		th.quiet_btn(ui, hits, "shop_feed", Rect2(eq_r.end.x - 235, eq_r.position.y + 3, 221, 24),
			"饥饿耗元 +25%% · 补喂 %d 石" % feed_due, false, run.gold >= feed_due, false, 12)
	elif not next_req.is_empty():
		th.txt_center(ui, "body", Rect2(eq_r.end.x - 220, eq_r.position.y + 4, 206, 23),
			"%s(%d魂)解锁第%d攻槽" % [str(next_req["tier_name"]), int(next_req["min"]), int(next_req["slot"])], 11, th.c("accent"))
	elif feed_paid > 0:
		th.txt_center(ui, "body", Rect2(eq_r.end.x - 170, eq_r.position.y + 4, 156, 23),
			"养蛊已付 %d 元石" % feed_paid, 12, th.c("ink_muted"))
	else:
		th.txt_center(ui, "body", Rect2(eq_r.end.x - 140, eq_r.position.y + 4, 126, 23),
			"四攻槽已全开", 11, th.c("accent"))

	var sel_w: int = clampi(int(comp.sel_weapon), 0, maxi(0, run.weapons.size() - 1))
	comp.sel_weapon = sel_w
	var display_atk: int = mini(4, atk_cap + 1)
	var col_specs: Array = []
	for ai in range(display_atk):
		if ai < atk_cap:
			col_specs.append({"role": "attack", "locked": false, "atk_idx": ai,
				"w_idx": atk_slots[ai] if ai < atk_slots.size() else -1})
		else:
			col_specs.append({"role": "attack", "locked": true, "atk_idx": ai, "w_idx": -1})
	for urole in ["defense", "movement", "control"]:
		col_specs.append({"role": urole, "locked": false, "atk_idx": -1,
			"w_idx": run.find_role_slot(urole)})
	var total_cols: int = col_specs.size()
	var compact: bool = total_cols >= 6
	var slot_gap: float = 6.0 if compact else 8.0
	var slot_w: float = (eq_r.size.x - 28.0 - slot_gap * float(total_cols - 1)) / float(total_cols)
	var slot_h: float = 88.0
	for col in range(total_cols):
		var spec: Dictionary = col_specs[col]
		var role: String = str(spec["role"])
		var role_name: String = str(run.ROLE_NAMES.get(role, role))
		var w_idx: int = int(spec["w_idx"])
		var wr := Rect2(eq_r.position.x + 14.0 + float(col) * (slot_w + slot_gap), eq_r.position.y + 30.0, slot_w, slot_h)
		if bool(spec["locked"]):
			th.panel(ui, wr, "bg_sidebar", "border_warm", 1.0)
			ui.draw_rect(wr, Color(0.08, 0.08, 0.10, 0.24), true)
			th.txt_center(ui, "ui_bold", Rect2(wr.position.x + 2, wr.position.y + 20, wr.size.x - 4, 20),
				"锁 · 攻槽%d" % (int(spec["atk_idx"]) + 1), 11 if compact else 12, th.c("ink_muted"))
			if not next_req.is_empty():
				th.txt_center(ui, "body", Rect2(wr.position.x + 2, wr.position.y + 44, wr.size.x - 4, 20),
					"%s(%d)" % [str(next_req["tier_name"]), int(next_req["min"])], 10, th.c("accent"))
		elif w_idx >= 0:
			var w: Dictionary = run.weapons[w_idx]
			var wd: Dictionary = run.defs.weapons_by_id.get(str(w["id"]), {})
			var is_s: bool = (w_idx == sel_w)
			var is_nat: bool = run.is_weapon_natal(w_idx)
			var injured: bool = int((run.refinement.get("injured_weapons", {}) as Dictionary).get("slot_%d" % w_idx, 0)) > 0
			var dormant: bool = bool(run.is_weapon_dormant(w_idx))
			var hungry: bool = bool(run.is_weapon_hungry(w_idx))
			var nurtured: bool = bool((run.refinement.get("nurtured_weapons", {}) as Dictionary).get("slot_%d" % w_idx, false))
			ui.draw_rect(wr, th.c("bg_card_alt" if is_s else "bg_sidebar"), true)
			ui.draw_rect(Rect2(wr.position.x, wr.position.y, wr.size.x, 4.0), th.c("accent" if is_nat else "border_gold"), true)
			ui.draw_rect(wr, th.c("accent") if is_s else th.c("border_warm"), false, 2.3 if is_s else 1.2)

			var box_sz := 34.0 if compact else 44.0
			var text_x := box_sz + 9.0
			var i_box := Rect2(wr.position.x + 5, wr.position.y + 9, box_sz, box_sz)
			if th.is_mcs():
				th.draw_jade_slot(ui, i_box)
				paint.draw_file(ui, str(wd.get("icon", "")), i_box.get_center(), Vector2.ONE * (box_sz - 10.0))
			else:
				ui.draw_rect(i_box, th.c("bg_card"), true)
				ui.draw_rect(i_box, th.c("border_warm"), false, 1.0)
				paint.draw_file(ui, str(wd.get("icon", "")), i_box.get_center(), Vector2.ONE * (box_sz - 6.0))

			var short_wn: String = str(wd.get("name", "")).split("（")[0].split("(")[0]
			th.txt(ui, "ui_bold", wr.position + Vector2(text_x, 24), short_wn, 12 if compact else 13, th.c("ink_title"))
			# Seven slots leave enough room for the full Gu name when the role sits beside its rank.
			var r_pill := Rect2(wr.end.x - (24 if compact else 32), wr.position.y + (28 if compact else 7), 20 if compact else 26, 15)
			ui.draw_rect(r_pill, th.c("pill_bg"), true)
			ui.draw_rect(r_pill, th.c("border_warm"), false, 1.0)
			th.txt_center(ui, "bold", r_pill, role_name, 9 if compact else 10, th.c("accent"))
			var tag_s := "%d转" % run.get_weapon_gu_rank(w)
			th.txt(ui, "bold", wr.position + Vector2(text_x, 39), tag_s, 9 if compact else 10, th.c("accent"))
			if dormant:
				th.txt(ui, "bold", wr.position + Vector2(text_x, 53), "休眠·需喂", 9 if compact else 10, Color("b82e2e"))
			elif run.is_weapon_overcast(w_idx):
				th.txt(ui, "bold", wr.position + Vector2(text_x, 53), "越阶×2.2", 9 if compact else 10, Color("e86b52"))
			elif not run.can_activate_weapon(w_idx):
				var over_one: bool = run.get_weapon_gu_rank(w) == int(run.cult.get("zhuanshu", 1)) + 1
				th.txt(ui, "bold", wr.position + Vector2(text_x, 53), ("越1·按X" if compact else "越1转·按X强催") if over_one else "修为不足", 9 if compact else 10, Color("e8a152") if over_one else Color("d94a4a"))
			elif run.can_use_lotus_bridge(w):
				th.txt(ui, "bold", wr.position + Vector2(text_x, 53), "宝莲供元", 9 if compact else 10, th.c("accent"))
			elif injured:
				th.txt(ui, "bold", wr.position + Vector2(text_x, 53), "轻伤-15%", 9 if compact else 10, Color("d94a4a"))
			elif hungry:
				th.txt(ui, "bold", wr.position + Vector2(text_x, 53), "饥饿-15%", 9 if compact else 10, Color("d4882a"))
			elif nurtured:
				th.txt(ui, "bold", wr.position + Vector2(text_x, 53), "温养×0.92", 9 if compact else 10, th.c("accent"))
			if is_nat:
				th.txt(ui, "bold", Vector2(wr.end.x - (24 if compact else 34), wr.position.y + 53), "★命" if compact else "★本命", 9 if compact else 10, Color("c98a18"))

			var ws: Dictionary = run.effective_weapon_stats(w_idx, st)
			var div_y: float = wr.position.y + 62.0
			ui.draw_line(Vector2(wr.position.x + 5, div_y), Vector2(wr.position.x + wr.size.x - 5, div_y), th.c("border_warm"), 1.0)
			var timing := "伤%.0f · %.2fs" % [float(ws["damage"]), float(ws["cooldown"])] if compact else "左催蛊/右杀招 · 伤%.0f · %.2fs" % [float(ws["damage"]), float(ws["cooldown"])]
			if bool(wd.get("utility", false)):
				var category: String = str({"defense": "Q护体", "movement": "空腾挪", "control": "E辅控"}.get(wd["kind"], "催动"))
				timing = "%s · %.1fs" % [category, float(ws["cooldown"])] if compact else "%s · %.1fs · %.0f元" % [category, float(ws["cooldown"]), run.weapon_essence_cost(w_idx, ws)]
			th.txt_center(ui, "body", Rect2(wr.position.x + 2, div_y + 3, wr.size.x - 4, 20), timing, 9 if compact else 10, th.c("ink_primary"))
			hits.append({"id": "sel_w:%d" % w_idx, "rect": wr, "enabled": true})
		else:
			th.panel(ui, wr, "bg_sidebar", "border_warm", 1.0)
			var empty_lbl := "%s槽%d·空" % [role_name, int(spec["atk_idx"]) + 1] if role == "attack" else "%s槽 · 空位" % role_name
			th.txt_center(ui, "body", wr, empty_lbl, 11 if compact else 12, th.c("ink_muted"))

	var ay: float = eq_r.position.y + 128.0
	var allow_comb: bool = bool(run.allows_quick_combine())
	var can_comb: bool = can_combine_slot(run, sel_w)
	var comb_lbl := "二合一升转!" if can_comb else ("二合一升转" if allow_comb else "仅炼蛊升炼")
	th.quiet_btn(ui, hits, "w_combine", Rect2(eq_r.position.x + 14, ay, 130, 32), comb_lbl, can_comb, can_comb, can_comb, 12)
	th.quiet_btn(ui, hits, "w_dismantle", Rect2(eq_r.position.x + 152, ay, 122, 32), "拆解为精材", false, run.weapons.size() > 1 and not run.is_weapon_natal(sel_w), false, 12)
	th.quiet_btn(ui, hits, "w_sell", Rect2(eq_r.position.x + 282, ay, 108, 32), "售出回收", false, run.weapons.size() > 1 and not run.is_weapon_natal(sel_w), false, 12)
	var natal_block: String = run.natal_binding_block_reason(sel_w)
	th.quiet_btn(ui, hits, "w_natal", Rect2(eq_r.position.x + 398, ay, 114, 32),
		"定本命蛊" if natal_block.is_empty() else natal_block, run.is_weapon_natal(sel_w), natal_block.is_empty(), false, 12)
	th.quiet_btn(ui, hits, "w_nurture", Rect2(eq_r.position.x + 520, ay, 118, 32), "温养/疗伤", false, REFINE.has_materials(run.refinement, {"mortal": 1}), false, 12)

	var ws_y: float = ay + 38.0
	if sel_w < run.weapons.size():
		var sw: Dictionary = run.weapons[sel_w]
		var swd: Dictionary = run.defs.weapons_by_id.get(str(sw["id"]), {})
		var sws: Dictionary = run.effective_weapon_stats(sel_w, st)
		var sw_path: String = str(sw.get("path", swd.get("path", "moon")))
		var ess_c: float = run.weapon_essence_cost(sel_w, sws)
		var info_r := Rect2(eq_r.position.x + 14, ws_y, eq_r.size.x - 28, 28)
		th.panel(ui, info_r, "pill_bg", "border_warm", 1.0)
		var diet: Dictionary = run.weapon_diet_profile(sel_w)
		var info := "【%s】%s · 耗元 %.1f · 冷却 %.2f秒 · 食性:%s" % [
			str(swd.get("name", "")).split("（")[0], run.path_name(sw_path), ess_c, float(sws["cooldown"]),
			str(diet.get("food_name", "元石代购"))
		]
		if run.is_weapon_natal(sel_w):
			info += " · 本命×0.85"
		elif bool((run.refinement.get("nurtured_weapons", {}) as Dictionary).get("slot_%d" % sel_w, false)) and not bool(run.is_weapon_hungry(sel_w)):
			info += " · 温养×0.92"
		if sw.id == "weapon_ri_white_boar_gu":
			info += " · 淬体 %d/3" % int(run.cult.get("boar_strength", 0))
		elif sw.id == "weapon_ri_moon_blade":
			info += " · " + ("小光+20%" if int(run.items.get("item_ri_little_light_gu", 0)) > 0 else "可配小光")
		elif not bool(swd.get("utility", false)):
			info += " · 暴%.0f%% · 穿%d · 弹%d" % [float(sws["crit_chance"]) * 100.0, int(sws["piercing"]), int(sws["nb_projectiles"])]
		th.txt(ui, "ui", info_r.position + Vector2(10, 19), th.fit_line(th.font("ui"), info, 12, info_r.size.x - 20), 12, th.c("ink_primary"))

	var p_top: float = ws_y + 38.0
	th.txt(ui, "bold", Vector2(eq_r.position.x + 14, p_top + 10), "辅助蛊囊 %d 种" % run.item_order.size(), 13, th.c("ink_title"))
	var sel_it: String = str(comp.sel_item)
	if sel_it == "" and not run.item_order.is_empty():
		sel_it = str(run.item_order[0])
	elif sel_it != "" and not run.items.has(sel_it) and not run.item_order.is_empty():
		sel_it = str(run.item_order[0])
	comp.sel_item = sel_it

	var det_r := Rect2(eq_r.position.x + 14, eq_r.end.y - 54, eq_r.size.x - 28, 44)
	var iy: float = p_top + 20.0
	var cols := maxi(1, floori((eq_r.size.x - 24.0) / 52.0))
	var rows := maxi(1, floori((det_r.position.y - iy - 2.0) / 52.0))
	var page_size := cols * rows
	var last_page := maxi(0, ceili(float(run.item_order.size()) / page_size) - 1)
	var cur_aux_page: int = clampi(int(comp.aux_page), 0, last_page)
	comp.aux_page = cur_aux_page
	if last_page > 0:
		var page_pos := Vector2(eq_r.end.x - 148, p_top - 8)
		th.quiet_btn(ui, hits, "aux_page:%d" % (cur_aux_page - 1), Rect2(page_pos, Vector2(66, 24)), "上一页", false, cur_aux_page > 0, false, 11)
		th.quiet_btn(ui, hits, "aux_page:%d" % (cur_aux_page + 1), Rect2(page_pos + Vector2(72, 0), Vector2(66, 24)), "下一页", false, cur_aux_page < last_page, false, 11)
	var first := cur_aux_page * page_size
	for i in range(first, mini(first + page_size, run.item_order.size())):
		var iid: String = run.item_order[i]
		var it: Dictionary = run.defs.items_by_id.get(iid, {})
		var cell := i - first
		var tile := Rect2(eq_r.position.x + 14.0 + (cell % cols) * 52.0, iy + floori(cell / float(cols)) * 52.0, 48, 48)
		var it_sel: bool = (str(iid) == sel_it)
		if th.is_mcs():
			th.draw_jade_slot(ui, tile, Color(1.06, 1.04, 1.0, 1.0) if it_sel else Color(0.95, 0.93, 0.89, 0.96))
			if it_sel:
				ui.draw_arc(tile.get_center(), 24.0, 0.0, TAU, 24, th.c("cinnabar"), 1.6, true)
			paint.draw_file(ui, str(it.get("icon", "")), tile.get_center(), Vector2(28, 28))
		else:
			th.panel(ui, tile, "bg_card_alt" if it_sel else "bg_sidebar", "accent" if it_sel else "border_warm", 2.0 if it_sel else 1.0)
			paint.draw_file(ui, str(it.get("icon", "")), tile.get_center(), Vector2(34, 34))
		var q_pill := Rect2(tile.position.x + 24, tile.position.y + 29, 21, 15)
		ui.draw_rect(q_pill, th.c("accent") if it_sel else th.c("bg_card"), true)
		ui.draw_rect(q_pill, th.c("border_warm"), false, 1.0)
		th.txt_center(ui, "bold", q_pill, "x%d" % int(run.items[iid]), 9, th.c("btn_on_accent") if it_sel else th.c("ink_primary"))
		hits.append({"id": "sel_it:%s" % str(iid), "rect": tile, "enabled": true})

	th.panel(ui, det_r, "bg_sidebar", "border_warm", 1.1)
	if sel_it != "" and run.defs.items_by_id.has(sel_it):
		var sit: Dictionary = run.defs.items_by_id[sel_it]
		paint.draw_file(ui, str(sit.get("icon", "")), det_r.position + Vector2(24, 22), Vector2(32, 32))
		var sp_name: String = run.path_name(str(sit.get("path", "")))
		var reserve: bool = run.is_utility_gu(sel_it)
		var title := "%s [%s] ×%d" % [str(sit.get("name", "")), sp_name if sp_name.ends_with("道") else (sp_name + "道"), int(run.items.get(sel_it, 0))]
		if reserve:
			var r_role: String = run.weapon_role(sel_it)
			var can_equip: bool = run.weapons.size() < run.max_weapon_slots() and run.find_role_slots(r_role).size() < run.role_slot_cap(r_role)
			th.quiet_btn(ui, hits, "reserve_equip", Rect2(det_r.end.x - 126, det_r.position.y + 7, 116, 30),
				"装入蛊槽" if can_equip else "同职已满", false, can_equip, false, 12)
		th.txt(ui, "bold", det_r.position + Vector2(46, 17), title, 12, th.c("ink_title"))
		th.draw_wrapped(ui, "body", det_r.position + Vector2(46, 33), det_r.size.x - (184 if reserve else 56), str(sit.get("description", "")), 11, th.c("ink_muted"), 14.0, 1)
	else:
		th.txt_center(ui, "ui", det_r, "购入辅助蛊后，可在蛊囊中查看效果。", 13, th.c("ink_muted"))

	if comp.shop_pillars_open:
		_draw_pillars(comp, ui, paint, th, run, hits, r, st)
		return
	_draw_record(comp, ui, paint, th, run, hits, Rect2(r.end.x - 306, r.position.y, 306, r.size.y), st)


static func _draw_record(comp, ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2, stats: Dictionary) -> void:
	th.panel(ui, r, "bg_card", "border_gold", 1.0)
	th.frame(ui, r)
	var page := r.grow(-18)
	var x := page.position.x
	var y := page.position.y
	var w := page.size.x
	var cult: Dictionary = run.cult
	th.txt(ui, "brush", Vector2(x, y + 26), run.char_def.name, 24, th.c("ink_title"))
	th.txt_right(ui, "bold", Vector2(page.end.x, y + 24), "%d 级  ·  %s" % [run.level, run.aptitude_label()], 14, th.c("ink_muted"))
	th.txt(ui, "body", Vector2(x, y + 56), "本命蛊  %s" % run.natal_gu_profile().name, 14, th.c("ink_primary"))
	th.txt_right(ui, "body", Vector2(page.end.x, y + 56), "真元 %.0f / %.0f" % [cult.zhenyuan, cult.zuida_zhenyuan], 14, th.ui_text_color("essence"))
	th.bar(ui, Rect2(x, y + 67, w, 6), cult.zhenyuan / maxf(1.0, cult.zuida_zhenyuan), run.essence_color())
	th.txt(ui, "brush", Vector2(x, y + 109), "本领", 21, th.c("ink_title"))
	th.quiet_btn(ui, hits, "shop_pillars", Rect2(page.end.x - 104, y + 86, 104, 29), "查看四维", false, true, false, 13)
	var shown := ["stat_max_hp", "stat_percent_damage", "stat_attack_speed", "stat_armor", "stat_speed", "stat_luck"]
	for i in shown.size():
		BOOK.stat_row(ui, th, hits, run, Rect2(x, y + 119 + i * 32, w, 31), stats, shown[i], false, 15)
	var next: Dictionary = run.next_attack_slot_soul_req()
	var soul := float(run.soul.value)
	var soul_goal := "攻槽全开" if next.is_empty() else "距第%d攻槽差 %d 魂" % [next.slot, ceili(next.min - soul)]
	if SOUL.is_injured(run.soul):
		soul_goal = "重伤 · 攻伐 -%d%%" % SOUL.INJURY_DAMAGE_PENALTY
	var main := str(cult.get("main_path", ""))
	var steps := [
		["go_cultivate", "修炼", run.essence_stage_label(), PRACTICE.next_step(run)],
		["go_soul", "魂修", "%s · %.0f 魂" % [SOUL.get_tier(soul).name, soul], soul_goal],
		["go_path", "悟道", "主修 " + run.path_name(main) if main != "" else "未定主修", "余 %d 悟道点" % run.dao_talent_total_available()],
	]
	for i in steps.size():
		var row := Vector2(x, y + 329 + i * 69)
		var entry: Array = steps[i]
		th.txt(ui, "bold", row + Vector2(0, 16), entry[2], 14, th.c("ink_primary"))
		th.txt(ui, "body", row + Vector2(0, 39), entry[3], 13, th.accent_ink() if i != 1 or not SOUL.is_injured(run.soul) else th.ui_text_color("health"))
		th.tab_btn(ui, hits, entry[0], Rect2(row + Vector2(w - 86, 3), Vector2(86, 38)), entry[1], false, true, 14)
	y = page.end.y - 100
	th.divider(ui, x, x + w, y)
	th.txt(ui, "brush", Vector2(x, y + 30), "炼蛊精材", 19, th.c("ink_title"))
	comp._draw_material_stock(ui, paint, th, run.refinement, Rect2(x, y + 40, w, 24))
	th.txt(ui, "body", Vector2(x, y + 88), "道痕精材 %d  ·  蛊胚 %d" % [REFINE.total_dao_materials(run.refinement), (run.refinement.get("embryos", []) as Array).size()], 14, th.c("ink_muted"))


static func _draw_pillars(comp, ui: CanvasItem, paint, th, run, hits: Array, r: Rect2, st: Dictionary) -> void:
	var stats_panel := Rect2(r.end.x - 306, r.position.y, 306, r.size.y)
	th.panel(ui, stats_panel, "bg_card", "border_warm", 1.2)
	var sx: float = stats_panel.position.x + 14.0
	var sw: float = stats_panel.size.x - 28.0
	var sy: float = stats_panel.position.y
	var stats_open: bool = bool(comp.shop_stats_open)
	th.txt(ui, "ui_bold", Vector2(sx, sy + 26), "蛊师四维", 17, th.c("ink_title"))
	th.quiet_btn(ui, hits, "shop_pillars", Rect2(stats_panel.end.x - 192, sy + 9, 82, 27), "返回本领", false, true, false, 11)
	th.quiet_btn(ui, hits, "shop_pillar_stats", Rect2(stats_panel.end.x - 102, sy + 9, 88, 27),
		"收起" if stats_open else "展开全部", stats_open, true, false, 11)
	sy += 42.0
	if not stats_open:
		var pillars: Array = run.four_pillar_summary(st)
		var card_h := 80.0
		var gap := 6.0
		for pi in range(pillars.size()):
			var p: Dictionary = pillars[pi]
			var cr := Rect2(sx, sy, sw, card_h)
			th.panel(ui, cr, "bg_sidebar", "border_warm", 1.0)
			th.txt(ui, "ui_bold", cr.position + Vector2(9, 20), str(p["title"]), 14, th.c("ink_title"))
			var hl := str(p["headline"])
			var hl_font: Font = th.font("ui_bold")
			var hl_w: float = hl_font.get_string_size(hl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			th.txt(ui, "ui_bold", Vector2(cr.end.x - hl_w - 8, cr.position.y + 20), hl, 12, th.c("accent"))
			var p_rows: Array = p.get("rows", [])
			for ri in range(mini(2, p_rows.size())):
				var row: Array = p_rows[ri]
				var ry := cr.position.y + 40.0 + float(ri) * 17.0
				th.txt(ui, "ui", Vector2(cr.position.x + 9, ry), "%s %s" % [str(row[0]), str(row[1])], 12, th.c("ink_primary"))
				var r_det := str(row[2])
				var rd_w: float = th.font("body").get_string_size(r_det, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
				th.txt(ui, "body", Vector2(cr.end.x - rd_w - 8, ry), r_det, 11, th.c("ink_muted"))
			if str(p["id"]) == "body" and not run.body_cultivation_entries().is_empty():
				var det := str(p.get("details", ""))
				var d_w: float = th.font("body").get_string_size(det, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
				ui.draw_rect(Rect2(cr.position.x + 6, cr.end.y - 4, cr.size.x - 12, 2), th.c("accent"), true)
				if d_w <= cr.size.x - 16:
					th.txt(ui, "body", cr.position + Vector2(9, cr.size.y - 6), det, 9, th.c("accent"))
			sy += card_h + gap
		sy += 6.0
	else:
		var shown: Array = run.CANON_STAT_ORDER
		for key in shown:
			var val := int(st.get(key, 0))
			var ink: Color = th.c("cinnabar") if val < 0 else (th.c("accent") if val > 0 else th.c("ink_muted"))
			th.txt(ui, "ui", Vector2(sx, sy + 12.5), str(run.STAT_NAMES[key]), 12, th.c("ink_primary"))
			th.txt_center(ui, "ui_bold", Rect2(stats_panel.end.x - 74, sy, 60, 16), run.format_stat_value(key, val, true), 13, ink)
			sy += 17.5
		sy += 4.0
		var bc_entries: Array = run.body_cultivation_entries()
		var bc_line := "淬体：" + ("无" if bc_entries.is_empty() else "")
		if not bc_entries.is_empty():
			var bparts := PackedStringArray()
			for e in bc_entries:
				bparts.append("%s %s" % [str(e["label"]), str(e["bonus"])])
			bc_line += " · ".join(bparts)
		th.txt(ui, "body", Vector2(sx, sy + 10), bc_line, 10, th.c("accent") if not bc_entries.is_empty() else th.c("ink_muted"))
		sy += 15.0
		var legacy_parts := PackedStringArray()
		for lk in run.LEGACY_STAT_KEYS:
			var lv := int(st.get(lk, 0))
			if lv != 0:
				legacy_parts.append("%s %+d" % [str(run.STAT_NAMES.get(lk, lk)), lv])
		if not legacy_parts.is_empty():
			th.txt(ui, "body", Vector2(sx, sy + 10), "旧档遗留：" + " · ".join(legacy_parts), 9, th.c("ink_muted"))
			sy += 14.0
		var dao_main_p := str(run.cult.get("main_path", ""))
		var main_line := "主修：尚未立道"
		if not dao_main_p.is_empty():
			var dm: Dictionary = run.dao_multiplier_for(dao_main_p)
			var conf_pct := int(round(float(dm.get("conflict_penalty", 0.0)) * 100.0))
			var conf_txt := ("冲突-%d%%" % conf_pct) if conf_pct > 0 else "无冲突"
			main_line = "主修：%s ×%.2f（%s）" % [run.path_name(dao_main_p), float(dm.get("multiplier", 1.0)), conf_txt]
		th.txt(ui, "body", Vector2(sx, sy + 10), main_line, 10, th.c("ink_primary"))
		sy += 15.0
		var dao_mode_lbl := "硬核" if str(run.dao_mode) == "hardcore" else "休闲"
		var luck_v := int(st.get("luck", 0))
		th.txt(ui, "body", Vector2(sx, sy + 10), "气运档：%s(%+d) · %s道途" % [run.luck_tier_label(luck_v), luck_v, dao_mode_lbl], 10, th.c("ink_primary"))
		sy += 15.0
		th.txt(ui, "body", Vector2(sx, sy + 10), "气运作用于顽石/商铺/毛民/截杀（不加伤/暴击）", 9, th.c("ink_muted"))
		sy += 16.0
	ui.draw_rect(Rect2(sx, sy, sw, 1.0), th.c("border_warm"))
	th.txt(ui, "bold", Vector2(sx, sy + 20), "炼蛊精材", 14, th.c("ink_title"))
	comp._draw_material_stock(ui, paint, th, run.refinement, Rect2(sx, sy + 26, sw, 22))
	th.txt(ui, "body", Vector2(sx, sy + 62), "道痕精材 %d  ·  蛊胚 %d" % [REFINE.total_dao_materials(run.refinement), (run.refinement.get("embryos", []) as Array).size()], 10, th.c("ink_muted"))
	sy += 74.0
	if sy + 62.0 <= stats_panel.end.y:
		ui.draw_rect(Rect2(sx, sy, sw, 1.0), th.c("border_warm"))
		th.txt(ui, "body", Vector2(sx, sy + 20), run.essence_stage_label(), 14, th.c("ink_primary"))
		th.txt(ui, "body", Vector2(sx, sy + 39), "等级 %d  ·  真元 %.0f / %.0f" % [run.level, float(run.cult.get("zhenyuan", 0.0)), float(run.cult.get("zuida_zhenyuan", 440.0))], 12, th.c("ink_muted"))
		th.txt(ui, "body", Vector2(sx, sy + 57), "本命蛊  %s" % str(run.natal_gu_profile()["name"]), 12, th.c("ink_muted"))
		sy += 72.0
		if stats_panel.end.y - sy >= 75.0:
			paint.landscape(ui, "market", Rect2(sx, sy, sw, stats_panel.end.y - sy - 14))
