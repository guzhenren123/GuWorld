extends RefCounted

const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")
const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const DAO = preload("res://rules/brotato/dao_traits.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")


static func _draw_cultivation_glance(game, ui: CanvasItem, r: Rect2) -> void:
	var th = game.th
	var run = game.run
	var cult: Dictionary = run.cult
	var st: Dictionary = run.compute_stats()
	var essence := float(cult.get("zhenyuan", 0.0))
	var capacity := maxf(1.0, float(cult.get("zuida_zhenyuan", 440.0)))
	var purified := CULT_V2.get_purified_essence(cult)
	var progress := clampf(float(cult.get("xiulian_current", 0.0)) / maxf(1.0, float(cult.get("xiulian_target", 340.0))), 0.0, 1.0)
	var bc_entries: Array = run.body_cultivation_entries()
	var bc_detail := "气血 %d · 体魄 %d · 力量 %d" % [int(st.get("max_hp", 15)), int(st.get("armor", 0)), int(st.get("melee_damage", 0))]
	if not bc_entries.is_empty():
		var parts := PackedStringArray()
		for e in bc_entries:
			parts.append("%s %s" % [str(e["label"]), str(e["bonus"])])
		bc_detail = " · ".join(parts)
	var s_tier: Dictionary = SOUL.get_tier(float(run.soul.get("value", 10.0)))
	var s_idx := int(s_tier.get("index", 0))
	var atk_slots := 4 if s_idx >= 5 else (3 if s_idx >= 3 else (2 if s_idx >= 1 else 1))
	var path := str(cult.get("main_path", ""))
	var luck_val := int(st.get("luck", 0))
	var dao_mode_lbl := "硬核" if str(run.dao_mode) == "hardcore" else "休闲"
	var path_status := "未定主修"
	var path_detail := "%s(%+d) · %s道途" % [run.luck_tier_label(luck_val), luck_val, dao_mode_lbl]
	if not path.is_empty():
		var p_info: Dictionary = CULT_V2.get_proficiency_info(cult, path)
		path_status = "%s · %s" % [run.path_name(path), str(p_info.get("name", "无"))]
		path_detail = "道痕 %d · %s(%+d) · %s" % [int(run.marks.get(path, 0)), run.luck_tier_label(luck_val), luck_val, dao_mode_lbl]
	var entries := [
		["肉身淬体", "血%d · 魄%d · 力%d" % [int(st.get("max_hp", 15)), int(st.get("armor", 0)), int(st.get("melee_damage", 0))], bc_detail],
		["空窍元海", "%.0f / %.0f" % [essence, capacity], ("精元 %.0f · " % purified if purified > 0.0 else "") + "%s · 修为 %.0f%%" % [run.essence_stage_label(), progress * 100.0]],
		["魂魄底蕴", "%s · 一心%d用" % [str(s_tier.get("name", "常人魂")), atk_slots], "攻%d槽 · 魂伤 %.0f%% · 杂浊 %.0f%%" % [atk_slots, float(run.soul.get("injury", 0.0)), float(run.soul.get("impurity", 0.0))]],
		["道途与气运", path_status, path_detail],
	]
	var w := (r.size.x - 24.0) * 0.25
	for i in range(entries.size()):
		var entry: Array = entries[i]
		var cell := Rect2(r.position + Vector2(float(i) * (w + 8), 0), Vector2(w, r.size.y))
		th.panel(ui, cell, "bg_card", "border_warm", 1.0)
		th.txt(ui, "bold", cell.position + Vector2(12, 19), str(entry[0]), 12, th.c("ink_muted"))
		th.txt(ui, "bold", cell.position + Vector2(12, 39), str(entry[1]), 14, th.c("ink_title"))
		if not str(entry[2]).is_empty():
			th.txt(ui, "ui", cell.position + Vector2(12, 60), th.fit_line(th.font("ui"), str(entry[2]), 12, w - 24), 12, th.c("ink_muted"))
		if i == 1:
			th.bar(ui, Rect2(cell.position + Vector2(12, cell.size.y - 11), Vector2(w - 24, 4)),
				essence / capacity, run.essence_color())


