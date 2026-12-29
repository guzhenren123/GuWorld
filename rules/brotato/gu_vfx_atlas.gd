extends RefCounted

# Exact atlas sub-regions directly from Local-Starter v0.5.0:
# - systems/vfx/gu_sheet.gd (vfx_rule_soul_sheet.png 1536x1024, vfx_sword_blood_lightning_sheet.png 1254x1254)
# - paths/nine/combat.gd (sheet_3.png 1254x1254)
const S_RULE_SOUL := "res://art/mod/vfx/vfx_rule_soul_sheet.png"
const S_SW_BL_TH := "res://art/mod/vfx/vfx_sword_blood_lightning_sheet.png"
const S_NINE := "res://art/mod/vfx/sheet_3.png"
const S_TEN := "res://art/mod/vfx/ten_paths_3.png"
const ICE_BLADE_SWEEP := "res://art/mod/vfx/ice_blade_sweep_gen.png"
const ICE_BLADE_IMPACT := "res://art/mod/vfx/ice_blade_impact_gen.png"

const HIT_ATLAS := "res://art/mod/vfx/dao_impacts.png"

const SHEET_FRAMES := {
	# vfx_sword_blood_lightning_sheet.png (1254 x 1254)
	"sheet:sword_wake": {"path": S_SW_BL_TH, "src": Rect2(14, 105, 402, 214)},
	"sheet:sword_glint": {"path": S_SW_BL_TH, "src": Rect2(508, 70, 250, 264)},
	"sheet:sword_turn": {"path": S_SW_BL_TH, "src": Rect2(850, 86, 404, 242)},
	"sheet:blood_trail": {"path": S_SW_BL_TH, "src": Rect2(10, 510, 414, 210)},
	"sheet:blood_cut": {"path": S_SW_BL_TH, "src": Rect2(436, 467, 394, 287)},
	"sheet:blood_drop": {"path": S_SW_BL_TH, "src": Rect2(865, 534, 371, 178)},
	"sheet:thunder_rail": {"path": S_SW_BL_TH, "src": Rect2(10, 930, 414, 202)},
	"sheet:thunder_strike": {"path": S_SW_BL_TH, "src": Rect2(475, 815, 306, 398)},
	"sheet:thunder_charge": {"path": S_SW_BL_TH, "src": Rect2(848, 880, 380, 317)},
	# vfx_rule_soul_sheet.png (1536 x 1024)
	"sheet:edict": {"path": S_RULE_SOUL, "src": Rect2(8, 137, 496, 236)},
	"sheet:link": {"path": S_RULE_SOUL, "src": Rect2(540, 232, 456, 46)},
	"sheet:slash": {"path": S_RULE_SOUL, "src": Rect2(1040, 92, 480, 304)},
	"sheet:howl": {"path": S_RULE_SOUL, "src": Rect2(8, 616, 496, 292)},
	"sheet:wisps": {"path": S_RULE_SOUL, "src": Rect2(528, 656, 480, 208)},
	"sheet:verdict": {"path": S_RULE_SOUL, "src": Rect2(1144, 532, 272, 432)},
	# sheet_3.png (1254 x 1254)
	"sheet:formation": {"path": S_NINE, "src": Rect2(68, 30, 248, 365)},
	"sheet:time": {"path": S_NINE, "src": Rect2(408, 38, 480, 358)},
	"sheet:space": {"path": S_NINE, "src": Rect2(926, 15, 245, 395)},
	"sheet:luck": {"path": S_NINE, "src": Rect2(56, 422, 291, 380)},
	"sheet:human": {"path": S_NINE, "src": Rect2(376, 454, 431, 330)},
	"sheet:enslavement": {"path": S_NINE, "src": Rect2(822, 499, 429, 232)},
	"sheet:refinement": {"path": S_NINE, "src": Rect2(0, 891, 434, 242)},
	"sheet:wisdom": {"path": S_NINE, "src": Rect2(448, 848, 301, 325)},
	"sheet:transformation": {"path": S_NINE, "src": Rect2(752, 847, 501, 316)},
	# Local-Starter v0.6.0 paths/ten/combat.gd
	"sheet:ten_wind": {"path": S_TEN, "src": Rect2(10, 18, 300, 283)},
	"sheet:ten_light": {"path": S_TEN, "src": Rect2(332, 10, 296, 300)},
	"sheet:ten_dark": {"path": S_TEN, "src": Rect2(650, 90, 300, 139)},
	"sheet:ten_sound": {"path": S_TEN, "src": Rect2(987, 10, 266, 299)},
	"sheet:ten_star": {"path": S_TEN, "src": Rect2(1292, 10, 295, 300)},
	"sheet:ten_cloud": {"path": S_TEN, "src": Rect2(10, 384, 300, 191)},
	"sheet:ten_dream": {"path": S_TEN, "src": Rect2(330, 351, 300, 258)},
	"sheet:ten_blade": {"path": S_TEN, "src": Rect2(650, 334, 300, 292)},
	"sheet:ten_phantom": {"path": S_TEN, "src": Rect2(970, 418, 300, 123)},
	"sheet:ten_theft": {"path": S_TEN, "src": Rect2(1290, 412, 300, 135)},
	# Contact sprites, packed with transparent margins to prevent texture bleed.
	"sheet:hit_strength": {"path": HIT_ATLAS, "src": Rect2(0, 0, 128, 128)},
	"sheet:hit_earth": {"path": HIT_ATLAS, "src": Rect2(128, 0, 128, 128)},
	"sheet:hit_bone": {"path": HIT_ATLAS, "src": Rect2(256, 0, 128, 128)},
	"sheet:hit_metal": {"path": HIT_ATLAS, "src": Rect2(384, 0, 128, 128)},
	"sheet:hit_human": {"path": HIT_ATLAS, "src": Rect2(512, 0, 128, 128)},
	"sheet:hit_transformation": {"path": HIT_ATLAS, "src": Rect2(640, 0, 128, 128)},
	"sheet:hit_enslavement": {"path": HIT_ATLAS, "src": Rect2(0, 128, 128, 128)},
	"sheet:hit_blade": {"path": HIT_ATLAS, "src": Rect2(128, 128, 128, 128)},
	"sheet:hit_moon": {"path": HIT_ATLAS, "src": Rect2(256, 128, 128, 128)},
	"sheet:hit_flame": {"path": HIT_ATLAS, "src": Rect2(384, 128, 128, 128)},
	"sheet:hit_lightning": {"path": HIT_ATLAS, "src": Rect2(512, 128, 128, 128)},
	"sheet:hit_water": {"path": HIT_ATLAS, "src": Rect2(640, 128, 128, 128)},
	"sheet:hit_poison": {"path": HIT_ATLAS, "src": Rect2(0, 256, 128, 128)},
	"sheet:hit_wood": {"path": HIT_ATLAS, "src": Rect2(128, 256, 128, 128)},
	"sheet:hit_blood": {"path": HIT_ATLAS, "src": Rect2(256, 256, 128, 128)},
	"sheet:hit_wind": {"path": HIT_ATLAS, "src": Rect2(384, 256, 128, 128)},
	"sheet:hit_qi": {"path": HIT_ATLAS, "src": Rect2(512, 256, 128, 128)},
	"sheet:hit_refinement": {"path": HIT_ATLAS, "src": Rect2(640, 256, 128, 128)},
	"sheet:hit_formation": {"path": HIT_ATLAS, "src": Rect2(0, 384, 128, 128)},
	"sheet:hit_rule": {"path": HIT_ATLAS, "src": Rect2(128, 384, 128, 128)},
	"sheet:hit_time": {"path": HIT_ATLAS, "src": Rect2(256, 384, 128, 128)},
	"sheet:hit_space": {"path": HIT_ATLAS, "src": Rect2(384, 384, 128, 128)},
	"sheet:hit_luck": {"path": HIT_ATLAS, "src": Rect2(512, 384, 128, 128)},
	"sheet:hit_wisdom": {"path": HIT_ATLAS, "src": Rect2(640, 384, 128, 128)},
	"sheet:hit_heaven": {"path": HIT_ATLAS, "src": Rect2(0, 512, 128, 128)},
	"sheet:hit_food": {"path": HIT_ATLAS, "src": Rect2(128, 512, 128, 128)},
	"sheet:hit_theft": {"path": HIT_ATLAS, "src": Rect2(256, 512, 128, 128)},
	"sheet:hit_soul": {"path": HIT_ATLAS, "src": Rect2(384, 512, 128, 128)},
	"sheet:hit_shadow": {"path": HIT_ATLAS, "src": Rect2(512, 512, 128, 128)},
	"sheet:hit_dark": {"path": HIT_ATLAS, "src": Rect2(640, 512, 128, 128)},
	"sheet:hit_star": {"path": HIT_ATLAS, "src": Rect2(0, 640, 128, 128)},
	"sheet:hit_light": {"path": HIT_ATLAS, "src": Rect2(128, 640, 128, 128)},
	"sheet:hit_dream": {"path": HIT_ATLAS, "src": Rect2(256, 640, 128, 128)},
	"sheet:hit_cloud": {"path": HIT_ATLAS, "src": Rect2(384, 640, 128, 128)},
	"sheet:hit_sound": {"path": HIT_ATLAS, "src": Rect2(512, 640, 128, 128)},
	"sheet:hit_phantom": {"path": HIT_ATLAS, "src": Rect2(640, 640, 128, 128)},
}

