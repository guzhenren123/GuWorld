# 界面转场实施交接

## 1. 当前状态

已完成界面阶段转场（T1–T13）和波末收尾。玩家存活到倒计时归零时，战场突然定格，余怪从主角身边向外加速倒下。最后一只怪物的死亡动作结束后，画面淡入墨色，再揭示机缘、宝鉴或通关页。清怪范围不可见。

未实施：

- T14：显示设置面板中的「转场」即时开关（计划中可选项）。
- T15：转场音效（后续项）。

详细任务拆分见 [`transitions-plan.md`](transitions-plan.md)，触发台账见 [`transitions-ledger.md`](transitions-ledger.md)。

## 2. 代码入口

| 文件 | 作用 |
|---|---|
| [`app/phase_transition.gd`](../app/phase_transition.gd) | 独立的 `PhaseTransition` 状态机、计时、笔法几何、题字、印章和确定性抖动 |
| [`rules/brotato/arena_sim.gd`](../rules/brotato/arena_sim.gd) | 最后一次战斗更新完成后、收取地面物品和清空列表前，发出 `wave_cleared` |
| [`app/wave_outro.gd`](../app/wave_outro.gd) | 保留末帧对象及 HUD 数值，计算每只怪物的受击时刻、死亡进度和墨色遮罩透明度 |
| [`app/brotato_ui.gd`](../app/brotato_ui.gd)、[`app/battle_art.gd`](../app/battle_art.gd)、[`app/battle_hud.gd`](../app/battle_hud.gd) | 用原有 2D / 2.5D 绘制路径重绘战场；怪物受击后撤去血条、阴影和预警，播放向外击退、倒下、消散动作 |
| [`app/main.gd`](../app/main.gd) | `_begin_wave_outro`、`_advance_wave_outro` 驱动收尾；`_watch_phase` 接续转场；管理配置、命令行开关与绘制 |
| [`tests/transitions.gd`](../tests/transitions.gd)、[`test.cmd`](../test.cmd) | 阶段、四种笔法、降级、关闭、列传、波末时序、结算一致性与实机关键帧回归 |

## 3. 运行时设计

### 状态键

`Main._screen_tag()` 生成：

- 普通阶段：`none`、`setup`、`awaken`、`wave`、`levelup`、`shop`、`victory`、`defeat`。
- 列传打开时：`<phase>|gallery`，例如 `shop|gallery`。

`_watch_phase()` 每帧比较复合键。底层阶段在列传打开期间变化时，会更新键但保留当前列传进场动画；列传关闭时再从 `gallery` 转入实际阶段。

### 笔法

`PhaseTransition.style_for()` 按目标阶段选择：

- `setup` / `shop`：`scroll`，左右墨片揭示。
- `awaken` / `levelup` / `gallery`：`bloom`，同心锯齿墨环揭示。
- `wave`：`shutter`，上下墨幕揭示。
- `none` / `victory` / `defeat`：`veil`，整屏落墨渐隐。

普通转场时长为 `0.62 s`，战斗特效关闭时为 `0.34 s`。降级模式省去墨点和死亡碎墨，减弱边缘抖动。

### 波末时序

| 步骤 | 完整 | 关闭战斗特效（`V`） |
|---|---:|---:|
| 战场、主角、瞄准点、弹道和怪物定格 | 0.20 s | 0.11 s |
| 从主角向外加速清怪 | 最长 0.74 s | 最长 0.38 s |
| 每只怪物的死亡动作（可重叠） | 0.26 s | 0.14 s |
| 全部消散后淡入墨色 | 0.18 s | 0.10 s |
| 题字渐显并揭示目标页 | 0.90 s | 0.40 s |

`WaveOutro` 按主角到怪物碰撞体最近边缘的世界距离 `d` 计算触及时刻。取 `R = max(480, 最远距离)`，清怪用时为 `sweep × sqrt(d / R)`，对应半径随时间平方增长。距离相同的怪物同时倒下，镜头偏移和透视不影响先后。若最近的怪物也很远，统一减去多余的空等时间，保证第一只在波末后 `0.40 s` 内受击。空场只保留定格和淡入。清怪过程中不绘制扩张圆；机缘页原有的晕染在清怪结束后才出现。

普通波末收尾与揭示合计最长 `2.28 s`，降级最长 `1.13 s`。主角死亡、春秋蝉回溯、读档、手动返回标题都不会触发清怪。

### 输入与状态

