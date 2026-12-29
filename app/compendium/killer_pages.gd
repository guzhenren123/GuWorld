extends RefCounted

const W = preload("res://rules/brotato/killer_weave.gd")
const Cast = preload("res://rules/brotato/weapon_and_km.gd")
const Combat = preload("res://rules/brotato/woven_combat.gd")
const Canon = preload("res://rules/brotato/canon_combat.gd")
const Cult = preload("res://rules/brotato/cultivation_v2.gd")
const Custom = preload("res://rules/brotato/custom_km_builder.gd")
const Style = preload("res://app/expedition_style.gd")


static func pager(ui, th, hits: Array, action: String, end: Vector2, index: int, count: int) -> void:
	var key := "weave:" + action + ":"
	Style.button(ui, th, hits, key + str(index - 1), Rect2(end - Vector2(130, 0), Vector2(36, 32)), "上", index > 0, false, 14)
	Style.button(ui, th, hits, key + str(index + 1), Rect2(end - Vector2(36, 0), Vector2(36, 32)), "下", index + 1 < count, false, 14)
	th.txt_center(ui, "bold", Rect2(end - Vector2(94, 0), Vector2(58, 32)), "%d / %d" % [index + 1, count], 14, th.c("ink_primary"))


static func _hints(ui, th, run, graph: Dictionary, selected: int, r: Rect2) -> void:
	var x := r.position.x
	var y := r.position.y
	var ink: Color = th.c("ink_primary")
	var accent: Color = th.accent_ink()
	th.txt(ui, "brush", Vector2(x, y + 27), "推演心诀", 25, th.c("ink_title"))
	th.txt_right(ui, "bold", Vector2(r.end.x, y + 25), Canon.mind_label(run), 16, accent)
	var hints := [
		["选蛊", "先备一只装配中的攻伐蛊。首只出手的攻伐蛊决定核心流派。"],
		["连线", "拖动蛊虫可移位。从加号拖到另一只蛊，或点加号再点目标。"],
		["分合", "一蛊可分多路。汇合等最慢一线，合并蛊性，只出手一次。"],
		["境界", "同道入门即可成招。核心道准大师（101）可接入已入门的辅道。"]]
	for i in hints.size():
		var p := Vector2(x, y + 66 + i * 80)
		Style.diamond(ui, p + Vector2(6, -6), 4, th.c("border_gold"))
		th.txt(ui, "bold", p + Vector2(20, 0), hints[i][0], 17, accent)
		th.draw_wrapped(ui, "body", p + Vector2(0, 23), r.size.x - 3, hints[i][1], 15, ink, 21, 2)
	th.divider(ui, x, r.end.x, y + 368, false)
	var lines := ["一转 4 位 · 二转开启第 5 位", "四转开启第 6 位", "右键蛊虫移除，右键连线断开。"]
	if selected >= 0 and selected < graph.ids.size():
		var id: String = graph.ids[selected]
		var path: String = W.definition(run, id).path
		var kind := W.role(run, id)
		var note: String = W.NATURES[W.nature(run, id)][1]
		match kind:
			"连催": note = "接一次出手，0.16 秒后再击 65%"
			"并催": note = "接两只同拍出手蛊，共占一心"
			"伏招": note = "接在两击间，4 秒内%s触发" % W.TRIGGERS[id]
			"常驻": note = "整招加持 · " + note
		lines = [W.gu_name(run, id) + " · " + W.badge(run, id),
			"%s熟练度 %.0f" % [run.path_name(path), Custom.path_proficiency(run.cult, path)], note]
	for i in lines.size():
		th.txt(ui, "bold" if i == 0 else "body", Vector2(x, y + 401 + i * 31), Style.fit(th, "body", lines[i], 15, r.size.x - 4), 15, accent if i == 0 else ink)