# Maps every weapon family ID to its exact Mod VFX texture or sheet frame + visual draw size
const WEAPON_VFX := {
	"weapon_ri_blood_moon": {"tex": "res://art/mod/vfx/blood_crescent_effect.png", "size": 92.0},
	"weapon_ri_moon_blade": {"tex": "res://art/mod/vfx/moon_blade_projectile.png", "size": 62.0},
	"weapon_ri_moon_radiance": {"tex": "res://art/mod/vfx/moon_radiance_projectile.png", "size": 72.0},
	"weapon_ri_bone_spear": {"tex": "res://art/mod/vfx/vfx_bone_spear_1.png", "size": 92.0},
	"weapon_ri_earth_blade_gu": {"tex": "res://art/mod/vfx/vfx_earth_blade_sweep.png", "size": 124.0},
	"weapon_ri_earth_dragon": {"tex": "res://art/mod/vfx/earth_dragon_strike.png", "size": 120.0},
	"weapon_ri_enslavement_wolf": {"tex": "sheet:enslavement", "size": 94.0},
	"weapon_ri_fire_snake": {"tex": "res://art/mod/vfx/fire_snake_attack_v2.png", "size": 106.0},
	"weapon_ri_flying_leaf_gu": {"tex": "res://art/mod/vfx/vfx_flying_leaf_proj.png", "size": 74.0},
	"weapon_ri_formation_pin": {"tex": "sheet:formation", "size": 68.0},
	"weapon_ri_giant_spirit_body_gu": {"tex": "res://art/mod/vfx/vfx_giant_spirit_impact.png", "size": 118.0},
	"weapon_ri_human_valor": {"tex": "sheet:human", "size": 86.0},
	"weapon_ri_ice_blade": {"tex": "res://art/mod/vfx/ice_blade_effect.png", "size": 108.0},
	"weapon_ri_luck_koi": {"tex": "sheet:luck", "size": 76.0},
	"weapon_ri_myriad_self": {"tex": "res://art/mod/vfx/myriad_phantom_effect.png", "size": 96.0},
	"weapon_ri_poison": {"tex": "sheet:hit_poison", "size": 36.0},
	"weapon_ri_poison_needle": {"tex": "res://art/mod/vfx/vfx_cold_marrow_dart.png", "size": 72.0},
	"weapon_ri_refinement_furnace": {"tex": "sheet:refinement", "size": 92.0},
	"weapon_ri_rule_edict": {"tex": "sheet:edict", "size": 104.0},
	"weapon_ri_soul_howl": {"tex": "sheet:howl", "size": 112.0},
	"weapon_ri_space_rift": {"tex": "sheet:space", "size": 78.0},
	"weapon_ri_spiral_water_arrow": {"tex": "res://art/mod/vfx/spiral_water_arrow_proj.png", "size": 86.0},
	# Blade geometry is drawn by SwordArt. Only preload the accompanying arc.
	"weapon_ri_sword_gu": {"tex": "sheet:sword_turn", "size": 94.0},
	"weapon_ri_blade_gu": {"tex": "sheet:sword_turn", "size": 128.0},
	"weapon_ri_flying_sword": {"tex": "sheet:sword_turn", "size": 128.0},
	"weapon_ri_sword_split_light": {"tex": "res://art/mod/vfx/jade_sword_cut.png", "size": 94.0},
	"weapon_ri_three_claw_water_dragon": {"tex": "res://art/mod/vfx/water_dragon_sweep.png", "size": 118.0},
	"weapon_ri_thunder_burst": {"tex": "res://art/mod/vfx/vfx_thunder_orb_proj.png", "size": 70.0},
	"weapon_ri_thunder_shield": {"tex": "res://art/mod/vfx/thunder_dome_effect.png", "size": 140.0},
	"weapon_ri_time_instant": {"tex": "sheet:time", "size": 82.0},
	"weapon_ri_transformation_tiger": {"tex": "sheet:transformation", "size": 98.0},
	"weapon_ri_water_surge": {"tex": "res://art/mod/vfx/water_projectile_v2.png", "size": 88.0},
	"weapon_ri_white_boar_gu": {"tex": "res://art/mod/vfx/boar_phantom.png", "size": 110.0},
	"weapon_ri_wisdom_thought": {"tex": "sheet:wisdom", "size": 74.0},
}

