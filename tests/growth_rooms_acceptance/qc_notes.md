# 《江底有天》Q06～Q08 独立验收重放

范围：[验收单 §5](../../docs/growth-room-tasks.md) 的 Q06、Q07、Q08。依据[生成规则](../../docs/growth-room-generation.md)事先列出每房顺序、标准编制、服务标价、结算和重试条件。均为 Godot 4.8 无头自动化，标准难度，从大厅新建 `generator_version=2`。不包含窗口、录像、真人试玩或真机触控结论。

## 档位与输入

下表 `a/b/c` 是第 1/2/3 个选项。`3a/2` 表示 `c1.r03.a`、`c1.r03.a:gate`、第 2 次尝试；开放区同用这一逻辑编号。新建、预览时尝试号尚未增加。起程决定敌池、奇遇、首领；两条线都在 D3 出生、在 D3 打章末首领。

| 套件 | 方式 | 人物 · 起程 · 种子 | 路线与关键操作 |
|---|---|---|---|
| `main0` | 主场景 | 方源 · 青茅山 · 0 | 十房均选 a。首清后 L、Enter 升催蛊速度，比较月光蛊实战冷却；4 坊市主动用泉、离开再回买凡材；5、8 精英；6 略过购物；7 石室温养；9 奇遇；10 实战清房。 |
| `main17` | 主场景 | 方源 · 石林 · 17 | 十房均选 a。3 奇遇、4 回访、5/8 精英、7 泉与温养、9 实战、10 玉眼石猴王。 |
| `empty17` | 主场景 | 方源 · 石林 · 17 | `aaaaba`。3 选离开，4 正价买珍材并回大厅续行，5 换走第二家坊市，无钱也能继续入 6 并清房。 |
| `alt0` | 受控 | 方源 · 青茅山 · 0 | `abbbbabca`。4 选奇遇、5 元矿、6 用余款买灵材、7 零元石离开、8 改走石室、9 谨慎离开。验证下一组只余首领。 |
| `boss0` | 受控 | 方源 · 青茅山 · 0 | 十房均选 a，先击败首领，再清首批随从，等第 5 只。让末随从和玩家同时死亡。回溯后同次再按该顺序存活全清。 |
| `boss17` | 受控 | 白凝冰 · 石林 · 17 | `aaaabaacca`。先杀 5 随从，让首领和玩家同时死亡。无蝉战败，读回后按同序重试，复核击杀来源去重。 |
| `retry0` | 主场景 | 方源 · 青茅山 · 0 | 已清 1a、2a。3a/1 击杀后 Esc、T、Esc、T、Enter；/2 Tab 点 D3、快行预览、确认；/3 贴敌受致命伤，春秋蝉回溯，续档后再死；/4 全清。 |
| `retry17` | 主场景 | 白凝冰 · 石林 · 17 | 已清 1a。2a/1 不领额外回复，靠近敌群时手动向左上瞄准，受敌人正常伤害战败；/2 回到原门全清。 |

`qc_chapter.gd` 继承已有 `growth_rooms_journey.gd` 的场景、按键、物理步、读盘和断言工具。大厅 E → 步行到南疆问道 F → 原场景人物/起程/标准选项 → E → Enter。续行复用原 `_resume()` 的 F5、Esc、H、重开入口、1 号档；该工具重进时大厅选择为青茅山，核对读出的整份 `meta` 与原存档一致。`main` 套件用数字键预览、WASD 逐物理步走路，按 F 换层/搜取。脚本读取 `RM.inspect` 路标和 `A2` 通行查询，按可通行方向选择走位；战斗使用原生角色、技能和碰撞。大厅和服务确认使用场景 `_act` 已注册动作；重发、余额不足、旁门拒绝另查规则入口。

`qc_control.gd` 只供 `controlled` 套件。沿路逐相邻格调用受碰撞约束的 `A8.move`，实体门仍用按键。按指定次序经 `Session._begin → _apply(A4.hit) → _commit` 使用原规则固定雷击；不传伤害数值。末战前在脱战状态受环境雷击，按普通物理步等受击保护结束。末敌与人物 ID 放入同一个 `hit`，先记双方死亡的待提交快照，再由 Session 判定。准备时的定向命中次数不代表实战耗时。全套不写角色位置、进度、敌人、配额、战斗结果或伤害倍率，不给无敌。

## 判据

