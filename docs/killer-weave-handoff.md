# 《杀招推演》交接｜自由蛊序、联动与伏招

## 2026-12-31 · 画布与联动谱（基于 `main` 的 `63481ac`）

- `K` 打开画布，点「联动谱」可查看 24 组双性、4 组三性、同道共鸣与叠印。点选已触发条目可跳到首次触发的出手，自动翻到对应明细页。从招库进入时以选中的招式为准，`Esc` 回到原条目。
- 点选未触发的联动可查看所缺蛊性或试配预览。举例：在狂风蛊 → 火蛇蛊的基础上，持有聚芒蛊并装配冰刃蛊，境界及魂魄允许时可试配「三劫齐临」。方案优先沿用现有蛊和箭头；需要另配时会在确认前说明。只改当前草稿，可撤销，不消耗蛊、真元或熟练度。
- 点一条箭头再选蛊，或将蛊从左栏拖到箭头上，可把该蛊插在两端之间。选中箭头后点「断线」或按 `Delete` 只会移除这条线。换蛊、插蛊时悬停候选项可对照直伤、耗元、凝招、冷却与联动增减。直伤按单体全中估算，不计回响、阵震、灼烧和召唤等追加伤害。
- [联动试配](../rules/brotato/weave_links.gd)按当前可用蛊构造候选，遵守 `weave_planner.gd` 的搜索次数上限，用 `killer_weave.gd` 重新编译、检查上阵限制及实际出手的联动。未找到方案时仍可手动连线。示例中缺失的蛊只作提示。界面见 [联动谱](../app/compendium/killer_guide.gd)、[画布](../app/compendium/killer_canvas.gd)、[编辑器](../app/compendium/killer_editor.gd) 和 [预览](../app/compendium/killer_pages.gd)。

## 历史记录

**2026-12-29 · 行旅卷已接入杀招库。下方的旧版回归记录与待办按当时版本留存。**

行旅卷「杀招推演」可在本局招库中保存多式自创杀招，同时上阵最多 3 式。已上阵的可用招式优先编入战斗快捷栏，原 25 式传承杀招仍可查阅「传承图鉴」。设计参照用户提供的 `F:\魔法工艺-法术构建系统.md`（顺序结算、增幅、特殊施法、后置触发）。

**招库回归**：`cmd /c test.cmd --capture` 通过 21 组无窗口测试、构建检查与 8 组渲染测试。`killer_weave` 963 项、`killer_editor` 无窗口 16750 项／渲染 16777 项均为 0 failures。覆盖三位满后保存、指定替换、卸下、分页、同效果变体、读档、缺蛊阻止换招和战斗只读。部分其他测试及构建检查退出时有 `ObjectDB` 警告。

截图：[满位后保存第四式](preview/weave-book-four.jpg) · [960×600 玄墨鎏金招库](preview/weave-book-960-obsidian_gold.jpg)

## 当前状态

- **入口与草稿**：`K` 打开行旅卷「杀招推演」，波间仍支持数字键 `6`。三个出战位各自保留编辑草稿（仅界面内存）。点「另推一式」清空当前画布，出战位保持不变。「存入招库」仅保存备用招，「保存并上阵」将原招转为备用。战斗中只读，待选破境天赋时禁止编辑或换招。
- **招库**：上阵招在前，备用招按最近存入的顺序分页。可查看连线和逐击预览、指定出战位替换、卸下备用或二次确认忘却。换位时熟练度跟随配方，出战位上的未保存草稿可通过撤销找回。不同用蛊或连线可以分别收藏；仅调整位置或改变画线顺序不会多存一份。出手与增幅相同的变体不能同时上阵。
- **组合规则**：每式 2–6 只不同蛊，容量按转数 1 转 4 / 2 转 5 / 4 转 6。从左往右结算，主动蛊（攻伐 / 控场 / 召唤）每 0.32 秒出手一次。
  - 增幅只加持其右侧所有出手，每加持一层每击多 9 元；常驻任意位置整招生效。
  - 上一击的蛊性传给下一击，与本击、增幅蛊和常驻蛊一起去重结算蛊性效果与联动；重复蛊性只算一次（另有「叠印」）。
  - 连催：下一击 0.16 秒后再击一次（65% 威力），该击耗元 ×1.45；并催：让后两击同时出手（每击 +4 元）。
  - 伏招：置于两段之间；4 秒内冲刺（穿隙 / 镜影蛊）或击杀（猎印 / 偷袭蛊）后以 140% 威力释放后段，超时按 70%；每式至多一道，增幅与催法不能跨段，两段各自结算增幅与传性。
