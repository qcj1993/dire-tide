class_name Hud
extends CanvasLayer
## iOS 触屏 HUD —— 单文件，零外部资源，全程序化绘制。
##
## 【为什么不用 _gui_input】
## 本地模型那版是在每个 Control 上挂 _gui_input，问题是：
##   1) Control 只能收到落在自己矩形内的触摸，"按左半屏任意位置底环跟手"收不到事件；
##   2) Godot 的 GUI 只维护一个 drag 焦点，摇杆和技能键同时按会互相抢。
## 所以这里改成：整层只做一个 `_input()` 分发器，按 event.index 认人。
## 摇杆记 _joy_index，技能键记 _btn_touch[idx]，互不干扰 —— 这才是多点触控该有的样子。
##
## 【画风】
## 深棕亚光底 + 琥珀描边，血量用朱红，Boss 用暗赤。没有任何灰色占位块。

signal move_dir(v: Vector2)      # 已归一化，长度 0~1 表示推杆幅度
signal skill_pressed(idx: int)   # 0=普攻 1..3=技能
signal item_buy(id: String)      # 点了商店里某件装备
signal pause_pressed             # 点了暂停键
signal resume_pressed            # 暂停遮罩上点了"继续"
signal hero_pick(id: String)      # 选人界面点了某张英雄卡（实时预览）
signal start_pressed(id: String)  # 选人界面点了「开始守夜」

# ---- 布局（按实际视口重算，不写死 1280） ----
var _w := 1280.0
var _h := 720.0
var _joy_home := Vector2.ZERO
var _joy_base_r := 92.0
var _joy_knob_r := 40.0
var _zone_w := 600.0             # 左半屏多大范围算摇杆区
var _btn_centers: Array[Vector2] = []
# 安全区（刘海/圆角/底部横条）。只有真机才用，桌面上全是 0，不影响布局
var _pad_l := 0.0
var _pad_t := 0.0
var _pad_r := 0.0
var _pad_b := 0.0
var _btn_radii: Array[float] = []

# ---- 输入状态 ----
var _joy_index := -2             # -2 = 没有手指；-1 = 鼠标
var _joy_center := Vector2.ZERO
var _joy_vec := Vector2.ZERO
var _btn_touch := {}             # 触控 index -> 按钮 idx
var _btn_down := {}              # 按钮 idx -> true
var _restarting := false         # 「再来一局」已经提交重开：同帧后续点击一律作废

## 「再来一局」重开后的触控静默窗（跨场景 reload 共享）。
## 快速双击结算按钮时，第二下会落进新场景——按钮左半正好在起杆区，
## 不拦的话主角会自己走。重开前挂起，新 HUD _ready 时再起算。
const RESTART_TOUCH_GUARD_MS := 300
static var _restart_guard_until_ms := 0
static var _restart_guard_pending := false
static var _resume_after_restart := false   # 「再来一局」：下一局直接开打（沿用上次英雄），别再回选人
static var _restart_to_menu := false         # 暂停页「返回选人」：重开后回到选人界面

# ---- 英雄 / 图鉴 / 菜单状态 ----
var _menu_open := false
var _menu_sel := "sugar"          # 选人界面当前高亮的英雄
var _codex_open := false          # 招式说明（可从选人界面或暂停页打开）
var _hero_id := "sugar"           # 当前英雄（画血条/按钮配色时同步）
var _menu_layer: Control
var _codex_layer: Control
var _menu_cards: Array[Rect2] = []
var _menu_start_btn := Rect2()
var _menu_codex_btn := Rect2()
var _codex_panel := Rect2()
var _codex_close_btn := Rect2()
var _pause_codex_btn := Rect2()
var _pause_menu_btn := Rect2()
var _menu_card_s := 1.0
var _menu_title_y := 0.0
var _menu_tick := 0.0
var _hero_tex_cache := {}
## 设置类按钮（暂停/静音/糖铺）是按下即触发，卡顿时连点两下会把开关立刻翻回去：
## 双击暂停键=刚暂停就恢复、双击静音=等于没点、双击糖铺=闪开又关。同键 260ms 内去抖。
const SETTINGS_TAP_GUARD_MS := 260
var _tap_ms := {"pause": -100000, "mute": -100000, "shop": -100000}

# 技能键图标：原创手绘图标贴图（assets/icons/），顺序与 _btn_centers 一致
# （0=普攻 1=糖霜新星 2=糖玻璃盾 3=焦糖陨石）。贴图缺失时自动退回程序化线稿。
const SKILL_ICON_PATHS := [
	"res://assets/icons/skill_attack.png",
	"res://assets/icons/skill_nova.png",
	"res://assets/icons/skill_shield.png",
	"res://assets/icons/skill_stone.png",
]
static var _skill_icons: Array[Texture2D] = []

# ---- 数值 ----
var _hp := 1.0
var _hp_max := 1.0
var _boss_hp := 0.0
var _boss_max := 0.0
var _cd: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _flash := 0.0
var _candy := 0
var _vat := 0.0
var _banner := 0.0
var _banner_txt := ""

# ---- 糖铺（装备商店） ----
var _shop_open := false
var _shop_btn_c := Vector2.ZERO
var _shop_btn_r := 26.0
var _mute_btn_c := Vector2.ZERO
var _mute_btn_r := 20.0
var _pause_btn_c := Vector2.ZERO
var _pause_btn_r := 20.0
var _paused_ui := false          # 手动暂停：遮罩开着时只认"继续"
var _muted := false
var _shop_panel := Rect2()
var _shop_cards: Array[Rect2] = []
var _slot_rects: Array[Rect2] = []
var _shop_title_y := 0.0
var _gear: Array = []
var _gear_stats := {}
var _boss_rage := false
var _boss_phase2 := false
var _rage_t := 0.0
var _phase_flash := 0.0          # 跨过阶段刻线时的一下高亮（1→0 衰减）
var _phase_flash_kind := 0       # 1=二阶段 2=狂暴

# ---- 局内进度 / 结算 ----
var _tier := 1
var _lives := 3
var _elapsed := 0.0
var _result := 0                 # 0=进行中 1=胜 2=负
var _res_stats: Dictionary = {}
var _res_btn := Rect2()
var _res_t := 0.0                # 结算面板入场动画进度 0→1

# ---- 视觉层 ----
var _joy_layer: Control
var _btn_layer: Control
var _hp_layer: Control
var _boss_layer: Control
var _shop_layer: Control
var _result_layer: Control
var _hint_layer: Control
var _pause_layer: Control
var _flash_rect: TextureRect

# ---- 新手提示 ----
var _hint_txt := ""
var _hint_age := 0.0
var _hint_dur := 0.0

const C_PANEL := Color(0.075, 0.065, 0.052, 0.74)
const C_EDGE := Color(0.85, 0.68, 0.36, 0.92)

## 右上角设置键的最小热区半径（按短边比例）。
## 0.059 × 720 = 42.5u；最矮的常见 iPhone（SE 横屏 375pt 高）折算 44.3pt，
## iPhone 15（393pt）是 46.4pt。44pt 是 iOS 的最小可点尺寸，取最保守的那台。
const SETTINGS_HIT_R := 0.059

## 糖铺卡片：两列 × 三行（6 件装备正好铺满）。
## 单列 6 行时在 iPhone SE 横屏上一张卡只有 43u≈22pt 高、中心距 48u≈25pt，
## 相邻两件挨得太近，手指一歪就点错下一件——买错装备是直接丢糖。
## 两列后每张卡 86u≈44.8pt 高、整条触控带 96u≈50pt，到 iOS 44pt 下限。
const SHOP_COLS := 2
const SHOP_CARD_H := 86.0
const SHOP_GAP := 10.0
const SHOP_PANEL_MAX_W := 470.0
const C_EDGE_DIM := Color(0.55, 0.44, 0.24, 0.70)
const C_HP := Color(0.80, 0.17, 0.14, 1.0)
const C_HP_HI := Color(1.0, 0.36, 0.24, 1.0)
const C_HP_LOW := Color(0.62, 0.10, 0.10, 1.0)
const C_BOSS := Color(0.72, 0.10, 0.12, 1.0)
const C_TEXT := Color(0.94, 0.89, 0.78, 1.0)
const C_WARM := Color(1.0, 0.82, 0.48, 1.0)


func _ready() -> void:
	layer = 10
	# 重开场景的话，静默窗从新局真正可见时才开始算（加载耗时不算在里面）
	if Hud._restart_guard_pending:
		Hud._restart_guard_pending = false
		Hud._restart_guard_until_ms = Time.get_ticks_msec() + RESTART_TOUCH_GUARD_MS
	# 暂停时整棵树是冻住的，HUD 必须自己还能收到触摸，否则"继续"按不动。
	# 手动暂停键就是靠这一行才成立的。
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 静音偏好由 Sfx 在启动时从 user:// 恢复，喇叭图标必须跟它同步，
	# 否则"没声音但图标显示有声"，玩家会反复去点那个按钮。
	_muted = Sfx.muted
	_layout()

	_flash_rect = TextureRect.new()
	_flash_rect.texture = _vignette_tex()
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_flash_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_rect.modulate = Color(1, 1, 1, 0)
	add_child(_flash_rect)

	_joy_layer = _add_layer()
	_joy_layer.draw.connect(_draw_joy)
	_btn_layer = _add_layer()
	_btn_layer.draw.connect(_draw_buttons)
	_boss_layer = _add_layer()
	_boss_layer.draw.connect(_draw_boss)
	_hp_layer = _add_layer()
	_hp_layer.draw.connect(_draw_hp)
	# 糖铺画在最上层：它盖住技能键时必须能接到点击，否则点卡片会顺手放技能
	_shop_layer = _add_layer()
	_shop_layer.draw.connect(_draw_shop)
	# 提示条夹在技能层之上、结算层之下：它不该被手指挡住，也不该盖住结算卡。
	# 注意 add_child 顺序就是绘制顺序，所以它必须先于 result_layer 建。
	_hint_layer = _add_layer()
	_hint_layer.draw.connect(_draw_hint)
	# 暂停遮罩压在提示条之上、结算卡之下：结算卡是终局，暂停不该盖住它。
	_pause_layer = _add_layer()
	_pause_layer.draw.connect(_draw_pause)
	# 结算卡必须压在所有层之上（含商店），否则赢了还能看见技能键在闪
	_result_layer = _add_layer()
	_result_layer.draw.connect(_draw_result)
	# 选人 / 图鉴压在结算与暂停之上：开局先选英雄，暂停里也能翻招式说明
	_menu_layer = _add_layer()
	_menu_layer.draw.connect(_draw_menu)
	_codex_layer = _add_layer()
	_codex_layer.draw.connect(_draw_codex)

	# CanvasLayer 收不到 NOTIFICATION_RESIZED，用 viewport 的 size_changed
	var vp := get_viewport()
	if vp != null:
		vp.size_changed.connect(_layout)
	print("[HUD] ", _w, "x", _h, " joy=", _joy_home, " btns=", _btn_centers.size())


func _read_safe_area() -> void:
	# 桌面端 get_display_safe_area() 会返回"去掉任务栏的屏幕"，套进布局会错位，
	# 所以只在 iOS 上采信它。
	if OS.get_name() != "iOS":
		_pad_l = 0.0
		_pad_t = 0.0
		_pad_r = 0.0
		_pad_b = 0.0
		# 验收用：桌面强制模拟横屏刘海（--fakesafe=左,右 逻辑像素），
		# 用来截图核查 HUD 避让与后期暗角对齐；正常启动没有这个参数。
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--fakesafe="):
				var fs := a.substr(11).split(",")
				if fs.size() >= 2:
					_pad_l = float(fs[0])
					_pad_r = float(fs[1])
		return
	var win := DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0:
		return
	var area := DisplayServer.get_display_safe_area()
	var kx := _w / float(win.x)
	var ky := _h / float(win.y)
	_pad_l = maxf(0.0, float(area.position.x) * kx)
	_pad_t = maxf(0.0, float(area.position.y) * ky)
	_pad_r = maxf(0.0, _w - float(area.position.x + area.size.x) * kx)
	_pad_b = maxf(0.0, _h - float(area.position.y + area.size.y) * ky)
	# 横屏时刘海那一侧的 inset 会很大，留一点呼吸位
	_pad_l += 4.0 if _pad_l > 1.0 else 0.0
	_pad_r += 4.0 if _pad_r > 1.0 else 0.0
	_pad_b += 6.0 if _pad_b > 1.0 else 0.0
	_pad_t += 2.0 if _pad_t > 1.0 else 0.0


## 安全区在当前视口里的 UV 内缩（左/上/右/下），给屏幕后期（暗角）对齐安全区用。
func safe_insets_uv() -> Vector4:
	if _w <= 1.0 or _h <= 1.0:
		return Vector4.ZERO
	return Vector4(_pad_l / _w, _pad_t / _h, _pad_r / _w, _pad_b / _h)


func _add_layer() -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


## UI 基准尺寸（近似"短边"）。摇杆/技能键的直径都按它算。
## 纯 min(w,h) 在 4:3 平板上会让操作区占到 1/3 屏宽，所以用
## "16:9 时的短边" 作为上限：宽屏不受影响，竖长屏被收回来。
func _ui_scale() -> float:
	return minf(minf(_w, _h), _w * 0.5625 * 1.12)


func _layout() -> void:
	var vp := get_viewport()
	var sz := Vector2(_w, _h)
	if vp != null:
		var vs := vp.get_visible_rect().size
		if vs.x > 1.0 and vs.y > 1.0:
			sz = vs
	_layout_size(sz)


## 按给定逻辑视口尺寸重排（_layout 读 viewport 后调它；--touchprobe 也直接调它
## 来模拟横竖屏旋转，不用真去改窗口分辨率）。
func _layout_size(sz: Vector2) -> void:
	var changed := not is_equal_approx(sz.x, _w) or not is_equal_approx(sz.y, _h)
	if sz.x > 1.0 and sz.y > 1.0:
		_w = sz.x
		_h = sz.y
	var m := _ui_scale()

	_read_safe_area()
	_layout_result()
	_layout_menu()
	_joy_base_r = m * 0.128
	_joy_knob_r = _joy_base_r * 0.38
	_joy_home = Vector2(_pad_l + _w * 0.155, _h - _pad_b - _h * 0.225)
	_zone_w = _w * 0.46

	# 右下：普攻最大，三技能沿 145/180/215 度往左上散开
	var r_main := m * 0.075
	var r_skill := m * 0.056
	var main_c := Vector2(_w - _pad_r - _w * 0.155, _h - _pad_b - _h * 0.255)
	_btn_centers = [main_c]
	_btn_radii = [r_main]
	var d := r_main + r_skill + m * 0.022
	# 注意 y 轴向下：要用 -sin 才是"往上"
	for a: float in [145.0, 180.0, 215.0]:
		var rad := deg_to_rad(a)
		_btn_centers.append(main_c + Vector2(cos(rad), -sin(rad)) * d)
		_btn_radii.append(r_skill)

	_layout_shop()

	if _joy_layer != null:
		# 旋转/分屏/窗口尺寸变化会换坐标空间：iOS 此时不保证给每根手指补 touch-up，
		# 手指状态若原样留下，换完方向角色会自己走、技能键卡在按下态。
		# 放在布局算完之后清，release_all_touches 才能把底环归到新的 _joy_home。
		if changed:
			release_all_touches()
		_joy_layer.queue_redraw()
		_btn_layer.queue_redraw()
		_shop_layer.queue_redraw()