- `qc_safety.gd`：比较跨入前一帧、到访当帧和停留 120 步。安全房不启动新战斗，`combat_encounter` 可保留上次战斗，当前到访看 `receipt`。零刷怪、零喂养、余额气血不变。泉水按缺口及上限的四分之一向上取整；新命令重发须拒绝。升级核对独立档位增量、队列与下次实战帧；初始攻速加 5 后首次真实冷却应为原来的 `1/1.05`。
- `qc_combat.gd`：逐个记生成序号与 UID；保底精英占前两位，普通抽中或随机晋升可以增加精英数。检查实际存活、待出、喂养、旧来源、地面元石、拾取、升级和首清账。普通/精英/首领分别给 5/10/40 经验，掉 1/2/8 元石。首领初始 680，随从首批 4、1.8 秒后再出 1。待出或在场未空时不胜。回溯先验还原，再按新时间线核对编制。
- `qc_retries.gd`：保留过往清房和所选分支。撤出/战败不把未拾物转入地面，不重喂，不发新战果；旧战果只有 `pending_upgrades` 随当前等级与待领队列刷新。检查新档案修订、回营路线和原门提示，续档后拒绝换门，再实走入场。回溯比对开场人物、敌阵、队列、冷却、拾取、地形、水和导航；保留已用 UID 与事件历史，同一战只扣一次代价。

## 复跑

为保护冻结候选，驱动只接受指定布局的 `F:\…\Qc-BC\project` 私有副本。在预先按清单完整复制的工程中新增这些 `qc_*` 文件，保留所有原文件。控制台和窗口引擎放在 `Qc-BC` 的同级 `bin` 下，`candidate`、`candidate-sha256.csv`、`freeze.json`、`evidence\Qc\before.json` 与两份 `before-*.sha256` 使用本批冻结材料。清单 SHA-256：`93A02436E324B2613C926231E26671808BF0ADA561CCB97D61E2943314BD58C2`。每次用新标签，串行运行；长批次放后台并保留退出码。

```powershell
# 工作目录 F:\GUWord-TempCache\Q-BC-20270102\Qc-BC\project
$lab = 'F:\GUWord-TempCache\Q-BC-20270102\Qc-BC'
$env:APPDATA = "$lab\appdata"
$env:LOCALAPPDATA = "$lab\local"
$env:TEMP = $env:TMP = "$lab\temp"
$prefix = 'replay-' + (Get-Date -Format 'yyyyMMddHHmmss')
$dir = 'tests\growth_rooms_acceptance'
$out = "$lab\..\evidence\Qc"
py -B -X utf8 "$dir\qc_verify.py" "$prefix-start"
if ($LASTEXITCODE) { throw 'input verification failed' }
$tags = @()
foreach ($suite in 'empty17','boss17','boss0','alt0','retry0','retry17','main0','main17') {
    $tag = "$prefix-$suite"
    $tags += $tag
    py -B -X utf8 "$dir\qc_run.py" $suite $tag *> "$out\$tag-launch.log"
    if ($LASTEXITCODE) { throw "$tag failed" }
}
py -B -X utf8 "$dir\qc_verify.py" "$prefix-end" @tags
if ($LASTEXITCODE) { throw 'evidence verification failed' }
```

`qc_run.py` 为每套创建独立的 `APPDATA`、`LOCALAPPDATA`、`TEMP`、`TMP`、用户目录和证据目录。默认单套 1800 秒硬限；超时、中断、缺少 `COMPLETE`、非零退出、`ERROR:`、`FAIL`、`BLOCKED`、汇总重复或非正检查数均不得通过。原始命令、退出码、超时状态和文件指纹在 `result.json`。`console.log` 合并标准输出和错误，`engine.log` 为引擎日志。`events.jsonl` 每行记录种子、秘境、角色、房号、门号、尝试、物理步、操作、期望与实际。`*.var` 为 Godot `FileAccess.store_var` 保存的角色快照；`precommit-mutual` 只表示仲裁前的内存现场。可续行的真实存档在 `runs\<标签>\appdata\Godot\app_userdata\GuWorld\rooms-Q-*\…\growth\`。

`qc_verify.py` 复核两个引擎、两份工程的全部原文件、冻结的五组清单及新增范围。带八个标签时还核验运行顺序、独立目录、同一驱动、启动参数、双日志、事件覆盖和快照清单。索引 JSON 列出每套实际存档根与哈希，逐操作 CSV 同时给出事件和控制台行号；另输出含脚本副本和快照的 SHA-256 清单，打包 A5 存档并逐文件读回校验。复跑入口与原有 `run.py`、`test.cmd` 分开。
