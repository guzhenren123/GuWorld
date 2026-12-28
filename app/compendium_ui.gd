extends RefCounted

const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const REFINE = preload("res://rules/brotato/refinement_system.gd")
const DAO = preload("res://rules/brotato/dao_traits.gd")
const DAO_TALENT = preload("res://rules/brotato/dao_talent_tree.gd")
const STONE_TAB = preload("res://app/compendium/stone_tab.gd")
const SHOP_TAB = preload("res://app/compendium/shop_tab.gd")
const APERTURE_SOUL_TAB = preload("res://app/compendium/aperture_soul_tab.gd")
const DAO_TAB = preload("res://app/compendium/dao_tab.gd")

const TAB_NAMES: Array[String] = ["商铺补给", "空窍修炼", "魂魄修持", "道痕流派", "炼蛊合炼", "杀招图鉴", "顽石坊"]

var tab := 0
var sel_weapon := 0
var sel_item := ""
var dao_group_idx := 0
var dao_view_mode := "tree" # "tree" (天赋星图) or "milestones" (心印质变)
var sel_talent_node := "root"
var km_page := 0
var sel_path := "moon"
var aux_page := 0
var soul_preview := -1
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


func focus_path(run: Object, path: String) -> void:
	if path not in run.all_path_ids():
		return
	sel_path = path
	_sync_dao_group_for_path(run, path)
	sel_talent_node = _best_focus_node(run, path)


func focus_main_path(run: Object) -> void:
	focus_path(run, str(run.cult.get("main_path", "")))


