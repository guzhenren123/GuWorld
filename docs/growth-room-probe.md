# 江底有天｜排房验算与开发前基线

[多线程任务书](growth-room-tasks.md) · [生成与推进规则](growth-room-generation.md)

**用途：** R1 复核旧选门规则，R2、R3 复核房间容量和门坐标，Q 取得开发前对照。下方脚本只操作内存里的地图副本，借用项目现有 Godot 规则。它不启动游戏流程，不写玩家存档，也没有代替新房间的战斗、交互或通关测试。

## 已有代码的实测结果

2027-01-01，Windows，Godot `4.8.stable.official.6b1d9928d`，`63481ac` 加当前成长模式工作区。每个测试用独立 `APPDATA`，逐一运行。

| 现有入口 | 检查数 | 失败 |
|---|---:|---:|
| `dungeon_core / dungeon_p0 / dungeon_rules / dungeon_journey` | 154 / 64 / 50 / 52 | 0 |
| `growth_a1 / a2 / a3 / a4 / a5 / a6 / a7 / a8` | 48 / 6,191 / 457 / 186 / 44 / 300 / 2,162 / 5,558 | 0 |
| `growth_x` | 783 | 0 |
| 加参复跑 `growth_a4 -- --a4-live`、`growth_a8 -- --with-a1-a2` | 475 / 12,938 | 0 |

前 13 套共 16,049 项；最后两次含基础用例，单列。均为无头运行。原四章快速遍历包含受控清敌；原首圈可不进巢。**这些通过记录不能证明新地图能从第一房打到首领。**

## 排房验算