static func resolve_path_ring(path: String) -> String:
	match path:
		"ice": return "res://art/mod/vfx/vfx_ice_storm_ring.png"
		"flame": return "res://art/mod/vfx/fire_sea_v2.png"
		"lightning": return "res://art/mod/vfx/vfx_thunder_burst_nova.png"
		"soul": return "res://art/mod/vfx/vfx_soul_domain_ring.png"
		"rule": return "res://art/mod/vfx/vfx_rule_boundary_ring.png"
		"earth": return "res://art/mod/vfx/vfx_rock_burst.png"
		"strength": return "res://art/mod/vfx/vfx_giant_spirit_impact.png"
		"blood": return "sheet:blood_cut"
		"sword", "blade": return "sheet:sword_turn"
		"water": return "res://art/mod/vfx/water_dragon_sweep.png"
		"bone": return "res://art/mod/vfx/vfx_bone_spikes.png"
		"time": return "res://art/mod/vfx/vfx_time_stasis_mark.png"
		"information": return "res://art/mod/vfx/vfx_rule_edict_seal.png"
		"shadow", "dark": return "res://art/mod/vfx/vfx_shadow_phase_wisp.png"
		"wood", "poison": return "res://art/mod/vfx/vfx_jade_arc.png"
		_: return "res://art/mod/vfx/vfx_dao_resonance_burst.png"

