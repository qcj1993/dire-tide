# 任务：写一个粒子特效库 `scripts/fx.gd`

这是一个 2D 俯视角 MOBA（暗色奇幻）的打击特效库。**全部用代码生成粒子，不用任何贴图文件**——纹理由代码现造。

## 输出要求

输出**一个** `extends Node2D` 的脚本，文件名 `fx.gd`，提供下面这 6 个 `static func`，签名**必须一字不差**：

```gdscript
static func burst(parent: Node, pos: Vector2, color: Color, count: int = 18, power: float = 260.0) -> void
static func ring(parent: Node, pos: Vector2, color: Color, radius: float = 120.0, dur: float = 0.35) -> void
static func spark(parent: Node, pos: Vector2, dir: Vector2, color: Color) -> void
static func smoke(parent: Node, pos: Vector2, color: Color, radius: float = 40.0) -> void
static func pickup(parent: Node, pos: Vector2, color: Color) -> void
static func nova(parent: Node, pos: Vector2, color: Color, radius: float = 160.0) -> void
```

## 每个函数的视觉语义

- **burst**：受击迸射。小球沿**随机方向**炸开，初速 power 的 0.2~1.0 倍，寿命 0.25~0.6 秒，尺寸 2~5 像素，随寿命缩小、透明度衰减到 0。
- **ring**：地面冲击环。一圈**扁平**（y 轴压到 0.45 倍）的环从中心向外扩张到 radius，0.25~0.4 秒内淡出。用 `Line2D` 或者 `_draw` 的圆环都行，但必须是椭圆的（俯视透视）。
- **spark**：攻击弹道命中的小火花。沿 `dir` 方向**锥形**喷射（±25 度），速度快（320~520），寿命短（0.12~0.22 秒），亮色。
- **smoke**：烟雾。大颗粒、低透明度、慢速上飘（y 负方向），尺寸随时间变大，颜色取传入 color 压暗。
- **pickup**：拾取糖果。粒子从四周**向中心收拢**，上浮 + 闪烁。
- **nova**：范围技能。两层：一层快速扩张的亮环 + 一层慢速花瓣状迸射。

## 技术约束

1. 一律用 `GPUParticles2D`；粒子材质用 `ParticleProcessMaterial`。
2. **必须一次性播放**：`one_shot = true`、`emitting = true`，并在 `finished` 信号后 `queue_free()`，不能残留节点。
3. 纹理自己造：写一个 `static func _dot_texture() -> Texture2D`，用 `GradientTexture2D`（`fill = GradientTexture2D.FILL_RADIAL`，`fill_from = Vector2(0.5, 0.5)`，`fill_to = Vector2(1.0, 0.5)`）做一个中心不透明、边缘透明的软圆点，尺寸 64。**缓存**这个纹理（`static var`）不要每次新建。
4. 所有节点加进 `parent` 之前，先把 `position` 设成 `pos`，并把 `top_level` 设为 `true`，保证不受父节点变换影响。
5. `z_index` 统一给粒子层一个较高的值（比如 60），保证盖在地面和单位之上。
6. 适配移动端：粒子数量要克制（burst 默认 18、nova 最多 40），不要用 `amount` 超过 48 的配置。
7. 不要用 `class_name`。
8. 不要用任何贴图路径 `res://`，全部代码生成。
9. 不写 `print`。

## 参考写法（照这个风格，别照抄内容）

```gdscript
var pm := ParticleProcessMaterial.new()
pm.direction = Vector3(0, -1, 0)
pm.spread = 180.0
pm.initial_velocity_min = 80.0
pm.initial_velocity_max = 220.0
pm.gravity = Vector3(0, 0, 0)
pm.scale_min = 0.4
pm.scale_max = 1.0
pm.color = color
var p := GPUParticles2D.new()
p.process_material = pm
p.texture = _dot_texture()
p.amount = count
p.lifetime = 0.5
p.one_shot = true
p.explosiveness = 1.0
p.top_level = true
p.position = pos
p.z_index = 60
parent.add_child(p)
p.emitting = true
p.finished.connect(p.queue_free)
```

---

## 追加：运行时报错（必须先修掉）

上一版代码能通过解析，但运行时报：

```
SCRIPT ERROR: Invalid assignment of property or key 'lifetime_min' with value of type 'float' on a base object of type 'GPUParticles2D'.
SCRIPT ERROR: Invalid assignment of property or key 'lifetime_max' with value of type 'float' on a base object of type 'GPUParticles2D'.
```

原因：`lifetime_min` / `lifetime_max` 不是 `GPUParticles2D` 的属性。粒子寿命区间只能用 `GPUParticles2D.lifetime`（单值），或者用 `ParticleProcessMaterial` 的其它属性。
请不要在 `GPUParticles2D` 上设置 `lifetime_min` / `lifetime_max`，改用统一的 `lifetime`，需要随机性就用 `ParticleProcessMaterial` 里真实存在的属性。

另外检查：每个函数都必须完整执行到最后一行，不能在中途抛错（抛错会导致后面的节点创建全部不执行）。
重新输出完整文件。
