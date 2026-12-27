extends RefCounted

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const REFINE = preload("res://rules/brotato/refinement_system.gd")
const DAO = preload("res://rules/brotato/dao_traits.gd")
const DAO_TALENT = preload("res://rules/brotato/dao_talent_tree.gd")

const TAB_NAMES: Array[String] = ["商铺补给", "空窍突破", "魂魄修界", "道痕流派", "炼蛊合炼", "杀招图鉴", "顽石坊"]

var tab := 0
var sel_weapon := 0
var sel_item := ""
var dao_group_idx := 0
var dao_view_mode := "tree" # "tree" (天赋星图) or "milestones" (心印质变)
var sel_talent_node := "root"
var km_page := 0
var sel_path := "moon"
var aux_page := 0
var shop_stats_open := false
var converge_src := ""
var ref_cat := 0 # 0=weapon_upgrade, 1=relic, 2=aptitude, 3=canon_fusion, 4=liquor
var ref_style := "human"
var use_dao_mat := false
var use_sub_mat := false
var notice := ""
const STONE_REVEAL_TIME := 2.0
var stone_anim_active := false
var stone_anim_time := 0.0
var stone_anim_stone: Dictionary = {}
var stone_anim_message := ""


func reset_stone_animation() -> void:
	stone_anim_active = false
	stone_anim_time = 0.0
	stone_anim_stone = {}
	stone_anim_message = ""


func tick_stone_animation(delta: float) -> bool:
	if not stone_anim_active or stone_anim_time >= STONE_REVEAL_TIME:
		return false
	stone_anim_time = minf(STONE_REVEAL_TIME, stone_anim_time + maxf(0.0, delta))
	return true


func handle_action(act: String, run: Object, ref_ui, tut_ui) -> String:
	notice = ""
	if stone_anim_active:
		if act == "stone_reveal_close" and stone_anim_time >= STONE_REVEAL_TIME:
			reset_stone_animation()
		return "stay"
	if act.begins_with("tab:"):
		tab = clampi(int(act.substr(4)), 0, TAB_NAMES.size() - 1)
		return "stay"
	if act.begins_with("km_page:"):
		var last_page := maxi(0, ceili(float(run.defs.killer_moves.size()) / 14.0) - 1)
		km_page = clampi(int(act.get_slice(":", 1)), 0, last_page)
		return "stay"
	if act == "next_wave":
		return "start_wave"
	if act == "open_theme":
		tut_ui.theme_picker_open = true
		return "stay"
	if act == "open_help":
		tut_ui.chapter_idx = 0
		tut_ui.tutorial_open = true
		return "stay"
	if act == "toggle_auto_stone":
		run.cult["auto_stone"] = not bool(run.cult.get("auto_stone", true))
		return "stay"
	if act == "toggle_auto_km":
		run.auto_cast_km = not run.auto_cast_km
		return "stay"
	if act == "cycle_policy":
		var pols := CULT_V2.V2_ESSENCE_POLICIES
		var cur_i := pols.find(str(run.cult.get("essence_policy", "balanced")))
		run.cult["essence_policy"] = pols[(cur_i + 1) % pols.size()]
		return "stay"
	if act.begins_with("sel_w:"):
		sel_weapon = clampi(int(act.substr(6)), 0, maxi(0, run.weapons.size() - 1))
		return "stay"
	if act.begins_with("sel_it:"):
		sel_item = act.substr(7)
		return "stay"
	if act.begins_with("aux_page:"):
		aux_page = maxi(0, int(act.get_slice(":", 1)))
		return "stay"
	if act == "reserve_equip":
		if run.equip_reserve_gu(sel_item):
			notice = "%s已装入蛊槽" % str(run.defs.weapons_by_id[sel_item]["name"])
		return "stay"

	# Shop Tab Actions
	if act.begins_with("stone_buy:"):
		var result: Dictionary = run.buy_rough_stone(act.get_slice(":", 1))
		notice = str(result.get("message", result.get("reason", "")))
		return "stay"
	if act in ["stone_buy", "stone_open", "stone_sell"]:
		var result: Dictionary
		match act:
			"stone_buy": result = run.buy_rough_stone()
			"stone_open":
				if not run.rough_stones.is_empty():
					stone_anim_stone = (run.rough_stones[0] as Dictionary).duplicate(true)
				result = run.open_rough_stone()
				if bool(result.get("ok", false)):
					stone_anim_active = true
					stone_anim_time = 0.0
					stone_anim_message = str(result.get("message", ""))
					stone_anim_stone["display_kind"] = str(result.get("display_kind", stone_anim_stone.get("kind", "empty")))
					return "stay"
			_: result = run.sell_rough_stone()
		notice = str(result.get("message", result.get("reason", "")))
		return "stay"
	if act == "shop_stats":
		shop_stats_open = not shop_stats_open
		return "stay"
	if act == "shop_reroll":
		if not run.reroll_shop():
			notice = "元石不足无法刷新"
		return "stay"
	if act == "shop_feed":
		notice = "蛊虫已喂养" if run.settle_gu_upkeep() else "元石不足，暂无法补喂"
		return "stay"
	if act.begins_with("shop_buy:"):
		var res: Dictionary = run.buy_offer(int(act.substr(9)))
		if not bool(res.get("ok", false)):
			notice = str(res.get("reason", "购买失败"))
		elif res.get("mode") == "equipped":
			sel_weapon = run.weapons.size() - 1
		return "stay"
	if act.begins_with("shop_lock:"):
		var slot := int(act.substr(10))
		if slot >= 0 and slot < run.shop_locked.size():
			run.shop_locked[slot] = not bool(run.shop_locked[slot])
		return "stay"
	if act.begins_with("shang_buy:"):
		var sres: Dictionary = run.buy_shang_offer(act.substr(10))
		if not bool(sres.get("ok", false)):
			notice = str(sres.get("reason", ""))
		return "stay"
	if act == "w_combine":
		var cres: Dictionary = run.combine_weapon_slot(sel_weapon)
		if bool(cres.get("ok", false)):
			sel_weapon = int(cres["weapon_slot"])
			notice = "本命蛊升转成功！" if run.is_weapon_natal(sel_weapon) else "二合一升阶成功！"
		else:
			notice = str(cres.get("reason", ""))
		return "stay"
	if act == "w_sell":
		var sres: Dictionary = run.sell_weapon(sel_weapon)
		if bool(sres.get("ok", false)):
			sel_weapon = clampi(sel_weapon, 0, maxi(0, run.weapons.size() - 1))
			notice = "售出获 +%d 元石" % int(sres.get("gold", 0))
		else:
			notice = str(sres.get("reason", ""))
		return "stay"
	if act == "w_dismantle":
		var dres: Dictionary = run.dismantle_weapon(sel_weapon)
		if bool(dres.get("ok", false)):
			sel_weapon = clampi(sel_weapon, 0, maxi(0, run.weapons.size() - 1))
			notice = "拆解成功，获精材与道痕精材！"
		else:
			notice = str(dres.get("reason", ""))
		return "stay"
	if act == "w_natal":
		var nres: Dictionary = run.bind_natal_weapon(sel_weapon)
		notice = "已定为本命蛊！" if bool(nres.get("ok", false)) else str(nres.get("reason", ""))
		return "stay"
	if act == "w_nurture":
		var hres: Dictionary = run.nurture_weapon(sel_weapon)
		notice = "温养完成！" if bool(hres.get("ok", false)) else str(hres.get("reason", ""))
		return "stay"
	if act == "apt_push":
		if not run.shop_push_cultivation():
			notice = "需 12 元石或已达当前转巅峰"
		return "stay"
	if act == "apt_stab":
		if not run.shop_stabilize_wall():
			notice = "无法继续温壁稳固"
		return "stay"
	if act == "apt_ess":
		if not run.shop_buy_essence_restore():
			notice = "真元已满或需要 10 元石"
		return "stay"
	if act == "apt_purify":
		var pres := CULT_V2.purify_liquor_essence(run.cult, run.items)
		notice = "提纯 50 精元 · 催蛊和破境折合 120 普元" if bool(pres.get("ok", false)) else "需同转酒虫与 ≥100 普通真元（每波限2次）"
		return "stay"
	if act == "apt_invest":
		var st: Dictionary = run.compute_stats()
		var ires := CULT_V2.invest_breakthrough_essence(run.cult, 120.0, int(st.get("luck", 0)))
		if not bool(ires.get("ok", false)):
			notice = "需先修至本转巅峰或真元不足"
		else:
			notice = "灌注破境壁垒！已攒 %.0f / %.0f" % [float(ires["invested"]), float(ires["required"])]
		return "stay"
	if act == "apt_break":
		var bres := CULT_V2.attempt_rank_breakthrough(run.cult)
		if bool(bres.get("ok", false)):
			run.pending_perk_pick = true
			notice = "破转大成 · 踏入%s！" % CULT_V2.ZHUAN_NAMES[int(bres["zhuanshu"])]
		else:
			notice = "需攒满修为巅峰并注满破境真元池"
		return "stay"
	if act == "apt_suppress":
		var sr: Dictionary = run.shop_suppress_extreme_pressure()
		notice = "空窍压力降至 %.0f%%" % float(run.cult["yali"]) if bool(sr.get("ok", false)) else str(sr.get("reason", ""))
		return "stay"
	if act == "apt_fortify" or act == "apt_lotus":
		var id := "item_ri_eternal_aperture_gu" if act == "apt_fortify" else "item_ri_heavenly_essence_lotus"
		notice = str(run.defs.items_by_id[id]["name"]) + "已购入" if run.buy_aperture_item(id) else "当前无法购入"
		return "stay"

	# Soul Tab Actions
	if act == "soul_nourish":
		var prev := SOUL.preview_nourish(run.soul, int(run.items.get("item_ri_guts_gu", 0)) > 0)
		if not bool(prev["ok"]):
			notice = str(prev["reason"])
		elif run.gold < int(prev["price"]):
			notice = "需 %d 元石" % int(prev["price"])
		else:
			run.gold -= int(prev["price"])
			SOUL.shop_nourish(run.soul, int(run.items.get("item_ri_guts_gu", 0)) > 0)
			notice = "凝炼壮魂成功 · 魂底 +%.0f" % float(prev["gain"])
		return "stay"
	if act == "soul_refine":
		var prev := SOUL.preview_refine(run.soul)
		if not bool(prev["ok"]):
			notice = str(prev["reason"])
		elif run.gold < int(prev["price"]):
			notice = "需 %d 元石" % int(prev["price"])
		else:
			run.gold -= int(prev["price"])
			SOUL.shop_refine_impurity(run.soul)
			notice = "澄魂祛杂完成 · 杂浊 -25%"
		return "stay"
	if act == "soul_soothe":
		var prev := SOUL.preview_soothe(run.soul)
		if not bool(prev["ok"]):
			notice = str(prev["reason"])
		elif run.gold < int(prev["price"]):
			notice = "需 %d 元石" % int(prev["price"])
		else:
			run.gold -= int(prev["price"])
			SOUL.shop_soothe(run.soul)
			notice = "养魂安魄完成 · 魂伤恢复"
		return "stay"

	# Dao Marks Tab Actions
	if act.begins_with("dao_grp:"):
		dao_group_idx = int(act.substr(8))
		return "stay"
	if act.begins_with("dao_view:"):
		dao_view_mode = act.substr(9)
		return "stay"
	if act.begins_with("dao_sel:"):
		sel_path = act.substr(8)
		_sync_dao_group_for_path(run, sel_path)
		sel_talent_node = _best_focus_node(run, sel_path)
		return "stay"
	if act.begins_with("dao_node:"):
		var nid := act.substr(9)
		if sel_talent_node == nid:
			var chk := DAO_TALENT.can_upgrade(run.marks, run.dao_talents, sel_path, nid)
			if bool(chk["ok"]):
				var ures: Dictionary = run.upgrade_dao_talent(sel_path, nid)
				if bool(ures.get("ok", false)):
					var tree := DAO_TALENT.get_tree(sel_path, run.defs.paths)
					var nd: Dictionary = tree.get(nid, {})
					notice = "悟道成功：%s · %s (%d/%d)" % [run.path_name(sel_path), str(nd.get("name", nid)), int(ures["rank"]), int(ures["max_rank"])]
					return "stay"
		sel_talent_node = nid
		return "stay"
	if act == "dao_node_up":
		var ures: Dictionary = run.upgrade_dao_talent(sel_path, sel_talent_node)
		if bool(ures.get("ok", false)):
			var tree := DAO_TALENT.get_tree(sel_path, run.defs.paths)
			var nd: Dictionary = tree.get(sel_talent_node, {})
			notice = "悟道成功：%s · %s (%d/%d)" % [run.path_name(sel_path), str(nd.get("name", sel_talent_node)), int(ures["rank"]), int(ures["max_rank"])]
		else:
			notice = str(ures.get("reason", "暂无法点亮"))
		return "stay"
	if act == "dao_tree_reset":
		var rres: Dictionary = run.reset_dao_talents(sel_path)
		if bool(rres.get("ok", false)):
			sel_talent_node = "root"
			notice = "散印重修完成：返还 %d 点%s悟道点" % [int(rres.get("refunded", 0)), run.path_name(sel_path)]
		else:
			notice = str(rres.get("reason", "当前流派暂无已分配点数"))
		return "stay"
	if act == "dao_lock_main":
		run.cult["main_path"] = sel_path
		run.cult["main_path_locked"] = not (bool(run.cult.get("main_path_locked", false)) and str(run.cult.get("main_path", "")) == sel_path)
		notice = "已锁定主修：%s（商铺替换提升至 45%%）" % run.path_name(sel_path) if bool(run.cult["main_path_locked"]) else "已解除主修锁定"
		return "stay"
	if act == "dao_engrave":
		var eres: Dictionary = run.perform_engrave(sel_path)
		notice = "定向刻痕成功 +50 实道痕！" if bool(eres.get("ok", false)) else str(eres.get("reason", ""))
		return "stay"
	if act == "dao_undo_engrave":
		if not run.undo_last_engrave():
			notice = "当前无本波铭刻可撤回"
		return "stay"
	if act.begins_with("dao_csrc:"):
		converge_src = act.substr(9)
		return "stay"
	if act == "dao_converge":
		var cvres: Dictionary = run.perform_converge(converge_src, sel_path)
		notice = "异道归流成功 · %s +%d" % [run.path_name(sel_path), int(cvres.get("gained", 0))] if bool(cvres.get("ok", false)) else str(cvres.get("reason", ""))
		return "stay"

	# Refinement Tab Actions
	if act.begins_with("ref_cat:"):
		ref_cat = clampi(int(act.substr(8)), 0, 4)
		return "stay"
	if act == "ref_toggle_style":
		if ref_style == "human":
			if REFINE.can_use_hairy_style(run.refinement, int(run.insight.get("refinement", 0))):
				ref_style = "hairy"
			else:
				notice = "需炼道熟练度 ≥301 或 炼道心印 ≥25 开启毛民天地流"
		else:
			ref_style = "human"
		return "stay"
	if act == "ref_toggle_dao":
		use_dao_mat = not use_dao_mat
		return "stay"
	if act == "ref_toggle_sub":
		use_sub_mat = not use_sub_mat
		return "stay"
	if act.begins_with("caravan:"):
		var cres: Dictionary = run.buy_caravan_material(act.substr(8))
		if not bool(cres.get("ok", false)):
			notice = str(cres.get("reason", ""))
		return "stay"
	if act.begins_with("reverse:"):
		var rres: Dictionary = run.perform_reverse_refine(act.substr(8))
		if not bool(rres.get("ok", false)):
			notice = str(rres.get("reason", ""))
		return "stay"
	if act.begins_with("reagent_buy:"):
		var rid := act.substr(12)
		var rp: Dictionary = run.ext.recipes_full.get("reagent_prices", {})
		var cost := int(rp.get(rid, 10))
		if run.gold < cost:
			notice = "需要 %d 元石" % cost
		else:
			run.gold -= cost
			run.add_item(rid, 1)
			notice = "购入酒材：%s" % str((run.defs.items_by_id.get(rid, {}) as Dictionary).get("name", rid))
		return "stay"
	if act.begins_with("craft_orbit:"):
		var rid := act.substr(12)
		var rec := _find_recipe(run, rid)
		if rec.is_empty():
			return "stay"
		var opts := {
			"style": ref_style,
			"weapon_slot": sel_weapon,
			"use_dao_material": use_dao_mat,
			"use_substitute": use_sub_mat,
			"path": str(run.weapons[sel_weapon]["path"]) if (str(rec.get("category", "")) == "weapon_upgrade" and sel_weapon < run.weapons.size()) else str(rec.get("path", ""))
		}
		var sess: Dictionary = run.begin_orbit_refinement(rec, opts)
		if bool(sess.get("ok", false)):
			ref_ui.open_session(sess)
		else:
			notice = str(sess.get("reason", "无法开启炼蛊"))
		return "stay"
	if act.begins_with("resume_emb:"):
		var eid := act.substr(11)
		for emb in run.refinement.get("embryos", []):
			if str(emb.get("id", "")) == eid:
				var rec := _find_recipe(run, str(emb.get("recipe_id", "")))
				if not rec.is_empty():
					var sess: Dictionary = run.begin_orbit_refinement(rec, {
						"style": str(emb.get("style", "human")),
						"weapon_slot": int(emb.get("weapon_slot", sel_weapon)),
						"resume_embryo_id": eid,
						"path": str(emb.get("path", ""))
					})
					if bool(sess.get("ok", false)):
						ref_ui.open_session(sess)
					else:
						notice = str(sess.get("reason", ""))
				break
		return "stay"

	return "none"


