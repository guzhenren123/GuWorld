extends RefCounted

const ARENA_CARD = preload("res://app/ui/arena_card.gd")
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
	th.txt(ui, "brush", Vector2(33, 49), "蛊界出征台", 34, th.c("ink_title"))
	var nav := [
		["bt_hub", "青茅大厅", 104], ["open_meta", "蛊界志 G", 98], ["bt_gallery", "蛊师列传 H", 119],
		["open_settings", "设置", 76], ["open_theme", "配色", 76], ["open_help", "教程", 76], ["back_title", "返回标题", 102],
	]
	var nx := vp.x - 729.0
	for item in nav:
		th.tab_btn(ui, hits, item[0], Rect2(nx, 16, item[2], 40), item[1], false, true, 14)
		nx += float(item[2]) + 8
	th.divider(ui, 30, vp.x - 30, 71)

	var ch_w := (vp.x - 92.0) / 3.0
	for i in defs.characters.size():
		var c: Dictionary = defs.characters[i]
		var r := Rect2(30 + i * (ch_w + 16), 84, ch_w, 169)
		var selected: bool = i == setup_char
		var form: Dictionary = heroes.current(c)
		var tone: Color = th.readable_accent(Color(heroes.profile(c).tone))
		th.panel(ui, r, "bg_card" if selected else "bg_sidebar", "accent" if selected else "border_warm", 2.0 if selected else 1.0)
		if selected:
			ui.draw_rect(Rect2(r.position, Vector2(4, r.size.y)), th.c("accent"))
		heroes.medallion(ui, c, form, r.position + Vector2(52, 46), 33)
		th.txt(ui, "brush", r.position + Vector2(100, 39), str(c.name), 25, th.c("ink_title"))
		var detail := "%s · %s" % [form.label, str(heroes.profile(c).tag)]
		th.txt(ui, "bold", r.position + Vector2(100, 67), th.fit_line(th.font("bold"), detail, 13, r.size.x - 114), 13, tone)
		var bio: String = heroes.setup_bio(c, game)
		th.draw_wrapped(ui, "ui", r.position + Vector2(18, 107), r.size.x - 36, bio, 13, th.c("ink_primary"), 18, 3)
		hits.append({"id": "set_ch:%d" % i, "rect": r, "enabled": true})
		th.btn(ui, hits, "bt_change:%d" % i, Rect2(r.end.x - 93, r.position.y + 10, 80, 32), "换形貌", false, true, false, 13)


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
		th.panel(ui, wr, "bg_card_alt" if is_s else "bg_card", "accent" if is_s else "border_warm", 2.0 if is_s else 1.0)
		var ico := wr.position + Vector2(25, 30)
		ui.draw_circle(ico, 20, Color(wp_col, 0.22))
		paint.draw_file(ui, str(wd.get("icon", "")), ico, Vector2(36, 36), Color.WHITE if w_unlocked else Color("818181"))
		var name_box := Rect2(wr.position + Vector2(46, 6), Vector2(wr.size.x - 51, 23))
		th.txt_center(ui, "bold", name_box, str(wd.get("name", wid)).get_slice("（", 0).get_slice("(", 0), 14, th.c("ink_title") if w_unlocked else th.c("ink_muted"))
		name_box.position.y += 22
		th.txt_center(ui, "ui", name_box, sub_txt, 12, th.readable_accent(wp_col) if w_unlocked else th.c("ink_muted"))
		hits.append({"id":"set_wp:%d" % wi, "rect":wr, "enabled":true})

	th.txt(ui, "brush", Vector2(34, 361), "选择秘境", 20, th.c("ink_title"))
	var right_w := 364.0
	var aw := (vp.x - right_w - 128) / 4.0
	for ai in defs.arenas.size():
		var arena: Dictionary = defs.arenas[ai]
		var ar := Rect2(34 + (ai % 4) * (aw + 12), 374 + (ai >> 2) * 165, aw, 153)
		ARENA_CARD.draw(ui, paint, th, arena, meta, ar, ai == setup_arena, "set_ar:%d" % ai)
		hits.append({"id":"set_ar:%d" % ai, "rect":ar, "enabled":true})
	ARENA_CARD.draw_dao_picker(game, ui, hits, Rect2(34 + 3 * (aw + 12), 539, aw, 153), "set_dao_mode")
	_draw_difficulty_picker(game, ui, Rect2(34, 705, aw * 4 + 36, 76))

	var chosen: Dictionary = defs.arenas[setup_arena]
	var brief := Rect2(vp.x - right_w - 34, 347, right_w, 434)
	th.panel(ui, brief, "bg_card", "border_gold", 1.5)
	var art_rect := Rect2(brief.position + Vector2(9, 9), Vector2(right_w - 18, 166))
	paint.landscape(ui, chosen.id, art_rect)
	th.txt(ui, "brush", brief.position + Vector2(21, 209), str(chosen.name), 26, th.c("ink_title"))
	th.divider(ui, brief.position.x + 20, brief.end.x - 20, brief.position.y + 220, false)
	th.draw_wrapped(ui, "ui", brief.position + Vector2(20, 240), right_w - 40, str(chosen.description), 13, th.c("ink_primary"), 18, 2)
	th.draw_wrapped(ui, "ui_bold", brief.position + Vector2(20, 281), right_w - 40, str(chosen.event_hint), 13, th.c("accent"), 17, 3)
	_draw_arena_materials(game, ui, paint, chosen, brief.position + Vector2(20, 334))
	th.seal_btn(ui, hits, "start_run", Rect2(brief.position.x + 18, brief.end.y - 63, right_w - 36, 47), "踏入仙途  [Enter]", true, 18)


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
	th.backdrop(ui, vp)
	var size := Vector2(minf(1152, vp.x - 68), minf(716, vp.y - 48))
	var box := Rect2(((vp - size) * 0.5).floor(), size)
	th.panel(ui, box, "bg_card", "border_gold", 1.5)
	if game.awaken_sub == "extreme_pick":
		_draw_physiques(game, ui, paint, box)
		return
	if game.awaken_sub == "path_pick":
		_draw_paths(game, ui, paint, box)
		return

	var cult: Dictionary = run.cult
	var key := EXTREME.get_physique_key(cult)
	var extreme := EXTREME.is_active_extreme(cult)
	var grade := str(CULT_V2.GRADE_LABELS.get(str(cult.get("grade", "bing")), "丙等"))
	var grade_name := str(EXTREME.get_profile(key).get("name", "十绝体")) if extreme else grade
	var hero: Dictionary = run.char_def
	var scene := Rect2(box.position, Vector2(box.size.x, 216))
	var green := Color("082d2f")
	ui.draw_rect(scene, green)
	paint.landscape(ui, run.arena.id, scene)
	paint.fade(ui, scene, Color(green, 0.99), Color(green, 0.08), true)
	paint.fade(ui, scene, Color(green, 0.0), Color(green, 0.46))
	game.heroes.medallion(ui, hero, game.heroes.current(hero), scene.position + Vector2(113, 108), 72)
	var p := scene.position + Vector2(213, 40)
	th.txt(ui, "ui_bold", p + Vector2(3, 7), "开 窍 大 典     /     %s" % str(run.arena.name), 17, Color("ffd88f"))
	th.txt(ui, "brush", p + Vector2(0, 65), str(hero.name), 43, Color("fff4d7"))
	th.txt(ui, "ui_bold", p + Vector2(3, 105), "%s    ·    真元海 %.0f / 1000" % [grade_name, float(cult.zuida_zhenyuan)], 20, Color("fff1c3"))
	th.txt(ui, "ui", p + Vector2(3, 141), "%s    ·    主修 %s" % [CULT_V2.essence_stage_label(cult), run.path_name(str(cult.get("main_path", "moon")))], 16, Color("daf6ea"))
	var band := Rect2(box.position + Vector2(24, 231), Vector2(box.size.x - 48, 62))
	if extreme:
		var desc := "先天道痕   " + _innate_marks_label(run, key) + "     ·     " + str(EXTREME.get_profile(key).get("desc", ""))
		th.txt_center(ui, "ui", Rect2(band.position, Vector2(band.size.x, 26)), desc, 15, th.c("ink_primary"))
		th.txt_center(ui, "ui_bold", Rect2(band.position + Vector2(0, 30), Vector2(band.size.x, 25)),
			str(EXTREME.COMBAT_EXTRAS.get(key, "")), 15, th.c("accent"))
	else:
		th.txt_center(ui, "ui", band, "可在下方选定主修流派或改换十绝体。确认后进入第 1 波。", 17, th.c("ink_primary"))

	var width := (box.size.x - 66) * 0.5
	var start := box.position + Vector2(24, 305)
	var left := Rect2(start, Vector2(width, 238))
	var right := Rect2(start + Vector2(width + 18, 0), left.size)
	th.panel(ui, left, "bg_sidebar", "border_warm", 1.0)
	th.panel(ui, right, "bg_sidebar", "border_warm", 1.0)
	if not run.weapons.is_empty():
		var weapon: Dictionary = run.defs.weapons_by_id[run.weapons[0].id]
		var stats: Dictionary = run.compute_stats()
		var ws: Dictionary = run.effective_weapon_stats(0, stats)
		var ic := Rect2(left.position + Vector2(18, 15), Vector2(86, 86))
		th.draw_jade_slot(ui, ic)
		paint.draw_file(ui, weapon.icon, ic.get_center(), Vector2(63, 63))
		th.txt(ui, "brush", left.position + Vector2(120, 49), "起手蛊 · %s" % str(weapon.name).get_slice("（", 0), 24, th.c("ink_title"))
		th.txt(ui, "ui_bold", left.position + Vector2(122, 81), "%s   ·   伤害 %.0f   ·   间隔 %.2f 秒   ·   射程 %.0f" %
			[run.path_name(weapon.path), ws.damage, ws.cooldown, ws.range], 14, th.c("accent"))
		th.draw_wrapped(ui, "ui", left.position + Vector2(21, 126), width - 42, str(weapon.get("description", "")), 14, th.c("ink_primary"), 20, 3)
		th.divider(ui, left.position.x + 20, left.end.x - 20, left.end.y - 52, false)
		th.txt(ui, "ui_bold", left.position + Vector2(21, 218), "气血 %.0f      体魄 %.0f      移速 %.0f      元石 %d" %
			[stats.max_hp, stats.armor, stats.move_speed, run.gold], 15, th.c("accent"))
	paint.draw_file(ui, str(run.arena.get("boss_icon", "")), right.position + Vector2(62, 58), Vector2(87, 87))
	th.txt(ui, "brush", right.position + Vector2(120, 49), "首领 · %s" % run.arena.boss, 24, th.c("ink_title"))
	th.txt(ui, "ui_bold", right.position + Vector2(122, 81), "奇遇   %s" % run.arena.event_title, 15, th.c("accent"))
	th.draw_wrapped(ui, "ui", right.position + Vector2(21, 126), width - 42, run.arena.event_hint, 15, th.c("ink_primary"), 21, 3)
	th.divider(ui, right.position.x + 20, right.end.x - 20, right.end.y - 52, false)
	_draw_arena_materials(game, ui, paint, run.arena, right.position + Vector2(21, 201))
	var controls := "WASD 走位   ·   左键催蛊   ·   右键 / 1–4 杀招   ·   Q 护体   ·   空格腾挪   ·   E 辅蛊   ·   R 元海潮涌   ·   T 碎石   ·   X 越阶   ·   F1 教程"
	if game.touch_ui_active:
		controls = "左手拖动摇杆走位，右手拖动瞄准，点按技能施放。"
	th.txt_center(ui, "ui", Rect2(box.position + Vector2(24, 561), Vector2(box.size.x - 48, 45)), controls, 14, th.c("ink_muted"))
	var can_canon := str(hero.id) == "character_ri_fang_yuan_proto"
	var count := 4 if can_canon else 3
	var bw := (box.size.x - 48 - 14 * (count - 1)) / count
	var btn := Rect2(box.position.x + 24, box.end.y - 76, bw, 51)
	th.tab_btn(ui, game.hits, "awk_path_menu", btn, "自选主修流派", false, true, 16)
	btn.position.x += bw + 14
	th.tab_btn(ui, game.hits, "awk_extreme_menu", btn, "逆天开窍 · 择定十绝体", false, true, 16)
	if can_canon:
		btn.position.x += bw + 14
		var canon := not extreme and str(cult.grade) == "bing" and int(cult.kongqiao) == 5 and is_equal_approx(float(cult.zuida_zhenyuan), 440.0)
		var label := "原著开窍（已选十绝）" if extreme else ("已择丙等四成四" if canon else "原著开窍 · 丙等四成四")
		th.tab_btn(ui, game.hits, "awk_canon_c44", btn, label, canon, not extreme, 15)
	btn.position.x += bw + 14
	th.seal_btn(ui, game.hits, "awk_confirm", btn, "踏入仙途  [Enter]" if not game.touch_ui_active else "踏入仙途", true, 18)