func handle_action(act: String, run: Object, ref_ui, tut_ui) -> String:
	notice = ""
	if stone_anim_active:
		if act == "stone_reveal_close" and stone_anim_time >= STONE_REVEAL_TIME:
			reset_stone_animation()
		return "stay"
	if act.begins_with("tab:"):
		tab = clampi(int(act.substr(4)), 0, TAB_NAMES.size() - 1)
		return "stay"
	if act in ["go_cultivate", "go_soul", "go_path"]:
		tab = ["go_cultivate", "go_soul", "go_path"].find(act) + 1
		if tab == 3:
			focus_main_path(run)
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
		var before := int(run.cult.jieduan)
		if run.shop_push_cultivation():
			notice = "静修有成 · 晋入%s" % run.essence_stage_label() if int(run.cult.jieduan) > before else "静修有成 · 本波已静修"
		else:
			notice = "需 12 元石或已达当前转巅峰"
		return "stay"
	if act == "apt_stab":
		if run.shop_stabilize_wall():
			notice = "温壁完成 · 蓄元增益 %.0f%%" % (float(run.cult.stabilize_bonus) * 100.0)
		else:
			notice = run.wall_stabilization_quote().reason
		return "stay"
	if act == "apt_ess":
		var before := float(run.cult.zhenyuan)
		if run.shop_buy_essence_restore():
			notice = "温养元海 · 真元 +%.1f" % (float(run.cult.zhenyuan) - before)
		else:
			notice = "真元已满或需要 10 元石"
		return "stay"
	if act == "apt_purify":
		var pres := CULT_V2.purify_liquor_essence(run.cult, run.items)
		notice = "提纯 50 精元 · 催蛊和破境折合 120 普元" if bool(pres.get("ok", false)) else "需同转酒虫与 ≥100 普通真元（每波限2次）"
		return "stay"
	if act == "apt_invest":
		if not CULT_V2.can_invest_breakthrough(run.cult):
			notice = APERTURE_SOUL_TAB.next_step(run)
			return "view"
		var st: Dictionary = run.compute_stats()
		var ires := CULT_V2.invest_breakthrough_essence(run.cult, APERTURE_SOUL_TAB.INVEST_AMOUNT, int(st.get("luck", 0)))
		notice = "蓄元已满，现可破境" if ires.ready else "灌注完成 · 蓄元 %.1f / %.0f" % [ires.invested, ires.required]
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
	if act.begins_with("soul_tier:"):
		soul_preview = clampi(int(act.get_slice(":", 1)), 0, SOUL.TIERS.size() - 1)
		return "view"
	if act == "soul_nourish":
		var prev := SOUL.preview_nourish(run.soul, int(run.items.get("item_ri_guts_gu", 0)) > 0)
		if not bool(prev["ok"]):
			notice = str(prev["reason"])
		elif run.gold < int(prev["price"]):
			notice = "需 %d 元石" % int(prev["price"])
		else:
			run.gold -= int(prev["price"])
			var result := SOUL.shop_nourish(run.soul, int(run.items.get("item_ri_guts_gu", 0)) > 0)
			soul_preview = -1
			notice = "凝炼壮魂 · 魂底 +%.0f" % float(result.gained)
			if result.upgraded:
				notice += " · 晋入%s" % SOUL.TIERS[result.after_tier].name
		return "stay"
	if act == "soul_refine":
		var prev := SOUL.preview_refine(run.soul)
		if not bool(prev["ok"]):
			notice = str(prev["reason"])
		elif run.gold < int(prev["price"]):
			notice = "需 %d 元石" % int(prev["price"])
		else:
			run.gold -= int(prev["price"])
			var before := float(run.soul.impurity)
			SOUL.shop_refine_impurity(run.soul)
			notice = "澄魂祛杂 · 杂浊 %.0f%% → %.0f%%" % [before, run.soul.impurity]
			if SOUL.is_injured(run.soul):
				notice += " · 重伤，攻伐 -%d%%" % SOUL.INJURY_DAMAGE_PENALTY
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
			notice = "养魂安魄 · 魂伤降至 " + SOUL.injury_label(run.soul)
			if SOUL.is_injured(run.soul):
				notice += " · 仍为重伤"
		return "stay"

	# Dao Marks Tab Actions
	if act.begins_with("dao_grp:"):
		dao_group_idx = int(act.substr(8))
		return "stay"
	if act.begins_with("dao_view:"):
		dao_view_mode = act.substr(9)
		return "stay"
	if act.begins_with("dao_sel:"):
		focus_path(run, act.substr(8))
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
		var already_locked := bool(run.cult.get("main_path_locked", false)) and str(run.cult.get("main_path", "")) == sel_path
		run.cult["main_path"] = sel_path
		run.cult["main_path_locked"] = not already_locked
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
		ref_cat = clampi(int(act.substr(8)), 0, REFINE.ORBIT_CATEGORIES.size() - 1)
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
					var target := int(emb.get("weapon_slot", -1))
					var path := str(emb.get("path", ""))
					# A sold or destroyed target must not silently bind to the Gu shifted into its old slot.
					if rec.get("category") == "weapon_upgrade" and (target < 0 or target >= run.weapons.size()):
						target = sel_weapon
						if target >= 0 and target < run.weapons.size():
							path = str(run.weapons[target]["path"])
					var sess: Dictionary = run.begin_orbit_refinement(rec, {
						"style": str(emb.get("style", "human")),
						"weapon_slot": target,
						"resume_embryo_id": eid,
						"path": path
					})
					if bool(sess.get("ok", false)):
						ref_ui.open_session(sess)
					else:
						notice = str(sess.get("reason", ""))
				break
		return "stay"

	return "none"


