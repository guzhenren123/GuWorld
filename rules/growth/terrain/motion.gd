extends RefCounted

const Grid = preload("res://rules/growth/terrain/grid.gd")


## Keep padding representable at large world offsets in a float32 Vector2.
## It only widens the candidate search area; _entry uses the unmodified radius.
static func _margin(p: Vector2) -> float:
	return maxf(0.001, maxf(absf(p.x), absf(p.y)) * 0.0000002)


## First contact of a moving disk with a closed obstacle, in segment time [0,1].
## Intersect the expanded slabs, then refine a corner hit against its quarter circle.
## Sliding tangent to a wall is legal. A point ray cannot cut a diagonal crack.
static func _entry(a: Vector2, b: Vector2, radius: float, box: Rect2) -> float:
	var near := 0.0
	var far := 1.0
	for axis in 2:
		var p := a[axis]
		var v := b[axis] - p
		var lo := box.position[axis] - radius
		var hi := box.end[axis] + radius
		if v == 0.0:
			if p < lo or p >= hi or (radius > 0.0 and p == lo):
				return INF
			continue
		var t0 := (lo - p) / v
		var t1 := (hi - p) / v
		near = maxf(near, minf(t0, t1))
		far = minf(far, maxf(t0, t1))
		if near > far:
			return INF
	if radius == 0.0:
		if (far == 0.0 and not box.has_point(a)) or (near == 1.0 and not box.has_point(b)):
			return INF
		return near
	if far <= near:
		return INF
	var dx := b.x - a.x
	var dy := b.y - a.y
	var x := a.x + near * dx
	var y := a.y + near * dy
	var cx := clampf(x, box.position.x, box.end.x)
	var cy := clampf(y, box.position.y, box.end.y)
	if cx == x or cy == y:
		return near
	var ox := a.x - cx
	var oy := a.y - cy
	var c := ox * ox + oy * oy - radius * radius
	if c < 0.0:
		return 0.0
	var approach := -(ox * dx + oy * dy)
	var speed_sq := dx * dx + dy * dy
	var discriminant := approach * approach - speed_sq * c
	if approach <= 0.0 or discriminant <= 0.0:
		return INF
	var t := c / (approach + sqrt(discriminant))
	return t if t < far else INF


## Subtract loaded layout rectangles from the swept area. Uncovered space is solid,
## including gaps between two valid endpoints and corners beyond a narrow seam.
static func _subtract(areas: Array, bounds: Rect2) -> Array:
	var out := []
	for area: Rect2 in areas:
		if bounds.encloses(area):
			continue
		var cut := area.intersection(bounds)
		if not cut.has_area():
			out.append(area)
			continue
		if cut.position.x > area.position.x:
			out.append(Rect2(area.position.x, area.position.y, cut.position.x - area.position.x, area.size.y))
		if cut.end.x < area.end.x:
			out.append(Rect2(cut.end.x, area.position.y, area.end.x - cut.end.x, area.size.y))
		if cut.position.y > area.position.y:
			out.append(Rect2(cut.position.x, area.position.y, cut.size.x, cut.position.y - area.position.y))
		if cut.end.y < area.end.y:
			out.append(Rect2(cut.position.x, cut.end.y, cut.size.x, area.end.y - cut.end.y))
	return out