func _layout_shop() -> void:
	var m := _ui_scale()
	_shop_btn_r = maxf(m * 0.0385, 22.0)
	# 右上角，Boss 血条下方。Boss 条只占顶部中间 520px，和它不打架。
	_shop_btn_c = Vector2(_w - _pad_r - _shop_btn_r - 16.0, _pad_t + _shop_btn_r + 44.0)
	# 静音键挂在糖罐左边，比它小一圈：它是"设置"，不该和主操作抢同等视觉重量
	_mute_btn_r = _shop_btn_r * 0.80
	# 间距从 9 提到 13：热区放大到 44pt 后，挨太近会让"最近中心"的边界挤在
	# 两个图标之间，手指落在正中时谁都不像。留一点空，归属就干净。
	var sep := 13.0
	_mute_btn_c = Vector2(_shop_btn_c.x - _shop_btn_r - _mute_btn_r - sep, _shop_btn_c.y)
	# 暂停键再往左一格，和静音同尺寸。三个设置类按钮排成一行，都不碰操作区。
	_pause_btn_r = _mute_btn_r
	_pause_btn_c = Vector2(_mute_btn_c.x - _mute_btn_r - _pause_btn_r - sep, _shop_btn_c.y)

	# 面板必须止步于技能键上方：右下三个技能键是常驻操作区，
	# 商店把它们盖住的话，玩家每次买东西都得先关面板才能打，手感直接断掉。
	# 两列布局比单列矮一截（356u vs 366u），面板底自然落在技能键热区上方；
	# 窗口极矮时仍由下面的 max_bottom 兜底。
	var pw := minf(_w * 0.42, SHOP_PANEL_MAX_W)
	var px := _w - _pad_r - 12.0 - pw
	var rows := int(ceil(float(Items.ORDER.size()) / float(SHOP_COLS)))
	var head_h := 20.0 + 8.0 + 30.0 + 10.0
	var ph := head_h + float(rows) * SHOP_CARD_H + float(rows - 1) * SHOP_GAP + 10.0

	var py := _shop_btn_c.y + _shop_btn_r + 8.0
	var max_bottom := _h - _pad_b - 10.0
	if py + ph > max_bottom:
		py = maxf(_pad_t + 6.0, max_bottom - ph)
	_shop_panel = Rect2(px, py, pw, ph)
	_shop_title_y = py + 19.0

	# 已购格：一排 6 个
	_slot_rects.clear()
	var sw := 30.0
	var sx := px + 12.0
	var sy := _shop_title_y + 10.0
	for i in Items.MAX_SLOTS:
		_slot_rects.append(Rect2(sx + float(i) * (sw + 5.0), sy, sw, sw))

	# 六张卡片：按行铺，先左后右，_shop_cards[i] 仍对应 Items.ORDER[i]
	_shop_cards.clear()
	var cy := sy + sw + 10.0
	var cw := (pw - 24.0 - float(SHOP_COLS - 1) * SHOP_GAP) / float(SHOP_COLS)
	for i in Items.ORDER.size():
		var col := i % SHOP_COLS
		var row := int(i / SHOP_COLS)
		_shop_cards.append(Rect2(
			px + 12.0 + float(col) * (cw + SHOP_GAP),
			cy + float(row) * (SHOP_CARD_H + SHOP_GAP),
			cw, SHOP_CARD_H))


# ---------------------------------------------------------------- 输入分发
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# 桌面验证用：鼠标当第 -1 号手指
		if event.pressed:
			_press(-1, event.position)
		else:
			_release(-1)
	elif event is InputEventMouseMotion and _joy_index == -1:
		_drag(-1, event.position)


## 右上角三个"设置"键的命中仲裁（暂停 / 静音 / 糖铺）。
##
## 画出来的圆在 iPhone 横屏上只有 22~30pt 直径。按"视觉半径 ×1.35"收指，
## 实际可点直径约 30pt，远低于 44pt 的最小可点尺寸——玩家会连点三次才静音成功。
## 但热区放大后三个热区必然互相重叠，继续"先判暂停、再判静音、最后糖铺"
## 就会出现"点静音却暂停"。所以重叠处按**最近中心**归属（Voronoi）：
## 谁离手指近就打谁，和人的直觉一致。
## 44pt 换算成逻辑单位后的热区半径。短边越小的机器，换算值越大；
## 按最保守的 iPhone SE（375pt 高）取，大屏只会更宽松。
func settings_hit_floor() -> float:
	return _ui_scale() * SETTINGS_HIT_R


func settings_hit(pos: Vector2) -> String:
	var floor_r := settings_hit_floor()
	var best := ""
	var best_k := INF
	var cand := [
		["pause", _pause_btn_c, _pause_btn_r],
		["mute", _mute_btn_c, _mute_btn_r],
		["shop", _shop_btn_c, _shop_btn_r],
	]
	for it: Array in cand:
		var c: Vector2 = it[1]
		var hr := maxf(float(it[2]) * 1.4, floor_r)
		var d := pos.distance_to(c)
		if d <= hr and d / hr < best_k:
			best_k = d / hr
			best = String(it[0])
	return best


## 商店卡片命中（返回 Items.ORDER 下标，-1 表示没点中）。
## 每张卡把外侧间距对半分给相邻两张：卡片之间那 10u 的缝也是可点的，
## 不会"按在缝里没反应"；分界正好落在两张卡中线，点错也是离得近的那张。
func shop_hit(pos: Vector2) -> int:
	if not _shop_panel.has_point(pos):
		return -1
	for k in _shop_cards.size():
		var rc: Rect2 = _shop_cards[k]
		if rc.grow(SHOP_GAP * 0.5).has_point(pos):
			return k
	return -1


## 设置键同键去抖（见 SETTINGS_TAP_GUARD_MS）。返回 true = 这次按下是连续重复，吞掉。
func _tap_blocked(action: String) -> bool:
	var now := Time.get_ticks_msec()
	if now - int(_tap_ms.get(action, -100000)) < SETTINGS_TAP_GUARD_MS:
		return true
	_tap_ms[action] = now
	return false


func _press(idx: int, pos: Vector2) -> void:
	# 重开已提交（同帧的第二根手指 / 重复事件）：不能再走结算按钮，
	# 也不能掉进普通操作逻辑。
	if _restarting:
		return
	# 刚重开的新局静默窗：双击「再来一局」的第二下不能变成起杆/技能。
	if Time.get_ticks_msec() < _restart_guard_until_ms:
		return
	# 招式说明盖在最上面：开着时只认「知道了」，其他点击全部吃掉
	if _codex_open:
		if _codex_close_btn.has_point(pos):
			_codex_open = false
			_codex_layer.queue_redraw()
			_menu_layer.queue_redraw()
			Sfx.play("buy", -8.0, 0.9)
		return
	# 选人界面：只认英雄卡 / 技能说明 / 开始守夜
	if _menu_open:
		_press_menu(pos)
		return
	# 暂停遮罩开着时，整屏只认"继续"。这一条必须在最前面：
	# 遮罩下面就是技能键和摇杆，漏一个过去就是"暂停了还在放大招"。
	if _paused_ui:
		# 暂停页上的两个按钮：先于"点任意处继续"，否则永远点不开
		if _pause_codex_btn.has_point(pos):
			Sfx.play("buy", -8.0, 0.95)
			open_codex(true)
			return
		if _pause_menu_btn.has_point(pos):
			_return_to_menu()
			return
		# 暂停键本身在 260ms 内的重复点击不当"继续"：双击暂停键不该刚停就弹回来。
		# 点别的位置立刻恢复，不受影响。
		if settings_hit(pos) == "pause" \
				and Time.get_ticks_msec() - int(_tap_ms.get("pause", -100000)) < SETTINGS_TAP_GUARD_MS:
			return
		resume_pressed.emit()
		return
	# 结算卡开着就只认那一个按钮，其他一律吃掉。
	# 不能只"忽略"——手指落在技能键上仍会触发放技能，赢了还在打空气。
	if _result != 0:
		if _res_t > 0.99 and _result_btn_rect().has_point(pos):
			_restart()
		return
	# 暂停键排在所有操作之前：它和摇杆/技能键都不重叠，任何时候都能按到。
	# 三个设置键的命中用最近中心仲裁，见 settings_hit()。
	var hit := settings_hit(pos)
	if hit == "pause":
		if _tap_blocked("pause"):
			return
		pause_pressed.emit()
		return
	# 静音键永远最优先：它在最右上角，和任何操作区都不重叠，
	# 必须保证"任何时候一按就能静音"——包括商店开着的时候。
	if hit == "mute":
		if _tap_blocked("mute"):
			return
		_muted = not _muted
		Sfx.set_muted(_muted)
		_shop_layer.queue_redraw()
		return
	# 糖铺按钮永远优先：它在右上角，和摇杆、技能键都不重叠
	if hit == "shop":
		if _tap_blocked("shop"):
			return
		open_shop(not _shop_open)
		return
	# 商店打开时接管整个屏幕。
	# 面板必然盖住右侧技能键（手机屏就这么大，挪不开），所以干脆让它"占屏"：
	# 开店期间摇杆和技能一律不响应，关掉立刻恢复。
	# 这比"半遮半掩"好 —— 后者点卡片时会顺手把大招放出去，是手游最恶心的 bug。
	if _shop_open:
		var k := shop_hit(pos)
		if k >= 0:
			var id := String(Items.ORDER[k])
			# 已购卡片不再发购买信号：手滑或双击点已买过的装备，不能有任何副作用
			if not _gear.has(id):
				item_buy.emit(id)
			_shop_layer.queue_redraw()
		return
	# 左手区：底环跟手（手游手感的关键，不能钉死在左下角）
	if pos.x <= _zone_w and _joy_index == -2:
		_joy_index = idx
		_joy_center = pos
		_joy_vec = Vector2.ZERO
		_joy_layer.queue_redraw()
		return
	for i in _btn_centers.size():
		if pos.distance_to(_btn_centers[i]) <= _btn_radii[i] * 1.18:
			# 同一个按钮已经被另一根手指按着：忽略，不重复触发技能，
			# 也不登记第二根手指——不然先松其中一根就把按下态弹起，
			# 另一根还压着但按钮已经"抬起"了。
			if _btn_down.get(i, false):
				return
			_btn_touch[idx] = i
			_btn_down[i] = true
			skill_pressed.emit(i)
			_btn_layer.queue_redraw()
			return


func _release(idx: int) -> void:
	if idx == _joy_index:
		_joy_index = -2
		_joy_center = _joy_home
		_joy_vec = Vector2.ZERO
		move_dir.emit(Vector2.ZERO)
		_joy_layer.queue_redraw()
	if _btn_touch.has(idx):
		var b: int = _btn_touch[idx]
		_btn_touch.erase(idx)
		_btn_down.erase(b)
		_btn_layer.queue_redraw()


func _drag(idx: int, pos: Vector2) -> void:
	if idx != _joy_index:
		return
	var v := pos - _joy_center
	var l := v.length()
	if l > _joy_base_r:
		v = v / l * _joy_base_r
		l = _joy_base_r
	_joy_vec = v
	move_dir.emit(v / _joy_base_r if _joy_base_r > 1.0 else Vector2.ZERO)
	_joy_layer.queue_redraw()


# ---------------------------------------------------------------- 对外
func set_hp(cur: float, max_hp: float) -> void:
	if not is_equal_approx(cur, _hp) or not is_equal_approx(max_hp, _hp_max):
		_hp = cur
		_hp_max = maxf(max_hp, 0.001)
		_hp_layer.queue_redraw()


func set_boss_hp(cur: float, max_hp: float) -> void:
	if not is_equal_approx(cur, _boss_hp) or not is_equal_approx(max_hp, _boss_max):
		_boss_hp = cur
		_boss_max = max_hp
		_boss_layer.queue_redraw()


func set_boss_phase2() -> void:
	_boss_phase2 = true
	_phase_flash = 1.0
	_phase_flash_kind = 1
	_boss_layer.queue_redraw()


func set_boss_enraged() -> void:
	_boss_rage = true
	_rage_t = 0.0
	_phase_flash = 1.0
	_phase_flash_kind = 2
	_boss_layer.queue_redraw()


func set_cooldown(idx: int, ratio: float) -> void:
	if idx < 0 or idx >= _cd.size():
		return
	var c := clampf(ratio, 0.0, 1.0)
	if absf(c - _cd[idx]) > 0.004:
		_cd[idx] = c
		_btn_layer.queue_redraw()


func set_candy(carried: int, vat_fill: float) -> void:
	if carried == _candy and is_equal_approx(vat_fill, _vat):
		return
	_candy = carried
	_vat = clampf(vat_fill, 0.0, 1.0)
	_hp_layer.queue_redraw()
	# 糖数变了要重画商店，否则"买不起"的灰态不会随着糖到手而亮起来
	if _shop_open:
		_shop_layer.queue_redraw()


func set_gear(owned: Array, stats: Dictionary) -> void:
	_gear = owned.duplicate()
	_gear_stats = stats.duplicate()
	_shop_layer.queue_redraw()


## 暂停 / 切后台时把"手指状态"全部清掉。
## 系统切后台不保证补发 touch-up：手指压在摇杆上切出去再回来，
## 摇杆会停在最后一个方向，一解冻主角就自己走 —— 玩家什么都没按。
func release_all_touches() -> void:
	var had_joy := _joy_index != -2
	_joy_index = -2
	_joy_center = _joy_home
	_joy_vec = Vector2.ZERO
	_btn_touch.clear()
	_btn_down.clear()
	if had_joy:
		move_dir.emit(Vector2.ZERO)
	if _joy_layer != null:
		_joy_layer.queue_redraw()
	if _btn_layer != null:
		_btn_layer.queue_redraw()


