class_name Unit
extends Node2D
## 单位基类：贴图 + 软投影 + 选中环 + 血条 + 三半径
##
## 为什么是三半径（旧工程最大的坑就是只有一个半径，选中圈比人大三倍）：
##   hurt_r : 受击判定 —— 必须和贴图里"躯干"的可见轮廓对齐
##   push_r : 推挤半径 —— 单位互相分离用，比受击半径略大，避免视觉重叠
##   ring    : 选中环半径 = push_r，玩家看到的圈就是真实占位
##
## 锚点约定：position 就是"脚底"，贴图向上长。这样 y_sort 才有意义。

const DEFS := Balance.UNITS

var kind: String = "creep"
var def: Dictionary = {}
var team: int = 1              # 0 = 玩家方，1 = 敌方
var hp: float = 100.0
var max_hp: float = 100.0
var facing: float = 1.0
var dead: bool = false

var _sprite: Sprite2D
var _shadow: Sprite2D
var _ring: Node2D
var _bar: Node2D
var _flash: float = 0.0
var _sugar_t: float = 0.0            # 糖霜标记剩余秒数：>0 表示被 nova 裹住，stone 命中会脆裂
var _t: float = 0.0
var _knock := Vector2.ZERO       # 受击位移：只挪贴图，不动 position
var _tint := Color(1, 1, 1)      # 队伍色调：主角原色，敌人往脏黄偏
var _mark: Node2D
var _hp_fx: float = 1.0          # 血条"残影"用的滞后值

# ---- 程序化动作 ----
# 贴图只有一帧，动作全靠顶点变形。所以这里维护的是"动作参数"，不是帧序号。
var _mat: ShaderMaterial
var _prev_pos := Vector2.ZERO
var _has_prev := false
var _vel := Vector2.ZERO         # 由位置差分算出来，不依赖外部喂
var _phase := 0.0                # 走路相位
var _step_side := 0              # 上一次落脚在哪一侧，用来触发扬尘
var _lean := 0.0                 # 当前倾角（速度带来的）
var _swing := 0.0                # 挥砍甩动（一次性的）
var _sq := 1.0                   # 纵向压缩
var _sq_impulse := 0.0           # 受击/落地的瞬时压缩
var _bend_hit := 0.0             # 受击时整条身子被推开的横向弯曲（px），指数回落
var _arm := 0.0                  # 上身的额外甩动（挥砍时手臂/武器那一下）
var _lunge_px := 0.0             # 出手前冲位移（像素，乘 facing 作用于贴图，不改逻辑坐标）
var _swing_tw: Tween = null      # 当前挥砍补间：连续出手时先杀掉旧的，避免叠加
var _dying := false              # die() 只执行一次
const FALLEN := -1.48            # 倒地角度（局部，实际世界角度再乘 facing）
var _base_scale := Vector2.ONE    # 贴图原始缩放，pulse 的绝对基准
var _pulse_amt := 0.0             # 出手/受击的挤压量，时间驱动
var _rim_base := 0.0              # 轮廓光基准强度（透视时要在它之上加码）
var _hero_col := Color(1.0, 0.86, 0.42, 0.95)  # 主角光环/头顶标记色，随所选英雄切换
var _rim_w := 3.0                 # 轮廓光基准宽度
var _xray := false                # 是否被身前单位挡住，正在"透视"
var _ghost := false               # 自己是否正挡在主角身前（需要变虚）

static var _soft_dot: Texture2D


# ---------------------------------------------------------------- 构建
func setup(kind_name: String, team_id: int = 1) -> Unit:
	kind = kind_name
	def = DEFS[kind]
	team = team_id
	max_hp = Balance.HP.get(kind, 100.0)
	hp = max_hp
	_build()
	return self


