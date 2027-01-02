# 杀招终结图集与生图提示词

八张图集共 67 格。使用内置生图模型，开启 `transparent_background`，每张独立生成。保留原始 PNG 的透明通道。每组的编号从左上开始，先向右，再换行。对应的游戏键名见下方每组标题。游戏内保留原有动作、碎片和收势，将生成的图像叠加在命中阶段。

### 逐格索引

可在 [四式特写](killer-focus-v2.png)、[25 个传承杀招](killer-finales-v2.png)、[28 个蛊性联动](killer-links-v2.png) 和 [14 个自编流派](killer-custom-v2.png) 中核对战斗效果。自编流派按流派取图，图录中的蛊名是示例。四式特写来自传承和自编两组。

| 图集 | 上排 | 中排 | 下排 |
| --- | --- | --- | --- |
| 0 | 火海双蛟杀、三才截锋阵 | — | 冰刃风暴、骨刺穿地 |
| 1 | 玉衡交织阵、昨日重临、咫尺天涯 | 锦鲤逐运、众志成城、四野围猎 | 双炉并炼、千思万绪、虎形交裂 |
| 2 | 荡魂百鬼啸、巨灵变、万律界域 | 青岚回风斩、七曜折虹、永夜裂渊 | 青钟九奏、北斗贯星、云卷残霞 |
| 3 | 蝶梦三棱幕、断虹瞬三斩、虚实贯影 | 连环盗钩、水道、雷道 | 月道、土道、木道 |
| 4 | 血道、毒道、金道 | 气道、天道、食道 | 影道、信道、冰火相激 |
| 5 | 风助火势、焚毒、沸海 | 火山崩、凝江、碎冰 | 冰垒、水雷相引、天雷引剑 |
| 6 | 迅雷、雷音震荡、御风破阵 | 摧山、影刃、剑衣护体 | 不动如山、排山倒海、噬魂 |
| 7 | 瘴风、百鬼夜行、余音绕梁 | 源远流长、固本培元、三劫齐临 | 万刃归宗、生生不息、幽火蚀骨 |

图集尺寸均为 1254 × 1254。第 0 张按 627 像素分成两行两列。第 1 至 6 张按 418 像素分成三行三列。第 7 张每列仍为 418 像素，三排纵向区间为 `[0, 418)`、`[418, 790)`、`[790, 1184)`，以保留底排完整的剑柄和火尖。重新生成后如有偏移，可在 `app/ui/killer_finale_sheets.gd` 中调整切分位置。

## 0 · flame / sword / ice / bone

[原始图集](../art/mod/vfx/killer_finale_0.png)

```text
Square RGBA game VFX sprite sheet. Exact 2 x 2 evenly spaced grid of FOUR different spectacular original xianxia ultimate magic attacks, each floating isolated in its own quarter with completely TRANSPARENT background. Centers at 25%,75%. Generous clear gutters, no cropping or overlap. Premium painterly 2.5D fantasy game art, intricate luminous details, sweeping curves, high contrast saturated colors, sparks.
TOP LEFT: two Chinese fire dragons with fierce flaming heads and flowing orange gold whiskers twist around a red-orange inferno whirlpool.
TOP RIGHT: nine pale jade turquoise glowing Chinese jian swords with gold hilts forming a fan, blades all converging tips DOWN to one white-hot point, diagonal crossing sword beams.
BOTTOM LEFT: an eruption of glacial blue crystal blades shattering, angular cyan shards flung out from low white icy blast.
BOTTOM RIGHT: imposing crescent of seven segmented ivory bone spears thrusting upwards, curved flanking rib spikes, towering barbed central spear, tiny ochre fissures. No gore.
No people, no scene, no checkerboard, no lettering, no panels or grid lines, no frames, only four detailed effect cutouts.
```

## 1 · formation / time / space / luck / human / enslavement / refinement / wisdom / transformation

[原始图集](../art/mod/vfx/killer_finale_1.png)

