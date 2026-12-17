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
| 右上喇叭 | 静音（含底噪），偏好会记住，下次打开还是静音 |
| 右上暂停 | 手动暂停：整局冻结（怪、计时、冷却、音频），点任意处继续 |

左半屏不推时只"够得着就打"，**不会替你走位**。

切到后台（接电话、切 App、锁屏）会自动暂停整局：怪、计时和音频一起冻结，
回来时不会发现糖心已经掉光。静音是玩家偏好，会随游戏保存；后台暂停是一次性状态，
两者分开处理，回前台不会把玩家自己关掉的声音又打开。
手动暂停与后台暂停是两条独立开关：暂停着切出去再回来，仍然是暂停状态。

### 技能连携

三招按顺序放有额外收益，单招也完整可用（不会连招照样能通关）：

| 连招 | 触发 | 收益 |
|---|---|---|
| **糖霜新星 → 焦糖陨石** | 新星给命中敌人裹上粉白糖霜（约 5 秒），陨石砸中糖霜目标 | **焦糖脆裂**：伤害 ×1.75，糖壳崩开的爆裂特效。批量引爆一群比逐个砸快得多 |
| **糖玻璃护盾 → 糖霜新星** | 护盾还挂着时放新星 | **糖霜护佑**：新星范围 ×1.28，护盾额外延长 1.2 秒 |

糖霜目标身上有明显的粉白糖壳，一眼能认出哪些"已经上好糖、可以引爆"。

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

## Android 构建

`.github/workflows/android-apk.yml`，推 `main` 或手动 `workflow_dispatch` 触发，ubuntu runner。

- 导出预设 `Android`（`export_presets.cfg` 的 `preset.1`）：非 gradle，只出 `arm64-v8a`，`export_format=APK`
- 每次构建用 `keytool` 现场生成一把临时 JKS（别名 `diretide` / 密码 `diretide123`），
  把路径 `sed` 进预设的 `keystore/release="__KEYSTORE__"` 占位后导出 → **已签名可直接侧载**，
  但换一次构建 key 就变，不能覆盖安装旧版；长期更新/上架需换成自己的固定 keystore
- 编辑器设置写 `~/.config/godot/editor_settings-4.3.tres`（带小版本号），
  且 `export/android/java_sdk_path`、`export/android/android_sdk_path` 都必须显式填
- 模板缓存里只留 `android_debug.apk / android_release.apk / android_source.zip / version.txt`
- 预设图标：`icon_192.png`（桌面）、`icon_adaptive_fg_432.png`（前景，透明底 272 居中）、
  `icon_adaptive_bg_432.png`（深色底 `#0d0e0d`）

产物：Actions → 对应 run → Artifacts → `DireTide-android-apk`（`DireTide.apk`，约 35~45MB，release 模板，已签名）。
本机无 Android SDK/JDK，安卓包只走云端构建。

## 验收开关

所有开关都走 `--` 之后，正常游玩不带参数完全无副作用。

```bash
# 截图 + 状态快照（打印 [STATE] JSON）
godot --path . -- --cap=2,8,20 --out=res://shots --tag=run

# 画面/系统
--auto            自动轮放技能（画面不崩的底线检查）
--walk            喂绕圈虚拟摇杆，让主角真的走起来
--gear=all        六件装备全上；--gear=boots,shield 只穿指定
--shop            开局摊开糖铺（两列×三行卡片，单卡 86u≈44.8pt 高）
--tier=4          把时钟拨到第 4 波
--elite           在主角旁边固定放两只精英兵做对比
--combo           定时放 nova→stone，验证挂霜与焦糖脆裂连携
--shield          1.0s 后自动起盾，专查球壳有没有把主角糊成一颗亮球
--rage            开局把 Boss 压到 30% 血，走真实的二阶段 + 狂暴演出分支
--bossfx          冻结 Boss AI，按固定节拍逐招演示砸地/冲锋命中/急停/二阶段/狂暴（Boss 特效验收）
--tgprobe         狂暴红光场里左右并排「普通 / 狂暴」两档预警圈，专看红底上的对比度
--fakesafe=l,r    桌面强制模拟横屏刘海安全区（左/右逻辑像素），验 HUD 避让与后期暗角对齐
--spit            三只投手排一列，检查远程辨识度与弹道
--die             1.2s 后打死主角，看倒地
--win / --lose    直接走胜利 / 失败结算
--restart         结算后自动点"再来一局"
--bot             通关机器人：自己打怪、攒糖、回罐、买装备（唯一能验证核心循环的手段）
--sfx             打印 14 个合成音的 peak/rms（合成最容易"成了但全静音"）
--lifecyclecheck  自测切后台暂停 + 静音持久化 + 快速重开 BGM（跑完自动还原偏好）
--corner=tl/tr/bl/br  把主角与相机一起按到世界四角，专查"贴边时被 HUD 压住"
--pause           1.6s 后自动按暂停、停 2s 再继续；截图验遮罩，并核对局内时间真的冻住
--pausehold       模拟"手指压着摇杆时切后台"（系统不补 touch-up），回来角色不能自己走
--hitprobe        量右上角暂停/静音/糖铺三键的热区：图标内必中、44pt 环无死区、环外不误触
--shopprobe       量糖铺卡片高度/触控带（≥44pt）、四角与缝隙命中、真实购买与已购重点不重复扣糖
--touchprobe      真机触屏边界：同键双指不重复触发/不抢按下态、旋转清手指状态、设置键双击去抖、双击再来一局不重复重开且第二下不误起杆
--resprobe        结算卡自适应断言：16:9 与原版逐像素一致、4:3 按 1.12 放大、20:9/21:9 两栏 760×380、小窗兜底、刘海安全区居中
```

