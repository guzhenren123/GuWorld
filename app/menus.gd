extends RefCounted


static func title(ui) -> void:
	var vp: Vector2 = ui.vp_size()
	var origin := ((vp - Vector2(1280, 800)) * 0.5).floor()
	var th = ui.brotato.th
	var light: bool = th.is_light()
	var screen := Rect2(Vector2.ZERO, vp)
	var left := origin.x + 78.0
	var top := origin.y
	var illustrated: bool = ui.art.scene(ui, ui.art.COVER, screen)
	if not illustrated:
		th.backdrop(ui, vp)
	var mist: Color = th.c("bg_paper")
	if light:
		ui.art.fade(ui, Rect2(0, 0, vp.x * 0.56, vp.y), Color(mist, 0.26), Color(mist, 0), true)
	else:
		var scrim_solid := maxf(vp.x * 0.27, left + 408.0)
		var scrim_fade := minf(maxf(vp.x * 0.34, 320.0), maxf(0.0, vp.x - scrim_solid))
		ui.draw_rect(screen, Color(mist, 0.26))
		ui.draw_rect(Rect2(0, 0, scrim_solid, vp.y), Color(mist, 0.93))
		ui.art.fade(ui, Rect2(scrim_solid, 0, scrim_fade, vp.y), Color(mist, 0.93), Color(mist, 0), true)
	var ink: Color = th.c("ink_title")
	var accent: Color = th.c("accent")
	var gold: Color = th.c("border_gold")
	var hits: Array = []
	th.txt(ui, "bold", Vector2(left + 6, top + 75), "蛊 界 生 存", 19, accent)
	ui.draw_line(Vector2(left + 130, top + 69), Vector2(left + 357, top + 69), Color(gold, 0.8), 1)
	ui.art.diamond(ui, Vector2(left + 364, top + 69), 4, gold, true)
	th.txt(ui, "brush", Vector2(left - 11, top + 195), "蛊真人", 111, ink)
	var seal := Rect2(left + 331, top + 120, 37, 63)
	th.plaque(ui, seal, Color("a33525"), Color("e4a668"), true)
	for i in 2:
		th.txt_center(ui, "brush", Rect2(seal.position + Vector2(0, 6 + i * 24), Vector2(37, 26)), "蛊界"[i], 20, Color("fff1d4"))

	_entry(ui, hits, Rect2(left, top + 252, 376, 70), "bt_hub", "踏入青茅大厅", "E", true)
	_entry(ui, hits, Rect2(left, top + 334, 376, 62), "bt_open", "快速备战", "Enter", false)
	var saved: bool = ui.brotato.has_save(ui.save_path)
	var journey := FileAccess.file_exists(ui.dungeon_save_path)
	th.tab_btn(ui, hits, "load", Rect2(left, top + 412, 181, 48), "续守擂  F9" if saved else "守擂暂无存档", false, saved, 15)
	th.tab_btn(ui, hits, "load_dungeon", Rect2(left + 193, top + 412, 183, 48), "续问道  Ctrl+F9" if journey else "问道暂无存档", false, journey, 15)
	var sy := top + 489
	th.txt(ui, "bold", Vector2(left + 3, sy + 26), "起局种子", 15, ink)
	th.btn(ui, hits, "seed:-1", Rect2(left + 81, sy, 40, 40), "−", false, true, false, 18)
	th.txt_center(ui, "bold", Rect2(left + 122, sy, 126, 40), str(ui.seed_value), 19, ink)
	th.btn(ui, hits, "seed:1", Rect2(left + 248, sy, 40, 40), "+", false, true, false, 18)
	th.btn(ui, hits, "random", Rect2(left + 298, sy, 78, 40), "换签 N", false, true, false, 14)
	th.divider(ui, left, left + 376, top + 561)
	var meta = ui.brotato.meta
	var progress := "成就 %d / %d    ·    图鉴 %d / %d" % [meta.achievement_count(), meta.ACHIEVEMENTS.size(), meta.gu_codex_count(), ui.brotato.catalog.weapons.size()]
	th.tab_btn(ui, hits, "open_meta", Rect2(left, top + 584, 135, 45), "蛊界志  G", false, true, 16)
	th.txt_center(ui, "bold", Rect2(left + 144, top + 584, 232, 45), progress, 15, ink)
	if not str(meta.equipped_title).is_empty():
		th.txt_center(ui, "bold", Rect2(left, top + 633, 376, 30), str(meta.equipped_title), 14, accent)
	for hit in hits:
		ui.buttons.append({"rect":hit.rect, "action":hit.id, "enabled":hit.enabled})
	var footer := Rect2(0, vp.y - 79, vp.x, 79)
	ui.draw_rect(footer, Color("0a2528ed"))
	ui.draw_line(footer.position, Vector2(vp.x, footer.position.y), Color("c3a16c"), 1.5)
	var quality: String = ui.brotato.BATTLE_ART.DETAIL_NAMES[ui.brotato.detail]
	var actions := [["open_settings", "显示设置  F10"], ["open_theme", "主题配色"], ["graphics", "画质 · " + quality], ["help", "帮助  F1"]]
	for i in actions.size():
		var pos := Vector2(origin.x + 48 + i * 147, footer.position.y + 13)
		var r := Rect2(pos, Vector2(144, 52))
		var hot: bool = ui.register(r, actions[i][0])
		th.txt_center(ui, "bold", r, actions[i][1], 16, Color("f7cb82") if hot else Color("f8ebd3"))
		if i > 0:
			ui.art.diamond(ui, pos + Vector2(-2, 26), 3, Color("cda96c"), true)
	ui.brotato.heroes.title_cards(ui, ui.brotato.catalog.characters)


