extends RefCounted

# 青茅备战大厅 HUD 与 5 个设施模态浮层

const DUNGEON_ART = preload("res://app/dungeon/dungeon_art.gd")
const HUB_SIM = preload("res://rules/hub/hub_sim.gd")
const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")

const GOLD := Color("f3d7a1")
const AQUA := Color("94dcb9")
const TEXT := Color("f4eee0")
const MUTED := Color("c2c4bd")
const INK := Color("111a1d")


static func _plate(ui: CanvasItem, rect: Rect2, rim: Color, bg_alpha: float = 0.84) -> void:
	ui.draw_rect(rect, Color(0.05, 0.09, 0.10, bg_alpha), true)
	ui.draw_rect(rect, rim, false, 1.4)


static func _hud_btn(ui: CanvasItem, hits: Array, id: String, rect: Rect2, label: String,
		th, rim: Color, active: bool = false, fsize: int = 12) -> void:
	var fill := Color(rim.r, rim.g, rim.b, 0.24) if active else Color(0.07, 0.12, 0.13, 0.88)
	ui.draw_rect(rect, fill, true)
	ui.draw_rect(rect, rim.lightened(0.2) if active else Color(rim, 0.72), false, 1.5 if active else 1.1)
	if not label.is_empty():
		th.txt_center(ui, "ui_bold", rect, label, fsize, TEXT if active else Color("e9e3d5"))
	hits.append({"id": id, "rect": rect, "enabled": true})


