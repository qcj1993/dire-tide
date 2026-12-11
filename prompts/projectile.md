# 任务：写一个弹道系统（projectile.gd）

你在为一个 Godot 4.3 的 2D 俯视暗黑奇幻 MOBA-lite 游戏写**弹道模块**。
这是独立模块，不要引用游戏里其它脚本（除了下面允许的 fx.gd）。

## 严格接口（必须一字不差，我的集成代码依赖它）

文件：`scripts/projectile.gd`

```gdscript
class_name Projectile
extends Node2D

signal impacted(pos: Vector2, target: Node)   # 命中时发出

# 唯一入口
static func spawn(parent: Node, cfg: Dictionary) -> Projectile
```

`cfg` 支持的键（全部可选，除 from/to）：

| 键 | 类型 | 默认 | 说明 |
|---|---|---|---|
| `from` | Vector2 | 必填 | 起点（世界坐标） |
| `to` | Vector2 | 必填 | 目标点（世界坐标） |
| `target` | Node | null | 若给了，且该节点有 `global_position`，则飞行中持续追踪 |
| `speed` | float | 900.0 | 像素/秒 |
| `color` | Color | Color(1,0.75,0.35) | 弹体主色 |
| `glow` | Color | color 提亮版 | 外发光色 |
| `radius` | float | 5.0 | 弹体半径（命中判定用） |
| `trail` | float | 26.0 | 拖尾长度（像素） |
| `homing` | float | 0.0 | 追踪强度 0~1，0=直线 |
| `arc` | float | 0.0 | 抛物线拱高（像素），0=直线 |
| `life` | float | 3.0 | 最长存活秒数（超时自毁并发 impacted） |
| `kind` | String | "bolt" | `"bolt"`(细光束) / `"glob"`(糖浆球) / `"cleaver"`(斧刃) |

## 行为要求

1. **必须按 `speed` 走飞行时间**——不能一帧到位。从 `from` 飞到 `to` 需要 `距离/speed` 秒。
2. **`arc > 0` 时走抛物线**：平面位移线性插值，额外叠加 `sin(t*PI) * arc` 的垂直抬升（视觉上扬，判定仍在平面位置）。
3. **`homing > 0` 且 target 有效**：每帧把速度方向朝目标方向插值，插值系数 = `homing * delta * 6`。
4. **拖尾**：用 `_draw()` 画一条渐隐的带子（从当前位置往速度反方向 `trail` 像素），末端窄、近端宽。
5. **命中判定由外部负责**：本模块只在 `_process` 里检测"是否已到达/越过目标点"或超时，然后 `emit_signal("impacted", global_position, target)` 并 `queue_free()`。**不要**自己找敌人、不要算伤害。
6. `kind` 影响外观：
   - `bolt`：细长光束（两条平行线+中心亮线），带外发光椭圆
   - `glob`：圆球 + 内部高光点 + 边缘暗环，略有脉动
   - `cleaver`：一段弧形刃（用 `draw_arc` 或自算折线），飞行时自转
7. 全部用 `_draw()` 程序化绘制，**不加载任何图片**。
8. 不要用 `GPUParticles2D`，性能开销大；要火花自己画几个小点。

## 硬性约束（违反会被打回）

- Godot 4.3 语法。用 `delta` 而不是 `dt`。类型标注要能通过 `--check-only`。
- 不要定义 `_ready` 以外的生命周期函数之外的东西时用 `override` 之类的幻觉写法。
- 不要在文件里写 `extends "res://..."`，只能 `extends Node2D`。
- **不允许多余输出**：只输出一个完整的 `.gd` 文件，不要 ```gdscript 代码围栏，不要解释文字，不要示例。
- 数值要能真的跑：`speed` 900 时每帧位移约 15px（60fps），拖尾 26px 才不会断开。

## 会自动验收这些

- 能否被 Godot 解析（语法+类型）
- 实例化后调用 `spawn()`，`_process` 跑 30 帧，能否正常发出 `impacted` 并自毁
- 弹体位置是否随时间递增（不是瞬移）

现在输出完整文件。