func open_shop(v: bool) -> void:
	_shop_open = v
	# 开店时把操作层压暗：既让出视觉焦点，也告诉玩家"现在打不了"
	_btn_layer.modulate = Color(1, 1, 1, 0.18) if v else Color(1, 1, 1, 1)
	_joy_layer.modulate = Color(1, 1, 1, 0.30) if v else Color(1, 1, 1, 1)
	# 摇杆状态一并清掉，不然关店后角色会自己往一个方向跑
	_joy_index = -2
	_joy_vec = Vector2.ZERO
	_joy_center = _joy_home
	move_dir.emit(Vector2.ZERO)
	_btn_touch.clear()
	_btn_down.clear()
	_btn_layer.queue_redraw()
	_joy_layer.queue_redraw()
	_shop_layer.queue_redraw()


func show_banner(text: String) -> void:
	_banner_txt = text
	_banner = 1.0
	_boss_layer.queue_redraw()
	var t := create_tween()
	t.tween_method(func(v: float) -> void:
		_banner = v
		_boss_layer.queue_redraw()
	, 1.0, 0.0, 3.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func feedback_hit(tint: Color = Color(1, 1, 1), strength: float = 0.85) -> void:
	_flash = 1.0
	var t := create_tween()
	t.tween_method(func(v: float) -> void:
		_flash = v
		_flash_rect.modulate = Color(tint.r, tint.g, tint.b, v * strength)
	, 1.0, 0.0, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func set_progress(tier: int, lives: int, elapsed: float) -> void:
	# 每帧都会被调用，所以只在真的变了才重绘，别把 60fps 变成 60 次全层重画
	if tier == _tier and lives == _lives and absf(elapsed - _elapsed) < 0.5:
		_elapsed = elapsed
		return
	_tier = tier
	_lives = lives
	_elapsed = elapsed
	_hp_layer.queue_redraw()


func show_result(win: bool, stats: Dictionary) -> void:
	_result = 1 if win else 2
	_res_stats = stats
	_res_t = 0.0
	open_shop(false)
	# 新手提示只在"还在打"的时候有意义。结算卡出来时底下还挂着
	# "拖动左半屏移动"这类话，读起来像没结束，也抢结算卡的注意力。
	_hint_txt = ""
	_hint_dur = 0.0
	_hint_layer.queue_redraw()
	_result_layer.queue_redraw()
	var t := create_tween()
	t.tween_method(func(v: float) -> void:
		_res_t = v
		_result_layer.queue_redraw()
	, 0.0, 1.0, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _restart() -> void:
	# 同帧双击/多指同时按「再来一局」只提交一次：reload 是延迟到帧末的，
	# 第二次调用会重复请求重开（还没换场景）。
	if _restarting:
		return
	_restarting = true
	Hud._restart_guard_pending = true
	Hud._resume_after_restart = true
	# 重开前必须把时间倍率拉回来：结算时的 0.35 倍慢动作如果漏了，
	# 下一局会一直像在糖浆里走路，而且没人会觉得是 bug、只会觉得"卡"
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()


# ---------------------------------------------------------------- 新手提示
## 第一次进场的玩家没有第二条命可以拿来熟悉规则：
## 罐子在哪、糖要往哪送、右上角那个罐子图标是商店——这些不说明白，
## 前 30 秒就变成了瞎跑。所以用一条会自己淡出的底部提示，一步一步喂。
func show_hint(text: String, dur := 3.0) -> void:
	_hint_txt = text
	_hint_dur = maxf(dur, 0.5)
	_hint_age = 0.0
	_hint_layer.queue_redraw()


func hide_hint() -> void:
	_hint_txt = ""
	_hint_dur = 0.0
	_hint_layer.queue_redraw()


func _draw_hint() -> void:
	if _menu_open:
		return
	if _hint_txt.is_empty() or _hint_dur <= 0.0:
		return
	# 进场 0.18s 淡入、退场 0.45s 淡出；卡在 alpha=1 时不做无谓重绘
	var a := minf(_hint_age / 0.18, 1.0)
	a = minf(a, clampf((_hint_dur - _hint_age) / 0.45, 0.0, 1.0))
	if a <= 0.01:
		return
	var f := ThemeDB.fallback_font
	var fs := 15
	var tw := f.get_string_size(_hint_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pad := 17.0
	var bh := 34.0
	# 贴着屏幕底部中间：这里既不压摇杆（左下）也不压技能键（右下）
	var y := _h - 96.0 - _pad_b
	var box := Rect2(_w * 0.5 - tw * 0.5 - pad, y - bh * 0.5, tw + pad * 2.0, bh)
	_hint_layer.draw_rect(box, Color(C_PANEL.r, C_PANEL.g, C_PANEL.b, 0.82 * a))
	_hint_layer.draw_rect(box, Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.75 * a),
		false, 1.2)
	# 左侧一颗小糖滴，让提示条不至于像一句系统弹窗
	var dx := box.position.x + 11.0
	var dy := y + 1.0
	_hint_layer.draw_circle(Vector2(dx, dy), 4.4, Color(1.0, 0.70, 0.26, 0.92 * a))
	_hint_layer.draw_colored_polygon(PackedVector2Array([
		Vector2(dx - 3.2, dy - 2.8), Vector2(dx + 3.2, dy - 2.8), Vector2(dx, dy - 8.2),
	]), Color(1.0, 0.78, 0.38, 0.92 * a))
	_hint_layer.draw_string(f, Vector2(box.position.x + pad + 6.0, y + fs * 0.36),
		_hint_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, 0.96 * a))


func _process(delta: float) -> void:
	# 选人界面：不冻结场景渲染，但只需要 20fps 的选中呼吸，不必每帧重画整张菜单
	if _menu_open:
		_menu_tick += delta
		if _menu_tick >= 0.05:
			_menu_tick = 0.0
			if not _codex_open:
				_menu_layer.queue_redraw()
		return
	# 暂停中不推进任何 HUD 动画：冷却扇、狂暴呼吸、提示条都该"冻住"，
	# 否则回来时冷却已经转完了，等于暂停偷了技能时间。
	if _paused_ui:
		return
	# 冷却走完要把按钮还原（外部只在变化时调用不够，扇形要连续缩）
	var dirty := false
	for i in _cd.size():
		if _cd[i] > 0.0:
			dirty = true
	if dirty:
		_btn_layer.queue_redraw()
	# 狂暴边框在呼吸：之前这段 sin() 写在绘制里，但狂暴之后没有任何东西触发重绘，
	# 于是"跳动"其实一次都没跳 —— 只有掉血那一帧碰巧是亮的。
	if _boss_rage:
		_rage_t += delta
		_boss_layer.queue_redraw()
	if _phase_flash > 0.0:
		_phase_flash = maxf(0.0, _phase_flash - delta * 0.85)
		_boss_layer.queue_redraw()
	# 结算卡上的按钮有呼吸描边，必须逐帧重画
	if _result != 0:
		_result_layer.queue_redraw()
	# 提示条：只在这一条还没退场时逐帧推进，退场后自动停下
	if _hint_dur > 0.0 and not _hint_txt.is_empty():
		_hint_age += delta
		if _hint_age >= _hint_dur:
			hide_hint()
		else:
			_hint_layer.queue_redraw()


# ---------------------------------------------------------------- 绘制：摇杆
func _draw_joy() -> void:
	if _menu_open:
		return
	var c := _draw_joy_target()
	var live := _joy_index != -2
	var a := 1.0 if live else 0.52
	var r := _joy_base_r

	# 底盘：阶梯圆做出径向渐变（draw_circle 只能纯色）
	# 必须留透：主角走到屏幕左下角时会被摇杆整个盖住，
	# 摇杆从这个角度看就是一块挡在角色身上的黑饼。能看见底下的人比"按钮扎实"重要。
	var steps := 7
	for i in steps:
		var k := 1.0 - float(i) / float(steps)
		_joy_layer.draw_circle(c, r * k, Color(0.06, 0.05, 0.04, 0.05 + 0.16 * a))
	# 外圈琥珀描边 + 内圈暗环
	_joy_layer.draw_arc(c, r, 0.0, TAU, 64, Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, 0.30 * a), 2.0, true)
	_joy_layer.draw_arc(c, r * 0.995, 0.0, TAU, 64, Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.55 * a), 1.0, true)
	_joy_layer.draw_arc(c, r * 0.34, 0.0, TAU, 48, Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.28 * a), 1.0, true)

	# 四个方位刻度：让"能往哪推"一眼可见
	for k in 4:
		var ang := TAU * float(k) / 4.0
		var d := Vector2(cos(ang), sin(ang))
		_joy_layer.draw_line(c + d * r * 0.72, c + d * r * 0.92,
			Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, 0.22 * a), 2.0, true)

	# 推杆头：由外到内五层，暖白→琥珀
	var kp := c + _joy_vec
	if not live:
		kp = _joy_home if _joy_index == -2 else kp
	if _joy_index == -2:
		kp = _joy_home
	var kr := _joy_knob_r
	for i in 5:
		var k := 1.0 - float(i) / 5.0
		var t := float(i) / 5.0
		var col := Color(1.0, 0.78 + 0.14 * t, 0.48 + 0.30 * t, 0.09 + 0.07 * float(i))
		_joy_layer.draw_circle(kp, kr * (0.42 + 0.58 * k), col)
	_joy_layer.draw_arc(kp, kr, 0.0, TAU, 48, Color(1.0, 0.94, 0.80, 0.85 * a), 2.0, true)
	_joy_layer.draw_circle(kp + Vector2(-kr * 0.26, -kr * 0.30), kr * 0.22,
		Color(1, 1, 1, 0.55 * a))


func _draw_joy_target() -> Vector2:
	if _joy_index == -2:
		return _joy_home
	return _joy_center


# ---------------------------------------------------------------- 绘制：技能键
func _draw_buttons() -> void:
	if _menu_open:
		return
	for i in _btn_centers.size():
		var c := _btn_centers[i]
		var r := _btn_radii[i]
		var down: bool = _btn_down.has(i)
		var cd: float = _cd[i] if i < _cd.size() else 0.0
		var ready := cd <= 0.001

		# 键底：阶梯圆。0.80 x 5 层叠出来的中心几乎是纯黑饼，
		# 角色一走到右下角就被整个吃掉——按键"扎实"不如"能看见底下的人"重要。
		# 减到 4 层 x 0.30：边缘仍有清晰的圆轮廓，中心能透过去看到角色。
		for k in 4:
			var kk := 1.0 - float(k) / 5.0
			_btn_layer.draw_circle(c, r * kk, Color(0.13, 0.11, 0.085, 0.30))
		# 就绪时外圈亮一点，冷却时压暗
		var edge_a := 0.95 if ready else 0.34
		if down:
			edge_a = 1.0
		_btn_layer.draw_arc(c, r, 0.0, TAU, 56,
			Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, edge_a), 2.6, true)
		_btn_layer.draw_arc(c, r * 0.90, 0.0, TAU, 56,
			Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.34), 1.2, true)
		# 就绪脉冲：一圈缓慢外扩的淡光
		if ready:
			var pulse := 1.0 + 0.06 * sin(Time.get_ticks_msec() * 0.004)
			_btn_layer.draw_arc(c, r * pulse, 0.0, TAU, 56,
				Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, 0.18), 1.2, true)

		# 普攻是 0.42s 的高频键，用冷却压暗会一直闪，所以图标永远满亮度
		_draw_symbol(c, r, i, true if i == 0 else ready)

		# 冷却扇形：琥珀色半透，不用纯黑（纯黑像个洞）
		if cd > 0.001:
			var pts := PackedVector2Array()
			pts.append(c)
			var seg := 26
			var a0 := -PI / 2.0
			for s in range(seg + 1):
				var a := a0 + TAU * cd * float(s) / float(seg)
				pts.append(c + Vector2(cos(a), sin(a)) * r)
			_btn_layer.draw_colored_polygon(pts, Color(0.03, 0.02, 0.02, 0.66))
			_btn_layer.draw_arc(c, r, a0, a0 + TAU * cd, 40,
				Color(C_WARM.r, C_WARM.g, C_WARM.b, 0.55), 1.6, true)


func _draw_symbol(c: Vector2, r: float, idx: int, ready: bool) -> void:
	var a := 1.0 if ready else 0.42
	if _skill_icons.is_empty():
		for p in SKILL_ICON_PATHS:
			_skill_icons.append(load(p) if ResourceLoader.exists(p) else null)
	if idx >= 0 and idx < _skill_icons.size() and _skill_icons[idx] != null:
		# 手绘技能图标：先在键心压一块暗底圆托，图标略小于外圈。
		# 没有暗托的话，背后走过的角色/糖浆会从图标缝隙里透出来，画面发碎。
		var s := r * 0.78
		# 冷却态压到 0.66：原画图标压太低会在暗托上糊成一块黑（旧的"糖霜新星"直接看不见）
		var ia := 1.0 if ready else 0.66
		_btn_layer.draw_circle(c, r * 0.75, Color(0.040, 0.032, 0.026, 0.80 if ready else 0.56))
		_btn_layer.draw_texture_rect(_skill_icons[idx],
			Rect2(c - Vector2(s, s), Vector2(s, s) * 2.0), false, Color(1, 1, 1, ia))
		return
	var col := Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, a)
	var hi := Color(C_WARM.r, C_WARM.g, C_WARM.b, a)
	var u := r * 0.44
	match idx:
		0:
			# 剑：一道窄三角 + 护手，比"三角形"更像攻击
			_btn_layer.draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -u * 1.30), c + Vector2(u * 0.30, u * 0.50),
				c + Vector2(0, u * 0.30), c + Vector2(-u * 0.30, u * 0.50),
			]), hi)
			_btn_layer.draw_line(c + Vector2(-u * 0.62, u * 0.52),
				c + Vector2(u * 0.62, u * 0.52), col, 2.4, true)
			_btn_layer.draw_line(c + Vector2(0, u * 0.55),
				c + Vector2(0, u * 0.95), col, 2.4, true)
		1:
			# 糖霜新星：六角结晶 + 四角的小糖粒，读起来是"撒开的糖霜"而不是雪花
			for k in 3:
				var ang := PI * float(k) / 3.0
				var d := Vector2(cos(ang), sin(ang)) * u
				_btn_layer.draw_line(c - d, c + d, col, 2.2, true)
				for s: float in [-1.0, 1.0]:
					var tip: Vector2 = c + d * s
					var back: Vector2 = tip - d.normalized() * u * 0.42 * s
					var side := d.normalized().orthogonal() * u * 0.26
					_btn_layer.draw_line(tip, back + side, col, 1.6, true)
					_btn_layer.draw_line(tip, back - side, col, 1.6, true)
			for k in 4:
				var ang := PI * 0.25 + TAU * float(k) / 4.0
				var gp := c + Vector2(cos(ang), sin(ang)) * u * 0.94
				_btn_layer.draw_circle(gp, u * 0.12, hi)
		2:
			# 护盾：盾牌轮廓
			var pts := PackedVector2Array([
				c + Vector2(0, -u * 1.02), c + Vector2(u * 0.86, -u * 0.52),
				c + Vector2(u * 0.72, u * 0.42), c + Vector2(0, u * 1.05),
				c + Vector2(-u * 0.72, u * 0.42), c + Vector2(-u * 0.86, -u * 0.52),
			])
			pts.append(c + Vector2(0, -u * 1.02))
			_btn_layer.draw_polyline(pts, col, 2.2, true)
			_btn_layer.draw_line(c + Vector2(0, -u * 0.62), c + Vector2(0, u * 0.66),
				Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, a * 0.8), 1.8, true)
		3:
			# 焦糖陨石：上方一块下落的糖块 + 落地溅开的糖浆
			_btn_layer.draw_colored_polygon(PackedVector2Array([
				c + Vector2(-u * 0.42, -u * 0.86), c + Vector2(u * 0.38, -u * 0.92),
				c + Vector2(u * 0.52, -u * 0.22), c + Vector2(-u * 0.30, -u * 0.18),
			]), hi)
			_btn_layer.draw_polyline(PackedVector2Array([
				c + Vector2(-u * 0.88, u * 0.22), c + Vector2(-u * 0.40, u * 0.40),
				c + Vector2(0, u * 0.18), c + Vector2(u * 0.44, u * 0.40),
				c + Vector2(u * 0.88, u * 0.20),
			]), col, 2.2, true)
			for k in range(-1, 2):
				_btn_layer.draw_line(c + Vector2(float(k) * u * 0.62, u * 0.30),
					c + Vector2(float(k) * u * 0.78, u * 0.72), col, 1.6, true)