func _build() -> void:
	# 软投影：椭圆 + 中心到边缘渐隐。没有它，单位就是"贴"在图上，不是"站"在地上
	_shadow = Sprite2D.new()
	_shadow.texture = soft_dot()
	_shadow.z_index = -2
	# 阴影不吃点光：点光在着色器里是加色的，一盏暖灯扫过会把黑投影提成一块亮斑，
	# 人就像浮起来一样。light_mask=0 让影子只受环境光影响，永远稳稳压在地上。
	_shadow.light_mask = 0
	_shadow.modulate = Color(0.02, 0.03, 0.02, 0.85)
	var sr: float = def["push_r"] * def["shadow"] * 1.85
	_shadow.scale = Vector2(sr / 64.0, sr * 0.40 / 64.0)
	add_child(_shadow)

	# 选中环（只有英雄有）：压扁成椭圆，画在脚下
	if def["ring"]:
		_ring = Node2D.new()
		_ring.z_index = -1
		_ring.scale = Vector2(1.0, 0.44)
		_ring.set_meta("r", def["push_r"])
		_ring.draw.connect(_draw_ring)
		add_child(_ring)

	# 本体
	_sprite = Sprite2D.new()
	_sprite.texture = load(def["tex"])
	var h: float = def["height"]
	var tex: Texture2D = _sprite.texture
	var sc: float = h / float(tex.get_height())
	_sprite.scale = Vector2(sc, sc)
	_base_scale = Vector2(sc, sc)
	_sprite.position = Vector2(0.0, -h * 0.5)
	_sprite.z_index = 0
	# 描边：暗场景里把角色从背景中拔出来（宽度按体型给，小兵不需要 2px）
	# 轮廓光是"这人是立体的"的关键，按队伍给不同色温：
	#   英雄 = 暖金（场地三盏灯的方向）、小兵 = 冷白（弱）、Boss = 暗橙（厚重）
	var mat := ShaderMaterial.new()
	# 一个着色器同时管：顶点变形（动作）+ 描边 + 轮廓光 + 闪白。
	# Sprite2D 只能挂一个 material，所以不能再像以前那样描边一个、变形一个。
	mat.shader = load("res://shaders/unit.gdshader")
	mat.set_shader_parameter("half_h", tex.get_height() * 0.5)
	mat.set_shader_parameter("aspect", float(tex.get_width()) / maxf(1.0, float(tex.get_height())))
	mat.set_shader_parameter("width", 2.0 if kind == "hero" else 1.8)
	mat.set_shader_parameter("strength", 0.9)
	if kind == "hero":
		# 主角贴图是深绿近黑，而场地也是暗绿褐——两者明度几乎一样，
		# 结果就是"玩家找不到自己在哪"。Dota2 里所有英雄都带强轮廓光不是审美，
		# 是功能性的：任何背景、任何特效下面都必须能一眼认出自己。
		mat.set_shader_parameter("rim_color", Color(1.0, 0.90, 0.62))
		# 1.20 会把整个人洗成灰白（斗篷的绿色几乎消失），
		# 但 0.88 又太弱、暗处只剩一团影子。0.98 / 4.6 是"有轮廓"和"还是绿的"交界。
		mat.set_shader_parameter("rim_strength", 0.98)
		mat.set_shader_parameter("rim_width", 4.6)
		mat.set_shader_parameter("foot_floor", 0.22)
	elif kind == "boss":
		mat.set_shader_parameter("rim_color", Color(1.0, 0.62, 0.30))
		mat.set_shader_parameter("rim_strength", 0.34)
		mat.set_shader_parameter("rim_width", 4.0)
		mat.set_shader_parameter("foot_floor", 0.18)
	elif kind == "brute":
		# 精英兵给一圈偏紫的轮廓光：在满是暖黄小兵的场子里，
		# 紫色是唯一没人用过的高亮色，扫一眼就能挑出来先打。
		mat.set_shader_parameter("rim_color", Color(0.86, 0.58, 1.0))
		mat.set_shader_parameter("rim_strength", 0.42)
		mat.set_shader_parameter("rim_width", 3.4)
		mat.set_shader_parameter("foot_floor", 0.16)
	else:
		mat.set_shader_parameter("rim_color", Color(0.74, 0.90, 0.78))
		mat.set_shader_parameter("rim_strength", 0.24)
		mat.set_shader_parameter("rim_width", 2.6)
		mat.set_shader_parameter("foot_floor", 0.16)
	_mat = mat
	_rim_base = float(mat.get_shader_parameter("rim_strength"))
	_rim_w = float(mat.get_shader_parameter("rim_width"))
	_sprite.material = mat
	add_child(_sprite)

	# 队伍色调：主角保持原色，敌人整体推成"脏黄/褐"，跟主角的冷绿拉开。
	# 注意：这里必须喂 uniform，不能写 _sprite.modulate ——
	# 着色器结尾把 COLOR 整个覆盖，modulate 会被吃掉（之前一直是白设的）。
	# 换了一整套原创高奇幻原画之后，每个兵种自己已经带足身份色
	# （南瓜橙 / 精英紫 / 投手青 / Boss 琥珀），旧版"把同一张绿贴图乘成不同色"
	# 的重染色不再需要：这里只做小幅校色，把各兵种往场上那几盏暖灯的方向推一点，
	# 保住原画的高光层次，别像旧版那样把 R 乘到 1.45 直接烧掉纹理。
	if kind == "creep":
		_tint = Color(1.10, 0.95, 0.86)
	elif kind == "brute":
		# 新原画本身是紫黑甲壳 + 琥珀尖刺，轻微提紫即可，不必再压绿通道
		_tint = Color(1.14, 0.97, 1.10)
	elif kind == "spitter":
		# 青兜帽 + 青焰糖球，提一点冷青，在暖色小兵堆里最先被看见
		_tint = Color(0.95, 1.04, 1.12)
	elif kind == "boss":
		# Boss 原画暗部很沉，抬亮让裂纹里的熔糖在暗场里也亮得出来
		_tint = Color(1.42, 1.16, 1.04)
	elif kind == "hero":
		# 新主角原画已经是高饱和翠绿 + 金边，不再需要 18% 提亮
		_tint = Color(1.08, 1.10, 1.05)
	else:
		_tint = Color(1.0, 1.0, 1.0)
	mat.set_shader_parameter("tint", _tint)
	_sprite.modulate = Color(1, 1, 1, 1)

	# 主角头顶的玩家标记：一个缓慢上下浮动的金色尖角
	if kind == "hero":
		_mark = Node2D.new()
		_mark.z_index = 18
		_mark.draw.connect(_draw_mark)
		add_child(_mark)
		_mark.queue_redraw()

	# 血条
	_bar = Node2D.new()
	_bar.z_index = 20
	_bar.draw.connect(_draw_bar)
	add_child(_bar)


