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

const TAB_NAMES: Array[String] = ["商铺补给", "空窍修炼", "魂魄修持", "道痕流派", "炼蛊合炼", "行旅卷 · 杀招", "顽石坊"]

var tab := 0
var sel_weapon := 0
var sel_item := ""
var dao_group_idx := 0
var dao_view_mode := "tree" # "tree" (天赋星图) or "milestones" (心印质变)
var sel_talent_node := "root"
var sel_path := "moon"
var aux_page := 0
var soul_preview := -1
var shop_pillars_open := false
var shop_stats_open := false
var converge_src := ""
var ref_cat := 0 # 0=weapon_upgrade, 1=relic, 2=aptitude, 3=canon_fusion, 4=liquor
var ref_style := "human"
var use_dao_mat := false
var use_sub_mat := false
var notice := ""
var _seen_km_count := -1
var pending_safety: Dictionary = {}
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


func mark_killer_seen(run) -> void:
	_seen_km_count = run.killer_moves.size()


func handle_action(act: String, run: Object, ref_ui, tut_ui) -> String:
	notice = ""
	if stone_anim_active:
		if act == "stone_reveal_close" and stone_anim_time >= STONE_REVEAL_TIME:
			reset_stone_animation()
		return "stay"
	if not pending_safety.is_empty():
		if act == "gu_warning_cancel":
			pending_safety.clear()
			notice = "已取消本次操作"
			return "stay"
		if act == "gu_warning_confirm":
			var pending := pending_safety.duplicate(true)
			pending_safety.clear()
			match str(pending.get("kind", "")):
				"shop":
					return _execute_shop_buy(run, int(pending.get("slot", -1)))
				"combine":
					return _execute_combine(run, int(pending.get("slot", -1)))
				"sell":
					return _execute_sell(run, int(pending.get("slot", -1)))
				"dismantle":
					return _execute_dismantle(run, int(pending.get("slot", -1)))
			return "stay"
		return "stay"
	if act.begins_with("tab:"):
		var target := clampi(int(act.substr(4)), 0, TAB_NAMES.size() - 1)
		if target == 5:
			mark_killer_seen(run)
			return "view"
		tab = target
		return "stay"
	if act == "shop_pillars":
		shop_pillars_open = not shop_pillars_open
		return "stay"
	if act == "shop_pillar_stats":
		shop_stats_open = not shop_stats_open
		return "stay"
	if act in ["go_cultivate", "go_soul", "go_path"]:
		tab = ["go_cultivate", "go_soul", "go_path"].find(act) + 1
		if tab == 3:
			focus_main_path(run)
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
		var shop_slot := int(act.substr(9))
		if shop_slot >= 0 and shop_slot < run.shop_offers.size():
			var offer: Dictionary = run.shop_offers[shop_slot]
			var status: Dictionary = run.shop_offer_status(offer)
			var warning: Dictionary = run.shop_attack_warning(offer, status)
			if not warning.is_empty():
				pending_safety = {"kind": "shop", "slot": shop_slot, "warning": warning}
				return "stay"
		return _execute_shop_buy(run, shop_slot)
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
		var combine_warning: Dictionary = run.combine_weapon_warning(sel_weapon)
		if not combine_warning.is_empty():
			pending_safety = {"kind": "combine", "slot": sel_weapon, "warning": combine_warning}
			return "stay"
		return _execute_combine(run, sel_weapon)
	if act == "w_sell":
		var sell_warning: Dictionary = run.weapon_removal_warning(sel_weapon, "售出后")
		if not sell_warning.is_empty():
			pending_safety = {"kind": "sell", "slot": sel_weapon, "warning": sell_warning}
			return "stay"
		return _execute_sell(run, sel_weapon)
	if act == "w_dismantle":
		var dismantle_warning: Dictionary = run.weapon_removal_warning(sel_weapon, "拆解后")
		if not dismantle_warning.is_empty():
			pending_safety = {"kind": "dismantle", "slot": sel_weapon, "warning": dismantle_warning}
			return "stay"
		return _execute_dismantle(run, sel_weapon)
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
	if act == "apt_yin_yang_turn":
		var yr: Dictionary = run.perform_yin_yang_turn()
		notice = "阴阳转身成功：已转甲等900真元，暂停十绝压力" if bool(yr.get("ok", false)) else str(yr.get("reason", ""))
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
			if REFINE.can_use_hairy_style(run.refinement, int(run.insight.get("refinement", 0)), run.cult):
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
	if act.begins_with("improve_rec:"):
		var irid := act.substr(12)
		var irec := _find_recipe(run, irid)
		if not irec.is_empty():
			var ires: Dictionary = run.improve_recipe(irec, "plus_rate")
			notice = "已改良 %s（成率 +5%%）" % str(irec.get("name", irid)) if bool(ires.get("ok", false)) else str(ires.get("reason", ""))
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
			"path": str(run.weapons[sel_weapon]["path"]) if (str(rec.get("category", "")) == "weapon_upgrade" and sel_weapon >= 0 and sel_weapon < run.weapons.size()) else str(rec.get("path", ""))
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


