extends RefCounted

# PNG files are also used in the standalone pack. Read the originals directly
# so the internal build and a clean checkout need no editor import step.
const GU_VFX := preload("res://rules/brotato/gu_vfx_atlas.gd")
# Row boundaries follow the artwork, independent of the final export resolution.
const STAT_ART := {
	"stat_max_hp": 0, "stat_hp_regeneration": 1, "stat_lifesteal": 2, "stat_armor": 3,
	"stat_melee_damage": 4, "stat_dodge": 5, "stat_speed": 6, "stat_percent_damage": 7,
	"stat_attack_speed": 8, "stat_range": 9, "stat_crit_chance": 10, "stat_luck": 11,
}
const STAT_ROW := [0.0, 0.329, 0.645, 1.0]

const COVER := "res://art/mod/scenery/cover.png"
const VISTAS := {
	"qingmao": 0, "stone_forest": 1, "huanglong": 2, "white_bone": 3,
	"shang_arena": 4, "sancha": 5, "hu_immortal": 6, "furnace": 7,
	"market": 8, "jade_cutting": 9, "victory": 10, "defeat": 11,
}
const SOUTH := "res://art/mod/scenery/south.png"
const NORTH := "res://art/mod/scenery/north.png"
const CULTIVATION := "res://art/mod/scenery/cultivation.png"
const JOURNEY := "res://art/mod/scenery/journey.png"
const LANDSCAPES := [SOUTH, NORTH, JOURNEY]

const ROOT := "res://art/pixel/"
const ATLAS := ROOT + "atlas.json"
const MATERIAL_ROOT := "res://art/mod/ui/refinement/"
const MATERIAL_CELL := 128.0
const BASIC_MATERIAL_KEYS := ["mortal", "spirit", "rare"]
const DAO_MATERIAL_KEYS := [
	"lightning", "moon", "earth", "shadow",
	"water", "flame", "wood", "bone",
	"dark", "blood", "strength", "metal",
	"qi", "enslavement", "soul", "star",
]
var enabled := true
var smooth_motion := false
var textures := {}
var regions := {}

func _init() -> void:
	_add_atlas(ATLAS)
	_add_atlas(ROOT + "heroes/atlas.json")

