extends RefCounted

# Main's single-core moves keep their original IDs, roles, morphology,
# cooldowns and blueprint format. The same paper and drag handles display
# their fixed auxiliary-to-core connections.
const CUSTOM = preload("res://rules/brotato/custom_km_builder.gd")
const Canon = preload("res://rules/brotato/canon_combat.gd")
const Cast = preload("res://rules/brotato/weapon_and_km.gd")
const Style = preload("res://app/expedition_style.gd")
const Pages = preload("res://app/compendium/killer_pages.gd")
const NAMES := ["破锋式", "截步式", "惊涛式", "裂空式", "凝霜式", "镇魂式"]

var graph := {"ids": [], "edges": [], "points": [], "roles": []}
var morph := "cone"
var name_index := 0
var index := 0
var confirm_id := ""


func clear() -> void:
	for key in graph:
		graph[key].clear()


func recorded(run) -> Dictionary:
	var out := {"ids": [], "edges": [], "points": [], "roles": []}
	var list: Array = run.custom_killer_moves
	if list.is_empty():
		return out
	var km: Dictionary = list[clampi(index, 0, list.size() - 1)]
	var core := str(km.get("core_gu_id", ""))
	if not core.is_empty():
		out.ids.append(core)
	for aux in km.get("aux_list", []):
		if not aux is Dictionary:
			continue
		var gid := str(aux.get("gu_id", ""))
		if gid.is_empty():
			continue
		if not out.ids.is_empty():
			out.edges.append([out.ids.size(), 0])
		out.ids.append(gid)
		out.roles.append(str(aux.get("role", "finisher")))
	return out


func add(run, id: String) -> bool:
	if graph.ids.is_empty():
		if not run.defs.weapons_by_id.has(id) or run.is_utility_gu(id):
			return false
	else:
		if graph.ids.size() >= 4:
			return false
		graph.edges.append([graph.ids.size(), 0])
		graph.roles.append("finisher")
	graph.ids.append(id)
	return true


func _draft() -> Dictionary:
	var aux := []
	for i in graph.roles.size():
		aux.append({"gu_id": graph.ids[i + 1], "role": graph.roles[i]})
	return {"name": NAMES[name_index], "morphology": morph, "aux_list": aux,
		"core_gu_id": "" if graph.ids.is_empty() else graph.ids[0]}


func handle(editor, run, cmd: String, arg: String) -> String:
	match cmd:
		"role":
			var i: int = editor.selected - 1
			if i >= 0 and i < graph.roles.size():
				var order := CUSTOM.AUX_ROLE_ORDER
				graph.roles[i] = order[(order.find(graph.roles[i]) + 1) % order.size()]
		"morph":
			if CUSTOM.MORPHOLOGIES.has(arg) and CUSTOM.MORPHOLOGIES[arg].enabled:
				morph = arg
		"name":
			name_index = (name_index + 1) % NAMES.size()
		"forge":
			var prev := CUSTOM.validate_and_preview(run, _draft(), {}, true)
			if not prev.ok:
				editor.notice = prev.reason
				return "ui"
			var result: Dictionary = run.save_custom_km(_draft())
			if result.ok:
				index = run.custom_killer_moves.size() - 1
				editor.notice = "已定型 · " + result.km.name
				return "save"
		"rename", "delete":
			if index >= run.custom_killer_moves.size():
				return "ui"
			var id: String = run.custom_killer_moves[index].id
			if cmd == "rename":
				name_index = (name_index + 1) % NAMES.size()
				run.rename_custom_km(id, NAMES[name_index])
				editor.notice = "已更名 · 冷却不变"
			elif confirm_id != id:
				confirm_id = id
				editor.notice = "再次点击确认移除这式杀招"
				return "ui"
			else:
				confirm_id = ""
				run.delete_custom_km(id)
				index = mini(index, maxi(0, run.custom_killer_moves.size() - 1))
				editor.notice = "已移除单核式"
			return "save"
	return "ui"