static func _details(run, step: Dictionary, result: Dictionary) -> Array:
	var lines := []
	if step.trigger != "":
		lines.append(["伏招  4 秒内%s触发" % step.trigger, true])
	if step.repeat:
		lines.append(["连催  0.16 秒后再击 65%", true])
	for link in step.links:
		if link in W.TRIADS.values():
			lines.append([link[0] + "  " + link[1], true])
	for link in step.links:
		if link not in W.TRIADS.values():
			lines.append([link[0] + "  " + link[1], true])
	if result.rank >= 3:
		lines.append(["三转  " + W.RANK_THREE[step.shape], true])
	if step.shape == "阵":
		lines.append(["叠阵  原地再震两次，各 65%", false])
	if step.gu in W.SUMMONERS:
		lines.append(["召唤  灵兽助战 3.2 秒", true])
	if W.role(run, step.gu) == "控场":
		lines.append(["控场  至多影响 %d 敌" % int(W.definition(run, step.gu).targets), true])
	if result.finisher:
		lines.append(["道痕  追加 35% 回响", true])
	var seen := []
	for id in [step.gu] + step.parents + step.sources:
		var tag := W.nature(run, id)
		if tag not in seen:
			lines.append([tag + "  " + W.NATURES[tag][1], false])
			seen.append(tag)
	return lines


static func preview(editor, ui, th, game, hits: Array, r: Rect2, center: Rect2, graph: Dictionary, plan: Dictionary) -> void:
	var run = game.run
	var x := r.position.x
	var y := r.position.y
	var title: Color = th.c("ink_title")
	var ink: Color = th.c("ink_primary")
	var accent: Color = th.accent_ink()
	if plan.error != "" or plan.steps.is_empty():
		_hints(ui, th, run, graph, editor.selected, r)
		var help := "拖动蛊虫移位   ·   加号连线   ·   重连断开   ·   右键移除"
		if not editor.can_edit(game):
			help = "休整时可在这里推演杀招"
		th.txt_center(ui, "body", Rect2(center.position.x, center.end.y - 56, center.size.x, 50), help, 16, ink)
		return
	editor.step_index = clampi(editor.step_index, 0, plan.steps.size() - 1)
	var w: float = center.size.x / plan.steps.size()
	for i in plan.steps.size():
		var s: Dictionary = plan.steps[i]
		var cell := Rect2(center.position.x + i * w, center.end.y - 57, w - 3, 55)
		var active: bool = i == editor.step_index
		Style.row(ui, th, cell, active)
		var label := "%d · %s" % [s.index + 1, W.gu_name(run, s.gu)] + (" ×2" if s.repeat else "")
		var parallel: bool = plan.steps.any(func(next): return next.index != s.index and next.trigger == s.trigger and next.at == s.at)
		var time := "%.2f 秒" % s.at + (" · 并" if parallel else "")
		if s.trigger != "":
			time = "%s+%.2f" % [s.trigger, s.at]
		th.txt_center(ui, "bold", Rect2(cell.position, Vector2(cell.size.x, 29)), Style.fit(th, "bold", label, 16, w - 16), 16, accent if active else title)
		th.txt_center(ui, "body", Rect2(cell.position + Vector2(0, 27), Vector2(cell.size.x, 24)), time, 14, ink)
		hits.append({"id": "weave:step:%d" % s.index, "rect": cell, "enabled": true})
	var step: Dictionary = plan.steps[editor.step_index]
	var battle: bool = game.phase == game.Phase.WAVE and game.sim != null
	var stats: Dictionary = game.sim.cached_stats if battle else run.compute_stats()
	var momentum := 1.0 + clampf(game.sim.gu_momentum / 100.0, 0, 1) * 0.6 if battle else 1.0
	var hit := Combat.resolve(run, step, stats, Cult.combat_essence_power(run.cult), momentum)
	var cost := Cast.killer_move_cost(run.cult, plan)
	var available := Cult.get_equivalent_essence(run.cult)
	var cd: float = Cast.killer_move_cooldown(run.cult, plan) + plan.tail
	var charge := Canon.killer_move_channel_duration(run, plan)
	th.txt(ui, "brush", Vector2(x, y + 29), Style.fit(th, "brush", plan.name, 25, r.size.x - 97), 25, title)
	var casts := int(plan.get("mastery_casts", 0))
	var mastery := "%s · %d" % [Custom.mastery_stage_name(casts), casts]
	th.txt_right(ui, "bold", Vector2(r.end.x, y + 26), mastery if plan.get("graph", false) else "旧蛊序", 15, accent)
	th.txt(ui, "bold", Vector2(x, y + 61), "耗元 %.1f / 现有 %.1f" % [cost, available], 17,
		accent if available + 0.0001 >= cost else th.ui_text_color("health"))
	th.txt(ui, "body", Vector2(x, y + 89), "凝招 %.2f 秒    冷却 %.2f 秒" % [charge, cd], 16, ink)
	var limits := "反噬损元 20%–60% · 魂伤 +12"
	if plan.get("graph", false):
		limits = "%s · 辅蛊 %d/%d · 跨道 %d" % [run.path_name(plan.path), plan.aux_count, Custom.max_aux_count(run, plan.path), plan.cross_path_count]
	th.txt(ui, "body", Vector2(x, y + 116), limits, 15, ink)
	th.divider(ui, x, r.end.x, y + 133, false)
	var label := "第 %d 击 · %s · %s" % [editor.step_index + 1, W.gu_name(run, step.gu), W.FORMS[step.shape].name]
	th.txt(ui, "bold", Vector2(x, y + 163), Style.fit(th, "bold", label, 18, r.size.x), 18, title)
	var extent := "射程 %d" % hit.range if step.shape == "斩" else "半径 %d" % hit.radius
	var damage := "预计首伤 %.1f   %s" % [hit.damage, extent]
	if step.trigger != "":
		damage = "触发 %.1f / 超时 %.1f" % [hit.damage * W.TRIGGER_POWER, hit.damage * W.TIMEOUT_POWER]
	th.txt(ui, "bold", Vector2(x, y + 192), damage, 16, accent)
	var sources := PackedStringArray()
	for id in step.parents:
		sources.append(W.gu_name(run, id))
	var carry := "传性  " + ("无" if sources.is_empty() else "、".join(sources))
	sources.clear()
	for id in step.sources:
		sources.append(W.gu_name(run, id))
	var support := "加持  " + ("无" if sources.is_empty() else "、".join(sources))
	th.txt(ui, "body", Vector2(x, y + 219), Style.fit(th, "body", carry, 15, r.size.x), 15, ink)
	th.txt(ui, "body", Vector2(x, y + 244), Style.fit(th, "body", support, 15, r.size.x), 15, ink)
	th.divider(ui, x, r.end.x, y + 260, false)
	var lines := _details(run, step, hit)
	if plan.get("graph", false):
		lines.append(["本击耗元 %.1f · %s" % [cost * step.cost / plan.essence_cost, extent], false])
		lines.append(["凝招反噬  损元 20%–60% · 魂伤 +12", false])
	var rows := maxi(2, floori((r.size.y - 305) / 28))
	var count := ceili(lines.size() / float(rows))
	editor.detail_page = clampi(editor.detail_page, 0, count - 1)
	th.txt(ui, "bold", Vector2(x, y + 291), "蛊性与联动", 17, title)
	if count > 1:
		pager(ui, th, hits, "detail", Vector2(r.end.x, y + 268), editor.detail_page, count)
	for i in mini(rows, lines.size() - editor.detail_page * rows):
		var line: Array = lines[i + editor.detail_page * rows]
		var p := Vector2(x + 14, y + 324 + i * 28)
		Style.diamond(ui, p - Vector2(9, 5), 3.4, accent if line[1] else th.c("border_gold"))
		var kind := "bold" if line[1] else "body"
		th.txt(ui, kind, p, Style.fit(th, kind, line[0], 15, r.size.x - 14), 15, accent if line[1] else ink)