static func draw_hud(ctrl, ui: CanvasItem, brotato, vp: Vector2, touch_active: bool) -> void:
	var th = brotato.th
	var hs = ctrl.hub_sim
	var sim = hs.sim
	var hits: Array = ctrl.hits
	var rim := Color(AQUA, 0.78)
	var ch: Dictionary = hs.hub_run.char_def
	var form: Dictionary = brotato.heroes.current(ch)
	var wp_name := ""
	if not hs.hub_run.weapons.is_empty():
		var wid := str(hs.hub_run.weapons[0]["id"])
		wp_name = str(brotato.defs.weapons_by_id.get(wid, {}).get("name", wid))
	var diff_name := str(DIFFICULTY.profile(brotato.setup_difficulty)["name"])

	# 左上：大厅身份与当前配置
	var top_l := Rect2(16, 14, 386, 48)
	_plate(ui, top_l, rim)
	brotato.heroes.face(ui, ch, form, top_l.position + Vector2(26, 24), Vector2(34, 34))
	th.txt(ui, "brush", top_l.position + Vector2(52, 24), "青茅备战大厅", 19, GOLD)
	th.txt(ui, "ui", top_l.position + Vector2(52, 41),
		"%s · %s · %s" % [str(ch.get("name", "")), wp_name, diff_name], 11, MUTED)

	# 右上：快捷入口
	var rx := vp.x - 16.0
	_hud_btn(ui, hits, "hub_back_title", Rect2(rx - 86, 16, 86, 36), "返回标题", th, rim)
	rx -= 94.0
	_hud_btn(ui, hits, "open_settings", Rect2(rx - 78, 16, 78, 36), "设置", th, rim)
	rx -= 86.0
	_hud_btn(ui, hits, "hub_open_meta", Rect2(rx - 88, 16, 88, 36), "蛊界志 [G]", th, rim)
	rx -= 96.0
	_hud_btn(ui, hits, "hub_open_setup", Rect2(rx - 88, 16, 88, 36), "快速备战", th, Color(GOLD, 0.78))

	# 顶部中央：演武木桩实时 DPS 统计条
	var dps: float = hs.get_dummy_dps()
	var dps_w := 412.0
	var dps_r := Rect2((vp.x - dps_w) * 0.5, 14.0, dps_w, 48.0)
	var hot_dummy: bool = hs.has_recent_dummy_hits()
	_plate(ui, dps_r, Color(GOLD, 0.90) if hot_dummy else Color(rim, 0.60))
	th.txt(ui, "ui_bold", dps_r.position + Vector2(12, 19),
		"演武 · %s" % hs.dummy_mode_label(), 12, GOLD if hot_dummy else AQUA)
	th.txt(ui, "ui_bold", dps_r.position + Vector2(12, 39),
		"DPS %.0f   总伤 %.0f   最高 %.0f" % [dps, hs.dummy_total_damage, hs.dummy_max_hit], 12, TEXT)
	_hud_btn(ui, hits, "hub_dummy_cycle", Rect2(dps_r.end.x - 134, dps_r.position.y + 10, 62, 28), "换靶", th, rim, false, 11)
	_hud_btn(ui, hits, "hub_dummy_reset", Rect2(dps_r.end.x - 66, dps_r.position.y + 10, 56, 28), "重置", th, rim, false, 11)

	# 底部精简状态条（真元/耐力 + 操作提示）
	var bar_r := Rect2(20.0, vp.y - 54.0, 268.0, 36.0)
	if not touch_active:
		_plate(ui, bar_r, Color(rim, 0.58))
		var ess := float(hs.hub_run.cult.get("zhenyuan", 0.0))
		var cap := maxf(1.0, float(hs.hub_run.cult.get("zuida_zhenyuan", 440.0)))
		var stm := float(sim.stamina)
		ui.draw_rect(Rect2(bar_r.position + Vector2(12, 10), Vector2(124, 6)), Color(0.1, 0.16, 0.17), true)
		ui.draw_rect(Rect2(bar_r.position + Vector2(12, 10), Vector2(124 * clampf(ess / cap, 0.0, 1.0), 6)), Color("6dcbb0"), true)
		ui.draw_rect(Rect2(bar_r.position + Vector2(12, 22), Vector2(124, 6)), Color(0.1, 0.16, 0.17), true)
		ui.draw_rect(Rect2(bar_r.position + Vector2(12, 22), Vector2(124 * clampf(stm / 100.0, 0.0, 1.0), 6)), Color("e1ad59"), true)
		th.txt(ui, "ui", bar_r.position + Vector2(146, 22), "左键试招 · 空格冲刺", 11, MUTED)

	# 靠近建筑时的交互提示
	var has_near: bool = not hs.near_station.is_empty()
	if has_near and ctrl.modal.is_empty():
		var st: Dictionary = hs.near_station
		var acc := Color(str(st.get("accent", "#94dcb9")))
		var ptext := "[F] 交互 · %s（%s）" % [str(st["title"]), str(st["subtitle"])]
		var pw := maxf(290.0, float(ptext.length()) * 13.0 + 40.0)
		var pr := Rect2((vp.x - pw) * 0.5, vp.y - (118.0 if touch_active else 88.0), pw, 42.0)
		_plate(ui, pr, acc, 0.92)
		th.txt_center(ui, "ui_bold", pr, ptext, 14, acc.lightened(0.2))
		hits.append({"id": "hub_interact", "rect": pr, "enabled": true})

	# 安卓触控右下角大按钮（交互 / 冲刺 / 主动技）
	if touch_active and ctrl.modal.is_empty():
		var interact_rim := Color(str(hs.near_station.get("accent", "#94dcb9"))) if has_near else Color(MUTED, 0.45)
		var ir := Rect2(vp.x - 134, vp.y - 196, 114, 52)
		_hud_btn(ui, hits, "hub_interact", ir, "交互" if has_near else "靠近建筑", th, interact_rim, has_near, 15)
		_hud_btn(ui, hits, "hub_dash", Rect2(vp.x - 134, vp.y - 132, 114, 50), "冲刺", th, Color(GOLD, 0.85), false, 14)
		_hud_btn(ui, hits, "hub_right_skill", Rect2(vp.x - 258, vp.y - 132, 114, 50), "主动技", th, Color(AQUA, 0.85), false, 14)


