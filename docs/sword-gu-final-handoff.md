# 剑道蛊虫收尾交接 · 2026-12-29

**飞剑已用 GDScript 独立绘制，飞剑蛊图标位按要求留空。** 本文接续[原交接](sword-gu-handoff.md)，更新其中的图标数量、失焦暂停、边界测试和平衡结论。原交接和[杀招推演交接](killer-weave-handoff.md)保留原文。

工作区 `E:\GUWord`，分支 `main`，基线 `a250acd`。当前改动未暂存、未提交、未推送，未建 PR。**由用户与杀招推演更新一并提交。**

## 当前状态与剩余工作

**任务已完成：飞剑独立绘制、飞剑蛊图标留空、原交接全部 P0 收尾项均已完成，最终全量回归 `All checks passed`（2026-12-29 22:05）。** 原交接 P0-1～P0-6 已全部关闭，只剩用户侧两项：

1. **真人试玩验收（唯一未完成的验证）**：按下方「试玩入口」实际游玩，重点确认——飞剑蛊在选人、商铺、行旅卷、战斗 HUD、杀招界面都只有空图标位，不出现「拳」、首字或其他蛊虫图标；剑身、护手、剑迹在 2D 与 2.5D 下正常，关闭装饰特效后仍可见；锁点蓄势、目标移动落空、目标消失取消伤害、每六斩歇剑与剑饵免休整均符合预期。发现问题按「修复与维护入口」定位并补回归测试。
2. **提交（用户执行，不要代办）**：由用户把本轮改动与杀招推演更新一并 commit / push / PR；混合文件按「合并前核对」逐代码段核对，不要整包回退或一键暂存。

验收：试玩无阻断问题（或问题修复后 `cmd /c test.cmd --capture` 复跑 `All checks passed`）；`git diff --check` 无空白错误；工作区保持未暂存、未提交、未推送。

## 先看这三处

1. **图标与剑身**：[sword_gu.json](../content/mod/sword_gu.json) 中 `weapon_ri_flying_sword.icon` 必须保持 `""`。选人、商铺、行旅卷、战斗 HUD 和以飞剑为核心的杀招均保留空位。名称、冷却、剑饵和状态提示照常显示。不要补其他蛊虫图标、首字或「拳」。[sword_art.gd](../app/sword_art.gd) 的 `draw_blade()` 以多边形和线条绘制剑刃、剑脊、金色护手、剑柄与宝石；`draw_flights()` 处理环绕、切入、蓄势、归位和歇剑，`draw_volley()` 绘制剑蛊回剑与万剑归宗。剑纹盘将默认青色剑迹改为紫色。关闭装饰特效后剑身仍可见。
2. **试玩入口**：选白凝冰带飞剑蛊或剑蛊，黑楼兰带刃蛊。主菜单按 `E` 进青茅大厅，朝木桩按住左键，按 `F7` 切换 2D / 2.5D。战斗中右键优先可用的正式杀招，随后尝试御剑、飞剑重斩或横扫。飞剑锁点后蓄势 0.16 秒，目标移动可躲开，目标消失会取消伤害。每六斩歇剑 2 秒，养剑蛊可消耗剑饵免休整。
3. **资源清单**：原交接写的 12 张新增图标现为 **11 张**，即 `art/mod/icons/i_item_ri_sword_*.png` 十张和 `art/mod/icons/w_weapon_ri_blade_gu.png` 一张。原飞剑 PNG 仅备份在被忽略的 `.tools/w_weapon_ri_flying_sword.png`，不要放回资源目录或纳入提交。目录加载结果：3 位蛊师、99 项可装备定义、104 件物品、25 门杀招、7 张地图。

## 修复与维护入口

| 范围 | 处理方式与入口 |
|---|---|
| 战斗与大厅 | [战斗渲染](../app/ui/battle_renderer.gd)和[大厅渲染](../app/hub/hub_renderer.gd)共用剑身绘制，跳过飞剑蛊的常规浮游图标。[大厅控制器](../app/hub/hub_controller.gd)在传统 2D 模式也调用 `begin_frame()`，修复首次进入时画面缺失、切换视图后沿用旧投影的问题。 |
| 换蛊、歇剑、读档 | [剑道规则](../rules/brotato/sword_gu.gd)按槽跟踪实际武器实例。同名同转替换也清除旧锁点、歇剑、剑意、剑阵计数与冷却。[现场存档](../rules/brotato/arena_snapshot.gd)在保存前同步槽位，恢复时重建实例引用。旧档可缺省飞剑和剑饵字段；损坏的飞剑数据会被拒绝。[局内存档](../rules/brotato/run_serializer.gd)清除旧锁货残留的飞剑图标。 |
| 剑意与磨剑 | [战斗 HUD](../app/battle_hud.gd)显示已蓄次数 `0/3 → 1/3 → 2/3 → 0/3`。只有剑蛊近斩命中蓄意，第三剑的独立剑劲不传给同次万剑归宗。木桩可试剑意，不积累磨剑道痕。 |
| 外观与杀招 | 剑纹盘不计入[流派数量和熟练度](../rules/brotato/run_state.gd)，[旧版构建器](../rules/brotato/custom_km_builder.gd)拒绝用它预览、保存、导入蓝图，旧配方保持停用。[新版推演](../rules/brotato/killer_weave.gd)同样排除纯外观物品；捷剑蛊为「连催」，剑心蛊为「并催」。 |
| 失焦暂停 | 仅在 [gu_combat.gd](../tests/gu_combat.gd) 和 [sword_gu.gd](../tests/sword_gu.gd) 中断开测试窗口的 `_blur` 连接。真实游戏仍由 [main.gd](../app/main.gd) 处理失焦暂停。 |