- **蛊性与联动**：12 种蛊性 → 24 组双性联动、4 组三性联动，另有「同道共鸣」（同流派 −18% 冷却）与「叠印」（同蛊性 +20% 威力）。出手形态分爆 / 环 / 斩 / 阵；三转出手蛊有形态强化；控场蛊保留原生控制与目标上限；召唤蛊助战 3.2 秒。
- **实战**：整招一次付费；沿用蓄招、反噬、自动催动、真元折算与冷却规则。上阵后 `refresh_killer_moves()` 把可用的自创杀招排在 `killer_moves` 最前（优先占 1–4 快捷栏）。冷却 = 招式冷却 + 最后一段 `tail`；`woven_jobs` 连同伏招式分支写入 `weapon_runtime`，可随战斗快照/读档恢复。
- **存档与商店**：`run_serializer` 保留出战位 `custom_recipes` 和 `weave_mastery`，另存备用列表 `weave_reserve`（每项为 `recipe`、`mastery`，旧档缺省空列表）。读档重新编译，丢弃非法或重复配方。缺蛊、未装配或转数不足时已上阵配方暂停生效，补齐后自动恢复。仅上阵的自创杀招参与商店缺口推荐与自动催动。
- **编辑页**：左栏持有蛊虫（分页 + 全部 / 出手 / 辅助筛选，点击或拖入槽位，拖拽延迟到抬起才触发）；中栏 6 槽（选中、拖拽/左右按钮调序、右键移除、清空、试配一式、缺蛊置灰）；右栏逐击预览（时机、耗元、蓄招、冷却、首伤、射程/半径、蛊性与联动明细分页）；「联动谱」3 页并高亮当前已触发项；收录 / 还原 / 忘却（二次确认，蛊虫保留）。测试覆盖 1280×800、1366×768 与 960×600 五套配色的边界和文字检查。

## 开发入口

| 要改哪里 | 先看这里 |
|---|---|
| 蛊序编译、角色、蛊性、联动、形态、消耗与冷却 | [rules/brotato/killer_weave.gd](../rules/brotato/killer_weave.gd)：`NATURES`、`LINKS`、`TRIADS`、`TRIGGERS`、`OPERATORS`、`GU_FORMS`、`build()` |
| 伤害换算、出招队列、伏招、三转、召唤/控场/连锁 | [rules/brotato/woven_combat.gd](../rules/brotato/woven_combat.gd)：`resolve()`、`fire()`、`on_dash()`、`tick()`、`_strike()` |
| 编辑页绘制、草稿与 `weave:*` 动作 | [app/compendium/killer_editor.gd](../app/compendium/killer_editor.gd)：`handle()`、`pointer_action()`、`draw()`；[app/compendium/killer_book.gd](../app/compendium/killer_book.gd)：招库列表、选位与卸下 |
| 行旅卷、页面路由、传承图鉴、键鼠输入 | [app/expedition_ui.gd](../app/expedition_ui.gd)、[app/compendium/killer_pages.gd](../app/compendium/killer_pages.gd)、[app/brotato_ui.gd](../app/brotato_ui.gd)、[app/main.gd](../app/main.gd) |
| 卷轴外框（复用行旅卷） | [app/themes.gd](../app/themes.gd) 的 `draw_scroll_sheet()`；依赖未跟踪的 [app/expedition_style.gd](../app/expedition_style.gd) |
| 配方存取、收录/忘却、战斗栏排序 | [rules/brotato/run_state.gd](../rules/brotato/run_state.gd)：`custom_recipes`、`weave_reserve`、`store_killer_move()`、`record_killer_move()`、`equip_reserved_killer_move()`、`unequip_killer_move()`、`refresh_killer_moves()`；[rules/brotato/run_serializer.gd](../rules/brotato/run_serializer.gd) |
| 自创杀招施放/耗元/冷却、战斗 tick、控场与冲刺接入 | [rules/brotato/weapon_and_km.gd](../rules/brotato/weapon_and_km.gd)、[rules/brotato/arena_sim.gd](../rules/brotato/arena_sim.gd)、[rules/brotato/control_gu.gd](../rules/brotato/control_gu.gd)（`apply_woven()`）、[rules/brotato/canon_combat.gd](../rules/brotato/canon_combat.gd) |
| 商店缺口提示与 HUD 倒计时 | [rules/brotato/shop_system.gd](../rules/brotato/shop_system.gd)、[app/compendium/shop_tab.gd](../app/compendium/shop_tab.gd)、[app/battle_hud.gd](../app/battle_hud.gd) |
| 回归与截图 | [tests/killer_weave.gd](../tests/killer_weave.gd)、[tests/killer_editor.gd](../tests/killer_editor.gd)、[test.cmd](../test.cmd)；[tests/folio_theme.gd](../tests/folio_theme.gd) 记录文字边界（本轮补了 `draw_scroll_sheet()`） |

