# 《江底有天》Q 独立验收 · Q01～Q05

本页对应[任务书 §3～5](../../docs/growth-room-tasks.md) 的 Q01～Q05。输入重放、规则遍历与故障注入分别记录。没有真人、窗口或真机触控结论，Q06～Q12 和 `test.cmd` 另有分工。

2027-01-02 批次 `F:\GUWord-TempCache\Q-BC-20270102`，以只读 `candidate` 为准，`candidate-sha256.csv` 指纹 `93A02436E324B2613C926231E26671808BF0ADA561CCB97D61E2943314BD58C2`。本批命令、结果、失败现场及存档索引见批次目录 `evidence\Qb\reply-Qb.md`。下方仓库内 `evidence/` 是旧 A 列历史，须按批次区分。

## 旧 A 列证据

**2027-01-01 · A 列通过。** [中文回交](evidence/Q-A.md) · [命令、退出码与指纹](evidence/results.txt) · [候选清单](evidence/inputs.sha256) · [旧整场景 783/0](evidence/growth_x.log) · [主场景旅程 261/0](evidence/growth_rooms_journey.log) · [四档备份](evidence/saves.zip)

同一份旅程日志中，`OPEN → COMPLETE` 连续记录为 [v1 第 8～26 行](evidence/growth_rooms_journey.log#L8-L26)、[下井返回第 29～50 行](evidence/growth_rooms_journey.log#L29-L50)、[宝匣第 53～186 行](evidence/growth_rooms_journey.log#L53-L186)、[元矿第 189～323 行](evidence/growth_rooms_journey.log#L189-L323)。各段前两行是大厅和档位操作。受控空场、占点单列在第 4～5 行。

## 复跑

在本批次 `Qb-BC` 目录中，用不同目录名保存每次运行。先从基线构造完整副本 `project`，在副本中放入本页对应的验收源码。`qb.ps1` 将宿主的临时目录及应用数据也指向 F 盘。Windows PowerShell 示例：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\qb.ps1 project\tests\growth_rooms_acceptance\run.py
```

`run.py` 在本批次 Qb 副本中直接运行；从其他工作区启动则先复制到独立的 `evidence\Qb\A-*\project`，排除根目录 `.git`、`.godot`、`.tools`、`.opencode`、`__pycache__`、`exports`。主工作区的副本可能与冻结候选不同。引擎为批次 `bin\Godot_v4.8-stable_win64_console.exe`，顺序执行：

```text
--headless --path <副本> --script res://tests/growth_x.gd             --quit-after 360
--headless --path <副本> --script res://tests/growth_rooms_journey.gd --quit-after 360
```

两套 `APPDATA` 分别在该批次下的同名新目录。`inputs.sha256` 记录副本中 `.gd`、`.tscn`、`.godot`、`.json`、`.tres` 文件的 SHA-256。`results.txt` 记录清单和脚本指纹、命令、逐套退出码、日志哈希、旅程起止行和外层退出码。原始 `.log` 与 `user://` 存档留在该批次下。

上述两套各限时 1800 秒，须退出 0、仅一条完整汇总、`checks` 为正数、`failures=0` 且无 `ERROR:`、`FAIL`、`SKIP` 或 `BLOCKED`。旅程还须依次完成 `v1/well/relic/mine`，并有 `gap`、`occupied` 两项受控记录。任一套失败，外层退出 1。所有实战在场景的物理步内同步执行；`--quit-after` 限制引擎外层帧数。步数按 60 Hz 换算模拟时间。

## v1 / v2 对照

| 用途 | 入口与版本 | 期望 |
|---|---|---|
| 旧整场景 `growth_x`（X 维护） | X 显式指定 v1 测试模板，再按 Enter | 保留旧猴巢、续战等断言 |
| Q 的 `v1` 对照 | X0 `F.v1` 经 A5 存入独立名册，大厅 E → 1 续行 | 无 `rooms`，F 下井，步行触发 `D4:M`，F5、Esc、H 回大厅后再从 1 续战 |
| Q 的 `well` / `relic` / `mine` | 每次从空目录进标题，E 进大厅，W+D、D 走近南疆问道，F，选择青茅山/标准，E → Enter | 默认生成 v2；三份新档同为方源、月光蛊、种子 0；只设大厅种子，未指定生成版本 |

原 `tests/growth_acceptance/G1.md` 及其用例保持冻结。版本选择只取决于显式旧输入或正式新建流程。

## 判据和复现步骤

独立期望在 [expected.gd](expected.gd)，依据[生成规则](../../docs/growth-room-generation.md)和[排房验算](../../docs/growth-room-probe.md)；X 的 [fixtures](../growth_rooms_fixtures.gd) 只提供测试输入。主场景入口：[growth_rooms_journey.gd](../growth_rooms_journey.gd)。按键和鼠标交给主场景，WASD 通过 `Input` 轮询；不打开舆图，不用快行。

| 用例 | 房号 / 门号 / 尝试 | 操作与断言 |
|---|---|---|
| Q01 | `c1.r01.a` / `c1.r01.a:gate` / 进门前 0，进门后 1 | D3 `(5,3)` 安全出生，沿提示东到 `(14,3)` 再南到 `(14,12)`，总计 ≤900 物理步。另档先 F 下井，走偏到 D4 `(7,3)`，按路标回井 F 上来。首门停 30 步，向左走到门槛自动落在 `(12,12)`。只提交一次，开战时钟为零。 |
| Q02 | `c1.r01.a:gate` / 1 | [battle.gd](battle.gd) 用 WASD 依次朝 `(11,17) → (2,17) → (2,8) → (11,8)` 绕场，月光蛊自动索敌。首批 4、待出 6；逐步核对 UID、击杀、活敌、待出和胜利账。末敌死亡前一帧必须有 `hostile=true` 的敌弹。清场当帧查开门、只付一次、余弹清理与两门提示，松键再停 120 步核对生命与账本。 |
| Q02 受控 | `x0:c1.r01.a:1` | [contracts.gd](contracts.gd) 从 X0 `gap` 的 0+6 开始，原地 A8 提交不走战斗钟；前 31 步查门、奖励和队列，第 32 步应 1+5。另一份 `gap` 的世界副本只保留 `(3,12)` 一个刷怪候选，A8 移动到该点占用 45 步，移开后下一步应补 1。受控数据不进入旅程。 |
| Q03 | `c1.r02.a:gate` / 1；`c1.r02.b:gate` / 1 | 首清两条提示同帧出现。出门到 `(14,12)`，按 2/1 切换预览，远点宝匣；分档到东面 `(16,12)` 或南侧 `(14,25)`，双击门只预览，向东或向西走入。第二房 4+7。核对杀敌经验、精英凡材、实拾和地面元石、喂养；未搜取的宝匣与矿脉仍在原处。保存回大厅读回，冲向未选门并按 F，再步行进入旧首房查重刷和重复发奖。 |

本批次还在误下井档按 F、点按、双击、贴北墙向南擦过整扇门；返回门外后向西冲刺并按住 20 步。每场逐步对照消失的敌人 UID、普通/精英经验和升级跨级余量。两份分支在二清后真正走到资源点按 F，再按一次，重读后又按一次；旧首房捡回余留元石，再读档核余额、来源与地面物。

`TRACE` 中的 `t` 为本档物理步，`hold` 表示从该步起按住的键，空表示松开。`key`、`click` 记录即时操作；`wave` 记录敌数变化，`uid` 是截至该步出现过的敌人。`Q02` 列出首清前一帧敌弹及清场后弹数，`RECEIPT` 列出结算明细。`A5` 是进房与清房当帧在 F5 前读盘，对照修订号、角色、位置、进度、战斗和账本；之后另做 F5 回大厅再续行。

`OPEN` 到对应 `COMPLETE` 之间的行按时间连续。`FAIL` 后的 `BLOCKED` 表示后续未执行。失败现场的 `BEFORE` 指向该档最近一次输入前的序列化状态，尚未取得前一帧时为当前现场。

## Q04：独立规则与地图验算

在 `Qb-BC` 下，批次辅助程序 `suite.py` 调用 `run.py` 的相同检查，每次限时 21600 秒，给每套指定一个尚未使用的证据目录，保存源码副本及指纹。例如：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\qb.ps1 suite.py qb_rules rules-repeat
powershell -NoProfile -ExecutionPolicy Bypass -File .\qb.ps1 suite.py qb_fault fault-repeat
powershell -NoProfile -ExecutionPolicy Bypass -File .\qb.ps1 suite.py qb_terrain terrain-repeat
```

- [规则](qb_rules.gd)：两起程 × 四难度 × 0～999。独立重放抽签次序，固定 0、17 的预期表，手算分难度配额；逐门对照候选和战斗参数，重复生成比顺序。每组都要跑到第 1,000 个种子。
- [地形](qb_terrain.gd)：A1 构图输入为起程与种子，难度只影响配额。两起程各 0～99，初建后从相同输入独立重建两次，比完整世界。每张成品图分西流、下泄两态，用[四邻格遍历](qb_grid.gd)独立验证主路、出口、区域边界、所有刷怪候选及 0/17 可走格差异。每门双向查射线、寻路和三种半径的扫掠；每战斗房前五个候选再做半径 28 的 A2 寻路。对锁门的临时授权只构造静态 A2 参数，无角色或存档。`-- trial` 只验 0、17，不能抵全量。
- [故障](qb_fault.gd)：在隔离 A1 模板里删掉第 5 房 a 的落脚格。先破坏 0～7 次模板，验证第 8 次局部回退、其他房间和门序全等；再破坏保底，确认新角色未建、旧档及名册原样恢复。

## Q05：主场景输入

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\qb.ps1 suite.py qb_shortcuts cuts-repeat
powershell -NoProfile -ExecutionPolicy Bypass -File .\qb.ps1 suite.py qb_walk walk-q-repeat
powershell -NoProfile -ExecutionPolicy Bypass -File .\qb.ps1 suite.py qb_walk walk-s-repeat stone_forest
```

[共用输入](qb_player.gd)从标题到南疆问道，检查英雄、起程、种子、难度和初始状态；以 60 Hz 推进主场景物理步。脚本可读取地形、门表、敌人和弹道来安排按键。关掉自动物理处理、过场与背景音乐；角色移动、碰撞、伤害、拾取、过门和存档仍由游戏执行。

[十房](qb_walk.gd)：用 M 在选档时禁图，每房测试 Tab，按 a 支路走 D3 → 井 → D4 → 左潜梯 → D5 → 河道 → E5 → 右潜梯 → E4 → 断锚 → E3 → 地表回 D3。[战斗](qb_fight.gd)根据当前战斗状态安排 WASD、空格与右键，逐帧查 UID、余量和首领，清房查进度及落盘。核对每房下一组选择、最后战报、10/10 与出门回井。

[另档](qb_shortcuts.gd)：保留舆图，零进度早闯首领、下井、向东凿高路、提前走到第 7 房、转闸、冻结与自然融冰、复位、断锚上岸再回来，向西凿低路。尝试快行 E3、D3、D4，最后正常走入第一房。[单靶探针](qb_sight.gd)在独立 Arena 中测试两个索敌函数，对照 A2 扫掠、射线和 A4 墙体，检查水闸、潜梯和门外格通路。单靶不出现在玩家档。

不使用批次辅助脚本时，在独立工程与全新的 `APPDATA`、`LOCALAPPDATA`、`TEMP`、`TMP` 下直接运行 Godot 4.8 控制台版。每次只运行一个入口：

```text
--headless --path <副本> --script res://tests/growth_rooms_acceptance/<入口>.gd --quit-after 360
```

入口为 `qb_rules`、`qb_fault`、`qb_terrain`、`qb_shortcuts` 或 `qb_walk`。`qb_walk` 默认青茅山 0，石林 17 要在引擎命令末尾加 `-- stone_forest`。保存完整输出并按上文核验退出码、汇总与报错。十房还应有 10 次 `ENTER`、完整的 `PROGRESS`、一次 `CHAPTER` 和 `COMPLETE`；另档应有两条 `BREACH completed`、三条 `FAST`、70 条 `PROBE` 与 `COMPLETE cuts`。

## 旧 A 列的初始失败与排查

各批次原始目录位于 `C:\Users\Administrator\AppData\Local\Temp\opencode\`。`ADMINI~1` 为同一用户目录的短名。下列数字为检查数 / 失败数。

两次 Q 脚本调试中的类型推断错误分别留在 `Q-A-994aca66\red-1.log` 和 `growth-rooms-Q-rbwqapf5\probe-j7dooxw8\probe.log`。这两次未进入场景，不计入业务验收。

| 阶段 | 证据与批次 | 结果与归属 |
|---|---|---|
| X0 首轮有效用例 | [旧场景](evidence/initial-growth_x.log)、[旅程](evidence/initial-journey.log)；`Q-A-994aca66\old.log`、`red-2.log` | 旧场景 783/0，退出 0。旅程 41/7，退出 1：Q01 的 `well/outside`、Q02 的 `gap`、Q03 的 `fork` 均由 `RM.inspect` 返回 `unsupported`，三次默认新建均为 v1。X 集成入口未接通，依赖的实走步骤未执行。 |
| 原业务副本补齐用例 | [对照重放](evidence/baseline-full.log)；`Q-A-994aca66\baseline-full.log` | 52/7，退出 1。显式 v1 猴巢续战跑完，原 7 项失败重现。三份新档失败现场见日志第 29、34、39 行。上述三份早期日志由 UTF-16 转 UTF-8，已逐行核对。 |
| 集成中间态 | [编译错误](evidence/integration-compile.log)；`growth-rooms-Q-0ho6uym_` | X 调用 `settle` 传 5 参而 R5 只收 2 参。旧场景 3/1，旅程 16/3，均退出 1。X0 接口 1.4 已定为二参。 |
| Q 加严余弹取证 | [失败记录](evidence/missing-hostile.log)；`growth-rooms-Q-rbwqapf5\detail.log`，另一次完整副本为 `growth-rooms-Q-d_uy9w9q` | 189/2，旅程退出 1。两档先向左上，`t=976` 胜利前共 7 枚弹、敌弹 0，均止于 Q02。Q03 未跑完；更早的 245/0 未检查敌我归属。 |
| Q 走位对照 | [输入对照](evidence/path-probe.log)；`growth-rooms-Q-rbwqapf5\probe-8g22wmo0\probe.log` | 同种空档，首房先向左上时 `pre_hostile=0`，反向先往左下时 `pre_hostile=2`，均未回溯。只用这项诊断选择固定走位；正式入口不探路、不重试。 |

[失败现场备份](evidence/failure-frames.zip) 按日志名和档名保存 `baseline-full` 的三份新建现场及 `missing-hostile` 的两份胜利前帧。初始业务副本 `Q-A-994aca66\project` 中 `tests/growth_rooms_fixtures.gd` 的 SHA-256 为 `f013077e37c240a511c83493062c5d246b28efc4ee3fe5675d6c54ad4a33cc03`，`rules/growth/integration/session.gd` 为 `fed6d7e9d3ddf995b970e463c0ce80463f73e5bb1873e311fb891a3e81ee2609`。
