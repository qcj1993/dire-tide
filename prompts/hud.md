# 任务：写 iOS 触屏 HUD（Godot 4.3，单文件 GDScript）

只输出一个 GDScript 文件，不要任何解释文字，不要 markdown 围栏。
文件保存为 `res://scripts/hud.gd`。

## 硬约束

- `class_name Hud`，`extends CanvasLayer`。
- `layer = 10`。
- **不许引用任何外部贴图/字体文件**。所有图形用 `_draw()` 自己画
  （`draw_circle` / `draw_arc` / `draw_line` / `draw_polyline` / `draw_colored_polygon`），
  文字用 `ThemeDB.fallback_font` 或 `Control` 的默认字体。
- 不许用 `TouchScreenButton`（它依赖贴图）。用 `Control` + `_gui_input()` +
  `InputEventScreenTouch` / `InputEventScreenDrag` 手动处理，**必须支持多点触控**
  （用 `event.index` 区分手指，摇杆和技能键要能同时按）。
- 不许用 `@onready`，不许依赖场景文件里预先放好的节点。全部在 `_ready()` 里 `new()` 出来。
- 所有节点必须在 `_ready()` 里真正 `add_child()`。
- 不许调用不存在的属性。`Control` 没有 `radius`、`CircleShape2D` 不能挂在 Control 上。
  画圆只能用 `_draw()` 里的 `draw_circle()` / `draw_arc()`。

## 对外接口（必须完全一致）

```gdscript
class_name Hud
extends CanvasLayer

signal move_dir(v: Vector2)   # 摇杆方向，已归一化，长度 0~1 表示推杆幅度；松手发 Vector2.ZERO
signal skill_pressed(idx: int) # 0=普攻 1=技能1 2=技能2 3=技能3
```

必须提供：

```gdscript
func set_hp(cur: float, max_hp: float) -> void      # 英雄血条
func set_boss_hp(cur: float, max_hp: float) -> void # 顶部 Boss 血条，cur<=0 或 max<=0 时隐藏
func set_cooldown(idx: int, ratio: float) -> void   # 0..1，1=刚放完，0=就绪；驱动按钮上的扇形冷却遮罩
func feedback_hit() -> void                         # 受击时屏幕边缘泛红，0.3s 内衰减
```

## 布局（1280x720 横屏基准，用 anchor 自适应，不要写死中心点）

1. **左下：虚拟摇杆**
   - 圆心固定在左下 `(200, 560)` 附近（用 anchor 相对定位：距左 200、距下 160）。
   - 底环半径 92，画 2 圈：外圈半透明暗色填充 + 亮边；内圈半径 40 的推杆头。
   - 手指按在屏幕左半边任意位置时，**底环跟到手指位置**（这是手游手感的关键，不要固定死），
     推杆头相对底环位移，最大位移限制 92，超出按 92 截断，方向归一化。
   - 推杆头用渐变亮色（暖白 → 橙），加一个柔和高光点。
   - 松手：底环透明度 0.35，推杆回中（用 `create_tween()` 0.12s 回弹）。

2. **右下：4 个技能键**
   - 主键（idx=0 普攻）最大，半径 54，位置距右 150、距下 150。
   - 另外 3 个半径 40，围着主键排成扇形：
     距主键中心方向依次是 135°、180°、225°（即往左上、正左、左下散开），
     间距 `54 + 40 + 14 = 108`。
   - 每个键：暗底圆 + 亮边圆弧 + 中间一个用 `draw_colored_polygon` 画的简单符号
     （三角/菱形/六边形之类，用 idx 区分），**不要写字**。
   - 冷却：从 12 点方向顺时针画扇形遮罩（`draw_colored_polygon` 画扇形多边形，步进 24 段），
     遮罩颜色 `Color(0, 0, 0, 0.62)`；就绪时不留遮罩。
   - 按下时整体放大到 1.08 并提亮，松手回弹。

3. **左上：英雄血条**
   - 位置距左 28、距上 26。宽 260、高 18。
   - 双层：底层暗红、上层亮红（用 `draw_rect`），外加一圈 1.5px 描边。
   - 血条左侧一个半径 22 的圆形头像位（纯色圆 + 描边，不画脸）。
   - 血条下方一行小字显示 `cur/max`（整数）。血量低于 30% 时血条颜色转深红并轻微脉动。

4. **顶部中间：Boss 血条**
   - 宽 620、高 14，距顶 24，水平居中。
   - 血条上方一行小字 `BOSS`。
   - 用暗金/暗红配色，不要跟英雄血条撞色。

## 实现要求

- 每个可视元素都做成**独立的 Control 子类实例**（用 `class` 内部类定义，例如
  `class JoyStick extends Control`、`class SkillButton extends Control`），
  各自的 `_draw()` 只画自己那一块，别在一个 `_draw()` 里画全部。
- 内部类可以直接写在同一个文件里（`class Xxx extends Control:`）。
- 内部类要能拿到父 Hud 的引用（构造时传进去，或在 `_ready()` 里用 `get_parent()` 强转）。
- 每帧只在数值变化时 `queue_redraw()`，不要无脑每帧重绘（省 iOS 电量）。
- 触摸事件的坐标用 `event.position`（屏幕坐标），Control 已经是全屏锚定的，
  直接用即可，不需要 `get_global_mouse_position()`。
- `mouse_filter` 一律设 `MOUSE_FILTER_IGNORE`，靠 `_gui_input` 拿不到就用
  `InputEventScreenTouch` 在 `_input()` 里处理 —— 二者选一种，**不要只写一半**。

## 自检清单（写完自己过一遍）

- [ ] `class_name Hud extends CanvasLayer`，`layer = 10`
- [ ] 4 个 signal 齐全且签名一致
- [ ] `set_hp` / `set_boss_hp` / `set_cooldown` / `feedback_hit` 都实现
- [ ] 每个内部类都 `extends Control` 且有 `_draw()`
- [ ] 没有任何 `preload("res://...png")`
- [ ] 没有 `TouchScreenButton`
- [ ] 所有 `new()` 出来的节点都 `add_child()` 了
- [ ] 多点触控用 `event.index` 追踪，松手清空对应 index

现在输出完整代码。
