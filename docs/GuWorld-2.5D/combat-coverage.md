# B03 · 全流派主战蛊 / 杀招 / 敌方攻击 2.5D 覆盖台账

> 自动导出自 `content/mod/weapons.json`（40）、`content/mod/killer_moves.json`（24）、`content/mod/arenas.json`（7）。
> 本表严格记录权威判定形状、2.5D 投影表现与低配（`detail=0`）降级约束；不新增未核实机制。

## 1. 40 系主战蛊（Weapons）

| # | ID | 名称 | 流派 | 类型 | 2.5D 判定与表现形状 | 权威状态 / 低配表现 |
| :---: | :--- | :--- | :--- | :--- | :--- | :--- |
| 1 | `weapon_ri_blade_wing` | 刀翅蛊 | `blade` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 2 | `weapon_ri_blood_moon` | 血月蛊 | `blood` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 3 | `weapon_ri_bone_spear` | 骨枪蛊 | `bone` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 4 | `weapon_ri_cloud_drift` | 飞云蛊 | `cloud` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 5 | `weapon_ri_dark_edge` | 暗刃蛊 | `dark` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 6 | `weapon_ri_dream_butterfly` | 梦蝶蛊 | `dream` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 7 | `weapon_ri_earth_blade_gu` | 土刃蛊 | `strength` | `melee` | 扇形/近身斩击（地面方向投影） | 命中走 `_report_hit`（`seq` 去重）；保留斩击弧与命中反馈 |
| 8 | `weapon_ri_earth_dragon` | 土龙蛊 | `earth` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 9 | `weapon_ri_enslavement_wolf` | 驭狼蛊 | `enslavement` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 10 | `weapon_ri_fire_snake` | 火蛇蛊 | `flame` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 11 | `weapon_ri_flying_leaf_gu` | 飞叶蛊 | `wood` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 12 | `weapon_ri_formation_pin` | 阵钉蛊 | `formation` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 13 | `weapon_ri_giant_spirit_body_gu` | 巨灵身蛊 | `strength` | `melee` | 扇形/近身斩击（地面方向投影） | 命中走 `_report_hit`（`seq` 去重）；保留斩击弧与命中反馈 |
| 14 | `weapon_ri_human_valor` | 战意蛊 | `human` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 15 | `weapon_ri_ice_blade` | 冰刃蛊 | `ice` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 16 | `weapon_ri_light_prism` | 光虹蛊 | `light` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 17 | `weapon_ri_luck_koi` | 锦运蛊 | `luck` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 18 | `weapon_ri_moon_blade` | 月光蛊 | `moon` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 19 | `weapon_ri_moon_radiance` | 月芒蛊 | `moon` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 20 | `weapon_ri_myriad_self` | 万我（杀招·原创装备化） | `strength` | `melee` | 扇形/近身斩击（地面方向投影） | 命中走 `_report_hit`（`seq` 去重）；保留斩击弧与命中反馈 |
| 21 | `weapon_ri_phantom_lance` | 虚枪蛊 | `phantom` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 22 | `weapon_ri_poison` | 毒蛊 | `poison` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 23 | `weapon_ri_refinement_furnace` | 炉火蛊 | `refinement` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 24 | `weapon_ri_rule_edict` | 律令蛊 | `rule` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 25 | `weapon_ri_soul_howl` | 魂啸蛊 | `soul` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 26 | `weapon_ri_sound_bell` | 编钟蛊 | `sound` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 27 | `weapon_ri_space_rift` | 折空蛊 | `space` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 28 | `weapon_ri_spiral_water_arrow` | 螺旋水箭蛊 | `water` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 29 | `weapon_ri_star_light` | 星光蛊 | `star` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 30 | `weapon_ri_sword_gu` | 剑蛊 | `sword` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 31 | `weapon_ri_theft_hook` | 窃钩蛊 | `theft` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 32 | `weapon_ri_three_claw_water_dragon` | 三爪水龙蛊 | `water` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 33 | `weapon_ri_thunder_burst` | 炸雷蛊 | `lightning` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 34 | `weapon_ri_thunder_shield` | 雷盾蛊 | `lightning` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 35 | `weapon_ri_time_instant` | 刹那蛊 | `time` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 36 | `weapon_ri_transformation_tiger` | 虎爪蛊 | `transformation` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 37 | `weapon_ri_water_surge` | 水涌蛊 | `water` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 38 | `weapon_ri_white_boar_gu` | 白豕蛊 | `strength` | `melee` | 扇形/近身斩击（地面方向投影） | 命中走 `_report_hit`（`seq` 去重）；保留斩击弧与命中反馈 |
| 39 | `weapon_ri_wind_sickle` | 风镰蛊 | `wind` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |
| 40 | `weapon_ri_wisdom_thought` | 星念蛊 | `wisdom` | `ranged` | 弹道投射（视觉高度 h=36，不改世界方向） | 命中走 `_report_hit`（`seq` 去重）；保留核心发光弹体与颜色轮廓 |

