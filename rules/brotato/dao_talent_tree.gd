extends RefCounted

# RPG Talent Tree for the Dao Marks (道痕) System
# - Purely driven by Dao Marks (只看道痕): each path earns talent points strictly from its own marks[path] without consuming them.
# - 9-node branching graph per path: 1 Root + 3 Tier-1 branches + 3 Tier-2 specializations + 2 mutually exclusive Capstone Keystones (终极道果·二选一).
# - Free respec per path (散印重修) so players can freely experiment with builds between waves.

const POINT_THRESHOLDS: Array[int] = [10, 25, 45, 70, 100, 140, 190, 250, 320, 400, 500, 620, 760, 920]

const NODE_ORDER: Array[String] = ["root", "l1", "m1", "r1", "l2", "m2", "r2", "cap_a", "cap_b"]

const EDGES: Array = [
	["root", "l1"], ["root", "m1"], ["root", "r1"],
	["l1", "l2"], ["m1", "m2"], ["r1", "r2"],
	["l2", "cap_a"], ["m2", "cap_a"], ["m2", "cap_b"], ["r2", "cap_b"],
]

const NODE_META := {
	"root": {"pos": Vector2(0.50, 0.87), "tier": 0, "max_rank": 1, "prereq_any": [], "exclusive": "", "tier_label": "道源根印"},
	"l1": {"pos": Vector2(0.19, 0.63), "tier": 1, "max_rank": 2, "prereq_any": ["root"], "exclusive": "", "tier_label": "一重 · 锋芒脉"},
	"m1": {"pos": Vector2(0.50, 0.65), "tier": 1, "max_rank": 2, "prereq_any": ["root"], "exclusive": "", "tier_label": "一重 · 道痕脉"},
	"r1": {"pos": Vector2(0.81, 0.63), "tier": 1, "max_rank": 2, "prereq_any": ["root"], "exclusive": "", "tier_label": "一重 · 玄守脉"},
	"l2": {"pos": Vector2(0.19, 0.39), "tier": 2, "max_rank": 2, "prereq_any": ["l1"], "exclusive": "", "tier_label": "二重 · 杀伐印"},
	"m2": {"pos": Vector2(0.50, 0.41), "tier": 2, "max_rank": 2, "prereq_any": ["m1"], "exclusive": "", "tier_label": "二重 · 共鸣印"},
	"r2": {"pos": Vector2(0.81, 0.39), "tier": 2, "max_rank": 2, "prereq_any": ["r1"], "exclusive": "", "tier_label": "二重 · 护道印"},
	"cap_a": {"pos": Vector2(0.31, 0.14), "tier": 3, "max_rank": 1, "prereq_any": ["l2", "m2"], "exclusive": "cap_b", "tier_label": "终极道果 · 二选一"},
	"cap_b": {"pos": Vector2(0.69, 0.14), "tier": 3, "max_rank": 1, "prereq_any": ["r2", "m2"], "exclusive": "cap_a", "tier_label": "终极道果 · 二选一"},
}

