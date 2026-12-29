extends RefCounted

# The menu holds a selection and transient effects only. DungeonSim owns the
# paid session, so closing a window cannot erase a furnace or allow a second one.
const ART = preload("res://app/dungeon/dungeon_art.gd")
const VIEW = preload("res://app/dungeon/dungeon_view.gd")
const REFINE = preload("res://rules/brotato/refinement_system.gd")
const ORBIT_UI = preload("res://app/refinement_ui.gd")
const GOLD := ART.GOLD
const JADE := ART.JADE
const TEXT := ART.CREAM

var opened := false
var confirm_abort := false
var ui := ORBIT_UI.new()
var page := 0
var selected := 0
var slot := 0
var style := "human"
var boost := false
var substitute := false
var feedback := ""


func reset(ds) -> void:
	ui.close()
	opened = false
	confirm_abort = false
	page = 0
	slot = 0
	selected = 0
	style = "human"
	boost = false
	substitute = false
	feedback = ""
	if ds != null and not ds.orbit.is_empty():
		opened = true
		ui.open_session(ds.orbit)


func open(ds) -> void:
	if not ds.can_refine():
		return
	reset(ds)
	opened = true
	var entries := _recipes(ds.run)
	for i in entries.size():
		if entries[i].get("input_weapon") == ds.run.weapons[0].id:
			selected = i
			return
	selected = entries.size() - 1


func _recipes(run) -> Array:
	var all: Dictionary = run.ext.recipes_full
	if page == 1:
		return all.liquor
	if page == 2:
		var rank := clampi(int(run.cult.get("zhuanshu", 1)), 1, all.relic.size())
		return [all.relic[rank - 1]] + all.aptitude
	var list: Array = all.canon_fusion.duplicate()
	var from_rank: int = run.get_weapon_gu_rank(run.weapons[slot])
	for rec in all.weapon_upgrade:
		if rec.from_rank == from_rank:
			list.append(rec)
			break
	return list


func _options() -> Dictionary:
	return {"weapon_slot": slot, "style": style, "use_dao_material": boost, "use_substitute": substitute}


func _resume(ds, idx: int) -> Dictionary:
	var eggs: Array = ds.run.refinement.embryos
	if idx < 0 or idx >= eggs.size():
		return {"ok": false, "reason": "蛊胚已取出"}
	var egg: Dictionary = eggs[idx]
	for category in REFINE.ORBIT_CATEGORIES:
		for rec in ds.run.ext.recipes_full.get(category, []):
			if rec.id == egg.recipe_id:
				var target := int(egg.get("weapon_slot", -1))
				return ds.open_furnace(rec, {"weapon_slot": slot if target < 0 else target,
					"style": egg.get("style", "human"), "resume_embryo_id": egg.id})
	return {"ok": false, "reason": "找不到对应的蛊方"}


func key_action(code: int, ds) -> String:
	if confirm_abort:
		return "dg_forge_cancel" if code == KEY_ESCAPE else ""
	if not ui.is_open():
		return "dg_forge_close" if code == KEY_ESCAPE else ""
	if ds.orbit.get("phase") == "done":
		return "dg_orb_done" if code in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] else ""
	match code:
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: return "dg_orb_drop"
		KEY_Q: return "dg_orb_steady"
		KEY_E: return "dg_orb_suppress"
		KEY_ESCAPE: return "dg_orb_back"
	return ""


func tick(dt: float, ds) -> void:
	if ui.is_open() and not confirm_abort:
		ui.tick(dt, ds.run, false)


