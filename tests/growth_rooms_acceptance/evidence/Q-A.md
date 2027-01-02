# 《江底有天》成长模式 · Q 独立验收 A 列

**2027-01-01：Q01、Q02、Q03 在本候选无头主场景通过。** 两档均从空名册默认 Enter 新建，首房各实打 10 只，第二房各实打 11 只，均为首次尝试。没有未解决的 A 列阻塞。

| 回交项 | 记录 |
|---|---|
| 线程 | Q 独立验收（续），仅 A 列 |
| 候选 / 改动文件 | `HEAD=63481acf790fb689477ba9153ced0c345300932d` 加未提交工作区；完整隔离副本 `growth-rooms-Q-bfbzf1tb`。[342 项指纹](inputs.sha256)文件 SHA-256：`2e55e672d8a3f83fa431768f8b0d743b1571504779e281a3c37aaae49bd5b70f`。Q 文件见下。 |
| 种子 · 秘境 · 难度 | 0 · 青茅山 · 标准；方源、月光蛊。默认新建 v2；单列显式 v1 对照。 |
| 房号 / 尝试号 | `c1.r01.a` / 1 → `c1.r02.a` / 1（宝匣）或 `c1.r02.b` / 1（元矿）；门号为房号加 `:gate`。读回后未选门尝试号仍为 0。 |
| 操作 → 预期 → 实际 | 见下方逐项记录；两次首清前一帧均有 2 枚敌弹，清场后弹道、震波归零，生命稳定。 |
| 命令与退出码 | `py -3 -X utf8 tests\growth_rooms_acceptance\run.py` → 0；`growth_x` → 0，`growth_rooms_journey` → 0。完整命令、各自新 `APPDATA`、日志哈希见 [results.txt](results.txt)。 |
| 日志 / 录像 / 存档 | [旧整场景](growth_x.log)、[连续旅程](growth_rooms_journey.log)、[最终四档](saves.zip)、[失败现场](failure-frames.zip)。无头输入重放，无录像。 |
| 通过 / 失败 / 未测 | `GROWTH_X checks=783 failures=0`；`GROWTH_ROOMS_JOURNEY checks=261 failures=0`。两套各一条完整汇总，无 `ERROR`、`WARNING`、`FAIL`、`BLOCKED`。未测项见末尾。 |
| 阻塞归属 | X 的早期集成缺口及 X/R5 临时接口冲突已解除；余弹证据不足由 Q 调整走位解决。当前 X、R1～R7 均无本列待处理阻塞。 |

## 初始失败 → 本候选

