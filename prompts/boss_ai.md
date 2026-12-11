# 任务：写 Boss 行为（Godot 4.3，单文件 GDScript）

只输出一个 GDScript 文件，不要解释文字，不要 markdown 围栏。
保存为 `res://scripts/boss_ai.gd`。

## 背景

这是一个 Godot 4.3 的 2D 俯视角（斜 45°）ARPG，仿 Dota2 夜宴暗潮。
Boss 是一个"腐沼石像"，体型大、移动慢、攻击有重前摇。
角色位置 `position` 是"脚底"，y 轴向下增大，y 越大越靠前。

已经有这些类（**只能调用这些，不要自己发明方法**）：

```gdscript
class_name Unit extends Node2D
var position: Vector2          # 脚底坐标，可直接读写
var hp: float
var max_hp: float
var dead: bool
var def: Dictionary            # def["hurt_r"] float, def["height"] float
func face_to(dir_x: float) -> void     # 只按 x 分量转向
func take_hit(amount: float) -> bool   # 返回是否被打死
func hp_ratio() -> float
```

**不存在**的方法（不许调用）：`move_and_slide()`、`velocity`、`get_node("...")`、
`look_at()`、`play()`、`global_position.angle_to_point()` 之外的任何物理 API。

## 必须实现

```gdscript
class_name BossAI
extends Node

signal telegraph(kind: String, pos: Vector2, radius: float, dur: float)  # 前摇指示圈，给表现层用
signal strike(kind: String, pos: Vector2, radius: float, dmg: float)     # 判定生效
signal enraged()                                                          # 进入狂暴

var boss: Unit
var hero: Unit

func setup(b: Unit, h: Unit) -> void
```

`setup()` 里把引用存好，`_process(delta)` 里跑状态机。

## 状态机要求

用一个 `enum State { IDLE, CHASE, WINDUP, CHARGE, SLAM, RECOVER, ENRAGE }`。

1. **CHASE**：朝 `hero.position` 走，速度 `Speed.CHASE = 74.0` 像素/秒。
   走到 `距离 <= 150` 时随机进入 CHARGE 或 SLAM。
   每帧调 `boss.face_to(hero.position.x - boss.position.x)`。

2. **CHARGE（冲撞）**：
   - WINDUP 阶段 0.85 秒：**站住不动**，只发一次 `telegraph.emit("charge", boss.position, 90.0, 0.85)`。
   - 然后沿"前摇结束那一瞬间锁定的方向"直线冲 320 像素，速度 520，
     冲刺途中每帧检测与英雄的距离，`<= 70` 就 `strike.emit("charge", boss.position, 70.0, 34.0)` 且**只触发一次**。
   - 冲到终点进 RECOVER 0.9 秒（不能动、不能再选招）。

3. **SLAM（砸地）**：
   - WINDUP 0.7 秒：发 `telegraph.emit("slam", hero.position, 150.0, 0.7)`，
     注意**是英雄当前位置**（玩家看到圈要能躲）。
   - 到点：`strike.emit("slam", 锁定点, 150.0, 46.0)`，进 RECOVER 1.1 秒。

4. **ENRAGE（狂暴）**：`boss.hp_ratio() < 0.35` 且还没触发过 → 发一次 `enraged`，
   之后 `Speed.CHASE` 变成 110，WINDUP 全部乘 0.65，SLAM 伤害 +14。
   狂暴只触发一次，用 `_enraged` 标记。

5. 英雄 `dead == true` 时回到 IDLE，什么都不做。

## 硬约束

- 不许用 `Timer` 节点、不许用 `await`、不许用协程。**全部用 delta 累加**。
- 不许 `preload` 任何资源。
- 不许每帧 `emit` telegraph（只在进入 WINDUP 的那一帧发一次，用 `_telegraph_sent` 标记）。
- 所有 `var` 都要显式写类型或用能推断出类型的字面量，**避免**
  `Cannot infer the type of "x" variable` 这类解析错误。
  （之前就因为这个报错浪费了两轮，比如 `var dist = a - b` 里的 a/b 是 Dictionary 取值时必须写成
  `var dist: float = float(a["x"])`。）
- `enum State { ... }` 放在类顶部。
- 状态切换统一走 `_enter(s: State)` 一个函数，在里面记 `_timer = 0.0`。

## 自检

- [ ] `class_name BossAI extends Node`
- [ ] 3 个 signal 签名完全一致
- [ ] `setup(boss, hero)` 存在
- [ ] 用 delta 累加计时，没有 Timer / await
- [ ] 狂暴只触发一次
- [ ] charge 和 slam 的 strike 都只 emit 一次
- [ ] 没有引用不存在的 Unit 方法

现在输出完整代码。