# ---------------------------------------------------------------- 绘制：英雄血
func _draw_hp() -> void:
	if _menu_open:
		return
	var x := 30.0 + _pad_l
	var y := 30.0 + _pad_t
	# 别贪宽：这卡片的右端必须留在 Boss 血条左端（(1280-520)/2=380）之内，
	# 不然两条血条会连成一条，看着像一根断掉的进度条。
	var bar_w := minf(_w * 0.185, 236.0)
	var bar_h := 20.0
	var port_r := 22.0
	var px := x + port_r
	var py := y + bar_h * 0.5

	# 头像位：深底 + 琥珀双环 + 中心暖色
	_hp_layer.draw_circle(Vector2(px, py), port_r, Color(0.06, 0.05, 0.04, 0.86))
	_hp_layer.draw_arc(Vector2(px, py), port_r, 0.0, TAU, 56, C_EDGE, 2.2, true)
	_hp_layer.draw_arc(Vector2(px, py), port_r * 0.80, 0.0, TAU, 48, C_EDGE_DIM, 1.2, true)
	_hp_layer.draw_circle(Vector2(px, py), port_r * 0.46, Color(0.62, 0.24, 0.16, 0.95))

	var bx := px + port_r + 14.0
	var ratio := clampf(_hp / _hp_max, 0.0, 1.0)
	var low := ratio < 0.30
	var base_col := C_HP_LOW if low else C_HP
	if low:
		base_col.a = 0.82 + 0.18 * sin(Time.get_ticks_msec() * 0.010)

	# 槽：暗底 + 内阴影
	_hp_layer.draw_rect(Rect2(bx, y, bar_w, bar_h), Color(0.04, 0.03, 0.03, 0.88))
	# 血量：下沿深、上沿亮，做出管状高光
	_hp_layer.draw_rect(Rect2(bx, y, bar_w * ratio, bar_h), base_col)
	_hp_layer.draw_rect(Rect2(bx, y, bar_w * ratio, bar_h * 0.42),
		Color(C_HP_HI.r, C_HP_HI.g, C_HP_HI.b, 0.55 if not low else 0.35))
	# 刻度：每 10% 一道暗线
	for k in range(1, 10):
		var gx := bx + bar_w * float(k) / 10.0
		_hp_layer.draw_line(Vector2(gx, y + 2.0), Vector2(gx, y + bar_h - 2.0),
			Color(0, 0, 0, 0.28), 1.0)
	# 外框
	_hp_layer.draw_rect(Rect2(bx, y, bar_w, bar_h), C_EDGE, false, 1.6)

	var f := ThemeDB.fallback_font
	var txt := "%d / %d" % [int(round(_hp)), int(round(_hp_max))]
	_hp_layer.draw_string(f, Vector2(bx + 6.0, y + bar_h + 15.0), txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, 0.92))
	_hp_layer.draw_string(f, Vector2(bx, y - 6.0), "复仇之魂", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, C_WARM)

	# ---- 波次 / 计时：右对齐在名字那一行 ----
	# 放这里是因为它和"复仇之魂"共用一条基线，读起来是一行状态栏而不是两块 UI。
	var mm := int(_elapsed) / 60
	var ss := int(_elapsed) % 60
	var meta := "第 %d 波  %d:%02d" % [_tier, mm, ss]
	var mw := f.get_string_size(meta, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	var mcol := Color(1.0, 0.62, 0.42, 0.92) if _tier >= 4 else Color(C_TEXT.r, C_TEXT.g,
		C_TEXT.b, 0.66)
	_hp_layer.draw_string(f, Vector2(bx + bar_w - mw, y - 6.0), meta,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, mcol)

	# ---- 糖心：剩余复活次数 ----
	# 画成三颗糖滴而不是"x3"文字：这是本局唯一的失败资源，
	# 必须在下血警告时被一眼看到，数字在这种场合太安静了。
	for i in Balance.REVIVES:
		var hx := bx + bar_w - 9.0 - float(i) * 15.0
		var hy := y + bar_h + 11.0
		var live := i < _lives
		var hc := Color(1.0, 0.56, 0.32, 0.95) if live else Color(0.36, 0.28, 0.24, 0.85)
		_hp_layer.draw_circle(Vector2(hx, hy), 4.6, hc)
		_hp_layer.draw_colored_polygon(PackedVector2Array([
			Vector2(hx - 3.4, hy - 3.0), Vector2(hx + 3.4, hy - 3.0), Vector2(hx, hy - 8.6),
		]), hc)
		if live:
			_hp_layer.draw_circle(Vector2(hx - 1.4, hy - 1.2), 1.3, Color(1, 0.94, 0.84, 0.85))

	# ---- 夜宴进度：一条细长条 + 糖数 ----
	# 标签跟进度条并排，不要上下叠（上一版"夜宴"正好压在 578/620 那行上）
	var vy := y + bar_h + 32.0
	var lab_w := 38.0
	var vw := bar_w * 0.72 - lab_w
	_hp_layer.draw_string(f, Vector2(bx, vy + 6.5), "夜宴", HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
		Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, 0.72))
	var vx := bx + lab_w
	_hp_layer.draw_rect(Rect2(vx, vy, vw, 7.0), Color(0.05, 0.04, 0.035, 0.9))
	_hp_layer.draw_rect(Rect2(vx, vy, vw * _vat, 7.0), Color(1.0, 0.66, 0.24, 0.95))
	_hp_layer.draw_rect(Rect2(vx, vy, vw * _vat, 2.6), Color(1.0, 0.88, 0.55, 0.55))
	_hp_layer.draw_rect(Rect2(vx, vy, vw, 7.0), C_EDGE_DIM, false, 1.0)

	# 糖数：一个糖浆滴的图标 + 数字
	var cx := vx + vw + 16.0
	var cy := vy + 3.0
	_hp_layer.draw_circle(Vector2(cx, cy), 7.0, Color(1.0, 0.72, 0.26, 0.95))
	_hp_layer.draw_colored_polygon(PackedVector2Array([
		Vector2(cx - 4.0, cy - 5.0), Vector2(cx + 4.0, cy - 5.0), Vector2(cx, cy - 12.0),
	]), Color(1.0, 0.80, 0.40, 0.95))
	_hp_layer.draw_circle(Vector2(cx - 2.0, cy - 2.0), 2.0, Color(1, 0.96, 0.82, 0.9))
	_hp_layer.draw_string(f, Vector2(cx + 12.0, cy + 5.0), "x %d" % _candy,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, C_WARM)


