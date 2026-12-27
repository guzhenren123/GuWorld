extends RefCounted

const ART_ROOT := "res://art/mod/vfx/"
const CELL := Vector2(256, 256)
const SHEETS := {
	"air": [
		"wind_sickle", "light_prism", "dark_edge",
		"sound_bell", "star_light", "cloud_drift",
		"dream_butterfly", "blade_wing", "phantom_lance",
	],
	"blade": [
		"theft_hook", "sword_gu", "sword_split_light",
		"ice_blade", "blood_moon", "moon_radiance",
		"flying_leaf_gu", "spiral_water_arrow", "three_claw_water_dragon",
	],
	"beast": [
		"earth_blade_gu", "earth_dragon", "enslavement_wolf",
		"giant_spirit_body_gu", "human_valor", "myriad_self",
		"white_boar_gu", "transformation_tiger", "thunder_shield",
	],
	"arcane": [
		"poison", "refinement_furnace", "rule_edict",
		"soul_howl", "formation_pin", "space_rift",
		"time_instant", "luck_koi", "wisdom_thought",
	],
}
# These five Gu already have their own three-cel generated projectile animations.
const ANIMATED := {
	"weapon_ri_moon_blade": 0,
	"weapon_ri_water_surge": 1,
	"weapon_ri_thunder_burst": 2,
	"weapon_ri_fire_snake": 3,
	"weapon_ri_bone_spear": 5,
}
const PATHS := {
	"wind": "wind_sickle", "light": "light_prism", "dark": "dark_edge",
	"sound": "sound_bell", "star": "star_light", "cloud": "cloud_drift",
	"dream": "dream_butterfly", "blade": "blade_wing", "phantom": "phantom_lance",
	"theft": "theft_hook", "sword": "sword_split_light",
}

static var regions := _build_regions()


static func _build_regions() -> Dictionary:
	var result := {}
	for group in SHEETS:
		var ids: Array = SHEETS[group]
		for i in range(ids.size()):
			var origin := Vector2(i % 3, floori(i / 3.0)) * CELL
			result["weapon_ri_" + str(ids[i])] = {"sheet": ART_ROOT + "gu_%s_signatures.png" % group,
				"rect": Rect2(origin, CELL)}
	return result


static func prepare(paint, id: String) -> void:
	if regions.has(id):
		paint.prepare(regions[id]["sheet"])


static func draw(ui: CanvasItem, paint, id: String, center: Vector2, size: Vector2,
		alpha: float, angle := 0.0, mirror := false, stretch := false) -> bool:
	if not regions.has(id):
		return false
	if alpha <= 0.001:
		return true
	var region: Dictionary = regions[id]
	var tint := Color(1.0, 1.0, 1.0, clampf(alpha, 0.0, 1.0))
	if not stretch:
		return paint.draw_region(ui, region["sheet"], region["rect"], center, size, tint, angle, mirror)
	var texture: Texture2D = paint._texture(region["sheet"])
	if texture == null:
		return false
	ui.draw_set_transform(center, angle)
	ui.draw_texture_rect_region(texture, Rect2(-size * 0.5, size), region["rect"], tint)
	ui.draw_set_transform(Vector2.ZERO)
	return true
