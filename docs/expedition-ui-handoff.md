# 《行旅卷》｜属性、背包、修炼与杀招

`P` 属性、`I` 背包、`U` 修炼、`K` 杀招共用一张横卷；魂魄和空窍是修炼的两个子页。战斗中开卷会暂停战场。波间商铺 `Phase.SHOP` 代行休整点，允许装配和修炼。成长模式的行旅卷使用只读人物副本。

## 先看实机预览

点击图片查看原尺寸，也可以在本地打开[实机截图画廊](preview/expedition.html)切换画面。图中数值来自测试局。

| 背包 · 分类、排序与装配 | 属性 · 人物、来源与实效 |
|---|---|
| [![背包与装配槽](preview/expedition-inventory.jpg)](preview/expedition-inventory.jpg) | [![属性与修行录](preview/expedition-stats.jpg)](preview/expedition-stats.jpg) |
| **拖动白玉蛊 · 防御空槽高亮** | **装配成功 · 查看当前实效** |
| [![拖动装配](preview/expedition-drag.jpg)](preview/expedition-drag.jpg) | [![已装入防御槽](preview/expedition-drag-equipped.jpg)](preview/expedition-drag-equipped.jpg) |
| **防御槽已占用 · 保留原蛊** | **杀招推演 · 三劫齐临** |
| [![防御槽已占用](preview/expedition-drag-occupied.jpg)](preview/expedition-drag-occupied.jpg) | [![杀招推演](preview/expedition-killer.jpg)](preview/expedition-killer.jpg) |
| **攻二锁定 · 查看开槽门槛** | **从锁槽进入魂魄 · 预览与返回** |
| [![第二攻击槽锁定](preview/expedition-locked-slot.jpg)](preview/expedition-locked-slot.jpg) | [![魂修预览与回背包锁槽按钮](preview/expedition-soul-from-slot.jpg)](preview/expedition-soul-from-slot.jpg) |
| **空窍 · 元海与修炼费用** | **窄窗深色 · 背包** |
| [![空窍修炼](preview/expedition-aperture.jpg)](preview/expedition-aperture.jpg) | [![玄墨鎏金窄窗背包](preview/expedition-inventory-960-obsidian_gold.jpg)](preview/expedition-inventory-960-obsidian_gold.jpg) |

## 拖动装配

1. 波间休整时，按 `I` 打开背包。物品格左上角的六个点表示备用功能蛊，朱砂勾表示已装配。点选仍可查看详情或使用右侧装配按钮。
2. 按住备用蛊向左拖，防御、移动、控制三种槽位中，适配的空槽会高亮。出现「松开装配」时松手，库存减少一只，详情切换到新装配的蛊，并自动保存。
3. 槽位不符或已占用时，页脚会说明原因。拖到槽外松开、按 `Esc`、点右键或按移动端返回键可以取消。切页、失焦或进入后台也会结束拖动。

`app/main.gd` 的 `_inventory_input()` 只接受发起拖动的指针。`app/expedition_ui.gd` 的 `release_drag()` 在松开时按槽位、库存和当前阶段复核，成功后与按钮共用 `exp_equip:` 和 `equip_reserve_gu()`。攻击槽沿用原有开槽规则。

## 卷面与操作

- **卷面与按钮**：深青山水卷首配朱砂印记，选中页签与纸面连成一体。主操作用切角实底双线，返回等辅助操作用细描边，悬停与禁用分别着色。
- **属性**：人物旁显示等级、资质和历练。12 项属性分四组；点选后查看来源、实际生效值、相关攻击蛊的间隔、射程或伤害。保留修行录入口。
- **背包**：左侧四个攻击槽及防御、移动、控制槽；中间为 6 列 × 5 行物品格、九类筛选、独立排序行和数量角标；右侧看详情。格内缩写的长名可在详情换行查看，空分类清除旧详情。备用功能蛊装入适配空槽后，详情跟随新装备，元石不变。
- **魂魄**：查看七阶魂境、魂底、杂浊、魂伤，以及凝炼壮魂、澄魂祛杂、养魂安魄的变化和费用。查看魂境时隐藏确认；施行后展示前后对比，禁用该次确认。
- **空窍**：显示元海、修为和资源变化。仅开放静修、灌注、破境、温养四种动作，预览不扣费。五转隐藏继续破境的操作；破境成功需选天赋时自动合卷进入选择页。本轮沿用既有修炼和装配规则。
- **杀招**：山水星盘作为推演画布，核心与选中节点有外圈和金色菱形标记。保留拖入蛊虫、连线、推演、存入招库及上阵操作。

### 锁槽往返：维护时要保留的行为

