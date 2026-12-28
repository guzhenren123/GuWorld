# GuWorld 原著设定核对

核对对象为 GuWorld 0.2.2 的 20 波生存模式。原著出处按卷内节名或阅文英文版章节标注。本文涉及青茅山、王庭福地和狐仙福地的剧情。

下表记录核对时发现的差异。随后已校正狡电狈、百家追兵、魅蓝电影、荒兽泥沼蟹的名称，以及毛民天地流、力气蛊逆炼和方源开窍的说明。石猴王奖励的说明已改为当前的商铺解锁规则，三才截锋阵已注明同人模组来源。其余剧情与战斗规则仍按表中所述的游戏版本运行。

## 战斗取材与游戏规则

以下节号按本地《蛊真人》文本的分卷目录记录。每次可选的蛊虫、触发波次、凝聚时长和战斗数值均为适配 20 波生存玩法的设计。

| 原著情节 | 在战斗中的用法 |
| --- | --- |
| 卷一第 114 节《洞中有猴王》、第 150 节《我只是帮自己》、第 167 节《第四头？！》中，蛊虫帮助宿主作战。雷冠头狼身上的野蛊逃散后，方源追上雷盾蛊，借春秋蝉的气息镇伏，再消耗真元炼化。 | [野蛊寄生](../rules/brotato/wild_gu.gd)使宿主减伤，寄有移动蛊时还会提速。宿主残血或死亡时双蛊逃散。每次只可炼一只，方源的镇伏不消耗回溯次数。青茅山第一波提前提供雷盾、雷翼两种选择，其他战场按当地敌人与物产配蛊。 |
| 卷一第 25 节《春光正明媚》有连续两发月刃，第 63 节《月下赠玉皮，地花藏白豕》写到小光蛊辅助月光蛊。 | [月刃散手](../rules/brotato/weapon_and_km.gd)沿起手方向连续出刃。第三刃以蛊意为条件，小光蛊的增益只计一次。 |
| 卷一第 71 节《力可扛猪思低调》与第 111 节《元石不过身外物》写到白豕蛊增长肉身力量，有一猪之力的上限。 | 局内通过近身命中逐波淬体，力量记在蛊师身上。换下白豕蛊仍可受益。 |
| 卷二第 115 节《胜和败》写到冰刃风暴逐渐壮大。卷五第 290 节《好尴尬啊》写到催动仙道杀招失败的风险。 | 冰刃风暴逐渐扩大并增伤。将催招失败的风险借用到[凡人杀招](../rules/brotato/canon_combat.gd)，按配方显示当前蛊虫，越接近成招，受击反噬损失的真元越多。 |

## 人物和十绝体

