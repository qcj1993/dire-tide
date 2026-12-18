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
| 右上暂停 | 手动暂停：整局冻结（怪、计时、冷却、音频），点任意处继续；暂停页可「查看招式说明」或「返回选人」 |
| 开局选人 | 三张英雄卡任选其一，选中即时预览立绘/光环/数值；「技能说明」可看图鉴后再点「开始守夜」 |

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
- CI 踩坑：① `editor_settings-4.3.tres` 第一行必须是 `[gd_resource type="EditorSettings" format=3]`，
  只写 `[resource]` 会报 `Unrecognized file type: resource`；② `set -o pipefail` 下 `unzip -l ... | grep ... | head`
  会因 head 提前关管道让 unzip 吃 SIGPIPE 整步失败（APK 其实已经签好了），改用 `sed -n '1,30p'` 读完管道

产物：Actions → 对应 run → Artifacts → `DireTide-android-apk`（zip 内为 `DireTide.apk`，实测 33.6MB / 33.3MB zip，release 模板，arm64-v8a，v1+v2 已签名可直接侧载）。
本机无 Android SDK/JDK，安卓包只走云端构建。

## 英雄选择与技能说明

**开局先选守夜人**：无参数正常启动时，整棵树冻结在世界静止画面上，先展示选人界面（HUD 自己 `PROCESS_MODE_ALWAYS`，
Sfx 底噪照播）。三位英雄不是换色——数值与技能参数都真的不同，都保证能通关；`Balance.HERO_ORDER/HEROES` 是唯一数据源：

| 英雄 | 定位 | 数值修正 | 被动 | 立绘/光环 |
|---|---|---|---|---|
| 芙蕾 · 糖霜女巫 | 均衡 · 中距控场（基准，全 1.0） | 无 | 糖霜亲和：新星糖霜 5s → 6.5s | 粉白 |
| 布蕾 · 焦糖骑士 | 重装 · 贴脸爆发 | 血 ×1.25 / 攻 ×1.20 / 移速 ×0.94 / 射程 ×0.86 / 攻击间隔 ×1.08 | 焦糖厚壳：护盾时长 +25%，减伤 45% → 52% | 琥珀金 |
| 慕斯 · 太妃游侠 | 敏捷 · 拉扯消耗 | 血 ×0.88 / 移速 ×1.12 / 攻 ×0.92 / 射程 ×1.12 / 攻击间隔 ×0.82 / 陨石冷却 ×0.85 | 太妃脚步：移速 +12%，陨石 CD -15% | 青蓝 |

- **外观切换**：`unit.gd::apply_hero()` 换立绘贴图（`assets/units/hero_{sugar,caramel,toffee}.png`）、脚下环与头顶标记色、
  轮廓光偏色；`game.gd::_apply_hero()` 同步 `_recalc_stats/atk_dmg/atk_cd/atk_range/hero_speed/_cast_skill/_aoe/_damage_hero` 的乘区。
- **选人界面**（`hud.gd::_layout_menu/_draw_menu/_draw_hero_card`）：三张 288×384 卡（4:3 整体 ×1.12、长屏间距自撑、始终在安全区内），
  每张卡有立绘背光圆台、名字/称号/定位、生存/输出/机动三条进度条、被动说明（自动换行 + 按剩余高度缩字号，不溢出）；
  选中卡有英雄色呼吸外发光 + 「已选」角标；底部显示当前英雄 tagline 与技能速览，下面是「技能说明」与「开始守夜」。
- **技能图鉴**（`_layout_menu/_draw_codex`）：970×520 面板（按 `_ui_scale` 缩放），三张技能卡（原画图标、冷却/半径/伤害、定位标签、说明），
  两条连携加成（糖霜新星→焦糖陨石：脆裂 ×1.75 溅射 62；糖玻璃护盾→糖霜新星：护佑范围 ×1.28、护盾 +1.2s），
  操作速查一行，敌人红圈/走廊/狂暴预警提示一行。入口：选人界面「技能说明」按钮、暂停页「查看招式说明」按钮；「知道了」关闭，
  图鉴开着时吞掉一切其他点击（不会误选英雄/误开战/误触继续）。
- **重开流程**：结算「再来一局」沿用上次英雄直接开打（`Hud._resume_after_restart`，不写死亡记录）；
  暂停页「返回选人」清暂停、清图鉴、复位 `time_scale` 后整场重载回选人界面（`Hud._restart_to_menu`）。
- **存档**：`Records` 新增 `hero` 字段（`hero_pref()/set_hero()`），选人界面默认高亮上次开局的英雄；
  验收探针不落盘（`_demo_run` 时不写 Records）。
- **验收**：`--heroprobe`（5 种比例 + 刘海安全区卡/按钮/图鉴几何互不重叠、点三张卡立绘/血量/速度/攻击/间隔/射程逐项变化、
  糖霜时长 6.5s、图鉴开/关/吞点击、开始后菜单关闭且 elapsed 开始走、暂停内打开图鉴→关闭仍暂停→点别处恢复）全部 PASS。

## 普攻动作与弹道

