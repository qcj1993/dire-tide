class_name BossAura
extends Node2D
## Boss 阶段气场 —— 二阶段起常驻在石像脚下的雾层 / 地环 / 上升余烬。
##
## 为什么需要它：
##   一阶段到二阶段原本只靠一次 phase_shift 爆闪 + 血条刻线 + 灯光换色来提示，
##   但爆闪 1 秒就没了，之后跑位时玩家根本分不清"现在它是第几形态"。
##   二阶段还会折返冲锋，没有常驻可读的形态标识，就变成"莫名其妙被连撞两下"。
##
## 三档形态各自的样子（和 BossFx 的瞬发特效分工：这里只做**常驻**的部分）：
##   phase 0  关闭（一阶段）：无任何雾/余烬
##   phase 1  二阶段：脚下琥珀色雾团缓慢绕行 + 旋转双地环 + 少量上升余烬
##   phase 2  狂暴：雾更浓、地环换成赤红并收紧、余烬更密更高
## 冲锋/砸地时由 game 调 surge() 把雾和余烬"鼓"一下，让气场跟着动作走。
##
## 结构：只挂两个子 Node2D 各自 _draw（普通混合画雾、ADD 画光/环/余烬），
## 不建粒子、不建子节点，不激活时 set_process(false) 连 _draw 都不跑，开销为零。
## 挂在 Boss 节点下自动跟随，不改任何逻辑坐标。
## 注意：draw_* 必须显式调在正在绘制的那个层上（回调里 self 是 BossAura，不是层）。

const TEX := 96.0                 # SkillFx._dot_tex() 的像素尺寸

var phase := 0                    # 0 关 / 1 二阶段 / 2 狂暴
var _t := 0.0
var _k := 0.0                     # 当前显隐强度 0~1
var _k_to := 0.0
var _surge := 0.0                 # 瞬间鼓动（冲锋/重击/入阶），指数回落

var _smoke_layer: Node2D
var _glow_layer: Node2D


func _ready() -> void:
	# 根节点压在单位之下、地面特效之上：SkillFx 贴地环是 -6、单位影是 -2
	z_index = -7
	visible = false
	_smoke_layer = Node2D.new()
	_smoke_layer.z_index = 0
	_smoke_layer.draw.connect(_draw_smoke)
	add_child(_smoke_layer)
	_glow_layer = Node2D.new()
	_glow_layer.z_index = 1
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow_layer.material = m
	_glow_layer.draw.connect(_draw_glow)
	add_child(_glow_layer)
	set_process(false)


# ---------------------------------------------------------------- 对外
## 切换阶段气场：1 二阶段（琥珀）/ 2 狂暴（赤红）/ 0 关闭（渐隐）。
func set_phase(p: int) -> void:
	if p <= 0:
		stop()
		return
	phase = p
	_k_to = 1.0
	_surge = maxf(_surge, 1.4 if p >= 2 else 0.9)
	visible = true
	set_process(true)


## 收场（Boss 被击败）：渐隐后自动停 process。
func stop() -> void:
	phase = 0
	_k_to = 0.0
	if _k > 0.001:
		set_process(true)


## 鼓一下：冲锋途中每拍/砸地/入阶时调用，0~1.5。
func surge(amount: float) -> void:
	_surge = maxf(_surge, amount)


func state() -> Dictionary:
	return {
		"phase": phase,
		"k": snappedf(_k, 0.01),
		"k_to": snappedf(_k_to, 0.01),
		"surge": snappedf(_surge, 0.01),
		"active": is_processing(),
		"visible": visible,
	}


# ---------------------------------------------------------------- 每帧
func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	_t += delta
	if _k_to <= 0.0:
		# 收场走线性快速退场：指数衰减会拖近 3 秒才停 process，白白每帧重绘两层
		_k = maxf(0.0, _k - delta * 1.8)
	else:
		_k = lerpf(_k, _k_to, clampf(delta * 2.4, 0.0, 1.0))
		if absf(_k - _k_to) < 0.003:
			_k = _k_to
	_surge = maxf(0.0, _surge - delta * 1.7)
	if _k <= 0.001 and _k_to <= 0.0:
		_k = 0.0
		visible = false
		set_process(false)
		return
	_smoke_layer.queue_redraw()
	_glow_layer.queue_redraw()


func _pal() -> Dictionary:
	if phase >= 2:
		return {
			"ember": Color(1.0, 0.30, 0.12),
			"hot": Color(1.0, 0.62, 0.32),
			"smoke": Color(0.20, 0.075, 0.055),
		}
	return {
		"ember": Color(1.0, 0.56, 0.22),
		"hot": Color(1.0, 0.80, 0.46),
		"smoke": Color(0.26, 0.16, 0.10),
	}


