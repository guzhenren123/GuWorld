# A4 交接：房间遭遇与旧猴巢

`port.gd` 的 `resolve(op, state, args)` 只替换 `combat`。X 传 `meta`、`actor`（只读 RunState）、`journal.hp`、`nav`、`world.layouts`、`combat`，以及 `args.character_id / command_id / services`。服务用 `A2.sweep / path / trace / query`，均为单字典参数。存档须保留 Godot Variant 类型、整数 uid 和随机数状态。

## v2：第一章区域遭遇

`RM.enter` 确认候选，X 设置 `actor.arena_id`、`actor.wave`，传 `rooms`、`world.rooms` 和 `start({room_id, nest_id, encounter_id, site, region_id, boss, quota})`。`nest_id` 用房号，`encounter_id` 用 `角色:房号:尝试号`，`region_id` 取 `room.arena_id`，高度带取房间所在布局。`quota` 为 `Route.quota(room, actor.difficulty_id)` 的完整回执。安全区 `total=0`，跳过 A4，交 RM/R5 结算。

- 有锁区由 A8 走到 `inside` 格心；无锁区在 `Gates.contains` 确认的可站立脚点开战，允许非格心和多个入口。战中可走出无锁区，仍在同一布局上追击。`cells` 决定区域成员，只有旧 D3/X0 样例缺失集合时由 RM 回退。
- 落点按 R2 的 `spawn_cells`（含备用）轮查，复核区域、入口与玩家四格距离、门与服务点两格距离、占位、实地和 A2 可达性。首领受击半径 36、脚点半径 28。预警 `spawn_t=0.45` 已占位置，保留原攻击冷却。开场凑不齐整批则拒绝 `start`，不提交部分编组。

### 编组、配额与掉落

| 起程 | 非保底位：每次等权抽一个模板 | 保底位：固定取一个模板 | 第 10 房另加一只 |
| --- | --- | --- | --- |
| 青茅山 | 电狼、豪电狼、狂电狼、狡电狈各 1/4 | 狡电狈（原生精英） | 雷冠头狼 |
| 石林 | 石猴、守柱石猴、石林守卫各 1/3 | 复制石林守卫并改 `kind=elite` | 玉眼石猴王 |

编组流由 `("2:%d:%s:%s:spawn:0" % [seed, arena_id, room_id]).hash()` 初始化；重试不换编组。`EnemyAI.spawn_enemy` 对非原生精英、非首领另掷 `(0.04 + wave × 0.008) × elite_rate`，晋升血量再乘 1.6。`elite_room` 前两只标 `forced_elite=true`；普通抽到的原生精英和随机晋升也计入精英实数。首领的 `is_elite` 同样为真，计数、掉落先看 `is_boss`。

首批 `min(4, total)`，首领在同一次开场独立生成。按 `easy / standard / hard / inferno`，随从总数 `4 / 5 / 6 / 6`，另加首领，间隔 1.8 秒，上限 8。模板只传 `DungeonState.boss_hp_for_chapter()` 的基础 680，AI 乘一次难度倍率后与 `quota.boss_hp` 对齐：`462.4 / 680 / 816 / 965.6`。

### X、R6、R7 读写约定