`BrotatoUI.tick` 照常结算、写入阶段，`step_wave` 随即自动存档。收尾仅保留即将清空的对象列表和部分 HUD 数值，不读回视口、不推进战斗、不调用击杀逻辑，不增加击杀数、经验或掉落。收尾期间 `_screen_tag()` 及背景音乐仍按 `wave` 处理，结束时才启动一次 `after_wave` 揭示。

战场定格和清怪时，隐藏页面没有可点按钮，`1`–`4` 和 `R` 不会误选升级或重试。`F5` / `F9` 仍可用；成功读档、更换战场或打开教程、设置会结束收尾。进入水墨揭示后，目标页照常接收输入。

### 颜色与确定性

- 墨色：当前主题 `bg_paper` 压暗。
- 金线：当前主题 `border_gold`。
- 印章：当前主题 `cinnabar`。
- 深色主题自动使用米色题字，浅色主题使用当前宣纸色题字。
- 种子：`hash(from + ">" + to + ":" + wave)`；同一阶段和波次生成相同边缘抖动与墨点。

## 4. 配置和开关

配置文件为 `user://graphics.cfg`：

```ini
[ui]
transitions=true
```

设置为 `false` 后跳过波末收尾和全部转场。命令行 `--no-transitions` 对本次运行强制生效，优先于配置文件。`test.cmd --capture` 在存读档、景深用例中关闭转场，在转场用例中保留动画并逐帧推进。

## 5. 验证记录

验证环境：

- Godot `4.8.stable.official.6b1d9928d`
- 可执行文件：`.tools\bin\Godot_v4.8-stable_win64_console.exe`

已执行：

```powershell
.\test.cmd
.\test.cmd --capture
```

两条命令均返回 `0`，并显示 `All checks passed`。

最近一次默认回归结果：

- Brotato：`checks=2563 failures=0`
- Save/Resume：`checks=74 failures=0`
- Heroes：`checks=410 failures=0`
- Enemy art：`checks=49 failures=0`
- Depth 2.5D：`checks=192 failures=0`
- Transitions：`checks=64 failures=0`；另用 `--no-transitions` 验证，`checks=4 failures=0`
- `--check-build`：启动检查通过

截图回归结果：

- Save/Resume：`checks=77 failures=0`
- Depth 2.5D：`checks=200 failures=0`
- Transitions：`checks=77 failures=0`，含停帧像素一致性及揭示前全屏遮挡检查
- 退出码：`0`

`test.cmd --capture` 将波末关键帧写入 `.tools/testdata/Godot/app_userdata/GuWorld/outro-*.png`。另用 26 只怪物录制了两段实机预览，位于 `.tools/shots/wave-outro-levelup.webp` 和 `.tools/shots/wave-outro-shop.webp`。这些文件均为本地验证产物，不随仓库分发。

额外检查了 20 个波次种子、完整和降级两种模式下的机缘、宝鉴、通关揭示，按波次轮换四种画布尺寸，共绘制 7,320 次。晕染起止处已处理内外边缘交叉和共线三角形，绘制日志无错误。

## 6. 已知事项

- Godot 退出时现有测试会显示少量 `ObjectDB instances were leaked at exit` 警告；当前没有 `ERROR:`，所有测试退出码均为 `0`。
- T14 没有加入设置面板，因此玩家可通过 `graphics.cfg` 或 `--no-transitions` 关闭转场。
- 本次没有加入转场音效。
- 评审后已修复 `_draw_shutter` 末帧退化多边形与边框金线、波末纯墨遮挡期输入泄漏、控制蛊就绪态快照冻结、`机缘 → 宝鉴` 副题、落墨印章淡出时机，以及春秋蝉回溯与同阶段 `F9` 读档的转场触发，并补齐了 `shutter` 逐帧推进、`graphics.cfg` 持久化与主题字色测试。

## 7. 建议接续顺序

1. 调整波末节奏时，先改 `wave_outro.gd` 的 `FREEZE / SWEEP / DEATH / COVER`；题字及揭示时长由 `phase_transition.gd` 的 `WAVE_HOLD / WAVE_DURATION` 控制。普通界面的时长独立。
2. 若决定实施 T14，把 `transitions_enabled` 作为设置面板参数传入 `draw_settings()`，动作即时更新 `transition.enabled`，并经 `_save_graphics()` 写入 `[ui] transitions`。
3. 若实施 T15，在 `Main` 的阶段观察点接入短音效，避免在 `PhaseTransition.draw()` 内播放声音。
