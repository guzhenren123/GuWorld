extends RefCounted

const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")
const CULT_V2 = preload("res://rules/brotato/cultivation_v2.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const EXTREME_ART = preload("res://app/extreme_art.gd")


static func draw_setup(game, ui: CanvasItem, paint, vp: Vector2) -> void:
	var th = game.th
	var defs = game.defs
	var heroes = game.heroes
	var hits: Array = game.hits
	var setup_char: int = int(game.setup_char)
	var setup_arena: int = int(game.setup_arena)

	th.backdrop(ui, vp)
	var mcs: bool = th.is_mcs()
	if not mcs:
		var outer := Rect2(14, 10, vp.x - 28, vp.y - 20)
		th.panel(ui, outer, "bg_card", "border_gold", 1.0)
		th.frame(ui, outer)

	th.txt(ui, "brush", Vector2(30, 44), "蛊真人 · 蛊界出征台", 28, th.c("ink_title"))
	if mcs:
		th.tab_btn(ui, hits, "bt_hub", Rect2(vp.x - 708, 18, 96, 34), "青茅大厅", false, true, 12)
		th.tab_btn(ui, hits, "open_meta", Rect2(vp.x - 604, 18, 92, 34), "蛊界志 [G]", false, true, 12)
		th.tab_btn(ui, hits, "bt_gallery", Rect2(vp.x - 504, 18, 112, 34), "蛊师列传 [H]", false, true, 12)
		th.tab_btn(ui, hits, "open_settings", Rect2(vp.x - 384, 18, 76, 34), "设置", false, true, 12)
		th.tab_btn(ui, hits, "open_theme", Rect2(vp.x - 302, 18, 76, 34), "配色", false, true, 12)
		th.tab_btn(ui, hits, "open_help", Rect2(vp.x - 220, 18, 76, 34), "教程", false, true, 12)
		th.tab_btn(ui, hits, "back_title", Rect2(vp.x - 138, 18, 104, 34), "返回标题", false, true, 12)
	else:
		th.btn(ui, hits, "bt_hub", Rect2(vp.x - 702, 20, 96, 32), "青茅大厅", false, true, false, 13)
		th.btn(ui, hits, "open_meta", Rect2(vp.x - 598, 20, 92, 32), "蛊界志 [G]", false, true, false, 13)
		th.btn(ui, hits, "bt_gallery", Rect2(vp.x - 498, 20, 106, 32), "蛊师列传 [H]", false, true, false, 13)
		th.btn(ui, hits, "open_settings", Rect2(vp.x - 384, 20, 74, 32), "设置", false, true, false, 13)
		th.btn(ui, hits, "open_theme", Rect2(vp.x - 302, 20, 74, 32), "配色", false, true, false, 13)
		th.btn(ui, hits, "open_help", Rect2(vp.x - 220, 20, 74, 32), "教程", false, true, false, 13)
		th.btn(ui, hits, "back_title", Rect2(vp.x - 138, 20, 102, 32), "返回标题", false, true, false, 13)
	th.divider(ui, 30.0, vp.x - 30.0, 78.0)

	# 1. Character Cards (Top Row — preserves exact hitboxes for tests/heroes.gd!)
	var cy := 88.0
	var ch_w := (vp.x - 60.0 - 32.0) / 3.0
	var ch_accents := [Color("2b7862") if mcs else Color("6ce6cd"), Color("2e6f99") if mcs else Color("7fd8ff"), Color("9e6b2b") if mcs else Color("e8b85a")]
	for i in range(defs.characters.size()):
		var c: Dictionary = defs.characters[i]
		var r := Rect2(30.0 + float(i) * (ch_w + 16.0), cy, ch_w, 172.0)
		var sel := (i == setup_char)
		var acc_c: Color = ch_accents[i % ch_accents.size()]
		var form: Dictionary = heroes.current(c)
		if mcs:
			var fill_a := 0.92 if sel else 0.72
			var bgc: Color = th.c("bg_card")
			ui.draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0.20, 0.15, 0.08, 0.12 if sel else 0.07), true)
			ui.draw_rect(r, Color(bgc.r, bgc.g, bgc.b, fill_a), true)
			ui.draw_rect(Rect2(r.position.x, r.position.y, 4.0, r.size.y), th.c("cinnabar") if sel else Color(acc_c, 0.55), true)
			ui.draw_line(r.position + Vector2(4, 0.5), Vector2(r.end.x, r.position.y + 0.5), Color(th.c("border_gold"), 0.75 if sel else 0.35), 1.2)
			ui.draw_line(Vector2(r.position.x + 4, r.end.y - 0.5), r.end - Vector2(0, 0.5), Color(th.c("border_gold"), 0.75 if sel else 0.35), 1.2)
			var pctr := r.position + Vector2(46, 44)
			heroes.face(ui, c, form, pctr, Vector2(46, 46))
			th.draw_portrait_ring(ui, pctr, 68.0)
			th.txt(ui, "brush", r.position + Vector2(92, 39), str(c.get("name", "")), 22, th.c("cinnabar") if sel else th.c("ink_title"))
			th.txt(ui, "bold", r.position + Vector2(92, 60), "%s · %s" % [str(form.get("label", "初始")), str(c.get("physique_name", "")).split("（")[0]], 12, acc_c)
			th.draw_wrapped(ui, "body", r.position + Vector2(18, 106), r.size.x - 34, str(c.get("bio", c.get("description", ""))), 11, th.c("ink_primary"), 15.5, 4)
			hits.append({"id": "set_ch:%d" % i, "rect": r, "enabled": true})
			th.btn(ui, hits, "bt_change:%d" % i, Rect2(r.position.x + r.size.x - 86, r.position.y + 10, 74, 24), "换形貌", sel, true, false, 11)
		else:
			th.panel(ui, r, "bg_card_alt" if sel else "bg_sidebar", "accent" if sel else "border_warm", 2.0 if sel else 1.2)
			ui.draw_rect(Rect2(r.position.x + 1, r.position.y + 1, r.size.x - 2, 3.5), acc_c if sel else Color(acc_c, 0.48), true)
			if sel:
				th.corner_ticks(ui, r, th.c("border_gold"), 8.0)
			var fp := Rect2(r.position + Vector2(14, 16), Vector2(68, 68))
			th.panel(ui, fp, "bg_card", "border_gold" if sel else "border_warm", 1.3)
			heroes.face(ui, c, form, fp.get_center(), Vector2(62, 62))
			th.txt(ui, "brush", r.position + Vector2(94, 38), str(c.get("name", "")), 22, th.c("ink_title"))
			th.txt(ui, "bold", r.position + Vector2(94, 60), "%s · %s" % [str(form.get("label", "初始")), str(c.get("physique_name", "")).split("（")[0]], 12, th.readable_accent(acc_c))
			th.draw_wrapped(ui, "body", r.position + Vector2(16, 100), r.size.x - 32, str(c.get("bio", c.get("description", ""))), 11, th.c("ink_primary"), 16.0, 4)
			hits.append({"id": "set_ch:%d" % i, "rect": r, "enabled": true})
			th.btn(ui, hits, "bt_change:%d" % i, Rect2(r.position.x + r.size.x - 86, r.position.y + 10, 74, 24), "换形貌", false, true, false, 11)

	# 2. Starting Weapon Row — Octagonal Jade Medallion Slots in Mi Chang Sheng mode!
	var sel_ch: Dictionary = defs.characters[setup_char]
	var sel_cid := str(sel_ch.get("id", ""))
	var meta = game.meta
	var sws: Array = game._starting_weapons_for(sel_ch)
	var setup_weapon: int = clampi(int(game.setup_weapon), 0, maxi(0, sws.size() - 1))
	game.setup_weapon = setup_weapon
	if paint.enabled:
		game._prepare_battle_art(paint, defs.arenas[setup_arena], sel_ch)
		game._prepare_gu(paint, str(sws[setup_weapon]))
	th.txt(ui, "brush", Vector2(34, 306), "起手主战蛊", 18, th.c("ink_title"))
	var sw_gap := 8.0 if sws.size() > 5 else 12.0
	var sw_x0 := 146.0
	var sw_avail := vp.x - sw_x0 - 34.0
	var sw_w := minf(242.0, (sw_avail - float(maxi(0, sws.size() - 1)) * sw_gap) / float(maxi(1, sws.size())))
	var sw_compact := sws.size() > 5
	for wi in range(sws.size()):
		var wid := str(sws[wi])
		var wd: Dictionary = defs.weapons_by_id.get(wid, {})
		var wpath := str(wd.get("path", ""))
		var wp_col := Color.html(str(defs.paths.get("colors", {}).get(wpath, "#2b7862")))
		var wr := Rect2(sw_x0 + float(wi) * (sw_w + sw_gap), 272.0, sw_w, 60.0)
		var is_s := (wi == setup_weapon)
		var w_unlocked: bool = meta.is_starting_weapon_unlocked(sel_cid, wid)
		var fighting := "近战" if str(wd.get("kind", "")) == "melee" else "远程"
		match wid:
			"weapon_ri_thunder_shield": fighting = "护体"
			"weapon_ri_moon_blade": fighting = "右键连斩"
			"weapon_ri_white_boar_gu": fighting = "近战淬体"
			"weapon_ri_ice_blade": fighting = "周身旋扫"
			"weapon_ri_sword_gu": fighting = "近斩远御"
			"weapon_ri_flying_sword": fighting = "定点弧斩"
			"weapon_ri_blade_gu": fighting = "周身横扫"
		var sub_txt := ("%s·%s" % [str(defs.paths.get("names", {}).get(wpath, "")), fighting]) if w_unlocked else "未解锁 · 点击查看"
		var icon_sz := 44.0 if sw_compact else 56.0
		var tx_off := 48.0 if sw_compact else 64.0
		if mcs:
			var j_r := Rect2(wr.position + Vector2(2, (60.0 - icon_sz) * 0.5), Vector2(icon_sz, icon_sz))
			if is_s and w_unlocked:
				ui.draw_rect(Rect2(wr.position + Vector2(24, 10), Vector2(wr.size.x - 28, 40)), Color(0.96, 0.93, 0.85, 0.85), true)
				ui.draw_line(wr.position + Vector2(tx_off - 4.0, 50), Vector2(wr.end.x - 6, wr.position.y + 50), th.c("cinnabar"), 1.6)
			th.draw_jade_slot(ui, j_r, Color(1.06, 1.05, 1.0, 1.0) if (is_s and w_unlocked) else Color(0.66, 0.64, 0.60, 0.72 if not w_unlocked else 0.92))
			paint.draw_file(ui, str(wd.get("icon", "")), j_r.get_center(), Vector2.ONE * (28.0 if sw_compact else 34.0),
				Color.WHITE if w_unlocked else Color(0.28, 0.28, 0.28, 0.65))
			th.txt(ui, "bold", wr.position + Vector2(tx_off, 27), str(wd.get("name", wid)).split("（")[0].split("(")[0], 13 if sw_compact else 14,
				(th.c("cinnabar") if is_s else th.c("ink_title")) if w_unlocked else th.c("ink_muted"))
			th.txt(ui, "body", wr.position + Vector2(tx_off, 45), sub_txt, 10 if sw_compact else 11,
				th.readable_accent(wp_col) if w_unlocked else th.c("ink_muted"))
			hits.append({"id": "set_wp:%d" % wi, "rect": wr, "enabled": true})
		else:
			th.panel(ui, wr, "bg_card_alt" if (is_s and w_unlocked) else "bg_sidebar", "accent" if (is_s and w_unlocked) else "border_warm", 2.0 if (is_s and w_unlocked) else 1.1)
			ui.draw_rect(Rect2(wr.position.x + 1, wr.position.y + 1, 3.5, wr.size.y - 2), wp_col if w_unlocked else Color(0.4, 0.4, 0.4, 0.5), true)
			var wic := Rect2(wr.position + Vector2(8, 11), Vector2(36, 36))
			ui.draw_rect(wic, th.c("bg_card"), true)
			ui.draw_rect(wic, Color(wp_col, 0.72 if w_unlocked else 0.30), false, 1.0)
			paint.draw_file(ui, str(wd.get("icon", "")), wic.get_center(), Vector2(30, 30), Color.WHITE if w_unlocked else Color(0.28, 0.28, 0.28, 0.60))
			th.txt(ui, "bold", wr.position + Vector2(48, 27), str(wd.get("name", wid)).split("（")[0].split("(")[0], 12 if sw_compact else 13, th.c("ink_title") if w_unlocked else th.c("ink_muted"))
			th.txt(ui, "body", wr.position + Vector2(48, 45), sub_txt, 10, th.readable_accent(wp_col) if w_unlocked else th.c("ink_muted"))
			hits.append({"id": "set_wp:%d" % wi, "rect": wr, "enabled": true})

	# 3. Seven Canonical Arenas Grid + Vertical Hanging Scroll Briefing Card
	th.txt(ui, "brush", Vector2(34, 360), "七大原著秘境战场", 18, th.c("ink_title"))
	th.txt(ui, "body", Vector2(194, 358), "各具专属首领、奇遇事件与道痕精材掉落", 12, th.c("ink_muted"))
	var right_w := 376.0 if mcs else 352.0
	var aw := (vp.x - right_w - 92.0 - 36.0) / 4.0
	for ai in range(defs.arenas.size()):
		var a: Dictionary = defs.arenas[ai]
		var aid_str := str(a.get("id", ""))
		var col := ai % 4
		var row := int(ai / 4)
		var ar := Rect2(34.0 + float(col) * (aw + 12.0), 374.0 + float(row) * 168.0, aw, 154.0)
		var is_s := (ai == setup_arena)
		var a_unlocked: bool = meta.is_arena_unlocked(aid_str)
		var hi_diff: String = meta.arena_highest_diff_label(aid_str)
		if mcs:
			var lift_a := -4.0 if (is_s and a_unlocked) else 0.0
			var dr := Rect2(ar.position + Vector2(0, lift_a), ar.size)
			ui.draw_rect(Rect2(dr.position + Vector2(2, 4), dr.size), Color(0.18, 0.14, 0.08, 0.16 if is_s else 0.09), true)
			ui.draw_rect(dr, Color(0.96, 0.93, 0.86, 0.92 if (is_s and a_unlocked) else (0.82 if a_unlocked else 0.65)), true)
			var img_r := Rect2(dr.position.x + 6, dr.position.y + 6, dr.size.x - 12, 78)
			paint.scene(ui, str(a.get("ground_art", "")), img_r, Color.WHITE if a_unlocked else Color(0.45, 0.45, 0.45, 0.78))
			if not a_unlocked:
				ui.draw_rect(img_r, Color(0.08, 0.08, 0.09, 0.56), true)
				th.txt_center(ui, "bold", img_r, "未解锁", 15, Color("f3d7a1"))
			elif not hi_diff.is_empty():
				th.pill(ui, Rect2(img_r.end.x - 62, img_r.position.y + 4, 58, 18), "✓ " + hi_diff, th.c("cinnabar"), 10)
			ui.draw_rect(img_r, th.c("cinnabar") if (is_s and a_unlocked) else th.c("border_gold"), false, 1.5 if is_s else 1.0)
			ui.draw_rect(dr, th.c("cinnabar") if (is_s and a_unlocked) else Color(th.c("border_gold"), 0.55), false, 1.6 if is_s else 1.0)
			th.txt(ui, "bold", dr.position + Vector2(10, 104), str(a.get("name", "")), 14, (th.c("cinnabar") if is_s else th.c("ink_title")) if a_unlocked else th.c("ink_muted"))
			if a_unlocked:
				th.txt(ui, "body", dr.position + Vector2(10, 123), "首领：%s" % str(a.get("boss", "")), 11, th.c("accent"))
				th.txt(ui, "body", dr.position + Vector2(10, 141), "奇遇：%s" % str(a.get("event_title", "")), 11, th.c("ink_muted"))
			else:
				th.draw_wrapped(ui, "body", dr.position + Vector2(10, 122), dr.size.x - 20, meta.arena_lock_hint(aid_str), 10, th.c("ink_muted"), 13.0, 2)
			hits.append({"id": "set_ar:%d" % ai, "rect": ar, "enabled": true})
		else:
			th.panel(ui, ar, "bg_card_alt" if (is_s and a_unlocked) else "bg_sidebar", "accent" if (is_s and a_unlocked) else "border_warm", 2.2 if (is_s and a_unlocked) else 1.1)
			var img_r := Rect2(ar.position.x + 8, ar.position.y + 8, ar.size.x - 16, 74)
			paint.draw_file(ui, str(a.get("ground_art", "")), img_r.get_center(), img_r.size, Color.WHITE if a_unlocked else Color(0.45, 0.45, 0.45, 0.78))
			if not a_unlocked:
				ui.draw_rect(img_r, Color(0.05, 0.06, 0.07, 0.58), true)
				th.txt_center(ui, "bold", img_r, "未解锁", 15, Color("f3d7a1"))
			elif not hi_diff.is_empty():
				th.pill(ui, Rect2(img_r.end.x - 62, img_r.position.y + 4, 58, 18), "✓ " + hi_diff, th.c("accent"), 10)
			ui.draw_rect(img_r, th.c("border_gold") if (is_s and a_unlocked) else th.c("border_warm"), false, 1.1)
			ui.draw_rect(Rect2(ar.position.x + 8, ar.position.y + 84, ar.size.x - 16, 64), th.c("bg_card"), true)
			th.txt(ui, "bold", ar.position + Vector2(13, 102), str(a.get("name", "")), 14, th.c("ink_title") if a_unlocked else th.c("ink_muted"))
			if a_unlocked:
				th.txt(ui, "body", ar.position + Vector2(13, 121), "首领：%s" % str(a.get("boss", "")), 11, th.c("accent"))
				th.txt(ui, "body", ar.position + Vector2(13, 139), "奇遇：%s" % str(a.get("event_title", "")), 11, th.c("ink_muted"))
			else:
				th.draw_wrapped(ui, "body", ar.position + Vector2(13, 121), ar.size.x - 26, meta.arena_lock_hint(aid_str), 10, th.c("ink_muted"), 13.0, 2)
			if is_s and a_unlocked:
				th.corner_ticks(ui, ar, th.c("border_gold"), 7.0)
			hits.append({"id": "set_ar:%d" % ai, "rect": ar, "enabled": true})

	_draw_difficulty_picker(game, ui, Rect2(34.0, 705.0, aw * 4.0 + 36.0, 74.0))

	# Right Selected Arena Briefing — Hanging Scroll in Mi Chang Sheng mode!
	var sel_a: Dictionary = defs.arenas[setup_arena]
	if mcs:
		var br_outer := Rect2(vp.x - right_w - 20.0, 324.0, right_w + 6.0, vp.y - 332.0)
		var inn: Rect2 = th.draw_scroll_v(ui, br_outer)
		var b_img := Rect2(inn.position.x + 6, inn.position.y + 2, inn.size.x - 12, 84)
		paint.scene(ui, str(sel_a.get("ground_art", "")), b_img)
		ui.draw_rect(b_img, th.c("border_gold"), false, 1.2)
		th.txt_center(ui, "brush", Rect2(inn.position.x, b_img.end.y + 6, inn.size.x, 30), str(sel_a.get("name", "")), 22, th.c("ink_title"))
		th.divider(ui, inn.position.x + 12, inn.end.x - 12, b_img.end.y + 38, true)
		th.draw_wrapped(ui, "body", Vector2(inn.position.x + 8, b_img.end.y + 54), inn.size.x - 16, str(sel_a.get("description", "")) + "\n【奇遇】" + str(sel_a.get("event_hint", "")), 11, th.c("ink_primary"), 15.5, 6)
		_draw_arena_materials(game, ui, paint, sel_a, Vector2(inn.position.x + 8, inn.end.y - 84))
		th.seal_btn(ui, hits, "start_run", Rect2(inn.position.x + 10, inn.end.y - 52, inn.size.x - 20, 46), "踏入仙途 · 第1波 [Enter]", true, 15)
	else:
		var br := Rect2(vp.x - right_w - 34.0, 372.0, right_w, vp.y - 404.0)
		th.panel(ui, br, "bg_sidebar", "border_gold", 1.3)
		th.frame(ui, br)
		var b_img := Rect2(br.position.x + 16, br.position.y + 16, br.size.x - 32, 114)
		paint.draw_file(ui, str(sel_a.get("ground_art", "")), b_img.get_center(), b_img.size)
		ui.draw_rect(b_img, th.c("border_gold"), false, 1.3)
		th.txt(ui, "brush", br.position + Vector2(18, 160), str(sel_a.get("name", "")), 24, th.c("ink_title"))
		th.divider(ui, br.position.x + 18, br.end.x - 18, br.position.y + 168, false)
		th.draw_wrapped(ui, "body", br.position + Vector2(18, 186), br.size.x - 36, str(sel_a.get("description", "")) + "\n\n【独特奇遇】" + str(sel_a.get("event_hint", "")), 12, th.c("ink_primary"), 17.0, 7)
		_draw_arena_materials(game, ui, paint, sel_a, Vector2(br.position.x + 18, br.end.y - 112))
		th.btn(ui, hits, "start_run", Rect2(br.position.x + 18, br.position.y + br.size.y - 68, br.size.x - 36, 48), "踏入仙途 · 开始第1波 [Enter]", true, true, true, 16)