static func _draw_physiques(game, ui, paint, box: Rect2) -> void:
	var run = game.run
	var th = game.th
	th.landscape_band(ui, paint, Rect2(box.position, Vector2(box.size.x, 88)), "white_bone", "逆天开窍", "择定十绝体，真元海满盈至 1000。")
	th.btn(ui, game.hits, "awk_back", Rect2(box.end.x - 146, box.position.y + 24, 120, 40), "返回", false, true, false, 15)
	var bodies: Array = run.ext.physiques.get("bodies", [])
	var w := (box.size.x - 60.0) / 2.0
	var step := (box.size.y - 181) * 0.25
	for i in bodies.size():
		var body: Dictionary = bodies[i]
		var key := str(body.key)
		var tone: Color = run.path_color(body.path)
		var selected := EXTREME.get_physique_key(run.cult) == key
		var tile := Rect2(box.position + Vector2(22 + (i % 2) * (w + 16), 109 + (i >> 1) * step), Vector2(w, step - 12))
		var id := "awk_ext:" + key
		var hot: bool = th._highlighted(ui, id, tile)
		th.panel(ui, tile, "bg_card_alt" if selected or hot else "bg_sidebar", "accent" if selected or hot else "border_warm", 2.0 if selected or hot else 1.0)
		ui.draw_rect(Rect2(tile.position, Vector2(4, tile.size.y)), tone)
		var icon := Rect2(tile.position + Vector2(14, (tile.size.y - 72) * 0.5), Vector2(72, 72))
		th.draw_jade_slot(ui, icon)
		EXTREME_ART.emblem(ui, paint, key, icon.get_center(), 56.0)
		th.txt(ui, "bold", tile.position + Vector2(98, 29), str(body.name) + (" · 人造彩蛋" if bool(body.get("artificial", false)) else ""), 17, th.c("ink_title"))
		th.pill(ui, Rect2(tile.end.x - 207, tile.position.y + 10, 195, 24), "先天 " + _innate_marks_label(run, key), tone, 12)
		th.draw_wrapped(ui, "ui", tile.position + Vector2(98, 55), w - 110, str(body.desc), 13, th.c("ink_primary"), 18, 2)
		th.draw_wrapped(ui, "ui_bold", tile.position + Vector2(98, 96), w - 110,
			str(EXTREME.COMBAT_EXTRAS.get(key, "")), 12, th.readable_accent(tone), 16, 2)
		game.hits.append({"id": id, "rect": tile, "enabled": true})
	th.seal_btn(ui, game.hits, "awk_ext_random", Rect2(box.get_center().x - 153, box.end.y - 59, 306, 42), "天命随机择一原生十绝", true, 15)


