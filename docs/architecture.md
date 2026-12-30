# GuWorld 架构与开发导航

适用于 [GuWorld 0.2.2](../project.godot) 的 Windows 单机版。游戏只有一个主场景。**Main 接收输入和驱动帧循环，BrotatoUI 决定现在处于哪个阶段，RunState 保存一整局，ArenaSim 推进一波战斗。** 战斗直接修改同一个 RunState，波末无需复制一份玩家数据。

[查看架构总图](architecture.svg) · [一局流程](#一局流程) · [功能索引](#功能索引) · [存档与恢复](#存档与恢复) · [测试与发布](#测试与发布)

![GuWorld 运行时架构。主场景驱动阶段，阶段协调一局数据和单波模拟，视听层读取状态，存档分别保存局内与战斗数据。](architecture.svg)

从 [main.gd](../app/main.gd) 沿字面量 `extends`、`preload` 和 `load` 递归去重，当前运行时包含 `app/`（含 `app/ui/` 三处视图拆分、`app/compendium/` 四处宝鉴子视图、青茅大厅 `app/hub/`、秘境地牢 `app/dungeon/`、阶段转场 `phase_transition.gd` / `wave_outro.gd` 与宿命传承 `meta_ui.gd`）、`rules/`（`brotato/` 模块拆分、`hub/`、`dungeon/`）及 `adapters/`。总图按运行职责归组。场景节点、动态资源、JSON、着色器及测试脚本另计。文中用文件名的驼峰形式指代脚本，例如 RunState 对应 `run_state.gd`。

## 一局流程

[project.godot](../project.godot) 启动 [main.tscn](../app/main.tscn)。唯一的根节点 `GuWorld` 是 Node2D，挂载 [main.gd](../app/main.gd)，继承 [desk.gd](../app/desk.gd) 提供的字体、画布和按钮工具。`_ready` 创建绘制层和音频节点，调用 [BrotatoUI.ensure_loaded](../app/brotato_ui.gd) 建立内容目录和各个界面，再读本机设置。标题由 [menus.gd](../app/menus.gd) 绘制。

```mermaid
stateDiagram-v2
    direction LR
    state "标题 NONE" as Title
    state "选人 SETUP" as Setup
    state "开窍 AWAKEN" as Awaken
    state "战斗 WAVE" as Wave
    state "升级 LEVELUP" as Level
    state "宝鉴 SHOP" as Shop
    state "胜利 VICTORY" as Win
    state "失败 DEFEAT" as Loss
    [*] --> Title
    Title --> Setup : 新局
    Setup --> Awaken : 需要开窍
    Setup --> Wave : 已定资质
    Awaken --> Wave : 确认
    Wave --> Wave : 春秋蝉回溯
    Wave --> Loss : 死亡且无法回溯
    Wave --> Win : 撑过第 20 波
    Wave --> Level : 有待领取的奖励
    Wave --> Shop : 本波奖励已清
    Level --> Shop : 领取完毕
    Shop --> Level : 有待选天赋等
    Shop --> Wave : 波数加一
```

- **开局**　`start_new_run` 使用所选角色、起始蛊、战场、难度、标题页种子创建 [RunState](../rules/brotato/run_state.gd)。0 是有效种子。重试沿用这局的开局参数。返回选人可以重新选择。
- **战斗**　`_begin_wave` 创建 [ArenaSim](../rules/brotato/arena_sim.gd)。新波调用 `start_wave_prep`，结算真元补给、重置波内计数、更新魂魄和炼蛊状态。当春秋蝉可用时，战场布置前记录开波快照。第 5、10、15、20 波会在波长的 48% 处触发首领。
- **结算**　倒计时归零且玩家存活，`ArenaSim.step` 收取地面剩余元石、顽石并标记 `wave_over`。`BrotatoUI.tick` 调用 `finish_wave` 发放收益、处理喂养和补给、结算感悟、生成货架和升级候选。最终波先判胜利。其他波领取完属性、感悟或破境天赋后进入宝鉴。
- **波间**　商店、空窍、魂魄、道痕、炼蛊、杀招和顽石坊共用 `SHOP`。炼蛊台是带进度的覆盖界面。暂停、教程、主题、设置和形貌预览也各有开关。`Main._battle_active` 控制是否推进战斗。
- **波末收尾**　`ArenaSim` 清场前发出 `wave_cleared`。[WaveOutro](../app/wave_outro.gd) 保留最后一帧的敌群、拾取物、弹道和 HUD 数值。战场定格后，怪物按与主角的距离由近至远加速倒下。此时 `phase` 和自动存档已经更新，显示键仍是 `wave`，隐藏页面不接受点击、升级或重试。绘制不产生新的击杀或掉落。
- **完整画面转场**　`Main._watch_phase` 比较显示键与 `heroes.opened` 组成的复合键；变化时由 [PhaseTransition](../app/phase_transition.gd) 在新画面上方绘制确定性墨色揭示。配置项为 `graphics.cfg` 的 `[ui] transitions`，命令行 `--no-transitions` 同时关闭波末收尾与水墨揭示。详见[转场交接](transitions-handoff.md)。
- **死亡**　`rewind_with_cicada` 回到本波准备后的存档点，撤回波内所得，扣除元海上限 20% 的真元并记录气运代价。每波一次，全局最多两次。无法回溯时进入失败页。失败不自动覆盖上一次存档。

### 一帧从输入到显示

1. `Main._input` 分发全局键和鼠标。绘制时收集的点击区域按逆序检查，顶层窗口优先。按钮经 `_act → dispatch → on_action`，按键经 `handle_key → on_key`，并由 `on_key` 统一转发到 `on_action`（保证快捷键与鼠标按钮共用一套动作逻辑）。右键目标、短按瞄准与冲刺缓存到下个物理帧。
2. `Main._physics_process` 以 60 Hz 驱动 `step_wave → tick`。`DepthCamera.unproject` 把屏幕目标映射到战场。`BattleMotion.before_step / after_step` 记录插值所需的前后位置。
3. `ArenaSim.step` 将单步时间限制在 0 至 0.05 秒。先处理震屏、冲刺缓冲与命中停顿，再处理计时、状态、战场事件、移动、回元和刷怪。之后处理蛊虫、杀招、弹道、敌人、拾取、特效，最后检查波末。命中停顿可以提前返回。
4. `Main._process` 负责插值采样、贴图加载和背景音乐。波间用 `step_idle` 推进圆环和解石动画。`_draw` 根据阶段绘制战场、HUD 或菜单。战斗坐标保持二维，2.5D 投影发生在显示侧。

## 功能索引

### 状态由谁保存

| 关心的内容 | 状态在哪里 | 修改从哪里开始 |
|---|---|---|
| 当前阶段、选人、形貌、瞄准模式 | [BrotatoUI](../app/brotato_ui.gd) 的 `phase`、`setup_*`、`heroes`、`guigu_mode` | `start_new_run`、`on_key`、`on_action`、`tick` 和 [heroes.gd](../app/heroes.gd)；各阶段绘制已拆至 [setup_awaken_view.gd](../app/ui/setup_awaken_view.gd)、[battle_renderer.gd](../app/ui/battle_renderer.gd)、[levelup_end_view.gd](../app/ui/levelup_end_view.gd) |
| 一整局的经济、装备、修行、升级、商店、随机序列 | [RunState](../rules/brotato/run_state.gd)（薄代理层） | 经济与波次结算见 [economy_rules.gd](../rules/brotato/economy_rules.gd)，槽位/本命/温养/拆解见 [slot_manager.gd](../rules/brotato/slot_manager.gd)，属性与耗元聚合见 [stat_aggregator.gd](../rules/brotato/stat_aggregator.gd) |
| 玩家位置和生命、敌群、弹道、事件和引导 | [ArenaSim](../rules/brotato/arena_sim.gd) 的单波状态 | `step`、`_damage_enemy`、`_kill_enemy`；拾取与场景物受击见 [arena_pickups.gd](../rules/brotato/arena_pickups.gd)，武器与杀招调度见 [cast_scheduler.gd](../rules/brotato/cast_scheduler.gd) |
| 宝鉴页签、选中槽位、付费后的炉次 | [CompendiumUI](../app/compendium_ui.gd) 与 [RefinementUI](../app/refinement_ui.gd) | `handle_action`、`open_session`、`trigger_drop`。已封存蛊胚在 `run.refinement.embryos` |
| 静态定义、本机偏好 | [ModCatalog](../rules/brotato/mod_catalog.gd) 与 [ModCatalogExt](../rules/brotato/mod_catalog_ext.gd) 读内容，[Main](../app/main.gd) 和 [Themes](../app/themes.gd) 管理偏好 | 改数据查 `content/mod/`，改显示和音量查 `graphics.cfg`，配色另存 `ri_ui_theme_v1.json` |

`sim.run` 和 `BrotatoUI.run` 指向同一局。`run.cult.soul`、`run.cult.refinement` 与 `run.soul`、`run.refinement` 分别指向同一份字典。反序列化后必须重建这些引用，否则界面与规则可能读到不同的真元、魂伤或炼蛊材料。

### 商店锁货、本命蛊和炼蛊

| 动作 | 关键调用与约束 |
|---|---|
| 锁住商店商品 | [商铺绘制](../app/compendium/shop_tab.gd) 产生 `shop_lock:货位`，`CompendiumUI.handle_action` 切换 `shop_locked[i]`。手动刷新与波末补货都进入 [ShopSystem.roll_shop](../rules/brotato/shop_system.gd)，先保留同一格已锁且未买的货品及原价，再生成其余格。成功购买清锁。 |
| 买入装备 | `shop_offer_status` 先找可用同类槽，再尝试同蛊同阶合并，再找可替换的非本命槽。没有位置就拒绝。`buy_offer` 复查条件、完成变更、结算净价、标记售出。 |
| 定本命蛊 | `sel_w:装备槽 → w_natal → RunState.bind_natal_weapon`。`refinement.natal_gu` 同时存 `id` 与 `slot`。温养、受伤和蛊胚也绑定装备槽。移除装备时统一经 `_shift_slot_maps_after_remove` 调整索引。 |
| 炼蛊或续炼 | `preview_recipe_check → begin_orbit_refinement → open_session`。开炉时扣费，续炼消耗已封存的蛊胚。原蛊被卖掉或损毁后，续炼时重新检查当前选中的装备是否适用。`trigger_drop` 更新圆环，`finish_orbit_refinement` 使用本局随机数结算。已完成的炉次再提交会返回原结果。 |
| 其他波间功能 | [空窍与魂魄](../app/compendium/aperture_soul_tab.gd)、[道痕](../app/compendium/dao_tab.gd)、[顽石坊](../app/compendium/stone_tab.gd) 负责各页绘制。配方与杀招图鉴仍在 [compendium_ui.gd](../app/compendium_ui.gd)。 |

**货位、装备槽和蛊虫 ID 是三个不同的标识。** 例如第 2 格锁住的货品可以一直留到下次补货，而第 2 个装备槽可能已经绑定冰道控制蛊。读档时按角色类别重新排序会让保护、温养和伤势错位。相同 ID 可以有多只，因此合法的原槽号优先。

### 战斗和成长

| 变更目的 | 规则入口 |
|---|---|
| 改攻防、移动与操控 | [canon_combat.gd](../rules/brotato/canon_combat.gd) 处理主动催动、引导、反噬与元海潮涌。[control_gu.gd](../rules/brotato/control_gu.gd) 处理控制效果。右键先尝试杀招，再尝试主攻蛊。 |
| 改野蛊寄生、逃散和炼化 | [wild_gu.gd](../rules/brotato/wild_gu.gd) 管各战场的蛊种、宿主与炼化状态。`enemy_ai.gd` 在出敌时选定宿主，`arena_sim.gd` 与 `arena_events.gd` 处理伤害和驯犬引起的离体。战斗存档通过 `event_state.wild_gu` 保存两只蛊的位置、剩余时间和炼化进度。 |
| 改自动催招与元海支出 | [cast_scheduler.gd](../rules/brotato/cast_scheduler.gd) 选择时机，手动和自动都走 `trigger_killer_move`。`ArenaSim.can_spend_essence` 计入正在凝聚的杀招或正在炼化的野蛊所需真元。成招或炼成时才扣除费用。 |
| 新增蛊、杀招或延时伤害 | [weapon_and_km.gd](../rules/brotato/weapon_and_km.gd) 负责攻击和杀招效果，[ten_path_combat.gd](../rules/brotato/ten_path_combat.gd) 负责多段攻击与延时任务，[arena_projectiles.gd](../rules/brotato/arena_projectiles.gd) 推进弹道。图形映射见 [gu_vfx_atlas.gd](../rules/brotato/gu_vfx_atlas.gd)。 |
| 改地图、怪潮与命中 | [arena_events.gd](../rules/brotato/arena_events.gd) 处理场地、矿点和大事件。[enemy_ai.gd](../rules/brotato/enemy_ai.gd) 负责刷怪、行为状态、招式弹幕与 7 大原著首领二阶段机制（半血触发 `0.35s` 蓄势减伤 70% 与免击退霸体，按战场释放天雷点名、崩石连震、熔流焦土、骨火焚途、裂碑震岳、狂雷唤犬、太古泥沼），[enemy_grid.gd](../rules/brotato/enemy_grid.gd) 支持邻域查询，[hit_feedback.gd](../rules/brotato/hit_feedback.gd) 提供命中反馈。 |
| 改转数、十绝体与魂魄 | [cultivation_v2.gd](../rules/brotato/cultivation_v2.gd)、[extreme_system.gd](../rules/brotato/extreme_system.gd)、[soul_system.gd](../rules/brotato/soul_system.gd)。魂值达到 100、700、2500 分别解锁第 2、3、4 个攻击槽，另有防御、移动、控制各 1 槽，合计 4 至 7 槽。 |
| 改流派、配方与难度 | [dao_traits.gd](../rules/brotato/dao_traits.gd) 管感悟与流派效果，[dao_talent_tree.gd](../rules/brotato/dao_talent_tree.gd) 管天赋，[refinement_system.gd](../rules/brotato/refinement_system.gd) 管炉次、保底和蛊胚。[difficulty.gd](../rules/brotato/difficulty.gd) 的四档参数同时影响经济与战斗。 |

### 画面和声音

- [battle_motion.gd](../app/battle_motion.gd) 记录插值与步态，[depth_camera.gd](../app/depth_camera.gd) 统一投影、鼠标反投影与地面预警范围。[battle_art.gd](../app/battle_art.gd) 组织场景对象和绘制排序。2.5D 按 `z = -4 / -3 / -2 / -1` 依次绘制地面、预警、阴影、角色，着色器位于 [app/shaders](../app/shaders/)。
- [phase_transition.gd](../app/phase_transition.gd) 绘制展卷、晕染、垂帘和落墨四种阶段揭示。它不缓存旧画面；几何抖动由阶段键和波次生成的种子确定，窗口缩放按当前视口重算。
- [battle_hud.gd](../app/battle_hud.gd) 管三套战斗布局。`F6` 切换，默认 A 墨玉极简。`F7` 切换二维和 2.5D。设置入口在 [tutorial_ui.gd](../app/tutorial_ui.gd)，窗口与分辨率由 [display_settings.gd](../app/display_settings.gd) 处理。
- 视觉效果分散在 [gu_attack_art.gd](../app/gu_attack_art.gd)、[gu_signature_art.gd](../app/gu_signature_art.gd)、[ice_blade_art.gd](../app/ice_blade_art.gd)、[extreme_art.gd](../app/extreme_art.gd)。[paint.gd](../app/paint.gd) 负责图片解码和纹理缓存，后台任务解码，主线程提交纹理。
- [combat_audio.gd](../app/combat_audio.gd) 监听 `weapon_cast` 和 `enemy_hit` 信号。更换 `sim` 时重新绑定。[bgm_player.gd](../app/bgm_player.gd) 根据阶段、战场和暂停状态切换音乐。

## 存档与恢复

游戏主档为 `user://brotato.v1`。文件名兼容旧版，内部三个版本字段各管一层。图形、音量、主题、HUD 布局与游戏档独立。`F5` 主动保存，`F9` 读档。开局、确认开窍、波末、领取每次奖励、商店操作、投料及封炉等通过 `_autosave` 保存。战斗过程没有按帧写盘，想保留战斗中某一刻可以按 `F5`。

| 部分 | 写入内容与恢复约束 |
|---|---|
| [BrotatoUI.save_run / open_save](../app/brotato_ui.gd) · `resume_version = 1` | 阶段、形貌、起始蛊、瞄准模式和 `run`。`WAVE` 需要 `battle`。`SHOP` 记录页签和选中槽，开炉时另带 `orbit`。 |
| [RunSerializer](../rules/brotato/run_serializer.gd) · `run.v = 2` | 记录种子与随机数状态、成长、货架、待选奖励、本波计数、结算摘要和杀招冷却。按原序还原装备，重连共享字典，重建杀招列表。战斗内只挂起升级，不能在读档时提前抽选项。 |
| [ArenaSnapshot](../rules/brotato/arena_snapshot.gd) · `battle.v = 1` | 按 `FIELDS` 明确记录生命、时间、坐标、敌人、弹道、拾取、计时器、事件、延时攻击和春秋蝉存档点。钩索按敌人 UID 重新连接，同次回旋攻击共享轨迹与命中记录。输入设备、步态对象、音频连接和空间索引不写入。 |
| [RefinementSystem.valid_saved_orbit](../rules/brotato/refinement_system.gd) · `orbit` | 核对配方、投料槽、活动索引、目标和完成状态。恢复时直接打开原炉次，跳过开炉扣费。已结算时恢复结果页。 |
| [Save.write_data / read_data](../adapters/save.gd) | 4 字节长度头与 Godot Variant 数据，载荷上限 16 MiB。写入同目录临时文件，核对长度和错误后改名。读取校验文件长度，使用 `bytes_to_var`，不反序列化对象。 |

```mermaid
sequenceDiagram
    participant M as Main
    participant U as BrotatoUI
    participant D as Save
    participant R as 候选 RunState
    participant B as 战斗或炼蛊
    M->>U: F9 / load_run
    U->>D: read_data
    D-->>U: 已解析的存档或空值
    U->>R: restore 核心数据与装备槽
    opt 有附加状态
        U->>B: 恢复战场或校验炉次
        B-->>U: 候选战场或校验结果
    end
    alt 任何必要部分失败
        U-->>M: 返回失败，保留当前对局
    else 恢复成功
        U->>U: 一次替换 run、sim、阶段与界面
        U-->>M: 清理旧输入和焦点，战斗先暂停
    end
```

### 何时重新生成战场

| 入口 | 波初补给 | 重新布置战场 | 使用哪份状态 |
|---|---|---|---|
| `Start.NEW_WAVE` | 是 | 是 | 第一波或正常点下一波时的本局数据 |
| `Start.PREPARED` | 否 | 是 | 春秋蝉回溯用开波记录。旧版波中存档用当时留下的局内数据 |
| `Start.RESUME` | 否 | 否 | 新版波中存档直接恢复现场，避免重复消耗随机数 |

**旧档兼容范围**　支持早期裸 `run.snapshot()`、旧封装和旧 JSON。旧档缺少阶段时依据开窍及待领取奖励推断，信息不足时进入宝鉴。缺少战场数据的旧波中存档只能从该波开头打起。缺失的炼蛊进度或早已错位且没有 ID 可查的温养、伤势无法反推。新版档缺必要战斗字段时直接拒绝加载。此前若本命槽和 ID 不符，会尝试找回同 ID 的蛊，多个同名副本无法无歧义辨认。

## 内容和工具

- [content/mod](../content/mod/) 是当前运行内容。`ModCatalog.load_all` 先读取 `characters`、`weapons`、`items`、`killer_moves`、`arenas`、`recipes`、`paths`、`control_gu`、`utility_gu` 九张表，再合并 [sword_gu.json](../content/mod/sword_gu.json) 的 2 种攻伐蛊和 10 件物品，避免重新导入 Local-Starter 时覆盖。控制蛊与功能蛊经 `_register_utility` 注册。当前加载结果为 3 位蛊师、99 项可装备定义、104 条基础物品、25 门杀招、7 张地图和 39 个流派名称。
- [sword_gu.gd](../rules/brotato/sword_gu.gd) 按槽管理剑意、飞剑锁点、归位与歇剑。`ArenaSnapshot` 保存本波状态和剑饵，读档后重新绑定槽内蛊虫，旧档可缺省剑道字段。战斗和大厅共用 [sword_art.gd](../app/sword_art.gd) 绘制剑身与轨迹；飞剑蛊的 `icon` 为空，界面保留空图标位。
- `ModCatalogExt.ensure_loaded` 另读 `physiques`、`themes`、`recipes_full` 和 `tutorial`。修改圆环炼蛊配方要查 [recipes_full.json](../content/mod/recipes_full.json)。形貌、人物动作和怪物图集分别参见 [英雄说明](heroes.md) 与 [怪物目录](../art/source/enemy_catalog.json)。
- [import_local_starter.py](../tools/import_local_starter.py) 的输入和导出目录写在文件开头。完整导入会覆盖多张表和图片，先核对本机路径及自定义差异。`--gu-only` 和 `--sword-set` 可以缩小导入范围。怪物图集通过 [build_enemy_atlas.gd](../tools/build_enemy_atlas.gd) 生成，脚本后追加 `-- --check` 可检查产物。
- **历史方案文档**：早期未接入主场景的旧原型脚本、数据、测试与工具（`app/{camp,field,guide}.gd`、`rules/catalog.gd`、`rules/{combat,cultivator,economy,gu,refinement,run}/`、`adapters/replay.gd`、`content/{gu,recipes,routes,supplies}.json`、`tests/{camp,combat,content,continuity,core,journey,replay,screens}.gd`、`tools/{guide,pilot,report,simulate}.gd`）已彻底清理；仅保留[早期方案](standalone-gu-roguelite-plan.md)和[青茅山图鉴](catalog.md)作为设计沿革参考。

## 测试与发布

在项目根目录用 PowerShell 运行。`test.cmd` 把 `APPDATA` 指向 `.tools/testdata`，与玩家存档隔离。

```powershell
.\test.cmd
.\test.cmd --capture
```

| 想验证的改动 | 优先查看的用例 |
|---|---|
| 商店、升转、战斗、难度、界面动作 | [tests/brotato.gd](../tests/brotato.gd) |
| 野蛊、杀招凝聚、反噬、散手与战斗提示 | [tests/gu_combat.gd](../tests/gu_combat.gd) 支持 `-- --hunt` 追加七张地图共 77 个首波实战场景，图形模式可用 `-- --capture` 留下截图。 |
| 剑道规则、起手、杀招推演、换蛊与读档 | [tests/sword_gu.gd](../tests/sword_gu.gd) 的 `-- --capture` 检查 2D 与 2.5D 战斗和大厅的剑身、护手并截图。七图起手对照另用 `tests/gu_combat.gd -- --sword-hunt`，见[平衡记录](balance.md)。 |
| F5/F9、旧版兼容、锁货、本命、升级、胜利、炼蛊、七战场连续性 | [tests/save_resume.gd](../tests/save_resume.gd) 通过真实主场景连读临时档，检查首领、杀招引导、风道回旋和盗道钩索在相同输入下的结果。`--capture` 还会保存三套 HUD 的暂停画面 |
| 人物形貌、怪物图集 | [tests/heroes.gd](../tests/heroes.gd) 和 [tests/enemy_art.gd](../tests/enemy_art.gd) |
| 2D 与 2.5D 规则一致、投影、性能和截图 | [tests/depth_25d.gd](../tests/depth_25d.gd)，`--capture` 增加实机绘制回归 |
| 阶段转场、列传进出、波末清怪时序、结算一致性、降级和关闭开关 | [tests/transitions.gd](../tests/transitions.gd)，`--capture` 比较停帧像素并保存清怪和揭示关键帧 |

[test.cmd](../test.cmd) 还执行 `--check-build` 启动检查。其他旧测试不在这条默认路径上。数值跑局查 [balance.gd](../tools/balance.gd)、[balance_arsenal.gd](../tools/balance_arsenal.gd)、[balance_monsters.gd](../tools/balance_monsters.gd) 和 [平衡记录](balance.md)。[package.gd](../tools/package.gd) 在 Windows Godot 4.8 环境将脚本、内容、贴图与音乐写入 PCK。传入 `-- --test` 生成带时间戳的试玩包，启动器将存档和配置放到包内 `userdata`。

## 后续维护优先级

1. **新增状态时先定归属。** 跨波数据补 `RunSerializer`，本波数据补 `ArenaSnapshot`，会改变资源的交互补界面恢复逻辑。每次新增都应验证读档后一帧以及下一波，防止只恢复显示值。
2. **已完成的基础拆分（保持零循环 `preload` 与薄代理边界）。** `BrotatoUI.on_key` 已统一转发至 `on_action`；界面绘制已拆至 `app/ui/{setup_awaken_view,battle_renderer,levelup_end_view}.gd` 与 `app/compendium/`；`RunState` 已拆出 `economy_rules.gd`、`slot_manager.gd`、`stat_aggregator.gd`；`ArenaSim` 已拆出 `enemy_ai.gd`、`arena_pickups.gd`、`cast_scheduler.gd`、`canon_combat.gd`、`arena_projectiles.gd`；旧原型代码与数据已彻底清除。
3. **后续可扩展方向。** 可在 `enemy_ai.gd` 中继续扩展原著荒兽、蛊师敌人和三阶段终局首领，或根据真人盲测观察表继续微调开局引导与数值曲线。
