extends RefCounted

# Out-of-run Codex, Career Stats, Milestone Achievements, and Unlock Viewer ("蛊界志").
# Purely informational / cosmetic — never grants permanent combat stat bonuses.

const EXTREME_ART = preload("res://app/extreme_art.gd")
const DIFFICULTY = preload("res://rules/brotato/difficulty.gd")

const TAB_NAMES: Array[String] = ["战绩总览", "成就碑", "蛊虫图鉴", "杀招与体质"]
const ROLE_FILTERS := [
	["all", "全部"],
	["attack", "攻伐"],
	["defense", "防御"],
	["movement", "移动"],
	["control", "辅助"],
]
const ACH_PER_PAGE := 8
const GU_PER_PAGE := 18
const KM_PER_PAGE := 8

var opened := false
var tab := 0
var ach_page := 0
var gu_page := 0
var gu_filter := "all"
var km_page := 0
var reset_armed := false
var _ext_cache = null


func open(start_tab: int = 0) -> void:
	opened = true
	tab = clampi(start_tab, 0, TAB_NAMES.size() - 1)
	reset_armed = false


func close() -> void:
	opened = false
	reset_armed = false


func handle_action(act: String, meta, defs) -> bool:
	if act == "open_meta":
		open(tab)
		return true
	if act == "meta_close":
		close()
		return true
	if not opened:
		return false
	if act.begins_with("meta_tab:"):
		tab = clampi(int(act.substr(9)), 0, TAB_NAMES.size() - 1)
		reset_armed = false
		return true
	if act == "meta_toggle_unlock_all":
		meta.set_unlock_all(not bool(meta.unlock_all))
		reset_armed = false
		return true
	if act == "meta_reset_arm":
		reset_armed = true
		return true
	if act == "meta_reset_confirm":
		if reset_armed:
			meta.reset_progress()
			reset_armed = false
		return true
	if act == "meta_reset_cancel":
		reset_armed = false
		return true
	if act.begins_with("meta_equip_title:"):
		var t := act.substr(17)
		if meta.equipped_title == t:
			meta.equip_title("")
		else:
			meta.equip_title(t)
		return true
	if act.begins_with("meta_ach_page:"):
		var last_p := maxi(0, ceili(float(meta.ACHIEVEMENTS.size()) / float(ACH_PER_PAGE)) - 1)
		ach_page = clampi(ach_page + int(act.substr(14)), 0, last_p)
		return true
	if act.begins_with("meta_gu_filter:"):
		gu_filter = act.substr(15)
		gu_page = 0
		return true
	if act.begins_with("meta_gu_page:"):
		var filtered := _filtered_gu(defs)
		var last_g := maxi(0, ceili(float(filtered.size()) / float(GU_PER_PAGE)) - 1)
		gu_page = clampi(gu_page + int(act.substr(13)), 0, last_g)
		return true
	if act.begins_with("meta_km_page:"):
		var last_k := maxi(0, ceili(float(defs.killer_moves.size()) / float(KM_PER_PAGE)) - 1)
		km_page = clampi(km_page + int(act.substr(13)), 0, last_k)
		return true
	return false


func _filtered_gu(defs) -> Array:
	var out: Array = []
	for w in defs.weapons:
		var role := str(w.get("kind", "attack"))
		if role in ["melee", "ranged"]:
			role = "attack"
		if gu_filter == "all" or role == gu_filter:
			out.append(w)
	return out