static func draw_modal(ctrl, ui: CanvasItem, brotato, vp: Vector2) -> void:
	var modal := str(ctrl.modal)
	if modal.is_empty():
		return
	var th = brotato.th
	var hits: Array = ctrl.hits
	hits.clear()

	# 暗幕（点击弹窗外区域关闭）
	ui.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.015, 0.025, 0.032, 0.64), true)
	hits.append({"id": "hub_close", "rect": Rect2(Vector2.ZERO, vp), "enabled": true})

	match modal:
		"portal_survival":
			_draw_survival_portal(ctrl, ui, brotato, vp, th, hits)
		"portal_dungeon":
			_draw_dungeon_portal(ctrl, ui, brotato, vp, th, hits)
		"station_hero":
			_draw_hero_mirror(ctrl, ui, brotato, vp, th, hits)
		"station_gu":
			_draw_gu_shrine(ctrl, ui, brotato, vp, th, hits)
		"station_settings":
			_draw_settings_desk(ctrl, ui, brotato, vp, th, hits)


static func _modal_box(ui: CanvasItem, th, hits: Array, vp: Vector2, size: Vector2, title: String, subtitle: String) -> Rect2:
	var box := Rect2((vp - size) * 0.5, size)
	# 拦截弹窗内部点击，防止穿透到关闭遮罩
	hits.append({"id": "hub_noop", "rect": box, "enabled": true})
	th.panel(ui, box, "bg_card", "border_gold", 1.5)
	th.txt(ui, "brush", box.position + Vector2(24, 38), title, 26, th.c("ink_title"))
	th.txt(ui, "body", box.position + Vector2(24, 60), subtitle, 12, th.c("ink_muted"))
	th.btn(ui, hits, "hub_close", Rect2(box.end.x - 94, box.position.y + 18, 74, 32), "关闭 [Esc]", false, true, false, 11)
	th.divider(ui, box.position.x + 22, box.end.x - 22, box.position.y + 72)
	return box


static func _draw_survival_portal(ctrl, ui: CanvasItem, brotato, vp: Vector2, th, hits: Array) -> void:
	var box := _modal_box(ui, th, hits, vp, Vector2(820, 520), "秘境守擂门 · 出征准备",
		"土豆兄弟式 20 波限时生存 · 择定秘境与难度后踏入战场")
	var meta = brotato.meta
	var defs = brotato.defs

	th.txt(ui, "bold", box.position + Vector2(26, 96), "选择秘境战场", 14, th.c("ink_title"))
	var cols := 4
	var cw := (box.size.x - 52.0 - 30.0) / float(cols)
	for i in range(defs.arenas.size()):
		var ar: Dictionary = defs.arenas[i]
		var aid := str(ar.get("id", ""))
		var unlocked: bool = meta.is_arena_unlocked(aid)
		var sel: bool = (i == int(brotato.setup_arena))
		var r := Rect2(box.position.x + 26.0 + float(i % cols) * (cw + 10.0), box.position.y + 108.0 + float(int(i / cols)) * 96.0, cw, 86.0)
		th.panel(ui, r, "bg_card_alt" if sel else "bg_sidebar", "accent" if sel else ("border_warm" if unlocked else "border_muted"), 2.0 if sel else 1.1)
		th.txt(ui, "bold", r.position + Vector2(10, 24), str(ar.get("name", "")), 13, th.c("ink_title") if unlocked else th.c("ink_muted"))
		var sub := str(ar.get("boss", "")) if unlocked else "未解锁"
		th.txt(ui, "body", r.position + Vector2(10, 46), ("首领：" + sub) if unlocked else meta.arena_lock_hint(aid).left(14), 10, th.c("accent") if sel else th.c("ink_muted"))
		if not unlocked:
			th.draw_wrapped(ui, "body", r.position + Vector2(10, 56), r.size.x - 20, meta.arena_lock_hint(aid), 9, th.c("ink_muted"), 12.0, 2)
		hits.append({"id": "hub_arena:%d" % i, "rect": r, "enabled": true})

	# 难度
	var dy := box.position.y + 324.0
	th.txt(ui, "bold", Vector2(box.position.x + 26, dy), "选择挑战难度", 14, th.c("ink_title"))
	var dw := (box.size.x - 52.0 - 30.0) / 4.0
	for i in range(DIFFICULTY.ORDER.size()):
		var did: String = DIFFICULTY.ORDER[i]
		var prof: Dictionary = DIFFICULTY.profile(did)
		var unlocked_d: bool = meta.is_difficulty_unlocked(did)
		var sel_d: bool = (did == str(brotato.setup_difficulty))
		var dr := Rect2(box.position.x + 26.0 + float(i) * (dw + 10.0), dy + 12.0, dw, 58.0)
		th.panel(ui, dr, "bg_card_alt" if sel_d else "bg_sidebar", "accent" if sel_d else "border_warm", 2.0 if sel_d else 1.0)
		th.txt_center(ui, "bold", Rect2(dr.position.x, dr.position.y + 8, dr.size.x, 22),
			str(prof["name"]) + ("" if unlocked_d else "（锁）"), 14, th.c("ink_title") if unlocked_d else th.c("ink_muted"))
		th.txt_center(ui, "body", Rect2(dr.position.x, dr.position.y + 31, dr.size.x, 18),
			str(prof.get("label", "")) if unlocked_d else "需通关前一难度", 10, th.c("ink_muted"))
		hits.append({"id": "hub_diff:%s" % did, "rect": dr, "enabled": true})

	# 底部出发栏
	var launch_r := Rect2(box.end.x - 280, box.end.y - 68, 254, 48)
	th.seal_btn(ui, hits, "hub_launch_survival", launch_r, "踏入秘境守擂 · 出发", true, 16)
	th.tab_btn(ui, hits, "load_dungeon", Rect2(box.position.x + 26, box.end.y - 68, 254, 48),
		"续南疆问道 [Ctrl+F9]", false, FileAccess.file_exists(ui.dungeon_save_path), 14)
	th.txt(ui, "body", Vector2(box.position.x + 304, box.end.y - 30),
		"天机种子：%d" % int(brotato.setup_seed), 11, th.c("ink_muted"))
	if not str(ctrl.notice_text).is_empty():
		th.txt(ui, "bold", Vector2(box.position.x + 26, box.end.y - 64), str(ctrl.notice_text), 11, th.c("cinnabar"))