## 换成某位英雄的外观：换立绘、脚下环与头顶标记改英雄主色、轮廓光跟着偏色。
## 数值部分不在这里改（game.gd::_apply_hero 负责），这里只管"看得出来是谁"。
func apply_hero(data: Dictionary) -> void:
	if kind != "hero" or data.is_empty():
		return
	var pp := String(data.get("portrait", ""))
	if pp != "" and ResourceLoader.exists(pp) and _sprite != null:
		var tex: Texture2D = load(pp)
		if tex != null:
			_sprite.texture = tex
			var h: float = def["height"]
			var sc: float = h / float(tex.get_height())
			_sprite.scale = Vector2(sc, sc)
			_base_scale = Vector2(sc, sc)
			_sprite.position = Vector2(0.0, -h * 0.5)
			if _mat != null:
				_mat.set_shader_parameter("half_h", tex.get_height() * 0.5)
				_mat.set_shader_parameter("aspect", float(tex.get_width()) / maxf(1.0, float(tex.get_height())))
	var c: Color = data.get("color", Color(1, 1, 1))
	_hero_col = Color(c.r, c.g, c.b, 0.95)
	if _mat != null:
		# 轮廓光往英雄色偏，但保留一点暖金，暗场里仍有"被灯照亮"的层次
		var rim := c.lerp(Color(1.0, 0.92, 0.72), 0.42)
		_mat.set_shader_parameter("rim_color", rim)
		_tint = Color(1.05, 1.07, 1.05)
		_mat.set_shader_parameter("tint", _tint)
	if _ring != null:
		_ring.queue_redraw()
	if _mark != null:
		_mark.queue_redraw()


