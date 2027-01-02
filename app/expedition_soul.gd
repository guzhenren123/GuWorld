extends RefCounted

const SOUL = preload("res://rules/brotato/soul_system.gd")
const STYLE = preload("res://app/expedition_style.gd")
const METHODS := [
	{"id": "soul_nourish", "name": "凝炼壮魂", "icon": "soul_guide", "hint": "增长魂底，同时积累杂浊"},
	{"id": "soul_refine", "name": "澄魂祛杂", "icon": "ice_heart", "hint": "洗去杂浊，但会增加魂伤"},
	{"id": "soul_soothe", "name": "养魂安魄", "icon": "scatter_stop", "hint": "抚平魂伤，脱离重伤可恢复攻伐"},
]

var method := 0
var inspected_tier := -1
# Keep the actual before/after comparison visible until the player changes selection.
var receipt := {}


func reset() -> void:
	_select(0)


func _select(index: int, tier := -1) -> void:
	method = index
	inspected_tier = tier
	receipt.clear()


func step_selection(run: Object, kc: int) -> void:
	var delta := -1 if kc in [KEY_LEFT, KEY_UP] else 1
	if kc in [KEY_UP, KEY_DOWN]:
		_select(posmod(method + delta, METHODS.size()))
	elif kc in [KEY_LEFT, KEY_RIGHT]:
		var start := inspected_tier if inspected_tier >= 0 else SOUL.get_tier_index(run.soul.value)
		_select(method, posmod(start + delta, SOUL.TIERS.size()))


func _quote(run: Object, index: int) -> Dictionary:
	match METHODS[index].id:
		"soul_nourish": return SOUL.preview_nourish(run.soul, int(run.items.get("item_ri_guts_gu", 0)) > 0)
		"soul_refine": return SOUL.preview_refine(run.soul)
		_: return SOUL.preview_soothe(run.soul)


func _blocked(game, quote: Dictionary) -> String:
	if game.phase != game.Phase.SHOP:
		return "战中只读 · 到休整点可施行" if game.phase == game.Phase.WAVE else "当前只能查阅"
	if game.run.pending_perk_pick:
		return "请先选择破境天赋"
	if not quote.ok:
		return str(quote.reason)
	if game.run.gold < int(quote.price):
		return "还差 %d 元石" % (int(quote.price) - game.run.gold)
	return ""


func handle_action(act: String, game) -> String:
	if act.begins_with("exp_soul:method:"):
		_select(clampi(int(act.get_slice(":", 2)), 0, METHODS.size() - 1))
	elif act.begins_with("exp_soul:tier:"):
		var tier := clampi(int(act.get_slice(":", 2)), 0, SOUL.TIERS.size() - 1)
		_select(method, -1 if tier == inspected_tier else tier)
	elif act == "exp_soul:back":
		_select(method)
	elif act == METHODS[method].id and inspected_tier < 0 and receipt.is_empty():
		var run = game.run
		if not _blocked(game, _quote(run, method)).is_empty():
			return "ui"
		var before: Dictionary = run.soul.duplicate(true)
		var gold := int(run.gold)
		game.comp_ui.handle_action(act, run, game.ref_ui, game.tut_ui)
		if run.soul.shop_ops_wave > before.shop_ops_wave:
			receipt = {"soul": before, "gold": gold}
			return "save"
	return "ui"


func draw(ui: CanvasItem, paint, th, game, hits: Array, left: Rect2, mid: Rect2, right: Rect2, travel := false) -> void:
	var run = game.run
	var foot_y := left.end.y - 64.0
	for column in [left, mid]:
		var x := float(column.end.x) + (mid.position.x - left.end.x) * 0.5
		STYLE.column_rule(ui, th, x, left.position.y + 9, foot_y - 16)
	_draw_state(ui, paint, th, run, left)
	_draw_methods(ui, paint, th, run, hits, mid, travel)
	if inspected_tier >= 0:
		_draw_tier(ui, paint, th, game, run, hits, mid, right)
	else:
		_draw_preview(ui, th, game, hits, mid, right, travel)