static func _draw_difficulty_picker(game, ui: CanvasItem, area: Rect2) -> void:
	var th = game.th
	var hits: Array = game.hits
	var setup_difficulty: String = str(game.setup_difficulty)
	th.panel(ui, area, "bg_card", "border_warm", 1.0)
	th.txt(ui, "ui_bold", area.position + Vector2(12, 24), "难度", 15, th.c("ink_title"))
	var gap := 7.0
	var width := (area.size.x - 80.0 - gap * 3.0) / 4.0
	for i in range(DIFFICULTY.ORDER.size()):
		var id: String = DIFFICULTY.ORDER[i]
		var profile: Dictionary = DIFFICULTY.profile(id)
		var d_unlocked: bool = game.meta.is_difficulty_unlocked(id)
		var active := id == setup_difficulty and d_unlocked
		var button := Rect2(area.position + Vector2(68.0 + i * (width + gap), 5.0), Vector2(width, 28))
		var label := "%s [%d]" % [profile["name"], i + 1] if d_unlocked else "未解 · %s" % str(profile["name"])
		th.quiet_btn(ui, hits, "set_difficulty:" + id, button, label, active, true, false, 13 if d_unlocked else 12)
		if active:
			ui.draw_rect(Rect2(button.position + Vector2(2, button.size.y - 2), Vector2(button.size.x - 4, 2)),
				th.readable_accent(profile["color"]))
	var selected: Dictionary = DIFFICULTY.profile(setup_difficulty)
	var factors := "相对标准  ·  敌人生命 %d%%  ·  首领生命 %d%%  ·  伤害 %d%%  ·  移速 %d%%  ·  出怪频率 %d%%  ·  随机精英率 %d%%" % [
		roundi(float(selected["enemy_hp"]) * 100), roundi(float(selected["boss_hp"]) * 100),
		roundi(float(selected["damage"]) * 100), roundi(float(selected["move_speed"]) * 100),
		roundi(float(selected["spawn_rate"]) * 100), roundi(float(selected["elite_rate"]) * 100)]
	th.txt(ui, "ui", area.position + Vector2(12, 50), factors, 12, th.c("ink_primary"))
	var resources := "出招频率 %d%%  ·  十绝窍压增长 %d%%  ·  高转抽取 ×%.2f  ·  初始 %d 元石  ·  每波额外 %d 元石" % [
		roundi(float(selected["attack_rate"]) * 100), roundi(float(selected["pressure_gain"]) * 100),
		selected["shop_high_tier"], selected["opening_gold"], selected["wave_gold_bonus"]]
	th.txt(ui, "ui", area.position + Vector2(12, 67), resources, 12, th.c("ink_muted"))
	var dao_mode: String = str(game.setup_dao_mode)
	var mw := 92.0
	var mx: float = area.end.x - mw * 2.0 - 18.0
	var my: float = area.position.y + 42.0
	th.quiet_btn(ui, hits, "set_dao_mode:casual", Rect2(mx, my, mw, 26), "休闲道途", dao_mode == "casual", true, false, 11)
	th.quiet_btn(ui, hits, "set_dao_mode:hardcore", Rect2(mx + mw + 6.0, my, mw, 26), "硬核道途", dao_mode == "hardcore", true, false, 11)


