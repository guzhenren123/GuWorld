extends RefCounted

const RUN = preload("res://rules/brotato/run_state.gd")
const SIM = preload("res://rules/brotato/arena_sim.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const CULT = preload("res://rules/brotato/cultivation_v2.gd")
const WEAPON_STATS := [
	"stat_attack_speed", "stat_range", "stat_crit_chance", "stat_lifesteal",
	"stat_percent_damage", "stat_melee_damage", "stat_ranged_damage", "stat_elemental_damage", "stat_engineering",
]

# The four sections follow the same reading order on both pages and keyboard.
const GROUPS := [
	["体魄", "stat_max_hp", "stat_hp_regeneration", "stat_lifesteal", "stat_armor"],
	["攻伐", "stat_percent_damage", "stat_attack_speed", "stat_crit_chance", "stat_range"],
	["蛊术", "stat_melee_damage", "stat_ranged_damage", "stat_elemental_damage", "stat_engineering"],
	["身法与机缘", "stat_dodge", "stat_speed", "stat_luck", "stat_harvesting"],
]


static func step_stat(key: String, kc: int) -> String:
	for group in GROUPS.size():
		var i: int = GROUPS[group].find(key) - 1
		if i < 0:
			continue
		if kc in [KEY_LEFT, KEY_RIGHT]:
			return GROUPS[group ^ 1][i + 1]
		var row := posmod((group / 2) * 4 + i + (-1 if kc == KEY_UP else 1), 8)
		return GROUPS[(group % 2) + (row / 4) * 2][1 + row % 4]
	return "stat_max_hp"


static func effective(stats: Dictionary, key: String) -> int:
	return int(stats.get(key.trim_prefix("stat_"), stats[key]))


static func value_text(run: Object, stats: Dictionary, key: String) -> String:
	return run.format_stat_value(key, effective(stats, key), key != "stat_max_hp")


static func draw(ui: CanvasItem, paint, game, vp: Vector2) -> void:
	var th = game.th
	var run = game.run
	var in_wave: bool = game.phase == game.Phase.WAVE and game.sim != null
	var temporary: Dictionary = game.sim.trait_temp_stats if in_wave else {}
	var key: String = game.study_stat
	var ledger := RUN.StatLedger.new(key)
	var stats: Dictionary = run.compute_stats(temporary, "", {}, ledger)
	var bounds := Rect2(Vector2.ZERO, vp).grow(-22 if th.is_mcs() else -80)
	var book: Dictionary = th.draw_book_folio(ui, bounds)
	var left: Rect2 = book.left.grow_individual(-12, 0, -12, -4)
	var right: Rect2 = book.right.grow_individual(-12, 0, -12, -4)
	var portrait := left.position + Vector2(55, 47)
	game.heroes.face(ui, run.char_def, game.heroes.current(run.char_def), portrait, Vector2.ONE * 76)
	th.draw_portrait_ring(ui, portrait, 102)
	var name_pos := left.position + Vector2(126, 34)
	th.txt(ui, "brush", name_pos, run.char_def.name, 30, th.c("ink_title"))
	th.txt_right(ui, "bold", Vector2(left.end.x - 6, name_pos.y), "第 %d 波 · %d 级" % [run.wave, run.level], 15, th.c("ink_primary"))
	th.txt(ui, "body", name_pos + Vector2(0, 31), "%s  ·  %s" % [run.aptitude_label(), run.essence_stage_label()], 15, th.c("ink_primary"))
	var xp := Rect2(name_pos + Vector2(0, 49), Vector2(left.size.x - 246, 7))
	th.bar(ui, xp, run.xp / maxf(1, run.xp_next), th.c("accent"))
	th.txt_right(ui, "body", Vector2(left.end.x - 6, xp.end.y + 2), "历练  %d / %d" % [run.xp, run.xp_next], 13, th.c("ink_muted"))
	th.divider(ui, left.position.x, left.end.x, left.position.y + 128)
	var group_w := (left.size.x - 32) / 2
	var group_h := (left.size.y - 177) / 2
	for i in GROUPS.size():
		var start := left.position + Vector2((i % 2) * (group_w + 32), 140 + (i / 2) * group_h)
		th.txt(ui, "brush", start + Vector2(6, 24), GROUPS[i][0], 21, th.c("ink_title"))
		var line_h := (group_h - 46) / 4.0
		for row in 4:
			var stat: String = GROUPS[i][row + 1]
			var r := Rect2(start + Vector2(0, 34 + line_h * row), Vector2(group_w, line_h - 2))
			stat_row(ui, th, game.hits, run, r, stats, stat, key == stat)
	var foot := Rect2(left.position.x, left.end.y - 33, left.size.x, 32)
	th.txt_center(ui, "body", foot, "战斗已暂停，点选属性或用方向键查阅" if in_wave else "点选属性或用方向键查阅来源与实效", 14, th.c("ink_muted"))
	_draw_source(ui, paint, game, right, stats, ledger)
	_draw_journey(ui, game, right)


static func stat_row(ui: CanvasItem, th, hits: Array, run: Object, r: Rect2, stats: Dictionary,
		key: String, selected := false, size := 16) -> void:
	var hot: bool = "pointer" in ui and r.has_point(ui.pointer)
	if selected or hot:
		ui.draw_rect(r, Color(th.c("accent"), 0.14 if selected else 0.08))
		if selected:
			ui.draw_rect(Rect2(r.position + Vector2(0, 5), Vector2(3, r.size.y - 10)), th.ui_text_color("health"))
	var baseline := r.get_center().y + size * 0.35
	var value := effective(stats, key)
	var tone: Color = th.ui_text_color("health") if int(stats[key]) < 0 else (th.accent_ink() if value > 0 else th.c("ink_muted"))
	th.txt(ui, "bold" if selected else "body", Vector2(r.position.x + 11, baseline), run.STAT_NAMES[key], size, th.c("ink_title"))
	th.txt_right(ui, "bold", Vector2(r.end.x - 10, baseline), value_text(run, stats, key), size + 1, tone)
	th.divider(ui, r.position.x + 6, r.end.x - 6, r.end.y, false)
	hits.append({"id": "study_stat:" + key, "rect": r, "enabled": true})


static func _draw_source(ui: CanvasItem, paint, game, r: Rect2, stats: Dictionary, ledger: RUN.StatLedger) -> void:
	var run = game.run
	var th = game.th
	var pos := r.position
	var key := ledger.key
	var value := effective(stats, key)
	var name: String = run.STAT_NAMES[key]
	th.txt(ui, "brush", pos + Vector2(0, 35), name, 30, th.c("ink_title"))
	th.txt(ui, "bold", pos + Vector2(146, 35), value_text(run, stats, key), 26, th.accent_ink() if value >= 0 else th.ui_text_color("health"))
	th.seal_btn(ui, game.hits, "study_close", Rect2(r.end.x - 116, pos.y, 116, 42), "合卷 [Esc]", true, 15)
	th.txt(ui, "body", pos + Vector2(0, 66), run.STAT_DETAILS[key], 16, th.c("ink_primary"))
	th.txt(ui, "bold", pos + Vector2(0, 101), "属性来源", 17, th.c("ink_title"))
	var caption: String = "合计 " + run.format_stat_value(key, ledger.total, key != "stat_max_hp")
	if value != ledger.total:
		caption += "  ·  %s生效 %s" % ["按上限" if value < ledger.total else "按下限", run.format_stat_value(key, value)]
	th.txt_right(ui, "bold", Vector2(r.end.x, pos.y + 101), caption, 15,
		th.ui_text_color("health") if value != ledger.total else th.c("ink_primary"))
	th.divider(ui, pos.x, r.end.x, pos.y + 112)
	# Reserve two whole rows for the four attack slots, even with every source active.
	var width := (r.size.x - 28) * 0.5
	var rows := maxi(1, ceili(ledger.sources.size() / 2.0))
	var spacing := minf(30, (r.size.y - 307 - 92 - 134) / maxi(1, rows - 1))
	var n := 0
	for source in ledger.sources:
		var delta := int(ledger.sources[source])
		var line := pos + Vector2(float(n % 2) * (width + 28), 134 + (n / 2) * spacing)
		var tone: Color = th.accent_ink() if delta > 0 else th.ui_text_color("health")
		ui.draw_circle(line + Vector2(4, -5), 3, tone, true, -1, true)
		th.txt(ui, "body", line + Vector2(16, 0), str(source), 15, th.c("ink_primary"))
		th.txt_right(ui, "bold", line + Vector2(width - 4, 0), run.format_stat_value(key, delta, true), 16, tone)
		n += 1
	if n == 0:
		th.txt(ui, "body", pos + Vector2(0, 134), "当前无加减。", 15, th.c("ink_muted"))
	var sy := pos.y + 134 + (rows - 1) * spacing + 19
	th.divider(ui, pos.x, r.end.x, sy, false)
	if key in WEAPON_STATS:
		_draw_weapons(ui, paint, game, Vector2(pos.x, sy + 25), width, stats, key)
	else:
		var hint := _personal_effect(game, stats, key)
		if hint != "":
			th.txt(ui, "bold", Vector2(pos.x, sy + 32), hint, 16, th.accent_ink())


static func _personal_effect(game, stats: Dictionary, key: String) -> String:
	match key:
		"stat_max_hp":
			if game.phase == game.Phase.WAVE and game.sim != null:
				return "当前气血  %.0f / %d" % [game.sim.hp, stats.max_hp]
		"stat_speed": return "基础移速  %.1f / 秒" % stats.move_speed
		"stat_armor": return "仅计护身，承受原伤害的 %.1f%%" % (100 * SIM.armor_damage_multiplier(stats))
		"stat_dodge": return "避伤几率上限 65%"
		"stat_harvesting": return "战中拾取半径  %.1f" % SIM.pickup_radius(stats)
		"stat_hp_regeneration":
			var rate := SIM.hp_regen_rate(stats)
			return "每 %.2f 秒回复 1 点气血" % (SIM.HP_REGEN_TICK / rate) if rate > 0 else "生机回转大于 0 时开始回血"
		"stat_luck":
			if game.run.cult.zhuanshu < 5:
				return "当前灌注效率  %.1f%%" % (100 * CULT.get_breakthrough_efficiency(game.run.cult, stats.luck))
	return ""


static func _draw_weapons(ui: CanvasItem, paint, game, start: Vector2, width: float, stats: Dictionary, key: String) -> void:
	var run = game.run
	var th = game.th
	var slots: Array = run.find_role_slots("attack")
	if slots.is_empty():
		th.txt(ui, "body", start, "尚未装备攻击蛊", 15, th.c("ink_muted"))
	for i in slots.size():
		var slot: int = slots[i]
		var p := start + Vector2((i % 2) * (width + 28), (i / 2) * 33)
		var ws: Dictionary = run.effective_weapon_stats(slot, stats)
		var gu: Dictionary = run.defs.weapons_by_id[run.weapons[slot].id]
		var detail: String
		match key:
			"stat_attack_speed": detail = "间隔 %.2f 秒" % ws.cooldown
			"stat_range": detail = "射程 %.0f" % ws.range
			"stat_crit_chance": detail = "会心 %.1f%%" % (ws.crit_chance * 100)
			"stat_lifesteal": detail = "汲血 %.1f%%" % (SIM.lifesteal_chance(stats, ws) * 100)
			_: detail = "伤害 %.1f" % ws.damage
		if not run.can_activate_weapon(slot) or run.is_weapon_overcast(slot):
			var status := "强催" if run.is_weapon_overcast(slot) else "越阶"
			th.txt(ui, "bold", p, status, 13, th.ui_text_color("health"))
		else:
			paint.draw_file(ui, str(gu.get("icon", "")), p + Vector2(13, -5), Vector2.ONE * 25)
		th.txt(ui, "body", p + Vector2(33, 0), str(gu.name).get_slice("（", 0), 15, th.c("ink_primary"))
		th.txt_right(ui, "bold", p + Vector2(width - 4, 0), detail, 15, th.accent_ink())


static func _draw_journey(ui: CanvasItem, game, r: Rect2) -> void:
	var th = game.th
	var run = game.run
	var cult: Dictionary = run.cult
	var main := str(cult.get("main_path", ""))
	var soul := float(run.soul.value)
	var tier := SOUL.get_tier(soul)
	var natal: Dictionary = run.natal_gu_profile()
	var x := r.position.x
	var y := r.end.y - 307
	th.divider(ui, x, r.end.x, y)
	th.txt(ui, "brush", Vector2(x, y + 35), "修行录", 24, th.c("ink_title"))
	th.txt_right(ui, "body", Vector2(r.end.x, y + 33), "元石  %d" % run.gold, 16, th.ui_text_color("gold"))
	var data := [
		["空窍修炼", "真元 %.0f / %.0f   ·   修为 %.0f%%" % [cult.zhenyuan, cult.zuida_zhenyuan, 100.0 * cult.xiulian_current / maxf(1, cult.xiulian_target)],
			"普元 %.0f   精元 %.0f   ·   折合 %.0f 真元" % [CULT.get_normal_essence(cult), CULT.get_purified_essence(cult), CULT.get_equivalent_essence(cult)]],
		["魂魄修持", "%s   ·   魂底 %.0f   ·   攻槽 %d" % [tier.name, soul, run.attack_slot_cap()],
			"杂浊 %.0f%%   ·   魂伤 %s%s" % [run.soul.impurity, SOUL.injury_label(run.soul),
				"  重伤，攻伐 -%d%%" % SOUL.INJURY_DAMAGE_PENALTY if SOUL.is_injured(run.soul) else ""]],
		["道痕流派", "%s   ·   道痕 %d   ·   心印 %d" % [run.path_name(main) if main != "" else "主修未定", run.marks.get(main, 0), run.insight.get(main, 0)],
			"主修威能 ×%.2f   ·   共余 %d 悟道点" % [run.dao_multiplier_for(main).multiplier, run.dao_talent_total_available()] if main != "" else "可在波间选定主修流派"],
		["本命蛊", natal.name, natal.detail],
	]
	for i in data.size():
		var row := Vector2(x, y + 50 + i * 65)
		if game.phase == game.Phase.SHOP:
			th.tab_btn(ui, game.hits, "study_tab:%d" % ((i + 1) % 4), Rect2(row + Vector2(0, 4), Vector2(118, 40)), data[i][0], false, true, 14)
		else:
			th.txt(ui, "bold", row + Vector2(6, 30), data[i][0], 16, th.c("ink_title"))
		th.txt(ui, "bold", row + Vector2(135, 20), data[i][1], 15, th.c("ink_primary"))
		th.txt(ui, "body", row + Vector2(135, 43), data[i][2], 14,
			th.ui_text_color("health") if i == 1 and SOUL.is_injured(run.soul) else th.c("ink_muted"))