```text
One SQUARE transparent PNG sprite sheet for a premium 2.5D Chinese xianxia battle game. Exactly 9 DIFFERENT isolated ultimate magic VFX sprites in a precise invisible THREE by THREE regular grid. Nine cells fully separated by very wide empty transparent gaps. Equal size. Center each cutout exactly on grid points at 16.67%, 50%, 83.33% horizontally and vertically. Keep each spell compact, occupying only 72% of its own cell, with generous alpha padding on all four sides. No clipping. Art direction: gorgeous detailed hand-painted luminous jewel colors, dramatic motion, intricate sharp ink-brush edges, graceful trails, realistic dimensional highlights, tiny sparks, readable silhouette, slight top-down view. Original fantasy Chinese cultivation spells at peak impact. No people, no scenery, no floor or bases. Never draw frames, grids, panels, badges, text or checkerboard. Transparent negative space.
TOP LEFT: Four golden jade rune stakes at corners of a foreshortened square floating over luminous interwoven thin geometric silk threads like closing jade lattice.
TOP MIDDLE: Ornate bronze broken sundial with three translucent golden spectral hands swept backwards and floating time shards, no numerals.
TOP RIGHT: Two hovering vertical oval portals facing one another, turquoise left, violet right, a brilliant slash warping between.
MIDDLE LEFT: Scarlet and golden koi leaps upwards with elaborate flowing fins, arched trail of luminous gold scales splashing in blue water.
CENTER: Three heavy embossed red and gold Chinese guardian shields, middle shield protrudes in a wedge with three red pennants streaming left.
MIDDLE RIGHT: Four silver blue spectral wolves pounce inward from four directions forming a curved hunting pack, streaks of blue fur.
BOTTOM LEFT: Paired ornate black bronze Chinese alchemy furnaces, crossing jets of orange crucible flame above.
BOTTOM MIDDLE: Four lilac glowing thought crystals converging in a tangled web of fine luminous violet silk around a bright star.
BOTTOM RIGHT: Roaring spectral orange-gold tiger bust lunging right, crossing claw slashes and fierce amber eyes.
Very important: keep all 9 effects whole, centered and distinctly separated, floating on true transparent alpha.
```

## 2 · soul / strength / rule / wind / light / dark / sound / star / cloud

[原始图集](../art/mod/vfx/killer_finale_2.png)

```text
One SQUARE transparent PNG sprite sheet for a premium 2.5D Chinese xianxia battle game. Exactly 9 DIFFERENT isolated ultimate magic VFX sprites in a precise invisible THREE by THREE regular grid. Nine cells fully separated by very wide empty transparent gaps. Equal size. Center each cutout exactly on grid points at 16.67%, 50%, 83.33% horizontally and vertically. Keep each spell compact, occupying only 72% of its own cell, with generous alpha padding on all four sides. No clipping. Art direction: gorgeous detailed hand-painted luminous jewel colors, dramatic motion, intricate sharp ink-brush edges, graceful trails, realistic dimensional highlights, tiny sparks, readable silhouette, slight top-down view. Original fantasy Chinese cultivation spells at peak impact. No people, no scenery, no floor or bases. Never draw frames, grids, panels, badges, text or checkerboard. Transparent negative space.
TOP LEFT: A rising school of wailing pale violet ghost spirits drawn into a black-purple soul vortex, trailing flowing gauze.
TOP MIDDLE: Colossal golden stone gauntlet fist punching down, chunks of shattered brown rock and gold dust flung sideways.
TOP RIGHT: Brilliant red imperial square seal, engraved abstract gold labyrinth, inside interlocking geometric gold hexagonal ward and vertical rays without any writing.
MIDDLE LEFT: Four sharp curved pale emerald wind scythes spinning inward like a pinwheel, curling translucent mint gusts.
CENTER: Three ornate angular crystal prisms in triangular arrangement refract a powerful golden beam into seven distinct rainbow rays.
MIDDLE RIGHT: Four intersecting deep black obsidian cuts in a vicious eight pointed void tear with purple plasma edges and fragments of shadow.
BOTTOM LEFT: Ornate ancient green bronze hanging Chinese bell vibrating rightwards, three bands of gold turquoise sonic ripples to the right.
BOTTOM MIDDLE: Seven white brilliant stars in the Big Dipper ladle constellation, joined by slender azure beams and celestial indigo stardust.
BOTTOM RIGHT: Two opposed S-shaped bands of stylized curling Chinese auspicious clouds in rose sunset pink and pale cyan interweaving horizontally with gold edges.
Very important: keep all 9 effects whole, centered and distinctly separated, floating on true transparent alpha.
```