func _draw_state(ui: CanvasItem, paint, th, run: Object, r: Rect2) -> void:
	var soul: Dictionary = run.soul
	var tier := SOUL.get_tier(soul.value)
	var hurt := SOUL.is_injured(soul)
	var ink: Color = th.ui_text_color("health" if hurt else "soul")
	var x := r.position.x
	var y := r.end.y - 250.0
	var ratio := (float(soul.value) - float(tier.min)) / maxf(1.0, tier.next_min - tier.min)
	STYLE.practice_state(ui, paint, th, r, SOUL.get_portrait_path(soul), true, tier.name,
		"魂底 %.0f / %.0f" % [soul.value, tier.next_min], ratio, ink)
	_pair(ui, th, r, y + 89, "杂浊", "%.0f%%" % soul.impurity, th.c("ink_primary"))
	_pair(ui, th, r, y + 122, "魂伤", ("重伤 · " if hurt else "") + SOUL.injury_label(soul), ink)
	_pair(ui, th, r, y + 161, "空窍", str(run.essence_stage_label()).get_slice("（", 0), th.ui_text_color("essence"))
	var req: Dictionary = run.next_attack_slot_soul_req()
	var goal := "攻击槽已全开" if req.is_empty() else "再得 %d 魂底开第 %d 攻槽" % [ceili(req.min - soul.value), req.slot]
	th.txt(ui, "bold", Vector2(x, r.end.y - 36), "已开 %d 个攻击槽" % run.attack_slot_cap(), 17, th.c("ink_title"))
	th.txt(ui, "body", Vector2(x, r.end.y - 10), goal, 16, th.accent_ink())


func _pair(ui: CanvasItem, th, r: Rect2, y: float, label: String, value: String, ink: Color) -> void:
	th.txt(ui, "body", Vector2(r.position.x, y), label, 17, th.c("ink_primary"))
	th.txt_right(ui, "bold", Vector2(r.end.x, y), value, 18, ink)


