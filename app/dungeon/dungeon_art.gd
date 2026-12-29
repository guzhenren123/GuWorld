extends RefCounted

# 地牢绘图资源只在表现层替换。乱斗地面、旧档的门名与贴图标识保持原值。
const ROOT := "res://art/mod/dungeon/"
const ATLAS := ROOT + "atlas.png"
const GATE := ROOT + "gate.png"
const BOSS := ROOT + "boss.png"
const AREAS := {
	"qingmao": "青茅山", "stone_forest": "石林", "huanglong": "黄龙江",
	"white_bone": "白骨山", "shang_arena": "商家城", "sancha": "三叉山", "hu_immortal": "狐仙福地",
}
const PURPOSE := {
	"gu_room": "清剿妖兽", "mine_room": "额外元石", "relic_room": "清剿守卫",
	"elite_room": "强敌镇守", "shop_room": "休整补给", "forge_room": "合炼蛊虫",
	"event_room": "探索奇遇", "boss_room": "挑战首领",
}
const GOLD := Color("edca88")
const JADE := Color("8edbc6")
const CREAM := Color("fcf3de")
const INK := Color("0d2427")


static func floor_path(st) -> String:
	var key: String = st.room_type if st.room_type in ["shop_room", "forge_room"] else st.arena_id
	return ROOT + key + ".png"


static func destination(pt: Dictionary) -> String:
	if pt.get("is_next_chapter", false):
		return AREAS.get(str(pt.target_arena_id), str(pt.title))
	return str(pt.title)


static func diamond(ui: CanvasItem, p: Vector2, size: float, col: Color) -> void:
	if size < 0.6:
		return
	var x := Vector2(size, 0)
	var y := Vector2(0, size)
	ui.draw_colored_polygon(PackedVector2Array([p - x, p - y, p + x, p + y]), col)


static func panel(ui: CanvasItem, box: Rect2, rim: Color, bg := Color("0a1b1eea"), cut := 7.0) -> void:
	var a := box.position
	var b := box.end
	var c := Vector2(b.x, a.y)
	var d := Vector2(a.x, b.y)
	var x := Vector2(cut, 0)
	var y := Vector2(0, cut)
	var pts := PackedVector2Array([a + x, c - x, c + y, b - y, b - x, d + x, d - y, a + y])
	ui.draw_colored_polygon(pts, bg)
	pts.append(pts[0])
	ui.draw_polyline(pts, rim, 1.2, true)
	ui.draw_line(a + x, a + 3.4 * x, Color(GOLD, rim.a), 1.65, true)
	ui.draw_line(b - x, b - 3.4 * x, Color(GOLD, rim.a), 1.65, true)