func render(ui: CanvasItem, paint, th, meta, defs, heroes, hits: Array, vp: Vector2) -> void:
	if not opened:
		return
	th.backdrop(ui, vp)
	var mcs: bool = th.is_mcs()
	var outer := Rect2(24, 18, vp.x - 48, vp.y - 36)
	var box: Rect2
	if mcs:
		box = th.draw_scroll_h(ui, outer)
	else:
		box = outer
		th.panel(ui, box, "bg_card", "border_gold", 1.2)
		th.frame(ui, box)

	var pad := 16.0
	var x0 := box.position.x + pad
	var inner_w := box.size.x - pad * 2.0
	var y := box.position.y + 10.0

	# Header
	th.txt(ui, "brush", Vector2(x0, y + 26), "蛊界志 · 传承与图鉴", 26, th.c("ink_title"))
	var subtitle := "纯记录与解锁系统 · 不增加任何永久战斗数值"
	if not str(meta.equipped_title).is_empty():
		subtitle = "当前称号：【%s】 · 纯记录与解锁，不加数值" % str(meta.equipped_title)
	th.txt(ui, "body", Vector2(x0 + 258, y + 24), subtitle, 12, th.c("accent"))
	th.seal_btn(ui, hits, "meta_close", Rect2(box.end.x - pad - 118, y, 118, 36), "返回 [Esc]", true, 13)

	# Tabs
	y += 46.0
	var tw := (inner_w - 24.0) / float(TAB_NAMES.size())
	for i in range(TAB_NAMES.size()):
		var tr := Rect2(x0 + float(i) * (tw + 8.0), y, tw, 38.0)
		var active := (i == tab)
		if mcs:
			th.tab_btn(ui, hits, "meta_tab:%d" % i, tr, TAB_NAMES[i], active, true, 14)
		else:
			th.btn(ui, hits, "meta_tab:%d" % i, tr, TAB_NAMES[i], active, true, active, 14)
	y += 46.0
	th.divider(ui, x0, box.end.x - pad, y - 4.0)

	var content_r := Rect2(x0, y + 6.0, inner_w, box.end.y - y - 16.0)
	match tab:
		0: _draw_overview(ui, paint, th, meta, defs, heroes, hits, content_r)
		1: _draw_achievements(ui, th, meta, hits, content_r)
		2: _draw_gu_codex(ui, paint, th, meta, defs, hits, content_r)
		3: _draw_km_physiques(ui, paint, th, meta, defs, hits, content_r)