# ---------------------------------------------------------------- 雾层（普通混合）
func _draw_smoke() -> void:
	if _k <= 0.001:
		return
	var sl := _smoke_layer
	var pal := _pal()
	var smoke: Color = pal["smoke"]
	var ember: Color = pal["ember"]
	var k := _k
	var s := 1.0 + _surge * 0.16
	var tex := SkillFx._dot_tex()

	# 1) 脚下大片暗雾：把地面压出一圈"被烤焦的湿气"，比投影大一圈
	sl.draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.52))
	sl.draw_texture_rect(tex, Rect2(-285.0 * s, -285.0 * s, 570.0 * s, 570.0 * s), false,
		Color(smoke.r, smoke.g, smoke.b, 0.46 * k))

	# 2) 六团绕行的雾块：速度/相位错开，外圈偏暗、内圈混一点余烬色
	for i in 6:
		var dir_s := 1.0 if i % 2 == 0 else -1.0
		var ang := _t * (0.14 + 0.03 * float(i % 3)) * dir_s + TAU * float(i) / 6.0
		var rx := 96.0 + 20.0 * sin(_t * 0.7 + float(i) * 1.9)
		var c := Vector2(cos(ang) * rx, sin(ang) * rx * 0.44)
		var sz := (104.0 + 26.0 * sin(_t * 0.9 + float(i) * 2.3)) * (1.0 + _surge * 0.22)
		var inner := float(i % 3 == 0)
		var col := smoke.lerp(ember, 0.22 * inner)
		var al := (0.30 + 0.10 * inner) * k
		sl.draw_set_transform(c, ang * 0.6 + float(i), Vector2(1.0, 0.54))
		sl.draw_texture_rect(tex, Rect2(-sz, -sz, sz * 2.0, sz * 2.0), false,
			Color(col.r, col.g, col.b, al))
	sl.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ---------------------------------------------------------------- 光层（ADD）
func _draw_glow() -> void:
	if _k <= 0.001:
		return
	var gl := _glow_layer
	var pal := _pal()
	var ember: Color = pal["ember"]
	var hot: Color = pal["hot"]
	var k := _k
	var s := 1.0 + _surge * 0.14
	var boost := 1.0 + _surge * 0.65

	# 1) 贴地旋转双环：外环断成三段（缺口让它读作"法阵"而不是"预警圈"），内环细而完整
	var rx := 148.0 * s
	var ry := rx * 0.50
	var rot := _t * 0.42
	for seg in 3:
		var a0 := rot + TAU * float(seg) / 3.0
		var pts := PackedVector2Array()
		for j in range(17):
			var a := a0 + deg_to_rad(84.0) * float(j) / 16.0
			pts.append(Vector2(cos(a) * rx, sin(a) * ry))
		gl.draw_polyline(pts, Color(ember.r, ember.g, ember.b, 0.40 * k * boost), 3.6, true)
	# 内环：反向慢转，细一圈
	var pts2 := PackedVector2Array()
	for j in range(49):
		var a2 := -rot * 0.6 + TAU * float(j) / 48.0
		pts2.append(Vector2(cos(a2) * rx * 0.72, sin(a2) * ry * 0.72))
	gl.draw_polyline(pts2, Color(hot.r, hot.g, hot.b, 0.22 * k * boost), 1.8, true)

	# 2) 上升余烬：位置/相位全由下标决定，不用 rng，重绘稳定不闪跳
	var n := (9 if phase >= 2 else 6) + int(round(_surge * 5.0))
	for i in n:
		var seed := float(i) * 0.6180339
		var spd := 0.26 + 0.07 * float(i % 4)
		var u := fmod(_t * spd + seed, 1.0)
		var ang := seed * TAU * 5.0 + sin(_t * 0.85 + float(i) * 1.7) * 0.55
		var rr := 62.0 + float(i % 5) * 21.0
		var px := cos(ang) * rr + sin(u * 3.0 + seed * 9.0) * 8.0
		var py := sin(ang) * rr * 0.52 - u * 128.0 * (1.0 + _surge * 0.45)
		var fade := sin(clampf(u, 0.0, 1.0) * PI)
		var rad := 2.2 + 1.5 * float(i % 3)
		var col_e := ember.lerp(hot, 0.35 + 0.4 * float(i % 2))
		gl.draw_circle(Vector2(px, py), rad, Color(col_e.r, col_e.g, col_e.b, 0.72 * fade * k))
		if i % 3 == 0:
			# 每三颗拖一小截上飘尾迹，读作"火星往上窜"
			gl.draw_line(Vector2(px, py), Vector2(px - sin(_t * 2.1 + seed) * 3.0, py + 11.0 + 7.0 * fade),
				Color(col_e.r, col_e.g, col_e.b, 0.34 * fade * k), 1.5, true)

	# 3) 胸口/脚底的呼吸暖光：随呼吸起伏，让人一眼看出"这尊石像还烫着"
	var pulse := 0.55 + 0.45 * sin(_t * 2.2)
	gl.draw_set_transform(Vector2(0.0, -4.0), 0.0, Vector2(1.0, 0.52))
	gl.draw_texture_rect(SkillFx._dot_tex(), Rect2(-200.0 * s, -200.0 * s, 400.0 * s, 400.0 * s), false,
		Color(ember.r, ember.g, ember.b, 0.10 * k * boost * (0.7 + 0.3 * pulse)))
	gl.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
