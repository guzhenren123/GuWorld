extends RefCounted

const Desk = preload("res://app/desk.gd")
const INK = Desk.INK
const GOLD = Desk.GOLD
const MUTED = Desk.MUTED
const MINT = Desk.MINT
const RED = Desk.RED
const BLUE = Desk.BLUE
const LIGHT = Desk.LIGHT
const LINE = Desk.LINE

static func _mcs_title(ui) -> void:
	var vp: Vector2 = ui.vp_size()
	var ox := floorf((vp.x - 1280.0) * 0.5)
	var oy := floorf((vp.y - 800.0) * 0.5)
	var th = ui.brotato.th
	th.backdrop(ui, vp)

	# Soft airy ink-mist top-left whisper (NO dark boxes!)
	var ink_dark: Color = th.c("ink_title")
	var ink_mid: Color = th.c("ink_primary")
	var ink_mute: Color = th.c("ink_muted")
	var accent: Color = th.c("accent")
	var cin: Color = th.c("cinnabar")

	# Vertical Calligraphy Title 「蛊」「真」「人」 + Cinnabar Stone Seal 「蛊界」
	var tx := ox + 78.0
	var ty := oy + 106.0
	for i in 3:
		var glyph := "蛊真人"[i]
		var gy := ty + float(i) * 102.0
		th.txt(ui, "brush", Vector2(tx + 2, gy + 2), glyph, 96, Color(0.28, 0.22, 0.14, 0.20))
		th.txt(ui, "brush", Vector2(tx, gy), glyph, 96, ink_dark)

	# Vertical subtitle poem line beside the calligraphy (Mi Chang Sheng style!)
	var sub_x := ox + 196.0
	var sub_y := oy + 98.0
	ui.draw_line(Vector2(sub_x - 12, sub_y - 16), Vector2(sub_x - 12, sub_y + 236), Color(th.c("border_gold"), 0.55), 1.1)
	var v_chars := "蛊界长生·逆天而行"
	for ci in v_chars.length():
		th.txt(ui, "bold", Vector2(sub_x, sub_y + float(ci) * 26.0), v_chars.substr(ci, 1), 18, ink_mid if ci != 4 else cin)

	# Cinnabar Stone Seal Stamp 「蛊界」 below vertical subtitle
	var seal_r := Rect2(sub_x - 4, sub_y + 244, 44, 44)
	var seal_t: Texture2D = th.ui_tex("cinnabar_seal")
	if seal_t != null:
		ui.draw_texture_rect(seal_t, seal_r, false, Color.WHITE)
	else:
		ui.draw_rect(seal_r, cin, true)
	th.txt_center(ui, "brush", Rect2(seal_r.position.x, seal_r.position.y + 4, seal_r.size.x, 19), "蛊", 15, Color("fbf6ea"))
	th.txt_center(ui, "brush", Rect2(seal_r.position.x, seal_r.position.y + 21, seal_r.size.x, 19), "界", 15, Color("fbf6ea"))

	# Subtle summary line floating in mist
	th.txt(ui, "bold", Vector2(ox + 266, oy + 124), "蛊 界 生 存  ·  纯 MOD 独 立 版", 15, accent)
	th.txt(ui, "body", Vector2(ox + 266, oy + 150), "三位原著蛊师 · 四脉蛊槽（攻伐·防御·移动·辅助）· 25 门凡人杀招 · 七大秘境战场", 12, ink_mute)

	# Staggered Non-Boxy Organic Action Slips (Cinnabar primary: Hub + quick Setup + Continue)
	var hits_tmp: Array = []
	var hub_r := Rect2(ox + 266, oy + 194, 332, 60)
	th.seal_btn(ui, hits_tmp, "bt_hub", hub_r, "踏入青茅大厅 · 演武试招 [E]", true, 18)

	var has_save: bool = ui.brotato.has_save(ui.save_path)
	var start_r := Rect2(ox + 266, oy + 266, 162, 52)
	var load_r := Rect2(ox + 436, oy + 266, 162, 52)
	th.tab_btn(ui, hits_tmp, "bt_open", start_r, "快速备战 [Enter]", false, true, 13)
	th.tab_btn(ui, hits_tmp, "load", load_r, "续修旧卷 [F9]" if has_save else "暂无旧卷", false, has_save, 13)

	th.tab_btn(ui, hits_tmp, "load_dungeon", Rect2(ox + 266, oy + 322, 332, 28), "续南疆问道 [Ctrl+F9]", false, FileAccess.file_exists(ui.dungeon_save_path), 13)

	# Seed + Settings floating gently without boxed background
	var sy := oy + 354.0
	th.txt(ui, "bold", Vector2(ox + 274, sy + 22), "起局天机种子", 13, ink_mute)
	th.btn(ui, hits_tmp, "seed:-1", Rect2(ox + 370, sy, 34, 34), "−", false, true, false, 15)
	th.txt_center(ui, "bold", Rect2(ox + 406, sy, 86, 34), str(ui.seed_value), 16, ink_dark)
	th.btn(ui, hits_tmp, "seed:1", Rect2(ox + 494, sy, 34, 34), "+", false, true, false, 15)
	th.btn(ui, hits_tmp, "random", Rect2(ox + 536, sy, 68, 34), "换签", false, true, false, 12)

	# Floating Carved Jade Slips for Display Settings, Graphics, Help, Themes, Meta Codex
	var meta_ref = ui.brotato.meta
	var meta_sum := "成就 %d/%d · 图鉴 %d/%d" % [meta_ref.achievement_count(), meta_ref.ACHIEVEMENTS.size(), meta_ref.gu_codex_count(), ui.brotato.catalog.weapons.size()]
	if not str(meta_ref.equipped_title).is_empty():
		meta_sum = "【%s】 · %s" % [str(meta_ref.equipped_title), meta_sum]
	th.tab_btn(ui, hits_tmp, "open_meta", Rect2(ox + 266, oy + 412, 166, 40), "蛊界志 [G]", false, true, 13)
	th.tab_btn(ui, hits_tmp, "open_settings", Rect2(ox + 440, oy + 412, 148, 40), "显示设置 [F10]", false, true, 13)
	th.btn(ui, hits_tmp, "open_theme", Rect2(ox + 280, oy + 464, 102, 34), "主题配色", false, true, false, 12)
	th.btn(ui, hits_tmp, "graphics", Rect2(ox + 388, oy + 464, 118, 34), "画质·" + ui.brotato.BATTLE_ART.DETAIL_NAMES[ui.brotato.detail], false, true, false, 12)
	th.btn(ui, hits_tmp, "help", Rect2(ox + 512, oy + 464, 80, 34), "帮助", false, true, false, 12)
	th.txt(ui, "bold", Vector2(ox + 282, oy + 522), meta_sum, 12, accent)
	th.txt(ui, "body", Vector2(ox + 282, oy + 544), "当前显示：" + ui.display.summary(ui.get_window()) + "  （F11 全屏切换）", 12, ink_mute)

	for h in hits_tmp:
		ui.buttons.append({"rect": h["rect"], "action": str(h["id"]), "enabled": bool(h.get("enabled", true))})

	# Right: Floating Character Scrolls (preserves exact click hitboxes for tests/heroes.gd!)
	ui.brotato.heroes.title_cards(ui, ui.brotato.catalog.characters)

	# Whisper-light bottom calligraphy hint line (no boxed footer bar!)
	th.divider(ui, ox + 72, ox + 1208, oy + 722, true)
	th.txt_center(ui, "body", Rect2(ox + 72, oy + 734, 1136, 26),
		"E 青茅大厅   ·   Enter 快速备战   ·   G 蛊界志   ·   H 蛊师列传   ·   F9 续局   ·   F10 设置   ·   F1 帮助",
		13, ink_mute)