func _find_recipe(run: Object, rid: String) -> Dictionary:
	for cat in ["weapon_upgrade", "relic", "aptitude", "canon_fusion", "liquor"]:
		for r in run.ext.recipes_full.get(cat, []):
			if str(r["id"]) == rid:
				return r
	return {}


func draw(ui: CanvasItem, paint, th, run: Object, hits: Array, vp: Vector2) -> void:
	th.backdrop(ui, vp)
	if tab == 0:
		ui.draw_rect(Rect2(Vector2.ZERO, vp), Color(th.c("bg_paper"), 0.55))
	var mx := maxf(16.0, (vp.x - 1300.0) * 0.45)
	var top := Rect2(mx, 10, vp.x - mx * 2.0, 53)
	ui.draw_rect(top, Color(th.c("bg_card"), 0.94))
	th.txt(ui, "brush", top.position + Vector2(14, 34), "蛊师宝鉴", 24, th.c("ink_title"))
	var difficulty: Dictionary = run.DIFFICULTY.profile(run.difficulty_id)
	th.txt(ui, "ui", top.position + Vector2(136, 33),
		"%s · 第 %d/%d 波" % [difficulty["name"], run.wave, run.max_waves], 14, th.c("ink_primary"))
	th.txt(ui, "ui_bold", top.position + Vector2(274, 33), "元石 %d" % run.gold, 19, th.ui_text_color("gold"))
	var high_tier_rate := float(difficulty["shop_high_tier"])
	if high_tier_rate < 1.0:
		th.txt(ui, "ui", top.position + Vector2(414, 33), "高转抽取 ×%.2f" % high_tier_rate, 13, th.c("ink_muted"))
	var x := top.end.x
	th.quiet_btn(ui, hits, "toggle_auto_stone", Rect2(x - 423, 18, 103, 36),
		"自动补元 " + ("开" if bool(run.cult.get("auto_stone", true)) else "关"), bool(run.cult.get("auto_stone", true)), true, false, 13)
	th.quiet_btn(ui, hits, "open_settings", Rect2(x - 312, 18, 48, 36), "设置", false, true, false, 13)
	th.quiet_btn(ui, hits, "open_theme", Rect2(x - 255, 18, 48, 36), "配色", false, true, false, 13)
	th.quiet_btn(ui, hits, "open_help", Rect2(x - 198, 18, 48, 36), "教程", false, true, false, 13)
	th.quiet_btn(ui, hits, "next_wave", Rect2(x - 138, 18, 126, 36),
		"出战 第%d波" % (run.wave + 1) if run.wave < run.max_waves else "查看战果", false, true, true, 16)

	var tab_area := Rect2(mx, 67, top.size.x, 34)
	ui.draw_rect(tab_area, Color(th.c("bg_card"), 0.94))
	var tw := tab_area.size.x / TAB_NAMES.size()
	var points: int = run.dao_talent_total_available()
	for i in range(TAB_NAMES.size()):
		var tr := Rect2(mx + i * tw, tab_area.position.y, tw, tab_area.size.y)
		var label := TAB_NAMES[i] + ("  +%d" % points if i == 3 and points > 0 else "")
		th.quiet_btn(ui, hits, "tab:%d" % i, tr, label, tab == i, true, false, 15)

	if notice != "":
		var nb := Rect2(mx, 106, top.size.x, 26)
		ui.draw_rect(nb, th.c("bg_card_alt"))
		th.txt_center(ui, "body", nb, notice, 13, th.c("ink_primary"))

	var main_r := Rect2(mx, 140 if notice != "" else 109, top.size.x, vp.y - (156 if notice != "" else 125))

	match tab:
		0: _draw_shop_tab(ui, paint, th, run, hits, main_r)
		1: _draw_aperture_tab(ui, paint, th, run, hits, main_r)
		2: _draw_soul_tab(ui, paint, th, run, hits, main_r)
		3: _draw_dao_tab(ui, paint, th, run, hits, main_r)
		4: _draw_refine_tab(ui, paint, th, run, hits, main_r)
		5: _draw_km_tab(ui, paint, th, run, hits, main_r)
		6: _draw_stone_shop(ui, paint, th, run, hits, main_r)


