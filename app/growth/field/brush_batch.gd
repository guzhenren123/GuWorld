extends RefCounted

## A run of quads from a single sheet. The caller flushes at a layer,
## actor or decoration boundary, preserving the painter's depth order.
var points := PackedVector2Array()
var colors := PackedColorArray()
var uvs := PackedVector2Array()
var _indices := PackedInt32Array()


func quad(vertices: PackedVector2Array, tint: PackedColorArray, uv: PackedVector2Array) -> void:
	points.append_array(vertices)
	colors.append_array(tint)
	uvs.append_array(uv)


func flush(canvas: CanvasItem, texture: Texture2D) -> void:
	if points.is_empty():
		return
	var count := (points.size() >> 2) * 6
	while _indices.size() < count:
		@warning_ignore("integer_division")
		var i := _indices.size() / 6 * 4
		_indices.append_array([i + 3, i, i + 1, i + 1, i + 2, i + 3])
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), _indices.slice(0, count),
		points, colors, uvs, PackedInt32Array(), PackedFloat32Array(), texture.get_rid() if texture else RID())
	points.clear()
	colors.clear()
	uvs.clear()