| 字段或调用 | 使用方式 |
| --- | --- |
| `step({dt, actions:frame})`、`hit` | v2 只接受下文的原生 Arena 帧。`Adapter.apply` 核对幸存者、击杀及本帧飞弹和掉落分配后的 `next_uid`。水电、受击和击退完成后由 X 先判死亡。 |
| `reinforce({dt})` | 仅在存活且有战斗步时由 X 内部调用。`value.alive` 含首领和预警，`left` 只数非首领，`spawned` 为本次新增。`remaining` 为在场、待出、待出首领与已排期伏击之和。 |
| `spawn.cursor / left / elites_left` | `cursor` 是已成功生成的非首领数，`cursor + left = quota.total`。`elites_left` 只数尚未生成的强制精英。`elites_defeated` 首次击杀精英后写入，缺省 0。 |
| `RoomSpawn.counts(combat)`、`value.counts` | `defeated / alive / left` 三者相加为非首领总额；`elites_defeated / elites_alive / elites_left` 是其中的精英账；`boss_defeated / boss_alive / boss_pending` 独立，三者之和为 0 或 1。 |
| `spawn.boss / boss_hp / boss_pending / boss_spawned / boss_defeated` | 前两项在非首领区缺省 `false / 0`。开场提交时 `boss_pending=false`；首领死亡仍保留 `boss_spawned=true`。当前血量读在场首领 `hp`。 |
| `spawn.clock / acc / interval / max_alive / rng_state` | 按实际推进的原生 `elapsed` 计时；受击补帧不重复计。满员或无合法位保留时间、配额、编组流和 UID；恢复后按积攒的间隔补足，扣完保留余数。无合法位时 `spawn.waiting=true`，回执带 `waiting="no_spawn_cell"`、`room_id`、`hint`，成功后清除。 |
| `spawn_index / drop_index` | 生成序号从 0 开始。首领是第 5 个实体（`spawn_index=4`），后续随从从 5 开始。X 以 `房号:生成序号:掉落序号` 去重；元石 0、果实 1。贴身同帧拾取可用 `Adapter.kill_gold(enemy, wave)`：普通 1、精英 2、首领 `6 + int(wave / 2)`。 |
| `RoomSpawn.valid_opening(state, combat)`、`rewind` | 校验完整的开场预警，首领区是 5 个实体、`next_uid=6`。战中用 `Adapter.valid_records` 与 `RoomSpawn.valid`，允许空场待出。回溯恢复开场实体、时钟和编组流；保留死亡帧的 `next_uid`，避免复用同次遭遇已分配的编号。X 同时恢复开场人物和拾取账。 |
| `A4.can_win(state)`、`finish(won)` | 共用判胜条件。存活、全清、无待出、无待伏击和逃散野蛊，首领战还需已生成且已击败首领。X 收到一次胜利回执后才办理拾取、喂养、补贴和 `RM.settle`。同帧死亡优先走回溯或战败。 |

### 复验

在完整隔离副本下给 Godot 单独设置 `APPDATA`、`LOCALAPPDATA` 和临时目录。基本参数为 `--headless --path . --script res://tests/growth_rooms_combat.gd --quit-after 360`。

- 默认先报 A 列，再跑两种子、两起程、四难度的十房矩阵和专项。矩阵采用受控入口和定向伤害，调用 RM、A8、ArenaSim、A4 与 R5。`R4_BATCH` 的三列顺序为已击败/在场/待出；`R4_CLEAR` 里 `F/E/B` 分别表示强制精英、其他精英、首领。`R4_SETTLE` 和 `R4_TERMINAL` 记录收益与终局。`R4_CHOICES` 另列困难档四张地图的全部候选，只验入场和开战条件。
- 追加 `-- --r4-live`，另验同帧两次触电、从首门外实打并进入元矿。`-- --r4-special` 单跑专项。首领半血技能观察窗口临时设 2 秒无敌，致死帧解除。
- 两个新进程共用同一个隔离用户目录，依次追加 `-- --r4-write`、`-- --r4-read`。第 5、8、10 房用受控前序，逐批比较中断前后的时钟、编组、UID 和掉落。`R4_R6`、`R4_COLD` 标明正式存读结果；`a5=false` 只表示受控 Variant 对照，不计作 A5 成功。`R4_REPLAY_DISK` 表示从正式续档触发回溯，重演到同一间隙，再在独立目录存读，原档不动。`R4_TERMINAL_X` 从受控 9/10 磁盘前态实跑最后一战、X 结算与终局重开。

联调时单查三处：`R4_SHAPE` 的 `R6_entry / R6_outside` 应允许无锁区非格心入场和战中走出；`R4_CONTACT_X` 的 `actor_delta / journal_delta` 应与首领元石金额一致，同帧拾取果实也应记来源；`R4_CONTACT_REWIND_X` 的拾取额和来源应恢复为 `opener` 中的值。它们分别记录 R6 和 X 的实际返回，R4 断言只覆盖自身回执。

## v1：石猴遭遇调用顺序

