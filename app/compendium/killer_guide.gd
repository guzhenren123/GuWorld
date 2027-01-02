extends RefCounted

const W = preload("res://rules/brotato/killer_weave.gd")
const Links = preload("res://rules/brotato/weave_links.gd")
const Planner = preload("res://rules/brotato/weave_planner.gd")
const Pages = preload("res://app/compendium/killer_pages.gd")
const Style = preload("res://app/expedition_style.gd")
const PER_PAGE := 10
const RULES := [
	"分合  增幅沿箭头传递，常驻加持整式。出手相隔 0.32 秒，每击只传自身蛊性。交叉处不自动相连，汇合时同一蛊只算一次。",
	"催法  连催耗元 ×1.45，0.16 秒后再击 65%。并催接同拍两击，各多耗 4 元，合占一心。跨道每只耗元 +12%、凝招 +10%。",
	"伏招  穿隙、镜影蛊靠冲刺触发，猎印、偷袭蛊靠击杀触发。4 秒内触发后段威力 140%，超时 70%。两段独立增幅、传性。",
	"凝招  整式付费一次。受击反噬损失 20%–60% 耗元、气血与 12 魂伤，并进入半冷却。实战成招 5 / 15 次缩短凝招。"]

var entries := Links.catalog()
var from_book := false
var page := 0
var list_area := Rect2()
var key := ""
var options := {}
var offers := []
var offer_index := 0
var offer: Dictionary:
	get:
		return {} if offers.is_empty() else offers[offer_index]
var reason := ""
var examples := []
var changed := false


func open(run, index: int, book: bool) -> void:
	from_book = book
	page = clampi(index, 0, (entries.size() - 1) / PER_PAGE)
	key = ""
	clear_offers()
	options = Links.pool(run, [])


func clear_offers(message := "") -> void:
	offers = []
	offer_index = 0
	reason = message
	examples = []
	changed = false


func inspect(run, slot: int, graph: Dictionary, plan: Dictionary, choice: String, editable: bool, index := 0) -> void:
	if not entries.has(choice) or entries.keys().find(choice) / PER_PAGE != page:
		return
	key = choice
	clear_offers()
	# Solve only on a deliberate selection, never on a pointer redraw.
	if not editable or Links.strike(plan, entries[key]) >= 0:
		return
	var result := Links.suggest(run, slot, graph, key)
	offers = result.get("offers", [])
	if offers.is_empty():
		reason = result.reason
		options = Links.pool(run, graph.ids)
		examples = Links.examples(run, options, key)
		return
	offer_index = clampi(index, 0, offers.size() - 1)
	var stats: Dictionary = run.compute_stats()
	for candidate in offers:
		var preview := W.build(run, slot, candidate.graph)
		var estimate := Planner.forecast(run, preview, stats)
		candidate.summary = "第 %d 击 · %s触发    %s %.1f · 耗元 %.1f · 冷却 %.2f 秒" % [
			candidate.step + 1, W.gu_name(run, preview.steps[candidate.step].gu),
			"触发直伤" if estimate.trigger != "" else "整招直伤", estimate.direct, estimate.cost, estimate.cooldown]


func draw(editor, ui, th, run, hits: Array, r: Rect2, plan: Dictionary, editable: bool) -> void:
	var y := r.position.y + 60
	var origin: String = "招库" if from_book else "第%s式" % editor.ORDINAL[editor.slot]
	if plan.has("name"):
		origin += " · " + plan.name
		if W.requirements_blocker(run, plan) != "":
			origin += " · 暂停"
	th.txt(ui, "brush", Vector2(r.position.x + 4, y + 26), "联动谱", 24, th.c("ink_title"))
	th.txt(ui, "bold", Vector2(r.position.x + 109, y + 24), Style.fit(th, "bold", origin, 16, 231), 16, th.accent_ink())
	th.txt(ui, "body", Vector2(r.position.x + 352, y + 24), "点选条目查看搭配，高亮项可定位到触发联动的那一击。", 16, th.c("ink_primary"))
	Pages.pager(ui, th, hits, "guide", Vector2(r.end.x, y), page, ceili(entries.size() / float(PER_PAGE)))
	var keys := entries.keys()
	var w := (r.size.x - 30) * 0.5
	var h := (r.size.y - 263) / 5
	list_area = Rect2(r.position.x, y + 45, r.size.x, 5 * h)
	Style.column_rule(ui, th, r.get_center().x, y + 52, y + 5 * h + 36)
	for i in mini(keys.size() - page * PER_PAGE, PER_PAGE):
		var tag: String = keys[page * PER_PAGE + i]
		var link: Array = entries[tag]
		var row := Rect2(r.position.x + int(i / 5) * (w + 30), y + 45 + (i % 5) * h, w, h - 4)
		var step := Links.strike(plan, link)
		var status := "第 %d 击" % (step + 1) if step >= 0 else Links.missing(options, tag)
		Style.row(ui, th, row, step >= 0)
		if key == tag:
			th._stroke_closed(ui, th._chamfer_points(row.grow(-1), 6), th.accent_ink(), 1.4)
		var p := Vector2(row.position.x + 16, row.get_center().y + 6)
		th.txt(ui, "bold", p, tag, 17, th.accent_ink())
		th.txt(ui, "bold", p + Vector2(82, 0), link[0], 18, th.c("ink_title"))
		th.txt(ui, "body", p + Vector2(198, 0), link[1], 16, th.c("ink_primary"))
		th.txt_right(ui, "bold", Vector2(row.end.x - 13, p.y), "查看" if status == "" else status,
			15, th.accent_ink() if step >= 0 or status.is_empty() else th.c("ink_muted"))
		hits.append({"id": "weave:inspect:" + tag, "rect": row, "enabled": true})
	th.divider(ui, r.position.x, r.end.x, r.end.y - 145, false)
	if key.is_empty():
		for i in RULES.size():
			th.txt(ui, "body", Vector2(r.position.x + 8, r.end.y - 115 + i * 33), RULES[i], 16, th.c("ink_primary"))
	else:
		_details(editor, ui, th, run, hits, r, plan, editable)