static func draw_levelup(game, ui: CanvasItem, paint, vp: Vector2) -> void:
	var th = game.th
	var run = game.run
	th.backdrop(ui, vp)
	var box := Rect2(44, 28, vp.x - 88, vp.y - 56)
	if int(run.pending_levelups) > 0:
		_draw_growth(game, ui, paint, box)
	elif int(run.insight_pending_levels) > 0:
		_draw_insights(game, ui, paint, box)
	elif bool(run.pending_perk_pick):
		_draw_perks(game, ui, paint, box)


# The whole illustrated card accepts input. Keep one focus target per choice.
static func _choice(ui, game, rect: Rect2, id: String, text: String) -> void:
	var th = game.th
	var hot: bool = th._highlighted(ui, id, rect)
	var action := Rect2(rect.position.x + 20, rect.end.y - 63, rect.size.x - 40, 44)
	th.plaque(ui, action, Color("a33921" if hot else "10564e"), Color("dbb776"), true)
	th.txt_center(ui, "ui_bold", action, text, 16, Color("ffefd3"))
	if hot:
		ui.draw_rect(rect, th.c("accent"), false, 3.0)
	game.hits.append({"id": id, "rect": rect, "enabled": true})


static func _draw_growth(game, ui, paint, box: Rect2) -> void:
	var th = game.th
	var run = game.run
	var st: Dictionary = run.compute_stats()
	var count := maxi(1, run.levelup_choices.size())
	var cw := (box.size.x - 16 * (count - 1)) / count
	var colors: Array = run.defs.TIER_COLORS
	th.txt_center(ui, "brush", Rect2(box.position, Vector2(box.size.x, 46)),
		"修行心得 · 择一参悟", 34, th.c("ink_title"))
	th.txt_center(ui, "ui_bold", Rect2(box.position + Vector2(0, 48), Vector2(box.size.x, 24)),
		"尚余 %d 次     ·     点选下方卡片或按数字键 1 至 %d" % [run.pending_levelups, count], 14, th.c("accent"))
	for i in run.levelup_choices.size():
		var c: Dictionary = run.levelup_choices[i]
		var tile := Rect2(box.position + Vector2(i * (cw + 16), 92), Vector2(cw, 399))
		var tier := clampi(int(c.get("tier", 0)), 0, 3)
		var tint: Color = colors[tier] if tier < colors.size() else th.c("accent")
		var stat := str(c.get("stat", ""))
		var value := int(st.get(stat, 0))
		var bonus := int(c.get("value", 0))
		th.panel(ui, tile, "bg_card", "border_gold", 1.5)
		var scene := Rect2(tile.position + Vector2(5, 5), Vector2(cw - 10, 157))
		ui.draw_rect(scene, Color("021e20"))
		var square := Rect2(scene.get_center() - Vector2(78, 78), Vector2(156, 156))
		if not paint.stat_icon(ui, stat, square):
			th.txt_center(ui, "brush", square, str(run.STAT_NAMES.get(stat, c.title)).left(1), 72, Color("efd39c"))
		paint.fade(ui, scene, Color(tint, 0.13), Color(tint, 0.0))
		ui.draw_line(Vector2(scene.position.x, scene.end.y), scene.end, tint, 3)
		var tag := Rect2(tile.position + Vector2(14, 15), Vector2(52, 26))
		th.plaque(ui, tag, Color("102728ea"), tint)
		th.txt_center(ui, "ui_bold", tag, ["小悟", "领会", "深悟", "顿悟"][tier], 13, tint.lightened(0.44))
		th.txt_center(ui, "brush", Rect2(tile.position + Vector2(5, 175), Vector2(cw - 10, 36)), str(c.title), 26, th.c("ink_title"))
		th.txt_center(ui, "ui_bold", Rect2(tile.position + Vector2(10, 219), Vector2(cw - 20, 30)),
			run.stat_gain_text(stat, bonus), 21, th.c("accent"))
		th.txt_center(ui, "ui", Rect2(tile.position + Vector2(10, 256), Vector2(cw - 20, 22)),
			"%s   →   %s" % [run.format_stat_value(stat, value), run.format_stat_value(stat, value + bonus)], 16, th.c("ink_primary"))
		var note := str(run.STAT_DETAILS.get(stat, ""))
		if th.font("ui").get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x <= cw - 26:
			th.txt_center(ui, "ui", Rect2(tile.position + Vector2(12, 288), Vector2(cw - 24, 26)), note, 13, th.c("ink_muted"))
		else:
			th.draw_wrapped(ui, "ui", tile.position + Vector2(15, 299), cw - 30, note, 13, th.c("ink_muted"), 18, 2)
		_choice(ui, game, tile, "lvl_pick:%d" % i, "参悟   [%d]" % (i + 1))

	var strip := Rect2(box.position + Vector2(0, 514), Vector2(box.size.x, box.size.y - 514))
	th.panel(ui, strip, "bg_sidebar", "border_warm", 1.2)
	th.txt(ui, "bold", strip.position + Vector2(18, 28), "蛊师本领", 17, th.c("ink_title"))
	var column := (strip.size.x - 36) * 0.25
	for i in run.CANON_STAT_ORDER.size():
		var key: String = run.CANON_STAT_ORDER[i]
		var v := int(st.get(key, 0))
		var pos := strip.position + Vector2(19 + (i % 4) * column, 56 + (i >> 2) * 25)
		var ink: Color = th.c("accent") if v > 0 else (th.ui_text_color("health") if v < 0 else th.c("ink_primary"))
		th.txt(ui, "ui", pos, str(run.STAT_NAMES[key]), 14, th.c("ink_muted"))
		th.txt(ui, "ui_bold", pos + Vector2(129, 0), run.format_stat_value(key, v, true), 14, ink)
	_draw_cultivation_glance(game, ui, Rect2(strip.position + Vector2(16, 128), Vector2(strip.size.x - 32, 86)))


