extends RefCounted

const CULT = preload("res://rules/brotato/cultivation_v2.gd")
const SOUL = preload("res://rules/brotato/soul_system.gd")
const EXTREME = preload("res://rules/brotato/extreme_system.gd")
const ARENA = preload("res://rules/brotato/arena_sim.gd")
const SKILLS = preload("res://rules/brotato/weapon_and_km.gd")
const SWORDS = preload("res://rules/brotato/sword_gu.gd")
const WILD = preload("res://rules/brotato/wild_gu.gd")

enum Layout { MINIMAL, DIAMONDS, READABLE }
const DEFAULT_LAYOUT := Layout.MINIMAL
const LABELS := ["A 墨玉极简", "B 玉菱蛊盘", "C 暗金蛊鉴"]
const HEALTH := Color("e36960")
const ESSENCE := Color("6dcbb0")
const STAMINA := Color("e1ad59")
const GOLD := Color("f3d7a1")
const TEXT := Color("f4eee0")
const MUTED := Color("c2c4bd")
const INK := Color("111a1d")
const GU_SLOTS := 4
const HOTKEY_SLOTS := 4
const MINE_ICON := "res://art/mod/ui/primeval_mine.png"

var _sim_id := 0
var _last_tick := 0.0
var _last_hp := 0.0
var _hp_trail := 0.0
var _low_essence_t := 0.0


func draw(ui: CanvasItem, paint, game, vp: Vector2) -> void:
	var layout: int = game.hud_layout
	var accent: Color = game.th.c("accent").lerp(GOLD, 0.46)
	var rim := Color(accent, 0.74)
	_draw_top(ui, paint, game, vp, layout, rim)
	_draw_vitals(ui, paint, game, vp, layout, rim)
	_draw_guigu_skills(ui, paint, game, vp, layout, rim)


func _draw_top(ui: CanvasItem, paint, game, vp: Vector2, layout: int, rim: Color) -> void:
	var sim = game.sim
	var th = game.th
	var center := vp.x * 0.5
	var top := Rect2(center - 186, 10, 372, 38)
	_plate(ui, top, 10.0, rim)
	th.txt_center(ui, "ui_bold", Rect2(top.position, Vector2(124, 38)),
		"第 %d/%d 波" % [game.run.wave, game.run.max_waves], 15, TEXT)
	th.txt_center(ui, "bold", Rect2(center - 56, 10, 112, 37), "%.1f" % float(sim.time_left),
		27, HEALTH.lightened(0.2) if float(sim.time_left) <= 5.0 else TEXT)
	var gold: int = game.wave_outro.gold if game.wave_outro != null else game.run.gold
	th.txt_center(ui, "ui_bold", Rect2(top.end.x - 125, 10, 120, 38),
		"元石 %d" % gold, 15, GOLD)
	for offset in [-61.0, 61.0]:
		ui.draw_line(Vector2(center + offset + 4, 23), Vector2(center + offset - 4, 37), Color(rim, 0.5), 1.0, true)

	var guigu: bool = bool(game.guigu_mode)
	var overcast: bool = bool(game.run.cult.get("overcast_enabled", false))
	var oc_rim := Color("e86b52") if overcast else rim
	var aim := "心念御蛊 [M]" if guigu else "自发御蛊 [M]"
	var hold := "解封" if bool(sim.hold_gu_fire) else "敛息"
	var more := "收起" if bool(game.hud_controls_open) else "更多"
	var notice_y := 82.0
	var touch: bool = bool(game.touch_ui_active)
	if touch:
		_button(ui, game, "pause", Rect2(vp.x - 86, 14, 72, 34), "暂停", rim)
	if layout == Layout.READABLE and not touch:
		_button(ui, game, "hud_overcast", Rect2(vp.x - 404, 17, 78, 26), "越阶 [X]", oc_rim, overcast)
		_button(ui, game, "hud_aim", Rect2(vp.x - 320, 17, 104, 26), aim, rim, guigu)
		_button(ui, game, "hud_hold_gu", Rect2(vp.x - 210, 17, 66, 26), hold, rim, bool(sim.hold_gu_fire))
		_button(ui, game, "open_settings", Rect2(vp.x - 138, 17, 92, 26), "设置 [F10]", rim)
		_button(ui, game, "hud_more", Rect2(vp.x - 40, 17, 28, 26), "×" if bool(game.hud_controls_open) else "⋯", rim, bool(game.hud_controls_open))
		notice_y = 57.0
	else:
		_button(ui, game, "hud_overcast", Rect2(center - 186, 52, 82, 26), "越阶 [X]", oc_rim, overcast)
		_button(ui, game, "hud_aim", Rect2(center - 98, 52, 118, 26), aim, rim, guigu)
		_button(ui, game, "hud_hold_gu", Rect2(center + 26, 52, 72, 26), hold, rim, bool(sim.hold_gu_fire))
		_button(ui, game, "hud_more", Rect2(center + 104, 52, 82, 26), more, rim, bool(game.hud_controls_open))

	for enemy: Dictionary in game.battle_objects.enemies:
		if not bool(enemy.get("is_boss", false)):
			continue
		_plate(ui, Rect2(center - 208, notice_y, 416, 58), 10.0, Color(rim, 0.58))
		var track := Rect2(center - 196, notice_y + 26, 392, 7)
		var ratio := float(enemy.hp) / maxf(1.0, float(enemy.max_hp))
		var color := HEALTH.lightened(0.24) if bool(enemy.get("boss_enraged", false)) else HEALTH
		var boss_title := str(enemy.name) + (" · 二阶段" if int(enemy.get("phase", 1)) >= 2 else "")
		th.txt_center(ui, "ui_bold", Rect2(center - 142, notice_y + 2, 284, 22),
			boss_title, 16, TEXT)
		th.txt_center(ui, "bold", Rect2(center + 145, notice_y + 2, 52, 22),
			"%d%%" % ceili(ratio * 100.0), 14, color.lightened(0.4))
		_blade(ui, track, ratio, color, rim)
		var is_final: bool = int(game.run.wave) >= int(game.run.max_waves)
		var boss_hint := "最终决战" if is_final else "撑过倒计时即可过波 · 击杀首领额外获得元石"
		th.txt_center(ui, "ui", Rect2(center - 198, notice_y + 34, 396, 21),
			boss_hint, 12, GOLD if is_final else MUTED)
		notice_y += 63
		break
	var hunt: Dictionary = sim.event_state.get("wild_gu", {})
	if not hunt.get("fleeing", []).is_empty():
		_draw_hunt_prompt(ui, game, hunt, center, notice_y, vp)
		notice_y += 36
	if float(sim.banner_timer) > 0.0 and not str(sim.banner_text).is_empty():
		var banner := Rect2(center - 260, notice_y, 520, 25)
		_plate(ui, banner, 9.0, Color(rim, 0.5))
		th.txt_center(ui, "ui", banner, str(sim.banner_text), 13, TEXT)
		notice_y += 29
	if sim.can_unseal_dark_limit():
		_button(ui, game, "hud_unseal_dark", Rect2(center - 74, notice_y, 148, 26), "解封暗渡 [R]", GOLD, true)
		notice_y += 30
	var traps := PackedStringArray()
	for job in sim.weapon_runtime.get("woven_jobs", []):
		if job.has("trigger") and not job.has("arm_at"):
			traps.append("%s · %s %.1fs" % [job.name, job.trigger, maxf(0.0, job.due - sim.elapsed)])
	if not traps.is_empty():
		var strip := Rect2(center - 90 * traps.size() - 23, notice_y, 180 * traps.size() + 46, 24)
		_plate(ui, strip, 8.0, Color(GOLD, 0.6))
		th.txt_center(ui, "ui_bold", strip, "伏招  " + "   /   ".join(traps), 13, GOLD)
		notice_y += 28
	if bool(game.hud_controls_open):
		_draw_more(ui, paint, game, center, notice_y, rim)