static func guide(ui, th, hits: Array, r: Rect2, plan: Dictionary, page: int) -> void:
	var y := r.position.y + 60
	th.txt(ui, "brush", Vector2(r.position.x + 4, y + 26), "联动谱", 24, th.c("ink_title"))
	th.txt(ui, "body", Vector2(r.position.x + 109, y + 24), "同一击凑齐蛊性即可联动。高亮表示本式已触发。", 16, th.c("ink_primary"))
	pager(ui, th, hits, "guide", Vector2(r.end.x, y), page, 3)
	var book := {"同道": W.SAME_PATH, "同蛊性": W.SAME_NATURE}
	book.merge(W.TRIADS)
	book.merge(W.LINKS)
	var keys := book.keys()
	var activated := []
	for step in plan.steps:
		activated.append_array(step.links)
	var w := (r.size.x - 30) * 0.5
	var h := (r.size.y - 263) / 5
	Style.column_rule(ui, th, r.get_center().x, y + 52, y + 5 * h + 36)
	for i in mini(keys.size() - page * 10, 10):
		var key: String = keys[page * 10 + i]
		var link: Array = book[key]
		var row := Rect2(r.position.x + int(i / 5) * (w + 30), y + 45 + (i % 5) * h, w, h - 4)
		var active := link in activated
		Style.row(ui, th, row, active, false)
		var p := Vector2(row.position.x + 16, row.get_center().y + 6)
		th.txt(ui, "bold", p, key, 17, th.accent_ink())
		th.txt(ui, "bold", p + Vector2(92, 0), link[0], 18, th.c("ink_title"))
		th.txt(ui, "body", p + Vector2(216, 0), link[1], 16, th.c("ink_primary"))
	th.divider(ui, r.position.x, r.end.x, r.end.y - 145, false)
	var rules := [
		"分合  增幅沿箭头传递，常驻加持整式。出手相隔 0.32 秒，每击只传自身蛊性。交叉处不自动相连，汇合时同一蛊只算一次。",
		"催法  连催耗元 ×1.45，0.16 秒后再击 65%。并催接同拍两击，各多耗 4 元，合占一心。跨道每只耗元 +12%、凝招 +10%。",
		"伏招  穿隙、镜影蛊靠冲刺触发，猎印、偷袭蛊靠击杀触发。4 秒内触发后段威力 140%，超时 70%。两段独立增幅、传性。",
		"凝招  整式付费一次。受击反噬损失 20%–60% 耗元、气血与 12 魂伤，并进入半冷却。实战成招 5 / 15 次缩短凝招。"]
	for i in rules.size():
		th.txt(ui, "body", Vector2(r.position.x + 8, r.end.y - 115 + i * 33), rules[i], 16, th.c("ink_primary"))