# ---------------------------------------------------------------- 绘制
func _draw_ring() -> void:
	var r: float = _ring.get_meta("r", 24.0)
	# 主角用亮金而不是黄绿：场地本身就是暗绿褐，黄绿环会直接融进地面。
	# 金色是场上唯一的高明度暖色，无论站在地砖、血泊还是糖浆上都能跳出来。
	var col := _hero_col if team == 0 else Color(0.95, 0.35, 0.30, 0.45)
	_ring.draw_arc(Vector2.ZERO, r, 0.0, TAU, 56, col, 3.4, true)
	_ring.draw_arc(Vector2.ZERO, r - 3.8, 0.0, TAU, 56, Color(col.r, col.g, col.b, col.a * 0.28), 1.4, true)
	# 外侧一圈淡光：贴在暗地上像"地灯"，主角位置一眼可见
	if team == 0:
		_ring.draw_arc(Vector2.ZERO, r + 3.4, 0.0, TAU, 56, Color(col.r, col.g, col.b, 0.26), 6.0, true)


func _draw_bar() -> void:
	var w: float = 34.0 * def["bar"]
	var h: float = 3.4 * def["bar"]
	var top: float = -def["height"] - 7.0
	var ratio: float = clampf(hp / max_hp, 0.0, 1.0)

	# 底槽
	_bar.draw_rect(Rect2(-w * 0.5 - 1.0, top - 1.0, w + 2.0, h + 2.0), Color(0.0, 0.0, 0.0, 0.55))
	_bar.draw_rect(Rect2(-w * 0.5, top, w, h), Color(0.10, 0.11, 0.09, 0.85))

	# 滞后白影：先把掉的血量留成灰白，再慢慢缩回去
	if _hp_fx > ratio + 0.001:
		_bar.draw_rect(Rect2(-w * 0.5 + w * ratio, top, w * (_hp_fx - ratio), h),
			Color(0.92, 0.88, 0.80, 0.55))

	# 血量条：玩家方绿、敌方红
	var col := Color(0.44, 0.86, 0.38) if team == 0 else Color(0.86, 0.28, 0.22)
	_bar.draw_rect(Rect2(-w * 0.5, top, w * ratio, h), col)
	# 顶部高光，避免平涂
	_bar.draw_rect(Rect2(-w * 0.5, top, w * ratio, h * 0.42), Color(1, 1, 1, 0.16))


func _draw_mark() -> void:
	# 金色尖角 + 底下一小段光柱：手机上一眼找到自己
	var col := Color(_hero_col.r, _hero_col.g, _hero_col.b, 0.95)
	_mark.draw_colored_polygon(PackedVector2Array([
		Vector2(0, 10), Vector2(-9, -6), Vector2(9, -6),
	]), col)
	_mark.draw_line(Vector2(-6, -6), Vector2(6, -6), Color(1, 0.96, 0.78, 0.55), 1.6, true)


static func soft_dot() -> Texture2D:
	if _soft_dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var t := GradientTexture2D.new()
		t.width = 128
		t.height = 128
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.gradient = g
		_soft_dot = t
	return _soft_dot