| 项目 | 游戏与原著的差异 | 依据 |
| --- | --- | --- |
| 方源开窍 | 游戏普通开局随机给资质，部分战场套用预设，还允许在开窍界面选十绝体。原著青茅山开窍是丙等四成四，甲等九成是后来借血颅蛊等剧情变化得到的。方源在未选十绝体时可点「原著开窍」固定为丙等四成四。 | [开局规则](../rules/brotato/run_state.gd#L179) · [觉醒界面](../app/ui/setup_awaken_view.gd) · [角色数据](../content/mod/characters.json#L19) · [卷一《压着你打！》](https://www.sobqg.com/read/guzhenren/18153004.html) · [卷一《杀人放血心狠，因祸得福手辣！》](https://www.hetushu.com/book/7640/5345437.html) |
| 春秋蝉 | 六转、本命、回到过去都有依据。游戏改成受到致死伤害自动回到本波开场，扣元海上限 20% 的真元和 10 气运，每波最多一次、每局最多两次。原著方源要付出性命，把自身修为等作为推动回溯的代价，成败存在风险，回溯时间也随情境变化。 | [回溯规则](../rules/brotato/arena_sim.gd#L176) · [阅文英文版第 2 章](https://www.webnovel.com/book/7996858406002505/21533591984989882) · [阅文英文版第 19 章](https://www.webnovel.com/book/reverend-insanity_7996858406002505/rank-six-vital-gu-the-spring-autumn-cicada%21_21567889714767824) · [卷三《不犯同样的错误（上）》](https://www.95kxs.net/reader/41/41972/17681124.html) |
| 白凝冰 | 游戏两套形貌都以十成北冥冰魄开局。原著白家最初测出甲等九成九，修行后达到十绝。阴蛊转身后资质降至九成，再随修行逐步回到十成。游戏的形貌切换和列传都写明这是共用战斗数值的造型选择。 | [角色数据](../content/mod/characters.json#L28) · [游戏列传](heroes.md#造型与原著) · [卷一《白相仙蛇》](https://www.piaotia.com/html/3/3355/1919857.html) · [卷一《走向各自的命运》](https://www.wkzw.org/book/1489/1135357.html) |
| 黑楼兰 | 大力真武体、暴熊外貌和暗渡解封有原著依据。原著王庭福地篇的黑楼兰已是五转巅峰，能以力道杀招打出人力虚影。游戏可以选暴熊形貌从低阶战场起步，十次命中冲击波、固定减伤和压力霸体属于战斗设计。 | [角色数据](../content/mod/characters.json#L55) · [卷三《大力真武体》](https://cn.shubaoc.com/novel/85u/3cw3c_2.html) · [卷三《双魔》](https://www.95kxs.net/reader/41/41972/17699623.html) |
| 十绝体名录 | 游戏实装八种体质，其中纯梦求真体为砚石老人所造，与先天体质共用选择界面。原著影无邪的早期版本只有九个时辰寿命，还有记忆消弭的缺陷。森海轮回是原文中明确出现的人祖之女，游戏把这一名称留在候选栏，具体体质玩法待补。太日阳莽的光宇并修、古月阴荒的暗宙并修、万金妙华的水金并修在数据里已注明为游戏改编，现有出处不足以据此认定原著流派。 | [体质规则与候选栏](../content/mod/physiques.json#L91) · [卷四《再立绝阵局势危》](https://www.95kxs.net/reader/41/41972/19656680.html) · [《我不信！》中的人祖传](https://www.piaotia.com/html/3/3355/5398555.html) |
| 永固蛊与爆窍 | 原著砚石老人确实用永固仙蛊为白凝冰稳固空窍，在该情节中维持三个月。游戏把它做成可以买到的一次加固，满压触发时抵消一次爆窍，压力条和计时也属于游戏机制。 | [永固蛊商品](../content/mod/items.json#L27) · [卷三《阴谋》](https://www.qingkan9.com/guzhenren1/1089825/) |

## 蛊虫、炼蛊和修行

| 项目 | 游戏与原著的差异 | 依据 |
| --- | --- | --- |
| 白豕蛊 | 游戏保留近战攻击，每波近身命中六次可增加 1 点贴身攻伐，本局最多增加 3 点。普通挥击每两次显影一次，持有全力以赴蛊时每击显影。原著的白豕蛊用来养出永久的一猪之力，方源把它炼成白玉蛊后，体内积累的力量仍留着。兽力虚影有原著依据，但小说中有全力以赴蛊等单独的催动手段。 | [白豕蛊数据](../content/mod/weapons.json#L3896) · [卷一《白玉蛊》](https://www.sobqg.com/read/guzhenren/18153070.html) · [卷二《撕了童子》](https://www.sobqg.com/read/guzhenren/18153338.html) |
| 血颅夺资术 | 游戏做成标为三转、消耗灵材和珍材的洗髓配方，真元上限增加 120，另加血道道痕，配方把后者写作心得。原著借的是四转血颅蛊，关键条件是以亲族血液炼成血泉，灌溉空窍提升资质。 | [血颅夺资术配方](../content/mod/recipes_full.json#L175) · [结算规则](../rules/brotato/run_state.gd#L975) · [卷一《血幕天华》](https://www.hetushu.com/book/7640/5345433.html) · [卷一《杀人放血心狠，因祸得福手辣！》](https://www.hetushu.com/book/7640/5345437.html) |
| 胆识蛊 | 游戏里可以在商铺买到并长期持有，击杀摄魂目标会积累伤害层数、触发残魂爆裂并回血。原著的胆识蛊从荡魂山的胆石取得，使用后壮魂，后来才借气囊蛊将其带出荡魂山用于交易。 | [胆识蛊数据](../content/mod/items.json#L444) · [击杀逻辑](../rules/brotato/arena_sim.gd#L1705) · [《战力激增》](https://m.51read.org/xiaoshuo/366720/zhangjie/10203746) · [《三转气囊蛊》](https://www.95kxs.net/reader/41/41972/17843558.html) |
| 商铺通用二合一 | 游戏将相同蛊虫的同转副本直接合成高一转的同名蛊，炼蛊台也提供通用的升转配方。原著有同种蛊作为材料的配方，比如两只一转酒虫搭配四酒才能炼成二转四味酒虫。月光蛊则可加入不同辅蛊，走向不同蛊方。 | [二合一规则](../rules/brotato/run_state.gd#L1393) · [通用升转与原著配方](../content/mod/recipes_full.json#L2) · [原著《半生积累成泡影，唯有本命长久存》](https://www.hetushu.com/book/7640/5345345.html) · [原著《我会输得很惨》](https://www.hetushu.com/book/7640/5345344.html) |
| 炼蛊流派 | 原著用词是「人族隔绝流」和「毛民天地流」。后者借天地之力，可能招致天意干预或灾劫。游戏叫「毛民自然流」，用元石费用、炸炉损失和圆环成色体现两种选择，同配方连败两次的保底也是游戏规则。 | [炼蛊界面](../app/compendium_ui.gd#L1759) · [《双方炼蛊》](https://www.95kxs.net/reader/41/41972/20130588.html) · [《方源的判断》](https://www.sobqg.com/read/guzhenren/18154356.html) |
| 力气蛊逆炼方向 | 当前配方把风气蛊变成力气蛊列在「合炼」，把「力气返风」列在「逆炼」。原著指明方源是以四转风气蛊为输入，逆炼得到三转力气蛊。兽影化实保留了原著作用，菜单上的逆炼方向值得纠正。 | [合炼配方](../content/mod/recipes_full.json#L262) · [力气返风](../content/mod/recipes_full.json#L382) · [《潜魂兽衣蛊》](https://www.sobqg.com/read/guzhenren/18153487.html) |
| 喂养 | 游戏每波按主战蛊的转数扣元石，欠费增加耗元。原著还要看蛊的食物种类和时限。比如玉皮蛊与白玉蛊都吃玉石，但间隔与分量不同。方源有过蛊虫因缺粮饿死的经历。 | [波间喂养](../rules/brotato/run_state.gd#L1821) · [《白玉蛊》](https://www.sobqg.com/read/guzhenren/18153070.html) · [《晋升三转》](https://www.maoyouzs.com/n/guzhenren/278.html) |
| 酒虫 | 原著确有真元体积减半、质量升一小阶的实例，四味酒虫的两只酒虫加四味酒配方也保留了。游戏把结果放进统一的精元池，用固定 2.4 倍折算并限每波两次。原著实际区分一转初阶、中阶等质地，且使用酒虫本身也有耗元。 | [真元提纯规则](../rules/brotato/cultivation_v2.gd#L319) · [酒虫配方](../content/mod/recipes_full.json#L286) · [《压着你打！》](https://www.sobqg.com/read/guzhenren/18153004.html) · [《我会输得很惨》](https://www.hetushu.com/book/7640/5345344.html) |

天元宝莲配合甲等资质催动二转背甲蛊有原著依据。方源在黄龙江一带明确提到，这一组合让一转的他有足够快的真元恢复来使用二转蛊。游戏用资质门槛和额外耗元固定重现这一用法。游戏里的二转隐鳞蛊也确实要求同时有隐石蛊与鱼鳞蛊，现行配方与原著吻合。 [天元宝莲规则](../rules/brotato/run_state.gd#L253) · [《夜宿树冠》](https://www.luocsa.com/0/284/169162.html) · [隐鳞蛊配方](../content/mod/recipes_full.json#L240) · [卷一《天地我在独行》](https://www.piaotia.com/html/3/3355/1793343.html)

## 战场和杀招

| 项目 | 游戏与原著的差异 | 依据 |
| --- | --- | --- |
| 青茅山狼潮 | 电狼和雷冠头狼有原著出处。游戏另有一只「雷冠狈」，对应的原著兽名是「狡电狈」。游戏把狼潮压缩成波次，并加入站灵泉回血、引狼进落雷区等战斗规则。原著中的灵泉还关系到古月家族存续和天元宝莲生长。 | [雷冠狈数据](../content/mod/arenas.json#L53) · [青茅山事件](../rules/brotato/arena_events.gd#L93) · [卷一《雷冠头狼》](https://www.hetushu.com/book/7640/5345402.html) · [阅文英文版第 168 章与译注](https://www.webnovel.com/book/reverend-insanity_7996858406002505/lightning-lycan_25930076470178817) |
| 石林秘洞 | 原著方源杀玉眼石猴王后亲手捉到隐石蛊，游戏只把它加入后续商店的候选货品。原著隐石蛊只能隐去身体，游戏改成冲刺时短暂隐身并留下幻影。 | [石猴王奖励](../rules/brotato/arena_events.gd#L510) · [隐石蛊冲刺](../content/mod/utility_gu.json#L18) · [README 战场说明](../README.md#已迁入的纯-mod-内容) · [阅文英文版第 116 章](https://www.webnovel.com/book/reverend-insanity_7996858406002505/killing-the-monkey-king-and-getting-new-gu_24776381950910637) · [中文同章](https://www.hetushu.com/book/7640/5345355.html) |
| 黄龙江 | 渡江竹筏、六足鳄和轩辕神鸡均有情节依据。原著竹筏翻覆后需要脱险，轩辕神鸡是随后山谷中的遭遇。游戏把它们合在一张地图，又把竹筏改成停留打捞奖励的据点。「熔岩鳄王」暂未核到原文章回。 | [黄龙江地图](../content/mod/arenas.json#L137) · [阅文英文版第 200 章](https://www.webnovel.com/book/reverend-insanity_7996858406002505/the-raft-overturns-along-the-yellow-dragon-river_26802979734607448) · [《夜宿树冠》](https://www.luocsa.com/0/284/169162.html) · [阅文英文版第 207 章](https://www.webnovel.com/book/reverend-insanity_7996858406002505/xuan-yuan-divine-pheasant_27026810881499452) |
| 白骨山 | 奶泉是原著里可饮用的地方物产，骨枪蛊出自传承机关。游戏里站奶泉即可领或升骨枪。游戏屏幕写「白家追兵」，原著追击方源和白凝冰的是百家，百战温也为百家家老，曾在二人借无足鸟逃离时以火人蛊追击，游戏改做地面波次首领。 | [奶泉事件](../rules/brotato/arena_events.gd#L63) · [追兵和百战温](../content/mod/arenas.json#L277) · [阅文英文版第 222 章](https://www.webnovel.com/book/7996858406002505/27821746245659760) · [卷二《白骨传承（中）》](https://www.sobqg.com/read/guzhenren/18153193.html) · [阅文英文版第 227 章](https://www.webnovel.com/book/reverend-insanity_7996858406002505/footless-bird-spread-your-wings-and-fly%21_27918811952901875) |
| 商家城演武场 | 原著写的是蛊师之间的擂台交锋，如方源对巨开碑。游戏变成 12 秒在圈内击杀 5 敌得 15 元石。切石与全力以赴蛊有剧情依据，原著关联李然与特定的星辰石，游戏把它放进波次和商铺货品机制。 | [赏金擂台](../rules/brotato/arena_events.gd#L245) · [阅文英文版第 317 章](https://www.webnovel.com/book/reverend-insanity_7996858406002505/fang-yuan-vs-ju-kai-bei-%281%29_29151569857528957) · [阅文英文版第 285 章](https://www.webnovel.com/book/reverend-insanity_7996858406002505/all-out-effort-gu_28895511943637176) |
| 三叉山犬王传承 | 游戏贴近残血犬兽 0.55 秒即可收服，助战 8 秒。原著要在传承关卡里用发下的驭犬蛊，须消耗真元，其他凡蛊受到限制。大电文狗也有原著出处。 | [驯犬事件](../rules/brotato/arena_events.gd#L272) · [阅文英文版第 346 章](https://www.webnovel.com/book/reverend-insanity_7996858406002505/first-entry-into-king-quan-inheritance_29497177554350911) · [阅文英文版第 349 章](https://www.webnovel.com/book/reverend-insanity_7996858406002505/big-lightning-symbol-dog_29497184533672769) |
| 狐仙福地 | 原著用荡魂山震杀地灾中的荒兽泥沼蟹，后来山又受到和稀泥仙蛊侵蚀。游戏改成站山坪触发荡魂钟波，采胆石同时永久增加魂道道痕，并把首领叫作「太古泥沼蟹王」。小怪「魅蓝电光影」在原著叫「魅蓝电影」。原著胆石受荡魂山作用而生，砸开取出胆识蛊用来壮魂。 | [荡魂山坪和胆石](../rules/brotato/arena_events.gd#L82) · [狐仙福地敌人](../content/mod/arenas.json#L519) · [阅文英文版第 410 章](https://www.webnovel.com/book/reverend-insanity_7996858406002505/dang-hun-mountain%E2%80%99s-gutstone_30050078358043291) · [卷三《有失有得》](https://www.hetushu.com/book/7640/5345656.html) · [阅文英文版第 425 章](https://www.webnovel.com/book/reverend-insanity_7996858406002505/immortal-gu-gruel-mud_30259750054707279) |
| 三才截锋阵 | Local-Starter v0.6.0 的模组说明将三才截锋阵及配套剑道蛊列为新增内容，GuWorld 的导入脚本沿用了这套组合。它应标作同人模组新增杀招。该模组说明还把飞叶蛊、魂灯蛊、炎甲蛊等十件装备的玩法来源写作《我的蛊界冒险物语》，因此不能从这些蛊在游戏里的效果反推小说设定。 | [三才截锋阵数据](../content/mod/killer_moves.json#L1323) · [剑道组合导入](../tools/import_local_starter.py#L1070) · [Local-Starter 模组说明](<../../steam/mods-unpacked/Local-Starter/manifest.json#L5>) |
