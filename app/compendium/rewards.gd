extends RefCounted

const CULT = preload("res://rules/brotato/cultivation_v2.gd")
const SIM = preload("res://rules/brotato/arena_sim.gd")
const GU_VFX = preload("res://rules/brotato/gu_vfx_atlas.gd")
const TALENT = preload("res://rules/brotato/dao_talent_tree.gd")
const BOOK = preload("res://app/compendium/character_book.gd")


static func pick_action(run: Object, index: int) -> String:
	if index < 0:
		return ""
	if run.pending_levelups > 0:
		return "lvl_pick:%d" % index if index < run.levelup_choices.size() else ""
	if run.insight_pending_levels > 0:
		return "ins_pick:" + str(run.insight_offers[index]) if index < run.insight_offers.size() else ""
	if run.pending_perk_pick:
		var available := CULT.available_perk_ids(run.cult)
		return "perk_pick:" + available[index] if index < available.size() else ""
	return ""


static func draw(ui: CanvasItem, paint, th, run: Object, hits: Array, vp: Vector2) -> void:
	th.backdrop(ui, vp)
	var stats_pick: bool = run.pending_levelups > 0
	if not stats_pick and run.insight_pending_levels <= 0:
		draw_perks(ui, th, run, hits, vp, true)
		return
	var title := "修行心得" if stats_pick else "流派机缘"
	var count := int(run.levelup_choices.size() if stats_pick else run.insight_offers.size())
	var remaining := int(run.pending_levelups if stats_pick else run.insight_pending_levels)
	var center := vp.x / 2
	th.txt_center(ui, "brush", Rect2(0, 26, vp.x, 50), title, 36, th.c("ink_title"))
	th.divider(ui, center - 310, center + 310, 83)
	th.txt_center(ui, "body", Rect2(0, 92, vp.x, 27),
		"第 %d 波  ·  择一参悟  ·  尚余 %d 次" % [run.wave, remaining], 16, th.c("ink_primary"))
	var stats: Dictionary = run.compute_stats()
	var cell := minf(384.0, (vp.x - 40) / maxi(1, count))
	var origin := (vp.x - cell * count) * 0.5
	for i in count:
		var x := origin + cell * i
		var offset := 0 if i > 0 and i < count - 1 else 18
		var scroll := Rect2(x, 99 + offset, cell, 523)
		if not th.is_mcs():
			scroll = scroll.grow_individual(-10, -56, -10, -42)
		var body: Rect2 = th.draw_scroll_v(ui, scroll)
		if stats_pick:
			_draw_stat(ui, th, run, hits, body, stats, i)
		else:
			_draw_insight(ui, paint, th, run, hits, body, i)
	var strip := Rect2(86, vp.y - 141, vp.x - 172, 108)
	ui.draw_rect(strip, Color(th.c("bg_card"), 0.93))
	th.divider(ui, strip.position.x, strip.end.x, strip.position.y)
	th.divider(ui, strip.position.x, strip.end.x, strip.end.y)
	var p := strip.position + Vector2(24, 0)
	var path := str(run.cult.get("main_path", ""))
	var path_label := "主修未定" if path == "" else "主修 %s  ·  道痕 %d  ·  心印 %d" % [run.path_name(path), run.marks.get(path, 0), run.insight.get(path, 0)]
	th.txt(ui, "brush", p + Vector2(0, 41), "%s  ·  %d 级" % [run.char_def.name, run.level], 24, th.c("ink_title"))
	th.txt(ui, "body", p + Vector2(0, 78), run.essence_stage_label(), 16, th.c("ink_primary"))
	th.txt(ui, "bold", p + Vector2(288, 39), path_label, 16, th.accent_ink())
	th.txt(ui, "body", p + Vector2(288, 78), "本命蛊  %s   ·   元石 %d" % [run.natal_gu_profile().name, run.gold], 15, th.c("ink_primary"))
	if not stats_pick:
		th.tab_btn(ui, hits, "ins_pick:skip", Rect2(strip.end.x - 388, p.y + 31, 163, 46), "跳过本次", false, true, 15)
	else:
		th.txt_right(ui, "body", Vector2(strip.end.x - 232, p.y + 60), "待参悟流派 %d 次" % run.insight_pending_levels, 15, th.c("ink_muted"))
	th.tab_btn(ui, hits, "shop_stats", Rect2(strip.end.x - 206, p.y + 31, 177, 46), "蛊师属性 [P]", false, true, 16)