func _draw_stone_shop(ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	th.panel(ui, r, "bg_card", "border_gold", 1.2)
	th.frame(ui, r)
	var x := r.position.x + 25.0
	var y := r.position.y + 38.0
	th.txt(ui, "brush", Vector2(x, y), "顽石坊", 26, th.c("ink_title"))
	th.txt(ui, "body", Vector2(x + 120, y), "五等品相 · 每种每波限购一块 · 蛊虫概率仅供游戏参考", 13, th.c("ink_muted"))
	var gap := 8.0
	var card_w := (r.size.x - 50.0 - gap * 4.0) / 5.0
	var top := y + 24.0
	for i in range(run.ROUGH_GRADES.size()):
		var grade: Dictionary = run.ROUGH_GRADES[i]
		var card := Rect2(x + i * (card_w + gap), top, card_w, 205)
		th.panel(ui, card, "bg_sidebar", "border_warm", 1.0)
		var center := card.position + Vector2(card_w * 0.5, 54)
		if not paint.draw_file(ui, str(grade["icon"]), center, Vector2(90, 90)):
			ui.draw_circle(center, 30, Color("8a6e53"))
		th.txt_center(ui, "bold", Rect2(card.position + Vector2(0, 103), Vector2(card_w, 24)), str(grade["name"]), 15, th.c("ink_title"))
		th.txt_center(ui, "body", Rect2(card.position + Vector2(0, 129), Vector2(card_w, 20)), "蛊虫 %d%% · 空石 %d%%" % [grade["gu"], grade["empty"]], 11, th.c("ink_muted"))
		var sold: bool = int(run.stone_shop_stock.get(grade["id"], -1)) == run.wave or (grade["id"] == "mixed" and run.stone_shop_bought_wave == run.wave)
		th.btn(ui, hits, "stone_buy:" + str(grade["id"]), Rect2(card.position + Vector2(8, 160), Vector2(card_w - 16, 34)),
			"已售" if sold else "%d 元石" % grade["price"], false, not sold and run.gold >= int(grade["price"]), true, 13)
	var bag_y := top + 224
	var count: int = run.rough_stones.size()
	var stone: Dictionary = run.rough_stones[0] if count > 0 else {}
	var grade: Dictionary = run.rough_grade(str(stone.get("grade", "mixed")))
	var sale: int = maxi(5, int(floor(float(grade["price"]) * 0.4)))
	th.txt(ui, "bold", Vector2(x, bag_y + 18), "石囊  %d 块" % count, 18, th.c("ink_title"))
	th.txt(ui, "body", Vector2(x, bag_y + 47), "下一块：%s" % str(grade["name"]) if count > 0 else "开矿或购石后，可在此解石", 13, th.c("ink_muted"))
	th.txt(ui, "body", Vector2(x, bag_y + 72), "依次解石或出售；售出价约为标价的四成。蛊虫满额时转为凡材。", 12, th.c("ink_muted"))
	var bw := 140.0
	th.btn(ui, hits, "stone_open", Rect2(r.end.x - 2 * bw - 44, bag_y + 18, bw, 38), "解开一块", false, count > 0, true, 14)
	th.btn(ui, hits, "stone_sell", Rect2(r.end.x - bw - 25, bag_y + 18, bw, 38), "售出 · %d 元石" % sale, false, count > 0, false, 13)
	if stone_anim_active:
		_draw_stone_reveal(ui, paint, th, run, hits, r)


func _draw_stone_reveal(ui: CanvasItem, paint, th, run: Object, hits: Array, bounds: Rect2) -> void:
	hits.clear()
	ui.draw_rect(Rect2(Vector2.ZERO, ui.get_viewport_rect().size), Color(0.025, 0.035, 0.03, 0.77))
	var size := Vector2(minf(520.0, bounds.size.x - 24.0), minf(420.0, bounds.size.y - 24.0))
	var panel := Rect2(bounds.get_center() - size * 0.5, size)
	var paper: Color = th.c("bg_card")
	paper.a = 1.0
	ui.draw_rect(panel, paper)
	th.txt_center(ui, "brush", Rect2(panel.position + Vector2(12, 17), Vector2(size.x - 24, 34)), "解  石", 25, th.c("ink_title"))
	var center := panel.position + Vector2(size.x * 0.5, size.y * 0.48)
	var grade: Dictionary = run.rough_grade(str(stone_anim_stone.get("grade", "mixed")))
	var t := stone_anim_time
	var reveal := t >= STONE_REVEAL_TIME
	var kind := str(stone_anim_stone.get("display_kind", stone_anim_stone.get("kind", "empty")))
	var glow := Color("b9a472") if kind == "empty" else Color("e5cb79")
	if not reveal:
		_draw_stone_shell(ui, paint, str(grade["icon"]), center, t)
	if reveal:
		ui.draw_circle(center, 76, Color(glow, 0.12))
		if kind == "gu":
			var item: Dictionary = run.defs.items_by_id.get(str(stone_anim_stone.get("id", "")), {})
			paint.draw_file(ui, str(item.get("icon", "")), center, Vector2.ONE * 125.0)
		elif kind == "material":
			paint.draw_material(ui, "mortal", center, 125.0)
		elif kind == "gold":
			ui.draw_circle(center, 32, Color("d6b65e"))
			ui.draw_circle(center, 24, Color("f5e3a2"))
			th.txt_center(ui, "bold", Rect2(center - Vector2(22, 17), Vector2(44, 34)), "元", 22, Color("74572f"))
		else:
			th.txt_center(ui, "brush", Rect2(center - Vector2(60, 22), Vector2(120, 44)), "空", 35, th.c("ink_muted"))
		th.txt_center(ui, "bold", Rect2(panel.position + Vector2(20, size.y - 105), Vector2(size.x - 40, 28)), stone_anim_message, 16, th.c("ink_title"))
		th.btn(ui, hits, "stone_reveal_close", Rect2(panel.get_center().x - 75, panel.end.y - 58, 150, 36), "收下", false, true, true, 14)
	else:
		var phase_text := "细磨石皮……" if t < 0.7 else ("石皮崩落……" if t < 1.45 else "揭晓机缘……")
		th.txt_center(ui, "body", Rect2(panel.position + Vector2(20, size.y - 80), Vector2(size.x - 40, 28)), phase_text, 15, th.c("ink_muted"))


func _draw_stone_shell(ui: CanvasItem, paint, icon: String, center: Vector2, elapsed: float) -> void:
	const FIRST_TAP := 0.31
	const SECOND_TAP := 0.56
	const BREAK_TIME := 0.86
	var texture: Texture2D = paint._texture(icon) if paint.enabled else null
	var art_size := texture.get_size() if texture != null else Vector2(174, 152)
	art_size *= 174.0 / maxf(art_size.x, art_size.y)
	var floor_y := center.y + 80.0
	var stone_center := Vector2(center.x, floor_y - art_size.y * 0.5)
	var strike := stone_center + Vector2(39, -art_size.y * 0.28)
	var shadow_alpha := 1.0 - smoothstep(1.64, STONE_REVEAL_TIME, elapsed)

	# A soft contact shadow establishes the same surface for the stone and fragments.
	ui.draw_set_transform(Vector2(center.x, floor_y - 2.0), 0.0, Vector2(1.0, 0.16))
	for band in range(5):
		ui.draw_circle(Vector2.ZERO, 86.0 - band * 11.0, Color(0.23, 0.19, 0.13, 0.045 * shadow_alpha))
	ui.draw_set_transform(Vector2.ZERO)

	_draw_stone_dust(ui, strike, elapsed - FIRST_TAP, 5, 0.7)
	_draw_stone_dust(ui, strike, elapsed - SECOND_TAP, 7, 1.0)
	if elapsed < BREAK_TIME:
		var tap_age := elapsed - (SECOND_TAP if elapsed >= SECOND_TAP else FIRST_TAP)
		var hit := 0.0
		if tap_age >= 0.0:
			hit = sin(tap_age * 44.0) * (1.0 - smoothstep(0.0, 0.14, tap_age))
		paint.draw_file(ui, icon, stone_center + Vector2(-4.5 * hit, -absf(hit) * 2.3),
			art_size, Color.WHITE, -0.045 * hit)
		return

	var age := elapsed - BREAK_TIME
	var shell_fade := 1.0 - smoothstep(0.04, 0.19, age)
	if shell_fade > 0.0:
		paint.draw_file(ui, icon, stone_center + Vector2(-age * 18.0, age * 36.0),
			art_size, Color(1, 1, 1, shell_fade), -age * 0.22)
	if texture != null:
		_draw_stone_fragments(ui, texture, stone_center, floor_y, age)
	_draw_stone_dust(ui, strike, age, 13, 1.2)
	_draw_stone_dust(ui, Vector2(center.x - 23, floor_y - 3), age - 0.36, 10, 0.66)


func _draw_stone_fragments(ui: CanvasItem, texture: Texture2D, center: Vector2,
		floor_y: float, age: float) -> void:
	const GRAVITY := 590.0
	# Local offsets, size and sideways kick in back-to-front drawing order.
	const CHUNKS := [
		[Vector2(10, -36), 49.0, 82.0, 0.01],
		[Vector2(-20, -16), 64.0, -78.0, 0.08],
		[Vector2(30, 9), 44.0, 104.0, 0.11],
		[Vector2(-42, -18), 23.0, -123.0, 0.13],
		[Vector2(47, 17), 24.0, 145.0, 0.05],
		[Vector2(3, 30), 52.0, -26.0, 0.15],
		[Vector2(-24, 40), 21.0, -62.0, 0.19],
	]
	for index in range(CHUNKS.size()):
		var chunk: Array = CHUNKS[index]
		var life := age - float(chunk[3])
		if life < 0.0:
			continue
		var start := center + Vector2(chunk[0])
		var extent: float = chunk[1]
		var floor := floor_y - 9.0 + float(index) * 2.2
		var drop := maxf(0.0, floor - extent * 0.49 - start.y)
		var lift := -32.0 - float(index % 3) * 12.0
		var landing := (-lift + sqrt(lift * lift + 2.0 * GRAVITY * drop)) / GRAVITY
		var flight := minf(life, landing)
		var settle := maxf(0.0, life - landing)
		var fall := lift * flight + 0.5 * GRAVITY * flight * flight
		fall += minf(0.0, -31.0 * settle + 0.5 * GRAVITY * settle * settle)
		var slide := 0.055 * (1.0 - exp(-settle * 17.0))
		var pos := start + Vector2(float(chunk[2]) * (flight + slide), fall)
		var rotation_time := flight + slide
		var rotation := Vector3(-0.30 + rotation_time * 2.2, float(index) * 1.37 + rotation_time * 3.3,
			-0.14 + rotation_time * signf(float(chunk[2])) * 1.0)
		var alpha := smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.82, 1.13, age))
		_draw_solid_stone_chunk(ui, texture, pos, floor, extent, rotation, alpha, index)


func _draw_solid_stone_chunk(ui: CanvasItem, texture: Texture2D, center: Vector2, floor: float,
		extent: float, rotation: Vector3, alpha: float, variant: int) -> void:
	const RIM := [
		Vector2(-0.52, 0.17), Vector2(-0.33, -0.43), Vector2(0.21, -0.50),
		Vector2(0.55, -0.05), Vector2(0.28, 0.45),
	]
	const LIGHT := Vector3(-0.36, -0.73, 0.58)
	var basis := Basis.from_euler(rotation)
	var points := PackedVector3Array()
	var bottom_y := 0.0
	for ring in range(3):
		var width: float = [0.71, 1.0, 0.64][ring]
		var height: float = [0.43, -0.04, -0.47][ring]
		for corner in RIM.size():
			var rim: Vector2 = RIM[corner]
			var bevel := 0.86 + 0.065 * float((corner * 3 + variant) % 5)
			var thickness := 0.83 + 0.11 * float(variant % 4)
			var vertex := Vector3(rim.x * width * bevel + float(ring - 1) * 0.065,
				height * thickness, rim.y * width * bevel)
			var point := (basis * vertex) * extent
			points.append(point)
			bottom_y = maxf(bottom_y, point.y)
	center.y = minf(center.y, floor - bottom_y)

	for corner in RIM.size():
		var next := (corner + 1) % RIM.size()
		_draw_stone_face(ui, texture, points, [5 + corner, corner, next, 5 + next], center,
			LIGHT, alpha, variant + corner)
		_draw_stone_face(ui, texture, points, [10 + corner, 5 + corner, 5 + next, 10 + next], center,
			LIGHT, alpha, variant + corner + 3)
	_draw_stone_face(ui, texture, points, [10, 11, 12, 13, 14], center, LIGHT, alpha, variant)
	_draw_stone_face(ui, texture, points, [4, 3, 2, 1, 0], center, LIGHT, alpha, variant + 4)


func _draw_stone_face(ui: CanvasItem, texture: Texture2D, points: PackedVector3Array, face: Array,
		center: Vector2, light: Vector3, alpha: float, pattern: int) -> void:
	var edge_a := points[face[1]] - points[face[0]]
	var edge_b := points[face[2]] - points[face[0]]
	var normal := edge_a.cross(edge_b).normalized()
	if normal.z <= 0.0:
		return
	var positions := PackedVector2Array()
	for vertex in face:
		var point := points[vertex]
		positions.append(center + Vector2(point.x, point.y))
	var exposure := 0.50 + 0.63 * maxf(0.0, normal.dot(light))
	var pigment := PackedColorArray([Color(exposure, exposure, exposure, alpha)])
	# Sample well inside the source sprite so faces carry the grade's stone texture.
	var sample := Vector2(0.36 + float(pattern % 3) * 0.055, 0.33 + float(pattern % 4) * 0.045)
	var uvs := PackedVector2Array([sample, sample + Vector2(0.0, 0.22),
		sample + Vector2(0.24, 0.19), sample + Vector2(0.22, 0.02)])
	if face.size() == 5:
		uvs = PackedVector2Array([sample, sample + Vector2(0.05, 0.20),
			sample + Vector2(0.22, 0.24), sample + Vector2(0.28, 0.12), sample + Vector2(0.20, 0.01)])
	ui.draw_polygon(positions, pigment, uvs, texture)


func _draw_stone_dust(ui: CanvasItem, center: Vector2, age: float, count: int, strength: float) -> void:
	const LIFETIME := 0.45
	if age < 0.0 or age >= LIFETIME:
		return
	for index in range(count):
		var variation := float((index * 29) % 19) / 18.0
		var time := maxf(0.0, age - float(index % 4) * 0.018)
		var alpha := smoothstep(0.0, 0.035, time) * (1.0 - smoothstep(0.10, LIFETIME, age))
		var velocity := Vector2(lerpf(-83.0, 49.0, variation), -18.0 - float(index % 5) * 8.0)
		var offset := (velocity * time + Vector2(0, 57.0 * time * time)) * strength
		var grain := (1.0 + float(index % 3)) * strength
		var shade := lerpf(0.38, 0.69, variation)
		ui.draw_rect(Rect2((center + offset).round(), Vector2.ONE * grain), Color(shade, shade * 0.86, shade * 0.68, alpha * 0.72))


func _can_combine_slot(run: Object, slot: int) -> bool:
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


func _is_km_component(run: Object, gu_id: String) -> bool:
	for km in run.defs.killer_moves:
		for req in km.get("required_gu", []):
			if str(req.get("gu_id", "")) == gu_id:
				return true
		for grp in km.get("alt_required_gu", []):
			if grp is Array:
				for req in grp:
					if str(req.get("gu_id", "")) == gu_id:
						return true
	return false


func _shop_tier_color(run: Object, tier: int) -> Color:
	var cols: Array = run.defs.TIER_COLORS
	return cols[clampi(tier, 0, cols.size() - 1)] if not cols.is_empty() else Color("c9a452")


