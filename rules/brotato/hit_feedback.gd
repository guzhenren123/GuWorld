extends RefCounted

# Each path combines a body reaction with an impact timbre. The catalog supplies
# its color, and the atlas supplies the matching contact sprite.
const PROFILES := {
	"strength": {"motion": "slam", "voice": "heavy", "pitch": 1.00},
	"sword": {"motion": "cut", "voice": "steel", "pitch": 1.11},
	"flame": {"motion": "burst", "voice": "fire", "pitch": 0.91},
	"ice": {"motion": "freeze", "voice": "glass", "pitch": 1.04},
	"lightning": {"motion": "shock", "voice": "spark", "pitch": 1.00},
	"poison": {"motion": "seep", "voice": "venom", "pitch": 0.86},
	"soul": {"motion": "soul", "voice": "spirit", "pitch": 1.00},
	"water": {"motion": "wave", "voice": "splash", "pitch": 1.03},
	"earth": {"motion": "slam", "voice": "stone", "pitch": 0.89},
	"blood": {"motion": "seep", "voice": "splash", "pitch": 0.78},
	"formation": {"motion": "bind", "voice": "bell", "pitch": 0.80},
	"heaven": {"motion": "burst", "voice": "bell", "pitch": 1.25},
	"time": {"motion": "freeze", "voice": "tick", "pitch": 0.94},
	"space": {"motion": "phase", "voice": "glass", "pitch": 0.80},
	"luck": {"motion": "lift", "voice": "chime", "pitch": 1.00},
	"rule": {"motion": "bind", "voice": "stamp", "pitch": 0.95},
	"human": {"motion": "shove", "voice": "heavy", "pitch": 1.13},
	"metal": {"motion": "shock", "voice": "steel", "pitch": 0.84},
	"wood": {"motion": "bind", "voice": "wood", "pitch": 0.92},
	"wind": {"motion": "lift", "voice": "air", "pitch": 1.23},
	"light": {"motion": "shock", "voice": "chime", "pitch": 1.19},
	"dark": {"motion": "pinch", "voice": "spirit", "pitch": 0.72},
	"qi": {"motion": "shove", "voice": "air", "pitch": 0.77},
	"sound": {"motion": "wave", "voice": "bell", "pitch": 1.00},
	"star": {"motion": "burst", "voice": "chime", "pitch": 0.86},
	"cloud": {"motion": "lift", "voice": "air", "pitch": 0.96},
	"dream": {"motion": "soul", "voice": "bell", "pitch": 1.11},
	"bone": {"motion": "pierce", "voice": "wood", "pitch": 1.23},
	"blade": {"motion": "cleave", "voice": "steel", "pitch": 0.94},
	"shadow": {"motion": "phase", "voice": "air", "pitch": 0.69},
	"phantom": {"motion": "phase", "voice": "spirit", "pitch": 1.32},
	"moon": {"motion": "cut", "voice": "glass", "pitch": 1.17},
	"transformation": {"motion": "cleave", "voice": "rend", "pitch": 0.91},
	"enslavement": {"motion": "pierce", "voice": "rend", "pitch": 1.18},
	"refinement": {"motion": "burst", "voice": "fire", "pitch": 1.27},
	"wisdom": {"motion": "bind", "voice": "tick", "pitch": 1.18},
	"food": {"motion": "wave", "voice": "venom", "pitch": 1.18},
	"theft": {"motion": "pinch", "voice": "stamp", "pitch": 1.26},
	"information": {"motion": "bind", "voice": "tick", "pitch": 1.34},
}

# Hold is measured in seconds on the target's animation clock. Recoil is a
# rendering offset, independent of the simulation's knockback velocity.
const REACTIONS := {
	"slam":   {"hold": 0.052, "kick": 8.0, "squash": 0.180, "shake": 4.6},
	"shove":  {"hold": 0.041, "kick": 8.6, "squash": 0.115, "shake": 2.9},
	"cut":    {"hold": 0.018, "kick": 3.6, "squash": 0.070, "shake": 0.9},
	"cleave": {"hold": 0.033, "kick": 6.4, "squash": 0.115, "shake": 2.5},
	"burst":  {"hold": 0.035, "kick": 5.6, "squash": 0.125, "shake": 2.8},
	"freeze": {"hold": 0.055, "kick": 2.3, "squash": 0.045, "shake": 1.2},
	"shock":  {"hold": 0.025, "kick": 3.8, "squash": 0.055, "shake": 1.8},
	"seep":   {"hold": 0.018, "kick": 2.1, "squash": 0.068, "shake": 0.4},
	"soul":   {"hold": 0.031, "kick": 2.0, "squash": 0.040, "shake": 0.0},
	"wave":   {"hold": 0.024, "kick": 5.3, "squash": 0.095, "shake": 1.2},
	"bind":   {"hold": 0.044, "kick": 2.5, "squash": 0.125, "shake": 1.1},
	"phase":  {"hold": 0.026, "kick": 4.2, "squash": 0.045, "shake": 0.6},
	"lift":   {"hold": 0.018, "kick": 4.4, "squash": -0.065, "shake": 0.5},
	"pinch":  {"hold": 0.026, "kick": 4.1, "squash": -0.085, "shake": 0.8},
	"pierce": {"hold": 0.028, "kick": 5.7, "squash": 0.080, "shake": 1.7},
}

const DEFAULT := {"motion": "shove", "voice": "heavy", "pitch": 0.92}
const RECOVERY := 0.108


static func make_pose(hit: Dictionary, now: float, tint: Color) -> Dictionary:
	var style: Dictionary = PROFILES.get(hit["path"], DEFAULT)
	var motion: String = style["motion"]
	var reaction: Dictionary = REACTIONS[motion]
	var strength: float = hit["strength"]
	var real_kb: bool = (hit.get("knockback", Vector2.ZERO) as Vector2).length_squared() > 1.0 and float(hit["knockback_scale"]) > 0.05
	var weight := lerpf(0.42, 1.0, float(hit["knockback_scale"]))
	var hold := minf(0.10, float(reaction["hold"]) * strength)
	var kick := float(reaction["kick"]) * strength * weight if real_kb else 0.0
	var squash := float(reaction["squash"]) * strength * (weight if real_kb else 0.45)
	var shake := float(reaction["shake"]) * strength
	var armored := not real_kb and not bool(hit["periodic"])
	if hit["periodic"]:
		motion = "seep"
		hold = 0.0
		kick = 0.0
		squash = 0.025
		shake = 0.0
	elif hit["critical"] or hit["killer_move"]:
		hold = maxf(hold, 0.064 if hit["critical"] else 0.076)
		shake += 1.4
	return {
		"start": now, "path": hit["path"], "hold": hold, "motion": motion, "tint": tint,
		"recoil": (hit["direction"] as Vector2) * kick, "squash": squash,
		"soul_echo": motion == "soul", "shake": minf(6.0, shake),
		"strength": strength, "periodic": hit["periodic"], "armored": armored,
	}


static func hit_strength(critical: bool, killer_move: bool, periodic: bool, rank: int, marks: int) -> float:
	if periodic:
		return 0.48
	var base := 1.34 if killer_move else (1.22 if critical else 1.0)
	var steps := clampi(floori(float(marks) / 25.0), 0, 4)
	return minf(1.55, base + 0.035 * steps + 0.025 * clampi(rank - 1, 0, 4))