数值起点（平衡前）以源码为准：每击伤害 `22 + min(18, 蛊基础伤害) + 6 × 增幅层数`，单层耗元 `30 + 9 × 增幅层数（+4 并催）`，连催 ×1.45，冷却 `(5 + 0.85 × 蛊数 + 出手数) × (1 − 加速)`（加速上限 45%）。

## 旧版验证与复现

2026-12-29 19:25 交接整理时复跑 `cmd /c test.cmd`（无窗口）：`All checks passed`，构建检查 `GuWorld 0.2.2 ready: 3 characters, 97 weapons, 94 items, 25 killer moves, 7 arenas`。

| 套件 | 无窗口 |
|---|---:|
| `brotato` | 2573 |
| `killer_weave` | 752 |
| `killer_editor` | 4540 |
| `save_resume` | 74 |
| `heroes` | 410 |
| `enemy_art` | 49 |
| `cultivation_ui` | 24069 |
| `expedition_ui` | 9032 |
| `depth_25d` | 192 |
| `transitions` | 64 |

全部 0 failures。`brotato` / `heroes` 与构建检查仍有既有的 `ObjectDB instances were leaked at exit` 警告，不影响退出码。

```powershell
cd E:\GUWord
cmd /c test.cmd                    # 无窗口全量回归
cmd /c test.cmd --capture          # 含窗口渲染与截图（最终版本尚未跑）
git diff --check

# 单跑新套件
$env:APPDATA="$PWD\.tools\testdata"
& '.tools/bin/Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/killer_weave.gd --quit-after 240
& '.tools/bin/Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/killer_editor.gd --quit-after 360
```

**截图**：最后一次窗口渲染 `killer_editor --capture` 在最终伏招改动前，为 `KILLER_EDITOR checks=4549 failures=0`（19:13），产出 `.tools\testdata\Godot\app_userdata\GuWorld\weave-*.png`（`weave-empty/sequence/recorded/guide/triad/legacy/wide` 及 5 套配色的 `weave-960-*.png`）。这些图不含 19:16–19:18 最后一轮伏招、三转强化、控场、商店标签与 HUD 改动，也尚未复制到 `docs/preview/`。

## 旧版交接待办

### P0｜收尾（按顺序）

1. **README 与游戏内教程**：已补行旅卷 `K` 入口、推演、招库收录与换招说明。后续可补伏招示例。
2. **最终版本带渲染回归与截图归档**
   - 运行 `cmd /c test.cmd --capture` 与 `git diff --check`，记录真实结果。
   - 对照新截图复核伏招 HUD、联动谱、三性联动、5 套配色 960×600 和 1366×768 是否裁切、重叠或低对比。
   - 从 `.tools\testdata\Godot\app_userdata\GuWorld\weave-*.png` 选 4–6 张转为 `docs/preview/` 下的 JPG 并在本文档顶部链接；未人工验收前注明。
   - 验收：无窗口与窗口渲染套件均 0 failures；`--check-build` 通过；`git diff --check` 无输出（仅 LF/CRLF 提示可忽略）；截图来自最终代码。