static func _draw_dungeon_portal(ctrl, ui: CanvasItem, brotato, vp: Vector2, th, hits: Array) -> void:
	var box := _modal_box(ui, th, hits, vp, Vector2(900, 572), "南疆问道",
		"四章四十房   ·   循蝶迹北行，靠近后按 F 或点按去向   ·   途中可随时展开舆图")
	var meta = brotato.meta
	var defs = brotato.defs

	th.txt(ui, "bold", box.position + Vector2(26, 98), "选择第 1 章起程秘境", 14, th.c("ink_title"))
	var starts: Array[String] = ["qingmao", "stone_forest"]
	var sw := (box.size.x - 52.0 - 16.0) * 0.5
	for i in range(starts.size()):
		var aid: String = starts[i]
		var ar: Dictionary = defs.arenas_by_id.get(aid, {})
		var sel: bool = (str(ctrl.setup_dungeon_arena) == aid)
		var r := Rect2(box.position.x + 26.0 + float(i) * (sw + 16.0), box.position.y + 112.0, sw, 204.0)
		DUNGEON_ART.panel(ui, r.grow(3), th.c("accent") if sel else th.c("border_warm"), INK, 4)
		var tint := Color.WHITE if sel else Color("bec6cc")
		ui.art.scene(ui, DUNGEON_ART.ROOT + aid + ".png", r, tint)
		ui.art.fade(ui, Rect2(r.end - Vector2(sw, 122), Vector2(sw, 122)), Color.TRANSPARENT, Color("071717f7"))
		th.txt(ui, "brush", r.position + Vector2(20, 152), DUNGEON_ART.AREAS[aid], 28, TEXT)
		th.txt(ui, "ui_bold", r.position + Vector2(21, 182), "章末首领   " + str(ar.get("boss", "大妖")), 15, GOLD)
		if sel:
			var mark := Rect2(r.end.x - 92, r.position.y + 13, 79, 32)
			DUNGEON_ART.panel(ui, mark, GOLD, Color("883526"))
			th.txt_center(ui, "ui_bold", mark, "起程地", 15, TEXT)
		hits.append({"id": "hub_dg_arena:%s" % aid, "rect": r, "enabled": true})

	var dy := box.position.y + 346.0
	th.txt(ui, "bold", Vector2(box.position.x + 26, dy), "选择挑战难度", 14, th.c("ink_title"))
	var dw := (box.size.x - 52.0 - 30.0) / 4.0
	for i in range(DIFFICULTY.ORDER.size()):
		var did: String = DIFFICULTY.ORDER[i]
		var prof: Dictionary = DIFFICULTY.profile(did)
		var unlocked_d: bool = meta.is_difficulty_unlocked(did)
		var sel_d: bool = (did == str(brotato.setup_difficulty))
		var dr := Rect2(box.position.x + 26.0 + float(i) * (dw + 10.0), dy + 12.0, dw, 58.0)
		th.panel(ui, dr, "bg_card_alt" if sel_d else "bg_sidebar", "accent" if sel_d else "border_warm", 2.0 if sel_d else 1.0)
		th.txt_center(ui, "bold", Rect2(dr.position.x, dr.position.y + 8, dr.size.x, 22),
			str(prof["name"]) + ("" if unlocked_d else "（锁）"), 14, th.c("ink_title") if unlocked_d else th.c("ink_muted"))
		th.txt_center(ui, "body", Rect2(dr.position.x, dr.position.y + 31, dr.size.x, 18),
			str(prof.get("label", "")) if unlocked_d else "需通关前一难度", 10, th.c("ink_muted"))
		hits.append({"id": "hub_diff:%s" % did, "rect": dr, "enabled": true})

	th.txt_center(ui, "ui_bold", Rect2(box.position + Vector2(26, 440), Vector2(box.size.x - 52, 38)),
		"青茅山 / 石林        →        黄龙江 / 白骨山        →        商家城 / 三叉山        →        狐仙福地",
		15, th.c("ink_muted"))

	th.seal_btn(ui, hits, "hub_launch_dungeon", Rect2(box.end.x - 280, box.end.y - 68, 254, 48), "踏入问道闯关 · 出发", true, 16)
	th.tab_btn(ui, hits, "load_dungeon", Rect2(box.position.x + 26, box.end.y - 68, 254, 48),
		"续南疆问道 [Ctrl+F9]", false, FileAccess.file_exists(ui.dungeon_save_path), 14)
	th.txt(ui, "body", Vector2(box.position.x + 304, box.end.y - 30),
		"天机种子：%d" % int(brotato.setup_seed), 11, th.c("ink_muted"))
	if not str(ctrl.notice_text).is_empty():
		th.txt(ui, "bold", Vector2(box.position.x + 26, box.end.y - 64), str(ctrl.notice_text), 11, th.c("cinnabar"))