## 验证与平衡

- **带图回归（最终）**：2026-12-29 22:05 `cmd /c test.cmd --capture` 全部通过，末尾 `All checks passed`：22 组无窗口全部 0 failures，构建检查 `GuWorld 0.2.2 ready: 3 characters, 99 weapons, 104 items, 25 killer moves, 7 arenas`，9 组窗口渲染全部 0 failures（`gu_combat 209`、`sword_gu 244`、`save_resume 93`、`depth_25d 200`、`dungeon_journey 59`、`transitions 99`、`cultivation_ui 25176`、`expedition_ui 9418`、`killer_editor 16777`）。该轮复验在最后一次代码改动之后运行，覆盖最终代码。
- **剑道定向**：无窗口 198 项；960×600、1600×900 窗口各 244 项，均为 0 失败。实机像素断言检查主副剑的剑刃与护手、木桩锁点、回剑及两个 HUD 图标位。另在两种尺寸下抽查选人、锁货商铺、装配栏、背包和详情页，分别 12 项通过。
- **七图首波**：`--hunt` 原有 77 个捕获场景通过；`--sword-hunt` 另跑 5 种起手 × 7 图 × 3 种子，共 105 场。两项合跑 `GU_COMBAT checks=311 failures=0`。每种起手在每张图均至少一次捕获并存活。剑蛊存活 21/21；飞剑蛊 17/21 → 20/21，刃蛊 19/21 → 20/21。飞剑蛊在狐仙福地种子 836 捕获后阵亡，刃蛊在青茅山种子 817 捕获前阵亡。
- **定点测量**：168 项武器与转数测量、25 门杀招，0 失败。刃蛊与飞剑蛊耗元权重调为 `0.75`，提高基础伤害并缩短冷却；四转单次耗元分别从 19.2、22.0 降至 13.1、15.9。对照数据见[平衡记录](balance.md#剑道起手与四转定点对照)。高转单体伤害仍低于全体中位数，首波结果不能推断完整 20 波的组合强度。
- **注意**：部分既有套件及构建检查偶发 `ObjectDB instances were leaked at exit` 警告。`git diff --check` 无空白错误，Git 会提示部分文件下次写入时 LF 转 CRLF。尚未进行真人试玩验收。

### 复跑与截图

在仓库根目录用 PowerShell 运行。`test.cmd` 会隔离玩家存档；单跑时也请指定 `APPDATA`。

```powershell
cmd /c test.cmd --capture
$env:APPDATA = "$PWD\.tools\testdata"
$godot = '.tools\bin\Godot_v4.8-stable_win64_console.exe'
& $godot --path . --script res://tests/sword_gu.gd -- --capture --no-transitions
& $godot --headless --path . --script res://tests/gu_combat.gd -- --hunt --sword-hunt
& $godot --headless --path . --script res://tools/balance_arsenal.gd -- sword
git diff --check
git status --short
```

全量截图在 `.tools/testdata/Godot/app_userdata/GuWorld/`，后缀 `-0` 为 2D，`-1` 为 2.5D：

- `weapon_ri_{flying_sword,sword_gu,blade_gu}-{0,1}.png`：战斗双剑、近斩和横扫。
- `hub-{orbit,locked,volley}-{0,1}.png`：大厅待机、锁定木桩和剑蛊回剑。
- 额外 UI 抽查图保留在 `.tools/sword-render-{isolated,compact}/Godot/app_userdata/GuWorld/sword-ui-{setup,shop,inventory}.png`。这些是本地抽查结果，全量脚本只生成前两组剑道图。

## 合并前核对

- 新增源文件重点核对 `app/sword_art.gd`、`content/mod/sword_gu.json`、`rules/brotato/sword_gu.gd`、`tests/sword_gu.gd` 和上述 11 张图标。未跟踪文件不会出现在普通 `git diff` 中。
- `rules/brotato/killer_weave.gd`、`app/expedition_ui.gd` 属于并行的杀招推演与行旅卷工作，内含本轮兼容修改。`arena_snapshot.gd`、`run_state.gd`、`run_serializer.gd`、`battle_hud.gd`、`battle_renderer.gd`、`tests/brotato.gd` 等也有多轮改动，合并时按代码段核对。不要整包回退或一键暂存工作区。
- 说明已同步至 [README](../README.md#散手与杀招)、[架构](architecture.md#内容和工具)、[来源](sources.md)和[平衡](balance.md)。临时调试脚本已清理，`.tools/` 中的缓存、备份和测量输出无需提交。