func _details(editor, ui, th, run, hits: Array, r: Rect2, plan: Dictionary, editable: bool) -> void:
	var link: Array = entries[key]
	var step := Links.strike(plan, link)
	var p := Vector2(r.position.x + 8, r.end.y - 112)
	var width := r.size.x - 230
	var title := "%s  ·  %s    %s" % [link[0], key, link[1]]
	var note := "行旅中仅可查阅联动条件" if editor.travel_reader else "只读查阅 · 波间休整并完成天赋选择后可试配"
	var summary := "出手蛊、上击传性与加持蛊需在同一击凑齐。"
	var label := "试配到%s式" % editor.ORDINAL[editor.slot]
	var ids := []
	var ready := editable and not offers.is_empty()
	var multiple := ready and step < 0 and offers.size() > 1
	if step >= 0:
		var hit: Dictionary = plan.steps[step]
		ids = [hit.gu] + hit.parents + hit.sources
		summary = "第 %d 击 · %s出手，以下蛊虫共同参与本击的蛊性结算。" % [step + 1, W.gu_name(run, hit.gu)]
		note = "定位后可查看本击的传性、加持与联动明细。"
		label = "定位第 %d 击" % (step + 1)
	elif ready:
		if multiple:
			title += "     方案 %d / %d" % [offer_index + 1, offers.size()]
		ids = offer.graph.ids
		summary = offer.summary
		var verb := "保留原蛊和连线" if offer.keep else "另配一式"
		if from_book and offer.keep:
			verb = "保留招库原蛊和连线"
		note = "%s · 仅替换第%s式草稿，可撤销。上阵与招库不变。" % [verb, editor.ORDINAL[editor.slot]]
		if changed:
			note = "条件已变化，请核对新方案。 " + note
	elif editable:
		note = reason if reason != "" else "重新点选条目可试配"
		ids = examples
		if not examples.is_empty():
			summary = "配蛊示例 · 每种蛊性各列一只，优先展示当前可用的蛊虫。"
	th.txt(ui, "bold", p, title, 19, th.c("ink_title"))
	th.txt(ui, "body", p + Vector2(0, 34), summary, 16, th.c("ink_primary"))
	var names := PackedStringArray()
	for id in ids:
		var status := W.availability(run, id)
		var badge := W.badge(run, id).replace(" · ", "/") if status == "" else W.nature(run, id) + "（" + status + "）"
		names.append("%s·%s" % [W.gu_name(run, id), badge])
	var parts := "   ".join(names) if not names.is_empty() else "增幅沿箭头传性，常驻蛊加持整式。"
	# Keep every Gu name visible on long six-Gu recipes.
	if Style.measure(th, "body", parts, 16) > width:
		parts = "、".join(ids.map(func(id): return W.gu_name(run, id)))
	th.txt(ui, "body", p + Vector2(0, 69), Style.fit(th, "body", parts, 16, width), 16, th.accent_ink())
	th.txt(ui, "body", p + Vector2(0, 103), Style.fit(th, "body", note, 16, width), 16,
		th.ui_text_color("health") if editable and step < 0 and not ready else th.c("ink_primary"))
	var rules := Rect2(r.end.x - 182, r.end.y - 119, 174, 40)
	if multiple:
		rules.size.x = 78
		Style.button(ui, th, hits, "weave:variant", Rect2(r.end.x - 96, rules.position.y, 88, 40), "换方案", true, false, 16)
	Style.button(ui, th, hits, "weave:guide:%d" % page, rules, "规则" if multiple else "查看规则", true, false, 16)
	Style.button(ui, th, hits, "weave:locate" if step >= 0 else "weave:trial", Rect2(r.end.x - 182, r.end.y - 62, 174, 48),
		label, step >= 0 or ready, true, 18)