func _draw_overview(ui: CanvasItem, _paint, th, meta, defs, heroes, hits: Array, area: Rect2) -> void:
	var x := area.position.x
	var y := area.position.y
	var w := area.size.x
	var st: Dictionary = meta.stats

	# 1. Career stat cards (2 x 4)
	var stat_items := [
		["守擂出征", "%d 局" % int(st["runs_played"]), "通关 %d 局" % int(st["runs_won"])],
		["守擂斩敌", "%d" % int(st["total_kills"]), "单局最高 %d" % int(st["best_kills_run"])],
		["最高波次", "第 %d 波" % int(st["best_wave"]), "共破 %d 波" % int(st["total_waves_cleared"])],
		["最高境界", "%d 转" % int(st["best_rank"]), "首领斩杀 %d" % int(st["bosses_slain"])],
		["野蛊炼化", "%d 只" % int(st["wild_gu_refined"]), "春秋回溯 %d 次" % int(st["cicada_rewinds"])],
		["圆环炼成", "%d 次" % int(st["orbit_refined_ok"]), "极品/异变 %d 次" % int(st["orbit_extreme_ok"])],
		["顽石解石", "%d 次" % int(st["rough_stones_opened"]), "累计领悟杀招 %d" % int(st["killer_moves_unlocked_total"])],
		["收录进度", "成就 %d/%d" % [meta.achievement_count(), meta.ACHIEVEMENTS.size()], "蛊虫 %d/%d · 杀招 %d/%d" % [meta.gu_codex_count(), defs.weapons.size(), meta.km_codex_count(), defs.killer_moves.size()]],
	]
	var cw := (w - 30.0) / 4.0
	for i in range(stat_items.size()):
		var item: Array = stat_items[i]
		var cr := Rect2(x + float(i % 4) * (cw + 10.0), y + float(int(i / 4)) * 74.0, cw, 64.0)
		th.panel(ui, cr, "bg_sidebar", "border_warm", 1.1)
		th.txt(ui, "body", cr.position + Vector2(12, 18), str(item[0]), 11, th.c("ink_muted"))
		th.txt(ui, "bold", cr.position + Vector2(12, 40), str(item[1]), 17, th.c("ink_title"))
		th.txt(ui, "body", cr.position + Vector2(12, 57), str(item[2]), 10, th.c("accent"))
	y += 150.0
	var dg: Dictionary = meta.dungeon_stats
	th.txt(ui, "bold", Vector2(x, y + 14), "南疆问道：%d 局 · 通关 %d 局 · 累计清房 %d · 击杀 %d · 最佳 %d 房" % [dg.runs_played, dg.runs_won, dg.total_rooms_cleared, dg.total_kills, dg.best_room], 12, th.c("accent"))
	y += 22.0

	# 2. Three Hero Clear Badges
	th.txt(ui, "bold", Vector2(x, y + 14), "三位蛊师守擂战绩", 14, th.c("ink_title"))
	y += 22.0
	var hw := (w - 20.0) / 3.0
	for hi in range(mini(3, defs.characters.size())):
		var ch: Dictionary = defs.characters[hi]
		var cid := str(ch["id"])
		var hr := Rect2(x + float(hi) * (hw + 10.0), y, hw, 82.0)
		var wins: int = meta.char_wins(cid)
		th.panel(ui, hr, "bg_card_alt" if wins > 0 else "bg_sidebar", "border_gold" if wins > 0 else "border_warm", 1.2)
		var form: Dictionary = heroes.current(ch)
		heroes.face(ui, ch, form, hr.position + Vector2(40, 41), Vector2(52, 52))
		th.txt(ui, "bold", hr.position + Vector2(78, 28), str(ch["name"]), 16, th.c("ink_title"))
		var status := "通关 %d 次 · 最高第 %d 波" % [wins, meta.char_best_wave(cid)]
		th.txt(ui, "body", hr.position + Vector2(78, 49), status, 11, th.c("accent") if wins > 0 else th.c("ink_muted"))
		var diffs: Array = meta.char_cleared_difficulties(cid)
		var dlabels: PackedStringArray = PackedStringArray()
		for did in DIFFICULTY.ORDER:
			if diffs.has(did):
				dlabels.append(str(DIFFICULTY.profile(did)["name"]))
		var dtxt := "已征服：" + " / ".join(dlabels) if not dlabels.is_empty() else "尚未通关"
		th.txt(ui, "body", hr.position + Vector2(78, 69), dtxt, 10, th.c("ink_muted"))
	y += 94.0

	# 3. Seven Arenas Status Grid
	th.txt(ui, "bold", Vector2(x, y + 14), "七大秘境解锁与通关徽章", 14, th.c("ink_title"))
	y += 22.0
	var aw := (w - 30.0) / 4.0
	for ai in range(defs.arenas.size()):
		var ar: Dictionary = defs.arenas[ai]
		var aid := str(ar["id"])
		var unlocked: bool = meta.is_arena_unlocked(aid)
		var wins: int = meta.arena_wins(aid)
		var r := Rect2(x + float(ai % 4) * (aw + 10.0), y + float(int(ai / 4)) * 78.0, aw, 68.0)
		th.panel(ui, r, "bg_card_alt" if wins > 0 else "bg_sidebar", "accent" if wins > 0 else ("border_gold" if unlocked else "border_warm"), 1.2)
		th.txt(ui, "bold", r.position + Vector2(12, 23), str(ar["name"]), 13, th.c("ink_title") if unlocked else th.c("ink_muted"))
		if unlocked:
			var hi_diff: String = meta.arena_highest_diff_label(aid)
			var info := "通关 %d 次 · 最高 %s" % [wins, hi_diff] if wins > 0 else "已解锁 · 最高第 %d 波" % meta.arena_best_wave(aid)
			th.txt(ui, "body", r.position + Vector2(12, 44), info, 11, th.c("accent") if wins > 0 else th.c("ink_primary"))
			if wins > 0:
				th.pill(ui, Rect2(r.end.x - 56, r.position.y + 8, 48, 18), "已破", th.c("cinnabar"), 10)
		else:
			th.draw_wrapped(ui, "body", r.position + Vector2(12, 42), r.size.x - 24, "未解锁：" + meta.arena_lock_hint(aid), 10, th.c("ink_muted"), 13.0, 2)

	# 4. Bottom controls: Unlock-All toggle & Safe Reset
	var by := area.end.y - 44.0
	th.divider(ui, x, area.end.x, by - 10.0, false)
	var ua_on: bool = bool(meta.unlock_all)
	th.btn(ui, hits, "meta_toggle_unlock_all", Rect2(x, by, 280, 40),
		"自由全解锁模式：" + ("已开启（点击恢复递进）" if ua_on else "已关闭（按原著解锁）"),
		ua_on, true, ua_on, 12)
	if not reset_armed:
		th.btn(ui, hits, "meta_reset_arm", Rect2(area.end.x - 168, by, 168, 40), "重置局外记录", false, true, false, 12)
	else:
		th.btn(ui, hits, "meta_reset_cancel", Rect2(area.end.x - 310, by, 130, 40), "取消", false, true, false, 12)
		th.btn(ui, hits, "meta_reset_confirm", Rect2(area.end.x - 170, by, 170, 40), "确认清空全部记录", true, true, true, 12)