func _find_recipe(run: Object, rid: String) -> Dictionary:
	for cat in REFINE.ORBIT_CATEGORIES:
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
	var x := top.end.x
	# Keep feedback in the masthead so purchasing or investing never moves a target.
	var note := Rect2(mx + 400, 15, top.size.x - 972, 42)
	if notice != "":
		var wrap: bool = th.font("bold").get_string_size(notice, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x > note.size.x
		th.draw_wrapped(ui, "bold", note.position + Vector2(0, 17 if wrap else 26), note.size.x, notice, 13,
			th.ui_text_color("health") if tab == 2 and SOUL.is_injured(run.soul) else th.accent_ink(), 18, 2)
	elif high_tier_rate < 1.0 and tab == 0:
		th.txt(ui, "ui", note.position + Vector2(0, 26), "高转抽取 ×%.2f" % high_tier_rate, 13, th.c("ink_muted"))
	else:
		th.txt(ui, "body", note.position + Vector2(0, 26), "、".join([run.aptitude_label(), run.essence_stage_label()]), 14, th.c("ink_muted"))
	th.tab_btn(ui, hits, "shop_stats", Rect2(x - 561, 16, 130, 40), "蛊师属性 [P]", false, true, 15)
	if tab != 1:
		th.quiet_btn(ui, hits, "toggle_auto_stone", Rect2(x - 423, 18, 103, 36),
			"自动补元 " + ("开" if bool(run.cult.get("auto_stone", true)) else "关"), bool(run.cult.get("auto_stone", true)), true, false, 13)
	else:
		th.quiet_btn(ui, hits, "study_perks", Rect2(x - 423, 18, 103, 36), "破境天赋谱", false, true, false, 14)
	th.quiet_btn(ui, hits, "open_settings", Rect2(x - 312, 18, 48, 36), "设置", false, true, false, 13)
	th.quiet_btn(ui, hits, "open_theme", Rect2(x - 255, 18, 48, 36), "配色", false, true, false, 13)
	th.quiet_btn(ui, hits, "open_help", Rect2(x - 198, 18, 48, 36), "教程", false, true, false, 13)
	var next := "第 %d 波 [N]" % (run.wave + 1) if run.wave < run.max_waves else "查看战果"
	th.seal_btn(ui, hits, "next_wave", Rect2(x - 143, 15, 136, 42), "择取天赋" if run.pending_perk_pick else next, true, 15)

	var tab_area := Rect2(mx, 67, top.size.x, 34)
	ui.draw_rect(tab_area, Color(th.c("bg_card"), 0.94))
	var tw := tab_area.size.x / TAB_NAMES.size()
	var points: int = run.dao_talent_total_available()
	for i in range(TAB_NAMES.size()):
		var tr := Rect2(mx + i * tw, tab_area.position.y, tw, tab_area.size.y)
		var label := TAB_NAMES[i] + ("  +%d" % points if i == 3 and points > 0 else "")
		th.tab_btn(ui, hits, "tab:%d" % i, tr.grow_individual(-2, 0, -2, 0), "%d   %s" % [i + 1, label], tab == i, true, 15)

	var main_r := Rect2(mx, 109, top.size.x, vp.y - 125)

	match tab:
		0: _draw_shop_tab(ui, paint, th, run, hits, main_r)
		1: _draw_aperture_tab(ui, paint, th, run, hits, main_r)
		2: _draw_soul_tab(ui, paint, th, run, hits, main_r)
		3: _draw_dao_tab(ui, paint, th, run, hits, main_r)
		4: _draw_refine_tab(ui, paint, th, run, hits, main_r)
		5: _draw_km_tab(ui, paint, th, run, hits, main_r)
		6: _draw_stone_shop(ui, paint, th, run, hits, main_r)


func _draw_stone_shop(ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	STONE_TAB.draw(self, ui, paint, th, run, hits, r)


func _can_combine_slot(run: Object, slot: int) -> bool:
	return SHOP_TAB.can_combine_slot(run, slot)


func _is_km_component(run: Object, gu_id: String) -> bool:
	return SHOP_TAB.is_km_component(run, gu_id)


func _shop_tier_color(run: Object, tier: int) -> Color:
	return SHOP_TAB.shop_tier_color(run, tier)


func _draw_shop_tab(ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	SHOP_TAB.draw(self, ui, paint, th, run, hits, r)


func _draw_aperture_tab(ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	APERTURE_SOUL_TAB.draw_aperture(self, ui, paint, th, run, hits, r)


func _draw_soul_tab(ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	APERTURE_SOUL_TAB.draw_soul(self, ui, paint, th, run, hits, r)


func _sync_dao_group_for_path(run: Object, path_id: String) -> void:
	DAO_TAB.sync_dao_group_for_path(self, run, path_id)


func _best_focus_node(run: Object, path_id: String) -> String:
	return DAO_TAB.best_focus_node(run, path_id)


func _draw_dao_tab(ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	DAO_TAB.draw(self, ui, paint, th, run, hits, r)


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
	var cat_ids := REFINE.ORBIT_CATEGORIES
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
	th.btn(ui, hits, "toggle_auto_km", Rect2(km_r.end.x - 210, km_r.position.y + (4 if mcs else 16), 196, 32), "杀招施放：" + ("自动催动" if run.auto_cast_km else "心念按键[右键/1-4]"), run.auto_cast_km, true, true, 12)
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
