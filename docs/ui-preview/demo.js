// 离线设计样稿。示例取自 content/mod、rules/brotato 和种子 42 的实机画面。
// 不连接游戏，不读写存档。工具栏可直接跳转到各阶段。
const $ = selector => document.querySelector(selector);
const pages = {title:'主菜单', setup:'出征', awake:'开窍', wave:'战斗', upgrade:'升级', insight:'参悟', shop:'商店', end:'结算'};
const heroes = [
  {id:'fang_yuan', name:'古月方源', forms:['青茅少年','前世魔修'], weapons:['moon','boar','ice','blood','thunder'],
    brief:'战死可重打本波，每局最多两次。', skill:'春秋蝉', hp:14,
    bio:'受到致命伤时，回到本波开头。回退本波所得，消耗真元上限的 20%，气运 −10。每波最多一次，每局最多两次。'},
  {id:'bai_ning_bing', name:'白凝冰', forms:['白家少年','阴蛊转身'], weapons:['ice','water','moon'],
    brief:'冰环减速敌人。满压 4 秒会爆窍。', skill:'北冥冰魄体', hp:15,
    bio:'真元至少六成时，每 4 秒放出一次冰环。开局冰道心印 +60，压力达到 50 时引发冰潮。'},
  {id:'hei_lou_lan', name:'黑楼兰', forms:['暗渡解封','暴熊伪装'], weapons:['boar','giant','earth'],
    brief:'受伤减少 15%。满压 4 秒会爆窍。', skill:'大力真武体', hp:21,
    bio:'开局生命上限 +6、力道心印 +60。每积攒十层真武劲，释放一次冲击波。压力达到 50 时进入霸体。'}
];
// 名称、图标、用途、主修、基础价值
const weapons = {
  moon:['月光蛊','moon_blade','远程穿透','月道',15],
  boar:['白豕蛊','white_boar_gu','近战重击','力道',16],
  ice:['冰刃蛊','ice_blade','近身减速','冰道',15],
  blood:['血月蛊','blood_moon','持续流血','血道',15],
  thunder:['雷盾蛊','thunder_shield','减伤反击','雷道',21],
  water:['螺旋水箭蛊','spiral_water_arrow','贯穿减速','水道',15],
  giant:['巨灵身蛊','giant_spirit_body_gu','近身挥击','力道',16],
  earth:['土刃蛊','earth_blade_gu','扇形横扫','土道',18],
  dragon:['三爪水龙蛊','three_claw_water_dragon','击退并减速','水道',15]
};
const maps = [
  ['青茅山狼潮','qingmao','天雷狼啸','雷冠头狼',1],
  ['石林秘洞','stone_forest','地动落石雨','玉眼石猴王',2],
  ['黄龙江畔','huanglong','江潮夺宝竹筏','熔岩鳄王',1],
  ['白骨山脉','white_bone','灰骨喷涌','百战温',1],
  ['商家城演武场','shang_arena','赏金死斗擂台','巨开碑',3],
  ['三叉山传承','sancha','三王传承光柱','大电文狗王',4],
  ['狐仙福地','hu_immortal','荡魂钟鸣','荒兽泥沼蟹',4]
];
const difficulties = [
  ['入门','敌人较弱，开局多 10 元石',75,68,70,90,78,65,86,100,40,3,80],
  ['标准','常规强度',100,100,100,100,100,100,100,100,30,0,100],
  ['困难','精英更多，敌人更耐打',116,120,115,106,112,130,108,80,30,0,110],
  ['炼狱','敌人更密集，压力积累更快',132,142,130,112,124,160,116,60,30,0,120]
];
const paths = '力 剑 炎 冰 雷 毒 魂 水 土 血 阵 天 宙 宇 运 律 人 金 木 风 光 暗 气 音 星 云 梦 骨 刀 影 虚 月 变化 奴 炼 智 食 偷 信'.split(' ').map(p => p+'道');
const physiques = [
  ['北冥冰魄体','冰道','真元六成以上，冰环减速敌人',60],
  ['大力真武体','力道','受伤减少 15%，叠劲释放冲击波',60],
  ['炎煌雷泽体','炎道','炎雷柱灼烧敌人',45],
  ['逍遥智心体','智道','暴击 +6%，商店多一次免费刷新',60],
  ['万金妙华体','水道','命中和击杀可赚元石',40],
  ['太日阳莽体','光道','射程 +45，日环清除敌弹',45],
  ['古月阴荒体','暗道','暴击 +8%，追击残敌回复真元',45],
  ['纯梦求真体','梦道','梦域减速，压力积累加快 20%',60]
];
const danger = '压力达到 100 并持续 4 秒会爆窍。可在商店镇压。';
const ranks = ['','一转','二转','三转','四转'];
const upgrades = [
  ['bow','远程伤害',2,5,'当前主战蛊不受益'], ['drop','吸血',1,2,'命中有机会回血'],
  ['heart','生命上限',3,0,'能承受更多伤害'], ['wind','移动速度',3,13,'更容易躲开敌群']
];
const items = {
  light:['小光蛊','little_light_gu','月刃伤害 +20%',10,2],
  fish:['鱼鳞蛊','fish_scale_gu','护甲 +1，移速 +3%',22,1],
  skin:['玉皮蛊','jade_skin_gu','护甲 +2',28,1],
  wing:['雷翼蛊','lightning_wing_gu','移动速度 +10%',42,1],
  wind:['狂风蛊','fierce_wind_gu','攻击范围 +42',39,1],
  heel:['旋踵蛊','revolving_heel_gu','攻击速度 +13%',43,1]
};
const goods = {...weapons, ...items};
const batches = [['moon','dragon','light','light'],['fish','ice','skin','wing'],['wind','boar','heel','light']];
const systems = [
  ['空窍突破','ui_tab_aperture','积累修为，提升境界'],
  ['魂魄修界','ui_tab_soul','壮大魂魄，解锁攻伐槽'],
  ['道痕流派','ui_tab_dao','查看心印和下一次提升'],
  ['炼蛊合炼','ui_tab_refine','用现有蛊虫与材料合炼'],
  ['杀招图鉴','ui_tab_killermove','查看杀招还缺哪些蛊虫'],
  ['顽石坊','rough_middle','开石有机会获得蛊虫或材料']
];