1. 到巢边调 `start({encounter_id:"demo-a:monkey:1",site:"D4",region_id:"stone_forest"})`。默认 `D4:M` 有石猴和猴王，巢心取布局的 `M`，触发范围为中心格及四周两格。远处返回 `unmet`，不影响上船。可显式提供 `home:pos`、`nest_id`、`boss:false`（普通石猴），或在攻击确实引战时传 `provoked:true`。首圈 `M` 格的猴王巢固定为 `D4:M`，传入别名也不会重发战果。只有 `combat.status == "active"` 进入战斗循环；换块和 `nav.arrived` 不重新 `start`。
2. X 在角色副本上还原 `sim = Adapter.restore(run, combat, nav.pos)`，同步 `sim.hp = journal.hp`，用 `frame = Adapter.new()`、`frame.begin(sim, view, services)` 包住一次 `sim.step`，中间绑定 `frame.move_player = callable`。此回调签名为 `(from:Vector2, to:Vector2) -> Vector2`，调用 A8.move 并返回其最终脚点。结束时 `frame.end(sim)`，传 `step({dt:dt,actions:frame})`。本帧失败时丢弃副本、候选脚点和事件；成功才同时采用人物、血量和战斗块。`Adapter` 为 `arena_adapter.gd`。避免把 `frame` 或服务放进存档。
3. `step` 也接受已经通过技能校验的动作数组，供独立推进：`cast` 带 `path`，`fire` 带 `ArenaProjectiles.fire_single_proj` 生成的直线弹 `projectile`（可附 `move_id`），`impact` 带 `to:pos` 和 `tool:basic/crush/sink/lightning/ice`。每步上限与旧循环相同，为 0.05 秒。完整技能、冷却、特殊弹道与首领阶段由上一步的真实 Arena 帧执行；两种输入不要叠加。界面不得直接提供伤害、敌人或命中记录。
4. 处理 `terrain.request`、`water.request`。挖掘的 `args.from` 是 A2 确认的命中格心。A3 根据连通水域返回 `hazard.hit` 后调 `hit({entity_ids,kind:"shock"})`，以稳定的事件 ID 作为去重依据。玩家 ID 为 `meta.character_id`；无遭遇也可受击。`actor.request` 的 `hurt` 提供 `args.{amount,from,kind}`，由 X 的 `Tick.hurt` 处理护盾、闪避、无敌和扣血。敌人已在 `combat` 中扣血。原生帧致死后仍处理同帧导电，跳过对倒地角色的重复伤害，事件处理完毕后再判保命。
5. 同帧先判人物死亡，再判全灭。`finish({outcome:"won"})` 只接受活着且已清敌的遭遇，发一次 `encounter.finished`。B1/B2/C3/C4 按 `outcome == "won"` 过滤，再按 `encounter_id` 去重。例：`demo-a:monkey:1:won` 的 `site/region_id` 始终为 `D4/stone_forest`，`boss` 标识猴王战果。`resolved_ids` 记录尝试，`cleared_nests` 记录胜利的巢。撤退后可用新遭遇编号重试；胜利后给同巢换遭遇编号仍不能重领。
   仅胜利成功时，`reply.value.collected` 按原顺序返回 `combat.drops` 中剩余的 `gold`、`rough` 完整记录（可为空数组）。对应记录已从 `patch.combat.drops` 移除，果实等其他掉落保留。元石数量须为正整数，顽石的 `stone` 须为字典；记录损坏时拒绝恢复和结算。X 在同一人物副本上先收掉落，再结算本次喂养。人物副本与战斗块一起提交或一起丢弃。`encounter.finished` 仍用 v1 字段，重放事件不重复拾取或缴费。
6. `finish({outcome:"retreat"})` 与 A8.fast 由 X 一起提交。普通 `defeat` 的 `encounter.finished` 触发 A8.return_camp；`value.travel` 是同一意向，勿执行两次。两种结果均清空本次战果字段，存活敌人归巢，保留普通掉落和当前世界。野外致死由 X 直接交 A8。

## 春秋蝉

`start.value.checkpoint_id` 非空时，在 `journal.opener` 同时保存该 ID、角色与遭遇身份、RunState 快照、HP、导航、地形和水量（含邻块）、开场 tick、移动状态与冷却。A4 的 `combat.checkpoint` 存开场敌人、弹道、掉落和战斗进度。战中保存两份，恢复时一并校验。

