# 《剑道蛊虫》交接｜剑蛊近斩远御、刃蛊、飞剑蛊与 10 件辅助蛊

**2026-12-29 · 13 类剑道蛊虫的规则、数据、图标、战斗/渲染/杀招接入和单测已完成；无窗口全量回归通过，窗口渲染回归卡在 `gu_combat` 失焦暂停；文档与最终复验待收尾。改动未提交，用户将连同杀招更新一起提交 PR。**

用户要求参照 `E:\MOD-mc\任务\_projects\guzhenren-ui\docs\附属\剑道蛊虫效果与机制.md`（《蛊真人》剑道附属 2.1.0，13 类、按转数 59 只）的**玩法**，不照搬其机制与数值；完成后由用户与正在开发的杀招推演更新一起提交 PR。参考文档与附件 `E:\DeskBox\应用与快捷方式\guzhenren-ui.lnk` 指向另一个项目，仅作设计参考。本轮全部改动保留在工作区，**未暂存、未提交、未推送**。

## 当前状态

- **三只攻伐蛊**（沿用现有攻伐槽、转数、真元、商店与一至五转体系）
  - **剑蛊**（沿用 `weapon_ri_sword_gu`）：保留远距回剑、归鞘蛊/砺锋蛊和每三击「万剑归宗」联动；新增近身剑形挥斩（距离 `115 + 7×转数`，展剑蛊 +52）。剑意蛊下近斩命中蓄意，每第三剑对仍存活的受击者追加独立剑劲（按剑道道痕，不受剑伤/大力挥剑加成）。右键散手可御剑定点弧斩（只对可及目标锁点，无目标不扣元）。
  - **刃蛊**（新，`weapon_ri_blade_gu`）：环身横扫一周，每只敌人只受一击；右键散手扩大刃圈（约 1.45 倍半径、1.55 倍伤害），蛊意达到 60% 时震散圈内敌弹。
  - **飞剑蛊**（新，`weapon_ri_flying_sword`）：独立御剑，自动锁定最近敌、手动优先鼠标指向；先切入、落点锁定后蓄势 `0.16s`、定点弧斩、归位再出，弧斩只结算锁定点（目标已死或丢失则取消）。每六斩歇剑 2 秒；魂魄越强间隔越短（每阶 +4%）；无目标/未归位不能重复放；可自动斩击场景精材柱。
- **10 件辅助蛊**（`content/mod/sword_gu.json` 的 items）
  - 剑意蛊：剑蛊近斩每第三剑追加独立剑劲；磨剑蛊：剑道攻伐每命中 6 次 +2 剑道道痕，每 0.5 秒至多一次、每波至多 +6、木桩无效；展剑蛊：剑蛊近斩距离 +52；捷剑蛊：剑道攻伐速度 +18%（含飞剑蛊）且为杀招「连催」；剑伤蛊：剑道攻伐 +6%，每 30 剑道道痕再 +2%，至多 +22%；大力挥剑蛊：剑蛊近斩/刃蛊横扫 +5%，每 10 力道道痕 +1%，至多 +25%；剑心蛊：飞剑蛊/剑蛊散手多御一剑（副剑优先另一敌人、55% 伤害）且为杀招「并催」；剑斩蛊：飞剑蛊/剑蛊散手弧斩 +15% 伤害、+25 半径；剑纹盘：纯外观紫色剑迹（`cosmetic: true`），不参与杀招编排；养剑蛊：每波两份剑饵，灵果各 +1 份至多 3 份，飞剑蛊歇剑自动消耗一份免休整（灵果照常治疗）。
