# A6 实景接入

每个画布持有一个 `preload("res://app/growth/field/view.gd").new()`。X 在帧更新后调用
`model = field.present(frame)`，在该画布的 `_draw()` 中调用 `field.draw(self, model)`。
绘制和输入都使用最后一次 `present` 的模型。切档、换层、改变焦点或视口后重新呈帧。
模型、相机和屏幕点都留在界面层。

## 帧与坐标

- `viewport:[w,h]` 是画布逻辑尺寸。`nav.pos:{band,x,y}` 是唯一玩家脚点；`nav.site`
  取 `sites` 中的场景名。`nav.seen` 按 `布局:x:y` 判断已探格。`links/camps` 可原样传入。
- `terrain_view:{revision,layouts,edits}`、`water_view:{gate,cells,warnings}` 按公共约定。
  事件由 X 更新为当前帧；可见格单独比较材质、水位、冰、电、警告和出口，支持同修订号换档和回溯。
  `warnings` 可传 A3 的 `water.warning` 事件数组或其载荷数组（`bell`、`wet_line`、`cells`）。
- 实景另读 `water_view.wheel`、`water_view.tracks` 两个布尔值，显式 `false` 也生效。
  缺字段时分别按 `gate == "west"`、`gate == "down"` 兼容。无需下游路线、泉压或新布局。
- 有桥时透传 `terrain_view.bridges`。以桥面格键标记的 `temporary` 连接画面中的本带与下一带
  （同一世界坐标），`crust` 画成干地。仅桥缝范围允许另一带的角色入画，不能直接选中。
  桥下视角需要同时提供上带布局和桥面记录。
- `actors:[{id,kind,pos}]` 中 `enemy` 另取实际的 `icon`、`name`、`spawning`，预警期间画浅色圈。
  `projectile` 不参与点击；敌弹按实际速度、剩余寿命和 `CombatField.segment` 的墙前落点画至多 0.45 秒的预警。
  玩家用已有站姿。`battle` 给出在场、待出和敌名；在场包括预警中的活敌。
  `hints:[{kind,site,text}]` 只取当前地标可显示的首条提示。X 仍需按已知信息裁剪；
  视图另遮盖首圈样图中由岩壁包围的矩形 S 舱及内部实体，隐藏未探 F 标记。
- 可选 `time` 是秒，建议传模拟时间以便暂停；缺省用本地时钟。可选 `alpha`、`previous_pos`
  和每个 `actor.previous_pos` 表示同一步的插值。缺省直接画当前值；跨带和大位移直接落位。
- `world_to_screen(pos) -> Vector2`、`screen_to_world(point, band) -> Dictionary` 共用旧相机。
  两带间的 42 单位高差只用于透视绘制。输入点先转为画布局部坐标，已由 Godot 换算的事件不再缩放。

## 绘制与输入

先画地面、破口、水面与预警，再由低到高画各带。每带先画桥板，再按脚点 y 排岩壁、
地标和人物，同深度用类型和稳定 ID 排序。最后画暗角、地名和提示。

X 先处理模态框和舆图，再调用 `field.intent(input, model)`。`input` 为
`{kind:"click"|"tap"|"mouse"|"touch"|"aim"|"interact", point:Vector2}`，也接受 `position`。
只处理 `field` 焦点、当前模型、窗口内的主指或左键；跳过取消、抬起、回声、已消费事件和触摸派生鼠标。
空字典没有动作。示例：

```gdscript
{"target":"X", "op":"interact", "args":{"exit_id":"well_up",
    "cell":{"layout":"ferry4","x":5,"y":3}, "pos":{"band":4,"x":352.0,"y":224.0}}}
{"target":"X", "op":"aim", "args":{"pos":{"band":4,"x":416.0,"y":224.0}}}
```

`exit_id` 只在出口返回，直接取当前布局的 `exits[].id`。点中同层实体时 `aim` 另带 `actor_id`。
X 负责校验交互距离、通路、战斗状态和命令身份，交由对应规则包执行。A6 不提交移动、伤害或事件。

## R7 首房与岔口

- `RM.inspect` 提供提示、两门的方向与收益来源，以及下一个转弯格。实景 `room.waypoint` 是同层格心，
  用来画箭头；`1` / `2` 或点击路标只切换预览。画面和预览不写 `nav.seen`。
- `terrain_view.gates` 按格键覆盖静态墙的绘制。只高亮 `interactable_gate_id` 对应的门。
  点击门或门牌返回 `interact`，参数含 `gate_id`、`character_id`、`revision`；锁门另有 `reason`。
  控制器只更新预览或提示锁因。预览过期直接丢弃。迎着门槛走或冲刺，A8 在首次实际碰到门时发出
  `room.enter_requested`。X 在同一次移动中复核并过门。停步、沿廊擦过、按 `F`、点击门牌都不选路。
- `Tab` 开舆图，`I` 翻行旅卷，`Esc` 歇脚。`P / I / U / K` 分别查看属性、背包、修炼和杀招。
  导航、操作、路标和菜单共用 `control_skin.gd` 的按钮和键帽。`py tools/build_growth_controls.py`
  可重新绘制 `art/mod/growth/controls.png`。触屏隐藏导航快捷键，入场时保留按住的移动摇杆。