func _draw_achievements(ui: CanvasItem, th, meta, hits: Array, area: Rect2) -> void:
	var x := area.position.x
	var y := area.position.y
	var w := area.size.x
	var total: int = meta.ACHIEVEMENTS.size()
	var done: int = meta.achievement_count()
	th.bar(ui, Rect2(x, y, w, 22), float(done) / maxf(1.0, float(total)), th.c("accent"),
		"里程碑成就：%d / %d（达成可解锁称号与内容，绝无数值加成）" % [done, total], 12)
	y += 34.0

	var start := ach_page * ACH_PER_PAGE
	var end := mini(total, start + ACH_PER_PAGE)
	var cw := (w - 16.0) * 0.5
	var ch := 102.0
	for idx in range(start, end):
		var local := idx - start
		var ach: Dictionary = meta.ACHIEVEMENTS[idx]
		var aid := str(ach["id"])
		var got: bool = meta.achievements.has(aid)
		var cr := Rect2(x + float(local % 2) * (cw + 16.0), y + float(int(local / 2)) * (ch + 10.0), cw, ch)
		th.panel(ui, cr, "bg_card_alt" if got else "bg_sidebar", "border_gold" if got else "border_warm", 1.5 if got else 1.0)
		if got:
			ui.draw_rect(Rect2(cr.position.x, cr.position.y, 4.0, cr.size.y), th.c("cinnabar"), true)
		th.pill(ui, Rect2(cr.position + Vector2(12, 10), Vector2(54, 20)), "已达成" if got else "未达成",
			th.c("cinnabar") if got else th.c("ink_muted"), 10)
		th.txt(ui, "bold", cr.position + Vector2(76, 25), str(ach["name"]), 16, th.c("ink_title") if got else th.c("ink_muted"))
		th.txt(ui, "body", cr.position + Vector2(14, 52), "条件：" + str(ach["desc"]), 12, th.c("ink_primary") if got else th.c("ink_muted"))
		th.txt(ui, "bold", cr.position + Vector2(14, 78), "收获：" + str(ach["unlock"]), 11, th.c("accent") if got else th.c("ink_muted"))
		var title := str(ach.get("title", ""))
		if got and not title.is_empty():
			var equipped: bool = (str(meta.equipped_title) == title)
			th.btn(ui, hits, "meta_equip_title:" + title, Rect2(cr.end.x - 106, cr.end.y - 40, 94, 30),
				"已佩戴" if equipped else "佩戴称号", equipped, true, equipped, 11)

	var last_p := maxi(0, ceili(float(total) / float(ACH_PER_PAGE)) - 1)
	_draw_pager(ui, th, hits, area, "meta_ach_page", ach_page, last_p)


