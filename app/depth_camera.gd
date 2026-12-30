extends RefCounted

# Shared projection / inverse-projection camera for 2D and 2.5D rendering.
# Holds the snapshot of the last presented frame so mouse unprojection,
# shaders, ground telegraphs, shadows, and Y-sorted entities always agree.

const DEPTH_ZOOM := 1.24
const DEPTH_SLOPE := 0.736
const DEPTH_PERSPECTIVE := 0.00049

const FLAT_ZOOM := 1.0
const FLAT_SLOPE := 1.0
const FLAT_PERSPECTIVE := 0.0

var enabled := true
var viewport_size := Vector2(1280.0, 800.0)
var origin := Vector2(640.0, 400.0)
var focus := Vector2(1110.0, 705.0)
var shake := Vector2.ZERO
var zoom := DEPTH_ZOOM
var slope := DEPTH_SLOPE
var perspective := DEPTH_PERSPECTIVE
var arena_rect := Rect2(0.0, 0.0, 2220.0, 1410.0)
var valid := false


func begin_frame(vp: Vector2, p_arena_rect: Rect2, player_pos: Vector2, p_shake: Vector2, is_25d: bool,
		flat_zoom := FLAT_ZOOM) -> void:
	enabled = is_25d
	viewport_size = vp
	arena_rect = p_arena_rect
	shake = p_shake
	zoom = DEPTH_ZOOM if is_25d else maxf(0.1, flat_zoom)
	slope = DEPTH_SLOPE if is_25d else FLAT_SLOPE
	perspective = DEPTH_PERSPECTIVE if is_25d else FLAT_PERSPECTIVE

	var half: Vector2
	if is_25d:
		half = Vector2(vp.x * 0.5 / zoom, vp.y * 0.5 / maxf(0.1, zoom * slope))
	else:
		half = vp * 0.5 / zoom

	var lo: Vector2 = arena_rect.position + half
	var hi: Vector2 = arena_rect.end - half
	focus = Vector2(
		_camera_axis(player_pos.x, lo.x, hi.x),
		_camera_axis(player_pos.y, lo.y, hi.y)
	)
	origin = vp * 0.5 + p_shake
	valid = true


func scale_at(world: Vector2) -> float:
	if not enabled:
		return zoom
	var rel_y := world.y - focus.y
	var denom := maxf(0.20, 1.0 - rel_y * perspective)
	return zoom / denom


func project(world: Vector2, elevation: float = 0.0) -> Vector2:
	if not enabled:
		return origin + (world - focus + Vector2(0.0, -elevation)) * zoom
	var rel := world - focus
	var s := scale_at(world)
	return origin + Vector2(rel.x, rel.y * slope - elevation) * s


func unproject(screen: Vector2) -> Vector2:
	if not enabled:
		return focus + (screen - origin) / zoom
	var q := (screen - origin) / maxf(0.001, zoom)
	var denom := slope + q.y * perspective
	if absf(denom) < 0.001:
		denom = 0.001 if denom >= 0.0 else -0.001
	var rel_y := q.y / denom
	var rel_x := q.x * (1.0 - rel_y * perspective)
	return focus + Vector2(rel_x, rel_y)


func is_screen_in_viewport(screen: Vector2) -> bool:
	return Rect2(Vector2.ZERO, viewport_size).has_point(screen)


func ground_offset_2d() -> Vector2:
	return origin - focus * zoom


static var _unit_circles: Dictionary = {}


static func _unit_circle(segments: int) -> PackedVector2Array:
	var count := maxi(8, segments)
	if _unit_circles.has(count):
		return _unit_circles[count]
	var pts := PackedVector2Array()
	pts.resize(count)
	for i in range(count):
		var a := TAU * float(i) / float(count)
		pts[i] = Vector2(cos(a), sin(a))
	_unit_circles[count] = pts
	return pts


func project_ground_circle(center: Vector2, radius: float, segments: int = 36) -> PackedVector2Array:
	var unit := _unit_circle(segments)
	var count := unit.size()
	var pts := PackedVector2Array()
	pts.resize(count + 1)
	for i in range(count):
		pts[i] = project(center + unit[i] * radius, 0.0)
	pts[count] = pts[0]
	return pts


func project_ground_arc(center: Vector2, radius: float, a0: float, a1: float, segments: int = 24) -> PackedVector2Array:
	var count := maxi(4, segments)
	var pts := PackedVector2Array()
	pts.resize(count + 1)
	for i in range(count + 1):
		var t := float(i) / float(count)
		var a := lerpf(a0, a1, t)
		pts[i] = project(center + Vector2(cos(a), sin(a)) * radius, 0.0)
	return pts


func project_ground_rect(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(5)
	pts[0] = project(r.position, 0.0)
	pts[1] = project(Vector2(r.end.x, r.position.y), 0.0)
	pts[2] = project(r.end, 0.0)
	pts[3] = project(Vector2(r.position.x, r.end.y), 0.0)
	pts[4] = pts[0]
	return pts


func project_ground_lane(start: Vector2, dir: Vector2, length: float, half_w: float) -> PackedVector2Array:
	var fwd := dir.normalized() if not dir.is_zero_approx() else Vector2.RIGHT
	var side := fwd.orthogonal() * half_w
	var end := start + fwd * length
	var pts := PackedVector2Array()
	pts.resize(5)
	pts[0] = project(start - side, 0.0)
	pts[1] = project(start + side, 0.0)
	pts[2] = project(end + side, 0.0)
	pts[3] = project(end - side, 0.0)
	pts[4] = pts[0]
	return pts


static func _camera_axis(value: float, lo: float, hi: float) -> float:
	if hi <= lo:
		return (lo + hi) * 0.5
	var zone := minf(26.0, (hi - lo) * 0.25)
	if value < lo + zone:
		var x := maxf(0.0, value - lo + zone)
		return lo + x * x / (4.0 * zone)
	if value > hi - zone:
		var x := maxf(0.0, hi - value + zone)
		return hi - x * x / (4.0 * zone)
	return value
