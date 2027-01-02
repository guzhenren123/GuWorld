extends "res://app/growth/integration/travel_ink.gd"

const Arena = preload("res://rules/brotato/arena_sim.gd")
const Hud = preload("res://app/battle_hud.gd")
const Guidance = preload("res://rules/growth/rooms/guidance.gd")


static func draw(ui, ctrl) -> void:
	var vp: Vector2 = ui.vp_size()
	var model: Dictionary = ctrl.model
	var s: Dictionary = ctrl.session.state
	var stats: Dictionary = s.actor.compute_stats()
	if ctrl._targeting:
		_cast_range(ui, ctrl)
	ui.art.fade(ui, Rect2(0, 0, vp.x, 166), Color("031014e6"), Color("03101400"))
	ui.art.fade(ui, Rect2(0, vp.y - 138, vp.x, 138), Color("03101400"), Color("031014de"))
	_vitals(ui, s, stats)
	_heading(ui, model, vp.x * 0.5, ctrl._targeting)
	_navigation(ui, ctrl, vp.x)
	if not model.battle.is_empty():
		_battle(ui, model.battle, s, vp.x * 0.5)
	_actions(ui, ctrl, vp, stats)


static func _vitals(ui, s: Dictionary, stats: Dictionary) -> void:
	var run = s.actor
	var hud = ui.brotato.battle_hud
	var th = ui.brotato.th
	var p := Vector2(69, 71)
	var hp: float = s.journal.hp
	var health := hp / maxf(1, stats.max_hp)
	var rim := GOLD if health > 0.25 else Hud.HEALTH
	if health <= 0.25:
		var pulse := 0.1 * sin(s.meta.tick * 0.08) if ui.brotato.show_fx else 0.0
		hud._jewel(ui, p, Vector2.ONE * 56, Color(rim, 0.22 + pulse), Color(rim, 0.7 + pulse))
	portrait(ui, run.char_def, p, 51, rim)
	hud._trace_progress(ui, hud._diamond(p, Vector2.ONE * 47), clampf(run.xp / maxf(1, run.xp_next), 0, 1), JADE, 2.0)
	var rank := Rect2(39, 107, 60, 24)
	th.plaque(ui, rank, INK, rim)
	center(ui, rank, "%d 级" % run.level, 15, PAPER)
	text(ui, Rect2(130, 7, 142, 33), run.char_def.name, 25, PAPER, "brush")
	ui.art.draw_file(ui, STONE, Vector2(288, 24), Vector2.ONE * 29)
	text(ui, Rect2(306, 10, 91, 28), "元石 %d" % run.gold, 16, GOLD)
	var capacity: float = maxf(1, run.cult.zuida_zhenyuan)
	var energy: float = run.cult.zhenyuan
	var stamina: float = s.journal.motion.get("stamina", Arena.STAMINA_MAX)
	hud._vital(ui, th, Rect2(126, 42, 272, 28), "气血", "%d / %d" % [ceili(hp), ceili(stats.max_hp)],
		health, Hud.HEALTH, rim)
	var essence_name: String = Hud.CULT.ZHUAN_NAMES[clampi(run.cult.zhuanshu, 1, 5)] + "真元"
	hud._vital(ui, th, Rect2(126, 73, 259, 28), essence_name, "%d / %d" % [floori(energy), roundi(capacity)],
		energy / capacity, Hud.ESSENCE, GOLD)
	hud._vital(ui, th, Rect2(126, 104, 246, 28), "气力", "%d / %d" % [floori(stamina), Arena.STAMINA_MAX],
		stamina / Arena.STAMINA_MAX, Hud.STAMINA, GOLD)


static func _heading(ui, model: Dictionary, mid: float, targeting: bool) -> void:
	var room: Dictionary = model.room
	var name_box := Rect2(mid - 201, 7, 402, 42)
	if not room.is_empty():
		name_box.size.x = 198
		right(ui, name_box.grow_individual(0, 0, -12, 0), model.title, 31, PAPER, "brush")
		ui.draw_line(Vector2(mid, 18), Vector2(mid, 41), Color(GOLD, 0.65), 1.3)
		text(ui, Rect2(mid + 16, 12, 180, 34), "初入蛊途　%d / 10" % room.completed, 17, GOLD)
		chapter(ui, Vector2(mid, 59), room.completed)
	else:
		center(ui, name_box, model.title, 31, PAPER, "brush")
	var touch: bool = ui.touch_controls.is_active()
	var hint := _guidance(model, touch)
	var tint := RED if not room.get("lock_reason", "").is_empty() and model.battle.is_empty() else PAPER
	if targeting:
		hint = "点选施蛊位置　·　再点蛊虫取消" if touch else "点选施蛊位置　·　右键或 Esc 取消"
		tint = JADE
	if hint.is_empty():
		return
	var lines := hint.replace("（种子 ", "\n（种子 ").split("\n", false)
	var w := 216.0
	for line in lines:
		w = minf(434, maxf(w, ui.brotato.th.font("bold").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 56))
	var r := Rect2(mid - w * 0.5, 75 if not room.is_empty() else 54, w, 12 + lines.size() * 24)
	ui.brotato.th.plaque(ui, r, Color("0a2024e8"), Color(GOLD, 0.55))
	for sign_x in [-1, 1]:
		Art.diamond(ui, r.get_center() + Vector2((w * 0.5 - 12) * sign_x, 0), 3, GOLD)
	for i in lines.size():
		center(ui, Rect2(r.position + Vector2(22, 6 + i * 24), Vector2(w - 44, 24)), lines[i], 17, tint)