const symbols = {
  back:'M20 12H4m7-7-7 7 7 7', next:'M4 12h16m-7-7 7 7-7 7', right:'m9 5 7 7-7 7',
  close:'M5 5l14 14M19 5 5 19', check:'m4 12 5 5L20 6',
  book:'M12 6C8 3 5 4 2 4v15c4-1 7-1 10 1 3-2 6-2 10-1V4c-4-1-7 0-10 2v14',
  settings:'M3 6h4m4 0h10M3 12h10m4 0h4M3 18h4m4 0h10M7 4h4v4H7zM13 10h4v4h-4zM7 16h4v4H7z',
  map:'M2 19 9 5l5 9 3-5 5 10H2Zm4-8 3 1 2-2M16 5a1.5 1.5 0 1 0 3 0 1.5 1.5 0 1 0-3 0',
  level:'M3 19h18M6 15v-3m6 3V8m6 7V4', pause:'M8 5v14m8-14v14',
  swap:'m3 8 4-4M3 8l4 4M3 8h18m0 8-4-4m4 4-4 4m4-4H3',
  refresh:'M4 10a8 8 0 0 1 14-3l2 2m0-5v5h-5m5 5a8 8 0 0 1-14 3l-2-2m0 5v-5h5',
  lock:'M5 10h14v11H5zM8 10V7a4 4 0 1 1 8 0v3m-4 5v2',
  open:'M5 10h14v11H5zM8 10V7a4 4 0 1 1 8 0m-4 8v2',
  bow:'M3 5q13-1 16 16L3 5Zm2 14L21 3m-5 0h5v5M2 22l5-1 1-5-5 1z',
  heart:'M12 21 3.7 12a5.3 5.3 0 0 1 8.3-6.5A5.3 5.3 0 0 1 20.3 12ZM3 11h5l2-3 3 7 2-4h6',
  wind:'M2 8h11a3 3 0 1 0-3-3M3 12h16a3 3 0 1 1-3 3M6 16h4a3 3 0 1 1-3 3',
  drop:'M12 2C10 6 5 9 5 14a7 7 0 0 0 14 0c0-5-5-8-7-12ZM8 14a4 4 0 0 0 4 4',
  bag:'M6 8h12l2 13H4ZM9 8V6a3 3 0 0 1 6 0v2m-6 5h6',
  person:'M8 7a4 4 0 1 1 8 0 4 4 0 1 1-8 0ZM4 21a8 8 0 0 1 16 0Z',
  lotus:'M12 3q-8 8 0 16 8-8 0-16Zm-4 8L2 8q0 12 10 11 10 1 10-11l-6 3'
};
const icon = (name, size = 24) => `<svg width="${size}" height="${size}" viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="${size>40?1.25:1.7}" stroke-linecap="round" stroke-linejoin="round"><path d="${symbols[name]}"/></svg>`;
const flock = `<svg class="flock" width="170" height="110" viewBox="0 0 170 110" aria-hidden="true">
  <path id="bird" fill="currentColor" d="M0 8Q7 8 14 11Q16 4 28 0Q18 6 16 13L15 16L12 14Q7 10 0 8Z"/>
  <use href="#bird" transform="translate(51 16) rotate(12) scale(.75)"/>
  <use href="#bird" transform="translate(83 44) rotate(-5) scale(.93)"/>
  <use href="#bird" transform="translate(136 36) rotate(18) scale(.5)"/>
  <use href="#bird" transform="translate(119 71) rotate(-9) scale(.38)"/></svg>`;
const ornament = '<div class="ornament" aria-hidden="true"><i></i></div>';
const btn = (action, text, cls='link', attrs='') => `<button type="button" class="${cls}" data-do="${action}" ${attrs}>${text}</button>`;
const primary = (action,text) => btn(action,text+icon('next',28),'primary');
const link = (action,text,symbol) => btn(action,icon(symbol)+text);
const pressed = on => `aria-pressed="${Boolean(on)}"`;
const uiImg = (id,cls='gu',size=64) => `<img class="${cls}" width="${size}" height="${size}" src="art/mod/ui/${id}.png" alt="">`;
const gu = (id,size=64) => `<img class="gu" width="${size}" height="${size}" alt="" src="art/mod/icons/${weapons[id]?'w_weapon':'i_item'}_ri_${goods[id][1]}.png">`;
const money = amount => `<span class="money">${uiImg('primeval_stone','stone',36)}${amount}</span>`;
const info = (pairs,cls='') => `<dl class="info ${cls}">${pairs.map(([a,b])=>`<dt>${a}</dt><dd>${b}</dd>`).join('')}</dl>`;
const pick = (action,name,brief,active,image='') => btn(action,`${image}<span><b>${name}</b><small>${brief}</small></span>${icon(active?'check':'right')}`,'pick',active==null?'':pressed(active));
const option = (action,label,value,hint='',image='') => btn(action,`<small>${label}</small>${image}<strong>${value}</strong><span>${hint}</span>${icon('right',22)}`,'option');
const glyph = id => `<span class="glyph">${icon(id,32)}</span>`;