func _draw_more(ui: CanvasItem, paint, game, center: float, y: float, rim: Color) -> void:
	var auto: bool = bool(game.run.cult.get("auto_stone", true))
	var auto_label := "自动补元 %d%%" % roundi(CULT.stone_absorb_ratio(game.run.cult, false) * 100.0) if auto else "自动补元关"
	var x := center - 225.0
	_button(ui, game, "hud_auto_stone", Rect2(x, y, 116, 26), auto_label, rim, auto)
	_button(ui, game, "hud_control_gu", Rect2(x + 122, y, 100, 26), "辅蛊 [E]", rim, false, _control_ready(game))
	_button(ui, game, "open_help", Rect2(x + 228, y, 100, 26), "教程 [F1]", rim)
	_button(ui, game, "open_settings", Rect2(x + 334, y, 116, 26), "设置 [F10]", rim)
	for i in range(game.run.killer_moves.size()):
		var km: Dictionary = game.run.killer_moves[i]
		var state := _skill_state(game, km)
		var rect := Rect2(x + 151.0 * (i % 3), y + 32.0 + 28.0 * floori(i / 3.0), 147, 25)
		_button(ui, game, "hud_km:%d" % i, rect, "", rim, false, bool(state["ready"]))
		paint.draw_file(ui, str(km.get("icon", "")), rect.position + Vector2(17, 12), Vector2.ONE * 18)
		game.th.txt_center(ui, "ui", Rect2(rect.position + Vector2(28, 0), Vector2(82, 25)),
			str(km.name).left(7), 11, TEXT if bool(state["ready"]) else MUTED)
		game.th.txt_center(ui, "ui_bold", Rect2(rect.end.x - 37, rect.position.y, 32, 25), str(state["text"]), 10, GOLD)


func _draw_vitals(ui: CanvasItem, paint, game, vp: Vector2, layout: int, rim: Color) -> void:
	var run = game.run
	var stats = game.wave_outro if game.wave_outro != null else run
	var sim = game.sim
	var touch: bool = bool(game.touch_ui_active)
	var readable := layout == Layout.READABLE and not touch
	var injured := SOUL.is_injured(run.soul)
	var divine_ratio := clampf(float(sim.divine_charge) / 100.0, 0.0, 1.0)
	var divine_full := divine_ratio >= 0.999

	# 主大菱形（头像 + 元海潮涌充能环）—— 触控模式移至左上角以腾空左下虚拟摇杆区
	var portrait := Vector2(42, 46) if touch else (Vector2(65, vp.y - 69) if readable else Vector2(54, vp.y - 65))
	var portrait_size := Vector2.ONE * (28.0 if touch else (46.0 if readable else 40.0))
	if injured:
		_jewel(ui, portrait, portrait_size + Vector2.ONE * 5, Color(HEALTH, 0.20), Color(HEALTH, 0.46))
	elif divine_full and bool(game.show_fx):
		var glow := 0.22 + 0.14 * sin(float(sim.elapsed) * 7.0)
		_jewel(ui, portrait, portrait_size + Vector2.ONE * 5, Color(GOLD, glow), Color(GOLD, 0.78))
	var portrait_rim := Color(HEALTH, 0.92) if injured else (GOLD.lightened(0.15) if divine_full else rim)
	_jewel(ui, portrait, portrait_size, Color(INK, 0.92), portrait_rim)
	game.heroes.medallion(ui, run.char_def, game.heroes.current(run.char_def), portrait, portrait_size.x * 0.56)
	if divine_ratio > 0.01:
		var ring_col := GOLD.lightened(0.18) if divine_full else Color(ESSENCE, 0.85)
		_trace_progress(ui, _diamond(portrait, portrait_size - Vector2.ONE * 2.0), divine_ratio, ring_col, 2.2)
	if injured:
		var inj_y := (portrait.y + portrait_size.y + 3) if touch else (portrait.y - portrait_size.y - 18)
		game.th.txt_center(ui, "ui_bold", Rect2(portrait.x - 36, inj_y, 72, 15),
			"魂伤", 11, HEALTH.lightened(0.28))

	# 副小菱形（碎元石补元，键帽 T）
	var stone := Vector2(342, 42) if touch else (Vector2(119, vp.y - 98) if readable else Vector2(101, vp.y - 96))
	var stone_size := Vector2.ONE * (28.0 if touch else (25.0 if readable else 26.0))
	var stone_cd := float(run.cult.get("stone_cooldown", 0.0))
	var can_stone: bool = game.wave_outro.can_stone if game.wave_outro != null else bool(sim.can_stone_absorb())
	var low_ess_pulse := _low_essence_t >= 3.0
	var stone_rim := GOLD.lightened(0.22) if (low_ess_pulse and can_stone) else (rim if can_stone else Color(rim, 0.50))
	if low_ess_pulse and can_stone and bool(game.show_fx):
		var p_alpha := 0.24 + 0.20 * sin(float(sim.elapsed) * 9.0)
		_jewel(ui, stone, stone_size + Vector2.ONE * 5.0, Color(GOLD, p_alpha), Color(GOLD, 0.85))
	_diamond_button(ui, game, "hud_stone", stone, stone_size, stone_rim, can_stone, low_ess_pulse and can_stone)
	paint.draw_file(ui, MINE_ICON, stone - Vector2(0, 2), Vector2.ONE * 26.0,
		Color(1, 1, 1, 0.52) if can_stone else Color(0.65, 0.68, 0.67, 0.34))
	_cooldown_mask(ui, stone, stone_size - Vector2.ONE * 2.0, stone_cd / ARENA.STONE_ABSORB_COOLDOWN)
	var gold_count := str(int(stats.gold))
	var status := "补元" if (touch and low_ess_pulse and can_stone) else ("按T补元" if (low_ess_pulse and can_stone) else ("%.1fs" % stone_cd if stone_cd > 0.05 else "%d石" % CULT.stone_absorb_cost(run.cult)))
	game.th.txt_center(ui, "bold", Rect2(stone.x - 28, stone.y - 9, 56, 18), gold_count, 13, TEXT)
	var status_w := 55.0 if low_ess_pulse and can_stone else 44.0
	var stone_label_y := (stone.y + stone_size.y + 1.0) if touch else (stone.y - stone_size.y - 22.0)
	var stone_label := Rect2(stone.x - status_w * 0.5, stone_label_y, status_w, 18)
	_plate(ui, stone_label, 5.0, Color(rim, 0.48))
	game.th.txt_center(ui, "ui_bold", stone_label, status, 11, GOLD if (low_ess_pulse and can_stone) else TEXT)
	if not touch:
		_keycap(ui, game.th, stone + Vector2(-stone_size.x * 0.72, -stone_size.y * 0.72),
			"T", rim, can_stone)

	# 刀锋三连条（生命 / 真元海 / 体力）
	var capacity := maxf(1.0, float(run.cult.get("zuida_zhenyuan", 440.0)))
	var essence := float(run.cult.get("zhenyuan", 0.0))
	var max_hp := maxi(1, int(sim.cached_stats["max_hp"]))
	var health := float(sim.hp)
	var pressure: float = game.battle_pressure if EXTREME.is_active_extreme(run.cult) else -1.0
	var purified := CULT.get_purified_essence(run.cult)
	var stamina := float(sim.stamina)
	var bar_x := 80.0 if touch else (152.0 if readable else 134.0)
	var bar_y := 12.0 if touch else (vp.y - (132.0 if readable else 122.0))
	var bar_width := 224.0 if touch else (278.0 if readable else 252.0)
	var bar_height := 23.0 if touch else (30.0 if readable else 27.0)
	var row_gap := bar_height + 3.0
	var hp_tint := Color("d5edf3") if EXTREME.get_physique_key(run.cult) == "beiming_bingpo" else HEALTH
	var health_bar := Rect2(bar_x, bar_y, bar_width, bar_height)
	var essence_bar := Rect2(bar_x, bar_y + row_gap, bar_width, bar_height)
	var stamina_bar := Rect2(bar_x, bar_y + row_gap * 2, bar_width, bar_height)
	var hp_back := _health_trail(sim) / float(max_hp)
	_vital(ui, game.th, health_bar, "气血", "%.0f/%d" % [health, max_hp],
		health / float(max_hp), hp_tint, rim, hp_back)
	var essence_label := CULT.ZHUAN_NAMES[clampi(int(run.cult.zhuanshu), 1, 5)] + "真元"
	var dry_brawl: bool = bool(sim.is_essence_dry_for_attack())
	var committed: float = sim.committed_essence()
	if committed > 0.0:
		essence_label += " · 留%d元" % ceili(committed)
	elif bool(sim.is_stone_vulnerable()):
		essence_label += " · 纳元调息"
	elif dry_brawl:
		essence_label += " · 气力搏杀"
	elif float(run.cult.get("depleted_timer", 0.0)) > 0.0:
		essence_label += " · 枯竭"
	elif purified > 0.0:
		essence_label += " · 精%.0f" % purified
	_vital(ui, game.th, essence_bar, essence_label, "%d/%d" % [floori(essence), roundi(capacity)],
		essence / capacity, run.essence_color(), rim)
	if pressure >= 0.0:
		_blade(ui, Rect2(bar_x + 8, essence_bar.end.y - 2, bar_width - 16, 2), pressure / 100.0,
			HEALTH if pressure >= 70.0 else Color("c9a3e3"), Color.TRANSPARENT)
	var dash_cd := float(sim.dash_cd)
	var dash_label := "气力不济" if not bool(sim.has_dash_stamina()) else ("气力 · 腾挪%.1fs" % dash_cd if dash_cd > 0.05 else "气力")
	_vital(ui, game.th, stamina_bar, dash_label, "%d/%d" % [floori(stamina), ARENA.STAMINA_MAX],
		stamina / ARENA.STAMINA_MAX, STAMINA, rim)
	_blade(ui, Rect2(bar_x + 5, stamina_bar.end.y + 3, bar_width - 10, 2.0),
		float(stats.xp) / maxf(1.0, float(stats.xp_next)), Color(GOLD, 0.8), Color.TRANSPARENT)
	var momentum := roundi(float(sim.gu_momentum))
	var divine_pct := roundi(divine_ratio * 100.0)
	var footer := "等级 %d  %s  蛊意 %d%%  元潮 %d%%" % [int(stats.level), str(sim.mind_label()), momentum, divine_pct]
	if int(sim.combo_count) >= 3:
		footer += "  %d连击" % int(sim.combo_count)
	var foot := Rect2(bar_x, stamina_bar.end.y + 8, bar_width, 20)
	_plate(ui, foot, 6.0, Color(rim, 0.30), Color(INK, 0.82))
	game.th.txt_center(ui, "ui", foot.grow(-3.0), footer, 12, GOLD)