static func _guidance(model: Dictionary, touch: bool) -> String:
	var room: Dictionary = model.room
	if not model.get("near_find", {}).is_empty():
		return "%s · %s%s" % [model.near_find.label, "点按" if touch else "F ", model.near_find.action]
	if not model.battle.is_empty():
		return model.battle.get("title", model.hint)
	if room.get("chapter_complete", false):
		return ""
	# The sign describes the actual door even if another route is previewed.
	var near: String = room.get("interactable_gate_id", "")
	if not near.is_empty() and room.lock_reason.is_empty():
		for entry in room.choices:
			if entry.gate_id == near:
				return entry.name + "　·　" + entry.action
	if touch:
		var hint: String = model.hint
		return hint.replace("F ", "点按「") + "」" if "F " in hint else hint
	return model.hint


static func _navigation(ui, ctrl, width: float) -> void:
	var x := width - 410
	for i in 3:
		var r := Rect2(x, 12, 138 if i == 1 else 118, 62)
		x = r.end.x + 8
		var enabled: bool = i > 0 or ctrl.session.map_enabled
		var label: String = ["舆图" if enabled else "徒步", "行旅卷", "取消" if ctrl._targeting else "歇脚"][i]
		var key: String = ["Tab", "I", "Esc"][i]
		var action: String = ["growth_atlas", "growth_book", "growth_back"][i]
		var hot: bool = enabled and ui.register(r, action)
		var down := enabled and pressed(ui, r, action)
		if not enabled:
			ui.buttons.append({"rect": r, "action": "", "enabled": false})
		var cancel: bool = i == 2 and ctrl._targeting
		Controls.plate(ui, r, "disabled" if not enabled else "danger" if cancel else "nav", hot, down)
		var icon: String = ["atlas", "book", "cancel" if cancel else "rest"][i]
		var y := r.get_center().y + int(down)
		var pos := Vector2(r.position.x + 32, y)
		var shown := Controls.emblem(ui, icon, pos, 50 if hot else 46, Color.WHITE if enabled else Color("9fafab96"))
		var keyboard: bool = not ui.touch_controls.is_active() and enabled
		var right_side := Rect2(r.position.x + 55, y - 18, r.size.x - 65, 36)
		if not shown:
			right_side = right_side.grow_individual(45, 0, 0, 0)
		var tint := GOLD if hot else PAPER if enabled else MUTED
		if keyboard:
			var at := right_side.get_center() + Vector2(0, 13)
			right_side.position.y -= 10
			center(ui, Rect2(at - Vector2(24, 10), Vector2(48, 20)), key, 14, JADE, "ui_bold")
			for side in [-1, 1]:
				var tip := at + Vector2(side * (8 if i == 1 else 16), 0)
				ui.draw_line(tip, tip + Vector2(side * 7, 0), Color(GOLD, 0.65), 1.2, true)
		center(ui, right_side, label, 23 if keyboard else 25, tint, "brush")


