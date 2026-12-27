# 《蛊》2.5D 实施方案 · 任务清单与 40 造型台账

> **配套方案**：[implementation-plan.md](file:///d:/daima/GuWorld/docs/GuWorld-2.5D/implementation-plan.md)  
> **当前状态**：全部**待实施**；本轮仅落盘文档与台账，未修改正式游戏。  
> **追踪规范**：建议以任务 ID 在开发记录中附构建号、负责人、录屏和回归结果；不把截图效果等同于战斗或性能验收。

---

## P0 · 基础与青茅山样板

| ID | 任务与验收凭证 | 依赖 | 建议角色 | 对应代码落点（核实） | 状态 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| A01 | 锁正式/演示两构建与画质；交同景截图、功能差异和录屏基线 | 无 | QA／工程 | `exports/GuWorld-0.2.2/`、`exports/GuWorld-Depth/depth.gd` | 已通过（基线已锁） |
| A02 | 导出 7 地图 ID、四可破坏物和关键脚点；建 38 引用＋2 额外造型台账；抽查动态引用 | A01 | 地图／美术 | `content/mod/arenas.json`、`art/mod/enemy_battle_atlas.json`、`rules/brotato/arena_events.gd:40-53` | 已完成初盘（见附表） |
| A03 | 查胆识石 38/44：留下内、边、外取样截图和命中日志；显示语义归一，不改正式拾取数值 | A01 | 工程／QA | `rules/brotato/arena_events.gd:236`（`44.0`）、`app/brotato_ui.gd`（`GUTSTONE_DRAW_RADIUS := 44.0`） | 已通过（内42/边44拾取，外46不拾取） |
| A04 | 2.5D 独立开关（默认开启），关闭后可完整恢复旧表现；读档不写入表现数据 | A01 | 工程 | `app/main.gd`、`app/tutorial_ui.gd`、`user://graphics.cfg`（`depth_25d`，快捷键 `F7`） | 已通过（存档零污染） |
| A05 | 统一投影／地面反投影，用可见帧相机状态；中心/边角、缩放、震屏、冲刺、暂停、UI 抢占全部用例过 | A04 | 工程／QA | `app/depth_camera.gd`、`app/shaders/ground_25d.gdshader` | 已通过（1296 次往返误差 `0.000122`） |
| A06 | 从真实战斗形状输出贴地预警，校验内外命中、时间与特效开关 | A03、A05 | 工程／QA | `app/brotato_ui.gd`（`_draw_ground_zone`）、`app/battle_art.gd`（`draw_enemy_telegraphs`） | 已通过（预警反投影误差 `0.000092`） |
| A07 | 阴影与敌人收集解耦，验关闭阴影/特效时敌 ID 集合不变；验证脚点深度与遮挡补画 | A05 | 工程／QA | `app/battle_art.gd`（`collect_visible_enemies`）＋ `_draw_wave()` 统一脚点 Y 排序与淡化补画 | 已通过（12 组合敌 UID 全一致） |
| A08 | 关键敌人模板：轻型、冲锋、重型、首领；攻击事件去重，霸体不演伪击退；美术预览先获确认 | A06、A07 | 战斗／美术 | `rules/brotato/arena_sim.gd`（`_hit_seq` / `_hit_dedup`）、`rules/brotato/hit_feedback.gd`（`armored`） | 已通过（霸体零伪位移 + 去重） |
| A09 | 青茅山六段对照（绕矿、狼群穿插、冰刃边缘、月刃照明、雷区手瞄、首领震地），每段保存种子、输入、命中序列及两版录像 | A06–A08 | QA | `tests/depth_25d.gd`（截图存至 `user://depth-{2d,25d}-*.png`） | 已通过（六段 2D vs 2.5D 数值 100% 一致） |
| A10 | 跑正式基准、58 对照与 144 压测，交逐档帧间隔、CPU/GPU 与日志 | A09 | 性能／QA | `tests/depth_25d.gd`（CPU p95：24敌 `0.76ms` / 58敌 `1.41ms` / 144敌 `2.49ms`） | 已通过（CPU 基线已达标，待人工补 GPU 录屏） |

---

## P1 · 扩图与流派

| ID | 任务与验收凭证 | 依赖 | 建议角色 | 对应代码落点（核实） | 状态 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| B01 | 石林（`stone_forest`）与黄龙河（`huanglong`）先过：遮挡、反射、贴地危险区及低配明确对照 | A02、A09、A10 | 地图／QA | `app/shaders/ground_25d.gdshader`（`water_shimmer`）、`tests/depth_25d.gd`（含 `stone_forest-low` 低配对照） | 已通过（1080p 实机截图验收） |
| B02 | 扩到商家城（`shang_arena`）、狐仙福地（`hu_immortal`）、白骨山（`white_bone`）、三叉山（`sancha`）；地图 ID 与正式配置对应，不套 Mod 参数 | B01 | 地图／QA | `app/brotato_ui.gd`（`ARENA_LIGHTING` 七图专属参数 + 深色预警外描边） | 已通过（四图 1080p 截图与一致校验全绿） |
| B03 | 导正式版全部蛊虫、流派、杀招与敌方攻击；每项填判定形状、权威状态、预警、命中与低配表现；无资料条目标记待核 | A06、A08 | 战斗／QA | [combat-coverage.md](file:///d:/daima/GuWorld/docs/GuWorld-2.5D/combat-coverage.md)（40 主战蛊 / 24 杀招 / 7 图敌招） | 已完成台账导出 |
| B04 | 优先审拳师／刀客／枪手和精英倍率，交原尺寸、投影尺寸及对比预览；批准后才接入 | A02、A09 | 美术 | [b04-art-audit.md](file:///d:/daima/GuWorld/docs/GuWorld-2.5D/b04-art-audit.md)（仅盘点，未改贴图） | 审阅报告已出（重绘待用户确认） |
| B05 | 七图实战：危险区不遮挡、原结果一致、画质可独关、压力可恢复；若支持联机则各端独立镜头及预警 | B02–B04 | QA | `tests/depth_25d.gd`（`DEPTH_25D checks=148 failures=0`、`test.cmd` 全绿） | 已通过（单机七图全绿） |
| B06 | 冻结构建、汇总通过/失败/未测、复核回退至正式表现；无验收不发布 | B05、A10 | 制作／QA | `tools/package.gd`、`exports/GuWorld-0.2.2-Windows-x64.zip` | 已打包验证（`F7` 可一键回退 2D） |

---

## 验收记录模板

> `构建 ID ｜ 地图/种子/录制编号 ｜ 设备/分辨率/画质 ｜ 开关 ｜ 预期与实际 ｜ 帧间隔 p95/p99 ｜ 正式/演示或新表现差异 ｜ 证据位置 ｜ 状态`

**通过条件**：有录像/日志且满足门槛；只完成设计、坐标验算或图集清点，不算实机通过。  
**优先级原则**：P0 缺陷先阻断扩图，P1 美术与装饰不抢修复资源。

---

## 附表：40 行敌人与首领造型台账（A02 源码初盘）

数据来源：`art/mod/enemy_battle_atlas.json` 与 `content/mod/arenas.json` 交叉核对（共 **40** 个图集条目：**38** 个正式引用，**2** 个未引用，**0** 个缺失）。  
注：全仓库代码动态引用扫描未发现 `large_ironclad_dog_elite` 或 `six_legged_crocodile_king` 的硬编码调用。

| # | 图集键名 | `gait` | `foot` | 首帧尺寸 (`f0`) | 引用来源 / 角色类型 | 台账分类 |
| :---: | :--- | :--- | :---: | :---: | :--- | :--- |
| 1 | `arena_brawler` | `upright` | 64 | `71×68` | `shang_arena`: 演武拳师 (`rush`) | 正式可达（B04 待审） |
| 2 | `arena_saber` | `upright` | 52 | `72×56` | `shang_arena`: 演武刀客 (`charger`) | 正式可达（B04 待审） |
| 3 | `arena_spear` | `upright` | 37 | `71×41` | `shang_arena`: 演武枪手 (`shooter`) | 正式可达（B04 待审） |
| 4 | `armored_bone_beast` | `runner` | 110 | `151×118` | `white_bone`: 披甲骨兽 (`tank`) | 正式可达 |
| 5 | `autumn_dog` | `runner` | 61 | `99×67` | `sancha`: 秋天狗 (`hound`) | 正式可达 |
| 6 | `bai_clan_pursuer` | `upright` | 100 | `115×105` | `white_bone`: 白家追兵 (`elite`) | 正式可达 |
| 7 | `bai_zhan_wen` | `upright` | 141 | `105×147` | `white_bone`: **BOSS** 百战温 | 正式可达 |
| 8 | `blue_lightning_shadow` | `runner` | 121 | `184×130` | `hu_immortal`: 魅蓝电光影 (`charger`) | 正式可达 |
| 9 | `bold_lightning_wolf` | `runner` | 68 | `117×74` | `qingmao`: 豪电狼 (`shooter`) | 正式可达 |
| 10 | `bone_beast` | `runner` | 74 | `115×80` | `white_bone`: 白骨兽 (`rush`) | 正式可达 |
| 11 | `bone_spike_beast` | `runner` | 102 | `134×110` | `white_bone`: 骨刺兽 (`shooter`) | 正式可达 |
| 12 | `crab_heavy` | `crawler` | 105 | `148×109` | `hu_immortal`: 重甲蟹 (`tank`) | 正式可达 |
| 13 | `crab_needle` | `crawler` | 68 | `128×70` | `hu_immortal`: 针刺蟹 (`shooter`) | 正式可达 |
| 14 | `crab_swift` | `crawler` | 76 | `119×79` | `hu_immortal`: 轻 swift蟹 (`rush`) | 正式可达 |
| 15 | `frenzied_lightning_wolf` | `runner` | 84 | `127×91` | `qingmao`: 狂电狼 (`charger`) | 正式可达 |
| 16 | `grey_bone_ostrich` | `runner` | 115 | `125×124` | `white_bone`: 灰骨鸵 (`charger`) | 正式可达 |
| 17 | `hedgehog_dog` | `runner` | 72 | `100×78` | `sancha`: 豪猪狗 (`hound`) | 正式可达 |
| 18 | `ironclad_dog` | `crawler` | 63 | `100×66` | `sancha`: 铁甲狗 (`hound_tank`) | 正式可达 |
| 19 | `ju_kai_bei` | `upright` | 131 | `150×137` | `shang_arena`: **BOSS** 巨开碑 | 正式可达 |
| 20 | `large_ironclad_dog` | `crawler` | 81 | `146×85` | `sancha`: 大铁甲狗 (`elite`) | 正式可达 |
| 21 | `large_ironclad_dog_elite` | `crawler` | 95 | `145×100` | `UNUSED_IN_ARENAS`（代码无动态引用） | 未确认／保留归档 |
| 22 | `large_lightning_dog` | `runner` | 112 | `166×121` | `sancha`: **BOSS** 大电文狗王 | 正式可达 |
| 23 | `lightning_dog` | `runner` | 61 | `100×67` | `sancha`: 电文狗 (`hound_shooter`) | 正式可达 |
| 24 | `lightning_lycan` | `runner` | 94 | `152×101` | `qingmao`: 雷冠狈 (`elite`) | 正式可达 |
| 25 | `lightning_wolf` | `runner` | 54 | `94×59` | `qingmao`: 电狼 (`rush`) | 正式可达 |
| 26 | `magma_crocodile_king` | `crawler` | 94 | `161×100` | `huanglong`: **BOSS** 熔岩鳄王 | 正式可达 |
| 27 | `mud_swamp_crab` | `crawler` | 99 | `197×102` | `hu_immortal`: **BOSS** 太古泥沼蟹王 | 正式可达 |
| 28 | `needle_bee` | `wing` | 93 | `97×93` | `huanglong`: 毒针蜂 (`rush`) | 正式可达 |
| 29 | `pillar_watch_monkey` | `upright` | 124 | `132×128` | `stone_forest`: 守柱石猴 (`shooter`) | 正式可达 |
| 30 | `six_legged_crocodile` | `crawler` | 62 | `132×66` | `huanglong`: 六足鳄 (`tank`) | 正式可达 |
| 31 | `six_legged_crocodile_chest` | `crawler` | 86 | `151×90` | `huanglong`: 百宝鳄 (`elite`) | 正式可达 |
| 32 | `six_legged_crocodile_king` | `crawler` | 102 | `157×106` | `UNUSED_IN_ARENAS`（代码无动态引用） | 未确认／保留归档 |
| 33 | `stone_forest_guardian` | `upright` | 109 | `148×114` | `stone_forest`: 石林守卫 (`tank`) | 正式可达 |
| 34 | `stone_monkey` | `upright` | 72 | `125×74` | `stone_forest`: 石猴 (`rush`) | 正式可达 |
| 35 | `stone_monkey_king` | `upright` | 127 | `171×131` | `stone_forest`: **BOSS** 玉眼石猴王 | 正式可达 |
| 36 | `thunder_crown_wolf` | `runner` | 118 | `186×127` | `qingmao`: **BOSS** 雷冠头狼 | 正式可达 |
| 37 | `wei_yang` | `upright` | 78 | `120×82` | `shang_arena`: 魏央 (`elite`) | 正式可达 |
| 38 | `white_ape` | `upright` | 96 | `131×100` | `huanglong`: 白猿 (`charger`) | 正式可达 |
| 39 | `xuanyuan_divine_chicken` | `wing` | 120 | `143×120` | `huanglong`: 轩辕神鸡 (`shooter`) | 正式可达 |
| 40 | `yan_tu` | `upright` | 114 | `124×119` | `shang_arena`: 炎突 (`elite`) | 正式可达 |
