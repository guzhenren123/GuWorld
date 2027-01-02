# 简洁界面与导航优化 交接

> 原会话：`play.cmd 界面精简与导航优化`（工作目录 `E:\GUWord`，导出 `play-cmd.json`）。会话在「整理交接」时触发 250K 上下文上限中断，结论全部收在本文件；新会话无需再读 6 MB 的导出 JSON。

## 1. 当前状态

**已落地并接入默认路径**：`play.cmd` 启动的游戏默认进入新的简洁界面（`nav.simple=true`、`nav.hints=true`），保留经典界面，可在设置中一键切换。

- 新界面模块全部在 [`app/ui/`](../app/ui)：`page.gd`（基类与绘制/命中工具）、`opening.gd`（标题/出征/开窍/列传/出身）、`rewards.gd`（机缘/属性/结算/战报）、`options.gd`（暂停/帮助/设置）、`market.gd`（商铺/侧页详情/背包/商行/警告）、`camp.gd`（波间七页与固定页眉页脚）、`craft.gd`（炼蛊）、`paths.gd`（流派天赋/刻印/杀招图鉴）、`battle.gd`（极简战斗 HUD）、`navigation.gd`（路由、侧页栈、快捷键、阶段分发）。
- 设置与配置：`graphics.cfg` 的 `[ui] simple`、`[ui] hints`，由 `app/main.gd` 的 `_load_graphics()` / `_save_graphics()` 读写。经典界面的设置头部新增「切换简洁界面」（`set_simple:1`），简洁界面设置里有 `set_simple:0` 返回经典。
- 回归测试：新增 [`tests/simple_ui.gd`](../tests/simple_ui.gd)，已加入 `test.cmd` 的默认队列与 `--capture` 队列。
- 默认回归（会话内最近一次，交接时复核 `--check-build` 与 `simple_ui` 结果一致）：

| 套件 | 结果 |
|---|---|
| simple_ui | `checks=18913 failures=0` |
| brotato | `checks=2573 failures=0` |
| save_resume | `checks=74 failures=0` |
| heroes | `checks=410 failures=0` |
| transitions | `checks=64 failures=0` |
| `--check-build` | `GuWorld 0.2.2 ready: 3 characters, 97 weapons, 94 items, 25 killer moves, 7 arenas` |

`enemy_art`、`depth_25d` 本轮未单独跑；完整 `.\test.cmd` 与 `.\test.cmd --capture` 未在会话内整体跑完。

**未完成**（详见 §5）：截图视觉巡检未收尾；文本溢出测量脚本 `.tools/ui-tests/measure.gd` 刚写好还没运行；README 没有更新；没有提交。

## 2. 代码入口

| 文件 | 角色 | 归属 |
|---|---|---|
| `app/ui/*.gd`（10 个新文件） | 简洁界面全部绘制、交互、路由 | 本任务新增 |
| `app/ui/navigation.gd` | `simple` / `hints` 开关、`sheets` 侧页栈、`handle()` 动作分发、`shortcut()` 快捷键、`draw()` 阶段分发、`hud()` 战斗 HUD | 本任务新增 |
| [`app/brotato_ui.gd`](../app/brotato_ui.gd) | 增加 `nav` 实例；`dispatch()` 先交给 `nav.handle()`；`on_action()` 后调 `nav.after_action()`；`render()` / `draw_ui()` / `_draw_battle_hud()` 在 `nav.simple` 时走新绘制；`start_setup/start_new_run/open_save/back_title` 调 `nav.reset()`；按钮透传 `mouse_only` | 本任务改（另有并发改动，见 §4） |
| [`app/main.gd`](../app/main.gd) | 配置读写 `simple`/`hints`；右键→`nav.shortcut(KEY_ESCAPE)`；F1 在简洁模式切换帮助；F10 在主菜单关闭配色/设置；`Tab` 在简洁模式按绘制顺序反向遍历并跳过 `mouse_only`；`Enter`/`KP_Enter` 激活；波末期间只屏蔽 `1–7/R/N/Q/E/I/←/→`；`_has_wave_overlay()` 计入 `nav.sheets`；焦点描边 | 本任务改 |
| [`app/tutorial_ui.gd`](../app/tutorial_ui.gd) | 经典设置头部加「切换简洁界面」按钮 | 本任务改 |
| [`tests/simple_ui.gd`](../tests/simple_ui.gd) | 默认简洁模式的完整实机流程回归 + `--capture` 截图 | 本任务新增 |
| [`tests/brotato.gd`](../tests/brotato.gd) | `_test_ui_and_screenshots()` 开头设 `nav.simple=false`，让旧界面的几何/命中用例继续覆盖经典模式 | 本任务加 1 行 + 并发改动 |
| [`tests/heroes.gd`](../tests/heroes.gd) | `_run()` 设 `bt.nav.simple=false`，保留对经典标题头像坐标的覆盖 | 本任务加 2 行 |
| [`test.cmd`](../test.cmd) | 把 `simple_ui` 加入默认与 `--capture` 队列 | 本任务改 |

