# 出征后的属性与修炼界面 · 交接

**2026-12-28 夜（第二轮）｜`E:\GUWord`｜分支 `docs/transitions-plan`（领先 origin 1 个提交）｜基线 `f0b5ba5`｜工作区未提交**

用户原话：「我不要这版UI，删除重做，我要的是出征后的属性，修炼等界面，而不是主界面的改动，不要颠覆初始版本的审美，不要简单美化，你重做」。本轮用户要求「接着做」，随后叫停：「整理交接，不验收」；之后要求「你开始做」，已补完全套回归、逐张看图并清理旧代码。

**接手先看本文件。** `docs/simple-ui-handoff.md` 是已撤掉的主菜单方案，保留作历史参考，不要恢复 `app/ui/`、`nav.simple`、简洁版主菜单或设置开关。全套回归已通过，AI 已看过 12 张预览，**还需用户确认视觉与范围后才能算验收**。

## 一分钟看现状

双击 [play.cmd](../play.cmd)，按原流程选人、出征。战斗中按 `P` 可立即查看属性。波末领取心得和机缘后，按 `2` 查空窍，按 `3` 查魂魄。界面的七张主预览已换成**本轮的实机截图**（1600×900，另有五张临界场景图）。

| 页面 | 已经能做什么 | 实机截图 |
|---|---|---|
| 蛊师属性 | 左页四组共 16 项。右页「属性来源」逐项列出具体辅助蛊名、流派同道、体质和当前魂境，带增减颜色圆点；合计与「按上限/按下限生效」分开显示。四个攻击槽独立两列排布，显示图标、完整蛊名和实际数值。 | [属性册](preview/practice-stats.jpg) |
| 空窍修炼 | 左页看元海、精元折算、阶段耗元、窍壁压力或五转本命蛊。右页有「一修为、二灌注、三破境」三步标记，静修/灌注进度条带预期增长段；灌注时写明「耗多少精元、多少普元」和本次后的剩余蓄元；五转改为「五转修行」页，不再出现灌注和温壁。 | [空窍](preview/practice-aperture.jpg) |
| 魂魄修持 | 魂伤条有 60% 重伤阈值刻度；澄魂会跨过重伤线时整条操作块变朱色醒目提示并直接写「攻伐 -15%」；凝炼晋阶预览新增攻击槽；安魄后仍重伤会明说。 | [魂魄](preview/practice-soul.jpg) |
| 波末选择 | 心得对比当前值和参悟后生效值，可先查来源；护身、生机回转、气运、汲血、射程、会心等预览改用战斗同一套计算。机缘显示心印、道痕、质变门槛和悟道点。 | [心得](preview/practice-upgrade.jpg) · [机缘](preview/practice-insight.jpg) |
| 破境天赋 | 空窍页可预览八项天赋；破境后立即择一，选择后回空窍。只给尚未习得的天赋编号。 | [破境](preview/practice-perks.jpg) |
| 商铺与导航 | 右栏可查属性或直达修炼、魂修、悟道；七页共用固定页眉，操作提示不会挤动下方按钮。窄栏蛊名不再硬截成四字，完整显示。 | [商铺](preview/practice-shop.jpg) |
| 五转与高风险 / 边界场景 | 五转页只留主修熟练度、已刻天赋、调息（温养、酒虫提纯、碎石补元），静修可练到五转巅峰（熟练度上限 5000）；另有澄魂重伤、精元+普元混合灌注、普通资质/元石不足、960×600 窄窗口预览。 | [五转](preview/practice-fifth-rank.jpg) · [澄魂风险](preview/practice-soul-risk.jpg) · [混合灌注](preview/practice-mixed-invest.jpg) · [普通资质](preview/practice-ordinary.jpg) · [窄窗口](preview/practice-narrow-stats.jpg) |

本轮新增的界面行为：

- 属性来源按真实来源命名（如「巨灵意蛊」「月道同道 ×2」「丙等资质」「十人魂」），不再统一写「辅助蛊」「同道蛊虫」「十绝体」「魂魄境界」；同名来源会累加。
- 属性册右页和心得预览的护身承伤、回血间隔、汲血概率、拾取半径与战斗共用 `arena_sim.gd` 的静态函数。
- 蓄元已满后灌注按钮变「已灌满」且不可再点，温壁也禁用并给出原因；修为只差最后一点时（浮点阈值内）不再误收静修费用。
- 魂伤显示不会把 59.98% 四舍五入成 60.0% 而误判重伤，接近阈值时显示 `<60%`。
- 属性册打开时，顶部系统提示暂时让位，不压住书页文字。
- 所有正强调色统一走 `themes.accent_ink()`，保证四套配色下与纸面的对比度不低于 4.5；`txt_center` 和 `draw_wrapped` 改走 `txt()`，便于测试测量每行文字。