## 美术素材（原创）

`assets/units/`（英雄 / 南瓜小兵 / 青兜帽投手 / 紫甲精英 / 熔糖石像 Boss）、`assets/map/ground.jpg`、
`assets/icons/skill_*.png` 全部为原创生成 + 抠图，不含任何第三方游戏素材
（Dota 2 等商业游戏的模型/贴图即使非商用也受版权保护，且是 3D 资产，不能直接搬进 2D 工程）。

重画 / 新增素材的管线：

1. 生成时要求"纯品红底 `#FF00FF`、无阴影 / 地面 / 文字 / 水印"；原图放 `assets/gen2/`（未入库）
2. 抠图：均匀底用 `tools/cutout.py`；**带暗角 / 渐变底用 `tools/cutout_poly.py`**
   （四边像素鲁棒拟合二次多项式得到逐像素背景色，再按最大通道差取 alpha、反解前景去洋红渗色），
   `--clean x0,y0,x1,y1;...` 抹掉右下角水印
3. 技能图标统一居中贴进 128×128 透明方图；`hud._draw_symbol()` 有贴图就画贴图，缺图自动退回线稿
4. **新 PNG 入库前必须跑 `godot --headless --path . --import`**，否则运行时报 `No loader found`
5. 贴图引用 / 渲染高度在 `scripts/config.gd` 的 `UNITS[*].tex / height`；
   `scripts/unit.gd` 的 `tint` 只按队伍做小幅校色（原画本身已带足身份色）

## 光照与 Boss 技能特效

**光照对比**（`game.gd::_build_lights/_update_lights/_build_atmosphere` + `shaders/grade.gdshader`）：

- 环境光从接近纯白 `(0.92, 0.96, 0.90)` 压成冷月夜 `(0.55, 0.63, 0.69)`，让局部暖光成为画面主角
- 三只糖罐各带一盏暖色 `PointLight2D`（半径 2.15×、能量 ≈1.4），并做双正弦呼吸；主角带随身的提灯暖光，
  Boss 胸口带熔糖色点光（普通 0.40 → 二阶段 0.58 → 狂暴 0.78，颜色同步转红）
- 单位投影 `light_mask = 0`，不被点光提亮成"浮空亮斑"
- 世界后期放在独立 `CanvasLayer(layer=5)`，位于 HUD(10) 之下：`BackBufferCopy(VIEWPORT)` → `grade.gdshader`
  做对比度/冷暖分离/亮度阈值软辉光/椭圆暗角/细颗粒；只调战场，血条、糖店、结算卡保持原色

**Boss 技能特效**（`scripts/boss_fx.gd`，全部程序化，节点都用定时 tween 回收）：

| 招式 | 演出 | 触发 |
|---|---|---|
| 砸地 `slam()` | 白热核 + 焦痕 + 三重震波（狂暴第四环）+ 放射地裂（带分叉）+ 速度线 + 飞石 + 尘环 + 余火 | `BossAI.strike("slam")` |
| 冲锋拖尾 `charge_trail()` | 地面拖痕 + 反方向扬尘 + 偶发余火（0.04s 节流） | `BossAI.dash_trail` |
| 冲锋命中 `charge_hit()` | 三道前方弧形冲击 + 定向火花 + 短地裂 + 定向飞石 | `BossAI.strike("charge")` |
| 冲锋急停 `charge_stop()` | 焦痕 + 双层小震波 + 速度线 + 尘爆 + 短地裂 | `BossAI.dash_stop`（折返/收步都发） |
| 二阶段 `phase_shift()` | 金色三重环（错时）+ 两侧火柱 + 上升余烬 + 碎光 | `BossAI.phase2` |
| 狂暴 `enrage()` | 红橙三段脉冲（0 / 0.32 / 0.64s），与 1.15s 咆哮等长；HUD 边缘闪红 | `BossAI.enraged` |

**冲锋预警走廊**：`Telegraph` 对 `kind == "charge"` 不再只画脚下圈 + 箭头，而是按真实命中宽度
（`CHARGE_HIT_R`）和冲锋距离（`CHARGE_DIST`）画一条带状走廊：内部随前摇进度加深、两侧虚线边界、
流动箭头和终端线，明确告诉玩家"往哪躲、躲多远"。

**真机可读性收尾**

- **安全区暗角对齐**：`hud.safe_insets_uv()` 把 iOS 安全区换算成视口 UV 内缩，`game.gd::_sync_grade_safe_area()`
  每帧同步到 `grade.gdshader` 的 `safe_insets`；暗角以安全区为框归一化，横屏刘海不会把可用画面一侧额外压黑。
  `--fakesafe=56,0` 可在桌面模拟刘海一侧，连 HUD 布局一起验。
