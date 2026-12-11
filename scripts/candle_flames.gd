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


func _ready() -> void:
	# 火是发光体，走加色混合：叠在暗桌布上是"亮起来"，而不是"盖一层黄"
	_mat = CanvasItemMaterial.new()
	_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = _mat
	z_index = 2


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	for i in spots.size():
		var p: Vector2 = spots[i]
		var ph := float(i) * 1.73
		# 两条不整除的周期：0.82 是"常态"，剩下的是扰动
		var k := 0.86 + 0.14 * sin(_t * 6.1 + ph) + 0.07 * sin(_t * 11.7 + ph * 2.3)
		var sway := sin(_t * 3.4 + ph * 1.9) * 1.8

		# 外层光晕：三层圆，半径递增、亮度递减（加色混合下这就是柔光）
		for g in 3:
			var gr := 9.0 + 7.0 * float(g)
			var ga := 0.055 * k / float(g + 1)
			draw_circle(p + Vector2(sway * 0.4, -4.0), gr, Color(1.0, 0.62, 0.24, ga))

		# 焰身：底宽顶尖的水滴，高度随 k 抖动
		var h := 11.5 * k
		var w := 3.4 * (1.0 + 0.10 * sin(_t * 8.9 + ph))
		var flame := PackedVector2Array([
			p + Vector2(-w, 0.0),
			p + Vector2(-w * 0.72, -h * 0.55),
			p + Vector2(sway * 0.9, -h),
			p + Vector2(w * 0.72, -h * 0.55),
			p + Vector2(w, 0.0),
		])
		draw_colored_polygon(flame, Color(1.0, 0.66, 0.18, 0.55 * k))

		# 内焰：偏白，只占下半段，火才有"中心温度"
		var core := PackedVector2Array([
			p + Vector2(-w * 0.44, 0.0),
			p + Vector2(0.0 + sway * 0.5, -h * 0.62),
			p + Vector2(w * 0.44, 0.0),
		])
		draw_colored_polygon(core, Color(1.0, 0.95, 0.78, 0.72 * k))

		# 芯子底部的一点冷蓝：真实火焰的根部是蓝的，有它才不像一个橙色三角
		draw_circle(p + Vector2(0, -1.6), 1.9, Color(0.42, 0.62, 1.0, 0.30 * k))