致死且有资格时，`finish(defeat)` 和 `rewind({checkpoint_id})` 产生同一回溯请求 `actor.request / cicada_rewind`，不发战果。X 校验两份开场记录后，先恢复上述所有候选块，再执行 `Adapter.cicada_cost(restored_run, args.expected_uses)`。沿用旧旅程的每战一次、每人两次、扣上限 20% 真元、净元截断及硬核天意注视；气运由已有次数派生。更新派生属性、清 `journal.opener` 后一起提交，失败保持原状。保留当前事件去重记录与账户。

## X 需核对的旧循环位置

下列行号对应 `63481acf790f` 加 X 的首圈工作区改动，合并时按函数定位。`rules/growth/integration/tick.gd` 的 `_battle`、`_finish_frame` 已包住一次 Arena 帧；`hurt` 只同步受击结果。共享脚本由 X 维护，`sim.growth_frame` 为空时保留旧矩形、波次、伤害、奖励和回溯逻辑。

| 文件与函数 | 成长模式调用位置 |
| --- | --- |
| `arena_sim.gd` `_init`、`step` 424/528/557–560，`arena_snapshot.gd` `restore` | Adapter 使用 `Start.RESUME`，每次恢复重新设 `external_spawner=true`；这会同时跳过计时、刷怪、清波及旧波末拾取。胜利入账见下文。不重进 `DungeonSim.enter_current_room`，不调用 `_settle_room`、`rewind_with_cicada`。回调和节点不入 `ArenaSnapshot.FIELDS`。 |
| `arena_sim.gd` `step` 458/504/538，`_hurt_player` 1559，`predict_target_pos` 1879 | 跳过旧场地定时事件；移动、冲刺和击退用 `growth_frame.move_player.call(from,to)`；预测瞄准去掉场边限制，索敌及直击前检查 `segment`，范围推离用 `sweep`。 |
| `enemy_ai.gd` `tick_enemies` 308–312、340–354 | `waypoint(origin,target,radius)` 给追击方向；转角处不隔墙起手。分离、冲撞和击退合成后用 `sweep(prev_pos,proposed,radius)`，再算实际速度和接触伤害。 |
| `arena_projectiles.gd` `tick_projectiles` 74–156、`tick_enemy_shots` 193–204、`tick_enemy_shockwaves` 24 | 用 `segment(from,dest)` 的 `to` 缩短碰撞检测段，比较最近实体与 `wall`，弹道按射程、寿命或实际碰撞结束。成长模式跳过旧 `bounds.has_point` 回收；命中后只对实际落点调 `contact(point,wall,tool)`。震波也要检查墙。 |
| `arena_sim.gd` `_cast_utility` 658、`_growth_control` 706、`_spend_essence` 804、`_report_hit` 1351、`_kill_enemy` 1410/1464 | 成功施法才调 `contact`。Adapter 监听 `weapon_cast`，未发该信号的实际用道可调 `record_path(path)`。保留消耗，协调 B1 避免重复实修。击杀调 `record_kill(uid)`，覆盖持续伤害。隔离 `EVENTS.on_enemy_killed` 里提前解锁隐石蛊的分支，等正式胜利。 |

`enemy_hit` 需从实际命中来源透传稳定 `move_id`。基线 `weapon_and_km.gd` 的 `KILLER_HIT` 只有布尔值，`woven_combat.gd` 的延时任务也未保留招式 ID。若需要扩展这些共享文件的写入范围，请 X 先协调；即时、延时和读档续发都应沿用发招时的 `km.id`。来源缺失时 A4 留空，不按当前选中槽或显示名猜测。

跨块交给 A6 的敌人使用 `combat.entities` 的 `id/kind/pos`；`uid` 仍供旧技能引用。敌我弹在 `combat.projectiles` 以 `hostile` 区分，掉落在 `combat.drops`；其余 Arena 字段在 `combat.arena`。换块期间不得清空实体数组；遗漏仍活着的敌人或提交旧帧会被拒为 `stale`。

