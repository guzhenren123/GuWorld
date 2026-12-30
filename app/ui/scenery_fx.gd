extends RefCounted

# 风物层只读镜头与演出时间，不推进战斗随机数，也不在暂停时单独计时。
enum Kind { LEAF, PETAL, DUST, SNOW, EMBER, STREAK }
const WINDS := {
	"courtyard": [Kind.LEAF, Vector2(21, 13), Color("e49956"), Color("fbda8a")],
	"qingmao": [Kind.LEAF, Vector2(29, 12), Color("a6cf77"), Color("f3df8c")],
	"stone_forest": [Kind.DUST, Vector2(-5, -9), Color("bd9cff"), Color("d6e6ff")],
	"huanglong": [Kind.STREAK, Vector2(-44, 5), Color("efae58"), Color("fff6ae")],
	"white_bone": [Kind.SNOW, Vector2(-14, 30), Color("d2ebff"), Color("ffffff")],
	"shang_arena": [Kind.EMBER, Vector2(11, -29), Color("ff7846"), Color("ffd080")],
	"sancha": [Kind.STREAK, Vector2(64, 23), Color("c7d9ec"), Color("e1eeff")],
	"hu_immortal": [Kind.PETAL, Vector2(-24, 16), Color("ff9fae"), Color("ffdfde")],
}


static func draw(game, ui: CanvasItem, scene: String, pressure: float = 0.0) -> void:
	if not game.show_fx or game.detail <= 0 or game.mobile_perf_mode or pressure >= 0.68:
		return
	if not WINDS.has(scene):
		return
	var cam = game.depth_cam
	var area: Rect2 = cam.arena_rect
	if not area.has_area():
		return
	var wind: Array = WINDS[scene]
	var kind: int = wind[0]
	var velocity: Vector2 = wind[1]
	var t: float = game.motion.time
	var strength := 1.0 - smoothstep(0.20, 0.68, pressure)
	var screen := Rect2(Vector2.ZERO, cam.viewport_size).grow(16.0)
	var player: Vector2 = cam.project(game.motion.player)
	var count := 56 if game.detail >= 2 else 30
	for i in count:
		# 低差异序列均匀分布在地图上，改变画质不会重置已有的风物。
		var phase := float(i) * 2.40
		var beat := t * (0.66 + 0.16 * cos(phase)) + phase
		var drift := velocity * (t * (1.0 + 0.22 * cos(phase)))
		drift += Vector2(13.0 * sin(beat), 6.0 * cos(beat * 1.34))
		var uv := (Vector2(0.18 + i * 0.754878, 0.73 + i * 0.569840) + drift / area.size).posmod(1.0)
		var world := area.position + uv * area.size
		var p: Vector2 = cam.project(world, 9.0 + 8.0 * sin(beat))
		if not screen.has_point(p):
			continue
		var edge := minf(minf(uv.x, uv.y), minf(1.0 - uv.x, 1.0 - uv.y))
		var fade := strength * smoothstep(0.0, 0.055, edge) * smoothstep(95.0, 225.0, p.distance_to(player))
		if fade <= 0.01:
			continue
		var tint: Color = wind[2].lerp(wind[3], 0.5 + 0.5 * sin(phase))
		tint.a = fade * (0.42 + 0.21 * sin(beat * 1.79))
		var size: float = cam.scale_at(world) * (1.0 + 0.29 * cos(phase))
		match kind:
			Kind.LEAF, Kind.PETAL:
				var blade := Vector2.from_angle(0.83 * sin(beat) + phase) * size
				var tip := blade * (3.3 if kind == Kind.PETAL else 5.8)
				var side := blade.orthogonal() * (2.1 if kind == Kind.PETAL else 1.25) * cos(beat * 1.7)
				ui.draw_line(p - tip, p + side, tint, size * 1.7, true)
				ui.draw_line(p + side, p + tip, tint.lightened(0.24), size * 1.3, true)
			Kind.STREAK:
				ui.draw_line(p, p + velocity * (0.24 * size), Color(tint, tint.a * 0.61), size, true)
			Kind.SNOW:
				ui.draw_circle(p, size * 1.45, tint, true, -1.0, true)
			Kind.DUST, Kind.EMBER:
				ui.draw_circle(p, size * 3.2, Color(tint, tint.a * 0.18))
				ui.draw_line(p, p + velocity * size * 0.12, tint, size * 1.6, true)