## 2. 24 门杀招（Killer Moves）

| # | ID | 名称 | 流派 | 类型 / 形态 | 射程 / 半径 | 2.5D 贴地投影与低配表现 |
| :---: | :--- | :--- | :--- | :--- | :---: | :--- |
| 1 | `ri_formation_pin_mortal_v1` | 玉衡交织阵 | `formation` | `single` / `polyline_grid` | 330.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 2 | `ri_time_instant_mortal_v1` | 昨日重临 | `time` | `single` / `cone` | 225.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 3 | `ri_space_rift_mortal_v1` | 咫尺天涯 | `space` | `single` / `corridor` | 430.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 4 | `ri_luck_koi_mortal_v1` | 锦鲤逐运 | `luck` | `single` / `ring` | 410.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 5 | `ri_human_valor_mortal_v1` | 众志成城 | `human` | `single` / `sweeping_rect` | 235.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 6 | `ri_enslavement_wolf_mortal_v1` | 四野围猎 | `enslavement` | `single` / `corridor` | 370.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 7 | `ri_refinement_furnace_mortal_v1` | 双炉并炼 | `refinement` | `single` / `trail_ribbon` | 300.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 8 | `ri_wisdom_thought_mortal_v1` | 千思万绪 | `wisdom` | `single` / `polyline_grid` | 395.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 9 | `ri_transformation_tiger_mortal_v1` | 虎形交裂 | `transformation` | `single` / `buff_transform` | 170.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 10 | `ri_soul_hundred_ghosts_howl_mortal_v1` | 荡魂百鬼啸 | `soul` | `area` / `ring` | 360.0 / 340.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 11 | `ri_ice_blade_storm_mortal_v1` | 冰刃风暴 | `ice` | `area` / `ring` | 320.0 / 320.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 12 | `ri_fire_sea_twin_dragons_mortal_v1` | 火海双蛟杀 | `flame` | `area` / `ring` | 650.0 / 240.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 13 | `ri_giant_spirit_mortal_v1` | 巨灵变 | `strength` | `defense` / `ring` | 280.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 14 | `ri_rule_myriad_domain_mortal_v1` | 万律界域 | `rule` | `area` / `ring` | 360.0 / 330.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 15 | `ri_wind_sickle_mortal_v1` | 青岚回风斩 | `wind` | `single` / `trail_ribbon` | 380.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 16 | `ri_light_prism_mortal_v1` | 七曜折虹 | `light` | `single` / `polyline_grid` | 430.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 17 | `ri_dark_edge_mortal_v1` | 永夜裂渊 | `dark` | `single` / `polyline_grid` | 310.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 18 | `ri_sound_bell_mortal_v1` | 青钟九奏 | `sound` | `single` / `cone` | 310.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 19 | `ri_star_light_mortal_v1` | 北斗贯星 | `star` | `single` / `polyline_grid` | 400.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 20 | `ri_cloud_drift_mortal_v1` | 云卷残霞 | `cloud` | `single` / `trail_ribbon` | 320.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 21 | `ri_dream_butterfly_mortal_v1` | 蝶梦三棱幕 | `dream` | `single` / `chain_polygon` | 360.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 22 | `ri_blade_wing_mortal_v1` | 断虹瞬三斩 | `blade` | `single` / `corridor` | 270.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 23 | `ri_phantom_lance_mortal_v1` | 虚实贯影 | `phantom` | `single` / `corridor` | 410.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |
| 24 | `ri_theft_hook_mortal_v1` | 连环盗钩 | `theft` | `single` / `corridor` | 390.0 / 150.0 | 圆形/领域按 `project_ground_circle` 贴地椭圆投影；低配保留边界轮廓与伤害结算 |