- **角色起手与操作**：白凝冰可选剑蛊或飞剑蛊，黑楼兰可选刃蛊；右键仍优先正式杀招，冷却/不可用时回退对应散手（剑蛊散手御剑、飞剑蛊重斩、刃蛊横扫），仍无可用则按原逻辑回退。
- **杀招推演兼容**：`rules/brotato/killer_weave.gd` 已把捷剑蛊映射为「连催」、剑心蛊映射为「并催」，`weapon_ri_blade_gu` 形态「环」、`weapon_ri_flying_sword` 形态「爆」，并补充剑道蛊性（锋/风/力/音/元/壁等）；剑纹盘与其它 cosmetic 物品在 `eligible()` 被排除。`tests/killer_weave.gd` 1004 项通过。
- **数据与资源**：新数据放在独立 `content/mod/sword_gu.json`（2 种攻伐蛊 + 10 件物品），`ModCatalog.load_all()` 在读取九张原有表后追加合并，避免 `tools/import_local_starter.py` 重导时覆盖；同时更新 `weapons.json` 的剑蛊描述与 `import_local_starter.py` 中的描述常量。新增 12 张原创 64×64 图标（10 件物品 `art/mod/icons/i_item_ri_sword_*.png` + `w_weapon_ri_blade_gu.png`、`w_weapon_ri_flying_sword.png`）。
- **战斗/渲染/HUD/存档**：`rules/brotato/sword_gu.gd` 统一处理近斩、横扫、飞剑状态机、剑意、磨剑、养剑、选目标与消耗；`app/sword_art.gd` 负责飞剑/弧斩/拖尾绘制，2D 与 2.5D 战斗绘制及插值接入，大厅跳过飞剑的常规武器绘制；`app/battle_hud.gd` 显示剑形、剑意 `x/3`、歇剑/剑饵与「无目标」；`arena_snapshot.gd` 新增 `_valid_swords()` 校验 `weapon_runtime.sword_flights` 与 `item_runtime.sword_bait`，损坏档恢复返回 `null`；`shop_system.gd` 商店预览与 `stat_aggregator.gd` 属性结算套用剑道加速/增伤；`arena_pickups.gd` 灵果喂剑；`meta_progress.gd`/`setup_awaken_view.gd` 补起手与展示。

## 开发入口

| 要改哪里 | 先看这里 |
|---|---|
| 剑道规则与飞剑状态机 | [rules/brotato/sword_gu.gd](../rules/brotato/sword_gu.gd)：`close_cut()`、`sweep()`、`launch()`、`tick()`、`_step_blade()`、`_wear()`、`hone()`、`feed()`、`target_for()` |
| 剑道数据与图标 | [content/mod/sword_gu.json](../content/mod/sword_gu.json)；合并入口 [rules/brotato/mod_catalog.gd](../rules/brotato/mod_catalog.gd) |
| 普攻调度、回剑/近斩、右键散手与万剑归宗 | [rules/brotato/weapon_and_km.gd](../rules/brotato/weapon_and_km.gd)、[rules/brotato/cast_scheduler.gd](../rules/brotato/cast_scheduler.gd)、[rules/brotato/canon_combat.gd](../rules/brotato/canon_combat.gd)、[rules/brotato/arena_sim.gd](../rules/brotato/arena_sim.gd)、[rules/brotato/stat_aggregator.gd](../rules/brotato/stat_aggregator.gd) |
| 属性、拾取、商店预览、存档校验 | [rules/brotato/run_state.gd](../rules/brotato/run_state.gd)、[rules/brotato/arena_pickups.gd](../rules/brotato/arena_pickups.gd)、[rules/brotato/shop_system.gd](../rules/brotato/shop_system.gd)、[rules/brotato/arena_snapshot.gd](../rules/brotato/arena_snapshot.gd)（`_valid_swords()`） |
| 新杀招推演兼容 | [rules/brotato/killer_weave.gd](../rules/brotato/killer_weave.gd)：`OPERATORS`、`GU_FORMS`、`GU_NATURE`；[tests/killer_weave.gd](../tests/killer_weave.gd) |
| 起手可选与角色 | [rules/brotato/meta_progress.gd](../rules/brotato/meta_progress.gd)、[app/ui/setup_awaken_view.gd](../app/ui/setup_awaken_view.gd) |
| 绘制、HUD、大厅 | [app/sword_art.gd](../app/sword_art.gd)、[app/ui/battle_renderer.gd](../app/ui/battle_renderer.gd)、[app/battle_motion.gd](../app/battle_motion.gd)、[app/hub/hub_renderer.gd](../app/hub/hub_renderer.gd)、[app/battle_hud.gd](../app/battle_hud.gd)、[rules/brotato/gu_vfx_atlas.gd](../rules/brotato/gu_vfx_atlas.gd) |
| 回归与截图 | [tests/sword_gu.gd](../tests/sword_gu.gd)、[tests/brotato.gd](../tests/brotato.gd)、[test.cmd](../test.cmd)；旧版杀招构建器在 [rules/brotato/custom_km_builder.gd](../rules/brotato/custom_km_builder.gd)；其它交接见 [docs/killer-weave-handoff.md](killer-weave-handoff.md)（本轮未改动） |