## 3 · dream / blade / phantom / theft / water / lightning / moon / earth / wood

[原始图集](../art/mod/vfx/killer_finale_3.png)

```text
One SQUARE transparent PNG sprite sheet for a premium 2.5D Chinese xianxia battle game. Exactly 9 DIFFERENT isolated ultimate magic VFX sprites in a precise invisible THREE by THREE regular grid. Nine cells fully separated by very wide empty transparent gaps. Equal size. Center each cutout exactly on grid points at 16.67%, 50%, 83.33% horizontally and vertically. Keep each spell compact, occupying only 72% of its own cell, with generous alpha padding on all four sides. No clipping. Art direction: gorgeous detailed hand-painted luminous jewel colors, dramatic motion, intricate sharp ink-brush edges, graceful trails, realistic dimensional highlights, tiny sparks, readable silhouette, slight top-down view. Original fantasy Chinese cultivation spells at peak impact. No people, no scenery, no floor or bases. Never draw frames, grids, panels, badges, text or checkerboard. Transparent negative space.
TOP LEFT: Three ornate lavender-blue spirit butterflies with luminous pink wings perched at three corners of a fragile triangular violet dream veil collapsing inwards.
TOP MIDDLE: Three sharp sweeping diagonal white-silver crescent saber slashes like layered steel feathers cutting from lower left to upper right, thin blue edges and flying sparks.
TOP RIGHT: Four ethereal violet spearheads with flowing translucent ghost trails facing each other from four compass points, colliding in a lilac impact flash.
MIDDLE LEFT: Three different curved ornate bronze grappling hooks unfurl on clearly linked golden chains from a common dark handle on the left, fan out to the right.
CENTER: A breaking royal blue curling tidal wave bursting into five turquoise whirlpools of white-tipped seafoam.
MIDDLE RIGHT: Three forked violet-white lightning strikes descending into one electric blue thunderclap with radial sparks.
BOTTOM LEFT: Three layered luminous crescent-moon blades sweeping right like a pale opal and silver arc, thin sapphire comet tails.
BOTTOM MIDDLE: Five massive ochre sandstone slabs erupt upward in a staggered row from a bright amber fault line, floating dark rubble.
BOTTOM RIGHT: A spiraling green vine sprouts razor-edged jade leaves, fine golden veins, a fan of flying emerald leaves.
Very important: keep all 9 effects whole, centered and distinctly separated, floating on true transparent alpha.
```

## 4 · blood / poison / metal / qi / heaven / food / shadow / information / 炎霜

[原始图集](../art/mod/vfx/killer_finale_4.png)

```text
One SQUARE transparent PNG sprite sheet for a premium 2.5D Chinese xianxia battle game. Exactly 9 DIFFERENT isolated ultimate magic VFX sprites in a precise invisible THREE by THREE regular grid. Nine cells fully separated by very wide empty transparent gaps. Equal size. Center each cutout exactly on grid points at 16.67%, 50%, 83.33% horizontally and vertically. Keep each spell compact, occupying only 72% of its own cell, with generous alpha padding on all four sides. No clipping. Art direction: gorgeous detailed hand-painted luminous jewel colors, dramatic motion, intricate sharp ink-brush edges, graceful trails, realistic dimensional highlights, tiny sparks, readable silhouette, slight top-down view. Original fantasy Chinese cultivation spells at peak impact. No people, no scenery, no floor or bases. Never draw frames, grids, panels, badges, text or checkerboard. Transparent negative space.
TOP LEFT: A black lunar eclipse surrounded by a deep crimson corona shedding sparkling ruby teardrops in a curved orbit. No gore.
TOP MIDDLE: Cluster of translucent acid green venom bubbles bursting in luminous toxic splash, pointed spray and mist.
TOP RIGHT: Large black and gold Chinese padlock with eight razor-sharp golden blades spinning around it as a trap.
MIDDLE LEFT: Three weightless ribbons of white and mint qi wind into a tightly woven gleaming knot with wispy tails.
CENTER: A single brilliant golden pillar of light descending upon a blooming ivory white lotus from above, luminous shafts.
MIDDLE RIGHT: Burnished amber Chinese double gourd pouring a sinuous splash of magical golden wine, foaming droplets.
BOTTOM LEFT: Five onyx spikes driven through a flattened pool of purple shadow, jagged dark violet ripples.
BOTTOM MIDDLE: Five folded pale gold paper charms emitting shattered blue signal beams that splinter like glass, no writing.
BOTTOM RIGHT: A jet of bright orange fire from the left colliding head-on with a jet of crystalline blue ice from the right, white explosive contact.
Very important: keep all 9 effects whole, centered and distinctly separated, floating on true transparent alpha.
```