func _add_atlas(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var pages: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not pages is Dictionary:
		return
	for sheet in pages:
		for key in pages[sheet]:
			var bounds: Array = pages[sheet][key]
			regions[key] = {"page":sheet,"src":Rect2(bounds[0],bounds[1],bounds[2],bounds[3])}

# Workers only decode private Images. Texture uploads and the cache always
# stay on the main thread. Paths also work in a standalone PCK without imports.
class PngJob:
	var path: String
	var image: Image
	var task := -1

	func _init(id: String) -> void:
		path = id if id.begins_with("res://") else ROOT + id + ".png"

	func decode() -> void:
		if FileAccess.file_exists(path):
			var decoded := Image.new()
			if decoded.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
				if decoded.get_width() >= 32 and decoded.get_height() >= 32:
					if decoded.detect_alpha() != Image.ALPHA_NONE:
						decoded.fix_alpha_edges()
					if not (OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")):
						decoded.generate_mipmaps()
				image = decoded


var _loading := {}


func prepare(id: String) -> void:
	if not enabled or id.is_empty():
		return
	if regions.has(id):
		id = regions[id].page
	if textures.has(id) or _loading.has(id):
		return
	var job := PngJob.new(id)
	job.task = WorkerThreadPool.add_task(job.decode, false, "Prepare " + id.get_file())
	_loading[id] = job


func trim_arena_textures(keep_paths: Array[String]) -> int:
	var removed := 0
	var to_drop: Array[String] = []
	for k in textures:
		var key := str(k)
		if key.begins_with("res://art/mod/arenas/") and key not in keep_paths:
			to_drop.append(key)
	for key in to_drop:
		textures.erase(key)
		removed += 1
	return removed


# The expedition owns one large backdrop at a time. Keep the small shared UI set.
func trim_dungeon_textures(keep_floor: String) -> void:
	for id in textures.keys():
		if str(id).begins_with("res://art/mod/dungeon/") and id != keep_floor:
			if keep_floor.is_empty() or str(id).get_file() not in ["atlas.png", "gate.png", "boss.png"]:
				textures.erase(id)


func advance_loading() -> void:
	# Only upload one completed image per frame. Never wait on a busy task here.
	for id in _loading:
		if WorkerThreadPool.is_task_completed(_loading[id].task):
			_texture(id)
			return


func finish_loading() -> void:
	for job in _loading.values():
		WorkerThreadPool.wait_for_task_completion(job.task)
	_loading.clear()


func _texture(id: String) -> Texture2D:
	if not textures.has(id):
		var job: PngJob = _loading.get(id)
		if job != null:
			# A fast menu skip can request the artwork before its upload slot.
			WorkerThreadPool.wait_for_task_completion(job.task)
			_loading.erase(id)
		else:
			job = PngJob.new(id)
			job.decode()
		if job.image != null:
			textures[id] = ImageTexture.create_from_image(job.image)
		elif ResourceLoader.exists(job.path):
			textures[id] = ResourceLoader.load(job.path) as Texture2D
		else:
			textures[id] = null
	return textures[id]

# Keep UI icons aligned to the pixel grid. Moving art shares the fractional
# world transform so that different layers stay registered while panning.
func _anchor(point: Vector2) -> Vector2:
	return point if smooth_motion else point.round()


func draw_file(ui: CanvasItem, path: String, center: Vector2, extent: Vector2, tint := Color.WHITE, angle := 0.0, mirror := false) -> bool:
	if not enabled or path.is_empty():
		return false
	var tex := _texture(path)
	if not tex:
		return false
	var tsize := tex.get_size()
	if tsize.x <= 0 or tsize.y <= 0:
		return false
	var size := (tsize * minf(extent.x / tsize.x, extent.y / tsize.y)).round()
	var sx := -1.0 if mirror else 1.0
	if angle != 0.0 or mirror:
		ui.draw_set_transform(_anchor(center), angle, Vector2(sx, 1.0))
		ui.draw_texture_rect(tex, Rect2(_anchor(-size * 0.5), size), false, tint)
		ui.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	else:
		ui.draw_texture_rect(tex, Rect2(_anchor(center - size * 0.5), size), false, tint)
	return true

func draw_region(ui: CanvasItem, path: String, src: Rect2, center: Vector2, extent: Vector2, tint := Color.WHITE, angle := 0.0, mirror := false) -> bool:
	if not enabled or path.is_empty() or not src.has_area():
		return false
	var tex := _texture(path)
	if not tex:
		return false
	var size := (src.size * minf(extent.x / src.size.x, extent.y / src.size.y)).round()
	var sx := -1.0 if mirror else 1.0
	if angle != 0.0 or mirror:
		ui.draw_set_transform(_anchor(center), angle, Vector2(sx, 1.0))
		ui.draw_texture_rect_region(tex, Rect2(_anchor(-size * 0.5), size), src, tint)
		ui.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	else:
		ui.draw_texture_rect_region(tex, Rect2(_anchor(center - size * 0.5), size), src, tint)
	return true

func draw_material(ui: CanvasItem, key: String, center: Vector2, size: float) -> bool:
	var extent := Vector2.ONE * size
	var index := BASIC_MATERIAL_KEYS.find(key)
	if index >= 0:
		var source := Rect2(float(index) * MATERIAL_CELL, 0.0, MATERIAL_CELL, MATERIAL_CELL)
		return draw_region(ui, MATERIAL_ROOT + "materials_basic.png", source, center, extent)
	index = DAO_MATERIAL_KEYS.find(key)
	if index >= 0:
		var source := Rect2(
			float(index % 4) * MATERIAL_CELL, floorf(float(index) / 4.0) * MATERIAL_CELL,
			MATERIAL_CELL, MATERIAL_CELL)
		return draw_region(ui, MATERIAL_ROOT + "materials_dao.png", source, center, extent)
	return draw_file(ui, MATERIAL_ROOT + "icon_dao_material.png", center, extent)


# Reuse each path's in-combat silhouette. Some paths only have an impact frame.
func path_icon(ui: CanvasItem, path: String, center: Vector2, extent: float) -> bool:
	var key: String = GU_VFX.resolve_path_proj(path)
	if path == "sword":
		key = "sheet:sword_glint"
	elif path == "bone" or key.ends_with("/vfx_dao_resonance_burst.png"):
		key = GU_VFX.resolve_path_hit(path)
	return draw_vfx(ui, key, GU_VFX.SHEET_FRAMES, center, Vector2.ONE * extent)


func draw_vfx(ui: CanvasItem, spec_id: String, atlas_map: Dictionary, center: Vector2, extent: Vector2, tint := Color.WHITE, angle := 0.0, mirror := false) -> bool:
	if spec_id.is_empty():
		return false
	if spec_id.begins_with("sheet:") and atlas_map.has(spec_id):
		var entry: Dictionary = atlas_map[spec_id]
		return draw_region(ui, str(entry["path"]), entry["src"], center, extent, tint, angle, mirror)
	return draw_file(ui, spec_id, center, extent, tint, angle, mirror)

func draw_beam(ui: CanvasItem, spec_id: String, atlas_map: Dictionary, a: Vector2, b: Vector2, thickness: float, tint := Color.WHITE) -> bool:
	if not enabled or spec_id.is_empty():
		return false
	var diff := b - a
	var length := diff.length()
	if length < 4.0:
		return false
	var mid := (a + b) * 0.5
	var ang := diff.angle()
	var tex_path := spec_id
	var src := Rect2()
	if spec_id.begins_with("sheet:") and atlas_map.has(spec_id):
		var entry: Dictionary = atlas_map[spec_id]
		tex_path = str(entry["path"])
		src = entry["src"]
	var tex := _texture(tex_path)
	if not tex:
		return false
	if not src.has_area():
		src = Rect2(Vector2.ZERO, tex.get_size())
	var dest := Rect2(Vector2(-length * 0.5, -thickness * 0.5), Vector2(length, thickness))
	ui.draw_set_transform(_anchor(mid), ang, Vector2.ONE)
	ui.draw_texture_rect_region(tex, dest, src, tint)
	ui.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	return true

func has(key: String) -> bool:
	return enabled and regions.has(key) and _texture(regions[key].page) != null

func sprite(ui: CanvasItem, key: String, foot: Vector2, extent: Vector2, mirror := false,
		tint := Color.WHITE, angle := 0.0, scale := Vector2.ONE, offset := Vector2.ZERO, ref_height := 0.0,
		foot_ratio := 0.90) -> bool:
	if not has(key):
		return false
	var spec: Dictionary = regions[key]
	var src: Rect2 = spec.src
	var ratio: float = (extent.y / ref_height) if ref_height > 0.0 else minf(extent.x / src.size.x, extent.y / src.size.y)
	var size := (src.size * ratio).round()
	var sx := (-1.0 if mirror else 1.0) * scale.x
	var sy := scale.y
	var pivot := _anchor(foot + offset)
	ui.draw_set_transform(pivot, angle, Vector2(sx, sy))
	var dest := Rect2(Vector2(-size.x * 0.5, -size.y * foot_ratio), size)
	ui.draw_texture_rect_region(_texture(spec.page), dest, src, tint)
	ui.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	return true

func icon(ui: CanvasItem, key: String, center: Vector2, extent: Vector2, mirror := false, tint := Color.WHITE) -> bool:
	if not has(key):
		return false
	var spec: Dictionary = regions[key]
	var src: Rect2 = spec.src
	var size := (src.size * minf(extent.x/src.size.x,extent.y/src.size.y)).round()
	var dest := Rect2((center - size * 0.5).round(),size)
	if mirror:
		ui.draw_set_transform(center.round(),0,Vector2(-1,1))
		dest.position = (size * -0.5).round()
	ui.draw_texture_rect_region(_texture(spec.page),dest,src,tint)
	if mirror:
		ui.draw_set_transform(Vector2.ZERO,0,Vector2.ONE)
	return true

func stat_icon(ui: CanvasItem, stat: String, square: Rect2) -> bool:
	if not enabled or not STAT_ART.has(stat):
		return false
	var tex := _texture(CULTIVATION)
	if tex == null:
		return false
	var i: int = STAT_ART[stat]
	var row := i >> 2
	var src := Rect2(Vector2(0.25 * (i % 4), STAT_ROW[row]) * tex.get_size(),
		Vector2(0.25, STAT_ROW[row + 1] - STAT_ROW[row]) * tex.get_size())
	ui.draw_texture_rect_region(tex, square, src.grow(-2.0))
	return true


func landscape(ui: CanvasItem, id: String, frame: Rect2, tint := Color.WHITE) -> bool:
	if not enabled or not VISTAS.has(id) or not frame.has_area():
		return false
	var index: int = VISTAS[id]
	var tex := _texture(LANDSCAPES[index >> 2])
	if tex == null:
		return false
	var cell := tex.get_size() * 0.5
	var bounds := Rect2(Vector2(index % 2, (index % 4) >> 1) * cell, cell).grow(-8)
	var size := frame.size * minf(bounds.size.x / frame.size.x, bounds.size.y / frame.size.y)
	var focal := 0.32 if id == "qingmao" else 0.50
	var start := bounds.position + (bounds.size - size) * Vector2(0.5, focal)
	ui.draw_texture_rect_region(tex, frame, Rect2(start, size), tint)
	return true


func scene(ui: CanvasItem, id: String, frame: Rect2, tint := Color.WHITE, focus := Vector2(0.5,0.5)) -> bool:
	if not enabled:
		return false
	var tex: Texture2D
	var src: Rect2
	if regions.has(id):
		tex = _texture(regions[id].page)
		src = regions[id].src
	else:
		tex = _texture(id)
		if tex:
			src = Rect2(Vector2.ZERO,tex.get_size())
	if not tex:
		return false
	var sample := frame.size * minf(src.size.x/frame.size.x,src.size.y/frame.size.y)
	src.position += (src.size-sample)*focus
	src.size = sample
	ui.draw_texture_rect_region(tex,frame,src,tint)
	return true

func fade(ui: CanvasItem, rect: Rect2, start: Color, end: Color, horizontal := false) -> void:
	var tl := rect.position
	var br := rect.end
	var verts := PackedVector2Array([tl, Vector2(br.x,tl.y),br,Vector2(tl.x,br.y)])
	var colors := PackedColorArray([start,end,end,start] if horizontal else [start,start,end,end])
	ui.draw_polygon(verts,colors)

func filigree(ui: CanvasItem, rect: Rect2, ink: Color, length := 20.0) -> void:
	# Right-angle fretwork in whole pixels around each corner.
	for axis in [Vector2(1,1), Vector2(-1,1), Vector2(1,-1), Vector2(-1,-1)]:
		var p: Vector2 = (rect.get_center() - rect.size * axis * 0.5).round()
		ui.draw_set_transform(p,0,axis)
		ui.draw_rect(Rect2(0,0,length,2),ink)
		ui.draw_rect(Rect2(0,2,2,length-2),ink)
		ui.draw_rect(Rect2(6,6,6,6),ink)
		ui.draw_rect(Rect2(12,6,4,2),ink)
		ui.draw_rect(Rect2(6,12,2,4),ink)
	ui.draw_set_transform(Vector2.ZERO,0)

func diamond(ui: CanvasItem, p: Vector2, r: float, ink: Color, solid := false) -> void:
	var count := maxi(1,roundi(r*0.5))
	p = p.round()
	for i in range(-count+1,count):
		var k := count - absi(i)
		if solid or k < 3:
			ui.draw_rect(Rect2(p.x-2*k+1,p.y+2*i-1,k*4-2,2),ink)
		else:
			ui.draw_rect(Rect2(p.x-2*k+1,p.y+2*i-1,3,2),ink)
			ui.draw_rect(Rect2(p.x+2*k-4,p.y+2*i-1,3,2),ink)