# Handcrafted flagship trees for iconic playable Dao paths (all remaining paths synthesize rich family-bound trees automatically)
const CUSTOM_TREES := {
	"moon": {
		"root": {"name": "初月凝印", "short": "初月", "desc": "月道根基初成：元素伤害 +2，攻速 +5%，月道武器伤害 +6%。", "stats": {"stat_elemental_damage": 2, "stat_attack_speed": 5}, "dao_mods": {"path_dmg_pct": 0.06}},
		"l1": {"name": "残月锋芒", "short": "残月", "desc": "每级：月道暴击率 +5%，暴击伤害 +18%，攻速 +4%。", "stats": {"stat_attack_speed": 4}, "dao_mods": {"path_crit_add": 0.05, "path_crit_dmg": 0.18}},
		"m1": {"name": "月痕积辉", "short": "积辉", "desc": "每级：月道道痕增伤倍率额外 +22%，元素伤害 +2。", "stats": {"stat_elemental_damage": 2}, "dao_mods": {"same_mark_bonus_pct": 0.22}},
		"r1": {"name": "清辉沐身", "short": "清辉", "desc": "每级：闪避 +4%，移速 +4%，月道射程 +22。", "stats": {"stat_dodge": 4, "stat_speed": 4}, "dao_mods": {"path_range_add": 22.0}},
		"l2": {"name": "皎月连刃", "short": "连刃", "desc": "每级：月道穿透 +1，月道攻速 +9%，暴击 +3%。", "stats": {"stat_crit_chance": 3}, "dao_mods": {"path_pierce_add": 1, "path_aspd_pct": 0.09}},
		"m2": {"name": "孤月无碍", "short": "无碍", "desc": "每级：月道跨道冲突减免 +12%，真元消耗 -8%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "essence_save_pct": 0.08}},
		"r2": {"name": "月潮生息", "short": "潮息", "desc": "每级：最大生命 +5，生命再生 +2；击杀回真元与气血。", "stats": {"stat_max_hp": 5, "stat_hp_regeneration": 2}, "dao_mods": {}, "proc": "proc_kill_essence"},
		"cap_a": {"name": "太阴断穹", "short": "太阴", "desc": "【终极道果】月道弹道数 +1、暴伤 +35%；每第3击额外挥斩穿透银月光弧（随月道痕成长）。", "stats": {}, "dao_mods": {"path_proj_add": 1, "path_crit_dmg": 0.35}, "proc": "proc_moon_crescent"},
		"cap_b": {"name": "月华轮回", "short": "轮回", "desc": "【终极道果】每12秒凝结一层月华护盾抵挡1次伤害并震退敌群；杀招冷却加速 +18%。", "stats": {"stat_dodge": 6}, "dao_mods": {"km_cd_rate": 0.18}, "proc": "proc_guardian_aegis"},
	},
	"blood": {
		"root": {"name": "血煞启源", "short": "血源", "desc": "血道初印：全伤 +5%，吸血 +2%，血道武器伤害 +7%。", "stats": {"stat_percent_damage": 5, "stat_lifesteal": 2}, "dao_mods": {"path_dmg_pct": 0.07}},
		"l1": {"name": "嗜血狂刃", "short": "狂刃", "desc": "每级：近战伤害 +3，暴击 +4%，血道暴伤 +18%。", "stats": {"stat_melee_damage": 3, "stat_crit_chance": 4}, "dao_mods": {"path_crit_dmg": 0.18}},
		"m1": {"name": "血痕沸腾", "short": "沸痕", "desc": "每级：血道道痕增伤倍率额外 +24%，最大生命 +4。", "stats": {"stat_max_hp": 4}, "dao_mods": {"same_mark_bonus_pct": 0.24}},
		"r1": {"name": "凝血护脉", "short": "凝脉", "desc": "每级：最大生命 +7，吸血 +2%，护甲 +1。", "stats": {"stat_max_hp": 7, "stat_lifesteal": 2, "stat_armor": 1}, "dao_mods": {}},
		"l2": {"name": "断脉血蚀", "short": "血蚀", "desc": "每级：血道攻速 +9%，穿透 +1；命中附带流血且低血增伤。", "stats": {}, "dao_mods": {"path_aspd_pct": 0.09, "path_pierce_add": 1}, "proc": "proc_bleed_frenzy"},
		"m2": {"name": "血海吞杂", "short": "吞杂", "desc": "每级：血道冲突减免 +12%，血道伤害 +9%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "path_dmg_pct": 0.09}},
		"r2": {"name": "血躯不枯", "short": "不枯", "desc": "每级：生命再生 +2，受击爆发血浪反震并减速周身敌群。", "stats": {"stat_hp_regeneration": 2}, "dao_mods": {}, "proc": "proc_hurt_counter"},
		"cap_a": {"name": "万血焚身", "short": "焚血", "desc": "【终极道果】血道弹道 +1，暴击触发大范围血爆震荡（45%伤害），全伤 +12%。", "stats": {"stat_percent_damage": 12}, "dao_mods": {"path_proj_add": 1}, "proc": "proc_crit_burst"},
		"cap_b": {"name": "血海真身", "short": "血海", "desc": "【终极道果】最大生命 +18、吸血 +5%；击杀汲取真元与生命，残血愈战愈狂。", "stats": {"stat_max_hp": 18, "stat_lifesteal": 5}, "dao_mods": {"essence_save_pct": 0.15}, "proc": "proc_kill_essence"},
	},
	"sword": {
		"root": {"name": "剑气初鸣", "short": "剑鸣", "desc": "剑道启蒙：攻速 +6%，暴击 +4%，剑道武器伤害 +6%。", "stats": {"stat_attack_speed": 6, "stat_crit_chance": 4}, "dao_mods": {"path_dmg_pct": 0.06}},
		"l1": {"name": "锋芒毕露", "short": "锋芒", "desc": "每级：剑道暴击 +6%，暴伤 +22%，射程 +18。", "stats": {}, "dao_mods": {"path_crit_add": 0.06, "path_crit_dmg": 0.22, "path_range_add": 18.0}},
		"m1": {"name": "剑痕贯虹", "short": "贯虹", "desc": "每级：剑道道痕增伤倍率 +24%，全伤 +4%。", "stats": {"stat_percent_damage": 4}, "dao_mods": {"same_mark_bonus_pct": 0.24}},
		"r1": {"name": "御剑游身", "short": "御剑", "desc": "每级：移速 +5%，闪避 +4%，护甲 +1。", "stats": {"stat_speed": 5, "stat_dodge": 4, "stat_armor": 1}, "dao_mods": {}},
		"l2": {"name": "破空穿云", "short": "穿云", "desc": "每级：剑道穿透 +1，攻速 +10%，近战/远程底伤 +2。", "stats": {"stat_melee_damage": 2, "stat_ranged_damage": 2}, "dao_mods": {"path_pierce_add": 1, "path_aspd_pct": 0.10}},
		"m2": {"name": "剑心无瑕", "short": "剑心", "desc": "每级：剑道冲突减免 +13%，真元消耗 -9%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.13, "essence_save_pct": 0.09}},
		"r2": {"name": "剑匣护主", "short": "剑匣", "desc": "每级：护甲 +2，受击触发剑气震退周身敌人。", "stats": {"stat_armor": 2}, "dao_mods": {}, "proc": "proc_hurt_counter"},
		"cap_a": {"name": "一剑破万法", "short": "破法", "desc": "【终极道果】暴击额外召引飞剑追斩最近敌怪；剑道暴伤 +40%、穿透 +1。", "stats": {}, "dao_mods": {"path_crit_dmg": 0.40, "path_pierce_add": 1}, "proc": "proc_sword_barrage"},
		"cap_b": {"name": "万剑归宗", "short": "归宗", "desc": "【终极道果】剑道齐发弹道 +1，攻速 +15%，杀招冷却加速 +15%。", "stats": {"stat_attack_speed": 15}, "dao_mods": {"path_proj_add": 1, "km_cd_rate": 0.15}, "proc": "proc_mark_echo"},
	},
	"flame": {
		"root": {"name": "星火初燃", "short": "星火", "desc": "炎道启源：元素伤害 +3，全伤 +4%，炎道伤害 +6%。", "stats": {"stat_elemental_damage": 3, "stat_percent_damage": 4}, "dao_mods": {"path_dmg_pct": 0.06}},
		"l1": {"name": "烈焰焚骨", "short": "烈焰", "desc": "每级：元素伤害 +3，炎道暴击 +5%，暴伤 +16%。", "stats": {"stat_elemental_damage": 3}, "dao_mods": {"path_crit_add": 0.05, "path_crit_dmg": 0.16}},
		"m1": {"name": "火痕燎原", "short": "燎原", "desc": "每级：炎道道痕增伤倍率 +24%，全伤 +4%。", "stats": {"stat_percent_damage": 4}, "dao_mods": {"same_mark_bonus_pct": 0.24}},
		"r1": {"name": "炎甲护躯", "short": "炎甲", "desc": "每级：最大生命 +6，护甲 +2，移速 +3%。", "stats": {"stat_max_hp": 6, "stat_armor": 2, "stat_speed": 3}, "dao_mods": {}},
		"l2": {"name": "烬爆连环", "short": "烬爆", "desc": "每级：炎道伤害 +10%；命中灼烧，击杀燃敌引爆炎浪。", "stats": {}, "dao_mods": {"path_dmg_pct": 0.10}, "proc": "proc_burn_nova"},
		"m2": {"name": "融火归元", "short": "融火", "desc": "每级：炎道冲突减免 +12%，真元消耗 -8%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "essence_save_pct": 0.08}},
		"r2": {"name": "涅槃余温", "short": "涅槃", "desc": "每级：生命再生 +2，击杀回复真元与气血。", "stats": {"stat_hp_regeneration": 2}, "dao_mods": {}, "proc": "proc_kill_essence"},
		"cap_a": {"name": "焚天烈狱", "short": "焚天", "desc": "【终极道果】炎道弹道 +1，暴击触发大范围爆炎震荡（随炎道痕强化）。", "stats": {"stat_elemental_damage": 6}, "dao_mods": {"path_proj_add": 1}, "proc": "proc_crit_burst"},
		"cap_b": {"name": "不灭炎尊", "short": "炎尊", "desc": "【终极道果】每12秒凝炎盾挡伤反炸，最大生命 +15，杀招冷却 +15%。", "stats": {"stat_max_hp": 15}, "dao_mods": {"km_cd_rate": 0.15}, "proc": "proc_guardian_aegis"},
	},
	"ice": {
		"root": {"name": "凝霜入脉", "short": "凝霜", "desc": "冰道启源：元素伤害 +2，护甲 +2，冰道伤害 +6%。", "stats": {"stat_elemental_damage": 2, "stat_armor": 2}, "dao_mods": {"path_dmg_pct": 0.06}},
		"l1": {"name": "寒锋碎冰", "short": "寒锋", "desc": "每级：元素伤害 +3，冰道暴击 +5%，穿透 +1。", "stats": {"stat_elemental_damage": 3}, "dao_mods": {"path_crit_add": 0.05, "path_pierce_add": 1}},
		"m1": {"name": "冰痕封川", "short": "封川", "desc": "每级：冰道道痕增伤倍率 +24%，护甲 +1。", "stats": {"stat_armor": 1}, "dao_mods": {"same_mark_bonus_pct": 0.24}},
		"r1": {"name": "玄冰护体", "short": "玄冰", "desc": "每级：护甲 +2，最大生命 +6，闪避 +3%。", "stats": {"stat_armor": 2, "stat_max_hp": 6, "stat_dodge": 3}, "dao_mods": {}},
		"l2": {"name": "霜蚀破甲", "short": "霜蚀", "desc": "每级：冰道攻速 +8%；攻击霜缓目标，命中受缓目标额外 +28% 碎冰伤。", "stats": {}, "dao_mods": {"path_aspd_pct": 0.08}, "proc": "proc_frost_shatter"},
		"m2": {"name": "冰心澄澈", "short": "冰心", "desc": "每级：冰道冲突减免 +12%，真元消耗 -9%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "essence_save_pct": 0.09}},
		"r2": {"name": "寒环反噬", "short": "寒环", "desc": "每级：最大生命 +5；受击绽放霜环击退并深缓敌群。", "stats": {"stat_max_hp": 5}, "dao_mods": {}, "proc": "proc_hurt_counter"},
		"cap_a": {"name": "北冥霜绝", "short": "霜绝", "desc": "【终极道果】冰道弹道 +1，暴击触发冰封爆裂横扫敌群。", "stats": {"stat_elemental_damage": 5}, "dao_mods": {"path_proj_add": 1}, "proc": "proc_crit_burst"},
		"cap_b": {"name": "冰魄永恒", "short": "冰魄", "desc": "【终极道果】每12秒获冰魄神盾抵伤并冻结周身；护甲 +5、杀招冷却 +15%。", "stats": {"stat_armor": 5}, "dao_mods": {"km_cd_rate": 0.15}, "proc": "proc_guardian_aegis"},
	},
	"lightning": {
		"root": {"name": "引雷入窍", "short": "引雷", "desc": "雷道启源：攻速 +6%，暴击 +3%，雷道伤害 +6%。", "stats": {"stat_attack_speed": 6, "stat_crit_chance": 3}, "dao_mods": {"path_dmg_pct": 0.06}},
		"l1": {"name": "奔雷疾电", "short": "疾电", "desc": "每级：雷道攻速 +9%，暴击 +4%，移速 +4%。", "stats": {"stat_speed": 4}, "dao_mods": {"path_aspd_pct": 0.09, "path_crit_add": 0.04}},
		"m1": {"name": "雷痕贯脉", "short": "雷痕", "desc": "每级：雷道道痕增伤倍率 +24%，元素伤害 +2。", "stats": {"stat_elemental_damage": 2}, "dao_mods": {"same_mark_bonus_pct": 0.24}},
		"r1": {"name": "雷步虚影", "short": "雷步", "desc": "每级：移速 +5%，闪避 +5%。", "stats": {"stat_speed": 5, "stat_dodge": 5}, "dao_mods": {}},
		"l2": {"name": "连环雷弧", "short": "雷弧", "desc": "每级：雷道暴伤 +18%；命中28%跳跃电弧连锁劈击邻敌。", "stats": {}, "dao_mods": {"path_crit_dmg": 0.18}, "proc": "proc_chain_arc"},
		"m2": {"name": "驭雷无碍", "short": "驭雷", "desc": "每级：雷道冲突减免 +12%，真元消耗 -9%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "essence_save_pct": 0.09}},
		"r2": {"name": "雷霆护罩", "short": "雷罩", "desc": "每级：护甲 +2，受击释放雷环反震并麻痹减速。", "stats": {"stat_armor": 2}, "dao_mods": {}, "proc": "proc_hurt_counter"},
		"cap_a": {"name": "九霄天劫", "short": "天劫", "desc": "【终极道果】雷道弹道 +1，攻速 +14%；暴击降下雷暴冲击波。", "stats": {"stat_attack_speed": 14}, "dao_mods": {"path_proj_add": 1}, "proc": "proc_crit_burst"},
		"cap_b": {"name": "雷法归真", "short": "雷真", "desc": "【终极道果】每6秒入迅雷态（+20%攻速、杀招缩冷1.2秒），雷道全伤 +12%。", "stats": {}, "dao_mods": {"path_dmg_pct": 0.12, "km_cd_rate": 0.15}, "proc": "proc_time_haste"},
	},
	"strength": {
		"root": {"name": "力贯千钧", "short": "千钧", "desc": "力道启源：近战伤害 +3，最大生命 +6，力道伤害 +6%。", "stats": {"stat_melee_damage": 3, "stat_max_hp": 6}, "dao_mods": {"path_dmg_pct": 0.06}},
		"l1": {"name": "碎山拳罡", "short": "碎山", "desc": "每级：近战伤害 +4，全伤 +5%，力道暴伤 +16%。", "stats": {"stat_melee_damage": 4, "stat_percent_damage": 5}, "dao_mods": {"path_crit_dmg": 0.16}},
		"m1": {"name": "兽力道痕", "short": "兽痕", "desc": "每级：力道道痕增伤倍率 +25%，最大生命 +5。", "stats": {"stat_max_hp": 5}, "dao_mods": {"same_mark_bonus_pct": 0.25}},
		"r1": {"name": "铜皮铁骨", "short": "铁骨", "desc": "每级：护甲 +3，最大生命 +8。", "stats": {"stat_armor": 3, "stat_max_hp": 8}, "dao_mods": {}},
		"l2": {"name": "力拔山河", "short": "拔山", "desc": "每级：力道攻速 +8%，力道射程 +20，每4击回响震击。", "stats": {}, "dao_mods": {"path_aspd_pct": 0.08, "path_range_add": 20.0}, "proc": "proc_mark_echo"},
		"m2": {"name": "万兽同源", "short": "同源", "desc": "每级：力道冲突减免 +13%，真元消耗 -8%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.13, "essence_save_pct": 0.08}},
		"r2": {"name": "巨力反震", "short": "反震", "desc": "每级：生命再生 +2；受击震飞周围敌群并造成力道反伤。", "stats": {"stat_hp_regeneration": 2}, "dao_mods": {}, "proc": "proc_hurt_counter"},
		"cap_a": {"name": "太古荒力", "short": "荒力", "desc": "【终极道果】近战伤害 +10、力道伤害 +22%；暴击爆发大范围拳罡震爆。", "stats": {"stat_melee_damage": 10}, "dao_mods": {"path_dmg_pct": 0.22}, "proc": "proc_crit_burst"},
		"cap_b": {"name": "不动明王", "short": "明王", "desc": "【终极道果】每12秒获荒力护盾挡伤反震，最大生命 +22，护甲 +5。", "stats": {"stat_max_hp": 22, "stat_armor": 5}, "dao_mods": {}, "proc": "proc_guardian_aegis"},
	},
	"poison": {
		"root": {"name": "百毒初酿", "short": "初酿", "desc": "毒道启源：元素伤害 +2，生命再生 +2，毒道伤害 +6%。", "stats": {"stat_elemental_damage": 2, "stat_hp_regeneration": 2}, "dao_mods": {"path_dmg_pct": 0.06}},
		"l1": {"name": "剧毒侵骨", "short": "侵骨", "desc": "每级：元素伤害 +3，毒道穿透 +1，攻速 +5%。", "stats": {"stat_elemental_damage": 3, "stat_attack_speed": 5}, "dao_mods": {"path_pierce_add": 1}},
		"m1": {"name": "毒痕滋蔓", "short": "滋蔓", "desc": "每级：毒道道痕增伤倍率 +24%，全伤 +4%。", "stats": {"stat_percent_damage": 4}, "dao_mods": {"same_mark_bonus_pct": 0.24}},
		"r1": {"name": "以毒养身", "short": "养身", "desc": "每级：最大生命 +6，生命再生 +2，闪避 +3%。", "stats": {"stat_max_hp": 6, "stat_hp_regeneration": 2, "stat_dodge": 3}, "dao_mods": {}},
		"l2": {"name": "瘟疫蔓延", "short": "瘟疫", "desc": "每级：毒道伤害 +10%；命中叠毒，对中毒敌怪额外 +20% 侵蚀伤。", "stats": {}, "dao_mods": {"path_dmg_pct": 0.10}, "proc": "proc_poison_plague"},
		"m2": {"name": "万毒融炉", "short": "融炉", "desc": "每级：毒道冲突减免 +12%，真元消耗 -8%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "essence_save_pct": 0.08}},
		"r2": {"name": "毒雾护主", "short": "毒雾", "desc": "每级：护甲 +2，受击爆发毒雾震退并缓速周身敌群。", "stats": {"stat_armor": 2}, "dao_mods": {}, "proc": "proc_hurt_counter"},
		"cap_a": {"name": "万毒噬天", "short": "噬天", "desc": "【终极道果】毒道弹道 +1，暴击触发剧毒新星横扫全场。", "stats": {"stat_elemental_damage": 6}, "dao_mods": {"path_proj_add": 1}, "proc": "proc_crit_burst"},
		"cap_b": {"name": "不朽毒躯", "short": "毒躯", "desc": "【终极道果】击杀回真元与生命，最大生命 +16，再生 +4。", "stats": {"stat_max_hp": 16, "stat_hp_regeneration": 4}, "dao_mods": {"essence_save_pct": 0.15}, "proc": "proc_kill_essence"},
	},
	"soul": {
		"root": {"name": "魂火初燃", "short": "魂火", "desc": "魂道启源：最大生命 +5，吸血 +2%，魂道伤害 +6%。", "stats": {"stat_max_hp": 5, "stat_lifesteal": 2}, "dao_mods": {"path_dmg_pct": 0.06}},
		"l1": {"name": "荡魂裂魄", "short": "裂魄", "desc": "每级：元素伤害 +3，魂道暴击 +5%，射程 +20。", "stats": {"stat_elemental_damage": 3}, "dao_mods": {"path_crit_add": 0.05, "path_range_add": 20.0}},
		"m1": {"name": "魂痕凝海", "short": "魂海", "desc": "每级：魂道道痕增伤倍率 +24%，吸血 +1%。", "stats": {"stat_lifesteal": 1}, "dao_mods": {"same_mark_bonus_pct": 0.24}},
		"r1": {"name": "固魂安魄", "short": "固魂", "desc": "每级：最大生命 +6，护甲 +2，闪避 +3%。", "stats": {"stat_max_hp": 6, "stat_armor": 2, "stat_dodge": 3}, "dao_mods": {}},
		"l2": {"name": "摄魂夺魄", "short": "摄魂", "desc": "每级：魂道攻速 +9%；击杀回复魂魄底蕴并射出魂道追矢。", "stats": {}, "dao_mods": {"path_aspd_pct": 0.09}, "proc": "proc_soul_harvest"},
		"m2": {"name": "幽魂无碍", "short": "无碍", "desc": "每级：魂道冲突减免 +12%，真元消耗 -9%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "essence_save_pct": 0.09}},
		"r2": {"name": "魂甲反噬", "short": "魂甲", "desc": "每级：生命再生 +2，受击震退并反伤近敌。", "stats": {"stat_hp_regeneration": 2}, "dao_mods": {}, "proc": "proc_hurt_counter"},
		"cap_a": {"name": "幽魂魔尊", "short": "魔尊", "desc": "【终极道果】魂道弹道 +1，每4击触发魂痕回响重创，全伤 +12%。", "stats": {"stat_percent_damage": 12}, "dao_mods": {"path_proj_add": 1}, "proc": "proc_mark_echo"},
		"cap_b": {"name": "亿人魂体", "short": "亿魂", "desc": "【终极道果】每12秒凝魂盾挡伤反震，最大生命 +20，吸血 +4%。", "stats": {"stat_max_hp": 20, "stat_lifesteal": 4}, "dao_mods": {}, "proc": "proc_guardian_aegis"},
	},
	"time": {
		"root": {"name": "光阴初悟", "short": "光阴", "desc": "宙道启源：攻速 +6%，闪避 +3%，杀招冷却 +6%。", "stats": {"stat_attack_speed": 6, "stat_dodge": 3}, "dao_mods": {"km_cd_rate": 0.06}},
		"l1": {"name": "瞬光疾影", "short": "瞬光", "desc": "每级：攻速 +8%，暴击 +4%，宙道伤害 +8%。", "stats": {"stat_attack_speed": 8, "stat_crit_chance": 4}, "dao_mods": {"path_dmg_pct": 0.08}},
		"m1": {"name": "宙痕长河", "short": "长河", "desc": "每级：宙道道痕增伤倍率 +24%，杀招冷却 +6%。", "stats": {}, "dao_mods": {"same_mark_bonus_pct": 0.24, "km_cd_rate": 0.06}},
		"r1": {"name": "时滞避锋", "short": "时滞", "desc": "每级：闪避 +5%，移速 +5%。", "stats": {"stat_dodge": 5, "stat_speed": 5}, "dao_mods": {}},
		"l2": {"name": "刹那回响", "short": "刹那", "desc": "每级：宙道暴伤 +20%；每4击触发光阴回响二次打击。", "stats": {}, "dao_mods": {"path_crit_dmg": 0.20}, "proc": "proc_mark_echo"},
		"m2": {"name": "顺流消隙", "short": "顺流", "desc": "每级：全局跨道冲突减免 +8%，真元消耗 -9%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "global_conflict_reduce": 0.08, "essence_save_pct": 0.09}},
		"r2": {"name": "岁月回春", "short": "回春", "desc": "每级：生命再生 +2，击杀回复真元与气血。", "stats": {"stat_hp_regeneration": 2}, "dao_mods": {}, "proc": "proc_kill_essence"},
		"cap_a": {"name": "光阴似箭", "short": "似箭", "desc": "【终极道果】每6秒入光阴加速（+20%攻速、杀招缩冷1.2秒），宙道弹道 +1。", "stats": {"stat_attack_speed": 10}, "dao_mods": {"path_proj_add": 1, "km_cd_rate": 0.14}, "proc": "proc_time_haste"},
		"cap_b": {"name": "春秋不灭", "short": "春秋", "desc": "【终极道果】每12秒凝光阴护盾挡伤反震，闪避 +8%，全局冷却 +18%。", "stats": {"stat_dodge": 8}, "dao_mods": {"km_cd_rate": 0.18}, "proc": "proc_guardian_aegis"},
	},
	"space": {
		"root": {"name": "方寸初开", "short": "方寸", "desc": "宇道启源：射程 +22，闪避 +4%，宇道穿透 +1。", "stats": {"stat_range": 22, "stat_dodge": 4}, "dao_mods": {"path_pierce_add": 1}},
		"l1": {"name": "裂空远袭", "short": "裂空", "desc": "每级：远程伤害 +3，射程 +25，宇道暴击 +5%。", "stats": {"stat_ranged_damage": 3, "stat_range": 25}, "dao_mods": {"path_crit_add": 0.05}},
		"m1": {"name": "宇痕广袤", "short": "广袤", "desc": "每级：宇道道痕增伤倍率 +24%，宇道伤害 +7%。", "stats": {}, "dao_mods": {"same_mark_bonus_pct": 0.24, "path_dmg_pct": 0.07}},
		"r1": {"name": "缩地成寸", "short": "缩地", "desc": "每级：移速 +6%，闪避 +5%。", "stats": {"stat_speed": 6, "stat_dodge": 5}, "dao_mods": {}},
		"l2": {"name": "折跃连击", "short": "折跃", "desc": "每级：宇道穿透 +1；命中28%空间折跃连锁打击邻敌。", "stats": {}, "dao_mods": {"path_pierce_add": 1}, "proc": "proc_chain_arc"},
		"m2": {"name": "芥子纳须弥", "short": "芥子", "desc": "每级：全局跨道冲突减免 +8%，真元消耗 -8%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "global_conflict_reduce": 0.08, "essence_save_pct": 0.08}},
		"r2": {"name": "虚空震荡", "short": "震荡", "desc": "每级：护甲 +2，受击触发宇道空间震推。", "stats": {"stat_armor": 2}, "dao_mods": {}, "proc": "proc_hurt_counter"},
		"cap_a": {"name": "宇极破界", "short": "破界", "desc": "【终极道果】宇道弹道 +1、射程 +60、暴伤 +35%，暴击触发空间震爆。", "stats": {"stat_range": 60}, "dao_mods": {"path_proj_add": 1, "path_crit_dmg": 0.35}, "proc": "proc_crit_burst"},
		"cap_b": {"name": "万界共鸣", "short": "万界", "desc": "【终极道果】每有一条道痕≥10的流派便 +5% 全伤与 +1 护甲（最高+35%/+7）。", "stats": {"stat_dodge": 6}, "dao_mods": {"global_conflict_reduce": 0.12}, "proc": "proc_multi_harmony"},
	},
	"formation": {
		"root": {"name": "阵纹初立", "short": "阵纹", "desc": "阵道启源：工程 +3，护甲 +2，阵道伤害 +6%。", "stats": {"stat_engineering": 3, "stat_armor": 2}, "dao_mods": {"path_dmg_pct": 0.06}},
		"l1": {"name": "杀阵凌厉", "short": "杀阵", "desc": "每级：工程 +4，全伤 +5%，暴击 +3%。", "stats": {"stat_engineering": 4, "stat_percent_damage": 5, "stat_crit_chance": 3}, "dao_mods": {}},
		"m1": {"name": "阵痕相生", "short": "相生", "desc": "每级：阵道道痕增伤 +24%，全局冲突减免 +6%。", "stats": {}, "dao_mods": {"same_mark_bonus_pct": 0.24, "global_conflict_reduce": 0.06}},
		"r1": {"name": "困阵固守", "short": "困阵", "desc": "每级：护甲 +3，最大生命 +6。", "stats": {"stat_armor": 3, "stat_max_hp": 6}, "dao_mods": {}},
		"l2": {"name": "连环阵击", "short": "连环", "desc": "每级：工程 +4；每4击触发阵纹共鸣回响。", "stats": {"stat_engineering": 4}, "dao_mods": {"path_aspd_pct": 0.08}, "proc": "proc_mark_echo"},
		"m2": {"name": "百道入阵", "short": "百道", "desc": "每级：全局跨道冲突减免 +9%，真元消耗 -9%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "global_conflict_reduce": 0.09, "essence_save_pct": 0.09}},
		"r2": {"name": "反震大阵", "short": "反阵", "desc": "每级：生命再生 +2，受击触发阵波反推减速。", "stats": {"stat_hp_regeneration": 2}, "dao_mods": {}, "proc": "proc_hurt_counter"},
		"cap_a": {"name": "万道归一大阵", "short": "万道", "desc": "【终极道果】每有一条道痕≥10的流派 +5% 全伤与 +1 护甲，全局冲突再减 12%。", "stats": {"stat_engineering": 6}, "dao_mods": {"global_conflict_reduce": 0.12}, "proc": "proc_multi_harmony"},
		"cap_b": {"name": "玄武护山阵", "short": "护山", "desc": "【终极道果】每12秒凝阵盾挡伤反震，护甲 +6，杀招冷却 +16%。", "stats": {"stat_armor": 6}, "dao_mods": {"km_cd_rate": 0.16}, "proc": "proc_guardian_aegis"},
	},
	"rule": {
		"root": {"name": "律法初定", "short": "律定", "desc": "律道启源：全伤 +6%，护甲 +2，律道伤害 +6%。", "stats": {"stat_percent_damage": 6, "stat_armor": 2}, "dao_mods": {"path_dmg_pct": 0.06}},
		"l1": {"name": "铁律重判", "short": "重判", "desc": "每级：全伤 +6%，律道暴击 +5%，暴伤 +18%。", "stats": {"stat_percent_damage": 6}, "dao_mods": {"path_crit_add": 0.05, "path_crit_dmg": 0.18}},
		"m1": {"name": "律痕森严", "short": "森严", "desc": "每级：律道道痕增伤 +25%，护甲 +1。", "stats": {"stat_armor": 1}, "dao_mods": {"same_mark_bonus_pct": 0.25}},
		"r1": {"name": "守律免灾", "short": "免灾", "desc": "每级：护甲 +3，最大生命 +6，闪避 +3%。", "stats": {"stat_armor": 3, "stat_max_hp": 6, "stat_dodge": 3}, "dao_mods": {}},
		"l2": {"name": "循律回响", "short": "循律", "desc": "每级：律道攻速 +9%；每4击重演律道真伤回响。", "stats": {}, "dao_mods": {"path_aspd_pct": 0.09}, "proc": "proc_mark_echo"},
		"m2": {"name": "大律统御", "short": "统御", "desc": "每级：全局跨道冲突减免 +8%，真元消耗 -8%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "global_conflict_reduce": 0.08, "essence_save_pct": 0.08}},
		"r2": {"name": "律盾裁决", "short": "裁决", "desc": "每级：护甲 +2，受击爆发律道震荡波。", "stats": {"stat_armor": 2}, "dao_mods": {}, "proc": "proc_hurt_counter"},
		"cap_a": {"name": "天地大律", "short": "大律", "desc": "【终极道果】律道弹道 +1、全伤 +14%；暴击引发律法震爆横扫。", "stats": {"stat_percent_damage": 14}, "dao_mods": {"path_proj_add": 1}, "proc": "proc_crit_burst"},
		"cap_b": {"name": "万法归一律", "short": "归一", "desc": "【终极道果】每有一条道痕≥10的流派 +5% 全伤与 +1 护甲，每12秒获律盾。", "stats": {}, "dao_mods": {"global_conflict_reduce": 0.10}, "proc": "proc_multi_harmony"},
	},
	"luck": {
		"root": {"name": "气运初聚", "short": "气运", "desc": "运道启源：幸运 +12，暴击 +4%，收获 +5。", "stats": {"stat_luck": 12, "stat_crit_chance": 4, "stat_harvesting": 5}, "dao_mods": {}},
		"l1": {"name": "鸿运会心", "short": "鸿运", "desc": "每级：幸运 +10，暴击 +5%，运道暴伤 +20%。", "stats": {"stat_luck": 10, "stat_crit_chance": 5}, "dao_mods": {"path_crit_dmg": 0.20}},
		"m1": {"name": "运痕加身", "short": "运痕", "desc": "每级：运道道痕增伤 +25%，幸运 +12。", "stats": {"stat_luck": 12}, "dao_mods": {"same_mark_bonus_pct": 0.25}},
		"r1": {"name": "逢凶化吉", "short": "化吉", "desc": "每级：闪避 +5%，最大生命 +5，收获 +6。", "stats": {"stat_dodge": 5, "stat_max_hp": 5, "stat_harvesting": 6}, "dao_mods": {}},
		"l2": {"name": "劫财掠运", "short": "掠运", "desc": "每级：幸运 +12；击杀18%额外掉落2元石并短时提速。", "stats": {"stat_luck": 12}, "dao_mods": {}, "proc": "proc_gold_plunder"},
		"m2": {"name": "气运融通", "short": "融通", "desc": "每级：全局冲突减免 +8%，真元消耗 -8%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "global_conflict_reduce": 0.08, "essence_save_pct": 0.08}},
		"r2": {"name": "吉星高照", "short": "吉星", "desc": "每级：生命再生 +2，击杀回复真元与气血。", "stats": {"stat_hp_regeneration": 2}, "dao_mods": {}, "proc": "proc_kill_essence"},
		"cap_a": {"name": "齐天大运", "short": "齐天", "desc": "【终极道果】幸运 +30、暴击 +10%，暴击触发气运爆发冲击波。", "stats": {"stat_luck": 30, "stat_crit_chance": 10}, "dao_mods": {"path_crit_dmg": 0.30}, "proc": "proc_crit_burst"},
		"cap_b": {"name": "鸿运护道", "short": "护道", "desc": "【终极道果】每12秒凝气运金盾挡伤反震，闪避 +8%，收获 +15。", "stats": {"stat_dodge": 8, "stat_harvesting": 15}, "dao_mods": {}, "proc": "proc_guardian_aegis"},
	},
	"wood": {
		"root": {"name": "青木萌芽", "short": "萌芽", "desc": "木道启源：最大生命 +6，生命再生 +2，木道伤害 +6%。", "stats": {"stat_max_hp": 6, "stat_hp_regeneration": 2}, "dao_mods": {"path_dmg_pct": 0.06}},
		"l1": {"name": "飞叶穿林", "short": "飞叶", "desc": "每级：远程伤害 +3，木道穿透 +1，攻速 +6%。", "stats": {"stat_ranged_damage": 3, "stat_attack_speed": 6}, "dao_mods": {"path_pierce_add": 1}},
		"m1": {"name": "木痕常青", "short": "常青", "desc": "每级：木道道痕增伤 +24%，生命再生 +2。", "stats": {"stat_hp_regeneration": 2}, "dao_mods": {"same_mark_bonus_pct": 0.24}},
		"r1": {"name": "古木盘根", "short": "盘根", "desc": "每级：最大生命 +8，护甲 +2。", "stats": {"stat_max_hp": 8, "stat_armor": 2}, "dao_mods": {}},
		"l2": {"name": "荆棘毒藤", "short": "毒藤", "desc": "每级：木道攻速 +8%；攻击叠毒并对中毒敌额外 +20% 伤。", "stats": {}, "dao_mods": {"path_aspd_pct": 0.08}, "proc": "proc_poison_plague"},
		"m2": {"name": "生机调和", "short": "调和", "desc": "每级：木道冲突减免 +12%，真元消耗 -9%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "essence_save_pct": 0.09}},
		"r2": {"name": "枯木逢春", "short": "逢春", "desc": "每级：生命再生 +3；击杀汲取生机回复真元与生命。", "stats": {"stat_hp_regeneration": 3}, "dao_mods": {}, "proc": "proc_kill_essence"},
		"cap_a": {"name": "万木森罗", "short": "森罗", "desc": "【终极道果】木道弹道 +1，每4击触发青木回响齐射。", "stats": {"stat_attack_speed": 12}, "dao_mods": {"path_proj_add": 1}, "proc": "proc_mark_echo"},
		"cap_b": {"name": "不死青帝", "short": "青帝", "desc": "【终极道果】每12秒凝青木神盾挡伤反震，最大生命 +24，再生 +5。", "stats": {"stat_max_hp": 24, "stat_hp_regeneration": 5}, "dao_mods": {}, "proc": "proc_guardian_aegis"},
	},
	"water": {
		"root": {"name": "润水初流", "short": "润水", "desc": "水道启源：生命再生 +2，移速 +5%，水道伤害 +6%。", "stats": {"stat_hp_regeneration": 2, "stat_speed": 5}, "dao_mods": {"path_dmg_pct": 0.06}},
		"l1": {"name": "怒涛奔涌", "short": "怒涛", "desc": "每级：元素伤害 +3，水道攻速 +7%，射程 +20。", "stats": {"stat_elemental_damage": 3}, "dao_mods": {"path_aspd_pct": 0.07, "path_range_add": 20.0}},
		"m1": {"name": "水痕汇海", "short": "汇海", "desc": "每级：水道道痕增伤 +24%，真元消耗 -6%。", "stats": {}, "dao_mods": {"same_mark_bonus_pct": 0.24, "essence_save_pct": 0.06}},
		"r1": {"name": "柔水卸力", "short": "卸力", "desc": "每级：闪避 +4%，护甲 +2，最大生命 +5。", "stats": {"stat_dodge": 4, "stat_armor": 2, "stat_max_hp": 5}, "dao_mods": {}},
		"l2": {"name": "寒潮涌动", "short": "寒潮", "desc": "每级：水道穿透 +1；命中缓速敌怪并对其额外 +28% 浪击。", "stats": {}, "dao_mods": {"path_pierce_add": 1}, "proc": "proc_frost_shatter"},
		"m2": {"name": "上善若水", "short": "若水", "desc": "每级：水道冲突减免 +13%，真元消耗 -9%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.13, "essence_save_pct": 0.09}},
		"r2": {"name": "沧溟回元", "short": "回元", "desc": "每级：生命再生 +2；击杀回复真元与气血。", "stats": {"stat_hp_regeneration": 2}, "dao_mods": {}, "proc": "proc_kill_essence"},
		"cap_a": {"name": "四海倾覆", "short": "倾覆", "desc": "【终极道果】水道弹道 +1、攻速 +12%，暴击掀翻海啸震爆。", "stats": {"stat_attack_speed": 12}, "dao_mods": {"path_proj_add": 1}, "proc": "proc_crit_burst"},
		"cap_b": {"name": "江海无疆", "short": "无疆", "desc": "【终极道果】每12秒凝水幕神盾挡伤推敌，再生 +4，杀招冷却 +16%。", "stats": {"stat_hp_regeneration": 4}, "dao_mods": {"km_cd_rate": 0.16}, "proc": "proc_guardian_aegis"},
	},
	"earth": {
		"root": {"name": "厚土载物", "short": "厚土", "desc": "土道启源：护甲 +3，最大生命 +6，土道伤害 +6%。", "stats": {"stat_armor": 3, "stat_max_hp": 6}, "dao_mods": {"path_dmg_pct": 0.06}},
		"l1": {"name": "崩岩重击", "short": "崩岩", "desc": "每级：近战伤害 +3，全伤 +5%，护甲 +2。", "stats": {"stat_melee_damage": 3, "stat_percent_damage": 5, "stat_armor": 2}, "dao_mods": {}},
		"m1": {"name": "土痕镇岳", "short": "镇岳", "desc": "每级：土道道痕增伤 +25%，护甲 +2。", "stats": {"stat_armor": 2}, "dao_mods": {"same_mark_bonus_pct": 0.25}},
		"r1": {"name": "磐石金身", "short": "磐石", "desc": "每级：护甲 +3，最大生命 +8，再生 +1。", "stats": {"stat_armor": 3, "stat_max_hp": 8, "stat_hp_regeneration": 1}, "dao_mods": {}},
		"l2": {"name": "地裂回震", "short": "地裂", "desc": "每级：土道伤害 +10%；每4击引发大地回响重创。", "stats": {}, "dao_mods": {"path_dmg_pct": 0.10}, "proc": "proc_mark_echo"},
		"m2": {"name": "坤土包容", "short": "包容", "desc": "每级：土道冲突减免 +13%，真元消耗 -8%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.13, "essence_save_pct": 0.08}},
		"r2": {"name": "山岳反震", "short": "反震", "desc": "每级：护甲 +2；受击震裂地面减速并重创近敌。", "stats": {"stat_armor": 2}, "dao_mods": {}, "proc": "proc_hurt_counter"},
		"cap_a": {"name": "泰山压顶", "short": "压顶", "desc": "【终极道果】土道暴伤 +35%、近战 +8，暴击引发地震震爆。", "stats": {"stat_melee_damage": 8}, "dao_mods": {"path_crit_dmg": 0.35}, "proc": "proc_crit_burst"},
		"cap_b": {"name": "不动神山", "short": "神山", "desc": "【终极道果】每12秒获厚土神盾挡伤反震，护甲 +8，最大生命 +22。", "stats": {"stat_armor": 8, "stat_max_hp": 22}, "dao_mods": {}, "proc": "proc_guardian_aegis"},
	},
	"blade": {
		"root": {"name": "刀意初成", "short": "刀意", "desc": "刀道启源：近战伤害 +3，暴击 +4%，刀道伤害 +7%。", "stats": {"stat_melee_damage": 3, "stat_crit_chance": 4}, "dao_mods": {"path_dmg_pct": 0.07}},
		"l1": {"name": "狂刀斩浪", "short": "狂刀", "desc": "每级：近战伤害 +4，刀道暴伤 +22%，攻速 +6%。", "stats": {"stat_melee_damage": 4, "stat_attack_speed": 6}, "dao_mods": {"path_crit_dmg": 0.22}},
		"m1": {"name": "刀痕破障", "short": "破障", "desc": "每级：刀道道痕增伤 +25%，暴击 +3%。", "stats": {"stat_crit_chance": 3}, "dao_mods": {"same_mark_bonus_pct": 0.25}},
		"r1": {"name": "刀步腾挪", "short": "刀步", "desc": "每级：移速 +5%，吸血 +2%，最大生命 +5。", "stats": {"stat_speed": 5, "stat_lifesteal": 2, "stat_max_hp": 5}, "dao_mods": {}},
		"l2": {"name": "血刀连斩", "short": "连斩", "desc": "每级：刀道穿透 +1；命中附带流血且残血愈战愈凶。", "stats": {}, "dao_mods": {"path_pierce_add": 1}, "proc": "proc_bleed_frenzy"},
		"m2": {"name": "霸刀无碍", "short": "霸刀", "desc": "每级：刀道冲突减免 +12%，真元消耗 -8%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "essence_save_pct": 0.08}},
		"r2": {"name": "刀罡护身", "short": "刀罡", "desc": "每级：护甲 +2，受击挥斩刀罡反震周身。", "stats": {"stat_armor": 2}, "dao_mods": {}, "proc": "proc_hurt_counter"},
		"cap_a": {"name": "绝世魔刀", "short": "魔刀", "desc": "【终极道果】刀道暴伤 +45%、暴击 +8%，暴击爆发全向刀芒震爆。", "stats": {"stat_crit_chance": 8}, "dao_mods": {"path_crit_dmg": 0.45}, "proc": "proc_crit_burst"},
		"cap_b": {"name": "一刀断魂", "short": "断魂", "desc": "【终极道果】刀道攻速 +18%，每4击触发重刀回响；击杀回真元。", "stats": {"stat_attack_speed": 18}, "dao_mods": {"path_dmg_pct": 0.15}, "proc": "proc_mark_echo"},
	},
	"bone": {
		"root": {"name": "白骨生锋", "short": "骨锋", "desc": "骨道启源：护甲 +2，近战伤害 +3，骨道伤害 +6%。", "stats": {"stat_armor": 2, "stat_melee_damage": 3}, "dao_mods": {"path_dmg_pct": 0.06}},
		"l1": {"name": "骨矛穿甲", "short": "骨矛", "desc": "每级：近战伤害 +3，骨道穿透 +1，暴击 +4%。", "stats": {"stat_melee_damage": 3, "stat_crit_chance": 4}, "dao_mods": {"path_pierce_add": 1}},
		"m1": {"name": "骨痕凝铠", "short": "骨铠", "desc": "每级：骨道道痕增伤 +24%，护甲 +2。", "stats": {"stat_armor": 2}, "dao_mods": {"same_mark_bonus_pct": 0.24}},
		"r1": {"name": "白骨护躯", "short": "护躯", "desc": "每级：护甲 +3，最大生命 +7。", "stats": {"stat_armor": 3, "stat_max_hp": 7}, "dao_mods": {}},
		"l2": {"name": "碎骨连击", "short": "碎骨", "desc": "每级：骨道攻速 +9%；每4击激发骨刺回响重创。", "stats": {}, "dao_mods": {"path_aspd_pct": 0.09}, "proc": "proc_mark_echo"},
		"m2": {"name": "枯骨融道", "short": "融道", "desc": "每级：骨道冲突减免 +12%，真元消耗 -8%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "essence_save_pct": 0.08}},
		"r2": {"name": "骨刺反噬", "short": "骨刺", "desc": "每级：护甲 +2；受击向周身爆射反震骨波。", "stats": {"stat_armor": 2}, "dao_mods": {}, "proc": "proc_hurt_counter"},
		"cap_a": {"name": "白骨轮回枪", "short": "骨枪", "desc": "【终极道果】骨道弹道 +1、穿透 +1，暴击触发碎骨爆裂。", "stats": {"stat_melee_damage": 6}, "dao_mods": {"path_proj_add": 1, "path_pierce_add": 1}, "proc": "proc_crit_burst"},
		"cap_b": {"name": "白骨不灭身", "short": "骨身", "desc": "【终极道果】每12秒凝白骨神盾挡伤反震，护甲 +7，吸血 +4%。", "stats": {"stat_armor": 7, "stat_lifesteal": 4}, "dao_mods": {}, "proc": "proc_guardian_aegis"},
	},
	"refinement": {
		"root": {"name": "炉火初旺", "short": "炉火", "desc": "炼道启源：收获 +8，幸运 +8，全伤 +4%。", "stats": {"stat_harvesting": 8, "stat_luck": 8, "stat_percent_damage": 4}, "dao_mods": {}},
		"l1": {"name": "炼器淬锋", "short": "淬锋", "desc": "每级：全伤 +6%，攻速 +6%，暴击 +3%。", "stats": {"stat_percent_damage": 6, "stat_attack_speed": 6, "stat_crit_chance": 3}, "dao_mods": {}},
		"m1": {"name": "炼痕凝粹", "short": "凝粹", "desc": "每级：炼道道痕增伤 +25%，收获 +8。", "stats": {"stat_harvesting": 8}, "dao_mods": {"same_mark_bonus_pct": 0.25}},
		"r1": {"name": "温蛊护身", "short": "温蛊", "desc": "每级：护甲 +2，最大生命 +6，幸运 +6。", "stats": {"stat_armor": 2, "stat_max_hp": 6, "stat_luck": 6}, "dao_mods": {}},
		"l2": {"name": "点石成金", "short": "点金", "desc": "每级：收获 +10；击杀18%额外掉落2元石并提速。", "stats": {"stat_harvesting": 10}, "dao_mods": {}, "proc": "proc_gold_plunder"},
		"m2": {"name": "百炼融道", "short": "百炼", "desc": "每级：全局跨道冲突减免 +9%，真元消耗 -9%。", "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "global_conflict_reduce": 0.09, "essence_save_pct": 0.09}},
		"r2": {"name": "丹炉回春", "short": "回春", "desc": "每级：生命再生 +2；击杀回真元与气血。", "stats": {"stat_hp_regeneration": 2}, "dao_mods": {}, "proc": "proc_kill_essence"},
		"cap_a": {"name": "万蛊炼天炉", "short": "炼天", "desc": "【终极道果】每有一条道痕≥10的流派 +5% 全伤与 +1 护甲，全局冲突再减 12%。", "stats": {"stat_luck": 15}, "dao_mods": {"global_conflict_reduce": 0.12}, "proc": "proc_multi_harmony"},
		"cap_b": {"name": "准大宗师火候", "short": "宗师", "desc": "【终极道果】每6秒触发炼火加速（+20%攻速、杀招缩冷1.2秒），收获 +18。", "stats": {"stat_harvesting": 18}, "dao_mods": {"km_cd_rate": 0.16}, "proc": "proc_time_haste"},
	},
}


static func earned_points_for_marks(mark_val: int) -> int:
	var pts := 0
	for th in POINT_THRESHOLDS:
		if mark_val >= th:
			pts += 1
		else:
			break
	return pts


static func next_point_marks(mark_val: int) -> int:
	for th in POINT_THRESHOLDS:
		if mark_val < th:
			return th
	return 0


static func spent_points(talents: Dictionary, path_id: String) -> int:
	var pt: Dictionary = talents.get(path_id, {})
	var total := 0
	for k in pt.keys():
		total += maxi(0, int(pt[k]))
	return total


static func available_points(marks: Dictionary, talents: Dictionary, path_id: String) -> int:
	var earned := earned_points_for_marks(int(marks.get(path_id, 0)))
	var spent := spent_points(talents, path_id)
	return maxi(0, earned - spent)


static func total_available_points(marks: Dictionary, talents: Dictionary, all_paths: Array) -> int:
	var total := 0
	for p in all_paths:
		total += available_points(marks, talents, str(p))
	return total


static func total_spent_points(talents: Dictionary) -> int:
	var total := 0
	for p in talents.keys():
		total += spent_points(talents, str(p))
	return total


static func node_rank(talents: Dictionary, path_id: String, node_id: String) -> int:
	var pt: Dictionary = talents.get(path_id, {})
	return maxi(0, int(pt.get(node_id, 0)))


static func _family_of_path(path_id: String, paths_def: Dictionary) -> String:
	var groups: Dictionary = paths_def.get("groups", {})
	for gkey in groups.keys():
		var members: Array = groups[gkey]
		if members.has(path_id):
			return str(gkey)
	return "nature_mystic"


static func _path_short_char(pname: String) -> String:
	var s := pname.trim_suffix("道")
	if s.length() > 2:
		return s.substr(0, 2)
	return s if s != "" else "道"


static func get_tree(path_id: String, paths_def: Dictionary) -> Dictionary:
	var pname := str((paths_def.get("names", {}) as Dictionary).get(path_id, path_id))
	var pc := _path_short_char(pname)
	var syn: Dictionary = (paths_def.get("synergy", {}) as Dictionary).get(path_id, {})
	var fam := _family_of_path(path_id, paths_def)

	# Extract primary & secondary synergy stats of this path for family-generated trees
	var syn_keys: Array[String] = []
	for k in syn.keys():
		if str(k) != "color":
			syn_keys.append(str(k))
	var s1 := syn_keys[0] if syn_keys.size() >= 1 else "stat_percent_damage"
	var s2 := syn_keys[1] if syn_keys.size() >= 2 else "stat_max_hp"
	var v1 := maxi(2, int(syn.get(s1, 3)))
	var v2 := maxi(2, int(syn.get(s2, 3)))

	var raw_nodes: Dictionary = {}
	if CUSTOM_TREES.has(path_id):
		raw_nodes = CUSTOM_TREES[path_id]
	else:
		raw_nodes = _build_family_tree(pname, pc, fam, s1, v1, s2, v2)

	var out := {}
	for nid in NODE_ORDER:
		var meta: Dictionary = NODE_META[nid]
		var nd: Dictionary = raw_nodes.get(nid, {})
		out[nid] = {
			"id": nid,
			"name": str(nd.get("name", nid)),
			"short": str(nd.get("short", str(nd.get("name", nid)).substr(0, 2))),
			"desc": str(nd.get("desc", "")),
			"pos": meta["pos"],
			"tier": int(meta["tier"]),
			"tier_label": str(meta["tier_label"]),
			"max_rank": int(meta["max_rank"]),
			"prereq_any": (meta["prereq_any"] as Array).duplicate(),
			"exclusive": str(meta["exclusive"]),
			"stats": (nd.get("stats", {}) as Dictionary).duplicate(),
			"dao_mods": (nd.get("dao_mods", {}) as Dictionary).duplicate(),
			"proc": str(nd.get("proc", "")),
		}
	return out


static func _build_family_tree(pname: String, pc: String, fam: String, s1: String, v1: int, s2: String, v2: int) -> Dictionary:
	var st1 := {s1: v1}
	var st2 := {s2: v2}
	var st_both := {s1: v1, s2: v2}
	match fam:
		"combat_weapons":
			return {
				"root": {"name": "%s初印" % pc, "short": "%s印" % pc, "desc": "%s根基初成：增强本流派核心属性，%s武器伤害 +6%%。" % [pname, pname], "stats": st_both, "dao_mods": {"path_dmg_pct": 0.06}},
				"l1": {"name": "%s锋刃" % pc, "short": "锋刃", "desc": "每级：%s暴击 +5%%、暴伤 +18%%，并强化攻伐属性。" % pname, "stats": st1, "dao_mods": {"path_crit_add": 0.05, "path_crit_dmg": 0.18}},
				"m1": {"name": "%s痕涌" % pc, "short": "痕涌", "desc": "每级：%s道痕增伤倍率额外 +24%%，全伤 +4%%。" % pname, "stats": {"stat_percent_damage": 4}, "dao_mods": {"same_mark_bonus_pct": 0.24}},
				"r1": {"name": "%s战躯" % pc, "short": "战躯", "desc": "每级：最大生命 +6，护甲 +2，提升近身缠斗耐力。", "stats": {"stat_max_hp": 6, "stat_armor": 2}, "dao_mods": {}},
				"l2": {"name": "%s连杀" % pc, "short": "连杀", "desc": "每级：%s攻速 +9%%、穿透 +1；每4击触发%s道痕回响。" % [pname, pname], "stats": {}, "dao_mods": {"path_aspd_pct": 0.09, "path_pierce_add": 1}, "proc": "proc_mark_echo"},
				"m2": {"name": "%s破障" % pc, "short": "破障", "desc": "每级：%s跨道冲突减免 +12%%，真元消耗 -8%%。" % pname, "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "essence_save_pct": 0.08}},
				"r2": {"name": "%s反震" % pc, "short": "反震", "desc": "每级：生命再生 +2；受击爆发%s气浪反震减速敌群。" % pname, "stats": {"stat_hp_regeneration": 2}, "dao_mods": {}, "proc": "proc_hurt_counter"},
				"cap_a": {"name": "%s绝杀道果" % pc, "short": "绝杀", "desc": "【终极道果】%s弹道 +1、暴伤 +35%%；暴击引发%s爆裂震荡波。" % [pname, pname], "stats": st1, "dao_mods": {"path_proj_add": 1, "path_crit_dmg": 0.35}, "proc": "proc_crit_burst"},
				"cap_b": {"name": "%s战神道果" % pc, "short": "战神", "desc": "【终极道果】每12秒凝%s护盾挡伤反震，最大生命 +18，吸血 +4%%。" % pname, "stats": {"stat_max_hp": 18, "stat_lifesteal": 4}, "dao_mods": {}, "proc": "proc_guardian_aegis"},
			}
		"supreme_laws":
			return {
				"root": {"name": "%s法印" % pc, "short": "法印", "desc": "%s法则初悟：提升本流派主属性，全局冲突减免 +5%%。" % pname, "stats": st_both, "dao_mods": {"global_conflict_reduce": 0.05}},
				"l1": {"name": "%s神威" % pc, "short": "神威", "desc": "每级：%s伤害 +9%%，暴击 +4%%，杀招冷却 +5%%。" % pname, "stats": st1, "dao_mods": {"path_dmg_pct": 0.09, "path_crit_add": 0.04, "km_cd_rate": 0.05}},
				"m1": {"name": "%s道衍" % pc, "short": "道衍", "desc": "每级：%s道痕增伤倍率 +25%%，全局跨道冲突减免 +6%%。" % pname, "stats": {}, "dao_mods": {"same_mark_bonus_pct": 0.25, "global_conflict_reduce": 0.06}},
				"r1": {"name": "%s御劫" % pc, "short": "御劫", "desc": "每级：护甲 +2，闪避 +4%%，强化本流派副属性。", "stats": {"stat_armor": 2, "stat_dodge": 4}, "dao_mods": {}},
				"l2": {"name": "%s律动" % pc, "short": "律动", "desc": "每级：%s攻速 +8%%；每4击引发%s法则回响二次打击。" % [pname, pname], "stats": {}, "dao_mods": {"path_aspd_pct": 0.08}, "proc": "proc_mark_echo"},
				"m2": {"name": "%s融天" % pc, "short": "融天", "desc": "每级：全局跨道冲突减免 +9%%，真元消耗 -9%%。" % [], "stats": {}, "dao_mods": {"conflict_reduce": 0.14, "global_conflict_reduce": 0.09, "essence_save_pct": 0.09}},
				"r2": {"name": "%s生息" % pc, "short": "生息", "desc": "每级：生命再生 +2；击杀回复真元与气血。", "stats": {"stat_hp_regeneration": 2}, "dao_mods": {}, "proc": "proc_kill_essence"},
				"cap_a": {"name": "%s至高法则" % pc, "short": "至高", "desc": "【终极道果】每有一条道痕≥10的流派 +5%% 全伤与 +1 护甲，全局冲突再减 12%%。" % [], "stats": st1, "dao_mods": {"global_conflict_reduce": 0.12}, "proc": "proc_multi_harmony"},
				"cap_b": {"name": "%s天命护道" % pc, "short": "天命", "desc": "【终极道果】每6秒入法流加速（+20%%攻速、杀招缩冷1.2秒），杀招冷却 +16%%。" % [], "stats": st2, "dao_mods": {"km_cd_rate": 0.16}, "proc": "proc_time_haste"},
			}
		"craft_command":
			return {
				"root": {"name": "%s百艺印" % pc, "short": "百艺", "desc": "%s造诣初通：提升本道核心属性，收获 +6，%s伤害 +6%%。" % [pname, pname], "stats": {"stat_harvesting": 6, s1: v1}, "dao_mods": {"path_dmg_pct": 0.06}},
				"l1": {"name": "%s巧攻" % pc, "short": "巧攻", "desc": "每级：%s攻速 +8%%，暴击 +4%%，增强本道主属性。" % pname, "stats": st1, "dao_mods": {"path_aspd_pct": 0.08, "path_crit_add": 0.04}},
				"m1": {"name": "%s痕蕴" % pc, "short": "痕蕴", "desc": "每级：%s道痕增伤倍率 +24%%，收获 +6。" % pname, "stats": {"stat_harvesting": 6}, "dao_mods": {"same_mark_bonus_pct": 0.24}},
				"r1": {"name": "%s养生" % pc, "short": "养生", "desc": "每级：最大生命 +6，生命再生 +2，护甲 +1。", "stats": {"stat_max_hp": 6, "stat_hp_regeneration": 2, "stat_armor": 1}, "dao_mods": {}},
				"l2": {"name": "%s掠获" % pc, "short": "掠获", "desc": "每级：幸运 +8；击杀18%%额外掉落2元石并提速。" % [], "stats": {"stat_luck": 8}, "dao_mods": {}, "proc": "proc_gold_plunder"},
				"m2": {"name": "%s兼修" % pc, "short": "兼修", "desc": "每级：全局跨道冲突减免 +8%%，真元消耗 -9%%。" % [], "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "global_conflict_reduce": 0.08, "essence_save_pct": 0.09}},
				"r2": {"name": "%s反哺" % pc, "short": "反哺", "desc": "每级：护甲 +2；击杀回复真元与气血。" % [], "stats": {"stat_armor": 2}, "dao_mods": {}, "proc": "proc_kill_essence"},
				"cap_a": {"name": "%s大宗师果" % pc, "short": "宗师", "desc": "【终极道果】每有一条道痕≥10的流派 +5%% 全伤与 +1 护甲，%s弹道 +1。" % pname, "stats": {"stat_harvesting": 12}, "dao_mods": {"path_proj_add": 1, "global_conflict_reduce": 0.10}, "proc": "proc_multi_harmony"},
				"cap_b": {"name": "%s神工护体" % pc, "short": "神工", "desc": "【终极道果】每12秒凝护盾挡伤反震，最大生命 +16，杀招冷却 +16%%。" % [], "stats": {"stat_max_hp": 16}, "dao_mods": {"km_cd_rate": 0.16}, "proc": "proc_guardian_aegis"},
			}
		_: # nature_mystic (五行幽微)
			return {
				"root": {"name": "%s灵印" % pc, "short": "%s灵" % pc, "desc": "%s灵韵初通：增强本道核心属性，%s武器伤害 +6%%。" % [pname, pname], "stats": st_both, "dao_mods": {"path_dmg_pct": 0.06}},
				"l1": {"name": "%s破灵" % pc, "short": "破灵", "desc": "每级：%s暴击 +5%%、射程 +20，强化本道主属性。" % pname, "stats": st1, "dao_mods": {"path_crit_add": 0.05, "path_range_add": 20.0}},
				"m1": {"name": "%s痕盈" % pc, "short": "痕盈", "desc": "每级：%s道痕增伤倍率 +24%%，元素伤害 +2。" % pname, "stats": {"stat_elemental_damage": 2}, "dao_mods": {"same_mark_bonus_pct": 0.24}},
				"r1": {"name": "%s灵身" % pc, "short": "灵身", "desc": "每级：闪避 +4%%，移速 +4%%，最大生命 +4。" % [], "stats": {"stat_dodge": 4, "stat_speed": 4, "stat_max_hp": 4}, "dao_mods": {}},
				"l2": {"name": "%s链灵" % pc, "short": "链灵", "desc": "每级：%s穿透 +1；命中28%%连锁折跃打击邻近敌怪。" % pname, "stats": {}, "dao_mods": {"path_pierce_add": 1}, "proc": "proc_chain_arc"},
				"m2": {"name": "%s无碍" % pc, "short": "无碍", "desc": "每级：%s跨道冲突减免 +12%%，真元消耗 -9%%。" % pname, "stats": {}, "dao_mods": {"conflict_reduce": 0.12, "essence_save_pct": 0.09}},
				"r2": {"name": "%s玄护" % pc, "short": "玄护", "desc": "每级：生命再生 +2；受击释放%s灵波反推减速。" % pname, "stats": {"stat_hp_regeneration": 2}, "dao_mods": {}, "proc": "proc_hurt_counter"},
				"cap_a": {"name": "%s幽微极境" % pc, "short": "极境", "desc": "【终极道果】%s弹道 +1、暴伤 +35%%；暴击触发%s灵韵震爆。" % [pname, pname], "stats": st1, "dao_mods": {"path_proj_add": 1, "path_crit_dmg": 0.35}, "proc": "proc_crit_burst"},
				"cap_b": {"name": "%s天人合一" % pc, "short": "合一", "desc": "【终极道果】每12秒凝%s灵盾挡伤反震，闪避 +7%%，杀招冷却 +15%%。" % pname, "stats": {"stat_dodge": 7}, "dao_mods": {"km_cd_rate": 0.15}, "proc": "proc_guardian_aegis"},
			}


static func can_upgrade(marks: Dictionary, talents: Dictionary, path_id: String, node_id: String) -> Dictionary:
	if not NODE_META.has(node_id):
		return {"ok": false, "state": "invalid", "reason": "未知天赋节点", "rank": 0, "max_rank": 1}
	var meta: Dictionary = NODE_META[node_id]
	var cur := node_rank(talents, path_id, node_id)
	var max_r := int(meta["max_rank"])
	if cur >= max_r:
		return {"ok": false, "state": "maxed", "reason": "已修至圆满", "rank": cur, "max_rank": max_r}

	var excl := str(meta["exclusive"])
	if excl != "" and node_rank(talents, path_id, excl) > 0:
		return {"ok": false, "state": "locked_excl", "reason": "已择另一终极道果（洗点可重选）", "rank": cur, "max_rank": max_r}

	var prereqs: Array = meta["prereq_any"]
	if not prereqs.is_empty():
		var met := false
		for pre in prereqs:
			if node_rank(talents, path_id, str(pre)) > 0:
				met = true
				break
		if not met:
			return {"ok": false, "state": "locked_prereq", "reason": "需先点亮前置连线节点", "rank": cur, "max_rank": max_r}

	var avail := available_points(marks, talents, path_id)
	if avail <= 0:
		var m_val := int(marks.get(path_id, 0))
		var nxt := next_point_marks(m_val)
		var msg := "道痕点已用尽（需 %d 道痕获下一点）" % nxt if nxt > 0 else "本道天赋点已全部分配"
		return {"ok": false, "state": "no_points", "reason": msg, "rank": cur, "max_rank": max_r}

	return {"ok": true, "state": "available", "reason": "可点亮（消耗 1 悟道点）", "rank": cur, "max_rank": max_r}


static func upgrade_node(marks: Dictionary, talents: Dictionary, path_id: String, node_id: String) -> Dictionary:
	var chk := can_upgrade(marks, talents, path_id, node_id)
	if not bool(chk["ok"]):
		return chk
	if not talents.has(path_id) or not (talents[path_id] is Dictionary):
		talents[path_id] = {}
	var pt: Dictionary = talents[path_id]
	var next_r := int(chk["rank"]) + 1
	pt[node_id] = next_r
	talents[path_id] = pt
	return {"ok": true, "rank": next_r, "max_rank": int(chk["max_rank"]), "path": path_id, "node": node_id}


static func reset_path(talents: Dictionary, path_id: String) -> int:
	var refunded := spent_points(talents, path_id)
	talents.erase(path_id)
	return refunded


static func reconcile_path(marks: Dictionary, talents: Dictionary, path_id: String) -> bool:
	var earned := earned_points_for_marks(int(marks.get(path_id, 0)))
	var spent := spent_points(talents, path_id)
	if spent > earned:
		talents.erase(path_id)
		return true
	return false


static func aggregate_stats(talents: Dictionary, paths_def: Dictionary) -> Dictionary:
	var out := {}
	for p_key in talents.keys():
		var path_id := str(p_key)
		var pt: Dictionary = talents[p_key]
		if pt.is_empty():
			continue
		var tree := get_tree(path_id, paths_def)
		for nid in pt.keys():
			var rk := int(pt[nid])
			if rk <= 0 or not tree.has(nid):
				continue
			var st: Dictionary = (tree[nid] as Dictionary).get("stats", {})
			for sk in st.keys():
				out[str(sk)] = int(out.get(str(sk), 0)) + int(st[sk]) * rk
	return out


static func aggregate_path_mods(talents: Dictionary, path_id: String, paths_def: Dictionary) -> Dictionary:
	var out := {
		"same_mark_bonus_pct": 0.0,
		"conflict_reduce": 0.0,
		"path_dmg_pct": 0.0,
		"path_aspd_pct": 0.0,
		"path_crit_add": 0.0,
		"path_crit_dmg": 0.0,
		"path_range_add": 0.0,
		"path_pierce_add": 0,
		"path_proj_add": 0,
		"essence_save_pct": 0.0,
		"km_cd_rate": 0.0,
	}
	var pt: Dictionary = talents.get(path_id, {})
	if pt.is_empty():
		return out
	var tree := get_tree(path_id, paths_def)
	for nid in pt.keys():
		var rk := int(pt[nid])
		if rk <= 0 or not tree.has(nid):
			continue
		var dm: Dictionary = (tree[nid] as Dictionary).get("dao_mods", {})
		for k in dm.keys():
			var ks := str(k)
			if ks == "path_pierce_add" or ks == "path_proj_add":
				out[ks] = int(out.get(ks, 0)) + int(dm[k]) * rk
			elif out.has(ks):
				out[ks] = float(out[ks]) + float(dm[k]) * float(rk)
	return out


static func aggregate_global_mods(talents: Dictionary, paths_def: Dictionary) -> Dictionary:
	var out := {
		"global_conflict_reduce": 0.0,
		"km_cd_rate": 0.0,
		"procs": {},
	}
	var procs: Dictionary = out["procs"]
	for p_key in talents.keys():
		var path_id := str(p_key)
		var pt: Dictionary = talents[p_key]
		if pt.is_empty():
			continue
		var tree := get_tree(path_id, paths_def)
		for nid in pt.keys():
			var rk := int(pt[nid])
			if rk <= 0 or not tree.has(nid):
				continue
			var nd: Dictionary = tree[nid]
			var dm: Dictionary = nd.get("dao_mods", {})
			out["global_conflict_reduce"] = float(out["global_conflict_reduce"]) + float(dm.get("global_conflict_reduce", 0.0)) * float(rk)
			out["km_cd_rate"] = float(out["km_cd_rate"]) + float(dm.get("km_cd_rate", 0.0)) * float(rk)
			var pr := str(nd.get("proc", ""))
			if pr != "":
				if not procs.has(pr):
					procs[pr] = {"rank": 0, "paths": []}
				var entry: Dictionary = procs[pr]
				entry["rank"] = int(entry["rank"]) + rk
				var plist: Array = entry["paths"]
				if not plist.has(path_id):
					plist.append(path_id)
	return out


static func _proc_matches_path(entry: Dictionary, weapon_path: String, main_path: String) -> String:
	var plist: Array = entry.get("paths", [])
	if plist.is_empty():
		return ""
	if weapon_path != "" and plist.has(weapon_path):
		return weapon_path
	if main_path != "" and plist.has(main_path):
		return main_path
	return str(plist[0])


static func tick_talent_procs(sim: Object, dt: float, step: float) -> void:
	var run: Object = sim.run
	if run.dao_talents.is_empty():
		return
	var gmods := aggregate_global_mods(run.dao_talents, run.defs.paths)
	var procs: Dictionary = gmods["procs"]
	if procs.is_empty():
		return
	var rt: Dictionary = sim.trait_state
	var tmp: Dictionary = sim.trait_temp_stats

	# proc_multi_harmony: +5% dmg & +1 armor per path with marks >= 10 (cap +35% / +7)
	if procs.has("proc_multi_harmony"):
		var cnt := 0
		for pk in run.marks.keys():
			if int(run.marks[pk]) >= 10:
				cnt += 1
		var capped := mini(7, cnt)
		if capped > 0:
			tmp["stat_percent_damage"] = int(tmp.get("stat_percent_damage", 0)) + capped * 5
			tmp["stat_armor"] = int(tmp.get("stat_armor", 0)) + capped

	# proc_bleed_frenzy: below 60% HP gain +22% dmg & +6% lifesteal
	if procs.has("proc_bleed_frenzy"):
		var mhp := maxf(1.0, float(sim.cached_stats.get("max_hp", 15)))
		if sim.hp / mhp < 0.60:
			tmp["stat_percent_damage"] = int(tmp.get("stat_percent_damage", 0)) + 22
			tmp["stat_lifesteal"] = int(tmp.get("stat_lifesteal", 0)) + 6

	# proc_time_haste: every 6s enter 2.5s haste (+20% aspd, -1.2s KM cooldowns)
	if procs.has("proc_time_haste"):
		var acc := float(rt.get("tal_haste_cd", 0.0)) + step
		if acc >= 6.0:
			acc -= 6.0
			rt["tal_haste_t"] = 2.5
			sim._spawn_ring(sim.player_pos, 64.0, Color("b4e7ff"), 0.45)
			for km_k in run.km_cooldowns.keys():
				run.km_cooldowns[km_k] = maxf(0.0, float(run.km_cooldowns[km_k]) - 1.2)
		rt["tal_haste_cd"] = acc
		if float(rt.get("tal_haste_t", 0.0)) > 0.0:
			rt["tal_haste_t"] = float(rt["tal_haste_t"]) - dt
			tmp["stat_attack_speed"] = int(tmp.get("stat_attack_speed", 0)) + 20

	# proc_guardian_aegis: every 12s grant 1 Dao Ward shield (max 1 stack)
	if procs.has("proc_guardian_aegis"):
		if int(rt.get("talent_aegis", 0)) <= 0:
			var a_acc := float(rt.get("tal_aegis_cd", 11.5)) + step
			if a_acc >= 12.0:
				a_acc = 0.0
				rt["talent_aegis"] = 1
				var ap := str((procs["proc_guardian_aegis"]["paths"] as Array)[0])
				rt["talent_aegis_path"] = ap
				sim._spawn_ring(sim.player_pos, 56.0, run.path_color(ap), 0.5)
			rt["tal_aegis_cd"] = a_acc

	# Temporary plunder haste buff
	if float(rt.get("tal_plunder_t", 0.0)) > 0.0:
		rt["tal_plunder_t"] = float(rt["tal_plunder_t"]) - dt
		tmp["stat_speed"] = int(tmp.get("stat_speed", 0)) + 15


static func on_hit_talent_procs(sim: Object, enemy: Dictionary, real_dmg: float, crit: bool, weapon_path: String) -> void:
	var run: Object = sim.run
	if run.dao_talents.is_empty() or weapon_path == "":
		return
	var gmods := aggregate_global_mods(run.dao_talents, run.defs.paths)
	var procs: Dictionary = gmods["procs"]
	if procs.is_empty():
		return
	var rt: Dictionary = sim.trait_state
	var main_p := str(run.cult.get("main_path", ""))
	var epos: Vector2 = enemy["pos"]

	if crit and procs.has("proc_crit_burst"):
		var dp := _proc_matches_path(procs["proc_crit_burst"], weapon_path, main_p)
		if dp != "":
			var mk := float(run.marks.get(dp, 0))
			sim._pulse_aoe(epos, 125.0, maxf(8.0, real_dmg * 0.45 + mk * 0.08), run.path_color(dp), dp, 55.0)

	if procs.has("proc_mark_echo"):
		var dp := _proc_matches_path(procs["proc_mark_echo"], weapon_path, main_p)
		if dp != "":
			var cnt := (int(rt.get("tal_echo_hits", 0)) + 1) % 4
			rt["tal_echo_hits"] = cnt
			if cnt == 0:
				var mk := float(run.marks.get(dp, 0))
				var echo_d := real_dmg * (0.35 + minf(0.45, mk / 600.0))
				sim._damage_enemy(enemy, echo_d, false, false, dp)
				sim._spawn_ring(epos, 48.0, run.path_color(dp), 0.25)

	if procs.has("proc_chain_arc") and run.rng.randf() < 0.28:
		var dp := _proc_matches_path(procs["proc_chain_arc"], weapon_path, main_p)
		var other: Dictionary = sim._nearest_enemy(epos, 175.0, int(enemy["uid"]))
		if dp != "" and not other.is_empty():
			sim._spawn_slash_ray(epos, other["pos"], run.path_color(dp), maxf(6.0, real_dmg * 0.55), dp, false)

	if procs.has("proc_bleed_frenzy"):
		sim.apply_bleed(enemy, maxf(4.0, real_dmg * 0.28))

	if procs.has("proc_frost_shatter"):
		var was_slowed := float(enemy.get("slow_t", 0.0)) > 0.0
		enemy["slow_t"] = maxf(float(enemy.get("slow_t", 0.0)), 2.0)
		enemy["slow_ratio"] = maxf(float(enemy.get("slow_ratio", 0.0)), 0.35)
		if was_slowed:
			var dp := _proc_matches_path(procs["proc_frost_shatter"], weapon_path, main_p)
			sim._damage_enemy(enemy, real_dmg * 0.28, false, false, dp)

	if procs.has("proc_burn_nova"):
		enemy["burn_t"] = maxf(float(enemy.get("burn_t", 0.0)), 3.0)
		enemy["burn_dmg"] = maxf(float(enemy.get("burn_dmg", 0.0)), maxf(4.0, real_dmg * 0.22))

	if procs.has("proc_poison_plague"):
		if int(enemy.get("poison_stacks", 0)) > 0:
			var dp := _proc_matches_path(procs["proc_poison_plague"], weapon_path, main_p)
			sim._damage_enemy(enemy, real_dmg * 0.20, false, false, dp)
		sim.apply_poison(enemy, maxf(3.0, real_dmg * 0.18))

	if procs.has("proc_moon_crescent"):
		var mc := (int(rt.get("tal_moon_hits", 0)) + 1) % 3
		rt["tal_moon_hits"] = mc
		if mc == 0:
			var mk := float(run.marks.get("moon", 0))
			sim._spawn_slash_ray(sim.player_pos, epos, run.path_color("moon"), maxf(10.0, real_dmg * 0.65 + mk * 0.10), "moon", false)

	if crit and procs.has("proc_sword_barrage"):
		var nxt: Dictionary = sim._nearest_enemy(epos, 240.0, int(enemy["uid"]))
		var tgt_pos: Vector2 = nxt["pos"] if not nxt.is_empty() else epos
		sim._spawn_slash_ray(sim.player_pos, tgt_pos, run.path_color("sword"), maxf(10.0, real_dmg * 0.70), "sword", false)


static func on_kill_talent_procs(sim: Object, enemy: Dictionary) -> void:
	var run: Object = sim.run
	if run.dao_talents.is_empty():
		return
	var gmods := aggregate_global_mods(run.dao_talents, run.defs.paths)
	var procs: Dictionary = gmods["procs"]
	if procs.is_empty():
		return
	var rt: Dictionary = sim.trait_state

	if procs.has("proc_kill_essence"):
		var rk := int(procs["proc_kill_essence"]["rank"])
		var cap := float(run.cult.get("zuida_zhenyuan", 440.0))
		run.cult["zhenyuan"] = minf(cap, float(run.cult.get("zhenyuan", 0.0)) + 3.0 + float(rk) * 2.0)
		if run.rng.randf() < 0.25:
			sim._heal_player(1)

	if procs.has("proc_burn_nova") and float(enemy.get("burn_t", 0.0)) > 0.0:
		var mk := float(run.marks.get("flame", 0))
		sim._pulse_aoe(enemy["pos"], 120.0, 16.0 + mk * 0.12 + float(sim.cached_stats.get("elemental_damage", 0)) * 0.7, run.path_color("flame"), "flame")

	if procs.has("proc_soul_harvest"):
		run.soul["value"] = float(run.soul.get("value", 10.0)) + 1.5
		var nxt: Dictionary = sim._nearest_enemy(enemy["pos"], 220.0)
		if not nxt.is_empty():
			sim._spawn_slash_ray(enemy["pos"], nxt["pos"], run.path_color("soul"), 14.0 + float(run.marks.get("soul", 0)) * 0.10, "soul", false)

	if procs.has("proc_gold_plunder"):
		var cap_g: int = 18 + int(run.wave) * 2
		if int(rt.get("tal_plunder_g", 0)) < cap_g and run.rng.randf() < 0.18:
			rt["tal_plunder_g"] = int(rt.get("tal_plunder_g", 0)) + 2
			run.gold += 2
			rt["tal_plunder_t"] = 2.2


static func on_hurt_talent_procs(sim: Object) -> void:
	var run: Object = sim.run
	if run.dao_talents.is_empty():
		return
	var gmods := aggregate_global_mods(run.dao_talents, run.defs.paths)
	var procs: Dictionary = gmods["procs"]
	if procs.has("proc_hurt_counter"):
		var dp := str((procs["proc_hurt_counter"]["paths"] as Array)[0])
		var mk := float(run.marks.get(dp, 0))
		sim._pulse_aoe(sim.player_pos, 155.0, 18.0 + mk * 0.12, run.path_color(dp), dp, 115.0, 0.35, 1.8)