## 5 · 炎风 / 炎蚀 / 炎潮 / 炎力 / 霜潮 / 霜锋 / 霜壁 / 雷潮 / 雷锋

[原始图集](../art/mod/vfx/killer_finale_5.png)

```text
One SQUARE transparent PNG sprite sheet for a premium 2.5D Chinese xianxia battle game. Exactly 9 DIFFERENT isolated ultimate magic VFX sprites in a precise invisible THREE by THREE regular grid. Nine cells fully separated by very wide empty transparent gaps. Equal size. Center each cutout exactly on grid points at 16.67%, 50%, 83.33% horizontally and vertically. Keep each spell compact, occupying only 72% of its own cell, with generous alpha padding on all four sides. No clipping. Art direction: gorgeous detailed hand-painted luminous jewel colors, dramatic motion, intricate sharp ink-brush edges, graceful trails, realistic dimensional highlights, tiny sparks, readable silhouette, slight top-down view. Original fantasy Chinese cultivation spells at peak impact. No people, no scenery, no floor or bases. Never draw frames, grids, panels, badges, text or checkerboard. Transparent negative space.
TOP LEFT: An hourglass shaped red fire tornado tightly bound with mint silk bands of wind.
TOP MIDDLE: Three translucent green pearls balanced on a Chinese crown of blazing orange fire.
TOP RIGHT: Sapphire blue whirlpool with curled white steam tendrils rising out, golden boiling bubbles floating.
MIDDLE LEFT: A compact burst of sharp black obsidian rocks with fiery cracks splintering from a lava jet.
CENTER: A curling icy blue frozen wave with a comb of pointed icicle teeth.
MIDDLE RIGHT: A jade and silver sword cleaving diagonally through a split blue glacier, shards.
BOTTOM LEFT: Five hexagonal ice pillars like a bright blue crystal fortress rising as a wall.
BOTTOM MIDDLE: Two forked violet lightning bolts descending on turquoise concentric water ripples.
BOTTOM RIGHT: A tall silver jian blade pointing down, with ornate golden hilt and branching purple bolts on both sides.
Very important: keep all 9 effects whole, centered and distinctly separated, floating on true transparent alpha.
```

## 6 · 雷风 / 雷音 / 锋风 / 锋力 / 锋影 / 锋壁 / 力壁 / 力潮 / 蚀影

[原始图集](../art/mod/vfx/killer_finale_6.png)