## 交互与代码入口

| 入口 | 关键约定 |
|---|---|
| [app/brotato_ui.gd](../app/brotato_ui.gd) · [app/main.gd](../app/main.gd) | `study_page` 取 `""`、`stats`、`perks`。属性册遮住下层命中，战斗暂停计时，合卷恢复原暂停状态。系统帮助或设置先处理；炼蛊投料、解石动画、交易风险确认、波末收尾期间不能打开属性册。`main.gd` 在属性册打开时隐藏 `ui.info` 系统提示。旧 `_draw_levelup()` / `_draw_cultivation_glance()`（229 行）及 `DAO` 依赖已删除，阶段绘制只走 `REWARDS.draw()` 等现有入口。 |
| [character_book.gd](../app/compendium/character_book.gd) · [run_state.gd](../rules/brotato/run_state.gd) | `draw(ui, paint, game, vp)`。`_draw_source()` 画来源列表与合计；`_personal_effect()` 给单项属性写实战解释；`_draw_weapons()` 分开画四个攻击槽，`WEAPON_STATS` 列出受攻蛊数值影响的属性键。`compute_stats(临时属性, 追加流派, 预览选项, StatLedger)` 可选后两参；`StatLedger.record()` 对同名来源累加；`effective()` 取战斗生效值（上限/下限钳制）。 |
| [arena_sim.gd](../rules/brotato/arena_sim.gd) · [rewards.gd](../app/compendium/rewards.gd) | `hp_regen_rate()`、`pickup_radius()`、`lifesteal_chance()`、`armor_damage_multiplier()` 是战斗与界面共用的实数公式；`HP_REGEN_TICK = 1.8`。`rewards._impact()` 用心得后的属性重算上述实效与攻蛊变化，跳过不可用攻击槽；按钮编号由 `pick_action()` 统一。 |
| [aperture_soul_tab.gd](../app/compendium/aperture_soul_tab.gd) · [cultivation_v2.gd](../rules/brotato/cultivation_v2.gd) | `draw_aperture()` 的修炼页拆成 `_draw_practice()`（标题/步骤/静修/进度）、`_draw_breakthrough()`（灌注/破境）、`_draw_wall()`（温壁/提纯/补元）、`_draw_fifth_rank()`、`_draw_recovery()`；`_step_marks()` 与 `_progress()` 画步骤和预期增长段。`CULT.is_peak_complete()` 统一判定「本转巅峰且修为满」；`invest_breakthrough_essence()` 的报价字典新增 `normal_used`、`purified_used`，供预览写明消耗。 |
| [soul_system.gd](../rules/brotato/soul_system.gd) · [compendium_ui.gd](../app/compendium_ui.gd) · [shop_tab.gd](../app/compendium/shop_tab.gd) | `INJURY_DAMAGE_PENALTY = 15`、`injury_label()` 统一重伤文案与临界显示。`draw_soul()` 用真实结算副本算三种魂修结果；`_soul_method()` 统一按钮/禁用/风险样式，澄魂跨线时 `warning=true` 整块标朱色。`handle_action()` 在 `apt_invest` 前先判 `can_invest_breakthrough()`，不可灌注时只提示不扣款；魂修回执带重伤/解除重伤说明。商铺紧凑蛊名改为 12 号字并调整阶数徽记位置。 |
| [themes.gd](../app/themes.gd) · [tests/cultivation_ui.gd](../tests/cultivation_ui.gd) · [test.cmd](../test.cmd) | `accent_ink()` 按纸面与按钮底色选对比度 ≥ 4.5 的强调色；`txt_center()` / `draw_wrapped()` 收口到 `txt()`。测试内 `BookTheme` 记录每行文字的真实矩形，逐帧检查文字都在左右页内且不重叠；本轮新增普通资质元石不足、魂伤临界与澄魂风险、五转与五转巅峰、混合元池灌注、四攻槽长蛊名和 960×600 窄窗场景，并检查四套配色的强调色对比度。 |