func _draw_gu_codex(ui: CanvasItem, paint, th, meta, defs, hits: Array, area: Rect2) -> void:
	var x := area.position.x
	var y := area.position.y
	var w := area.size.x
	th.txt(ui, "bold", Vector2(x, y + 21), "蛊虫图鉴：%d / %d" % [meta.gu_codex_count(), defs.weapons.size()], 14, th.c("ink_title"))
	var fx := x + 210.0
	for rf in ROLE_FILTERS:
		var fid := str(rf[0])
		var active := (gu_filter == fid)
		th.btn(ui, hits, "meta_gu_filter:" + fid, Rect2(fx, y, 78, 32), str(rf[1]), active, true, active, 12)
		fx += 86.0
	y += 42.0

	var list := _filtered_gu(defs)
	var start := gu_page * GU_PER_PAGE
	var end := mini(list.size(), start + GU_PER_PAGE)
	var cols := 6
	var gap := 8.0
	var cw := (w - gap * float(cols - 1)) / float(cols)
	var ch := 124.0
	var gmap: Dictionary = meta.codex["gu"]
	for idx in range(start, end):
		var local := idx - start
		var wd: Dictionary = list[idx]
		var wid := str(wd.get("id", ""))
		var entry: Dictionary = gmap.get(wid, {})
		var seen := not entry.is_empty()
		var cr := Rect2(x + float(local % cols) * (cw + gap), y + float(int(local / cols)) * (ch + gap), cw, ch)
		th.panel(ui, cr, "bg_card_alt" if seen else "bg_sidebar", "border_gold" if (seen and int(entry.get("wins", 0)) > 0) else "border_warm", 1.2)
		var ic_r := Rect2(cr.position.x + (cw - 48.0) * 0.5, cr.position.y + 10, 48, 48)
		th.draw_jade_slot(ui, ic_r, Color.WHITE if seen else Color(0.55, 0.55, 0.55, 0.55))
		paint.draw_file(ui, str(wd.get("icon", "")), ic_r.get_center(), Vector2(36, 36),
			Color.WHITE if seen else Color(0.18, 0.18, 0.18, 0.55))
		var gname := str(wd.get("name", wid)).split("（")[0] if seen else "未收录"
		th.txt_center(ui, "bold", Rect2(cr.position.x + 4, cr.position.y + 66, cw - 8, 20), gname, 12,
			th.c("ink_title") if seen else th.c("ink_muted"))
		var p_id := str(wd.get("path", ""))
		var p_name := str(defs.paths.get("names", {}).get(p_id, p_id))
		th.txt_center(ui, "body", Rect2(cr.position.x + 4, cr.position.y + 86, cw - 8, 16), p_name, 10, th.c("ink_muted"))
		var sub := "最高%d转 · 胜%d" % [int(entry.get("max_rank", 1)), int(entry.get("wins", 0))] if seen else "局内获得记入"
		th.txt_center(ui, "body", Rect2(cr.position.x + 4, cr.position.y + 104, cw - 8, 16), sub, 10,
			th.c("accent") if seen else th.c("ink_muted"))

	var last_p := maxi(0, ceili(float(list.size()) / float(GU_PER_PAGE)) - 1)
	_draw_pager(ui, th, hits, area, "meta_gu_page", gu_page, last_p)


