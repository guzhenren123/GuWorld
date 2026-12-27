extends RefCounted

var physiques: Dictionary = {}
var themes: Dictionary = {}
var tutorial: Array = []
var recipes_full: Dictionary = {}
var loaded := false


func ensure_loaded() -> bool:
	if loaded:
		return true
	physiques = _read_dict("res://content/mod/physiques.json")
	themes = _read_dict("res://content/mod/themes.json")
	recipes_full = _read_dict("res://content/mod/recipes_full.json")
	var tut = _read_json("res://content/mod/tutorial.json")
	if tut is Array:
		tutorial = tut
	loaded = not physiques.is_empty() and not themes.is_empty() and not recipes_full.is_empty() and not tutorial.is_empty()
	return loaded


func _read_dict(path: String) -> Dictionary:
	var raw = _read_json(path)
	return raw if raw is Dictionary else {}


func _read_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	return parsed