static func _entry(ui, hits: Array, r: Rect2, id: String, label: String, key: String, primary: bool) -> void:
	var th = ui.brotato.th
	var focus: bool = th._highlighted(ui, id, r)
	var fill := Color("155448") if primary else Color("253f40")
	var gold := Color("efd198")
	if focus:
		fill = fill.lightened(0.10)
	th.plaque(ui, r, fill, gold, true)
	var cy := r.get_center().y
	var mark := Vector2(r.position.x + 35, cy)
	ui.art.diamond(ui, mark, 10, gold)
	ui.art.diamond(ui, mark, 4, gold, true)
	th.txt(ui, "bold", Vector2(r.position.x + 66, cy + 8), label, 23, Color("fff3d9"))
	var key_box := Rect2(r.end.x - 86, cy - 15, 62, 30)
	th.txt_center(ui, "ui_bold", key_box, key, 15, gold)
	ui.draw_line(key_box.position - Vector2(6, -3), key_box.position + Vector2(-6, 27), Color(gold, 0.52), 1.0)
	hits.append({"rect":r, "id":id, "enabled":true})


static func help(ui) -> void:
	var th = ui.brotato.th
	var vp: Vector2 = ui.vp_size()
	var size := Vector2(minf(1240, vp.x - 28), minf(768, vp.y - 22))
	ui.shade()
	ui.buttons.clear()
	var book: Dictionary = th.draw_book_folio(ui, Rect2((vp - size) * 0.5, size))
	var left: Rect2 = book.left
	var right: Rect2 = book.right
	var header := Rect2(left.position + Vector2(10, 5), Vector2(left.size.x - 20, 92))
	th.landscape_band(ui, ui.art, header, "qingmao", "操作与玩法", "出征后按 F1 翻阅完整修行手册")
	th.txt(ui, "brush", right.position + Vector2(15, 48), "修行与行囊", 28, th.c("ink_title"))
	th.txt(ui, "ui", right.position + Vector2(16, 78), "波次间打开蛊师宝鉴，整备后继续出战。", 15, th.c("ink_muted"))
	var close := Rect2(right.end.x - 147, right.position.y + 12, 132, 45)
	var hits: Array = []
	th.seal_btn(ui, hits, "help", close, "合卷  [F1]", true, 15)
	ui.buttons.append({"rect": close, "action": "help", "enabled": true})
	var combat := [
		["走位与御蛊", "WASD 或方向键移动，空格腾挪。左键催蛊，按 M 切换自发御蛊。", "攻、防、移、辅各占一槽。Q 护体，E 控敌。"],
		["杀招凝聚", "右键催动杀招，也可按 1–4 指定招式。凝聚时受击可能中断并反噬，按 Q 护体稳招。", "提升魂魄和流派境界，修至一心多用可加快凝聚。"],
		["元海与气力", "真元耗尽时可用左键近身搏杀，消耗气力并回复少量真元。按 T 碎石补元，调息时注意走位。", "R 元海潮涌。X 越阶强催，须留意消耗与反噬。"],
		["追捕野蛊", "金圈敌人只剩三成气血时，双蛊分飞七秒。追近一只按 F 炼化，消耗 36 真元。", "方源可瞬炼，其他蛊师要留在圈内护持。"]]
	var journey := [
		["拾取与参悟", "击杀后靠近拾取元石，同时获得经验。波末剩余元石自动收入囊中。", "升级后挑选修行心得，可先比较强化前后的数值。"],
		["商铺补给", "在商铺锁定或刷新货品。同名同阶的蛊虫可二合一升转。", "替换同职能的非本命蛊时，可按回收价抵扣。"],
		["破转与炼蛊", "在「空窍突破」冲壁破转，在「道痕流派」研习心法。", "打开「炼蛊合炼」查看配方、材料与炉内进度。"],
		["画面与存档", "F10 设置，F11 全屏。F6 战斗布局，F7 视角，V 特效。", "F5 保存，F9 读档。Ctrl+F9 可读取问道进度。"]]
	_help_page(ui, th, left, combat)
	_help_page(ui, th, right, journey)


static func _help_page(ui, th, page: Rect2, rows: Array) -> void:
	var step := (page.size.y - 106.0) / rows.size()
	var width := page.size.x - 32.0
	for i in rows.size():
		var row: Array = rows[i]
		var at := page.position + Vector2(16, 106 + step * i)
		if i > 0:
			th.divider(ui, at.x, at.x + width, at.y, false)
		ui.art.diamond(ui, at + Vector2(6, 23), 5, th.c("accent"), true)
		th.txt(ui, "bold", at + Vector2(22, 30), row[0], 19, th.c("ink_title"))
		th.draw_wrapped(ui, "ui", at + Vector2(0, 57), width, row[1], 15, th.c("ink_primary"), 21, 2)
		th.draw_wrapped(ui, "ui", at + Vector2(0, 102), width, row[2], 14, th.c("accent"), 19, 1)