## 验证记录

- **无窗口全量（2026-12-29 21:20 `cmd /c test.cmd --capture` 的前半段）**：22 组无窗口全部通过（0 failures），构建检查 `GuWorld 0.2.2 ready: 3 characters, 99 weapons, 104 items, 25 killer moves, 7 arenas`。各套件数字：`brotato 2867`、`gu_combat 199`、`sword_gu 128`、`save_resume 90`、`heroes 410`、`enemy_art 49`、`depth_25d 192`、`transitions 86`、`hub_lobby 56`、`dungeon_core 154`、`dungeon_p0 64`、`dungeon_rules 49`、`dungeon_journey 44`、`refinement_transactions 32`、`combat_regressions 34`、`meta_transactions 73`、`meta_progression 37`、`android_mobile 42`、`killer_weave 1004`、`killer_editor 16750`、`cultivation_ui 25135`、`expedition_ui 9277`，全部 0 failures。`brotato`/`heroes`/`meta_progression`/`android_mobile` 与构建检查仍有既有 `ObjectDB instances were leaked at exit` 警告。
- **剑道单测**：无窗口 `sword_gu checks=128 failures=0`；窗口渲染 `sword_gu --capture` `checks=134 failures=0`，在 `.tools/testdata/Godot/app_userdata/GuWorld/` 生成 6 张实机图 `weapon_ri_{flying_sword,sword_gu,blade_gu}-{0,1}.png`（0=2D，1=2.5D）。覆盖近斩/回剑、剑意与道痕上限、横扫清弹与精材、飞剑锁定/落点/读档/失标取消/双剑/精材、养剑/歇剑、杀招并行、起手与场景渲染；损坏 `sword_flights` 被 `restore()` 拒绝。
- **窗口渲染全量（未通过，待修）**：`cmd /c test.cmd --capture` 在第一条渲染套件 `gu_combat` 即 `GU_COMBAT checks=209 failures=6`，失败项 `capture button in layout 0/1/2`、`F capture through actual input`、`basic guard remains clickable while equipped defense is on cooldown`、`Q falls back to stamina`，后续 8 组渲染套件未执行。隔离 `APPDATA=.tools/sword-render-isolated` 复现同样 6 项；继承 `gu_combat` 加焦点/暂停打印的临时 `.tools/sword-capture-debug.gd` 在 `paused=false focus=true` 时 `GU_COMBAT checks=209 failures=0`。失败截图中心是浅色暂停面板，正常截图为战斗场景；根因指向测试窗口失焦触发 `app/main.gd:85` 的 `get_window().focus_exited.connect(_blur)` → 自动暂停。
- **平衡测量**：`tools/balance_arsenal.gd -- sword` 跑完 `168 weapon/rank probes, 25 killer moves, 0 failed`，输出 `.tools/sword-brotato-data/Godot/app_userdata/GuWorld/balance-arsenal-sword.jsonl`。四转中位数（单体 DPS / 群体 DPS / 耗元）：全体武器 `313.3 / 370.7 / 13.2`，剑蛊 `239.9 / 532.9 / 15.6`，刃蛊 `136.1 / 256.3 / 19.2`，飞剑蛊 `125.4 / 272.8 / 22.0`，冰刃蛊 `158.8 / 238.1 / 11.0`。新蛊高转单体偏低、耗元偏高，是否调整待定。
- `git diff --check` 仅 LF→CRLF 提示，无空白错误。

## 剩余工作与验收

### P0｜收尾（按顺序）