## 3. 新界面结构（接手须知）

- **阶段分发**（`navigation.gd::draw`）：`NONE/SETUP/AWAKEN` → `opening.gd`；`WAVE` → `game._draw_wave()`，HUD 走 `navigation.hud()`；`LEVELUP` → `rewards.choices()`；`VICTORY/DEFEAT` → `rewards.result()`；`SHOP` → `ref_ui` 打开时画炼蛊环，否则 `camp.draw_camp()`。全局浮层优先：帮助（`tut_ui.tutorial_open`）> 设置/配色 > 商店警告（`comp_ui.pending_safety` 或 `unarmed` 侧页）> 侧页栈 > 阶段页。
- **侧页栈**：`nav.sheets: Array[String]`，`top()` 取栈顶。`sheet:xxx` 入栈；`sheet_back` 退一级；`sheet_close` 清空；设置/帮助/配色打开时 `sheet_back` 关闭它们回到原选择。侧页打开时底层快捷键被拦截（`unarmed`/确认弹窗期间 `next_wave` 不可点）。已接侧页：`stats`、`report`、`bag`、`offer:N`、`shang`（商家坊市）、`menu`、`preparation`、`souls`、`paths_all`、`transfer`、`materials`、`embryos`、`reverse`，出征系 `weapons`/`arenas`/`seed`/`difficulty`/`paths`/`bodies`/`body:<id>`（见 `opening.gd::details`）。
- **波间七页**（`camp.gd::TABS`）：`0 商铺 · 1 空窍 · 2 魂魄 · 3 流派 · 4 炼蛊 · 5 杀招 · 6 顽石坊`。顶栏页签位置、元石余额、蛊虫（背包）、「下一波」在七页间位置固定（`simple_ui.gd` 用 `fixed footer on tab N` 校验）。
- **快捷键**（`navigation.gd::shortcut`）：
  - 全局：`F1` 帮助/关闭帮助；`F10` 设置/关闭；`Esc` 顶层逐级后退（侧页→上一级；商铺首页→`menu` 侧页）。
  - 波间：`1–7` 切页；`←/→/Q/E` 循环切页；`Esc` 在非首页回商铺；`I` 背包；`N` 下一波；侧页打开时 `Esc` 退一级、难度侧页 `1–4` 选难度。
  - 战斗：`Esc` 暂停/继续；暂停或结算等页面 `Tab`/`Shift+Tab` 移焦点、`Enter` 确认（绘制顺序，`mouse_only` 按钮不进焦点）；`F1` 帮助会冻结战斗。
  - 出征：`Esc` 返回标题；开窍：`Esc` 回出征。
- **商店警告与二次确认**：`shop_buy` 在 `combined`/`replaced` 时先弹 `offer:N` 详情侧页；确认后若规则层产生 `comp_ui.pending_safety`，由 `market.warning()` 画确认框，`Esc` 走 `gu_warning_cancel`、`Enter`/`Space` 走 `gu_warning_confirm`。`next_wave` 前若 `run.count_usable_attack_weapons(run.weapons)==0` 且无待选天赋，弹 `unarmed` 警告侧页。
- **配置默认值**：`navigation.gd` 里 `simple := true`、`hints := true`；`main.gd` 读 `ui/simple`、`ui/hints` 缺省也为 `true`。

## 4. 并发任务边界（重要）

原会话进行中，同一工作区被**另一个任务**同时修改（未提交），本任务的补丁刻意保持窄范围，两边的改动都在工作树里，**不要回退/覆盖其中任何一边**：