static func _draw_insights(game, ui, paint, box: Rect2) -> void:
	var th = game.th
	var run = game.run
	th.landscape_band(ui, paint, Rect2(box.position, Vector2(box.size.x, 90)), "sancha",
		"流派机缘", "择一道参悟，尚余 %d 次。" % run.insight_pending_levels)
	var count := maxi(1, run.insight_offers.size())
	var cw := (box.size.x - (count - 1) * 20) / count
	for i in run.insight_offers.size():
		var path := str(run.insight_offers[i])
		var tone: Color = run.path_color(path)
		var tile := Rect2(box.position + Vector2(i * (cw + 20), 112), Vector2(cw, 434))
		th.panel(ui, tile, "bg_card", "border_gold", 1.5)
		var head := Rect2(tile.position + Vector2(5, 5), Vector2(cw - 10, 122))
		ui.draw_rect(head, Color("102d30"))
		paint.fade(ui, head, Color(tone, 0.30), Color(tone, 0.02))
		ui.draw_arc(head.get_center(), 49, 0, TAU, 64, tone, 1.2, true)
		paint.path_icon(ui, path, head.get_center(), 82)
		var offer: Dictionary = run.preview_level_insight(path)
		var after := int(offer.after)
		var next := int(offer.milestone)
		var unlocks := bool(offer.unlocks_milestone)
		th.txt_center(ui, "brush", Rect2(tile.position + Vector2(0, 142), Vector2(cw, 36)),
			"%s道心印" % run.path_name(path).trim_suffix("道"), 27, th.c("ink_title"))
		th.txt_center(ui, "ui_bold", Rect2(tile.position + Vector2(0, 185), Vector2(cw, 24)),
			"心印 +%d    ·    道痕 +%d" % [int(offer.insight_gain), int(offer.marks_gain)], 17, th.readable_accent(tone))
		th.bar(ui, Rect2(tile.position + Vector2(24, 224), Vector2(cw - 48, 7)), float(after) / 100.0, tone)
		th.txt_center(ui, "ui", Rect2(tile.position + Vector2(0, 237), Vector2(cw, 23)),
			"心印 %d   →   %d / 100" % [int(offer.current), after], 14, th.c("ink_primary"))
		var progress_text := "心印圆满"
		if next > 0:
			var milestones: Dictionary = run.defs.paths.get("milestones", {}).get(path, {})
			var desc := "%d 心印质变    %s" % [next, str(milestones.get(str(next), milestones.get(next, "")))]
			th.draw_wrapped(ui, "ui", tile.position + Vector2(24, 284), cw - 48, desc, 14, th.c("ink_primary"), 19, 3)
			progress_text = "本次开启 %d 心印质变" % next if unlocks else "距质变还差 %d 心印" % (next - after)
		th.txt_center(ui, "ui_bold", Rect2(tile.position + Vector2(0, 337), Vector2(cw, 22)),
			progress_text, 14, th.c("accent") if unlocks else th.c("ink_muted"))
		_choice(ui, game, tile, "ins_pick:" + path, "参悟此道")

	var foot := Rect2(box.position + Vector2(0, 566), Vector2(box.size.x, 92))
	th.panel(ui, foot, "bg_card", "border_warm", 1.2)
	th.txt(ui, "ui_bold", foot.position + Vector2(20, 29), "当前主修与已修流派心印", 15, th.c("ink_title"))
	var shown := 0
	for pid in run.all_path_ids():
		var iv := int(run.insight.get(str(pid), 0))
		if iv <= 0 or shown >= 8:
			continue
		var pr := Rect2(foot.position + Vector2(20 + shown * 144, 41), Vector2(134, 33))
		th.panel(ui, pr, "bg_sidebar", "accent" if str(pid) == str(run.cult.get("main_path", "")) else "border_warm", 1.3)
		th.txt_center(ui, "bold", pr, "%s %d/100" % [run.path_name(str(pid)), iv], 13, th.c("ink_primary"))
		shown += 1
	if shown == 0:
		th.txt(ui, "ui", foot.position + Vector2(21, 63), "尚未参悟流派", 14, th.c("ink_muted"))
	th.tab_btn(ui, game.hits, "ins_pick:skip", Rect2(box.get_center().x - 115, box.end.y - 56, 230, 43), "本次跳过参悟", false, true, 15)