```text
One SQUARE transparent PNG sprite sheet for a premium 2.5D Chinese xianxia battle game. Exactly 9 DIFFERENT isolated ultimate magic VFX sprites in a precise invisible THREE by THREE regular grid. Nine cells fully separated by very wide empty transparent gaps. Equal size. Center each cutout exactly on grid points at 16.67%, 50%, 83.33% horizontally and vertically. Keep each spell compact, occupying only 72% of its own cell, with generous alpha padding on all four sides. No clipping. Art direction: gorgeous detailed hand-painted luminous jewel colors, dramatic motion, intricate sharp ink-brush edges, graceful trails, realistic dimensional highlights, tiny sparks, readable silhouette, slight top-down view. Original fantasy Chinese cultivation spells at peak impact. No people, no scenery, no floor or bases. Never draw frames, grids, panels, badges, text or checkerboard. Transparent negative space.
TOP LEFT: Three jagged violet lightning bolts streak left to right within one sharp horizontal emerald gust of wind, swept speed lines.
TOP MIDDLE: Three suspended green bronze Chinese chime bells in descending sizes ringing out, connected by arcing electric sparks from a violet core.
TOP RIGHT: Pair of ornate jade swords thrust up in a V formation, cutting through intertwined bright white and green swirling wind crescents.
MIDDLE LEFT: A single massive bronze cleaver splitting a stone mountain in two, glowing golden fissure across dark rock, tumbling debris.
CENTER: Three vicious curved violet shadow slashes with obsidian edges, flowing dark smoke curling behind, pale lavender cutting edge.
MIDDLE RIGHT: Six upright long silver swords forming a cylindrical defensive palisade inside a translucent dome of light teal energy.
BOTTOM LEFT: A massive majestic three-peaked golden mountain raised as a solid stone wall, swirling amber dust at the foot.
BOTTOM MIDDLE: A gigantic forward punching fist entirely sculpted from a crashing deep blue ocean wave, fingers marked by white seafoam.
BOTTOM RIGHT: Caustic bright green venom tendrils eating away a cracked violet spectral opera mask, floating shards of purple porcelain.
Very important: keep all 9 effects whole, centered and distinctly separated, floating on true transparent alpha.
```

## 7 · 蚀风 / 音影 / 音元 / 潮元 / 壁元 / 炎霜雷 / 锋风音 / 潮壁元 / 蚀影炎

[原始图集](../art/mod/vfx/killer_finale_7.png)

```text
One SQUARE transparent PNG sprite sheet for a premium 2.5D Chinese xianxia battle game. Exactly 9 DIFFERENT isolated ultimate magic VFX sprites in a precise invisible THREE by THREE regular grid. Nine cells fully separated by very wide empty transparent gaps. Equal size. Center each cutout exactly on grid points at 16.67%, 50%, 83.33% horizontally and vertically. Keep each spell compact, occupying only 72% of its own cell, with generous alpha padding on all four sides. No clipping. Art direction: gorgeous detailed hand-painted luminous jewel colors, dramatic motion, intricate sharp ink-brush edges, graceful trails, realistic dimensional highlights, tiny sparks, readable silhouette, slight top-down view. Original fantasy Chinese cultivation spells at peak impact. No people, no scenery, no floor or bases. Never draw frames, grids, panels, badges, text or checkerboard. Transparent negative space.
TOP LEFT: Poisonous chartreuse and emerald wind gust coils into a horizontal spiral of razor mist with floating venom droplets.
TOP MIDDLE: Procession of four sinister violet ghost spirits wisps streaming rightward on a rippling indigo sound wave, spectral faces inside dark hoods.
TOP RIGHT: One ornate slender bronze hanging chime with red tassel, three interwoven luminous golden resonance loops refracting through it.
MIDDLE LEFT: A continuous turquoise river with white foam weaving a perfect horizontal infinity knot with a bright pearl at the crossing.
CENTER: Five thick deep green carved jade armor plates like closed lotus petals protecting a warm glowing gold core.
MIDDLE RIGHT: A stream of red fire on left, blue glacier shards on right and purple forked lightning above, all colliding in one brilliant triple energy explosion.
BOTTOM LEFT: Nine silver and jade jian swords arranged like a radial wheel, all tips pointing INTO a star at the center with bright golden sound ripples.
BOTTOM MIDDLE: A radiant water lotus with six wide translucent aquamarine petals sculpted from flowing waves, fine bright gold stamens, splashing spray.
BOTTOM RIGHT: Curved ivory ribs forming a cage around a twisting double ghost flame, vivid purple at the base and poisonous bright green at the top.
Very important: keep all 9 effects whole, centered and distinctly separated, floating on true transparent alpha.
```