static func _draw_hero_mirror(ctrl, ui: CanvasItem, brotato, vp: Vector2, th, hits: Array) -> void:
	var box := _modal_box(ui, th, hits, vp, Vector2(820, 470), "化形古铜仙镜 · 蛊师与形貌",
		"点选即刻在大厅中变身，换完转身即可试招")
	var defs = brotato.defs
	var heroes = brotato.heroes
	var cw := (box.size.x - 52.0 - 28.0) / 3.0
	for i in range(defs.characters.size()):
		var c: Dictionary = defs.characters[i]
		var form: Dictionary = heroes.current(c)
		var sel: bool = (i == int(brotato.setup_char))
		var r := Rect2(box.position.x + 26.0 + float(i) * (cw + 14.0), box.position.y + 92.0, cw, 286.0)
		th.panel(ui, r, "bg_card_alt" if sel else "bg_sidebar", "accent" if sel else "border_warm", 2.0 if sel else 1.1)
		heroes.face(ui, c, form, r.position + Vector2(r.size.x * 0.5, 62), Vector2(74, 74))
		th.txt_center(ui, "brush", Rect2(r.position.x, r.position.y + 106, r.size.x, 30), str(c.get("name", "")), 22, th.c("ink_title"))
		th.txt_center(ui, "bold", Rect2(r.position.x, r.position.y + 136, r.size.x, 20), str(form.get("label", "初始")), 12, th.c("accent"))
		th.draw_wrapped(ui, "body", r.position + Vector2(14, 168), r.size.x - 28, str(c.get("bio", c.get("description", ""))), 11, th.c("ink_primary"), 15.5, 4)
		th.btn(ui, hits, "hub_hero:%d" % i, Rect2(r.position.x + 14, r.end.y - 84, r.size.x - 28, 34), "当前蛊师" if sel else "切换此人", sel, true, sel, 12)
		th.btn(ui, hits, "hub_look:%d" % i, Rect2(r.position.x + 14, r.end.y - 44, r.size.x - 28, 30), "切换外观形貌", false, true, false, 11)
	th.tab_btn(ui, hits, "hub_open_gallery", Rect2(box.position.x + 26, box.end.y - 58, 170, 38), "查看蛊师列传 [H]", false, true, 12)
	th.seal_btn(ui, hits, "hub_close", Rect2(box.end.x - 196, box.end.y - 58, 170, 38), "完成 · 回大厅", true, 13)