# ---------------------------------------------------------------- 绘制：Boss 血
func _draw_boss() -> void:
	if _menu_open:
		return
	if _boss_max <= 0.0 or _boss_hp <= 0.0:
		return
	var bar_w := minf(_w * 0.40, 520.0)
	var bar_h := 15.0
	var x := (_w - bar_w) * 0.5
	var y := 26.0 + _pad_t
	var ratio := clampf(_boss_hp / _boss_max, 0.0, 1.0)

	# 两侧装饰尖角 + 暗底
	_boss_layer.draw_rect(Rect2(x - 3.0, y - 3.0, bar_w + 6.0, bar_h + 6.0),
		Color(0.05, 0.03, 0.03, 0.86))
	_boss_layer.draw_rect(Rect2(x, y, bar_w, bar_h), Color(0.10, 0.04, 0.05, 0.95))
	_boss_layer.draw_rect(Rect2(x, y, bar_w * ratio, bar_h), C_BOSS)
	_boss_layer.draw_rect(Rect2(x, y, bar_w * ratio, bar_h * 0.40),
		Color(0.95, 0.32, 0.26, 0.40))
	for k in range(1, 20):
		var gx := x + bar_w * float(k) / 20.0
		_boss_layer.draw_line(Vector2(gx, y + 2.0), Vector2(gx, y + bar_h - 2.0),
			Color(0, 0, 0, 0.22), 1.0)
	# 阶段阈值刻度（二阶段 62% / 狂暴 35%，直接读 BossAI 的常量，别再出现写死数字对不上）：
	# 没跨过时是亮金菱形刻度，跨过的那道压暗并染成阶段色，玩家一眼知道还差多少进下一形态。
	# 刚跨过的一瞬整条血条泛一下光、刻线拉成一道高光柱，替代"没看懂就进新阶段"的突兀。
	var ticks := [BossAI.PHASE2_AT, BossAI.RAGE_AT]
	for ti in ticks.size():
		var th: float = float(ticks[ti])
		var tx := x + bar_w * th
		var passed := ratio < th
		var tcol := Color(0.96, 0.74, 0.38, 0.85)
		if ti == 1 and _boss_rage:
			tcol = Color(1.0, 0.34, 0.24, 0.88)
		elif ti == 0 and _boss_phase2:
			tcol = Color(1.0, 0.62, 0.30, 0.72)
		elif passed:
			tcol = Color(0.96, 0.74, 0.38, 0.32)
		_boss_layer.draw_line(Vector2(tx, y - 4.0), Vector2(tx, y + bar_h + 4.0), tcol, 1.8, true)
		_boss_layer.draw_colored_polygon(PackedVector2Array([
			Vector2(tx, y - 9.0), Vector2(tx + 4.2, y - 4.8),
			Vector2(tx, y - 0.6), Vector2(tx - 4.2, y - 4.8),
		]), tcol)
	if _phase_flash > 0.0:
		var fa := _phase_flash * _phase_flash
		var fth: float = BossAI.PHASE2_AT if _phase_flash_kind == 1 else BossAI.RAGE_AT
		var fx := x + bar_w * fth
		var fcol := Color(1.0, 0.78, 0.42, 0.62 * fa) if _phase_flash_kind == 1 else Color(1.0, 0.34, 0.22, 0.78 * fa)
		_boss_layer.draw_rect(Rect2(x, y, bar_w, bar_h), Color(fcol.r, fcol.g, fcol.b, 0.22 * fa))
		_boss_layer.draw_line(Vector2(fx, y - 13.0), Vector2(fx, y + bar_h + 11.0), fcol, 2.8, true)
	# 狂暴后边框改成跳动的高饱和红：玩家不用看血量也知道"他变了"。
	# 但只跳头 2.6 秒 —— 之后收成一次轻微呼吸。
	# 一直大幅闪会让左上角永远在抢注意力，玩到后期反而看不见血量。
	var edge_col := Color(0.78, 0.44, 0.22, 0.92)
	if _boss_rage:
		var burst := clampf(1.0 - _rage_t / 2.6, 0.0, 1.0)
		var amp := 0.10 + 0.30 * burst
		var a := 0.80 + amp * sin(Time.get_ticks_msec() * (0.009 + 0.008 * burst))
		edge_col = Color(1.0, 0.28, 0.20, clampf(a, 0.0, 1.0))
	_boss_layer.draw_rect(Rect2(x, y, bar_w, bar_h), edge_col, false, 1.8)

	var f := ThemeDB.fallback_font
	var txt := "%d / %d" % [int(round(_boss_hp)), int(round(_boss_max))]
	_boss_layer.draw_string(f, Vector2(x, y - 7.0), "腐沼石像 · BOSS",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.95, 0.72, 0.44, 0.95))
	_boss_layer.draw_string(f, Vector2(x + bar_w - 96.0, y + bar_h + 14.0), txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, 0.75))

	if _banner > 0.01:
		var a: float = _banner
		var fs := 40
		var w := f.get_string_size(_banner_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var bp := Vector2((_w - w) * 0.5, _h * 0.30)
		_boss_layer.draw_string(f, bp + Vector2(2, 2), _banner_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(0, 0, 0, a * 0.8))
		_boss_layer.draw_string(f, bp, _banner_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(1.0, 0.86, 0.45, a))


# ---------------------------------------------------------------- 绘制：糖铺
func _draw_shop() -> void:
	if _menu_open:
		return
	var f := ThemeDB.fallback_font
	var r := _shop_btn_r
	var c := _shop_btn_c

	# ---- 按钮（常驻右上角）----
	for k in 4:
		var kk := 1.0 - float(k) / 5.0
		_shop_layer.draw_circle(c, r * kk, Color(0.10, 0.085, 0.065, 0.80))
	_shop_layer.draw_arc(c, r, 0.0, TAU, 40, C_EDGE, 2.2, true)
	if _shop_open:
		_shop_layer.draw_arc(c, r + 3.5, 0.0, TAU, 40,
			Color(C_WARM.r, C_WARM.g, C_WARM.b, 0.45), 1.6, true)

	# 糖罐图标：罐身 + 窄口 + 口沿溢出来的一颗糖
	var u := r * 0.46
	_shop_layer.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-u * 0.62, -u * 0.20), c + Vector2(u * 0.62, -u * 0.20),
		c + Vector2(u * 0.86, u * 0.92), c + Vector2(-u * 0.86, u * 0.92),
	]), Color(0.90, 0.62, 0.24, 0.95))
	_shop_layer.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-u * 0.50, -u * 0.08), c + Vector2(-u * 0.14, -u * 0.08),
		c + Vector2(-u * 0.24, u * 0.86), c + Vector2(-u * 0.70, u * 0.86),
	]), Color(1.0, 0.86, 0.56, 0.38))
	_shop_layer.draw_set_transform(c + Vector2(0, -u * 0.20), 0.0, Vector2(1.0, 0.36))
	_shop_layer.draw_circle(Vector2.ZERO, u * 0.62, Color(0.22, 0.13, 0.06, 0.96))
	_shop_layer.draw_arc(Vector2.ZERO, u * 0.62, 0.0, TAU, 24, Color(1.0, 0.90, 0.66, 0.95), 2.0, true)
	_shop_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_shop_layer.draw_circle(c + Vector2(-u * 0.28, -u * 0.46), u * 0.17, Color(0.66, 0.32, 0.14, 0.98))
	_shop_layer.draw_circle(c + Vector2(-u * 0.33, -u * 0.51), u * 0.05, Color(1, 0.96, 0.86, 0.85))

	# ---- 静音键 ----
	var mr := _mute_btn_r
	var mc := _mute_btn_c
	_shop_layer.draw_circle(mc, mr, Color(0.10, 0.085, 0.065, 0.74))
	_shop_layer.draw_arc(mc, mr, 0.0, TAU, 32,
		Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.85 if _muted else 1.0), 1.6, true)
	# 喇叭：一个朝右的梯形 + 右侧两道弧。静音时弧变斜杠、整体压暗
	var uu := mr * 0.42
	var col_ic := Color(0.94, 0.86, 0.68, 0.42 if _muted else 0.92)
	_shop_layer.draw_colored_polygon(PackedVector2Array([
		mc + Vector2(-uu * 1.05, -uu * 0.42), mc + Vector2(-uu * 0.42, -uu * 0.42),
		mc + Vector2(uu * 0.30, -uu * 1.00), mc + Vector2(uu * 0.30, uu * 1.00),
		mc + Vector2(-uu * 0.42, uu * 0.42), mc + Vector2(-uu * 1.05, uu * 0.42),
	]), col_ic)
	if _muted:
		_shop_layer.draw_line(mc + Vector2(uu * 0.62, -uu * 0.62),
			mc + Vector2(uu * 1.62, uu * 0.62), Color(1.0, 0.42, 0.32, 0.92), 2.0, true)
	else:
		for k in 2:
			_shop_layer.draw_arc(mc + Vector2(uu * 0.34, 0.0),
				uu * (0.72 + 0.46 * float(k)), -0.72, 0.72, 14, col_ic, 1.7, true)

	# ---- 暂停键 ----
	# 图标在"暂停/继续"之间切换：暂停时画三角（点了就继续），平时画两道竖条。
	var pr := _pause_btn_r
	var pc := _pause_btn_c
	_shop_layer.draw_circle(pc, pr, Color(0.10, 0.085, 0.065, 0.74))
	_shop_layer.draw_arc(pc, pr, 0.0, TAU, 32,
		Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.85 if _paused_ui else 1.0), 1.6, true)
	var pu := pr * 0.46
	var col_p := Color(0.94, 0.86, 0.68, 0.92)
	if _paused_ui:
		_shop_layer.draw_colored_polygon(PackedVector2Array([
			pc + Vector2(-pu * 0.52, -pu * 0.90),
			pc + Vector2(pu * 0.92, 0.0),
			pc + Vector2(-pu * 0.52, pu * 0.90),
		]), col_p)
	else:
		_shop_layer.draw_rect(Rect2(pc + Vector2(-pu * 0.82, -pu * 0.92), Vector2(pu * 0.60, pu * 1.84)), col_p)
		_shop_layer.draw_rect(Rect2(pc + Vector2(pu * 0.22, -pu * 0.92), Vector2(pu * 0.60, pu * 1.84)), col_p)

	if not _shop_open:
		return

	var p := _shop_panel
	_shop_layer.draw_rect(p, Color(0.062, 0.054, 0.043, 0.94))
	_draw_panel_frame(_shop_layer, p, 1.0, C_EDGE)

	# 标题 + 当前糖数
	_shop_layer.draw_string(f, Vector2(p.position.x + 12.0, _shop_title_y + 3.0), "糖 铺",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 15, C_WARM)
	var coin := "%d" % _candy
	var cw := f.get_string_size(coin, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var cx := p.end.x - 14.0 - cw
	_shop_layer.draw_circle(Vector2(cx - 10.0, _shop_title_y - 3.0), 6.0, Color(1.0, 0.72, 0.26, 0.95))
	_shop_layer.draw_colored_polygon(PackedVector2Array([
		Vector2(cx - 13.0, _shop_title_y - 8.0), Vector2(cx - 7.0, _shop_title_y - 8.0),
		Vector2(cx - 10.0, _shop_title_y - 16.0),
	]), Color(1.0, 0.82, 0.42, 0.95))
	_shop_layer.draw_string(f, Vector2(cx, _shop_title_y + 2.0), coin,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.86, 0.52, 1.0))

	# 已购 6 格：空着的一排小方框不写说明会被当成占位块，右侧补一行"装备 n/6"
	for i in _slot_rects.size():
		var rc: Rect2 = _slot_rects[i]
		_shop_layer.draw_rect(rc, Color(0.030, 0.027, 0.021, 0.88))
		_shop_layer.draw_rect(rc, Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.38), false, 1.0)
		if i < _gear.size():
			Items.draw_icon(_shop_layer, rc.get_center(), rc.size.y * 0.42, String(_gear[i]), 1.0)
	if _slot_rects.size() > 0:
		var last: Rect2 = _slot_rects[_slot_rects.size() - 1]
		_shop_layer.draw_string(f, Vector2(last.end.x + 12.0, last.position.y + last.size.y * 0.68),
			"装备 %d/%d" % [_gear.size(), Items.MAX_SLOTS],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.72, 0.68, 0.58, 0.62))

	# 六张卡片
	for i in _shop_cards.size():
		var rc: Rect2 = _shop_cards[i]
		var id := String(Items.ORDER[i])
		var it: Dictionary = Items.LIST[id]
		var owned := _gear.has(id)
		var cost := int(it["cost"])
		var afford := _candy >= cost
		var dim := 1.0 if (afford or owned) else 0.42
		var col: Color = it["color"]

		_shop_layer.draw_rect(rc, Color(0.095, 0.082, 0.062, 0.88 if afford else 0.64))
		_shop_layer.draw_rect(rc, Color(col.r, col.g, col.b, 0.40 * dim), false, 1.2)
		# 卡片内顶边一道淡高光：两列后每张卡都够大，没这道线会像一块平贴图
		_shop_layer.draw_rect(Rect2(rc.position.x + 1.0, rc.position.y + 1.0, rc.size.x - 2.0, 1.5),
			Color(C_WARM.r, C_WARM.g, C_WARM.b, 0.10 * dim))

		var mid_y := rc.position.y + rc.size.y * 0.5
		var ic := Vector2(rc.position.x + 31.0, mid_y)
		_shop_layer.draw_circle(ic, 20.0, Color(0.030, 0.027, 0.021, 0.92))
		_shop_layer.draw_arc(ic, 20.0, 0.0, TAU, 28, Color(col.r, col.g, col.b, 0.52 * dim), 1.4, true)
		Items.draw_icon(_shop_layer, ic, 18.0, id, dim)

		var tx := rc.position.x + 58.0
		_shop_layer.draw_string(f, Vector2(tx, rc.position.y + 36.0), String(it["name"]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, dim))
		_shop_layer.draw_string(f, Vector2(tx, rc.position.y + 59.0), String(it["desc"]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.72, 0.68, 0.58, dim))

		if owned:
			# 已购：右侧居中的勾，价格位置不再挤着勾
			var ck := Vector2(rc.end.x - 24.0, mid_y)
			_shop_layer.draw_polyline(PackedVector2Array([
				ck + Vector2(-6.0, 0.0), ck + Vector2(-1.5, 5.0), ck + Vector2(6.4, -5.4),
			]), Color(0.55, 1.0, 0.62, 0.92), 2.6, true)
		else:
			var ptxt := "%d" % cost
			var pwid := f.get_string_size(ptxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			var pxx := rc.end.x - 14.0 - pwid
			_shop_layer.draw_circle(Vector2(pxx - 8.0, mid_y - 1.0), 4.6,
				Color(1.0, 0.72, 0.26, 0.95 * dim))
			_shop_layer.draw_string(f, Vector2(pxx, mid_y + 5.0), ptxt,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.82, 0.48, dim))

	# 底部不再放提示文字：面板已经排满，多一行小字只会和最后一张卡片压在一起


## 面板金属质感：顶部受光带 + 底部压暗 + 双线描边 + 四角铜包边。
## 纯平色矩形在暗场里像 UI 占位框，这几笔高光/暗边把"木匣镶铜"的厚度做出来。
func _draw_panel_frame(layer: CanvasItem, rc: Rect2, a: float, edge: Color) -> void:
	var inner := Rect2(rc.position.x + 2.0, rc.position.y + 2.0, rc.size.x - 4.0, rc.size.y - 4.0)
	layer.draw_rect(Rect2(inner.position, Vector2(inner.size.x, inner.size.y * 0.20)),
		Color(1.0, 0.88, 0.66, 0.055 * a))
	layer.draw_rect(Rect2(inner.position.x, inner.position.y + inner.size.y * 0.20,
		inner.size.x, inner.size.y * 0.16), Color(1.0, 0.88, 0.66, 0.022 * a))
	layer.draw_rect(Rect2(inner.position.x, rc.end.y - inner.size.y * 0.34,
		inner.size.x, inner.size.y * 0.34 - 2.0), Color(0.0, 0.0, 0.0, 0.16 * a))
	layer.draw_rect(rc, Color(edge.r, edge.g, edge.b, edge.a * a), false, 2.0)
	layer.draw_rect(rc.grow(-7.0), Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.55 * a), false, 1.2)
	layer.draw_line(Vector2(rc.position.x + 12.0, rc.position.y + 2.0),
		Vector2(rc.end.x - 12.0, rc.position.y + 2.0), Color(1.0, 0.90, 0.66, 0.30 * a), 1.4)
	# 四角铜包边：L 形短折线，压在外框内侧
	var cl := 13.0
	var col := Color(minf(edge.r + 0.10, 1.0), minf(edge.g + 0.10, 1.0), minf(edge.b + 0.06, 1.0), 0.95 * a)
	var corners := [
		[Vector2(rc.position.x + 3.0, rc.position.y + 3.0), Vector2(1, 0), Vector2(0, 1)],
		[Vector2(rc.end.x - 3.0, rc.position.y + 3.0), Vector2(-1, 0), Vector2(0, 1)],
		[Vector2(rc.position.x + 3.0, rc.end.y - 3.0), Vector2(1, 0), Vector2(0, -1)],
		[Vector2(rc.end.x - 3.0, rc.end.y - 3.0), Vector2(-1, 0), Vector2(0, -1)],
	]
	for cd in corners:
		var o: Vector2 = cd[0]
		layer.draw_line(o, o + (cd[1] as Vector2) * cl, col, 2.4, true)
		layer.draw_line(o, o + (cd[2] as Vector2) * cl, col, 2.4, true)


# ---------------------------------------------------------------- 结算卡
## 结算卡几何：随视口比例与安全区重算，不再写死 430×404。
##
## 三种比例各有一版：
##   - 16:9（基准）：经典单列，和以前逐像素一致；
##   - 4:3 / 16:10（更高更"方"的屏）：按 _ui_scale()/720 整体放大一档，别在中间缩成一小块；
##   - ≥19.5:9 长屏（刘海全面屏）：换成两栏卡，左边本局数据、右边留存战绩，
##     把两侧多出来的宽度吃进去，而不是留一大片黑边。
## 卡片中心落在安全区里：横屏刘海/圆角只占一侧，继续按整屏居中会被压偏。
var _res_card := Rect2()
var _res_s := 1.0
var _res_wide := false
const RES_WIDE_AT := 1.9          # 16:9=1.78、4:3=1.33；19.5:9 起才算长屏
const RES_BASE_W := 430.0
const RES_BASE_H := 404.0
const RES_WIDE_W := 760.0
const RES_WIDE_H := 380.0


func _layout_result() -> void:
	var safe_c := Vector2(_pad_l + (_w - _pad_l - _pad_r) * 0.5,
		_pad_t + (_h - _pad_t - _pad_b) * 0.5)
	var safe_w := maxf(1.0, _w - _pad_l - _pad_r)
	var safe_h := maxf(1.0, _h - _pad_t - _pad_b)
	var aspect := _w / maxf(_h, 1.0)
	_res_wide = aspect >= RES_WIDE_AT

	var s := _ui_scale() / 720.0
	if _res_wide:
		# 长屏基准尺寸本身就是为 720 高设计的；只在极窄/极矮的异常视口兜底缩小
		s = minf(s, minf(safe_h * 0.94 / RES_WIDE_H, safe_w * 0.90 / RES_WIDE_W))
		_res_s = maxf(s, 0.62)
		var cw := RES_WIDE_W * _res_s
		var ch := RES_WIDE_H * _res_s
		_res_card = Rect2(safe_c - Vector2(cw, ch) * 0.5, Vector2(cw, ch))
		_res_btn = Rect2(_res_card.position.x + 44.0 * _res_s,
			_card_bottom() - 72.0 * _res_s,
			cw - 88.0 * _res_s, 46.0 * _res_s)
	else:
		s = minf(s, minf(safe_h * 0.92 / RES_BASE_H, safe_w * 0.88 / RES_BASE_W))
		_res_s = maxf(s, 0.62)
		var cw := minf(safe_w * 0.52, RES_BASE_W * _res_s)
		var ch := RES_BASE_H * _res_s
		_res_card = Rect2(safe_c - Vector2(cw, ch) * 0.5, Vector2(cw, ch))
		_res_btn = Rect2(_res_card.position.x + 34.0 * _res_s,
			_card_bottom() - 74.0 * _res_s,
			cw - 68.0 * _res_s, 46.0 * _res_s)


func _card_bottom() -> float:
	return _res_card.position.y + _res_card.size.y


func _result_btn_rect() -> Rect2:
	return _res_btn


## 把一段文字缩到给定宽度内（只缩不放），长屏右栏的战绩串靠它不溢出。
func _fit_font(f: Font, txt: String, base: int, min_size: int, max_w: float) -> int:
	var fs := base
	while fs > min_size and f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
		fs -= 1
	return fs