func _draw_km_physiques(ui: CanvasItem, paint, th, meta, defs, hits: Array, area: Rect2) -> void:
	var x := area.position.x
	var y := area.position.y
	var w := area.size.x
	var kmap: Dictionary = meta.codex["killer_moves"]
	th.txt(ui, "bold", Vector2(x, y + 16), "凡人杀招图鉴：%d / %d" % [meta.km_codex_count(), defs.killer_moves.size()], 14, th.c("ink_title"))
	y += 26.0
	var start := km_page * KM_PER_PAGE
	var end := mini(defs.killer_moves.size(), start + KM_PER_PAGE)
	var cols := 4
	var gap := 10.0
	var cw := (w - gap * float(cols - 1)) / float(cols)
	var ch := 88.0
	for idx in range(start, end):
		var local := idx - start
		var km: Dictionary = defs.killer_moves[idx]
		var kid := str(km.get("id", ""))
		var entry: Dictionary = kmap.get(kid, {})
		var seen := not entry.is_empty()
		var cr := Rect2(x + float(local % cols) * (cw + gap), y + float(int(local / cols)) * (ch + gap), cw, ch)
		th.panel(ui, cr, "bg_card_alt" if seen else "bg_sidebar", "border_gold" if seen else "border_warm", 1.2)
		var ic_r := Rect2(cr.position + Vector2(10, 18), Vector2(52, 52))
		th.draw_jade_slot(ui, ic_r, Color.WHITE if seen else Color(0.55, 0.55, 0.55, 0.55))
		paint.draw_file(ui, str(km.get("icon", "")), ic_r.get_center(), Vector2(38, 38),
			Color.WHITE if seen else Color(0.18, 0.18, 0.18, 0.55))
		th.txt(ui, "bold", cr.position + Vector2(72, 32), str(km.get("name", "")) if seen else "未领悟杀招", 13,
			th.c("ink_title") if seen else th.c("ink_muted"))
		var p_id := str(km.get("path", ""))
		var p_name := str(defs.paths.get("names", {}).get(p_id, p_id))
		var info := "%s · 通关 %d 次" % [p_name, int(entry.get("wins", 0))] if seen else ("%s · 集齐配方解锁" % p_name)
		th.txt(ui, "body", cr.position + Vector2(72, 56), info, 11, th.c("accent") if seen else th.c("ink_muted"))

	var last_k := maxi(0, ceili(float(defs.killer_moves.size()) / float(KM_PER_PAGE)) - 1)
	var py := y + 190.0
	th.btn(ui, hits, "meta_km_page:-1", Rect2(x, py, 108, 32), "← 上一页", false, km_page > 0, false, 12)
	th.txt_center(ui, "bold", Rect2(x + 116, py, 100, 32), "%d / %d" % [km_page + 1, last_k + 1], 12, th.c("ink_primary"))
	th.btn(ui, hits, "meta_km_page:1", Rect2(x + 224, py, 108, 32), "下一页 →", false, km_page < last_k, false, 12)

	# Eight Extreme Physiques
	var ey := py + 56.0
	if _ext_cache == null:
		_ext_cache = load("res://rules/brotato/mod_catalog_ext.gd").new()
		_ext_cache.ensure_loaded()
	var bodies: Array = _ext_cache.physiques.get("bodies", [])
	th.txt(ui, "bold", Vector2(x, ey), "八大十绝体收录：%d / %d" % [meta.physique_codex_count(), bodies.size()], 14, th.c("ink_title"))
	ey += 14.0
	var ew := (w - 30.0) / 4.0
	var pmap: Dictionary = meta.codex["physiques"]
	for i in range(bodies.size()):
		var b: Dictionary = bodies[i]
		var pkey := str(b["key"])
		var entry: Dictionary = pmap.get(pkey, {})
		var seen := not entry.is_empty()
		var er := Rect2(x + float(i % 4) * (ew + 10.0), ey + float(int(i / 4)) * 96.0, ew, 84.0)
		th.panel(ui, er, "bg_card_alt" if seen else "bg_sidebar", "border_gold" if seen else "border_warm", 1.2)
		var ip := Rect2(er.position + Vector2(10, 14), Vector2(56, 56))
		th.draw_jade_slot(ui, ip, Color.WHITE if seen else Color(0.55, 0.55, 0.55, 0.55))
		EXTREME_ART.emblem(ui, paint, pkey, ip.get_center(), 44.0)
		th.txt(ui, "bold", er.position + Vector2(76, 32), str(b["name"]), 13, th.c("ink_title") if seen else th.c("ink_muted"))
		var status := "已体验 · 通关 %d 次" % int(entry.get("wins", 0)) if seen else "尚未觉醒过此体质"
		th.txt(ui, "body", er.position + Vector2(76, 56), status, 11, th.c("accent") if seen else th.c("ink_muted"))


func _draw_pager(ui: CanvasItem, th, hits: Array, area: Rect2, action_prefix: String, page: int, last_page: int) -> void:
	var py := area.end.y - 40.0
	var cx := area.position.x + area.size.x * 0.5
	th.btn(ui, hits, "%s:-1" % action_prefix, Rect2(cx - 170, py, 110, 36), "← 上一页", false, page > 0, false, 12)
	th.txt_center(ui, "bold", Rect2(cx - 54, py, 108, 36), "第 %d / %d 页" % [page + 1, last_page + 1], 12, th.c("ink_primary"))
	th.btn(ui, hits, "%s:1" % action_prefix, Rect2(cx + 60, py, 110, 36), "下一页 →", false, page < last_page, false, 12)