let page, sheet='', opener, messageTimer, saved, original=false, zoom=false;
const historyStack = [];
const settings = {hero:0, forms:[0,0,0], weapon:'moon', map:0, diff:1, seed:42, tips:true, auto:false};
const hero = () => heroes[settings.hero];
const map = () => maps[settings.map];
const difficulty = () => difficulties[settings.diff];
const portrait = (index,cls='',content='') => `<span class="portrait ${cls} ${settings.forms[index]?'alt':''}" style="background-image:url('art/pixel/heroes/${heroes[index].id}/portraits.png')">${content}</span>`;
const offers = batch => batches[batch % batches.length].map(id=>({id,locked:false,sold:false}));
let run;
function resetRun() {
  const i = settings.hero;
  run = {
    body:i-1, path:i ? physiques[i-1][1] : weapons[settings.weapon][3],
    weapon:settings.weapon, tier:1, items:{}, gold:difficulty()[10],
    auto:settings.auto, low:false, recovered:0, wave:1, cleared:0, pressure:0, overcast:false,
    stats:[hero().hp,0,0,i?0:-5,i===2?2:0,0,i===1?2:0,0,0,0,0,i===2?1:0,0,[0,5,-5][i],i?0:10,0],
    insight:{}, stock:offers(0), batch:0, rolls:0, free:0, win:false
  };
  if (i) run.insight[run.path] = 60;
}
const cap = () => run.body>=0 ? 1000 : [280,440,280,280,900,900,900][settings.map];
const rank = () => map()[4];
const suppressCost = () => [0,12,18,26,36][rank()];
const stormReady = () => run.weapon==='ice' && run.items.wind && run.items.heel;
function clearWave() {
  if (run.cleared===run.wave) return;
  run.cleared = run.wave;
  const boss = [5,10,15].includes(run.wave);
  run.gold += 5 + run.wave*2 + difficulty()[11] + run.stats[15] - (run.wave<20 ? 1 : 0);
  run.insight[run.path] = Math.min(100,(run.insight[run.path]||0)+(boss?14:6));
  if (run.body>=0) run.pressure=Math.min(100,run.pressure+18*(run.body===7?1.2:1)*difficulty()[12]/100);
  run.free = Number(run.body===3) + Number(boss);
  run.rolls = 0;
}

function title() {
  return `<div class="top"><span></span><div class="group">${link('help','玩法','book')}${link('settings','设置','settings')}</div></div>
    <div class="cover"><h1>蛊真人<span class="seal">蛊界</span></h1>${ornament}
    ${saved?primary('resume','继续游戏')+btn('setup','开始新局'):primary('setup','开始新局')+btn('gallery','蛊师列传 '+icon('right',20))}</div>`;
}
function setup() {
  const {hero:i,weapon:w} = settings;
  return `<div class="top">${link('title','返回','back')}<div class="group">${link('help','玩法','book')}${link('settings','设置','settings')}</div></div>
    <div class="hero-art" aria-hidden="true"><div class="sun"></div>${flock}${portrait(i)}</div>
    <div class="portrait-actions">${btn('dress',icon('swap',20)+' 换装','link subtle')}</div>
    <div class="roster" role="group" aria-label="选择蛊师">${heroes.map((h,j)=>btn('hero:'+j,
      portrait(j,'face',j===i?`<i>${icon('check',18)}</i>`:'')+h.name,'',pressed(i===j))).join('')}</div>
    <div class="chosen">
      <div class="apart"><h1>${hero().name}${i?'':'<span class="seal">推荐</span>'}</h1>${btn('gallery','列传'+icon('right',18),'link subtle')}</div>
      <p>${hero().brief}</p>
      <div class="options">
        ${option('weapons','起始蛊',weapons[w][0],weapons[w][2],gu(w,50))}
        ${option('maps','战场',map()[0],'撑过 20 波',glyph('map'))}
        ${option('difficulty','难度',difficulty()[0],'',glyph('level'))}
      </div>${primary('start','出征')}
    </div>`;
}
function awake() {
  const body = physiques[run.body];
  const grade = rank()===1 ? '丁等' : rank()===2 ? '丙等' : '甲等';
  return `<div class="top"><span></span>${link('help','玩法','book')}</div>
    <div class="opening">
      <h1>已开窍</h1>
      <div class="pool">${uiImg('ui_aperture_sea','sea',208)}<span>${cap()}<small>真元</small></span></div>
      <p>${body?body[0]:grade+'资质'} · ${ranks[rank()]}${['初阶','中阶','初阶','初阶','初阶','初阶','高阶'][settings.map]}</p>
      <small>${body?'压力满值持续 4 秒会爆窍':'使用蛊虫消耗真元，战斗中会恢复。'}</small>
      <div class="options">${option('paths','主修',run.path)}${option('bodies','体质',body?body[0]:'普通',body?'已选定':'')}</div>
      ${primary('fight','开始战斗')}
    </div>`;
}
function wave() {
  const meter = (name,cur,max,cls) => `<div class="meter ${cls}"><b>${name}</b><i><em style="width:${100*cur/max}%"></em></i><span>${cur} / ${max}</span></div>`;
  const mp = essence();
  const low = mp < cap()*.2;
  const cost = (rank()+1)*2;
  let hint = '';
  if (settings.tips && run.wave===1) hint=`<kbd>WASD</kbd> 移动 ${run.auto?'':'<kbd>按住左键</kbd> 攻击'} <kbd>空格</kbd> 冲刺`;
  if (settings.tips && run.wave===2) hint='<kbd>右键</kbd> 散手 <kbd>Q</kbd> 防御';
  if (stormReady()) hint='<kbd>右键</kbd> 冰刃风暴';
  if (run.tier>rank() && !run.overcast) hint='';
  return `<div class="vitals">
    ${meter('生命',run.stats[0]-6,run.stats[0],'hp')}${meter('真元',mp,cap(),low?'mp low':'mp')}
    ${meter('体力',100,100,'stamina')}${run.body>=0?meter('压力',Math.round(run.pressure),100,run.pressure>=70?'pressure low':'pressure'):''}
    ${low?btn('recover',run.gold<cost?'真元不足 · 元石不足':`<kbd>T</kbd> 补元 · ${cost} 元石 · 短暂易伤`,'warning',run.gold<cost?'disabled':''):''}
    </div><div class="timer"><b>第 ${run.wave} 波 <span>/ 20</span></b><strong>00:16</strong></div>
    ${run.pressure>=100?'<strong class="burst warning">空窍将崩 · 4 秒</strong>':''}
    <div class="pause row">${money(run.gold)}${btn('pause',icon('pause',28),'','aria-label="暂停"')}</div>
    <div class="combat-foot">
      ${hint?`<div class="hint row">${hint}</div>`:'<span></span>'}
      ${run.tier>rank() || run.overcast?btn('toggleCast',`<kbd>X</kbd> ${run.overcast?'越阶已开 · 耗元 ×2.2':'主战蛊未生效 · 越阶强催'}`,'warning',pressed(run.overcast)):''}
      <div class="row">${btn('mode',`自动攻击：${run.auto?'开':'关'} <kbd>M</kbd>`,'hint',pressed(run.auto))}${btn('controls',icon('book')+' 按键','hint')}</div>
    </div>`;
}
function essence() {
  return Math.min(cap(), Math.round(cap()*(run.low ? .12 : .7)) + run.recovered);
}
function rewardHeading(text) {
  return `<div class="top"><b>第 ${run.wave} 波 · 已过关</b>${link('stats','属性','person')}</div>
    <div class="reward-heading"><h1>${text}</h1>${ornament}</div>`;
}
function upgrade() {
  return rewardHeading('选一项强化')+`<div class="slips upgrades">${upgrades.map(([symbol,title,gain,stat,desc],i)=>{
    const cur = run.stats[stat], unit = stat===13?'%':'';
    return btn('up:'+i,`<kbd>${i+1}</kbd><span class="medallion">${icon(symbol,62)}</span>
      <b>${title}</b><strong>+${gain}${unit}</strong><span class="before">${cur}${unit} → ${cur+gain}${unit}</span><small class="${i===0?'risk':''}">${i===0?weapons[run.weapon][0]+'不受益':desc}</small>`,'slip');
  }).join('')}</div>`;
}
const goals = {'月道':'轮流提升速度、暴击和伤害','冰道':'寒霜减速，降低敌人攻速','力道':'近战命中追加震击','变化道':'减轻不同流派的冲突','炼道':'每波多得炼蛊材料','血道':'攻击引发流血，少量吸血','水道':'水弹溅射、减速敌人','雷道':'攻击有机会触发连锁电弧','土道':'驻足或受击时凝聚护盾'};
function insightOffer(path) {
  const current = run.insight[path]||0;
  const after = Math.min(100,current+(current?12:20));
  const target = Math.min(100,25*(1+Math.floor(current/25)));
  const hint = after>=target?`本次解锁 ${target} 心印效果`:`选后还差 ${target-after} 点解锁下一阶`;
  return {current,after,target,hint};
}
function insight() {
  const choices = [...new Set([run.path,'变化道','炼道','月道',...paths])].filter(p=>(run.insight[p]||0)<100).slice(0,3);
  return rewardHeading('参悟一门流派')+`<div class="slips insights">${choices.map(path=>{
    const {current,after,target,hint} = insightOffer(path);
    return btn('learn:'+path,`${path===run.path?'<span class="seal">主修</span>':''}<span aria-hidden="true" class="script">${path[0]}</span>
      <b>${path}</b><strong>心印 ${current} → ${after}</strong>
      <span class="progress"><i style="width:${100*after/target}%"></i><em style="width:${100*current/target}%"></em></span>
      <small>${target===25 && goals[path]?`${after>=target?'解锁':'满 25'}：${goals[path]}`:hint}</small>`,'slip');
  }).join('')}</div><div class="skip">${btn('skip','跳过本次参悟 '+icon('right',19),'link subtle')}</div>`;
}