- **狂暴预警提亮**：Boss 狂暴后全场特效/烛火转赤红，原血红预警线会糊进背景。`Telegraph` 新增 `urgent` 档：
  主色提亮成琥珀白、虚线/走廊描边加粗、填充与前沿提亮并带 21Hz 脉冲、外扩一圈宽软光边；
  `_on_boss_telegraph` 在 `boss_ai.is_enraged()` 时启用（第三档以后同屏遮挡重时尤其明显）。

**阶段联动与面板质感**

- **烛火联动**：`candle_flames.gd::flare(amount, col)` 让全场烛火瞬间拔高、光晕放大，并在桌布上砸一圈暖池，
  随后 ~1.2s 衰减；焰色缓变到阶段色（二阶段琥珀、狂暴赤红）。`game.gd::_flare_candles` 在砸地（0.50 / 狂暴 0.75）、
  冲锋命中（0.28 / 0.36）、急停（0.20 / 0.26）、二阶段（0.55）、狂暴（1.0）时触发——玩家不看血条也能感到"场子变了"。
- **Boss 血条刻度**：阈值直接读 `BossAI.PHASE2_AT` / `BossAI.RAGE_AT`（不再写死数字）；金色菱形刻度，
  跨过的那道压暗并按阶段染色；`hud.set_boss_phase2()` / `set_boss_enraged()` 触发 `_phase_flash`：
  整条血条泛光 + 刻线拉成高光柱，0.85/s 淡出。
- **面板金属质感**：`hud.gd::_draw_panel_frame` 统一糖铺与结算卡——顶部受光带、底部压暗、双线描边、四角铜包边。

**结算与长屏适配**

- **结算卡三套版式**（`hud.gd::_layout_result/_draw_result_single/_draw_result_wide`）：
  - 16:9（基准）：与原版 430×404 单列逐像素一致；
  - 4:3 / 16:10（更高更方的屏）：按 `_ui_scale()/720` 整体放大（4:3 为 1.12 倍），字号、行距、按钮同步缩放，不在中间缩成一小块；
  - ≥19.5:9 长屏（`RES_WIDE_AT=1.9`）：两栏卡 760×380，左栏本局用时/击杀/存入夜宴/装备，右栏留存「最快通关 / 战绩」上下排布，
    中间竖线分隔、底部收口线，通栏「再来一局」；战绩串过长时 `_fit_font` 自动缩字不溢出。
- **安全区居中**：结算卡与暂停遮罩的中心都落在 `_pad_l/_pad_t/_pad_r/_pad_b` 划出的安全区中心，
  横屏刘海只占一侧时卡片/文字跟着让开（`--fakesafe=56,0` 验：长屏卡片中心右移 28u）。
- **小窗兜底**：异常小的逻辑视口下按安全区比例回缩（最低 0.62 倍），卡片、按钮始终留在界内。
- **暂停遮罩**：尺寸改用 `_ui_scale()`（与按钮同一把尺），4:3 上不会随 `_h` 过放大；位置同样按安全区居中。
- **验收**：新增 `--resprobe` 对 16:9 / 4:3 / 16:10 / 20:9 / 21:9 / 小窗 + 刘海 7 项几何断言全部 PASS。

## 代码地图

| 文件 | 职责 |
|---|---|
| `scripts/game.gd` | 主循环、战斗判定、经济、结算、光照/后期、所有验收开关 |
| `scripts/config.gd` | **全部数值**。改平衡只动这里，逻辑代码不写魔法数字 |
| `scripts/unit.gd` | 单位基类：软投影 / 三半径 / 程序化动作参数 / 倒地 |
| `shaders/unit.gdshader` | 顶点变形 + 描边 + 轮廓光 + 闪白 + 队伍色调 |
| `shaders/grade.gdshader` | 世界后期：对比度/冷暖分离/软辉光/暗角（对齐安全区）/细颗粒（HUD 之下） |
| `scripts/items.gd` | 装备表、加成结算、程序化图标 |
| `scripts/gear_fx.gd` | 装备的"看得见"层（地面 ADD 混合层 + 身体层） |
| `scripts/hud.gd` | 触屏 HUD：单 `_input()` 分发器、糖铺、糖心、结算卡、新手提示 |
| `scripts/sfx.gd` | 14 个程序化合成音 + 12s 无缝底噪（autoload `Sfx`） |
| `scripts/arena.gd` | 糖泉危害：预警圈 + 程序化柱体贴图 |
| `scripts/boss_ai.gd` | 石像 AI：冲锋 / 砸地 / 二阶段 / 狂暴；发拖尾/急停表现信号 |
| `scripts/boss_fx.gd` | Boss 专属技能特效：砸地/冲锋/阶段变化（`BossFx`） |
| `scripts/telegraph.gd` | 预警圈 + 冲锋走廊（范围、进度、方向） |
| `scripts/fx.gd` | 粒子与光环。**一次性节点用定时 tween 回收，不依赖 `finished` 信号** |