static func cast(grid: Grid, band: int, a: Vector2, b: Vector2, radius: float, sight := false) -> Dictionary:
	var best := INF
	var hit := {}
	var padding := radius + maxf(_margin(a), _margin(b))
	var area := Rect2(a, Vector2.ZERO).expand(b).grow(padding)
	var outside := [area]
	for l: Grid.Layout in grid.layouts.values():
		if l.band != band or not area.intersects(l.bounds):
			continue
		outside = _subtract(outside, l.bounds)
		var clip := area.intersection(l.bounds)
		var first := l.index(clip.position).max(Vector2i.ZERO)
		var last := l.index(clip.end).min(l.size - Vector2i.ONE)
		for y in range(first.y, last.y + 1):
			var left := first.x
			var right := last.x
			# Restrict a long oblique shot to the columns reached in this row.
			if a.y != b.y and a.x != b.x and right > left:
				var top := l.bounds.position.y + y * l.cell_size
				var u := clampf((top - padding - a.y) / (b.y - a.y), 0.0, 1.0)
				var v := clampf((top + l.cell_size + padding - a.y) / (b.y - a.y), 0.0, 1.0)
				var x0 := lerpf(a.x, b.x, u) - l.bounds.position.x
				var x1 := lerpf(a.x, b.x, v) - l.bounds.position.x
				left = maxi(left, floori((minf(x0, x1) - padding) / l.cell_size))
				right = mini(right, floori((maxf(x0, x1) + padding) / l.cell_size))
			for x in range(left, right + 1):
				var t := _entry(a, b, radius, l.rect(x, y))
				if t >= best:
					continue
				var cell := l.cell(x, y)
				var reason := "wall"
				if sight:
					if not grid.opaque(cell):
						continue
				else:
					var surface := grid.surface(cell)
					if surface.walkable:
						continue
					if not surface.opaque:
						reason = "deep_water"
				best = t
				hit = {"t": t, "cell": cell, "reason": reason}
	for gap: Rect2 in outside:
		var t := _entry(a, b, radius, gap)
		if t < best:
			best = t
			hit = {"t": t, "cell": {}, "reason": "boundary"}
	return hit


static func sweep(grid: Grid, band: int, a: Vector2, b: Vector2, radius: float) -> Dictionary:
	var contact := cast(grid, band, a, b, radius)
	var stop := b
	if not contact.is_empty():
		# Keep even a zero-radius projectile on the legal side of a half-open cell.
		var length := a.distance_to(b)
		var margin := maxf(_margin(a), _margin(a.lerp(b, contact.t)))
		var retreat := maxf(contact.t * 0.0000002, margin / maxf(length, margin))
		# A glancing hit can round back into the wall in float32. Verify the
		# actual disk position, including adjacent faces, before returning it.
		stop = a
		while retreat < contact.t:
			var candidate := a.lerp(b, contact.t - retreat)
			if cast(grid, band, candidate, candidate, radius).is_empty():
				stop = candidate
				break
			retreat *= 2.0
	return {"pos": {"band": band, "x": stop.x, "y": stop.y}, "hit": not contact.is_empty(),
		"cell": contact.get("cell", {}), "reason": contact.get("reason", "")}


## Shortest four-neighbor route including both endpoint cells. A legal step between
## aligned centers sweeps only those two cells when the diameter fits the cell.
static func path(grid: Grid, band: int, a: Vector2, b: Vector2, radius: float) -> Array:
	var start := grid.at(band, a)
	var goal := grid.at(band, b)
	if not grid.surface(start).walkable or not grid.surface(goal).walkable:
		return []
	if start == goal:
		return [start] if cast(grid, band, a, b, radius).is_empty() else []
	var queue := [start]
	var parents := {Grid.key(start): {}}
	var head := 0
	while head < queue.size():
		var c: Dictionary = queue[head]
		head += 1
		var center := grid.rect(c).get_center()
		var size: float = grid.layouts[c.layout].cell_size
		for next: Dictionary in grid.neighbors(c):
			var k := Grid.key(next)
			if parents.has(k) or not grid.surface(next, k).walkable:
				continue
			if c == start or next == goal or c.layout != next.layout or radius * 2.0 > size:
				var p := a if c == start else center
				var q := b if next == goal else grid.rect(next).get_center()
				if not cast(grid, band, p, q, radius).is_empty():
					continue
			parents[k] = c
			if next == goal:
				var route := [goal]
				while not c.is_empty():
					route.append(c)
					c = parents[Grid.key(c)]
				route.reverse()
				return route
			queue.append(next)
	return []
