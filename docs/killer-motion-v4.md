# 十二道终结序列与命中特性

[游戏图录](killer-motion-v4.png) · [72 帧慢放](../exports/GuWorld-Killer-Finales-v4.png)

三张透明图集均由内置生图模型生成。每行从左至右五幅，播放时在第三幅和第四幅之间插入原有高清爆发图。每式共六个关键画面，粒子及轨迹由游戏实时绘制。游戏内运行 preview-killer-finales.cmd 后按左键进入第五页。

## 结算规则

以下数值为首版平衡参数。普通攻击需要携带蛊虫编号，杀招根据命中流派结算。视觉开关不参与判定。训练假人和首领换阶段保护期间不触发新增状态。

| 流派 | 效果 |
| --- | --- |
| 炎 | 3 秒内续叠至三层，本击追加 55% 伤害并施加 2 秒灼烧 |
| 剑 | 3 秒内连续命中累计剑痕，杀招消耗先前剑痕，每层增加 18%，最多 36% |
| 冰 | 三层寒气冻结 0.85 秒，首领 0.25 秒，冷却 3 秒。冻结中受到杀招或力、骨、刀攻击碎裂，本击增加 45% |
| 骨 | 杀招定身 1.1 秒，首领 0.3 秒，冷却 3 秒 |
| 雷 | 杀招向 230 范围内另一个目标跳击 25%，共享冷却 0.65 秒 |
| 血 | 血印持续 3 秒，期间击杀回 1 气血 |
| 毒 | 杀招命中未中毒目标时施毒，沿用击杀后 140 范围内最多传染两个敌人的机制 |
| 魂 | 魂印持续 3 秒，期间击杀使后续魂道攻击在 4 秒内增伤 15% |
| 风 | 杀招牵引 120 范围内非首领敌人，冷却 0.6 秒 |
| 水 | 潮湿持续 3 秒，下一次冰或雷命中消耗潮湿并增加 20% 伤害 |
| 宙 | 杀招使目标动作停顿并降速 65%，持续 0.55 秒，首领 0.18 秒，冷却 2.5 秒 |
| 宇 | 杀招命中后 0.32 秒在原处裂爆，半径 54，伤害 30%，同一目标冷却 1 秒 |

## 生图提示词

### [图集 0](../art/mod/vfx/killer_motion_0.png)

```text
Square transparent PNG game sprite animation sheet. EXACT grid of 4 horizontal rows, each containing exactly 5 separate animation frames left to right. 20 isolated VFX cutouts. Invisible grid. Center on 10%,30%,50%,70%,90% width, 12.5%,37.5%,62.5%,87.5% height. Every frame is separate with generous transparent gap all around, no shared ground. Premium highly detailed luminous Chinese xianxia RPG hand painted fantasy attacks. Dynamic changing silhouettes from windup through impact to dispersal. No text, no people, no border, no background, no floor, no labels.
Row 1 five frames: Red gold twin fire dragons. sparks swirling, two little flame serpents rising, two fiery Chinese dragons chasing, huge blazing twin dragons vortex, scattered dying flame curls.
Row 2 five frames: Jade swords with gold hilts. three small swords hovering, five jade swords spreading, nine swords fanned tips down, swords diving onto a point of light, breaking turquoise rays.
Row 3 five frames: Blue ice explosion. frozen cracks, short ice spikes, tall ice crystal burst, glacier exploding outwards, airborne scattered blue shards.
Row 4 five frames: Ivory bone spears. ochre ground cracks, little bone spikes sprout, massive central spear, curved ribs rising around the spear, bone splinters breaking apart.
Strict 5 columns and 4 rows. Fully transparent empty space between every sprite.
```

### [图集 1](../art/mod/vfx/killer_motion_1.png)

```text
Square transparent PNG game sprite animation sheet. EXACT grid of 4 horizontal rows, each containing exactly 5 separate animation frames left to right. 20 isolated VFX cutouts. Invisible grid. Center on 10%,30%,50%,70%,90% width, 12.5%,37.5%,62.5%,87.5% height. Every frame is separate with generous transparent gap all around, no shared ground. Premium highly detailed luminous Chinese xianxia RPG hand painted fantasy attacks. Dynamic changing silhouettes from windup through impact to dispersal. No text, no people, no border, no background, no floor, no labels.
Row 1 five frames: Violet lightning: small spark, forked electric arcs, branching bolt descends, thunderclap explosion, tiny residual electric arcs.
Row 2 five frames: Crimson blood moon spell: red bead, ruby crescent, dark red eclipse, eclipse bursts in red droplets, scattered ruby drops.
Row 3 five frames: Toxic acid green venom: tiny droplet, three green bubbles, huge green bubble cluster, acid bursting outwards, scattered green splashes.
Row 4 five frames: Purple soul spirits: tiny purple wisp, one spectral ghost, three ghosts rising, spirits spiral into a vortex, fading violet wisps.
Strict 5 columns and 4 rows. Fully transparent empty space between every sprite.
```

### [图集 2](../art/mod/vfx/killer_motion_2.png)

```text
Square transparent PNG game sprite animation sheet. EXACT grid of 4 horizontal rows, each containing exactly 5 separate animation frames left to right. 20 isolated VFX cutouts. Invisible grid. Center on 10%,30%,50%,70%,90% width, 12.5%,37.5%,62.5%,87.5% height. Every frame is separate with generous transparent gap all around, no shared ground. Premium highly detailed luminous Chinese xianxia RPG hand painted fantasy attacks. Dynamic changing silhouettes from windup through impact to dispersal. No text, no people, no border, no background, no floor, no labels.
Row 1 five frames: Jade green wind: tiny curved green blade, two emerald scythes, four spinning emerald scythes, emerald cyclone, scattered green leaves.
Row 2 five frames: Deep ocean water: droplets, low wave, high curling sapphire wave, crashing deep blue wave, scattered blue drops.
Row 3 five frames: Golden time: gold particles, small bronze clock, ancient bronze sundial, sundial disintegrates, scattered gold metal gears.
Row 4 five frames: Space portals: purple fissure, violet gate, turquoise and violet gates, portal implosion, shattered purple crystals. True transparent alpha everywhere between silhouettes.
Strict 5 columns and 4 rows. Fully transparent empty space between every sprite.
```