static func _painted_title(ui) -> void:
	var th = ui.brotato.th
	if th.is_mcs() and ui.art.enabled:
		_mcs_title(ui)
		return
	var vp: Vector2 = ui.vp_size()
	var ox := floorf((vp.x - 1280.0) * 0.5)
	var oy := floorf((vp.y - 800.0) * 0.5)
	var screen := Rect2(Vector2.ZERO, vp)
	var jet := Color("07191b") if th.is_jade() else Color("03091c")
	ui.art.fade(ui, Rect2(0, 0, vp.x * 0.68, vp.y), Color(jet, 0.78), Color(jet, 0), true)
	ui.art.fade(ui, Rect2(0, vp.y - 240.0, vp.x, 240.0), Color(jet, 0), Color(jet, 0.96))
	ui.art.fade(ui, Rect2(0, 0, vp.x, 88), Color(jet, 0.28), Color(jet, 0))
	if th.is_jade():
		th.frame(ui, screen.grow(-16))
	else:
		ui.draw_rect(screen.grow(-16), Color(Desk.BRONZE, 0.56), false, 2.0)
		ui.art.filigree(ui, screen.grow(-16), Color(GOLD, 0.90), 31)

	ui.rule(ox + 73, oy + 66, 38, Desk.BRONZE)
	ui.art.diamond(ui, Vector2(ox + 123, oy + 66), 5, GOLD, true)
	ui.txt(ox + 140, oy + 56, "蛊 界 生 存    ·    纯 MOD 独 立 版", 16, GOLD)
	ui.rule(ox + 440, oy + 66, 72, Desk.BRONZE)

	# Carved title glyphs
	for i in 3:
		var x := ox + 64 + i * 118
		var glyph := "蛊真人"[i]
		ui.txt(x + 7, oy + 102, glyph, 112, Color("030619"))
		ui.txt(x + 4, oy + 98, glyph, 112, Color("a14a35"))
		ui.txt(x, oy + 91, glyph, 112, INK)
	ui.block(ox + 434, oy + 115, 36, 72, Desk.CINNABAR, Color("fa8360"))
	ui.draw_rect(Rect2(ox + 437, oy + 118, 30, 66), Color(INK, 0.8), false, 2)
	ui.centered(ox + 434, oy + 127, 36, "蛊", 16, INK)
	ui.centered(ox + 434, oy + 152, 36, "界", 16, INK)

	ui.txt(ox + 74, oy + 232, "三位原著蛊师 · 四脉蛊槽 · 心念御蛊 · 凡人杀招 · 七大原著战场", 16, MINT)

	# Primary entry cards: Hub + Quick Start New Run
	var hub_box := Rect2(ox + 64, oy + 286, 540, 62)
	var hub_hot: bool = ui.register(hub_box, "bt_hub")
	var hfront := Color("276357") if hub_hot else Color("174b44")
	ui.art.fade(ui, hub_box, Color(hfront, 0.96), Color(hfront, 0.18), true)
	ui.block(ox + 64, oy + 290, 5, 54, GOLD)
	ui.art.diamond(ui, Vector2(ox + 102, oy + 317), 16, GOLD)
	ui.centered(ox + 84, oy + 308, 36, "E", 15, GOLD)
	ui.txt(ox + 138, oy + 295, "踏入青茅大厅 · 演武与出征", 24, INK)
	ui.txt(ox + 138, oy + 324, "自由走动试招 · 换蛊师换蛊 · 双模式传送门", 13, MUTED)
	ui.right(ox + 494, oy + 306, 90, "E →", 15, GOLD)

	var start_box := Rect2(ox + 64, oy + 354, 540, 60)
	var start_hot: bool = ui.register(start_box, "bt_open")
	var front := Color("1e5348") if start_hot else Color("123f3b")
	ui.art.fade(ui, start_box, Color(front, 0.96), Color(front, 0.18), true)
	ui.block(ox + 64, oy + 358, 5, 52, MINT)
	ui.art.diamond(ui, Vector2(ox + 102, oy + 384), 15, MINT)
	ui.centered(ox + 84, oy + 375, 36, "1", 15, MINT)
	ui.txt(ox + 138, oy + 362, "快速备战 · 蛊界 20 波", 22, INK)
	ui.txt(ox + 138, oy + 390, "直达出征台选蛊师、起手攻伐蛊与秘境", 13, MUTED)
	ui.right(ox + 476, oy + 374, 108, "Enter →", 14, GOLD)

	# Secondary entry card: Continue Save
	var has_save: bool = ui.brotato.has_save(ui.save_path)
	var load_box := Rect2(ox + 64, oy + 434, 540, 86)
	var load_hot: bool = ui.register(load_box, "load")
	var lfront := Color("364337") if load_hot else Color("0e2327")
	ui.art.fade(ui, load_box, Color(lfront, 0.92), Color(lfront, 0.16), true)
	ui.block(ox + 64, oy + 438, 4, 78, GOLD if has_save else LINE)
	ui.art.diamond(ui, Vector2(ox + 106, oy + 477), 18, GOLD if has_save else MUTED)
	ui.centered(ox + 88, oy + 468, 36, "2", 16, GOLD if has_save else MUTED)
	ui.txt(ox + 148, oy + 446, "继续上次进度（F9）", 22, INK if has_save else MUTED)
	ui.txt(ox + 148, oy + 482, "每波结束自动保存，支持随时 F5 手动存盘" if has_save else "当前尚无已保存的进度", 15, MUTED)

	ui.brotato.heroes.title_cards(ui, ui.brotato.catalog.characters)

	ui.button(ox + 350, oy + 532, 254, 32, "续南疆问道 [Ctrl+F9]", "load_dungeon", false, GOLD, 13)

	# Seed controls
	ui.txt(ox + 72, oy + 578, "起局种子", 16, MUTED)
	ui.button(ox + 164, oy + 570, 40, 40, "−", "seed:-1")
	ui.centered(ox + 204, oy + 578, 112, str(ui.seed_value), 18, INK, ui.numeric)
	ui.button(ox + 316, oy + 570, 40, 40, "+", "seed:1")
	ui.button(ox + 370, oy + 570, 118, 40, "N  换种子", "random", false, GOLD, 15)

	ui.button(ox + 72, oy + 622, 148, 36, "G  蛊界志", "open_meta", false, MINT)
	ui.button(ox + 228, oy + 622, 154, 36, "F4  画质·" + ui.brotato.BATTLE_ART.DETAIL_NAMES[ui.brotato.detail], "graphics", false, GOLD)
	ui.button(ox + 390, oy + 622, 156, 36, "F10  显示设置", "open_settings", false, MINT)
	ui.txt(ox + 72, oy + 670, "成就 %d/%d · 图鉴 %d/%d  ·  %s" % [ui.brotato.meta.achievement_count(), ui.brotato.meta.ACHIEVEMENTS.size(), ui.brotato.meta.gu_codex_count(), ui.brotato.catalog.weapons.size(), ui.display.summary(ui.get_window())], 14, MUTED)
	ui.rule(ox + 71, oy + 710, 1137, Color(Desk.BRONZE, 0.67))
	ui.txt(ox + 72, oy + 734, "Enter / 1  开局  ·  F9  续局  ·  F10  分辨率/显示设置  ·  F11  全屏切换", 16, MUTED)
	var actions := [["F10  设置", "open_settings"], ["F9  续局", "load"], ["F1  帮助", "help"]]
	for i in actions.size():
		var x := ox + 848 + 122 * i
		var hot: bool = ui.register(Rect2(x, oy + 720, 114, 48), actions[i][1])
		ui.centered(x, oy + 734, 114, actions[i][0], 16, GOLD if hot else INK)
		if i > 0:
			ui.art.diamond(ui, Vector2(x - 6, oy + 744), 3.0, Desk.BRONZE, true)