1. `I` → 点攻二锁纹 →「查看魂魄 · 预览开槽」。门槛按所选攻槽计算。空槽和锁槽用 `attack_slot:N` 表示攻击行，已装蛊用 `weapon:N` 表示全局武器索引。两者不能混用，否则防御蛊可能被当成攻二。
2. `exp_jump:soul` 与 `exp_return` 要同步 `expedition.page` 和 `study_page`。前者决定画哪页，后者决定谁接收输入。本轮修复了跳转后魂魄页可见、确认操作却仍按背包页处理的问题。
3. 只预览时点「回背包锁槽」，恢复原槽、筛选、排序和滚动位置。测试局中，魂底 80、杂浊 20% 时确认凝炼壮魂，魂底升至 102，扣 14 元石和 1 次魂修；按钮变为「回背包空槽」。返回仍选中攻二，留空待装。
4. 合卷或主动切换一级页签会清除临时返回来源。战斗、奖励和结算只读；待选破境天赋时禁止装配和修炼。

## P0｜待人工验收

已用 Godot 加载 `app/main.tscn`、模拟键鼠输入并抽查渲染截图。尚未通过 `play.cmd` 人工走完以下流程：

- [ ] `cmd /c play.cmd`，在 1280×800 和 960×600 下对照上图。重点看深色主题的小字、数量角标、选中行，以及主操作、返回、禁用三者是否容易辨认。
- [ ] 战斗中按 `I`，确认倒计时停止。试点修炼确认，再用右键合卷，确认未扣费、未触发战斗技能，战斗恢复。
- [ ] 用 `P / I / U / K` 直达四页，`Q / E` 循环切页，再按当前页快捷键或 `Esc` 合卷。方向键切换属性和物品；魂魄页上下选魂修、左右看魂境。鼠标放在背包物品区滚轮逐行滚动。
- [ ] 在休整时走上面的锁槽往返，分别检查只预览和确认开槽。分别用按钮、鼠标拖放和手指拖放装入备用功能蛊，检查库存减一、详情切换和元石不变。拖到已占用的槽位时检查原蛊与备用蛊均保留。
- [ ] `U` → 空窍，对照静修、温养的标价和实际扣费，检查静修本波不可重复；条件满足时验证灌注、破境和强制选天赋。

## 开发入口

| 要改哪里 | 先看这里 |
|---|---|
| 卷首、页签、切角按钮、选中行、字宽与主按钮对比度 | [app/expedition_style.gd](../app/expedition_style.gd) |
| 纸张、轴杆、山景、边框与居中范围 | [app/themes.gd](../app/themes.gd) 的 `draw_expedition_scroll()`，卷轴外框上限 1440×900 逻辑像素 |
| 四页绘制、背包、锁槽来源、空窍 | [app/expedition_ui.gd](../app/expedition_ui.gd) 的 `draw()`、`handle_action()`、`_slot_tier()` |
| 杀招推演与画布 | [app/compendium/killer_editor.gd](../app/compendium/killer_editor.gd)、[app/compendium/killer_canvas.gd](../app/compendium/killer_canvas.gd) |
| 属性、魂境与魂修回执 | [app/compendium/character_book.gd](../app/compendium/character_book.gd)、[app/expedition_soul.gd](../app/expedition_soul.gd) |
| 冻结、切页、输入拦截、滚轮和右键 | [app/brotato_ui.gd](../app/brotato_ui.gd) 的 `_can_study()`、`on_action()`；[app/main.gd](../app/main.gd) 的 `_input()` |
| 既有动作与规则 | [app/compendium_ui.gd](../app/compendium_ui.gd)、[run_state.gd](../rules/brotato/run_state.gd)、[soul_system.gd](../rules/brotato/soul_system.gd)、[cultivation_v2.gd](../rules/brotato/cultivation_v2.gd) |
| 回归与截图 | [tests/expedition_ui.gd](../tests/expedition_ui.gd)、[tests/cultivation_ui.gd](../tests/cultivation_ui.gd) 共用 [tests/folio_theme.gd](../tests/folio_theme.gd) 记录前景文字和边界 |

## 验证与复现

在 Windows 仓库根目录运行。脚本优先使用 `.tools\bin` 下的 Godot 4.8 stable，`--capture` 已包含无窗口回归和构建检查。

```powershell
cd E:\GUWord
cmd /c test.cmd --capture
git diff --check
```

只跑无窗口回归可用 `cmd /c test.cmd`。新增的拖动测试覆盖三类槽位、误放与取消、战斗只读、多指与模拟鼠标、松手前库存或槽位变更，以及自动保存。

### 2027-01-02 横卷重绘与拖动装配

Windows · Godot 4.8：`cmd /c test.cmd --capture` 完成 40 组无窗口测试、构建检查和 14 组窗口渲染测试，结果为 `All checks passed`。构建检查退出时报告 2 个 ObjectDB 实例未释放，单独加 `--verbose` 复测时未复现。