// 仅演示首波的单攻伐槽：替换显示净价，合并前提示境界限制。
function offerAt(index) {
  const {id,sold} = run.stock[index];
  const [name,,effect] = goods[id];
  const merge = id===run.weapon && run.tier===1;
  const full = items[id] && (run.items[id]||0)>=items[id][4];
  const refund = weapons[id] && !merge ? Math.round(weapons[run.weapon][4]*run.tier*.6) : 0;
  const cost = Math.max(0,(items[id]?items[id][3]:16)-refund);
  const status = sold?'已购':full?'已达上限':cost>run.gold?`需 ${cost} · 差 ${cost-run.gold}`:'';
  let note = '辅助蛊';
  if (sold) note='';
  else if (merge) note=rank()===1?'二转 · 需越阶':'合为二转';
  else if (refund) note=`换下${weapons[run.weapon][0]}`;
  else if (id==='light') note=run.items.light?'增益不叠加':run.weapon==='moon'?'适合月光蛊':'需要月光蛊';
  return {id,name,effect,merge,refund,cost,status,note};
}
const rerollCost = () => run.free ? 0 : 2 + run.rolls*2 + Math.floor(run.wave/5);
function shop() {
  const cost = rerollCost();
  const allLocked = run.stock.every(it=>it.locked);
  return `<div class="top"><h2>商店</h2>
    ${run.pressure>=70?btn('system:0',`压力 ${Math.round(run.pressure)} · 镇压`+icon('right'),'link risk'):''}
    <div class="group"><span class="row">元石 ${money(run.gold)}</span>
    ${btn('refresh',icon('refresh')+ (allLocked?'全部锁定':`刷新 · ${cost?cost+' 元石':'免费'}`),'outline',allLocked || run.gold<cost?'disabled':'')}</div></div>
    <div class="slips products">${run.stock.map(({locked,sold},i)=>{
      const {id,name,effect,cost,status,note,merge,refund} = offerAt(i);
      const verb = merge?'合并':refund?'替换':'购买';
      return `<article class="slip ${sold?'sold':''}">
        <div class="apart"><small class="${!sold && merge && rank()===1?'risk':'jade'}">${note}</small>
        ${sold?'':btn('lock:'+i,icon(locked?'lock':'open'), 'padlock', `${pressed(locked)} aria-label="${locked?'解锁':'锁定'}${name}" title="${locked?'取消锁定':'锁定，刷新时保留'}"`)}</div>
        ${btn('detail:'+i,`${gu(id,112)}<b>${name}${icon('right',18)}</b><small>${effect}</small>`,'product')}
        ${btn('buy:'+i,status||`${verb} · ${cost} 元石`,'outline',`${status?'disabled':''} aria-label="${status||`${verb}${name}，${cost} 元石`}"`)}</article>`;
    }).join('')}</div>
    <div class="foot"><div class="group">${link('bag','我的蛊虫','bag')}${link('systems','修行','lotus')}${link('stats','属性','person')}</div>
    ${primary('next','进入第 '+(run.wave+1)+' 波')}</div>`;
}
function end() {
  return `<div class="top">${link('title','主菜单','back')}${link('record','战报','book')}</div>
    <div class="final"><p>${hero().name} · ${map()[0]}</p>
    <h1>${run.win?'守住了 20 波':`止步第 ${run.wave} 波`}</h1><p>${run.win?'大功告成':`已守住 ${run.wave-1} 波`}</p>
    <div class="group">${btn('start','同局再战','primary')}${btn('setup','重新选择','outline')}</div></div>`;
}