## 3. 七图敌方攻击类型与预警模板

| 地图 ID | 名称 | 敌人与攻击类型 | 首领攻击序列 | 预警与霸体反馈 |
| :--- | :--- | :--- | :--- | :--- |
| `qingmao` | 青茅山狼潮 | 电狼(`rush`)、豪电狼(`shooter`)、狂电狼(`charger`)、雷冠狈(`elite`) | **雷冠头狼**: `fan` → `lunge` → `fan` → `slam` | `stomp` 贴地双圈椭圆；`lunge/slam` 贴地冲锋走廊；霸体/低击退不演伪位移 |
| `stone_forest` | 石林秘洞 | 石猴(`rush`)、守柱石猴(`shooter`)、石林守卫(`tank`) | **玉眼石猴王**: `slam` → `stomp` → `ring` | `stomp` 贴地双圈椭圆；`lunge/slam` 贴地冲锋走廊；霸体/低击退不演伪位移 |
| `huanglong` | 黄龙江畔 | 毒针蜂(`rush`)、白猿(`charger`)、六足鳄(`tank`)、百宝鳄(`elite`)、轩辕神鸡(`shooter`) | **熔岩鳄王**: `slam` → `fan` → `stomp` | `stomp` 贴地双圈椭圆；`lunge/slam` 贴地冲锋走廊；霸体/低击退不演伪位移 |
| `white_bone` | 白骨山脉 | 灰骨鸵(`charger`)、白骨兽(`rush`)、骨刺兽(`shooter`)、披甲骨兽(`tank`)、白家追兵(`elite`) | **百战温**: `ring` → `fan` → `lunge` | `stomp` 贴地双圈椭圆；`lunge/slam` 贴地冲锋走廊；霸体/低击退不演伪位移 |
| `shang_arena` | 商家城演武场 | 演武拳师(`rush`)、演武刀客(`charger`)、演武枪手(`shooter`)、炎突(`elite`)、魏央(`elite`) | **巨开碑**: `stomp` → `slam` → `aimed` | `stomp` 贴地双圈椭圆；`lunge/slam` 贴地冲锋走廊；霸体/低击退不演伪位移 |
| `sancha` | 三叉山传承 | 秋天狗(`hound`)、电文狗(`hound_shooter`)、铁甲狗(`hound_tank`)、豪猪狗(`hound`)、大铁甲狗(`elite`) | **大电文狗王**: `fan` → `ring` → `fan` → `lunge` | `stomp` 贴地双圈椭圆；`lunge/slam` 贴地冲锋走廊；霸体/低击退不演伪位移 |
| `hu_immortal` | 狐仙福地 | 轻 swift蟹(`rush`)、针刺蟹(`shooter`)、重甲蟹(`tank`)、魅蓝电光影(`charger`) | **太古泥沼蟹王**: `ring` → `stomp` → `slam` → `ring` | `stomp` 贴地双圈椭圆；`lunge/slam` 贴地冲锋走廊；霸体/低击退不演伪位移 |
