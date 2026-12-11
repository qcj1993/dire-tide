# 任务：写四个技能的施法特效（skill_fx.gd）

你在为一个 Godot 4.3 的 2D 俯视暗黑奇幻游戏写**技能特效模块**。纯视觉，不含伤害逻辑。

## 严格接口（一字不差）

文件：`scripts/skill_fx.gd`

```gdscript
class_name SkillFx
extends Node2D

# 唯一入口。kind 只能是 "nova" / "shield" / "howl" / "stone"
static func cast(parent: Node, kind: String, origin: Vector2, dir: Vector2, color: Color) -> void
```

`cast` 必须在 `parent` 下创建节点并自行销毁，**不能阻塞、不能 await**。

## 四个技能的形态

每个技能都要有**三段**：前摇蓄力（约 0.2s）→ 爆发瞬间 → 余韵消散（约 0.5s）。

| kind | 技能 | 表现 |
|---|---|---|
| `nova` | 群体冲击波 | 地面一圈亮环快速扩散 + 中心爆闪 + 沿环迸射 12 颗火星，最后地面留一圈迅速变淡的烧痕 |
| `shield` | 护盾 | 施法者身上升起一个半透明球壳（用多层同心圆弧画），球壳边缘有轻微上下浮动的能量丝，衰减时球壳收缩碎裂成 8 片向外飞 |
| `howl` | 嚎叫 | 朝 `dir` 方向喷出一个扇形冲击锥（用扇形多边形逐帧扩张 + 透明度衰减），附带 3 道同向的弧线波纹 |
| `stone` | 不动如山 | 脚下向外裂开 6~8 条放射状裂纹（折线，快速长出来后变淡），伴随扬尘小圆点向上飘 |

## 可调用的既有特效库（已存在，直接用，别自己造粒子）

```gdscript
Fx.burst(parent, pos, color, count, power)   # 迸射粒子
Fx.ring(parent, pos, color, radius, dur)     # 扩散圆环
Fx.spark(parent, pos, dir, color)            # 定向火花
Fx.smoke(parent, pos, color, radius)         # 烟团
Fx.nova(parent, pos, color, radius)          # 范围爆发
```

（`Fx` 是全局类名，直接写 `Fx.burst(...)` 即可，不需要 preload。）

## 硬性约束

- 全部用 `_draw()` / `Line2D` / `Tween` 程序化绘制，**不加载任何图片**。
- 不要用 `GPUParticles2D`，也不要在它上面设置任何属性——上一轮就是因为给 `GPUParticles2D` 设 `lifetime_min` 而运行时报错。
- 用 `delta`，不要 `dt`。类型标注要能通过 Godot 4.3 的 `--check-only`。
- 所有创建的节点必须设置 `top_level = true` 并用世界坐标定位（`origin` 就是世界坐标）。
- 每个节点最终必须被 `queue_free()`；用 `Tween` 或自己计时，**不要泄漏**。
- 颜色统一从传入的 `color` 派生（`color.lightened()` / `darkened()`），不要写死别的色相。
- **只输出一个完整的 `.gd` 文件**，不要代码围栏，不要解释，不要示例。

## 会被自动验收

1. 能否被 Godot 解析
2. 四个 kind 各调一次，跑 2 秒，是否有节点泄漏（父子节点数是否回落）
3. 截图里能否看到确实有东西出现在 `origin` 附近

现在输出完整文件。