// 侧页只处理一个问题；Esc 返回上一层，始终可以用鼠标关闭。
const statNames = ['生命上限','生命恢复','吸血','伤害','近战伤害','远程伤害','元素伤害','攻击速度','暴击率','工程','攻击范围','护甲','闪避率','移动速度','气运','收获'];
const settingsPanel = () => `
  <h3>攻击方式</h3><div class="choices">
    ${['按住左键','自动攻击'].map((t,i)=>btn('auto:'+i,t,'choice',pressed(settings.auto===Boolean(i)))).join('')}
  </div>
  <h3>操作提示</h3><div class="choices">
    ${['隐藏','显示'].map((t,i)=>btn('tips:'+i,t,'choice',pressed(settings.tips===Boolean(i)))).join('')}
  </div>
  <h3>开局种子</h3>
  <div class="apart">${btn('seed:-1','−','outline','aria-label="减一"')}<b>${settings.seed}</b>${btn('seed:1','+','outline','aria-label="加一"')}${btn('random','换签','outline')}</div>
  <p><small>原型只演示切换，数值沿用示例局。</small></p>${primary('close','完成')}`;
function gallery() {
  return `${portrait(settings.hero,'hero-mini')}
    <div class="choices trio">${heroes.map((h,i)=>btn('read:'+i,h.name,'choice',pressed(i===settings.hero))).join('')}</div>
    <h3>${hero().skill}</h3><p>${hero().bio}</p>
    ${settings.hero?`<p class="risk-box">${danger}</p>`:''}
    <div class="apart"><b>${hero().forms[settings.forms[settings.hero]]}</b>${btn('dress',icon('swap')+' 换装','outline')}</div>`;
}
function awakeningPanel(type, index) {
  if (type==='paths') return ['选择主修',`<p>每波结束时，主修流派获得 6 点心印。</p>
    <div class="choices paths">${paths.map(p=>btn('path:'+p,p,'choice',pressed(p===run.path))).join('')}</div>`,true];
  if (type==='body') {
    const [name,path,effect] = physiques[index];
    return [name,`<p>${effect}。</p>${info([['真元上限','1000'],['主修改为',path]])}
      <p class="risk-box">${danger}选定后不能在此重选。</p>
      ${btn('accept:'+index,'确认选定','primary')}${btn('back','返回选择','link')}`];
  }
  if (run.body>=0) return ['十绝体',`<h3>${physiques[run.body][0]}</h3><p>${physiques[run.body][2]}。</p>
    <p class="risk-box">${danger}本局已选定。</p>${primary('close','知道了')}`];
  return ['选择体质',`<p>保留普通体质无需承受爆窍风险。</p>
    ${pick('close','普通','保留当前真元上限',true)}
    <h3>十绝体 · 真元上限 1000</h3>
    <div class="choices">${physiques.map(([name,path],i)=>btn('body:'+i,`${name} · ${path}`,'choice')).join('')}</div>
    <div class="apart">${btn('randomBody','随机原生十绝体','link')}${btn('close','保留普通体质','outline')}</div>`,true];
}
function helpPanel(full) {
  const first = [['移动','WASD / 方向键'],['攻击','按住左键'],['切换自动攻击','M'],['冲刺 · 消耗 35 体力','空格 / Shift']];
  const more = [['杀招或散手','右键'],['防御 / 控制','Q / E 或 C'],['元潮 / 补充真元','R / T'],['越阶强催','X'],['指定杀招','1 – 4'],['暂停','Esc']];
  return full ? ['战斗按键', info([...first,...more])+btn('close','关闭','outline')] :
    ['怎么玩',`<h3>活过 20 波敌人</h3><p>边移动边攻击，避开敌人和地面预警。撑到倒计时结束，就能休整。</p>
    ${info(first)}<p>升级时选强化。过关后可以用元石买蛊虫，也可以直接进入下一波。</p>${link('controls','全部战斗按键','book')}`];
}
function merchandise(index) {
  const {id,name,effect,cost,note,refund,merge,status} = offerAt(index);
  const detail = id==='light' ? '只增强月光蛊。第二只不会叠加伤害，可留作合炼材料。' : '';
  if (status==='已购') return [name,`<div class="row">${gu(id,100)}<b>${effect}</b></div><p>这件商品已购入。</p>${link('bag','我的蛊虫','bag')}`];
  let risk = '';
  if (merge && rank()===1) risk = '合并后，你仍是一转，无法正常催动二转蛊。越阶强催消耗 2.2 倍真元，并有反噬风险。';
  else if (refund) risk = `将失去${ranks[run.tier]}${weapons[run.weapon][0]}。回收折抵 ${refund} 元石，已计入实付。`;
  return [name,`<div class="row">${gu(id,100)}<div><b>${effect}</b><p>${note}</p></div></div>
    ${detail?`<p>${detail}</p>`:''}${risk?`<p class="risk-box">${risk}</p>`:''}
    ${info([['实付',cost+' 元石'],['持有',run.gold+' 元石']])}
    ${status?btn('close',status+' · 返回','outline'):btn('pay:'+index,'确认购买','primary')}`];
}
function systemPanel(i) {
  const [name,image,action] = systems[i];
  const hasMoon = run.weapon==='moon' && run.tier===1;
  const summary = [
    [['境界',ranks[rank()]],['真元上限',cap()],['体质',run.body<0?'普通':physiques[run.body][0]]],
    [['当前攻伐槽','1'],['下一槽','十人魂 · 100']],
    Object.entries(run.insight).map(([p,n])=>[p+(run.path===p?' · 主修':''),n+' 心印']),
    [['一转月光蛊',Number(hasMoon)+' / 1'],['小光蛊',(run.items.light||0)+' / 2'],['凡材','需 2 份'],['合炼花费','24 元石']],
    [['冰刃蛊',run.weapon==='ice'?'已持有':'缺少'],['狂风蛊',run.items.wind?'已持有':'缺少'],['旋踵蛊',run.items.heel?'已持有':'缺少']],
    [['杂等顽石','12 元石'],['下等顽石','20 元石'],['中等顽石','33 元石'],['上等顽石','53 元石'],['特等顽石','82 元石']]
  ];
  const subhead = ['','', '心印进度','二转月芒蛊','冰刃风暴','顽石价格'][i];
  return [name,`<div class="row">${uiImg(image)}${action}</div><h3>${subhead}</h3>${info(summary[i])}
    ${i===0 && run.body>=0?`<p class="risk-box">压力 ${Math.round(run.pressure)} / 100 · 满值持续 4 秒会爆窍</p>
      <div class="apart">${btn('suppress',run.pressure>0?`压力 −10 · ${suppressCost()} 元石`:'无需镇压','outline',run.pressure===0 || run.gold<suppressCost()?'disabled':'')}${money(run.gold)}</div>`:''}
    ${i===4 && stormReady()?'<p class="jade">已解锁 · 右键施放</p>':''}
    ${i===5?'<p>顽石也可能开出空石。</p>':''}<p>${link('back','返回','back')}</p>`];
}
function panel(id) {
  const [type,arg] = id.split(':');
  switch(type) {
    case 'settings': return ['设置',settingsPanel()];
    case 'gallery': return ['蛊师列传',gallery()];
    case 'help': case 'controls': return helpPanel(type==='controls');
    case 'weapons': return ['选择起始蛊',hero().weapons.map(id=>{
      const [name,,effect,path] = weapons[id];
      return pick('weapon:'+id,name,effect+' · '+path,settings.weapon===id,gu(id));
    }).join('')];
    case 'maps': return ['选择战场',maps.map(([name,id,event,boss],i)=>pick('map:'+i,name,`${event} · 首领 ${boss}`,settings.map===i,
      `<img class="prop" src="art/mod/props/${id}.png" alt="">`)).join('')];
    case 'difficulty': return ['选择难度',difficulties.map(([name,brief],i)=>pick('diff:'+i,name,brief,settings.diff===i,`<kbd>${i+1}</kbd>`)).join('')+
      `<p>${link('ratios',difficulty()[0]+'难度数值','level')}</p>`];
    case 'ratios': return [difficulty()[0]+'：相对标准',info(['敌人生命','首领生命','敌人伤害','移动速度','出现频率','精英频率','攻击频率','商店高阶权重','开局元石','每波额外元石','压力增长'].map((n,i)=>[n,difficulty()[i+2]+([8,9].includes(i)?'':'%')]))];
    case 'paths': case 'bodies': case 'body': return awakeningPanel(type,Number(arg));
    case 'pause': return ['已暂停',`<p>${map()[0]} · 第 ${run.wave} 波</p>
      ${primary('close','继续战斗')}${pick('controls','按键','查看全部战斗操作')}${pick('stats','属性','查看蛊师数值')}
      ${pick('save','返回主菜单','本次预览中保留进度')}`];
    case 'overwrite': return ['开始新局',`<p>这会覆盖上次的战斗进度。</p>${btn('confirmStart','确认开始','primary')}${btn('close','取消')}`];
    case 'stats': return ['蛊师属性',`<p>${hero().name} · ${ranks[rank()]} · ${run.path}</p>
      ${info(statNames.map((n,i)=>[n,run.stats[i]+([3,7,8,12,13].includes(i)?'%':'')]),'compact')}`,true];
    case 'detail': return merchandise(Number(arg));
    case 'bag': return ['我的蛊虫',`<h3>主战蛊</h3><div class="row">${gu(run.weapon,88)}${ranks[run.tier]}${weapons[run.weapon][0]}</div>
      ${run.tier>rank()?'<p class="risk-box">蛊虫高于当前境界，无法正常催动。</p>':''}
      <h3>辅助蛊</h3>${info(Object.entries(run.items).map(([id,n])=>[goods[id][0],'× '+n]))}
      ${Object.keys(run.items).length?'':'<p>尚未购入</p>'}${link('stats','属性','person')}`];
    case 'systems': return ['修行',systems.map(([name,image,brief],i)=>pick('system:'+i,name,i===0 && run.body>=0?`压力 ${Math.round(run.pressure)} / 100 · 镇压`:brief,null,uiImg(image))).join('')];
    case 'system': return systemPanel(Number(arg));
    case 'overcast': return ['高阶蛊未生效',`<p class="risk-box">你的主战蛊已升为二转，当前无法正常催动。战斗中按 X 越阶强催，消耗 2.2 倍真元，可能遭到反噬。</p>
      ${btn('close','返回商店','primary')}${btn('proceed','仍然出战')}`];
    case 'record': return ['本局战报',info([['蛊师',hero().name],['战场',map()[0]],['难度',difficulty()[0]],['境界',ranks[rank()]],['主修',run.path],['主战蛊',weapons[run.weapon][0]],['剩余元石',run.gold],['种子',settings.seed]])];
  }
}

