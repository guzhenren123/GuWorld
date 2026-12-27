extends RefCounted

const STANDARD := "standard"
const ORDER: Array[String] = ["easy", STANDARD, "hard", "inferno"]

const PROFILES := {
	"easy": {
		"name": "入门", "color": Color("59c7a4"),
		"enemy_hp": 0.75, "boss_hp": 0.68, "damage": 0.70, "move_speed": 0.90,
		"spawn_rate": 0.78, "elite_rate": 0.65, "attack_rate": 0.86,
		"shop_high_tier": 1.0,
		"opening_gold": 40, "wave_gold_bonus": 3, "pressure_gain": 0.80,
	},
	STANDARD: {
		"name": "标准", "color": Color("79bfea"),
		"enemy_hp": 1.0, "boss_hp": 1.0, "damage": 1.0, "move_speed": 1.0,
		"spawn_rate": 1.0, "elite_rate": 1.0, "attack_rate": 1.0,
		"shop_high_tier": 1.0,
		"opening_gold": 30, "wave_gold_bonus": 0, "pressure_gain": 1.0,
	},
	"hard": {
		"name": "困难", "color": Color("e9b460"),
		"enemy_hp": 1.16, "boss_hp": 1.20, "damage": 1.15, "move_speed": 1.06,
		"spawn_rate": 1.12, "elite_rate": 1.30, "attack_rate": 1.08,
		"shop_high_tier": 0.80,
		"opening_gold": 30, "wave_gold_bonus": 0, "pressure_gain": 1.10,
	},
	"inferno": {
		"name": "炼狱", "color": Color("ee786a"),
		"enemy_hp": 1.32, "boss_hp": 1.42, "damage": 1.30, "move_speed": 1.12,
		"spawn_rate": 1.24, "elite_rate": 1.60, "attack_rate": 1.16,
		"shop_high_tier": 0.60,
		"opening_gold": 30, "wave_gold_bonus": 0, "pressure_gain": 1.20,
	},
}


static func normalize(id: String) -> String:
	return id if PROFILES.has(id) else STANDARD


static func profile(id: String) -> Dictionary:
	return PROFILES[normalize(id)]