static func codex(ui, paint, th, run, hits: Array, r: Rect2, page: int) -> void:
	var list: Array = run.defs.killer_moves
	var y := r.position.y + 60
	th.txt(ui, "brush", Vector2(r.position.x, y + 27), "传承图鉴", 25, th.c("ink_title"))
	th.txt(ui, "body", Vector2(r.position.x + 132, y + 24), "凡人杀招  %d 式   ·   集齐所需蛊虫自动领悟" % list.size(), 16, th.c("ink_primary"))
	pager(ui, th, hits, "codex", Vector2(r.end.x, y), page, ceili(list.size() / 10.0))
	var w := (r.size.x - 38) * 0.5
	var h := (r.end.y - y - 48) / 5
	Style.column_rule(ui, th, r.get_center().x, y + 58, r.end.y - 10)
	for i in mini(list.size() - page * 10, 10):
		var km: Dictionary = list[page * 10 + i]
		var row := Rect2(r.position.x + int(i / 5) * (w + 38), y + 44 + (i % 5) * h, w, h)
		var active: bool = run.killer_moves.any(func(m): return m.id == km.id)
		var p := row.position + Vector2(65, 23)
		var ink: Color = th.accent_ink() if active else th.c("ink_primary")
		Style.row(ui, th, row, active, false)
		paint.draw_file(ui, km.icon, row.position + Vector2(33, h * 0.5), Vector2.ONE * 51)
		var names := PackedStringArray()
		for req in km.required_gu:
			var number := int(req.get("count", 1))
			names.append(W.gu_name(run, req.gu_id) + (" ×%d" % number if number > 1 else ""))
		var title := "%s  ·  %s" % [km.name, run.path_name(km.path)]
		th.txt(ui, "bold", p, Style.fit(th, "bold", title, 17, w - 160), 17, th.c("ink_title"))
		th.txt_right(ui, "bold", Vector2(row.end.x - 6, p.y), "已领悟" if active else "待集齐", 14, ink)
		th.txt(ui, "body", p + Vector2(0, 23), Style.fit(th, "body", "、".join(names), 14, w - 70), 14, ink)
		th.draw_wrapped(ui, "body", p + Vector2(0, 45), w - 72, str(km.get("description", "")), 14, th.c("ink_muted"), 19, 2)
		if i % 5 != 4:
			th.divider(ui, row.position.x, row.end.x, row.end.y, false)