static func _draw_paths(game, ui, paint, box: Rect2) -> void:
	var run = game.run
	var th = game.th
	th.landscape_band(ui, paint, Rect2(box.position, Vector2(box.size.x, 90)), "sancha", "择定主修流派",
		"从第 1 波起引导道痕，提高商铺出现本流派蛊虫的概率。")
	th.btn(ui, game.hits, "awk_back", Rect2(box.end.x - 146, box.position.y + 24, 120, 40), "返回", false, true, false, 15)
	var paths: Array = run.all_path_ids()
	var cols := 6
	var w := (box.size.x - 48.0 - (cols - 1) * 12.0) / cols
	var step := (box.size.y - 128) / maxf(1.0, ceilf(paths.size() / float(cols)))
	for i in paths.size():
		var path := str(paths[i])
		var selected := str(run.cult.get("main_path", "")) == path
		var tile := Rect2(box.position + Vector2(24 + (i % cols) * (w + 12), 113 + floori(i / float(cols)) * step), Vector2(w, step - 11))
		var id := "awk_path:" + path
		var hot: bool = th._highlighted(ui, id, tile)
		th.panel(ui, tile, "bg_card_alt" if hot or selected else "bg_sidebar", "accent" if hot or selected else "border_warm", 2.0 if hot or selected else 1.0)
		var at := tile.position + Vector2(38, tile.size.y * 0.5)
		var tone: Color = run.path_color(path)
		ui.draw_circle(at, 25.0, Color("143535").lerp(tone, 0.10))
		ui.draw_arc(at, 25.0, 0, TAU, 40, tone, 1.6, true)
		paint.path_icon(ui, path, at, 41.0)
		th.txt(ui, "bold", at + Vector2(41, 6), run.path_name(path), 18, th.c("accent") if selected else th.c("ink_title"))
		if selected:
			paint.diamond(ui, tile.end - Vector2(14, 15), 5.0, th.c("accent"), true)
		game.hits.append({"id": id, "rect": tile, "enabled": true})


static func _innate_marks_label(run, key: String) -> String:
	var innate: Dictionary = EXTREME.get_profile(key).get("starting_marks", {})
	var labels := PackedStringArray()
	for path: String in innate:
		labels.append("%s %d" % [run.path_name(path), int(innate[path])])
	return " · ".join(labels)
