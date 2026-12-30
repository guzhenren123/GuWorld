extends RefCounted

const CULT = preload("res://rules/brotato/cultivation_v2.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const INVEST_AMOUNT := 120.0
const LOTUS := "item_ri_heavenly_essence_lotus"
const FORTIFY := "item_ri_eternal_aperture_gu"


static func _pages(ui: CanvasItem, th, r: Rect2) -> Array[Rect2]:
	var outer := r.grow_individual(16, 5, 16, 10) if th.is_mcs() else r.grow(-15)
	var book: Dictionary = th.draw_book_folio(ui, outer)
	return [book.left.grow_individual(-12, -4, -12, -4), book.right.grow_individual(-12, -4, -12, -4)]


static func _title(ui: CanvasItem, th, page: Rect2, label: String, detail: String) -> void:
	th.txt(ui, "brush", page.position + Vector2(0, 29), label, 26, th.c("ink_title"))
	th.txt_right(ui, "bold", Vector2(page.end.x, page.position.y + 26), detail, 15, th.accent_ink())
	th.divider(ui, page.position.x, page.end.x, page.position.y + 43)


static func _disc(ui: CanvasItem, paint, th, page: Rect2, path: String, color: Color, ratio: float, lines: Array) -> void:
	var center := Vector2(page.get_center().x, page.position.y + 163)
	th.draw_astrolabe(ui, center, 218)
	ui.draw_circle(center, 58, Color("173736"), true, -1, true)
	paint.draw_file(ui, path, center, Vector2.ONE * 112)
	ui.draw_arc(center, 60, 0, TAU, 96, th.c("border_gold"), 5, true)
	if ratio > 0:
		ui.draw_arc(center, 60, -PI / 2, -PI / 2 + TAU * minf(1, ratio), 96, color, 4, true)
	for i in lines.size():
		var offset := Vector2((-1 if i < 2 else 1) * (page.size.x * 0.25 + 55), (i % 2) * 79 - 63)
		var rect := Rect2(center + offset - Vector2(64, 0), Vector2(128, 22))
		th.txt_center(ui, "body", rect, lines[i][0], 14, th.c("ink_muted"))
		rect.position.y += 27
		th.txt_center(ui, "bold", rect, lines[i][1], 18, th.c("ink_primary"))


static func _meter(ui: CanvasItem, th, r: Rect2, name: String, value: String, ratio: float, color: Color, danger := false) -> void:
	th.txt(ui, "bold", r.position + Vector2(0, 17), name, 16, th.c("ink_title"))
	th.txt_right(ui, "bold" if danger else "body", Vector2(r.end.x, r.position.y + 17), value, 15,
		th.ui_text_color("health") if danger else th.c("ink_primary"))
	th.bar(ui, Rect2(r.position + Vector2(0, 26), Vector2(r.size.x, 7)), ratio, color)


static func _action(ui: CanvasItem, th, hits: Array, page: Rect2, y: float, id: String, label: String,
		summary: String, detail: String, enabled: bool, primary := false, warning := false) -> void:
	var origin := page.position + Vector2(0, y)
	var ink: Color = th.accent_ink() if enabled else th.c("ink_muted")
	if warning:
		ink = th.ui_text_color("health")
		ui.draw_rect(Rect2(origin + Vector2(-7, -4), Vector2(page.size.x + 14, 54)), Color(ink, 0.08))
		ui.draw_rect(Rect2(origin + Vector2(-7, -4), Vector2(3, 54)), ink)
	th.txt(ui, "bold", origin + Vector2(0, 17), summary, 15, th.c("ink_primary"))
	th.txt(ui, "bold" if warning else "body", origin + Vector2(0, 40), detail, 14, ink)
	var rect := Rect2(page.end.x - 155, origin.y + 1, 155, 43)
	th.btn(ui, hits, id, rect, label, false, enabled, primary and enabled, 15)


static func next_step(run: Object) -> String:
	var cult: Dictionary = run.cult
	var rank := int(cult.zhuanshu)
	var stage := int(cult.jieduan)
	var gap := ceili(float(cult.xiulian_target) - float(cult.xiulian_current))
	if stage < 4:
		return "距%s差 %d 修为" % [CULT.JIEDUAN_NAMES[stage + 1], gap]
	if not CULT.is_peak_complete(cult):
		return "距巅峰圆满差 %d 修为" % gap
	if rank == 5:
		return "五转巅峰圆满"
	if CULT.can_breakthrough(cult):
		return "可破境至" + CULT.ZHUAN_NAMES[rank + 1]
	if CULT.can_invest_breakthrough(cult):
		return "巅峰圆满，可灌注"
	return "先温养补元，再灌注"


static func draw_aperture(_comp, ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	var pages := _pages(ui, th, r)
	var left := pages[0]
	var cult: Dictionary = run.cult
	var stage := int(cult.jieduan)
	var ratio := CULT.combat_essence_ratio(cult)
	var regen := CULT.compute_natural_regen(cult) + (12.0 if int(run.items.get(LOTUS, 0)) > 0 else 0.0)
	_title(ui, th, left, run.essence_stage_label(), run.aptitude_label() + (" · 硬核道途" if run.is_hardcore() else " · 休闲道途"))
	_disc(ui, paint, th, left, "res://art/mod/ui/ui_aperture_sea.png", run.essence_color(), ratio, [
		["元海真元", "%.0f / %.0f" % [cult.zhenyuan, cult.zuida_zhenyuan]],
		["基础回元", "%.1f / 秒" % regen],
		["提纯精元", "%.1f" % CULT.get_purified_essence(cult)],
		["折合普元", "%.1f" % CULT.get_equivalent_essence(cult)],
	])
	var x := left.position.x
	var y := left.position.y
	var w := left.size.x
	th.txt_center(ui, "bold", Rect2(x, y + 275, w, 24), "元海 %.0f%%  ·  充盈度威能 ×%.2f  ·  每点精元抵 %.1f 普元" %
		[100 * ratio, CULT.combat_essence_power(cult), CULT.LIQUOR_PURIFY_EQUIV_MULT], 14, th.accent_ink())
	th.divider(ui, x, left.end.x, y + 310)
	var step := w / 4.0
	for i in 4:
		var current := stage == i + 1
		var rect := Rect2(x + step * i, y + 321, step, 25)
		if current:
			ui.draw_rect(Rect2(rect.position, Vector2(step, 51)), Color(th.c("accent"), 0.12))
		var ink: Color = th.ui_text_color("health") if current else th.c("ink_muted")
		th.txt_center(ui, "bold", rect, CULT.JIEDUAN_NAMES[i + 1], 16, ink)
		rect.position.y += 23
		th.txt_center(ui, "body", rect, "耗元 %.0f%%" % (100 * CULT.V2_STAGE_COST_FACTORS[i]), 13, ink)
	th.divider(ui, x, left.end.x, y + 385, false)
	var extra := left.grow_individual(0, -397, 0, 0)
	if EXTREME.is_active_extreme(cult):
		_draw_pressure(ui, th, run, hits, extra)
	else:
		var natal: Dictionary = run.natal_gu_profile()
		var path := str(cult.get("main_path", ""))
		th.txt(ui, "bold", Vector2(x, y + 420), "本命蛊  ·  " + str(natal.name), 17, th.c("ink_title"))
		th.txt_right(ui, "body", Vector2(left.end.x, y + 420), "主修 " + run.path_name(path) if path != "" else "主修未定", 15, th.accent_ink())
		th.txt(ui, "body", Vector2(x, y + 450), natal.detail, 14, th.c("ink_primary"))
		var power := "元海低于 %.0f%% 时威能 ×%.2f，达到 %.0f%% 时威能 ×%.2f。" % [
			CULT.ESSENCE_LOW_RATIO * 100, CULT.ESSENCE_LOW_POWER, CULT.ESSENCE_RICH_RATIO * 100, CULT.ESSENCE_RICH_POWER]
		th.draw_wrapped(ui, "body", Vector2(x, y + 481), w, power, 14, th.c("ink_muted"), 21, 2)
	if not EXTREME.is_active_extreme(cult) and int(cult.zhuanshu) == 1 and float(cult.zuida_zhenyuan) >= 800:
		_purchase(ui, th, run, hits, LOTUS, "apt_lotus", Rect2(left.end.x - 155, left.end.y - 37, 155, 37))
		th.txt(ui, "body", Vector2(x, left.end.y - 13), "宝莲：回元 +12 / 秒，每波得 4 元石", 14, th.c("ink_muted"))
	var body := PackedStringArray()
	for entry in run.body_cultivation_entries():
		body.append("%s %s" % [entry.label, entry.bonus])
	if not body.is_empty():
		th.txt(ui, "body", Vector2(x, left.end.y - 53), "常驻淬体：" + " · ".join(body), 11, th.accent_ink())
	_draw_practice(ui, th, run, hits, pages[1])


static func _purchase(ui: CanvasItem, th, run: Object, hits: Array, item_id: String, act: String, rect: Rect2) -> void:
	var item: Dictionary = run.defs.items_by_id[item_id]
	var owned := int(run.items.get(item_id, 0)) > 0
	var caption := str(item.name) + ("已备" if owned else " %d 石" % item.value)
	th.btn(ui, hits, act, rect, caption, owned, run.can_buy_aperture_item(item_id), false, 13)


static func _draw_pressure(ui: CanvasItem, th, run: Object, hits: Array, r: Rect2) -> void:
	var cult: Dictionary = run.cult
	var tier := EXTREME.get_pressure_tier(cult)
	var pressure := float(cult.get("yali", 0))
	var profile := EXTREME.get_profile(EXTREME.get_physique_key(cult))
	var quote: Dictionary = run.extreme_suppression_quote()
	var sealed := int(cult.get("extreme_sealed_waves", 0))
	var state := EXTREME.get_pressure_tier_label(tier) if sealed == 0 else "封窍余 %d 波" % sealed
	_meter(ui, th, r, "窍壁压力", "%.0f / 100  ·  %s" % [pressure, state], pressure / 100.0,
		th.ui_text_color("health") if tier >= 2 else th.c("border_gold"), tier >= 2)
	var text := str(profile.get("desc", ""))
	if tier >= 1:
		var mod := EXTREME.get_pressure_modifiers(cult)
		text = "压力使气血上限 -%.0f%%，攻伐 +%d%%。满压会爆窍，永固蛊可抵消一次并暂时封窍。" % [100 * mod.hp_penalty_ratio, mod.damage_bonus]
	th.draw_wrapped(ui, "body", r.position + Vector2(0, 57), r.size.x, text, 14, th.c("ink_primary"), 21, 2)
	var p := Vector2(r.position.x, r.end.y - 37)
	var lotus := int(cult.zhuanshu) == 1 and float(cult.zuida_zhenyuan) >= 800
	var count := 2 + int(run.can_yin_yang_turn()) + int(lotus)
	var step := (r.size.x + 6) / count
	var size := Vector2(step - 6, 37)
	th.btn(ui, hits, "apt_suppress", Rect2(p, size), "镇压 -%d · %d 石" % [mini(quote.relief, ceili(pressure)), quote.cost],
		false, quote.available and run.gold >= quote.cost, tier >= 2, 13)
	_purchase(ui, th, run, hits, FORTIFY, "apt_fortify", Rect2(p + Vector2(step, 0), size))
	if run.can_yin_yang_turn():
		th.btn(ui, hits, "apt_yin_yang_turn", Rect2(p + Vector2(2 * step, 0), size), "阴阳转身·甲900", false, true, false, 12)
	if lotus:
		_purchase(ui, th, run, hits, LOTUS, "apt_lotus", Rect2(p + Vector2((count - 1) * step, 0), size))


static func _step_marks(ui: CanvasItem, th, page: Rect2, current: int) -> void:
	var start := page.position + Vector2(15, 80)
	for i in 3:
		var p := start + Vector2(0, 73 * i)
		var ink: Color = th.ui_text_color("health") if i == current else (th.accent_ink() if i < current else th.c("ink_muted"))
		if i < 2:
			ui.draw_line(p + Vector2(0, 17), p + Vector2(0, 56), th.c("border_gold"), 1)
		ui.draw_circle(p, 14, Color(ink, 0.13 if i == current else 0.04), true, -1, true)
		ui.draw_arc(p, 14, 0, TAU, 36, ink, 2 if i == current else 1, true)
		th.txt_center(ui, "bold", Rect2(p - Vector2.ONE * 14, Vector2.ONE * 28), ["一", "二", "三"][i], 15, ink)


static func _progress(ui: CanvasItem, th, rect: Rect2, value: float, target: float, preview: float, ink: Color) -> void:
	th.bar(ui, rect, value / target, ink)
	if preview > value:
		var x := rect.position.x + rect.size.x * value / target
		var end := rect.position.x + rect.size.x * minf(preview, target) / target
		ui.draw_rect(Rect2(x, rect.position.y + 1, end - x, rect.size.y - 2), Color(ink, 0.38))
		ui.draw_line(Vector2(end, rect.position.y - 2), Vector2(end, rect.end.y + 2), ink, 2)


static func _draw_practice(ui: CanvasItem, th, run: Object, hits: Array, page: Rect2) -> void:
	var cult: Dictionary = run.cult
	var rank := int(cult.zhuanshu)
	var target := float(cult.xiulian_target)
	var peak := CULT.is_peak_complete(cult)
	var ready := CULT.can_breakthrough(cult)
	var pos := page.position
	var steps := page
	_title(ui, th, page, "修炼破境" if rank < 5 else "五转修行", next_step(run))
	if rank < 5:
		_step_marks(ui, th, page, 2 if ready else (1 if peak else 0))
		steps = page.grow_individual(-40, 0, 0, 0)
	var preview := cult.duplicate()
	CULT.add_xiulian(preview, target * run.CULTIVATION_GAIN)
	var hint := "静修后  %s %.1f / %.0f" % [CULT.JIEDUAN_NAMES[preview.jieduan], preview.xiulian_current, preview.xiulian_target]
	if peak:
		hint = "本转修为已圆满"
	elif cult.get("shop_cultivation_push_wave", false):
		hint = "本波已静修，战中耗元可继续磨砺"
	elif run.gold < run.CULTIVATION_COST:
		hint = "还缺 %d 元石，或在战中耗元修炼" % (run.CULTIVATION_COST - run.gold)
	elif CULT.is_peak_complete(preview):
		hint = "静修后巅峰圆满" + ("，可灌注真元" if rank < 5 and cult.zhenyuan > 0.01 else "")
	var can_push: bool = run.can_push_cultivation()
	_action(ui, th, hits, steps, 57, "apt_push", "修为圆满" if peak else "静修 · %d 石" % run.CULTIVATION_COST,
		"窍壁修为   %.1f / %.0f" % [cult.xiulian_current, target], hint, can_push, true)
	var projected: float = float(cult.xiulian_current) + (target * run.CULTIVATION_GAIN if can_push else 0.0)
	_progress(ui, th, Rect2(steps.position + Vector2(0, 109), Vector2(steps.size.x, 7)), cult.xiulian_current, target, projected, th.c("accent"))
	th.divider(ui, pos.x, page.end.x, pos.y + 261)
	th.txt(ui, "brush", pos + Vector2(0, 295), "调息", 22, th.c("ink_title"))
	if rank < 5:
		var luck := int(run.compute_stats().luck)
		_draw_breakthrough(ui, th, run, hits, steps, luck)
		_draw_wall(ui, th, run, hits, page, luck)
	else:
		_draw_fifth_rank(ui, th, run, hits, page)
	_draw_recovery(ui, th, run, hits, page)


static func _draw_breakthrough(ui: CanvasItem, th, run: Object, hits: Array, steps: Rect2, luck: int) -> void:
	var cult: Dictionary = run.cult
	var rank := int(cult.zhuanshu)
	var need := CULT.get_breakthrough_required(rank)
	var invested := float(cult.get("breakthrough_invested", 0))
	var ready := CULT.can_breakthrough(cult)
	var can_invest := CULT.can_invest_breakthrough(cult)
	var projected := invested
	var cost := "巅峰修为圆满后，方可灌注真元"
	var gate := "还差 %.1f 蓄元" % (need - invested)
	if ready:
		cost = "蓄元已满"
		gate = "可破境至%s初阶" % CULT.ZHUAN_NAMES[rank + 1]
	elif can_invest:
		var after := cult.duplicate()
		var quote := CULT.invest_breakthrough_essence(after, INVEST_AMOUNT, luck)
		projected = quote.invested
		var pools: Array[String] = []
		if quote.purified_used > 0:
			pools.append("%.1f 精元" % quote.purified_used)
		if quote.normal_used > 0:
			pools.append("%.1f 普元" % quote.normal_used)
		cost = "耗%s  ·  蓄元 +%.1f" % ["、".join(pools), quote.progress_gained]
		gate = "本次灌注后即可破境" if quote.ready else "灌注后还差 %.1f 蓄元" % (need - projected)
	elif CULT.is_peak_complete(cult):
		cost = "元海已空，请先温养补元"
	_action(ui, th, hits, steps, 130, "apt_invest", "已灌满" if ready else "灌注真元",
		"破境蓄元   %.1f / %.0f" % [invested, need], cost, can_invest, true)
	_progress(ui, th, Rect2(steps.position + Vector2(0, 182), Vector2(steps.size.x, 7)), invested, need, projected, th.c("border_gold"))
	_action(ui, th, hits, steps, 203, "apt_break", "破境 · %s" % CULT.ZHUAN_NAMES[rank + 1],
		gate, "破境后回满真元，择一天赋", ready, true)


static func _draw_wall(ui: CanvasItem, th, run: Object, hits: Array, page: Rect2, luck: int) -> void:
	var cult: Dictionary = run.cult
	var efficiency := CULT.get_breakthrough_efficiency(cult, luck)
	th.txt_right(ui, "body", Vector2(page.end.x, page.position.y + 293), "气运 %+d  ·  灌注效率 %.1f%%" % [luck, 100 * efficiency], 15, th.c("ink_primary"))
	var wall: Dictionary = run.wall_stabilization_quote()
	var fortified := cult.duplicate()
	fortified.stabilize_bonus = wall.after
	var after := CULT.get_breakthrough_efficiency(fortified, luck)
	var effect := "灌注效率已达上限" if efficiency >= 1.35 else "温壁后灌注效率 %.1f%%" % (after * 100)
	_action(ui, th, hits, page, 435, "apt_stab", "温壁 · %d 石" % wall.cost, "温壁增益  %.0f%% / 30%%" % (100 * float(cult.get("stabilize_bonus", 0))),
		wall.reason if wall.reason != "" else effect, wall.reason == "")


static func _draw_fifth_rank(ui: CanvasItem, th, run: Object, hits: Array, page: Rect2) -> void:
	var cult: Dictionary = run.cult
	var path := str(cult.get("main_path", ""))
	var prof := CULT.get_proficiency_info(cult, path)
	var title: String = "主修未定" if path.is_empty() else "%s熟练度  ·  %s" % [run.path_name(path), prof.name]
	_action(ui, th, hits, page, 130, "go_path", "道痕流派", title,
		"%.0f / %.0f   ·   余 %d 悟道点" % [prof.value, prof.cap, run.dao_talent_total_available()], true)
	th.bar(ui, Rect2(page.position + Vector2(0, 182), Vector2(page.size.x, 7)), prof.value / prof.cap, th.c("border_gold"))
	var names: Array[String] = []
	for id in cult.get("perks", []):
		if id in CULT.BREAKTHROUGH_PERKS:
			names.append(CULT.BREAKTHROUGH_PERKS[id].title)
	th.txt(ui, "bold", page.position + Vector2(0, 220), "已刻入天赋  ·  %d 项" % names.size(), 15, th.c("ink_title"))
	th.txt(ui, "body", page.position + Vector2(0, 243), "   ·   ".join(names), 15, th.c("ink_primary"))
	th.txt_right(ui, "body", Vector2(page.end.x, page.position.y + 293), "已至凡人最高转数", 15, th.c("ink_muted"))
	th.txt(ui, "bold", page.position + Vector2(0, 452), "战中碎石补元  ·  每次 %d 元石" % CULT.stone_absorb_cost(cult), 15, th.c("ink_primary"))
	th.txt(ui, "body", page.position + Vector2(0, 475), "按 T 立即恢复 %.0f%% 真元，自动碎石可逐渐恢复 %.0f%%。" %
		[100 * CULT.stone_absorb_ratio(cult), 100 * CULT.stone_absorb_ratio(cult, false)], 14, th.c("ink_muted"))


static func _draw_recovery(ui: CanvasItem, th, run: Object, hits: Array, page: Rect2) -> void:
	var cult: Dictionary = run.cult
	var rank := int(cult.zhuanshu)
	var missing := float(cult.zuida_zhenyuan) - float(cult.zhenyuan)
	var restore := minf(run.ESSENCE_RESTORE_GAIN, missing)
	var shortfall := int(run.ESSENCE_RESTORE_COST - run.gold)
	var hint := "每次至多补充 %d 真元" % run.ESSENCE_RESTORE_GAIN
	if CULT.can_breakthrough(cult):
		hint = "破境即回满真元，可省下元石"
	elif missing > 0.1 and shortfall > 0:
		hint = "还缺 %d 元石" % shortfall
	var empty := rank < 5 and CULT.is_peak_complete(cult) and not CULT.can_breakthrough(cult) and float(cult.zhenyuan) <= 0.01
	_action(ui, th, hits, page, 313, "apt_ess", "温养 · %d 石" % run.ESSENCE_RESTORE_COST,
		"元海充盈" if missing <= 0.1 else "真元  %.1f → %.1f" % [cult.zhenyuan, cult.zhenyuan + restore],
		hint, missing > 0.1 and shortfall <= 0, empty)
	var purify := "尚可提纯 %d 次" % (CULT.MAX_LIQUOR_PURIFY_WAVE - int(cult.get("liquor_purify_uses_wave", 0)))
	if int(cult.jieduan) >= 4:
		purify = "巅峰阶段无法提纯"
	elif int(cult.get("liquor_purify_uses_wave", 0)) >= CULT.MAX_LIQUOR_PURIFY_WAVE:
		purify = "本波提纯次数已用尽"
	elif CULT.get_active_liquor_worm_rank(cult, run.items) == 0:
		purify = "需持有 %d 转酒虫" % rank
	elif CULT.get_normal_essence(cult) < CULT.LIQUOR_PURIFY_INPUT:
		purify = "还缺 %.1f 普元" % (CULT.LIQUOR_PURIFY_INPUT - CULT.get_normal_essence(cult))
	_action(ui, th, hits, page, 374, "apt_purify", "酒虫提纯", "%d 普元 → %d 精元" % [CULT.LIQUOR_PURIFY_INPUT, CULT.LIQUOR_PURIFY_OUTPUT],
		purify, CULT.can_purify_liquor(cult, run.items))
	var half := (page.size.x - 12) / 2
	var policy: String = CULT.POLICY_LABELS.get(cult.get("essence_policy", "balanced"), "均衡分配")
	th.btn(ui, hits, "cycle_policy", Rect2(page.position.x, page.end.y - 42, half, 40), "耗元 · " + policy, false, true, false, 15)
	var auto := bool(cult.get("auto_stone", true))
	th.btn(ui, hits, "toggle_auto_stone", Rect2(page.end.x - half, page.end.y - 42, half, 40),
		"自动补元 " + ("开" if auto else "关") + " · %d 石" % CULT.stone_absorb_cost(cult), auto, true, false, 15)


static func draw_soul(comp, ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2) -> void:
	var pages := _pages(ui, th, r)
	var left := pages[0]
	var soul: Dictionary = run.soul
	var value := float(soul.value)
	var tier := SOUL.get_tier(value)
	var color: Color = th.ui_text_color("health" if SOUL.is_injured(soul) else "soul")
	var req: Dictionary = run.next_attack_slot_soul_req()
	var goal := "四个攻击槽已全开" if req.is_empty() else "再得 %d 魂开第 %d 攻击槽" % [ceili(req.min - value), req.slot]
	_title(ui, th, left, tier.name, goal)
	var progress := (value - float(tier.min)) / maxf(1, tier.next_min - tier.min)
	_disc(ui, paint, th, left, SOUL.get_portrait_path(soul), color, progress, [
		["气血上限", "+%d" % tier.max_hp], ["境界攻伐", "+%d%%" % tier.pct],
		["魂伤抗性", "%.0f%%" % (tier.resist * 100)], ["魂兽上限", "%d 只" % tier.summon_cap],
	])
	var x := left.position.x
	var y := left.position.y
	var w := left.size.x
	var idx := int(tier.index)
	_meter(ui, th, Rect2(x, y + 279, w, 36), "魂魄底蕴", "%.0f / %.0f  ·  %s" % [value, tier.next_min,
		"下阶 " + str(SOUL.TIERS[idx + 1].name) if idx + 1 < SOUL.TIERS.size() else "魂底上限"], progress, color)
	th.txt(ui, "brush", Vector2(x, y + 353), "七阶魂境", 22, th.c("ink_title"))
	th.txt_right(ui, "body", Vector2(left.end.x, y + 351), "点选境界，查阅增益", 14, th.c("ink_muted"))
	var selected := idx if int(comp.soul_preview) < 0 else int(comp.soul_preview)
	var step := w / float(SOUL.TIERS.size())
	for i in SOUL.TIERS.size():
		var line: Dictionary = SOUL.TIERS[i]
		var area := Rect2(x + step * i, y + 372, step, 59)
		var active := selected == i
		if active or ("pointer" in ui and area.has_point(ui.pointer)):
			ui.draw_rect(area, Color(color, 0.12))
			th.corner_ticks(ui, area, color)
		var ink: Color = color if active else th.c("ink_primary" if i <= idx else "ink_muted")
		th.txt_center(ui, "bold", Rect2(area.position, Vector2(step, 33)), line.name, 14, ink)
		th.txt_center(ui, "body", Rect2(area.position + Vector2(0, 29), Vector2(step, 23)), "%d" % line.min, 14, ink)
		if idx == i:
			ui.draw_circle(area.get_center() + Vector2(0, -32), 4, th.ui_text_color("health"))
		hits.append({"id": "soul_tier:%d" % i, "rect": area, "enabled": true})
	var chosen: Dictionary = SOUL.TIERS[selected]
	var caption := "当前境界" if idx == selected else ("已达成" if selected < idx else "尚差 %d 魂" % ceili(chosen.min - value))
	th.divider(ui, x, left.end.x, y + 450)
	th.txt(ui, "bold", Vector2(x, y + 480), "%s  ·  %s" % [chosen.name, caption], 17, color)
	th.txt_right(ui, "bold", Vector2(left.end.x, y + 480), "一心%d用 · 攻击槽 %d" % [run.attack_slots_for_tier(selected), run.attack_slots_for_tier(selected)], 15, th.c("ink_title"))
	th.txt(ui, "body", Vector2(x, y + 514), "气血 +%d   ·   攻伐 +%d%%   ·   魂抗 %.0f%%   ·   魂兽 %d 只" %
		[chosen.max_hp, chosen.pct, 100 * chosen.resist, chosen.summon_cap], 15, th.c("ink_primary"))
	_draw_soul_methods(ui, th, run, hits, pages[1])


static func _draw_soul_methods(ui: CanvasItem, th, run: Object, hits: Array, page: Rect2) -> void:
	var soul: Dictionary = run.soul
	var x := page.position.x
	var y := page.position.y
	var w := page.size.x
	var imp := float(soul.impurity)
	var injured := SOUL.is_injured(soul)
	var injury := SOUL.injury_label(soul)
	var has_guts := int(run.items.get("item_ri_guts_gu", 0)) > 0
	var remaining := maxi(0, SOUL.MAX_SHOP_OPS_V2 - int(soul.shop_ops_wave))
	_title(ui, th, page, "魂魄修持", "本波尚余 %d / %d 次" % [remaining, SOUL.MAX_SHOP_OPS_V2])
	_meter(ui, th, Rect2(x, y + 61, w, 36), "杂浊", "%.0f%%  ·  吸收效率 %.0f%%" % [imp, SOUL.impurity_efficiency(imp) * 100], imp / 100, th.c("border_gold"))
	var risk := "重伤，攻伐 -%d%%" % SOUL.INJURY_DAMAGE_PENALTY if injured else "达到 %.0f%% 时重伤" % SOUL.INJURY_THRESHOLD
	_meter(ui, th, Rect2(x, y + 114, w, 36), "魂伤", injury + "  ·  " + risk, soul.injury / 100.0, th.ui_text_color("health"), injured)
	var threshold := x + w * SOUL.INJURY_THRESHOLD / 100
	ui.draw_line(Vector2(threshold, y + 136), Vector2(threshold, y + 151), th.c("ink_title"), 2)
	th.divider(ui, x, x + w, y + 170)
	var after := soul.duplicate(true)
	var nourish := SOUL.shop_nourish(after, has_guts)
	var benefit := "胆识蛊助益 · 减费增产" if has_guts else "吸收效率受杂浊影响"
	if nourish.get("upgraded", false):
		benefit = "晋入" + str(SOUL.TIERS[nourish.after_tier].name)
		var cap := int(run.attack_slots_for_tier(nourish.after_tier))
		if cap > run.attack_slot_cap():
			benefit += "  ·  开启第 %d 攻击槽" % cap
	_soul_method(ui, th, hits, page, run.gold, 195, "soul_nourish", "凝炼壮魂", SOUL.preview_nourish(soul, has_guts),
		"魂底 %.0f → %.0f   杂浊 %.0f%% → %.0f%%" % [soul.value, after.value, imp, after.impurity], benefit, not injured)
	var refined := soul.duplicate(true)
	var result := SOUL.shop_refine_impurity(refined)
	var dangerous: bool = result.ok and SOUL.is_injured(refined)
	var refine_hint := "澄魂后吸收效率 %.0f%%" % (SOUL.impurity_efficiency(refined.impurity) * 100)
	if dangerous:
		refine_hint = "澄魂将致重伤，攻伐 -%d%%" % SOUL.INJURY_DAMAGE_PENALTY
	_soul_method(ui, th, hits, page, run.gold, 277, "soul_refine", "澄魂祛杂", SOUL.preview_refine(soul),
		"杂浊 %.0f%% → %.0f%%   魂伤 %s → %s" % [imp, refined.impurity, injury, SOUL.injury_label(refined)],
		refine_hint, false, dangerous)
	var healed := soul.duplicate(true)
	SOUL.shop_soothe(healed)
	var heal_hint := "抚平魂伤"
	if injured:
		heal_hint = "安魄后仍为重伤" if SOUL.is_injured(healed) else "解除重伤，攻伐恢复 %d%%" % SOUL.INJURY_DAMAGE_PENALTY
	_soul_method(ui, th, hits, page, run.gold, 359, "soul_soothe", "养魂安魄", SOUL.preview_soothe(soul),
		"魂伤 %s → %s" % [injury, SOUL.injury_label(healed)], heal_hint, injured)
	th.divider(ui, x, x + w, y + 434)
	th.txt(ui, "bold", Vector2(x, y + 464), "本波摄魂 %d / %d  ·  %s" % [soul.wave_captures, SOUL.MAX_WAVE_CAPTURES,
		"狐仙福地双倍摄魂" if run.arena_id == "hu_immortal" else "每种魂修每波限用一次"], 15, th.c("ink_title"))
	th.draw_wrapped(ui, "body", Vector2(x, y + 495), w, "杂浊超过 30% 时吸收效率降至 75%，超过 60% 时降至 50%。澄魂会增添魂伤，重伤时须先安魄。", 14, th.c("ink_muted"), 23, 2)


static func _soul_method(ui: CanvasItem, th, hits: Array, page: Rect2, gold: int, y: int, id: String,
		name: String, quote: Dictionary, change: String, detail: String, primary: bool, warning := false) -> void:
	var enabled: bool = quote.ok and gold >= quote.price
	if not quote.ok:
		change = name
		detail = quote.reason
	elif not enabled:
		var shortfall := "还缺 %d 元石" % (quote.price - gold)
		detail = detail + " · " + shortfall if warning else shortfall
	_action(ui, th, hits, page, y, id, "%s · %d 石" % [name, quote.price], change, detail, enabled, primary, warning)