function togglePanel(id='',back=false) {
  const aside = $('aside');
  if (!sheet && id) opener = document.activeElement;
  if (sheet && id && sheet!==id && !back) historyStack.push(sheet);
  sheet = id;
  $('#veil').hidden = !id;
  $('#screen').inert = Boolean(id) || original;
  if (!id) {
    historyStack.length=0;
    aside.replaceChildren();
    const target = opener?.isConnected ? opener : opener?.dataset.do && $(`#screen [data-do="${opener.dataset.do}"]`);
    (target || $('#screen')).focus({preventScroll:true});
    opener = null;
    return;
  }
  const [title,content,wide] = panel(id);
  aside.className = wide?'wide':'';
  const backButton = historyStack.length?btn('back',icon('back'),'link','aria-label="上一级"'):'';
  aside.innerHTML = `<header><div class="row">${backButton}<h2 id="sheet-title">${title}</h2></div>${btn('close',icon('close',30),'link','aria-label="关闭"')}</header>${content}`;
  aside.focus({preventScroll:true});
  aside.scrollTop = 0;
}
function announce(text) {
  clearTimeout(messageTimer);
  $('#notice').textContent = text;
  messageTimer = setTimeout(()=>$('#notice').textContent='',2200);
}
function draw() {
  const screen = $('#screen');
  const templates = {title, setup, awake, wave, upgrade, insight, shop, end};
  screen.className = page+(['title','end'].includes(page)?' night':'');
  screen.innerHTML = templates[page]();
  $('#alert').setAttribute('aria-pressed',run.low);
  $('#alert').textContent = run.low?'恢复常态':'模拟低真元';
}
function resize() {
  const box = $('main');
  const scale = zoom ? 1 : Math.min(box.clientWidth/1280,box.clientHeight/800);
  $('#bounds').style.width = (1280*scale)+'px';
  $('#bounds').style.height = (800*scale)+'px';
  $('#stage').style.transform = `scale(${scale})`;
}
function displayVersion() {
  $('#compare').textContent = original?'返回新版':'对照原版';
  $('#compare').setAttribute('aria-pressed',original);
  $('#screen').inert = original;
  $('#screen').hidden = original;
  $('#notice').hidden = original;
  $('#original').hidden = !original;
  if (original) {
    $('#original').src = `docs/ui-preview/original/${page}.webp`;
    $('#original').alt = `原版${pages[page]} · 实机截图，固定为示例局`;
  }
  $('#simulation').hidden = original || page!=='wave';
  resize();
}
function show(target) {
  if (sheet) togglePanel();
  $('#notice').textContent = '';
  page = target;
  $('nav [aria-current]')?.removeAttribute('aria-current');
  $(`nav [data-page="${page}"]`).setAttribute('aria-current','page');
  $('#jump').value = page;
  draw();
  displayVersion();
  if (!original) $('#screen').focus({preventScroll:true});
  document.title = `蛊界 · ${pages[page]}界面提案`;
}
// 工具栏访问独立样例；游戏内的按钮则保留整条流程的选择。
function sample(target) {
  if (!Object.keys(pages).includes(target)) target='setup';
  if (target==='awake' && settings.hero) chooseHero(0);
  resetRun();
  if (['upgrade','insight','shop'].includes(target)) clearWave();
  if (target==='insight' || target==='shop') run.stats[5]+=2;
  if (target==='shop') run.insight[run.path]=insightOffer(run.path).after;
  show(target);
}
function chooseHero(index) {
  if (settings.hero!==index) {
    settings.hero=index;
    settings.weapon=hero().weapons[0];
  }
}
function start() {
  saved=null;
  resetRun();
  show(settings.hero?'wave':'awake');
}
function restock() {
  const fresh = offers(++run.batch);
  run.stock = run.stock.map((offer,i)=>offer.locked ? offer : fresh[i]);
}
function pay(index) {
  const {id,cost,merge,status,name} = offerAt(index);
  if (status) return;
  const hadStorm = stormReady();
  run.gold -= cost;
  run.stock[index].sold=true;
  run.stock[index].locked=false;
  if (weapons[id]) {
    run.weapon=id;
    run.tier=merge?2:1;
  } else {
    run.items[id]=(run.items[id]||0)+1;
    if (id==='fish') {run.stats[11]++;run.stats[13]+=3}
    if (id==='skin') run.stats[11]+=2;
    if (id==='wing') run.stats[13]+=10;
    if (id==='wind') run.stats[10]+=42;
    if (id==='heel') run.stats[7]+=13;
  }
  show('shop');
  announce(stormReady() && !hadStorm?'解锁杀招 · 冰刃风暴':merge?`已合为二转${name}`:`已购入${name} · 剩余 ${run.gold} 元石`);
}
function act(action) {
  const [name,arg] = action.split(':');
  const index = Number(arg);
  switch(name) {
    case 'close': return togglePanel();
    case 'back': return togglePanel(historyStack.pop(),true);
    case 'title': case 'setup': return show(name);
    case 'save':
      saved=JSON.parse(JSON.stringify({settings,run}));
      return show('title');
    case 'resume':
      if (!saved) return announce('暂无进度');
      Object.assign(settings,saved.settings);
      run=saved.run;
      saved=null;
      return show('wave');
    case 'hero': case 'read': chooseHero(index); break;
    case 'dress': settings.forms[settings.hero]^=1; break;
    case 'auto': settings.auto=Boolean(index); break;
    case 'tips': settings.tips=Boolean(index); break;
    case 'seed': settings.seed=Math.max(1,settings.seed+index); break;
    case 'random': settings.seed=Math.floor(Math.random()*99999)+1; break;
    case 'weapon': settings.weapon=arg; return show('setup');
    case 'map': settings.map=index; return show('setup');
    case 'diff': settings.diff=index; return show('setup');
    case 'start': return saved?togglePanel('overwrite'):start();
    case 'confirmStart': return start();
    case 'path': run.path=arg; return show('awake');
    case 'randomBody': return togglePanel('body:'+Math.floor(Math.random()*7));
    case 'accept':
      run.body=index;
      run.path=physiques[index][1];
      run.insight[run.path]=physiques[index][3];
      if (index===1) run.stats[0]+=6;
      if (index===3) run.stats[8]+=6;
      if (index===4) run.stats[15]+=10;
      if (index===5) run.stats[10]+=45;
      if (index===6) run.stats[8]+=8;
      return show('awake');
    case 'fight': return show('wave');
    case 'mode': run.auto=!run.auto; break;
    case 'toggleCast':
      run.overcast=!run.overcast;
      announce(run.overcast?'已允许越阶 · 高阶蛊耗元 ×2.2，可能反噬':'已关闭越阶强催');
      break;
    case 'recover': {
      const cost=(rank()+1)*2;
      if (run.gold<cost || essence()>=cap()*.92) return announce('当前无法补充真元');
      run.gold-=cost;
      run.recovered+=Math.round(cap()*[0,.45,.36,.28,.21][rank()]);
      if (essence()>=cap()*.2) {
        const restored=essence();
        run.low=false;
        run.recovered=restored-Math.round(cap()*.7);
      }
      announce(`补充真元 −${cost} 元石 · 1 秒内减速、易伤`);
      break;
    }
    case 'up': {
      const [,,gain,stat] = upgrades[index];
      run.stats[stat]+=gain;
      return show('insight');
    }
    case 'learn': case 'skip':
      if (arg) run.insight[arg]=insightOffer(arg).after;
      return show('shop');
    case 'suppress':
      if (run.pressure===0 || run.gold<suppressCost()) return;
      run.gold-=suppressCost();
      run.pressure=Math.max(0,run.pressure-10);
      break;
    case 'refresh':
      if (run.free) run.free--;
      else {run.gold-=rerollCost();run.rolls++}
      restock();
      break;
    case 'lock':
      run.stock[index].locked=!run.stock[index].locked;
      announce(run.stock[index].locked?'已锁定，刷新时保留':'已解除锁定');
      break;
    case 'buy': {
      const {id} = run.stock[index];
      if (weapons[id] || (id==='light' && (run.items.light || run.weapon!=='moon'))) return togglePanel('detail:'+index);
      return pay(index);
    }
    case 'pay': return pay(index);
    case 'next': case 'proceed':
      if (name==='next' && run.tier>rank() && !run.overcast) return togglePanel('overcast');
      run.wave++;
      run.recovered=0;
      run.low=false;
      restock();
      return show('wave');
    default: return togglePanel(action);
  }
  // 同页修改后保持键盘焦点。
  const active = document.activeElement.dataset.do;
  draw();
  if (sheet) togglePanel(sheet);
  if (active) $(`#stage [data-do="${active}"]`)?.focus({preventScroll:true});
}