1. **解除渲染测试的失焦暂停并完成带图回归**
   - 在 `tests/gu_combat.gd` 与 `tests/sword_gu.gd::_scene()` 实例化 `Main` 后，断开测试窗口的失焦暂停连接（照抄 `tests/killer_editor.gd:229` 的 `ui.get_window().focus_exited.disconnect(ui._blur)`，注意用实际持有的 `desk`/`ui` 变量）；**保留游戏运行时真实暂停逻辑**。
   - 删除临时文件 `.tools/sword-capture-debug.gd`；可一并清理 `.tools/sword-render-isolated/`。
   - 重跑 `cmd /c test.cmd --capture`，确认 22 组无窗口 + 构建检查 + 9 组渲染（`gu_combat`、`sword_gu`、`save_resume`、`depth_25d`、`dungeon_journey`、`transitions`、`cultivation_ui`、`expedition_ui`、`killer_editor`）全部 0 failures；抽看 `.tools/testdata/Godot/app_userdata/GuWorld/weapon_ri_*.png` 为正常战斗画面而非暂停面板。
   - 验收：全量 `All checks passed`；`git diff --check` 无空白报错。
2. **修复纯外观物品的两处副作用**
   - `rules/brotato/run_state.gd::diverse_path_count()`：遍历 `items.keys()` 时跳过 `cosmetic` 物品（当前会把 `item_ri_sword_pattern` 的 `path: "sword"` 计入流派数量，影响多流派加成；`add_item()` 的熟练度已跳过）。
   - `rules/brotato/custom_km_builder.gd::validate_and_preview()`：在 `raw_aux` 校验时拒绝 `cosmetic` 物品作辅蛊（当前旧版杀招构建器可能把剑纹盘选作辅蛊；新版 `killer_weave.gd` 的 `eligible()` 已排除 cosmetic）。同时确认蓝图中保存的旧配方无法再带入。
   - 补测试：非剑道角色单持剑纹盘时 `diverse_path_count()` 不增加；旧版杀招构建器选剑纹盘作为辅蛊返回明确错误；新版杀招仍排除。
   - 验收：新增断言通过，`tests/sword_gu.gd`、`tests/killer_weave.gd`、`tests/brotato.gd` 保持 0 failures。
3. **复核边界与旧档行为**
   - 飞剑休整计时与读档恢复（`sword_rest_*`、`weapon_cds`、`sword_bait`）；剑意近斩计数是否只由剑蛊近斩触发、HUD `x/3` 显示与实际一致；木桩与普通敌人的磨剑计数差异；同槽重复飞剑蛊与换蛊后 `sword_flights` 清理；旧档（无 `sword_flights`/`sword_bait` 字段）读取。
   - 确认 `close_cut()` 临时写入的 `opts.sword_intent` 不会传给「万剑归宗」投射物（该项是近斩专属临时字段，检查杀招投射物的 `opts` 不携带它）。
   - 验收：为发现的问题补回归测试并全绿。
4. **数值评估（按需调整）**
   - 结合 `balance-arsenal-sword.jsonl` 与真实首波存活/实战（可跑 `tests/gu_combat.gd -- --hunt` 的 7 图场景；本轮未跑 `--hunt`）判断刃蛊、飞剑蛊高转单体偏低与耗元偏高是否需要调整。若改数值，同步 `content/mod/sword_gu.json` 并复跑 `balance_arsenal.gd -- sword` 与测试。
   - 验收：给出保留或调整的结论；调整后 `balance_arsenal` 0 failed、全量测试 0 failures。
5. **同步文档（不动历史交接）**
   - `README.md`：第 48 行「97 蛊虫」→ 99（构建检查为 99 weapons / 104 items）；在「散手与杀招」表补剑蛊、刃蛊、飞剑蛊的右键用法，在已迁入内容补剑道蛊虫/辅助蛊入口说明。
   - `docs/architecture.md`：第 149 行改为 99 项可装备定义、104 条基础物品，并说明 `ModCatalog.load_all` 读取原九张表后再合并 `content/mod/sword_gu.json`；第 163-170 行的测试表补 `tests/sword_gu.gd` 一行（规则、渲染、杀招、起手、读档）。
   - `docs/sources.md`：补一行剑道蛊虫玩法来源（参考 `剑道蛊虫效果与机制.md` 的 13 类玩法，数值/转数表现均为本工程假设）。
   - 不改 `docs/killer-weave-handoff.md` 等用户已有历史交接文档。
   - 验收：文档数字与构建检查一致；相对链接存在。
