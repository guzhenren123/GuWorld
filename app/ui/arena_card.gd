extends RefCounted

# Both paths into a battle show the same landscape, lock condition and selection.
static func draw(ui: CanvasItem, paint, th, arena: Dictionary, meta, rect: Rect2, selected: bool, action_id: String = "") -> void:
	var id := str(arena.id)
	var unlocked: bool = meta.is_arena_unlocked(id)
	var hover: bool = th._highlighted(ui, action_id, rect) if not action_id.is_empty() else ("pointer" in ui and rect.has_point(ui.pointer))
	var rim := "accent" if selected or hover else "border_warm"
	th.panel(ui, rect, "bg_card_alt" if selected else "bg_card", rim, 2.0 if selected else 1.0)
	var img := Rect2(rect.position + Vector2(5, 5), Vector2(rect.size.x - 10, rect.size.y - 72))
	if not paint.landscape(ui, id, img):
		ui.draw_rect(img, th.c("progress_track"))
		th.txt_center(ui, "bold", img, str(arena.event_title), 13, th.c("ink_primary"))
	if not unlocked:
		ui.draw_rect(img, Color("11212c54"))
	var flag := ""
	if not unlocked:
		flag = "未解锁"
	elif selected:
		flag = "已选"
	else:
		flag = meta.arena_highest_diff_label(id)
	if not flag.is_empty():
		var tag := Rect2(img.position + Vector2(4, 4), Vector2(57, 23))
		ui.draw_rect(tag, Color("892d21f5") if selected else Color("092227ed"))
		th.txt_center(ui, "ui_bold", tag, flag, 12, Color("fff3cd"))
	var base := Vector2(rect.position.x + 10, img.end.y)
	th.txt(ui, "bold", base + Vector2(0, 21), str(arena.name), 16, th.c("ink_title"))
	if unlocked:
		th.txt(ui, "ui", base + Vector2(0, 40), "首领  " + str(arena.boss), 12, th.c("accent"))
		th.txt(ui, "ui", base + Vector2(0, 56), "奇遇  " + str(arena.event_title), 12, th.c("ink_muted"))
	else:
		th.draw_wrapped(ui, "ui", base + Vector2(0, 40), rect.size.x - 20, meta.arena_lock_hint(id), 12, th.c("ink_muted"), 16, 2)


static func draw_dao_picker(game, ui: CanvasItem, hits: Array, r: Rect2, action: String) -> void:
	var th = game.th
	var hard: bool = game.setup_dao_mode == game.RUN_STATE.DAO_MODE_HARDCORE
	th.panel(ui, r, "bg_sidebar", "border_warm", 1.0)
	th.txt(ui, "brush", r.position + Vector2(13, 29), "道途", 20, th.c("ink_title"))
	var width := (r.size.x - 26) * 0.5
	th.tab_btn(ui, hits, action + ":casual", Rect2(r.position + Vector2(10, 41), Vector2(width, 33)), "休闲", not hard)
	th.tab_btn(ui, hits, action + ":hardcore", Rect2(r.position + Vector2(width + 16, 41), Vector2(width, 33)), "硬核", hard)
	var cost: int = game.RUN_STATE.CICADA_HARDCORE_LUCK_COST if hard else game.RUN_STATE.CICADA_LUCK_COST
	var hint := "关闭快速合炼，炼蛊失败有损毁风险。" if hard else "可快速合炼，炼蛊失败不会损毁主蛊。"
	th.draw_wrapped(ui, "ui", r.position + Vector2(12, 96), r.size.x - 24, hint, 13, th.c("ink_primary"), 18, 2)
	th.txt(ui, "ui_bold", r.position + Vector2(12, 139), "春秋蝉回溯消耗 %d 气运" % cost, 12, th.c("accent"))
