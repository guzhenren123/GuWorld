extends RefCounted

# Offline strip importer. Frame art comes exclusively from the three original drawings.
const STRIPS := "res://art/source/enemy_strips/"
const CATALOG := "res://art/source/enemy_catalog.json"
const ARENAS := "res://content/mod/arenas.json"
const ROOT := "res://art/mod/"
const SIZES := {"normal": 176, "elite": 216, "boss": 272}
const GAITS := ["runner", "upright", "crawler", "wing", "hover"]
const MARGIN := 4
const FRAMES := 3
const STYLE := "ink-wolf-v1"

var errors := PackedStringArray()


func reject(id: String, reason: String) -> void:
	errors.append(id + "  " + reason)


func load_catalog() -> Dictionary:
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
	var maps: Variant = JSON.parse_string(FileAccess.get_file_as_string(ARENAS))
	if not source is Dictionary or not maps is Array or source.is_empty() or maps.is_empty():
		reject(CATALOG, "Cannot read enemy catalog or arenas")
		return {}
	var refs := {}
	for arena in maps:
		for enemy in arena["enemies"]:
			refs[str(enemy["icon"])] = true
		refs[str(arena["boss_icon"])] = true
	for path: String in refs:
		if path.get_base_dir() != ROOT + "enemies" or path.get_extension() != "png" or not source.has(path.get_file().get_basename()):
			reject(path, "Referenced enemy has no ink strip specification")
	for id: String in source:
		var spec: Dictionary = source[id]
		if not id.is_valid_ascii_identifier() or id != id.to_lower() or not GAITS.has(spec.get("gait")) or not SIZES.has(spec.get("rank")):
			reject(id, "Invalid id, gait or rank")
		if str(spec.get("cue", "")).strip_edges().is_empty() or str(spec.get("name", "")).strip_edges().is_empty():
			reject(id, "Missing display name or silhouette cue")
		if spec.has("attack_frame"):
			var strike := float(spec["attack_frame"])
			if strike != 1.0 and strike != 2.0:
				reject(id, "Attack pose must be frame 1 or 2. Frame 0 is the ready pose.")
		if not refs.has(ROOT + "enemies/" + id + ".png") and not spec.get("reserve", false):
			reject(id, "Not in an arena. Mark unused art as reserve")
		if not FileAccess.file_exists(STRIPS + id + ".png"):
			reject(id, "Three-frame RGBA strip missing")
	for folder: String in [STRIPS, ROOT + "enemies/"]:
		for file in DirAccess.get_files_at(folder):
			if file.get_extension().to_lower() == "png" and not source.has(file.get_basename()):
				reject(file, "Missing catalog entry for " + folder)
	return source


# Three poses share one physical scale. The crop does not scale each pose on its
# own. Doing that would make the chest shrink on every extended stride.
func import_strip(id: String, spec: Dictionary) -> Dictionary:
	var image := Image.new()
	var path := STRIPS + id + ".png"
	if image.load(path) != OK or image.is_empty() or image.detect_alpha() == Image.ALPHA_NONE:
		reject(id, "A transparent PNG is required")
		return {}
	image.convert(Image.FORMAT_RGBA8)
	# Ignore subvisible matte dust in the packing copy only. Retain antialiased ink.
	var raw := image.get_data()
	for i in range(3, raw.size(), 4):
		if raw[i] < 16:
			raw.encode_u32(i - 3, 0)
	image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, raw)
	var cuts: Array = spec.get("cuts", [roundi(image.get_width() / 3.0), roundi(image.get_width() * 2.0 / 3.0)])
	var offsets: Array = spec.get("offset", [[0, 0], [0, 0], [0, 0]])
	if cuts.size() != 2 or offsets.size() != FRAMES or int(cuts[0]) <= 0 or int(cuts[0]) >= int(cuts[1]) or int(cuts[1]) >= image.get_width():
		reject(id, "Expected two ordered column cuts and three anchor offsets")
		return {}
	var edges := PackedInt32Array([0, int(cuts[0]), int(cuts[1]), image.get_width()])
	var crops: Array[Rect2i] = []
	var anchors: Array[Vector2i] = []
	var span := Rect2i()
	var floating := str(spec.gait) in ["wing", "hover"]
	var side := int(SIZES[spec.rank])
	for i in FRAMES:
		var cell := Rect2i(edges[i], 0, edges[i + 1] - edges[i], image.get_height())
		var used := image.get_region(cell).get_used_rect()
		if not used.has_area() or not cell.grow(-3).encloses(Rect2i(used.position + cell.position, used.size)):
			reject(id, "Cell %d is empty or clipped. Check strip margins / cuts" % i)
			return {}
		if maxi(used.size.x, used.size.y) < side or mini(used.size.x, used.size.y) < side / 3.0:
			reject(id, "Source drawing too small in cell %d" % i)
			return {}
		used.position += cell.position
		var origin := Vector2i(used.get_center().x, int(image.get_height() * 0.5) if floating else used.end.y)
		origin += Vector2i(int(offsets[i][0]), int(offsets[i][1]))
		var local := Rect2i(used.position - origin, used.size)
		span = local if i == 0 else span.merge(local)
		crops.append(used)
		anchors.append(origin)

	var half := maxi(-span.position.x, span.end.x)
	var extent := Vector2i(half * 2, span.size.y)
	var pivot := Vector2i(half, -span.position.y)
	var ratio := float(side - 2 * MARGIN) / maxi(extent.x, extent.y)
	var size := Vector2i(roundi(extent.x * ratio), roundi(extent.y * ratio))
	var foot := MARGIN + size.y - roundi(span.end.y * ratio) if not floating else MARGIN + size.y
	var poses: Array[Image] = []
	for i in FRAMES:
		var crop := crops[i]
		var aligned := Image.create_empty(extent.x, extent.y, false, Image.FORMAT_RGBA8)
		aligned.blit_rect(image, crop, pivot + crop.position - anchors[i])
		aligned.fix_alpha_edges()
		aligned.resize(size.x, size.y, Image.INTERPOLATE_TRILINEAR)
		var frame := Image.create_empty(size.x + MARGIN * 2, size.y + MARGIN * 2, false, Image.FORMAT_RGBA8)
		frame.blit_rect(aligned, Rect2i(Vector2i.ZERO, size), Vector2i(MARGIN, MARGIN))
		var mask := frame.get_used_rect()
		if not mask.has_area() or not Rect2i(Vector2i.ZERO, frame.get_size()).grow(-MARGIN).encloses(mask):
			reject(id, "Invalid bounds after packing frame %d" % i)
			return {}
		poses.append(frame)
	for i in FRAMES:
		if poses[i].get_data() == poses[(i + 1) % FRAMES].get_data():
			reject(id, "Reused pose in strip")
			return {}
	return {"poses": poses, "foot": foot, "gait": spec.gait, "rank": spec.rank}