static func _draw_stat(ui: CanvasItem, th, run: Object, hits: Array, rect: Rect2, stats: Dictionary, i: int) -> void:
	var choice: Dictionary = run.levelup_choices[i]
	var key := str(choice.stat)
	var tier := clampi(int(choice.tier), 0, 3)
	var after: Dictionary = run.compute_stats({}, "", choice)
	var current := BOOK.effective(stats, key)
	var result := BOOK.effective(after, key)
	var w := rect.size.x
	var pos := rect.position
	var cx := rect.get_center().x
	var accent: Color = th.ui_text_color("health") if tier > 1 else th.accent_ink()
	th.pill(ui, Rect2(cx - 36, pos.y + 2, 72, 24), ["小悟", "领会", "深悟", "顿悟"][tier], run.defs.TIER_COLORS[tier], 13)
	th.txt_center(ui, "brush", Rect2(pos + Vector2(0, 38), Vector2(w, 36)), choice.title, 27, th.c("ink_title"))
	th.divider(ui, pos.x + 17, rect.end.x - 17, pos.y + 89)
	th.txt_center(ui, "bold", Rect2(pos + Vector2(0, 103), Vector2(w, 26)), run.stat_gain_text(key, choice.value), 19, accent)
	th.txt_center(ui, "bold", Rect2(pos + Vector2(0, 142), Vector2(w, 30)),
		"%s  →  %s" % [run.format_stat_value(key, current), run.format_stat_value(key, result)], 20, th.c("ink_primary"))
	th.draw_wrapped(ui, "body", pos + Vector2(7, 202), w - 14, run.STAT_DETAILS[key], 14, th.c("ink_primary"), 21, 2)
	var effect := _impact(run, stats, after, key, int(choice.value))
	th.txt_center(ui, "bold", Rect2(pos.x, rect.end.y - 105, w, 22), effect, 13, th.ui_text_color("health") if current == result else th.accent_ink())
	var action := "study_stat:" + key
	th.quiet_btn(ui, hits, action, Rect2(cx - 74, rect.end.y - 80, 148, 27), "查看属性来源", false, true, false, 13)
	th.seal_btn(ui, hits, pick_action(run, i), Rect2(cx - 79, rect.end.y - 47, 158, 43), "参悟  [%d]" % (i + 1), true, 16)


static func _impact(run: Object, stats: Dictionary, after: Dictionary, key: String, gain: int) -> String:
	var delta := BOOK.effective(after, key) - BOOK.effective(stats, key)
	if delta != gain:
		return "本次生效 " + run.format_stat_value(key, delta, true) if delta != 0 else "本次生效值不变"
	match key:
		"stat_speed":
			return "移速 %.0f → %.0f" % [stats.move_speed, after.move_speed]
		"stat_armor":
			return "承伤 %.1f%% → %.1f%%" % [100 * SIM.armor_damage_multiplier(stats), 100 * SIM.armor_damage_multiplier(after)]
		"stat_hp_regeneration":
			var rate := SIM.hp_regen_rate(after)
			return "每 %.2f 秒回复 1 点气血" % (SIM.HP_REGEN_TICK / rate) if rate > 0 else "尚不能自行回血"
		"stat_harvesting":
			return "拾取半径 %.0f → %.0f" % [SIM.pickup_radius(stats), SIM.pickup_radius(after)]
		"stat_luck":
			if run.cult.zhuanshu < 5:
				return "灌注效率 %.1f%% → %.1f%%" % [100 * CULT.get_breakthrough_efficiency(run.cult, stats.luck), 100 * CULT.get_breakthrough_efficiency(run.cult, after.luck)]
	if key not in BOOK.WEAPON_STATS:
		return ""
	var tested := false
	for slot in run.find_role_slots("attack"):
		if not run.can_activate_weapon(slot):
			continue
		var original: Dictionary = run.effective_weapon_stats(slot, stats)
		var next: Dictionary = run.effective_weapon_stats(slot, after)
		var name := str(run.defs.weapons_by_id[run.weapons[slot].id].name).get_slice("（", 0)
		if not is_equal_approx(original.damage, next.damage):
			return "%s 伤害 +%.1f" % [name, next.damage - original.damage]
		if not is_equal_approx(original.cooldown, next.cooldown):
			return "%s 间隔 -%.2f 秒" % [name, original.cooldown - next.cooldown]
		if not is_equal_approx(original.range, next.range):
			return "%s 射程 +%.1f" % [name, next.range - original.range]
		if not is_equal_approx(original.crit_chance, next.crit_chance):
			return "%s 会心 +%.1f%%" % [name, (next.crit_chance - original.crit_chance) * 100]
		var flaw := float(next.get("flaw_bonus_mult", 1.0)) - float(original.get("flaw_bonus_mult", 1.0))
		if not is_zero_approx(flaw):
			return "%s 破绽 %+.0f%%" % [name, flaw * 100.0]
		var steal := SIM.lifesteal_chance(after, next) - SIM.lifesteal_chance(stats, original)
		if not is_zero_approx(steal):
			return "%s 汲血 +%.1f%%" % [name, 100 * steal]
		tested = true
	return "当前可用攻蛊数值不变" if tested else "当前无可用攻蛊"