全量测试启动后补了触摸事件顺序和精简视图角标的检查。最终单独运行 `expedition_ui`，无窗口 14,206 项、窗口渲染 14,367 项均通过。窄窗 960×600 下，五套主题分别检查了触摸拖动时的目标高亮与文字边界。另用 Godot 输入队列在 1280×800 和 960×600 下验证鼠标、触摸与系统取消事件；触屏测试使用合成事件，仍需移动设备实测手感。

补充验证覆盖当前图录：在「蛊虫」分类按名称排序，分别拖入 14 种防御蛊、4 种移动蛊、39 种控制蛊，核对装入的蛊、库存和元石；另检查 42 种攻击蛊的已装详情与排版。背包装满多行后，分别在美术视图和精简几何视图中测试滚动到底部再拖动，检查数量角标与首字的间距。成长模式下用两种窗口尺寸逐项点选 12 项属性，确认能切换详情，人物数据保持不变。

实机预览取自 `expedition-*.png`，杀招画面取自 `weave-triad.png`。拖动过程可依次查看 `expedition-drag-start.png`、`expedition-drag.png` 和 `expedition-drag-equipped.png`。

### 2026-12-28 历史回归记录

| 套件 | 无窗口 | 窗口渲染 |
|---|---:|---:|
| `brotato` | 2573 | — |
| `save_resume` | 74 | 77 |
| `heroes` | 410 | — |
| `enemy_art` | 49 | — |
| `cultivation_ui` | 24069 | 24110 |
| `expedition_ui` | 9032 | 9173 |
| `depth_25d` | 192 | 200 |
| `transitions` | 64 | 77 |

构建检查通过：3 名角色、97 件武器、94 件物品、25 个杀招、7 个场地。`git diff --check` 通过，Git 提示部分文件将从 LF 转为 CRLF。

**截图**：`test.cmd --capture` 在 `.tools\testdata\Godot\app_userdata\GuWorld\` 写入 `expedition-*.png` 和 `weave-*.png`。上方 JPG 是其中代表画面的压缩副本。改动布局后可重点复查 `expedition-drag*.png`、`expedition-long-name.png`、`expedition-empty.png`、`expedition-scroll.png`、`expedition-soul-receipt.png` 和 `expedition-open-slot.png`。

- 1280×800、960×600 各覆盖水墨宣纸、墨玉鎏金、竹青护眼、玄墨鎏金、护眼宣纸黄五套配色，另测默认主题 1600×900。窄窗保持 1280×800 逻辑画布。
- `expedition-large-font-*.png` 是窄窗下字体放大 10%、字距加 1 的模拟测试，游戏暂无对应的字体缩放设置。
- 自动检查覆盖按钮越界和重叠、文字估算边界与交叉、主按钮常态文字对比度 ≥ 4.5:1，以及预览、扣费、装配、跨页和输入隔离。未做像素差分。

**复测记录**：首次完整截图队列在 `cultivation_ui` 的 `narrow window preserves the logic canvas` 断言失败，`practice-narrow-*.png` 实际为 1600×900。单跑该套件和随后重跑完整队列均通过，已核对 6 张窄窗图为 960×600。原因尚未定位；若复现，先保留当次截图及 `user://graphics.cfg`，再检查 `tests/cultivation_ui.gd` 设置 `root.size` 后的窗口和逻辑画布尺寸。部分测试退出仍有 `ObjectDB instances were leaked` 警告，未影响退出码，尚未处理。

## P1｜待接入的闯关数据

1. **房间与权限**：由关卡提供房间 ID、房名、清房状态、可执行动作、出口和返回位置。将魂修等额度从按波记录改为按休整点保存，并接入读档。
2. **任务**：「本房无额外任务」是占位文案。需补稳定 ID、作用范围、进度来源、关联物、属性修正、失效条件、交付和结算标记。
3. **库存**：目前从武器、物品、材料、蛊胚、顽石和元石拼出列表。「最近取得」沿用各来源的原有顺序，缺少跨类别获得时间。需拆分定义与实例，补齐稳定 ID、位置、时效和可用动作。
4. **物品动作**：通用补给使用、备用攻击蛊替换、任务物品保护和交付仍待实现。提交动作时统一校验，失败则保留原状态。

## 工作区与提交

`E:\GUWord` · `docs/transitions-plan` · 本地 HEAD `f0b5ba5`。交接时相对本地记录的上游领先 1、落后 2。本轮未暂存、未提交、未推送。

工作区已有属性修炼、商铺安全提醒、交易确认、奖励、转场等多轮改动。接手先看 `git status -sb` 和 `git diff`；新脚本、交接文档及六张 `docs/preview/expedition-*.jpg` 仍是未跟踪文件，普通 `git diff` 看不到。按文件和代码段审阅，尤其留意 `app/expedition_style.gd`、`tests/folio_theme.gd` 两个新增依赖。不要整包回退或直接 `git add -A`。
