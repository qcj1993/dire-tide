class_name DmgText
extends Node2D
## 飘伤害字。命中反馈链的最后一环：闪白 → 击退 → 飘字。
##
## 为什么不用 Label：Label 要建 theme、要尺寸、每帧改 position 还会触发重排。
## 一个 Node2D + draw_string 最轻，也不会有布局抖动。

const LIFE := 0.72
const RISE := 42.0

var _amount := 0
var _crit := false
var _t := 0.0
var _drift := 0.0
var _color := Color(1.0, 0.88, 0.62)
var _label := ""              # 非空时显示文字而非数字（连携提示用）
var _life := LIFE

## 最近 0.3 秒内落过字的位置。AOE 一次打中 6 个怪时，6 个数字会精确叠在
## 同一像素上变成一团黄斑——读不出数值，也看不出打了几次。
## 这里做"落点排队"：和前一秒内的字挤在一起就沿黄金角挪开一点。
static var _recent: Array = []
const _CLASH_R := 40.0
const _CLASH_T := 300
## 同屏飘字上限：AOE 清场 + 跳跳糖溅射时一秒能冒出二三十个数字，
## 每个都是独立 Node2D 在 _process + queue_redraw。封顶 24 个，
## 超出的伤害数字直接丢（逻辑伤害不受影响），连携提示字宽限到 28。
const MAX_LIVE := 24
static var _live := 0
static var _skipped := 0


static func reset_stats() -> void:
	_skipped = 0


static func stats() -> Dictionary:
	return {"live": _live, "max_live": MAX_LIVE, "skipped": _skipped}


static func _on_exit() -> void:
	_live = maxi(0, _live - 1)


static func _spawn_pos(pos: Vector2) -> Vector2:
	var now := Time.get_ticks_msec()
	var clash := 0
	var keep: Array = []
	for r: Dictionary in _recent:
		if now - int(r["t"]) > _CLASH_T:
			continue
		keep.append(r)
		if pos.distance_to(r["p"]) < _CLASH_R:
			clash += 1
	_recent = keep
	if clash > 0:
		# 黄金角：连续叠字会绕成扇形，不会全挤在同一条竖线上。
		# 半径封顶 4 层——AOE 一次打 8 个怪时，字不能散到主角找不到自己。
		var a := -PI * 0.5 + float(clash) * 2.399
		pos += Vector2(cos(a), sin(a) * 0.55) * (16.0 + 6.0 * float(mini(clash, 4)))
	_recent.append({"p": pos, "t": now})
	return pos


static func pop(parent: Node, pos: Vector2, amount: int, crit: bool = false,
		tint: Color = Color(0, 0, 0, 0)) -> Node2D:
	if _live >= MAX_LIVE:
		_skipped += 1
		return null
	var n := DmgText.new()
	n._amount = amount
	n._crit = crit
	n._drift = randf_range(-14.0, 14.0)
	if tint.a > 0.0:
		n._color = tint
	n.z_index = 120
	parent.add_child(n)
	n.global_position = _spawn_pos(pos)
	_live += 1
	n.tree_exiting.connect(_on_exit)
	return n


## 连携提示文字（如"焦糖脆裂"）。比数字大一档、停留久一点，才压得住同屏的伤害字。
static func label(parent: Node, pos: Vector2, text: String, tint: Color) -> Node2D:
	if _live >= MAX_LIVE + 4:
		_skipped += 1
		return null
	var n := DmgText.new()
	n._label = text
	n._color = tint
	n._life = 1.05
	n._drift = randf_range(-6.0, 6.0)
	n.z_index = 121
	parent.add_child(n)
	n.global_position = _spawn_pos(pos)
	_live += 1
	n.tree_exiting.connect(_on_exit)
	return n


func _process(delta: float) -> void:
	_t += delta
	if _t >= _life:
		queue_free()
		return
	position.y -= RISE * delta
	position.x += _drift * delta * 0.35
	queue_redraw()


func _draw() -> void:
	var k := _t / _life
	# 前 18% 上浮冲一下（有弹性的字才不会像浮标）
	var pop := 1.0 + 0.32 * maxf(0.0, 0.18 - k) / 0.18
	var a := 1.0
	if k > 0.55:
		a = 1.0 - (k - 0.55) / 0.45
	# 原来 22/17 再乘 1.55 的弹跳，数字能长到 34px——主角才 118px 高，
	# 一整片 96、96、26 直接把角色埋了。缩到 18/14，弹跳也收一半。
	var size := int((18.0 if _crit else 14.0) * pop)
	var col := _color
	if _crit:
		col = Color(1.0, 0.72, 0.30)
	col.a = clampf(a, 0.0, 1.0)
	var f := ThemeDB.fallback_font
	var txt := _label if not _label.is_empty() else str(_amount)
	if not _label.is_empty():
		# 连携字固定 24px 再乘弹跳：它比伤害数字大、停留久，是这一下的视觉焦点
		size = int(24.0 * pop)
	# 文字提示用亮色但不要描边盖过本体：连携字压在伤害字上方，描边仍要有
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	# 描边：暗场里必须有，否则数字糊在背景上
	var shadow := Color(0.02, 0.01, 0.01, col.a * 0.9)
	draw_string(f, Vector2(-w * 0.5 + 1.6, 1.6), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, shadow)
	draw_string(f, Vector2(-w * 0.5 - 1.6, 1.6), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, shadow)
	draw_string(f, Vector2(-w * 0.5, 0.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