- `tests/growth_rooms_ui.gd` 可无头自测；单窗加 `-- --capture --no-transitions` 将截图保存在
  日志 `GROWTH_ROOMS_UI artifacts=` 所列目录。`x0-` 为公共样例，`loot-` 为受控行囊、矿脉和地面拾取，
  `bc1-`、`bc2-` 见下，其余来自大厅新建。加 `--small-window` 检查小窗；加 `--controls` 只走第一条路线并检查操作区。

### 开放区、重试与通关

- 后续最多三条路标。按 `1` / `2` / `3` 或点路标预览秘境、房型、风险、收益来源和入场方式。
  实体门按门号预览；开放区按 `room_id` 预览，只在向 `RM.inspect` 请求路线时转换为兼容键。
  `Gates.has_lock` 区分实体锁与开放区，`locked` 仅表示该选项当前不可选。旧样例缺 `has_lock` 时沿用门格判定。
- 开放区的轮廓来自真实 `cells`，入口取 `Gates.entries`。兼容门位是普通地面，按 `F`、点地和预览均不入房。
  走入当前区域由 A8 和 X 在同一次移动中处理，控制器只读 `auto_enter_room_id`，清除旧瞄准和按钮触点并提示。
  未轮到和未选区域可以经过；交战中或已清后再次进出不重开。安全区首次进入记进度，直接显示服务。
- 战中显示本次尝试、补怪、首领血量和春秋蝉可用状态。按 `Esc` → `T` → `Enter` 撤回最近营地，
  确认前按 `Esc` 取消。`Tab` 打开舆图，`Q` / `E` 选营地，`Enter` 先预览再确认。战中快行也会撤出。
  v2 舆图只列踩过的营地，快行资格以 A8 预览为准；只投影已探格、已知连接和已探门态，隐藏全章候选与敌群。
- 撤出或战败后只引回原分支，重新走入即重试。保留经验与已拾物，放弃本次交战未拾取的掉落。
  `B` 收起或重看战果。战果取本房本次 `journal.settlement`，列出击杀经验、蛊材、战中拾取、喂养和净变；
  `journal.ground` 中本房剩余元石另行提示，走近拾取。首领先倒仍须清完随从和待出敌人。10/10 后可继续探索，
  或展开战果按 `H` 保存回大厅。触摸取消、拖出后返回、切换界面后的旧抬起和模拟鼠标均不重复确认。

### 服务、升级与参悟

- 清房后左栏列出待选属性与参悟次数，`G` 收起或展开。战斗中只显示次数。`1` / `2` 仍只切路标。
- 可回访已选安全房，右栏显示服务价格、效果和不可用原因。坊市每种货品限购一份，石室与奇遇每房限选一项。
  走近行囊、矿脉、宝匣或疗伤泉，按 `F` 或点物件向 `RM.search` 提交交互。`F` 优先处理脚下出口和附近物资；
  在服务区内离开泉边可用它轮选服务。
- 点击某项直接确认；键盘用 `J` / `L` 轮选属性与参悟、`Enter` 确认高亮项。跳过参悟只消耗该次参悟。
  服务回执列出实际净变化；选项失效后需重新选择。重试同一意图沿用角色、操作、房间修订和选项生成的命令号。
- `bc1-upgrades`、`bc1-stat-receipt`、`bc1-insight-receipt` 来自 X0 首清档的正式存读，
  同目录保留 `upgrade-0.v1` 至 `upgrade-2.v1`。服务截图来自 `F.service_room` 的受控房形，
  仅在内存接收保存请求，不能用作深层房间正式落盘的证据。
- `bc2-` 从选档页另建标准难度行旅（青茅山 0 方源、石林 17 白凝冰）。用 A8 逐格走到目标附近，按键或触摸跨界。
  深层战斗用受控 A4 伤害、致命帧和半血帧加速，结算、服务、存读经过正式 Session；不能计作真人通关。
  `bc2-saves/` 下各目录单独保留账号、索引和角色档，测试在同进程另建 Session 核对。
  窗口参数用 `--windowed --resolution 1280x800`；小窗用 `--windowed --resolution 960x600`，
  并在 `-- --capture --no-transitions` 后追加 `--small-window`。按实际窗口像素取整后向视口发送触摸和拖动事件。

`tests/growth_a6.gd` 使用独立样例帧。无窗口运行测投影和意图；窗口加 `-- --capture` 测渲染，
按进程号输出 `user://growth-a6-<PID>/`，包括原生画布和项目 `canvas_items / keep` 两种取景。

## G1.2-02：D4 旧渠

在未开墙、高口或低口档，沿 `(5,4) → (24,4) → (24,10) → (22,10)` 走至
`ferry4:22:10`（脚点 `{band:4,x:1440,y:672}`）。切闸时等 X 的湿线预警结束、刷新水面后观察：

- 西流：右侧 `ferry4:25:10` 木轮转动，红色叶片和水花可辨。`model.wheel` 为真，
  `model.wheel_cell` 是该格键，`model.wheel_angle` 是随帧时间变化的弧度值。
- 下泄：左侧 `ferry4:18:10` 至 `ferry4:21:10` 出现两排交错的石猴掌印。
  `model.tracks` 为真，`model.track_cells` 列出可见格键。

字段反映当前画面；越层、离开 D4、打开舆图、超出视口或隔墙时不返回相应图形位置。
两种提示画在地面和角色之间，不注册碰撞或点击目标。两窗截图后缀为
`d4-west.png`、`d4-west-turn.png`、`d4-down.png`。测试比较轮辐和滩面的局部像素。