# ---------------------------------------------------------------- 更新
func _process(delta: float) -> void:
	_t += delta
	if delta <= 0.0:
		return

	# 速度用位置差分算：不管是谁在挪这个单位（摇杆、寻路、推挤、击退），
	# 身体都会跟着动起来。这样加动作是一处改、全体受益。
	if _has_prev:
		_vel = _vel.lerp((position - _prev_pos) / delta, clampf(delta * 16.0, 0.0, 1.0))
	_prev_pos = position
	_has_prev = true
	var spd: float = _vel.length()

	# 走路相位：速度越快迈得越快（不是时间驱动，站着不动就不会原地踏步）
	_phase += spd * delta * 0.055
	var gait: float = clampf(spd / 210.0, 0.0, 1.0)

	# 落脚检测：sin 过零就是一步踩下去，脚下扬一小撮尘
	var side: int = 1 if sin(_phase) >= 0.0 else -1
	if side != _step_side:
		_step_side = side
		if gait > 0.25:
			_step_dust(gait)
			_sq_impulse = minf(_sq_impulse + 0.10, 0.22)

	# 呼吸：极小的纵向浮动，让静止的单位不死板（幅度按体型缩放）
	var bob: float = def["bob"]
	var step_bob: float = absf(sin(_phase)) * 2.4 * gait
	# 击退衰减：只挪贴图，不改 position，避免和推挤/寻路互相拉扯
	_knock = _knock.lerp(Vector2.ZERO, clampf(delta * 11.0, 0.0, 1.0))
	_sprite.position.x = _knock.x + _lunge_px * facing
	_sprite.position.y = -def["height"] * 0.5 + sin(_t * 2.1) * bob + step_bob + _knock.y

	# 挤压反馈必须时间驱动，不能用 tween。
	# 老写法每次 pulse 都拿"当前 scale"当基准去 tween，连续调用就会指数放大：
	# Boss 狂暴咆哮期间每帧 pulse，1.08^35 ≈ 15 倍，整个人（整只怪）被撑成
	# 一条横贯全屏的色块 —— 看起来像"Boss 躺下了"，其实只是缩放炸了。
	_pulse_amt = maxf(0.0, _pulse_amt - delta * 5.5)
	var pk := 0.10 * _pulse_amt
	_sprite.scale = _base_scale * Vector2(1.0 + pk, 1.0 - pk * 0.60)

	_apply_motion(delta, gait)

	# 血条滞后值：被打掉的那一截先白一下再缩，比瞬间跳变有信息量
	_hp_fx = lerpf(_hp_fx, hp_ratio(), clampf(delta * 3.2, 0.0, 1.0))
	if absf(_hp_fx - hp_ratio()) > 0.002:
		_bar.queue_redraw()

	# 朝向
	_sprite.flip_h = facing < 0.0

	if _mark != null:
		_mark.position = Vector2(0, -def["height"] - 26.0 + sin(_t * 2.6) * 3.0)



# ---------------------------------------------------------------- 动作
func _apply_motion(delta: float, gait: float) -> void:
	if _mat == null:
		return
	# 倾角：往哪跑就往哪倾。注意 flip_h 把顶点镜像了，
	# 所以局部角度要再乘一次 facing，世界里看过去才是"朝前进方向倒"。
	# 分母取 300 而不是 430：角色跑起来大约 230，除 430 只剩 6 度，看不太出来。
	# 现在满速大约 10~12 度，是"明显在跑"又不至于歪倒的量。
	#
	# 死亡时改由 FALLEN 驱动：绕脚底转到 85 度左右，整个人横躺下去。
	# 之前是 modulate 淡出 —— 那读作"被删除了"，不是"被打死了"。
	var want: float = FALLEN if dead else clampf(_vel.x / 300.0, -1.0, 1.0) * 0.24
	_lean = lerpf(_lean, want, clampf(delta * (5.2 if dead else 10.0), 0.0, 1.0))

	# 压缩：受击和落脚给一个瞬时凹，然后自己弹回来
	_sq_impulse = maxf(0.0, _sq_impulse - delta * 1.15)
	_bend_hit = lerpf(_bend_hit, 0.0, clampf(delta * 6.5, 0.0, 1.0))
	_arm = lerpf(_arm, 0.0, clampf(delta * 7.5, 0.0, 1.0))
	var sq: float = 1.0 - _sq_impulse + sin(_phase * 2.0) * 0.012 * gait
	_sq = lerpf(_sq, sq, clampf(delta * 18.0, 0.0, 1.0))

	_mat.set_shader_parameter("lean", (_lean + _swing) * facing)
	_mat.set_shader_parameter("squash", _sq)

	# 腿部摆动：脚往一边、髋往另一边，肩再回一点 —— 这一根正弦就是"迈步"的本体。
	# 幅度按体型给（大块头腿短、摆得少），不然小兵会像在跳踢踏舞。
	# 幅度按体型给（大块头腿短、摆得少），并且要换算回"贴图像素"：
	# 着色器里的位移单位是贴图像素，而这里的 h 是屏幕像素，中间差一个 sprite.scale。
	# 忘掉这一步的话，摆幅会被缩放系数吃掉一半以上（hero 是 0.46），
	# 结果就是"明明写了动作，画面上一动不动"。
	var h: float = float(def["height"])
	var to_tex: float = 1.0 / maxf(_sprite.scale.x, 0.001)
	var amp: float = h * 0.078 * gait * to_tex
	_mat.set_shader_parameter("bend", sin(_phase) * amp + _bend_hit * to_tex * facing)
	# 小腿甩动：二倍频，跟脚的方向差半拍，看起来才有"甩"而不只是"摆"
	_mat.set_shader_parameter("knee", sin(_phase * 2.0 + 1.1) * amp * 0.42)
	# 上身反向跟随 + 挥砍那一下的手臂甩动
	_mat.set_shader_parameter("arm", -sin(_phase) * amp * 0.55 * facing + _arm * to_tex * facing)
	_mat.set_shader_parameter("hip", 0.64)
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 5.5)
	_mat.set_shader_parameter("flash", _flash)

	# 糖霜：倒计时 + 最后 0.8 秒渐隐（不是到点突然消失，那会看不出"快没了"）。
	# uniform 只在变化时写，避免每帧 set_shader_parameter。
	if _sugar_t > 0.0:
		_sugar_t = maxf(0.0, _sugar_t - delta)
		var sv: float = clampf(_sugar_t / 0.8, 0.0, 1.0)
		_mat.set_shader_parameter("sugar", sv)
		if _sugar_t <= 0.0:
			_mat.set_shader_parameter("sugar", 0.0)


