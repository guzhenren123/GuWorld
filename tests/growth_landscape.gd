extends "res://tests/growth_a6.gd"

## Targeted art checks. Keep the original A6 projection and input suite intact.
const Water = preload("res://app/growth/field/water.gd")
const Landscape = preload("res://app/growth/field/landscape.gd")


func _run() -> void:
	_shores()
	_sheets()
	if "--capture" in OS.get_cmdline_user_args():
		output = "user://growth-landscape-%d" % OS.get_process_id()
		check(DirAccess.make_dir_recursive_absolute(output) == OK, "create preview directory")
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		canvas = Node2D.new()
		canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		root.add_child(canvas)
		canvas.draw.connect(func(): field.draw(canvas, model))
		for size: Vector2i in WINDOWS:
			root.size = size
			await process_frame
			await process_frame
			await _landscapes(size)
		print("Landscape previews: ", ProjectSettings.globalize_path(output))
		canvas.queue_free()
		await process_frame
	print("GROWTH_LANDSCAPE checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _sheets() -> void:
	for pair in [[Landscape.CRAGS, Vector2i(1536, 896)], [Landscape.SPRIGS, Vector2i(1536, 1120)],
			[Landscape.LANDINGS, Vector2i(1152, 384)],
			[Landscape.WASH, Vector2i(256, 256)], [Water.BANKS, Vector2i(608, 1216)],
			[Water.CURRENT, Vector2i(1024, 1024)], ["res://art/mod/growth/survey.png", Vector2i(672, 384)],
			["res://art/mod/growth/vistas.png", Vector2i(1152, 240)]]:
		var img := Image.new()
		check(img.load_png_from_buffer(FileAccess.get_file_as_bytes(pair[0])) == OK
			and img.get_size() == pair[1], "usable sheet " + pair[0])
		if pair[0] == Water.CURRENT:
			var period := img.get_region(Rect2i(0, 0, 512, 512)).get_data()
			for offset in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
				check(img.get_region(Rect2i(offset * 512, Vector2i(512, 512))).get_data() == period,
					"current wraps in both directions")


func _shores() -> void:
	var center := Vector2(-48, 16)
	var size := 32.0
	var wet := {center:true}
	check(Water.shore_mask(wet, center, size) == 15, "four edges on isolated pool")
	var neighbors := [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT,
		Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for delta in neighbors:
		wet[center + delta * size] = true
	check(Water.shore_mask(wet, center, size) == 0, "open water has no seams")
	for i in 8:
		var neighbor: Vector2 = center + neighbors[i] * size
		wet.erase(neighbor)
		check(Water.shore_mask(wet, center, size) == (1 << i), "exposed edge/corner %d" % i)
		wet[neighbor] = true
	wet.erase(center + Vector2.DOWN * size)
	wet.erase(center + Vector2.LEFT * size)
	wet.erase(center + Vector2(-1, 1) * size)
	check(Water.shore_mask(wet, center, size) == 12, "no inner corner over outer bend")


func _landscapes(size: Vector2i) -> void:
	var river := _frame(size, 44, 8)
	var shot := await _render(river, "gate")
	var p := Vector2i(field.world_to_screen(_at(40, 8)))
	var patch := Rect2i(p - Vector2i(20, 14), Vector2i(40, 28))
	var water := shot.get_region(patch).get_data()
	river.time += 0.5
	check((await _render(river, "")).get_region(patch).get_data() != water, "current moves away from gate")
	river.time -= 0.5
	check((await _render(river, "")).get_data() == shot.get_data(), "reversible water clock")
	for y in range(7, 9):
		for x in range(39, 44):
			river.water_view.cells["ferry4:%d:%d" % [x, y]] = {"wet":true, "depth":0.8,
				"frozen":x < 42, "charged":x >= 42}
	var freeze := await _render(river, "frost")
	var ice := freeze.get_region(patch).get_data()
	check(water != ice, "ice replaces current")
	river.time += 0.5
	var flicker := await _render(river, "")
	check(flicker.get_region(patch).get_data() == ice, "no moving water within the ice")
	patch.position = Vector2i(field.world_to_screen(_at(42, 8))) - Vector2i(20, 14)
	check(freeze.get_region(patch).get_data() != flicker.get_region(patch).get_data(), "charge flickers")
	var wall := _frame(size, 30, 3)
	for x in range(27, 34):
		wall.terrain_view.edits["ferry4:%d:3" % x] = "."
	var occupied := await _render(wall, "narrow")
	var player: Rect2i = Rect2i(size / 2 - Vector2i(18, 42), Vector2i(36, 42))
	var original := occupied.get_region(player).get_data()
	model.objects = model.objects.filter(func(obj): return obj.type != "actor")
	canvas.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var bare := root.get_texture().get_image().get_region(player).get_data()
	var pixels := 0
	for i in range(0, bare.size(), 4):
		if absi(original[i] - bare[i]) > 8 or absi(original[i + 1] - bare[i + 1]) > 8:
			pixels += 1
	check(pixels >= 250, "player remains visible in a one-cell passage: %d changed pixels" % pixels)
	if "--measure" in OS.get_cmdline_user_args():
		await _measure(river)


func _measure(frame: Dictionary) -> void:
	var timings := []
	for i in 35:
		frame.time += 1.0 / 60.0
		var start := Time.get_ticks_usec()
		model = field.present(frame)
		canvas.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		if i >= 5:
			timings.append(Time.get_ticks_usec() - start)
	timings.sort()
	print("field %s, n=30, present through frame post draw median=%dus p95=%dus" %
		[root.size, timings[14], timings[28]])