function hotkey(event) {
  if (event.altKey || event.ctrlKey || event.metaKey) return;
  const key = event.key.length===1 ? event.key.toLowerCase() : event.key;
  if (original) {
    if (key==='Escape') $('#compare').click();
    return;
  }
  if (sheet && key==='Tab') {
    const controls = [...document.querySelectorAll('aside button:not(:disabled)')];
    const idx = controls.indexOf(document.activeElement);
    if (idx<0 || (event.shiftKey && idx===0) || (!event.shiftKey && idx===controls.length-1)) {
      event.preventDefault();
      controls[event.shiftKey?controls.length-1:0].focus();
    }
    return;
  }
  if (key==='Enter' || key===' ') {
    if (event.repeat) event.preventDefault();
    if (event.target.closest('button,select')) return;
  }
  if (event.target.closest('select')) return;
  let action;
  const number = /^[1-4]$/.test(key) ? Number(key)-1 : -1;
  if (sheet) {
    if (key==='Escape') action='back';
    if (sheet==='difficulty' && number>=0) action='diff:'+number;
  } else {
    if (key==='F1') action=page==='wave'?'controls':'help';
    if (['title','setup'].includes(page)) {
      if (key==='F10') action='settings';
      if (key==='h') action='gallery';
      if (key==='F9') action='resume';
    }
    if (page==='title') {
      if (['Enter',' '].includes(key)) action=saved?'resume':'setup';
      if (key==='1') action='setup';
      if (key==='2') action='resume';
      if (key==='n') action='random';
      if (key==='ArrowRight' || key==='ArrowLeft') action='seed:'+(key==='ArrowRight'?1:-1);
    }
    if (page==='setup') {
      if (['Enter',' '].includes(key)) action='start';
      if (key==='Escape') action='title';
      if (key==='x') action='dress';
      if (number>=0) action='diff:'+number;
    }
    if (page==='awake' && ['Enter',' '].includes(key)) action='fight';
    if (page==='wave') action=({Escape:'pause',m:'mode',t:'recover',x:'toggleCast'})[key]||action;
    if (page==='upgrade' && number>=0) action='up:'+number;
    if (page==='end' && key==='r') action='start';
  }
  if (action) {
    event.preventDefault();
    if (!event.repeat) act(action);
  }
}
$('#stage').addEventListener('click',event=>{
  if (original) return;
  if (event.target===$('#veil')) return togglePanel();
  const control = event.target.closest('[data-do]');
  if (control && !control.disabled) act(control.dataset.do);
});
document.addEventListener('keydown',hotkey);
for (const [id,label] of Object.entries(pages)) {
  const button=document.createElement('button');
  button.dataset.page=id;
  button.textContent=label;
  button.onclick=()=>sample(id);
  $('nav').append(button);
  $('#jump').add(new Option(label,id));
}
$('#jump').onchange=event=>sample(event.target.value);
$('#compare').onclick=()=>{
  if (sheet) togglePanel();
  original=!original;
  displayVersion();
  if (!original) $('#screen').focus({preventScroll:true});
};
$('#zoom').onclick=()=>{
  zoom=!zoom;
  $('#zoom').textContent=zoom?'适应':'1:1';
  $('#zoom').setAttribute('aria-pressed',zoom);
  resize();
};
$('#alert').onclick=()=>{
  if (sheet) togglePanel();
  run.low=!run.low;
  run.recovered=0;
  draw();
};
$('#clear').onclick=()=>{
  clearWave();
  if (run.wave===20) {run.win=true;return show('end')}
  show('upgrade');
};
$('#lose').onclick=()=>show('end');
new ResizeObserver(resize).observe($('main'));
sample(location.hash.slice(1));
