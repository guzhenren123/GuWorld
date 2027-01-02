extends "res://app/growth/integration/travel_ink.gd"

const Menu = preload("res://app/growth/integration/journey_menu.gd")
const FieldHud = preload("res://app/growth/integration/field_hud.gd")
const TravelBook = preload("res://app/growth/integration/travel_book.gd")
const PAGE_SIZE := Menu.PAGE_SIZE
const COLUMN := 390
const MARGIN := 20
const ROOM_ART := {
	"gu_room": "res://art/mod/hub/hub_portal_survival.png",
	"mine_room": "res://art/mod/ui/primeval_mine.png",
	"relic_room": "res://art/mod/ui/ui_seal_emblem.png",
	"shop_room": "res://art/mod/ui/primeval_stone.png",
	"forge_room": "res://art/mod/ui/ui_refine_furnace.png",
	"event_room": "res://art/mod/ui/ui_tab_dao.png",
	"elite_room": "res://art/mod/ui/ui_tab_killermove.png",
	"boss_room": "res://art/mod/dungeon/boss.png",
}


static func slots(ui, ctrl) -> void:
	Menu.slots(ui, ctrl)


static func pause(ui, ctrl) -> void:
	Menu.pause(ui, ctrl)


static func retreat(ui, ctrl) -> void:
	Menu.retreat(ui, ctrl)


static func hud(ui, ctrl) -> void:
	var vp: Vector2 = ui.vp_size()
	var touch = ui.touch_controls
	var idle: bool = touch.move_touch_id == -1 and not touch.aim_held
	if touch.is_active() and not idle:
		# Gestures are in field coordinates. Keep active controls under menus.
		touch.draw(ui, ui.brotato.th, vp, GOLD, true)
	FieldHud.draw(ui, ctrl)
	var room: Dictionary = ctrl.model.room
	var left_y := 148
	var right_y := 86
	var x := vp.x - MARGIN - COLUMN
	if ctrl.model.battle.is_empty() and not room.get("detail", {}).is_empty():
		left_y = _route(ui, room, left_y) + 10
	if not ctrl.offers.is_empty():
		_upgrades(ui, ctrl, left_y, x)
		if not ctrl.offers.service.is_empty():
			right_y = _service(ui, ctrl, x, right_y) + 10
	if not ctrl.model.result.is_empty() and ctrl.offers.get("service", {}).is_empty():
		_result(ui, ctrl, x, right_y)
	if touch.is_active() and idle:
		var rest := Vector2(138, vp.y - 138)
		ui.draw_set_transform(stick_center(ui) - rest)
		touch.draw(ui, ui.brotato.th, vp, GOLD, true)
		ui.draw_set_transform(Vector2.ZERO)


static func stick_center(ui) -> Vector2:
	var at := Vector2(138, ui.vp_size().y - 138)
	var radius: float = ui.touch_controls.JOYSTICK_RADIUS
	var ring := Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2)
	for hit in ui.buttons:
		if ring.intersects(hit.rect):
			# Only a full queue can reach the left thumb's resting position.
			at.x = 510
			break
	return at