初始 [41/7](initial-journey.log) 与在原业务副本补齐用例后的 [52/7](baseline-full.log) 均退出 1；[旧场景 783/0](initial-growth_x.log) 退出 0。7 项为四次 `RM.inspect` 不支持和三次默认新建仍为 v1。表中后续旅程的“未执行”不重复计为失败。各历史批次、原始路径和[接口编译错误](integration-compile.log)见 [README](../README.md#初始失败与排查)。

| 编号 | 初始失败 | 操作 → 预期 → 实际 |
|---|---|---|
| Q01 | `well`、`outside` 的 `RM.inspect` 返回 `unsupported`；三个空名册 Enter 均得到 v1。 | **通过。** 禁舆图、禁快行，D3 井边满血 15 出生，首屏指向东，转南后 322 步（60 Hz 下 5.367 秒，限 15 秒）到首门。另档误下 D4，走偏后循引导返回，`t=72` 回地表，`t=394` 到门。两份战斗档门外停 30 步，空格冲刺并按住 A 共 60 步，脚点停在 `x=908.001`，未穿门、未受伤。`t=412` 原地 F 落在 `(800,800)` 开战。 |
| Q02 | `gap` 的 `RM.inspect` 返回 `unsupported`，实战受 Q01 阻断。后来加严的[前帧检查](missing-hostile.log)两次发现 7 枚弹全为友方，189/2，退出 1。 | **通过。** 两档相同 WASD 走位，`t=412` 在场 4、待出 6；逐步核对击杀、在场、待出和不同 UID。`t=918` 余 1 敌、0 待出、10 枚弹，其中 UID 40、41 为敌弹，剩余 1.85、1.95 秒。`t=919` 清场，开门、结算和喂养各一次，弹道和震波归零。至 `t=1039` 生命仍为 15，进度与账本不变。见[宝匣档](growth_rooms_journey.log#L68-L102)、[元矿档](growth_rooms_journey.log#L204-L238)。 |
| Q02 受控 | 同一 `gap` 前置失败，原补怪步骤未执行。 | **通过，独立于实战。** [X0 两项](growth_rooms_journey.log#L4-L5)：空场 `0+6` 第 0～31 步门闭，无奖励，第 32 步 `1+5`。另一世界副本只保留 `(3,12)` 刷怪点，A8 移动占点 45 步，仍门闭且不扣配额，移开后下一步补至 `1+5`。 |
| Q03 | `fork` 的 `RM.inspect` 返回 `unsupported`，两条分支当时均未实走。 | **通过。** 首清当帧同屏模型列出“出门正对面：宝匣 22 元石＋1 凡材”“沿廊向南：元矿 38 元石”。2/1 和 2/1/2 切路标不锁门；远点提示先走近。分档冲刺贴门双击，只进一次。两档第二房均 `4+7`，补贴见下。分别保存回大厅续行，走至另一门冲刺并按 F 仍封闭。走回已清首房按 F 再停 60 步，仍累计 21 杀，未重刷或重付。 |

## 两条连续记录与结算核对

以下行号均指同一份 [growth_rooms_journey.log](growth_rooms_journey.log)。`t` 是本档物理步；日志按输入变化、波次和状态事件打印。大厅与档位在每段 `OPEN` 前两行。

| 入口 | `OPEN → COMPLETE`（含首尾） | 关键记录 |
|---|---|---|
| 显式 v1 | [8～26](growth_rooms_journey.log#L8-L26) | A5 存入 X0 旧档，大厅 1 续行，F 下井步行触发 `D4:M`，`t=235` 战中读回仍在场 2。另跑 X 的显式 v1 模板 Enter 旧整场景。 |
| 误下井 | [29～50](growth_rooms_journey.log#L29-L50) | D4 `(7,3)` 引回井边，返回 D3 后恢复首房目的地。 |
| 宝匣 | [53～186](growth_rooms_journey.log#L53-L186) | 第二房 `t=1374→1893`；`t=2013` 读回；`t=2572` 元矿门封闭；`t=2906` 回访完毕。 |
| 元矿 | [189～323](growth_rooms_journey.log#L189-L323) | 第二房 `t=1570→2327`；`t=2447` 读回；`t=2941` 宝匣门封闭；`t=3078` 回访完毕。 |

两档从 `OPEN` 至首清后 120 步的各 50 行记录，去掉档名差异后逐行相同。青茅山首房的普通远射怪为[豪电狼](../../../content/mod/arenas.json#L30-L58)，使用 [shooter 的 aimed 攻击](../../../rules/brotato/enemy_ai.gd#L16-L24)。[战斗适配器](../../../rules/growth/combat/arena_adapter.gd#L360-L365)把敌弹标为 `hostile=true`，第 96、232 行保留两枚敌弹的实际位置、速度、伤害和剩余寿命。

元石净增 = 清房补贴 + 拾取 + 补收 − 喂养。每房经验回执 28；第二房的补贴独立核对。

| 回执所在行 | 房间 | 清房元石 | 凡材 | 拾取 | 补收 | 喂养 | 元石净增 | 元石前 → 后 | 凡材前 → 后 |
|---|---|---:|---:|---:|---:|---:|---:|---|---|
| 98、234 | 首房（两档相同） | 21 | 0 | 2 | 10 | 2 | 31 | 30 → 61 | 2 → 2 |
| 156 | 宝匣 | 22 | 1 | 4 | 9 | 2 | 33 | 61 → 94 | 2 → 3 |
| 294 | 元矿 | 38 | 0 | 5 | 10 | 2 | 51 | 61 → 112 | 2 → 2 |

两档分别在首房进门、首清、第二房进门、二清当帧读取 A5，磁盘修订号依次为 1、2、3、4。宝匣档见 68、99、123、157 行，元矿档见 204、235、261、295 行。两档都先核对自动落盘，再按 F5、Esc、H 回大厅，从 1 续行比较角色、战斗、脚点、进度与账本。

## 文件与核验边界

- 主场景、读盘及重访：[growth_rooms_journey.gd](../../growth_rooms_journey.gd)。独立坐标、配额、门序与补贴：[expected.gd](../expected.gd)。受控用例：[contracts.gd](../contracts.gd)。实战与回执：[battle.gd](../battle.gd)。隔离执行：[run.py](../run.py)。说明与证据：[README](../README.md)、本目录。
- [走位对照](path-probe.log)只用于诊断。首房改为先向左下绕场，第二房保持原走位；保留 `not hostile.is_empty()` 等全部既有断言。临时探测脚本已移除。只读 X 的 [fixtures](../../growth_rooms_fixtures.gd)，没有修改业务、其他线程测试、冻结用例或 `test.cmd`。
- 原始批次：`C:\Users\Administrator\AppData\Local\Temp\opencode\growth-rooms-Q-bfbzf1tb\`。存档在 `growth_rooms_journey\Godot\app_userdata\GuWorld\rooms-Q-27324-3044220\`；[备份](saves.zip)含 `v1/well/relic/mine` 四个独立目录的 12 个档案文件。失败现场在[另一份备份](failure-frames.zip)。
- 候选清单与副本逐项吻合。完成双套后复核主工作区，业务、X0 样例、`growth_x` 与 Q 脚本一致；当时仅其他线程的 `tests/growth_rooms_gates.gd`、`tests/growth_rooms_x.gd` 有并行更新，两者未参与本次双套。结论对应上述候选。
- **未测：** B/C 列、Q04～Q12（含石林 17、十房、冷启动和全量回归）、`test.cmd` 及 `--capture`、窗口画面、触控和真人试玩。这里的指引取自主场景呈现模型，耗时为模拟时间。