func swing(power: float = 1.0, lunge: float = 1.0) -> void:
	# 挥砍：先往后收（拉弓）→ 快速甩出去（倾角 + 手臂前甩 + 前冲）→ 回正。
	# 有没有这一段，就是"站着发光"和"在打人"的区别：
	#   _swing 驱动整个身子的倾角（着色器绕脚底旋转），
	#   _arm   让上半身/武器比身子多甩出去一截，
	#   _lunge 让贴图整体向前冲 9px 再弹回（不改 position，不会和碰撞/寻路打架）。
	if dead:
		return
	if _swing_tw != null and _swing_tw.is_valid():
		_swing_tw.kill()
	var t := create_tween()
	_swing_tw = t
	t.set_parallel(true)
	# 收势 0.06s：后仰、手臂后抽、脚下往后缩
	t.tween_property(self, "_swing", -0.24 * power, 0.06)
	t.tween_property(self, "_arm", -float(def["height"]) * 0.07 * power, 0.06)
	t.tween_property(self, "_lunge_px", -2.8 * power * lunge, 0.06)
	# 出手 0.08s：身子上甩 + 手臂再超前甩一截 + 前冲
	t.chain().tween_property(self, "_swing", 0.56 * power, 0.08)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "_arm", float(def["height"]) * 0.18 * power, 0.08)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "_lunge_px", 9.5 * power * lunge, 0.08)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# 收势回正（BACK 带一点过冲再稳下来）
	t.chain().tween_property(self, "_swing", 0.0, 0.17).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "_arm", 0.0, 0.17).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "_lunge_px", 0.0, 0.17).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _step_dust(gait: float) -> void:
	var host := get_parent()
	if host == null:
		return
	Fx.step(host, position + Vector2(randf_range(-5.0, 5.0), -2.0),
		float(def["push_r"]) * (0.42 + 0.36 * gait), kind == "hero")


func face_to(dir_x: float) -> void:
	if absf(dir_x) > 1.0:
		facing = 1.0 if dir_x > 0.0 else -1.0


# ---------------------------------------------------------------- 战斗
## 裹上糖霜（nova 命中时调用）。duration 秒后自动褪去。
## 重复挂会刷新时长，不叠加增伤——连携收益来自"nova→stone"的顺序，不是堆层数。
func sugarcoat(duration: float) -> void:
	if dead:
		return
	_sugar_t = maxf(_sugar_t, duration)
	_mat.set_shader_parameter("sugar", clampf(_sugar_t / 0.8, 0.0, 1.0))


func is_sugared() -> bool:
	return _sugar_t > 0.0 and not dead


## 吃掉糖霜（stone 命中时调用）。返回 true 表示这次触发了脆裂连携。
func consume_sugar() -> bool:
	if not is_sugared():
		return false
	_sugar_t = 0.0
	_mat.set_shader_parameter("sugar", 0.0)
	return true


func take_hit(amount: float) -> bool:
	if dead:
		return false
	hp -= amount
	_flash = 1.0
	_sq_impulse = minf(_sq_impulse + 0.20, 0.32)
	_bar.queue_redraw()
	if hp <= 0.0:
		hp = 0.0
		dead = true
		return true
	return false


