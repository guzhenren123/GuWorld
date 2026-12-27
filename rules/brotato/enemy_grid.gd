extends RefCounted

const CELL := 76.0
const COLUMNS := 20
const ROWS := 13
var _buckets: Array[Array] = []
var _occupied: Array[int] = []


func _init() -> void:
	for i in range(COLUMNS * ROWS):
		_buckets.append([])


func rebuild(enemies: Array) -> void:
	for index in _occupied:
		_buckets[index].clear()
	_occupied.clear()
	for enemy in enemies:
		var cell := _cell(enemy["pos"])
		var index := cell.y * COLUMNS + cell.x
		var bucket := _buckets[index]
		if bucket.is_empty():
			_occupied.append(index)
		bucket.append(enemy)


func nearby(bounds: Rect2, result: Array) -> void:
	result.clear()
	var first := _cell(bounds.position)
	var last := _cell(bounds.end)
	for y in range(first.y, last.y + 1):
		var row := y * COLUMNS
		for x in range(first.x, last.x + 1):
			var bucket := _buckets[row + x]
			if not bucket.is_empty():
				result.append_array(bucket)


func _cell(pos: Vector2) -> Vector2i:
	return Vector2i(clampi(floori(pos.x / CELL), 0, COLUMNS - 1),
		clampi(floori(pos.y / CELL), 0, ROWS - 1))