func draw(editor, ui, th, run, hits: Array, r: Rect2, sheet: Rect2, center: Rect2, editable: bool) -> void:
	var x := r.position.x
	var y := r.position.y
	var ink: Color = th.c("ink_primary")
	var title: Color = th.c("ink_title")
	var accent: Color = th.accent_ink()
	var preview := CUSTOM.validate_and_preview(run, _draft(), {}, true)
	th.txt(ui, "brush", Vector2(x, y + 28), "单核 · " + NAMES[name_index], 23, title)
	Style.button(ui, th, hits, "weave:name", Rect2(r.end.x - 86, y + 1, 86, 34), "换招名", editable, false, 15)
	for i in 2:
		var key: String = CUSTOM.MORPH_ORDER[i]
		Style.tab(ui, th, hits, "weave:morph:" + key, Rect2(x + i * 135, y + 47, 132, 38), CUSTOM.MORPHOLOGIES[key].name, key == morph, 17)
		hits.back().enabled = editable
	if preview.ok:
		var km: Dictionary = preview.km
		var lines := [
			"威能 %.1f   半径 %d" % [km.damage, km.radius],
			"耗元 %.1f   凝招 %.2f 秒" % [Cast.killer_move_cost(run.cult, km), Canon.killer_move_channel_duration(run, km)],
			"冷却 %.2f 秒   跨道 %d" % [Cast.killer_move_cooldown(run.cult, km), km.cross_path_count],
			"辅蛊 %d / %d · %s" % [graph.roles.size(), preview.aux_cap, run.path_name(km.path)]]
		for i in lines.size():
			th.txt(ui, "body", Vector2(x, y + 121 + i * 31), lines[i], 16, ink)
	else:
		th.draw_wrapped(ui, "body", Vector2(x, y + 119), r.size.x - 4, preview.reason, 16, ink, 26, 4)
	th.divider(ui, x, r.end.x, y + 241, false)
	var list: Array = run.custom_killer_moves
	th.txt(ui, "bold", Vector2(x, y + 279), "已定型单核式", 17, title)
	if list.is_empty():
		th.txt(ui, "body", Vector2(x, y + 331), "尚未定型单核式", 16, th.c("ink_muted"))
	else:
		index = clampi(index, 0, list.size() - 1)
		Pages.pager(ui, th, hits, "library", Vector2(r.end.x, y + 256), index, list.size())
		var km: Dictionary = list[index]
		var casts: int = km.get("mastery_casts", 0)
		th.txt(ui, "bold", Vector2(x, y + 323), Style.fit(th, "bold", km.name, 18, r.size.x), 18, accent)
		var sub := "生效 · %s（%d 次）" % [CUSTOM.mastery_stage_name(casts), casts]
		if not km.get("active", false):
			sub = "暂停 · " + "、".join(km.get("missing", []))
		th.draw_wrapped(ui, "body", Vector2(x, y + 358), r.size.x, sub, 15, ink, 24, 2)
		Style.button(ui, th, hits, "weave:rename", Rect2(x, y + 412, 126, 40), "改名", editable, false, 16)
		Style.button(ui, th, hits, "weave:delete", Rect2(r.end.x - 126, y + 412, 126, 40), "确认移除" if confirm_id != "" else "移除招式", editable, false, 16)
	var hint := "护持稳招  ·  控场先手  ·  变阵扩面  ·  收势强化"
	th.txt_center(ui, "body", Rect2(center.position.x, center.end.y - 56, center.size.x, 50), hint, 16, ink)
	var note := "单核式 · 辅蛊自动连向核心，选中辅蛊可切换用途。当前开放扇斩、震环。"
	if not editable:
		note = "只读查阅 · 波间休整后可定型"
	elif editor.notice != "":
		note = editor.notice
	th.txt(ui, "body", Vector2(sheet.position.x, sheet.end.y - 17), Style.fit(th, "body", note, 16, sheet.size.x - 190), 16, ink)
	Style.button(ui, th, hits, "weave:forge", Rect2(sheet.end.x - 169, sheet.end.y - 45, 169, 44), "定型单核式", editable and preview.ok, true, 18)
