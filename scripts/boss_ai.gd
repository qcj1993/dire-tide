class_name BossAI
extends Node
## 腐沼石像的行为机。
##
## 设计原则：**每一次伤害都必须先有一次可躲的预警**。
## 上一版有三个直接的公平性问题，这里全部修掉：
##
## 1. 砸地的预警圈画在「前摇开始时的英雄位置」，实际落点却取「前摇结束时的英雄位置」。
##    玩家看着圈躲开了，照样被砸 —— 预警在撒谎，比没有预警更糟。
## 2. 冲锋没有终止条件之外的边界判断，能一路冲进地图角落。
## 3. 狂暴只是"数值变快"，玩家感知不到；而且没有给玩家任何"我打到他软了"的窗口。
##
## 现在的节奏：
##   追击 → 前摇（预警圈 + 石像蹲下蓄力）→ 冲锋/砸地 → 僵直（输出窗口）→ 追击
## 砸地后 1.05 秒僵直是全场最长的空门，这是玩家真正能反打的时刻。

signal telegraph(kind: String, pos: Vector2, radius: float, dur: float, dir: Vector2)
signal strike(kind: String, pos: Vector2, radius: float, dmg: float)
signal enraged()
signal phase2()
## 表现层钩子：BossAI 只管"什么时候动"，拖尾/急停扬尘交给 BossFx。
signal dash_trail(pos: Vector2, dir: Vector2)
signal dash_stop(pos: Vector2, dir: Vector2)

enum State { IDLE, CHASE, WINDUP, CHARGE, SLAM, RECOVER, ROAR }

const SPEED_CHASE := 78.0
const SPEED_CHASE_RAGE := 118.0
const SPEED_CHARGE := 560.0
const SPEED_CHARGE_RAGE := 700.0

const RANGE_DECIDE := 172.0        # 进这个距离就开始酝酿
const CHARGE_HIT_R := 72.0
const SLAM_R := 150.0
const CHARGE_DIST := 340.0

const WINDUP_CHARGE := 0.80
const WINDUP_SLAM := 0.74
const RECOVER_CHARGE := 0.62
const RECOVER_SLAM := 1.05         # 砸地僵直：全场最长的输出窗口

const DMG_CHARGE := 30.0
const DMG_CHARGE_RAGE := 42.0
const DMG_SLAM := 42.0
const DMG_SLAM_RAGE := 54.0

const RAGE_AT := 0.35              # 血量低于 35% 进狂暴
const PHASE2_AT := 0.62            # 血量低于 62% 进二阶段（冲锋变两段）
const RAGE_WINDUP_MULT := 0.72
const ROAR_DUR := 1.15

var boss: Unit
var hero: Unit

var _state: State = State.IDLE
var _timer := 0.0
var _enraged := false
var _phase2 := false
var _armed := false            # 预警已经发出去（每段只发一次）
var _hit_done := false         # 这一段冲锋已经打中过
var _charge_dir := Vector2.RIGHT
var _charge_from := Vector2.ZERO
var _slam_pos := Vector2.ZERO
var _combo := 0                # 二阶段冲锋的第二段
var _extra_recover := 0.0      # 额外的僵直（砸地比冲锋多陷一会儿）
var _next_attack := State.CHARGE
var _trail_t := 0.0            # 冲锋拖尾节流（每 0.04s 发一次，别每帧生成节点）


func setup(b: Unit, h: Unit) -> void:
	boss = b
	hero = h
	_enter(State.CHASE)


func _process(delta: float) -> void:
	if boss == null or hero == null or not is_instance_valid(boss) or not is_instance_valid(hero):
		return
	if hero.dead or boss.dead:
		if _state != State.IDLE:
			_enter(State.IDLE)
		return

	# 阶段推进。狂暴优先，而且要走一段"咆哮"把这件事演出来
	if not _enraged and boss.hp_ratio() <= RAGE_AT:
		_enraged = true
		_enter(State.ROAR)
		enraged.emit()
		boss.pulse(2.6)
		return
	if not _phase2 and boss.hp_ratio() <= PHASE2_AT:
		_phase2 = true
		boss.pulse(1.8)
		# 血条上那两道金色刻线是"预告"，不是"装饰"：
		# 过了线如果什么都不发生，刻线就成了骗人的 UI。所以这里必须给反馈。
		phase2.emit()

	match _state:
		State.CHASE:
			_process_chase(delta)
		State.WINDUP:
			_process_windup(delta)
		State.CHARGE:
			_process_charge(delta)
		State.SLAM:
			_process_slam(delta)
		State.RECOVER:
			_process_recover(delta)
		State.ROAR:
			_process_roar(delta)


func _enter(s: State) -> void:
	_state = s
	_timer = 0.0
	_armed = false
	_hit_done = false
	_trail_t = 0.0


func _speed_chase() -> float:
	return SPEED_CHASE_RAGE if _enraged else SPEED_CHASE


func _windup_mult() -> float:
	return RAGE_WINDUP_MULT if _enraged else 1.0