func _draw_shop_tab(ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	var left_w: float = r.size.x - 320.0
	var st: Dictionary = run.compute_stats()
	var main_p: String = str(run.cult.get("main_path", ""))
	var main_locked: bool = bool(run.cult.get("main_path_locked", false))

	var offer_w: float = (left_w - 30.0) / 4.0
	var top_h := 208.0
	for i in range(4):
		var cr := Rect2(r.position.x + i * (offer_w + 10.0), r.position.y, offer_w, top_h)
		var offer: Dictionary = run.shop_offers[i] if i < run.shop_offers.size() else {}
		var locked: bool = i < run.shop_locked.size() and bool(run.shop_locked[i])
		ui.draw_rect(cr, th.c("bg_card_alt") if locked else th.c("bg_card"))
		if offer.is_empty():
			th.txt_center(ui, "body", cr, "暂无货品", 12, th.c("ink_muted"))
			continue

		var bought := bool(offer.get("bought", false))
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
		paint.draw_file(ui, str(offer.get("icon", "")), cr.position + Vector2(35, 40), Vector2.ONE * 45, tint)
		var ink: Color = th.c("ink_muted") if bought else th.c("ink_title")
		th.txt(ui, "ui_bold", cr.position + Vector2(62, 34), name, 18, ink)
		var meta := "%s · %s" % [run.path_name(path), type]
		if is_weapon:
			meta += " · %d转" % (tier + 1)
		var meta_color: Color = th.ui_text_color(str(definition.get("kind", "")))
		th.txt(ui, "ui", cr.position + Vector2(62, 54), meta, 13, th.c("ink_muted") if bought else meta_color)
		ui.draw_rect(Rect2(cr.position + Vector2(14, 69), Vector2(25, 2)), _shop_tier_color(run, tier))
		var detail_line := ""
		if not bought and not bool(status["ok"]):
			detail_line = str(status["reason"])
		elif not bought and is_weapon:
			var timing: Dictionary = run.shop_weapon_timing(offer, status, st)
			if not timing.is_empty():
				var prefix := "合后 " if mode == "combined" else ""
				detail_line = "%s%.1f 真元 · %.2fs" % [prefix, timing["essence"], timing["cooldown"]]
		if detail_line != "":
			th.txt(ui, "ui_bold", cr.position + Vector2(14, 87), detail_line, 13, th.c("ink_primary"))
		var desc: String = str(offer.get("desc", ""))
		if not bought and _is_km_component(run, id):
			desc = "杀招材料 · " + desc
		th.draw_wrapped(ui, "ui", cr.position + Vector2(14, 105), cr.size.x - 28, desc, 13, th.c("ink_primary"), 17.0, 4)

		var can_buy: bool = status["ok"]
		var buy_label := "%s %d 元石" % ["合并" if mode == "combined" else "购买", int(offer["price"])]
		if bought:
			buy_label = "已售罄"
		th.quiet_btn(ui, hits, "shop_buy:%d" % i, Rect2(cr.position.x + 12, cr.end.y - 39, cr.size.x - 76, 29),
			buy_label, false, can_buy, can_buy, 15)
		if not bought:
			th.quiet_btn(ui, hits, "shop_lock:%d" % i, Rect2(cr.end.x - 58, cr.end.y - 39, 47, 29),
				"已锁" if locked else "锁定", locked, true, false, 13)

	# 2. Reroll + Status / Shang Market Strip
	var bar_r := Rect2(r.position.x, r.position.y + top_h + 10, left_w, 40)
	var rr_cost: int = run.reroll_cost()
	var rr_lbl := "免费刷新 (%d)" % run.free_rerolls if run.free_rerolls > 0 else "刷新货摊 (%d 元石)" % rr_cost
	th.quiet_btn(ui, hits, "shop_reroll", Rect2(bar_r.position.x, bar_r.position.y + 1, 160, 35), rr_lbl, false, run.gold >= rr_cost, false, 13)

	var shang: Array = run.shang_market_offers()
	if not shang.is_empty():
		var sx: float = bar_r.position.x + 180.0
		th.txt(ui, "bold", Vector2(sx, bar_r.position.y + 24), "商家坊市:", 12, th.c("ink_title"))
		sx += 68.0
		for soff in shang:
			var label := "%s(%s)" % [str(soff["name"]), "已满" if bool(soff["owned"]) else ("%d元石" % int(soff["price"]) if bool(soff["unlocked"]) else "W%d" % int(soff["wave_req"]))]
			th.quiet_btn(ui, hits, "shang_buy:%s" % str(soff["id"]), Rect2(sx, bar_r.position.y + 3, 152, 34), label, false, bool(soff["unlocked"]) and not bool(soff["owned"]) and run.gold >= int(soff["price"]), false, 11)
			sx += 158.0
	else:
		var main_label: String = run.path_name(main_p) if main_p != "" else "未定"
		th.txt(ui, "body", bar_r.position + Vector2(176, 23),
			"主修 %s%s   ·   气运 %d" % [main_label, "（锁定）" if main_locked else "", int(st.get("luck", 0))], 12, th.c("ink_muted"))

	# 3. Bottom Left: Equipped Weapons (6 detailed slots) + Inspector + Action Bar + Aux Gu Pocket
	var eq_y: float = bar_r.position.y + 50.0
	var eq_r := Rect2(r.position.x, eq_y, left_w, r.position.y + r.size.y - eq_y)
	th.panel(ui, eq_r, "bg_card", "border_warm", 1.4)
	th.txt(ui, "bold", eq_r.position + Vector2(14, 22), "主战蛊 %d / 6" % run.weapons.size(), 14, th.c("ink_title"))
	var feed_due := int(run.cult.get("gu_feed_due", 0))
	var feed_paid := int(run.wave_summary.get("gu_upkeep_paid", 0))
	if feed_due > 0:
		th.quiet_btn(ui, hits, "shop_feed", Rect2(eq_r.end.x - 235, eq_r.position.y + 3, 221, 24),
			"饥饿耗元 +25%% · 补喂 %d 石" % feed_due, false, run.gold >= feed_due, false, 12)
	elif feed_paid > 0:
		th.txt_center(ui, "body", Rect2(eq_r.end.x - 170, eq_r.position.y + 4, 156, 23),
			"养蛊已付 %d 元石" % feed_paid, 12, th.c("ink_muted"))

	sel_weapon = clampi(sel_weapon, 0, maxi(0, run.weapons.size() - 1))
	var slot_gap: float = 8.0
	var slot_w: float = (eq_r.size.x - 28.0 - slot_gap * 5.0) / 6.0
	var slot_h: float = 88.0
	for i in range(6):
		var wr := Rect2(eq_r.position.x + 14.0 + float(i) * (slot_w + slot_gap), eq_r.position.y + 30.0, slot_w, slot_h)
		if i < run.weapons.size():
			var w: Dictionary = run.weapons[i]
			var wd: Dictionary = run.defs.weapons_by_id.get(str(w["id"]), {})
			var is_s: bool = (i == sel_weapon)
			var qg: String = str(w.get("quality", "normal"))
			var qcol: Color = Color.html(str(REFINE.QUALITY_COLORS.get(qg, "#c9a452")))
			var is_nat: bool = run.is_weapon_natal(i)
			var injured: bool = int((run.refinement.get("injured_weapons", {}) as Dictionary).get("slot_%d" % i, 0)) > 0
			ui.draw_rect(wr, th.c("bg_card_alt" if is_s else "bg_sidebar"), true)
			ui.draw_rect(Rect2(wr.position.x, wr.position.y, wr.size.x, 4.0), qcol, true)
			ui.draw_rect(wr, th.c("accent") if is_s else (qcol if qg != "normal" else th.c("border_warm")), false, 2.3 if is_s else 1.2)

			var i_box := Rect2(wr.position.x + 5, wr.position.y + 8, 46, 46)
			if th.is_mcs():
				th.draw_jade_slot(ui, i_box)
				paint.draw_file(ui, str(wd.get("icon", "")), i_box.get_center(), Vector2(28, 28))
			else:
				ui.draw_rect(i_box, th.c("bg_card"), true)
				ui.draw_rect(i_box, th.c("border_warm"), false, 1.0)
				paint.draw_file(ui, str(wd.get("icon", "")), i_box.get_center(), Vector2(36, 36))

			var short_wn: String = str(wd.get("name", "")).split("（")[0].split("(")[0]
			th.txt(ui, "ui_bold", wr.position + Vector2(52, 24), short_wn, 13, th.c("ink_title"))
			var qstr: String = "" if qg == "normal" else str(REFINE.QUALITY_LABELS.get(qg, ""))
			var tag_s := "%d转%s" % [run.get_weapon_gu_rank(w), ("·" + qstr) if qstr != "" else ""]
			var qtxt_col: Color = (qcol.darkened(0.34) if th.is_light() else qcol) if qg != "normal" else th.c("accent")
			th.txt(ui, "bold", wr.position + Vector2(54, 41), tag_s, 10, qtxt_col)
			if not run.can_activate_weapon(i):
				th.txt(ui, "bold", wr.position + Vector2(54, 54), "修为不足", 10, Color("d94a4a"))
			elif run.can_use_lotus_bridge(w):
				th.txt(ui, "bold", wr.position + Vector2(54, 54), "宝莲供元", 10, th.c("accent"))
			elif injured:
				th.txt(ui, "bold", wr.position + Vector2(54, 54), "轻伤-15%", 10, Color("d94a4a"))
			if is_nat:
				th.txt(ui, "bold", Vector2(wr.end.x - 35, wr.position.y + 54), "★本命", 10, Color("c98a18"))

			var ws: Dictionary = run.effective_weapon_stats(i, st)
			var div_y: float = wr.position.y + 62.0
			ui.draw_line(Vector2(wr.position.x + 6, div_y), Vector2(wr.position.x + wr.size.x - 6, div_y), th.c("border_warm"), 1.0)
			var timing := "伤%.0f · %.2fs · 射%.0f" % [float(ws["damage"]), float(ws["cooldown"]), float(ws["range"])]
			if bool(wd.get("utility", false)):
				var category: String = {"defense": "受击", "movement": "冲刺", "control": "控场"}.get(wd["kind"], "催动")
				timing = "%s · %.1fs · %.0f元" % [category, float(ws["cooldown"]), run.weapon_essence_cost(i, ws)]
			th.txt_center(ui, "body", Rect2(wr.position.x + 4, div_y + 3, wr.size.x - 8, 20), timing, 10, th.c("ink_primary"))
			hits.append({"id": "sel_w:%d" % i, "rect": wr, "enabled": true})
		else:
			th.panel(ui, wr, "bg_sidebar", "border_warm", 1.0)
			th.txt_center(ui, "body", wr, "空槽 %d" % (i + 1), 12, th.c("ink_muted"))

	# Selected weapon action buttons
	var ay: float = eq_r.position.y + 128.0
	var can_comb: bool = _can_combine_slot(run, sel_weapon)
	th.quiet_btn(ui, hits, "w_combine", Rect2(eq_r.position.x + 14, ay, 130, 32), "二合一升转!" if can_comb else "二合一升转", can_comb, can_comb, can_comb, 12)
	th.quiet_btn(ui, hits, "w_dismantle", Rect2(eq_r.position.x + 152, ay, 122, 32), "拆解为精材", false, run.weapons.size() > 1 and not run.is_weapon_natal(sel_weapon), false, 12)
	th.quiet_btn(ui, hits, "w_sell", Rect2(eq_r.position.x + 282, ay, 108, 32), "售出回收", false, run.weapons.size() > 1 and not run.is_weapon_natal(sel_weapon), false, 12)
	var natal_block: String = run.natal_binding_block_reason(sel_weapon)
	th.quiet_btn(ui, hits, "w_natal", Rect2(eq_r.position.x + 398, ay, 114, 32),
		"定本命蛊" if natal_block.is_empty() else natal_block, run.is_weapon_natal(sel_weapon), natal_block.is_empty(), false, 12)
	th.quiet_btn(ui, hits, "w_nurture", Rect2(eq_r.position.x + 520, ay, 118, 32), "温养/疗伤", false, REFINE.has_materials(run.refinement, {"mortal": 1}), false, 12)

	# Selected Weapon Compact Info Strip
	var ws_y: float = ay + 38.0
	if sel_weapon < run.weapons.size():
		var sw: Dictionary = run.weapons[sel_weapon]
		var swd: Dictionary = run.defs.weapons_by_id.get(str(sw["id"]), {})
		var sws: Dictionary = run.effective_weapon_stats(sel_weapon, st)
		var sw_path: String = str(sw.get("path", swd.get("path", "moon")))
		var ess_c: float = run.weapon_essence_cost(sel_weapon, sws)
		var info_r := Rect2(eq_r.position.x + 14, ws_y, eq_r.size.x - 28, 28)
		th.panel(ui, info_r, "pill_bg", "border_warm", 1.0)
		var info := "【%s】%s · 耗元 %.1f · 冷却 %.2f 秒" % [str(swd.get("name", "")).split("（")[0], run.path_name(sw_path), ess_c, float(sws["cooldown"])]
		if bool(swd.get("utility", false)):
			info += " · " + str(swd["description"])
		else:
			info += " · 暴击 %.0f%% · 穿透 %d · 弹数 %d" % [float(sws["crit_chance"]) * 100.0, int(sws["piercing"]), int(sws["nb_projectiles"])]
		th.txt(ui, "bold", info_r.position + Vector2(10, 18), info, 11, th.c("ink_primary"))

	# 4. Auxiliary Gu Pocket (Clickable Framed Tiles + Selected Item Inspector!)
	var p_top: float = ws_y + 38.0
	th.txt(ui, "bold", Vector2(eq_r.position.x + 14, p_top + 10), "辅助蛊囊 %d 种" % run.item_order.size(), 13, th.c("ink_title"))
	if sel_item == "" and not run.item_order.is_empty():
		sel_item = str(run.item_order[0])
	elif sel_item != "" and not run.items.has(sel_item) and not run.item_order.is_empty():
		sel_item = str(run.item_order[0])

	var det_r := Rect2(eq_r.position.x + 14, eq_r.end.y - 54, eq_r.size.x - 28, 44)
	var iy: float = p_top + 20.0
	var cols := maxi(1, floori((eq_r.size.x - 24.0) / 52.0))
	var rows := maxi(1, floori((det_r.position.y - iy - 2.0) / 52.0))
	var page_size := cols * rows
	var last_page := maxi(0, ceili(float(run.item_order.size()) / page_size) - 1)
	aux_page = clampi(aux_page, 0, last_page)
	if last_page > 0:
		var page_pos := Vector2(eq_r.end.x - 148, p_top - 8)
		th.quiet_btn(ui, hits, "aux_page:%d" % (aux_page - 1), Rect2(page_pos, Vector2(66, 24)), "上一页", false, aux_page > 0, false, 11)
		th.quiet_btn(ui, hits, "aux_page:%d" % (aux_page + 1), Rect2(page_pos + Vector2(72, 0), Vector2(66, 24)), "下一页", false, aux_page < last_page, false, 11)
	var first := aux_page * page_size
	for i in range(first, mini(first + page_size, run.item_order.size())):
		var iid: String = run.item_order[i]
		var it: Dictionary = run.defs.items_by_id.get(iid, {})
		var cell := i - first
		var tile := Rect2(eq_r.position.x + 14.0 + (cell % cols) * 52.0, iy + floori(cell / float(cols)) * 52.0, 48, 48)
		var it_sel: bool = (str(iid) == sel_item)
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

	# Selected Aux Item Description Bar at bottom
	th.panel(ui, det_r, "bg_sidebar", "border_warm", 1.1)
	if sel_item != "" and run.defs.items_by_id.has(sel_item):
		var sit: Dictionary = run.defs.items_by_id[sel_item]
		paint.draw_file(ui, str(sit.get("icon", "")), det_r.position + Vector2(24, 22), Vector2(32, 32))
		var sp_name: String = run.path_name(str(sit.get("path", "")))
		var reserve: bool = run.is_utility_gu(sel_item)
		var title := "%s [%s] ×%d" % [str(sit.get("name", "")), sp_name if sp_name.ends_with("道") else (sp_name + "道"), int(run.items.get(sel_item, 0))]
		if reserve:
			var can_equip: bool = run.weapons.size() < run.MAX_WEAPONS
			th.quiet_btn(ui, hits, "reserve_equip", Rect2(det_r.end.x - 126, det_r.position.y + 7, 116, 30),
				"装入蛊槽" if can_equip else "蛊槽已满", false, can_equip, false, 12)
		th.txt(ui, "bold", det_r.position + Vector2(46, 17), title, 12, th.c("ink_title"))
		th.draw_wrapped(ui, "body", det_r.position + Vector2(46, 33), det_r.size.x - (184 if reserve else 56), str(sit.get("description", "")), 11, th.c("ink_muted"), 14.0, 1)
	else:
		th.txt_center(ui, "body", det_r, "暂无辅助蛊", 12, th.c("ink_muted"))

	var stats_panel := Rect2(r.end.x - 306, r.position.y, 306, r.size.y)
	ui.draw_rect(stats_panel, th.c("bg_card"))
	var sx := stats_panel.position.x + 16
	var sy := stats_panel.position.y
	th.txt(ui, "ui_bold", Vector2(sx, sy + 26), "蛊师属性", 17, th.c("ink_title"))
	th.quiet_btn(ui, hits, "shop_stats", Rect2(stats_panel.end.x - 104, sy + 9, 90, 27),
		"收起" if shop_stats_open else "全部属性", shop_stats_open, true, false, 11)
	var shown: Array = run.STAT_ORDER if shop_stats_open else [
		"stat_max_hp", "stat_percent_damage", "stat_attack_speed", "stat_armor", "stat_speed", "stat_luck"
	]
	sy += 43.0
	for key in shown:
		var val := int(st.get(key, 0))
		var ink: Color = th.c("cinnabar") if val < 0 else (th.c("accent") if val > 0 else th.c("ink_muted"))
		th.txt(ui, "ui", Vector2(sx, sy + 14), str(run.STAT_NAMES[key]), 14, th.c("ink_primary"))
		th.txt_center(ui, "ui_bold", Rect2(stats_panel.end.x - 72, sy, 58, 18), run.format_stat_value(key, val, true), 15, ink)
		sy += 21.0
	sy += 12.0
	ui.draw_rect(Rect2(sx, sy, stats_panel.size.x - 32, 1.0), th.c("border_warm"))
	th.txt(ui, "bold", Vector2(sx, sy + 26), "炼蛊精材", 13, th.c("ink_title"))
	_draw_material_stock(ui, paint, th, run.refinement, Rect2(sx, sy + 34, stats_panel.size.x - 32, 24))
	th.txt(ui, "body", Vector2(sx, sy + 74), "道痕精材 %d  ·  蛊胚 %d" % [REFINE.total_dao_materials(run.refinement), (run.refinement.get("embryos", []) as Array).size()], 11, th.c("ink_muted"))
	sy += 96.0
	ui.draw_rect(Rect2(sx, sy, stats_panel.size.x - 32, 1.0), th.c("border_warm"))
	th.txt(ui, "body", Vector2(sx, sy + 24), run.essence_stage_label(), 13, th.c("ink_primary"))
	th.txt(ui, "body", Vector2(sx, sy + 46), "等级 %d   ·   真元 %.0f / %.0f" % [run.level, float(run.cult.get("zhenyuan", 0.0)), float(run.cult.get("zuida_zhenyuan", 440.0))], 12, th.c("ink_muted"))
	th.txt(ui, "body", Vector2(sx, sy + 68), "本命蛊  %s" % str(run.natal_gu_profile()["name"]), 12, th.c("ink_muted"))


func _draw_aperture_tab(ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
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
	var content_y := ar.position.y + (52.0 if mcs else 73.0)
	var footer_y := ar.end.y - (66.0 if mcs else 86.0)
	var x := ar.position.x + (14.0 if mcs else 24.0)
	var right_edge := ar.end.x - (14.0 if mcs else 24.0)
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
	th.txt(ui, "body", Vector2(x + 108, ar.position.y + (30 if mcs else 38)), run.essence_stage_label(), 14 if mcs else 15, th.c("ink_primary"))
	_aperture_value(ui, th, Rect2(right_edge - 175, ar.position.y + (6 if mcs else 15), 174, 34), "持有元石", "%d" % run.gold)
	var shop_y := ar.position.y + (9.0 if mcs else 18.0)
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


func _aperture_value(ui: CanvasItem, th, r: Rect2, label: String, value: String, highlighted := false) -> void:
	var y := r.position.y + r.size.y * 0.5 + 4
	th.txt(ui, "body", Vector2(r.position.x + 2, y), label, 12, th.c("ink_muted"))
	var font: Font = th.font("bold")
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	th.txt(ui, "bold", Vector2(r.end.x - width - 2, y), value, 13,
		th.c("accent") if highlighted else th.c("ink_primary"))


func _draw_soul_tab(ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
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

	var x := sr.position.x + (14.0 if mcs else 24.0)
	var right_edge := sr.end.x - (14.0 if mcs else 24.0)
	var content_y := sr.position.y + (50.0 if mcs else 66.0)
	th.txt(ui, "brush", Vector2(x + 2, sr.position.y + (30 if mcs else 40)), "魂  魄", 26 if mcs else 28, th.c("ink_title"))
	th.txt(ui, "body", Vector2(x + 106, sr.position.y + (29 if mcs else 38)), "%s · 七阶魂魄观想台" % str(stier["name"]), 13 if mcs else 14, th.c("ink_primary"))
	_aperture_value(ui, th, Rect2(right_edge - 210, sr.position.y + (6 if mcs else 14), 210, 34), "本波可魂修", "%d / %d 次" % [maxi(0, ops_left), SOUL.MAX_SHOP_OPS_V2], ops_left > 0)
	ui.draw_line(Vector2(x, content_y - 8), Vector2(right_edge, content_y - 8), brass, 1.0)

	var split_x := sr.position.x + sr.size.x * 0.44
	ui.draw_line(Vector2(split_x, content_y), Vector2(split_x, sr.end.y - 12), th.c("border_warm"), 1.0)
	ui.draw_rect(Rect2(split_x - 1.5, content_y - 1.5, 3, 3), brass)
	ui.draw_rect(Rect2(split_x - 1.5, sr.end.y - 13.5, 3, 3), brass)

	var left := Rect2(x, content_y, split_x - x - 16.0, sr.end.y - content_y - 10.0)
	var right := Rect2(split_x + 16.0, content_y, right_edge - split_x - 16.0, left.size.y)

	# Luminous Soul Medallion with Astrolabe Disc in Mi Chang Sheng mode!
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

	# 7-Tier Soul Ladder below portrait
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
		th.txt(ui, "body", tr_r.position + Vector2(tr_r.size.x - 154, tr_r.size.y * 0.68), "生命+%d · 伤+%d%% · 兽%d" % [int(tinfo["max_hp"]), int(tinfo["pct"]), int(tinfo["summon_cap"])], 10, th.c("accent") if is_cur else th.c("ink_muted"))

	var rx := right.position.x + 4.0
	var ry := right.position.y + 18.0
	var rw := right.size.x - 8.0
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

	# Bottom-right Soul Bonuses & Rules Summary Card
	var sr_y := ry + 228.0
	var sr_h := right.end.y - sr_y - 4.0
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


func _sync_dao_group_for_path(run: Object, path_id: String) -> void:
	var groups: Dictionary = run.defs.paths.get("groups", {})
	var gorder := ["combat_weapons", "supreme_laws", "nature_mystic", "craft_command"]
	for gi in range(gorder.size()):
		var members: Array = groups.get(gorder[gi], [])
		if members.has(path_id):
			dao_group_idx = gi
			return


func _best_focus_node(run: Object, path_id: String) -> String:
	for nid in DAO_TALENT.NODE_ORDER:
		if bool(DAO_TALENT.can_upgrade(run.marks, run.dao_talents, path_id, nid)["ok"]):
			return nid
	return "root"


func _draw_dao_tab(ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	var groups: Dictionary = run.defs.paths.get("groups", {})
	var gnames: Dictionary = run.defs.paths.get("group_names", {})
	var gorder := ["combat_weapons", "supreme_laws", "nature_mystic", "craft_command"]
	dao_group_idx = clampi(dao_group_idx, 0, gorder.size() - 1)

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

	# 4 Family Filter Buttons
	var gw := (left.size.x - 52.0) / 4.0
	for gi in range(gorder.size()):
		var gid: String = gorder[gi]
		th.btn(ui, hits, "dao_grp:%d" % gi, Rect2(left.position.x + 20.0 + float(gi) * (gw + 4.0), left.position.y + 18.0, gw, 34), str(gnames.get(gid, gid)), gi == dao_group_idx, true, gi == dao_group_idx, 13)

	var members: Array = groups.get(gorder[dao_group_idx], [])
	var gx := left.position.x + 18.0
	var gy := left.position.y + 58.0
	var cw := (left.size.x - 50.0) / 3.0
	var ch := 64.0
	var main_p := str(run.cult.get("main_path", ""))
	var locked := bool(run.cult.get("main_path_locked", false))
	for i in range(members.size()):
		var p: String = str(members[i])
		var col := i % 3
		var row := int(i / 3)
		var cr := Rect2(gx + float(col) * (cw + 7.0), gy + float(row) * (ch + 7.0), cw, ch)
		var is_sel := (p == sel_path)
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
		th.txt(ui, "body", cr.position + Vector2(18, 42), "道痕 %d · 心印 %d" % [mk_v, ins_v], 11, th.c("accent") if (t_avail > 0 or ins_v >= 25) else th.c("ink_muted"))
		hits.append({"id": "dao_sel:%s" % p, "rect": cr, "enabled": true})

	# Bottom-Left: Active / Unspent Talent Paths Quick-Jump Strip
	var rows_used := int(ceil(float(members.size()) / 3.0))
	var act_y := gy + float(rows_used) * (ch + 7.0) + 12.0
	var act_h := left.end.y - act_y - 18.0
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
			var px := act_r.position.x + 12.0
			var py := act_r.position.y + 32.0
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
				var is_a_sel := (ap == sel_path)
				th.panel(ui, pr, "bg_card_alt" if is_a_sel else "bg_card", "accent" if (is_a_sel or av_p > 0) else "border_gold", 1.8 if is_a_sel else 1.1)
				ui.draw_rect(Rect2(pr.position.x, pr.position.y, 4.0, pr.size.y), acol, true)
				var tag_s := "%s +%d点" % [run.path_name(ap), av_p] if av_p > 0 else "%s %d阶" % [run.path_name(ap), sp_p]
				th.txt_center(ui, "bold", Rect2(pr.position.x + 4, pr.position.y, pr.size.x - 4, pr.size.y), tag_s, 11, th.c("cinnabar") if (mcs and av_p > 0) else th.c("ink_primary"))
				hits.append({"id": "dao_sel:%s" % ap, "rect": pr, "enabled": true})
				px += pw + 8.0

	# Right Page Header + Mode Switch (天赋星图 | 心印质变)
	var sp_col: Color = run.path_color(sel_path)
	var accent_pcol: Color = th.readable_accent(sp_col)
	ui.draw_rect(Rect2(right.position.x + 34, right.position.y + 8, right.size.x - 68, 3.5), sp_col, true)
	var rx := right.position.x + 18.0
	var rw := right.size.x - 36.0
	var ry := right.position.y + 34.0
	var ins_s := int(run.insight.get(sel_path, 0))
	var mk_s := int(run.marks.get(sel_path, 0))
	var d_mult: Dictionary = run.dao_multiplier_for(sel_path)
	var prof := CULT_V2.get_proficiency_info(run.cult, sel_path)
	var pts_earned := DAO_TALENT.earned_points_for_marks(mk_s)
	var pts_spent := DAO_TALENT.spent_points(run.dao_talents, sel_path)
	var pts_avail := maxi(0, pts_earned - pts_spent)
	var next_mk := DAO_TALENT.next_point_marks(mk_s)

	th.txt(ui, "brush", Vector2(rx, ry), "%s · %d 道痕" % [run.path_name(sel_path), mk_s], 21, th.c("ink_title"))
	# Segmented view switch on top-right
	var sw_w := 80.0
	var sw_y := right.position.y + 14.0
	if mcs:
		th.tab_btn(ui, hits, "dao_view:tree", Rect2(right.end.x - 18.0 - sw_w * 2.0 - 4.0, sw_y, sw_w, 28), "天赋星图", dao_view_mode == "tree", true, 11)
		th.tab_btn(ui, hits, "dao_view:milestones", Rect2(right.end.x - 18.0 - sw_w, sw_y, sw_w, 28), "心印质变", dao_view_mode == "milestones", true, 11)
	else:
		th.btn(ui, hits, "dao_view:tree", Rect2(right.end.x - 18.0 - sw_w * 2.0 - 4.0, sw_y, sw_w, 28), "天赋星图", dao_view_mode == "tree", true, dao_view_mode == "tree", 11)
		th.btn(ui, hits, "dao_view:milestones", Rect2(right.end.x - 18.0 - sw_w, sw_y, sw_w, 28), "心印质变", dao_view_mode == "milestones", true, dao_view_mode == "milestones", 11)

	ry += 18.0
	var next_str := "下点需 %d 痕" % next_mk if next_mk > 0 else "已满阶"
	th.txt(ui, "bold", Vector2(rx, ry), "威能 ×%.2f (冲突-%.0f%%) · 悟道点 余%d/共%d (%s)" % [float(d_mult["multiplier"]), float(d_mult["conflict_penalty"]) * 100.0, pts_avail, pts_earned, next_str], 11, th.c("cinnabar") if (mcs and pts_avail > 0) else th.c("accent"))
	ry += 10.0

	if dao_view_mode == "milestones":
		_draw_dao_milestones_view(ui, paint, th, run, hits, right, rx, rw, ry, ins_s, sp_col, prof, main_p, locked)
	else:
		_draw_dao_talent_tree_view(ui, th, run, hits, right, rx, rw, ry, ins_s, mk_s, pts_earned, pts_spent, pts_avail, sp_col, accent_pcol, main_p, locked, mcs)


func _draw_dao_talent_tree_view(ui: CanvasItem, th, run: Object, hits: Array, right: Rect2, rx: float, rw: float, ry: float, ins_s: int, mk_s: int, pts_earned: int, pts_spent: int, pts_avail: int, sp_col: Color, accent_pcol: Color, main_p: String, locked: bool, mcs: bool) -> void:
	var tree := DAO_TALENT.get_tree(sel_path, run.defs.paths)
	if not tree.has(sel_talent_node):
		sel_talent_node = "root"

	# Reserve bottom 36px for utility row + 114px for selected node detail card
	var footer_h := 34.0
	var detail_h := 112.0
	var footer_y := right.end.y - footer_h - 14.0
	var detail_y := footer_y - detail_h - 8.0
	var tree_r := Rect2(rx, ry, rw, maxf(195.0, detail_y - ry - 8.0))

	# 1. Constellation / Star-Map Canvas
	th.panel(ui, tree_r, "bg_sidebar", "border_gold", 1.2)
	th.corner_ticks(ui, tree_r, th.c("border_gold"), 7.0)
	var astro_sz := minf(tree_r.size.x, tree_r.size.y) * 0.84
	th.draw_astrolabe(ui, tree_r.get_center() + Vector2(0, 6.0), astro_sz, Color(1, 1, 1, 0.16 if mcs else 0.11))

	# Compute node screen positions
	var npos := {}
	for nid in DAO_TALENT.NODE_ORDER:
		var nd: Dictionary = tree[nid]
		var rel: Vector2 = nd["pos"]
		npos[nid] = Vector2(
			tree_r.position.x + tree_r.size.x * rel.x,
			tree_r.position.y + tree_r.size.y * rel.y
		)

	# Subtle tier watermarks on left margin + capstone exclusivity bracket
	var tier_marks := [["道果", 0.14], ["二重", 0.39], ["一重", 0.63], ["道源", 0.87]]
	for tm in tier_marks:
		th.txt(ui, "body", Vector2(tree_r.position.x + 8.0, tree_r.position.y + tree_r.size.y * float(tm[1]) + 4.0), str(tm[0]), 9, Color(th.c("ink_muted"), 0.78))
	var cap_mid: Vector2 = (npos["cap_a"] + npos["cap_b"]) * 0.5
	th.txt_center(ui, "bold", Rect2(cap_mid.x - 28, cap_mid.y - 9, 56, 18), "二选一", 9, th.c("cinnabar") if mcs else th.c("border_gold"))

	# Draw Meridian Connection Lines (edges)
	for edge in DAO_TALENT.EDGES:
		var a_id: String = str(edge[0])
		var b_id: String = str(edge[1])
		var pa: Vector2 = npos[a_id]
		var pb: Vector2 = npos[b_id]
		var rk_a := DAO_TALENT.node_rank(run.dao_talents, sel_path, a_id)
		var rk_b := DAO_TALENT.node_rank(run.dao_talents, sel_path, b_id)
		var chk_b := DAO_TALENT.can_upgrade(run.marks, run.dao_talents, sel_path, b_id)
		if rk_a > 0 and rk_b > 0:
			ui.draw_line(pa, pb, Color(sp_col, 0.30), 6.0, true)
			ui.draw_line(pa, pb, accent_pcol, 2.3, true)
			var mid := (pa + pb) * 0.5
			ui.draw_circle(mid, 2.8, sp_col)
		elif rk_a > 0 and bool(chk_b["ok"]):
			ui.draw_line(pa, pb, Color(th.c("border_gold"), 0.72), 2.0, true)
		else:
			ui.draw_line(pa, pb, Color(th.c("border_warm"), 0.42), 1.4, true)

	# Draw 9 Interactive Talent Nodes
	var compact := tree_r.size.y < 245.0
	var std_sz := 38.0 if compact else 44.0
	var cap_sz := 44.0 if compact else 50.0
	for nid in DAO_TALENT.NODE_ORDER:
		var nd: Dictionary = tree[nid]
		var ctr: Vector2 = npos[nid]
		var is_cap := int(nd["tier"]) == 3
		var sz := cap_sz if is_cap else std_sz
		var nr := Rect2(ctr - Vector2.ONE * (sz * 0.5), Vector2.ONE * sz)
		var rk := DAO_TALENT.node_rank(run.dao_talents, sel_path, nid)
		var max_r := int(nd["max_rank"])
		var chk := DAO_TALENT.can_upgrade(run.marks, run.dao_talents, sel_path, nid)
		var state := str(chk["state"])
		var is_sel := (nid == sel_talent_node)
		var hovered := "pointer" in ui and nr.has_point(ui.pointer)

		# Aura glow for unlocked / upgradeable / selected
		if rk > 0:
			ui.draw_circle(ctr, sz * 0.55, Color(sp_col, 0.24 if rk >= max_r else 0.16))
		elif state == "available":
			ui.draw_circle(ctr, sz * 0.56, Color(th.c("border_gold"), 0.26 if hovered else 0.18))

		# Node frame (Approved Mi Chang Sheng cinnabar_seal for capstones, jade_slot for regular nodes)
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

		# Selected crisp gold reticle
		if is_sel:
			var sel_r := nr.grow(3.5)
			ui.draw_rect(sel_r, th.c("cinnabar") if mcs else th.c("accent"), false, 2.0)
			th.corner_ticks(ui, sel_r.grow(1.5), th.c("border_gold"), 5.5)

		# Short seal title centered inside node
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

		# Rank badge at bottom edge of node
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

	# 2. Selected Node Detail Scroll Card
	var det_r := Rect2(rx, detail_y, rw, detail_h)
	var sel_nd: Dictionary = tree[sel_talent_node]
	var sel_chk := DAO_TALENT.can_upgrade(run.marks, run.dao_talents, sel_path, sel_talent_node)
	var sel_rk := int(sel_chk["rank"])
	var sel_max := int(sel_chk["max_rank"])
	var sel_ok := bool(sel_chk["ok"])
	th.panel(ui, det_r, "bg_card_alt" if (sel_rk > 0 or sel_ok) else "bg_sidebar", "accent" if sel_ok else "border_gold", 1.4)
	ui.draw_rect(Rect2(det_r.position.x + 1, det_r.position.y + 1, 4.5, det_r.size.y - 2), sp_col, true)

	th.txt(ui, "bold", det_r.position + Vector2(14, 21), "%s  (%d / %d)" % [str(sel_nd["name"]), sel_rk, sel_max], 14, th.c("ink_title"))
	th.pill(ui, Rect2(det_r.end.x - 122, det_r.position.y + 6, 112, 18), str(sel_nd["tier_label"]), th.c("cinnabar") if int(sel_nd["tier"]) == 3 else sp_col, 9)
	th.draw_wrapped(ui, "body", det_r.position + Vector2(14, 38), det_r.size.x - 24, str(sel_nd["desc"]), 11, th.c("ink_primary"), 15.0, 2)

	var act_y := det_r.end.y - 35.0
	var reset_w := 88.0
	var up_w := 162.0 if (mcs and sel_ok) else (det_r.size.x - reset_w - 30.0)
	var up_lbl := "参悟点亮 (余%d点)" % pts_avail if sel_ok else str(sel_chk["reason"])
	if mcs and sel_ok:
		th.txt(ui, "body", Vector2(det_r.position.x + 14, act_y + 18), "纯道痕悟道 · 再次点击节点亦可点亮", 10, th.c("ink_muted"))
		th.seal_btn(ui, hits, "dao_node_up", Rect2(det_r.end.x - reset_w - up_w - 18, act_y - 2, up_w, 31), up_lbl, true, 12)
	else:
		th.btn(ui, hits, "dao_node_up", Rect2(det_r.position.x + 12, act_y, up_w, 28), up_lbl, sel_ok, sel_ok, sel_ok, 11)
	th.btn(ui, hits, "dao_tree_reset", Rect2(det_r.end.x - reset_w - 10, act_y, reset_w, 28), "免费洗点" if pts_spent > 0 else "未加点", false, pts_spent > 0, false, 11)

	# 3. Compact Bottom Utility Row (Lock / Engrave / Undo / Converge)
	var ubw := (rw - 18.0) / 4.0
	var is_locked_here := (main_p == sel_path and locked)
	th.btn(ui, hits, "dao_lock_main", Rect2(rx, footer_y, ubw, footer_h), "已锁主修" if is_locked_here else "锁为主修", is_locked_here, true, is_locked_here, 11)
	th.btn(ui, hits, "dao_engrave", Rect2(rx + (ubw + 6.0), footer_y, ubw, footer_h), "刻痕+50(%d)" % run.engrave_available, false, run.engrave_available > 0 and ins_s >= 25, false, 11)
	th.btn(ui, hits, "dao_undo_engrave", Rect2(rx + (ubw + 6.0) * 2.0, footer_y, ubw, footer_h), "撤回铭刻", false, not run.engrave_last_undo.is_empty(), false, 11)
	if converge_src == "" or converge_src == sel_path:
		for p in run.all_path_ids():
			if str(p) != sel_path and int(run.insight.get(str(p), 0)) > 0:
				converge_src = str(p)
				break
	th.btn(ui, hits, "dao_converge", Rect2(rx + (ubw + 6.0) * 3.0, footer_y, ubw, footer_h), "异道归流", false, converge_src != "" and converge_src != sel_path and not bool(run.refinement.get("dao_converge_wave", false)), false, 11)


func _draw_dao_milestones_view(ui: CanvasItem, paint, th, run: Object, hits: Array, right: Rect2, rx: float, rw: float, ry: float, ins_s: int, sp_col: Color, prof: Dictionary, main_p: String, locked: bool) -> void:
	th.txt(ui, "body", Vector2(rx, ry + 8), "熟练度：%s (%.0f/%.0f) · 心印满 25/50/75/100 自动激活以下质变" % [str(prof["name"]), float(prof["value"]), float(prof["cap"])], 11, th.c("ink_primary"))
	ry += 16.0
	var material_x := rx
	if paint.draw_material(ui, sel_path, Vector2(rx + 14, ry + 7), 28.0):
		material_x += 34.0
	th.txt(ui, "body", Vector2(material_x, ry + 12), "%s精材 ×%d" % [run.path_name(sel_path), REFINE.dao_material_count(run.refinement, sel_path)], 12, th.c("ink_primary"))
	ry += 24.0

	# Insight Progress Bar with 25/50/75/100 Ticks
	var bar_r := Rect2(rx, ry, rw, 18)
	th.bar(ui, bar_r, float(ins_s) / 100.0, sp_col, "心印进度 %d / 100" % ins_s, 10)
	for tk in [25, 50, 75]:
		var tx := bar_r.position.x + bar_r.size.x * (float(tk) / 100.0)
		ui.draw_line(Vector2(tx, bar_r.position.y), Vector2(tx, bar_r.end.y), Color(1, 1, 1, 0.72), 1.4)
	ry += 26.0

	var milestones: Dictionary = run.defs.paths.get("milestones", {}).get(sel_path, {})
	for thres in [25, 50, 75, 100]:
		var unlocked: bool = ins_s >= thres
		var m_r := Rect2(rx, ry, rw, 48)
		th.panel(ui, m_r, "bg_card_alt" if unlocked else "bg_sidebar", "accent" if unlocked else "border_warm", 1.5 if unlocked else 1.0)
		ui.draw_rect(Rect2(m_r.position.x, m_r.position.y, 4.0, m_r.size.y), sp_col if unlocked else th.c("border_warm"), true)
		th.txt(ui, "bold", m_r.position + Vector2(12, 18), "心印 %d 质变" % thres, 12, th.c("accent") if unlocked else th.c("ink_muted"))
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
	var is_locked_here := (main_p == sel_path and locked)
	th.btn(ui, hits, "dao_lock_main", Rect2(rx, ry, bw, 36), "已锁主修(点解除)" if is_locked_here else "设为并锁定主修", is_locked_here, true, true, 12)
	th.btn(ui, hits, "dao_engrave", Rect2(rx + bw + 10, ry, bw, 36), "定向刻痕+50(余%d次)" % run.engrave_available, false, run.engrave_available > 0 and ins_s >= 25, false, 12)
	ry += 42.0
	th.btn(ui, hits, "dao_undo_engrave", Rect2(rx, ry, bw, 34), "撤回本波铭刻", false, not run.engrave_last_undo.is_empty(), false, 12)
	if converge_src == "" or converge_src == sel_path:
		for p in run.all_path_ids():
			if str(p) != sel_path and int(run.insight.get(str(p), 0)) > 0:
				converge_src = str(p)
				break
	th.btn(ui, hits, "dao_converge", Rect2(rx + bw + 10, ry, bw, 34), "异道归流(%s->%s)" % [run.path_name(converge_src), run.path_name(sel_path)], false, converge_src != "" and converge_src != sel_path and not bool(run.refinement.get("dao_converge_wave", false)), false, 11)


func _draw_refine_tab(ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	var mcs: bool = th.is_mcs()
	var left: Rect2
	var right: Rect2
	if mcs:
		var book: Dictionary = th.draw_book_folio(ui, Rect2(r.position.x - 16, r.position.y - 12, r.size.x + 32, r.size.y + 24))
		left = book["left"]
		right = book["right"]
	else:
		left = Rect2(r.position.x, r.position.y, r.size.x * 0.61, r.size.y)
		right = Rect2(left.position.x + left.size.x + 12, r.position.y, r.size.x - left.size.x - 12, r.size.y)
		th.panel(ui, left, "bg_card", "border_gold", 1.2)
		th.frame(ui, left)
		th.panel(ui, right, "bg_card", "border_gold", 1.2)
		th.frame(ui, right)

	# 5 Category Tabs inside Left
	var cat_ids := ["weapon_upgrade", "relic", "aptitude", "canon_fusion", "liquor"]
	var cat_labels := ["武器升转", "舍利推阶", "洗髓提资", "合炼与转炼", "酒虫合炼"]
	var cw := (left.size.x - 52.0) / 5.0
	for ci in range(5):
		th.btn(ui, hits, "ref_cat:%d" % ci, Rect2(left.position.x + 20.0 + float(ci) * (cw + 3.0), left.position.y + 18.0, cw, 34), cat_labels[ci], ci == ref_cat, true, ci == ref_cat, 13)

	# Furnace Options Strip
	var fy := left.position.y + 60.0
	var opt_w := (left.size.x - 52.0) / 3.0
	th.btn(ui, hits, "ref_toggle_style", Rect2(left.position.x + 20, fy, opt_w, 30), "毛民天地流" if ref_style == "hairy" else "人族流(+8石)", ref_style == "hairy", true, false, 11)
	th.btn(ui, hits, "ref_toggle_dao", Rect2(left.position.x + 26 + opt_w, fy, opt_w, 30), "精材助炼：" + ("开" if use_dao_mat else "关"), use_dao_mat, REFINE.total_dao_materials(run.refinement) > 0, false, 11)
	th.btn(ui, hits, "ref_toggle_sub", Rect2(left.position.x + 32 + opt_w * 2.0, fy, opt_w, 30), "顶替凡材：" + ("开" if use_sub_mat else "关"), use_sub_mat, REFINE.total_dao_materials(run.refinement) > 0, false, 11)

	# Selected Upgrade Target Weapon Preview Strip
	var tgt_r := Rect2(left.position.x + 20, fy + 38, left.size.x - 40, 38)
	th.panel(ui, tgt_r, "bg_sidebar", "border_warm", 1.1)
	if sel_weapon >= 0 and sel_weapon < run.weapons.size():
		var tw: Dictionary = run.weapons[sel_weapon]
		var twd: Dictionary = run.defs.weapons_by_id.get(str(tw["id"]), {})
		var tq: String = str(tw.get("quality", "normal"))
		var tq_col: Color = Color.html(str(REFINE.QUALITY_COLORS.get(tq, "#b59049")))
		var t_natal: bool = run.is_weapon_natal(sel_weapon)
		paint.draw_file(ui, str(twd.get("icon", "")), tgt_r.position + Vector2(20, 19), Vector2(26, 26))
		th.txt(ui, "bold", tgt_r.position + Vector2(40, 23), "目标槽 %d：%s · %d转 · [%s]%s" % [
			sel_weapon + 1, str(twd.get("name", "")).split("（")[0], run.get_weapon_gu_rank(tw),
			str(REFINE.QUALITY_LABELS.get(tq, "凡品")), " [本命]" if t_natal else ""],
			12, tq_col.darkened(0.34 if th.is_light() else 0.0) if tq != "normal" else th.c("ink_title"))
	else:
		th.txt(ui, "body", tgt_r.position + Vector2(12, 23), "当前未选中升转武器槽（可在商铺补给页点选武器）", 11, th.c("ink_muted"))
	th.txt(ui, "body", Vector2(tgt_r.end.x - 166, tgt_r.position.y + 23), "全槽完美 → 极品 / 异变", 10, th.c("accent"))

	# Recipe List
	var recs: Array = run.ext.recipes_full.get(cat_ids[ref_cat], [])
	var ry := tgt_r.end.y + 10.0
	for rec in recs:
		if ry + 70.0 > left.end.y - 16.0:
			break
		var cr := Rect2(left.position.x + 20, ry, left.size.x - 40, 70)
		var chk: Dictionary = run.preview_recipe_check(rec, {"style": ref_style, "weapon_slot": sel_weapon, "use_dao_material": use_dao_mat, "use_substitute": use_sub_mat})
		th.panel(ui, cr, "bg_card_alt" if bool(chk["ok"]) else "bg_sidebar", "accent" if bool(chk["ok"]) else "border_warm", 1.5 if bool(chk["ok"]) else 1.0)
		var pity := REFINE.is_guaranteed_pity(run.refinement, str(rec["id"]))
		th.txt(ui, "bold", cr.position + Vector2(12, 22), "%s · %d元石%s" % [str(rec["name"]), int(chk.get("gold", rec["gold"])), " [双败必成!]" if pity else ""], 14, th.c("ink_title"))
		th.draw_wrapped(ui, "body", cr.position + Vector2(12, 40), cr.size.x - 165, str(rec.get("desc", "")), 11, th.c("ink_primary"), 15.0, 2)
		var b_lbl := "入炉炼制" if bool(chk["ok"]) else str(chk.get("reason", "不可"))
		th.btn(ui, hits, "craft_orbit:%s" % str(rec["id"]), Rect2(cr.position.x + cr.size.x - 142, cr.position.y + 16, 130, 38), b_lbl, bool(chk["ok"]), bool(chk["ok"]), bool(chk["ok"]), 12)
		ry += 76.0

	# Reverse Refinements when on Canon Fusion
	if ref_cat == 3 and ry < left.position.y + left.size.y - 70.0:
		for rev in run.ext.recipes_full.get("reverse", []):
			if ry + 54.0 > left.end.y - 8.0:
				break
			var rr := Rect2(left.position.x + 20, ry, left.size.x - 40, 52)
			th.panel(ui, rr, "bg_sidebar", "border_warm", 1.0)
			th.txt(ui, "bold", rr.position + Vector2(12, 19), str(rev["name"]), 13, th.c("ink_title"))
			th.txt(ui, "body", rr.position + Vector2(12, 37), str(rev["desc"]), 11, th.c("ink_muted"))
			th.btn(ui, hits, "reverse:%s" % str(rev["id"]), Rect2(rr.position.x + rr.size.x - 118, rr.position.y + 10, 106, 32), "转炼", false, run.fusion_material_count(str(rev["input_id"])) > 0, false, 12)
			ry += 58.0

	# Bottom-left Furnace Lore & Quality Reference Strip (fills empty space cleanly!)
	var tip_h := left.end.y - ry - 20.0
	if tip_h >= 78.0:
		var tip_r := Rect2(left.position.x + 20, ry + 6.0, left.size.x - 40, minf(tip_h - 6.0, 112.0))
		th.panel(ui, tip_r, "bg_sidebar", "border_gold", 1.1)
		th.txt(ui, "bold", tip_r.position + Vector2(14, 21), "炉法流派与成色要诀", 13, th.c("ink_title"))
		var guide_s := "· 人族隔绝流（+8元石）：稳妥护蛊，炸炉不毁主蛊（最多轻伤 1 波可用凡材温养恢复）。\n· 毛民天地流（免加费）：更高几率出灵品/极品/异变成色，但非本命主蛊炸炉有 25% 销毁风险。\n· 精准火候：全槽完美落入绿区 → 【极品 / 异变】；同一配方连败两次触发「双败必成」保底。"
		th.draw_wrapped(ui, "body", tip_r.position + Vector2(14, 40), tip_r.size.x - 28, guide_s, 11, th.c("ink_primary"), 17.0, 4)

	# Right Column: 4 Crisp Bordered Mini-Cards (zero overlap)
	var rx := right.position.x + 20.0
	var rw_full := right.size.x - 40.0
	var r_y := right.position.y + 20.0

	# Card 1: Proficiency & Materials
	var mc1 := Rect2(rx, r_y, rw_full, 82.0)
	th.panel(ui, mc1, "bg_sidebar", "border_gold", 1.2)
	var ref_prof := float(run.refinement.get("proficiency", 0.0))
	th.txt(ui, "bold", mc1.position + Vector2(12, 22), "炼道造诣：%d 级" % int(ref_prof), 15, th.c("ink_title"))
	th.bar(ui, Rect2(mc1.position.x + 12, mc1.position.y + 30, mc1.size.x - 24, 16), fmod(ref_prof, 1.0) if ref_prof < 10.0 else 1.0, th.c("accent"), "每炼一次提升火候与成率", 10)
	_draw_material_stock(ui, paint, th, run.refinement, Rect2(mc1.position + Vector2(12, 51), Vector2(mc1.size.x - 24, 26)), true)
	r_y = mc1.end.y + 10.0

	# Card 2: Western Desert Caravan
	var mc2 := Rect2(rx, r_y, rw_full, 78.0)
	th.panel(ui, mc2, "bg_sidebar", "border_warm", 1.2)
	th.txt(ui, "bold", mc2.position + Vector2(12, 22), "西域商队购材（本波已购 %d / 2）" % int(run.refinement.get("caravan_buys_wave", 0)), 13, th.c("ink_title"))
	var caravan: Dictionary = run.ext.recipes_full.get("caravan", {})
	var c_bw := (mc2.size.x - 36.0) / 3.0
	var ci := 0
	for mk in ["mortal", "spirit", "rare"]:
		var off: Dictionary = caravan.get(mk, {})
		var av: bool = run.wave >= int(off.get("min_wave", 1)) and int(run.refinement.get("caravan_buys_wave", 0)) < 2 and run.gold >= int(off.get("gold", 99))
		th.btn(ui, hits, "caravan:%s" % mk, Rect2(mc2.position.x + 12.0 + float(ci) * (c_bw + 6.0), mc2.position.y + 32.0, c_bw, 34.0), "%s (%d元石)" % [str(off.get("name", mk)), int(off.get("gold", 10))], false, av, false, 11)
		ci += 1
	r_y = mc2.end.y + 10.0

	# Card 3: Saved Embryos
	var embs: Array = run.refinement.get("embryos", [])
	var emb_h := 66.0 if embs.is_empty() else (36.0 + float(mini(4, embs.size())) * 44.0)
	var mc3 := Rect2(rx, r_y, rw_full, emb_h)
	th.panel(ui, mc3, "bg_sidebar", "border_warm", 1.2)
	th.txt(ui, "bold", mc3.position + Vector2(12, 22), "封存蛊胚（%d / 4 · 点击免基础费续炼）" % embs.size(), 13, th.c("ink_title"))
	if embs.is_empty():
		th.txt(ui, "body", mc3.position + Vector2(12, 46), "暂无封存蛊胚（入炉 ≥33% 返回即可保留）", 11, th.c("ink_muted"))
	else:
		var ey := mc3.position.y + 32.0
		for ei in range(mini(4, embs.size())):
			var emb: Dictionary = embs[ei]
			th.btn(ui, hits, "resume_emb:%s" % str(emb["id"]), Rect2(mc3.position.x + 10, ey, mc3.size.x - 20, 38), "续炼：%s (%d槽 · %.0f%%)" % [str(emb["name"]), int(emb["completed_slots"]), float(emb["progress"])], true, true, true, 11)
			ey += 42.0
	r_y = mc3.end.y + 10.0

	# Card 4: Liquor Reagent Stall
	var mc4_h := maxf(76.0, right.end.y - r_y - 18.0)
	var mc4 := Rect2(rx, r_y, rw_full, mc4_h)
	th.panel(ui, mc4, "bg_sidebar", "border_warm", 1.2)
	th.txt(ui, "bold", mc4.position + Vector2(12, 22), "酒虫合炼辅酒货摊（补齐缺失酒材）", 13, th.c("ink_title"))
	var rprices: Dictionary = run.ext.recipes_full.get("reagent_prices", {})
	var ri := 0
	var r_btn_w := (mc4.size.x - 30.0) / 2.0
	for rid in rprices.keys():
		var col := ri % 2
		var row := int(ri / 2)
		var btn_y := mc4.position.y + 34.0 + float(row) * 38.0
		if btn_y + 32.0 > mc4.end.y - 6.0:
			break
		var rname := str((run.defs.items_by_id.get(str(rid), {}) as Dictionary).get("name", str(rid)))
		var owned := int(run.items.get(str(rid), 0))
		th.btn(ui, hits, "reagent_buy:%s" % str(rid), Rect2(mc4.position.x + 12.0 + float(col) * (r_btn_w + 6.0), btn_y, r_btn_w, 32), "%s(%d元石)[%d]" % [rname, int(rprices[rid]), owned], false, run.gold >= int(rprices[rid]), false, 11)
		ri += 1


func _draw_material_stock(ui: CanvasItem, paint, th, refinement: Dictionary, row: Rect2, show_dao := false) -> void:
	var materials: Dictionary = refinement.get("materials", {})
	var keys: Array[String] = REFINE.MATERIAL_KEYS.duplicate()
	if show_dao:
		keys.append("dao")
	var width := row.size.x / float(keys.size())
	for i in range(keys.size()):
		var key := keys[i]
		var x := row.position.x + float(i) * width
		var label := str(REFINE.MATERIAL_NAMES.get(key, "道痕精材"))
		var amount := REFINE.total_dao_materials(refinement) if key == "dao" else int(materials.get(key, 0))
		if paint.draw_material(ui, key, Vector2(x + 12, row.get_center().y), 26.0):
			x += 27.0
		th.txt(ui, "bold", Vector2(x, row.get_center().y + 4.0), "%s %d" % [label, amount], 11, th.c("accent"))


func _draw_km_tab(ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	var mcs: bool = th.is_mcs()
	var km_r := r
	var book_info: Dictionary = {}
	if mcs:
		book_info = th.draw_book_folio(ui, Rect2(r.position.x - 16, r.position.y - 12, r.size.x + 32, r.size.y + 24))
		km_r = book_info["full"]
	else:
		th.panel(ui, r, "bg_card", "border_gold", 1.0)
		th.frame(ui, r)
	var list: Array = run.defs.killer_moves
	var pages := maxi(1, ceili(float(list.size()) / 14.0))
	km_page = clampi(km_page, 0, pages - 1)
	th.txt(ui, "brush", km_r.position + Vector2(12 if mcs else 24, 28 if mcs else 38), "%d 式凡人杀招" % list.size(), 22, th.c("ink_title"))
	if pages > 1:
		var y := km_r.position.y + (4.0 if mcs else 16.0)
		th.btn(ui, hits, "km_page:%d" % (km_page - 1), Rect2(km_r.end.x - 392, y, 54, 30), "上一页", false, km_page > 0, false, 10)
		th.txt_center(ui, "bold", Rect2(km_r.end.x - 336, y, 48, 30), "%d / %d" % [km_page + 1, pages], 12, th.c("ink_primary"))
		th.btn(ui, hits, "km_page:%d" % (km_page + 1), Rect2(km_r.end.x - 284, y, 54, 30), "下一页", false, km_page + 1 < pages, false, 10)
	th.btn(ui, hits, "toggle_auto_km", Rect2(km_r.end.x - 210, km_r.position.y + (4 if mcs else 16), 196, 32), "杀招施放：" + ("自动催动" if run.auto_cast_km else "手动按键[Space/1-4]"), run.auto_cast_km, true, true, 12)
	th.divider(ui, km_r.position.x + 8, km_r.end.x - 8, km_r.position.y + (42 if mcs else 52), false)

	var l_page: Rect2 = book_info.get("left", Rect2(km_r.position.x + 20.0, km_r.position.y, (km_r.size.x - 56.0) * 0.5, km_r.size.y))
	var r_page: Rect2 = book_info.get("right", Rect2(l_page.end.x + 16.0, km_r.position.y, l_page.size.x, km_r.size.y))
	var ch := clampf((km_r.size.y - (52.0 if mcs else 68.0)) / 7.0 - 5.0, 62.0, 78.0)
	var unlocked_ids := {}
	for u in run.killer_moves:
		unlocked_ids[str(u["id"])] = true

	var page_start := km_page * 14
	var owned_wids := {}
	for w in run.weapons:
		owned_wids[str(w["id"])] = true
	for i in range(mini(14, list.size() - page_start)):
		var km: Dictionary = list[page_start + i]
		var col := 0 if (mcs and i < 7) else (1 if mcs else (i % 2))
		var row := (i if i < 7 else (i - 7)) if mcs else int(i / 2)
		var pg := l_page if col == 0 else r_page
		var cr := Rect2(pg.position.x + (4.0 if mcs else 0.0), km_r.position.y + (48.0 if mcs else 60.0) + float(row) * (ch + 5.0), pg.size.x - (8.0 if mcs else 0.0), ch)
		var active := unlocked_ids.has(str(km["id"]))
		var kp_col: Color = run.path_color(str(km.get("path", "")))
		th.panel(ui, cr, "bg_card_alt" if active else "bg_sidebar", "accent" if active else "border_warm", 1.8 if active else 1.0)
		ui.draw_rect(Rect2(cr.position.x + 1, cr.position.y + 1, 4.5, cr.size.y - 2), kp_col, true)
		if active and not mcs:
			th.corner_ticks(ui, cr, th.c("border_gold"), 6.0)
		var ic_sz := minf(52.0, cr.size.y - 12.0)
		var ic_box := Rect2(cr.position.x + 12, cr.position.y + (cr.size.y - ic_sz) * 0.5, ic_sz, ic_sz)
		if mcs:
			th.draw_jade_slot(ui, ic_box)
			paint.draw_file(ui, str(km.get("icon", "")), ic_box.get_center(), Vector2(ic_sz * 0.64, ic_sz * 0.64), Color.WHITE if active else Color(1, 1, 1, 0.55))
		else:
			ui.draw_rect(ic_box, th.c("bg_card"), true)
			ui.draw_rect(ic_box, kp_col if active else th.c("border_warm"), false, 1.3)
			paint.draw_file(ui, str(km.get("icon", "")), ic_box.get_center(), Vector2(40, 40), Color.WHITE if active else Color(1, 1, 1, 0.55))

		var comps: Array = km.get("required_gu", [])
		var owned_cnt := 0
		for cent in comps:
			var scid := str((cent as Dictionary).get("gu_id", "")) if cent is Dictionary else str(cent)
			if owned_wids.has(scid) or int(run.items.get(scid, 0)) > 0:
				owned_cnt += 1
		var prg_txt := ("★ 已领悟" if active else ("组件 %d/%d" % [owned_cnt, comps.size()] if not comps.is_empty() else "待凑齐"))
		var bd_r := Rect2(cr.end.x - 76, cr.position.y + 7, 66, 17)
		if active:
			th.pill(ui, bd_r, prg_txt, kp_col, 9)
		elif owned_cnt > 0:
			th.pill(ui, bd_r, prg_txt, th.c("accent"), 9)
		else:
			ui.draw_rect(bd_r, Color(0.5, 0.5, 0.5, 0.14), true)
			ui.draw_rect(bd_r, th.c("border_warm"), false, 1.0)
			th.txt_center(ui, "bold", bd_r, prg_txt, 9, th.c("ink_muted"))

		th.txt(ui, "bold", cr.position + Vector2(74, 21), "%s [%s道]" % [str(km["name"]), run.path_name(str(km["path"])).trim_suffix("道")], 13, th.c("accent") if active else th.c("ink_title"))
		th.draw_wrapped(ui, "body", cr.position + Vector2(74, 37), cr.size.x - 86, str(km.get("description", "")), 10, th.c("ink_primary") if active else th.c("ink_muted"), 13.0, 3)