操作说明仍在 [README](../README.md#出征后的属性与修炼)。`P`、`Esc` 或右键合上属性册；`Tab` / `Shift+Tab` 移焦，`Enter` 确认。战中和奖励页仅可查阅修行录，波间可直接跳转。

## 验证记录

Godot 4.8 Windows，逻辑画布 1280×800。清理旧函数后已运行 `.\test.cmd` 与 `.\test.cmd --capture`，均输出 `All checks passed`：

| 套件 | 无窗口 | 实机 |
|---|---:|---:|
| brotato | 2573 | — |
| save_resume | 74 | 77 |
| heroes | 410 | — |
| enemy_art | 49 | — |
| cultivation_ui | 22005 | 22046 |
| depth_25d | 192 | 200 |
| transitions | 64 | 77 |

- 启动检查：`GuWorld 0.2.2 ready: 3 characters, 97 weapons, 94 items, 25 killer moves, 7 arenas`；`git diff --check` 无空白错误。
- 仍存在的既有警告：部分测试退出有 `ObjectDB instances were leaked at exit`，Git 有 LF/CRLF 提示（清理旧函数后重跑仍出现）。
- 实机截图共 44 张，在 `.tools/testdata/Godot/app_userdata/GuWorld/practice-*.png`（窄窗 960×600，其余 1600×900）；`docs/preview/practice-*.jpg` 的 12 张预览由这些 PNG 转存。
- 人工逐张看图：12 张预览均已看过，未发现版式压字、重叠或文案异常。**尚未获得用户对视觉和范围的最终确认。** 旧的 `.tools/ui-study/check_practice.gd` 仅上一轮跑过，本轮未重跑；当前由 `tests/cultivation_ui.gd` 的 `BookTheme` 检查文字边界和重叠。

复验命令（项目根目录 PowerShell）：

```powershell
.\test.cmd
.\test.cmd --capture
git diff --check
```

只跑属性修炼流程（无窗口 / 实机截图）：

```powershell
cmd /c 'set "APPDATA=E:\GUWord\.tools\ui-study\data" && .tools\bin\Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/cultivation_ui.gd --quit-after 360'
cmd /c 'set "APPDATA=E:\GUWord\.tools\testdata" && .tools\bin\Godot_v4.8-stable_win64_console.exe --path . --script res://tests/cultivation_ui.gd --quit-after 540 -- --capture --no-transitions'
```

## 验收前检查

- [x] `.\test.cmd` 全套无窗口回归通过（清理旧函数后复跑：`All checks passed`）。
- [x] `.\test.cmd --capture` 全套实机回归和启动检查通过（清理旧函数后复跑：`All checks passed`）。
- [x] AI 逐张看过 `docs/preview/` 的 12 张图，重点核对普通资质、五转、混合灌注、澄魂临界、长蛊名和 960×600 窄窗，未发现异常。
- [ ] 用户确认视觉与范围：沿用初版水墨/书册审美，不改主界面；得到确认前不宣称验收通过。

## 后续优先级与工作区边界

1. **只剩用户最终确认和提交拆分。** 已补完全套回归和逐张看图；如用户对预览无异议，下一步是核对工作区归属后拆提交。若用户提出视觉或文案修改，改完重跑 `.\test.cmd` 与 `.\test.cmd --capture`。
2. **维护清理（已完成）。** `app/brotato_ui.gd` 的 `_draw_levelup()`、`_draw_cultivation_glance()`（229 行）和 `DAO` 依赖已删除；清理后两套全套回归均通过。已否决的简洁版脚本与 `tests/simple_ui.gd` 早已移除，不要恢复。
3. **提交时核对归属（未提交）。** 工作区仍混有此前另一任务的攻击蛊可用性提醒、交易二次确认和白骨乳泉补偿：保留 `rules/brotato/{arena_events,shop_system}.gd`、`tests/brotato.gd` 的相关内容；`app/{brotato_ui,compendium_ui}.gd`、`app/main.gd`、`app/themes.gd`、`rules/brotato/run_state.gd` 有双方改动，需要逐块核对，不要整包覆盖或暂存。
4. **未跟踪文件别漏。** `app/compendium/{character_book,rewards}.gd`、`tests/cultivation_ui.gd`、本文件与 `docs/preview/practice-*.jpg` 是本任务产物；`docs/simple-ui-handoff.md`、`docs/difficulty-numeric-research.md`、`docs/expedition-ui-plan.md`、`docs/ui-preview/`、`ui-preview.html` 和 `.opencode/` 也在未跟踪列表中，提交时不要误带旧方案或临时文件。当前所有改动仍未暂存、未提交、未推送。