static func _draw_gu_shrine(ctrl, ui: CanvasItem, brotato, vp: Vector2, th, hits: Array) -> void:
	var box := _modal_box(ui, th, hits, vp, Vector2(820, 470), "起手百蛊灵龛 · 起手蛊虫",
		"切换后大厅内立即换装，关闭面板即可对演武木桩试手感（遵循「蛊界志」解锁）")
	var ch: Dictionary = brotato.defs.characters[clampi(int(brotato.setup_char), 0, brotato.defs.characters.size() - 1)]
	var cid := str(ch.get("id", ""))
	var sws: Array = brotato._starting_weapons_for(ch)
	var meta = brotato.meta
	var cols := 3
	var cw := (box.size.x - 52.0 - 24.0) / float(cols)
	for i in range(sws.size()):
		var wid := str(sws[i])
		var wdef: Dictionary = brotato.defs.weapons_by_id.get(wid, {})
		var unlocked: bool = meta.is_starting_weapon_unlocked(cid, wid)
		var sel: bool = (i == int(brotato.setup_weapon))
		var r := Rect2(box.position.x + 26.0 + float(i % cols) * (cw + 12.0), box.position.y + 98.0 + float(int(i / cols)) * 140.0, cw, 128.0)
		th.panel(ui, r, "bg_card_alt" if sel else "bg_sidebar", "accent" if sel else "border_warm", 2.0 if sel else 1.1)
		if ui.art != null and ui.art.enabled:
			ui.art.draw_file(ui, str(wdef.get("icon", "")), r.position + Vector2(34, 38), Vector2(44, 44))
		th.txt(ui, "bold", r.position + Vector2(64, 32), str(wdef.get("name", wid)) + ("" if unlocked else "（锁）"), 15, th.c("ink_title") if unlocked else th.c("ink_muted"))
		var desc: String = str(wdef.get("description", "")) if unlocked else str(meta.starting_weapon_lock_hint(cid, wid))
		th.draw_wrapped(ui, "body", r.position + Vector2(12, 66), r.size.x - 24, desc, 10, th.c("ink_primary") if unlocked else th.c("ink_muted"), 14.0, 3)
		if sel:
			th.txt(ui, "bold", r.position + Vector2(12, r.size.y - 10), "已装配", 11, th.c("accent"))
		hits.append({"id": "hub_gu:%d" % i, "rect": r, "enabled": true})
	if not str(ctrl.notice_text).is_empty():
		th.txt(ui, "bold", Vector2(box.position.x + 26, box.end.y - 42), str(ctrl.notice_text), 12, th.c("cinnabar"))
	th.seal_btn(ui, hits, "hub_close", Rect2(box.end.x - 196, box.end.y - 58, 170, 38), "完成 · 去打木桩", true, 13)


