extends RefCounted

# 地标归属由 A1.locate 判定。这里只做世界坐标与格坐标的换算，不缓存地形。
static func number(v: Variant) -> bool:
	return (v is float or v is int) and is_finite(v)


static func position(v: Variant) -> Dictionary:
	if not v is Dictionary or not number(v.get("band")) or v.band < 1 or v.band > 6:
		return {}
	if v.band != int(v.band) or not number(v.get("x")) or not number(v.get("y")):
		return {}
	return {"band": int(v.band), "x": float(v.x), "y": float(v.y)}


static func query(args: Dictionary, service: String, request: Dictionary) -> Dictionary:
	var fn = args.get("services", {}).get(service)
	if not fn is Callable or not fn.is_valid():
		return {}
	var result = fn.call(request)
	if not result is Dictionary or result.get("ok") != true or not result.get("value") is Dictionary:
		return {}
	return result.value


static func cell_key(cell: Dictionary) -> String:
	return "%s:%d:%d" % [cell.layout, cell.x, cell.y]


static func contains(layout: Dictionary, pos: Dictionary, cell: Dictionary) -> bool:
	return layout.band == pos.band \
		and floor((pos.x - layout.origin[0]) / layout.cell_size) == cell.x \
		and floor((pos.y - layout.origin[1]) / layout.cell_size) == cell.y


static func _layout(world: Dictionary, cell: Variant) -> Dictionary:
	if not cell is Dictionary or not number(cell.get("x")) or not number(cell.get("y")):
		return {}
	var layout = world.layouts.get(cell.get("layout"))
	if not layout is Dictionary or cell.x != int(cell.x) or cell.y != int(cell.y):
		return {}
	if not number(layout.get("cell_size")) or layout.cell_size <= 0 or not layout.get("rows") is Array:
		return {}
	if cell.y < 0 or cell.y >= layout.rows.size() or cell.x < 0 or cell.x >= layout.rows[int(cell.y)].length():
		return {}
	return layout


static func center(world: Dictionary, cell: Variant) -> Dictionary:
	var layout := _layout(world, cell)
	if layout.is_empty():
		return {}
	return position({
		"band": layout.band,
		"x": layout.origin[0] + (cell.x + 0.5) * layout.cell_size,
		"y": layout.origin[1] + (cell.y + 0.5) * layout.cell_size,
	})


static func locate(world: Dictionary, args: Dictionary, pos: Dictionary) -> Dictionary:
	if pos.is_empty():
		return {}
	var value := query(args, "A1.locate", {"pos": pos})
	var site = value.get("site")
	var cell = value.get("cell")
	if not site is String or world.sites.get(site, {}).get("band") != pos.band:
		return {}
	var layout := _layout(world, cell)
	if layout.is_empty() or not contains(layout, pos, cell):
		return {}
	return {"site": site, "cell": cell}


static func walkable(args: Dictionary, cell: Dictionary) -> bool:
	return query(args, "A2.query", {"cell": cell}).get("walkable") == true


# 对扫掠后的直线按格边切段。只取每段内部的一个点，斜穿格角不会探亮旁格。
# 两块布局的原点、格长可不同，切点统一用线段上的比例表示。
static func between(world: Dictionary, start: Dictionary, end: Dictionary) -> Array:
	var cuts := {0.0: true, 1.0: true}
	for layout in world.layouts.values():
		if layout.band != start.band:
			continue
		var origin: Array = layout.origin
		var size: float = layout.cell_size
		var width: int = layout.rows[0].length()
		var height: int = layout.rows.size()
		if maxf(start.x, end.x) < origin[0] or minf(start.x, end.x) >= origin[0] + width * size:
			continue
		if maxf(start.y, end.y) < origin[1] or minf(start.y, end.y) >= origin[1] + height * size:
			continue
		_cut(cuts, start.x, end.x, origin[0], size, width)
		_cut(cuts, start.y, end.y, origin[1], size, height)
	var times := cuts.keys()
	times.sort()
	var points := []
	for i in range(1, times.size()):
		var t: float = (times[i - 1] + times[i]) * 0.5
		points.append({"band": start.band, "x": lerpf(start.x, end.x, t), "y": lerpf(start.y, end.y, t)})
	return points


static func _cut(cuts: Dictionary, a: float, b: float, origin: float, size: float, count: int) -> void:
	if a == b:
		return
	var first := maxi(0, floori((minf(a, b) - origin) / size) + 1)
	var last := mini(count, ceili((maxf(a, b) - origin) / size) - 1)
	for i in range(first, last + 1):
		cuts[(origin + i * size - a) / (b - a)] = true