func _tab_has_badge(run: Object, idx: int) -> bool:
	match idx:
		0:
			return int(run.cult.get("gu_feed_due", 0)) > 0 or int(run.free_rerolls) > 0
		1:
			return CULT_V2.can_breakthrough(run.cult)
		5:
			var cur := (run.killer_moves as Array).size()
			return _seen_km_count >= 0 and cur > _seen_km_count
	return false


func _find_recipe(run: Object, rid: String) -> Dictionary:
	for cat in REFINE.ORBIT_CATEGORIES:
		for r in run.ext.recipes_full.get(cat, []):
			if str(r["id"]) == rid:
				return r
	return {}


func _execute_shop_buy(run: Object, slot: int) -> String:
	var res: Dictionary = run.buy_offer(slot)
	if not bool(res.get("ok", false)):
		notice = str(res.get("reason", "购买失败"))
	elif res.get("mode") == "equipped":
		sel_weapon = run.weapons.size() - 1
	return "stay"


func _execute_combine(run: Object, slot: int) -> String:
	var cres: Dictionary = run.combine_weapon_slot(slot)
	if bool(cres.get("ok", false)):
		sel_weapon = int(cres["weapon_slot"])
		notice = "本命蛊升转成功！" if run.is_weapon_natal(sel_weapon) else "二合一升阶成功！"
	else:
		notice = str(cres.get("reason", ""))
	return "stay"


func _execute_sell(run: Object, slot: int) -> String:
	var sres: Dictionary = run.sell_weapon(slot)
	if bool(sres.get("ok", false)):
		sel_weapon = clampi(sel_weapon, 0, maxi(0, run.weapons.size() - 1))
		notice = "售出获 +%d 元石" % int(sres.get("gold", 0))
	else:
		notice = str(sres.get("reason", ""))
	return "stay"


func _execute_dismantle(run: Object, slot: int) -> String:
	var dres: Dictionary = run.dismantle_weapon(slot)
	if bool(dres.get("ok", false)):
		sel_weapon = clampi(sel_weapon, 0, maxi(0, run.weapons.size() - 1))
		notice = "拆解成功，获精材与道痕精材！"
	else:
		notice = str(dres.get("reason", ""))
	return "stay"


func _draw_safety_warning(ui: CanvasItem, th, hits: Array, vp: Vector2) -> void:
	var warning: Dictionary = pending_safety.get("warning", {})
	ui.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.03, 0.04, 0.05, 0.68), true)
	hits.append({"id": "gu_warning_blocked", "rect": Rect2(Vector2.ZERO, vp), "enabled": true})
	var box := Rect2((vp.x - 590.0) * 0.5, (vp.y - 286.0) * 0.5, 590.0, 286.0)
	th.panel(ui, box, "bg_card", "border_gold", 1.5)
	th.frame(ui, box)
	th.txt(ui, "brush", box.position + Vector2(26, 39), "攻击蛊可用性提醒", 25, th.c("ink_title"))
	th.txt(ui, "ui", box.position + Vector2(28, 67),
		str(warning.get("operation", "这次操作")) + str(warning.get("detail", "")), 14, th.c("accent"))
	var before := int(warning.get("before", 0))
	var after := int(warning.get("after", 0))
	th.txt(ui, "ui_bold", box.position + Vector2(28, 102),
		"当前可催动攻击蛊：%d → %d" % [before, after], 18, Color("e8a152"))
	th.draw_wrapped(ui, "body", box.position + Vector2(28, 128), box.size.x - 56,
		"按下「仍然执行」后，当前修为下可能没有自动攻击蛊。你仍可在战斗中按 X 开启越阶强催，但会额外耗元并承担反噬风险。",
		13, th.c("ink_primary"), 19.0, 3)
	th.quiet_btn(ui, hits, "gu_warning_cancel",
		Rect2(box.position.x + 28, box.end.y - 49, 220, 34), "暂不执行", false, true, false, 14)
	th.btn(ui, hits, "gu_warning_confirm",
		Rect2(box.end.x - 248, box.end.y - 49, 220, 34), "仍然执行", false, true, true, 14)