func knock(dir: Vector2, dist: float) -> void:
	# 视觉击退：给一点位移和轻微上抬，读作"被打退半步"
	if dead or dir.length() < 0.01:
		return
	var d := dir.normalized()
	var k := dist / float(max(1.0, def["push_r"]))
	_knock += Vector2(d.x, d.y - 0.35) * dist * clampf(k, 0.3, 1.6)
	# 身子被推歪：脚下往被推的方向滑、上身反而留在原地（bend 的符号在着色器里就是这么分的），
	# 比整张贴图平移多一点"被打到"的重量
	_bend_hit = clampf(d.x, -1.0, 1.0) * float(def["height"]) * 0.10


## 倒地。take_hit 只负责扣血和置 dead，真正的"倒下"在这里 ——
## 目的是让死亡读作"被打死了"，而不是"贴图被删了"。
## 角度由 _apply_motion 每帧朝 FALLEN 收敛，跟复活共用同一条通道。
func die() -> void:
	if _dying:
		return
	_dying = true
	dead = true
	if _bar != null:
		_bar.visible = false
	if _mark != null:
		_mark.visible = false
	# 最后一口气：往身后再滑半步，配合横向弯曲，落地才不显得"原地趴下"
	if _swing_tw != null and _swing_tw.is_valid():
		_swing_tw.kill()
	_lunge_px = 0.0
	_knock += Vector2(-facing * 9.0, -4.0)
	_sq_impulse = 0.0
	_flash = 0.85


## 站起来。角度不在这里 tween，交给 _apply_motion 的 lerp 收敛 ——
## 两条路同时写 _lean 会互相打架，静止时又被 lerp 吃掉，表现为"复活没有动作"。
func rise() -> void:
	_dying = false
	dead = false
	_sugar_t = 0.0
	if _mat != null:
		_mat.set_shader_parameter("sugar", 0.0)
	if _bar != null:
		_bar.visible = true
	if _mark != null:
		_mark.visible = true


func pulse(strength: float = 1.0) -> void:
	# 出手/施法/受击的挤压反馈：只累加一个量，实际形变在 _process 里统一施加。
	# 这样不管调用多密，形变上限都被钉死在 10%~30%，不会累积。
	_pulse_amt = maxf(_pulse_amt, clampf(strength, 0.0, 3.0))


## 挡在主角身前的单位会被调用这个，把自己变虚。
## 反过来做（把主角变透明）是错的：玩家必须永远看到"完整的自己"，
## 只有挡路的障碍需要让开。0.42 是"还能看出是什么怪、但能看见后面的人"。
func set_ghost(v: bool) -> void:
	if v == _ghost or _mat == null:
		return
	_ghost = v
	_mat.set_shader_parameter("fade", 0.42 if v else 1.0)


## 被身前的大单位（石像）挡住时打开"透视"。
## 只是调低 alpha 会变成半透明的鬼影，所以同时把轮廓光加宽加亮、
## 并把颜色往冷白压——就算只剩个形状，也能一眼认出"那是我"。
func set_xray(v: bool) -> void:
	if v == _xray or _mat == null:
		return
	_xray = v
	# 主角已经画在所有单位之上了，所以透视只需要"示意一下被包住了"，
	# 不需要真的半透明到 46%——那样反而像掉血濒死。
	_mat.set_shader_parameter("rim_strength", _rim_base + 0.25 if v else _rim_base)
	_mat.set_shader_parameter("rim_width", _rim_w * 1.35 if v else _rim_w)
	_mat.set_shader_parameter("fade", 0.82 if v else 1.0)


func hp_ratio() -> float:
	return clampf(hp / max_hp, 0.0, 1.0)


func state() -> Dictionary:
	return {
		"kind": kind,
		"team": team,
		"pos": [position.x, position.y],
		"hp": [hp, max_hp],
		"hurt_r": def["hurt_r"],
		"push_r": def["push_r"],
		"dead": dead,
		"lean": snappedf(_lean, 0.01),
		"bend": snappedf(_bend_hit, 0.1),
		"sugar": snappedf(_sugar_t, 0.01),
	}