static func _draw_arena_materials(game, ui: CanvasItem, paint, arena: Dictionary, pos: Vector2) -> void:
	var th = game.th
	var defs = game.defs
	th.txt(ui, "bold", pos + Vector2(0, 16), "精材", 11, th.c("ink_muted"))
	var left := pos.x + 38.0
	for entry in arena.get("dao_materials", []):
		var path := str(entry)
		var label := str(defs.paths.get("names", {}).get(path, path))
		var color := Color.html(str(defs.paths.get("colors", {}).get(path, "#87cdb0")))
		var badge := Rect2(left, pos.y, 70.0, 24.0)
		th.pill(ui, badge, "", color, 11)
		var label_area := badge
		if paint.draw_material(ui, path, badge.position + Vector2(14, 12), 24.0):
			label_area.position.x += 25.0
			label_area.size.x -= 25.0
		th.txt_center(ui, "bold", label_area, label, 11, th.readable_accent(color))
		left += 77.0


static func draw_awaken(game, ui: CanvasItem, paint, vp: Vector2) -> void:
	var th = game.th
	var run = game.run
	var heroes = game.heroes
	var hits: Array = game.hits
	var awaken_sub: String = str(game.awaken_sub)

	th.backdrop(ui, vp)
	var mcs: bool = th.is_mcs()
	var cult: Dictionary = run.cult
	var outer_w := minf(1200.0, vp.x - 84.0) if mcs else (vp.x - 172.0)
	var outer_h := minf(668.0, vp.y - 66.0) if mcs else (vp.y - 112.0)
	var scroll_outer := Rect2((vp.x - outer_w) * 0.5, (vp.y - outer_h) * 0.5, outer_w, outer_h)
	var box: Rect2
	if mcs:
		box = th.draw_scroll_h(ui, scroll_outer)
	else:
		box = scroll_outer
		th.panel(ui, box, "bg_card", "border_gold", 1.2)
		th.frame(ui, box)

	if awaken_sub == "extreme_pick":
		th.txt(ui, "brush", box.position + Vector2(12, 30), "逆天开窍 · 择定八大十绝体（满盈真元海 1000）", 23, th.c("ink_title"))
		th.btn(ui, hits, "awk_back", Rect2(box.end.x - 102, box.position.y + 4, 92, 32), "返回", false, true, false, 12)
		th.divider(ui, box.position.x + 10, box.end.x - 10, box.position.y + 44)
		var cw := (box.size.x - 36.0) / 2.0
		var bodies: Array = run.ext.physiques.get("bodies", [])
		var row_h := clampf((box.size.y - 110.0) / 4.0, 82.0, 108.0)
		for i in range(bodies.size()):
			var b: Dictionary = bodies[i]
			var bpath := str(b["path"])
			var pcol: Color = run.path_color(bpath)
			var is_cur_ek := EXTREME.get_physique_key(cult) == str(b["key"])
			var cr := Rect2(box.position.x + 10.0 + float(i % 2) * (cw + 16.0), box.position.y + 54.0 + float(int(i / 2)) * row_h, cw, row_h - 8.0)
			if mcs:
				ui.draw_rect(cr, Color(0.97, 0.94, 0.87, 0.82 if is_cur_ek else 0.52), true)
				ui.draw_line(cr.position, Vector2(cr.end.x, cr.position.y), th.c("cinnabar") if is_cur_ek else Color(pcol, 0.55), 1.6 if is_cur_ek else 1.0)
				ui.draw_line(Vector2(cr.position.x, cr.end.y), cr.end, Color(th.c("border_warm"), 0.55), 1.0)
			else:
				th.panel(ui, cr, "bg_card_alt" if is_cur_ek else "bg_sidebar", "accent" if is_cur_ek else "border_warm", 2.0 if is_cur_ek else 1.1)
				ui.draw_rect(Rect2(cr.position.x + 1, cr.position.y + 1, cr.size.x - 2, 3.5), pcol, true)
				if is_cur_ek:
					th.corner_ticks(ui, cr, th.c("border_gold"), 7.0)
			var ip := Rect2(cr.position.x + 10, cr.position.y + (cr.size.y - 58.0) * 0.5, 58, 58)
			if mcs:
				th.draw_jade_slot(ui, ip)
			else:
				ui.draw_rect(ip, th.c("bg_card"), true)
				ui.draw_rect(ip, Color(pcol, 0.78), false, 1.3)
			EXTREME_ART.emblem(ui, paint, str(b["key"]), ip.get_center(), 48.0)
			var tag_s := "%s%s" % [str(b["name"]), " · 人造彩蛋" if bool(b.get("artificial", false)) else ""]
			th.txt(ui, "bold", cr.position + Vector2(78, 24), tag_s, 14, th.c("cinnabar") if is_cur_ek and mcs else th.c("ink_title"))
			var pr_r := Rect2(cr.end.x - 160, cr.position.y + 8, 150, 18)
			th.pill(ui, pr_r, "先天 " + _innate_marks_label(run, str(b["key"])), pcol, 10)
			th.draw_wrapped(ui, "body", cr.position + Vector2(78, 41), cr.size.x - 88, str(b["desc"]), 10, th.c("ink_primary"), 12.0, 2)
			var extra := str(EXTREME.COMBAT_EXTRAS.get(str(b["key"]), ""))
			th.draw_wrapped(ui, "bold", Vector2(cr.position.x + 78.0, cr.end.y - 8.0),
				cr.size.x - 88, extra, 10, th.readable_accent(pcol), 12.0, 1)
			hits.append({"id": "awk_ext:%s" % str(b["key"]), "rect": cr, "enabled": true})
		th.seal_btn(ui, hits, "awk_ext_random", Rect2(box.position.x + 10, box.end.y - 42, 246, 38), "天命随机择一原生十绝", true, 13)
		return

	if awaken_sub == "path_pick":
		th.txt(ui, "brush", box.position + Vector2(12, 30), "择定开局主修流派（从第 1 波起引导道痕并提高商店本道概率）", 22, th.c("ink_title"))
		th.btn(ui, hits, "awk_back", Rect2(box.end.x - 102, box.position.y + 4, 92, 32), "返回", false, true, false, 12)
		th.divider(ui, box.position.x + 10, box.end.x - 10, box.position.y + 44)
		var all_p: Array = run.all_path_ids()
		var cols := 6
		var pw := (box.size.x - 40.0) / float(cols)
		for i in range(all_p.size()):
			var p := str(all_p[i])
			var pr := Rect2(box.position.x + 10.0 + float(i % cols) * (pw + 4.0), box.position.y + 56.0 + float(int(i / cols)) * 44.0, pw, 36)
			th.btn(ui, hits, "awk_path:%s" % p, pr, run.path_name(p), str(cult.get("main_path", "")) == p, true, false, 12)
		return

	# Main Awakening View (Floating Horizontal Parchment Scroll + Carved Jade Portrait Ring!)
	var awk_form: Dictionary = heroes.current(run.char_def)
	var p_ctr := Vector2(box.position.x + box.size.x * 0.5, box.position.y + (36.0 if mcs else 84.0))
	if mcs:
		heroes.face(ui, run.char_def, awk_form, p_ctr, Vector2(78, 78))
		th.draw_portrait_ring(ui, p_ctr, 114.0)
	else:
		ui.draw_circle(p_ctr, 64.0, Color(th.c("accent").r, th.c("accent").g, th.c("accent").b, 0.10))
		ui.draw_arc(p_ctr, 64.0, 0.0, TAU, 48, Color(th.c("border_gold"), 0.45), 1.3, true)
		var pp_r := Rect2(p_ctr - Vector2(54, 54), Vector2(108, 108))
		th.panel(ui, pp_r, "bg_sidebar", "border_gold", 2.0)
		heroes.face(ui, run.char_def, awk_form, pp_r.get_center(), Vector2(98, 98))

	var g_lbl: String = str(CULT_V2.GRADE_LABELS.get(str(cult.get("grade", "bing")), "丙等"))
	var g_is_ext: bool = EXTREME.is_active_extreme(cult)
	var header := "开窍大典 · %s" % str(run.char_def.get("name", "古月方源"))
	var h_y := box.position.y + (112.0 if mcs else 150.0)
	th.txt_center(ui, "brush", Rect2(box.position.x, h_y, box.size.x, 36), header, 28, th.c("ink_title"))

	var g_badge := Rect2(box.position.x + box.size.x * 0.5 - 134, h_y + 40.0, 268, 24)
	var g_text: String = "%s · 真元海 %.0f / 1000" % [g_lbl if not g_is_ext else str(EXTREME.get_profile(EXTREME.get_physique_key(cult)).get("name", "十绝体")), float(cult.get("zuida_zhenyuan", 440.0))]
	if mcs:
		th.pill(ui, g_badge, g_text, th.c("cinnabar") if g_is_ext else th.c("accent"), 12)
	else:
		th.panel(ui, g_badge, "bg_card_alt", "accent" if g_is_ext else "border_gold", 1.4)
		th.txt_center(ui, "bold", g_badge, g_text, 12, th.c("accent"))

	var sub_txt := "%s · 主修【%s】· 开局可自选主修流派或逆天改换八大十绝体" % [CULT_V2.essence_stage_label(cult), run.path_name(str(cult.get("main_path", "moon")))]
	if g_is_ext:
		var key := EXTREME.get_physique_key(cult)
		var prof := EXTREME.get_profile(key)
		sub_txt = "先天道痕 " + _innate_marks_label(run, key) + "　·　" + str(prof.get("desc", ""))
		th.txt_center(ui, "bold", Rect2(box.position.x + 24, h_y + 81.0, box.size.x - 48, 16),
			str(EXTREME.COMBAT_EXTRAS.get(key, "")), 11, th.c("cinnabar"))
	th.txt_center(ui, "body", Rect2(box.position.x + 24, h_y + (63.0 if g_is_ext else 70.0), box.size.x - 48, 18),
		sub_txt, 12, th.c("ink_muted"))
	th.divider(ui, box.position.x + 24, box.end.x - 24, h_y + 98.0)

	var col_w: float = (box.size.x - 68.0) * 0.5
	var c_y: float = h_y + 110.0
	var c_h: float = 186.0 if mcs else 200.0
	var l_card := Rect2(box.position.x + 24, c_y, col_w, c_h)
	if not mcs:
		th.panel(ui, l_card, "bg_sidebar", "border_warm", 1.5)
		ui.draw_rect(Rect2(l_card.position.x, l_card.position.y, l_card.size.x, 4.0), th.c("accent"), true)
	else:
		ui.draw_line(Vector2(l_card.end.x + 10, l_card.position.y + 8), Vector2(l_card.end.x + 10, l_card.end.y - 8), Color(th.c("border_gold"), 0.38), 1.0)
	th.txt(ui, "brush", l_card.position + Vector2(12, 24), "起手主战蛊与天赋", 17, th.c("ink_title"))
	if not run.weapons.is_empty():
		var w0: Dictionary = run.weapons[0]
		var wd0: Dictionary = run.defs.weapons_by_id.get(str(w0["id"]), {})
		var w_plaque := Rect2(l_card.position.x + 12, l_card.position.y + 38, 62, 62)
		if mcs:
			th.draw_jade_slot(ui, w_plaque)
		else:
			th.panel(ui, w_plaque, "bg_card", "border_gold", 1.3)
		paint.draw_file(ui, str(wd0.get("icon", "")), w_plaque.get_center(), Vector2(42, 42))
		var st0: Dictionary = run.compute_stats()
		var ws0: Dictionary = run.effective_weapon_stats(0, st0)
		th.txt(ui, "bold", l_card.position + Vector2(86, 58), "%s（%s）" % [str(wd0.get("name", "")).split("（")[0], run.path_name(str(wd0.get("path", "")))], 14, th.c("ink_title"))
		th.txt(ui, "body", l_card.position + Vector2(86, 80), "伤 %.0f · 攻速 %.2fs · 射程 %.0f" % [float(ws0["damage"]), float(ws0["cooldown"]), float(ws0["range"])], 12, th.c("accent"))
		th.draw_wrapped(ui, "body", l_card.position + Vector2(12, 118), l_card.size.x - 24, str(wd0.get("description", "")), 11, th.c("ink_primary"), 15.0, 3)
		th.divider(ui, l_card.position.x + 12, l_card.end.x - 12, l_card.end.y - 26, false)
		th.txt(ui, "bold", Vector2(l_card.position.x + 12, l_card.end.y - 8), "初始属性：生命 %.0f · 护甲 %.0f · 移速 %.0f · 元石 %d" % [float(st0.get("max_hp", 20)), float(st0.get("armor", 0)), float(st0.get("move_speed", 210)), run.gold], 11, th.c("accent"))

	var r_card := Rect2(l_card.position.x + col_w + 20, c_y, col_w, c_h)
	if not mcs:
		th.panel(ui, r_card, "bg_sidebar", "border_warm", 1.5)
		ui.draw_rect(Rect2(r_card.position.x, r_card.position.y, r_card.size.x, 4.0), th.c("border_gold"), true)
	th.txt(ui, "brush", r_card.position + Vector2(12, 24), "当前秘境：%s" % str(run.arena.get("name", "")), 17, th.c("ink_title"))
	var g_art := str(run.arena.get("ground_art", ""))
	if g_art != "":
		paint.scene(ui, g_art, Rect2(r_card.position.x + 12, r_card.position.y + 38, r_card.size.x - 24, 78))
		ui.draw_rect(Rect2(r_card.position.x + 12, r_card.position.y + 38, r_card.size.x - 24, 78), th.c("border_gold"), false, 1.3)
	var ar_boss := str(run.arena.get("boss", ""))
	th.txt(ui, "bold", r_card.position + Vector2(12, 134), "镇守首领：%s · 奇遇：%s" % [ar_boss, str(run.arena.get("event_title", ""))], 12, th.c("accent"))
	th.draw_wrapped(ui, "body", r_card.position + Vector2(12, 152), r_card.size.x - 24, str(run.arena.get("event_hint", "")), 11, th.c("ink_muted"), 15.5, 2)

	var ctl_y := c_y + c_h + 10.0
	if not mcs:
		var ctl_r := Rect2(box.position.x + 24, ctl_y, box.size.x - 48, 30)
		th.panel(ui, ctl_r, "pill_bg", "border_warm", 1.0)
		th.txt_center(ui, "bold", ctl_r, "WASD 走位 · 左键催蛊 · 右键/1-4 杀招 · Q 护体 · 空格/Shift 腾挪 · E 辅蛊 · R 元海潮涌 · T 碎石 · X 越阶 · M 御蛊", 11, th.c("ink_primary"))
	else:
		th.txt_center(ui, "body", Rect2(box.position.x + 24, ctl_y, box.size.x - 48, 22), "WASD 走位 · 左键催蛊 · 右键/1-4 杀招 · Q 护体 · 空格腾挪 · E 辅蛊 · R 元海潮涌 · T 碎石 · X 越阶 · F1 教程", 11, th.c("ink_muted"))

	var b_y := box.end.y - (52.0 if mcs else 62.0)
	var is_fy := str(run.char_def.get("id", "")) == "character_ri_fang_yuan_proto"
	if is_fy:
		var bw_gap := 12.0
		var bw := (box.size.x - 48.0 - bw_gap * 3.0) / 4.0
		var bx := box.position.x + 24.0
		var is_c44 := (not g_is_ext) and str(cult.get("grade", "")) == "bing" and int(cult.get("kongqiao", 0)) == 5 and absf(float(cult.get("zuida_zhenyuan", 0.0)) - 440.0) < 0.5
		var c44_lbl := "原著开窍（已选十绝）" if g_is_ext else ("已择丙等四成四" if is_c44 else "原著开窍（丙等四成四）")
		if mcs:
			th.tab_btn(ui, hits, "awk_path_menu", Rect2(bx, b_y, bw, 44), "自选开局主修流派", false, true, 12)
			th.tab_btn(ui, hits, "awk_extreme_menu", Rect2(bx + (bw + bw_gap), b_y, bw, 44), "逆天开窍 · 择定十绝体", false, true, 12)
			th.tab_btn(ui, hits, "awk_canon_c44", Rect2(bx + (bw + bw_gap) * 2.0, b_y, bw, 44), c44_lbl, is_c44, not g_is_ext, 12)
			th.seal_btn(ui, hits, "awk_confirm", Rect2(bx + (bw + bw_gap) * 3.0, b_y - 2, bw, 48), "踏入仙途 · 第 1 波 [Enter]", true, 14)
		else:
			th.btn(ui, hits, "awk_path_menu", Rect2(bx, b_y, bw, 46), "自选开局主修流派", false, true, false, 13)
			th.btn(ui, hits, "awk_extreme_menu", Rect2(bx + (bw + bw_gap), b_y, bw, 46), "逆天开窍 · 择定十绝体", false, true, false, 13)
			th.btn(ui, hits, "awk_canon_c44", Rect2(bx + (bw + bw_gap) * 2.0, b_y, bw, 46), c44_lbl, is_c44, not g_is_ext, false, 12)
			th.btn(ui, hits, "awk_confirm", Rect2(bx + (bw + bw_gap) * 3.0, b_y, bw, 46), "踏入仙途 · 第 1 波 [Enter]", true, true, true, 14)
	elif mcs:
		th.tab_btn(ui, hits, "awk_path_menu", Rect2(box.position.x + 24, b_y, 212, 44), "自选开局主修流派", false, true, 13)
		th.tab_btn(ui, hits, "awk_extreme_menu", Rect2(box.position.x + 248, b_y, 232, 44), "逆天开窍 · 择定十绝体", false, true, 13)
		th.seal_btn(ui, hits, "awk_confirm", Rect2(box.end.x - 278, b_y - 2, 254, 48), "踏入仙途 · 第 1 波 [Enter]", true, 15)
	else:
		th.btn(ui, hits, "awk_path_menu", Rect2(box.position.x + 24, b_y, 224, 46), "自选开局主修流派", false, true, false, 14)
		th.btn(ui, hits, "awk_extreme_menu", Rect2(box.position.x + 264, b_y, 252, 46), "逆天开窍 · 择定十绝体", false, true, false, 14)
		th.btn(ui, hits, "awk_confirm", Rect2(box.end.x - 284, b_y, 260, 46), "踏入仙途 · 开战第 1 波 [Enter]", true, true, true, 16)


static func _innate_marks_label(run, key: String) -> String:
	var innate: Dictionary = EXTREME.get_profile(key).get("starting_marks", {})
	var labels := PackedStringArray()
	for path: String in innate:
		labels.append("%s %d" % [run.path_name(path), int(innate[path])])
	return " · ".join(labels)
