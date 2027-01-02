extends RefCounted

const WEAVE = preload("res://rules/brotato/killer_weave.gd")
const SHEET := "res://art/mod/vfx/killer_finale_%d.png"
const SIZE := 1254
const MOTION := "res://art/mod/vfx/killer_motion_%d.png"
const ROWS := ["flame","sword","ice","bone","lightning","blood","poison","soul","wind","water","time","space"]
const CUTS := [
	[[0,271,540,836,1123,1402], [0,280,549,798,1122]],
	[[0,265,516,810,1130,1402], [0,284,550,827,1122]],
	[[0,255,533,831,1134,1402], [0,289,548,820,1122]],
]


static func motion_cell(index: int, col: int) -> Dictionary:
	var page := index >> 2
	var row := index % 4
	var xs: Array = CUTS[page][0]
	var ys: Array = CUTS[page][1]
	var rect := Rect2(xs[col], ys[row], xs[col+1]-xs[col], ys[row+1]-ys[row])
	return {"sheet": MOTION % page, "rect": rect.grow(-2), "pivot": Vector2(0.5,0.5), "base_angle": 0.0}
# The model painted these in reading order. Each slot belongs to exactly one move.
const PAGES := [
	["flame", "sword", "ice", "bone"],
	["formation", "time", "space", "luck", "human", "enslavement", "refinement", "wisdom", "transformation"],
	["soul", "strength", "rule", "wind", "light", "dark", "sound", "star", "cloud"],
	["dream", "blade", "phantom", "theft", "water", "lightning", "moon", "earth", "wood"],
	["blood", "poison", "metal", "qi", "heaven", "food", "shadow", "information", "炎霜"],
	["炎风", "炎蚀", "炎潮", "炎力", "霜潮", "霜锋", "霜壁", "雷潮", "雷锋"],
	["雷风", "雷音", "锋风", "锋力", "锋影", "锋壁", "力壁", "力潮", "蚀影"],
	["蚀风", "音影", "音元", "潮元", "壁元", "炎霜雷", "锋风音", "潮壁元", "蚀影炎"],
]
# On the last sheet the lower row starts early. Split inside the empty gutters
# so the sword hilts and ghost fire stay with their own effects.
const LAST_ROWS := [0, 418, 790, 1184]
static var frames := _index()
# Each row is a different move. Cuts follow the transparent gutters of the
# original generated PNGs, including the seven-row final sheet.
const ATTACK_ROWS := [
	["flame","sword","ice","bone","lightning","blood"],
	["poison","soul","wind","water","time","space"],
	["formation","luck","human","enslavement","refinement","wisdom"],
	["transformation","strength","rule","light","dark","sound"],
	["star","cloud","dream","blade","phantom","theft"],
	["moon","earth","wood","metal","qi","heaven"],
	["food","shadow","information","炎霜","炎风","炎蚀"],
	["炎潮","炎力","霜潮","霜锋","霜壁","雷潮"],
	["雷锋","雷风","雷音","锋风","锋力","锋影"],
	["锋壁","力壁","力潮","蚀影","蚀风","音影"],
	["音元","潮元","壁元","炎霜雷","锋风音","潮壁元","蚀影炎"],
]
const ATTACK_CUTS := [
	[[0,209,412,615,841,1051,1254],[0,209,418,627,831,1043,1254]],
	[[0,209,410,625,842,1045,1254],[0,209,414,625,834,1045,1254]],
	[[0,207,414,623,836,1051,1254],[0,205,418,627,836,1043,1254]],
	[[0,209,418,614,828,1043,1254],[0,217,424,628,812,1039,1254]],
	[[0,219,426,625,834,1051,1254],[0,216,434,627,834,1045,1254]],
	[[0,209,404,624,830,1045,1254],[0,223,400,622,820,1018,1254]],
	[[0,215,418,621,835,1039,1254],[0,215,394,639,828,1023,1254]],
	[[0,209,418,627,836,1045,1254],[0,209,418,621,836,1039,1254]],
	[[0,209,416,625,836,1045,1254],[0,209,418,627,836,1045,1254]],
	[[0,208,415,613,834,1055,1263],[0,208,415,623,830,1038,1245]],
	[[0,194,385,574,774,961,1161],[0,214,389,580,774,955,1137,1354]],
]
static var sequences := _sequences()


static func _sequences() -> Dictionary:
	var result := {}
	for page in ATTACK_ROWS.size():
		var xs: Array = ATTACK_CUTS[page][0]
		var ys: Array = ATTACK_CUTS[page][1]
		for row in ATTACK_ROWS[page].size():
			var style: String = ATTACK_ROWS[page][row]
			var poses := []
			for col in 6:
				var rect := Rect2(xs[col], ys[row], xs[col+1]-xs[col], ys[row+1]-ys[row])
				poses.append({"sheet": MOTION % (page + 3), "rect": rect.grow(-2),
					"pivot": Vector2(0.5,0.5), "base_angle": 0.0})
			var index := ROWS.find(style)
			if index < 0:
				poses.insert(4, frames[style])
				result[style] = poses
			else:
				# Interleave equivalent stages of both sets, then release debris.
				result[style] = [poses[0], motion_cell(index,0), poses[1], motion_cell(index,1),
					poses[2], motion_cell(index,2), frames[style], poses[3], motion_cell(index,3),
					poses[4], motion_cell(index,4), poses[5]]
	return result


static func _index() -> Dictionary:
	var result := {}
	for page in PAGES.size():
		var cols := 2 if page == 0 else 3
		var side := floori(float(SIZE) / cols)
		for i in PAGES[page].size():
			var row := floori(float(i) / cols)
			var rect := Rect2(i % cols * side, row * side, side, side)
			if page == PAGES.size() - 1:
				rect.position.y = LAST_ROWS[row]
				rect.size.y = LAST_ROWS[row + 1] - LAST_ROWS[row]
			var pivot := Vector2(0.5, 0.42 if page == 2 and row == 2 else 0.5)
			result[PAGES[page][i]] = {
				"sheet": SHEET % page, "rect": rect, "pivot": pivot, "base_angle": 0.0
			}
	return result


# Decode only pages that can be used by the active loadout, including its
# on-hit reactions. Paint deduplicates jobs and uploads a single page per frame.
static func prepare_loadout(paint, run, ids: Array) -> void:
	var tags := {}
	var paths := {}
	for km in run.killer_moves:
		paths[km.get("path", "")] = true
	for id in ids:
		paths[WEAVE.definition(run, id).get("path", "")] = true
		tags[WEAVE.nature(run, id)] = true
	for key in WEAVE.LINKS:
		if tags.has(key[0]) and tags.has(key[1]):
			paths[key] = true
	for key in WEAVE.TRIADS:
		if tags.has(key[0]) and tags.has(key[1]) and tags.has(key[2]):
			paths[key] = true
	for style in paths:
		if frames.has(style):
			paint.prepare(frames[style].sheet)
			paint.prepare(sequences[style][0].sheet)
		var index := ROWS.find(style)
		if index >= 0:
			paint.prepare(MOTION % (index >> 2))