普攻是全场最高频的动作（每秒 2~3 次），之前只有弹道本身，人站着不动、三种英雄也共用一种金色光弹。
现在拆成「出手动作 / 弹道 / 命中」三段，每个英雄一套形状：

**出手动作**（`unit.gd::swing()` + `attack_fx.gd::shot()`）：

- 收势 0.06s（身后仰、手臂后抽、脚下后缩 ~3px）→ 出手 0.08s（`_swing` 前甩、`_arm` 手臂/武器再超前甩一截、
  `_lunge_px` 贴图整体前冲 9.5px）→ 0.17s 回正。位移只动 `_sprite.position`，不改逻辑坐标，不与碰撞/寻路打架。
- **修正**：`_hero_step` 的站桩自动普攻以前没调 `swing()`，只有按技能键才做动作；现在自动普攻同样有收势-前冲。
- `AttackFx.shot()` 在出手点（身前 24px 的手/武器尖）先收一束 `_charge` 光，0.045~0.07s 后爆开：
  糖霜女巫 = 十字星芒 + 粉白弧光；焦糖骑士 = 宽厚月牙（双层刀光 + 残像 + 地面环）；太妃游侠 = 双线快斩。

**弹道**（`scripts/projectile.gd`，参数在 `config.gd::HEROES[*].proj_*`）：

| 英雄 | kind | 形状 | 速度 / 半径 / 追踪 | 装备叠加 |
|---|---|---|---|---|
| 芙蕾 · 糖霜女巫 | `star` | 旋转四芒星 + 星屑拖尾 | 1040 / 6.4 / 2.4 | 重刃：半径 +2.2、速度 -120、偏金；跳跳糖：半径 -1.2、速度 +80 |
| 布蕾 · 焦糖骑士 | `cleaver` | 旋转厚月牙 + 烟带（刃口亮/刃背暗/两头收尖） | 820 / 8.8 / 1.3 | 同上 |
| 慕斯 · 太妃游侠 | `dart` | 细长菱形飞针 + 双线速度尾 | 1400 / 4.8 / 2.2 | 同上 |

- 弹道从手部高度（`-0.56h`）出发并带追踪，目标移动时弹头会拐过去，命中点取目标当前位置；
- 敌方投手改为 `glob`（青色糖球 + 抛物线，仍是定点落点可走位躲开），和三种英雄弹道色相区分；
- 命中回响由 `AttackFx.impact()` 按 kind 分开（星芒 / 双层重环 / 细环），重刃/跳跳糖装备再叠各自旧有爆点；
- `--atkprobe` 对三英雄逐项断言：弹道 kind/颜色、飞行位移、动作后收→前甩→前冲、命中次数 +
  假人掉血 = `atk_dmg()`、打完后无残留弹道；`--atkdemo`（配合 `--hero=<id>` 与 `--cap`）定时对固定假人普攻，用于截图。
- 截图验收文件名改为百分之一秒精度（`tag_t00.00.png`），方便切出手/飞行/命中帧。

## 特效预算与 Boss 阶段气场

**同屏特效预算**（`scripts/fx.gd`）：高波次刷怪、清场 AoE、连击、Boss 技能同时爆粒子时，一次性节点会堆到两三百个。
现在所有粒子/光斑/光环工厂都过一套预算，超线只压缩或跳过低优先级，技能与 Boss 的 `prio=true` 仍保留：

- 软线 `SOFT_PARTICLES=20` / `SOFT_NODES=72`：超线后普通发射器粒子按 55% 削（最少 4 粒），`step` 等一次性小件直接跳过；
- 硬线 `HARD_PARTICLES=36` / `HARD_NODES=128`：普通发射器新发的直接跳过，`Fx.drop()` 让 `AttackFx` 只留弹道本体；
- 优先级 `HARD_PARTICLES_PRIO=60`（节点上限 `HARD_NODES + PRIO_NODE_SLACK = 156`）：技能/Boss 粒子只缩到 50%（最少 4 粒）不消失；
- 每个节点 `tree_exiting` 归还计数，`Fx.stats()` 输出 live/peak/thinned/skipped 供探针核对；`DmgText` 同屏上限 24 条（额外 4 条宽限）；
- 顺手节流：`gear_fx.gd` 无装备时不再每帧重绘，`vat_draw.gd` 液面重绘限 20fps。
- **真实 bug 修复**：`game.gd::_aoe` 原来边遍历 `creeps` 边在 `_on_kill` 里 `erase`，一次清 14 只只会结算 7 只（漏掉的没糖没死亡特效）；改为遍历 `duplicate()` 副本。

**Boss 阶段气场**（`scripts/boss_aura.gd`，挂在 Boss 脚下的 `z_index=-7` 常驻层，分普通混合雾层 + ADD 光层，不建粒子）：