- 另一任务的改动（不要当成垃圾清理）：
  - `app/compendium_ui.gd`：新增 `pending_safety` 状态、`_execute_shop_buy/_execute_combine/_execute_sell/_execute_dismantle` 及 `gu_warning_confirm` / `gu_warning_cancel` 等二次确认流程（商店购买、合炼、出售、分解的「失去攻击蛊」警告）。
  - `rules/brotato/run_state.gd`：`can_activate_weapon_entry`、`count_usable_attack_weapons`、`attack_loss_warning` 等。
  - `rules/brotato/shop_system.gd`：`shop_attack_warning()` 等。
  - `rules/brotato/arena_events.gd`、`tests/brotato.gd`：白骨乳泉补偿（「乳泉」满攻击栏位时给 +18 元石补偿）、警告相关用例。
  - `app/brotato_ui.gd` 中 `on_key` 的 `pending_safety` 按键段（`Esc` 取消已由本任务的 `nav.shortcut` 接管；`Enter/Space` 确认仍在 `brotato_ui.on_key` 和 `navigation.shortcut` 各有一份）。
- 本任务与它重叠的文件：`app/brotato_ui.gd`、`tests/brotato.gd`、`app/compendium_ui.gd`（仅被读取，未改）。提交前按改动来源拆分或与用户确认归属。
- 未跟踪但不属于本任务、不要动：`.opencode/`、`docs/difficulty-numeric-research.md`、`docs/ui-preview/`、`ui-preview.html`（后两者是上一轮的独立 HTML 设计原型与说明，新界面取其思路落地到 Godot）。
- Git：分支 `docs/transitions-plan`，领先 `origin/docs/transitions-plan` 1 个提交（`f0b5ba5 feat: 界面阶段转场与波末收尾（T1–T13）`）；本任务**没有提交**，改动都在工作区。`git diff --check` 干净（仅 LF/CRLF 换行提示）。

## 5. 剩余工作

1. **运行文本测量并修版面**（会话中断时正在做）：
   - 已写入 `.tools/ui-tests/measure.gd`（继承 `tests/simple_ui.gd`，改写 `txt/txt_center/draw_wrapped` 记录每帧每行的 `[x, y, advance, size, text, color]`，`_finish()` 写到 `res://.tools/ui-tests/measure.json`），**尚未运行过**，输出文件也不存在。
   - 参考命令（脚本在隐藏目录，若 `res://.tools/...` 加载不到就传绝对路径；未验证）：
     ```powershell
     cmd /c 'set "APPDATA=E:\GUWord\.tools\ui-tests" && .tools\bin\Godot_v4.8-stable_win64_console.exe --headless --path . --script "E:\GUWord\.tools\ui-tests\measure.gd" --quit-after 360'
     ```
   - 用 `measure.json` 找超出容器宽度/重叠的行，回到 `app/ui/*.gd` 调字号、缩短文案或加 `paragraph()` 换行。已知长文案样本：`content/mod/items.json` 与 `weapons.json` 的 `description` 最长 77 字（会话末尾用 node 查过），侧页/商店卡片最容易溢出；另外检查了三套主题配色（`eyecare_paper` 护眼宣纸黄 `#f3ecdc`、`eyecare_bamboo` 竹青护眼 `#e4efe6`、`obsidian_gold` 玄墨鎏金 `#0f151a`）。
2. **实机截图巡检**：59 张 `simple-*.png` 已生成在 `.tools/ui-shots/Godot/app_userdata/GuWorld/`，并做了 9 张一组的拼图 `overview0.jpg` … `overview6.jpg`。会话中断前只做了灰度/尺寸抽查，**没有记录任何结论**，需要逐张看：文字截断/溢出、按钮遮挡、留白与对齐、字号层级、警告/侧页/结算等长尾画面、三套配色对比度。改完重跑 capture 再检查。
3. **文档**：`README.md` 仍是旧说明（第 53 行还写「F6 切换战斗 HUD，默认使用 A 墨玉极简」，第 32 行只提七章教程/配色；`[ui]` 配置只写了 `transitions`）。补：默认简洁界面、F1/F10/`Esc`/`Tab`/`Enter`/`1–7`/`←→`/`I`/`N` 操作、`graphics.cfg` 的 `[ui] simple=false` 或设置里切回经典、`--capture` 新截图名。可选：新建 `docs/simple-ui.md` 说明页面结构（对齐 `docs/transitions-handoff.md` 风格）。
4. **完整回归**：改完版面后跑 `.\test.cmd` 与 `.\test.cmd --capture`（后者需要图形窗口），确认 `All checks passed`、无 `ERROR:`，再 `git diff --check`。
5. **提交**：与用户确认分支与归属后提交；注意工作树混有 §4 的并发改动与未跟踪原型文件，不要整包 `git add -A`。