static func title(ui) -> void:
	var vp: Vector2 = ui.vp_size()
	if ui.art.scene(ui, "moon_pass", Rect2(Vector2.ZERO, vp)):
		_painted_title(ui)
		return
	var ox := floorf((vp.x - 1280.0) * 0.5)
	var oy := floorf((vp.y - 800.0) * 0.5)
	ui.txt(ox + 57, oy + 45, "GUWORLD     /     蛊界土豆兄弟 · 纯 MOD 独立版", 16, MINT)
	ui.button(ox + 790, oy + 42, 144, 40, "G  蛊界志", "open_meta")
	ui.button(ox + 950, oy + 42, 136, 40, "F10  显示设置", "open_settings")
	ui.button(ox + 1100, oy + 42, 124, 40, "F1  帮助", "help")
	ui.txt(ox + 56, oy + 112, "蛊真人 · 蛊界生存", 56, INK, -1, HORIZONTAL_ALIGNMENT_LEFT, ui.title_face)
	ui.txt(ox + 58, oy + 206, "纯 Local-Starter v0.5.0 内容 · 20 波竞技场生存 · 6 槽自动/手动发射 · 一至五转修行破境", 18, MINT)
	ui.button(ox + 56, oy + 290, 260, 66, "E   青茅大厅（演武试招）", "bt_hub", true)
	ui.button(ox + 332, oy + 290, 240, 66, "Enter   快速备战（20波）", "bt_open")
	ui.button(ox + 588, oy + 290, 220, 66, "F9 / 2   继续上次进度", "load")
	ui.button(ox + 824, oy + 290, 260, 66, "Ctrl+F9  继续南疆问道", "load_dungeon")
	ui.txt(ox + 57, oy + 420, "起局种子", 16, MUTED)
	ui.button(ox + 56, oy + 456, 48, 44, "−", "seed:-1")
	ui.centered(ox + 104, oy + 464, 144, str(ui.seed_value), 20, INK, ui.numeric)
	ui.button(ox + 248, oy + 456, 48, 44, "+", "seed:1")
	ui.button(ox + 310, oy + 456, 112, 44, "N  换种子", "random")
	ui.button(ox + 56, oy + 528, 220, 43, "F4  画质 · " + ui.brotato.BATTLE_ART.DETAIL_NAMES[ui.brotato.detail], "graphics")
	ui.button(ox + 292, oy + 528, 220, 43, "F10  显示设置 · " + ui.display.mode_label(), "open_settings")
	ui.footer("Enter / 1  开始新局   ·   F9  续局   ·   F10  分辨率/显示设置   ·   F11  全屏   ·   F1  帮助")