func draw(ui: CanvasItem, paint, th, run: Object, hits: Array, vp: Vector2) -> void:
	th.backdrop(ui, vp)
	if tab == 0:
		ui.draw_rect(Rect2(Vector2.ZERO, vp), Color(th.c("bg_paper"), 0.55))
	var mx := maxf(16.0, (vp.x - 1300.0) * 0.45)
	var top := Rect2(mx, 10, vp.x - mx * 2.0, 53)
	var banner := Color("0a2b2e")
	var scenes := ["market", "qingmao", "white_bone", "sancha", "furnace", "shang_arena", "jade_cutting"]
	ui.draw_rect(top, banner)
	paint.landscape(ui, scenes[tab], top)
	paint.fade(ui, top, Color(banner, 0.98), Color(banner, 0.28), true)
	ui.draw_line(Vector2(top.position.x, top.end.y), top.end, Color("d2ae6a"), 1.5)
	th.txt(ui, "brush", top.position + Vector2(17, 36), "蛊师宝鉴", 26, Color("fff2d5"))
	var difficulty: Dictionary = run.DIFFICULTY.profile(run.difficulty_id)
	th.txt(ui, "ui_bold", top.position + Vector2(152, 32),
		"%s   ·   第 %d/%d 波" % [difficulty["name"], run.wave, run.max_waves], 15, Color("ffedc9"))
	th.txt(ui, "ui_bold", top.position + Vector2(311, 34), "元石 %d" % run.gold, 20, Color("ffda86"))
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
	if _seen_km_count < 0:
		_seen_km_count = (run.killer_moves as Array).size()
	var points: int = run.dao_talent_total_available()
	for i in range(TAB_NAMES.size()):
		var tr := Rect2(mx + i * tw, tab_area.position.y, tw, tab_area.size.y)
		var label := TAB_NAMES[i] + ("  +%d" % points if i == 3 and points > 0 else "")
		th.tab_btn(ui, hits, "tab:%d" % i, tr.grow_individual(-2, 0, -2, 0), "%d   %s" % [i + 1, label], tab == i, true, 15)
		if _tab_has_badge(run, i):
			ui.draw_circle(Vector2(tr.end.x - 12.0, tr.position.y + 9.0), 4.0, Color("f0c45a"))

	var main_r := Rect2(mx, 109, top.size.x, vp.y - 125)

	match tab:
		0: _draw_shop_tab(ui, paint, th, run, hits, main_r)
		1: _draw_aperture_tab(ui, paint, th, run, hits, main_r)
		2: _draw_soul_tab(ui, paint, th, run, hits, main_r)
		3: _draw_dao_tab(ui, paint, th, run, hits, main_r)
		4: _draw_refine_tab(ui, paint, th, run, hits, main_r)
		6: _draw_stone_shop(ui, paint, th, run, hits, main_r)
	if not pending_safety.is_empty():
		hits.clear()
		_draw_safety_warning(ui, th, hits, vp)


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
		var t_natal: bool = run.is_weapon_natal(sel_weapon)
		paint.draw_file(ui, str(twd.get("icon", "")), tgt_r.position + Vector2(20, 19), Vector2(26, 26))
		th.txt(ui, "bold", tgt_r.position + Vector2(40, 23), "目标槽 %d：%s · %d转%s" % [
			sel_weapon + 1, str(twd.get("name", "")).split("（")[0], run.get_weapon_gu_rank(tw),
			" [本命]" if t_natal else ""],
			12, th.c("accent") if t_natal else th.c("ink_title"))
	else:
		th.txt(ui, "body", tgt_r.position + Vector2(12, 23), "当前未选中升转武器槽（可在商铺补给页点选武器）", 11, th.c("ink_muted"))
	var mode_tip := "硬核 · 无硬保底 / 本命双倍反噬" if run.is_hardcore() else "休闲 · 双败必成 / 不毁主蛊"
	th.txt(ui, "body", Vector2(tgt_r.end.x - 196, tgt_r.position.y + 23), mode_tip, 10, th.c("accent"))

	# Recipe List
	var recs: Array = run.ext.recipes_full.get(cat_ids[ref_cat], [])
	var ry := tgt_r.end.y + 10.0
	for rec in recs:
		if ry + 70.0 > left.end.y - 16.0:
			break
		var cr := Rect2(left.position.x + 20, ry, left.size.x - 40, 70)
		var chk: Dictionary = run.preview_recipe_check(rec, {"style": ref_style, "weapon_slot": sel_weapon, "use_dao_material": use_dao_mat, "use_substitute": use_sub_mat})
		th.panel(ui, cr, "bg_card_alt" if bool(chk["ok"]) else "bg_sidebar", "accent" if bool(chk["ok"]) else "border_warm", 1.5 if bool(chk["ok"]) else 1.0)
		var pity := REFINE.is_guaranteed_pity(run.refinement, str(rec["id"]), run.dao_mode)
		var imp_tag := "" if str(chk.get("improved_mode", "")).is_empty() else " [已改良]"
		th.txt(ui, "bold", cr.position + Vector2(12, 22), "%s · %d元石%s%s" % [str(rec["name"]), int(chk.get("gold", rec["gold"])), " [双败必成!]" if pity else "", imp_tag], 13, th.c("ink_title"))
		th.draw_wrapped(ui, "body", cr.position + Vector2(12, 40), cr.size.x - 165, str(rec.get("desc", "")), 10, th.c("ink_primary"), 14.0, 2)
		var imp_chk: Dictionary = run.can_improve_recipe(rec)
		if bool(imp_chk.get("ok", false)):
			th.quiet_btn(ui, hits, "improve_rec:%s" % str(rec["id"]), Rect2(cr.end.x - 216, cr.position.y + 8, 68, 22), "改良+5%", false, true, false, 10)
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

	# Bottom-left Furnace Lore & Agitation Reference Strip (fills empty space cleanly!)
	var tip_h := left.end.y - ry - 20.0
	if tip_h >= 78.0:
		var tip_r := Rect2(left.position.x + 20, ry + 6.0, left.size.x - 40, minf(tip_h - 6.0, 112.0))
		th.panel(ui, tip_r, "bg_sidebar", "border_gold", 1.1)
		th.txt(ui, "bold", tip_r.position + Vector2(14, 21), "炉法、躁动与手段要诀", 13, th.c("ink_title"))
		var guide_s := "· 人族流（躁35/+8石）稳控；毛民流（躁45/免加费省1凡材）伴变速逆转与干扰。\n· 躁动：<40 稳定(+10%) · 40–79 波动 · 80–99 危急(-25%) · 100 爆炉。\n· 手段：稳火[Q]降速扩弧 · 镇压[E]抵消躁动 · 智道预告 · ≥33% 可封胚续炼。"
		th.draw_wrapped(ui, "body", tip_r.position + Vector2(14, 38), tip_r.size.x - 28, guide_s, 10, th.c("ink_primary"), 15.0, 4)

	# Right Column: 4 Crisp Bordered Mini-Cards (zero overlap)
	var rx := right.position.x + 20.0
	var rw_full := right.size.x - 40.0
	var r_y := right.position.y + 20.0

	# Card 1: Proficiency & Materials
	var mc1 := Rect2(rx, r_y, rw_full, 82.0)
	th.panel(ui, mc1, "bg_sidebar", "border_gold", 1.2)
	var ref_prof := REFINE.effective_proficiency(run.cult, run.refinement)
	var ref_info := CULT_V2.get_proficiency_info(run.cult, "refinement")
	th.txt(ui, "bold", mc1.position + Vector2(12, 22), "炼道造诣：%.0f · %s" % [ref_prof, str(ref_info.get("name", "无"))], 14, th.c("ink_title"))
	th.bar(ui, Rect2(mc1.position.x + 12, mc1.position.y + 30, mc1.size.x - 24, 16), clampf(ref_prof / 301.0, 0.0, 1.0), th.c("accent"), "大师(301)开启毛民流与改良方", 10)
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
	var emb_h := 66.0 if embs.is_empty() else (36.0 + ceilf(mini(4, embs.size()) / 2.0) * 44.0)
	var mc3 := Rect2(rx, r_y, rw_full, emb_h)
	th.panel(ui, mc3, "bg_sidebar", "border_warm", 1.2)
	th.txt(ui, "bold", mc3.position + Vector2(12, 22), "封存蛊胚（%d / 4 · 点击免基础费续炼）" % embs.size(), 13, th.c("ink_title"))
	if embs.is_empty():
		th.txt(ui, "body", mc3.position + Vector2(12, 46), "暂无封存蛊胚（入炉 ≥33% 返回即可保留）", 11, th.c("ink_muted"))
	else:
		var ew := (mc3.size.x - 28) * 0.5
		for ei in range(mini(4, embs.size())):
			var emb: Dictionary = embs[ei]
			var cell := Rect2(mc3.position + Vector2(10 + (ei % 2) * (ew + 8), 32 + (ei >> 1) * 44), Vector2(ew, 38))
			th.btn(ui, hits, "resume_emb:%s" % str(emb["id"]), cell,
				"续炼  %s · %d槽 · %.0f%%" % [str(emb["name"]), int(emb["completed_slots"]), float(emb["progress"])], true, true, true, 12)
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
	var art_y := mc4.position.y + 39 + ceilf(ri / 2.0) * 38
	if mc4.end.y - art_y > 60:
		paint.landscape(ui, "furnace", Rect2(mc4.position.x + 12, art_y, mc4.size.x - 24, mc4.end.y - art_y - 12))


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
