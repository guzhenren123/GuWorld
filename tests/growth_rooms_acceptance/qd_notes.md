# 《江底有天》Q09～Q12 独立复核

验收对象是 `F:\GUWord-TempCache\Q-BC-20270102\candidate`，清单 `candidate-sha256.csv` 的 SHA-256 为 `93A02436E324B2613C926231E26671808BF0ADA561CCB97D61E2943314BD58C2`。只在经过逐文件核对的 `Qd-BC\project` 副本运行，旧测试、规则、场景和 `test.cmd` 都保留冻结版。原始结果及限制见 `F:\GUWord-TempCache\Q-BC-20270102\evidence\Qd\reply-Qd.md`。这些新增文件没有注册到 `test.cmd`。

## Windows 复跑

需要 Python 3、Pillow、OpenCV（录像）、Godot 4.8 stable 控制台及配套窗口程序。根目录为 `F:\GUWord-TempCache\Q-BC-20270102`，冻结清单和两个引擎分别放在根目录和 `bin\`。副本的 `.tools\bin\` 也放相同的两个引擎。不要在主工作区运行。下面的 `sample` 是新标签；已有目录不会覆盖，复跑时另取标签。入口依次执行，勿与同副本其他 Godot 实例并行。

```powershell
Set-Location 'F:\GUWord-TempCache\Q-BC-20270102\Qd-BC\project'
$env:APPDATA=$env:LOCALAPPDATA=$env:TEMP=$env:TMP='F:\GUWord-TempCache\Q-BC-20270102\Qd-BC\env'
py -3 -B -X utf8 tests\growth_rooms_acceptance\qd_replay.py sample cold mixed ui movie
py -3 -B -X utf8 tests\growth_rooms_acceptance\qd_replay.py sample index
py -3 -B -X utf8 tests\growth_rooms_acceptance\qd_batch.py cmd-sample
```

每个独立 Godot 进程使用自己的 `APPDATA`；成对进程的第二个只复制已退出进程的存档和对照文件。输出位于 `Qd-BC\env\<批次>\`，命令、UTC 起止、退出码、日志指纹和汇总在 `evidence\Qd\<批次>\`。`audit` 参数可单独重查同标签六对冷档，不启动游戏。`small` 只采集 960×600。`index` 是单独的磁盘一致性检查，任一现场不一致就返回非零；保留失败记录，再单独记录下一次正常保存和读回。它不影响 `qd_batch.py` 的两套原始命令。

## 证据口径

- `qd_input.gd`：窗口按变换矩阵量化到实际像素，鼠标、触摸和拖动走视口，方向键走 `Input`。控制台中的 `pid` 是引擎本体，外层 `result.json` 中的 `pid` 是控制台启动器。
- `qd_cold.gd`：种子 0、青茅山、标准。每一份默认新建 v2，沿当前组 a 分支经 A8 逐段移动，越界用方向键。`entry` 进门 4+6，`gap` 0+6 等补，`fork` 首清未选，`shop` 坊市购一凡材，`half` 首领 340/680，`end` 10/10。为固定状态使用 A4 雷击和 ArenaSim 原生命中，购买走 RM 服务，补怪、清场、结算和自动保存走正式逻辑。不可把受控用例称作玩家通关。F5 后写进程另走对照帧，再关闭场景且不二次存档；新进程由主场景按 1 读回，核对完整角色与视图、三文件指纹、首帧和空场第 32 帧。`before.var` 单独保存 Godot 原生类型；JSON 用于查阅，计时为微秒。
- `qd_mixed.gd`：旧角色为明确的 X0 v1，成长 v2 从大厅默认新建。首房撤退故障用受控 X0 开场，短写、角色替换中断、目录替换中断按不同根隔离。损坏档只截断独立副本，旧四章、守擂和蛊界志分别核对文件和读回内容。`qd_index.gd` 在克隆件上按先列档后读档、再次读档、主动保存、保存后再冷读四种顺序，分别比对角色、公开名册、磁盘索引。保留 `.previous` 和 `.tmp` 的初始现场。
- `qd_movie.gd`：两份新档，标题和大厅通过按键及秘境/难度选择动作准备。场内一份键鼠，一份引擎触摸。按门、开闭菜单、跨暂停释放、静止 12 步，核对未进门、无泄漏；向西走入后再跑 48 个战斗步。每次绘制完成保存视口原图，行走通常每四个物理步取一帧，菜单留帧，15 FPS 顺序封装静音 MJPEG。`frames.csv` 给原图指纹，`input.csv` 给物理步、方向、脚点和修订。录制属于程序重放；真人盲测、实体设备触控须另行执行。
- `qd_batch.py`：同副本依次执行 `cmd /c test.cmd`、`cmd /c test.cmd --capture`。批处理内部将 `APPDATA` 设为副本的 `.tools\testdata`，外层在每套结束后移到对应 `env\<批次>\testdata`，下套从空目录起步。每次 Godot 调用保留控制台和子进程退出码，按脚本名核对唯一终局汇总；R3、R4、R6 的明确分段计数也必须为正且零失败。`--check-build` 是独立启动自检。窗口文件按本次引擎进程时间段归属；`growth_rooms_journey.gd` 以存档和四次 `COMPLETE` 为凭，它没有原生截图分支。若取得外部窗口采样，单列来源。