func _draw_result() -> void:
	if _menu_open:
		return
	if _result == 0 or _res_t <= 0.001:
		return
	if _res_card.size.x <= 1.0:
		_layout_result()
	var f := ThemeDB.fallback_font
	var a := clampf(_res_t, 0.0, 1.0)
	var s := _res_s
	# 入场：整张卡从下方 26px 往上浮，同时淡入。只淡入会显得"糊上来"
	var rise := (1.0 - a) * 26.0 * s

	_result_layer.draw_rect(Rect2(0, 0, _w, _h), Color(0.02, 0.018, 0.016, 0.74 * a))

	var win := _result == 1
	var card := Rect2(_res_card.position.x, _res_card.position.y + rise,
		_res_card.size.x, _res_card.size.y)
	var cw := card.size.x

	# 卡片：亚光深底 + 金属包边（顶部受光、四角铜包边）
	_result_layer.draw_rect(card, Color(0.085, 0.072, 0.056, 0.96 * a))
	_draw_panel_frame(_result_layer, card, a, C_EDGE)

	var title := "夜宴开席" if win else "糖心耗尽"
	var tcol := Color(1.0, 0.84, 0.44, a) if win else Color(0.92, 0.36, 0.30, a)
	var title_fs := int(round(34.0 * s))
	var tw := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_fs).x
	var tx := card.position.x + cw * 0.5 - tw * 0.5
	var ty := card.position.y + 62.0 * s
	_result_layer.draw_string(f, Vector2(tx + 1.5 * s, ty + 1.5 * s),
		title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_fs, Color(0, 0, 0, 0.55 * a))
	_result_layer.draw_string(f, Vector2(tx, ty), title,
		HORIZONTAL_ALIGNMENT_LEFT, -1, title_fs, tcol)

	var sub := "糖罐已满，夜魇的宾客入席" if win else "三枚糖心燃尽，夜魇收走了你"
	var sub_fs := int(round(13.0 * s))
	var sw := f.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs).x
	_result_layer.draw_string(f, Vector2(card.position.x + cw * 0.5 - sw * 0.5, card.position.y + 88.0 * s),
		sub, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs, Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, 0.66 * a))

	# 分隔线：把标题区和数据区切开，否则四行数字会读成标题的附注
	_result_layer.draw_line(Vector2(card.position.x + 30.0 * s, card.position.y + 106.0 * s),
		Vector2(card.end.x - 30.0 * s, card.position.y + 106.0 * s),
		Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.45 * a), 1.0)

	# 用时/击杀破纪录时挂一个星号：玩家要知道"这次比上次好"，而不只是看到数字
	var new_time := bool(_res_stats.get("new_best_time", false))
	var new_kills := bool(_res_stats.get("new_best_kills", false))
	var rows := [
		["用时", String(_res_stats.get("time", "0:00")) + ("  ★" if new_time else "")],
		["击杀", "%d" % int(_res_stats.get("kills", 0)) + ("  ★" if new_kills else "")],
		["存入夜宴", "%d 颗" % int(_res_stats.get("candy", 0))],
		["装备", "%d / %d" % [int(_res_stats.get("gear", 0)), Items.MAX_SLOTS]],
	]

	# 留存区数据（单列/两栏共用）
	var best_sec := int(_res_stats.get("best_secs", 0))
	# 战绩必须整行都来自同一个 stats：演示局不写存档，stats 里就没有 wins/games，
	# 这时候若去读 Records 全局数据，会出现"0 胜 / 0 局 · 最近 胜胜"这种自相矛盾。
	var recorded := _res_stats.has("games")
	var marks := Records.recent_marks() if recorded else ""
	var record_txt := "%d 胜 / %d 局" % [
		int(_res_stats.get("wins", 0)), int(_res_stats.get("games", 0))] if recorded else "未记录"
	# 没有历史时别留一个"最近 "的半截句子；有了才补胜负序列
	if not marks.is_empty():
		record_txt += "  ·  最近 " + marks

	if _res_wide:
		_draw_result_wide(card, a, s, rows, new_time, new_kills, best_sec, record_txt)
	else:
		_draw_result_single(card, a, s, rows, new_time, new_kills, best_sec, record_txt)

	# 再来一局（布局里算好的几何，随入场一起上浮）
	var btn := Rect2(_res_btn.position.x, _res_btn.position.y + rise,
		_res_btn.size.x, _res_btn.size.y)
	var hot := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.004)
	_result_layer.draw_rect(btn, Color(0.30, 0.22, 0.10, 0.85 * a))
	_result_layer.draw_rect(btn, Color(1.0, 0.80, 0.42, (0.55 + 0.35 * hot) * a), false, 1.8)
	var bt := "再来一局"
	var btn_fs := int(round(17.0 * s))
	var bw := f.get_string_size(bt, HORIZONTAL_ALIGNMENT_LEFT, -1, btn_fs).x
	_result_layer.draw_string(f, Vector2(btn.get_center().x - bw * 0.5, btn.position.y + 30.0 * s),
		bt, HORIZONTAL_ALIGNMENT_LEFT, -1, btn_fs, Color(1.0, 0.90, 0.66, a))


## 16:9 / 4:3 / 16:10：经典单列，所有偏移乘 s（s=1 时与原版一致）。
func _draw_result_single(card: Rect2, a: float, s: float, rows: Array,
		new_time: bool, new_kills: bool, best_sec: int, record_txt: String) -> void:
	var f := ThemeDB.fallback_font
	var row_label_fs := int(round(14.0 * s))
	var row_value_fs := int(round(17.0 * s))
	var ry := card.position.y + 136.0 * s
	for i in rows.size():
		var y := ry + float(i) * 30.0 * s
		_result_layer.draw_string(f, Vector2(card.position.x + 44.0 * s, y), String(rows[i][0]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, row_label_fs, Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, 0.62 * a))
		var v: String = String(rows[i][1])
		var hot_row := (i == 0 and new_time) or (i == 1 and new_kills)
		var vc := Color(1.0, 0.86, 0.56, 0.95 * a) if not hot_row else Color(1.0, 0.96, 0.70, a)
		var vw := f.get_string_size(v, HORIZONTAL_ALIGNMENT_LEFT, -1, row_value_fs).x
		_result_layer.draw_string(f, Vector2(card.end.x - 44.0 * s - vw, y), v,
			HORIZONTAL_ALIGNMENT_LEFT, -1, row_value_fs, vc)

	# 留存区：和本局数据之间隔一条线，否则六行数字会连成一片读不出层次
	_result_layer.draw_line(Vector2(card.position.x + 30.0 * s, card.position.y + 266.0 * s),
		Vector2(card.end.x - 30.0 * s, card.position.y + 266.0 * s),
		Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.45 * a), 1.0)
	var rec_label_fs := int(round(13.0 * s))
	var rec_row := [["最快通关", Records.fmt_time(best_sec)], ["战绩", record_txt]]
	for i in rec_row.size():
		var y := card.position.y + (290.0 + float(i) * 29.0) * s
		_result_layer.draw_string(f, Vector2(card.position.x + 44.0 * s, y), String(rec_row[i][0]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, rec_label_fs, Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, 0.72 * a))
		var v: String = String(rec_row[i][1])
		var base_fs := int(round((14.0 if i == 0 else 12.0) * s))
		var lw := f.get_string_size(String(rec_row[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, rec_label_fs).x
		var avail := card.size.x - 88.0 * s - lw - 16.0 * s
		var fs := _fit_font(f, v, base_fs, maxi(9, int(round(10.0 * s))), avail)
		var vw := f.get_string_size(v, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_result_layer.draw_string(f, Vector2(card.end.x - 44.0 * s - vw, y), v,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.86, 0.82, 0.70, 0.90 * a))


## 长屏（≥19.5:9）：两栏。左栏本局四项，右栏留存战绩（标签在上、数值在下），
## 中间竖线分隔；底部横线收口，再往下是通栏的「再来一局」。
func _draw_result_wide(card: Rect2, a: float, s: float, rows: Array,
		new_time: bool, new_kills: bool, best_sec: int, record_txt: String) -> void:
	var f := ThemeDB.fallback_font
	var left := card.position.x
	var right := card.end.x
	var top := card.position.y
	var split_x := left + card.size.x * 0.48

	# 竖分隔：从内容起点到数据区底部
	_result_layer.draw_line(Vector2(split_x, top + 122.0 * s), Vector2(split_x, top + 256.0 * s),
		Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.38 * a), 1.0)

	# 左栏：本局四项
	var label_fs := int(round(14.0 * s))
	var value_fs := int(round(17.0 * s))
	for i in rows.size():
		var y := top + (140.0 + float(i) * 32.0) * s
		_result_layer.draw_string(f, Vector2(left + 48.0 * s, y), String(rows[i][0]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, label_fs, Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, 0.62 * a))
		var v: String = String(rows[i][1])
		var hot_row := (i == 0 and new_time) or (i == 1 and new_kills)
		var vc := Color(1.0, 0.86, 0.56, 0.95 * a) if not hot_row else Color(1.0, 0.96, 0.70, a)
		var vw := f.get_string_size(v, HORIZONTAL_ALIGNMENT_LEFT, -1, value_fs).x
		_result_layer.draw_string(f, Vector2(split_x - 30.0 * s - vw, y), v,
			HORIZONTAL_ALIGNMENT_LEFT, -1, value_fs, vc)

	# 右栏：留存战绩，标签在上、数值在下，数值过宽时自动缩字不溢出
	var rx := split_x + 32.0 * s
	var avail := right - 44.0 * s - rx
	var tag_fs := int(round(11.0 * s))
	var tag_col := Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, 0.72 * a)
	_result_layer.draw_string(f, Vector2(rx, top + 140.0 * s), "最快通关",
		HORIZONTAL_ALIGNMENT_LEFT, -1, tag_fs, tag_col)
	var best_txt := Records.fmt_time(best_sec)
	var best_fs := int(round(18.0 * s))
	best_fs = _fit_font(f, best_txt, best_fs, int(round(13.0 * s)), avail)
	_result_layer.draw_string(f, Vector2(rx, top + 164.0 * s), best_txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1, best_fs, Color(0.90, 0.86, 0.74, 0.92 * a))

	_result_layer.draw_string(f, Vector2(rx, top + 202.0 * s), "战绩",
		HORIZONTAL_ALIGNMENT_LEFT, -1, tag_fs, tag_col)
	var rec_fs := int(round(14.0 * s))
	rec_fs = _fit_font(f, record_txt, rec_fs, int(round(9.0 * s)), avail)
	_result_layer.draw_string(f, Vector2(rx, top + 226.0 * s), record_txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1, rec_fs, Color(0.86, 0.82, 0.70, 0.90 * a))

	# 底部收口线
	_result_layer.draw_line(Vector2(left + 30.0 * s, top + 282.0 * s),
		Vector2(right - 30.0 * s, top + 282.0 * s),
		Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.45 * a), 1.0)


# ---------------------------------------------------------------- 受击红晕
## 手动暂停遮罩。
## 压暗整屏是必要的：只冻结画面而不给任何提示，玩家会以为是卡死/掉帧。
## 交互上整屏都能点（"继续"），不做小按钮——暂停时玩家的手指是随便落下的。
func _draw_pause() -> void:
	if _menu_open:
		return
	if not _paused_ui:
		return
	var f := ThemeDB.fallback_font
	_pause_layer.draw_rect(Rect2(Vector2.ZERO, Vector2(_w, _h)),
		Color(0.025, 0.030, 0.026, 0.62))
	# 尺寸跟 _ui_scale（和按钮同一把尺）走：4:3 上不会随 _h 一起涨得比图标还大；
	# 位置落在安全区中心：长屏刘海在左边时继续按整屏居中会明显偏左。
	var u := _ui_scale()
	var cx := _pad_l + (_w - _pad_l - _pad_r) * 0.5
	var cy := _pad_t + (_h - _pad_t - _pad_b) * 0.5
	# 两道竖条 + 标题，和右上角那个键同一个语言
	var ic := Vector2(cx, cy - u * 0.075)
	var s := u * 0.020
	_pause_layer.draw_rect(Rect2(ic + Vector2(-s * 0.95, -s * 1.15), Vector2(s * 0.68, s * 2.3)),
		Color(C_WARM.r, C_WARM.g, C_WARM.b, 0.94))
	_pause_layer.draw_rect(Rect2(ic + Vector2(s * 0.27, -s * 1.15), Vector2(s * 0.68, s * 2.3)),
		Color(C_WARM.r, C_WARM.g, C_WARM.b, 0.94))
	_pause_layer.draw_string(f, Vector2(cx - _w * 0.5, cy + u * 0.005), "已暂停",
		HORIZONTAL_ALIGNMENT_CENTER, _w, int(u * 0.048), C_TEXT)
	_pause_layer.draw_line(Vector2(cx - u * 0.10, cy + u * 0.042),
		Vector2(cx + u * 0.10, cy + u * 0.042),
		Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.55), 1.4, true)
	_pause_layer.draw_string(f, Vector2(cx - _w * 0.5, cy + u * 0.094), "点任意位置继续 · 本局已冻结",
		HORIZONTAL_ALIGNMENT_CENTER, _w, int(u * 0.026),
		Color(C_TEXT.r, C_TEXT.g, C_TEXT.b, 0.70))
	# 暂停页两个入口：局内忘了连招能查，想换人也能直接回选人
	var ps := u / 720.0
	if _pause_codex_btn.size.x > 1.0:
		_draw_ui_button(_pause_layer, _pause_codex_btn, "查看招式说明", true, ps)
		_draw_ui_button(_pause_layer, _pause_menu_btn, "返回选人", false, ps)


## 由 game 调用：暂停开关变化时同步遮罩与右上角图标。
func set_paused_ui(v: bool) -> void:
	if v == _paused_ui:
		return
	_paused_ui = v
	_pause_layer.queue_redraw()
	_shop_layer.queue_redraw()


# ================================================================ 英雄选择 & 招式说明
## 选人/图鉴的几何全部由安全区与 _ui_scale() 推出：
##   16:9  三张 288×384 卡；
##   4:3   整体 ×1.12，卡更高、字更大，不缩成中间一小块；
##   长屏  卡间空隙自己撑开，始终在安全区里居中。
func _layout_menu() -> void:
	if _w <= 1.0 or _h <= 1.0:
		return
	var s := _ui_scale() / 720.0
	var l := _pad_l
	var t := _pad_t
	var r := _w - _pad_r
	var b := _h - _pad_b
	var cw := maxf(r - l, 1.0)
	var ch := maxf(b - t, 1.0)
	var cx := l + cw * 0.5
	var gap := 20.0 * s
	var side := 14.0 * s
	var card_w := minf(288.0 * s, (cw - side * 2.0 - gap * 2.0) / 3.0)
	var card_h := clampf(ch - 232.0 * s, 250.0 * s, 384.0 * s)
	var total := card_w * 3.0 + gap * 2.0
	var x0 := cx - total * 0.5
	_menu_card_s = s
	_menu_title_y = t + 48.0 * s
	var cards_y := t + 104.0 * s + maxf(0.0, (ch - 232.0 * s - card_h) * 0.30)
	_menu_cards.clear()
	for i in 3:
		_menu_cards.append(Rect2(x0 + float(i) * (card_w + gap), cards_y, card_w, card_h))

	var btn_h := clampf(56.0 * s, 44.0, 62.0)
	var start_w := minf(264.0 * s, cw * 0.46)
	var codex_w := minf(170.0 * s, cw * 0.30)
	var bgap := 14.0 * s
	var gx := cx - (start_w + codex_w + bgap) * 0.5
	var by := b - 22.0 * s - btn_h
	_menu_codex_btn = Rect2(gx, by + (btn_h - 46.0 * s) * 0.5, codex_w, 46.0 * s)
	_menu_start_btn = Rect2(gx + codex_w + bgap, by, start_w, btn_h)

	# 招式说明面板
	var cdx_w := minf(970.0 * s, cw - 30.0 * s)
	var cdx_h := minf(520.0 * s, ch - 24.0 * s)
	_codex_panel = Rect2(cx - cdx_w * 0.5, t + ch * 0.5 - cdx_h * 0.5, cdx_w, cdx_h)
	_codex_close_btn = Rect2(cx - 92.0 * s, _codex_panel.end.y - 56.0 * s, 184.0 * s, 42.0 * s)

	# 暂停页的两个按钮：左「查看招式说明」右「返回选人」
	var u := _ui_scale()
	var pcy := t + ch * 0.5
	_pause_codex_btn = Rect2(cx - 184.0 * s, pcy + u * 0.140, 176.0 * s, 46.0 * s)
	_pause_menu_btn = Rect2(cx + 8.0 * s, pcy + u * 0.140, 176.0 * s, 46.0 * s)