static func help(ui) -> void:
	ui.shade()
	var vp: Vector2 = ui.vp_size()
	var ox := floorf((vp.x - 1280.0) * 0.5)
	var oy := floorf((vp.y - 800.0) * 0.5)
	ui.block(ox + 130, oy + 55, 1020, 690, Desk.PANEL, LINE)
	ui.txt(ox + 177, oy + 91, "操作与玩法说明", 32, INK, -1, HORIZONTAL_ALIGNMENT_LEFT, ui.title_face)
	ui.button(ox + 969, oy + 92, 133, 41, "F1   返回", "help")
	var left := [
		["四脉蛊槽与心念御蛊", "攻伐·防御·移动·辅助各占 1 槽；左键持续催蛊蓄蛊意。", "按 M 切换「心念御蛊 ↔ 自发御蛊」，X 开关越阶强催（耗元×2.2 慎防反噬）。"],
		["杀招凝聚、反噬与一心多用", "正式杀招带凝聚读条，受击被打断将触发反噬（护体/一心四用稳招）。", "魂魄阶位与流派境界提升一心多用（一至四用）并加速凝聚；1~4 切换定向施放。"],
		["元海干涸搏杀与纳元调息", "真元干涸时左键消耗气力肉搏击退并微幅回元；R 满元潮爆发回转杀招 35% CD。", "按 T 急吸元石补元，短时进入「纳元调息」减速易伤期，须留意走位。"],
		["野蛊寄生与追捕", "金圈敌人只剩三成气血时双蛊分飞。七秒内追近，按 F 择一炼化。", "炼成耗 36 真元。方源瞬炼，其他蛊师留在圈内按 Q 护持。"]]
	var right := [
		["拾取元石与升级", "击杀掉落元石，靠近自动吸附同时获得元石与经验。", "波末未拾元石自动收入囊中，升级可在波间选择强化。"],
		["商铺替换与二合一升转", "波间 4 槽商铺全为纯 Mod 蛊虫池，支持锁定与刷新。", "同名同阶二合一升转；同职能非本命蛊可按回收价自动抵扣替换。"],
		["一至五转修行与炼蛊", "波间「修行」页冲壁破转、悟道心法与每波 3 选 1 参悟。", "「炼蛊」页支持白玉蛊、月芒蛊、隐鳞蛊、舍利蛊等合炼。"],
		["画面设置与存读档", "随时按 F10 调整分辨率/全屏/帧率，按 F11/F6 切全屏与蛊鉴布局。", "每波自动保存。F5 存盘，F9 读档，H 看人物，V 特效。"]]
	for i in 4:
		for col in 2:
			var rows: Array = [left, right][col][i]
			var x := ox + 177 + 474 * col
			var y := oy + 172 + 132 * i
			ui.txt(x, y, rows[0], 18, MINT if col == 0 else GOLD)
			ui.txt(x, y + 37, rows[1], 16, INK)
			ui.txt(x, y + 68, rows[2], 16, MUTED)