func _draw_methods(ui: CanvasItem, paint, th, run: Object, hits: Array, r: Rect2, travel: bool) -> void:
	var x := r.position.x
	var left := maxi(0, SOUL.MAX_SHOP_OPS_V2 - int(run.soul.shop_ops_wave))
	STYLE.section(ui, th, r, "魂魄修持", "修持预览" if travel else "本波余 %d / %d 次" % [left, SOUL.MAX_SHOP_OPS_V2])
	var step := (r.size.y - 251.0) / METHODS.size()
	for i in METHODS.size():
		var area := Rect2(x, r.position.y + 60 + step * i, r.size.x, step - 10)
		var active := method == i and inspected_tier < 0
		var quote := _quote(run, i)
		if active or area.has_point(ui.pointer):
			STYLE.row(ui, th, area, active)
		else:
			STYLE.plaque(ui, th, area, Color(th.c("bg_card"), 0.58), Color(th.c("border_gold"), 0.58))
		var y := area.get_center().y
		STYLE.action_icon(ui, paint, th, Vector2(x + 48, y), METHODS[i].icon, active)
		th.txt(ui, "bold", Vector2(x + 96, y - 8), METHODS[i].name, 21, th.accent_ink() if active else th.c("ink_title"))
		var price := "%d 元石" % quote.price
		paint.draw_file(ui, STYLE.STONE, Vector2(r.end.x - 32 - STYLE.measure(th, "bold", price, 17), y - 14), Vector2.ONE * 26)
		th.txt_right(ui, "bold", Vector2(r.end.x - 16, y - 8), price, 17, th.ui_text_color("gold"))
		th.txt(ui, "body", Vector2(x + 96, y + 23), METHODS[i].hint if quote.ok else quote.reason, 16,
			th.c("ink_primary") if quote.ok else th.c("ink_muted"))
		hits.append({"id": "exp_soul:method:%d" % i, "rect": area, "enabled": true})

	var tier_y := r.end.y - 145.0
	var current := SOUL.get_tier_index(run.soul.value)
	var caption := "已至最高魂境" if current == SOUL.TIERS.size() - 1 else "下一阶 · " + str(SOUL.TIERS[current + 1].name)
	th.txt(ui, "bold", Vector2(x, tier_y - 11), "七阶魂境", 18, th.c("ink_title"))
	th.txt_right(ui, "body", Vector2(r.end.x, tier_y - 11), caption, 16, th.c("ink_muted"))
	var width := r.size.x / SOUL.TIERS.size()
	var color: Color = th.ui_text_color("soul")
	ui.draw_line(Vector2(x + width / 2, tier_y + 23), Vector2(r.end.x - width / 2, tier_y + 23), th.c("border_warm"), 2)
	var tier_pos: Dictionary = SOUL.get_tier(run.soul.value)
	var fraction := (float(run.soul.value) - float(tier_pos.min)) / maxf(1.0, tier_pos.next_min - tier_pos.min)
	var progress := minf(current + fraction, SOUL.TIERS.size() - 1)
	ui.draw_line(Vector2(x + width / 2, tier_y + 23), Vector2(x + (progress + 0.5) * width, tier_y + 23), color, 3)
	for i in SOUL.TIERS.size():
		# Round shared edges once so adjacent targets cannot overlap by a fraction of a pixel.
		var start := roundf(x + i * width)
		var area := Rect2(start, tier_y, roundf(x + (i + 1) * width) - start, 72)
		var p := Vector2(area.get_center().x, tier_y + 23)
		var inspecting := inspected_tier == i or area.has_point(ui.pointer)
		var ink: Color = color if i <= current or inspecting else th.c("ink_muted")
		ui.draw_circle(p, 19, Color("332a47") if i <= current or inspecting else Color("4e545c"), true, -1, true)
		ui.draw_circle(p, 19, STYLE.GILT if i <= current else th.c("border_warm"), false, 1.4, true)
		paint.draw_file(ui, _tier_portrait(i), p, Vector2.ONE * 35, Color(Color.WHITE, 1.0 if i <= current or inspecting else 0.62))
		if inspecting or current == i:
			ui.draw_circle(p, 22, th.accent_ink() if inspecting else color, false, 2, true)
		if i == current:
			STYLE.diamond(ui, p - Vector2(0, 22), 4.5, th.c("border_gold"))
		th.txt_center(ui, "bold", Rect2(area.position + Vector2(0, 48), Vector2(width, 24)), "%d" % SOUL.TIERS[i].min, 16, ink)
		hits.append({"id": "exp_soul:tier:%d" % i, "rect": area, "enabled": true})


func _tier_portrait(i: int) -> String:
	return SOUL.get_portrait_path({"value": SOUL.TIERS[i].min})


func _draw_tier(ui: CanvasItem, paint, th, game, run: Object, hits: Array, mid: Rect2, r: Rect2) -> void:
	var tier: Dictionary = SOUL.TIERS[inspected_tier]
	var current := SOUL.get_tier_index(run.soul.value)
	var status := "当前魂境" if inspected_tier == current else "已达成"
	if inspected_tier > current:
		status = "尚差 %d 魂底" % ceili(tier.min - run.soul.value)
	th.txt(ui, "brush", r.position + Vector2(0, 31), tier.name, 28, th.ui_text_color("soul"))
	_draw_return_button(ui, th, game, hits, r)
	th.divider(ui, r.position.x, r.end.x, r.position.y + 49, false)
	var portrait := Rect2(r.position + Vector2(0, 60), Vector2(r.size.x, 142))
	STYLE.showcase(ui, paint, th, portrait, "stone_forest", Color("292241"), 58, true)
	paint.draw_file(ui, _tier_portrait(inspected_tier), portrait.get_center(), Vector2.ONE * 103)
	var rows := [
		["魂底门槛", "%d" % tier.min], ["气血上限", "+%d" % tier.max_hp],
		["攻伐威能", "+%d%%" % tier.pct], ["魂伤抗性", "%.0f%%" % (100 * tier.resist)],
		["魂兽上限", "%d 只" % tier.summon_cap], ["攻击槽", "%d 个" % run.attack_slots_for_tier(inspected_tier)],
	]
	for i in rows.size():
		var line := r.position.y + 239 + i * (r.size.y - 339) / 5
		_pair(ui, th, r, line, rows[i][0], rows[i][1], th.ui_text_color("soul"))
		if i < rows.size() - 1:
			th.divider(ui, r.position.x, r.end.x, line + 17, false)
	th.txt(ui, "bold", Vector2(mid.position.x, mid.end.y - 24), status + " · 仅查看本阶加成", 17, th.c("ink_primary"))
	STYLE.button(ui, th, hits, "exp_soul:back", Rect2(r.position.x, r.end.y - 55, r.size.x, 46),
		"返回" + str(METHODS[method].name))


