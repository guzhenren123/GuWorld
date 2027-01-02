extends RefCounted

const RUN = preload("res://rules/brotato/run_state.gd")
const SIM = preload("res://rules/brotato/arena_sim.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const CULT = preload("res://rules/brotato/cultivation_v2.gd")
const STYLE = preload("res://app/expedition_style.gd")
const WEAPON_STATS := [
	"stat_attack_speed", "stat_range", "stat_crit_chance", "stat_lifesteal",
	"stat_percent_damage", "stat_melee_damage",
]

# The four sections follow the same reading order on both pages and keyboard (12 canon stats).
const GROUPS := [
	["体魄", "stat_max_hp", "stat_hp_regeneration", "stat_lifesteal"],
	["攻伐", "stat_percent_damage", "stat_attack_speed", "stat_crit_chance"],
	["肉身与蛊距", "stat_armor", "stat_melee_damage", "stat_range"],
	["身法与机缘", "stat_dodge", "stat_speed", "stat_luck"],
]


static func step_stat(key: String, kc: int) -> String:
	for group in GROUPS.size():
		var i: int = GROUPS[group].find(key) - 1
		if i < 0:
			continue
		if kc in [KEY_LEFT, KEY_RIGHT]:
			return GROUPS[group ^ 1][i + 1]
		var row := posmod((group / 2) * 3 + i + (-1 if kc == KEY_UP else 1), 6)
		return GROUPS[(group % 2) + (row / 3) * 2][1 + row % 3]
	return "stat_max_hp"


static func effective(stats: Dictionary, key: String) -> int:
	return int(stats.get(key.trim_prefix("stat_"), stats[key]))


static func value_text(run: Object, stats: Dictionary, key: String) -> String:
	return run.format_stat_value(key, effective(stats, key), key != "stat_max_hp")


static func draw(ui: CanvasItem, paint, game, hits: Array, body: Rect2, travel := false) -> void:
	var th = game.th
	var run = game.run
	var in_wave: bool = game.phase == game.Phase.WAVE and game.sim != null
	var temporary: Dictionary = game.sim.trait_temp_stats if in_wave else {}
	var key: String = game.study_stat
	var ledger := RUN.StatLedger.new(key)
	var stats: Dictionary = run.compute_stats(temporary, "", {}, ledger)
	var left := Rect2(body.position, Vector2((body.size.x - 36) * 0.5, body.size.y))
	var right := Rect2(Vector2(left.end.x + 36, body.position.y), left.size)
	STYLE.column_rule(ui, th, body.get_center().x, body.position.y + 9, body.end.y - 12)
	_draw_profile(ui, paint, game, Rect2(left.position, Vector2(left.size.x, 132)))
	var group_w := (left.size.x - 20) / 2
	var group_h := (left.size.y - 180) / 2
	for i in GROUPS.size():
		var start := left.position + Vector2((i % 2) * (group_w + 20), 140 + (i / 2) * group_h)
		STYLE.section(ui, th, Rect2(start, Vector2(group_w, group_h)), GROUPS[i][0], "", 22)
		var line_h := (group_h - 56) / 3.0
		for row in 3:
			var stat: String = GROUPS[i][row + 1]
			var r := Rect2(start + Vector2(0, 52 + line_h * row), Vector2(group_w, line_h - 3))
			stat_row(ui, th, hits, run, r, stats, stat, key == stat, 17, true)
	var foot := Rect2(left.position.x, left.end.y - 33, left.size.x, 32)
	var hint := "战斗已暂停，点选属性或用方向键查阅" if in_wave else "点选属性或用方向键查阅来源与实效"
	if travel and ui.touch_controls.is_active():
		hint = "点选属性查阅来源与实效"
	th.txt_center(ui, "body", foot, hint, 15, th.c("ink_muted"))
	_draw_source(ui, paint, game, right, stats, ledger)
	_draw_journey(ui, paint, game, hits, right, travel)


static func _draw_profile(ui: CanvasItem, paint, game, r: Rect2) -> void:
	var th = game.th
	var run = game.run
	STYLE.vista(ui, paint, r, run.arena.get("id", "qingmao"), STYLE.INK, 0.78)
	paint.fade(ui, r, Color(STYLE.INK, 0.12), Color(STYLE.INK, 0.86), true)
	paint.filigree(ui, r.grow(-4), STYLE.GILT, 22)
	var portrait := r.position + Vector2(69, 66)
	game.heroes.medallion(ui, run.char_def, game.heroes.current(run.char_def), portrait, 48)
	ui.draw_circle(portrait, 55, Color(STYLE.GILT, 0.85), false, 1, true)
	for side in [-1, 1]:
		STYLE.diamond(ui, portrait + Vector2(0, 55 * side), 4, STYLE.SILK)
	var name_pos := r.position + Vector2(140, 46)
	th.txt(ui, "brush", name_pos, run.char_def.name, 34, STYLE.SILK)
	var level := Rect2(r.end.x - 98, r.position.y + 17, 76, 34)
	STYLE.plaque(ui, th, level, Color(STYLE.INK, 0.7), STYLE.GILT)
	th.txt_center(ui, "bold", level, "%d 级" % run.level, 18, STYLE.GILT)
	var details := "%s  ·  %s" % [run.aptitude_label(), run.essence_stage_label()]
	th.txt(ui, "bold", name_pos + Vector2(0, 31), details, 16, STYLE.SILK)
	var xp_text := "历练  %d / %d" % [run.xp, run.xp_next]
	var xp := Rect2(name_pos + Vector2(1, 53), Vector2(r.size.x - 182 - STYLE.measure(th, "bold", xp_text, 14), 7))
	STYLE.meter(ui, th, xp, run.xp / maxf(1, run.xp_next), STYLE.GILT)
	th.txt_right(ui, "bold", r.end - Vector2(22, 24), xp_text, 14, STYLE.SILK)


static func _icon(ui: CanvasItem, paint, th, stat: String, r: Rect2) -> void:
	if paint.stat_icon(ui, stat, r):
		ui.draw_rect(r, th.c("border_gold"), false)
	else:
		STYLE.diamond(ui, r.get_center(), r.size.x * 0.25, th.c("border_gold"))
		STYLE.diamond(ui, r.get_center(), r.size.x * 0.16, th.accent_ink())


static func stat_row(ui: CanvasItem, th, hits: Array, run: Object, r: Rect2, stats: Dictionary,
		key: String, selected := false, size := 16, on_scroll := false) -> void:
	var hot: bool = "pointer" in ui and r.has_point(ui.pointer)
	if on_scroll:
		STYLE.row(ui, th, r, selected)
		_icon(ui, ui.art, th, key, Rect2(Vector2(r.position.x + 11, r.get_center().y - 17), Vector2.ONE * 34))
	elif selected or hot:
		ui.draw_rect(r, Color(th.c("accent"), 0.14 if selected else 0.08))
		if selected:
			ui.draw_rect(Rect2(r.position + Vector2(0, 5), Vector2(3, r.size.y - 10)), th.ui_text_color("health"))
	var baseline := r.get_center().y + size * 0.35
	var value := effective(stats, key)
	var tone: Color = th.ui_text_color("health") if int(stats[key]) < 0 else (th.accent_ink() if value > 0 else th.c("ink_muted"))
	th.txt(ui, "bold" if selected else "body", Vector2(r.position.x + (56 if on_scroll else 11), baseline), run.STAT_NAMES[key], size, th.c("ink_title"))
	th.txt_right(ui, "bold", Vector2(r.end.x - 10, baseline), value_text(run, stats, key), size + 1, tone)
	if not on_scroll or not (selected or hot):
		th.divider(ui, r.position.x + 6, r.end.x - 6, r.end.y, false)
	hits.append({"id": "study_stat:" + key, "rect": r, "enabled": true})


static func _draw_source(ui: CanvasItem, paint, game, r: Rect2, stats: Dictionary, ledger: RUN.StatLedger) -> void:
	var run = game.run
	var th = game.th
	var pos := r.position
	var key := ledger.key
	var value := effective(stats, key)
	var name: String = run.STAT_NAMES[key]
	var head := Rect2(pos, Vector2(r.size.x, 84))
	STYLE.plaque(ui, th, head, Color(th.c("bg_card_alt"), 0.76), Color(th.c("border_gold"), 0.66))
	_icon(ui, paint, th, key, Rect2(pos + Vector2(12, 13), Vector2.ONE * 58))
	th.txt(ui, "brush", pos + Vector2(84, 34), name, 27, th.c("ink_title"))
	th.txt_right(ui, "bold", Vector2(r.end.x - 16, pos.y + 34), value_text(run, stats, key), 26, th.accent_ink() if value >= 0 else th.ui_text_color("health"))
	var description: String = run.STAT_DETAILS[key]
	var wrap := STYLE.measure(th, "body", description, 16) > head.size.x - 96
	th.draw_wrapped(ui, "body", pos + Vector2(84, 54 if wrap else 64), head.size.x - 96, description, 16, th.c("ink_primary"), 20, 2)
	th.txt(ui, "bold", pos + Vector2(0, 111), "属性来源", 18, th.c("ink_title"))
	var caption: String = "合计 " + run.format_stat_value(key, ledger.total, key != "stat_max_hp")
	if value != ledger.total:
		caption += "  ·  %s生效 %s" % ["按上限" if value < ledger.total else "按下限", run.format_stat_value(key, value)]
	th.txt_right(ui, "bold", Vector2(r.end.x, pos.y + 111), caption, 15,
		th.ui_text_color("health") if value != ledger.total else th.c("ink_primary"))
	th.divider(ui, pos.x, r.end.x, pos.y + 122)
	# Reserve two whole rows for the four attack slots, even with every source active.
	var width := (r.size.x - 28) * 0.5
	var rows := maxi(1, ceili(ledger.sources.size() / 2.0))
	var spacing := minf(32, (r.size.y - 307 - 92 - 146) / maxi(1, rows - 1))
	var n := 0
	for source in ledger.sources:
		var delta := int(ledger.sources[source])
		var line := pos + Vector2(float(n % 2) * (width + 28), 146 + (n / 2) * spacing)
		var tone: Color = th.accent_ink() if delta > 0 else th.ui_text_color("health")
		STYLE.diamond(ui, line + Vector2(5, -5), 4, tone)
		th.txt(ui, "body", line + Vector2(16, 0), str(source), 15, th.c("ink_primary"))
		th.txt_right(ui, "bold", line + Vector2(width - 4, 0), run.format_stat_value(key, delta, true), 16, tone)
		n += 1
	if n == 0:
		th.txt(ui, "body", pos + Vector2(0, 146), "当前无加减。", 15, th.c("ink_muted"))
	var sy := pos.y + 146 + (rows - 1) * spacing + 19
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
			"stat_crit_chance":
				if float(ws.crit_chance) <= 0.0001 and ws.has("flaw_bonus_mult"):
					detail = "破绽 ×%.2f" % float(ws.flaw_bonus_mult)
				else:
					detail = "会心 %.1f%%" % (ws.crit_chance * 100)
			"stat_lifesteal": detail = "汲血 %.1f%%" % (SIM.lifesteal_chance(stats, ws) * 100)
			_: detail = "伤害 %.1f" % ws.damage
		if not run.can_activate_weapon(slot) or run.is_weapon_overcast(slot):
			var status := "强催" if run.is_weapon_overcast(slot) else "越阶"
			th.txt(ui, "bold", p, status, 13, th.ui_text_color("health"))
		else:
			paint.draw_file(ui, str(gu.get("icon", "")), p + Vector2(13, -5), Vector2.ONE * 25)
		th.txt(ui, "body", p + Vector2(33, 0), str(gu.name).get_slice("（", 0), 15, th.c("ink_primary"))
		th.txt_right(ui, "bold", p + Vector2(width - 4, 0), detail, 15, th.accent_ink())


static func _draw_journey(ui: CanvasItem, paint, game, hits: Array, r: Rect2, travel: bool) -> void:
	var th = game.th
	var run = game.run
	var cult: Dictionary = run.cult
	var main := str(cult.get("main_path", ""))
	var soul := float(run.soul.value)
	var tier := SOUL.get_tier(soul)
	var natal: Dictionary = run.natal_gu_profile()
	var path_note := "参悟可增加对应流派的心印" if travel else "可在波间选定主修流派"
	if main != "":
		path_note = "主修威能 ×%.2f   ·   共余 %d 悟道点" % [run.dao_multiplier_for(main).multiplier, run.dao_talent_total_available()]
	var x := r.position.x
	var y := r.end.y - 307
	STYLE.section(ui, th, Rect2(x, y, r.size.x, 48), "修行录")
	var data := [
		["空窍修炼", "真元 %.0f / %.0f   ·   修为 %.0f%%" % [cult.zhenyuan, cult.zuida_zhenyuan, 100.0 * cult.xiulian_current / maxf(1, cult.xiulian_target)],
			"普元 %.0f   精元 %.0f   ·   折合 %.0f 真元" % [CULT.get_normal_essence(cult), CULT.get_purified_essence(cult), CULT.get_equivalent_essence(cult)]],
		["魂魄修持", "%s   ·   魂底 %.0f   ·   攻槽 %d" % [tier.name, soul, run.attack_slot_cap()],
			"杂浊 %.0f%%   ·   魂伤 %s%s" % [run.soul.impurity, SOUL.injury_label(run.soul),
				"  重伤，攻伐 -%d%%" % SOUL.INJURY_DAMAGE_PENALTY if SOUL.is_injured(run.soul) else ""]],
		["道痕流派", "%s   ·   道痕 %d   ·   心印 %d" % [run.path_name(main) if main != "" else "主修未定", run.marks.get(main, 0), run.insight.get(main, 0)],
			path_note],
		["本命蛊", natal.name, natal.detail],
	]
	var icons := ["ui_tab_aperture", "ui_tab_soul", "ui_tab_dao", "ui_entry_emblem"]
	for i in data.size():
		var row := Vector2(x, y + 58 + i * 64)
		paint.draw_file(ui, "res://art/mod/ui/%s.png" % icons[i], row + Vector2(22, 24), Vector2.ONE * 44)
		if game.phase == game.Phase.SHOP:
			STYLE.button(ui, th, hits, "study_tab:%d" % ((i + 1) % 4), Rect2(row + Vector2(50, 2), Vector2(100, 44)), data[i][0], true, false, 16)
		else:
			th.txt(ui, "bold", row + Vector2(55, 30), data[i][0], 16, th.c("ink_title"))
		th.txt(ui, "bold", row + Vector2(165, 20), data[i][1], 15, th.c("ink_primary"))
		th.txt(ui, "body", row + Vector2(165, 43), data[i][2], 14,
			th.ui_text_color("health") if i == 1 and SOUL.is_injured(run.soul) else th.c("ink_muted"))
		if i < data.size() - 1:
			th.divider(ui, x + 164, r.end.x, row.y + 56, false)