6. **最终复验与交付状态**
   - 重新执行 `cmd /c test.cmd --capture`、`git diff --check`、`git status --short`，核对本轮新增/修改文件。
   - **不要自行 commit、push 或建 PR**：用户明确说完成后由他把本轮改动连同杀招更新一起提交 PR。交付时用中文汇报已改文件、验证结果与遗留警告，确认工作区保留未提交状态。

### P1｜已知限制（本轮未做）

- 未完成全量渲染回归（见 P0-1），未做用户人工试玩验收。
- 未跑 `gu_combat -- --hunt` 的七图 77 场景首波实战；新增两蛊的数值平衡只做了 `balance_arsenal` 定点测量，尚未判定是否调参。
- 参考文档中的喂食/召回、轮盘选剑、五转 59 只等 MC 专属交互未逐项照搬，已按本游戏现有槽位/商店/杀招体系改写。

## 工作区与提交

`E:\GUWord` · 分支 `main`（跟踪 `origin/main`，HEAD `a250acd`，远端 `guzhenren123/GuWorld`）。本轮无 commit、无 push、无暂存。

- **本轮新增（未跟踪）**：`content/mod/sword_gu.json`、`rules/brotato/sword_gu.gd`、`app/sword_art.gd`、`tests/sword_gu.gd`、`docs/sword-gu-handoff.md`（本文），以及 12 张图标 `art/mod/icons/i_item_ri_sword_{damage,haste,heart,hone,intent,might,nurture,reach,slash}_gu.png`、`art/mod/icons/i_item_ri_sword_pattern.png`、`art/mod/icons/w_weapon_ri_blade_gu.png`、`art/mod/icons/w_weapon_ri_flying_sword.png`。
- **本轮修改的已跟踪文件**：`content/mod/weapons.json`、`rules/brotato/mod_catalog.gd`、`tools/import_local_starter.py`、`tests/brotato.gd`、`rules/brotato/weapon_and_km.gd`、`rules/brotato/cast_scheduler.gd`、`rules/brotato/arena_sim.gd`、`rules/brotato/arena_pickups.gd`、`rules/brotato/canon_combat.gd`、`rules/brotato/stat_aggregator.gd`、`rules/brotato/shop_system.gd`、`rules/brotato/gu_vfx_atlas.gd`、`rules/brotato/meta_progress.gd`、`rules/brotato/arena_snapshot.gd`、`rules/brotato/run_state.gd`、`app/ui/setup_awaken_view.gd`、`app/battle_motion.gd`、`app/ui/battle_renderer.gd`、`app/hub/hub_renderer.gd`、`app/battle_hud.gd`、`test.cmd`。
- **本轮改到的未跟踪旧文件**：`rules/brotato/killer_weave.gd`（新增剑道映射与连催/并催/形态）；它属于用户正在开发的杀招推演改动。
- **临时文件（Git 忽略）**：`.tools/sword-capture-debug.gd`（待删）、`.tools/sword-render-isolated/`、`.tools/sword-brotato-data/`、`.tools/sword-icons.png`、`.tools/testdata/Godot/app_userdata/GuWorld/weapon_ri_*.png`。
- **重要**：工作树还有用户此前大量未提交/未跟踪改动（杀招推演、行旅卷 `app/expedition_*`、`app/compendium/*`、`docs/*handoff.md`、`preview/*`、`README.md`、`docs/tutorial.json` 等）。多个文件（`run_state.gd`、`arena_snapshot.gd`、`battle_hud.gd`、`battle_renderer.gd`、`killer_weave.gd`、`weapons.json`、`tests/brotato.gd`）叠着前几轮改动，提交时务必按文件和代码段区分归属，不要整包回退或 `git add -A`。