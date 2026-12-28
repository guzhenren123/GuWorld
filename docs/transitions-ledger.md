# 界面转场触发台账

本文档对应 `docs/transitions-plan.md` 的 T1，记录会替换完整画面的入口。
弹窗（教程、主题、显示设置、炼蛊台、暂停）只作为当前画面的叠层，不触发转场。

| 触发入口 | 状态变化 | 绘制入口 | 转场状态键 |
|---|---|---|---|
| `Main._act("bt_open")` → `BrotatoUI.start_setup` | `NONE → SETUP` | `BrotatoUI._draw_setup` | `none → setup` |
| `Main._act("load")` → `BrotatoUI.open_save` | 读档恢复为 `AWAKEN / WAVE / LEVELUP / SHOP / VICTORY / DEFEAT` | `BrotatoUI._draw_awaken / _draw_wave / _draw_levelup / comp_ui / _draw_end` | 当前阶段键 → 恢复阶段键 |
| `BrotatoUI.start_new_run` | `SETUP → AWAKEN` 或 `SETUP → WAVE` | `BrotatoUI._draw_awaken` 或 `_draw_wave` | `setup → awaken / wave` |
| `BrotatoUI.on_action("awk_confirm")` | `AWAKEN → WAVE` | `BrotatoUI._draw_wave` | `awaken → wave` |
| `ArenaSim.wave_cleared` → `BrotatoUI.tick` 波末结算 | `WAVE → LEVELUP / SHOP / VICTORY` | `_draw_wave` 定格、加速清怪、淡入墨色 → `_draw_levelup / comp_ui / _draw_end` | 收尾保持 `wave`，结束后 `wave → levelup / shop / victory` |
| `BrotatoUI.on_action` 领取升级 | `LEVELUP → SHOP` | `comp_ui.draw` | `levelup → shop` |
| `BrotatoUI.on_action` 商店开始下一波 | `SHOP → LEVELUP / WAVE / VICTORY` | `_draw_levelup / _draw_wave / _draw_end` | `shop → levelup / wave / victory` |
| `BrotatoUI.tick` 死亡且春秋蝉不可回溯 | `WAVE → DEFEAT` | `BrotatoUI._draw_end` | `wave → defeat` |
| `BrotatoUI.on_action("retry")` | `VICTORY / DEFEAT → AWAKEN / WAVE` | `_draw_awaken` 或 `_draw_wave` | 终局键 → `awaken / wave` |
| `BrotatoUI.on_action("restart")` | `VICTORY / DEFEAT → SETUP` | `BrotatoUI._draw_setup` | 终局键 → `setup` |
| `BrotatoUI.on_action("back_title")` 或 `Esc`（选人页） | 任意阶段 → `NONE` | `Menus.title` | 当前阶段键 → `none` |
| `Main._act("bt_gallery")`、选人页 `H`、列传 `Esc` | 当前阶段 ↔ 全屏列传 | `Heroes.render` 或当前阶段绘制函数 | 当前阶段键 ↔ `gallery` |

阶段键由 `BrotatoUI.phase_tag()` 产生；列传打开时使用复合键 `<phase>|gallery`。波末收尾只由实际存活到倒计时归零触发。直接读入机缘、宝鉴、通关页时沿用普通揭示，不会重播清怪。