猴王的受击、接触与分离半径仍为 36。为通过 64 单位宽的破口，A2 寻路和脚下碰撞的半径上限取 28。直线被挡时按格心寻路，`combat.steering` 最多保留上一帧的下一格提示；地形修订、水位或冰面改变后重查。身体挤到墙角时沿接触切线移动，剩余位移再经 A2 扫掠。

## 复测与胜利入账

在完整隔离副本的项目根目录用 PowerShell 执行。默认只跑独立套件；第二条 Godot 命令另加载 X、A1/A2/A3/A5/A8 与旧战斗循环，存档目录按进程号和启动时间隔离。旧猴巢联测需要给 `Session.create` 显式传入 `generator_version:1`，默认新建 v2 无法触发 D4 猴巢。

```powershell
$env:APPDATA = Join-Path $PWD '.tools\testdata-A4'
New-Item -ItemType Directory -Force -Path $env:APPDATA | Out-Null
& '.tools/bin/Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/growth_a4.gd --quit-after 360
& '.tools/bin/Godot_v4.8-stable_win64_console.exe' --headless --path . --script res://tests/growth_a4.gd --quit-after 360 -- --a4-live
```

独立套件用三个布局验证连续追击、胜利重放和读档去重。替身消费者在读档后用新事件 ID 重报原 `encounter_id`，仍只记一次胜利。联测使用种子 0 的 `ferry4`，分别只凿开 `y=3/4/9/10` 中的一排，检查双方弹道、追击身份、战中落盘续战、撤退失败回滚、回溯、回营和两条绕巢路线。为固定落点，追击时关闭自动攻击，并用测试弹和指定方向的猴王环射；`woven:17` 是测试弹显式携带的 ID。

### G1.2-07：掉落与喂养

`rules/growth/integration/session.gd::_apply` 统一处理显式胜利和 `_commit` 自动清敌。`A4.finish(won)` 成功后、路由战果前，X 在人物副本上调用 `Pickups.settle_wave_end_pickups`，该函数会清空传入的掉落数组。即使数组为空，也要按 `run.gu_upkeep_cost()` 设置 `cult.gu_feed_due` 并结算喂养。足额时 `run.settle_gu_upkeep()` 全额扣款并清欠；余额不足时不扣款，由 `Run.FEEDING.on_upkeep_unpaid(run)` 记下各槽欠费与漏喂次数。足额或免缴时由 X 推进 `cult.feeding.battle_serial`，欠费时由 `on_upkeep_unpaid` 推进，每场胜利只加一。撤离、普通战败和春秋蝉回溯均不缴费、不推进序号。

`--a4-live` 分开核对以下结果：

| 日志 / 场景 | 预期 |
| --- | --- |
| `A4 live handoff` | `VictoryProbe` 原样返回真实 A4 回执；复制 `[1, 6]` 两笔掉落和胜利时的人物快照，另建副本只执行拾取。毛收入固定为 **7 元石、16.8 经验**，副本不写回会话。 |
| `A4 live settlement` | `chase-10:monkey:1:won` 只有一条。实收元石增量为 **7 − 本次实付**，经验仍增 **16.8**。本例余额充足，实付等于应缴，喂养序号加一，欠费、漏喂和休眠均清空。读档、再次结算、换遭遇编号重入同巢后余额与喂养记录不变。 |
| `A4 live upkeep=feed-exact` | 普通石猴战前元石比费用少一，拾取一枚后刚好足额。扣费后余额、欠费均为零，验证先收后缴。 |
| `A4 live upkeep=feed-short` | 普通石猴战前元石比费用少二，拾取一枚后仍差一。保留全部余额，欠费等于应缴，各非豁免槽按自身食性记账，普通模式首次漏喂一次、无休眠。 |

两个普通石猴样例在隔离的 `exact/`、`short/` 存档根目录下使用相同的 `demo-a:monkey:1` 遭遇编号与站位，固定非精英掉落。测试按装备费用设置战前余额，用测试弹击败真实生成的石猴。两者均检查经验增量 2.4、序号只加一，以及 A5 落盘重开后重投致胜命令不重复入账、扣款或记欠。回溯对照开场人物快照；撤离与普通战败保留当时的余额和喂养状态。B 批首胜额外奖励另验。