func open_menu(sel_id: String = "sugar") -> void:
	_menu_open = true
	_menu_sel = sel_id if Balance.HEROES.has(sel_id) else "sugar"
	_hero_id = _menu_sel
	_codex_open = false
	release_all_touches()
	_layout_menu()
	_menu_layer.queue_redraw()
	_codex_layer.queue_redraw()


func close_menu() -> void:
	_menu_open = false
	_codex_open = false
	_menu_layer.queue_redraw()
	_codex_layer.queue_redraw()
	for l: Control in [_joy_layer, _btn_layer, _boss_layer, _hp_layer, _shop_layer, _hint_layer, _pause_layer]:
		if l != null:
			l.queue_redraw()


## 由 game 调用：切换当前英雄（选人预览或开局生效）
func set_hero(id: String) -> void:
	_hero_id = id
	if _menu_open:
		_menu_sel = id
		_menu_layer.queue_redraw()


func open_codex(v: bool) -> void:
	_codex_open = v
	_codex_layer.queue_redraw()
	_menu_layer.queue_redraw()


func _press_menu(pos: Vector2) -> void:
	for i in _menu_cards.size():
		if _menu_cards[i].has_point(pos):
			var id := String(Balance.HERO_ORDER[i])
			if _menu_sel != id:
				_menu_sel = id
				_hero_id = id
				Sfx.play("buy", -7.0, 1.12)
				hero_pick.emit(id)
			_menu_layer.queue_redraw()
			return
	if _menu_codex_btn.has_point(pos):
		open_codex(true)
		Sfx.play("buy", -9.0, 0.95)
		return
	if _menu_start_btn.has_point(pos):
		Sfx.play("buy", -7.5, 0.9)
		start_pressed.emit(_menu_sel)
		return


func _hero_tex(id: String) -> Texture2D:
	if _hero_tex_cache.has(id):
		return _hero_tex_cache[id]
	var path := String(Balance.HEROES.get(id, {}).get("portrait", ""))
	var tex: Texture2D = load(path) if path != "" and ResourceLoader.exists(path) else null
	_hero_tex_cache[id] = tex
	return tex


## 统一的主/次按钮：主按钮琥珀实底 + 顶部受光 + 双线边；次按钮深底细边。
func _draw_ui_button(layer: CanvasItem, rc: Rect2, txt: String, hot: bool, s: float, col: Color = C_WARM) -> void:
	var f := ThemeDB.fallback_font
	if hot:
		layer.draw_rect(rc.grow(1.5), Color(col.r, col.g, col.b, 0.16), false, 3.0)
		layer.draw_rect(rc, Color(0.21, 0.132, 0.055, 0.97))
		layer.draw_rect(Rect2(rc.position.x + 2.0, rc.position.y + 2.0, rc.size.x - 4.0, rc.size.y * 0.44),
			Color(1.0, 0.86, 0.58, 0.10))
		layer.draw_rect(rc, col, false, 2.2)
		layer.draw_rect(rc.grow(-5.0), Color(col.r, col.g, col.b, 0.35), false, 1.0)
		layer.draw_line(Vector2(rc.position.x + 12.0, rc.position.y + 2.4),
			Vector2(rc.end.x - 12.0, rc.position.y + 2.4), Color(1.0, 0.94, 0.76, 0.45), 1.4)
		var fs := int(clampf(rc.size.y * 0.34, 13.0, 22.0))
		layer.draw_string(f, Vector2(rc.position.x, rc.position.y + rc.size.y * 0.5 + fs * 0.36),
			txt, HORIZONTAL_ALIGNMENT_CENTER, rc.size.x, fs, Color(1.0, 0.94, 0.82, 1.0))
	else:
		layer.draw_rect(rc, Color(0.105, 0.088, 0.068, 0.94))
		layer.draw_rect(rc, Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.95), false, 1.8)
		layer.draw_rect(rc.grow(-4.0), Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.30), false, 1.0)
		var fs2 := int(clampf(rc.size.y * 0.32, 12.0, 19.0))
		layer.draw_string(f, Vector2(rc.position.x, rc.position.y + rc.size.y * 0.5 + fs2 * 0.36),
			txt, HORIZONTAL_ALIGNMENT_CENTER, rc.size.x, fs2, Color(0.94, 0.85, 0.66, 0.96))


func _wrap_text(font: Font, txt: String, max_w: float, fsize: int) -> Array[String]:
	var lines: Array[String] = []
	var cur := ""
	var no_head := "，。；：、！？）」』%"
	for ch in txt:
		if ch == "\n":
			lines.append(cur)
			cur = ""
			continue
		if cur != "" and font.get_string_size(cur + ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x > max_w:
			if no_head.contains(ch):
				cur += ch
				lines.append(cur)
				cur = ""
			else:
				lines.append(cur)
				cur = ch
		else:
			cur += ch
	if cur != "":
		lines.append(cur)
	return lines


func _draw_menu() -> void:
	if not _menu_open:
		return
	var L := _menu_layer
	var f := ThemeDB.fallback_font
	var s := _menu_card_s
	var l := _pad_l
	var t := _pad_t
	var r := _w - _pad_r
	var b := _h - _pad_b
	var cw := r - l
	var cx := l + cw * 0.5
	var sel_hd: Dictionary = Balance.HEROES[_menu_sel]
	var sel_col: Color = sel_hd["color"]

	# 遮罩：压暗世界但不盖死——背后的宴会厅/主角还看得见
	L.draw_rect(Rect2(0, 0, _w, _h), Color(0.020, 0.024, 0.022, 0.70))
	# 顶部压深一条，标题才不会被背后的灯火抢掉
	L.draw_rect(Rect2(0, 0, _w, _pad_t + 128.0 * s), Color(0.012, 0.014, 0.013, 0.50))
	L.draw_rect(Rect2(0, _menu_cards[0].end.y if _menu_cards.size() > 0 else 0, _w,
		_h - (_menu_cards[0].end.y if _menu_cards.size() > 0 else 0)),
		Color(0.012, 0.014, 0.013, 0.34))

	L.draw_string(f, Vector2(l, _menu_title_y), "选择你的守夜人",
		HORIZONTAL_ALIGNMENT_CENTER, cw, int(32.0 * s), Color(0.98, 0.91, 0.76, 1.0))
	L.draw_string(f, Vector2(l, _menu_title_y + 25.0 * s),
		"三位守夜人：数值、技能手感与配色各不相同 · 选定后开始本局",
		HORIZONTAL_ALIGNMENT_CENTER, cw, int(13.0 * s), Color(0.74, 0.69, 0.58, 0.92))
	# 标题两侧的小装饰线
	var ty0 := _menu_title_y - 10.0 * s
	var half := minf(cw * 0.5, 150.0 * s) + 70.0 * s
	L.draw_line(Vector2(cx - half - 120.0 * s, ty0), Vector2(cx - 150.0 * s, ty0),
		Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, 0.45), 1.2, true)
	L.draw_line(Vector2(cx + 150.0 * s, ty0), Vector2(cx + half + 120.0 * s, ty0),
		Color(C_EDGE.r, C_EDGE.g, C_EDGE.b, 0.45), 1.2, true)

	for i in _menu_cards.size():
		_draw_hero_card(L, _menu_cards[i], String(Balance.HERO_ORDER[i]), _menu_sel == Balance.HERO_ORDER[i], s)

	# 底部：当前英雄的一句话 + 技能速览 + 两个按钮
	var cards_bottom: float = _menu_cards[0].end.y if _menu_cards.size() > 0 else t + 480.0 * s
	var zone_top := cards_bottom
	var zone_bot := _menu_start_btn.position.y
	var tag_y := zone_top + (zone_bot - zone_top) * 0.34
	var tag := "已选 %s · %s　%s" % [sel_hd["name"], sel_hd["title"], sel_hd["tagline"]]
	var tag_fs := _fit_font(f, tag, int(14.0 * s), int(10.0 * s), cw - 48.0 * s)
	# 英雄色圆点 + 文字（居中整行）
	var tag_w := f.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tag_fs).x
	L.draw_circle(Vector2(cx - tag_w * 0.5 - 12.0 * s, tag_y - 4.0 * s), 4.2 * s,
		Color(sel_col.r, sel_col.g, sel_col.b, 0.95))
	L.draw_string(f, Vector2(l, tag_y), tag, HORIZONTAL_ALIGNMENT_CENTER, cw, tag_fs,
		Color(0.92, 0.88, 0.78, 0.96))
	var sk_line := "招式：糖霜新星 · 糖玻璃护盾 · 焦糖陨石　｜　右下大键普攻，三个小键放技能"
	L.draw_string(f, Vector2(l, tag_y + 19.0 * s), sk_line, HORIZONTAL_ALIGNMENT_CENTER, cw,
		int(11.5 * s), Color(0.70, 0.66, 0.56, 0.88))

	_draw_ui_button(L, _menu_codex_btn, "技能说明", false, s)
	_draw_ui_button(L, _menu_start_btn, "开始守夜 · %s" % sel_hd["name"], true, s)


func _draw_hero_card(L: CanvasItem, rc: Rect2, id: String, sel: bool, s: float) -> void:
	var f := ThemeDB.fallback_font
	var hd: Dictionary = Balance.HEROES[id]
	var col: Color = hd["color"]
	var pad_x := 18.0 * s
	if sel:
		# 呼吸外发光：20fps 刷新，幅度很小，只用来把选中卡从三张里托出来
		var breath := 0.06 + 0.035 * sin(_menu_tick * 2.2 + Time.get_ticks_msec() * 0.003)
		for k in 3:
			L.draw_rect(rc.grow(2.5 + float(k) * 3.5), Color(col.r, col.g, col.b, breath / float(k + 1) * 1.6),
				false, 3.0)
		L.draw_rect(rc, Color(0.094, 0.081, 0.064, 0.97))
		_draw_panel_frame(L, rc, 1.0, Color(col.r, col.g, col.b, 0.98))
	else:
		L.draw_rect(rc, Color(0.056, 0.050, 0.043, 0.92))
		L.draw_rect(rc, Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.78), false, 1.4)
		L.draw_rect(Rect2(rc.position.x + 2.0, rc.position.y + 2.0, rc.size.x - 4.0, 1.6),
			Color(1.0, 0.86, 0.60, 0.10))
	# 卡顶英雄色带
	L.draw_rect(Rect2(rc.position.x + 2.0, rc.position.y + 2.0, rc.size.x - 4.0, 3.0 * s),
		Color(col.r, col.g, col.b, 0.95 if sel else 0.50))

	# ---- 立绘 + 背光 + 圆台 ----
	var px := rc.position.x + rc.size.x * 0.5
	var port_top := rc.position.y + 14.0 * s
	var port_h := rc.size.y * 0.385
	var tex := _hero_tex(id)
	var glow_c := Vector2(px, port_top + port_h * 0.52)
	for k in 4:
		L.draw_circle(glow_c, (56.0 - float(k) * 11.0) * s,
			Color(col.r, col.g, col.b, (0.060 if sel else 0.030) * (1.0 + float(k) * 0.25)))
	# 圆台
	L.draw_set_transform(Vector2(px, port_top + port_h - 2.0 * s), 0.0, Vector2(1.0, 0.26))
	L.draw_circle(Vector2.ZERO, 66.0 * s, Color(0.020, 0.020, 0.018, 0.82))
	L.draw_arc(Vector2.ZERO, 66.0 * s, 0.0, TAU, 44, Color(col.r, col.g, col.b, 0.72 if sel else 0.35),
		2.4 if sel else 1.8, true)
	L.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if tex != null:
		var th := port_h * 0.94
		var aspect := float(tex.get_width()) / maxf(1.0, float(tex.get_height()))
		var tw := th * aspect
		var maxw := rc.size.x - 44.0 * s
		if tw > maxw:
			tw = maxw
			th = tw / aspect
		L.draw_texture_rect(tex, Rect2(px - tw * 0.5, port_top + port_h - th, tw, th), false,
			Color(1, 1, 1, 1.0 if sel else 0.80))

	# ---- 名字 / 称号 ----
	var ny := port_top + port_h + 31.0 * s
	L.draw_string(f, Vector2(rc.position.x, ny), String(hd["name"]),
		HORIZONTAL_ALIGNMENT_CENTER, rc.size.x, int(25.0 * s),
		Color(0.97, 0.92, 0.80, 1.0 if sel else 0.84))
	L.draw_string(f, Vector2(rc.position.x, ny + 21.0 * s),
		"%s ｜ %s" % [hd["title"], hd["role"]], HORIZONTAL_ALIGNMENT_CENTER, rc.size.x,
		int(11.5 * s), Color(col.r, col.g, col.b, 0.95 if sel else 0.70))
	# 分隔线
	var div_y := ny + 33.0 * s
	L.draw_line(Vector2(rc.position.x + pad_x, div_y), Vector2(rc.end.x - pad_x, div_y),
		Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.55), 1.0, true)

	# ---- 三维条形：生存 / 输出 / 机动 ----
	var sy := div_y + 17.0 * s
	var labels := ["生存", "输出", "机动"]
	var vals: Array = hd["bars"]
	var lfs := int(11.0 * s)
	var bar_x := rc.position.x + pad_x + 36.0 * s
	var bar_w := rc.size.x - pad_x * 2.0 - 36.0 * s
	for k in 3:
		var yy := sy + float(k) * 17.0 * s
		L.draw_string(f, Vector2(rc.position.x + pad_x, yy + 8.5 * s), labels[k],
			HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, Color(0.78, 0.72, 0.60, 0.92))
		L.draw_rect(Rect2(bar_x, yy + 1.0 * s, bar_w, 6.0 * s), Color(0.018, 0.018, 0.016, 0.80))
		var ratio := clampf(float(vals[k]) / 5.0, 0.0, 1.0)
		L.draw_rect(Rect2(bar_x, yy + 1.0 * s, bar_w * ratio, 6.0 * s),
			Color(col.r, col.g, col.b, 0.92 if sel else 0.68))
		L.draw_rect(Rect2(bar_x, yy + 1.0 * s, bar_w * ratio, 2.0 * s), Color(1, 1, 1, 0.22))

	# ---- 被动：自动换行，放不下就把字号逐级缩小，不溢出卡片 ----
	var py2 := sy + 3.0 * 17.0 * s + 12.0 * s
	L.draw_string(f, Vector2(rc.position.x + pad_x, py2), "被动",
		HORIZONTAL_ALIGNMENT_LEFT, -1, int(11.0 * s), Color(C_WARM.r, C_WARM.g, C_WARM.b, 0.95))
	var max_w := rc.size.x - pad_x * 2.0
	var rest := rc.end.y - (py2 + 15.0 * s) - 8.0 * s
	var pfs := int(11.5 * s)
	var lines: Array[String] = []
	while pfs >= int(9.0 * s):
		lines = _wrap_text(f, String(hd["passive"]), max_w, pfs)
		if float(lines.size()) * float(pfs) * 1.42 <= rest:
			break
		pfs -= 1
	var ly := py2 + 15.0 * s + float(pfs) * 0.95
	for ln in lines:
		L.draw_string(f, Vector2(rc.position.x + pad_x, ly), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, pfs,
			Color(0.86, 0.82, 0.72, 0.95))
		ly += float(pfs) * 1.42

	# 选中角标
	if sel:
		var chip := Rect2(rc.end.x - 54.0 * s, rc.position.y + 11.0 * s, 44.0 * s, 20.0 * s)
		L.draw_rect(chip, Color(col.r, col.g, col.b, 0.95))
		L.draw_string(f, Vector2(chip.position.x, chip.position.y + 14.0 * s), "已选",
			HORIZONTAL_ALIGNMENT_CENTER, chip.size.x, int(10.5 * s), Color(0.07, 0.055, 0.04, 0.95))