- 一阶段关闭；二阶段起琥珀色脚下暗雾 + 6 团绕行雾块 + 断成三段旋转外环 + 细内环 + 上升余烬；狂暴换成赤红档（雾更浓、余烬 9 颗更密更高）；
- 入阶 / 砸地 / 冲锋拖尾 / 急停 / 砸地命中时 `surge()` 把雾与环鼓一下随后回落；Boss 被击杀后 `stop()` 0.56s 线性渐隐并 `set_process(false)`；
- **冲锋残影**（`BossFx.charge_ghost()`，由 `charge_trail(..., phase2=true)` 调用）：二阶段起冲锋每拍（0.04s）沿路留一尊 Boss 贴图复制体的 ADD 发光剪影（`top_level`、`z_index=-3`、亮度 ≥2 倍、0.27s 淡出回收）；一阶段只留尘与拖痕，不画残影；狂暴时残影更红更亮、拖痕掺余烬色。

**验收**：`--fxprobe` 6 项（A 低负载不削不跳 → B 软线削到 55% → C 硬线跳过且 `step/ring/nova` 让位 → C2 优先级过载仍保留 → D 1.35s 后计数归零 → E 14 怪 nova→stone 清场 `kills=14`，`peak_emit=48≤60`、`peak_nodes=60≤156`、飘字 ≤28）全 PASS；
`--p2probe` 6 项（一阶段无气场/无残影 → 二阶段真实信号常驻 `phase=1, k>0.5` → 4 拍生成 4 尊 ADD 残影并在 0.45s 内回收 → 狂暴 `phase=2` 且砸地鼓动 `surge 0→1.15` → 击杀后渐隐 `active=false`）全 PASS；
`--p2demo` 定时演示截图总览 `shots/p2_sheet.png`。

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
--menu            无参数启动才会先选人；验收/截图时用它强制显示选人界面（配合 --hero=<id> 预选、--codex 打开图鉴）
--hero=<id>       指定英雄 sugar / caramel / toffee（单独使用时跳过选人直接开局）
--heroprobe       选人界面 + 技能图鉴的几何/交互断言（卡与按钮在安全区且不重叠、三英雄数值/立绘切换、开始/暂停内图鉴流程）
--atkprobe        三英雄普攻断言：出手动作（swing/lunge 后收→前甩）、弹道 kind/颜色/位移、命中伤害、节点回收
--atkdemo         静置假人 + 定时普攻，配 --hero=<id> 与 --cap 截出手/飞行/命中
--fxprobe         同屏特效预算断言：软线削粒/硬线跳过/优先级只缩粒/定时回收归零/14 怪清场峰值与飘字上限
--p2probe         Boss 阶段气场与冲锋残影断言：一阶段无、二阶段常驻、ADD 残影 0.45s 回收、狂暴换色、击杀渐隐
--p2demo          一阶段冲锋 → 二阶段气场+火影冲锋 → 狂暴气场定时演示（配 --cap 截图）
--codex           打开招式说明（配 --menu 截选人上的图鉴；配 --pause 截暂停页上的图鉴）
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
| `scripts/config.gd` | **全部数值**（含 `HERO_ORDER/HEROES` 三英雄修正与被动）。改平衡只动这里，逻辑代码不写魔法数字 |
| `scripts/unit.gd` | 单位基类：软投影 / 三半径 / 程序化动作参数 / 倒地 |
| `scripts/attack_fx.gd` | 普攻演出：收势光 / 星芒 / 月牙 / 双斩与命中回响（`AttackFx`） |
| `scripts/projectile.gd` | 弹道：`star` 四芒星 / `cleaver` 厚月牙 / `dart` 飞针 / `glob` 糖球 / `bolt` 兜底 |
| `shaders/unit.gdshader` | 顶点变形 + 描边 + 轮廓光 + 闪白 + 队伍色调 |
| `shaders/grade.gdshader` | 世界后期：对比度/冷暖分离/软辉光/暗角（对齐安全区）/细颗粒（HUD 之下） |
| `scripts/items.gd` | 装备表、加成结算、程序化图标 |
| `scripts/gear_fx.gd` | 装备的"看得见"层（地面 ADD 混合层 + 身体层） |
| `scripts/hud.gd` | 触屏 HUD：单 `_input()` 分发器、选人/技能图鉴/暂停、糖铺、糖心、结算卡、新手提示 |
| `scripts/sfx.gd` | 14 个程序化合成音 + 12s 无缝底噪（autoload `Sfx`） |
| `scripts/arena.gd` | 糖泉危害：预警圈 + 程序化柱体贴图 |
| `scripts/boss_ai.gd` | 石像 AI：冲锋 / 砸地 / 二阶段 / 狂暴；发拖尾/急停表现信号 |
| `scripts/boss_fx.gd` | Boss 专属技能特效：砸地/冲锋/二阶段残影/阶段变化（`BossFx`） |
| `scripts/boss_aura.gd` | Boss 脚下常驻阶段气场：二阶段琥珀雾+双环+余烬 / 狂暴赤红档 / `surge()` / 击杀渐隐（`BossAura`） |
| `scripts/telegraph.gd` | 预警圈 + 冲锋走廊（范围、进度、方向） |
| `scripts/fx.gd` | 粒子与光环 + **同屏特效预算**（软/硬线削粒跳过、`prio`、`stats()`）。**一次性节点用定时 tween 回收，不依赖 `finished` 信号** |