func _draw_preview(ui: CanvasItem, th, game, hits: Array, mid: Rect2, r: Rect2, travel: bool) -> void:
	var run = game.run
	var quote := _quote(run, method)
	var applied := not receipt.is_empty()
	var before: Dictionary = receipt.get("soul", run.soul)
	var after: Dictionary = run.soul if applied else before.duplicate(true)
	if not applied and quote.ok:
		match METHODS[method].id:
			"soul_nourish": SOUL.shop_nourish(after, int(run.items.get("item_ri_guts_gu", 0)) > 0)
			"soul_refine": SOUL.shop_refine_impurity(after)
			"soul_soothe": SOUL.shop_soothe(after)
	var in_wave: bool = game.phase == game.Phase.WAVE and game.sim != null
	var temp: Dictionary = game.sim.trait_temp_stats if in_wave else {}
	var old: Dictionary = run.compute_stats(temp, "", {}, null, before)
	var projected: Dictionary = run.compute_stats(temp, "", {}, null, after)
	var tier := SOUL.get_tier(after.value)
	var old_slots := int(run.attack_slots_for_tier(SOUL.get_tier_index(before.value)))
	var slots := int(run.attack_slots_for_tier(tier.index))
	var risk := SOUL.is_injured(after) and not SOUL.is_injured(before)
	var rows := [
		["魂底", "%.0f" % before.value, "%.0f" % after.value],
		["杂浊", "%.0f%%" % before.impurity, "%.0f%%" % after.impurity],
		["魂伤", SOUL.injury_label(before), SOUL.injury_label(after)],
		["气血上限", str(old.max_hp), str(projected.max_hp)],
		["攻伐威能", run.format_stat_value("stat_percent_damage", old.percent_damage, true),
			run.format_stat_value("stat_percent_damage", projected.percent_damage, true)],
		["攻击槽", str(old_slots), str(slots)],
	]
	var x := r.position.x
	var y := r.position.y
	var compare := applied or bool(quote.ok)
	th.txt_center(ui, "brush", Rect2(x, y, 116, 46), METHODS[method].name, 26, th.c("ink_title"))
	_draw_return_button(ui, th, game, hits, r)
	var tag := Rect2(x + 121, y + 9, 64, 28)
	var status_ink: Color = th.accent_ink() if applied else th.ui_text_color("soul")
	STYLE.plaque(ui, th, tag, Color(status_ink, 0.08), Color(status_ink, 0.58), 5)
	th.txt_center(ui, "bold", tag, "已施行" if applied else "预览", 15, status_ink)
	th.divider(ui, x, r.end.x, y + 49, false)
	var from_x := r.end.x - 109.0
	th.txt(ui, "body", Vector2(x + 10, y + 79), "变化", 16, th.c("ink_muted"))
	th.txt_right(ui, "body", Vector2(from_x, y + 79), "施行前" if applied else "当前", 16, th.c("ink_muted"))
	th.txt_right(ui, "body", Vector2(r.end.x - 10, y + 79), "施行后", 16, th.c("ink_muted"))
	var step := (r.size.y - 246.0) / rows.size()
	for i in rows.size():
		var area := Rect2(x, y + 92 + i * step, r.size.x, step - 5)
		var line := area.get_center().y + 6
		var changed: bool = compare and rows[i][1] != rows[i][2]
		var ink: Color = th.accent_ink() if changed else th.c("ink_muted")
		if (i == 1 and after.impurity > before.impurity) or (i == 2 and after.injury > before.injury) or (risk and i == 4):
			ink = th.ui_text_color("health")
		if changed:
			STYLE.plaque(ui, th, area, Color(ink, 0.09), Color(ink, 0.35), 5)
			th.txt(ui, "body", Vector2(from_x + 13, line), "→", 17, ink)
		else:
			th.divider(ui, x + 8, r.end.x - 8, area.end.y, false)
		th.txt(ui, "body", Vector2(x + 10, line), rows[i][0], 17, th.c("ink_primary"))
		th.txt_right(ui, "body", Vector2(from_x, line), rows[i][1], 17, th.c("ink_primary"))
		th.txt_right(ui, "bold", Vector2(r.end.x - 10, line), rows[i][2] if compare else "—", 18, ink)

	var blocked := _blocked(game, quote)
	var gold := int(receipt.get("gold", run.gold))
	var balance := str(gold)
	if applied:
		balance = "%d → %d" % [gold, run.gold]
	elif compare:
		balance = "%d → %d" % [gold, gold - int(quote.price)] if gold >= int(quote.price) else "还差 %d" % (int(quote.price) - gold)
	_pair(ui, th, r.grow(-9), r.end.y - 120, "元石", balance, th.ui_text_color("gold"))
	var benefit := "吸收效率 %.0f%%" % (100 * SOUL.impurity_efficiency(after.impurity))
	if method == 0 and int(run.items.get("item_ri_guts_gu", 0)) > 0:
		benefit += " · 胆识蛊加持"
	if tier.index > SOUL.get_tier_index(before.value):
		benefit = "晋入%s" % tier.name
		if slots > old_slots:
			benefit += " · 开启第 %d 攻槽" % slots
	th.txt_center(ui, "bold", Rect2(x, r.end.y - 108, r.size.x, 38), benefit, 17, th.accent_ink())
	var message := "点选魂境可查看加成和开槽条件" if travel else "每种魂修每波限用一次"
	if risk:
		message = "%s重伤，攻伐威能降低 %d 个百分点" % ["已" if applied else "将", SOUL.INJURY_DAMAGE_PENALTY]
	elif SOUL.is_injured(before) and not SOUL.is_injured(after):
		message = "解除重伤，攻伐威能恢复 %d 个百分点" % SOUL.INJURY_DAMAGE_PENALTY
	elif SOUL.is_injured(after):
		message = "重伤中，攻伐威能降低 %d 个百分点" % SOUL.INJURY_DAMAGE_PENALTY
	var status := "已施行 · 可选择其他魂修" if applied else blocked
	if travel:
		status = "行旅卷中仅供查阅，不消耗元石"
	if status.is_empty():
		status = "确认消耗 %d 元石 · 1 次魂修" % quote.price
	th.txt(ui, "bold", Vector2(mid.position.x, r.end.y - 36), message, 16,
		th.ui_text_color("health") if SOUL.is_injured(after) else th.c("ink_primary"))
	th.txt(ui, "body", Vector2(mid.position.x, r.end.y - 10), status, 16, th.c("ink_primary"))
	if travel:
		return
	var enabled := not applied and blocked.is_empty()
	var label := "确认" + str(METHODS[method].name) if enabled else ("已施行" if applied else "暂不可施行")
	STYLE.button(ui, th, hits, METHODS[method].id, Rect2(x, r.end.y - 55, r.size.x, 46), label, enabled, true, 18)


func _draw_return_button(ui: CanvasItem, th, game, hits: Array, r: Rect2) -> void:
	if game.expedition.return_context.is_empty():
		return
	var opened: bool = int(game.expedition.return_context.selected_key.get_slice(":", 1)) < game.run.attack_slot_cap()
	STYLE.button(ui, th, hits, "exp_return", Rect2(r.end.x - 136, r.position.y, 136, 44),
		"回背包空槽" if opened else "回背包锁槽", true, false, 16)