3. **`weapon_runtime.woven_jobs` 损坏存档校验**
   - 现状：[arena_snapshot.gd](../rules/brotato/arena_snapshot.gd) 将 `weapon_runtime` 作为整个 Dictionary 恢复（只校验 `typeof`）；`woven_jobs` 的普通/延迟脉冲 job、伏招 job（`trigger`、`name`、`due`、`kills`、`shots`）及 `shots` 条目没有专用结构校验。正常存读档已由测试覆盖。
   - 改动：恢复时校验 `woven_jobs`（数组、每条为字典、`due`/`damage` 为有限数值、`shots` 为数组、`trigger` 只接受已定义值、必填键齐全；坏数据让 `restore()` 返回 `null`），风格参考同文件 `_unpack_jobs()`。
   - 验收：`tests/killer_weave.gd` 增补损坏 `woven_jobs`（缺键、错类型、坏 `shots`）用例，确保不崩溃且 `restore()` 返回 `null`；`save_resume` 与 `killer_*` 套件保持 0 failures。
4. **人工验收（`play.cmd`）**
   - [ ] 1280×800 与 960×600：按 `6` 进第 6 页；点选、拖入、拖拽调序、右键移除、清空/还原、分页筛选、「试配一式」；核对右栏首伤/耗元/蓄招/冷却与实战一致；切 5 套配色确认文字不重叠或裁切。
   - [ ] 编一个含连催与伏招的配方并收录（测试样例：狂风蛊 → 留刻蛊 → 火蛇蛊 → 冰刃蛊；伏招样例：狂风蛊 → 火蛇蛊 → 穿隙蛊 → 留刻蛊 → 冰刃蛊 → 天元宝莲；4 转三性样例：聚芒蛊 + 狂风蛊 + 定门蛊 + 火蛇蛊 + 冰刃蛊 + 天元宝莲）；验证动画、联动提示、耗元一次扣除、蓄招被打断不扣元不出招、冷却与 HUD 倒计时。
   - [ ] 战斗中测试冲刺或击杀触发伏招（140%），以及 4 秒超时（70%）；中途 F5/F9 确认队列恢复、不重复结算。
   - [ ] 卖掉或卸下关键蛊 → 杀招暂停并在商铺出现「杀招缺口」提示；补回自动恢复；「忘却此式」需二次确认且不吞蛊；旧存档可读。
   - 验收：无脚本报错、无卡死；预览数值与实际一致；窄窗无控件越界/重叠；上述流程全部走通后把结果补记到本文档。

### P1｜已知限制（不在本轮验收内）

- 未做「未持有蛊虫的沙盘试配」：`试配一式` 与蛊虫列表只从实际持有且可用的蛊中选（`_inventory()` / `_suggest()`）。
- 未做完整 20 波的强度与经济平衡模拟；当前只验证了单招结算、顺序与联动、三转/伏招、自动/手动与存读档一致性。
- 尚未经过用户人工验收；最终版本尚无带渲染截图。

## 工作区与提交

`E:\GUWord` · 分支 `docs/transitions-plan` · HEAD `f0b5ba5`，相对上游 `ahead 1, behind 2`。本轮未暂存、未提交、未推送。

- 本功能新增（未跟踪）：`rules/brotato/killer_weave.gd`、`rules/brotato/woven_combat.gd`、`app/compendium/killer_editor.gd`、`tests/killer_weave.gd`、`tests/killer_editor.gd`。
- 本功能改动的已跟踪文件：`app/battle_hud.gd`、`app/brotato_ui.gd`、`app/compendium/shop_tab.gd`、`app/compendium_ui.gd`、`app/main.gd`、`app/themes.gd`、`rules/brotato/arena_sim.gd`、`rules/brotato/canon_combat.gd`、`rules/brotato/control_gu.gd`、`rules/brotato/run_serializer.gd`、`rules/brotato/run_state.gd`、`rules/brotato/shop_system.gd`、`rules/brotato/weapon_and_km.gd`、`test.cmd`。
- 依赖的未跟踪文件（此前任务留下）：`app/expedition_style.gd`（编辑器预加载 `Style`）、`tests/folio_theme.gd`（本轮为 `draw_scroll_sheet()` 改过）。
- 工作树另有此前任务的未提交改动（属性/修炼、行旅卷、商铺安全确认、奖励、转场等），如 `README.md`、`app/compendium/aperture_soul_tab.gd`、`app/tutorial_ui.gd`、`rules/brotato/arena_events.gd`、`rules/brotato/cultivation_v2.gd`、`rules/brotato/soul_system.gd`、`tests/brotato.gd`、`tests/heroes.gd` 等。不要整包回退或 `git add -A`；按文件和代码段审阅归属。