static func _battle(ui, battle: Dictionary, state: Dictionary, mid: float) -> void:
	var y := 151
	var lines := []
	if not battle.names.is_empty():
		lines.append([battle.names, PAPER])
	if battle.has("loot"):
		lines.append([battle.loot, GOLD])
	if battle.has("materials"):
		lines.append([battle.materials, JADE])
	if not battle.cicada.is_empty():
		lines.append([battle.cicada, JADE if battle.ready else MUTED])
		if battle.ready:
			lines.append(["每战一次，扣除真元上限的两成", MUTED])
	if battle.waiting:
		lines.append(["增援落点受阻 · 可暂停撤出重试", RED])
		if state.has("rooms"):
			lines.append(["种子 %d · %s" % [state.meta.seed, state.rooms.picked], MUTED])
	var box := Rect2(20, y, 354, 54 + lines.size() * 25)
	panel(ui, box, EDGE, true, state.actor.arena_id)
	ui.art.draw_file(ui, "res://art/mod/ui/ui_tab_killermove.png", Vector2(48, y + 26), Vector2.ONE * 35)
	text(ui, Rect2(73, y + 8, 290, 34), battle.text, 19, GOLD)
	rule(ui, Vector2(38, y + 44), 318)
	for i in lines.size():
		text(ui, Rect2(38, y + 48 + i * 25, 318, 25), lines[i][0], 16, lines[i][1])
	var boss: Dictionary = battle.boss
	if not boss.is_empty():
		var band := Rect2(mid - 203, 122, 406, 61)
		panel(ui, band, Color("d17c5e"))
		ui.art.draw_file(ui, boss.icon, Vector2(mid - 172, 142), Vector2(43, 35))
		text(ui, Rect2(mid - 147, 128, 169, 32), "首领 · " + boss.name, 21, GOLD)
		var amount := "已击败 · 仍有余敌" if boss.defeated else "%d / %d" % [ceili(boss.hp), ceili(boss.max_hp)]
		right(ui, Rect2(mid + 26, 128, 160, 32), amount, 16)
		ui.brotato.battle_hud._blade(ui, Rect2(mid - 188, 161, 376, 11), boss.hp / maxf(1, boss.max_hp),
			Hud.HEALTH, Color("a26050"))
		for i in range(1, 4):
			ui.draw_rect(Rect2(mid - 189 + i * 94, 161, 2, 11), Color(INK, 0.82))