## 6. 验收标准

- 默认启动即新界面：`navigation.gd` 默认 `simple=true`；`simple_ui.gd` 断言 `Navigation.new().simple`、无存档时标题只有 4 个按钮且没有 `load`、`Tab` 首焦点是主按钮、`Enter` 进入出征。
- 各子界面切换灵活：波间七页共用顶栏页签 + 固定「元石 / 蛊虫 / 下一波」；`1–7`、`←/→/Q/E`、`I`、`N`、`Esc` 生效；侧页打开时底层快捷键被隔离（`N`/数字键不会穿透），`Esc` 只退一级；`F1`/`F10` 从任意处打开并返回原选择。
- 命中与布局自检（`simple_ui.gd::frame()` 每帧执行）：简洁模式下所有按钮矩形都在视口内；非 `mouse_only` 按钮的中心点不被更早的按钮覆盖；`click()` 断言目标存在且可用。
- 完整流程通过：标题→出征（选人/列传/三侧页切换/难度/种子/出征）→开窍（选流派/体质/确认）→战斗（HUD≤6 个动作、`hud_more` 展开、暂停、帮助冻结战斗、暂停存档回标题再「继续」恢复为暂停态）→击杀/升级四选一（侧页打开时数字键不误选）→洞见→商铺（锁定/刷新、背包、七页切页与侧页、顽石坊开石、合并先预览再确认、`Esc` 取消不扣费、确认只扣一次、无攻击蛊弹 `unarmed`）→下一波→战败/通关（战报侧页）→切回经典（`set_simple:0`）→`F10` 再切回并写入 `cfg`。
- 回归不破：`brotato`、`save_resume`、`heroes`、`enemy_art`、`depth_25d`、`transitions`、`--check-build` 全绿；`.\test.cmd` 与 `.\test.cmd --capture` 退出码 0。
- 视觉：59 张截图无文字溢出/截断/重叠，三套配色都清晰可读。

## 7. 常用命令

```powershell
cd E:\GUWord

# 启动检查
cmd /c 'set "APPDATA=E:\GUWord\.tools\ui-tests" && .tools\bin\Godot_v4.8-stable_win64_console.exe --headless --path . --quit-after 8 -- --check-build'

# 简洁界面回归（headless）
cmd /c 'set "APPDATA=E:\GUWord\.tools\ui-tests" && .tools\bin\Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/simple_ui.gd --quit-after 360'

# 实机截图（需要图形环境，输出到 user://simple-*.png，即下方 shots 目录）
cmd /c 'set "APPDATA=E:\GUWord\.tools\ui-shots" && .tools\bin\Godot_v4.8-stable_win64_console.exe --path . --script res://tests/simple_ui.gd --quit-after 540 -- --capture --no-transitions'

# 全量回归
.\test.cmd
.\test.cmd --capture
```

- 截图目录：`E:\GUWord\.tools\ui-shots\Godot\app_userdata\GuWorld\simple-*.png` 与 `overview*.jpg`。
- 测量脚本：`E:\GUWord\.tools\ui-tests\measure.gd`（→ `.tools\ui-tests\measure.json`）。
- Godot 4.8.stable，1280×800 逻辑画布；`cam` 截图脚本可参考 `.tools/ui-study/capture.gd`。
- 旧版 `ObjectDB instances were leaked at exit`（AudioStreamMP3 ×2）是既有退出警告，不是本任务引入。

## 8. 建议接续顺序

1. 先跑 `measure.gd` + 看 `overview*.jpg` 列表式记录问题（页面 / 行文本 / 右边界 / 处理方式）。
2. 按记录修 `app/ui/*.gd` 文案与布局，每改一批重跑 `simple_ui` 与 capture。
3. 补 README 说明，跑全量回归与截图回归。
4. 跟用户确认提交范围（与 §4 并发改动分开），提交到合适分支。