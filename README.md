# 夜宴暗潮 · DireTide

Godot 4.3 重制版。iOS 单机可玩，横屏（`sensor_landscape`），
所有美术资源程序化或本地生成，**不依赖任何外部素材包**。

## 玩法

一局约 2 分钟。核心是一个二选一：

- 把糖**存进糖罐** → 离"夜宴开席"更近（存满 55 颗即胜利）
- 用糖**买装备** → 清怪更快、活得更久，但那 3~5 颗就从胜利条上拿走了

三条糖心用尽，这局就结束。

### 操作

| 操作 | 说明 |
|---|---|
| 左半屏拖动 | 移动。按下即取底环中心（跟手），不是固定摇杆 |
| 右下大键 | 普攻（自动索敌最近的敌人） |
| 右下三个小键 | 糖霜新星 / 糖玻璃护盾 / 焦糖陨石 |
| 右上糖罐 | 打开糖铺（开店期间接管全屏，防误触放大招） |
| 右上喇叭 | 静音（含底噪） |

左半屏不推时只"够得着就打"，**不会替你走位**。

## 本地运行

```bash
godot --path . --resolution 1280x720
```

导出模板需要 4.3 的 iOS 模板；云编译已经配好，见下。

## iOS 构建

`.github/workflows/ios-unsigned.yml`，推 `main` 即触发。

- runner 必须写 `macos-latest`（写 `macos-14` 会被调度器直接 cancel）
- 导出模板目录是 `4.3.stable`（**点**），下载包叫 `4.3-stable`（横杠）
- `app_store_team_id` 不能为空，当前是占位 `ABCDE12345`
- 12 个 `icons/*` 必须全部有效，缺一个连"仅导出工程"都不给过

产物：Actions → 对应 run → Artifacts → `DireTide-unsigned-ipa`（约 28MB，未签名）。
签名/越狱安装（AltStore、Sideloadly 等）由使用者自行处理。

## 验收开关

所有开关都走 `--` 之后，正常游玩不带参数完全无副作用。

```bash
# 截图 + 状态快照（打印 [STATE] JSON）
godot --path . -- --cap=2,8,20 --out=res://shots --tag=run

# 画面/系统
--auto            自动轮放技能（画面不崩的底线检查）
--walk            喂绕圈虚拟摇杆，让主角真的走起来
--gear=all        六件装备全上；--gear=boots,shield 只穿指定
--shop            开局摊开糖铺
--tier=4          把时钟拨到第 4 波
--elite           在主角旁边固定放两只精英兵做对比
--die             1.2s 后打死主角，看倒地
--win / --lose    直接走胜利 / 失败结算
--restart         结算后自动点"再来一局"
--bot             通关机器人：自己打怪、攒糖、回罐、买装备（唯一能验证核心循环的手段）
--sfx             打印 14 个合成音的 peak/rms（合成最容易"成了但全静音"）
```

## 代码地图

| 文件 | 职责 |
|---|---|
| `scripts/game.gd` | 主循环、战斗判定、经济、结算、所有验收开关 |
| `scripts/config.gd` | **全部数值**。改平衡只动这里，逻辑代码不写魔法数字 |
| `scripts/unit.gd` | 单位基类：软投影 / 三半径 / 程序化动作参数 / 倒地 |
| `shaders/unit.gdshader` | 顶点变形 + 描边 + 轮廓光 + 闪白 + 队伍色调 |
| `scripts/items.gd` | 装备表、加成结算、程序化图标 |
| `scripts/gear_fx.gd` | 装备的"看得见"层（地面 ADD 混合层 + 身体层） |
| `scripts/hud.gd` | 触屏 HUD：单 `_input()` 分发器、糖铺、糖心、结算卡、新手提示 |
| `scripts/sfx.gd` | 14 个程序化合成音 + 12s 无缝底噪（autoload `Sfx`） |
| `scripts/arena.gd` | 糖泉危害：预警圈 + 程序化柱体贴图 |
| `scripts/boss_ai.gd` | 石像 AI：冲锋 / 砸地 / 二阶段 / 狂暴 |
| `scripts/fx.gd` | 粒子与光环。**一次性节点用定时 tween 回收，不依赖 `finished` 信号** |