func _draw_codex() -> void:
	if not _codex_open:
		return
	var L := _codex_layer
	var f := ThemeDB.fallback_font
	var s := _ui_scale() / 720.0
	var p := _codex_panel
	L.draw_rect(Rect2(0, 0, _w, _h), Color(0.014, 0.018, 0.017, 0.86))
	L.draw_rect(p, Color(0.068, 0.060, 0.049, 0.975))
	_draw_panel_frame(L, p, 1.0, C_EDGE)

	var pad := 24.0 * s
	# ---- 标题 ----
	L.draw_string(f, Vector2(p.position.x + pad, p.position.y + 38.0 * s), "招式说明",
		HORIZONTAL_ALIGNMENT_LEFT, -1, int(24.0 * s), C_WARM)
	var sub := "三招各有用途，按顺序放还有连携加成；不会连招也能打通"
	var sub_w := f.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, int(12.0 * s)).x
	L.draw_string(f, Vector2(p.end.x - pad - sub_w, p.position.y + 36.0 * s), sub,
		HORIZONTAL_ALIGNMENT_LEFT, -1, int(12.0 * s), Color(0.74, 0.69, 0.58, 0.92))
	L.draw_line(Vector2(p.position.x + pad, p.position.y + 50.0 * s),
		Vector2(p.end.x - pad, p.position.y + 50.0 * s),
		Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.6), 1.2, true)

	# ---- 三张技能栏 ----
	var skills := [
		{
			"idx": 1, "name": "糖霜新星", "meta": "冷却 6s ｜ 半径 168 ｜ 伤害 58",
			"col": Color(1.00, 0.62, 0.78),
			"desc": "以自身为中心撒出糖霜爆环：被扫到的敌人裹上 5 秒糖霜并受到伤害，是连招的起手标记。",
			"tag": "连招起手 · 清场",
		},
		{
			"idx": 2, "name": "糖玻璃护盾", "meta": "冷却 10s ｜ 持续 4s",
			"col": Color(0.58, 0.94, 0.84),
			"desc": "把糖熬成玻璃罩住全身，期间受到的伤害直接砍掉 45%。罩子还挂着时放新星，范围更大、护盾更久。",
			"tag": "保命 · 反打",
		},
		{
			"idx": 3, "name": "焦糖陨石", "meta": "冷却 8s ｜ 半径 132 ｜ 伤害 96",
			"col": Color(0.98, 0.68, 0.30),
			"desc": "朝面向方向砸下焦糖陨石，造成高额范围伤害。砸中带糖霜的目标触发脆裂：伤害 ×1.75，糖壳溅射四周。",
			"tag": "收尾 · 爆发",
		},
	]
	var top := p.position.y + 66.0 * s
	var gap := 12.0 * s
	var col_w := (p.size.x - pad * 2.0 - gap * 2.0) / 3.0
	var col_h := 212.0 * s
	for i in 3:
		var sk: Dictionary = skills[i]
		var col: Color = sk["col"]
		var rc := Rect2(p.position.x + pad + float(i) * (col_w + gap), top, col_w, col_h)
		L.draw_rect(rc, Color(0.094, 0.081, 0.064, 0.90))
		L.draw_rect(rc, Color(col.r, col.g, col.b, 0.52), false, 1.4)
		L.draw_rect(Rect2(rc.position.x + 1.0, rc.position.y + 1.0, rc.size.x - 2.0, 2.5 * s),
			Color(col.r, col.g, col.b, 0.80))
		# 图标：暗托圆 + 原画图标
		var ic := Vector2(rc.position.x + rc.size.x * 0.5, rc.position.y + 36.0 * s)
		L.draw_circle(ic, 28.0 * s, Color(0.030, 0.027, 0.021, 0.92))
		L.draw_arc(ic, 28.0 * s, 0.0, TAU, 36, Color(col.r, col.g, col.b, 0.85), 2.0, true)
		if _skill_icons.is_empty():
			for pp in SKILL_ICON_PATHS:
				_skill_icons.append(load(pp) if ResourceLoader.exists(pp) else null)
		var si: int = int(sk["idx"])
		if si < _skill_icons.size() and _skill_icons[si] != null:
			L.draw_texture_rect(_skill_icons[si],
				Rect2(ic - Vector2(21.0, 21.0) * s, Vector2(42.0, 42.0) * s), false)
		# 名称 / 数值
		L.draw_string(f, Vector2(rc.position.x, rc.position.y + 88.0 * s), String(sk["name"]),
			HORIZONTAL_ALIGNMENT_CENTER, rc.size.x, int(18.0 * s), Color(0.97, 0.92, 0.80, 1.0))
		L.draw_string(f, Vector2(rc.position.x, rc.position.y + 108.0 * s), String(sk["meta"]),
			HORIZONTAL_ALIGNMENT_CENTER, rc.size.x, int(10.5 * s), Color(0.76, 0.71, 0.60, 0.95))
		# 定位小标签
		var tg := String(sk["tag"])
		var tg_fs := int(10.5 * s)
		var tg_w := f.get_string_size(tg, HORIZONTAL_ALIGNMENT_LEFT, -1, tg_fs).x + 16.0 * s
		var tg_rc := Rect2(rc.position.x + rc.size.x * 0.5 - tg_w * 0.5, rc.position.y + 116.0 * s,
			tg_w, 19.0 * s)
		L.draw_rect(tg_rc, Color(col.r, col.g, col.b, 0.16))
		L.draw_rect(tg_rc, Color(col.r, col.g, col.b, 0.62), false, 1.0)
		L.draw_string(f, Vector2(tg_rc.position.x, tg_rc.position.y + 13.5 * s), tg,
			HORIZONTAL_ALIGNMENT_CENTER, tg_w, tg_fs, Color(col.r, col.g, col.b, 0.98))
		# 说明文字
		var dfs := int(11.5 * s)
		var dlines := _wrap_text(f, String(sk["desc"]), rc.size.x - 22.0 * s, dfs)
		var dy := rc.position.y + 150.0 * s
		for ln in dlines:
			L.draw_string(f, Vector2(rc.position.x + 11.0 * s, dy), ln, HORIZONTAL_ALIGNMENT_LEFT, -1,
				dfs, Color(0.86, 0.82, 0.72, 0.95))
			dy += float(dfs) * 1.48

	# ---- 连携 ----
	var cy0 := top + col_h + 14.0 * s
	L.draw_string(f, Vector2(p.position.x + pad, cy0 + 14.0 * s),
		"连携加成（按顺序放收益更高，单招也完整可用）", HORIZONTAL_ALIGNMENT_LEFT, -1,
		int(12.0 * s), C_WARM)
	var combos := [
		["糖霜新星", Color(1.00, 0.62, 0.78), "焦糖陨石", Color(0.98, 0.68, 0.30),
			"焦糖脆裂：伤害 ×1.75，糖壳崩溅周围 62 范围"],
		["糖玻璃护盾", Color(0.58, 0.94, 0.84), "糖霜新星", Color(1.00, 0.62, 0.78),
			"糖霜护佑：新星范围 ×1.28，护盾额外 +1.2 秒"],
	]
	for i in 2:
		var c: Array = combos[i]
		var rc2 := Rect2(p.position.x + pad, cy0 + 22.0 * s + float(i) * 38.0 * s,
			p.size.x - pad * 2.0, 32.0 * s)
		L.draw_rect(rc2, Color(0.086, 0.074, 0.058, 0.90))
		L.draw_rect(rc2, Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.48), false, 1.0)
		# 左侧：技能A + → + 技能B
		var ax := rc2.position.x + 12.0 * s
		var fs2 := int(12.5 * s)
		var ca: Color = c[1]
		var cb: Color = c[3]
		L.draw_circle(Vector2(ax + 5.0 * s, rc2.position.y + rc2.size.y * 0.5), 4.6 * s,
			Color(ca.r, ca.g, ca.b, 0.95))
		L.draw_string(f, Vector2(ax + 15.0 * s, rc2.position.y + rc2.size.y * 0.5 + 4.5 * s),
			String(c[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(0.94, 0.90, 0.80, 0.98))
		var aw := f.get_string_size(String(c[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
		var arr_x := ax + 15.0 * s + aw + 7.0 * s
		L.draw_string(f, Vector2(arr_x, rc2.position.y + rc2.size.y * 0.5 + 4.5 * s), "→",
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(0.78, 0.72, 0.60, 0.95))
		var bx := arr_x + 18.0 * s
		L.draw_circle(Vector2(bx + 5.0 * s, rc2.position.y + rc2.size.y * 0.5), 4.6 * s,
			Color(cb.r, cb.g, cb.b, 0.95))
		L.draw_string(f, Vector2(bx + 15.0 * s, rc2.position.y + rc2.size.y * 0.5 + 4.5 * s),
			String(c[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color(0.94, 0.90, 0.80, 0.98))
		var bw := f.get_string_size(String(c[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
		var tx := bx + 15.0 * s + bw + 14.0 * s
		var eff := String(c[4])
		var avail := rc2.end.x - 12.0 * s - tx
		var efs := _fit_font(f, eff, int(12.0 * s), int(9.0 * s), avail)
		L.draw_string(f, Vector2(tx, rc2.position.y + rc2.size.y * 0.5 + 4.5 * s), eff,
			HORIZONTAL_ALIGNMENT_LEFT, -1, efs, Color(1.0, 0.82, 0.46, 0.97))

	# ---- 操作速查 ----
	var ops_rc := Rect2(p.position.x + pad, cy0 + 22.0 * s + 2.0 * 38.0 * s + 4.0 * s,
		p.size.x - pad * 2.0, 32.0 * s)
	L.draw_rect(ops_rc, Color(0.086, 0.074, 0.058, 0.90))
	L.draw_rect(ops_rc, Color(C_EDGE_DIM.r, C_EDGE_DIM.g, C_EDGE_DIM.b, 0.48), false, 1.0)
	var ops := "操作：左下拖动摇杆走位 ｜ 右下大键普攻 ｜ 三个小键：新星 / 护盾 / 陨石 ｜ 右上糖罐开糖铺 ｜ 暂停里也能回来看这页"
	var ofs := _fit_font(f, ops, int(12.0 * s), int(8.5 * s), ops_rc.size.x - 20.0 * s)
	L.draw_string(f, Vector2(ops_rc.position.x, ops_rc.position.y + ops_rc.size.y * 0.5 + ofs * 0.36),
		ops, HORIZONTAL_ALIGNMENT_CENTER, ops_rc.size.x, ofs, Color(0.86, 0.80, 0.66, 0.94))

	# ---- 敌人预警提示 ----
	var tip := "敌人预警：红圈 = 砸地，先出圈；长走廊 = 冲锋，往侧面让；狂暴后预警更亮更快"
	var tip_fs := _fit_font(f, tip, int(11.0 * s), int(8.0 * s), p.size.x - pad * 2.0)
	L.draw_string(f, Vector2(p.position.x + pad, p.end.y - 64.0 * s), tip,
		HORIZONTAL_ALIGNMENT_CENTER, p.size.x - pad * 2.0, tip_fs, Color(0.78, 0.73, 0.62, 0.90))

	# ---- 关闭按钮 ----
	_draw_ui_button(L, _codex_close_btn, "知道了", true, s)


## 从暂停页返回选人界面：把树解冻、时间倍率复位后整场重载（新局在菜单里等着）。
func _return_to_menu() -> void:
	if _restarting:
		return
	_restarting = true
	Hud._restart_guard_pending = true
	Hud._restart_to_menu = true
	Engine.time_scale = 1.0
	get_tree().paused = false
	Sfx.set_bg_paused(false)
	Sfx.stop_bgm(0.25)
	# 立刻清掉暂停遮罩，避免 reload 前的最后一帧闪回"已暂停"
	_paused_ui = false
	_codex_open = false
	_pause_layer.queue_redraw()
	_codex_layer.queue_redraw()
	get_tree().reload_current_scene()


func _vignette_tex() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 0.80, 1.0])
	g.colors = PackedColorArray([
		Color(0.85, 0.08, 0.06, 0.0), Color(0.85, 0.08, 0.06, 0.0),
		Color(0.90, 0.10, 0.06, 0.55), Color(0.95, 0.12, 0.08, 0.95),
	])
	var t := GradientTexture2D.new()
	t.width = 256
	t.height = 256
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 1.0)
	t.gradient = g
	return t
