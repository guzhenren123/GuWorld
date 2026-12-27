extends RefCounted

const Save = preload("res://adapters/save.gd")
const Journey = preload("res://rules/run/journey.gd")
const MAX_FRAMES := 60 * 90
const FLAGS := ["fist","cast","cast_tap","fist_tap","dash","draw","support","reserve","guard"]
var initial := {}
var changes := []
var total := 0
var finished := {}
var playback: Journey
var cursor := 0
var frame := 0

static func path_for(mode: String, round_no: int) -> String:
	return "user://replay-%s-%02d.bin" % [mode,round_no]

func before(run: Journey, direction: Vector2, input: Dictionary) -> void:
	if total == 0:
		initial = run.snapshot()
	if changes.is_empty() or changes.back()[1] != direction or changes.back()[2] != input:
		changes.append([total,direction,input.duplicate(true)])
	total += 1

func after(run: Journey, persist := true) -> bool:
	if initial.is_empty() or (run.phase == "fight" and run.round_no == initial.round_no):
		return true
	finished = run.snapshot()
	if not persist:
		return true
	return Save.write_data(recording(),path_for(initial.mode,initial.round_no))

func recording() -> Dictionary:
	return {"start":initial,"changes":changes,"frames":total,"finish":finished}

static func _valid_changes(rows: Array, frames: int) -> bool:
	if rows.is_empty() or rows.size() > frames:
		return false
	var last := -1
	for row in rows:
		if not row is Array or row.size() != 3 or not row[0] is int or row[0] <= last or row[0] >= frames:
			return false
		if not row[1] is Vector2 or not row[1].is_finite() or not row[2] is Dictionary:
			return false
		for key in row[2]:
			var value: Variant = row[2][key]
			if key in ["aim","fist_aim","dash_dir"]:
				if not value is Vector2 or not value.is_finite():
					return false
			elif key == "slot":
				if not value is int or value < 0 or value > 9:
					return false
			elif key not in FLAGS or not value is bool:
				return false
		last = row[0]
	return rows.front()[0] == 0

func start(catalog, raw: Variant) -> bool:
	if not raw is Dictionary or not raw.get("frames") is int or raw.frames < 1 or raw.frames > MAX_FRAMES:
		return false
	if not raw.get("changes") is Array or not _valid_changes(raw.changes,raw.frames):
		return false
	var test := Journey.new(catalog)
	if not test.restore(raw.get("finish")) or not test.restore(raw.get("start")) or test.phase != "fight":
		return false
	playback = test
	changes = raw.changes
	total = raw.frames
	finished = raw.finish
	cursor = 0
	frame = 0
	return true

func advance() -> void:
	if frame >= total:
		return
	if cursor + 1 < changes.size() and changes[cursor+1][0] == frame:
		cursor += 1
	var row: Array = changes[cursor]
	playback.tick(row[1],row[2])
	frame += 1

func matched() -> bool:
	return playback != null and frame == total and playback.snapshot() == finished