# ---------------------------------------------------------------- 追击
func _process_chase(delta: float) -> void:
	var to_hero: Vector2 = hero.position - boss.position
	var dist: float = to_hero.length()
	if dist > 0.01:
		boss.position += to_hero / dist * _speed_chase() * delta
		boss.face_to(to_hero.x)

	if dist <= RANGE_DECIDE:
		# 近身砸地、拉开距离就冲锋；二阶段之后冲锋概率更高（压迫感来源）
		var charge_chance := 0.72 if _phase2 else 0.5
		_next_attack = State.CHARGE if (dist > 130.0 or randf() < charge_chance) else State.SLAM
		_enter(State.WINDUP)


# ---------------------------------------------------------------- 前摇
func _process_windup(delta: float) -> void:
	_timer += delta
	var is_charge: bool = _next_attack == State.CHARGE
	var dur: float = (WINDUP_CHARGE if is_charge else WINDUP_SLAM) * _windup_mult()

	if not _armed:
		_armed = true
		_extra_recover = 0.0
		# 蓄力姿态：石像往下蹲，让"要来了"这件事有身体语言，而不只是一个圈
		boss.pulse(2.2)
		if is_charge:
			telegraph.emit("charge", boss.position, 96.0, dur, (hero.position - boss.position).normalized())
		else:
			# 关键：落点在这里就锁死。预警画在哪，砸就砸在哪。
			_slam_pos = hero.position
			telegraph.emit("slam", _slam_pos, SLAM_R, dur, Vector2.DOWN)

	if _timer < dur:
		return

	if is_charge:
		_charge_dir = (hero.position - boss.position).normalized()
		if _charge_dir.length() < 0.01:
			_charge_dir = Vector2.RIGHT
		_charge_from = boss.position
		_enter(State.CHARGE)
	else:
		_enter(State.SLAM)


# ---------------------------------------------------------------- 冲锋
func _process_charge(delta: float) -> void:
	_timer += delta
	var spd: float = SPEED_CHARGE_RAGE if _enraged else SPEED_CHARGE
	boss.position += _charge_dir * spd * delta
	boss.face_to(_charge_dir.x)

	# 冲锋拖尾：定频发信号，节奏和 60fps/120fps 解耦
	_trail_t -= delta
	if _trail_t <= 0.0:
		_trail_t = 0.04
		dash_trail.emit(boss.position, _charge_dir)

	if not _hit_done:
		var gap: float = hero.position.distance_to(boss.position)
		if gap <= CHARGE_HIT_R:
			_hit_done = true
			strike.emit("charge", boss.position, CHARGE_HIT_R,
				DMG_CHARGE_RAGE if _enraged else DMG_CHARGE)

	var moved: float = boss.position.distance_to(_charge_from)
	var out_of_world: bool = boss.position.x < 60.0 or boss.position.x > 2540.0 \
		or boss.position.y < 60.0 or boss.position.y > 1640.0

	if moved >= CHARGE_DIST or out_of_world:
		# 不管后面是折返还是收步，先给一次"急停"的落点反馈
		dash_stop.emit(boss.position, _charge_dir)
		# 二阶段：一次冲锋结束后立刻折返再来一段（"追着不放"的手感）
		if _phase2 and _combo == 0 and not hero.dead:
			_combo = 1
			var back: Vector2 = (hero.position - boss.position).normalized()
			if back.length() < 0.01:
				back = -_charge_dir
			_charge_dir = back
			_charge_from = boss.position
			_hit_done = false
			_timer = 0.0
			_trail_t = 0.0
			boss.pulse(1.6)
			telegraph.emit("charge", boss.position, 96.0, 0.18, back)
			return
		_combo = 0
		_enter(State.RECOVER)


# ---------------------------------------------------------------- 砸地
func _process_slam(delta: float) -> void:
	_timer += delta
	# 落点已在前摇时锁死，所以这里只在进状态的那一帧打一次
	if not _hit_done:
		_hit_done = true
		strike.emit("slam", _slam_pos, SLAM_R, DMG_SLAM_RAGE if _enraged else DMG_SLAM)
		boss.pulse(2.4)
		# 僵直：砸完必须"陷在土里"多停一拍，否则玩家永远没有反打的机会
		_extra_recover = RECOVER_SLAM * 0.55
		_enter(State.RECOVER)


# ---------------------------------------------------------------- 僵直
func _process_recover(delta: float) -> void:
	_timer += delta
	var dur: float = RECOVER_CHARGE if _next_attack == State.CHARGE else RECOVER_SLAM
	if _timer >= dur + _extra_recover:
		_enter(State.CHASE)


# ---------------------------------------------------------------- 咆哮（狂暴演出）
func _process_roar(delta: float) -> void:
	_timer += delta
	if _timer < ROAR_DUR:
		# 咆哮期间原地不动，每 0.3s 鼓一下。
		# 不能每帧 pulse —— Unit.pulse 现在是时间衰减的，每帧重设会让它一直鼓着不松，
		# 读起来是"卡住了"而不是"在蓄怒"。
		if fmod(_timer, 0.30) < delta:
			boss.pulse(0.9)
		return
	boss.pulse(2.0)
	_enter(State.CHASE)


# ---------------------------------------------------------------- 对外状态
func state_name() -> String:
	return ["idle", "chase", "windup", "charge", "slam", "recover", "roar"][int(_state)]


func is_enraged() -> bool:
	return _enraged


func is_phase2() -> bool:
	return _phase2


func dash_dir() -> Vector2:
	return _charge_dir