static func resolve_path_beam(path: String) -> String:
	match path:
		"lightning": return "sheet:thunder_rail"
		"space", "rule", "time", "wisdom", "light": return "sheet:link"
		"blood": return "sheet:blood_trail"
		"sword", "blade": return "sheet:sword_wake"
		"bone": return "res://art/mod/vfx/vfx_bone_spear_2.png"
		"soul": return "sheet:wisps"
		_: return "res://art/mod/vfx/vfx_dual_spirit_beam.png"

static func resolve_path_hit(path: String) -> String:
	if path == "sword":
		return "sheet:sword_glint"
	if path == "ice":
		return ICE_BLADE_IMPACT
	if path == "information":
		return "res://art/mod/vfx/vfx_rule_edict_seal.png"
	var key := "sheet:hit_" + path
	return key if SHEET_FRAMES.has(key) else "res://art/mod/vfx/vfx_dao_resonance_burst.png"


static func resolve_path_proj(path: String) -> String:
	var ten_frame := "sheet:ten_" + path
	if SHEET_FRAMES.has(ten_frame):
		return ten_frame
	match path:
		"blood": return "sheet:blood_drop"
		"sword", "blade": return "res://art/mod/vfx/flying_sword.png"
		"flame": return "res://art/mod/vfx/fire_snake_attack_v2.png"
		"ice": return "res://art/mod/vfx/vfx_cold_marrow_dart.png"
		"lightning": return "res://art/mod/vfx/vfx_thunder_orb_proj.png"
		"water": return "res://art/mod/vfx/water_projectile_v2.png"
		"bone": return "res://art/mod/vfx/vfx_bone_spear_1.png"
		"soul": return "sheet:wisps"
		"moon": return "res://art/mod/vfx/moon_blade_projectile.png"
		"wood", "wind": return "res://art/mod/vfx/vfx_flying_leaf_proj.png"
		"earth": return "res://art/mod/vfx/vfx_rock_burst.png"
		"rule": return "sheet:edict"
		"space": return "sheet:space"
		"time": return "sheet:time"
		"luck": return "sheet:luck"
		"wisdom": return "sheet:wisdom"
		"formation": return "sheet:formation"
		"human": return "sheet:human"
		"enslavement": return "sheet:enslavement"
		"refinement": return "sheet:refinement"
		"transformation": return "sheet:transformation"
		_: return "res://art/mod/vfx/vfx_dao_resonance_burst.png"

static func resolve_weapon(wid: String, path: String, kind: String) -> Dictionary:
	if WEAPON_VFX.has(wid):
		var spec: Dictionary = WEAPON_VFX[wid]
		return {"tex": spec["tex"], "size": spec["size"], "hit": resolve_path_hit(path)}
	return {
		"tex": ("res://art/mod/vfx/vfx_saber_slash.png" if kind == "melee" else resolve_path_proj(path)),
		"size": 106.0 if kind == "melee" else 76.0,
		"hit": resolve_path_hit(path)
	}
