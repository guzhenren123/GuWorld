extends SceneTree

# Run from the project root with Godot --headless --path . --script
# res://tools/build_enemy_atlas.gd [-- --check]. No editor import is required.
const Frames = preload("res://tools/enemy_frames.gd")
const ATLAS := Frames.ROOT + "enemy_battle_atlas"
const WIDTH := 2048
const GUTTER := 4
const MAX_HEIGHT := 4096

var loader := Frames.new()
var verify := false


func _initialize() -> void:
	verify = OS.get_cmdline_user_args().has("--check")
	var catalog := loader.load_catalog()
	if loader.errors.is_empty():
		_compile(catalog)
	for issue in loader.errors:
		printerr(issue)
	quit(0 if loader.errors.is_empty() else 1)


func _compile(catalog: Dictionary) -> void:
	var sprites := {}
	var tiles: Array[Dictionary] = []
	var icons := {}
	var names := catalog.keys()
	names.sort()
	for id: String in names:
		var item := loader.import_strip(id, catalog[id])
		if item.is_empty():
			continue
		icons[id] = item.poses[0]
		sprites[id] = {
			"gait": item.gait, "foot": item.foot, "frames": [[], [], []],
			"source": FileAccess.get_sha256(Frames.STRIPS + id + ".png"),
		}
		if catalog[id].has("attack_frame"):
			sprites[id]["attack_frame"] = int(catalog[id]["attack_frame"])
		for i in Frames.FRAMES:
			tiles.append({"name": id, "index": i, "image": item.poses[i]})
	var shadow := Image.new()
	if shadow.load("res://art/source/enemy_shadow.png") != OK or shadow.get_size() != Vector2i(64, 32):
		loader.reject("shadow", "Original contact shadow missing")
	# Do not touch the live atlas or fallback icons if any input failed.
	if not loader.errors.is_empty():
		return
	tiles.append({"name": "", "index": 0, "image": shadow})
	tiles.sort_custom(_larger_first)
	var meta := {"style": Frames.STYLE, "sprites": sprites}
	var x := 0
	var y := 0
	var row_height := 0
	for tile in tiles:
		var image: Image = tile.image
		var cell := image.get_size() + Vector2i.ONE * (GUTTER * 2)
		if x + cell.x > WIDTH:
			x = 0
			y += row_height
			row_height = 0
		tile.position = Vector2i(x + GUTTER, y + GUTTER)
		var rect := [tile.position.x, tile.position.y, image.get_width(), image.get_height()]
		if tile.name == "":
			meta.shadow = rect
		else:
			sprites[tile.name].frames[tile.index] = rect
		row_height = maxi(row_height, cell.y)
		x += cell.x
	var height := ceili((y + row_height) / 16.0) * 16
	if height > MAX_HEIGHT:
		loader.reject(ATLAS, "Exceeded one atlas page. Split into pages before adding more enemies.")
		return
	meta.size = [WIDTH, height]
	var sheet := Image.create_empty(WIDTH, height, false, Image.FORMAT_RGBA8)
	for tile in tiles:
		sheet.blit_rect(tile.image, Rect2i(Vector2i.ZERO, tile.image.get_size()), tile.position)
	var text := JSON.stringify(meta, "", true) + "\n"
	if not verify and DirAccess.make_dir_recursive_absolute(Frames.ROOT + "enemies") != OK:
		loader.reject(ATLAS, "Cannot create enemy icon directory")
		return
	for id: String in names:
		_emit_png(Frames.ROOT + "enemies/" + id + ".png", icons[id])
	if loader.errors.is_empty():
		_emit_png(ATLAS + ".png", sheet)
	if loader.errors.is_empty():
		if verify:
			if not FileAccess.file_exists(ATLAS + ".json") or FileAccess.get_file_as_string(ATLAS + ".json").replace("\r\n", "\n") != text:
				loader.reject(ATLAS, "Stale atlas manifest")
		else:
			var output := FileAccess.open(ATLAS + ".json", FileAccess.WRITE)
			if output == null:
				loader.reject(ATLAS, "Cannot write manifest")
				return
			output.store_string(text)
			output.close()
	if loader.errors.is_empty():
		print("Verified" if verify else "Built", " ", Frames.STYLE, "  ", names.size(), " enemies, ", tiles.size() - 1, " hand-keyed poses, ", WIDTH, "x", height, "  RGBA %.1f MiB" % (WIDTH * height / 262144.0))


func _emit_png(path: String, image: Image) -> void:
	if verify:
		var current := Image.new()
		if current.load(path) != OK or current.get_size() != image.get_size() or current.get_data() != image.get_data():
			loader.reject(path, "Packed pixels differ from the strip. Run the atlas builder.")
	elif image.save_png(path) != OK:
		loader.reject(path, "Cannot write PNG")


static func _larger_first(a: Dictionary, b: Dictionary) -> bool:
	var ah: int = a.image.get_height()
	var bh: int = b.image.get_height()
	if ah != bh:
		return ah > bh
	if a.name != b.name:
		return a.name < b.name
	return a.index < b.index