- `qingmao`、`stone_forest` 两种起程，各用独立路线流跑种子 `0…999`，共 18,000 组选门。同种子在两处得到相同的**房型序列**，各门的目标秘境则跟随起程。再按两种起程 × 四种难度 × 1,000 种子核对 8,000 条路线的配额、保底和战斗强度。收益单独按[行旅规则](growth-room-generation.md#行旅收益)验收。
- 每个种子只计一份房型序列：19、20、21、22、23、24、25 个候选房分别出现 **4、55、135、294、281、182、49** 次。理论下限 18；样本没有出现 18。种子 0、17 都有 23 个候选，门序见生成规则。
- v1 的 0、17 三张 `rows` 逐张相同。验算分别排满 25 个空房位和按 0、17 的实际候选排房。后两张试排图在相同候选数下必须有不同墙格。每扇门各测西流和下泄两态：地标到门外、封门阻断、开门扫掠、射线、室内 5 个落点的敌人脚点通路。首门外是 `(14,12)`，从井边按四邻域走 18 步。
- 从 D3 出发，按示例选门序列用 `A8.move/cross` 逐格走访十房，经过井、左潜梯、右潜梯和断锚回 D3。全程不快行、不挖墙。

**首门要走多久？** 在种子 0 的试排图上，方源带月光蛊，标准难度，用 `Session.step` 从井边向东 9 格再向南 9 格。移速 215，按每秒 60 步，322 步抵达首门外格心 `(928,800)`，约 **5.37 秒**。随后向门冲刺并持续向左共 60 步，未穿墙、未触发旧遭遇、没有受伤。这里给的是按路线移动的模拟时间，不含真人辨认方向、阅读提示或操作时间。

**第二扇门会不会看漏？** 种子 0、17 分别在两种闸位下验证：第一房门外到第二房 a、b 两扇门外的最短步数分别为 2、13，两处回井要走 20、31 格。用 `A8.cross` 先误下井、再上井，4 次都能重新走到首门。远门可能在画面外，R7 需要在清房时同时列出两扇门的方向和收益。

**扩展实测（`--batch`）：** 100 个种子各排两次，房门和布局均能复现。两种水闸状态下共 **200 次十房走访，失败 0**。门格检查包含额外的 25 房满容量样图，不将其算作第 101 个种子。

| 检查 | 次数 | 失败 |
|---|---:|---:|
| 旧规则选门 / 难度与路线组合 / 标准配额与首领基准 | 18,000 / 8,000 / 9 | 0 |
| 门外可达 / 封门无绕路 / 封门阻挡扫掠与射线 / 开门通过 | 各 4,578 | 0 |
| 敌人脚点半径 28 的室内可达性 | 22,890 | 0 |
| 地表、河底及封闭捷径 / 各地标至换层口 | 606 / 1,616 | 0 |

**验证边界：** 试排图以 v1 为底图，按青茅山的路线和地形种子扩展。石林只测了路线与配额。这里用 `#`、`.` 切换单个门格来验几何；正式门态由 RM 推导。`A2` 读取 `A3` 返回的水位快照。走访只检验空间连通和换层，未覆盖实时开门事务、战斗、界面输入、渲染与存档。接入游戏后须按任务书重新验收。

### 复跑方法

在仓库根目录用 PowerShell 执行。脚本从本文取出下方唯一的 GDScript 代码块，写入本次独立临时目录。默认走访 0、17 两张图；把 `$batch` 改为 `$true` 可扩大到 0…99，逐图重建核对并从两种闸位各走一次。缺少汇总、脚本中断或非零退出都算失败。

```powershell
$batch = $false
$doc = Get-Content -LiteralPath 'docs/growth-room-probe.md' -Raw -Encoding UTF8
$code = [regex]::Match($doc, '(?ms)^```gdscript\r?\n(.*?)^```\r?$').Groups[1].Value
if (!$code) { throw '未找到验算脚本' }
$dir = (New-Item -ItemType Directory -Path (Join-Path $env:TEMP "opencode/room-probe-$([guid]::NewGuid())") -Force).FullName
$script = Join-Path $dir 'probe.gd'
[IO.File]::WriteAllText($script, $code, [Text.UTF8Encoding]::new($false))
$old = $env:APPDATA
try {
    $env:APPDATA = $dir
    $extra = @()
    if ($batch) { $extra = @('--', '--batch') }
    $out = & '.\.tools\bin\Godot_v4.8-stable_win64_console.exe' --headless --path . --script $script --quit-after 360 @extra 2>&1
    $status = $LASTEXITCODE
    $out
    if ($status -ne 0 -or ($out -match 'ERROR:') -or !($out -match '^ROOM_PROBE .+ failures=0$')) {
        throw "验算失败：$script"
    }
} finally {
    $env:APPDATA = $old
}
```

### 可执行样例

```gdscript
extends SceneTree

const Catalog = preload("res://rules/brotato/mod_catalog.gd")
const Dungeon = preload("res://rules/dungeon/dungeon_state.gd")
const Difficulty = preload("res://rules/brotato/difficulty.gd")
const A1 = preload("res://rules/growth/world/port.gd")
const A2 = preload("res://rules/growth/terrain/port.gd")
const A3 = preload("res://rules/growth/water/port.gd")
const Ports = preload("res://rules/growth/integration/ports.gd")
const Session = preload("res://rules/growth/integration/session.gd")
# 每侧从北往南、先左后右，值为房次。第十房单列。
const SLOTS = {
    "D3": [1,2,2], "D4": [3,3,3,4,4,4], "D5": [5,5,5],
    "E5": [6,6,6], "E4": [7,7,7,8,8,8], "E3": [9,9,9],
}
var defs = Catalog.new()
var ports = Ports.new()
var command := 0
var counts := {}
var failures := 0

func check(kind: String, ok: bool, context) -> void:
    counts[kind] = counts.get(kind, 0) + 1
    if not ok:
        failures += 1
        print("FAIL ", kind, " ", context)

func examples_for_first_chapter() -> void:
    var d = Dungeon.new()
    # 房次、类型、非首领总额、强制精英、首领
    for sample in [[1,"gu_room",10,0,false], [2,"relic_room",11,0,false],
            [2,"mine_room",11,0,false], [4,"shop_room",0,0,false],
            [5,"elite_room",8,2,false], [7,"forge_room",0,0,false],
            [9,"relic_room",14,1,false], [10,"boss_room",5,0,true]]:
        d.room = sample[0]
        d.room_type = sample[1]
        var quota = d.room_quota(Difficulty.profile("standard"))
        check("quota", [quota.total, quota.elites, quota.has_boss] == sample.slice(2), sample)
    check("boss", d.boss_hp_for_chapter() == 680, d.boss_hp_for_chapter())

func route(seed_value: int, arena: String) -> Array:
    var d = Dungeon.new()
    d.arena_id = arena
    d.start_arena_id = arena
    var rng = RandomNumberGenerator.new()
    rng.seed = seed_value
    var groups = [[], ["gu_room"]]
    for r in range(1, 10):
        d.room = r
        var doors = d.roll_next_portals(defs, rng)
        var types = doors.map(func(p): return p.room_type)
        var unique = {}
        for t in types:
            unique[t] = true
        var ok = unique.size() == types.size() and doors.all(func(p): return p.target_room == r+1 and p.target_arena_id == arena)
        if r == 1:
            ok = ok and types.size() == 2 and types.all(func(t): return t in Dungeon.COMBAT_POOL)
        elif r == 9:
            ok = ok and types == ["boss_room"]
        else:
            ok = ok and types.size() in [2, 3]
        if r == 3: ok = ok and "shop_room" in types
        if r == 6: ok = ok and "forge_room" in types
        if r in [4, 7]: ok = ok and "elite_room" in types
        check("route", ok, [arena, seed_value, r+1, types])
        groups.append(types)
    for level in Difficulty.ORDER:
        var ok = true
        for r in range(1, 11):
            d.room = r
            for t in groups[r]:
                d.room_type = t
                var q = d.room_quota(Difficulty.profile(level))
                ok = ok and Dungeon.ROOM_TYPES.has(t) and q.has_boss == (r == 10)
                ok = ok and (q.total == 0) == (t in Dungeon.SAFE_POOL)
                ok = ok and q.total >= q.elites and q.elites >= 0 and q.max_alive > 0 and q.spawn_interval > 0
                if t == "elite_room": ok = ok and q.elites >= 2
                ok = ok and d.effective_wave_index() == ceili(r / 2.0)
        check("profile", ok, [arena, seed_value, level])
    return groups

func carve(rows: Array, x1: int, x2: int, y1: int, y2: int, glyph := ".") -> void:
    for y in range(y1, y2+1):
        for x in range(x1, x2+1):
            rows[y][x] = glyph

func pos(layout, x: int, y: int) -> Dictionary:
    return {"band":layout.band, "x":x*64.0+32.0, "y":y*64.0+32.0}

func path(s, a, b, radius := 12) -> Array:
    var reply = A2.resolve("path", s, {"from":a, "to":b, "radius":radius})
    if not reply.ok and (reply.code != "blocked" or reply.value.get("reason") != "no_path"):
        check("path_error", false, [a,b,reply])
    return reply.value.get("cells", [])

func place(w, groups: Array) -> Dictionary:
    var doors = {}
    for l in w.layouts.values():
        l.rows.resize(14 if l.band == 4 else 6)
        while l.rows.size() < {3:50, 4:56, 5:33}[l.band]:
            l.rows.append("#".repeat(61))
    for site in SLOTS:
        var l = w.layouts[w.sites[site].layout]
        var b = 0 if site[0] == "D" else 30
        var y0 = 17 if l.band == 4 else 7
        var rows = l.rows
        carve(rows, b+14, b+16, y0-1, y0+13*(3 if l.band == 4 else 2)-2)
        if l.band == 4:
            var x0 = 20 if site == "D4" else 38
            carve(rows, x0, x0+1, 14, 15)
            carve(rows, mini(x0,b+14), maxi(x0+1,b+16), 15, 15)
        for k in SLOTS[site].size():
            var depth = SLOTS[site][k]
            var slot = k - SLOTS[site].find(depth)
            if not groups.is_empty() and slot >= groups[depth].size(): continue
            var id = "c1.r%02d.%s" % [depth, "abc"[slot]]
            var left = k % 2 == 0
            var x = b + (1 if left else 18)
            var y = y0 + 13 * int(k / 2)
            var gate = b + (13 if left else 17)
            var sign_in = -1 if left else 1
            carve(rows, x, x+11, y, y+11)
            if not groups.is_empty() and depth > 1:
                var rng = RandomNumberGenerator.new()
                rng.seed = ("2:%d:qingmao:%s:shape:0" % [w.seed, id]).hash()
                match rng.randi_range(0, 2):
                    1:
                        carve(rows, x+4, x+5, y+2, y+3, "#")
                        carve(rows, x+6, x+7, y+8, y+9, "#")
                    2:
                        carve(rows, x+4, x+4, y+1, y+5, "#")
                        carve(rows, x+7, x+7, y+6, y+10, "#")
            var spawns = []
            for v in [1,3,5,7,9]:
                spawns.append(pos(l, gate+10*sign_in, y+v))
            doors[id] = {"site":site, "x":gate, "y":y+5, "outside":pos(l,gate-sign_in,y+5),
                "inside":pos(l,gate+sign_in,y+5), "spawns":spawns}
        if site == "D3":
            carve(rows, 1, 29, 33, 48)
            doors["c1.r10.a"] = {"site":site, "x":15, "y":32, "outside":pos(l,15,31),
                "inside":pos(l,15,33), "spawns":[pos(l,5,39),pos(l,25,39),pos(l,8,44),pos(l,22,44),pos(l,15,45)]}
    return doors

func travel(s, op: String, args: Dictionary) -> bool:
    command += 1
    var reply = ports.invoke("A8", op, s, args, "probe:%d" % command)
    if not reply.ok or reply.value.get("hit", false): return false
    s.nav = reply.patch.get("nav", s.nav)
    return op != "move" or s.nav.pos == args.to

func walk(s, target: Dictionary) -> bool:
    var cells = path(s, s.nav.pos, target)
    if cells.is_empty(): return false
    for c in cells.slice(1):
        var foot = pos(s.world.layouts[c.layout], c.x, c.y)
        if not travel(s, "move", {"to":foot, "radius":12}): return false
    return s.nav.pos == target

# 用每秒 60 步的行走规则测首段。试排图只在内存中；出生后全程靠 step 移动。
func first_approach(s, d) -> void:
    var session = Session.new(defs, "")
    var run = Session.Run.new(defs, "character_ri_fang_yuan_proto", "weapon_ri_moon_blade", "qingmao", 0)
    run.game_mode = "growth"
    run.awakening_pending = false
    for style in ["ice","lightning"]:
        check("loan", run.add_item(defs.control_gu[style].id), style)
    var hp = run.compute_stats().max_hp
    var start = s.world.sites.D3.pos
    session.state = s.duplicate(true)
    session.state.merge({
        "nav":{"site":"D3","pos":start,"last_camp":"D3","seen":{},"marks":[],"ropes":{}},
        "meta":{"character_id":"probe","seed":0,"generator_version":1,"tick":0,"schema":1},
        "actor":run,"combat":{"status":"idle","entities":[]},
        "journal":{"serial":0,"commands":{},"events":{},"hp":hp,"opener":{},"cooldowns":{},"motion":{},"nest_attempts":0}
    }, true)
    Ports.freeze(session.state.world)
    var dt = Session.Tick.DT
    var speed = run.compute_stats().move_speed
    for target in [Vector2(d.outside.x, start.y), Vector2(d.outside.x, d.outside.y)]:
        while session.state.meta.tick < 900:
            var p = session.state.nav.pos
            var delta = target - Vector2(p.x,p.y)
            if delta.length() < 0.01: break
            var reply = session.step(delta / (speed*dt))
            if not reply.ok:
                check("approach_step", false, [p,reply.code])
                return
    var end = session.state.nav.pos
    var ticks = session.state.meta.tick
    print("D3_APPROACH speed=", speed, " ticks=", ticks, " seconds=", ticks*dt, " position=",end)
    check("approach_step", ticks <= 900 and abs(end.x-d.outside.x) < 0.01 and abs(end.y-d.outside.y) < 0.01, end)
    for i in 60:
        var reply = session.step(Vector2.LEFT, {}, i == 0)
        var foot = session.state.nav.pos
        var motion = session.state.journal.motion
        var ran = i > 0 or motion.get("dash_timer", 0) > 0
        var outside = foot.x >= (d.x+1)*64 + Session.BODY_RADIUS - 0.01
        check("dash", reply.ok and ran and outside and session.state.combat.status == "idle" and session.state.journal.hp == hp, [i,foot])
    var contact = session.state.nav.pos
    var here = A1.locate({"world":s.world,"pos":contact})
    var ray = A2.resolve("trace", s, {"from":contact,"to":d.outside})
    check("contact", here.found and here.cell.x == 14 and here.cell.y == 12 and ray.ok and ray.value.clear, contact)

func fork_and_well(s, doors) -> void:
    var w = s.world
    var home = w.sites.D3.pos
    var a = doors["c1.r02.a"].outside
    var b = doors["c1.r02.b"].outside
    var origin = doors["c1.r01.a"].outside
    var lengths = [path(s,origin,a).size()-1, path(s,origin,b).size()-1,
        path(s,a,home).size()-1, path(s,b,home).size()-1]
    check("fork", lengths == [2,13,20,31], lengths)
    var sample = s.duplicate()
    sample.meta = {"character_id":"probe"}
    sample.nav = {"site":"D3","pos":home,"last_camp":"D3","seen":{}}
    var down = travel(sample,"cross",{"exit_id":"well_up_surface"}) and sample.nav.site == "D4"
    var up = down and travel(sample,"cross",{"exit_id":"well_up"}) and sample.nav.site == "D3"
    check("wrong_turn", up and walk(sample,origin), sample.nav.pos)

func visit(s, doors: Dictionary) -> bool:
    var w = s.world
    s.meta = {"character_id":"probe"}
    s.nav = {"site":"D3", "pos":w.sites.D3.pos, "last_camp":"D3", "seen":{}}
    var exits = {}
    for l in w.layouts.values():
        for e in l.exits: exits[e.id] = e.from
    var picks = ["c1.r01.a","c1.r02.b","well_up_surface","c1.r03.b","c1.r04.a","drop_d4",
        "c1.r05.a","c1.r06.b","rise_e4_river","c1.r07.a","c1.r08.a","bank_up","c1.r09.a","c1.r10.a"]
    for key in picks:
        if exits.has(key):
            var c = exits[key]
            if not walk(s, pos(w.layouts[c.layout], c.x, c.y)): return false
            if not travel(s, "cross", {"exit_id":key}): return false
            continue
        if not doors.has(key): return false
        var d = doors[key]
        if not walk(s, d.outside) or s.nav.site != d.site: return false
        var rows = w.layouts[w.sites[d.site].layout].rows
        rows[d.y][d.x] = "."
        var round_trip = walk(s, d.inside) and walk(s, d.outside)
        rows[d.y][d.x] = "#"
        if not round_trip: return false
    return s.nav.site == "D3" and s.nav.pos == doors["c1.r10.a"].outside

func verify(w, doors: Dictionary, walk_route: bool) -> void:
    check("world", A1.validate({"world":w}).valid, w.seed)
    var s = {"world":w, "terrain":{"revision":0,"edits":{},"bridges":{}}, "water":{}}
    var flow = A3.resolve("reflow", s, {"cells":[], "command_id":"start", "character_id":"probe"})
    check("water", flow.ok, flow.code)
    if not flow.ok: return
    s.water = flow.patch.water
    for mode in ["west", "down"]:
        if s.water.gate != mode:
            flow = A3.resolve("set_gate", s, {"mode":mode,"command_id":mode,"character_id":"probe"})
            if flow.ok: s.water = flow.patch.water
        check("gate", s.water.gate == mode, mode)
        if walk_route and w.seed == 0 and mode == "west":
            first_approach(s, doors["c1.r01.a"])
        if walk_route and w.seed in [0,17]:
            fork_and_well(s, doors)
        for id in doors:
            var d = doors[id]
            var site = w.sites[d.site]
            var rows = w.layouts[site.layout].rows
            var hint = [w.seed, mode, id]
            var approach = path(s, site.pos, d.outside)
            check("reach", not approach.is_empty(), hint)
            if id == "c1.r01.a": check("first", approach.size()-1 == 18, hint)
            check("locked", path(s, d.outside, d.inside).is_empty(), hint)
            var segment = {"from":d.outside, "to":d.inside, "radius":12}
            var impact = A2.resolve("sweep", s, segment)
            var ray = A2.resolve("trace", s, segment)
            check("blocked", impact.ok and impact.value.hit and ray.ok and not ray.value.clear, hint)
            for foot in d.spawns:
                check("enemy", not path(s, d.inside, foot, 28).is_empty(), [hint,foot])
            rows[d.y][d.x] = "."
            var sweep = A2.resolve("sweep", s, segment)
            ray = A2.resolve("trace", s, segment)
            check("enter", sweep.ok and not sweep.value.hit and sweep.value.pos == d.inside and ray.ok and ray.value.clear, hint)
            rows[d.y][d.x] = "#"
        for l in w.layouts.values():
            var a = w.sites[l.side_sites.west].pos
            var b = w.sites[l.side_sites.east].pos
            check("road", path(s, a, b).is_empty() == (l.band == 4), l.id)
            for e in l.exits:
                var foot = pos(l, e.from.x, e.from.y)
                check("exit", not path(s, w.sites[e.from_site].pos, foot).is_empty(), e.id)
        if walk_route: check("visit", visit(s, doors), [w.seed, mode])

func _initialize() -> void:
    if not defs.load_all() or not ports.load_rules():
        quit(1)
        return
    examples_for_first_chapter()
    var batch = "--batch" in OS.get_cmdline_user_args()
    var hist = {}
    var examples = {}
    for i in 1000:
        var groups = route(i, "qingmao")
        check("same_types", groups == route(i, "stone_forest"), i)
        var total = 0
        for g in groups: total += g.size()
        hist[total] = hist.get(total, 0) + 1
        if i in [0, 17] or (batch and i < 100):
            examples[i] = groups
        if i in [0, 17]:
            print("seed=", i, " candidates=", total, " ", groups.slice(1))
    print("candidate_histogram ", hist)
    var base = A1.build({"seed":0, "generator_version":1})
    var other = A1.build({"seed":17, "generator_version":1})
    for id in base.layouts:
        check("v1_rows", base.layouts[id].rows == other.layouts[id].rows, id)
    var full = base.duplicate(true)
    var all_doors = place(full, [])
    check("capacity", all_doors.size() == 25, all_doors.size())
    verify(full, all_doors, false)
    var surfaces = {}
    for i in examples:
        var input = {"seed":i, "generator_version":1}
        var w = A1.build(input)
        var again = A1.build(input)
        var doors = place(w, examples[i])
        var duplicate_doors = place(again, examples[i])
        check("rebuild", doors == duplicate_doors and w.layouts == again.layouts, i)
        var expected = 0
        for g in examples[i]: expected += g.size()
        check("sample", doors.size() == expected, i)
        if i in [0,17]: surfaces[i] = w.layouts.surface3.rows.duplicate()
        verify(w, doors, true)
    check("shape", surfaces[0] != surfaces[17], "surface3")
    print("ROOM_PROBE ", counts, " failures=", failures)
    quit(1 if failures else 0)
```