# Return true only after a durable change, not on a selection or opening help.
func act(ds, game, action: String) -> bool:
	if not ds.can_refine():
		return false
	if ui.is_open():
		if confirm_abort:
			if action == "dg_forge_cancel":
				confirm_abort = false
				return false
			if action != "dg_forge_abort":
				return false
			confirm_abort = false
			action = "dg_orb_back"
		elif action == "dg_orb_back" and ds.orbit.phase == "orbiting":
			if ds.orbit.progress < 33.0 or ds.run.refinement.embryos.size() >= REFINE.MAX_EMBRYOS:
				confirm_abort = true
				return false
		if not action.begins_with("dg_orb_") or (action == "dg_orb_done" and ds.orbit.phase != "done"):
			return false
		var changed: bool = ui.handle_action(action.trim_prefix("dg_"), ds.run, game.tut_ui)
		if action in ["dg_orb_theme", "dg_orb_help"] or not changed:
			return false
		ds.orbit = ui.session
		if not ui.is_open() or ds.orbit.phase == "done":
			ds.sync_rest_inventory()
			slot = clampi(slot, 0, ds.run.weapons.size() - 1)
			selected = clampi(selected, 0, _recipes(ds.run).size() - 1)
		return true
	var run = ds.run
	var command := action.get_slice(":", 0)
	var arg := action.get_slice(":", 1)
	var result: Dictionary
	feedback = ""
	match command:
		"dg_forge_close":
			opened = false
		"dg_forge_page":
			page = clampi(arg.to_int(), 0, 2)
			selected = 0
		"dg_forge_recipe":
			selected = clampi(arg.to_int(), 0, _recipes(run).size() - 1)
		"dg_forge_slot":
			slot = (slot + 1) % run.weapons.size()
			selected = mini(selected, _recipes(run).size() - 1)
		"dg_forge_style":
			if not REFINE.can_use_hairy_style(run.refinement, int(run.insight.get("refinement", 0)), run.cult):
				feedback = "毛民流需炼道熟练度 301 或炼道心得 25"
			else:
				style = "hairy" if style == "human" else "human"
		"dg_forge_sub":
			substitute = not substitute
		"dg_forge_boost":
			boost = not boost
		"dg_forge_begin":
			result = ds.open_furnace(_recipes(run)[selected], _options())
		"dg_forge_resume":
			result = _resume(ds, arg.to_int())
		"dg_forge_buy":
			result = ds.buy_chapter1_supply()
		_:
			return false
	if result.is_empty():
		return false
	if not result.get("ok", false):
		feedback = str(result.get("reason", "开炉未成"))
		return false
	if not ds.orbit.is_empty():
		ui.open_session(ds.orbit)
	else:
		feedback = str(result.get("message", ""))
	return true


func draw(ctrl, desk: CanvasItem, game, vp: Vector2) -> void:
	var ds = ctrl.dsim
	var hits: Array = ctrl.hits
	var th = game.th
	hits.clear()
	if ui.is_open():
		ui.draw(desk, desk.art, th, hits, vp, true)
		for hit in hits:
			hit.id = "dg_" + str(hit.id)
		if confirm_abort:
			hits.clear()
			desk.draw_rect(Rect2(Vector2.ZERO, vp), Color("051012ce"))
			var r := Rect2(vp * 0.5 - Vector2(234, 99), Vector2(468, 198))
			ART.panel(desk, r, GOLD, ART.INK)
			var reason := "蛊胚已满" if ds.orbit.progress >= 33.0 else "进度未满 33%"
			th.txt_center(desk, "brush", Rect2(r.position + Vector2(0, 22), Vector2(468, 42)), "中止炼蛊", 26, TEXT)
			th.txt_center(desk, "ui", Rect2(r.position + Vector2(0, 66), Vector2(468, 34)), reason + "，中止会失去本炉进度和已付材料。", 16, GOLD)
			VIEW._btn(desk, hits, "dg_forge_cancel", Rect2(r.position + Vector2(24, 124), Vector2(200, 48)), "继续炼制", th, JADE, true, 16)
			VIEW._btn(desk, hits, "dg_forge_abort", Rect2(r.position + Vector2(244, 124), Vector2(200, 48)), "确认中止", th, VIEW.HEALTH, false, 16)
		return
	_draw_book(ds, desk, th, hits, vp)


func _draw_book(ds, desk: CanvasItem, th, hits: Array, vp: Vector2) -> void:
	var run = ds.run
	var ref: Dictionary = run.refinement
	var entries := _recipes(run)
	var recipe: Dictionary = entries[selected]
	var quote: Dictionary = run.preview_recipe_check(recipe, _options())
	var size := Vector2(976, 594)
	var box := Rect2((vp - size) * 0.5, size)
	var p := box.position
	desk.draw_rect(Rect2(Vector2.ZERO, vp), Color("020e10b2"))
	ART.panel(desk, box, GOLD, Color("0b1d1ffb"), 14)
	th.txt(desk, "brush", p + Vector2(28, 53), "炼蛊石室", 32, GOLD)
	var mats: Dictionary = ref.materials
	var resources := "元石  %d      凡材  %d      灵材  %d      珍材  %d" % [run.gold, mats.mortal, mats.spirit, mats.rare]
	th.txt(desk, "ui_bold", p + Vector2(242, 46), resources, 17, TEXT)
	VIEW._btn(desk, hits, "dg_forge_close", Rect2(p + Vector2(810, 18), Vector2(142, 44)), "返回石室", th, GOLD)
	desk.draw_line(p + Vector2(27, 78), p + Vector2(949, 78), Color(GOLD, 0.55), 1.4)
	for i in 3:
		var tab := Rect2(p + Vector2(26 + i * 100, 99), Vector2(94, 43))
		VIEW._btn(desk, hits, "dg_forge_page:%d" % i, tab, ["合炼 / 升炼", "酒虫", "修行"][i], th, GOLD, page == i, 14)
	for i in entries.size():
		var row := Rect2(p + Vector2(26, 155 + i * 57), Vector2(294, 49))
		var name: String = entries[i].name
		VIEW._btn(desk, hits, "dg_forge_recipe:%d" % i, row, name, th, JADE if i == selected else Color("718f88"), i == selected, 16)
	var gu_name: String = run.defs.weapons_by_id[run.weapons[slot].id].name
	var target := "主蛊 %d   %s   /   切换" % [slot + 1, gu_name] if run.weapons.size() > 1 else "主蛊   " + gu_name
	VIEW._btn(desk, hits, "dg_forge_slot", Rect2(p + Vector2(26, 450), Vector2(294, 46)), target, th, GOLD)
	var supply: Dictionary = ds.chapter1_supply()
	if not supply.is_empty():
		VIEW._btn(desk, hits, "dg_forge_buy", Rect2(p + Vector2(26, 512), Vector2(294, 54)), "补货   %s  ·  %d 元石" % [supply.name.get_slice("（", 0), supply.cost], th, JADE, true, 15)
	else:
		th.txt_center(desk, "ui", Rect2(p + Vector2(26, 512), Vector2(294, 54)), "凡材可在商家坊市补充", 14, VIEW.MUTED)
	_draw_recipe(ds, desk, th, hits, p + Vector2(346, 99), recipe, quote)