func _health_trail(sim) -> float:
	var health := float(sim.hp)
	var now := float(sim.elapsed)
	if _sim_id != sim.get_instance_id() or now < _last_tick:
		_sim_id = sim.get_instance_id()
		_hp_trail = health
		_low_essence_t = 0.0
	elif health < _last_hp:
		_hp_trail = maxf(_hp_trail, _last_hp)
	elif now - float(sim.last_hurt_at) > 0.16:
		_hp_trail = move_toward(_hp_trail, health, clampf(now - _last_tick, 0.0, 0.1) * 45.0)
	if now > _last_tick:
		var dt_hud := clampf(now - _last_tick, 0.0, 0.1)
		var ess_ratio := float(sim.run.cult.get("zhenyuan", 0.0)) / maxf(1.0, float(sim.run.cult.get("zuida_zhenyuan", 440.0)))
		if ess_ratio < 0.25:
			_low_essence_t += dt_hud
		else:
			_low_essence_t = 0.0
	_last_tick = now
	_last_hp = health
	return maxf(health, _hp_trail)


func _vital(ui: CanvasItem, th, rect: Rect2, label: String, amount: String, fraction: float,
		color: Color, rim: Color, trail := 0.0) -> void:
	_plate(ui, rect, 7.0, Color(rim, 0.50), Color(INK, 0.92))
	var rail := Rect2(rect.position.x + 8, rect.end.y - 6, rect.size.x - 16, 4)
	_blade(ui, rail, fraction, color, Color.TRANSPARENT, trail)
	var size := 12 if rect.size.y <= 23 else 14
	var width: float = th.font("bold").get_string_size(amount, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var baseline := rect.position.y + (rect.size.y - 6.0) * 0.5 + size * 0.35
	var caption: String = th.fit_line(th.font("ui_bold"), label, size - 1, rect.size.x - 32.0 - width)
	th.txt(ui, "ui_bold", Vector2(rect.position.x + 12, baseline), caption, size - 1, color.lightened(0.43))
	th.txt(ui, "bold", Vector2(rect.end.x - width - 12, baseline), amount, size, TEXT)


func _draw_guigu_skills(ui: CanvasItem, paint, game, vp: Vector2, layout: int, rim: Color) -> void:
	var run = game.run
	var sim = game.sim
	var th = game.th
	var touch: bool = bool(game.touch_ui_active)
	var diamonds := layout == Layout.DIAMONDS
	var group_gap := 116.0 if touch else (118.0 if diamonds else 112.0)
	var main_r := Vector2.ONE * (39.0 if touch else (38.0 if diamonds else 36.0))
	var sub_r := Vector2.ONE * (27.0 if touch else (26.0 if diamonds else 25.0))
	var base_y := vp.y - (75.0 if touch else 67.0)
	var right_x := vp.x - (66.0 if touch else 58.0)
	var sub_off := Vector2(-46.0, -42.0) if touch else Vector2(-46.0, -39.0)

	var g3 := Vector2(right_x, base_y)
	var g2 := Vector2(right_x - group_gap, base_y)
	var g1 := Vector2(right_x - group_gap * 2.0, base_y)

	# 若解锁 >= 2 门杀招，在组 1（右 · 杀招主槽）上方紧凑排一行 1..4 快捷切换标签
	var sel_km := clampi(int(sim.selected_km_idx), 0, maxi(0, run.killer_moves.size() - 1))
	if run.killer_moves.size() >= 2:
		var km_count := mini(HOTKEY_SLOTS, run.killer_moves.size())
		var kw := 46.0
		var gap := 4.0
		var start_kx := g1.x - main_r.x
		var ky := g1.y - 112.0
		for i in range(km_count):
			var km: Dictionary = run.killer_moves[i]
			var st := _skill_state(game, km)
			var kr := Rect2(start_kx + float(i) * (kw + gap), ky, kw, 22.0)
			var k_ready := bool(st["ready"])
			var k_sel := i == sel_km
			_button(ui, game, "hud_km:%d" % i, kr, "", GOLD.lightened(0.18) if k_sel else (GOLD if k_ready else Color(rim, 0.50)), k_sel or k_ready, true)
			paint.draw_file(ui, str(km.get("icon", "")), kr.position + Vector2(13, 11), Vector2.ONE * 16,
				Color.WHITE if k_ready else Color(0.7, 0.74, 0.72, 0.75))
			th.txt_center(ui, "bold", Rect2(kr.position + Vector2(21, 0), Vector2(22, 22)), str(i + 1), 11,
				GOLD.lightened(0.18) if k_sel else (GOLD if k_ready else MUTED))

	# —— 组 1（攻 · 杀招）：左上「左」攻击蛊武技，右下「右」杀招（优先正式杀招，冷却中回退散手杀招） ——
	var atk_slots: Array[int] = run.find_role_slots("attack")
	var atk_slot: int = atk_slots[0] if not atk_slots.is_empty() else -1
	var atk_overcast := false
	for s in atk_slots:
		if bool(run.is_weapon_overcast(s)):
			atk_overcast = true
			break
	var atk_icon := ""
	var atk_id := ""
	var atk_col := rim
	var atk_fill := 1.0
	var atk_cd := 0.0
	if atk_slot >= 0:
		var aw: Dictionary = run.weapons[atk_slot]
		atk_id = str(aw.id)
		var adef: Dictionary = game.defs.weapons_by_id.get(str(aw["id"]), {})
		atk_icon = str(adef.get("icon", ""))
		atk_col = run.path_color(str(aw.get("path", ""))).lerp(TEXT, 0.18)
		atk_cd = float(sim.weapon_cds[atk_slot]) if atk_slot < sim.weapon_cds.size() else 0.0
		var atk_max := float(sim.weapon_cd_max[atk_slot]) if atk_slot < sim.weapon_cd_max.size() else 0.01
		atk_fill = 1.0 - atk_cd / maxf(0.01, atk_max)

	var momentum := clampf(float(sim.gu_momentum) / 100.0, 0.0, 1.0)
	var mom_hot := momentum >= 0.60
	var g1_sub := g1 + sub_off
	_jewel(ui, g1_sub, sub_r, Color(INK, 0.90), Color("e86b52") if atk_overcast else (GOLD if mom_hot else Color(atk_col, 0.78)))
	if not atk_icon.is_empty():
		paint.draw_file(ui, atk_icon, g1_sub - Vector2(0, 1), Vector2.ONE * 27.0,
			Color.WHITE if atk_cd <= 0.05 else Color(0.72, 0.77, 0.76, 0.72))
	elif atk_slot < 0:
		th.txt_center(ui, "ui_bold", Rect2(g1_sub - Vector2(18, 10), Vector2(36, 20)), "拳", 13, GOLD)
	_trace_progress(ui, _diamond(g1_sub, sub_r - Vector2.ONE * 2.0), atk_fill, GOLD if mom_hot else atk_col, 1.8)
	_role_tag(ui, th, g1_sub, sub_r, ("攻×%d" % atk_slots.size()) if atk_slots.size() >= 2 else "攻", atk_col)
	var atk_blk := _slot_block_tag(game, atk_slot, atk_cd)
	if atk_blk != "" and atk_blk != "冷却":
		_block_tag(ui, th, g1_sub + Vector2(0, sub_r.y + 6.0), atk_blk)
	if not touch:
		_keycap(ui, th, g1_sub + Vector2(-sub_r.x * 0.76, -sub_r.y * 0.70), "左", rim, true)

	var r_cd := float(sim.right_skill_cd)
	var r_max := maxf(0.01, float(sim.right_skill_cd_max))
	var fallback_ready: bool = atk_slot >= 0 and r_cd <= 0.0 and not WILD.refining(sim) and not sim.is_channeling_km() \
		and run.can_activate_weapon(atk_slot) and sim.can_spend_essence(run.weapon_essence_cost(atk_slot, run.effective_weapon_stats(atk_slot, sim.cached_stats)) * 1.4)
	var sword_block := ""
	if fallback_ready and atk_id in [SWORDS.SWORD, SWORDS.FLYING]:
		if SWORDS.busy(sim, atk_slot):
			sword_block = "歇剑中" if SWORDS.resting(sim, atk_slot) else "未归鞘"
		elif SWORDS.target_for(sim, run.effective_weapon_stats(atk_slot, sim.cached_stats).range, Vector2.ZERO).is_empty():
			sword_block = "无目标"
		fallback_ready = sword_block.is_empty()
	var active_km: Dictionary = run.killer_moves[sel_km] if not run.killer_moves.is_empty() else {}
	if not active_km.is_empty():
		var km_st := _skill_state(game, active_km)
		var channeling: bool = bool(sim.is_channeling_km())
		var km_ready := bool(km_st["ready"])
		var r_ready := km_ready or fallback_ready
		var r_rim := GOLD.lightened(0.24) if channeling else (GOLD.lightened(0.18) if (km_ready and mom_hot) else (GOLD if km_ready else (rim if fallback_ready else Color(rim, 0.45))))
		_diamond_button(ui, game, "hud_right_skill", g1, main_r, r_rim, r_ready and not channeling, channeling or (km_ready and mom_hot))
		paint.draw_file(ui, str(active_km.get("icon", "")), g1 - Vector2(0, 4), Vector2.ONE * 33.0,
			Color(1.08, 0.99, 0.86, 1.0) if (km_ready or channeling) else Color(0.70, 0.74, 0.73, 0.74))
		if channeling:
			var prog: float = float(sim.km_channel_progress())
			_trace_progress(ui, _diamond(g1, main_r - Vector2.ONE * 2.0), prog, GOLD.lightened(0.22), 2.5)
			var rem: float = float(sim.km_channel_remaining())
			th.txt_center(ui, "ui_bold", Rect2(g1.x - 24, g1.y + 7, 48, 14), "凝%.1fs" % rem, 9, GOLD.lightened(0.22))
		else:
			if km_ready and mom_hot and bool(game.show_fx):
				_trace_progress(ui, _diamond(g1, main_r - Vector2.ONE * 3.0),
					fposmod(float(sim.elapsed) * 1.4, 1.0), Color(GOLD, 0.78), 2.0)
			_cooldown_mask(ui, g1, main_r - Vector2.ONE * 2.0, float(km_st["cooldown"]))
			var r_txt := ("意%d%%" % roundi(momentum * 100.0) if momentum >= 0.1 else str(km_st["text"])) if km_ready else ("%.1fs" % r_cd if r_cd > 0.05 else str(km_st["text"]))
			th.txt_center(ui, "ui_bold", Rect2(g1.x - 26, g1.y + 9, 52, 15), r_txt, 10, GOLD if (km_ready and mom_hot) else TEXT)
		_name_tag(ui, th, g1, main_r, str(active_km.get("name", "杀招")).left(5), rim)
		if not touch:
			_keycap(ui, th, g1 + Vector2(-main_r.x * 0.88, main_r.y * 0.68), "右", r_rim, r_ready or channeling)
	else:
		var r_ready := fallback_ready
		var r_rim := GOLD.lightened(0.15) if (r_ready and mom_hot) else (rim if r_ready else Color(rim, 0.45))
		_diamond_button(ui, game, "hud_right_skill", g1, main_r, r_rim, r_ready, r_ready and mom_hot)
		if not atk_icon.is_empty():
			var tint := Color(1.08, 0.98, 0.80, 1.0) if r_ready else Color(0.68, 0.72, 0.70, 0.68)
			paint.draw_file(ui, atk_icon, g1 - Vector2(0, 4), Vector2.ONE * 34.0, tint)
		if r_ready and mom_hot and bool(game.show_fx):
			_trace_progress(ui, _diamond(g1, main_r - Vector2.ONE * 3.0),
				fposmod(float(sim.elapsed) * 1.4, 1.0), Color(GOLD, 0.72), 2.0)
		_cooldown_mask(ui, g1, main_r - Vector2.ONE * 2.0, r_cd / r_max)
		var r_txt := "%.1fs" % r_cd if r_cd > 0.05 else ("意%d%%" % roundi(momentum * 100.0) if momentum >= 0.1 else "散手")
		if sword_block != "":
			r_txt = sword_block
		th.txt_center(ui, "ui_bold", Rect2(g1.x - 24, g1.y + 9, 48, 15), r_txt, 10, GOLD if (r_ready and mom_hot) else TEXT)
		var label := "散手杀招" if atk_slot >= 0 else "左键搏杀"
		if atk_id in ["weapon_ri_moon_blade", "weapon_ri_moon_radiance"]:
			label = "三连月刃" if mom_hot else "双月连斩"
		elif atk_id == "weapon_ri_ice_blade":
			label = "冰刃旋扫"
		elif atk_id == SWORDS.SWORD:
			label = SWORDS.FORMS[run.get_weapon_gu_rank(run.weapons[atk_slot]) - 1]
			if SWORDS.has_gu(run, "item_ri_sword_intent_gu"):
				label += " · %d/3" % SWORDS.intent_charge(sim, atk_slot)
		elif atk_id == SWORDS.FLYING:
			label = "御剑弧斩"
			if SWORDS.has_gu(run, "item_ri_sword_nurture_gu"):
				label = "剑饵 %d/%d" % [int(sim.item_runtime.get("sword_bait", 2)), SWORDS.MAX_BAIT]
		elif atk_id == SWORDS.BLADE:
			label = "横扫清弹" if mom_hot else "横扫千军"
		elif atk_id == "weapon_ri_white_boar_gu":
			var power := int(run.cult.get("boar_strength", 0))
			label = "一猪之力" if power >= 3 else "淬体 %d/3" % power
		_name_tag(ui, th, g1, main_r, label, rim)
		if not touch:
			_keycap(ui, th, g1 + Vector2(-main_r.x * 0.88, main_r.y * 0.68), "右", r_rim, r_ready)

	# —— 组 2（防 · 移）：左上「Q」防御蛊/气力护体，右下「空」移动蛊/腾挪 ——
	var def_slot: int = run.find_role_slot("defense")
	var def_icon := ""
	var def_cd := float(sim.base_guard_cd)
	var def_max := ARENA.CANON_COMBAT.GUARD_COOLDOWN
	var def_col := rim
	var def_ready := ARENA.CANON_COMBAT.base_guard_ready(sim)
	if def_slot >= 0:
		var dw: Dictionary = run.weapons[def_slot]
		var ddef: Dictionary = game.defs.weapons_by_id.get(str(dw["id"]), {})
		var gu_cd := float(sim.weapon_cds[def_slot]) if def_slot < sim.weapon_cds.size() else 0.0
		var can_guard: bool = not ddef.get("rear_only", false) and run.can_activate_weapon(def_slot) and gu_cd <= 0.0 \
			and sim.can_spend_essence(run.weapon_essence_cost(def_slot, run.effective_weapon_stats(def_slot, sim.cached_stats)))
		# Q still uses the basic guard if the equipped Gu is unavailable.
		if can_guard or (not def_ready and not ddef.get("rear_only", false)):
			def_ready = can_guard
			def_icon = str(ddef.get("icon", ""))
			def_col = run.path_color(str(dw.get("path", ""))).lerp(TEXT, 0.18)
			def_cd = gu_cd
			def_max = maxf(0.01, float(sim.weapon_cd_max[def_slot]) if def_slot < sim.weapon_cd_max.size() else 5.0)
		else:
			def_slot = -1
	var def_overcast: bool = def_slot >= 0 and bool(run.is_weapon_overcast(def_slot))
	var g2_sub := g2 + sub_off
	_diamond_button(ui, game, "hud_defense_gu", g2_sub, sub_r, Color("e86b52") if def_overcast else (def_col if def_ready else Color(rim, 0.45)), def_ready, false)
	if not def_icon.is_empty():
		paint.draw_file(ui, def_icon, g2_sub - Vector2(0, 1), Vector2.ONE * 26.0,
			Color.WHITE if def_ready else Color(0.68, 0.72, 0.72, 0.65))
	else:
		th.txt_center(ui, "ui_bold", Rect2(g2_sub.x - 18, g2_sub.y - 8, 36, 16), "护体", 10,
			ESSENCE.lightened(0.2) if def_ready else MUTED)
	_cooldown_mask(ui, g2_sub, sub_r - Vector2.ONE * 2.0, def_cd / def_max)
	if def_cd > 0.05:
		th.txt_center(ui, "bold", Rect2(g2_sub.x - 18, g2_sub.y - 7, 36, 14), "%.1f" % def_cd, 10, TEXT)
	_role_tag(ui, th, g2_sub, sub_r, "防", def_col)
	var def_blk := _slot_block_tag(game, def_slot, def_cd)
	if def_blk != "" and def_blk != "冷却":
		_block_tag(ui, th, g2_sub + Vector2(0, sub_r.y + 6.0), def_blk)
	if not touch:
		_keycap(ui, th, g2_sub + Vector2(-sub_r.x * 0.76, -sub_r.y * 0.70), "Q", rim, def_ready)

	var mov_slot: int = run.find_role_slot("movement")
	var mov_icon := ""
	var mov_col := STAMINA
	if mov_slot >= 0:
		var mw: Dictionary = run.weapons[mov_slot]
		var mdef: Dictionary = game.defs.weapons_by_id.get(str(mw["id"]), {})
		mov_icon = str(mdef.get("icon", ""))
		mov_col = run.path_color(str(mw.get("path", ""))).lerp(TEXT, 0.18)
	var d_cd := float(sim.dash_cd)
	var locked: bool = sim.is_channeling_km() and sim.mind_concurrency() <= 1
	var d_ready: bool = not locked and d_cd <= 0.05 and bool(sim.has_dash_stamina())
	var mov_overcast: bool = mov_slot >= 0 and bool(run.is_weapon_overcast(mov_slot))
	_diamond_button(ui, game, "hud_dash", g2, main_r, Color("e86b52") if mov_overcast else (mov_col if d_ready else Color(rim, 0.43)), d_ready, false)
	if not mov_icon.is_empty():
		paint.draw_file(ui, mov_icon, g2 - Vector2(0, 4), Vector2.ONE * 33.0,
			Color.WHITE if d_ready else Color(0.65, 0.69, 0.69, 0.62))
	else:
		th.txt_center(ui, "ui_bold", Rect2(g2.x - 22, g2.y - 10, 44, 18), "腾挪", 12,
			GOLD if d_ready else MUTED)
	_cooldown_mask(ui, g2, main_r - Vector2.ONE * 2.0, d_cd / maxf(0.01, float(sim.dash_cd_max)))
	var d_txt := "凝招" if locked else ("%.1fs" % d_cd if d_cd > 0.05 else ("缺气" if not bool(sim.has_dash_stamina()) else "就绪"))
	th.txt_center(ui, "ui_bold", Rect2(g2.x - 24, g2.y + 9, 48, 15), d_txt, 10, TEXT if d_ready else MUTED)
	_name_tag(ui, th, g2, main_r, "腾挪", rim)
	if not touch:
		_keycap(ui, th, g2 + Vector2(-main_r.x * 0.88, main_r.y * 0.68), "空", rim, d_ready)

	# —— 组 3（辅 · 元潮）：左上「E」辅助/控制蛊，右下「R」元海潮涌爆发 ——
	var ctl_slot: int = run.find_role_slot("control")
	var ctl_icon := ""
	var ctl_cd := 0.0
	var ctl_max := 1.0
	var ctl_col := rim
	var ctl_ready := false
	if ctl_slot >= 0:
		var cw: Dictionary = run.weapons[ctl_slot]
		var cdef: Dictionary = game.defs.weapons_by_id.get(str(cw["id"]), {})
		ctl_icon = str(cdef.get("icon", ""))
		ctl_col = run.path_color(str(cw.get("path", ""))).lerp(TEXT, 0.18)
		ctl_cd = float(sim.weapon_cds[ctl_slot]) if ctl_slot < sim.weapon_cds.size() else 0.0
		ctl_max = maxf(0.01, float(sim.weapon_cd_max[ctl_slot]) if ctl_slot < sim.weapon_cd_max.size() else 1.0)
		ctl_ready = _control_ready(game)
	var g3_sub := g3 + sub_off
	var ctl_overcast: bool = ctl_slot >= 0 and bool(run.is_weapon_overcast(ctl_slot))
	_diamond_button(ui, game, "hud_control_gu", g3_sub, sub_r, Color("e86b52") if ctl_overcast else (ctl_col if ctl_ready else Color(rim, 0.43)), ctl_ready, false)
	if not ctl_icon.is_empty():
		paint.draw_file(ui, ctl_icon, g3_sub - Vector2(0, 1), Vector2.ONE * 26.0,
			Color.WHITE if ctl_ready else Color(0.68, 0.72, 0.72, 0.62))
	else:
		th.txt_center(ui, "ui", Rect2(g3_sub.x - 20, g3_sub.y - 7, 40, 14), "无辅蛊", 11, MUTED)
	if ctl_slot >= 0:
		_cooldown_mask(ui, g3_sub, sub_r - Vector2.ONE * 2.0, ctl_cd / ctl_max)
		if ctl_cd > 0.05:
			th.txt_center(ui, "bold", Rect2(g3_sub.x - 18, g3_sub.y - 7, 36, 14), "%.1f" % ctl_cd, 10, TEXT)
	_role_tag(ui, th, g3_sub, sub_r, "辅", ctl_col)
	var ctl_blk := _slot_block_tag(game, ctl_slot, ctl_cd)
	if ctl_blk != "" and ctl_blk != "冷却":
		_block_tag(ui, th, g3_sub + Vector2(0, sub_r.y + 6.0), ctl_blk)
	if not touch:
		_keycap(ui, th, g3_sub + Vector2(-sub_r.x * 0.76, -sub_r.y * 0.70), "E", rim, ctl_ready)

	var div_ratio := clampf(float(sim.divine_charge) / 100.0, 0.0, 1.0)
	var div_ready := div_ratio >= 0.999
	var low_ess_div := _low_essence_t >= 3.0 and div_ready
	var div_rim := GOLD.lightened(0.28) if low_ess_div else (GOLD.lightened(0.20) if div_ready else Color(rim, 0.48))
	if low_ess_div and bool(game.show_fx):
		var dp_alpha := 0.24 + 0.20 * sin(float(sim.elapsed) * 9.0 + 1.0)
		_jewel(ui, g3, main_r + Vector2.ONE * 5.0, Color(GOLD, dp_alpha), Color(GOLD, 0.88))
	_diamond_button(ui, game, "hud_divine", g3, main_r, div_rim, div_ready, div_ready)
	game.heroes.face(ui, run.char_def, game.heroes.current(run.char_def),
		g3 - Vector2(0, 4), Vector2.ONE * 30.0)
	_trace_progress(ui, _diamond(g3, main_r - Vector2.ONE * 2.0), div_ratio,
		GOLD.lightened(0.18) if div_ready else ESSENCE, 2.2)
	th.txt_center(ui, "ui_bold", Rect2(g3.x - 24, g3.y + 7, 48, 14),
		"潮涌满" if div_ready else "%d%%" % roundi(div_ratio * 100.0), 9, GOLD if div_ready else TEXT)
	_name_tag(ui, th, g3, main_r, "元海潮涌", rim)
	if div_ready and bool(game.show_fx):
		_trace_progress(ui, _diamond(g3, main_r - Vector2.ONE * 3.0),
			fposmod(float(sim.elapsed) * 1.35 + 0.3, 1.0), Color(GOLD, 0.78), 2.0)
	if not touch:
		_keycap(ui, th, g3 + Vector2(-main_r.x * 0.88, main_r.y * 0.68), "R", div_rim, div_ready)


func _draw_hunt_prompt(ui: CanvasItem, game, hunt: Dictionary, center: float, y: float, vp: Vector2 = Vector2(1280, 800)) -> void:
	var sim = game.sim
	var idx := WILD.nearest(sim)
	var busy := WILD.refining(sim)
	var remaining := minf(float(hunt.left), float(sim.time_left))
	var rim := HEALTH.lightened(0.2) if remaining < 2.0 else GOLD
	var box := Rect2(center - 170, y, 340, 31)
	_plate(ui, box, 9, rim, Color(INK, 0.93))
	var label := "野蛊逃散 · 靠近后按 F 择一炼化"
	if busy:
		var current: Dictionary = game.defs.weapons_by_id[hunt.fleeing[hunt.target].id]
		var protected: bool = sim.elapsed < sim.utility_guard_until and not sim.utility_guard_rear_only
		label = "炼化%s · 留在圈内 · %s" % [current.name, "护持中" if protected else "Q 护体"]
	elif idx >= 0:
		var gu: Dictionary = game.defs.weapons_by_id[hunt.fleeing[idx].id]
		var dest := "备用" if game.run.find_role_slot(gu.kind) >= 0 else "入槽"
		label = "%s · %s · %d 真元" % [gu.name, dest, int(WILD.COST)]
		var reason := ""
		if not WILD.has_time(sim, hunt):
			reason = "来不及炼化"
		elif sim.is_channeling_km():
			reason = "凝招中"
		elif not sim.can_spend_essence(WILD.COST):
			reason = "缺真元"
		var action := "瞬炼 [F]" if WILD.has_cicada(game.run) else "炼化 [F]"
		var ready := reason.is_empty()
		_button(ui, game, "hud_wild_gu", Rect2(center + 84, y + 3, 79, 24),
			action if ready else reason, rim, ready, ready)
		if bool(game.touch_ui_active):
			var thumb_pos := Vector2(vp.x - 66.0, vp.y - 210.0)
			var thumb_r := Vector2.ONE * 34.0
			_diamond_button(ui, game, "hud_wild_gu", thumb_pos, thumb_r, rim, ready, ready)
			var short_act := "瞬炼" if WILD.has_cicada(game.run) else "炼化"
			game.th.txt_center(ui, "ui_bold", Rect2(thumb_pos - Vector2(28, 12), Vector2(56, 24)),
				short_act if ready else reason.left(4), 13, GOLD.lightened(0.18) if ready else MUTED)
	game.th.txt_center(ui, "bold", Rect2(box.position + Vector2(5, 0), Vector2(49, 30)), "%.1fs" % remaining, 13, rim)
	game.th.txt_center(ui, "ui_bold", Rect2(center - 116, y, 198 if idx >= 0 and not busy else 272, 30), label, 13, TEXT)
	var fraction := float(hunt.progress) if busy else remaining / WILD.FLIGHT
	ui.draw_rect(Rect2(box.position + Vector2(10, 28), Vector2(320 * fraction, 2)), ESSENCE if busy else rim)


func _draw_wild_gu(ui: CanvasItem, paint, game, vp: Vector2) -> void:
	var sim = game.sim
	var hunt: Dictionary = sim.event_state.get("wild_gu", {})
	if hunt.is_empty():
		return
	var cam = game.depth_cam
	if int(hunt.host) >= 0:
		for enemy in game.battle_objects.enemies:
			if int(enemy.uid) != int(hunt.host):
				continue
			var at: Vector2 = game.motion.position(enemy)
			var pos: Vector2 = cam.project(at, float(enemy.radius) + 45.0)
			var ring: PackedVector2Array = cam.project_ground_circle(at, float(enemy.radius) + 11, 30)
			ui.draw_polyline(ring, Color(GOLD, 0.82), 1.8, true)
			_plate(ui, Rect2(pos - Vector2(43, 11), Vector2(86, 22)), 8, GOLD)
			var tag := "持蛊" if game.run.arena_id == "shang_arena" else "寄生"
			game.th.txt_center(ui, "ui_bold", Rect2(pos - Vector2(19, 11), Vector2(38, 22)), tag, 12, GOLD)
			for i in 2:
				var def: Dictionary = game.defs.weapons_by_id[hunt.ids[i]]
				paint.draw_file(ui, def.icon, pos + Vector2(-29 + 58 * i, 0), Vector2.ONE * 19)
			return
	var chosen := int(hunt.target) if WILD.refining(sim) else WILD.nearest(sim)
	for i in hunt.fleeing.size():
		var prey: Dictionary = hunt.fleeing[i]
		var gu: Dictionary = game.defs.weapons_by_id[prey.id]
		var pos: Vector2 = cam.project(prey.pos, 17.0)
		if not Rect2(Vector2.ZERO, vp).grow(52).has_point(pos):
			continue
		var tint := GOLD if i == chosen else ESSENCE
		if i == chosen:
			var reach: PackedVector2Array = cam.project_ground_circle(prey.pos, WILD.REACH, 48)
			ui.draw_polyline(reach, Color(tint, 0.65), 1.5, true)
			ui.draw_line(cam.project(sim.player_pos, 16.0), pos, Color(tint, 0.78), 1.8, true)
		var bob := 2.5 * sin(float(sim.elapsed) * 7.0 + PI * i) if game.show_fx else 0.0
		pos.y += bob
		ui.draw_circle(pos, 18, Color(INK, 0.94))
		ui.draw_arc(pos, 18, 0, TAU, 32, tint, 1.6, true)
		if i == int(hunt.target):
			ui.draw_arc(pos, 21, -PI / 2, -PI / 2 + TAU * float(hunt.progress), 42, ESSENCE.lightened(0.3), 3, true)
		if not paint.draw_file(ui, gu.icon, pos, Vector2.ONE * 29):
			game.th.txt_center(ui, "ui_bold", Rect2(pos - Vector2.ONE * 14, Vector2.ONE * 28), str(gu.name).left(1), 16, tint)
		var tag := Rect2(pos + Vector2(-40, 21), Vector2(80, 19))
		_plate(ui, tag, 6, tint)
		var role := str({"movement":"移", "defense":"防", "control":"控"}[gu.kind])
		game.th.txt_center(ui, "ui_bold", tag, role + " · " + str(gu.name), 11, tint)


func draw_world_status(ui: CanvasItem, paint, game, vp: Vector2) -> void:
	var sim = game.sim
	if sim == null or not bool(game.depth_cam.valid):
		return
	_draw_wild_gu(ui, paint, game, vp)
	var p_scr: Vector2 = game.depth_cam.project(game.motion.player, 18.0)
	var th = game.th
	if bool(sim.is_stone_vulnerable()):
		var pulse := 0.55 + 0.3 * sin(float(sim.elapsed) * 14.0)
		ui.draw_arc(p_scr + Vector2(0, 12), 28.0, 0.0, TAU, 32, Color(ESSENCE, pulse), 1.6, true)
		th.txt_center(ui, "ui_bold", Rect2(p_scr.x - 54, p_scr.y - 38, 108, 16), "纳元调息（易伤）", 10, Color("ff9e64"))
	if not bool(sim.is_channeling_km()):
		return
	var prog: float = float(sim.km_channel_progress())
	var parts: Array = sim.km_channel.km.get("required_gu", [])
	var stage := ARENA.CANON_COMBAT.channel_stage(sim)
	var steady: bool = sim.km_channel_has_guard_or_poise()
	var tint := ESSENCE.lightened(0.18) if steady else GOLD
	var anchor := Vector2(clampf(p_scr.x, 100, vp.x - 100), p_scr.y - 78)
	if anchor.y < 132:
		anchor.y = p_scr.y + 48
	var bar := Rect2(anchor - Vector2(94, 14), Vector2(188, 30))
	_plate(ui, bar, 7, tint, Color(INK, 0.92))
	var title := str(sim.km_channel_name())
	if not parts.is_empty():
		title = "%d/%d  %s" % [stage + 1, parts.size(), parts[stage].get("gu_name", title)]
	th.txt_center(ui, "ui_bold", Rect2(bar.position, Vector2(117, 23)), title, 12, TEXT)
	th.txt_center(ui, "ui_bold", Rect2(anchor.x + 21, bar.position.y, 68, 23), "护持中" if steady else "Q 护体", 11, tint)
	var count := maxi(1, parts.size())
	var width := 174.0 / count
	for i in count:
		var segment := Rect2(bar.position + Vector2(8 + width * i, 23), Vector2(width - 3, 3))
		ui.draw_rect(segment, Color(tint, 0.22))
		segment.size.x *= clampf(prog * count - i, 0, 1)
		ui.draw_rect(segment, tint)


func _role_tag(ui: CanvasItem, th, c: Vector2, r: Vector2, text: String, color: Color) -> void:
	var pos := c + Vector2(r.x * 0.54, -r.y * 0.62)
	var w := 16.0 if text.length() <= 1 else 28.0
	var badge := Rect2(pos - Vector2(w * 0.5, 7), Vector2(w, 14))
	_plate(ui, badge, 4.0, Color(color, 0.55), Color(INK, 0.90))
	th.txt_center(ui, "ui_bold", badge, text, 10, color)


func _block_tag(ui: CanvasItem, th, center: Vector2, text: String) -> void:
	var badge := Rect2(center - Vector2(16, 7), Vector2(32, 13))
	var col := Color("f08c68") if text == "越阶" or text == "欠粮" else Color("8cc8e8")
	_plate(ui, badge, 3.0, Color(col, 0.72), Color(INK, 0.92))
	th.txt_center(ui, "ui_bold", badge, text, 10, col)


static func _slot_block_tag(game, slot: int, cd: float) -> String:
	var run = game.run
	var sim = game.sim
	if slot < 0 or slot >= (run.weapons as Array).size():
		return ""
	if run.is_weapon_dormant(slot):
		return "休眠"
	if not bool(run.can_activate_weapon(slot)):
		return "越阶"
	if run.is_weapon_hungry(slot):
		return "欠粮"
	if run.weapons[slot].id == SWORDS.FLYING and SWORDS.busy(sim, slot):
		return "歇剑" if SWORDS.resting(sim, slot) else "御剑"
	var ws: Dictionary = run.effective_weapon_stats(slot, sim.cached_stats)
	var cost: float = float(run.weapon_essence_cost(slot, ws))
	if not bool(sim.can_spend_essence(cost)):
		return "缺元"
	if cd > 0.05:
		return "冷却"
	return ""


func _name_tag(ui: CanvasItem, th, c: Vector2, r: Vector2, text: String, rim: Color) -> void:
	var box := Rect2(c.x - 36.0, c.y + r.y + 2.0, 72.0, 20.0)
	_plate(ui, box, 5.0, Color(rim, 0.42), Color(INK, 0.94))
	th.txt_center(ui, "ui", box, text, 12, TEXT)


func _keycap(ui: CanvasItem, th, center: Vector2, label: String, rim: Color, active: bool) -> void:
	var r := Vector2(10.0, 10.0) if label.length() <= 1 else Vector2(13.0, 10.0)
	_jewel(ui, center, r, INK, rim if active else Color(rim, 0.45))
	th.txt_center(ui, "bold", Rect2(center - Vector2(12, 8), Vector2(24, 16)), label, 11, GOLD if active else MUTED)


func _skill_state(game, km: Dictionary) -> Dictionary:
	if km.is_empty():
		return {"ready": false, "text": "", "cooldown": 0.0}
	if game.sim.is_channeling_km() or WILD.refining(game.sim):
		return {"ready": false, "text": "凝招" if game.sim.is_channeling_km() else "炼蛊", "cooldown": 0.0}
	var left: float = float(game.run.km_cooldowns.get(str(km.id), 0.0))
	var cost := SKILLS.killer_move_cost(game.run.cult, km)
	var enabled: bool = game.run.can_activate_killer_move(km)
	var ready: bool = left <= 0.0 and enabled and bool(game.sim.can_spend_essence(cost))
	var status := "%.1fs" % left if left > 0.0 else ("待催蛊" if not enabled else ("%d元" % ceili(cost) if ready else "缺元"))
	var duration := SKILLS.killer_move_cooldown(game.run.cult, km) + float(km.get("tail", 0.0))
	return {"ready": ready, "text": status, "cooldown": clampf(left / duration, 0.0, 1.0)}


func _control_ready(game) -> bool:
	if game.wave_outro != null:
		return game.wave_outro.control_ready
	var run = game.run
	var sim = game.sim
	if sim.is_channeling_km() and sim.mind_concurrency() < 3:
		return false
	for i in run.weapons.size():
		var id := str(run.weapons[i]["id"])
		var def: Dictionary = game.defs.weapons_by_id.get(id, {})
		if def.get("kind") != "control" or not run.can_activate_weapon(i):
			continue
		if i < sim.weapon_cds.size() and float(sim.weapon_cds[i]) > 0.0:
			continue
		var stats: Dictionary = run.effective_weapon_stats(i, sim.cached_stats)
		if bool(sim.can_spend_essence(run.weapon_essence_cost(i, stats))):
			return true
	return false


func _button(ui: CanvasItem, game, id: String, rect: Rect2, label: String, rim: Color,
		active := false, enabled := true) -> void:
	var poly := _chamfer(rect, 7.0)
	var focus := _highlighted(ui, game, id, poly, rect, enabled)
	var ink := INK.lerp(rim, 0.06)
	_plate(ui, rect, 7.0, Color(rim.lightened(0.22), 1.0) if focus else Color(rim, 0.54),
		Color(ink.lightened(0.17), 0.91) if focus or active else Color(ink, 0.76))
	if not label.is_empty():
		game.th.txt_center(ui, "ui_bold", rect, label, 13, GOLD if active else (TEXT if enabled else MUTED))
	game.hits.append({"id": id, "rect": rect, "shape": poly, "enabled": enabled})


func _diamond_button(ui: CanvasItem, game, id: String, center: Vector2, radius: Vector2,
		rim: Color, enabled: bool, active := false) -> void:
	var rect := Rect2(center - radius, radius * 2.0)
	var poly := _diamond(center, radius)
	var focus := _highlighted(ui, game, id, poly, rect, enabled)
	var ink := INK.lerp(rim, 0.07)
	var fill := Color(ink.lightened(0.11), 0.93) if focus or active else Color(ink, 0.88)
	_jewel(ui, center, radius, fill, GOLD.lightened(0.16) if focus else rim)
	game.hits.append({"id": id, "rect": rect, "shape": poly, "enabled": enabled})


func _highlighted(ui: CanvasItem, game, id: String, shape: PackedVector2Array, rect: Rect2, enabled: bool) -> bool:
	if not enabled:
		return false
	if game.wave_outro != null:
		return Geometry2D.is_point_in_polygon(game.wave_outro.aim, shape)
	if "pointer" in ui and Geometry2D.is_point_in_polygon(ui.pointer, shape):
		return true
	if "focus" in ui and ui.focus >= 0 and ui.focus < ui.buttons.size():
		var current: Dictionary = ui.buttons[ui.focus]
		return current.action == id and current.rect == rect
	return false


func _diamond(c: Vector2, r: Vector2) -> PackedVector2Array:
	return PackedVector2Array([c - Vector2(0, r.y), c + Vector2(r.x, 0),
		c + Vector2(0, r.y), c - Vector2(r.x, 0)])


func _jewel(ui: CanvasItem, c: Vector2, r: Vector2, fill: Color, rim: Color) -> void:
	var poly := _diamond(c, r)
	ui.draw_colored_polygon(_diamond(c + Vector2(0, 2), r), Color(0.01, 0.015, 0.02, 0.48))
	ui.draw_colored_polygon(poly, fill)
	_outline(ui, poly, rim)
	if r.x >= 22.0:
		_outline(ui, _diamond(c, r - Vector2.ONE * 3), Color(rim, 0.32))


func _cooldown_mask(ui: CanvasItem, c: Vector2, r: Vector2, fraction: float) -> void:
	var f := clampf(fraction * 1.98, 0.0, 1.98)
	if f < 0.02:
		return
	var top := c - Vector2(0, r.y)
	var right := c + Vector2(r.x, 0)
	var left := c - Vector2(r.x, 0)
	var bottom := c + Vector2(0, r.y)
	var mask := PackedVector2Array([top, top.lerp(right, f), top.lerp(left, f)]) if f <= 1.0 else \
		PackedVector2Array([top, right, right.lerp(bottom, f - 1.0), left.lerp(bottom, f - 1.0), left])
	ui.draw_colored_polygon(mask, Color(0.03, 0.05, 0.06, 0.68))


func _trace_progress(ui: CanvasItem, poly: PackedVector2Array, amount: float, color: Color, width := 1.4) -> void:
	var steps := clampf(amount, 0.0, 1.0) * float(poly.size())
	for i in range(ceili(steps)):
		var end := poly[i].lerp(poly[(i + 1) % poly.size()], minf(steps - i, 1.0))
		ui.draw_line(poly[i], end, color, width, true)


func _chamfer(r: Rect2, cut: float) -> PackedVector2Array:
	var c := minf(cut, minf(r.size.x, r.size.y) * 0.45)
	return PackedVector2Array([r.position + Vector2(c, 0), Vector2(r.end.x - c, r.position.y),
		Vector2(r.end.x, r.position.y + c), r.end - Vector2(0, c),
		r.end - Vector2(c, 0), Vector2(r.position.x + c, r.end.y),
		Vector2(r.position.x, r.end.y - c), r.position + Vector2(0, c)])


func _plate(ui: CanvasItem, r: Rect2, cut: float, rim: Color, fill := Color(INK, 0.86)) -> void:
	var points := _chamfer(r, cut)
	ui.draw_colored_polygon(points, fill)
	_outline(ui, points, rim)


func _outline(ui: CanvasItem, points: PackedVector2Array, color: Color) -> void:
	if color.a <= 0.0:
		return
	var closed := points.duplicate()
	closed.append(points[0])
	ui.draw_polyline(closed, color, 1.0, true)


func _blade(ui: CanvasItem, r: Rect2, fraction: float, color: Color, rim: Color, trail := 0.0) -> void:
	_plate(ui, r, r.size.y, rim, Color(0.035, 0.062, 0.068, 0.83))
	for fill in [Vector2(trail, 0.36), Vector2(fraction, color.a)]:
		var w := r.size.x * clampf(fill.x, 0.0, 1.0)
		if w >= 1.0:
			var filled := Rect2(r.position, Vector2(w, r.size.y))
			ui.draw_colored_polygon(_chamfer(filled, r.size.y), Color(color, fill.y))