static func _route(ui, room: Dictionary, y: int) -> int:
	var detail: Dictionary = room.detail
	var multiple: bool = room.choices.size() > 1
	var height: int = 70 + room.choices.size() * 51 if multiple else 96
	panel(ui, Rect2(MARGIN, y, COLUMN, height))
	var top := y + 8
	if multiple:
		for i in room.choices.size():
			var item: Dictionary = room.choices[i]
			var active: bool = room.focused_room_id == item.room_id
			var box := Rect2(MARGIN + 10, top, COLUMN - 20, 45)
			choice(ui, box, "growth_preview:" + item.key, active)
			var touch: bool = ui.touch_controls.is_active()
			if not touch:
				cap(ui, box.position + Vector2(22, 22), str(i + 1), GOLD if active else MUTED)
			var icon := box.position + Vector2(30 if touch else 54, 22)
			ui.art.draw_file(ui, ROOM_ART.get(item.room_type, ""), icon, Vector2.ONE * 35)
			var route: String = item.text.trim_suffix(item.reward).strip_edges()
			var payout := mini(133, ceili(ui.brotato.th.font("bold").get_string_size(
				item.reward, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x))
			var pos := MARGIN + COLUMN - 22 - payout
			text(ui, Rect2(icon.x + 21, top, pos - icon.x - 27, 45), route, 17, GOLD if active else PAPER)
			right(ui, Rect2(pos, top, payout, 45), item.reward, 15, GOLD if active else JADE)
			top += 51
	else:
		var p := Vector2(MARGIN + 50, top + 40)
		ui.brotato.battle_hud._jewel(ui, p, Vector2.ONE * 37, INK, EDGE)
		ui.art.draw_file(ui, ROOM_ART.get(detail.room_type, ""), p, Vector2.ONE * 45)
	var x := MARGIN + (18 if multiple else 95)
	var width := MARGIN + COLUMN - 16 - x
	text(ui, Rect2(x, top, 117, 27), detail.name, 21, GOLD)
	right(ui, Rect2(x + 121, top, width - 121, 27), detail.risk, 16,
		RED if detail.room_type in ["elite_room", "boss_room"] else PAPER)
	text(ui, Rect2(x, top + 27, width - 142, 25), detail.arena, 15, MUTED)
	right(ui, Rect2(x + width - 141, top + 27, 141, 25), detail.action, 15, JADE)
	if not multiple:
		text(ui, Rect2(x, top + 54, width, 25), detail.reward, 16, GOLD)
	return y + height


static func _result(ui, ctrl, x: float, y: int) -> void:
	var result: Dictionary = ctrl.model.result
	var complete: bool = ctrl.model.room.chapter_complete
	var outcome: String = {"won": "战果", "retreat": "已撤出", "defeat": "战败回营"}[result.outcome]
	var retry: bool = result.outcome in ["retreat", "defeat"]
	var accent := RED if retry else GOLD if complete else JADE
	var name := "%s · 第%d次" % [result.name, result.attempt]
	if ctrl.result_folded:
		var summary := "初入蛊途 · 通关 10/10" if complete else outcome + " · " + name
		button(ui, Rect2(x, y, COLUMN, 46), "growth_result", summary + "　展开", "B", "plain", 16)
		return
	var head := 96 if complete else 51
	var height: int = head + result.lines.size() * 25 + (69 if complete else 11)
	panel(ui, Rect2(x, y, COLUMN, height), GOLD if complete else EDGE)
	if complete:
		var banner := Rect2(x + 7, y + 7, COLUMN - 14, 86)
		ui.art.landscape(ui, "victory", banner)
		ui.art.fade(ui, banner, Color("0c1a1e77"), PANEL)
		ui.brotato.th.txt_center(ui, "brush", Rect2(x + 10, y + 13, COLUMN - 20, 46), "初入蛊途 · 通关", 33, GOLD, INK)
		center(ui, Rect2(x + 10, y + 59, COLUMN - 20, 27), "10 / 10　·　" + name, 16)
	else:
		var width := 57 if outcome.length() == 2 else 100
		text(ui, Rect2(x + 15, y + 7, width, 36), outcome, 25, accent, "brush")
		text(ui, Rect2(x + 22 + width, y + 8, 250 - width, 35), name, 16)
		button(ui, Rect2(x + 278, y + 8, 100, 33), "growth_result", "收起", "B", "plain", 15)
	rule(ui, Vector2(x + 18, y + head - 3), COLUMN - 36)
	y += head
	for i in result.lines.size():
		if retry:
			text(ui, Rect2(x + 18, y, COLUMN - 36, 25), result.lines[i], 16, accent if i == 1 else PAPER)
		else:
			_reward_row(ui, Vector2(x + 18, y), result.rows[i], i == 1)
		y += 25
	if complete:
		button(ui, Rect2(x + 14, y + 9, 169, 44), "growth_result", "继续探索", "B", "primary")
		button(ui, Rect2(x + 193, y + 9, 183, 44), "growth_finish_hub", "保存回大厅", "H")


static func _reward_row(ui, p: Vector2, row: Array, payout: bool) -> void:
	var width := float(COLUMN - 36) / row.size()
	if payout:
		ui.draw_rect(Rect2(p - Vector2(6, 0), Vector2(COLUMN - 24, 25)), Color(JADE, 0.075))
	for i in row.size():
		var box := Rect2(p + Vector2(width * i, 0), Vector2(width, 25))
		var label: String = row[i].replace("喂养 −0", "喂养 0")
		var tint := GOLD if payout and i == 1 else JADE if payout else PAPER
		if i == 0:
			text(ui, box, label, 16, tint)
		elif i == row.size() - 1:
			right(ui, box, label, 16, tint)
		else:
			center(ui, box, label, 16, tint)


# Keep only presentation data and bound intents. No RunState, settlement or
# reference to the whole route is retained by a button.
static func _bind(view: Dictionary, room: Dictionary, version: int, option: String, service := false) -> String:
	var command := "%s:%s:%d:%s" % [room.character_id, "service" if service else "upgrade", room.revision, option]
	var action := "growth_choice:%d:%s" % [version, command]
	var args := {"character_id": room.character_id, "option_id": option}
	if service:
		args.merge({"room_id": room.service_id, "expected_revision": room.revision})
	view.actions[action] = {"op": "service" if service else "choose_upgrade", "args": args, "command_id": command}
	return action


static func offers(s: Dictionary, room: Dictionary, query: Dictionary, version: int, folded: bool) -> Dictionary:
	var view := {"in_battle": query.in_battle, "service": {}, "upgrades": [], "actions": {},
		"counts": {"levelup": 0, "insight": 0}}
	var run = s.actor
	if not query.in_battle and not room.service_id.is_empty():
		var mats: Dictionary = run.refinement.materials
		var claimed: bool = s.rooms.services.has(room.service_id)
		var kind: String = s.world.rooms[room.service_id].room_type
		var service := {"title": room.service_name, "options": [], "selectable": false,
			"scene": {"shop_room": "market", "forge_room": "furnace"}.get(kind, run.arena_id),
			"balance": "元石 %d  凡材 %d  灵材 %d  珍材 %d  真元 %s" % [
				run.gold, mats.mortal, mats.spirit, mats.rare, String.num(run.cult.zhenyuan, 2).trim_suffix(".0")],
			"status": ("已售罄" if kind == "shop_room" else "本房已领取") if claimed else "暂不可用"}
		if query.usable and not query.options.is_empty():
			service.status = "每种限购一份" if kind == "shop_room" else "限选一项 · 可回访"
			if query.options[0].has("title"):
				service.title = "奇遇 · " + query.options[0].title
			for option in query.options:
				var action := ""
				if option.reason.is_empty():
					action = _bind(view, room, version, option.option_id, true)
					service.selectable = true
				var icon := ""
				if option.has("weapon_id"):
					icon = run.defs.weapons_by_id.get(option.weapon_id, {}).get("icon", "")
				elif option.has("item_id"):
					icon = run.defs.items_by_id.get(option.item_id, {}).get("icon", "")
				service.options.append({"label": option.label, "cost_desc": option.cost_desc, "detail": option.detail,
					"reason": option.reason, "action": action, "icon": icon, "material": option.get("material", "")})
		view.service = service
	for group in query.pending_upgrades:
		var stat: bool = group.kind == "levelup"
		view.counts[group.kind] = group.count
		var section := {"title": "属性提升" if stat else "流派参悟", "options": []}
		view.upgrades.append(section)
		if query.in_battle or folded:
			continue
		for i in group.choices.size():
			var gain = group.choices[i]
			var option: String = group.option_ids[i]
			if option.is_empty():
				section.options.append({"label": "选项已失效", "action": ""})
				continue
			var label: String
			var hint: String
			if stat:
				label = run.stat_gain_text(gain.stat, gain.value)
				hint = run.STAT_DETAILS.get(gain.stat, "")
				if gain.stat == "stat_crit_chance":
					hint = "依流派提高要害率或破绽伤害"
			else:
				var insight: Dictionary = run.preview_level_insight(gain)
				label = "%s心印 +%d" % [run.path_name(gain), insight.insight_gain]
				hint = "%s造诣  %d → %d" % [run.path_name(gain), insight.current, insight.after]
				if insight.milestone > 0:
					hint += "　·　突破门槛 %d" % insight.milestone
			section.options.append({"label": label, "action": _bind(view, room, version, option),
				"stat": gain.stat if stat else "", "path": "" if stat else gain, "hint": hint})
		if not group.get("skip_id", "").is_empty():
			section.options.append({"label": "跳过本次参悟", "action": _bind(view, room, version, group.skip_id)})
	return view


static func receipt(reply: Dictionary, service: bool) -> Dictionary:
	var value: Dictionary = reply.value
	var note := {"message": "", "net": "", "failed": not reply.ok}
	if not reply.ok:
		match reply.code:
			"unmet": note.message = value.get("reason", "条件不足，请重新选择")
			"blocked": note.message = "当前无法使用本房服务" if service else "战斗结束后才能确认升级"
			"already_claimed": note.message = "本房服务已领取"
			"stale": note.message = "选项已失效，请重新确认"
			_:
				note.message = "存档状态未明，请重新读档" if value.get("requires_reload", false) else "未能确认，请重试"
	elif value.get("duplicate", false):
		note.message = "此项已处理，未重复生效"
	else:
		note.message = value.message
		if service:
			var changes: Array[String] = []
			for pair in [["net_gold", "元石"], ["net_mortal", "凡材"], ["net_spirit", "灵材"], ["net_rare", "珍材"], ["net_zhenyuan", "真元"]]:
				var delta: float = value.get(pair[0], 0)
				if delta != 0:
					var amount := String.num(absf(delta)).trim_suffix(".0")
					changes.append("%s %s%s" % [pair[1], "−" if delta < 0 else "+", amount])
			note.net = " · ".join(changes)
	return note


static func _service(ui, ctrl, x: float, y: int) -> int:
	var service: Dictionary = ctrl.offers.service
	var note: Dictionary = ctrl.service_note
	var show_hint: bool = not service.options.is_empty() and (not service.selectable or not ui.touch_controls.is_active())
	var height: int = 85 + service.options.size() * 66
	if show_hint:
		height += 28
	if not note.is_empty():
		height += 30 if note.net.is_empty() else 55
	panel(ui, Rect2(x, y, COLUMN, height), EDGE, true, service.scene)
	text(ui, Rect2(x + 16, y + 7, 186, 38), service.title, 25, GOLD, "brush")
	right(ui, Rect2(x + 205, y + 10, 168, 31), service.status, 15, MUTED)
	rule(ui, Vector2(x + 17, y + 45), COLUMN - 34)
	text(ui, Rect2(x + 17, y + 47, COLUMN - 34, 27), service.balance, 15, JADE)
	var top := y + 76
	for i in service.options.size():
		var item: Dictionary = service.options[i]
		var enabled: bool = not item.action.is_empty()
		var focused: bool = enabled and ctrl.offer_focus == item.action
		var box := Rect2(x + 12, top, COLUMN - 24, 60)
		choice(ui, box, item.action, focused)
		var at := box.position + Vector2(29, 30)
		if not item.material.is_empty():
			ui.art.draw_material(ui, item.material, at, 40)
		elif not ui.art.draw_file(ui, item.icon, at, Vector2.ONE * 40):
			ui.brotato.battle_hud._jewel(ui, at, Vector2.ONE * 19, INK, EDGE)
			center(ui, Rect2(at - Vector2.ONE * 14, Vector2.ONE * 28), str(i + 1), 18, GOLD)
		text(ui, Rect2(x + 68, top + 3, 180, 28), item.label, 17, GOLD if focused else PAPER if enabled else MUTED)
		right(ui, Rect2(x + 250, top + 3, 115, 28), item.cost_desc, 16, GOLD if enabled else MUTED)
		text(ui, Rect2(x + 68, top + 29, 297 if enabled else 154, 26), item.detail, 15, JADE if enabled else MUTED)
		if not enabled:
			right(ui, Rect2(x + 223, top + 29, 142, 26), item.reason, 15, RED)
		top += 66
	if show_hint:
		var hint := "点击选择　·　F 轮选　Enter 确认" if service.selectable else "暂无可选服务，可稍后回来"
		if service.selectable and not ctrl.model.get("near_find", {}).is_empty():
			hint = "点击选择　·　走离泉边可用 F 轮选"
		center(ui, Rect2(x + 15, top, COLUMN - 30, 25), hint, 15, MUTED)
		top += 28
	if not note.is_empty():
		rule(ui, Vector2(x + 18, top), COLUMN - 36)
		text(ui, Rect2(x + 18, top + 4, COLUMN - 36, 25), note.message, 16, RED if note.failed else GOLD)
		text(ui, Rect2(x + 18, top + 29, COLUMN - 36, 25), note.net, 16, JADE)
	return y + height


static func _upgrades(ui, ctrl, y: int, right_x: float) -> void:
	var view: Dictionary = ctrl.offers
	var note: Dictionary = ctrl.upgrade_note
	if view.upgrades.is_empty() and note.is_empty():
		return
	var counts := "属性 %d　参悟 %d" % [view.counts.levelup, view.counts.insight]
	if view.in_battle:
		panel(ui, Rect2(right_x, 86, COLUMN, 45))
		text(ui, Rect2(right_x + 18, 86, 224, 45), counts, 17, GOLD)
		right(ui, Rect2(right_x + 242, 86, 130, 45), "战后可选", 16, JADE)
		return
	var folded: bool = ctrl.upgrade_folded
	var height := 52
	if not folded:
		for group in view.upgrades:
			height += 26 + 45 * ceili(group.options.size() / 2.0)
		height += 33
	panel(ui, Rect2(MARGIN, y, COLUMN, height))
	text(ui, Rect2(36, y + 7, 74, 36), "升级", 25, GOLD, "brush")
	text(ui, Rect2(106, y + 9, 174, 32), counts if not view.upgrades.is_empty() else "已确认", 16)
	var toggle := "展开" if folded else "收起"
	button(ui, Rect2(296, y + 9, 101, 34), "growth_fold", "关闭" if view.upgrades.is_empty() else toggle, "G", "plain", 15)
	if folded:
		return
	y += 47
	var preview := ""
	for group in view.upgrades:
		text(ui, Rect2(36, y, 83, 24), group.title, 16, JADE)
		rule(ui, Vector2(117, y + 12), 275, JADE)
		y += 26
		for i in group.options.size():
			var r := Rect2(32 + (i % 2) * 186, y + (i / 2) * 45, 180, 40)
			var item: Dictionary = group.options[i]
			_upgrade_choice(ui, r, item, ctrl.offer_focus)
			var hover: bool = not ui.touch_controls.is_active() and ctrl.offer_focus.is_empty() and r.has_point(ui.pointer)
			if not item.action.is_empty() and (item.action == ctrl.offer_focus or hover):
				preview = item.get("hint", "")
		y += 45 * ceili(group.options.size() / 2.0)
	var footer := Rect2(35, y + 2, COLUMN - 30, 28)
	if not preview.is_empty() and (note.is_empty() or not ctrl.offer_focus.is_empty()):
		center(ui, footer, preview, 15, JADE)
	elif not note.is_empty():
		center(ui, footer, note.message, 16, RED if note.failed else JADE)
	elif not ui.touch_controls.is_active():
		center(ui, footer, "点击选择　·　J / L 轮选　Enter 确认", 15, MUTED)
	else:
		center(ui, footer, "点选一项即可确认", 15, MUTED)


static func _upgrade_choice(ui, box: Rect2, item: Dictionary, focus: String) -> void:
	var focused: bool = not item.action.is_empty() and item.action == focus
	choice(ui, box, item.action, focused)
	var at := box.position + Vector2(24, 20)
	if not item.get("stat", "").is_empty():
		ui.art.stat_icon(ui, item.stat, Rect2(at - Vector2.ONE * 15, Vector2.ONE * 30))
	elif not item.get("path", "").is_empty():
		ui.art.path_icon(ui, item.path, at, 34)
	else:
		center(ui, box.grow(-4), item.label, 15, GOLD if focused else MUTED)
		return
	text(ui, box.grow_individual(-44, 0, -6, 0), item.label, 16, GOLD if focused else PAPER)


static func study(ui, ctrl) -> void:
	TravelBook.draw(ui, ctrl)