static func _draw_settings_desk(ctrl, ui: CanvasItem, brotato, vp: Vector2, th, hits: Array) -> void:
	var box := _modal_box(ui, th, hits, vp, Vector2(740, 470), "天机星案 · 配置与演武靶",
		"调整难度、起局天机种子、演武木桩靶型及系统设置")
	var hs = ctrl.hub_sim
	var y := box.position.y + 94.0

	# 种子
	th.txt(ui, "bold", Vector2(box.position.x + 28, y + 22), "起局天机种子", 14, th.c("ink_title"))
	th.btn(ui, hits, "seed:-1", Rect2(box.position.x + 150, y, 40, 34), "−", false, true, false, 15)
	th.txt_center(ui, "bold", Rect2(box.position.x + 196, y, 120, 34), str(brotato.setup_seed), 16, th.c("ink_title"))
	th.btn(ui, hits, "seed:1", Rect2(box.position.x + 322, y, 40, 34), "+", false, true, false, 15)
	th.btn(ui, hits, "random", Rect2(box.position.x + 374, y, 88, 34), "换签", false, true, false, 12)

	# 靶型
	y += 58.0
	th.txt(ui, "bold", Vector2(box.position.x + 28, y + 24), "演武木桩靶型", 14, th.c("ink_title"))
	for i in range(HUB_SIM.DUMMY_MODES.size()):
		var dm: String = HUB_SIM.DUMMY_MODES[i]
		var active_d: bool = (hs.dummy_mode == dm)
		th.btn(ui, hits, "hub_dummy:%s" % dm, Rect2(box.position.x + 150 + float(i) * 140, y, 128, 38),
			str(HUB_SIM.DUMMY_LABELS[dm]), active_d, true, active_d, 13)

	# 难度
	y += 64.0
	th.txt(ui, "bold", Vector2(box.position.x + 28, y + 24), "默认挑战难度", 14, th.c("ink_title"))
	for i in range(DIFFICULTY.ORDER.size()):
		var did: String = DIFFICULTY.ORDER[i]
		var prof: Dictionary = DIFFICULTY.profile(did)
		var ul: bool = brotato.meta.is_difficulty_unlocked(did)
		var active_df: bool = (did == str(brotato.setup_difficulty))
		th.btn(ui, hits, "hub_diff:%s" % did, Rect2(box.position.x + 150 + float(i) * 132, y, 120, 38),
			str(prof["name"]) + ("" if ul else "（锁）"), active_df, true, active_df, 12)
	var cur_dm: String = str(brotato.setup_dao_mode)
	th.btn(ui, hits, "hub_dao_mode:casual", Rect2(box.position.x + 686, y, 92, 38), "休闲道途", cur_dm == "casual", true, cur_dm == "casual", 12)
	th.btn(ui, hits, "hub_dao_mode:hardcore", Rect2(box.position.x + 786, y, 92, 38), "硬核道途", cur_dm == "hardcore", true, cur_dm == "hardcore", 12)

	# 系统入口
	y += 72.0
	th.divider(ui, box.position.x + 28, box.end.x - 28, y - 10)
	var bw := (box.size.x - 56.0 - 30.0) / 4.0
	th.tab_btn(ui, hits, "open_settings", Rect2(box.position.x + 28, y + 8, bw, 42), "显示设置 [F10]", false, true, 12)
	th.tab_btn(ui, hits, "open_theme", Rect2(box.position.x + 28 + (bw + 10), y + 8, bw, 42), "主题配色", false, true, 12)
	th.tab_btn(ui, hits, "open_help", Rect2(box.position.x + 28 + (bw + 10) * 2, y + 8, bw, 42), "玩法帮助 [F1]", false, true, 12)
	th.tab_btn(ui, hits, "hub_open_setup", Rect2(box.position.x + 28 + (bw + 10) * 3, y + 8, bw, 42), "经典备战总览", false, true, 12)

	th.seal_btn(ui, hits, "hub_close", Rect2(box.end.x - 196, box.end.y - 58, 170, 38), "完成 · 回大厅", true, 13)
