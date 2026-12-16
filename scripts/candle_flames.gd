extends Node2D
## 烛火层 —— 宴席上唯一会动的东西。
##
## 为什么单独一层：火焰必须跳动，不能烘进静态贴图。
## 但也不能一支蜡烛一个节点（12 支 = 12 个 draw call + 12 份 process）。
## 折中：所有火苗在同一个 Node2D 里一次画完，整层用加色混合。
##
## 跳动的做法：不是"随机闪烁"，是两条不同频率的正弦叠加。
## 纯随机会让火变成坏掉的日光灯；两个不整除的周期叠起来才有"被风扰动"的连续感。

var spots: Array = []          # 蜡烛芯的世界坐标
var _t := 0.0
var _mat: CanvasItemMaterial
## 场地联动：Boss 换阶段 / 重击命中时火苗集体一窜，焰色往琥珀或赤红偏一档。
## 平时保持暖橙，只有 Boss 状态变化才改 _tint_to，不会和技能预警抢色。
var _flare := 0.0
var _tint := Color(1.0, 0.64, 0.18)
var _tint_to := Color(1.0, 0.64, 0.18)


## 推一把火势：amount 0~1 越多窜得越高，col 为偏转后的焰色。
func flare(amount: float, col: Color = Color(1.0, 0.64, 0.18)) -> void:
	_flare = maxf(_flare, amount)
	_tint_to = col


func _ready() -> void:
	# 火是发光体，走加色混合：叠在暗桌布上是"亮起来"，而不是"盖一层黄"
	_mat = CanvasItemMaterial.new()
	_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = _mat
	z_index = 2


func _process(delta: float) -> void:
	_t += delta
	_flare = maxf(0.0, _flare - delta * 0.85)
	_tint = _tint.lerp(_tint_to, clampf(delta * 2.2, 0.0, 1.0))
	queue_redraw()


func _draw() -> void:
	var fl := _flare
	var tc := _tint
	for i in spots.size():
		var p: Vector2 = spots[i]
		var ph := float(i) * 1.73
		# 两条不整除的周期：0.82 是"常态"，剩下的是扰动
		var k := 0.86 + 0.14 * sin(_t * 6.1 + ph) + 0.07 * sin(_t * 11.7 + ph * 2.3)
		var sway := sin(_t * 3.4 + ph * 1.9) * 1.8
		var kk := k * (1.0 + fl * 1.5)

		# 爆燃时每支蜡烛在桌面/桌布上砸一圈暖池：12 支一起亮，全场"嗡"地一颤
		if fl > 0.03:
			draw_circle(p + Vector2(0, 2.0), 20.0 + fl * 26.0, Color(tc.r, tc.g, tc.b, 0.085 * fl))

		# 外层光晕：三层圆，半径递增、亮度递减（加色混合下这就是柔光）
		for g in 3:
			var gr := 9.0 + 7.0 * float(g) + fl * 12.0
			var ga := 0.055 * kk / float(g + 1)
			draw_circle(p + Vector2(sway * 0.4, -4.0), gr, Color(tc.r, tc.g, tc.b, ga))

		# 焰身：底宽顶尖的水滴，高度随 k 抖动
		var h := 11.5 * k * (1.0 + fl * 0.5)
		var w := 3.4 * (1.0 + 0.10 * sin(_t * 8.9 + ph)) * (1.0 + fl * 0.18)
		var flame := PackedVector2Array([
			p + Vector2(-w, 0.0),
			p + Vector2(-w * 0.72, -h * 0.55),
			p + Vector2(sway * 0.9, -h),
			p + Vector2(w * 0.72, -h * 0.55),
			p + Vector2(w, 0.0),
		])
		draw_colored_polygon(flame, Color(tc.r, tc.g, tc.b, 0.55 * kk))

		# 内焰：偏白，只占下半段，火才有"中心温度"。爆燃时内焰也向焰色靠一点
		var core := PackedVector2Array([
			p + Vector2(-w * 0.44, 0.0),
			p + Vector2(0.0 + sway * 0.5, -h * 0.62),
			p + Vector2(w * 0.44, 0.0),
		])
		draw_colored_polygon(core, Color(1.0, 0.95 - fl * 0.10, 0.78 - fl * 0.16, 0.72 * kk))

		# 芯子底部的一点冷蓝：真实火焰的根部是蓝的，有它才不像一个橙色三角
		draw_circle(p + Vector2(0, -1.6), 1.9, Color(0.42, 0.62, 1.0, 0.30 * k * (1.0 - fl * 0.4)))
