extends RefCounted

# The only dependencies available to an A rule are read-only queries. Mutations
# (including those requested by an event) go through the session's transaction.
const PATHS := {
	"A1": "res://rules/growth/world/port.gd",
	"A2": "res://rules/growth/terrain/port.gd",
	"A3": "res://rules/growth/water/port.gd",
	"A4": "res://rules/growth/combat/port.gd",
	"A5": "res://rules/growth/save/port.gd",
	"A8": "res://rules/growth/travel/port.gd",
	"RM": "res://rules/growth/rooms/port.gd",
}
const OWNERS := {"A1": "world", "A2": "terrain", "A3": "water", "A4": "combat", "A8": "nav", "RM": "rooms"}
const QUERIES := ["A1.locate", "A1.validate", "A2.query", "A2.sweep", "A2.trace", "A2.path",
	"A3.sample", "A8.preview_fast", "RM.inspect"]
const V1_BLOCKS := ["terrain", "water", "combat", "nav"]
const V2_BLOCKS := ["terrain", "water", "combat", "nav", "rooms"]

var modules := {}


static func blocks(meta: Dictionary) -> Array:
	return V2_BLOCKS if meta.get("generator_version") == 2 else V1_BLOCKS


func load_rules() -> bool:
	var loaded := {}
	for id in PATHS:
		if not ResourceLoader.exists(PATHS[id]):
			return false
		var script := load(PATHS[id]) as Script
		if script == null or not script.can_instantiate() or not script.has_method("resolve"):
			return false
		loaded[id] = script
	modules = loaded
	return true


static func result(code := "ok", value := {}) -> Dictionary:
	return {"ok": code == "ok", "code": code, "value": value, "patch": {}, "events": []}


# Freeze each replacement block once, never the caller's arguments or a live
# RunState. The world definition can then be shared across thousands of sweeps.
static func freeze(data: Variant) -> void:
	if data is Dictionary and not data.is_read_only():
		data.make_read_only()
		for key in data:
			freeze(data[key])
	elif data is Array and not data.is_read_only():
		data.make_read_only()
		for element in data:
			freeze(element)


func _service(args: Dictionary, id: String, view: Dictionary, stack: Array) -> Dictionary:
	if id in stack:
		return result("blocked")
	return invoke(id.get_slice(".", 0), id.get_slice(".", 1), view, args, "", stack + [id])


func services(view: Dictionary, stack := []) -> Dictionary:
	var queries := {}
	for id in QUERIES:
		if id == "RM.inspect" and not view.has("rooms"):
			continue
		if modules.has(id.get_slice(".", 0)) and id not in stack:
			queries[id] = _service.bind(id, view, stack)
	return queries


func invoke(target: String, op: String, view: Dictionary, args: Dictionary, command_id: String, stack := []) -> Dictionary:
	if not modules.has(target):
		return result("unsupported")
	var input := args.duplicate(true)
	if target == "A2" and op == "dig" and not input.has("tool"):
		input.tool = "basic"
	input.character_id = view.meta.character_id
	input.command_id = command_id
	input.services = {} if target in ["A1", "A3", "A5"] else services(view, stack)
	var reply: Variant = modules[target].resolve(op, view, input)
	if not reply is Dictionary or not reply.get("ok") is bool or not reply.get("code") is String \
			or not reply.get("value") is Dictionary or not reply.get("patch") is Dictionary or not reply.get("events") is Array:
		return result("bad_input")
	if reply.ok != (reply.code == "ok"):
		return result("bad_input")
	if not reply.ok or target + "." + op in QUERIES or target == "A5":
		if not reply.patch.is_empty() or not reply.events.is_empty():
			return result("bad_input")
	for key in reply.patch:
		if key != OWNERS.get(target) or not reply.patch[key] is Dictionary:
			return result("bad_input")
	for event in reply.events:
		if not event is Dictionary or event.get("source") != target or not event.get("payload") is Dictionary \
				or not event.get("type") is String or not event.get("id") is String or event.id.is_empty():
			return result("bad_input")
	return reply