static func _cast_range(ui, ctrl) -> void:
	# This is the geometric limit only. Walls and terrain are checked on cast.
	var m: Dictionary = ctrl.model
	var ring: PackedVector2Array = m.camera.project_ground_circle(m.player, Arena.CONTROL_GU.CAST_RANGE, 96)
	ui.draw_polyline(ring, Color(INK, 0.78), 4, true)
	ui.draw_polyline(ring, Color(JADE, 0.87), 1.5, true)
	for i in range(0, 96, 8):
		Art.diamond(ui, ring[i], 4, GOLD)
	if ui.touch_controls.is_active() or not m.camera.is_screen_in_viewport(ui.pointer):
		return
	var intent: Dictionary = ctrl.field.intent({"kind": "aim", "point": ui.pointer}, m)
	if intent.is_empty():
		return
	var aim: Dictionary = intent.args.pos
	var point := Vector2(aim.x, aim.y)
	var p: Vector2 = m.camera.project(point)
	var tint := RED if point.distance_to(m.player) > Arena.CONTROL_GU.CAST_RANGE else GOLD
	ui.draw_arc(p, 18, 0, TAU, 36, INK, 4.5, true)
	ui.draw_arc(p, 18, 0, TAU, 36, tint, 2, true)
	for axis in [Vector2.UP, Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		ui.draw_line(p + axis * 10, p + axis * 23, tint, 2.2, true)


static func _actions(ui, ctrl, vp: Vector2, stats: Dictionary) -> void:
	var s: Dictionary = ctrl.session.state
	var run = s.actor
	var fighting: bool = not ctrl.model.battle.is_empty()
	var motion: Dictionary = s.journal.motion
	var dash_cd: float = motion.get("dash_cd", 0.0)
	var spent: bool = motion.get("stamina", Arena.STAMINA_MAX) < Arena.DASH_STAMINA_COST
	var start := vp - Vector2(364, 102)
	_skill(ui, start, "dash", "冲刺", "空格", GOLD, "", dash_cd, "缺气" if spent else "", false, Arena.DASH_COOLDOWN)
	_skill(ui, start + Vector2(98, 0), "swap", "换蛊", "R", JADE, "", 0, "战后" if fighting else "")
	var control := "催蛊"
	var icon := ""
	var accent := JADE
	var cd := 0.0
	var total := 0.0
	var block := ""
	var slot: int = run.find_role_slot("control")
	if slot >= 0:
		var gu: Dictionary = run.weapons[slot]
		var template: Dictionary = run.defs.weapons_by_id[gu.id]
		control = template.name
		icon = template.get("icon", "")
		accent = run.path_color(gu.path).lerp(PAPER, 0.28)
		cd = maxf(0.0, (s.journal.cooldowns.get(gu.path, 0) - s.meta.tick) / 60.0)
		var gu_stats: Dictionary = run.effective_weapon_stats(slot, stats)
		total = gu_stats.cooldown
		if not run.can_activate_weapon(slot):
			block = "封禁"
		elif run.cult.get("depleted_timer", 0.0) > 0.0 or Hud.CULT.get_equivalent_essence(run.cult) + 0.0001 < run.weapon_essence_cost(slot, gu_stats):
			block = "缺元"
	else:
		block = "未装备"
	if ctrl._targeting:
		control = "取消选点"
		accent = GOLD
	_skill(ui, start + Vector2(196, 0), "target", control, "Q", accent, icon, cd, block, ctrl._targeting, total)
	var interact := _interact_label(ctrl)
	_skill(ui, start + Vector2(294, 0), "interact", interact, "F", GOLD, "", 0, "",
		interact != "交互")
	if not ui.touch_controls.is_active():
		_movement(ui, vp.y - 81, motion, fighting, ctrl._targeting)


static func _interact_label(ctrl) -> String:
	var room: Dictionary = ctrl.model.room
	if ctrl.model.battle.is_empty():
		for marker in ctrl.model.markers:
			var cell: Dictionary = marker.cell
			if not cell.exit_id.is_empty() and cell.rect.has_point(ctrl.model.player):
				return Guidance.EXITS.get(cell.exit_id, "换层")
	if not ctrl.model.get("near_find", {}).is_empty():
		return ctrl.model.near_find.action
	if ctrl.offers.get("service", {}).get("selectable", false) and room.get("lock_reason", "").is_empty():
		return "选服务"
	return "交互"


static func _skill(ui, p: Vector2, id: String, label: String, key: String, color: Color, icon: String,
		cd: float, blocked: String, active := false, total := 0.0) -> void:
	var rect := Rect2(p - Vector2(46, 43), Vector2(92, 110))
	var action := "growth_" + id
	var hot: bool = ui.register(rect, action)
	var down := pressed(ui, rect, action)
	var dim := cd > 0 or not blocked.is_empty()
	var rim := PAPER if hot else Color("88a09a") if dim else color
	var radius := 34 if down else 37
	var fill := Color("19524b") if active or hot else Color("0b2328")
	ui.draw_circle(p + Vector2(0, 3), radius + 3, Color("051518bd"), true, -1, true)
	if active or hot:
		ui.draw_circle(p, radius + 3, Color(rim, 0.26), false, 5.0, true)
	ui.draw_circle(p, radius, fill, true, -1, true)
	ui.draw_circle(p, radius, rim, false, 1.8, true)
	ui.draw_circle(p, radius - 4, Color(rim, 0.42), false, 1.0, true)
	ui.draw_arc(p, radius - 2, PI * 1.42, PI * 1.88, 28, Color(PAPER, 0.68), 1.4, true)
	for side in [-1, 1]:
		var at := p + Vector2(side * radius, 0)
		Art.diamond(ui, at, 5, INK)
		Art.diamond(ui, at, 3.6, rim)
	var size := 46 if down else 52
	if active and id == "target":
		Controls.emblem(ui, "cancel", p, size)
	elif not ui.art.draw_file(ui, icon, p, Vector2.ONE * size) and not Controls.emblem(ui, id, p, size):
		center(ui, Rect2(p - Vector2.ONE * 20, Vector2.ONE * 40), label.left(1), 30, rim, "brush")
	if dim:
		ui.draw_circle(p, radius - 3, Color("07181bd1"), true, -1, true)
		if total > 0 and cd > 0:
			var start := -PI * 0.5
			ui.draw_arc(p, radius - 3, start, start + TAU * clampf(cd / total, 0, 1), 60, color, 3, true)
		var value := "%.1f" % (ceilf(cd * 10) / 10) if cd > 0.0 else blocked
		ui.brotato.th.txt_center(ui, "bold", Rect2(p - Vector2(28, 15), Vector2(56, 30)), value, 19, PAPER, INK)
	if not ui.touch_controls.is_active():
		cap(ui, p + Vector2(-26 if id == "dash" else -29, -28), key, PAPER if not dim else MUTED)
	var caption := Rect2(p + Vector2(-46, 41), Vector2(92, 26))
	ui.brotato.th.txt_center(ui, "bold", caption, label, 18, PAPER if hot else MUTED if dim else rim, INK)


static func _movement(ui, y: float, motion: Dictionary, fighting: bool, targeting: bool) -> void:
	var r := Rect2(22, y - 28, 363, 64)
	ui.art.fade(ui, r, Color("081c22ed"), Color("081c2240"), true)
	for i in 4:
		cap(ui, Vector2(73 + 28 * (i - 2) if i else 73, y + (17 if i else -10)), "WASD"[i], JADE)
	if targeting:
		text(ui, Rect2(135, y - 24, 230, 25), "行走　　左键  选点施蛊", 16)
		text(ui, Rect2(135, y + 5, 230, 25), "红色准星表示超出范围", 15, MUTED)
		return
	var cd: float = motion.get("right_skill_cd", 0)
	text(ui, Rect2(135, y - 24, 230, 25), "行走　　左键  瞄准 / 凿岩", 16)
	var extra := "　%.1f 秒" % cd if cd > 0 and fighting else ""
	text(ui, Rect2(135, y + 5, 230, 25), "右键  施技" + extra if fighting else "战斗中可用右键施技", 15, MUTED)