func _draw_recipe(ds, desk: CanvasItem, th, hits: Array, p: Vector2, recipe: Dictionary, q: Dictionary) -> void:
	var hero := Rect2(p, Vector2(604, 136))
	desk.art.scene(desk, ART.ROOT + "forge_room.png", hero, Color("e4c19d"))
	desk.art.fade(desk, hero, Color("12171561"), Color("061718f8"))
	desk.draw_rect(hero, Color(GOLD, 0.60), false, 1.2)
	th.txt(desk, "brush", p + Vector2(18, 46), recipe.name, 27, TEXT)
	th.draw_wrapped(desk, "ui_bold", p + Vector2(20, 84), 564, recipe.get("desc", ""), 16, TEXT, 25.0, 2)
	for i in 3:
		var tag := ["dg_forge_style", "dg_forge_sub", "dg_forge_boost"][i] as String
		var labels := ["人族流   ·   切换" if style == "human" else "毛民流   ·   切换", "道材抵 1 份凡材", "同道助炼 +5%"]
		var on: bool = [style == "hairy", substitute, boost][i]
		var rect := Rect2(p + Vector2(205 * i, 151), Vector2(194, 44))
		VIEW._btn(desk, hits, tag, rect, labels[i] + ("   开" if i > 0 and on else ""), th, JADE, on, 15)
	var line := str(q.get("reason", ""))
	if q.ok:
		var parts := PackedStringArray(["%d 元石" % q.gold])
		for k in REFINE.MATERIAL_KEYS:
			if q.materials.get(k, 0) > 0:
				parts.append("%d %s" % [q.materials[k], REFINE.MATERIAL_NAMES[k]])
		if q.dao_count > 0:
			parts.append("%d 同道材" % q.dao_count)
		line = "   ·   ".join(parts) + "      躁动 %d     成率 %.0f%%" % [q.start_agitation, q.current_chance * 100]
	th.txt(desk, "ui_bold", p + Vector2(2, 231), line, 17, GOLD if q.ok else Color("ffb298"))
	var hint := str(q.get("worst_risk", "可返回石室补货，或直接前往北门。"))
	if q.ok and recipe.category in ["weapon_upgrade", "canon_fusion"] and int(recipe.get("rank", 1)) > int(ds.run.cult.zhuanshu):
		hint = "成品越阶 · 可贴身搏击，或按 X 强催（耗元 ×2.2，有反噬风险）"
	if q.get("pity_guaranteed", false):
		hint = "本炉保底必成"
	th.txt(desk, "ui", p + Vector2(2, 264), feedback if not feedback.is_empty() else hint, 14, JADE if feedback else VIEW.MUTED)
	var start := Rect2(p + Vector2(0, 287), Vector2(604, 56))
	if q.ok:
		VIEW._btn(desk, hits, "dg_forge_begin", start, "开 炉   ·   支付 %d 元石" % q.gold, th, GOLD, true, 19)
	else:
		ART.panel(desk, start, Color("586e68"), Color("152929"))
		th.txt_center(desk, "ui_bold", start, "暂无法开炉", 17, VIEW.MUTED)
	var eggs: Array = ds.run.refinement.embryos
	if eggs.is_empty():
		th.txt(desk, "ui", p + Vector2(2, 395), "完成至少 33% 后可封胚，回到任意石室免费续炼。", 15, VIEW.MUTED)
	else:
		for i in mini(REFINE.MAX_EMBRYOS, eggs.size()):
			var pos := p + Vector2((i % 2) * 306, 357 + int(i / 2) * 54)
			var title := "续炼   %s   %.0f%%" % [eggs[i].name, eggs[i].progress]
			VIEW._btn(desk, hits, "dg_forge_resume:%d" % i, Rect2(pos, Vector2(298, 48)), title, th, JADE)