static func _draw_perks(game, ui, paint, box: Rect2) -> void:
	var th = game.th
	var available := CULT_V2.available_perk_ids(game.run.cult)
	th.landscape_band(ui, paint, Rect2(box.position, Vector2(box.size.x, 138)), "hu_immortal", "破转大典", "选择一项空窍破境天赋。")
	var cw := (box.size.x - 48.0) / 4.0
	for i in available.size():
		var id := str(available[i])
		var perk: Dictionary = CULT_V2.BREAKTHROUGH_PERKS[id]
		var tile := Rect2(box.position + Vector2((i % 4) * (cw + 16), 162 + (i >> 2) * 265), Vector2(cw, 248))
		th.panel(ui, tile, "bg_card", "border_gold", 1.5)
		th.txt(ui, "brush", tile.position + Vector2(19, 53), str(perk.title), 23, th.c("ink_title"))
		th.divider(ui, tile.position.x + 20, tile.end.x - 20, tile.position.y + 71, false)
		th.draw_wrapped(ui, "ui", tile.position + Vector2(20, 99), cw - 40, str(perk.desc), 15, th.c("ink_primary"), 22, 4)
		_choice(ui, game, tile, "perk_pick:" + id, "刻入空窍")


static func draw_end(game, ui: CanvasItem, paint, vp: Vector2) -> void:
	var th = game.th
	var run = game.run
	var sim = game.sim
	var hits: Array = game.hits

	var won: bool = int(game.phase) == int(game.Phase.VICTORY)
	var result_title := "大功告成 · 傲立于世" if won else "身死道消"
	if not won and sim != null and bool(sim.aperture_ruptured):
		result_title = "空窍崩毁 · 身死道消"
	var caption := "守擂战报     /     %s    ·    %s" % [run.char_def.name, run.arena.name]
	var box: Rect2 = th.result_scene(ui, paint, vp, won, caption, result_title)
	var stats_cards := [
		["镇守战场", str(run.arena.get("name", "")), "%s · 第 %d / %d 波" % [DIFFICULTY.profile(run.difficulty_id)["name"], run.wave, run.max_waves]],
		["空窍境界", CULT_V2.essence_stage_label(run.cult), run.aptitude_label()],
		["沙场战绩", "击杀 %d 敌" % run.kills_total, "持有元石 %d" % run.gold],
		["魂魄底蕴", str(SOUL.get_tier(float(run.soul.get("value", 10.0)))["name"]), "已领悟杀招 %d 式" % run.killer_moves.size()]
	]
	var cw := (box.size.x - 12.0) * 0.5
	for i in stats_cards.size():
		var sc: Array = stats_cards[i]
		var sr := Rect2(box.position + Vector2((i % 2) * (cw + 12), (i >> 1) * 112), Vector2(cw, 100))
		th.plaque(ui, sr, Color("0a2429e9"), Color("d9bb806a"))
		th.txt(ui, "ui", sr.position + Vector2(20, 24), str(sc[0]), 13, Color("dfca9f"))
		th.txt(ui, "bold", sr.position + Vector2(20, 56), str(sc[1]), 22, Color("fff3d4"))
		th.txt(ui, "ui", sr.position + Vector2(20, 82), str(sc[2]), 14, Color("c5e5da"))
	var meta_box := Rect2(box.position + Vector2(0, 232), Vector2(box.size.x, 205))
	th.panel(ui, meta_box, "bg_card", "border_gold", 1.5)
	th.txt(ui, "brush", meta_box.position + Vector2(22, 37), "蛊界志", 24, th.c("ink_title"))
	th.txt(ui, "ui", meta_box.position + Vector2(120, 35), "本局收获与解锁记录", 14, th.c("ink_muted"))
	th.divider(ui, meta_box.position.x + 22, meta_box.end.x - 22, meta_box.position.y + 51, false)
	var rep: Dictionary = game.last_run_meta_report
	var line1 := ""
	var line2 := ""
	var line3 := ""
	if not rep.is_empty():
		var parts1 := PackedStringArray()
		for a in rep.get("new_achievements", []):
			parts1.append("「%s」" % str(a.get("name", "")))
		line1 = ("新达成成就：" + "、".join(parts1)) if not parts1.is_empty() else "本局未新增成就"
		var parts2 := PackedStringArray()
		for u in rep.get("new_unlocks", []):
			parts2.append(str(u))
		line2 = ("新解锁内容：" + "、".join(parts2)) if not parts2.is_empty() else "当前进度：成就 %d/%d · 蛊虫图鉴 %d/%d" % [
			game.meta.achievement_count(), game.meta.ACHIEVEMENTS.size(), game.meta.gu_codex_count(), game.defs.weapons.size()]
		var parts3 := PackedStringArray()
		if not (rep.get("new_gu", []) as Array).is_empty():
			parts3.append("新收录蛊虫 +%d" % (rep["new_gu"] as Array).size())
		if not (rep.get("new_km", []) as Array).is_empty():
			parts3.append("新收录杀招 +%d" % (rep["new_km"] as Array).size())
		if not (rep.get("new_physiques", []) as Array).is_empty():
			parts3.append("新收录十绝体 +%d" % (rep["new_physiques"] as Array).size())
		for rec_s in rep.get("new_records", []):
			parts3.append("新纪录：" + str(rec_s))
		line3 = " · ".join(parts3) if not parts3.is_empty() else "总战绩：出征 %d 局 · 通关 %d 局 · 累计击杀 %d" % [
			int(game.meta.stats["runs_played"]), int(game.meta.stats["runs_won"]), int(game.meta.stats["total_kills"])]
	else:
		line1 = "累计出征 %d 局 · 通关 %d 局 · 累计斩敌 %d" % [
			int(game.meta.stats["runs_played"]), int(game.meta.stats["runs_won"]), int(game.meta.stats["total_kills"])]
		line2 = "成就 %d / %d · 蛊虫图鉴 %d / %d · 杀招 %d / %d" % [
			game.meta.achievement_count(), game.meta.ACHIEVEMENTS.size(), game.meta.gu_codex_count(),
			game.defs.weapons.size(), game.meta.km_codex_count(), game.defs.killer_moves.size()]
		line3 = "当前佩戴称号：" + (str(game.meta.equipped_title) if not str(game.meta.equipped_title).is_empty() else "未佩戴")
	var lines := [line1, line2, line3]
	var colors := [th.accent_ink(), th.c("ink_primary"), th.c("ink_muted")]
	for i in lines.size():
		th.draw_wrapped(ui, "ui_bold" if i == 0 else "ui", meta_box.position + Vector2(22, 78 + 46 * i),
			meta_box.size.x - 44, lines[i], 14, colors[i], 19.0, 2)
	var ids := ["restart", "bt_hub", "open_meta", "shop_stats", "back_title"]
	var labels := ["重整旗鼓", "青茅大厅", "查看蛊界志", "蛊师属性 [P]", "返回标题"]
	var bw := (box.size.x - 12.0 * (ids.size() - 1)) / float(ids.size())
	for i in ids.size():
		var button := Rect2(box.position.x + i * (bw + 12.0), box.end.y - 52, bw, 52)
		th.btn(ui, hits, ids[i], button, labels[i], false, true, i == 0, 15)