static func _draw_insight(ui: CanvasItem, paint, th, run: Object, hits: Array, rect: Rect2, i: int) -> void:
	var path := str(run.insight_offers[i])
	var preview: Dictionary = run.preview_level_insight(path)
	var marks := int(run.marks.get(path, 0))
	var points := TALENT.earned_points_for_marks(marks + int(preview.marks_gain)) - TALENT.earned_points_for_marks(marks)
	var color: Color = run.path_color(path)
	var pos := rect.position
	var w := rect.size.x
	var cx := rect.get_center().x
	var icon := Rect2(cx - 32, pos.y, 64, 64)
	th.draw_jade_slot(ui, icon)
	paint.draw_vfx(ui, GU_VFX.resolve_path_proj(path), GU_VFX.SHEET_FRAMES, icon.get_center(), Vector2.ONE * 43)
	var main := " · 主修" if path == run.cult.get("main_path", "") else ""
	th.txt_center(ui, "brush", Rect2(pos + Vector2(0, 69), Vector2(w, 34)), run.path_name(path) + main, 26, th.c("ink_title"))
	th.txt_center(ui, "bold", Rect2(pos + Vector2(0, 110), Vector2(w, 25)), "心印 %d → %d    道痕 +%d" % [preview.current, preview.after, preview.marks_gain], 16, th.readable_accent(color))
	var bar := Rect2(pos + Vector2(12, 146), Vector2(w - 24, 8))
	th.bar(ui, bar, preview.after / 100.0, color)
	for step in [0.25, 0.5, 0.75]:
		ui.draw_rect(Rect2(bar.position + Vector2(step * bar.size.x, -2), Vector2(1, 12)), th.c("ink_muted"))
	var threshold := int(preview.milestone)
	var caption := "心印圆满"
	if threshold > 0:
		var table: Dictionary = run.defs.paths.get("milestones", {}).get(path, {})
		var desc := str(table.get(str(threshold), table.get(threshold, "")))
		caption = "开启 %d 心印质变" % threshold if preview.unlocks_milestone else "距 %d 心印质变还差 %d" % [threshold, threshold - preview.after]
		th.draw_wrapped(ui, "body", pos + Vector2(12, 214), w - 24, desc, 14, th.c("ink_primary"), 19, 3)
	th.txt_center(ui, "bold", Rect2(pos + Vector2(0, 169), Vector2(w, 22)), caption, 15, th.ui_text_color("health") if preview.unlocks_milestone else th.c("ink_primary"))
	th.txt_center(ui, "bold", Rect2(pos.x, rect.end.y - 85, w, 23), "新增 %d 悟道点" % points if points else "已有 %d 悟道点可用" % run.dao_talent_points_available(path), 14, th.accent_ink())
	th.seal_btn(ui, hits, pick_action(run, i), Rect2(cx - 84, rect.end.y - 47, 168, 43), "参悟  [%d]" % (i + 1), true, 16)


static func draw_perks(ui: CanvasItem, th, run: Object, hits: Array, vp: Vector2, picking: bool) -> void:
	var book: Dictionary = th.draw_book_folio(ui, Rect2(Vector2.ZERO, vp).grow(-22 if th.is_mcs() else -80))
	var left: Rect2 = book.left.grow(-10)
	var right: Rect2 = book.right.grow(-10)
	th.txt(ui, "brush", left.position + Vector2(0, 34), "破境天赋", 30, th.c("ink_title"))
	th.txt(ui, "body", left.position + Vector2(0, 68), "破境已成，择一刻入空窍。" if picking else "每破一转，可从尚未获得的天赋中选取一项。", 16, th.c("ink_primary"))
	th.txt(ui, "bold", right.position + Vector2(0, 32), run.essence_stage_label(), 18, th.accent_ink())
	th.txt(ui, "body", right.position + Vector2(0, 66), "已刻入 %d 项" % run.cult.get("perks", []).size(), 15, th.c("ink_primary"))
	if picking:
		th.tab_btn(ui, hits, "shop_stats", Rect2(right.end.x - 145, right.position.y + 8, 145, 44), "蛊师属性 [P]", false, true, 15)
	else:
		th.seal_btn(ui, hits, "study_close", Rect2(right.end.x - 136, right.position.y + 8, 136, 44), "合卷 [Esc]", true, 15)
	var available := CULT.available_perk_ids(run.cult)
	for i in CULT.BREAKTHROUGH_PERK_ORDER.size():
		var key := CULT.BREAKTHROUGH_PERK_ORDER[i]
		var perk: Dictionary = CULT.BREAKTHROUGH_PERKS[key]
		var page := left if i < 4 else right
		var row := (page.size.y - 90) / 4
		var p := page.position + Vector2(0, 92 + (i % 4) * row)
		var index := available.find(key)
		th.divider(ui, p.x, page.end.x, p.y)
		th.txt(ui, "brush", p + Vector2(0, 39), perk.title, 23, th.c("ink_title"))
		th.draw_wrapped(ui, "body", p + Vector2(0, 73), page.size.x - 4, perk.desc, 16, th.c("ink_primary"), 24, 2)
		if picking and index >= 0:
			th.seal_btn(ui, hits, "perk_pick:" + key, Rect2(page.end.x - 128, p.y + 13, 128, 40), "刻入 [%d]" % (index + 1), true, 15)
		else:
			th.txt_right(ui, "bold", Vector2(page.end.x, p.y + 37), "已刻入" if index < 0 else "未习得", 15, th.accent_ink() if index < 0 else th.c("ink_muted"))
